-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL garages, many cars: the game saves in the middle of what is being written.
local T = require("vise_test")
local Play = require("vcl_vault_play")
local Chance = require("vcl_vault_chance")
local clone, rnd = Play.clone, Play.rnd

-- The game may save between any two writes: each such save must be right by itself.
T.test("the game saves after any one write: every car is there once, as it was or as it is", function()
    local cuts = 0
    for seed = 1, 3 do
        Play.seed(seed * 13)
        local p, q = Play.new(), nil
        for _ = 1, 3 do p.fill() p.rest() p.w.flush() p.start(p.text) end
        for step = 1, 45 do
            T.wait(1)
            local before, texts, c, erased = p.truth(), { clone(p.text) }, nil, nil
            p.tap = function() texts[#texts + 1] = clone(p.text) end
            local what = rnd(8)
            if what < 2 then p.add(Play.car(p.top())) elseif what < 6 then c = p.d.cars[rnd(#p.d.cars) + 1] p.set(c, Chance.change(c)) else c = p.d.cars[rnd(#p.d.cars) + 1] erased = c.uid p.erase(c) end
            p.tap = nil
            local after = p.truth()
            if #texts > 1 then
                q = Play.new({ start = false })
                for i = 1, 6 do q.w.file[i] = clone(p.w.file[i]) end
                for k, text in ipairs(texts) do
                    cuts = cuts + 1
                    if k == 1 then q.start(text) else q.load(text) end
                    local seen = {}
                    for i, car in ipairs(q.d.cars) do
                        if i % 10 == 0 then T.wait(1) end
                        local is = Play.said(car)
                        T.truthy(not seen[car.uid], "once") seen[car.uid] = true
                        T.truthy(is == before[car.uid] or is == after[car.uid], "seed " .. seed .. " step " .. step .. " write " .. k .. " car " .. car.uid)
                    end
                    for uid in pairs(before) do T.truthy(seen[uid] or uid == erased, "seed " .. seed .. " step " .. step .. " write " .. k .. " misses " .. uid) end
                    if k == #texts then for uid in pairs(after) do T.truthy(seen[uid], "the last write has all") end end
                end
            end
        end
    end
    vise.log("CHANCE|cuts=" .. cuts)
    T.truthy(cuts > 150)
end)
