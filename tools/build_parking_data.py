# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Writes studio/js/garage-data.js from the game's own tables of the parkings (core/vcl_parking_plan.luau and _data.luau): the
pieces and their measures, the looks, the equipment, the ready-made plans, the rules of the check and its sentences. Needs "lupa".

  python tools/build_parking_data.py            writes the file
  python tools/build_parking_data.py --check    says whether it is up to date (exit code 1: it is not)
  --core <folder>                               another folder than core/
"""
import json
import os
import sys

import build_studio_data as base

OUT = os.path.join(base.ROOT, "studio", "js", "garage-data.js")
RULES = ("HEIGHT", "CLEAR", "CABIN", "LOBBY", "KERB", "DOORWAY", "DOOR", "SIZES", "CHECK", "MOST", "DRESSED", "LIMITS", "TEXTS")
LISTS = ("bays", "walls", "pillars", "items")       # an empty Lua table has no shape: these are lists


def folder(argv):
    if "--core" in argv:
        base.CORE = os.path.abspath(argv[argv.index("--core") + 1])
    return base.CORE


def text(lua):
    plan, data = (lua.eval("(require('%s'))" % name) for name in ("vcl_parking_plan", "vcl_parking_plan_data"))
    out = {k: base.to_py(v) for k, v in data.items() if k not in ("PRESETS", "BY_MODEL") and k == k.upper()}
    skin = lua.eval("(require('vcl_windows'))").SKIN                      # the paint of the walls
    out["SKIN"] = {"models": base.to_py(skin.models), "tints": base.to_py(skin.tints), "tall": skin.tall}
    out["KIT"] = {k: v or [] for k, v in out["KIT"].items()}
    out["PRESETS"] = []
    for i in range(1, len(data.PRESETS) + 1):
        p = base.to_py(data.PRESETS[i])
        out["PRESETS"].append(dict(p, kit=p.get("kit") or {}, **{k: p.get(k) or [] for k in LISTS}))
    out["RULES"] = {k: base.to_py(plan[k]) for k in RULES if plan[k] is not None}
    out["RULES"]["KINDS"] = sorted(plan.KINDS.keys())
    rows = ",\n".join("    %s: %s" % (k, json.dumps(out[k], sort_keys=True, separators=(",", ":"))) for k in sorted(out))
    return """// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: what a parking level is made of. Written by tools/build_parking_data.py from the game's own tables
// (core/vcl_parking_plan.luau, core/vcl_parking_plan_data.luau): do not change it here. Names and measures only.
(function (root) {
  'use strict';
  const D = {
%s
  };
  if (typeof module === 'object' && module.exports) module.exports = D; else root.VCL_GARAGE = D;
})(typeof self !== 'undefined' ? self : this);
""" % rows


def main(argv):
    folder(argv)
    new = text(base.runtime())
    if "--check" in argv:
        with open(OUT, encoding="utf-8") as f:
            same = f.read() == new
        print("garage-data.js is " + ("up to date" if same else "older than the game's tables: run tools/build_parking_data.py"))
        return 0 if same else 1
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(new)
    print("garage-data.js: %d bytes" % len(new))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
