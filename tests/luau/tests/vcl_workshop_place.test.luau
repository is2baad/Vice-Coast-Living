-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The Private Workshop Bay: a place of the level that is bought by itself, that holds a car, and where every work can be done on that car.
local T = require("vise_test")
local G = require("vcl_garage")
local Core = require("vcl_core")
local Kit = require("vcl_workshop_kit")
local Plan = require("vcl_parking_plan")
local Play = require("vcl_garage_game")
local Port = require("vcl_workshop_port")
local Shop = require("vcl_workshop")

local COST = 45000
-- Six places in a row, the last one a workshop bay. without: as before there was one (five places).
local function widen(p, t)
    local s = table.clone(p.spots[6]) s.t, s.w, s.l = t or "workshop", 3.6, 6
    p.spots = table.clone(p.spots) p.spots[6] = s
end
local function start(o, opts)
    opts = opts or {} opts.parkings = true
    local g = Play.game(opts) g.start()
    local p = g.park_under(o)
    widen(p)
    g.own("suburban") g.run(1)
    return g, p
end
local function mine(g) local n = 0 for _, b in pairs(g.garage:bays("pk_test")) do if b.state == "free" or b.state == "yours" then n = n + 1 end end return n end
local function works(g)
    return Shop.new({ garage = g.garage, core = g.core, pay = function() return g.pay end, kit = Kit.new({ garage = g.garage, props = {}, ray = function() end }),
        port = Port.new({ vise = g.w.vise, garage = g.port, ray = function() end }) })
end

T.test("bought: the place and the works in one order, once, and it is there after a restart", function()
    local g = start()
    local b = g.garage:bays("pk_test")
    T.equal(b[6].state, "sale") T.equal(b[6].workshop, true) T.equal(b[1].workshop, nil)
    T.equal(g.garage:price("pk_test", "workshop"), COST)
    T.equal(g.garage:has("pk_test", "workshop"), false)
    local money = g.money
    T.truthy(g.garage:buy("pk_test", "workshop"))
    T.equal(g.money, money - COST)
    T.equal(g.garage.d.garages.pk_test.own[6], g.suburban)
    T.equal(g.garage:has("pk_test", "workshop"), true) T.equal(mine(g), 2)
    T.equal(select(2, g.garage:buy("pk_test", "workshop")), "owned")
    T.equal(g.money, money - COST, "a second time: nothing is paid")
    g.start() g.run(2)
    T.equal(g.garage.d.garages.pk_test.own[6], g.suburban) T.equal(g.garage:has("pk_test", "workshop"), true)
    T.equal(select(2, g.garage:buy("pk_test", "workshop")), "owned")
end)

T.test("it is no ordinary place: not given with a home, not sold as one more place, told apart", function()
    local g = start({ n = 6, included = 2 })
    T.truthy(g.garage:buy("pk_test", "place"))              -- 5 ordinary ones: 2 his, 2 wait for the other home, 1 for sale
    T.equal(select(2, g.garage:buy("pk_test", "place")), "full_room")
    g.own("starter") g.run(1)
    local own = g.garage.d.garages.pk_test.own
    T.equal(own[6], nil, "nobody has it") T.equal(mine(g), 5)
    T.equal(g.garage:bays("pk_test")[6].state, "sale")
    for _, q in ipairs(g.garage:places()) do if q.id == "pk_test" then T.equal(q.bays, 1) T.equal(q.total, 6) T.equal(q.kit.workshop, false) end end
end)

