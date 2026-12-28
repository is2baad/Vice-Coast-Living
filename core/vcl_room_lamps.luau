-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Where the ceiling lamps of a home hang once it has partitions: every room gets its own light, and no lamp goes
-- through a wall. Pure computation, no game call. Common subset of Luau and Lua 5.1. Tested outside the game.
--
-- The floor is cut in square cells. Cells under a partition are walls (its openings count as closed: a doorway parts
-- two rooms), the others are gathered into rooms, and each room gets about one lamp for 13 m2 where there is space
-- around it. At most CELLS cells, so that it fits in one tick whatever the size of the home.

local L = {}

L.CELLS = 900
L.CELL = 0.3            -- metres, at least
L.SPACE = 0.75          -- a chandelier wants this much around its rod (it is 1.2 m wide)
L.SMALL = 0.62          -- with less than this, a small lamp instead
L.AREA = 13             -- square metres for one lamp
L.LEAST = 1.0           -- a room smaller than this gets none (a cupboard, a gap between two walls)
L.MOST = 24

-- walls: { x1, y1, x2, y2 } in the frame of the home (x from the middle of the front wall, y into the room).
-- The rooms of a home: { { cells = { k, ... }, id, area, x0, x1, y0, y1 (cells), }, ... } and the grid they are cut in:
-- { nx, ny, cx, cy, free = steps to the nearest wall per cell, of = room of a cell }. Without partitions: one room.
function L.rooms(w, d, walls)
    walls = type(walls) == "table" and walls or {}
    local cell = math.max(L.CELL, math.sqrt(w * d / L.CELLS))
    local nx, ny = math.max(1, math.floor(w / cell)), math.max(1, math.floor(d / cell))
    local cx, cy = w / nx, d / ny
    local free = {}         -- [k] = steps to the nearest wall; 0 = a wall
    local queue, head = {}, 1
    for _, p in ipairs(walls) do
        local dx, dy = p.x2 - p.x1, p.y2 - p.y1
        local steps = math.max(1, math.ceil(math.sqrt(dx * dx + dy * dy) / (math.min(cx, cy) * 0.5)))
        for s = 0, steps do
            local i = math.floor((p.x1 + dx * s / steps + w / 2) / cx)
            local j = math.floor((p.y1 + dy * s / steps) / cy)
            if i >= 0 and i < nx and j >= 0 and j < ny then
                local k = j * nx + i
                if free[k] == nil then
                    free[k] = 0
                    queue[#queue + 1] = k
                end
            end
        end
    end
    -- The outer walls stand outside the first cells: those are one step away from them already.
    local edge = {}
    for i = 0, nx - 1 do edge[#edge + 1] = i edge[#edge + 1] = (ny - 1) * nx + i end
    for j = 0, ny - 1 do edge[#edge + 1] = j * nx edge[#edge + 1] = j * nx + nx - 1 end
    local e = 1
    while queue[head] or edge[e] do
        if edge[e] and (not queue[head] or free[queue[head]] >= 1) then
            if free[edge[e]] == nil then
                free[edge[e]] = 1
                queue[#queue + 1] = edge[e]
            end
            e = e + 1
        else
            local k = queue[head]
            head = head + 1
            local i, f = k % nx, free[k] + 1
            if i > 0 and free[k - 1] == nil then free[k - 1] = f queue[#queue + 1] = k - 1 end
            if i < nx - 1 and free[k + 1] == nil then free[k + 1] = f queue[#queue + 1] = k + 1 end
            if k >= nx and free[k - nx] == nil then free[k - nx] = f queue[#queue + 1] = k - nx end
            if k < nx * (ny - 1) and free[k + nx] == nil then free[k + nx] = f queue[#queue + 1] = k + nx end
        end
    end
    local rooms, of = {}, {}
    for start = 0, nx * ny - 1 do
        if free[start] ~= 0 and not of[start] then
            local n = #rooms + 1
            local room, at = { start }, 1
            of[start] = n
            local x0, x1, y0, y1 = nx, 0, ny, 0
            while room[at] do
                local k = room[at]
                at = at + 1
                local i = k % nx
                local j = (k - i) / nx
                if i < x0 then x0 = i end
                if i > x1 then x1 = i end
                if j < y0 then y0 = j end
                if j > y1 then y1 = j end
                if i > 0 and not of[k - 1] and free[k - 1] ~= 0 then of[k - 1] = n room[#room + 1] = k - 1 end
                if i < nx - 1 and not of[k + 1] and free[k + 1] ~= 0 then of[k + 1] = n room[#room + 1] = k + 1 end
                if k >= nx and not of[k - nx] and free[k - nx] ~= 0 then of[k - nx] = n room[#room + 1] = k - nx end
                if k < nx * (ny - 1) and not of[k + nx] and free[k + nx] ~= 0 then of[k + nx] = n room[#room + 1] = k + nx end
            end
            rooms[n] = { id = start, cells = room, area = #room * cx * cy, x0 = x0, x1 = x1, y0 = y0, y1 = y1 }
        end
    end
    return rooms, { nx = nx, ny = ny, cx = cx, cy = cy, w = w, d = d, free = free, of = of, step = math.min(cx, cy) }
end

-- The place of a room nearest to (px, py), both from the corner of the grid, that leaves `space` around it if it can.
-- Returns x, y in the frame of the home and the room there is around it.
function L.near(room, g, px, py, space)
    local best, cost
    local nx, ny, cx, cy, free, of, step = g.nx, g.ny, g.cx, g.cy, g.free, g.of, g.step
    local n, need = of[room.id], space + step * 0.5
    local function try(i, j)
        if i < 0 or i >= nx or j < 0 or j >= ny then return end
        local k = j * nx + i
        if of[k] ~= n then return end
        local ex, ey = (i + 0.5) * cx - px, (j + 0.5) * cy - py
        local lack = need - free[k] * step
        local c = ex * ex + ey * ey + (lack > 0 and lack * lack * 40 or 0)
        if not cost or c < cost - 1e-9 or c <= cost + 1e-9 and k < best then best, cost = k, c end
    end
    -- Rings round the wanted place, until the next one is farther than the best place is bad.
    local i0, j0 = math.max(0, math.min(nx - 1, math.floor(px / cx))), math.max(0, math.min(ny - 1, math.floor(py / cy)))
    try(i0, j0)
    for r = 1, math.max(nx, ny) do
        if cost and ((r - 1) * step) ^ 2 > cost then break end
        for q = -r, r do
            try(i0 + q, j0 - r)
            try(i0 + q, j0 + r)
            if q > -r and q < r then
                try(i0 - r, j0 + q)
                try(i0 + r, j0 + q)
            end
        end
    end
    local i = best % g.nx
    return (i + 0.5) * g.cx - g.w / 2, ((best - i) / g.nx + 0.5) * g.cy, (g.free[best] - 0.5) * g.step
end

-- An even grid of n points over the box of a room, from the corner of the grid: { { px, py }, ... }.
function L.even(room, g, n)
    local bw, bh = (room.x1 - room.x0 + 1) * g.cx, (room.y1 - room.y0 + 1) * g.cy
    local across = math.min(n, math.max(1, math.floor(math.sqrt(n * bw / bh) + 0.5)))
    local deep = math.max(1, math.floor(n / across + 0.5))
    local out = {}
    for a = 1, across do
        for b = 1, deep do
            out[#out + 1] = { room.x0 * g.cx + (a - 0.5) * bw / across, room.y0 * g.cy + (b - 0.5) * bh / deep }
        end
    end
    return out
end

-- Returns a list of { x, y, small }, or nil when there is no partition (the even grid of vcl_shell is right).
function L.place(w, d, walls)
    if type(walls) ~= "table" or #walls == 0 then return nil end
    local rooms, g = L.rooms(w, d, walls)
    local out = {}
    for _, room in ipairs(rooms) do
        if room.area >= L.LEAST then
            for _, p in ipairs(L.even(room, g, math.max(1, math.floor(room.area / L.AREA + 0.5)))) do
                local x, y, around = L.near(room, g, p[1], p[2], L.SPACE)
                local alone = true
                for _, o in ipairs(out) do
                    if (o[1] - x) ^ 2 + (o[2] - y) ^ 2 < 1.8 * 1.8 and o.room == room.id then alone = false end
                end
                if alone and #out < L.MOST then out[#out + 1] = { x, y, small = around < L.SMALL, room = room.id } end
            end
        end
    end
    return out
end

return L
