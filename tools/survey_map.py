# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-FileCopyrightText: 2026 OpenRage contributors
# SPDX-License-Identifier: GPL-3.0-or-later AND MIT
r"""Survey of the map files of a game archive: interiors, and everything the map places. READ-ONLY on the game.

    python tools/survey_map.py <levels.rpf> <output folder> [workers] [--range <first byte> <end byte>]

Writes the two lists that tools/build_site_views.py (and tools/build_skyline.py, for the second) read, one JSON
record per line:

    <output>/sites-mlo-levels.jsonl
        {"t":"instance"}   an interior placed on the map: position, rotation (quaternion as stored), scale, model
        {"t":"mlo"}        an interior model: box, rooms, portals, and "ents", the pieces it places in its own frame:
                           [model word (64 bits), model name hash (32 bits), x, y, z, qx, qy, qz, qw]
    <output>/sites-entites-levels.jsonl
        {"t":"ents"}       a map file: "e" is everything it places, [type, model word, model name hash, x, y, z]

"levels" is the name of the archive. "offset" is where the map file starts in the archive; "entites" is a number of
pieces and "illisibles" how many of them could not be read ("entite" is a rank). These key names are the file
format: the tools above and existing lists use them.

What is read: the archive is walked in ranges of 256 MiB, looking for zlib streams stored in clear on a multiple of
16 bytes. The ones that start a resource with a block table are inflated, and only map files (CMapData) and interior
models (CMapTypes / CMloArchetypeDef) are kept. The archive's own table is encrypted and is never read; nothing is
decrypted and no key is used, so what is stored any other way is not seen.

Each finished range is kept in <output>/survey-parts: running the same command again resumes where it stopped. A part
belongs to one size and date of the archive, so a game update starts a new survey. The two lists are written once
every range is done; survey-parts can then be deleted. With --range only that part of the archive is surveyed and the
lists hold nothing else: use another output folder for a trial.

The lists are game data computed from the user's own copy of the game: they stay on this machine and must not be
published or committed. Nothing is written to the game, and the tool refuses an output folder next to the archive.
"""
import json
import os
import struct
import sys
import zlib
from concurrent.futures import ProcessPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import drawable as D  # noqa: E402
import mapdata as M  # noqa: E402

FORMAT = 1                # of the parts: change it when a record changes, so that old parts are not reused
STEP = 256 << 20
WINDOW = 64 << 20
PROBE = 512               # stored bytes that are enough to inflate the first 0x18 of a resource
C_MAP_TYPES = {M.joaat("CMapTypes"), M.joaat("CMapTypes", False)}
C_MLO_ARCHETYPE = {M.joaat("CMloArchetypeDef"), M.joaat("CMloArchetypeDef", False)}
COUNTS = ("streams", "resources", "unreadable", "map_files", "map_files_incomplete", "type_files",
          "type_files_incomplete", "interiors", "interiors_placed", "entities")


def rounded(b, at, digits=4, fmt="<3f"):
    return [round(x, digits) for x in struct.unpack_from(fmt, b, at)]


# --- arrays of a resource: a block pointer, a count and a capacity ---

def array(blocks, b, at):
    """(bytes from the first element on, count) of the array described at `at`; (None, count) when it is not there."""
    raw, count, cap = struct.unpack_from("<QHH", b, at)
    if count == 0 or count > cap:
        return None, 0
    got = M._target(blocks, raw)
    return (got[1] if got else None), count


