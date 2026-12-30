-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Who stands where in a garage: names, two cars that change places, a place he picks. A game cut at each write loses no car.
local T = require("vise_test")
local G = require("vcl_garage")
local Play = require("vcl_garage_game")
local Names = require("vcl_garage_names")

local game, same, copy = Play.game, Play.same, Play.copy
local S = G.places_of()
local function no(v, text) T.truthy(not v, text) end
local function start(o)
    local g = game({ parkings = true })
    g.start()
    return g, g.park_under(o)
end
local function at(g, x, y, z)
    for _, c in pairs(g.w.cars) do if math.abs(c.x - x) < 0.2 and math.abs(c.y - y) < 0.2 and math.abs(c.z - z) < 3 then return c end end
    return nil
end
-- Two cars on places 1 and 2 of the parking, he is beside them.
local function two()
    local g, p = start()
    g.own("suburban") g.run(1)
    T.truthy(g.garage:buy("pk_test", "place"))
    g.down(p)
    local a, b = copy(g.keep_in(p, 1)), nil
    local free = nil
    for n, q in pairs(g.garage:bays("pk_test")) do if q.state == "free" then free = n end end
    b = copy(g.keep_in(p, free))
    g.run(1)
    T.equal(#g.garage:cars("pk_test"), 2)
    return g, p, a, b, free
end

T.test("the names of the game's cars, those he gives, and a car of another mod", function()
    T.equal(Names.of("0xBF0A70C52349C98F"), "Vapid Stanier G2")
    T.equal(Names.of("0x4892BE1F9E76DE37"), "Bravado Banshee")
    T.equal(Names.of("0x1234567812345678"), nil)
    T.equal(Names.of(nil), nil)
    local g, p = two()
    local kept = {}
    g.garage.names = { get = function(id) return kept[id] end, set = function(id, v) kept[id] = v return true end }
    local c = g.garage:car(1)
    T.equal(g.garage:title(c), "Vapid Stanier G2")
    T.truthy(g.garage:rename(1, "Night Car")) T.equal(g.garage:title(c), "Night Car")
    T.equal(g.garage:title(g.garage:car(2)), "Vapid Stanier G2", "the other one of the same model keeps its own")
    T.truthy(g.garage:rename(1, nil)) T.equal(g.garage:title(c), "Vapid Stanier G2")
    no(g.garage:rename(77, "x"))
end)

T.test("two cars change places: the same two cars, each on the place of the other, after a restart too", function()
    local g, p, a, b, free = two()
    T.truthy(g.garage:swap(1, 2))
    T.equal(g.garage:car(1).spot, free) T.equal(g.garage:car(2).spot, 1)
    g.run(12)
    T.equal(g.w.count(), 2)
    local one, two_ = at(g, p.spots[free].x, p.spots[free].y, p.spots[free].z), at(g, p.spots[1].x, p.spots[1].y, p.spots[1].z)
    T.truthy(one and same(a, one), "the first") T.truthy(two_ and same(b, two_), "the second")
    g.up(p) g.start() g.run(2)
    T.equal(#g.garage.d.cars, 2) T.equal(g.garage:car(1).spot, free) T.equal(g.garage:car(2).spot, 1)
    no(g.garage:car(1).clash) no(g.garage:car(2).clash)
end)

T.test("what stops it: he sits in one, a preview, a save that refuses ; then nothing moved", function()
    local g, p, _, _, free = two()
    local live = g.garage.live
    local c = g.w.cars[live[1].e]
    g.w.get_in(c)
    T.equal(select(2, g.garage:swap(1, 2)), "inside") g.w.get_out()
    T.equal(select(2, g.garage:swap(1, 1)), "same_place") T.equal(select(2, g.garage:swap(1, 9)), "none")
    g.fail[G.SAVE_NAME] = true
    T.equal(select(2, g.garage:swap(1, 2)), "save_failed")
    g.fail = {}
    T.equal(g.garage:car(1).spot, 1) T.equal(g.garage:car(2).spot, free)
    g.run(3) T.equal(g.w.count(), 2) T.equal(g.garage:status(1), "in")
    -- The place he picks: free, or taken by the other.
    T.equal(#g.garage:seats(1, "pk_test"), 1) T.equal(g.garage:seats(1, "pk_test")[1].car, 2)
    T.truthy(g.garage:assign(1, "pk_test", free)) T.equal(g.garage:car(2).spot, 1)
end)

T.test("one of them too big for the other place", function()
    local g = two()
    g.garage:car(2).size = "300.520.150"
    g.run(1)
    T.equal(select(2, g.garage:swap(1, 2)), "swap_big")
    T.equal(#g.garage:seats(2, "pk_test"), 0, "it is not offered")
end)

-- A van (2.90 m with its mirrors) goes from its place to the next one: it is not its own neighbour.
T.test("a wide one changes place with the car beside it, or goes one place over, and never beside another wide one", function()
    local g, p = two()
    T.truthy(g.garage:buy("pk_test", "place")) g.run(1)
    local mine = {}
    for n in pairs(g.garage:bays("pk_test")) do if g.garage:_his(g.garage:place("pk_test"), n) then mine[#mine + 1] = n end end
    table.sort(mine)
    -- (his places one beside the other, whatever their numbers)
    for i, n in ipairs(mine) do for _, s in ipairs(p.spots) do if s.n == n then s.x = p.spots[1].x + (i - 1) * 2.6 end end end
    p.spots = table.clone(p.spots) g.run(1)
    local a, b = g.garage:car(1), g.garage:car(2)
    T.truthy(a.spot == mine[1] and b.spot == mine[2], "side by side")
    b.size = "290.520.150"
    local seats = {}
    for _, s in ipairs(g.garage:seats(2, "pk_test")) do seats[s.n] = s.car or 0 end
    T.equal(seats[mine[1]], 1, "the place of the car beside it") T.equal(seats[mine[3]], 0, "the free one beside it")
    T.equal(#g.garage:targets(2), 1, "a page tells of it too")
    T.equal(select(2, g.garage:swap(1, 2)), "swapped")
    T.truthy(a.spot == mine[2] and b.spot == mine[1])
    -- The place it leaves is wanted: it goes one place over.
    T.truthy(g.garage:move(1, mine[3])) T.truthy(g.garage:free_place("pk_test", mine[1])) T.equal(b.spot, mine[2])
    -- Another wide one is a neighbour as before.
    a.size = "290.520.150"
    T.truthy(g.garage:move(2, mine[1])) T.equal(select(2, g.garage:move(2, mine[2])), "tight")
end)

T.test("between a driveway and a parking, in two blocks, the game cut at each write: no car lost, none doubled, both can be moved", function()
    local function evening(g, p)
        Play.own(g) g.run(1)
        g.park("belville", 1) g.run(1)
        g.down(p) g.keep_in(p, 1) g.run(1) g.up(p)
        -- (the second car is written in another block, as when the first is full)
        local c = g.garage:car(2)
        local fits = g.garage.store._place
        g.garage.store._place = function(self, d, k) return k.uid == 2 and self:_open(2, d) and 2 or fits(self, d, k) end
        g.garage:_set(c, { at = "i" })
        g.from = #(g.moments or {})
        T.truthy(g.garage:swap(1, 2) or g.cutting)
    end
    local g0, p0 = start()
    g0.moments = {}
    g0.tap = function(name) g0.moments[#g0.moments + 1] = name end
    evening(g0, p0)
    T.equal(g0.garage:car(1).block, 1) T.equal(g0.garage:car(2).block, 2)
    T.equal(g0.garage:car(1).place, "pk_test") T.equal(g0.garage:car(2).place, "belville")
    T.equal(#g0.moments - g0.from, 2, "one write for each block")
    local clashes = 0
    for n = g0.from + 1, #g0.moments do
        local g, p = start()
        g.cutting = true
        local seen, cut = 0, nil
        g.tap = function() seen = seen + 1 if seen == n then cut = g.snapshot() error("cut") end end
        pcall(evening, g, p)
        g.tap = nil
        g.blocks, g.money = cut.blocks, cut.money
        g.stand(p, false) g.start() g.run(3)
        T.equal(#g.garage.d.cars, 2, "both records, cut at " .. n)
        for _, c in ipairs(g.garage.d.cars) do
            if c.clash then clashes = clashes + 1 end
            if not g.garage:spot(c) then T.truthy(g.garage:transfer(c.uid, g.garage:targets(c.uid)[1].place), "it can be moved") end
        end
        g.run(3)
        T.truthy(g.garage:spot(g.garage:car(1)) and g.garage:spot(g.garage:car(2)), "each has its place")
    end
    T.equal(clashes, 1, "the cut between the two writes is the one that is told")
end)

T.test("the second write refused, and the way back too: nothing is lost, he is told", function()
    local g, p = start()
    Play.own(g) g.run(1)
    g.park("belville", 1) g.run(1)
    g.down(p) g.keep_in(p, 1) g.run(1) g.up(p)
    local store = g.garage.store
    local fits = store._place
    store._place = function(self, d, k) return k.uid == 2 and self:_open(2, d) and 2 or fits(self, d, k) end
    g.garage:_set(g.garage:car(2), { at = "i" })
    g.fail[G.SAVE_NAMES[2]] = true
    T.equal(select(2, g.garage:swap(1, 2)), "save_failed")
    T.equal(g.garage:car(1).place, "belville") T.equal(g.garage:car(2).place, "pk_test") no(g.garage:car(1).clash)
    -- (the way back is refused as well)
    local put, n = store.put, 0
    store.put = function(...) n = n + 1 if n == 3 then return false, "save_failed" end return put(...) end
    T.equal(select(2, g.garage:swap(1, 2)), "save_failed")
    store.put = put
    T.equal(g.garage:car(1).clash, true) T.equal(#g.garage.d.cars, 2)
    g.fail = {}
    T.truthy(g.garage:transfer(1, "belville"))
    g.run(8) T.equal(g.garage:status(1), "in")
end)

-- THE PAGES ---------------------------------------------------------------------------------------------------------------------------------
local Page = require("vcl_garage_pages")
local function pages(g)
    local w = { yes = true }
    local UI = { info = function(l, v) return { label = l, value = v } end, action = function(l, f) return { label = l, fn = f } end,
        submenu = function(l, m) return { label = l, menu = m } end, confirm = function(t, b, f) w.asked = t .. "\n" .. b f(w.yes) end, notify = function(s) w.said = s end }
    local names = {}
    local c = { UI = UI, tag = function(r) return r end, lazy = function(_, t, f) return { title = t, fill = f } end, money = function(n) return n .. " $" end,
        balance = function() return 1000000 end, done = function(s) w.said = s end, where = function(id) return w.where and w.where(id) or nil end, names = { get = function(id) return names[id] end, set = function(id, v) names[id] = v return true end } }
    g.garage.names = c.names
    w.rows = function(...)
        local list, last = Page.rows(c, g.garage), nil
        for _, start in ipairs({ ... }) do
            last = nil
            for _, k in ipairs(list) do if not last and k.label:sub(1, #start) == start then last = k end end
            if not last then return nil end
            if last.menu then list = last.menu.fill() end
        end
        return list, last
    end
    w.press = function(...) local _, k = w.rows(...) T.truthy(k and k.fn, "no row " .. table.concat({ ... }, " > ")) k.fn() end
    return w
end

T.test("the pages: a car by its name, its place changed, two cars swapped, a name given ; few letters", function()
    local g, _, _, _, free = two()
    local w = pages(g)
    local P = "Test"
    for _, k in ipairs(g.garage:places()) do if k.id == "pk_test" then P = k.name end end
    local list = w.rows(P)
    T.equal(list[2].label, "Place 1: Vapid Stanier G2 (" .. g.garage:car(1).plate .. ")", "two alike: with the plate")
    w.press(P, "Place 1: ", "Rename Car", "Thunder")
    T.equal(w.rows(P)[2].label, "Place 1: Thunder") T.equal(w.rows(P)[3].label, "Place " .. free .. ": Vapid Stanier G2")
    -- (told no first)
    w.yes = false w.press(P, "Place 1: ", "Change its place", "Place " .. free) T.equal(g.garage:car(1).spot, 1)
    T.equal(w.asked, "Swap the two cars?\nThunder goes to place " .. free .. ".\nVapid Stanier G2 takes place 1.")
    w.yes = true w.press(P, "Place 1: ", "Change its place", "Place " .. free)
    T.equal(w.said, "The two cars have changed places.") T.equal(g.garage:car(1).spot, free)
    w.press(P, "Place " .. free .. ": ", "Rename Car", "Original name") T.equal(g.garage:title(g.garage:car(1)), "Vapid Stanier G2")
    -- To the gate: only where it can be brought.
    T.equal((w.rows(P, "Place 1: ", "Bring it to the gate")), nil)
    g.run(8)
    local asked = nil
    g.garage.o.fetch = function(e, id) asked = { e, id } return asked.no == nil end
    w.press(P, "Place 1: ", "Bring it to the gate")
    T.equal(asked[1], g.garage.live[2].e) T.equal(asked[2], "pk_test") T.equal(w.said, "Your car is at the gate.")
    -- Letters on one page: the labels, and what is written beside them.
    for _, path in ipairs({ { P }, { P, "Place 1: " }, { P, "Place 1: ", "Change its place" }, { P, "Place 1: ", "Rename Car" } }) do
        local n = 0
        for _, r in ipairs((w.rows(unpack(path)))) do if r.label ~= "Good to know" then n = n + #r.label + #tostring(r.value or "") end end
        T.truthy(n <= 250, table.concat(path, " > ") .. ": " .. n)
    end
end)

T.test("what a garage says when it refuses: short, and in plain letters", function()
    for code, text in pairs(G.SAY) do T.truthy(#text <= 120 and not string.find(text, "[^\32-\126]"), code .. ": " .. #text) end
    for code, text in pairs(require("vcl_workshop").SAY) do T.truthy(#text <= 120, code .. ": " .. #text) end
end)

T.test("a car that lost its look, and files that are full, are said on the pages ; nothing otherwise", function()
    local g = two()
    local w, store = pages(g), g.garage.store
    local function row(label, ...) for _, r in ipairs(w.rows(...) or {}) do if r.label == label then return r.value end end end
    T.equal(row("Lost looks"), nil) T.equal(row("Room for new cars"), nil)
    local k, name = g.garage.d.cars[1], nil
    for _, p in ipairs(g.garage:places()) do if p.id == k.place then name = p.name end end
    T.equal(row("Look", name, "Place " .. k.spot), nil)
    k.thin, k.lost, store.no_room = true, true, true
    local items = k.items k.items = nil
    T.truthy(row("Lost looks"):find("1 car came back plain", 1, true)) T.truthy(row("Room for new cars"):find("are full", 1, true))
    T.truthy(row("Look", name, "Place " .. k.spot):find("Restore-Garage.cmd", 1, true))
    for _, v in ipairs({ row("Lost looks"), row("Room for new cars"), row("Look", name, "Place " .. k.spot) }) do T.truthy(#v <= 120, v) end
    k.thin, k.lost, k.items, store.no_room = nil, nil, items, nil
end)

T.test("where a car can go: short names, and the home when two are alike", function()
    local g = two()
    local w = pages(g)
    local P = nil
    for _, k in ipairs(g.garage:places()) do if k.id == "pk_test" then P = k.name end end
    g.garage.targets = function() return { { place = "a", name = "Belville House Driveway", n = 1 }, { place = "b", name = "Private Garage", n = 2 }, { place = "c", name = "Private Garage", n = 3 } } end
    w.where = function(id) return { home = id == "b" and "Villa One" or id == "c" and "Villa Two" or "Belville" } end
    local rows = w.rows(P, "Place 1: ", "Transfer")
    T.equal(rows[1].label, "Belville House, place 1") T.equal(rows[2].label, "Villa One, Private, place 2") T.equal(rows[3].label, "Villa Two, Private, place 3")
end)
