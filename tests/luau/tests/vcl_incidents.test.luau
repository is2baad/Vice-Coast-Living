-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL incidents under the real Luau: pacing, the tenant's patience, repairs paid once, interruptions, the inbox.
local T = require("vise_test")
local Core = require("vcl_core")
local Rentals = require("vcl_rentals")
local Incidents = require("vcl_incidents")
local Menu = require("vcl_menu")

-- Shorter delays than in the game (the values are settings of the module): the test host has a budget of
-- instructions per file. The grace of an urgent problem (600 s) is kept as it is.
Incidents.MIN_GAP, Incidents.MAX_GAP = 300, 600

local catalog = { { id = "a", name = "Capri Villa", price = 900000, entry = { x = 0, y = 0, z = 0 } },
    { id = "b", name = "House B", price = 100000, entry = { x = 9, y = 9, z = 0 } } }

local function world(money)
    local w = { money = money, gen = 0, payload = nil, cap = 100000000, notes = {}, logs = {}, debits = 0,
        stop_after = false, stop_before = false, silent = false, far = 500, roll = 0 }
    w.bank = {
        balance = function() return w.money end,
        room = function() return w.cap - w.money end,
        debit = function(n)
            if w.silent then return -1 end
            if w.stop_before then w.dead = true return -1 end
            if w.money < n then return 0 end
            w.money -= n
            w.debits += 1
            if w.stop_after then w.dead = true end
            return n
        end,
        credit = function(n) w.money += n return n end,
    }
    w.store = { load = function() return w.gen, w.payload, nil end,
        save = function(_, text) if w.dead then return false end w.payload = text return true end }
    function w.start()
        w.dead = false
        local c = Core.new({ catalog = catalog, store = w.store, bank = w.bank })
        c:sync()
        local note = function(t) table.insert(w.notes, t) end
        local log = function(t) table.insert(w.logs, t) end
        local r = Rentals.new({ core = c, log = log, notify = note, random = function() return 0.5 end })
        local i = Incidents.new({ core = c, rentals = r, log = log, notify = note, random = function() return w.roll end,
            equipment = function() return { basin = 1 } end, distance = function() return w.far end })
        return c, r, i
    end
    function w.run(c, r, i, seconds)
        -- Long waits go by big steps: the test host has a budget of instructions per test.
        local step = seconds > 600 and 30 or (seconds > 100 and 10 or 1)
        local left = seconds
        while left > 0 do
            local dt = math.min(step, left)
            c:sync()
            r:tick(dt)
            i:tick(dt)
            if w.dead then return false end
            left -= dt
        end
        return true
    end
    function w.said(part)
        for _, n in ipairs(w.notes) do
            if string.find(n, part, 1, true) then return true end
        end
        return false
    end
    function w.logged(part)
        for _, n in ipairs(w.logs) do
            if string.find(n, part, 1, true) then return true end
        end
        return false
    end
    return w
end

local function let(w, c, r, i, id)
    T.truthy(c:buy(id))
    for _ = 1, 4 do c:sync() end
    w.run(c, r, i, 1)
    T.truthy(r:offer(id))
    w.run(c, r, i, 130)
    T.equal(r:status(id).state, "let")
end

-- A world with Capri let and one incident open (roll 0: the first type, a water leak, urgent).
local function leak(money)
    local w = world(money or 5000000)
    local c, r, i = w.start()
    let(w, c, r, i, "a")
    w.run(c, r, i, Incidents.MIN_GAP)
    T.equal(i:count(), 1)
    w.debits = 0                                            -- the purchase is not what these tests count
    return w, c, r, i
end

T.test("nothing happens while no home is let; then one incident, announced once, with a quote", function()
    local w = world(5000000)
    local c, r, i = w.start()
    T.truthy(c:buy("a"))
    for _ = 1, 4 do c:sync() end
    w.run(c, r, i, Incidents.MAX_GAP * 2)
    T.equal(i:count(), 0)                                   -- owned but not let: the clock does not even run
    T.truthy(r:offer("a"))
    w.run(c, r, i, 130)
    w.run(c, r, i, Incidents.MIN_GAP - 200)
    T.equal(i:count(), 0)
    w.run(c, r, i, 210)
    T.equal(i:count(), 1)
    local it = i:list()[1]
    T.equal(it.title, "Water leak")
    T.equal(it.severity_name, "Urgent")
    T.equal(it.home, "Capri Villa")
    T.equal(it.tenant, Rentals.TENANTS[7])
    T.equal(it.cost, 400)                                   -- the price of the type for a home of this standing, not of the rent
    T.equal(it.parts, 75)
    T.equal(it.uid, 1)
    T.truthy(w.said("Capri Villa: Water leak. Open Vice Coast on your phone."))
    T.equal(i:news(), 1)
    -- one per home: the next roll finds no home without an incident
    w.run(c, r, i, Incidents.MAX_GAP + 10)
    T.equal(i:count(), 1)
end)

