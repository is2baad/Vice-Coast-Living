# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Builds core/vcl_skyline.luau: how high things stand around a point of the map.

    python tools/build_skyline.py <map data folder> --catalogue objects.json [--out core/vcl_skyline.luau] [--dry]

Reads the local survey of the game's map files, one line at a time (nothing is read from the game itself):
    levels.jsonl, story000.jsonl    per map file: its occlusion boxes and meshes, and the box around what it places.
                                    Same volumes as occlusion-carte.json (which is made from these files), but one
                                    line per map file, so they can be streamed.
    sites-entites-levels.jsonl      every object placed by the map: model and position
    objects.json (--catalogue)      public RAGE Tools object list: the size of the models it knows

Each cell of a CELL m grid keeps the highest top of whatever touches it, from three sources in this order:
  1. occlusion volumes. The part of a triangle inside the cell counts, not the whole triangle.
  2. placed objects: antennas, air conditioning, cranes... Their rotation is not in the survey, so a model of known
     size covers the circle it can turn in; a model of unknown size counts as a point at its position.
  3. boxes around map files (at most EXTENT m wide) that rise more than GAP m above everything known under them:
     something in there is missing from 1 and 2, so the whole box is raised.
Left out as strays: anything whose BASE is above SKY m (things parked in the sky), and occlusion triangles more than
SHEET m wide (a world-size sheet far out at sea).

