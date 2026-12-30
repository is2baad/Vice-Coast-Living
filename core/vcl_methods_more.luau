-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_methods that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local M = require("vcl_methods")
local Page = {}

-- What to tell somebody who looks at an address (its id), or nil.
function Page.warning(id)
    if type(id) == "string" and string.find(M.SHOPS, " " .. id .. " ", 1, true) then return M.CAREFUL end
    return nil
end
local function num(v) return type(v) == "number" and v == v and v > -math.huge and v < math.huge end
-- How a property of the catalog is made.
function Page.of_definition(def)
    if type(def) ~= "table" then return M.UNSUPPORTED end
    if type(def.remote) == "table" then return def.remote.place == "site" and M.STANDALONE or M.REMOTE end
    if type(def.shell) == "table" then return M.PHYSICAL end       -- (Capri Villa has a building name too, and no shell)
    return M.NATIVE
end
function Page.spot(b, n)
    if type(b) ~= "table" or type(b.doors) ~= "table" then return nil end
    local d = b.doors[n or 1]
    if type(d) ~= "table" or not (num(d.x) and num(d.y)) then return nil end
    local ux, uy, z, back = d.ux, d.uy, d.z, M.BEFORE
    if not num(ux) then
        if type(b.axis) ~= "table" then return nil end
        ux, uy, z, back = b.axis.ux, b.axis.uy, b.floor, num(b.back) and b.back or M.BACK
    end
    if not (num(ux) and num(uy) and num(z)) then return nil end
    local len = math.sqrt(ux * ux + uy * uy)
    if len < 1e-6 then return nil end
    ux, uy = ux / len, uy / len
    -- Headings as the game gives them: forward = (-sin h, cos h).
    return { x = d.x - ux * back, y = d.y - uy * back, z = z + 1, heading = math.atan2(-ux, uy) }
end
function Page.nearest(list, x, y, z, reach)
    reach = reach or M.NEAR
    local best, best_n, best_d = nil, nil, reach
    local wide = (reach + M.SPREAD) ^ 2
    for _, b in ipairs(list or {}) do
        -- (hundreds of buildings: most are out of the question from their first door)
        local a = b.doors and b.doors[1]
        if a and (a.x - x) ^ 2 + (a.y - y) ^ 2 < wide then
            for n = 1, #b.doors do
                local s = M.spot(b, n)
                if s and math.abs(s.z - z) < 2 then
                    local far = math.sqrt((s.x - x) ^ 2 + (s.y - y) ^ 2)
                    if far < best_d then best, best_n, best_d = b.id, n, far end
                end
            end
        end
    end
    return best, best_n, best and best_d or nil
end
local function toward(leaf, x, y)
    local nx, ny = -math.sin(leaf.h), math.cos(leaf.h)
    if (x - leaf.x) * nx + (y - leaf.y) * ny > 0 then nx, ny = -nx, -ny end
    return math.atan2(-nx, ny)
end
function Page.true_door(look)
    local x, y, z, B = look.x, look.y, look.z, look.buildings
    local floor = z - 1
    local site, n, far = M.nearest(B.PLACES, x, y, z, 2)
    local best, bd = nil, M.REACH
    for _, d in ipairs(look.found or {}) do
        local dd = math.sqrt((d.x - x) ^ 2 + (d.y - y) ^ 2 + (d.z - z) ^ 2)
        if dd < bd then best, bd = d, dd end
    end
    if site then
        local heading = M.spot(B.get(site), n).heading
        return { how = "address", heading = heading, id = best and best.id, site = site, far = far }
    end
    site = M.nearest(B.PLACES, x, y, z, 12) or M.nearest(B.LIST, x, y, z)
    local leaf = look.leaf
    if leaf then
        local mx, my = leaf.x + math.cos(leaf.h) * leaf.width / 2, leaf.y + math.sin(leaf.h) * leaf.width / 2
        if B.roof(mx, my, leaf.z) then return nil, "roof" end
        return { how = "leaf", heading = toward(leaf, x, y), id = best and best.id, site = site, far = leaf.far }
    end
    local high = B.above_street(x, y, floor)
    if best then
        -- A door in the open air far above the street, that no interior of the map files has: a roof.
        if B.roof(best.x, best.y, floor) or high and high > B.HIGH then return nil, "roof" end
        local dx, dy, heading = best.x - x, best.y - y, look.heading
        if dx * dx + dy * dy > 0.09 then heading = math.atan2(-dx, dy) end
        return { how = "door", heading = heading, id = best.id, site = site, far = bd }
    end
    return nil, high and high > B.HIGH and "roof" or "wall"
end
function Page.way_out(h, B, taken)
    local best, far = nil, math.huge
    for _, p in ipairs(B.PLACES) do
        local a = p.doors[1]
        if (a.x - h.x) ^ 2 + (a.y - h.y) ^ 2 < (far + M.SPREAD) ^ 2 and not M.warning(p.id) then
            for n = 1, #p.doors do
                local s = M.spot(p, n)
                local d = math.sqrt((s.x - h.x) ^ 2 + (s.y - h.y) ^ 2)
                if d < far then
                    local free = true
                    for _, t in ipairs(taken or {}) do
                        if (t.x - s.x) ^ 2 + (t.y - s.y) ^ 2 < M.GAP ^ 2 and math.abs(t.z - s.z) < 2.5 then free = false break end
                    end
                    if free then
                        best, far = { site = p.id, door = n, spot = s, name = p.name, model = p.doors[n].model, kind = p.kind, metres = d }, d
                    end
                end
            end
        end
    end
    return best
end

return require("vcl_memory").page("vcl_methods_more", Page)
