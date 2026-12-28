-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL Core under VISE's real Luau (vise-mod-test tool): syntax check and one full cycle.
-- The detailed cases are in tests/core.py.
local T = require("vise_test")
local Core = require("vcl_core")
local catalog = require("vcl_catalog")

local function world(money)
    local w = { money = money, gen = 0, payload = nil }
    w.bank = {
        balance = function() return w.money end,
        room = function() return 10000000 - w.money end,
        debit = function(n) if w.money < n then return 0 end w.money -= n return n end,
        credit = function(n) w.money += n return n end,
    }
    w.store = {
        load = function() return w.gen, w.payload, nil end,
        save = function(gen, text) w.payload = text return true end,
    }
    return w
end

T.test("the project catalog is valid", function()
    local ok, errors = Core.check_catalog(catalog)
    T.truthy(ok)
    T.equal(#errors, 0)
end)

T.test("purchase, reload and resale of the first property", function()
    local w = world(1000000)
    local c = Core.new({ catalog = catalog, store = w.store, bank = w.bank })
    T.truthy(c:sync())
    local id, price = catalog[1].id, catalog[1].price
    T.truthy(c:buy(id))
    for _ = 1, 4 do c:sync() end
    T.truthy(c.result.ok)
    T.equal(w.money, 1000000 - price)
    local again = Core.new({ catalog = catalog, store = w.store, bank = w.bank })
    again:sync()
    T.truthy(again:owns(id))
    T.truthy(again:sell(id))
    for _ = 1, 4 do again:sync() end
    T.truthy(again.result.ok)
    T.equal(w.money, 1000000 - price + math.floor(price * Core.RESALE))
    T.truthy(not again:owns(id))
end)
