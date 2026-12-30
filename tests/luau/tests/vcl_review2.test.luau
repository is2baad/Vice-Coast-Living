-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- What the independent review of 29 Dec 2026 looked for, part two: wrecks, and the private lift between its bill and the save.
local T = require("vise_test")
local G = require("vcl_garage")
local Play = require("vcl_garage_game")
local Core = require("vcl_core")
local Pay = require("vcl_pay")
local Own = require("vcl_private_lift")
local Remote = require("vcl_remote")

local function his(g, uid)
    local n, one = 0, nil
    for e, c in pairs(g.w.cars) do if g.garage:uid_of(e) == uid then n, one = n + 1, c end end
    return n, one
end
local function alive(g) local n = 0 for _, c in pairs(g.w.cars) do if not c.dead then n = n + 1 end end return n end

T.test("a wreck on its place is made again when he is away: one car, the same, from its record, and nothing is paid", function()
    local g = Play.game() g.start()
    Play.own(g)
    local c = g.park("belville", 1) g.run(1)
    local was, items, money = Play.copy(c), g.garage:car(1).items, g.money
    c.dead, c.engine = true, 0
    g.run(5)
    T.truthy(g.w.cars[c.handle] == c, "not under his eyes")
    -- The game takes its time to take the wreck away: no other comes beside it.
    g.w.no_delete = true
    g.go(c.x + 60, c.y) g.run(12)
    T.equal(g.w.count(), 1)
    T.truthy(c.dead, "still the wreck, alone")
    g.w.no_delete = nil
    g.run(15)
    g.go(was.x + 8, was.y) g.run(15)
    local n, new = his(g, 1)
    T.truthy(n == 1 and g.w.count() == 1 and new ~= c and not new.dead and math.abs(new.engine - 0.3) < 0.01, "one car, that runs, and that needs a repair")
    T.truthy(Play.same(was, new), "the same car")
    T.equal(g.garage:car(1).items, items) T.equal(g.money, money)
end)

