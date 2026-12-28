# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
r"""Builds the 3D view of a building's site for VCL Studio, from the user's own game files. Read-only on the game.

    python tools/build_site_views.py <index folder> <game archive> <map data folder>
           [--sites id,id | --class A | --all] [--out studio/models/sites] [--catalogue objects.json]
           [--table file.md] [--force]

For each building of studio/js/buildings-data.js asked for (default: The Borough and every class A site), it
collects what the game's map files place around the empty volume, reads those models, and writes

    studio/models/sites/<id>.json     the pieces, in the site's own frame (see tools/siteview.py), with a report
    studio/models/sites/index.json    the sites available, with the summary of each report

    <index folder>      the model index written by tools/index_drawables.py (one line per model: offset, name, ...)
    <game archive>      levels.rpf
    <map data folder>   the two lists written by tools/survey_map.py from the same archive:
                          sites-mlo-levels.jsonl       every interior, with the pieces it places
                          sites-entites-levels.jsonl   where each map file of the archive places something
    --catalogue         the public RAGE Tools object list: gives the size of a model this tool cannot read, which is
                        then drawn as a plain box
    --table             also writes the ranking of the sites as a Markdown table

What goes in a view: the pieces of every interior and of every map file that reach the volume or the 15 m around
it, one storey below and above. Pieces of 8 m and more, and whatever reaches the volume, keep their full
detail; smaller ones around are read at a lighter level of detail. Left out, and counted in the file: lower-detail doubles (names in _lod / slod),
props smaller than 0.5 m that do not reach the volume, and models that could not be read (drawn as a box when the
catalogue knows their size, else as a mark at their position).

These files are game content: they stay on this machine and are ignored by Git (studio/models/).
EVERYTHING here is computed from the game's files. Nothing has been seen in the game, and what the game fails
to draw or load at run time cannot be shown.
"""
import datetime
import glob
import io
import json
import math
import os
import re
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import drawable as D  # noqa: E402
import mapdata as M  # noqa: E402
import siteview as S  # noqa: E402

ROOT = os.path.dirname(HERE)
FAR = 260.0           # a map file is opened when it places something this close to the site (large shells have far origins)
SMALL = 0.5           # props smaller than this are left out unless they reach the volume
LOD = re.compile(r"_lod|slod|_proxy")
LARGE = 8.0           # shells and other large pieces keep their full detail, like anything that reaches the volume
PROP_TRIS = 1500      # the other pieces (furniture, props around) are read at a lighter level of detail
MAX_TRIS = 400000     # per site file: past this, the pieces furthest from the volume are left out


def buildings():
    text = io.open(os.path.join(ROOT, "studio", "js", "buildings-data.js"), encoding="utf-8").read()
    return json.loads(text[text.index("["):text.rindex("]") + 1])


def model_index(folder, archive):
    """name -> [offsets], and 32-bit name hash -> name."""
    found = {}
    stem = os.path.basename(archive)
    for f in glob.glob(os.path.join(folder, stem + ".*.txt")):
        for line in open(f, encoding="ascii", errors="replace"):
            if line.startswith("#"):
                continue
            w = line.split()
            if len(w) >= 4:
                found.setdefault(w[1], []).append(int(w[0]))
    return found, {M.joaat(n): n for n in found}


def interiors(path):
    arch, inst, seen = {}, [], set()
    for line in open(path, encoding="utf-8"):
        r = json.loads(line)
        if r["t"] == "mlo":
            arch.setdefault(r["name_word"], r)
        elif r["t"] == "instance":
            key = (r["archetype_word"], tuple(round(x, 1) for x in r["position"]))
            if key not in seen:
                seen.add(key)
                inst.append(r)
    return arch, inst


def map_files(path):
    """[(offset, x0, y0, x1, y1)]: the rectangle in which each map file places something."""
    out = []
    for line in open(path, encoding="utf-8"):
        if '"t":"ents"' not in line[:60]:
            continue
        r = json.loads(line)
        xs, ys = [e[3] for e in r["e"]], [e[4] for e in r["e"]]
        out.append((r["offset"], min(xs), min(ys), max(xs), max(ys)))
    return out


