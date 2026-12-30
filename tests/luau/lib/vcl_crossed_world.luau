-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Two cars of his on the level of a building, what he does with them from the pages, and everything that can cut it. After each cut every car is one
-- record with one body, on its place, as it was paid ; nothing hidden stays, nothing falls, nothing is paid. For vcl_never_crossed*.
local T = require("vise_test")
local Play = require("vcl_garage_game")
local W = require("vcl_safe_world")

local X = {}
local function same(car, look) for slot, i in pairs(look) do if car.slots[slot] ~= i then return false, string.format("%x", slot) end end return true end
-- Two cars of his on the level of "ocean", unlike each other, and him on foot beside them. The Paint Station is there.
local function two(opts)
    opts = opts or {}
    opts.own = { "suburban", "starter", "villa" }
    local s = W.new(opts)
    s.quick = 32
    local g = s.g
    s.turn(1) T.truthy(g.garage:buy("pk_ocean", "place")) s.turn(1)
    s.turn(1) T.truthy(g.garage:buy("pk_ocean", "paint")) s.turn(1)
    s.look = {}
    for k = 1, 2 do
        local c = s.spawn()
        c.slots[g.w.WHEEL] = 0x20000001 + k
        if opts.vault then s.dress(c, k) end
        local pk = s.drive_in(c)
        s.look[s.keep(c, assert(s.free(pk)))] = table.clone(c.slots)
        s.rise() s.turn(0.3)
        if k == 1 then s.lift_up() s.turn(1) end
    end
    s.turn(4)
    s.a, s.b = g.garage.d.cars[1].uid, g.garage.d.cars[2].uid
    local q = g.garage:spot(g.garage:car(s.a))
    s.w.me = { x = q.x, y = q.y + 5, z = s.w.parking.inside.frame.z + 1, h = 0 }
    s.turn(0.5)
    s.money = g.money
    return s
end

local ACTS = {
    swap = function(s) local ok, why = s.g.garage:swap(s.a, s.b) T.truthy(ok, tostring(why)) end,
    gate = function(s) local ok, why = s.g.garage:fetch(s.a) T.truthy(ok, tostring(why)) end,
    color = function(s)
        local list = assert(s.g.garage:colors(s.a, 1))
        for _, q in ipairs(list) do if q.part ~= s.look[s.a][s.g.w.P1] then T.truthy(s.g.garage:preview(s.a, 1, q.part)) return end end
    end,
    away = function(s) local ok, why = s.g.garage:transfer(s.a, "pk_bay") T.truthy(ok, tostring(why)) end,
    -- (a car with tinted windows: a copy of it is tried, hidden under him)
    try = function(s)
        s.lift_up() s.turn(1)
        local c = s.spawn()
        c.slots[s.g.w.TINT] = 0x30000001
        local pk = s.drive_in(c)
        s.onto(c, assert(s.free(pk) or s.free(pk, "sale")))
        s.turn(0.5)
        s.tried = c
        s.key()
        T.truthy(s.g.garage.proof, "tried: " .. tostring(s.g.hint) .. s.logs())
    end,
}
local CUTS = {
    load = function(s, k) s.load(k) end,
    kept = function(s, k) s.load(k, { keep = true }) end,
    dies = function(s) s.w.dead = true s.turn(1) s.w.dead = false s.away() end,
    other = function(s) s.who = "lucia" if s.w.seat then s.rise() end s.away() end,
    restart = function(s) s.restart() end,
    crash = function(s) s.restart({ crash = true }) end,
    lift = function(s) if s.w.seat then s.rise() s.turn(0.2) end s.turn(4, function() return s.settled() and s.w.curtain == 0 end) s.lift_up() end,
    taken = function(s) for e in pairs(s.g.w.cars) do if e ~= s.w.seat then s.g.w.cars[e] = nil end end end,
    gone = function(s) s.no_site = function() return true end s.w.parking.sites = {} s.w.parking:changed() end,
}
local function there(s, at)
    s.no_site = nil s.w.parking.sites = {} s.w.parking:changed()
    if s.w.seat then s.rise() end
    s.away() s.turn(6)
    for _, c in ipairs(s.g.garage.d.cars) do s.g.garage:bring_back(c.uid) end
    s.turn(4)
    for _, a in ipairs({ s.ocean, s.bay }) do
        for e in pairs(s.g.w.cars) do if not s.g.garage:uid_of(e) then s.g.w.cars[e] = nil end end      -- (cars of nobody at the gate)
        s.g.w.stored = {}
        local pk = s.drive_in(s.spawn(a), a)
        s.rise() s.turn(12)
        for _, c in ipairs(s.g.garage:cars(pk.id)) do
            local l = s.g.garage.live[c.uid]
            local b = l and l.e and s.g.w.cars[l.e]
            T.truthy(b and not l.step and not b.hidden and s.bodies(c.uid) == 1, at .. "on its place, once: " .. s.bodies(c.uid) .. " " .. s.logs())
            if s.look[c.uid] then local ok, slot = same(b, s.look[c.uid]) T.truthy(ok, at .. "its look, " .. tostring(slot)) end
        end
        s.lift_up() s.turn(2)
    end
