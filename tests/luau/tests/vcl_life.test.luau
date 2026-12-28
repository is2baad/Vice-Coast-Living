-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The rental life as a whole: every real module put together by vcl_life, played through the pages the player clicks on,
-- in a made-up game (a bank, save blocks, objects that come late, a character). The eight stories of the plan are here:
-- a repair by hand, a contractor, renovations agreed on a rent, a rent asked too high, a quarrel, a hostile scene,
-- a restart in the middle of the works, a sale with everything still open.
local T = require("vise_test")
local W = require("vcl_life_world")
local world, A, B, BASIN, SOFA = W.world, W.A, W.B, W.BASIN, W.SOFA
local Remote = require("vcl_remote")

T.test("1. a repair by hand: reported, accepted, done at the thing itself, paid once, thanked for", function()
    local w = world()
    w.thing(A, BASIN, -2, 5)
    w.buy(A)
    w.let(A)
    w.life.incidents.next_in = 1e9
    w.incident(A, "tap")
    T.truthy(w.row("Inbox", "Dripping faucet") ~= nil and w.row("Maintenance (1)", "Dripping faucet") ~= nil)
    local before, rent = w.money, w.rentals:lease(A).rent
    -- He may not go in: the tenant did not ask him yet.
    T.equal(w.core:can_enter(A), false)
    T.truthy(w.click("Maintenance", "Dripping faucet", "Do it myself"):find("Job accepted", 1, true))
    T.truthy(w.gps ~= nil)
    T.equal(w.money, before, "nothing is paid from afar")
    w.run(1)
    T.equal(w.core:pass(A), "visit")
    T.equal(w.core:can_change(A), false, "he comes to repair, not to move the furniture")
    w.enter(A)
    T.equal(w.hints.hand, nil, "too far from the sink")
    w.go(A, -2, 4)
    w.run(1.5)
    T.truthy(w.hints.hand and w.hints.hand:find("Dripping faucet", 1, true), tostring(w.hints.hand))
    w.e = true
    w.run(3)
    T.truthy(w.life.hand:active())
    local paid = before - w.money
    T.truthy(paid > 0 and paid <= 60, "the materials: " .. paid)
    -- Interrupted, then taken up again: not paid twice.
    w.back = true
    w.run(1)
    T.equal(w.life.hand:active(), false)
    w.e = true
    w.run(12)
    T.equal(w.life.incidents:count(), 0)
    T.equal(before - w.money, paid, "paid once")
    T.equal(w.rentals:lease(A).rent, rent, "a repair never raises the rent")
    T.equal(w.life.store:get(A, "fix"), nil)
    T.truthy(w.logged("VCL|INC|HANDS|"))
    w.faults()
end)

