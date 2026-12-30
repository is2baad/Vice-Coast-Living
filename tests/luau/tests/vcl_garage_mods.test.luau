-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL garages and the other mods: what a car made again would lack is told before it is kept, nothing is forgotten, and a model that is late,
-- missing or replaced never costs a record.
local T = require("vise_test")
local G = require("vcl_garage")
local Play = require("vcl_garage_game")
local Store = require("vcl_garage_store")
local game, same, only, copy, own, SEDAN, FOREIGN = Play.game, Play.same, Play.only, Play.copy, Play.own, Play.SEDAN, Play.FOREIGN
local SPOT = G.places_of().belville.spots[1]
local function no(v, text) T.truthy(not v, text) end
local function has(text, what) T.truthy(text ~= nil and text:find(what, 1, true), tostring(text) .. " / " .. what) end
local function last(g) return g.said[#g.said] end
local function heard(g, what) local n = 0 for _, s in ipairs(g.said) do if s:find(what, 1, true) then n = n + 1 end end return n end

-- Belville is his. The game says of the strange model that it is a car.
local function street(model)
    local g = game({ models = { [SEDAN] = true, [FOREIGN] = true } })
    local start = g.start
    function g.start(script)
        start(script)
        for _, k in ipairs({ "CAR", "BIKE", "QUADBIKE" }) do g.w.F["VEHICLE::IS_THIS_MODEL_A_" .. k] = function() return k == "CAR" end end
        g.w.models[SEDAN], g.w.models[FOREIGN] = true, true
        if g.world then g.world(g.w) end
    end
    g.start() own(g)
    return g, model and g.bring("belville", 1, model)
end
local function keep(g, seconds) g.run(0.1, true) g.run(seconds or 10) end
local function again(g) g.start() g.go(SPOT.x + 8, SPOT.y) g.run(15) return only(g) end

T.test("a copy that lacks its paint: he is told what, his car stays, and only his second press keeps it", function()
    local g, c = street(FOREIGN)
    g.world = function(w) w.layer = { [0x13000005] = true } end g.world(g.w)
    c.slots[g.w.P3] = 0x13000005
    keep(g)
    T.equal(last(g), "This car comes from another mod: its paint may not come back. Press E at its wheel to keep it anyway.")
    T.equal(#g.garage.d.cars, 0) T.equal(only(g), c, "his own is there, the copy is gone") no(c.hidden)
    has(g.hint, "Keep it anyway")
    g.run(0.1, true)
    T.equal(last(g), "The car is in your garage. Save your game to keep it.") T.equal(#g.garage.d.cars, 1) T.equal(only(g), c)
    local was = copy(c) g.w.get_out()
    -- Made again: all but that paint, said once, and the record still has it, however often he parks it again.
    local n = again(g)
    T.equal(n.slots[g.w.P3], 0x13000001, "its own stands there") has(last(g), "A car came back without its paint. Still remembered.")
    g.w.get_in(n) g.w.drive(SPOT.x + 40, SPOT.y) g.run(2) g.w.drive(SPOT.x, SPOT.y, nil, SPOT.h) g.run(0.3) g.run(0.1, true) g.w.get_out() g.run(1)
    g.world = nil
    T.truthy(same(was, again(g)), "the mod takes it again: it is whole")
end)

T.test("the yes is his alone, for this car as it was tried, and not for ever", function()
    for _, how in ipairs({ "another way", "changed", "late", "script" }) do
        local g, c = street(FOREIGN)
        g.world = function(w) w.layer = { [0x13000005] = true } end g.world(g.w)
        c.slots[g.w.P3] = 0x13000005
        keep(g) has(last(g), "may not come back")
        if how == "another way" then T.equal(select(2, g.garage:park(c.handle, "belville")), "proving") g.run(10)
        else
            if how == "changed" then c.slots[g.w.BODY] = c.slots[g.w.BODY] + 1 end
            if how == "late" then g.run(G.ASK + 1) no(g.hint and g.hint:find("anyway", 1, true)) end
            if how == "script" then g.start(true) g.run(1) end
            keep(g)
        end
        T.equal(#g.garage.d.cars, 0, how) T.equal(only(g), c, how)
        g.run(0.1, true) T.equal(#g.garage.d.cars, 1, how)
    end
end)

T.test("tuned by a trainer: the copy has not its tuning, he is told", function()
    local g, c = street(FOREIGN)
    c.hand = { [vise.joaat("fGravity") % 4294967296] = 1.5 }
    keep(g)
    has(last(g), "another mod: its tuning may not come back")
end)

T.test("a car of the game itself: kept at once, tried first when its windows are tinted", function()
    local g, c = street(SEDAN)
    g.run(0.1, true) T.equal(#g.garage.d.cars, 1, "at once")
    g, c = street(SEDAN)
    c.slots[g.w.TINT] = 0x30000002
    g.run(0.1, true) T.equal(last(g), G.SAY.proving) T.equal(#g.garage.d.cars, 0)
    g.run(10) T.equal(last(g), "The car is in your garage. Save your game to keep it.") T.equal(only(g), c)
    no(g.garage:car(1).mod, "no car of another mod")
    g, c = street(SEDAN)
    c.slots[g.w.TINT] = 0x30000002
    g.w.layer = { [0x30000002] = true }
    keep(g) T.equal(last(g), "This car was changed by another mod: its window tint and 1 other part may not come back. Press E at its wheel to keep it anyway.")
    T.equal(#g.garage.d.cars, 0)
end)

T.test("a part the game did not take is not forgotten when another stands in its slot ; one he bought since is", function()
    for _, bought in ipairs({ false, true }) do
        local g, c = street(SEDAN)
        c.slots[g.w.WHEEL] = 0x20000003
        g.run(0.1, true) g.w.get_out() T.equal(#g.garage.d.cars, 1)
        g.world = function(w) w.layer = { [0x20000003] = true } end
        local spawn
        g.start() spawn = g.w.spawn
        g.w.F["VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE"] = function(e, i) local k = g.w.cars[e] local s = g.w.slot_of[i] if s ~= g.w.WHEEL and k.slots[s] == i then k.slots[s] = nil end end
        g.go(SPOT.x + 8, SPOT.y) g.run(25)
        local n = only(g)
        T.equal(n.slots[g.w.WHEEL], 0x20000001, "its own stands there")
        if bought then n.slots[g.w.WHEEL] = 0x20000004 end
        g.w.get_in(n) g.w.drive(SPOT.x + 40, SPOT.y) g.run(2) g.w.drive(SPOT.x, SPOT.y, nil, SPOT.h) g.run(0.3) g.run(0.1, true)
        T.equal(g.garage:car(1).at, "i")
        local wears = {}
        for _, i in ipairs(G.unpack(g.garage:car(1).items)) do if g.w.slot_of[i] == g.w.WHEEL then wears[#wears + 1] = i end end
        T.equal(#wears, 1, "one part in a slot") T.equal(wears[1], bought and 0x20000004 or 0x20000003)
    end
end)

T.test("another kit, as the police build of a car: the new one is put on it first ; a car on the plain kit says nothing of it", function()
    local g, c = street(SEDAN)
    local badge = 0x40000002
    g.world = function(w) w.kits, w.kit_of = { [0x55] = { 0x5501, 0x5502 }, [0x66] = { 0x6601 } }, { [badge] = 0x66 } end g.world(g.w)
    c.kit, c.slots[g.w.BODY] = 0x66, badge
    g.run(0.1, true) g.w.get_out()
    T.equal(g.garage:car(1).state.preset, 0x6601)
    local was = copy(c)
    local n = again(g)
    T.equal(n.kit, 0x66) T.truthy(same(was, n), "every part") T.equal(g.garage:car(1).state.preset, 0x6601) T.equal(g.w.presets, 1)
    g.run(6) n = again(g) T.equal(n.kit, 0x66, "and the time after")
    local h, d = street(SEDAN)
    h.world = g.world h.world(h.w)
    h.run(0.1, true) h.w.get_out() was = copy(d)
    T.equal(h.garage:car(1).state.preset, 0x5501, "not known yet to be the plain one")
    T.truthy(same(was, again(h))) h.run(6)
    T.equal(h.garage:car(1).state.preset, nil) T.equal(h.w.presets, nil, "no preset is put on")
    T.truthy(same(was, again(h)))
end)

T.test("the roof that is down and the tires that cannot burst come back, after a damage and a repair too", function()
    local g, c = street(SEDAN)
    g.world = function(w) w.opens = { [SEDAN] = true } end g.world(g.w)
    c.roof, c.tough = 2, true
    g.run(0.1, true) g.w.get_out()
    local n = again(g) T.equal(n.roof, 2) T.equal(n.tough, true)
    n.engine = 0.6 g.run(3) T.truthy(g.garage:car(1).state.engine)
    n = again(g) T.equal(n.roof, 2) T.equal(n.tough, true) T.truthy(n.engine < 0.7)
    T.truthy(g.garage:repaired(1)) g.run(1)
    n = again(g) T.equal(n.roof, 2) T.equal(n.tough, true) T.equal(n.engine, 1)
    -- Up again, and ordinary tires: nothing is made up.
    n.roof, n.tough = 0, nil
    g.w.get_in(n) g.w.drive(SPOT.x + 40, SPOT.y) g.run(2) g.w.drive(SPOT.x, SPOT.y, nil, SPOT.h) g.run(0.3) g.run(0.1, true) g.w.get_out()
    n = again(g) T.equal(n.roof or 0, 0) no(n.tough)
end)

T.test("the record: what is new follows the damage, only when there is some ; whole stays whole", function()
    local function there_and_back(state)
        local c = { uid = 1, place = "belville", spot = 1, at = "i", model = SEDAN, plate = "A 1", ptype = 0, state = state, size = "190.500.150", items = Store.pack({ 0x40000001 }) }
        local text = assert(Store.encode({ garages = {}, cars = { c } }, 1, { rev = 1, seen = {} }))
        return assert(Store.decode(text)).cars[1].state, text:match("|0|([%d%.]+)|190")
    end
    local s, text = there_and_back({ dirt = 0.1, inside = 0, mud = 0, fuel = 0.5 })
    T.equal(text, "10.0.0.50", "as before")
    s, text = there_and_back({ dirt = 0.1, inside = 0, mud = 0, fuel = 0.5, engine = 60, body = 80, tires = 9 })
    T.equal(text, "10.0.0.50.60.80.9", "as before")
    s, text = there_and_back({ dirt = 0.1, inside = 0, mud = 0, fuel = 0.5, roof = 1 })
    T.equal(text, "10.0.0.50.100.100.0.0.1.0") T.equal(s.engine, nil) T.equal(s.preset, nil) T.equal(s.roof, 1) T.equal(s.tough, nil)
    s = there_and_back({ dirt = 0.1, inside = 0, mud = 0, fuel = 0.5, engine = 60, body = 80, tires = 9, preset = 4294967294, tough = 1 })
    T.truthy(s.engine == 60 and s.body == 80 and s.tires == 9 and s.preset == 4294967294 and s.roof == nil and s.tough == 1)
end)

local function kept(model)
    local g, c = street(model)
    keep(g) g.w.get_out()
    T.equal(#g.garage.d.cars, 1)
    return g, copy(c), g.blocks[G.SAVE_NAME]
end
T.test("a model that comes late: not said to be missing, looked for every few seconds, the car is there soon after", function()
    local g, was, text = kept(FOREIGN)
    g.start() g.w.models[FOREIGN] = nil g.go(SPOT.x + 8, SPOT.y) g.run(14)
    T.equal(g.garage:status(1), "late") T.equal(g.w.count(), 0)
    g.w.models[FOREIGN] = true g.run(6)
    T.truthy(same(was, only(g)))
    -- Never: missing, and the record is as it was. Back in another session: the car too.
    g.start() g.w.models[FOREIGN] = nil g.go(SPOT.x + 8, SPOT.y) g.run(60)
    T.equal(g.garage:status(1), "unavailable") T.equal(g.blocks[G.SAVE_NAME], text)
    T.truthy(same(was, again(g))) T.equal(g.garage:status(1), "in")
end)

T.test("a mod put another model under the same name: said, never on a place it does not fit, and the record stays", function()
    for _, k in ipairs({ { half = { 1.0, 2.6, 1.0 }, says = "another shape", made = true }, { half = { 1.6, 4.5, 2 }, says = "too big for its place", made = false } }) do
        local g, was, text = kept(SEDAN)
        g.world = function(w) w.half = { [SEDAN] = k.half } end
        g.start() g.go(SPOT.x + 8, SPOT.y) g.run(50)
        T.equal(heard(g, k.says), 1, "once") T.equal(g.w.count(), k.made and 1 or 0)
        T.equal(g.garage:status(1), k.made and "in" or "changed") T.equal(g.blocks[G.SAVE_NAME], text)
        g.world = nil
        T.truthy(same(was, again(g)), "the mod is gone: as before")
    end
    local g, was, text = kept(FOREIGN)
    g.start() for _, k in ipairs({ "CAR", "BIKE", "QUADBIKE" }) do g.w.F["VEHICLE::IS_THIS_MODEL_A_" .. k] = function() return false end end
    g.go(SPOT.x + 8, SPOT.y) g.run(30)
    T.equal(g.w.count(), 0) T.equal(g.garage:status(1), "changed") has(last(g), "no car any more") T.equal(g.blocks[G.SAVE_NAME], text)
    T.truthy(same(was, again(g)))
end)

T.test("another save is loaded: what was asked or found missing in the last one is over", function()
    local g, c = street(FOREIGN)
    g.w.layer = { [0x13000005] = true }
    c.slots[g.w.P3] = 0x13000005
    local s = g.snapshot()
    keep(g) has(last(g), "may not come back")
    g.load(s) g.run(1)
    g.run(0.1, true) T.equal(#g.garage.d.cars, 0, "tried again first") T.equal(last(g), G.SAY.proving)
end)