Heights are rounded UP to the metre. The survey is offline: only the points quoted in the tests were measured in game.
"""
import array
import json
import math
import os
import re
import sys
import time

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

AREA = (-8256, -7168, 2688, 5120)   # the sites of vcl_sites.luau and about 600 m around, in whole tiles
CELL, SIDE = 8, 8                   # metres per cell, cells per tile side
TILE = CELL * SIDE
SKY = 500.0         # the highest ground of the map is about 470 m
SHEET = 1000.0
EXTENT = 120.0
GAP = 3.0
FINE = 60.0         # tiles that stay under this keep a single height: no home is ever placed that low
FLAT = 4            # so do tiles whose cells differ by less than this
NONE = -1e9
BLOCK = 32          # tiles per DETAIL string

ALPHABET = [chr(c) for c in range(35, 127) if c != 92]      # 91 characters that need no escape in a Lua string
BASE = len(ALPHABET)

X0, Y0, X1, Y1 = AREA
NX, NY = (X1 - X0) // CELL, (Y1 - Y0) // CELL
GRID = array.array("d", [NONE]) * (NX * NY)


def joaat(text):
    h = 0
    for c in text.lower().encode("latin-1"):
        h = (h + c) & 0xFFFFFFFF
        h = (h + (h << 10)) & 0xFFFFFFFF
        h ^= h >> 6
    h = (h + (h << 3)) & 0xFFFFFFFF
    h ^= h >> 11
    return (h + (h << 15)) & 0xFFFFFFFF


def span(x0, y0, x1, y1):
    """Cells touched by a rectangle, cut to the area."""
    return (max(0, int((x0 - X0) // CELL)), max(0, int((y0 - Y0) // CELL)),
            min(NX - 1, int((x1 - X0) // CELL)), min(NY - 1, int((y1 - Y0) // CELL)))


def fill(x0, y0, x1, y1, z):
    i0, j0, i1, j1 = span(x0, y0, x1, y1)
    for j in range(j0, j1 + 1):
        for k in range(j * NX + i0, j * NX + i1 + 1):
            if GRID[k] < z:
                GRID[k] = z


def cut(poly, axis, at, keep_above):
    """The part of a polygon on one side of a line (Sutherland-Hodgman)."""
    out, p = [], poly[-1]
    dp = p[axis] - at if keep_above else at - p[axis]
    for q in poly:
        dq = q[axis] - at if keep_above else at - q[axis]
        if (dp < 0) != (dq < 0):
            t = dp / (dp - dq)
            out.append((p[0] + t * (q[0] - p[0]), p[1] + t * (q[1] - p[1]), p[2] + t * (q[2] - p[2])))
        if dq >= 0:
            out.append(q)
        p, dp = q, dq
    return out


def face(poly):
    """A flat polygon of an occlusion volume."""
    xs, ys = [p[0] for p in poly], [p[1] for p in poly]
    top = max(p[2] for p in poly)
    x0, y0, x1, y1 = min(xs), min(ys), max(xs), max(ys)
    if x1 < X0 or y1 < Y0 or x0 >= X1 or y0 >= Y1:
        return
    i0, j0, i1, j1 = span(x0, y0, x1, y1)
    if top <= FINE or (i0 == i1 and j0 == j1):
        fill(x0, y0, x1, y1, top)
        return
    for i in range(i0, i1 + 1):
        at = X0 + i * CELL
        col = cut(cut(poly, 0, at, True) or poly[:0], 0, at + CELL, False) if i0 != i1 else poly
        if not col:
            continue
        for j in range(j0, j1 + 1):
            at = Y0 + j * CELL
            part = cut(col, 1, at, True) if j0 != j1 else col
            part = cut(part, 1, at + CELL, False) if part and j0 != j1 else part
            if part:
                z = max(p[2] for p in part)
                if GRID[j * NX + i] < z:
                    GRID[j * NX + i] = z


def volumes(folder, count):
    """Source 1. Returns the boxes around map files, for source 3."""
    seen, extents = set(), set()
    for name in ("levels.jsonl", "story000.jsonl"):
        for line in open(os.path.join(folder, name), encoding="utf-8"):
            r = json.loads(line)
            if r.get("entites"):
                extents.add(tuple(r["entites"]))
            if not (r.get("nb_boites") or r.get("nb_modeles")) or r["nom10"] in seen:
                continue
            seen.add(r["nom10"])
            for c in r["boites"]:
                count["occlusion boxes"] += 1
                for a, b, d, e in ((0, 1, 3, 2), (4, 5, 7, 6), (0, 1, 5, 4), (2, 3, 7, 6), (0, 2, 6, 4), (1, 3, 7, 5)):
                    face([c[a], c[b], c[d], c[e]])
            for m in r["modeles"]:
                if "v" not in m:
                    count["unreadable meshes"] += 1
                    continue
                count["occlusion meshes"] += 1
                v = m["v"]
                for t in m.get("t") or ():
                    p = [v[t[0]], v[t[1]], v[t[2]]]
                    if m["max"][0] - m["min"][0] > SHEET or m["max"][1] - m["min"][1] > SHEET:
                        if max(q[0] for q in p) - min(q[0] for q in p) > SHEET or \
                                max(q[1] for q in p) - min(q[1] for q in p) > SHEET:
                            count["sheet triangles left out"] += 1
                            continue
                    count["occlusion triangles"] += 1
                    face(p)
    return extents


def objects(folder, catalogue, count):
    """Source 2."""
    size = {}
    for o in json.load(open(catalogue, encoding="utf-8"))["objects"]:
        a = o.get("archetype") or {}
        lo, hi = a.get("bb_min"), a.get("bb_max")
        if lo and hi:
            size["%08X" % joaat(o["name"])] = (math.hypot(max(-lo[0], hi[0]), max(-lo[1], hi[1])), lo[2], hi[2])
    for line in open(os.path.join(folder, "sites-entites-levels.jsonl"), encoding="utf-8"):
        if '"t":"ents"' not in line[:60]:
            continue
        for e in json.loads(line)["e"]:
            x, y, z = e[3:6]
            if not (X0 <= x < X1 and Y0 <= y < Y1):
                continue
            count["placed objects"] += 1
            known = size.get(e[2])
            count["placed objects of unknown size"] += not known
            radius, low, high = known or (0.0, 0.0, 0.0)
            if z + low > SKY:
                count["objects in the sky left out"] += 1
                continue
            top = z + high
            i0, j0, i1, j1 = span(x - radius, y - radius, x + radius, y + radius)
            for j in range(j0, j1 + 1):
                dy = max(Y0 + j * CELL - y, 0.0, y - Y0 - (j + 1) * CELL)
                for i in range(i0, i1 + 1):
                    if GRID[j * NX + i] < top:
                        dx = max(X0 + i * CELL - x, 0.0, x - X0 - (i + 1) * CELL)
                        if dx * dx + dy * dy <= radius * radius:
                            GRID[j * NX + i] = top


def gaps(extents, count):
    """Source 3."""
    found = []
    for x0, y0, z0, x1, y1, z1 in sorted(extents):
        if not (0 < x1 - x0 <= EXTENT and 0 < y1 - y0 <= EXTENT):
            continue
        if x1 < X0 or y1 < Y0 or x0 >= X1 or y0 >= Y1:
            continue
        if z0 > SKY:
            count["map boxes in the sky left out"] += 1
            continue
        i0, j0, i1, j1 = span(x0, y0, x1, y1)
        known = max(GRID[j * NX + i] for j in range(j0, j1 + 1) for i in range(i0, i1 + 1))
        if z1 > known + GAP:
            found.append((x0, y0, x1, y1, z1))
    for box in found:           # after the search, so that the order of the files changes nothing
        fill(*box)
    count["map boxes raised"] = len(found)


def pair(n):
    return ALPHABET[n // BASE] + ALPHABET[n % BASE]


def encode():
    rows, detail = [], []
    for tj in range(NY // SIDE):
        row = []
        for ti in range(NX // SIDE):
            cells = [GRID[(tj * SIDE + j) * NX + ti * SIDE + i] for j in range(SIDE) for i in range(SIDE)]
            if max(cells) == NONE:
                row.append(pair(0))
                continue
            top = max(0, math.ceil(max(cells)))
            low = max(0, min(c for c in cells if c != NONE))
            if top <= FINE or (top - low < FLAT and min(cells) != NONE):
                row.append(pair(1 + top))
                continue
            step = max(1, math.ceil((top - low) / (BASE - 1)))
            row.append(pair(1000 + len(detail)))
            detail.append(pair(top) + ALPHABET[step] +
                          "".join(ALPHABET[min(BASE - 1, int((top - max(c, 0)) // step))] for c in cells))
        rows.append("".join(row))
    return rows, detail


CODE = r'''
local S = {}
S.CELL, S.TILE = CELL, TILE
S.LOWEST, S.HIGHEST = 90, 900       -- floors handed out by S.floor stay between these two
S.REACH, S.ABOVE = 45, 10           -- nothing within REACH m of the room is higher than its floor minus ABOVE m
S.UNKNOWN = 260                     -- floor outside the surveyed area
S.TOP = TOP                         -- the highest thing of the whole grid
S.COARSE, S.FAR = 250, 600          -- beyond these radii: whole tiles only, then simply S.TOP

local byte, floor, ceil, max, min, abs = string.byte, math.floor, math.ceil, math.max, math.min, math.abs

-- Two characters -> a whole number.
local function number2(s, at)
    local a, b = byte(s, at, at + 1)
    a = a > 92 and a - 36 or a - 35
    b = b > 92 and b - 36 or b - 35
    return a * BASE + b
end

-- Tile (i, j) -> highest top or nil, then the DETAIL string and position of its cells when it has some.
local function tile(i, j)
    local n = number2(ROWS[j + 1], 2 * i + 1)
    if n == 0 then return nil end
    if n < 1000 then return n - 1 end
    n = n - 1000
    local s, at = DETAIL[floor(n / BLOCK) + 1], (n % BLOCK) * STRIDE + 1
    return number2(s, at), s, at
end

local function finite(v) return type(v) == "number" and v == v and abs(v) < 1e7 end

-- Is the point in a tile where the survey found something (ground, building or object)?
function S.surveyed(x, y)
    if not finite(x) or not finite(y) then return false end
    local i, j = floor((x - X0) / TILE), floor((y - Y0) / TILE)
    return i >= 0 and j >= 0 and i < NX and j < NY and tile(i, j) ~= nil
end

-- Highest top within reach metres of a rectangle: centre (cx, cy), axes (c, s) and (-s, c), half sizes hw and hd.
-- A square of half side q is replaced by its bounding box along these axes: never farther than the square itself,
-- and exactly the square when the rectangle is not turned.
local function scan(cx, cy, c, s, hw, hd, reach)
    local round = math.sqrt(hw * hw + hd * hd) + reach
    if round > S.FAR then return S.TOP end
    local coarse, turn, reach2 = round > S.COARSE, abs(c) + abs(s), reach * reach
    local i0, i1 = max(0, floor((cx - round - X0) / TILE)), min(NX - 1, floor((cx + round - X0) / TILE))
    local j0, j1 = max(0, floor((cy - round - Y0) / TILE)), min(NY - 1, floor((cy + round - Y0) / TILE))
    local best, parts, first = 0, {}, nil
    local q = turn * TILE / 2
    for j = j0, j1 do
        local dy = Y0 + (j + 0.5) * TILE - cy
        for i = i0, i1 do
            local dx = X0 + (i + 0.5) * TILE - cx
            local a, b = abs(dx * c + dy * s), abs(dy * c - dx * s)
            local ga, gb = max(0, a - hw - q), max(0, b - hd - q)
            if ga * ga + gb * gb <= reach2 then
                local top, text, at = tile(i, j)
                if top and top > best then
                    ga, gb = max(0, a - hw + q), max(0, b - hd + q)
                    if not text or coarse or ga * ga + gb * gb <= reach2 then
                        best = top
                    else
                        local part = { top = top, text = text, at = at, dx = dx, dy = dy }
                        parts[#parts + 1] = part
                        if not first or top > first.top then first = part end
                    end
                end
            end
        end
    end
    -- Tiles across the edge, cell by cell; the highest one first, so that most of the others need no look.
    q = turn * CELL / 2
    local function look(part)
        local top, step = part.top, byte(part.text, part.at + 2)
        step = step > 92 and step - 36 or step - 35
        for row = 0, SIDE - 1 do
            local from = part.at + 3 + row * SIDE
            local dy = part.dy + (row + 0.5) * CELL - TILE / 2
            for col = 0, SIDE - 1 do
                local dx = part.dx + (col + 0.5) * CELL - TILE / 2
                local ga = max(0, abs(dx * c + dy * s) - hw - q)
                local gb = max(0, abs(dy * c - dx * s) - hd - q)
                if ga * ga + gb * gb <= reach2 then
                    local v = byte(part.text, from + col)
                    v = top - step * (v > 92 and v - 36 or v - 35)
                    if v > best then best = v end
                end
            end
        end
    end
    if first then look(first) end
    for k = 1, #parts do
        if parts[k].top > best then look(parts[k]) end
    end
    return best
end

-- Highest known top (metres) within r metres of the point, or nil outside the surveyed area.
function S.top(x, y, r)
    if not S.surveyed(x, y) then return nil end
    r = (type(r) == "number" and r > 0) and r or 0
    return scan(x, y, 1, 0, 0, 0, r)
end

-- Floor height for a room whose front wall's middle is (x, y), w wide and d deep towards heading
-- (radians, 0 = north, turning left).
function S.floor(x, y, heading, w, d)
    if not S.surveyed(x, y) then return S.UNKNOWN end
    heading = finite(heading) and heading or 0
    local hw, hd = finite(w) and abs(w) / 2 or 0, finite(d) and abs(d) / 2 or 0
    local c, s = math.cos(heading), math.sin(heading)
    local top = scan(x - s * hd, y + c * hd, c, s, hw, hd, S.REACH)
    return min(S.HIGHEST, max(S.LOWEST, ceil(top + S.ABOVE)))
end

return require("vcl_memory").page("vcl_skyline", S)
'''


def module(rows, detail):
    head = """-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL skyline: how high things stand around a point of the map (written by tools/build_skyline.py; do not edit).