T.test("not enough money, a save that refuses, a parking without one, a home he has not: refused, nothing is paid", function()
    local g = start()
    g.money = COST - 1
    T.equal(select(2, g.garage:buy("pk_test", "workshop")), "insufficient")
    T.equal(g.money, COST - 1) T.equal(g.garage.d.garages.pk_test.own[6], nil) T.equal(g.garage.d.garages.pk_test.workshop, nil) T.equal(g.garage.d.order, nil)
    g.money = 500000
    g.fail[G.SAVE_NAME] = true
    T.equal(select(2, g.garage:buy("pk_test", "workshop")), "save_failed")
    T.equal(g.money, 500000) T.equal(g.garage:has("pk_test", "workshop"), false)
    g.fail = {}
    T.truthy(g.garage:buy("pk_test", "workshop"))
    -- No such place.
    g = Play.game({ parkings = true }) g.start() g.park_under() g.own("suburban") g.run(1)
    local money = g.money
    T.equal(select(2, g.garage:buy("pk_test", "workshop")), "no_bay") T.equal(g.money, money)
    T.truthy(#G.say("no_bay") > 10)
    -- No home of the building.
    g = Play.game({ parkings = true }) g.start() widen(g.park_under()) g.run(1)
    T.equal(select(2, g.garage:buy("pk_test", "workshop")), "not_home")
end)

T.test("the game stops at each write of the purchase: paid and his, or neither", function()
    local kept, lost = 0, 0
    for n = 1, 12 do
        local g = start()
        local money, seen, cut = g.money, 0, nil
        g.tap = function() seen = seen + 1 if seen == n then cut = g.snapshot() end end
        T.truthy(g.garage:buy("pk_test", "workshop"))
        g.tap = nil
        if not cut then T.truthy(n > 4, "moments: " .. n) break end
        g.blocks, g.money = cut.blocks, cut.money
        g.start() g.run(Core.SETTLE + 6, false, 0.2)
        local paid = g.money < money
        T.equal(g.money, paid and money - COST or money, "moment " .. n)
        T.equal(g.garage:has("pk_test", "workshop"), paid, "moment " .. n)
        T.equal(g.garage.d.garages.pk_test.own[6], paid and g.suburban or nil, "moment " .. n)
        T.equal(g.garage.d.order, nil)
        if paid then kept = kept + 1 else lost = lost + 1 end
    end
    T.truthy(kept >= 1 and lost >= 1, kept .. " " .. lost)
end)

T.test("a car stands on it, and every work can be done there and only there", function()
    local g, p = start()
    T.truthy(g.garage:buy("pk_test", "workshop"))
    g.down(p)
    local a = g.keep_in(p, 6) g.run(1)
    local b = g.keep_in(p, 1) g.run(1)
    local ua, ub = g.garage:uid_of(a.handle), g.garage:uid_of(b.handle)
    T.equal(g.garage:car(ua).spot, 6) T.equal(g.garage:car(ub).spot, 1)
    a.engine, b.engine = 0.5, 0.5
    local shop = works(g)
    for _ = 1, 40 do g.run(0.05) shop:tick(0.05) end
    for _, what in ipairs({ "repair", "paint", "custom" }) do
        T.equal(g.garage:station(g.garage:car(ua), what), true, what)
        T.equal(g.garage:station(g.garage:car(ub), what), false, what .. " on the ordinary place")
    end
    T.truthy(shop:quote_of(ua).due > 0) T.equal(select(2, shop:quote_of(ub)), "station")
    g.w.player.x, g.w.player.y = a.x, a.y + 3
    for _ = 1, 40 do g.run(0.05) shop:tick(0.05) end
    T.truthy(#(shop:works()) >= 1, "a work is on offer at the car")
    T.truthy(g.garage:colors(ua, 1)) T.equal(select(2, g.garage:colors(ub, 1)), "station")
    -- It leaves the bay: the works go with the bay, not with the car.
    g.up(p)
    T.truthy(g.garage:transfer(ua, "pk_test", 1) == false, "that place is taken")
end)

T.test("the home is sold: not with a car on the bay ; then the bay goes with it, and can be bought again", function()
    local g, p = start()
    T.truthy(g.garage:buy("pk_test", "workshop"))
    g.own("starter") g.run(1)
    g.down(p) g.keep_in(p, 6) g.run(1) g.up(p)
    T.truthy(g.garage:keeps(g.suburban), "a car is in the way")
    T.truthy(not g.core:sell(g.suburban))
    T.equal(g.garage:keeps(g.starter), nil, "not in the way of the other home")
    T.truthy(string.find(g.garage:goes_with(g.suburban), "2 parking places", 1, true))
    local moved = g.garage:empty_home(g.suburban)
    T.truthy(moved, "it goes to the place of the other home")
    T.truthy(g.core:sell(g.suburban)) g.run(3)
    T.equal(g.garage.d.garages.pk_test.own[6], nil)
    T.equal(g.garage:has("pk_test", "workshop"), false, "his no more")
    T.equal(#g.garage:cars(), 1)
    T.equal(g.garage:price("pk_test", "workshop"), COST)
    local money = g.money
    T.truthy(g.garage:buy("pk_test", "workshop"))
    T.equal(g.money, money - COST) T.equal(g.garage.d.garages.pk_test.own[6], g.starter)
end)

T.test("a save made before there was such a bay: its places and its cars do not move, the bay is for sale", function()
    local g = Play.game({ parkings = true }) g.start()
    local p = g.park_under({ n = 5 })
    g.own("suburban") g.run(1) T.truthy(g.garage:buy("pk_test", "place")) T.truthy(g.garage:buy("pk_test", "place"))
    g.down(p) g.keep_in(p, 1) g.keep_in(p, 3) g.up(p) g.run(1)
    -- (one that had paid the works without a bay, which could be done before)
    g.garage.d.garages.pk_test.workshop = true assert(g.garage:_write())
    local own, spots = table.clone(g.garage.d.garages.pk_test.own), {}
    for _, c in ipairs(g.garage:cars()) do spots[c.uid] = c.spot end
    local s = table.clone(p.spots[5]) s.n, s.x, s.t, s.w, s.l = 6, s.x + 4, "workshop", 3.6, 6
    p.spots = table.clone(p.spots) p.spots[6] = s
    g.start() g.run(3)
    for n = 1, 6 do T.equal(g.garage.d.garages.pk_test.own[n], own[n], "place " .. n) end
    for _, c in ipairs(g.garage:cars()) do T.equal(c.spot, spots[c.uid]) T.truthy(g.garage:spot(c)) end
    T.equal(g.garage:price("pk_test", "workshop"), COST)
    T.truthy(g.garage:buy("pk_test", "workshop")) T.equal(g.garage.d.garages.pk_test.own[6], g.suburban)
end)

T.test("a garage bought alone has all its places: only the works are bought", function()
    local g = Play.game({ parkings = true }) g.start()
    widen(g.park_under({ id = "pk_private", kind = "private", homes = {}, included = 0, alone = true, price = 50000 })) g.run(1)
    T.equal(g.garage:bays("pk_private")[6].state, "sale")
    T.truthy(g.garage:buy("pk_private", "garage")) T.equal(g.garage.d.garages.pk_private.own[6], "own")
    T.equal(g.garage:has("pk_private", "workshop"), false)
    T.truthy(g.garage:buy("pk_private", "workshop")) T.equal(g.garage:has("pk_private", "workshop"), true)
end)

T.test("the ready-made plans: the bay is the last number, wide enough, and no other place has changed", function()
    local before = { luxury12 = 12, industrial6 = 6, collector10 = 10, triple3 = 3 }
    local last = { luxury12 = { 7.5, 3, 180 }, industrial6 = { 7.5, 10.2, 0 }, collector10 = { 6.4, 2.9, 0 }, triple3 = { 2.8, 8.8, 0 } }        -- the last ordinary one, where it was
    for _, id in ipairs(Plan.presets()) do
        local bays, n = Plan.get(id).bays, before[id]
        if n then
            T.equal(#bays, n + 1, id)
            local b, at = bays[n], last[id]
            T.truthy(math.abs(b.x - at[1]) < 0.001 and b.y == at[2] and b.yaw == at[3], id)
        end
        for i, b in ipairs(bays) do
            if id ~= "workshop2" then T.equal(b.t == "workshop", n ~= nil and i == n + 1, id .. " " .. i) end
            if b.t == "workshop" then T.truthy(b.w >= 3.6 and b.l == 6) end
        end
    end
end)

T.test("a plan of the Studio that makes an ordinary place of a bay he paid is not taken", function()
    local L = require("vcl_parking_world")
    local w = L.world()
    local ready = table.clone(L.PLAN) ready.bays = { L.PLAN.bays[1], table.clone(L.PLAN.bays[2]) } ready.bays[2].t = "workshop"
    local drawn = table.clone(ready) drawn.bays = { ready.bays[1], table.clone(ready.bays[2]) } drawn.bays[2].t = "standard"
    w.parking.o.plans = setmetatable({ get = function() return ready end }, { __index = L.PLANS })
    w.parking.o.plan_of = function() return drawn end
    local g = { d = { garages = { pk_ocean = { own = { [2] = "a" }, workshop = true } }, cars = {} }, may_enter = function() return true end, places = function() return {} end, uid_of = function() end }
    w.parking.garage = g w.parking:refresh()
    T.equal(w.parking.list[1].plan, ready)
    g.d = { garages = {}, cars = {} } w.parking:refresh()
    T.equal(w.parking.list[1].plan, drawn, "nothing is lost: the drawn one")
end)

T.test("in My Garages & Parking: offered with its price, then his, and the car on it is told apart", function()
    local Page = require("vcl_garage_pages")
    local g, p = start()
    local UI = { info = function(t, d) return { text = t, note = d } end, action = function(t, f) return { text = t, fn = f } end,
        submenu = function(t, page) return { text = t, page = page } end, notify = function(t) g.told = t end, confirm = function(_, _, yes) yes(true) end }
    local c = { UI = UI, lazy = function(_, _, fill) return fill end, tag = function(r) return r end, money = function(n) return n .. " $" end, done = function(t) g.told = t end,
        balance = function() return g.money end, waypoint = function() end }
    local function row(rows, part) for _, r in ipairs(rows) do if string.find(r.text, part, 1, true) then return r end end end
    local function garage() return row(Page.rows(c, g.garage), "Test Parking").page() end
    local money = g.money
    row(row(garage(), "Purchase Upgrade").page(), "Private Workshop Bay: 45000 $").fn()
    T.equal(g.told, "The Private Workshop Bay is yours.") T.equal(g.money, money - COST)
    T.truthy(string.find(row(row(garage(), "Purchase Upgrade").page(), "Private Workshop Bay").note, "Yours", 1, true))
    g.down(p) g.keep_in(p, 6) g.run(1)
    T.truthy(row(garage(), "Workshop bay 6: "))
    T.equal(row(garage(), "Your places").note, "2 of 6 (1 free)")
    local only = { places = function() local t = {} for _, q in ipairs(g.garage:places()) do if q.id == "pk_test" then t[1] = q end end return t end }
    T.truthy(string.find(Page.facts(c, only, g.suburban), "5 places", 1, true), "the ordinary ones: " .. tostring(Page.facts(c, only, g.suburban)))
end)
return nil
