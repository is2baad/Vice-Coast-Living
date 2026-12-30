-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- One pretend game for the tests of VCL Garages: the real rules, calls, Core and payments ; the street and the disk are made up.
-- g.blocks and g.money are the disk ; g.start() starts the game again, g.start(true) the script only ; g.load(snapshot) loads a save.
local T = require("vise_test")
local Buildings = require("vcl_buildings")
local Core = require("vcl_core")
local G = require("vcl_garage")
local Listings = require("vcl_listings")
local Methods = require("vcl_methods")
local Pay = require("vcl_pay")
local Port = require("vcl_garage_port")
local Remote = require("vcl_remote")
local Vault = require("vcl_garage_vault")
local World = require("vcl_garage_world")

local Play = {}
Play.SEDAN, Play.FOREIGN = "0xBF0A70C52349C98F", "0x1234567812345678"
local SEDAN, FOREIGN = Play.SEDAN, Play.FOREIGN
local S = G.places_of()

-- One game: the disk (blocks, money) lives in `g`, the script and the street are started again by g.start().
function Play.game(opts)
    opts = opts or {}
    local g = { money = 5000000, blocks = {}, gen = 1, notes = {}, said = {}, hint = nil, debits = 0, fail = {}, logs = {} }
    local homes, catalog = {}, {}
    for _, id in ipairs({ "suburban", "starter", "villa" }) do
        local l = Listings.get(id)
        local h = assert(Remote.create(homes, assert(Methods.spot(Buildings.get(l.site), l.door)), { w = l.w, d = l.d, site = l.site }))
        catalog[#catalog + 1] = Remote.definition(h)
        g[id] = Remote.id(h)
    end
    for _, e in ipairs(opts.catalog or {}) do catalog[#catalog + 1] = e g[e.id] = e.id end
    local function store(name)
        return { load = function() if g.shut and g.shut[name] then return g.gen, nil, "not_read" end return g.gen, g.blocks[name], nil end,
            save = function(_, text) if g.fail[name] or #text > 4096 then return false end g.blocks[name] = text if g.tap then g.tap(name, text) end return true end }
    end
    -- street = true: the script only ; otherwise the whole game, whose street is empty of what a script had made.
    function g.start(street)
        if not street then
            g.w = World.new({ floor = opts.floor or 12.27, absent = opts.absent, models = { [SEDAN] = true, [FOREIGN] = true, ["0x10D323D555AC74DB"] = true } })
            g.w.player.x, g.w.player.y, g.w.player.z = S.belville.x, S.belville.y, 13
        end
        local w = g.w
        w.ticks = {}
        g.core = Core.new({ catalog = catalog, store = store("core"), log = function(s) table.insert(g.logs, s) end, bank = { balance = function() return g.deaf and -1 or g.money end, room = function() return 1e9 end,
            debit = function(n) if g.money < n then return 0 end g.money, g.debits = g.money - n, g.debits + 1 if g.tap then g.tap("debit") end return n end,
            credit = function(n) g.money = g.money + n return n end } })
        g.pay = Pay.new({ core = g.core })
        g.port = Port.new({ vise = w.vise, log = function(s) table.insert(g.logs, s) end, ray = function(ax, ay, az, bx, by, bz)
            if g.unloaded then return nil end
            local z = w.ground(ax, ay, az)
            if z and z > bz then return ax, ay, z end end })
        local stores = {}
        for b = 1, opts.blocks or 3 do stores[b] = store(G.SAVE_NAMES[b]) end
        if g.shelf then g.vault = Vault.new({ shelves = g.shelf.shelves, log = function(s) table.insert(g.logs, "VCL|VAULT|" .. s) end }) end
        g.garage = G.new({ core = g.core, stores = stores, vault = g.vault, seed = function() return 77 end, parkings = opts.parkings and function() return g.parkings end, pay = function() return g.pay end, port = g.port,
            notes = { get = function() return g.notes end, set = function(t) g.notes = t end }, log = function(s) table.insert(g.logs, s) end,
            say = function(s) g.said[#g.said + 1] = s end, hint = function(s) g.hint = s end })
        g.core.guard = function(id) return g.garage:keeps(id) end
        g.core.on_result = function(r) if r.kind == "sell" and r.ok then g.garage:sold(r.id) end end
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
            press = false
        end
    end
    function g.own(id) assert(g.core:buy(g[id])) g.run(2) assert(g.core:owns(g[id])) end
    -- A car the player found somewhere, which he parks on place n.
    function g.bring(place, n, model)
        local s = S[place].spots[n]
        local c = g.w.spawn(model or SEDAN, s.x + 60, s.y, g.w.floor + 0.5, 0)
        g.w.get_in(c)
        g.w.drive(s.x, s.y, nil, s.h)
        g.run(0.2)
        return c
    end
    function g.park(place, n, model) local c = g.bring(place, n, model) g.run(0.1, true) g.w.get_out() return c end
    function g.go(x, y) g.w.player.x, g.w.player.y = x, y end
    -- A parking under the driveway of Belville (the street is right above it), n places in a row. Its level stands when it is told to.
    function g.park_under(o)
        o = o or {}
        local p = { id = o.id or "pk_test", name = o.name or "Test Parking", kind = o.kind or "residential", level = 1, homes = o.homes or { g.suburban, g.starter }, spots = {},
            included = o.included or 1, premium = o.premium, alone = o.alone, price = o.price, standing = false }
        for n = 1, o.n or 6 do p.spots[n] = { n = n, x = S.belville.x + (o.x or 0) + (n - 1) * 2.6, y = S.belville.y + (o.y or 0), z = o.z or -50, h = 0, w = 2.6, l = 5.2, t = "standard" } end
        g.parkings = g.parkings or {}
        table.insert(g.parkings, p)
        return p
    end
    function g.stand(p, yes)
        p.standing = yes
        g.w.levels[p.id] = nil
        for i = #g.w.levels, 1, -1 do if g.w.levels[i].id == p.id then table.remove(g.w.levels, i) end end
        if yes then table.insert(g.w.levels, { id = p.id, x = p.spots[1].x, y = p.spots[1].y, z = p.spots[1].z, r = 60 }) end
    end
    -- He goes down into the level: it is built first. Up again: as the passages do, the garages settle, then the level
    -- goes. g.fell: how many of his cars were still in it (those that are nobody's are the affair of the passages).
    function g.down(p) g.stand(p, true) g.w.player.x, g.w.player.y, g.w.player.z = p.spots[1].x, p.spots[1].y + 7, p.spots[1].z g.run(0.1) end
    function g.up(p)
        g.w.player.x, g.w.player.y, g.w.player.z = S.belville.x, S.belville.y + 12, g.w.floor
        p.standing = false
        local n = 0
        while not g.garage:settled(p.id) and n < 200 do n = n + 1 g.run(0.1) end
        T.truthy(n < 200, "the level never settles")
        g.stand(p, false)
        for e, c in pairs(g.w.cars) do if c.z < 0 then g.w.cars[e] = nil if c.mission or g.garage:uid_of(e) then g.fell = (g.fell or 0) + 1 end end end
    end
    -- A car he drives onto place n of the parking (the passage has put it in the level).
    function g.drive_in(p, n, model, c)
        c = c or g.w.spawn(model or SEDAN, p.spots[n].x, p.spots[n].y + 7, p.spots[n].z + 0.5, 0)
        g.w.get_in(c)
        g.w.drive(p.spots[n].x, p.spots[n].y, p.spots[n].z + 0.5, 0)
        g.run(0.2)
        return c
    end
    function g.keep_in(p, n, model) local c = g.drive_in(p, n, model) g.run(0.1, true) g.w.get_out() g.w.player.y = p.spots[n].y + 7 return c end
    function g.snapshot() return { blocks = table.clone(g.blocks), money = g.money } end
    function g.load(s) g.blocks, g.money, g.gen = table.clone(s.blocks), s.money, g.gen + 1 end
    return g
end
function Play.same(a, b)
    local n = 0
    for slot, i in pairs(a.slots) do if b.slots[slot] ~= i then return false end n = n + 1 end
    for _ in pairs(b.slots) do n = n - 1 end
    return n == 0 and a.plate == b.plate:gsub("%s+$", "") and math.abs(a.dirt - b.dirt) < 0.006 and math.abs(a.fuel - b.fuel) < 1
end
function Play.only(g) local list = {} for _, c in pairs(g.w.cars) do list[#list + 1] = c end T.equal(#list, 1, "one car") return list[1] end
function Play.copy(c) local o = table.clone(c) o.slots = table.clone(c.slots) return o end
function Play.own(g, place, home) g.own(home or "suburban") local ok, why = g.garage:buy(place or "belville", "garage") T.equal(why, nil) T.truthy(ok) end

return Play
