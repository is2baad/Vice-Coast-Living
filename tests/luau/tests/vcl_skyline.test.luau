-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Heights around a point of the map (offline survey) and the floor of a room built in the open air.
local T = require("vise_test")
local S = require("vcl_skyline")
local Sites = require("vcl_sites")

local X, Y = -722.48, -1182.10          -- the point where three heights were measured in the game
local HALF_TURN = math.pi

T.test("the three heights measured in the game are never underestimated", function()
    -- Measured: about 100 m within 40 m, 155 m within 80 m, 256 m within 150 m.
    -- The survey also knows the antennas and the equipment on the roofs, hence a little more.
    local a, b, c = S.top(X, Y, 40), S.top(X, Y, 80), S.top(X, Y, 150)
    T.truthy(a >= 100 and a <= 110, "40 m: " .. a)
    T.truthy(b >= 155 and b <= 175, "80 m: " .. b)
    T.truthy(c >= 256 and c <= 268, "150 m: " .. c)
end)

T.test("a wider circle never finds less, up to the highest thing of the grid", function()
    local last = 0
    for _, r in ipairs({ 0, 5, 20, 40, 80, 150, 249, 251, 400, 599, 601, 5000 }) do
        local top = S.top(X, Y, r)
        T.truthy(top >= last, "r = " .. r)
        last = top
    end
    T.equal(last, S.TOP)
    T.equal(S.top(X, Y), S.top(X, Y, 0))
end)

T.test("outside the surveyed area: no height, and the default floor", function()
    for _, p in ipairs({ { 20000, 0 }, { 0, -20000 }, { -8257, 0 }, { 2689, 0 }, { 0, 5121 }, { 0 / 0, 0 }, { 1 / 0, 0 } }) do
        T.truthy(S.top(p[1], p[2], 50) == nil)
        T.equal(S.floor(p[1], p[2], 0, 8, 8), 260)
        T.equal(S.surveyed(p[1], p[2]), false)
    end
    T.truthy(S.top(nil, 0, 50) == nil)
end)

T.test("the floor is a whole number of metres between 90 and 900, the same every time", function()
    for k = 0, 40 do
        local x, y, h = X + k * 37.3, Y + k * 53.9, k * 0.61
        local z = S.floor(x, y, h, 9.4, 12.7)
        T.equal(z, math.floor(z))
        T.truthy(z >= 90 and z <= 900)
        T.equal(S.floor(x, y, h, 9.4, 12.7), z)
    end
end)

T.test("low surroundings give the lowest floor", function()
    T.truthy(S.top(2600, -3000, 200) < 80)
    T.equal(S.floor(2600, -3000, 0, 8, 8), 90)
end)

T.test("the footprint goes the way the heading says", function()
    -- From the measured point the 170 m tower is to the north-west, and nothing tall stands to the south-east.
    local towards, away = S.floor(X, Y, math.pi / 4, 8, 30), S.floor(X, Y, math.pi / 4 + HALF_TURN, 8, 30)
    T.truthy(towards > 165, "towards: " .. towards)
    T.truthy(away < 130, "away: " .. away)
end)

T.test("turned footprints: nothing within 45 m of any point of the room comes closer than 10 m under its floor", function()
    for k = 0, 11 do
        T.wait(0.1)
        local x, y, h = X - 60 + k * 9, Y - 80 + k * 5, k * 0.55
        local w, d = 8 + k, 6 + 2 * k
        local z, c, s = S.floor(x, y, h, w, d), math.cos(h), math.sin(h)
        for a = -1, 1 do
            for b = 0, 2 do
                local side, deep = a * w / 2, b * d / 2
                local px, py = x + side * c - deep * s, y + side * s + deep * c
                T.truthy(S.top(px, py, 45) + 10 <= z, "case " .. k)
            end
        end
        -- and it is not needlessly high: a circle around the whole room, one cell wider, explains it
        local round = math.sqrt(w * w + d * d) / 2 + 45 + 12
        T.truthy(z <= math.max(90, S.top(x - s * d / 2, y + c * d / 2, round) + 10), "case " .. k)
    end
end)

-- VISE stops a callback after 120 000 steps: this many queries in ONE tick pass only under 120 000 / count steps each.
T.test("a floor costs under 1 200 steps, a wide search under 3 000", function()
    T.wait(1)
    for k = 1, 100 do S.floor(X + k % 7 * 19, Y + k % 5 * 21, k, 20, 20) end
    for _, r in ipairs({ 150, 249, 251, 599 }) do
        T.wait(1)
        for k = 1, 40 do S.top(X + k % 7 * 19, Y + k % 5 * 21, r) end
    end
end)

T.test("the doors of the addresses are inside the survey of the towers; two far ones are not and get the careful height", function()
    local out = {}
    for k, b in ipairs(Sites.places) do
        if k % 20 == 0 then T.wait(0.1) end
        for _, d in ipairs(b.doors) do
            if not S.surveyed(d.x, d.y) then
                T.equal(S.floor(d.x, d.y, 0, 10, 10), S.UNKNOWN)
                out[#out + 1] = b.id
                break
            end
        end
    end
    vise.log("VCL|TEST|SKYLINE|addresses=" .. #Sites.places .. "|outside=" .. #out .. "|" .. table.concat(out, " "))
    T.truthy(#out <= 2, table.concat(out, " "))
end)

T.test("every site of the catalog gets a floor", function()
    local list, high = {}, 0
    for k, site in ipairs(Sites) do
        if k % 50 == 0 then T.wait(0.1) end
        local door = site.doors[1]
        local heading = math.atan2(-site.axis.ux, site.axis.uy)
        T.truthy(S.surveyed(door.x, door.y), site.id)
        list[k] = S.floor(door.x, door.y, heading, 10, 10)
        if list[k] > 200 then high = high + 1 end
    end
    table.sort(list)
    vise.log(("VCL|TEST|SKYLINE|sites=%d|min=%d|median=%d|max=%d|above200=%d"):format(
        #list, list[1], list[math.ceil(#list / 2)], list[#list], high))
    T.truthy(list[1] >= 90 and list[#list] <= 300)
end)
