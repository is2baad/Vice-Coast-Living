-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The shared project format (vcl_project): what VCL Studio and the game exchange.
local T = require("vise_test")
local G = require("vcl_geometry")
local S = require("vcl_furniture_storage")
local Interiors = require("vcl_interiors")
local Project = require("vcl_project")

local FRAME = { x = -861.49, y = -1559.15, z = 117.50, heading = 0.698, n = 1 }
local ZONE = { kind = "interior", x = -865.61, y = -1559.99, hx = 6.3, hy = 2.8, heading = 0.698, zmin = 117.2, zmax = 120.6 }

local function world()
    local w = { data = {}, owned = { flat = true } }
    local slots = { {}, {} }
    for a = 1, 2 do
        for i = 1, 4 do
            local key = a .. ":" .. i
            slots[a][i] = { load = function() return 0, w.data[key] end, save = function(_, text) w.data[key] = text return true end }
        end
    end
    w.int = Interiors.new({ store = S.open({ slots = slots }), frames = function(id) return id == "flat" and FRAME or nil end,
        owned = function(id) return w.owned[id] == true end, log = function() end })
    w.int:tick(1)
    function w.inside(x, y, z) return G.inside(ZONE, x, y, z, 0.05) end
    function w.project(meta)
        return Project.build({ id = "flat", name = "Flat", frame = FRAME, zones = { ZONE }, items = w.int:list("flat"), meta = meta })
    end
    return w
end

local function fill(w)
    local x, y = G.to_world(FRAME, -3, 1, 0.3, 0)        -- the room lies at x -10 .. 2.6, y -0.8 .. 4.8 of its frame
    w.int:add("flat", "prop_sofa_01a", x, y, 117.8, 1.2)
    x, y = G.to_world(FRAME, -5, 2.5, 0.3, 0)
    w.int:add("flat", "prop_table_02b", x, y, 117.8, 2.5, 1)
    x, y = G.to_world(FRAME, -6, 0.5, 0.3, 0)
    w.int:add("flat", "prop_sofa_01a", x, y, 117.8, 0, 6)
end