class Models:
    """The models of the archive, read once each."""

    def __init__(self, f, offsets, catalogue):
        self.f, self.offsets, self.catalogue = f, offsets, catalogue
        self.boxes, self.meshes = {}, {}

    def box(self, name):
        """(min, max, source) of a model, or None."""
        if name in self.boxes:
            return self.boxes[name]
        got = None
        for at in self.offsets.get(name, ()):
            try:
                v, _ = self._virtual(at)
                base = D.base_of(v)
                got = (D.f3(v, base + 0x30), D.f3(v, base + 0x40), "model")
                break
            except (D.Unreadable, Exception):
                continue
        if got is None and name in self.catalogue:
            got = self.catalogue[name] + ("catalogue",)
        self.boxes[name] = got
        return got

    def _virtual(self, at):
        first = D.inflate(self.f, at, 64 << 20)
        if not first:
            raise D.Unreadable("no stream")
        v = first[0]
        try:
            D.base_of(v)
        except (D.Unreadable, Exception):
            head = D.head_before(self.f, at)
            if head is None:
                raise D.Unreadable("structure not understood")
            v = head + v
        return v, at

    def mesh(self, name, full=True):
        """(points, triangles, slot, unread parts) of a model, or None: its most detailed level when `full`, else
        the most detailed one under PROP_TRIS triangles (the lightest when none is)."""
        key = name if full else name + "|light"
        if key in self.meshes:
            return self.meshes[key]
        got = None
        for at in self.offsets.get(name, ()):
            try:
                v, p = D.streams(self.f, at)
                d = D.read(v, p)
                if d["name"].split(".")[0] != name:
                    continue
                got = D.mesh(d, budget=1 << 30 if full else PROP_TRIS)
                if got:
                    break
            except Exception:                              # one unreadable model must not stop the build
                continue
        self.meshes[key] = got
        return got


def gather(b, ctx):
    """Everything placed around a site: [(name or None, hash, local->site matrix, source, detail)]."""
    f = S.frame(b)
    to_site = S.site_matrix(f)
    roi = S.region(b)
    cx, cy, _ = S.to_world(f, (roi[0] + roi[3]) / 2, (roi[1] + roi[4]) / 2, 0)
    reach = math.hypot(roi[3] - roi[0], roi[4] - roi[1]) / 2
    out, note = [], {"interiors": [], "map_files": 0, "map_files_unreadable": 0}
    # interiors
    for J in ctx["inst"]:
        a = ctx["arch"].get(J["archetype_word"])
        if not a:
            continue
        inst = S.placement(J["position"], J["rotation"], J.get("scale_xy", 1.0) or 1.0, J.get("scale_z", 1.0) or 1.0)
        if not S.boxes_meet(S.box_of(S.compose(to_site, inst), a["bb_min"], a["bb_max"]), roi):
            continue
        room_of = {}
        for ri, room in enumerate(a["rooms"]):
            for k in room.get("ents", ()):
                room_of[k] = ri
        note["interiors"].append(J["archetype_word"])
        for k, e in enumerate(a["ents"]):
            if e is None:
                continue
            m = S.compose(to_site, S.compose(inst, S.placement(e[2:5], S.conj(e[5:9]))))
            out.append((ctx["names"].get(int(e[1], 16)), int(e[1], 16), m, "interior",
                        {"interior": J["archetype_word"], "room": room_of.get(k)}))
    # map files
    for at, x0, y0, x1, y1 in ctx["maps"]:
        if x0 - FAR > cx or x1 + FAR < cx or y0 - FAR > cy or y1 + FAR < cy:
            continue
        ents = ctx["map_cache"].get(at)
        if ents is None:
            ents = ctx["map_cache"][at] = M.entities(ctx["f"], at) or False
        if ents is False:
            note["map_files_unreadable"] += 1
            continue
        note["map_files"] += 1
        for e in ents:
            if e["interior"]:
                continue
            p = e["pos"]
            if math.hypot(p[0] - cx, p[1] - cy) > FAR + reach:
                continue
            # A placed object stores the inverse of its rotation, in a map file and inside an interior alike;
            # the interior itself stores its rotation as it is (checked on The Borough: tools/siteview.py).
            m = S.compose(to_site, S.placement(p, S.conj(e["quat"]), e["sxy"] or 1.0, e["sz"] or 1.0))
            out.append((ctx["names"].get(e["name"]), e["name"], m, "map", {"map": at}))
    return out, note, roi


