-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The game stops, or something refuses, in the middle of what the player pays for. Each action is done once in full ; then
-- it is played again from every state the disk went through meanwhile: whatever was cut, the money and what it was for go
-- together, once. Twice over: with the balance left as it was, and with a balance that moved (then the player answers).
local T = require("vise_test")
local W = require("vcl_life_world")
local world, A, B, BASIN, SOFA = W.world, W.A, W.B, W.BASIN, W.SOFA

local function settled(w)
    T.wait(0)
    w.run(1.5, 0.5)
    T.wait(0)
    w.run(1.5, 0.5)
end

-- The player looks at his account and says the truth. taken(amount) -> true when the money is gone.
local function answers(w, moved)
    local bill = w.life.pay:to_verify()
    if bill then T.truthy(w.life.pay:resolve(moved)) end
    for id, i in pairs(w.life.incidents.open) do if i.state == "unsure" then T.truthy(w.life.incidents:resolve(id, moved)) end end
    for id, j in pairs(w.dev.jobs) do if j.state == "unsure" or j.state == "unsure_back" then T.truthy(w.dev:resolve(id, moved)) end end
    for id, h in pairs(w.rentals.homes) do if h.unsure > 0 then T.truthy(w.rentals:resolve(id, moved)) end end
end

-- look(w) -> true when what was paid for is there, false when it is not.
-- today, optional: what it would cost now (days went by).
local function every_cut(w, action, look, price, today)
    local cuts = w.cuts(action)
    T.truthy(#cuts > 1, "something was written")
    for _, moved in ipairs({ 0, -13 }) do
        for n, cut in ipairs(cuts) do
            local what = "cut " .. n .. " of " .. #cuts .. ", after " .. cut.what .. (moved ~= 0 and ", the balance has moved" or "")
            w.rewind(cut)
            w.money += moved
            settled(w)
            answers(w, cut.money ~= cuts[1].money)
            settled(w)
            local paid = cuts[1].money + moved - w.money
            local got = look(w)
            if got then T.equal(paid, price, what .. ": it is there, and was paid once")
            else T.equal(paid, 0, what .. ": it is not there, and nothing is gone") end
            -- And again: a second start changes nothing more.
            w.start()
            settled(w)
            T.equal(look(w), got, what .. ": the same after another start")
            T.equal(cuts[1].money + moved - w.money, paid, what .. ": no money at another start")
        end
    end
    -- The bank does not answer, or there is not enough: nothing. Then the disk refuses, from each write on, for a while:
    -- with the game that goes on, and with one that stops while the disk still refuses.
    if price > 0 then
        for _, says in ipairs({ -1, 0 }) do
            w.rewind(cuts[1])
            settled(w)
            w.bank_says = says
            pcall(action)
            w.bank_says = nil
            settled(w)
            T.equal(cuts[1].money, w.money)
            T.equal(look(w), false, "the bank says " .. says .. ": nothing was given")
        end
    end
    for n = 1, #cuts do
        for _, stops in ipairs({ false, true }) do
            w.rewind(cuts[1])
            settled(w)
            local writes, price = 0, today and today() or price
            w.refuse = function() writes += 1 return writes >= n end
            pcall(action)
            local what = "the disk refuses from write " .. n .. (stops and ", then the game stops" or "")
            if not stops then settled(w) end
            w.refuse = function() return false end
            if stops then w.start() end
            for _ = 1, 4 do w.run(10, 1) T.wait(0) end      -- what the bank could not take back at once is asked again
            local before = cuts[1].money
            answers(w, w.money ~= before)
            settled(w)
            if look(w) then T.equal(before - w.money, price, what .. ": it is there, and was paid once")
            else T.equal(before - w.money, 0, what .. ": it is not there, and nothing is gone") end
            local got, money = look(w), w.money
            w.start()
            settled(w)
            T.equal(look(w), got, what .. ": the same after another start")
            T.equal(w.money, money, what)
        end
    end
    w.faults()
end

local function agree(w, id, wish)
    local rent = w.rentals:lease(id).rent
    T.equal(w.life.tenants:propose(id, rent), "accept")
    return rent
end

T.test("cut while the paint is paid for: a job that is paid, or no job and no bill", function()
    local w = world()
    w.buy(A)
    w.let(A)
    agree(w, A, w.wish(A, "paint"))
    w.run(6, 1)
    local cost = w.life.letting:cost(A, w.life.tenants:agreed(A)).self
    every_cut(w, function() return T.truthy(w.life.letting:start(A)) end, function()
        local j = w.life.letting:job(A)
        if j then T.equal(j.waiting, false, "the job goes on") end
        return j ~= nil
    end, cost)
end)

T.test("cut while the materials of a repair are paid for: they are paid, or asked for again", function()
    local w = world()
    w.thing(A, BASIN, -2, 5)
    w.buy(A)
    w.let(A)
    w.incident(A, "tap")
    T.truthy(w.life.incidents:accept(A))
    w.run(1)
    w.enter(A)
    w.run(6, 1)
    local cost = w.life.incidents:job(A).cost
    local function begin()
        w.life.letting.sig = nil
        w.life.letting:_tasks()
        for _, t in ipairs(w.life.hand.list) do if t.kind == "repair" then return t.begin() end end
        error("no repair to do")
    end
    every_cut(w, function() T.truthy(begin()) end, function()
        local r = w.life.store:get(A, "fix")
        if r then T.equal(string.find(r, "a=1", 1, true), nil, "nothing left to check") end
        return r ~= nil
    end, cost)
end)

T.test("cut while a tenant is paid to calm down: he is calm and paid, or neither", function()
    local w = world()
    w.buy(A)
    w.let(A)
    local r = w.life.tenants.homes[A]
    r.anger, r.grave, r.why = 50, 10, "r"
    T.truthy(w.run(90, 1, function() return w.life.tenants:conflict(A) ~= nil end))
    w.run(6, 1)
    local price = w.life.tenants:conflict(A).price
    every_cut(w, function() T.truthy(w.life.tenants:calm(A, "pay")) end, function() return w.life.tenants:conflict(A) == nil end, price)
end)

T.test("cut while a contractor is paid for a repair", function()
    local w = world()
    w.thing(A, BASIN, -2, 5)
    w.buy(A)
    w.let(A)
    w.incident(A, "tap")
    w.run(6, 1)
    local price = w.life.incidents:list()[1].pro
    every_cut(w, function() T.truthy(w.life.incidents:repair(A, "contractor")) end, function() return w.life.incidents.open[A].state == "booked" end, price)
end)

T.test("cut while builders are paid for works agreed with the tenant", function()
    local w = world()
    w.buy(A)
    w.let(A)
    agree(w, A, w.wish(A, "paint"))
    w.run(6, 1)
    local price = w.life.letting:cost(A, w.life.tenants:agreed(A)).pro
    every_cut(w, function() T.truthy(w.life.letting:hire(A)) end, function() return w.dev:job(A) ~= nil end, price)
end)

T.test("cut while the owner orders works and cancels them: what comes back comes once", function()
    local w = world()
    w.buy(A)
    w.let(A)
    agree(w, A, w.wish(A, "paint"))
    T.truthy(w.life.letting:hire(A))
    w.run(6, 1)
    local back = w.dev:refund_of(A)
    T.truthy(back > 0)
    every_cut(w, function() T.truthy(w.dev:cancel(A)) end, function() return w.dev:job(A) == nil end, -back, function() return -w.dev:refund_of(A) end)
end)

-- WHAT HAPPENS BY ITSELF ----------------------------------------------------------------------------------------------
-- From whatever state the disk went through, the same thing is finished, once: what is seen in the end is the same.
local function same_end(w, action, look, wait)
    local cuts = w.cuts(action)
    T.truthy(#cuts > 1, "something was written")
    local want = look(w)
    for n, cut in ipairs(cuts) do
        local what = "cut " .. n .. " of " .. #cuts .. ", after " .. cut.what
        w.rewind(cut)
        settled(w)
        answers(w, cut.money ~= cuts[1].money)
        action()                                -- what the player had not done yet
        w.run(wait or 3, 1)
        T.wait(0)
        T.equal(look(w), want, what)
        w.start()
        settled(w)
        T.equal(look(w), want, what .. ", and after another start")
    end
    for n = 1, #cuts do
        for _, stops in ipairs({ false, true }) do
            w.rewind(cuts[1])
            settled(w)
            local writes = 0
            w.refuse = function() writes += 1 return writes >= n and writes < n + 6 end
            action()
            w.refuse = function() return false end
            if stops then w.start() settled(w) end
            for _ = 1, 4 do w.run(10, 1) T.wait(0) end
            answers(w, w.money ~= cuts[1].money)
            settled(w)
            local what = "the disk refuses from write " .. n .. (stops and ", then the game stops" or "")
            T.equal(look(w), want, what)
            w.start()
            settled(w)
            T.equal(look(w), want, what .. ", and after another start")
        end
    end
    w.faults()
end

-- What works leave behind them: the rent, what was spent on the home, its look, no job, the money.
local function works_seen(w)
    local v, l = w.life.value:works(A), w.rentals:lease(A)
    return table.concat({ "rent " .. l.rent, "spent " .. v.spent, "counted " .. v.counted, "walls " .. w.look_home(A).finish.walls,
        "job " .. tostring(w.life.letting:job(A) ~= nil or w.dev:job(A) ~= nil), "wish " .. tostring(w.life.tenants:agreed(A) ~= nil),
        "money " .. w.money, "expenses " .. w.rentals:totals().expenses }, " | ")
end

local function agree_raise(w)
    w.buy(A)
    w.let(A)
    local wish = w.wish(A, "paint")
    T.truthy(wish.fair > w.rentals:lease(A).rent)
    T.equal(w.life.tenants:propose(A, wish.fair), "accept")
    return wish
end

T.test("cut while the last wall is painted: the works count once, the new rent comes once", function()
    local w = world()
    agree_raise(w)
    T.truthy(w.life.letting:start(A))
    w.run(6, 1)
    same_end(w, function()
        for _, s in ipairs(w.life.paint:plan(A) or {}) do if not s.done then w.life.paint:done(A, s.n) end end
        w.run(3, 0.5)
        w.run(6, 1)
    end, works_seen)
end)

T.test("cut while the builders finish: the works count once, the new rent comes once", function()
    local w = world()
    agree_raise(w)
    T.truthy(w.life.letting:hire(A))
    w.run(6, 1)
    w.dev.jobs[A].left, w.dev.jobs[A].dirty = 0.2, true           -- eight seconds from the end
    w.run(0.1)
    same_end(w, function()
        w.run(10, 1)
        T.wait(0)
        w.run(6, 1)
    end, works_seen, 45)
end)

T.test("a repair whose bill was cut, and the tenant leaves: the question stays until it is answered, the money is counted", function()
    for _, taken in ipairs({ true, false }) do
        local w = world()
        w.thing(A, BASIN, -2, 5)
        w.buy(A)
        w.let(A)
        w.incident(A, "tap")
        local cuts = w.cuts(function() T.truthy(w.life.incidents:repair(A, "contractor")) end)
        w.rewind(cuts[taken and 3 or 2])
        w.money -= 13                           -- the balance alone cannot tell
        settled(w)
        T.equal(w.life.incidents.open[A].state, "unsure")
        local spent = w.rentals:totals().expenses
        T.truthy(w.rentals:stop(A))
        w.run(3, 1)
        T.truthy(w.row("Maintenance", "Dripping faucet", "Bill to check") ~= nil)
        w.click("Maintenance", "Dripping faucet", taken and "BuckMe shows it" or "BuckMe does not show it")
        w.run(3, 1)
        T.equal(w.life.incidents:count(), 0)
        T.equal(w.rentals:totals().expenses > spent, taken)
        w.faults()
    end
end)

local function always(w) w.refuse = function(what) return what == "core" end end
local function never(w) w.refuse = function() return false end end

T.test("the disk refuses a listing: it is refused, and not found again later as if it had been accepted", function()
    local w = world()
    w.buy(A)
    always(w)
    local ok, code = w.offer(A)
    T.equal(ok, false)
    T.equal(code, "save_failed")
    never(w)
    w.run(60, 1)
    T.equal(w.rentals:status(A), nil)
    w.start()
    w.run(3, 1)
    T.equal(w.rentals:status(A), nil, "nobody comes for a listing that was refused")
    w.faults()
end)

T.test("the disk refuses the end of a lease: the tenant is still there after another start", function()
    local w = world()
    w.buy(A)
    w.let(A)
    w.run(6, 1)
    always(w)
    T.equal(w.rentals:stop(A), false)
    never(w)
    w.run(60, 1)
    T.truthy(w.rentals:rented(A))
    w.start()
    w.run(3, 1)
    T.truthy(w.rentals:rented(A), "a lease that was not ended goes on")
    T.truthy(w.life.tenants:get(A) ~= nil)
    w.faults()
end)

T.test("the disk refuses a new incident: nobody was told, so there is none", function()
    local w = world()
    w.buy(A)
    w.let(A)
    w.run(6, 1)
    always(w)
    w.life.incidents.next_in = 1
    w.run(5, 1)
    T.equal(w.life.incidents:count(), 0)
    never(w)
    w.life.incidents.next_in = 1e9
    w.run(60, 1)
    w.start()
    w.run(3, 1)
    T.equal(w.life.incidents:count(), 0, "none after another start either")
    w.faults()
end)

T.test("a rent on hold for a problem that is no longer known starts again", function()
    local w = world()
    w.buy(A)
    w.let(A)
    w.rentals:adjust(A, { paused = true })
    w.run(130, 1)
    w.start()
    w.run(10, 1)
    T.equal(w.rentals:lease(A).paused, false)
    w.faults()
end)
