-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The workshop bay and the stations, bought while he stands in the level (vcl_workshop_fit): with the real garages, on the street of
-- vcl_parking_garage.test.
local T = require("vise_test")
local Play = require("vcl_garage_game")
local Plan = require("vcl_parking_plan")
local L = require("vcl_parking_world")
local Buildings = require("vcl_buildings")
local Listings = require("vcl_listings")
local Methods = require("vcl_methods")
local Remote = require("vcl_remote")
local Shell = require("vcl_shell")

local GROUND = 12.27
-- Both games on the same street. preset: the level under it.
local function street(preset)
    local g = Play.game({ parkings = true, floor = GROUND })
    g.start()
    g.own("suburban")
    local homes = {}
    for _, id in ipairs({ "suburban", "starter", "villa" }) do                     -- the same three as the garages' game
        local l = Listings.get(id)
        assert(Remote.create(homes, assert(Methods.spot(Buildings.get(l.site), l.door)), { w = l.w, d = l.d, site = l.site }))
    end
    local h = homes[1]
    local site = { key = "ocean", name = "Ocean View Parking", preset = preset or "compact4", included = 1, access = { x = h.x + 30, y = h.y + 30, z = GROUND, h = 0.7 },
        foot = { x = h.x + 42, y = h.y + 30, z = GROUND, h = 0 } }
    local w
    w = L.world({ ground = GROUND, plans = Plan, data = require("vcl_parking_plan_data"), delay = 0.02, homes = homes, cars = g.w.cars, garage = g.garage,
        owns = function(id) return g.core:owns(id) end, site_of = function(q) return (q == homes[1] or q == homes[2]) and site or nil end })
    for _, r in ipairs(w.rows) do r.may = g.core:owns(r.id) end
    w.parking:watch(g.garage)
    w.port.driving = function() local c = w.seat and g.w.cars[w.seat] return c and w.seat or nil end
    w.me = { x = site.access.x, y = site.access.y - 10, z = GROUND + 1, h = 0 }
    w.g, w.site = g, site
    local function both()
        local p = g.w.player
        p.x, p.y, p.z, p.h, p.car = w.me.x, w.me.y, w.me.z, w.me.h or 0, w.seat
        g.parkings = w.parking:parkings()
        g.w.levels = {}
        local up = w.parking.up
        if up and up.standing then g.w.levels[1] = { id = up.id, x = up.frame.x, y = up.frame.y, z = up.frame.z, r = 60 } end
    end
    function w.turn(seconds, stop)
        for _ = 1, math.floor(seconds / 0.05 + 0.5) do
            T.wait(1)
            local press = w.press == true
            both()
            w.tick(0.05)
            both()
            g.w.tick(0.05)
            g.core:sync(0.05)
            g.pay:tick()
            g.garage:tick(0.05, press and not w.parking:has_key())
            for e, c in pairs(g.w.cars) do if c.z < GROUND - 1 and not c.hidden and not c.frozen and not c.held and not (w.parking.up and w.parking.up.standing) then w.lost = e end end
            if stop and stop() then return true end
        end
        return stop == nil
    end
    function w.key() w.press = true w.turn(0.05) end
    function w.sit(c) w.seat = c.handle c.driver = g.w.me w.me.x, w.me.y, w.me.z = c.x, c.y, c.z end
    function w.rise() local c = g.w.cars[w.seat] c.driver, w.seat = nil, nil w.me.x = c.x + 1.6 end
    return w
