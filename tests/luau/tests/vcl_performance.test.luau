-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The frame rate in a furnished home: the meter, the decision, and small decor put to rest in a fake game world whose
-- frame rate follows what stands in it.
local T = require("vise_test")
local P = require("vcl_performance")
local G = require("vcl_geometry")
local S = require("vcl_furniture_storage")
local Interiors = require("vcl_interiors")
local Runtime = require("vcl_furniture_runtime")
local Catalog = require("vcl_furniture_catalog")
local Data = require("vcl_furniture_data")
local Living = require("vcl_living")
local Fake = require("vcl_fake_world")

-- The meter ------------------------------------------------------------------------------------------------------

T.test("meter: median and low rate over the last seconds only", function()
    T.wait(1)
    local m = P.meter(5)
    for _ = 1, 100 do m:feed(1 / 60) end
    T.equal(m:full(), false)
    for _ = 1, 250 do m:feed(1 / 60) end
    T.equal(m:full(), true)
    local median, low = m:stats()
    T.near(median, 60, 0.2) T.near(low, 60, 0.2)
    -- one frame in ten is slow: the median does not see it, the low rate does
    for i = 1, 400 do m:feed(i % 10 == 0 and 1 / 20 or 1 / 60) end
    median, low = m:stats()
    T.near(median, 60, 0.2) T.near(low, 20, 0.2)
    -- what is older than the window is forgotten
    for _ = 1, 160 do m:feed(1 / 30) end
    median, low = m:stats()
    T.near(median, 30, 0.2) T.near(low, 30, 0.2)
end)

T.test("meter: a pause, a loading, a dt that means nothing are left out, and so are the frames just after", function()
    T.wait(1)
    local m = P.meter(5)
    for _ = 1, 320 do m:feed(1 / 60) end
    for _ = 1, 40 do m:feed(0.25) end          -- what VISE gives for any longer frame
    for _ = 1, 3 do m:feed(0.1) end            -- the game catching its breath
    m:feed(0) m:feed(-1) m:feed(nil) m:feed(0 / 0)
    local median, low = m:stats()
    T.near(median, 60, 0.2) T.near(low, 60, 0.2)
    m:clear()
    T.equal(m:full(), false)
    T.equal(m:stats(), nil)
end)

-- The decision ---------------------------------------------------------------------------------------------------

-- Feeds the same rate for a while; returns the first answer and after how many seconds.
local function hold(g, fps, seconds, can)
    for i = 1, math.floor(seconds / 0.5) do
        local what = g:look(0.5, fps, can ~= false)
        if what then return what, i * 0.5 end
    end
    return nil
end

T.test("decision: a short dip changes nothing, a rate that stays low takes one step", function()
    T.wait(1)
    local g = P.governor()
    T.equal(hold(g, P.LOW - 1, P.HOLD - 1), nil)
    T.equal(hold(g, P.LOW + 1, 5), nil)
    T.equal(hold(g, P.LOW - 1, P.HOLD - 1), nil)
    T.equal(hold(g, nil, 5), nil)                       -- nothing measured: nothing decided
    local what, after = hold(g, P.LOW - 4, 60)
    T.equal(what, "reduce") T.equal(after, P.HOLD) T.equal(g.level, 1)
end)

T.test("decision: with too little to put to rest, nothing is tried", function()
    T.wait(1)
    local g = P.governor()
    T.equal(hold(g, 10, 120, false), nil)
    T.equal(g.level, 0)
end)

T.test("decision: a step that brought nothing is taken back, and nothing more is tried", function()
    T.wait(1)
    local g = P.governor()
    T.equal(hold(g, 20, 60), "reduce")
    T.equal(hold(g, 20.2, 60), "undo")
    T.equal(g.level, 0)
    T.equal(hold(g, 20, 600), nil)
    -- a first step that helped is kept when the second one brings nothing
    g = P.governor()
    T.equal(hold(g, 20, 60), "reduce")
    T.equal(hold(g, 24, 1), "kept")
    T.equal(hold(g, 24, 60), "reduce")
    T.equal(hold(g, 24, 60), "undo")
    T.equal(g.level, 1)
    T.equal(hold(g, 24, 600), nil)
end)

