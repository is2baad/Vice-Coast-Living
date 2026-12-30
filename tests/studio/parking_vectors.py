# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compares js/garage-rules.js with the game's own code (core/vcl_parking_plan) on the ready-made plans and on random ones made from
them: what is wrong with a plan, its text, every piece with its place and turn. Needs "lupa" and node.

  python tests/studio/parking_vectors.py 2000          compare 2000 plans
  python tests/studio/parking_vectors.py 0 --write     write tests/studio/parking-vectors.json, what garage_rules.test.js replays
  --core <folder>                                      another folder than core/
"""
import hashlib
import json
import math
import os
import random
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(HERE)), "tools"))
import build_parking_data  # noqa: E402
from build_studio_data import runtime, to_py  # noqa: E402

LUA = """function()
    local Plan = require('vcl_parking_plan')
    local frame, all = { x = 120.5, y = -340.25, z = 12.5, heading = 0.7 }, { kit = { repair = true, paint = true, custom = true, workshop = true } }
    return function(plan)
        local ok, list, bare = Plan.check(plan)
        local said, pieces = {}, {}
        for i, q in ipairs(list) do said[i] = { q.code, q.n or 0, q.text } end
        for i, p in ipairs(Plan.pieces(plan, frame, all)) do
            pieces[i] = { p.model, p.x, p.y, p.z, math.deg(p.heading), math.deg(p.pitch or 0), math.deg(p.roll or 0), p.kind, p.lift or 0 }
        end
        local text = Plan.encode(plan)
        local back, why = Plan.decode(text)
        return { ok = ok, bare = bare or "", list = said, pieces = pieces, lean = #Plan.pieces(plan, frame, { cabin = false, lobby = false, dress = false, gear = { wash = true } }), text = text, again = back and Plan.encode(back) or why }
    end
end"""
LISTS = ("bays", "walls", "pillars", "items")
SOURCES = ("vcl_parking_plan", "vcl_workshop_corner", "vcl_parking_plan_data", "vcl_windows")


def stamp(core):
    """A mark of the game code the answers come from, comments and spaces left out (the same one in garage_rules.test.js)."""
    out = ""
    for name in SOURCES:
        with open(os.path.join(core, name + ".luau"), encoding="utf-8") as f:
            out += re.sub(r"\s+", "", re.sub(r"--[^\n]*", "", f.read()))
    return hashlib.sha256(out.encode("utf-8")).hexdigest()[:16]


def to_wall(rnd, p):
    s = rnd.choice(("front", "right", "back", "left"))
    h, along = p["w"] / 2, round(rnd.uniform(1, (p["w"] if s in ("front", "back") else p["d"]) - 1), 2)
    return {"front": {"x": round(along - h, 2), "y": 0, "yaw": 0}, "back": {"x": round(along - h, 2), "y": p["d"], "yaw": 180},
            "right": {"x": h, "y": along, "yaw": 90}, "left": {"x": -h, "y": along, "yaw": 270}}[s]


def changed(rnd, presets, models):
    """A ready-made plan with a few things moved, added or taken away: often wrong, as a plan being drawn is."""
    p = json.loads(json.dumps(rnd.choice(presets)))
    inside = lambda: (round(rnd.uniform(-p["w"] / 2, p["w"] / 2), 2), round(rnd.uniform(0, p["d"]), 2))  # noqa: E731
    for _ in range(rnd.randint(1, 5)):
        what = rnd.randrange(15)
        b = rnd.choice(p["bays"]) if p["bays"] else None
        if what == 0 and b:
            b["x"], b["y"] = round(b["x"] + rnd.uniform(-1.5, 1.5), 2), round(b["y"] + rnd.uniform(-1.5, 1.5), 2)
        elif what == 1 and b:
            b["yaw"] = rnd.choice((0, 45, 60, 90, 180, 270, round(rnd.uniform(0, 360), 1)))
        elif what == 2 and b:
            b["t"], (b["w"], b["l"]) = rnd.choice((("compact", (2.4, 4.8)), ("suv", (3, 6)), ("custom", (2.75, 5.5)), ("workshop", (3.6, 6))))
        elif what == 3 and b:
            p["bays"].remove(b)
        elif what == 4 and len(p["bays"]) < 30:
            x, y = inside()
            p["bays"].append({"n": max([q["n"] for q in p["bays"]] + [0]) + 1, "x": x, "y": y, "yaw": rnd.choice((0, 90, 180, 270)), "w": 2.6, "l": 5.2, "t": "standard"})
        elif what == 5:
            (x, y), (x2, y2) = inside(), inside()
            p["walls"].append([x, y, *((x2, y) if rnd.random() < 0.4 else (x, y2) if rnd.random() < 0.7 else (x2, y2))])
        elif what == 6:
            x, y = inside()
            p["pillars"].append({"x": x, "y": y})
        elif what == 7:
            p["gate"] = dict(to_wall(rnd, p), w=rnd.choice((5, 5, 5, 3.5, 2.5)), kind=rnd.choice(("roller", "barrier")))
            f = math.radians(p["gate"]["yaw"])
            p["drive"] = {"x": round(p["gate"]["x"] - math.sin(f) * 3.2, 2), "y": round(p["gate"]["y"] + math.cos(f) * 3.2, 2), "yaw": p["gate"]["yaw"]}
        elif what == 8:
            p["lift"] = to_wall(rnd, p)
        elif what == 9:
            p["kit"][rnd.choice(("repair", "paint", "custom"))] = to_wall(rnd, p)
        elif what == 10:
            p["w"] = round(max(5, min(60, p["w"] + rnd.uniform(-4, 6))), 2)
        elif what == 11:
            p["d"], p["h"] = round(max(5, min(60, p["d"] + rnd.uniform(-4, 6))), 2), rnd.choice((2.8, 3, 3.15, 3.6))
        elif what == 12:
            p["look"] = rnd.choice(("compact", "modern", "luxury", "hotel", "industrial", "collector"))
        elif what == 13:
            p["lamps"] = [dict(zip("xy", inside())) for _ in range(rnd.randint(0, 8))]
        elif what == 14:
            x, y = inside()
            p["items"].append([rnd.choice(models), x, y, rnd.choice((0, 0.5)), rnd.choice((0, 90, 33.5))])
    if rnd.random() < 0.06:
        p.pop(rnd.choice(("gate", "lift", "drive")), None)
    return p


def turn(a):
    return (a + 0.0005) % 360 - 0.0005


def differ(js, game):
    for key in ("ok", "bare", "list", "text", "again", "lean"):
        if js[key] != (game[key] or [] if key == "list" else game[key]):
            return "%s: %s here, %s in the game" % (key, js[key], game[key])
    if len(js["pieces"]) != len(game["pieces"]):
        return "%d pieces here, %d in the game" % (len(js["pieces"]), len(game["pieces"]))
    for i, (p, q) in enumerate(zip(js["pieces"], game["pieces"])):
        if p[0] != q[0] or p[7] != q[7] or any(abs(p[k] - q[k]) > 1e-6 for k in (1, 2, 3, 8)) or any(abs(turn(p[k]) - turn(q[k])) > 1e-3 for k in (4, 5, 6)):
            return "piece %d: %s here, %s in the game" % (i + 1, p, q)
    return None


def main():
    count, write = int(sys.argv[1]) if len(sys.argv) > 1 and sys.argv[1].isdigit() else 500, "--write" in sys.argv
    core = build_parking_data.folder(sys.argv)
    lua, rnd = runtime(), random.Random(20261229)
    data = lua.eval("(require('vcl_parking_plan_data'))")
    presets = [to_py(p) for p in data.PRESETS.values()]
    for p in presets:
        p.update({k: p.get(k) or [] for k in LISTS}, kit=p.get("kit") or {})
    models = sorted(data.MODELS.keys())
    game = lua.eval(LUA)()
    plans = presets + [changed(rnd, presets, models) for _ in range(count or 110)]
    answers = [to_py(game(lua.table_from(p, recursive=True))) for p in plans]
    if write:
        rows = []
        for p, a in zip(plans, answers):
            sums = [round(sum(q[k] * (1 + i % 7) for i, q in enumerate(a["pieces"])), 3) for k in (1, 2, 3, 8)] + [round(sum(round(turn(q[k])) * (1 + i % 7) for i, q in enumerate(a["pieces"]))) for k in (4, 5, 6)]
            rows.append({"plan": p, "game": {"ok": a["ok"], "bare": a["bare"], "list": a["list"] or [], "text": a["text"], "again": a["again"], "lean": a["lean"], "pieces": len(a["pieces"]), "sums": sums}})
        with open(os.path.join(HERE, "parking-vectors.json"), "w", encoding="utf-8", newline="\n") as f:
            f.write('{"stamp":"%s","plans":[\n' % stamp(core) + ",\n".join(json.dumps(r, sort_keys=True, separators=(",", ":")) for r in rows) + "\n]}\n")
        print("parking-vectors.json: %d plans" % len(rows))
    with tempfile.TemporaryDirectory() as folder:
        name = os.path.join(folder, "plans.json")
        with open(name, "w", encoding="utf-8") as f:
            json.dump(plans, f)
        done = subprocess.run(["node", os.path.join(HERE, "parking_answers.js"), name], capture_output=True, text=True, encoding="utf-8", check=False)
    if done.returncode:
        sys.exit(done.stderr)
    bad, codes = 0, {}
    for p, js, a in zip(plans, json.loads(done.stdout), answers):
        for q in a["list"] or [["fine"]]:
            codes[q[0]] = codes.get(q[0], 0) + 1
        why = differ(js, a)
        if why:
            bad += 1
            if bad <= 3:
                print(why[:400], "\n   ", a["text"][:200])
    print("%d plans, %d pieces, %s: %d differ" % (len(plans), sum(len(a["pieces"]) for a in answers), ", ".join("%s %d" % c for c in sorted(codes.items())), bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
