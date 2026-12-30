-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- What the garages read in the memory of the game: each reading may stop the picture for up to 20 ms (vise.memory.read, the plate of a car).
local T = require("vise_test")
local G = require("vcl_garage")
local Play = require("vcl_garage_game")
local game, own, SEDAN = Play.game, Play.own, Play.SEDAN
local S = G.places_of()
local function no(v, text) T.truthy(not v, text) end

T.test("a car like his that is not his stands near for minutes: its plate and its parts are read less and less often", function()
    -- Seen in game on 28 Dec 2026: pictures of 33 to 70 ms, again and again, near such a car. One reading may take 20 ms.
    for _, away in ipairs({ 20, 0 }) do                     -- in the street, then on the very place
        local g = game() g.start()
        own(g)
        local mine, spot = g.park("belville", 1), S.belville.spots[1]
        local text = mine.plate
        g.start() g.w.cars = {}
        local twin = g.w.spawn(SEDAN, spot.x + away, spot.y, 13, 0, { mission = true })
        twin.plate = text
        for i = 0, 9 do twin.slots[g.w.BODY + i] = nil end
        g.garage:let_go(99)
        local reads, read = 0, g.w.vise.memory.read
        g.w.vise.memory.read = function(...) reads += 1 return read(...) end
        g.run(20)
        T.truthy(reads > 0, "it was looked at")
        reads = 0
        g.run(60)
        T.truthy(reads <= (away == 0 and 14 or 4), reads .. " readings in a minute")
        no(g.garage:uid_of(twin.handle), "it is not taken for his")
        -- It gets the parts of the record: it is his after all, and found.
        for i = 0, 9 do twin.slots[g.w.BODY + i] = 0x40000001 + i * 256 end
        g.run(32)
        T.truthy(g.garage:uid_of(twin.handle), "found, a little later")
        T.equal(g.w.like(SEDAN, text), 1)
        g.w.vise.memory.read = read
    end
end)

-- Seen in game on 29 Dec 2026 (VISE 1.2.0): pictures of 113 to 136 ms, one for each record of the same model as a car that stood there, and
-- one for each car made again: its parts, its plate read and its plate written in one tick.
local function counted(g)                                   -- what one tick reads and writes, at most
    local F, most = g.w.F, { get = 0, set = 0, both = 0, gets = 0 }
    local get, set, tick = F["VISE::_GET_VEHICLE_PLATE_TEXT"], F["VISE::_SET_VEHICLE_PLATE_TEXT"], g.w.tick
    local now = { get = 0, set = 0 }
    F["VISE::_GET_VEHICLE_PLATE_TEXT"] = function(...) now.get += 1 most.gets += 1 return get(...) end
    F["VISE::_SET_VEHICLE_PLATE_TEXT"] = function(...) now.set += 1 return set(...) end
    g.w.tick = function(...)
        most.both = math.max(most.both, now.get + now.set)
        now.get, now.set = 0, 0
        return tick(...)
    end
    return most
end
T.test("one plate is read or written in one tick, whatever stands there and whatever is made", function()
    local g = game() g.start()
    own(g)
    local mine = g.park("belville", 1)
    local text = mine.plate
    -- Four cars like his, with the parts of his: each one asks for its plate.
    g.start() g.w.cars = {}
    local most = counted(g)
    for i = 1, 4 do
        local c = g.w.spawn(SEDAN, S.belville.spots[1].x + 12 + i * 4, S.belville.spots[1].y, 13, 0, { mission = true })
        c.plate = "OTHER" .. i
    end
    g.run(30)                                               -- and his own is made on its place meanwhile
    T.equal(g.w.like(SEDAN, text), 1, "his is there, with its plate")
    T.truthy(most.gets >= 4 + 3, "they were looked at")
    T.equal(most.both, 1)
end)

