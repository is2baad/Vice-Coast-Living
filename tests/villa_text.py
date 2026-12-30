# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""The text of a villa, read by the real code of both sides (lupa and Node):

  drawn or changed on the page of VCL Studio (tests/studio/villa_edits.js)  ->  text  ->  the game (vcl_villa_plan.decode)
  ->  the same verdict, the same number of pieces, and the same text written again
  the ready-made villas, and one changed by the game  ->  text  ->  the Studio (js/villa-rules.js)  ->  the same text

and the data of the Studio (js/villa-data.js) is the one of the game as it is now.

Usage:  python tests/villa_text.py      (needs lupa and node)
"""
import json
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import build_villa_data  # noqa: E402
from build_studio_data import runtime, to_py  # noqa: E402

GAME = """function()
    local function copy(v) if type(v) ~= 'table' then return v end local o = {} for k, q in pairs(v) do o[k] = copy(q) end return o end
    local Plan = require('vcl_villa_plan')
    return function(text)
        local plan, why = Plan.decode(text)
        if not plan then return { why = why } end
        local ok, list, c = Plan.check(plan)
        local said = {}
        for i, q in ipairs(list) do said[i] = q.text end
        return { text = Plan.encode(plan), ok = ok, list = said, count = c.count }
    end, function(id, change)
        local plan = copy(Plan.get(id))                  -- get gives the ready-made plan itself
        if change then plan.name = 'Changed in the game'; plan.items[1][2] = plan.items[1][2] + 0.25 end
        return Plan.encode(plan)
    end
end"""
STUDIO = """const R = require(process.argv[1]); let s = ''; process.stdin.on('data', (d) => { s += d; }).on('end', () => {
  process.stdout.write(JSON.stringify(JSON.parse(s).map((t) => { const p = R.decode(t); return p ? { text: R.encode(p), ok: R.check(p).ok, count: R.check(p).count } : null; }))); });"""


def node(*args, sent=None):
    p = subprocess.run(["node", *args], input=sent, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=120, encoding="utf-8")
    assert p.returncode == 0, p.stderr[-1500:]
    return json.loads(p.stdout)


def main():
    read, give = runtime().eval(GAME)()
    made = node(os.path.join(ROOT, "tests", "studio", "villa_edits.js"))
    assert len(made) >= 6
    for q in made:
        g = to_py(read(q["text"]))
        assert "why" not in g, (q["name"], g)
        assert g["text"] == q["text"], (q["name"], "written differently", g["text"][:200], q["text"][:200])
        assert g["ok"] == q["ok"] and list(g["list"] or []) == q["list"] and g["count"] == q["count"], (q["name"], g["list"], q["list"], g["count"], q["count"])
        assert "why" in to_py(read(q["text"][:-1])), (q["name"], "a cut text is read")
    texts = [give(i, c) for i in ("coastal", "mansion", "suburban") for c in (False, True)]
    for t, s in zip(texts, node("-e", STUDIO, os.path.join(ROOT, "studio", "js", "villa-rules.js"), sent=json.dumps(texts))):
        g = to_py(read(t))
        assert s and s["text"] == t == g["text"] and s["ok"] == g["ok"] and s["count"] == g["count"], (t[:120], s, g)
    assert build_villa_data.main(["--check"]) == 0, "run tools/build_villa_data.py"
    print("villa text: %d villas of the Studio read by the game, %d of the game read by the Studio, all checked" % (len(made), len(texts)))


if __name__ == "__main__":
    main()
