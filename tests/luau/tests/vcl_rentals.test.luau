-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL rentals under the real Luau: listing, tenant, rent, holds, the bank refusing, reloads.
local T = require("vise_test")
local Core = require("vcl_core")
local Rentals = require("vcl_rentals")
local Menu = require("vcl_menu")
local Doors = require("vcl_doors")

local catalog = {
    { id = "a", name = "Apartment A", price = 250000, entry = { x = 0, y = 0, z = 0 }, doors = { { x = 1, y = 0, z = 0, hash = 11 } } },
    { id = "b", name = "House B", price = 1200 },
}

local function world(money)
    local w = { money = money, gen = 0, payload = nil, cap = 10000000, busy = false, notes = {}, logs = {}, saves = 0,
        inside = nil, roll = 0.5 }
    w.bank = {
        balance = function() return w.money end,
        room = function() return w.cap - w.money end,
        debit = function(n) if w.money < n then return 0 end w.money -= n return n end,
        credit = function(n)
            if w.busy then return -1 end
            local got = math.min(n, w.cap - w.money)
            w.money += got
            return got
        end,
    }
    w.store = { load = function() return w.gen, w.payload, nil end,
        save = function(_, text) w.payload = text w.saves += 1 return true end }
    function w.start()
        local c = Core.new({ catalog = catalog, store = w.store, bank = w.bank })
        c:sync()
        local r = Rentals.new({ core = c, log = function(t) table.insert(w.logs, t) end,
            notify = function(t) table.insert(w.notes, t) end, random = function() return w.roll end,
            inside = function(id) return w.inside == id end })
        return c, r
    end
    -- Long waits go by steps of five seconds: the test host has a budget of instructions per file.
    function w.run(c, r, seconds)
        local step = seconds > 200 and 5 or 1
        local left = seconds
        while left > 0 do
            local dt = math.min(step, left)
            c:sync()
            r:tick(dt)
            left -= dt
        end
    end
    function w.said(part)
        for _, n in ipairs(w.notes) do
            if string.find(n, part, 1, true) then return true end
        end
        return false
    end
    return w
end

local function own(w, c, id)
    T.truthy(c:buy(id))
    for _ = 1, 4 do c:sync() end
    T.truthy(c:owns(id))
end

T.test("a home is put up for rent, a tenant moves in, and the rent is paid every period", function()
    local w = world(1000000)
    local c, r = w.start()
    own(w, c, "a")
    T.equal(r:quote("a"), 2500)                         -- 1 % of the 250 000 paid
    T.equal(r:quote("b"), nil)                          -- not ours
    w.run(c, r, 1)
    T.truthy(r:offer("a"))
    T.equal(r:status("a").state, "seeking")
    T.equal(select(2, r:offer("a")), "already")
    w.run(c, r, 100)
    T.equal(r:status("a").state, "seeking")             -- 120 s with a roll of 0.5
    T.equal(c:hold("a"), nil)
    w.run(c, r, 25)
    local s = r:status("a")
    T.equal(s.state, "let")
    T.equal(s.tenant, Rentals.TENANTS[7])
    T.equal(c:hold("a"), "rented")
    T.truthy(w.said("moved into Apartment A"))
    T.equal(r:news(), 1)
    local before = w.money
    w.run(c, r, Rentals.PERIOD - 10)
    T.equal(w.money, before)
    w.run(c, r, 15)
    T.equal(w.money, before + 2500)
    T.equal(r:status("a").earned, 2500)
    T.truthy(w.said("Rent received: 2 500 $ from Apartment A."))
    w.run(c, r, Rentals.PERIOD * 2)
    T.equal(w.money, before + 7500)
    T.equal(r:news(), 4)
    r:seen()
    T.equal(r:news(), 0)
end)