-- Measured in game on 29 and 30 Dec 2026: pictures of 30 to 57 ms after a parking is there, nearly all of them the plate of a car made a
-- moment ago, read ten times for each one.
T.test("the plate of a car made again is read few times, and it is the right one whenever the game gives it another", function()
    for _, late in ipairs({ 0, 2, 4, 7, 12, 18 }) do        -- (0: only what the game does by itself, a moment after it is made)
        local g = game() g.start()
        own(g)
        local mine = g.park("belville", 1)
        local text = mine.plate
        g.start() g.w.cars = {}
        local most, car = counted(g), nil
        for _ = 1, 60 do
            g.run(0.5)
            for _, c in pairs(g.w.cars) do if g.garage:uid_of(c.handle) and g.garage.live[g.garage:uid_of(c.handle)].young then car = c end end
            if car then break end
        end
        T.truthy(car, "made again")
        local before = most.gets
        if late > 0 then
            g.run(late)
            car.plate = "GAME " .. late
            g.run(late < 7 and 4.5 or 23 - late)
            T.equal(car.plate, text, "put back, given another one after " .. late .. " s")
        end
        g.run(25)
        T.equal(car.plate, text, "after " .. late .. " s")
        T.equal(g.w.like(SEDAN, text), 1)
        T.truthy(most.gets - before <= (late > 0 and 9 or 6), late .. " s: " .. most.gets - before .. " readings")
        T.equal(most.both, 1)
    end
end)

T.test("several cars made at once: the parts of one and the plate of another are not read in the same tick", function()
    local g = game({ parkings = true }) g.start()
    local p = g.park_under({ included = 3 })
    g.own("suburban") g.run(1)
    g.down(p)
    for n = 1, 3 do g.keep_in(p, n) end
    T.equal(#g.garage.d.cars, 3)
    g.w.cars = {}                                           -- the game took them away
    local most, now, read, tick = 0, 0, g.w.vise.memory.read, g.w.tick
    local all = 0
    local F = g.w.F
    for _, name in { "VISE::_GET_VEHICLE_PLATE_TEXT", "VISE::_SET_VEHICLE_PLATE_TEXT" } do
        local was = F[name]
        F[name] = function(...) now += 1 return was(...) end
    end
    g.w.vise.memory.read = function(...) now += 1 return read(...) end
    g.w.tick = function(...)
        most, all, now = math.max(most, now), all + now, 0
        return tick(...)
    end
    g.run(40)
    g.w.vise.memory.read = read
    local n = 0
    for _, c in pairs(g.w.cars) do if g.garage:uid_of(c.handle) then n += 1 end end
    T.equal(n, 3, "all three are there")
    T.truthy(all >= 3 * 6, all .. " readings")
    T.equal(most, 1)
end)

-- Seen in game on 30 Dec 2026: "LAB901" given, " LAB901 " read back ; the plate was "put back" fifty times, for nothing, and the car never said right.
T.test("a short plate is read back in the middle of eight signs: it is the right one, and the car is known by it", function()
    local g = game() g.start()
    own(g)
    local mine, spot = g.park("belville", 1), S.belville.spots[1]
    local F, set, logs = g.w.F, 0, 0
    local get, put = F["VISE::_GET_VEHICLE_PLATE_TEXT"], F["VISE::_SET_VEHICLE_PLATE_TEXT"]
    local function middle(t)
        t = string.gsub(string.gsub(t, "^%s+", ""), "%s+$", "")
        local left = (8 - #t) // 2
        return string.rep(" ", left) .. t .. string.rep(" ", 8 - #t - left)
    end
    for _, c in ipairs(g.garage.d.cars) do c.plate = "LAB901" end
    F["VISE::_SET_VEHICLE_PLATE_TEXT"] = function(e, t) set += 1 return put(e, middle(t)) end
    local log = g.garage.log
    g.garage.log = function(t) if string.find(t, "put back", 1, true) then logs += 1 end return log(t) end
    g.w.cars = {}                                           -- the game took it away
    g.run(40)
    T.equal(g.w.like(SEDAN, " LAB901"), 1, "made again, once, with its plate")
    T.truthy(set <= 2, set .. " plates written")
    local car = nil
    for _, c in pairs(g.w.cars) do if c.plate == " LAB901 " then car = c end end
    T.truthy(car and g.garage:uid_of(car.handle), "and it is known as his")
    local port = g.garage.port
    no(port.wrong_plate(car.handle, { plate = "LAB901" }), "the same plate")
    T.truthy(port.wrong_plate(car.handle, { plate = "LAB902" }), "another one is still seen")
    T.equal(port.bare("GX8  27P"), "GX8  27P", "the spaces inside count")
end)
