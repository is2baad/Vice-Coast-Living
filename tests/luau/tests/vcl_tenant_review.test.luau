-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The rental life, reviewed on 27 Dec 2026: what was lost, or stayed for ever, when a step was taken back.
local T = require("vise_test")
local W = require("vcl_life_world")
local world, A = W.world, W.A
local DAY = 40

local function agreed(w, rent)
    w.buy(A)
    w.let(A)
    local wish = w.wish(A, "paint")
    rent = rent and wish.fair or w.rentals:lease(A).rent
    local said = w.life.tenants:propose(A, rent)
    T.equal(said, "accept")
    return w.life.tenants:agreed(A)
end

T.test("ending a lease while BuckMe does not answer: the rent that waits is not lost, the lease goes on", function()
    local w = world()
    w.buy(A)
    w.let(A)
    local r = w.rentals
    local rent = r:lease(A).rent
    w.bank_says = -1
    w.run(r:lease(A).left + 5, 5)
    T.equal(r:lease(A).owed, rent, "the rent waits")
    local ok, code = r:stop(A)
    T.equal(ok, false)
    T.equal(code, "bank_busy")
    T.truthy(r:rented(A), "still let")
    T.equal(r:lease(A).owed, rent, "still owed")
    w.start()
    w.run(2)
    T.equal(w.rentals:lease(A) and w.rentals:lease(A).owed + 0, rent, "on the disk as well")
    w.bank_says = nil
    local before = w.money
    local paid, lost
    ok, paid, lost = w.rentals:stop(A)
    T.truthy(ok)
    T.equal((paid or 0) + 0, rent)
    T.equal(lost, 0)
    T.equal(w.money - before, rent, "once")
    w.faults()
end)

T.test("ending a lease that cannot be ended leaves a late rent as it was promised", function()
    local w = world()
    w.buy(A)
    w.let(A)
    local r = w.rentals
    T.truthy(r:delay(A, 5 * DAY))
    w.run(r:lease(A).left + 5, 5)
    local held, hold = r:lease(A).held, r:lease(A).held_for
    T.truthy(held > 0 and hold > 0)
    w.bank_says = -1
    T.equal((r:stop(A)), false)
    T.equal(r:lease(A).held, held)
    T.equal(r:lease(A).held_for, hold)
    w.bank_says = nil
    w.refuse = function(name) return name == "core" end
    T.equal((r:stop(A)), false)
    w.refuse = function() return false end
    T.equal(r:lease(A).held, held, "nor when the save is refused")
    w.faults()
end)

T.test("the disk refuses for one moment only: the rent that waits is still not lost", function()
    local w = world()
    w.buy(A)
    w.let(A)
    local r = w.rentals
    local rent = r:lease(A).rent
    w.bank_says = -1
    w.run(r:lease(A).left + 5, 5)
    w.bank_says = nil
    local refused = 0
    w.refuse = function(name) if name == "core" and refused < 1 then refused += 1 return true end return false end
    local before = w.money
    local ok, code = r:stop(A)
    T.equal(refused, 1)
    T.equal(ok, false)
    T.equal(code, "save_failed")
    T.equal(r:lease(A) and r:lease(A).owed, rent)
    local paid
    ok, paid = r:stop(A)
    T.truthy(ok)
    T.equal((paid or 0) + 0, rent)
    T.equal(w.money - before, rent)
    w.faults()
end)

T.test("a contractor sent away: the tenant waits for the work again, and gives up the agreement in the end", function()
    local w = world()
    agreed(w)
    T.truthy(w.life.letting:hire(A))
    T.equal(w.life.tenants:agreed(A).state, "working")
    w.run(3, 1)
    T.equal(w.life.tenants:agreed(A).state, "working", "for as long as they are there")
    T.truthy(w.dev:cancel(A))
    w.run(3, 1)
    T.equal(w.life.tenants:agreed(A).state, "agreed", "nobody works there any more")
    T.truthy(w.run(150 * DAY, 10, function() return w.life.tenants:agreed(A) == nil end), "it does not last for ever")
    w.faults()
end)

T.test("the paint given up: the same ; and a work under way is still under way after a restart", function()
    local w = world()
    agreed(w)
    T.truthy(w.life.letting:start(A))
    w.run(3, 1)
    w.start()
    w.run(3, 1)
    T.equal(w.life.tenants:agreed(A).state, "working")
    T.truthy(w.life.letting:give_up(A))
    w.run(3, 1)
    T.equal(w.life.tenants:agreed(A).state, "agreed")
    w.faults()
end)

T.test("a raise that never came is not held against the owner at the next one", function()
    local w = world()
    local a = agreed(w, true)
    if a.rent <= w.rentals:lease(A).rent then return T.fail("this wish brings no raise: nothing is tried") end
    T.equal(w.life.tenants.homes[A].raises, 1)
    T.truthy(w.life.tenants:cancel(A))
    T.equal(w.life.tenants.homes[A].raises, 0)
    w.faults()
end)

T.test("a bill cut by a crash is looked for where it is: under Maintenance", function()
    T.truthy(require("vcl_letting").say("verify_first"):find("Maintenance", 1, true) ~= nil)
end)
