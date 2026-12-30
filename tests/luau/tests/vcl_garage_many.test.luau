-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL garages, a hundred cars and more: looking for places for many of them stays within one tick.
-- (Seen in game on 30 Dec 2026: with 66 cars, "Bring my cars back" was more than VISE lets a call take.)
local T = require("vise_test")
local G = require("vcl_garage")
local Play = require("vcl_garage_game")

-- Seven parkings of 20 places, all his ; 139 cars: `astray` of them in a garage that is gone, the others on its first places. The save is not what is tried.
local function full(astray)
    local g = Play.game({ parkings = true, catalog = {} }) g.start()
    for k = 1, 7 do g.park_under({ n = 20, id = "pk_" .. k, y = k * 40 }) end
    g.own("suburban") g.run(1)
    local d = g.garage.d
    for k = 1, 7 do
        local own = {} for n = 1, 20 do own[n] = g.suburban end
        if not d.garages["pk_" .. k] then d.garages["pk_" .. k] = { places = 0, own = own } else d.garages["pk_" .. k].own = own end
    end
    for i = 1, 139 do
        local gone, at = i <= astray, i - astray - 1
        d.cars[i] = { uid = i, place = gone and "gone" or "pk_" .. at // 20 + 1, spot = gone and i or at % 20 + 1, at = "i", model = Play.SEDAN, plate = "VCL" .. i, size = "205.500.150", block = 1, items = "", rev = 1 }
    end
    g.garage._put = function() return true end
    return g
end
-- Half of what a call may take is burnt first: the other half must be enough.
local function half() T.wait(1) for _ = 1, 60000 do end end

T.test("139 cars, 40 of them without a place: they all find one, never more than half of a tick", function()
    local g = full(40)
    half()
    local list = g.garage:stranded()
    T.equal(#list, 40)
    half()
    local moved, left, _, more = g.garage:rescue()
    T.equal(left, 0) T.equal(moved, G.HOMING * 2) T.equal(more, 40 - moved)
    for _ = 1, 30 do half() g.garage:tick(0.05) end
    T.equal(#g.garage:stranded(), 0)
    T.equal(g.said[#g.said], "Your 40 cars have a place again.")
    local seen = {}
    for _, c in ipairs(g.garage.d.cars) do local k = c.place .. ":" .. c.spot T.truthy(not seen[k], "two on " .. k) seen[k] = true end
end)

T.test("the places a car can go to, and those of a home before its sale, with 139 cars", function()
    local g = full(100)
    half()
    local t = g.garage:targets(120)
    T.equal(#t, 6) T.equal(#t[1].all, 1) T.equal(t[1].n, 20) T.equal(#t[6].all, 20)
    half()
    T.equal(#g.garage:before_sale(g.suburban).cars, 39)
end)

T.test("another save is loaded while they go back: it stops", function()
    local g = full(40)
    g.garage:rescue()
    T.truthy(g.garage.homing ~= nil)
    g.load(g.snapshot())
    g.run(1)
    T.equal(g.garage.homing, nil)
end)
