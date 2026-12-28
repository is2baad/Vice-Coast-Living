-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL incidents under the real Luau, second part: interrupted payments, the switch, the text, the inbox.
-- (Two files: the test host has a budget of instructions per file.)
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

T.test("the game stops right after the bank took the money: seen on the balance, recorded, never taken twice", function()
    local w, c, r, i = leak()
    local money = w.money
    w.stop_after = true
    i:repair("a", "contractor")
    T.equal(w.money, money - 400)
    w.stop_after = false
    local c2, r2, i2 = w.start()
    w.run(c2, r2, i2, 5)
    T.equal(w.debits, 1)
    T.equal(w.money, money - 400)
    T.equal(i2:list()[1].state, "booked")                   -- paid: the order stands
    T.equal(select(2, i2:repair("a", "contractor")), "booked")
    T.equal(r2:totals().expenses, 400)
    T.truthy(w.logged("VCL|INC|RECOVERED|a#1|400"))
    w.run(c2, r2, i2, Incidents.DAY)
    T.equal(i2:count(), 0)
    T.equal(r2:totals().expenses, 400)
    T.equal(w.debits, 1)
end)

T.test("the game stops during the payment and the balance moved since: the player says what BuckMe shows", function()
    local w, c, r, i = leak()
    local money = w.money
    w.stop_before = true
    i:repair("a", "contractor")
    T.equal(w.money, money)                                 -- the bank was never reached
    w.stop_before = false
    local c2, r2, i2 = w.start()
    w.run(c2, r2, i2, 5)
    T.equal(i2:list()[1].state, "unsure")
    T.equal(select(2, i2:repair("a", "contractor")), "verify_first")   -- no second debit before the answer
    T.equal(w.debits, 0)
    T.truthy(i2:resolve("a", false))                        -- "BuckMe does not show it"
    T.equal(i2:list()[1].state, "open")
    T.truthy(i2:repair("a", "contractor"))
    T.equal(w.debits, 1)
    T.equal(w.money, money - 400)
end)

T.test("switched off: no new incident, the open one stays until repaired; the switch is kept with the game", function()
    local w, c, r, i = leak()
    T.equal(i:enabled(), true)
    T.truthy(i:set_enabled(false))
    T.truthy(i:repair("a", "contractor"))
    w.run(c, r, i, Incidents.MAX_GAP * 2)
    T.equal(i:count(), 0)
    local c2, r2, i2 = w.start()
    w.run(c2, r2, i2, 5)
    T.equal(i2:enabled(), false)
    T.truthy(i2:set_enabled(true))
    w.run(c2, r2, i2, Incidents.MAX_GAP + 10)
    T.equal(i2:count(), 1)
end)

T.test("a damaged incident text is ignored; the text is short", function()
    local text = Incidents.encode({ uid = 12, type = "leak", state = "open", age = 640.5, cost = 4050, snooze = 0,
        paying = 0, before = 0, minded = true })
    T.equal(text, "1;12;leak;open;640;4050;0;0;0;1")
    T.equal(Incidents.decode(text).minded, true)
    T.equal(Incidents.decode("1;12;meteor;open;1;1;0;0;0;0"), nil)
    T.equal(Incidents.decode("1;12;leak;gone;1;1;0;0;0;0"), nil)
    T.equal(Incidents.decode("2;12;leak;open;1;1;0;0;0;0"), nil)
    T.equal(Incidents.decode("rubbish"), nil)
    T.equal(Incidents.decode(nil), nil)
end)

-- The phone pages, with a fake menu library.
local function ui(w)
    w.answer = true
    return {
        info = function(label, value) return { kind = "info", label = label, value = value } end,
        action = function(label, fn) return { kind = "action", label = label, fn = fn } end,
        toggle = function(label, value, fn) return { kind = "toggle", label = label, value = value, fn = fn } end,
        submenu = function(label, menu) return { kind = "submenu", label = label, menu = menu } end,
        menu = function(title, rows) return { title = title, rows = rows } end,
        confirm = function(title, body, fn) w.asked = { title = title, body = body } fn(w.answer) end,
        notify = function(text) table.insert(w.notes, text) end,
        close_all = function() end,
    }
end
local function find(menu, kind, part)
    for _, row in ipairs(menu.rows) do
        if row.kind == kind and string.find(row.label, part, 1, true) then return row end
    end
    return nil
end

T.test("the inbox shows the tenant's message and the four answers; paying asks first", function()
    local w, c, r, i = leak()
    local UI = ui(w)
    local gps = {}
    local act = { rentals = r, incidents = i, waypoint = function(_, name) table.insert(gps, name) end }
    local menu = Menu.build(c, UI, nil, act)
    local inbox = find(menu, "submenu", "Inbox (1)").menu
    local msg = find(inbox, "submenu", "Water leak - Capri Villa").menu
    T.equal(find(msg, "info", "From").value, Rentals.TENANTS[7] .. ", Capri Villa")
    T.equal(find(msg, "info", "Problem").value, "Water leak (Urgent)")
    T.truthy(string.find(find(msg, "info", "Message").value, "There's a water leak in the bathroom.", 1, true))
    T.truthy(find(msg, "action", "Send a contractor: 400 $"))
    T.truthy(find(msg, "action", "Repair it myself: 75 $ in parts"))
    T.truthy(find(msg, "action", "Remind me later"))
    find(msg, "action", "Set GPS").fn()
    T.equal(gps[1], "Capri Villa")
    -- "repair it myself" away from the home sets the GPS and takes nothing
    local money = w.money
    find(msg, "action", "Repair it myself").fn()
    T.equal(w.money, money)
    T.equal(gps[2], "Capri Villa")
    T.truthy(w.said("Go to Capri Villa first"))
    -- "No" to the quote: nothing is taken
    w.answer = false
    find(msg, "action", "Send a contractor").fn()
    T.equal(w.asked.title, "Send a contractor?")
    T.truthy(string.find(w.asked.body, "400 $ will be taken from BuckMe.", 1, true))
    T.equal(w.money, money)
    w.answer = true
    find(msg, "action", "Send a contractor").fn()
    T.equal(w.money, money - 400)
    T.truthy(w.said("Repair done at Capri Villa. Invoice: 400 $ paid from BuckMe."))
    w.run(c, r, i, Incidents.DAY + 1)                       -- he takes a day
    menu = Menu.build(c, UI, nil, act)
    T.equal(find(menu, "submenu", "Inbox"), nil)             -- nothing left to deal with
    T.equal(find(find(menu, "submenu", "Portfolio").menu, "info", "Repairs and works so far").value, "400 $")
    -- the settings page switches the system
    find(find(menu, "submenu", "Settings").menu, "toggle", "Incidents and repairs").fn(false)
    T.equal(i:enabled(), false)
end)
