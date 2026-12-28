-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Which ceiling light hangs where: few lights to look at, downlights between them, never in a wall, never too many.
local T = require("vise_test")
local Lighting = require("vcl_lighting")
local Lamps = require("vcl_room_lamps")
local Finish = require("vcl_finishes")
local Living = require("vcl_living")

local function count(list, part) local n = 0 for _, s in ipairs(list) do if s.part == part then n = n + 1 end end return n end
-- A flat of 11.5 x 8.5: a living room in front, a bedroom, a bathroom and a corridor behind.
local WALLS = {
    { x1 = -5.75, y1 = 5, x2 = 5.75, y2 = 5, openings = { { at = 5, width = 1 } } },
    { x1 = -1, y1 = 5, x2 = -1, y2 = 8.5, openings = {} },
    { x1 = 2, y1 = 5, x2 = 2, y2 = 8.5, openings = {} },
}

T.test("every style has its lights, and every light is measured", function()
    for _, l in ipairs(Finish.LIGHTS) do
        for _, part in ipairs({ "main", "room", "spot", "small" }) do
            if l[part] then T.truthy(Finish.LAMPS[l[part][1]], l.id .. "." .. part) end
        end
        T.truthy(l.room and l.small and l.spot, l.id .. " lights every kind of room")
        T.truthy(type(l.lamp) == "string" and l.lift and l.intensity, l.id .. " can be shown in a list")
        T.equal(Finish.lift(l.lamp), l.lift)
    end
    for k, m in pairs(Finish.LAMPS) do
        -- 2.1 m is left under a light that hangs where people walk
        T.truthy(Finish.HEIGHT - m.drop - m.lift - 0.0 >= 1.785, k)
        T.truthy(Finish.HEIGHT - m.drop - m.lift >= (m.lift > 0.1 and 2.09 or 2.5), k .. " hangs too low")
    end
end)