T.test("decision: things come back only with margin and time, and only once when it fails", function()
    T.wait(1)
    local g = P.governor()
    hold(g, 24, 60)
    T.equal(hold(g, 32, 1), "kept")                     -- the step brought 8
    T.equal(hold(g, P.LOW + 8, 300), nil)               -- without it the rate would be back at the limit
    T.equal(hold(g, 60, P.CALM - 1), nil)
    T.equal(hold(g, 60, 5), "restore")
    T.equal(g.level, 0)
    T.equal(hold(g, 20, 60), "again")                   -- it was needed after all
    T.equal(g.level, 1)
    T.equal(hold(g, 60, 900), nil)                      -- and stays so: no coming and going
end)

T.test("decision: whatever the rate does, the changes of an hour can be counted on two hands", function()
    T.wait(1)
    local g, seed, changes, rate = P.governor(), 7, 0, 30
    for i = 1, 7200 do
        if i % 40 == 1 then
            seed = (seed * 1103515245 + 12345) % 2147483648
            rate = 15 + seed % 50
        end
        local what = g:look(0.5, rate, true)
        if what and what ~= "kept" then changes = changes + 1 end
    end
    T.truthy(changes <= 10, "changes: " .. changes)
end)

-- What is small decor --------------------------------------------------------------------------------------------

T.test("small decor: by class and by box; never a seat, a bed, a lamp, a table, a kitchen unit or a door", function()
    T.wait(1)
    local cat = Catalog.new(Data)
    repeat T.wait(1) until cat:warm(400)
    local c = P.classes(Data)
    repeat T.wait(1) until c:warm(200)
    local function small(m) return c:size(m, cat:def(m)) ~= nil end
    for _, m in ipairs({ "prop_am_vase_11a", "prop_am_cup_mug_alien_01a", "prop_am_book_fiction_01a", "prop_am_lucky_cat_01a", "prop_am_clock_wall_01a" }) do
        T.truthy(small(m), m)
    end
    for _, m in ipairs({ "prop_am_vase_bamboo_01a", "prop_am_candle_01a", "mint_rug_02a", "prop_am_bed_queen_03a", "prop_am_faucet_01a",
        "prop_am_table_makeup_stool_01a", "prop_am_toy_figurine_09a", "prop_am_chair_arm_04a", "not_in_the_catalogue" }) do
        T.equal(small(m), false, m)
    end
    -- the whole catalogue
    local n, rows = 0, 0
    for _, k in ipairs(Data.categories) do
        for _, sub in ipairs(k.subs) do
            for _, e in ipairs(cat:entries(k.id, sub.id)) do
                rows = rows + 1
                if rows % 100 == 0 then T.wait(1) end
                if c:size(e.models[1], e) then
                    n = n + 1
                    for i = 1, 3 do T.truthy(e.bb_max[i] - e.bb_min[i] <= P.SIDE + 1e-9, e.models[1]) end
                    T.equal(Living.classify(e.models[1]), nil, e.models[1])
                    T.truthy(k.id ~= "lighting" and k.id ~= "construction" and k.id ~= "living" and k.id ~= "bedroom", e.models[1])
                end
            end
        end
    end
    T.truthy(n > 300, "small models: " .. n)
end)

-- In a home ------------------------------------------------------------------------------------------------------

local FRAME = { x = 100, y = 100, z = 50, heading = 0, n = 1 }
local ZONES = { { x = 100, y = 100, hx = 8, hy = 8, zmin = 49.8, zmax = 52.8 } }
local SMALL = { "prop_am_vase_11a", "prop_am_book_fiction_01a", "prop_am_cup_mug_alien_01a" }

