-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The plate of a car made again, when the game keeps giving it another one: each look at it stops the picture (seen on 30 Dec 2026, 39 in a row).
local T = require("vise_test")
local Play = require("vcl_garage_game")
local game, own, SEDAN = Play.game, Play.own, Play.SEDAN

local function counted(g)
    local most, get = { gets = 0 }, g.w.F["VISE::_GET_VEHICLE_PLATE_TEXT"]
    g.w.F["VISE::_GET_VEHICLE_PLATE_TEXT"] = function(...) most.gets += 1 return get(...) end
    return most
end
T.test("a plate the game takes off again each time is not put back for ever: ever less often, then the car keeps the game's own", function()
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
    for _ = 1, 40 do car.plate = "GAME" g.run(1) end
    T.truthy(most.gets - before <= 16, most.gets - before .. " readings in 40 seconds")
    T.equal(g.garage.live[g.garage:uid_of(car.handle)].young, nil)
    T.equal(g.garage:cars()[1].plate, text, "his plate is still remembered")
end)