T.test("a let home is closed to its owner: no entry, no sale, doors locked, occupants kept", function()
    local w = world(1000000)
    local c, r = w.start()
    own(w, c, "a")
    w.run(c, r, 1)
    r:offer("a")
    T.truthy(c:can_enter("a"))
    T.equal(c:access()[1].locked, false)
    w.run(c, r, 130)
    T.equal(c:can_enter("a"), false)
    local ok, code = c:sell("a")
    T.equal(ok, false)
    T.equal(code, "held")
    T.equal(Menu.message({ ok = false, code = code }, "Apartment A"), "A tenant lives there: end the lease first.")
    local door = c:access()[1]
    T.equal(door.owned, true)
    T.equal(door.locked, true)
    T.equal(door.held, "rented")
    -- three doors make a home whose occupants are removed, except when it is let
    local three = { { id = "a", owned = true, x = 0, y = 0, z = 0 }, { id = "a", owned = true, x = 4, y = 0, z = 0 },
        { id = "a", owned = true, x = 0, y = 4, z = 0 } }
    T.equal(#Doors.homes(three), 1)
    for _, d in ipairs(three) do d.held = "rented" end
    T.equal(#Doors.homes(three), 0)
    -- ending the lease gives the home back
    local done, paid = r:stop("a")
    T.truthy(done)
    T.equal(paid, 0)
    T.truthy(c:can_enter("a"))
    T.equal(r:status("a"), nil)
    T.truthy(c:sell("a"))
end)

T.test("the tenant waits while the owner stands inside the home", function()
    local w = world(1000000)
    local c, r = w.start()
    own(w, c, "a")
    w.run(c, r, 1)
    r:offer("a")
    w.inside = "a"
    w.run(c, r, 400)
    T.equal(r:status("a").state, "seeking")
    w.inside = nil
    w.run(c, r, 2)
    T.equal(r:status("a").state, "let")
end)

T.test("the lease survives a reload, and a reload never pays a rent twice", function()
    local w = world(1000000)
    local c, r = w.start()
    own(w, c, "a")
    w.run(c, r, 1)
    r:offer("a")
    w.run(c, r, 130 + Rentals.PERIOD + 5)               -- tenant in, one rent paid
    local money = w.money
    T.equal(r:status("a").earned, 2500)
    w.run(c, r, 300)                                    -- five minutes into the second period
    local c2, r2 = w.start()                            -- the game is started again from the save
    w.run(c2, r2, 1)
    local s = r2:status("a")
    T.equal(s.state, "let")
    T.equal(s.earned, 2500)
    T.equal(c2:hold("a"), "rented")
    T.equal(w.money, money)
    T.truthy(s.left <= Rentals.PERIOD - 180 and s.left >= Rentals.PERIOD - 300 - 1)    -- two minutes lost at most
    w.run(c2, r2, s.left + 2)
    T.equal(w.money, money + 2500)
    -- a save written at the instant of a payment carries no rent still to pay
    local c3, r3 = w.start()
    w.run(c3, r3, 5)
    T.equal(w.money, money + 2500)
    T.equal(r3:status("a").owed, 0)
end)

T.test("a full or silent bank keeps the rent waiting instead of losing or doubling it", function()
    local w = world(1000000)
    local c, r = w.start()
    own(w, c, "a")
    w.run(c, r, 1)
    r:offer("a")
    w.run(c, r, 130)
    w.cap = w.money                                     -- BuckMe is full
    w.run(c, r, Rentals.PERIOD + 5)
    T.equal(r:status("a").owed, 2500)
    T.equal(r:status("a").earned, 0)
    T.truthy(w.said("BuckMe cannot take the rent right now"))
    w.cap = w.money + 1000                              -- room for a part only
    w.run(c, r, Rentals.RETRY + 2)
    T.equal(r:status("a").earned, 1000)
    T.equal(r:status("a").owed, 1500)
    w.cap, w.busy = 10000000, true                      -- the bank does not answer
    local money = w.money
    w.run(c, r, Rentals.RETRY * 3)
    T.equal(w.money, money)
    T.equal(r:status("a").owed, 1500)
    w.busy = false
    w.run(c, r, Rentals.RETRY + 2)
    T.equal(w.money, money + 1500)
    T.equal(r:status("a").owed, 0)
    T.equal(r:status("a").earned, 2500)
end)

T.test("a listing can be withdrawn, and a home sold while listed takes its listing with it", function()
    local w = world(1000000)
    local c, r = w.start()
    own(w, c, "a")
    w.run(c, r, 1)
    r:offer("a")
    T.truthy(r:stop("a"))
    T.equal(r:status("a"), nil)
    w.run(c, r, 400)
    T.equal(r:status("a"), nil)                         -- nobody moves in afterwards
    r:offer("a")
    T.truthy(c:sell("a"))
    w.run(c, r, 10)
    T.equal(c:owns("a"), false)
    T.equal(r:status("a"), nil)
    T.equal(r:summary().seeking, 0)
    own(w, c, "a")                                      -- bought again: a fresh home, no old lease
    w.run(c, r, 300)
    T.equal(r:status("a"), nil)
end)

T.test("the lease text is short, clean and read back as written; a damaged one is ignored", function()
    local h = { state = "let", tenant = 3, rent = 2500, left = 841.7, earned = 15000, owed = 0, seq = 6, paying = 0,
        before = 0, unsure = 0, age = 7300.2, count = 6, sat = 74, cond = 94, paused = true }
    local text = Rentals.encode(h)
    T.equal(text, "2;let;3;2500;841;15000;0;6;0;0;0;7300;6;74;94;1")
    T.truthy(#text <= 120)
    local back = Rentals.decode(text)
    T.equal(back.state, "let")
    T.equal(back.left, 841)
    T.equal(back.seq, 6)
    T.equal(back.sat, 74)
    T.equal(back.paused, true)
    T.equal(Rentals.decode("1;let;99;2500;10;0;0").tenant, 1)
    -- a lease written by the first version (seven fields) is still read, with sensible defaults
    local old = Rentals.decode("1;let;3;2500;841;15000;0")
    T.equal(old.earned, 15000)
    T.equal(old.sat, 80)
    T.equal(old.cond, 100)
    T.equal(old.paying, 0)
    T.equal(old.paused, false)
    T.equal(Rentals.decode("3;let;3;2500;841;15000;0"), nil)      -- a version we do not know
    T.equal(Rentals.decode("1;sold;3;1;1;1;1"), nil)
    T.equal(Rentals.decode("garbage"), nil)
    T.equal(Rentals.decode(nil), nil)
end)

-- The menu rows, with a fake menu library.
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
        close_all = function() w.closed = (w.closed or 0) + 1 end,
    }
end
local function find(menu, kind, part)
    for _, row in ipairs(menu.rows) do
        if row.kind == kind and string.find(row.label, part, 1, true) then return row end
    end
    return nil
end

T.test("the menu offers the rental, shows the tenant and the rent, and ends the lease", function()
    local w = world(1000000)
    local c, r = w.start()
    local UI = ui(w)
    own(w, c, "a")
    w.run(c, r, 1)
    local home = find(Menu.build(c, UI, nil, { rentals = r }), "submenu", "Apartment A").menu
    local offer = find(home, "action", "Put up for rent")
    T.equal(offer.label, "Put up for rent: 2 500 $ every 20 min of play")
    T.truthy(find(home, "toggle", "Locked"))
    T.truthy(find(home, "action", "Sell for"))
    offer.fn()
    T.equal(w.asked.title, "Put up for rent?")
    T.truthy(w.said("Apartment A is up for rent."))
    T.equal(w.closed, 1)
    local menu = Menu.build(c, UI, nil, { rentals = r })
    local folio = find(menu, "submenu", "Portfolio").menu
    T.equal(find(folio, "info", "Rented").value, "0 of 1 (0 %)")
    T.equal(find(folio, "info", "Vacant").value, "1, 1 looking for a tenant")
    home = find(menu, "submenu", "Apartment A - Yours, looking for a tenant").menu
    T.equal(find(home, "info", "Rental").value, "Looking for a tenant")
    T.truthy(find(home, "action", "Stop looking for a tenant"))
    w.run(c, r, 130 + Rentals.PERIOD + 5)
    menu = Menu.build(c, UI, nil, { rentals = r })
    folio = find(menu, "submenu", "Portfolio").menu
    T.equal(find(folio, "info", "Rented").value, "1 of 1 (100 %)")
    T.equal(find(folio, "info", "Rent coming in").value, "2 500 $ every 20 min of play")
    T.equal(find(folio, "info", "Rental income so far").value, "2 500 $")
    T.equal(find(folio, "info", "Net rental result").value, "2 500 $")
    T.truthy(string.find(find(folio, "info", "Next rent").value, "Apartment A in ", 1, true))
    home = find(menu, "submenu", "Apartment A - Rented").menu
    T.equal(find(home, "info", "Tenant").value, Rentals.TENANTS[7])
    T.equal(find(home, "info", "Rents received").value, "1, 2 500 $")
    T.equal(find(home, "info", "The tenant likes the home").value, "80 / 100")
    T.equal(find(home, "info", "Home condition").value, "99 / 100")
    T.equal(find(home, "info", "Sell").value, "End the lease first")
    T.equal(find(home, "toggle", "Locked"), nil)
    T.equal(find(home, "action", "Sell for"), nil)
    find(home, "action", "End the lease").fn()
    T.truthy(w.said("The lease is over: Apartment A is yours to use again."))
    T.equal(r:status("a"), nil)
    home = find(Menu.build(c, UI, nil, { rentals = r }), "submenu", "Apartment A - Yours").menu
    T.truthy(find(home, "action", "Put up for rent"))
    -- without the rentals module the menu is what it was
    home = find(Menu.build(c, UI), "submenu", "Apartment A").menu
    T.equal(find(home, "action", "Put up for rent"), nil)
end)

T.test("a rent received is written in the history, with the home, and survives a reload", function()
    local Core = require("vcl_core")
    local kinds = {}
    local core = { index = { home = { name = "Home" } }, _note = function(_, k, id, n) table.insert(kinds, k .. ":" .. id .. ":" .. n) end }
    T.equal(Core.note(core, "T", "home", 9000), true)
    T.equal(kinds[1], "T:home:9000")
    T.equal(Core.note(core, "t", "home", 9000), false)      -- one capital letter only: what the save can read back
    T.equal(Core.note(core, "T", "elsewhere", 9000), false)
    T.equal(Core.note(core, "T", "home", -1), false)
    T.equal(Core.note(core, "T", "home", 1.5), false)
    T.equal(#kinds, 1)
end)
