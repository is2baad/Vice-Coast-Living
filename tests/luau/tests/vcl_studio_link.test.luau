-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The game's side of the exchange with VCL Studio, the compositions and the lamps.
local T = require("vise_test")
local G = require("vcl_geometry")
local S = require("vcl_furniture_storage")
local Interiors = require("vcl_interiors")
local Project = require("vcl_project")
local Link = require("vcl_studio_link")
local Lights = require("vcl_lights")

local FRAME = { x = -861.49, y = -1559.15, z = 117.50, heading = 0.698, n = 1 }
local ZONE = { kind = "interior", x = -865.61, y = -1559.99, hx = 6.3, hy = 2.8, heading = 0.698, zmin = 117.2, zmax = 120.6 }

-- What a JSON file does to a value: a copy, nothing shared.
local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end

local function world()
    local w = { data = {}, owned = { flat = true }, box = nil, prefs = {}, refuse = false }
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
    w.exchange = { read = function() return copy(w.box) end, write = function(v)
        if w.refuse then return false end
        w.box = copy(v)
        return true
    end }
    w.pref = { get = function(k) return copy(w.prefs[k]) end, set = function(k, v) w.prefs[k] = copy(v) end }
    function w.inside(x, y, z) return G.inside(ZONE, x, y, z, 0.05) end
    function w.at(lx, ly, lz) return G.to_world(FRAME, lx, ly, lz, 0) end
    function w.add(model, lx, ly, flags, lh)
        local x, y, z, h = G.to_world(FRAME, lx, ly, 0.3, lh or 0)
        return w.int:add("flat", model, x, y, z, h, flags)
    end
    function w.export() return Link.export({ exchange = w.exchange, interiors = w.int, id = "flat", name = "Flat", frame = FRAME, zones = { ZONE } }) end
    function w.import(mode) return Link.import({ exchange = w.exchange, interiors = w.int, id = "flat", frame = FRAME, inside = w.inside, mode = mode }) end
    return w
end

