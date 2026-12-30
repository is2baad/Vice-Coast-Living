-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The car he asks for, brought to the gate: the same one, its nose to the street, in the dark, and back on its place when it cannot stand there.
local T = require("vise_test")
local L = require("vcl_parking_world")
local Plan = require("vcl_parking_plan")

local CAR, A = L.CAR, L.SITE.access
local function run(w, seconds, stop)
    for k = 1, math.floor(seconds / 0.05 + 0.5) do
        if k % 4 == 0 then T.wait(1) end
        w.tick(0.05)
        if stop and stop() then return true end
    end
    return stop == nil
end
-- He is in, on foot in the lane, his car on place 1 and the entrance free.
local function inside(id)
    local site = {}
    for k, v in pairs(L.SITE) do site[k] = v end
    site.preset = id
    local w = L.world({ plans = Plan, site = site, delay = 0.02, garage = { o = {}, uid_of = function() return 1 end, places = function() return {} end, may_enter = function() return true end, settled = function() return true end } })
    w.parking:watch(w.parking.o.garage())
    w.car(CAR, A.x, A.y, A.h)
    w.seat = CAR
    run(w, 0.2)
    w.press = true
    T.truthy(run(w, 20, function() return w.parking.inside ~= nil and w.parking.trip == nil end), id .. ": in: " .. tostring(w.logs[#w.logs]))
    local pk, c = w.parking.inside, w.cars[CAR]
    local far, at = -1, nil
    local dx, dy = Plan.at(pk.plan, pk.frame, pk.plan.drive)
    for _, s in ipairs(pk.spots) do local d = (s.x - dx) ^ 2 + (s.y - dy) ^ 2 if d > far then far, at = d, s end end
    c.x, c.y, c.h = at.x, at.y, at.h
    w.seat = nil
    w.me = { x = dx, y = dy, z = pk.frame.z + 1, h = 0 }
    run(w, 1)
    return w, pk, c, w.parking.o.garage().o.fetch, at
end

for _, id in ipairs(Plan.presets()) do
    T.test("brought to the gate: " .. id, function()
        local w, pk, c, fetch = inside(id)
        local n = #w.moves
        local ok, why = fetch(CAR, pk.id)
        T.truthy(ok, id .. ": " .. tostring(why))
        T.truthy(run(w, 5, function() return w.parking.trip == nil end), "over")
        local gx, gy, _, gh = Plan.at(pk.plan, pk.frame, pk.plan.gate)
        local dx, dy = c.x - gx, c.y - gy
        local inward = -dx * math.sin(gh) + dy * math.cos(gh)
        T.truthy(inward > 2.4 and inward < 5, "before the gate, not under it: " .. inward)
        T.truthy(math.abs(math.cos(c.h - gh) + 1) < 0.001, "its nose to the street")
        for i = n + 1, #w.moves do T.truthy(w.moves[i].curtain > 0.99, "nothing moves in the light") end
        T.truthy(not c.held and not w.fell and w.parking.at == "level", "an ordinary car, nobody fell")
        local d = math.sqrt((w.me.x - c.x) ^ 2 + (w.me.y - c.y) ^ 2)
        T.truthy(d > 1.4 and d < 2.2, "he is at its door: " .. d)
        -- (seen in game on 30 Dec 2026: he turned his back to it, and F took the car he looked at)
        T.truthy((-math.sin(w.me.h) * (c.x - w.me.x) + math.cos(w.me.h) * (c.y - w.me.y)) / d > 0.99, "and looks at it")
        w.seat = CAR
        T.truthy(run(w, 3, function() return w.hint == "E   Drive out" end), "and can drive out: " .. tostring(w.hint))
    end)
end

T.test("refused, and nothing moves: something at the gate, another parking, he sits in a car, he is not there", function()
    local w, pk, c, fetch = inside("compact4")
    local x, y = c.x, c.y
    T.equal(select(2, fetch(CAR, "pk_other")), "no_gate")
    local gx, gy, gz = Plan.at(pk.plan, pk.frame, pk.plan.drive)
    w.car("other", gx + 1, gy, 0).z = gz + 0.6
    T.equal(select(2, fetch(CAR, pk.id)), "gate")
    w.cars.other = nil
    w.seat = CAR T.equal(select(2, fetch(CAR, pk.id)), "wait") w.seat = nil
    w.blind = true T.equal(select(2, fetch(CAR, pk.id)), "wait") w.blind = nil
    T.truthy(c.x == x and c.y == y and w.parking.trip == nil, "it stands where it was")
end)

T.test("a car that does not stand there is back on its place", function()
    local w, pk, c, fetch, s = inside("compact4")
    local gx, gy = Plan.at(pk.plan, pk.frame, pk.plan.drive)
    w.stuck = function(x, y) return math.abs(x - gx) < 1 and math.abs(y - gy) < 1 end
    local size = w.port.upright
    T.truthy(fetch(CAR, pk.id))
    T.truthy(run(w, 5, function() return w.parking.trip == nil end))
    T.truthy(c.x == s.x and c.y == s.y and math.abs(c.z - pk.frame.z - 0.6) < 0.01, "on its place")
    T.truthy(string.find(w.notes[#w.notes] or "", "back where it was", 1, true), "and he is told")
end)
