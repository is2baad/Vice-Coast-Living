# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""The map around one point, as triangles in world metres, and the questions a parked car asks of it. Read-only.

    index = Index(<index folder>, <game archive>, <map data folder>, <objects.json or None>)
    scene = index.scene(x, y, reach, z0, z1)
    scene.surfaces(x, y)            every surface a vertical ray meets: [(z, slope, name), ...] from the top down
    scene.ground(x, y, z)           the walkable surface nearest to z
    scene.over(x, y, z)             the first solid thing above z, or None
    scene.hits(x, y, z, heading, l, w, lo, hi)   the pieces that enter a box standing on z

The shapes are the drawn ones (level 0), not the collision ones, which these tools cannot read: a thing that is drawn
and has no collision is counted here, an invisible wall is not. Nothing here was seen in the game.
<index folder> is written by tools/index_drawables.py, <map data folder> by tools/survey_map.py.
"""
import glob
import io
import json
import math
import os
import re

import drawable as D
import mapdata as M
import siteview as S

FAR = 260.0          # a map file is opened when it places something this close
LOD = re.compile(r"_lod|slod|_proxy|_reflect|_shadow")
# drawn, but a car or a roof is not stopped by them
SOFT = re.compile(r"tree|palm|bush|hedge|plant|grass|fern|foliage|leaf|leaves|ivy|weed|flower|vine|shrub|decal|puddle|"
                  r"litter|cable|wire|_glow|light_?cone|mangrove|frond|banana|debris|dirt_|stain|crack|_vfx|shadow|"
                  r"cars?_static|volume|overlay")
CELL = 2.0
SIDES = ((0, 1, 3), (0, 3, 2), (4, 6, 7), (4, 7, 5), (0, 4, 5), (0, 5, 1), (2, 3, 7), (2, 7, 6), (0, 2, 6), (0, 6, 4), (1, 5, 7), (1, 7, 3))


def model_index(folder, archive):
    found, stem = {}, os.path.basename(archive)
    for name in sorted(glob.glob(os.path.join(folder, stem + ".*.txt"))):
        for line in open(name, encoding="ascii", errors="replace"):
            w = line.split()
            if len(w) >= 4 and not line.startswith("#"):
                found.setdefault(w[1], []).append(int(w[0]))
    return found


def light(v, p, budget):
    """As drawable.mesh, but only the chosen level is decoded: the most detailed one under `budget` triangles, else the lightest."""
    base, best = D.base_of(v), None
    for slot in range(4):
        lv = D.vptr(v, base + 0x50 + 8 * slot)
        if lv is None:
            continue
        geos, n, models = [], 0, D.vptr(v, lv)
        for i in range(D.u16(v, lv + 8)):
            m = D.vptr(v, models + 8 * i)
            at = D.vptr(v, m + 0x08)
            for j in range(D.u16(v, m + 0x10)):
                g = D.vptr(v, at + 8 * j)
                n += D.u32(p, D.pptr(v, D.vptr(v, D.vptr(v, g + 0x40)) + 0x18) + 4)
                geos.append(g)
        if geos and (best is None or n < best[0]):
            best = (n, slot, geos)
        if best and best[0] <= budget:
            break
    if not best:
        return None
    pos, tris, lost = [], [], 0
    for g in best[2]:
        try:
            gp, gt = D._geometry(v, p, g)
        except Exception:
            lost += 1
            continue
        k = len(pos)
        pos.extend(gp)
        tris.extend([a + k, b + k, c + k] for a, b, c in gt if max(a, b, c) < len(gp))
    return (pos, tris, best[1], lost) if tris else None


class Index:
    def __init__(self, folder, archive, maps, catalogue=None):
        self.f = open(archive, "rb")
        self.offsets = model_index(folder, archive)
        self.names = {M.joaat(n): n for n in self.offsets}
        self.known = {}
        if catalogue:
            for o in json.load(io.open(catalogue, encoding="utf-8"))["objects"]:
                a = o.get("archetype") or {}
                self.names.setdefault(M.joaat(o["name"]), o["name"])
                if a.get("bb_min") and a.get("bb_max"):
                    self.known[o["name"]] = (a["bb_min"], a["bb_max"])
        self.kinds, self.inside, seen = {}, [], set()
        for line in open(os.path.join(maps, "sites-mlo-levels.jsonl"), encoding="utf-8"):
            r = json.loads(line)
            if r["t"] == "mlo":
                self.kinds.setdefault(r["name_word"], r)
            elif r["t"] == "instance":
                key = (r["archetype_word"], tuple(round(v, 1) for v in r["position"]))
                if key not in seen:
                    seen.add(key)
                    self.inside.append(r)
        self.files = []
        for line in open(os.path.join(maps, "sites-entites-levels.jsonl"), encoding="utf-8"):
            if '"t":"ents"' not in line[:60]:
                continue
            r = json.loads(line)
            xs, ys = [e[3] for e in r["e"]], [e[4] for e in r["e"]]
            self.files.append((r["offset"], min(xs), min(ys), max(xs), max(ys)))
        self.boxes, self.meshes, self.opened = {}, {}, {}

    def box(self, name):
        if name not in self.boxes:
            got = None
            for at in self.offsets.get(name, ()):
                try:
                    v = D.inflate(self.f, at, 64 << 20)[0]
                    try:
                        base = D.base_of(v)
                    except Exception:
                        v = D.head_before(self.f, at) + v
                        base = D.base_of(v)
                    got = (D.f3(v, base + 0x30), D.f3(v, base + 0x40))
                    break
                except Exception:                       # one unreadable model must not stop the work
                    continue
            self.boxes[name] = got or self.known.get(name)
        return self.boxes[name]

    def mesh(self, name, budget=1 << 30):
        """(points, triangles, ...) of a model: its most detailed level under `budget` triangles, or None."""
        if name not in self.meshes:
            got = None
            for at in self.offsets.get(name, ()):
                try:
                    v, p = D.streams(self.f, at)
                    got = D.mesh(D.read(v, p), budget) if budget >= 1 << 30 else light(v, p, budget)
                    if got:
                        break
                except Exception:
                    continue
            self.meshes[name] = got
        return self.meshes[name]

    def placed(self, x, y, reach):
        """[(name or hash, matrix, "map" or the interior's word)] of what may reach the disc."""
        out = []
        for j in self.inside:
            a = self.kinds.get(j["archetype_word"])
            if not a:
                continue
            m = S.placement(j["position"], j["rotation"], j.get("scale_xy") or 1.0, j.get("scale_z") or 1.0)
            b = S.box_of(m, a["bb_min"], a["bb_max"])
            if b[0] > x + reach or b[3] < x - reach or b[1] > y + reach or b[4] < y - reach:
                continue
            for e in a["ents"]:
                if e:
                    h = int(e[1], 16)
                    out.append((self.names.get(h, h), S.compose(m, S.placement(e[2:5], S.conj(e[5:9]))), j["archetype_word"]))
        for at, x0, y0, x1, y1 in self.files:
            if x0 - FAR > x or x1 + FAR < x or y0 - FAR > y or y1 + FAR < y:
                continue
            if at not in self.opened:
                try:
                    self.opened[at] = M.entities(self.f, at) or []
                except Exception:
                    self.opened[at] = []
            for e in self.opened[at]:
                p = e["pos"]
                if not e["interior"] and math.hypot(p[0] - x, p[1] - y) < FAR + reach:
                    out.append((self.names.get(e["name"], e["name"]),
                                S.placement(p, S.conj(e["quat"]), e["sxy"] or 1.0, e["sz"] or 1.0), "map"))
        return out

    def interiors_at(self, x0, y0, z0, x1, y1, z1):
        """The interiors whose box meets a box of the world."""
        out = []
        for j in self.inside:
            a = self.kinds.get(j["archetype_word"])
            if a:
                m = S.placement(j["position"], j["rotation"], j.get("scale_xy") or 1.0, j.get("scale_z") or 1.0)
                b = S.box_of(m, a["bb_min"], a["bb_max"])
                if S.boxes_meet(b, (x0, y0, z0, x1, y1, z1)):
                    out.append((j["archetype_word"], b, a))
        return out

    def scene(self, x, y, reach, z0, z1, small=0.0):
        """`small`: pieces of interiors under this size (metres) are left out."""
        return Scene(self, x, y, reach, z0, z1, small)


class Scene:
    def __init__(self, index, x, y, reach, z0, z1, small=0.0):
        self.x, self.y, self.reach = x, y, reach
        self.tris, self.grid, self.things = [], {}, []
        self.unknown, self.unread = 0, {}
        roi = (x - reach, y - reach, z0, x + reach, y + reach, z1)
        done = set()
        for name, m, source in index.placed(x, y, reach):
            o = m[1]
            here = roi[0] <= o[0] <= roi[3] and roi[1] <= o[1] <= roi[4] and roi[2] <= o[2] <= roi[5]
            if isinstance(name, int):
                self.unknown += here
                continue
            if LOD.search(name):
                continue
            key = (name, round(o[0], 2), round(o[1], 2), round(o[2], 2))
            if key in done:
                continue
            done.add(key)
            if here:
                self.things.append((name, o, m, source))
            box = index.box(name)
            if box is None:
                if here:
                    self.unread[name] = self.unread.get(name, 0) + 1
                continue
            if source != "map" and max(box[1][k] - box[0][k] for k in range(3)) < small:
                continue
            r = max(math.hypot(a, b) for a in (box[0][0], box[1][0]) for b in (box[0][1], box[1][1]))
            if not S.boxes_meet(S.box_of(m, (-r, -r, box[0][2]), (r, r, box[1][2])), roi):
                continue
            mesh = index.mesh(name)
            tris = mesh and mesh[1]
            if mesh:
                pts = [S.apply(m, p) for p in mesh[0]]
            else:                                       # its size is known, not its shape: a plain box, unless it is a building
                self.unread[name] = self.unread.get(name, 0) + 1
                lo, hi = box
                if max(hi[0] - lo[0], hi[1] - lo[1]) > 8:
                    continue
                pts = [S.apply(m, (a, b, c)) for c in (lo[2], hi[2]) for b in (lo[1], hi[1]) for a in (lo[0], hi[0])]
                tris = SIDES
            for a, b, c in tris:
                self._add(pts[a], pts[b], pts[c], name, roi)

    def _add(self, a, b, c, name, roi):
        x0, x1 = min(a[0], b[0], c[0]), max(a[0], b[0], c[0])
        y0, y1 = min(a[1], b[1], c[1]), max(a[1], b[1], c[1])
        if x0 > roi[3] or x1 < roi[0] or y0 > roi[4] or y1 < roi[1]:
            return
        if min(a[2], b[2], c[2]) > roi[5] or max(a[2], b[2], c[2]) < roi[2]:
            return
        n = len(self.tris)
        self.tris.append((a, b, c, name))
        fl = math.floor
        for i in range(fl(max(x0, roi[0]) / CELL), fl(min(x1, roi[3]) / CELL) + 1):
            for j in range(fl(max(y0, roi[1]) / CELL), fl(min(y1, roi[4]) / CELL) + 1):
                self.grid.setdefault((i, j), []).append(n)

    def surfaces(self, x, y, soft=False):
        out = []
        for n in self.grid.get((math.floor(x / CELL), math.floor(y / CELL)), ()):
            a, b, c, name = self.tris[n]
            d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
            if abs(d) < 1e-9:
                continue
            u = ((b[1] - c[1]) * (x - c[0]) + (c[0] - b[0]) * (y - c[1])) / d
            v = ((c[1] - a[1]) * (x - c[0]) + (a[0] - c[0]) * (y - c[1])) / d
            if u < -1e-6 or v < -1e-6 or u + v > 1 + 1e-6 or (not soft and SOFT.search(name)):
                continue
            ux, uy, uz = b[0] - a[0], b[1] - a[1], b[2] - a[2]
            vx, vy, vz = c[0] - a[0], c[1] - a[1], c[2] - a[2]
            nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
            out.append((u * a[2] + v * b[2] + (1 - u - v) * c[2],
                        abs(nz) / (math.sqrt(nx * nx + ny * ny + nz * nz) or 1), name))
        out.sort(key=lambda s: -s[0])
        return out

    def ground(self, x, y, z, up=0.8, down=2.5):
        """The highest walkable surface from `up` over z to `down` under it."""
        for s in self.surfaces(x, y):
            if s[0] <= z + up and s[1] > 0.25:            # 0.34: the edge of a kerb
                return s if s[0] >= z - down else None
        return None

    def over(self, x, y, z, gap=1.6):
        for s in reversed(self.surfaces(x, y)):
            if s[0] > z + gap:
                return s
        return None

    def hits(self, x, y, z, heading, length=5.8, width=2.6, lo=0.35, hi=2.2, first=True):
        """Names of the pieces that enter a box: heading as the game gives it (forward = -sin, cos)."""
        fx, fy = -math.sin(heading), math.cos(heading)
        rx, ry = fy, -fx
        reach = math.hypot(length, width) / 2
        seen, names = set(), {}
        fl = math.floor
        for i in range(fl((x - reach) / CELL), fl((x + reach) / CELL) + 1):
            for j in range(fl((y - reach) / CELL), fl((y + reach) / CELL) + 1):
                for n in self.grid.get((i, j), ()):
                    if n in seen:
                        continue
                    seen.add(n)
                    t = self.tris[n]
                    if t[3] in names or max(t[0][2], t[1][2], t[2][2]) < z + lo or min(t[0][2], t[1][2], t[2][2]) > z + hi:
                        continue
                    if SOFT.search(t[3]):
                        continue
                    poly = [((p[0] - x) * rx + (p[1] - y) * ry, (p[0] - x) * fx + (p[1] - y) * fy, p[2] - z) for p in t[:3]]
                    if _enters(poly, (width / 2, length / 2, lo, hi)):
                        names[t[3]] = True
                        if first:
                            return list(names)
        return list(names)


def _enters(poly, box):
    w, l, lo, hi = box
    for axis, sign, limit in ((0, 1, w), (0, -1, w), (1, 1, l), (1, -1, l), (2, 1, hi), (2, -1, -lo)):
        out, n = [], len(poly)
        for k in range(n):
            p, q = poly[k], poly[(k + 1) % n]
            a, b = limit - sign * p[axis], limit - sign * q[axis]
            if a >= 0:
                out.append(p)
            if (a >= 0) != (b >= 0):
                s = a / (a - b)
                out.append(tuple(p[i] + (q[i] - p[i]) * s for i in range(3)))
        poly = out
        if not poly:
            return False
    return True