-- Seen in game on 27 December 2026: "about a metre to the right" of the tap. The origin of a kitchen is the middle of its three metres.
T.test("1a. the inbox: what waits for the owner first, the messages next, a repair under way last", function()
    local w = world()
    w.buy(A)
    w.let(A)
    w.life.incidents.next_in = 1e9
    w.thing(A, BASIN, -2, 5)
    w.incident(A, "tap")
    local pages, UI = w.life.pages, { info = function(l, t) return { label = l, text = t } end, action = function(l, f) return { label = l, run = f } end,
        menu = function(t, r) return { title = t, rows = r } end, submenu = function(l, m) return { label = l, menu = m } end }
    local c = { UI = UI, tag = function(r) return r end, done = function() end, gps = function() end, lazy = function(_, t, fill) return UI.menu(t, fill()) end }
    local kept = pages.tenants.inbox
    pages.tenants.inbox = function() return { { key = "m1", kind = "note", id = A, name = "Zora", home = "Home", text = "Thank you", severity = 1 } } end
    local rows = pages:inbox(c)
    T.equal(#rows, 2)
    T.truthy(rows[1].label:find("Dripping faucet", 1, true), "the repair is on top: " .. tostring(rows[1].label))
    local id = w.life.incidents:list()[1].id
    w.life.incidents.open[id].state = "booked"
    w.life.incidents.open[id].left = 100
    rows = pages:inbox(c)
    T.truthy(rows[2].label:find("Dripping faucet", 1, true), "a plumber is on his way: it can wait at the end")
    pages.tenants.inbox = kept
end)

T.test("1b. a kitchen: the repair is at its tap, whichever way it is turned", function()
    local w = world()
    for _, c in ipairs({ { 0, -2.89, 4.82 }, { math.pi / 2, -1.82, 4.11 }, { math.pi, -1.11, 5.18 } }) do
        w.things[A] = {}
        w.thing(A, "mint_kitchen_01a", -2, 5)
        w.things[A][1].h = c[1]
        w.buy_once = w.buy_once or w.buy(A) or true
        local p = w.life.letting:place(A, "sink")
        T.truthy(p, "a kitchen has a sink")
        T.truthy(math.abs(p.x - c[2]) < 0.02 and math.abs(p.y - c[3]) < 0.02, string.format("turned %.2f: %.2f %.2f", c[1], p.x, p.y))
    end
end)

T.test("2b. the price he said yes to is the price, or nothing is done ; two presses pay once", function()
    local w = world()
    w.buy(A)
    w.let(A)
    local wish = w.wish(A, "paint")
    T.truthy(w.click("Renovations", wish.title, "Agree, same rent"):find("Agreed", 1, true))
    local L, before = w.life.letting, w.money
    local cost = L:cost(A, L:agreed(A))
    local ok, code = L:hire(A, cost.pro + 1)
    T.equal(ok, false) T.equal(code, "changed")
    ok, code = L:start(A, cost.self + 1)
    T.equal(ok, false) T.equal(code, "changed")
    T.equal(w.money, before)
    T.equal(L:job(A), nil)
    T.truthy(#L.say("changed") < 80)
    -- By hand, then the same press again, then a contractor for the same walls: one bill.
    T.equal(L:start(A, cost.self), true)
    T.equal(select(2, L:start(A, cost.self)), "begun")
    T.equal(select(2, L:hire(A, cost.pro)), "begun")
    T.equal(before - w.money, cost.self)
    w.faults()
end)

T.test("2c. two contractors for one home, or for one repair, in the same moment: one bill", function()
    local w = world()
    w.thing(A, BASIN, -2, 5)
    w.buy(A)
    w.let(A)
    w.incident(A, "tap")
    local wish = w.wish(A, "paint")
    w.click("Renovations", wish.title, "Agree, same rent")
    local I, L, before = w.life.incidents, w.life.letting, w.money
    local ok, paid = I:repair(A, "contractor")
    T.equal(ok, true)
    T.equal(select(2, I:repair(A, "contractor")), "booked")
    T.equal(select(2, I:accept(A)), "booked")
    T.equal(before - w.money, paid)
    before = w.money
    local cost = L:cost(A, L:agreed(A))
    T.equal(L:hire(A, cost.pro), true)
    T.equal(L:hire(A, cost.pro), false)
    T.equal(L:start(A, cost.self), false)
    T.equal(before - w.money, cost.pro)
    w.faults()
end)

T.test("2d. work whose bill is still to be checked cannot be given up: what was paid would be lost", function()
    local w = world()
    w.buy(A)
    w.let(A)
    local wish = w.wish(A, "paint")
    w.click("Renovations", wish.title, "Agree, same rent")
    local L = w.life.letting
    -- The game stops as the bank takes the money, and the balance says nothing when it is back.
    local cuts = w.cuts(function() L:start(A) end)
    for _, s in ipairs(cuts) do
        if s.what == "debit" then
            w.rewind(s)
            w.money = w.money - 12345
            w.run(1)
        end
    end
    T.truthy(w.life.pay:to_verify(), "the bill waits for the player")
    T.equal(L ~= w.life.letting, true)
    L = w.life.letting
    local ok, code = L:give_up(A)
    T.equal(ok, false) T.equal(code, "verify_first")
    T.truthy(L:job(A).waiting)
    -- A repair of the same home is not mixed up with it.
    T.equal(w.life.pay:to_verify().kind, "mat")
    T.equal(w.life.pay:resolve(true), true)
    w.run(1)
    T.equal(L:job(A).waiting, false)
    T.equal(L:give_up(A), true)
    w.faults()
end)

T.test("2. a contractor: debited once, the repair comes days later, also after a restart", function()
    local w = world()
    w.thing(A, BASIN, -2, 5)
    w.buy(A)
    w.let(A)
    w.incident(A, "tap")
    local before = w.money
    T.truthy(w.click("Maintenance", "Dripping faucet", "Send a contractor"):find("contractor", 1, true))
    local paid = before - w.money
    T.truthy(paid >= 150 and paid <= 260, "the price: " .. paid)
    T.equal(w.life.incidents:count(), 1, "not done yet")
    T.equal(w.row("Maintenance", "Dripping faucet", "Send a contractor"), nil)
    w.run(5, 1)
    w.start()
    w.run(2)
    T.equal(w.life.incidents:count(), 1)
    T.truthy(w.run(400, 1, function() return w.life.incidents:count() == 0 end), "done")
    T.equal(before - w.money, paid, "debited once")
    w.faults()
end)

T.test("3. renovations: a wish, a rent agreed on, the walls painted by hand one after the other, then the new rent", function()
    local w = world()
    w.buy(A)
    w.let(A)
    local wish = w.wish(A, "paint")
    local rent = w.rentals:lease(A).rent
    T.truthy(w.row("Renovations (1)", wish.title) ~= nil)
    -- A figure he always takes.
    w.life.pages.draft[A] = { uid = wish.uid, rent = wish.fair }
    T.truthy(w.row("Renovations", wish.title, "Chances") ~= nil)
    local said = w.click("Renovations", wish.title, wish.fair > rent and "Propose" or "Agree, same rent")
    T.truthy(said and said:find("Agreed", 1, true), tostring(said))
    T.equal(w.rentals:lease(A).rent, rent, "not before the works")
    local before = w.money
    said = w.click("Renovations", wish.title, "Do it myself")
    T.truthy(said:find("The paint is there", 1, true), said)
    local paid = before - w.money
    T.truthy(paid > 0)
    w.run(1)
    T.equal(w.core:pass(A), "works")
    w.enter(A)
    local job = w.life.paint:job(A)
    T.truthy(job and job.total >= 4 and job.done == 0)
    local done = 0
    for _ = 1, job.total do
        local todo
        for _, s in ipairs(w.life.paint:plan(A)) do if not s.done then todo = s break end end
        -- Anywhere along the wall ; not in front of the door, where the key opens the door.
        local st = todo.stand
        w.me = { x = st.x1 and st.x1 * 0.9 + st.x2 * 0.1 or st.x, y = st.y1 and st.y1 * 0.9 + st.y2 * 0.1 or st.y, z = Remote.floor(w.look_home(A)) + 1, h = st.h or 0 }
        w.run(1.5)
        T.truthy(w.hints.hand and w.hints.hand:find("Paint this wall", 1, true), tostring(w.hints.hand))
        T.equal(w.look_home(A).finish.walls, "white", "never the whole room at once")
        w.e = true
        w.run(14)
        done += 1
        local now = w.life.paint:job(A)
        T.equal(now and now.done or job.total, done)
        if done == 2 then                       -- the game is closed in the middle of the works
            w.run(1)
            w.start()
            w.run(2)
            w.enter(A)
            T.equal(w.life.paint:job(A).done, 2, "what was painted stays painted")
        end
    end
    T.equal(w.look_home(A).finish.walls, wish.change.walls)
    w.run(3)
    T.equal(w.rentals:lease(A).rent, wish.fair, "the rent agreed on")
    T.equal(before - w.money, paid, "the paint is paid once")
    T.equal(w.life.tenants:wish(A), nil)
    T.equal(w.life.letting:job(A), nil)
    T.truthy(w.life.value:works(A).parts.walls == paid)
    w.start()
    w.run(2)
    T.equal(w.rentals:lease(A).rent, wish.fair)
    w.faults()
end)

T.test("3b. the same wish by a contractor, and a piece of furniture the player puts down", function()
    local w = world()
    w.buy(A)
    w.let(A)
    local wish = w.wish(A, "paint")
    T.truthy(w.click("Renovations", wish.title, "Agree, same rent"):find("Agreed", 1, true))
    local before, rent = w.money, w.rentals:lease(A).rent
    T.truthy(w.click("Renovations", wish.title, "Send a contractor"):find("start today", 1, true))
    local paid = before - w.money
    T.truthy(paid > 0)
    T.truthy(w.run(1500, 1, function() return w.look_home(A).finish.walls == wish.change.walls end), "done")
    w.run(3)
    T.equal(w.life.tenants:agreed(A), nil)
    T.equal(w.rentals:lease(A).rent >= rent, true)
    T.truthy(w.logged("VCL|TENANT|DONE|" .. A))
    -- The next one is about furniture: every other part was just done, or is not wanted.
    local t = w.life.tenants
    for _, k in ipairs({ "f", "l", "u" }) do t.homes[A].parts[k] = nil end
    for _, k in ipairs({ "d", "f", "l", "w" }) do t.homes[A].parts[k] = t.homes[A].day end
    local piece = w.wish(A, "piece")
    T.truthy(w.click("Renovations", piece.title, "Agree, same rent"):find("Agreed", 1, true))
    before = w.money
    T.truthy(w.click("Renovations", piece.title, "Buy it"):find("Delivered", 1, true))
    T.equal(before - w.money, w.life.letting.PIECES[piece.want])
    w.run(2)
    T.equal(w.core:can_change(A), true, "he may put it down")
    T.truthy(w.life.letting:job(A) ~= nil)
    local models = { bed = "prop_am_bed_queen_02a", fridge = "prop_am_fridge_01", sofa = SOFA, washer = "prop_am_washer_01a", tv = "prop_am_tv_55_01a", desk = "prop_am_desk_01a",
        storage = "prop_am_dresser_01a" }
    w.thing(A, models[piece.want], 2, 3)
    w.run(3)
    T.equal(w.life.letting:job(A), nil, "seen: " .. piece.want)
    T.equal(t:agreed(A), nil)
    w.run(2)
    T.equal(w.core:can_change(A), false, "and it is his home again")
    w.faults()
end)

T.test("4. a rent far too high is refused, and says so before being asked", function()
    local w = world()
    w.buy(A)
    w.let(A)
    local wish = w.wish(A, "paint")
    local rent = w.rentals:lease(A).rent
    w.life.pages.draft[A] = { uid = wish.uid, rent = rent * 3 }
    T.equal(w.row("Renovations", wish.title, "Chances").value, "Very unlikely")
    local said = w.click("Renovations", wish.title, "Propose")
    T.truthy(said:find("The answer is no", 1, true), said)
    w.run(2)
    T.equal(w.rentals:lease(A).rent, rent)
    T.equal(w.life.tenants:agreed(A), nil)
    -- A repair opens no door to a raise: there is no such row.
    T.equal(w.row("Tenants", "", "Raise"), nil)
    w.faults()
end)

T.test("5. a quarrel: repairs left undone, anger, a conflict in the app ; it can be settled with words, money or a lower rent", function()
    local w = world()
    w.thing(A, BASIN, -2, 5)
    w.buy(A)
    w.let(A)
    local t = w.life.tenants
    for _ = 1, 6 do
        if t:conflict(A) then break end
        if not w.life.incidents.open[A] then w.life.incidents.last[A] = nil w.incident(A, "leak") end
        w.run(700, 1, function() return t:conflict(A) ~= nil end)
    end
    local k = t:conflict(A)
    T.truthy(k ~= nil and k.level >= 1, "a conflict, anger " .. t:get(A).anger)
    local name = t:get(A).name
    T.truthy(w.row("Tenants", name, "Conflict") ~= nil)
    T.truthy(w.row("Tenants", name, "Offer money") ~= nil)
    local before, anger = w.money, t:get(A).anger
    w.click("Tenants", name, "Offer money")
    T.equal(before - w.money, k.price)
    T.equal(t:conflict(A), nil)
    T.truthy(t:get(A).anger < anger)
    w.faults()
end)

-- A tenant who is really angry, for good reasons.
local function furious(w, id, level)
    local t = w.life.tenants
    local r = t.homes[id]
    r.person.temper = 95
    for _ = 1, 40 do
        r.anger, r.grave, r.why = 100, 100, "r"
        w.run(41, 1, function() local s = t:scene(id) return s ~= nil and s.level >= level end)
        local s = t:scene(id)
        if s and s.level >= level then return s end
        if s then t:scene_done(id, s.uid, "fled") end
    end
end

T.test("6. a hostile scene: only when it is due, told of before, settled once, nobody left behind", function()
    local w = world()
    w.buy(A)
    w.let(A)
    -- The switch keeps them all away.
    w.life.rules:set("hostile", false)
    T.equal(furious(w, A, 2), nil)
    w.life.rules:set("hostile", true)
    local s = furious(w, A, 2)
    T.truthy(s ~= nil and s.level >= 2, "a scene is due")
    T.truthy(w.logged("VCL|TENANT|") ~= nil)
    -- In front of his door, in the street.
    local h = w.look_home(A)
    w.me = { x = h.x, y = h.y - 12, z = h.z, h = 0 }
    w.run(40, 0.1, function() return w.life.people:active() end)
    if w.life.people:active() then
        w.run(3, 0.1)
        w.me = { x = h.x + 200, y = h.y, z = h.z, h = 0 }       -- he runs
        w.run(60, 0.1)
    else
        w.life.tenants:scene_done(A, s.uid, "talked")
    end
    T.equal(w.life.people:active(), false)
    T.equal(w.life.tenants:scene_done(A, s.uid, "talked"), false, "told once")
    T.equal(next(w.peds), nil, "nobody is left")
    w.faults()
end)

T.test("6b. the tenant in person: at home when the owner comes, one of him, gone with the owner", function()
    local w = world()
    w.thing(A, SOFA, 1, 4)
    w.buy(A)
    w.let(A)
    local name = w.life.tenants:get(A).name
    T.truthy(w.click("Tenants", name, "Ask to come over"):find("expected", 1, true))
    w.run(1)
    w.enter(A)
    w.go(A, 0, 3)
    w.run(12, 0.1)
    local here = w.life.people:present(A)
    T.truthy(#here >= 1 and here[1].name == name, "he is there")
    w.leave()
    w.run(10, 0.1)
    T.equal(next(w.peds), nil, "gone")
    w.life.rules:set("people", false)
    w.enter(A)
    w.run(8, 0.1)
    T.equal(next(w.peds), nil, "switched off")
    w.faults()
end)

T.test("7. the end of a lease and the other home: nothing goes over to the next tenant nor to the neighbour", function()
    local w = world()
    w.thing(A, BASIN, -2, 5)
    w.buy(A)
    w.buy(B)
    w.let(A)
    w.let(B)
    w.incident(A, "tap")
    w.click("Maintenance", "Dripping faucet", "Do it myself")
    local first, other = w.life.tenants:get(A), w.life.tenants:get(B)
    T.truthy(w.click("Tenants", first.name .. " - ", "End the lease"):find("over", 1, true))
    w.run(3, 1)
    T.equal(w.life.tenants:get(A), nil)
    T.equal(w.life.incidents:job(A), nil)
    T.equal(w.core:hold(A), nil)
    T.equal(w.core:pass(A), nil)
    T.equal(w.life.tenants:get(B).name, other.name)
    w.let(A)
    local second = w.life.tenants:get(A)
    T.truthy(second.anger <= 10 and second.conflict == 0 and second.days <= 1, "a clean start")
    w.faults()
end)

T.test("8. a sale with everything open: nothing follows the home, and bought again it starts clean", function()
    local w = world()
    w.buy(A)
    local before = w.money
    -- The owner's own idea, in an empty home: paint, and other works from "Materials and light".
    T.truthy(w.run(60, 1, function() return w.dev:digest(A) ~= nil end))
    T.truthy(w.click("Renovations", w.core.index[A].name, "Paint it green myself"):find("paint is there", 1, true))
    T.truthy(w.life.letting:job(A) ~= nil)
    T.truthy(w.money < before)
    w.run(2, 1)
    T.truthy(w.core:sell(A))
    w.run(2)
    T.equal(w.core:owns(A), false)
    T.equal(w.life.letting:job(A), nil)
    T.equal(w.life.store:get(A, "paint"), nil)
    w.buy(A)
    w.run(2)
    T.equal(w.life.letting:job(A), nil)
    T.equal(w.life.value:works(A).spent, 0)
    T.equal(w.life.paint:job(A), nil)
    w.faults()
end)

T.test("materials and light: priced and paid, days of works, worth something at the resale but never a profit ; free in Creative", function()
    local w = world()
    w.buy(A)
    T.truthy(w.run(60, 1, function() return w.dev:digest(A) ~= nil end))
    local first, before = w.core:resale_price(A), w.money
    local home = w.row(w.core.index[A].name)
    local label = home.label
    local said = w.click(label, "Materials and light", "Floor", "Pale marble")
    T.truthy(said and said:find("builders start", 1, true), tostring(said))
    T.truthy(w.asked:find("from BuckMe", 1, true))
    local cost = before - w.money
    T.truthy(cost > 0)
    T.equal(w.look_home(A).finish.floor, "oak", "not yet")
    T.truthy(w.run(2500, 1, function() return w.look_home(A).finish.floor == "marble" end))
    local more = w.core:resale_price(A) - first
    T.truthy(more > 0 and more < cost, "worth " .. more .. " for " .. cost)
    -- Creative: at once, for nothing, and it brings nothing.
    T.truthy(w.click("Settings", "Difficulty", "Creative"):find("Creative", 1, true))
    before, first = w.money, w.core:resale_price(A)
    label = w.row(w.core.index[A].name).label
    w.click(label, "Materials and light", "Floor", "Black oak")
    T.equal(w.money, before)
    T.equal(w.look_home(A).finish.floor, "oak")
    T.equal(w.core:resale_price(A), first)
    w.faults()
end)

T.test("a save from before all this: rents go on, the condition is taken over, nothing is asked twice", function()
    local w = world()
    w.buy(A)
    w.let(A)
    -- What an older version knows: the lease alone, no block of the homes.
    w.run(130, 1)
    w.blocks = {}
    w.start()
    w.run(3)
    local t = w.life.tenants:get(A)
    T.truthy(t ~= nil and w.rentals:rented(A))
    T.equal(t.name, w.rentals:status(A).tenant)
    T.truthy(w.life.upkeep:general(A) > 50)
    local before, rent = w.money, w.rentals:lease(A).rent
    T.truthy(w.run(1300, 1, function() return w.money > before end), "the rent comes")
    T.equal(w.money - before, rent)
    w.faults()
end)

T.test("a home that is let cannot be sold: its tenant and what is broken stay where they belong", function()
    local w = world()
    w.thing(A, BASIN, -2, 5)
    w.buy(A)
    w.let(A)
    w.incident(A, "tap")
    T.equal(w.core:sell(A) == true, false)
    w.run(2)
    T.equal(w.core:owns(A), true)
    T.equal(w.life.incidents:count(), 1)
    w.faults()
end)

T.test("trial tools: each hurries what the modules do by themselves, and leaves the draw as it was", function()
    local w = world()
    w.thing(A, BASIN, -2, 5)
    w.buy(A)
    w.buy(B)
    local tools = require("vcl_trial_tools").new({ life = w.life, core = w.core, rentals = w.rentals, here = function() return w.me.x, w.me.y, w.me.z end,
        move = function(x, y, z, h) w.me = { x = x, y = y, z = z, h = h } return true end, hold = function(on) w.held = on end,
        collide = function() end, ground = function(x) return w.floor == true or x == 77 end, say = function() end })
    T.equal(tools:problem(A, "tap"), false, "nobody lives there")
    w.let(A)
    w.life.incidents.last[A] = { type = "tap", quiet = 50 }
    w.life.incidents.last[B] = nil
    T.equal(tools:problem(A, "boiler_that_is_not"), false)
    T.equal(tools:problem(A, "tap"), true)
    T.equal(w.life.incidents.last[B], nil)
    for _, t in ipairs(w.life.incidents.TYPES) do T.truthy(t.retired or t.chance > 0, t.key) end
    w.click("Maintenance", "Dripping faucet", "Do it myself")
    T.equal(tools:work(), false, "not from outside")
    -- The floor of the door never comes: held all the time, then back where he was.
    w.me = { x = 77, y = 5, z = 11, h = 0 }
    T.equal(tools:door(A), true)
    T.equal(tools:door(A), false, "one trip at a time")
    for _ = 1, 100 do tools:tick(0.1) T.equal(w.held, true) end
    T.equal(w.me.x ~= 77, true)
    for _ = 1, 10 do tools:tick(0.1) end
    T.equal(w.me.x, 77)
    T.equal(w.held, false)
    -- It comes: let go there.
    T.equal(tools:door(A), true)
    tools:tick(0.3)
    T.equal(w.held, true)
    w.floor = true
    tools:tick(0.3)
    T.equal(w.held, false)
    T.equal(w.me.x, w.core.index[A].entry.x)
    w.enter(A)
    T.equal(tools:work(), true)
    w.run(1)
    T.truthy(w.hints.hand and w.hints.hand:find("Dripping faucet", 1, true), tostring(w.hints.hand))
    T.equal(tools:wish(A) and tools:anger(A), true)
    w.run(200, 1)
    T.truthy(w.life.tenants:conflict(A) ~= nil)
    local row = tools:row(w.UI)
    T.equal(row.label, "Trial tools")
    row.menu.rows[1].fn()
    T.equal(tools:pace(), 20)
    w.faults()
end)