T.test("a furnished home becomes a project in its own frame: metres, degrees, packed rows, limits and floor", function()
    T.wait(1)
    local w = world()
    fill(w)
    local p = w.project()
    T.equal(p.format, "vcl-project") T.equal(p.version, 1)
    T.equal(p.property.id, "flat")
    T.equal(#p.models, 2) T.equal(#p.items, 3)
    T.near(p.items[1][2], -3, 0.011) T.near(p.items[1][3], 1, 0.011) T.near(p.items[1][4], 0.3, 0.011)
    T.equal(p.items[2][6], 1)
    T.equal(#p.zones, 1)
    T.near(p.zones[1].angle, 0, 0.11)                -- the room is square to its own frame
    T.near(p.zones[1].hx, 6.3, 0.011)
    T.equal(#p.floors, 1) T.near(p.floors[1].z, -0.3, 0.011) T.near(p.floors[1].height, 3.4, 0.011)
    T.equal(Project.check(p), true)
end)

T.test("game -> project -> game gives every item back to the centimetre and the tenth of a degree", function()
    T.wait(1)
    local w = world()
    fill(w)
    local before = w.int:list("flat")
    local p = w.project()
    local w2 = world()
    local r = Project.apply(p, { interiors = w2.int, id = "flat", frame = FRAME, inside = w2.inside })
    T.equal(r.placed, 3) T.equal(r.outside, 0)
    local after = w2.int:list("flat")
    for i = 1, 3 do
        T.equal(after[i].model, before[i].model)
        T.near(after[i].x, before[i].x, 0.0051) T.near(after[i].y, before[i].y, 0.0051) T.near(after[i].z, before[i].z, 0.0051)
        T.near(math.abs(G.delta(after[i].h, before[i].h)), 0, 0.0018)
        T.equal(after[i].flags, before[i].flags)
    end
    -- and a second round trip changes nothing at all: the rounding is stable
    local p2 = Project.build({ id = "flat", frame = FRAME, zones = { ZONE }, items = after })
    for i = 1, 3 do
        for k = 1, 6 do T.equal(p2.items[i][k], p.items[i][k]) end
    end
end)

T.test("an import is one step: undo brings the old furniture back, redo the imported one", function()
    T.wait(1)
    local w = world()
    fill(w)
    local p = w.project()
    table.remove(p.items, 1)
    p.items[#p.items + 1] = { 2, -2, 3, 0.3, 90, 0 }
    local r = Project.apply(p, { interiors = w.int, id = "flat", frame = FRAME, inside = w.inside })
    T.equal(r.placed, 3)
    T.equal(w.int:count("flat"), 3)
    local what = w.int:undo()
    T.equal(what, "VCL Studio import")
    T.equal(w.int:list("flat")[1].model, "prop_sofa_01a")
    T.near(w.int:list("flat")[1].h, 1.2, 0.002)
    w.int:redo()
    T.equal(w.int:list("flat")[3].model, "prop_table_02b")
end)

T.test("items that did not change keep their identity through an import: their objects are not rebuilt", function()
    T.wait(1)
    local w = world()
    fill(w)
    local uids = {}
    for i, it in ipairs(w.int:list("flat")) do uids[i] = it.uid end
    local p = w.project()
    p.items[2][2] = p.items[2][2] + 1                 -- only the table moved in the Studio
    Project.apply(p, { interiors = w.int, id = "flat", frame = FRAME, inside = w.inside })
    local now = w.int:list("flat")
    T.equal(now[1].uid, uids[1]) T.equal(now[3].uid, uids[3])
    T.truthy(now[2].uid ~= uids[2])
end)

T.test("what lies outside the home is left out and counted; a project for another home is refused", function()
    T.wait(1)
    local w = world()
    fill(w)
    local p = w.project()
    p.items[#p.items + 1] = { 1, 40, 0, 0.3, 0, 0 }   -- 40 m away: in the corridor or the neighbour's
    p.items[#p.items + 1] = { 1, -3, 2, 9, 0, 0 }     -- right place, but 9 m up: the flat above
    local r = Project.apply(p, { interiors = w.int, id = "flat", frame = FRAME, inside = w.inside })
    T.equal(r.placed, 3) T.equal(r.outside, 2) T.equal(r.total, 5)
    p.property.id = "villa"
    local none, why = Project.apply(p, { interiors = w.int, id = "flat", frame = FRAME, inside = w.inside })
    T.equal(none, nil) T.equal(why, "other_property")
end)

T.test("add mode keeps what is there; two identical items on one spot are not doubled", function()
    T.wait(1)
    local w = world()
    fill(w)
    local p = w.project()                             -- the same three items again...
    p.items[#p.items + 1] = { 2, -1, 1, 0.3, 0, 0 }   -- ...plus one new
    local r = Project.apply(p, { interiors = w.int, id = "flat", frame = FRAME, inside = w.inside, mode = "add" })
    T.equal(r.placed, 4) T.equal(r.same_spot, 3)
    T.equal(w.int:count("flat"), 4)
end)

T.test("a damaged, foreign or newer project is refused whole and nothing changes", function()
    T.wait(1)
    local w = world()
    fill(w)
    local function refused(change, code)
        local p = w.project()
        change(p)
        local r, why = Project.apply(p, { interiors = w.int, id = "flat", frame = FRAME, inside = w.inside })
        T.equal(r, nil) T.equal(why, code)
        T.equal(w.int:count("flat"), 3)
    end
    refused(function(p) p.format = "something-else" end, "not_a_project")
    refused(function(p) p.version = 3 end, "newer")
    refused(function(p) p.items[1][1] = 9 end, "damaged")
    refused(function(p) p.items[1][2] = 0 / 0 end, "damaged")
    refused(function(p) p.items[2][3] = "12" end, "damaged")
    refused(function(p) p.models[1] = "prop sofa; drop" end, "bad_model")
    refused(function(p) p.items[1][6] = 64 end, "damaged")
    local big = w.project()
    for i = 1, 401 do big.items[i] = { 1, i * 0.01, 0, 0, 0, 0 } end
    local r, why = Project.apply(big, { interiors = w.int, id = "flat", frame = FRAME })
    T.equal(r, nil) T.equal(why, "limit")
    T.equal(Project.check("text"), nil)
end)

T.test("400 items are exported and imported inside the script budget of one tick each", function()
    T.wait(1)
    local w = world()
    local list = {}
    for i = 1, 400 do
        local x, y = G.to_world(FRAME, -9.5 + (i % 40) * 0.25, math.floor(i / 40) * 0.4, 0.3, 0)
        list[i] = { model = "m" .. (i % 30), x = x, y = y, z = 117.8, h = (i % 36) / 5.7, flags = i % 2 }
    end
    T.equal(w.int:set_items("flat", list), 400)
    T.wait(1)
    local p = w.project()
    T.equal(#p.items, 400)
    T.wait(1)
    local w2 = world()
    local r = Project.apply(p, { interiors = w2.int, id = "flat", frame = FRAME, inside = w2.inside })
    T.equal(r.placed, 400)
end)

T.test("the game's own objects travel for display only: frame-local, capped, and a project with them is still accepted", function()
    T.wait(1)
    local w = world()
    fill(w)
    local wx, wy = G.to_world(FRAME, -2, 3, 0, 0)
    local natives = { { model = "0x00000000a1b2c3d4", x = wx, y = wy, z = 117.9, heading = FRAME.heading } }
    for i = 2, Project.MAX_NATIVES + 5 do natives[i] = { model = "0x1", x = wx, y = wy, z = 117.9, heading = 0 } end
    local p = Project.build({ id = "flat", name = "Flat", frame = FRAME, zones = { ZONE }, items = w.int:list("flat"), natives = natives })
    T.equal(#p.natives, Project.MAX_NATIVES)
    T.equal(p.natives[1][1], "0x00000000a1b2c3d4")
    T.truthy(math.abs(p.natives[1][2] + 2) < 0.011 and math.abs(p.natives[1][3] - 3) < 0.011)
    T.truthy(math.abs(p.natives[1][4] - 0.4) < 0.011)
    T.equal(p.natives[1][5], 0)
    T.equal(Project.check(p), true)
    local plain = Project.build({ id = "flat", name = "Flat", frame = FRAME, zones = { ZONE }, items = {} })
    T.equal(plain.natives, nil)
end)