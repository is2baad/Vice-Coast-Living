-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Every ready-made plan of vcl_parking_plan, played: in by car, to a place, to the lift, out by the gate.
local T = require("vise_test")
local L = require("vcl_parking_world")
local Lift = require("vcl_lift")
local Shell = require("vcl_shell")
local ok, Plan = pcall(require, "vcl_parking_plan")
if not ok then
    T.test("no plans in this tree", function() T.truthy(true, "nothing to play") end)
    return
end
local function run(w, seconds, stop)
    for k = 1, math.floor(seconds / 0.05 + 0.5) do
        if k % 2 == 0 then T.wait(1) end
        w.tick(0.05)
        if stop and stop() then return true end
    end
    return stop == nil
end
for _, id in ipairs(Plan.presets()) do
    T.test("played: " .. id, function()
        local site = {}
        for k, v in pairs(L.SITE) do site[k] = v end
        site.preset = id
        local plan = Plan.get(id)
        local w = L.world({ plans = Plan, data = require("vcl_parking_plan_data"), site = site, delay = 0.02 })
        local a = site.access
        local c = w.car(L.CAR, a.x, a.y, a.h)
        w.seat = L.CAR
        run(w, 0.2)
        w.press = true
        T.truthy(run(w, 12, function() return w.parking.inside ~= nil and w.parking.trip == nil end), "in: " .. table.concat(w.notes, " ") .. tostring(w.parking.said))
        local pk = w.parking.inside
        T.truthy(w.most <= 270, "objects: " .. w.most)
        T.truthy(#pk.spots == #plan.bays, "places")
        -- The lift: its doorway is at the edge of the room, its cabin outside of it or against a wall.
        if pk.cabin then
            local x, y, z = Lift.stand(pk.cabin)
            local far, deep = Shell.room(Shell.axes(pk.frame), x, y, z)
            T.truthy(Shell.inside(pk.frame, plan.w, plan.d, x, y, z, 5), string.format("the cabin is near the room: %.1f %.1f", far, deep))
            T.truthy(run(w, 3, function() return w.parking:_cabin_whole(pk) end), "the cabin is whole")
            for _, b in ipairs(pk.spots) do
                local ax = Shell.axes(pk.cabin)
                local s, n = Shell.room(ax, b.x, b.y, b.z)
                T.truthy(not (math.abs(s) < 1.6 and n > -2.2 and n < 4), "place " .. b.n .. " leaves the lift free")
            end
        end
        local gx, gy, _, gh = Plan.at(plan, pk.frame, plan.gate)
        c.x, c.y, c.h = gx - math.sin(gh) * 4, gy + math.cos(gh) * 4, gh + math.pi
        run(w, 0.2)
        T.truthy(w.hint == "E   Drive out", "the gate: " .. tostring(w.hint))
        w.press = true
        T.truthy(run(w, 8, function() return w.parking.inside == nil and w.parking.trip == nil end), "out: " .. tostring(w.logs[#w.logs]))
        T.truthy(c.z > 10 and not w.fell and not w.both, "in the street, nobody fell")
    end)
end