T.test("a wreck, and the script, the game or the save starts again at any moment of its change: never none, never two", function()
    for _, how in ipairs({ "script", "game", "save" }) do
        for cut = 1, 9 do
            local g = Play.game() g.start()
            Play.own(g)
            local c = g.park("belville", 1) g.run(1)
            local x, y = c.x, c.y
            local saved = g.snapshot()
            c.dead, c.engine = true, 0
            g.go(x + 45, y) g.run(0.05)
            for _ = 1, cut * 3 do g.run(0.1) if cut % 2 == 0 and _ == 2 then g.go(x + 10, y) end end
            if how == "save" then g.load(saved) for e in pairs(g.w.cars) do if cut % 3 == 0 then g.w.cars[e] = nil end end else g.start(how == "script") end
            g.go(x + 45, y) g.run(8) g.go(x + 8, y) g.run(15)
            local at = how .. ", moment " .. cut
            T.equal(#g.garage:cars(), 1, at)
            T.equal(his(g, 1), 1, at)
            T.equal(alive(g), 1, at)
            T.equal(g.w.count(), 1, at)
        end
    end
end)

T.test("a wreck in the parking: the level goes, or the script starts again meanwhile, and one car comes back, the same", function()
    for cut = 0, 8 do
        local g = Play.game({ parkings = true }) g.start()
        local p = g.park_under()
        g.own("suburban") g.run(1)
        g.down(p)
        local c = g.keep_in(p, 1) g.run(1)
        T.equal(#g.garage:cars(), 1)
        local was, items, money = Play.copy(c), g.garage:car(1).items, g.money
        c.dead, c.engine = true, 0
        g.run(1 + cut * 0.1)
        if cut > 0 and cut % 2 == 1 then g.start(true) g.run(cut * 0.1) end
        g.up(p)
        if cut > 0 and cut % 2 == 0 then g.start(true) end
        g.run(1)
        g.down(p) g.run(15)
        local at = "moment " .. cut
        local n, new = his(g, 1)
        T.equal(#g.garage:cars(), 1, at) T.equal(n, 1, at) T.equal(alive(g), 1, at) T.equal(g.w.count(), 1, at)
        T.truthy(Play.same(was, new), "the same car, " .. at)
        T.equal(g.garage:car(1).items, items, at) T.equal(g.money, money, at) T.equal(g.fell or 0, 0, at)
    end
end)

T.test("a wreck he left in the street, asked back: one car that runs, also when the script does not know the wreck any more", function()
    for _, again in ipairs({ false, true }) do
        local g = Play.game() g.start()
        Play.own(g)
        local c = g.park("belville", 1) g.run(1)
        local s = { x = c.x, y = c.y }
        g.w.get_in(c) g.w.drive(s.x + 120, s.y, nil, 0) g.run(1) g.w.get_out()
        T.equal(g.garage:car(1).at, "o")
        c.dead, c.engine = true, 0
        g.run(1)
        if again then g.start(true) g.run(3) end
        g.go(s.x + 8, s.y) g.run(1)
        local ok, why = g.garage:bring_back(1)
        T.truthy(ok, tostring(why))
        T.equal(select(2, g.garage:bring_back(1)), "here", "asked twice")
        g.run(15)
        local at = again and "started again" or "same script"
        T.equal(#g.garage:cars(), 1, at) T.equal(his(g, 1), 1, at) T.equal(alive(g), 1, at)
    end
end)

-- A save, a bank, one home of 8 x 7.
local function world(room)
    local w = { money = 5000000, gen = 0, homes = {} }
    w.h = Remote.create(w.homes, { x = 0, y = 0, z = 60, heading = 0 }, { w = 8, d = 7, name = "Sea flat" })
    w.id = Remote.id(w.h)
    local bank = { balance = function() return w.money end, room = function() return 1e9 end,
        debit = function(n) if w.money < n then return 0 end w.money = w.money - n w.stopped = w.crash return n end, credit = function(n) w.money = w.money + n return n end }
    function w.start()
        w.stopped = nil
        w.core = Core.new({ catalog = { Remote.definition(w.h) }, bank = bank, log = function() end,
            store = { load = function() return w.gen, w.text, nil end, save = function(_, t) if not w.stopped then w.text = t end return true end } })
        w.core:sync()
        w.pay = Pay.new({ core = w.core, log = function() end })
        w.own = Own.new({ core = w.core, pay = function() return w.pay end, home = function(id) return id == w.id and w.h or nil end, walls = function() return {} end,
            boxes = function() return {} end, lift = function() return true end })
        w.core.guard = function(id) return w.own.keeps and w.own:keeps(id) or nil end
        w.pay:tick() w.own:tick()
    end
    w.start()
    T.truthy(w.core:buy(w.id))
    for _ = 1, 4 do w.core:sync() end
    w.money = 5000000
    return w
end
-- Fills the save until `left` bytes are free.
local function fill(w, left)
    local i = 0
    while true do
        local _, free = Core.room(w.core.state)
        if free <= left then return end
        i = i + 1
        local n = math.min(500, free - left)
        while n > 0 and not w.core:set_data(w.id, "f" .. i, string.rep("x", n), true) do n = n - 1 end
        local _, now = Core.room(w.core.state)
        if n <= 0 or now == free then return end
    end
end

T.test("the save is almost full: a lift that was paid is his, after a cut too, however few bytes are left", function()
    local tried, bought = 0, 0
    for left = 40, 160, 4 do
        T.wait(1)
        local w = world()
        T.equal(w.own:plan(w.id, "b-2.00"), "wanted")
        fill(w, left)
        w.crash = true
        w.own:buy(w.id)
        w.crash = nil
        local paid = w.money == 3500000
        w.start()
        tried = tried + 1
        if paid then bought = bought + 1 end
        T.equal(w.own:place(w.id) ~= nil, paid, "bytes left: " .. left .. ", paid " .. tostring(paid))
    end
    T.truthy(bought > 3 and bought < tried, "both cases were met: " .. bought .. " of " .. tried)
end)

T.test("a home is not sold while the bill of its lift waits for his answer", function()
    local w = world()
    w.own:plan(w.id, "b-2.00")
    w.crash = true
    w.own:buy(w.id)
    w.crash, w.money = nil, 3400000
    w.start()
    T.truthy(w.pay:to_verify() ~= nil)
    local ok, code, why = w.core:sell(w.id)
    T.truthy(ok == false and code == "guarded" and type(why) == "string", "sold: " .. tostring(code))
    T.truthy(w.pay:resolve(true)) w.own:tick()
    T.truthy(w.own:place(w.id) ~= nil)
    T.truthy(w.own:goes_with(w.id) ~= nil and w.own:stays(w.id) ~= nil, "told before the sale ; and it does not change door")
    T.truthy(w.core:sell(w.id))
end)
