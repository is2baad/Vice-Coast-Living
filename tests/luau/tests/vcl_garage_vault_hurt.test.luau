-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL garages, many cars: evenings at random, and between them files that are lost, cut, old, or scripts taken away.
local T = require("vise_test")
local Play = require("vcl_vault_play")
local Chance = require("vcl_vault_chance")
local clone, rnd = Play.clone, Play.rnd

T.test("and with files gone, cut, old or of another computer: no car lost, none twice, plain at the worst, and their looks come back", function()
    local lost = 0
    for seed = 1, 3 do
        local days = {}
        local _, n = Chance.play(seed * 77, 10, function(p)
            days[#days + 1] = {} for i = 1, 6 do days[#days][i] = p.w.file[i] and clone(p.w.file[i]) end
            for i = 1, 6 do
                local how = rnd(16)
                if how == 0 then p.w.file[i] = {} elseif how == 1 then p.w.file[i] = false elseif how == 2 then p.w.file[i] = clone(days[rnd(#days) + 1][i] or {})
                elseif how == 3 then p.w.gone[i] = not p.w.gone[i] or nil
                elseif how == 4 then for k, v in pairs(p.w.file[i] or {}) do if rnd(3) == 0 then p.w.file[i][k] = v:sub(1, rnd(#v)) end end end
            end
            if rnd(12) == 0 then for i = 1, 6 do p.w.file[i] = {} end end
        end)
        lost = lost + n
    end
    vise.log("CHANCE|plain cars seen=" .. lost)
    T.truthy(lost > 20)
end)
