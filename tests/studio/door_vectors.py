# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compares js/doors.js with the game's own code (core/vcl_inner_doors: D.place, D.choices, D.ways, D.boxes) on random
homes: where each leaf hangs, which ones fit, how far each turns or slides before furniture or a wall, and the pieces
that close the wall round it (D.trim). Needs "lupa" and node.

  python tests/studio/door_vectors.py 2000          compare 2000 random homes
  python tests/studio/door_vectors.py 0 --write     write tests/studio/door-vectors.json, a few homes the node test reads
"""
import json, math, os, random, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(HERE)), "tools"))
from build_studio_data import runtime, to_py  # noqa: E402

# D.LEAST is put to 0 while the angles are asked, so that the ones the game would refuse are compared too.
LUA = """function()
    local A, D = require('vcl_architect'), require('vcl_inner_doors')
    local LEAST, SLIDES = D.LEAST, D.SLIDE.least
    local function check(w) return (A.check(w)) and true or false end
    local function answer(room, walls, items, defs)
        local world, out = {}, {}
        for i, it in ipairs(items) do world[i] = { model = it.model, x = it.x, y = it.y, z = it.z, h = math.rad(it.angle), ghost = it.ghost } end
        for i, w in ipairs(walls) do
            for k, o in ipairs(w.openings) do
                local row = { wall = i, index = k, fits = {}, ways = {} }
                for n, c in ipairs(D.choices(w, k, room)) do row.fits[n] = c.id end
                local at, why = D.place(w, k, room)
                if at then row.place = { at.x, at.y, at.z, at.h, at.turn } else row.why = why end
                if at then
                    row.leaf, row.wide, row.trim = at.m.model, at.wide, {}
                    for n, t in ipairs(D.trim(w, k, room, at, walls)) do row.trim[n] = { t.model, t.x, t.y, t.z, t.h, math.deg(t.pitch or 0), math.deg(t.roll or 0) } end
                    D.LEAST, D.SLIDE.least = 0, -100
                    -- the furniture the game looks at is what stands around the hinge of the door itself
                    for _, v in ipairs(D.ways(walls, i, k, o.door.model, room, D.boxes(world, function(m) return defs[m] end, at.x, at.y))) do
                        if v.hinge == o.door.hinge then row.ways[v.swing] = v.angle end
                    end
                    D.LEAST, D.SLIDE.least = LEAST, SLIDES
                end
                out[#out + 1] = row
            end
        end
        return out
    end
    return { check = check, answer = answer }
end"""

MODELS = ("oak", "white", "modern", "wide", "wide_panes", "dark", "dark_tall", "glass", "bath", "slim", "dark_narrow", "dark_medium", "slide", "slide")


def home(rnd, lua, check):
    w, d = (rnd.randint(8, 24) / 2 for _ in "wd")
    walls = []
    for _ in range(rnd.choice((1, 2, 3, 5))):
        r = rnd.random()
        x, y, x2, y2 = rnd.uniform(-w / 2, w / 2), rnd.uniform(0, d), rnd.uniform(-w / 2, w / 2), rnd.uniform(0, d)
        if r < 0.45: x, x2, y2 = -w / 2, rnd.choice((w / 2, x2)), y
        elif r < 0.9: y, y2, x2 = d, rnd.choice((0, y2)), x
        if rnd.random() < 0.3: x, y, x2, y2 = x2, y2, x, y
        one = {"x1": round(x, 2), "y1": round(y, 2), "x2": round(x2, 2), "y2": round(y2, 2), "z": 0, "style": rnd.choice("abcghhhijklm"), "openings": []}
        length, at = math.hypot(one["x2"] - one["x1"], one["y2"] - one["y1"]), 0
        for _ in range(rnd.choice((1, 1, 2))):
            o = {"at": round(rnd.choice((0, at + rnd.uniform(1.5, max(1.6, length / 2)))) if at == 0 else at + rnd.uniform(1.5, 3), 2), "width": round(rnd.choice((0.9, 1.1, 1.2, 1.3, 1.34, 1.6, 1.8, rnd.uniform(0.8, 2.2))), 2)}
            o["door"] = {"model": rnd.choice(MODELS), "hinge": rnd.choice(("left", "right")), "swing": rnd.choice(("in", "out", "both")), "open": False}
            one["openings"].append(o)
            at = o["at"] + o["width"]
        if check(lua.table_from(one, recursive=True)):
            walls.append(one)
    items, defs = [], {}
    for i in range(rnd.choice((0, 4, 8, 14))):
        lo, size = [round(rnd.uniform(-1, 0), 3) for _ in range(2)], [round(rnd.uniform(0.2, 2), 3) for _ in range(2)]
        low = rnd.choice((0, 0, 0, 0.5, 2))
        defs["m%d" % i] = {"min": lo + [low], "max": [round(a + b, 3) for a, b in zip(lo, size)] + [round(low + rnd.choice((0.02, 0.4, 0.8, 2)), 3)]}
        x, y = rnd.uniform(-w / 2, w / 2), rnd.uniform(0, d)
        if walls and rnd.random() < 0.7:                                    # near an opening, where it matters
            q = rnd.choice(walls)
            o, length = rnd.choice(q["openings"]), math.hypot(q["x2"] - q["x1"], q["y2"] - q["y1"])
            k = (o["at"] + o["width"] / 2) / length
            x, y = q["x1"] + (q["x2"] - q["x1"]) * k + rnd.uniform(-2, 2), q["y1"] + (q["y2"] - q["y1"]) * k + rnd.uniform(-2, 2)
        items.append({"model": "m%d" % i, "x": round(x, 2), "y": round(y, 2), "z": 0, "angle": rnd.choice((0, 90, 180, 270, round(rnd.uniform(0, 360), 1))), "ghost": rnd.random() < 0.1})
    return {"w": w, "d": d, "walls": walls, "items": items, "defs": defs}


def main():
    count, write = int(sys.argv[1]) if len(sys.argv) > 1 else 500, "--write" in sys.argv
    lua, rnd = runtime(), random.Random(20261227)
    game = lua.eval(LUA)()
    cases = []
    while len(cases) < (count or 60):
        c = home(rnd, lua, game["check"])
        if c["walls"]:
            cases.append(c)
    for c in cases:
        defs = {k: {"bb_min": v["min"], "bb_max": v["max"]} for k, v in c["defs"].items()}
        c["game"] = to_py(game["answer"](*(lua.table_from(v, recursive=True) for v in ({"w": c["w"], "d": c["d"]}, c["walls"], c["items"], defs))))
        for row in c["game"]:
            row["fits"], row["ways"] = row["fits"] or [], row["ways"] or {}
            if "place" in row:
                row["place"] = [round(v, 9) for v in row["place"]]
                row["trim"] = [t[:1] + [round(v, 9) for v in t[1:]] for t in row["trim"] or []]
                if row.get("wide") is not None:
                    row["wide"] = round(row["wide"], 9)
            row["ways"] = {k: round(v, 9) for k, v in row["ways"].items()}
    if write:
        with open(os.path.join(HERE, "door-vectors.json"), "w", encoding="utf-8", newline="\n") as f:
            f.write("[\n" + ",\n".join(json.dumps(c, sort_keys=True, separators=(",", ":")) for c in cases) + "\n]\n")
        print("door-vectors.json: %d homes" % len(cases))
    with tempfile.TemporaryDirectory() as folder:
        name = os.path.join(folder, "cases.json")
        with open(name, "w", encoding="utf-8") as f:
            json.dump(cases, f)
        done = subprocess.run(["node", os.path.join(HERE, "door_angles.js"), name], capture_output=True, text=True, encoding="utf-8", check=False)
    print((done.stdout + done.stderr).strip())
    return done.returncode


if __name__ == "__main__":
    sys.exit(main())
