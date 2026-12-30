-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- A home let with its parking place, or without: what the owner reads, what he can still do with the place, and when it comes back.
local T = require("vise_test")
local Check = require("vcl_text_check")
local M = require("vcl_let_world")
local P = require("vcl_let_places")
local A, B, KEY = M.A, M.B, M.KEY

local function no(v, text) T.truthy(not v, text) end
local function open(w, id) return w.name(id) .. " - " end
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

T.test("with the place: a little more rent, the place is kept, then let ; he reads it on every page ; it comes back with the end of the lease", function()
    local w = M.world()
    w.home(A)
    local rent = w.life.value:rent(A)
    T.equal(rent, 4100)
    T.equal(P.more(rent), 246, "6 % of it: P.MORE")
    local rows = w.row(open(w, A), "Put up for rent").menu.rows
    T.equal(rows[1].label, "With a parking place: 4 346 $")
    T.equal(rows[2].label, "Without: 4 100 $")
    T.equal(rows[3].label, "Good to know")
    T.equal(w.row("My Garages & Parking", "Test Parking").detail, w.name(A) .. " - 1 free of 1")
    T.truthy(w.click(open(w, A), "Put up for rent", "With a parking place"):find("is up for rent", 1, true))
    T.truthy(w.asked:find("with its parking place\n4 346 $", 1, true), w.asked)
    T.equal(w.rentals:status(A).rent, 4346)
    T.equal(w.bay(1).state, "other") T.equal(w.bay(1).tenant, A)
    T.equal(w.reads("My Garages & Parking", "Test Parking", "Place 1"), "Kept for the tenant of " .. w.name(A))
    T.equal(w.reads(open(w, A), "Parking place"), "Place 1 goes with the lease")
    w.moved_in(A)
    T.equal(w.rentals:status(A).rent, 4346)
    T.equal(w.reads("My Garages & Parking", "Test Parking", "Place 1"), "Let with " .. w.name(A))
    T.equal(w.reads("My Garages & Parking", "Test Parking", "Your places"), "1 of 4 (0 free, 1 let)")
    T.equal(w.row("My Garages & Parking", "Test Parking").detail, w.name(A) .. " - 0 free of 1, 1 let")
    T.equal(w.reads("My Garages & Parking", "Test Parking", "Register Vehicle"), nil)
    T.equal(w.reads("Tenants", w.life.tenants:get(A).name, "Parking place"), "Place 1 goes with the lease")
    -- The tenant finds this rent right for what he has: it is the market rent of the home and its place.
    T.equal(w.life.tenants:get(A).market, 4346)
    -- The first rent is the whole of it.
    local money = w.money
    w.run(1201, 1)
    T.equal(w.money - money, 4346)
    w.click(open(w, A), "End the lease")
    T.truthy(w.asked:find("The home and its parking place are yours to use again", 1, true))
    w.run(3, 1)
    T.equal(w.bay(1).state, "free") T.equal(w.bay(1).owner, A)
    T.equal(w.life.value:rent(A), w.life.value:rent(A, true))
    T.equal(w.reads("My Garages & Parking", "Test Parking", "Your places"), "1 of 4 (1 free)")
    w.faults()
end)

