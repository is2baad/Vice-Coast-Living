-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The edition without a room builder: nothing is sold that the game could not show.
local T = require("vise_test")
local B = require("vcl_buildings")
local Methods = require("vcl_methods")
local static = require("vcl_catalog")

local function off(fn)
    return function()
        local was = B.BUILDER
        B.BUILDER = false
        local ok, err = pcall(fn)
        B.BUILDER = was
        if not ok then error(err, 0) end
    end
end

T.test("no builder: the switch is off as delivered", function()
    T.equal(type(B.BUILDER), "boolean")
end)

T.test("no builder: no apartment inside a building is for sale, the other homes stay", off(function()
    local list, problems = B.catalog(static, { borough = "1/1:1/" })
    for _, e in ipairs(list) do T.truthy(e.building ~= "borough") end
    T.equal(#list, #static - 1)
    T.equal(#problems, 0)
    T.equal(#B.volumes({ borough = "1/1:1/" }), 0)
    T.equal(#B.spare({ borough = "1/2:1/" }), 0)
end))

T.test("no builder: The Borough gets homes at its doors", off(function()
    local row = B.summary({ borough = "1/1:1/" })[1]
    T.equal(row.id, "borough")
    T.equal(row.units, 0)
    T.equal(row.layout, nil)
    T.equal(row.builder, false)
    T.equal(Methods.of_building(row, { builder = false }), "remote")
    T.equal(Methods.of_building(row, { builder = false, mark = "bad" }), "unsupported")
    T.equal(Methods.of_building(row, { builder = true }), "physical")
end))

T.test("no builder: the spot in front of door 1 of The Borough is in the corridor, before its threshold", off(function()
    local b = B.get("borough")
    local s = Methods.spot(b, 1)
    -- metres from the inner door back into the corridor, along the axis of the door
    local back = (b.doors[1].x - s.x) * b.axis.ux + (b.doors[1].y - s.y) * b.axis.uy
    T.equal(math.abs(back - b.back) < 0.01, true)
    T.equal(back > b.hall, true)
    T.equal(s.z, b.floor + 1)
end))
