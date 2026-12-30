-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The pieces of an empty room, from a frame and two sizes: no building involved.
local T = require("vise_test")
local Shell = require("vcl_shell")

local function count(list, kind)
    local n = 0
    for _, p in ipairs(list) do if p.kind == kind then n = n + 1 end end
    return n
end
local function near(a, b, eps) return math.abs(a - b) <= (eps or 1e-6) end
local NORTH = { x = 100, y = 200, z = 30, heading = 0 }

T.test("the axes of a frame: made once, and again when the frame moved, never written over", function()
    local f = { x = 1, y = 2, z = 3, heading = 0.5 }
    local a = Shell.axes(f)
    T.truthy(Shell.axes(f) == a, "the same table while nothing moved")
    for _, k in ipairs({ "x", "y", "z", "heading" }) do
        local before = Shell.axes(f)
        f[k] = f[k] + 1
        local now = Shell.axes(f)
        T.truthy(now ~= before, k)
        T.near(now.ox, f.x, 1e-9) T.near(now.oy, f.y, 1e-9) T.near(now.oz, f.z, 1e-9)
        T.near(now.ux, -math.sin(f.heading), 1e-9) T.near(now.uy, math.cos(f.heading), 1e-9)
    end
    T.equal(a.ox, 1) T.equal(a.oz, 3)
    T.truthy(Shell.axes({ x = 1, y = 2, z = 3, heading = 0.5 }) ~= a, "another frame has its own")
end)

T.test("sizes are whole centimetres between the limits", function()
    local w, d = Shell.size(6.404, 4.8)
    T.truthy(near(w, 6.4) and near(d, 4.8), "rounded")
    local _, why = Shell.size(2.99, 5)
    T.truthy(why == "too_small", "too small")
    _, why = Shell.size(5, 25.01)
    T.truthy(why == "too_large", "too large")
    _, why = Shell.size("5", 5)
    T.truthy(why == "bad_size", "text is refused")
    _, why = Shell.size(0 / 0, 5)
    T.truthy(why == "bad_size", "nan is refused")
end)

T.test("heading 0 looks north: deep is +y, right is +x", function()
    local ax = Shell.axes(NORTH)
    local x, y, z = Shell.world(ax, 2, 3, 1)
    T.truthy(near(x, 102) and near(y, 203) and near(z, 31), "world point")
    local a, t, up = Shell.room(ax, x, y, z)
    T.truthy(near(a, 2) and near(t, 3) and near(up, 1), "and back")
    local east = Shell.axes({ x = 0, y = 0, z = 0, heading = -math.pi / 2 })
    x, y = Shell.world(east, 0, 4, 0)
    T.truthy(near(x, 4) and near(y, 0), "heading -90 degrees looks east")
end)

T.test("a small room: one slab, one ceiling, walls all round", function()
    local list, room = Shell.plan(NORTH, 4, 4)
    T.truthy(room.w == 4 and room.d == 4 and near(room.h, 3.15), "measures")
    T.truthy(count(list, "floor") == 1 and count(list, "ceiling") == 1, "one slab each")
    T.truthy(count(list, "wall") == 2 + 2 + 2 + 2, "two panels a side: " .. count(list, "wall"))
    for _, p in ipairs(list) do
        if p.kind == "floor" then
            T.truthy(near(p.x, 100) and near(p.y, 202), "the slab is centred on the room")
            T.truthy(p.z < 30 and p.z > 29.8, "just under the floor level")
        elseif p.kind == "ceiling" then
            T.truthy(p.z >= 33.15, "at the clear height")
        end
    end
end)

