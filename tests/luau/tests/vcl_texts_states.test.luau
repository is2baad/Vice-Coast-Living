-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- What the player reads in the states of the rental life that the other text tests do not reach: every repair, works agreed on,
-- under way, by hand or by a contractor, a quarrel ; and every sentence that says why something is refused.
local T = require("vise_test")
local Check = require("vcl_text_check")
local Menu = require("vcl_menu")
local Types = require("vcl_incident_types")
local W = require("vcl_life_world")
local A = W.A

local function pages(w, what, skip)
    local out, n = Check.app(function(ui)
        return Menu.build(w.core, ui, {}, { rentals = w.rentals, letting = w.life.pages, incidents = w.life.incidents, development = w.dev, looks = w.looks,
            waypoint = function() end })
    end, skip)
    T.truthy(n > 3, what .. ": pages read " .. n)
    Check.report(out, what)
end
-- Only what speaks of the tenants, the repairs and the works.
local function rest(label)
    for _, s in ipairs({ "Materials", "Settings", "Statistics", "Order works", "Look", "Transactions", "Difficulty" }) do if string.find(label, s, 1, true) then return true end end
    return false
end
local function prompt(text)
    T.truthy(Check.measure(text, 18, "bold", 0) < 900, "too long for the middle of the screen: " .. text)
end

T.test("every repair: its page, its words, the line at the spot", function()
    Check.at(1920, 1080)
    local w = W.world()
    w.thing(A, W.BASIN, -2, 5)
    w.buy(A)
    w.let(A)
    w.incident(A, "tap")
    local i = w.life.incidents.open[A]
    local Money = require("vcl_incidents").money
    for _, t in ipairs(Types.list or Types) do
        i.type = t.key
        for n = 1, #t.texts do
            i.text = n
            T.wait(0.02)
            pages(w, t.key .. " " .. n, function(label) return rest(label) or not (string.find(label, "Maintenance", 1, true) or string.find(label, t.title, 1, true)) end)
        end
        prompt("E - Repair: " .. t.title .. ", " .. Money(9999))
    end
end)

T.test("works agreed on, begun by hand, by a contractor, a repair booked, a quarrel: every page", function()
    Check.at(1280, 720)
    local w = W.world()
    w.thing(A, W.BASIN, -2, 5)
    w.buy(A)
    w.let(A)
    w.incident(A, "tap")
    local wish = w.wish(A, "paint")
    w.click("Renovations", wish.title, "Agree, same rent")
    pages(w, "agreed", rest)
    T.equal(w.life.letting:start(A), true)
    w.run(1)
    pages(w, "by hand", rest)
    w.life.letting:give_up(A)
    w.run(1)
    T.equal(w.life.letting:hire(A), true)
    T.equal(w.life.incidents:repair(A, "contractor"), true)
    w.run(1)
    pages(w, "by a contractor", rest)
    local t = w.life.tenants:get(A)
    t.anger = 80
    w.run(60, 1)
    pages(w, "a quarrel", rest)
end)

T.test("why something is refused: one short sentence each, that the game can draw", function()
    local out = {}
    for _, name in ipairs({ "vcl_pay", "vcl_letting", "vcl_incidents", "vcl_development", "vcl_tenants", "vcl_compat" }) do
        local m = require(name)
        for code, text in pairs(m.SAY) do
            if type(text) == "string" then
                local at = name .. "." .. tostring(code)
                Check.speech(out, at, text)
                if #text > Check.NOTICE then out[#out + 1] = at .. ": " .. #text .. " letters: " .. text end
                if not string.find(text, "[%.%?!]$") then out[#out + 1] = at .. ": no full stop: " .. text end
            end
        end
    end
    Check.report(out, "refusals")
end)
