-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The damage of a kept car is remembered: engine, body, tires. Never under the floor, never a car lost, and a repair forgets it.
local T = require("vise_test")
local G = require("vcl_garage")
local Play = require("vcl_garage_game")
local Shop = require("vcl_workshop")
local ShopPort = require("vcl_workshop_port")
local Store = require("vcl_garage_store")

local function near(a, b) return math.abs(a - b) < 0.03 end
local function one(g) return Play.only(g) end
local function kept(o)
    local g = Play.game(o) g.start()
    Play.own(g)
    local c = g.park("belville", 1) g.run(1)
    return g, c, { x = c.x, y = c.y }
end
-- (one he drove there himself stays in the street while he plays: here the game takes it, as it may)
local function away_and_back(g, s) g.go(s.x + 400, s.y) g.run(6) g.w.cars = {} g.run(1) T.equal(g.w.count(), 0, "it went") g.go(s.x + 8, s.y) g.run(12) return one(g) end
local function price(g)
    return Shop.estimate(Shop._damage({ port = ShopPort.new({ vise = g.w.vise, garage = g.port }), garage = g.garage }, 1, one(g).handle))
end

T.test("he goes away and comes back, the script or the game starts again: the same damage, and it does not grow", function()
    local g, c, s = kept()
    c.engine, c.body, c.burst = 0.62, 0.8, { [0] = true, [5] = true }
    g.run(2)
    local st = g.garage:car(1).state
    T.truthy(st.engine == 60 and st.body == 80 and st.tires == 9, tostring(st.engine) .. " " .. tostring(st.body) .. " " .. tostring(st.tires))
    for round = 1, 6 do
        T.wait(1)
        if round == 3 then g.start() g.go(s.x + 8, s.y) g.run(12) elseif round == 5 then g.start(true) g.run(5) else away_and_back(g, s) end
        local n = one(g)
        T.truthy(near(n.engine, 0.6), "engine " .. n.engine) T.truthy(n.burst[0] and n.burst[5] and not n.burst[1] and not n.burst[4], "tires")
        st = g.garage:car(1).state
        T.truthy(st.engine == 60 and st.body >= 80 and st.body <= 85 and st.tires == 9, "round " .. round .. ": " .. st.engine .. " " .. st.body .. " " .. st.tires)
    end
end)

