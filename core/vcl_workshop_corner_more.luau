-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_workshop_corner that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local C = require("vcl_workshop_corner")
local abs, max, min = math.abs, math.max, math.min
local own = require("vcl_workshop_corner")._own
local SEEN = own.SEEN
local Page = {}

-- The box, square to the walls, round a turned rectangle. fx, fy: where its length looks.
function Page.around(x, y, fx, fy, w, l)
    local hx, hy = (abs(fy) * w + abs(fx) * l) / 2, (abs(fx) * w + abs(fy) * l) / 2
    return { x - hx, y - hy, x + hx, y + hy }
end
local WALLS = { "front", "right", "back", "left" }
local YAW = { front = 0, right = 90, back = 180, left = 270 }
local function point(p, wall, s)
    if wall == "front" then return s - p.w / 2, 0 elseif wall == "right" then return p.w / 2, s elseif wall == "back" then return p.w / 2 - s, p.d end
    return -p.w / 2, p.d - s
end
-- The best place for a thing w wide and d deep: { x, y, yaw } on the wall, or nil.
local function best(plan, taken, bay, w, d)
    local at, cost = nil, C.FAR * C.FAR
    for _, wall in ipairs(WALLS) do
        local long, shut = (wall == "front" or wall == "back") and plan.w or plan.d, {}
        for _, q in ipairs(taken) do
            local a, b, near, far = SEEN[wall](plan, q)
            if near < d + 0.04 + C.GAP and far > 0 then shut[#shut + 1] = { a - C.GAP, b + C.GAP } end
        end
        table.sort(shut, function(p, q) return p[1] < q[1] end)
        shut[#shut + 1] = { long - C.CORNER, long }
        local want = (SEEN[wall](plan, { bay.x, bay.y, bay.x, bay.y }))
        local from = C.CORNER
        for _, q in ipairs(shut) do
            if q[1] - from >= w then
                local s = min(max(want, from + w / 2), q[1] - w / 2)
                local x, y = point(plan, wall, s)
                local far = (x - bay.x) ^ 2 + (y - bay.y) ^ 2
                if far < cost - 1e-6 then at, cost = { x = x, y = y, yaw = YAW[wall] }, far end
            end
            from = max(from, q[2])
        end
    end
    return at
end
-- The corners of a plan: { { n, units = { { key, x, y, yaw, w, d }, ... }, lamps = { { x, y, yaw }, ... } }, ... }, one for each workshop bay.
-- kinds: the things, the first ones first ({ key, w, d }) ; dir(yaw) -> x, y ; taken: boxes on the floor beside the places ; high: under the ceiling.
function Page.find(plan, kinds, dir, taken, high)
    local out, floor = {}, {}
    for i, q in ipairs(taken) do floor[i] = q end
    for _, b in ipairs(plan.bays or {}) do
        local fx, fy = dir(b.yaw)
        floor[#floor + 1] = C.around(b.x, b.y, fx, fy, b.w + 2 * C.SIDE, b.l + 2 * C.TAIL)
    end
    for _, b in ipairs(plan.bays or {}) do
        if b.t == "workshop" and #out < C.BAYS then
            local one, fx, fy = { n = b.n, bay = b, units = {}, lamps = {} }, dir(b.yaw)
            for _, k in ipairs(kinds) do
                local at = best(plan, floor, b, k.w, k.d)
                if at then
                    at.key, at.does, at.w, at.d = k.key, k.does, k.w, k.d
                    one.units[#one.units + 1] = at
                    local ux, uy = dir(at.yaw)
                    floor[#floor + 1] = C.around(at.x + ux * (k.d + 0.04) / 2, at.y + uy * (k.d + 0.04) / 2, ux, uy, k.w, k.d + 0.04)
                end
            end
            for side = -1, 1, 2 do
                for _, off in ipairs(C.ASIDE) do
                    local x, y, free = b.x + fy * off * side, b.y - fx * off * side, true
                    local q = C.around(x, y, fx, fy, C.LAMP.w, C.LAMP.l)
                    if q[1] < -plan.w / 2 or q[3] > plan.w / 2 or q[2] < 0 or q[4] > plan.d then free = false end
                    for _, h in ipairs(high) do if q[1] < h[3] and q[3] > h[1] and q[2] < h[4] and q[4] > h[2] then free = false end end
                    if free then one.lamps[#one.lamps + 1] = { x = x, y = y, yaw = b.yaw } break end
                end
            end
            out[#out + 1] = one
        end
    end
    return out
end

return require("vcl_memory").page("vcl_workshop_corner_more", Page)
