-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The lamps of a level: low when nobody is there, up round him, down behind him, never more nor stronger than they were made.
local T = require("vise_test")
local L = require("vcl_parking_world")
local Plan = require("vcl_parking_plan")

local CAR = L.CAR
local function run(w, seconds, stop)
    for k = 1, math.floor(seconds / 0.05 + 0.5) do
        if k % 4 == 0 then T.wait(1) end
        w.tick(0.05)
        if stop and stop() then return true end
    end
    return stop == nil
end
local function world(id)
    local site = {}
    for k, v in pairs(L.SITE) do site[k] = v end
    site.preset = id
    local w = L.world({ plans = Plan, site = site, delay = 0.02 })
    w.glow, w.calls_glow, w.top = {}, 0, 0
    w.props.glow = function(e, k) w.glow[e], w.calls_glow, w.top = k, w.calls_glow + 1, math.max(w.top, k) end
    local a = site.access
    w.car(CAR, a.x, a.y, a.h)
    w.seat = CAR
    run(w, 0.2)
    w.press = true
    T.truthy(run(w, 20, function() return w.parking.inside ~= nil end), id .. ": in")
    return w, w.parking.inside
end
local function lamps(w, pk)
    local out = {}
    for _, ob in ipairs(w.parking.build.shells[pk.id].objs) do
        if ob.kind == "lamp" and ob.it.glow then out[#out + 1] = { x = ob.it.x, y = ob.it.y, k = w.glow[ob.e] / ob.it.glow[1] } end
    end
    return out
end
local function far(p, q) return math.sqrt((p.x - q.x) ^ 2 + (p.y - q.y) ^ 2) end

T.test("in the largest plan: on round him, low at the other end, and they follow him", function()
    local w, pk = world("hotel20")
    run(w, 3)
    local c = w.cars[CAR]
    local on, low = 0, 0
    for _, l in ipairs(lamps(w, pk)) do
        if far(l, c) < 8.5 then on = on + 1 T.truthy(math.abs(l.k - 1) < 0.001, "on near him: " .. l.k) end
        if far(l, c) > 12 then low = low + 1 T.truthy(math.abs(l.k - 0.35) < 0.001, "low far from him: " .. l.k) end
    end
    T.truthy(on > 0 and low > 0, on .. " on, " .. low .. " low")
    local before = w.calls_glow
    run(w, 3)
    T.truthy(w.calls_glow == before, "nothing is asked of the game while nothing changes")
    -- To the other end.
    local last = pk.spots[#pk.spots]
    local from = { x = c.x, y = c.y }
    for _, s in ipairs(pk.spots) do if far(s, from) > far(last, from) then last = s end end
    c.x, c.y = last.x, last.y
    run(w, 12)
    for _, l in ipairs(lamps(w, pk)) do
        if far(l, c) < 8.5 then T.truthy(l.k > 0.99, "on where he is now") end
        if far(l, c) > 12 then T.truthy(l.k < 0.36, "down where he was: " .. l.k) end
    end
    T.truthy(w.top <= 110, "never over the strength of the look: " .. w.top)
end)

T.test("they come on softly, not all of a sudden", function()
    local w, pk = world("compact4")
    local most, was = 0, nil
    for _ = 1, 40 do
        w.tick(0.05)
        for i, l in ipairs(lamps(w, pk)) do
            if was then most = math.max(most, math.abs(l.k - (was[i] or l.k))) end
            was = was or {}
            was[i] = l.k
        end
    end
    T.truthy(most > 0 and most < 0.3, "the largest step: " .. most)
end)

T.test("a game that refuses costs a line in the log, not the level", function()
    local w, pk = world("compact4")
    w.props.glow = function() error("no") end
    w.parking.lamps = nil
    for _, ob in ipairs(w.parking.build.shells[pk.id].objs) do ob.lit = nil end
    run(w, 2)
    T.truthy(w.parking.inside == pk and (w.parking.faults or 0) == 0 and L.logged(w, "ERROR|lights") ~= nil, "still there")
end)
