# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Sizes per variant: a catalog row carries one bounding box, so only variants of the same size may share a row.

Checks, without any game file:
  1. the generator on a small made-up survey (same-sized variants stay together, a variant of another size gets a
     row of its own, with its own box);
  2. the shipped data: every pattern is unique, every model appears once, and the Studio data lists the same rows.
"""
import io
import json
import os
import re
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
from catalog_rows import models as models_of, rows as rows_of  # noqa: E402

# A row of the Studio's catalogue. The game's are packed: tools/catalog_rows.py reads them.
ROW = re.compile(r'"([a-z0-9_*]+)\|([a-z]*)\|([^|"]*)\|([-\d,]+)\|([-\d,]+)\|(g?)"')


def check(cond, text):
    if not cond:
        print("FAIL " + text)
        sys.exit(1)


def obj(name, lo, hi):
    return [name, 0, "", "", 0, [0, 0] + lo + hi]        # a row of the public list


def main():
    # 1. the generator on a made-up survey
    survey = {"groups": ["furniture/am_sofas"], "rows": [
        obj("prop_am_sofa_90a_3s", [-1.0, -0.45, 0], [1.0, 0.45, 0.8]),
        obj("prop_am_sofa_90b_3s", [-1.0, -0.45, 0], [1.0, 0.45, 0.8]),       # same size: a finish of the first
        obj("prop_am_sofa_90c_3s", [-1.01, -0.45, 0], [1.01, 0.46, 0.8]),     # one centimetre: still the same row
        obj("prop_am_sofa_90d_3s", [-1.6, -0.45, 0], [1.6, 0.45, 0.8]),       # 1.2 m longer: its own row
        obj("prop_am_sofa_91a", [-0.5, -0.4, 0], [0.5, 0.4, 0.7]),
    ]}
    with tempfile.TemporaryDirectory() as tmp:
        src = os.path.join(tmp, "objects.json")
        json.dump(survey, open(src, "w", encoding="utf-8"))
        out = os.path.join(tmp, "data.luau")
        r = subprocess.run([sys.executable, "-B", os.path.join(ROOT, "tools", "build_furniture_catalog.py"), src, "--out", out],
                           capture_output=True, text=True)
        check(r.returncode == 0, "the generator runs on a made-up survey: " + r.stderr[-300:])
        rows = {x[0]: x for x in rows_of(tmp, "data")}
    check("prop_am_sofa_90*_3s" in rows and rows["prop_am_sofa_90*_3s"][1] == "abc", "same-sized variants share one row: " + str(sorted(rows)))
    check(rows["prop_am_sofa_90*_3s"][3:5] == ("-100,-45,0", "100,45,80"), "the shared row keeps the box of its variants")
    check("prop_am_sofa_90d_3s" in rows and rows["prop_am_sofa_90d_3s"][1] == "", "a variant of another size has its own row")
    check(rows["prop_am_sofa_90d_3s"][3:5] == ("-160,-45,0", "160,45,80"), "that row carries its own box")
    check(rows["prop_am_sofa_91*"][1] == "a", "a lone model keeps its starred row")

    # 2. the shipped data
    shipped = rows_of(os.path.join(ROOT, "core"), "vcl_furniture_data")
    check(len(shipped) > 1000, "the shipped catalog is read")
    patterns = [x[0] for x in shipped]
    check(len(patterns) == len(set(patterns)), "every shipped pattern is unique")
    seen = {}
    for x in shipped:
        for m in models_of(x):
            check(m not in seen, "a model is listed once: " + m)
            seen[m] = x
    check(len(seen) > 6900, "the models are read: %d" % len(seen))
    studio = io.open(os.path.join(ROOT, "studio", "js", "catalog-data.js"), encoding="utf-8").read()
    check(len(ROW.findall(studio)) > 1000, "the Studio rows are read")
    check(len(ROW.findall(studio)) == len(shipped), "the Studio lists the same number of rows as the game (%d / %d)"
          % (len(ROW.findall(studio)), len(shipped)))
    check(set(ROW.findall(studio)) == set(shipped), "the Studio rows are the game rows, sizes included")
    own = sum(1 for x in shipped if "*" not in x[0] and re.search(r"_\d\d[a-z](_|$)", x[0]))
    print("catalog variants: %d rows, %d models, %d variants with a size of their own, OK" % (len(shipped), len(seen), own))


if __name__ == "__main__":
    main()
