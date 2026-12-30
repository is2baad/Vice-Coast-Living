-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL garages, many cars: a hundred of them over some evenings.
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

T.test("a hundred cars, over some evenings: each one the same after a restart, whatever the save holds of it", function()
    Play.seed(5)
    local p = Play.new()
    local evenings, code, first = collect(p, 100)
    vise.log("VAULT|100 cars|evenings=" .. evenings .. "|first refusal at " .. tostring(first) .. "|" .. tostring(code) .. "|bytes=" .. #p.text[1] .. "+" .. #(p.text[2] or "") .. "+" .. #(p.text[3] or "") .. "|lines=" .. p.s:told(p.d).lines)
    T.equal(code, nil) T.truthy(first >= 18)
    p.rest()
    local want = p.truth()
    for i = 1, 6 do vise.log("VAULT|shelf " .. i .. "|" .. p.w.used(i)) end
    p.w.flush() p.start(p.text)
    p.check(want)
    -- Every car of one place is unpacked, and no other.
    T.equal(#p.d.cars, 100)
end)
