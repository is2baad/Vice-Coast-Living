# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""The pure part of the site viewer: frames, placements, the cut to the region shown, and the report computed from
the geometry. No file is read here and nothing of the game is needed: tools/build_site_views.py feeds it, and
tests/site_views.py checks it on shapes made by hand.

THE SITE FRAME. A building of core/vcl_buildings.luau has an axis u = (ux, uy) that points from the corridor into
the empty volume, and doors given on the face of the volume. In the site frame:

    origin  door 1 (on the face of the volume), at the height of the floor
    x       along the wall, r = (uy, -ux): positive to the right when facing into the building (the `s` of a layout)
    y       along u, into the volume (the corridor is at y < -hall)
    z       up from the floor

The empty volume is the box  lo <= x <= hi,  0 <= y <= depth,  0 <= z <= height.

Everything computed here comes from the game's files. None of it has been seen in the game, and what the game
fails to draw or to load at run time cannot be known from the files.
"""
import math

CELL = 0.25          # size of a cell of the plan used for the floor, the ceiling and what stands in the volume
FLOOR_BAND = (-0.40, 0.30)      # a surface this close to the floor height is the floor
HEAD_ROOM = 1.80     # a surface above this is a ceiling, not something standing in the room
INNER = 0.15         # the volume is shrunk by this before asking what stands inside it (its own walls do not count)
INSIDE_Z = (0.30, 2.40)
STEP = 0.10          # spacing of the points taken on a triangle
WALL_BIN = 0.05


# ---------------------------------------------------------------- frames and placements

def frame(b):
    """The site frame of a building of js/buildings-data.js: (origin x, y, z, ux, uy)."""
    g, d = b["geo"], b["doors"][0]
    n = math.hypot(g["ux"], g["uy"])
    return (d["x"], d["y"], g["floor"], g["ux"] / n, g["uy"] / n)


def to_site(f, x, y, z):
    ox, oy, oz, ux, uy = f
    dx, dy = x - ox, y - oy
    return (dx * uy - dy * ux, dx * ux + dy * uy, z - oz)


def to_world(f, x, y, z):
    ox, oy, oz, ux, uy = f
    return (ox + x * uy + y * ux, oy - x * ux + y * uy, oz + z)


def site_matrix(f):
    """World -> site as (rows, translation):  p' = rows . p + t."""
    ox, oy, oz, ux, uy = f
    rows = ((uy, -ux, 0.0), (ux, uy, 0.0), (0.0, 0.0, 1.0))
    return rows, tuple(-(r[0] * ox + r[1] * oy + r[2] * oz) for r in rows)


def quat_rows(q):
    """Rotation matrix (rows) of a unit quaternion (x, y, z, w)."""
    x, y, z, w = q
    n = math.sqrt(x * x + y * y + z * z + w * w) or 1.0
    x, y, z, w = x / n, y / n, z / n, w / n
    return ((1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)),
            (2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)),
            (2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)))


def conj(q):
    return (-q[0], -q[1], -q[2], q[3])


def placement(pos, q, sxy=1.0, sz=1.0):
    """Local -> parent for an object placed at `pos` with rotation `q` and scale: (rows, translation)."""
    r = quat_rows(q)
    return tuple((row[0] * sxy, row[1] * sxy, row[2] * sz) for row in r), tuple(pos)


def compose(outer, inner):
    """outer(inner(p))."""
    (a, ta), (b, tb) = outer, inner
    rows = tuple(tuple(sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)) for i in range(3))
    return rows, tuple(sum(a[i][k] * tb[k] for k in range(3)) + ta[i] for i in range(3))


def apply(m, p):
    r, t = m
    return (r[0][0] * p[0] + r[0][1] * p[1] + r[0][2] * p[2] + t[0],
            r[1][0] * p[0] + r[1][1] * p[1] + r[1][2] * p[2] + t[1],
            r[2][0] * p[0] + r[2][1] * p[1] + r[2][2] * p[2] + t[2])


