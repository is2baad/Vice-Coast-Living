# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-FileCopyrightText: 2026 OpenRage contributors
# SPDX-License-Identifier: GPL-3.0-or-later AND MIT
"""Reads the geometry of a GTA VI drawable (#dr) straight from a local game archive. Read-only.

A drawable is stored as consecutive zlib streams: the "virtual" one (structures, name) and the "physical" ones
(vertex and index buffers). Breakable props are fragments (#ft): same streams, with the drawable at the pointer
found at +0x18 of the virtual stream instead of at its start. Layout taken from reading OpenRage (headerless/drawable.rs, streams.rs) and checked on
models this project has seen in the game.

A large model (a building shell, a ground tile) has its virtual data stored as TWO streams: whole pages of 64 KiB,
then the rest. A name index finds the stream that holds the name, which may be either: `streams` then looks for
the other half, just before (the tower of The Borough: 393,216 + 4,208 bytes, name in the second) or just after
(65,536 + 2,704 bytes, name in the first). Either way the physical data follows the second half, and its length is
exactly what the model's buffers ask for.

Nothing here writes to the game, and the geometry read must stay on the user's machine: it is game content and is
never committed (studio/models/ is ignored by Git).
"""
import struct
import zlib

HEAD = b"\x78\xda"
SLOT = 16


def u16(b, a): return struct.unpack_from("<H", b, a)[0]
def u32(b, a): return struct.unpack_from("<I", b, a)[0]
def u64(b, a): return struct.unpack_from("<Q", b, a)[0]
def f3(b, a): return list(struct.unpack_from("<3f", b, a))


class Unreadable(Exception):
    pass


def inflate(f, at, cap):
    """One zlib stream at `at`: (bytes, stored length), or None."""
    d = zlib.decompressobj()
    out, used, total = [], 0, 0
    f.seek(at)
    while True:
        chunk = f.read(1 << 20)
        if not chunk:
            return None
        try:
            piece = d.decompress(chunk)
        except zlib.error:
            return None
        total += len(piece)
        if total > cap:
            return None
        out.append(piece)
        if d.eof:
            return b"".join(out), used + len(chunk) - len(d.unused_data)
        used += len(chunk)


def base_of(v):
    """Where the drawable starts in a virtual stream: 0 for a drawable file, the +0x18 pointer for a fragment."""
    at = vptr(v, 0xA8)
    name = v[at:at + 96].split(b"\0")[0] if at is not None else b""
    if name.endswith(b".#dr"):
        return 0
    inner = vptr(v, 0x18)
    if inner is None:
        raise Unreadable("neither a drawable nor a fragment")
    return inner


def extent(v, base=0):
    """How many bytes of physical data the drawable points to (end of its furthest vertex or index buffer)."""
    need = 0
    for slot in range(4):
        lv = vptr(v, base + 0x50 + 8 * slot)
        if lv is None:
            continue
        models = vptr(v, lv)
        for i in range(u16(v, lv + 8)):
            m = vptr(v, models + 8 * i)
            geos = vptr(v, m + 0x08)
            for j in range(u16(v, m + 0x10)):
                g = vptr(v, geos + 8 * j)
                vb = vptr(v, g + 0x08)
                need = max(need, pptr(v, vb + 0x18) + u32(v, vb + 8) * u16(v, vb + 0xC))
                ib = vptr(v, vptr(v, g + 0x40))
                need = max(need, pptr(v, ib + 0x18) + u32(v, ib + 8) * u16(v, ib + 0xC))
    return need


def head_before(f, at, cap=64 << 20, back=16 << 20):
    """The stream stored just before `at` when it is made of whole pages of 64 KiB (the first half of a large
    model's virtual data), or None."""
    start = max(0, at - back)
    start -= start % SLOT
    f.seek(start)
    buf = f.read(at - start)
    i = buf.rfind(HEAD)
    while i != -1:
        if (start + i) % SLOT == 0:
            got = inflate(f, start + i, cap)
            if got and (start + i + got[1] + SLOT - 1) // SLOT * SLOT == at:
                return got[0] if got[0] and len(got[0]) % 0x10000 == 0 else None
        i = buf.rfind(HEAD, 0, i)
    return None