T.test("a wreck comes back at the floor, never burning, never new, and its repair is the biggest a car made again can need", function()
    local g, c, s = kept()
    c.dead, c.engine = true, 0
    local n = away_and_back(g, s)
    g.run(5)
    T.truthy(not n.dead and near(n.engine, 0.3) and n.body >= 0.5, "engine " .. n.engine .. " body " .. n.body)
    local st = g.garage:car(1).state
    T.truthy(st.engine == 30 and st.body == 50 and st.tires == 15)
    local est, most = price(g), Shop.estimate({ engine = 0.3, body = 0.5, tires = { "fl", "fr", "rl", "rr" } })
    T.equal(#est.lines, 3) T.equal(est.total, most.total)
    -- Again and again: the same wreck, the same floor, one car.
    for _ = 1, 3 do n.dead, n.engine = true, 0 n = away_and_back(g, s) end
    T.truthy(#g.garage:cars() == 1 and not n.dead and g.garage:car(1).state.engine == 30)
end)

T.test("a car that takes it otherwise: it burns once, is made again without, and its price still knows", function()
    local g, c, s = kept()
    c.engine, c.body = 0.4, 0.6
    g.run(2)
    g.w.takes = 12
    away_and_back(g, s) g.run(20)
    local n = one(g)
    T.truthy(not n.dead and n.engine == 1, "whole to look at")
    T.truthy(#g.garage:cars() == 1 and g.garage:car(1).state.engine == 40 and g.garage:car(1).state.body == 60, "the record is as it was")
    local est = price(g)
    T.truthy(#est.lines == 2 and est.total == Shop.estimate({ engine = 0.4, body = 0.6 }).total)
end)

T.test("repaired by hand or paid and cut: forgotten, and he comes back to a whole car", function()
    for _, how in ipairs({ "hand", "paid", "refused" }) do
        local g, c, s = kept()
        T.truthy(g.garage:buy("belville", "repair"))
        c.engine, c.body, c.burst = 0.5, 0.7, { [1] = true }
        g.run(2)
        away_and_back(g, s)
        T.truthy(#price(g).lines == 3, how)
        if how == "refused" then g.fail[G.SAVE_NAMES[1]] = true end
        if how == "paid" then
            local cut = nil
            g.tap = function(what) if what == "debit" then cut = true elseif cut == true then cut = g.snapshot() end end
            T.truthy(g.garage:pay_repair(1, 1000))
            g.tap = nil
            g.load(type(cut) == "table" and cut or g.snapshot()) g.start() g.go(s.x + 8, s.y) g.run(12)
        else T.truthy(g.garage:repaired(1)) end
        g.run(2) g.fail = {} g.run(8)
        T.equal(#price(g).lines, 0, how)
        T.equal(g.garage:car(1).state.engine, nil, how)
        local n = away_and_back(g, s)
        T.truthy(n.engine == 1 and n.body == 1 and not n.burst, how)
    end
end)

T.test("the game stops, or its save refuses, at any moment: the car is there, no worse than the floor", function()
    for cut = 0, 7 do
        local g, c, s = kept()
        c.engine, c.body = 0.35, 0.55
        g.fail[G.SAVE_NAMES[1]] = cut % 2 == 1 or nil
        g.run(0.3 + cut * 0.3)
        c.dead, c.engine = true, 0
        g.go(s.x + 400, s.y) g.run(cut * 0.15)
        g.fail = {}
        g.start(cut % 4 < 2) g.go(s.x + 400, s.y) g.run(6) g.go(s.x + 8, s.y) g.run(15)
        local n = one(g)
        T.truthy(#g.garage:cars() == 1 and not n.dead and n.engine >= 0.29 and n.body >= 0.5, "moment " .. cut)
    end
end)

T.test("another shop of the game repairs it: whole here too", function()
    local g, c, s = kept()
    c.engine = 0.5 g.run(2)
    c = away_and_back(g, s) g.run(3)
    c.engine, c.body = 1, 1 g.run(3)
    T.equal(g.garage:car(1).state.engine, nil)
end)

T.test("the card: an older one is read, a whole car is not one byte longer, a version before reads the damaged one", function()
    local items = Store.pack({ 0x11000001, 0x20000001 })
    local function card(state) return { garages = {}, top = 1, cars = { { uid = 1, rev = 1, block = 1, place = "belville", spot = 1, at = "i", model = Play.SEDAN, plate = "A1", state = state, items = items } } } end
    local whole = Store.encode(card({ dirt = 0.1, fuel = 0.8 }), 1, { rev = 1 })
    T.truthy(string.find(whole, "|10.0.0.80|", 1, true), whole)
    local r = Store.decode(whole).cars[1].state
    T.truthy(r.engine == nil and r.body == nil and r.tires == nil and r.fuel == 0.8)
    local hurt = Store.encode(card({ dirt = 0.1, fuel = 0.8, engine = 30, body = 50, tires = 15 }), 1, { rev = 1 })
    T.truthy(string.find(hurt, "|10.0.0.80.30.50.15|", 1, true), hurt)
    T.truthy(#hurt - #whole <= 10)
    r = Store.decode(hurt).cars[1].state
    T.truthy(r.engine == 30 and r.body == 50 and r.tires == 15 and r.fuel == 0.8)
    -- What the version before does with that line: its pattern, then the first four numbers.
    local state = string.match(hurt, "\nv|%d+|%d+|[%w_%.%-]+|%d+|[io]m?|%x+|[^|]*|%-?%d+|([%d%.]+)|[%d%.]*|.*$")
    T.equal(state, "10.0.0.80.30.50.15")
end)

T.test("a save with no room left: the damage is not written, every car is, and the garages still work", function()
    local g = Play.game({ parkings = true, blocks = 1 }) g.start()
    local p = g.park_under({ n = 40, included = 40 })
    g.own("suburban") g.run(1) g.down(p)
    local n = 0
    for i = 1, 40 do
        T.wait(1)
        local c = g.drive_in(p, i)
        for k in pairs(c.slots) do if k >= g.w.BODY and k <= g.w.BODY + 30 and (k * 7 + i * 13) % 3 == 0 then c.slots[k] = 0x40000002 + (k - g.w.BODY) * 256 end end
        g.run(0.1, true) g.w.get_out()
        if #g.garage:cars() == n then g.w.cars[c.handle] = nil break end
        n = n + 1
    end
    T.truthy(n >= 3, "cars: " .. n)
    -- What the save keeps free for a car that changes is taken too.
    local real, tight = Store.LIMIT, g.garage.store.bytes[1] + 12
    Store.LIMIT = tight
    for _, c in pairs(g.w.cars) do c.engine, c.body, c.burst = 0.5, 0.6, { [0] = true, [1] = true } end
    g.run(5)
    local known = 0
    for _, c in ipairs(g.garage:cars()) do if g.garage:car(c.uid).state.engine then known = known + 1 end end
    local size = g.garage.store.bytes[1]
    Store.LIMIT = real
    T.truthy(known >= 1 and known < n, "written: " .. known .. " of " .. n) T.truthy(size <= tight)
    T.equal(#g.garage:cars(), n)
    g.run(35)
    known = 0
    for _, c in ipairs(g.garage:cars()) do if g.garage:car(c.uid).state.engine then known = known + 1 end end
    T.equal(known, n, "once there is room, all of it")
    g.start() g.run(1)
    T.equal(#g.garage:cars(), n)
end)
