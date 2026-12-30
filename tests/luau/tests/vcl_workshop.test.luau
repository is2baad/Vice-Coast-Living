-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL workshop: the price of a repair, the parts paid once and kept, the work by hand, the paint and the rims paid with the last gesture,
-- the liveries, the equipment, and a game that stops at every write.
local T = require("vise_test")
local Core = require("vcl_core")
local G = require("vcl_garage")
local Pay = require("vcl_pay")
local Repair = require("vcl_repair_world")
local Shop = require("vcl_workshop")
local Hand = require("vcl_handwork")
local ShopPort = require("vcl_workshop_port")
local game = require("vcl_workshop_world")

local LIVERY = 0x805D8F10
local function no(v, text) T.truthy(not v, text) end
local function has(text, part) T.truthy(type(text) == "string" and text:find(part, 1, true), tostring(text) .. " <- " .. part) end
local function hurt(g) g.car.engine, g.car.body = 0.5, 0.75 g.run(1) end

T.test("the price: nothing wrong is nothing to pay, more damage costs more, and it is bounded", function()
    local function total(d) return Shop.estimate(d).total end
    T.equal(total({ engine = 1, body = 1, dent = 0, dirt = 0 }), 0)
    T.equal(total({ engine = 1, body = 1, dent = 0, dirt = 0.9 }), 0, "dirt is free")
    T.truthy(Shop.estimate({ dirt = 0.9 }).dirty)
    T.equal(total({}), 0, "what cannot be read is never billed")
    local last = 0
    for k = 97, 0, -1 do
        local n = total({ engine = k / 100, body = k / 100, dent = 0, dirt = 0 })
        T.truthy(n >= last and n > 0 and n % 10 == 0)
        last = n
    end
    local worst = total({ engine = -4, body = -4, dent = 50, dirt = 5, tires = { "fl", "fr", "rl", "rr" } })
    T.equal(worst, Shop.PARTS.engine.most + Shop.PARTS.body.most + 4 * Shop.PARTS.tire)
    T.truthy(worst < 5000)
    local est = Shop.estimate({ engine = 0.5, body = 0.75, tires = { "rl" } })
    T.equal(#est.lines, 3)
    local due, kinds = Shop.due(est, "e")
    T.equal(kinds, "wb") T.equal(due, est.lines[2].amount + est.lines[3].amount)
    T.equal(Shop.due(est, "ewb"), 0)
    T.equal(Shop.money(1250), "1 250 $") T.equal(Shop.money(180), "180 $") T.equal(Shop.money(1234567), "1 234 567 $")
end)

T.test("a workshop bay: the three equipments, for the car that stands on it, only in the garage of its owner", function()
    T.truthy(Shop.allowed({ repair = true }, "repair", "standard"))
    no(Shop.allowed({ repair = true }, "paint", "standard"))
    for _, what in ipairs({ "repair", "paint", "custom" }) do
        T.truthy(Shop.allowed({ workshop = true }, what, "workshop"))
        no(Shop.allowed({ workshop = true }, what, "standard"))
        no(Shop.allowed({}, what, "workshop"), "somebody else's bay")
        no(Shop.allowed(nil, what, "workshop"))
    end
    no(Shop.allowed({ workshop = true }, "places", "workshop"))
end)

T.test("a repair: the price is told, a second E pays it once, the works follow, the car is like new and the parts are used", function()
    local g = game()
    T.equal(#(g.shop:works()), 0, "nothing wrong, nothing on offer")
    hurt(g)
    local money, est = g.money, g.shop:quote_of(1)
    T.truthy(est.due > 0) T.equal(est.kinds, "eb")
    T.equal(g.titles(), "Repair the car: see the price")
    local was = g.garage.port.driving
    g.garage.port.driving = function() return 99 end g.run(1)
    T.equal(#(g.shop:works()), 0, "at the wheel of another car, no work by hand is on offer")
    g.garage.port.driving = was g.run(1)
    T.equal(g.titles(), "Repair the car: see the price")
    local text = g.press()
    has(text, "Engine " .. Shop.money(est.lines[1].amount)) has(text, "Press E again to pay " .. Shop.money(est.due))
    T.equal(g.money, money, "told, not paid")
    local ok, t = g.press()
    T.equal(ok, true) T.equal(g.money, money - est.due) T.equal(g.debits, 6, "the home, the garage, three stations, the parts")
    T.equal(g.shop:has(1), "eb")
    T.equal(t.title:sub(1, 6), "Pay " .. Shop.money(est.due):sub(1, 2))
    t.stop(0.4)                                             -- given up half way
    g.run(1)
    T.equal(g.titles(), "Repair the engine (1 / 3)")
    T.equal(g.car.engine, 0.5)
    T.equal(g.work(), 3, "the engine, the dents, the polish")
    T.equal(g.car.engine, 1) T.equal(g.car.body, 1) T.equal(g.car.dirt, 0)
    T.equal(g.money, money - est.due) T.equal(g.shop:has(1), "") T.equal(g.core:get_global("wp1"), nil)
end)

T.test("paid from the side of the car: the engine waits for him at the front, and the parts are his", function()
    local g = game()
    hurt(g)
    g.away = true
    local t = (g.shop:works())[1]
    g.go(t.stand.x + 2.6, t.stand.y)
    has(g.press(), "Press E again")
    local money, due = g.money, g.shop:quote_of(1).due
    T.equal(g.press(), Shop.NEXT.engine, "not where he stands")
    T.equal(g.money, money - due) T.equal(g.shop:has(1), "eb")
    g.run(1)
    T.equal(g.titles(), "Repair the engine (1 / 3)")
    T.truthy((g.shop:works())[1].reach <= 1.6, "from the front only")
    g.away = nil
    T.equal(g.press(), true) T.equal(g.money, money - due, "paid once")
end)

T.test("a price told does not stand for ever, nor for a car that is worse now ; a double tap is no yes", function()
    local g = game()
    hurt(g)
    local money = g.money
    local t = (g.shop:works())[1]
    no((t.begin())) no((t.begin()))
    T.equal(g.money, money, "two presses at once")
    g.run(Shop.ASKED + 1)
    has(g.press(), "Press E again")
    g.car.engine = 0.2
    has(g.press(), "Press E again")
    T.equal(g.money, money)
    T.equal(g.press(), true)
    T.truthy(g.money < money)
end)

T.test("only dirty: the work is free ; somebody in the car: not now", function()
    local g = game()
    g.car.dirt = 0.8 g.run(1)
    local money = g.money
    T.equal(g.titles(), "Clean the car (1 / 3)")
    g.car.driver = g.w.me
    has(g.press(), "Somebody is in the car")
    g.car.driver = nil
    T.equal(g.work(), 3, "the hood, then each side")
    T.equal(g.car.dirt, 0) T.equal(g.money, money)
end)

T.test("no money, a bank that does not answer, a save that fails: nothing is taken, nothing is promised", function()
    local g = game()
    hurt(g)
    g.press()
    local money = g.money
    g.fail.core = true
    has(g.press(), "could not save") T.equal(g.money, money) T.equal(g.shop:has(1), "")
    g.fail.core = nil
    g.run(3)
    g.press() g.deaf = true
    has(g.press(), "BuckMe") g.deaf = nil
    T.equal(g.money, money) T.equal(g.shop:has(1), "")
    g.money = 100
    g.press()
    has(g.press(), "Not enough") T.equal(g.money, 100)
    T.equal(g.core:get_global("wp1"), nil)
end)

T.test("the parts wait for the car: another day, another damage, and a car that is not that one", function()
    local g = game()
    hurt(g)
    g.press() T.equal(g.press(), true)
    local money = g.money
    g.start() g.run(8, false, 0.1)                          -- the game was closed: the car is made again, whole
    T.equal(g.shop:has(1), "eb") T.equal(g.money, money)
    for _, c in pairs(g.w.cars) do g.car = c end
    local s = g.spot
    g.go(s.x + 2.5, s.y)
    g.car.engine = 0.3 g.run(1)
    T.equal(g.shop:quote_of(1).due, 0, "a kind paid is paid whole")
    T.equal(g.press(), true)
    g.work()
    T.equal(g.shop:has(1), "") T.equal(g.money, money)
    -- The number of a car let go, given to another one.
    local r = Shop.parse("1;123;eb;;0;0")
    T.equal(Shop.text_of(r), "1;123;eb;;0;0")
    assert(g.core:set_global("wp1", "1;123;eb;;0;0")) assert(g.core:set_global("wp7", "1;123;b;;0;0"))
    T.equal(g.shop:has(1), "")
    g.start(true) g.run(2)
    T.equal(g.core:get_global("wp1"), nil) T.equal(g.core:get_global("wp7"), nil)
end)

T.test("the game stops at each write of the payment of the parts: paid and his, or neither ; never twice", function()
    local kept, lost = 0, 0
    for n = 1, 12 do
        local g = game()
        hurt(g)
        g.press()
        local money, due, seen, cut = g.money, g.shop:quote_of(1).due, 0, nil
        g.tap = function() seen = seen + 1 if seen == n then cut = g.snapshot() end end
        T.equal(g.press(), true)
        g.tap = nil
        if not cut then T.truthy(n > 4, "moments: " .. n) break end
        g.blocks, g.money = cut.blocks, cut.money
        g.deaf = true g.start(true) g.run(2)
        if g.core:get_global(Pay.KEY) then T.equal(#(g.shop:works()), 0, "a bill is not settled: nothing is sold before it is known") end
        g.deaf = false
        g.run(Core.SETTLE + 4, false, 0.2)
        local paid = g.money < money
        T.equal(g.money, paid and money - due or money)
        T.equal(g.shop:has(1), paid and "eb" or "", "moment " .. n)
        if paid then kept = kept + 1 else lost = lost + 1 end
        -- And he can go on from there, to the end, for one price.
        if not paid then g.press() end
        T.equal(g.press(), true)
        T.equal(g.money, money - due)
    end
    T.truthy(kept >= 2 and lost >= 1, kept .. " " .. lost)
end)

T.test("the end of the work, cut at each write: the car is whole or the parts are still his", function()
    for n = 1, 6 do
        local g = game()
        hurt(g)
        g.press() T.equal(g.press(), true)
        local money, seen, cut = g.money, 0, nil
        g.tap = function() seen = seen + 1 if seen == n then cut = g.snapshot() cut.engine = g.car.engine end end
        g.work()
        g.tap = nil
        if not cut then T.truthy(n > 1) break end
        g.load(cut) g.run(3)
        T.equal(g.money, money)
        T.truthy(cut.engine == 1 or g.shop:has(1) == "eb")
    end
end)

T.test("the hood is opened for the work and shut after it ; each flat tire is a work at its wheel ; the crashing call never", function()
    local g = game()
    local F, open = g.w.F, false
    F["VEHICLE::_DOES_VEHICLE_HAVE_DOOR"] = function(_, i) return i == 4 end
    F["VEHICLE::SET_VEHICLE_DOOR_OPEN"] = function(_, i) T.equal(i, 4) open = true end
    F["VEHICLE::SET_VEHICLE_DOOR_SHUT"] = function(_, i) T.equal(i, 4) open = false end
    F["VEHICLE::IS_VEHICLE_TYRE_BURST"] = function(_, i) return i == 0 or i == 5 end
    g.car.engine = 0.5 g.run(1)
    local est = g.shop:quote_of(1)
    T.equal(est.lines[2].amount, 2 * Shop.PARTS.tire) T.equal(est.kinds, "ew")
    g.press()
    local ok, t = g.press() T.equal(ok, true) T.truthy(open)
    t.stop(0.5) no(open, "shut when he leaves it")
    ok, t = g.press() T.truthy(open) g.shop:unload() no(open, "shut when the script stops")
    t.finish()
    g.run(1) T.equal(g.titles(), "Change the tire (2 / 3)")
    local a = (g.shop:works())[1]
    a.finish() g.run(1)
    local b = (g.shop:works())[1]
    T.truthy(math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) > 2.5, "one front left, one rear right")
    b.finish() g.run(1)
    T.equal(g.car.engine, 1)
    T.equal(g.w.calls["VEHICLE::IS_VEHICLE_WHEEL_DESTROYED"], nil)
    for name in pairs(g.w.calls) do no(name:find("SET_VEHICLE_%a+_HEALTH"), name) end
end)

T.test("a motorcycle is not asked about its tires, a car without a hood is not opened, and both can be switched off", function()
    local g = game()
    local F = g.w.F
    F["VEHICLE::IS_VEHICLE_TYRE_BURST"] = function() return true end
    F["VEHICLE::_DOES_VEHICLE_HAVE_DOOR"] = function() return false end
    F["VEHICLE::_GET_VEHICLE_WHEEL_COUNT"] = function() return 2 end
    local asked = g.w.calls["VEHICLE::IS_VEHICLE_TYRE_BURST"]      -- while it had four wheels
    T.equal(g.shop.port.damage(g.car.handle).tires, nil) T.equal(g.w.calls["VEHICLE::IS_VEHICLE_TYRE_BURST"], asked)
    no(g.shop.port.hood(g.car.handle, true)) T.equal(g.w.calls["VEHICLE::SET_VEHICLE_DOOR_OPEN"], nil)
    F["VEHICLE::_GET_VEHICLE_WHEEL_COUNT"] = function() return 4 end
    F["VEHICLE::_DOES_VEHICLE_HAVE_DOOR"] = function() return true end
    ShopPort.SEEN.tires, ShopPort.SEEN.hood = false, false
    local d, hood = g.shop.port.damage(g.car.handle), g.shop.port.hood(g.car.handle, true)
    ShopPort.SEEN.tires, ShopPort.SEEN.hood = true, true
    T.equal(d.tires, nil) no(hood) T.equal(g.w.calls["VEHICLE::SET_VEHICLE_DOOR_OPEN"], nil)
    T.equal(#g.shop.port.damage(g.car.handle).tires, 4)
end)

T.test("he stands beside the car, facing it, on a side with room", function()
    local g = game()
    local gp, s = g.port, g.spot
    local x, y, _, h = gp.pos(g.car.handle)
    local w, l = gp.size(g.car.handle)
    for _, side in ipairs({ "left", "right", "front", "rear", "fl", "fr", "rl", "rr" }) do
        local at = g.shop:_place(g.car.handle, { side })
        local along, across = gp.within({ x = x, y = y, h = h }, at.stand.x, at.stand.y)
        T.truthy(along > l / 2 + 0.4 or across > w / 2 + 0.4, side .. ": out of the car")
        local fx, fy = -math.sin(at.stand.h), math.cos(at.stand.h)
        T.near((at.x - at.stand.x) * fx + (at.y - at.stand.y) * fy, Shop.OUT, 1e-6, side .. ": faces it")
    end
    local free = g.shop:_place(g.car.handle, { "left", "right" })
    g.walls = { { free.stand.x - 0.3, free.stand.y - 0.3, free.stand.x + 0.3, free.stand.y + 0.3 } }
    local other = g.shop:_place(g.car.handle, { "left", "right" })
    T.truthy(other and math.abs(other.x - free.x) + math.abs(other.y - free.y) > 0.3)
    -- A car on the next place, 0.5 m from this one: he is not sent between the two, nor when only one wheel is on that side.
    g.walls = {}
    local first = g.shop:_place(g.car.handle, { "left", "right" })
    local out = { x = first.stand.x - first.x, y = first.stand.y - first.y }
    local me = g.car
    local beside = g.w.spawn("0xBF0A70C52349C98F", me.x + out.x / Shop.OUT * 2.6, me.y + out.y / Shop.OUT * 2.6, me.z, me.h)
    local second = g.shop:_place(g.car.handle, { "left", "right" })
    T.truthy(second and second.side ~= first.side, "the other side")
    for _, wheel in ipairs({ "fl", "rl", "fr", "rr" }) do
        local it = g.shop:_place(g.car.handle, { wheel })
        T.equal(it ~= nil, (wheel:sub(2) == "l") ~= (first.side == "left"), wheel)
    end
    g.w.cars[beside.handle] = nil
    -- The nose against a wall: he is not sent behind it.
    local front = g.shop:_place(g.car.handle, { "front" })
    g.walls = { { front.x - 0.12, front.y - 0.12, front.x + 0.12, front.y + 0.12 } }
    T.equal(g.shop:_place(g.car.handle, { "front" }), nil, "a wall between the car and the place")
    g.walls = { { s.x - 20, s.y - 20, s.x + 20, s.y + 20 } }
    T.equal(g.shop:_place(g.car.handle, { "left", "right", "front", "rear" }), nil)
    g.car.dirt = 0.9 g.shop.at = {} g.run(1)
    T.equal(g.titles(), "Clean the car", "no room: the work is not kept from him")
end)

local function palette(g, coat)
    for _ = 1, 40 do
        local list, why = g.shop:colors(1, coat)
        if list then return list end
        T.equal(why, "wait")
        g.run(0.05)
    end
    error("never read")
end

T.test("the colors: 24 to 32 names, each once, read a few at a time, each paint under one name", function()
    local names = {}
    T.truthy(#ShopPort.COLORS >= 24 and #ShopPort.COLORS <= 32)
    for _, c in ipairs(ShopPort.COLORS) do no(names[c[1]], c[1]) names[c[1]] = true T.truthy(#c[1] <= 12) end
    local g = game()
    local F, asked, most = g.w.F, 0, 0
    local rgb = F["VEHICLE::_GET_PURCHASABLE_PAINT_RGB"]
    F["VEHICLE::_GET_PURCHASABLE_PAINT_RGB"] = function(...) asked = asked + 1 return rgb(...) end
    local list, why = g.shop:colors(1, 1)
    T.equal(list, nil) T.equal(why, "wait") T.truthy(asked <= ShopPort.BATCH)
    list = palette(g, 1)
    T.truthy(#list >= 5, #list)
    local parts = {}
    for _, k in ipairs(list) do T.truthy(names[k.name]) no(parts[k.part]) parts[k.part] = true T.equal(g.port.slot(k.part), g.port.coat(1)) end
    T.equal(g.shop:colors(1, 1), list, "read once")
end)

T.test("paint: free to look at, paid with the last pass, in the record ; left before the end it costs nothing", function()
    local g = game()
    local money, own = g.money, g.car.slots[g.port.coat(1)]
    T.equal(select(2, g.shop:start(1)), "pick")
    local list = palette(g, 1)
    local pick = list[1].part ~= own and list[1].part or list[2].part
    T.truthy(g.garage:preview(1, 1, pick))
    T.equal(select(2, g.shop:start(1)), "wait")
    g.run(1)
    T.equal(g.shop:start(1), true) g.run(1)
    T.equal(g.titles(), "Paint the car (1 / 3)")
    T.equal((g.shop:works())[1].steps[1].tool, Shop.SPRAY)
    local ok, t = g.press() T.equal(ok, true) t.finish()
    T.equal(g.said[#g.said], Shop.NEXT.front, "he is told where the next pass is")
    g.run(1) T.equal(g.titles(), "Paint the car (2 / 3)")
    T.equal(g.money, money)
    g.go(g.spot.x + 40, g.spot.y) g.run(1)                  -- he walks away
    T.equal(g.car.slots[g.port.coat(1)], own) T.equal(g.money, money) T.equal(g.said[#g.said], Shop.SAY.undone)
    g.go(g.spot.x + 2.5, g.spot.y) g.run(2)
    T.truthy(g.garage:preview(1, 1, pick)) g.run(1)
    T.equal(g.shop:start(1), true)
    T.equal(g.work(), 3)
    T.equal(g.money, money - G.PRICE.respray) T.equal(g.car.slots[g.port.coat(1)], pick) T.equal(g.said[#g.said], Shop.SAY.new_look)
    local there = false
    for _, i in ipairs(G.unpack(g.garage:car(1).items)) do there = there or i == pick end
    T.truthy(there)
    T.equal(g.garage.session, nil) T.equal(g.shop.spray, nil)
end)

T.test("rims and paint together: one more gesture at a wheel, one price ; no money: told before the work", function()
    local g = game()
    local list = palette(g, 2)
    T.truthy(g.garage:preview(1, 2, list[1].part)) T.truthy(g.garage:preview_rim(1, 0x98B83C7D))
    g.run(1.5)
    local money = g.money
    g.money = 200
    T.equal(select(2, g.shop:start(1)), "insufficient")
    T.truthy(g.garage.session, "the preview stays")
    g.money = money
    T.equal(g.shop:start(1), true)
    T.equal(g.work(), 4)
    T.equal(g.money, money - G.PRICE.respray)
    T.equal(g.car.slots[0x5FBD8E4D], 0x98B83C7D)
end)

T.test("the payment of a look is cut at each write: paid and in the record, or neither", function()
    local kept = 0
    for n = 1, 9 do
        local g = game()
        local list, slot = palette(g, 1), g.port.coat(1)
        local own, money = g.car.slots[slot], g.money
        local pick = list[1].part ~= own and list[1].part or list[2].part
        g.garage:preview(1, 1, pick) g.run(1)
        T.equal(g.shop:start(1), true)
        local seen, cut, notes = 0, nil, nil
        g.tap = function() seen = seen + 1 if seen == n then cut, notes = g.snapshot(), table.clone(g.notes) end end
        g.work() g.tap = nil
        if not cut then T.truthy(n > 4) break end
        g.blocks, g.money, g.notes = cut.blocks, cut.money, notes
        g.start(true) g.run(Core.SETTLE + 14, false, 0.2)
        local paid, wears = g.money < money, nil
        T.equal(g.money, paid and money - G.PRICE.respray or money)
        for _, i in ipairs(G.unpack(g.garage:car(1).items)) do if g.port.slot(i) == slot then wears = i end end
        T.equal(wears, paid and pick or own, "moment " .. n)
        if paid then kept = kept + 1 end
    end
    T.truthy(kept >= 2)
end)

T.test("a coat that takes the livery off is undone and told, whoever put it on ; nothing is paid", function()
    local g = game()
    local list = palette(g, 1)
    local own, money = g.car.slots[g.port.coat(1)], g.money
    local pick = list[1].part ~= own and list[1].part or list[2].part
    g.w.pushes = { [pick] = LIVERY }
    T.truthy(g.garage:preview(1, 1, pick))
    T.equal(g.car.slots[LIVERY], nil)
    g.run(3)
    T.equal(g.said[#g.said], Shop.SAY.livery)
    T.equal(g.car.slots[LIVERY], 0x50000001) T.equal(g.car.slots[g.port.coat(1)], own) T.equal(g.money, money)
    T.equal(g.garage.session, nil)
    g.w.pushes = { [pick] = 0xAAAA0003 }                    -- another part
    T.truthy(g.garage:preview(1, 1, pick)) g.run(3)
    T.equal(g.said[#g.said], Shop.SAY.lost) T.equal(g.car.slots[0xAAAA0003], 0x40000001)
end)

T.test("nothing without its station, away from the car, or before the save is read", function()
    local g = game({ bare = true })
    hurt(g)
    T.equal(#(g.shop:works()), 0)
    T.equal(select(2, g.shop:quote_of(1)), "station") T.equal(select(2, g.shop:colors(1, 1)), "station") T.equal(select(2, g.shop:quote_of(9)), "none")
    assert(g.garage:buy("belville", "repair")) g.run(1)
    T.equal(#(g.shop:works()), 1)
    g.go(g.spot.x + 12, g.spot.y) g.run(1)
    T.equal(#(g.shop:works()), 0)
    g.gen = 2 g.shop:tick(0.05) g.core:sync(0.05) g.shop:tick(0.05)
    T.equal(select(2, g.shop:buy(1, 9999)), "not_ready")
end)

local function objects()
    local w = { list = {}, n = 0, made = 0, valid = function() return true end }
    function w.request(m, x, y, z) w.n = w.n + 1 w.made = w.made + 1 w.list["o" .. w.n] = { m = m, x = x, y = y, z = z } return true end
    function w.find(m, x, y, z, r) for e, o in pairs(w.list) do if o.m == m and math.abs(o.x - x) + math.abs(o.y - y) < r then return e end end end
    function w.exists(e) return w.list[e] ~= nil end
    function w.delete(e) w.list[e] = nil end
    function w.place(e, x, y, z, h) local o = w.list[e] o.x, o.y, o.z, o.h = x, y, z, h end
    function w.freeze() end
    function w.solid(e, on) w.list[e].solid = on end
    function w.count() local n = 0 for _ in pairs(w.list) do n = n + 1 end return n end
    return w
end
T.test("the equipment of a driveway: three pieces in a free strip, never in a place, gone when he leaves ; it answers with the price and the page", function()
    local props = objects()
    local g = game({ props = props })
    g.run(3)
    T.equal(props.count(), 3)
    for _, o in pairs(props.list) do
        T.equal(o.solid, false)
        for _, s in ipairs((G.places_of or G.places)().belville.spots) do
            local along, across = g.port.within(s, o.x, o.y)
            T.truthy(along > 3.1 or across > 1.3 + 0.3, "not in a place")
        end
    end
    local at = {}
    for _, q in ipairs(g.kit.set.list) do at[q.what] = q end
    g.go(at.paint.x, at.paint.y) T.equal(g.press("Paint a car"), Shop.SAY.pages) T.equal(g.opened, "paint1")
    g.go(at.repair.x, at.repair.y) T.equal(g.press("Repair parts"), Shop.SAY.nothing)
    hurt(g)
    local money = g.money
    has(g.press("Repair parts"), "Press E again") T.equal(g.press("Repair parts"), Shop.SAY.kept)
    T.truthy(g.money < money) T.equal(g.shop:has(1), "eb")
    g.go(g.spot.x + 90, g.spot.y) g.run(2) T.equal(props.count(), 0)
    g.go(g.spot.x + 2.5, g.spot.y) g.run(3) T.equal(props.count(), 3)
    g.shop:unload() T.equal(props.count(), 0)
end)
T.test("no free strip: no piece, and the works are still offered at the car ; a parking tells where its own equipment is", function()
    local props = objects()
    local g = game({ props = props })
    g.kit:clear() g.kit.none = {}
    g.walls = { { g.spot.x - 9, g.spot.y - 9, g.spot.x + 9, g.spot.y + 9 } }
    g.run(40, false, 0.25)
    T.equal(props.count(), 0)
    hurt(g) T.equal(#(g.shop:works()), 1)
    g.garage.list.belville.kit = { repair = { x = g.w.player.x, y = g.w.player.y, z = 12.3 }, paint = { x = g.w.player.x + 30, y = 0, z = 12 } }
    g.run(1)
    T.equal(#g.kit:near(g.w.player.x, g.w.player.y, 13), 1)
    has(g.press("Repair parts"), "Press E again")
end)

T.test("each work is done with the hands, tool and movement, up to its end", function()
    local all = {}
    for name, work in pairs(Shop.WORK) do all[name] = work end
    for name, work in pairs(Shop.AT_HOOD) do all[name .. " at the hood"] = work end
    for name, work in pairs(all) do
        T.truthy(#work.title <= 24 and work.seconds <= 20, name)
        local w = Repair.world(work, work.seconds)
        T.truthy(w.hand_:active(), name)
        local move = nil
        for _ = 1, 120 do
            local j = w.hand_.job
            if not j then break end
            move = Repair.MOVES[j.step.act]
            w.run(1, move)
            if w.finished > 0 then break end
        end
        T.equal(w.finished, 1, name)
        -- The poses in their order ; our tool in his hand, but where the game brings its own.
        local tools, n = {}, 0
        for _, k in ipairs(work) do
            local way = Hand.ANIMS[k.anim][1]
            while n < #w.poses and w.poses[n + 1] ~= way.name do n += 1 end
            T.truthy(n < #w.poses, name .. ": " .. way.name)
            if not way.own then tools[#tools + 1] = k.tool end
        end
        T.equal(table.concat(w.tools, " "), table.concat(tools, " "), name)
    end
end)

T.test("a pose for a car that the game refuses: the clip of the homes takes over, with our tool", function()
    for name, work in pairs({ engine = Shop.WORK.engine, hood = Shop.AT_HOOD.polish, rims = Shop.WORK.rims }) do
        local w = Repair.world({ { act = "turn", tool = "prop_am_tool_wrench_01a", anim = "wrench_low", part = 0.1 }, table.unpack(work) }, 10)
        local start = w.hand_.port.start
        w.hand_.port.start = function(way, clip, h) if way.scenario then return false end return start(way, clip, h) end
        for _ = 1, 120 do
            local j = w.hand_.job
            if not j then break end
            w.run(1, Repair.MOVES[j.step.act])
            if w.finished > 0 then break end
        end
        T.equal(w.finished, 1, name) T.equal(w.tools[#w.tools], work[#work].tool, name)
    end
end)

T.test("the works fit the side he stands on: bent over the hood only at the hood", function()
    for _, name in ipairs({ "body", "polish", "clean" }) do
        for _, k in ipairs(Shop.work(name, "front")) do T.equal(k.anim, "car_hood", name) end
        for _, side in ipairs({ "left", "right", "rear" }) do
            for _, k in ipairs(Shop.work(name, side)) do T.truthy(k.anim ~= "car_hood", name .. side) end
        end
    end
    T.equal(Shop.work("wheel", "fl"), Shop.WORK.wheel) T.equal(Shop.work("body", nil), Shop.WORK.body)
    local g = game()
    g.car.dirt = 0.9 g.run(1)
    T.equal((g.shop:works())[1].steps, Shop.AT_HOOD.clean, "free room before the car")
end)

T.test("the pages: the parts are ordered there, the paint is done by hand ; a no takes nothing", function()
    local g = game()
    local w = { yes = false }
    local UI = { info = function(l, v) return { label = l, value = v } end, action = function(l, f) return { label = l, fn = f } end, submenu = function(l, m) return { label = l, menu = m } end,
        confirm = function(t, b, f) w.asked = t .. " " .. b f(w.yes) end, notify = function(s) w.said = s end }
    local c = { UI = UI, tag = function(r) return r end, lazy = function(_, _, fill) return { rows = fill() } end, money = Shop.money, balance = function() return g.money end,
        done = function(s) w.said = s end, workshop = g.shop }
    local function find(rows, ...)
        local r = nil
        for _, start in ipairs({ ... }) do
            r = nil
            for _, k in ipairs(rows) do if not r and k.label:sub(1, #start) == start then r = k end end
            T.truthy(r, start)
            rows = r.menu and r.menu.rows or {}
        end
        return r
    end
    find(g.shop:page(c, 1), "Nothing to repair")
    find(g.shop:page(c, 99), "Repair")
    hurt(g)
    local money, due = g.money, g.shop:quote_of(1).due
    find(g.shop:page(c, 1), "Order the parts").fn()
    has(w.asked, Shop.money(due)) T.equal(g.money, money, "he said no")
    w.yes = true
    find(g.shop:page(c, 1), "Order the parts").fn()
    T.equal(g.money, money - due) T.equal(w.said, Shop.SAY.kept)
    find(g.shop:page(c, 1), "Parts paid")
    g.run(1) g.work()
    -- The page of the garages, with the workshop.
    money = g.money
    local pages = function() return require("vcl_garage_pages").rows(c, g.garage) end
    for _ = 1, 40 do if g.shop:colors(1, 1) then break end g.run(0.05) end
    local place = g.garage:places()
    local name
    for _, p in ipairs(place) do if p.own then name = p.name end end
    find(pages(), name, "Place 1", "Paint", "Main color", "Red").fn()
    g.run(2)
    find(pages(), name, "Place 1", "Paint", "Keep it").fn()
    has(w.asked, "last gesture") has(w.said, "press E at the car") T.equal(g.money, money)
    g.run(1) g.work()
    T.equal(g.money, money - G.PRICE.respray)
end)

-- Seen in game on 29 Dec 2026: the side menu fills a page once, and asked for the colors once: 24 paints out of hundreds were read, for ever.
T.test("the page of a car asked once is enough: the colors are read behind it", function()
    local g = game()
    g.shop:warm(1)
    local reads = 0
    local real = g.shop.port.colors
    g.shop.port.colors = function(...) reads = reads + 1 return real(...) end
    for _ = 1, 60 do g.run(0.05) end
    T.truthy(reads > 0, "nobody asked again, the tick did")
    T.equal(next(g.shop.reading or {}), nil, "and it is over")
    local n = reads
    for coat = 1, 2 do T.truthy(g.shop:colors(1, coat), "coat " .. coat) end
    for _ = 1, 10 do g.run(0.05) end
    T.equal(reads, n + 2, "read once")
    g.shop:warm(99)
    for _ = 1, 5 do g.run(0.05) end
    T.equal(next(g.shop.reading or {}), nil, "no such car: nothing goes on")
end)

T.test("the texts are plain and short enough for a line", function()
    for code, text in pairs(Shop.SAY) do T.truthy(#text <= 110 and not text:find("[^%g ]"), code) end
    local g = game()
    for _, code in ipairs({ "station", "away", "wreck", "people", "insufficient", "save_full", "not_ready", "pick" }) do T.truthy(#Shop.say(code) > 5 and Shop.say(code) ~= Pay.say("?"), code) end
end)

T.test("the wash goes round the car: cleaner after each side, a side at a wall left out, given up half way it is taken up again", function()
    local g = game()
    g.car.dirt = 0.9 g.run(1)
    local seen = {}
    for n = 1, 3 do
        local ok, t = g.press()
        T.equal(ok, true)
        seen[n] = t.key:match("%a+$")
        if n == 2 then t.stop(0.5) g.run(1) T.truthy(g.titles():find("(2 / 3)", 1, true), g.titles()) ok, t = g.press() end
        t.finish()
        if n < 3 then T.truthy(g.car.dirt < 0.9 and g.car.dirt > Shop.DIRT, "dirt left: " .. g.car.dirt) end
    end
    g.run(1)
    T.equal(table.concat(seen, " "), "clean washleft washright") T.equal(g.car.dirt, 0)
    -- A wall on its right.
    g = game()
    g.walls = {}
    for _ = 1, 2 do                                          -- (it may stand at two points of a side)
        local r = g.shop:_place(g.car.handle, { "right" }).stand
        g.walls[#g.walls + 1] = { r.x - 0.2, r.y - 0.2, r.x + 0.2, r.y + 0.2 }
    end
    g.shop.at = {}
    g.car.dirt = 0.9 g.run(1)
    T.equal(g.titles(), "Clean the car (1 / 2)") T.equal(g.work(), 2) T.equal(g.car.dirt, 0)
end)

T.test("the jack at a wheel, the bucket at the wash: on the floor beside him, for the time of the work, and never left behind", function()
    local objs, made = {}, 0
    local props = { valid = function() return true end, exists = function(e) return objs[e] ~= nil end, freeze = function() end, where = function(e) local o = objs[e] if o then return o.x, o.y, o.z end end,
        request = function(m, x, y, z) made = made + 1 objs[made] = { m = m, x = x, y = y, z = z } return true end, delete = function(e) objs[e] = nil end,
        place = function(e, x, y, z, h) local o = objs[e] o.x, o.y, o.z, o.h = x, y, z, h end,
        find = function(m, x, y, z, r) for e, o in pairs(objs) do if o.m == m and (o.x - x) ^ 2 + (o.y - y) ^ 2 < r * r then return e end end end }
    local function find(model) for _, o in pairs(objs) do if o.m == model then return o end end end
    local g = game({ props = props })
    g.run(3)
    g.car.dirt = 0.9 g.run(1)
    no(find(Shop.AID.wash[1]))
    local ok, t = g.press() T.equal(ok, true) g.run(1)
    local b = find("prop_am_bucket_02a")
    T.truthy(b, "there") T.near(b.z, g.spot.z, 0.01, "on the floor")
    local d = math.sqrt((b.x - t.stand.x) ^ 2 + (b.y - t.stand.y) ^ 2)
    T.truthy(d > 0.45 and d < 1.2, "beside him, not in him: " .. d)
    t.stop(0.3) g.run(1.5) no(find("prop_am_bucket_02a"), "given up: gone")
    ok, t = g.press() g.run(1) t.finish() g.run(1.5) no(find("prop_am_bucket_02a"), "done: gone")
    ok, t = g.press() g.run(1) T.truthy(find("prop_am_bucket_02a"))
    g.shop:unload() no(find("prop_am_bucket_02a"), "the script stops: gone")
    -- For each wheel: toward the middle of the car, outside of him.
    local car = { place = "belville", spot = 1 }
    for _, w in ipairs({ "fl", "fr", "rl", "rr" }) do
        local at = g.shop:_place(g.car.handle, { w })
        g.shop:_aid(car, at, Shop.AID.wheel) g.run(0.5)
        local j = find("prop_am_car_jack_02a")
        T.truthy(j, w)
        local x, y = g.port.pos(g.car.handle)
        T.truthy((j.x - x) ^ 2 + (j.y - y) ^ 2 < (at.stand.x - x) ^ 2 + (at.stand.y - y) ^ 2, w)
        T.truthy((j.x - at.stand.x) ^ 2 + (j.y - at.stand.y) ^ 2 > 0.7 ^ 2, w .. ": room for him")
        g.shop:_aid(nil) g.run(1.5) no(find("prop_am_car_jack_02a"), w)
    end
end)
