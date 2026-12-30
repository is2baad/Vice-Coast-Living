-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The parking of a building: in and out by car, its lift, and everything that can go wrong on the way, in a simulated street.
local T = require("vise_test")
local L = require("vcl_parking_world")
local Lift = require("vcl_lift")
local Remote = require("vcl_remote")
local Parking = require("vcl_parking")

local CAR = L.CAR
local A = L.SITE.access
local function run(w, seconds, stop)
    for k = 1, math.floor(seconds / 0.05 + 0.5) do
        if k % 8 == 0 then T.wait(1) end
        w.tick(0.05)
        if stop and stop() then return true end
    end
    return stop == nil
end
local function press(w) w.press = true w.tick(0.05) end
-- From the lobby the lift opened on, by the front door of a home, into it.
local function by_door(w, id)
    T.truthy(run(w, 25, function() return w.parking.at == "level" and w.parking.trip == nil and w.parking.inside.of ~= nil end), "the lobby: " .. tostring(w.logs[#w.logs]))
    T.truthy(w.remote.inside == nil and L.at_door(w, id), "in the lobby, not in the home")
    T.truthy(run(w, 25, function() return string.find(w.hint or "", "^E   Enter ") ~= nil end), "the key at his door: " .. tostring(w.hint))
    press(w)
    T.truthy(run(w, 10, function() return w.remote.inside == id and w.remote.job == nil and w.parking.trip == nil end), "he is home: " .. table.concat(w.logs, " ; ", math.max(1, #w.logs - 5)))
end
local function arrive(w)
    w.car(CAR, A.x, A.y, A.h)
    w.seat = CAR
    run(w, 0.2)
end
local function drive_in(w)
    arrive(w)
    T.truthy(w.hint == "E   Drive in", "the key is offered at the access: " .. tostring(w.hint))
    press(w)
    T.truthy(run(w, 8, function() return w.parking.inside ~= nil and w.parking.trip == nil end), "he is in: " .. tostring(w.logs[#w.logs]))
end
local function to_cabin(w)
    local pk = w.parking.inside
    w.seat = nil
    local x, y, z = Lift.button(pk.cabin)
    w.me = { x = x - 0.8, y = y, z = pk.frame.z + 1, h = 0 }
    -- (straight before the doorway)
    local ax = require("vcl_shell").axes(pk.cabin)
    w.me.x, w.me.y = require("vcl_shell").world(ax, 0, -1, 0)
    T.truthy(run(w, 13, function() return w.hint == "E   Call the lift" end), "the button: " .. tostring(w.hint))
    press(w)
    T.truthy(run(w, 4, function() return w.parking.lift:open() end), "its doors open")
    local cx, cy, cz, ch = Lift.stand(pk.cabin)
    w.me = { x = cx, y = cy, z = cz, h = ch }
    run(w, 0.1)
    T.truthy(w.hint == "E   Choose a floor", "the panel: " .. tostring(w.hint))
    press(w)
    T.truthy(w.asked ~= nil, "the panel opens")
end

T.test("scenario A: in by car, up by the lift, back down, and out with the car", function()
    local w = L.world()
    drive_in(w)
    local pk = w.parking.inside
    local c = w.cars[CAR]
    T.truthy(math.abs(c.z - pk.frame.z - 0.6) < 0.01 and w.seat == CAR and not c.held, "the car stands on the floor of the level, he drives it")
    T.truthy(pk.frame.z == -64, "half a step under the first level of homes: " .. pk.frame.z)
    T.truthy(math.abs(c.x - A.x) < 0.01 and math.abs(c.y - A.y) < 0.01, "straight under the access")
    T.truthy(pk.standing, "the garages are told that it stands")
    -- He parks, leaves the car, takes the lift.
    c.x, c.y, c.h = pk.spots[1].x, pk.spots[1].y, pk.spots[1].h
    run(w, 0.5)
    to_cabin(w)
    T.truthy(w.asked.title == "LIFT" and string.match(L.read(w), "^PH  Ocean Penthouse / %d+  Lobby, Bay loft / G  Street / B1  Parking %(You are here%) %-$"),
        "the floors, highest first: " .. L.read(w))
    w.keep = c
    -- (the garages keep his cars: here the test takes it away as they do)
    local spot = { x = c.x, y = c.y, h = c.h }
    w.cars[CAR] = nil
    T.truthy(L.pick(w, "Bay loft"), "his home")
    by_door(w, w.home)
    T.truthy(w.parking.inside == nil and not pk.standing and w.parking.up == nil, "the level is gone")
    T.truthy(next(w.parking.build.shells) == nil or run(w, 1, function() return next(w.parking.build.shells) == nil end), "and the cabin")
    -- Back: his front door offers the parking.
    local h = w.list[1]
    local f = require("vcl_shell").axes(Remote.shell_frame(h))
    local x, y = require("vcl_shell").world(f, 0, 0.6, 0)
    w.me = { x = x, y = y, z = Remote.floor(h) + 1, h = h.heading + math.pi }
    T.truthy(run(w, 2, function() return w.rhint ~= nil end), "the way out")
    press(w)
    T.truthy(w.asked and w.remote.job == nil and w.asked.title == "FRONT DOOR" and L.read(w) == "Lobby / Street", "no lift at the door of a shared home: " .. L.read(w))
    L.pick(w, "Lobby")
    T.truthy(run(w, 20, function() return w.parking.at == "level" and w.parking.trip == nil end) and w.remote.inside == nil, "out in the lobby: " .. tostring(w.logs[#w.logs]))
    to_cabin(w)
    T.truthy(string.match(L.read(w), "^PH  Ocean Penthouse / %d+  Lobby, Bay loft %(You are here%) %- / G  Street / B1  Parking$"), "the panel there: " .. L.read(w))
    L.pick(w, "Parking")
    T.truthy(run(w, 20, function() return w.parking.at == "level" and w.parking.trip == nil end), "he is in the parking: " .. tostring(w.logs[#w.logs]))
    T.truthy(w.remote.inside == nil and w.parking.lift.want == 1, "its doors open")
    T.truthy(w.parking.inside.standing, "the level stands again")
    -- The car is made again on its place, he takes it to the gate, and drives through.
    w.cars[CAR] = c
    c.x, c.y, c.z, c.h = spot.x, spot.y, pk.frame.z + 0.6, spot.h
    w.seat = CAR
    local gx, gy, _, gh = L.PLANS.at(L.PLAN, pk.frame, L.PLAN.gate)
    -- Its back to the gate: nothing while it stands, the way out once it backs towards it, nothing again when it drives in.
    local function at(far) c.x, c.y, c.h = gx - math.sin(gh) * far, gy + math.cos(gh) * far, gh run(w, 0.05) end
    at(5.5) run(w, 0.5)
    T.truthy(w.hint ~= "E   Drive out", "a car that stands with its back to the gate")
    for i = 1, 10 do at(5.5 - i * 0.1) end
    T.truthy(w.hint == "E   Drive out", "it backs out: " .. tostring(w.hint))
    for i = 1, 10 do at(4.5 + i * 0.1) end
    w.hint = nil run(w, 0.1)
    T.truthy(w.hint ~= "E   Drive out", "it drives in again")
    c.x, c.y, c.h = gx - math.sin(gh) * 4, gy + math.cos(gh) * 4, gh + math.pi
    run(w, 0.2)
    T.truthy(w.hint == "E   Drive out", "the gate: " .. tostring(w.hint))
    run(w, 2.6)
    T.truthy(w.parking.gate.k == 1, "it is open")
    c.x, c.y = gx - math.sin(gh) * 2.2, gy + math.cos(gh) * 2.2
    T.truthy(run(w, 6, function() return w.parking.inside == nil and w.parking.trip == nil end), "out: " .. tostring(w.logs[#w.logs]))
    T.truthy(math.abs(c.z - 10.6) < 0.01 and math.abs(c.x - A.x) < 0.01 and w.seat == CAR, "in the street, at the access, at the wheel")
    run(w, 4)
    T.truthy(next(w.parking.build.shells) == nil, "nothing of the level is left")
    T.truthy(not w.fell, "nobody fell, at any moment")
    T.truthy(not w.both, "a home and a level never stood together")
    T.truthy(w.longest < 2, "never dark for long: " .. w.longest)
end)

T.test("the id of a parking is one the garages can write, and stays the same", function()
    local w = L.world()
    local function id(key)
        w.parking.sites, w.parking.list, w.parking.dirty = {}, {}, true
        w.parking.o.sites = { of = function(h) return h.x < 500 and { key = key, preset = "test", access = A } or nil end }
        w.parking:refresh()
        return w.parking.list[1].id
    end
    for _, key in ipairs({ "at_m1188_831", "car_-12345_-67890", "a very long Address, with spaces and capitals", "a very long Address, with spaces and capitalz" }) do
        T.truthy(string.match(id(key), "^[a-z0-9_]+$") and #id(key) <= 24 and id(key) == id(key), key .. " -> " .. id(key))
    end
    T.truthy(id("car_-12_5") ~= id("car_12_5") and id("a very long Address, with spaces and capitals") ~= id("a very long Address, with spaces and capitalz"), "two keys, two ids")
end)

T.test("without a parking of his, one test a tick and nothing else", function()
    local w = L.world({ none = true })
    -- (after a load he is looked for in every level first: he may have been saved in one whose home is not his any more)
    run(w, Parking.FIRST + 1)
    w.parking:step(0.05)
    local calls, clock = w.calls, w.parking.clock
    for _ = 1, 100 do w.parking:step(0.05) end
    T.truthy(w.calls == calls and w.parking.clock == clock and w.hint == nil, "nothing was looked at")
    T.truthy(w.parking:only() == nil, "the homes are free")
    T.truthy(#w.parking:parkings() == 1 and #w.parking:parkings()[1].homes == 2, "the garages know of it all the same")
end)

T.test("a level that does not come: he stays in the street, with his car, and is told", function()
    local w = L.world()
    w.refuse = function(m) return m == "wall" end
    arrive(w)
    press(w)
    T.truthy(run(w, Parking.WAIT + 3, function() return w.parking.trip == nil end), "given up")
    T.truthy(#w.notes == 1 and w.cars[CAR].z > 10 and #w.moves == 0 and w.curtain == 0, "never moved, never dark: " .. tostring(w.notes[1]))
end)

T.test("what only dresses the level is not waited for", function()
    local w = L.world()
    local request = w.props.request
    w.props.request = function(m, x, y, z) return m == "bin" or request(m, x, y, z) end        -- asked for, and never there
    drive_in(w)
    T.truthy(w.clock < 4 and not w.parking.build.shells[w.parking.inside.id].done, "in after " .. w.clock .. " s, the bin still missing")
end)

T.test("a car that does not land is back where it was", function()
    local w = L.world()
    arrive(w)
    w.stuck = function(_, _, z) return z < 0 end
    press(w)
    T.truthy(run(w, 14, function() return w.parking.trip == nil and #w.notes > 0 end), "over")
    T.truthy(w.parking.inside == nil and math.abs(w.cars[CAR].z - 10.6) < 0.01 and not w.cars[CAR].held and w.curtain == 0, "in the street: " .. tostring(w.notes[1]))
end)

T.test("the street is full: he is not put on a car nor on somebody", function()
    local w = L.world()
    drive_in(w)
    local pk = w.parking.inside
    -- Somebody stands at the access, cars everywhere else.
    w.peds.p1 = { e = "p1", x = A.x, y = A.y, z = 11, h = 0 }
    for i = -5, 5 do for j = -5, 5 do if i ~= 0 or j ~= 0 then w.car("o" .. i .. "_" .. j, A.x + i * 3, A.y + j * 3) end end end
    local c = w.cars[CAR]
    local gx, gy, _, gh = L.PLANS.at(L.PLAN, pk.frame, L.PLAN.gate)
    c.x, c.y, c.h = gx - math.sin(gh) * 4, gy + math.cos(gh) * 4, gh + math.pi
    run(w, 0.3)
    press(w)
    run(w, 5)
    T.truthy(w.parking.inside == pk and w.parking.trip == nil and c.z < -60 and string.find(w.notes[1] or "", "full", 1, true), "he waits below: " .. tostring(w.notes[1]))
    -- The access is free again, and only that.
    w.peds.p1 = nil
    for k, q in pairs(w.cars) do if k ~= CAR and math.abs(q.x - A.x) < 7 and math.abs(q.y - A.y) < 7 then w.cars[k] = nil end end
    run(w, 3)
    if w.parking.inside then press(w) end
    T.truthy(run(w, 6, function() return w.parking.inside == nil and w.parking.trip == nil end), "out")
    for k, q in pairs(w.cars) do if k ~= CAR then T.truthy(math.sqrt((q.x - c.x) ^ 2 + (q.y - c.y) ^ 2) > 3, "not on " .. k) end end
end)

T.test("a home that does not come: the lift brings him back to the parking", function()
    local w = L.world()
    drive_in(w)
    w.cars[CAR] = nil
    w.refuse = function(m) return m == "prefab_am_wall_partition_02a" end
    to_cabin(w)
    L.pick(w, "Penthouse")
    T.truthy(run(w, Parking.WAIT + 30, function() return w.parking.trip == nil and w.parking.at == "level" end), "back: " .. tostring(w.logs[#w.logs]))
    T.truthy(w.parking.lift.want == 1 and #w.notes >= 1 and not w.fell and w.parking.inside.standing, "doors open on a level that stands, with a sentence")
end)

T.test("on foot from the street, and back to it", function()
    local w = L.world()
    w.me = { x = 212, y = 100, z = 11, h = 0 }
    run(w, 0.3)
    T.truthy(w.hint == "E   Take the lift", "the lift in the street: " .. tostring(w.hint))
    press(w)
    T.truthy(run(w, 5, function() return w.asked ~= nil end), "the panel opens in the cabin")
    L.pick(w, "Parking")
    T.truthy(run(w, 20, function() return w.parking.at == "level" and w.parking.trip == nil end), "the parking: " .. table.concat(w.logs, " ; "))
    run(w, 2)
    to_cabin(w)
    L.pick(w, "Street")
    T.truthy(run(w, 12, function() return w.parking.inside == nil and w.parking.trip == nil end), "the street")
    T.truthy(w.me.x == 212 and w.me.z == 11 and not w.fell, "at its door")
end)

T.test("a fault in the middle of the dark leaves nobody there", function()
    local w = L.world()
    arrive(w)
    press(w)
    T.truthy(run(w, 8, function() return w.parking.trip and w.parking.trip.phase == "land" end), "in the dark")
    w.port.size = function() error("broken") end
    run(w, 0.5)
    T.truthy(w.parking.trip == nil and w.curtain == 0 and math.abs(w.cars[CAR].z - 10.6) < 0.7 and not w.cars[CAR].held, "in the street, in the light")
end)

T.test("found under the street after a load: he is taken up", function()
    local w = L.world()
    w.parking:refresh()
    local f = w.parking.mine[1].frame
    local x, y = require("vcl_shell").world(require("vcl_shell").axes(f), 0, 5, 0)
    w.me = { x = x, y = y, z = f.z + 1, h = 0 }
    T.truthy(run(w, 3, function() return w.me.z == 11 and w.parking.trip == nil end), "at the door of the lift: " .. w.me.z)
end)

T.test("the script stops while he is below: he, his car and what he left there are in the street", function()
    local w = L.world()
    drive_in(w)
    w.parking:release()
    T.truthy(math.abs(w.cars[CAR].z - 10.6) < 0.01 and not w.cars[CAR].held, "the car")
    T.truthy(next(w.parking.build.shells) == nil, "nothing stands")
end)

T.test("a car that is not one of the garages waits below, held, and is there again", function()
    local w = L.world()
    drive_in(w)
    local pk, c = w.parking.inside, w.cars[CAR]
    c.x, c.y = pk.spots[1].x, pk.spots[1].y
    run(w, 0.3)
    to_cabin(w)
    L.pick(w, "Street")
    T.truthy(run(w, 12, function() return w.parking.inside == nil and w.parking.trip == nil end), "he is in the street")
    run(w, 3)
    T.truthy(next(w.parking.build.shells) == nil and c.held and c.kept and math.abs(c.z - pk.frame.z - 0.6) < 0.01, "the level is gone, his car is held where it was")
    w.me = { x = 212, y = 100, z = 11, h = 0 }
    run(w, 0.2)
    press(w)
    run(w, 5, function() return w.asked ~= nil end)
    L.pick(w, "Parking")
    T.truthy(run(w, 20, function() return w.parking.at == "level" and w.parking.trip == nil end), "back below")
    T.truthy(not c.held and not w.fell, "and it is an ordinary car again")
end)

T.test("the garages put their cars away before the floor goes, however long it takes", function()
    local n, order = 0, {}
    local kit = { repair = true }
    local g = { places = function() return { { id = "pk_ocean", kit = kit } } end, may_enter = function() return true end, uid_of = function(_, e) return e == CAR and 7 or nil end }
    local w = L.world({ garage = g })
    function g.settled()
        n = n + 1
        order[#order + 1] = w.parking.up ~= nil and next(w.parking.build.shells) ~= nil and w.parking.up.standing == false
        if n < 30 then return false end
        w.cars[CAR] = nil
        return true
    end
    local pieces, seen = L.PLANS.pieces, nil
    w.parking.o.plans = setmetatable({ pieces = function(plan, frame, opts) seen = opts.kit return pieces(plan, frame) end }, { __index = L.PLANS })
    drive_in(w)
    T.truthy(seen == kit, "the level is built with the equipment he bought")
    T.truthy(n == 0, "not while he is there")
    run(w, 0.2)
    to_cabin(w)
    L.pick(w, "Street")
    T.truthy(run(w, 14, function() return w.parking.inside == nil and w.parking.trip == nil end), "in the street: " .. tostring(w.logs[#w.logs]))
    run(w, 4)
    T.truthy(n >= 30 and next(w.parking.build.shells) == nil and not w.fell, "asked " .. n .. " times, then the level went, and no car fell")
    for _, ok in ipairs(order) do T.truthy(ok, "the level still stood, told as gone") end
end)

-- At the way out of the first home, its panel open.
local function at_door(w)
    local h = w.list[1]
    w.me = { x = h.x, y = h.y, z = h.z, h = h.heading }
    T.truthy(run(w, 12, function() return w.rhint ~= nil end), "his door in the street")
    press(w)
    T.truthy(run(w, 12, function() return w.remote.inside == w.home and w.remote.job == nil end), "he is home")
    local x, y = require("vcl_shell").world(require("vcl_shell").axes(Remote.shell_frame(h)), 0, 0.6, 0)
    w.me = { x = x, y = y, z = Remote.floor(h) + 1, h = h.heading + math.pi }
    T.truthy(run(w, 4, function() return w.rhint ~= nil end), "the way out")
    press(w)
    T.truthy(w.asked ~= nil, "its panel")
end
local function below(w)
    drive_in(w)
    local pk, c = w.parking.inside, w.cars[CAR]
    c.x, c.y = pk.spots[1].x, pk.spots[1].y
    run(w, 0.3)
    to_cabin(w)
    return pk, c
end

T.test("every row of the panel can be chosen, however many homes", function()
    local function many()
        local w = L.world()
        for i = 1, 5 do
            local h = Remote.create(w.list, { x = 230 + i * 4, y = 100, z = 11, heading = 0 }, { w = 6.4, d = 4.8, name = "Flat " .. i })
            w.rows[#w.rows + 1] = { id = Remote.id(h), home = h, name = h.name, may = true, verb = "Enter" }
            w.owned[Remote.id(h)] = true
        end
        return w
    end
    local w = many()
    below(w)
    local texts = {}
    for _, r in ipairs(w.asked.rows) do if r.fn then texts[#texts + 1] = r.text end end
    T.truthy(#w.asked.rows == 9 and #texts == 8, "seven homes, the street, and here: " .. L.read(w))
    for _, text in ipairs(texts) do
        w = many()
        below(w)
        T.truthy(L.pick(w, text), text)
        T.truthy(w.parking.trip and w.parking.trip.kind == "ride" and w.parking.trip.floor.text == text, "he goes to " .. text)
        if string.find(text, "Lobby", 1, true) then
            T.truthy(run(w, 16, function() return w.parking.at == "level" and w.parking.trip == nil end) and string.find(text, w.parking.inside.homes[1].name, 1, true), "the lobby of " .. text)
            T.equal(w.turns, 1) T.truthy(math.cos(w.me.h - w.parking.inside.cabin.heading) < -0.99, "in the lift he turned to the doors")
            by_door(w, w.parking.inside.homes[1].id)
        end
        T.truthy(run(w, 16, function() return w.parking.inside == nil and w.parking.trip == nil and w.remote.job == nil end), "arrived: " .. tostring(w.logs[#w.logs]))
        T.truthy(string.find(text, "Street", 1, true) and w.remote.inside == nil and w.me.z == 11 or w.remote.inside and w.remote.inside == w.parking.mine[1].rows[1].id
            or w.remote.inside ~= nil, "there: " .. tostring(w.remote.inside))
    end
end)

T.test("at the front door of a home: the street, the lobby, or nothing ; from the lobby his other home", function()
    local w = L.world()
    at_door(w)
    w.close()
    run(w, 0.5)
    T.truthy(w.remote.inside == w.home and w.remote.job == nil and w.parking.trip == nil and not w.parking:_asked(), "Back: he stays")
    press(w)
    T.truthy(L.pick(w, "Street"), "the street")
    T.truthy(run(w, 10, function() return w.remote.inside == nil and w.remote.job == nil end) and w.me.z == 11, "he is in the street")
    w = L.world()
    at_door(w)
    T.truthy(L.pick(w, "Lobby"), "the lobby")
    T.truthy(run(w, 25, function() return w.parking.at == "level" and w.parking.trip == nil end), "he is there: " .. table.concat(w.logs, " ; "))
    to_cabin(w)
    T.truthy(L.pick(w, "Penthouse"), "his other home")
    T.truthy(run(w, 25, function() return w.remote.inside == w.home2 and w.remote.job == nil and w.parking.trip == nil end), "he is there: " .. table.concat(w.logs, " ; "))
    T.truthy(not w.fell and not w.both and w.longest < 2, "without a fall, nor long in the dark: " .. w.longest)
end)

T.test("the panel closes when he walks away from it, and the key is his again", function()
    local w = L.world()
    local pk = below(w)
    local ax = require("vcl_shell").axes(pk.cabin)
    w.me.x, w.me.y = require("vcl_shell").world(ax, 0, -2.5, 0)
    run(w, 0.1)
    T.truthy(w.asked == nil and not w.parking:_asked(), "closed")
end)

T.test("the doors wait for who walks to them, and the button works from three metres", function()
    local w = L.world()
    drive_in(w)
    local pk = w.parking.inside
    local shell = require("vcl_shell")
    local ax = shell.axes(pk.cabin)
    w.seat = nil
    local function stand(a, t) w.me.x, w.me.y = shell.world(ax, a, t, 0) w.me.z = pk.frame.z + 1 end
    stand(1.9, -2.8)
    T.truthy(run(w, 13, function() return w.hint == "E   Call the lift" end), "from there: " .. tostring(w.hint))
    press(w)
    T.truthy(run(w, 4, function() return w.parking.lift:open() end), "open")
    stand(0, -7)
    local t0 = w.clock
    run(w, 6.5)
    T.truthy(w.parking.lift.want == 1, "six seconds at least with nobody near")
    -- Slowly, from further than they would wait for.
    for k = 1, 90 do stand(0, -7 + k * 0.05) run(w, 0.1) end
    T.truthy(w.parking.lift.want == 1 and w.clock - t0 > Lift.STAY + 5, "still open while he comes")
    stand(0, -8)
    T.truthy(run(w, Lift.STAY + 1, function() return w.parking.lift.want == 0 end), "and shut when nobody does")
end)

T.test("the lamp of the cabin is as strong as those of the levels, of their colour, under the ceiling and behind who looks at the doors", function()
    local n = 0
    for _, it in ipairs(Lift.pieces({ x = 0, y = 0, z = 0, heading = 0 })) do
        if it.kind == "lamp" then
            n = n + 1
            local g = it.glow
            T.truthy(g[1] >= 100 and g[1] <= 150 and g[2] == 255 and g[3] == 244 and g[4] == 228, "its light")
            T.truthy(it.z > 2.45 and it.z < 2.58 and it.y > Lift.AT.stand + 0.5 and it.y < 3.2, "its place: " .. it.y .. " " .. it.z)
        elseif it.kind == "leaf" then
            T.truthy(it.model == "prop_am_door_comind_01a_l" and it.x == 0 and (it.side < 0) == (it.heading > 3), "a flush leaf, its handle outwards")
        end
    end
    T.truthy(n == 1, "one lamp")
end)

T.test("a car without a record is kept by the garages when he goes up, or he is told", function()
    local function world(answer, more)
        local g = more or {}
        g.asked = 0
        g.may_enter, g.settled = function() return true end, function() return true end
        g.uid_of = function(_, e) return e == CAR and g.known or nil end
        g.places = function() return {} end
        g.park = function(self, e, place)
            self.asked = self.asked + 1
            T.truthy(e == CAR and place == "pk_ocean", "this car, this garage")
            return answer(self)
        end
        local w = L.world({ garage = g })
        below(w)
        L.pick(w, "Street")
        return w, g
    end
    local function told(w) for _, s in ipairs(w.notes) do if s == Parking.LOOSE then return true end end return false end
    local function up(w) T.truthy(run(w, 25, function() return w.parking.inside == nil and w.parking.trip == nil end), "he is up: " .. tostring(w.logs[#w.logs])) end
    local w, g = world(function(self) self.known = 1 return true end)
    up(w)
    T.truthy(g.asked == 1 and not told(w) and w.notes[1] == "Your car is kept here.", "kept: " .. tostring(w.notes[1]))
    w, g = world(function() return false, "not_owned" end)
    up(w)
    T.truthy(g.asked == 1 and told(w) and #w.notes == 1 and w.cars[CAR].held, "told once, and the car is held")
    -- One of another mod is tried first: the lift waits for it, not for ever.
    w, g = world(function(self) self.proof = {} return false, "proving" end)
    run(w, 5)
    T.truthy(w.parking.trip.phase == "close" and w.parking.inside.standing and w.parking.lift:shut(), "he waits, the level stands")
    g.proof, g.known = nil, 3
    up(w)
    T.truthy(g.asked == 1 and not told(w), "kept in the end")
    w = world(function(self) self.proof = {} return false, "proving" end)
    up(w)
    T.truthy(told(w), "never tried to the end: told")
    -- No garages at all.
    w = L.world()
    below(w)
    L.pick(w, "Street")
    up(w)
    T.truthy(told(w), "told")
end)

T.test("the panel in the side menu itself: every row is reached with the arrows and chosen with Enter, Back closes it", function()
    local UI = require("vcl_ui").wrap(require("ui_kit"))
    local shown = nil
    local kit = setmetatable({ focus = function(m) shown = m UI.focus(m) end }, { __index = UI })
    local menu, unmenu = require("vcl_parking_port").panel(kit)
    local took, closed = nil, 0
    local rows = {}
    for i = 1, 14 do rows[i] = { text = i .. "  Home " .. i, fn = i ~= 5 and function() took = i T.truthy(not UI.is_open(shown), "closed before he goes") end or nil, note = i == 5 and "You are here" or nil } end
    for i = 1, 14 do
        T.wait(0.05)
        took, closed = nil, 0
        menu("LIFT", rows, function() closed = closed + 1 end)
        T.truthy(UI.is_open(shown) and shown.title == "LIFT" and #shown.rows == 14, "open")
        for _ = 1, 14 do if shown.selected ~= i and i ~= 5 then shown:_move(1) end end
        if i == 5 then
            unmenu()
            T.truthy(took == nil and closed == 1 and not UI.is_open(shown), "closed from outside, nothing chosen")
        else
            T.equal(shown.selected, i)
            shown:_activate(shown.rows[shown.selected])
            T.truthy(took == i and closed == 1, "row " .. i .. " took " .. tostring(took) .. ", closed " .. closed)
        end
    end
end)

T.test("a long car whose tail stands at the gate is asked if it drives out, and never taken out by itself", function()
    local w = L.world()
    drive_in(w)
    local pk, c = w.parking.inside, w.cars[CAR]
    local size = w.parking.o.port.size
    w.parking.o.port.size = function(e) local a, _, h, low = size(e) return a, 5.9, h, low end
    local gx, gy, _, gh = L.PLANS.at(L.PLAN, pk.frame, L.PLAN.gate)
    local function at(far) c.x, c.y, c.h = gx - math.sin(gh) * far, gy + math.cos(gh) * far, gh run(w, 0.05) end
    w.parking.backing = nil
    at(3.1)
    run(w, 6)
    T.truthy(w.hint == "E   Drive out", "asked: " .. tostring(w.hint))
    T.truthy(w.parking.inside == pk and w.parking.trip == nil, "he stays as long as he does not press")
    -- Room to back: the ordinary rule.
    at(5.5) w.hint = nil run(w, 4)
    T.truthy(w.hint ~= "E   Drive out", "it has room: " .. tostring(w.hint))
    at(3.1) w.parking.backing = nil run(w, 3)
    press(w)
    T.truthy(run(w, 8, function() return w.parking.inside == nil and w.parking.trip == nil end), "out: " .. tostring(w.logs[#w.logs]))
end)

-- A pool of the map under the access, as under Bayside Tower: a car put lower than its water floats.
local function pool(w, r)
    w.port.water = function(x, y) return math.sqrt((x - A.x) ^ 2 + (y - A.y) ^ 2) < r and -18 or nil end
end
T.test("water under the building: the level is made beside it, and he comes out where he went in", function()
    local w = L.world()
    pool(w, 13)
    drive_in(w)
    local pk, c = w.parking.inside, w.cars[CAR]
    T.truthy(w.port.water(c.x, c.y) == nil and pk.frame.z == -64, "dry where he stands")
    for i = -8, 8 do
        for j = 0, 10 do
            local x, y = require("vcl_shell").world(require("vcl_shell").axes(pk.frame), i, j, 0)
            T.truthy(w.port.water(x, y) == nil, "dry everywhere: " .. i .. "," .. j)
        end
    end
    T.truthy(math.sqrt((c.x - A.x) ^ 2 + (c.y - A.y) ^ 2) <= 60, "not far")
    local gx, gy, _, gh = L.PLANS.at(L.PLAN, pk.frame, L.PLAN.gate)
    c.x, c.y, c.h = gx - math.sin(gh) * 4, gy + math.cos(gh) * 4, gh + math.pi
    run(w, 0.3)
    press(w)
    T.truthy(run(w, 6, function() return w.parking.inside == nil and w.parking.trip == nil end), "out")
    T.truthy(math.abs(c.x - A.x) < 0.01 and math.abs(c.y - A.y) < 0.01 and not w.fell, "at the access")
end)

T.test("water under the building: on foot too, and found there after a load", function()
    local w = L.world()
    pool(w, 13)
    w.me = { x = 212, y = 100, z = 11, h = 0 }
    run(w, 1)
    press(w)
    T.truthy(run(w, 5, function() return w.asked ~= nil end), "the cabin")
    L.pick(w, "Parking")
    T.truthy(run(w, 20, function() return w.parking.at == "level" and w.parking.trip == nil end), "the parking: " .. table.concat(w.logs, " ; "))
    local f = w.parking.inside.frame
    local x, y = require("vcl_shell").world(require("vcl_shell").axes(f), 0, 5, 0)
    T.truthy(w.port.water(x, y) == nil, "beside the water")
    local n = L.world()
    pool(n, 13)
    n.me = { x = x, y = y, z = f.z + 1, h = 0 }
    T.truthy(run(n, 3, function() return n.me.z == 11 and n.parking.trip == nil end), "taken up: " .. n.me.z)
end)

-- (until 0.2.0 the car went down into that water: finding 9 of the second reading of mission 10)
T.test("water everywhere: no car goes down into it, and he is told why", function()
    local w = L.world()
    w.port.water = function() return 0 end
    arrive(w)
    run(w, 3)
    T.equal(w.hint, "There is water under this building. No car can go in, only you on foot.")
    w.press = true
    run(w, 4)
    local c = w.cars[CAR]
    T.truthy(w.parking.trip == nil and w.parking.inside == nil and c.z > 5 and w.parking:parkings()[1].wet, "it stays in the street")
end)

local function wet(w, pk)
    local Shell = require("vcl_shell")
    for i = -7, 7 do
        for j = 0, 10 do
            local x, y = Shell.world(Shell.axes(pk.frame), i, j, 0)
            if w.port.water(x, y) then return true end
        end
    end
    return false
end
local function out(w)
    local pk, c = w.parking.inside, w.cars[CAR]
    local gx, gy, _, gh = L.PLANS.at(L.PLAN, pk.frame, L.PLAN.gate)
    c.x, c.y, c.h = gx - math.sin(gh) * 4, gy + math.cos(gh) * 4, gh + math.pi
    run(w, 0.3)
    press(w)
    T.truthy(run(w, 8, function() return w.parking.inside == nil and w.parking.trip == nil end), "out")
end

T.test("the level is moved while a car of nobody was left on it: the car comes along, it does not fall", function()
    local w, Shell = L.world(), require("vcl_shell")
    drive_in(w)
    local x, y, z = Shell.world(Shell.axes(w.parking.inside.frame), 3, 7, 0)
    w.car("loose", x, y, 0).z = z + 0.6
    out(w)
    pool(w, 13)
    run(w, 25)
    w.seat = nil
    w.me = { x = 500, y = 500, z = 11, h = 0 }
    run(w, 2)
    w.cars[CAR].x, w.cars[CAR].y = A.x, A.y
    w.seat, w.me = CAR, { x = A.x, y = A.y, z = 11, h = 0 }
    run(w, 25)
    local q, pk = w.cars.loose, w.parking.list[1]
    T.truthy(pk.aside ~= nil, "it was moved")
    T.truthy(q.z > z - 1 and Shell.inside(pk.frame, pk.plan.w, pk.plan.d, q.x, q.y, pk.frame.z + 1, 0), "on the floor of the level: z=" .. q.z)
end)

T.test("saved on the level, which is moved after, then that save is loaded: he is found and taken up", function()
    local w, Shell = L.world(), require("vcl_shell")
    drive_in(w)
    local f = w.parking.inside.frame
    local sx, sy = Shell.world(Shell.axes(f), 0, 5, 0)
    out(w)
    pool(w, 30)
    run(w, 25)
    T.truthy(w.parking.list[1].aside ~= nil, "it was moved")
    w.parking:abandon()
    w.seat, w.me = nil, { x = sx, y = sy, z = f.z + 1, h = 0 }
    T.truthy(run(w, 9, function() return w.me.z == 11 and w.parking.trip == nil end), "taken up: z=" .. w.me.z)
end)

T.test("the water is loaded some 50 m round him only: never left in it, and never further than the rings", function()
    local w = L.world()
    w.port.water = function(x, y)
        if math.sqrt((x - w.me.x) ^ 2 + (y - w.me.y) ^ 2) > 50 then return nil end
        return math.sqrt((x - A.x) ^ 2 + (y - A.y) ^ 2) < 70 and -18 or nil
    end
    arrive(w)
    for _ = 1, 6 do
        run(w, 8)
        if not w.parking.inside and w.hint == "E   Drive in" then press(w) end
        local pk, q = w.parking.list[1], w.parking.list[1].aside
        T.truthy(not q or math.sqrt(q[1] ^ 2 + q[2] ^ 2) <= 60.001, "not further")
        T.truthy(pk.nowhere or not (w.parking.inside and not w.parking.trip and w.port.water(w.cars[CAR].x, w.cars[CAR].y)), "his car is not left in the water")
    end
    T.truthy(not w.fell, "nobody fell")
end)

T.test("the water comes while he is in the cabin: back in the street with a sentence, and the next time it is dry", function()
    local w = L.world()
    w.me = { x = 212, y = 100, z = 11, h = 0 }
    run(w, 1)
    press(w)
    T.truthy(run(w, 5, function() return w.asked ~= nil end), "the cabin")
    pool(w, 13)
    L.pick(w, "Parking")
    T.truthy(run(w, 30, function() return w.me.z == 11 and w.parking.trip == nil and w.parking.inside == nil end), "in the street")
    T.equal(w.notes[#w.notes], "The parking is not ready. Try again in a moment.")
    w.asked = nil
    w.me = { x = 212, y = 100, z = 11, h = 0 }
    run(w, 2)
    press(w)
    T.truthy(run(w, 8, function() return w.asked ~= nil end), "the cabin again")
    L.pick(w, "Parking")
    T.truthy(run(w, 30, function() return w.parking.at == "level" and w.parking.trip == nil end), "down: " .. table.concat(w.logs, " ; "))
    T.truthy(not wet(w, w.parking.inside), "dry")
end)

T.test("a lane beside the only free place, a car every two seconds: he gets out all the same", function()
    local w = L.world()
    drive_in(w)
    local pk, c = w.parking.inside, w.cars[CAR]
    local rx, ry, fx, fy = math.cos(A.h), math.sin(A.h), -math.sin(A.h), math.cos(A.h)
    w.solid = function(ax, ay, bx, by) return math.sqrt(((ax + bx) / 2 - A.x) ^ 2 + ((ay + by) / 2 - A.y) ^ 2) > 2.6 end
    for k = 1, 4 do w.car("t" .. k, 0, 0, A.h).v = 12 w.cars["t" .. k].held = true end
    local gx, gy, _, gh = L.PLANS.at(L.PLAN, pk.frame, L.PLAN.gate)
    c.x, c.y, c.h = gx - math.sin(gh) * 4, gy + math.cos(gh) * 4, gh + math.pi
    for k = 1, 400 do
        if k % 8 == 0 then T.wait(1) end
        for i = 1, 4 do
            local along, q = (w.clock * 12 + i * 25) % 100 - 50, w.cars["t" .. i]
            q.x, q.y, q.z = A.x + rx * 5 + fx * along, A.y + ry * 5 + fy * along, 10.6
        end
        if w.hint == "E   Drive out" and not w.parking.trip then w.press = true end
        w.tick(0.05)
        if not w.parking.inside then break end
    end
    T.truthy(not w.parking.inside, "out within twenty seconds")
end)

T.test("a car that drives towards the access: his is not put down before it", function()
    local w = L.world()
    drive_in(w)
    local pk, c = w.parking.inside, w.cars[CAR]
    w.car("o1", A.x - math.sin(A.h) * -11, A.y + math.cos(A.h) * -11, A.h).v = 8
    local gx, gy, _, gh = L.PLANS.at(L.PLAN, pk.frame, L.PLAN.gate)
    c.x, c.y, c.h = gx - math.sin(gh) * 4, gy + math.cos(gh) * 4, gh + math.pi
    run(w, 0.3)
    press(w)
    run(w, 6)
    T.truthy(w.parking.inside == pk or math.sqrt((c.x - A.x) ^ 2 + (c.y - A.y) ^ 2) > 5, "not before it")
end)

T.test("the water of the map comes late: a level that stood in it is made again beside, and he goes in", function()
    for _, late in ipairs({ 6, 0 }) do
        local w = L.world()
        arrive(w)
        run(w, 6)
        local first = w.parking.up
        T.truthy(first and first.standing, "it stands, as if the place was dry")
        pool(w, 13)
        run(w, late)
        press(w)
        run(w, 8)
        if not w.parking.inside then press(w) end
        T.truthy(run(w, 8, function() return w.parking.inside ~= nil and w.parking.trip == nil end), "in: " .. table.concat(w.logs, " ; "))
        T.truthy(w.port.water(w.cars[CAR].x, w.cars[CAR].y) == nil and not w.fell, "dry")
    end
end)
