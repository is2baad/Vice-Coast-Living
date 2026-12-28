-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- A player who does anything in any order, and a game that is closed at any moment. After every step: no dollar moved
-- without a reason, nothing left on a home that is not his, no way in that nobody gave, no error.
local T = require("vise_test")
local W = require("vcl_life_world")
local A, B = W.A, W.B

local function dice(seed)
    return function(n) seed = (seed * 16807) % 2147483647 return 1 + seed % n end
end

-- Every row the player can click on, on every page.
local function rows(w)
    local out = {}
    local function walk(menu, path, depth)
        for _, r in ipairs(menu.rows) do
            if r.fn and r.kind == "action" then out[#out + 1] = { r, path .. " > " .. r.label } end
            if r.kind == "toggle" and depth > 1 then out[#out + 1] = { { fn = function() r.fn(not r.value) end }, path .. " > " .. r.label } end
            if r.menu and depth < 6 then walk(r.menu, path .. " > " .. r.label, depth + 1) end
        end
    end
    walk(w.menu(), "", 1)
    return out
end

local function check(w, what)
    local core, life = w.core, w.life
    -- The bank: what the bank gave and took is what the money says.
    T.equal(w.money, w.start_money + w.given - w.spent(), "the money, after " .. what)
    T.truthy(w.money >= 0)
    for _, id in ipairs({ A, B }) do
        local own, let = core:owns(id), w.rentals:rented(id)
        if not own then
            T.equal(life.letting:job(id), nil, "a job on a home sold, after " .. what)
            T.equal(life.tenants:get(id), nil, "a tenant in a home sold, after " .. what)
            T.equal(life.incidents.open[id], nil, "something broken in a home sold, after " .. what)
            T.equal(w.dev:job(id), nil, "builders in a home sold, after " .. what)
        end
        if not let then
            T.equal(life.tenants:agreed(id), nil, "an agreement with nobody, after " .. what)
            T.equal(life.tenants:scene(id), nil, "a scene with nobody, after " .. what)
        end
        if own and let and core:pass(id) == "works" then
            T.truthy(life.letting:job(id) ~= nil, "works allowed without works, after " .. what)
        end
    end
end

local function play(seed, steps)
    local w = W.world({ money = 3000000 })
    local roll = dice(seed)
    w.start_money, w.given = w.money + w.spent(), 0
    local credit = w.bank.credit
    w.bank.credit = function(n) w.given += n return credit(n) end
    for _, m in ipairs({ W.BASIN, W.SOFA }) do w.thing(A, m, -2, 5) w.thing(B, m, -2, 3) end
    w.buy(A)
    w.buy(B)
    w.let(A)
    w.let(B)
    local done = {}
    for step = 1, steps do
        local k, what = roll(20), nil
        w.dice = roll(100) / 100 - 0.005
        w.no = roll(8) == 1                     -- he says no to the question
        if k <= 11 then
            -- Three times out of four on the pages this is about, and seldom in the settings.
            local list, mine = rows(w), {}
            for _, r in ipairs(list) do
                if string.find(r[2], "^ > Tenants") or string.find(r[2], "^ > Renov") or string.find(r[2], "^ > Mainten") then mine[#mine + 1] = r end
            end
            if #mine > 0 and roll(4) > 1 then list = mine end
            local r = list[roll(#list)]
            if string.find(r[2], "^ > Settings") and roll(4) > 1 then r = list[roll(#list)] end
            what = r[2]
            r[1].fn()
        elseif k <= 15 then
            what = "waiting"
            w.run(40 * roll(12), 2)
        elseif k == 16 then
            what = "a restart"
            w.start()
            w.run(2)
        elseif k == 17 then
            what = "an offer"
            local id = roll(2) == 1 and A or B
            if w.core:owns(id) and not w.rentals:rented(id) then w.offer(id) w.run(600, 2, function() return w.life.tenants:get(id) ~= nil end) end
        elseif k == 18 then
            what = "a purchase"
            local id = roll(2) == 1 and A or B
            if not w.core:owns(id) then w.core:buy(id) end
        elseif k == 19 then
            what = "trouble"
            w.life.incidents.next_in = 1
            w.run(20, 2)
        else
            what = "a day of wishes"
            for id, r in pairs(w.life.tenants.homes) do r.next = 0 end
            w.run(41, 1)
        end
        done[#done + 1] = what
        w.run(roll(3) * 0.5)
        T.wait(1)
        check(w, step .. ": " .. what .. " (seed " .. seed .. ") | before: " .. table.concat(done, " ; ", math.max(1, #done - 6)))
    end
    w.faults()
    return w
end

for seed = 1, 4 do
    T.test("anything in any order, " .. seed, function() play(seed * 7919, 110) end)
end
