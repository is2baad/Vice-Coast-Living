# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Measures what the furniture save really holds, with the real codec (core/vcl_furniture_storage.luau).

Nothing here is an estimate: every figure is the size of a document encoded by the shipped code. First the twelve
furnished homes sold in the game (vcl_listing_*.luau), then synthetic furniture: random positions inside a room, half of the
pieces turned by a multiple of 15 degrees and the others by any angle, model names drawn from the shipped catalog.

Usage:  python tests/interiors_capacity.py            (needs the "lupa" package; no game, no network)
Exit code 1 if a round trip loses or changes an item, or if the twelve homes do not fit together.
"""
import math
import os
import random
import sys

import lupa

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CORE = os.path.join(ROOT, "core")
sys.path.insert(0, os.path.join(ROOT, "tools"))
import catalog_rows  # noqa: E402
BLOCKS = 4          # save names per slot, as Ports.INTERIOR_BLOCKS


def load():
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    os.chdir(CORE)          # Lua reads no accent in a path: the modules are found from their own folder
    lua.execute("package.path = './?.luau;' .. package.path")
    return lua, lua.eval("(require('vcl_furniture_storage'))")


def models():
    names = [m for row in catalog_rows.rows(CORE) for m in catalog_rows.models(row)]
    if len(names) < 6900:
        sys.exit("FAIL the shipped catalog is not read: %d models" % len(names))
    return names


def document(lua, rng, names, properties, items, variety):
    doc = lua.table(props=lua.table())
    for p in range(properties):
        pool = rng.sample(names, min(variety, len(names)))
        its = lua.table()
        for i in range(items):
            its[i + 1] = lua.table(model=rng.choice(pool), x=round(rng.uniform(-9, 9), 2), y=round(rng.uniform(-9, 9), 2),
                                   z=round(rng.uniform(0, 9), 2), h=rng.choice((rng.randrange(24) * math.pi / 12, rng.randrange(3600) * math.pi / 1800)), flags=rng.choice((0, 0, 0, 1)))
        doc.props["property.number%02d" % (p + 1)] = lua.table(frame=1, items=its)
    return doc


def twelve(lua, S, cap):
    """The furnished homes, one after the other in the same save: the size after each."""
    L = lua.eval("(require('vcl_listings'))")
    homes = list(L.list().values())
    print("%-10s %6s %7s %8s %9s" % ("home", "pieces", "models", "alone", "together"))
    doc, pieces, size = lua.table(props=lua.table()), 0, 0
    for n, h in enumerate(homes, 1):
        items = L.pieces(L.packed(h["id"]))
        one = lua.table(frame=1, items=items)
        doc.props["remote.%d" % n] = one
        size = len(S.encode(doc)[0])
        pieces += len(items)
        print("%-10s %6d %7d %8d %9d" % (h["id"], len(items), len({i["model"] for i in items.values()}),
                                         len(S.encode(lua.table(props=lua.table_from({"remote.%d" % n: one})))[0]), size))
        if len(items) != h["pieces"]:
            sys.exit("FAIL %s: %d pieces read, %d announced" % (h["id"], len(items), h["pieces"]))
    print("%d homes, %d pieces: %d of %d bytes (%d %%)" % (len(homes), pieces, size, cap, round(100 * size / cap)))
    print()
    return size <= cap and len(homes) == 12


def main():
    lua, S = load()
    names = models()
    rng = random.Random(20261223)
    cap1, cap = S.capacity(1), S.capacity(BLOCKS)
    print("models in the shipped catalog: %d" % len(names))
    print("usable bytes: %d per 4096-byte block, %d for the %d blocks of one slot" % (cap1, cap, BLOCKS))
    print()
    fit = twelve(lua, S, cap)
    print("%-11s %-6s %-8s %8s %7s %s" % ("properties", "items", "models", "bytes", "blocks", "fits in %d blocks" % BLOCKS))
    bad = 0
    for properties, items, variety in [(1, 0, 1), (1, 1, 1), (1, 10, 8), (1, 25, 15), (1, 50, 25), (1, 100, 40), (1, 250, 60),
                                       (1, 400, 80), (1, 400, 400), (2, 400, 400), (1, 500, 80), (2, 100, 40), (2, 250, 60), (10, 25, 15), (10, 50, 25),
                                       (10, 100, 40), (20, 10, 8), (20, 25, 15), (20, 50, 25)]:
        doc = document(lua, rng, names, properties, items, variety)
        text, total = S.encode(doc)
        if text is None:
            print("%-11d %-6d %-8d refused by the codec: %s" % (properties, items, variety, total))
            continue
        size = len(text.encode("utf-8")) if isinstance(text, str) else len(text)
        back, total2 = S.decode(text)
        count = 0
        if back is not None:
            for pid in back.props:
                count += len(back.props[pid]["items"])
        if back is None or total2 != total or count != properties * items:
            bad += 1
        print("%-11d %-6d %-8d %8d %7d %s" % (properties, items, variety, size, -(-size // cap1) if size else 0,
                                                "yes" if size <= cap else "NO"))
    print()
    # The largest furnished home that fits, found by trying.
    for variety in (20, 60, 150):
        lo, hi = 0, 4000
        while lo < hi:
            mid = (lo + hi + 1) // 2
            text, _ = S.encode(document(lua, rng, names, 1, mid, variety))
            if text is not None and len(text) <= cap:
                lo = mid
            else:
                hi = mid - 1
        print("one property, %3d different models: up to %d items in %d blocks" % (variety, lo, BLOCKS))
    for properties in (2, 5, 10, 20):
        lo, hi = 0, 2000
        while lo < hi:
            mid = (lo + hi + 1) // 2
            text, _ = S.encode(document(lua, rng, names, properties, mid, 30))
            if text is not None and len(text) <= cap:
                lo = mid
            else:
                hi = mid - 1
        print("%2d properties, 30 different models each: up to %d items per property (%d in all)" % (properties, lo, lo * properties))
    print()
    print("round trips with a loss: %d" % bad)
    print("the twelve homes fit together: %s" % ("yes" if fit else "NO"))
    return 1 if bad or not fit else 0


if __name__ == "__main__":
    sys.exit(main())
