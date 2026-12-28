-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The state of the homes: slow wear by play time, tenant and mode, damage and repairs, older saves, sales. Simulated save.
local T = require("vise_test")
local Core = require("vcl_core")
local Rentals = require("vcl_rentals")
local Rules = require("vcl_rules")
local Store = require("vcl_home_store")
local Upkeep = require("vcl_upkeep")

local catalog = { { id = "a", name = "Apartment A", price = 200000, entry = { x = 0, y = 0, z = 0 } },
    { id = "b", name = "House B", price = 100000, entry = { x = 50, y = 0, z = 0 } } }

local function world()
    local w = { money = 5000000, gen = 0, text = nil, blocks = {}, care = {}, people = {}, saves = 0 }
    w.bank = { balance = function() return w.money end, room = function() return 1e9 end,
        debit = function(n) w.money -= n return n end, credit = function(n) w.money += n return n end }
    w.store = { load = function() return w.gen, w.text, nil end, save = function(_, t) w.text = t return true end }
    local function slot(name)
        return { load = function() return w.gen, w.blocks[name], nil end,
            save = function(_, t) w.blocks[name] = t w.saves += 1 return true end }
    end
    function w.start()
        local c = Core.new({ catalog = catalog, store = w.store, bank = w.bank })
        c:sync()
        w.c, w.s = c, Store.new({ slots = { slot("A"), slot("B") }, core = c })
        w.r = Rentals.new({ core = c, random = function() return 0.5 end })
        w.rules = Rules.new({ core = c })
        w.u = Upkeep.new({ core = c, store = w.s, rentals = w.r, rules = w.rules, tenants_care = function(id) return w.care[id] end,
            household = function(id) return w.people[id] end })
        w.run(1)
        return w.u
    end
    function w.run(seconds, step)
        step = step or (seconds > 400 and 60 or 10)
        T.wait(1)
        while seconds > 0 do
            local dt = math.min(step, seconds)
            w.c:sync()
            w.s:tick(dt)
            w.r:tick(dt)
            w.u:tick(dt)
            seconds -= dt
        end
    end
    function w.own(id)
        T.truthy(w.c:buy(id))
        for _ = 1, 4 do w.c:sync() end
        w.run(11)
    end
    function w.let(id)
        w.own(id)
        T.truthy(w.r:offer(id))
        w.run(130)
        T.truthy(w.r:rented(id))
    end
    return w
end

T.test("a new home is as new; empty, it hardly wears; nothing moves without play time", function()
    local w = world()
    local u = w.start()
    T.equal(u:state("a"), nil)
    w.own("a")
    T.equal(u:general("a"), 100)
    T.equal(u:state("a").plumbing, 100)
    T.equal(u:state("zz"), nil)
    for _ = 1, 50 do u:tick(0) end
    w.run(Upkeep.MONTH * 6, 60)
    T.truthy(u:general("a") >= 99)                      -- half a point in six months
    T.truthy(u.homes.a.plumbing < 100)
    T.truthy(u.homes.a.plumbing > 99)
end)

T.test("a let home wears slowly: some points in ten months, faster with a careless tenant and a crowd", function()
    local w = world()
    w.care, w.people = { a = 80, b = 10 }, { a = 1, b = 4 }
    local u = w.start()
    w.let("a")
    w.let("b")
    w.run(Upkeep.MONTH * 5, 60)
    w.run(Upkeep.MONTH * 5, 60)
    local a, b = u:state("a"), u:state("b")
    T.truthy(a.general >= 85 and a.general < 98)
    T.truthy(b.general < a.general - 8)
    T.truthy(b.general > 50)
    T.truthy(b.clean >= 50)                             -- it goes to the level of who lives there, not to nothing
    T.equal(w.r:status("a").condition, a.general)       -- the lease shows the same figure
end)

