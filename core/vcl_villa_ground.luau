-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL villa ground: what lies on the real ground and is walked or driven on: the drive of the garage, the paved squares, the path stones.
-- [IG] lab D1, 30 Dec 2026: the concrete panels of the house, lying, look like real concrete ; 31 cm thick, their underside never shows.
-- Pieces that touch share one plane: the one that fits the ground under them best, raised until its top is RISE over the highest bump, never
-- more than MOST over the plane. Here: where the pieces are on flat ground (what the Studio draws, js/villa-rules.js), and the sums for the
-- real one ; vcl_villa asks the game for the heights. Pure computation, no game call. Common subset of Luau and Lua 5.1.

local Ground = {}
Ground.RISE, Ground.TOP, Ground.MOST = 0.03, 0.04, 0.12        -- metres: over the highest bump ; over flat ground ; over the plane at most
Ground.WIDE, Ground.DEEP, Ground.SMALL = 7.946, 3.979, 4.156    -- the clean part of the two panels
Ground.AHEAD = 9.95             -- metres from the garage doors to the end of the drive, past the edge of the street
Ground.APART = 1.4              -- metres between two points asked for, at most
Ground.LOT = 24                 -- pieces that share one plane, at most
Ground.THING = { 0.45, 0.25 }   -- metres: farther from the middle height, then from the plane: a planter, a car, a fence, not the ground
Ground.SLOPE = 0.15
Ground.LEAN = 0.006             -- how much a drive leans to the side at most: its ramp takes half of it, so no joint of theirs is 2 cm high

local sin, cos, rad, deg, sqrt, abs, min, max, ceil, floor = math.sin, math.cos, math.rad, math.deg, math.sqrt, math.abs, math.min, math.max, math.ceil, math.floor
local atan2 = math.atan2

-- Turns, as the game makes them: the roll about y, then the pitch about x, then the heading.
-- A model m lying with its top at x, y, top, turned by yaw (degrees), on a slope: a, d = metres it rises for a metre across, for a metre deep.
-- A panel lies on its side (roll -90). Returns x, y, z of its origin, then yaw, pitch, roll in degrees.
function Ground.lying(m, yaw, x, y, top, a, d)
    local c, s = cos(rad(yaw)), sin(rad(yaw))
    local B, mx, my, mz
    if m.seen then
        B = { { 0, -s, -c }, { 0, c, -s }, { 1, 0, 0 } }
        mx, my, mz = m.proud or m.hi[1], (m.seen[1] + m.seen[2]) / 2, (m.seen[3] + m.seen[4]) / 2
    else
        B = { { c, -s, 0 }, { s, c, 0 }, { 0, 0, 1 } }
        mx, my, mz = (m.lo[1] + m.hi[1]) / 2, (m.lo[2] + m.hi[2]) / 2, m.hi[3]
    end
    local l = sqrt(1 + a * a + d * d)
    local nx, ny, nz = -a / l, -d / l, 1 / l
    local k = 1 / (1 + nz)
    local S = { { 1 - nx * nx * k, -nx * ny * k, nx }, { -nx * ny * k, 1 - ny * ny * k, ny }, { -nx, -ny, nz } }
    local R = {}
    for i = 1, 3 do
        R[i] = {}
        for j = 1, 3 do R[i][j] = S[i][1] * B[1][j] + S[i][2] * B[2][j] + S[i][3] * B[3][j] end
    end
    return x - (R[1][1] * mx + R[1][2] * my + R[1][3] * mz), y - (R[2][1] * mx + R[2][2] * my + R[2][3] * mz), top - (R[3][1] * mx + R[3][2] * my + R[3][3] * mz),
        deg(atan2(-R[1][2], R[2][2])), deg(atan2(R[3][2], sqrt(R[1][2] ^ 2 + R[2][2] ^ 2))), deg(atan2(-R[3][1], R[3][3]))
end

