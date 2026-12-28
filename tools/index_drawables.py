# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
r"""Local index of the models of a game archive. READ-ONLY on the game.

    python tools/index_drawables.py <archive.rpf> <output folder> [workers] [ft] [end]

Walks the archive in ranges of 256 MiB, tries to inflate every zlib stream aligned on 16 bytes and keeps the ones
that are a model: a drawable (its inflated start carries a name "xxx.#dr") or, with the word ft, a fragment (name at
the +0xA8 pointer, drawable at the +0x18 pointer; the breakable props are stored this way). A finished range writes
<output>/<archive>.<number>.txt (or <archive>.ft.<number>.txt), one line per model:

    offset name inflated_size complete

Running the command again resumes where it stopped. The word end starts from the end of the archive. Nothing of the
game is copied: only names and offsets. tools/build_studio_meshes.py reads this index.
"""
import os
import re
import sys
import zlib
from concurrent.futures import ProcessPoolExecutor

SLOT = 16
STEP = 256 << 20
WINDOW = 64 << 20
OVER = 8 << 20
HEAD = b"\x78\xda"
CAP = 4 << 20
NAME = re.compile(rb"([a-z0-9_]{3,80})\.#dr\0")
BARE = re.compile(rb"[a-z0-9_]{3,80}")


def fragment(data):
    a, b = int.from_bytes(data[0xA8:0xB0], "little"), int.from_bytes(data[0x18:0x20], "little")
    if a >> 28 != 5 or b >> 28 != 5:
        return None
    at = a & 0x0FFFFFFF
    name = data[at:at + 90].split(b"\0")[0]
    return name if BARE.fullmatch(name) else None


def scan(args):
    path, start, stop, out, ft = args
    found, heads = [], 0
    with open(path, "rb") as f:
        pos = start
        while pos < stop:
            f.seek(pos)
            limit = min(WINDOW, stop - pos)
            buf = f.read(limit + OVER)
            i = buf.find(HEAD)
            while i != -1 and i < limit:
                if (pos + i) % SLOT == 0:
                    d = zlib.decompressobj()
                    try:
                        data = d.decompress(buf[i:i + OVER], CAP)
                    except zlib.error:
                        data = b""
                    if len(data) >= 0x100:
                        heads += 1
                        if ft:
                            name = fragment(data)
                        else:
                            m = NAME.search(data)
                            name = m.group(1) if m else None
                        if name:
                            found.append("%d %s %d %d" % (pos + i, name.decode(), len(data), 1 if d.eof else 0))
                i = buf.find(HEAD, i + 1)
            pos += limit
    tmp = out + ".tmp"
    with open(tmp, "w", encoding="ascii", newline="\n") as f:
        f.write("# streams %d\n" % heads)
        f.write("\n".join(found) + ("\n" if found else ""))
    os.replace(tmp, out)
    return start, heads, len(found)


def main(argv):
    if len(argv) < 3:
        print(__doc__)
        return 2
    path, outdir = argv[1], argv[2]
    words = argv[3:]
    workers = next((int(w) for w in words if w.isdigit()), 6)
    ft = "ft" in words
    os.makedirs(outdir, exist_ok=True)
    stem = os.path.join(outdir, os.path.basename(path))
    size = os.path.getsize(path)
    jobs = []
    for k, a in enumerate(range(0, size, STEP)):
        out = "%s.%s%04d.txt" % (stem, "ft." if ft else "", k)
        if not os.path.exists(out):
            jobs.append((path, a, min(a + STEP, size), out, ft))
    if "end" in words:
        jobs.reverse()
    print("ranges to do: %d of %d" % (len(jobs), (size + STEP - 1) // STEP), flush=True)
    done = 0
    with ProcessPoolExecutor(workers) as pool:
        for a, heads, n in pool.map(scan, jobs):
            done += 1
            if done % 10 == 0 or n:
                print("range %d MiB: %d streams, %d models (%d/%d)" % (a >> 20, heads, n, done, len(jobs)), flush=True)
    print("DONE", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
