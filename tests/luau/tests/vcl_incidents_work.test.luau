-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL incidents, third part: what can happen in which home, the work by hand, the contractor who takes days, cuts at every
-- point of a payment, older saves, and what is left after a sale or a lease (nothing).
local T = require("vise_test")
local Core = require("vcl_core")
local Rentals = require("vcl_rentals")
local Rules = require("vcl_rules")
local Store = require("vcl_home_store")
local Upkeep = require("vcl_upkeep")
local Fixtures = require("vcl_fixtures")
local Incidents = require("vcl_incidents")
local Types = require("vcl_incident_types")

Incidents.MIN_GAP, Incidents.MAX_GAP = 300, 600

local catalog = { { id = "a", name = "Capri Villa", price = 900000, entry = { x = 0, y = 0, z = 0 } },
    { id = "b", name = "House B", price = 200000, entry = { x = 90, y = 9, z = 0 } } }

local function world()
    local w = { money = 5000000, gen = 0, blocks = {}, notes = {}, logs = {}, debits = 0, roll = 0, asked = 0, events = {},
        has = { basin = 1 }, traits = {}, care = 50, ops = 0 }
    -- cut = n: the game stops right after the n-th thing written or asked (saves and debits), counted from w.ops = 0
    local function op()
        if w.dead then return false end
        w.ops += 1
        if w.cut and w.ops >= w.cut then w.dead = true end
        return true
    end
    w.bank = { balance = function() return w.silent and -1 or w.money end, room = function() return 1e9 end,
        debit = function(n)
            if w.dead then return -1 end
            if w.money < n then return 0 end
            op()
            w.money -= n
            w.debits += 1
            return n
        end,
        credit = function(n) w.money += n return n end }
    w.store = { load = function() return w.gen, w.payload, nil end,
        save = function(_, text) if w.full or not op() then return false end w.payload = text return true end }
    local function slot(name)
        return { load = function() return w.gen, w.blocks[name], nil end,
            save = function(_, t) if w.dead then return false end w.blocks[name] = t return true end }
    end
    function w.start()
        w.dead, w.cut = false, nil
        local log = function(t) table.insert(w.logs, t) end
        local note = function(t) table.insert(w.notes, t) end
        local c = Core.new({ catalog = catalog, store = w.store, bank = w.bank })
        c:sync()
        w.c, w.s = c, Store.new({ slots = { slot("A"), slot("B") }, core = c })
        w.r = Rentals.new({ core = c, log = log, notify = note, random = function() return 0.5 end })
        w.rules = Rules.new({ core = c })
        w.u = Upkeep.new({ core = c, store = w.s, rentals = w.r, rules = w.rules, tenants_care = function() return w.care end })
        local function heard(what) return function(id, info) table.insert(w.events, { what = what, id = id, info = info }) end end
        w.i = Incidents.new({ core = c, rentals = w.r, rules = w.rules, store = w.s, upkeep = w.u, log = log, notify = note,
            random = function() return type(w.roll) == "function" and w.roll() or w.roll end, care = function() return w.care end,
            equipment = function() w.asked += 1 return w.has end, traits = function() return w.traits end,
            on_new = heard("new"), on_minded = heard("minded"), on_fixed = heard("fixed") })
        w.run(1)
        return w.i
    end
    function w.run(seconds, step)
        T.wait(1)
        step = step or (seconds > 100 and 10 or 1)
        while seconds > 0 and not w.dead do
            local dt = math.min(step, seconds)
            w.c:sync()
            w.s:tick(dt)
            w.r:tick(dt)
            w.u:tick(dt)
            w.i:tick(dt)
            seconds -= dt
        end
    end
    function w.let(id)
        T.truthy(w.c:buy(id))
        for _ = 1, 4 do w.c:sync() end
        w.run(2)
        T.truthy(w.r:offer(id))
        w.run(130)
        T.truthy(w.r:rented(id))
        w.debits = 0
    end
    -- An incident as the game keeps it, put there and read again.
    function w.put(id, text)
        T.truthy(w.c:set_data(id, "inc", text))
        return w.start()
    end
    function w.last(what)
        for n = #w.events, 1, -1 do if w.events[n].what == what then return w.events[n].info end end
        return nil
    end
    return w
end