def build(b, ctx):
    t0 = time.time()
    placed, note, roi = gather(b, ctx)
    vol = S.volume(b)
    models = ctx["models"]
    pieces, markers, skipped = [], [], {"lod": 0, "small": 0, "outside": 0, "unread": 0, "unknown": 0, "empty": 0}
    unread_names = {}
    for name, h, m, source, detail in placed:
        origin = S.apply(m, (0.0, 0.0, 0.0))
        if name is None:
            if all(roi[k] <= origin[k] <= roi[k + 3] for k in range(3)):
                skipped["unknown"] += 1
                markers.append({"x": round(origin[0], 2), "y": round(origin[1], 2), "z": round(origin[2], 2),
                                "name": "%08X" % h, "from": source})
            continue
        if LOD.search(name):
            skipped["lod"] += 1
            continue
        box = models.box(name)
        if box is None:
            if all(roi[k] <= origin[k] <= roi[k + 3] for k in range(3)):
                skipped["unread"] += 1
                unread_names[name] = unread_names.get(name, 0) + 1
                markers.append({"x": round(origin[0], 2), "y": round(origin[1], 2), "z": round(origin[2], 2),
                                "name": name, "from": source})
            continue
        # Where the piece may be: the box in a model's header is not always the box of its points in the model's
        # own axes (The Borough's tower: header 71.8 x 65.4 m, points 77 x 21 m - the header box is the one of the
        # tower once turned). So the test uses a box that holds the header box turned any way about the vertical.
        reach = max(math.hypot(x, y) for x in (box[0][0], box[1][0]) for y in (box[0][1], box[1][1]))
        placed_box = S.box_of(m, (-reach, -reach, box[0][2]), (reach, reach, box[1][2]))
        if not S.boxes_meet(placed_box, roi):
            skipped["outside"] += 1
            continue
        reaches = S.boxes_meet(placed_box, vol)
        if max(box[1][k] - box[0][k] for k in range(3)) < SMALL and not reaches:
            skipped["small"] += 1
            continue
        large = max(box[1][k] - box[0][k] for k in range(3)) >= LARGE
        mesh = models.mesh(name, large or reaches) if box[2] == "model" else None
        if mesh:
            pts = [S.apply(m, p) for p in mesh[0]]
            pts, tris = S.cut(pts, mesh[1], roi)
            if not tris:
                skipped["empty"] += 1
                continue
            extra = dict(detail, lod=mesh[2])
            if mesh[3]:
                extra["unread_parts"] = mesh[3]
        else:                                               # size known, shape not read: a plain box
            lo, hi = box[0], box[1]
            pts = [S.apply(m, (x, y, z)) for z in (lo[2], hi[2]) for y in (lo[1], hi[1]) for x in (lo[0], hi[0])]
            tris = [[0, 1, 3], [0, 3, 2], [4, 6, 7], [4, 7, 5], [0, 4, 5], [0, 5, 1], [2, 3, 7], [2, 7, 6],
                    [0, 2, 6], [0, 6, 4], [1, 5, 7], [1, 7, 3]]
            extra = dict(detail, box=True)
            skipped["unread"] += 1
            unread_names[name] = unread_names.get(name, 0) + 1
        pieces.append((name, pts, tris, source, extra, placed_box))
    # size limit: the pieces furthest from the volume go first
    def gap(pb):
        return max(max(vol[k] - pb[k + 3], pb[k] - vol[k + 3], 0.0) for k in range(3))
    total = sum(len(p[2]) for p in pieces)
    dropped = 0
    if total > MAX_TRIS:
        pieces.sort(key=lambda p: gap(p[5]))
        while pieces and total > MAX_TRIS:
            total -= len(pieces.pop()[2])
            dropped += 1
    skipped["over_limit"] = dropped
    # The report reads real geometry only: the box that stands in for a model that could not be read is drawn,
    # but is no floor, no wall and no obstacle. Such a box that reaches the volume is listed apart.
    real = [n for n, p in enumerate(pieces) if not p[4].get("box")]
    rep, found = S.report(b, [(pieces[n][0], pieces[n][1], pieces[n][2]) for n in real])
    standing = {real[k] for k in found}
    rep["unread_reaching"] = sorted({p[0] for p in pieces if p[4].get("box") and S.boxes_meet(p[5], vol)})
    packed = []
    for n, (name, pts, tris, source, extra, _box) in enumerate(pieces):
        if n in standing:
            extra = dict(extra, inside=True)
        packed.append(S.pack_piece(name, source, pts, tris, extra))
    g = b["geo"]
    data = {
        "format": S.FORMAT, "version": S.VERSION, "unit": S.UNIT, "id": b["id"], "name": b["name"],
        "generated": datetime.datetime.now().isoformat(timespec="seconds"),
        "source": "Computed from the game files. Not seen in the game.",
        "frame": dict(zip(("x", "y", "z", "ux", "uy"), S.frame(b))),
        "volume": {"lo": vol[0], "hi": vol[3], "depth": vol[4], "height": vol[5], "hall": g.get("hall") or 0},
        "doors": [{"n": d["n"], "at": d.get("at", 0)} for d in b["doors"]],
        "region": [round(x, 2) for x in roi],
        "pieces": packed, "markers": markers, "skipped": skipped,
        "unread": sorted(unread_names), "interiors": sorted(set(note["interiors"])),
        "map_files": note["map_files"], "map_files_unreadable": note["map_files_unreadable"],
        "triangles": sum(len(p[2]) for p in pieces), "report": rep,
    }
    wrong = S.check_file(data)
    if wrong:
        raise SystemExit("internal error, site file refused: " + wrong)
    return data, time.time() - t0


