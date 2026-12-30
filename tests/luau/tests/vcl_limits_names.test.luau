-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Two looks whose names (10 characters, 62 bits: vcl_garage_vault) are the same. One chance in 4e14 for 150 cars ; here it is forced. The second car
-- stays whole in the save: it never wears the look of the first, and never takes its files.
local T = require("vise_test")
local Vault = require("vcl_garage_vault")
local Play = require("vcl_vault_play")

local real = Vault.ref
local function forced(alike, fn)
    local ok, err = pcall(fn, function(a, b)
        Vault.ref = function(model, items) return real(model, items) == real(b.model, b.items) and real(a.model, a.items) or real(model, items) end
    end)
    Vault.ref = real
    assert(ok, alike .. ": " .. tostring(err))
end

for _, alike in ipairs({ "one model", "two models" }) do
    T.test("two looks of one name: " .. alike, function()
        forced(alike, function(same_name)
            Play.seed(77)
            local p = Play.new()
            local a, b = Play.car(1, 3), Play.car(2, alike == "one model" and 3 or 4)
            assert(a.items ~= b.items)
            same_name(a, b)
            local own = { a.items, b.items }
            local function right(when) for _, c in ipairs(p.d.cars) do if own[c.uid] then T.truthy(p.s:look(c) == "ok" and c.items == own[c.uid], when .. ": car " .. c.uid .. " has its own look") end end end
            T.truthy(p.add(a)) T.truthy(p.add(b))
            for evening = 1, 5 do                           -- the save is full, then the cars it holds become lines, the oldest first
                p.fill() p.rest()
                local want = p.truth()
                p.w.flush() p.start(p.text)
                T.equal(p.check(want), 0, "evening " .. evening) right("evening " .. evening)
                p.rest() T.equal(p.check(want), 0, "evening " .. evening .. ", later") right("evening " .. evening .. ", later")
            end
            T.truthy(p.s:told(p.d).lines > 30, "lines: " .. p.s:told(p.d).lines)
            local first, second = nil, nil
            for _, c in ipairs(p.d.cars) do if c.uid == 1 then first = c elseif c.uid == 2 then second = c end end
            T.truthy(not (first.thin and second.thin), "one of the two is whole")
        end)
    end)
end
