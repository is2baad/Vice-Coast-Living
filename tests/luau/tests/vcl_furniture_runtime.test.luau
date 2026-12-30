-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Furniture objects in a fake game world: creation on approach, no duplicates, clean removal, preview.
local T = require("vise_test")
-- Each test starts with T.wait(1): a fresh tick, so a fresh script budget.
local G = require("vcl_geometry")
local S = require("vcl_furniture_storage")
local Interiors = require("vcl_interiors")
local Runtime = require("vcl_furniture_runtime")
local Fake = require("vcl_fake_world")

local FRAMES = {
    flat = { x = 100, y = 100, z = 50, heading = 0, n = 1 },
    upstairs = { x = 100, y = 100, z = 53.4, heading = 0, n = 1 },
    villa = { x = 1000, y = 0, z = 5, heading = 0.5, n = 1 },
}
local ZONES = {
    flat = { { x = 100, y = 100, hx = 5, hy = 4, zmin = 49.8, zmax = 52.8 } },
    upstairs = { { x = 100, y = 100, hx = 5, hy = 4, zmin = 53.2, zmax = 56.2 } },
    villa = { { x = 1000, y = 0, hx = 12, hy = 10, zmin = 4, zmax = 16 } },
}

local function setup(opts)
    local s = { owned = { flat = true, upstairs = true, villa = true }, logs = {}, data = {}, gen = 0 }
    s.w = Fake.new(opts)
    local function log(text) s.logs[#s.logs + 1] = text end
    local slots = { {}, {} }
    for a = 1, 2 do
        for i = 1, 4 do
            local key = a .. ":" .. i
            slots[a][i] = { load = function() return s.gen, s.data[key] end, save = function(_, text) s.data[key] = text return true end }
        end
    end
    function s.start()
        s.int = Interiors.new({ store = S.open({ slots = slots }), frames = function(id) return FRAMES[id] end,
            owned = function(id) return s.owned[id] == true end, log = log })
        s.int:tick(1)
        s.rt = Runtime.new({ world = s.w.port, interiors = s.int, ids = function() return { "flat", "upstairs", "villa" } end,
            zones = function(id) return ZONES[id] end, owned = function(id) return s.owned[id] == true end,
            distance = G.zone_distance, log = log, prefs = s.prefs, lift = s.lift })
    end
    function s.run(seconds)
        for _ = 1, math.floor(seconds / 0.05 + 0.5) do
            s.w.advance(0.05)
            s.int:tick(0.05)
            s.rt:tick(0.05)
        end
    end
    function s.logged(text)
        for _, l in ipairs(s.logs) do
            if l:find(text, 1, true) then return true end
        end
        return false
    end
    function s.go(x, y, z) s.w.player = { x = x, y = y, z = z } end
    s.start()
    return s
end

T.test("an item becomes one object at its place, turned, frozen and solid", function()
    T.wait(1)
    local s = setup()
    s.go(100, 100, 50)
    s.int:add("flat", "prop_sofa", 101, 102, 50, 1.5)
    s.run(1)
    T.equal(s.w.count(), 1)
    local o = s.w.at("prop_sofa", 101, 102, 50)
    T.truthy(o ~= nil)
    T.near(o.h, 1.5, 0.001) T.equal(o.frozen, true) T.equal(o.solid, true) T.equal(o.alpha, nil)
    T.equal(s.rt:status("flat").live, 1)
end)

T.test("a ghost item has no collision", function()
    T.wait(1)
    local s = setup()
    s.go(100, 100, 50)
    s.int:add("flat", "prop_rug", 101, 102, 50, 0, 1)
    s.run(1)
    T.equal(s.w.at("prop_rug", 101, 102, 50).solid, false)
end)

T.test("furniture appears on approach and goes when the player leaves, without flicker at the limit", function()
    T.wait(1)
    local s = setup()
    s.go(100, 100, 50)
    for i = 1, 5 do s.int:add("flat", "prop_" .. i, 100 + i * 0.5, 100, 50, 0) end
    s.run(2)
    T.equal(s.w.count(), 5)
    s.go(100 + 5 + 80, 100, 50)       -- 80 m from the zone: between the two distances, stays
    s.run(1)
    T.equal(s.w.count(), 5)
    s.go(100 + 5 + 95, 100, 50)       -- beyond: goes
    s.run(1)
    T.equal(s.w.count(), 0)
    T.truthy(s.logged("VCL|INT|UNLOAD|flat|objects=5"))
    s.go(100 + 5 + 80, 100, 50)       -- back between the two: still gone
    s.run(1)
    T.equal(s.w.count(), 0)
    s.go(100 + 5 + 60, 100, 50)       -- near again: back
    s.run(3)
    T.equal(s.w.count(), 5)
    T.equal(s.int:count("flat"), 5)
end)

T.test("objects are asked for a few at a time, never all at once", function()
    T.wait(1)
    local s = setup({ delay = 0.3 })
    s.go(100, 100, 50)
    for i = 1, 30 do s.int:add("flat", "prop_" .. (i % 4), 96 + (i % 10), 97 + math.floor(i / 10) * 2, 50, 0) end
    s.run(0.05)
    T.truthy(s.w.requests <= Runtime.PER_STEP)
    s.run(0.2)
    T.truthy(s.w.requests <= Runtime.MAX_PENDING)
    s.run(8)
    T.equal(s.w.count(), 30)
    T.equal(s.w.requests, 30)
end)

T.test("a script reload takes the standing objects over: no duplicate, no new request", function()
    T.wait(1)
    local s = setup()
    s.go(100, 100, 50)
    for i = 1, 8 do s.int:add("flat", "prop_chair", 97 + i * 0.7, 100, 50, i * 0.3) end
    s.run(3)
    s.int:flush()
    T.equal(s.w.count(), 8)
    local asked = s.w.requests
    s.start()                          -- the script starts again; the old objects are still in the world
    s.run(3)
    T.equal(s.w.count(), 8)
    T.equal(s.w.requests, asked)
    T.equal(s.rt:status("flat").live, 8)
    -- and they are really held: leaving removes them all
    s.go(900, 900, 50)
    s.run(1)
    T.equal(s.w.count(), 0)
end)

T.test("several loads in a row never pile objects up", function()
    T.wait(1)
    local s = setup()
    s.go(100, 100, 50)
    for i = 1, 6 do s.int:add("flat", "prop_lamp", 97 + i, 101, 50, 0) end
    s.run(2)
    s.int:flush()
    for _ = 1, 4 do
        s.gen = s.gen + 1              -- a story save is loaded
        s.run(1.5)
        T.equal(s.w.count(), 6)
    end
    T.equal(s.w.requests, 6)
end)

T.test("moving an item moves its object; the object is not created again", function()
    T.wait(1)
    local s = setup()
    s.go(100, 100, 50)
    local uid = s.int:add("flat", "prop_table", 101, 101, 50, 0)
    s.run(1)
    local _, handle = s.w.at("prop_table", 101, 101, 50)
    s.int:move("flat", uid, 103, 99, 50, 2)
    s.run(0.2)
    local o, h2 = s.w.at("prop_table", 103, 99, 50)
    T.equal(h2, handle) T.near(o.h, 2, 0.001)
    T.equal(s.w.requests, 1)
    s.int:undo()
    s.run(0.2)
    T.truthy(s.w.at("prop_table", 101, 101, 50) ~= nil)
    T.equal(s.w.count(), 1)
end)

T.test("removing an item deletes its object; undo brings one back", function()
    T.wait(1)
    local s = setup()
    s.go(100, 100, 50)
    local uid = s.int:add("flat", "prop_table", 101, 101, 50, 0)
    s.run(1)
    s.int:remove("flat", uid)
    s.run(0.2)
    T.equal(s.w.count(), 0)
    s.int:undo()
    s.run(1)
    T.equal(s.w.count(), 1)
end)

T.test("an item removed before its object arrived leaves nothing behind", function()
    T.wait(1)
    local s = setup({ delay = 1 })
    s.go(100, 100, 50)
    local uid = s.int:add("flat", "prop_slow", 101, 101, 50, 0)
    s.run(0.3)
    T.equal(s.w.count(), 0) T.equal(s.w.requests, 1)
    s.int:remove("flat", uid)
    s.run(2)
    T.equal(s.w.count(), 0)
    T.equal(s.rt.stats.late, 1)
end)

T.test("a model the game does not know is reported once and never asked for; the item stays in the save", function()
    T.wait(1)
    local s = setup()
    s.w.invalid["prop_from_a_mod"] = true
    s.go(100, 100, 50)
    s.int:add("flat", "prop_from_a_mod", 101, 101, 50, 0)
    s.int:add("flat", "prop_from_a_mod", 102, 101, 50, 0)
    s.run(2)
    T.equal(s.w.requests, 0)
    T.equal(s.rt:status("flat").invalid, 2)
    T.equal(s.int:count("flat"), 2)
    local n = 0
    for _, l in ipairs(s.logs) do if l:find("VCL|INT|MODEL|unknown", 1, true) then n = n + 1 end end
    T.equal(n, 1)
end)

T.test("an object that never comes: called slow after 8 s, given up after 2 minutes, tried again, then left alone", function()
    T.wait(1)
    local s = setup()
    s.w.never["prop_broken"] = true
    s.go(100, 100, 50)
    s.int:add("flat", "prop_broken", 101, 101, 50, 0)
    s.int:add("flat", "prop_fine", 102, 101, 50, 0)
    s.run(9)
    T.equal(s.rt:status("flat").slow, 1)
    T.equal(s.rt:status("flat").failed, 0)
    T.equal(s.rt:status("flat").live, 1)
    T.truthy(s.logged("VCL|INT|SLOW|prop_broken"))
    T.equal(s.w.requests, 2)                        -- and NOT asked for a second time yet
    for _ = 1, 12 do
        T.wait(1)
        s.run(10)
    end
    T.truthy(s.logged("VCL|INT|MISS|prop_broken"))
    for _ = 1, 50 do
        T.wait(1)
        s.run(10)
    end
    T.equal(s.w.requests, 1 + Runtime.MAX_TRIES)    -- one for the good model, MAX_TRIES for the broken one
    T.equal(s.rt:status("flat").failed, 1)
end)

T.test("an object knocked off its spot on arrival is found, put back and frozen: no second request, no loose copy", function()
    T.wait(1)
    local s = setup()
    s.w.shoved["prop_panel"] = { 0.9, -0.4, 0 }
    s.go(100, 100, 50)
    s.int:add("flat", "prop_panel", 103, 101, 50, 0)     -- its neighbour, same model, 2 m away
    s.int:add("flat", "prop_panel", 101, 101, 50, 0)     -- asked last, it arrives first in the fake world: the shoved one
    s.run(0.8)
    T.equal(s.rt:status("flat").live, 1)                 -- the neighbour stands; the first is not seen at its spot
    s.run(1.5)
    T.equal(s.logged("VCL|INT|SLOW|prop_panel"), false)  -- not after 8 seconds: it stands across the way in
    T.truthy(s.logged("VCL|INT|STRAY|prop_panel|101.00|101.00|50.00|from=101.90|100.60|50.00"))
    T.equal(s.rt:status("flat").live, 2)
    T.equal(s.w.requests, 2)
    T.equal(s.w.count("prop_panel"), 2)
    local o = s.w.at("prop_panel", 101, 101, 50)
    T.truthy(o ~= nil)
    T.equal(o.frozen, true)
    T.truthy(s.w.at("prop_panel", 103, 101, 50) ~= nil)  -- the neighbour was not taken for it
    for _ = 1, 16 do
        T.wait(1)
        s.run(10)
    end
    T.equal(s.w.requests, 2)                             -- and it is never asked for again
    T.equal(s.w.count("prop_panel"), 2)
end)

-- A partition: panels of one model side by side, 1.25 m apart (seen in game on 26 Dec 2026: one panel of a stone
-- partition was called slow, given up, asked for again and slow again, among panels that stood).
local function partition(s)
    s.go(100, 100, 50)
    for _, y in ipairs({ 98.75, 101.25, 102.5 }) do s.int:add("flat", "prop_slab", 101, y, 50, 0) end
    s.run(2)
    T.equal(s.rt:status("flat").live, 3)
end

T.test("a panel pushed further than its neighbours stand is found behind them, and put back", function()
    T.wait(1)
    local s = setup()
    partition(s)
    s.w.shoved["prop_slab"] = { 1.6, 0.3, 0 }
    s.int:add("flat", "prop_slab", 101, 100, 50, 0)      -- the hole in the middle: its neighbours are nearer than itself
    s.run(7)
    T.wait(1)
    s.run(3)
    T.truthy(s.logged("|STRAY|prop_slab|101.00|100.00|50.00|from=102.60|100.30|50.00"))
    T.equal(s.rt:status("flat").live, 4)
    T.equal(s.w.requests, 4)
    T.equal(s.w.count("prop_slab"), 4)
    for _, y in ipairs({ 98.75, 100, 101.25, 102.5 }) do
        local o = s.w.at("prop_slab", 101, y, 50)
        T.truthy(o ~= nil and o.frozen, "a panel stands at y = " .. y)
    end
end)

T.test("the game's own object of the same model, further away than a panel of ours, is never taken for the lost one", function()
    T.wait(1)
    local s = setup()
    s.w.objects.native = { model = "prop_slab", x = 103, y = 100, z = 50, h = 0.7, solid = true }
    partition(s)
    s.w.never["prop_slab"] = true
    s.int:add("flat", "prop_slab", 101, 100, 50, 0)      -- never comes
    for _ = 1, 20 do
        T.wait(1)
        s.run(10)
    end
    local o = s.w.objects.native
    T.truthy(o ~= nil and o.x == 103 and o.y == 100 and o.h == 0.7 and o.frozen == nil, "untouched")
    T.equal(s.logged("|STRAY|"), false)
    T.equal(s.rt:status("flat").live, 3)
end)

T.test("a wall piece of the room, held by another part of VCL, does not stop the search, and stays where it is", function()
    T.wait(1)
    local s = setup()
    s.w.objects.wall = { model = "prop_slab", x = 101.6, y = 100, z = 50, h = 0, solid = true }
    s.rt.claims:take("wall", "the room")
    partition(s)
    s.w.shoved["prop_slab"] = { 1.6, 0.3, 0 }
    s.int:add("flat", "prop_slab", 101, 100, 50, 0)
    s.run(7)
    T.wait(1)
    s.run(3)
    T.truthy(s.logged("|STRAY|prop_slab"))
    T.equal(s.rt:status("flat").live, 4)
    T.truthy(s.w.at("prop_slab", 101, 100, 50) ~= nil)
    T.equal(s.w.objects.wall.x, 101.6)
    T.equal(s.w.requests, 4)
end)

-- Panels of a partition, as vcl_architect gives them: two of one model may stand on the very same spot, back to back
-- (the furniture of vcl_interiors never does: it refuses a second item there). The game only tells the nearest object,
-- which may be the twin already held (seen in game on 26 Dec 2026: four stone panels found on their spot after 8 seconds).
local function leaves(s)
    local d = { items = {}, v = 0, n = 0 }
    function d:list() return self.items end
    function d:version() return self.v end
    function d:count() return #self.items end
    function d.put(x, y, h)
        d.n, d.v = d.n + 1, d.v + 1
        d.items[#d.items + 1] = { uid = "p" .. d.n, model = "prop_slab", x = x, y = y, z = 50, h = h or 0, flags = 0 }
        return "p" .. d.n
    end
    function d.away(uid)
        for i = #d.items, 1, -1 do if d.items[i].uid == uid then table.remove(d.items, i) end end
        d.v = d.v + 1
    end
    s.int = { tick = function() end }
    function s.reload()
        s.rt = Runtime.new({ world = s.w.port, interiors = d, ids = function() return { "flat" } end, zones = function(id) return ZONES[id] end,
            owned = function() return true end, distance = G.zone_distance, log = function(t) s.logs[#s.logs + 1] = t end, prefs = s.prefs })
    end
    s.reload()
    s.go(100, 100, 50)
    return d
end

T.test("two panels back to back on one spot are both there at once: the second is seen behind the first", function()
    T.wait(1)
    local s = setup()
    local d = leaves(s)
    d.put(101, 100, 0)
    s.run(1)
    s.w.shoved["prop_slab"] = { 0.004, 0, 0 }            -- the held twin is the nearest one to the spot
    d.put(101, 100, math.pi)
    s.run(1.5)
    T.equal(s.rt:status("flat").live, 2)
    T.equal(s.logged("|SLOW|"), false)
    T.equal(s.w.requests, 2)
end)

T.test("panels back to back, script reload: every one is taken over, none is asked for again", function()
    T.wait(1)
    local s = setup()
    local d = leaves(s)
    for i = 0, 5 do
        d.put(101, 97 + i * 1.25, 0)
        d.put(101, 97 + i * 1.25, math.pi)
        d.put(101.01, 97 + i * 1.25, 0)
    end
    s.run(20)
    T.equal(s.rt:status("flat").live, 18)
    T.equal(s.w.requests, 18)
    T.wait(1)
    s.reload()
    s.run(5)
    T.equal(s.rt:status("flat").live, 18)
    T.equal(s.w.requests, 18)
    T.equal(s.w.count("prop_slab"), 18)
    s.go(400, 100, 50)
    s.run(2)
    T.equal(s.w.count(), 0)                              -- all were held: nothing stays behind
end)

T.test("a panel taken away before it came does not stay behind its twin, and never costs another one its panel", function()
    T.wait(1)
    local s = setup()
    local d = leaves(s)
    d.put(101, 100, 0)
    s.run(1)
    s.w.delays["prop_slab"] = 3
    s.w.shoved["prop_slab"] = { 0.004, 0, 0 }
    local uid = d.put(101, 100, math.pi)
    s.run(0.5)
    d.away(uid)                                          -- on its way, nobody wants it any more
    d.put(101.04, 100, 0)                                -- wanted, on its way too, 4 cm from it
    s.run(9)
    T.equal(s.rt:status("flat").live, 2)
    T.equal(s.w.count("prop_slab"), 2)
    T.truthy(s.w.at("prop_slab", 101, 100, 50, 0.004) ~= nil and s.w.at("prop_slab", 101.04, 100, 50, 0.004) ~= nil)
end)

T.test("a preview over a panel of ours never takes the game's own object that stands behind it", function()
    T.wait(1)
    local s = setup()
    local d = leaves(s)
    d.put(101, 100, 0)
    s.run(1)
    s.w.objects.native = { model = "prop_slab", x = 101.05, y = 100, z = 50, h = 0.7, solid = true }
    s.w.never["prop_slab"] = true
    s.rt:preview_begin("prop_slab", 101, 100, 50, 0)
    s.run(3)
    s.rt:preview_end()
    s.run(1)
    local o = s.w.objects.native
    T.truthy(o ~= nil and o.x == 101.05 and o.h == 0.7 and o.frozen == nil and o.alpha == nil, "untouched")
end)

T.test("a slow object is not mistaken for a neighbour of the same model that is on its own way", function()
    T.wait(1)
    local s = setup()
    s.w.never["prop_panel"] = true
    s.go(100, 100, 50)
    s.int:add("flat", "prop_panel", 101, 101, 50, 0)     -- never comes
    s.run(9)
    T.equal(s.rt:status("flat").slow, 1)
    s.w.never["prop_panel"] = nil
    s.w.delays["prop_panel"] = 0.2
    s.int:add("flat", "prop_panel", 102, 101, 50, 0)     -- asked now, arrives 1 m from the slow one's spot
    s.run(1)
    T.truthy(s.w.at("prop_panel", 102, 101, 50) ~= nil)  -- it stayed on its own spot
    T.equal(s.w.at("prop_panel", 101, 101, 50), nil)
    T.equal(s.logged("|STRAY|"), false)
    T.equal(s.rt:status("flat").live, 1)
end)

T.test("an object that takes 20 seconds to come is taken when it arrives: one request, one object", function()
    T.wait(1)
    local s = setup()
    s.w.delays["prop_heavy"] = 20
    s.go(100, 100, 50)
    s.int:add("flat", "prop_heavy", 101, 101, 50, 0)
    s.run(12)
    T.equal(s.rt:status("flat").slow, 1)
    T.equal(s.w.count(), 0)
    T.wait(1)
    s.run(10)
    T.equal(s.w.requests, 1)
    T.equal(s.w.count("prop_heavy"), 1)
    T.equal(s.rt:status("flat").live, 1)
    T.equal(s.rt:status("flat").slow, 0)
    for _ = 1, 16 do
        T.wait(1)
        s.run(10)
    end
    T.equal(s.w.requests, 1)                        -- never asked for again afterwards
    T.equal(s.w.count("prop_heavy"), 1)
end)

T.test("slow objects do not hold the queue: the good ones behind them still load", function()
    T.wait(1)
    local s = setup()
    s.go(100, 100, 50)
    for i = 1, 8 do
        s.w.never["prop_bad" .. i] = true
        s.int:add("flat", "prop_bad" .. i, 100 + i * 0.3, 101, 50, 0)
    end
    for i = 1, 5 do s.int:add("flat", "prop_ok" .. i, 100 + i * 0.3, 102, 50, 0) end
    T.wait(1)
    s.run(10)
    T.wait(1)
    s.run(10)
    T.equal(s.rt:status("flat").live, 5)
    T.equal(s.rt:status("flat").slow, 8)
end)

T.test("a slow item removed, or a slow item whose player leaves, is deleted when it finally arrives", function()
    T.wait(1)
    local s = setup()
    s.w.delays["prop_heavy"] = 20
    s.go(100, 100, 50)
    local a = s.int:add("flat", "prop_heavy", 101, 101, 50, 0)
    s.int:add("flat", "prop_heavy", 103, 101, 50, 0)
    s.run(10)
    s.int:remove("flat", a)                         -- removed while slow
    s.run(1)
    s.go(1000, 1000, 50)                            -- and the player walks away from the other one
    T.wait(1)
    s.run(15)
    T.equal(s.w.count(), 0)
end)

T.test("two identical models 20 cm apart each get their own object, also after a reload", function()
    T.wait(1)
    local s = setup()
    s.go(100, 100, 50)
    s.int:add("flat", "prop_chair", 101.0, 101, 50, 0)
    s.int:add("flat", "prop_chair", 101.2, 101, 50, 1)
    s.int:add("flat", "prop_chair", 101.4, 101, 50, 2)
    s.run(1)
    T.equal(s.w.count("prop_chair"), 3)
    local requests = s.w.requests
    s.start()                                       -- script reloaded: the objects are still in the world
    s.run(1)
    T.equal(s.w.requests, requests)
    T.equal(s.w.count("prop_chair"), 3)
    T.equal(s.rt:status("flat").live, 3)
    for _, x in ipairs({ 101.0, 101.2, 101.4 }) do T.truthy(s.w.at("prop_chair", x, 101, 50) ~= nil) end
end)

T.test("the script stops while objects are on their way: they are cleaned up at the next start", function()
    T.wait(1)
    local s = setup({ delay = 1 })
    local kept = {}
    s.prefs = { get = function(k) return kept[k] end, set = function(k, v) kept[k] = v end }
    s.start()
    s.go(100, 100, 50)
    s.run(0.6)
    s.rt:preview_begin("prop_sofa", 101, 101, 50, 0)    -- a preview on its way...
    s.run(0.3)
    s.rt:unload()                                       -- ...and the script is switched off
    T.equal(#kept.orphans, 1)
    s.w.advance(2)
    T.equal(s.w.count("prop_sofa"), 1)                  -- it arrived with nobody to take it
    s.start()
    s.go(100, 100, 50)
    s.run(4)
    T.equal(s.w.count("prop_sofa"), 0)
    T.equal(#kept.orphans, 0)
end)

T.test("orphans of the last run never cost an item its object", function()
    T.wait(1)
    local s = setup({ delay = 1 })
    local kept = {}
    s.prefs = { get = function(k) return kept[k] end, set = function(k, v) kept[k] = v end }
    s.start()
    s.go(100, 100, 50)
    s.int:add("flat", "prop_sofa", 101, 101, 50, 0)
    s.run(0.5)                                          -- asked, not here yet
    s.int:tick(1)
    s.rt:unload()
    s.w.advance(2)
    s.start()
    s.go(100, 100, 50)
    s.run(5)
    T.equal(s.w.count("prop_sofa"), 1)                  -- the item adopted it; the orphan watch left it alone
    T.equal(s.rt:status("flat").live, 1)
end)

T.test("a game call that raises does not stop the furniture", function()
    T.wait(1)
    local s = setup()
    s.go(100, 100, 50)
    s.w.port.freeze = function() error("native refused") end
    s.int:add("flat", "prop_sofa", 101, 101, 50, 0)
    s.run(1)
    T.equal(s.w.count(), 1)
    T.truthy(s.logged("VCL|INT|RUNTIME_ERROR|freeze"))
end)

T.test("only owned properties are furnished; a sale removes the objects", function()
    T.wait(1)
    local s = setup()
    s.go(100, 100, 50)
    s.int:add("flat", "prop_sofa", 101, 101, 50, 0)
    s.run(1)
    T.equal(s.w.count(), 1)
    s.owned.flat = false
    s.int:on_sold("flat")
    s.run(1)
    T.equal(s.w.count(), 0)
end)

T.test("two stacked apartments each keep their own furniture", function()
    T.wait(1)
    local s = setup()
    s.go(100, 100, 50)
    s.int:add("flat", "prop_bed", 101, 101, 50, 0)
    s.int:add("upstairs", "prop_bed", 101, 101, 53.4, 0)
    s.run(2)
    T.equal(s.w.count(), 2)
    T.truthy(s.w.at("prop_bed", 101, 101, 50) ~= nil)
    T.truthy(s.w.at("prop_bed", 101, 101, 53.4) ~= nil)
    s.int:clear("flat")
    s.run(0.5)
    T.equal(s.w.count(), 1)
    T.truthy(s.w.at("prop_bed", 101, 101, 53.4) ~= nil)
end)

T.test("we never touch an object we did not take: the game's own props stay", function()
    T.wait(1)
    local s = setup()
    s.w.objects.native1 = { model = "prop_sofa", x = 104, y = 104, z = 50, h = 0, solid = true }
    s.go(100, 100, 50)
    local uid = s.int:add("flat", "prop_sofa", 101, 101, 50, 0)
    s.run(1)
    s.int:remove("flat", uid)
    s.run(1)
    s.rt:unload()
    T.truthy(s.w.objects.native1 ~= nil)
    T.equal(s.w.count(), 1)
end)

T.test("the preview is one see-through object that is moved, then becomes the item", function()
    T.wait(1)
    local s = setup()
    s.go(100, 100, 50)
    s.run(0.6)
    s.rt:preview_begin("prop_sofa", 101, 101, 50, 0)
    T.equal(s.rt:preview_state(), "loading")
    s.run(0.5)
    T.equal(s.rt:preview_state(), "live")
    local o, handle = s.w.at("prop_sofa", 101, 101, 50)
    T.equal(o.solid, false) T.equal(o.alpha, Runtime.PREVIEW_ALPHA)
    for i = 1, 20 do s.rt:preview_move(101 + i * 0.1, 101, 50, i * 0.1) end
    T.equal(s.w.requests, 1)
    local uid = s.int:add("flat", "prop_sofa", 103, 101, 50, 2)
    T.truthy(s.rt:preview_commit("flat", uid))
    s.run(0.5)
    T.equal(s.w.count(), 1) T.equal(s.w.requests, 1)
    local placed, h2 = s.w.at("prop_sofa", 103, 101, 50)
    T.equal(h2, handle) T.equal(placed.solid, true) T.equal(placed.alpha, nil) T.near(placed.h, 2, 0.001)
    T.equal(s.rt:preview_state(), nil)
end)

T.test("a preview that moved before its object arrived is still found and brought along", function()
    T.wait(1)
    local s = setup({ delay = 0.5 })
    s.go(100, 100, 50)
    s.run(0.6)
    s.rt:preview_begin("prop_sofa", 101, 101, 50, 0)
    s.run(0.1)
    s.rt:preview_move(104, 103, 50, 1)
    s.run(1)
    T.equal(s.rt:preview_state(), "live")
    T.truthy(s.w.at("prop_sofa", 104, 103, 50) ~= nil)
    T.equal(s.w.count(), 1)
end)

T.test("a cancelled preview is deleted, even when it arrives late", function()
    T.wait(1)
    local s = setup({ delay = 0.5 })
    s.go(100, 100, 50)
    s.run(0.6)
    s.rt:preview_begin("prop_sofa", 101, 101, 50, 0)
    s.run(0.1)
    s.rt:preview_end()
    s.run(2)
    T.equal(s.w.count(), 0)
    s.rt:preview_begin("prop_sofa", 101, 101, 50, 0)
    s.run(1)
    s.rt:preview_end()
    T.equal(s.w.count(), 0)
end)

T.test("borrowing an item to move it, then cancelling, puts it back exactly", function()
    T.wait(1)
    local s = setup()
    s.go(100, 100, 50)
    local uid = s.int:add("flat", "prop_table", 101, 101, 50, 0.5)
    s.run(1)
    T.truthy(s.rt:preview_borrow("flat", uid))
    local o = s.w.at("prop_table", 101, 101, 50)
    T.equal(o.solid, false) T.equal(o.alpha, Runtime.PREVIEW_ALPHA)
    s.rt:preview_move(104, 99, 50.4, 2)
    s.run(0.3)
    T.truthy(s.w.at("prop_table", 104, 99, 50.4) ~= nil)
    s.rt:preview_end()
    s.run(0.3)
    local back = s.w.at("prop_table", 101, 101, 50)
    T.truthy(back ~= nil) T.near(back.h, 0.5, 0.001) T.equal(back.solid, true) T.equal(back.alpha, nil)
    T.equal(s.w.count(), 1) T.equal(s.int:count("flat"), 1)
end)

T.test("borrowing, moving and confirming keeps the same object at the new place", function()
    T.wait(1)
    local s = setup()
    s.go(100, 100, 50)
    local uid = s.int:add("flat", "prop_table", 101, 101, 50, 0.5)
    s.run(1)
    s.rt:preview_borrow("flat", uid)
    s.rt:preview_move(104, 99, 50, 2)
    T.truthy(s.int:move("flat", uid, 104, 99, 50, 2))
    s.rt:preview_end()
    s.run(0.3)
    T.equal(s.w.count(), 1) T.equal(s.w.requests, 1)
    local o = s.w.at("prop_table", 104, 99, 50)
    T.truthy(o ~= nil) T.equal(o.solid, true) T.equal(o.alpha, nil)
end)

T.test("unload removes every object we hold and keeps the items", function()
    T.wait(1)
    local s = setup()
    s.go(100, 100, 50)
    for i = 1, 7 do s.int:add("flat", "prop_" .. i, 97 + i, 100, 50, 0) end
    s.run(2)
    s.rt:preview_begin("prop_sofa", 101, 103, 50, 0)
    s.run(0.5)
    T.equal(s.w.count(), 8)
    T.equal(s.rt:unload(), 8)
    T.equal(s.w.count(), 0)
    T.equal(s.int:count("flat"), 7)
end)

T.test("400 items load in steps that stay inside the script budget", function()
    T.wait(1)
    local s = setup({ delay = 0.1 })
    s.go(100, 100, 50)
    for i = 1, 400 do
        s.int:add("flat", "prop_" .. (i % 25), 96 + (i % 20) * 0.4, 97 + math.floor(i / 20) * 0.3, 50, 0)
        if i % 50 == 0 then T.wait(1) end
    end
    for _ = 1, 120 do      -- the fake world's "find" walks every object: a few steps per tick keep the TEST in budget
        T.wait(1)
        s.run(0.1)
    end
    T.equal(s.w.count(), 400)
    -- one working step with everything standing: must be far below the budget of a tick
    T.wait(1)
    for _ = 1, 40 do s.rt:tick(0.05) end
end)

T.test("an object the game removed behind our back is noticed and asked for again, once", function()
    T.wait(1)
    local s = setup()
    s.go(100, 100, 50)
    s.int:add("flat", "prop_sofa", 101, 101, 50, 0)
    s.int:add("flat", "prop_lamp", 102, 101, 50, 0)
    s.run(1)
    T.equal(s.w.count(), 2)
    local requests = s.w.requests
    for h, o in pairs(s.w.objects) do
        if o.model == "prop_sofa" then s.w.objects[h] = nil end      -- a story save loaded, the area streamed out...
    end
    s.run(1)
    T.equal(s.w.count("prop_sofa"), 1)
    T.equal(s.w.requests, requests + 1)
    T.truthy(s.logged("VCL|INT|LOST|flat|prop_sofa"))
    T.equal(s.rt:status("flat").live, 2)
end)

T.test("a preview never takes an object that was already standing there", function()
    T.wait(1)
    local s = setup()
    s.go(100, 100, 50)
    s.run(0.6)
    s.w.port.request("prop_sofa", 101, 101, 50)        -- somebody else's sofa (the game's, or another script's)
    s.w.advance(0.5)
    T.equal(s.w.count("prop_sofa"), 1)
    s.rt:preview_begin("prop_sofa", 101, 101, 50, 0)
    s.run(0.5)
    T.equal(s.w.count("prop_sofa"), 2)                  -- ours was created beside it
    s.rt:preview_end()
    s.run(0.2)
    T.equal(s.w.count("prop_sofa"), 1)                  -- only ours was deleted
end)

T.test("a preview cancelled before its object came never deletes the game's own object that stands on the spot", function()
    T.wait(1)
    local s = setup()
    s.go(100, 100, 50)
    s.run(0.6)
    s.w.objects.native = { model = "prop_sofa", x = 101, y = 101, z = 50, h = 0.7, solid = true }
    s.w.delays["prop_sofa"] = 2
    s.rt:preview_begin("prop_sofa", 101.02, 101, 50, 0)
    s.run(0.3)
    T.equal(s.w.requests, 1)
    s.rt:preview_end()
    s.run(1)
    T.truthy(s.w.objects.native ~= nil, "still there")
    s.run(3)                                             -- ours came meanwhile
    T.truthy(s.w.objects.native ~= nil and s.w.objects.native.frozen == nil, "still there, untouched")
end)

T.test("an item removed while its object was on its way, then put back by undo, is not asked for twice", function()
    T.wait(1)
    local s = setup({ delay = 1 })
    s.go(100, 100, 50)
    s.run(0.6)
    local uid = s.int:add("flat", "prop_sofa", 101, 101, 50, 0)
    s.run(0.3)                                           -- asked, not here yet
    s.int:remove("flat", uid)
    s.run(0.2)
    s.int:undo()
    s.run(2)
    T.equal(s.w.requests, 1)
    T.equal(s.w.count("prop_sofa"), 1)
    T.equal(s.rt:status("flat").live, 1)
end)

T.test("a property sold while its furniture is still loading leaves no object behind", function()
    T.wait(1)
    local s = setup({ delay = 1 })
    s.go(100, 100, 50)
    for i = 1, 4 do s.int:add("flat", "prop_chair", 100 + i * 0.5, 101, 50, 0) end
    s.run(0.4)                                          -- some asked, none here yet
    s.owned.flat = false
    s.int:on_sold("flat")
    T.wait(1)
    s.run(4)
    T.equal(s.w.count(), 0)
end)

-- As the game does: a new object stands on its lowest point, whatever point of it was asked for.
local function standing(s, lifts)
    s.lift = function(model) return lifts[model] or 0 end
    s.rt.lift = s.lift
    local request = s.w.port.request
    s.w.port.request = function(model, x, y, z) return request(model, x, y, z + (lifts[model] or 0)) end
end

T.test("a model whose origin is in its middle stands at its very place, once, also after a reload", function()
    T.wait(1)
    local s = setup()
    standing(s, { prop_canvas = 0.66, prop_lamp = 0.995 })
    s.go(100, 100, 50)
    s.int:add("flat", "prop_canvas", 101, 102, 51.4, 0.5)
    s.int:add("flat", "prop_lamp", 102, 102, 52.4, 0)
    s.run(1)
    T.equal(s.w.count(), 2)
    T.truthy(s.w.at("prop_canvas", 101, 102, 51.4) ~= nil)
    T.truthy(s.w.at("prop_lamp", 102, 102, 52.4) ~= nil)
    T.equal(s.w.requests, 2)
    s.int:tick(5)
    s.start()
    s.rt.lift = s.lift
    s.run(1)
    T.equal(s.w.count(), 2)
    T.equal(s.w.requests, 2)
end)

T.test("raised models nobody measured are found at once, each at its own place, once", function()
    T.wait(1)
    local s = setup()
    standing(s, { prop_canvas = 0.66, prop_tv = 0.9 })
    s.rt.lift = function() return 0, true end           -- not in the catalogue: the height is not known
    s.go(100, 100, 50)
    for i = 1, 12 do s.int:add("flat", i % 2 == 0 and "prop_canvas" or "prop_tv", 97 + i * 0.5, 102, 51, 0) end
    s.run(4)                                            -- half the time after which an object is called slow
    T.equal(s.w.count(), 12)
    T.equal(s.w.requests, 12)
    for i = 1, 12 do T.truthy(s.w.at(i % 2 == 0 and "prop_canvas" or "prop_tv", 97 + i * 0.5, 102, 51) ~= nil) end
end)

T.test("a model the game never gives back is not asked for: nothing stays behind that cannot be removed", function()
    T.wait(1)
    local s = setup()
    s.go(100, 100, 50)
    s.int:add("flat", "mint_shower_01a", 101, 101, 50, 0)
    s.run(3)
    T.equal(s.w.requests, 0)
    T.equal(s.w.count(), 0)
    T.equal(s.int:count("flat"), 1)
end)

T.test("a dense flat, left and entered again and again: always the same number of objects, the game's own untouched", function()
    T.wait(1)
    local s = setup()
    standing(s, { prop_3 = 0.4, prop_5 = 0.9 })
    s.w.objects.native1 = { model = "prop_3", x = 103.2, y = 97.4, z = 50.4, h = 0, solid = true }
    s.go(100, 100, 50)
    for i = 1, 60 do
        s.int:add("flat", "prop_" .. (i % 6), 95.5 + (i % 10), 96.5 + math.floor(i / 10), 50 + (i % 6 == 3 and 0.4 or i % 6 == 5 and 0.9 or 0), 0)
    end
    for round = 1, 4 do
        for _ = 1, 6 do s.run(1) T.wait(1) end
        T.equal(s.rt:status("flat").live, 60)
        T.equal(s.w.count(), 61)
        s.go(400, 100, 50)
        s.run(1)
        T.wait(1)
        T.equal(s.w.count(), 1)
        s.go(100, 100, 50)
    end
    local o = s.w.objects.native1
    T.truthy(o ~= nil and o.x == 103.2 and o.y == 97.4 and o.z == 50.4)
end)

-- Put to rest (vcl_performance): the object leaves the world for a while, its item does not.
local function eight()
    local s = setup()
    s.go(100, 100, 50)
    local uids = {}
    for i = 1, 8 do uids[i] = s.int:add("flat", "prop_vase", 95 + i, 100, 50, 0) end
    s.run(2)
    return s, uids
end

T.test("rest: the object goes, the item stays, and the same thing comes back at its place", function()
    T.wait(1)
    local s, u = eight()
    T.truthy(s.rt.active.flat.load_seconds > 0 and s.rt.active.flat.load_seconds < 2)
    local version = s.int:version("flat")
    s.rt:set_resting("flat", { [u[1]] = true, [u[2]] = true })
    s.run(0.5)
    T.equal(s.w.count(), 6) T.equal(s.w.at("prop_vase", 96, 100, 50), nil)
    local st = s.rt:status("flat")
    T.equal(st.live, 6) T.equal(st.resting, 2) T.equal(st.loading, 0) T.equal(st.items, 8)
    T.equal(s.rt:is_resting("flat", u[1]), true) T.equal(s.rt:is_resting("flat", u[3]), false)
    T.equal(s.int:count("flat"), 8) T.equal(s.int:version("flat"), version)
    s.run(20)                                          -- and it is not asked for again
    T.equal(s.w.count(), 6) T.equal(s.w.requests, 8)
    s.rt:set_resting("flat", { [u[2]] = true })
    s.run(1)
    T.truthy(s.w.at("prop_vase", 96, 100, 50) ~= nil)
    T.equal(s.w.count(), 7)
    s.rt:wake_all()
    s.run(1)
    T.equal(s.w.count(), 8) T.equal(s.rt:status("flat").resting, 0)
end)

T.test("rest: a few objects a step, never all at once", function()
    T.wait(1)
    local s, u = eight()
    local set = {}
    for _, uid in ipairs(u) do set[uid] = true end
    s.rt:set_resting("flat", set)
    s.run(0.05)
    T.equal(s.w.count(), 8 - Runtime.REST_STEP)
    s.run(1)
    T.equal(s.w.count(), 0)
end)

T.test("rest: what the player moves or takes in hand comes back and stays; what he removes is gone", function()
    T.wait(1)
    local s, u = eight()
    local set = { [u[1]] = true, [u[2]] = true, [u[3]] = true }
    s.rt:set_resting("flat", set)
    s.run(0.5)
    T.equal(s.w.count(), 5)
    s.int:move("flat", u[1], 96, 103, 50, 1)
    s.run(1)
    T.truthy(s.w.at("prop_vase", 96, 103, 50) ~= nil)
    s.rt:set_resting("flat", { [u[1]] = true, [u[2]] = true, [u[3]] = true })
    s.run(1)
    T.truthy(s.w.at("prop_vase", 96, 103, 50) ~= nil)
    s.int:remove("flat", u[2])
    s.run(1)
    T.equal(s.w.count(), 6) T.equal(s.rt:status("flat").resting, 1)
    T.equal(s.rt:preview_borrow("flat", u[3]), false)      -- not standing: asked for first
    T.equal(s.rt:wake("flat", u[3]), true)
    s.run(1)
    T.equal(s.rt:preview_borrow("flat", u[3]), true)
    s.rt:preview_end()
    s.rt:set_resting("flat", { [u[3]] = true })
    s.run(1)
    T.equal(s.w.count(), 7)
end)

T.test("rest: after leaving, what rested is not created on the way back; unload leaves nothing", function()
    T.wait(1)
    local s, u = eight()
    s.rt:set_resting("flat", { [u[1]] = true, [u[2]] = true })
    s.run(0.5)
    s.go(900, 900, 50)
    s.run(1)
    T.equal(s.w.count(), 0)
    local asked = s.w.requests
    s.go(100, 100, 50)
    s.run(2)
    T.equal(s.w.count(), 6) T.equal(s.w.requests, asked + 6)
    s.rt:unload()
    T.equal(s.w.count(), 0) T.equal(s.int:count("flat"), 8)
end)

T.test("rest: an object still on its way is waited for, then goes; none is left behind", function()
    T.wait(1)
    local s = setup({ delay = 1 })
    s.go(100, 100, 50)
    local uid = s.int:add("flat", "prop_vase", 101, 101, 50, 0)
    s.run(0.3)
    T.equal(s.w.requests, 1)
    s.rt:set_resting("flat", { [uid] = true })
    s.run(3)
    T.equal(s.w.count(), 0) T.equal(s.rt:status("flat").resting, 1)
    s.rt:wake_all()
    s.run(3)
    T.equal(s.w.count(), 1)
end)

T.test("rest: an object that was found standing, not made by us in this run, is never put to rest", function()
    T.wait(1)
    local s = setup()
    s.w.port.request("prop_vase", 101, 101, 50)
    s.w.advance(0.5)
    s.go(100, 100, 50)
    local uid = s.int:add("flat", "prop_vase", 101, 101, 50, 0)
    s.run(1)
    T.equal(s.rt.stats.adopted, 1)
    s.rt:set_resting("flat", { [uid] = true })
    s.run(1)
    T.equal(s.w.count(), 1) T.equal(s.w.deletes, 0)
end)

T.test("only so many may stand for a while: the farthest leave, no other is asked for, all come back ; the save is not touched", function()
    T.wait(1)
    local s = setup()
    s.go(96, 100, 50)
    for i = 0, 9 do s.int:add("flat", "prop_sofa", 96 + i, 100, 50, 0) end
    s.run(3)
    T.equal(s.w.count(), 10)
    s.rt.most = function(id) return id == "flat" and 4 or nil end
    s.run(0.1)
    T.equal(s.w.count(), 4)
    for i = 0, 3 do T.truthy(s.w.at("prop_sofa", 96 + i, 100, 50), "the nearest stay") end
    s.run(5)
    T.equal(s.w.count(), 4)
    T.equal(s.int:count("flat"), 10)
    s.rt.most = nil
    s.run(3)
    T.equal(s.w.count(), 10)
    -- He comes near while there is little room, then goes away: nothing stays behind.
    s.go(5000, 0, 50) s.run(2)
    T.equal(s.w.count(), 0)
    s.rt.most = function() return 3 end
    s.go(96, 100, 50) s.run(3)
    T.equal(s.w.count(), 3)
    s.rt.most = function() return 0 end
    s.run(0.2)
    T.equal(s.w.count(), 0)
    s.go(5000, 0, 50) s.rt.most = nil s.run(5)
    T.equal(s.w.count(), 0)
end)
