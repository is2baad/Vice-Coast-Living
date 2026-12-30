-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL parking plan: a parking level from a small table (places, walls, pillars, gate, lift): the pieces it is made of, where
-- its cars stand, what is wrong with it, and its text form. VCL Studio works with the same tables (studio/js/garage*.js).
--
-- Frame: { x, y, z, heading } = the middle of the front wall on the floor, looking into the room, as in vcl_shell. x across
-- (right positive, 0 in the middle), y deep (0 .. d), metres. The angles of a plan are DEGREES, 0 = towards +y, turning left.
-- Pure computation, no game call. Common subset of Luau and Lua 5.1.

local Data = require("vcl_memory").part("vcl_parking_plan_data")      -- (goes with this module)
local Windows = require("vcl_windows")
local Corner = require("vcl_workshop_corner")

local Plan = {}
Plan.V = 1
Plan.HEIGHT = 3.15      -- under the ceiling
Plan.CLEAR = 3.0        -- the least height a plan may have
Plan.CABIN = { w = 2.2, d = 2.2, h = 2.42 }     -- the lift, behind its doorway
Plan.LOBBY = 4.0        -- metres of ramp seen behind an open gate
Plan.DOORWAY = { w = 1.72, head = 2.23 }        -- the hole of the lift in its wall
Plan.DOOR = { w = 1.1, hole = 1.24 }            -- that of a private garage: its leaf, and what the wall skins leave for its frame
Plan.SIZES = { compact = { 2.40, 4.80 }, standard = { 2.60, 5.20 }, suv = { 3.00, 6.00 }, custom = { 2.60, 5.20 }, workshop = { 3.60, 6.00 } }

local M = Data.MODELS
local rad, sin, cos, floor, ceil, abs, min, max = math.rad, math.sin, math.cos, math.floor, math.ceil, math.abs, math.min, math.max

-- Frames ------------------------------------------------------------------------------------------------------------
-- The same axes as Shell.axes (a test compares them): kept apart, so that a plan costs no more memory than itself.
local function axes(f)
    return { ox = f.x, oy = f.y, oz = f.z, ux = -sin(f.heading), uy = cos(f.heading), angle = f.heading }
end
local function world(ax, a, t, up)
    return ax.ox + a * ax.uy + t * ax.ux, ax.oy - a * ax.ux + t * ax.uy, ax.oz + (up or 0)
end
Plan.axes, Plan.world = axes, world
-- Where a yaw of the plan looks, and what is on its right.
local function fwd(yaw) local r = rad(yaw) return -sin(r), cos(r) end
local function right(yaw) local r = rad(yaw) return cos(r), sin(r) end

-- A point { x, y, yaw } of the plan in the world: x, y, z on the floor, heading in radians.
function Plan.at(plan, frame, p)
    local ax = axes(frame)
    local x, y, z = world(ax, p.x, p.y, 0)
    return x, y, z, ax.angle + rad(p.yaw or 0)
end

function Plan.spots(plan, frame)
    local out, ax = {}, axes(frame)
    for i, b in ipairs(plan.bays or {}) do
        local x, y, z = world(ax, b.x, b.y, 0)
        out[i] = { n = b.n, x = x, y = y, z = z, h = ax.angle + rad(b.yaw or 0), w = b.w, l = b.l, t = b.t }
    end
    return out
end

