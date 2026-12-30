# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Optional: serves VCL Studio on this computer only (http://127.0.0.1:8765/), for browsers that restrict
pages opened from a file. The Studio also works by opening index.html directly.

  python studio/serve.py            then open http://127.0.0.1:8765/   (Ctrl+C to stop)
  python studio/serve.py --check    starts, fetches the page once, stops (used by the tests)
  python studio/serve.py --port N   another port than 8765
  python studio/serve.py --open     opens the page in the browser once it answers (Start-VCL-Studio.cmd does that)
  python studio/serve.py --storage <vcl.json>              where the game's exchange file is, for this time
  python studio/serve.py --storage <vcl.json> --remember   the same, kept in studio/storage-path.txt for the next times
  python studio/serve.py --help

Standard library only. Bound to 127.0.0.1: nothing is reachable from the network. It serves the files of this
folder, and a few calls that link the Studio to the game's exchange file (tools/studio_bridge.py does the work):

  GET  /api/game       what the game exported (read at any time, also while the game runs), with a revision
                       (a fingerprint) per home, and what is waiting for the game
  POST /api/game       one project for the game to import: either the project itself, or
                       { "project": ..., "base": revision the project was started from, "force": true|false }.
                       Refused while the game runs (VISE keeps the file in memory: the game would not see it
                       and would overwrite it); refused as "stale" when the game exported that home again since
                       `base` (unless force); refused unless it comes from this very page (same origin, JSON,
                       the X-VCL-Studio header), so no other site can write. What it replaces is kept first.
  GET  /api/remote     the homes at doors: { "mode", "homes", "orders" (waiting for the game), "status" (what the game
                     did with the last ones) }
POST /api/remote     { "target": "remote.N" or "<building id>@<door>", "size": "<w cm>x<d cm>", or null to take the
                     order back }: same guards. The game reads it when a save is loaded.
