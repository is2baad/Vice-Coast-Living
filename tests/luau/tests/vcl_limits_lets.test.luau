-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Evenings by chance with two homes, their places, cars, tenants and sales together ; the game stops after any write, or an older save is loaded.
-- A home with a tenant or a car is never sold, no car is on a place that is let, no car goes with a sale, and the bank agrees with the save.
local T = require("vise_test")
local M = require("vcl_let_world")
local A, B, KEY = M.A, M.B, M.KEY

local function evening(seed, seen)
    local r = seed * 7919 + 13
    local function dice(n) r = (r * 48271) % 2147483647 return math.floor(r / 65536) % n + 1 end
    local w = M.world({ places = 5 })
    w.home(A) w.home(B)
    T.truthy(w.garage:buy(KEY, "place")) w.run(1)
    local saves, back = {}, nil
    local function count() return #w.garage.d.cars end
    local function done(what) seen[what] = (seen[what] or 0) + 1 end
    local acts = {
        function() local id = dice(2) == 1 and A or B
            if not w.core:owns(id) or w.rentals:status(id) then return end
            local ok = w.life.places:offer(id, dice(3) > 1)
            if ok then done("offered") end end,
        function() for _, id in ipairs({ A, B }) do if w.rentals:status(id) and not w.rentals:rented(id) then w.run(2400, 4, function() return w.rentals:rented(id) end) done("moved in") end end end,
        function() local id = dice(2) == 1 and A or B if w.rentals:status(id) and w.rentals:stop(id) then done("ended") end end,
        function() local n, was = dice(5), count()
            if w.bay(n).state ~= "yours" and w.bay(n).state ~= "free" then return end
            for _, c in ipairs(w.garage:cars(KEY)) do if c.spot == n then return end end
            w.keep(n)
            T.truthy(count() - was <= 1)
            if count() > was then done("kept") else for e in pairs(w.street.cars) do if not w.garage:uid_of(e) then w.street.cars[e] = nil end end end end,
        function() local list, was = w.garage.d.cars, count()
            if was == 0 then return end
            local c = list[dice(was)]
            local to = w.garage:targets(c.uid)
            if dice(4) == 1 then if w.garage:let_go(c.uid) then T.equal(count(), was - 1) done("let go") for e in pairs(w.street.cars) do if not w.garage:uid_of(e) then w.street.cars[e] = nil end end end
            elseif #to > 0 and w.garage:transfer(c.uid, KEY, to[1].all[dice(#to[1].all)]) then done("moved") end end,
        function() local id = dice(2) == 1 and A or B
            if not w.core:owns(id) then if w.core:buy(id) then w.run(1) done("bought back") end return end
            local cars, let = false, w.rentals:rented(id)
            for _, c in ipairs(w.garage:cars(KEY)) do cars = cars or w.garage.d.garages[KEY].own[c.spot] == id end
            local was, money = count(), w.money
            local ok = w.core:sell(id)
            w.run(2)
            T.equal(count(), was, "a sale takes no car")
            if cars or let then
                T.truthy(w.core:owns(id), "sold with " .. (let and "a tenant" or "a car")) T.truthy(w.money <= money + 20000, "not paid")
                done(let and "sale refused: tenant" or "sale refused: car")
            elseif ok then done("sold") end end,
    }
    for step = 1, 22 do
        local at = "evening " .. seed .. ", step " .. step .. ": "
        local cut, writes = dice(4) == 1 and dice(4) or nil, 0
        local was = count()
        back = nil
        w.tap = function(what)
            writes = writes + 1
            if writes == cut then back = w.snap() back.what = what end
        end
        local refused = dice(7) == 1
        if refused then w.refuse = function() return dice(3) == 1 end end
        acts[dice(#acts)]()
        w.refuse = function() return false end
        w.tap = function() end
        local now = count()
        if back then
            w.rewind(back) w.life.incidents.next_in = 1e9 w.run(4, 1) done("cut")
            T.truthy(count() >= math.min(was, now) and count() <= math.max(was, now), at .. "cars after a cut: " .. count() .. " of " .. was .. " and " .. now)
        elseif #saves > 0 and dice(9) == 1 then
            local s = saves[dice(#saves)]
            w.rewind(s) w.life.incidents.next_in = 1e9 w.run(4, 1) done("older save")
            T.equal(count(), s.cars, at .. "the cars of that save") T.equal(w.money, s.money, at .. "its money")
        end
        w.run(12, 1)                                           -- (what a refused save left is written)
        for _, id in ipairs({ A, B }) do if w.garage.d.garages[KEY] == nil then T.truthy(not w.core:owns(id), at .. "a home of his and no garage") end end
        M.sound(w, #w.garage:cars(KEY), at)
        T.equal(w.money, 3000000 + w.credits - w.spent(), at .. "the bank")
        T.equal(#w.garage:stranded(), 0, at .. "a car without a place")
        local bodies = 0
        for _ in pairs(w.street.cars) do bodies = bodies + 1 end
        T.truthy(bodies <= count(), at .. bodies .. " cars in the street for " .. count())
        local s = w.snap() s.cars = count()
        if dice(3) == 1 then saves[#saves + 1] = s end
    end
    w.faults()
end

T.test("two homes, their tenants, places, cars and sales, cut anywhere", function()
    local seen, list = {}, {}
    for seed = 1, 14 do evening(seed, seen) end
    for k, n in pairs(seen) do list[#list + 1] = k .. "=" .. n end
    table.sort(list)
    vise.log("SAY|" .. table.concat(list, " "))
    for _, k in ipairs({ "offered", "moved in", "ended", "kept", "let go", "moved", "sold", "bought back", "sale refused: tenant", "sale refused: car", "cut", "older save" }) do T.truthy(seen[k], "never seen: " .. k) end
end)