def streams(f, at, cap=64 << 20):
    """The virtual stream at `at` and its physical data. The physical data may be stored as several consecutive
    streams (a full page, then the rest): they are read one after the other until every buffer the drawable
    points to is covered."""
    first = inflate(f, at, cap)
    if not first:
        raise Unreadable("no stream at %d" % at)
    v = first[0]
    nxt = (at + first[1] + SLOT - 1) // SLOT * SLOT
    try:
        need = extent(v, base_of(v))
    except (Unreadable, struct.error, IndexError, TypeError):
        need = None
        if len(v) % 0x10000 == 0:                      # `at` may be the first half of the virtual data
            f.seek(nxt)
            rest = inflate(f, nxt, cap) if f.read(2) == HEAD else None
            if rest:
                try:
                    need = extent(v + rest[0], base_of(v + rest[0]))
                    v = v + rest[0]
                    nxt = (nxt + rest[1] + SLOT - 1) // SLOT * SLOT
                except (Unreadable, struct.error, IndexError, TypeError):
                    need = None
        if need is None:                               # or the second half
            head = head_before(f, at, cap)
            if head is None:
                raise Unreadable("structure not understood at %d" % at)
            v = head + v
            try:
                need = extent(v, base_of(v))
            except (Unreadable, struct.error, IndexError, TypeError):
                raise Unreadable("structure not understood at %d" % at)
    parts, total = [], 0
    while total < need and len(parts) < 64:
        f.seek(nxt)
        if f.read(2) != HEAD:
            break
        got = inflate(f, nxt, cap)
        if not got:
            break
        parts.append(got[0])
        total += len(got[0])
        nxt = (nxt + got[1] + SLOT - 1) // SLOT * SLOT
    if total < need:
        raise Unreadable("physical data incomplete after %d (%d of %d bytes)" % (at, total, need))
    return v, b"".join(parts)


def vptr(v, a):
    w = u64(v, a)
    if w == 0:
        return None
    if w >> 32 != 0 or (w & 0xFFFFFFFF) >> 28 != 5:
        raise Unreadable("not a virtual pointer at %#x" % a)
    return w & 0x0FFFFFFF


def pptr(v, a):
    w = u64(v, a)
    if w >> 32 != 0 or (w & 0xFFFFFFFF) >> 28 != 6:
        raise Unreadable("not a physical pointer at %#x" % a)
    return w & 0x0FFFFFFF


