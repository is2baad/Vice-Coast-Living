-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- What the player does in the middle of something in his homes: he leaves, loads another save, changes the walls, sells the
-- home, presses the rows of a page that is out of date. Nothing is paid twice, nothing is left behind.
local T = require("vise_test")
local W = require("vcl_life_world")
local world, A, BASIN = W.world, W.A, W.BASIN

local function agree(w, id, wish)
    T.truthy(wish)
    T.equal(w.life.tenants:propose(id, w.rentals:lease(id).rent), "accept")
end

-- Up to the first wall still to paint, or to the repair, and E.
local function at_wall(w, id)
    local todo
    for _, s in ipairs(w.life.paint:plan(id)) do if not s.done then todo = s break end end
    local st = todo.stand
    w.me = { x = st.x1 and st.x1 * 0.9 + st.x2 * 0.1 or st.x, y = st.y1 and st.y1 * 0.9 + st.y2 * 0.1 or st.y, z = require("vcl_remote").floor(w.look_home(id)) + 1, h = st.h or 0 }
    w.run(1.5)
    w.e = true
    w.run(2)
    T.truthy(w.life.hand:active(), "he paints")
end

local function painting(w)
    w.buy(A)
    w.let(A)
    agree(w, A, w.wish(A, "paint"))
    local before = w.money
    T.truthy(w.life.letting:start(A))
    w.run(1)
    w.enter(A)
    at_wall(w, A)
    return before - w.money
end

T.test("the home goes away while he paints (he is outside again): his hands are given back, the job waits, nothing is paid again", function()
    local w = world()
    local paid = painting(w)
    local before, rent = w.money, w.rentals:lease(A).rent
    w.leave()
    T.equal(w.life.hand:active(), false)
    T.equal(w.pose, nil, "no movement goes on")
    w.run(5, 0.5)
    local j = w.life.letting:job(A)
    T.truthy(j ~= nil and j.done == 0 and j.paid == paid)
    T.equal(w.rentals:lease(A).rent, rent)
    w.enter(A)
    at_wall(w, A)
    w.run(14)
    T.equal(w.life.letting:job(A).done, 1)
    T.equal(w.money, before)
    w.faults()
end)

T.test("another save is loaded while he paints: his hands are given back and the other save knows nothing of it", function()
    local w = world()
    local early = nil
    w.buy(A)
    w.let(A)
    agree(w, A, w.wish(A, "paint"))
    w.run(6, 1)
    early = w.snap()
    T.truthy(w.life.letting:start(A))
    w.run(1)
    w.enter(A)
    at_wall(w, A)
    -- The player loads the former save: the script goes on, the money and the blocks are those of that save.
    w.text, w.blocks, w.money, w.gen = early.text, early.blocks, early.money, w.gen + 1
    w.run(3)
    T.equal(w.life.hand:active(), false)
    T.equal(w.life.letting:job(A), nil)
    T.truthy(w.life.tenants:agreed(A) ~= nil, "the agreement of that save")
    T.equal(w.money, early.money)
    w.faults()
end)

T.test("the walls change while he paints them: no walls painted for nothing, no rent for works that were not done", function()
    local w = world()
    painting(w)
    local rent, wish = w.rentals:lease(A).rent, w.life.tenants:agreed(A)
    w.looks.set(A, { walls = "brick", floor = "oak", ceiling = "white", light = "warm" })
    w.run(20, 0.5)
    T.truthy(w.life.tenants:agreed(A) ~= nil or w.look_home(A).finish.walls == wish.change.walls, "still agreed, or really done")
    T.equal(w.rentals:lease(A).rent, rent)
    w.faults()
end)

