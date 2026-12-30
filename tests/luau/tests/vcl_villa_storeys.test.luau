-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The furniture of a villa follows the storey he is on: every step of a walk through all of them, on the stairs, back and forth, the villa
-- that goes in between, and his own furniture on two storeys. What the game was asked to take away stands on for a second. No game.
local T = require("vise_test")
local Claims = require("vcl_claims")
local Fake = require("vcl_fake_world")
local G = require("vcl_geometry")
local Interiors = require("vcl_interiors")
local Plan = require("vcl_villa_plan")
local Runtime = require("vcl_furniture_runtime")
local S = require("vcl_furniture_storage")
local Stage = require("vcl_stage")
local Villa = require("vcl_villa")

local MOST = Villa.MOST
local FRAME = { x = 1000, y = 500, z = 3, heading = 0.4 }
-- o: slow (seconds an object takes to go), things (pieces of his, in a save)
local function game(id, o)
    o = o or {}
    local g = { logs = {}, data = {}, worst = 0, plan = Plan.get(id), moved = 0 }
    g.plan_count = Plan.count(Plan.parts(g.plan))
    g.row = { id = "villa.test", plan = g.plan, frame = FRAME }
    g.w = Fake.new({ delay = o.delay or 0.15 })
    local base, dying = {}, {}
    for k, v in pairs(g.w.port) do base[k] = v end
    base.valid = function(m) return string.find(m, "pool_water", 1, true) == nil end
    base.delete = function(h) if g.w.objects[h] and not dying[h] then dying[h] = g.w.now + (o.slow or 1) g.moved = g.moved + 1 end end
    base.request = function(...) g.moved = g.moved + 1 return g.w.port.request(...) end
    local slots = { {}, {} }
    for a = 1, 2 do for i = 1, 4 do
        local key = a .. ":" .. i
        slots[a][i] = { load = function() return 0, g.data[key] end, save = function(_, text) g.data[key] = text return true end }
    end end
    local function save() return Interiors.new({ store = S.open({ slots = slots }), frames = function() return { x = FRAME.x, y = FRAME.y, z = FRAME.z, heading = FRAME.heading, n = 1 } end, owned = function() return true end, log = function() end }) end
    local zone = { { x = FRAME.x, y = FRAME.y, hx = 60, hy = 60, zmin = FRAME.z - 2, zmax = FRAME.z + 20 } }
    function g.start()
        g.claims = Claims.new()
        g.stage = Stage.new({ claims = g.claims })
        local port = {}
        for k, v in pairs(base) do port[k] = v end
        g.stage:watch(port)
        g.claims.room = function() return g.stage:free() end
        g.int = save()
        g.int:tick(1)
        g.v = Villa.new({ props = port, plans = Plan, claims = g.claims, villas = function() return { g.row } end, log = function(l) g.logs[#g.logs + 1] = l end,
            travel = { where = function() local p = g.w.player return p.x, p.y, p.z, 0 end, hold = function() end, well = function() return true end, ray = function(x, y) return x, y, FRAME.z end },
            late = { get = function() return g.late end, set = function(l) g.late = l end },
            room = function(n) return g.stage:room(n) end, more = function() return math.min(g.int:count("home"), MOST - (g.v:whole("villa.test") or 0)) end })
        g.rt = Runtime.new({ world = port, interiors = g.int, claims = g.claims, ids = function() return { "home" } end, zones = function() return zone end,
            owned = function() return g.v:ready("villa.test") end, distance = G.zone_distance, log = function() end })
        g.rt.cap = function() local n = g.v:whole("villa.test") return n and MOST - n end
    end
    function g.stop() g.v:release() g.rt:unload() g.int:flush() end
    function g.all() return g.w.count() + #g.w.queue end
    function g.tick()
        g.w.advance(0.1)
        for h, at in pairs(dying) do if at <= g.w.now then dying[h] = nil if g.w.objects[h] then g.w.port.delete(h) end end end
        g.stage:tick(0.1) g.int:tick(0.1)
        T.truthy(g.v:step(0.1), g.logs[#g.logs])
        g.rt:tick(0.1)
        local n = g.all()
        g.worst = math.max(g.worst, n)
        T.truthy(n <= MOST, n .. " objects at once ; " .. table.concat(g.logs, " ; ", math.max(1, #g.logs - 3)))
        g.ticks = (g.ticks or 0) + 1
        if g.ticks % 3 == 0 then vise.wait(0) end
    end
    function g.run(seconds, stop)
        for _ = 1, math.floor(seconds * 10 + 0.5) do g.tick() if stop and stop() then return true end end
        return stop == nil
    end
    -- His feet on a storey (k may be between two), at a place of the plan.
    function g.at(a, d, k)
        local c, s = math.cos(FRAME.heading), math.sin(FRAME.heading)
        g.w.player = { x = FRAME.x + a * c - d * s, y = FRAME.y + a * s + d * c, z = FRAME.z + 1 + (k and Plan.level(g.plan, 0) + k * Plan.H or 0) }
        g.pos = { a, d, k }
    end
    function g.walk(a, d, k, each)                      -- at 1.5 m a second
        local p = g.pos
        local n = math.max(1, math.ceil(math.sqrt((a - p[1]) ^ 2 + (d - p[2]) ^ 2) / 0.15))
        for i = 1, n do
            local t = i / n
            g.at(p[1] + (a - p[1]) * t, p[2] + (d - p[2]) * t, k and (p[3] or 0) + (k - (p[3] or 0)) * t)
            g.tick()
            if each then each() end
        end
    end
    -- How many pieces of a storey stand, and how many it has.
    function g.stands(k)
        local n, all = 0, g.v.up and g.v.up.floors[k] or {}
        for _, it in ipairs(all) do if it.e ~= nil then n = n + 1 end end
        return n, #all
    end
    -- On storey k: its furniture and its lamps, never the furniture of another ; the garden and the other lamps too when there is room.
    function g.only(k, why)
        local all, his = g.v.up.fixed, g.int:count("home")
        for q, l in pairs(g.v.up.floors) do if q == k or q < 0 or q >= Plan.LAMPS then all = all + #l end end
        for q, l in pairs(g.v.up.floors) do
            local n = g.stands(q)
            if q == k or q == Plan.LAMPS + k then T.equal(n, #l, why .. ": zone " .. q)
            elseif q >= 0 and q < Plan.LAMPS then T.equal(n, 0, why .. ": storey " .. q)
            elseif all + his <= MOST then T.equal(n, #l, why .. ": there is room for zone " .. q) end
        end
        T.equal(#g.v.up.objs, math.min(all, MOST - his), why .. ": as much as there is room for")
        T.equal(g.w.count(), #g.v.up.objs + his, why .. ": nothing else is left")
    end
    if (o.things or 0) > 0 then
        local int, list = save(), {}
        int:tick(1)
        for i = 1, o.things do                          -- half of them downstairs, half on the top storey
            local k = i % 2 == 0 and 0 or #g.plan.stairs
            local x, y, z = Plan.at(g.plan, FRAME, 0.5 + i % 9 * 0.1, 8.6 + math.floor(i / 9) * 0.3, k)
            list[i] = { model = "his_" .. i % 7, x = x, y = y, z = z, h = 0, flags = 0 }
        end
        T.equal(int:set_items("home", list), o.things)
        vise.wait(0)
        int:tick(5) int:flush()
    end
    g.at(0, -4, nil)
    g.start()
    return g
end
local function whole(g) return function() return g.v:ready("villa.test") and g.v.up.told == true and #g.v.up.near == 0 end end
-- All its stairs up, from the street, and down again. each(k): at every step ; stop(k): on every storey reached.
local function tour(g, each, stop)
    local function flight(q, up)
        local foot, top, k = q[3] - 0.3, q[3] + Plan.RUN, q[1]
        if up then
            g.walk(q[2], foot, k, each) g.walk(q[2], top, k + 1, each) g.walk(q[2], top + 0.6, k + 1, each) g.walk(q[2] + 2.4, top + 0.6, k + 1, each)
        else
            g.walk(q[2] + 2.4, top + 0.6, k + 1, each) g.walk(q[2], top + 0.6, k + 1, each) g.walk(q[2], top, k + 1, each) g.walk(q[2], foot, k, each) g.walk(q[2] + 2.4, foot, k, each)
        end
        local on = up and k + 1 or k
        g.walk(q[2] + 5, 12, on, each)
        g.run(4)
        stop(on)
    end
    for i = 1, #g.plan.stairs do flight(g.plan.stairs[i], true) end
    for i = #g.plan.stairs, 1, -1 do flight(g.plan.stairs[i], false) end
end

for _, id in ipairs({ "suburban", "coastal", "mansion" }) do
    T.test(id .. ": up and down all its stairs, only the storey he is on is furnished, never more than " .. MOST .. " objects", function()
        for _, slow in ipairs({ 0.2, 1.5 }) do
            local g = game(id, { slow = slow })
            T.truthy(g.run(90, whole(g)), "it stands")
            g.run(2)
            g.only(0, "from the street")
            g.walk(g.plan.entry[1], 9, 0)
            tour(g, nil, function(k)
                g.only(k, "settled, objects going in " .. slow .. " s")
            end)
            g.walk(0, -4, nil)
            g.run(5)
            g.only(0, "in the street again")
            T.truthy(g.worst <= MOST, "worst " .. g.worst)
        end
    end)
end

T.test("he comes up into a furnished storey, and the one he left is still there behind him", function()
    local g = game("mansion")
    g.run(90, whole(g))
    g.walk(-3, 8.6, 0)
    g.run(1)
    local q = g.plan.stairs[1]
    g.walk(q[2], q[3] - 0.3, 0)
    g.walk(q[2], q[3] + Plan.RUN * 0.6, 0.6)            -- his eyes come over the floor
    local n, all = g.stands(1)
    T.truthy(n >= all * 0.7, n .. " of " .. all .. " upstairs")
    local left, had = g.stands(0)
    T.truthy(left >= had * 0.5, left .. " of " .. had .. " downstairs")
    g.walk(q[2], q[3] + Plan.RUN, 1)
    n, all = g.stands(1)
    T.equal(n, all, "all of it once he is up")
end)

T.test("he waits on the stairs, or goes up and down in their middle: nothing comes and goes", function()
    local g = game("mansion")
    g.run(90, whole(g))
    local q = g.plan.stairs[1]
    g.at(q[2], q[3] + Plan.RUN / 2, 0.5)
    g.run(6)
    local before = g.moved
    for i = 1, 60 do
        local t = 0.5 + math.sin(i) * 0.08
        g.at(q[2], q[3] + Plan.RUN * t, t)
        g.tick()
    end
    T.equal(g.moved, before)
    -- At the top, by the edge: a step down and up again keeps both.
    for i = 1, 40 do
        g.at(q[2], q[3] + Plan.RUN * (i % 20 < 10 and 1 or 0.8), i % 20 < 10 and 1 or 0.8)
        g.tick()
    end
    local n, all = g.stands(1)
    T.equal(n, all)
    g.run(1)
    before = g.moved
    for i = 1, 40 do
        g.at(q[2], q[3] + Plan.RUN * (i % 20 < 10 and 1 or 0.8), i % 20 < 10 and 1 or 0.8)
        g.tick()
    end
    T.equal(g.moved, before, "nothing flickers at the top")
end)

T.test("he turns round while the storeys change: no piece twice, none missing", function()
    local g = game("mansion", { slow = 1.5, delay = 0.6 })
    g.run(90, whole(g))
    local q = g.plan.stairs[1]
    for i = 1, 12 do
        g.at(q[2], q[3] + 1, i % 2 == 0 and 1 or 0)     -- (one storey to the other in a step, faster than anybody walks)
        g.at(i % 2 == 0 and 4 or -4, 11, i % 2 == 0 and 1 or 0)
        g.run(3.1 + i % 4 * 0.2)
    end
    g.run(8)
    g.only(1, "at the end")
    local seen = {}
    for _, o in pairs(g.w.objects) do
        local key = string.format("%s %.2f %.2f %.2f", o.model, o.x, o.y, o.z)
        T.equal(seen[key], nil, key)
        seen[key] = true
    end
end)

T.test("the villa goes while its storeys change, by itself or with the script: nothing is left", function()
    for step = 1, 8 do
        local g = game("mansion", { delay = 0.5 })
        g.run(90, whole(g))
        local q = g.plan.stairs[1]
        g.at(q[2], q[3] + Plan.RUN * 0.7, 0.7)
        g.run(step * 0.2)
        if step % 2 == 0 then
            g.at(0, -900, nil)
            g.run(Villa.LATE + 6)
            T.equal(g.v:standing(), nil)
        else
            g.stop()
            g.at(0, -900, nil)
            g.start()
            g.run(Villa.LATE + 6)
        end
        T.equal(g.all(), 0, "after " .. step * 0.2 .. " s")
    end
end)

T.test("his own furniture on two storeys always stands, from the save, whatever storey he is on ; the count holds with it", function()
    for _, id in ipairs({ "mansion", "coastal" }) do
        local g = game(id, { things = id == "mansion" and 16 or 30, slow = 1.5 })
        local function his() local n = 0 for _, o in pairs(g.w.objects) do if string.sub(o.model, 1, 4) == "his_" then n = n + 1 end end return n end
        local text = table.concat({ tostring(g.data["1:1"]), tostring(g.data["2:1"]) }, "\0")
        local room = MOST - g.plan_count
        T.equal(g.int:count("home"), id == "mansion" and 16 or 30)
        T.truthy(room >= 16, id .. ": room for " .. room)
        g.run(90, whole(g))
        g.run(15)
        local all = his()
        T.equal(all, g.int:count("home"), "all of his stand")
        g.walk(g.plan.entry[1], 9, 0)
        tour(g, function() T.equal(his(), all, "his do not go") end, function(k) g.only(k, "with his things") end)
        g.stop()
        g.at(0, -4, nil)                                -- (nothing comes into being round him: not where he stood)
        g.start()
        T.truthy(g.run(120, function() return whole(g)() and his() == all end), "there again: " .. his() .. " of " .. all)
        T.equal(table.concat({ tostring(g.data["1:1"]), tostring(g.data["2:1"]) }, "\0"), text, "the save is the same")
    end
end)

-- The gates of a fence: one for cars slides along it, one for people turns ; each for itself, and none closes on a car.
T.test("the gates of the garden open before him and close behind him, not on a car", function()
    local g = game("suburban")
    g.stop()
    g.plan.fences[#g.plan.fences + 1] = { "car_gate", 2, 0.1, 7.5, 0.1 }
    g.plan.fences[#g.plan.fences + 1] = { "foot_gate", -4, 0.1, -2.8, 0.1 }
    g.at(0, -40, nil)
    g.start()
    local cars = {}
    g.v.o.cars = function(x, y, _, r) local out = {} for _, c in ipairs(cars) do if (c.x - x) ^ 2 + (c.y - y) ^ 2 < r * r then out[#out + 1] = c end end return out end
    T.truthy(g.run(90, whole(g)))
    local big, small
    for _, it in ipairs(g.v.up.objs) do if it.slide then if it.slide > 0 then big = it else small = it end end end
    T.truthy(big and small)
    local function off(it) local o = g.w.objects[it.e] return math.sqrt((o.x - it.x) ^ 2 + (o.y - it.y) ^ 2), math.deg((o.h or o.heading or 0) - it.heading) end
    T.equal(off(big), 0)
    g.at(4.7, -7, nil) g.run(3)
    T.near(off(big), 5.2, 0.01)
    T.near(select(2, off(small)), 0, 0.01, "he is not at the small one")
    local x, y, z = Plan.at(g.plan, FRAME, 4.7, 0.5, -1)
    cars[1] = { x = x, y = y, z = z, h = 0 }
    g.at(0, -40, nil) g.run(6)
    T.near(off(big), 5.2, 0.01, "a car stands in it")
    cars[1] = nil
    g.run(6)
    T.near(off(big), 0, 0.01)
    g.at(-3.4, -1, nil) g.run(3)
    T.near(select(2, off(small)), 88, 0.1)
end)

T.test("he adds more than there is room for: his room stays, the plan gives way from the fullest storey", function()
    local g = game("mansion")
    g.run(90, whole(g))
    local more = 0
    g.v.o.more = function() return more end
    more = MOST - g.v:size("villa.test") + 20             -- (partitions: his furniture is refused before)
    g.run(5)
    T.equal(g.v:size("villa.test") + more, MOST)
    T.truthy(g.w.count() + more <= MOST, "objects " .. g.w.count() + more)
    local q = g.plan.stairs[1]
    g.walk(q[2], q[3], 0) g.walk(q[2], q[3] + Plan.RUN, 1)
    g.at(4, 11, 1)
    g.run(8)
    T.truthy(g.w.count() + more <= MOST, "objects " .. g.w.count() + more)
    T.equal(g.v:whole("villa.test"), Plan.count(Plan.parts(g.plan)), "what the plan is made of does not change")
end)

T.test("no room for the garden and the storeys together: the garden stands for who is in it, the storey for who is on it, nothing is left out for good", function()
    local g = game("suburban")
    g.run(90, whole(g))
    local size, more = g.v:size("villa.test"), 0
    g.v.o.more = function() return more end
    more = MOST - size
    g.run(6)
    T.equal(g.v.up.out, 0)
    local function full(q, why) local n, all = g.stands(q) T.equal(n, all, why .. ": zone " .. q) end
    full(-1, "in the street")
    for _ = 1, 2 do
        g.walk(g.plan.entry[1], 9.5, 0) g.run(6)
        full(0, "inside") full(Plan.LAMPS, "inside")
        T.truthy(g.stands(-1) < #g.v.up.floors[-1], "some of the garden made room")
        T.truthy(g.w.count() + more <= MOST)
        local moved = g.moved
        for i = 1, 60 do g.at(g.plan.entry[1], 7.8 + i % 2 * 0.5, 0) g.tick() end       -- in the door
        T.equal(g.moved, moved, "nothing flickers in the door")
        g.walk(g.plan.entry[1], 3, 0) g.walk(g.plan.entry[1], -2, nil) g.run(8)
        full(-1, "in the garden again")
        T.truthy(g.w.count() + more <= MOST)
    end
end)