T.test("one light to look at in a living room, not a row of chandeliers", function()
    for _, l in ipairs(Finish.LIGHTS) do
        vise.wait(0)
        local list = Lighting.place(11.5, 8.5, WALLS, l)
        T.truthy(count(list, "main") <= 2, l.id .. ": " .. count(list, "main"))
        if l.main then T.truthy(count(list, "main") >= 1, l.id) end
        T.truthy(#list <= 14, l.id .. ": " .. #list)
    end
end)

T.test("each room gets light, no light touches a wall or another", function()
    for _, l in ipairs(Finish.LIGHTS) do
        for _, c in ipairs({ { 11.5, 8.5, WALLS }, { 6, 5, {} }, { 4, 4, nil }, { 16, 14, nil }, { 11.5, 8.5, nil } }) do
            vise.wait(0)
            local list = Lighting.place(c[1], c[2], c[3], l)
            local rooms = Lamps.rooms(c[1], c[2], c[3])
            local lit = {}
            for i, s in ipairs(list) do
                lit[s.room] = true
                T.truthy(math.abs(s[1]) < c[1] / 2 - 0.25 and s[2] > 0.25 and s[2] < c[2] - 0.25, "inside")
                for _, p in ipairs(c[3] or {}) do
                    local d = p.y1 == p.y2 and math.abs(s[2] - p.y1) or (s[2] > 5 and math.abs(s[1] - p.x1) or 9)
                    T.truthy(d > 0.3, "off the partition: " .. d)
                end
                for j = 1, i - 1 do
                    if list[j].room == s.room then
                        T.truthy((list[j][1] - s[1]) ^ 2 + (list[j][2] - s[2]) ^ 2 >= 1.69 ^ 2, "apart")
                    end
                end
            end
            for _, r in ipairs(rooms) do if r.area >= Lamps.LEAST then T.truthy(lit[r.id], l.id .. " leaves a room dark") end end
            T.truthy(#list <= Lighting.MOST)
        end
    end
end)

T.test("the light hangs over the sofas and the table; a bathroom gets a flat one", function()
    local light = Finish.get("light", "luxury")
    local things = { { -3, 2.5, "seats" }, { -3.4, 1.5, "seats" }, { 3, 2.5, "table" }, { 4, 7, "bath" }, { -3, 7, "bed" } }
    local list = Lighting.place(11.5, 8.5, WALLS, light, things)
    local over
    for _, s in ipairs(list) do
        if s.part == "main" and math.abs(s[1] + 3.2) < 0.5 and math.abs(s[2] - 2) < 0.5 then over = true end
        if s.use == "bath" then T.equal(s.part, "small") end
        if s.use == "bedroom" then T.equal(s.part, "room") end
    end
    T.truthy(over, "over the seats")
    T.equal(Lighting.kind("prop_am_bed_king_01a"), "bed")
    T.equal(Lighting.kind("prop_am_bedpillow_01a"), nil)
    T.equal(Lighting.kind("prop_am_sofa_01a_3s"), "seats")
    T.equal(Lighting.kind("prop_am_vase_01a"), nil)
    T.equal(#Lighting.place(11.5, 8.5, WALLS, light, { { 90, 90, "bed" } }), #Lighting.place(11.5, 8.5, WALLS, light))
end)

T.test("pale walls get less by day, a pale floor too less still, dark ones as before, and never by night", function()
    local spot = Finish.LAMPS.spot.model
    T.equal(Lighting.share({ walls = "white", floor = "travertine" }), Lighting.PALER)
    T.equal(Lighting.share({ walls = "white", floor = "concrete" }), Lighting.PALE)
    for _, walls in ipairs({ "sage", "blue", "terracotta", "sand" }) do T.equal(Lighting.share({ walls = walls, floor = "marble" }), 1, walls) end
    for _, odd in ipairs({ false, 1, "x", {}, { walls = "gone" }, { walls = 3 } }) do T.equal(Lighting.share(odd), 1) end
    T.equal(Lighting.share(nil), 1)
    T.equal(Lighting.share({ walls = "white", floor = "travertine", windows = "l1.95wc;r1.70wn" }), Lighting.PALER)
    T.equal(Lighting.share({ walls = "white", floor = "travertine", windows = "b2.75g2n;l1.60wr" }), 1, "a wall of glass")
    T.truthy(math.abs(Lighting.stronger(spot, 1, 30, Lighting.PALE) - 60) < 1e-6)
    T.equal(Lighting.stronger(spot, 0, 30, Lighting.PALER), 1)
    T.equal(Lighting.stronger(Finish.LAMPS.globes.model, 1, 4, Lighting.PALER), 1, "never weaker than at night")
end)

T.test("by day a small room gets less than a large one from the same lamp, and downlights, counted by the room, do not change", function()
    local spot, bowl = Finish.LAMPS.spot.model, Finish.LAMPS.bowl.model
    T.equal(Lighting.stronger(bowl, 1, 30), Lighting.DAY)
    T.truthy(Lighting.stronger(bowl, 1, 9) < 4 and Lighting.stronger(bowl, 1, 9) > 3, "nine square metres")
    T.equal(Lighting.stronger(bowl, 1, 0.5), 1, "never weaker than at night")
    T.equal(Lighting.stronger(bowl, 0, 9), 1) T.equal(Lighting.stronger(spot, 1, 9), 100)
    for _, s in ipairs(Lighting.place(11.5, 8.5, WALLS, Finish.get("light", "luxury"))) do T.truthy(type(s.area) == "number" and s.area > 0, "area") end
end)

T.test("behind windows the lamps follow the daylight: strong at noon, themselves at night, no jump between", function()
    local spot, bowl = Finish.LAMPS.spot.model, Finish.LAMPS.bowl.model
    local function at(h, model) return Lighting.stronger(model or spot, Lighting.daylight(h)) end
    T.equal(at(13), 100) T.equal(at(13, bowl), Lighting.DAY) T.equal(at(13, Finish.LAMPS.orb.model), 100)
    for _, h in ipairs({ 0, 3, 6.5, 20.5, 22, 23.9 }) do T.equal(at(h), 1, "at " .. h) end
    T.equal(at(nil), 1) T.equal(at(0 / 0), 1) T.equal(at("noon"), 1) T.equal(Lighting.stronger(spot, nil), 1)
    local before = at(0)
    for i = 1, 24 * 12 do
        local now = at(i / 12)
        T.truthy(now >= 1 and now <= 100 and math.max(now / before, before / now) < 1.6, string.format("%.2f h: %.1f then %.1f", i / 12, before, now))
        before = now
    end
end)

T.test("a switch: full, dimmed, off, full again, and it is remembered", function()
    local kept
    local function rooms()
        return Living.rooms({ home = function() return { frame = { x = 0, y = 0, z = 0, heading = 0 }, w = 11.5, d = 8.5, version = "1" } end,
            walls = function() return WALLS end, lamps = function(w, d, p) return Lighting.place(w, d, p, Finish.get("light", "warm")) end,
            load = function() return kept end, save = function(_, t) kept = t return true end })
    end
    local r = rooms()
    local room = r:switches("h")[1].room
    T.equal(r:level("h", 0, 2), 1)
    r:press("h", room) T.equal(r:level("h", 0, 2), Living.DIM) T.equal(r:level("h", -4, 7), 1)
    r:flush()
    T.equal(rooms():level("h", 0, 2), Living.DIM, tostring(kept))
    r:press("h", room) T.equal(r:level("h", 0, 2), 0) T.equal(r:dark("h", 0, 2), true)
    r:flush()
    T.equal(rooms():level("h", 0, 2), 0, tostring(kept))
    r:press("h", room) T.equal(r:level("h", 0, 2), 1)
    r:flush()
    T.equal(kept, nil)
end)

T.test("a piece placed by its back, on the wall itself, still tells what its room is", function()
    local light = Finish.get("light", "warm")
    local function uses(w, d, walls, things)
        local out = {}
        for _, s in ipairs(Lighting.place(w, d, walls, light, things)) do out[s.use] = (out[s.use] or 0) + 1 end
        return out
    end
    T.truthy(uses(4, 4, {}, { { 0, 4, "bed", 0 } }).bedroom, "a bed against the back wall")
    T.truthy(uses(4, 4, {}, { { 2, 2, "bed" } }).bedroom, "a bed against the right wall, its angle unknown")
    -- A toilet and a bed on the two sides of one partition: each one lights its own room.
    local wall = { { x1 = 0, y1 = 0, x2 = 0, y2 = 4 } }
    local two = uses(8, 4, wall, { { 0, 2, "bath", 270 }, { 0.01, 2, "bed", 90 } })
    T.truthy(two.bath, "the bathroom behind the partition")
    T.truthy(two.bedroom, "the bedroom in front of it")
end)

T.test("a large bedroom has more than the one light in its middle", function()
    local light = Finish.get("light", "warm")
    local small = Lighting.place(4, 4, {}, light, { { 0, 4, "bed", 0 } })
    local large = Lighting.place(5.5, 4, {}, light, { { 0, 4, "bed", 0 } })
    T.equal(#small, 1)
    T.equal(#large, 3)
    T.equal(large[1].part, "room")
    T.equal(large[2].part, "spot")
end)

T.test("a bed in a large open room does not leave the sofa and the kitchen in the dark", function()
    local light = Finish.get("light", "warm")
    local things = { { 4, 8, "bed", 0 }, { -3, 4, "seats", 0 }, { -5, 0, "kitchen", 180 } }
    local list = Lighting.place(12, 8, {}, light, things)
    T.equal(list[1].use, "living")
    T.truthy(#list >= 9, "lit all over")
    T.equal(Lighting.place(5, 4, {}, light, { { 0, 4, "bed", 0 }, { 2, 1, "seats", 0 } })[1].use, "bedroom")
end)
