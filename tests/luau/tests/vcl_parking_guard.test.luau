-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Who goes into a parking, and who does not come along: the wheel, the seats, the police, a fight, a stranger on the level.
local T = require("vise_test")
local L = require("vcl_parking_world")
local Guard = require("vcl_parking_guard")
local Sites = require("vcl_parking_sites")
local House = require("vcl_house_garage")

local function run(w, seconds, stop)
    for k = 1, math.floor(seconds / 0.05 + 0.5) do
        if k % 4 == 0 then T.wait(1) end
        w.tick(0.05)
        if stop and stop() then return true end
    end
    return stop == nil
end
local function press(w) w.press = true w.tick(0.05) end
local function tail(w) return table.concat(w.logs, " ; ", math.max(1, #w.logs - 6)) .. " | " .. table.concat(w.notes, " ; ") .. " | " .. tostring(w.parking.said) end
local function inside(w) return run(w, 20, function() return w.parking.inside ~= nil and w.parking.trip == nil end) end
local function said(w, text) return string.find(table.concat(w.notes, " ; "), text, 1, true) ~= nil end
local function at_wheel(opts)
    opts = opts or {}
    opts.guard = opts.guard ~= false
    local w = L.world(opts)
    local a = L.SITE.access
    w.seat = L.CAR
    return w, w.car(L.CAR, a.x, a.y, a.h)
end
local function drive_in(w)
    T.truthy(run(w, 2, function() return w.hint == "E   Drive in" end), "the line: " .. tostring(w.hint))
    press(w)
end
local function to_gate(w, c, far)
    far = far or 4
    local pk = w.parking.inside
    local gx, gy, _, gh = L.PLANS.at(pk.plan, pk.frame, pk.plan.gate)
    c.x, c.y, c.h = gx - math.sin(gh) * far, gy + math.cos(gh) * far, gh + math.pi
end

T.test("the forms of the calls, and what each answer means", function()
    local asked, answers = {}, {}
    local function call(name, sig, ...)
        local short = string.match(name, "::(.+)$")
        asked[short] = sig
        local a = answers[short]
        if type(a) == "function" then return a(...) end
        return a
    end
    T.equal(Guard.calm(call, "me"), nil, "the game does not say")
    answers.IS_PED_SITTING_IN_ANY_VEHICLE = false
    T.equal(Guard.calm(call, "me"), false)
    answers.IS_PED_SITTING_IN_ANY_VEHICLE = true
    T.equal(Guard.calm(call, "me"), true, "one of the others refused: it does not count")
    for _, name in ipairs({ "IS_PED_GETTING_INTO_A_VEHICLE", "IS_PED_JACKING", "IS_PED_BEING_JACKED" }) do
        answers[name] = true
        T.equal(Guard.calm(call, "me"), false, name)
        answers[name] = false
        T.equal(asked[name], "h->b")
    end
    local P = { riding = function() return true end, send = function(e) asked.sent = e end }
    Guard.port(P, call, function(e) return type(e) == "string" and e ~= "none" end, function() return "me" end)
    T.equal(P.companion("he"), nil, "no group told: not known")
    answers.GET_PED_GROUP_INDEX = "none"
    T.equal(P.companion("he"), false, "he has no group")
    answers.GET_PED_GROUP_INDEX = "group"
    T.equal(P.companion("he"), nil)
    answers.IS_PED_GROUP_MEMBER = function(e, group, pending) return e == "friend" and group == "group" and pending == false end
    T.equal(P.companion("he"), false)
    T.equal(P.companion("friend"), true)
    answers.GET_ENTITY_MODEL = "0x6B13B6B43F959856"
    T.equal(P.companion("he"), true, "the other main character")
    answers.GET_ENTITY_MODEL = nil
    T.equal(P.aboard("car"), false, "the seats are not told")
    answers.IS_VEHICLE_SEAT_FREE = function(_, seat) return seat ~= 1 end
    answers.GET_PED_IN_VEHICLE_SEAT = "friend"
    T.equal(P.aboard("car"), false)
    answers.GET_PED_IN_VEHICLE_SEAT = "he"
    T.equal(P.aboard("car"), true)
    T.equal(P.wanted(), nil)
    T.equal(P.fights("he"), false)
    T.equal(P.story("he"), true, "not known: left alone")
    P.expel("he", 1, 2, 3, 0)
    T.equal(asked.sent, "he")
    for name, sig in pairs({ GET_PED_GROUP_INDEX = "h->h", IS_PED_GROUP_MEMBER = "h,h,b->b", GET_PED_IN_VEHICLE_SEAT = "h,i32->h", IS_VEHICLE_SEAT_FREE = "h,i32->b",
        GET_PLAYER_WANTED_LEVEL = "h->i32", IS_PED_IN_COMBAT = "h,h->b", CLEAR_PED_TASKS_IMMEDIATELY = "h,b,b->", IS_ENTITY_A_MISSION_ENTITY = "h->b" }) do T.equal(asked[name], sig, name) end
end)

T.test("at the wheel: a second without a break ; at once when the game does not say", function()
    local s = {}
    T.equal(Guard.held(s, 5, "car", true), false)
    T.equal(Guard.held(s, 5.9, "car", true), false)
    T.equal(Guard.held(s, 6, "car", true), true)
    T.equal(Guard.held(s, 6.1, "car", false), false)
    T.equal(Guard.held(s, 6.5, "car", true), false, "from the beginning again")
    T.equal(Guard.held(s, 7.6, "other", true), false, "another car")
    T.equal(Guard.held(s, 1, "other", true), false, "the clock went back")
    T.equal(Guard.held(s, 2, "other", true), true)
    T.equal(Guard.held({}, 0, "car", nil), true)
    T.equal(Guard.held({}, 0, nil, nil), false)
end)

T.test("somebody pulls him out: no line and no passage, until he has sat there for a second", function()
    local w = at_wheel()
    w.sits = false
    for _ = 1, 40 do
        press(w)
        T.equal(w.hint, nil)
    end
    T.equal(w.parking.trip, nil)
    w.sits = true
    run(w, 0.8)
    T.equal(w.hint, nil, "not yet")
    drive_in(w)
    T.truthy(inside(w), "in: " .. tail(w))
end)

T.test("pulled out while the parking opens, or as the picture goes dark: he stays in the street, in the light", function()
    local w, c = at_wheel()
    drive_in(w)
    T.equal(w.parking.trip and w.parking.trip.phase, "build")
    w.sits = false
    run(w, 0.1)
    T.truthy(w.parking.trip == nil and w.curtain == 0, "while it opens")
    w.sits = true
    drive_in(w)
    T.truthy(run(w, 20, function() return w.parking.trip and w.parking.trip.phase == "down" end), "it is open")
    w.sits = false
    T.truthy(run(w, 1, function() return w.parking.trip == nil end), "as it goes dark")
    T.truthy(w.curtain == 0 and w.parking.inside == nil and c.z > 10 and not c.held, "nothing moved: " .. tail(w))
end)

T.test("in the parking the way out waits for the same second", function()
    local w, c = at_wheel()
    drive_in(w)
    T.truthy(inside(w), tail(w))
    w.sits = false
    to_gate(w, c, 2.4)
    for _ = 1, 80 do press(w) end
    T.truthy(w.hint == nil and w.parking.trip == nil and w.parking.inside, "not while he is pulled, even at an open gate")
    w.sits = true
    T.truthy(run(w, 10, function() return w.parking.inside == nil and w.parking.trip == nil end), "then out: " .. tail(w))
end)

T.test("a stranger in the car: no way in ; a companion comes along ; a stranger who gets in at the last moment stops it", function()
    local w, c = at_wheel()
    w.peds.friend = { x = c.x, y = c.y, z = c.z, h = 0, car = L.CAR, friend = true }
    w.peds.other = { x = c.x, y = c.y, z = c.z, h = 0, car = L.CAR }
    run(w, 1.5)
    T.equal(w.hint, "Someone else is in the car.")
    press(w)
    T.equal(w.parking.trip, nil)
    w.peds.other.car, w.peds.other.x = nil, 0
    drive_in(w)
    T.truthy(run(w, 20, function() return w.parking.trip and w.parking.trip.phase == "down" end), "it is open")
    w.peds.other.car = L.CAR
    T.truthy(run(w, 1, function() return w.parking.trip == nil end) and w.parking.inside == nil, "stopped")
    T.truthy(said(w, "Someone else is in the car."), tail(w))
    w.peds.other.car = nil
    drive_in(w)
    T.truthy(inside(w), "with his friend: " .. tail(w))
    T.equal(w.peds.friend.car, L.CAR)
end)

T.test("the police: no way in by car or by the lift ; the way out is free", function()
    local w, c = at_wheel()
    w.stars = 2
    run(w, 1.5)
    T.equal(w.hint, "Lose the police first.")
    press(w)
    T.equal(w.parking.trip, nil)
    w.stars = 0
    drive_in(w)
    T.truthy(inside(w), tail(w))
    w.stars = 3
    to_gate(w, c)
    T.truthy(run(w, 2, function() return w.hint == "E   Drive out" end))
    press(w)
    T.truthy(run(w, 10, function() return w.parking.inside == nil and w.parking.trip == nil end), "out: " .. tail(w))
    local v = L.world({ guard = true })
    v.stars, v.me = 1, { x = 212, y = 100, z = 11, h = 0 }
    run(v, 0.3)
    T.equal(v.hint, "Lose the police first.")
    press(v)
    T.truthy(v.parking.trip == nil and said(v, "Lose the police first."))
end)

T.test("a fight: neither the lift, nor when it starts while the lift comes", function()
    local w = L.world({ guard = true })
    w.me = { x = 212, y = 100, z = 11, h = 0 }
    w.peds.foe = { x = 214, y = 100, z = 11, h = 0, fights = true }
    run(w, 0.3)
    press(w)
    T.truthy(w.parking.trip == nil and said(w, "Not during a fight."), tail(w))
    w.peds.foe.fights = false
    press(w)
    T.truthy(w.parking.trip ~= nil, "called")
    w.peds.foe.fights = true
    T.truthy(run(w, 15, function() return w.parking.trip == nil end) and w.parking.inside == nil and #w.moves == 0, "not taken: " .. tail(w))
end)

T.test("the garage door of a house on foot: the police and a fight", function()
    local site = Sites.of("suburban")
    local d = House.site(Sites.of("suburban")).house
    local w = L.world({ guard = true, ground = 12.28, plans = require("vcl_parking_plan"), data = require("vcl_parking_plan_data"), site = site, delay = 0.02 })
    w.me = { x = d.x + math.sin(d.h) * 2.5, y = d.y - math.cos(d.h) * 2.5, z = 13.28, h = d.h }
    w.stars = 1
    run(w, 0.3)
    T.equal(w.hint, "Lose the police first.")
    press(w)
    T.equal(w.parking.trip, nil)
    w.stars, w.peds.foe = 0, { x = w.me.x + 3, y = w.me.y, z = 13.28, h = 0, fights = true }
    run(w, 0.1)
    press(w)
    T.truthy(w.parking.trip == nil and said(w, "Not during a fight."), tail(w))
    w.peds.foe.fights = false
    run(w, 0.1)
    T.equal(w.hint, "E   Enter the garage")
    press(w)
    T.truthy(inside(w), tail(w))
end)

T.test("a stranger who is on the level at the arrival goes back to the street, before the picture and once more after", function()
    local w, c = at_wheel()
    drive_in(w)
    T.truthy(run(w, 20, function() return w.parking.trip and w.parking.trip.phase == "land" end), tail(w))
    local f = w.parking.up.frame
    local function there(more)
        local q = { x = f.x + 1, y = f.y + 1, z = f.z + 1, h = 0 }
        for k, v in pairs(more or {}) do q[k] = v end
        return q
    end
    w.peds = w.peds
    w.peds.stranger, w.peds.friend, w.peds.actor = there(), there({ friend = true }), there({ story = true })
    local send, dark = w.port.send, nil
    w.port.send = function(e, x, y, z) dark = w.curtain return send(e, x, y, z) end
    T.truthy(run(w, 5, function() return w.parking.inside ~= nil end), tail(w))
    local a = L.SITE.access
    local s = w.peds.stranger
    T.truthy(s.z > 10 and math.sqrt((s.x - a.x) ^ 2 + (s.y - a.y) ^ 2) < 5, "in the street, at the entrance")
    T.equal(dark, 1, "seen by nobody")
    T.truthy(w.peds.friend.z < 0 and w.peds.actor.z < 0, "a companion and somebody of the story are left alone")
    w.peds.late = there({ car = L.CAR })
    T.truthy(run(w, 3, function() return w.peds.late.z > 10 end) and w.peds.late.car == nil, "one who came with a door: a moment later, out of the car")
    T.truthy(c.z < 0 and w.seat == L.CAR, "he and his car stay")
end)

T.test("the list of the people is not told at once: asked for again, and no more than a few times", function()
    local w = at_wheel()
    drive_in(w)
    T.truthy(run(w, 20, function() return w.parking.trip and w.parking.trip.phase == "land" end), tail(w))
    local f = w.parking.up.frame
    w.peds.stranger = { x = f.x, y = f.y + 1, z = f.z + 1, h = 0 }
    w.blind = true
    T.truthy(run(w, 5, function() return w.parking.inside ~= nil end), tail(w))
    T.truthy(w.peds.stranger.z < 0)
    w.blind = nil
    T.truthy(run(w, 2, function() return w.peds.stranger.z > 10 end), "then")
    w.blind = true
    Guard.arrive(w.parking, w.parking.inside)
    run(w, 6)
    T.equal(w.parking.sweeping, nil, "given up")
end)

T.test("he is taken away by something else, a stranger and a strange car still there: the level goes, the person is up, the car is held", function()
    local w = at_wheel()
    drive_in(w)
    T.truthy(inside(w), tail(w))
    run(w, 3)
    local f = w.parking.inside.frame
    w.peds.stranger = { x = f.x, y = f.y + 5, z = f.z + 1, h = 0, car = L.CAR }
    w.seat, w.me = nil, { x = 300, y = 100, z = 11, h = 0 }
    T.truthy(run(w, 25, function() return next(w.parking.build.shells) == nil end), "the level does not stand for ever: " .. tail(w))
    T.truthy(w.parking.up == nil and w.parking.inside == nil)
    T.truthy(w.peds.stranger.z > 10 and w.peds.stranger.car == nil, "nobody is left in a car under the ground")
    T.truthy(w.cars[L.CAR].held and w.cars[L.CAR].z < 0, "the car waits where it is")
    T.truthy(L.logged(w, "VCL|PARKING|TAKEN|ocean|cars held=1|people sent up=1"), tail(w))
    T.truthy(w.me.z > 10 and not w.fell)
end)

T.test("told gone, and back on the level before it was taken away: it does not go from under him", function()
    local w = at_wheel()
    drive_in(w)
    T.truthy(inside(w), tail(w))
    w.seat = nil
    local pk = w.parking.inside
    local x, y, z = pk.frame.x, pk.frame.y + 0, pk.frame.z + 1
    w.me = { x = 300, y = 100, z = 11, h = 0 }
    w.blind = true                          -- (what is there cannot be told: the level waits)
    run(w, 1)
    T.truthy(w.parking.inside == nil and w.parking.up == pk and not pk.standing, "on its way out")
    w.me = { x = x, y = y, z = z, h = 0 }
    w.blind = nil
    run(w, 30)
    T.truthy(w.parking.inside == pk and pk.standing and w.me.z < 0 and not w.fell, "his again: " .. tail(w))
end)

T.test("a game that answers nothing: as before, at once", function()
    local w = at_wheel({ guard = false })
    run(w, 0.1)
    T.equal(w.hint, "E   Drive in")
    press(w)
    T.truthy(inside(w), tail(w))
end)
