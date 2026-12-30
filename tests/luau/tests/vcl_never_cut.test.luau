-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Every passage, cut at every moment by everything that can cut it: a save loaded, a death, another character, the script started again. He is
-- in the street, on a floor or in his home after, free, in the light ; his car is one record with one body at most ; nothing falls, nothing is paid.
local T = require("vise_test")
local L = require("vcl_parking_world")
local Play = require("vcl_garage_game")
local W = require("vcl_safe_world")
local GROUND = W.GROUND

local PASSAGES = {
    drive_in = function(s)
        if not s.drive_out() then error("out") end
        s.turn(1)
        local c, a = s.g.w.cars[s.w.seat], s.ocean.access
        c.x, c.y = a.x + 30, a.y s.turn(1)
        c.x, c.y, c.h = a.x, a.y, a.h
        T.truthy(s.turn(5, function() return s.w.hint == "E   Drive in" end), "the key: " .. s.logs())
        s.key()
    end,
    drive_out = function(s) s.to_gate() s.key() end,
    lift = function(s) s.rise() s.turn(0.2) s.cabin() T.truthy(L.pick(s.w, "Street"), "street") end,
    call = function(s)
        s.rise() s.turn(0.2) s.lift_up() s.turn(1)
        local f = s.ocean.foot
        s.at(f.x, f.y)
        T.truthy(s.turn(6, function() return s.w.hint == "E   Take the lift" end), "the lift: " .. s.logs())
        s.key()
    end,
    home = function(s)
        s.rise() s.turn(0.2) s.cabin()
        local n = nil
        for _, r in ipairs(s.w.asked.rows) do if r.fn and r.text ~= "Street" then n = r end end
        T.truthy(n, "a home") n.fn()
    end,
}
local CUTS = {
    load = function(s, k) s.load(k) end,
    wheel = function(s, k) s.load(k, { car = true }) end,
    dies = function(s) s.w.dead = true s.turn(1) s.w.dead = false s.away() end,
    other = function(s) s.who = "lucia" if s.w.seat then s.rise() end s.away() end,
    restart = function(s) s.restart() end,
    crash = function(s) s.restart({ crash = true }) end,
}
for name, passage in pairs(PASSAGES) do
    T.test("cut at every moment: " .. name, function()
        for what, cut in pairs(CUTS) do
            for moment = 0, 4 do
                local at = name .. ", " .. what .. " after " .. moment * 0.9 .. " s: "
                local s = W.new() s.quick = 32
                local uid, c = s.kept()
                s.sit(c) s.turn(0.5)
                local look, plate, money = Play.copy(c), c.plate, s.g.money
                local k = s.save()
                s.turn(0.5)
                passage(s)
                s.turn(moment * 0.9 + 0.05)
                s.worst = 0
                cut(s, k)
                T.truthy(s.turn(40, function() return s.settled() and s.w.curtain == 0 and not s.w.held and not s.w.remote.job and (s.w.me.z > W.DEEP or s.w.parking.inside or s.w.remote.inside) end), at .. "it never ends, " .. s.logs())
                s.turn(8)
                T.truthy(not s.error, at .. tostring(s.error))
                T.truthy(s.worst < 6 and s.void == 0, at .. "he falls, " .. s.worst .. " " .. s.logs())
                for _, v in pairs(s.g.w.cars) do T.truthy(v.void == 0, at .. "a car falls, " .. s.logs()) end
                T.truthy(#s.g.garage.d.cars == 1 and s.g.garage:car(uid) ~= nil and s.bodies(uid) <= 1 and s.g.money == money, at .. "his car, " .. s.bodies(uid))
                -- And it can be had: on its place, as it was.
                if s.w.seat then s.rise() end
                s.away() s.turn(6)
                s.g.garage:bring_back(uid) s.turn(4)
                s.drive_in(s.spawn()) s.rise() s.turn(8)
                local l = s.g.garage.live[uid]
                local b = l and l.e and s.g.w.cars[l.e]
                T.truthy(b and not l.step and b.plate == plate and b.slots[s.g.w.P1] == look.slots[s.g.w.P1] and s.bodies(uid) == 1, at .. "on its place again, " .. s.logs())
            end
        end
    end)
end

T.test("twelve cars at once, three pictures a second: each one is there once, as it was", function()
    local s = W.new({ preset = "luxury12", own = { "suburban", "starter" } })
    s.turn(1)
    local n = 2
    while s.g.garage:buy("pk_ocean", "place") do n = n + 1 s.turn(0.5) end
    T.truthy(n >= 11, "places: " .. n)
    local looks = {}
    for k = 1, n do
        local c = s.spawn()
        c.slots[s.g.w.WHEEL] = 0x20000001 + k % 5
        local pk = s.drive_in(c)
        looks[s.keep(c, s.free(pk))] = table.clone(c.slots)
        s.rise() s.turn(0.2) s.lift_up()
        s.away() s.turn(5, nil, 0.3)
        s.at(s.ocean.access.x + 5, s.ocean.access.y) s.turn(0.5)
        T.equal(s.count(), 0)
    end
    s.drive_in(s.spawn()) s.rise()
    s.turn(60, nil, 0.33)
    T.equal(s.count(), n + 1)
    for uid, look in pairs(looks) do
        T.equal(s.bodies(uid), 1)
        for slot, i in pairs(look) do T.equal(s.g.w.cars[s.g.garage.live[uid].e].slots[slot], i) end
    end
end)
