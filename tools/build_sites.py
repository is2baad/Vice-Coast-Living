# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Turns the offline survey of the map into core/vcl_sites.luau and core/vcl_sites_data.luau (the buildings VCL can plan apartments in).

    python tools/build_sites.py <survey.json> [--places places.json] [--max N] [--dry]

The survey is a list of corridor walls with a door and an empty volume behind, measured in the game's map
files only. NOTHING in it has been seen in the game: every site is written with `verified = false`, and the
game gives it no apartment until the player sends a layout from VCL Studio.

A site is kept when: its confidence is "A" or "B"; it is not marked unusable; it is not a building VCL already
measured in game; every kept door has free wall on both sides and at least MIN_WIDTH m in all; the volume is at
least MIN_DEPTH m deep and MIN_HEIGHT m high. Everything left out is counted by reason in the summary.

--places adds the addresses: one entry per building with a true entrance (a door of its lobby, or its front door on
the street), where a home behind a door can be made. They come from the same map files: { places = [ { id, name, area,
street, confidence, kind, road, gps, doors = [ { x, y, z, ux, uy, model } ] } ], of = { site id: place id },
names = { site id: [ name, district ] }, roofs = [ [ x, y, z ] ] }. The sites above keep their ids: a save may name one.
"""

import json
import math
import os
import re
import sys
import textwrap

MIN_WIDTH = 5.3      # the smallest ready-made room (5 m) plus its margins
MIN_DEPTH = 3.55     # the shallowest ready-made room
MIN_HEIGHT = 2.6
MAX_HEIGHT = 3.15    # the bare room's ceiling
DOOR = 1.22          # width of a corridor door when the survey does not give it
HALL = 0.2           # wall between the corridor door and the volume when the survey does not give it
MAX_DOORS = 12
EDGE = 0.68          # free wall needed on each side of a door centre (half a door, plus the room's side wall)
KNOWN = [(-862.258, -1558.220, 116.50)]   # doors of buildings already measured in game (The Borough)


def num(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v)


def lua(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return ("%.4f" % v).rstrip("0").rstrip(".") if isinstance(v, float) else str(v)
    return '"' + str(v).replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ") + '"'


def plain(text, limit):
    """Game fonts draw few accents: names go to plain ASCII."""
    out = "".join(c if 32 <= ord(c) < 127 else " " for c in str(text))
    out = re.sub(r"\s+", " ", out).strip()
    if len(out) > limit:                # cut between two words when there is one to cut at
        cut = out[:limit + 1]
        out = (cut[:cut.rindex(" ")] if " " in cut[limit // 2:] else out[:limit]).rstrip(" ,&-")
    return out


def convert(site, used, names):
    """Returns (row, None) or (None, reason)."""
    if site.get("confidence") not in ("A", "B"):
        return None, "confidence"
    if site.get("unusable") or site.get("fits_min_room") is False or "UNUSABLE" in str(site.get("status") or ""):
        return None, "marked unusable"
    if str(site.get("status") or "").startswith("SEEN IN GAME"):
        return None, "already measured in game"
    axis = site.get("axis") or {}
    if not (num(axis.get("ux")) and num(axis.get("uy"))):
        return None, "no axis"
    n = math.hypot(axis["ux"], axis["uy"])
    if abs(n - 1) > 0.01:
        return None, "axis is not a unit vector"
    if not (num(site.get("floor")) and num(site.get("depth")) and num(site.get("height"))):
        return None, "missing floor, depth or height"
    if site["depth"] < MIN_DEPTH:
        return None, "too shallow"
    if site["height"] < MIN_HEIGHT:
        return None, "too low"
    doors = []
    for d in site.get("doors") or []:
        # The survey gives the door itself (x, y) and its point on the face of the volume (vx, vy): the room
        # builder works from the second one, as at The Borough.
        x, y = d.get("vx", d.get("x")), d.get("vy", d.get("y"))
        if not (num(x) and num(y) and num(d.get("lo")) and num(d.get("hi"))):
            continue
        if d.get("fits_min_room") is False:
            continue
        if d["lo"] > -EDGE or d["hi"] < EDGE or d["hi"] - d["lo"] < MIN_WIDTH:
            continue
        doors.append({"x": round(x, 3), "y": round(y, 3), "lo": round(d["lo"], 2), "hi": round(d["hi"], 2),
                      "model": d.get("model")})
    if not doors:
        return None, "no usable door"
    # Two leaves a metre apart are one double door: one of them is kept.
    rx, ry = axis["uy"] / n, -axis["ux"] / n
    ox, oy = doors[0]["x"], doors[0]["y"]
    doors.sort(key=lambda d: (d["x"] - ox) * rx + (d["y"] - oy) * ry)
    kept = []
    for d in doors:
        if kept and math.hypot(d["x"] - kept[-1]["x"], d["y"] - kept[-1]["y"]) < 1.6:
            continue
        kept.append(d)
    doors = kept
    # Each door says how far the wall runs on its two sides. Doors of one floor must tell the same wall: when
    # they do not (two volumes read as one), the largest group that agrees is kept and the others are left out.
    def wall(d):
        at = (d["x"] - ox) * rx + (d["y"] - oy) * ry
        return at + d["lo"], at + d["hi"]
    groups = []
    for d in doors:
        lo, hi = wall(d)
        for g in groups:
            if abs(g["lo"] - lo) <= 0.3 and abs(g["hi"] - hi) <= 0.3:
                g["doors"].append(d)
                break
        else:
            groups.append({"lo": lo, "hi": hi, "doors": [d]})
    best = max(groups, key=lambda g: len(g["doors"]))
    split = len(doors) - len(best["doors"])
    doors = best["doors"]
    for kx, ky, kz in KNOWN:
        if any(math.hypot(d["x"] - kx, d["y"] - ky) < 40 for d in doors) and abs(site["floor"] - kz) < 3:
            return None, "already measured in game"
    doors = doors[:MAX_DOORS]
    sid = re.sub(r"[^a-z0-9_]", "_", str(site.get("id") or "").lower()).strip("_")[:24]
    if not sid:
        return None, "no id"
    base, k = sid, 2
    while sid in used:
        sid = (base[:21] + "_" + str(k))[:24]
        k += 1
    used.add(sid)
    checks = [plain(c, 160) for c in (site.get("checks") or []) if str(c).strip()][:8]
    hall = site.get("hall")
    if not num(hall) or hall < 0 or hall > 3:
        hall = HALL
        checks.insert(0, "Wall thickness behind the door was not measured (0.2 m assumed).")
    if split:
        checks.insert(0, "%d other door(s) of this floor told a different wall and were left out." % split)
    gps = site.get("gps") or {}
    name = plain(site.get("name") or sid, 34) or sid
    note = re.match(r"nearest named place: (.+?) at \d+ m", str(site.get("name_note") or ""))
    if site.get("name_source") == "none" and note:
        name = plain("Near " + note.group(1), 34)
    # Two sites of one building on one floor: the second is "Heath Tower B (z 3)".
    stem, k = name, 0
    while "%s (z %d)" % (name, round(site["floor"])) in names:
        k += 1
        name = "%s %s" % (stem, "BCDEFGHJKLMNPQRSTUVWXYZ"[min(k, 23) - 1] if k <= 23 else "%s %d" % ("Z", k))
    name = "%s (z %d)" % (name, round(site["floor"]))
    names.add(name)
    row = {
        "id": sid, "name": name, "district": plain(site.get("district") or "", 44) or None,
        "kind": "apartment", "confidence": site["confidence"], "access": plain(site.get("access") or "unknown", 30),
        "ux": axis["ux"] / n, "uy": axis["uy"] / n, "floor": round(site["floor"], 2), "depth": round(site["depth"], 2),
        "hall": round(hall, 2), "door": DOOR, "height": round(min(site["height"] - 0.1, MAX_HEIGHT), 2),
        "gps": {"x": round(gps.get("x", doors[0]["x"]), 2), "y": round(gps.get("y", doors[0]["y"]), 2),
                "z": round(gps.get("z", site["floor"] + 1), 2)} if all(num(gps.get(a, 0)) for a in "xyz") else None,
        "checks": checks, "doors": doors,
    }
    return row, None


CELL = 64            # metres: the doors of roofs are kept by cell

# How the file is written. 400 buildings as tables of tables took 0.7 MiB of the 16 the whole mod shares. They are three
# texts now, a line per building or per cell; a building is read when somebody asks for one of its fields, and what
# was read goes at the next collection of the heap. The texts are a module of their own (vcl_sites_data), let go when nothing
# reads them; the ids stay (vcl_sites). DATA_READER is the end of the first, READER the end of the second.
DATA_READER = r"""
local find, cut, byte = string.find, string.sub, string.byte
-- (string.split tries no pattern: VISE counts every try. The other Luas the tools run have none.)
local split = string.split or function(text, sep)
    local out = {}
    for part in string.gmatch(text .. sep, "(.-)" .. sep) do out[#out + 1] = part end
    return out
end
local V = {}                -- [character code] = digit
for c = 35, 126 do
    if c ~= 92 and c ~= 93 and c ~= 124 then V[c] = c - (c > 124 and 38 or c > 93 and 37 or 35) end
end
-- Four digits of base 89 are a whole number, HALF added; the caller divides it (by 1000, or 10000 for an axis and a size).
-- VISE counts the calls: one byte() for a door, and the sums written out.
local HALF = 31000000
local function point(text)
    if text == "" then return nil end
    local a, b, c, d, e, f, g, h, i, j, k, l = byte(text, 1, 12)
    return { x = (((V[a] * 89 + V[b]) * 89 + V[c]) * 89 + V[d] - HALF) / 1000, y = (((V[e] * 89 + V[f]) * 89 + V[g]) * 89 + V[h] - HALF) / 1000,
        z = (((V[i] * 89 + V[j]) * 89 + V[k]) * 89 + V[l] - HALF) / 1000 }
end

local function line_of(text, id)
    local at = find(text, "\n" .. id .. "|", 1, true)
    return split(cut(text, at + 1, find(text, "\n", at + 1, true) - 1), "|")
end

local function site(id)
    local s = line_of(SITES, id)
    local size, doors, text = {}, {}, s[9]
    for k = 1, 7 do
        local a, b, c, d = byte(s[6], k * 4 - 3, k * 4)
        size[k] = (((V[a] * 89 + V[b]) * 89 + V[c]) * 89 + V[d] - HALF) / 10000
    end
    for n = 1, #text / 16 do
        local a, b, c, d, e, f, g, h, i, j, k, l, m, o, p, q = byte(text, n * 16 - 15, n * 16)
        doors[n] = { x = (((V[a] * 89 + V[b]) * 89 + V[c]) * 89 + V[d] - HALF) / 1000, y = (((V[e] * 89 + V[f]) * 89 + V[g]) * 89 + V[h] - HALF) / 1000,
            lo = (((V[i] * 89 + V[j]) * 89 + V[k]) * 89 + V[l] - HALF) / 1000, hi = (((V[m] * 89 + V[o]) * 89 + V[p]) * 89 + V[q] - HALF) / 1000,
            unit = id .. ".apt" .. n }
    end
    return { name = s[2], district = s[3] ~= "" and s[3] or nil, kind = "apartment", access = s[4], confidence = s[5],
        axis = { ux = size[1], uy = size[2] }, floor = size[3], depth = size[4], hall = size[5], door = size[6], height = size[7],
        gps = point(s[7]), checks = s[8] ~= "" and split(s[8], "^") or nil, doors = doors }
end

local function place(id)
    local s = line_of(PLACES, id)
    local doors, text = {}, s[9]
    for n = 1, #text / 21 do
        local a, b, c, d, e, f, g, h, i, j, k, l, m, o, p, q, r, t, u, v, w = byte(text, n * 21 - 20, n * 21)
        doors[n] = { x = (((V[a] * 89 + V[b]) * 89 + V[c]) * 89 + V[d] - HALF) / 1000, y = (((V[e] * 89 + V[f]) * 89 + V[g]) * 89 + V[h] - HALF) / 1000,
            z = (((V[i] * 89 + V[j]) * 89 + V[k]) * 89 + V[l] - HALF) / 1000, ux = (((V[m] * 89 + V[o]) * 89 + V[p]) * 89 + V[q] - HALF) / 10000,
            uy = (((V[r] * 89 + V[t]) * 89 + V[u]) * 89 + V[v] - HALF) / 10000, model = MODELS[V[w] + 1] }
    end
    return { name = s[2], area = s[3], street = s[4] ~= "" and s[4] or nil, kind = s[5], confidence = s[6], road = tonumber(s[7]), gps = point(s[8]),
        doors = doors }
end

-- roof("31:29") -> "68 237 461;78 237 461", or nil
local function roof(key)
    local _, from = find(ROOFS, "\n" .. key .. "=", 1, true)
    if not from then return nil end
    return cut(ROOFS, from + 1, find(ROOFS, "\n", from, true) - 1)
end
return require("vcl_memory").page("vcl_sites_data", { site = site, place = place, roof = roof })
""".lstrip("\n")

READER = r"""
-- What a building is, read from its line. The lines are only in memory while something is read in them, and a minute after (vcl_memory).
local Data = require("vcl_memory").spare("vcl_sites_data")

-- A building: a table with its id, that reads the rest when a field is asked. What is written in it stays in it.
-- (weak: what was read serves until the next collection, so that a loop over all of them reads each once.)
local kept = setmetatable({}, { __mode = "v" })
local function list(ids, read, fixed)
    local out = {}
    local mt = { __index = function(b, key)
        local v = fixed[key]
        if v ~= nil then return v end
        local id = b.id
        local all = kept[id]
        if not all then
            all = Data[read](id)
            kept[id] = all
        end
        return all[key]
    end }
    for id in string.gmatch(ids, "%S+") do out[#out + 1] = setmetatable({ id = id }, mt) end
    return out
end

-- (verified: nobody has stood there; place: an address, see above. Both are answered without reading the building.)
local sites = list(SITES, "site", { verified = false })
sites.places = list(PLACES, "place", { verified = false, place = true })
sites.of = {}
for id, main in string.gmatch(OF, "(%S+)=(%S+)") do sites.of[id] = main end
-- roofs.cells["31:29"] -> "68 237 461;78 237 461", or nil
sites.roofs = { cell = CELL, cells = setmetatable({}, { __index = function(_, key) return Data.roof(key) end }) }
return sites
""".lstrip("\n")


DIGITS = "".join(chr(c) for c in range(35, 127) if chr(c) not in "\\]|")          # as in build_furniture_catalog.py
HALF = 31000000


def digits(values, scale=1000):
    """Each number as four digits of base 89, in thousandths (or in ten thousandths)."""
    out = ""
    for v in values:
        n = round(float(lua(float(v))) * scale)
        assert abs(n / scale - float(lua(float(v)))) < 1e-9 and 0 <= n + HALF < 89 ** 4, v
        n += HALF
        out += "".join(DIGITS[n // 89 ** k % 89] for k in (3, 2, 1, 0))
    return out


def fields(*values):
    """One line: its fields, none of which may hold a separator."""
    assert not any("|" in v or "\n" in v or "]]" in v for v in values), values
    return "|".join(values)


def rows_text(name, lines):
    # (Luau drops the first line of a long text when it is empty: hence two of them)
    return ["local %s = [[" % name, "", *lines, "]]"]


def write_places(more, out, ids):
    """The addresses, which building each surveyed site is in, and the doors of roofs and high decks."""
    models, lines = {}, []
    for p in more["places"]:
        for d in p["doors"]:
            models.setdefault(d["model"], len(models) + 1)
        lines.append(fields(p["id"], plain(p["name"], 48), plain(p["area"], 44), plain(p["street"], 40) if p.get("street") else "",
                            p["kind"], p["confidence"], lua(float(p["road"])), digits(p.get("gps") or []),
                            "".join(digits([d["x"], d["y"], d["z"]]) + digits([d["ux"], d["uy"]], 10000) + DIGITS[models[d["model"]] - 1] for d in p["doors"])))
    assert len(models) <= len(DIGITS)
    out += ["-- id|name|area|street|kind|confidence|road|gps x y z|doors x y z ux uy model"] + rows_text("PLACES", lines)
    out.append("local MODELS = {")
    names = list(models)
    for k in range(0, len(names), 4):
        out.append("    " + " ".join(lua(n) + "," for n in names[k:k + 4]))
    out.append("}")
    ids.append(("PLACES", [p["id"] for p in more["places"]]))
    # (of and names speak of every site of the survey: those that were left out are not in the list, and stay out of it here too)
    ids.append(("OF", ["%s=%s" % pair for pair in sorted(more["of"].items())]))
    cells = {}
    for x, y, z in more["roofs"]:
        a, b = math.floor(x / CELL), math.floor(y / CELL)
        cells.setdefault((a, b), set()).add((round((x - a * CELL) * 10), round((y - b * CELL) * 10), round(z * 10)))
    out += rows_text("ROOFS", ["%d:%d=%s" % (a, b, ";".join("%d %d %d" % q for q in sorted(points)))
                                 for (a, b), points in sorted(cells.items())])


def write(rows, path, source, more=None):
    more = more or {"places": [], "of": {}, "roofs": []}
    head = [
        "-- SPDX-FileCopyrightText: 2026 is2baad",
        "-- Place names: GTADB (https://gtadb.org), changed; see THIRD-PARTY-NOTICES.md",
        "-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception",
        "-- Additional permission for the game: see LICENSE-EXCEPTION.txt",
        "-- VCL sites: buildings found by the offline survey of the map (written by tools/build_sites.py; do not edit).",
        "-- Source: " + plain(source, 120) + ". Sites: " + str(len(rows)) + ".",
        "-- A site is a corridor wall with at least one door and an empty volume behind it, like The Borough.",
        "-- NONE of them has been seen in the game: each one is `verified = false` and has no",
        "-- apartment until the player chooses a layout for it in VCL Studio.",
        "-- places: %d buildings with a true entrance, one entry each: the doors of its lobby (or its front doors on the" % len(more["places"]),
        "-- street) where a home behind a door can be made. x, y, z: middle of the leaf, on the floor; ux, uy: into the building;",
        "-- road: metres to the nearest lamp, hydrant, meter or road sign standing at that height; gps: the way in from the street.",
        "-- NONE was seen in game. of: the building each site above is in. roofs: %d doors that open on a roof or a high deck," % len(more["roofs"]),
        "-- \"x y z;\" from the corner of a cell of 64 m, in tenths of a metre.",
    ]
    out = head + [
        "-- The lists are texts, one line per building: the module gives tables that read their line when they are asked. Numbers",
        "-- are in thousandths (axis and size: ten thousandths), four digits of base 89 each (see tools/build_sites.py).",
        "",
        "-- id|name|district|access|confidence|axis ux uy, floor depth hall door height|gps x y z|checks|doors x y lo hi",
    ]
    for r in rows:
        assert r["kind"] == "apartment"
    out += rows_text("SITES", [fields(
        r["id"], r["name"], r["district"] or "", r["access"], r["confidence"],
        digits([round(r["ux"], 5), round(r["uy"], 5), r["floor"], r["depth"], r["hall"], r["door"], r["height"]], 10000),
        digits([r["gps"][a] for a in "xyz"] if r["gps"] else []), "^".join(r["checks"]),
        digits([d[k] for d in r["doors"] for k in ("x", "y", "lo", "hi")])) for r in rows])
    ids = [("SITES", [r["id"] for r in rows])]
    write_places(more, out, ids)
    out += ["", DATA_READER]
    with open(path[:-len(".luau")] + "_data.luau", "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(out))
    out = head + ["-- This module has the ids; vcl_sites_data has the texts, one line per building, and reads them.", ""]
    for name, names in ids:
        assert not any(re.search(r"\s|=.*=", n) for n in names)
        lines = textwrap.wrap(" ".join(names), 150, break_long_words=False, break_on_hyphens=False)
        out += ["local %s = [[" % name, *lines, "]]"]
    out += ["local CELL = %d" % CELL, "", READER]
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(out))


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if not args:
        print(__doc__)
        return 2
    more = None
    if "--places" in sys.argv:
        at = sys.argv[sys.argv.index("--places") + 1]
        args.remove(at)
        with open(at, encoding="utf-8") as f:
            more = json.load(f)
    limit = int(sys.argv[sys.argv.index("--max") + 1]) if "--max" in sys.argv else 150
    with open(args[0], encoding="utf-8") as f:
        survey = json.load(f)
    sites = survey.get("sites") if isinstance(survey, dict) else survey
    rows, left, used, names = [], {}, {"borough", "capri"}, set()
    # A check written for most sites says nothing about one site: those are the standard checks, kept once in
    # vcl_buildings (B.CHECKS). Only what is particular to a site is written with it.
    seen = {}
    for s in sites or []:
        for c in set(s.get("checks") or []) if isinstance(s, dict) else []:
            seen[c] = seen.get(c, 0) + 1
    common = {c for c, k in seen.items() if k > 0.3 * len(sites)}
    for s in sites or []:
        if isinstance(s, dict) and s.get("checks"):
            s["checks"] = [c for c in s["checks"] if c not in common]
    for s in sites or []:
        row, why = convert(s, used, names) if isinstance(s, dict) else (None, "not a site")
        if row:
            rows.append(row)
        else:
            left[why] = left.get(why, 0) + 1
    rows.sort(key=lambda r: (r["confidence"], -max(d["hi"] - d["lo"] for d in r["doors"])))
    if len(rows) > limit:
        left["over the limit of %d" % limit] = len(rows) - limit
        rows = rows[:limit]
    print("sites read: %d, kept: %d (A: %d, B: %d), doors: %d" % (
        len(sites or []), len(rows), sum(r["confidence"] == "A" for r in rows), sum(r["confidence"] == "B" for r in rows),
        sum(len(r["doors"]) for r in rows)))
    for why, n in sorted(left.items()):
        print("  left out, %s: %d" % (why, n))
    if "--dry" in sys.argv:
        return 0
    target = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "core", "vcl_sites.luau")
    if more:
        for r in rows:
            if r["id"] in more["names"]:
                r["name"], r["district"] = plain(more["names"][r["id"]][0], 60), plain(more["names"][r["id"]][1], 44)
        print("places: %d with %d doors, %d sites belong to one, %d doors of roofs" % (
            len(more["places"]), sum(len(p["doors"]) for p in more["places"]), len(more["of"]), len(more["roofs"])))
    write(rows, target, os.path.basename(args[0]), more)
    print("written: core/vcl_sites.luau (%d bytes)" % os.path.getsize(target))
    return 0


if __name__ == "__main__":
    sys.exit(main())
