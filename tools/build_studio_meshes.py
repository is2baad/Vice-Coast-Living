# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
r"""Builds the real shapes VCL Studio shows for the furniture, from the user's own game files. Read-only on the game.

    python tools/build_studio_meshes.py <index folder> <game archive> [--out studio/models] [--only name,name] [--limit N]

<index folder> holds the text files written by the drawable index (one line per drawable: offset, name, inflated
size, complete flag). For every model of the furniture catalog found in the index, the geometry is read from the
archive (tools/drawable.py), reduced to one grey mesh and written as studio/models/<model>.json:

    { "v": [x, y, z, ...] in millimetres (integers), "i": [a, b, c, ...], "lod": slot }

plus studio/models/index.json listing the models available. These files are game content: they stay on this machine
and are ignored by Git. Without them the Studio falls back to its own simplified volumes.
"""
import glob
import io
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import catalog_rows  # noqa: E402
import drawable as D  # noqa: E402

ROOT = os.path.dirname(HERE)


def catalog_models():
    return {m for row in catalog_rows.rows(os.path.join(ROOT, "core")) for m in catalog_rows.models(row)}


def index(folder, archive):
    found = {}
    stem = os.path.basename(archive)
    for f in glob.glob(os.path.join(folder, stem + ".*.txt")):
        for line in open(f, encoding="ascii", errors="replace"):
            if line.startswith("#"):
                continue
            w = line.split()
            if len(w) >= 4:
                found.setdefault(w[1], []).append(int(w[0]))
    return found


def main(argv):
    if len(argv) < 3:
        print(__doc__)
        return 2
    folder, archive = argv[1], argv[2]
    out = os.path.join(ROOT, "studio", "models")
    only, limit = None, None
    if "--out" in argv: out = argv[argv.index("--out") + 1]
    if "--only" in argv: only = set(argv[argv.index("--only") + 1].split(","))
    if "--limit" in argv: limit = int(argv[argv.index("--limit") + 1])
    os.makedirs(out, exist_ok=True)
    found = index(folder, archive)
    want = sorted(n for n in catalog_models() if n in found and (only is None or n in only))
    if limit:
        want = want[:limit]
    done, failed, reasons = 0, 0, {}
    with open(archive, "rb") as f:
        for name in want:
            target = os.path.join(out, name + ".json")
            if os.path.exists(target):
                done += 1
                continue
            got = None
            why = "no mesh"
            for at in found[name]:
                try:
                    v, p = D.streams(f, at)
                    d = D.read(v, p)
                    if d["name"].split(".")[0] != name:
                        why = "name mismatch"
                        continue
                    got = D.mesh(d)
                    if got:
                        break
                except Exception as e:                      # one unreadable model must not stop the build
                    why = type(e).__name__ + ": " + str(e)[:60]
            if not got or not got[1]:
                failed += 1
                reasons[why] = reasons.get(why, 0) + 1
                continue
            pos, tris, slot, unread = got
            data = {"v": [int(round(c * 1000)) for q in pos for c in q], "i": [k for t in tris for k in t], "lod": slot}
            with open(target, "w", encoding="ascii", newline="\n") as o:
                json.dump(data, o, separators=(",", ":"))
            done += 1
    names = sorted(os.path.basename(x)[:-5] for x in glob.glob(os.path.join(out, "*.json")) if not x.endswith("index.json"))
    with open(os.path.join(out, "index.json"), "w", encoding="ascii", newline="\n") as o:
        json.dump({"version": 1, "models": names}, o, separators=(",", ":"))
    print("catalog models in the index: %d | written or already there: %d | unreadable: %d | listed: %d" % (len(want), done, failed, len(names)))
    for why, n in sorted(reasons.items(), key=lambda x: -x[1])[:8]:
        print("  %5d  %s" % (n, why))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
