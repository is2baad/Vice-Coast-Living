# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Writes studio/js/villa-data.js from the game's own tables of the villas (core/vcl_villa_plan.luau and _data.luau): the pieces and
their measures, the walls with openings, the fences, the ready-made villas, the rules of the check and its sentences. Needs "lupa".

  python tools/build_villa_data.py            writes the file
  python tools/build_villa_data.py --check    says whether it is up to date (exit code 1: it is not)
  --core <folder>                             another folder than core/
"""
import json
import os
import sys

import build_studio_data as base

OUT = os.path.join(base.ROOT, "studio", "js", "villa-data.js")
RULES = ("V", "H", "THICK", "POOL_TEXT", "MOST", "SINK", "STEP", "POOL", "TEXTS", "BODY", "LIMITS", "BUILT", "COLOURS", "LAMPS", "TALL")
GROUND = ("TOP", "WIDE", "DEEP", "SMALL", "AHEAD")           # core/vcl_villa_ground: the drive
LISTS = ("walls", "slabs", "stairs", "rails", "posts", "fences", "items", "rooms", "faces") # an empty Lua table has no shape: these are lists


def folder(argv):
    if "--core" in argv:
        base.CORE = os.path.abspath(argv[argv.index("--core") + 1])
    return base.CORE


def shaped(plan):
    """A plan as the Studio holds it: every list is there, even empty."""
    p = base.to_py(plan)
    p.update({k: p.get(k) or [] for k in LISTS})
    if p.get("garage"):
        p["garage"] = dict(p["garage"], kit=p["garage"].get("kit") or {})
    return p


def text(lua):
    plan, data = (lua.eval("(require('%s'))" % name) for name in ("vcl_villa_plan", "vcl_villa_plan_data"))
    out = {k: base.to_py(data[k]) for k in ("MODELS", "KINDS", "FENCES", "WATERS")}
    out["PRESETS"] = [shaped(data.PRESETS[i]) for i in range(1, len(data.PRESETS) + 1)]
    skin = lua.eval("(require('vcl_windows'))").SKIN                      # the teal floor of the pool
    out["SKIN"] = {"tints": base.to_py(skin.tints), "tall": skin.tall, "half": skin.half}
    price = lua.eval("(require('vcl_villa_price'))")
    out["PRICE"] = {k: base.to_py(price[k]) for k in ("RATES", "FEE", "STEP", "RUN", "EDGE")}
    out["RULES"] = {k: base.to_py(plan[k]) for k in RULES}
    ground = lua.eval("(require('vcl_villa_ground'))")
    out["GROUND"] = {k: base.to_py(ground[k]) for k in GROUND}
    rows = ",\n".join("    %s: %s" % (k, json.dumps(out[k], sort_keys=True, separators=(",", ":"))) for k in sorted(out))
    return """// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: what a villa is made of. Written by tools/build_villa_data.py from the game's own tables (core/vcl_villa_plan.luau,
// core/vcl_villa_plan_data.luau): do not change it here. Names and measures only.
(function (root) {
  'use strict';
  const D = {
%s
  };
  if (typeof module === 'object' && module.exports) module.exports = D; else root.VCL_VILLA = D;
})(typeof self !== 'undefined' ? self : this);
""" % rows


def main(argv):
    folder(argv)
    new = text(base.runtime())
    if "--check" in argv:
        with open(OUT, encoding="utf-8") as f:
            same = f.read() == new
        print("villa-data.js is " + ("up to date" if same else "older than the game's tables: run tools/build_villa_data.py"))
        return 0 if same else 1
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(new)
    print("villa-data.js: %d bytes" % len(new))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
