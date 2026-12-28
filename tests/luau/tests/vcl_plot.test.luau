-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Is there room for a home right here? A flat world with boxes in it.
local T = require("vise_test")         local t = 0
local Plot = require("vcl_plot")
local Remote = require("vcl_remote")
local Shell = require("vcl_shell")

-- ground(x, y) -> z or nil ; boxes: { x0, y0, z0, x1, y1, z1 }.
local function world(ground, boxes)
    return function(ax, ay, az, bx, by, bz)
        local best, at = 2, nil
        if ax == bx and ay == by and bz < az then
            local z = ground(ax, ay)
            if z and z <= az and z >= bz then best, at = (az - z) / (az - bz), true end
        end
        for _, b in ipairs(boxes or {}) do
            local t0, t1 = 0, 1
            for _, q in ipairs({ { ax, bx, b[1], b[4] }, { ay, by, b[2], b[5] }, { az, bz, b[3], b[6] } }) do
                local dir = q[2] - q[1]
                if math.abs(dir) < 1e-9 then
                    if q[1] < q[3] or q[1] > q[4] then t0, t1 = 2, 1 end
                else
                    local u, v = (q[3] - q[1]) / dir, (q[4] - q[1]) / dir
                    t0, t1 = math.max(t0, math.min(u, v)), math.min(t1, math.max(u, v))
                end
            end
            if t0 <= t1 and t0 < best then best, at = t0, true end
        end
        if at then return ax + (bx - ax) * best, ay + (by - ay) * best, az + (bz - az) * best end
    end
end
local FLAT = function() return 5 end
local SPOT = { x = 10, y = 20, z = 6, heading = 0 }      -- he looks north: ahead is +y, right is +x
local AHEAD = Remote.SITE_AHEAD

T.test("flat open ground: free, and the home stands on it", function()
    local s = Plot.check(world(FLAT), SPOT, 8, 6, AHEAD)
    T.truthy(s, "free")
    T.equal(s.z, 5 + Shell.STAND)
    local h = Remote.create({}, s, { w = 8, d = 6, place = "site" })
    T.truthy(h and h.place == "site" and math.abs(h.floor - 5 - Remote.SITE_UP) < 1e-6, "made on it")
end)

T.test("a car, a post, a low wall, a sign overhead: refused, and he is told where", function()
    local function code(box, w, d) local s, why, place = Plot.check(world(FLAT, { box }), SPOT, w or 8, d or 6, AHEAD) return s == nil and why, place end
    local why, place = code({ 7, 24, 5.2, 9, 28, 6.5 })
    T.equal(why, "thing")
    T.truthy(string.find(place, "ahead", 1, true) and string.find(place, "left", 1, true), place)
    T.equal(code({ 11.45, 22.9, 5, 11.6, 23.05, 9 }), "thing")
    T.equal(code({ 5, 24, 5, 15, 24.1, 5.8 }), "thing")
    T.equal(code({ 0, 0, 9.5, 30, 40, 9.6 }), "roof")
    -- The same car beside a smaller room is no trouble.
    T.truthy(Plot.check(world(FLAT, { { 3, 24, 5.2, 5, 28, 6.5 } }), SPOT, 5, 5, AHEAD), "beside")
    T.wait(1)
end)

T.test("the edge of a roof, a hole, a slope", function()
    local function code(g) local s, why = Plot.check(world(g), SPOT, 8, 6, AHEAD) return s == nil and why end
    T.equal(code(function(_, y) return y < 25 and 5 or nil end), "edge")
    T.equal(code(function(x) return x < 13 and 5 or 2 end), "edge")
    T.equal(code(function(_, y) return 5 + (y - 20) * 0.04 end), "steep")
    T.equal(code(function() return nil end), "no_ground")
    local s = Plot.check(world(function(_, y) return 5 + (y - 20) * 0.012 end), SPOT, 8, 6, AHEAD)
    T.truthy(s and s.high > 5.06 and math.abs(s.z - s.high - Shell.STAND) < 1e-9, "a slight slope: on its highest point")
end)