end
function X.cut(name)
    local act = assert(ACTS[name])
    T.test("cut by anything: " .. name, function()
        local n = 0
        for what, cut in pairs(CUTS) do
            n = n + 1
            for moment = n % 2, 2, 2 do
                local at = name .. ", " .. what .. " after " .. moment * 0.7 .. " s: "
                local s = two({ vault = moment == 1 })
                local k = s.save()
                act(s)
                s.turn(moment * 0.7 + 0.05)
                s.worst = 0
                cut(s, k)
                T.truthy(s.turn(40, function() return s.settled() and s.w.curtain == 0 and not s.w.held and (s.w.me.z > W.DEEP or s.w.parking.inside) end), at .. "it never ends: " .. s.logs())
                s.turn(8)
                T.truthy(not s.error, at .. tostring(s.error))
                T.truthy(s.worst < 6 and s.void == 0, at .. "he falls " .. s.logs())
                for _, v in pairs(s.g.w.cars) do T.truthy(v.void == 0, at .. "a car falls " .. s.logs()) end
                T.equal(s.ghosts(), 0, at .. "a hidden car stays " .. s.logs())
                local garage, seen = s.g.garage, {}
                T.truthy(garage:car(s.a) and garage:car(s.b), at .. "both")
                T.truthy(#garage.d.cars == 2 or s.tried and #garage.d.cars == 3, at .. "cars: " .. #garage.d.cars)
                for _, c in ipairs(garage.d.cars) do
                    T.truthy(not seen[c.place .. c.spot], at .. "one place, two cars") seen[c.place .. c.spot] = true
                    T.truthy(s.bodies(c.uid) <= 1, at .. "two bodies " .. s.logs())
                end
                T.equal(s.g.money, s.money, at .. "money")
                there(s, at)
            end
        end
    end)
end
-- The homes over the parking are sold in the middle of it: refused, or every car of his can still be had.
function X.sale(name)
    T.test("a sale in the middle of it: " .. name, function()
        for moment = 0, 2 do
            local at = name .. ", sold after " .. moment * 0.7 .. " s: "
            local s = two()
            local g = s.g
            ACTS[name](s)
            s.turn(moment * 0.7 + 0.05)
            for _, id in ipairs({ "suburban", "starter" }) do g.core:sell(g[id]) s.turn(0.4) end
            T.truthy(s.turn(40, function() return s.settled() and s.w.curtain == 0 and not s.w.held end), at .. "it never ends: " .. s.logs())
            s.turn(8)
            T.truthy(not s.error and s.void == 0, at .. tostring(s.error) .. " " .. s.logs())
            T.equal(s.ghosts(), 0, at .. "a hidden car stays")
            T.truthy(g.garage:car(s.a) and g.garage:car(s.b), at .. "both")
            local listed = {}
            for _, c in ipairs(g.garage:stranded()) do listed[c.uid] = true end
            for _, c in ipairs(g.garage.d.cars) do
                T.truthy(listed[c.uid] or g.garage.d.garages[c.place] and g.garage:spot(c), at .. "no page reaches a car")
                T.truthy(s.bodies(c.uid) <= 1, at .. "two bodies " .. s.logs())
            end
            for _, v in pairs(g.w.cars) do T.truthy(v.void == 0, at .. "a car falls " .. s.logs()) end
        end
    end)
end
X.two, X.there = two, there
return X
