# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-FileCopyrightText: 2026 letilav0 (VISE)
# SPDX-License-Identifier: GPL-3.0-or-later AND MIT
"""Carries a VCL Studio project to the game and back, through the file VISE keeps for the VCL script.

The game and the Studio never talk to each other: they both read and write one JSON file, with the GAME CLOSED.

  python tools/studio_bridge.py status                       what is waiting in each direction
  python tools/studio_bridge.py push  <project.json>         Studio -> game (then in game: O > Furnishing > VCL Studio > Import)
  python tools/studio_bridge.py pull  <folder>               game -> Studio (after O > Furnishing > VCL Studio > Export this home to VCL Studio)
  python tools/studio_bridge.py backups                      the projects kept before each replacement, newest first
  python tools/studio_bridge.py restore <backup id>          puts a kept project back in the game's inbox (game closed)
  python tools/studio_bridge.py layouts                      how each building is shared between apartments, for the game
  python tools/studio_bridge.py layout <building> <text>     sets the layout of a building (game closed), e.g.
                                                             layout borough "1/1:4,2:1/-495"
                                                             layout borough "1/1:c-540_55_480/"   (a custom room)
  python tools/studio_bridge.py layout <building> default    removes it: the game goes back to its own default

  --file <path>      the storage file, when it is not at the usual place (see DEFAULT below)
  --backups <path>   where the kept projects are (default: studio/backups for the usual storage file, else a
                     "vcl-studio-backups" folder next to the storage file given)

Before a project replaces another one, what it replaces is kept: the project that was still waiting for the game
(inbox) and the home as the game last exported it (outbox, which the import will replace in game). The last
KEEP of them per home are kept as small files, outside the game's folder.

Building layouts are another value of the same storage file: the top-level key "vcl_buildings" =
{ "<building id>": "<layout text>" }, read by the game when it starts. This tool only checks the SHAPE of a
layout text; which layouts a building accepts is known by the game's code (and by VCL Studio's data, which
studio/serve.py checks before it writes).

The storage file's place and shape come from the VISE documentation (<scripts>/.data/<script>.json, one JSON
object, one key per stored value). This has NOT been checked against a real file yet: before writing, the tool
refuses anything that is not a JSON object, keeps every other key as it is, and leaves a dated copy of the
file next to it. Standard library only; no network.
"""
import argparse
import contextlib
import functools
import hashlib
import json
import os
import re
import shutil
import sys
import tempfile
import time



def saved_place():
    """Where the installer said the game's exchange file is (studio/storage-path.txt), or "". Nothing is guessed."""
    try:
        note = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "studio", "storage-path.txt")
        with open(note, encoding="utf-8-sig") as f:
            place = f.readline().strip()
        return place if os.path.isabs(place) and os.path.basename(place) == "vcl.json" else ""
    except (OSError, ValueError):
        return ""


DEFAULT = os.environ.get("VCL_STORAGE") or saved_place()          # or say it with --file
KEY = "vcl_studio"
TRIAL_KEY = "vcl_trial"                    # top-level: { "on": bool, ... }, written by tools/vcl_trial.py


def kept_key(data, key):
    """The name a shared value has in this file: while the game's trial mode is on, the trial game has its own copy
    (same name, "_trial" at the end), so nothing the Studio sends then can reach the homes of the real game."""
    t = data.get(TRIAL_KEY)
    return key + "_trial" if isinstance(t, dict) and t.get("on") is True else key

COPIES = 20              # dated copies of the storage file kept next to it
CAP = 64 * 1024          # VISE: bytes per script
SPARE = 2 * 1024         # bytes left free when copies go: the game writes there too
MAX_ITEMS = 400
KEEP = 10                # kept projects per home
BACKUP_FORMAT = "vcl-backup"
BUILDINGS_KEY = "vcl_buildings"            # top-level: the game reads vise.storage.get("vcl_buildings")
# A unit is "<door>:<ready-made room>" or "<door>:c<left>_<right>_<depth>" (a custom room: its edges from its own
# door and its depth, in centimetres). Used with fullmatch: no trailing newline.
LAYOUT_UNIT = r"\d+:(?:\d+|c-?\d+_-?\d+_\d+)"
LAYOUT_TEXT = re.compile(r"1/" + LAYOUT_UNIT + r"(?:," + LAYOUT_UNIT + r")*/(-?\d+(,-?\d+)*)?", re.ASCII)
BUILDING_ID = re.compile(r"[a-z0-9][a-z0-9_.-]{0,39}", re.ASCII)
STATUS_KEY = "vcl_buildings_status"        # top-level, written by the game at every start (even empty): what it did with each layout
STATUS_TEXT = re.compile(r"(applied|refused|unknown)\|[\x20-\x7e]{0,160}", re.ASCII)
STUDIO_BACKUPS = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "studio", "backups")


def _constant(name):
    raise ValueError("%s is not JSON" % name)


def read_json(text):
    """JSON as the game reads it: NaN and Infinity, which Python takes, are refused (they make the game's file unreadable)."""
    try:
        return json.loads(text, parse_constant=_constant)
    except RecursionError:
        raise ValueError("lists inside lists, too deep") from None


def _num(v, most=1e7):
    return isinstance(v, (int, float)) and not isinstance(v, bool) and v == v and abs(v) < most


def _text(v, most):
    return isinstance(v, str) and len(v) <= most and not any(ord(c) < 32 or ord(c) == 127 or 0xD800 <= ord(c) <= 0xDFFF for c in v)


def _shape(p):
    """The parts check() does not look at. Returns None, or why the project is refused."""
    prop, frame, finish = p["property"], p.get("frame"), p.get("finish")
    if not _text(prop["id"], 80) or not (prop.get("name") is None or _text(prop["name"], 80)):
        return "damaged (property)"
    if frame is not None and not (isinstance(frame, dict) and all(_num(frame.get(k, 0)) for k in ("x", "y", "z", "heading"))):
        return "damaged (frame)"
    if finish not in (None, [], {}) and not (isinstance(finish, dict) and all(_text(k, 40) and _text(v, 2000) for k, v in finish.items())):
        return "damaged (finish)"
    if p.get("lift") is not None and not _text(p["lift"], 10):
        return "damaged (lift)"
    rows = lambda key, most: p.get(key) in (None, {}) or isinstance(p[key], list) and len(p[key]) <= most
    if not rows("zones", 16) or not all(isinstance(z, dict) and all(_num(z.get(k)) for k in ("x", "y", "hx", "hy", "zmin", "zmax")) and _num(z.get("angle") or 0)
                                        and _text(z.get("kind") or "", 20) for z in p.get("zones") or []):
        return "damaged (zones)"
    if not rows("floors", 16) or not all(isinstance(f, dict) and _num(f.get("z")) and _num(f.get("height") or 2.8) and _text(f.get("name") or "", 80) for f in p.get("floors") or []):
        return "damaged (floors)"
    if not rows("natives", 200) or not all(isinstance(n, list) and 4 <= len(n) <= 7 and _text(n[0], 80) and all(_num(v) for v in n[1:5]) for n in p.get("natives") or []):
        return "damaged (natives)"
    if not rows("doors", 480) or not all(isinstance(d, list) and len(d) <= 8 and all(_num(v) or _text(v, 40) for v in d) for d in p.get("doors") or []):
        return "damaged (doors)"
    if not all(_num(v) for w in p.get("walls") or [] for i, v in enumerate(w) if i != 5) or not all(_text(w[5], 4) for w in p.get("walls") or []):
        return "damaged (walls)"
    try:
        if len(json.dumps(p.get("meta") or {}, allow_nan=False)) > 2000:
            return "damaged (meta)"
    except (ValueError, RecursionError):
        return "damaged (meta)"
    return None


