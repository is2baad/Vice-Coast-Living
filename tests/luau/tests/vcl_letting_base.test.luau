-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The ground the rental life stands on: rules, bills, the store of the homes, the value of works. Simulated bank and save.
local T = require("vise_test")
local Core = require("vcl_core")
local Rentals = require("vcl_rentals")
local Rules = require("vcl_rules")
local Pay = require("vcl_pay")
local Store = require("vcl_home_store")
local Value = require("vcl_value")

local catalog = { { id = "a", name = "Apartment A", price = 200000, entry = { x = 0, y = 0, z = 0 } },
    { id = "b", name = "House B", price = 100000, entry = { x = 50, y = 0, z = 0 } } }

local function world(money)
    local w = { money = money or 1000000, gen = 0, text = nil, blocks = {}, asked = 0, answer = nil, saves = true, logs = {} }
    w.bank = { balance = function() return w.money end, room = function() return 1e9 end,
        debit = function(n)
            w.asked += 1
            if w.answer then return w.answer end
            if w.money < n then return 0 end
            w.money -= n
            if w.crash then error("the game stops here") end
            return n
        end,
        credit = function(n) w.money += n return n end }
    w.store = { load = function() return w.gen, w.text, nil end, save = function(_, t) if not w.saves then return false end w.text = t return true end }
    local function slot(name)
        return { load = function() return w.gen, w.blocks[name], nil end,
            save = function(_, t) if not w.saves then return false end w.blocks[name] = t return true end }
    end
    function w.start()
        local log = function(t) table.insert(w.logs, t) end
        local c = Core.new({ catalog = catalog, store = w.store, bank = w.bank, log = log })
        c:sync()
        local s = Store.new({ slots = { slot("A"), slot("B") }, core = c, log = log })
        s:tick(0)
        local v = Value.new({ core = c, store = s, state = function(id) return w.state and w.state[id] end, log = log })
        c.valuer = function(id, usual, paid) return v:resale(id, usual, paid) end
        c.spent_on = function(id) return v:works(id).spent end
        local p = Pay.new({ core = c, log = log })
        p:tick()
        return c, s, v, p, Rules.new({ core = c, log = log })
    end
    return w
end
local function own(c, id)
    T.truthy(c:buy(id))
    for _ = 1, 4 do c:sync() end
    T.truthy(c:owns(id))
end

T.test("rules: a mode, switches of one's own, the old incidents switch, kept with the save", function()
    local w = world()
    local c, _, _, _, r = w.start()
    T.equal(r:mode().id, "standard")
    T.equal(r:bill(100), 100)
    T.truthy(r:on("incidents") and r:on("hostile"))
    T.truthy(r:set_mode("creative"))
    T.equal(r:bill(100), 0)
    T.equal(r:on("incidents"), false)
    T.equal(r:value("conflict"), 0)
    T.truthy(r:set_mode("hard"))
    T.equal(r:bill(100), 130)
    T.truthy(r:set("hostile", false))
    T.equal(r:value("conflict"), 1)
    T.truthy(r:set("unpaid", false))
    T.equal(r:value("late"), 0)
    local _, _, _, _, again = w.start()
    T.equal(again:mode().id, "hard")
    T.equal(again:on("hostile"), false)
    T.truthy(again:on("incidents"))
    T.truthy(c:set_global("rules", nil) and c:set_global("incoff", "1"))
    T.equal(r:on("incidents"), false)                   -- a save from before the modes
    T.truthy(r:set("incidents", true))
    T.truthy(r:on("incidents"))
    T.equal(c:get_global("incoff"), nil)
end)

T.test("a bill is taken once, and refused without money, without an answer or without a save", function()
    local w = world(500)
    w.money = 300000
    local c, _, _, p = w.start()
    own(c, "a")
    w.money = 500
    T.truthy(p:take("fix", "a", 35, "tap"))
    T.equal(w.money, 465)
    T.equal(c:get_global("bill"), nil)
    T.equal(select(2, p:take("fix", "a", 9999)), "insufficient")
    T.equal(select(2, p:take("fix", "a", -1)), "bad_bill")
    T.truthy(p:take("fix", "a", 0))
    w.answer = -1
    T.equal(select(2, p:take("fix", "a", 10)), "bank_busy")
    w.answer = nil
    local asked = w.asked
    w.saves = false
    T.equal(select(2, p:take("fix", "a", 10)), "save_failed")
    T.equal(w.asked, asked)                             -- the bank is not asked when the intent is not on disk
    T.equal(w.money, 465)
end)

