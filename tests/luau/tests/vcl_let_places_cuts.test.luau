-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- A home let with its parking place, when things go wrong: a game cut at each write, another save, blocks that cannot be read or written.
local T = require("vise_test")
local G = require("vcl_garage")
local M = require("vcl_let_world")
local P = require("vcl_let_places")
local A, B, KEY, NAME, OLD, older, sound = M.A, M.B, M.KEY, G.SAVE_NAMES[1], M.OLD, M.older, M.sound

T.test("the game stops at each write of a lease with its place, from the offer to the end: nothing half done stays, no car, no dollar lost", function()
    local cuts, w = 0, older()
    T.truthy(w.rentals:stop(A)) w.run(2, 1)
    local list = w.cuts(function()
        T.truthy(w.life.places:offer(A, true))
        w.run(1)
        w.moved_in(A)
        T.truthy(w.rentals:stop(A))
        w.run(3, 1)
        T.truthy(w.life.places:offer(A, false))
        w.run(2, 1)
        T.truthy(w.rentals:stop(A))
    end)
    T.truthy(#list >= 8, "moments: " .. #list)
    for i, s in ipairs(list) do
        w.rewind(s)
        w.life.incidents.next_in = 1e9
        w.run(4, 1)
        sound(w, 1, "moment " .. i .. ", after " .. s.what)
        T.equal(w.money, s.money)
        T.equal(w.bay(1).state, "yours")
        cuts = cuts + 1
    end
    T.equal(cuts, #list)
    w.faults()
end)

T.test("the game stops as he chooses one who asks for a place: the lease is his, by his name, or there is none and the place is free", function()
    local w = M.world({ visitors = true })
    w.home(A)
    local asks = nil
    for try = 1, 40 do
        w.dice = (try * 0.137) % 1
        T.truthy(w.life.places:offer(A, false))
        T.truthy(w.run(400, 1, function() return w.life.tenants:candidates(A) ~= nil end))
        for _, k in ipairs(w.life.tenants:candidates(A)) do if P.asks(k.seed) then asks = asks or k end end
        if asks then break end
        T.truthy(w.rentals:stop(A)) w.run(2, 1)
    end
    local list = w.cuts(function() T.truthy(w.life.places:choose(A, asks.seed, true)) end)
    local let = 0
    for i, s in ipairs(list) do
        w.rewind(s)
        w.life.incidents.next_in = 1e9
        w.run(3, 1)
        local at = "moment " .. i .. ", after " .. s.what
        if w.rentals:rented(A) then
            let = let + 1
            T.equal(w.life.tenants:get(A).name, asks.person.name, at)
            T.equal(w.rentals:status(A).rent, asks.rent + P.more(asks.rent), at)
            T.equal(w.bay(1).tenant, A, at)
        end
    end
    T.truthy(let >= 1 and let < #list, "let " .. let .. " times of " .. #list)
    w.faults()
end)

T.test("another save is loaded: the place is let there or free there, as that save has it", function()
    local w = older()
    T.truthy(w.rentals:stop(A)) w.run(2, 1)
    local free = w.snap()
    T.truthy(w.life.places:offer(A, true)) w.moved_in(A)
    w.life.store:flush()
    local let = w.snap()
    for _, s in ipairs({ free, let, free, let }) do
        w.text, w.blocks, w.money, w.gen = s.text, table.clone(s.blocks), s.money, w.gen + 1
        w.run(4, 1)
        T.equal(w.bay(3).tenant, s == let and A or nil)
        T.equal(w.rentals:rented(A), s == let)
        sound(w, 1, "after a load")
    end
    w.faults()
end)

T.test("the block of the garages is damaged: nothing is written over it, the leases go on, no place is offered", function()
    local bad = OLD.garages:gsub("remote%.1:1", "remote.1:9")
    local w = older(function(v) v.blocks[NAME] = bad end)
    T.equal(w.garage.broken, true)
    T.equal(w.life.places:choice(A), nil) T.equal(w.life.places:of(A), nil)
    T.equal(w.rentals:status(A).rent, 4100)
    T.truthy(w.rentals:stop(A)) w.run(2, 1)
    T.equal(w.row(w.name(A) .. " - ", "Put up for rent").kind, "action", "as in a home without a parking")
    T.truthy(select(1, w.life.places:offer(A, false)))
    w.run(30, 1)
    T.equal(w.blocks[NAME], bad)
    w.faults()
end)

T.test("the lease of a home let with its place cannot be read any more: the home is his again, and so is the place", function()
    local w = older()
    T.truthy(w.rentals:stop(A)) w.run(2, 1)
    T.truthy(w.life.places:offer(A, true)) w.moved_in(A)
    w.text = w.text:gsub("D|remote%.1|rent|[^\n]*", "D|remote.1|rent|9;x")
    w.start()
    w.run(4, 1)
    T.equal(w.rentals:status(A), nil) T.equal(w.bay(3).state, "free") T.equal(w.bay(1).state, "yours")
    w.faults()
end)

T.test("the save refuses: the home is not put up for rent, nothing is kept ; at the end of a lease the place is asked back until it is written", function()
    local w = older()
    T.truthy(w.rentals:stop(A)) w.run(2, 1)
    w.refuse = function(what) return what == NAME end
    T.equal(select(2, w.life.places:offer(A, true)), "save_failed")
    T.equal(w.rentals:status(A), nil) T.equal(w.bay(3).state, "free")
    w.click(w.name(A) .. " - ", "Put up for rent", "With a parking place")
    T.equal(w.said, "The game could not save. Nothing was changed. Try again in a moment.")
    w.refuse = function(what) return what == "core" end
    T.equal(select(2, w.life.places:offer(A, true)), "save_failed")
    T.equal(w.rentals:status(A), nil) T.equal(w.bay(3).state, "free")
    w.refuse = function() return false end
    w.run(12, 1)
    T.truthy(w.life.places:offer(A, true)) w.moved_in(A)
    w.refuse = function(what) return what == NAME end
    T.truthy(w.rentals:stop(A))
    w.run(30, 1)
    T.equal(w.bay(3).tenant, A, "not written yet: still told as the save has it")
    w.refuse = function() return false end
    w.run(12, 1)
    T.equal(w.bay(3).state, "free")
    sound(w, 1, "at the end")
    w.faults()
end)

T.test("a place that is no longer in the plan of the parking comes back too", function()
    local w = older()
    T.truthy(w.rentals:stop(A)) w.run(2, 1)
    T.truthy(w.life.places:offer(A, true)) w.moved_in(A)
    local spots = w.park.spots
    w.park.spots = { spots[1], spots[2] }
    w.run(2, 1)
    T.truthy(w.rentals:stop(A)) w.run(3, 1)
    T.equal(w.garage.d.garages[KEY].let[3], nil)
    w.park.spots = spots
    w.run(2, 1)
    T.equal(w.bay(3).state, "free")
    w.faults()
end)