def check(p):
    """The same refusals as the game (core/vcl_project.luau). Returns None, or why the project is refused."""
    if not isinstance(p, dict) or p.get("format") != "vcl-project":
        return "not a VCL project"
    v = p.get("version")
    if not _num(v) or v < 1:
        return "not a VCL project"
    if v > 2:                                   # 2 = 1 plus the player's partitions (walls)
        return "made by a newer VCL Studio"
    prop = p.get("property")
    if not isinstance(prop, dict) or not isinstance(prop.get("id"), str) or not prop["id"]:
        return "no property"
    # The game writes an empty Lua table as {} : an empty project has "items": {} and "models": {}.
    for key in ("models", "items", "zones", "floors"):
        if p.get(key) == {}:
            p[key] = []
    if p.get("walls") == {}:
        p["walls"] = []
    walls = p.get("walls")
    if walls is not None:
        # the player's partitions (version 2): the game checks each one; here, only the shape of the rows
        if not isinstance(walls, list) or len(walls) > 60:
            return "damaged (walls)"
        for w in walls:
            if not isinstance(w, list) or len(w) < 6 or (len(w) - 6) % 2 or not isinstance(w[5], str):
                return "damaged (walls)"
            if any(isinstance(v, bool) or not isinstance(v, (int, float)) for i, v in enumerate(w) if i != 5):
                return "damaged (walls)"
    models, items = p.get("models"), p.get("items")
    if not isinstance(models, list) or not isinstance(items, list):
        return "damaged"
    if len(items) > MAX_ITEMS or len(models) > MAX_ITEMS:
        return "more than %d items" % MAX_ITEMS
    for m in models:
        if not isinstance(m, str) or not m or len(m) > 80 or not all(c.isascii() and (c.isalnum() or c == "_") for c in m):
            return "a model name is refused"
    for it in items:
        if not isinstance(it, list) or len(it) < 5:
            return "damaged"
        mi = it[0]
        if isinstance(mi, bool) or not isinstance(mi, (int, float)) or not _num(mi) or mi != int(mi) or not 1 <= mi <= len(models):
            return "damaged"
        for x in it[1:5]:
            if isinstance(x, bool) or not isinstance(x, (int, float)) or x != x or abs(x) >= 1e7:
                return "damaged"
        if len(it) > 5 and (isinstance(it[5], bool) or not isinstance(it[5], int) or not 0 <= it[5] <= 63):
            return "damaged"
    return _shape(p)


M64 = (1 << 64) - 1


def model_hash(name):
    """The game's 64-bit model hash, as text ("0x" + 16 hex digits): MurmurHash3 x64-128 with seed 0, first
    half, of the name with A-Z lowered and backslashes read as slashes (what vise.mm3_64 gives in game)."""
    data = bytes(c + 32 if 65 <= c <= 90 else c for c in name.replace(chr(92), "/").encode("utf-8"))
    c1, c2 = 0x87C37B91114253D5, 0x4CF5AD432745937F
    rot = lambda x, r: ((x << r) | (x >> (64 - r))) & M64
    h1 = h2 = 0
    blocks = len(data) // 16
    for i in range(blocks):
        k1 = int.from_bytes(data[i * 16:i * 16 + 8], "little")
        k2 = int.from_bytes(data[i * 16 + 8:i * 16 + 16], "little")
        h1 ^= (rot((k1 * c1) & M64, 31) * c2) & M64
        h1 = ((rot(h1, 27) + h2) * 5 + 0x52DCE729) & M64
        h2 ^= (rot((k2 * c2) & M64, 33) * c1) & M64
        h2 = ((rot(h2, 31) + h1) * 5 + 0x38495AB5) & M64
    tail = data[blocks * 16:]
    if len(tail) > 8:
        h2 ^= (rot((int.from_bytes(tail[8:], "little") * c2) & M64, 33) * c1) & M64
    if tail:
        h1 ^= (rot((int.from_bytes(tail[:8], "little") * c1) & M64, 31) * c2) & M64
    h1 ^= len(data)
    h2 ^= len(data)
    h1 = (h1 + h2) & M64
    h2 = (h2 + h1) & M64

    def mix(k):
        k ^= k >> 33
        k = (k * 0xFF51AFD7ED558CCD) & M64
        k ^= k >> 33
        k = (k * 0xC4CEB9FE1A85EC53) & M64
        return k ^ (k >> 33)

    return "0x%016x" % ((mix(h1) + mix(h2)) & M64)


def name_natives(p, survey):
    """Adds to each of the game's own objects its model name and its box ([minx, miny, minz, maxx, maxy, maxz])
    when the public object survey knows the hash. survey: path of an objects.json ({"objects": [{name,
    archetype: {bb_min, bb_max}}]}). Returns how many were named. Display only: the game never reads this."""
    natives = p.get("natives")
    if not isinstance(natives, list) or not natives or not survey or not os.path.isfile(survey):
        return 0
    want = {str(n[0]).lower() for n in natives if isinstance(n, list) and n}
    with open(survey, "r", encoding="utf-8") as f:
        objects = json.load(f).get("objects", [])
    found = {}
    for o in objects:
        h = model_hash(str(o.get("name", "")))
        if h in want and h not in found:
            a = o.get("archetype") or {}
            lo, hi = a.get("bb_min"), a.get("bb_max")
            box = [round(float(v), 3) for v in lo + hi] if isinstance(lo, list) and isinstance(hi, list) and len(lo) == 3 and len(hi) == 3 else None
            found[h] = (o["name"], box)
    n = 0
    for nat in natives:
        hit = isinstance(nat, list) and nat and found.get(str(nat[0]).lower())
        if hit and len(nat) == 5:
            nat.append(hit[0])
            if hit[1]:
                nat.append(hit[1])
            n += 1
    return n


# ---- revisions and kept projects ---------------------------------------------------------------------------
def revision(p):
    """A short fingerprint of a project's content. Two projects with the same revision are the same project;
    the Studio uses it to notice that the game exported a home again since it loaded it."""
    return hashlib.sha1(json.dumps(p, sort_keys=True, ensure_ascii=True, separators=(",", ":")).encode("ascii")).hexdigest()[:16]


def backups_dir(storage, given=None):
    """Where the kept projects are. Never inside the game's folder for the usual storage file."""
    if given:
        return given
    if os.path.normcase(os.path.abspath(storage)) == os.path.normcase(os.path.abspath(DEFAULT)):
        return STUDIO_BACKUPS
    return os.path.join(os.path.dirname(os.path.abspath(storage)), "vcl-studio-backups")


def _safe(pid):
    return "".join(c if c.isalnum() or c in "._-" else "_" for c in pid)[:60]


def _read_backup(path):
    """One kept project as { id, at, side, reason, rev, property, name, items, walls, project }, or None."""
    try:
        with open(path, "r", encoding="utf-8") as f:
            b = json.load(f)
    except (OSError, ValueError):
        return None
    if not isinstance(b, dict) or b.get("format") != BACKUP_FORMAT or b.get("side") not in ("inbox", "outbox"):
        return None
    p = b.get("project")
    if check(p):
        return None
    walls = p.get("walls")
    return {"id": os.path.basename(path)[:-len(".json.bak")], "at": str(b.get("at", "")), "side": b["side"],
            "reason": str(b.get("reason", "")), "rev": revision(p), "property": p["property"]["id"],
            "name": str(p["property"].get("name") or p["property"]["id"]), "items": len(p["items"]),
            "walls": len(walls) if isinstance(walls, list) else None, "project": p}