def pointers(blocks, b, at):
    """The (kind, bytes) each pointer of an array leads to; None for the ones that lead nowhere."""
    data, count = array(blocks, b, at)
    if data is None:
        return []
    count = min(count, len(data) // 8)
    return [M._target(blocks, raw) for raw in struct.unpack_from("<%dQ" % count, data, 0)]


def records(blocks, b, at, size):
    data, count = array(blocks, b, at)
    if data is None or len(data) < count * size:
        return []
    return [data[i * size:(i + 1) * size] for i in range(count)]


def numbers(blocks, b, at):
    data, count = array(blocks, b, at)
    if data is None or len(data) < 4 * count:
        return []
    return list(struct.unpack_from("<%dI" % count, data, 0))


# --- the records written ---

def instance(e, at, rank):
    return {
        "t": "instance", "offset": at, "entite": rank,
        "archetype_word": "0x%016X" % D.u64(e, 0x20), "archetype_name": "0x%08X" % D.u32(e, 0x44),
        "position": rounded(e, 0x38), "rotation": rounded(e, 0x10, 6, "<4f"),
        "scale_xy": rounded(e, 0x54, 5, "<f")[0], "scale_z": rounded(e, 0x58, 5, "<f")[0],
        "group_id": D.u32(e, 0x90), "floor_id": D.u32(e, 0x94),
        "num_exit_portals": D.u32(e, 0xB0), "flags": D.u32(e, 0xB4),
    }


def placed(entities, at):
    """The "ents" record of a map file, or None when it places nothing."""
    rows = []
    for t in entities:
        if not t or len(t[1]) < 0x60:
            continue
        x, y, z = struct.unpack_from("<3f", t[1], 0x38)
        if abs(x) < 20000 and abs(y) < 20000 and abs(z) < 5000:
            rows.append(["%08X" % t[0], "%016X" % D.u64(t[1], 0x20), "%08X" % D.u32(t[1], 0x44),
                         round(x, 2), round(y, 2), round(z, 2)])
    return {"t": "ents", "offset": at, "e": rows} if rows else None


def piece(t):
    if not t or len(t[1]) < 0x60:
        return None
    e = t[1]
    return ["%016X" % D.u64(e, 0x20), "%08X" % D.u32(e, 0x44)] + rounded(e, 0x38) + rounded(e, 0x10, 5, "<4f")


def interior(blocks, a, at, rank):
    rooms = [{
        "name": D.u32(r, 0), "bb_min": rounded(r, 0x10), "bb_max": rounded(r, 0x20), "flags": D.u32(r, 0x3C),
        "portal_count": D.u32(r, 0x40), "floor_id": struct.unpack_from("<i", r, 0x44)[0],
        "ents": numbers(blocks, r, 0x50),
    } for r in records(blocks, a, 0xD0, 0x70)]
    portals = [{
        "room_from": D.u32(p, 0x08), "room_to": D.u32(p, 0x0C), "flags": D.u32(p, 0x10),
        "corners": [rounded(c, 0) for c in records(blocks, p, 0x38, 16)], "ents": numbers(blocks, p, 0x48),
    } for p in records(blocks, a, 0xE0, 0x58)]
    pieces = [piece(t) for t in pointers(blocks, a, 0xC0)]
    return {
        "t": "mlo", "offset": at, "archetype": rank,
        "name_word": "0x%016X" % D.u64(a, 0x08), "name": "0x%08X" % D.u32(a, 0x78),
        "bb_min": rounded(a, 0x40), "bb_max": rounded(a, 0x4C), "mlo_flags": D.u32(a, 0xB8),
        "entites": len(pieces), "illisibles": pieces.count(None), "rooms": rooms, "portals": portals, "ents": pieces,
    }


def read(f, at, count):
    """The records of the resource at `at`: none unless it is a map file or a file of interior models."""
    got = M.resource(f, at)
    md = M.blocks_of(memoryview(got[0]), memoryview(got[1])) if got else None      # views: slices are not copies
    if not md or md[1][md[0] - 1][1] is None:
        count["unreadable"] += 1
        return []
    blocks = md[1]
    kind, root = blocks[md[0] - 1]
    incomplete = not got[2] or any(b[1] is None for b in blocks)
    out = []
    if kind in M.C_MAP_DATA and len(root) >= 0x460:
        entities = pointers(blocks, root, 0xD0)
        out = [instance(t[1], at, k) for k, t in enumerate(entities)
               if t and t[0] in M.C_MLO_INSTANCE and len(t[1]) >= 0xB8]
        count["interiors_placed"] += len(out)
        rec = placed(entities, at)
        if rec:
            count["entities"] += len(rec["e"])
            out.append(rec)
        count["map_files"] += 1
        count["map_files_incomplete"] += incomplete
    elif kind in C_MAP_TYPES:
        out = [interior(blocks, t[1], at, k) for k, t in enumerate(pointers(blocks, root, 0x18))
               if t and t[0] in C_MLO_ARCHETYPE and len(t[1]) >= 0x110]
        count["interiors"] += len(out)
        count["type_files"] += 1
        count["type_files_incomplete"] += incomplete
    return out


# --- the walk ---

def resources(f, start, stop, count):
    """Offsets of the zlib streams of a range whose content starts a resource with a block table."""
    for pos in range(start, stop, WINDOW):
        limit = min(WINDOW, stop - pos)
        f.seek(pos)
        buf = f.read(limit + PROBE)
        i = buf.find(D.HEAD)
        while i != -1 and i < limit:
            if (pos + i) % D.SLOT == 0:
                count["streams"] += 1
                try:
                    first = zlib.decompressobj().decompress(buf[i:i + PROBE], 0x18)
                except zlib.error:
                    first = b""
                if first[0x10:0x14] == b"0DRP":
                    count["resources"] += 1
                    yield pos + i
            i = buf.find(D.HEAD, i + 1)


def scan(job):
    """Surveys one range and writes its part: the counts on the first line, then the records."""
    path, start, stop, part = job
    count = dict.fromkeys(COUNTS, 0)
    lines = []
    with open(path, "rb") as f, open(path, "rb") as g:
        for at in resources(f, start, stop, count):
            try:
                found = read(g, at, count)
            except (struct.error, IndexError, TypeError):
                count["unreadable"] += 1
                continue
            for rec in found:
                rec["archive"] = os.path.basename(path)
                lines.append(json.dumps(rec, separators=(",", ":")))
    with open(part + ".tmp", "w", encoding="ascii", newline="\n") as w:
        w.write("\n".join([json.dumps(count)] + lines) + "\n")
    os.replace(part + ".tmp", part)
    return start


def join(parts, interiors, entities):
    """Writes the two lists from the parts, in the order of the archive. Returns the total counts."""
    total = dict.fromkeys(COUNTS, 0)
    with open(interiors + ".tmp", "w", encoding="ascii", newline="\n") as a, \
            open(entities + ".tmp", "w", encoding="ascii", newline="\n") as b:
        for part in parts:
            with open(part, encoding="ascii") as f:
                for k, n in json.loads(next(f)).items():
                    total[k] += n
                for line in f:
                    (b if line.startswith('{"t":"ents"') else a).write(line)
    os.replace(interiors + ".tmp", interiors)
    os.replace(entities + ".tmp", entities)
    return total


def main(argv):
    words, start, stop = argv[1:], 0, None
    try:
        if "--range" in words:
            k = words.index("--range")
            start, stop = int(words[k + 1]), int(words[k + 2])
            del words[k:k + 3]
        path, outdir = words[:2]
        workers = min(max(int(words[2]), 1), 60) if len(words) > 2 else 6      # Windows allows 61 at most
    except (ValueError, IndexError):
        print(__doc__)
        return 2
    if not os.path.isfile(path):
        print("no such archive: " + path)
        return 2
    game = os.path.normcase(os.path.realpath(os.path.dirname(os.path.abspath(path))))
    if (os.path.normcase(os.path.realpath(outdir)) + os.sep).startswith(game.rstrip(os.sep) + os.sep):
        print("the output folder must be outside the game's folder")
        return 2
    info = os.stat(path)
    stop = info.st_size if stop is None else min(stop, info.st_size)
    start = max(0, start - start % D.SLOT)
    if start >= stop:
        print("empty range")
        return 2
    folder = os.path.join(outdir, "survey-parts")
    os.makedirs(folder, exist_ok=True)
    stem = os.path.splitext(os.path.basename(path))[0]
    parts, jobs = [], []
    a = start
    while a < stop:
        b = min((a // STEP + 1) * STEP, stop)
        part = os.path.join(folder, "%s-%d-%d-v%d-%012d-%012d.jsonl" % (
            stem, info.st_size, int(info.st_mtime), FORMAT, a, b))
        parts.append(part)
        if not os.path.exists(part):
            jobs.append((path, a, b, part))
        a = b
    print("ranges to do: %d of %d" % (len(jobs), len(parts)), flush=True)
    if jobs:
        with ProcessPoolExecutor(workers) as pool:
            for done, at in enumerate(pool.map(scan, jobs), 1):
                print("range at %d MiB done (%d/%d)" % (at >> 20, done, len(jobs)), flush=True)
    total = join(parts, os.path.join(outdir, "sites-mlo-%s.jsonl" % stem),
                 os.path.join(outdir, "sites-entites-%s.jsonl" % stem))
    for k in COUNTS:
        print("%-22s %d" % (k.replace("_", " "), total[k]))
    if start > 0 or stop < info.st_size:
        print("PARTIAL: bytes %d to %d only" % (start, stop))
    print("DONE", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
