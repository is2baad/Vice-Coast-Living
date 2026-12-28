-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- What works bring, and when: a repair owed to the tenant never raises a rent, a renovation counts once it is done, what
-- was free or never paid brings nothing ; what the player reads before he pays, and how he gets out of it.
local T = require("vise_test")
local W = require("vcl_life_world")
local world, A, BASIN, SOFA = W.world, W.A, W.BASIN, W.SOFA

local function rented(opts)
    local w = world(opts)
    w.thing(A, BASIN, -2, 5)
    w.buy(A)
    w.let(A)
    w.life.incidents.next_in = 1e9
    return w
end

T.test("a repair by a contractor: same rent, same market rent, same resale, nothing written as works", function()
    local w = rented()
    local rent, market, resale = w.rentals:lease(A).rent, w.life.value:rent(A), w.core:resale_price(A)
    w.incident(A, "tap")
    T.truthy(w.life.incidents:repair(A, "contractor"))
    T.truthy(w.run(400, 1, function() return w.life.incidents:count() == 0 end))
    T.equal(w.rentals:lease(A).rent, rent)
    T.truthy(w.life.value:rent(A) <= market and w.core:resale_price(A) <= resale, "a repair adds no value")
    T.equal(w.life.value:works(A).spent, 0)
    w.faults()
end)

T.test("works ordered count for nothing until they are done, then once ; a sale never gives back what they cost", function()
    local w = rented()
    local wish = w.wish(A, "paint")
    T.equal(w.life.tenants:propose(A, w.rentals:lease(A).rent), "accept")
    local rent, market, resale, before = w.rentals:lease(A).rent, w.life.value:rent(A), w.core:resale_price(A), w.money
    T.truthy(w.life.letting:hire(A))
    local cost = before - w.money
    w.run(20, 1)
    T.equal(w.life.value:rent(A), market, "not before they are done")
    T.equal(w.core:resale_price(A), resale)
    T.truthy(w.run(1500, 1, function() return w.look_home(A).finish.walls == wish.change.walls end), "done")
    w.run(3)
    T.truthy(w.life.value:rent(A) > market and w.core:resale_price(A) > resale, "it shows in both")
    T.truthy(w.core:resale_price(A) - resale < cost, "less than what was paid")
    T.equal(w.rentals:lease(A).rent, rent, "the rent agreed on, no more")
    w.faults()
end)

T.test("a renovation refused by the tenant is not done ; the builders are not sent without his word", function()
    local w = rented()
    w.wish(A, "paint")
    local ok, code = w.life.letting:hire(A)
    T.truthy(ok == false and code == "nothing_agreed", tostring(code))
    T.truthy(w.life.tenants:refuse(A))
    T.equal(w.life.letting:hire(A), false)
    T.equal(w.dev:order(A, { finish = { walls = "sage" } }), false)
end)

T.test("where works are free they bring nothing: a piece of furniture too", function()
    local w = rented()
    T.truthy(w.life.rules:set_mode("creative"))
    local cost = w.life.letting:cost(A, { kind = "piece", want = "tv" })
    T.equal(cost.self, 0)
    T.equal(cost.gain_rent, 0)
end)

T.test("before he pays: the price is on the line at the spot ; who walks away pays nothing ; then it says paid", function()
    local w = rented()
    w.incident(A, "tap")
    w.click("Maintenance", "Dripping faucet", "Do it myself")
    T.truthy(tostring(w.row("Maintenance", "Dripping faucet", "Materials").value):find("when you start", 1, true))
    local price = w.life.incidents:job(A).cost
    w.enter(A)
    w.go(A, -2, 4)
    w.run(1.5)
    T.truthy(w.hints.hand:find(price .. " $", 1, true), w.hints.hand)
    local before = w.money
    w.leave()
    T.equal(w.money, before, "left without starting: nothing taken")
    T.equal(w.life.store:get(A, "fix"), nil)
    w.enter(A)
    w.go(A, -2, 4)
    w.run(1.5)
    w.e = true
    w.run(3)
    T.equal(before - w.money, price)
    w.back = true
    w.run(2)
    T.truthy(w.hints.hand and w.hints.hand:find("paid", 1, true), tostring(w.hints.hand))
    T.equal(w.row("Maintenance", "Dripping faucet", "Materials").value, "Paid")
    w.no = true
    w.click("Maintenance", "Dripping faucet", "Send a contractor")
    T.truthy(w.asked:find("lost", 1, true), w.asked)
    T.equal(before - w.money, price, "he said no")
    w.faults()
end)