def box_of(m, lo, hi):
    """Axis-aligned box, after `m`, of the local box lo..hi: (x0, y0, z0, x1, y1, z1)."""
    pts = [apply(m, (x, y, z)) for x in (lo[0], hi[0]) for y in (lo[1], hi[1]) for z in (lo[2], hi[2])]
    return tuple(min(p[k] for p in pts) for k in range(3)) + tuple(max(p[k] for p in pts) for k in range(3))


def boxes_meet(a, b):
    return all(a[k] <= b[k + 3] and b[k] <= a[k + 3] for k in range(3))


# ---------------------------------------------------------------- the region shown

def volume(b):
    """The empty volume of a building, in its site frame: (x0, y0, z0, x1, y1, z1)."""
    g, d = b["geo"], b["doors"][0]
    return (d["lo"], 0.0, 0.0, d["hi"], g["depth"], g["height"])


def region(b, pad=15.0, below=4.5, above=4.5):
    """What the view keeps: the volume and `pad` metres around it, a storey below and above."""
    v = volume(b)
    return (v[0] - pad, v[1] - pad, -below, v[3] + pad, v[4] + pad, v[5] + above)


def cut(points, tris, box):
    """The triangles that touch `box` (kept whole: nothing is sliced), with only the points they use.
    Returns (points, triangles)."""
    used, out = {}, []
    pts = []
    x0, y0, z0, x1, y1, z1 = box
    for a, b, c in tris:
        pa, pb, pc = points[a], points[b], points[c]
        if (max(pa[0], pb[0], pc[0]) < x0 or min(pa[0], pb[0], pc[0]) > x1 or
                max(pa[1], pb[1], pc[1]) < y0 or min(pa[1], pb[1], pc[1]) > y1 or
                max(pa[2], pb[2], pc[2]) < z0 or min(pa[2], pb[2], pc[2]) > z1):
            continue
        tri = []
        for k in (a, b, c):
            n = used.get(k)
            if n is None:
                n = used[k] = len(pts)
                pts.append(points[k])
            tri.append(n)
        out.append(tri)
    return pts, out


# ---------------------------------------------------------------- the file

FORMAT, VERSION, UNIT = "vcl-site-view", 1, 0.01


def pack_piece(name, source, points, tris, extra=None):
    """One piece of a site file: integer centimetres in the site frame."""
    p = {"name": name, "from": source, "v": [int(round(c / UNIT)) for q in points for c in q],
         "i": [k for t in tris for k in t]}
    p.update(extra or {})
    return p


def unpack_piece(p):
    v = p["v"]
    return ([(v[k] * UNIT, v[k + 1] * UNIT, v[k + 2] * UNIT) for k in range(0, len(v), 3)],
            [p["i"][k:k + 3] for k in range(0, len(p["i"]), 3)])