def list_backups(folder):
    """The kept projects, newest first (the file names start with the date, then a counter)."""
    if not os.path.isdir(folder):
        return []
    out = []
    for name in sorted(os.listdir(folder), reverse=True):
        if name.endswith(".json.bak"):
            b = _read_backup(os.path.join(folder, name))
            if b:
                out.append(b)
    return out


def get_backup(folder, bid):
    """One kept project by its id, or None. The id is a plain file name: nothing outside the folder is read."""
    if not isinstance(bid, str) or not bid or len(bid) > 120 or any(not (c.isalnum() or c in "._-") for c in bid) or ".." in bid:
        return None
    path = os.path.join(folder, bid + ".json.bak")
    return _read_backup(path) if os.path.isfile(path) else None


def keep_backup(folder, side, p, reason):
    """Keeps one project (side: "inbox" = it was waiting for the game, "outbox" = the home as the game exported
    it). Nothing is written when the newest kept project of that home and side is the same one. Only the last
    KEEP of a home stay. Returns the id of the kept project, or None when it was already there."""
    pid, rev = p["property"]["id"], revision(p)
    mine = [b for b in list_backups(folder) if b["property"] == pid]
    for b in mine:
        if b["side"] == side:
            if b["rev"] == rev:
                return None
            break
    os.makedirs(folder, exist_ok=True)
    stamp, n = time.strftime("%Y%m%d-%H%M%S"), 0
    while True:
        bid = "%s-%02d.%s.%s" % (stamp, n, side, _safe(pid))
        path = os.path.join(folder, bid + ".json.bak")
        if not os.path.exists(path) and not any(x.startswith("%s-%02d." % (stamp, n)) for x in os.listdir(folder)):
            break
        n += 1
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        json.dump({"format": BACKUP_FORMAT, "version": 1, "at": time.strftime("%Y-%m-%dT%H:%M:%S"), "side": side,
                   "reason": reason, "project": p}, f, ensure_ascii=False, separators=(",", ":"))
    os.replace(tmp, path)
    for old in mine[KEEP - 1:]:                       # the new one counts
        try:
            os.remove(os.path.join(folder, old["id"] + ".json.bak"))
        except OSError:
            pass
    return bid


def put(storage, p, folder, reason="send", base=None, force=False):
    """Puts a checked project in the game's inbox, keeping first what it replaces.
    base: the revision of the game's export the project was started from; when the game has exported that home
    again since (another revision), nothing is written and "stale" is returned, unless force.
    Returns (None, info) on success, info = { id, items, kept: [backup ids], replaced: a project was waiting },
    or (code, info) when refused. Whether the game runs is the caller's business."""
    pid = p["property"]["id"]
    data = load(storage)
    b = box(data)
    out, waiting = b["outbox"].get(pid), b["inbox"].get(pid)
    out_ok, waiting_ok = out is not None and not check(out), waiting is not None and not check(waiting)
    if base and out_ok and revision(out) != base and not force:
        return "stale", {"rev": revision(out)}
    kept = []
    if waiting_ok and revision(waiting) != revision(p):
        kept.append(keep_backup(folder, "inbox", waiting, reason))
    if out_ok:
        kept.append(keep_backup(folder, "outbox", out, reason))
    b["inbox"][pid] = p
    data[kept_key(data, KEY)] = b
    save(storage, data)
    return None, {"id": pid, "items": len(p["items"]), "kept": [k for k in kept if k], "replaced": waiting is not None}


# ---- building layouts --------------------------------------------------------------------------------------
def layout_ok(text):
    """True when the text has the shape of a layout ("1/<door>:<room>,.../<party line in cm>,...", a room being
    a ready-made room number or a custom room "c<left>_<right>_<depth>" in cm). Whether a building accepts it is
    not known here."""
    return isinstance(text, str) and len(text) <= 120 and LAYOUT_TEXT.fullmatch(text) is not None


def layout_parts(text):
    """A well-formed layout text -> ([(door, room), ...], [party line in cm, ...]). None when it is not one.
    `room` is the number of a ready-made room, or (left, right, depth) in cm for a custom room."""
    if not layout_ok(text):
        return None
    _, units, parties = text.split("/")

    def unit(u):
        door, room = u.split(":")
        return (int(door), tuple(int(n) for n in room[1:].split("_")) if room.startswith("c") else int(room))
    return ([unit(u) for u in units.split(",")], [int(c) for c in parties.split(",")] if parties else [])


def get_layout_status(storage):
    """What the game said it did with the layouts at its last start: { building id: "applied|<text>" |
    "refused|<code>|<text sent>" | "unknown|<text>" } (older game files: "refused|<code>"). The game writes it at
    every start, even empty, so a report about a layout that is gone does not stay. Written by the game only;
    damaged entries are left out."""
    data = load(storage)
    value = data.get(kept_key(data, STATUS_KEY))
    if not isinstance(value, dict):
        return {}
    return {k: v for k, v in value.items() if isinstance(k, str) and BUILDING_ID.fullmatch(k) and isinstance(v, str) and STATUS_TEXT.fullmatch(v)}


METHODS_KEY = "vcl_site_methods"           # top-level, written by the game: how homes are made in a building
METHOD_TEXT = re.compile(r"(native|physical|remote|unverified|unsupported)\|[0-9]{1,3}", re.ASCII)


def get_site_methods(storage):
    """What the game says about its buildings: { building id: "<method>|<homes at its doors>" }, only for the
    buildings with a home at a door or marked as not usable. Written by the game only; damaged entries are left out."""
    value = load(storage).get(METHODS_KEY)
    if not isinstance(value, dict):
        return {}
    return {k: v for k, v in value.items() if isinstance(k, str) and BUILDING_ID.fullmatch(k) and isinstance(v, str) and METHOD_TEXT.fullmatch(v)}


# The homes at doors (the "remote" homes: a room of their own, reached from a door). Three top-level values, as
# core/vcl_remote_orders.luau describes them: the game tells which homes exist (REMOTE_HOMES_KEY), the Studio leaves
# orders with the game closed (REMOTE_ORDERS_KEY: a new size for the room of a home, or a new home at a door of a
# building), and the game says what it did with each once a save is loaded (REMOTE_STATUS_KEY), then empties the orders.
REMOTE_ORDERS_KEY = "vcl_remote_orders"
REMOTE_STATUS_KEY = "vcl_remote_orders_status"
REMOTE_HOMES_KEY = "vcl_remote_homes"
REMOTE_LIST_KEY = "vcl_remote"                     # the game's own list of these homes: only read, for where they are
REMOTE_HOME = re.compile(r"remote\.[1-9][0-9]{0,2}", re.ASCII)
REMOTE_DOOR = re.compile(r"([a-z0-9][a-z0-9_.-]{0,39})@([1-4])", re.ASCII)
REMOTE_SIZE = re.compile(r"([1-9][0-9]{2,3})x([1-9][0-9]{2,3})", re.ASCII)
REMOTE_HOME_TEXT = re.compile(r"([1-9][0-9]{2,3})x([1-9][0-9]{2,3})\|([01])\|(-|[a-z0-9][a-z0-9_.-]{0,39})\|([\x20-\x7e]{0,40})", re.ASCII)
REMOTE_STATUS_TEXT = re.compile(r"(applied|created|refused)\|[\x20-\x7e]{0,80}", re.ASCII)
REMOTE_MODES = ("real", "trial")
ROOM_MIN, ROOM_MAX, ROOM_STEP = 300, 2500, 50      # centimetres: what the game's shell builds (core/vcl_shell.luau)


