# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compares js/villa-rules.js with the game's own code (core/vcl_villa_plan) on the ready-made villas and on random ones made from
them: what is wrong with a villa, its text, every piece with its place and turn. Needs "lupa" and node.

  python tests/studio/villa_vectors.py 1000          compare 1000 villas
  python tests/studio/villa_vectors.py 0 --write     write tests/studio/villa-vectors.json, what villa_rules.test.js replays
  --core <folder>                                    another folder than core/
"""
import hashlib
import json
import os
import random
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(HERE)), "tools"))
import build_villa_data  # noqa: E402
from build_studio_data import runtime, to_py  # noqa: E402

LUA = """function()
    local Plan = require('vcl_villa_plan')
    local frame = { x = 120.5, y = -340.25, z = 12.5, heading = 0.7 }
    local function rows(list)
        local out = {}
        for i, p in ipairs(list) do out[i] = { p.model, p.x, p.y, p.z, math.deg(p.heading), math.deg(p.pitch or 0), math.deg(p.roll or 0), p.kind, p.lift or 0, p.storey or -1 } end
        return out
    end
    return function(plan)
        local ok, list, c = Plan.check(plan)
        local said = {}
        for i, q in ipairs(list) do said[i] = { q.code, q.text } end
        local text = Plan.encode(plan)
        local back, why = Plan.decode(text)
        return { ok = ok, count = c.count, list = said, pieces = rows(Plan.pieces(plan, frame)), wet = rows(Plan.pieces(plan, frame, { garden = true }, Plan.water(plan, function() return true end))),
            text = text, again = back and Plan.encode(back) or why, facts = Plan.facts(plan), value = Plan.value(plan), works = Plan.works(Plan.value(plan), 1234567) }
    end
