-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The villas as homes, in one pretend street with a home at a door, its lobby and its parking: never two of them at once, never more objects
-- than the game can hold (what is asked away dies late here, as in the game), bought and saved as any home, its garage kept. No game.
local T = require("vise_test")
local L = require("vcl_parking_world")
local Play = require("vcl_garage_game")
local Homes = require("vcl_villa_homes")
local Stage = require("vcl_stage")
local Villa = require("vcl_villa")
local Plan = require("vcl_villa_plan")
local Lobby = require("vcl_lobby")
local Core = require("vcl_core")
local Definition = require("vcl_definition")

local MOST = 270
local function site(plan, y) return { id = "villa.test_" .. plan, plan = plan, name = "Test " .. plan, district = "Test", description = "A villa.", price = 1000000, seen = true, x = 215, y = y or 190, z = 9.95, heading = 0 } end

-- The street of the parkings, with a villa up the road. o: plan, things (pieces of his own), slow (seconds an object takes to die)
local function street(o)
    o = o or {}
    local w = L.world({ delay = 0.1 })
    local dying, plain = {}, w.props.delete
    w.props.delete = function(e) if w.objects[e] and not dying[e] then dying[e] = w.clock + (o.slow or 1.5) * (0.5 + (e % 10) / 10) end end
    w.props.tint, w.props.glow, w.props.solid = function() end, function() end, function() end
    local ports = { props = function() return w.props end }
    local before = Homes.SITES
    w.catalog = Homes.load({}, Plan, { claims = w.remote.claims, ports = ports, log = function(s) w.logs[#w.logs + 1] = s end, sites = { site(o.plan or "suburban", o.y) } })
    T.equal(Homes.SITES, before)
    ports.props()
    w.things = o.things or 0
    w.furnish = { runtime = {}, interiors = { count = function() return w.things end }, architect = { count = function() return 0 end } }
    w.homes = assert(Homes.wire({ remote = w.remote, parking = w.parking, homes = function() return w.rows end, furnish = w.furnish, claims = w.remote.claims, travel = w.travel,
        props = w.props, garage = function() return nil end, log = function(s) w.logs[#w.logs + 1] = s end }))
    w.id = w.catalog[1].id
    local tick = w.tick
    function w.tick(dt)
        for e, at in pairs(dying) do if at <= w.clock then dying[e] = nil plain(e) end end
        tick(dt)
        T.truthy(w.homes:step(dt), table.concat(w.logs, "\n", math.max(1, #w.logs - 5)))
        local v = w.homes.villa
        local ours, others = v.up ~= nil and #v.up.objs + #v.up.pend > 0, false
        for _, b in ipairs({ w.remote, w.parking.build }) do for _, s in pairs(b.shells) do if #s.objs + #s.pending > 0 then others = true end end end
        if ours and others then
            local q = {}
            for _, b in ipairs({ w.remote, w.parking.build }) do for id, c in pairs(b.shells) do q[#q + 1] = id .. " " .. #c.objs end end
            error("a villa and another level at once: " .. table.concat(q, ", ") .. ", villa " .. #v.up.objs .. " " .. tostring(v.up.leaving))
        end
        T.truthy(w.most <= MOST, "objects: " .. w.most)
    end
    return w
end
local function run(w, seconds, stop)
    for k = 1, math.floor(seconds / 0.05 + 0.5) do
        if k % 3 == 0 then T.wait(1) end
        w.tick(0.05)
        if stop and stop() then return true end
    end
    return stop == nil
end
local function go(w, x, y) w.me = { x = x, y = y, z = 11, h = 0 } end
local function tail(w) return table.concat(w.logs, " ; ", math.max(1, #w.logs - 8)) end
local function whole(w) return function() return w.homes:standing(w.id) and #w.homes.villa.up.near == 0 and w.homes.villa.up.told == true end end
local function home(w) return function() local s = w.remote.shells[w.home] or w.remote.shells[w.home2] return s ~= nil and s.done == true end end

T.test("every plot is a home the catalog takes ; one never seen in game is for the trial mode only", function()
    local list, rows = Homes.catalog({}, Plan, true)
    T.equal(#list, #Homes.SITES)
    T.truthy(Core.check_catalog(list))
    for i, e in ipairs(list) do
        local ok, errors = Definition.check(e)
        T.truthy(ok, table.concat(errors or {}, " ; "))
        T.truthy(#e.exterior == 1 and rows[i].id == e.id, e.id)
        if rows[i].site.land then                           -- building land: nothing on it, and the works are paid beside it
            T.truthy(#e.interior == 0 and e.levels == nil and e.price >= 500000 and rows[i].plan.w == rows[i].site.w, e.id)
        else
            T.truthy(e.price >= 2000000, "a villa is not cheap")
            T.truthy(#e.interior > 0 and #e.levels >= 2, e.id)
        end
    end
    local seen = 0
    for _, s in ipairs(Homes.SITES) do if s.seen then seen = seen + 1 end end
    T.equal(#Homes.catalog({}, Plan, false), seen)
end)

T.test("the worst case of all that can stand together stays under the store of the game", function()
    local worst = 0
    for _, id in ipairs({ "suburban", "coastal", "mansion" }) do
        local w = street({ plan = id })
        go(w, 215, 180)
        T.truthy(run(w, 60, whole(w)), id .. ": " .. tail(w))
        for _, things in ipairs({ 0, 5, 30, 80, 200 }) do
            w.things = things
            run(w, 3)
            local n = w.homes.villa:size(w.id)
            local spare = w.furnish.runtime.most(w.id)
            T.truthy(w.homes:standing(w.id), "nothing of the house itself goes")
            T.truthy(n + math.min(things, spare) <= Stage.MOST, id .. ": " .. n .. " and " .. spare)
            -- (what his things may be is told before he adds one, vcl_home_full: the plan keeps what it has)
            T.equal(spare, Stage.MOST - n, id .. ": room for his " .. things .. " things")
            T.equal(n, w.homes.villa:whole(w.id), id .. ": the garden stays whole")
            worst = math.max(worst, n + spare)
        end
    end
    -- A lobby beside a home (vcl_lobby), a villa and what is his there: each pair alone, never three.
    T.truthy(math.max(worst, Lobby.STORE) <= MOST, "worst: " .. worst)
end)

T.test("he walks from the home to the villa and back: one goes away whole before the other comes", function()
    local w = street()
    go(w, 215, 95)
    T.truthy(run(w, 30, home(w)), "the home at the door: " .. tail(w))
    T.equal(w.homes.villa.up, nil)
    go(w, 215, 180)
    T.truthy(run(w, 60, whole(w)), "the villa: " .. tail(w))
    T.equal(next(w.remote.shells), nil)
    go(w, 215, 99)
    T.truthy(run(w, 40, home(w)), "the home again: " .. tail(w))
    T.equal(w.homes.villa.up, nil)
    T.truthy(w.most > 170, "it was a real one")
end)

T.test("an object that never dies: nothing is built over it", function()
    local w = street({ slow = 1000 })
    go(w, 215, 180)
    T.truthy(run(w, 60, whole(w)))
    go(w, 215, 99)
    run(w, 40)
    T.equal(next(w.remote.shells), nil)
    T.equal(w.homes:holds(), true)
end)

-- (seen offline on 29 Dec 2026: 302 objects. The place had been found free before the villa came, no home was near enough to ask again.)
T.test("from a villa far from any home he is brought to a home: nothing is built before the villa is gone", function()
    local w = street({ slow = 4, y = 900 })
    go(w, 215, 95)
    T.truthy(run(w, 30, home(w)), "the home at the door: " .. tail(w))
    go(w, 215, 890)
    T.truthy(run(w, 90, whole(w)), "the villa: " .. tail(w))
    go(w, 215, 95)
    local villa = w.homes.villa
    w.remote.o.only = function() return villa.up == nil and w.home end       -- (the parking answers for the homes while he is brought to one: the villa is not asked)
    T.truthy(run(w, 60, function()
        local n = 0
        for _, s in pairs(w.remote.shells) do n = n + #s.objs + #s.pending end
        T.truthy(n == 0 or villa:gone(), n .. " objects of the home beside " .. #villa.going .. " of the villa")
        return home(w)()
    end), "the home again: " .. tail(w))
end)

T.test("he takes the lift of the parking while the villa stands: it goes first", function()
    local w = street()
    go(w, 212, 150)
    T.truthy(run(w, 60, function() return w.homes.villa.up ~= nil and w.homes.villa.up.whole end), tail(w))
    go(w, 212, 100)
    run(w, 0.3)
    w.press = true
    T.truthy(run(w, 12, function() return w.asked ~= nil end), "the panel: " .. tail(w))
    T.truthy(L.pick(w, "Parking"), L.read(w))
    T.truthy(run(w, 40, function() return w.parking.inside ~= nil and w.parking.trip == nil end), "down: " .. tail(w))
    T.truthy(not w.fell, "he does not fall")
end)

T.test("anywhere, at any moment: never too many objects", function()
    local w = street({ plan = "mansion", things = 40 })
    local seed = 7
    local function rnd(n) seed = (seed * 16807) % 2147483647 return seed % n end
    local places = { { 215, 99 }, { 215, 180 }, { 212, 150 }, { 215, 205 }, { 900, 99 }, { 200, 90 }, { 215, 420 }, { 230, 130 } }
    for _ = 1, 40 do
        local p = places[rnd(#places) + 1]
        if w.remote.inside == nil and w.parking.inside == nil and w.parking.trip == nil then go(w, p[1], p[2]) end
        run(w, 1 + rnd(9))
    end
    T.truthy(w.most <= MOST, "most: " .. w.most)
end)

T.test("bought, saved, there again after a restart ; its garage comes with it and keeps his car", function()
    local list, rows = Homes.catalog({}, Plan, true, { site("coastal", 100) })
    local g = Play.game({ catalog = list, parkings = true })
    local id = list[1].id
    local up = nil
    local homes = Homes.new({ rows = rows, plans = Plan, stage = Stage.new({ claims = { held = {}, spots = {} } }), seen = 150, where = function() return nil end,
        runtime = function() return { up = nil, step = function() return true end, ready = function(_, q) return q == up end, release = function() end } end })
    g.parkings = homes:parkings(nil)
    T.equal(homes:parkings(nil), g.parkings)
    local p = g.parkings[1]
    T.equal(#p.spots, 2)
    g.money = 9000000
    g.start()
    g.own(id)
    g.run(1)
    T.equal(g.garage:may_enter(p.id), true)
    T.equal(g.garage:bays(p.id)[2].owner, id)
    -- the garage of a villa is at the height of the street
    g.w.floor = p.spots[1].z
    g.stand(p, true)
    g.keep_in(p, 1)
    g.run(3)
    local row = g.garage:places()
    local mine
    for _, q in ipairs(row) do if q.id == p.id then mine = q end end
    T.equal(mine.used, 1)
    g.start()
    g.w.floor = p.spots[1].z
    g.run(2)
    T.truthy(g.core:owns(id))
    p.standing = false
    g.run(1)
    T.truthy(g.garage:settled(p.id))
    g.w.player.x, g.w.player.y, g.w.player.z = p.spots[1].x, p.spots[1].y - 15, p.spots[1].z + 1
    g.stand(p, true)
    g.run(6)
    local c = Play.only(g)
    T.truthy(math.abs(c.x - p.spots[1].x) + math.abs(c.y - p.spots[1].y) < 0.6, "on its place")
end)

T.test("sold with his car in the garage: refused, whether the villa stands or not ; without the car it is sold, and nothing of it stays", function()
    local list, rows = Homes.catalog({}, Plan, true, { site("coastal", 100) })
    local g, id = Play.game({ catalog = list, parkings = true }), list[1].id
    local homes = Homes.new({ rows = rows, plans = Plan, stage = Stage.new({ claims = { held = {}, spots = {} } }), seen = 150, where = function() return nil end,
        runtime = function() return { up = nil, step = function() return true end, ready = function() return false end, release = function() end } end })
    g.parkings = homes:parkings(nil)
    local p = g.parkings[1]
    g.money = 9000000
    g.start()
    g.own(id)
    g.run(1)
    g.w.floor = p.spots[1].z
    g.stand(p, true)
    g.keep_in(p, 1)
    g.run(3)
    for _, up in ipairs({ true, false }) do
        g.stand(p, up)
        g.run(1)
        local ok, why = g.core:sell(id)
        T.equal(ok, false)
        T.equal(why, "guarded")
    end
    T.equal(#g.garage:cars(p.id), 1)
    g.stand(p, true)
    g.run(5)
    local uid = g.garage:cars(p.id)[1].uid
    T.truthy(g.garage:let_go(uid))
    g.run(2)
    T.equal(#g.garage:cars(p.id), 0)
    T.truthy(g.core:sell(id))
    g.run(3)
    T.equal(g.core:owns(id), false)
    T.equal(g.garage:may_enter(p.id), false)
end)