T.test("the mode and its switch: twice as slow, or not at all", function()
    local w = world()
    local u = w.start()
    w.let("a")
    T.truthy(w.rules:set("wear", false))
    local before = u.homes.a.finishes
    w.run(Upkeep.MONTH, 60)
    T.equal(u.homes.a.finishes, before)
    T.truthy(w.rules:set("wear", true))
    w.run(Upkeep.MONTH, 60)
    local normal = before - u.homes.a.finishes
    T.truthy(normal > 0.5 and normal < 3)
    T.truthy(w.rules:set_mode("relaxed"))
    before = u.homes.a.finishes
    w.run(Upkeep.MONTH, 60)
    T.near(before - u.homes.a.finishes, normal / 2, 0.05)
end)

T.test("damage and repairs: one indicator, never under 0 nor over 100, kept over a restart", function()
    local w = world()
    local u = w.start()
    w.own("a")
    T.truthy(u:hit("a", "plumbing", 14))
    T.equal(u:state("a").plumbing, 86)
    T.equal(u:state("a").power, 100)
    T.equal(u:general("a"), 97)
    T.truthy(u:restore("a", "plumbing", 500))
    T.equal(u:state("a").plumbing, 100)
    T.truthy(u:hit("a", "clean", 5000))
    T.equal(u:state("a").clean, 0)
    T.truthy(u:hit("a", "all", 10))
    T.equal(u:state("a").security, 90)
    T.equal(u:hit("a", "roof", 10), false)
    T.equal(u:hit("zz", "clean", 10), false)
    w.run(12)
    local text = w.s:get("a", "cond")
    T.equal(text, "900,900,900,0,900,900")
    T.truthy(#Upkeep.encode({ plumbing = 100, power = 100, furniture = 100, clean = 100, finishes = 100, security = 100 }) <= 29)
    u = w.start()
    T.equal(u:state("a").clean, 0)
    T.equal(u:state("a").security, 90)
end)

T.test("an older save: the home starts from the condition of its lease, once", function()
    local w = world()
    w.start()
    w.let("a")
    w.r:adjust("a", { cond = -100 })
    w.r:adjust("a", { cond = 62 })
    w.r:tick(1)
    w.blocks = {}                                       -- as the version before left it: no store
    local u = w.start()
    T.equal(w.r:status("a").condition, 62)
    T.equal(u:general("a"), 62)
    T.equal(u:state("a").power, 62)
    T.truthy(u:restore("a", "all", 20))
    w.run(12)
    u = w.start()
    T.equal(u:general("a"), 82)                         -- its own text now, not the lease again
    for _, bad in ipairs({ "", "900", "900,900,900,900,900", "a,b,c,d,e,f", "900,900,900,900,900,900,900" }) do
        T.equal(Upkeep.decode(bad), nil)
    end
    T.equal(Upkeep.decode("900,900,900,900,900,99999").security, 100)
end)

T.test("a home that is sold is forgotten; bought again, it is as new", function()
    local w = world()
    local u = w.start()
    w.own("a")
    T.truthy(u:hit("a", "all", 60))
    w.run(12)
    T.truthy(w.c:sell("a"))
    for _ = 1, 4 do w.c:sync() end
    T.equal(u:state("a"), nil)
    w.run(12)
    T.equal(u.homes.a, nil)
    w.own("a")
    T.equal(u:general("a"), 100)
    w.run(12)
    T.equal(w.s:get("a", "cond"), "1000,1000,1000,1000,1000,1000")
end)

T.test("another save of the player: read again, nothing carried over ; few writes", function()
    local w = world()
    local u = w.start()
    w.own("a")
    u:hit("a", "all", 30)
    w.run(12)
    w.gen, w.text, w.blocks = 1, nil, {}
    w.run(2)
    T.equal(u:state("a"), nil)
    w.own("a")
    T.equal(u:general("a"), 100)
    T.truthy(w.r:offer("a"))
    w.run(130)
    local saves = w.saves
    w.run(Upkeep.MONTH, 10)
    T.truthy(w.saves - saves <= 8, "writes in a month: " .. (w.saves - saves))
end)

return T.run and T.run() or nil