-- The drive --------------------------------------------------------------------------------------------------------------
-- Before the doors a ramp as wide as they are together, from the floor of the garage down to the ground, then one strip for each door, to the
-- street, its first metres under the ramp. Doors near each other share a ramp of two or more panels. Never more than two pieces a door.
-- The ramp begins where the garage does on the side of the front door, and keeps off what is there. Returns the runs:
-- { { y, raise, ramps = { { x, w, m } }, strips = { x } } }.
function Ground.runs(plan, M, thick)
    local g, out = plan.garage, {}
    local doors = {}
    for i, a in ipairs(g.gates or {}) do doors[i] = { g.x + a.x, (a.w or 5.01) / 2 } end
    table.sort(doors, function(p, q) return p[1] < q[1] end)
    local run
    for _, q in ipairs(doors) do
        local a, b = q[1] - q[2], q[1] + q[2]
        if run and a < run.to + 0.5 then
            if b > run.to then
                local w = b - run.to <= Ground.SMALL and Ground.SMALL or Ground.WIDE
                run.ramps[#run.ramps + 1] = { x = run.to + w / 2, w = w, m = w == Ground.WIDE and M.panel or M.square }
                run.to = run.to + w
            end
        else
            run = { y = g.y - thick / 2, raise = plan.raise, from = a, to = a + Ground.WIDE, ramps = { { x = a + Ground.WIDE / 2, w = Ground.WIDE, m = M.panel } }, strips = {} }
            out[#out + 1] = run
        end
        run.last = max(run.last or b, b)
        run.strips[#run.strips + 1] = q[1]
    end
    local right = (plan.entry and plan.entry[1] or 0) > g.x
    for i, r in ipairs(out) do
        -- What it has more than the doors: to the side away from the front door, as far as the garage and the plot go.
        local free = max(0, r.to - r.last)
        local by = right and min(0, max(-free, g.x + (g.w or 0) / 2 - r.to)) or max(-free, min(0, g.x - (g.w or 0) / 2 - r.from))
        if #out == 1 then by = max(-free, min(by, plan.w / 2 - r.to)) end
        if #out > 1 then by = 0 else by = max(by, min(0, -plan.w / 2 - r.from)) end
        for _, q in ipairs(r.ramps) do q.x = q.x + by end
        r.n = i
    end
    return out
end
function Ground.drive(o, put, plan, M, thick)
    local top, D = Ground.TOP, Ground.DEEP
    for _, r in ipairs(Ground.runs(plan, M, thick)) do
        for i, q in ipairs(r.ramps) do
            local x, y, z, yaw, pitch, roll = Ground.lying(q.m, 270, q.x, r.y - D / 2, (r.raise + top) / 2 - 0.003 - i % 2 * 0.0015, 0, (r.raise - top) / D)
            put(o, q.m, x, y, z, yaw, "drive", { pitch = pitch, roll = roll, bed = { run = r, ramp = i, x = q.x, y = r.y - D / 2, w = q.w, d = D, yaw = 270 } })
        end
        for i, at in ipairs(r.strips) do
            local lap = 0.006 + i % 2 * 0.0015
            local d = r.y - Ground.AHEAD + Ground.WIDE / 2
            local x, y, z, yaw, pitch, roll = Ground.lying(M.panel, 0, at, d, top - lap, 0, 0)
            put(o, M.panel, x, y, z, yaw, "drive", { pitch = pitch, roll = roll, bed = { run = r, x = at, y = d, w = D, d = Ground.WIDE, yaw = 0, lap = lap } })
        end
    end
end
-- The bed of a thing of the plan that lies on the ground (Data.MODELS, bed): x, y its middle, as drawn.
function Ground.bed(m, x, y, yaw, up)
    local w, d
    if m.seen then w, d = m.seen[4] - m.seen[3], m.seen[2] - m.seen[1] else w, d = m.hi[1] - m.lo[1], m.hi[2] - m.lo[2] end
    return { kind = m.bed, x = x, y = y, w = w, d = d, yaw = yaw, up = up }
end

-- The ground it takes, in the world, as a frame with half its size: who stands there, and which car.
function Ground.foot(bed, frame)
    local c, s = cos(frame.heading), sin(frame.heading)
    return { x = frame.x + bed.x * c - bed.y * s, y = frame.y + bed.x * s + bed.y * c, z = frame.z, heading = frame.heading + rad(bed.run and 0 or bed.yaw), hx = bed.w / 2, hy = bed.d / 2 }
end

-- The real ground ----------------------------------------------------------------------------------------------------------
-- How far two rectangles are from touching: true when they touch, 10 cm apart or less.
local function touch(p, q)
    local dx, dy = q.x - p.x, q.y - p.y
    local far = (p.w + p.d + q.w + q.d) / 2 + 0.1
    if abs(dx) > far or abs(dy) > far then return false end
    for i = 1, 4 do
        local a = rad((i < 3 and p.yaw or q.yaw) + (i % 2) * 90)
        local c, s = cos(a), sin(a)
        local function half(r)
            local t = a - rad(r.yaw)
            return abs(cos(t)) * r.w / 2 + abs(sin(t)) * r.d / 2
        end
        if abs(dx * c + dy * s) > half(p) + half(q) + 0.1 then return false end
    end
    return true
end
-- What shares one plane with this piece, and the points of the ground to ask for: a job, kept in the bed of each of them.
-- list: the pieces among which its neighbours are.
function Ground.job(bed, list)
    if bed.job then return bed.job end
    local job = { beds = { bed }, points = {}, heights = {}, run = bed.run, asked = 0 }
    bed.job = job
    if bed.kind == "paving" or bed.run then
        local i = 1
        while i <= #job.beds do
            for _, it in ipairs(list) do
                local b = it.bed
                if b and not b.job and (#job.beds < Ground.LOT or b.run) and b.run == bed.run and b.kind == bed.kind and (b.run or touch(job.beds[i], b)) then
                    b.job = job
                    job.beds[#job.beds + 1] = b
                end
            end
            i = bed.run and #job.beds + 1 or i + 1
        end
    end
    for _, b in ipairs(job.beds) do
        local n, k = max(2, ceil(b.w / Ground.APART)), max(2, ceil(b.d / Ground.APART))
        local c, s = cos(rad(b.yaw)), sin(rad(b.yaw))
        if b.run then c, s = 1, 0 end                   -- (the pieces of a drive say their size as the plan sees it)
        for u = 0, n do for v = 0, k do
            local x, y = (u / n - 0.5) * b.w, (v / k - 0.5) * b.d
            job.points[#job.points + 1] = { b.x + x * c - y * s, b.y + x * s + y * c, b.ramp ~= nil }
        end end
    end
    return job
end
-- The plane that fits them best: its height at x, y, how it rises across and deep. lean: it rises that much across at most.
local function fit(list, lean)
    local n, x, y, z = #list, 0, 0, 0
    for _, p in ipairs(list) do x, y, z = x + p[1], y + p[2], z + p[3] end
    x, y, z = x / n, y / n, z / n
    local xx, yy, xy, xz, yz = 0, 0, 0, 0, 0
    for _, p in ipairs(list) do
        local a, d, h = p[1] - x, p[2] - y, p[3] - z
        xx, yy, xy, xz, yz = xx + a * a, yy + d * d, xy + a * d, xz + a * h, yz + d * h
    end
    local a, d = 0, 0
    local det = xx * yy - xy * xy
    if det > 0.01 then a, d = (xz * yy - yz * xy) / det, (yz * xx - xz * xy) / det end
    if lean and abs(a) > lean then
        a = a > 0 and lean or -lean
        d = yy > 0.01 and (yz - a * xy) / yy or 0
    end
    local S = Ground.SLOPE
    return { x = x, y = y, z = z, a = max(-S, min(S, a)), d = max(-S, min(S, d)) }
end
local function over(P, x, y) return P.z + P.a * (x - P.x) + P.d * (y - P.y) end
-- job.heights: for each point its height over the ground of the plan, or false. Gives job.plane, its z already raised ; nil: too few answered.
function Ground.plane(job)
    local all, list = {}, {}
    for i, p in ipairs(job.points) do
        local h = job.heights[i]
        if h then all[#all + 1] = { p[1], p[2], h, p[3] } end
    end
    if #all < #job.points * 0.6 then return nil end
    local sorted = {}
    for i, p in ipairs(all) do sorted[i] = p[3] end
    table.sort(sorted)
    local mid = sorted[ceil(#sorted / 2)]
    local run = job.run
    for _, p in ipairs(all) do if abs(p[3] - mid) <= Ground.THING[1] and not (run and p[4]) then list[#list + 1] = p end end
    if #list < 3 then return nil end
    local P = fit(list, run and Ground.LEAN)
    local kept = {}
    for _, p in ipairs(list) do if abs(p[3] - over(P, p[1], p[2])) <= Ground.THING[2] then kept[#kept + 1] = p end end
    if #kept >= 3 and #kept < #list then P = fit(kept, run and Ground.LEAN) end
    local up = Ground.TOP
    for _, p in ipairs(kept) do up = max(up, p[3] - over(P, p[1], p[2]) + Ground.RISE) end
    if run then                                         -- the ground under the ramp must not come through it either
        local foot = run.y - Ground.DEEP
        for _, p in ipairs(all) do
            local s = (run.y - p[2]) / Ground.DEEP
            if p[4] and s > 0.3 and abs(p[3] - mid) <= Ground.THING[1] and p[3] < run.raise + 0.1 then
                up = max(up, (p[3] + Ground.RISE - run.raise * (1 - s)) / s - over(P, p[1], foot))
            end
        end
    end
    P.up = min(up, Ground.MOST)
    P.z = P.z + P.up
    job.plane = P
    return P
end
-- Where one piece lies then: x, y, z in the plan, yaw, pitch, roll in degrees. m: its model ; n: a number of its own (two faces at one
-- height would flicker).
function Ground.place(bed, m, P, n)
    local r, lap = bed.run, (n or 0) % 3 * 0.0015
    if bed.ramp then
        local foot = over(P, bed.x, r.y - Ground.DEEP)
        return Ground.lying(m, bed.yaw, bed.x, bed.y, (r.raise + foot) / 2 - 0.003 - bed.ramp % 2 * 0.0015, P.a / 2, (r.raise - foot) / Ground.DEEP)
    end
    return Ground.lying(m, bed.yaw, bed.x, bed.y, over(P, bed.x, bed.y) + (bed.up or 0) - (bed.lap or lap), P.a, P.d)
end
return Ground