def room_size(text):
    """A size text ("800x650": width x depth in cm) -> (800, 650), or None when the game would not build that room
    as written (3 to 25 m each way, on the half metre)."""
    m = REMOTE_SIZE.fullmatch(text) if isinstance(text, str) else None
    if not m:
        return None
    w, d = int(m.group(1)), int(m.group(2))
    if any(v < ROOM_MIN or v > ROOM_MAX or v % ROOM_STEP for v in (w, d)):
        return None
    return w, d


def remote_target(target):
    """("home", "remote.3") or ("door", building id, door number) for a target an order may name, else None."""
    if not isinstance(target, str):
        return None
    if REMOTE_HOME.fullmatch(target):
        return ("home", target)
    m = REMOTE_DOOR.fullmatch(target)
    return ("door", m.group(1), int(m.group(2))) if m else None


def get_remote(storage):
    """What the storage file holds about the homes at doors:
    { "mode": "real" | "trial" | None (the game has not said yet),
      "homes": { "remote.N": { "w": cm, "d": cm, "owned": bool, "site": building id or None, "name": text,
        and "x", "y", "z" where its entrance is, when the game's own list tells it } },
      "orders": { target: size text } (the ones waiting for that mode), "status": { target: what the game did } }.
    Damaged entries are left out."""
    data = load(storage)
    told = data.get(kept_key(data, REMOTE_HOMES_KEY))
    mode = told.get("mode") if isinstance(told, dict) and told.get("mode") in REMOTE_MODES else None
    homes = {}
    raw = told.get("homes") if isinstance(told, dict) else None
    for k, v in (raw.items() if isinstance(raw, dict) else []):
        m = REMOTE_HOME_TEXT.fullmatch(v) if isinstance(k, str) and REMOTE_HOME.fullmatch(k) and isinstance(v, str) else None
        if m:
            homes[k] = {"w": int(m.group(1)), "d": int(m.group(2)), "owned": m.group(3) == "1",
                        "site": None if m.group(4) == "-" else m.group(4), "name": m.group(5)}
    own = data.get(kept_key(data, REMOTE_LIST_KEY))
    raw = own.get("homes") if isinstance(own, dict) else None
    for h in (raw if isinstance(raw, list) else []):
        home = homes.get("remote.%s" % h.get("n")) if isinstance(h, dict) else None
        at = [h.get(k) for k in "xyz"] if home else []
        if at and all(isinstance(v, (int, float)) and not isinstance(v, bool) and abs(v) < 1e6 for v in at):
            home.update(zip("xyz", at))
    left = data.get(kept_key(data, REMOTE_ORDERS_KEY))
    raw = left.get("orders") if isinstance(left, dict) and mode and left.get("mode") == mode else None
    orders = {k: v for k, v in (raw.items() if isinstance(raw, dict) else []) if remote_target(k) and room_size(v)}
    said = data.get(kept_key(data, REMOTE_STATUS_KEY))
    status = {k: v for k, v in (said.items() if isinstance(said, dict) else [])
              if remote_target(k) and isinstance(v, str) and REMOTE_STATUS_TEXT.fullmatch(v)}
    waiting = data.get(kept_key(data, KEY), {}).get("inbox") if isinstance(data.get(kept_key(data, KEY)), dict) else None
    plans = sorted(k for k in (waiting if isinstance(waiting, dict) else {}) if isinstance(k, str) and remote_target(k))
    return {"mode": mode, "homes": homes, "orders": orders, "status": status, "plans": plans}


def set_remote_order(storage, target, text):
    """Leaves one order for the game (text: a size), or takes it back (text None). The order is written for the game
    the homes were told by (real or trial); orders left for the other one are dropped. Every other key of the file
    is kept; the file is copied first (see save). Returns (None, info) with info = { target, size, previous,
    changed, mode }, or (code, {}): "bad_target", "bad_size", "no_report" (the game has not told its homes yet: it
    must be started once with this version). Whether the game runs is the caller's business."""
    if not remote_target(target):
        return "bad_target", {}
    if text is not None and not room_size(text):
        return "bad_size", {}
    data = load(storage)
    told = data.get(kept_key(data, REMOTE_HOMES_KEY))
    mode = told.get("mode") if isinstance(told, dict) and told.get("mode") in REMOTE_MODES else None
    if not mode:
        return "no_report", {}
    left = data.get(kept_key(data, REMOTE_ORDERS_KEY))
    raw = left.get("orders") if isinstance(left, dict) and left.get("mode") == mode else None
    orders = {k: v for k, v in (raw.items() if isinstance(raw, dict) else []) if remote_target(k) and room_size(v)}
    previous = orders.get(target)
    info = {"target": target, "size": text, "previous": previous, "changed": previous != text, "mode": mode}
    if not info["changed"]:
        return None, info
    if text is None:
        orders.pop(target, None)
        if remote_target(target)[0] == "door":      # the plan left with the order goes with it
            b = box(data)
            if target in b["inbox"]:
                del b["inbox"][target]
                data[kept_key(data, KEY)] = b
    else:
        orders[target] = text
    if orders:
        data[kept_key(data, REMOTE_ORDERS_KEY)] = {"mode": mode, "orders": orders}
    else:
        data.pop(kept_key(data, REMOTE_ORDERS_KEY), None)
    save(storage, data)
    return None, info


def set_remote_plan(storage, target, text, p):
    """Leaves an order (a room size) and the plan to put in that room, in ONE write: the order as set_remote_order
    does, the plan in the exchange's inbox under the target itself. For a home that exists ("remote.N") the game
    finds it there as any project; for a new home at a door ("<building>@<door>") the game moves it to the home it
    creates (core/vcl_remote_orders.luau, Orders.plan). The plan must be a checked project whose property is the
    target. Returns (None, info) or (code, {}): "bad_target", "bad_size", "no_report", "refused", "other_property"."""
    if not remote_target(target):
        return "bad_target", {}
    if not room_size(text):
        return "bad_size", {}
    if check(p):
        return "refused", {}
    if p["property"]["id"] != target:
        return "other_property", {}
    data = load(storage)
    told = data.get(kept_key(data, REMOTE_HOMES_KEY))
    mode = told.get("mode") if isinstance(told, dict) and told.get("mode") in REMOTE_MODES else None
    if not mode:
        return "no_report", {}
    left = data.get(kept_key(data, REMOTE_ORDERS_KEY))
    raw = left.get("orders") if isinstance(left, dict) and left.get("mode") == mode else None
    orders = {k: v for k, v in (raw.items() if isinstance(raw, dict) else []) if remote_target(k) and room_size(v)}
    previous = orders.get(target)
    orders[target] = text
    data[kept_key(data, REMOTE_ORDERS_KEY)] = {"mode": mode, "orders": orders}
    b = box(data)
    replaced = target in b["inbox"]
    b["inbox"][target] = p
    data[kept_key(data, KEY)] = b
    save(storage, data)
    return None, {"target": target, "size": text, "previous": previous, "changed": True, "mode": mode,
                  "items": len(p["items"]), "walls": len(p.get("walls") or []), "replaced": replaced}


