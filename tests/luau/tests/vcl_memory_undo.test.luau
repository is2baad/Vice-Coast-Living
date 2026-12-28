-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The memory of the undo steps: the same home imported again and again (VCL Studio does it at each change of the plan).
local T = require("vise_test")
local Claims = require("vcl_claims")
local Fake = require("vcl_fake_world")
local G = require("vcl_geometry")
local S = require("vcl_furniture_storage")
local Interiors = require("vcl_interiors")
local Furniture = require("vcl_furniture_runtime")

-- What the script keeps, in KiB: collections are made to run (garbage on purpose, over several ticks) and the lowest figure is
-- read. Close to what is really held, whatever the moment.
local function level()
    local low = math.huge
    for i = 1, 90 do
        local t = {}
        for k = 1, 4 do t[k] = string.rep("x", 60000 + i * 4 + k) end
        T.wait(1)
        low = math.min(low, gcinfo())
    end
    return low
end

local FRAME = { x = 100, y = 100, z = 50, heading = 0.3, n = 1 }
local ZONE = { { x = 100, y = 100, hx = 14, hy = 14, zmin = 49.8, zmax = 60 } }
local function furnished()
    local s = { data = {}, w = Fake.new() }
    local slots = { {}, {} }
    for a = 1, 2 do
        for i = 1, 4 do
            slots[a][i] = { load = function() return 0, s.data[a .. ":" .. i] end, save = function(_, text) s.data[a .. ":" .. i] = text return true end }
        end
    end
    s.int = Interiors.new({ store = S.open({ slots = slots }), frames = function(id) return id == "home" and FRAME or nil end, owned = function() return true end })
    s.int:tick(1)
    s.claims = Claims.new()
    s.rt = Furniture.new({ world = s.w.port, interiors = s.int, ids = function() return { "home" } end, zones = function() return ZONE end,
        owned = function() return true end, distance = G.zone_distance, claims = s.claims })
    function s.run(seconds)
        for k = 1, math.floor(seconds / 0.05 + 0.5) do
            if k % 10 == 0 then T.wait(1) end
            s.w.advance(0.05)
            s.int:tick(0.05)
            s.rt:tick(0.05)
        end
    end
    return s
end
-- A plan of n pieces, `shift` metres aside: every piece of it is another one than before.
local function plan(n, shift)
    local list = {}
    for i = 1, n do
        list[i] = { model = "prop_" .. i % 40, x = 90 + (i % 20) + shift, y = 90 + math.floor(i / 20), z = 50, h = 0 }
    end
    return list
end
local function import(s, list)
    s.int.save_in = 99
    local n = s.int:set_items("home", list, "import")
    T.wait(1)
    return n
end

T.test("a plan of 390 pieces imported sixty times with one change each time: the undo steps share the pieces", function()
    local s = furnished()
    local list = plan(390, 0)
    import(s, list)
    local before = level()
    for round = 1, 60 do
        list[round].h = round / 100
        T.equal(import(s, list), 390)
    end
    local after = level()
    T.truthy(after - before < 1100, before .. " -> " .. after .. " KiB")
    T.equal(s.int:steps("home"), Interiors.HISTORY)
    for _ = 1, 3 do T.equal(s.int:undo(), "import") end
    T.near(s.int:list("home")[57].h, 0.57, 0.01)
    T.truthy(math.cos(s.int:list("home")[58].h) > 0.9999)
    T.equal(s.int:redo(), "import")
    T.near(s.int:list("home")[58].h, 0.58, 0.01)
    T.equal(s.int:count("home"), 390)
end)

T.test("sixty plans that have nothing in common: the oldest steps go first, the last ones can be undone", function()
    local s = furnished()
    local before = level()
    for round = 1, 60 do T.equal(import(s, plan(390, round / 50)), 390) end
    local after = level()
    T.truthy(after - before < 1100, before .. " -> " .. after .. " KiB")
    T.truthy(s.int:steps("home") >= 3)
    T.equal(s.int:undo(), "import")
    T.near(s.int:list("home")[1].x, 91 + 59 / 50, 0.02)
end)

T.test("remove all, undo, a move, undo: an item of a step is never changed by what comes after", function()
    local s = furnished()
    import(s, plan(30, 0))
    local first = s.int:list("home")
    local uid = first[4].uid
    T.truthy(s.int:move("home", uid, 95, 95, 51, 1))
    T.equal(s.int:clear("home"), 30)
    T.equal(s.int:count("home"), 0)
    s.int:undo()
    T.near(s.int:get("home", uid).x, 95, 0.01)
    T.truthy(s.int:move("home", uid, 96, 96, 51, 1))
    s.int:undo()
    T.near(s.int:get("home", uid).x, 95, 0.01)
    s.int:undo()
    T.near(s.int:get("home", uid).x, first[4].x, 0.001)
    s.int:redo()
    T.near(s.int:get("home", uid).x, 95, 0.01)
    T.equal(s.int:count("home"), 30)
end)
