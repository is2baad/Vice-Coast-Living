-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL Development. First the raw volumes (structures and sums only), then the office: valuations, works, buildings, pages.
local T = require("vise_test")
local D = require("vcl_development")

local function floor_200()
    local p = D.project("sample_tower_z3", "f1", 200)
    T.truthy(p ~= nil, "a project")
    return p
end

T.test("a project: its ids are checked, the raw volume has a price, part of the floor goes to corridors", function()
    T.truthy(D.project("Bad Id", "f1", 200) == nil and D.project("a", "F 1", 200) == nil, "bad ids")
    T.truthy(D.project("a", "f1", 5) == nil and D.project("a", "f1", 0 / 0) == nil and D.project("a", "f1", 1e7) == nil, "bad areas")
    local p = floor_200()
    T.equal(D.land_cost(p), 657000)
    T.truthy(math.abs(D.usable(p) - 184) < 1e-9 and math.abs(D.free(p) - 184) < 1e-9, "184 m2 to divide")
end)

T.test("dividing a floor: homes get ids of their own, never more than the floor holds", function()
    local p = floor_200()
    local a = D.add_unit(p, { area = 60, fit = "luxury", name = "Corner flat" })
    T.equal(a.id, "sample_tower_z3.f1.u1")
    T.truthy(D.add_unit(p, { area = 5 }) == nil, "too small")
    T.truthy(D.add_unit(p, { area = 700 }) == nil, "too large")
    T.truthy(D.add_unit(p, { area = 30, fit = "golden" }) == nil, "unknown fit-out")
    local _, why = D.add_unit(p, { area = 130 })
    T.equal(why, "no_room")
    local b = D.add_unit(p, { area = 124 })
    T.truthy(b and b.id == "sample_tower_z3.f1.u2" and math.abs(D.free(p)) < 1e-6, "the floor is full")
    -- removing one home leaves the other as it is, and its number is never given again
    T.truthy(D.remove_unit(p, a.n), "removed")
    T.truthy(#p.units == 1 and p.units[1].id == b.id and p.units[1].area == 124, "the other home is untouched")
    local c = D.add_unit(p, { area = 20 })
    T.equal(c.id, "sample_tower_z3.f1.u3")
    T.truthy(select(2, D.remove_unit(p, 99)) == "unknown", "unknown home")
    c.state = "sold"
    T.truthy(select(2, D.remove_unit(p, c.n)) == "sold", "a sold home is not removed")
end)

T.test("four equal homes on 200 m2: every figure of the budget, to the dollar", function()
    local p = floor_200()
    local units = D.split_evenly(p, 4, "standard")
    T.truthy(units and #units == 4 and units[1].area == 46, "four homes of 46 m2")
    local f = D.unit_figures(units[1])
    T.equal(f.build, 64400)
    T.equal(f.fit_cost, 41400)
    T.equal(f.cost, 105800)
    T.equal(f.value, 369000)
    T.equal(f.rent, 3690)
    T.equal(f.net_rent, 2823)
    T.equal(f.price_m2, 8022)
    local b = D.budget(p)
    T.equal(b.land, 657000)
    T.equal(b.build, 257600)
    T.equal(b.fit, 165600)
    T.equal(b.total, 1080200)
    T.equal(b.value, 1476000)
    T.equal(b.profit, 395800)
    T.equal(b.net_rent, 11292)
    T.equal(b.payback, 96)
    T.truthy(math.abs(b.margin - 395800 / 1080200) < 1e-12 and math.abs(b.yield - 11292 / 1080200) < 1e-12, "margin and yield")
    T.truthy(math.abs(b.unused) < 1e-6 and b.units == 4 and b.area == 184, "nothing left over")
    T.truthy(D.split_evenly(floor_200(), 40, "basic") == nil, "too many homes")
    T.truthy(D.split_evenly(floor_200(), 20, "basic") == nil, "homes too small")
end)

T.test("the fit-out: dearer to make, worth more, and an empty project earns nothing", function()
    local last = nil
    for _, fit in ipairs(D.FITS) do
        local p = floor_200()
        D.split_evenly(p, 2, fit)
        local b = D.budget(p)
        if last then T.truthy(b.total > last.total and b.value > last.value, fit .. " costs and is worth more") end
        last = b
    end
    local b = D.budget(floor_200())
    T.truthy(b.total == 657000 and b.value == 0 and b.profit == -657000 and b.payback == nil and b.yield == 0, "land only")
end)

T.test("the simulation: selling, letting, or both, on a simulated purse", function()
    local p = floor_200()
    local units = D.split_evenly(p, 4, "standard")
    local sell = {}
    for _, u in ipairs(units) do sell[u.n] = "sell" end
    local s = D.simulate(p, { plan = sell, periods = 6, build_periods = 2 })
    T.equal(s.cash, 395800)
    T.equal(s.low, -1080200)
    T.equal(s.equity, 0)
    -- every home let: ten periods of net rent after two of works
    local l = D.simulate(p, { periods = 12, build_periods = 2 })
    T.equal(l.cash, -1080200 + 10 * 11292)
    T.equal(l.equity, 1476000)
    T.equal(l.worth, l.cash + l.equity)
    T.equal(l.low, -1080200)
    -- two sold, two let
    local mixed = D.simulate(p, { plan = { [units[1].n] = "sell", [units[2].n] = "sell" }, periods = 12, build_periods = 2 })
    T.equal(mixed.cash, -1080200 + 2 * 369000 + 10 * 2 * 2823)
    T.equal(mixed.equity, 2 * 369000)
    -- the same plan gives the same result, and the project is not changed by a simulation
    local again = D.simulate(p, { periods = 12, build_periods = 2 })
    T.truthy(again.cash == l.cash and #again.steps == #l.steps and #p.units == 4 and units[1].state == "planned", "no side effect")
    T.truthy(D.simulate(p, { periods = 0 }) == nil and D.simulate(p, { periods = 1e6 }) == nil, "bad horizon")
end)

T.test("kept as text: there and back, and a damaged line gives nothing", function()
    local p = floor_200()
    D.add_unit(p, { area = 60, fit = "luxury" })
    D.add_unit(p, { area = 40.5, fit = "none" })
    D.remove_unit(p, 1)
    D.add_unit(p, { area = 30 })
    p.units[1].state = "let"
    local text = D.encode(p)
    local q = D.decode(text)
    T.truthy(q ~= nil, "read back: " .. text)
    T.equal(D.encode(q), text)
    T.truthy(#q.units == 2 and q.units[1].n == 2 and q.units[1].state == "let" and q.units[2].id == "sample_tower_z3.f1.u3" and q.next == 4, "the same project")
    T.equal(D.budget(q).total, D.budget(p).total)
    for _, bad in ipairs({ "", "2;a;f1;200;1;", "1;a;f1;200;1", "1;a;f1;200;1;1:30:basic:planned", "1;a;f1;200;3;1:30:basic:planned,1:30:basic:planned",
        "1;a;f1;200;3;1:30:gold:planned", "1;a;f1;200;3;1:30:basic:burnt", "1;a;f1;50;3;1:30:basic:built,2:30:basic:built", "1;A B;f1;200;1;" }) do
        T.truthy(D.decode(bad) == nil, "refused: " .. bad)
    end
    T.truthy(D.decode(nil) == nil and D.decode(string.rep("x", 5000)) == nil, "not a line")
end)

-- THE OFFICE: real Core and real rentals, a simulated bank and store -------------------------------------------
local Core = require("vcl_core")
local Rentals = require("vcl_rentals")
local Remote = require("vcl_remote")
local Finish = require("vcl_finishes")
local Architect = require("vcl_architect")
local Screen = require("vcl_phone_screen")
local Menu = require("vcl_menu")
local Buildings = require("vcl_buildings")
Buildings.BUILDER = true

local SITE = nil        -- a surveyed building with a name of its own
for _, b in ipairs(Buildings.LIST) do if b.verified == false then SITE = b break end end

local function room(n, w, d, extra)
    local r = { n = n, x = n * 100, y = 0, z = 10, heading = 0, w = w, d = d, name = "Home " .. n, site = SITE.id, finish = Remote.NEW }
    for k, v in pairs(extra or {}) do r[k] = v end
    return assert(Remote.clean(r))
end

local PARTITION = { x1 = -4, y1 = 3, x2 = 4, y2 = 3, z = 0, style = "a", openings = { { at = 3, width = 1.2 } } }
local SOFA, BED = "prop_sofa_01a", "prop_x_bed_01a"
local SIZES = { [SOFA] = { bb_min = { -1, -0.5, 0 }, bb_max = { 1, 0.5, 1 } }, [BED] = { bb_min = { -1, -1, 0 }, bb_max = { 1, 1, 0.5 } } }

-- money in the bank ; homes = Remote records. Every home is bought before the test starts.
local function world(money, homes)
    local w = { money = 0, cap = 1e9, gen = 0, payload = nil, notes = {}, logs = {}, debits = 0, credits = 0, day = 100, inside = {},
        applied = {}, facts = {}, version = {} }
    w.homes = homes or { room(1, 8, 6), room(2, 8, 6) }
    w.bank = {
        balance = function() if w.silent then return -1 end return w.money end,
        room = function() return w.cap - w.money end,
        debit = function(n)
            if w.silent then return -1 end
            if w.stop_before then w.dead = true return -1 end
            if w.partial then w.money -= w.partial return w.partial end
            if w.money < n then return 0 end
            w.money -= n
            w.debits += 1
            if w.stop_after then w.dead = true error("the game stops here") end     -- nothing of ours runs after this
            if w.fail_after then w.save_fails = true end
            return n
        end,
        credit = function(n)
            if w.stop_before then w.dead = true return -1 end
            if w.no_credit then return -1 end
            local got = math.min(n, w.cap - w.money)
            w.money += got
            w.credits += 1
            if w.stop_after then w.dead = true error("the game stops here") end
            return got
        end,
    }
    w.store = { load = function() return w.gen, w.payload, nil end,
        save = function(_, text) if w.save_fails or w.dead then return false end w.payload = text return true end }
    for i, h in ipairs(w.homes) do
        w.facts["remote." .. h.n] = { finish = h.finish, items = {}, walls = {} }
        w.version["remote." .. h.n] = 1
    end
    function w.start()
        w.dead = false
        local catalog = {}
        for i, h in ipairs(w.homes) do catalog[i] = Remote.definition(h) end
        for _, e in ipairs(w.more or {}) do catalog[#catalog + 1] = e end
        local c = Core.new({ catalog = catalog, store = w.store, bank = w.bank })
        c:sync()
        local log = function(t) table.insert(w.logs, t) end
        local note = function(t) table.insert(w.notes, t) end
        local r = Rentals.new({ core = c, log = log, notify = note, random = function() return 0.5 end })
        local o = D.new({ core = c, rentals = r, log = log, notify = note, clock = function() return w.day end,
            facts = function(id) return w.facts[id] end, version = function(id) return w.version[id] end,
            piece = function(m) return SIZES[m] end, visited = function(id) return w.unseen ~= id end,
            apply = function(id, change)
                if w.refuse then return false, "refused" end
                if w.inside[id] then return false, "later" end
                table.insert(w.applied, { id = id, change = change })
                return true
            end })
        w.core, w.rentals, w.office = c, r, o
        return c, r, o
    end
    -- ticks with no time passing, enough for the homes to be looked into
    function w.settle(n)
        for _ = 1, n or 40 do
            w.core:sync()
            w.rentals:tick(0)
            w.office:tick(0)
        end
    end
    function w.pass(days, dt)
        for _ = 1, math.ceil(days) do
            w.day += 1
            w.core:sync()
            w.rentals:tick(0)
            w.office:tick(dt or 30)
        end
    end
    function w.has(list, part)
        for _, n in ipairs(list) do if string.find(n, part, 1, true) then return true end end
        return false
    end
    w.start()
    w.money = 1e8
    for _, id in ipairs((function() local t = {} for _, e in ipairs(w.core.catalog) do t[#t + 1] = e.id end return t end)()) do
        T.truthy(w.core:buy(id))
        for _ = 1, 4 do w.core:sync() end
    end
    w.money, w.debits = money, 0
    w.settle()
    return w
end

local LUXURY = { finish = Finish.LOOKS[3].finish }

T.test("a valuation: what is real comes from Core and the rentals, the rest is an estimate and says so", function()
    vise.wait(0)
    local w = world(1000000)
    local c, r, o = w.core, w.rentals, w.office
    local v = o:value("remote.1")
    T.equal(v.area, 48)
    T.equal(v.shell, Remote.price(w.homes[1]))
    T.equal(v.paid, c.state.owned["remote.1"].paid)
    T.equal(v.resale, c:resale_price("remote.1"))
    T.equal(v.rent, r:quote("remote.1"))
    T.equal(v.price_m2, 7292)
    T.truthy(v.score >= 0 and v.score <= 100 and v.level_name == D.LEVELS[v.level].name and not v.pending, "a standing")
    -- the figures hold together
    T.equal(v.rent_year, v.rent * 12)
    T.truthy(math.abs(v.gross - v.rent_year / v.paid) < 1e-12 and v.net < v.gross and v.net > 0, "yields")
    T.equal(v.charges, math.floor(v.rent_year * D.RATES.upkeep + 0.5))
    T.truthy(v.vacancy > 0 and v.vacancy <= 0.5, "vacancy")
    local named = {}
    for _, k in ipairs(v.estimates) do named[k] = true end
    T.truthy(named.market and named.furniture and named.vacancy and not named.rent and not named.resale, "what is estimated is named")
    -- the parts of the score add up to it
    local sum = 0
    for _, p in pairs(v.parts) do sum += p end
    T.equal(sum, v.score)
    -- a rent that is running is the lease's own, not a new sum
    T.truthy(r:offer("remote.1"))
    r.homes["remote.1"].rent = 4321
    T.equal(o:value("remote.1").rent, 4321)
end)

T.test("the standing follows the materials, the windows, the furniture, the rooms and the doors", function()
    local home = { id = "x", name = "X", price = 350000, area = 48, w = 8, d = 6, remote = true }
    local function score(f) return D.valuation(home, f, function(m) return SIZES[m] end).score end
    local bare = score({})
    local modern = score({ finish = Finish.LOOKS[1].finish })
    local luxury = score({ finish = Finish.LOOKS[3].finish })
    T.truthy(bare < modern and modern < luxury, "materials: " .. bare .. " " .. modern .. " " .. luxury)
    local glass = { walls = "white", floor = "oak", ceiling = "white", light = "warm", windows = "b0.00g2n" }
    T.truthy(score({ finish = glass }) > modern, "windows")
    local items = {}
    for i = 1, 24 do items[i] = { model = i % 2 == 0 and SOFA or BED } end
    T.truthy(score({ finish = Finish.LOOKS[1].finish, items = items }) > modern + 10, "furniture")
    local open, shut = Architect.normalize(PARTITION), Architect.normalize(PARTITION)
    open.style, shut.style = "h", "h"
    shut.openings[1].door = Architect.door({ model = "oak" })
    local a, b = score({ finish = glass, walls = { open } }), score({ finish = glass, walls = { shut } })
    T.truthy(a > score({ finish = glass }) and b > a, "rooms and doors")
    -- everything at its best stays within 100, and reaches the last level
    local best = score({ finish = { walls = "stone", floor = "marble", ceiling = "white", light = "luxury", windows = "b0.00g2n;l3.00g2n" },
        items = items, walls = { shut } })
    T.truthy(best >= 80 and best <= 100, "best: " .. best)
    -- a home whose materials nobody knows is neither praised nor blamed
    local villa = { id = "v", name = "V", price = 900000, area = 440 }
    local s, parts = D.standing(villa, {})
    T.truthy(parts.materials == D.SCORE.unknown.materials and s > 10 and s < 40, "unknown materials")
end)

T.test("furniture: priced by family and size, bounded, and never by the parts of a building", function()
    local sofa = D.piece_value(SOFA, { 2, 1, 1 })
    T.equal(sofa, 2150)
    T.truthy(D.piece_value(SOFA, { 3, 1, 1 }) > sofa, "larger is dearer")
    T.equal(D.piece_value(SOFA, { 1000, 1000, 1000 }), 6000)
    T.equal(D.piece_value("prefab_am_wall_partition_02a", { 3, 0.2, 3.6 }), 0)
    T.equal(D.piece_value("prop_thing", nil), D.UNKNOWN_PIECE)
    T.equal(D.piece_value(SOFA, { 0 / 0, 1, 1 }), D.UNKNOWN_PIECE)
    T.equal(D.piece_value(nil, nil), 0)
    local f = D.furniture({ { model = SOFA }, { model = SOFA }, { model = "mystery" }, { model = 5 }, "junk" }, function(m) return SIZES[m] end)
    T.equal(f.value, 2 * 2150 + 50)
    T.truthy(f.pieces == 3 and f.unknown == 1 and f.bad == 2 and f.kinds.seats and not f.kinds.bed, "counted")
    -- a home stuffed with furniture is not worth more than a share of its shell on top
    local home = { id = "x", name = "X", price = 100000, area = 20, w = 5, d = 4, remote = true }
    local items = {}
    for i = 1, 300 do items[i] = { model = SOFA } end
    local v = D.valuation(home, { items = items }, function(m) return SIZES[m] end)
    T.truthy(v.market <= 100000 * (1 + D.LIFT + D.USED_MOST) + 1000, "bounded: " .. v.market)
end)

T.test("damaged or missing data: no error, no value out of nothing, said in the log", function()
    T.truthy(D.valuation(nil) == nil and D.valuation({}) == nil and D.valuation({ price = -5, area = 10 }) == nil, "no home")
    T.equal(select(2, D.valuation({ price = 0 / 0, area = 10 })), "bad_home")
    local home = { id = "x", name = "X", price = 350000, area = 48, w = 8, d = 6, remote = true }
    local v = D.valuation(home, { finish = "white", items = 12, walls = { 5, { x1 = 0 }, { x1 = 0, y1 = 0, x2 = 0 / 0, y2 = 1 } }, rooms = -3 })
    T.truthy(v and v.bad >= 5 and v.furniture == 0, "left out and counted")
    local odd = D.valuation({ id = "x", name = "X", price = 350000, area = 48, rent = "many", paid = -1,
        lease = { state = "let", satisfaction = "?", condition = 0 / 0 } }, {})
    T.truthy(odd and odd.rent == 3500 and odd.base == 350000 and odd.net == odd.net, "odd figures replaced")
    vise.wait(0)
    local w = world(1000000)
    w.facts["remote.1"] = { finish = Remote.NEW, items = { { model = 7 } }, walls = "no" }
    w.version["remote.1"] = 2
    w.settle()
    T.truthy(w.has(w.logs, "VCL|DEV|BAD_FACTS|remote.1|left_out="), "logged")
    -- ports that raise
    w.office.facts = function() error("boom") end
    w.office.version = function() error("boom") end
    w.office.clock = function() error("boom") end
    w.settle()
    T.truthy(w.office:value("remote.1") ~= nil and w.has(w.logs, "VCL|DEV|FACTS_ERROR|remote.1"), "still there")
end)

T.test("the furniture is valued a few models at a time; meanwhile the figures say they are not complete", function()
    vise.wait(0)
    local w = world(1000000, { room(1, 12, 12) })
    local items = {}
    for i = 1, 90 do items[i] = { model = "prop_chair_" .. i } end
    w.facts["remote.1"].items = items
    local c, r, o = w.start()
    c:sync() r:tick(0) o:tick(0)
    T.truthy(o:value("remote.1").pending, "pending")
    local wait = true
    o.piece = function() if wait then return nil, "wait" end return { bb_min = { 0, 0, 0 }, bb_max = { 1, 1, 1 } } end
    w.settle(8)
    T.truthy(o:value("remote.1").pending, "the catalog is still being read")
    wait = false
    local ticks = 0
    while o:value("remote.1").pending and ticks < 50 do w.settle(1) ticks += 1 end
    T.truthy(ticks >= 4 and ticks <= 8, "spread over ticks: " .. ticks)
    T.equal(o:value("remote.1").furniture, 90 * 580)
end)

T.test("an estimate: each trade has its line, the total is their sum, and an extension costs the game's own price", function()
    local home = { id = "x", name = "X", price = 350000, area = 48, w = 8, d = 6, remote = true }
    local now = { finish = Finish.LOOKS[1].finish, walls = { PARTITION } }
    local e = D.estimate(home, now, LUXURY)
    local sum = 0
    for _, l in ipairs(e.lines) do sum += l.cost end
    T.equal(e.cost, sum)
    T.truthy(#e.lines == 3 and e.days >= 1 and e.days <= D.MAX_DAYS, "walls, floor and light; the ceiling stays white")
    T.truthy(e.after.score > e.now.score and e.gain > 0, "better")
    -- a bare room given a whole look costs what the older model of a fit-out says, within a few percent
    local modern = D.estimate(home, {}, { finish = Finish.LOOKS[1].finish })
    local luxury = D.estimate(home, {}, LUXURY)
    T.truthy(math.abs(modern.cost / 48 / D.RATES.fit.standard - 1) < 0.05, "modern " .. modern.cost)
    T.truthy(math.abs(luxury.cost / 48 / D.RATES.fit.luxury - 1) < 0.05, "luxury " .. luxury.cost)
    local big = D.estimate(home, now, { w = 12, d = 8 })
    T.equal(big.cost, Remote.price({ w = 12, d = 8 }) - Remote.price({ w = 8, d = 6 }))
    T.equal(big.after.area, 96)
    -- partitions, then doors
    local p = D.estimate(home, now, { partition = "h" })
    T.truthy(p and #p.lines == 2 and p.lines[1].what == "Partitions taken down", "partitions")
    local door = D.estimate(home, now, { door = "white" })
    T.equal(door.cost, 900)
    T.equal(door.after.doors, 1)
    T.truthy(PARTITION.openings[1].door == nil, "the caller's walls are untouched")
    -- windows: made, changed, closed
    T.equal(D.estimate(home, now, { windows = "b0.00wc" }).cost, D.WORKS.window.w)
    local with = { finish = { walls = "white", floor = "oak", ceiling = "white", light = "warm", windows = "b0.00wc" } }
    T.equal(D.estimate(home, with, { windows = "b0.00wn" }).cost, D.WORKS.window.dress)
    T.equal(D.estimate(home, with, { windows = "" }).cost, D.WORKS.window.close)
end)

T.test("an estimate that cannot be made says why", function()
    local home = { id = "x", name = "X", price = 350000, area = 48, w = 8, d = 6, remote = true }
    local now = { finish = Finish.LOOKS[1].finish, walls = {} }
    local function why(change, h, f) return select(2, D.estimate(h or home, f or now, change)) end
    T.equal(why(nil), "no_change")
    T.equal(why({}), "no_change")
    T.equal(why({ finish = Finish.LOOKS[1].finish }), "no_change")
    T.equal(why({ w = 6, d = 5 }), "smaller")
    T.equal(why({ w = 99, d = 8 }), "too_large")
    T.equal(why({ w = 12 }), "bad_size")
    T.equal(why({ finish = { walls = "gold" } }), "bad_finish")
    T.equal(why({ windows = "b0.00zz" }), "bad_windows")
    T.equal(why({ windows = "b0.00g4n" }), "bad_windows")         -- 12 m of glass on a wall of 8 m
    T.equal(why({ partition = "Z" }), "bad_partition")
    T.equal(why({ door = "vault" }), "bad_door")
    T.equal(why({ walls = { { x1 = 0 } } }), "bad_walls")
    T.equal(why({ walls = { { x1 = -20, y1 = 3, x2 = -10, y2 = 3, style = "h" } } }), "outside")
    T.equal(why({ door = "oak" }, home, { finish = now.finish }), "no_walls")
    T.equal(why(LUXURY, { id = "v", name = "V", price = 900000, area = 440 }), "fixed")
    T.equal(why(LUXURY, { id = "v" }), "bad_home")
end)

T.test("works ordered: paid once, followed day by day, put in the home once, then forgotten", function()
    vise.wait(0)
    local w = world(1000000)
    local c, r, o = w.core, w.rentals, w.office
    local e = o:estimate("remote.1", LUXURY)
    T.truthy(o:order("remote.1", LUXURY, e.cost))
    T.equal(w.money, 1000000 - e.cost)
    T.equal(w.debits, 1)
    local h = c:history()
    T.truthy(h[#h].kind == "W" and h[#h].amount == e.cost, "in the history")
    T.equal(select(2, o:order("remote.1", LUXURY, e.cost)), "already")
    w.pass(1)
    local j = o:job("remote.1")
    T.truthy(j.state == "active" and math.abs(j.left - (e.days - 1)) < 1e-9 and j.done > 0 and j.done < 100, "under way")
    -- the game is closed and opened again: the works are where they were, and nothing is paid again
    c, r, o = w.start()
    w.settle()
    T.equal(o:job("remote.1").state, "active")
    T.equal(o:job("remote.1").left, e.days - 1)
    -- finished while the player is in the home: it waits for him to leave
    w.inside["remote.1"] = true
    w.pass(e.days + 3)
    T.equal(o:job("remote.1").state, "ready")
    T.equal(#w.applied, 0)
    T.truthy(w.has(w.notes, "once the home is empty"), "told")
    w.inside["remote.1"] = nil
    w.pass(2)
    T.equal(#w.applied, 1)
    T.equal(w.applied[1].change.finish.floor, "marble")
    T.truthy(o:job("remote.1") == nil and c:get_data("remote.1", D.KEY) == nil, "forgotten")
    w.pass(5)
    T.truthy(#w.applied == 1 and w.debits == 1 and w.credits == 0 and w.money == 1000000 - e.cost, "once")
    T.equal(r:totals().expenses, e.cost)
    T.truthy(w.has(w.notes, "Works finished at Home 1"), "announced")
end)

T.test("works refused before any money moves", function()
    vise.wait(0)
    local w = world(1000)
    local o = w.office
    local e = o:estimate("remote.1", LUXURY)
    local ok, code, short = o:order("remote.1", LUXURY, e.cost)
    T.truthy(ok == false and code == "insufficient" and short == e.cost - 1000, "what is missing")
    w.money = 1000000
    T.equal(select(2, o:order("remote.1", LUXURY, e.cost - 50)), "changed")
    T.equal(select(2, o:order("remote.9", LUXURY)), "not_owned")
    w.unseen = "remote.1"
    T.equal(select(2, o:order("remote.1", LUXURY, e.cost)), "unseen")
    w.unseen = nil
    o.full = function(id, change) return id == "remote.1" and change.finish ~= nil and "This home is full: 143 pieces. Remove something first." or nil end
    T.equal(select(2, o:order("remote.1", LUXURY, e.cost)), "home_full")
    o.full = nil
    w.version["remote.1"] = 2                                     -- something moved in the home since the estimate
    T.equal(select(2, o:order("remote.1", LUXURY, e.cost)), "changed")
    w.settle()
    w.silent = true
    T.equal(select(2, o:order("remote.1", LUXURY, e.cost)), "bank_busy")
    w.silent = false
    T.truthy(w.rentals:offer("remote.1"))
    T.equal(select(2, o:order("remote.1", LUXURY, e.cost)), "let")
    T.truthy(w.rentals:stop("remote.1"))
    w.save_fails = true
    T.equal(select(2, o:order("remote.1", LUXURY, e.cost)), "save_failed")
    w.save_fails = false
    w.settle(40)
    T.truthy(w.money == 1000000 and w.debits == 0 and o:job("remote.1") == nil, "nothing was taken")
    T.equal(w.core:get_data("remote.1", D.KEY), nil)
    -- the save block is full: refused, and the save is as it was
    local filled = 0
    for i = 1, 12 do if w.core:set_data("remote.2", "k" .. i, string.rep("x", 500)) then filled += 1 end end
    for i = 1, 60 do w.core:set_data("remote.2", "s" .. i, "xxxxxxxxxx") end
    T.truthy(filled >= 5, "filled")
    T.equal(select(2, o:order("remote.1", LUXURY, e.cost)), "no_room")
    T.equal(w.money, 1000000)
end)

T.test("at most three works at a time, each home its own", function()
    vise.wait(0)
    local w = world(5000000, { room(1, 8, 6), room(2, 8, 6), room(3, 8, 6), room(4, 8, 6) })
    local o = w.office
    w.settle(20)
    for i = 1, 3 do T.truthy(o:order("remote." .. i, { finish = { floor = "marble" } })) end
    T.equal(select(2, o:order("remote.4", { finish = { floor = "marble" } })), "too_many")
    local list = o:list()
    T.truthy(#list == 3 and list[1].uid == 1 and list[3].uid == 3 and list[3].id == "remote.3", "in order")
    w.pass(D.MAX_DAYS)
    T.equal(#w.applied, 3)
    T.equal(o:open(), 0)
    T.truthy(o:order("remote.4", { finish = { floor = "marble" } }), "room again")
    T.equal(o:job("remote.4").uid, 4)
end)

T.test("the save fails once the bank has paid: the money comes back, now and after a restart", function()
    vise.wait(0)
    local w = world(1000000)
    local o = w.office
    w.fail_after = true
    local ok, code = o:order("remote.1", LUXURY)
    T.truthy(ok == false and code == "save_failed" and w.debits == 1 and w.credits == 1, "given back")
    T.truthy(w.money == 1000000 and o:job("remote.1") == nil, "no works")
    -- the game stops before the save works again: the intent is on disk, the balance says nothing was taken
    T.truthy(string.find(w.payload, "|paying|", 1, true) ~= nil, "the intent is on disk")
    w.fail_after, w.save_fails = false, false
    local _, _, o2 = w.start()
    w.settle()
    T.truthy(w.has(w.logs, "VCL|DEV|NOT_TAKEN|remote.1#1"), "settled by the balance")
    T.truthy(o2:job("remote.1") == nil and w.money == 1000000 and w.core:get_data("remote.1", D.KEY) == nil, "clean")
    -- a bank that does not take it back: the works are paid, so they stand, and are written as soon as possible
    w.fail_after, w.no_credit = true, true
    T.truthy(o2:order("remote.1", LUXURY))
    w.fail_after, w.no_credit, w.save_fails = false, false, false
    w.settle(40)
    T.equal(w.core.dirty, false)
    local money = w.money
    local _, _, o3 = w.start()
    w.settle()
    T.truthy(o3:job("remote.1").state == "active" and w.money == money, "still there")
end)

T.test("what is said of a save that fails is what happens to the money: it comes back", function()
    local said = D.SAY.save_failed
    T.truthy(string.find(said, "given back", 1, true) ~= nil, said)
    T.truthy(string.find(said, "not kept", 1, true) == nil, said)
end)

T.test("the game stops during the payment: never charged twice", function()
    vise.wait(0)
    -- after the bank took the money
    local w = world(1000000)
    local cost = w.office:estimate("remote.1", LUXURY).cost
    w.stop_after = true
    w.office:order("remote.1", LUXURY)
    w.stop_after = false
    local _, _, o = w.start()
    w.settle()
    T.truthy(o:job("remote.1").state == "active" and w.money == 1000000 - cost and w.debits == 1, "recovered from the balance")
    T.truthy(w.has(w.logs, "VCL|DEV|RECOVERED|remote.1#1"), "said")
    vise.wait(0)
    -- the same, and the balance moved since: the player is asked
    w = world(1000000)
    w.stop_after = true
    w.office:order("remote.1", LUXURY)
    w.stop_after = false
    w.money -= 700
    _, _, o = w.start()
    w.settle()
    T.equal(o:job("remote.1").state, "unsure")
    T.equal(select(2, o:cancel("remote.1")), "verify_first")
    w.pass(D.MAX_DAYS)
    T.truthy(#w.applied == 0 and w.debits == 1, "nothing goes on before the answer")
    T.truthy(o:resolve("remote.1", true))
    T.equal(o:job("remote.1").state, "active")
    T.equal(select(2, o:resolve("remote.1", true)), "none")
    T.equal(w.debits, 1)
    vise.wait(0)
    -- before the bank was reached: the balance has not moved, the works are off
    w = world(1000000)
    w.stop_before = true
    w.office:order("remote.1", LUXURY)
    w.stop_before = false
    _, _, o = w.start()
    w.settle()
    T.truthy(o:job("remote.1") == nil and w.money == 1000000 and w.debits == 0, "nothing taken")
end)

T.test("a bank that takes only a part gives it back, and the works are off", function()
    vise.wait(0)
    local w = world(1000000)
    w.partial = 1000
    local ok, code = w.office:order("remote.1", LUXURY)
    T.truthy(ok == false and code == "bank_error" and w.money == 1000000, "given back")
    w.partial = nil
    w.settle()
    T.truthy(w.office:job("remote.1") == nil and w.core:get_data("remote.1", D.KEY) == nil, "off")
end)

T.test("cancelling: a share of what is left, once, never more than was paid", function()
    vise.wait(0)
    local w = world(1000000)
    local o = w.office
    local cost = o:estimate("remote.1", LUXURY).cost
    T.truthy(o:order("remote.1", LUXURY))
    T.equal(o:refund_of("remote.1"), math.floor(cost * Core.RESALE))
    local total = o:job("remote.1").total
    w.pass(2)
    local back = math.floor(cost * Core.RESALE * (total - 2) / total)
    T.equal(o:refund_of("remote.1"), back)
    local ok, paid, waiting = o:cancel("remote.1")
    T.truthy(ok and paid == back and waiting == 0, "paid back")
    T.equal(w.money, 1000000 - cost + back)
    T.equal(select(2, o:cancel("remote.1")), "none")
    w.settle(40)
    T.equal(w.credits, 1)
    T.equal(w.rentals:totals().expenses, cost - back)
    T.truthy(w.core:get_data("remote.1", D.KEY) == nil and #w.applied == 0, "nothing left of it")
    -- BuckMe is full: the rest comes later, by itself, and only once
    T.truthy(o:order("remote.1", LUXURY))
    local after = w.money
    back = o:refund_of("remote.1")
    w.cap = after + 100
    ok, paid, waiting = o:cancel("remote.1")
    T.truthy(ok and paid == 100 and waiting == back - 100, "a part")
    w.cap = 1e9
    w.pass(3)
    T.equal(w.money, after + back)
    w.pass(3)
    T.truthy(w.money == after + back and o:job("remote.1") == nil, "once")
end)

T.test("the game stops during a refund: seen on the balance, or asked; never paid twice", function()
    vise.wait(0)
    local w = world(1000000)
    T.truthy(w.office:order("remote.1", LUXURY))
    local before, back = w.money, w.office:refund_of("remote.1")
    w.stop_after = true
    w.office:cancel("remote.1")
    w.stop_after = false
    local _, _, o = w.start()
    w.settle()
    T.truthy(o:job("remote.1") == nil and w.money == before + back and w.credits == 1, "seen on the balance")
    vise.wait(0)
    w = world(1000000)
    T.truthy(w.office:order("remote.1", LUXURY))
    before, back = w.money, w.office:refund_of("remote.1")
    w.stop_before = true
    w.office:cancel("remote.1")
    w.stop_before = false
    _, _, o = w.start()
    w.pass(3)
    T.truthy(o:job("remote.1").state == "unsure_back" and w.money == before, "asked, nothing by itself")
    T.truthy(o:resolve("remote.1", false))
    w.pass(3)
    T.truthy(w.money == before + back and w.credits == 1 and o:job("remote.1") == nil, "paid once")
end)

T.test("works a home refuses for good are given back whole", function()
    vise.wait(0)
    local w = world(1000000)
    T.truthy(w.office:order("remote.1", LUXURY))
    w.refuse = true
    w.pass(D.MAX_DAYS)
    local j = w.office:job("remote.1")
    T.truthy(j.state == "ready" and j.refused == "refused" and w.has(w.logs, "VCL|DEV|REFUSED|remote.1#1|refused"), "refused")
    local ok, paid = w.office:cancel("remote.1")
    T.truthy(ok and paid == j.cost and w.money == 1000000, "everything back")
end)

T.test("the record of works: there and back, and a damaged one never pays nor builds", function()
    vise.wait(0)
    local all = { w = 12, d = 8, finish = { floor = "marble" }, windows = "b0.00g2n", partition = "h", door = "white", walls = { PARTITION } }
    local j = { uid = 7, state = "active", left = 3.25, total = 9, cost = 12345, paying = 0, before = 0, due = 0, change = assert(D.change(all)) }
    local text = D.encode_job(j)
    T.truthy(#text <= Core.DATA_VALUE and not text:find("%c"), "fits: " .. #text)
    local q = D.decode_job(text)
    T.equal(D.encode_job(q), text)
    T.truthy(q.change.walls[1].x2 == 4 and q.change.finish.floor == "marble" and q.change.finish.walls == nil and q.left == 3.25, "the same works")
    local none = D.decode_job(D.encode_job({ uid = 1, state = "active", left = 1, total = 1, cost = 1, paying = 0, before = 0, due = 0,
        change = D.change({ windows = "", walls = {} }) }))
    T.truthy(none.change.windows == "" and #none.change.walls == 0, "taking away is not the same as leaving")
    -- one changed character anywhere is seen
    for i = 1, #text, 7 do
        local c = text:sub(i, i) == "9" and "8" or "9"
        T.truthy(D.decode_job(text:sub(1, i - 1) .. c .. text:sub(i + 1)) == nil, "character " .. i)
    end
    T.truthy(D.decode_job(nil) == nil and D.decode_job("") == nil and D.decode_job(string.rep("1|", 100)) == nil, "not a record")
    -- in a save: left alone, reported, no money, and the player can clear it
    local w = world(1000000)
    T.truthy(w.office:order("remote.1", LUXURY))
    local kept = w.core:get_data("remote.1", D.KEY)
    T.truthy(w.core:set_data("remote.1", D.KEY, (kept:gsub("active", "refund"))))
    local money = w.money
    local _, _, o = w.start()
    w.pass(D.MAX_DAYS)
    T.truthy(w.has(w.logs, "VCL|DEV|DAMAGED|remote.1|damaged") and o:job("remote.1") == nil, "reported")
    T.truthy(w.money == money and #w.applied == 0, "no money, no works")
    T.equal(select(2, o:order("remote.1", LUXURY)), "damaged")
    T.truthy(o:clear("remote.1"))
    T.truthy(o:order("remote.1", LUXURY), "free again")
end)

T.test("the clock: only forward, never by leaps; without one, the play time counts", function()
    vise.wait(0)
    local w = world(1000000)
    local o = w.office
    T.truthy(o:order("remote.1", LUXURY))
    local total = o:job("remote.1").total
    w.day -= 50
    w.settle(1)
    T.equal(o:job("remote.1").left, total)
    w.day += 5000
    w.settle(1)
    T.equal(o:job("remote.1").left, total - D.JUMP)
    w.day = 0 / 0
    w.settle(1)
    T.equal(o:job("remote.1").left, total - D.JUMP)
    o.clock = nil
    o:tick(D.DAY)
    T.truthy(math.abs(o:job("remote.1").left - (total - D.JUMP - 1)) < 1e-9, "a day of play")
    T.equal(D.DAY * D.MONTH, Rentals.PERIOD)
end)

T.test("a home sold during the works: they go with it, nothing is paid back", function()
    vise.wait(0)
    local w = world(1000000)
    T.truthy(w.office:order("remote.1", LUXURY))
    T.truthy(string.find(w.office:warning("remote.1"), "lost with the sale", 1, true) and w.office:warning("remote.2") == nil, "the player is told")
    local money = w.money
    local price = w.core:resale_price("remote.1")
    T.truthy(w.core:sell("remote.1"))
    w.pass(D.MAX_DAYS)
    T.truthy(w.money == money + price and #w.applied == 0 and w.office:open() == 0, "gone")
    T.equal(w.office:value("remote.1").owned, false)
end)

T.test("a building: its homes together, the bonus of owning several, the best and the weakest", function()
    vise.wait(0)
    local far = room(3, 6, 5)
    far.site = nil
    local w = world(1000000, { room(1, 8, 6), room(2, 12, 8, { finish = Finish.LOOKS[3].finish }), far })
    local o = w.office
    local rows = o:buildings()
    T.equal(#rows, 2)
    local b = rows[1]
    local Known = require("vcl_buildings")
    local now = Known.get(Known.main(SITE.id))         -- an old id counts for the address that holds it
    T.truthy(b.id == now.id and b.name == now.name and b.units == 2 and b.doors == #now.doors, "one building")
    local v1, v2 = o:value("remote.1"), o:value("remote.2")
    T.equal(b.value, v1.market + v2.market)
    T.equal(b.potential, v1.rent + v2.rent)
    T.equal(b.resale, w.core:resale_price("remote.1") + w.core:resale_price("remote.2"))
    T.equal(b.bonus, D.BONUS.each)
    T.equal(b.charges, math.floor((v1.charges + v2.charges) * (1 - D.BONUS.each) + 0.5))
    T.truthy(b.best.id == "remote.2" and b.worst.id == "remote.1", "the better one yields more")
    T.truthy(b.rent == 0 and b.occupancy == 0, "nothing let")
    T.truthy(rows[2].id == "other" and rows[2].bonus == 0 and rows[2].best == nil, "a home alone")
    -- the rent is what the lease really brings
    T.truthy(w.rentals:offer("remote.1"))
    for _ = 1, 130 do w.rentals:tick(1) end
    b = o:buildings()[1]
    T.truthy(b.let == 1 and b.occupancy == 50 and b.rent == w.rentals:status("remote.1").rent, "let")
    T.equal(o:dashboard().rent, w.rentals:summary().per_period)
end)

T.test("the dashboard: totals of the buildings, lines a phone can hold, the same each time", function()
    vise.wait(0)
    local w = world(1000000, { room(1, 25, 25, { name = "The very longest name of all" }), room(2, 25, 25), room(3, 8, 6) })
    local o = w.office
    w.settle(20)
    T.truthy(o:order("remote.3", LUXURY))
    local d = o:dashboard()
    T.truthy(d.homes == 3 and d.works == 1 and #d.lines == 8, "all there")
    T.equal(d.value, d.buildings[1].value)
    T.equal(d.resale, Menu.portfolio(w.core).resale)
    T.equal(d.net_year, d.buildings[1].net_year)
    local function short(lines) for _, l in ipairs(lines) do T.truthy(#l <= D.LINE and #l > 0, l) end end
    short(d.lines)
    for _, b in ipairs(d.buildings) do short(b.lines) end
    T.equal(table.concat(o:dashboard().lines, "/"), table.concat(d.lines, "/"))
    T.equal(D.clip(string.rep("a", 60)), string.rep("a", 32) .. "..")
    -- a save without any home
    local empty = Core.new({ catalog = {}, store = { load = function() return 0, nil end, save = function() return true end }, bank = w.bank })
    empty:sync()
    local e = D.new({ core = empty })
    e:tick(1)
    T.equal(e:dashboard().lines[1], "No home yet")
    T.equal(#e:page().rows, 1)
end)

-- Pages --------------------------------------------------------------------------------------------------------
local function phone()
    local s = Screen.new({ port = {}, draw = {}, build = function() end })
    return s.ui, s
end
local function find(menu, part)
    for _, row in ipairs(menu.rows) do if string.find(row.label, part, 1, true) then return row end end
    return nil
end

T.test("the pages, on the phone app: every line fits, works are ordered and cancelled from there", function()
    vise.wait(0)
    local w = world(1000000)
    w.facts["remote.1"].walls = { PARTITION }
    w.version["remote.1"] = 2
    w.settle(90)
    local o = w.office
    local ui, screen = phone()
    local said = {}
    local function done(text) said[#said + 1] = text end
    local row = o:row(ui, done)
    T.truthy(row.kind == "submenu" and row.label == "Development" and row.data.key == "development", "one row")
    local function check(menu)
        for _, r in ipairs(menu.rows) do
            T.truthy(#r.label <= D.LINE, r.label)
            if r.kind == "info" then T.truthy(type(r.value) == "string" and #r.value <= D.LINE, r.label .. ": " .. tostring(r.value)) end
            if r.menu then check(r.menu) end
        end
    end
    check(row.menu)
    local home = find(find(row.menu, string.sub(SITE.name, 1, 16)).menu, "Home 1").menu
    T.equal(find(home, "Sold today").value, Menu.money(w.core:resale_price("remote.1")))
    local works = find(home, "Order works").menu
    T.truthy(find(works, "Luxury look") and find(works, "One window") and find(works, "Enlarge to 12 x 8 m") and find(works, "Partitions: Glass")
        and find(works, "Doors: Six panels"), "something of each trade")
    T.truthy(find(works, "Enlarge to 6 x 5 m") == nil and find(works, "Modern look") == nil, "nothing smaller, nothing already there")
    -- order it, as the player does: the question, then yes
    find(works, "Luxury look").fn()
    T.truthy(screen.ask and string.find(screen.ask.body, "Home 1", 1, true) and w.debits == 0, "asked first")
    screen.ask.fn(false)
    T.equal(w.debits, 0)
    screen.ask.fn(true)
    T.truthy(w.debits == 1 and string.find(said[1], "The builders start at Home 1", 1, true) ~= nil, "ordered")
    screen.ask.fn(true)
    T.truthy(w.debits == 1 and said[2] == D.SAY.already, "a second yes changes nothing")
    row = o:row(ui, done)
    check(row.menu)
    home = find(find(row.menu, string.sub(SITE.name, 1, 16)).menu, "Home 1").menu
    T.truthy(find(home, "Order works") == nil and find(home, "Finished in"), "under way")
    find(home, "Cancel").fn()
    screen.ask.fn(true)
    T.truthy(w.credits == 1 and string.find(said[3], "cancelled", 1, true) ~= nil, "cancelled")
    -- the side menu's own library takes the same pages
    local kit = require("ui_kit")
    T.truthy(o:row(setmetatable({}, { __index = kit }), done) ~= nil, "ui_kit")
end)

T.test("a payment to verify and a damaged record can be settled from the page", function()
    vise.wait(0)
    local w = world(1000000)
    w.stop_after = true
    w.office:order("remote.1", LUXURY)
    w.stop_after = false
    w.money -= 1
    local _, _, o = w.start()
    w.settle()
    local ui, screen = phone()
    local said = nil
    local function page() return find(find(o:row(ui, function(t) said = t end).menu, string.sub(SITE.name, 1, 16)).menu, "Home 1").menu end
    T.truthy(find(page(), "Payment to verify"), "shown")
    T.truthy(o:news() > 0, "news")
    find(page(), "BuckMe does not show it").fn()
    T.truthy(o:job("remote.1") == nil and string.find(said, "Nothing was taken", 1, true) ~= nil, "settled")
    T.truthy(w.core:set_data("remote.1", D.KEY, "junk"))
    _, _, o = w.start()
    w.settle()
    find(page(), "Clear the damaged record").fn()
    T.equal(w.core:get_data("remote.1", D.KEY), nil)
end)

T.test("a full portfolio: twenty-four homes, all their pages, within the budget of one tick", function()
    vise.wait(0)
    local homes = {}
    for i = 1, 24 do homes[i] = room(i, 8, 6) end
    local w = { gen = 0 }
    local lines = { "VCL|1|1" }
    local catalog = {}
    for i, h in ipairs(homes) do
        catalog[i] = Remote.definition(h)
        lines[#lines + 1] = "P|remote." .. i .. "|350000|0|0"
    end
    local c = Core.new({ catalog = catalog, bank = { balance = function() return 1e6 end, room = function() return 1e9 end,
        debit = function() return 0 end, credit = function() return 0 end },
        store = { load = function() return 0, table.concat(lines, "\n") end, save = function() return true end } })
    vise.wait(0)
    c:sync()
    local items, walls = {}, {}
    for i = 1, 400 do items[i] = { model = "prop_chair_" .. i % 60 } end
    for i = 1, 6 do walls[i] = { x1 = -4, y1 = i * 0.8, x2 = 4, y2 = i * 0.8, z = 0, style = "h", openings = { { at = 3, width = 1.2 } } } end
    local r = Rentals.new({ core = c })
    r:tick(0)
    local o = D.new({ core = c, rentals = r, facts = function() return { finish = Remote.NEW, items = items, walls = walls } end,
        piece = function() return { bb_min = { 0, 0, 0 }, bb_max = { 1, 1, 1 } } end })
    -- the heaviest ticks: three of ours in one callback, while all the homes are worked out
    for _ = 1, 240 do
        for _ = 1, 4 do o:tick(0) end
        vise.wait(0)
    end
    local ui = phone()
    T.truthy(select(2, o:offers("remote.24")), "all worked out")
    vise.wait(0)
    T.truthy(#o:row(ui).menu.rows >= 7, "built for the first time in one callback")
    vise.wait(0)
    local function first() return o:row(ui).menu.rows[7].menu.rows end
    local a, b = first(), first()
    T.truthy(a[#a].menu == b[#b].menu, "a home where nothing changed keeps its page")
end)

T.test("the most partitions and furniture a home can hold: no tick of ours comes near the limit", function()
    vise.wait(0)
    local w = world(1000000, { room(1, 25, 25) })
    local items, walls = {}, {}
    for i = 1, 400 do items[i] = { model = "prop_long_name_of_a_thing_" .. i } end
    for i = 1, Architect.MAX_WALLS do
        walls[i] = { x1 = -6, y1 = i * 0.4, x2 = 6, y2 = i * 0.4, z = 0, style = "k",
            openings = { { at = 1.6, width = 1.2 }, { at = 4.4, width = 1.2 }, { at = 7.2, width = 1.2 } } }
    end
    w.facts["remote.1"] = { finish = Remote.NEW, items = items, walls = walls }
    w.version["remote.1"] = 2
    local o, ticks = w.office, 0
    vise.wait(0)
    -- two ticks in one callback: each stays under half of what a callback may do
    while ticks < 100 and (o:value("remote.1").pieces < 400 or not select(2, o:offers("remote.1"))) do
        o:tick(0)
        o:tick(0)
        ticks += 1
        vise.wait(0)
    end
    T.truthy(ticks < 100 and #o:offers("remote.1") > 5, "worked out in " .. ticks)
    -- ordering from the page makes the estimate again
    local best = o:offers("remote.1")[1]
    T.truthy(o:order("remote.1", best.change, best.cost))
end)

T.test("wired to the real partitions and the real list of homes: the works really change the home, once", function()
    vise.wait(0)
    local w = world(5000000, { room(1, 8, 6) })
    local c, h = w.core, w.homes[1]
    local function slot()
        local text = nil
        return { load = function() return 0, text, nil end, save = function(_, t) text = t return true end }
    end
    local arch = Architect.new({ slots = { slot(), slot() }, frames = function(id) return c.index[id].frame end,
        owned = function(id) return c:owns(id) and not c:hold(id) end, room = function() return { w = h.w, d = h.d } end })
    arch:tick(1)
    T.truthy(arch:set_walls("remote.1", { PARTITION }))
    local inside, sets, changed, refuse = false, 0, 0, false
    local app = { architect = arch, interiors = { state = "ready", version = function() return 1 end, list = function() return { { model = SOFA } } end },
        catalog = { cursor = { done = false }, def = function(_, m) return SIZES[m] end } }
    local ports = D.ports({ core = c, furnish = function() return app end, inside = function() return inside end,
        home = function(id) return id == "remote.1" and h or nil end, changed = function() changed += 1 end,
        looks = { set = function(_, f)
            if refuse then return false end
            sets += 1
            Remote.refinish({ h }, h.n, f)
            return c:replace(Remote.definition(h))
        end } })
    local o = D.new({ core = c, rentals = w.rentals, clock = function() return w.day end, facts = ports.facts, version = ports.version,
        piece = ports.piece, apply = ports.apply })
    w.office = o
    w.settle()
    T.truthy(o:value("remote.1").pending, "the catalog is still being read")
    app.catalog.cursor.done = true
    w.settle(60)
    T.equal(o:value("remote.1").furniture, 2150)
    local all = { w = 12, d = 8, finish = { floor = "marble" }, windows = "b0.00g2n", partition = "h", door = "white" }
    T.truthy(o:order("remote.1", all))
    inside = true
    w.pass(D.MAX_DAYS)
    T.truthy(h.w == 8 and arch:walls("remote.1")[1].style == "a" and sets == 0, "not while he is in it")
    inside = false
    w.pass(2)
    T.truthy(h.w == 12 and h.d == 8 and changed == 1 and c.index["remote.1"].remote.width == 12, "the room")
    T.truthy(h.finish.floor == "marble" and h.finish.walls == "white" and h.finish.windows == "b0.00g2n", "the materials")
    local wall = arch:walls("remote.1")[1]
    T.truthy(wall.style == "h" and wall.openings[1].door.model == "white", "the partitions")
    T.truthy(o:job("remote.1") == nil and sets == 1, "once")
    -- done again (the game stopped before the end was written), it changes nothing more
    T.truthy(ports.apply("remote.1", D.change(all)))
    T.truthy(#arch:walls("remote.1") == 1 and h.w == 12 and changed == 1, "the same home")
    -- the new home is looked into again, windows can be taken away, and the resale has not moved: it follows the price paid
    w.settle(60)
    T.equal(o:value("remote.1").area, 96)
    T.equal(c:resale_price("remote.1"), math.floor(c.state.owned["remote.1"].paid * Core.RESALE))
    T.truthy(ports.apply("remote.1", D.change({ windows = "" })))
    T.truthy(h.finish.windows == nil and h.finish.floor == "marble", "windows closed")
    -- refused half way: the partitions go back to what they were
    refuse = true
    local ok, code = ports.apply("remote.1", D.change({ partition = "l", finish = { floor = "oak" } }))
    T.truthy(ok == false and code == "finish" and arch:walls("remote.1")[1].style == "h", "taken back")
    -- a tenant lives there: later
    c:set_hold("remote.1", "rented")
    T.equal(select(2, ports.apply("remote.1", D.change({ partition = "l" }))), "later")
end)

T.test("the bank silent when the save is read: it is asked again before the player is", function()
    vise.wait(0)
    local w = world(1000000)
    w.stop_after = true
    pcall(function() w.office:order("remote.1", LUXURY) end)
    w.stop_after = false
    w.silent = true
    w.start()
    w.pass(1, 1)
    T.truthy(w.office:job("remote.1").state == "paying", "still waiting for the bank")
    w.silent = false
    w.pass(1, 1)
    T.equal(w.office:job("remote.1").state, "active")
    -- and a bank that stays silent ends in the question, not in waiting for ever
    local x = world(1000000)
    x.stop_after = true
    pcall(function() x.office:order("remote.1", LUXURY) end)
    x.stop_after = false
    x.silent = true
    x.start()
    for _ = 1, 15 do x.pass(0.01, 1) end
    T.equal(x.office:job("remote.1").state, "unsure")
end)
