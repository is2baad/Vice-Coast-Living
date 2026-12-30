-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- What he does with his cars from the pages, cut by everything that can cut it (see lib/vcl_crossed_world), and what only several parts of the
-- garages together can do wrong: the copy of a car that is tried, a lost look, a model that changed, a car half made.
local T = require("vise_test")
local G = require("vcl_garage")
local Play = require("vcl_garage_game")
local Store = require("vcl_garage_store")
local X = require("vcl_crossed_world")
local two, there = X.two, X.there

for _, name in ipairs({ "swap", "color" }) do X.cut(name) end

T.test("a car is tried just after a load: its copy stays under the floor", function()
    local s = two()
    s.lift_up() s.turn(1)
    s.load(s.save(), { keep = true }) s.turn(0.5)
    local c = s.spawn()
    c.slots[s.g.w.TINT] = 0x30000001
    local pk = s.drive_in(c)
    s.onto(c, assert(s.free(pk) or s.free(pk, "sale")))
    s.turn(0.3)
    s.key()
    T.truthy(s.g.garage.proof, "tried " .. tostring(s.g.hint))
    s.turn(20, function()
        s.w.parking.netted, s.w.parking.net = {}, 0          -- (its look under the floor comes at any moment)
        local v = s.g.garage.proof
        local copy = v and v.copy and s.g.w.cars[v.copy]
        if copy then T.truthy(copy.z < pk.frame.z - 5, "the copy is on the floor, in his car: z=" .. copy.z) end
        return v == nil
    end)
    T.truthy(s.g.garage:uid_of(c.handle), "kept: " .. s.logs())
end)

T.test("his look is lost with its files and its building is gone: brought here plain, and itself again the day the files are back", function()
    local limit, spare, line = Store.LIMIT, Store.SPARE, Store.LINE
    local ok, err = pcall(function()
        local s = two({ vault = true, blocks = 1 })
        local g = s.g
        s.turn(8)
        s.boot() s.turn(8)
        Store.LIMIT, Store.SPARE, Store.LINE = #g.blocks[G.SAVE_NAMES[1]] - 20, { 10, 10, 10 }, 10
        T.truthy(g.garage:swap(s.a, s.b))
        -- (a line: the record names the look, the vault has it)
        local thin = nil
        for _, c in ipairs(g.garage.d.cars) do if c.thin then thin = thin or c.uid end end
        T.truthy(thin, "one of them is a line")
        g.shelf.flush()
        local files = {}
        local function again()                               -- the whole game starts
            for e in pairs(g.w.cars) do g.w.cars[e] = nil end
            s.away() g.shelf.restart() s.restart({ crash = true }) s.turn(6)
        end
        for i = 1, 6 do files[i], g.shelf.file[i] = g.shelf.file[i], {} end
        again()
        T.equal(g.garage.store:look(g.garage:car(thin)), "lost")
        s.no_site = function() return true end s.w.parking.sites = {} s.w.parking:changed() s.turn(1)
        s.at(s.ocean.access.x + 6, s.ocean.access.y) s.turn(2)
        local done, why = g.garage:bring_here(thin)
        T.truthy(done, tostring(why))
        s.turn(12)
        local c, l = g.garage:car(thin), g.garage.live[thin]
        T.truthy(l and l.e and not l.step and c.at == "o" and s.bodies(thin) == 1, "it is there: " .. s.logs())
        T.equal(g.w.cars[l.e].slots[g.w.P1], s.look[thin][g.w.P1], "in its own color")
        T.truthy(c.thin and c.ref, "its look is still named")
        for i = 1, 6 do g.shelf.file[i] = files[i] end
        s.no_site = nil s.w.parking.sites = {} s.w.parking:changed()
        s.away() s.turn(1)
        for e in pairs(g.w.cars) do g.w.cars[e] = nil end
        g.shelf.restart() s.restart({ crash = true }) s.turn(6)
        there(s, "the files are back: ")
    end)
    Store.LIMIT, Store.SPARE, Store.LINE = limit, spare, line
    assert(ok, err)
end)

T.test("a car without a place whose model is no car any more: not made in the street, and still his", function()
    local s = two()
    local garage = s.g.garage
    s.lift_up()
    s.no_site = function() return true end s.w.parking.sites = {} s.w.parking:changed()
    s.at(s.ocean.access.x + 6, s.ocean.access.y) s.turn(3)
    local c = garage:car(s.a)
    c.mod = true
    local real = garage.port.no_car
    garage.port.no_car = function() return true end
    local ok, why = garage:bring_here(s.a)
    garage.port.no_car = real
    T.equal(ok, false) T.equal(why, "unavailable")
    T.truthy(garage:car(s.a))
end)

T.test("a car half made that the game put back later, hidden, on his place: it goes, and his car has the place", function()
    local s = two()
    local q = s.g.garage:spot(s.g.garage:car(s.a))
    s.lift_up() s.away() s.turn(6)
    local ghost = s.g.w.spawn(Play.SEDAN, q.x, q.y, q.z + 0.5, q.h)
    ghost.hidden, ghost.frozen, ghost.mission = true, true, true
    s.w.parking.netted = {}
    s.drive_in(s.spawn()) s.rise() s.turn(25)
    T.equal(s.ghosts(), 0)
    local l = s.g.garage.live[s.a]
    T.truthy(l and l.e and not l.step and s.bodies(s.a) == 1, "his car: " .. tostring(l and l.step) .. " " .. s.logs())
end)
