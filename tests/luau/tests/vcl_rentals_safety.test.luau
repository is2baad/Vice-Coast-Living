-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL rentals, money safety: the game stopping at each step of a payment, old saves, totals.
local T = require("vise_test")
local Core = require("vcl_core")
local Rentals = require("vcl_rentals")
local Menu = require("vcl_menu")

local catalog = { { id = "a", name = "Apartment A", price = 250000, entry = { x = 0, y = 0, z = 0 } },
    { id = "b", name = "House B", price = 100000 } }

local function world(money)
    local w = { money = money, gen = 0, payload = nil, cap = 10000000, notes = {}, logs = {}, credits = 0,
        stop_before = false, stop_after = false, save_fails = false }
    w.bank = {
        balance = function() return w.money end,
        room = function() return w.cap - w.money end,
        debit = function(n) if w.money < n then return 0 end w.money -= n return n end,
        credit = function(n)
            -- A game that stops: nothing that follows reaches the disk (w.dead), and the run ends.
            if w.stop_before then w.dead = true return -1 end
            local got = math.min(n, w.cap - w.money)
            w.money += got
            w.credits += 1
            if w.stop_after then w.dead = true end
            return got
        end,
    }
    w.store = { load = function() return w.gen, w.payload, nil end,
        save = function(_, text) if w.save_fails or w.dead then return false end w.payload = text return true end }
    function w.start()
        w.dead = false
        local c = Core.new({ catalog = catalog, store = w.store, bank = w.bank })
        c:sync()
        local r = Rentals.new({ core = c, log = function(t) table.insert(w.logs, t) end,
            notify = function(t) table.insert(w.notes, t) end, random = function() return 0.5 end,
            on_paid = w.on_paid, on_let = w.on_let, on_stop = w.on_stop, name_of = w.name_of, quote = w.quote, may_leave = w.may_leave })
        return c, r
    end
    -- Runs the game; when the game "stops" (w.dead) the run ends there, as a crash would.
    function w.run(c, r, seconds)
        local step = seconds > 200 and 5 or 1
        local left = seconds
        T.wait(0)                                   -- the test host stops a callback after 120 000 steps
        while left > 0 do
            local dt = math.min(step, left)
            c:sync()
            r:tick(dt)
            if w.dead then return false end
            left -= dt
        end
        return true
    end
    function w.logged(part)
        for _, n in ipairs(w.logs) do
            if string.find(n, part, 1, true) then return true end
        end
        return false
    end
    return w
end

local function let(w, id)
    local c, r = w.start()
    T.truthy(c:buy(id))
    for _ = 1, 4 do c:sync() end
    w.run(c, r, 1)
    T.truthy(r:offer(id))
    w.run(c, r, 130)
    T.equal(r:status(id).state, "let")
    return c, r
end

