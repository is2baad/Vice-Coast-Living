-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL garages: parking, leaving, coming back, a game that stops at any moment, an older save that is loaded, what is bought, the sale
-- of the home. The rules (vcl_garage), the calls (vcl_garage_port), Core and the payments are the real ones ; the game is made up.
local T = require("vise_test")
local Core = require("vcl_core")
local G = require("vcl_garage")
local Models = require("vcl_garage_models")
local Play = require("vcl_garage_game")
local Store = require("vcl_garage_store")

local game, same, only, copy, own, SEDAN, FOREIGN = Play.game, Play.same, Play.only, Play.copy, Play.own, Play.SEDAN, Play.FOREIGN
local S = G.places_of()

local function no(v, text) T.truthy(not v, text) end

T.test("the garages for sale stand by the door of a furnished home, their places apart from each other", function()
    local g = game() g.start()
    for i, p in ipairs({ S.belville, S.starter, S.villa }) do
        local id = ({ "suburban", "starter", "villa" })[i]
        g.own(id)
        T.equal(g.garage:home(p), g[id])
        T.truthy(p.price >= 25000 and p.price <= 75000)
        for a = 1, #p.spots do for b = a + 1, #p.spots do
            local along, across = g.port.within(p.spots[a], p.spots[b].x, p.spots[b].y)
            T.truthy(along >= 6 or across >= 3.1, "room between two places")
        end end
    end
end)

T.test("the numbers of the parts, the text of the save, its refusals", function()
    local list = { 0, 1, 84, 85, 4294967295, 0xFDB508CB, 0x80000000 }
    T.equal(table.concat(G.unpack(G.pack(list)), " "), table.concat(list, " "))
    no(G.pack(list):find("[|\n]"))
    local d = { rev = 3, top = 4, garages = { belville = { places = 2, repair = true, custom = true, rest = "z" } }, cars = { { uid = 4, place = "belville", spot = 1, at = "o", model = SEDAN, plate = "CJ9  34L",
        ptype = -1, state = { dirt = 0.21, inside = 0, mud = 1, fuel = 0.5 }, items = G.pack(list) } }, order = { place = "belville", what = "paint", ticket = 7, uid = 0, off = "", on = "" } }
    local text = Store.encode(d, 1, { rev = 3 })
    local back = G.decode(text)
    T.equal(Store.encode(back, 1, { rev = 3 }), text, "what a later version added to a garage is kept")
    T.equal(back.cars[1].plate, "CJ9  34L")
    T.equal(back.garages.belville.rest, "z")
    T.equal(back.garages.belville.custom, true) no(back.garages.belville.paint)
    T.equal(select(2, G.decode(text:gsub("34L", "35L"))), "damaged")
    T.equal(select(2, G.decode("VCLG4|1|0|1\n")), "newer")
    T.equal(select(2, G.decode(nil)), "empty")
    T.equal(G.swapped("aaaaabbbbbccccc", "bbbbb" .. G.NONE, "dddddeeeee"), "aaaaadddddccccceeeee")
    T.truthy(Models.known(SEDAN))
    no(Models.known(FOREIGN))
    no(Models.known(nil))
end)

