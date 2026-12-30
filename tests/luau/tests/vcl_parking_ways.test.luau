-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The lift that comes by itself when he walks up to it: once, not for who stands there, nor for who was just put there by a passage.
local T = require("vise_test")
local L = require("vcl_parking_world")
local Shell = require("vcl_shell")

local CAR, A = L.CAR, L.SITE.access
local function run(w, seconds, stop)
    for k = 1, math.floor(seconds / 0.05 + 0.5) do
        if k % 8 == 0 then T.wait(1) end
        w.tick(0.05)
        if stop and stop() then return true end
    end
    return stop == nil
end
-- He is on foot in the level, `out` metres before the lift.
local function inside(out)
    local w = L.world()
    w.car(CAR, A.x, A.y, A.h)
    w.seat = CAR
    run(w, 0.2)
    w.press = true w.tick(0.05)
    T.truthy(run(w, 8, function() return w.parking.inside ~= nil and w.parking.trip == nil end))
    local pk = w.parking.inside
    w.seat = nil
    w.to = function(d) w.me.x, w.me.y = Shell.world(Shell.axes(pk.cabin), 0, -d, 0) w.me.z = pk.frame.z + 1 end
    -- He walks at 1.5 m/s from one distance to another.
    w.walk = function(from, to) for k = 1, math.floor(math.abs(to - from) / 0.075) do w.to(from + (to > from and 0.075 or -0.075) * k) w.tick(0.05) if k % 8 == 0 then T.wait(1) end end end
    w.to(out)
    run(w, 0.5)
    return w, pk, w.parking.lift
end

T.test("he walks up to it: called by itself, and open when he is there ; no key", function()
    local w, _, lift = inside(9)
    run(w, 13)
    T.truthy(lift:shut())
    w.walk(9, 5.3) T.truthy(lift:shut() and not lift.call, "not yet")
    w.walk(5.3, 1.2)
    T.truthy(lift.want == 1 and lift.k > 0.3, "its doors move: " .. lift.k)
    T.truthy(run(w, 1.5, function() return lift:open() end), "open")
end)

T.test("it does not come for who stands near it, and not twice", function()
    local w, _, lift = inside(3)
    run(w, 14) T.truthy(lift:shut() and not lift.call, "put there by a passage")
    w.walk(3, 6) w.walk(6, 3) T.truthy(lift:shut() and not lift.call, "he never went away")
    w.walk(3, 8) w.walk(8, 3) T.truthy(lift.call or lift.want == 1, "now he has")
    run(w, 25) T.truthy(lift:shut(), "nobody came in: it shut")
    run(w, 10) T.truthy(lift:shut() and not lift.call, "and stays so")
    w.to(2.4) run(w, 0.2) w.press = true w.tick(0.05) T.truthy(lift.call ~= nil, "the key still calls it")
end)

T.test("not for a car", function()
    local w, _, lift = inside(9)
    run(w, 13)
    w.seat = CAR
    w.walk(9, 3)
    T.truthy(lift:shut() and not lift.call)
end)
