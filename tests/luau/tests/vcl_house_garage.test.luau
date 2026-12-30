-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The garage of a house: by its own garage door, on foot and at the wheel, without a lift ; its door inside ; the home and the garage.
local T = require("vise_test")
local L = require("vcl_parking_world")
local House = require("vcl_house_garage")
local Data = require("vcl_parking_plan_data")
local Lobby = require("vcl_lobby")
local Sites = require("vcl_parking_sites")
local Listings = require("vcl_listings")
local Buildings = require("vcl_buildings")
local Methods = require("vcl_methods")
local Parking = require("vcl_parking")
local Plan = require("vcl_parking_plan")
local Remote = require("vcl_remote")
local Shell = require("vcl_shell")
local Entry = require("vcl_entry")

local GROUND = { villa = 3.87, suburban = 12.28 }
local function run(w, seconds, stop)
    for k = 1, math.floor(seconds / 0.05 + 0.5) do
        if k % 2 == 0 then T.wait(1) end
        w.tick(0.05)
        if stop and stop() then return true end
    end
    return stop == nil
end
local function press(w) w.press = true w.tick(0.05) end
local function tail(w) return table.concat(w.logs, " ; ", math.max(1, #w.logs - 6)) .. " | " .. table.concat(w.notes, " ; ") .. " | " .. tostring(w.parking.said) end
local function far(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
-- The house for sale, at its address, with the plan the mod gives it.
local function world(id, opts)
    opts = opts or {}
    local l = Listings.get(id)
    local at, list = Methods.spot(Buildings.get(l.site), l.door), {}
    assert(Remote.create(list, { x = at.x, y = at.y, z = at.z, heading = at.heading }, { w = l.w, d = l.d, name = l.name, sale = Listings.sale(l), site = l.site, door = l.door, finish = opts.finish }))
    local w = L.world({ plans = Plan, data = require("vcl_parking_plan_data"), homes = list, owns = function() return opts.sold ~= true end, garage = opts.garage, load = opts.load,
        site_of = function(h) return Sites.of(h) end, ground = GROUND[id], delay = opts.delay or 0.02 })
    w.name, w.me.z = l.name, GROUND[id] + 1
    w.site = House.site(Sites.of(id))
    local d = w.site.house
    -- metres before the garage door, looking at it (turn: another way)
    function w.before(m, turn, aside)
        w.me = { x = d.x + math.sin(d.h) * m + math.cos(d.h) * (aside or 0), y = d.y - math.cos(d.h) * m + math.sin(d.h) * (aside or 0), z = GROUND[id] + 1, h = d.h + (turn or 0) }
    end
    return w
end
local function inside(w) return run(w, 20, function() return w.parking.inside ~= nil and w.parking.trip == nil end) end
local function street(w) return run(w, 12, function() return w.parking.inside == nil and w.parking.trip == nil and w.remote.inside == nil end) end
local function home(w) return run(w, 30, function() return w.remote.inside == w.home and w.remote.job == nil and w.parking.trip == nil end) end
local function on_foot(w)
    w.before(2.5)
    run(w, 0.3)
    T.equal(w.hint, "E   Enter the garage")
    press(w)
    T.truthy(inside(w), "in: " .. tail(w))
end
local function at_inner(w)
    local s = w.parking.inside.door.stand
    w.me = { x = s[1], y = s[2], z = s[3], h = s[4] + math.pi }
    w.tick(0.05)
end
local function out_by(w, part)
    at_inner(w)
    T.equal(w.hint, "E   Leave the garage")
    press(w)
    T.equal(w.asked and w.asked.title, "GARAGE DOOR")
    T.truthy(L.pick(w, part), part)
end
local function at_front(w)
    local h = w.list[1]
    local x, y = Shell.world(Shell.axes(Remote.shell_frame(h)), 0, 0.6, 0)
    w.me = { x = x, y = y, z = Remote.floor(h) + 1, h = h.heading + math.pi }
    T.truthy(run(w, 6, function() return w.rhint ~= nil end), "the way out: " .. tail(w))
    press(w)
end
local function no_lift(w)
    for _, s in ipairs(w.sounds) do T.truthy(not string.find(s, "lift", 1, true), "no sound of a lift: " .. s) end
    for id in pairs(w.parking.build.shells) do T.truthy(not string.find(id, ".", 1, true), "no cabin, no lobby: " .. id) end
    for _, t in ipairs(w.notes) do T.truthy(not string.find(string.lower(t), "lift", 1, true) and not string.find(string.lower(t), "parking", 1, true), t) end
end

T.test("which homes: those whose place in the map is their own garage, and no other", function()
    local found = {}
    for _, s in ipairs(Sites.list()) do if House.is(s) then found[#found + 1] = s.homes[1] end end
    table.sort(found)
    T.equal(table.concat(found, " "), "suburban villa")
    for _, bad in ipairs({ {}, { native = { kind = "carpark", x = 1, y = 1, z = 1, h = 0 } }, { native = { kind = "garage", x = 1, y = 1, z = 1 } } }) do T.truthy(not House.is(bad)) end
    T.truthy(not House.is(nil) and House.is({ native = { kind = "garage", x = 1, y = 1, z = 1, h = 0 } }), "any home flagged so")
end)

T.test("the entrance is the garage door: the car 4.5 m before it, out by the same place, the old places kept for later", function()
    for id, door in pairs({ villa = { -7161.93, 452.33, 3.80, 0.920 }, suburban = { -1206.33, 2966.61, 12.66, -0.618 } }) do
        local was, s = Sites.of(id), House.site(Sites.of(id))
        local d = s.house
        T.truthy(d.x == door[1] and d.y == door[2] and d.z == door[3] and math.abs(d.h - door[4]) < 1e-9, id)
        T.truthy(math.abs(far(s.access, d) - 4.5) < 1e-6 and math.abs(s.access.h - d.h) < 1e-9, "facing it")
        -- (straight ahead of the car, 4.5 m, is the door)
        T.truthy(math.abs(s.access.x - math.sin(d.h) * 4.5 - d.x) < 1e-6 and math.abs(s.access.y + math.cos(d.h) * 4.5 - d.y) < 1e-6, id)
        T.truthy(s.out.x == s.access.x and math.abs(math.abs(s.out.h - s.access.h) - math.pi) < 1e-6, "its nose to the street")
        T.truthy(math.abs(s.access.z - GROUND[id]) < 0.02, "on the driveway")
        T.truthy(far(s.foot, d) > 1 and far(s.foot, s.access) > 2.8, "on foot: between the door and a car")
        T.equal(#s.spare, #was.spare + 1)
        T.truthy(s.spare[1].x == was.access.x and s.lane.x == was.lane.x, "the street as before, second choice")
        T.equal(#House.site(s).spare, #s.spare, "done once")
    end
end)

T.test("the door inside stands against its wall, where the gesture wants its leaf, and its place is free", function()
    for _, id in ipairs({ "single1", "double2", "triple3" }) do
        local plan, frame = Plan.get(id), { x = 100, y = 50, z = -64, heading = 0.6 }
        local pk = { plan = plan, site = { house = {} } }
        House.make(pk, frame)
        local d, leaf = pk.door, nil
        for _, p in ipairs(Plan.pieces(plan, frame, { cabin = false, door = true })) do if p.model == Shell.DOOR.leaf then leaf = p end end
        T.truthy(leaf and far(leaf, d.leaf) < 0.01 and math.abs(Entry.delta(leaf.heading, d.leaf.h)) < 1e-6, id .. ": the leaf drawn is the leaf that turns")
        local a, t = Shell.room(Shell.axes(frame), d.stand[1], d.stand[2], d.stand[3])
        T.truthy(math.abs(a) < plan.w / 2 - 0.5 and t > 0.5 and t < plan.d - 0.5, id .. ": he stands in the room")
        for _, b in ipairs(Plan.spots(plan, frame)) do
            local bx, by = Shell.room(Shell.axes({ x = b.x, y = b.y, z = b.z, heading = b.h }), d.stand[1], d.stand[2], d.stand[3])
            T.truthy(math.abs(bx) > b.w / 2 or math.abs(by) > b.l / 2, id .. ": not on place " .. b.n)
        end
    end
end)

for _, id in ipairs({ "villa", "suburban" }) do
    T.test(id .. ": on foot by the garage door, then out to the street, without a lift", function()
        local w = world(id)
        run(w, 0.2)
        local old = Sites.of(id).foot
        w.me = { x = old.x, y = old.y, z = old.z + 1, h = old.h }
        run(w, 0.5)
        T.truthy(not string.find(w.hint or "", "lift", 1, true) and not string.find(w.hint or "", "garage", 1, true), "nothing at the old place: " .. tostring(w.hint))
        for _, bad in ipairs({ { 5.5 }, { 2.5, math.pi }, { 2.5, 0, 3 } }) do
            w.before(bad[1], bad[2], bad[3])
            run(w, 0.2)
            T.equal(w.hint, nil, "too far, his back to it, or beside it")
        end
        on_foot(w)
        local pk = w.parking.inside
        T.truthy(pk.standing and w.parking.at == "level" and far(w.me, { x = pk.door.stand[1], y = pk.door.stand[2] }) < 0.05, "before the door inside")
        T.truthy(w.longest < 2, "a short dark: " .. w.longest)
        local n = #w.sounds
        T.equal(tostring(w.sounds[n - 1]) .. " " .. tostring(w.sounds[n]), "door-handle door-close", "the door is heard")
        out_by(w, "Street")
        T.truthy(street(w), "out: " .. tail(w))
        T.truthy(far(w.me, w.site.house) < 2 and math.abs(w.me.h - w.site.foot.h) < 1e-6, "before the garage door, facing the street")
        T.truthy(run(w, 8, function() return next(w.parking.build.shells) == nil end), "the garage goes")
        no_lift(w)
        T.truthy(not w.fell and not w.both and w.longest < 2, "safely: fell " .. tostring(w.fell) .. ", both " .. tostring(w.both) .. ", dark " .. w.longest)
    end)

    T.test(id .. ": from the garage home, and from the front door to the garage or the street", function()
        local w = world(id)
        run(w, 0.2)
        on_foot(w)
        at_inner(w)
        press(w)
        T.equal(L.read(w), "Home (" .. w.name .. ") / Street")
        T.truthy(L.pick(w, "Home"))
        T.truthy(home(w), "home: " .. tail(w))
        T.truthy(run(w, 8, function() return next(w.parking.build.shells) == nil end), "the garage goes")
        at_front(w)
        T.equal(w.asked and w.asked.title, "FRONT DOOR")
        T.equal(L.read(w), "Garage / Street")
        T.truthy(L.pick(w, "Garage"))
        T.truthy(inside(w) and w.remote.inside == nil, "in the garage: " .. tail(w))
        T.truthy(far(w.me, { x = w.parking.inside.door.stand[1], y = w.parking.inside.door.stand[2] }) < 0.05, "before the same door")
        out_by(w, "Home")
        T.truthy(home(w), "home again: " .. tail(w))
        at_front(w)
        T.truthy(L.pick(w, "Street"))
        T.truthy(street(w), "out: " .. tail(w))
        T.truthy(far(w.me, w.list[1]) < 1, "at the front door of the house")
        no_lift(w)
        T.truthy(not w.fell and not w.both and w.longest < 2, "safely: fell " .. tostring(w.fell) .. ", both " .. tostring(w.both) .. ", dark " .. w.longest)
        T.truthy(w.most <= 270, "objects: " .. w.most)
    end)

    T.test(id .. ": the car in by the door, out at the same place facing the street, or beside when that is taken", function()
        local w = world(id)
        local a = w.site.access
        local c = w.car(L.CAR, a.x, a.y, a.h)
        w.seat = L.CAR
        run(w, 0.2)
        T.equal(w.hint, "E   Drive in")
        press(w)
        T.truthy(inside(w), "in: " .. tail(w))
        T.truthy(c.z < -50 and w.seat == L.CAR, "with his car")
        local pk = w.parking.inside
        local function out()
            local gx, gy, _, gh = Plan.at(pk.plan, pk.frame, pk.plan.gate)
            c.x, c.y, c.h = gx - math.sin(gh) * 4, gy + math.cos(gh) * 4, gh + math.pi
            run(w, 0.2)
            T.equal(w.hint, "E   Drive out")
            press(w)
            T.truthy(street(w), "out: " .. tail(w))
        end
        out()
        T.truthy(far(c, a) < 0.1 and math.abs(Entry.delta(c.h, a.h + math.pi)) < 1e-6, "where he went in, its nose to the street")
        c.x, c.y, c.h = a.x, a.y, a.h
        run(w, 0.2)
        press(w)
        T.truthy(inside(w), "in again: " .. tail(w))
        w.car("neighbour", a.x, a.y, a.h)
        out()
        T.truthy(far(c, a) > 2.5 and far(c, a) < 60 and w.cars.neighbour.x == a.x, "beside the car that stands there: " .. far(c, a))
        no_lift(w)
        T.truthy(not w.both and c.z > 0, "in the street")
    end)
end

T.test("his car stays in the garage when he leaves by the door", function()
    local w = world("suburban")
    local a = w.site.access
    local c = w.car(L.CAR, a.x, a.y, a.h)
    w.seat = L.CAR
    run(w, 0.2)
    press(w)
    T.truthy(inside(w), "in: " .. tail(w))
    w.seat = nil
    out_by(w, "Street")
    T.truthy(street(w), "out: " .. tail(w))
    T.truthy(run(w, 25, function() return next(w.parking.build.shells) == nil end), "the garage goes")
    T.truthy(c.held and c.z < -50 and w.cars[L.CAR], "held where it is")
    local said = table.concat(w.notes, " ")
    T.truthy(string.find(said, "not kept here", 1, true), "and he was told: " .. said)
    on_foot(w)
    T.truthy(not c.held, "it stands on its floor again")
end)

T.test("a home of very many partitions: never with the garage ; by the street, where the other door opens by itself", function()
    local w = world("villa", { load = function() return 200 end })
    run(w, 0.2)
    on_foot(w)
    T.equal(w.parking.inside.both, false)
    out_by(w, "Home")
    T.truthy(run(w, 12, function() return w.parking.inside == nil and w.me.z > 0 end), "out: " .. tail(w))
    T.truthy(far(w.me, w.list[1]) < 0.1, "at his front door")
    T.truthy(home(w), "which opens: " .. tail(w))
    at_front(w)
    T.truthy(L.pick(w, "Garage"))
    T.truthy(run(w, 12, function() return w.remote.inside == nil end), "out: " .. tail(w))
    T.truthy(House.at(w.site.house, w.me.x, w.me.y, w.me.z, w.me.h), "before the garage door, looking at it")
    T.truthy(inside(w), "in: " .. tail(w))
    T.truthy(not w.both and not w.fell and w.longest < 2, "one at a time, no long dark")
    -- He may walk away from the front door meanwhile.
    out_by(w, "Home")
    T.truthy(run(w, 12, function() return w.parking.trip and w.parking.trip.way == "knock" end), "at the front door")
    w.me.x = w.me.x + 6
    T.truthy(run(w, 2, function() return w.parking.trip == nil end) and w.remote.job == nil, "and nothing takes him in")
end)

T.test("the two houses as they are sold: room and partitions beside the garage and all its equipment, the furniture takes what is left", function()
    for _, id in ipairs({ "villa", "suburban" }) do
        local p = Listings.packed(id, id)
        local n = 0
        local walls = require("vcl_project").walls(require("vcl_pack").open({ packed = 1, walls = p.walls, doors = p.doors }))
        for _, q in ipairs(walls) do n = n + #require("vcl_architect").expand(q) end
        T.wait(0.1)
        local w = world(id, { load = function() return n end, finish = require("vcl_finishes").clean(p.finish) })
        w.remote.o.walls = function() return walls end
        run(w, 0.2)
        on_foot(w)
        local pk = w.parking.inside
        T.equal(pk.both, true, tostring(L.logged(w, "HOUSE|")))
        out_by(w, "Home")
        T.truthy(run(w, 20, function() return w.remote:_whole(w.home) and w.parking.up == pk end), "both stand")
        local room, spare = #w.remote.shells[w.home].list, Lobby.spare(w.parking, w.home, n)
        T.truthy(room > 60, "a room with its finish: " .. room)
        T.equal(spare, math.max(0, Lobby.STORE - pk.pieces - room - n), id)
        T.truthy(pk.pieces + room + n + spare < 270, "under the store of the game")
        local all = #Plan.pieces(pk.plan, pk.frame, { cabin = false, door = true, kit = { repair = true, paint = true, custom = true } })
        T.truthy(all + room + n <= Lobby.STORE, id .. ", all the equipment bought: " .. all .. " + " .. room .. " + " .. n)
        -- (and his workshop bay is dressed with what is left)
        local kit = { repair = true, paint = true, custom = true, workshop = true }
        local dressed = require("vcl_workshop_fit").trim(Plan.pieces(pk.plan, pk.frame, { cabin = false, door = true, kit = kit }), Lobby.STORE - room - n, kit)
        T.truthy(#dressed >= all and #dressed + room + n <= Lobby.STORE, id .. ", with the workshop bay: " .. #dressed)
        T.truthy(home(w), "home: " .. tail(w))
        T.truthy(run(w, 8, function() return w.parking.up == nil end), "the garage goes")
        T.equal(Lobby.spare(w.parking, w.home, n), nil, "and all of his furniture comes")
    end
end)

T.test("the workshop bay of the villa, bought below: dressed at once, as far as the home beside it leaves room", function()
    local function play(load, own)
        local g = nil
        g = { d = { garages = {} }, place = function(_, id) return { id = id } end, _shop = function() return own.workshop and 4 or nil end, has = function() return false end,
            places = function() local t = {} for id in pairs(g.d.garages) do t[1] = { id = id, kit = own, bay = own.workshop and 4 or nil } end return t end }
        local w = world("villa", { load = function() return load end, garage = g })
        run(w, 0.2)
        on_foot(w)
        local pk = w.parking.inside
        g.d.garages[pk.id] = own
        run(w, 2)
        T.equal(pk.both, true, tostring(L.logged(w, "HOUSE|")))
        local before = #w.parking.build.shells[pk.id].objs
        own.workshop = true
        run(w, 4)
        local s, seen = w.parking.build.shells[pk.id], {}
        for _, ob in ipairs(s.objs) do if ob.it.station then seen[ob.it.station .. " " .. Data.KEY[ob.it.model]] = true end end
        T.truthy(w.parking.said == nil and #s.objs == #s.list and pk.pieces == #s.list and pk.pieces + pk.beside <= Lobby.STORE, tostring(w.parking.said) .. tail(w))
        return #s.objs - before, seen, pk, w
    end
    local more, seen, pk = play(0, {})
    T.equal(more, 12, "room for all of it")
    local bare, home = pk.pieces - 12, pk.beside
    more, seen = play(Lobby.STORE - bare - 6 - home, {})
    T.equal(more, 6, "room for six")
    T.truthy(seen["workshop chest"] and seen["workshop pegboard"] and seen["workshop tyres"] and seen["workshop bar_light"] and not seen["workshop tin_big"], "the small things are left out")
    more, seen, pk = play(Lobby.STORE - bare - 14 - 6 - home, { repair = true, paint = true, custom = true })
    T.truthy(more == 6 or more == 20, "beside the three stations: " .. more)
    T.truthy(seen["repair chest"] and not seen["workshop chest"] and not seen["workshop tyres"] and seen["workshop bar_light"], "not the same thing twice")
    T.truthy(pk.less.repair and pk.less.paint and pk.less.custom, "and nothing answers where nothing stands")
end)

T.test("a garage that does not come: he stays where he is and is told", function()
    local w = world("suburban")
    w.refuse = function(model) return string.find(model, "concretewall", 1, true) ~= nil end
    run(w, 0.2)
    w.before(2.5)
    run(w, 0.2)
    press(w)
    T.truthy(run(w, 40, function() return w.parking.trip == nil end), "given up")
    T.truthy(w.parking.inside == nil and #w.moves == 0 and (w.longest or 0) == 0, "not moved, no dark")
    T.truthy(string.find(table.concat(w.notes, " "), "The garage is still loading", 1, true), table.concat(w.notes, " "))
    -- He may also walk away.
    w.refuse = nil
    w.before(2.5)
    run(w, 3)
    w.refuse = function() return true end
    no_lift(w)
end)

T.test("the home does not come: he stays in the garage, and the street is always open", function()
    local w = world("suburban")
    run(w, 0.2)
    on_foot(w)
    w.refuse = function() return true end
    out_by(w, "Home")
    T.truthy(run(w, 40, function() return w.parking.trip == nil end), "given up")
    T.truthy(w.parking.inside and w.parking.inside.standing, "still in the garage: " .. tail(w))
    run(w, 3)
    out_by(w, "Street")
    T.truthy(street(w), "out: " .. tail(w))
    T.truthy(not w.fell, "safely")
end)

T.test("saved in the garage, the script stopped there, or its floor gone: the street before the garage door", function()
    local w = world("suburban")
    run(w, 0.2)
    on_foot(w)
    local at = { x = w.me.x, y = w.me.y, z = w.me.z, h = 0 }
    w.parking:release()
    T.truthy(far(w.me, w.site.foot) < 0.01 and w.me.z > 0, "the script stops")
    local v = world("suburban")
    v.me = at
    T.truthy(run(v, 6, function() return v.me.z > 0 and v.parking.trip == nil end), "loaded there: " .. tail(v))
    T.truthy(far(v.me, v.site.foot) < 0.01, "before the door")
    T.truthy(string.find(table.concat(v.notes, " "), "in front of the garage", 1, true), table.concat(v.notes, " "))
    local u = world("suburban")
    run(u, 0.2)
    on_foot(u)
    u.me.z = u.parking.inside.frame.z - 4
    u.tick(0.05)
    T.truthy(street(u) and u.me.z > 0 and far(u.me, u.site.foot) < 0.01, "fallen: " .. tail(u))
    T.truthy(string.find(table.concat(u.notes, " "), "The floor of the garage is missing", 1, true), table.concat(u.notes, " "))
end)

T.test("another save while the garage opens: nothing is left behind", function()
    local w = world("villa")
    run(w, 0.2)
    w.before(2.5)
    run(w, 0.1)
    press(w)
    w.parking:abandon()
    T.truthy(w.parking.trip == nil and w.parking.inside == nil and w.held == false and w.curtain == 0)
end)

T.test("a house that is not his has no garage to enter ; one let or locked is not entered from its garage", function()
    local w = world("suburban", { sold = true })
    run(w, 0.2)
    w.before(2.5)
    run(w, 0.3)
    T.equal(w.hint, nil)
    local v = world("suburban")
    run(v, 0.2)
    on_foot(v)
    v.rows[1].may, v.rows[1].note = false, "Let until Friday"
    run(v, 0.2)
    at_inner(v)
    press(v)
    T.equal(L.read(v), "Home (Let until Friday) - / Street")
end)

T.test("what is said of it: its name, its kind, its places ; no private lift can be sold there", function()
    local w = world("suburban")
    run(w, 0.2)
    local p = w.parking:parkings()[1]
    T.equal(p.name, "Belville House Garage")
    T.equal(p.kind, "private")
    T.equal(#p.spots, 2)
    T.truthy(not w.parking:has_lift(w.home), "no lift")
    T.equal(Parking.promise(Sites, Plan, "suburban"), "Private garage, 2 places, 1 included")
    local at = w.parking:where(p.id)
    T.truthy(at and far(at, w.site.house) < 4.6, "the waypoint is the garage door")
end)

T.test("a flat keeps its lift: nothing of the above", function()
    for _, id in ipairs({ "tower", "starter", "loft" }) do
        local s = Sites.of(id)
        local a = s.access
        T.truthy(House.site(s).house == nil and s.access == a and s.out == nil, id)
    end
end)

T.test("a listing tells the garage of a house first, then its driveway", function()
    local Page = require("vcl_garage_pages")
    local drive = { id = "d1", outdoor = true, kind = "driveway", homes = { "h1", "h2" }, total = 1, bays = 0, own = true }
    local under = { id = "p1", kind = "private", homes = { "h1" }, total = 4, bays = 1, included = 2 }
    local g = { places = function() return { drive, under } end }
    T.equal(Page.facts({}, g, "h1"), "Private garage, 3 places and a workshop bay, 2 included. And a driveway, yours")          -- (the bay is told: the page of the garage counts it too)
    T.equal(Page.facts({}, g, "h2"), "Driveway, in the open air, 1 place, yours")
    T.equal(Page.facts({}, g, "h3"), nil)
    drive.own = false
    T.equal(Page.facts({}, g, "h2"), "Driveway, in the open air, 1 place, sold separately")
end)

-- (finding 8 of the second reading of mission 10)
T.test("the water is seen late, from the home: he is told, he stays where he is, and nobody is moved into it", function()
    local w = world("villa")
    on_foot(w)
    at_inner(w)
    w.press = true
    run(w, 0.1)
    T.truthy(L.pick(w, "Home") or L.pick(w, w.name), "home")
    T.truthy(home(w), "in: " .. tail(w))
    w.port.water = function(x, y) return far({ x = x, y = y }, w.site.access) < 20 and 0 or nil end
    for _, pk in ipairs(w.parking.list) do pk.dry = nil end
    at_front(w)
    if w.asked then L.pick(w, "Garage") end
    run(w, 14)
    local pk = w.parking.mine[1]
    local f = pk.frame
    T.truthy(w.parking.trip == nil and w.curtain == 0 and not w.held, "it is over: " .. tail(w))
    T.truthy(w.parking.inside == nil or w.port.water(f.x, f.y) == nil, "not in the water: " .. tail(w))
end)
