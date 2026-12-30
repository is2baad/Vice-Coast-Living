-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL villa plan: a house of several storeys on its plot, from small tables (walls, slabs, stairs, rails, fences, pool, garage,
-- things): the pieces it is made of, what is wrong with it, its text form. Data in vcl_villa_plan_data. [OFFLINE] never built in game.
--
-- Frame: { x, y, z, heading } = the middle of the street side of the plot, on the ground, looking into the plot. x across (right
-- positive), y deep (0 .. d), metres ; angles of a plan in DEGREES, 0 = towards +y, turning left, as in vcl_parking_plan.
-- Levels: 0 is the ground floor, `raise` above the ground ; each storey is Plan.H higher (one concrete panel) ; -1 is the ground.
--   walls  { k, x1, y1, x2, y2, { { kind, s }, ... } }   the middle of the wall, the inside on its left ; s: metres from its start
--   slabs  { k, x0, y0, x1, y1, "f" or "r" }              f: its upper face is the floor k ; r: a roof laid on the walls under k
--   stairs { k, x, y, yaw, side }                         the middle of its foot, on floor k ; it goes up towards yaw ; side: 1 or
--                                                         -1: a glass wall on its right or left ; 2: on its right, first half ; 0: none
--   rails  { k, x1, y1, x2, y2, long }  posts { k, x, y } glass guards, or metal ones 5 m long ; round pillars under floor k + 1
--   fences { kind, x1, y1, x2, y2 }  pool { x, y, w, d }  items { key, x, y, yaw, k, up }   rooms { k, x, y, name }
--   garage { x, y, w, d, bays, gates, drive, kit, door }  the places as in vcl_parking_plan, from the middle of its front (x, y)
-- Pure computation, no game call. Common subset of Luau and Lua 5.1.

local Data = require("vcl_memory").part("vcl_villa_plan_data")        -- (goes with this module)
local Price = require("vcl_villa_price")
local Windows = require("vcl_windows")
local Ground = require("vcl_villa_ground")

local Plan = {}
Plan.V = 1
Plan.H = 3.979              -- from floor to floor
Plan.THICK = 0.313          -- of a slab and of a wall
-- Stairs are stone steps, solid slabs. [IG] lab V1: walked up on foot, no jump, no stop, faster and smoother than the three others.
-- [IG] lab V3: the city's own pool water can be made as an object and looks real, but nobody swims in it. So the basin is shallow
-- enough to step out of, and the player is told.
Plan.POOL_TEXT = "Ornamental pool: you cannot swim in it"
Plan.MOST = 250             -- pieces that stand at one time (Plan.count)
Plan.STEP = { tread = 0.28, risers = 22, wide = 2.95 }

local M, KINDS = Data.MODELS, Data.KINDS
local H, T = Plan.H, Plan.THICK
local rad, deg, sin, cos, floor, ceil, abs, min, max, sqrt = math.rad, math.deg, math.sin, math.cos, math.floor, math.ceil, math.abs, math.min, math.max, math.sqrt
local atan2 = math.atan2

function Plan.level(plan, k) return k < 0 and 0 or plan.raise + k * H end