T.test("export writes the home to the outbox as a valid project, next to what was already there", function()
    T.wait(1)
    local w = world()
    w.add("prop_sofa_01a", -3, 1) w.add("prop_table_02b", -5, 2.5, 1)
    w.box = { outbox = { other = { format = "vcl-project" } }, inbox = { x = 1 } }
    T.equal(w.export(), 2)
    T.equal(Project.check(w.box.outbox.flat), true)
    T.equal(#w.box.outbox.flat.items, 2)
    T.equal(w.box.outbox.flat.zones[1].kind, "interior")
    T.equal(w.box.outbox.other.format, "vcl-project")
    T.equal(w.box.inbox.x, 1)
end)

T.test("an export the disk refuses is said to have failed, and nothing else changes", function()
    T.wait(1)
    local w = world()
    w.add("prop_sofa_01a", -3, 1)
    w.refuse = true
    local n, code = w.export()
    T.equal(n, nil) T.equal(code, "write_failed")
    T.equal(w.box, nil)
    T.equal(w.int:count("flat"), 1)
end)

T.test("import takes the waiting project in one undoable step, leaves out what is outside, and empties the inbox", function()
    T.wait(1)
    local w = world()
    w.add("prop_sofa_01a", -3, 1) w.add("prop_table_02b", -5, 2.5)
    w.export()
    local p = copy(w.box.outbox.flat)
    p.items[1][2] = -4                                   -- the sofa moved one metre in the editor
    p.items[#p.items + 1] = { 1, 30, 1, 0.3, 0, 0 }      -- and one piece dropped outside the home
    p.items[#p.items + 1] = { 2, -7, 0.5, 0.3, 90, 6 }   -- and a new lit table
    w.box.inbox = { flat = p }
    local waiting = Link.waiting(w.exchange, "flat")
    T.equal(#waiting.items, 4)
    local res = w.import("replace")
    T.equal(res.placed, 3) T.equal(res.outside, 1) T.equal(res.total, 4)
    T.equal(w.int:count("flat"), 3)
    local lx = G.to_local(FRAME, w.int:list("flat")[1].x, w.int:list("flat")[1].y, 0, 0)
    T.near(lx, -4, 0.011)
    T.equal(w.box.inbox.flat, nil)
    T.equal(select(2, Link.waiting(w.exchange, "flat")), "nothing")
    T.truthy(w.int:undo())
    T.equal(w.int:count("flat"), 2)
    lx = G.to_local(FRAME, w.int:list("flat")[1].x, w.int:list("flat")[1].y, 0, 0)
    T.near(lx, -3, 0.011)
end)

T.test("import in add mode keeps the furniture already there", function()
    T.wait(1)
    local w = world()
    w.add("prop_sofa_01a", -3, 1)
    w.export()
    local p = copy(w.box.outbox.flat)
    p.items = { { 1, -6, 3, 0.3, 0, 0 } }
    w.box.inbox = { flat = p }
    local res = w.import("add")
    T.equal(res.placed, 2)
    T.equal(w.int:count("flat"), 2)
end)

T.test("a waiting project that is damaged, newer or made for another home is refused and stays where it is", function()
    T.wait(1)
    local w = world()
    w.add("prop_sofa_01a", -3, 1)
    w.export()
    local good = copy(w.box.outbox.flat)
    local function try(change)
        local p = copy(good)
        change(p)
        w.box.inbox = { flat = p }
        local res, code = w.import("replace")
        T.equal(res, nil)
        T.truthy(w.box.inbox.flat ~= nil)
        T.equal(w.int:count("flat"), 1)
        return code
    end
    T.equal(try(function(p) p.version = 9 end), "newer")
    T.equal(try(function(p) p.items[1][1] = 5 end), "damaged")
    T.equal(try(function(p) p.models[1] = "bad name;" end), "bad_model")
    T.equal(try(function(p) p.property.id = "villa" end), "other_property")
    T.equal(try(function(p) p.format = "something" end), "not_a_project")
end)

T.test("a composition keeps its shape: same distances and angles wherever it is put down", function()
    T.wait(1)
    local w = world()
    w.add("prop_sofa_01a", -3, 1, 0, 0.4) w.add("prop_table_02b", -3, 2.2, 6, 0.4)
    local c = Link.compose("Salon", w.int:list("flat"), FRAME)
    T.equal(#c.items, 2)
    T.equal(c.items[1][4], 0) T.equal(c.items[2][6], 6)
    T.equal(Link.keep(w.pref, c), 1)
    local kept = Link.compositions(w.pref)[1]
    local x, y, z = w.at(-7, 2, 0.3)
    local res = Link.put(kept, x, y, z, { interiors = w.int, id = "flat", frame = FRAME, inside = w.inside })
    T.equal(res.placed, 2)
    local list = w.int:list("flat")
    T.equal(#list, 4)
    T.near(math.sqrt((list[3].x - list[4].x) ^ 2 + (list[3].y - list[4].y) ^ 2), 1.2, 0.02)
    T.near(list[3].h, list[1].h, 0.002)
    local lx, ly = G.to_local(FRAME, (list[3].x + list[4].x) / 2, (list[3].y + list[4].y) / 2, 0, 0)
    T.near(lx, -7, 0.02) T.near(ly, 2, 0.02)
    T.truthy(w.int:undo())                              -- one step takes the whole group away
    T.equal(w.int:count("flat"), 2)
end)

T.test("a composition that would stick out of the home is refused whole: nothing is put down", function()
    T.wait(1)
    local w = world()
    w.add("prop_sofa_01a", -3, 1) w.add("prop_table_02b", -3, 3)
    local c = Link.compose("Salon", w.int:list("flat"), FRAME)
    local x, y, z = w.at(-3, 4.5, 0.3)                   -- the room ends at y = 4.8: the far piece would be outside
    local res, code = Link.put(c, x, y, z, { interiors = w.int, id = "flat", frame = FRAME, inside = w.inside })
    T.equal(res, nil) T.equal(code, "outside")
    T.equal(w.int:count("flat"), 2)
    T.equal(w.int:can_undo("flat") and w.int:count("flat"), 2)
end)

T.test("compositions: the list is bounded, damaged entries are ignored, one can be forgotten", function()
    T.wait(1)
    local w = world()
    w.add("prop_sofa_01a", -3, 1)
    local c = Link.compose("A", w.int:list("flat"), FRAME)
    for i = 1, Link.COMPOSITIONS do T.equal(Link.keep(w.pref, c), i) end
    T.equal(select(2, Link.keep(w.pref, c)), "full")
    w.prefs.compositions[2] = { name = "bad", items = { { "a b;", 0, 0, 0, 0 } } }
    w.prefs.compositions[3] = "junk"
    T.equal(#Link.compositions(w.pref), Link.COMPOSITIONS - 2)
    T.equal(Link.forget(w.pref, 1), true)
    T.equal(#Link.compositions(w.pref), Link.COMPOSITIONS - 3)
    T.equal(select(2, Link.compose("empty", {}, FRAME)), "empty")
end)

T.test("light flags: every value reads back, and the collision bit is never touched by the light", function()
    T.wait(1)
    for flags = 0, 63 do
        local on, colour, strong = Lights.read(flags)
        T.equal(Lights.write(flags, on, colour, strong), flags)
        T.equal(Lights.ghost(flags, flags % 2 == 1), flags)
        T.equal(Lights.ghost(flags, true) % 2, 1)
        T.equal(math.floor(Lights.ghost(flags, false) / 2), math.floor(flags / 2))
        T.equal(Lights.write(flags, not on, 5, true) % 2, flags % 2)
    end
    T.equal(#Lights.COLOURS, 8)
end)

T.test("lamps: only lit furniture of owned homes is drawn, the nearest eight, every tick", function()
    T.wait(1)
    local w = world()
    for i = 1, 11 do w.add("prop_lamp_01a", -9.5 + i, 1, Lights.write(0, true, 4, i == 1)) end
    w.add("prop_sofa_01a", -3, 3)                        -- not a light
    local drawn, px, py, pz = {}, w.at(-9, 1, 1)
    local lights = Lights.new({ world = { player = function() return px, py, pz end,
        light = function(x, y, z, r, g, b, range, power) drawn[#drawn + 1] = { x = x, y = y, z = z, r = r, g = g, b = b, range = range, power = power } end },
        interiors = w.int, ids = function() return { "flat" } end, owned = function(id) return w.owned[id] == true end, top = function() return 1.5 end })
    T.equal(lights:tick(0.05), Lights.MAX)
    T.equal(#drawn, 8)
    T.equal(drawn[1].r, 255) T.equal(drawn[1].g, 60) T.equal(drawn[1].b, 160)          -- "Pink"
    T.equal(drawn[1].range, Lights.STRONG.range) T.equal(drawn[2].range, Lights.NORMAL.range)
    T.near(drawn[1].z, 117.8 + 1.5, 0.011)
    local far = 0
    for _, l in ipairs(drawn) do far = math.max(far, math.sqrt((l.x - px) ^ 2 + (l.y - py) ^ 2)) end
    T.truthy(far < 8)                                    -- the three farthest lamps are the ones left out
    T.equal(lights:tick(0.05), 8) T.equal(#drawn, 16)    -- drawn again on the next tick
    w.owned.flat = false
    lights:tick(1)
    T.equal(#drawn, 16)                                  -- a home that is no longer ours gives no light
end)

T.test("lamps: a game that refuses the light call is logged once and nothing else breaks", function()
    T.wait(1)
    local w = world()
    w.add("prop_lamp_01a", -3, 1, Lights.write(0, true, 0, false))
    local logs, px, py, pz = {}, w.at(-3, 2, 1)
    local lights = Lights.new({ world = { player = function() return px, py, pz end, light = function() error("no such native") end },
        interiors = w.int, ids = function() return { "flat" } end, owned = function() return true end, log = function(t) logs[#logs + 1] = t end })
    T.equal(lights:tick(0.05), 0) T.equal(lights:tick(0.05), 0)
    T.equal(#logs, 1)
    T.truthy(logs[1]:find("VCL|INT|LIGHT_ERROR", 1, true) ~= nil)
    T.equal(Lights.new({ world = { player = function() return 0, 0, 0 end }, interiors = w.int, ids = function() return {} end, owned = function() return true end }):tick(1), 0)
end)

T.test("the file of the script is capped: sold homes and the ones visited longest ago leave the exchange, never this one", function()
    T.wait(1)
    local w = world()
    local function kept(n) return { format = "vcl-project", items = string.rep("a;", n - 1) .. "a" } end
    w.add("prop_sofa_01a", -3, 1)
    w.box = { recent = { "b", "sold", "a" }, inbox = {}, outbox = { a = kept(100), b = kept(60), sold = kept(5), old = kept(80) } }
    local function out() local t = {} for id in pairs(w.box.outbox) do t[#t + 1] = id end table.sort(t) return table.concat(t, " ") end
    local function export(more)
        local o = { exchange = w.exchange, interiors = w.int, id = "flat", name = "Flat", frame = FRAME, zones = { ZONE },
            owned = function(id) return id ~= "sold" end }
        for k, v in pairs(more or {}) do o[k] = v end
        return Link.export(o)
    end
    T.equal(export(), 1)
    T.equal(out(), "a b flat old")
    T.equal(table.concat(w.box.recent, " "), "flat b a old")
    T.equal(export({ pieces = 170 }), 1)
    T.equal(out(), "a b flat")
    -- The file is nearly full of other things: less is kept, and this home is written all the same.
    local write = w.exchange.write
    w.exchange.write = function(v)
        local n = 0
        for _, p in pairs(v.outbox) do n = n + (type(p.items) == "string" and select(2, p.items:gsub(";", ";")) + 1 or 1) end
        return n <= 100 and write(v)
    end
    w.box.outbox.a, w.box.outbox.b = kept(200), kept(90)
    w.box.recent = { "b", "a" }
    T.equal(export(), 1)
    T.equal(out(), "b flat")
    -- Refused whatever is taken out: nothing was changed.
    w.exchange.write = function() return false end
    local n, code = export()
    T.equal(tostring(n) .. " " .. code, "nil write_failed")
    T.equal(out(), "b flat")
end)

T.test("the export in steps: the project, the file, the reading back ; the same file and the same answer as at once", function()
    T.wait(1)
    local w = world()
    w.add("prop_sofa_01a", -3, 1)
    w.add("prop_table_01a", 2, 1)
    T.equal(w.export(), 2)
    local whole = copy(w.box)
    w.box = {}
    local function steps() return Link.steps({ exchange = w.exchange, interiors = w.int, id = "flat", name = "Flat", frame = FRAME, zones = { ZONE } }) end
    local step = steps()
    T.equal(step(), false) T.equal(next(w.box), nil, "nothing is written yet")
    T.equal(step(), false) T.truthy(w.box.outbox.flat, "read and written in one step: the Studio writes in it too")
    local done, n = step()
    T.equal(done, true) T.equal(n, 2)
    T.equal(#w.box.outbox.flat.items, #whole.outbox.flat.items)
    w.refuse = true
    step = steps()
    T.equal(step(), false)
    local over, none, code = step()
    T.equal(over, true) T.equal(none, nil) T.equal(code, "write_failed")
end)