local function setup(opts)
    opts = opts or {}
    local s = { logs = {}, data = {}, prefs = opts.prefs or {}, editing = false, busy = false, inside = true, base = 1 / 60, each = 0 }
    s.w = Fake.new({ delay = 0.1 })
    s.w.player = { x = 100, y = 93, z = 50 }
    local function log(text) s.logs[#s.logs + 1] = text end
    local slots = { {}, {} }
    for a = 1, 2 do
        for i = 1, 4 do
            local key = a .. ":" .. i
            slots[a][i] = { load = function() return 0, s.data[key] end, save = function(_, text) s.data[key] = text return true end }
        end
    end
    local owned = function(id) return id == "flat" end
    s.int = Interiors.new({ store = S.open({ slots = slots }), frames = function() return FRAME end, owned = owned, log = log })
    s.int:tick(1)
    s.rt = Runtime.new({ world = s.w.port, interiors = s.int, ids = function() return { "flat" } end, zones = function() return ZONES end,
        owned = owned, distance = G.zone_distance, log = log })
    s.cat = opts.cat
    s.perf = P.new({
        runtime = s.rt, data = Data, def = function(m) return s.cat:def(m) end, log = log,
        prefs = { get = function(k) return s.prefs[k] end, set = function(k, v) s.prefs[k] = v end },
        where = function()
            if not s.inside then return nil end
            return "flat", s.w.player.x, s.w.player.y, s.w.player.z
        end,
        editing = function() return s.editing end, busy = function() return s.busy end,
    })
    -- 24 small things along the room, 6 pieces that must never go
    for i = 1, opts.small or 24 do s.int:add("flat", SMALL[i % 3 + 1], 93.5 + (i % 8) * 0.8, 93.5 + math.floor(i / 8) * 4, 50.8, 0) end
    for i = 1, 6 do s.int:add("flat", "prop_am_chair_arm_04a", 93 + i * 2, 100, 50, 0) end
    -- Runs the game: a frame lasts longer with every object that stands.
    function s.run(seconds)
        local left, n = seconds, 0
        while left > 0 do
            local dt = s.base + s.each * s.w.count()
            s.w.advance(dt) s.int:tick(dt) s.rt:tick(dt) s.perf:tick(dt)
            left = left - dt
            n = n + 1
            if n % 50 == 0 then T.wait(1) end
        end
    end
    function s.resting() return s.rt:status("flat").resting end
    function s.lines(part)
        local out = {}
        for _, l in ipairs(s.logs) do if l:find("VCL|PERF|", 1, true) and (not part or l:find(part, 1, true)) then out[#out + 1] = l end end
        return out
    end
    return s
end

local cat
local function catalogue()
    if not cat then
        cat = Catalog.new(Data)
        repeat T.wait(1) until cat:warm(400)
    end
    return cat
end

T.test("a home that runs well: everything stands, one line in the log when he leaves", function()
    T.wait(1)
    local s = setup({ cat = catalogue() })
    s.run(30)
    T.equal(s.w.count(), 30) T.equal(s.resting(), 0) T.equal(#s.lines(), 0)
    local sum = s.perf:summary("flat")
    T.equal(sum.small, 24) T.equal(sum.resting, 0) T.equal(sum.mode, "auto")
    s.inside = false
    s.w.player = { x = 900, y = 900, z = 50 }
    s.run(2)
    T.equal(s.w.count(), 0)
    local l = s.lines()
    T.equal(#l, 1)
    T.truthy(l[1]:find("^VCL|PERF|flat|fps_median=60%.0|fps_low=60%.0|objects=30|small=24|resting=0|load_seconds=%d+%.%d|unload_seconds=%d+%.%d|") ~= nil, l[1])
end)

T.test("too slow because of what stands: small decor rests step by step, the farthest first; the save is not touched", function()
    T.wait(1)
    local s = setup({ cat = catalogue() })
    s.base, s.each = 1 / 60, 0.0008                     -- 30 objects: 24.6 a second ; without small decor: 46
    s.run(3)
    s.int:flush()
    local saved, version = s.data["1:1"], s.int:version("flat")
    s.run(9)
    local first = s.resting()
    T.truthy(first > 0 and first < 24, "first step: " .. first)
    T.equal(s.w.count("prop_am_chair_arm_04a"), 6)
    -- he stands at y = 93: the things that rest are not those beside him
    for _, e in pairs(s.rt.active.flat.ents) do
        if e.state == "rest" then T.truthy(e.y > 97, "rests at " .. e.y) end
    end
    s.run(60)
    T.equal(s.w.count(), 30 - s.resting())
    T.equal(s.int:count("flat"), 30) T.equal(s.int:version("flat"), version) T.equal(s.data["1:1"], saved)
    T.truthy(#s.lines("event=reduce") >= 1) T.truthy(#s.lines("event=kept") >= 1)
    T.equal(#s.lines("event=restore"), 0)
    local n = s.resting()
    s.run(60)
    T.equal(s.resting(), n)                             -- settled
    T.truthy(#s.lines() <= 6)
    -- the load is gone for good: everything comes back
    s.each = 0
    s.run(200)
    T.equal(s.resting(), 0) T.equal(s.w.count(), 30)
end)

T.test("too slow for another reason: one step is tried, brings nothing, and everything is back for good", function()
    T.wait(1)
    local s = setup({ cat = catalogue() })
    s.base = 1 / 20
    s.run(150)
    T.equal(s.w.count(), 30) T.equal(s.resting(), 0)
    T.equal(#s.lines("event=reduce"), 1) T.equal(#s.lines("event=undo"), 1)
end)

T.test("edit mode: everything stands; afterwards what he moved or placed stays, the rest may go again", function()
    T.wait(1)
    local s = setup({ cat = catalogue() })
    s.each = 0.0008
    s.run(40)
    local n = s.resting()
    T.truthy(n > 0)
    local uid
    for _, e in pairs(s.rt.active.flat.ents) do if e.state == "rest" then uid = e.uid break end end
    s.editing = true
    s.run(3)
    T.equal(s.resting(), 0) T.equal(s.w.count(), 30)
    T.truthy(s.rt:preview_borrow("flat", uid))          -- in his hand
    s.rt:preview_end()
    local new = s.int:add("flat", "prop_am_vase_11a", 106, 107, 50, 0)
    s.run(1)
    s.editing = false
    s.run(P.AFTER_EDIT + 3)
    T.truthy(s.resting() > 0)
    s.run(60)
    T.equal(s.rt:is_resting("flat", uid), false) T.equal(s.rt:is_resting("flat", new), false)
    T.equal(s.rt.active.flat.ents[uid].state, "live") T.equal(s.rt.active.flat.ents[new].state, "live")
end)

T.test("a thing he lights up comes back", function()
    T.wait(1)
    local s = setup({ cat = catalogue() })
    s.each = 0.0008
    s.run(40)
    local uid
    for _, e in pairs(s.rt.active.flat.ents) do if e.state == "rest" then uid = e.uid break end end
    s.int:move("flat", uid, nil, nil, nil, nil, 2)
    s.run(3)
    T.equal(s.rt.active.flat.ents[uid].state, "live")
end)

T.test("leaving and coming back: what rested is not even created, nothing is left behind, nothing is lost", function()
    T.wait(1)
    local s = setup({ cat = catalogue() })
    s.each = 0.0008
    s.run(60)
    local n = s.resting()
    T.truthy(n > 0)
    s.inside = false
    s.w.player = { x = 900, y = 900, z = 50 }
    s.run(3)
    T.equal(s.w.count(), 0)
    T.equal(#s.lines("event=leave"), 1)
    local asked = s.w.requests
    s.w.player = { x = 100, y = 93, z = 50 }
    s.inside = true
    s.run(3)
    T.equal(s.w.count(), 30 - n) T.equal(s.w.requests, asked + 30 - n)
    -- much later, the home is given its chance again
    s.inside = false
    s.w.player = { x = 900, y = 900, z = 50 }
    s.each = 0
    s.run(3)
    s.perf.clock = s.perf.clock + P.REMEMBER
    s.w.player = { x = 100, y = 93, z = 50 }
    s.inside = true
    s.run(4)
    T.equal(s.w.count(), 30)
    s.perf:stop() s.rt:unload()
    T.equal(s.w.count(), 0) T.equal(s.int:count("flat"), 30)
end)

T.test("the setting: always everything brings all back at once and is remembered", function()
    T.wait(1)
    local s = setup({ cat = catalogue() })
    s.each = 0.0008
    s.run(40)
    T.truthy(s.resting() > 0)
    s.perf:set_mode("all")
    s.run(3)
    T.equal(s.resting(), 0) T.equal(s.w.count(), 30)
    s.run(60)
    T.equal(s.resting(), 0) T.equal(s.prefs.small_decor, "all")
    local again = setup({ cat = catalogue(), prefs = s.prefs })
    T.equal(again.perf.mode, "all")
    s.perf:set_mode("auto")
    s.run(40)
    T.truthy(s.resting() > 0)
end)

T.test("a menu open, or too few small things: nothing is decided", function()
    T.wait(1)
    local s = setup({ cat = catalogue() })
    s.each, s.busy = 0.0008, true
    s.run(40)
    T.equal(s.resting(), 0)
    local few = setup({ cat = catalogue(), small = P.LEAST - 1 })
    few.base = 1 / 20
    few.run(40)
    T.equal(few.resting(), 0) T.equal(#few.lines(), 0)
end)

T.test("he crosses the home: what he comes near stands again, others rest instead, now and then only", function()
    T.wait(1)
    local s = setup({ cat = catalogue() })
    s.each = 0.0008
    s.run(60)
    local n, before = s.resting(), s.w.deletes
    s.w.player = { x = 100, y = 107, z = 50 }
    s.run(P.RERANK + 6)
    T.equal(s.resting(), n)
    T.truthy(s.w.deletes > before)
    for _, e in pairs(s.rt.active.flat.ents) do
        if e.state == "rest" then T.truthy(e.y < 105, "rests at " .. e.y) end
    end
    local after = s.w.deletes
    s.run(P.RERANK * 2)
    T.equal(s.w.deletes, after)                         -- he stands still: so does everything
end)

T.test("a full home, 400 pieces: a choice and a quiet tick stay far below what one tick may cost", function()
    T.wait(1)
    local s = setup({ cat = catalogue(), small = 0 })
    for i = 1, 390 do
        s.int:add("flat", SMALL[i % 3 + 1], 93.5 + (i % 26) * 0.5, 93.5 + math.floor(i / 26) * 0.9, 50, 0)
        if i % 40 == 0 then T.wait(1) end
    end
    -- the fake world walks every object to find one: a tick each keeps the TEST in budget
    for _ = 1, 900 do
        T.wait(1)
        s.w.advance(0.05) s.rt:tick(0.05) s.perf:tick(0.05)
        if s.rt:settled("flat") and s.perf.visit and s.perf.visit.small then break end
    end
    T.equal(s.w.count(), 396)
    local v = s.perf.visit
    T.equal(v.small, 390)
    v.home.gov.level = 1
    T.wait(1)
    for _ = 1, 3 do s.perf:apply(v) end                 -- three choices in one tick: one costs under a third of it
    T.wait(1)
    v.home.gov.level = 0
    s.perf:apply(v)
    T.wait(1)
    for _ = 1, 100 do s.perf:tick(1 / 60) end           -- 1.7 s, looks included: under 1 200 steps a tick
    T.equal(s.w.count(), 396)
end)
