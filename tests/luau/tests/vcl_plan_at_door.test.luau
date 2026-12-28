-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- End to end, outside the game: a two-bedroom plan drawn in VCL Studio and sent to a door becomes the partitions
-- and the furniture of the home the game creates there, and both are still there after a restart.
-- The project below is, row for row, what VCL Studio writes for its ready-made plan "two_bed" with one sofa
-- (P.toRemote; the same rows are asserted on the Studio's side in tests/studio/walk.test.js).
local T = require("vise_test")
local G = require("vcl_geometry")
local S = require("vcl_furniture_storage")
local Interiors = require("vcl_interiors")
local Architect = require("vcl_architect")
local Project = require("vcl_project")
local Link = require("vcl_studio_link")
local Remote = require("vcl_remote")
local Orders = require("vcl_remote_orders")

local TARGET = "tower.a@1"
local function plan()
    return { format = "vcl-project", version = 2, property = { id = TARGET, name = "My T3" },
        frame = { x = 0, y = 0, z = 0, heading = 0 },
        zones = { { kind = "interior", x = 0, y = 4, hx = 5.1, hy = 4.1, angle = 0, zmin = -1.3, zmax = 2.45 } },
        floors = { { name = "Level 1", z = -1, height = 3.15 } },
        models = { "prop_sofa_01a" }, items = { { 1, -2, 1.5, -1, 0, 0 } },
        walls = { { -5, 3.8, 5, 3.8, -1, "h", 4.33, 1.34 }, { -1.3, 3.8, -1.3, 8, -1, "k", 0, 1.2 }, { 1.3, 3.8, 1.3, 8, -1, "k", 0, 1.2 },
            { -1.3, 5.06, 1.3, 5.06, -1, "i", 1.5, 1.1 }, { 0.5, 6.5, 0.5, 8, -1, "i" } },
        finish = { walls = "blue", floor = "travertine", ceiling = "white", light = "neutral" }, meta = { app = "VCL Studio" } }
end

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end

-- The disk: furniture blocks, wall blocks and the exchange with the Studio. A "game" is opened on it.
local function disk() return { data = {}, box = nil } end
local function game(d, def)
    local id = def.id
    local slots = { {}, {} }
    for a = 1, 2 do
        for i = 1, 4 do
            local key = "f" .. a .. ":" .. i
            slots[a][i] = { load = function() return 0, d.data[key] end, save = function(_, text) d.data[key] = text return true end }
        end
    end
    local wallSlots = {}
    for a = 1, 2 do
        local key, gen = "w" .. a, "g" .. a
        wallSlots[a] = { load = function() return d.data[gen] or 0, d.data[key] end,
            save = function(g, text) d.data[gen], d.data[key] = g, text return true end }
    end
    local frames = function(x) return x == id and def.frame or nil end
    local owned = function(x) return x == id end
    local w = {}
    w.int = Interiors.new({ store = S.open({ slots = slots }), frames = frames, owned = owned, log = function() end })
    w.arch = Architect.new({ slots = wallSlots, frames = frames, owned = owned, log = function() end })
    w.int:tick(1) w.arch:tick(1)
    local zone = def.interior[1]
    function w.inside(x, y, z) return G.inside(zone, x, y, z, 0.05) end
    w.exchange = { read = function() return copy(d.box) end, write = function(v) d.box = copy(v) return true end }
    function w.import()
        return Link.import({ exchange = w.exchange, interiors = w.int, id = id, frame = def.frame, inside = w.inside, mode = "replace", architect = w.arch })
    end
    return w
end

T.test("a plan sent to a door: the home is created at the plan's size, the plan follows it, and importing builds it", function()
    T.wait(1)
    -- the game creates the home the order asks for (10 x 8 m), as the entry script does
    local list = {}
    local room = Orders.room("1000x800")
    local h = Remote.create(list, { x = -722.48, y = -1182.10, z = 6.36, heading = 5.938 }, { w = room.w, d = room.d, site = "tower.a" })
    T.truthy(h ~= nil)
    local def = Remote.definition(h)
    local id = Remote.id(h)
    -- the Studio left the plan under the order's target; it now waits for the new home
    local d = disk()
    d.box = { outbox = {}, inbox = { [TARGET] = plan() } }
    T.equal(Project.check(d.box.inbox[TARGET]), true)
    T.equal(Orders.plan(d.box, TARGET, id), true)
    -- the player owns the home and imports
    local w = game(d, def)
    local res, code = w.import()
    T.truthy(res ~= nil)
    T.equal(code, nil)
    T.equal(res.placed, 1)
    T.equal(res.outside, 0)
    T.equal(res.walls, 5)
    T.equal(res.walls_outside, 0)
    T.equal(d.box.inbox[id], nil)                  -- taken once
    -- the sofa stands on the room's floor, inside the room
    local items = w.int:list(id)
    T.equal(#items, 1)
    T.truthy(math.abs(items[1].z - Remote.floor(h)) < 0.011)
    T.truthy(w.inside(items[1].x, items[1].y, items[1].z + 0.5))
    -- the partitions are pieces between that floor and the ceiling, every one inside the room; the doorways are left open
    local panels = w.arch:list(id)
    T.truthy(#panels >= 6)
    for _, p in ipairs(panels) do
        -- finished pieces are held by their middle or their top, building-site panels by their foot
        T.truthy(p.z - Remote.floor(h) > -0.011 and p.z - Remote.floor(h) < 2.78)
        T.truthy(w.inside(p.x, p.y, p.z))
    end
    local walls = w.arch:walls(id)
    T.equal(#walls, 5)
    local across
    for _, x in ipairs(walls) do if x.style == "h" then across = x end end
    T.equal(#across.openings, 1)
    T.equal(across.openings[1].width, 1.34)
    -- after a restart of the game the home has the same furniture and the same partitions
    w.int:flush() w.arch:flush()
    local again = game(d, def)
    T.equal(#again.int:list(id), 1)
    T.equal(#again.arch:walls(id), 5)
    T.equal(#again.arch:list(id), #panels)
    -- and nothing waits any more: importing again says so
    local res2, code2 = again.import()
    T.equal(res2, nil)
    T.equal(code2, "nothing")
end)
