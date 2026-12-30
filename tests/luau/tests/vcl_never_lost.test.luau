-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- A car he kept is there exactly once: in the record, with one body in the town at most ; a page can always reach it ; it costs nothing to have
-- it back. Each test is one way that was tried to lose it, or to have it twice.
local T = require("vise_test")
local L = require("vcl_parking_world")
local Play = require("vcl_garage_game")
local W = require("vcl_safe_world")
local GROUND = W.GROUND

local function away(s) s.away() s.turn(4) end
-- The page of the garages, as a list of rows: { kind, title, fn or page }.
local function pages(s)
    local told = {}
    local UI = { info = function(t, x) return { kind = "info", title = t, text = x } end, action = function(t, fn) return { kind = "action", title = t, fn = fn } end,
        submenu = function(t, page) return { kind = "menu", title = t, page = page } end, notify = function(x) told[#told + 1] = x end, confirm = function(_, _, fn) fn(true) end }
    local c = { UI = UI, tag = function(row) return row end, lazy = function(_, _, fill) return fill end, money = tostring, balance = function() return s.g.money end, done = function(x) told[#told + 1] = x end }
    return function() return require("vcl_garage_pages").rows(c, s.g.garage) end, told
end
local function row(rows, title)
    for _, r in ipairs(rows) do if string.find(r.title, title, 1, true) then return r end end
    return nil
end

T.test("the building of his car is gone: a page lists it, and it goes to a free place of his", function()
    local s = W.new({ own = { "suburban", "villa" } })
    local uid = s.kept()
    s.lift_up() away(s)
    s.no_site = function(q) return q == s.homes[1] or q == s.homes[2] end
    s.w.parking.sites = {} s.w.parking:changed() s.turn(2)
    T.equal(s.g.garage:place("pk_ocean"), nil)
    local open, told = pages(s)
    local r = row(open(), "Cars without a place")
    T.truthy(r ~= nil and r.badge == "1", "a row for it")
    local money = s.g.money
    row(r.page(), "Bring my cars back").fn()
    T.equal(told[#told], "Your car has a place again.")
    T.truthy(s.g.garage:car(uid).place == "pk_bay" and s.g.money == money, "at the other one, for nothing")
    T.equal(row(open(), "Cars without a place"), nil)
end)
T.test("no garage of his has a free place: it is brought beside him, in the street, once", function()
    local s = W.new()
    local uid, c = s.kept()
    local was = Play.copy(c)
    s.lift_up() away(s)
    s.no_site = function() return true end
    s.w.parking.sites = {} s.w.parking:changed() s.turn(2)
    local open, told = pages(s)
    local r = row(open(), "Cars without a place")
    row(r.page(), "Bring my cars back").fn()
    T.truthy(told[#told]:find("None of your garages has a free place", 1, true), told[#told])
    row(row(r.page(), was.plate).page(), "Bring it here").fn()
    T.equal(told[#told], "Your car is coming, beside you.")
    s.turn(8)
    local new = s.g.w.cars[s.g.garage.live[uid].e]
    T.truthy(new and s.count() == 1 and not new.hidden and not new.frozen and new.z > GROUND - 1, "there: " .. s.logs())
    T.truthy(Play.same(was, new), "the same car")
    T.equal(s.g.garage:car(uid).at, "o")
    row(row(r.page(), was.plate).page(), "Bring it here").fn()
    T.equal(told[#told], "This car is in a street already. Drive it to a garage of yours.")
    s.turn(6)
    T.equal(s.count(), 1)
    -- The building is told of again: he drives it in, on a place, and it is one record still.
    s.no_site = nil s.w.parking.sites = {} s.w.parking:changed() s.turn(1)
    local pk = s.drive_in(new)
    s.keep(new, assert(s.free(pk) or s.free(pk, "yours")))
    T.equal(#s.g.garage.d.cars, 1)
end)
T.test("a home sold while its car was being kept: refused, and nothing changes hands", function()
    local s = W.new()
    local c = s.spawn()
    local pk = s.drive_in(c)
    s.onto(c, s.free(pk))
    s.g.core.job = { kind = "sell", id = "x", step = "none" }
    local ok, why = s.g.garage:park(c.handle, pk.id)
    T.truthy(ok == false and why == "wait" and #s.g.garage.d.cars == 0, tostring(why))
    s.g.core.job = nil
    T.truthy(s.g.garage:park(c.handle, pk.id))
end)
T.test("his car driven into the garage of another building and left there: back on its own place, and he is told", function()
    local s = W.new({ own = { "suburban", "villa" } })
    local uid, c = s.kept()
    s.sit(c) s.turn(0.2)
    T.truthy(s.drive_out(), "out: " .. s.logs())
    s.drive_in(c, s.bay)
    s.rise() s.turn(0.3)
    T.truthy(s.lift_up(), "up")
    s.turn(4)
    T.truthy(s.count() == 0 and s.g.garage:car(uid).at == "i" and s.g.garage:car(uid).place == "pk_ocean", s.logs())
    T.truthy((s.g.said[#s.g.said] or ""):find("went back to its place", 1, true), tostring(s.g.said[#s.g.said]))
end)
T.test("the game never answers for a car: asked again, and the late one is no second car", function()
    local s = W.new()
    local uid = s.kept()
    s.lift_up() away(s)
    local make = s.g.w.F["VISE::_CREATE_VEHICLE_TRACKED"]
    s.g.w.F["VISE::_CREATE_VEHICLE_TRACKED"] = function(...)
        local id = make(...)
        if id == 1 then s.g.w.queue[#s.g.w.queue][1] = 2400 end      -- (two minutes late)
        return id
    end
    s.drive_in(s.spawn()) s.rise()
    s.turn(90)
    local l = s.g.garage.live[uid]
    T.truthy(l and l.e and not l.step, "it came: " .. s.logs())
    s.turn(45)
    T.truthy(#s.g.w.queue == 0 and s.bodies(uid) == 1 and s.count() == 2, "his, and the one he came with: " .. s.count())
end)
T.test("the parts cannot be read once it is made: none of them is forgotten when he parks it again", function()
    local s = W.new()
    local uid, c = s.kept()
    c.slots[s.g.w.WHEEL] = 0x20000004
    s.sit(c) s.turn(0.1)
    T.truthy(s.g.garage:park(c.handle, "pk_ocean"))
    s.rise()
    local items = #s.g.garage.unpack(s.g.garage:car(uid).items)
    s.lift_up() away(s)
    local compare = s.g.garage.port.compare
    s.g.garage.port.compare = function(...) local l = s.g.garage.live[uid] if l and l.step == "check" then return nil end return compare(...) end
    s.drive_in(s.spawn()) s.rise()
    s.turn(20)
    s.g.garage.port.compare = compare
    local l = s.g.garage.live[uid]
    T.truthy(l and l.e and not l.step and l.lack and #l.lack == items, "remembered: " .. tostring(l and l.lack and #l.lack))
end)
T.test("one record that goes wrong does not stop the others", function()
    local s = W.new({ own = { "suburban", "starter" } })
    local a, _, pk = s.kept()
    local c = s.spawn()
    s.lift_up() away(s)
    s.drive_in(c)
    local b = s.keep(c, s.free(pk))
    s.rise() s.turn(0.3)
    s.lift_up() away(s)
    local pack = s.g.garage.spot
    s.g.garage.spot = function(self, k) if k.uid == a then error("a bad record") end return pack(self, k) end
    s.w.me = { x = pk.frame.x, y = pk.frame.y, z = pk.frame.z + 1, h = 0 }
    s.at(s.ocean.access.x + 3, s.ocean.access.y)
    s.drive_in(s.spawn()) s.rise()
    s.turn(8)
    s.g.garage.spot = pack
    T.truthy(s.g.garage.live[b] and s.g.garage.live[b].e and not s.g.garage.live[b].step, "the other one is there: " .. s.logs())
    s.turn(8)
    T.truthy(s.g.garage.live[a] and s.g.garage.live[a].e, "and this one once it can be")
end)
T.test("a save made at the wheel of his car: the game gives him the car again, and there is no second one", function()
    local s = W.new()
    local uid, c, pk = s.kept()
    s.sit(c) s.turn(0.2)
    T.truthy(s.drive_out(), "out")
    s.turn(2)
    local save = s.save()
    s.rise() away(s)
    local new = s.load(save, { car = true })                -- (an ordinary car for the game: no script holds it)
    new.mission = false
    s.turn(12)
    T.equal(s.g.garage:uid_of(new.handle), uid)
    T.equal(s.g.garage:car(uid).at, "o")
    T.equal(s.count(), 1)
    s.drive_in(new)
    s.turn(6)
    T.truthy(s.count() == 1 and pk ~= nil, "one car: " .. s.count())
end)
T.test("his car was left at the entrance, the game puts it back as he goes down: not a second one below", function()
    local s = W.new({ keeps = 150 })
    local uid, c, pk = s.kept()
    s.sit(c) s.turn(0.2)
    T.truthy(s.drive_out(), "out")
    s.rise() s.turn(0.5)
    c.x, c.y = s.ocean.access.x + 9, s.ocean.access.y
    s.away() s.turn(3)
    T.equal(s.count(), 0)
    local other = s.spawn()
    s.at(s.ocean.access.x, s.ocean.access.y - 8)
    s.g.garage.roam = s.g.garage.clock + 5                  -- (it had looked round him just before)
    s.sit(other) s.turn(1) s.key()
    T.truthy(s.turn(20, function() return s.w.parking.inside ~= nil and s.settled() end), "in")
    s.turn(12)
    T.equal(s.bodies(uid), 1)
    T.truthy(s.g.garage:car(uid).at == "o" and pk ~= nil, "it is up there")
end)
T.test("two records alike, one of them in use: the car found is that of the other, not a double", function()
    local s = W.new({ own = { "suburban", "starter" } })
    local a, _, pk = s.kept()
    s.lift_up() away(s)
    local two = s.spawn()
    s.drive_in(two)
    local b = s.keep(two, s.free(pk))
    s.rise() s.turn(0.3) s.lift_up() away(s)
    local A, B = s.g.garage:car(a), s.g.garage:car(b)
    B.items, B.plate, B.ptype = A.items, A.plate, A.ptype
    -- The first is out with him ; the other one is put back by the game, some way off.
    local x, y = s.w.me.x, s.w.me.y
    local function body(dx)
        local c = s.g.w.spawn(A.model, x + dx, y, GROUND + 0.5, 0, { mission = true })
        c.slots, c.plate = {}, A.plate
        for _, i in ipairs(s.g.garage.unpack(A.items)) do c.slots[s.g.w.slot_of[i]] = i end
        return c
    end
    local one = body(5)
    s.g.garage.live[a], A.at = { e = one.handle, made = false }, "o"
    local other = body(25)
    s.turn(6)
    T.truthy(s.g.w.cars[other.handle] ~= nil, "it is not taken away: " .. s.logs())
    T.equal(s.g.garage:uid_of(other.handle), b)
end)
T.test("two wide parkings whose entrances face each other: their levels never touch", function()
    -- (the plans of the mod do not reach that far ; one drawn in the Studio may be 60 m by 60)
    local Shell, seen = require("vcl_shell"), 0
    local big = table.clone(require("vcl_parking_plan").get("hotel20"))
    big.w, big.d = 60, 58
    do
        for k = 0, 7 do
            local s = W.new({ own = { "suburban", "villa" }, bay = 63, turn = { k * math.pi / 4, k * math.pi / 4 + math.pi } })
            s.w.parking.o.plan_of = function() return big end
            s.w.parking:changed() s.turn(0.5)
            local a, b = nil, nil
            for _, pk in ipairs(s.w.parking.mine) do if pk.key == "ocean" then a = pk else b = pk end end
            T.truthy(a and b, "both")
            for i = -4, 4 do for j = 0, 8 do
                local x, y = Shell.world(Shell.axes(a.frame), i / 8 * a.plan.w, j / 8 * a.plan.d, 0)
                if Shell.inside(b.frame, b.plan.w, b.plan.d, x, y, b.frame.z + 1, 1) then
                    seen = seen + 1
                    T.truthy(math.abs(a.frame.z - b.frame.z) >= 7.9, k .. ": one inside the other")
                end
            end end
        end
    end
    T.truthy(seen > 0, "they are over each other")
end)
T.test("water everywhere under the building: no car goes in, he does ; the car kept there can move", function()
    local s = W.new({ own = { "suburban", "villa" } })
    local uid = s.kept()
    s.lift_up() away(s)
    s.w.port.water = function() return 0 end                -- (now the game tells of the water: everywhere)
    for _, pk in ipairs(s.w.parking.list) do pk.dry = nil end
    local c = s.spawn()
    c.x = c.x + 30
    s.sit(c) s.turn(0.3)
    c.x = s.ocean.access.x
    s.turn(4)
    T.equal(s.w.hint, "There is water under this building. No car can go in, only you on foot.")
    s.key() s.turn(4)
    T.truthy(s.settled() and s.w.parking.inside == nil and c.z > GROUND - 1, "his car stays in the street")
    T.equal(select(2, s.g.garage:status(uid)), "There is water under this parking. Move it to another garage.")
    T.truthy(s.g.garage:transfer(uid, "pk_bay"))
    s.w.port.water = function() return nil end
    s.rise() s.away() s.turn(3)
    c.x, c.y = s.ocean.access.x, s.ocean.access.y
    s.drive_in(c)                                           -- (looked at again once he was far)
end)
T.test("a car with a trailer stays in the street", function()
    local s = W.new()
    local c = s.spawn()
    c.trailer = true
    s.sit(c) s.turn(3)
    T.equal(s.w.hint, "Leave the trailer in the street first.")
    s.key() s.turn(3)
    T.truthy(s.settled() and s.w.parking.inside == nil)
    c.trailer = false
    s.turn(0.3)
    T.equal(s.w.hint, "E   Drive in")
end)
