-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL stage: the cars that VCL keeps count against the last margin, and change nothing else.
local T = require("vise_test")
local Stage = require("vcl_stage")
local Claims = require("vcl_claims")
local function world(cars)
    local s, w = Stage.new({ claims = Claims.new() }), { asked = 0, live = {} }
    for i = 1, cars or 0 do w.live[i] = { e = "car" .. i } end
    w.port = s:watch({ exists = function() return true end, delete = function() end, request = function() w.asked = w.asked + 1 s.claims:take("o" .. w.asked, w) return true end })
    if cars then s.garage = function() return { live = w.live } end end
    function w.ask(n) for i = 1, n do if i % 10 == 0 then vise.wait(0) end w.port.request("m", 0, 0, 0) end return w.asked end
    return s, w
end
T.test("no garage, or no car: 300 as before", function()
    for _, n in ipairs({ -1, 0 }) do local s, w = world(n >= 0 and n or nil) T.equal(w.ask(310), Stage.HARD) end
    local s, w = world() s.garage = function() return nil end T.equal(w.ask(310), Stage.HARD)
end)
T.test("objects and cars together never pass 300", function()
    for _, n in ipairs({ 1, 20, 40, 120 }) do local s, w = world(n) T.equal(w.ask(310 - n), Stage.HARD - n) T.equal(s:car(), false) end
end)
T.test("a car that is only a record, or being made, takes nothing ; what may wait is not changed", function()
    local s, w = world(0) w.live = { { step = "model" }, { ticket = 5 }, { e = "a" } }
    T.equal(s:cars(), 1) T.truthy(s:car()) T.equal(s:free(), Stage.MOST) T.truthy(s:room(266))
end)
