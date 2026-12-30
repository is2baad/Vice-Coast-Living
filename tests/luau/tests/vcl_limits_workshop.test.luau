-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The works done by hand, cut at EVERY gesture (between two writes too: vcl_workshop cuts at each write), by every way a game or the script can stop.
-- After the cut he goes on to the end. Whatever happened: one car, right, and what the work costs was paid once.
local T = require("vise_test")
local Core = require("vcl_core")
local G = require("vcl_garage")
local game = require("vcl_workshop_world")

local STEP = 4                  -- one gesture in so many, another one for each way of being cut (1, every one of the 406: seen green on 29 Dec 2026)
local function red(g)
    local own = g.car.slots[g.port.coat(1)]
    for _ = 1, 200 do
        local list, why = g.shop:colors(1, 1)
        if why ~= "wait" and list then for _, k in ipairs(list) do if k.part ~= own then return k.part end end end
        g.run(0.1)
    end
    error("no color")
end
local function coat(g, c) for _, i in ipairs(G.unpack(c.items)) do if g.port.slot(i) == g.port.coat(1) then return i end end end

-- Each work as a list of gestures. s: what this evening knows ; step(name, fn).
local WORKS = {
    repair = { hurt = { engine = 0.4, body = 0.6, dirt = 0.7, tires = { "fl", "rr" } }, go = function(g, step)
        step("the price", function() g.press() end)
        step("the yes", function() g.press() end)
        for _ = 1, 12 do
            local ok, t
            step("begins", function() ok, t = g.press() end)
            if ok == nil then return end
            if ok == true then
                step("half way", function() g.run(0.5) end, t)
                step("ends", function() t.finish() g.run(0.1) end)
            end
        end
    end },
    wash = { hurt = { engine = 1, body = 1, dirt = 0.9 }, go = function(g, step)
        for _ = 1, 6 do
            local ok, t
            step("begins", function() ok, t = g.press("Clean") end)
            if ok ~= true then return end
            step("half way", function() g.run(0.5) end, t)
            step("ends", function() t.finish() g.run(0.1) end)
        end
    end },
}
local function painting(rims) return { hurt = { engine = 1, body = 1, dirt = 0 }, look = true, rims = rims, go = function(g, step)
    if coat(g, g.garage:car(1)) == g.pick then return end           -- it is his already
    step("looked at", function() T.truthy(g.garage:preview(1, 1, g.pick)) if rims then T.truthy(g.garage:preview_rim(1, 0x98B83C7D)) end end)
    step("seen", function() g.run(1.5) end)
    step("do the work", function() T.equal(g.shop:start(1), true) end)
    for _ = 1, 6 do
        local ok, t
        step("begins", function() ok, t = g.press() end)
        if ok ~= true then return end
        step("half way", function() g.run(0.5) end, t)
        step("ends", function() t.finish() end)
        step("a moment after", function() g.run(0.3) end)
    end
end } end
WORKS.paint, WORKS["paint and rims"] = painting(false), painting(true)

