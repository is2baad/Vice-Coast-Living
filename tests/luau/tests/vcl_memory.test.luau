-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The memory of the script: VISE gives 16 MiB for everything. What is used and put away (a page of the catalogue, a home full
-- of furniture walked away from, a room, a plan imported again and again) must leave nothing behind.
local T = require("vise_test")
local Memory = require("vcl_memory")
local Claims = require("vcl_claims")
local Fake = require("vcl_fake_world")
local G = require("vcl_geometry")
local S = require("vcl_furniture_storage")
local Interiors = require("vcl_interiors")
local Furniture = require("vcl_furniture_runtime")

local level = require("vcl_held")       -- KiB really held, right after a full collection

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
local function size(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

T.test("a module is loaded when one of its fields is read or written, once", function()
    local lazy = Memory.lazy("vcl_geometry")
    T.equal(rawget(lazy, "zone_distance"), nil)
    T.equal(lazy.zone_distance, G.zone_distance)
    T.equal(lazy.no_such_field, nil)
    local other = Memory.lazy("vcl_claims")
    local before = Claims.CLOSER
    other.CLOSER = 7
    T.equal(Claims.CLOSER, 7)
    other.CLOSER = before
    local missing = Memory.lazy("vcl_there_is_no_such_module")
    T.truthy(not pcall(function() return missing.anything end))
end)

T.test("the catalogue opened, searched and closed again and again: nothing of it stays", function()
    local Catalog = require("vcl_furniture_data")
    local before = level()
    for round = 1, 20 do
        T.wait(1)
        local c = Catalog.categories[round % #Catalog.categories + 1]
        local seen = 0
        for _, e in ipairs(Catalog.entries(c, c.subs[1])) do
            seen = seen + #e.name
            if seen > 3000 then break end
        end
        T.wait(1)
        T.truthy(#Catalog.search("sofa", 60) > 5)
    end
    -- (the rows are pages of their own since the catalogue is no longer loaded whole with the script: they go once nobody reads them)
    Memory.tick(Memory.KEEP)
    local after = level()
    T.truthy(after - before < 64, before .. " -> " .. after .. " KiB")
end)

T.test("a home of 350 pieces walked to and from thirty times: every object, claim and record goes, and the memory with them", function()
    local s = furnished()
    T.equal(s.int:set_items("home", plan(350, 0)), 350)
    s.int:tick(5)
    local before
    for round = 1, 30 do
        s.w.player = { x = 100, y = 100, z = 50 }
        s.run(round == 1 and 40 or 4)                  -- the first time it stands whole; then he turns back on the way too
        if round == 1 then T.equal(s.rt:status("home").live, 350) end
        s.w.player = { x = 2000, y = 0, z = 0 }
        s.run(round % 5 == 0 and 14 or 2)
        if round == 5 then before = level() end
    end
    s.run(60)
    T.equal(s.w.count(), 0)
    T.equal(next(s.rt.active), nil)
    T.equal(next(s.rt.tracked), nil)
    T.equal(#s.rt.watch, 0)
    T.equal(next(s.claims.spots), nil)
    T.equal(next(s.claims.held), nil)
    local after = level()
    T.truthy(after - before < 64, before .. " -> " .. after .. " KiB")
end)

T.test("a piece that stands weighs little: what served to wait for it is let go, and a stored piece has eight fields", function()
    local s = furnished()
    s.int:set_items("home", plan(60, 0))
    s.w.player = { x = 100, y = 100, z = 50 }
    s.run(12)
    T.equal(s.rt:status("home").live, 60)
    for _, e in pairs(s.rt.active.home.ents) do
        T.equal(e.ask, nil)
        T.truthy(size(e) <= 16, "a table of 17 fields weighs twice one of 16: " .. size(e))
    end
    local doc = S.decode(S.encode(s.int.doc))
    local it = doc.props.home.items[1]
    it.uid = 1                                              -- (given by vcl_interiors)
    T.truthy(size(it) <= 8, "a table of 9 fields weighs twice one of 8: " .. size(it))
    T.equal(S.encode(doc), S.encode(s.int.doc))
end)

T.test("the memory line: one per moment, with the lowest and the highest figure of its seconds; one now and then without any", function()
    local said, value = {}, 5000
    local log = Memory.log(function(text) said[#said + 1] = text end, function() return value end)
    log:moment("load")
    for i = 1, 199 do value = 5000 + i % 50 log:tick(0.1) end
    T.equal(#said, 0)
    value = 6000
    log:tick(0.2)
    T.equal(said[1], "VCL|MEM|load|used=6000|low=5000|high=6000")
    for _ = 1, 500 do log:tick(1) end
    T.equal(#said, 1, "nothing more to say")
    log:moment("inside")
    value = 7000
    log:tick(1)
    log:moment("outside")
    T.equal(said[2], "VCL|MEM|inside|used=7000|low=7000|high=7000", "left at once: told all the same")
    for _ = 1, 21 do log:tick(1) end
    T.equal(#said, 3)
    for _ = 1, Memory.EVERY + 21 do log:tick(1) end
    T.equal(#said, 4)
    T.equal(said[4]:sub(1, 16), "VCL|MEM|running|")
    T.truthy(Memory.log(print).read() > 100, "gcinfo is there")
end)

T.test("a handle the game gave to an object of its own, far away, is not deleted with the furniture", function()
    local s = furnished()
    s.int:set_items("home", plan(3, 0))
    s.w.player = { x = 100, y = 100, z = 50 }
    s.run(3)
    T.equal(s.rt:status("home").live, 3)
    local first = s.rt.active.home.ents[s.rt.active.home.order[1]].handle
    s.w.objects[first].x = 400
    s.w.player = { x = 2000, y = 0, z = 0 }
    s.run(3)
    T.equal(s.w.count(), 1)
    T.truthy(s.w.objects[first] ~= nil)
end)

T.test("the work of a tick that VISE stopped for good goes on in a spare handler", function()
    local handlers, said, done, fail = {}, {}, 0, false
    Memory.kept({ on_tick = function(fn) handlers[#handlers + 1] = fn end, log = function(t) said[#said + 1] = t end,
        run = function(dt) if fail then error("too long") end done = done + dt end })
    T.equal(#handlers, Memory.MOST + 1)                         -- all of them asked for at the start: later VISE refuses
    -- As VISE does: a handler that raises is never called again.
    local function tick(n)
        for _ = 1, n do
            for i = 1, #handlers do if handlers[i] and not pcall(handlers[i], 1) then handlers[i] = false end end
        end
    end
    tick(100)
    T.equal(done, 100)                                          -- once a tick, whatever the number of handlers
    T.equal(#said, 0)
    for n = 1, Memory.MOST do
        fail = true
        tick(1)
        fail = false
        local before = done
        tick(Memory.STILL - 2)
        T.equal(done, before)                                   -- a short pause is not a stop
        tick(6)
        T.truthy(done > before)
        T.equal(#said, n)
        T.truthy(said[n]:find("goes on|" .. n .. " of " .. Memory.MOST, 1, true))
    end
    fail = true
    tick(1)
    fail = false
    local before = done
    tick(500)
    T.equal(done, before)                                       -- the last one is not replaced
    T.equal(#said, Memory.MOST)
end)

T.test("VCL keeps room for the handlers of others: VISE takes 8 for a script", function()
    -- the entry: the work and its spare, the guard of the tablet, its model, the people, the cinema
    T.truthy(Memory.MOST + 1 + 4 <= 6)
end)

T.test("a page module: loaded when asked, kept while it is used, let go after a while, there again when asked", function()
    Memory.tick(Memory.KEEP + 1)                -- (what the tests above used)
    local before = #Memory.there()
    local sky = Memory.spare("vcl_skyline")
    T.equal(#Memory.there(), before, "nothing is loaded yet")
    T.truthy(sky.new or next(require("vcl_skyline")) ~= nil)
    T.equal(#Memory.there(), before + 1)
    local first = Memory.part("vcl_skyline")
    Memory.tick(Memory.KEEP - 1)
    T.equal(Memory.part("vcl_skyline"), first, "still the same one")
    Memory.tick(Memory.KEEP - 1)
    T.equal(Memory.part("vcl_skyline"), first, "each use begins the wait again")
    Memory.tick(Memory.KEEP + 1)
    T.equal(#Memory.there(), before, "let go")
    T.truthy(Memory.part("vcl_skyline") ~= first, "made again: the host kept nothing of it")
    Memory.tick(Memory.KEEP + 1)
    T.equal(require("vcl_skyline"), require("vcl_skyline"), "an ordinary require still gives one module")
end)

T.test("a module that is no page is given as it is, one that fails says why", function()
    T.equal(Memory.part("vcl_geometry"), G)
    local ok, err = pcall(Memory.part, "vcl_no_such_module")
    T.truthy(not ok and err ~= nil)
    Memory.tick(Memory.KEEP + 1)
end)

T.test("the functions of a class that live in a page, and an object that rests without its code", function()
    local C = {}
    Memory.parts(C, "vcl_geometry", { "distance" })
    T.equal(C.distance(0, 0, 0, 3, 4, 0), 5)
    local obj = Memory.rest("vcl_placement", { world = {}, runtime = {} }, { active = function() return false end }, { "t" })
    local loaded = #Memory.there()
    T.equal(obj:active(), false)
    T.equal(obj.t, nil)
    T.equal(#Memory.there(), loaded, "what it answers at rest loads nothing")
end)

T.test("a value of a page asked at every tick keeps it: nothing is loaded again and again", function()
    local first = Memory.part("vcl_skyline")
    for _ = 1, 100 do
        Memory.tick(1)
        T.equal(Memory.part("vcl_skyline"), first)
    end
    Memory.tick(Memory.KEEP + 1)
end)
