# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""The whole trip of a furnished home, with the real code of each side and real files in between:

  game (Luau: Interiors + Link.export)  ->  storage file  ->  tools/studio_bridge.py pull  ->  project file
  ->  VCL Studio core (Node: check, expand, edit, pack)  ->  project file  ->  studio_bridge.py push
  ->  storage file  ->  game (Luau: Link.import)

and checks that nothing drifted: untouched furniture is exactly where it was (same uid), the moved piece moved
by exactly one metre, the added piece is where the Studio put it. Temporary files only; never the game's folder.

Usage:  python tests/studio_roundtrip.py      (needs lupa and node)
"""
import json
import math
import os
import subprocess
import sys
import tempfile

import lupa

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import studio_bridge  # noqa: E402
from build_studio_data import to_py, project_to_py  # noqa: E402

SETUP = """
package.path = './?.luau;' .. package.path
local G, S = require('vcl_geometry'), require('vcl_furniture_storage')
local Interiors, Link = require('vcl_interiors'), require('vcl_studio_link')
FRAME = { x = -861.49, y = -1559.15, z = 117.50, heading = 0.698, n = 1 }
ZONE = { kind = 'interior', x = -865.61, y = -1559.99, hx = 6.3, hy = 2.8, heading = 0.698, zmin = 117.2, zmax = 120.6 }
local data, slots = {}, { {}, {} }
for a = 1, 2 do for i = 1, 4 do
    local key = a .. ':' .. i
    slots[a][i] = { load = function() return 0, data[key] end, save = function(_, text) data[key] = text return true end }
end end
int = Interiors.new({ store = S.open({ slots = slots }), frames = function() return FRAME end, owned = function() return true end, log = function() end })
int:tick(1)
box = nil
local Pack = require('vcl_pack')
local exchange = { read = function() return Pack.open_box(box) end, write = function(v) box = Pack.close_box(v) return true end }
function add(model, lx, ly, lz, deg, flags)
    local x, y, z, h = G.to_world(FRAME, lx, ly, lz, math.rad(deg))
    return int:add('flat', model, x, y, z, h, flags)
end
function export() return Link.export({ exchange = exchange, interiors = int, id = 'flat', name = 'Flat', frame = FRAME, zones = { ZONE } }) end
function import() return Link.import({ exchange = exchange, interiors = int, id = 'flat', frame = FRAME, mode = 'replace',
    inside = function(x, y, z) return G.inside(ZONE, x, y, z, 0.05) end }) end
function locals()
    local out = {}
    for i, it in ipairs(int:list('flat')) do
        local lx, ly, lz, lh = G.to_local(FRAME, it.x, it.y, it.z, it.h)
        out[i] = { uid = it.uid, model = it.model, x = lx, y = ly, z = lz, deg = math.deg(G.norm(lh)) %% 360, flags = it.flags }
    end
    return out
