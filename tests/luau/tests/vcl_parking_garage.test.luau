-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Scenario A with the real garages: one street, one table of cars, played by vcl_garage (its rules, its records, its calls) and by
-- vcl_parking together, in the order of vcl.luau.
local T = require("vise_test")
local okG, Play = pcall(require, "vcl_garage_game")
local okP, Plan = pcall(require, "vcl_parking_plan")
if not okG or not okP then
    T.test("no garages with parkings in this tree", function() T.truthy(true, "nothing to play") end)
    return
end
local L = require("vcl_parking_world")
local Buildings = require("vcl_buildings")
local Lift = require("vcl_lift")
local Listings = require("vcl_listings")
local Methods = require("vcl_methods")
local Parking = require("vcl_parking")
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
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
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
local function to_cabin(w)
    local pk = w.parking.inside
    w.me.x, w.me.y = Shell.world(Shell.axes(pk.cabin), 0, -2.5, 0)
    w.me.z = pk.frame.z + 1
    T.truthy(w.turn(13, function() return w.hint == "E   Call the lift" end), "the button: " .. why(w))
    w.key()
    T.truthy(w.turn(4, function() return w.parking.lift:open() end), "its doors")
    local x, y, z, h = Lift.stand(pk.cabin)
    w.me = { x = x, y = y, z = z, h = h }
    w.turn(0.1)
    T.truthy(w.hint == "E   Choose a floor", "in the cabin: " .. why(w))
    w.key()
    T.truthy(w.asked ~= nil, "the panel")
end
local function home_door(w)
    local h = w.list[1]
    local x, y = Shell.world(Shell.axes(Remote.shell_frame(h)), 0, 0.6, 0)
    w.me = { x = x, y = y, z = Remote.floor(h) + 1, h = h.heading + math.pi }
    T.truthy(w.turn(3, function() return w.rhint ~= nil end), "the way out: " .. why(w))
    w.key()
    T.truthy(w.asked ~= nil, "its panel")
end
-- By the lobby of his floor and his front door.
local function home(w)
    if not w.turn(25, function() return w.parking.at == "level" and w.parking.trip == nil and w.parking.inside.of ~= nil end) then return false end
    if not L.at_door(w, w.home) or not w.turn(25, function() return string.find(w.hint or "", "^E   Enter ") ~= nil end) then return false end
    w.key()
    return w.turn(10, function() return w.remote.inside == w.home and w.remote.job == nil and w.parking.trip == nil end)
end
local function down(w)
    home_door(w)
    T.truthy(L.pick(w, "Lobby"), "the lobby is a row")
    T.truthy(w.turn(25, function() return w.parking.at == "level" and w.parking.trip == nil end), "in the lobby: " .. why(w))
    to_cabin(w)
    T.truthy(L.pick(w, "Parking"), "the parking is a row")
    T.truthy(w.turn(30, function() return w.parking.at == "level" and w.parking.trip == nil end), "below again: " .. why(w))
end
local function his(w, uid)
    local found = nil
    for e in pairs(w.g.w.cars) do if w.g.garage:uid_of(e) == uid then T.truthy(found == nil, "one car for one record") found = e end end
    return found
end