T.test("turned any way, the same answer ; another home there is refused", function()
    for k = 0, 7 do
        local h = k * math.pi / 4 + 0.1
        local spot = { x = 100, y = -40, z = 6, heading = h }
        T.truthy(Plot.check(world(FLAT), spot, 10, 8, AHEAD), "free " .. k)
        local cx, cy = 100 - math.sin(h) * 6, -40 + math.cos(h) * 6
        local _, why = Plot.check(world(FLAT, { { cx - 0.8, cy - 0.8, 5, cx + 0.8, cy + 0.8, 6.4 } }), spot, 10, 8, AHEAD)
        T.equal(why, "thing")
        T.wait(1)
    end
    local _, why = Plot.check(world(FLAT), SPOT, 8, 6, AHEAD, { { x = 14, y = 24, z = 5, heading = 1, w = 8, d = 6 } })
    T.equal(why, "home")
    T.truthy(Plot.check(world(FLAT), SPOT, 8, 6, AHEAD, { { x = 60, y = 24, z = 5, heading = 1, w = 8, d = 6 } }), "far")
    for _, c in ipairs({ "thing", "edge", "steep", "roof", "home", "no_ground" }) do T.truthy(#Plot.say(c, "3 m ahead") > 20, c) end
end)

T.test("the outside of a home on open ground: stone from corner to corner, a roof, nothing higher, the door free", function()
    local Finish, Windows = require("vcl_finishes"), require("vcl_windows")
    local S = Finish.SLABS.travertine
    for _, q in ipairs({ { 6, 5 }, { 8, 7 }, { 12, 8 }, { 12, 12 } }) do
        local h = Remote.create({}, { x = 0, y = 0, z = 1, heading = 0 }, { w = q[1], d = q[2], place = "site" })
        T.truthy(h.finish.windows, "it has a view")
        local list, room = Shell.plan({ x = 0, y = 0, z = 0, heading = 0 }, h.w, h.d,
            { finish = h.finish, entry = { model = "mint_door_26a_1m1_xx_b", side = 1 }, outside = "travertine" })
        T.truthy(#list < Shell.MOST and (q[1] * q[2] > 100 or not room.plain), "weight " .. #list)
        local roof = false
        local spans = { front = {}, right = {}, back = {}, left = {} }
        for _, p in ipairs(list) do
            local top = nil
            if p.model == S.model then
                top = p.z + S.hi[3]
                -- the slab on the ground plan: 1.25 m along its own y axis, 2 cm along x
                local yaw = p.heading
                local bx, by = p.x - math.sin(yaw) * 1.25, p.y + math.cos(yaw) * 1.25
                local fx, fy = p.x + math.cos(yaw) * 0.02, p.y + math.sin(yaw) * 0.02     -- the face that is seen
                local lo, hi = math.min(p.x, bx), math.max(p.x, bx)
                if math.abs(by - p.y) > 1 then lo, hi = math.min(p.y, by), math.max(p.y, by) end
                if p.kind == "facade" then
                    local side
                    if math.abs(by - p.y) < 0.01 then side = p.y < 0 and "front" or "back" T.truthy(side == "front" and fy < p.y or side == "back" and fy > p.y, "faces out " .. side)
                    else side = p.x < 0 and "left" or "right" T.truthy(side == "left" and fx < p.x or side == "right" and fx > p.x, "faces out " .. side) end
                    table.insert(spans[side], { lo, hi })
                end
            elseif p.kind == "tile" then T.truthy(p.y > -0.41, "the floor stays in the house: " .. p.y)
            elseif p.kind == "ceiling" and p.model == Shell.FLOOR.name then roof = true T.truthy(p.z < 2.95, "roof " .. p.z)
            elseif p.model == Windows.BLOCK.model and p.pitch then top = p.z + 2.5
            elseif p.model == Windows.PANELS[1].model or p.model == Windows.PANELS[2].model then top = p.z + 3.6 end
            if top then T.truthy(top < 3.05, p.model .. " goes up to " .. top) end
        end
        T.truthy(roof, "a roof")
        local W, D = h.w / 2 + Shell.THICK, h.d + Shell.THICK
        local want = { front = { { -W, -0.62 }, { 0.62, W } }, left = { { -Shell.THICK, D } }, right = { { -Shell.THICK, D } }, back = { { -W, -W + 1.2 }, { W - 1.2, W } } }
        for side, list_ in pairs(want) do
            for _, r in ipairs(list_) do
                for k = 0, 40 do
                    local at, ok = r[1] + (r[2] - r[1]) * k / 40, false
                    for _, s in ipairs(spans[side]) do if at >= s[1] - 0.005 and at <= s[2] + 0.005 then ok = true end end
                    if not ok then T.truthy(false, side .. " open at " .. at) end
                end
            end
        end
        for side, list_ in pairs(spans) do
            local lo, hi = -W, W
            if side == "left" or side == "right" then lo, hi = -Shell.THICK, D end
            for _, s in ipairs(list_) do T.truthy(s[1] >= lo - 0.001 and s[2] <= hi + 0.001, side .. " goes past a corner: " .. s[1] .. " " .. s[2]) end
        end
        for _, s in ipairs(spans.front) do T.truthy(s[2] <= -0.61 or s[1] >= 0.61, "the door is free") end
        T.wait(1)
    end
end)

T.test("odd sizes, a dark ceiling, windows beside the door: no fin at the corners, no slab over the door, always a roof", function()
    local Finish = require("vcl_finishes")
    local S = Finish.SLABS.travertine
    for _, c in ipairs({ { 6.5, 5, "b0.00g1n" }, { 9.5, 6, "b0.00g2n;f-2.70g1n" }, { 10, 7, "b0.00g3n;f2.70g1n" }, { 16, 14, "b0.00g4n" } }) do
        local list = Shell.plan({ x = 0, y = 0, z = 0, heading = 0 }, c[1], c[2], { outside = "travertine", entry = { model = "leaf", side = 1 },
            finish = { walls = "white", floor = "granite", ceiling = "dark", light = "evening", windows = c[3] } })
        local W, over = c[1] / 2 + Shell.THICK, 0
        for _, p in ipairs(list) do
            if p.kind == "facade" and p.model == S.model and math.abs(math.cos(p.heading)) < 0.01 then
                local bx = p.x - math.sin(p.heading) * 1.25
                local lo, hi = math.min(p.x, bx), math.max(p.x, bx)
                T.truthy(lo >= -W - 0.001 and hi <= W + 0.001, c[1] .. ": past the corner " .. lo .. " " .. hi)
                if p.y < 0 then T.truthy(hi <= -0.61 or lo >= 0.61, c[1] .. ": over the door " .. lo .. " " .. hi) end
            end
            if p.kind == "ceiling" and p.model == Shell.FLOOR.name and p.y - 2.5 < -0.3 and p.x - 2.5 < -c[1] / 2 - 0.3 then over = over + 1 end
        end
        T.truthy(over >= 1, c[1] .. ": the roof covers the walls")
        T.wait(1)
    end
end)

T.test("a home on open ground does not grow without the ground being looked at ; no window with a sill", function()
    local list = {}
    local h = Remote.create(list, { x = 0, y = 0, z = 1, heading = 0 }, { w = 8, d = 7, place = "site" })
    local ok, why = Remote.resize(list, h.n, 12, 8)
    T.truthy(ok == nil and why == "site" and h.w == 8, "refused")
    T.truthy(Remote.resize(list, h.n, 6, 5) and h.w == 6, "smaller is fine")
    for _, p in ipairs(require("vcl_windows").presets(12, 12, true)) do T.truthy(not string.find(p.windows, "w[ncvr]"), p.name) end
end)
