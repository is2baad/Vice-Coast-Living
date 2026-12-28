# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compares js/build.js and js/lighting.js with the game's own code (core/vcl_shell, vcl_lighting, vcl_windows,
vcl_architect, vcl_inner_doors) on random homes: every piece, its model, place, turn and light. Needs "lupa" and node.

  python tests/studio/shell_vectors.py 2000          compare 2000 random homes
  python tests/studio/shell_vectors.py 0 --write     write tests/studio/shell-vectors.json, a few homes the node tests read
"""
import hashlib, json, math, os, random, re, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(HERE)), "tools"))
from build_studio_data import runtime, to_py  # noqa: E402

LUA = """function()
    local Shell, Finish, A, D, L = require('vcl_shell'), require('vcl_finishes'), require('vcl_architect'), require('vcl_inner_doors'), require('vcl_lighting')
    local function check(w) return (A.check(w)) and true or false end
    local function answer(w, d, finish, walls, items)
        local things = {}
        for _, it in ipairs(items) do local k = L.kind(it.model) if k then things[#things + 1] = { it.x, it.y, k, it.angle } end end
        local list, room = Shell.plan({ x = 0, y = 0, z = 0, heading = 0 }, w, d, { finish = finish, walls = walls, things = things })
        local out, counts, doors = {}, {}, 0
        for i, p in ipairs(list) do
            out[i] = { p.model, p.x, p.y, p.z, math.deg(p.heading), math.deg(p.pitch or 0), math.deg(p.roll or 0), p.kind, p.hidden and 1 or 0, p.glow or 0 }
        end
        for i, wall in ipairs(walls) do
            counts[i] = #A.expand(wall, { w = w, d = d })
            for k, o in ipairs(wall.openings) do
                local at = o.door and D.place(wall, k, { w = w, d = d })
                if at then doors = doors + (at.frame and 2 or 1) + #D.trim(wall, k, { w = w, d = d }, at, walls) end
            end
        end
        return { list = out, height = room.h, plain = room.plain or "", walls = counts, doors = doors }
    end
    return { check = check, answer = answer }
end"""

MODELS = ["prop_am_sofa_11a_3s", "mint_couch_01a", "prop_am_bed_queen_04a", "mint_bedpillow_01a", "prop_am_table_dining_02a", "prop_am_fridge_03a", "prop_am_toilet_05a",
          "mint_bathtub_01a", "prop_am_office_kitchen_05a", "prop_am_chair_modern_12a", "prop_am_stove_01a", "mint_bedroom_lamp_01"]


def home(rnd, lua, check):
    step = rnd.choice((0.5, 0.5, 0.01))
    w, d = (round(rnd.randint(int(3 / step), int(rnd.choice((9, 14, 25)) / step)) * step, 2) for _ in "wd")
    finish = {}
    for kind, ids in (("walls", ("white", "sage", "blue", "white_stone", "white_oak", "white_granite", "stone", "unknown")), ("floor", ("oak", "travertine", "marble", "granite", "concrete")),
                      ("ceiling", ("white", "dark")), ("light", ("warm", "neutral", "modern", "luxury", "miami", "cozy", "minimal", "evening", "off", "unknown"))):
        if rnd.random() < 0.75:
            finish[kind] = rnd.choice(ids)
    if rnd.random() < 0.6:
        finish["trim"] = rnd.choice(("wood", "wood_cornice", "wood_cornice", "none", "unknown"))
    if rnd.random() < 0.6:
        rows = []
        for _ in range(rnd.randint(1, 5)):
            wall, kind = rnd.choice("frbl"), rnd.choice(("w", "w", "b", "g1", "g1", "g2", "g3", "g4"))
            at = rnd.uniform(-w / 2, w / 2) if wall in "fb" else rnd.uniform(0, d)
            if rnd.random() < 0.3:      # against a corner, or in the middle
                at = rnd.choice((0, 1.5 - w / 2, w / 2 - 1.5) if wall in "fb" else (d / 2, 1.5, d - 1.5))
            rows.append("%s%.2f%s%s" % (wall, at + 0.0, kind, rnd.choice({"w": "ncvr", "g1": "nc"}.get(kind, "n"))))
        finish["windows"] = ";".join(rows).replace("-0.00", "0.00")
    walls = []
    for _ in range(rnd.choice((0, 0, 1, 2, 3, 5))):
        r = rnd.random()
        x, y, x2, y2 = rnd.uniform(-w / 2, w / 2), rnd.uniform(0, d), rnd.uniform(-w / 2, w / 2), rnd.uniform(0, d)
        if r < 0.4: x, x2, y2 = -w / 2, rnd.choice((w / 2, x2)), y
        elif r < 0.8: y, y2, x2 = d, rnd.choice((0, y2)), x
        one = {"x1": round(x, 2), "y1": round(y, 2), "x2": round(x2, 2), "y2": round(y2, 2), "z": 0, "style": rnd.choice("abcdefghhhijklm"), "openings": []}
        length, at = math.hypot(one["x2"] - one["x1"], one["y2"] - one["y1"]), 0
        for _ in range(rnd.choice((0, 1, 1, 2))):
            o = {"at": round(at + rnd.uniform(1.5, max(1.6, length / 2)), 2), "width": round(rnd.choice((0.9, 1.1, 1.2, 1.3, 1.34, 1.6, 1.8, 2.4, rnd.uniform(0.6, 2.5))), 2)}
            if rnd.random() < 0.7:
                o["door"] = {"model": rnd.choice(("oak", "white", "modern", "wide", "wide_panes", "dark", "dark_tall", "glass", "bath", "slim", "dark_narrow", "dark_medium", "slide")), "hinge": rnd.choice(("left", "right")), "swing": rnd.choice(("in", "out", "both")), "open": rnd.random() < 0.5}
            one["openings"].append(o)
            at = o["at"] + o["width"]
        if check(lua.table_from(one, recursive=True)):
            walls.append(one)
    items = [{"model": rnd.choice(MODELS), "x": round(rnd.uniform(-w / 2, w / 2), 2), "y": rnd.choice((0, d, round(rnd.uniform(0, d), 2))), "angle": rnd.choice((0, 90, 180, 270, 37))} for _ in range(rnd.choice((0, 0, 3, 8)))]
    return {"w": w, "d": d, "finish": finish, "walls": walls, "items": items}


SOURCES = ("vcl_shell", "vcl_windows", "vcl_lighting", "vcl_room_lamps", "vcl_architect", "vcl_inner_doors", "vcl_finishes")


def stamp():
    """A mark of the game code these pieces come from, comments and spaces left out (the same one in shell.test.js)."""
    out = ""
    for name in SOURCES:
        with open(os.path.join(os.path.dirname(os.path.dirname(HERE)), "core", name + ".luau"), encoding="utf-8") as f:
            out += re.sub(r"\s+", "", re.sub(r"--[^\n]*", "", f.read()))
    return hashlib.sha256(out.encode("utf-8")).hexdigest()[:16]


def turn(a):
    return (a + 0.0005) % 360 - 0.0005


def differ(js, game):
    for key in ("height", "plain", "doors"):
        if js[key] != game[key] and not (key == "height" and abs(js[key] - game[key]) < 1e-9):
            return "%s: %s here, %s in the game" % (key, js[key], game[key])
    if js["walls"] != (game["walls"] or []):
        return "partitions: %s here, %s in the game" % (js["walls"], game["walls"])
    if len(js["list"]) != len(game["list"]):
        return "%d pieces here, %d in the game" % (len(js["list"]), len(game["list"]))
    for i, (p, q) in enumerate(zip(js["list"], game["list"])):
        if p[0] != q[0] or p[7:9] != q[7:9] or any(abs(a - b) > 1e-6 for a, b in zip(p[1:4], q[1:4])) or any(abs(turn(a) - turn(b)) > 1e-3 for a, b in zip(p[4:7], q[4:7])) or (p[9] or 0) != (q[9] or 0):
            return "piece %d: %s here, %s in the game" % (i + 1, p, q)
    return None


def main():
    count, write = int(sys.argv[1]) if len(sys.argv) > 1 else 500, "--write" in sys.argv
    lua, rnd = runtime(), random.Random(20261226)
    game = lua.eval(LUA)()
    cases = [home(rnd, lua, game["check"]) for _ in range(count or 60)]
    ask = lambda c: to_py(game["answer"](c["w"], c["d"], *(lua.table_from(c[k], recursive=True) for k in ("finish", "walls", "items"))))  # noqa: E731
    answers = [ask(c) for c in cases]
    for a in answers:
        a["walls"] = a["walls"] or []
    if write:
        rows = []
        for c, a in zip(cases, answers):
            lamps = [[p[0], round(p[1], 4), round(p[2], 4), round(p[3], 4), p[9][0] if p[9] else 0] for p in a["list"] if p[7] == "lamp"]
            sums = [round(sum(p[k] * (1 + i % 7) for i, p in enumerate(a["list"])), 3) for k in (1, 2, 3)]
            sums += [round(sum(round(turn(p[k])) * (1 + i % 7) for i, p in enumerate(a["list"]))) for k in (4, 5, 6)]
            kinds = {}
            for p in a["list"]:
                kinds[p[7]] = kinds.get(p[7], 0) + 1
            rows.append(dict(c, game={"pieces": len(a["list"]), "kinds": kinds, "sums": sums, "lamps": lamps, "height": a["height"], "plain": a["plain"], "walls": a["walls"], "doors": a["doors"]}))
        with open(os.path.join(HERE, "shell-vectors.json"), "w", encoding="utf-8", newline="\n") as f:
            f.write('{"stamp":"%s","homes":[\n' % stamp() + ",\n".join(json.dumps(r, sort_keys=True, separators=(",", ":")) for r in rows) + "\n]}\n")
        print("shell-vectors.json: %d homes" % len(rows))
    with tempfile.TemporaryDirectory() as folder:
        name = os.path.join(folder, "cases.json")
        with open(name, "w", encoding="utf-8") as f:
            json.dump(cases, f)
        done = subprocess.run(["node", os.path.join(HERE, "shell_pieces.js"), name], capture_output=True, text=True, encoding="utf-8", check=False)
    if done.returncode:
        sys.exit(done.stderr)
    bad = 0
    for c, js, a in zip(cases, json.loads(done.stdout), answers):
        why = differ(js, a)
        if why:
            bad += 1
            if bad <= 6:
                print(why, "\n   ", json.dumps(c)[:700])
    pieces = sum(len(a["list"]) for a in answers)
    print("%d homes, %d pieces, %d lamps, %d panels of partitions, %d doors and frames, %d windows homes, %d left plain: %d differ" % (len(cases), pieces, sum(p[7] == "lamp" for a in answers for p in a["list"]),
          sum(sum(a["walls"]) for a in answers), sum(a["doors"] for a in answers), sum(any(p[7] == "window" for p in a["list"]) for a in answers), sum(bool(a["plain"]) for a in answers), bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
