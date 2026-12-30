# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""The whole trip of a villa of one's own, with the real code of each side and a real file in between:

  game (Luau: vcl_villa_homes, vcl_villa_link)  ->  storage file  ->  tools/studio_bridge.py  ->  the page of VCL Studio (Node: opened,
  changed with its own tools, saved, opened again)  ->  studio_bridge  ->  storage file  ->  game: read, kept, priced, ordered, paid, built
  piece by piece (vcl_villa), furnished, saved, loaded, changed again while it is owned, furnished and has a car in its garage

for a ready-made villa that is changed and for one drawn on an empty plot. Temporary files only ; no game.

Usage:  python tests/villa_roundtrip.py      (needs lupa and node)
"""
import json
import os
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import build_studio_data  # noqa: E402
import studio_bridge  # noqa: E402
from build_studio_data import to_py  # noqa: E402

GAME = r"""
package.path = '../tests/luau/lib/?.luau;' .. package.path
table.clone = table.clone or function(t) local o = {} for k, v in pairs(t) do o[k] = v end return o end
unpack = unpack or table.unpack
local function joaat(name)
    local h = 0
    for i = 1, #name do
        h = (h + string.byte(string.lower(string.sub(name, i, i)))) % 4294967296
        h = (h + h * 1024) % 4294967296
        h = XOR(h, math.floor(h / 64))
    end
    h = (h + h * 8) % 4294967296
    h = XOR(h, math.floor(h / 2048))
    return (h + h * 32768) % 4294967296