def _geometry(v, p, g):
    vb = vptr(v, g + 0x08)
    vcount_obj, vstride = u32(v, vb + 8), u16(v, vb + 0xC)
    vat = pptr(v, vb + 0x18)
    decl = vptr(v, vb + 0x40)
    packed = u64(v, decl + 0x138)
    count = packed >> 10
    chans = [(k, u32(v, decl + 4 * k), v[decl + 0xD0 + k], v[decl + 0x104 + k]) for k in range(52) if v[decl + 0x104 + k]]
    vdata = p[vat:vat + vcount_obj * vstride]
    ib = vptr(v, vptr(v, g + 0x40))
    icount, istride = u32(v, ib + 8), u16(v, ib + 0xC)
    iat = pptr(v, ib + 0x18)
    idata = p[iat:iat + icount * istride]
    mcount = u32(idata, 0) & 0xFFFF
    t = u32(idata, 4)
    starts, wrap = [], [0, 0]
    for q in range(mcount):
        w = u32(idata, 4 * (3 + 4 * q + 1))
        e, tr = w & 0xFFFF, w >> 16
        if starts:
            if e + wrap[0] < starts[-1][0]: wrap[0] += 1 << 16
            if tr + wrap[1] < starts[-1][1]: wrap[1] += 1 << 16
        starts.append((e + wrap[0], tr + wrap[1]))
    list_at = 4 * (3 + 4 * mcount + t)
    tris, k = [], 0
    for q in range(t):
        while k + 1 < mcount and q >= starts[k + 1][1]:
            k += 1
        x = u32(idata, 4 * (3 + 4 * mcount + q))
        if x >> 21 != k & 0x7FF:
            raise Unreadable("meshlet number mismatch")
        tris.append([u16(idata, list_at + 2 * (starts[k][0] + ((x >> (7 * c)) & 0x7F))) for c in range(3)])
    c0 = [c for c in chans if c[0] == 0]
    if not c0:
        raise Unreadable("no position channel")
    c0 = c0[0]
    pos = []
    if c0[3] == 0x10 and c0[2] == 8:                      # three lanes of 24 / 24 / 16 bits on a grid
        origin, axisw, step = f3(vdata, 0x60), u32(vdata, 0x6C), f3(vdata, 0x70)
        axes = {0: [2, 1, 0], 1: [2, 0, 1], 2: [0, 1, 2]}.get(axisw)
        if axes is None:
            raise Unreadable("unknown axis word %d" % axisw)
        for q in range(count):
            lo, hi = struct.unpack_from("<II", vdata, c0[1] + 8 * q)
            lanes = [lo >> 8, ((hi & 0xFFFF) << 8) | (lo & 0xFF), hi >> 16]
            pt = [0.0, 0.0, 0.0]
            for l, ax in enumerate(axes):
                pt[ax] = origin[l] + lanes[l] * step[l]
            pos.append(pt)
    elif c0[3] == 6 and c0[2] == 12:                      # three floats
        pos = [f3(vdata, c0[1] + 12 * q) for q in range(count)]
    else:
        raise Unreadable("position format %#x/%d not handled" % (c0[3], c0[2]))
    return pos, tris


def read(v, p, base=None):
    """{ name, min, max, levels = { slot: [ (positions, triangles), ... ] } }; slot 0 is the most detailed."""
    if base is None:
        base = base_of(v)
    at = vptr(v, 0xA8)                                    # the file's own name (the inner drawable of a fragment may carry another)
    out = {"name": v[at:at + 96].split(b"\0")[0].decode("latin-1") if at is not None else "", "min": f3(v, base + 0x30),
           "max": f3(v, base + 0x40), "levels": {}}
    for slot in range(4):
        lv = vptr(v, base + 0x50 + 8 * slot)
        if lv is None:
            continue
        models = vptr(v, lv)
        geoms = []
        for i in range(u16(v, lv + 8)):
            m = vptr(v, models + 8 * i)
            geos = vptr(v, m + 0x08)
            for j in range(u16(v, m + 0x10)):
                try:
                    geoms.append(_geometry(v, p, vptr(v, geos + 8 * j)))
                except (Unreadable, struct.error, IndexError, TypeError):
                    geoms.append(None)
        out["levels"][slot] = geoms
    return out


def mesh(d, budget=3000):
    """One merged triangle mesh for a viewer: the most detailed level that fits the triangle budget, else the
    lightest one. Returns (positions, triangles, slot, unread geometries) or None when nothing could be read."""
    best = None
    for slot in sorted(d["levels"]):
        geoms = d["levels"][slot]
        good = [g for g in geoms if g and g[0] and g[1]]
        if not good:
            continue
        n = sum(len(g[1]) for g in good)
        cand = (slot, good, len(geoms) - len(good), n)
        if n <= budget:
            best = cand
            break
        if best is None or n < best[3]:
            best = cand
    if best is None:
        return None
    slot, good, unread, _ = best
    pos, tris = [], []
    for gp, gt in good:
        base = len(pos)
        pos.extend(gp)
        tris.extend([[a + base, b + base, c + base] for a, b, c in gt if max(a, b, c) < len(gp)])
    return pos, tris, slot, unread