def get_layouts(storage):
    """The layouts the storage file holds for the game: { building id: layout text }. Damaged entries are
    left out (the game ignores them too)."""
    value = load(storage).get(BUILDINGS_KEY)
    if not isinstance(value, dict):
        return {}
    return {k: v for k, v in value.items() if isinstance(k, str) and BUILDING_ID.fullmatch(k) and layout_ok(v)}


def set_layout(storage, building, text):
    """Sets the layout of one building for the game, or removes it (text None: the game uses its default).
    Every other building and every other key of the file is kept; the file is copied first (see save).
    Returns (None, info) with info = { building, layout, previous, changed }, or (code, {}) when refused:
    "bad_building", "bad_layout". Whether the game runs is the caller's business."""
    if not isinstance(building, str) or not BUILDING_ID.fullmatch(building):
        return "bad_building", {}
    if text is not None and not layout_ok(text):
        return "bad_layout", {}
    data = load(storage)
    value = data.get(BUILDINGS_KEY)
    if not isinstance(value, dict):
        value = {}
    previous = value.get(building) if layout_ok(value.get(building)) else None
    info = {"building": building, "layout": text, "previous": previous, "changed": previous != text or (text is None and building in value)}
    if not info["changed"]:
        return None, info
    if text is None:
        value.pop(building, None)
    else:
        value[building] = text
    if value:
        data[BUILDINGS_KEY] = value
    else:
        data.pop(BUILDINGS_KEY, None)
    save(storage, data)
    return None, info


def programs():
    """(name, full path or "") of every running program, asked to Windows. Raises when the list cannot be read."""
    import ctypes
    from ctypes import wintypes

    class Entry(ctypes.Structure):
        _fields_ = [("size", wintypes.DWORD), ("usage", wintypes.DWORD), ("pid", wintypes.DWORD), ("heap", ctypes.c_size_t),
                    ("module", wintypes.DWORD), ("threads", wintypes.DWORD), ("parent", wintypes.DWORD), ("priority", wintypes.LONG),
                    ("flags", wintypes.DWORD), ("name", wintypes.WCHAR * 260)]

    k = ctypes.WinDLL("kernel32", use_last_error=True)
    k.CreateToolhelp32Snapshot.restype = k.OpenProcess.restype = wintypes.HANDLE
    k.CreateToolhelp32Snapshot.argtypes = [wintypes.DWORD, wintypes.DWORD]
    k.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
    k.Process32FirstW.argtypes = k.Process32NextW.argtypes = [wintypes.HANDLE, ctypes.POINTER(Entry)]
    k.QueryFullProcessImageNameW.argtypes = [wintypes.HANDLE, wintypes.DWORD, wintypes.LPWSTR, ctypes.POINTER(wintypes.DWORD)]
    k.CloseHandle.argtypes = [wintypes.HANDLE]
    snapshot = k.CreateToolhelp32Snapshot(2, 0)                 # every process
    if snapshot is None or snapshot == ctypes.c_void_p(-1).value:
        raise OSError("no list of programs")
    found, e = [], Entry()
    e.size = ctypes.sizeof(Entry)
    try:
        more = k.Process32FirstW(snapshot, ctypes.byref(e))
        while more:
            path = ""
            h = k.OpenProcess(0x1000, False, e.pid)             # limited information only
            if h:
                text, n = ctypes.create_unicode_buffer(32768), wintypes.DWORD(32768)
                if k.QueryFullProcessImageNameW(h, 0, text, ctypes.byref(n)):
                    path = text.value
                k.CloseHandle(h)
            found.append((e.name, path))
            more = k.Process32NextW(snapshot, ctypes.byref(e))
    finally:
        k.CloseHandle(snapshot)
    if not found:
        raise OSError("an empty list of programs")
    return found


def game_state(path=None, listing=None):
    """'running', 'closed', or 'unknown' when it cannot be told. The game is any program started from the folder that holds
    this exchange file (<game>/scripts/.data/vcl.json): no program name is assumed. A program Windows says nothing about
    (started as administrator, for instance) counts when that folder has a program of the same name. A file that is not in
    such a place is a copy: no game reads it. listing: replaces programs() in the tests."""
    path = os.path.abspath(path or DEFAULT) if (path or DEFAULT) else ""
    data = os.path.dirname(path)
    scripts = os.path.dirname(data)
    if os.path.basename(data).lower() != ".data" or os.path.basename(scripts).lower() != "scripts":
        return "closed"
    game = os.path.dirname(scripts)
    try:
        own = {f.lower() for f in os.listdir(game) if f.lower().endswith(".exe")}
        if not own:
            return "unknown"                # VISE lives beside the program that starts the game: not the right folder
        roots = {os.path.normcase(os.path.join(p, "")) for p in (game, os.path.realpath(game))}
        for name, full in (listing or programs)():
            if full:
                if any(os.path.normcase(f).startswith(r) for r in roots for f in (full, os.path.realpath(full))):
                    return "running"
            elif name.lower() in own:
                return "running"
    except Exception:
        return "unknown"
    return "closed"


def game_running(path=None):
    """False when the game is seen closed, True when it runs, and "unknown" (true as well) when that cannot be
    checked: a write is only made when the game is known to be closed, never on a guess."""
    state = game_state(path)
    return False if state == "closed" else (True if state == "running" else "unknown")


BUSY = {True: "The game is running: close it first, it would not see the change and could overwrite it.",
        "unknown": "Whether the game is running could not be checked: nothing was written. Is this the folder of the game?"}


def load(path):
    if not os.path.exists(path):
        return {}
    with open(path, "r", encoding="utf-8") as f:
        data = read_json(f.read())
    if not isinstance(data, dict):
        raise SystemExit("The storage file is not a JSON object: nothing was changed. (%s)" % path)
    return opened(data)


# ---- packed projects: the same texts as core/vcl_pack.luau ---------------------------------------------------
# VISE refuses to read the WHOLE file when one value holds more than 1024 elements: in the file, a project is a short
# table whose long lists are texts. Everything else in this tool works on ordinary projects.
NODES = 1024             # VISE: elements in one value
TEXT = 16 * 1024         # VISE: bytes in one text


def _cell(v):
    if isinstance(v, bool) or v is None:
        return "0"
    if isinstance(v, (int, float)):
        return "%d" % v if v == int(v) else repr(round(v, 6))
    return re.sub("[,;]", " ", str(v)) or " "


def _rows(rows, most=100):
    return ";".join(",".join(_cell(c) for c in row[:most]) for row in rows)


def _value(cell):
    try:
        v = float(cell)
    except ValueError:
        return cell
    return cell if v != v or v in (float("inf"), float("-inf")) else int(v) if v == int(v) else v


def _read(text, raw=None):
    """raw: the place of the cell that is a name or an identifier, kept letter for letter."""
    return [[c if i == raw else _value(c) for i, c in enumerate(c for c in line.split(",") if c)] for line in text.split(";") if line]


def close_project(p):
    if not isinstance(p, dict) or "packed" in p or not isinstance(p.get("items"), list) or not isinstance(p.get("models"), list):
        return p
    q = dict(p, packed=1, items=_rows(p["items"]), models=",".join(p["models"]))
    if isinstance(p.get("walls"), list):
        q["walls"] = _rows(p["walls"])
    if isinstance(p.get("doors"), list):
        q["doors"] = _rows(p["doors"])
    if isinstance(p.get("natives"), list):
        q["natives"] = _rows(p["natives"], 5)            # names and sizes are the Studio's own, added when it reads
    if isinstance(p.get("zones"), list):
        q["zones"] = _rows([[z.get("kind") or "interior", z["x"], z["y"], z["hx"], z["hy"], z.get("angle") or 0, z["zmin"], z["zmax"]] for z in p["zones"]])
    if isinstance(p.get("floors"), list):
        q["floors"] = _rows([[f["z"], f.get("height") or 2.8, f.get("name") or "Level %d" % (i + 1)] for i, f in enumerate(p["floors"])])
    return q