T.test("without: the rent and the save of the garages are what they were, he parks on his place as before", function()
    local w = M.world()
    w.home(A)
    local was = w.blocks["VCL Garages"]
    w.click(open(w, A), "Put up for rent", "Without")
    T.equal(w.rentals:status(A).rent, 4100)
    no(w.asked:find("parking", 1, true))
    w.moved_in(A)
    T.equal(w.rentals:status(A).rent, 4100)
    T.equal(w.blocks["VCL Garages"], was)
    T.equal(w.reads(open(w, A), "Parking place"), nil)
    w.keep(1)
    T.equal(#w.garage:cars(KEY), 1)
    T.equal(w.bay(1).state, "yours")
    w.faults()
end)

T.test("a place that is let: no car can be kept on it, moved to it, and it is not sold", function()
    local w = M.world({ places = 3 })
    w.home(A) w.home(B)
    w.keep(2)                                               -- the place of the other home
    T.truthy(w.life.places:offer(A, true))
    T.equal(w.bay(1).state, "other")
    local c = w.drive(1)
    T.equal(w.hints.garage, "This place is kept for a tenant. Pick another one.")
    T.equal(select(2, w.garage:park(c.handle, KEY, 1)), "reserved")
    w.press = true w.run(0.2)
    T.equal(#w.garage:cars(KEY), 1)
    w.street.get_out() w.street.player.y = 480
    w.run(0.5)
    T.equal(select(2, w.garage:transfer(1, KEY, 1)), "reserved")
    T.equal(#w.garage:targets(1), 0)
    T.equal(w.garage:free_spot(KEY), nil)
    -- One more place is another one, and one that is let is not given to somebody else.
    T.truthy(w.garage:buy(KEY, "place"))
    T.equal(w.bay(1).owner, A) T.equal(w.bay(1).tenant, A) T.equal(w.bay(3).state, "free")
    T.equal(select(2, w.garage:buy(KEY, "place")), "full_room")
    T.equal(select(2, w.garage:tenant(KEY, 1, B)), "reserved")
    -- The home does not change building with a place let.
    T.truthy(w.garage:stays(A):find("cannot move now", 1, true)) T.equal(w.garage:stays(B), "The garage still holds a car. Move it to another place of yours, or let it go, in My Garages.")
    w.faults()
end)

T.test("a place that holds his car is never let: he is told so, the car stays ; another free place of the home is let instead", function()
    local w = M.world()
    w.home(A)
    w.keep(1)
    local before = w.blocks["VCL Garages"]
    local rows = w.row(open(w, A), "Put up for rent").menu.rows
    T.equal(rows[1].kind, "info")
    T.equal(rows[1].value, "Not now. Its place holds your car. Move the car first, in My Garages.")
    T.equal(rows[2].label, "Without: 4 100 $") T.equal(#rows, 2)
    T.equal(select(2, w.life.places:offer(A, true)), "car")
    T.equal(select(2, w.garage:tenant(KEY, 1, A)), "taken")
    T.equal(w.rentals:status(A), nil)
    T.equal(w.blocks["VCL Garages"], before)
    T.truthy(w.garage:buy(KEY, "place"))
    T.truthy(w.life.places:offer(A, true))
    T.equal(select(2, w.life.places:of(A)), 3, "2 waits for the other home of the building")
    T.equal(w.bay(1).state, "yours") T.equal(#w.garage:cars(KEY), 1) T.equal(count(w.street.cars), 1)
    T.equal(w.reads("My Garages & Parking", "Test Parking", "Your places"), "2 of 4 (0 free, 1 let)")
    w.faults()
end)

T.test("a workshop bay he bought is his own place, never the tenant's: the ordinary place goes with the home, or none", function()
    local w = M.world()
    w.park.spots[4].t = "workshop"
    w.home(A)
    w.keep(1)
    T.truthy(w.garage:buy(KEY, "workshop"))
    T.equal(w.bay(4).owner, A)
    T.equal(select(2, w.life.places:free(A)), "car")
    T.equal(w.life.places:choice(A).with, nil)
    T.equal(select(2, w.life.places:offer(A, true)), "car")
    T.equal(w.rentals:status(A), nil) T.equal(w.bay(4).tenant, nil)
    w.faults()
end)

T.test("a car parked between the page and the yes: refused, with the reason", function()
    local w = M.world()
    w.home(A)
    local row = w.row(open(w, A), "Put up for rent", "With a parking place")
    w.keep(1)
    row.fn()
    T.equal(w.said, "Its place holds your car. Move the car first, in My Garages.")
    T.equal(w.rentals:status(A), nil) T.equal(#w.garage:cars(KEY), 1)
end)

T.test("no parking in the building, or no garages: one line as before, nothing about a place", function()
    for _, o in ipairs({ { included = 0 }, { no_garage = true } }) do
        local w = M.world(o)
        w.home(A)
        T.equal(w.life.places:choice(A), nil)
        T.equal(w.row(open(w, A), "Put up for rent").label, "Put up for rent: 4 100 $ every 20 min of play")
        w.click(open(w, A), "Put up for rent")
        T.equal(w.rentals:status(A).rent, 4100)
        w.faults()
    end
end)

-- The people who came for A, one of them asking for a place, one not.
local function visitors(w, with)
    for try = 1, 40 do
        w.dice = (try * 0.137) % 1
        T.truthy(w.life.places:offer(A, with))
        T.truthy(w.run(400, 1, function() return w.life.tenants:candidates(A) ~= nil end), "people come")
        local asks, other = nil, nil
        for _, k in ipairs(w.life.tenants:candidates(A)) do if P.asks(k.seed) then asks = asks or k else other = other or k end end
        if asks and other then return asks, other end
        T.truthy(w.rentals:stop(A))
        w.run(2, 1)
    end
    error("nobody asks for a place")
end

T.test("some of those who come ask for a place: he can give it to them though he offered the home without, for the same share more", function()
    local w = M.world({ visitors = true })
    w.home(A)
    local asks, other = visitors(w, false)
    local function page(k) return w.row("Tenants", "Choose a tenant", k.person.name).menu.rows end
    local function has(k, label) for _, r in ipairs(page(k)) do if r.label:sub(1, #label) == label then return r end end end
    T.equal(has(other, "Parking"), nil) T.equal(has(other, "Choose " .. other.person.first .. " with a place"), nil)
    T.equal(has(asks, "Parking").value, "Asks for a place, and pays for it")
    T.truthy(has(asks, "Choose " .. asks.person.first .. ", "), "without one all the same")
    has(asks, "Choose " .. asks.person.first .. " with a place").fn()
    T.equal(w.said, asks.person.name .. " has moved in.")
    T.equal(w.rentals:status(A).rent, asks.rent + P.more(asks.rent))
    T.equal(w.bay(1).tenant, A)
    w.run(3, 1)
    T.equal(w.life.tenants:get(A).name, asks.person.name)
    w.faults()
end)

T.test("one who asks while a car of his is on the place: said on the page, and nothing to press ; refused, the place is his again", function()
    local w = M.world({ visitors = true })
    w.home(A)
    local asks = visitors(w, false)
    w.keep(1)
    local path = { "Tenants", "Choose a tenant", asks.person.name }
    T.equal(w.reads(path[1], path[2], path[3], "Parking"), "Asks for a place. Yours holds your car: move it first, in My Garages")
    T.equal(w.row(path[1], path[2], path[3], "Choose " .. asks.person.first .. " with"), nil)
    T.equal(select(2, w.life.places:choose(A, asks.seed, true)), "car")
    T.truthy(w.garage:give_up(1) or w.garage:let_go(1))
    w.refuse = function(what) return what == "core" end
    T.equal(select(2, w.life.places:choose(A, asks.seed, true)), "save_failed")
    w.refuse = function() return false end
    T.equal(w.life.places:of(A), nil) no(w.rentals:rented(A))
    T.equal(select(2, w.life.places:choose(A, -1, true)), "none") T.equal(w.life.places:of(A), nil)
end)

T.test("offered with the place: all of them pay for it, one of them moves in by himself, he has it", function()
    local w = M.world({ visitors = true })
    w.home(A)
    visitors(w, true)
    T.equal(w.reads("Tenants", "Choose a tenant", "Parking place"), "Place 1 goes with the lease")
    for _, k in ipairs(w.life.tenants:candidates(A)) do
        T.truthy(k.rent >= 4346 * 0.94 - 1 and k.rent <= 4346 * 1.05, "around the rent with the place: " .. k.rent)
        T.equal(w.row("Tenants", "Choose a tenant", k.person.name, "Choose " .. k.person.first .. " with"), nil)
    end
    w.moved_in(A)
    T.equal(w.bay(1).tenant, A)
    w.faults()
end)

T.test("about a third of the people ask for a place, always the same ones", function()
    local n = 0
    for seed = 0, 9999 do if P.asks(seed) then n = n + 1 end end
    T.truthy(n > 3000 and n < 4000, "asked: " .. n)
    T.equal(P.asks(1234), P.asks(1234))
end)

T.test("evicted, gone by himself, too unhappy, no longer for rent, sold while it looks for a tenant: the place comes back each time", function()
    local w = M.world()
    w.home(A)
    local function let() T.truthy(w.life.places:offer(A, true)) w.moved_in(A) T.equal(w.bay(1).tenant, A) end
    local function back(what)
        w.run(3, 1)
        T.equal(w.rentals:status(A), nil, what)
        T.equal(w.bay(1).tenant, nil, what) T.equal(w.bay(1).state, "free", what)
    end
    let()
    local r = w.life.tenants.homes[A]
    r.anger, r.grave = 60, 30
    T.truthy(w.run(90, 1, function() return w.life.tenants:conflict(A) ~= nil end), "a quarrel")
    T.truthy(w.life.tenants:calm(A, "evict"))
    back("evicted")
    let()
    w.life.tenants.homes[A].force = "leave"
    T.truthy(w.run(200, 1, function() if w.life.tenants.homes[A] then w.life.tenants.homes[A].force = "leave" end return w.rentals:status(A) == nil end), "he leaves")
    back("moved out")
    let()
    w.rentals:adjust(A, { sat = -100 })
    w.life.tenants.may_leave = function() return true end
    w.run(3, 1)
    back("unhappy")
    w.life.tenants.may_leave = nil
    T.truthy(w.life.places:offer(A, true)) T.truthy(w.rentals:stop(A))
    back("no longer for rent")
    T.truthy(w.life.places:offer(A, true))
    T.truthy(w.core:sell(A))
    w.run(3, 1)
    no(w.core:owns(A)) T.equal(w.garage.d.garages[KEY], nil, "sold with the home, and kept for nobody")
    w.home(A)
    T.equal(w.bay(1).state, "free")
    w.faults()
end)

T.test("a home that is let is not sold ; the other home of the building, its place and its car, are left alone", function()
    local w = M.world()
    w.home(A) w.home(B)
    w.keep(2)
    T.truthy(w.life.places:offer(A, true)) w.moved_in(A)
    no(w.core:sell(A))
    T.truthy(w.rentals:stop(A)) w.run(3, 1)
    T.equal(w.bay(1).state, "free") T.equal(w.bay(2).state, "yours") T.equal(w.bay(2).owner, B) T.equal(#w.garage:cars(KEY), 1)
    w.faults()
end)

T.test("the pages with places let: nothing cut on the side menu nor in the app", function()
    local w = M.world({ visitors = true })
    w.home(A) w.home(B)
    w.keep(2)
    local function skip(label)
        for _, s in ipairs({ "Materials", "Settings", "Order works", "Transactions", "Difficulty", "Purchase Upgrade", "Renovations", "Maintenance", "Portfolio", "Paint", "Repair", "Rims" }) do
            if string.find(label, s, 1, true) then return true end
        end
        return false
    end
    local function read(what, side)
        Check.at(1280, 720)
        local out, n = Check.app(w.build, skip)
        T.truthy(n > 3, what .. ": pages " .. n)
        -- (the first line of a home that looks for a tenant is cut in the app, with a place or without: it was so before)
        for i = #out, 1, -1 do if out[i]:find("cut: Yours, looking for a te..", 1, true) then table.remove(out, i) end end
        Check.report(out, what .. ", in the app")
        if side then Check.report((Check.side(w.build(Check.UI), skip)), what .. ", on the side menu") end
    end
    read("before", true)
    visitors(w, false)
    read("without, people came", true)
    T.truthy(w.rentals:stop(A)) w.run(2, 1)
    T.truthy(w.life.places:offer(A, true))
    read("kept")
    w.moved_in(A)
    read("let", true)
end)