def summary(data, size):
    r = data["report"]
    return {"id": data["id"], "name": data["name"], "bytes": size, "pieces": len(data["pieces"]),
            "triangles": data["triangles"], "score": r["score"], "verdict": r["verdict"],
            "floor": r["floor"]["covered"], "inside": r["inside"]["cells"], "corridor": r["corridor"]["found"],
            "unread_reaching": len(r.get("unread_reaching") or []),
            "ceiling": r["ceiling"]["height"], "generated": data["generated"]}


def table(rows, by_id, path):
    """The ranking, as a Markdown table."""
    out = ["# Site views: what the geometry of the game files says of each site",
           "",
           "Written by tools/build_site_views.py on %s." % datetime.datetime.now().strftime("%Y-%m-%d %H:%M"),
           "EVERYTHING below is COMPUTED from the game's files. Nothing was seen in the game, and what the game",
           "fails to draw or load at run time cannot be known from the files.",
           "",
           "- floor: share of the volume's plan (cells of 0.25 m) with a surface between -0.40 and +0.30 m of the floor height",
           "- hole: where there is no floor, the median drop to the next surface below (m); 'open' = nothing in the 4.5 m read below",
           "- inside: share of the plan with geometry inside the volume (shrunk by 0.15 m, between 0.30 and 2.40 m high), and its area",
           "- corridor: share of the 1 m x 1.5 m in front of each door that has a floor",
           "- ceiling: median height of the first surface above 1.80 m; 'none' = nothing in the 4.5 m read above the volume",
           "- mark: 40 x (1 - 4 x inside, at least 0) + 30 x floor + 20 if corridor + 10 if ceiling >= 2.40 m",
           "- not read, reaching the volume: models placed there whose shape could not be read (drawn as a box of their size);",
           "  they are NOT counted in floor / inside / ceiling, so such a site is less well known than its mark says",
           "- The Borough is the one site built and walked in the game: its line is the reference. It has NO floor of",
           "  its own by this measure (the room builder lays the floor), so a missing floor does not rule a site out.",
           "- A volume with no ceiling at all and a floor everywhere is probably outdoors (a roof or a terrace).",
           ""]
    head = ["| # | mark | site | class | floor | hole | inside | corridor | ceiling | reading | pieces inside (m2) | not read, reaching the volume |",
            "|---|---|---|---|---|---|---|---|---|---|---|---|"]
    ranked = sorted(rows, key=lambda s: (-s["score"], s["id"]))
    groups = [("Measured in the game, and class A", [s for s in ranked if by_id[s["id"]].get("verified") or by_id[s["id"]].get("confidence") == "A"]),
              ("Every site built", ranked)]
    for title, part in groups:
        out += ["## %s (%d)" % (title, len(part)), ""] + head
        for k, s in enumerate(part, 1):
            out.append(_line(k, s, by_id))
        out.append("")
    with io.open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(out) + "\n")


def _line(k, s, by_id):
    if True:
        r, b = s["_report"], by_id[s["id"]]
        hole = "-" if not r["floor"]["hole_cells"] else ("open" if r["floor"]["hole_drop"] is None else "%.1f" % r["floor"]["hole_drop"])
        inside = ", ".join("%s %.1f" % (p["name"], p["area"]) for p in r["inside"]["pieces"][:4]) or "-"
        return ("| %d | %d | %s (`%s`) | %s | %d %% | %s | %d %% (%.1f m2) | %s | %s | %s | %s | %s |" % (
            k, s["score"], s["name"], s["id"], b.get("confidence") or "measured in game", round(100 * s["floor"]), hole,
            round(100 * s["inside"]), r["inside"]["area"],
            " / ".join("%d %%" % round(100 * d["floor"]) for d in r["corridor"]["doors"]),
            "%.2f m" % s["ceiling"] if s["ceiling"] is not None else "none", s["verdict"], inside,
            ", ".join(r.get("unread_reaching") or []) or "-"))