end
"""


def to_lua(lua, v):
    if isinstance(v, dict):
        return lua.table_from({k: to_lua(lua, x) for k, x in v.items()})
    if isinstance(v, list):
        return lua.table_from([to_lua(lua, x) for x in v])
    return v


def near(a, b, tol, what):
    assert abs(a - b) <= tol, "%s: %r is not %r" % (what, a, b)


def main():
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    os.chdir(os.path.join(ROOT, "core"))          # Lua reads no accent in a path: the modules are found from their own folder
    lua.execute(SETUP % ())
    g = lua.globals()
    pieces = [("prop_sofa_01a", -3.0, 1.0, 0.30, 0.0, 0), ("prop_table_02b", -5.25, 2.5, 0.30, 90.0, 1),
              ("prop_lamp_floor_01", -9.4, 4.2, 0.30, 217.3, 2 + 3 * 4 + 32), ("prop_sofa_01a", 1.9, -0.3, 0.75, 359.9, 0)]
    for p in pieces:
        assert g.add(*p), p
    before = to_py(g.locals())
    assert g.export() == len(pieces)

    with tempfile.TemporaryDirectory(prefix="vcl-roundtrip-") as tmp:
        storage, out = os.path.join(tmp, "vcl.json"), os.path.join(tmp, "out")
        exported = {k: studio_bridge.open_project(project_to_py(v)) for k, v in to_py(g.box)["outbox"].items()}
        with open(storage, "w", encoding="utf-8") as f:
            json.dump({"vcl_interiors": {"favorites": ["prop_sofa_01a"]}, "vcl_studio": {"outbox": exported}}, f)

        assert studio_bridge.main(["pull", out, "--file", storage]) == 0
        project = os.path.join(out, "flat.vclproject.json")
        edited = os.path.join(tmp, "edited.json")
        node = subprocess.run(["node", os.path.join(ROOT, "tests", "studio", "roundtrip_edit.js"), project, edited],
                              capture_output=True, text=True)
        print(node.stdout.strip() or node.stderr.strip())
        assert node.returncode == 0, node.stderr

        assert studio_bridge.main(["push", edited, "--file", storage, "--even-if-running"]) == 0
        with open(storage, encoding="utf-8") as f:
            data = studio_bridge.opened(json.load(f))
        assert data["vcl_interiors"] == {"favorites": ["prop_sofa_01a"]}, "the bridge touched another key"
        assert "flat" in data["vcl_studio"]["outbox"], "the bridge dropped the outbox"
        assert any(".before-" in n for n in os.listdir(tmp)), "no dated copy of the storage file"

        # what the send replaces is kept next to the scratch file (never in the real studio/backups, never in the
        # game's folder): here the home as the game exported it; nothing was waiting before
        real = studio_bridge.STUDIO_BACKUPS
        seen_real = sorted(os.listdir(real)) if os.path.isdir(real) else None
        folder = os.path.join(tmp, "vcl-studio-backups")
        assert studio_bridge.backups_dir(storage) == folder
        assert studio_bridge.backups_dir(studio_bridge.DEFAULT) == real
        kept = studio_bridge.list_backups(folder)
        assert [k["side"] for k in kept] == ["outbox"] and kept[0]["items"] == len(pieces), kept
        assert kept[0]["project"] == data["vcl_studio"]["outbox"]["flat"] and kept[0]["rev"] == studio_bridge.revision(exported["flat"])
        # sending a different project replaces the waiting one, which is kept; restoring it puts it back, and keeps
        # the one it replaces in turn
        other = json.load(open(edited, encoding="utf-8"))
        other["items"] = other["items"][:2]
        second = os.path.join(tmp, "second.json")
        json.dump(other, open(second, "w", encoding="utf-8"))
        assert studio_bridge.main(["push", second, "--file", storage, "--even-if-running"]) == 0
        kept = studio_bridge.list_backups(folder)
        assert [k["side"] for k in kept] == ["inbox", "outbox"] and kept[0]["items"] == 5, [(k["side"], k["items"]) for k in kept]
        assert studio_bridge.opened(json.load(open(storage, encoding="utf-8")))["vcl_studio"]["inbox"]["flat"]["items"] == other["items"]
        assert studio_bridge.main(["backups", "--file", storage]) == 0
        assert studio_bridge.main(["restore", kept[0]["id"], "--file", storage, "--even-if-running"]) == 0
        data = studio_bridge.opened(json.load(open(storage, encoding="utf-8")))
        assert data["vcl_studio"]["inbox"]["flat"] == json.load(open(edited, encoding="utf-8")), "the restore is not the project that was kept"
        assert data["vcl_interiors"] == {"favorites": ["prop_sofa_01a"]} and data["vcl_studio"]["outbox"]["flat"] == kept[1]["project"]
        assert [(k["side"], k["items"]) for k in studio_bridge.list_backups(folder)][0] == ("inbox", 2)
        try:
            studio_bridge.main(["restore", "..\\vcl", "--file", storage, "--even-if-running"])
            raise AssertionError("a backup id outside the folder was accepted")
        except SystemExit as e:
            assert "Nothing was written" in str(e)
        # a project started from an older export is refused once the game exported the home again
        code, info = studio_bridge.put(storage, other, folder, base="0000000000000000")
        assert code == "stale" and info["rev"] == kept[1]["rev"], (code, info)
        assert (sorted(os.listdir(real)) if os.path.isdir(real) else None) == seen_real, "the test wrote in the real backups folder"

        # building layouts: one more value of the same file, under the top-level key the game reads; set, shown,
        # removed; a malformed text and a running game are refused before anything is written
        def stored():
            with open(storage, encoding="utf-8") as f:
                return json.load(f)
        rest = stored()
        assert studio_bridge.get_layouts(storage) == {}
        assert studio_bridge.main(["layout", "borough", "1/1:4,2:1/-495", "--file", storage, "--even-if-running"]) == 0
        now = stored()
        assert now["vcl_buildings"] == {"borough": "1/1:4,2:1/-495"}, now.get("vcl_buildings")
        assert {k: v for k, v in now.items() if k != "vcl_buildings"} == rest, "setting a layout touched another key"
        assert studio_bridge.get_layouts(storage) == {"borough": "1/1:4,2:1/-495"}
        assert studio_bridge.main(["layouts", "--file", storage]) == 0
        copies = len([n for n in os.listdir(tmp) if ".before-" in n])
        assert copies >= 1
        for bad in ("", "1/1:1", "2/1:1/", "1/1:1/x", "1/1:1/\n", "1/1:1/-4.95", "1/" + "1:1," * 40 + "1:1/", "1/1:1/ ; rm"):
            for args in (["layout", "borough", bad], ["layout", "Borough!", "1/1:1/"], ["layout", "../x", "1/1:1/"]):
                if args[2] == "":
                    continue                                   # argparse takes an empty text as missing: also refused, below
                try:
                    studio_bridge.main(args + ["--file", storage, "--even-if-running"])
                    raise AssertionError("accepted: %r" % (args,))
                except SystemExit as e:
                    assert "Nothing was written" in str(e), (args, str(e))
            assert not studio_bridge.layout_ok(bad), bad
        assert studio_bridge.set_layout(storage, "borough", 7)[0] == "bad_layout"
        assert studio_bridge.set_layout(storage, "borough", "1/1:1/")[1]["previous"] == "1/1:4,2:1/-495"
        assert studio_bridge.set_layout(storage, "capri", "1/1:2/")[0] is None
        assert stored()["vcl_buildings"] == {"borough": "1/1:1/", "capri": "1/1:2/"}, "one building changed another"
        assert studio_bridge.set_layout(storage, "capri", None)[1]["changed"] is True
        real_running = studio_bridge.game_running
        studio_bridge.game_running = lambda *a: True
        try:
            kept_now = stored()
            for args in (["layout", "borough", "1/1:4,2:1/-495"], ["layout", "borough", "default"], ["push", edited]):
                try:
                    studio_bridge.main(args + ["--file", storage])
                    raise AssertionError("written while the game runs: %r" % (args,))
                except SystemExit as e:
                    assert "game is running" in str(e), str(e)
            assert stored() == kept_now
        finally:
            studio_bridge.game_running = real_running
        assert studio_bridge.main(["layout", "borough", "default", "--file", storage, "--even-if-running"]) == 0
        assert stored() == rest, "removing the layouts did not give the file back as it was"

        # a layout composed in the Studio (any well-formed text) goes the same way; its parts can be read back
        assert studio_bridge.layout_parts("1/1:4,2:4,3:4/530,1071") == ([(1, 4), (2, 4), (3, 4)], [530, 1071])
        assert studio_bridge.layout_parts("1/2:1/") == ([(2, 1)], [])
        assert studio_bridge.layout_parts("1/1:4,2:1/-495") == ([(1, 4), (2, 1)], [-495])
        for bad in ("1//", "2/1:1/", "1/1:1/x", "1/1:1/\n", None, 7):
            assert studio_bridge.layout_parts(bad) is None, bad
        # custom rooms: "<door>:c<left>_<right>_<depth>" in centimetres; same checks of shape, same way to the file
        assert studio_bridge.layout_parts("1/1:c-540_55_480/") == ([(1, (-540, 55, 480))], [])
        assert studio_bridge.layout_parts("1/1:c-400_55_500,2:c-700_173_350/") == ([(1, (-400, 55, 500)), (2, (-700, 173, 350))], [])
        assert studio_bridge.layout_parts("1/1:c-540_55_480,2:1/-495") == ([(1, (-540, 55, 480)), (2, 1)], [-495]), "mixing is the game's to refuse"
        for bad in ("1/1:c-540_55/", "1/1:c-5.4_55_480/", "1/1:c-540_55_-480/", "1/1:C-540_55_480/", "1/1:c-540_55_480", "1/1:c-540_55_480/\n",
                    "1/1:c_55_480/", "1/c-540_55_480/", "1/1:c-540_55_480_1/", "1/" + "1:c-300_300_400," * 9 + "1:c-300_300_400/"):
            assert not studio_bridge.layout_ok(bad) and studio_bridge.layout_parts(bad) is None, bad
        assert studio_bridge.main(["layout", "borough", "1/1:c-540_55_480/", "--file", storage, "--even-if-running"]) == 0
        assert stored()["vcl_buildings"] == {"borough": "1/1:c-540_55_480/"}
        assert studio_bridge.get_layouts(storage) == {"borough": "1/1:c-540_55_480/"}
        assert studio_bridge.main(["layout", "borough", "default", "--file", storage, "--even-if-running"]) == 0
        assert stored() == rest, "removing the custom layout did not give the file back as it was"
        assert studio_bridge.main(["layout", "testsite", "1/1:4,2:4,3:4/530,1071", "--file", storage, "--even-if-running"]) == 0
        assert stored()["vcl_buildings"] == {"testsite": "1/1:4,2:4,3:4/530,1071"}
        # what the game wrote about the layouts at its last start is read, never written: the bridge leaves it alone
        assert studio_bridge.get_layout_status(storage) == {}
        said = {"testsite": "applied|1/1:4,2:4,3:4/530,1071", "borough": "refused|no_fit", "old.site": "unknown|1/1:1/",
                "Bad Id": "applied|1/1:1/", "odd": "maybe|1/1:1/", "n": 3, "long": "applied|" + "1" * 200, "line": "applied|1/1:1/\nx"}
        with_status = dict(stored(), vcl_buildings_status=said)
        with open(storage, "w", encoding="utf-8") as f:
            json.dump(with_status, f)
        assert studio_bridge.get_layout_status(storage) == {k: said[k] for k in ("testsite", "borough", "old.site")}
        # a refusal now carries the text that was refused: "refused|<code>|<text sent>"
        said["three"] = "refused|party_order|1/1:4,2:4,3:4/530,9999"
        said["empty"] = "refused|damaged|"
        with open(storage, "w", encoding="utf-8") as f:
            json.dump(dict(with_status, vcl_buildings_status=said), f)
        assert studio_bridge.get_layout_status(storage) == {k: said[k] for k in ("testsite", "borough", "old.site", "three", "empty")}
        assert studio_bridge.main(["layouts", "--file", storage]) == 0
        assert studio_bridge.main(["layout", "testsite", "default", "--file", storage, "--even-if-running"]) == 0
        assert stored() == dict(rest, vcl_buildings_status=said), "removing a layout touched what the game wrote"
        with open(storage, "w", encoding="utf-8") as f:
            json.dump(rest, f)
        assert stored() == rest
        data = stored()

        # a damaged project is refused before anything is written
        bad = os.path.join(tmp, "bad.json")
        broken = json.load(open(edited, encoding="utf-8"))
        broken["items"][0][0] = 99
        json.dump(broken, open(bad, "w", encoding="utf-8"))
        stamp = os.path.getmtime(storage)
        try:
            studio_bridge.main(["push", bad, "--file", storage, "--even-if-running"])
            raise AssertionError("a damaged project was accepted")
        except SystemExit as e:
            assert "refused" in str(e)
        assert os.path.getmtime(storage) == stamp

        g.box = to_lua(lua, data["vcl_studio"])

    res = g["import"]()
    assert res is not None, "the game refused the Studio's project"
    assert res.placed == 5 and res.outside == 0 and res.total == 5, (res.placed, res.outside, res.total)
    after = to_py(g.locals())
    assert len(after) == 5
    for i in (1, 2, 3):                                   # untouched: same place to the stored value, same uid
        for k in ("uid", "model", "x", "y", "z", "deg", "flags"):
            assert after[i][k] == before[i][k], (i, k, after[i][k], before[i][k])
    near(after[0]["x"], before[0]["x"] + 1, 0.0051, "moved piece x")
    near(after[0]["y"], before[0]["y"], 0.0051, "moved piece y")
    near(after[0]["deg"], before[0]["deg"], 0.051, "moved piece angle")
    new = after[4]
    near(new["x"], -6.5, 0.0051, "new piece x"); near(new["y"], 0.75, 0.0051, "new piece y")
    near(new["deg"], 123.4, 0.051, "new piece angle")
    assert new["flags"] == 22 and new["model"] == "prop_table_02b"
    for a, p in zip(before, pieces):                      # and the game's own values were the ones asked
        near(a["x"], p[1], 0.0051, "x"); near(a["y"], p[2], 0.0051, "y"); near(a["z"], p[3], 0.0051, "z")
        near(min(abs(a["deg"] - p[4]), 360 - abs(a["deg"] - p[4])), 0, 0.051, "angle")
    assert math.isfinite(new["z"])
    print("round trip game -> Studio -> game: 5 items, drift 0 on the 3 untouched, OK")


if __name__ == "__main__":
    main()
