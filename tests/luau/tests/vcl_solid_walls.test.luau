-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- A partition stops a person wherever it is a wall, and lets him through its doorways: its painted, stone and wood
-- pieces do not (measured in game on 26 Dec 2026), so panels that are not drawn stand inside.
local T = require("vise_test")
local A = require("vcl_architect")
local Finish = require("vcl_finishes")
local Furniture = require("vcl_furniture_runtime")

local HALF = { prefab_am_wall_partition_02a = 1.5, prefab_am_wall_partition_01b = 0.75, glass_frag_bk04_apt_1m_2m95 = 0.5 }
local ROOM = { w = 10, d = 8 }

T.test("solid all along, open at the doorways", function()
    for _, letter in ipairs({ "h", "i", "j", "m" }) do
        for _, c in ipairs({
            { -5, 4, 5, 4 }, { -5, 4, 5, 4, 2, 1.2 }, { -5, 4, 3.5, 4, 3, 1.1 }, { 0, 0, 0, 8, 5.5, 1.3 }, { -2, 3, 4, 3 },
            { 1, 8, 1, 6 }, { -5, 2, 5, 2, 1.5, 0.9 }, { -5, 2, 1.5, 2, 1.5, 0.9 }, { 0, 0, 0, 1.6 },
        }) do
            T.wait(1)
            local w = { x1 = c[1], y1 = c[2], x2 = c[3], y2 = c[4], z = 0, style = letter, openings = c[5] and { { at = c[5], width = c[6] } } or {} }
            local L = A.length(w)
            local ux, uy = (w.x2 - w.x1) / L, (w.y2 - w.y1) / L
            local list, painted = A.expand(w, ROOM), false
            for _, p in ipairs(list) do if p.model == Finish.PAINT.models.white then painted = true end end
            local half = c[5] and (painted and Finish.PAINT.doorway or c[6]) / 2
            for i = 1, 99 do
                local s, solid = L * i / 100, false
                for _, p in ipairs(list) do
                    if p.hidden then
                        local at = (p.x - w.x1) * ux + (p.y - w.y1) * uy
                        if math.abs(s - at) <= HALF[p.model] + 0.006 then solid = true end
                    end
                end
                local door = half and math.abs(s - c[5] - c[6] / 2) or 99
                if door < (half or 0) - 0.03 then T.equal(solid, false, letter .. " the doorway is free at " .. s)
                elseif door > (half or 0) + 0.01 then T.equal(solid, true, string.format("%s solid at %.2f of %.2f", letter, s, L)) end
            end
        end
    end
end)

T.test("slats, glass and the bare panels stop a person by themselves: nothing is added", function()
    for _, letter in ipairs({ "a", "c", "k", "l" }) do
        for _, p in ipairs(A.expand({ x1 = -5, y1 = 4, x2 = 5, y2 = 4, z = 0, style = letter, openings = {} }, ROOM)) do T.equal(p.hidden, nil) end
    end
end)

T.test("a panel that is not drawn is told so to the game, and stays solid", function()
    local objects, n, shown, solid = {}, 0, {}, {}
    local world = {
        valid = function() return true end, player = function() return 0, 0, 0 end,
        request = function(m, x, y, z) n = n + 1 objects[n] = { m = m, x = x, y = y, z = z } return true end,
        find = function(m, x, y, z, r) for id, o in pairs(objects) do if o.m == m and (o.x - x) ^ 2 + (o.y - y) ^ 2 + (o.z - z) ^ 2 <= r * r then return id end end end,
        place = function() end, freeze = function() end, alpha = function() end, exists = function(e) return objects[e] ~= nil end,
        delete = function(e) objects[e] = nil end, where = function(e) return objects[e].x, objects[e].y, objects[e].z end,
        solid = function(e, on) solid[objects[e].m] = on end, show = function(e, on) shown[objects[e].m] = on end,
    }
    local list = { { uid = 1, model = "wall", x = 0, y = 0, z = 0, h = 0 }, { uid = 2, model = "core", x = 0, y = 0, z = 0, h = 0, hidden = true } }
    local rt = Furniture.new({ world = world, ids = function() return { "a" } end, zones = function() return { 1 } end, owned = function() return true end,
        distance = function() return 0 end, interiors = { list = function() return list end, version = function() return 1 end, count = function() return 2 end } })
    for _ = 1, 40 do rt:tick(0.05) end
    T.equal(shown.wall, true) T.equal(shown.core, false)
    T.equal(solid.wall, true) T.equal(solid.core, true)
end)
