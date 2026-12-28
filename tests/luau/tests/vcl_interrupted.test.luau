-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Whatever the player is doing with his hands, whatever stops him, at whatever moment: he is given back whole.
-- (The same for seats and beds: vcl_living.test ; for the tablet: vcl_tablet_view.test.)
local T = require("vise_test")
local Steps = require("vcl_repair_steps")
local Types = require("vcl_incident_types")
local Fixtures = Types.list or Types
local World = require("vcl_repair_world")
local world, MOVES, DT = World.world, World.MOVES, World.DT

T.test("every repair, stopped at each of its moments in each way: nothing in his hand, no pose, no bar, and it goes on from there", function()
    local STOPS = { back = function(w) w.back = true end, death = function(w) w.down = true end, hurt = function(w) w.hp = 120 end, menu = function(w) w.busy = true end,
        other = function(w) w.who = "lucia" end, nobody = function(w) w.nobody = true end, mission = function(w) w.x = 300 end, unload = function(w) w.hand_:unload() end }
    local n, alike = 0, {}
    for k, t in ipairs(Fixtures) do
        local steps = Steps.of[t.key]
        -- The same movements in the same order are the same work: each stop at each moment for one of them, one for the others.
        local sig = ""
        for _, s in ipairs(steps or {}) do sig = sig .. s.act .. "," end
        local first, turn = not alike[sig], k
        alike[sig] = true
        for why, stop in pairs(steps and STOPS or {}) do
            -- The key, the tool asked for, in his hand, then once in each step (the camera moves as the step wants it).
            local moments = { 0, 0.05, 0.3 }
            for i = 1, #steps do moments[#moments + 1] = -i end
            turn = turn + 1
            if not first then moments = { moments[turn % #moments + 1] } end
            for _, at in ipairs(moments) do
                local w = world(steps, 3)
                local name = t.key .. " / " .. why .. " / " .. at
                if at >= 0 then
                    w.run(at)
                else
                    local want = 0
                    for i = 1, -at do want = want + steps[i].part * (i == -at and 0.5 or 1) end
                    local sum = 0
                    for _, s in ipairs(steps) do sum = sum + s.part end
                    for _ = 1, 400 do
                        if w.share() >= want / sum then break end
                        local s, seen = steps[1], 0
                        for _, q in ipairs(steps) do
                            s = q
                            seen = seen + q.part / sum
                            if w.share() < seen then break end
                        end
                        w.run(DT * 4, MOVES[s.act])
                    end
                end
                T.equal(w.finished, 0, name)
                local share = w.share()
                stop(w)
                w.run(0.7)
                T.equal(w.hand_:active(), false, name .. ": over")
                T.equal(w.hand_:bar(), nil, name) T.equal(w.pose, nil, name) T.equal(w.hand, nil, name)
                T.equal(w.finished, 0, name)
                w.down, w.hp, w.busy, w.who, w.nobody, w.x = nil, nil, nil, nil, nil, nil
                w.run(0.3)
                T.equal(w.hand_:offering(), true, name .. ": offered again")
                w.e = true
                w.run(DT)
                T.near(w.share(), share, 0.06, name .. ": from where it was left")
                n = n + 1
                T.wait(1)
            end
        end
    end
    T.truthy(n > 200, tostring(n))
end)
