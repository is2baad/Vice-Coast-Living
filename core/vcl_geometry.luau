-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL geometry: pure maths for VCL Interiors. No game call, so everything here is tested outside the game.
-- Conventions (same as the first room builder, seen in game): metres, z up, headings in RADIANS, a heading of 0
-- looks along +Y and a positive heading turns counter-clockwise seen from above.
-- Common subset of Luau and Lua 5.1.

local G = {}

G.TAU = 2 * math.pi

local function round(v)
    return math.floor(v + 0.5)
end
G.round = round

-- Angle brought back into [0, 2*pi).
function G.norm(a)
    a = a % G.TAU
    if a < 0 then a = a + G.TAU end
    if a >= G.TAU then a = 0 end
    return a
end

-- Smallest signed difference a - b, in (-pi, pi].
function G.delta(a, b)
    local d = (a - b + math.pi) % G.TAU - math.pi
    if d <= -math.pi then d = d + G.TAU end
    return d
end

function G.deg(a) return a * 180 / math.pi end
function G.rad(a) return a * math.pi / 180 end

-- Value snapped to a multiple of step (step <= 0: unchanged).
function G.snap(v, step)
    if not step or step <= 0 then return v end
    return round(v / step) * step
end

-- A frame is the fixed reference of a property: { x, y, z, heading }. Furniture is stored relative to it,
-- so a save never holds world coordinates and a corrected frame moves the whole interior with it.
local function axes(frame)
    local h = frame.heading or 0
    return math.cos(h), math.sin(h)
end

-- World point and heading -> local to the frame.
function G.to_local(frame, x, y, z, heading)
    local c, s = axes(frame)
    local dx, dy = x - frame.x, y - frame.y
    return dx * c + dy * s, -dx * s + dy * c, z - frame.z, G.norm((heading or 0) - (frame.heading or 0))
end

-- Local point and heading -> world.
function G.to_world(frame, lx, ly, lz, heading)
    local c, s = axes(frame)
    return frame.x + lx * c - ly * s, frame.y + lx * s + ly * c, frame.z + lz, G.norm((heading or 0) + (frame.heading or 0))
end

-- Unit vector the camera looks along, from its pitch and yaw in radians (the game's rotation order 2,
-- as used by the camera code that was validated in game).
function G.forward(pitch, yaw)
    local cp = math.cos(pitch)
    return -math.sin(yaw) * cp, math.cos(yaw) * cp, math.sin(pitch)
end

-- Ground directions for a yaw: forward and right, both flat.
function G.flat(yaw)
    local fx, fy = -math.sin(yaw), math.cos(yaw)
    return fx, fy, fy, -fx
end

function G.distance(ax, ay, az, bx, by, bz)
    local dx, dy, dz = ax - bx, ay - by, az - bz
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- A zone is a box that may be turned: { x, y, hx, hy, heading?, zmin, zmax } (centre, half sizes, floor and
-- ceiling in world z). The z range is what tells two stacked apartments apart: XY alone is never enough.
function G.inside(zone, x, y, z, margin)
    margin = margin or 0
    if z < zone.zmin - margin or z > zone.zmax + margin then return false end
    local h = zone.heading or 0
    local c, s = math.cos(h), math.sin(h)
    local dx, dy = x - zone.x, y - zone.y
    local lx, ly = dx * c + dy * s, -dx * s + dy * c
    return math.abs(lx) <= zone.hx + margin and math.abs(ly) <= zone.hy + margin
end

-- How far a point is from a zone (0 inside). Used to pick the nearest zone and to load furniture on approach.
function G.zone_distance(zone, x, y, z)
    local h = zone.heading or 0
    local c, s = math.cos(h), math.sin(h)
    local dx, dy = x - zone.x, y - zone.y
    local lx, ly = dx * c + dy * s, -dx * s + dy * c
    local ox = math.max(0, math.abs(lx) - zone.hx)
    local oy = math.max(0, math.abs(ly) - zone.hy)
    local oz = 0
    if z < zone.zmin then oz = zone.zmin - z elseif z > zone.zmax then oz = z - zone.zmax end
    return math.sqrt(ox * ox + oy * oy + oz * oz)
