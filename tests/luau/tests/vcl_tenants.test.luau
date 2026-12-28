-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL tenants: who they are, what they write, wishes, negotiation, conflicts, restarts. Simulated bank and save, no game.
local T = require("vise_test")
local Core = require("vcl_core")
local Rentals = require("vcl_rentals")
local Rules = require("vcl_rules")
local Pay = require("vcl_pay")
local Store = require("vcl_home_store")
local Tenants = require("vcl_tenants")
local People = require("vcl_tenant_people")
local Talk = require("vcl_tenant_talk")

local catalog = { { id = "a", name = "Apartment A", price = 200000, entry = { x = 0, y = 0, z = 0 } },
    { id = "b", name = "House B", price = 100000, entry = { x = 50, y = 0, z = 0 } } }

local ROOM = { remote = true, w = 8, d = 6, area = 48, rooms = 2, score = 50, market = 2000, openings = 0, doors = 0, partitions = 0,
    finish = { walls = "white", floor = "oak", ceiling = "white", light = "warm" },
    pieces = { tv = 1, bed = 2, sofa = 1, desk = 1, storage = 1, fridge = 1, washer = 1 } }

-- One player, one save. w.start() builds every module again on what is on the disk, as a new session would.
-- The host stops a callback after 120 000 steps, as the game does: long tests let frames pass.
local beats = 0
local function breathe(every)
    beats += 1
    if beats % (every or 14) == 0 then T.wait(0) end
end

local function world()
    local w = { money = 1000000, gen = 0, text = nil, blocks = {}, saves = true, notes = {}, logs = {}, rolls = {}, roll = 0.5,
        facts = ROOM, gain = 100, asked = 0, taken = 0 }
    w.bank = { balance = function() return w.money end, room = function() return 1e9 end,
        debit = function(n)
            if w.dead then return -1 end
            w.asked += 1
            if w.money < n then return 0 end
            w.money -= n
            w.taken += n
            if w.crash_debit then w.dead = true end
            return n
        end,
        credit = function(n) w.money += n return n end }
    local function writes() return w.saves and not w.dead end
    w.store = { load = function() return w.gen, w.text, nil end, save = function(_, t) if not writes() then return false end w.text = t return true end }
    local function slot(name)
        return { load = function() return w.gen, w.blocks[name], nil end,
            save = function(_, t) if not writes() or w.no_store then return false end w.blocks[name] = t return true end }
    end
    function w.start()
        w.dead = false
        local log = function(t) table.insert(w.logs, t) end
        local note = function(t) table.insert(w.notes, t) end
        local random = function() return #w.rolls > 0 and table.remove(w.rolls, 1) or w.roll end
        local c = Core.new({ catalog = w.catalog or catalog, store = w.store, bank = w.bank, log = log })
        c:sync()
        local s = Store.new({ slots = { slot("A"), slot("B") }, core = c, log = log })
        local rules, pay = Rules.new({ core = c }), Pay.new({ core = c, log = log })
        local t
        local r = Rentals.new({ core = c, log = log, notify = note, random = random,
            name_of = function(id, i) return t and t:name(id, i) end, on_let = function(id, i) if t then t:on_let(id, i) end end,
            on_stop = function(id, why) if t then t:on_stop(id, why) end end, may_leave = function(id) return not t or t:may_leave(id) end })
        t = Tenants.new({ core = c, rentals = r, store = s, rules = rules, pay = pay, random = random, log = log, notify = note,
            facts = function() return w.facts end,
            cost = function(_, wish) w.costed = wish return w.gain and { pro = 5000, gain_rent = w.gain, days = 3 } or nil end })
        w.c, w.s, w.r, w.t, w.pay, w.rules = c, s, r, t, pay, rules
        w.run(0)
        return t, r
    end
    function w.step(dt)
        breathe()
        w.c:sync()
        w.s:tick(dt)
        w.pay:tick()
        w.r:tick(dt)
        w.t:tick(dt)
    end
    function w.run(days)
        w.step(0)
        for _ = 1, days do w.step(40) end
    end
    function w.own(id)
        T.truthy(w.c:buy(id))
        for _ = 1, 4 do w.c:sync() end
        T.truthy(w.c:owns(id))
    end
    -- Lets a home; seed: who moves in.
    function w.let(id, seed)
        w.own(id)
        w.step(1)
        T.truthy(w.r:offer(id))
        w.rolls = { 0, (seed or 12345) / 100000 + 0.000001 }
        for _ = 1, 70 do
            if w.r:rented(id) then break end
            w.step(5)
        end
        w.rolls = {}
        T.equal(w.r:rented(id), true)
        return w.t:get(id)
    end
    function w.said(part)
        for _, n in ipairs(w.notes) do if string.find(n, part, 1, true) then return true end end
        return false
    end
    function w.logged(part)
        local n = 0
        for _, l in ipairs(w.logs) do if string.find(l, part, 1, true) then n += 1 end end
        return n
    end
    -- Runs until a wish is open.
    function w.wait_wish(id, most)
        for _ = 1, most or 80 do
            local wish = w.t:wish(id)
            if wish then return wish end
            w.run(1)
        end
        return w.t:wish(id)
    end
    -- Changes what he feels, as many bad or good days would.
    function w.feel(id, change)
        for k, v in pairs(change) do w.t.homes[id][k] = v end
    end
    return w
end

-- A seed whose person passes a test.
local function seed_of(test)
    for s = 1, 4000 do
        breathe(40)
        local p = People.person(s, 0, 2000)
        if test(p) then return s end
    end
    error("nobody like that")
end

