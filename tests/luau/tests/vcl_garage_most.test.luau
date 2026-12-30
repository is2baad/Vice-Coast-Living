-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL garages, many cars: as many as there can be, and the refusal.
local T = require("vise_test")
local S = require("vcl_garage_store")
local Vault = require("vcl_garage_vault")
local Play = require("vcl_vault_play")
local clone = Play.clone

-- Evenings: cars come until one is refused, the game is saved and started again. How many evenings for n cars.
local function collect(p, n)
    local evenings, first = 1, nil
    while #p.d.cars < n do
        local ok, code = p.add(Play.car(p.top()))
        if not ok then
            first = first or #p.d.cars
            if code ~= "save_wait" then return evenings, code, first end
            p.rest() p.w.flush() p.start(p.text) p.rest()
            evenings = evenings + 1
            if evenings > 60 then return evenings, "too many", first end
        end
    end
    return evenings, nil, first
end

T.test("the most cars there can be, and the refusal comes before anything has changed", function()
    Play.seed(9)
    local p = Play.new()
    local evenings, code = collect(p, 400)
    vise.log("VAULT|most=" .. #p.d.cars .. "|evenings=" .. evenings .. "|" .. tostring(code))
    T.equal(code, "save_full") T.truthy(#p.d.cars >= 120)
    local text, want = clone(p.text), p.truth()
    T.truthy(not p.add(Play.car(p.top())))
    for b = 1, 3 do T.truthy(p.text[b] == text[b]) end
    -- And one of them can still change: its room was kept.
    local c = p.d.cars[1] T.truthy(c.thin)
    local ok, why = p.set(c, { items = (Play.look(3)) })
    T.equal(why, nil) T.truthy(ok) T.truthy(not c.thin)
    want[c.uid] = Play.said(c)
    p.start(p.text) p.check(want)
end)
