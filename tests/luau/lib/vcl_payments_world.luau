-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- A bank that stops at 2,000,000 $, a save block, and the real vcl_core, vcl_pay and vcl_payments between them (tests vcl_payments*).
-- The resale is the whole price here: money on the account, money that waits, payments and homes always add up to the same sum.
local T = require("vise_test")
local Core = require("vcl_core")
local Menu = require("vcl_menu")
local Parts = require("vcl_payments")
local Pay = require("vcl_pay")

local P = {}
P.CAP = 2000000
P.PRICE = { ["t.small"] = 200000, ["t.top"] = 1950000, ["t.big"] = 2450000, ["villa.a"] = 4250000, ["t.huge"] = 7500000 }
P.IDS = { "t.small", "t.top", "t.big", "villa.a", "t.huge" }

-- opts: money, disk, prices (another table), without (no vcl_payments: as an older version), cap
function P.bill(text) return string.match(text or "", "\nG|bill|([^\n]*)") end

function P.world(opts)
    opts = opts or {}
    local w = { money = opts.money or 1200000, cap = opts.cap or P.CAP, disk = opts.disk, gen = 1, log = {}, prices = opts.prices or P.PRICE, asked = 0, saves = 0, without = opts.without }
    w.before = function() end               -- called before each thing that leaves the script ("save", "debit", "credit")
    w.after = function() end                -- and once it is done
    w.refuse = function() return false end  -- -> true: this writing is refused
    w.bank = {
        balance = function() w.before("balance") return w.says or w.money end,
        room = function() w.before("room") return w.says or w.cap - w.money end,
        debit = function(n) w.before("debit")
            w.asked = w.asked + 1
            if w.says then return w.says end
            if w.money < n then return 0 end
            w.money, w.moved = w.money - n, true
            w.after("debit", n)
            return n
        end,
        credit = function(n) w.before("credit")
            w.asked = w.asked + 1
            if w.says then return w.says end
            local got = math.min(n, w.cap - w.money, w.part or n)
            w.money, w.moved = w.money + got, true
            w.after("credit", got)
            return got
        end }
    w.store = { load = function() return w.gen, w.disk, nil end,
        save = function(_, text) w.before("save")
            if w.refuse(text) then return false end
            if P.bill(text) ~= P.bill(w.disk) then w.moved = false end      -- another bill, or none: its money has not moved yet
            w.disk = text
            w.saves = w.saves + 1
            w.after("save", text)
            return true
        end }
    function w.start()
        local list = {}
        for i, id in ipairs(P.IDS) do
            if w.prices[id] then list[#list + 1] = { id = id, name = "Home " .. i, price = w.prices[id], resale = w.prices[id], entry = { x = i * 500, y = 0, z = 10 } } end
        end
        w.said = nil
        w.core = Core.new({ catalog = list, bank = w.bank, store = w.store, clock = function() return 1000000000 end, log = function(s) w.log[#w.log + 1] = s end,
            on_result = function(r) w.result = r w.said = Menu.message(r, w.core.index[r.id] and w.core.index[r.id].name) end })
        w.pay = Pay.new({ core = w.core, log = w.core.log })
        w.parts = not w.without and Parts.new({ core = w.core, pay = w.pay, log = w.core.log }) or nil
        return w
    end
    function w.tick()
        w.core:sync(0.5)
        w.pay:tick(0.5)
        if w.parts then w.parts:tick() end
    end
    function w.run(n)
        for _ = 1, n or 60 do
            P.ticks = (P.ticks or 0) + 1
            if P.ticks % (#(w.disk or "") > 2000 and 40 or 500) == 0 then T.wait(1) end        -- (a callback of the game may not last)
            w.tick()
        end
        return w
    end
    -- All there is: the account, what waits, what is paid of a home, the homes.
    function w.total()
        local n = w.money + w.pay:waiting()
        for _, id in ipairs(w.parts and w.parts:list() or {}) do n = n + (w.parts:paid(id)) end
        for _, o in pairs(w.core.state.owned) do n = n + o.paid end
        return n
    end
    function w.quiet() local _, ticket = nil, nil for _, id in ipairs(w.parts:list()) do _, ticket = w.parts:paid(id) if ticket then return false end end
        return w.core.ready and w.core.job == nil and w.core.state.pending == nil and w.core:get_global(Pay.KEY) == nil and w.pay:to_verify() == nil end
    function w.buy(id) local ok, code = w.core:buy(id) if ok then w.run(4) end return ok, code end
    function w.sell(id) local ok, code = w.core:sell(id) if ok then w.run(4) end return ok, code end
    -- What the disk and the account were after each thing that left the script while fn ran (and before all of it).
    function w.cuts(fn)
        local out = { { what = "nothing yet", disk = w.disk, money = w.money, moved = w.moved } }
        w.after = function(what) out[#out + 1] = { what = what, disk = w.disk, money = w.money, moved = w.moved } end
        fn()
        w.after = function() end
        return out
    end
    function w.back(s) w.disk, w.money, w.moved = s.disk, s.money, s.moved return w.start() end
    -- A load, and time enough to settle what was cut ; what cannot be told, the player answers, as it was. True when he was asked.
    function w.again(n)
        w.start().run(n or 110)
        if not w.pay:to_verify() then return false end
        w.pay:resolve(w.moved == true)
        w.run(3)
        return true
    end
    -- The menu as the player reads it: click("Home 4", "Make a payment", "Pay 250").
    local function plain(kind) return function(l, v, f) return { kind = kind, label = l, value = v, fn = f or v } end end
    w.UI = { info = plain("info"), action = function(l, f) return { kind = "action", label = l, fn = f } end, toggle = plain("toggle"), slider = plain("slider"),
        submenu = function(l, m) return { kind = "submenu", label = l, menu = m } end, menu = function(t, r) return { title = t, rows = r } end,
        confirm = function(t, b, f) w.question = t .. "\n" .. b f(w.no ~= true) end, notify = function(s) w.said = s end, close_all = function() end }
    function w.row(...)
        local list, r = Menu.build(w.core, w.UI, {}, w.actions).rows, nil
        for _, part in ipairs({ ... }) do
            r = nil
            for _, x in ipairs(list) do if string.sub(x.label, 1, #part) == part then r = x break end end
            if not r then return nil end
            list = r.menu and r.menu.rows or {}
        end
        return r, list
    end
    function w.click(...) local r = w.row(...) assert(r and r.kind == "action", "no row " .. table.concat({ ... }, " > ")) w.said, w.question = nil, nil r.fn() return w.said end
    w.start()
    return w.run()
end

return P
