-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL garages, the parkings: places that come with the homes, a level that stands only when he is there, right under a street, cars moved from
-- a garage to another, a game cut at each write, plans that change, cars of other mods.
local T = require("vise_test")
local Core = require("vcl_core")
local G = require("vcl_garage")
local Play = require("vcl_garage_game")

local game, same, only, copy, SEDAN, FOREIGN = Play.game, Play.same, Play.only, Play.copy, Play.SEDAN, Play.FOREIGN
local S = G.places_of()
local function no(v, text) T.truthy(not v, text) end

local function start(o, opts)
    opts = opts or {}
    opts.parkings = true
    local g = game(opts) g.start()
    return g, g.park_under(o)
end
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local function under(g) local n = 0 for _, c in pairs(g.w.cars) do if c.z < 0 then n = n + 1 end end return n end

T.test("the place of a home comes with it, free ; those of the homes he has not are not sold ; two homes in one building", function()
    local g, p = start({ n = 4 })
    g.run(1)
    T.equal(count(g.garage.d.garages), 0)
    T.equal(select(2, g.garage:may_enter("pk_test")), "not_owned")
    T.equal(select(2, g.garage:price("pk_test", "place")), "not_home")
    local row = g.garage:places()[4]
    T.equal(row.id, "pk_test") T.equal(row.own, false) T.equal(row.included, 1) T.equal(row.alone, false) T.equal(#row.homes, 2) T.equal(row.total, 4)
    g.own("suburban") g.run(1)
    local paid = g.money
    local b = g.garage:bays("pk_test")
    T.equal(b[1].owner, g.suburban) T.equal(b[1].state, "free")
    T.equal(b[2].state, "other", "it waits for the other home") T.equal(b[3].state, "sale") T.equal(b[4].state, "sale")
    T.equal(g.garage:may_enter("pk_test"), true)
    T.equal(g.garage:price("pk_test", "place"), 15000)
    T.truthy(g.garage:buy("pk_test", "place")) T.truthy(g.garage:buy("pk_test", "place"))
    T.equal(g.money, paid - 30000)
    T.equal(select(2, g.garage:buy("pk_test", "place")), "full_room")
    g.own("starter") g.run(1)
    b = g.garage:bays("pk_test")
    T.equal(b[2].owner, g.starter) T.equal(b[3].owner, g.suburban)
    -- After a restart, the same ; the home that is sold takes its own places, not those of the other.
    g.start() g.run(2)
    T.equal(g.garage:places()[4].mine, 4)
    T.truthy(g.garage:goes_with(g.suburban):find("3 parking places", 1, true))
    T.truthy(g.core:sell(g.suburban)) g.run(3)
    b = g.garage:bays("pk_test")
    T.equal(b[1].owner, nil) T.equal(b[2].owner, g.starter) T.equal(b[3].owner, nil)
    T.truthy(g.core:sell(g.starter)) g.run(3)
    T.equal(g.garage.d.garages.pk_test, nil)
end)

T.test("a garage bought alone: its price is held between two bounds, all its places are his", function()
    local g, p = start({ id = "pk_private", kind = "private", homes = {}, included = 0, alone = true, price = 1, n = 2 })
    g.run(1)
    T.equal(g.garage:price("pk_private", "garage"), 35000)
    T.equal(g.garage:bays("pk_private")[1].state, "sale")
    p.price = 80000 g.parkings = { p } g.garage.told = nil g.garage.parks = {}
    local money = g.money
    T.truthy(g.garage:buy("pk_private", "garage"))
    T.equal(g.money, money - 80000)
    T.equal(select(2, g.garage:buy("pk_private", "garage")), "owned")
    T.equal(g.garage:bays("pk_private")[2].owner, "own")
    g.run(3) g.start() g.run(2)
    T.equal(g.garage:places()[4].mine, 2)
    -- (a bay is sold only where a place is one: anywhere else it does nothing, see vcl_workshop.allowed)
    T.equal(g.garage:price("pk_private", "workshop"), nil)
    p.spots[1].t = "workshop" p.spots = table.clone(p.spots) g.run(1)
    T.truthy(g.garage:buy("pk_private", "workshop")) T.equal(g.garage:has("pk_private", "workshop"), true)
end)

T.test("a car is kept in a level ; the level goes and comes back ; nothing falls, nothing is made without its floor", function()
    local g, p = start()
    g.own("suburban") g.run(1)
    g.down(p)
    local c = g.drive_in(p, 2)
    T.equal(g.hint, "This place is not yours.")
    g.drive_in(p, 3, nil, c) T.equal(g.hint, "This place is for sale. See My Garages.")
    T.equal(g.garage:room_for(c.handle, "pk_test"), 1)
    g.drive_in(p, 1, nil, c) T.equal(g.hint, "E   Keep this car here")
    local was = copy(c)
    g.run(0.1, true) T.equal(g.said[#g.said], "The car is in your garage. Save your game to keep it.")
    T.equal(g.garage:status(1), "in")
    T.equal(select(2, g.garage:settled("pk_test")), "standing")
    p.standing = false T.equal(select(2, g.garage:settled("pk_test")), "people", "he sits in it") p.standing = true
    g.w.get_out()
    g.up(p)
    no(g.fell) T.equal(g.w.count(), 0) T.equal(g.garage:status(1), "kept")
    g.run(20) T.equal(g.w.count(), 0, "in the street, right above: nothing is made")
    no(g.w.calls["VISE::_CREATE_VEHICLE_TRACKED"], "nor tried")
    for _ = 1, 2 do
        g.down(p) g.run(10)
        T.truthy(same(was, only(g))) T.equal(only(g).z, -49.5)
        g.up(p) no(g.fell)
    end
    g.start() g.stand(p, false) g.run(10) T.equal(g.w.count(), 0)
    g.down(p) g.run(10) T.truthy(same(was, only(g)))
end)

T.test("at the wheel in the level, the line says which place is his until he stands on it", function()
    local g, p = start()
    g.own("suburban") g.run(1)
    g.down(p)
    local s = p.spots[1]
    local c = g.w.spawn(SEDAN, s.x, s.y + 7, s.z + 0.5, 0)
    g.w.get_in(c) g.run(0.7)
    T.equal(g.hint, "Your place: 1 (behind you)")
    g.drive_in(p, 1, nil, c) T.equal(g.hint, "E   Keep this car here")
    g.run(0.1, true) g.run(0.6) T.equal(g.hint, nil, "it is on its place")
    g.w.drive(s.x, s.y + 7, s.z + 0.5, 0) g.run(0.7) T.equal(g.hint, "Your place: 1 (behind you)", "his car goes back to its own")
    g.w.get_out() g.run(0.7) T.equal(g.hint, nil, "on foot: nothing")
    local d = g.w.spawn(SEDAN, s.x, s.y + 9, s.z + 0.5, 0)
    g.w.get_in(d) g.run(0.7) T.equal(g.hint, nil, "no free place of his for another car")
end)

T.test("a street right above the level: neither is taken for the other", function()
    local g, p = start()
    g.own("suburban") g.run(1)
    g.down(p) g.keep_in(p, 1) g.up(p)
    g.down(p) g.go(p.spots[1].x, p.spots[1].y + 7)
    -- A car of the street, over the place: the one under it is made all the same.
    local street = g.w.spawn(SEDAN, p.spots[1].x, p.spots[1].y, 12.77, 0)
    g.run(8) T.equal(under(g), 1) T.equal(g.w.count(), 2)
    g.w.get_in(street) g.run(0.5) T.equal(g.hint, nil, "he is over a place, not on it")
    T.equal(select(2, g.garage:park(street.handle, "pk_test")), "no_place")
    g.w.get_out()
    -- And a car of his, out in the street over the level, stays when the level goes.
    local mine = nil
    for _, c in pairs(g.w.cars) do if c.z < 0 then mine = c end end
    g.w.get_in(mine) g.w.drive(p.spots[1].x + 9, p.spots[1].y, -49.5) g.run(1)
    T.equal(g.garage:status(1), "out")
    g.w.drive(p.spots[1].x + 9, p.spots[1].y, 12.77) g.run(1) g.w.get_out() g.run(1)
    p.standing = false g.run(3) T.equal(g.garage:settled("pk_test"), true)
    T.truthy(g.w.cars[mine.handle]) T.equal(g.garage:status(1), "out")
end)

T.test("a car of his left in the lane when the level goes is on its place the next time", function()
    local g, p = start()
    g.own("suburban") g.run(1)
    g.down(p) g.keep_in(p, 1)
    local c = only(g)
    g.w.get_in(c) g.w.drive(p.spots[1].x + 11, p.spots[1].y + 3, -49.5) g.run(1) T.equal(g.garage:status(1), "out")
    g.w.get_out() g.up(p)
    no(g.fell) T.equal(g.garage:car(1).at, "i")
    g.down(p) g.run(10)
    T.equal(only(g).x, p.spots[1].x)
end)

T.test("moved from the driveway to the parking, and back: one car, one place, whatever stands", function()
    local g, p = start()
    Play.own(g) g.run(1)
    local c = g.park("belville", 1) g.run(1)
    local was = copy(c)
    T.equal(g.garage:targets(1)[1].place, "pk_test")
    T.equal(select(2, g.garage:transfer(1, "belville", 1)), "same_place")
    T.equal(select(2, g.garage:transfer(1, "belville", 2)), "not_owned")
    T.equal(select(2, g.garage:transfer(1, "pk_test", 3)), "not_owned")
    g.w.get_in(c) T.equal(select(2, g.garage:transfer(1, "pk_test")), "inside") g.w.get_out()
    g.fail[G.SAVE_NAME] = true
    T.equal(select(2, g.garage:transfer(1, "pk_test")), "save_failed") T.equal(g.garage:car(1).place, "belville")
    g.run(1) T.equal(only(g), c, "refused: it stays") g.fail = {}
    T.truthy(g.garage:transfer(1, "pk_test"))
    g.run(8) T.equal(g.w.count(), 0) T.equal(g.garage:status(1), "kept")
    T.equal(#g.garage:cars("belville"), 0)
    g.down(p) g.run(10) T.truthy(same(was, only(g)))
    T.truthy(g.garage:buy("pk_test", "place"))
    T.truthy(g.garage:move(1, 3)) g.run(10) T.equal(only(g).x, p.spots[3].x)
    -- free_place: to another place of the same garage first.
    local ok, place, n = g.garage:free_place("pk_test", 3) T.truthy(ok) T.equal(place, "pk_test") T.equal(n, 1)
    T.equal(g.garage:free_place("pk_test", 3), true)
    T.truthy(g.garage:transfer(1, "belville"))
    g.up(p) g.run(12) T.truthy(same(was, only(g))) T.truthy(only(g).z > 0)
end)

T.test("a home is not sold over a car ; the cars are moved first when there is somewhere to go", function()
    local g, p = start()
    Play.own(g) g.own("starter") g.run(1)
    g.park("belville", 1) g.run(1)
    g.down(p) g.keep_in(p, 1) g.up(p)
    local ok, code, text = g.core:sell(g.suburban)
    no(ok) T.equal(code, "guarded") T.truthy(text:find("still holds 2 cars", 1, true))
    local plan = g.garage:before_sale(g.suburban)
    T.equal(#plan.cars, 2) T.equal(#plan.moves, 1, "one place is left, that of the other home") no(plan.all)
    T.equal(plan.moves[1].place, "pk_test") T.equal(plan.moves[1].n, 2)
    local done, why, left = g.garage:empty_home(g.suburban)
    no(done) T.equal(why, "no_place") T.equal(left, 1)
    T.truthy(g.garage:buy("starter", "garage"))
    T.truthy(g.garage:empty_home(g.suburban))
    T.truthy(g.core:sell(g.suburban)) g.run(3)
    T.equal(#g.garage.d.cars, 2)
    for _, c in ipairs(g.garage.d.cars) do T.truthy(g.garage:_his(g.garage:place(c.place), c.spot)) end
end)

T.test("the game stops at each write and each payment of an evening in the parking: no car lost or doubled, money right", function()
    local function evening(g, p)
        g.own("suburban") g.run(1)
        g.garage:buy("belville", "garage")
        g.park("belville", 1) g.run(1)
        g.garage:buy("pk_test", "place")
        g.down(p) g.keep_in(p, 1) g.run(1)
        g.garage:transfer(1, "pk_test") g.run(2)
        g.garage:transfer(2, "belville") g.run(2)
        g.garage:buy("pk_test", "repair")
        g.up(p) g.run(1)
        g.garage:transfer(2, "pk_test") g.run(1)
        g.garage:give_up(1)
    end
    local moments, count_game, park = {}, start()
    count_game.tap = function(name) moments[#moments + 1] = name end
    evening(count_game, park)
    T.truthy(#moments > 20, "moments: " .. #moments)
    for _, how in ipairs({ "game", "script" }) do
        for n = 1, #moments do
            local g, p = start()
            local seen, cut, notes = 0, nil, nil
            g.tap = function() seen = seen + 1 if seen == n then cut, notes = g.snapshot(), table.clone(g.notes) error("cut") end end
            pcall(evening, g, p)
            g.tap = nil
            if not cut then break end
            local cars = 0
            for b = 1, 3 do for _ in (cut.blocks[G.SAVE_NAMES[b]] or ""):gmatch("\nv|") do cars = cars + 1 end end
            g.blocks, g.money = cut.blocks, cut.money
            if how == "script" then g.notes = notes else g.stand(p, false) end
            g.start(how == "script")
            g.w.player.x, g.w.player.y, g.w.player.z, g.w.player.car = S.belville.x, S.belville.y + 12, g.w.floor, nil
            for _, c in pairs(g.w.cars) do c.driver = nil end
            g.run(Core.SETTLE + 14, false, 0.2)
            local at = how .. ", moment " .. n .. " (" .. moments[n] .. ")"
            local d = g.garage.d
            T.equal(#d.cars, cars, "records, " .. at) T.equal(d.order, nil, at)
            -- Every one can be seen: those outdoors, then those of the parking.
            local out = #g.garage:cars("belville")
            local strangers = 0
            for e in pairs(g.w.cars) do if not g.garage:uid_of(e) then strangers = strangers + 1 end end
            if how == "game" then T.equal(strangers, 0, at) end
            T.truthy(strangers <= 1, "the one he had just brought, " .. at)
            local live = 0 for _, c in pairs(g.w.cars) do if g.garage:uid_of(c.handle) and c.z > 0 then live = live + 1 end end
            T.truthy(live >= out, "outdoors, " .. at)
            if how == "game" then
                T.equal(live, out, at)
                g.down(p) g.run(15) T.equal(under(g), #g.garage:cars("pk_test"), "in the level, " .. at) g.up(p) no(g.fell)
            end
            local paid = 5000000 - g.money
            local own = d.garages.pk_test
            local worth = (g.core:owns(g.suburban) and g.core.index[g.suburban].price or 0) + (d.garages.belville and S.belville.price or 0)
                + (own and (count(own.own) - 1) * 15000 + (own.repair and 12500 or 0) or 0)
            T.equal(paid, worth, "money, " .. at)
        end
    end
end)

T.test("another plan: a record follows the number of its place ; without its place it waits, and can be moved", function()
    local g, p = start()
    g.own("suburban") g.run(1)
    T.truthy(g.garage:buy("pk_test", "place")) T.truthy(g.garage:buy("pk_test", "place"))
    local mine = {} for n, b in pairs(g.garage:bays("pk_test")) do if b.state == "free" then mine[#mine + 1] = n end end table.sort(mine)
    T.equal(table.concat(mine, " "), "1 3 4")
    g.down(p) g.keep_in(p, 1) g.keep_in(p, 4) g.up(p)
    local text = g.blocks[G.SAVE_NAME]
    -- Place 1 is somewhere else, place 4 is gone, 7 is new.
    local new = {}
    for _, s in ipairs(p.spots) do if s.n ~= 4 then new[#new + 1] = table.clone(s) end end
    new[1].x = new[1].x + 30 new[#new + 1] = { n = 7, x = p.spots[1].x - 4, y = p.spots[1].y, z = -50, h = 0, w = 2.6, l = 5.2 }
    p.spots = new
    g.run(1)
    T.equal(g.garage:status(2), "homeless") T.equal(select(2, g.garage:status(2)), "Its place is gone. Move it to another garage.")
    T.equal(g.blocks[G.SAVE_NAME], text, "nothing is erased")
    g.start() g.stand(p, false) g.run(1) g.down(p) g.run(10)
    T.equal(under(g), 1) T.equal(only(g).x, new[1].x)
    T.truthy(g.garage:transfer(2, "pk_test", 3)) g.run(10) T.equal(under(g), 2)
    g.up(p)
    -- The parking is told no more, then again.
    g.parkings = {} g.run(2)
    T.equal(g.garage:status(1), "homeless") T.equal(#g.garage.d.cars, 2)
    g.parkings = { p } g.run(2) T.equal(g.garage:status(1), "kept")
end)

-- 30 Dec 2026, measured in game with the mirrors: a family SUV 2.52 m, a pickup 2.73, a van 2.90 ; the places are 2.6 m wide and against each other.
T.test("a pickup or a van goes on a place of 2.6 m, but two of them never side by side", function()
    local g, p = start({ n = 4 })
    g.own("suburban") g.run(1)
    for _ = 1, 2 do g.garage:buy("pk_test", "place") end
    for i, s in ipairs(p.spots) do s.w = 2.6 s.x, s.y = p.spots[1].x + (i - 1) * 2.6 * math.cos(s.h or 0), p.spots[1].y + (i - 1) * 2.6 * math.sin(s.h or 0) end
    p.spots = table.clone(p.spots) g.run(1)
    local G1 = g.garage
    local place = G1:place("pk_test")
    local function may(n, w, but) return select(1, G1:_free(place, n, nil, nil, nil, w, 5.2, 2.2, but)), select(2, G1:_free(place, n, nil, nil, nil, w, 5.2, 2.2, but)) end
    local mine = {}
    for _, b in pairs(G1:bays("pk_test")) do if b.state == "free" then mine[#mine + 1] = b.n or 0 end end
    T.truthy(#mine >= 3, #mine .. " places")
    T.equal(may(1, 2.9), 1, "a van, nobody beside it") T.equal(select(2, may(1, 3.2)), "big")
    local c = g.w and { uid = 90, place = "pk_test", spot = 3, size = "290.570.238", model = "0x01", items = "" }
    G1.d.cars[#G1.d.cars + 1] = c
    T.equal(may(4, 2.2), 4, "a sedan beside the van") T.equal(may(1, 2.9), 1, "one place between them")
    T.equal(select(2, may(4, 2.73)), "tight", "a pickup beside the van")
    T.equal(may(4, 2.9, c), 4, "the van itself, moved one place")
    c.size = "210.480.150"
    T.equal(may(4, 2.9), 4, "a van beside a sedan")
    T.truthy(G.SAY.tight)
    table.remove(G1.d.cars)
end)

T.test("a pickup of 5.7 m on a place of 5.2 m stands back from the wall, and is made again there", function()
    local g, p = start({ n = 2 })
    g.own("suburban") g.run(1)
    local s = p.spots[1]
    s.w, s.l = 2.6, 5.2 p.spots = table.clone(p.spots) g.run(1)
    local G1 = g.garage
    local place = G1:place("pk_test")
    local n, at = G1:_free(place, 1, nil, nil, nil, 2.73, 5.73, 1.92)
    T.equal(n, 1) T.equal(select(2, G1:_free(place, 1, nil, nil, nil, 2.5, 5.95, 2)), "big", "longer than that is refused")
    local c = { uid = 91, place = "pk_test", spot = 1, size = "273.573.192", model = "0x01", items = "" }
    local q = G1:spot(c)
    local fx, fy = -math.sin(s.h or 0), math.cos(s.h or 0)
    local back = (q.x - at.x) * fx + (q.y - at.y) * fy
    T.truthy(math.abs(back + 0.265) < 0.001, "back " .. back)
    T.truthy(G1:spot(c) == q, "worked out once") T.equal(q.n, 1) T.equal(q.h, s.h or 0)
    c.size = "210.480.150"
    T.truthy(G1:spot(c) == place.by[1], "a sedan is in the middle")
    T.equal(G1:spot({ place = "pk_test", spot = 1 }), place.by[1], "an unknown size too")
end)

T.test("at the wheel on a place beside a wide one he is told why it is not kept there", function()
    local g, p = start({ n = 4 })
    g.own("suburban") g.run(1)
    for _ = 1, 2 do g.garage:buy("pk_test", "place") end
    g.garage.d.cars[1] = { uid = 90, place = "pk_test", spot = 4, size = "290.500.150", model = "0x0000000000000001", items = "", plate = "", at = "o", state = {}, block = 1 }
    g.w.half = { [SEDAN] = { 1.4, 2.5, 1.0 } }
    g.down(p)
    g.drive_in(p, 3)
    g.run(1)
    T.equal(g.hint, G.SAY.tight)
end)

T.test("the cars of a home that is sold: two wide ones are not promised two places side by side", function()
    local g, p = start({ n = 6, homes = nil })
    g.own("suburban") g.run(1)
    local q = g.park_under({ id = "pk_private", kind = "private", homes = {}, included = 0, alone = true, price = 80000, n = 2, x = 200 })
    g.garage:buy("pk_test", "place") g.run(1)
    T.truthy(g.garage:buy("pk_private", "garage")) g.run(1)
    local at = {}
    for _, s in ipairs(p.spots) do if g.garage:_his(g.garage:place("pk_test"), s.n) then at[#at + 1] = s.n end end
    for i = 1, 2 do
        g.garage.d.cars[i] = { uid = 90 + i, place = "pk_test", spot = at[i], size = "290.500.150", model = "0x0000000000000001", items = "", plate = "", at = "i", state = {}, block = 1 }
    end
    local s = g.garage:before_sale(g.suburban)
    T.truthy(#s.cars == 2 and #s.moves == 1 and not s.all, "room for one: " .. #s.moves)
    g.garage.d.cars[2].size = "190.500.150"
    s = g.garage:before_sale(g.suburban)
    T.truthy(#s.moves == 2 and s.all, "a van and a sedan")
end)

T.test("a vehicle longer than the place, a place let to a tenant", function()
    local g, p = start()
    g.own("suburban") g.run(1) T.truthy(g.garage:buy("pk_test", "place"))
    for _, s in ipairs(p.spots) do s.l = 4.2 end p.spots = table.clone(p.spots) g.run(1)
    g.down(p)
    local c = g.drive_in(p, 1)
    T.equal(g.hint, G.SAY.big) T.equal(select(2, g.garage:park(c.handle, "pk_test")), "big") T.equal(select(2, g.garage:room_for(c.handle, "pk_test")), "big")
    for _, s in ipairs(p.spots) do s.l = 5.2 end p.spots = table.clone(p.spots) g.run(1)
    T.truthy(g.garage:tenant("pk_test", 1, "t12")) T.equal(g.garage:bays("pk_test")[1].state, "other")
    T.equal(select(2, g.garage:park(c.handle, "pk_test")), "reserved")
    g.start() g.run(1) T.equal(g.garage:bays("pk_test")[1].tenant, "t12")
    T.truthy(g.garage:tenant("pk_test", 1, nil)) T.equal(g.garage:bays("pk_test")[1].state, "free")
end)

-- CARS OF OTHER MODS
local function modded(opts)
    local g, p = start(nil, opts)
    g.own("suburban") g.run(1)
    local function teach() for _, k in ipairs({ "CAR", "BIKE", "QUADBIKE" }) do g.w.F["VEHICLE::IS_THIS_MODEL_A_" .. k] = function() return k == "CAR" end end end
    teach()
    return g, p, teach
end
T.test("a car of another mod is tried first: a hidden copy, then it is kept, and there after a restart", function()
    local g, p, teach = modded()
    g.down(p)
    local c = g.drive_in(p, 1, FOREIGN)
    g.run(0.1, true)
    T.equal(g.said[#g.said], G.SAY.proving) T.equal(#g.garage.d.cars, 0, "nothing is promised yet")
    local most = 0
    for _ = 1, 100 do
        g.run(0.1)
        for _, k in pairs(g.w.cars) do if k ~= c then most = most + 1 T.truthy(k.hidden and k.frozen or k.registered, "never seen") end end
        if #g.garage.d.cars > 0 then break end
    end
    T.truthy(most > 0) T.equal(#g.garage.d.cars, 1) T.equal(g.said[#g.said], "The car is in your garage. Save your game to keep it.") T.equal(g.w.count(), 1)
    T.equal(g.garage:car(1).mod, true)
    local was = copy(c) g.w.get_out()
    g.start() teach() g.stand(p, false) g.down(p) g.run(12)
    T.truthy(same(was, only(g)))
end)
-- (a copy that lacks a few parts is not refused any more: he is asked, see vcl_garage_mods)
T.test("a copy that is not the same, or that is not made: nothing is kept without a yes, no copy stays", function()
    for _, how in ipairs({ "part", "many", "refused", "leaves", "script" }) do
        local g, p, teach = modded()
        g.down(p)
        local c = g.drive_in(p, 1, FOREIGN)
        if how == "part" then c.slots[g.w.BODY] = c.slots[g.w.BODY] + 1 g.w.pushes = { [c.slots[g.w.BODY]] = g.w.BODY + 1, [c.slots[g.w.BODY + 1]] = g.w.BODY } end
        if how == "many" then g.w.layer = {} for i = 0, 6 do c.slots[g.w.BODY + i] = c.slots[g.w.BODY + i] + 1 g.w.layer[c.slots[g.w.BODY + i]] = true end end
        if how == "refused" then g.w.refuse = true end
        g.run(0.1, true) g.run(0.6)
        if how == "leaves" then g.w.drive(p.spots[1].x, p.spots[1].y + 9) end
        if how == "script" then g.start(true) teach() end
        g.run(20)
        T.equal(#g.garage.d.cars, 0, how) T.equal(only(g), c, how)
        if how == "many" or how == "refused" then T.equal(g.said[#g.said], G.SAY.unproved) end
        if how == "part" then T.truthy(g.said[#g.said]:find("1 part may not come back", 1, true), g.said[#g.said]) end
    end
end)
T.test("the mod is taken away: the record is kept, said, and its car comes back with the mod", function()
    local g, p, teach = modded()
    g.down(p) local c = g.drive_in(p, 1, FOREIGN) g.run(0.1, true) g.run(10) T.equal(#g.garage.d.cars, 1)
    local was = copy(c) g.w.get_out() g.up(p)
    local text = g.blocks[G.SAVE_NAME]
    g.start() g.w.models[FOREIGN] = nil g.stand(p, false) g.down(p) g.run(30)
    T.equal(g.w.count(), 0) T.equal(#g.garage.d.cars, 1) T.equal(g.blocks[G.SAVE_NAME], text)
    T.equal(select(2, g.garage:status(1)), "Vehicle unavailable - required model or mod missing.")
    T.equal(g.garage:status(1), "unavailable")
    no(g.core:sell(g.suburban), "its home is not sold under it")
    g.w.models[FOREIGN] = true teach() g.run(30)
    T.truthy(same(was, only(g)))
    T.equal(select(2, g.garage:give_up(1)), "here")
    g.w.models[FOREIGN] = nil g.up(p)
    T.truthy(g.garage:give_up(1)) T.equal(#g.garage.d.cars, 0)
    T.truthy(g.core:sell(g.suburban))
end)

T.test("a repair that is paid is done, whatever moment the script stops ; never paid twice", function()
    local done = 0
    for n = 1, 9 do
        local g, p = start()
        g.own("suburban") g.run(1) T.truthy(g.garage:buy("pk_test", "repair"))
        g.down(p) local c = g.keep_in(p, 1) g.run(1)
        c.engine, c.dirt = 0.4, 0.9
        g.garage:_set(g.garage:car(1), { state = { dirt = 0.9, fuel = 0.5 } })
        T.equal(select(2, g.garage:pay_repair(1, 0)), "bad_bill") T.equal(select(2, g.garage:pay_repair(1, 60001)), "bad_bill")
        local money, seen, cut = g.money, 0, nil
        g.tap = function() seen = seen + 1 if seen == n then cut = g.snapshot() end end
        T.truthy(g.garage:pay_repair(1, 4321)) g.tap = nil
        T.equal(c.engine, 1) T.equal(g.money, money - 4321)
        if not cut then break end
        g.load(cut) g.start() g.stand(p, false) g.run(Core.SETTLE + 14, false, 0.2)
        local paid = g.money < money
        T.equal(g.money, paid and money - 4321 or money) T.equal(g.garage:car(1).state.dirt, paid and 0 or 0.9, "moment " .. n)
        if paid then done = done + 1 end
    end
    T.truthy(done >= 2)
end)

T.test("a level goes while a car is being made in it, or with one left far down the lane: neither falls", function()
    local g, p = start()
    g.own("suburban") g.run(1)
    g.down(p) g.keep_in(p, 1) g.up(p)
    for wait = 1, 20 do
        g.down(p) g.run(wait * 0.1) g.up(p)
        no(g.fell, "after " .. wait) T.equal(g.garage:car(1).at, "i")
        g.run(2) T.equal(g.w.count(), 0)
    end
    g.down(p) g.run(10)
    g.w.get_in(only(g)) g.w.drive(p.spots[1].x + 40, p.spots[1].y + 30, -49.5) g.run(1) T.equal(g.garage:status(1), "out") g.w.get_out()
    g.up(p) no(g.fell) T.equal(g.garage:status(1), "kept")
end)
T.test("two parkings side by side: the one that goes does not take the cars of the other", function()
    local g, p = start()
    local q = g.park_under({ id = "pk_other", x = 40 })
    g.own("suburban") g.run(1)
    g.stand(q, false) g.down(p) g.keep_in(p, 1)
    local c = only(g)
    g.w.get_in(c) g.w.drive(q.spots[1].x - 2, q.spots[1].y + 5, -49.5) g.run(1) g.w.get_out() g.run(3)
    T.equal(only(g), c) T.equal(g.garage:status(1), "out") T.equal(g.garage:settled("pk_other"), true)
    g.w.get_in(c) g.w.drive(p.spots[1].x, p.spots[1].y, -49.5) g.run(0.3) g.w.get_out() g.run(3) T.equal(only(g), c)
end)

T.test("twelve whole cars of 145 parts in one level: kept, made again ; no tick is over half of what a call may take", function()
    local g, p = start({ n = 14 }, { many = 131 })
    g.own("suburban") g.run(1)
    -- Half of the steps are taken by an idle loop first: a tick over the other half would stop the test.
    local function tick(press)
        T.wait(1)
        for _ = 1, 60000 do end
        g.w.tick(0.05) g.core:sync(0.05) g.pay:tick() g.garage:tick(0.05, press)
    end
    local slow = g.run
    g.run = function(seconds, press) for _ = 1, math.ceil(seconds / 0.05) do tick(press) press = false end end
    g.down(p)
    T.wait(1)
    for _ = 1, 11 do T.truthy(g.garage:buy("pk_test", "place")) T.wait(1) end
    local n = 0
    for k = 1, 14 do
        if g.garage:bays("pk_test")[k].state == "free" then T.wait(1) g.keep_in(p, k) n = n + 1 T.equal(#g.garage.d.cars, n, tostring(g.said[#g.said])) end
    end
    T.equal(n, 12)
    local was = {} for _, c in pairs(g.w.cars) do was[c.plate] = copy(c) end
    g.up(p) T.equal(g.w.count(), 0)
    g.start() g.stand(p, false) g.run(1) g.down(p)
    local t = 0
    while t < 90 do g.run(1) t = t + 1 local whole = under(g) == 12 for _, l in pairs(g.garage.live) do whole = whole and not l.step and not l.wrong end if whole then break end end      -- (a plate seen wrong is written in the next tick)
    T.equal(under(g), 12) T.truthy(t < 60, "in " .. t .. " s")
    vise.log("TWELVE|made again in " .. t .. " s|bytes=" .. #g.blocks[G.SAVE_NAMES[1]] .. "+" .. #(g.blocks[G.SAVE_NAMES[2]] or ""))
    for _, c in pairs(g.w.cars) do T.truthy(same(was[c.plate], c), c.plate) T.wait(1) end
    g.run = slow g.up(p) no(g.fell)
end)

T.test("one door in the middle of two places: a car between them stands on the nearest, while the other one is his and empty", function()
    local g, p = start()
    g.own("suburban") g.run(1)
    g.down(p)
    local s, o = p.spots[1], p.spots[2]
    local side = o.x > s.x and 1 or -1
    local function says(text, part, why) T.truthy(string.find(tostring(text), part, 1, true), (why or "") .. ": " .. tostring(text)) end
    local c = g.w.spawn(SEDAN, s.x, s.y, s.z + 0.5, 0)
    g.w.get_in(c)
    local function at(dx) g.w.drive(s.x + side * dx, s.y, s.z + 0.5, 0) g.way = nil g.run(0.7) return g.hint end
    says(at(1.25), "Your place: 1 (more to the", "the place beside it is not his")
    T.truthy(g.garage:buy("pk_test", "place")) T.truthy(g.garage:buy("pk_test", "place")) g.run(1)
    s, o = p.spots[3], p.spots[4]
    T.equal(at(1.25), "E   Keep this car here") says(at(-1.25), "Your place: 3 (more to the", "the place on that side is not his")
    at(1.25) g.run(0.1, true) g.run(1)
    T.equal(g.garage:car(1).spot, 3) T.equal(g.garage:status(1), "in")
    g.w.get_out() g.up(p) g.run(3) g.down(p) g.run(12)
    local back = only(g) T.truthy(math.abs(back.x - s.x) < 0.1, "made again in the middle of its place")
    -- Now a second car: between the two, it would stand against the first one.
    local d = g.w.spawn(SEDAN, o.x, o.y, o.z + 0.5, 0) g.w.get_in(d)
    g.w.drive(o.x - side * 1.25, o.y, o.z + 0.5, 0) g.way = nil g.run(0.7)
    says(g.hint, "Your place: 4 (more to the")
end)

T.test("a car left nearly on its place is told which way to go", function()
    local g, p = start()
    g.own("suburban") g.run(1)
    g.down(p)
    local s = p.spots[1]
    local c = g.w.spawn(SEDAN, s.x, s.y, s.z + 0.5, 0)
    g.w.get_in(c)
    local function at(dx, dy, h) g.w.drive(s.x + dx, s.y + dy, s.z + 0.5, h or 0) g.way = nil g.run(0.7) return g.hint end
    T.equal(at(-1.6, 0), "Your place: 1 (more to the right)")
    T.equal(at(1.6, 0), "Your place: 1 (more to the left)")
    T.equal(at(0, 1.4), "E   Keep this car here", "a little back: it stands on it") T.equal(at(0, -1.4), "E   Keep this car here")
    T.equal(at(0, -2.4), "Your place: 1 (further forward)")
    T.equal(at(0, 2.4), "Your place: 1 (back a little)")
    T.equal(at(0, 2.4, math.pi), "Your place: 1 (further forward)", "it came in backwards")
    T.equal(at(0, -7), "Your place: 1", "far from it, in front: the text stands over the place")
    T.equal(at(0, 7), "Your place: 1 (behind you)", "he went past it")
    T.equal(at(-5, 0), "Your place: 1 (on your right)")
    T.equal(at(-5, 0, math.pi), "Your place: 1 (on your left)", "the other way round")
    T.equal(at(0, 0), "E   Keep this car here")
end)

T.test("in a garage of several places of his, the free one he is nearly on is the one shown", function()
    local g, p = start()
    g.own("suburban") g.run(1)
    g.down(p)
    T.truthy(g.garage:buy("pk_test", "place")) T.wait(1)       -- (the second one is of a neighbour: his are 1 and 3)
    local s = p.spots[3]
    local c = g.w.spawn(SEDAN, s.x + 1.1, s.y, s.z + 0.5, 0)
    g.w.get_in(c) g.run(0.7)
    T.truthy(tostring(g.hint):find("Your place: 3", 1, true), tostring(g.hint))
    g.w.drive(s.x, s.y - 0.85, s.z + 0.5, 0) g.way = nil g.run(0.7)
    T.equal(g.hint, "E   Keep this car here", "a little back is good")
    T.equal(g.garage:bays("pk_test")[3].state, "free")
end)

T.test("a garage with one place takes a car that came in by the middle of the door", function()
    local g, p = start()
    g.own("suburban") g.run(1)
    g.down(p)
    local s = p.spots[1]
    local c = g.w.spawn(SEDAN, s.x + 1, s.y, s.z + 0.5, 0)
    g.w.get_in(c) g.run(0.7)
    T.equal(g.hint, "Your place: 1 (more to the left)", "with others beside it: no")
    local all = p.spots
    p.spots = { s }
    g.run(0.7)
    T.equal(g.hint, "E   Keep this car here")
    p.spots = all
end)