T.test("a home sold while he paints it on his own account: nothing of it is left, also when it is bought again", function()
    local w = world()
    w.buy(A)
    local before = w.money
    T.truthy(w.life.letting:paint_by_hand(A, "sage", 0))
    T.truthy(before > w.money)
    w.run(6, 1)
    T.truthy(w.core:sell(A))
    w.run(3, 0.5)
    T.equal(w.core:owns(A), false)
    w.buy(A)
    w.run(3, 0.5)
    T.equal(w.life.letting:job(A), nil)
    T.equal(w.life.value:works(A).spent, 0)
    w.start()
    w.run(3, 0.5)
    T.equal(w.life.letting:job(A), nil)
    w.faults()
end)

T.test("a home sold while builders work there: it is said before, no money comes back, nothing is left behind", function()
    local w = world()
    w.buy(A)
    T.truthy(w.run(60, 0.5, function() return w.dev:order(A, { finish = { walls = "sage" } }) == true end))
    T.truthy(tostring(w.dev:warning(A)):find("lost with the sale", 1, true))
    local price, money = w.core:resale_price(A), w.money
    T.truthy(w.core:sell(A))
    w.run(120, 1)
    T.equal(w.money, money + price)
    T.equal(w.dev:job(A), nil)
    w.buy(A)
    T.equal(w.look_home(A).finish.walls, "white")
    w.run(30, 1)
    T.equal(w.life.value:works(A).spent, 0)
    w.faults()
end)

T.test("the bank does not answer for a long time: the rent waits, once, and comes when it answers", function()
    local w = world()
    w.buy(A)
    w.let(A)
    local before, rent = w.money, w.rentals:lease(A).rent
    w.bank_says = -1
    local quiet = w.life.incidents
    for _ = 1, 26 do w.run(50, 2) quiet.next_in = 1e9 end
    T.equal(w.money, before)
    T.equal(w.rentals:lease(A).owed, rent)
    w.bank_says = nil
    w.run(60, 1)
    T.equal(w.money, before + rent)
    T.equal(w.rentals:lease(A).owed, 0)
    w.faults()
end)

-- The tablet was left open on a page, or is closed and opened later: a row acts on what is true now.
T.test("rows of an old page: pressed after the tenant left and the home was sold, they do nothing and take nothing", function()
    local w = world()
    w.thing(A, BASIN, -2, 5)
    w.buy(A)
    w.let(A)
    local wish = w.wish(A, "paint")
    w.incident(A, "tap")
    local r = w.life.tenants.homes[A]
    r.anger, r.grave = 50, 10
    w.run(90, 1, function() return w.life.tenants:conflict(A) ~= nil end)
    local old = {}
    local function keep()
        local function walk(menu, path)
            for _, row in ipairs(menu.rows) do
                if row.fn and row.kind == "action" then old[#old + 1] = { row, path .. " > " .. row.label } end
                if row.menu then walk(row.menu, path .. " > " .. row.label) end
            end
        end
        for _, row in ipairs(w.menu().rows) do
            if row.menu and (row.label:find("^Tenants") or row.label:find("^Mainten") or row.label:find("^Renov") or row.label:find("^Inbox")) then walk(row.menu, row.label) end
        end
    end
    keep()
    T.equal(w.life.tenants:propose(A, w.rentals:lease(A).rent), "accept")
    keep()
    T.truthy(#old > 20)
    T.truthy(w.rentals:stop(A))
    w.run(3, 1)
    local money = w.money
    local function press(what)
        for i, row in ipairs(old) do
            if i % 6 == 0 then T.wait(1) end
            local ok, err = pcall(row[1].fn)
            T.truthy(ok, what .. ": " .. row[2] .. ": " .. tostring(err))
            w.run(0.2, 0.1)
            T.equal(w.money, money, what .. ": " .. row[2])
            T.equal(w.rentals:status(A), nil, what .. ": " .. row[2])
        end
    end
    press("nobody lives there")
    T.truthy(w.core:sell(A))
    w.run(2, 0.5)
    T.equal(w.core:owns(A), false)
    money = w.money
    press("sold")
    T.truthy(wish)
    w.faults()
end)