T.test("a car is kept only by who really sits in it: not while somebody pulls at its door, and a second after", function()
    local g = game() g.start()
    own(g)
    g.port.calm = function() return g.sits end
    g.sits = false
    g.bring("belville", 1)
    g.run(1.5)
    T.equal(g.hint, nil)
    g.run(0.1, true)
    T.equal(#g.garage.d.cars, 0, "the key does nothing")
    g.sits = true
    g.run(0.5)
    T.equal(g.hint, nil, "not yet")
    g.run(1)
    T.equal(g.hint, "E   Keep this car here")
    g.sits = false
    g.run(0.1)
    T.equal(g.hint, nil, "pulled again")
end)

T.test("a car is parked, he goes far away and restarts the game: it is there, the same, and only one", function()
    local g = game() g.start()
    own(g)
    g.bring("belville", 1)
    T.equal(g.hint, "E   Keep this car here")
    local c = only(g)
    c.slots[g.w.P1], c.slots[g.w.WHEEL], c.dirt, c.fuel = 0x11000009, 0x20000004, 0.63, 21
    local was = copy(c)
    g.run(0.1, true)
    T.equal(g.hint, nil)
    T.equal(g.said[#g.said], "The car is in your garage. Save your game to keep it.")
    g.w.get_out()
    g.run(2)
    T.equal(only(g), c, "his own car stays his own car")
    g.go(5000, 5000) g.run(5)
    T.equal(only(g), c, "it is never taken away while he plays")
    g.start()                                       -- the game is started again: the street is empty
    g.run(12)
    local d = only(g)
    T.truthy(same(was, d), "the same car")
    no(d.hidden) no(d.frozen)
    T.truthy(g.port.within(S.belville.spots[1], d.x, d.y) < 0.1)
    g.start(true) g.run(5)                          -- the script alone is started again
    T.equal(only(g), d)
    g.go(5000, 5000) g.run(5)                       -- one made here goes when he is far, and comes back
    T.equal(g.w.count(), 0)
    g.go(S.belville.x, S.belville.y) g.run(12)
    T.truthy(same(was, only(g)))
end)

T.test("he drives it away: loaded again, it is back on its place, and never twice", function()
    local g = game() g.start()
    own(g)
    g.park("belville", 1) g.run(1)
    local early = g.snapshot()
    g.start() g.run(12)
    local c = only(g)
    g.w.get_in(c) g.w.drive(c.x + 50, c.y) g.run(2)
    T.equal(g.garage.d.cars[1].at, "o")
    g.run(20)
    T.equal(only(g), c, "none is made while it is in the street")
    local late = g.snapshot()
    g.start() g.run(12)
    T.equal(g.w.count(), 1, "saved while it was out")
    T.equal(g.garage.d.cars[1].at, "i")
    -- An older save is loaded and the street stays as it is: the car found there is this one.
    g.w.get_in(only(g)) g.w.drive(S.belville.x + 70, S.belville.y) g.w.get_out() g.run(2)
    g.load(early) g.run(15)
    T.equal(g.w.count(), 1)
    g.load(late) g.run(15)
    T.equal(g.w.count(), 1)
end)

T.test("a save from before the garage: no car of ours stays behind", function()
    local g = game() g.start()
    g.own("suburban")
    local before = g.snapshot()
    T.truthy(g.garage:buy("belville", "garage"))
    g.park("belville", 1) g.start() g.run(12)
    T.equal(g.w.count(), 1)
    g.load(before) g.run(5)
    T.equal(g.w.count(), 0)
    T.equal(next(g.garage.d.garages), nil)
end)

T.test("the game stops at each write and each payment: at most one car, never a car lost, never paid twice", function()
    -- All the moments of a whole evening, one after the other.
    local function evening(g)
        g.own("suburban")
        g.garage:buy("belville", "garage")
        g.park("belville", 1) g.run(1)
        g.garage:buy("belville", "place")
        g.w.get_in(only(g)) g.w.drive(S.belville.x + 60, S.belville.y) g.run(1)
        g.garage:bring_back(1)
        g.w.get_out() g.run(1)
        g.garage:bring_back(1) g.run(12)
    end
    local moments, count = {}, game()
    count.start()
    count.tap = function(name) moments[#moments + 1] = name end
    evening(count)
    T.truthy(#moments > 12, "moments: " .. #moments)
    for n = 1, #moments do
        local g, seen = game(), 0
        g.start()
        local cut = nil
        g.tap = function() seen = seen + 1 if seen == n then cut = g.snapshot() end end
        evening(g)
        g.tap = nil
        T.truthy(cut)
        g.load(cut)
        g.start() g.run(Core.SETTLE + 14, false, 0.2)            -- Core waits that long before it judges a purchase that was cut
        local d = g.garage.d
        T.equal(g.w.count(), #d.cars, "after moment " .. n .. " (" .. moments[n] .. ")")
        T.equal(d.order, nil)
        if cut.blocks[G.SAVE_NAME] and cut.blocks[G.SAVE_NAME]:find("\nv|") then T.equal(#d.cars, 1, "the record of moment " .. n) end
        -- What he has is what he paid.
        local paid = 5000000 - g.money
        local worth = (g.core:owns(g.suburban) and g.core.index[g.suburban].price or 0) + (d.garages.belville and S.belville.price + (d.garages.belville.places - 1) * G.PRICE.place or 0)
        T.equal(paid, worth, "money after moment " .. n .. " (" .. moments[n] .. ")")
    end
end)

-- 30 Dec 2026, in the game: every new vehicle without doors is "treated as a mission's". A quad and a golf cart were refused for it.
T.test("what the game says of every quad and golf cart does not keep them out", function()
    local g = game() g.start()
    own(g)
    local c = g.bring("belville", 1)
    c.treated = true
    g.run(0.1, true)
    T.truthy(#g.garage.d.cars == 1, tostring(g.said[#g.said]))
end)

T.test("what cannot be kept is refused, and nothing changes", function()
    local g = game() g.start()
    own(g)
    local function refused(text, set, model)
        local c = g.bring("belville", 1, model)
        if set then set(c) end
        local text0, n = g.blocks[G.SAVE_NAME], g.w.count()
        g.run(0.1, true)
        T.equal(g.said[#g.said], text)
        T.equal(#g.garage.d.cars, 0)
        T.equal(g.blocks[G.SAVE_NAME], text0)
        T.equal(g.w.count(), n)
        g.w.mission, g.fail = nil, {}
        g.w.get_out() g.w.cars[c.handle] = nil
    end
    refused(G.SAY.foreign, nil, FOREIGN)
    refused(G.SAY.story, function(c) c.others, c.treated = true, true end)
    refused(G.SAY.story, function(c) c.others = true end, "0x10D323D555AC74DB")
    refused(G.SAY.mission, function() g.w.mission = true end)
    refused(G.SAY.parts, function(c) c.slots[0x99] = 0x77777777 end)
    refused(G.SAY.wreck, function(c) c.engine = 0 end)
    refused(G.SAY.save_failed, function() g.fail[G.SAVE_NAME] = true end)
    -- Between the two places, or moving: nothing is offered.
    g.garage:buy("belville", "place")
    local a, b = S.belville.spots[1], S.belville.spots[2]
    local c = g.bring("belville", 1)
    g.w.drive((a.x + b.x) / 2, (a.y + b.y) / 2) g.run(0.2)
    T.equal(g.hint, nil)
    g.w.drive(a.x, a.y) c.speed = 3 g.run(0.2)
    T.equal(g.hint, nil)
end)

T.test("a motorcycle is kept, though the game calls every motorcycle a mission's ; a boat is no car", function()
    local g = game() g.start()
    own(g)
    g.bring("belville", 1, "0x10D323D555AC74DB")
    g.run(0.1, true)
    T.equal(#g.garage.d.cars, 1, "kept")
    g.w.get_out() g.start() g.run(12)
    T.equal(only(g).model, "0x10D323D555AC74DB", "and rebuilt")
    for _, boat in ipairs({ "0x0AF5430C4343839E", "0xFA7E8F53297907DC", "0xE8C66FF6F335D9C2" }) do no(Models.known(boat)) end
end)

T.test("a damaged car is kept, and he is told that its damage stays", function()
    local g = game() g.start()
    own(g)
    local c = g.bring("belville", 1)
    c.engine, c.body = 0.5, 0.7
    g.run(0.1, true)
    T.truthy(g.said[#g.said]:find("until you repair it", 1, true))
    T.equal(c.engine, 0.5, "the one he drives is left as it is")
    g.w.get_out() g.start() g.run(12)
    T.truthy(math.abs(only(g).engine - 0.5) < 0.01 and only(g).body < 0.8, "as he left it")
end)

T.test("a full garage, another place, a second car: each on its own", function()
    local g = game() g.start()
    own(g)
    g.park("belville", 1)
    local c = g.bring("belville", 1)
    g.w.drive(S.belville.spots[2].x, S.belville.spots[2].y) g.run(0.2)
    T.equal(g.hint, G.SAY.no_place)
    T.equal(select(2, g.garage:park(c.handle, "belville")), "no_place")
    T.truthy(g.garage:buy("belville", "place"))
    T.equal(select(2, g.garage:buy("belville", "place")), "full_room", "never more than the measured room")
    g.run(0.1, true) g.w.get_out()
    T.equal(#g.garage.d.cars, 2)
    T.truthy(g.garage.d.cars[1].spot ~= g.garage.d.cars[2].spot)
    g.start() g.run(20)
    T.equal(g.w.count(), 2)
end)

T.test("nothing is made on another car, on him, or before the ground is there", function()
    local g = game() g.start()
    own(g)
    g.park("belville", 1) g.run(1)
    local s = S.belville.spots[1]
    g.w = nil g.unloaded = true
    g.start()
    local other = g.w.spawn(SEDAN, s.x + 1, s.y, 12.8, 0)
    g.run(8) T.equal(g.w.count(), 1, "no ground")
    g.unloaded = false g.run(8) T.equal(g.w.count(), 1, "a car of the street is there")
    T.truthy(g.w.cars[other.handle], "and it is left alone")
    g.w.cars[other.handle] = nil
    g.go(s.x, s.y) g.run(8) T.equal(g.w.count(), 0, "he stands there")
    g.go(s.x + 8, s.y) g.run(10) T.equal(g.w.count(), 1)
end)

T.test("another save is loaded while the game makes a car: the late one goes", function()
    local g = game() g.start()
    own(g)
    g.park("belville", 1) g.run(1)
    local s = g.snapshot()
    g.start() g.run(12) g.go(5000, 5000) g.run(5)
    T.equal(g.w.count(), 0)
    g.go(S.belville.x, S.belville.y)
    for i = 1, 400 do if i % 6 == 0 then T.wait(1) end g.run(0.05) if #g.w.queue > 0 then break end end
    T.equal(#g.w.queue, 1)
    g.load(s) g.run(15)
    T.equal(g.w.count(), 1)
end)

T.test("not enough money, bought twice, no home, a garage that was not measured", function()
    local g = game() g.start()
    T.equal(select(2, g.garage:buy("belville", "garage")), "not_home")
    g.own("suburban")
    T.equal(select(2, g.garage:buy("belville", "place")), "not_owned")
    g.money = 34999
    T.equal(select(2, g.garage:buy("belville", "garage")), "insufficient")
    T.equal(g.money, 34999) T.equal(next(g.garage.d.garages), nil) T.equal(g.garage.d.order, nil)
    g.money = 100000
    T.truthy(g.garage:buy("belville", "garage"))
    T.equal(select(2, g.garage:buy("belville", "garage")), "owned")
    T.equal(g.money, 65000)
    g.fail[G.SAVE_NAME] = true
    T.equal(select(2, g.garage:buy("belville", "place")), "save_failed")
    T.equal(g.money, 65000)
end)

T.test("the home is not sold while a car is in its garage ; empty, the garage goes with it", function()
    local g = game() g.start()
    own(g)
    g.park("belville", 1) g.run(1)
    local ok, code, text = g.core:sell(g.suburban)
    no(ok) T.equal(code, "guarded") T.truthy(text:find("still holds a car", 1, true))
    T.equal(select(2, g.garage:let_go(9)), "none")
    T.truthy(g.garage:let_go(1))
    T.equal(only(g).mission, false, "the car stays in the street")
    T.truthy(g.core:sell(g.suburban)) g.run(3)
    no(g.core:owns(g.suburban))
    T.equal(next(g.garage.d.garages), nil)
    g.start() g.run(5)
    T.equal(g.w.count(), 0)
end)

T.test("a car that is away cannot be let go ; a lost or wrecked one is brought back, one of it", function()
    local g = game() g.start()
    own(g)
    g.park("belville", 1) g.run(1)
    T.equal(select(2, g.garage:bring_back(1)), "here")
    local c = only(g)
    g.w.get_in(c) g.w.drive(c.x + 40, c.y) g.run(1)
    T.equal(select(2, g.garage:bring_back(1)), "inside")
    g.w.get_out() c.dead, c.engine = true, 0
    T.truthy(g.garage:bring_back(1)) g.run(15)
    T.truthy(math.abs(only(g).engine - 0.3) < 0.01 and not only(g).dead, "badly damaged, and it runs")
    -- The game takes it away by itself.
    c = only(g) g.w.get_in(c) g.w.drive(c.x + 40, c.y) g.run(1) g.w.get_out() g.w.cars[c.handle] = nil
    T.equal(select(2, g.garage:let_go(1)), "away")
    g.run(15)
    T.equal(g.w.count(), 1)
end)

T.test("the save is full (other scripts have the other names of the save): the car is refused and the others stay", function()
    local g = game({ blocks = 1 }) g.start()
    own(g) g.garage:buy("belville", "place")
    g.park("belville", 1)
    g.garage.d.cars[1].items = string.rep("#####", 640)
    g.bring("belville", 2) g.run(0.1, true)
    T.equal(g.said[#g.said], G.SAY.save_full)
    T.equal(#g.garage.d.cars, 1)
end)

T.test("a save of a later version, or damaged: read by nobody, written by nobody", function()
    for _, text in ipairs({ "VCLG4|9|3|1\nabc", "something else" }) do
        local g = game() g.start()
        g.own("suburban")
        g.blocks[G.SAVE_NAME] = text
        g.start() g.run(5)
        T.equal(select(2, g.garage:buy("belville", "garage")), "broken")
        T.equal(g.blocks[G.SAVE_NAME], text)
        no(g.core:sell(g.suburban))
    end
end)

T.test("an older VISE has not what a garage needs: said, nothing sold", function()
    local g = game({ absent = { ["VISE::_CREATE_VEHICLE_TRACKED"] = true } }) g.start()
    g.own("suburban")
    T.equal(select(2, g.garage:buy("belville", "garage")), "no_native")
    T.truthy(g.core:sell(g.suburban))
end)

T.test("paint: a preview costs nothing and is undone ; paid, it is in the record", function()
    local g = game() g.start()
    own(g)
    g.park("belville", 1) g.run(1)
    local c = only(g)
    T.equal(select(2, g.garage:colors(1, 1)), "station")
    T.truthy(g.garage:buy("belville", "paint"))
    local list = g.garage:colors(1, 1)
    T.truthy(#list >= 5)
    local was, money = copy(c), g.money
    local pick = list[1].part ~= was.slots[g.w.P1] and list[1] or list[2]
    T.truthy(g.garage:preview(1, 1, pick.part))
    T.truthy(g.garage:preview(1, 2, g.garage:colors(1, 2)[3].part))
    T.equal(c.slots[g.w.P1], pick.part)
    g.garage:cancel()
    T.truthy(same(was, c)) T.equal(g.money, money)
    g.garage:preview(1, 1, pick.part) g.go(S.belville.x + 60, S.belville.y) g.run(1)
    T.truthy(same(was, c), "he walks away: undone")
    g.go(S.belville.x, S.belville.y)
    g.garage:preview(1, 1, pick.part) g.money = 100
    T.equal(select(2, g.garage:confirm()), "insufficient")
    T.truthy(same(was, c))
    g.money = money
    g.garage:preview(1, 1, pick.part)
    T.truthy(g.garage:confirm())
    T.equal(g.money, money - G.PRICE.respray)
    T.equal(select(2, g.garage:confirm()), "same", "not paid twice")
    g.start() g.run(12)
    T.equal(only(g).slots[g.w.P1], pick.part)
end)

-- BASIC CUSTOMIZATION
local RIM, TINT = 0x5FBD8E4D, 0x5DEA4CAC
local function shop(model, setup)
    local g = game() g.start()
    if setup then setup(g.w) end
    own(g)
    if model then g.port.known = function() return true end end
    g.park("belville", 1, model) g.run(1)
    T.equal(select(2, g.garage:rims(1)), "station")
    T.truthy(g.garage:buy("belville", "custom"))
    T.equal(select(2, g.garage:buy("belville", "custom")), "owned")
    return g, only(g)
end

T.test("rims: seen on the car first, given back for nothing, paid once, and there after a restart", function()
    local g, c = shop()
    local was, money, text = copy(c), g.money, g.blocks[G.SAVE_NAME]
    local list, colors = g.garage:rims(1), g.garage:colors(1, 3)
    T.truthy(#list >= 6 and #list <= 12) T.truthy(#colors >= 5)
    T.equal(select(2, g.garage:colors(1, 1)), "station", "paint has its own station")
    T.truthy(g.garage:preview_rim(1, list[2].part)) g.run(1)
    T.truthy(g.garage:preview(1, 3, colors[3].part)) g.run(1)
    T.equal(c.slots[RIM], list[2].part) T.equal(c.slots[TINT], colors[3].part)
    g.run(8)
    T.equal(g.blocks[G.SAVE_NAME], text, "nothing of it is saved") T.equal(g.money, money)
    g.garage:cancel()
    T.truthy(same(was, c)) T.equal(g.money, money)
    g.garage:preview_rim(1, list[2].part)
    T.equal(select(2, g.garage:confirm()), "wait", "not paid before it is seen on the car") g.run(1)
    g.money = 100
    T.equal(select(2, g.garage:confirm()), "insufficient")
    T.truthy(same(was, c)) T.equal(g.money, 100) g.money = money
    g.garage:preview_rim(1, list[2].part) g.run(1) g.garage:preview(1, 3, colors[3].part) g.run(1)
    T.truthy(g.garage:confirm())
    T.equal(select(2, g.garage:confirm()), "same")
    T.equal(g.money, money - G.PRICE.respray)
    for _ = 1, 2 do
        g.start() g.run(12)
        T.equal(only(g).slots[RIM], list[2].part) T.equal(only(g).slots[TINT], colors[3].part)
        for _, k in ipairs(g.w.WHEELS) do T.truthy(only(g).slots[k[1]]) end
    end
    local seen = {}
    for _, i in ipairs(G.unpack(g.garage:car(1).items)) do local s = g.port.slot(i) no(seen[s], "one part a slot") seen[s] = true end
end)

T.test("rims: only those the game lists for this car, whatever its model", function()
    local g = shop(FOREIGN, function(w) w.not_for = { [0x49A2DB0F] = true, [0x1979189D] = true } end)
    local list = g.garage:rims(1)
    T.equal(#list, 5)
    for _, r in ipairs(list) do no(g.w.not_for[r.part]) end
    T.equal(select(2, g.garage:preview_rim(1, 0x49A2DB0F)), "no_rims")
    no(g.garage.session)
    g = shop(FOREIGN, function(w) w.not_for = {} for _, i in ipairs(w.parts[RIM]) do w.not_for[i] = true end end)
    T.equal(select(2, g.garage:rims(1)), "no_rims")
    -- A vehicle whose wheels are not made of these seven: nothing is tried on it.
    local c
    g, c = shop() c.slots[0x85BE39BE] = nil
    T.equal(select(2, g.garage:rims(1)), "no_rims") T.equal(select(2, g.garage:colors(1, 3)), "no_rims")
end)

T.test("a rim that takes a wheel, or any other part, off the car: its own are put back, refused in words, nothing paid", function()
    for _, slot in ipairs({ 0x39D5E253, 0x17937B6A, "BODY" }) do
        local g, c = shop()
        if slot == "BODY" then slot = g.w.BODY end
        c.slots[slot] = c.slots[slot] or g.w.parts[slot][1]
        local was, money, text = copy(c), g.money, g.blocks[G.SAVE_NAME]
        g.w.pushes = { [0x98B83C7D] = slot }
        T.truthy(g.garage:preview_rim(1, 0x98B83C7D))
        no(c.slots[slot])
        T.equal(select(2, g.garage:confirm()), "wait")
        g.run(5)
        no(g.garage.session)
        T.equal(g.said[#g.said], G.SAY.refused)
        T.truthy(same(was, c)) T.equal(g.money, money) T.equal(g.blocks[G.SAVE_NAME], text)
        T.truthy(g.garage:preview_rim(1, 0xBF80CEE1), "another one can be tried") g.run(1)
        T.truthy(g.garage:confirm()) T.equal(c.slots[RIM], 0xBF80CEE1)
    end
end)

T.test("a preview that is not paid never stays: the script, the game or the save starts again", function()
    for _, how in ipairs({ "script", "game", "save" }) do
        local g, c = shop()
        local was, money = copy(c), g.money
        local saved = g.snapshot()
        g.garage:preview_rim(1, 0x98B83C7D) g.run(1)
        if how == "save" then g.load(saved) else g.start(how == "script") end     -- no unload: it stopped dead
        g.run(12)
        T.equal(only(g).slots[RIM], was.slots[RIM], how) T.equal(g.money, money)
        T.equal(G.decode(g.blocks[G.SAVE_NAME]).cars[1].items, g.garage:car(1).items)
        T.truthy(same(was, only(g)), how)
    end
end)

T.test("the script stops at each moment of the payment of new rims: the car wears what was paid, nothing else, paid at most once", function()
    local kept = 0
    for n = 1, 9 do
        local g, c = shop()
        local own_rim, money, seen = c.slots[RIM], g.money, 0
        g.garage:preview_rim(1, 0x98B83C7D) g.run(1)
        local cut, notes = nil, nil
        g.tap = function() seen = seen + 1 if seen == n then cut, notes = g.snapshot(), table.clone(g.notes) end end
        T.truthy(g.garage:confirm())
        g.tap = nil
        if not cut then T.truthy(n > 5, "moments: " .. n) break end
        g.blocks, g.money, g.notes = cut.blocks, cut.money, notes           -- the disk as it was then ; the car is as he saw it
        g.deaf = true g.start(true) g.run(3) g.deaf = false      -- BuckMe takes a moment to answer
        g.run(Core.SETTLE + 14, false, 0.2)                     -- Core waits that long before it judges a payment that was cut
        local paid = g.money < money
        T.equal(g.money, paid and money - G.PRICE.respray or money)
        local want, items = paid and 0x98B83C7D or own_rim, {}
        for _, i in ipairs(G.unpack(g.garage:car(1).items)) do items[g.port.slot(i)] = i end
        T.equal(items[RIM], want, "record, moment " .. n) T.equal(only(g).slots[RIM], want, "car, moment " .. n)
        T.equal(g.garage.d.order, nil)
        if paid then kept = kept + 1 end
    end
    T.truthy(kept >= 2)
end)

T.test("a car with new rims, left in the street: the game puts it back, it is his, and it is one", function()
    local g, c = shop()
    local spot, money = S.belville.spots[1], g.money
    g.garage:preview_rim(1, 0x98B83C7D) g.run(1) g.garage:preview(1, 3, g.garage:colors(1, 3)[2].part) g.run(1)
    T.truthy(g.garage:confirm())
    local text, rim = c.plate, c.slots[TINT]
    g.w.keeps = 170
    g.w.get_in(c) g.w.drive(spot.x + 45, spot.y) g.run(1) g.w.get_out() g.run(3)
    T.equal(g.garage:car(1).at, "o")
    for _ = 1, 2 do
        g.w.player.x = spot.x + 3000 g.run(4) T.equal(g.w.count(), 0)
        g.w.player.x = spot.x - 5 g.run(15) g.w.player.x = spot.x + 20 g.run(8)
        T.equal(g.w.like(SEDAN, text), 1) T.equal(g.garage:uid_of(only(g).handle), 1)
        T.equal(only(g).slots[RIM], 0x98B83C7D) T.equal(only(g).slots[TINT], rim)
    end
    c = only(g)
    g.w.get_in(c) g.w.drive(spot.x, spot.y, nil, spot.h) g.run(1)
    T.truthy(g.garage:park(c.handle, "belville")) g.w.get_out()
    g.start() g.run(12)
    T.equal(only(g).slots[RIM], 0x98B83C7D) T.equal(only(g).slots[TINT], rim)
    T.equal(g.money, money - G.PRICE.respray)
end)

T.test("he is taken far away in the middle of a preview: the car comes back with its own rims", function()
    local g, c = shop()
    local spot, was = S.belville.spots[1], c.slots[RIM]
    g.w.keeps = 170
    g.garage:preview_rim(1, 0x98B83C7D) g.run(1)
    g.w.player.x = spot.x + 3000 g.run(4)
    g.w.player.x = spot.x - 5 g.run(15)
    T.equal(only(g).slots[RIM], was)
    T.equal(g.garage:uid_of(only(g).handle), 1)
end)

T.test("he drives off in the middle of a preview: undone, and what is parked is what was paid", function()
    local g, c = shop()
    local was = c.slots[RIM]
    g.garage:preview_rim(1, 0x98B83C7D) g.run(1)
    T.equal(select(2, g.garage:park(c.handle, "belville")), "not_ready")
    g.w.get_in(c) g.run(1)
    no(g.garage.session) T.equal(c.slots[RIM], was)
    T.truthy(g.garage:park(c.handle, "belville"))
end)

T.test("repair: offered beside a damaged car once the station is bought", function()
    local g = game() g.start()
    own(g)
    local c = g.park("belville", 1) g.run(1)
    c.engine, c.body = 0.6, 0.6
    T.equal(#g.garage:tasks(), 0)
    T.truthy(g.garage:buy("belville", "repair"))
    local t = g.garage:tasks()[1]
    T.truthy(t) T.equal(#t.steps, 2) T.equal(t.begin(), true)
    t.finish()
    T.equal(c.engine, 1) T.equal(c.body, 1)
    T.equal(#g.garage:tasks(), 0)
end)

T.test("the pages: buy, equip, name and leave a garage; the home says what parks there, and its cars move before a sale", function()
    local Menu = require("vcl_menu")
    local g = game() g.start()
    g.own("suburban")
    local w, names = { yes = true }, {}
    local shop = { page = function(_, c) return { c.UI.info("Engine", "980 $") } end, colors = function(_, uid, n) if w.reading then return nil, "wait" end return g.garage:colors(uid, n) end,
        say = function(code) return "shop: " .. tostring(code) end, start = function(_, uid) w.started = uid if w.no then return false, w.no end return true end }
    local UI = { info = function(l, v) return { kind = "info", label = l, value = v } end, action = function(l, f) return { kind = "action", label = l, fn = f } end,
        submenu = function(l, m) return { kind = "submenu", label = l, menu = m } end, menu = function(t, r) return { title = t, rows = r } end,
        toggle = function(l, _, f) return { kind = "toggle", label = l, fn = f } end, confirm = function(t, b, f) w.asked = t .. "\n" .. b f(w.yes) end,
        notify = function(s) w.said = s end, close_all = function() end }
    local lazy = Menu.lazy
    Menu.lazy = function(ui, title, fill) return ui.menu(title, fill()) end
    local use_shop = false
    local function row(...)
        T.wait(1)
        local menu, r = Menu.build(g.core, UI, nil, { garages = g.garage, waypoint = function(_, name) w.gps = name end, workshop = use_shop and shop or nil,
            garage_where = function(id) local at = g.garage:street(id) if at then at.area = "Vice Beach" end return at end,
            garage_names = { get = function(id) return names[id] end, set = function(id, n) names[id] = n return true end } }), nil
        for _, start in ipairs({ ... }) do
            r = nil
            for _, k in ipairs(menu.rows) do if not r and k.label:sub(1, #start) == start then r = k end end
            if not r then return nil end
            menu = r.menu
        end
        return r
    end
    local MY, B = "My Garages & Parking", "Belville House Driveway"
    local name = g.core.index[g.suburban].name
    T.truthy(row(MY, "Starter Home Driveway").value:find("first", 1, true))
    T.equal(row(name, "Parking").value, "Driveway, in the open air, 2 places, sold separately")
    w.yes = false row(MY, "Buy Belville House Driveway: ").fn()
    T.truthy(w.asked:find("35 000 $", 1, true))
    T.equal(next(g.garage.d.garages), nil, "he said no")
    w.yes = true row(MY, "Buy Belville House Driveway: ").fn()
    T.truthy(g.garage.d.garages.belville)
    T.equal(row(MY, B, "Your places").value, "1 of 2 (1 free)")
    T.equal(row(MY, B, "Property").value, name) T.equal(row(MY, B, "Location").value, "Vice Beach")
    no(row(MY, B, "Level"), "a driveway has no level")
    T.truthy(row(MY, B, "Register Vehicle"))
    row(MY, B, "Locate Garage").fn() T.equal(w.gps, B)
    row(MY, B, "Rename Garage", "The Vault").fn()
    T.equal(names.belville, "The Vault") T.truthy(row(MY, "The Vault")) no(row(MY, B))
    row(MY, "The Vault", "Rename Garage", "Original name").fn() T.truthy(row(MY, B))
    no(row(name, "Move its cars")) no(row(name, "Before a sale"))
    g.park("belville", 1) g.run(1)
    T.truthy(row(MY, B, "Place 1: ")) T.equal(row(MY, B, "Place 1: ").detail, "On its place")
    no(row(MY, B, "Register Vehicle"), "no free place")
    no(row(MY, B, "Place 1: ", "Paint"), "only with its station")
    T.truthy(row(MY, B, "Place 1: ", "Transfer", "Nowhere else"))
    T.equal(row(name, "Before a sale").value, "1 car kept here. Your other garages have no room for it")
    row(MY, B, "Purchase Upgrade", "Paint Station: 20 000 $").fn()
    T.truthy(row(MY, B, "Purchase Upgrade", "Paint Station").value:find("Yours", 1, true))
    no(row(MY, B, "Purchase Upgrade", "Private Workshop Bay"), "a driveway has no bay of its own")
    T.truthy(row(MY, B, "Purchase Upgrade", "One more place: 5 000 $"))
    local was = only(g).slots[g.w.P1]
    row(MY, B, "Place 1: ", "Paint", "Main color", "Red").fn()
    T.truthy(only(g).slots[g.w.P1] ~= was)
    row(MY, B, "Place 1: ", "Paint", "Put it back").fn()
    T.equal(only(g).slots[g.w.P1], was)
    no(row(MY, B, "Place 1: ", "Rims"), "only with its station")
    row(MY, B, "Purchase Upgrade", "Customization: 30 000 $").fn()
    row(MY, B, "Place 1: ", "Rims", "Rim 2").fn()
    T.equal(only(g).slots[0x5FBD8E4D], 0x98B83C7D)
    g.run(1)
    local paid = g.money
    row(MY, B, "Place 1: ", "Rims", "Keep it").fn()
    T.truthy(w.asked:find("1 500 $", 1, true))
    T.equal(w.said, "The car has its new look.") T.equal(g.money, paid - 1500)
    row(MY, B, "Place 1: ", "Rims", "Rim color", "Red").fn()
    T.truthy(only(g).slots[0x5DEA4CAC] ~= 0x12800001)
    row(MY, B, "Place 1: ", "Rims", "Put it back").fn()
    T.equal(only(g).slots[0x5DEA4CAC], 0x12800001) T.equal(g.money, paid - 1500)
    -- With the workshop: nothing is paid on the page, the work waits at the car.
    use_shop = true
    no(row(MY, B, "Place 1: ", "Repair"), "only with its station")
    row(MY, B, "Purchase Upgrade", "Repair Station: 12 500 $").fn()
    T.equal(row(MY, B, "Place 1: ", "Repair", "Engine").value, "980 $", "the page of the workshop")
    w.reading = true T.truthy(row(MY, B, "Place 1: ", "Paint", "Main color", "Paint").value:find("Reading the colors", 1, true)) w.reading = nil
    paid = g.money
    row(MY, B, "Place 1: ", "Paint", "Keep it").fn() T.equal(w.started, nil) T.equal(w.said, "Pick a color or rims first.")
    row(MY, B, "Place 1: ", "Paint", "Main color", "Red").fn() g.run(1)
    w.no = "insufficient" row(MY, B, "Place 1: ", "Paint", "Keep it").fn() T.equal(w.said, "shop: insufficient")
    w.no = nil row(MY, B, "Place 1: ", "Paint", "Keep it").fn()
    T.truthy(w.started) T.equal(w.said, "Close this and press E at the car.") T.equal(g.money, paid, "nothing paid on the page")
    row(MY, B, "Place 1: ", "Paint", "Put it back").fn()
    local function sell() for _, k in ipairs(row(name).menu.rows) do if k.label:sub(1, 8) == "Sell for" then k.fn() end end end
    -- With a car in it the reason comes first: the question was asked, and refused after his Yes (seen in game on 30 Dec 2026).
    w.asked = nil
    sell()
    T.equal(w.asked, nil)
    T.truthy(w.said:find("still holds a car", 1, true))
    row(MY, B, "Place 1: ", "Let it go").fn()
    sell()
    T.truthy(w.asked:find("The garage goes with the home", 1, true))
    g.run(3)
    no(g.core:owns(g.suburban))
    no(row(MY, "Buy Belville"))
    Menu.lazy = lazy
end)

T.test("a handle noted before the game was closed may be anybody's car now: never removed", function()
    local g = game() g.start()
    own(g)
    g.park("belville", 1) g.start() g.run(12)       -- made here: the note says that it may be removed
    local mine = only(g)
    local kept = table.clone(g.notes)
    g.blocks[G.SAVE_NAME] = nil                     -- the save loaded next knows no car
    for _, other in ipairs({ { FOREIGN, mine.plate }, { SEDAN, "OTHER 1" } }) do
        g.w = nil g.notes = table.clone(kept)
        g.start()
        local c = g.w.spawn(other[1], S.belville.x + 20, S.belville.y, 13, 0)
        c.plate = other[2]
        g.w.cars[c.handle] = nil c.handle = mine.handle g.w.cars[mine.handle] = c      -- the same number, another car
        g.notes = table.clone(kept)
        g.start(true) g.run(3)
        T.equal(only(g), c)
    end
end)

T.test("the game puts a plate of its own over the one of a car made again: the plate of the record comes back", function()
    local g = game() g.start()
    own(g)
    local text = g.park("belville", 1).plate
    g.start() g.run(12)
    T.equal(only(g).plate, text)
    g.run(20)
    T.equal(only(g).plate, text)
end)

T.test("the game parks the same car again where he took it, plate and all: it is not taken for his", function()
    for _, away in ipairs({ 10, 0 }) do             -- in the street, then on the very place
        local g = game() g.start()
        own(g)
        local mine = g.park("belville", 1)
        mine.slots[g.w.P1] = 0x11000001 for i = 0, 9 do mine.slots[g.w.BODY + i] = nil end
        g.w.get_in(mine) g.garage:park(mine.handle, "belville") g.w.get_out()
        local text, spot = mine.plate, S.belville.spots[1]
        g.start() g.w.cars = {}
        local twin = g.w.spawn(SEDAN, spot.x + away, spot.y, 13, 0)
        twin.plate = text
        g.garage:let_go(99) g.run(12)
        no(twin.mission, "the car of the street stays the game's")
        T.equal(g.w.count(), away == 0 and 1 or 2)  -- the place is taken: his waits
    end
end)

T.test("he leaves his car in the street, goes far away and comes back: the game puts it back, and there is one car, not two", function()
    -- Seen in game on 28 Dec 2026: two red cars. 170: it is back before he is near ; 40: only after another one was made.
    for _, at in ipairs({ 170, 40 }) do
        local g = game() g.start()
        own(g)
        g.w.keeps = at
        local mine, spot = g.park("belville", 1), S.belville.spots[1]
        local uid, text = g.garage:uid_of(mine.handle), mine.plate
        g.w.get_in(mine) g.w.drive(spot.x + 45, spot.y) g.run(1) g.w.get_out() g.run(3)
        T.equal(g.garage:car(uid).at, "o")
        for _ = 1, 2 do
            g.w.player.x = spot.x + 3000 g.run(4)
            T.equal(g.w.count(), 0)
            g.w.player.x = spot.x - 5 g.run(15)
            g.w.player.x = spot.x + 20 g.run(8)
            T.equal(g.w.like(SEDAN, text), 1)
            T.equal(g.garage:car(uid).at, "o")
            T.equal(g.garage:uid_of(only(g).handle), uid)
        end
        -- He drives it home: it is parked again, still one.
        local c = only(g)
        g.w.get_in(c) g.w.drive(spot.x, spot.y, nil, spot.h) g.run(1)
        T.truthy(g.garage:park(c.handle, "belville"))
        g.w.get_out() g.w.player.x = spot.x + 3000 g.run(4) g.w.player.x = spot.x - 5 g.run(15)
        T.equal(g.w.like(SEDAN, text), 1)
        T.equal(g.garage:car(uid).at, "i")
    end
end)

T.test("the one the game puts back is not taken from who sits in it, and the car he drives stays", function()
    local g = game() g.start()
    own(g)
    g.w.keeps = 30
    local mine, spot = g.park("belville", 1), S.belville.spots[1]
    local text = mine.plate
    g.w.get_in(mine) g.w.drive(spot.x + 60, spot.y) g.run(1) g.w.get_out() g.run(3)
    g.w.player.x = spot.x + 3000 g.run(4) g.w.player.x = spot.x - 5 g.run(12)
    local made = only(g)
    g.w.get_in(made) g.w.drive(spot.x + 45, spot.y) g.run(6)   -- he drives the new one up to the old one
    T.equal(g.w.like(SEDAN, text), 1)
    T.equal(only(g).handle, made.handle)
end)

T.test("his own car, unknown to the save that is loaded: left in the street, and no longer held", function()
    local g = game() g.start()
    own(g)
    local before = g.snapshot()
    local c = g.park("belville", 1) g.run(1)
    T.equal(c.mission, true)
    g.load(before) g.run(3)
    T.equal(only(g), c)
    T.equal(c.mission, false)
end)

T.test("the searches give back what they take from the reserve of the game", function()
    local g = game() g.start()
    own(g)
    g.park("belville", 1) g.start() g.run(12)
    g.go(5000, 5000) g.run(5) g.go(S.belville.x, S.belville.y) g.run(12)
    T.equal(g.w.count(), 1)
    T.equal(g.w.places, 256)
    T.equal(next(g.w.sets), nil)
end)

T.test("the reserve was emptied by somebody else: a search that finds nothing is not a free place", function()
    for _, left in ipairs({ 0, 1, 2 }) do                   -- 1 or 2 left: he is listed himself, the cars only in part
        local g = game() g.start()
        own(g)
        g.park("belville", 1) g.run(1)
        g.w = nil g.unloaded = true
        g.start()
        local s = S.belville.spots[1]
        for i = 1, 3 do g.w.spawn(SEDAN, s.x + 7, s.y + i, 12.8, 0) end
        g.w.spawn(SEDAN, s.x + 0.5, s.y, 12.8, 0)           -- on the place, the last one listed
        g.w.places, g.unloaded = left, false
        g.run(12)
        T.equal(g.w.count(), 4, "nothing made on it, with " .. left .. " left")
        T.equal(#g.garage.d.cars, 1, "and the record waits")
    end
end)

T.test("a car of the street that was locked is open to him once it is in his garage", function()
    local g = game() g.start()
    own(g)
    local c = g.bring("belville", 1) c.locks, c.keyed = 2, true
    g.run(0.1, true)
    T.equal(#g.garage.d.cars, 1)
    T.equal(c.locks, 1) T.equal(c.keyed, false)
    c.stolen = true
    g.run(3)                                        -- he sits in it: his own car is not a stolen one
    T.equal(c.stolen, false)
end)
