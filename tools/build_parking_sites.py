# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
r"""Finds where a car can reach a building, from the user's own map files. Read-only on the game.

    python tools/build_parking_sites.py points  <work> --archive levels.rpf --maps <map data folder>
    python tools/build_parking_sites.py homes   <work> --archive ... --maps ... --index <index folder> [--catalogue objects.json]
    python tools/build_parking_sites.py native  <work> ... (same)
    python tools/build_parking_sites.py under   <work> ... (same)
    python tools/build_parking_sites.py write   <work> [--out core/vcl_parking_sites.luau]

points   every place where the map parks a car of its own (CMapData +0x1c0, 80 bytes each: position +0x30, heading +0x3c)
homes    for each home for sale: the parking places near its door, each one tested on the drawn shapes of the map
         (flat, free box of a car, nothing over it, a way out for a car), and what stands around
native   groups of parking places under a roof, under the street or inside an interior: the car parks of the map
under    what the map has where VCL would build a level, far under each building
write    the module of VCL, from the results above and the choices of the table CHOICE below

<work> keeps the results as JSON: game data computed from the user's own copy, never published nor committed. The names of
the homes and their doors come from core/ (lupa is needed). See tools/mapscene.py for what the shapes are worth.
"""
import collections
import json
import math
import os
import re
import struct
import sys
import time
from concurrent.futures import ProcessPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import mapdata as M  # noqa: E402
import mapscene as MS  # noqa: E402
import siteview as S  # noqa: E402

CAR = 0xC1A161DC                    # the kind of a place for a car (the other two kinds: boats and aircraft)
RECORD = {M.joaat("CCarGen"), M.joaat("CCarGen", False)}
LENGTH, WIDTH, TALL = 5.8, 2.6, 2.2
AROUND = 45.0                       # metres round a door that are looked at
FLAT = 0.60                         # metres between the lowest and the highest corner of a place
WORKERS = min(8, max(1, int(os.environ.get("VCL_JOBS", "3"))))
GROUP = 4                           # a car park has at least so many places
NO_ROOF = re.compile(r"[ns]\d\d_[ew]\d\d_|prop_|mint_|veg_|prefab_")       # the ground and the furniture of the streets
MACHINE = re.compile(r"clearancebar|carpark|ticket_?machine|paystation|shutter|door_gar|door_roller|garage_?door|gate|"
                     r"barrier_(arm|pole|manual|bridge)|elevator_door|lift_door|sign.*parking|parking_valet")


def load(work, name):
    with open(os.path.join(work, name + ".json"), encoding="utf-8") as f:
        return json.load(f)