T.test("several homes: never more than a few open at once, one per home, numbered", function()
    local w = world(5000000)
    local c, r, i = w.start()
    let(w, c, r, i, "a")
    let(w, c, r, i, "b")
    w.run(c, r, i, Incidents.MAX_GAP * 3)
    T.equal(i:count(), 2)
    local list = i:list()
    T.equal(list[1].uid, 1)
    T.equal(list[2].uid, 2)
    T.truthy(list[1].id ~= list[2].id)
    T.truthy(Incidents.MAX_OPEN <= 2)
end)

T.test("a contractor is paid once, when ordered; the tenant is happier when he is done, and the costs are counted", function()
    local w, c, r, i = leak()
    local money, sat = w.money, r:status("a").satisfaction
    local ok, paid = i:repair("a", "contractor")
    T.truthy(ok)
    T.equal(paid, 400)
    T.equal(w.money, money - 400)
    T.equal(w.debits, 1)
    T.equal(r:totals().expenses, 400)
    T.equal(i:list()[1].state, "booked")
    T.equal(r:status("a").satisfaction, sat)                -- he is on his way, nothing is repaired yet
    T.equal(select(2, i:repair("a", "contractor")), "booked")
    w.run(c, r, i, Incidents.DAY + 1)
    T.equal(i:count(), 0)
    T.equal(c:get_data("a", "inc"), nil)
    T.equal(r:totals().expenses, 400)
    T.equal(r:status("a").satisfaction, sat + 14)
    T.equal(select(2, i:repair("a", "contractor")), "none")   -- nothing left to pay
    T.equal(w.debits, 1)
    local last = c:history()[#c:history()]
    T.equal(last.kind, "E")
    T.equal(last.amount, 400)
    T.equal(Menu.history(c, r)[1].label, "Repair - Capri Villa")
    T.equal(Menu.history(c, r)[1].value, "- 400 $")
    T.equal(Menu.dashboard(c, r).expenses, 400)
end)

T.test("not enough money, or a bank that does not answer: nothing is taken and the incident stays", function()
    local w, c, r, i = leak()
    local real = w.money
    w.money = 100                                           -- the leak costs 400
    T.equal(select(2, i:repair("a", "contractor")), "insufficient")
    T.equal(w.money, 100)
    w.money, w.silent = real, true
    T.equal(select(2, i:repair("a", "contractor")), "bank_busy")
    T.equal(w.money, real)
    T.equal(i:count(), 1)
    T.equal(i:list()[1].state, "open")
    w.silent = false
    T.truthy(i:repair("a", "contractor"))
    T.equal(w.debits, 1)
end)

T.test("repairing it oneself needs to be at the home, and costs the parts only", function()
    local w, c, r, i = leak()
    local money = w.money
    T.equal(i:list()[1].near, false)
    T.equal(select(2, i:repair("a", "self")), "too_far")
    T.equal(w.money, money)
    w.far = 6
    T.equal(i:list()[1].near, true)
    local ok, paid = i:repair("a", "self")
    T.truthy(ok)
    T.equal(paid, 75)
    T.equal(w.money, money - 75)
    T.equal(i:count(), 0)
end)

T.test("left too long, an urgent problem upsets the tenant and puts the rent on hold until it is fixed", function()
    local w, c, r, i = leak()
    local sat = r:status("a").satisfaction
    w.run(c, r, i, 570)                                     -- the leak is 580 s old (10 s passed in leak())
    T.equal(r:status("a").paused, false)
    w.run(c, r, i, 30)                                      -- past the 600 s of grace
    T.equal(r:status("a").paused, true)
    T.equal(r:status("a").satisfaction, sat - 30)
    T.truthy(w.said("the water leak is still not fixed. The rent is on hold until it is."))
    T.equal(i:list()[1].minded, true)
    local money, left = w.money, r:status("a").left
    w.run(c, r, i, Rentals.PERIOD)
    T.equal(r:status("a").left, left)                       -- the rent clock stands still
    T.equal(w.money, money)
    T.truthy(i:repair("a", "contractor"))
    T.equal(r:status("a").paused, true)                     -- the contractor is on his way
    w.run(c, r, i, Incidents.DAY + 1)
    T.equal(r:status("a").paused, false)
    w.run(c, r, i, left + 5)
    T.equal(w.money, money - 400 + 9000)                   -- and starts again
end)

T.test("remind me later keeps the incident; a tenant who leaves takes the request away", function()
    local w, c, r, i = leak()
    T.truthy(i:snooze("a"))
    T.equal(i:list()[1].snoozed, true)
    w.run(c, r, i, Incidents.SNOOZE + 5)
    T.equal(i:list()[1].snoozed, false)
    T.equal(i:count(), 1)
    T.truthy(r:stop("a"))
    w.run(c, r, i, 3)
    T.equal(i:count(), 0)
    T.equal(c:get_data("a", "inc"), nil)
    T.truthy(w.logged("VCL|INC|DROPPED|a#1"))
end)

