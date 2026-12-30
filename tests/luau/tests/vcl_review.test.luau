-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The seams between the garages, the parkings, the workshop and the save: what a review of the whole found.
local T = require("vise_test")
local G = require("vcl_garage")
local Play = require("vcl_garage_game")
local Store = require("vcl_garage_store")
local L = require("vcl_parking_world")
local Shell = require("vcl_shell")
local game, own = Play.game, Play.own
local CAR, A = L.CAR, L.SITE.access
local function run(w, seconds, stop)
    for k = 1, math.floor(seconds / 0.05 + 0.5) do
        if k % 8 == 0 then T.wait(1) end
        w.tick(0.05)
        if stop and stop() then return true end
    end
    return stop == nil
end

-- A store whose other names VISE does not give (16 names for every script): what vcl_ports and vcl_compat answer then.
local function no_names(g, from)
    local open = g.start
    g.start = function(street)
        open(street)
        for b = from, 3 do g.garage.store.stores[b] = { load = function() return nil, nil, "unavailable" end, save = function() return false end } end
    end
end

T.test("no other name of the save to be had: the car is refused, and nothing else is, now or later", function()
    local g = game() no_names(g, 2) g.start()
    own(g) g.garage:buy("belville", "place")
    g.park("belville", 1)
    g.garage.d.cars[1].items = string.rep("#####", 640)
    g.bring("belville", 2) g.run(0.1, true)
    T.equal(g.said[#g.said], G.SAY.save_full)
    g.run(0.3, true)
    T.equal(g.said[#g.said], G.SAY.save_full, "again")
    g.w.get_out()
    g.garage.d.cars[1].items = string.rep("#####", 40)
    T.truthy(g.garage:_write()) g.run(6)
    g.start() g.run(5)
    T.equal(g.garage.store:unread(), false, "nothing is unread after a restart")
    T.equal(g.garage:keeps(g.suburban), "The garage still holds a car. Move it to another place of yours, or let it go, in My Garages.")
end)

local function listen(g)
    local asked = {}
    for b = 1, 3 do local s = g.garage.store.stores[b] local load = s.load s.load = function() asked[b] = true return load() end end
    return asked
end
T.test("nothing can be read: the names of the cars are asked for all the same, VISE carries only those into the next save", function()
    for _, text in ipairs({ "VCLG3|9|3|1\nabc", "something else" }) do
        local g = game() g.start() g.own("suburban")
        g.blocks[G.SAVE_NAME] = text
        g.start()
        local asked = listen(g)
        g.gen = g.gen + 1 g.run(2)
        T.truthy(asked[1] and asked[2] and asked[3], "block 1 not readable: " .. tostring(asked[2]) .. tostring(asked[3]))
        T.equal(g.blocks[G.SAVE_NAME], text)
    end
    -- Block 1 refused by VISE for this load.
    local g = game() g.start() own(g)
    g.shut = { [G.SAVE_NAME] = true } g.start()
    local asked = listen(g) g.run(1)
    T.truthy(asked[2] and asked[3], "not read")
    -- Core of a later version: the garages are not looked at, their names are.
    g = game() g.start() own(g)
    g.blocks[G.SAVE_NAME] = Store.encode({ garages = {}, cars = {}, top = 1 }, 1, { rev = 3, seen = { 0, 1, 1 } })
    asked = listen(g)
    g.blocks.core = "VCL|9|1" g.gen = g.gen + 1 g.run(2)
    T.equal(g.core.readonly, true)
    T.truthy(asked[1] and asked[2] and asked[3], "core not readable")
    -- And an ordinary save takes no name it does not need.
    g = game() g.start() own(g)
    asked = listen(g) g.gen = g.gen + 1 g.run(2)
    T.truthy(asked[1] and not asked[2] and not asked[3], "only the first")
end)

T.test("a part the game did not take is still remembered after the script was started again", function()
    local g = game() g.start() own(g)
    local c = g.park("belville", 1)
    local uid = g.garage:uid_of(c.handle)
    local part = c.slots[g.w.BODY + 3]
    g.run(1) g.start()
    -- the game does not take this part back now
    local add = g.w.F["VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE"]
    g.w.F["VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE"] = function(e, i, b) if i ~= part then add(e, i, b) end end
    local spawn = g.w.spawn
    g.w.spawn = function(...) local k = spawn(...) k.slots[g.w.BODY + 3] = nil return k end
    g.run(15)
    T.truthy(g.garage.live[uid] and g.garage.live[uid].lack, "made without it")
    g.start(true)
    g.run(3)
    local e = g.garage.live[uid].e
    local k = g.w.cars[e]
    local s = G.places_of().belville.spots[1]
    g.w.get_in(k) g.w.drive(s.x + 40, s.y, nil, 0) g.run(2)
    T.equal(g.garage:car(uid).at, "o")
    g.w.drive(s.x, s.y, nil, s.h) g.run(0.6) g.run(0.1, true)
    T.equal(g.garage:car(uid).at, "i")
    local found = false
    for _, i in ipairs(G.unpack(g.garage:car(uid).items)) do if i == part then found = true end end
    T.truthy(found, "the part is still in the record")
end)

T.test("the home is not sold before its garages are read", function()
    local g = game({ parkings = true }) local p = g.park_under({}) g.start()
    g.own("suburban") g.run(1)
    g.down(p) g.keep_in(p, 1) g.up(p)
    T.equal(#g.garage:cars("pk_test"), 1)
    g.shut = { [G.SAVE_NAME] = true }
    g.start() g.run(1)
    T.equal(g.garage:ready(), false)
    T.truthy(g.garage:keeps(g.suburban) ~= nil, "not sold blind")
end)

T.test("a car is not let go while an older copy of it is in a block that cannot be read: it would come back", function()
    local g = game() g.start() own(g)
    g.park("belville", 1) g.run(1)
    local d = g.garage.d
    -- an older copy in block 2, as a move between blocks leaves it
    local old = table.clone(d.cars[1]) old.block, old.rev = 2, 1
    d.cars[1].rev = 5
    g.blocks[G.SAVE_NAMES[2]] = Store.encode({ garages = {}, cars = { old }, top = 1 }, 2, { rev = 3, seen = { 1, 0, 0 } })
    g.garage.store.rev[2] = 3
    T.truthy(g.garage:_write())
    g.shut = { [G.SAVE_NAMES[2]] = true }
    g.start() g.run(8)
    T.equal(g.garage.store:unread(), true)
    local ok, why = g.garage:let_go(1)
    g.shut = nil
    g.run(1) g.start() g.run(3)
    T.truthy(not ok or #g.garage:cars() == 0, "let go, and back from its older copy: " .. tostring(ok) .. " " .. #g.garage:cars())
end)

T.test("a workshop bay is not sold where no place of his is one", function()
    local g = game({ parkings = true }) local p = g.park_under({}) g.start()
    g.own("suburban") g.run(1)
    local money = g.money
    local ok = g.garage:buy("pk_test", "workshop")
    T.truthy(not ok and g.money == money, "45 000 $ for nothing: " .. (money - g.money))
    p.spots = table.clone(p.spots) for i, q in ipairs(p.spots) do p.spots[i] = table.clone(q) p.spots[i].t = "workshop" end
    g.run(1)
    T.truthy(g.garage:buy("pk_test", "workshop"), "and it is where one is")
end)

T.test("a home does not change door when its garage has something of his", function()
    local g = game({ parkings = true }) local p = g.park_under({}) g.start()
    g.own("suburban") g.run(1)
    T.equal(g.garage:stays(g.suburban), nil, "nothing paid, no car")
    T.truthy(g.garage:buy("pk_test", "repair")) g.run(1)
    T.truthy(string.find(g.garage:stays(g.suburban), "cannot move with it", 1, true), "a station")
    g = game({ parkings = true }) p = g.park_under({}) g.start()
    g.own("suburban") g.run(1)
    T.truthy(g.garage:buy("pk_test", "place")) g.run(1)
    T.truthy(string.find(g.garage:stays(g.suburban), "cannot move with it", 1, true), "a place")
    g = game({ parkings = true }) p = g.park_under({}) g.start()
    g.own("suburban") g.run(1)
    g.down(p) g.keep_in(p, 1) g.up(p)
    T.truthy(string.find(g.garage:stays(g.suburban), "still holds a car", 1, true), "a car")
end)
T.test("saved in the level, and the home is not his any more: he is taken up all the same", function()
    local first = L.world()
    first.parking:refresh()
    local f = first.parking.mine[1].frame
    local x, y = Shell.world(Shell.axes(f), 0, 5, 0)
    local w = L.world({ none = true })
    w.me = { x = x, y = y, z = f.z + 1, h = 0 }
    T.truthy(run(w, 6, function() return w.me.z == 11 and w.parking.trip == nil end), "in the void: " .. w.me.z)
end)

T.test("saved in the level, while the plans of the Studio are still looked at: he is caught however far he fell", function()
    local w = L.world()
    w.parking:refresh()
    local f = w.parking.mine[1].frame
    local x, y = Shell.world(Shell.axes(f), 0, 5, 0)
    local n = 0
    w.parking.garage = nil
    -- (four seconds of it, in the air: the level is not there)
    w.parking.texts = { waits = function() return n < 80 end, busy = function() return n < 80 end, step = function() n = n + 1 w.me.z = f.z + 1 - 4.9 * (n * 0.05) ^ 2 return false end, look = function() end, report = function() end, layout = function() end }
    w.parking.refreshed = false
    w.me = { x = x, y = y, z = f.z + 1, h = 0 }
    T.truthy(run(w, 14, function() return w.me.z == 11 and w.parking.trip == nil end), "in the void: " .. w.me.z)
end)

T.test("his car vanishes in the dark of the way in: the floor stays under him", function()
    local w = L.world()
    run(w, 12)
    w.car(CAR, A.x, A.y, A.h) w.seat = CAR run(w, 0.2)
    w.press = true w.tick(0.05)
    T.truthy(run(w, 8, function() return w.parking.trip and w.parking.trip.phase == "check" end), "over the place")
    w.cars[CAR] = nil w.seat = nil
    run(w, 12)
    T.truthy(w.parking.inside and w.me.z > w.parking.inside.frame.z - 1 and w.curtain == 0, "he fell: " .. w.me.z)
end)

T.test("a plan of the Studio is not taken in a save that has bought more places than it has", function()
    local w = L.world()
    local small = table.clone(L.PLAN) small.bays = { L.PLAN.bays[1] }
    w.parking.o.plan_of = function() return small end
    local g = { d = { garages = { pk_ocean = { own = { [1] = "a" } } }, cars = {} }, may_enter = function() return true end, places = function() return {} end, uid_of = function() end }
    w.parking.garage = g
    w.parking:refresh()
    T.equal(#w.parking.list[1].spots, 1, "drawn, and nothing of his is out of it")
    g.d = { garages = { pk_ocean = { own = { [1] = "a", [2] = "a" } } }, cars = {} }
    w.parking:refresh()
    T.equal(#w.parking.list[1].spots, 2, "a place he paid")
    g.d = { garages = {}, cars = { { uid = 1, place = "pk_ocean", spot = 2 } } }
    w.parking:refresh()
    T.equal(#w.parking.list[1].spots, 2, "a car of his")
    g.d = { garages = {}, cars = {} }
    w.parking:refresh()
    T.equal(#w.parking.list[1].spots, 1, "and the drawn one again in the other save")
end)

T.test("the parts he paid for a car wait while that car is in a block that cannot be read", function()
    local Shop, Port = require("vcl_workshop"), require("vcl_workshop_port")
    local g = game() g.start() own(g)
    g.park("belville", 1) g.run(1)
    local c = table.clone(g.garage.d.cars[1]) c.block, c.rev = 2, 1
    local garages = g.garage.d.garages
    g.blocks[G.SAVE_NAMES[2]] = Store.encode({ garages = {}, cars = { c }, top = 1 }, 2, { rev = 1, seen = { 1, 0, 0 } })
    g.blocks[G.SAVE_NAME] = Store.encode({ garages = garages, cars = {}, top = 1 }, 1, { rev = 9, seen = { 0, 1, 0 } })
    local sign = nil
    local function shop()
        g.start() g.run(1)
        local s = Shop.new({ garage = g.garage, core = g.core, pay = function() return g.pay end, port = Port.new({ vise = g.w.vise, garage = g.port, ray = function() end }) })
        for _ = 1, 60 do g.run(0.05) s:tick(0.05) end
        return s
    end
    local s = shop()
    T.equal(#g.garage:cars(), 1)
    -- (the text of the parts, for that very car)
    for _, l in ipairs({ "1;1;eb;;0;0" }) do assert(g.core:set_global("wp1", l)) end
    s = shop()
    T.equal(g.core:get_global("wp1"), nil, "of another car: gone, as before")
    sign = Shop.sign(c)
    assert(g.core:set_global("wp1", "1;" .. sign .. ";eb;;0;0"))
    g.shut = { [G.SAVE_NAMES[2]] = true }
    s = shop()
    T.equal(#g.garage:cars(), 0) T.truthy(g.garage.store:unread())
    T.truthy(g.core:get_global("wp1"), "the paid parts are still there")
    g.shut = nil
    s = shop()
    T.equal(s:has(1), "eb", "and his again with the car")
end)

T.test("a repair paid, cut before it was given, and the car in a block that cannot be read: it is still owed", function()
    local g = game() g.start() own(g)
    g.garage:buy("belville", "repair") g.run(1)
    g.park("belville", 1) g.run(1)
    local d = g.garage.d
    local c = table.clone(d.cars[1]) c.block, c.rev = 2, 1
    c.state = table.clone(c.state) c.state.dirt = 0.5
    -- As the game stops right after the money was taken: the order is in the save, its ticket too.
    local ticket = g.pay:ticket()
    T.truthy(g.pay:take("garage", "", 500, "fix", ticket))
    g.blocks[G.SAVE_NAMES[2]] = Store.encode({ garages = {}, cars = { c }, top = 1 }, 2, { rev = 1, seen = { 1, 0, 0 } })
    g.blocks[G.SAVE_NAME] = Store.encode({ garages = d.garages, cars = {}, top = 1, order = { place = "belville", what = "fix", uid = 1, ticket = ticket } }, 1, { rev = 9, seen = { 0, 1, 0 } })
    g.shut = { [G.SAVE_NAMES[2]] = true }
    g.start() g.run(8)
    T.truthy(g.garage.store:unread())
    T.truthy(g.garage.d.order, "the order waits for its car")
    g.shut = nil
    g.start() g.run(8)
    T.equal(g.garage.d.order, nil)
    T.equal(g.garage:car(1).state.dirt, 0, "done, when the car is known again")
end)
return nil