T.test("the game stops right after the bank paid: the rent is seen on the balance and never paid twice", function()
    local w = world(1000000)
    local c, r = let(w, "a")
    local money = w.money
    w.stop_after = true
    T.equal(w.run(c, r, Rentals.PERIOD + 5), false)         -- the crash
    T.equal(w.money, money + 2500)                          -- the bank had paid
    T.truthy(string.find(w.payload, ";2500;" .. money .. ";", 1, true))   -- the intent and the balance are on disk
    w.stop_after = false
    local c2, r2 = w.start()
    w.run(c2, r2, 30)
    T.equal(w.money, money + 2500)                          -- not paid again
    T.equal(w.credits, 1)
    local s = r2:status("a")
    T.equal(s.earned, 2500)
    T.equal(s.count, 1)
    T.equal(s.unsure, 0)
    T.equal(s.owed, 0)
    T.truthy(w.logged("VCL|RENT|RECOVERED|a#1|2500"))
    T.equal(r2:totals().income, 2500)
    T.equal(c2:history()[#c2:history()].kind, "T")
end)

T.test("the game stops after the bank paid and the balance moved since: the player is asked, nothing is paid by itself", function()
    local w = world(1000000)
    local c, r = let(w, "a")
    local money = w.money
    w.stop_after = true
    w.run(c, r, Rentals.PERIOD + 5)
    w.stop_after = false
    w.money -= 700                                          -- the player spent something before the next start
    local c2, r2 = w.start()
    w.run(c2, r2, 60)
    T.equal(w.credits, 1)
    T.equal(r2:status("a").unsure, 2500)
    T.equal(r2:status("a").earned, 0)
    T.truthy(w.logged("VCL|RENT|TO_VERIFY|a#1|2500"))
    T.truthy(r2:news() >= 1)
    -- the lease cannot be ended while a payment is unanswered (its amount would be lost)
    T.equal(select(2, r2:stop("a")), "verify_first")
    -- a further rent that falls due waits too: nothing goes to the bank before the answer
    w.run(c2, r2, Rentals.PERIOD)
    T.equal(w.credits, 1)
    T.equal(r2:status("a").owed, 2500)
    -- the player looks at BuckMe: it is there
    T.truthy(r2:resolve("a", true))
    T.equal(r2:status("a").unsure, 0)
    T.equal(r2:status("a").earned, 2500)
    w.run(c2, r2, 30)
    T.equal(w.credits, 2)                                   -- the following rent, once
    T.equal(w.money, money + 2500 - 700 + 2500)
    T.equal(select(2, r2:resolve("a", true)), "none")
end)

T.test("the game stops between the save and the bank call: the rent is not lost, the player claims it once", function()
    local w = world(1000000)
    local c, r = let(w, "a")
    local money = w.money
    w.stop_before = true
    T.equal(w.run(c, r, Rentals.PERIOD + 5), false)
    T.equal(w.money, money)                                 -- the bank was never reached
    w.stop_before = false
    local c2, r2 = w.start()
    w.run(c2, r2, 60)
    T.equal(w.money, money)                                 -- and nothing is paid without the player
    T.equal(r2:status("a").unsure, 2500)
    T.truthy(r2:resolve("a", false))                        -- "BuckMe does not show it"
    w.run(c2, r2, 30)
    T.equal(w.money, money + 2500)
    T.equal(w.credits, 1)
    T.equal(r2:status("a").earned, 2500)
    T.equal(r2:status("a").unsure, 0)
end)

T.test("a save that cannot be written keeps the rent owed and never reaches the bank", function()
    local w = world(1000000)
    local c, r = let(w, "a")
    local money = w.money
    w.save_fails = true
    w.run(c, r, Rentals.PERIOD + 5)
    T.equal(w.money, money)
    T.equal(w.credits, 0)
    T.equal(r:status("a").owed, 2500)
    w.save_fails = false
    w.run(c, r, Rentals.RETRY + 5)
    T.equal(w.money, money + 2500)
    T.equal(w.credits, 1)
end)

T.test("a lease from the first version keeps running after the update, with the same figures", function()
    local w = world(1000000)
    local c, r = let(w, "a")
    T.truthy(c:set_data("a", "rent", "1;let;1;9000;600;9000;0"))     -- what the save of 24 Dec holds
    local c2, r2 = w.start()
    w.run(c2, r2, 2)
    local s = r2:status("a")
    T.equal(s.tenant, Rentals.TENANTS[1])
    T.equal(s.rent, 9000)
    T.equal(s.earned, 9000)
    T.equal(c2:hold("a"), "rented")
    local money = w.money
    w.run(c2, r2, 605)
    T.equal(w.money, money + 9000)
    T.truthy(string.find(c2:get_data("a", "rent"), "^2;let;1;9000;") ~= nil)   -- written back in the new form
end)

T.test("ending a lease pays the waiting rent first; what the bank refuses is told as lost", function()
    local w = world(1000000)
    local c, r = let(w, "a")
    w.cap = w.money                                         -- BuckMe is full
    w.run(c, r, Rentals.PERIOD + 5)
    T.equal(r:status("a").owed, 2500)
    w.cap = w.money + 1000
    local ok, paid, lost = r:stop("a")
    T.truthy(ok)
    T.equal(paid, 1000)
    T.equal(lost, 1500)
    T.equal(r:status("a"), nil)
    T.truthy(c:can_enter("a"))
end)

T.test("totals outlive the lease and the sale; two homes and two games stay apart", function()
    local w = world(2000000)
    local c, r = let(w, "a")
    T.truthy(c:buy("b"))
    for _ = 1, 4 do c:sync() end
    T.truthy(r:offer("b"))
    w.run(c, r, 130)
    w.run(c, r, Rentals.PERIOD + 5)
    T.equal(r:summary().let, 2)
    T.equal(r:totals().income, 2500 + 1000)
    T.truthy(r:stop("a"))
    T.truthy(c:sell("a"))
    for _ = 1, 6 do c:sync() end
    w.run(c, r, 5)
    T.equal(c:owns("a"), false)
    T.equal(r:totals().income, 3500)                        -- still there after the sale
    local d = Menu.dashboard(c, r)
    T.equal(d.homes, 1)
    T.equal(d.let, 1)
    T.equal(d.occupancy, 100)
    T.equal(d.income, 3500)
    -- another save game (the player loads an older game): its own leases, its own totals
    local other = world(500000)
    local c3, r3 = other.start()
    other.run(c3, r3, 5)
    T.equal(r3:totals().income, 0)
    T.equal(r3:summary().let, 0)
end)

T.test("data of the whole game: saved, read back, bounded, and kept by an older reader", function()
    local w = world(1000000)
    local c = w.start()
    T.truthy(c:set_global("fin", "1;10;5"))
    T.equal(select(2, c:set_global("Bad Key", "x")), "bad_key")
    T.equal(select(2, c:set_global("fin", string.rep("x", 200))), "bad_value")
    T.equal(select(2, c:set_global("fin", "a\nb")), "bad_value")
    T.equal(c:get_global("fin"), "1;10;5")
    local c2 = w.start()
    T.equal(c2:get_global("fin"), "1;10;5")
    T.truthy(c2:set_global("fin", nil))
    T.equal(w.start():get_global("fin"), nil)
    -- put_global waits for the next save
    T.truthy(c2:put_global("x", "1"))
    T.equal(w.start():get_global("x"), nil)
    T.truthy(c2:buy("b"))
    for _ = 1, 4 do c2:sync() end
    T.equal(w.start():get_global("x"), "1")
end)

T.test("a new rent is saved with the lease, starts with the rent under way, and survives a restart", function()
    local w = world(1000000)
    local c, r = let(w, "a")
    local money = w.money
    T.equal(select(2, r:set_rent("b", 10)), "not_let")
    for _, bad in ipairs({ 0, -5, 10.5, 0 / 0, "x" }) do T.equal(select(2, r:set_rent("a", bad)), "bad_rent") end
    T.equal(r:set_rent("a", 3000, "works"), true)
    T.equal(r:set_rent("a", 3000, "works"), true)           -- asked twice by a caller that was cut: once
    T.equal(r:status("a").rent, 3000)
    local c2, r2 = w.start()
    w.run(c2, r2, 2)
    T.equal(r2:status("a").rent, 3000)
    T.equal(r2:lease("a").rent, 3000)
    w.run(c2, r2, r2:status("a").left + 5)
    T.equal(w.money, money + 3000)
    -- a save that fails leaves the former rent, in memory and later on the disk
    w.save_fails = true
    T.equal(select(2, r2:set_rent("a", 5000)), "save_failed")
    T.equal(r2:status("a").rent, 3000)
    w.save_fails = false
    w.run(c2, r2, 40)
    local c3, r3 = w.start()
    w.run(c3, r3, 1)
    T.equal(r3:status("a").rent, 3000)
    c3.job = { kind = "x" }
    T.equal(select(2, r3:set_rent("a", 5000)), "not_ready")
end)

T.test("a rent held back comes later, exactly once, through a restart and a second rent", function()
    local w = world(1000000)
    local c, r = let(w, "a")
    local money = w.money
    T.equal(select(2, r:delay("b", 100)), "not_let")
    T.equal(select(2, r:delay("a", 0)), "bad_delay")
    T.equal(r:delay("a", 300), true)
    T.equal(select(2, r:delay("a", 300)), "already")
    local c2, r2 = w.start()                                -- not written yet at that moment: asked again
    w.run(c2, r2, 1)
    if r2:lease("a").defer == 0 then T.equal(r2:delay("a", 300), true) end
    w.run(c2, r2, 1)
    c2, r2 = w.start()
    w.run(c2, r2, 1)
    T.equal(r2:lease("a").defer, 300)
    w.run(c2, r2, r2:status("a").left + 5)
    T.equal(w.money, money)                                 -- due, not paid
    local s = r2:status("a")
    T.equal(s.owed, 2500)
    T.equal(s.held, 2500)
    T.truthy(s.held_for > 200 and s.held_for <= 300)
    T.equal(select(2, r2:delay("a", 300)), "already")
    local c3, r3 = w.start()
    w.run(c3, r3, 100)
    T.equal(w.money, money)
    w.run(c3, r3, 340)
    T.equal(w.money, money + 2500)
    T.equal(r3:status("a").held, 0)
    T.equal(r3:status("a").owed, 0)
    T.equal(w.credits, 1)
    w.run(c3, r3, Rentals.PERIOD)
    T.equal(w.credits, 2)                                   -- the next one, on its day
    T.equal(w.money, money + 5000)
    -- never longer than a period
    T.equal(r3:delay("a", 99999), true)
    T.truthy(r3:lease("a").defer < Rentals.PERIOD)
end)

T.test("a rent held back while another waits, a crash in the middle, and the end of the lease: no dollar more or less", function()
    local w = world(1000000)
    local c, r = let(w, "a")
    local money = w.money
    w.cap = w.money                                         -- BuckMe is full: the first rent waits
    w.run(c, r, Rentals.PERIOD + 5)
    T.equal(r:status("a").owed, 2500)
    T.equal(r:delay("a", 400), true)
    w.run(c, r, r:status("a").left + 5)
    T.equal(r:status("a").owed, 5000)
    T.equal(r:status("a").held, 2500)
    w.cap = 10000000
    w.stop_after = true                                     -- the game stops right after the bank paid the first
    w.run(c, r, 30)
    w.stop_after = false
    T.equal(w.money, money + 2500)
    local asked = w.credits
    local c2, r2 = w.start()
    w.run(c2, r2, 2)
    T.equal(r2:status("a").earned, 2500)
    T.equal(r2:status("a").owed, 2500)
    T.equal(r2:status("a").held, 2500)
    T.equal(w.credits, asked)
    -- the lease ends before the day the tenant gave: he pays what he owes
    local ok, paid, lost = r2:stop("a")
    T.equal(ok, true)
    T.equal(paid, 2500)
    T.equal(lost, 0)
    T.equal(w.money, money + 5000)
end)

-- vcl_rentals as it was committed on 26 Dec 2026 (2332b67), its reader and its writer: a save goes from one to the other.
local Old = {}
do
    local function whole(v) return math.max(0, math.floor(tonumber(v) or 0)) end
    local function pct(v, default)
        local n = tonumber(v)
        if not n then return default end
        return math.max(0, math.min(100, math.floor(n)))
    end
    function Old.encode(h)
        return table.concat({ 2, h.state, h.tenant, whole(h.rent), whole(h.left), whole(h.earned), whole(h.owed),
            whole(h.seq), whole(h.paying), whole(h.before), whole(h.unsure), whole(h.age), whole(h.count),
            pct(h.sat, 80), pct(h.cond, 100), h.paused and 1 or 0 }, ";")
    end
    function Old.decode(text)
        if type(text) ~= "string" then return nil end
        local f = {}
        for part in string.gmatch(text, "[^;]+") do f[#f + 1] = part end
        if (f[1] ~= "1" and f[1] ~= "2") or (f[2] ~= "seeking" and f[2] ~= "let") or #f < 7 then return nil end
        local tenant = whole(f[3])
        if f[2] == "let" and (tenant < 1 or tenant > 12) then tenant = 1 end
        local h = { state = f[2], tenant = tenant, rent = math.max(1, whole(f[4])), left = whole(f[5]),
            earned = whole(f[6]), owed = whole(f[7]), seq = 0, paying = 0, before = 0, unsure = 0, age = 0, count = 0,
            sat = 80, cond = 100, paused = false }
        if f[1] == "2" then
            h.seq, h.paying, h.before, h.unsure = whole(f[8]), whole(f[9]), whole(f[10]), whole(f[11])
            h.age, h.count, h.sat, h.cond = whole(f[12]), whole(f[13]), pct(f[14], 80), pct(f[15], 100)
            h.paused = f[16] == "1"
        end
        return h
    end
end

T.test("the lease text goes from this version to the one before and back, a held rent included", function()
    local h = { state = "let", tenant = 7, rent = 2650, left = 700, earned = 9000, owed = 5300, seq = 4, paying = 0, before = 0,
        unsure = 0, age = 6100, count = 4, sat = 66, cond = 91, paused = false, defer = 0, held = 2650, hold = 240 }
    local text = Rentals.encode(h)
    T.equal(text, "2;let;7;2650;700;9000;5300;4;0;0;0;6100;4;66;91;0;0;2650;240")
    local old = Old.decode(text)
    for _, k in ipairs({ "state", "tenant", "rent", "left", "earned", "owed", "seq", "paying", "before", "unsure", "age", "count", "sat", "cond", "paused" }) do
        T.equal(old[k], h[k], k)
    end
    T.equal(old.owed, 5300)                                 -- the older version asks for the whole of it: early, never lost
    local back = Rentals.decode(Old.encode(old))
    T.equal(back.owed, 5300)
    T.equal(back.held, 0)                                   -- and it is not held a second time
    T.equal(back.defer, 0)
    h.held, h.hold = 0, 0
    T.equal(Rentals.encode(h), Old.encode(h))               -- without a late rent, the very same text
    h.defer = 200
    T.equal(Old.decode(Rentals.encode(h)).owed, 5300)
    T.equal(Rentals.decode(Rentals.encode(h)).defer, 200)
    T.equal(Rentals.decode("2;let;7;2650;700;9000;100;4;0;0;0;6100;4;66;91;0;0;2650;240").held, 100)    -- never more than is owed
end)

T.test("what other modules are told, once each, and an error in one of them never stops a rent", function()
    local w, told = world(1000000), {}
    w.on_let = function(id, i) table.insert(told, "let " .. id .. " " .. i) end
    w.on_stop = function(id, why) table.insert(told, "stop " .. id .. " " .. why) end
    w.on_paid = function(id, n, seq) table.insert(told, "paid " .. id .. " " .. n .. " " .. seq) error("broken") end
    w.name_of = function(_, i) return "Somebody " .. i end
    w.quote = function(id) return id == "a" and 4000.7 or nil end
    local c, r = let(w, "a")
    T.equal(r:quote("a"), 4000)
    T.equal(r:status("a").rent, 4000)
    T.equal(r:status("a").tenant, "Somebody 7")
    local money = w.money
    w.run(c, r, Rentals.PERIOD + 5)
    T.equal(w.money, money + 4000)
    T.truthy(w.logged("VCL|RENT|ERROR|"))
    T.equal(r:status("a").owed, 0)
    -- an unhappy tenant with something to settle does not leave
    w.stay = true
    r.may_leave = function() return not w.stay end
    r:adjust("a", { sat = -90 })
    w.run(c, r, 30)
    T.equal(r:rented("a"), true)
    w.stay = false
    w.run(c, r, 5)
    T.equal(r:rented("a"), false)
    T.equal(table.concat(told, ", "), "let a 7, paid a 4000 1, stop a unhappy tenant")
    T.truthy(r:offer("a"))
    T.truthy(r:stop("a"))                                   -- a listing nobody answered: nothing to tell
    T.equal(#told, 3)
end)