end
vise = { joaat = joaat, joaat_lit = joaat }
package.loaded['vise_test'] = {
    truthy = function(v, why) if not v then error(why and tostring(why) or 'expected a true value', 2) end end,
    equal = function(a, b, why) if a ~= b then error((why and tostring(why) .. ': ' or '') .. 'expected ' .. tostring(b) .. ', got ' .. tostring(a), 2) end end,
    wait = function() end,
}
local Desk = require('vcl_villa_desk')
local Plan, Villa, Homes, Fake = Desk.Plan, require('vcl_villa'), Desk.Homes, require('vcl_fake_world')
return function(site_id, get, set)
    local site
    for _, q in ipairs(Homes.SITES) do if q.id == site_id then site = q end end
    local s = Desk.studio({ pay = true, site = site, get = get, set = set, things = {} })
    local G = { id = s.id }
    s.g.money = 90000000
    function G.own() s.g.own(s.id) s.run(4) end
    function G.start() s.script() s.run(200, true) end
    function G.run(n) s.run(n) end
    function G.at_home(on) local f = s.row().frame if on then local x, y, z = Plan.at(s.row().plan, f, 0, 3, -1) s.me[1], s.me[2], s.me[3] = x, y, z + 1 else s.me[1], s.me[2] = f.x, f.y - 900 end end
    function G.plan() return Plan.encode(s.row().plan) end
    function G.bare() return s.row().plan == s.row().ready end
    function G.quote(n) for _ = 1, 100 do local q = s.homes():quote(s.id, n) if q then return q end s.run(1) end error('never read') end
    function G.order(n) return s.homes():order(s.id, n) end
    function G.money() return s.g.money end
    function G.heard() return table.concat(s.said, '\n') end
    -- His furniture: on a storey of the plan, at a place of it.
    function G.things(list) for i = #s.o.things, 1, -1 do s.o.things[i] = nil end for i = 1, #list do s.o.things[i] = { x = list[i][1], y = list[i][2], z = Plan.level(s.row().plan, list[i][3]) } end end
    -- A car of his in that place of its garage ; nil: none.
    function G.car(spot) local garage = s.g.garage s.homes().c.garage = function() if not spot then return garage end return setmetatable({ cars = function() return { { spot = spot } } end }, { __index = garage }) end end
    function G.save() return { s.g.snapshot() } end
    function G.load(t) s.g.load(t[1]) s.run(8) end
    -- Built piece by piece by the real builder, over a pretend world ; he stands in the street, goes in, goes up, goes away.
    function G.build()
        local row, w = { id = s.id, plan = s.row().plan, frame = s.row().frame }, Fake.new({ delay = 0.1 })
        local port, all = {}, Plan.pieces(s.row().plan, s.row().frame, nil, nil)
        for k, v in pairs(w.port) do port[k] = v end
        port.valid = function(m) return string.find(m, 'pool_water', 1, true) == nil end
        local logs = {}
        local v = Villa.new({ props = port, plans = Plan, villas = function() return { row } end, log = function(l) logs[#logs + 1] = l end, late = { get = function() end, set = function() end },
            travel = { where = function() return w.player.x, w.player.y, w.player.z, 0 end, hold = function() end, well = function() return true end, ray = function(x, y) return x, y, row.frame.z end } })
        local function at(a, d, k) local x, y, z = Plan.at(row.plan, row.frame, a, d, k) w.player = { x = x, y = y, z = z + 1 } end
        local function run(n) for _ = 1, n * 10 do w.advance(0.1) assert(v:step(0.1), logs[#logs]) assert(w.count() <= Villa.MOST, 'too many objects') end end
        local function stands(k) for _, p in ipairs(all) do if p.storey == k then
            local there = false
            for _, o in pairs(w.objects) do if o.model == p.model and math.abs(o.x - p.x) < 0.05 and math.abs(o.y - p.y) < 0.05 and math.abs(o.z - p.z) < 0.1 then there = true end end
            if not there then return false, p.model end
        end end return true end
        at(0, -5, -1) run(60)
        assert(v:ready(s.id), 'it does not stand: ' .. tostring(logs[#logs]))
        assert(stands(nil)) assert(stands(-1))
        local rooms = 0
        for _, r in ipairs(row.plan.rooms) do at(r[2], r[3], r[1]) run(9) local ok, what = stands(r[1]) assert(ok, r[4] .. ': no ' .. tostring(what)) rooms = rooms + 1 end
        at(0, -900, -1) run(20)
        assert(w.count() == 0, 'something is left')
        return #all, rooms
    end
    return G
end
"""


def studio(edit, text=""):
    p = subprocess.run(["node", os.path.join(ROOT, "tests", "studio", "villa_trip.js"), edit], input=text, capture_output=True, encoding="utf-8", timeout=120, check=False)
    assert p.returncode == 0, p.stderr[-1500:]
    return json.loads(p.stdout)


def number(text):
    return text.rsplit("|", 1)[-1]


def to_lua(lua, v):
    if isinstance(v, dict):
        return lua.table_from({k: to_lua(lua, x) for k, x in v.items()})
    return lua.table_from([to_lua(lua, x) for x in v]) if isinstance(v, list) else v


def trip(site, edits, storage):
    """One home, from its purchase to its third plan. edits: the first two of the page."""
    lua = build_studio_data.runtime()

    def get(key):
        with open(storage, encoding="utf-8") as f:
            return to_lua(lua, json.load(f).get(key))

    def put(key, v):
        with open(storage, encoding="utf-8") as f:
            data = json.load(f)
        v = to_py(v)
        data.pop(key, None)
        if v is not None:
            data[key] = {k: x for k, x in v.items() if x not in ({}, [])} if isinstance(v, dict) else v
        with open(storage, "w", encoding="utf-8") as f:
            json.dump(data, f)
        return True

    with open(storage, "w", encoding="utf-8") as f:
        json.dump({"vcl_interiors": {"favorites": ["prop_sofa_01a"]}}, f)
    lua.globals().XOR = lambda a, b: int(a) ^ int(b)
    g = lua.execute(GAME)(site, get, put)
    home = g.id

    def said():
        return studio_bridge.get_villas(storage)["status"].get(home, "")

    def send(text, starts):
        code, info = studio_bridge.set_villa_plan(storage, home, text)
        assert code is None and info["changed"], (code, info)
        assert studio_bridge.get_villas(storage)["waiting"] == {home: text}
        g.start()
        told = studio_bridge.get_villas(storage)
        assert not told["waiting"], told["waiting"]
        assert said().startswith(starts), (said(), starts)
        return told

    # not his yet: told to the Studio, and refused there
    g.run(4)
    assert studio_bridge.get_villas(storage)["villas"][home]["owned"] is False
    g.own()
    told = studio_bridge.get_villas(storage)
    assert told["villas"][home]["owned"] is True and home in told["plans"]
    first = g.save()

    # one: opened or drawn in the Studio, sent, kept, ordered, built
    one = studio(edits[0], "" if edits[0] == "drawn" else told["plans"][home])
    assert one["ok"], one["list"]
    before = g.money()
    told = send(one["text"], "waiting|the works cost $")
    assert g.bare() and g.money() == before, "nothing is built before he pays"
    assert told["designs"][home] == [one["text"]]
    q = g.quote(number(one["text"]))
    assert q.no is None and q.cost > 0 and "${:,}".format(q.cost) in said(), (q.no, q.cost, said())
    g.at_home(True)                                    # he orders on the spot: the builders wait until he is off the plot
    assert g.order(number(one["text"]))[0] is True and g.money() == before - q.cost
    g.run(8)
    assert g.bare(), "built round him"
    g.at_home(False)
    g.run(8)
    assert g.plan() == one["text"] and said().startswith("applied|")
    told = studio_bridge.get_villas(storage)
    assert told["plans"][home] == one["text"] and told["worth"][home] >= one["value"], told["worth"]
    pieces, rooms = g.build()

    # it is furnished, saved, and there again after the game was closed ; an older save has the house it had
    g.things(to_lua(lua, [[-4, 10.2, 1], [-4, 13, 0]]))
    later = g.save()
    g.start()
    assert g.plan() == one["text"]
    g.load(first)
    assert g.bare(), "an older save has its own house"
    g.load(later)
    assert g.plan() == one["text"]

    # two: changed again while it is his and furnished. What he has there keeps its floor, or the plan is not built, and he is told why
    two = studio(edits[1], told["plans"][home])
    assert two["ok"], two["list"]
    send(two["text"], "waiting|")
    q = g.quote(number(two["text"]))
    assert q.no is None, (q.no, q.help)
    assert g.order(number(two["text"]))[0] is True
    g.run(8)
    assert g.plan() == two["text"]
    g.build()

    money = g.money()
    low = studio("low", two["text"])
    send(low["text"], "waiting|")
    q = g.quote(number(low["text"]))
    assert "furniture would lose its floor" in q.no, q.no
    ok, why = g.order(number(low["text"]))
    assert ok is not True and "furniture would lose its floor" in why and g.money() == money and g.plan() == two["text"], why
    g.things(to_lua(lua, []))
    g.car(1)
    none = studio("no_garage", two["text"])
    send(none["text"], "waiting|")
    g.car(1)
    q = g.quote(number(none["text"]))
    assert q.no and "car" in q.no, q.no
    ok, why = g.order(number(none["text"]))
    assert ok is not True and "car" in why and g.plan() == two["text"] and g.money() == money, why
    g.car(None)
    q = g.quote(number(low["text"]))
    assert q.no is None and g.order(number(low["text"]))[0] is True, q.no
    g.run(8)
    assert g.plan() == low["text"]

    # a plan with a fault: the page says it, and the game says the same sentence to the Studio and to him
    bad = studio("wrong", two["text"])
    assert not bad["ok"]
    send(bad["text"], "refused|plan|")
    assert said().split("|")[2].startswith(bad["list"][0].rstrip(".")[:80]), (said(), bad["list"][0])
    assert bad["list"][0].rstrip(".")[:80] in g.heard() and g.plan() == low["text"]
    # the longest text the Studio and the game take goes through the link too
    assert studio_bridge.villa_plan("VV1|" + "x" * 4796) and not studio_bridge.villa_plan("VV1|" + "x" * 4797)
    # what the Studio and the game keep beside the villas is as it was
    data = studio_bridge.load(storage)
    assert data["vcl_interiors"] == {"favorites": ["prop_sofa_01a"]}, "another value was touched"
    return pieces, rooms, len(told["designs"][home])


def main():
    done = []
    with tempfile.TemporaryDirectory(prefix="vcl-villa-") as tmp:
        for i, (site, edits) in enumerate((("villa.coastal", ("dress", "stairs")), ("villa.plot_hamlet", ("drawn", "dress")))):
            folder = os.path.join(tmp, str(i))
            os.mkdir(folder)
            done.append("%s: %d pieces, %d rooms walked to" % ((site,) + trip(site, edits, os.path.join(folder, "vcl.json"))[:2]))
    print("villa round trip checked: " + " ; ".join(done))


if __name__ == "__main__":
    main()