T.test("a bill cut by a crash is settled by the balance, or by the player, never asked twice", function()
    for _, case in ipairs({ { taken = true, money = 965 }, { taken = false, money = 1000 }, { taken = nil, money = 970 } }) do
        local w = world(300000)
        local c, _, _, _ = w.start()
        own(c, "a")
        T.truthy(c:set_global("bill", "1;fix;a;tap#4;35;1000"))
        w.money = case.money
        local c2 = Core.new({ catalog = catalog, store = w.store, bank = w.bank })
        c2:sync()
        local p2, told = Pay.new({ core = c2 }), {}
        p2:owner("fix", function(b, taken) table.insert(told, { b.memo, taken }) end)
        local asked = w.asked
        p2:tick()
        p2:tick()
        if case.taken == nil then
            T.equal(#told, 0)
            T.equal(p2:to_verify().amount, 35)
            T.equal(select(2, p2:take("fix", "a", 10)), "verify_first")
            T.truthy(p2:resolve(true))
            T.equal(told[1][2], true)
        else
            T.equal(#told, 1)
            T.equal(told[1][1], "tap#4")
            T.equal(told[1][2], case.taken)
        end
        T.equal(w.asked, asked)
        T.equal(w.money, case.money)
        T.equal(c2:get_global("bill"), nil)
    end
end)

T.test("the store keeps values, survives a damaged slot, and gives way when a home is sold", function()
    local w = world()
    local c, s = w.start()
    own(c, "a")
    own(c, "b")
    T.truthy(s:set("a", "ten", "x=1", true))
    T.truthy(s:set("b", "ten", "x=2", true))
    T.equal(s:set("a", "Bad key", "x"), false)
    T.equal(s:set("z", "ten", "x"), false)
    local _, s2 = w.start()
    T.equal(s2:get("a", "ten"), "x=1")
    T.equal(s2:get("b", "ten"), "x=2")
    -- the newest slot is damaged: the one before is read
    local newest = s.slot == 1 and "A" or "B"
    w.blocks[newest] = string.gsub(w.blocks[newest], "x=2", "x=9")
    local _, s3 = w.start()
    T.equal(s3:get("a", "ten"), "x=1")
    T.equal(s3:get("b", "ten"), nil)
    -- a value written a moment later is written by itself
    T.truthy(s3:set("a", "cond", "p=90"))
    s3:tick(6)
    s3:tick(1)
    local _, s4 = w.start()
    T.equal(s4:get("a", "cond"), "p=90")
    -- a refused write leaves what was there
    w.saves = false
    T.equal(s4:set("a", "ten", "x=7", true), false)
    T.equal(s4:get("a", "ten"), "x=1")
end)

T.test("a full store leaves out histories first, then refuses", function()
    local w = world()
    local c, s = w.start()
    own(c, "a")
    for i = 1, 5 do T.truthy(s:set("a", "k" .. i, string.rep("x", 600))) end
    T.truthy(s:set("a", "hist", string.rep("h", 690)))
    T.truthy(s:set("a", "hold", string.rep("h", 690)))
    T.truthy(s:flush())
    local _, s2 = w.start()
    T.equal(#s2:get("a", "k5"), 600)
    T.equal(s2:get("a", "hist") == nil or s2:get("a", "hold") == nil, true)
    T.truthy(s2:set("a", "k6", string.rep("x", 600)))
    T.equal(select(2, s2:set("a", "k7", string.rep("x", 700), true)), "too_large")
    T.equal(s2:get("a", "k7"), nil)
end)

T.test("another save of the player: the store follows it", function()
    local w = world()
    local c, s = w.start()
    own(c, "a")
    T.truthy(s:set("a", "ten", "x=1", true))
    w.gen, w.text, w.blocks = 1, nil, {}
    c:sync()
    T.equal(s:get("a", "ten"), nil)
    s:tick(1)
    T.equal(s:get("a", "ten"), nil)
    T.equal(s.gen, 1)
end)

T.test("works raise rent and resale, once per part, and never make money by themselves", function()
    local w = world()
    local c, _, v = w.start()
    own(c, "a")
    local before = c:resale_price("a")
    T.equal(before, 160000)
    T.equal(v:rent("a"), 2000)
    local start = w.money
    local gain = v:add("a", { walls = 5000 })
    T.equal(gain, 3000)
    T.equal(c:resale_price("a"), 162400)
    T.truthy(v:rent("a") > 2000)
    T.equal(v:add("a", { walls = 5000 }), 0)            -- the same walls again: spent, not gained
    T.equal(v:works("a").spent, 10000)
    local rent = v:rent("a")
    v:add("a", { room = 2000000 })
    T.truthy(v:rent("a") < rent * 1.6)                  -- however much is spent
    T.truthy(c:resale_price("a") < 160000 + 2010000)
    T.truthy(c:resale_price("a") <= 200000 * 1.0 + 1)
    T.equal(w.money, start)
    for _, spent in ipairs({ 100, 5000, 20000, 60000, 500000 }) do
        T.truthy(Value.credit(200000, spent) * Value.SOLD < spent)
    end
end)

T.test("a neglected home lets and sells for less, and a repair only puts it back", function()
    local w = world()
    local c, _, v = w.start()
    own(c, "a")
    w.state = { a = 90 }
    T.equal(c:resale_price("a"), 160000)
    w.state.a = 20
    T.truthy(c:resale_price("a") < 140000)
    T.truthy(v:rent("a") < 1700)
    w.state.a = 100
    T.equal(c:resale_price("a"), 160000)
    T.equal(v:rent("a"), 2000)
end)

T.test("a pass lets the owner into a home that is held, and never sells it", function()
    local w = world()
    local c = w.start()
    own(c, "a")
    c:set_hold("a", "rented")
    T.equal(c:can_enter("a"), false)
    T.equal(c:access()[1].locked, true)
    c:set_pass("a", "visit")
    T.truthy(c:can_enter("a"))
    T.equal(c:can_change("a"), false)
    T.equal(c:access()[1].locked, false)
    T.equal(c:access()[1].held, "rented")
    T.equal(select(2, c:sell("a")), "held")
    c:set_pass("a", "works")
    T.truthy(c:can_change("a"))
    c:set_pass("a", nil)
    T.equal(c:can_enter("a"), false)
end)

T.test("a home sold and bought back starts a new life, even before the store wrote", function()
    local w = world()
    local c, s = w.start()
    own(c, "a")
    s:tick(0)
    T.truthy(s:set("a", "ten", "x=1"))
    T.truthy(c:sell("a"))
    for _ = 1, 4 do c:sync() end
    s:tick(0)
    own(c, "a")
    s:tick(0)
    T.equal(s:get("a", "ten"), nil)
end)

return T.run and T.run() or nil