def save(work, name, data):
    with open(os.path.join(work, name + ".json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, indent=1)


# ---------------------------------------------------------------- points

def _points(job):
    path, offsets = job
    out = []
    with open(path, "rb") as f:
        for at in offsets:
            try:
                got = M.resource(f, at)
                md = got and M.blocks_of(got[0], got[1])
                if not md:
                    continue
                root = md[1][md[0] - 1][1]
                raw, n, cap = struct.unpack_from("<QHH", root, 0x1C0)
                t = M._target(md[1], raw) if 0 < n <= cap else None
                if not t or len(t[1]) < n * 80:
                    continue
                for i in range(n):
                    kind, = struct.unpack_from("<I", t[1], i * 80 + 8)
                    x, y, z, h = struct.unpack_from("<4f", t[1], i * 80 + 48)
                    if kind == CAR and abs(x) < 20000 and abs(y) < 20000:
                        out.append([round(x, 3), round(y, 3), round(z, 3), round(h, 3)])
            except (struct.error, IndexError, TypeError):
                continue
    return out


def points(o):
    offsets = []
    for line in open(os.path.join(o["maps"], "levels.jsonl"), encoding="utf-8"):     # one line per map file
        k = line.find('"offset":')
        if k >= 0:
            offsets.append(int(re.match(r"\d+", line[k + 9:])[0]))
    size = len(offsets) // 48 + 1
    rows = set()
    with ProcessPoolExecutor(WORKERS) as pool:
        for part in pool.map(_points, [(o["archive"], offsets[i:i + size]) for i in range(0, len(offsets), size)]):
            rows.update(map(tuple, part))
    save(o["work"], "points", sorted(rows))
    print("%d map files, %d places for a car" % (len(offsets), len(rows)))


# ---------------------------------------------------------------- the homes

def homes():
    from lupa import LuaRuntime
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute("package.path = '%s/core/?.luau;' .. package.path  math.atan2 = math.atan2 or math.atan" % ROOT.replace("\\", "/"))
    sites, listings = lua.eval("(require('vcl_sites'))"), lua.eval("(require('vcl_listings'))")
    place = {p.id: p for p in sites.places.values()}
    out = []
    for h in listings.list().values():
        p = place[h.site]
        d = p.doors[h.door]
        g = p.gps or d
        out.append({"id": h.id, "name": h.name, "site": h.site, "kind": p.kind, "door": [d.x, d.y, d.z, d.ux, d.uy], "gps": [g.x, g.y, g.z]})
    return out


_index = None


def index(o):
    global _index
    if _index is None:
        _index = MS.Index(o["index"], o["archive"], o["maps"], o.get("catalogue"))
    return _index


def corners(x, y, h, l=LENGTH, w=WIDTH):
    fx, fy = -math.sin(h), math.cos(h)
    return [(x + fx * a * l / 2 + fy * b * w / 2, y + fy * a * l / 2 - fx * b * w / 2) for a in (-1, 0, 1) for b in (-1, 1)]


def stand(scene, x, y, z, h):
    """What a car would find there: ground height, spread of the ground, what is in its way, what is over it."""
    g = scene.ground(x, y, z)
    if not g:
        return None
    zs = [scene.ground(a, b, g[0]) for a, b in corners(x, y, h)]
    holes = sum(1 for c in zs if c is None)
    zs = [c[0] for c in zs if c] + [g[0]]
    over = scene.over(x, y, g[0])
    return {"z": round(g[0], 3), "on": g[2], "spread": round(max(zs) - min(zs), 2), "holes": holes,
            "slope": round(math.degrees(math.acos(min(1, g[1]))), 1),
            "hits": scene.hits(x, y, g[0] + (max(zs) - min(zs)) / 2, h, first=False)[:5],
            "over": over and [round(over[0] - g[0], 2), over[2]]}


def free(scene, x, y, z, h, far=12.0):
    """Metres a car can go on forward, backward, right and left from there before something is in its way."""
    out = []
    for k, (l, w) in enumerate(((0.5, WIDTH), (0.5, WIDTH), (LENGTH, 0.5), (LENGTH, 0.5))):
        a = h + (0, math.pi, -math.pi / 2, math.pi / 2)[k]
        fx, fy = -math.sin(a), math.cos(a)
        d, base, last = (LENGTH if k < 2 else WIDTH) / 2, 0.0, z
        while base < far:
            cx, cy = x + fx * (d + base + 0.25), y + fy * (d + base + 0.25)
            g = scene.ground(cx, cy, last, 0.5, 0.7)
            if not g or scene.hits(cx, cy, g[0], h, l, w):
                break
            last, base = g[0], base + 0.5
        out.append(round(base, 1))
    return out


def straight(path, x, y, step, good):
    """The same way in as few straight lines as the free squares allow."""
    def clear(a, b):
        n = int(math.dist(a[:2], b[:2]) / 0.5) + 1
        return all((round((a[0] + (b[0] - a[0]) * k / n - x) / step), round((a[1] + (b[1] - a[1]) * k / n - y) / step)) in good for k in range(n + 1))
    out, at = [path[0]], 0
    while at < len(path) - 1:
        to = len(path) - 1
        while to > at + 1 and not clear(path[at], path[to]):
            to -= 1
        out.append(path[to])
        at = to
    return out


def way_out(scene, x, y, z, limit):
    """Squares of 1.5 m a car (2.2 m wide) can reach from there; how far from the start; the way as a few points."""
    step = 1.5
    start, seen = (0, 0), {(0, 0): (z, None)}
    queue, best = collections.deque([start]), (0.0, start)
    while queue:
        i, j = queue.popleft()
        base = seen[(i, j)][0]
        for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            c = (i + a, j + b)
            cx, cy = x + c[0] * step, y + c[1] * step
            if c in seen or math.hypot(cx - scene.x, cy - scene.y) > limit:
                continue
            g = scene.ground(cx, cy, base, 0.45, 0.6)           # a ramp of 16 degrees ; a wall is caught by its box
            seen[c] = (None, (i, j))
            if not g or scene.hits(cx, cy, g[0], 0.0, 2.2, 2.2):
                continue
            seen[c] = (g[0], (i, j))
            queue.append(c)
            d = math.hypot(c[0], c[1]) * step
            if d > best[0]:
                best = (d, c)
    path, c = [], best[1]
    while c is not None:
        path.append([round(x + c[0] * step, 1), round(y + c[1] * step, 1), round(seen[c][0], 1)])
        c = seen[c][1]
    path.reverse()
    good, roofs = 0, []
    for c, v in seen.items():
        if v[0] is not None:
            good += 1
            cx, cy = x + c[0] * step, y + c[1] * step
            over = scene.over(cx, cy, v[0], 1.9)
            if over and over[0] - v[0] < 9 and not re.search(r"bridge|road|hwy|highway|awning|canopy|parasol|umbrella|streetlight|sign", over[2]):
                roofs.append([round(cx, 1), round(cy, 1), round(v[0], 2), round(over[0] - v[0], 2), over[2]])
    return {"far": round(best[0], 1), "area": round(good * step * step), "way": straight(path, x, y, step, {c for c, v in seen.items() if v[0] is not None}), "roofs": roofs, "square": step * step}


def lane(scene, p):
    """The clear strip a car stops on beside a parking place: in front of it, behind it or on its left."""
    x, y, z, h = p
    fx, fy = -math.sin(h), math.cos(h)
    best = None
    for name, dx, dy, turn in (("front", fx * 6.2, fy * 6.2, math.pi / 2), ("back", -fx * 6.2, -fy * 6.2, math.pi / 2), ("left", -fy * 3.4, fx * 3.4, 0.0)):
        s = stand(scene, x + dx, y + dy, z, h + turn)
        if not s or s["hits"] or s["holes"] or s["spread"] > FLAT:
            continue
        room = free(scene, x + dx, y + dy, s["z"], h + turn)
        score = min(room[0], 12) + min(room[1], 12)
        if best is None or score > best[0]:
            best = (score, {"side": name, "at": [round(x + dx, 2), round(y + dy, 2), s["z"], round((h + turn + math.pi) % (2 * math.pi) - math.pi, 3)], "free": room})
    return best and best[1]


def forecourt(scene, x, y, z):
    """The best place to stop within 14 m of a street door, for a building with no parking place near it."""
    best = None
    for i in range(-14, 15):
        for j in range(-14, 15):
            a, b = x + i, y + j
            d = math.hypot(i, j)
            if d > 14 or d < 3:
                continue
            g = scene.ground(a, b, z, 0.6, 0.8)
            if not g or scene.hits(a, b, g[0], 0.0, 2.4, 2.4):
                continue
            for k in range(12):
                h = k * math.pi / 12
                s = stand(scene, a, b, g[0], h)
                if not s or s["hits"] or s["holes"] or s["spread"] > 0.3:
                    continue
                room = free(scene, a, b, s["z"], h, 8.0)
                score = min(room[0], 6) + min(room[1], 6) + min(room[2] + room[3], 3) - d / 3
                if best is None or score > best[0]:
                    if room[1] > room[0]:
                        h -= math.pi
                    best = (score, [round(a, 2), round(b, 2), s["z"], round(h, 3)], d)
    return best and best[1]


def machines(scene, x, y, z, reach=AROUND):
    out = []
    for name, o, m, source in scene.things:
        if MACHINE.search(name) and math.hypot(o[0] - x, o[1] - y) < reach:
            out.append([name, round(o[0], 2), round(o[1], 2), round(o[2], 2), round(math.hypot(o[0] - x, o[1] - y), 1), source])
    return sorted(out, key=lambda r: r[4])


def _home(job):
    o, h, spots = job
    t0 = time.time()
    gx, gy, gz = h["gps"]
    close = sorted((math.hypot(p[0] - gx, p[1] - gy), p) for p in spots if abs(p[2] - gz) <= 9)
    reach = AROUND if len(close) > 5 and close[5][0] < AROUND else 72.0
    scene = index(o).scene(gx, gy, reach + 12, gz - 8, gz + 24, 1.5)
    rows = []
    for d, p in close:
        if d > reach + 6:
            continue
        s = stand(scene, *p)
        row = {"at": p, "to_street_door": round(d, 1), "to_home_door": round(math.hypot(p[0] - h["door"][0], p[1] - h["door"][1]), 1),
               "dz": round((s["z"] if s else p[2]) - h["door"][2], 2), "stand": s}
        row["good"] = bool(s and not s["hits"] and not s["holes"] and s["spread"] <= FLAT)
        rows.append(row)
    if not any(r["good"] and r["to_street_door"] < 40 for r in rows):
        p = forecourt(scene, gx, gy, gz)
        if p:
            s = stand(scene, *p)
            rows.insert(0, {"at": p, "to_street_door": round(math.hypot(p[0] - gx, p[1] - gy), 1), "dz": round(s["z"] - h["door"][2], 2),
                            "to_home_door": round(math.hypot(p[0] - h["door"][0], p[1] - h["door"][1]), 1), "stand": s, "good": True, "found": "forecourt"})
    # the way out is long to follow: only for the nearest ones
    done = 0
    for row in rows:
        if row["good"] and done < 4:
            x, y, _, a = row["at"]
            row["free"] = free(scene, x, y, row["stand"]["z"], a)
            row["out"] = way_out(scene, x, y, row["stand"]["z"], reach + 8)
            row["lane"] = lane(scene, (x, y, row["stand"]["z"], a))
            done += 1
    foot = None
    for back in (1.0, 1.6, 2.4):
        for turn in (0, 30, -30, 60, -60, 90, -90, 120, -120, 150, -150, 180):
            a = math.atan2(h["door"][3], -h["door"][4]) + math.radians(turn)      # first straight away from the building
            x, y = gx - math.sin(a) * back, gy + math.cos(a) * back
            g = scene.ground(x, y, gz, 0.6, 1.2)
            if g and not scene.hits(x, y, g[0], a, 0.8, 0.8, 0.35, 1.9):
                room = scene.over(x, y, g[0]) is None
                if foot is None or room and not foot[1]:
                    foot = ([round(x, 2), round(y, 2), round(g[0], 2), round((a + math.pi) % (2 * math.pi) - math.pi, 3)], room)
        if foot and foot[1]:
            break
    return dict(h, spots=rows, foot=foot, machines=machines(scene, gx, gy, gz), triangles=len(scene.tris), unread=scene.unread,
                unknown=scene.unknown, seconds=round(time.time() - t0, 1))


def do_homes(o):
    spots = load(o["work"], "points")
    want = o.get("only")
    jobs = []
    for h in homes():
        if want and h["id"] not in want.split(","):
            continue
        near = [p for p in spots if abs(p[0] - h["gps"][0]) < 80 and abs(p[1] - h["gps"][1]) < 80]
        jobs.append((o, h, near))
    done = {}
    if want and os.path.exists(os.path.join(o["work"], "homes.json")):
        done = {h["id"]: h for h in load(o["work"], "homes")}
    with ProcessPoolExecutor(WORKERS) as pool:
        for r in pool.map(_home, jobs):
            done[r["id"]] = r
            print("%s: %d places, %d good, %d triangles, %.0f s" % (r["id"], len(r["spots"]), sum(s["good"] for s in r["spots"]), r["triangles"], r["seconds"]), flush=True)
    save(o["work"], "homes", list(done.values()))


# ---------------------------------------------------------------- every place of the map: is it covered?

def _cover(job):
    """What stands over the places, from the pieces of some map files (or of the interiors round the places)."""
    o, files, inside, spots = job
    ix = index(o)
    ix.meshes, ix.opened = {}, {}
    placed = []
    for at in files:
        try:
            for e in M.entities(ix.f, at) or []:
                if not e["interior"] and e["name"] in ix.names:
                    placed.append((ix.names[e["name"]], S.placement(e["pos"], S.conj(e["quat"]), e["sxy"] or 1.0, e["sz"] or 1.0)))
        except Exception:
            continue
    for k in inside:
        j = ix.inside[k]
        m = S.placement(j["position"], j["rotation"], j.get("scale_xy") or 1.0, j.get("scale_z") or 1.0)
        for e in ix.kinds[j["archetype_word"]]["ents"]:
            if e and int(e[1], 16) in ix.names:
                placed.append((ix.names[int(e[1], 16)], S.compose(m, S.placement(e[2:5], S.conj(e[5:9])))))
    cell, grid = 16.0, {}
    for n, p in enumerate(spots):
        grid.setdefault((math.floor(p[0] / cell), math.floor(p[1] / cell)), []).append(n)
    found, done = {}, set()
    for name, m in placed:
        if MS.LOD.search(name) or MS.SOFT.search(name) or NO_ROOF.match(name):
            continue
        key = (name, tuple(round(v, 1) for v in m[1]))
        box = ix.box(name) if key not in done else None
        done.add(key)
        if not box or min(box[1][0] - box[0][0], box[1][1] - box[0][1]) < 4:
            continue
        r = max(math.hypot(a, b) for a in (box[0][0], box[1][0]) for b in (box[0][1], box[1][1]))
        b = S.box_of(m, (-r, -r, box[0][2]), (r, r, box[1][2]))
        if not all(map(math.isfinite, b)):
            continue
        near = {n for i in range(math.floor(b[0] / cell), math.floor(b[3] / cell) + 1)
                for j in range(math.floor(b[1] / cell), math.floor(b[4] / cell) + 1) for n in grid.get((i, j), ())
                if b[0] <= spots[n][0] <= b[3] and b[1] <= spots[n][1] <= b[4] and b[5] > spots[n][2] + 1.9 and b[2] < spots[n][2] + 40}
        # the box of a header is in the model's own axes, or in those of the world for some (tools/build_site_views.py)
        (rx, ry, _), (tx, ty, _) = m[0], m[1]
        size = rx[0] * rx[0] + ry[0] * ry[0] or 1.0
        close = set()
        for n in near:
            dx, dy = spots[n][0] - tx, spots[n][1] - ty
            u, v = (rx[0] * dx + ry[0] * dy) / size, (rx[1] * dx + ry[1] * dy) / size
            if any(box[0][0] - 1 <= a <= box[1][0] + 1 and box[0][1] - 1 <= b <= box[1][1] + 1 for a, b in ((u, v), (dx, dy))):
                close.add(n)
        near = close
        mesh = near and ix.mesh(name, 12000)
        if not mesh:
            continue
        fine = {}
        for n in near:
            fine.setdefault((math.floor(spots[n][0] / 4), math.floor(spots[n][1] / 4)), []).append(n)
        pts = [S.apply(m, p) for p in mesh[0]]
        for t in mesh[1]:
            a, b, c = pts[t[0]], pts[t[1]], pts[t[2]]
            x0, x1 = min(a[0], b[0], c[0]), max(a[0], b[0], c[0])
            y0, y1 = min(a[1], b[1], c[1]), max(a[1], b[1], c[1])
            i0, i1, j0, j1 = math.floor(x0 / 4), math.floor(x1 / 4), math.floor(y0 / 4), math.floor(y1 / 4)
            if (i1 - i0 + 1) * (j1 - j0 + 1) > len(fine):
                cells = [k for k in fine if i0 <= k[0] <= i1 and j0 <= k[1] <= j1]
            else:
                cells = [(i, j) for i in range(i0, i1 + 1) for j in range(j0, j1 + 1) if (i, j) in fine]
            for k in cells:
                for n in fine[k]:
                    x, y, z = spots[n][:3]
                    d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
                    if not (x0 <= x <= x1 and y0 <= y <= y1) or abs(d) < 1e-7:
                        continue
                    u = ((b[1] - c[1]) * (x - c[0]) + (c[0] - b[0]) * (y - c[1])) / d
                    v = ((c[1] - a[1]) * (x - c[0]) + (a[0] - c[0]) * (y - c[1])) / d
                    if u >= 0 and v >= 0 and u + v <= 1:
                        up = u * a[2] + v * b[2] + (1 - u - v) * c[2] - z
                        if 1.9 < up < 40 and (n not in found or up < found[n][0]):
                            found[n] = [round(up, 2), name]
    return found


def cover(o):
    spots = load(o["work"], "points")
    # only where cars are parked together: at least GROUP places within 14 m
    grid = {}
    for p in spots:
        grid.setdefault((math.floor(p[0] / 14), math.floor(p[1] / 14)), []).append(p)
    whole = spots
    spots = [p for p in whole if sum(1 for i in (-1, 0, 1) for j in (-1, 0, 1) for q in grid.get((math.floor(p[0] / 14) + i, math.floor(p[1] / 14) + j), ())
                                     if math.hypot(p[0] - q[0], p[1] - q[1]) < 14 and abs(p[2] - q[2]) < 5) >= GROUP]
    number = {tuple(p): n for n, p in enumerate(whole)}
    ix = index(o)
    taken = {(math.floor(p[0] / 128), math.floor(p[1] / 128)) for p in spots}
    files = [f for f in ix.files if any((i, j) in taken for i in range(math.floor((f[1] - 40) / 128), math.floor((f[3] + 40) / 128) + 1)
                                        for j in range(math.floor((f[2] - 40) / 128), math.floor((f[4] + 40) / 128) + 1))]
    files.sort(key=lambda f: (math.floor(f[1] / 400), f[2]))
    inside = []
    for k, j in enumerate(ix.inside):
        if j["archetype_word"] in ix.kinds and (math.floor(j["position"][0] / 128), math.floor(j["position"][1] / 128)) in taken:
            inside.append(k)
    jobs = [(o, [f[0] for f in files[i:i + 100]], [], spots) for i in range(0, len(files), 100)]
    jobs += [(o, [], inside[i:i + 60], spots) for i in range(0, len(inside), 60)]
    print("%d places in groups, %d map files, %d interiors, %d jobs" % (len(spots), len(files), len(inside), len(jobs)), flush=True)
    best, t0 = {}, time.time()
    with ProcessPoolExecutor(WORKERS) as pool:
        for k, part in enumerate(pool.map(_cover, jobs)):
            for n, c in part.items():
                if n not in best or c[0] < best[n][0]:
                    best[n] = c
            if k % 10 == 9:
                print("%d jobs, %d places covered, %.0f s" % (k + 1, len(best), time.time() - t0), flush=True)
    save(o["work"], "cover", {str(number[tuple(spots[n])]): c for n, c in sorted(best.items())})
    print("%d places of %d have something over them" % (len(best), len(spots)))


# ---------------------------------------------------------------- under the buildings

DEEP, WIDE = -12.0, 40.0        # what goes under this height is listed ; round the door, so a level of 30 x 20 m fits any way it is turned


def _under(job):
    o, h = job
    ix = index(o)
    x, y, z = h["door"][:3]
    out = {"id": h["id"], "level": round(min(z, 0) - 60, 2), "pieces": [], "interiors": [], "ground": None, "unknown": 0}
    low = []
    for name, m, source in ix.placed(x, y, WIDE):
        if isinstance(name, int):
            out["unknown"] += m[1][2] < DEEP and math.hypot(m[1][0] - x, m[1][1] - y) < WIDE
            continue
        box = ix.box(name)
        if not box:
            continue
        r = max(math.hypot(a, b) for a in (box[0][0], box[1][0]) for b in (box[0][1], box[1][1]))
        b = S.box_of(m, (-r, -r, box[0][2]), (r, r, box[1][2]))
        if b[2] < DEEP and b[0] < x + WIDE and b[3] > x - WIDE and b[1] < y + WIDE and b[4] > y - WIDE:
            low.append((name, m, b, source))
    for name, m, b, source in low:
        lod = bool(MS.LOD.search(name))
        mesh = ix.mesh(name)
        zs = []
        if mesh:
            pts = [S.apply(m, p) for p in mesh[0]]
            for t in mesh[1]:
                a, c, d = pts[t[0]], pts[t[1]], pts[t[2]]
                if min(a[0], c[0], d[0]) < x + WIDE and max(a[0], c[0], d[0]) > x - WIDE and min(a[1], c[1], d[1]) < y + WIDE and max(a[1], c[1], d[1]) > y - WIDE:
                    zs.append(min(a[2], c[2], d[2]))
            if not zs or min(zs) > DEEP:
                continue
        out["pieces"].append([name, "far view" if lod else source, round(min(zs), 1) if zs else round(b[2], 1), "shape" if zs else "box only"])
    out["pieces"].sort(key=lambda r: r[2])
    for word, b, a in ix.interiors_at(x - WIDE, y - WIDE, -400, x + WIDE, y + WIDE, DEEP):
        out["interiors"].append([word, [round(v, 1) for v in b]])
    out["occlusion"] = []
    return out


def under(o):
    hs = homes()
    out = []
    with ProcessPoolExecutor(WORKERS) as pool:
        for r in pool.map(_under, [(o, h) for h in hs]):
            out.append(r)
    by = {r["id"]: r for r in out}
    # the volumes that hide what is behind them say where the solid blocks of the map go down
    for line in open(os.path.join(o["maps"], "levels.jsonl"), encoding="utf-8"):
        if '"nb_boites":0,"nb_modeles":0' in line:
            continue
        r = json.loads(line)
        lows = [(min(c[k][0] for k in range(8)), min(c[k][1] for k in range(8)), min(c[k][2] for k in range(8)),
                 max(c[k][0] for k in range(8)), max(c[k][1] for k in range(8)), max(c[k][2] for k in range(8))) for c in r["boites"] if len(c) == 8]
        lows += [tuple(m["min"]) + tuple(m["max"]) for m in r["modeles"] if m.get("min")]
        for b in lows:
            if b[2] < DEEP and b[3] - b[0] < 1000:
                for h in hs:
                    x, y = h["door"][:2]
                    if b[0] < x + WIDE and b[3] > x - WIDE and b[1] < y + WIDE and b[4] > y - WIDE:
                        by[h["id"]]["occlusion"].append([round(v, 1) for v in b])
    save(o["work"], "under", out)
    for r in out:
        print(r["id"], "level", r["level"], "| pieces", len(r["pieces"]), r["pieces"][:4], "| interiors", r["interiors"][:3], "| blocks", sorted(r["occlusion"], key=lambda b: b[2])[:2], "| unknown", r["unknown"])


# ---------------------------------------------------------------- the car parks of the map

def native(o):
    """Groups of places of one level that have a roof: how many, how high, under what, and what stands around."""
    spots, covered = load(o["work"], "points"), load(o["work"], "cover")
    ix = index(o)
    grid = {}
    for n in covered:
        p = spots[int(n)]
        grid.setdefault((math.floor(p[0] / 14), math.floor(p[1] / 14)), []).append(int(n))
    seen, groups = set(), []
    for n in sorted(int(k) for k in covered):
        if n in seen:
            continue
        seen.add(n)
        todo, g = [n], []
        while todo:
            a = todo.pop()
            g.append(a)
            x, y, z, _ = spots[a]
            for i in (-1, 0, 1):
                for j in (-1, 0, 1):
                    for b in grid.get((math.floor(x / 14) + i, math.floor(y / 14) + j), ()):
                        if b not in seen and math.hypot(spots[b][0] - x, spots[b][1] - y) < 14 and abs(spots[b][2] - z) < 2.0:
                            seen.add(b)
                            todo.append(b)
        groups.append(g)
    # what stands around: the names only, from the lists of the survey
    rows = {}
    for line in open(os.path.join(o["maps"], "sites-entites-levels.jsonl"), encoding="utf-8"):
        if '"t":"ents"' in line[:60]:
            for e in json.loads(line)["e"]:
                name = ix.names.get(int(e[2], 16))
                if name and MACHINE.search(name) and not MS.LOD.search(name):
                    rows.setdefault((math.floor(e[3] / 40), math.floor(e[4] / 40)), []).append((name, e[3], e[4], e[5]))
    for j in ix.inside:
        a = ix.kinds.get(j["archetype_word"])
        if a:
            m = S.placement(j["position"], j["rotation"], j.get("scale_xy") or 1.0, j.get("scale_z") or 1.0)
            for e in a["ents"]:
                name = e and ix.names.get(int(e[1], 16))
                if name and MACHINE.search(name):
                    q = S.apply(m, e[2:5])
                    rows.setdefault((math.floor(q[0] / 40), math.floor(q[1] / 40)), []).append((name, round(q[0], 2), round(q[1], 2), round(q[2], 2)))
    out = []
    for g in groups:
        ps = [spots[n] for n in g]
        c = [sum(p[k] for p in ps) / len(ps) for k in range(3)]
        up = sorted(covered[str(n)][0] for n in g)
        over = collections.Counter(covered[str(n)][1] for n in g)
        r = max(math.hypot(p[0] - c[0], p[1] - c[1]) for p in ps) + 25
        near = {}
        for i in range(math.floor((c[0] - r) / 40), math.floor((c[0] + r) / 40) + 1):
            for j in range(math.floor((c[1] - r) / 40), math.floor((c[1] + r) / 40) + 1):
                for q in rows.get((i, j), ()):
                    if math.hypot(q[1] - c[0], q[2] - c[1]) < r and abs(q[3] - c[2]) < 8:
                        near[q] = round(math.hypot(q[1] - c[0], q[2] - c[1]), 1)
        rooms = ix.interiors_at(c[0] - 1, c[1] - 1, c[2] + 0.5, c[0] + 1, c[1] + 1, c[2] + 1.5)
        out.append({"places": len(g), "at": [round(v, 1) for v in c], "low": up[0], "mid": up[len(up) // 2], "under": over.most_common(3),
                    "interiors": [w for w, _, _ in rooms], "machines": sorted(([d] + list(q) for q, d in near.items()))[:12], "spots": ps[:40]})
    out.sort(key=lambda g: -g["places"])
    save(o["work"], "native", out)
    print("%d covered places in %d groups" % (len(covered), len(out)))
    for g in out[:40]:
        print(g["places"], g["at"], g["low"], g["mid"], g["under"][:2], g["interiors"][:2], [m[1] for m in g["machines"][:5]])


# ---------------------------------------------------------------- the module

# Kept by hand. preset: what VCL builds there (vcl_parking_plan). first: places measured in game, put before the ones found
# here. Class: see vcl_parking_sites.luau. The car park itself comes from
# <work>/natives.json, kept by hand too: {"home": {"class": "A", "text": "kind;name;x,y,z;what is missing;places x,y,z,h/..."}}.
CHOICE = {
    "starter": {"preset": "compact4"},
    "motel": {"preset": "compact4"},
    "minimal": {"preset": "modern8"},
    "havana": {"preset": "compact4"},
    "suburban": {"preset": "double2", "first": [(-1216.59, 2971.20, 12.27, 2.531), (-1213.97, 2969.36, 12.29, 2.531)]},
    "family": {"preset": "modern8"},
    "ocean": {"preset": "modern8"},
    "loft": {"preset": "industrial6"},
    "villa": {"preset": "triple3"},
    "tower": {"preset": "luxury12"},
    "sunset": {"preset": "modern8"},
    "penthouse": {"preset": "luxury12"},
}
BASE = [chr(c) for c in range(34, 127) if c not in (92, 93)]  # 91 characters, none that ends or escapes a [[string]]
TILE, THIN, NEAREST = 256, 20.0, 60.0
SPLIT = -8                                                  # tiles west of it are in the first file of points


def pick(h):
    """The three places of a home: near the door, on its level, with a way out, not two that touch."""
    def worth(s):
        shut = 12 if s.get("out") and s["out"]["far"] < 30 else 0
        steep = 6 * abs(s["dz"]) if abs(s["dz"]) > 1.5 else 0
        return s["to_street_door"] + shut + steep
    out = [(list(p), None) for p in CHOICE[h["id"]].get("first", ())]
    for s in sorted((s for s in h["spots"] if s["good"]), key=worth):
        x, y, _, a = s["at"]
        if len(out) < 3 and all(math.hypot(x - q[0][0], y - q[0][1]) > 2.4 for q in out):
            # the map gives the ground itself: a kerb drawn over it is not it
            z = s["stand"]["z"] if s.get("found") or abs(s["at"][2] - s["stand"]["z"]) < 0.06 else s["at"][2]
            out.append(([x, y, round(z, 2), a], s))
    return out


def four(p):
    return "%.2f,%.2f,%.2f,%.3f" % tuple(p)


def thin(spots, covered):
    """One place every THIN metres, never one under a roof while an open one is as near."""
    grid, out = {}, []
    order = sorted(range(len(spots)), key=lambda n: (str(n) in covered, spots[n]))
    for n in order:
        x, y, z, h = spots[n]
        if not -10 <= z < 399 or covered.get(str(n), [9])[0] < 2.3:
            continue
        i, j = math.floor(x / THIN), math.floor(y / THIN)
        if any(math.hypot(x - q[0], y - q[1]) < THIN and abs(z - q[2]) < 3 for a in (-1, 0, 1) for b in (-1, 0, 1)
               for q in grid.get((i + a, j + b), ())):
            continue
        grid.setdefault((i, j), []).append(spots[n])
        out.append(spots[n])
    return out


def code(p):
    """A place in its tile, six characters: x and y to 0.2 m, z to 0.1 m, heading in 84 steps."""
    x, y = int((p[0] % TILE) * 5), int((p[1] % TILE) * 5)
    z, h = int(round((p[2] + 10) * 10)), int(round((p[3] % (2 * math.pi)) / (2 * math.pi) * 84)) % 84
    v, out = ((x * 1280 + y) * 4096 + z) * 84 + h, ""
    for _ in range(6):
        v, r = divmod(v, 91)
        out = BASE[r] + out
    return out


HEAD = """-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
"""


def write(o):
    hs = {h["id"]: h for h in load(o["work"], "homes")}
    natives = load(o["work"], "natives") if os.path.exists(os.path.join(o["work"], "natives.json")) else {}
    rows = []
    for id in CHOICE:
        h, c = hs[id], CHOICE[id]
        access = pick(h)
        lanes = [s["lane"]["at"] for _, s in access if s and s.get("lane")]
        n = natives.get(id)
        rows.append("|".join([h["site"], id, n and n.get("class") or ("C" if access else "D"), c["preset"], ";".join(four(p) for p, _ in access),
                              four(h["foot"][0]) if h["foot"] else "", four(lanes[0]) if lanes else "", n and n["text"] or ""]))
    path = o.get("out") or os.path.join(ROOT, "core", "vcl_parking_sites.luau")
    text = open(path, encoding="utf-8").read()
    a, b = text.index("S.TEXT = [[\n") + 12, text.index("]]\n", text.index("S.TEXT = [[\n"))
    text = text[:a] + "\n".join(rows) + "\n" + text[b:]
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    spots, covered = load(o["work"], "points"), load(o["work"], "cover")
    tiles = {}
    kept = thin(spots, covered)
    for p in kept:
        tiles.setdefault((math.floor(p[0] / TILE), math.floor(p[1] / TILE)), []).append(code(p))
    for n in (1, 2):
        part = {k: v for k, v in tiles.items() if (k[0] < SPLIT) == (n == 1)}
        body = "\n".join("%d:%d=%s" % (i, j, "".join(sorted(part[(i, j)]))) for i, j in sorted(part))
        name = os.path.join(os.path.dirname(path), "vcl_parking_points_%d.luau" % n)
        with open(name, "w", encoding="utf-8", newline="\n") as f:
            f.write(HEAD + "-- VCL parking points, %s part of the map: places where a car can stand (written by tools/build_parking_sites.py; do not edit).\n"
                    "-- One place every %d m at most, from the map files; none was seen in game. Read by vcl_parking_sites.near only.\n"
                    "-- A line is a tile of %d m; a place is six characters of base 91: x and y (0.2 m), z + 10 (0.1 m), heading (84 steps).\nreturn [[\n%s\n]]\n"
                    % ("west" if n == 1 else "east", THIN, TILE, body))
        print("%s: %d tiles, %d places, %d bytes" % (os.path.basename(name), len(part), sum(map(len, part.values())), os.path.getsize(name)))
    print("%d homes, %d of %d places kept" % (len(rows), len(kept), len(spots)))


STEPS = {"points": points, "homes": do_homes, "cover": cover, "native": native, "under": under, "write": write}


def main(argv):
    if len(argv) < 3 or argv[1] not in STEPS:
        print(__doc__)
        return 2
    o = {"work": argv[2]}
    for k in range(3, len(argv) - 1, 2):
        o[argv[k].lstrip("-")] = argv[k + 1]
    os.makedirs(o["work"], exist_ok=True)
    STEPS[argv[1]](o)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
