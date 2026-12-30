# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Reads the rows of core/vcl_furniture_data_*.luau back, for the tools and the tests written in Python.

    rows(folder, stem="vcl_furniture_data") -> [ (pattern, letters, label, "x,y,z", "x,y,z", "g" or ""), ... ]
    models(row)                             -> the models of a row

The form of the files is written, and explained, in build_furniture_catalog.py.
"""
import glob
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_furniture_catalog as B  # noqa: E402

SUB = re.compile(r'\{ id = "[^"]+", name = "([^"]+)", count = (\d+), at = (\d+) \}')
ROW = re.compile(r"([^|\n]+)\|([a-z]*)\|(.{12})(g?)")


def number(text):
    return B.DIGITS.index(text[0]) * len(B.DIGITS) + B.DIGITS.index(text[1]) - B.OFFSET


def rows(folder, stem="vcl_furniture_data"):
    out = []
    with open(os.path.join(folder, stem + ".luau"), encoding="utf-8") as f:
        subs = SUB.findall(f.read())            # the categories ; their rows are in the parts
    for part, path in enumerate(sorted(glob.glob(os.path.join(folder, stem + "_[0-9]*.luau"))), 1):
        with open(path, encoding="utf-8") as f:
            text = f.read().split("text = [[\n")[1]
        text = text[:text.rindex("]]")]
        for name, count, at in (x for x in subs if int(x[2]) // B.PART == part):
            lines = text[int(at) % B.PART:].split("\n", int(count))
            for line in lines[:int(count)]:
                short, letters, box, seen = ROW.fullmatch(line).groups()
                pattern = re.sub("[A-Z]", lambda m: B.TOKENS[ord(m.group()) - 65], short)
                cm = [str(number(box[k:k + 2])) for k in range(0, 12, 2)]
                out.append((pattern, letters, B.english(pattern, name), ",".join(cm[:3]), ",".join(cm[3:]), seen))
    return out


def models(row):
    pattern, letters = row[0], row[1]
    if letters and "*" in pattern:
        return [pattern.replace("*", x) for x in letters]
    return [pattern.replace("*", "")]
