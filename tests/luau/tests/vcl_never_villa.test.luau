-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL villas, the cars in their garages: a new plan with more places, with fewer, with other numbers ; an older save with the older plan ; the sale.
-- The real garages, desk, link and plans ; the house is not built, its garage stands when it is told to.
local T = require("vise_test")
local Desk = require("vcl_villa_desk")
local Plan, Homes = Desk.Plan, Desk.Homes

local function site(plan) return { id = "villa.test_" .. plan, plan = plan, name = "Test " .. plan, district = "Test", description = "A villa.", price = 1000000, seen = true, x = 215, y = 100, z = 12.1, heading = 0 } end
local function number(text) return string.match(text, "%d+$") end
-- A plan of this villa with something changed, as a text of the Studio.
local function drawn(id, change)
    local p = assert(Plan.decode(Plan.encode(Plan.get(id))))
    p.garage = table.clone(p.garage)                        -- (what is as in the ready-made plan is that one's own)
    p.garage.bays = table.clone(p.garage.bays)
    for i, b in ipairs(p.garage.bays) do p.garage.bays[i] = table.clone(b) end
    change(p)
    return Plan.encode(p)
end
local function send(s, text) s.box.vcl_villa_plans = { mode = "trial", plans = { [s.id] = text } } s.script() s.run(200, true) return s.box.vcl_villa_plans_status[s.id] end
local function quote(s, n)
    for _ = 1, 100 do
        local q = s.homes():quote(s.id, n)
        if q then return q end
        s.run(1)
    end
    error("never read")
end
local function mine(plan)
    local s = Desk.studio({ pay = true, site = site(plan) })
    s.g.money = 20000000
    s.g.own(s.id)
    s.run(4)
    s.garage = "pk_" .. string.gsub(s.id, "%.", "_")
    -- Its garage, as the plan of now makes it: it stands, or does not.
    function s.stand(yes)
        local v, g = s.homes().villa, s.g
        v.up, v.ready = yes and { id = s.id } or nil, function(_, id) return v.up ~= nil and id == s.id end
        v.gone = function() return true end
        s.homes():step(0.1)
        for i = #g.w.levels, 1, -1 do table.remove(g.w.levels, i) end
        local p = g.garage:place(s.garage)
        g.w.floor = p and p.spots[1] and p.spots[1].z or 12.27
        g.run(0.6)
        return p
    end
    function s.keep(n)
        local p = s.stand(true)
        local at = p.by[n]
        local c = s.g.w.spawn(Desk.Play.SEDAN, at.x, at.y - 9, at.z + 0.5, 0)
        s.g.w.get_in(c) s.g.w.drive(at.x, at.y, at.z + 0.5, at.h) s.g.run(1.5) s.g.run(0.1, true) s.g.w.get_out() s.g.run(1)
        return c
    end
    return s
end
local function order(s, n)
    quote(s, n)
    s.stand(false)
    local ok, why = s.homes():order(s.id, n)
    if ok then s.run(8) end
    return ok, why
end

T.test("a garage built bigger: all its places come with the villa, none is for sale", function()
    local s = mine("suburban")
    T.equal(#s.g.garage:place(s.garage).spots, 1)
    local text = drawn("suburban", function(p)
        local b = p.garage.bays
        b[1].x, b[1].w = -1.95, 2.2
        p.fences, p.items = {}, {}
        b[2] = { n = 2, x = 0.3, y = b[1].y, yaw = b[1].yaw, w = 2.2, l = b[1].l, t = "standard" }
    end)
    local said = send(s, text)
    T.truthy(string.find(said, "^waiting|the works cost"), said)
    local ok, why = order(s, number(text))
    T.truthy(ok, tostring(why))
    s.g.run(2)
    local bays = s.g.garage:bays(s.garage)
    T.equal(bays[1].state, "free") T.equal(bays[2].state, "free")
    T.equal(s.g.garage:price(s.garage, "place"), nil)
    s.keep(2)
    T.equal(#s.g.garage:cars(s.garage), 1)
end)

T.test("a plan without the place of his car is refused, whatever the numbers of the others", function()
    local s = mine("mansion")
    s.keep(2)
    T.equal(s.g.garage:cars(s.garage)[1].spot, 2)
    local text = drawn("mansion", function(p) table.remove(p.garage.bays, 2) end)
    send(s, text)
    local money = s.g.money
    local q = quote(s, number(text))
    T.truthy(q.no and string.find(q.no, "car of yours", 1, true), tostring(q.no))
    local ok = s.homes():order(s.id, number(text))
    T.equal(ok, false)
    T.equal(s.g.money, money)
end)

-- EVENINGS AT A VILLA WHOSE PLAN CHANGES: cars kept, driven, moved, let go ; works ordered ; the villa sold and bought again ; saves that fail, old
-- saves loaded with their older plan, whole starts of the game. The numbers are fixed: a failure comes again.
local BAYS = { { 1, 3 }, { 2 }, { 3, 1 }, {} }
local function evening(seed, steps)
    local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648 return math.floor(seed / 65536) % n + 1 end
    local s = mine("mansion")
    local g, texts, did = s.g, {}, {}
    assert(g.core:buy(g.suburban)) g.run(2) assert(g.garage:buy("belville", "garage")) assert(g.garage:buy("belville", "place")) g.run(1)
    for i, keep in ipairs(BAYS) do
        texts[i] = drawn("mansion", function(p)
            p.name = "Plan " .. i
            local all = {}
            for _, b in ipairs(p.garage.bays) do all[b.n] = b end
            for k = #p.garage.bays, 1, -1 do table.remove(p.garage.bays, k) end
            for _, n in ipairs(keep) do table.insert(p.garage.bays, all[n]) end
            if #keep == 0 then p.garage = nil end
        end)
    end
    for _, text in ipairs(texts) do local said = send(s, text) T.truthy(string.find(said, "^waiting|the works cost"), said) end
    local want, saved, up = {}, nil, false                  -- [uid] = plate: the cars that must be in the save
    local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
    local function check(what)
        local spots, used = {}, {}
        T.equal(#g.garage.d.cars, count(want), what)
        for _, c in ipairs(g.garage.d.cars) do
            T.equal(c.plate, want[c.uid], what .. ", the plate of " .. c.uid)
            local key = c.place .. ":" .. c.spot
            T.truthy(not spots[key], "two on one place, " .. what) spots[key] = true
            T.truthy(g.garage:spot(c), "no place in its plan any more: " .. key .. ", " .. what)
        end
        for uid, l in pairs(g.garage.live) do
            T.truthy(want[uid], "a car of nobody, " .. what)
            if l.e then T.truthy(not used[l.e], "one car for two, " .. what) used[l.e] = true end
        end
        if g.core:owns(s.id) then for n, b in pairs(g.garage:bays(s.garage)) do T.truthy(b.state ~= "sale", "place " .. n .. " for sale, " .. what) end end
    end
    for step = 1, steps do
        local what, list = rnd(11), g.garage.d.cars
        local c = #list > 0 and list[rnd(#list)] or nil
        local at, name = "step " .. step, nil
        g.fail = rnd(7) == 1 and { [({ "core", require("vcl_garage").SAVE_NAMES[1] })[rnd(2)]] = true } or {}
        if what <= 3 and g.core:owns(s.id) then
            up = true s.stand(true)
            local n = g.garage:free_spot(s.garage)
            if n then
                local top = g.garage.d.top
                local car = s.keep(n)
                if g.garage.d.top > top then want[g.garage.d.top] = car.plate name = "keep" end
            end
        elseif what == 4 then up = not up s.stand(up) name = "level"
        elseif what == 5 and c then if g.garage:transfer(c.uid, ({ "belville", s.garage })[rnd(2)]) then name = "transfer" end
        elseif what == 6 and c and rnd(2) == 1 then if g.garage:let_go(c.uid) or g.garage:give_up(c.uid) then want[c.uid], name = nil, "gone" end
        elseif what == 7 then                               -- works
            up = false
            local k = rnd(#texts + 1)
            local ok = g.core:owns(s.id) and order(s, texts[k] and number(texts[k]) or nil)
            if ok then name = "works" end
        elseif what == 8 and not next(g.fail) then g.shelf = g.shelf saved = { snap = g.snapshot(), want = table.clone(want) } name = "save"
        elseif what == 9 and saved then
            g.fail = {}
            g.load(saved.snap) want = table.clone(saved.want)
            g.w.cars, g.w.player.car, up = {}, nil, false
            s.stand(false) s.run(15) name = "load"
        elseif what == 10 then g.fail = {} g.run(6) up = false s.script() s.run(200, true) s.run(3) s.stand(false) name = "start"
        elseif what == 11 and g.core:owns(s.id) then        -- the sale: never with a car, and all is his again when he buys it back
            up = false s.stand(false) g.fail = {}
            local ok = g.core:sell(s.id)
            g.run(3)
            T.equal(ok, #g.garage:cars(s.garage) == 0, "the sale, " .. at)
            if ok then T.equal(g.core:owns(s.id), false) s.run(4) T.equal(g.garage.d.garages[s.garage], nil) g.own(s.id) s.run(6) name = "sold" end
        end
        g.run(0.5)
        if next(g.fail) then g.fail = {} g.run(6, false, 0.1) end
        if name then did[name] = (did[name] or 0) + 1 end
        check(at .. " " .. what .. " " .. tostring(name))
    end
    -- In the end: a start of the game, and every car of the villa stands on its place.
    g.fail = {} g.run(6) s.script() s.run(200, true) s.run(3) check("the end")
    s.stand(true) local p = g.garage:place(s.garage)
    if p then g.w.player.x, g.w.player.y, g.w.player.z = p.spots[1].x, p.spots[1].y - 7, p.spots[1].z + 1 end
    g.run(15)
    local live = 0
    for _, c in ipairs(g.garage:cars(s.garage)) do local l = g.garage.live[c.uid] if l and l.e and not l.step then live = live + 1 end end
    T.equal(live, #g.garage:cars(s.garage), "on their places in the end")
    return did
end
local all = {}
for seed = 2, 2 do T.test("anything in any order at a villa, evening " .. seed, function()
    for k, n in pairs(evening(seed * 7919, 32)) do all[k] = (all[k] or 0) + n end
end) end
T.test("this evening had every kind of event", function()
    local t = {}
    for _, k in ipairs({ "keep", "level", "transfer", "gone", "works", "save", "load", "start", "sold" }) do t[#t + 1] = k .. "=" .. (all[k] or 0) T.truthy(all[k], k) end
end)
