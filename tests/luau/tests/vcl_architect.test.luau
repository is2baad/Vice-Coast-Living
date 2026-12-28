-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL Architect: partitions kept as descriptions, turned into fixed panels, saved apart from the furniture,
-- exchanged with VCL Studio, and shown by a runtime of their own.
local T = require("vise_test")
local G = require("vcl_geometry")
local S = require("vcl_furniture_storage")
local Interiors = require("vcl_interiors")
local Runtime = require("vcl_furniture_runtime")
local Project = require("vcl_project")
local Link = require("vcl_studio_link")
local A = require("vcl_architect")
local Fake = require("vcl_fake_world")

local function wall(x1, y1, x2, y2, style, openings)
    return { x1 = x1, y1 = y1, x2 = x2, y2 = y2, z = 0, style = style or "a", openings = openings or {} }
end

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end

-- Every point of a run is covered by a panel, and no panel sticks out of the run.
local function covers(w)
    local L = A.length(w)
    local ux, uy = (w.x2 - w.x1) / L, (w.y2 - w.y1) / L
    local spans = {}
    for _, p in ipairs(A.expand(w)) do
        local len = p.model:find("partition_02", 1, true) and 3.0 or 1.5
        local c = (p.x - w.x1) * ux + (p.y - w.y1) * uy
        local off = math.abs(-(p.x - w.x1) * uy + (p.y - w.y1) * ux)
        T.truthy(off <= A.STAGGER + 0.011)
        spans[#spans + 1] = { c - len / 2, c + len / 2 }
    end
    for _, run in ipairs(A.runs(w)) do
        local at = run[1]
        while at < run[2] - 0.02 do
            local best = nil
            for _, s in ipairs(spans) do
                if s[1] <= at + 0.02 and s[2] > at + 0.02 and s[1] >= run[1] - 0.02 and s[2] <= run[2] + 0.02 then
                    best = math.max(best or 0, s[2])
                end
            end
            T.truthy(best ~= nil)
            at = best
        end
    end
    return #spans
end

T.test("a wall becomes fixed panels that cover it exactly: no scaling, overlap where the length is not a multiple", function()
    T.wait(1)
    T.equal(covers(wall(0, 0, 3, 0)), 1)
    T.equal(covers(wall(0, 0, 6, 0)), 2)
    T.equal(covers(wall(0, 0, 7.4, 0)), 3)            -- 3 panels of 3 m over 7.4 m: they overlap
    T.equal(covers(wall(1, 1, 1, 5.2)), 2)            -- along y
    T.equal(covers(wall(0, 0, 4, 4)), 2)              -- diagonal, 5.66 m
    T.equal(covers(wall(0, 0, 2.2, 0)), 2)            -- shorter than 3 m: two 1.5 m panels
    T.equal(covers(wall(0, 0, 1.5, 0)), 1)
    local p = A.expand(wall(0, 0, 3, 0))[1]
    T.equal(p.model, "prefab_am_wall_partition_02a") T.equal(p.x, 1.5) T.equal(p.y, 0) T.equal(p.angle, 0) T.equal(p.seen, true)
    T.equal(A.expand(wall(1, 1, 1, 5.2))[1].angle, 90)
    T.equal(A.expand(wall(3, 0, 0, 0))[1].angle, 180)
    -- the short family has no finish "a": its first finish stands in, and it is not marked as seen in game
    local short = A.expand(wall(0, 0, 2, 0, "a"))[1]
    T.equal(short.model, "prefab_am_wall_partition_01b") T.equal(short.seen, false)
    T.equal(A.expand(wall(0, 0, 2, 0, "d"))[1].model, "prefab_am_wall_partition_01d")
end)

T.test("an opening is a gap between two solid runs; what cannot be built is refused, never repaired", function()
    T.wait(1)
    local w = wall(0, 0, 8, 0, "c", { { at = 3.2, width = 1.2 } })
    T.equal(A.check(w), true)
    local runs = A.runs(w)
    T.equal(#runs, 2) T.equal(runs[1][2], 3.2) T.near(runs[2][1], 4.4, 1e-9) T.equal(runs[2][2], 8)
    covers(w)
    for _, p in ipairs(A.expand(w)) do
        local len = p.model:find("partition_02", 1, true) and 3.0 or 1.5
        T.truthy(p.x + len / 2 <= 3.21 or p.x - len / 2 >= 4.39)      -- nothing stands in the opening
    end
    local function code(x) local ok, c = A.check(x) return ok or c end
    T.equal(code(wall(0, 0, 1.2, 0)), "too_short")
    T.equal(code(wall(0, 0, 50, 0)), "too_long")
    T.equal(code(wall(0, 0, 5, 0, "z")), "bad_style")
    T.equal(code(wall(0, 0, 5, 0, "a", { { at = 4.5, width = 1 } })), "bad_opening")       -- past the end
    T.equal(code(wall(0, 0, 5, 0, "a", { { at = 1, width = 1 } })), "short_run")           -- 1 m of wall left before it
    T.equal(code(wall(0, 0, 5, 0, "a", { { at = 1.5, width = 0.3 } })), "bad_opening")
    T.equal(code({ x1 = 0, y1 = 0, x2 = "5", y2 = 0, z = 0, style = "a" }), "damaged")
    T.near(A.area({ { 0, 0 }, { 4, 0 }, { 4, 3 }, { 0, 3 } }), 12, 1e-9)
end)

local FRAME = { x = -861.49, y = -1559.15, z = 117.50, heading = 0.698, n = 1 }
local ZONE = { kind = "interior", x = -865.61, y = -1559.99, hx = 6.3, hy = 2.8, heading = 0.698, zmin = 116.2, zmax = 120.6 }

local function world()
    local w = { data = {}, arch = {}, owned = { flat = true }, box = nil, gen = 0, logs = {}, fail = false }
    local function log(t) w.logs[#w.logs + 1] = t end
    local slots = { {}, {} }
    for a = 1, 2 do
        for i = 1, 4 do
            local key = a .. ":" .. i
            slots[a][i] = { load = function() return w.gen, w.data[key] end, save = function(_, text) w.data[key] = text return true end }
        end
    end
    local function aslot(k)
        return { load = function() return w.gen, w.arch[k] end, save = function(_, text)
            if w.fail then return false end
            w.arch[k] = text
            return true
        end }
    end
    local function frames(id) return id == "flat" and FRAME or nil end
    local function owned(id) return w.owned[id] == true end
    function w.start()
        w.int = Interiors.new({ store = S.open({ slots = slots }), frames = frames, owned = owned, log = log })
        w.int:tick(1)
        w.a = A.new({ slots = { aslot("A"), aslot("B") }, frames = frames, owned = owned, log = log })
        w.a:tick(1)
    end
    w.exchange = { read = function() return copy(w.box) end, write = function(v) w.box = copy(v) return true end }
    function w.inside(x, y, z) return G.inside(ZONE, x, y, z, 0.05) end
    function w.export() return Link.export({ exchange = w.exchange, interiors = w.int, id = "flat", name = "Flat", frame = FRAME,
        zones = { ZONE }, architect = w.a }) end
    function w.import(mode) return Link.import({ exchange = w.exchange, interiors = w.int, id = "flat", frame = FRAME,
        inside = w.inside, mode = mode, architect = w.a }) end
    function w.sofa(lx, ly)
        local x, y, z, h = G.to_world(FRAME, lx, ly, -1.0, 0)
        return w.int:add("flat", "prop_sofa_01a", x, y, z, h)
    end
    w.start()
    return w
end

local function lw(x1, y1, x2, y2, style, openings)
    local w = wall(x1, y1, x2, y2, style, openings)
    w.z = -1.0
    return w
end

T.test("walls are kept per save, written in turn in two blocks, and come back after a restart", function()
    T.wait(1)
    local w = world()
    T.equal(w.a:blocked("flat"), nil)
    T.equal(w.a:set_walls("flat", { lw(-6, 0, -6, 4.2, "b"), lw(-6, 2, -1, 2, "c", { { at = 1.8, width = 1.2 } }) }), 2)
    T.equal(w.a:flush(), true)
    T.truthy(w.arch.A ~= nil and w.arch.B == nil)             -- first write: slot A
    T.equal(w.a:add("flat", lw(-9, 1, -9, 4)), 3)
    T.equal(w.a:flush(), true)
    T.truthy(w.arch.B ~= nil)                                 -- second write: the slot that was not current
    local bytes, room = w.a:usage()
    T.truthy(bytes > 0 and bytes < 200 and room == 3900)      -- three walls: well under one save block
    w.start()                                                 -- the script starts again
    local back = w.a:walls("flat")
    T.equal(#back, 3)
    T.equal(back[2].style, "c") T.equal(back[2].openings[1].at, 1.8) T.equal(back[2].openings[1].width, 1.2)
    T.equal(back[3].x1, -9)
    -- a damaged block: the other slot still gives the walls of the write before
    w.arch.B = "VCLA1|9|123|flat\tgarbage"
    w.start()
    T.equal(#w.a:walls("flat"), 2)
    -- an older story save is loaded (its blocks are empty): the walls of the other save do not follow
    w.gen, w.arch = 1, {}
    w.a:tick(1)
    T.equal(#w.a:walls("flat"), 0)
end)

T.test("a change is all or nothing: a bad wall, too many walls or a home that is not owned change nothing", function()
    T.wait(1)
    local w = world()
    T.equal(w.a:set_walls("flat", { lw(-6, 0, -6, 4) }), 1)
    local n, code = w.a:set_walls("flat", { lw(-5, 0, -5, 4), lw(0, 0, 0.5, 0) })
    T.equal(n, nil) T.equal(code, "too_short")
    T.equal(#w.a:walls("flat"), 1) T.equal(w.a:walls("flat")[1].x1, -6)
    local many = {}
    for i = 1, A.MAX_WALLS + 1 do many[i] = lw(-9 + i * 0.01, 0, -9 + i * 0.01, 4) end
    n, code = w.a:set_walls("flat", many)
    T.equal(n, nil) T.equal(code, "limit")
    w.owned.flat = false
    n, code = w.a:set_walls("flat", {})
    T.equal(n, nil) T.equal(code, "not_owned")
    w.owned.flat = true
    -- the same wall twice is kept once
    local kept, repeats = w.a:set_walls("flat", { lw(-6, 0, -6, 4), lw(-6, 0, -6, 4) })
    T.equal(kept, 1) T.equal(repeats, 1)
    -- removing, then taking the change back
    T.equal(w.a:clear("flat"), 0)
    T.equal(w.a:can_revert("flat"), true)
    T.equal(w.a:revert("flat"), 1)
    T.equal(#w.a:walls("flat"), 1)
    -- a refused save is tried again and nothing is lost meanwhile
    w.fail = true
    T.equal(w.a:flush(), false)
    T.equal(#w.a:walls("flat"), 1)
    w.fail = false
    T.equal(w.a:flush(), true)
    -- sold: the walls go
    T.equal(w.a:on_sold("flat"), 1)
    T.equal(#w.a:walls("flat"), 0)
end)

T.test("a project carries walls as version 2; without walls it stays version 1, readable by an older game", function()
    T.wait(1)
    local w = world()
    w.sofa(-3, 1)
    T.equal(w.export(), 1)
    T.equal(w.box.outbox.flat.version, 1)
    T.equal(#w.box.outbox.flat.walls, 0)
    w.a:set_walls("flat", { lw(-6, 0, -6, 4.2, "b", { { at = 1.5, width = 1.2 } }) })
    T.equal(w.export(), 1)
    local p = w.box.outbox.flat
    T.equal(p.version, 2)
    T.equal(Project.check(p), true)
    T.equal(table.concat(p.walls[1], " "), "-6 0 -6 4.2 -1 b 1.5 1.2")
    local back = Project.walls(p)
    T.equal(back[1].openings[1].width, 1.2)
    -- refusals
    local bad = copy(p) bad.walls[1][3] = -6 bad.walls[1][4] = 0.4
    local ok, code = Project.check(bad)
    T.equal(ok, nil) T.equal(code, "bad_wall")
    bad = copy(p) bad.version = 3
    ok, code = Project.check(bad)
    T.equal(code, "newer")
end)

T.test("import brings walls and furniture together, loses no furniture, and a project without walls leaves the walls alone", function()
    T.wait(1)
    local w = world()
    w.sofa(-3, 1) w.sofa(-5, 2.5)
    w.a:set_walls("flat", { lw(-6, 0, -6, 4.2) })
    w.export()
    -- VCL Studio adds a partition, one of them partly outside the home, and sends the project back
    local p = copy(w.box.outbox.flat)
    p.walls[#p.walls + 1] = { -8, 0.5, -8, 4.5, -1.0, "d" }
    p.walls[#p.walls + 1] = { 0, 2, 6, 2, -1.0, "a" }                -- ends at x = 6: outside (the home stops at 2.6)
    p.version = 2
    w.box = { inbox = { flat = p } }
    local res = w.import("replace")
    T.equal(res.placed, 2) T.equal(res.walls, 2) T.equal(res.walls_outside, 1)
    T.equal(w.int:count("flat"), 2)                                   -- no furniture lost
    T.equal(#w.a:walls("flat"), 2)
    T.equal(w.box.inbox.flat, nil)
    -- "add" keeps the walls already there
    w.box = { inbox = { flat = { format = "vcl-project", version = 2, property = { id = "flat" }, models = {}, items = {},
        walls = { { -3, 0.2, -3, 4, -1.0, "a" } } } } }
    res = w.import("add")
    T.equal(res.walls, 3) T.equal(w.int:count("flat"), 2)
    -- a version 1 project (Alpha 6) says nothing about walls: they stay
    w.box = { inbox = { flat = { format = "vcl-project", version = 1, property = { id = "flat" }, models = {}, items = {} } } }
    res = w.import("replace")
    T.equal(res.walls, nil) T.equal(#w.a:walls("flat"), 3) T.equal(w.int:count("flat"), 0)
    w.int:undo()
    T.equal(w.int:count("flat"), 2)
    -- furniture refused (the project is for another home): the walls are not touched either
    w.box = { inbox = { flat = { format = "vcl-project", version = 2, property = { id = "other" }, models = {}, items = {}, walls = {} } } }
    local r, code = w.import("replace")
    T.equal(r, nil) T.equal(code, "other_property") T.equal(#w.a:walls("flat"), 3)
    -- a wall that cannot be built refuses the whole project
    w.box = { inbox = { flat = { format = "vcl-project", version = 2, property = { id = "flat" }, models = {}, items = {},
        walls = { { -3, 0, -3, 0.5, -1.0, "a" } } } } }
    r, code = w.import("replace")
    T.equal(r, nil) T.equal(code, "bad_wall") T.equal(#w.a:walls("flat"), 3) T.equal(w.int:count("flat"), 2)
end)

T.test("panels are placed in the world along the wall, and named so that an unchanged wall keeps its objects", function()
    T.wait(1)
    local w = world()
    w.a:set_walls("flat", { lw(-6, 0, -6, 4.2, "b") })
    local list = w.a:list("flat")
    T.equal(#list, 2)
    local ax, ay = G.to_world(FRAME, -6, 0, -1, 0)
    local bx, by = G.to_world(FRAME, -6, 4.2, -1, 0)
    for _, it in ipairs(list) do
        -- the panel's long side (its own x axis) runs along the wall: both its ends are on the segment
        local ex, ey = math.cos(it.h) * 1.5, math.sin(it.h) * 1.5
        for _, sg in ipairs({ -1, 1 }) do
            local px, py = it.x + sg * ex, it.y + sg * ey
            local t = ((px - ax) * (bx - ax) + (py - ay) * (by - ay)) / (4.2 * 4.2)
            local dx, dy = px - (ax + t * (bx - ax)), py - (ay + t * (by - ay))
            T.truthy(t > -0.01 and t < 1.01 and math.sqrt(dx * dx + dy * dy) < 0.035)
        end
        T.near(it.z, 116.5, 1e-6)
        T.equal(it.model, "prefab_am_wall_partition_02b")
    end
    local uid, v = list[1].uid, w.a:version("flat")
    w.a:add("flat", lw(-9, 1, -9, 4))
    T.truthy(w.a:version("flat") > v)
    T.equal(w.a:list("flat")[1].uid, uid)
    T.equal(w.a:get("flat", uid).x, list[1].x)
    -- two walls on the same line share their panels: each spot is shown once
    w.a:set_walls("flat", { lw(-6, 0, -6, 3), lw(-6, 0, -6, 3, "b"), lw(-6, 3, -6, 0) })
    local spots = {}
    for _, it in ipairs(w.a:list("flat")) do
        T.equal(spots[it.uid], nil)
        spots[it.uid] = true
    end
end)

T.test("a stone partition with two doorways, as built in game: whole in seconds, taken over whole after a reload", function()
    T.wait(1)
    local store, logs = {}, {}
    local function slot(k) return { load = function() return 0, store[k] end, save = function(_, t) store[k] = t return true end } end
    local fake = Fake.new()
    local a = A.new({ slots = { slot("A"), slot("B") }, frames = function() return { x = 100, y = 100, z = 50, heading = 0.35, n = 1 } end,
        owned = function() return true end })
    a:tick(1)
    local function start()
        return Runtime.new({ world = fake.port, interiors = a, ids = function() return { "flat" } end, distance = G.zone_distance,
            zones = function() return { { x = 100, y = 100, hx = 6, hy = 9, zmin = 48, zmax = 53.6 } } end,
            owned = function() return true end, log = function(t) logs[#logs + 1] = t end, tag = "VCL|ARCH" })
    end
    local rt = start()
    local function run(s) for _ = 1, math.floor(s / 0.05 + 0.5) do fake.advance(0.05) a:tick(0.05) rt:tick(0.05) end end
    fake.player = { x = 100, y = 100, z = 50 }
    T.truthy(a:set_walls("flat", { { x1 = -5, y1 = 3, x2 = 5, y2 = 3, z = -1, style = "h", openings = { { at = 1.6, width = 0.9 }, { at = 6.6, width = 0.9 } } },
        { x1 = 0, y1 = 3, x2 = 0, y2 = 8, z = -1, style = "h", openings = {} } }))
    local list, twins = a:list("flat"), 0
    for i, p in ipairs(list) do
        for k = 1, i - 1 do
            local q = list[k]
            if p.model == q.model and math.sqrt((p.x - q.x) ^ 2 + (p.y - q.y) ^ 2) < Runtime.FIND then twins = twins + 1 end
        end
    end
    T.truthy(twins > 0, "this partition has panels back to back on one spot")
    run(7)
    T.equal(rt:status("flat").live, #list)
    T.equal(fake.requests, #list)
    for _, l in ipairs(logs) do T.equal(l:find("|SLOW|", 1, true), nil) end
    T.wait(1)
    rt = start()
    run(4)
    T.equal(rt:status("flat").live, #list)
    T.equal(fake.requests, #list)
    T.equal(fake.count(), #list)
end)

T.test("the runtime shows the panels as solid frozen objects, once, and removes them with the walls", function()
    T.wait(1)
    local frames = { flat = { x = 100, y = 100, z = 50, heading = 0, n = 1 } }
    local zones = { flat = { { x = 100, y = 100, hx = 5, hy = 4, zmin = 49.8, zmax = 53.6 } } }
    local store, logs = {}, {}
    local function slot(k) return { load = function() return 0, store[k] end, save = function(_, t) store[k] = t return true end } end
    local fake = Fake.new()
    local a = A.new({ slots = { slot("A"), slot("B") }, frames = function(id) return frames[id] end, owned = function() return true end })
    a:tick(1)
    local function start()
        return Runtime.new({ world = fake.port, interiors = a, ids = function() return { "flat" } end, zones = function(id) return zones[id] end,
            owned = function() return true end, distance = G.zone_distance, log = function(t) logs[#logs + 1] = t end, tag = "VCL|ARCH" })
    end
    local rt = start()
    local function run(s) for _ = 1, math.floor(s / 0.05 + 0.5) do fake.advance(0.05) a:tick(0.05) rt:tick(0.05) end end
    fake.player = { x = 100, y = 100, z = 50 }
    a:set_walls("flat", { { x1 = -2, y1 = 0, x2 = 4, y2 = 0, z = 0, style = "a", openings = {} } })
    run(2)
    T.equal(fake.count(), 2)
    local o = fake.at("prefab_am_wall_partition_02a", 99.5, 100, 50)
    T.truthy(o ~= nil) T.equal(o.frozen, true) T.equal(o.solid, true)
    local tagged = false
    for _, l in ipairs(logs) do if l:find("VCL|ARCH|LOAD_NEAR|flat", 1, true) then tagged = true end end
    T.truthy(tagged)
    rt = start()                    -- the script is loaded again: the standing panels are taken over, not doubled
    run(2)
    T.equal(fake.count(), 2)
    a:add("flat", { x1 = 0, y1 = 1, x2 = 0, y2 = 4, z = 0, style = "a", openings = {} })
    run(2)
    T.equal(fake.count(), 3)
    a:clear("flat")
    run(2)
    T.equal(fake.count(), 0)
end)

-- Doors ------------------------------------------------------------------------------------------------------------
-- What a version from before the doors makes of a wall's text: the very lines A.decode and its checksum had then.
local function old_version(text)
    local function cm(v) return math.floor(v * 100 + 0.5) end
    local walls, sum = {}, 7
    for part in (text:match("\t(.*)$") .. ";"):gmatch("(.-);") do
        local f = {}
        for x in (part .. ","):gmatch("(.-),") do f[#f + 1] = x end
        if #f < 6 or (#f - 6) % 2 ~= 0 then return nil end
        local v = {}
        for i = 1, #f do
            if i ~= 6 then
                v[i] = tonumber(f[i])
                if not v[i] then return nil end
            end
        end
        local w = { x1 = v[1] / 100, y1 = v[2] / 100, x2 = v[3] / 100, y2 = v[4] / 100, z = v[5] / 100, style = f[6], openings = {} }
        for i = 7, #f, 2 do w.openings[#w.openings + 1] = { at = v[i] / 100, width = v[i + 1] / 100 } end
        if not A.check(w) then return nil end
        walls[#walls + 1] = w
        sum = (sum * 31 + cm(w.x1) + 3 * cm(w.y1) + 5 * cm(w.x2) + 7 * cm(w.y2) + 11 * cm(w.z or 0) + string.byte(w.style)) % 2147483647
        for _, o in ipairs(w.openings) do sum = (sum * 31 + cm(o.at) + 13 * cm(o.width)) % 2147483647 end
    end
    return walls, sum
end

local function with_doors(...)
    local list = {}
    for i, d in ipairs({ ... }) do list[i] = { at = 1.5 + (i - 1) * 3, width = 0.9, door = d } end
    return lw(0, 0, 12, 0, "b", list)
end

T.test("doors: every kind is written and read back, and a wall without door is written as it always was", function()
    T.wait(1)
    local plain = lw(-6, 2, -1, 2, "c", { { at = 1.8, width = 1.2 } })
    T.equal(A.encode({ props = { flat = { walls = { plain } } } }), "flat\t-600,200,-100,200,-100,c,180,120")
    for _, model in ipairs(A.DOOR_MODELS) do
        T.wait(1)
        for _, hinge in ipairs(A.HINGES) do
            for _, swing in ipairs(A.SWINGS) do
                for _, open in ipairs({ true, false }) do
                    local text = A.encode({ props = { flat = { walls = { with_doors({ model = model, hinge = hinge, swing = swing, open = open }) } } } })
                    local o = A.decode(text).props.flat.walls[1].openings[1]
                    T.equal(o.width, 0.9) T.equal(o.door.model, model) T.equal(o.door.hinge, hinge)
                    T.equal(o.door.swing, swing) T.equal(o.door.open, open)
                end
            end
        end
    end
end)

T.test("doors: a version that does not know them loads every wall, with the right checksum", function()
    T.wait(1)
    local walls = { with_doors({ model = "oak", hinge = "right", swing = "both", open = true }, { model = "slim" }, { model = "dark_tall", swing = "out" }),
        lw(-6, 0, -6, 4.2, "b"), lw(0, 0, 4.2, 0, "c", { { at = 1.5, width = 1.2, door = { model = "bath", open = true } } }) }
    local text, sum = A.encode({ props = { flat = { walls = walls } } })
    local old, got = old_version(text)
    T.equal(#old, 3) T.equal(got, sum)
    for i, w in ipairs(old) do
        for k, o in ipairs(w.openings) do
            T.near(o.width, walls[i].openings[k].width, 1e-3)
            T.equal(o.door, nil)
        end
        T.equal(#A.expand(w), #A.expand(walls[i]))
    end
    -- what it writes back has its walls and no door, and is read here
    local again = A.decode(A.encode({ props = { flat = { walls = old } } }))
    T.equal(#again.props.flat.walls, 3) T.equal(again.props.flat.walls[1].openings[1].width, 0.9)
end)

T.test("doors: a damaged one costs the door and never the wall, one from a later version is kept as it is", function()
    T.wait(1)
    local text, sum = A.encode({ props = { flat = { walls = { with_doors({ model = "oak" }) } } } })
    T.truthy(text:find("90.0", 1, true))
    local bad = text:gsub("90%.0(%d%d)", "90.003")
    T.truthy(bad ~= text)
    local doc, got = A.decode(bad)
    T.equal(#doc.props.flat.walls, 1) T.equal(got, sum)
    T.equal(doc.props.flat.walls[1].openings[1].door, nil) T.equal(doc.props.flat.walls[1].openings[1].width, 0.9)
    local later = A.encode({ props = { flat = { walls = { with_doors({ model = "?77", hinge = "right", open = true }) } } } })
    local d = A.decode(later).props.flat.walls[1].openings[1].door
    T.equal(d.model, "?77") T.equal(d.hinge, "right") T.equal(d.open, true)
    T.equal(A.encode(A.decode(later)), later)
end)

T.test("doors: kept over a restart and a change of finish, refused when they make no sense, given to a wall that is there", function()
    T.wait(1)
    local w = world()
    local function first() return w.a:walls("flat")[1].openings[1].door end
    T.equal(w.a:set_walls("flat", { with_doors({ model = "white", hinge = "right" }) }), 1)
    T.equal(w.a:flush(), true)
    w.start()
    T.equal(first().model, "white") T.equal(first().hinge, "right") T.equal(first().swing, "in") T.equal(first().open, false)
    T.equal(w.a:restyle("flat", "d"), 1)
    T.equal(first().model, "white")
    for _, bad in ipairs({ { model = "nothing" }, { model = "oak", hinge = "top" }, { model = "oak", swing = "up" }, { hinge = "left" }, "oak" }) do
        local n, code = w.a:set_walls("flat", { with_doors(bad) })
        T.equal(n, nil) T.equal(code, "bad_door")
    end
    T.equal(first().model, "white")
    -- the same wall again with another door: one wall, the last door
    local a, b = with_doors({ model = "oak" }), with_doors({ model = "dark" })
    local n, repeats = w.a:set_walls("flat", { a, b, with_doors() })
    T.equal(n, 2) T.equal(repeats, 1) T.equal(first().model, "dark")
end)