end
local function why(w) return table.concat(w.logs, " ; ", math.max(1, #w.logs - 5)) .. " | " .. table.concat(w.notes, " ; ") .. " | " .. tostring(w.parking.said) .. " | " .. tostring(w.g.hint) end
local function drive_in(w, model)
    local a = w.site.access
    local c = w.g.w.spawn(model or Play.SEDAN, a.x, a.y, GROUND + 0.6, a.h)
    c.speed = 0
    w.sit(c)
    T.truthy(w.turn(3, function() return w.hint == "E   Drive in" end), "at the access: " .. why(w))
    w.key()
    T.truthy(w.turn(12, function() return w.parking.inside ~= nil and w.parking.trip == nil end), "in: " .. why(w))
    return c, w.parking.inside
end
local function onto(c, s) c.x, c.y, c.h = s.x, s.y, s.h end
local function dressing(w, station)
    local s, there, asked = w.parking.build.shells[w.parking.inside.id], 0, 0
    for _, ob in ipairs(s.objs) do if ob.it.station == station and w.objects[ob.e] then there = there + 1 end end
    for _, it in ipairs(s.list) do if it.station == station then asked = asked + 1 end end
    return there, asked, #s.objs
end
local function below(preset)
    local w = street(preset)
    local c, pk = drive_in(w)
    for n, b in pairs(w.g.garage:bays(pk.id)) do if b.state == "free" then onto(c, pk.spots[n]) end end
    w.turn(0.3)
    w.key()
    w.rise()
    local gx, gy = Plan.at(pk.plan, pk.frame, { x = 0, y = pk.plan.d / 2 })
    w.me.x, w.me.y, w.me.z = gx, gy, pk.frame.z + 1
    w.turn(2)
    return w, pk, c
end

T.test("he buys the Private Workshop Bay below: its corner is dressed at once, and nothing else moves", function()
    local w, pk = below("industrial6")
    local g = w.g
    T.equal(dressing(w, "workshop"), 0, "nothing before")
    local s, first = w.parking.build.shells[pk.id], {}
    for _, ob in ipairs(s.objs) do first[ob.e] = true end
    local before = #s.objs
    g.money = 1000000
    T.truthy(g.garage:buy(pk.id, "workshop"))
    T.truthy(w.turn(6, function() local n, all = dressing(w, "workshop") return n >= 12 and n == all end), "there: " .. dressing(w, "workshop") .. " " .. why(w))
    T.truthy(w.parking.build.shells[pk.id] == s and w.parking.trip == nil and w.parking.inside == pk, "the level is the same one, he stands where he was")
    local kept = 0
    for _, ob in ipairs(s.objs) do if first[ob.e] then kept = kept + 1 end end
    T.equal(kept, before, "every piece of before is the same object")
    T.truthy(w.most <= 270, "objects: " .. w.most)
    T.truthy(not w.fell and #w.notes <= 1, "nobody fell: " .. why(w))
    -- The key at the tools answers.
    w.turn(2)
    T.truthy(L.logged(w, "PARKING|FIT|ocean|workshop7"), why(w))
    -- A station next: one more corner, the first one stays.
    local tools = dressing(w, "workshop")
    T.truthy(g.garage:buy(pk.id, "repair"))
    T.truthy(w.turn(6, function() return dressing(w, "repair") >= 4 end), "the repair station: " .. why(w))
    T.equal(dressing(w, "workshop"), tools)
end)

T.test("it waits while he stands where it goes, and comes when he steps aside", function()
    local w, pk = below("industrial6")
    local x, y = Plan.at(pk.plan, pk.frame, Plan.corners(pk.plan)[1].units[1])
    local mx, my = w.me.x, w.me.y
    w.me.x, w.me.y = x, y
    w.g.money = 1000000
    T.truthy(w.g.garage:buy(pk.id, "workshop"))
    w.turn(4)
    T.equal(dressing(w, "workshop"), 0, "not on him")
    w.me.x, w.me.y = mx, my
    T.truthy(w.turn(6, function() local n, all = dressing(w, "workshop") return n >= 12 and n == all end), "then all of it: " .. why(w))
end)

T.test("it goes with the sale, and is there at the next way in when it is still his", function()
    local w, pk, c = below("industrial6")
    local g = w.g
    g.money = 1000000
    T.truthy(g.garage:buy(pk.id, "workshop"))
    w.turn(5)
    T.truthy(dressing(w, "workshop") >= 12)
    -- Out and in again: made with the level.
    w.sit(c)
    local gx, gy, _, gh = Plan.at(pk.plan, pk.frame, pk.plan.gate)
    c.x, c.y, c.h = gx - math.sin(gh) * 4, gy + math.cos(gh) * 4, gh + math.pi
    w.turn(3)
    w.key()
    T.truthy(w.turn(8, function() return w.parking.inside == nil and w.parking.trip == nil end), "out: " .. why(w))
    w.turn(6)
    T.truthy(next(w.parking.build.shells) == nil, "no level, no piece of it")
    for _, ob in pairs(w.objects) do T.truthy(ob.model ~= "prop_am_shelf_tyres_03a", "nothing left in the ground") end
    local a = w.site.access
    c.x, c.y = a.x + 40, a.y
    w.turn(0.5)
    c.x, c.y, c.h = a.x, a.y, a.h
    T.truthy(w.turn(3, function() return w.hint == "E   Drive in" end), "at the access again: " .. why(w))
    w.key()
    T.truthy(w.turn(12, function() return w.parking.inside ~= nil and w.parking.trip == nil end), "in again: " .. why(w))
    T.truthy(w.turn(6, function() return dressing(w, "workshop") >= 12 end), "there with the level")
    -- The place and its works are no longer his (what a sale leaves: vcl_garage).
    local own = g.garage.d.garages[w.parking.inside.id]
    own.workshop = nil
    own.own[7] = nil
    T.truthy(w.turn(4, function() local n, all = dressing(w, "workshop") return n == 0 and all == 0 end), "gone: " .. why(w))
    w.turn(3)
    for _, ob in pairs(w.objects) do T.truthy(ob.model ~= "prop_am_shelf_tyres_03a", "taken away for good") end
    T.truthy(w.parking.build.shells[w.parking.inside.id].missed == 0 and w.parking.inside.standing)
end)

T.test("the stations in a small parking: seen when they are bought", function()
    local w, pk = below("compact4")
    w.g.money = 1000000
    for _, what in ipairs({ "repair", "paint", "custom" }) do
        T.equal(dressing(w, what), 0)
        T.truthy(w.g.garage:buy(pk.id, what))
        T.truthy(w.turn(6, function() return dressing(w, what) >= 2 end), what .. ": " .. why(w))
    end
end)

T.test("equipment he drew in VCL Studio: not in the level before it is bought, there at once when it is, and it stays after that", function()
    local p = Plan.get("industrial6")
    local was = p.items
    p.items = { { "wash", 9, 11.5, 0, 180 }, { "hoist", -10.5, 9, 0, 0 }, { "bucket", 8.2, 11.6, 0, 0 } }
    local ok, err = pcall(function()
        local w, pk = below("industrial6")
        local g = w.g
        g.money = 1000000
        local function there(model)
            for _, ob in ipairs(w.parking.build.shells[pk.id].objs) do if ob.it.model == model and w.objects[ob.e] then return true end end
            return false
        end
        T.truthy(there("prop_am_bucket_02a"), "what is free is there")
        T.truthy(not there("prop_am_hose_stand_01") and not there("prop_am_engine_hoist_01a"), "what is not bought is not")
        T.equal(#g.garage:drawn(pk.id), 2)
        T.equal(g.garage:price(pk.id, "gearlocker"), nil, "not in the plan: not sold")
        T.truthy(g.garage:buy(pk.id, "gearwash"))
        T.truthy(w.turn(6, function() return there("prop_am_hose_stand_01") end), "it comes: " .. why(w))
        T.truthy(not there("prop_am_engine_hoist_01a"), "only that one")
        T.truthy(not w.fell and w.parking.inside == pk)
    end)
    p.items = was
    if not ok then error(err, 0) end
end)
return nil
