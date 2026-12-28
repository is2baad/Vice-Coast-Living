# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""The pure part of the site viewer's generator, on shapes made by hand:  python tests/site_views.py

Nothing of the game is read here. Checked: the site frame, placements and their rotations, the cut to the region
shown, the file format, the report computed from the geometry (floor, hole, what stands in the volume, corridor,
ceiling, walls), the reading of a model stored in two halves, and the name hash.
"""
import io
import json
import math
import os
import sys
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import drawable as D  # noqa: E402
import mapdata as M  # noqa: E402
import siteview as S  # noqa: E402

passed = 0


def test(fn):
    global passed
    fn()
    passed += 1


def near(a, b, tol=1e-9):
    assert abs(a - b) <= tol, "%r is not near %r" % (a, b)


# The Borough's own numbers (core/vcl_buildings.luau), and a site made up for the report.
BOROUGH = {"geo": {"ux": -0.64279, "uy": 0.76604, "floor": 116.5, "depth": 5.47, "hall": 1.81, "height": 3.15},
           "doors": [{"n": 1, "x": -862.258, "y": -1558.220, "lo": -14.35, "hi": 0.68, "at": 0},
                     {"n": 2, "x": -866.854, "y": -1562.077, "lo": -8.35, "hi": 6.68, "at": -6}]}
SITE = {"geo": {"ux": 0.0, "uy": 1.0, "floor": 10.0, "depth": 5.0, "hall": 1.0, "height": 3.0},
        "doors": [{"n": 1, "x": 100.0, "y": 200.0, "lo": -4.0, "hi": 4.0, "at": 0}]}


def quad(x0, y0, x1, y1, z):
    return [(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], [[0, 1, 2], [0, 2, 3]]


def wall_y(x0, x1, y, z0, z1):
    return [(x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1)], [[0, 1, 2], [0, 2, 3]]


def crate(x0, y0, z0, x1, y1, z1):
    pts = [(x, y, z) for z in (z0, z1) for y in (y0, y1) for x in (x0, x1)]
    return pts, [[0, 1, 3], [0, 3, 2], [4, 6, 7], [4, 7, 5], [0, 4, 5], [0, 5, 1], [2, 3, 7], [2, 7, 6], [0, 2, 6], [0, 6, 4], [1, 5, 7], [1, 7, 3]]


@test
def frame_of_the_borough():
    f = S.frame(BOROUGH)
    assert S.to_site(f, -862.258, -1558.220, 116.5) == (0.0, 0.0, 0.0)
    x, y, z = S.to_site(f, -866.854, -1562.077, 117.5)          # door 2: six metres to the left, same wall
    near(x, -6.0, 0.005), near(y, 0.0, 0.005), near(z, 1.0)
    ux, uy = f[3], f[4]
    near(math.hypot(ux, uy), 1.0)
    x, y, _ = S.to_site(f, f[0] + ux, f[1] + uy, f[2])            # along the axis: into the volume
    near(x, 0.0), near(y, 1.0)
    for p in ((0, 0, 0), (-14.35, 5.47, 3.15), (0.68, -1.81, -4.5)):
        w = S.to_world(f, *p)
        for a, b in zip(S.to_site(f, *w), p):
            near(a, b)
    # the same transform as a matrix, as the generator applies it to every point of a model
    m = S.site_matrix(f)
    for a, b in zip(S.apply(m, (-866.854, -1562.077, 117.5)), S.to_site(f, -866.854, -1562.077, 117.5)):
        near(a, b)
    assert S.volume(BOROUGH) == (-14.35, 0.0, 0.0, 0.68, 5.47, 3.15)
    r = S.region(BOROUGH)
    assert r == (-29.35, -15.0, -4.5, 15.68, 20.47, 7.65)


@test
def placements_and_rotations():
    s = math.sqrt(0.5)
    turn = (0.0, 0.0, s, s)                                       # a quarter turn to the left, seen from above
    p = S.apply(S.placement((10.0, 20.0, 30.0), turn), (1.0, 0.0, 0.0))
    near(p[0], 10.0), near(p[1], 21.0), near(p[2], 30.0)
    p = S.apply(S.placement((10.0, 20.0, 30.0), S.conj(turn)), (1.0, 0.0, 0.0))
    near(p[0], 10.0), near(p[1], 19.0)
    # The Borough's corridor door 1, as the interior stores it: at (0.30, -6.65) with this quarter turn, a leaf
    # 1.1 m wide from its hinge. Its frame is centred on (0.30, -7.20) and 1.22 m wide: the leaf fills the frame
    # only when the stored rotation is taken as its inverse. This is how the generator reads every placed object.
    leaf_end = S.apply(S.placement((0.30, -6.65, 0.0), S.conj(turn)), (1.1, 0.0, 0.0))
    near(leaf_end[0], 0.30), near(leaf_end[1], -7.75)
    assert -7.20 - 0.61 <= leaf_end[1] <= -7.20 + 0.61
    wrong = S.apply(S.placement((0.30, -6.65, 0.0), turn), (1.1, 0.0, 0.0))
    assert not -7.20 - 0.61 <= wrong[1] <= -7.20 + 0.61
    # scale, and an object inside an interior inside the world
    p = S.apply(S.placement((0.0, 0.0, 0.0), (0, 0, 0, 1), 2.0, 3.0), (1.0, 1.0, 1.0))
    assert p == (2.0, 2.0, 3.0)
    both = S.compose(S.placement((100.0, 0.0, 0.0), turn), S.placement((1.0, 0.0, 0.0), (0, 0, 0, 1)))
    p = S.apply(both, (0.0, 0.0, 0.0))
    near(p[0], 100.0), near(p[1], 1.0)
    box = S.box_of(S.placement((5.0, 5.0, 0.0), turn), (-1.0, -2.0, 0.0), (1.0, 2.0, 3.0))
    for a, b in zip(box, (3.0, 4.0, 0.0, 7.0, 6.0, 3.0)):
        near(a, b)
    assert S.boxes_meet((0, 0, 0, 1, 1, 1), (1, 1, 1, 2, 2, 2)) and not S.boxes_meet((0, 0, 0, 1, 1, 1), (1.01, 0, 0, 2, 1, 1))


@test
def cut_keeps_what_touches_the_region():
    pts = [(0, 0, 0), (1, 0, 0), (0, 1, 0), (50, 50, 0), (51, 50, 0), (50, 51, 0), (9, 9, 0), (11, 9, 0), (9, 11, 0)]
    tris = [[0, 1, 2], [3, 4, 5], [6, 7, 8]]
    kept, out = S.cut(pts, tris, (-10, -10, -1, 10, 10, 1))
    assert out == [[0, 1, 2], [3, 4, 5]]                          # the far one is gone, the one across the edge is kept whole
    assert kept == [(0, 0, 0), (1, 0, 0), (0, 1, 0), (9, 9, 0), (11, 9, 0), (9, 11, 0)]
    assert S.cut(pts, tris, (-10, -10, 2, 10, 10, 3)) == ([], [])


@test
def file_format():
    pts, tris = crate(-2.0, 1.0, 0.0, -1.0, 2.0, 1.004)
    piece = S.pack_piece("crate", "interior", pts, tris, {"lod": 0})
    assert piece["v"][:3] == [-200, 100, 0] and max(piece["v"]) == 200 and piece["lod"] == 0
    back, back_tris = S.unpack_piece(piece)
    assert back_tris == tris
    for a, b in zip(back, pts):
        for u, v in zip(a, b):
            near(u, v, 0.0051)                                    # centimetres
    data = {"format": S.FORMAT, "version": S.VERSION, "id": "x", "frame": {}, "volume": {}, "doors": [], "pieces": [piece], "report": {}}
    assert S.check_file(data) is None
    assert S.check_file(json.loads(json.dumps(data))) is None
    assert S.check_file({"format": "other"}) == "not a site view"
    assert S.check_file(dict(data, version=2)) == "another version"
    assert S.check_file({k: v for k, v in data.items() if k != "report"}) == "no report"
    assert S.check_file(dict(data, pieces=[dict(piece, i=piece["i"][:-1] + [8])])) == "piece 0: a triangle points outside the piece"
    assert S.check_file(dict(data, pieces=[dict(piece, v=piece["v"][:-1])])) == "piece 0: lists of the wrong length"
    assert S.check_file(dict(data, pieces=[dict(piece, **{"from": "elsewhere"})])) == "piece 0: no name or origin"


@test
def report_of_an_empty_site():
    rep, standing = S.report(SITE, [])
    assert rep["floor"]["covered"] == 0 and rep["floor"]["hole_bottomless"] == rep["floor"]["hole_cells"] == 32 * 20
    assert rep["floor"]["hole_drop"] is None and rep["ceiling"]["height"] is None
    assert rep["inside"] == {"area": 0, "cells": 0.0, "rays": 0.0, "pieces": [], "count": 0} and not standing
    assert rep["corridor"]["found"] is False and rep["walls"] == {"front": [], "back": [], "left": [], "right": []}
    assert "no floor" in rep["verdict"] and "no ceiling found" in rep["verdict"]


@test
def report_reads_floor_hole_ceiling_corridor_walls_and_what_stands_inside():
    pieces = [
        ("slab", *quad(-4.0, 0.0, 0.0, 5.0, 0.02)),               # a floor under the left half of the volume
        ("cellar", *quad(-10.0, -10.0, 10.0, 10.0, -3.0)),        # three metres under the floor, everywhere
        ("ceiling", *quad(-6.0, -4.0, 6.0, 7.0, 2.8)),
        ("corridor", *quad(-6.0, -3.5, 6.0, -1.0, 0.0)),
        ("front wall", *wall_y(-4.0, 4.0, -1.0, 0.0, 2.8)),       # the corridor wall, one hall in front of the volume
        ("back wall", *wall_y(-4.0, 4.0, 5.4, 0.0, 2.8)),
        ("crate", *crate(-3.0, 1.0, 0.02, -2.0, 2.0, 1.02)),      # stands on the slab
        ("lamp", *crate(2.0, 2.0, 2.5, 2.2, 2.2, 2.8)),           # hangs above head height: not "in the room"
        ("neighbour", *crate(5.0, 1.0, 0.0, 6.0, 2.0, 2.0)),      # past the right end of the volume
    ]
    rep, standing = S.report(SITE, pieces)
    f = rep["floor"]
    near(f["covered"], 0.5, 0.001)
    assert f["pieces"][0] == "slab" and f["hole_cells"] == 320 and f["hole_bottomless"] == 0
    near(f["hole_drop"], 3.0, 0.001)
    near(rep["ceiling"]["height"], 2.8, 0.001), near(rep["ceiling"]["covered"], 1.0)
    near(rep["ceiling"]["lowest"], 2.5, 0.011)                    # the lamp is the lowest thing overhead
    assert rep["corridor"]["found"] and rep["corridor"]["doors"] == [{"n": 1, "at": 0, "floor": 1.0, "piece": "corridor"}]
    inside = rep["inside"]
    assert [p["name"] for p in inside["pieces"]] == ["crate"] and inside["count"] == 1
    assert standing == {6}
    # the crate is 1 x 1 x 1 m on the floor: its four sides and its top between 0.30 and 2.40 m are 0.72 * 4 + 1 m2
    near(inside["pieces"][0]["area"], 0.72 * 4 + 1.0, 0.25)
    near(inside["cells"], 16 / (31 * 19), 0.02)                   # a square metre of a plan of 7.7 x 4.7 m
    near(inside["rays"], 16 / 640, 0.001)
    w = rep["walls"]
    assert w["front"] == [[-1.0, 1.0]] and w["back"] == [[5.4, 1.0]] and w["left"] == []
    assert w["right"] == [], w["right"]                           # a crate or a neighbour 1 m long is no wall
    assert rep["verdict"] == "floor under part of the volume only, something stands in the volume, corridor floor in front of every door"
    # the same site with its volume full of something is marked lower, and one with a whole floor higher
    full, _ = S.report(SITE, pieces + [("tank", *crate(-3.9, 0.2, 0.0, 3.9, 4.8, 2.0))])
    whole, _ = S.report(SITE, pieces + [("slab 2", *quad(0.0, 0.0, 4.0, 5.0, 0.0))])
    assert full["inside"]["cells"] > 0.9 and "largely occupied" in full["verdict"]
    near(whole["floor"]["covered"], 1.0) and whole["floor"]["hole_cells"] == 0
    assert full["score"] < rep["score"] < whole["score"]


@test
def a_sloping_surface_is_met_where_it_is():
    # a ramp across the volume, from the floor at the left end to 2 m at the right end: a floor at first, then
    # something standing in the room
    pts = [(-4.0, 0.0, 0.0), (4.0, 0.0, 2.0), (4.0, 5.0, 2.0), (-4.0, 5.0, 0.0)]
    rep, standing = S.report(SITE, [("ramp", pts, [[0, 1, 2], [0, 2, 3]])])
    near(rep["floor"]["covered"], 0.3 / 2.0, 0.02)                # up to 0.30 m: the first 1.2 m of 8
    near(rep["inside"]["rays"], (1.8 - 0.3) / 2.0, 0.02)
    assert standing == {0}


@test
def only_the_region_read_counts():
    # one huge triangle of a tower's shell reaches the region and slopes far above and below it: 40 m up is not
    # this volume's ceiling, 40 m down is not the bottom of its hole
    far = [("roof far above", *quad(-4.0, 0.0, 4.0, 5.0, 40.0)), ("ground far below", *quad(-4.0, 0.0, 4.0, 5.0, -40.0))]
    rep, _ = S.report(SITE, far)
    assert rep["ceiling"]["height"] is None and rep["floor"]["hole_drop"] is None
    assert rep["floor"]["hole_bottomless"] == rep["floor"]["hole_cells"] == 640
    near_by = [("slab above", *quad(-4.0, 0.0, 4.0, 5.0, 7.4)), ("slab below", *quad(-4.0, 0.0, 4.0, 5.0, -4.4))]
    rep, _ = S.report(SITE, near_by)
    near(rep["ceiling"]["height"], 7.4, 0.001), near(rep["floor"]["hole_drop"], 4.4, 0.001)


@test
def a_model_stored_in_two_halves_is_found_from_its_second_half():
    # as in the archive: streams aligned on 16 bytes; a large model has whole pages of 64 KiB, then the rest
    path = os.path.join(os.environ.get("TEMP", "."), "vcl-site-views-test.bin")
    head, tail, other = bytes(range(256)) * 512, b"tail of the model" * 40, b"x" * 70000
    try:
        with open(path, "wb") as f:
            at = {}
            for name, blob in (("other", other), ("head", head), ("tail", tail)):
                f.write(b"\0" * (-f.tell() % 16))
                at[name] = f.tell()
                f.write(zlib.compress(blob, 9))
        with open(path, "rb") as f:
            assert zlib.compress(head, 9)[:2] == D.HEAD
            assert D.head_before(f, at["tail"]) == head
            assert D.head_before(f, at["head"]) is None           # what precedes is not made of whole pages
            assert D.head_before(f, at["other"]) is None          # nothing before
    finally:
        if os.path.exists(path):
            os.remove(path)


@test
def a_model_in_two_halves_is_read_from_either_half():
    # a model reduced to what `streams` follows: name, one level, one model, one geometry, its two buffers.
    # Everything but the two entry pointers lies past the first 64 KiB, as in a large shell.
    V, P = 0x50000000, 0x60000000
    v = bytearray(0x10000 + 0x1000)
    def put(at, fmt, *vals):
        struct.pack_into(fmt, v, at, *vals)
    put(0xA8, "<Q", V | 0x10100); v[0x10100:0x1010F] = b"test_model.#dr\0"
    put(0x50, "<Q", V | 0x10200)                                      # most detailed level
    put(0x10200, "<Q", V | 0x10220); put(0x10208, "<H", 1)            # its models
    put(0x10220, "<Q", V | 0x10240)
    put(0x10248, "<Q", V | 0x10260); put(0x10250, "<H", 1)            # the model's geometries
    put(0x10260, "<Q", V | 0x10280)
    put(0x10288, "<Q", V | 0x10300); put(0x102C0, "<Q", V | 0x10340); put(0x10340, "<Q", V | 0x10380)
    put(0x10308, "<I", 10); put(0x1030C, "<H", 12); put(0x10318, "<Q", P | 0)      # 10 vertices of 12 bytes
    put(0x10388, "<I", 30); put(0x1038C, "<H", 2); put(0x10398, "<Q", P | 120)     # 30 indices of 2 bytes
    v = bytes(v)
    assert D.extent(v, D.base_of(v)) == 180
    first, second, phys = v[:0x10000], v[0x10000:], bytes(range(180))
    path = os.path.join(os.environ.get("TEMP", "."), "vcl-site-views-test2.bin")
    try:
        with open(path, "wb") as f:
            at = {}
            for name, blob in (("other", b"y" * 5000), ("first", first), ("second", second), ("phys", phys)):
                f.write(b"\0" * (-f.tell() % 16))
                at[name] = f.tell()
                f.write(zlib.compress(blob, 9))
        with open(path, "rb") as f:
            assert D.streams(f, at["first"]) == (v, phys)         # the index found the half that holds the entry
            assert D.streams(f, at["second"]) == (v, phys)        # or the half that follows
            try:
                D.streams(f, at["other"])
                raise AssertionError("a stream that is no model must be refused")
            except D.Unreadable:
                pass
    finally:
        if os.path.exists(path):
            os.remove(path)


@test
def name_hash():
    assert M.joaat("adder") == 0xB779A091
    assert M.joaat("ADDER") == 0xB779A091 and M.joaat("ADDER", False) != 0xB779A091


print("%d passed, 0 failed (site views)" % passed)
