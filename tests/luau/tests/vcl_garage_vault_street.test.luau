-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL garages, many cars, with the real rules of the garages and a pretend street: cars whose look is in the vault only stand there as they were ; when
-- the vault is lost they stand there plain, he is told, and nothing is written over.
local T = require("vise_test")
local G = require("vcl_garage")
local Play = require("vcl_garage_game")
local Shelves = require("vcl_shelf_world")
local Store = require("vcl_garage_store")
local S = G.places_of()

-- A small save, so that a few cars fill it.
local function small(f)
    local limit, spare, line = Store.LIMIT, Store.SPARE, Store.LINE
    Store.LIMIT, Store.SPARE, Store.LINE = 1050, { 60, 10, 10 }, 250
    local ok, err = pcall(f)
    Store.LIMIT, Store.SPARE, Store.LINE = limit, spare, line
    assert(ok, err)
end
-- A new car of the street, unlike any other, that he drives onto a free place and keeps.
local function keep(g, p, k)
    local at = g.garage:free_spot("pk_test")
    T.truthy(at)
    local c = g.drive_in(p, at)
    for i = 0, 30 do
        local all = g.w.parts[g.w.BODY + i]
        if all then c.slots[g.w.BODY + i] = all[math.floor(math.sin(i * 7 + k * 31) * 999) % #all + 1] end
    end
    g.run(0.1, true) g.w.get_out() g.w.player.y = p.spots[at].y + 7
    g.run(1)
    return c
end
-- A parking with n of his cars in it, the older ones as lines. want[uid]: the car as it stood there.
local function full(n)
    local g = Play.game({ parkings = true, blocks = 1 })
    g.shelf = Shelves.new(6)
    g.start()
    local p = g.park_under({ n = n + 2 })
    g.own("suburban") g.run(1)
    for _ = 1, n do g.garage:buy("pk_test", "place") g.run(0.5) end
    local want = {}
    g.down(p)
    for k = 1, n do
        local c = keep(g, p, k)
        local uid = g.garage.d.top
        if #g.garage.d.cars < k then                            -- today is full: he saves and starts again
            g.w.cars = {} g.run(n * 1.5) g.shelf.flush() g.shelf.restart() g.start() g.run(2) g.down(p) g.run(20)
            c = keep(g, p, k) uid = g.garage.d.top
        end
        T.equal(#g.garage.d.cars, k)
        want[uid] = Play.copy(c)
    end
    g.run(n * 1.5) g.shelf.flush()
    return g, p, want
end
local function again(g, p, seconds) g.shelf.restart() g.start() g.run(0.5) g.down(p) g.run(seconds or 25) end
-- The cars that stand there, by their number.
local function there(g)
    local out, n = {}, 0
    for e, c in pairs(g.w.cars) do local uid = g.garage:uid_of(e) if uid then T.truthy(not out[uid], "twice") out[uid], n = c, n + 1 end end
    return out, n
end

T.test("cars whose look is in the vault only stand on their places as they were", function() small(function()
    local g, p, want = full(7)
    local lines = g.garage.store:told(g.garage.d).lines
    vise.log("VAULT|street|lines=" .. lines)
    T.truthy(lines >= 3)
    again(g, p)
    local cars, n = there(g)
    T.equal(n, 7)
    for uid, c in pairs(want) do T.truthy(Play.same(c, cars[uid]), "car " .. uid) end
    for _, s in ipairs(g.said) do T.truthy(s ~= G.SAY.lost_look) end
end) end)

T.test("the vault is lost: they stand there plain, he is told once, they are driven and parked, and their looks come back with the files", function() small(function()
    local g, p, want = full(7)
    local files = {}
    for i = 1, 6 do files[i], g.shelf.file[i] = g.shelf.file[i], {} end
    again(g, p, 45)
    local cars, n = there(g)
    T.equal(n, 7)
    local lost, told = nil, 0
    for _, c in ipairs(g.garage.d.cars) do
        if c.lost then
            lost = lost or c
            T.truthy(next(cars[c.uid].slots), "it keeps the parts it was made with")
            T.equal(cars[c.uid].slots[g.w.P1], want[c.uid].slots[g.w.P1], "and its own color")
        else T.truthy(Play.same(want[c.uid], cars[c.uid])) end
    end
    T.truthy(lost)
    for _, s in ipairs(g.said) do if s == G.SAY.lost_look then told = told + 1 end end
    T.equal(told, 1)
    -- He takes it for a drive and parks it on another place.
    local car, ref = cars[lost.uid], lost.ref
    g.w.get_in(car) g.w.drive(p.spots[lost.spot].x, p.spots[lost.spot].y + 9, p.spots[1].z + 0.5, 0) g.run(1)
    T.equal(lost.at, "o")
    g.w.drive(p.spots[9].x, p.spots[9].y, p.spots[9].z + 0.5, 0) g.run(1.5) g.run(0.1, true) g.run(0.5) g.w.get_out() g.run(1)
    T.equal(lost.at, "i") T.equal(lost.spot, 9)
    T.equal(lost.ref, ref, "it goes on waiting for its look")
    for i = 1, 6 do g.shelf.file[i] = files[i] end
    again(g, p)
    cars, n = there(g)
    T.equal(n, 7)
    for uid, c in pairs(want) do T.truthy(Play.same(c, cars[uid]) , "car " .. uid) end
end) end)

T.test("the shelves come late: no car is made before its look is known", function() small(function()
    local g, p, want = full(7)
    for i = 1, 6 do g.shelf.gone[i] = true end
    again(g, p, 6)
    local cars, n = there(g)
    for _, c in ipairs(g.garage.d.cars) do if c.thin then T.equal(g.garage.store:look(c), "wait") T.equal(cars[c.uid], nil) end end
    T.truthy(n < 7)
    for i = 1, 6 do g.shelf.gone[i] = nil end
    g.run(25)
    cars, n = there(g)
    T.equal(n, 7)
    for uid, c in pairs(want) do T.truthy(Play.same(c, cars[uid]), "car " .. uid) end
end) end)