GET  /api/parking    the parkings and garages the game told: { "mode", "parkings", "plans" (as they are now), "waiting", "status" }
POST /api/parking    { "target": "pk_<building>" or "garage.<n>", "plan": "<text of the plan>", or null to take it back }: same guards
GET  /api/villa      the villas the game told, as /api/parking ; "mode" is null when this game does not know villas
POST /api/villa      { "target": "villa.<id>", "plan": "<text of the plan>", or null to take it back, "over": a plan that waits and may be replaced }: same guards
GET  /api/backups    the kept projects, newest first; with ?id=<backup id>, that project itself
  POST /api/restore    { "id": backup id }: puts a kept project back in the game's inbox (same guards)
  GET  /api/buildings  { "layouts": { building id: layout text }, "status": { building id: what the game said
                       it did with the layout at its last start }, "running" }: how the game shares each building
  POST /api/buildings  { "building": id, "layout": text, or null for the game's default }: same guards. The
                       text may be one the page composed: refused unless it is well formed, the building is
                       one of js/buildings-data.js, and its doors and rooms exist there (no door twice, one
                       party line between two apartments). Whether the rooms really fit is checked by the
                       page (the same computation as the game) and, in the end, by the game.

The kept projects are in studio/backups (VCL_BACKUPS to choose another folder), never in the game's folder.
"""
import argparse
import functools
import http.server
import json
import os
import sys
import threading
import urllib.parse
import urllib.request
import webbrowser

HERE = os.path.dirname(os.path.abspath(__file__))
HOST, PORT = "127.0.0.1", 8765
# what this server writes for the game: 2 = projects packed (tools/studio_bridge.py). The page sends nothing
# through a server that says less.
LINK = 2
WRITES = threading.Lock()              # one change of the exchange file at a time in this server (bridge.locked: between programs)
# The only files served, by first folder and extension; everything else is "not found".
SERVED = {"": (".html", ".css", ".svg"), "js": (".js",), "lib": (".js", ".txt"), "models": (".json",)}
HEADERS = (("Content-Security-Policy", "default-src 'none'; script-src 'self'; style-src 'self'; style-src-attr 'unsafe-inline'; "
            "img-src 'self' data: blob:; connect-src 'self'; form-action 'none'; base-uri 'none'; frame-ancestors 'none'"),
           ("X-Frame-Options", "DENY"), ("Referrer-Policy", "no-referrer"),
           ("Cross-Origin-Resource-Policy", "same-origin"), ("Cross-Origin-Opener-Policy", "same-origin"))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "tools"))
import studio_bridge as bridge  # noqa: E402

# What the page asks for and the public edition does not have (the shapes made from one's own game files, notes of a local copy).
ABSENT = {"/models/index.json": ("application/json", '{"models":[]}'), "/js/edition-local.js": ("text/javascript", "/* not in this edition */")}

# Where the exchange file is: VCL_STORAGE, or what the installer wrote in storage-path.txt; no guess. VCL_OBJECTS: an optional list of model names.
STORAGE = bridge.DEFAULT
SURVEY = os.environ.get("VCL_OBJECTS", "")
BACKUPS = os.environ.get("VCL_BACKUPS", "")
MAX_BODY = 256 * 1024


def running():                          # replaced by the tests
    return bridge.game_running(STORAGE)


def game_state():
    """What the Studio shows of the game: the projects it exported, and what waits for it."""
    try:
        b = bridge.box(bridge.load(STORAGE))
    except (SystemExit, ValueError, OSError) as e:
        return {"ok": False, "error": plain_error(e)}
    projects, skipped, rev, waiting_rev = {}, {}, {}, {}
    for pid, p in b["outbox"].items():
        why = bridge.check(p)
        if why:
            skipped[pid] = why
            continue
        rev[pid] = bridge.revision(p)              # before the names are added: the content the game wrote
        bridge.name_natives(p, SURVEY)
        projects[pid] = p
    for pid, p in b["inbox"].items():
        if not bridge.check(p):
            waiting_rev[pid] = bridge.revision(p)
    # place: "unset" (nobody said where the game is), "missing" (said, but no such file: VCL has not run there yet) or "ok"
    present = os.path.exists(STORAGE)
    return {"ok": True, "link": LINK, "present": present, "place": "ok" if present else "missing" if STORAGE else "unset", "running": bool(running()),
            "projects": projects, "skipped": skipped, "waiting": sorted(b["inbox"].keys()),
            "rev": rev, "waiting_rev": waiting_rev}


def backups_dir():
    return bridge.backups_dir(STORAGE, BACKUPS)


def game_send(p, base=None, force=False, reason="send"):
    """Puts one project in the game's inbox, keeping first what it replaces. Returns (http status, answer)."""
    busy = running()
    if busy:
        return 409, {"ok": False, "code": "unknown" if busy == "unknown" else "running"}
    why = bridge.check(p)
    if why:
        return 400, {"ok": False, "code": "refused", "error": why}
    try:
        code, info = bridge.put(STORAGE, p, backups_dir(), reason, base if isinstance(base, str) else None, force is True)
    except (SystemExit, ValueError, OSError) as e:
        return 500, {"ok": False, "code": "write_failed", "error": plain_error(e)}
    if code:
        return 409, dict(info, ok=False, code=code)
    return 200, dict(info, ok=True)


_known = {"stamp": None, "value": {}}


def known_buildings():
    """{ building id: { "doors": how many, "kits": how many, "layouts": [ready-made layout texts] } } from
    js/buildings-data.js (generated from the game's own code): the only buildings this server writes a layout
    for. Read again when the file changes."""
    path = os.path.join(HERE, "js", "buildings-data.js")
    try:
        stamp = os.path.getmtime(path)
        if stamp != _known["stamp"]:
            with open(path, "r", encoding="utf-8") as f:
                text = f.read()
            text = text[text.index("=", text.index("window.VCL_BUILDINGS")) + 1:].strip().rstrip(";")
            value = {}
            for b in json.loads(text):
                value[b["id"]] = {"doors": len(b["doors"]), "kits": len(b["kits"]), "layouts": [l["text"] for l in b.get("layouts") or []]}
            _known["stamp"], _known["value"] = stamp, value
    except (OSError, ValueError, KeyError, TypeError):
        _known["stamp"], _known["value"] = None, {}
    return _known["value"]


def buildings_state():
    try:
        return 200, {"ok": True, "running": bool(running()), "layouts": bridge.get_layouts(STORAGE), "status": bridge.get_layout_status(STORAGE),
                     "methods": bridge.get_site_methods(STORAGE)}
    except (SystemExit, ValueError, OSError) as e:
        return 200, {"ok": False, "error": plain_error(e)}


def layout_refusal(building, text):
    """None when this layout may be written for this building, else why not: "unknown_building", "bad_layout"
    (not well formed, or too long), "bad_door", "bad_kit", "twice" (a door used twice), "parties" (not exactly
    one party line between two apartments; any party line with custom rooms), "mixed" (ready-made and custom
    rooms in one layout). Nothing geometric: that is the page's and the game's."""
    known = known_buildings().get(building) if isinstance(building, str) else None
    if known is None:
        return "unknown_building"
    if text is None:
        return None
    parts = bridge.layout_parts(text)
    if parts is None:
        return "bad_layout"
    units, parties = parts
    if any(door < 1 or door > known["doors"] for door, _ in units):
        return "bad_door"
    custom = [isinstance(room, tuple) for _, room in units]
    if any(custom) and not all(custom):
        return "mixed"
    if any(not c and (room < 1 or room > known["kits"]) for c, (_, room) in zip(custom, units)):
        return "bad_kit"
    if len(set(door for door, _ in units)) != len(units) or len(units) > known["doors"]:
        return "twice"
    if len(parties) != (0 if any(custom) else len(units) - 1):
        return "parties"
    return None


def buildings_send(building, text):
    """Sets (or, with None, removes) the layout of a building for the game. Returns (http status, answer)."""
    busy = running()
    if busy:
        return 409, {"ok": False, "code": "unknown" if busy == "unknown" else "running"}
    refused = layout_refusal(building, text)
    if refused:
        return 400, {"ok": False, "code": refused}
    try:
        code, info = bridge.set_layout(STORAGE, building, text)
    except (SystemExit, ValueError, OSError) as e:
        return 500, {"ok": False, "code": "write_failed", "error": plain_error(e)}
    if code:
        return 400, {"ok": False, "code": code}
    return 200, dict(info, ok=True)


def remote_state():
    try:
        return 200, dict(bridge.get_remote(STORAGE), ok=True, running=bool(running()))
    except (SystemExit, ValueError, OSError) as e:
        return 200, {"ok": False, "error": plain_error(e)}


def remote_send(target, size, project=None):
    """Leaves (or, with None, takes back) one order about a home at a door. Returns (http status, answer).
    With a project (a plan made for that target), the plan is left with the order, in the same write.
    Refusals: "bad_target", "bad_size", "no_report", "unknown_home", "owned" (the loaded save owns it: its room
    cannot change), "unknown_building", "bad_door". The rest is the game's to judge when it reads the order."""
    busy = running()
    if busy:
        return 409, {"ok": False, "code": "unknown" if busy == "unknown" else "running"}
    t = bridge.remote_target(target)
    if not t:
        return 400, {"ok": False, "code": "bad_target"}
    if size is not None and not bridge.room_size(size):
        return 400, {"ok": False, "code": "bad_size"}
    try:
        if size is not None:
            if t[0] == "home":
                home = bridge.get_remote(STORAGE)["homes"].get(t[1])
                if home is None:
                    return 400, {"ok": False, "code": "unknown_home"}
                if home["owned"]:
                    return 400, {"ok": False, "code": "owned"}
            else:
                known = known_buildings().get(t[1])
                if known is None:
                    return 400, {"ok": False, "code": "unknown_building"}
                if t[2] > known["doors"]:
                    return 400, {"ok": False, "code": "bad_door"}
        if project is not None and size is not None:
            why = bridge.check(project)
            if why:
                return 400, {"ok": False, "code": "refused", "error": why}
            code, info = bridge.set_remote_plan(STORAGE, target, size, project)
        else:
            code, info = bridge.set_remote_order(STORAGE, target, size)
    except (SystemExit, ValueError, OSError) as e:
        return 500, {"ok": False, "code": "write_failed", "error": plain_error(e)}
    if code:
        return 400, {"ok": False, "code": code}
    return 200, dict(info, ok=True)


def parking_state():
    try:
        return 200, dict(bridge.get_parkings(STORAGE), ok=True, running=bool(running()))
    except (SystemExit, ValueError, OSError) as e:
        return 200, {"ok": False, "error": plain_error(e)}


def parking_send(target, plan):
    """Leaves (or, with None, takes back) the plan of a parking or of a garage. The refusals are those of bridge.set_parking_plan."""
    busy = running()
    if busy:
        return 409, {"ok": False, "code": "unknown" if busy == "unknown" else "running"}
    try:
        code, info = bridge.set_parking_plan(STORAGE, target, plan)
    except (SystemExit, ValueError, OSError) as e:
        return 500, {"ok": False, "code": "write_failed", "error": plain_error(e)}
    if code:
        return 400, {"ok": False, "code": code}
    return 200, dict(info, ok=True)


def villa_state():
    try:
        return 200, dict(bridge.get_villas(STORAGE), ok=True, running=bool(running()))
    except (SystemExit, ValueError, OSError) as e:
        return 200, {"ok": False, "error": plain_error(e)}


def villa_send(target, plan, over=None):
    """Leaves (or, with None, takes back) the plan of a villa. The refusals are those of bridge.set_villa_plan. Another plan that waits is
    not replaced unless it is the one given as `over`: "waits", with that plan."""
    busy = running()
    if busy:
        return 409, {"ok": False, "code": "unknown" if busy == "unknown" else "running"}
    try:
        code, info = bridge.set_villa_plan(STORAGE, target, plan, over)
    except (SystemExit, ValueError, OSError) as e:
        return 500, {"ok": False, "code": "write_failed", "error": plain_error(e)}
    if code:
        return (409 if code == "waits" else 400), dict(info, ok=False, code=code)
    return 200, dict(info, ok=True)


def backup_list():
    try:
        return 200, {"ok": True, "backups": [{k: v for k, v in b.items() if k != "project"} for b in bridge.list_backups(backups_dir())]}
    except OSError as e:
        return 500, {"ok": False, "error": plain_error(e)}


def backup_get(bid):
    b = bridge.get_backup(backups_dir(), bid)
    return (200, dict(b, ok=True)) if b else (404, {"ok": False, "code": "unknown"})


def backup_restore(bid):
    b = bridge.get_backup(backups_dir(), bid)
    if not b:
        return 404, {"ok": False, "code": "unknown"}
    return game_send(b["project"], reason="restore")


def plain_error(e):
    """What the page is told of a failure: never a full path."""
    if isinstance(e, OSError):
        return e.strerror or type(e).__name__
    if isinstance(e, ValueError):              # what Python says of a file it cannot read helps nobody
        return "vcl.json is damaged. Nothing was changed. See TROUBLESHOOTING.md, \"vcl.json is damaged\""
    return str(e).replace(STORAGE, "vcl.json") if STORAGE else str(e)


class Handler(http.server.SimpleHTTPRequestHandler):
    timeout = 15                           # seconds without a byte: a stalled request does not keep a thread
    server_version, sys_version = "VCLStudio", ""

    def answer(self, status, value):
        body = json.dumps(value, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    # said here: Windows may have another idea of what a .svg file is
    extensions_map = dict(http.server.SimpleHTTPRequestHandler.extensions_map, **{".svg": "image/svg+xml"})

    def ours(self):
        """True when the request names this server as its host (a page of another site cannot fake that)."""
        port = self.server.server_address[1]
        return self.headers.get("Host", "").lower() in ("%s:%d" % (HOST, port), "localhost:%d" % port)

    def served(self):
        """The page's own files only (SERVED), wherever links or odd Windows names would lead."""
        if "\\" in urllib.parse.unquote(self.path):          # no file of the page; a browser could be sent to another computer
            return False
        try:
            real = os.path.realpath(self.translate_path(self.path))
            if os.path.isdir(real):
                real = os.path.join(real, "index.html")
            rel = os.path.relpath(real, os.path.realpath(HERE)).replace(os.sep, "/")
        except ValueError:                 # another drive, or a zero byte
            return False
        first = rel.split("/")[0] if "/" in rel else ""
        return ":" not in rel and os.path.isfile(real) and os.path.splitext(rel)[1].lower() in SERVED.get(first, ())

    def do_GET(self):
        if not self.ours():
            return self.send_error(403)
        path, _, query = self.path.partition("?")
        if path in ("/api/game", "/api/backups", "/api/buildings", "/api/remote", "/api/parking", "/api/villa"):
            if path == "/api/game":
                return self.answer(200, game_state())
            if path == "/api/remote":
                return self.answer(*remote_state())
            if path == "/api/parking":
                return self.answer(*parking_state())
            if path == "/api/villa":
                return self.answer(*villa_state())
            if path == "/api/buildings":
                return self.answer(*buildings_state())
            bid = urllib.parse.parse_qs(query).get("id", [""])[0]
            return self.answer(*(backup_get(bid) if bid else backup_list()))
        if self.kept_file() or not self.served():
            if path in ABSENT and not os.path.exists(os.path.join(HERE, *path.split("/")[1:])):
                return self.absent(*ABSENT[path])
            return self.send_error(404)        # the kept projects are only given through /api/backups
        return super().do_GET()

    def absent(self, kind, text):
        """A file the page asks for and this edition may be without: an empty one, not an error."""
        body = text.encode("ascii")
        self.send_response(200)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def kept_file(self):
        """True when the path asked is the folder of the kept projects, or anything in it."""
        try:
            asked = os.path.normcase(os.path.realpath(self.translate_path(self.path)))
        except ValueError:
            return True
        folder = os.path.normcase(os.path.realpath(os.path.join(HERE, "backups")))
        return asked == folder or asked.startswith(folder + os.sep)

    def do_HEAD(self):
        if not self.ours():
            return self.send_error(403)
        if self.kept_file() or not self.served():
            return self.send_error(404)
        return super().do_HEAD()

    def do_POST(self):
        try:
            n = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            n = -1
        # What was sent is read before any answer: refused unread, Windows cuts the connection and the refusal is never seen.
        sent = self.rfile.read(n) if 0 < n <= MAX_BODY else b""
        if self.path not in ("/api/game", "/api/restore", "/api/buildings", "/api/remote", "/api/parking", "/api/villa"):
            return self.send_error(405)
        port = self.server.server_address[1]
        origin = self.headers.get("Origin", "")
        if (not self.ours() or origin not in ("http://%s:%d" % (HOST, port), "http://localhost:%d" % port)
                or self.headers.get("X-VCL-Studio") != "1"
                or not self.headers.get("Content-Type", "").split(";")[0].strip().lower() == "application/json"):
            return self.send_error(403)
        if n <= 0 or n > MAX_BODY:
            return self.send_error(413)
        try:
            p = bridge.read_json(sent.decode("utf-8"))
        except (ValueError, RecursionError):
            return self.answer(400, {"ok": False, "code": "refused", "error": "not JSON"})
        try:
            with WRITES:
                status, value = self.change(p)
        except Exception as e:                 # a refusal the checks do not know yet: nothing was written, and it is said
            status, value = 500, {"ok": False, "code": "write_failed", "error": type(e).__name__}
        return self.answer(status, value)

    def change(self, p):
        if self.path == "/api/restore":
            return backup_restore(p.get("id") if isinstance(p, dict) else None)
        if self.path == "/api/buildings":
            if not isinstance(p, dict):
                return 400, {"ok": False, "code": "refused"}
            return buildings_send(p.get("building"), p.get("layout"))
        if self.path == "/api/remote":
            if not isinstance(p, dict):
                return 400, {"ok": False, "code": "refused"}
            return remote_send(p.get("target"), p.get("size"), p.get("project"))
        if self.path == "/api/parking":
            if not isinstance(p, dict) or "plan" not in p:
                return 400, {"ok": False, "code": "refused"}
            return parking_send(p.get("target"), p["plan"])
        if self.path == "/api/villa":
            if not isinstance(p, dict) or "plan" not in p:
                return 400, {"ok": False, "code": "refused"}
            return villa_send(p.get("target"), p["plan"], p.get("over"))
        if isinstance(p, dict) and "format" not in p and "project" in p:
            return game_send(p["project"], p.get("base"), p.get("force"))
        return game_send(p)

    def do_PUT(self):
        self.send_error(405)

    do_DELETE = do_PATCH = do_PUT

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        for name, value in HEADERS:
            self.send_header(name, value)
        super().end_headers()

    def log_message(self, *args):
        pass


class Server(http.server.ThreadingHTTPServer):
    # Windows would let a second Studio listen on the same port, and an older one could go on answering the page
    allow_reuse_address = os.name != "nt"
    # the page asks for some thirty files at once: with the usual 5 places in the queue, Windows refuses some of them
    # when several pages open together, and the page stays half loaded
    request_queue_size = 128
    daemon_threads = True


def make(port):
    return Server((HOST, port), functools.partial(Handler, directory=HERE))


def check():
    server = make(0)                       # any free port, this computer only
    port = server.server_address[1]
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        assert server.server_address[0] == HOST
        seen = {}
        for name in ("", "js/app.js", "js/vcl-project.js", "js/catalog-data.js", "js/properties-data.js", "js/buildings-data.js",
                     "lib/three.min.js", "studio.css", "icon.svg"):
            with urllib.request.urlopen("http://%s:%d/%s" % (HOST, port, name), timeout=10) as r:
                seen[name or "index.html"] = (r.status, len(r.read()))
        assert all(s == 200 and n > 500 for s, n in seen.values()), seen
        try:
            urllib.request.urlopen(urllib.request.Request("http://%s:%d/" % (HOST, port), data=b"x", method="POST"), timeout=10)
            raise AssertionError("the server accepted a POST")
        except urllib.error.HTTPError as e:
            assert e.code == 405
        many_check(port)
        absent_check(port)
        place_check()
        link_check(port)
        print("studio server: %d files served on %s only, game link checked on a scratch file, stopped" % (len(seen), HOST))
    finally:
        server.shutdown()
        server.server_close()
        thread.join(5)
    return 0


def many_check(port):
    """Several pages opened together ask for more than a hundred files at once: every one of them is answered."""
    wrong = []

    def ask():
        try:
            with urllib.request.urlopen("http://%s:%d/js/shapes.js" % (HOST, port), timeout=20) as r:
                if r.status != 200:
                    wrong.append(r.status)
        except OSError as e:
            wrong.append(str(e))
    threads = [threading.Thread(target=ask) for _ in range(100)]
    for t in threads:
        t.start()
    for t in threads:
        t.join(30)
    assert not wrong, "files refused when many are asked at once: %d, %s" % (len(wrong), wrong[0])


def absent_check(port):
    """What the public edition does not have is answered empty (no error in the page); anything else missing is still a 404."""
    for path, (kind, text) in ABSENT.items():
        with urllib.request.urlopen("http://%s:%d%s" % (HOST, port, path), timeout=10) as r:
            assert r.status == 200 and (os.path.exists(os.path.join(HERE, *path.split("/")[1:])) or (r.read().decode("ascii") == text and r.headers["Content-Type"] == kind)), path
    for path in ("/js/none.js", "/models/none.json", "/%5c%5cexample.com%5cshare", "/..%5cVERSION"):
        try:
            urllib.request.urlopen("http://%s:%d%s" % (HOST, port, path), timeout=10)
            raise AssertionError("the server gave " + path)
        except urllib.error.HTTPError as e:
            assert e.code == 404, (path, e.code)


def place_check():
    """The page is told whether the game's exchange file was found, and --storage refuses anything but that file."""
    global STORAGE
    import tempfile
    kept = STORAGE
    with tempfile.TemporaryDirectory() as d:
        try:
            for place, said in (("", "unset"), (os.path.join(d, "vcl.json"), "missing")):
                STORAGE = place
                assert game_state()["place"] == said, (said, game_state())
            with open(STORAGE, "w", encoding="utf-8") as f:
                f.write("{}")
            state = game_state()
            assert state["place"] == "ok" and d not in json.dumps(state), "the page must know that the file is there, not where"
            for text in ("", "{\"a\":", "[]", "{\"a\":NaN}", "{\"a\":" + "[" * 100000 + "]" * 100000 + "}"):       # damaged: said in words, and left as it is
                with open(STORAGE, "w", encoding="utf-8") as f:
                    f.write(text)
                state = game_state()
                assert not state["ok"] and "vcl.json" in state["error"] and "char" not in state["error"] and "scripts" not in state["error"] and os.path.basename(d) not in state["error"], state
                with open(STORAGE, encoding="utf-8") as f:
                    assert f.read() == text
        finally:
            STORAGE = kept
        assert said_place('"%s"' % os.path.join(d, "vcl.json")) == (os.path.join(d, "vcl.json"), "")
        assert said_place(os.path.join(d, "save.json"))[0] == "" and said_place(os.path.join(d, "none", "vcl.json"))[0] == ""


def parking_check(call, good):
    """The parkings on the scratch file: what the game told is read, damaged rows are left out, a plan is left only for one the
    player owns, never while the game runs, it can be taken back, and nothing else in the file moves."""
    global running

    def stored():
        with open(STORAGE, encoding="utf-8") as f:
            return bridge.opened(json.load(f))

    def write(data):
        with open(STORAGE, "w", encoding="utf-8") as f:
            json.dump(data, f)

    plan, other = "VP1|a|A|private|1|500,840,315|compact||||-||||;;||1", "VP1|b|B|private|1|600,840,315|compact||||-||||;;||2"
    send = lambda target, text, headers=good: call("POST /api/parking", {"target": target, "plan": text}, headers)
    status, state = call("GET /api/parking")
    assert status == 200 and state["ok"] and state["mode"] is None and state["parkings"] == {} and state["waiting"] == {}, state
    assert send("garage.1", plan)[1]["code"] == "no_report"
    before = stored()
    data = dict(before)
    data[bridge.PARKINGS_KEY] = {"mode": "real", "parkings": {"pk_borough": "1|8|residential|The Borough", "garage.1": "1|2|private|Garage 1", "garage.2": "0|1|private|Garage 2",
                                                              "garage.0": "1|2|private|x", "pk_Bad Id": "1|2|private|x", "garage.3": "1|2|private|a|b", "garage.4": 7}, "plans": {"garage.1": other, "garage.2": "no", "garage.9": plan}}
    data[bridge.PARKING_STATUS_KEY] = {"garage.1": "applied|2", "pk_borough": "refused|fewer|3", "garage.2": "flying|x", "Bad": "applied|1"}
    write(data)
    state = call("GET /api/parking")[1]
    assert sorted(state["parkings"]) == ["garage.1", "garage.2", "pk_borough"], state
    assert state["parkings"]["pk_borough"] == {"owned": True, "places": 8, "kind": "residential", "name": "The Borough"}, state
    assert state["plans"] == {"garage.1": other} and state["status"] == {"garage.1": "applied|2", "pk_borough": "refused|fewer|3"}, state
    for target, text, code in (("garage.0", plan, "bad_target"), (3, plan, "bad_target"), ("pk_", plan, "bad_target"), ("garage.1", "hello", "bad_plan"), ("garage.1", 5, "bad_plan"), ("garage.1", "VP1|" + "x" * 5000, "bad_plan"),
                               ("garage.1", "VP1|a\nb", "bad_plan"), ("garage.7", plan, "unknown_parking"), ("garage.2", plan, "not_owned")):
        status, res = send(target, text)
        assert status == 400 and res["code"] == code, (target, code, res)
    assert call("POST /api/parking", {"target": "garage.1"}, good)[1]["code"] == "refused"          # no plan said: not a way to take one back
    assert send("garage.1", plan, dict(good, Origin="http://example.com"))[0] == 403
    running = lambda: True
    status, res = send("garage.1", plan)
    assert status == 409 and res["code"] == "running", res
    running = lambda: False
    assert stored() == data, "a refused plan was written"
    assert send("garage.1", other)[1]["changed"] is True and send("garage.1", plan)[1]["changed"] is True and send("garage.1", plan)[1]["changed"] is False
    assert send("pk_borough", other)[0] == 200
    after = stored()
    assert after.pop(bridge.PARKING_PLANS_KEY) == {"mode": "real", "plans": {"garage.1": plan, "pk_borough": other}} and after == data, after
    assert call("GET /api/parking")[1]["waiting"] == {"garage.1": plan, "pk_borough": other}
    assert send("garage.1", None)[1]["changed"] is True and send("pk_borough", None)[1]["changed"] is True and stored() == data
    # plans left for the other game (trial) are neither shown nor kept
    data[bridge.PARKING_PLANS_KEY] = {"mode": "trial", "plans": {"garage.1": other}}
    write(data)
    assert call("GET /api/parking")[1]["waiting"] == {}
    assert send("pk_borough", plan)[0] == 200 and stored()[bridge.PARKING_PLANS_KEY] == {"mode": "real", "plans": {"pk_borough": plan}}
    # trial mode on: the trial game's own copy, the real one does not move
    data = stored()
    data[bridge.TRIAL_KEY] = {"on": True}
    data[bridge.PARKINGS_KEY + "_trial"] = {"mode": "trial", "parkings": {"garage.1": "1|2|private|Trial"}}
    write(data)
    assert send("garage.1", plan)[0] == 200
    after = stored()
    assert after.pop(bridge.PARKING_PLANS_KEY + "_trial") == {"mode": "trial", "plans": {"garage.1": plan}} and after == data, after
    write(before)


def villa_check(call, good):
    """The villas on the scratch file: a game that never told of villas gets nothing; else as for the parkings."""
    global running

    def stored():
        with open(STORAGE, encoding="utf-8") as f:
            return bridge.opened(json.load(f))

    def write(data):
        with open(STORAGE, "w", encoding="utf-8") as f:
            json.dump(data, f)

    plan, other = "VV1|coastal|Mine|=|=|=|=|=|=|=|=|=|=|=|1", "VV1|suburban|Other|=|=|=|=|=|=|=|=|=|=|=|2"
    send = lambda target, text, headers=good: call("POST /api/villa", {"target": target, "plan": text}, headers)
    before = stored()
    status, state = call("GET /api/villa")
    assert status == 200 and state["ok"] and state["mode"] is None and state["villas"] == {} and state["waiting"] == {}, state
    assert send("villa.1", plan)[1]["code"] == "no_report" and stored() == before
    data = dict(before)
    data[bridge.VILLAS_KEY] = {"mode": "real", "villas": {"villa.1": "1|2|26x36|Seaside", "villa.hills": "0|3|28x38|Hills", "villa.X": "1|2|26x36|x", "villa.3": "1|2|26|x", "garage.1": "1|2|26x36|x", "villa.4": 7}, "plans": {"villa.1": other, "villa.hills": "no"}}
    data[bridge.VILLA_STATUS_KEY] = {"villa.1": "refused|plan", "villa.hills": "flying"}
    write(data)
    state = call("GET /api/villa")[1]
    # Several plans kept in the game: the one that is built is told by its number, the text is where they are kept.
    kept = dict(data)
    kept[bridge.VILLAS_KEY] = dict(data[bridge.VILLAS_KEY], plans={"villa.1": "@2", "villa.hills": "@7"}, worth={"villa.1": 2500000, "villa.hills": "x"})
    kept[bridge.VILLA_KEPT_KEY] = {"villa.1": [plan, "+" + other, "no"], "villa.hills": plan, "garage.1": [plan]}
    kept[bridge.VILLA_STATUS_KEY] = {"villa.1": "refused|plan|" + "A long sentence that says why. " * 6}
    write(kept)
    many = call("GET /api/villa")[1]
    assert many["plans"] == {"villa.1": other} and many["designs"] == {"villa.1": [plan, other], "villa.hills": [plan]} and many["worth"] == {"villa.1": 2500000}, many
    assert many["status"] == {"villa.1": kept[bridge.VILLA_STATUS_KEY]["villa.1"]}, many["status"]
    write(data)
    assert state["villas"] == {"villa.1": {"owned": True, "levels": 2, "w": 26, "d": 36, "name": "Seaside"}, "villa.hills": {"owned": False, "levels": 3, "w": 28, "d": 38, "name": "Hills"}}, state
    assert state["plans"] == {"villa.1": other} and state["status"] == {"villa.1": "refused|plan"}, state
    for target, text, code in (("garage.1", plan, "bad_target"), (3, plan, "bad_target"), ("villa.", plan, "bad_target"), ("villa.1", "VP1|x", "bad_plan"), ("villa.1", 5, "bad_plan"), ("villa.1", "VV1|" + "x" * 5000, "bad_plan"),
                               ("villa.7", plan, "unknown_villa"), ("villa.hills", plan, "not_owned")):
        status, res = send(target, text)
        assert status == 400 and res["code"] == code, (target, code, res)
    assert call("POST /api/villa", {"target": "villa.1"}, good)[1]["code"] == "refused"
    assert send("villa.1", plan, dict(good, Origin="http://example.com"))[0] == 403
    running = lambda: True
    assert send("villa.1", plan)[1]["code"] == "running"
    running = lambda: False
    assert stored() == data, "a refused plan was written"
    assert send("villa.1", plan)[1]["changed"] is True and send("villa.1", plan)[1]["changed"] is False
    after = stored()
    assert after.pop(bridge.VILLA_PLANS_KEY) == {"mode": "real", "plans": {"villa.1": plan}} and after == data, after
    assert call("GET /api/villa")[1]["waiting"] == {"villa.1": plan}
    # Another page sends: what waits is only replaced when that page names it.
    status, res = send("villa.1", other)
    assert status == 409 and res["code"] == "waits" and res["waiting"] == plan and stored()[bridge.VILLA_PLANS_KEY]["plans"] == {"villa.1": plan}, res
    assert call("POST /api/villa", {"target": "villa.1", "plan": other, "over": other + "9"}, good)[1]["code"] == "waits"
    assert call("POST /api/villa", {"target": "villa.1", "plan": other, "over": plan}, good)[1]["changed"] is True
    assert send("villa.1", None)[1]["changed"] is True and stored() == data
    write(before)


def remote_check(call, good):
    """The homes at doors on the scratch file: what the game told is read, an order is left only for a home that
    may change or a door of a known building, never while the game runs, and it can be taken back."""
    global running

    def stored():
        with open(STORAGE, encoding="utf-8") as f:
            return bridge.opened(json.load(f))

    def write(data):
        with open(STORAGE, "w", encoding="utf-8") as f:
            json.dump(data, f)

    site = sorted(k for k, b in known_buildings().items() if b["doors"] >= 2)[0]
    doors = known_buildings()[site]["doors"]
    status, state = call("GET /api/remote")
    assert status == 200 and state["ok"] and state["mode"] is None and state["homes"] == {} and state["orders"] == {}, state
    # the game has not told its homes yet: nothing can be ordered
    status, res = call("POST /api/remote", {"target": "remote.1", "size": "800x600"}, good)
    assert status == 400 and res["code"] == "unknown_home", (status, res)
    status, res = call("POST /api/remote", {"target": site + "@1", "size": "800x600"}, good)
    assert status == 400 and res["code"] == "no_report", (status, res)
    data = stored()
    data[bridge.REMOTE_HOMES_KEY] = {"mode": "real", "homes": {
        "remote.1": "800x650|0|-|Private home 1", "remote.2": "1200x1000|1|" + site + "|Loft 2",
        "remote.x": "800x600|0|-|x", "remote.3": "800|0|-|x", "remote.4": 7}}
    data[bridge.REMOTE_STATUS_KEY] = {"remote.1": "applied|800x650", site + "@1": "refused|too_close|900x700", "remote.2": "flying|x", "Bad": "applied|1"}
    write(data)
    state = call("GET /api/remote")[1]
    assert state["mode"] == "real" and sorted(state["homes"]) == ["remote.1", "remote.2"], state
    assert state["homes"]["remote.1"] == {"w": 800, "d": 650, "owned": False, "site": None, "name": "Private home 1"}, state
    # where a home stands comes from the game's own list, when it is readable
    data[bridge.REMOTE_LIST_KEY] = {"format": 1, "homes": [{"n": 1, "x": 10.5, "y": -3, "z": 2}, {"n": 2, "x": "10", "y": 1, "z": 2}, {"n": 9, "x": 1, "y": 1, "z": 1}, 7]}
    write(data)
    placed = call("GET /api/remote")[1]["homes"]
    assert placed["remote.1"] == dict(state["homes"]["remote.1"], x=10.5, y=-3, z=2) and placed["remote.2"] == state["homes"]["remote.2"] and len(placed) == 2, placed
    del data[bridge.REMOTE_LIST_KEY]
    write(data)
    assert state["homes"]["remote.2"]["owned"] is True and state["homes"]["remote.2"]["site"] == site, state
    assert state["status"] == {"remote.1": "applied|800x650", site + "@1": "refused|too_close|900x700"}, state
    # the guards of every write, then what an order may be
    assert call("POST /api/remote", {"target": "remote.1", "size": "1000x800"}, dict(good, Origin="http://example.com"))[0] == 403
    for target, size, code in (("remote.1", "1010x800", "bad_size"), ("remote.1", "200x800", "bad_size"), ("remote.1", "800x2550", "bad_size"),
                               ("remote.1", 800, "bad_size"), ("remote.9", "800x600", "unknown_home"), ("remote.2", "800x600", "owned"),
                               ("Remote.1", "800x600", "bad_target"), (site + "@5", "800x600", "bad_target"), (site, "800x600", "bad_target"),
                               ("nowhere.at.all@1", "800x600", "unknown_building")):
        status, res = call("POST /api/remote", {"target": target, "size": size}, good)
        assert status == 400 and res["code"] == code, (target, size, status, res)
    if doors < 4:
        status, res = call("POST /api/remote", {"target": "%s@%d" % (site, doors + 1), "size": "800x600"}, good)
        assert status == 400 and res["code"] == "bad_door", (status, res)
    assert bridge.REMOTE_ORDERS_KEY not in stored(), "a refused order was written"
    running = lambda: True
    status, res = call("POST /api/remote", {"target": "remote.1", "size": "1000x800"}, good)
    assert status == 409 and res["code"] == "running", (status, res)
    assert bridge.REMOTE_ORDERS_KEY not in stored(), "written while the game runs"
    running = lambda: False
    status, res = call("POST /api/remote", {"target": "remote.1", "size": "1000x800"}, good)
    assert status == 200 and res["ok"] and res["changed"] and res["mode"] == "real" and res["previous"] is None, (status, res)
    status, res = call("POST /api/remote", {"target": site + "@1", "size": "900x700"}, good)
    assert status == 200 and res["changed"], (status, res)
    data = stored()
    assert data["other"] == 1 and data[bridge.REMOTE_ORDERS_KEY] == {"mode": "real", "orders": {"remote.1": "1000x800", site + "@1": "900x700"}}, data
    assert call("GET /api/remote")[1]["orders"] == {"remote.1": "1000x800", site + "@1": "900x700"}
    # a plan sent with an order waits in the exchange under the order's own target, written with it; a plan made
    # for another target, or a damaged one, is refused and nothing is written; taking the order back takes the plan
    plan = {"format": "vcl-project", "version": 2, "property": {"id": site + "@2", "name": "T3"}, "frame": {"x": 0, "y": 0, "z": 0, "heading": 0},
            "zones": [], "floors": [], "models": ["chair"], "items": [[1, 1, 2, -1, 90, 0]], "walls": [[-5, 3, 5, 3, -1, "a", 1.6, 0.9]]}
    status, res = call("POST /api/remote", {"target": site + "@2", "size": "1000x800", "project": plan}, good)
    assert status == 200 and res["items"] == 1 and res["walls"] == 1 and res["replaced"] is False, (status, res)
    data = stored()
    assert data[bridge.REMOTE_ORDERS_KEY]["orders"][site + "@2"] == "1000x800" and data[bridge.KEY]["inbox"][site + "@2"]["items"] == [[1, 1, 2, -1, 90, 0]], data
    before = json.dumps(stored(), sort_keys=True)
    assert call("POST /api/remote", {"target": site + "@1", "size": "1000x800", "project": plan}, good)[1]["code"] == "other_property"
    assert call("POST /api/remote", {"target": site + "@2", "size": "1000x800", "project": {"format": "nope"}}, good)[1]["code"] == "refused"
    assert json.dumps(stored(), sort_keys=True) == before, "a refused plan was written"
    assert call("POST /api/remote", {"target": site + "@2", "size": None}, good)[1]["changed"] is True
    data = stored()
    assert site + "@2" not in data[bridge.KEY]["inbox"] and site + "@2" not in data[bridge.REMOTE_ORDERS_KEY]["orders"], data
    # the same order twice changes nothing; an order is taken back with null; the last one gone, the key goes
    assert call("POST /api/remote", {"target": "remote.1", "size": "1000x800"}, good)[1]["changed"] is False
    assert call("POST /api/remote", {"target": site + "@1", "size": None}, good)[1]["changed"] is True
    assert stored()[bridge.REMOTE_ORDERS_KEY]["orders"] == {"remote.1": "1000x800"}
    assert call("POST /api/remote", {"target": "remote.1", "size": None}, good)[1]["previous"] == "1000x800"
    assert bridge.REMOTE_ORDERS_KEY not in stored()
    # orders left for the other game (trial) are not shown, and are dropped when one is written for this game
    data = stored()
    data[bridge.REMOTE_ORDERS_KEY] = {"mode": "trial", "orders": {"remote.1": "600x600"}}
    write(data)
    assert call("GET /api/remote")[1]["orders"] == {}
    assert call("POST /api/remote", {"target": "remote.1", "size": "850x650"}, good)[0] == 200
    assert stored()[bridge.REMOTE_ORDERS_KEY] == {"mode": "real", "orders": {"remote.1": "850x650"}}
    # the game read them and emptied the key its own way: nothing waits any more
    data = stored()
    data[bridge.REMOTE_ORDERS_KEY] = {"mode": "real"}
    write(data)
    assert call("GET /api/remote")[1]["orders"] == {}
    # trial mode on: the Studio talks to the trial game's own copy, the real game's values do not move
    data = stored()
    data[bridge.TRIAL_KEY] = {"on": True}
    data[bridge.REMOTE_HOMES_KEY + "_trial"] = {"mode": "trial", "homes": {"remote.1": "900x700|0|-|Trial"}}
    write(data)
    state = call("GET /api/remote")[1]
    assert state["mode"] == "trial" and state["homes"]["remote.1"]["name"] == "Trial", state
    assert call("POST /api/remote", {"target": "remote.1", "size": "850x650"}, good)[0] == 200
    after = stored()
    assert after[bridge.REMOTE_ORDERS_KEY + "_trial"] == {"mode": "trial", "orders": {"remote.1": "850x650"}}, after
    assert {k: v for k, v in after.items() if k != bridge.REMOTE_ORDERS_KEY + "_trial"} == data, "the real game's values moved"
    data = stored()
    for k in (bridge.REMOTE_ORDERS_KEY, bridge.REMOTE_HOMES_KEY, bridge.REMOTE_STATUS_KEY):
        data.pop(k, None)
        data.pop(k + "_trial", None)
    data.pop(bridge.TRIAL_KEY, None)
    write(data)


def link_check(port):
    """The game link on a scratch exchange file: read, the guards, a send, and the refusal while the game runs."""
    global STORAGE, running, BACKUPS
    import tempfile
    kept = STORAGE, running, BACKUPS
    base = "http://%s:%d" % (HOST, port)
    project = {"format": "vcl-project", "version": 1, "property": {"id": "test.flat", "name": "Test"},
               "frame": {"x": 0, "y": 0, "z": 0, "heading": 0}, "zones": [], "floors": [],
               "models": ["prop_test"], "items": [[1, 1, 2, 0, 90, 0]]}

    def call(method, body=None, headers=None):
        method, _, where = method.partition(" ")
        req = urllib.request.Request(base + (where or "/api/game"), method=method, headers=headers or {},
                                     data=None if body is None else json.dumps(body).encode("utf-8"))
        try:
            with urllib.request.urlopen(req, timeout=10) as r:
                return r.status, json.loads(r.read().decode("utf-8"))
        except urllib.error.HTTPError as e:
            raw = e.read().decode("utf-8", "replace")
            return e.code, (json.loads(raw) if raw.startswith("{") else None)

    good = {"Content-Type": "application/json", "X-VCL-Studio": "1", "Origin": base}
    with tempfile.TemporaryDirectory() as d:
        STORAGE = os.path.join(d, "vcl.json")
        BACKUPS = ""                              # next to the scratch file, never the real folder
        try:
            running = lambda: False
            with open(STORAGE, "w", encoding="utf-8") as f:
                json.dump({bridge.KEY: {"outbox": {"test.flat": project}, "inbox": {}}, "other": 1}, f)
            assert call("GET")[1]["link"] == LINK >= 2, "the page would send nothing through this server"
            status, state = call("GET")
            assert status == 200 and state["ok"] and list(state["projects"]) == ["test.flat"] and not state["running"], state
            # how homes are made in each building, as the game wrote it: damaged entries are left out
            with open(STORAGE, encoding="utf-8") as f:
                data = bridge.opened(json.load(f))
            data[bridge.METHODS_KEY] = {"tower_a": "remote|2", "tower_b": "unsupported|0", "tower_c": "flying|1", "Bad Id": "remote|1", "tower_d": 3}
            with open(STORAGE, "w", encoding="utf-8") as f:
                json.dump(data, f)
            status, sites = call("GET /api/buildings")
            assert status == 200 and sites["ok"] and sites["methods"] == {"tower_a": "remote|2", "tower_b": "unsupported|0"}, sites
            remote_check(call, good)
            parking_check(call, good)
            villa_check(call, good)
            assert call("POST", project, {"Content-Type": "application/json", "X-VCL-Studio": "1"})[0] == 403        # no origin
            assert call("POST", project, dict(good, Origin="http://example.com"))[0] == 403                          # another site
            assert call("POST", project, {"Content-Type": "application/json", "Origin": base})[0] == 403             # no header
            assert call("POST", dict(project, format="x"), good)[0] == 400                                           # not a project
            with open(STORAGE, encoding="utf-8") as f:
                assert bridge.opened(json.load(f))[bridge.KEY]["inbox"] == {}, "a refused send was written"
            running = lambda: True
            status, res = call("POST", project, good)
            assert status == 409 and res["code"] == "running", (status, res)
            running = lambda: "unknown"            # the list of programs could not be read: no write on a guess
            status, res = call("POST", project, good)
            assert status == 409 and res["code"] == "unknown", (status, res)
            with open(STORAGE, encoding="utf-8") as f:
                assert bridge.opened(json.load(f))[bridge.KEY]["inbox"] == {}, "written while the game runs"
            running = lambda: False
            status, res = call("POST", project, good)
            assert status == 200 and res["ok"] and res["items"] == 1, (status, res)
            with open(STORAGE, encoding="utf-8") as f:
                data = bridge.opened(json.load(f))
            assert data["other"] == 1 and data[bridge.KEY]["inbox"]["test.flat"]["items"] == [[1, 1, 2, 0, 90, 0]]
            state = call("GET")[1]
            assert state["waiting"] == ["test.flat"]
            rev = state["rev"]["test.flat"]
            assert rev == bridge.revision(project) == state["waiting_rev"]["test.flat"], state
            folder = os.path.join(d, "vcl-studio-backups")
            assert backups_dir() == folder
            # the first send replaced nothing that was waiting: only the game's own export was kept
            status, listed = call("GET /api/backups")
            assert status == 200 and [b["side"] for b in listed["backups"]] == ["outbox"] and "project" not in listed["backups"][0], listed
            # a second, different project replaces the waiting one: the waiting one is kept, the export is not kept twice
            second = dict(project, items=[[1, 3, 4, 0, 180, 0], [1, 5, 5, 0, 0, 1]])
            status, res = call("POST", {"project": second, "base": rev}, good)
            assert status == 200 and res["items"] == 2 and res["replaced"] and len(res["kept"]) == 1, (status, res)
            listed = call("GET /api/backups")[1]["backups"]
            assert [b["side"] for b in listed] == ["inbox", "outbox"] and listed[0]["id"] == res["kept"][0] and listed[0]["items"] == 1, listed
            assert call("GET /api/backups?id=" + listed[0]["id"])[1]["project"]["items"] == [[1, 1, 2, 0, 90, 0]]
            assert call("GET /api/backups?id=..%2Fvcl")[0] == 404 and call("GET /api/backups?id=nothing")[0] == 404
            # the kept projects are not served as plain files, and the same send twice keeps nothing more
            for plain in ("backups/", "backups/x.json.bak", "Backups/x", "%62ackups/x", "js/../backups/x", "./backups//x"):
                try:
                    urllib.request.urlopen(base + "/" + plain, timeout=10)
                    raise AssertionError("the server gave " + plain)
                except urllib.error.HTTPError as e:
                    assert e.code == 404, (plain, e.code)
            assert call("POST", {"project": second, "base": rev}, good)[1]["kept"] == []
            # the game exports the home again: a project started from the older export is refused as stale
            with open(STORAGE, encoding="utf-8") as f:
                data = bridge.opened(json.load(f))
            newer = dict(project, items=[[1, 9, 9, 0, 0, 0]])
            data[bridge.KEY]["outbox"]["test.flat"] = newer
            with open(STORAGE, "w", encoding="utf-8") as f:
                json.dump(data, f)
            third = dict(project, items=[])
            status, res = call("POST", {"project": third, "base": rev}, good)
            assert status == 409 and res["code"] == "stale" and res["rev"] == bridge.revision(newer), (status, res)
            with open(STORAGE, encoding="utf-8") as f:
                assert bridge.opened(json.load(f))[bridge.KEY]["inbox"]["test.flat"]["items"] == second["items"], "a stale send was written"
            status, res = call("POST", {"project": third, "base": rev, "force": True}, good)
            assert status == 200 and len(res["kept"]) == 2, (status, res)          # the waiting one and the newer export
            # restore: guarded like a send, refused while the game runs, and it keeps what it replaces
            first = [b for b in call("GET /api/backups")[1]["backups"] if b["side"] == "inbox" and b["items"] == 1][0]
            assert call("POST /api/restore", {"id": first["id"]}, dict(good, Origin="http://example.com"))[0] == 403
            running = lambda: True
            assert call("POST /api/restore", {"id": first["id"]}, good)[1]["code"] == "running"
            running = lambda: False
            assert call("POST /api/restore", {"id": "nothing"}, good)[0] == 404
            status, res = call("POST /api/restore", {"id": first["id"]}, good)
            assert status == 200 and res["items"] == 1 and len(res["kept"]) == 1, (status, res)
            with open(STORAGE, encoding="utf-8") as f:
                data = bridge.opened(json.load(f))
            assert data["other"] == 1 and data[bridge.KEY]["inbox"]["test.flat"]["items"] == [[1, 1, 2, 0, 90, 0]]
            assert data[bridge.KEY]["outbox"]["test.flat"] == newer, "a send changed what the game exported"
            # only the last KEEP projects of a home stay
            for i in range(bridge.KEEP + 3):
                assert call("POST", dict(project, items=[[1, i, 0, 0, 0, 0]]), good)[0] == 200
            assert len(os.listdir(folder)) == bridge.KEEP, os.listdir(folder)
            # another home never touches this one
            other = dict(project, property={"id": "other.flat", "name": "Other"})
            assert call("POST", other, good)[1]["kept"] == []
            with open(STORAGE, encoding="utf-8") as f:
                inbox = bridge.opened(json.load(f))[bridge.KEY]["inbox"]
            assert sorted(inbox) == ["other.flat", "test.flat"] and inbox["test.flat"]["items"] == [[1, bridge.KEEP + 2, 0, 0, 0, 0]]
            # building layouts: read, set, kept apart from everything else, removed; only buildings of the data
            known = known_buildings()
            assert known, "js/buildings-data.js gave no building"
            bid = sorted(b for b in known if known[b]["layouts"])[0]
            two = [t for t in known[bid]["layouts"] if "," in t.split("/")[1]]
            assert two, "no layout with two apartments in the data"
            status, st = call("GET /api/buildings")
            assert status == 200 and st["ok"] and st["layouts"] == {} and st["status"] == {} and st["running"] is False, st
            with open(STORAGE, encoding="utf-8") as f:
                before = bridge.opened(json.load(f))
            ask = {"building": bid, "layout": two[0]}
            assert call("POST /api/buildings", ask, {"Content-Type": "application/json", "X-VCL-Studio": "1"})[0] == 403      # no origin
            assert call("POST /api/buildings", ask, dict(good, Origin="http://example.com"))[0] == 403                    # another site
            assert call("POST /api/buildings", ask, {"Content-Type": "application/json", "Origin": base})[0] == 403         # no header
            for bad in ({"building": bid, "layout": "1/1:99/"}, {"building": bid, "layout": "1/1:1/; drop"}, {"building": bid, "layout": 7},
                        {"building": bid, "layout": two[0] + ",0"}, {"building": "nowhere", "layout": two[0]}, {"layout": two[0]}, [bid, two[0]]):
                status, res = call("POST /api/buildings", bad, good)
                assert status == 400 and not res["ok"], (bad, status, res)
            running = lambda: True
            status, res = call("POST /api/buildings", ask, good)
            assert status == 409 and res["code"] == "running", (status, res)
            running = lambda: False
            with open(STORAGE, encoding="utf-8") as f:
                assert bridge.opened(json.load(f)) == before, "a refused layout was written"
            status, res = call("POST /api/buildings", ask, good)
            assert status == 200 and res["ok"] and res["changed"] and res["previous"] is None and res["layout"] == two[0], (status, res)
            with open(STORAGE, encoding="utf-8") as f:
                data = bridge.opened(json.load(f))
            assert data[bridge.BUILDINGS_KEY] == {bid: two[0]}, "the layout is not at the top level, under the game's key"
            assert {k: v for k, v in data.items() if k != bridge.BUILDINGS_KEY} == before, "setting a layout touched another key"
            assert call("GET /api/buildings")[1]["layouts"] == {bid: two[0]}
            assert call("POST /api/buildings", ask, good)[1]["changed"] is False
            status, res = call("POST /api/buildings", {"building": bid, "layout": None}, good)
            assert status == 200 and res["changed"] and res["previous"] == two[0], (status, res)
            with open(STORAGE, encoding="utf-8") as f:
                assert bridge.opened(json.load(f)) == before, "removing the layout did not give the file back as it was"
            # a layout the page composed (not in the ready-made list) is accepted when its doors and rooms exist;
            # what can be told without geometry is refused, each with its reason
            doors, kits = known[bid]["doors"], known[bid]["kits"]
            assert doors >= 2 and kits >= 2, known[bid]
            custom = "1/1:%d,2:1/-123" % kits
            assert custom not in known[bid]["layouts"]
            for text, code in (("1/%d:1/" % (doors + 1), "bad_door"), ("1/0:1/", "bad_door"), ("1/1:%d/" % (kits + 1), "bad_kit"), ("1/1:0/", "bad_kit"),
                               ("1/1:1,1:2/-100", "twice"), ("1/1:1,2:1/", "parties"), ("1/1:1/-100", "parties"), ("1/1:1,2:1/-100,-200", "parties"),
                               ("2/1:1/", "bad_layout"), ("1//", "bad_layout"), ("1/1:1/\n", "bad_layout"), ("1/" + "1:1," * 40 + "1:1/", "bad_layout"),
                               (" " + custom, "bad_layout"), ("1/1:1,2:1/-1.5", "bad_layout")):
                status, res = call("POST /api/buildings", {"building": bid, "layout": text}, good)
                assert status == 400 and res == {"ok": False, "code": code}, (text, status, res)
            # custom rooms ("<door>:c<left>_<right>_<depth>", cm): the same path; shape, doors, no mixing, no party line
            free = "1/1:c-540_55_480,2:c-300_120_350/"
            for text, code in (("1/%d:c-300_300_400/" % (doors + 1), "bad_door"), ("1/0:c-300_300_400/", "bad_door"), ("1/1:c-300_300_400,2:1/-100", "mixed"),
                               ("1/1:1,2:c-300_300_400/", "mixed"), ("1/1:c-300_300_400,1:c-300_300_400/", "twice"), ("1/1:c-300_300_400/-100", "parties"),
                               ("1/1:c-3.0_300_400/", "bad_layout"), ("1/1:c-300_300/", "bad_layout"), ("1/1:c-300_300_-400/", "bad_layout"),
                               ("1/1:C-300_300_400/", "bad_layout"), ("1/1:c-300_300_400/\n", "bad_layout"), ("1/" + "1:c-300_300_400," * 9 + "1:c-300_300_400/", "bad_layout")):
                status, res = call("POST /api/buildings", {"building": bid, "layout": text}, good)
                assert status == 400 and res == {"ok": False, "code": code}, (text, status, res)
            with open(STORAGE, encoding="utf-8") as f:
                assert bridge.opened(json.load(f)) == before, "a refused layout was written"
            status, res = call("POST /api/buildings", {"building": bid, "layout": free}, good)
            assert status == 200 and res["ok"] and res["layout"] == free, (status, res)
            assert call("GET /api/buildings")[1]["layouts"] == {bid: free}
            status, res = call("POST /api/buildings", {"building": bid, "layout": None}, good)
            assert status == 200 and res["previous"] == free, (status, res)
            with open(STORAGE, encoding="utf-8") as f:
                assert bridge.opened(json.load(f)) == before, "removing the custom layout did not give the file back as it was"
            status, res = call("POST /api/buildings", {"building": "Not/a building", "layout": custom}, good)
            assert status == 400 and res["code"] == "unknown_building", (status, res)
            with open(STORAGE, encoding="utf-8") as f:
                assert bridge.opened(json.load(f)) == before, "a refused layout was written"
            status, res = call("POST /api/buildings", {"building": bid, "layout": custom}, good)
            assert status == 200 and res["ok"] and res["layout"] == custom, (status, res)
            # what the game said at its last start is passed on as it is; damaged entries are left out
            with open(STORAGE, encoding="utf-8") as f:
                data = bridge.opened(json.load(f))
            data[bridge.STATUS_KEY] = {bid: "applied|" + custom, "other.site": "refused|no_fit", "gone": "unknown|1/1:1/",
                                       "Bad Id": "applied|1/1:1/", "x": "done|1/1:1/", "y": 7, "z": "applied|" + "1" * 200}
            with open(STORAGE, "w", encoding="utf-8") as f:
                json.dump(data, f)
            st = call("GET /api/buildings")[1]
            assert st["status"] == {bid: "applied|" + custom, "other.site": "refused|no_fit", "gone": "unknown|1/1:1/"}, st
            assert st["layouts"] == {bid: custom}, st
            # a refusal comes with the text that was refused (three parts), up to the longest text a layout can be;
            # an empty report (the game started with no layout waiting) is an empty report
            longest = "1/" + ",".join(["1:1"] * 29) + "/-1"
            assert len(longest) == 120, len(longest)
            three = {bid: "refused|no_fit|" + custom, "other.site": "refused|party_order|" + longest, "third": "refused|damaged|"}
            for said in (three, {}):
                data[bridge.STATUS_KEY] = said
                with open(STORAGE, "w", encoding="utf-8") as f:
                    json.dump(data, f)
                assert call("GET /api/buildings")[1]["status"] == said, said
            # sending a layout never touches what the game wrote
            assert call("POST /api/buildings", {"building": bid, "layout": None}, good)[0] == 200
            with open(STORAGE, encoding="utf-8") as f:
                after = bridge.opened(json.load(f))
            assert after[bridge.STATUS_KEY] == data[bridge.STATUS_KEY] and bridge.BUILDINGS_KEY not in after, after
        finally:
            STORAGE, running, BACKUPS = kept


def said_place(text):
    """The exchange file given with --storage: (path, "") or ("", what is wrong with it)."""
    place = os.path.abspath(text.strip().strip('"'))
    if os.path.basename(place).lower() != "vcl.json":
        return "", "The exchange file of the game is called vcl.json (in <game folder>\\scripts\\.data). This is another file: " + os.path.basename(place)
    if not os.path.isdir(os.path.dirname(place)):
        return "", "There is no such folder. Start the game once with VCL, then try again."
    return place, ""


def is_studio(port):
    """Whether what answers on that port is a VCL Studio (and not another program)."""
    try:
        with urllib.request.urlopen("http://%s:%d/api/game" % (HOST, port), timeout=3) as r:
            return isinstance(json.loads(r.read().decode("utf-8")).get("link"), int)
    except (OSError, ValueError, AttributeError):
        return False


def main(argv=None):
    global STORAGE
    ap = argparse.ArgumentParser(prog="serve.py", description="Serves VCL Studio on this computer only, with its link to the game.")
    ap.add_argument("--port", type=int, default=PORT, help="another port than %d" % PORT)
    ap.add_argument("--open", action="store_true", help="open the page in the browser")
    ap.add_argument("--storage", metavar="VCL.JSON", help="where the game's exchange file is: <game folder>\\scripts\\.data\\vcl.json")
    ap.add_argument("--remember", action="store_true", help="with --storage: keep it for the next times (studio\\storage-path.txt)")
    ap.add_argument("--check", action="store_true", help="start, check the server on a scratch file, stop (used by the tests)")
    o = ap.parse_args(argv)
    if o.check:
        return check()
    if o.storage:
        place, wrong = said_place(o.storage)
        if wrong:
            print(wrong)
            return 1
        STORAGE = bridge.DEFAULT = place
        if o.remember:
            with open(os.path.join(HERE, "storage-path.txt"), "w", encoding="utf-8") as f:
                f.write(place + "\n")
    page = "http://%s:%d/" % (HOST, o.port)
    try:
        server = make(o.port)
    except (OSError, OverflowError):
        if is_studio(o.port):
            print("VCL Studio is already running in another window: " + page)
            if o.open:
                webbrowser.open(page)
                return 0
            print("Close that window, then start the Studio again.")
        else:
            print("Another program uses port %d. Start the Studio on another one:  python studio/serve.py --port 8790 --open" % o.port)
        return 1
    print("VCL Studio: %s   (Ctrl+C to stop, or close this window)" % page)
    print("Link with the game: " + ("ready." if os.path.exists(STORAGE) else "the game's exchange file is not there yet. Start the game once with VCL." if STORAGE
                                    else "not set. Run the VCL installer, or drop the game's scripts\\.data\\vcl.json on Start-VCL-Studio.cmd."))
    if o.open:
        webbrowser.open(page)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
