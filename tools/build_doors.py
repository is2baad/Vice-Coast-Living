# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Writes core/vcl_doors_data.luau: where the door leaves of the game's own interiors stand, from the offline survey.

    python tools/build_doors.py <entities.jsonl> <objects.json>

The leaves of the corridors are part of the scenery: the game does not list them to a script, so the gesture at the
door (vcl_entry) could not know where the hinge is. The survey of the map files does: for every interior, its entities
and where it is placed. Only positions, headings and names of models are written: nothing of the game's content.

Entities: ["model64", "name32", x, y, z, qx, qy, qz, qw]. The quaternions of the entities of an interior are inverted,
the one of the interior itself is not (checked against the leaves of The Borough and of the lobby of Peacock Bay).
"""

import collections
import json
import math
import os
import re
import sys

CELL = 64
LOW = 100000         # centimetres added to a height, for it to be positive
DIGITS = "".join(chr(c) for c in range(35, 127) if chr(c) not in "\\]|")          # as in build_furniture_catalog.py
READER = r"""
local find, byte = string.find, string.byte
local V = {}                -- [character code] = digit
for c = 35, 126 do
    if c ~= 92 and c ~= 93 and c ~= 124 then V[c] = c - (c > 124 and 38 or c > 93 and 37 or 35) end
end

local function cell(_, key)
    local _, at = find(LEAVES, "\n" .. key .. "=", 1, true)
    if not at then return nil end
    local out = {}
    for n = 1, (find(LEAVES, "\n", at, true) - at - 1) / 11 do
        local a, b, c, d, e, f, g, h, i, j, k = byte(LEAVES, at + n * 11 - 10, at + n * 11)
        out[n] = string.format("%%d %%d %%d %%d %%d", V[a] * 89 + V[b], V[c] * 89 + V[d], (V[e] * 89 + V[f]) * 89 + V[g] - %(low)d, V[h] * 89 + V[i], V[j] * 89 + V[k])
    end
    return table.concat(out, ";")
end

-- models[n]: the name of a model, without mint_door_. spans[n]: from the hinge to the free edge, in centimetres.
return require("vcl_memory").page("vcl_doors_data", {
    cell = %(cell)d,
    cells = setmetatable({}, { __index = cell }),
    models = setmetatable({}, { __index = function(_, n) return string.split(MODELS, " ")[n] end }),
    spans = SPANS,
})
""".lstrip("\n")
LEAF = re.compile(r"^mint_door_\d+[a-z]_\d?m\d*_\w+_\w+$")


def joaat(text):
    h = 0
    for c in text.lower().encode("ascii"):
        h = (h + c) & 0xFFFFFFFF
        h = (h + (h << 10)) & 0xFFFFFFFF
        h ^= h >> 6
    h = (h + (h << 3)) & 0xFFFFFFFF
    h ^= h >> 11
    return (h + (h << 15)) & 0xFFFFFFFF


def digits(value, count):
    assert 0 <= value < 89 ** count, value
    return "".join(DIGITS[value // 89 ** k % 89] for k in range(count - 1, -1, -1))


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        return 2
    objects = json.load(open(sys.argv[2], encoding="utf-8"))["objects"]
    names, spans = {}, {}       # spans: from the hinge to the free edge, along the leaf (negative: the other way)
    for o in objects:
        if LEAF.match(o["name"]):
            names[joaat(o["name"])] = o["name"]
            box = o.get("archetype") or {}
            if box.get("bb_min"):
                lo, hi = box["bb_min"][0], box["bb_max"][0]
                spans[o["name"]] = lo if -lo > hi else hi
    kinds, placed = {}, []
    for line in open(sys.argv[1], encoding="utf-8"):
        if line.startswith('{"t":"mlo"'):
            m = json.loads(line)
            ents = m.get("ents") or m.get("entities") or m.get("e") or []
            leaves = []
            for e in ents:
                name = names.get(int(e[1], 16))
                if name and abs(e[5]) < 1e-3 and abs(e[6]) < 1e-3:
                    leaves.append((e[2], e[3], e[4], -2 * math.atan2(e[7], e[8]), name))
            if leaves and len(leaves) >= len(kinds.get(m["name_word"], ())):
                kinds[m["name_word"]] = leaves
        elif line.startswith('{"t":"instance"'):
            placed.append(json.loads(line))
    cells, used, seen = collections.defaultdict(list), collections.Counter(), set()
    for i in placed:
        q, p = i["rotation"], i["position"]
        if abs(q[0]) > 1e-3 or abs(q[1]) > 1e-3 or abs(i["scale_xy"] - 1) > 1e-3:
            continue
        yaw = 2 * math.atan2(q[2], q[3])
        c, s = math.cos(yaw), math.sin(yaw)
        for x, y, z, h, name in kinds.get(i["archetype_word"], ()):
            wx, wy, wz = p[0] + c * x - s * y, p[1] + s * x + c * y, p[2] + z
            head = (yaw + h) % (2 * math.pi)
            key = (round(wx, 1), round(wy, 1), round(wz, 1), round(head, 1))
            if key in seen:
                continue
            seen.add(key)
            used[name] += 1
            cells[(math.floor(wx / CELL), math.floor(wy / CELL))].append((wx, wy, wz, head, name))
    models = [n for n, _ in used.most_common()]
    at = {n: k + 1 for k, n in enumerate(models)}
    out = ["-- SPDX-FileCopyrightText: 2026 is2baad",
           "-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception",
           "-- Additional permission for the game: see LICENSE-EXCEPTION.txt",
           "-- VCL doors: the door leaves of the game's interiors (written by tools/build_doors.py; do not edit).",
           "-- %d leaves, %d models. cells[\"31:29\"], a cell of %d m, is \"x y z heading model;\" with x, y from its corner, in" % (sum(used.values()), len(models), CELL),
           "-- centimetres, z in centimetres, heading in thousandths of a radian. Origin of a leaf: the foot of its hinge edge.",
           "-- It is kept as one text, a line per cell, and a cell is written out when it is asked (nothing of it is kept): a leaf is",
           "-- 11 digits of base 89, x 2, y 2, z 3 (%d added), heading 2, model 2 (see tools/build_doors.py)." % LOW,
           "local LEAVES = [[", ""]
    for (a, b), rows in sorted(cells.items()):
        out.append("%d:%d=" % (a, b) + "".join(
            digits(round((x - a * CELL) * 100), 2) + digits(round((y - b * CELL) * 100), 2) + digits(round(z * 100) + LOW, 3)
            + digits(round(h * 1000), 2) + digits(at[n], 2) for x, y, z, h, n in sorted(rows)))
    out += ["]]", 'local MODELS = "' + " ".join(n[len("mint_door_"):] for n in models) + '"',
            "local SPANS = { " + ", ".join("%d" % round(spans.get(n, 0) * 100) for n in models) + " }",
            READER % {"cell": CELL, "low": LOW}]
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "core", "vcl_doors_data.luau")
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(out))
    print("leaves %d, models %d, cells %d, largest cell %d, %d bytes" % (sum(used.values()), len(models), len(cells), max(map(len, cells.values())), os.path.getsize(path)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
