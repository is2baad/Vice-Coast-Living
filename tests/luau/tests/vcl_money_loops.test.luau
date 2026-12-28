-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- No way round the prices: buying, renovating and selling, turning people down again and again, leases one after the other.
local T = require("vise_test")
local W = require("vcl_life_world")
local Value = require("vcl_value")
local Rentals = require("vcl_rentals")
local Core = require("vcl_core")
local A = W.A

T.test("bought, renovated and sold: always a loss, whatever is spent, on whatever price", function()
    for _, paid in ipairs({ 5000, 145000, 410000, 1140000, 9000000 }) do
        local last = 0
        for i = 0, 60 do
            local spent = math.floor(paid * i / 40)
            local credit = Value.credit(paid, spent)
            T.truthy(credit >= last and credit <= spent, "more works never bring less, and never more than they cost")
            T.truthy(paid * Core.RESALE + credit * Value.SOLD < paid + spent)
            last = credit
        end
        T.truthy((paid + last * Value.RENT) * Rentals.RATE <= paid * Rentals.RATE * 1.55, "the rent has a ceiling")
    end
end)

T.test("the same work again and again adds nothing", function()
    local w = W.world()
    w.buy(A)
    w.life.value:add(A, { walls = 9000 }, 1)
    local rent, resale = w.life.value:rent(A), w.core:resale_price(A)
    for n = 2, 12 do w.life.value:add(A, { walls = 9000 }, n) end
    T.equal(w.life.value:rent(A), rent)
    T.equal(w.core:resale_price(A), resale)
end)

T.test("turned down a hundred times: nobody offers more than five in a hundred above, and the time goes by without a rent", function()
    local w = W.world({ visitors = true })
    w.buy(A)
    T.truthy(w.offer(A))
    local asked, best, sum, n, money, lost = w.rentals:status(A).rent, 0, 0, 0, w.money, 0
    for i = 1, 100 do
        w.dice = (i * 37 % 100) / 100
        local start = w.clock
        T.truthy(w.run(400, 5, function() return w.rentals:status(A).choosing end), "somebody comes")
        lost += w.clock - start
        for _, c in ipairs(w.life.tenants:candidates(A)) do best, sum, n = math.max(best, c.rent), sum + c.rent, n + 1 end
        T.truthy(w.life.tenants:turn_down(A))
    end
    T.truthy(best <= asked * 1.05, best .. " for " .. asked)
    T.truthy(math.abs(sum / n / asked - 1) < 0.02, "on average what is asked: " .. sum / n)
    T.truthy(lost / 100 >= Rentals.FIND_MIN, "each time costs a wait")
    T.equal(w.money, money)
end)

T.test("proposed, refused, proposed again: the tenant's limit does not move, and he gives up after three", function()
    local w = W.world()
    w.buy(A)
    w.let(A)
    local wish, rent = w.wish(A, "paint"), w.rentals:lease(A).rent
    local said = {}
    for i = 1, 8 do said[i] = tostring((w.life.tenants:propose(A, rent * 3 + i))) end
    T.equal(said[3], "drop", table.concat(said, " "))
    T.equal(w.life.tenants:wish(A), nil)
    T.equal(w.rentals:lease(A).rent, rent)
    T.truthy(wish.title)
end)