def check_file(d):
    """None when `d` is a well-formed site file, else what is wrong with it."""
    if not isinstance(d, dict) or d.get("format") != FORMAT:
        return "not a site view"
    if d.get("version") != VERSION:
        return "another version"
    for key in ("id", "frame", "volume", "doors", "pieces", "report"):
        if key not in d:
            return "no " + key
    for n, p in enumerate(d["pieces"]):
        v, i = p.get("v"), p.get("i")
        if not isinstance(v, list) or not isinstance(i, list) or len(v) % 3 or len(i) % 3:
            return "piece %d: lists of the wrong length" % n
        if i and (min(i) < 0 or max(i) >= len(v) // 3):
            return "piece %d: a triangle points outside the piece" % n
        if not isinstance(p.get("name"), str) or p.get("from") not in ("interior", "map"):
            return "piece %d: no name or origin" % n
    return None


# ---------------------------------------------------------------- the report

def _normal_z(pa, pb, pc):
    ux, uy, uz = pb[0] - pa[0], pb[1] - pa[1], pb[2] - pa[2]
    vx, vy, vz = pc[0] - pa[0], pc[1] - pa[1], pc[2] - pa[2]
    nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
    n = math.sqrt(nx * nx + ny * ny + nz * nz)
    return (nz / n if n > 1e-12 else 0.0), n / 2


def _points(pa, pb, pc, step=STEP, cap=300):
    """Points spread on a triangle, about `step` apart, and the area each one stands for."""
    edge = max(math.dist(pa, pb), math.dist(pb, pc), math.dist(pa, pc))
    n = max(1, min(cap, int(math.ceil(edge / step))))
    area = _normal_z(pa, pb, pc)[1] / (n * (n + 1) / 2)
    out = []
    for i in range(n):
        for j in range(n - i):
            a, b = (i + 1 / 3) / n, (j + 1 / 3) / n
            out.append((pa[0] + a * (pb[0] - pa[0]) + b * (pc[0] - pa[0]),
                        pa[1] + a * (pb[1] - pa[1]) + b * (pc[1] - pa[1]),
                        pa[2] + a * (pb[2] - pa[2]) + b * (pc[2] - pa[2])))
    return out, area


class Plan:
    """Vertical rays through the centres of the cells of a rectangle of the plan: every surface each ray meets."""

    def __init__(self, x0, y0, x1, y1, cell=CELL, z0=-1e9, z1=1e9):
        self.x0, self.y0, self.cell, self.z0, self.z1 = x0, y0, cell, z0, z1
        self.nx = max(1, int(math.ceil((x1 - x0) / cell - 1e-9)))
        self.ny = max(1, int(math.ceil((y1 - y0) / cell - 1e-9)))
        self.hits = {}                      # (i, j) -> [(z, piece), ...]

    def add(self, pa, pb, pc, piece):
        c = self.cell
        i0 = max(0, int(math.floor((min(pa[0], pb[0], pc[0]) - self.x0) / c - 0.5)))
        i1 = min(self.nx - 1, int(math.ceil((max(pa[0], pb[0], pc[0]) - self.x0) / c - 0.5)))
        j0 = max(0, int(math.floor((min(pa[1], pb[1], pc[1]) - self.y0) / c - 0.5)))
        j1 = min(self.ny - 1, int(math.ceil((max(pa[1], pb[1], pc[1]) - self.y0) / c - 0.5)))
        if i0 > i1 or j0 > j1:
            return
        d = (pb[1] - pc[1]) * (pa[0] - pc[0]) + (pc[0] - pb[0]) * (pa[1] - pc[1])
        if abs(d) < 1e-9:
            return                          # seen edge-on from above: no ray crosses it
        for i in range(i0, i1 + 1):
            x = self.x0 + (i + 0.5) * c
            for j in range(j0, j1 + 1):
                y = self.y0 + (j + 0.5) * c
                wa = ((pb[1] - pc[1]) * (x - pc[0]) + (pc[0] - pb[0]) * (y - pc[1])) / d
                wb = ((pc[1] - pa[1]) * (x - pc[0]) + (pa[0] - pc[0]) * (y - pc[1])) / d
                wc = 1 - wa - wb
                if wa < -1e-6 or wb < -1e-6 or wc < -1e-6:
                    continue
                z = wa * pa[2] + wb * pb[2] + wc * pc[2]
                if self.z0 <= z <= self.z1:
                    self.hits.setdefault((i, j), []).append((z, piece))

    def cells(self, x0, y0, x1, y1):
        """The cells whose centre lies in the rectangle."""
        out = []
        for i in range(self.nx):
            x = self.x0 + (i + 0.5) * self.cell
            if x0 <= x <= x1:
                for j in range(self.ny):
                    if y0 <= self.y0 + (j + 0.5) * self.cell <= y1:
                        out.append((i, j))
        return out


def _median(values):
    s = sorted(values)
    return s[len(s) // 2] if s else None


def _walls(points, along, across, lo, hi, a0, a1):
    """Vertical surfaces as planes: for the points whose `across` coordinate lies in a0..a1, the positions
    (bins of 5 cm) where a wall runs, with the share of lo..hi (along the other axis) it covers. A surface that
    covers less than 30 % of that side is not counted as a wall."""
    bins = {}
    n = max(1, int(math.ceil((hi - lo) / CELL)))
    for p in points:
        if a0 <= p[across] <= a1 and lo <= p[along] <= hi:
            bins.setdefault(int(math.floor(p[across] / WALL_BIN + 0.5)), set()).add(min(n - 1, int((p[along] - lo) / CELL)))
    out, last = [], None
    for k in sorted(bins):
        share = len(bins[k]) / n
        if share < 0.3:
            continue
        if last is not None and k - last <= 2:          # a thick or stepped wall: one entry, where it covers most
            if share > out[-1][1]:
                out[-1] = [round(k * WALL_BIN, 2), round(share, 2)]
        else:
            out.append([round(k * WALL_BIN, 2), round(share, 2)])
        last = k
    return out


def report(b, pieces):
    """What the geometry says of a site. `pieces` is a list of (name, points, triangles) in the site frame.
    Returns (report dict, set of the pieces that stand inside the volume)."""
    x0, _, _, x1, depth, height = volume(b)
    hall = b["geo"].get("hall") or 0.0
    front = hall + 2.5
    # Only what lies in the region read counts: a triangle that reaches it is kept whole and may run far above or
    # below, where the rest of the building was not read.
    roi = region(b)
    plan = Plan(x0 - 1.0, -front, x1 + 1.0, depth + 1.0, z0=roi[2], z1=roi[5])
    in_box = (x0 + INNER, INNER, INSIDE_Z[0], x1 - INNER, depth - INNER, min(height, INSIDE_Z[1]))
    wall_box = (x0 - 3.0, -hall - 3.0, 0.5, x1 + 3.0, depth + 3.0, 2.0)
    inside_area, inside_cells, wall_pts = {}, set(), []
    for n, (_name, pts, tris) in enumerate(pieces):
        for a, b_, c in tris:
            pa, pb, pc = pts[a], pts[b_], pts[c]
            lo = (min(pa[0], pb[0], pc[0]), min(pa[1], pb[1], pc[1]), min(pa[2], pb[2], pc[2]))
            hi = (max(pa[0], pb[0], pc[0]), max(pa[1], pb[1], pc[1]), max(pa[2], pb[2], pc[2]))
            box = lo + hi
            plan.add(pa, pb, pc, n)
            touches_in, touches_wall = boxes_meet(box, in_box), boxes_meet(box, wall_box)
            if not (touches_in or touches_wall):
                continue
            nz, _area = _normal_z(pa, pb, pc)
            if not touches_in and abs(nz) >= 0.3:
                continue
            sample, each = _points(pa, pb, pc)
            for p in sample:
                if touches_in and all(in_box[k] <= p[k] <= in_box[k + 3] for k in range(3)):
                    inside_area[n] = inside_area.get(n, 0.0) + each
                    inside_cells.add((int((p[0] - x0) / CELL), int(p[1] / CELL)))
                if touches_wall and abs(nz) < 0.3 and wall_box[2] <= p[2] <= wall_box[5]:
                    wall_pts.append(p)

    # floor, ceiling, and what a vertical ray meets at body height, cell by cell of the volume
    cells = plan.cells(x0, 0.0, x1, depth)
    floor, ceil, body, drops, floor_by, floor_z = 0, [], 0, [], {}, []
    for key in cells:
        hits = plan.hits.get(key, ())
        f = [h for h in hits if FLOOR_BAND[0] <= h[0] <= FLOOR_BAND[1]]
        if f:
            floor += 1
            top = max(f)
            floor_z.append(top[0])
            floor_by[top[1]] = floor_by.get(top[1], 0) + 1
        else:
            under = [h[0] for h in hits if h[0] < FLOOR_BAND[0]]
            drops.append(-max(under) if under else None)
        c = [h[0] for h in hits if h[0] >= HEAD_ROOM]
        if c:
            ceil.append(min(c))
        if any(FLOOR_BAND[1] < h[0] < HEAD_ROOM for h in hits):
            body += 1
    total = max(1, len(cells))
    known = [d for d in drops if d is not None]
    # the corridor: a floor in front of each door
    doors = []
    for d in b["doors"]:
        s = d.get("at", 0.0)
        cc = plan.cells(s - 0.5, -hall - 1.6, s + 0.5, -hall - 0.1)
        got, by = 0, {}
        for key in cc:
            f = [h for h in plan.hits.get(key, ()) if FLOOR_BAND[0] <= h[0] <= FLOOR_BAND[1]]
            if f:
                got += 1
                by[max(f)[1]] = by.get(max(f)[1], 0) + 1
        best = max(by, key=by.get) if by else None
        doors.append({"n": d.get("n"), "at": round(s, 2), "floor": round(got / max(1, len(cc)), 2),
                      "piece": pieces[best][0] if best is not None else None})
    standing = sorted(((a, n) for n, a in inside_area.items() if a >= 0.05), reverse=True)
    inner_cells = max(1, int(math.ceil((x1 - x0 - 2 * INNER) / CELL)) * int(math.ceil((depth - 2 * INNER) / CELL)))
    rep = {
        "cell": CELL,
        "floor": {"covered": round(floor / total, 3), "z": round(_median(floor_z), 2) if floor_z else None,
                  "pieces": [pieces[n][0] for n, _ in sorted(floor_by.items(), key=lambda q: -q[1])[:3]],
                  "hole_cells": len(drops), "hole_drop": round(_median(known), 2) if known else None,
                  "hole_bottomless": sum(1 for d in drops if d is None)},
        "ceiling": {"covered": round(len(ceil) / total, 3), "height": round(_median(ceil), 2) if ceil else None,
                    "lowest": round(min(ceil), 2) if ceil else None},
        "inside": {"area": round(sum(a for a, _ in standing), 2),
                   "cells": round(min(1.0, len(inside_cells) / inner_cells), 3),
                   "rays": round(body / total, 3),
                   "pieces": [{"name": pieces[n][0], "area": round(a, 2)} for a, n in standing[:12]],
                   "count": len(standing)},
        "corridor": {"doors": doors, "found": bool(doors) and all(d["floor"] >= 0.5 for d in doors)},
        "walls": {"front": _walls(wall_pts, 0, 1, x0, x1, -hall - 0.6, 0.6),
                  "back": _walls(wall_pts, 0, 1, x0, x1, depth - 1.5, depth + 3.0),
                  "left": _walls(wall_pts, 1, 0, 0.0, depth, x0 - 3.0, x0 + 1.5),
                  "right": _walls(wall_pts, 1, 0, 0.0, depth, x1 - 1.5, x1 + 3.0)},
    }
    rep["verdict"], rep["score"] = verdict(rep)
    return rep, {n for _, n in standing}


def verdict(rep):
    """A short reading of the report and a mark out of 100 used to sort sites (higher is better)."""
    f, i, c = rep["floor"]["covered"], rep["inside"]["cells"], rep["corridor"]["found"]
    notes = []
    if f < 0.5:
        notes.append("no floor under most of the volume")
    elif f < 0.9:
        notes.append("floor under part of the volume only")
    else:
        notes.append("floor under the volume")
    if i > 0.25:
        notes.append("the volume is largely occupied")
    elif i > 0.005:
        notes.append("something stands in the volume")
    else:
        notes.append("volume clear")
    notes.append("corridor floor in front of every door" if c else "no corridor floor in front of a door")
    h = rep["ceiling"]["height"]
    if h is None:
        notes.append("no ceiling found")
    elif h < 2.4:
        notes.append("low ceiling")
    score = 40 * max(0.0, 1 - 4 * i) + 30 * f + (20 if c else 0) + (10 if h is not None and h >= 2.4 else 0)
    return ", ".join(notes), int(round(score))