T.test("the table of the types: complete, prices as asked, texts short, plain and all different", function()
    local seen, texts, kinds = {}, {}, {}
    for _, k in ipairs(Fixtures.KINDS) do kinds[k] = true end
    kinds.paint, kinds.window, kinds.inner_door = true, true, true
    local anims = { crouch = true, hands = true, tool = true, clean = true, paint = true, talk = true }
    local trades = { plumbing = 0, power = 0, appliances = 0, structure = 0, nuisance = 0 }
    for _, t in ipairs(Types) do
        T.truthy(not seen[t.key] and #t.key <= 9 and string.match(t.key, "^%l+$"), t.key)
        seen[t.key] = t
        trades[t.trade] += 1
        T.truthy(t.needs == nil or kinds[t.needs], t.key)
        T.truthy(Upkeep.WEIGHTS[t.indicator], t.key)
        T.truthy(t.sev >= 1 and t.sev <= 3 and anims[t.anim] and t.seconds >= 6 and t.seconds <= 20 and type(t.indoor) == "boolean", t.key)
        T.truthy(t.diy >= 0 and t.pro > t.diy and t.room and t.worker and #t.title <= 24, t.key)
        T.truthy(t.retired or #t.texts >= 3, t.key)
        for _, text in ipairs(t.texts) do
            T.truthy(#text <= 150 and not string.find(text, "[^\32-\126]") and not texts[text], text)
            texts[text] = true
        end
    end
    for k, n in pairs(trades) do T.truthy(n >= 5, k) end
    T.equal(seen.faucet.diy, 35)
    T.equal(seen.faucet.pro, 180)
    T.equal(seen.power.diy, 80)
    T.equal(seen.power.pro, 350)
end)

T.test("only what is in the home can break there; the worn part breaks more; never the same twice in a row", function()
    local function keys(has, traits, state, care, last)
        local out, n = {}, 0
        for _, r in ipairs(Incidents.possible(has, traits, state, care, last)) do out[r[1].key] = r[2] n += 1 end
        return out, n
    end
    local bare = keys({}, {})
    for _, t in ipairs(Types) do T.equal(bare[t.key] ~= nil, t.needs == nil and not t.retired, t.key) end
    local some = keys({ washer = 1, fridge = 2, tv = 0 }, { paint = true, windows = 0, inner_doors = 3 })
    T.truthy(some.washer and some.fridge and some.paint and some.wall and some.inner)
    T.equal(some.tv, nil)
    T.equal(some.window, nil)
    T.equal(some.ac, nil)
    T.equal(some.furniture, nil)                            -- the vague ones of the older saves are not drawn
    T.equal(keys({ washer = 1 }, {}, nil, 50, "washer").washer, nil)
    local worn = keys({ sink = 1 }, {}, { plumbing = 20, power = 100 })
    T.truthy(worn.clog > 3 * some.power and worn.clog > keys({ sink = 1 }, {}).clog * 3)
    T.truthy(keys({}, {}, nil, 0).party > 5 * keys({}, {}, nil, 100).party)
end)

T.test("an incident: the equipment is asked once, when it is due; it wears the home; nothing twice in a row", function()
    local w = world()
    w.start()
    w.let("a")
    w.run(200)
    T.equal(w.asked, 0)
    w.run(100)
    T.equal(w.asked, 1)
    local it = w.i:list()[1]
    T.equal(it.type, "leak")
    T.equal(it.trade, "plumbing")
    T.equal(it.needs, "basin")
    T.equal(it.pro, 400)
    T.equal(it.cost, 400)
    T.equal(it.diy, 75)
    T.equal(it.taken, false)
    T.equal(it.booked_days, nil)
    T.truthy(it.room_hint)
    T.equal(w.last("new").type, "leak")
    T.equal(w.u:state("a").plumbing, 86)
    T.truthy(w.i:repair("a", "contractor"))
    w.run(Incidents.DAY + 1)
    T.equal(w.i:count(), 0)
    T.equal(w.u:state("a").plumbing, 100)
    T.equal(Store.unpack(w.s:get("a", "inc")).l, "leak")
    w.run(8)                                                -- the store writes a moment later
    w.start()                                               -- remembered over a restart
    w.run(400)
    T.equal(w.i:count(), 0)                                 -- left alone after a repair
    w.i.next_in = 1
    w.run(310)
    w.i.next_in = 1
    w.run(5)
    T.equal(w.i:count(), 1)
    T.truthy(w.i:list()[1].type ~= "leak")
end)

T.test("by hand: accepted on the phone, done on the spot, closed once; the rent does not move", function()
    local w = world()
    w.start()
    w.let("a")
    w.run(300)
    local uid, rent, resale = w.i:list()[1].uid, w.r:status("a").rent, w.c:resale_price("a")
    T.equal(w.i:job("a"), nil)
    T.equal(select(2, w.i:hands_done("a", uid, 75)), "not_accepted")
    T.truthy(w.rules:set("manual", false))
    T.equal(select(2, w.i:accept("a")), "off")
    T.truthy(w.rules:set("manual", true))
    T.truthy(w.i:accept("a"))
    T.equal(select(2, w.i:accept("b")), "none")
    w.start()                                               -- the promise is saved
    local j = w.i:job("a")
    T.equal(j.uid, uid)
    T.equal(j.title, "Water leak")
    T.equal(j.needs, "basin")
    T.equal(j.anim, "crouch")
    T.equal(j.cost, 75)
    T.equal(j.sev, 3)
    T.truthy(j.seconds >= 6)
    T.equal(select(2, w.i:hands_done("a", uid + 1, 75)), "none")
    local money, expenses = w.money, w.r:totals().expenses
    T.truthy(w.i:hands_done("a", uid, 75))
    T.equal(select(2, w.i:hands_done("a", uid, 75)), "none")
    T.equal(w.money, money)                                 -- the caller took the materials, and counted them
    T.equal(w.r:totals().expenses, expenses)
    T.equal(w.i:count(), 0)
    T.equal(w.i:job("a"), nil)
    T.equal(w.last("fixed").how, "self")
    T.equal(w.last("fixed").sev, 3)
    T.equal(w.r:status("a").rent, rent)
    T.truthy(w.c:resale_price("a") <= resale)
end)

T.test("a contractor may still be sent after a job was accepted; by severity he takes 1 to 4 days", function()
    local w = world()
    w.start()
    w.let("a")
    for _, case in ipairs({ { "leak", 0, 1 }, { "leak", 0.9, 2 }, { "door", 0, 2 }, { "door", 0.9, 3 }, { "bulb", 0, 3 }, { "bulb", 0.9, 4 } }) do
        w.put("a", "1;9;" .. case[1] .. ";open;5;100;0;0;0;0")
        T.truthy(w.i:accept("a"))
        w.roll = case[2]
        local ok, paid, days = w.i:repair("a", "contractor")
        T.truthy(ok)
        T.equal(days, case[3])
        T.equal(w.i:job("a"), nil)
        T.equal(w.i:list()[1].taken, false)
        T.equal(w.i:list()[1].booked_days, days)
        T.equal(select(2, w.i:accept("a")), "booked")
        w.run(days * Incidents.DAY - 5, 5)
        T.equal(w.i:count(), 1)
        w.run(10)
        T.equal(w.i:count(), 0)
        T.equal(w.last("fixed").how, "contractor")
        T.equal(w.last("fixed").days, days)
    end
    T.equal(w.debits, 6)
end)

T.test("a restart while the contractor is on his way: the days left go on, nothing is paid again", function()
    local w = world()
    w.start()
    w.let("a")
    w.put("a", "1;9;bulb;open;5;70;0;0;0;0")
    w.roll = 0.9
    T.truthy(w.i:repair("a", "contractor"))
    local money = w.money
    w.run(50)
    T.equal(w.i:list()[1].booked_days, 3)
    for _ = 1, 3 do w.start() end                           -- three restarts in a row do not make him faster or slower
    T.equal(w.i:list()[1].state, "booked")
    T.equal(w.i:list()[1].booked_days, 3)
    w.run(100)
    T.equal(w.i:list()[1].booked_days, 1)
    w.run(30)
    T.equal(w.i:count(), 0)
    T.equal(w.money, money)
    T.equal(w.debits, 1)
    T.equal(w.r:totals().expenses, 70)
end)

T.test("the save cut at every point of an order: never paid twice, never lost", function()
    local recovered, unsure = 0, 0
    for cut = 1, 5 do
        local w = world()
        w.start()
        w.let("a")
        w.put("a", "1;9;door;open;5;250;0;0;0;0")
        w.debits = 0
        local money = w.money
        w.ops, w.cut = 0, cut
        pcall(w.i.repair, w.i, "a", "contractor")
        w.run(2)
        local gone = money - w.money
        T.truthy(gone == 0 or gone == 250)
        w.start()
        w.run(3)
        local it = w.i:list()[1]
        T.truthy(it, "lost after a cut at " .. cut)
        T.equal(money - w.money, gone)                      -- a load asks nothing of the bank
        if it.state == "unsure" then
            unsure += 1
            T.equal(it.cost, 250)
            T.equal(select(2, w.i:repair("a", "contractor")), "verify_first")
            T.truthy(w.i:resolve("a", gone > 0))
            it = w.i:list()[1]
        elseif it.state == "booked" then
            recovered += 1
        end
        T.equal(it.state, gone > 0 and "booked" or "open", "cut at " .. cut)
        if gone == 0 then T.truthy(w.i:repair("a", "contractor")) end
        T.equal(w.debits, 1)
        T.equal(w.money, money - 250)
        T.equal(w.r:totals().expenses, 250, "counted once, cut at " .. cut)
        w.run(130)
        T.equal(w.i:count(), 0)
        T.equal(w.debits, 1)
        T.equal(w.r:totals().expenses, 250)
    end
    T.truthy(recovered >= 2 and unsure >= 1)
end)

T.test("a save that is refused before the bank: nothing is asked; after the bank: the order stands in memory and is written later", function()
    local w = world()
    w.start()
    w.let("a")
    w.put("a", "1;9;door;open;5;250;0;0;0;0")
    w.debits = 0
    w.full = true
    T.equal(select(2, w.i:repair("a", "contractor")), "save_failed")
    T.equal(w.debits, 0)
    w.full = false
    w.run(40)
    local debit = w.bank.debit
    w.bank.debit = function(n) w.full = true return debit(n) end
    T.truthy(w.i:repair("a", "contractor"))
    w.bank.debit = debit
    T.equal(w.i:list()[1].state, "booked")
    T.equal(select(2, w.i:repair("a", "contractor")), "booked")
    w.full = false
    w.run(40)
    w.start()
    T.equal(w.i:list()[1].state, "booked")
    T.equal(w.debits, 1)
end)

T.test("after a cut, a bank that does not answer is waited for, then the player is asked", function()
    local w = world()
    w.start()
    w.let("a")
    local cut = "1;9;door;open;5;250;0;250;" .. (w.money + 250) .. ";0;0;80;c;0;1"
    w.silent = true
    w.put("a", cut)
    T.equal(select(2, w.i:repair("a", "contractor")), "verify_first")
    w.run(5)
    w.silent = false
    w.run(1)
    T.equal(w.i:list()[1].state, "booked")
    T.equal(w.i:list()[1].booked_days, 2)
    w.silent = true
    w.put("a", cut)
    w.run(Incidents.BANK_WAIT + 1)
    T.equal(w.i:list()[1].state, "unsure")
    T.equal(w.debits, 0)
end)

-- Texts written by the version before (git show HEAD:core/vcl_incidents.luau, Incidents.encode), word for word.
T.test("an incident of the version before is read: open, minded, cut on a contractor, cut on the parts, to verify", function()
    local w = world()
    w.start()
    w.let("a")
    w.put("a", "1;12;leak;open;640;4050;0;0;0;1")
    local it = w.i:list()[1]
    T.equal(it.uid, 12)
    T.equal(it.text, "There's a water leak in the bathroom. Could you send someone to fix it?")
    T.equal(it.minded, true)
    T.equal(it.cost, 400)                                   -- the quote followed the rent: today's price
    for _, old in ipairs({ "faucet", "power", "furniture", "ac", "door", "upkeep" }) do
        w.put("a", "1;12;" .. old .. ";open;64;900;120;0;0;0")
        T.equal(w.i:list()[1].type, old)
        T.truthy(w.i:accept("a"))
        T.truthy(w.i:job("a").seconds > 0)
    end
    local money = w.money
    w.put("a", "1;12;door;open;64;2250;0;2250;" .. (money + 2250) .. ";0")
    T.equal(w.i:list()[1].state, "booked")                  -- paid, seen on the balance: the contractor comes
    T.equal(w.r:totals().expenses, 2250)
    w.put("a", "1;12;door;open;64;2250;0;675;" .. (money + 675) .. ";0")
    w.run(1)
    T.equal(w.i:count(), 0)                                 -- the parts, paid on site: that repair was done
    T.equal(w.last("fixed").how, "self")
    w.put("a", "1;12;door;open;64;2250;0;2250;" .. (money + 9) .. ";0")
    T.equal(w.i:list()[1].state, "unsure")
    T.equal(w.i:list()[1].cost, 2250)
    w.put("a", "1;12;door;unsure;64;2250;0;0;0;0")
    T.equal(w.i:list()[1].cost, 2250)
    T.truthy(w.i:resolve("a", true))
    T.equal(w.i:list()[1].state, "booked")
    T.equal(w.money, money)
    T.equal(w.debits, 0)
end)

T.test("the lease ends or the home is sold: nothing is left, and a repair that was paid is done", function()
    local w = world()
    w.start()
    w.let("a")
    w.put("a", "1;9;door;open;5;250;0;0;0;0")
    T.truthy(w.i:repair("a", "contractor"))
    w.run(100)
    T.equal(w.i:count(), 0)
    T.truthy(w.s:get("a", "inc"))
    w.put("a", "1;10;door;open;5;250;0;0;0;0")
    w.u:hit("a", "security", 40)
    T.truthy(w.i:repair("a", "contractor"))
    local state = w.u:state("a").security
    T.truthy(w.r:stop("a"))
    w.run(3)
    T.equal(w.i:count(), 0)
    T.equal(w.u:state("a").security, state + 16)
    T.equal(w.c:get_data("a", "inc"), nil)
    T.equal(w.s:get("a", "inc"), nil)
    T.equal(next(w.i.last), nil)
    w.let("b")
    w.put("b", "1;11;door;open;5;250;0;0;0;0")
    T.truthy(w.i:accept("b"))
    T.truthy(w.r:stop("b"))
    w.run(2)
    T.equal(w.i:job("b"), nil)
    T.equal(w.c:get_data("b", "inc"), nil)
    T.truthy(w.r:offer("b"))
    w.run(130)
    w.put("b", "1;12;door;open;5;250;0;0;0;0")
    w.i.last.b = { type = "door", quiet = 9 }
    T.truthy(w.r:stop("b"))
    T.truthy(w.c:sell("b"))                                 -- sold at once, before the next tick
    for _ = 1, 4 do w.c:sync() end
    w.run(2)
    T.equal(w.i:count(), 0)
    T.equal(next(w.i.open), nil)
    T.equal(next(w.i.last), nil)
end)

T.test("the rules: creative costs nothing, the bill follows the mode, a switch stops the new ones", function()
    local w = world()
    w.start()
    w.let("a")
    w.put("a", "1;9;door;open;5;200;0;0;0;0")
    T.truthy(w.rules:set_mode("relaxed"))
    T.equal(w.i:list()[1].pro, 120)
    T.truthy(w.rules:set_mode("creative"))
    T.equal(w.i:list()[1].pro, 0)
    T.equal(w.i:list()[1].diy, 0)
    local money = w.money
    T.truthy(w.i:repair("a", "contractor"))
    T.equal(w.i:list()[1].state, "booked")
    T.equal(w.money, money)
    T.equal(w.debits, 0)
    w.run(130)
    T.equal(w.i:count(), 0)
    T.equal(w.i:enabled(), false)
    w.i.next_in = 1
    w.run(700)
    T.equal(w.i:count(), 0)
    T.truthy(w.i:set_enabled(true))
    T.equal(w.rules:on("incidents"), true)
end)

T.test("the longest texts that are kept", function()
    local long = Incidents.encode({ uid = 9999, type = "furniture", state = "booked", age = 99999, cost = 9999, snooze = 600, paying = 0,
        before = 0, minded = true, taken = false, left = 160, sum = 0, text = 4 })
    local intent = Incidents.encode({ uid = 9999, type = "furniture", state = "open", age = 99999, cost = 9999, snooze = 600, paying = 9999,
        before = 999999999, minded = true, taken = true, left = 160, how = "c", sum = 0, text = 4 })
    T.truthy(#long <= #intent)                              -- an order always fits where its intent did
    T.truthy(#intent <= 70, #intent)
    local i = Incidents.decode(intent)
    T.equal(Incidents.encode(i), intent)
    vise.log("LENGTH|booked=" .. #long .. "|intent=" .. #intent .. "|open=" .. #Incidents.encode({ uid = 12, type = "faucet", state = "open",
        age = 640, cost = 180, snooze = 0, paying = 0, before = 0, text = 2 }))
end)

return T.run and T.run() or nil