def open_project(q):
    if not isinstance(q, dict) or q.get("packed") != 1:
        return q
    p = {k: v for k, v in q.items() if k != "packed"}
    try:
        for k in ("items", "walls", "natives", "doors"):
            if isinstance(q.get(k), str):
                p[k] = _read(q[k], 0 if k == "natives" else None)
        for n in p.get("natives") or []:
            n[0] = str(n[0])
        if isinstance(q.get("models"), str):
            p["models"] = [m for m in q["models"].split(",") if m]
        if isinstance(q.get("zones"), str):
            p["zones"] = [dict(zip(("kind", "x", "y", "hx", "hy", "angle", "zmin", "zmax"), row)) for row in _read(q["zones"])]
        if isinstance(q.get("floors"), str):
            p["floors"] = [{"name": str(row[2]), "z": row[0], "height": row[1]} for row in _read(q["floors"], 2)]
    except (IndexError, TypeError, ValueError):
        return q                                          # damaged: check() refuses it as it stands
    return p


def _each(data, turn):
    out = dict(data)
    for key in (KEY, KEY + "_trial"):
        b = data.get(key)
        if isinstance(b, dict):
            out[key] = {k: {pid: turn(p) for pid, p in v.items()} if k in ("inbox", "outbox") and isinstance(v, dict) else v for k, v in b.items()}
    return out


def opened(data):
    return _each(data, open_project)


def nodes(v):
    return 1 + sum(nodes(x) for x in (v.values() if isinstance(v, dict) else v)) if isinstance(v, (dict, list)) else 1


def unreadable(data):
    """Why the game could not read this file back, or None."""
    for key, v in data.items():
        if nodes(v) > NODES:
            return "\"%s\" holds more than %d elements" % (key, NODES)
    stack = list(data.values())
    while stack:
        v = stack.pop()
        if isinstance(v, str) and len(v.encode("utf-8")) > TEXT:
            return "a text is longer than %d bytes" % TEXT
        if isinstance(v, (dict, list)):
            stack.extend(v.values() if isinstance(v, dict) else v)
    return None


def _written(data):
    return json.dumps(data, ensure_ascii=False, allow_nan=False, separators=(",", ":"))


def make_room(data):
    """The file is full: the copies the game made of the homes it was not in lately go, one by one, until it fits. The game makes each
    again at the next visit (core/vcl_studio_link.luau does the same). A home with a plan on its way keeps its copy. Changes data."""
    gone = []
    for key in (KEY, KEY + "_trial"):
        b = data.get(key)
        if not isinstance(b, dict) or not isinstance(b.get("outbox"), dict):
            continue
        out, inbox = dict(b["outbox"]), b.get("inbox") if isinstance(b.get("inbox"), dict) else {}
        recent = [x for x in b.get("recent") or [] if x in out] if isinstance(b.get("recent"), list) else []
        for pid in sorted(x for x in out if x not in recent) + recent[:0:-1]:
            if len(_written(data).encode("utf-8")) <= CAP - SPARE:
                break
            if pid in inbox:
                continue
            del out[pid]
            gone.append(pid)
            data[key] = dict(b, outbox=out, **({"recent": [x for x in recent if x in out]} if recent else {}))
    return gone


