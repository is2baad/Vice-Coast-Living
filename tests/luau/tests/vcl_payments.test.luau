-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Homes dearer than what BuckMe can hold, bought by payments and sold with the rest kept (vcl_payments): the pages, the refusals, the save.
local T = require("vise_test")
local Check = require("vcl_text_check")
local Core = require("vcl_core")
local Menu = require("vcl_menu")
local Pay = require("vcl_pay")
local Ports = require("vcl_ports")
local P = require("vcl_payments_world")
local world = P.world

local function broken(w) for _, l in ipairs(w.log) do if string.find(l, "ERROR", 1, true) then return l end end return nil end
local function pay_all(w, id)
    local e = w.core.index[id]
    while not w.core:owns(id) do
        w.money = w.cap
        T.wait(1)
        local left = e.price - (w.parts:paid(id) or 0)
        T.equal(w.parts:take(id, math.min(left, 1000000)), true)
    end
end

T.test("a home of 4,250,000 $ from its page: payments, no door before the last one, then his", function()
    local w = world({ money = 1900000 })
    T.equal(w.row("Home 4", "Paying in parts").value, "Price 4 250 000 $. Paid so far 0 $.")
    T.equal(w.row("Home 4", "Buy"), nil)
    T.equal(w.row("Home 4", "Cancel"), nil)
    local _, list = w.row("Home 4", "Make a payment")
    T.equal(#list, 3, "250 000, 500 000, 1 000 000: not everything left, he has not got it")
    w.no = true
    T.equal(w.click("Home 4", "Make a payment", "Pay 1 000 000 $"), nil)
    T.equal(w.money, 1900000, "he said no")
    w.no = false
    T.equal(w.click("Home 4", "Make a payment", "Pay 1 000 000 $"), "Payment made. Paid so far: 1 000 000 $ of 4 250 000 $.")
    T.equal(w.question, "Make this payment?\nHome 4\n1 000 000 $ from BuckMe.\nPaid after it: 1 000 000 $ of 4 250 000 $.\nLeft on BuckMe: 900 000 $.")
    T.equal(w.money, 900000)
    T.truthy(not w.core:owns("villa.a") and not w.core:can_enter("villa.a"), "no door")
    T.equal(w.row("Home 4", "Paying in parts").value, "Price 4 250 000 $. Paid so far 1 000 000 $.")
    T.truthy(w.row("Home 4", "Cancel and get the money back") ~= nil)
    T.equal(select(2, w.core:buy("villa.a")), "by_parts")
    T.equal(select(2, w.core:drop("villa.a")), "paying")
    for _ = 1, 3 do w.money = 1900000 w.click("Home 4", "Make a payment", "Pay 1 000 000 $") end
    T.equal(w.row("Home 4", "Paying in parts").value, "Price 4 250 000 $. Paid so far 4 000 000 $.")
    w.money = 100000
    T.equal(w.row("Home 4", "Make a payment", "Not enough money").value, "The smallest payment is 250 000 $. You have 100 000 $ on BuckMe.")
    w.money = 300000
    _, list = w.row("Home 4", "Make a payment")
    T.equal(#list, 1)
    T.equal(w.click("Home 4", "Make a payment", "Pay everything left: 250 000 $"), "Home 4 is yours: all of its 4 250 000 $ is paid.")
    T.truthy(string.find(w.question, "It is the last payment: the home is yours.", 1, true) ~= nil)
    T.equal(w.money, 50000)
    T.truthy(w.core:owns("villa.a") and w.core:can_enter("villa.a"))
    T.equal(w.core.state.owned["villa.a"].paid, 4250000)
    T.equal(w.core:get_global("part.villa.a"), nil)
    T.equal(w.result.ok and w.result.kind, "buy")
    w.start().run()
    T.truthy(w.core:owns("villa.a"), "and after a load")
    T.equal(broken(w), nil)
end)

T.test("cancelled: all of it comes back, what BuckMe cannot hold waits and is collected later", function()
    local w = world({ money = 2000000 })
    T.equal(w.parts:take("t.huge", 1000000), true)
    w.money = 2000000
    T.equal(w.parts:take("t.huge", 1000000), true)
    w.money = 1300000
    T.equal(w.click("Home 5", "Cancel and get the money back"), "Cancelled. 2 000 000 $ comes back to you.")
    T.truthy(string.find(w.question, "You get back all you paid: 2 000 000 $.", 1, true) ~= nil)
    w.run(3)
    T.equal(w.money, 2000000)
    T.equal(w.pay:waiting(), 1300000)
    T.equal(w.parts:paid("t.huge"), nil)
    T.equal(w.click("1 300 000 $ waiting for you"), "BuckMe is full. Spend some money, then collect the rest here.")
    w.money = 1500000
    T.equal(w.click("1 300 000 $ waiting for you"), "500 000 $ paid to BuckMe. 800 000 $ still waiting for you.")
    w.start().run()
    T.equal(w.pay:waiting(), 800000, "after a load too")
    w.money = 0
    T.equal(w.click("Home 5", "800 000 $ waiting for you"), "800 000 $ paid to BuckMe.")
    T.equal(w.row("800"), nil)
    T.equal(w.core:get_global(Pay.WAIT), nil)
    T.equal(broken(w), nil)
end)

T.test("sold above what BuckMe can hold, or when it is full: never refused, what fits is paid, the rest waits", function()
    local w = world({ money = 2000000 })
    pay_all(w, "villa.a")
    w.money = 700000
    w.click("Home 4", "Sell")
    T.truthy(string.find(w.question, "BuckMe has room for 1 300 000 $: the rest waits for you in this menu.", 1, true) ~= nil, w.question)
    w.run(1)
    T.equal(w.said, "Home 4 is sold for 4 250 000 $. BuckMe takes what it can hold, the rest waits for you in this menu.")
    w.run(3)
    T.truthy(not w.core:owns("villa.a"))
    T.equal(w.money, 2000000)
    T.equal(w.pay:waiting(), 2950000)
    -- A small home with a full bank.
    w.money = 1000000
    w.buy("t.small")
    w.money = 2000000
    w.sell("t.small")
    T.equal(w.result.code, "kept")
    T.equal(w.pay:waiting(), 3150000)
    -- A sale that fits is what it always was.
    w.money = 500000
    w.buy("t.small")
    w.sell("t.small")
    T.equal(w.result.code, "ok")
    T.equal(w.money, 500000)
    T.equal(w.pay:waiting(), 3150000)
    T.equal(broken(w), nil)
end)

T.test("a sale with a full bank and a disk that refuses: the home stays his, with what is in it, and nothing waits", function()
    local w = world({ money = 2000000 })
    pay_all(w, "t.big")
    pay_all(w, "villa.a")
    w.money = 2000000
    T.equal(w.core:set_data("t.big", "sofa", "red"), true)
    w.refuse = function() return true end
    w.sell("t.big")
    T.equal(w.result.code, "save_failed")
    T.truthy(w.core:owns("t.big") and w.core:get_data("t.big", "sofa") == "red" and w.core:owned()[1] == "t.big")
    T.equal(w.pay:waiting(), 0)
    w.refuse = function() return false end
    w.run(60).start().run()
    T.truthy(w.core:owns("t.big") and w.core:get_data("t.big", "sofa") == "red")
    T.equal(w.total(), 2000000 + 2450000 + 4250000)
end)

T.test("BuckMe takes only a part of a sale it said it had room for: that part and the rest make the price", function()
    local w = world({ money = 1000000 })
    w.buy("t.small")
    w.part = 50000
    w.core:sell("t.small")
    w.run(2)
    w.part = nil
    w.run(5)
    T.equal(w.total(), 1000000)
    T.truthy(w.pay:waiting() > 0)
    w.parts:collect()
    T.equal(w.money, 1000000)
    T.equal(w.pay:waiting(), 0)
    T.equal(w.core:owns("t.small"), false)
end)

T.test("a home under the limit: the same calls to the bank and the same writings, with and without vcl_payments", function()
    local seen = {}
    for i, without in ipairs({ false, true }) do
        local w = world({ money = 1960000, without = without })
        local calls = {}
        w.after = function(what, v) calls[#calls + 1] = what .. ":" .. tostring(v) end
        w.buy("t.top") w.sell("t.top") w.buy("t.small") w.buy("t.top")
        calls[#calls + 1] = tostring(w.said)
        seen[i] = table.concat(calls, "\n")
    end
    T.equal(seen[1], seen[2])
    -- Early in the story BuckMe holds less: nothing changes for these homes either.
    local w = world({ money = 90000, cap = 100000 })
    T.equal(w.parts:by_parts("t.small", 200000), false)
    T.truthy(w.row("Home 1", "Buy") ~= nil)
    -- A bank that could hold it (trial money): bought at once.
    w = world({ money = 5000000, cap = 2000000000 })
    T.equal(w.buy("villa.a"), true)
    T.truthy(w.core:owns("villa.a") and w.money == 750000)
end)

T.test("refused without a dollar moved: too much, a fourth home, not enough, a busy bank, a disk that refuses, a home of his", function()
    local w = world({ money = 2000000, prices = { ["t.small"] = 200000, ["t.top"] = 3000000, ["t.big"] = 2450000, ["villa.a"] = 4250000, ["t.huge"] = 7500000 } })
    local function no(code, id, n)
        local before, disk = w.money, w.disk
        local ok, got = w.parts:take(id, n)
        T.equal(ok, false) T.equal(got, code) T.equal(w.money, before)
        w.run(40)
        T.equal((string.gsub(w.disk or "", "^VCL|%d+|%d+", "")), (string.gsub(disk or "", "^VCL|%d+|%d+", "")), "the save says the same")
    end
    no("too_much", "t.big", 2450001)
    no("too_much", "t.big", 0)
    no("too_much", "t.big", 0.5)
    no("unknown", "t.none", 1000)
    no("insufficient", "t.big", 2450000)
    T.equal(w.parts:take("t.big", 250000), true)
    w.refuse = function() return true end
    no("save_failed", "t.big", 250000)
    w.refuse = function() return false end
    w.run(40)
    T.equal(w.parts:paid("t.big"), 250000)
    w.says = -1
    no("bank_busy", "t.big", 250000)
    w.says = nil
    T.equal(w.parts:take("villa.a", 250000), true)
    T.equal(w.parts:take("t.huge", 250000), true)
    no("too_many", "t.top", 250000)
    w.buy("t.small")
    no("owned", "t.small", 100)
    T.equal(w.total(), 2000000)
end)

T.test("a home gone from the catalogue, or whose price fell: what was paid comes back", function()
    local w = world({ money = 2000000 })
    w.parts:take("t.huge", 1000000)
    w.parts:take("t.big", 1000000)
    w.money = 2000000
    w.parts:take("t.big", 1000000)
    w.prices = { ["t.small"] = 200000, ["t.big"] = 1900000 }
    w.start().run()
    T.truthy(w.core:owns("t.big"), "all of it was paid")
    T.equal(w.core.state.owned["t.big"].paid, 1900000)
    T.equal(w.pay:waiting(), 100000)
    T.equal(w.row("A home no longer for sale", "Paid so far").value, "1 000 000 $")
    w.money = 0
    w.click("A home no longer for sale", "Cancel")
    w.run(3)
    T.equal(w.money, 1100000)
    T.equal(w.row("A home no longer for sale"), nil)
end)

T.test("an older save is read, and an older version leaves the payments and the money that waits where they are", function()
    local old = "VCL|" .. Core.SCHEMA .. "|9\nP|t.top|1950000|0|0\nG|paid|2.3.4\nL|B|t.top|1950000|0"
    local w = world({ money = 2000000, disk = old })
    T.truthy(w.core:owns("t.top") and w.pay:waiting() == 0 and #w.parts:list() == 0)
    T.equal(w.parts:take("villa.a", 1000000), true)
    w.money = 1990000
    w.sell("t.top")
    T.equal(w.pay:waiting(), 1940000)
    local o = world({ money = 2000000, disk = w.disk, without = true })
    o.buy("t.small")
    T.truthy(o.core:owns("t.small"))
    local again = world({ money = 0, disk = o.disk })
    T.equal(again.parts:paid("villa.a"), 1000000)
    T.equal(again.pay:waiting(), 1940000)
    -- A damaged record: what can be read of it still counts.
    local bad = world({ money = 0, disk = "VCL|" .. Core.SCHEMA .. "|9\nG|part.villa.a|700000;x\nG|part.t.big|???\nG|wait|-4" })
    T.equal(bad.parts:paid("villa.a"), 700000)
    T.equal(bad.parts:paid("t.big"), 0)
    T.equal(bad.pay:waiting(), 0)
    T.truthy(bad.row("Home 4", "Cancel") ~= nil)
end)

T.test("the save at its worst: as full as a purchase allows, three homes in payment, a sale: always under 4096 bytes, never too long", function()
    local w = world({ money = 2000000 })
    local s = w.core.state
    for i = 1, 24 do
        local id = "remote.1000" .. (10 + i)
        s.order[#s.order + 1] = id
        s.owned[id] = { paid = 1950000, at = 1799999999, locked = true }
    end
    s.global.paid = "9990.9991.9992.9993.9994.9995.9996.9997.9998.9999.10000.10001"
    s.global.wait = "99999999"
    w.core:set_global("x", "1")
    -- Filled up, a few bytes at a time, until no payment is taken any more: each step pays, cuts, loads and gives up.
    local n, last, most, step = 0, 0, 0, 50
    while n < 4000 do
        n = n + step
        local left, i = n, 0
        for _, id in ipairs(s.order) do
            local take = math.min(left, 300)
            if take > 0 then s.data[id] = { f = string.rep("f", take) } end
            left = left - take
        end
        w.money = 2000000
        local ok, code = w.parts:take("villa.a", 1000000)
        most = math.max(most, #w.disk)
        T.truthy(#w.disk <= 4096)
        if not ok then
            T.equal(code, "save_full") T.equal(w.money, 2000000)
            if step == 1 then break end
            n, step = last, 1               -- then byte by byte
        else
            last = n
        end
        for _, other in ipairs({ "t.huge", "t.big" }) do T.wait(1) w.parts:take(other, 250000) end
        most = math.max(most, #w.disk)
        T.wait(1)
        w.money = 2000000
        for _, id in ipairs(w.parts:list()) do T.wait(1) T.truthy(w.parts:cancel(id) ~= nil) end
        w.pay:wait_more(99999999 - w.pay:waiting())
    end
    T.truthy(last > 500 and n == last + 1 and most > 3900, last .. " " .. n .. " " .. most)
    vise.log("VCL|TEST|WORST|" .. most .. " bytes at most, of " .. Core.LIMIT)
    -- At the last size that lets him pay: the whole purchase, then the sale with a full bank.
    s.data = {}
    local left = last
    for _, id in ipairs(s.order) do
        local take = math.min(left, 300)
        if take > 0 then s.data[id] = { f = string.rep("f", take) } end
        left = left - take
    end
    pay_all(w, "villa.a")
    T.truthy(#w.disk <= 4096 and w.core.dirty == false)
    w.start().run()
    T.truthy(w.core:owns("villa.a"), "written, not only in memory")
    w.money = 2000000
    w.sell("villa.a")
    T.equal(w.result.code, "kept")
    w.start().run()
    T.equal(w.pay:waiting(), 99999999 + 4250000)
    for _, l in ipairs(w.log) do T.truthy(string.find(l, "SAVE_ERROR", 1, true) == nil, l) end
end)

T.test("trial mode with a limit: its own bank, its own save, the real ones are not touched", function()
    local box = { vcl_trial = { on = true, balance = 1900000, cap = 2000000 } }
    Ports.kept = { get = function(k) return box[k] end, set = function(k, v) box[k] = v return true end }
    local ok, err = pcall(function()
        Ports.use_trial()
        local real = world({ money = 1234567 })
        local bank, store = Ports.bank(), Ports.store("Vice Coast Living")
        T.equal(bank.room(), 100000)
        T.equal(bank.credit(300000), 100000)
        T.equal(bank.balance(), 2000000)
        local core = Core.new({ catalog = { { id = "villa.a", name = "Villa", price = 4250000 } }, bank = bank, store = store })
        local pay = Pay.new({ core = core })
        local parts = require("vcl_payments").new({ core = core, pay = pay })
        for _ = 1, 60 do core:sync(0.5) pay:tick(0.5) parts:tick() end
        T.equal(parts:take("villa.a", 1000000), true)
        T.equal(bank.balance(), 1000000)
        T.equal(real.money, 1234567)
        T.equal(#real.parts:list(), 0)
        T.truthy(string.find(box.vcl_trial.blocks["Vice Coast Living"].payload or box.vcl_trial.blocks["Vice Coast Living"].text or tostring(box.vcl_trial.blocks["Vice Coast Living"]), "part.villa.a|1000000", 1, true) ~= nil)
    end)
    Ports.kept = { get = function() return nil end, set = function() return false end }
    Ports.use_trial()
    Ports.kept = nil
    if not ok then error(err, 0) end
end)

for _, size in ipairs(Check.SCREENS) do
    T.test("every page of it as the player reads it, " .. size[1] .. "x" .. size[2], function()
        Check.at(size[1], size[2])
        local w = world({ money = 2000000 })
        w.parts:take("villa.a", 1000000)
        w.parts:take("t.huge", 750000)
        w.core:drop("t.huge")
        w.pay:wait_more(123456789)
        w.core.index["t.huge"] = nil
        local out, pages = Check.side(Menu.build(w.core, Check.UI, {}, {}))
        T.truthy(pages > 4, "pages " .. pages)
        Check.report(out, "side menu")
        out = Check.app(function(ui) return Menu.build(w.core, ui, {}, {}) end)
        Check.report(out, "app")
    end)
end

T.test("in the whole rental life: the module is there, its rows are in the menu, a full bank refuses no sale", function()
    local w = require("vcl_life_world").world()
    w.run(25, 0.5)
    w.buy("remote.1")
    w.bank.room = function() return 0 end
    w.bank.credit = function() return 0 end
    T.truthy(w.core:sell("remote.1"))
    w.run(2)
    T.equal(w.core:owns("remote.1"), false)
    T.truthy(w.row("40") or w.row("3") or w.life.pay:waiting() > 0)
    T.truthy(w.life.pay:waiting() > 0)
    w.faults()
end)
