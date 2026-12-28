# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Builds studio/js/finishes-data.js, the finishes VCL Studio offers, from core/vcl_finishes.luau: names, colours and
letters are the game's own, so the two cannot diverge.

What the game's file does not say is here: SEEN, the finishes that were looked at in the running game. Anything else is
written with the level "offline", and the Studio says "not seen in the game yet" next to it. Add an id to SEEN only
once it was really seen.

Usage:  python tools/build_finishes_data.py        (needs the "lupa" package; no game, no network)
"""
import os

from build_studio_data import OUT, runtime, to_py, write

SEEN = {
    "walls": ("white", "sage", "blue", "terracotta", "sand", "white_stone", "white_granite", "white_oak"),
    "floors": ("oak", "travertine", "marble", "granite", "concrete"),
    "ceilings": ("white", "dark"),
    "lights": ("warm", "neutral", "modern", "evening", "luxury", "miami", "cozy", "minimal", "off"),
    "trims": ("wood", "wood_cornice"),
    "partitions": ("h", "i", "j", "k", "l", "m"),
}

READ = """function()
    local F = require('vcl_finishes')
    return { walls = F.WALLS, floors = F.FLOORS, ceilings = F.CEILINGS, lights = F.LIGHTS, trims = F.TRIMS, partitions = F.PARTITIONS, lamps = F.LAMPS }
end"""


def level(kind, key):
    return "game" if key in SEEN[kind] else "offline"


def styles(wall, partitions):
    """The partitions that match a wall finish: the same paint first, then the slab of its feature wall."""
    out = [p["letter"] for p in partitions if wall.get("paint") and p.get("paint") == wall["paint"]]
    slab = wall.get("slab") or wall.get("back")
    out += [p["letter"] for p in partitions if slab and any(l["slab"] == slab for l in p.get("leaves", ()))]
    return "".join(out)


def build():
    src = to_py(runtime().eval(READ)())
    out = {}
    for kind in ("walls", "floors", "ceilings", "lights", "trims"):
        out[kind] = [{"id": r["id"], "name": r["name"], "color": r["color"], "level": level(kind, r["id"])} for r in src[kind] if r["id"] != "none"]
    # what each light is made of, for js/lighting.js: { part: [lamp, intensity] } and its tint
    for row, light in zip(out["lights"], src["lights"]):
        row.update({part: light[part] for part in ("main", "room", "spot", "small") if light.get(part)}, rgb=light["rgb"])
    for row, wall in zip(out["walls"], src["walls"]):
        match = styles(wall, src["partitions"])
        if match:
            row["styles"] = match
    out["partitions"] = [{"letter": p["letter"], "name": p["name"], "color": p["color"], "level": level("partitions", p["letter"])} for p in src["partitions"]]
    out["lamps"] = {name: {k: lamp[k] for k in ("model", "drop", "lift", "space")} for name, lamp in src["lamps"].items()}
    for kind, seen in SEEN.items():
        known = [r.get("id") or r.get("letter") for r in out[kind]]
        assert all(k in known for k in seen), "%s: SEEN names a finish the game does not have" % kind
    return out


def main():
    data = build()
    size = write("finishes-data.js", "VCL_FINISHES", data, os.path.basename(__file__))
    print("finishes-data.js: %s, %d bytes" % (", ".join("%d %s" % (len(v), k) for k, v in data.items()), size))
    print("written in " + os.path.abspath(OUT))


if __name__ == "__main__":
    main()