end"""
SOURCES = ("vcl_villa_plan", "vcl_villa_plan_data", "vcl_windows", "vcl_villa_price", "vcl_villa_ground")


def stamp(core):
    """A mark of the game code the answers come from, comments and spaces left out (the same one in villa_rules.test.js)."""
    out = ""
    for name in SOURCES:
        with open(os.path.join(core, name + ".luau"), encoding="utf-8") as f:
            out += re.sub(r"\s+", "", re.sub(r"--[^\n]*", "", f.read()))
    return hashlib.sha256(out.encode("utf-8")).hexdigest()[:16]


def changed(rnd, presets, models, kinds, fences):
    """A ready-made villa with a few things moved, added or taken away: often wrong, as one being drawn is."""
    p = json.loads(json.dumps(rnd.choice(presets)))
    r2 = lambda v: round(v, 2)  # noqa: E731
    at = lambda: (r2(rnd.uniform(-p["w"] / 2, p["w"] / 2)), r2(rnd.uniform(0, p["d"])))  # noqa: E731
    move = lambda q, ks, by: [q.__setitem__(k, r2(q[k] + rnd.uniform(-by, by))) for k in ks]  # noqa: E731
    p["id"] = "custom" if rnd.random() < 0.7 else p["id"]
    for _ in range(rnd.randint(1, 5)):
        what = rnd.randrange(21)
        some = lambda k: rnd.choice(p[k]) if p[k] else None  # noqa: E731
        if what == 0 and p["walls"]:
            move(some("walls"), rnd.choice(((1, 3), (2, 4), (1, 2), (3,))), 2)
        elif what == 1 and p["walls"]:
            p["walls"].remove(some("walls"))
        elif what == 2:
            (x, y), n = at(), rnd.uniform(0.3, 12)
            side = rnd.random() < 0.5
            p["walls"].append([rnd.randint(0, 2), x, y, r2(x + (n if side else 0)), r2(y + (0 if side else n))])
        elif what == 3 and p["walls"]:
            w, k = some("walls"), rnd.choice(kinds)
            row = [k, r2(rnd.uniform(0, 10))] + ([r2(rnd.uniform(0.8, 7))] if k in ("glass", "gap") else [])
            if len(w) > 5:
                w[5] = w[5] + [row]
            else:
                w.append([row])
        elif what == 4 and p["walls"]:
            w = some("walls")
            if len(w) > 5:
                w[5] = w[5][1:] if len(w[5]) > 1 else [[w[5][0][0], r2(w[5][0][1] + rnd.uniform(-1, 1))] + w[5][0][2:]]
        elif what == 5 and p["slabs"]:
            move(some("slabs"), rnd.choice(((1, 3), (2, 4), (3,), (4,))), 2)
        elif what == 6 and p["slabs"]:
            p["slabs"].remove(some("slabs"))
        elif what == 7:
            x, y = at()
            p["slabs"].append([rnd.randint(0, 3), x, y, r2(x + rnd.uniform(0.5, 9)), r2(y + rnd.uniform(0.5, 9)), rnd.choice("fr")])
        elif what == 8 and p["stairs"]:
            s = some("stairs")
            s[3], s[4] = rnd.choice((0, 90, 180, 270, 33.5)), rnd.choice((-1, 0, 1, 2))
        elif what == 9 and p["stairs"]:
            move(some("stairs"), (1, 2), 1.5)
        elif what == 10:
            (x, y), n = at(), rnd.uniform(0.1, 12)
            p["rails"].append([rnd.randint(0, 2), x, y, r2(x + n), y] + ([True] if rnd.random() < 0.5 else []))
        elif what == 11:
            (x, y), (x2, y2) = at(), at()
            p["fences"].append([rnd.choice(fences), x, y, *((x2, y) if rnd.random() < 0.5 else (x2, y2))])
        elif what == 12:
            if p.get("pool") and rnd.random() < 0.4:
                p.pop("pool")
            else:
                x, y = at()
                p["pool"] = {"x": x, "y": y, "w": r2(rnd.uniform(3, 14)), "d": r2(rnd.uniform(3, 8))}
        elif what == 13 and p.get("garage"):
            g = p["garage"]
            b = rnd.choice(g["bays"])
            b["x"], b["yaw"] = r2(b["x"] + rnd.uniform(-2, 2)), rnd.choice((0, 0, 180, 90, 33.5))
            if rnd.random() < 0.3:
                g["bays"].append(dict(b, n=max(q["n"] for q in g["bays"]) + 1, x=r2(b["x"] + rnd.uniform(-4, 4)), y=r2(b["y"] + rnd.uniform(-10, 10)), yaw=0))
            if rnd.random() < 0.3:
                g["gates"][0]["x"] = r2(g["gates"][0]["x"] + rnd.uniform(-3, 3))
            if rnd.random() < 0.2:
                p.pop("garage")
        elif what == 14:
            x, y = at()
            k = rnd.randint(-1, 2)
            p["items"].append([rnd.choice(models), x, y, rnd.choice((0, 90, 180, 270, 33.5)), k, rnd.choice((0, 0, 0.5, 1.6))] + ([True] if rnd.random() < 0.1 else []))
        elif what == 15:
            p["w"], p["d"], p["raise"] = r2(p["w"] + rnd.uniform(-3, 3)), r2(p["d"] + rnd.uniform(-3, 3)), rnd.choice((0, 0.1, 0.25, 0.32))
        elif what == 16:
            x, y = at()
            p["rooms"].append([rnd.randint(-1, 2), x, y, rnd.choice(("study", "Room 2", "a-b|c"))])
            p["posts"].append([rnd.randint(0, 1), x, y])
        elif what == 17:
            if p["faces"] and rnd.random() < 0.4:
                p["faces"].pop(rnd.randrange(len(p["faces"])))
            else:
                (x, y), n, side = at(), rnd.uniform(0.5, 12), rnd.random() < 0.5
                p["faces"].append([rnd.randint(0, 2), x, y, x if side else r2(x + n), r2(y + n) if side else y, rnd.choice(("white", "sand", "terracotta", "concrete"))] + ([True] if rnd.random() < 0.4 else []))
        elif what == 18:                                    # a storey without a named room, or without its stairs
            k = rnd.randint(0, 2)
            p["rooms"] = [q for q in p["rooms"] if q[0] != k]
            if rnd.random() < 0.4 and p["stairs"]:
                p["stairs"].remove(some("stairs"))
        elif what == 19 and p["slabs"]:                     # a floor that is said to be a roof, or the reverse
            s = some("slabs")
            s[5] = "r" if s[5] == "f" else "f"
        elif what == 20:                                    # something on a roof
            for s in p["slabs"]:
                if s[5] == "r" and rnd.random() < 0.6:
                    x, y = r2((s[1] + s[3]) / 2), r2((s[2] + s[4]) / 2)
                    if rnd.random() < 0.5:
                        p["items"].append([rnd.choice(models), x, y, 0, s[0], 0])
                    else:
                        p["walls"].append([s[0], r2(x - 2), y, r2(x + 2), y])
    if p["walls"] and rnd.random() < 0.08:
        p["entry"] = list(at())
    return p


def turn(a):
    return (a + 0.0005) % 360 - 0.0005


def differ(js, game):
    for key in ("ok", "count", "list", "text", "again", "facts", "value", "works"):
        if js[key] != (game[key] or [] if key == "list" else game[key]):
            return "%s: %s here, %s in the game" % (key, js[key], game[key])
    for key in ("pieces", "wet"):
        mine, its = js[key], game[key] or []
        if len(mine) != len(its):
            return "%d %s here, %d in the game" % (len(mine), key, len(its))
        for i, (p, q) in enumerate(zip(mine, its)):
            if p[0] != q[0] or p[7] != q[7] or p[9] != q[9] or any(abs(p[k] - q[k]) > 1e-6 for k in (1, 2, 3, 8)) or any(abs(turn(p[k]) - turn(q[k])) > 1e-3 for k in (4, 5, 6)):
                return "%s %d: %s here, %s in the game" % (key, i + 1, p, q)
    return None


def main():
    count, write = int(sys.argv[1]) if len(sys.argv) > 1 and sys.argv[1].isdigit() else 300, "--write" in sys.argv
    core = build_villa_data.folder(sys.argv)
    lua, rnd = runtime(), random.Random(20261229)
    data = lua.eval("(require('vcl_villa_plan_data'))")
    presets = [build_villa_data.shaped(p) for p in data.PRESETS.values()]
    built = lua.eval("(require('vcl_villa_plan')).BUILT")                    # a part of the house is no furniture: such a text is refused
    models, kinds, fences = sorted(k for k in data.MODELS.keys() if k not in built), sorted(data.KINDS.keys()), sorted(data.FENCES.keys())
    game = lua.eval(LUA)()
    plans = presets + [changed(rnd, presets, models, kinds, fences) for _ in range(count or 37)]
    answers = [to_py(game(lua.table_from(p, recursive=True))) for p in plans]
    if write:
        # every refusal at least once, however the ready-made villas change: one with too much in it, then random ones until all are seen
        crowded = json.loads(json.dumps(presets[0]))
        crowded["id"], crowded["items"] = "custom", crowded["items"][:20] + [["bench", 0, 25, 0, -1, 0] for _ in range(140)]
        wanted = set(to_py(lua.eval("(require('vcl_villa_plan')).TEXTS")))
        seen = {q[0] for a in answers for q in a["list"] or []}
        for i in range(2000):
            if wanted <= seen:
                break
            p = changed(rnd, presets, models, kinds, fences) if i else crowded
            a = to_py(game(lua.table_from(p, recursive=True)))
            if {q[0] for q in a["list"] or []} - seen:
                plans.append(p)
                answers.append(a)
                seen |= {q[0] for q in a["list"] or []}
        rows = []
        for p, a in zip(plans, answers):
            sums = [round(sum(q[k] * (1 + i % 7) for i, q in enumerate(a["pieces"])), 3) for k in (1, 2, 3, 8)] + [round(sum(round(turn(q[k])) * (1 + i % 7) for i, q in enumerate(a["pieces"]))) for k in (4, 5, 6)]
            rows.append({"plan": p, "game": {"ok": a["ok"], "count": a["count"], "list": a["list"] or [], "text": a["text"], "again": a["again"], "facts": a["facts"], "value": a["value"], "works": a["works"], "all": len(a["pieces"]), "wet": len(a["wet"] or []), "sums": sums}})
        with open(os.path.join(HERE, "villa-vectors.json"), "w", encoding="utf-8", newline="\n") as f:
            f.write('{"stamp":"%s","plans":[\n' % stamp(core) + ",\n".join(json.dumps(r, sort_keys=True, separators=(",", ":")) for r in rows) + "\n]}\n")
        print("villa-vectors.json: %d villas" % len(rows))
    with tempfile.TemporaryDirectory() as folder:
        name = os.path.join(folder, "plans.json")
        with open(name, "w", encoding="utf-8") as f:
            json.dump(plans, f)
        done = subprocess.run(["node", os.path.join(HERE, "villa_answers.js"), name], capture_output=True, text=True, encoding="utf-8", check=False)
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
    print("%d villas, %d pieces, %s: %d differ" % (len(plans), sum(len(a["pieces"]) for a in answers), ", ".join("%s %d" % c for c in sorted(codes.items())), bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
