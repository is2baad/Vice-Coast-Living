-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Nobody, and no car, stays under a level that has no floor: whatever happens on the way, he is back in the street and his car is on its
-- place or in the street. Each test is one way that was tried to make them fall.
local T = require("vise_test")
local L = require("vcl_parking_world")
local W = require("vcl_safe_world")
local GROUND = W.GROUND

local function up_there(s) return s.w.me.z > GROUND - 2 and not s.w.held and s.w.curtain == 0 end
local function saved(s, seconds, what)
    T.truthy(s.turn(seconds, function() return s.settled() and up_there(s) end), what .. ": z=" .. math.floor(s.w.me.z) .. " " .. s.logs())
    s.turn(2)
    T.truthy(up_there(s) and s.void == 0, what .. ", and he stays there: " .. s.logs())
end
-- No car of the town under the ground, but those that stand on the level or are held.
local function none_below(s, what)
    for _, c in pairs(s.g.w.cars) do T.truthy(c.void == 0, what .. ": a car falls, z=" .. math.floor(c.z) .. " " .. s.logs()) end
end

-- (A car left in the lane is put on a free place of his, vcl_parking_garage.test: here there is none, so it waits below.)
local function no_free_place(s) function s.g.garage:aside() return nil end end

T.test("the game puts him under a level long after the load", function()
    local s = W.new()
    s.turn(14)                                              -- (the first seconds, where he is looked for, are over)
    local pk = s.w.parking.mine[1]
    s.w.me = { x = pk.frame.x, y = pk.frame.y + 4, z = pk.frame.z + 1, h = 0 }
    saved(s, 6, "found though it is late")
end)
T.test("the same with a car, and without a parking of his", function()
    local s = W.new()
    s.turn(14)
    local pk = s.w.parking.mine[1]
    local c = s.spawn()
    c.x, c.y, c.z = pk.frame.x, pk.frame.y + 4, pk.frame.z + 0.6
    s.sit(c)
    saved(s, 8, "with his car")
    T.truthy(c.z > GROUND - 1 and not c.held, "the car too")
    s = W.new({ own = {} })
    s.turn(14)
    pk = s.w.parking.list[1]
    s.w.me = { x = pk.frame.x, y = pk.frame.y + 4, z = pk.frame.z + 1, h = 0 }
    saved(s, 6, "nothing here is his")
end)
T.test("under the map where no level is known", function()
    local s = W.new()
    s.turn(14)
    s.w.me = { x = s.ocean.access.x + 400, y = s.ocean.access.y - 300, z = -80, h = 0 }
    saved(s, 8, "to the nearest entrance")
    -- A diver, or somebody in a submarine, is left alone.
    s = W.new()
    s.turn(14)
    s.swims = true
    s.w.me = { x = s.ocean.access.x + 400, y = s.ocean.access.y - 300, z = -80, h = 0 }
    s.turn(4)
    T.truthy(s.w.me.z < -80, "a diver is left where he is")
end)
T.test("the street does not answer at once when he is brought back", function()
    local s = W.new()
    local uid, _, pk = s.kept()
    local save = s.save()
    s.away() s.turn(6)
    s.load(save)
    s.w.street = false                                      -- (the ground up there is not loaded yet)
    s.turn(8)
    s.w.street = true
    saved(s, 12, "back once the street is there")
    T.equal(#s.g.garage:cars(pk.id), 1)
    T.truthy(s.g.garage:car(uid) ~= nil)
end)
T.test("another character is taken while he is on the level: nobody is left in the void", function()
    local s = W.new()
    local uid, _, pk = s.kept()
    local jason = table.clone(s.w.me)
    s.who = "lucia"
    s.away()
    s.turn(12)
    T.truthy(s.w.parking.up == nil and s.count() == 0 and #s.g.garage:cars(pk.id) == 1, "the level goes, the car is a record")
    s.who = "jason"
    s.w.me = jason                                          -- (the game puts him back where he was)
    saved(s, 6, "Jason again")
    T.truthy(s.g.garage:car(uid) ~= nil)
end)
for _, phase in ipairs({ "build", "down", "land", "check", "up" }) do
    T.test("another character is taken on the way in, phase " .. phase, function()
        local s = W.new()
        s.turn(1)
        local c = s.spawn()
        c.x = c.x + 30
        s.sit(c) s.turn(0.3)
        local a = s.ocean.access
        c.x = a.x
        T.truthy(s.turn(5, function() return s.w.hint == "E   Drive in" and (phase ~= "build" or not s.w.parking.mine[1].standing) end), "the key: " .. tostring(s.w.hint))
        s.key()
        T.truthy(s.turn(20, function() return s.w.parking.trip ~= nil and s.w.parking.trip.phase == phase end), "phase " .. phase .. ": " .. s.logs())
        s.who = "lucia"
        s.w.seat = nil
        s.w.me = { x = a.x - 400, y = a.y, z = GROUND + 1, h = 0 }
        s.turn(14)
        T.truthy(s.settled() and s.w.curtain == 0 and not s.w.held and math.abs(s.w.me.x - a.x + 400) < 1, "she is left alone: " .. s.logs())
        none_below(s, "phase " .. phase)
        T.equal(s.count(), 1)
    end)
end
T.test("another character is taken in the dark of the lift: she is not moved into it", function()
    local s = W.new()
    s.kept()
    s.cabin()
    L.pick(s.w, "Street")
    T.truthy(s.turn(30, function() return s.w.parking.trip and s.w.parking.trip.kind == "walk" and s.w.parking.trip.phase == "down" end), "on the way up")
    s.who = "lucia"
    s.away()
    local x = s.w.me.x
    s.turn(6)
    T.truthy(s.settled() and math.abs(s.w.me.x - x) < 1 and s.w.curtain == 0 and not s.w.held, "she stays where she is: " .. s.logs())
end)
T.test("he dies in the lift: the ride does not take him from the hospital", function()
    local s = W.new()
    s.kept()
    s.cabin()
    L.pick(s.w, "Street")
    T.truthy(s.turn(30, function() return s.w.parking.trip and s.w.parking.trip.phase == "ride" end), "on the way up")
    s.w.dead = true
    s.turn(1)
    s.away() s.w.dead = false
    local x = s.w.me.x
    s.turn(12)
    T.truthy(s.settled() and math.abs(s.w.me.x - x) < 1, "he stays at the hospital: " .. s.logs())
end)
T.test("held over a floor that went, then sent elsewhere: he is not left frozen", function()
    local s = W.new()
    s.kept()
    local pk = s.w.parking.inside
    s.turn(1)
    s.w.parking.up.standing = true
    local ray = s.w.port.ray
    s.w.port.ray = function() return nil end
    T.truthy(s.turn(2, function() return s.w.parking.catch ~= nil end), "held: " .. s.logs())
    T.truthy(s.w.held, "he is held")
    local held = s.w.held
    s.w.me = { x = s.ocean.access.x - 400, y = s.ocean.access.y, z = GROUND + 1, h = 0 }
    s.w.port.ray = ray
    s.turn(2)
    T.truthy(held and not s.w.held, "free again")
end)
T.test("held in his car over a floor that went, and he gets out: the car is not left frozen", function()
    local s = W.new()
    local uid, c = s.kept()
    s.sit(c) s.turn(1)
    local ray = s.w.port.ray
    s.w.port.ray = function() return nil end
    T.truthy(s.turn(2, function() return s.w.parking.catch ~= nil end), "held: " .. s.logs())
    T.truthy(c.held, "with his car")
    s.rise()
    s.w.port.ray = ray
    s.turn(2)
    T.truthy(not c.held and not s.w.held and s.g.garage:uid_of(c.handle) == uid, "both free")
end)
T.test("somebody sits in his car when the level goes: it does not fall with them", function()
    local s = W.new()
    local uid, c = s.kept()
    c.driver = string.rep("n", 16)                                      -- (nobody can make this person leave)
    T.truthy(s.lift_up(), "up")
    s.turn(40)
    none_below(s, "with somebody in it")
    c.driver = nil
    s.turn(6)
    T.truthy(s.count() == 0 and s.g.garage:car(uid).at == "i", "then it is on its place: " .. s.logs())
end)
T.test("the game tells no list of the cars when the level goes", function()
    local s = W.new()
    local c = s.spawn()
    s.drive_in(c)
    s.rise() s.turn(0.5)                                    -- in the lane, kept nowhere
    s.cabin()
    s.w.blind = true
    L.pick(s.w, "Street")
    s.turn(60)
    none_below(s, "without a list")
    T.equal(s.count(), 1)
end)
T.test("the save refuses when the level goes: his car is on its place all the same", function()
    local s = W.new()
    local uid, c, pk = s.kept()
    s.sit(c)
    c.x, c.y = pk.frame.x, pk.frame.y + 4                  -- out of its place, still on the level
    s.turn(1.5)
    s.rise() s.turn(0.2)
    T.equal(s.g.garage:car(uid).at, "o")
    for _, name in ipairs(require("vcl_garage").SAVE_NAMES) do s.g.fail[name] = true end
    T.truthy(s.lift_up(), "up")
    s.turn(30)
    none_below(s, "the save refuses")
    T.truthy(s.count() == 0 and s.g.garage:car(uid).at == "i", "a record: " .. s.logs())
    s.g.fail = {}
    s.turn(8)
    T.equal(next(s.g.garage.later), nil)
end)
T.test("a car left in the lane waits below: the game takes it away and puts it back, it does not fall", function()
    local s = W.new({ keeps = 150 })
    no_free_place(s)
    local c = s.spawn()
    s.drive_in(c)
    s.rise() s.turn(0.5)
    T.truthy(s.lift_up(), "up")
    s.turn(3)
    T.truthy(c.held and c.z < 0, "held below")
    s.away() s.turn(2)
    T.equal(s.count(), 0)
    for _, k in ipairs(s.g.w.stored) do k.held = false end  -- (another handle, nothing is known of what held it)
    s.at(s.ocean.access.x + 8, s.ocean.access.y)
    s.turn(12)
    none_below(s, "put back by the game")
    T.equal(s.count(), 1)
end)
T.test("a car waits below and the plan of the parking gets smaller: it is not let go beside the floor", function()
    local s = W.new({ preset = "luxury12" })
    no_free_place(s)
    local c = s.spawn()
    local pk = s.drive_in(c)
    local far = pk.spots[#pk.spots]
    s.onto(c, { x = far.x, y = far.y, h = far.h })
    s.rise() s.turn(0.3)
    T.truthy(s.lift_up(), "up")
    s.turn(3)
    T.truthy(c.held, "held")
    s.ocean.preset, s.w.parking.dirty = "compact4", true
    s.turn(1)
    local other = s.spawn()
    s.drive_in(other)
    s.turn(6)
    none_below(s, "beside the smaller floor")
end)
T.test("a car waits below and the home is his no more: it is in the street when he comes by", function()
    local s = W.new()
    no_free_place(s)
    local c = s.spawn()
    s.drive_in(c)
    s.rise() s.turn(0.5)
    T.truthy(s.lift_up(), "up")
    s.turn(3)
    T.truthy(c.held and c.z < 0, "held below")
    s.at(s.ocean.access.x - 60, s.ocean.access.y)
    T.truthy(s.g.core:sell(s.g.suburban))
    s.turn(3)
    s.w.parking:changed()
    s.at(s.ocean.access.x + 8, s.ocean.access.y)
    s.turn(6)
    T.truthy(c.z > GROUND - 1 and not c.held and not c.frozen, "z=" .. c.z .. " " .. s.logs())
end)
T.test("the script stops while his kept car stands on the level: nothing is left there to fall", function()
    local s = W.new()
    local uid = s.kept()
    s.restart()
    s.turn(10)
    none_below(s, "after the script")
    T.truthy(up_there(s), "he is in the street: " .. s.logs())
    T.truthy(s.g.garage:car(uid) ~= nil and s.g.garage:car(uid).at == "i" and s.count() == 0)
end)
T.test("the script is gone without a word: his car that fell is on its place again", function()
    local s = W.new()
    local uid, c = s.kept()
    s.w.parking.o.port = setmetatable({}, { __index = function() return function() end end })
    s.at(s.ocean.access.x + 5, s.ocean.access.y)
    s.restart({ crash = true })
    c.z = -150
    s.turn(10)
    none_below(s, "found by its handle")
    T.truthy(s.g.garage:car(uid).at == "i" and s.count() == 0, "its place: " .. s.g.garage:car(uid).at .. s.logs())
end)
T.test("two seconds a picture: he and his car still get there", function()
    local s = W.new()
    local uid = s.kept()
    s.sit((s.g.w.cars[s.g.garage.live[uid].e]))
    s.to_gate()
    s.press = true
    s.turn(30, function() return s.w.parking.inside == nil and s.settled() end, 0.5)
    s.turn(6, nil, 0.5)
    T.truthy(up_there(s) and s.w.seat ~= nil, "out: " .. s.logs())
    none_below(s, "slow")
end)