-- Pieces ------------------------------------------------------------------------------------------------------------
-- m: a row of Data.MODELS. a, t, up: where the model's origin goes. yaw: where its +y looks. flat: the panel is laid down on
-- its -x side: its height then goes to the left of that yaw, its +x face is on top.
local function put(o, m, a, t, up, yaw, kind, flat)
    local x, y, z = world(o.ax, a, t, up)
    local it = { model = m.model, x = x, y = y, z = z, heading = o.ax.angle + rad(yaw), kind = kind, lift = -m.lo[3] }
    if flat then it.roll = -math.pi / 2 end
    if kind == "floor" or kind == "ceiling" or kind == "wall" or kind == "pillar" or kind == "gate" then it.must = true end
    o.list[#o.list + 1] = it
    return it
end
-- The same with the model's foot `up` metres above the floor.
local function stand(o, m, a, t, up, yaw, kind) return put(o, m, a, t, (up or 0) - m.lo[3], yaw, kind) end

-- Panels of concrete laid flat over [a0, a1] x [t0, t1], in the way that takes the fewest. top: height of their upper face, or
-- bottom: of their lower one. Panels that overlap are 1.5 mm apart: nothing flickers, no wheel feels it.
local function laid(o, m, a0, a1, t0, t1, top, bottom, kind)
    local s = m.seen                                    -- the clean part of the face: { y0, y1, z0, z1 }, proud
    local long, wide = s[2] - s[1], s[4] - s[3]
    local w, d = a1 - a0, t1 - t0
    local function n(len, size) return max(1, ceil(len / size - 1e-3)) end
    local deep = n(w, wide) * n(d, long) <= n(w, long) * n(d, wide)
    local pa, pt = deep and wide or long, deep and long or wide
    local na, nt = n(w, pa), n(d, pt)
    for i = 0, na - 1 do
        for j = 0, nt - 1 do
            local a = na > 1 and a0 + i * (w - pa) / (na - 1) or (a0 + a1 - pa) / 2
            local t = nt > 1 and t0 + j * (d - pt) / (nt - 1) or (t0 + t1 - pt) / 2
            local step = (i % 2 * 2 + j % 2) * 0.0015
            local up = top and top - m.proud - step or bottom + m.proud + step
            if deep then put(o, m, a + s[4], t - s[1], up, 0, kind, true)
            else put(o, m, a + s[2], t + s[4], up, 90, kind, true) end
        end
    end
end

-- The four walls, walked with the room on the left: a piece at yaw e.yaw has its +x along the wall and its +y into the room.
local function edges(w, d)
    return {
        front = { x = -w / 2, y = 0, yaw = 0, len = w }, right = { x = w / 2, y = 0, yaw = 90, len = d },
        back = { x = w / 2, y = d, yaw = 180, len = w }, left = { x = -w / 2, y = d, yaw = 270, len = d },
    }
end
local ORDER = { "front", "right", "back", "left" }
local function on(e, s, n)
    local rx, ry = right(e.yaw)
    local fx, fy = fwd(e.yaw)
    return e.x + rx * s + fx * n, e.y + ry * s + fy * n
end
local function turn(a) return a - 360 * floor((a + 180) / 360) end
-- The wall a doorway { x, y, yaw } stands in, and where along it; nil when it is not in a wall.
local function edge_of(plan, p)
    if not p then return nil end
    local E = edges(plan.w, plan.d)
    for _, name in ipairs(ORDER) do
        local e = E[name]
        local rx, ry = right(e.yaw)
        local fx, fy = fwd(e.yaw)
        local dx, dy = p.x - e.x, p.y - e.y
        if abs(dx * fx + dy * fy) <= 0.3 and abs(turn((p.yaw or 0) - e.yaw)) < 1 then return name, dx * rx + dy * ry, e end
    end
    return nil
end
Plan.edge = edge_of

-- Standing concrete along an edge from a to b, its face `n` metres into the room. hard0, hard1: nothing may go past that end (a
-- doorway); at a corner what is too long goes on behind the next wall.
local function run(o, e, a, b, hard0, hard1, n, kind)
    local L = b - a
    if L < 0.02 then return end
    local pick
    for _, m in ipairs({ M.square, M.panel }) do
        local size = m.seen[2] - m.seen[1]
        if L <= size + 1e-3 then
            if not (hard0 and hard1) or L > m.hi[2] - m.lo[2] - 0.02 then pick = m break end
        elseif not pick or ceil(L / size - 1e-3) < ceil(L / (pick.seen[2] - pick.seen[1]) - 1e-3) then pick = m end
    end
    if pick then
        local s = pick.seen
        local size = s[2] - s[1]
        -- Beside a doorway its joint counts too: it would stand in the way.
        if hard0 then a = a + s[1] - pick.lo[2] end
        if hard1 then b = b - pick.hi[2] + s[2] end
        L = b - a
        local k = max(1, ceil(L / size - 1e-3))
        for i = 0, k - 1 do
            local from = k > 1 and a + i * (L - size) / (k - 1) or (hard0 and a or hard1 and b - size or (a + b - size) / 2)
            local x, y = on(e, from - s[1], n - pick.proud - i % 2 * 0.012)
            put(o, pick, x, y, -0.03, e.yaw - 90, kind)
        end
        return
    end
    -- A short stretch between two doorways: half panels on end, then posts.
    local m = M.half
    local size = m.seen[4] - m.seen[3]
    if L >= size then
        local k = ceil(L / size - 1e-3)
        for i = 0, k - 1 do
            local from = a + (k > 1 and i * (L - size) / (k - 1) or 0)
            -- On end: turned about the axis that looks into the room.
            local x, y = on(e, from - m.seen[3], n - m.proud - i % 2 * 0.012)
            local it = put(o, m, x, y, -0.03 - m.lo[2], e.yaw + 90, kind)
            it.pitch = math.pi / 2
        end
        return
    end
    local p = M.post
    local wide = p.hi[1] - p.lo[1]
    local k = max(1, ceil(L / wide - 1e-3))
    for i = 0, k - 1 do
        local x, y = on(e, a + wide / 2 + (k > 1 and i * (L - wide) / (k - 1) or (L - wide) / 2), n - p.hi[2] - i % 2 * 0.008)
        put(o, p, x, y, 0, e.yaw, kind)
    end
end

-- The holes of each wall: { [name] = { { a, b, what }, ... } } in order.
-- A private garage has an ordinary door where the others have a lift. opts.door: true or false, whatever the plan is told to be.
local function by_door(plan, opts)
    if opts and opts.door ~= nil then return opts.door end
    return plan.kind == "private"
end
Plan.by_door = by_door
local function openings(plan, door)
    local out = { front = {}, right = {}, back = {}, left = {} }
    local function hole(p, wide, what)
        local name, s = edge_of(plan, p)
        if name then
            local L = out[name]
            L[#L + 1] = { a = s - wide / 2, b = s + wide / 2, what = what }
        end
    end
    if plan.gate then hole(plan.gate, plan.gate.w or 5, "gate") end
    if plan.lift then hole(plan.lift, door and Plan.DOOR.hole or Plan.DOORWAY.w, door and "door" or "lift") end
    for _, name in ipairs(ORDER) do table.sort(out[name], function(p, q) return p.a < q.a end) end
    return out
end

-- Places standing side by side against each other, as rows: { list of places in order, yaw, a (centre of the row), wide }.
local function rows(plan)
    local out, used = {}, {}
    local bays = plan.bays or {}
    local function beside(p, q)
        if abs(turn(p.yaw - q.yaw)) > 1 then return false end
        local rx, ry = right(p.yaw)
        local fx, fy = fwd(p.yaw)
        local dx, dy = q.x - p.x, q.y - p.y
        return abs(dx * fx + dy * fy + (q.l - p.l) / 2) < 0.1 and abs(abs(dx * rx + dy * ry) - (p.w + q.w) / 2) < 0.12
    end
    for i, b in ipairs(bays) do
        if not used[i] then
            local row, more = { b }, true
            used[i] = true
            while more do
                more = false
                for j, q in ipairs(bays) do
                    if not used[j] then
                        for _, p in ipairs(row) do
                            if beside(p, q) then
                                row[#row + 1], used[j], more = q, true, true
                                break
                            end
                        end
                    end
                end
            end
            local rx, ry = right(b.yaw)
            table.sort(row, function(p, q) return p.x * rx + p.y * ry < q.x * rx + q.y * ry end)
            out[#out + 1] = row
        end
    end
    return out
end
Plan.rows = rows

-- Is the end of a place (where its nose is) at a wall?
local function nose_wall(plan, b)
    local fx, fy = fwd(b.yaw)
    local x, y = b.x + fx * (b.l / 2 + 0.15), b.y + fy * (b.l / 2 + 0.15)
    return x < -plan.w / 2 or x > plan.w / 2 or y < 0 or y > plan.d
end

local function floor_and_ceiling(o, plan)
    local hw, over = plan.w / 2, 0.25
    laid(o, M.panel, -hw - over, hw + over, -over, plan.d + over, 0, nil, "floor")
    laid(o, M.panel, -hw - over, hw + over, -over, plan.d + over, nil, plan.h or Plan.HEIGHT, "ceiling")
end

local function walls(o, plan, holes)
    local E = edges(plan.w, plan.d)
    for _, name in ipairs(ORDER) do
        local e, from, hard = E[name], 0, false
        for _, h in ipairs(holes[name]) do
            if h.what ~= "door" then                        -- (a door is hung on the wall, which goes on behind it)
                run(o, e, from, h.a, hard, true, 0, "wall")
                from, hard = h.b, true
            end
        end
        run(o, e, from, e.len, hard, false, 0, "wall")
    end
    for _, w in ipairs(plan.walls or {}) do
        local x1, y1, x2, y2 = w[1], w[2], w[3], w[4]
        local len = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
        if len > 0.05 then
            -- An edge whose +x goes from the first point to the second; the panel stands across the line.
            local e = { x = x1, y = y1, yaw = math.deg(math.atan2(y2 - y1, x2 - x1)), len = len }
            run(o, e, 0, len, true, true, M.panel.proud, "wall")
        end
    end
end

-- The gate: the door in the thickness of the wall (or the barrier in front of it), and what is seen behind it.
local function gate(o, plan, look)
    local g = plan.gate
    if not g then return end
    local name, s, e = edge_of(plan, g)
    if not name then return end
    if g.kind == "barrier" then
        local m = M.barrier
        local x, y = on(e, s - (g.w or 5) / 2 - 0.02, 0.45)
        stand(o, m, x, y, 0, e.yaw, "gate")
        x, y = on(e, s + (g.w or 5) / 2 + 0.35, 0.35)
        stand(o, M.ticket, x, y, 0, e.yaw + 180, "decor")
    else
        local m = M[look.door]
        local x, y = on(e, s, -0.16)
        put(o, m, x, y, 0, e.yaw, "gate")
    end
    -- The foot of the ramp: a floor, two sides, a ceiling and a dark end.
    if o.opts.lobby == false then return end
    local half, deep = (g.w or 5) / 2, Plan.LOBBY
    local function box(a0, a1, n0, n1, top, bottom, kind)
        -- laid() works across and deep: the lobby in the frame of its wall.
        local sub = { ax = nil, list = o.list, opts = o.opts }
        local ox, oy = on(e, s, 0)
        local wx, wy, wz = world(o.ax, ox, oy, 0)
        sub.ax = axes({ x = wx, y = wy, z = wz, heading = o.ax.angle + rad(e.yaw) })
        laid(sub, M.panel, a0, a1, n0, n1, top, bottom, kind)
    end
    box(-half - 0.3, half + 0.3, -deep, -0.2, -0.006, nil, "lobby")
    box(-half - 0.3, half + 0.3, -deep, -0.2, nil, (plan.h or Plan.HEIGHT) - 0.02, "lobby")
    for side = -1, 1, 2 do
        local m = M.square
        local x, y = on(e, s + side * (half + 0.02 + m.proud), -0.31 - m.seen[2])
        put(o, m, x, y, -0.03, e.yaw, "lobby")
    end
    local m = M.panel
    local x, y = on(e, s - (m.seen[1] + m.seen[2]) / 2, -deep)
    put(o, m, x, y, -0.03, e.yaw - 90, "lobby")
end

-- The lift: its doorway, and the cabin behind it.
local function lift(o, plan, look)
    local p = plan.lift
    if not p then return end
    local m = M[look.lift]
    -- In the frame of the doorway: s along (its right as one comes out), n out into the parking.
    local e = { x = p.x, y = p.y, yaw = p.yaw or 0 }
    if by_door(plan, o.opts) then
        local x, y = on(e, Plan.DOOR.w / 2, 0.03)
        put(o, M.house_door, x, y, 0.012, e.yaw + 180, "door").must = true
        x, y = on(e, 0, 0.035)
        put(o, M.house_frame, x, y, 0.012, e.yaw, "door").must = true
        return
    end
    local x, y = on(e, 0, -0.05)
    if o.opts.cabin == false then
        -- Somebody else's cabin and doors: a plain frame round the open doorway.
        x, y = on(e, 0, -0.01)
        put(o, M.frame, x, y, 0, e.yaw + 180, "frame")
    else put(o, m, x, y, 0, e.yaw + 180, "lift_door") end
    local head = M.half
    x, y = on(e, -(head.seen[1] + head.seen[2]) / 2, -head.proud - 0.02)
    put(o, head, x, y, Plan.DOORWAY.head, e.yaw - 90, "wall")
    if o.opts.cabin == false then return end
    for _, it in ipairs(Plan.cabin(plan, o.frame, o.opts)) do o.list[#o.list + 1] = it end
end

-- The cabin alone: floor, three sides, ceiling, lamp. Its own list, for who moves or keeps it.
function Plan.cabin(plan, frame, opts)
    local o = { ax = axes(frame), frame = frame, list = {}, opts = opts or {} }
    local p, look, C = plan.lift, Data.LOOKS[plan.look] or Data.LOOKS.compact, Plan.CABIN
    if not p then return o.list end
    local e = { x = p.x, y = p.y, yaw = p.yaw or 0 }
    local back, B = -0.32, M.block
    local x, y = on(e, 0, back - B.hi[2] + 0.16)
    put(o, B, x, y, -B.hi[3] - 0.004, e.yaw, "floor")
    put(o, B, x, y, C.h, e.yaw, "ceiling")
    -- Three sides of concrete: a panel on its foot, its face `out` metres from the middle of the cabin.
    local W = M.square
    -- The last number: where the panel starts along itself ; the two sides end at the wall of the parking.
    for _, side in ipairs({ { 0, C.d / 2, 180, -(W.seen[1] + W.seen[2]) / 2 }, { C.w / 2, 0, 90, C.d / 2 - W.seen[2] }, { -C.w / 2, 0, 270, -C.d / 2 - W.seen[1] } }) do
        local cx, cy = on(e, side[1], back - C.d / 2 - side[2])
        local f = { x = cx, y = cy, yaw = e.yaw + side[3] }
        x, y = on(f, side[4], -W.proud)
        put(o, W, x, y, -0.03, f.yaw - 90, "cabin")
    end
    local L = M.panel_light
    x, y = on(e, 0, back - C.d / 2)
    local it = put(o, L, x, y, C.h - L.drop, e.yaw, "lamp")
    it.glow = { look.glow[1] / 2, look.glow[2], look.glow[3], look.glow[4] }
    for _, q in ipairs(o.list) do q.lift_part = true end
    return o.list
end

local function pillars(o, plan, look)
    local m = M[look.pillar]
    for _, p in ipairs(plan.pillars or {}) do put(o, m, p.x or p[1], p.y or p[2], -m.lo[3] - (m.sunk or 0), 0, "pillar") end
end

local LINES = {
    -- From the lane: what is longer than the place goes under the wall. Where no wall is, it is centred.
    tape = function(o, m, b, x, y, fx, fy, wall)
        local t = wall and -b.l / 2 + m.hi[2] or 0
        put(o, m, x + fx * t, y + fy * t, 0.004, b.yaw, "line")
    end,
    -- A strip light sunk in the floor, turned up: 4 mm of it stand out.
    strip = function(o, m, b, x, y, fx, fy)
        local it = put(o, m, x, y, 0.004 + m.lo[3], b.yaw + 90, "line")
        it.roll, it.glow = math.pi, m.floor_glow
    end,
}
-- The sides of the places, and the concrete kerb the front wheels stop on.
local function marks(o, plan, look)
    local K, draw = M.half, LINES[look.line]
    for _, row in ipairs(rows(plan)) do
        local first, last = row[1], row[#row]
        local rx, ry = right(first.yaw)
        local fx, fy = fwd(first.yaw)
        for i = 0, draw and #row or -1 do
            local b = row[max(i, 1)]
            local side = i == 0 and -b.w / 2 or b.w / 2
            draw(o, M[look.line], b, b.x + rx * side, b.y + ry * side, fx, fy, nose_wall(plan, first))
        end
        if look.kerb ~= false and nose_wall(plan, first) and abs(turn(first.yaw) % 90) < 1 then
            local x0 = (first.x - rx * first.w / 2)
            local y0 = (first.y - ry * first.w / 2)
            local wide = (last.x + rx * last.w / 2 - x0) * rx + (last.y + ry * last.w / 2 - y0) * ry
            local s = K.seen
            local size = s[2] - s[1]
            local n = max(1, ceil(wide / size - 1e-3))
            for k = 0, n - 1 do
                local c = n > 1 and size / 2 + k * (wide - size) / (n - 1) or wide / 2
                -- Laid flat, its foot towards the car, the rest under the wall.
                local a, t = c - (s[1] + s[2]) / 2, first.l / 2 - Plan.KERB.out - s[3]
                put(o, K, x0 + rx * a + fx * t, y0 + ry * a + fy * t, Plan.KERB.up - K.proud - k % 2 * 0.0015, first.yaw - 90, "kerb", true)
            end
        end
    end
end
Plan.KERB = { out = 0.4, up = 0.1 }

-- Lamps: those of the plan, or an even grid, as close as the look wants them (grid: across, deep, at most).
function Plan.lamps(plan)
    if plan.lamps then
        local out = {}
        for i, p in ipairs(plan.lamps) do out[i] = { p.x or p[1], p.y or p[2] } end
        return out
    end
    local g = (Data.LOOKS[plan.look] or Data.LOOKS.compact).grid
    local nx, ny = max(1, floor(plan.w / g[1] + 0.5)), max(1, floor(plan.d / g[2] + 0.5))
    while nx * ny > g[3] do if plan.w / nx <= plan.d / ny then nx = nx - 1 else ny = ny - 1 end end
    local out = {}
    for j = 1, ny do for i = 1, nx do out[#out + 1] = { -plan.w / 2 + (i - 0.5) * plan.w / nx, (j - 0.5) * plan.d / ny } end end
    return out
end

-- The same in the world: { x, y, z, glow = { intensity, r, g, b } }.
function Plan.lights(plan, frame)
    local out, ax, look = {}, axes(frame), Data.LOOKS[plan.look] or Data.LOOKS.compact
    local m = M[look.lamp]
    for i, p in ipairs(Plan.lamps(plan)) do
        local x, y, z = world(ax, p[1], p[2], (plan.h or Plan.HEIGHT) - m.drop)
        out[i] = { x = x, y = y, z = z, glow = look.glow }
    end
    return out
end

-- What is written on the floor, for who draws text in the world: { text, x, y, z, h, size }: the number of each place, read by
-- somebody who drives in.
function Plan.labels(plan, frame)
    local out, ax = {}, axes(frame)
    for i, b in ipairs(plan.bays or {}) do
        local fx, fy = fwd(b.yaw)
        local x, y, z = world(ax, b.x - fx * (b.l / 2 - 0.7), b.y - fy * (b.l / 2 - 0.7), 0.012)
        out[i] = { text = string.format("%02d", b.n), n = b.n, x = x, y = y, z = z, h = ax.angle + rad(b.yaw), size = 0.6 }
    end
    return out
end

-- Walls: paint and stone --------------------------------------------------------------------------------------------
-- The walls that places stand against, by name.
local function bay_walls(plan)
    local out = {}
    for _, b in ipairs(plan.bays or {}) do
        local fx, fy = fwd(b.yaw)
        for side = -1, 1, 2 do
            local x, y = b.x + fx * (b.l / 2 + 0.5) * side, b.y + fy * (b.l / 2 + 0.5) * side
            if y > plan.d then out.back = true elseif y < 0 then out.front = true end
            if x > plan.w / 2 then out.right = true elseif x < -plan.w / 2 then out.left = true end
        end
    end
    return out
end
local PROUD = 0.012     -- the painted skin, before the concrete
local function painted(o, e, a, b, hard0, hard1, colour)
    local skins = {}
    if not Windows.cover(skins, Windows.SKIN.models[colour], a, b, hard0 and a or -math.huge, hard1 and b or math.huge, 0) then return end
    for _, p in ipairs(skins) do
        local x, y = on(e, p.s, PROUD + p.n)
        local ox, oy, oz = world(o.ax, x, y, p.u + Data.PAINT_UP[p.turn])
        o.list[#o.list + 1] = { model = p.m, x = ox, y = oy, z = oz, heading = o.ax.angle + rad(e.yaw + p.yaw), pitch = p.pitch and rad(p.pitch) or nil,
            kind = "cladding", lift = p.lift, tint = Windows.SKIN.tints[colour] }
    end
end
local function stone(o, e, a, b, m)
    local y = m.along == "y"
    local a0, a1 = m.lo[y and 2 or 1], m.hi[y and 2 or 1]
    local w = a1 - a0
    local n = max(1, ceil((b - a) / w - 1e-3))
    if b - a < w then return end
    for k = 0, n - 1 do
        local s = a + (n > 1 and k * (b - a - w) / (n - 1) or 0)
        local proud = 0.03 - k % 2 * 0.002
        if y then
            local px, py = on(e, s + w + a0, proud - m.hi[1])
            put(o, m, px, py, -m.lo[3], e.yaw + 90, "cladding")
        else
            local px, py = on(e, s - a0, proud - m.hi[2])
            put(o, m, px, py, -m.lo[3], e.yaw, "cladding")
        end
    end
end
local function clad(o, plan, look, holes)
    local E, busy = edges(plan.w, plan.d), bay_walls(plan)
    for _, name in ipairs(ORDER) do
        local what = busy[name] and look.bays or not busy[name] and look.rest or nil
        if what then
            local e, from, hard = E[name], 0, false
            local function stretch(a, b, h0, h1)
                if b - a < 0.6 then return end
                if M[what] then stone(o, e, a, b, M[what]) else painted(o, e, a, b, h0, h1, what) end
            end
            for _, h in ipairs(holes[name]) do
                stretch(from, h.a, hard, true)
                from, hard = h.b, true
            end
            stretch(from, e.len, hard, false)
        end
    end
end

-- Dressing ----------------------------------------------------------------------------------------------------------
-- A thing whose back is flat, hung or stood against a wall: its -y side looks into the room.
local function hang(o, e, m, s, up, kind, out)
    local x, y = on(e, s, (out or 0.034) + m.hi[2])
    put(o, m, x, y, up, e.yaw + 180, kind or "decor")
end
local function dress(o, plan, look, holes)
    local E = edges(plan.w, plan.d)
    local H = plan.h or Plan.HEIGHT
    -- Is [a, b] of a wall free of doorways and of the corners of the workshop?
    local function clear(name, a, b)
        if a < 0.1 or b > E[name].len - 0.1 then return false end
        for _, h in ipairs(holes[name]) do if b > h.a - 0.35 and a < h.b + 0.35 then return false end end
        for _, k in ipairs({ "repair", "paint", "custom" }) do
            local w, s = edge_of(plan, plan.kit and plan.kit[k])
            if w == name and b > s - 1.25 and a < s + 1.25 then return false end
        end
        return true
    end
    local wall, at = edge_of(plan, plan.lift)
    if wall then
        if not by_door(plan, o.opts) then hang(o, E[wall], M.exit, at, 2.76) end
        for _, side in ipairs({ 1, -1 }) do
            local s = at + side * 1.65
            if clear(wall, s - 0.25, s + 0.25) then hang(o, E[wall], M.extinguisher, s, 0.1) break end
        end
        local bench = look.bench                    -- (none where there is a workshop bay: its tools need that wall)
        for _, b in ipairs(plan.bays or {}) do bench = bench and b.t ~= "workshop" end
        if bench then
            for _, side in ipairs({ 1, -1 }) do
                local s = at + side * 3.1
                if clear(wall, s - 1, s + 1) then
                    local x, y = on(E[wall], s, 0.36)
                    local free = true
                    local bench = Plan.box(x, y, E[wall].yaw, 2, 0.7)
                    for _, b in ipairs(plan.bays) do if Plan.meet(bench, Plan.box(b.x, b.y, b.yaw, b.w, b.l)) then free = false end end
                    for _, it in ipairs(plan.items or {}) do           -- (what he placed there himself comes first)
                        local m = M[it[1]] or M[Data.KEY[it[1]] or ""]
                        if m and not m.hung then
                            local fx, fy = -sin(math.rad(it[5] or 0)), cos(math.rad(it[5] or 0))
                            local mx, my = (m.lo[1] + m.hi[1]) / 2, (m.lo[2] + m.hi[2]) / 2
                            if Plan.meet(bench, Plan.box(it[2] + mx * fy + my * fx, it[3] - mx * fx + my * fy, it[5] or 0, m.hi[1] - m.lo[1], m.hi[2] - m.lo[2])) then free = false end
                        end
                    end
                    if free then put(o, M.bench, x, y, 0, E[wall].yaw + 180, "decor") break end
                end
            end
        end
    end
    -- What sees round the corner, and who watches: on the wall that faces the gate.
    local gate_wall = edge_of(plan, plan.gate)
    local facing = ({ front = "back", back = "front", left = "right", right = "left" })[gate_wall or ""]
    if facing then
        local e = E[facing]
        if clear(facing, 0.4, 1.4) then hang(o, e, M.mirror, 0.9, 2.45) end
        if clear(facing, e.len - 1, e.len - 0.4) then hang(o, e, M.camera, e.len - 0.7, H - 0.35) end
    end
    if look.beams then
        -- Under the ceiling, across the room, from wall to wall.
        local m = M.beam
        local long = m.hi[2] - m.lo[2]
        local lines, n = max(1, floor(plan.d / 4.6)), max(1, ceil(plan.w / long - 1e-3))
        for j = 1, lines do for i = 0, n - 1 do
            local a = n > 1 and -plan.w / 2 + long / 2 + i * (plan.w - long) / (n - 1) or 0
            put(o, m, a, j * plan.d / (lines + 1), H - m.hi[3] + 0.01 - i % 2 * 0.003, 90, "decor")
        end end
    end
    if look.duct then
        local m, e = M.duct, E.back
        local n = floor(e.len / 4.0)
        for i = 0, n - 1 do
            -- Its length goes to -y: along the wall.
            local x, y = on(e, (e.len - n * 4.0) / 2 + i * 4.0, 0.62)
            put(o, m, x, y, H - 0.04, e.yaw + 90, "decor")
        end
    end
    if look.accent then
        for _, b in ipairs(plan.bays or {}) do put(o, M[look.accent], b.x, b.y, H - M[look.accent].drop, b.yaw + 90, "lamp") end
    end
end

-- The equipment that was bought, inside its corner (2.4 m along the wall, 1 m deep). Rows of Data.KIT: { model, along (its middle, to the
-- right for who looks from the wall), up, turn (degrees) }. Its back is 4 cm from the wall.
local function station(o, z, rows, name, bay, does)
    local e = { x = z.x, y = z.y, yaw = z.yaw or 0 }
    for _, r in ipairs(rows) do
        local m, quarter = M[r[1]], (r[4] or 0) / 90 % 4
        -- Turned round (its -y side to the room), then by quarters: what its box is, seen along the wall and out of it.
        local lx, hx, ly, hy = -m.hi[1], -m.lo[1], -m.hi[2], -m.lo[2]
        for _ = 1, quarter do lx, hx, ly, hy = -hy, -ly, lx, hx end
        local x, y = on(e, r[2] - (lx + hx) / 2, 0.04 - ly)
        local it = put(o, m, x, y, r[3] - (m.hung and 0 or m.lo[3]), e.yaw + 180 + (r[4] or 0), "kit")
        it.station, it.bay, it.does = name, bay, does
    end
end
local function kit(o, plan)
    for _, name in ipairs({ "repair", "paint", "custom" }) do
        local z = plan.kit and plan.kit[name]
        if z and o.opts.kit and o.opts.kit[name] then station(o, z, Data.KIT[name], name) end
    end
end
-- The dressing of a workshop bay that was bought (vcl_workshop_corner). plan.bare, from the check: "floor", a car or a man would not pass any more,
-- so only what lies or hangs ; "all", too many objects for this level.
local function corner(o, plan)
    if not (o.opts.kit and o.opts.kit.workshop) or plan.bare == "all" then return end
    local K, look, all = Data.CORNER, Data.LOOKS[plan.look] or Data.LOOKS.compact, Plan.corners(plan)
    local one = all[1]
    for _, c in ipairs(all) do if c.n == o.opts.bay then one = c end end
    if not one then return end
    if plan.bare == nil then
        for _, u in ipairs(one.units) do for _, k in ipairs(K.kinds) do if k.key == u.key then station(o, u, k.rows, "workshop", one.n, k.does) end end end
    end
    local m, g = M[K.lamp], look.glow
    for _, p in ipairs(one.lamps) do
        local it = put(o, m, p.x, p.y, (plan.h or Plan.HEIGHT) - m.drop, p.yaw + 90, "lamp")
        it.glow, it.station, it.bay = { K.glow, g[2], g[3], g[4] }, "workshop", one.n
    end
    local it = put(o, M[K.mat], one.bay.x, one.bay.y, 0, one.bay.yaw + 90, "kit")
    it.station, it.bay, it.flat = "workshop", one.n, true
end

-- The whole level. opts: kit = { repair = true, ..., workshop = true } the equipment that was bought ; bay = the number of his workshop bay (the first one); cabin == false, lobby == false: without
-- them; door = true or false: an ordinary door or a lift (by_door). Items as those of vcl_shell: model, x, y, z, heading, pitch, roll, lift, kind; must = true: before anybody comes in.
function Plan.pieces(plan, frame, opts)
    opts = opts or {}
    local look = Data.LOOKS[plan.look] or Data.LOOKS.compact
    local o = { ax = axes(frame), frame = frame, list = {}, opts = opts }
    local holes = openings(plan, by_door(plan, opts))
    floor_and_ceiling(o, plan)
    walls(o, plan, holes)
    pillars(o, plan, look)
    gate(o, plan, look)
    lift(o, plan, look)
    local lamp = M[look.lamp]
    for _, p in ipairs(Plan.lamps(plan)) do
        put(o, lamp, p[1], p[2], (plan.h or Plan.HEIGHT) - lamp.drop, look.across and 90 or 0, "lamp").glow = look.glow
    end
    marks(o, plan, look)
    clad(o, plan, look, holes)
    kit(o, plan)
    corner(o, plan)
    if opts.dress ~= false then dress(o, plan, look, holes) end
    for _, it in ipairs(plan.items or {}) do
        local k = M[it[1]] and it[1] or Data.KEY[it[1]]
        local m, paid = M[k or ""], Data.GEAR[k or ""] ~= nil
        if m and not (paid and opts.gear and not opts.gear[k]) then
            local q = put(o, m, it[2], it[3], (it[4] or 0) - (m.hung and 0 or m.lo[3]), it[5] or 0, "decor")
            if paid then q.station, q.bay = "gear", k end
        end
    end
    return o.list
end
-- What of Data.GEAR a plan has: { [key] = true }, or nil for nothing.
function Plan.gear(plan)
    local out = nil
    for _, it in ipairs(plan.items or {}) do
        local k = M[it[1]] and it[1] or Data.KEY[it[1]]
        if k and Data.GEAR[k] then out = out or {} out[k] = true end
    end
    return out
end
-- Where the items of a plan answer him (Data.ANSWERS), in the world: { { what, x, y, z }, ... }.
function Plan.answers(plan, frame)
    local out = {}
    for _, it in ipairs(plan.items or {}) do
        local what = Data.ANSWERS[M[it[1]] and it[1] or Data.KEY[it[1]] or ""]
        if what then
            local x, y, z = Plan.at(plan, frame, { x = it[2], y = it[3] })
            out[#out + 1] = { what = what, x = x, y = y, z = z }
        end
    end
    return out
end

-- What is wrong with a plan -------------------------------------------------------------------------------------------
-- The same rules as in the Studio (tests/parking_vectors.json is replayed by both). Lengths in metres.
local C = {
    car = { w = 2.1, l = 5.0, r = 1.05, edge = 0.9, discs = { -0.1, 0.87, 1.83, 2.8 } },     -- discs along the car, from its rear axle ; edge: to a wall
    axle = 1.35,        -- the rear axle behind the middle
    turn = 5.0,         -- radius of the rear axle in a full turn
    bends = 16,         -- headings of the search
    most = 420,         -- poses tried from one place before it is given up
    pillar = 0.3, wall = 0.16, skin = 0.05, person = 0.3,
    narrow = 3.0, gap = 1.64,
    kit = { w = 2.4, d = 1.0 },
}
Plan.CHECK = C
-- Objects a level may be made of, by its places.
Plan.MOST = { { 4, 90 }, { 8, 120 }, { 12, 150 }, { 99, 200 } }
Plan.DRESSED = { { 8, 120 }, { 99, 200 } }                  -- and with the dressing of a workshop bay
function Plan.most(places, dressed)
    local list = dressed and Plan.DRESSED or Plan.MOST
    for _, r in ipairs(list) do if places <= r[1] then return r[2] end end
    return list[#list][2]
end
Plan.TEXTS = {
    outside = "%s goes past the walls.",
    bays_overlap = "Place %d overlaps another place.",
    bay_through_wall = "A wall goes through place %d.",
    pillar_in_bay = "A pillar stands in place %d.",
    low = "The ceiling is too low: 3 m at least.",
    no_gate = "There is no gate on an outer wall.",
    gate_narrow = "The gate is too narrow: 3 m at least.",
    no_drive_way = "A car cannot reach place %d.",
    lift_unreachable = "Nobody can walk from the gate to the lift.",
    door_unreachable = "Nobody can walk from the gate to the door.",
    kit_blocks = "The %s corner is in the way or not against a wall.",
    too_many_objects = "Too many objects for this level: %d, the limit is %d.",
}

local function r6(v) return floor(v * 1e6 + 0.5) / 1e6 end
local function dir(deg) return r6(-sin(rad(deg))), r6(cos(rad(deg))) end        -- the same digits on every machine
-- A rectangle: middle, half length along its yaw, half width.
local function box(x, y, yaw, w, l)
    local fx, fy = dir(yaw)
    return { x = x, y = y, fx = fx, fy = fy, a = l / 2, b = w / 2 }
end
local function corners(q)
    local out = {}
    for i, s in ipairs({ { 1, 1 }, { 1, -1 }, { -1, -1 }, { -1, 1 } }) do
        out[i] = { q.x + q.fx * q.a * s[1] + q.fy * q.b * s[2], q.y + q.fy * q.a * s[1] - q.fx * q.b * s[2] }
    end
    return out
end
local function meet(p, q)               -- do two rectangles overlap (separating axis)
    local dx, dy = q.x - p.x, q.y - p.y
    for _, k in ipairs({ { p.fx, p.fy }, { p.fy, -p.fx }, { q.fx, q.fy }, { q.fy, -q.fx } }) do
        local ux, uy = k[1], k[2]
        local reach = p.a * abs(p.fx * ux + p.fy * uy) + p.b * abs(p.fy * ux - p.fx * uy)
            + q.a * abs(q.fx * ux + q.fy * uy) + q.b * abs(q.fy * ux - q.fx * uy)
        if abs(dx * ux + dy * uy) >= reach - 1e-9 then return false end
    end
    return true
end
Plan.box, Plan.meet = box, meet
-- How far a point is from a rectangle (0 inside).
local function away(q, x, y)
    local dx, dy = x - q.x, y - q.y
    local a, b = abs(dx * q.fx + dy * q.fy) - q.a, abs(dx * q.fy - dy * q.fx) - q.b
    if a < 0 then a = 0 end
    if b < 0 then b = 0 end
    return math.sqrt(a * a + b * b)
end
local function wall_box(w)
    local x1, y1, x2, y2 = w[1], w[2], w[3], w[4]
    local len = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
    local q = { x = (x1 + x2) / 2, y = (y1 + y2) / 2, a = len / 2, b = C.wall, fx = 0, fy = 1 }
    if len > 0.01 then q.fx, q.fy = r6((x2 - x1) / len), r6((y2 - y1) / len) end
    return q
end
local function kit_box(z, w, d)
    local fx, fy = dir(z.yaw)
    return box(z.x + fx * d / 2, z.y + fy * d / 2, z.yaw, w, d)
end
local KITS = { "repair", "paint", "custom" }

-- Where the workshop bays of a plan have their equipment: see vcl_workshop_corner.
function Plan.corners(plan)
    local any = false
    for _, b in ipairs(plan.bays or {}) do any = any or b.t == "workshop" end
    if not any then return {} end
    local taken, high, H = {}, {}, plan.h or Plan.HEIGHT
    local function add(q) taken[#taken + 1] = Corner.around(q.x, q.y, q.fx, q.fy, 2 * q.b, 2 * q.a) end
    for _, w in ipairs(plan.walls or {}) do add(wall_box(w)) end
    for _, p in ipairs(plan.pillars or {}) do add(box(p.x or p[1], p.y or p[2], 0, 2 * C.pillar, 2 * C.pillar)) end
    for _, name in ipairs(KITS) do if plan.kit and plan.kit[name] then add(kit_box(plan.kit[name], C.kit.w, C.kit.d)) end end
    if plan.gate then add(kit_box(plan.gate, (plan.gate.w or 5) + 0.7, 3)) end
    if plan.drive then add(box(plan.drive.x, plan.drive.y, plan.drive.yaw, C.car.w, C.car.l)) end
    if plan.lift then
        add(kit_box(plan.lift, C.gap + 0.7, 1.5))
        if not edge_of(plan, plan.lift) then add(kit_box({ x = plan.lift.x, y = plan.lift.y, yaw = plan.lift.yaw + 180 }, Plan.CABIN.w + 0.2, Plan.CABIN.d + 0.2)) end
    end
    -- What dresses the level already, and the free decoration: on the floor, or up to a man's reach ; and what hangs under the ceiling.
    local look = Data.LOOKS[plan.look] or Data.LOOKS.compact
    local o = { ax = axes({ x = 0, y = 0, z = 0, heading = 0 }), list = {}, opts = {} }
    dress(o, plan, look, openings(plan, by_door(plan)))
    for _, it in ipairs(plan.items or {}) do
        local m = M[it[1]] or M[Data.KEY[it[1]] or ""]
        if m then put(o, m, it[2], it[3], (it[4] or 0) - (m.hung and 0 or m.lo[3]), it[5] or 0, "decor") end
    end
    for _, p in ipairs(Plan.lamps(plan)) do put(o, M[look.lamp], p[1], p[2], H - M[look.lamp].drop, look.across and 90 or 0, "lamp") end
    for _, it in ipairs(o.list) do
        local m = M[Data.KEY[it.model]]
        local fx, fy = dir(math.deg(it.heading))
        local mx, my = (m.lo[1] + m.hi[1]) / 2, (m.lo[2] + m.hi[2]) / 2
        local q = Corner.around(it.x + mx * fy + my * fx, it.y - mx * fx + my * fy, fx, fy, m.hi[1] - m.lo[1], m.hi[2] - m.lo[2])
        if it.z + m.hi[3] > 0.05 and it.z + m.lo[3] < 2.3 then taken[#taken + 1] = q end
        if it.z + m.hi[3] > H - 0.65 then high[#high + 1] = q end
    end
    return Corner.find(plan, Data.CORNER.kinds, dir, taken, high)
end

-- What stands in the way: walls, pillars, corners of the workshop, and the car of every place. bare: without the dressing of the workshop bays.
local function obstacles(plan, bare)
    local out = {}
    for _, c in ipairs(bare and {} or Plan.corners(plan)) do for _, u in ipairs(c.units) do out[#out + 1] = kit_box(u, u.w, u.d) end end
    for _, w in ipairs(plan.walls or {}) do out[#out + 1] = wall_box(w) end
    for _, p in ipairs(plan.pillars or {}) do out[#out + 1] = box(p.x or p[1], p.y or p[2], 0, 2 * C.pillar, 2 * C.pillar) end
    for _, name in ipairs(KITS) do
        local z = plan.kit and plan.kit[name]
        if z then out[#out + 1] = kit_box(z, C.kit.w, C.kit.d) end
    end
    for _, b in ipairs(plan.bays or {}) do
        local q = box(b.x, b.y, b.yaw, min(b.w, C.car.w), min(b.l, C.car.l))
        q.bay = b.n
        out[#out + 1] = q
    end
    return out
end

-- The search of a way ----------------------------------------------------------------------------------------------
-- A car goes through the level as a real one does: straight on, full left, full right, forwards or backwards, 1 to 2 m at a
-- time. Every pose is exact; the grid (1 m, 16 headings) only says where it has been. First from the gate with a car in every
-- place, then from each place, until it comes to where the first search has been. :step(n) looks at n poses.
local S = {}
S.__index = S
local MOVES = {}
do
    local a = 360 / C.bends
    for _, way in ipairs({ 1, -1 }) do
        MOVES[#MOVES + 1] = { way = way, turn = 0, len = 1.0 }
        MOVES[#MOVES + 1] = { way = way, turn = a * way, side = 1 }         -- to the left
        MOVES[#MOVES + 1] = { way = way, turn = -a * way, side = -1 }
    end
end
local function key(self, x, y, h)
    local k = floor(h / (360 / C.bends) + 0.5) % C.bends
    return (floor(x + self.w / 2) * 64 + floor(y)) * C.bends + k
end
-- Are the discs of a car whose rear axle is at x, y free? open: the number of the place that is empty.
local function free(self, x, y, h, open)
    local fx, fy = dir(h)
    local r = C.car.r
    for _, s in ipairs(C.car.discs) do
        local px, py = x + fx * s, y + fy * s
        if px < -self.w / 2 + C.car.edge or px > self.w / 2 - C.car.edge or py < C.car.edge or py > self.d - C.car.edge then return false end
        local cell = floor(px + self.w / 2) * 64 + floor(py)
        local near = self.near[cell]
        if not near then
            near = {}
            local cx, cy = floor(px + self.w / 2) - self.w / 2 + 0.5, floor(py) + 0.5
            for _, q in ipairs(self.solid) do if away(q, cx, cy) < r + 0.71 then near[#near + 1] = q end end
            self.near[cell] = near
        end
        for _, q in ipairs(near) do if (not q.bay or q.bay ~= open) and away(q, px, py) < r then return false end end
    end
    return true
end
-- One pose further: returns the new pose or nil.
local function moved(self, x, y, h, m, open)
    local fx, fy = dir(h)
    if m.turn == 0 then
        local nx, ny = x + fx * m.len * m.way, y + fy * m.len * m.way
        return free(self, nx, ny, h, open) and nx or nil, ny, h
    end
    -- About the middle of the turn, on the left (side 1) or the right of the rear axle.
    local R = C.turn * m.side
    local cx, cy = x - fy * R, y + fx * R
    local mid, last = h + m.turn / 2, h + m.turn
    local gx, gy = dir(mid)
    if not free(self, cx + gy * R, cy - gx * R, mid, open) then return nil end
    gx, gy = dir(last)
    local nx, ny = cx + gy * R, cy - gx * R
    if not free(self, nx, ny, last, open) then return nil end
    return nx, ny, last
end
local function arrived(self, x, y, h, open)
    local a = self.arrival
    if not a or abs(x - a[1]) > 0.8 or abs(y - a[2]) > 0.8 or abs(turn(h - a[3])) > 23 then return false end
    return free(self, a[1], a[2], a[3], open)
end
function Plan.search(plan, bare)
    local self = setmetatable({ plan = plan, w = plan.w, d = plan.d, near = {}, solid = obstacles(plan, bare), seen = {}, bad = {}, i = 0, poses = 0 }, S)
    local p = plan.drive
    self.queue, self.head = {}, 1
    if p then
        local fx, fy = dir(p.yaw)
        local x, y = p.x - fx * C.axle, p.y - fy * C.axle
        if free(self, x, y, p.yaw, nil) then
            self.queue[1] = { x, y, p.yaw }
            self.seen[key(self, x, y, p.yaw)] = true
        end
        self.arrival = { x, y, p.yaw }          -- where a car comes in: a goal by itself (its place may be right there)
    end
    return self
end
function S:step(n)
    for _ = 1, n do
        if self.done then return true end
        local q = self.queue[self.head]
        self.poses = self.poses + 1
        if not q or (self.i > 0 and self.head > C.most) then
            if self.i > 0 then self.bad[#self.bad + 1] = self.plan.bays[self.i].n end
            self:_next()
        else
            self.head = self.head + 1
            local open = self.i > 0 and self.plan.bays[self.i].n or nil
            for _, m in ipairs(MOVES) do
                local x, y, h = moved(self, q[1], q[2], q[3], m, open)
                if x then
                    local k = key(self, x, y, h)
                    if self.i > 0 and (self.seen[k] or arrived(self, x, y, h, open)) then self:_next() break end
                    local been = self.i > 0 and self.mine or self.seen
                    if not been[k] then
                        been[k] = true
                        self.queue[#self.queue + 1] = { x, y, h }
                    end
                end
            end
        end
    end
    return self.done == true
end
-- The next place.
function S:_next()
    self.i = self.i + 1
    local b = self.plan.bays[self.i]
    if not b then self.done = true return end
    local fx, fy = dir(b.yaw)
    local x, y = b.x - fx * C.axle, b.y - fy * C.axle
    self.queue, self.head, self.mine = {}, 1, {}
    if free(self, x, y, b.yaw, b.n) then self.queue[1] = { x, y, b.yaw } end
end

-- On foot from the lift to the gate, between parked cars: cells of half a metre. Returns a function: call it with how many cells it may
-- look at, until it returns true (there is a way) or false.
local function walk(plan, solid)
    local p, r, g = plan.lift, C.person, plan.gate
    if not p or not g then return function() return false end end
    local fx, fy = dir(p.yaw)
    local gx, gy = dir(g.yaw)
    local nx, ny = ceil(plan.w * 2), ceil(plan.d * 2)
    local function ok(i, j)
        if i < 0 or j < 0 or i >= nx or j >= ny then return false end
        local x, y = (i + 0.5) / 2 - plan.w / 2, (j + 0.5) / 2
        for _, q in ipairs(solid) do if away(q, x, y) < r then return false end end
        return true
    end
    local i, j = floor((p.x + fx * 0.75 + plan.w / 2) * 2), floor((p.y + fy * 0.75) * 2)
    local seen, queue, head = { [i * 256 + j] = true }, {}, 1
    if ok(i, j) then queue[1] = { i, j } end
    return function(n)
        for _ = 1, n do
            local q = queue[head]
            if not q then return false end
            head = head + 1
            -- Just inside the gate, in its width: there.
            local dx, dy = (q[1] + 0.5) / 2 - plan.w / 2 - g.x, (q[2] + 0.5) / 2 - g.y
            if dx * gx + dy * gy <= 1 and abs(dx * gy - dy * gx) <= (g.w or 5) / 2 - 0.3 then return true end
            for _, s in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
                local a, b = q[1] + s[1], q[2] + s[2]
                if not seen[a * 256 + b] then
                    seen[a * 256 + b] = true
                    if ok(a, b) then queue[#queue + 1] = { a, b } end
                end
            end
        end
        return nil
    end
end

-- A check that is done bit by bit: c = Plan.checker(plan, opts); c:step() until it returns true; then c.ok, c.list. One step stays
-- far under what a tick may take. c.bare: the plan is good, but not with all that dresses its workshop bay (see corner): it is never a fault.
local K = {}
K.__index = K
function Plan.checker(plan, opts)
    return setmetatable({ plan = plan, opts = opts or {}, list = {}, stage = 1 }, K)
end
function K:_add(code, n, ...)
    self.list[#self.list + 1] = { code = code, n = n, text = string.format(Plan.TEXTS[code], ...) }
end
local STAGES = {
    function(self)
        local plan = self.plan
        local hw, d, eps = plan.w / 2, plan.d, 0.02
        local function inside(q)
            for _, c in ipairs(corners(q)) do
                if c[1] < -hw - eps or c[1] > hw + eps or c[2] < -eps or c[2] > d + eps then return false end
            end
            return true
        end
        local bays, full, tight = plan.bays or {}, {}, {}
        for i, b in ipairs(bays) do
            full[i] = box(b.x, b.y, b.yaw, b.w, b.l)
            tight[i] = box(b.x, b.y, b.yaw, b.w - 2 * C.skin, b.l - 2 * C.skin)
            if not inside(full[i]) then self:_add("outside", b.n, "Place " .. b.n) end
        end
        for i, p in ipairs(plan.pillars or {}) do
            if not inside(box(p.x or p[1], p.y or p[2], 0, 0.02, 0.02)) then self:_add("outside", nil, "Pillar " .. i) end
        end
        if plan.drive and not inside(box(plan.drive.x, plan.drive.y, plan.drive.yaw, C.car.w, C.car.l)) then self:_add("outside", nil, "The arrival of the cars") end
        for i = 1, #bays do
            for j = 1, i - 1 do
                if meet(tight[i], tight[j]) then self:_add("bays_overlap", bays[i].n, bays[i].n) break end
            end
        end
        for i, b in ipairs(bays) do
            for _, w in ipairs(plan.walls or {}) do
                if meet(tight[i], wall_box(w)) then self:_add("bay_through_wall", b.n, b.n) break end
            end
            for _, p in ipairs(plan.pillars or {}) do
                if away(tight[i], p.x or p[1], p.y or p[2]) < C.pillar then self:_add("pillar_in_bay", b.n, b.n) break end
            end
        end
        if (plan.h or Plan.HEIGHT) < Plan.CLEAR - 1e-9 then self:_add("low") end
        self.full = full
    end,
    function(self)
        local plan = self.plan
        local g = plan.gate
        local name, at = edge_of(plan, g)
        if not name then self:_add("no_gate")
        elseif (g.w or 5) < C.narrow then self:_add("gate_narrow") end
        self.gate = name
        self.solid = obstacles(plan)
        self.dressed = #Plan.corners(plan) > 0
        local on_wall, s = edge_of(plan, plan.lift)
        local clash = on_wall and on_wall == name and abs(s - at) < (g.w or 5) / 2 + C.gap / 2
        self.walk = walk(plan, self.solid)
        self.clash = clash
        if clash then self.walk = function() return false end end
    end,
    function(self)
        local there = self.walk(max(4, floor(3000 / (#self.solid + 10))))
        if there == nil then return true end        -- not finished: this stage again
        if not there and self.dressed and not self.clash and self.bare == nil then      -- once more without the dressing
            self.bare, self.solid = "floor", obstacles(self.plan, true)
            self.walk = walk(self.plan, self.solid)
            return true
        end
        if not there then self:_add(by_door(self.plan) and "door_unreachable" or "lift_unreachable") end
    end,
    function(self)
        local plan = self.plan
        -- What must stay free: the places, two metres inside the gate, the front of the lift, the pillars, the walls.
        local kept = {}
        for _, q in ipairs(self.full) do kept[#kept + 1] = q end
        if self.gate then kept[#kept + 1] = kit_box(plan.gate, plan.gate.w or 5, 2) end
        if plan.lift then kept[#kept + 1] = kit_box(plan.lift, C.gap + 0.2, 1.2) end
        for _, p in ipairs(plan.pillars or {}) do kept[#kept + 1] = box(p.x or p[1], p.y or p[2], 0, 2 * C.pillar, 2 * C.pillar) end
        for _, w in ipairs(plan.walls or {}) do kept[#kept + 1] = wall_box(w) end
        for _, name in ipairs(KITS) do
            local z = plan.kit and plan.kit[name]
            if z then
                local fine = edge_of(plan, z) ~= nil
                local _, s, e = edge_of(plan, z)
                if fine and (s < C.kit.w / 2 - 0.02 or s > e.len - C.kit.w / 2 + 0.02) then fine = false end
                local q = kit_box(z, C.kit.w - 0.04, C.kit.d - 0.04)
                for _, k in ipairs(kept) do if fine and meet(q, k) then fine = false end end
                if not fine then self:_add("kit_blocks", nil, name) end
                kept[#kept + 1] = q
            end
        end
        local n, most = #Plan.pieces(plan, { x = 0, y = 0, z = 0, heading = 0 }, { kit = { repair = true, paint = true, custom = true } }), Plan.most(#(plan.bays or {}))
        self.pieces = n
        if n > most then self:_add("too_many_objects", nil, n, most) end
        local with = { workshop = true }
        for _, name in ipairs(KITS) do with[name] = true end
        self.over = n <= most and #Plan.pieces(plan, { x = 0, y = 0, z = 0, heading = 0 }, { kit = with }) > Plan.most(#(plan.bays or {}), true)
        self.way = Plan.search(plan, self.bare ~= nil)
    end,
}
-- poses: how many the search of a way looks at in one step.
function K:step(poses)
    if self.done then return true end
    local f = STAGES[self.stage]
    if f then
        if not f(self) then self.stage = self.stage + 1 end
        return false
    end
    if not self.way:step(poses or 40) then return false end
    if #self.way.bad > 0 and self.dressed and self.bare == nil then
        self.bare, self.way = "floor", Plan.search(self.plan, true)
        return false
    end
    if self.over then self.bare = "all" end
    for _, n in ipairs(self.way.bad) do self:_add("no_drive_way", n, n) end
    self.done, self.ok = true, #self.list == 0
    return true
end

-- The whole check at once (tests, tools, a page that waits). In the game, use Plan.checker.
function Plan.check(plan)
    local c = Plan.checker(plan)
    while not c:step(1000) do end
    return c.ok, c.list, c.bare
end

-- Text ----------------------------------------------------------------------------------------------------------------
-- VP1|id|name|kind|level|w,d,h|look|bays|walls|pillars|lamps|gate|drive|lift|kit|items|sum : lengths in whole centimetres, angles in
-- tenths of a degree, rows separated by ";". lamps "-": placed by themselves. sum: of all that stands before it.
Plan.LIMITS = { text = 4000, bays = 40, walls = 40, pillars = 60, lamps = 40, items = 60, size = 60 }
Plan.KINDS = { residential = true, hotel = true, private = true, workshop = true, collector = true, industrial = true }
local MARK = { compact = "c", standard = "s", suv = "u", custom = "k", workshop = "w" }
local TYPE = {}
for k, v in pairs(MARK) do TYPE[v] = k end

local function cm(v) return string.format("%d", floor(v * 100 + 0.5)) end
local function deg(v) return string.format("%d", floor((v or 0) * 10 + 0.5) % 3600) end
local function sum(text)
    local h = 7
    for i = 1, #text do h = (h * 31 + string.byte(text, i)) % 1000000007 end
    return string.format("%d", h)
end
local function pose(p) return p and cm(p.x) .. "," .. cm(p.y) .. "," .. deg(p.yaw) or "" end
local function each(list, f)
    local out = {}
    for i, r in ipairs(list or {}) do out[i] = f(r) end
    return table.concat(out, ";")
end
function Plan.encode(plan)
    local function point(p) return cm(p.x or p[1]) .. "," .. cm(p.y or p[2]) end
    local name = string.gsub(plan.name or "", "[^%w %-_%.]", "")
    local kit = {}
    for i, k in ipairs(KITS) do kit[i] = pose(plan.kit and plan.kit[k]) end
    local text = table.concat({
        "VP1", plan.id or "", string.sub(name, 1, 40), plan.kind or "residential", string.format("%d", plan.level or 1),
        cm(plan.w) .. "," .. cm(plan.d) .. "," .. cm(plan.h or Plan.HEIGHT), plan.look or "compact",
        each(plan.bays, function(b) return string.format("%d,%s,%s,%s,%s,%s,%s", b.n, cm(b.x), cm(b.y), deg(b.yaw), cm(b.w), cm(b.l), MARK[b.t] or "s") end),
        each(plan.walls, function(w) return cm(w[1]) .. "," .. cm(w[2]) .. "," .. cm(w[3]) .. "," .. cm(w[4]) end),
        each(plan.pillars, point),
        plan.lamps and each(plan.lamps, point) or "-",
        plan.gate and pose(plan.gate) .. "," .. cm(plan.gate.w or 5) .. "," .. (plan.gate.kind == "barrier" and "b" or "r") or "",
        pose(plan.drive), pose(plan.lift), table.concat(kit, ";"),
        each(plan.items, function(it) return (Data.KEY[it[1]] or it[1]) .. "," .. cm(it[2]) .. "," .. cm(it[3]) .. "," .. cm(it[4] or 0) .. "," .. deg(it[5]) end),
    }, "|")
    return text .. "|" .. sum(text)
end

-- The plan of a text, or nil and why: "unreadable" (not a plan, or damaged), "version" (made by a newer VCL), "too_big".
function Plan.decode(text)
    if type(text) ~= "string" then return nil, "unreadable" end
    if #text > Plan.LIMITS.text then return nil, "too_big" end
    if string.find(text, "[^\32-\126]") then return nil, "unreadable" end
    local version = string.match(text, "^VP(%d+)|")
    if not version then return nil, "unreadable" end
    if version ~= "1" then return nil, "version" end
    local body, check = string.match(text, "^(.*)|(%d+)$")
    if not body or sum(body) ~= check then return nil, "unreadable" end
    local f = {}
    for part in string.gmatch(body .. "|", "([^|]*)|") do f[#f + 1] = part end
    if #f ~= 16 then return nil, "unreadable" end
    local bad, big = false, false
    -- "a,b,c" -> its numbers, exactly n of them; the last ones may be words.
    local function row(s, n)
        local out = {}
        for part in string.gmatch(s .. ",", "([^,]*),") do out[#out + 1] = part end
        if #out ~= n then bad = true end
        return out
    end
    local function num(s, by, most)
        local v = type(s) == "string" and string.find(s, "^%-?%d+$") and #s <= 7 and tonumber(s) or nil
        if not v or abs(v) > (most or 10000) then bad = true return 0 end
        return v / by
    end
    local function rows_of(s, most, get)
        local out = {}
        if s == "" then return out end
        for part in string.gmatch(s .. ";", "([^;]*);") do
            if #out >= most then big = true break end
            out[#out + 1] = get(part)
        end
        return out
    end
    local function pose_of(s)
        if s == "" then return nil end
        local r = row(s, 3)
        return { x = num(r[1], 100), y = num(r[2], 100), yaw = num(r[3], 10) }
    end
    local function point(s)
        local r = row(s, 2)
        return { x = num(r[1], 100), y = num(r[2], 100) }
    end
    local L, size = Plan.LIMITS, row(f[6], 3)
    local plan = { v = 1, id = f[2], name = f[3], kind = f[4], level = num(f[5], 1, 9), w = num(size[1], 100), d = num(size[2], 100), h = num(size[3], 100), look = f[7] }
    local numbers = {}
    plan.bays = rows_of(f[8], L.bays, function(s)
        local r = row(s, 7)
        local b = { n = num(r[1], 1, 999), x = num(r[2], 100), y = num(r[3], 100), yaw = num(r[4], 10), w = num(r[5], 100), l = num(r[6], 100), t = TYPE[r[7] or ""] }
        if not b.t or b.n < 1 or numbers[b.n] or b.w < 2 or b.w > 6 or b.l < 3 or b.l > 12 then bad = true end
        numbers[b.n] = true
        return b
    end)
    plan.walls = rows_of(f[9], L.walls, function(s)
        local r = row(s, 4)
        return { num(r[1], 100), num(r[2], 100), num(r[3], 100), num(r[4], 100) }
    end)
    plan.pillars = rows_of(f[10], L.pillars, point)
    if f[11] ~= "-" then plan.lamps = rows_of(f[11], L.lamps, point) end
    if f[12] ~= "" then
        local r = row(f[12], 5)
        plan.gate = { x = num(r[1], 100), y = num(r[2], 100), yaw = num(r[3], 10), w = num(r[4], 100), kind = r[5] == "b" and "barrier" or "roller" }
        if r[5] ~= "b" and r[5] ~= "r" then bad = true end
    end
    plan.drive, plan.lift = pose_of(f[13]), pose_of(f[14])
    local i = 0
    for part in string.gmatch(f[15] .. ";", "([^;]*);") do
        i = i + 1
        local p = pose_of(part)
        if i > #KITS then bad = true elseif p then plan.kit = plan.kit or {} plan.kit[KITS[i]] = p end
    end
    if i ~= #KITS then bad = true end
    plan.items = rows_of(f[16], L.items, function(s)
        local r = row(s, 5)
        if not Data.MODELS[r[1] or ""] then bad = true end
        return { r[1], num(r[2], 100), num(r[3], 100), num(r[4], 100), num(r[5], 10) }
    end)
    if big then return nil, "too_big" end
    if bad or not string.find(plan.id, "^[%w_%-%.]*$") or #plan.id > 40 or #plan.name > 40 or not Plan.KINDS[plan.kind] or not Data.LOOKS[plan.look]
        or plan.level < 1 or plan.w < 5 or plan.w > L.size or plan.d < 5 or plan.d > L.size or plan.h < 2 or plan.h > 6 then return nil, "unreadable" end
    return plan
end

-- Presets -----------------------------------------------------------------------------------------------------------
function Plan.presets()
    local out = {}
    for i, p in ipairs(Data.PRESETS) do out[i] = p.id end
    return out
end
function Plan.get(id)
    for _, p in ipairs(Data.PRESETS) do if p.id == id then return p end end
    return nil
end

Plan.KEY, Plan.GEAR = Data.KEY, Data.GEAR        -- (for vcl_workshop_fit and the page of a garage)

return require("vcl_memory").page("vcl_parking_plan", Plan)