local function street_again(g) g.w.cars[g.car.handle] = nil g.w.player.x, g.w.player.y = g.spot.x + 3, g.spot.y end
local CUTS = {
    ["loads the save of now"] = function(g, _, now) street_again(g) g.load(now) end,
    ["loads the save of now, the street stays"] = function(g, _, now) g.load(now) end,
    ["loads the save of before"] = function(g, before) street_again(g) g.load(before) end,
    ["loads the save of before, the street stays"] = function(g, before) g.load(before) end,
    ["the script stops well and starts again"] = function(g) g.shop:unload() g.garage:unload() g.start(true) end,
    ["the script dies and starts again"] = function(g) g.start(true) end,
    ["the game crashes"] = function(g) g.start() g.w.player.x, g.w.player.y = g.spot.x + 3, g.spot.y end,
}
local function evening(work)
    local w = WORKS[work]
    local g = game()
    local c = g.car
    c.engine, c.body, c.dirt = w.hurt.engine, w.hurt.body, w.hurt.dirt
    -- (kept as it is, so that its record knows of the damage)
    if w.hurt.tires then for _, t in ipairs(w.hurt.tires) do c.flat = c.flat or {} c.flat[t] = true end end
    g.w.get_in(c) g.run(0.3) g.w.drive(g.spot.x, g.spot.y, nil, g.spot.h) g.run(0.2) g.run(0.1, true) g.w.get_out() g.run(1)
    T.equal(#g.garage.d.cars, 1)
    if w.look then g.pick = red(g) end
    return g, w
end
local function bill(work, g) return WORKS[work].look and G.PRICE.respray or work == "repair" and g.shop:quote_of(1).due or 0 end

local function check(work)
    local moments, paid_before, not_before = 0, 0, 0
    local ways = {}
    for how in pairs(CUTS) do ways[#ways + 1] = how end
    table.sort(ways)
    for way, how in ipairs(ways) do
        local cut = CUTS[how]
        for n = 1 + way % STEP, 60, STEP do
            local g, w = evening(work)
            local price, money, before = bill(work, g), g.money, g.snapshot()
            if work == "repair" then T.truthy(price > 300, "a price: " .. price) end
            local seen, name, job = 0, nil, nil
            local ok, err = pcall(w.go, g, function(what, fn, t)
                fn()
                seen = seen + 1
                if seen == n then name, job = what, t error({ cut = true }) end
            end)
            if ok then break end
            if type(err) ~= "table" then error(work .. ": " .. tostring(err)) end
            moments = moments + 1
            local at = work .. ", " .. how .. ", after gesture " .. n .. " (" .. name .. "): "
            if job and how:find("load") and job.stop then job.stop(0.3) end         -- (the hands are let go first: vcl_life)
            local spent = money - g.money
            T.truthy(spent == 0 or spent == price, at .. "paid " .. spent)
            cut(g, before, g.snapshot())
            g.run(Core.SETTLE + 16, false, 0.2)
            T.equal(#g.garage.d.cars, 1, at .. "one record")
            T.equal(g.w.count(), 1, at .. "one car")
            for _, k in pairs(g.w.cars) do g.car = k end
            spent = money - g.money
            T.truthy(spent == 0 or spent == price, at .. "paid after the load " .. spent)
            if spent > 0 then paid_before = paid_before + 1 else not_before = not_before + 1 end
            local rec = g.garage:car(1)
            if w.look then
                T.equal(coat(g, rec) == g.pick, spent == price, at .. "in the record if it is paid, and only then")
                T.equal(g.car.slots[g.port.coat(1)] == g.pick, spent == price, at .. "on the car if it is paid, and only then")
                T.equal(g.garage.session, nil, at .. "no preview stays")
            elseif work == "repair" then
                -- paid: the parts are his, or the work is done
                local whole = #(g.shop:quote_of(1).lines) == 0
                T.equal(whole or g.shop:has(1) ~= "", spent == price, at .. "the parts are his if they are paid: " .. g.shop:has(1))
            end
            T.truthy(not g.car.hood, at .. "the hood is shut")
            -- He goes on, to the end.
            w.go(g, function(_, fn) fn() end)
            g.run(3)
            T.equal(money - g.money, price, at .. "in the end it cost its price, once")
            T.equal(g.w.count(), 1, at .. "one car at the end")
            rec = g.garage:car(1)
            if w.look then T.equal(coat(g, rec), g.pick, at .. "the look he wanted") T.equal(g.car.slots[g.port.coat(1)], g.pick, at .. "on the car")
                if w.rims then T.equal(g.car.slots[0x5FBD8E4D], 0x98B83C7D, at .. "the rims") end
            else
                local q = g.shop:quote_of(1)
                T.equal(#q.lines, 0, at .. "nothing is left to repair") T.equal(q.dirty, false, at .. "clean")
                T.equal(g.shop:has(1), "", at .. "no parts are left over")
                T.truthy((rec.state.dirt or 0) < 0.3, at .. "its record too")
            end
            -- And the next day it is the same.
            g.start() g.w.player.x, g.w.player.y = g.spot.x + 3, g.spot.y g.run(16, false, 0.2)
            T.equal(money - g.money, price, at .. "the next day") T.equal(g.w.count(), 1)
            if not w.look then T.equal(#(g.shop:quote_of(1).lines), 0, at .. "whole the next day") end
        end
    end
    vise.log(string.format("SAY|%s: %d cuts, %d with the price paid, %d without", work, moments, paid_before, not_before))
    T.truthy(moments > 12)
end
-- What was wrong before 0.2.0: the car of the evening still stood there after an older save was loaded, with a look or a repair that save had not paid.
T.test("the car still there after an older save was loaded has the look and the damage of that save", function()
    local g = evening("paint")
    local own, before = g.car.slots[g.port.coat(1)], g.snapshot()
    T.truthy(g.garage:preview(1, 1, g.pick)) g.run(1.5) T.equal(g.shop:start(1), true) g.work() g.run(1)
    T.equal(g.car.slots[g.port.coat(1)], g.pick)
    g.load(before) g.run(8)
    T.equal(g.car.slots[g.port.coat(1)], own, "painted, then loaded") T.equal(g.garage.live[1].e, g.car.handle, "the same car")
    g = evening("repair")
    before = g.snapshot()
    local due = g.shop:quote_of(1).due
    g.press() g.press() g.work() g.run(1)
    T.equal(#g.shop:quote_of(1).lines, 0)
    g.load(before) g.run(8)
    T.equal(g.shop:quote_of(1).due, due, "repaired, then loaded: the same bill")
    -- And the other way: broken since, whole in the save.
    g.press() g.press() g.work() g.run(1)
    before = g.snapshot()
    g.car.engine, g.car.body = 0.5, 0.5 g.run(3)
    T.truthy(g.garage:car(1).state.engine)
    g.load(before) g.run(8)
    T.equal(#g.shop:quote_of(1).lines, 0, "broken, then loaded: whole")
end)
for _, work in ipairs({ "repair", "wash", "paint", "paint and rims" }) do T.test("cut at every gesture by a load, a restart, a crash: " .. work, function() check(work) end) end