T.test("a contractor at work for the tenant can be called off: the share left comes back, the agreement stands", function()
    local w = rented()
    local wish = w.wish(A, "paint")
    w.life.tenants:propose(A, w.rentals:lease(A).rent)
    local before = w.money
    w.life.letting:hire(A)
    local low = w.money
    w.run(5, 1)
    T.truthy(w.click("Renovations", wish.title, "Cancel, "):find("cancelled", 1, true), tostring(w.said))
    w.run(5, 1)
    T.truthy(w.money > low and w.money < before, "a part of it")
    T.equal(w.dev:job(A), nil)
    T.truthy(w.life.tenants:agreed(A) ~= nil)
    T.truthy(w.row("Renovations", wish.title, "Send a contractor") ~= nil)
    w.faults()
end)

T.test("paint bought for a tenant who left: the next one does not hide it, it can be given up", function()
    local w = rented()
    w.wish(A, "paint")
    w.life.tenants:propose(A, w.rentals:lease(A).rent)
    T.truthy(w.life.letting:start(A))
    T.truthy(w.rentals:stop(A))
    w.run(3, 1)
    w.let(A)
    T.equal(w.life.tenants:agreed(A), nil)
    T.truthy(w.click("Renovations", w.core.index[A].name, "Give up this work"):find("off", 1, true))
    T.truthy(not w.asked:find("agreed", 1, true), w.asked)
    w.run(2)
    T.equal(w.life.letting:job(A), nil)
    T.equal(w.core:pass(A), nil, "and his home is his own")
    w.faults()
end)

T.test("money refused while a promise runs: the promise and its date stand", function()
    local w = rented()
    local r = w.life.tenants.homes[A]
    w.incident(A, "tap")
    r.unfixed, r.anger, r.grave, r.why = true, 45, 0, "r"
    T.truthy(w.run(60, 1, function() return w.life.tenants:conflict(A) ~= nil end))
    T.truthy(w.life.tenants:calm(A, "fix"))
    local date = w.life.tenants.homes[A].con.arg
    local money = w.money
    w.money = 0
    T.equal(w.life.tenants:calm(A, "pay"), false)
    w.money = money
    local c = w.life.tenants.homes[A].con
    T.equal(c.step, "promise")
    T.equal(c.arg, date)
    w.start()
    w.run(2)
    T.equal(w.life.tenants.homes[A].con.arg, date, "after a restart too")
end)

T.test("angry, he writes curtly ; the message reads the same later, and after a restart ; a visit is remembered", function()
    local Talk = require("vcl_tenant_talk")
    local w = rented()
    local r = w.life.tenants.homes[A]
    r.person.temper = 20
    r.anger = 70
    w.life.tenants:event(A, "fixed", { days = 1 })
    w.life.tenants:event(A, "visit", {})
    local function last() for _, m in ipairs(w.life.tenants:inbox()) do if m.event == "fixed" then return m.text end end end
    local text, blunt = last(), false
    for n = 0, 9 do blunt = blunt or Talk.say("fixed", r.person, n, { cross = true }) == text end
    T.truthy(blunt, text)
    r.anger = 0
    T.equal(last(), text)
    local day = r.parts.v
    w.run(20, 1)
    w.life.store:flush()
    w.start()
    w.run(2)
    T.equal(last(), text)
    T.equal(w.life.tenants.homes[A].parts.v, day)
end)
