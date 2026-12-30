-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The game side of the parkings: how a car is set down.
local T = require("vise_test")
local Port = require("vcl_parking_port")

T.test("a car is turned over its place, never on it: the cars on both sides are not touched", function()
    T.reset()
    local at, turned = nil, {}
    local vise = { native = { handle_valid = function() return true end, call = function(name, _, e, a, b, c)
        if name == "ENTITY::SET_ENTITY_COORDS_NO_OFFSET" then at = { a, b, c }
        elseif name == "ENTITY::SET_ENTITY_HEADING" then turned[#turned + 1] = { at[1], at[2], at[3], a } end
    end }, log = function() end }
    local port = Port.new({ vise = vise })
    T.truthy(port.put(1, 10, 20, -64, 1.9))
    T.equal(#turned, 1)
    T.equal(turned[1], { 10, 20, -64 + Port.LIFT, 1.9 }, "above all the cars")
    T.equal(at, { 10, 20, -64 }, "then down on it")
end)