T.test("scenario A with the real garages: in, parked, kept, home, back, and out with the same car", function()
    local w = street()
    local g = w.g
    local c, pk = drive_in(w)
    T.truthy(pk.standing and g.garage:may_enter(pk.id) == true, "the garages know this level, a place of it comes with the home")
    local mine = nil
    for n, b in pairs(g.garage:bays(pk.id)) do if b.state == "free" then mine = n end end
    T.truthy(mine ~= nil, "a free place of his")
    onto(c, pk.spots[mine])
    T.truthy(w.turn(2, function() return g.hint == "E   Keep this car here" end), "the key on his place: " .. why(w))
    w.key()
    local uid = g.garage:uid_of(c.handle)
    T.truthy(uid ~= nil and g.garage:car(uid).place == pk.id and g.garage:car(uid).spot == mine, "a record")
    local plate, look = c.plate, Play.copy(c)
    w.turn(0.5)
    w.rise()
    to_cabin(w)
    local rows = L.read(w)
    T.truthy(L.pick(w, w.list[1].name), "his home is a row: " .. rows)
    T.truthy(home(w), "home: " .. why(w))
    w.turn(2)
    T.truthy(w.parking.up == nil and count(g.w.cars) == 0 and #g.garage:cars(pk.id) == 1, "the level is gone, the car is a record: " .. count(g.w.cars))
    for _, s in ipairs(w.notes) do T.truthy(s ~= Parking.LOOSE, "nothing to warn of") end
    -- Back: the level first, then his car, made again on its place.
    down(w)
    T.truthy(w.turn(12, function() local e = his(w, uid) return e ~= nil and not g.w.cars[e].hidden and g.garage:status(uid) == "in" end), "his car is there: " .. tostring(g.garage:status(uid)))
    local again = g.w.cars[his(w, uid)]
    T.truthy(again.plate == plate and Play.same(look, again) and math.abs(again.x - pk.spots[mine].x) < 0.1, "the same, on its place")
    w.sit(again)
    local gx, gy, _, gh = Plan.at(pk.plan, pk.frame, pk.plan.gate)
    again.x, again.y, again.h = gx - math.sin(gh) * 4, gy + math.cos(gh) * 4, gh + math.pi
    T.truthy(w.turn(2, function() return w.hint == "E   Drive out" end), "the gate: " .. why(w))
    w.turn(2.6)
    w.key()
    T.truthy(w.turn(8, function() return w.parking.inside == nil and w.parking.trip == nil end), "out: " .. why(w))
    w.turn(5)
    T.truthy(w.seat == again.handle and math.abs(again.z - GROUND - 0.6) < 0.2 and g.garage:uid_of(again.handle) == uid and g.garage:status(uid) == "out", "at the wheel in the street, the car is out: " .. tostring(g.garage:status(uid)))
    T.truthy(next(w.parking.build.shells) == nil and count(g.w.cars) == 1 and #g.garage:cars() == 1, "one car, one record, no level")
    T.truthy(not w.fell and not w.both and w.lost == nil and w.longest < 2, "nobody and nothing fell, never long in the dark: " .. w.longest)
    -- In again, on its place again, and the game stops while he is below: the record is there.
    w.turn(1)
    local a = w.site.access
    again.x, again.y = a.x + 40, a.y
    w.turn(0.5)
    again.x, again.y, again.h = a.x, a.y, a.h
    T.truthy(w.turn(3, function() return w.hint == "E   Drive in" end), "at the access again: " .. why(w))
    w.key()
    T.truthy(w.turn(12, function() return w.parking.inside ~= nil and w.parking.trip == nil end), "in again: " .. why(w))
    onto(again, pk.spots[mine])
    T.truthy(w.turn(2, function() return g.hint == "E   Put the car back" end), "its key: " .. why(w))
    w.key()
    g.start()
    T.equal(#g.garage:cars(pk.id), 1)
end)

T.test("he forgets the key: the car on his place is kept when the lift goes", function()
    local w = street()
    local c, pk = drive_in(w)
    for n, b in pairs(w.g.garage:bays(pk.id)) do if b.state == "free" then onto(c, pk.spots[n]) end end
    w.turn(0.3)
    w.rise()
    to_cabin(w)
    T.truthy(L.pick(w, "Street"), "up")
    T.truthy(w.turn(20, function() return w.parking.inside == nil and w.parking.trip == nil end), "in the street: " .. why(w))
    w.turn(3)
    T.truthy(#w.g.garage:cars(pk.id) == 1 and count(w.g.w.cars) == 0 and w.notes[1] == "Your car is kept here.", "one record, no car in the void: " .. why(w))
end)

-- 30 Dec 2026, in the game: a car half a second old, still hidden by the game, was taken for one half made when a save was loaded.
T.test("a car that nobody knows and that is hidden: taken away only when it stays so, never the moment the game puts it there", function()
    local w = street()
    local c, pk = drive_in(w)
    onto(c, pk.spots[4])
    w.turn(0.3)
    w.rise()
    local e = w.g.w.spawn(c.model, pk.spots[3].x, pk.spots[3].y, pk.spots[3].z, 0).handle
    w.port.unseen = function(q) return q == e and w.hidden end
    w.hidden, w.parking.netted = true, {}
    w.turn(3) T.truthy(w.g.w.cars[e] ~= nil, "three seconds: it is still there")
    w.hidden = false
    w.turn(20) T.truthy(w.g.w.cars[e] ~= nil, "seen since: it stays, whoever it belongs to")
    w.hidden = true
    w.parking.netted = {}
    w.turn(3) T.truthy(w.g.w.cars[e] ~= nil, "hidden again: the count starts again")
    w.turn(20) T.truthy(w.g.w.cars[e] == nil, "hidden all that time, nobody knows it: it goes")
end)

T.test("a car of another mod is tried behind the shut doors, then kept", function()
    local w = street()
    -- (the game says it is a car, the list of its own models does not have it)
    for _, k in ipairs({ "CAR", "BIKE", "QUADBIKE" }) do w.g.w.F["VEHICLE::IS_THIS_MODEL_A_" .. k] = function() return k == "CAR" end end
    local c, pk = drive_in(w, Play.FOREIGN)
    for n, b in pairs(w.g.garage:bays(pk.id)) do if b.state == "free" then onto(c, pk.spots[n]) end end
    w.turn(0.3)
    w.rise()
    to_cabin(w)
    L.pick(w, "Street")
    T.truthy(w.turn(30, function() return w.parking.inside == nil and w.parking.trip == nil end), "in the street: " .. why(w))
    w.turn(3)
    T.truthy(L.logged(w, "KEEP|ocean|proving") and #w.g.garage:cars(pk.id) == 1 and count(w.g.w.cars) == 0, "kept, its copy gone: " .. table.concat(w.logs, "; ") .. table.concat(w.g.logs, "; ", math.max(1, #w.g.logs - 8)))
    for _, s in ipairs(w.notes) do T.truthy(s ~= Parking.LOOSE, "not warned") end
end)

local function goes_up(w)
    w.turn(0.3)
    w.rise()
    to_cabin(w)
    L.pick(w, "Street")
    T.truthy(w.turn(20, function() return w.parking.inside == nil and w.parking.trip == nil end), "in the street")
    w.turn(3)
end
T.test("on a place that is not his, or in the lane: it is put on the nearest free one of his, and he is told which", function()
    for _, how in ipairs({ "other", "lane", "beside" }) do
        local w = street()
        local c, pk = drive_in(w)
        local free
        for n, b in pairs(w.g.garage:bays(pk.id)) do
            if b.state == "free" then free = n elseif how == "other" then onto(c, pk.spots[n]) end
        end
        T.truthy(free, "one place comes with the home")
        if how == "beside" then
            local s = pk.spots[free]
            onto(c, { x = s.x + math.cos(s.h) * 1.4, y = s.y + math.sin(s.h) * 1.4, z = s.z, h = s.h + 0.2 })
        end
        goes_up(w)
        local kept = w.g.garage:cars(pk.id)
        T.truthy(#kept == 1 and kept[1].spot == free and count(w.g.w.cars) == 0, how .. ": one record, no car in the void: " .. why(w))
        T.truthy(#w.notes == 1 and w.notes[1] == "Your car is kept at your place " .. free .. ".", how .. ": " .. tostring(w.notes[1]))
    end
end)
local function his_place(w, pk) for n, b in pairs(w.g.garage:bays(pk.id)) do if b.state == "free" then return n end end end
-- Two cars in the lane, one place: the one that cannot be kept must not take it from the other.
T.test("a wreck, or a car that is refused once it was moved, does not take the only place from the next one", function()
    for _, how in ipairs({ "wreck", "refused" }) do
        local w = street()
        local c, pk = drive_in(w)
        local free, port = his_place(w, pk), w.g.garage.port
        -- (both on the level, away from his place)
        local ax, far = Shell.axes(pk.frame), {}
        for _, k in ipairs({ { -5, 3 }, { 5, 3 }, { -5, 8.5 }, { 5, 8.5 } }) do
            local qx, qy = Shell.world(ax, k[1], k[2], 0)
            far[#far + 1] = { x = qx, y = qy, h = pk.frame.heading + 1.5, d = (qx - pk.spots[free].x) ^ 2 + (qy - pk.spots[free].y) ^ 2 }
        end
        table.sort(far, function(p, q) return p.d > q.d end)
        onto(c, far[2])
        local bad = w.g.w.spawn(Play.SEDAN, far[1].x, far[1].y, c.z, far[1].h)
        bad.speed = 0
        local x, y = bad.x, bad.y
        local dead, look = port.dead, port.look
        if how == "wreck" then port.dead = function(e) return e == bad.handle or dead(e) end
        else port.look = function(e, ...) if e == bad.handle then return nil, "parts" end return look(e, ...) end end
        -- (the bad one is looked at first)
        local loose = w.parking._loose
        function w.parking:_loose(...)
            local cars, people = loose(self, ...)
            if cars then table.sort(cars, function(a) return a.e == bad.handle end) end
            return cars, people
        end
        goes_up(w)
        local kept = w.g.garage:cars(pk.id)
        T.truthy(#kept == 1 and kept[1].spot == free, how .. ": the good one is kept: " .. why(w))
        T.truthy(w.g.w.cars[bad.handle] ~= nil and math.abs(bad.x - x) < 0.01 and math.abs(bad.y - y) < 0.01, how .. ": the other is where he left it: " .. why(w))
        T.equal(w.notes[#w.notes], Parking.LOOSE, how)
    end
end)
-- What stands there may be a car of his already: half made and hidden when a save was loaded, put there again by the game, or just made.
T.test("a car that is his already is never kept a second time", function()
    for _, how in ipairs({ "hidden", "again", "making" }) do
        local w = street()
        local c, pk = drive_in(w)
        local G = w.g.garage
        T.truthy(G:buy(pk.id, "place"), "a second place")
        local n = his_place(w, pk)
        local s = pk.spots[n]
        onto(c, s)
        w.turn(0.5)
        w.press = true w.turn(0.05)
        T.truthy(#G:cars(pk.id) == 1, "kept: " .. why(w))
        w.port.unseen = function(e) return w.g.w.cars[e] ~= nil and w.g.w.cars[e].hidden == true end
        local twin = w.g.w.spawn(Play.SEDAN, s.x - math.sin(s.h) * 1.5, s.y + math.cos(s.h) * 1.5, c.z, s.h)
        twin.speed = 0
        if how == "hidden" then twin.hidden = true else twin.slots, twin.plate = table.clone(c.slots), c.plate end
        if how == "making" then
            -- (its making is over, and the garages have not been told yet)
            twin.plate, twin.slots = "NEW 1", table.clone(c.slots)
            local l = G.live[1]
            G.live[1] = { step = "making", t = 0, ticket = 987654 }
            local e = G:aside(twin.handle, pk.id, function(...) return w.port.near(2, ...) end)
            T.equal(e, nil, "it waits to know")
            G.live[1] = l
        else
            goes_up(w)
            T.truthy(#G:cars() == 1, how .. ": one record: " .. #G:cars() .. why(w))
        end
    end
end)
T.test("the only free place has another car across it: nothing is put into it", function()
    local w = street()
    local c, pk = drive_in(w)
    local s = pk.spots[his_place(w, pk)]
    w.rise() w.turn(0.1)
    onto(c, { x = s.x - math.sin(s.h) * 5, y = s.y + math.cos(s.h) * 5, h = s.h + 1.5 })
    local x, y = c.x, c.y
    local other = w.g.w.spawn(Play.SEDAN, s.x + math.cos(s.h) * 1.9, s.y + math.sin(s.h) * 1.9, c.z, s.h + math.pi / 2)
    other.speed = 0
    local near = function(...) return w.port.near(2, ...) end
    T.equal(w.g.garage:aside(c.handle, pk.id, near), nil, "it would stand in the other one")
    T.truthy(c.x == x and c.y == y)
    T.truthy(w.g.garage:aside(other.handle, pk.id, near), "it is itself all that stands there")
end)
T.test("in the lane and no place of his is free, or somebody sits in it: he is told, and the car waits, held", function()
    for _, how in ipairs({ "full", "sat" }) do
        local w = street()
        local c, pk = drive_in(w)
        local G = w.g.garage
        if how == "full" then function G:aside() return nil end else w.g.garage.port.occupied = function() return true end end
        for n, b in pairs(G:bays(pk.id)) do if b.state ~= "free" then onto(c, pk.spots[n]) end end
        goes_up(w)
        T.truthy(#w.notes == 1 and w.notes[1] == Parking.LOOSE and #G:cars() == 0 and count(w.g.w.cars) == 1 and c.held and c.z < 0, how .. ", told once: " .. why(w))
    end
end)

T.test("a plan drawn in the Studio waits for the level to go, and is there after a restart", function()
    local okL, Link = pcall(require, "vcl_parking_link")
    local w = street()
    local g = w.g
    w.turn(1)
    local pk = w.parking.mine[1]
    T.truthy(pk ~= nil, "his: " .. why(w))
    if not okL then return end
    local store = {}
    local text = Plan.encode(Plan.get("modern8"))
    store[Link.ORDERS] = { mode = "real", plans = { [pk.id] = text } }
    local texts = require("vcl_parking_texts").new({ link = Link, plan = Plan, mode = "real", get = function(k) return store[k] end, set = function(k, v) store[k] = v return true end,
        list = function() return w.parking:parkings() end, bays = function(id) return g.garage:bays(id) end, own = function(id) return (g.garage:may_enter(id)) == true end,
        busy = function(id) return w.parking:busy(id) end, log = function(s) w.logs[#w.logs + 1] = s end })
    w.parking:follow(texts)
    local _, inside = drive_in(w)
    T.truthy(inside.plan == pk.plan, "the ready-made one for now")
    texts:look()
    T.truthy(w.turn(60, function() return not texts:busy() and texts.orders == nil end), "looked at bit by bit")
    T.truthy(store[Link.STATUS] and string.find(store[Link.STATUS][pk.id], "^waiting"), "the level stands: " .. tostring(store[Link.STATUS] and store[Link.STATUS][pk.id]))
    local c = g.w.cars[w.seat]
    local gx, gy, _, gh = Plan.at(pk.plan, pk.frame, pk.plan.gate)
    c.x, c.y, c.h = gx - math.sin(gh) * 4, gy + math.cos(gh) * 4, gh + math.pi
    w.turn(3)
    w.key()
    T.truthy(w.turn(8, function() return w.parking.inside == nil and w.parking.trip == nil end), "out: " .. why(w))
    T.truthy(w.turn(15, function() return #w.parking.mine[1].spots == #Plan.get("modern8").bays end), "the plan of the Studio: " .. tostring(store[Link.STATUS][pk.id]))
    T.truthy(string.find(store[Link.STATUS][pk.id], "^applied") and store[Link.KEY] and store[Link.KEY].parkings[pk.id], "the Studio is told")
    -- After a restart the plan is looked at again before the parking is told of.
    local w2 = street()
    w2.parking.refreshed = nil
    w2.parking:follow(require("vcl_parking_texts").new({ link = Link, plan = Plan, mode = "real", get = function(k) return store[k] end, set = function(k, v) store[k] = v return true end,
        list = function() return w2.parking:parkings() end, bays = function(id) return w2.g.garage:bays(id) end, own = function() return true end, busy = function() end, log = function() end }))
    w2.parking.dirty = true
    w2.turn(0.2)
    T.truthy(#w2.parking:parkings() == 0, "not told yet")
    T.truthy(w2.turn(60, function() return #w2.parking.mine > 0 end) and #w2.parking.mine[1].spots == #Plan.get("modern8").bays, "then as drawn")
end)

T.test("a plan the Studio left is read once the save is there: a start loads twice, and it was refused and lost between the two", function()
    local Link = require("vcl_parking_link")
    local w = street()
    w.turn(1)
    local g, pk = w.g, w.parking.mine[1]
    local store, there = {}, false
    store[Link.ORDERS] = { mode = "real", plans = { [pk.id] = Plan.encode(Plan.get("modern8")) } }
    local texts = require("vcl_parking_texts").new({ link = Link, plan = Plan, mode = "real", get = function(k) return store[k] end, set = function(k, v) store[k] = v return true end,
        list = function() return w.parking:parkings() end, bays = function(id) return g.garage:bays(id) end,
        own = function(id) return there == true and (g.garage:may_enter(id)) == true end, loaded = function() return there end,
        busy = function() return nil end, log = function() end })
    texts:look()
    w.turn(60, function() texts:step(0.05) return not texts:busy() end)
    texts:step(0.05)
    T.truthy(not texts:busy() and texts:waits(), "it waits for the save")
    T.truthy(store[Link.ORDERS].plans[pk.id] and store[Link.STATUS] == nil, "nothing was refused, the plan is still in the box")
    there = true
    texts:step(0.05)
    T.truthy(store[Link.STATUS] and string.find(tostring(store[Link.STATUS][pk.id]), "^applied"), "then it is taken: " .. tostring(store[Link.STATUS] and store[Link.STATUS][pk.id]))
    T.truthy(not texts:waits())
    -- A damaged save is only read: the box stays as it was left.
    store[Link.ORDERS], store[Link.STATUS], there = { mode = "real", plans = { [pk.id] = Plan.encode(Plan.get("compact4")) } }, nil, "never"
    texts:look()
    w.turn(60, function() texts:step(0.05) return not texts:busy() end)
    texts:step(0.05)
    T.truthy(not texts:waits() and store[Link.ORDERS].plans[pk.id] ~= nil and store[Link.STATUS] == nil, "left for later")
end)

T.test("the place that comes with a home is one a car drives into in one turn ; the next ones bought too", function()
    local first = { compact4 = 3, modern8 = 3 }
    for _, id in ipairs(Plan.presets()) do
        local plan = Plan.get(id)
        if plan.drive and #plan.bays > 2 then
            local spots = Plan.spots(plan, { x = 0, y = 0, z = 0, heading = 0 })
            Parking.turns(plan, spots)
            local some = 0
            for i, b in ipairs(plan.bays) do
                local a = math.rad(plan.drive.yaw)
                local ahead = (b.x - plan.drive.x) * -math.sin(a) + (b.y - plan.drive.y) * math.cos(a)
                T.equal(spots[i].near ~= nil, ahead < Parking.TURNING, id .. " " .. b.n)
                if not spots[i].near then some = some + 1 end
            end
            T.truthy(some >= 2, id .. ": places to turn into")
        end
        T.wait(1)
    end
    for id, n in pairs(first) do
        local w = street(id) w.turn(1)
        local g = select(2, next(w.g.garage.d.garages))
        T.truthy(g and g.own, id .. " " .. why(w))
        T.equal(next(g.own), n, id)
        local free = w.g.garage:_nobody(w.g.garage.parks[1])
        T.equal(free[1], n + 1, id)
        local by = w.g.garage.parks[1].by
        for i = 2, #free do T.truthy((by[free[i - 1]].near or 0) <= (by[free[i]].near or 0), id) end
    end
end)
