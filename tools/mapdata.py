# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-FileCopyrightText: 2026 OpenRage contributors
# SPDX-License-Identifier: GPL-3.0-or-later AND MIT
"""Reads the placements of one map file (CMapData) of a local game archive, at a known offset. Read-only.

A map file is a resource stored as consecutive zlib streams aligned on 16 bytes: its first stream starts with a
block table ("0DRP" at +0x10), the root block is the CMapData and its array at +0xD0 points to the entities placed
by the map. Only the fields this project needs are read: model name, position, rotation, scale. Layout taken from
reading OpenRage (commit 5f5c0d5) and from this project's own survey of the archive, which
found the offsets used here by scanning the archive; the archive's own (encrypted) table is never read.

Nothing here writes to the game.
"""
import struct

import drawable as D

LIMIT = 96 << 20


def joaat(text, fold=True):
    h = 0
    for c in (text.lower() if fold else text).encode("latin-1"):
        h = (h + c) & 0xFFFFFFFF
        h = (h + (h << 10)) & 0xFFFFFFFF
        h ^= h >> 6
    h = (h + (h << 3)) & 0xFFFFFFFF
    h ^= h >> 11
    return (h + (h << 15)) & 0xFFFFFFFF


C_MAP_DATA = {joaat("CMapData"), joaat("CMapData", False)}
C_MLO_INSTANCE = {joaat("CMloInstanceDef"), joaat("CMloInstanceDef", False)}


def resource(f, at):
    """(virtual bytes, physical bytes, complete) of the resource whose first stream is at `at`, or None."""
    first = D.inflate(f, at, LIMIT)
    if not first:
        return None
    data, stored = first
    if len(data) < 0x50 or data[0x10:0x14] != b"0DRP":
        return None
    map_ptr = struct.unpack_from("<Q", data, 8)[0]
    if map_ptr >> 28 != 5:
        return None
    blocks, end, map_at = [data], at + stored, map_ptr & 0x0FFFFFFF

    def more():
        nonlocal end
        nxt = (end + D.SLOT - 1) // D.SLOT * D.SLOT
        f.seek(nxt)
        if f.read(2) != D.HEAD:
            return False
        got = D.inflate(f, nxt, LIMIT)
        if not got:
            return False
        blocks.append(got[0])
        end = nxt + got[1]
        return True

    if map_at + 16 > len(data) and not more():
        return None
    seen = b"".join(blocks)
    if map_at + 16 > len(seen):
        return None
    m = seen[map_at:map_at + 16]
    v, p = m[8], m[9]
    if any(m[:8]) or any(m[10:]) or not 1 <= v <= 2 or p > 2:
        return None
    while len(blocks) < v + p:
        if not more():
            break
    return b"".join(blocks[:v]), b"".join(blocks[v:]), len(blocks) == v + p


def _section(virtual, physical, ptr, size):
    part = virtual if ptr >> 28 == 5 else physical if ptr >> 28 == 6 else None
    if part is None:
        return None
    off = ptr & 0x0FFFFFFF
    return part[off:off + size] if off + size <= len(part) else None


def blocks_of(virtual, physical):
    """(root number, [(kind hash, bytes or None), ...]) of a resource, or None."""
    root_id = struct.unpack_from("<I", virtual, 0x20)[0]
    block_ptr = struct.unpack_from("<Q", virtual, 0x38)[0]
    count = struct.unpack_from("<H", virtual, 0x4C)[0]
    table = _section(virtual, physical, block_ptr, count * 16)
    if table is None or not 1 <= root_id <= count:
        return None
    out = []
    for i in range(count):
        kind, size, addr = struct.unpack_from("<IIQ", table, i * 16)
        out.append((kind, _section(virtual, physical, addr, size) if size else b""))
    return root_id, out


def _target(blocks, raw):
    if raw & 0xFFF == 0 or (raw >> 12) & 0xFF:
        return None
    i = (raw & 0xFFF) - 1
    if i >= len(blocks) or blocks[i][1] is None:
        return None
    return blocks[i][0], blocks[i][1][raw >> 20:]


def entities(f, at):
    """The entities a map file places: a list of dicts, or None when `at` is not a readable CMapData.

        { name: 32-bit model name hash, pos: (x, y, z), quat: (x, y, z, w) as stored, sxy, sz: scale,
          interior: True for an interior instance (its pieces are not in this file) }
    """
    got = resource(f, at)
    if not got:
        return None
    md = blocks_of(got[0], got[1])
    if not md:
        return None
    root_id, blocks = md
    kind, root = blocks[root_id - 1]
    if kind not in C_MAP_DATA or root is None or len(root) < 0x460:
        return None
    raw, count, cap = struct.unpack_from("<QHH", root, 0xD0)
    if count == 0 or count > cap:
        return []
    table = _target(blocks, raw)
    if not table:
        return []
    out = []
    for i in range(count):
        if 8 * i + 8 > len(table[1]):
            break
        t = _target(blocks, struct.unpack_from("<Q", table[1], 8 * i)[0])
        if not t or len(t[1]) < 0x60:
            continue
        e = t[1]
        out.append({
            "name": struct.unpack_from("<I", e, 0x44)[0],
            "pos": struct.unpack_from("<3f", e, 0x38),
            "quat": struct.unpack_from("<4f", e, 0x10),
            "sxy": struct.unpack_from("<f", e, 0x54)[0],
            "sz": struct.unpack_from("<f", e, 0x58)[0],
            "interior": t[0] in C_MLO_INSTANCE,
        })
    return out