T.test("a person comes from his seed: the same every time, able to pay, and different from the others", function()
    local names, profiles, linked, hot, hot_linked = {}, {}, 0, 0, 0
    for s = 1, 1000 do
        breathe(40)
        local p = People.person(s * 97, 0, 2500)
        T.truthy(p.income >= 5000 and p.budget > 2500 and p.budget < p.income * 0.55)
        T.truthy(p.age >= 18 and p.age <= 90 and p.household >= 1 and p.household <= 5)
        for _, k in ipairs({ "temper", "patience", "care" }) do T.truthy(p[k] >= 0 and p[k] <= 100) end
        T.truthy(p.look % 1 == 0 and #p.name <= 23)
        names[p.name] = true
        profiles[p.profile] = profiles[p.profile] or { n = 0, temper = 0 }
        profiles[p.profile].n += 1
        profiles[p.profile].temper += p.temper
        if p.linked then linked += 1 end
        if p.temper >= 90 then hot += 1 end
    end
    local n = 0
    for _ in pairs(names) do n += 1 end
    T.truthy(n > 600)
    T.truthy(linked >= 20 and linked <= 65)
    T.truthy(hot >= 2 and hot <= 60)
    local kinds = 0
    for _, p in pairs(profiles) do
        kinds += 1
        T.truthy(p.temper / p.n > 38 and p.temper / p.n < 62)       -- no profile is more violent than another
    end
    T.equal(kinds, 11)
    local one, two = People.person(4242, 0, 1000), Tenants.person(4242, 0, 1000)
    for k, v in pairs(one) do if type(v) ~= "table" then T.equal(two[k], v) end end
    T.equal(People.person(4242, 9, 1000).name, Rentals.TENANTS[9])
    T.equal(People.person(4242, 9, 1000).sex, "f")
end)

T.test("every message is short, plain and complete, in several wordings", function()
    local longest = 0
    local function check(text)
        T.truthy(#text > 5 and #text <= Talk.TEXT, #text .. ": " .. text)
        T.truthy(not string.find(text, "[^\32-\126]"), text)
        T.truthy(not string.find(text, "[{}]"), text)
        longest = math.max(longest, #text)
    end
    local people = {}
    for _, m in ipairs({ { "casual", "artist" }, { "formal", "executive" }, { "warm", "family" }, { "blunt", "family", 90 } }) do
        people[m[1]] = { profile = m[2], temper = m[3] or 10 }
        T.equal(Talk.manner(people[m[1]]), m[1])
    end
    local seen = {}
    for _, row in ipairs(Talk.all()) do
        T.truthy(Talk.EVENTS[row[1]], row[1])
        seen[row[1]] = (seen[row[1]] or 0) + 1
        breathe(1)
        for why in pairs(Talk.WHY) do
            for way = 0, 3 do
                -- n picks the wording by its remainder and the way out by its sevenths
                for n = way * 7, way * 7 + 6 do
                    if n % 6 == (row[3] - 1) then check(Talk.say(row[1], people[row[2]], n, { rent = 1250000, what = "the washing machine", why = why, days = 10 })) end
                end
            end
        end
    end
    for name in pairs(Talk.EVENTS) do if name ~= "wish" then T.truthy(seen[name] >= 8, name) end end
    local Finish, Doors = require("vcl_finishes"), require("vcl_inner_doors")
    for o, w in ipairs(Talk.WISHES) do
        breathe(1)
        for _, p in pairs(people) do for n = 0, 29 do check(Talk.wish(o, p, n)) end end
        if w.kind == "doors" then T.truthy(Doors.model(w.to))
        elseif w.kind ~= "piece" then T.truthy(Finish.get(w.kind == "paint" and "walls" or w.kind, w.to), w.to) end
    end
    T.truthy(longest + 25 <= 150)
end)

T.test("somebody moves in: one name everywhere, the same person after a restart", function()
    local w = world()
    w.start()
    local t = w.let("a", 777)
    T.equal(w.r:status("a").tenant, t.name)
    T.truthy(w.said(t.name .. " moved into Apartment A"))
    T.equal(t.trust, 50)
    T.equal(t.anger, 0)
    T.truthy(t.budget > t.rent)
    T.equal(w.t:inbox()[1].kind, "thanks")
    w.start()
    local again = w.t:get("a")
    for _, k in ipairs({ "name", "job", "age", "income", "budget", "profile", "trust", "patience", "look" }) do T.equal(again[k], t[k]) end
    T.equal(w.r:status("a").tenant, t.name)
    T.equal(w.t:list()[1].id, "a")
    T.equal(w.t:care("a"), t.person.care)
    T.equal(w.t:get("b"), nil)
    local key = w.t:inbox()[1].key
    T.equal(w.t:read(key), true)
    T.equal(#w.t:inbox(), 0)
    T.equal(w.t:read(key), false)
end)

T.test("a lease from before tenants had a life keeps its name, neutral, with no wish at once", function()
    local w = world()
    w.start()
    w.own("a")
    T.truthy(w.c:set_data("a", "rent", "2;let;5;1800;600;36000;0;20;0;0;0;24600;20;71;80;0"))
    w.start()
    local t = w.t:get("a")
    T.equal(t.name, Rentals.TENANTS[5])
    T.equal(t.trust, 50)
    T.equal(t.anger, 0)
    T.equal(t.satisfaction, 71)
    T.truthy(t.budget > 1800)
    T.equal(w.t:wish("a"), nil)
    w.run(8)
    T.equal(w.t:wish("a"), nil)
    T.truthy(w.wait_wish("a"))
    -- a record left from another lease is not his
    w.s:set("a", "ten", "1;99;-3;5000;9;9;99;99;0;1;9;3;1;0;0;-;r;0;0;9000", true)
    w.start()
    T.equal(w.t:get("a").name, Rentals.TENANTS[5])
    T.equal(w.t:get("a").anger, 0)
end)

T.test("wishes: not before day 15, one at a time, only what this home allows, not the same part within a year", function()
    local w = world()
    w.start()
    w.let("a", 31)
    w.run(13)
    T.equal(w.t:wish("a"), nil)
    local wish = w.wait_wish("a")
    T.truthy(wish)
    T.truthy(w.t:get("a").days >= 15)
    T.truthy(wish.kind == "paint" or wish.kind == "floor" or wish.kind == "light")     -- nothing else is missing there
    T.truthy(wish.change[wish.part] ~= ROOM.finish[wish.part])
    T.equal(wish.state, "open")
    T.truthy(wish.left > 0 and wish.fair >= 2000 and wish.importance >= 1 and wish.importance <= 3)
    T.equal(w.t:inbox()[1].kind, "wish")
    T.equal(w.t:inbox()[1].text, wish.text)
    local parts = { [wish.part] = w.t:get("a").days }
    T.truthy(w.t:refuse("a"))
    T.equal(w.t:wish("a"), nil)
    for _ = 1, 500 do
        w.run(1)
        local x = w.t:wish("a")
        if x then
            local now = w.t:get("a").days
            T.truthy(parts[x.part] == nil or now - parts[x.part] >= 360)
            parts[x.part] = now
            w.t:refuse("a")
        end
    end
    -- what cannot be done is not asked for
    local function kinds(facts, gain)
        local v, out = world(), {}
        v.facts, v.gain = facts, gain
        v.start()
        v.let("a", 31)
        for k = 1, 5 do
            v.roll = k / 6
            local x = v.wait_wish("a", 70)
            if x then
                out[x.kind .. ":" .. tostring(x.want)] = true
                v.t:refuse("a")
            end
        end
        return out
    end
    T.equal(next(kinds(nil, 100)), nil)
    T.equal(next(kinds(ROOM, nil)), nil)
    T.equal(next(kinds({ remote = false, openings = 3, doors = 0, pieces = { desk = 1, storage = 1 } }, 100)), nil)
    local bare = kinds({ remote = true, openings = 2, doors = 0, pieces = {}, finish = {} }, 100)
    T.truthy(next(bare))
    for k in pairs(kinds({ remote = false, openings = 2, doors = 0, pieces = {} }, 100)) do
        T.truthy(k == "piece:desk" or k == "piece:storage", k)
    end
end)

T.test("a gift is accepted, a fair rent is accepted, an absurd one refused, and the budget is never passed", function()
    local w = world()
    w.start()
    w.let("a", 812)
    local wish = w.wait_wish("a")
    T.truthy(wish.fair > 2000)
    local p, label = w.t:odds("a", 2000)
    T.equal(p, 1)
    T.equal(label, "Very likely")
    T.equal(w.t:odds("a", wish.fair), 1)
    T.equal(select(2, w.t:odds("a", 9000)), "Very unlikely")
    T.equal(select(2, w.t:propose("a", 2000.5)), "bad_rent")
    T.equal(w.t:propose("a", 9000), "refuse")
    T.truthy(w.t:get("a").trust < 50)
    T.equal(w.t:propose("a", wish.fair), "accept")
    local a = w.t:agreed("a")
    T.equal(a.rent, wish.fair)
    T.equal(a.uid, wish.uid)
    T.equal(a.state, "agreed")
    T.truthy(a.promised_days >= 10)
    T.equal(w.t:wish("a"), nil)
    T.equal(select(2, w.t:propose("a", 2000)), "none")
    T.equal(select(2, w.t:refuse("a")), "agreed")
    T.equal(w.r:status("a").rent, 2000)
end)

T.test("the likelihood shown is the truth: certain is accepted, nothing is refused, and it goes down as the rent goes up", function()
    local w = world()
    w.start()
    w.let("a", 812)
    w.wait_wish("a")
    local r = w.t.homes["a"]
    local saved = Tenants.encode(r)
    saved.ten ..= ";" .. r.day
    local tried, agreed, expected = 0, 0, 0
    local budget = r.person.budget
    for luck = 0, 100, 10 do
        for rent = 2000, 2400, 20 do
            breathe(4)
            local x = Tenants.decode(saved)
            x.q.luck = luck
            w.t.homes["a"] = x
            local p = w.t:odds("a", rent)
            local further = w.t:odds("a", rent + 20)
            T.truthy(further <= p)
            local answer, more = w.t:propose("a", rent)
            if answer == "think" then
                x.q.due = x.day
                w.run(1)
                answer = w.t:agreed("a") and "accept" or w.t:wish("a") and w.t:wish("a").state or "drop"
            end
            if p == 1 then T.equal(answer, "accept") end
            if p == 0 then T.truthy(answer ~= "accept") end
            if answer == "accept" then T.truthy(rent <= budget) end
            if answer == "counter" and more then T.truthy(more < rent and more > 2000 and more <= budget) end
            if p > 0 and p < 1 then
                tried += 1
                expected += p
                if answer == "accept" then agreed += 1 end
            end
        end
    end
    T.truthy(tried >= 10)
    T.truthy(math.abs(agreed - expected) / tried < 0.15, agreed .. " / " .. expected .. " of " .. tried)
end)

T.test("the same offer gets the same answer, also after a reload; three offers at most", function()
    local w = world()
    w.start()
    w.let("a", seed_of(function(p) return p.budget > 2700 and p.temper < 60 end))
    w.gain = 160
    local wish = w.wait_wish("a")
    local r = w.t.homes["a"]
    r.q.luck, r.q.thought = 20, true
    local top = 0
    for rent = 2000, 2700, 5 do if (w.t:odds("a", rent)) > 0 then top = rent end end
    local first, figure = w.t:propose("a", top)
    T.equal(first, "counter")
    T.truthy(figure > 2000 and figure < top)
    local trust = w.t:get("a").trust
    for _ = 1, 4 do
        w.start()
        w.roll = math.random()
        local answer, again = w.t:propose("a", top)
        T.equal(answer, "counter")
        T.equal(again, figure)
        T.equal(w.t:wish("a").state, "counter")
        T.equal(w.t:wish("a").counter, figure)
        T.equal(w.t:wish("a").offer, top)
    end
    T.equal(w.t:get("a").trust, trust)                  -- repeating oneself costs nothing and wins nothing
    T.equal(w.t:odds("a", figure), 1)
    T.equal(w.t:odds("a", top), 0)                      -- known now
    T.equal(w.t:propose("a", top - 1), "counter")
    T.equal(w.t:propose("a", 9000), "drop")
    T.equal(w.t:wish("a"), nil)
    T.truthy(wish.uid ~= (w.wait_wish("a", 200) or {}).uid)
end)

T.test("he may think about it for a few days, and the answer does not depend on reloading", function()
    local answers = {}
    for run = 1, 2 do
        local w = world()
        w.start()
        w.let("a", 812)
        w.wait_wish("a")
        local r = w.t.homes["a"]
        local got
        -- an offer in the uncertain zone, from somebody who hesitates
        for n = 1, 60 do
            r.q.n = n
            if People.hash(r.seed, n, 31) % 100 < 35 then break end
        end
        r.q.luck = 70
        local low = w.t:wish("a").fair
        got = w.t:propose("a", low + 1)
        T.equal(got, "think")
        T.equal(w.t:wish("a").state, "thinking")
        T.equal(w.t:propose("a", low + 2), "think")
        T.equal(select(2, w.t:postpone("a")), "thinking")
        for d = 1, 6 do
            w.run(1)
            if run == 2 and d % 3 == 0 then w.start() end
        end
        local a = w.t:agreed("a")
        answers[run] = a and a.rent or w.t:wish("a").state
        T.equal(answers[run], low + 1)
        T.truthy(w.logged("|TENANT|AGREED|") == 1)
    end
    T.equal(answers[1], answers[2])
end)

T.test("the new rent starts when the works are done, not before, once, whatever restarts there are", function()
    local w = world()
    w.start()
    w.let("a", 812)
    local wish = w.wait_wish("a")
    T.equal(w.t:propose("a", wish.fair), "accept")
    w.start()
    w.run(3)
    T.equal(w.r:status("a").rent, 2000)
    T.equal(w.t:agreed("a").rent, wish.fair)
    T.equal(select(2, w.t:work_done("a", wish.uid + 1, "self")), "none")
    T.equal(w.t:work_started("a", wish.uid), true)
    w.start()
    T.equal(w.t:agreed("a").state, "working")
    T.equal(w.r:status("a").rent, 2000)
    local trust = w.t:get("a").trust
    T.equal(w.t:work_done("a", wish.uid, "contractor"), true)
    T.equal(w.r:status("a").rent, wish.fair)
    T.truthy(w.t:get("a").trust > trust)
    T.equal(w.t:agreed("a"), nil)
    T.equal(select(2, w.t:work_done("a", wish.uid, "contractor")), "none")
    trust = w.t:get("a").trust
    w.start()
    T.equal(w.r:status("a").rent, wish.fair)
    T.equal(w.t:get("a").trust, trust)
    T.equal(w.logged("|RENT|NEW_RENT|"), 1)
end)

T.test("works finished while nothing can be saved: the rent follows later, once; cut in between, the same", function()
    local w = world()
    w.start()
    w.let("a", 812)
    local wish = w.wait_wish("a")
    T.equal(w.t:propose("a", wish.fair), "accept")
    local job = { kind = "x" }
    w.c.job = job                                       -- a purchase is under way
    T.equal(w.t:work_done("a", wish.uid, "self"), true)
    T.equal(w.r:status("a").rent, 2000)
    w.c.job = nil
    w.start()                                           -- and the game is stopped there
    T.equal(w.t:agreed("a"), nil)
    w.step(2)
    T.equal(w.r:status("a").rent, wish.fair)
    T.equal(w.logged("|TENANT|DONE|"), 1)
    -- stopped after the rent, before the tenant's own record
    local v = world()
    v.start()
    v.let("a", 812)
    wish = v.wait_wish("a")
    T.equal(v.t:propose("a", wish.fair), "accept")
    local set = v.r.set_rent
    v.r.set_rent = function(...)
        local ok = set(...)
        v.no_store = true
        return ok
    end
    v.t:work_done("a", wish.uid, "self")
    v.no_store = false
    v.start()
    v.step(2)
    T.equal(v.r:status("a").rent, wish.fair)
    T.equal(v.t:agreed("a"), nil)
    T.equal(v.t:wish("a"), nil)
    T.equal(v.t.homes["a"].raises, 1)
end)

T.test("an answer that cannot be saved is not given, and nothing changes", function()
    local w = world()
    w.start()
    w.let("a", 812)
    local wish = w.wait_wish("a")
    w.no_store = true
    local ok, code = w.t:propose("a", wish.fair)
    T.equal(ok, false)
    T.equal(code, "save_failed")
    T.equal(w.t:agreed("a"), nil)
    T.equal(w.t:wish("a").state, "open")
    T.equal(w.t:refuse("a"), false)
    T.equal(w.t:postpone("a"), false)
    T.equal(w.t:get("a").trust, 50 + (w.t:get("a").days >= 30 and 1 or 0))
    w.no_store = false
    T.equal(w.t:propose("a", wish.fair), "accept")
end)

T.test("a gift is worth more than a raise, and raise after raise wears trust and patience for the next one", function()
    local function deal(gift)
        local w = world()
        w.start()
        w.let("a", 812)
        local wish = w.wait_wish("a")
        T.equal(w.t:propose("a", gift and 2000 or wish.fair), "accept")
        T.equal(w.t:work_done("a", wish.uid, "self"), true)
        return w.t:get("a"), w
    end
    local a, w = deal(true)
    local b, v = deal(false)
    T.equal(a.rent, 2000)
    T.truthy(b.rent > 2000)
    T.truthy(a.trust > b.trust and a.satisfaction > b.satisfaction)
    -- the next wish, with everything else equal
    local function next_fair(x)
        x.feel("a", { trust = 60 })
        x.r:adjust("a", { sat = -100 })
        x.r:adjust("a", { sat = 80 })
        x.t.homes["a"].next = 0
        x.facts = table.clone(ROOM)
        local wish = x.wait_wish("a")
        x.t.homes["a"].q.imp = 1
        return wish and x.t:wish("a").fair - x.r:status("a").rent
    end
    T.truthy(next_fair(w) > next_fair(v))
    local trust = v.t:get("a").trust
    T.equal(v.t:propose("a", v.t:wish("a").fair + 0), "accept")
    T.truthy(v.t:get("a").trust < trust)                -- the second raise within a year
end)

T.test("a wish left without an answer: a reminder, then he gives up, a little angry", function()
    local w = world()
    w.start()
    w.let("a", 812)
    local wish = w.wait_wish("a")
    T.equal(w.t:postpone("a"), true)
    T.equal(w.t:wish("a").state, "postponed")
    T.truthy(w.t:wish("a").left > wish.left)
    T.equal(w.t:postpone("a"), true)
    T.equal(select(2, w.t:postpone("a")), "too_often")
    w.run(w.t:wish("a").left + 1)
    T.truthy(w.t:get("a").anger > 0)
    T.truthy(w.t:wish("a"))
    w.start()
    w.run(w.t:wish("a").left + 1)
    T.equal(w.t:wish("a"), nil)
    local t = w.t:get("a")
    T.truthy(t.anger > 0 and t.anger < 35)
    T.equal(t.history[1].label, "Gave up asking")
end)

T.test("promised works that never come: three complaints, then the agreement is lost and the rent never moved", function()
    local w = world()
    w.start()
    w.let("a", 812)
    local wish = w.wait_wish("a")
    T.equal(w.t:propose("a", wish.fair), "accept")
    for _ = 1, 70 do w.run(1) end
    T.equal(w.logged("|EVENT|a|works_late"), 3)
    T.equal(w.t:agreed("a"), nil)
    T.equal(w.r:status("a").rent, 2000)
    T.truthy(w.t:get("a").anger > 20)
    T.equal(select(2, w.t:work_done("a", wish.uid, "self")), "none")
    T.equal(w.r:status("a").rent, 2000)
end)

-- Plays `days` days, `each` being called every day; restart: builds everything again from the save every n days. Three:
-- vcl_rentals writes the age of a lease every two minutes, which is three days; less than that is lost with a restart.
local function play(w, days, each, restart)
    for d = 1, days do
        w.run(1)
        if restart and d % restart == 0 then w.start() end
        each(d)
    end
end

T.test("turning down every single wish, for years, never goes past a complaint", function()
    -- the hottest and best connected person there is, in the hardest mode
    local seed = seed_of(function(p) return p.temper >= 88 and p.linked end)
    local w = world()
    w.facts = { remote = true, openings = 2, doors = 0, pieces = {}, finish = {}, market = 2000 }
    w.start()
    T.truthy(w.rules:set_mode("hard"))
    w.let("a", seed)
    local worst, refused = 0, 0
    play(w, 900, function()
        if not w.r:rented("a") then return end
        if w.t:wish("a") then
            w.t:refuse("a")
            refused += 1
        end
        local c = w.t:conflict("a")
        worst = math.max(worst, c and c.level or 0)
        T.equal(w.t:scene("a"), nil)
    end)
    T.truthy(refused >= 5)
    T.truthy(worst <= 1)
    T.equal(w.logged("level=2"), 0)
end)

-- What a tenant left with urgent repairs goes through: a line a day.
local function neglect(seed, days, restart, mode, change)
    local w = world()
    w.start()
    if mode then T.truthy(w.rules:set_mode(mode)) end
    w.let("a", seed)
    w.r.since = 0
    if change then change(w) end
    local seen, story = {}, {}
    play(w, days, function(d)
        if not w.r:rented("a") then table.insert(story, "gone") return end
        if d % 12 == 5 and d < 140 then w.t:event("a", "ignored", { sev = 3 }) end
        local s, c = w.t:scene("a"), w.t:conflict("a")
        if s and not seen[s.uid] then
            seen[s.uid] = true
            table.insert(seen, { level = s.level, kind = s.kind, day = w.t:get("a").days, uid = s.uid })
        end
        if s and d % 2 == 0 then
            T.equal(w.t:scene_done("a", s.uid, "fled"), true)
            T.equal(select(2, w.t:scene_done("a", s.uid, "fled")), "none")
        end
        table.insert(story, (c and c.level .. c.step or "-") .. w.t:get("a").anger)
    end, restart)
    return w, seen, story
end

T.test("urgent repairs left for months: the ladder, announced each time, ten days apart, each level once", function()
    local seed = seed_of(function(p) return p.linked and p.temper > 50 and p.temper < 80 end)
    local w, seen = neglect(seed, 220)
    T.equal(#seen, 3)
    for i, s in ipairs(seen) do
        T.equal(s.level, i + 1)
        if i > 1 then T.truthy(s.day - seen[i - 1].day >= 10) end
    end
    T.truthy(seen[1].kind == "wait" or seen[1].kind == "insult" or seen[1].kind == "fight")
    T.truthy(seen[2].kind == "gang" or seen[2].kind == "follow")
    T.equal(seen[3].kind, "ambush")
    T.equal(w.logged("|CONFLICT|a|level=1"), 1)
    T.equal(w.logged("|CONFLICT|a|level=4"), 1)
    T.truthy(w.taken == 200000)                         -- the home, and nothing else: no money moves by itself
end)

T.test("the same story with the game restarted every three days", function()
    local seed = seed_of(function(p) return p.linked and p.temper > 50 and p.temper < 80 end)
    local _, seen, story = neglect(seed, 110)
    local _, again, retold = neglect(seed, 110, 3)
    T.equal(#seen, #again)
    for i, s in ipairs(seen) do
        T.equal(again[i].level, s.level)
        T.equal(again[i].kind, s.kind)
        T.equal(again[i].day, s.day)
        T.equal(again[i].uid, s.uid)
    end
    for i, line in ipairs(story) do T.equal(retold[i], line, "day " .. i) end
end)

T.test("an ordinary tenant never reaches the ambush; without hostile events nothing goes past a complaint", function()
    local seed = seed_of(function(p) return not p.linked and p.temper > 50 and p.temper < 85 end)
    local w, seen = neglect(seed, 200)
    for _, s in ipairs(seen) do T.truthy(s.level < 4) end
    T.equal(w.logged("level=4"), 0)
    local v, none = neglect(seed, 120, nil, nil, function(x) T.truthy(x.rules:set("hostile", false)) end)
    T.equal(#none, 0)
    T.equal(v.logged("|CONFLICT|a|level=1"), 1)
    T.equal(v.logged("|CONFLICT|a|level=2"), 0)
    local c, nobody = neglect(seed, 120, nil, "creative")
    T.equal(#nobody, 0)
    T.equal(c.logged("|CONFLICT|"), 0)
end)

T.test("warnings come before the levels, with a way out, and a quick repair stops everything", function()
    local w = world()
    w.start()
    w.let("a", seed_of(function(p) return p.temper > 40 and p.temper < 60 end))
    w.run(5)
    w.t:event("a", "ignored", { sev = 3 })
    w.run(1)
    local c = w.t:conflict("a")
    T.equal(c.level, 1)
    T.equal(c.reason, "Repairs were left waiting")
    T.truthy(table.find(c.ways, "fix") and table.find(c.ways, "talk") and table.find(c.ways, "pay") and table.find(c.ways, "evict"))
    T.truthy(c.price > 0)
    w.t:event("a", "ignored", { sev = 3 })
    w.run(5)
    T.equal(w.t:conflict("a").step, "talk")             -- not before ten days
    w.run(3)
    T.equal(w.t:conflict("a").step, "warn")
    T.equal(w.t:conflict("a").level, 1)
    T.equal(w.t:scene("a"), nil)
    local warned = false
    for _, m in ipairs(w.t:inbox()) do warned = warned or m.kind == "warn" and m.severity == 3 end
    T.truthy(warned)
    T.equal(w.t:may_leave("a"), false)
    T.equal(w.t:calm("a", "fix"), true)
    T.equal(w.t:conflict("a").step, "promise")
    T.equal(select(2, w.t:calm("a", "fix")), "not_possible")
    w.start()
    w.run(4)
    T.equal(w.t:scene("a"), nil)
    w.t:event("a", "fixed", { how = "self", days = 2, sev = 3 })
    T.equal(w.t:conflict("a"), nil)
    for _, m in ipairs(w.t:inbox()) do T.truthy(m.kind ~= "warn") end    -- old threats are put away
    T.truthy(w.t:get("a").anger <= 15)
    -- a promise that is not kept
    local v = world()
    v.start()
    v.let("a", 812)
    v.run(5)
    v.t:event("a", "ignored", { sev = 3 })
    v.t:event("a", "ignored", { sev = 1 })
    v.run(1)
    T.equal(v.t:calm("a", "fix"), true)
    local anger = v.t:get("a").anger
    v.run(9)
    T.truthy(v.t:get("a").anger > anger)
    T.truthy(v.t:conflict("a").step ~= "promise")
end)

local function quarrel()
    local w = world()
    w.start()
    w.let("a", 812)
    w.run(5)
    w.t:event("a", "ignored", { sev = 3 })
    w.t:event("a", "ignored", { sev = 1 })
    w.run(1)
    T.truthy(w.t:conflict("a"))
    return w
end

T.test("with the real loss of satisfaction, he settles his scores before he leaves", function()
    local w = world()
    w.start()
    w.let("a", seed_of(function(p) return p.temper > 50 and p.temper < 80 and not p.linked end))
    local top, gone = 0, nil
    play(w, 200, function(d)
        if not w.r:rented("a") then gone = gone or d return end
        if d % 12 == 5 and d < 60 then
            w.t:event("a", "ignored", { sev = 3 })
            w.r:adjust("a", { sat = -30 })                  -- what vcl_incidents does
        end
        local s = w.t:scene("a")
        if s then
            top = math.max(top, s.level)
            w.t:scene_done("a", s.uid, "gone")
        end
    end)
    T.equal(top, 3)
    T.truthy(gone)
end)

T.test("money offered to a tenant is taken once and settles the quarrel, also when the game stops in the middle", function()
    local w = quarrel()
    local price, money = w.t:conflict("a").price, w.money
    T.equal(w.t:calm("a", "pay"), true)
    T.equal(w.money, money - price)
    T.equal(w.t:conflict("a"), nil)
    T.equal(select(2, w.t:calm("a", "pay")), "none")
    w.start()
    T.equal(w.t:conflict("a"), nil)
    T.equal(w.money, money - price)
    -- not enough money
    w = quarrel()
    w.money = 10
    T.equal(select(2, w.t:calm("a", "pay")), "insufficient")
    T.equal(w.t:conflict("a").step, "talk")
    T.equal(w.money, 10)
    -- stopped right after the bank was asked
    w = quarrel()
    money = w.money
    w.crash_debit = true
    w.t:calm("a", "pay")
    w.crash_debit = false
    T.equal(w.money, money - price)
    w.start()
    w.step(2)
    T.equal(w.t:conflict("a"), nil)
    T.equal(w.money, money - price)
    -- the same, and the balance moved since: the player says, then it follows
    for _, taken in ipairs({ true, false }) do
        w = quarrel()
        w.crash_debit = true
        w.t:calm("a", "pay")
        w.crash_debit = false
        w.money -= 77
        local asked = w.asked
        w.start()
        w.step(2)
        T.truthy(w.pay:to_verify())
        T.truthy(w.t:conflict("a"))
        T.equal(#w.t:conflict("a").ways, 0)
        T.equal(w.pay:resolve(taken), true)
        w.step(2)
        T.equal(w.t:conflict("a") == nil, taken)
        T.equal(w.asked, asked)
    end
end)

T.test("the other ways out: words, a lower rent, the end of the lease", function()
    local w = quarrel()
    w.feel("a", { trust = 95, respect = 95, anger = 44 })
    local ok, text = w.t:calm("a", "talk")
    T.equal(ok, true)
    T.equal(type(text), "string")
    T.equal(w.t:conflict("a"), nil)
    w = quarrel()
    w.feel("a", { trust = 0, respect = 0 })
    T.equal(w.t:calm("a", "talk"), true)
    T.truthy(w.t:conflict("a"))
    T.equal(select(2, w.t:calm("a", "talk")), "not_possible")
    T.equal(w.t:calm("a", "rent"), true)
    T.equal(w.r:status("a").rent, 1800)
    T.equal(w.t:conflict("a"), nil)
    w.start()
    T.equal(w.r:status("a").rent, 1800)
    -- the core is busy: the rent goes down a moment later, once
    w = quarrel()
    w.c.job = { kind = "x" }
    T.equal(w.t:calm("a", "rent"), true)
    T.equal(w.r:status("a").rent, 2000)
    w.c.job = nil
    w.start()
    w.step(2)
    w.step(2)
    T.equal(w.r:status("a").rent, 1800)
    T.equal(w.t:conflict("a"), nil)
    w = quarrel()
    T.equal(w.t:calm("a", "evict"), true)
    T.equal(w.r:status("a"), nil)
    T.equal(w.t:get("a"), nil)
end)

T.test("an angry tenant pays late: every rent arrives, once", function()
    local w = world()
    w.start()
    T.truthy(w.rules:set_mode("hard"))
    w.let("a", 812)
    local start, late = w.money, 0
    play(w, 300, function()
        w.feel("a", { anger = 58, grave = 0, trust = 5 })
        w.r:adjust("a", { sat = 5 })
        if w.r:status("a").held > 0 then late += 1 end
    end, 3)
    local s = w.r:status("a")
    T.truthy(late > 0)
    T.truthy(w.logged("|RENT|LATE|") >= 2)
    T.equal(w.money, start + s.earned)
    T.equal(s.earned + s.owed, s.rent * 10)
    -- the switch
    local v = world()
    v.start()
    T.truthy(v.rules:set("unpaid", false))
    v.let("a", 812)
    play(v, 200, function() v.feel("a", { anger = 58, grave = 0, trust = 5 }) v.r:adjust("a", { sat = 5 }) end)
    T.equal(v.logged("|RENT|LATE|"), 0)
end)

T.test("the lease ends, the home is sold, another save is loaded: nothing is left, nothing passes to the next one", function()
    local w = world()
    w.start()
    local first = w.let("a", 812)
    local wish = w.wait_wish("a")
    w.t:propose("a", wish.fair)
    w.t:event("a", "ignored", { sev = 3 })
    w.t:event("a", "ignored", { sev = 3 })
    w.run(1)
    T.truthy(w.t:conflict("a") and w.t:agreed("a"))
    local uid = w.t:conflict("a").uid
    T.equal(w.r:stop("a"), true)
    for _, k in ipairs({ "ten", "req", "con", "hist" }) do T.equal(w.s:get("a", k), nil) end
    T.equal(w.t:get("a"), nil)
    T.equal(w.t:agreed("a"), nil)
    T.equal(w.t:conflict("a"), nil)
    T.equal(#w.t:inbox(), 0)
    T.equal(select(2, w.t:propose("a", 1)), "not_ready")
    w.step(1)
    T.truthy(w.r:offer("a"))
    w.rolls = { 0, 812 / 100000 + 0.000001 }                      -- even the same draw makes somebody else
    for _ = 1, 40 do if not w.r:rented("a") then w.step(5) end end
    local second = w.t:get("a")
    T.truthy(second.name ~= first.name or second.job ~= first.job)
    T.equal(second.anger, 0)
    T.equal(second.trust, 50)
    T.equal(w.r:status("a").rent, 2000)
    T.equal(select(2, w.t:work_done("a", wish.uid, "self")), "none")
    T.equal(select(2, w.t:scene_done("a", uid, "won")), "none")
    -- stopped before the tenant's record was erased
    w.no_store = true
    T.equal(w.r:stop("a"), true)
    w.no_store = false
    w.start()
    T.equal(w.t:get("a"), nil)
    T.equal(w.s:get("a", "ten"), nil)
    T.truthy(w.c:sell("a"))
    for _ = 1, 6 do w.step(1) end
    T.equal(w.c:owns("a"), false)
    T.equal(#w.t:list(), 0)
    -- another game
    local x = world()
    x.start()
    x.let("a", 5)
    local text, blocks = x.text, table.clone(x.blocks)
    x.gen, x.text, x.blocks = 1, nil, {}
    x.step(1)
    T.equal(#x.t:list(), 0)
    T.equal(x.t:get("a"), nil)
    x.gen, x.text, x.blocks = 2, text, blocks
    x.step(1)
    x.step(1)
    T.equal(#x.t:list(), 1)
end)

T.test("a tenant who has had enough says so, then goes, the rent paid; a content one stays", function()
    local w = world()
    w.start()
    local t = w.let("a", 812)
    local warned
    play(w, 400, function(d)
        if not w.r:rented("a") then return end
        w.feel("a", { trust = 5, anger = 34, grave = 0 })
        w.r:adjust("a", { sat = 30 - w.r:status("a").satisfaction })
        if not warned then
            for _, h in ipairs(w.t:get("a").history) do if h.label == "May leave" then warned = d end end
        end
    end)
    T.truthy(warned)
    T.equal(w.r:rented("a"), false)
    T.truthy(w.said(t.name .. " has moved out of Apartment A."))
    T.truthy(w.logged("why=moved out") == 1)
    local v = world()
    v.start()
    v.let("a", 812)
    v.run(400)
    T.equal(v.r:rented("a"), true)
end)

T.test("what is written stays short, reads back as written, and damaged texts are ignored", function()
    local w = quarrel()
    w.t.homes["a"].next = 0
    w.feel("a", { anger = 50, parts = { u = 1000, d = 1010, l = 1020 } })
    w.wait_wish("a", 10)
    local wish = w.t:wish("a")
    T.truthy(wish)
    w.t:propose("a", 9000)
    w.run(1)
    local n, all = {}, 0
    for _, k in ipairs({ "ten", "req", "con", "hist" }) do
        n[k] = #(w.s:get("a", k) or "")
        if k ~= "hist" then all += n[k] end
    end
    T.truthy(n.ten > 0 and n.ten <= 95, "ten " .. n.ten)
    T.truthy(n.req > 0 and n.req <= 75, "req " .. n.req)
    T.truthy(n.con > 0 and n.con <= 30, "con " .. n.con)
    T.truthy(n.hist <= 90, "hist " .. n.hist)
    T.truthy(all <= 180)
    local r = w.t.homes["a"]
    local texts = Tenants.encode(r)
    texts.ten ..= ";" .. r.day
    local back = Tenants.encode(Tenants.decode(texts))
    for _, k in ipairs({ "req", "con", "hist" }) do T.equal(back[k], texts[k]) end
    T.equal(back.ten .. ";" .. r.day, texts.ten)
    for _, bad in ipairs({ "", "x", "2;1;1;1", "1;2;3", string.rep("1;", 30), "1;5;1;1;1;1;1;1;1;1;1;1;1;1;1;-;z;0;0;1" }) do
        T.equal(Tenants.decode({ ten = bad }), nil)
        local ok = Tenants.decode({ ten = texts.ten, req = bad, con = bad, hist = bad })
        T.equal(ok.q, nil)
        T.equal(ok.con, nil)
    end
    w.s:set("a", "ten", "garbage", true)
    w.start()
    T.truthy(w.t:get("a"))
    -- the switch of the messages on screen
    local v = world()
    v.start()
    T.truthy(v.rules:set("notices", false))
    v.let("a", 812)
    v.wait_wish("a")
    for _, note in ipairs(v.notes) do T.truthy(not string.find(note, v.t:wish("a").text, 1, true)) end
    T.truthy(v.t:news() > 0)
    v.t:seen()
    T.equal(v.t:news(), 0)
end)

T.test("twenty-four tenants: reading them all, then a day of each, stays far from the limit of one callback", function()
    local w = world()
    w.catalog = {}
    local save = { "VCL|1|1" }
    for i = 1, 24 do
        local id = "home" .. i
        table.insert(w.catalog, { id = id, name = "Home " .. i, price = 100000, entry = { x = i * 50, y = 0, z = 0 } })
        table.insert(save, "P|" .. id .. "|100000|0|0")
        table.insert(save, "D|" .. id .. "|rent|2;let;" .. (1 + i % 12) .. ";1000;900;0;0;0;0;0;0;" .. (1200 + 41 * i) .. ";1;80;100;0")
    end
    w.text = table.concat(save, "\n")
    T.wait(0)
    w.start()                                           -- everything in the same callback, twice over
    w.t:tick(1)
    T.wait(0)
    T.equal(#w.t:list(), 24)
    T.wait(0)
    w.run(1)
    for _ = 1, 40 do
        T.wait(0)
        w.step(40)
    end
    T.wait(0)
    local wishes = 0
    for i = 1, 24 do if w.t:wish("home" .. i) then wishes += 1 end end
    T.truthy(wishes > 0)
    T.wait(0)
    T.truthy(#w.t:inbox() >= wishes)
    T.wait(0)
    w.start()
    T.equal(#w.t:list(), 24)
end)

return T.run and T.run() or nil