-- Source: offline survey of the game's map files: occlusion volumes, placed objects, boxes around map files.
-- Conservative: a cell keeps the highest top of whatever touches it, rounded up. Metres; the sea is at 0.
-- Tiles of %d m; those above %d m that are not flat are cut in cells of %d m. Area: x %d to %d, y %d to %d.
-- Checked against three heights measured in the game (see vcl_skyline.test.luau); the rest was NOT seen in the game.
-- Nothing is decoded when the module loads: each query reads the few characters it needs.
--   S.top(x, y, r)                 highest known top within r metres, or nil outside the surveyed area
--   S.floor(x, y, heading, w, d)   floor for a room in the open air, clear of everything around
""" % (TILE, FINE, CELL, X0, X1, Y0, Y1)
    out = [head, "local X0, Y0, NX, NY = %d, %d, %d, %d      -- south-west corner, tiles east, tiles north\n"
           % (X0, Y0, NX // SIDE, NY // SIDE)]
    out.append("-- One string per row of tiles, south to north; two characters per tile (0 nothing there, 1 + height, or\n"
               "-- 1000 + number of its cells in DETAIL).\nlocal ROWS = {\n")
    out += ['"%s",\n' % r for r in rows]
    out.append("}\n-- %d tiles per string: highest top (two characters), step, then %d x %d cells as steps below that top.\n"
               "local DETAIL = {\n" % (BLOCK, SIDE, SIDE))
    out += ['"%s",\n' % "".join(detail[k:k + BLOCK]) for k in range(0, len(detail), BLOCK)]
    out.append("}\n")
    code = CODE
    for name, value in (("STRIDE", 3 + SIDE * SIDE), ("BLOCK", BLOCK), ("BASE", BASE), ("SIDE", SIDE)):
        code = re.sub(r"\b%s\b" % name, str(value), code)
    code = code.replace("S.CELL, S.TILE = CELL, TILE", "S.CELL, S.TILE = %d, %d" % (CELL, TILE))
    code = re.sub(r"(?<![.\w])CELL\b", str(CELL), code)
    code = re.sub(r"(?<![.\w])TILE\b", str(TILE), code)
    code = re.sub(r"(?<![.\w])TOP\b", str(math.ceil(max(GRID))), code)
    return "".join(out) + code


def main():
    args, opts, k = [], {}, 1
    while k < len(sys.argv):
        a = sys.argv[k]
        if a in ("--out", "--catalogue"):
            opts[a], k = sys.argv[k + 1], k + 1
        elif a == "--dry":
            opts[a] = True
        else:
            args.append(a)
        k += 1
    if not args or "--catalogue" not in opts:
        sys.exit(__doc__)
    folder = args[0]
    out = opts.get("--out", os.path.join(HERE, "core", "vcl_skyline.luau"))
    start = time.time()
    count = dict.fromkeys(("occlusion boxes", "occlusion meshes", "unreadable meshes", "occlusion triangles",
                           "sheet triangles left out", "placed objects", "placed objects of unknown size",
                           "objects in the sky left out", "map boxes in the sky left out", "map boxes raised"), 0)
    extents = volumes(folder, count)
    objects(folder, opts["--catalogue"], count)
    gaps(extents, count)
    rows, detail = encode()
    text = module(rows, detail)
    for name, n in count.items():
        print("%10d %s" % (n, name))
    print("%d tiles cut in cells | highest top %.1f | %d bytes | %.0f s" % (len(detail), max(GRID), len(text), time.time() - start))
    sites = open(os.path.join(HERE, "core", "vcl_sites_data.luau"), encoding="utf-8").read()
    digit = {c: k for k, c in enumerate(chr(c) for c in range(35, 127) if chr(c) not in "\\]|")}
    number = lambda text: (sum(digit[c] * 89 ** (3 - k) for k, c in enumerate(text)) - 31000000) / 1000    # as tools/build_sites.py writes them
    lines = [line.split("|") for line in sites.split("\n") if line.count("|") == 8 and line[0] != "-"]
    points = [(f[6] if len(f[6]) == 12 else f[7]) for f in lines]         # the gps of a site, of an address
    points = [(number(p[:4]), number(p[4:8])) for p in points if len(p) == 12]
    assert len(points) > 200, "the gps of the sites are not read any more: see tools/build_sites.py"
    for x, y in points:
        if not (X0 + 300 <= float(x) <= X1 - 300 and Y0 + 300 <= float(y) <= Y1 - 300):
            print("WARNING: a site at %s, %s is not well inside the area" % (x, y))
    if len(text) > 250000:
        sys.exit("too big: nothing written")
    if "--dry" not in opts:
        with open(out, "w", encoding="ascii", newline="\n") as f:
            f.write(text)
        print("written: " + out)


if __name__ == "__main__":
    main()
