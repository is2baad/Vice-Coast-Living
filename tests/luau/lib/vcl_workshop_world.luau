-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- One game with a home, a driveway of his and a car parked in it, for the tests of the workshop. Rules, calls, Core and payments are the
-- real ones ; the game is made up (vcl_garage_world). The disk (blocks, money) lives in `g`, the script is started again by g.start().
local T = require("vise_test")
local Buildings = require("vcl_buildings")
local Core = require("vcl_core")
local G = require("vcl_garage")
local Listings = require("vcl_listings")
local Methods = require("vcl_methods")
local Pay = require("vcl_pay")
local Port = require("vcl_garage_port")
local Remote = require("vcl_remote")
local Shop = require("vcl_workshop")
local ShopPort = require("vcl_workshop_port")
local World = require("vcl_garage_world")

local SEDAN = "0xBF0A70C52349C98F"
local LIVERY = 0x805D8F10
local S = (G.places_of or G.places)()

-- opts: money ; props (an object port: the equipment is put) ; bare: nothing is bought
return function(opts)
    opts = opts or {}
    local g = { money = opts.money or 5000000, blocks = {}, gen = 1, notes = {}, said = {}, debits = 0, fail = {}, logs = {}, walls = {}, spot = S.belville.spots[1] }
    local l = Listings.get("suburban")
    local home = assert(Remote.create({}, assert(Methods.spot(Buildings.get(l.site), l.door)), { w = l.w, d = l.d, site = l.site }))
    local catalog = { Remote.definition(home) }
    g.home = Remote.id(home)
    local function log(s) table.insert(g.logs, s) end
    local function store(name)
        return { load = function() return g.gen, g.blocks[name], nil end,
            save = function(_, text) if g.fail[name] then return false end g.blocks[name] = text if g.tap then g.tap(name, text) end return true end }
    end
    local function ray(ax, ay, az, bx, by, bz)
        for _, w in ipairs(g.walls) do                      -- { x1, y1, x2, y2 }: boxes from the ground up
            for k = 0, 40 do
                local x, y = ax + (bx - ax) * k / 40, ay + (by - ay) * k / 40
                if x >= w[1] and x <= w[3] and y >= w[2] and y <= w[4] then return x, y, az end
            end
        end
        if (az - g.w.floor) * (bz - g.w.floor) < 0 then return ax, ay, g.w.floor end
    end
    -- street = true: the script only ; otherwise the whole game, whose street is empty of what a script had made.
    function g.start(street)
        if not street then
            g.w = World.new({ floor = 12.27, models = { [SEDAN] = true } })
            local w = g.w
            w.player.x, w.player.y, w.player.z = S.belville.x, S.belville.y, 13
            w.parts[LIVERY] = { 0x50000001, 0x50000002 }
            w.slot_of[0x50000001], w.slot_of[0x50000002] = LIVERY, LIVERY
        end
        local w = g.w
        w.ticks = {}
        g.core = Core.new({ catalog = catalog, store = store("core"), log = log, bank = { balance = function() return g.deaf and -1 or g.money end, room = function() return 1e9 end,
            debit = function(n) if g.money < n then return 0 end g.money, g.debits = g.money - n, g.debits + 1 if g.tap then g.tap("debit") end return n end,
            credit = function(n) g.money = g.money + n return n end } })
        g.pay = Pay.new({ core = g.core })
        g.port = Port.new({ vise = w.vise, log = log, ray = ray })
        g.garage = G.new({ core = g.core, store = store(G.SAVE_NAME), pay = function() return g.pay end, port = g.port,
            notes = { get = function() return g.notes end, set = function(t) g.notes = t end }, log = log, say = function(s) g.said[#g.said + 1] = s end })
        g.kit = opts.props and require("vcl_workshop_kit").new({ garage = g.garage, props = opts.props, ray = ray, log = log }) or nil
        g.shop = Shop.new({ garage = g.garage, core = g.core, pay = function() return g.pay end, log = log, kit = g.kit, say = function(s) g.said[#g.said + 1] = s end,
            open = function(uid, what) g.opened = what .. uid end, port = ShopPort.new({ vise = w.vise, log = log, ray = ray, garage = g.port }) })
        g.run(0.5)
    end
    function g.run(seconds, press, dt)
        dt = dt or 0.05
        for i = 1, math.ceil(seconds / dt) do
            if i % 15 == 0 then T.wait(1) end
            g.w.tick(dt)
            g.core:sync(dt)
            g.pay:tick()
            g.garage:tick(dt, press)
            g.shop:tick(dt)
            press = false
        end
    end
    function g.go(x, y) g.w.player.x, g.w.player.y = x, y end
    function g.snapshot() return { blocks = table.clone(g.blocks), money = g.money } end
    function g.load(s) g.blocks, g.money, g.gen = table.clone(s.blocks), s.money, g.gen + 1 end
    -- E at the first work on offer whose title starts so: true when it begins ; else what he is told.
    function g.press(title)
        g.run(1)
        for _, t in ipairs((g.shop:works())) do
            if not title or t.title:sub(1, #title) == title then
                if t.stand and not g.away then g.go(t.stand.x, t.stand.y) end          -- he works where the work is (g.away: he stays where he is)
                local ok, text = t.begin()
                if ok then return true, t end
                return text, t
            end
        end
        return nil
    end
    function g.titles() local t = {} for i, w in ipairs((g.shop:works())) do t[i] = w.title end return table.concat(t, " / ") end
    -- Does everything there is to do, up to the end.
    function g.work()
        for n = 1, 12 do
            local ok, t = g.press()
            if ok == nil then return n - 1 end
            T.equal(ok, true)
            t.finish()
        end
        error("never done")
    end
    g.start()
    assert(g.core:buy(g.home)) g.run(2)
    assert(g.garage:buy("belville", "garage"))
    if not opts.bare then for _, what in ipairs({ "repair", "paint", "custom" }) do assert(g.garage:buy("belville", what)) end end
    local s = g.spot
    g.car = g.w.spawn(SEDAN, s.x + 60, s.y, g.w.floor + 0.5, 0)
    g.car.slots[LIVERY] = 0x50000001
    g.w.get_in(g.car)
    g.w.drive(s.x, s.y, nil, s.h)
    g.run(0.2) g.run(0.1, true)
    g.w.get_out()
    g.run(1)
    assert(#g.garage.d.cars == 1)
    return g
end
