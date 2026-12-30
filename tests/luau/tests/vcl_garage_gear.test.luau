-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The equipment he draws in the plan of a garage: bought once, kept by the save, paid once whatever the moment the game stops, and what the
-- wash corner does: a clean car, no repair.
local T = require("vise_test")
local G = require("vcl_garage")
local Data = require("vcl_parking_plan_data")
local Kit = require("vcl_workshop_kit")
local Plan = require("vcl_parking_plan")
local Play = require("vcl_garage_game")
local Port = require("vcl_workshop_port")
local Shop = require("vcl_workshop")

local COST = 9000
local function start()
    local g = Play.game({ parkings = true }) g.start()
    local p = g.park_under()
    p.gear = { wash = true, hoist = true }
    g.own("suburban") g.run(1)
    return g, p
end
local function no(v, text) T.truthy(not v, text) end

T.test("each thing has a name, a price and a letter of its own ; the plans never hold a price", function()
    local seen, n = { r = true, p = true, c = true, w = true }, 0
    for _, k in ipairs(G.GEAR) do
        no(seen[k.letter]) no(seen[k.what]) seen[k.letter], seen[k.what] = true, true
        T.truthy(string.find(k.letter, "^%u$") and string.find(k.what, "^%l+$") and k.price > 0)
        T.truthy(Data.GEAR[k.key] and Data.MODELS[k.key], k.key)
    end
    for k, d in pairs(Data.GEAR) do n = n + 1 T.equal(d.price, nil) T.truthy(#d.name > 2 and #d.about > 2, k) end
    T.equal(n, #G.GEAR)
end)

T.test("bought once, kept by the save beside the stations, sold with the garage only", function()
    local g = start()
    local money = g.money
    T.equal(g.garage:price("pk_test", "gearwash"), COST) T.equal(g.garage:has("pk_test", "gearwash"), false)
    T.truthy(g.garage:buy("pk_test", "gearwash"))
    T.equal(g.money, money - COST) T.truthy(g.garage:geared("pk_test", "wash")) no(g.garage:geared("pk_test", "hoist"))
    T.equal(select(2, g.garage:buy("pk_test", "gearwash")), "owned") T.equal(g.money, money - COST)
    T.equal(select(2, g.garage:buy("pk_test", "gearlocker")), "not_drawn") T.truthy(#G.say("not_drawn") > 10)
    T.truthy(g.garage:buy("pk_test", "repair")) T.truthy(g.garage:buy("pk_test", "gearhoist"))
    g.start() g.run(2)
    T.truthy(g.garage:geared("pk_test", "wash") and g.garage:geared("pk_test", "hoist") and g.garage:has("pk_test", "repair"), "after a restart")
    no(g.garage:has("pk_test", "paint"))
    local set = g.garage:gear("pk_test") T.truthy(set.wash and set.hoist and not set.locker)
    -- A plan drawn again without it: still his.
    g.parkings[1].gear = nil g.run(1)
    T.truthy(g.garage:geared("pk_test", "wash")) T.equal(#g.garage:drawn("pk_test"), 0)
end)

T.test("not enough money, a save that refuses, a garage that is not his: nothing is paid", function()
    local g = start()
    g.money = COST - 1
    T.equal(select(2, g.garage:buy("pk_test", "gearwash")), "insufficient") T.equal(g.money, COST - 1) no(g.garage:geared("pk_test", "wash"))
    g.money = 100000 g.fail[G.SAVE_NAME] = true
    T.equal(select(2, g.garage:buy("pk_test", "gearwash")), "save_failed") T.equal(g.money, 100000) no(g.garage:geared("pk_test", "wash"))
    T.equal(select(2, g.garage:price("belville", "gearwash")), "not_owned")
end)

T.test("the game stops at each write of the purchase: paid and his, or neither", function()
    local kept, lost = 0, 0
    for n = 1, 12 do
        local g = start()
        local money, seen, cut = g.money, 0, nil
        g.tap = function() seen = seen + 1 if seen == n then cut = g.snapshot() end end
        T.truthy(g.garage:buy("pk_test", "gearwash"))
        g.tap = nil
        if not cut then break end
        g.blocks, g.money = cut.blocks, cut.money
        g.start() g.run(3)
        local paid = g.money < money
        T.equal(g.money, paid and money - COST or money, "moment " .. n) T.equal(g.garage:geared("pk_test", "wash"), paid, "moment " .. n)
        T.equal(g.garage.d.order, nil)
        if paid then kept = kept + 1 else lost = lost + 1 end
    end
    T.truthy(kept >= 1 and lost >= 1, kept .. " " .. lost)
end)

T.test("the plan: everything in the Studio, what is his in the game, and where it answers", function()
    local plan = {}
    for k, v in pairs(Plan.get("compact4")) do plan[k] = v end
    plan.items = { { "wash", 1, 2, 0, 0 }, { "prop_am_engine_hoist_01a", 3, 2, 0, 0 }, { "chest", -2, 2, 0, 0 }, { "bucket", 0, 2, 0, 0 } }
    local F = { x = 0, y = 0, z = 0, heading = 0 }
    local all, none, one = #Plan.pieces(plan, F, {}), #Plan.pieces(plan, F, { gear = {} }), Plan.pieces(plan, F, { gear = { wash = true } })
    T.equal(none, all - 2) T.equal(#one, all - 1)
    local g = Plan.gear(plan) T.truthy(g.wash and g.hoist and not g.locker) T.equal(Plan.gear(Plan.get("compact4")), nil)
    local a = Plan.answers(plan, F) T.equal(#a, 2) T.equal(a[1].what, "wash") T.equal(a[2].what, "repair") T.near(a[1].x, 1, 1e-6)
    local back = assert(Plan.decode(Plan.encode(plan))) T.equal(#back.items, 4) T.equal(back.items[2][1], "hoist")
end)

T.test("a wash corner and no Repair Station: the car is washed by hand, its damage and its bill stay", function()
    local g, p = start()
    T.truthy(g.garage:buy("pk_test", "gearwash"))
    local pk = { id = "pk_test", plan = {}, frame = {} }
    local spot = p.spots[1]
    local kit = Kit.new({ garage = g.garage, props = { valid = function() return false end, find = function() end }, ray = function() end, parking = function() return { list = { pk } } end, at = function() return 0, 0, 0 end, corners = function() return {} end,
        answers = function() return { { what = "wash", x = spot.x + 4, y = spot.y + 4, z = spot.z }, { what = "repair", x = spot.x + 4, y = spot.y + 4, z = spot.z } } end })
    local shop = Shop.new({ garage = g.garage, core = g.core, pay = function() return g.pay end, kit = kit, port = Port.new({ vise = g.w.vise, garage = g.port, ray = function() end }) })
    local function run(s) for _ = 1, s / 0.05 do g.run(0.05) shop:tick(0.05) end end
    g.down(p)
    local c = g.keep_in(p, 1) run(1)
    c.dirt, c.engine, c.body = 0.9, 0.5, 0.75
    run(1)
    -- At the wash corner: the key says what to do ; the tools of a station he has not do not answer.
    g.w.player.x, g.w.player.y = spot.x + 4, spot.y + 4 run(1)
    local at, sorts = nil, 0
    for _, t in ipairs((shop:works())) do if t.key:sub(1, 4) == "kit:" then sorts = sorts + 1 at = t end end
    T.equal(sorts, 1) T.equal(at.title, "Wash a car") T.equal(select(2, at.begin()), Shop.SAY.wash)
    local money, done = g.money, 0
    for _ = 1, 8 do
        run(1)
        local t = nil
        for _, k in ipairs((shop:works())) do if k.key:sub(1, 7) == "garage:" then t = k end end
        if not t then break end
        T.truthy(t.title:find("Clean the car", 1, true), t.title)
        g.w.player.x, g.w.player.y = t.stand.x, t.stand.y
        local ok, said = t.begin()
        T.equal(ok, true, tostring(said)) t.finish() done = done + 1
    end
    T.equal(done, 3) T.equal(c.dirt, 0) T.equal(c.engine, 0.5) T.equal(c.body, 0.75) T.equal(g.money, money)
    local uid = g.garage:uid_of(c.handle)
    T.equal(g.garage:car(uid).state.dirt, 0) T.equal(select(2, shop:quote_of(uid)), "station", "no repair with a hose")
end)