def main(argv):
    args = []
    opts = {}
    k = 1
    while k < len(argv):
        if argv[k] in ("--sites", "--class", "--out", "--catalogue", "--table"):
            opts[argv[k]] = argv[k + 1]
            k += 2
        elif argv[k].startswith("--"):
            opts[argv[k]] = True
            k += 1
        else:
            args.append(argv[k])
            k += 1
    if len(args) < 3:
        print(__doc__)
        return 2
    folder, archive, maps = args[:3]
    out = opts.get("--out") or os.path.join(ROOT, "studio", "models", "sites")
    os.makedirs(out, exist_ok=True)
    every = buildings()
    by_id = {b["id"]: b for b in every}
    if "--sites" in opts:
        want = [by_id[i] for i in opts["--sites"].split(",") if i in by_id]
        missing = [i for i in opts["--sites"].split(",") if i not in by_id]
        if missing:
            print("unknown site(s): " + ", ".join(missing))
    elif "--all" in opts:
        want = every
    else:
        cls = opts.get("--class") or "A"
        want = [b for b in every if b.get("verified") or b.get("confidence") == cls]
    print("sites to build: %d" % len(want), flush=True)
    offsets, names = model_index(folder, archive)
    print("models in the index: %d" % len(offsets), flush=True)
    catalogue = {}
    if "--catalogue" in opts:
        for o in json.load(io.open(opts["--catalogue"], encoding="utf-8"))["objects"]:
            a = o.get("archetype") or {}
            if a.get("bb_min") and a.get("bb_max"):
                catalogue[o["name"]] = (a["bb_min"], a["bb_max"])
                names.setdefault(M.joaat(o["name"]), o["name"])
    arch, inst = interiors(os.path.join(maps, "sites-mlo-levels.jsonl"))
    print("interiors: %d placed, %d kinds" % (len(inst), len(arch)), flush=True)
    files = map_files(os.path.join(maps, "sites-entites-levels.jsonl"))
    print("map files: %d" % len(files), flush=True)
    rows = []
    with open(archive, "rb") as f:
        ctx = {"f": f, "names": names, "arch": arch, "inst": inst, "maps": files, "map_cache": {},
               "models": Models(f, offsets, catalogue)}
        for b in want:
            target = os.path.join(out, b["id"] + ".json")
            if os.path.exists(target) and "--force" not in opts:
                data = json.load(io.open(target, encoding="utf-8"))
                if S.check_file(data) is None:
                    rows.append(dict(summary(data, os.path.getsize(target)), _report=data["report"]))
                    print("  kept   %-28s (already there; --force builds it again)" % b["id"], flush=True)
                    continue
            data, took = build(b, ctx)
            with io.open(target, "w", encoding="ascii", newline="\n") as o:
                json.dump(data, o, separators=(",", ":"))
            size = os.path.getsize(target)
            rows.append(dict(summary(data, size), _report=data["report"]))
            r = data["report"]
            print("  built  %-28s %5d pieces %7d triangles %8d bytes %5.1f s | floor %3d %% inside %3d %% corridor %s | mark %d" % (
                b["id"], len(data["pieces"]), data["triangles"], size, took, round(100 * r["floor"]["covered"]),
                round(100 * r["inside"]["cells"]), "yes" if r["corridor"]["found"] else "no", r["score"]), flush=True)
            if len(ctx["map_cache"]) > 600:
                ctx["map_cache"].clear()
            if len(ctx["models"].meshes) > 1500:
                ctx["models"].meshes.clear()
    # the list the Studio reads: every site file of the folder
    listed = {}
    for path in glob.glob(os.path.join(out, "*.json")):
        if os.path.basename(path) == "index.json":
            continue
        try:
            data = json.load(io.open(path, encoding="utf-8"))
        except ValueError:
            continue
        if S.check_file(data) is None:
            listed[data["id"]] = summary(data, os.path.getsize(path))
    with io.open(os.path.join(out, "index.json"), "w", encoding="ascii", newline="\n") as o:
        json.dump({"version": 1, "sites": listed}, o, separators=(",", ":"))
    print("listed in index.json: %d site(s)" % len(listed))
    if "--table" in opts:
        table(rows, by_id, opts["--table"])
        print("table: " + opts["--table"])
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
