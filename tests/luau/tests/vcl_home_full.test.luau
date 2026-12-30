-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- How much furniture a home holds: never more than 266 of our objects at any instant, those on their way in and out counted, whatever
-- the save or a plan of VCL Studio holds ; and nothing of the save is lost for it.
local T = require("vise_test")
local G = require("vcl_geometry")
local S = require("vcl_furniture_storage")
local Claims = require("vcl_claims")
local Fake = require("vcl_fake_world")
local Interiors = require("vcl_interiors")
local Link = require("vcl_studio_link")
local Placement = require("vcl_placement")
local Runtime = require("vcl_furniture_runtime")
local Stage = require("vcl_stage")
local okF, Full = pcall(require, "vcl_home_full")
if not okF then Full = nil end

local MOST = 266
local FRAME = { x = 100, y = 100, z = 50, heading = 0, n = 1 }
local ZONE = { { x = 100, y = 100, hx = 12, hy = 12, zmin = 49, zmax = 55 } }

local function piece(i) return { model = "prop_" .. i % 30, x = 90 + i % 20, y = 90 + math.floor(i / 20), z = 50, h = 0, flags = 0 } end
-- o: things, walls, room (objects of the shell), slow (seconds an object takes to go)
local function home(o)
    local s = { o = o, logs = {}, said = {}, data = {}, prefs = {}, worst = 0, dice = o.seed or 1 }
    function s.rnd(n) s.dice = (s.dice * 1103515245 + 12345) % 2147483648 return math.floor(s.dice / 65536) % n end
    s.w = Fake.new({ delay = 0.1 })
    local port, dying = s.w.port, {}
    local plain = port.delete
    port.delete = function(h) if s.w.objects[h] and not dying[h] then dying[h] = s.w.now + (o.slow or 0) * (0.3 + s.rnd(10) / 10) end end
    s.w.player = { x = 100, y = 100, z = 50 }
    local slots = { {}, {} }
    for a = 1, 2 do for i = 1, 4 do
        local key = a .. ":" .. i
        slots[a][i] = { load = function() return 0, s.data[key] end, save = function(_, text) s.data[key] = text return true end }
    end end
    local function open() local int = Interiors.new({ store = S.open({ slots = slots }), frames = function() return FRAME end, owned = function() return true end, log = function() end }) int:tick(1) return int end
    -- An old save: written without a limit.
    local first, list = open(), {}
    for i = 1, o.things do list[i] = piece(i) end
    T.wait(1)
    if #list > 0 then T.equal(first:set_items("flat", list), o.things) end
    T.wait(1)
    first:tick(5) first:flush()
    T.wait(1)
    s.room, s.panels, s.version = o.room, o.walls, 1
    local walls = {}
    function walls:list()
        if s.panel_list == nil or #s.panel_list ~= s.panels then
            s.panel_list = {}
            for i = 1, s.panels do s.panel_list[i] = { uid = "w" .. i, model = "wall_" .. i % 5, x = 90 + i % 20, y = 90 + math.floor(i / 20), z = 53, h = 0, flags = 0 } end
        end
        return s.panel_list
    end
    function walls:version() return s.panels end
    function walls:count() return s.panels end
    local keep = { get = function(k) return s.prefs[k] end, set = function(k, v) s.prefs[k] = v end }
    local world = {}
    for k, v in pairs(port) do world[k] = v end
    function s.start()
        s.int = open()
        s.claims = Claims.new()
        s.stage = Stage.new({ claims = s.claims })
        for k, v in pairs(world) do port[k] = v end
        s.stage:watch(port)
        s.claims.room = function() return s.stage:free() end
        local function runtime(from) return Runtime.new({ world = port, interiors = from, claims = s.claims, ids = function() return { "flat" } end,
            zones = function() return ZONE end, owned = function() return not s.away end, distance = G.zone_distance, log = function(t) s.logs[#s.logs + 1] = t end }) end
        s.rt, s.wt = runtime(s.int), runtime(walls)
        s.furnish = { interiors = s.int, runtime = s.rt, wall_runtime = s.wt, architect = walls }
        -- The shell: as many objects, that only stand. It is made first and taken away last (vcl_remote_runtime).
        if Full then
            s.full = Full.wire({ furnish = s.furnish, remote = { shells = { flat = { list = {}, lost = {}, sig = "" } } }, villas = function() return nil end, home = function() return {} end, prefs = keep,
                say = function(t) s.said[#s.said + 1] = t end })
            s.full.o.room = function() return s.room end
            s.full.o.unseen = function() return 0 end
        end
    end
    function s.count()
        local n = s.away and 0 or s.room
        return n + s.w.count() + #s.w.queue
    end
    function s.run(seconds)
        for k = 1, math.floor(seconds / 0.1 + 0.5) do
            if k % 9 == 0 then T.wait(1) end
            s.w.advance(0.1)
            for h, at in pairs(dying) do if at <= s.w.now then dying[h] = nil if s.w.objects[h] then plain(h) end end end
            s.stage:tick(0.1) s.int:tick(0.1) s.rt:tick(0.1) s.wt:tick(0.1)
            if s.full then s.full:tick(0.1, not s.away and "flat" or nil) end
            s.worst = math.max(s.worst, s.count())
        end
    end
    s.held = {}
    for i = 1, s.room do s.held[i] = "shell" .. i end
    s.start()
    -- (what stands of the shell is held in the same count)
    local start = s.start
    local function shell() for i = 1, s.room do s.claims.held["shell" .. i] = s end end
    local exists = port.exists
    shell()
    function s.restart() s.rt:unload() s.wt:unload() s.int:flush() start() shell() end
    function s.saved() local t = {} for a = 1, 2 do for i = 1, 4 do t[#t + 1] = tostring(s.data[a .. ":" .. i]) end end return table.concat(t, "\0") end
    -- What stands of his: the first ones of the save.
    function s.shown()
        local n, gap = 0, false
        for i, it in ipairs(s.int:list("flat")) do
            if s.w.at(it.model, it.x, it.y, it.z) then n = n + 1 if gap then return -i end else gap = true end
        end
        return n
    end
    return s
end

T.test("a home with 230 pieces: never above the store, the first ones stand, the save keeps them all, told once", function()
    local s = home({ things = 230, walls = 35, room = 151, slow = 1 })
    local before = s.saved()
    s.run(25)
    T.truthy(s.worst <= MOST, "objects at once: " .. s.worst)
    T.equal(s.shown(), MOST - 151 - 35)
    T.equal(s.int:count("flat"), 230)
    T.equal(s.saved(), before)
    T.equal(table.concat(s.said, "|"), "150 pieces are kept but not shown: this home is full.")
    s.restart()
    s.run(25)
    T.equal(#s.said, 1)
    T.equal(s.shown(), 80)
    T.equal(s.saved(), before)
    T.truthy(s.worst <= MOST, "objects at once: " .. s.worst)
    -- One more is refused at once, with the count ; a layout too.
    local uid, code = s.int:add("flat", "prop_new", 100, 100, 50, 0)
    T.equal(uid, nil) T.equal(code, "limit")
    local res, why = Link.put({ name = "x", items = { { "prop_a", 0, 0, 0, 0, 0 } } }, 100, 100, 50, { interiors = s.int, id = "flat", frame = FRAME })
    T.equal(res, nil) T.equal(why, "limit")
    T.equal(Full.text(230), "This home is full: 230 pieces. Remove something first.")
    -- One of the first goes: the next one takes its place.
    s.int:remove("flat", s.int:list("flat")[3].uid)
    s.run(8)
    T.equal(s.shown(), 80)
    T.equal(s.rt:kept("flat"), 149)
end)

T.test("the limit is reached piece by piece: the count is exact, on the page and in the refusal", function()
    local s = home({ things = 100, walls = 20, room = 103 })
    s.run(15)
    T.equal(s.full:most("flat"), 143)
    local cam = { interiors = s.int, runtime = s.rt }
    for i = 101, 143 do local q = piece(i) T.truthy(s.int:add("flat", q.model, q.x, q.y, q.z, 0)) end
    T.equal(select(2, s.int:add("flat", "prop_new", 100, 100, 50, 0)), "limit")
    T.equal(select(2, Placement.begin_new(setmetatable({ interiors = s.int, cancel = function() end }, { __index = Placement }), "flat", "prop_new")), "limit")
    T.equal(Full.text(s.int:count("flat")), "This home is full: 143 pieces. Remove something first.")
    s.run(8)
    T.equal(s.shown(), 143) T.equal(#s.said, 0) T.equal(s.worst, MOST)
    -- Undo and redo are no purchase: nothing is lost, the last one waits.
    s.int:undo("flat") s.int:redo("flat")
    T.equal(s.int:count("flat"), 143)
end)

T.test("a plan of the Studio above the limit comes in whole ; what does not fit waits, and comes when the walls go", function()
    local s = home({ things = 40, walls = 10, room = 150, slow = 1.5 })
    s.run(12)
    local list = {}
    for i = 1, 300 do list[i] = piece(i) end
    T.equal(s.int:set_items("flat", list, "import"), 300)
    s.panels = 60
    s.run(25)
    T.equal(s.shown(), 56) T.equal(#s.said, 1)
    s.panels = 0
    s.run(25)
    T.equal(s.shown(), 116)
    T.equal(s.int:count("flat"), 300)
    s.panels = 130                              -- more partitions than there is room: the first ones
    s.run(25)
    T.equal(s.wt:kept("flat"), 14) T.equal(s.shown(), 0)
    T.truthy(s.worst <= MOST, "objects at once: " .. s.worst)
end)

T.test("a house not built yet, of so many objects: how many of his pieces would not stand in it", function()
    local n = { count = 40, walls = 10, doors = 2, small = 4 }
    local o = {}
    for k in pairs(n) do o[k] = function() return n[k] end end
    local f = setmetatable({ o = o }, { __index = Full })
    T.equal(f:over("villa", MOST - 56), 0)
    T.equal(f:over("villa", MOST - 55), 1)
    T.equal(f:over("villa", MOST), 40, "never more than he has")
end)

T.test("a home at a door: what the Studio counts, what it is told and what the page says make 266", function()
    local Rooms, Shell = require("vcl_remote_runtime"), require("vcl_shell")
    local fin = { walls = "white", floor = "oak", ceiling = "white", light = "warm", windows = "b0.00bn" }
    local h, frame = { w = 10, d = 8, finish = fin }, { x = 0, y = 0, z = 0, heading = 0 }
    local list = Shell.plan(frame, 10, 8, { finish = fin, entry = { model = "leaf", side = 1 } })
    list[#list + 1] = { model = "lift", x = 0, y = 0, z = 0, kind = "door" }
    local R = setmetatable({ shells = { r1 = { list = list, lost = {}, frame = frame, sig = "a" } }, o = { homes = function() return { { id = "r1", home = h } } end } }, Rooms)
    local n, said, kept = 60, {}, 0
    local function runtime() return { kept = function() return kept end, settled = function() return true end } end
    local F = { interiors = { count = function() return n end }, runtime = runtime(), architect = { count = function() return 24 end }, inner_doors = { count = function() return 5 end, runtime = runtime() } }
    local full = Full.wire({ furnish = F, remote = R, home = function() return h end, villas = function() return nil end, switch = { count = function() return 3 end },
        prefs = { get = function() end, set = function() end }, say = function(t) said[#said + 1] = t end })
    local studio = #Shell.plan(frame, 10, 8, { finish = fin }) + 24 + 5
    T.equal(full:sees("r1"), nil)
    full:tick(1, "r1")
    T.truthy(full:sees("r1") >= 1 + 3 + 10, "the hall, the lift, the switches: " .. tostring(full:sees("r1")))
    T.equal(F.interiors.most("r1"), 266 - studio - full:sees("r1"))
    T.equal(F.interiors.most("r1"), 266 - #list - 24 - 5 - 3)
    -- Works: a floor of more pieces is refused only when the furniture would have to go for it.
    local bare = { walls = "white", ceiling = "white", light = "warm", windows = "b0.00bn" }
    h.finish = bare
    n = 40
    T.equal(full:works("r1", fin), nil)
    n = F.interiors.most("r1")
    T.equal(full:works("r1", fin), Full.text(n))
    h.finish = fin
    T.equal(full:works("r1", bare), nil)
    T.equal(full:most("nowhere"), nil)
end)

T.test("two homes of his side by side: together never more than 266, and the one he is in has all of its own", function()
    local count = { a = 100, b = 200 }
    local full = Full.new({ room = function(id) return id == "a" and 90 or 40 end, count = function(id) return count[id] end })
    T.equal(full:stands("b"), 226)
    full.here = "a"
    T.equal(full:stands("a"), 176)
    T.equal(full:stands("b"), 226 - 90 - 100)
    T.equal(90 + 100 + 40 + full:stands("b"), 266)
    count.a = 400
    T.equal(full:stands("b"), 0)
    T.equal(full:most("b"), 226)
end)

for seed = 1, 8 do
    T.test("random home " .. seed, function()
        local s = home({ seed = seed * 7919, things = (seed * 131) % 401, walls = (seed * 37) % 90, room = 60 + (seed * 53) % 110, slow = seed % 4 })
        local before = s.saved()
        s.run(12)
        for _ = 1, 5 do
            local k = s.rnd(6)
            if k == 0 then s.restart()
            elseif k == 1 then s.away = true s.run(3) s.away = nil
            elseif k == 2 then s.panels = s.rnd(120)
            elseif k == 3 then local l = s.int:list("flat") for _ = 1, 5 do if #l > 5 then s.int:remove("flat", l[1 + s.rnd(#l)].uid) end end before = nil
            elseif k == 4 then local l = {} for i = 1, s.rnd(401) do l[i] = piece(i) end s.int:set_items("flat", l) before = nil end
            s.run(1 + s.rnd(8))
            T.truthy(s.worst <= MOST, "objects at once: " .. s.worst)
        end
        s.run(30)
        local most = math.max(0, MOST - s.room - math.min(s.panels, MOST - s.room))
        T.equal(s.shown(), math.min(s.int:count("flat"), most))
        T.truthy(s.worst <= MOST, "objects at once: " .. s.worst)
        T.truthy(#s.said <= 1 + 5, "told " .. #s.said)
        if before then s.int:flush() T.equal(s.saved(), before) end
    end)
end
