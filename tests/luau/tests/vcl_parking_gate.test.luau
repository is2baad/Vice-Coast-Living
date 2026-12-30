-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The gate of a parking: open when he arrives, closed behind him, never on a car nor on somebody, and a way out on foot.
local T = require("vise_test")
local L = require("vcl_parking_world")
local Lift = require("vcl_lift")
local Lobby = require("vcl_lobby")
local Plan = require("vcl_parking_plan")

local CAR, A = L.CAR, L.SITE.access
local function run(w, seconds, stop)
    for k = 1, math.floor(seconds / 0.05 + 0.5) do
        if k % 8 == 0 then T.wait(1) end
        w.tick(0.05)
        if stop and stop() then return true end
    end
    return stop == nil
end
local function press(w) w.press = true w.tick(0.05) end
local function drive_in(w)
    w.car(CAR, A.x, A.y, A.h)
    w.seat = CAR
    run(w, 0.2)
    press(w)
    T.truthy(run(w, 8, function() return w.parking.inside ~= nil and w.parking.trip == nil end), "he is in: " .. tostring(w.logs[#w.logs]))
    return w.parking.inside
end
-- A point of the level: metres inside the gate, metres aside.
local function at(pk, far, aside)
    local gx, gy, gz, h = L.PLANS.at(L.PLAN, pk.frame, L.PLAN.gate)
    return gx - math.sin(h) * far + math.cos(h) * (aside or 0), gy + math.cos(h) * far + math.sin(h) * (aside or 0), gz, h
end
local function put(w, pk, far, aside, turn)
    local c, x, y, _, h = w.cars[CAR], at(pk, far, aside)
    c.x, c.y, c.h = x, y, h + (turn or 0)
end
local function stands(w, pk)        -- how high the door stands over its place
    for _, ob in ipairs(w.parking.build.shells[pk.id].objs) do if ob.kind == "gate" then return w.objects[ob.e].z - ob.it.z0 end end
    return nil
end

T.test("it stands open when he arrives, stays open while his car is under it, and closes softly behind", function()
    local w = L.world()
    local pk = drive_in(w)
    T.truthy(w.parking.gate.k == 1 and math.abs(stands(w, pk) - 3.3) < 0.01, "open as the picture comes back: " .. tostring(stands(w, pk)))
    put(w, pk, 1.5)
    run(w, 6)
    T.truthy(w.parking.gate.k == 1, "his tail is under it: it waits")
    put(w, pk, 7)
    local heard = #w.sounds
    T.truthy(run(w, 6, function() return w.parking.gate.k < 1 end) and #w.sounds == heard + 1 and w.sounds[#w.sounds] == "gate", "it closes, and is heard")
    -- (softly: at the start, in the middle)
    local z0 = stands(w, pk)
    w.tick(0.05)
    local first = z0 - stands(w, pk)
    run(w, 1)
    local z1 = stands(w, pk)
    w.tick(0.05)
    T.truthy(z1 - stands(w, pk) > 3 * first, "slow at first: " .. first .. ", " .. z1 - stands(w, pk))
    T.truthy(run(w, 3, function() return w.parking.gate.k == 0 end) and math.abs(stands(w, pk)) < 0.001, "shut")
    local calls = w.calls
    local place, moved = w.props.place, 0
    w.props.place = function(...) moved = moved + 1 return place(...) end
    run(w, 1)
    T.truthy(moved == 0, "and nothing moves any more")
end)

T.test("never on a car of his, on somebody, nor when the game does not tell", function()
    for _, case in ipairs({ "car", "person", "blind" }) do
        local w = L.world()
        local pk = drive_in(w)
        put(w, pk, 7)
        local x, y, z, h = at(pk, 0.4, 1)
        if case == "car" then w.car("other", x, y, h + 1.2).z = z + 0.6 elseif case == "person" then w.peds.p = { e = "p", x = x, y = y, z = z + 1, h = 0 } else w.blind = true end
        run(w, 8)
        T.truthy(w.parking.gate.k == 1, case .. ": it stays open")
        w.cars.other, w.peds.p, w.blind = nil, nil, nil
        T.truthy(run(w, 5, function() return w.parking.gate.k == 0 end), case .. " gone: it closes")
    end
end)

T.test("one that comes under it while it closes sends it up again", function()
    local w = L.world()
    local pk = drive_in(w)
    put(w, pk, 7)
    T.truthy(run(w, 8, function() return w.parking.gate.k < 0.7 end), "it closes")
    local x, y, z = at(pk, 0, -1)
    w.peds.p = { e = "p", x = x, y = y, z = z + 1, h = 0 }
    T.truthy(run(w, 3, function() return w.parking.gate.k == 1 end), "up again: " .. w.parking.gate.k)
    w.peds.p = nil
    T.truthy(run(w, 5, function() return w.parking.gate.k == 0 end), "and shut")
end)

T.test("another level, or a long car across the lane, does not hold it", function()
    local w = L.world()
    local pk = drive_in(w)
    put(w, pk, 7)
    local x, y, z = at(pk, 0)
    w.car("above", x, y, 0).z = z + 40
    w.cars.above.held = true
    local bx, by, bz, bh = at(pk, 3.2, 3)
    w.car("parked", bx, by, bh).z = bz + 0.6
    T.truthy(run(w, 8, function() return w.parking.gate.k == 0 end), "it closes")
end)

T.test("on foot: it opens for him, he walks out ; and closes when he turns away", function()
    local w = L.world()
    local pk = drive_in(w)
    put(w, pk, 7, 3)
    run(w, 7)
    w.seat = nil
    local x, y, z = at(pk, 5)
    w.me = { x = x, y = y, z = z + 1, h = 0 }
    run(w, 1)
    T.truthy(w.parking.gate.k == 0 and w.hint == nil, "from afar nothing: " .. tostring(w.hint))
    w.me.x, w.me.y = at(pk, 1.8)
    T.truthy(run(w, 3, function() return w.parking.gate.k == 1 end) and w.hint == "E   Walk out", "it opens: " .. tostring(w.hint))
    w.me.x, w.me.y = at(pk, 5)
    T.truthy(run(w, 8, function() return w.parking.gate.k == 0 end), "he goes back in: it shuts")
    w.me.x, w.me.y = at(pk, 1.8)
    run(w, 2.5)
    press(w)
    T.truthy(run(w, 8, function() return w.parking.inside == nil and w.parking.trip == nil end), "he is out: " .. tostring(w.logs[#w.logs]))
    T.truthy(w.me.x == 212 and w.me.z == 11 and not w.fell, "at the door of the building")
end)

T.test("walking out keeps his cars first, as the other ways do", function()
    local asked = 0
    local g = { places = function() return {} end, may_enter = function() return true end, uid_of = function() return nil end, settled = function() return true end,
        park = function() asked = asked + 1 return true, "kept" end }
    local w = L.world({ garage = g })
    local pk = drive_in(w)
    put(w, pk, 7, 3)
    run(w, 6)
    w.seat = nil
    w.me = { x = 0, y = 0, z = pk.frame.z + 1, h = 0 }
    w.me.x, w.me.y = at(pk, 1.8)
    run(w, 2.5)
    press(w)
    T.truthy(run(w, 8, function() return w.parking.inside == nil and w.parking.trip == nil end) and asked == 1, "asked once: " .. asked)
end)

T.test("in every ready-made plan the lift, or the door, is not where the gate takes the key", function()
    for _, id in ipairs(Plan.presets()) do
        local plan = Plan.get(id)
        local g, p = plan.gate, plan.lift
        local f = { x = 0, y = 0, z = 0, heading = 0 }
        local gx, gy, _, gh = Plan.at(plan, f, g)
        local px, py, _, ph = Plan.at(plan, f, p)
        -- (where one stands before it: 0 to 1.4 m in front)
        for _, far in ipairs({ 0.4, 0.9, 1.4 }) do
            local x, y = px - math.sin(ph) * far, py + math.cos(ph) * far
            local dx, dy = x - gx, y - gy
            local inward, aside = -dx * math.sin(gh) + dy * math.cos(gh), dx * math.cos(gh) + dy * math.sin(gh)
            T.truthy(inward > 2.4 or math.abs(aside) > g.w / 2, plan.id .. ": " .. inward .. ", " .. aside)
        end
    end
end)