-- Pieces --------------------------------------------------------------------------------------------------------------
-- Every piece is made in the plan: x, y, z of the model's origin, yaw in degrees, pitch and roll in degrees. Plan.pieces turns
-- them to the world. must: before anybody may walk in. soil: stands on the real ground, whose height is asked there ; bed: lies on it (vcl_villa_ground).
local function put(o, m, x, y, z, yaw, kind, extra)
    local it = { m = m, x = x, y = y, z = z, yaw = yaw, kind = kind }
    if extra then for k, v in pairs(extra) do it[k] = v end end
    if kind == "floor" or kind == "wall" or kind == "stairs" or kind == "rail" or kind == "roof" or kind == "window" then it.must = true end
    o[#o + 1] = it
    return it
end

local EPS = 0.012       -- a text holds whole centimetres: a panel may be that much too short
-- Lengths `sizes` (longest first) that cover a stretch: the fewest, then the shortest together. most: none longer.
local function choose(sizes, need, most)
    local best, total
    local function try(from, list, sum)
        if sum >= need - EPS then
            if #list > 0 and (not best or #list < #best or #list == #best and sum < total) then
                best, total = {}, sum
                for i, v in ipairs(list) do best[i] = v end
            end
            return
        end
        if #list >= 9 or best and #list >= #best then return end
        for i = from, #sizes do
            if sizes[i] <= most + EPS then
                list[#list + 1] = i
                try(i, list, sum + sizes[i])
                list[#list] = nil
            end
        end
    end
    try(1, {}, 0)
    return best, total
end
-- Where each of them starts: side by side over [a, b], never out of [lo, hi] ; what is too long overlaps.
local function starts(sizes, list, total, a, b, lo, hi)
    local out, room = {}, hi - lo
    local tight = total > room
    local at = tight and lo or max(lo, b - total)
    local less = tight and #list > 1 and (total - room) / (#list - 1) or 0
    for i, n in ipairs(list) do out[i] = at at = at + sizes[n] - less end
    return out
end

-- Slabs: concrete panels laid flat. Rows of what a strip may be made of: width of the strip, length of a piece, model, deep.
local STRIPS = {
    { 7.946, 3.979, "panel", false }, { 4.156, 3.979, "square", false }, { 4.156, 1.38, "half", false },
    { 3.979, 7.946, "panel", true }, { 3.979, 4.156, "square", true }, { 1.38, 4.156, "half", true },
}
-- The strips that cover w x d with the fewest pieces: { { row, how many }, ... } or nil when the slab is too small.
local function strips(w, d)
    local best, count, spare
    local use = {}
    for i, s in ipairs(STRIPS) do use[i] = s[2] <= d + EPS and s[1] <= w + EPS and max(1, ceil((d - EPS) / s[2])) or nil end
    local function try(from, list, sum, n)
        if best and (n > count or n == count and sum >= spare and sum < w) then return end
        if sum >= w - EPS then
            if #list > 0 and (not best or n < count or sum < spare) then
                best, count, spare = {}, n, sum
                for i, v in ipairs(list) do best[i] = v end
            end
            return
        end
        if #list >= 6 then return end
        for i = from, #STRIPS do
            if use[i] then
                list[#list + 1] = i
                try(i, list, sum + STRIPS[i][1], n + use[i])
                list[#list] = nil
            end
        end
    end
    try(1, {}, 0, 0)
    return best, use, spare
end
local function lay(o, x0, y0, x1, y1, top, kind, lap)
    local list, use, total = strips(x1 - x0, y1 - y0)
    if not list then return false end
    local wide = {}
    for i, s in ipairs(STRIPS) do wide[i] = s[1] end
    local xs = starts(wide, list, total, x0, x1, x0, x1)
    for i, n in ipairs(list) do
        local s, count = STRIPS[n], use[n]
        local m = M[s[3]]
        for j = 0, count - 1 do
            local y = count > 1 and y0 + j * (y1 - y0 - s[2]) / (count - 1) or (y0 + y1 - s[2]) / 2
            lap[1] = lap[1] + 1
            local z = top - m.proud - lap[1] % 5 * 0.0015
            if s[4] then put(o, m, xs[i] + m.seen[4], y - m.seen[1], z, 0, kind, { roll = -90 })
            else put(o, m, xs[i] + m.seen[2], y + m.seen[4], z, 90, kind, { roll = -90 }) end
        end
    end
    return true
end

-- Walls ---------------------------------------------------------------------------------------------------------------
local PLAIN = { 7.946, 4.156, 1.38 }
local PLAINS = { "panel", "square", "half" }
-- The openings of a wall in order, each with what it takes of the wall: a, b ; hard: nothing may go past its edge ; or how much
-- plain concrete it has at its two ends (l, r), that a neighbour may cover.
local function openings(w)
    local out = {}
    for i, o in ipairs(w[6] or {}) do
        local k = KINDS[o[1]]
        if k then
            local half = (o[3] or k.w or 0) / 2
            out[#out + 1] = { k = k, kind = o[1], s = o[2], i = i, w = o[3] or k.w, a = o[2] + (k.a or -half), b = o[2] + (k.b or half), l = k.l or 0, r = k.r or 0, hard = not k.model }
        end
    end
    table.sort(out, function(p, q) return p.s < q.s end)
    return out
end
local function line(w)
    local dx, dy = w[4] - w[2], w[5] - w[3]
    local len = sqrt(dx * dx + dy * dy)
    if len < 1e-6 then return 0, 1, 0 end
    return len, dx / len, dy / len
end
Plan.line = line
-- The panels have two hooks on their top, 11 cm: they would come through the floor above. A wall with that floor on both its sides stands as
-- much lower: its foot in the floor it stands on, its top in the thickness of the one above. The others go up to the roof, or are the front.
Plan.SINK = 0.12
local function indoors(plan, w, len, dx, dy)
    for i = 1, 5, 2 do for side = -0.4, 0.4, 0.8 do
        local x, y, over = w[2] + dx * len * i / 6 - dy * side, w[3] + dy * len * i / 6 + dx * side, false
        for _, q in ipairs(plan.slabs or {}) do
            if q[1] == w[1] + 1 and q[6] ~= "r" and x > q[2] and x < q[4] and y > q[3] and y < q[5] then over = true end
        end
        if not over then return false end
    end end
    return true
end
-- faults: a list for the stretches that no piece covers.
local function wall(o, plan, w, faults)
    local len, dx, dy = line(w)
    if len < 0.5 then return end
    local z = Plan.level(plan, w[1]) - (indoors(plan, w, len, dx, dy) and Plan.SINK or 0)
    local across, along = deg(atan2(dx, -dy)), deg(atan2(dy, dx))
    local function at(s, n) return w[2] + dx * s - dy * (n or 0), w[3] + dy * s + dx * (n or 0) end
    local lap = 0
    local function plain(a, b, lo, hi)
        if b - a < 0.03 then return end
        local list, total = choose(PLAIN, b - a, hi - lo)
        if not list then if faults then faults[#faults + 1] = { w = w, a = a, b = b } end return end
        for i, s in ipairs(starts(PLAIN, list, total, a, b, lo, hi)) do
            local m = M[PLAINS[list[i]]]
            lap = lap + 1
            local n = (lap % 2) * 0.003 + 0.001
            if list[i] == 3 then        -- the low panel, stood on its end
                local x, y = at(s - m.seen[3], n)
                put(o, m, x, y, z + H - m.seen[2], across, "wall", { pitch = 90 })
            else
                local x, y = at(s + m.seen[2], n)
                put(o, m, x, y, z - m.seen[3], across, "wall")
            end
        end
    end
    local first, last = -T / 2, len - T / 2
    local from, slack = first, 0
    local head                                          -- the glass that is still without its lintel
    local function lintel()
        if not head then return end
        local m = M.half
        local a, b = head[1], head[2]
        head = nil
        local size = m.seen[2] - m.seen[1]
        local n = max(1, ceil((b - a - 0.01) / size))
        if n == 1 or n * size > b - a then              -- as far as it goes over the concrete beside it, inside the wall
            local over = n * size - (b - a)
            a = max(first, min(a - over / 2, last - n * size))
            b = a + n * size
        end
        for i = 0, n - 1 do
            lap = lap + 1
            local x, y = at(a + i * size + m.seen[2], -(lap % 2) * 0.002)
            put(o, m, x, y, z + H - m.seen[4], across, "wall")
        end
    end
    for _, q in ipairs(openings(w)) do
        plain(from, q.a, from - slack, q.a + q.l)
        local k, x, y = q.k, nil, nil
        if k.model then
            lintel()
            x, y = at(q.s, 0)
            put(o, M[k.model], x, y, z - 0.013, k.mirror and across + 180 or across, "wall", { holes = k.holes, mirror = k.mirror })
            for i, g in ipairs(k.glass or {}) do
                x, y = at(q.s + g[2], (i % 2) * 0.015)
                put(o, M[g[1]], x, y, z + g[3], along, "window")
            end
            if k.door then
                x, y = at(q.s + k.door, 0)
                put(o, M.frame, x, y, z, along, "door")
                x, y = at(q.s + k.door + 0.55, 0.02)       -- left open, folded away from the stairs
                put(o, M.leaf, x, y, z + 0.01, along + 82, "leaf", { shut = along + 180 })
            end
        else
            if q.kind ~= "gap" and q.kind ~= "gate" then
                if head and abs(head[2] - q.a) < 0.05 then head[2] = q.b else lintel() head = { q.a, q.b } end
            else lintel() end
            if q.kind == "bay" then
                x, y = at(q.s - 2.013) put(o, M.bay, x, y, z, along, "window", { holes = k.holes })
                x, y = at(q.s - 1.99, 0.09) put(o, M.bay_l, x, y, z + 0.03, along, "leaf")
                x, y = at(q.s + 1.99, 0.09) put(o, M.bay_r, x, y, z + 0.03, along, "leaf")
            elseif q.kind == "glass" then
                local n = max(1, ceil((q.w - 0.01) / 3))
                for i = 0, n - 1 do
                    x, y = at(n > 1 and q.a + 1.5 + i * (q.w - 3) / (n - 1) or q.s, (i % 2) * 0.015)
                    put(o, M.pane, x, y, z, along, "window")
                end
            elseif q.kind == "gate" then
                x, y = at(q.s, 0.1) put(o, M.roller, x, y, z, along, "gate", { gate = q.i })
            end
        end
        from, slack = q.b, q.r
    end
    plain(from, last, from - slack, last)
    lintel()
end

-- Paint -----------------------------------------------------------------------------------------------------------------
-- A face: { level, x0, y0, x1, y1, colour, alone }, from corner to corner on the line of a wall that has no opening there, the outside
-- on its right. It is covered by the thin painted sheets of the rooms (vcl_windows, SKIN: 4.65 x 2.98 m with a hole), stood on their
-- short side: two for each 2.98 m, the hole of one behind the other. They go 1.7 m below their storey: into the ground, or over the
-- face of the storey under it. alone: that one is not painted, so another way that stops 0.7 m below. Seen in game on 29 Dec 2026: no
-- gap, no flicker. The colour "concrete" puts nothing.
Plan.COLOURS = { "white", "sand", "terracotta", "concrete" }
local SKIN = Windows.SKIN
local function face(o, plan, f)
    local model, colour = M.paint, f[6]
    if colour == "concrete" then return end
    local len, dx, dy = line(f)
    local wide, z, yaw = SKIN.tall * 2, Plan.level(plan, f[1]), deg(atan2(dy, dx)) - 90
    local n = max(1, ceil(len / wide - 0.01))
    local function sheet(s, up, out, pitch)
        local off = T / 2 + 0.012 + f[1] * 0.006 + out * 0.0015
        put(o, model, f[2] + dx * s + dy * off, f[3] + dy * s - dx * off, z + up, yaw, "cladding",
            { pitch = pitch, tint = SKIN.tints[colour] or 0, lift = SKIN.tall, air = true })
    end
    for i = 0, n - 1 do
        local s = n > 1 and wide / 2 + i * (len - wide) / (n - 1) or len / 2
        sheet(s, 1.65, 2 + i % 2, 90)
        if not f[7] then sheet(s, 0.65, i % 2, -90)
        else                                            -- one that stands as it was made: one of its plain ends behind the hole
            local hole = s - 0.141
            local a, b = hole + 1.397, hole - 1.723
            sheet(a + SKIN.half <= len + 0.02 and a or b, 1.977, i % 2, nil)
        end
    end
end

-- Stairs ----------------------------------------------------------------------------------------------------------------
local function stone(o, s, yaw, t, up, deep)
    local r = rad(yaw)
    local fx, fy, rx, ry = -sin(r), cos(r), cos(r), sin(r)
    local m = M.step
    local half = Plan.STEP.wide / 2
    return put(o, m, s[2] + rx * half + fx * t, s[3] + ry * half + fy * t, up - m.hi[1], yaw, "stairs", { roll = -90 })
end
Plan.RUN = (Plan.STEP.risers - 1) * Plan.STEP.tread      -- from the foot to the edge of the floor above
local function stairs(o, plan, s)
    local z, S = Plan.level(plan, s[1]), Plan.STEP
    for i = 1, S.risers - 1 do stone(o, s, s[4], (i - 1) * S.tread, z + i * H / S.risers) end
    local side = s[5] or 0
    if side == 0 then return end
    local r = rad(s[4])
    local fx, fy, rx, ry = -sin(r), cos(r), cos(r), sin(r)
    local off = (side < 0 and -1 or 1) * (S.wide / 2 + 0.04)
    for i = 0, side == 2 and 0 or 1 do                  -- from the third step to where the storey above closes the side
        local t = 0.56 + 1.5 + i * (Plan.RUN - 0.56 - 3)
        put(o, M.pane, s[2] + fx * t + rx * off, s[3] + fy * t + ry * off, z, s[4] + 90, "rail")
    end
end

-- The rest --------------------------------------------------------------------------------------------------------------
local GUARD = { { 2, "guard" }, { 1, "guard_1" }, { 0.5, "guard_05" } }
local function rail(o, plan, r)
    local len, dx, dy = line(r)
    local z, yaw = Plan.level(plan, r[1]) + 0.034, deg(atan2(dy, dx))
    if r[6] and len >= 5.1 then
        local n = ceil((len - 0.02) / 5.11)
        for i = 0, n - 1 do
            local c = 2.555 + (n > 1 and i * (len - 5.11) / (n - 1) or 0)
            put(o, M.long_rail, r[2] + dx * c, r[3] + dy * c, z + 0.37 + i % 2 * 0.003, yaw, "rail")
        end
        return
    end
    local sizes = {}
    for i, g in ipairs(GUARD) do sizes[i] = g[1] end
    local list, total = choose(sizes, len, len)
    if not list then list, total = { 3 }, 0.5 end
    for i, s in ipairs(starts(sizes, list, total, 0, len, 0, max(len, 0.5))) do
        local c = s + sizes[list[i]] / 2
        put(o, M[GUARD[list[i]][2]], r[2] + dx * c, r[3] + dy * c, z, yaw, "rail")
    end
end
local function fence(o, f)
    local kind = Data.FENCES[f[1]]
    if not kind then return end
    local len, dx, dy = line({ 0, f[2], f[3], f[4], f[5] })
    local m = M[kind[1]]
    if kind[4] then
        local s = (len - kind[2]) / 2
        put(o, m, f[2] + dx * s, f[3] + dy * s, 0, deg(atan2(dy, dx)), "gate", { soil = true, slide = kind[4], swing = kind[5] })
        return
    end
    local n = max(1, ceil((len - 0.2) / kind[2]))
    for i = 0, n - 1 do
        local s = n > 1 and i * (len - kind[2]) / (n - 1) or (len - kind[2]) / 2
        s = s - (kind[3] or 0)
        put(o, m, f[2] + dx * s, f[3] + dy * s, 0, deg(atan2(dy, dx)), "fence", { soil = true })
    end
end

-- A basin of low concrete walls one can step over. water: a row of Data.WATERS, the real look, when the game has that model there.
Plan.POOL = { up = 0.33, floor = 0.08, surface = 0.24 }
local EDGES = { PLAIN[1], PLAIN[2] }
local function pool(o, p, water)
    local P = Plan.POOL
    local w, d = water and water[2] or p.w, water and water[3] or p.d
    local x0, x1, y0, y1 = p.x - w / 2, p.x + w / 2, p.y - d / 2, p.y + d / 2
    local lap = 0
    for _, e in ipairs({ { x0, y0, x1, y0 }, { x1, y0, x1, y1 }, { x1, y1, x0, y1 }, { x0, y1, x0, y0 } }) do
        local len, dx, dy = line({ 0, e[1], e[2], e[3], e[4] })
        -- Whole panels: what is too tall is under the ground. The low panel does not lie: two sizes only.
        local list, total = choose(EDGES, len, len)
        if not list then list, total = { 2 }, EDGES[2] end
        for i, c in ipairs(starts(EDGES, list, total, -T / 2, len - T / 2, -T / 2, len - T / 2)) do
            local n = M[PLAINS[list[i]]]
            lap = lap + 1
            put(o, n, e[1] + dx * (c + n.seen[2]), e[2] + dy * (c + n.seen[2]), P.up - n.hi[3] - (lap % 2) * 0.002, deg(atan2(dx, -dy)), "pool", { basin = true })
        end
    end
    if water then
        local first = #o + 1
        lay(o, x0, y0, x1, y1, P.floor, "pool", { 0 })
        for i = first, #o do o[i].basin = true end
        put(o, { model = water[1], lo = { -w / 2, -d / 2, -3 }, hi = { w / 2, d / 2, 0 }, name = "the water of the pool" }, p.x, p.y, P.surface, 0, "water", { lift = 0, air = true, basin = true })
        return
    end
    -- Without it: a teal floor on the ground, and glass over it that stops nobody.
    local K = Windows.SKIN
    for _, c in ipairs(Windows.ceiling(x0 + 0.1, x1 - 0.1, d - 0.2)) do
        put(o, M.teal, c.a, y0 + 0.1 + c.t, P.floor + 0.012 + c.up, c.yaw, "water", { roll = -90, tint = K.tints.blue, lift = K.tall, basin = true })
    end
    local g = M.pane
    local nx, ny = ceil((w - 0.32) / g.hi[3]), ceil((d - 0.32) / 3)
    for i = 0, nx - 1 do for j = 0, ny - 1 do
        local x = x0 + 0.16 + (nx > 1 and i * (w - 0.32 - g.hi[3]) / (nx - 1) or 0)
        local y = y0 + 0.16 + 1.5 + (ny > 1 and j * (d - 0.32 - 3) / (ny - 1) or 0)
        -- laid down: its height goes to the right
        put(o, g, x, y, P.surface + ((i + j) % 2) * 0.004, 90, "water", { pitch = 90, air = true, basin = true })
    end end
end
-- The water for a plan: the first model that goes in its basin and that `valid(model)` accepts ; nil: the glass one.
function Plan.water(plan, valid)
    local p = plan.pool
    for _, w in ipairs(p and Data.WATERS or {}) do
        if w[2] <= p.w + 0.05 and w[3] <= p.d + 0.05 and valid(w[1]) then return w end
    end
    return nil
end

-- What is seen from one place only has a zone (storey) and may go while he is elsewhere (vcl_villa): the furniture of a storey has the number
-- of that storey, its lamps Plan.LAMPS more, the low things of the garden and of the terrace -1. What always stands has none: the house, the
-- fences, the pool, the trees and what is tall in the garden.
Plan.LAMPS = 10
Plan.TALL = 2.6                 -- metres
local function outline(plan)
    local x0, y0, x1, y1 = 1e9, 1e9, -1e9, -1e9
    for _, w in ipairs(plan.walls or {}) do
        if w[1] == 0 then x0, y0, x1, y1 = min(x0, w[2], w[4]), min(y0, w[3], w[5]), max(x1, w[2], w[4]), max(y1, w[3], w[5]) end
    end
    return x0, y0, x1, y1
end
Plan.outline = outline
-- How many of these parts (or pieces) must stand at one time: all that always stands, and the garden or the storey with its lamps that has
-- the most. (As long as there is room the others stand too.)
function Plan.count(parts)
    local n, most, by = 0, 0, {}
    for _, p in ipairs(parts) do
        local k = p.storey
        if k then
            if k >= Plan.LAMPS then k = k - Plan.LAMPS end
            by[k] = (by[k] or 0) + 1
            most = max(most, by[k])
        else n = n + 1 end
    end
    return n + most
end
-- Everything, in the plan's own frame. what: nil for all, or a set of { house, garden, items }.
function Plan.parts(plan, what, faults, water)
    local o = {}
    local function on(k) return not what or what[k] end
    if on("house") then
        local laps = {}
        for _, s in ipairs(plan.slabs) do
            local roof = s[6] == "r"
            laps[s[1]] = laps[s[1]] or { 0 }
            local z = Plan.level(plan, s[1]) + (roof and T or 0)
            if not lay(o, s[2], s[3], s[4], s[5], z, roof and "roof" or "floor", laps[s[1]]) and faults then faults[#faults + 1] = { slab = s } end
        end
        for _, s in ipairs(plan.stairs or {}) do stairs(o, plan, s) end
        for _, w in ipairs(plan.walls) do wall(o, plan, w, faults) end
        for _, r in ipairs(plan.rails or {}) do rail(o, plan, r) end
        for _, f in ipairs(plan.faces or {}) do face(o, plan, f) end
        for _, p in ipairs(plan.posts or {}) do
            local m = M.post
            put(o, m, p[2], p[3], Plan.level(plan, p[1] + 1) - T - m.hi[3] + 0.01, 0, "wall")
        end
    end
    if on("garden") then
        if plan.garage then Ground.drive(o, put, plan, M, T) end
        for _, f in ipairs(plan.fences or {}) do fence(o, f) end
        if plan.pool then pool(o, plan.pool, water) end
    end
    if on("items") then
        local x0, y0, x1, y1 = outline(plan)
        for i, it in ipairs(plan.items or {}) do
            local m = M[it[1]]
            if m then
                local k = it[5] or -1
                local x, y, a = it[2], it[3], rad(it[4] or 0)
                local kind = m.kind or m.glow and "lamp" or "item"
                local home = k > 0 or k == 0 and x > x0 and x < x1 and y > y0 and y < y1
                local storey = kind == "lamp" and k >= 0 and k + Plan.LAMPS or kind == "item" and home and k or (kind == "lamp" or kind == "item") and -1 or nil
                if storey == -1 and (m.base or m.hi[3] > Plan.TALL and not m.mid) then storey = nil end
                local soil = k < 0 and not it[7] or nil
                local bed = soil and m.bed and Ground.bed(m, x, y, it[4] or 0, it[6] or 0) or nil
                if m.mid then x, y = x - m.mid[1] * cos(a) + m.mid[2] * sin(a), y - m.mid[1] * sin(a) - m.mid[2] * cos(a) end
                if m.base then                          -- a tree stands where its trunk is
                    x, y = x - m.base[1] * cos(a) + m.base[2] * sin(a), y - m.base[1] * sin(a) - m.base[2] * cos(a)
                end
                for j = 0, m.also and #m.also or 0 do
                    local n = j == 0 and m or M[m.also[j]]
                    put(o, n, x, y, Plan.level(plan, k) + (it[6] or 0) + (m.up or 0) - (m.sunk or 0) - (m.hung and 0 or m.lo[3]), it[4] or 0, kind,
                        { item = i, storey = storey, pitch = m.pitch, roll = m.roll, tint = m.tint, soil = soil, bed = bed, glow = m.glow, crown = j > 0 or nil })
                end
            end
        end
    end
    return o
end

-- The pieces in the world, as those of vcl_shell and vcl_parking_plan.
function Plan.pieces(plan, frame, what, water)
    local out, c, s = {}, cos(frame.heading), sin(frame.heading)
    for i, p in ipairs(Plan.parts(plan, what, nil, water)) do
        out[i] = { model = p.m.model, x = frame.x + p.x * c - p.y * s, y = frame.y + p.x * s + p.y * c, z = frame.z + p.z, heading = frame.heading + rad(p.yaw),
            pitch = p.pitch and rad(p.pitch) or nil, roll = p.roll and rad(p.roll) or nil, lift = p.lift or -p.m.lo[3], kind = p.kind, must = p.must, tint = p.tint,
            air = p.air, soil = p.soil, basin = p.basin, bed = p.bed, foot = p.bed and Ground.foot(p.bed, frame), shut = p.shut and frame.heading + rad(p.shut) or nil, glow = p.glow, top = p.z, storey = p.storey, slide = p.slide, swing = p.swing }
    end
    return out
end
-- Where the ground is asked for under the pool, in the world. Its basin stands on the highest of these points (Plan.basin):
-- where the lawn is not flat it came through the water (seen in game on 29 Dec 2026).
function Plan.pool_points(plan, frame)
    local out, p = {}, plan.pool
    if not p then return out end
    for i = 0, 4 do for j = 0, 3 do
        local x, y = Plan.at(plan, frame, p.x + (i / 4 - 0.5) * p.w, p.y + (j / 3 - 0.5) * p.d, -1)
        out[#out + 1] = { x, y }
    end end
    return out
end
-- How much higher than drawn it stands. highest: the highest ground under it, above the ground of the plan.
function Plan.basin(highest) return max(0, min(0.8, highest + 0.05 - Plan.POOL.floor)) end
function Plan.at(plan, frame, x, y, k)
    local c, s = cos(frame.heading), sin(frame.heading)
    return frame.x + x * c - y * s, frame.y + x * s + y * c, frame.z + Plan.level(plan, k or -1)
end

-- The garage, as a plan of vcl_parking_plan and its frame: places, gate, drive and corners go to the garage system as they are.
function Plan.garage(plan, frame)
    local g = plan.garage
    if not g then return nil end
    local x, y, z = Plan.at(plan, frame, g.x, g.y, 0)
    local first = g.gates[1]
    return { v = 1, id = plan.id .. "_garage", name = plan.name, kind = "private", level = 1, w = g.w, d = g.d, h = H - T, look = "modern", bays = g.bays, walls = {}, pillars = {},
        gate = { x = first.x, y = 0, yaw = 0, w = first.w, kind = "roller" }, gates = g.gates, drive = g.drive, lift = g.door, kit = g.kit, items = {} },
        { x = x, y = y, z = z, heading = frame.heading }
end
function Plan.spots(plan, frame)
    local g, f = Plan.garage(plan, frame)
    local out = {}
    if not g then return out end
    local c, s = cos(f.heading), sin(f.heading)
    for i, b in ipairs(g.bays) do
        out[i] = { n = b.n, x = f.x + b.x * c - b.y * s, y = f.y + b.x * s + b.y * c, z = f.z, h = f.heading + rad(b.yaw or 0), w = b.w, l = b.l, t = b.t }
    end
    return out
end

-- What is wrong ---------------------------------------------------------------------------------------------------------
Plan.TEXTS = {
    wall_gap = "A stretch of wall is too short for any panel: %.1f m on level %d.",
    slab_small = "A slab is too small for the panels: level %d.",
    outside = "Something stands past the edge of the plot: %s.",
    unreachable = "Nobody can walk to this place: %s.",
    no_way = "Nobody can walk to a floor: level %d.",
    fall = "One can fall from level %d, near %.1f across and %.1f deep.",
    in_wall = "Something stands in a wall: %s.",
    bay_blocked = "Place %d of the garage is not free.",
    way_blocked = "A car cannot drive straight to place %d.",
    many = "Too many pieces: %d, the limit is %d.",
}
Plan.BODY = { r = 0.24, step = 0.33, tall = 1.8, drop = 0.75, cell = 0.25 }

-- The solid boxes of a list of parts: { x0, y0, z0, x1, y1, z1, part }. Yaws are quarters ; anything else takes its round box.
function Plan.boxes(parts)
    local out = {}
    for _, p in ipairs(parts) do
        if not (p.air or p.crown or p.m.hung or p.kind == "leaf" or p.kind == "gate" or p.kind == "door" or p.kind == "lamp" or p.kind == "water" or p.m.flat) then
            local lo, hi = p.m.lo, p.m.hi
            local list = { { lo[1], lo[2], lo[3], hi[1], hi[2], hi[3] } }
            if p.m.base then                            -- the trunk ; nobody touches the crown
                list[1] = { p.m.base[1] - 0.25, p.m.base[2] - 0.25, lo[3], p.m.base[1] + 0.25, p.m.base[2] + 0.25, lo[3] + 2 }
            elseif p.m.seen then list[1] = { lo[1], p.m.seen[1], 0.013, hi[1], p.m.seen[2], p.m.seen[4] } end
            if p.holes then                             -- along the wall: u ; the panel turned round has its y the other way
                local y, a, b = p.m.along == "x", p.m.along == "x" and lo[1] or p.m.seen[1], p.m.along == "x" and hi[1] or p.m.seen[2]
                list = {}
                local from = a
                local function add(q0, q1, z0, z1)
                    if q1 - q0 > 0.01 and z1 - z0 > 0.01 then list[#list + 1] = y and { q0, lo[2], z0, q1, hi[2], z1 } or { lo[1], q0, z0, hi[1], q1, z1 } end
                end
                local top = p.m.seen and p.m.seen[4] or hi[3]
                for _, h in ipairs(p.holes) do
                    add(from, h[1], 0.013, top) add(h[1], h[2], 0.013, h[3]) add(h[1], h[2], h[4], top)
                    from = h[2]
                end
                add(from, b, 0.013, top)
            end
            local q = (p.yaw or 0) / 90
            local quarter = abs(q - floor(q + 0.5)) < 0.02 and floor(q + 0.5) % 4 or nil
            local cp, sp, cr, sr = cos(rad(p.pitch or 0)), sin(rad(p.pitch or 0)), cos(rad(p.roll or 0)), sin(rad(p.roll or 0))
            for _, b in ipairs(list) do
                local x0, y0, z0, x1, y1, z1 = 1e9, 1e9, 1e9, -1e9, -1e9, -1e9
                for i = 0, 7 do
                    local x, y, z = i % 2 == 0 and b[1] or b[4], floor(i / 2) % 2 == 0 and b[2] or b[5], i < 4 and b[3] or b[6]
                    x, z = x * cr + z * sr, -x * sr + z * cr
                    y, z = y * cp - z * sp, y * sp + z * cp
                    if quarter == 1 then x, y = -y, x elseif quarter == 2 then x, y = -x, -y elseif quarter == 3 then x, y = y, -x
                    elseif not quarter then local c, s = cos(rad(p.yaw)), sin(rad(p.yaw)) x, y = x * c - y * s, x * s + y * c end
                    x0, y0, z0, x1, y1, z1 = min(x0, x), min(y0, y), min(z0, z), max(x1, x), max(y1, y), max(z1, z)
                end
                out[#out + 1] = { p.x + x0, p.y + y0, p.z + z0, p.x + x1, p.y + y1, p.z + z1, p }
            end
        end
    end
    return out
end

-- The whole check, in steps (a tick may not take more than 120,000 instructions, and it is shared: a step takes 50,000 at most): c = Plan.checker(plan) ; repeat until c:step()
-- c.ok, c.list = { { code, text }, ... } ; c.count pieces at one time. It walks: from the street, everywhere a person can step.
local Check = {}
Check.__index = Check
local NOTHING = {}          -- (a square with no box in it: asked thousands of times)
local function name_of(p) return p.m.name or p.kind end
function Plan.checker(plan)
    local c = setmetatable({ plan = plan, list = {}, seen = {}, phase = 1, ok = true }, Check)
    local faults = {}
    c.parts = Plan.parts(plan, nil, faults)
    c.count = Plan.count(c.parts)
    for _, f in ipairs(faults) do
        if f.w then c:say("wall_gap", f.b - f.a, f.w[1]) else c:say("slab_small", f.slab[1]) end
    end
    if c.count > Plan.MOST then c:say("many", c.count, Plan.MOST) end
    return c
end
function Check:say(code, ...)
    local text = string.format(Plan.TEXTS[code], ...)
    if self.seen[text] or #self.list >= 24 then return end
    self.seen[text], self.ok = true, false
    self.list[#self.list + 1] = { code = code, text = text }
end
-- The boxes, some parts at a time ; then what is in a wall, some boxes at a time.
function Check:_box(n)
    self.boxes, self.from = self.boxes or {}, self.from or 1
    local some = {}
    for i = self.from, min(#self.parts, self.from + n - 1) do some[#some + 1] = self.parts[i] end
    for _, b in ipairs(Plan.boxes(some)) do self.boxes[#self.boxes + 1] = b end
    self.from = self.from + n
    return self.from > #self.parts
end
function Check:_index()
    local plan = self.plan
    -- What stands past the plot (the drive goes to the street), what stands in a wall.
    local walls = {}
    for _, b in ipairs(self.boxes) do
        local p = b[7]
        if p.kind ~= "drive" and (b[1] < -plan.w / 2 - 0.3 or b[4] > plan.w / 2 + 0.3 or b[2] < -0.3 or b[5] > plan.d + 0.3) then self:say("outside", name_of(p)) end
        if p.kind == "wall" or p.kind == "window" then walls[#walls + 1] = b end
    end
    self.walls, self.next = walls, 1
end
function Check:_in_walls(n)
    local walls, stop = self.walls, min(#self.boxes, self.next + n - 1)
    for i = self.next, stop do
        local b = self.boxes[i]
        if b[7].kind == "item" then
            for _, w in ipairs(walls) do
                local over = min(min(b[4], w[4]) - max(b[1], w[1]), min(b[5], w[5]) - max(b[2], w[2]), min(b[6], w[6]) - max(b[3], w[3]))
                if over > 0.04 then self:say("in_wall", name_of(b[7])) break end
            end
        end
    end
    self.next = stop + 1
    if self.next <= #self.boxes then return false end
    self.grid, self.C, self.next = {}, 2, 1             -- squares of 2 m: the boxes that touch each, grown by a person
    return true
end
function Check:_bucket(n)
    local r, G = Plan.BODY.r, self.C
    local stop = min(#self.boxes, self.next + n)
    for i = self.next, stop do
        local b = self.boxes[i]
        for gx = floor((b[1] - r) / G), floor((b[4] + r) / G) do for gy = floor((b[2] - r) / G), floor((b[5] + r) / G) do
            local key = gx * 1000 + gy
            local cell = self.grid[key]
            if not cell then cell = {} self.grid[key] = cell end
            cell[#cell + 1] = b
        end end
    end
    self.next = stop + 1
    return self.next > #self.boxes
end
-- The highest thing one stands on at x, y, no higher than `top` ; and whether a body fits there.
function Check:_ground(x, y, top)
    local cell, best = self.grid[floor(x / self.C) * 1000 + floor(y / self.C)], 0
    for _, b in ipairs(cell or NOTHING) do
        if b[6] <= top and b[6] > best and x >= b[1] - 0.06 and x <= b[4] + 0.06 and y >= b[2] - 0.06 and y <= b[5] + 0.06 then best = b[6] end
    end
    return best
end
function Check:_fits(x, y, z)
    local B = Plan.BODY
    local z0, z1, r = z + B.step + 0.02, z + B.tall, B.r
    for _, b in ipairs(self.grid[floor(x / self.C) * 1000 + floor(y / self.C)] or NOTHING) do
        if b[3] < z1 and b[6] > z0 and x > b[1] - r and x < b[4] + r and y > b[2] - r and y < b[5] + r then return false end
    end
    return true
end
-- Where the walk has been and where it goes on from, as numbers: a table for each square and for each step was 4 MiB for a large plot, of the
-- 16 VISE gives. been[a][b + 1]: up to six marks in one number, base 200: 3 + the height, by 0.15 m ; 1: one falls there ; 2 is never set (the
-- height under the lowest). A seventh is in more. (One field for each mark was 0.7 MiB, one table for the queue 0.5.)
-- queue, by blocks let go once read: (a + 500) * 1e8 + (b + 500) * 1e5 + the place of the exact height in highs.
local BLOCK, SIX = 512, 200 ^ 5
local function marked(self, v, a, b, mark)
    local rest = v
    while rest > 0 do
        if rest % 200 == mark then return true end
        rest = floor(rest / 200)
    end
    return v >= SIX and self.more[(a * 1000 + b) * 200 + mark] == true
end
local function set(self, row, a, b, mark)
    local v = row[b + 1]
    if v < SIX then row[b + 1] = v * 200 + mark else self.more[(a * 1000 + b) * 200 + mark] = true end
end
function Check:_been(a, b, slot)
    local row = self.been[a]
    local v = row and row[b + 1]
    return v ~= nil and marked(self, v, a, b, slot + 3)
end
function Check:_go(a, b, g)
    local at = self.high_at[g]
    if not at then at = #self.highs + 1 self.highs[at], self.high_at[g] = g, at end
    local block = self.queue[#self.queue]
    if self.last % BLOCK == 0 then block = {} self.queue[#self.queue + 1] = block end
    self.last = self.last + 1
    if not self.first then self.first = { a, b, floor(g / 0.15 + 0.5) } end         -- (where he begins has no mark of its own)
    block[#block + 1] = ((a + 500) * 1000 + b + 500) * 100000 + at
end
function Check:_from(i)
    local n = floor((i - 1) / BLOCK) + 1
    local q = self.queue[n][(i - 1) % BLOCK + 1]
    if i % BLOCK == 0 then self.queue[n] = false end
    local key = floor(q / 100000)
    return floor(key / 1000) - 500, key % 1000 - 500, self.highs[q % 100000]
end
-- One step of the walk, from the height z to the square a, b.
function Check:_to(a, b, z)
    local plan, B = self.plan, Plan.BODY
    local x, y = a * B.cell, b * B.cell
    if x < -plan.w / 2 or x > plan.w / 2 or y < 0 or y > plan.d then return end
    local g = self:_ground(x, y, z + B.step)
    local been = self.been[a]
    if not been then
        local rows = floor(plan.d / B.cell) + 2
        been = table.create and table.create(rows, 0) or {}
        if not been[1] then for k = 1, rows do been[k] = 0 end end
        self.been[a] = been
    end
    local v, mark = been[b + 1], 3 + floor(g / 0.15 + 0.5)
    if g >= z - B.drop then
        if not (v > 0 and marked(self, v, a, b, mark)) and self:_fits(x, y, g) then
            set(self, been, a, b, mark)
            self:_go(a, b, g)
        end
    elseif not (v > 0 and marked(self, v, a, b, 1)) and self:_fits(x, y, z) then       -- nothing under the next step, and nothing in the way
        set(self, been, a, b, 1)
        self:say("fall", floor((z - plan.raise) / H + 0.2), x, y)
    end
end
-- The walk has nowhere left to go: it goes on along the pavement, before the front edge of the plot and no other (nothing of a villa stands
-- further out than 0.3 m), and comes in wherever that edge is open. Only when the arrow is at the front, or the walk came to that edge.
-- One square of the edge at each call ; true at the end.
function Check:_pavement()
    local plan, C = self.plan, Plan.BODY.cell
    if not self.pave then
        local front = floor((plan.entry or { 0, 0.5 })[2] / C + 0.5) <= 4
        for a = floor(-plan.w / 2 / C), floor(plan.w / 2 / C) + 1 do front = front or self:_been(a, 0, 0) end
        self.pave = front and floor(-plan.w / 2 / C) or 1e9
    end
    local a = self.pave
    if a * C > plan.w / 2 then return true end
    self.pave = a + 1
    if self:_fits(a * C, -2 * C, 0) and self:_fits(a * C, -C, 0) then self:_to(a, 0, 0) end
    return false
end
function Check:_walk(n)
    while n > 0 do
        n = n - 1
        if self.head > self.last then
            if self:_pavement() then return true end
        else
            local i, j, z = self:_from(self.head)
            self.head = self.head + 1
            self:_to(i + 1, j, z)
            self:_to(i - 1, j, z)
            self:_to(i, j + 1, z)
            self:_to(i, j - 1, z)
        end
    end
    return false
end
function Check:step()
    if self.phase == 1 then
        if self:_box(14) then self.phase = 1.2 end
    elseif self.phase == 1.2 then
        self:_index()
        self.phase = 1.5
    elseif self.phase == 1.5 then
        if self:_in_walls(12) then self.phase = 2 end
    elseif self.phase == 2 then
        if self:_bucket(60) then
            local e = self.plan.entry or { 0, 0.5 }
            local C = Plan.BODY.cell
            self.queue, self.last, self.head, self.been, self.more, self.highs, self.high_at = {}, 0, 1, {}, {}, {}, {}
            self:_go(floor(e[1] / C + 0.5), floor(e[2] / C + 0.5), 0)
            self.phase = 3
        end
    elseif self.phase == 3 then
        if self:_walk(self.cells or 36) then self.phase = 4 end
    elseif self.phase == 4 then
        local plan, C = self.plan, Plan.BODY.cell
        -- The way in is open to the street: walled in, it would make every room of a closed house look reached.
        local street = false
        for a = floor(-plan.w / 2 / C), floor(plan.w / 2 / C) + 1 do for b = 0, 4 do
            if self:_been(a, b, 0) then street = true end
        end end
        if not street then self:say("unreachable", "the street") end
        self.told = {}
        for _, r in ipairs(plan.rooms or {}) do
            local there = false
            local slot = floor(Plan.level(plan, r[1]) / 0.15 + 0.5)
            for a = -2, 2 do for b = -2, 2 do
                local x, y = floor(r[2] / C + 0.5) + a, floor(r[3] / C + 0.5) + b
                if self:_been(x, y, slot) or self:_been(x, y, slot - 1) or self:_been(x, y, slot + 1) then there = true end
            end end
            if not there then self:say("unreachable", r[4]) self.told[r[1]] = true end
        end
        self:_want()
        self.phase = 4.5
    elseif self.phase == 4.5 then
        if self:_reach() then self.phase = 5 end
    elseif self.phase == 5 then
        self:_cars()
        self.phase, self.done = 6, true
    end
    return self.done == true
end
-- The floors that must be reached on foot, named room or not: a storey that has walls ; a floor something stands on or stairs lead to
-- (Price.used). One where nothing is, the top of a porch or of a garage, is left as it is: nobody is meant to walk there.
function Check:_want()
    local plan, walls, first, marks = self.plan, {}, {}, Price.marks(self.plan)
    self.want, self.at = {}, 1
    for _, w in ipairs(plan.walls or {}) do walls[w[1]] = true end
    for _, s in ipairs(plan.slabs or {}) do
        local k = s[1]
        if k >= 0 and s[6] ~= "r" and not self.told[k] then
            if walls[k] and not first[k] then first[k] = true self.want[#self.want + 1] = { k, -1e9, -1e9, 1e9, 1e9 } end
            if Price.used(marks, s) then self.want[#self.want + 1] = { k, s[2] - 0.5, s[3] - 0.5, s[4] + 0.5, s[5] + 0.5 } end
        end
    end
    for _, w in ipairs(self.want) do w.slot = floor(Plan.level(plan, w[1]) / 0.15 + 0.5) end
end
-- Everywhere the walk came (its marks), some squares at a time: which of them are among it.
function Check:_came(a, b, slot)
    local x, y = a * Plan.BODY.cell, b * Plan.BODY.cell
    for j = #self.want, 1, -1 do
        local w = self.want[j]
        if abs(slot - w.slot) <= 1 and x > w[2] and x < w[4] and y > w[3] and y < w[5] then table.remove(self.want, j) end
    end
end
function Check:_reach()
    local C, plan = Plan.BODY.cell, self.plan
    local left, wide = floor(-plan.w / 2 / C), floor(plan.d / C) + 2
    local last = (floor(plan.w / 2 / C) + 1 - left) * wide
    if self.at == 1 then
        self:_came(self.first[1], self.first[2], self.first[3])
        for key in pairs(self.more) do
            local mark = key % 200
            local b = floor(key / 200) % 1000
            if mark > 1 then self:_came((floor(key / 200) - b) / 1000, b, mark - 3) end
        end
    end
    local stop = min(last, self.at + floor(4000 / max(1, #self.want)))
    for i = self.at, stop do
        if #self.want == 0 then return true end
        local a, b = left + floor((i - 1) / wide), (i - 1) % wide
        local row = self.been[a]
        local v = row and row[b + 1] or 0
        while v > 0 do
            local mark = v % 200
            if mark > 1 then self:_came(a, b, mark - 3) end
            v = floor(v / 200)
        end
    end
    self.at = stop + 1
    if #self.want == 0 then return true end
    if self.at <= last then return false end
    for _, w in ipairs(self.want) do self:say("no_way", w[1]) end
    return true
end
-- Half of a place across and deep, as it is turned.
local function half(b)
    local c, s = abs(cos(rad(b.yaw or 0))), abs(sin(rad(b.yaw or 0)))
    return (b.w * c + b.l * s) / 2, (b.w * s + b.l * c) / 2
end
-- A place is free, on the plot and not over another one, and the way from its door to it: straight, as wide as the car.
function Check:_cars()
    local g, plan = self.plan.garage, self.plan
    if not g then return end
    for i, b in ipairs(g.bays) do
        local gate
        local hx, hy = half(b)
        for _, a in ipairs(g.gates) do if abs(a.x - b.x) + 1.05 <= a.w / 2 and (not gate or abs(a.x - b.x) < abs(gate.x - b.x)) then gate = a end end
        if not gate then self:say("way_blocked", b.n) end
        local function free(x0, x1, y0, y1)
            for _, q in ipairs(self.boxes) do
                if q[4] > x0 and q[1] < x1 and q[5] > y0 and q[2] < y1 and q[6] > plan.raise + 0.12 and q[3] < plan.raise + 2 then return false end
            end
            return true
        end
        local x, y = g.x + b.x, g.y + b.y
        local over = x - hx < -plan.w / 2 - 0.3 or x + hx > plan.w / 2 + 0.3 or y - hy < -0.3 or y + hy > plan.d + 0.3
        for j = 1, i - 1 do
            local q = g.bays[j]
            local qx, qy = half(q)
            if abs(q.x - b.x) < qx + hx - 0.3 and abs(q.y - b.y) < qy + hy - 0.3 then over = true end
        end
        if over or not free(x - hx + 0.05, x + hx - 0.05, y - hy, y + hy) then self:say("bay_blocked", b.n)
        elseif gate and not free(x - 1.05, x + 1.05, 0, y - hy) then self:say("way_blocked", b.n) end
    end
end
function Plan.check(plan)
    local c = Plan.checker(plan)
    c.cells = 1e9
    while not c:step() do end
    return c.ok, c.list, c
end

-- Text ------------------------------------------------------------------------------------------------------------------
-- "VV1|preset|name|" then the sections, each one "=" when it is the preset's own: a villa nobody changed takes some 40 characters.
-- Numbers in centimetres. The home keeps it where it keeps the plan of its shell (no save block of its own).
-- long, wide: metres of walls, guards, fences and paint, square metres of slabs in one plan. More than any villa of 250 pieces has ; without
-- them a text of a hundred letters could ask for thousands of pieces in one tick.
Plan.LIMITS = { text = 4800, rows = 160, long = 2400, wide = 20000, name = 40, open = 12 }
-- The parts of the house itself: no furniture, a text that lists them as such would have walls at the price of a chair.
Plan.BUILT = { panel = 1, square = 1, half = 1, block = 1, slots = 1, windows = 1, door_window = 1, teal = 1, step = 1, guard = 1, guard_05 = 1, guard_1 = 1, long_rail = 1, post = 1,
    pane = 1, bay = 1, bay_l = 1, bay_r = 1, roller = 1, frame = 1, leaf = 1 }
local SECTIONS = { "size", "walls", "slabs", "stairs", "rails", "posts", "fences", "pool", "garage", "items", "rooms" }
-- A twelfth, "faces" (the painted walls), stands at the end only when it is not the preset's own: the texts without it stay good.
local function cm(v) local n = floor(v * 100 + 0.5) return n == 0 and "0" or string.format("%d", n) end
local function check(text)
    local a, b = 1, 0
    for i = 1, #text do a = (a + string.byte(text, i)) % 65521 b = (b + a) % 65521 end
    return string.format("%d", (b % 4096) * 65536 + a)
end
local function rows(list, f)
    local out = {}
    for i, v in ipairs(list or {}) do out[i] = f(v) end
    return table.concat(out, ";")
end
local function nums(...)
    local t = { ... }
    for i, v in ipairs(t) do t[i] = cm(v) end
    return table.concat(t, ",")
end
local WRITE = {
    size = function(p) return nums(p.w, p.d, p.raise, p.entry and p.entry[1] or 0, p.entry and p.entry[2] or 0.5) end,
    walls = function(p) return rows(p.walls, function(w)
        local t = { string.format("%d", w[1]), nums(w[2], w[3], w[4], w[5]) }
        for _, o in ipairs(w[6] or {}) do t[#t + 1] = o[1] .. ":" .. cm(o[2]) .. (o[3] and ":" .. cm(o[3]) or "") end
        return table.concat(t, ",")
    end) end,
    slabs = function(p) return rows(p.slabs, function(s) return string.format("%d,%s,%s", s[1], nums(s[2], s[3], s[4], s[5]), s[6] or "f") end) end,
    stairs = function(p) return rows(p.stairs, function(s) return string.format("%d,%s,%d", s[1], nums(s[2], s[3], s[4]), s[5] or 0) end) end,
    rails = function(p) return rows(p.rails, function(s) return string.format("%d,%s", s[1], nums(s[2], s[3], s[4], s[5])) .. (s[6] and ",1" or "") end) end,
    posts = function(p) return rows(p.posts, function(s) return string.format("%d,%s", s[1], nums(s[2], s[3])) end) end,
    fences = function(p) return rows(p.fences, function(s) return s[1] .. "," .. nums(s[2], s[3], s[4], s[5]) end) end,
    pool = function(p) return p.pool and nums(p.pool.x, p.pool.y, p.pool.w, p.pool.d) or "" end,
    garage = function(p)
        local g = p.garage
        if not g then return "" end
        local t = { "g," .. nums(g.x, g.y, g.w, g.d), "d," .. nums(g.drive.x, g.drive.y, g.drive.yaw), "p," .. nums(g.door.x, g.door.y, g.door.yaw) }
        for _, b in ipairs(g.bays) do t[#t + 1] = string.format("b,%d,%s,%s", b.n, nums(b.x, b.y, b.yaw, b.w, b.l), b.t) end
        for _, a in ipairs(g.gates) do t[#t + 1] = "a," .. nums(a.x, a.w) end
        for _, k in ipairs({ "repair", "paint", "custom" }) do local z = g.kit and g.kit[k] if z then t[#t + 1] = k .. "," .. nums(z.x, z.y, z.yaw) end end
        return table.concat(t, ";")
    end,
    items = function(p) return rows(p.items, function(s) return s[1] .. "," .. nums(s[2], s[3], s[4] or 0) .. string.format(",%d,", s[5] or -1) .. cm(s[6] or 0) .. (s[7] and ",1" or "") end) end,
    faces = function(p) return rows(p.faces, function(s) return string.format("%d,%s,%s", s[1], nums(s[2], s[3], s[4], s[5]), s[6]) .. (s[7] and ",1" or "") end) end,
    rooms = function(p) return rows(p.rooms, function(s) return string.format("%d,%s,%s", s[1], nums(s[2], s[3]), (string.gsub(s[4], "[^%w ]", ""))) end) end,
}
function Plan.encode(plan)
    local base = Plan.get(plan.id)
    local out = { "VV1", plan.id, string.sub(string.gsub(plan.name or "", "[^%w %-_%.]", ""), 1, 40) }
    for _, k in ipairs(SECTIONS) do
        local text = WRITE[k](plan)
        out[#out + 1] = base and WRITE[k](base) == text and "=" or text
    end
    local faces = WRITE.faces(plan)
    if faces ~= (base and WRITE.faces(base) or "") then out[#out + 1] = faces end
    local text = table.concat(out, "|")
    return text .. "|" .. check(text)
end
-- More than one villa can have: see Plan.LIMITS.
local function huge(plan)
    local long, wide = 0, 0
    for _, k in ipairs({ "walls", "rails", "fences", "faces" }) do for _, w in ipairs(plan[k] or {}) do
        long = long + abs(w[4] - w[2]) + abs(w[5] - w[3])
        for _, o in ipairs(k == "walls" and w[6] or {}) do long = long + (o[3] or 0) end
    end end
    for _, s in ipairs(plan.slabs or {}) do wide = wide + abs((s[4] - s[2]) * (s[5] - s[3])) end
    return long > Plan.LIMITS.long or wide > Plan.LIMITS.wide
end
-- The plan of a text, or nil and why: "unreadable", "version" (made by a newer VCL), "too_big".
function Plan.decode(text)
    if type(text) ~= "string" then return nil, "unreadable" end
    if #text > Plan.LIMITS.text then return nil, "too_big" end
    if string.find(text, "[^\32-\126]") then return nil, "unreadable" end
    local version = string.match(text, "^VV(%d+)|")
    if not version then return nil, "unreadable" end
    if version ~= "1" then return nil, "version" end
    local body, sum = string.match(text, "^(.*)|(%d+)$")
    if not body or check(body) ~= sum then return nil, "unreadable" end
    local f = {}
    for part in string.gmatch(body .. "|", "([^|]*)|") do f[#f + 1] = part end
    if #f ~= 3 + #SECTIONS and #f ~= 4 + #SECTIONS or not string.find(f[2], "^[%w_]+$") or #f[2] > 24 then return nil, "unreadable" end
    local base, bad = Plan.get(f[2]), false
    local plan = { v = 1, id = f[2], name = f[3] }
    local function num(s, whole)
        local v = type(s) == "string" and #s <= 7 and string.find(s, "^%-?%d+$") and tonumber(s) or nil
        if not v or v > 36000 or v < -36000 then bad = true return 0 end
        return whole and v or v / 100
    end
    if #f[3] > Plan.LIMITS.name or string.find(f[3], "[^%w %-_%.]") then return nil, "unreadable" end
    local function level(s) local v = num(s, true) if v < -1 or v > 4 then bad = true return 0 end return v end
    local function each(s, get)
        local out = {}
        if s == "" then return out end
        for part in string.gmatch(s .. ";", "([^;]*);") do
            local r = {}
            for v in string.gmatch(part .. ",", "([^,]*),") do r[#r + 1] = v end
            if #out >= Plan.LIMITS.rows then bad = true break end
            out[#out + 1] = get(r)
        end
        return out
    end
    local READ = {
        size = function(s) each(s, function(r)
            plan.w, plan.d, plan.raise, plan.entry = num(r[1]), num(r[2]), num(r[3]), { num(r[4]), num(r[5]) }
            if plan.w < 8 or plan.w > 60 or plan.d < 8 or plan.d > 60 or plan.raise < 0 or plan.raise > 0.32 then bad = true end
        end) if not plan.w then bad = true end end,
        walls = function(s) plan.walls = each(s, function(r)
            local w = { level(r[1]), num(r[2]), num(r[3]), num(r[4]), num(r[5]) }
            for i = 6, #r do
                local k, at, wide = string.match(r[i], "^(%l+):(%-?%d+):?(%d*)$")
                if not k or not KINDS[k] then bad = true else
                    w[6] = w[6] or {}
                    local o = { k, num(at), wide ~= "" and num(wide) or nil }
                    if o[3] and (o[3] <= 0 or o[3] > Plan.LIMITS.open) then bad = true end
                    w[6][#w[6] + 1] = o
                end
            end
            return w
        end) end,
        slabs = function(s) plan.slabs = each(s, function(r)
            if r[6] ~= "f" and r[6] ~= "r" then bad = true end
            return { level(r[1]), num(r[2]), num(r[3]), num(r[4]), num(r[5]), r[6] }
        end) end,
        stairs = function(s) plan.stairs = each(s, function(r) return { level(r[1]), num(r[2]), num(r[3]), num(r[4]), num(r[5], true) } end) end,
        rails = function(s) plan.rails = each(s, function(r) return { level(r[1]), num(r[2]), num(r[3]), num(r[4]), num(r[5]), r[6] == "1" or nil } end) end,
        posts = function(s) plan.posts = each(s, function(r) return { level(r[1]), num(r[2]), num(r[3]) } end) end,
        fences = function(s) plan.fences = each(s, function(r)
            if not Data.FENCES[r[1] or ""] then bad = true end
            return { r[1], num(r[2]), num(r[3]), num(r[4]), num(r[5]) }
        end) end,
        pool = function(s) each(s, function(r)
            plan.pool = { x = num(r[1]), y = num(r[2]), w = num(r[3]), d = num(r[4]) }
            if plan.pool.w < 2 or plan.pool.d < 2 then bad = true end
        end) end,
        garage = function(s)
            if s == "" then return end
            local g, had = { bays = {}, gates = {}, kit = {} }, {}
            each(s, function(r)
                local k = r[1]
                if k == "g" then g.x, g.y, g.w, g.d = num(r[2]), num(r[3]), num(r[4]), num(r[5])
                elseif k == "b" then
                    if not ({ compact = 1, standard = 1, suv = 1, custom = 1, workshop = 1 })[r[8] or ""] then bad = true end
                    g.bays[#g.bays + 1] = { n = num(r[2], true), x = num(r[3]), y = num(r[4]), yaw = num(r[5]), w = num(r[6]), l = num(r[7]), t = r[8] }
                    local b = g.bays[#g.bays]                   -- (a car is known by the number of its place)
                    if b.n < 1 or b.n > 99 or had[b.n] or b.w < 2 or b.w > 6 or b.l < 4 or b.l > 12 then bad = true end
                    had[b.n] = true
                elseif k == "a" then g.gates[#g.gates + 1] = { x = num(r[2]), w = num(r[3]) }
                elseif k == "d" or k == "p" or k == "repair" or k == "paint" or k == "custom" then
                    local z = { x = num(r[2]), y = num(r[3]), yaw = num(r[4]) }
                    if k == "d" then g.drive = z elseif k == "p" then g.door = z else g.kit[k] = z end
                else bad = true end
            end)
            if not (g.x and g.drive and g.door and #g.bays > 0 and #g.gates > 0) then bad = true end
            plan.garage = g
        end,
        items = function(s) plan.items = each(s, function(r)
            if not M[r[1] or ""] or Plan.BUILT[r[1]] then bad = true end
            return { r[1], num(r[2]), num(r[3]), num(r[4]), level(r[5]), num(r[6]), r[7] == "1" or nil }
        end) end,
        faces = function(s) plan.faces = each(s, function(r)
            local known = false
            for _, c in ipairs(Plan.COLOURS) do known = known or c == r[6] end
            if not known then bad = true end
            return { level(r[1]), num(r[2]), num(r[3]), num(r[4]), num(r[5]), r[6], r[7] == "1" or nil }
        end) end,
        rooms = function(s) plan.rooms = each(s, function(r)
            if #(r[4] or "") > Plan.LIMITS.name or string.find(r[4] or "", "[^%w ]") then bad = true end
            return { level(r[1]), num(r[2]), num(r[3]), r[4] or "" }
        end) end,
    }
    for i, k in ipairs(SECTIONS) do
        local s = f[3 + i]
        if s == "=" then
            if not base then return nil, "unreadable" end
            if k == "size" then plan.w, plan.d, plan.raise, plan.entry = base.w, base.d, base.raise, base.entry else plan[k] = base[k] end
        else READ[k](s) end
        if bad then return nil, "unreadable" end
    end
    if f[4 + #SECTIONS] then READ.faces(f[4 + #SECTIONS]) else plan.faces = base and base.faces or {} end
    if bad then return nil, "unreadable" end
    if huge(plan) then return nil, "too_big" end
    return plan
end

function Plan.presets()
    local out = {}
    for i, p in ipairs(Data.PRESETS) do out[i] = p.id end
    return out
end
function Plan.get(id)
    for _, p in ipairs(Data.PRESETS) do if p.id == id then return p end end
    return nil
end
-- What building it is worth, and what the works cost to who paid `worth` already (vcl_villa_price).
function Plan.value(plan) return Price.value(plan, M) end
Plan.works = Price.works
-- The lines a buyer reads.
function Plan.facts(plan)
    local top, area = 0, 0
    for _, s in ipairs(plan.slabs) do if s[6] ~= "r" then top, area = max(top, s[1]), area + (s[4] - s[2]) * (s[5] - s[3]) end end
    local out = { string.format("%d level%s, about %d square metres", top + 1, top == 0 and "" or "s", floor(area / 10 + 0.5) * 10) }
    if plan.garage then out[#out + 1] = #plan.garage.bays == 1 and "Garage for one car" or string.format("Garage for %d cars", #plan.garage.bays) end
    if plan.pool then out[#out + 1] = Plan.POOL_TEXT end
    return out
end

-- What a piece is, by its model (for vcl_villa: who asks has the plans there already).
Plan.BOXES = {}
for _, m in pairs(Data.MODELS) do Plan.BOXES[m.model] = m end

return require("vcl_memory").page("vcl_villa_plan", Plan)