end

-- The footprint of a model once placed: an oriented box from its bounding box (bb_min, bb_max as {x,y,z}),
-- its origin position and its heading. Returns { x, y, hx, hy, heading, zmin, zmax } (same shape as a zone).
function G.footprint(bb_min, bb_max, x, y, z, heading)
    local cx, cy = (bb_min[1] + bb_max[1]) / 2, (bb_min[2] + bb_max[2]) / 2
    local c, s = math.cos(heading), math.sin(heading)
    return {
        x = x + cx * c - cy * s, y = y + cx * s + cy * c,
        hx = (bb_max[1] - bb_min[1]) / 2, hy = (bb_max[2] - bb_min[2]) / 2,
        heading = heading, zmin = z + bb_min[3], zmax = z + bb_max[3],
    }
end

local function corners(b)
    local c, s = math.cos(b.heading or 0), math.sin(b.heading or 0)
    local out = {}
    for _, k in ipairs({ { 1, 1 }, { -1, 1 }, { -1, -1 }, { 1, -1 } }) do
        local lx, ly = k[1] * b.hx, k[2] * b.hy
        out[#out + 1] = { b.x + lx * c - ly * s, b.y + lx * s + ly * c }
    end
    return out
end
G.corners = corners

local function separated(pa, pb, ax, ay, slack)
    local amin, amax, bmin, bmax = math.huge, -math.huge, math.huge, -math.huge
    for _, p in ipairs(pa) do
        local d = p[1] * ax + p[2] * ay
        if d < amin then amin = d end
        if d > amax then amax = d end
    end
    for _, p in ipairs(pb) do
        local d = p[1] * ax + p[2] * ay
        if d < bmin then bmin = d end
        if d > bmax then bmax = d end
    end
    return amax - slack <= bmin or bmax - slack <= amin
end

-- Do two placed boxes overlap? slack (metres) is how much interpenetration is tolerated (touching is fine).
function G.overlap(a, b, slack)
    slack = slack or 0.02
    if a.zmax - slack <= b.zmin or b.zmax - slack <= a.zmin then return false end
    local pa, pb = corners(a), corners(b)
    for _, box in ipairs({ a, b }) do
        local c, s = math.cos(box.heading or 0), math.sin(box.heading or 0)
        if separated(pa, pb, c, s, slack) or separated(pa, pb, -s, c, slack) then return false end
    end
    return true
end

-- Is the whole footprint inside the zone? (every corner, and the height range crosses the zone's.)
function G.contains(zone, box, margin)
    margin = margin or 0
    if box.zmax < zone.zmin - margin or box.zmin > zone.zmax + margin then return false end
    local mid = (math.max(box.zmin, zone.zmin) + math.min(box.zmax, zone.zmax)) / 2
    for _, p in ipairs(corners(box)) do
        if not G.inside(zone, p[1], p[2], mid, margin) then return false end
    end
    return true
end

-- Where a ray meets a horizontal plane at height z (nil when it points away or runs parallel).
function G.ray_plane(ox, oy, oz, dx, dy, dz, z, max)
    if math.abs(dz) < 1e-6 then return nil end
    local t = (z - oz) / dz
    if t <= 0 or (max and t > max) then return nil end
    return ox + dx * t, oy + dy * t, z, t
end

-- The owned property whose zone holds this point (the nearest zone centre when several do), or nil.
-- Height counts: of two stacked apartments, only the one the player stands in answers.
function G.locate(ids, zones, owned, x, y, z)
    local best, bd = nil, math.huge
    for _, id in ipairs(ids) do
        if owned(id) then
            for _, zone in ipairs(zones(id) or {}) do
                if G.inside(zone, x, y, z) then
                    local d = G.distance(zone.x, zone.y, (zone.zmin + zone.zmax) / 2, x, y, z)
                    if d < bd then best, bd = id, d end
                end
            end
        end
    end
    return best
end

return G