T.test("a large room is covered by slabs with no hole", function()
    local list, room = Shell.plan(NORTH, 12, 9)
    local ax = Shell.axes(NORTH)
    local slabs = {}
    for _, p in ipairs(list) do
        if p.kind == "floor" then
            local a, t = Shell.room(ax, p.x, p.y, p.z)
            slabs[#slabs + 1] = { a = a, t = t }
        end
    end
    T.truthy(#slabs == 3 * 2, "3 x 2 slabs: " .. #slabs)
    -- Every point of the floor, every half metre, lies on a slab.
    local a = room.lo
    while a <= room.hi do
        local t = 0
        while t <= room.d do
            local on = false
            for _, s in ipairs(slabs) do
                if math.abs(a - s.a) <= 2.5 + 1e-6 and math.abs(t - s.t) <= 2.5 + 1e-6 then on = true end
            end
            T.truthy(on, string.format("hole at %.1f, %.1f", a, t))
            t = t + 0.5
        end
        a = a + 0.5
    end
end)

T.test("walls stand on the four edges and leave no gap wider than a panel", function()
    local list, room = Shell.plan(NORTH, 8, 7.5)
    local ax = Shell.axes(NORTH)
    local edges = { front = {}, back = {}, left = {}, right = {} }
    for _, p in ipairs(list) do
        if p.kind == "wall" then
            local a, t = Shell.room(ax, p.x, p.y, p.z)
            if math.abs(t) < 0.06 then edges.front[#edges.front + 1] = a
            elseif math.abs(t - room.d) < 0.2 then edges.back[#edges.back + 1] = a
            elseif a < room.lo + 0.01 then edges.left[#edges.left + 1] = t
            elseif a > room.hi - 0.01 then edges.right[#edges.right + 1] = t
            else T.truthy(false, string.format("a panel inside the room at %.2f, %.2f", a, t)) end
        end
    end
    local function covered(list_, from, to, name)
        table.sort(list_)
        T.truthy(#list_ >= 1, name .. " has panels")
        T.truthy(list_[1] - 1.5 <= from + 1e-6, name .. " starts at its corner")
        T.truthy(list_[#list_] + 1.5 >= to - 1e-6, name .. " ends at its corner")
        for i = 2, #list_ do T.truthy(list_[i] - list_[i - 1] <= 3 + 1e-6, name .. " has no gap") end
    end
    covered(edges.front, room.lo, room.hi, "front")
    covered(edges.back, room.lo, room.hi, "back")
    covered(edges.left, 0, room.d, "left")
    covered(edges.right, 0, room.d, "right")
end)

T.test("a gap in the front wall leaves the door's place free", function()
    local list = Shell.plan(NORTH, 9, 5, { gap = { at = 0, width = 1.2 } })
    local ax = Shell.axes(NORTH)
    for _, p in ipairs(list) do
        if p.kind == "wall" then
            local a, t = Shell.room(ax, p.x, p.y, p.z)
            if math.abs(t) < 0.06 then T.truthy(math.abs(a) >= 0.6 + 1.5 - 1e-6, "a panel covers the door: " .. a) end
        end
    end
    local open = Shell.plan(NORTH, 9, 5, { ceiling = false })
    T.truthy(count(open, "ceiling") == 0, "no ceiling when asked")
end)

T.test("arrival, middle and inside agree with the frame, whatever the heading", function()
    local f = { x = -50, y = 10, z = 5, heading = 2.1 }
    local x, y, z, h = Shell.arrival(f)
    T.truthy(h == 2.1 and near(z, 6), "arrives standing, looking in")
    T.truthy(Shell.inside(f, 6, 5, x, y, z), "the arrival point is inside")
    local mx, my, mz = Shell.middle(f, 6, 5, 1)
    T.truthy(Shell.inside(f, 6, 5, mx, my, mz), "the middle is inside")
    local ax = Shell.axes(f)
    local ox, oy, oz = Shell.world(ax, 0, -2, 1)
    T.truthy(not Shell.inside(f, 6, 5, ox, oy, oz), "in front of the front wall is outside")
    T.truthy(not Shell.inside(f, 6, 5, mx, my, mz + 30), "far above is outside")
end)

T.test("a room being painted by hand is, piece for piece, the same room with two colours", function()
    local fin = { walls = "white", floor = "oak", ceiling = "white", light = "warm", windows = "b0.00wn;l4.00bn" }
    local opts = { finish = fin, entry = { model = "mint_door_26b_1m1_xx_b", side = 1 } }
    local list, room = Shell.plan(NORTH, 10, 8, opts)
    opts.paint = { to = "sage", done = "f10r1b010l00" }
    local two, painted = Shell.plan(NORTH, 10, 8, opts)
    T.equal(#two, #list)
    T.equal(#painted.stretches, #room.stretches)
    local changed = 0
    for i, p in ipairs(list) do
        local q = two[i]
        T.truthy(near(p.x, q.x) and near(p.y, q.y) and near(p.z, q.z) and p.heading == q.heading and p.stretch == q.stretch, "piece " .. i)
        local done = p.stretch and painted.stretches[p.stretch].done or false
        T.equal(p.model ~= q.model, done, "piece " .. i .. ", " .. p.kind)
        if done then
            changed = changed + 1
            T.equal(q.model, Shell.skin("sage"))
        end
    end
    T.truthy(changed > 0)
    -- By its place on the wall, whatever the order of the walk: the first stretch of the front is left of the door.
    local by = {}
    for _, s in ipairs(painted.stretches) do by[s.wall .. s.run] = s.done end
    T.truthy(by.front1 and not by.front2 and by.right1 and by.back2 and not by.back1 and not by.left1)
    -- A text that does not fit the wall paints nothing by halves; a colour that is not a plain paint paints nothing.
    opts.paint = { to = "sage", done = "f1r0b01l11111" }
    local _, odd = Shell.plan(NORTH, 10, 8, opts)
    for _, s in ipairs(odd.stretches) do T.equal(s.done, s.wall == "front" or s.wall == "left", s.wall) end
    opts.paint = { to = "white_stone", done = "f11r1b111l11" }
    for i, p in ipairs((Shell.plan(NORTH, 10, 8, opts))) do T.equal(p.model, list[i].model) end
end)

T.test("a piece that is not of a painted wall belongs to no stretch: the ceiling, the hall, the stone, the panels", function()
    local list = Shell.plan(NORTH, 8, 7, { finish = { walls = "white_stone", floor = "oak", ceiling = "sage", light = "warm" }, entry = { model = "mint_door_26b_1m1_xx_b", side = 1 } })
    local n = 0
    for _, p in ipairs(list) do
        if p.stretch then
            n = n + 1
            T.truthy(p.kind == "wall" and p.model == Shell.skin("white"), p.kind .. " " .. p.model)
        end
    end
    T.truthy(n > 0)
end)