def save(path, data):
    data = _each(data, close_project)
    text = _written(data)
    if len(text.encode("utf-8")) > CAP and make_room(data):
        text = _written(data)
    if len(text.encode("utf-8")) > CAP:
        raise SystemExit("The file the game shares with the Studio has reached its limit (%d KB): nothing was written." % (CAP // 1024))
    why = unreadable(data)
    if why:
        raise SystemExit("The game could not read the file back (%s): nothing was written." % why)
    if not path or not os.path.isdir(os.path.dirname(os.path.abspath(path))):      # never a new folder: the game would not look there
        raise SystemExit("The folder of the storage file does not exist: nothing was written. Give the right place with --file or VCL_STORAGE.")
    if os.path.exists(path):
        stamp = time.strftime(".before-%Y%m%d-%H%M%S")
        n, copy = 0, path + stamp
        while os.path.exists(copy):          # two changes in the same second never share a copy
            n += 1
            copy = "%s%s-%d" % (path, stamp, n)
        shutil.copy2(path, copy)
        for old in sorted((x for x in os.listdir(os.path.dirname(path)) if x.startswith(os.path.basename(path) + ".before-")), reverse=True)[COPIES:]:
            with contextlib.suppress(OSError):
                os.remove(os.path.join(os.path.dirname(path), old))
    tmp = path + ".tmp"                    # one writer at a time: see locked()
    try:
        with open(tmp, "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, path)
    except BaseException:
        with contextlib.suppress(OSError):
            os.remove(tmp)
        raise


@contextlib.contextmanager
def locked(path, wait=10):
    """Only one program changes the storage file at a time (two Studios, or the Studio and this tool)."""
    if os.name != "nt":
        yield
        return
    import msvcrt
    # The lock is a file of the user's temporary folder, one per storage file: nothing is added next to the game's.
    key = hashlib.sha1(os.path.normcase(os.path.realpath(path)).encode("utf-8")).hexdigest()[:16]
    with open(os.path.join(tempfile.gettempdir(), "vcl-studio-%s.lock" % key), "a+b") as f:
        end = time.time() + wait
        while True:
            try:
                f.seek(0)
                msvcrt.locking(f.fileno(), msvcrt.LK_NBLCK, 1)
                break
            except OSError:
                if time.time() > end:
                    raise SystemExit("Another VCL tool is changing the storage file: nothing was written. Try again.")
                time.sleep(0.05)
        try:
            yield
        finally:
            f.seek(0)
            msvcrt.locking(f.fileno(), msvcrt.LK_UNLCK, 1)


def _one_at_a_time(change):
    @functools.wraps(change)
    def run(storage, *a, **k):
        with locked(storage):
            return change(storage, *a, **k)
    return run


# Parkings and private garages -------------------------------------------------------------------------------------
# The game tells what it has ("vcl_parkings"), the Studio leaves plans ("vcl_parking_plans"), the game says what it did with
# them ("vcl_parking_plans_status"). A plan is one line of text (core/vcl_parking_plan.luau, Plan.encode): only its shape is
# looked at here, the page and the game check what it says. A plan holds no price, no car and no right.
PARKINGS_KEY = "vcl_parkings"
PARKING_PLANS_KEY = "vcl_parking_plans"
PARKING_STATUS_KEY = "vcl_parking_plans_status"
PARKING_TARGET = re.compile(r"pk_[a-z0-9][a-z0-9_.-]{0,39}|garage\.[1-9][0-9]{0,2}", re.ASCII)
PARKING_TEXT = re.compile(r"([01])\|([0-9]{1,3})\|([a-z]{1,16})\|([\x20-\x7b\x7d\x7e]{0,40})", re.ASCII)
PARKING_STATUS_TEXT = re.compile(r"(applied|waiting|refused)\|[\x20-\x7e]{0,80}", re.ASCII)
PARKING_PLAN = re.compile(r"VP[0-9]{1,3}\|[\x20-\x7e]{1,4090}", re.ASCII)
MOST_PARKINGS, MOST_PLANS = 40, 24


def parking_target(target):
    return isinstance(target, str) and PARKING_TARGET.fullmatch(target) is not None


def parking_plan(text):
    return isinstance(text, str) and PARKING_PLAN.fullmatch(text) is not None


def _parking_rows(value, name, fits):
    rows = value.get(name) if isinstance(value, dict) else None
    return {k: v for k, v in (rows.items() if isinstance(rows, dict) else []) if parking_target(k) and fits(v)}


def _parking_mode(data):
    told = data.get(kept_key(data, PARKINGS_KEY))
    return told, told.get("mode") if isinstance(told, dict) and told.get("mode") in REMOTE_MODES else None


def _plans_waiting(data, mode):
    left = data.get(kept_key(data, PARKING_PLANS_KEY))
    return _parking_rows(left, "plans", parking_plan) if mode and isinstance(left, dict) and left.get("mode") == mode else {}


def get_parkings(storage):
    """{ "mode": "real" | "trial" | None (the game has not said yet), "parkings": { target: { "owned", "places", "kind", "name" } },
    "plans": { target: the plan it has now }, "waiting": { target: plan left for it }, "status": { target: text } }.
    Damaged entries are left out."""
    data = load(storage)
    told, mode = _parking_mode(data)
    parkings = {}
    for k, v in sorted(_parking_rows(told, "parkings", lambda v: isinstance(v, str) and PARKING_TEXT.fullmatch(v)).items())[:MOST_PARKINGS]:
        m = PARKING_TEXT.fullmatch(v)
        parkings[k] = {"owned": m.group(1) == "1", "places": int(m.group(2)), "kind": m.group(3), "name": m.group(4)}
    said = data.get(kept_key(data, PARKING_STATUS_KEY))
    status = _parking_rows({"said": said}, "said", lambda v: isinstance(v, str) and PARKING_STATUS_TEXT.fullmatch(v))
    return {"mode": mode, "parkings": parkings, "plans": {k: v for k, v in _parking_rows(told, "plans", parking_plan).items() if k in parkings},
            "waiting": _plans_waiting(data, mode), "status": status}


def set_parking_plan(storage, target, text):
    """Leaves one plan for the game, or takes it back (text None). Written for the game that told its parkings (real or trial);
    plans left for the other one are dropped. Every other key is kept, the file is copied first (see save). Returns (None, info)
    with info = { target, changed, mode }, or (code, {}): "bad_target", "bad_plan", "no_report", "unknown_parking", "not_owned",
    "too_many". Whether the game runs is the caller's business."""
    if not parking_target(target):
        return "bad_target", {}
    if text is not None and not parking_plan(text):
        return "bad_plan", {}
    data = load(storage)
    told, mode = _parking_mode(data)
    if not mode:
        return "no_report", {}
    if text is not None:
        row = _parking_rows(told, "parkings", lambda v: isinstance(v, str) and PARKING_TEXT.fullmatch(v)).get(target)
        if row is None:
            return "unknown_parking", {}
        if not row.startswith("1"):
            return "not_owned", {}
    plans = _plans_waiting(data, mode)
    info = {"target": target, "changed": plans.get(target) != text, "mode": mode}
    if not info["changed"]:
        return None, info
    if text is None:
        plans.pop(target, None)
    else:
        plans[target] = text
        if len(plans) > MOST_PLANS:
            return "too_many", {}
    if plans:
        data[kept_key(data, PARKING_PLANS_KEY)] = {"mode": mode, "plans": plans}
    else:
        data.pop(kept_key(data, PARKING_PLANS_KEY), None)
    save(storage, data)
    return None, info


# Villas of several storeys ----------------------------------------------------------------------------------------
# The same three-way talk as for the parkings: "vcl_villas" (what the game has), "vcl_villa_plans" (what the Studio leaves),
# "vcl_villa_plans_status". A game that does not know villas never writes the first one: nothing can be left for it then.
# A plan is one line of text (core/vcl_villa_plan.luau, Plan.encode): only its shape is looked at here.
VILLAS_KEY = "vcl_villas"
VILLA_PLANS_KEY = "vcl_villa_plans"
VILLA_STATUS_KEY = "vcl_villa_plans_status"
VILLA_KEPT_KEY = "vcl_villa_layouts"        # the plans the game keeps for each villa, "+" before one that was built: only read here
VILLA_STATUS_TEXT = re.compile(r"(applied|waiting|refused)\|[\x20-\x7e]{0,250}", re.ASCII)
VILLA_TARGET = re.compile(r"villa\.[a-z0-9][a-z0-9_.-]{0,41}", re.ASCII)
VILLA_TEXT = re.compile(r"([01])\|([1-9])\|([0-9]{1,3})x([0-9]{1,3})\|([\x20-\x7b\x7d\x7e]{0,40})", re.ASCII)
VILLA_PLAN = re.compile(r"VV[0-9]{1,3}\|[\x20-\x7e]{1,4796}", re.ASCII)
MOST_VILLAS = 24


def villa_target(target):
    return isinstance(target, str) and VILLA_TARGET.fullmatch(target) is not None


def villa_plan(text):
    return isinstance(text, str) and VILLA_PLAN.fullmatch(text) is not None


def _villa_rows(value, name, fits):
    rows = value.get(name) if isinstance(value, dict) else None
    return {k: v for k, v in (rows.items() if isinstance(rows, dict) else []) if villa_target(k) and fits(v)}


def _villas_told(data):
    told = data.get(kept_key(data, VILLAS_KEY))
    mode = told.get("mode") if isinstance(told, dict) and told.get("mode") in REMOTE_MODES else None
    left = data.get(kept_key(data, VILLA_PLANS_KEY))
    waiting = _villa_rows(left, "plans", villa_plan) if mode and isinstance(left, dict) and left.get("mode") == mode else {}
    return told, mode, _villa_rows(told, "villas", lambda v: isinstance(v, str) and VILLA_TEXT.fullmatch(v)), waiting


def _villas_kept(data):
    """{ target: [ the plans the game keeps for it ] }. One text alone is how it was written at first."""
    kept, out = data.get(kept_key(data, VILLA_KEPT_KEY)), {}
    for k, v in (kept.items() if isinstance(kept, dict) else []):
        texts = [t[1:] if isinstance(t, str) and t.startswith("+") else t for t in (v if isinstance(v, list) else [v])]
        texts = [t for t in texts if villa_plan(t)]
        if villa_target(k) and texts:
            out[k] = texts
    return out


def get_villas(storage):
    """{ "mode": "real" | "trial" | None (this game does not know villas, or has not said yet), "villas": { target: { "owned", "levels",
    "w", "d", "name" } }, "plans": { target: the plan it has now }, "designs": { target: all the plans kept for it }, "worth": { target:
    what its building work was paid }, "waiting", "status" }. Damaged entries are left out."""
    data = load(storage)
    told, mode, rows, waiting = _villas_told(data)
    villas = {}
    for k, v in sorted(rows.items())[:MOST_VILLAS]:
        m = VILLA_TEXT.fullmatch(v)
        villas[k] = {"owned": m.group(1) == "1", "levels": int(m.group(2)), "w": int(m.group(3)), "d": int(m.group(4)), "name": m.group(5)}
    status = _villa_rows({"said": data.get(kept_key(data, VILLA_STATUS_KEY))}, "said", lambda v: isinstance(v, str) and VILLA_STATUS_TEXT.fullmatch(v))
    kept = _villas_kept(data) if mode else {}
    plans = _villa_rows(told, "plans", lambda v: isinstance(v, str))
    for k, v in plans.items():                                      # "@" and the number at the end of one of those kept
        if v.startswith("@"):
            plans[k] = next((t for t in kept.get(k, []) if t.rsplit("|", 1)[-1] == v[1:]), None)
    worth = _villa_rows(told, "worth", lambda v: isinstance(v, (int, float)) and not isinstance(v, bool) and 0 <= v < 1e10)
    return {"mode": mode, "villas": villas, "plans": {k: v for k, v in plans.items() if k in villas and villa_plan(v)}, "designs": {k: v for k, v in kept.items() if k in villas},
            "worth": {k: int(v) for k, v in worth.items() if k in villas}, "waiting": waiting, "status": status}


ANY = object()


def set_villa_plan(storage, target, text, over=ANY):
    """Leaves the plan of one villa for the game, or takes it back (text None), as set_parking_plan does. Returns (None, info) or
    (code, {}): "bad_target", "bad_plan", "no_report", "unknown_villa", "not_owned", "too_many". over: the only plan that waits which may be
    replaced (None: none) ; else "waits", with it."""
    if not villa_target(target):
        return "bad_target", {}
    if text is not None and not villa_plan(text):
        return "bad_plan", {}
    data = load(storage)
    _, mode, rows, plans = _villas_told(data)
    if not mode:
        return "no_report", {}
    if text is not None:
        if target not in rows:
            return "unknown_villa", {}
        if not rows[target].startswith("1"):
            return "not_owned", {}
    info = {"target": target, "changed": plans.get(target) != text, "mode": mode}
    if not info["changed"]:
        return None, info
    if over is not ANY and text is not None and plans.get(target) not in (None, over):
        return "waits", {"waiting": plans[target]}
    if text is None:
        plans.pop(target, None)
    else:
        plans[target] = text
        if len(plans) > MOST_PLANS:
            return "too_many", {}
    if plans:
        data[kept_key(data, VILLA_PLANS_KEY)] = {"mode": mode, "plans": plans}
    else:
        data.pop(kept_key(data, VILLA_PLANS_KEY), None)
    save(storage, data)
    return None, info


put, set_layout, set_remote_order, set_remote_plan, set_parking_plan, set_villa_plan = map(_one_at_a_time, (put, set_layout, set_remote_order, set_remote_plan, set_parking_plan, set_villa_plan))


def box(data):
    b = data.get(kept_key(data, KEY))
    if not isinstance(b, dict):
        b = {}
    for side in ("inbox", "outbox"):
        if not isinstance(b.get(side), dict):
            b[side] = {}
    return b


def main(argv=None):
    ap = argparse.ArgumentParser(description="VCL Studio <-> game exchange (game closed).")
    ap.add_argument("action", choices=("status", "push", "pull", "backups", "restore", "layouts", "layout"))
    ap.add_argument("--objects", default=os.environ.get("VCL_OBJECTS", ""),
                    help="pull: a public object survey (objects.json) used to name the game's own objects")
    ap.add_argument("target", nargs="?")
    ap.add_argument("value", nargs="?", help="layout: the layout text, or the word default")
    ap.add_argument("--file", default=DEFAULT)
    ap.add_argument("--backups", default="", help="the folder of the kept projects")
    ap.add_argument("--even-if-running", action="store_true", help=argparse.SUPPRESS)
    a = ap.parse_args(argv)

    if a.action == "status":
        b = box(load(a.file))
        print("storage file: %s (%s)" % (a.file, "present" if os.path.exists(a.file) else "absent"))
        for side, text in (("outbox", "exported by the game, for the Studio"), ("inbox", "waiting for the game")):
            print("%s - %s: %d" % (side, text, len(b[side])))
            for pid, p in b[side].items():
                print("   %s: %s" % (pid, check(p) or "%d items" % len(p["items"])))
        return 0

    if a.action == "layouts":
        found = get_layouts(a.file)
        print("building layouts for the game: %s (%d)" % (a.file, len(found)))
        for building, text in sorted(found.items()):
            print("   %s: %s" % (building, text))
        if not found:
            print("   none: every building has the game's own default layout")
        said = get_layout_status(a.file)
        if said:
            print("what the game did with them at its last start (not since):")
            for building, text in sorted(said.items()):
                print("   %s: %s" % (building, text.replace("|", " ", 1)))
        return 0

    if a.action == "layout":
        if not a.target or not a.value:
            raise SystemExit("Usage: layout <building> <layout text>   or   layout <building> default")
        busy = game_running(a.file)
        if busy and not a.even_if_running:
            raise SystemExit(BUSY[busy])
        code, info = set_layout(a.file, a.target, None if a.value == "default" else a.value)
        if code:
            raise SystemExit("Refused (%s): %s. Nothing was written."
                             % (code, "not a building id" if code == "bad_building" else "this is not a layout text"))
        if not info["changed"]:
            print("Nothing to change: %s already has %s." % (a.target, info["layout"] or "the game's default layout"))
        else:
            print("%s: %s (was: %s)." % (a.target, info["layout"] or "the game's default layout", info["previous"] or "the game's default layout"))
            print("The game rebuilds the rooms of the building at its next start.")
        return 0

    folder = backups_dir(a.file, a.backups)
    if a.action == "backups":
        kept = list_backups(folder)
        print("kept projects: %s (%d)" % (folder, len(kept)))
        for k in kept:
            print("   %s  %s  %s: %d items%s" % (k["id"], k["at"], "was waiting for the game" if k["side"] == "inbox" else "the home as the game exported it",
                                              k["items"], "" if k["walls"] is None else ", %d partitions" % k["walls"]))
        return 0

    if not a.target:
        raise SystemExit("Missing argument: a project file (push), a folder (pull) or a backup id (restore).")

    if a.action == "pull":
        b = box(load(a.file))
        os.makedirs(a.target, exist_ok=True)
        n = 0
        for pid, p in b["outbox"].items():
            why = check(p)
            if why:
                print("skipped %s: %s" % (pid, why))
                continue
            name = "".join(c if c.isalnum() or c in "._-" else "_" for c in pid) + ".vclproject.json"
            named = name_natives(p, a.objects)
            with open(os.path.join(a.target, name), "w", encoding="utf-8", newline="\n") as f:
                json.dump(p, f, ensure_ascii=False, separators=(",", ":"))
            print("written %s (%d items, %d of the game's own objects, %d named)"
                  % (os.path.join(a.target, name), len(p["items"]), len(p.get("natives") or []), named))
            n += 1
        if n == 0:
            print("Nothing exported by the game yet. In game: O > Furnishing > VCL Studio > Export this home to VCL Studio.")
        return 0

    # push, restore
    busy = game_running(a.file)
    if busy and not a.even_if_running:
        raise SystemExit(BUSY[busy])
    if a.action == "restore":
        k = get_backup(folder, a.target)
        if not k:
            raise SystemExit("No kept project with that id in %s. Nothing was written." % folder)
        p = k["project"]
    else:
        with open(a.target, "r", encoding="utf-8-sig") as f:
            p = read_json(f.read())
        why = check(p)
        if why:
            raise SystemExit("Project refused: %s. Nothing was written." % why)
    _, info = put(a.file, p, folder, a.action)
    print("Project for %s (%d items) is waiting for the game." % (p["property"]["id"], len(p["items"])))
    for bid in info["kept"]:
        print("Kept what it replaces: %s  (python tools/studio_bridge.py restore %s)" % (bid, bid))
    print("In game: O > Furnishing > VCL Studio > Import.")
    return 0

if __name__ == "__main__":
    sys.exit(main())
