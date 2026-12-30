-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL placement, the magnet: a piece carried close to a wall goes against it, close to another piece it goes side by side with it or
-- in line with it, and on a table it finds the middle. Pure maths, no game call. Nothing is kept from one look to the next: the place
-- is worked out again from the aim each time, so the piece lets go as soon as the player aims farther away.
-- Everything is measured along the two directions of the home's walls, u and v (the axes of its frame).
-- It runs at every frame while a piece is carried: no table is made here, lists are flat and the answer goes in the caller's table.
-- Common subset of Luau and Lua 5.1. Tested outside the game.

local Snap = {}

Snap.TOUCH = 0.14           -- metres: side against side
Snap.ALIGN = 0.07           -- metres: in line with a piece near it
Snap.WALL = 0.22            -- metres: against a wall
Snap.GAP = 0.02             -- left between a piece and a wall
Snap.NEAR = 1.6             -- a piece farther than this (metres, edge to edge) is not looked at
Snap.SQUARE = 0.06          -- radians: more askew than this, a piece is not lined up
Snap.THROUGH = 0.6          -- metres: a piece this far into a wall is brought back out of it
Snap.FIELDS = 6             -- figures a piece of the flat list: u, v, half u, half v, bottom, top

local abs, floor, max, min, pi = math.abs, math.floor, math.max, math.min, math.pi

-- A placed box (vcl_geometry, footprint) along the axes: u, v, half u, half v ; nil when it stands askew.
function Snap.along(b, base)
    local q = ((b.heading or 0) - base) / (pi / 2)
    local n = floor(q + 0.5)
    if abs(q - n) * pi / 2 > Snap.SQUARE then return nil end
    local c, s = math.cos(base), math.sin(base)
    local u, v = b.x * c + b.y * s, -b.x * s + b.y * c
    if n % 2 == 0 then return u, v, b.hx, b.hy end
    return u, v, b.hy, b.hx
end

-- Adds a box to the flat list `near`.
function Snap.add(near, b, base)
    local u, v, hu, hv = Snap.along(b, base)
    if not u then return false end
    local n = #near
    near[n + 1], near[n + 2], near[n + 3], near[n + 4], near[n + 5], near[n + 6] = u, v, hu, hv, b.zmin, b.zmax
    return true
end

-- One direction. m, e: middle and half size of the piece along it ; g: how far the other piece is across it (under 0: side by side) ;
-- n, h: the other piece ; same: on the same level ; on: the piece stands on it. Returns the shift and how good it is (less is better).
local best_d, best_w, best_at
local function try(d, reach, bonus, at)
    local w = abs(d) / reach + bonus
    if abs(d) <= reach and w < best_w then best_d, best_w, best_at = d, w, at end
end
local function one(m, e, n, h, g, same, on)
    if on then
        try(n - m, Snap.ALIGN, 0, n)
        try(n + h - (m + e), Snap.ALIGN, 0.2, n + h)
        try(n - h - (m - e), Snap.ALIGN, 0.2, n - h)
    elseif same then
        if g < 0.05 then
            try(n + h - (m - e), Snap.TOUCH, -0.3, n + h)
            try(n - h - (m + e), Snap.TOUCH, -0.3, n - h)
        end
        if g > -0.03 then                       -- (beside it, touching or not ; further in, "in line" would be one inside the other)
            try(n - m, Snap.ALIGN, 0.1, n)
            try(n + h - (m + e), Snap.ALIGN, 0, n + h)
            try(n - h - (m - e), Snap.ALIGN, 0, n - h)
        end
    end
end
local function wall(m, e, lo, hi)
    if hi then
        local d = hi - Snap.GAP - (m + e)
        if d <= Snap.WALL and d >= -Snap.THROUGH then try(d, d < 0 and Snap.THROUGH or Snap.WALL, d < 0 and -2 or -0.5, hi) end
    end
    if lo then
        local d = lo + Snap.GAP - (m - e)
        if d >= -Snap.WALL and d <= Snap.THROUGH then try(d, d > 0 and Snap.THROUGH or Snap.WALL, d > 0 and -2 or -0.5, lo) end
    end
end

-- (u, v, hu, hv, zmin, zmax): the piece. near: the flat list. walls: { u0, u1, v0, v1 }, each where a wall stands on that side, or
-- false. Fills out: du, dv (the shift, 0: none) and, for the guide lines, out.u / out.v: where the line stands (nil: none), with the
-- two ends of each: out.u_from, out.u_to (along v), out.v_from, out.v_to (along u).
function Snap.find(u, v, hu, hv, zmin, zmax, near, walls, out)
    out.du, out.dv, out.u, out.v = 0, 0, nil, nil
    for axis = 1, 2 do
        best_d, best_w, best_at = nil, math.huge, nil
        local from, to
        if axis == 2 then u = u + out.du end                    -- the second direction starts from where the first one brought it
        for i = 1, #near, 6 do
            local nu, nv, nhu, nhv, z0, z1 = near[i], near[i + 1], near[i + 2], near[i + 3], near[i + 4], near[i + 5]
            local gu, gv = abs(u - nu) - hu - nhu, abs(v - nv) - hv - nhv
            if gu < Snap.NEAR and gv < Snap.NEAR then
                local same = min(zmax, z1) - max(zmin, z0) > 0.02
                local on = not same and abs(zmin - z1) < 0.04 and abs(u - nu) < nhu and abs(v - nv) < nhv
                local before = best_d
                if axis == 1 then
                    one(u, hu, nu, nhu, gv, same, on)
                    if best_d ~= before then from, to = min(v - hv, nv - nhv), max(v + hv, nv + nhv) end
                else
                    one(v, hv, nv, nhv, gu, same, on)
                    if best_d ~= before then from, to = min(u - hu, nu - nhu), max(u + hu, nu + nhu) end
                end
            end
        end
        if walls then
            local before = best_d
            if axis == 1 then wall(u, hu, walls[1], walls[2]) else wall(v, hv, walls[3], walls[4]) end
            if best_d ~= before then
                if axis == 1 then from, to = v - hv, v + hv else from, to = u - hu, u + hu end
            end
        end
        if best_d then
            if axis == 1 then out.du, out.u, out.u_from, out.u_to = best_d, best_at, from, to
            else out.dv, out.v, out.v_from, out.v_to = best_d, best_at, from, to end
        end
    end
    return out
end

return require("vcl_memory").page("vcl_placement_snap", Snap)
