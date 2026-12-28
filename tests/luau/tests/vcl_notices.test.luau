-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Messages on the screen: told one by one while they are few, together when they come in numbers, a threat before the
-- rest, and none at all when the player wants none.
local T = require("vise_test")
local W = require("vcl_life_world")
local Life = require("vcl_life")
local Rentals = require("vcl_rentals")
local A = W.A

local function fresh()
    local w = W.world()
    w.run(20, 1)
    w.notes = {}
    return w
end

T.test("one message: at once, as it was written", function()
    local w = fresh()
    w.life.notify("Marisol Vega: The tap drips.")
    T.equal(#w.notes, 1)
    T.equal(w.notes[1], "Marisol Vega: The tap drips.")
    w.life.notify("Another one.")
    T.equal(#w.notes, 1, "not on top of the first")
    w.run(Life.NOTE_GAP + 1, 1)
    T.equal(w.notes[2], "Another one.")
end)

T.test("several rents: one message with their sum ; other messages: the first, and how many more", function()
    local w = fresh()
    w.life.notify("First.")
    for i = 1, 4 do w.life.notify("Rent received: 1 25" .. i .. " $ from Home " .. i .. ".") end
    w.run(Life.NOTE_GAP + 1, 1)
    T.equal(w.notes[2], "Rents received: 5 010 $ from 4 homes.")
    w.life.notify("Second.")
    w.life.notify("Third.")
    w.life.notify("Rent received: 900 $ from Home 1.")
    w.run(2 * Life.NOTE_GAP + 2, 1)
    T.equal(#w.notes, 3, table.concat(w.notes, " / "))
    T.equal(w.notes[3], "Second. (+1 more in the app) Rent received: 900 $ from Home 1.")
end)

T.test("a threat goes first, also when the hour is used up", function()
    local w = fresh()
    for i = 1, 40 do w.life.notify("Message " .. i) w.run(Life.NOTE_GAP + 1, 1) end
    local n = #w.notes
    w.life.notify("Something small.")
    w.life.notify("Watch your back.", "urgent")
    w.run(Life.NOTE_GAP + 1, 1)
    T.equal(#w.notes, n + 1)
    T.truthy(w.notes[#w.notes]:find("Watch your back.", 1, true), w.notes[#w.notes])
end)

T.test("an hour with far too much to tell stays within its bound, and every text within its length", function()
    local w = fresh()
    for i = 1, 1800 do
        if i % 3 == 0 then w.life.notify("Rent received: 12 345 678 $ from Private home " .. i .. ".") end
        if i % 5 == 0 then w.life.notify(string.rep("A long message of a tenant who has much to say. ", 3)) end
        w.life:before(2)
        if i % 100 == 0 then T.wait(0) end
    end
    T.truthy(#w.notes <= Life.NOTE_HOUR + Life.NOTE_BURST + 1, "told " .. #w.notes)
    T.truthy(#w.notes >= Life.NOTE_HOUR)
    for _, n in ipairs(w.notes) do T.truthy(#n <= 150, #n .. ": " .. n) end
end)

T.test("no messages on the screen: none, and none kept for later ; another save: the messages of the former are gone", function()
    local w = fresh()
    T.truthy(w.life.rules:set("notices", false))
    w.life.notify("Quiet.", "urgent")
    w.run(30, 1)
    T.equal(#w.notes, 0)
    T.truthy(w.life.rules:set("notices", true))
    w.life.notify("One.")
    w.life.notify("Two.")
    w.gen = w.gen + 1
    w.run(30, 1)
    T.equal(#w.notes, 1)
    w.faults()
end)

T.test("an ordinary hour with a tenant: few messages", function()
    local w = fresh()
    w.buy(A)
    w.let(A)
    w.notes = {}
    w.life.incidents.next_in = 600
    for _ = 1, 36 do w.run(100, 2) end
    T.truthy(#w.notes <= 12, "told " .. #w.notes .. "\n" .. table.concat(w.notes, "\n"))
    T.truthy(#w.notes >= math.floor(3600 / Rentals.PERIOD), "at least the rents")
    w.faults()
end)
