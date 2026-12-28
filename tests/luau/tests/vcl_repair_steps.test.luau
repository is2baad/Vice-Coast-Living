-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The repairs done by hand, step by step: every incident has its movement and its tool, and only the right movement counts.
local T = require("vise_test")
local W = require("vcl_handwork")
local Steps = require("vcl_repair_steps")
local Types = require("vcl_incident_types")
local Fixtures = Types.list or Types

local World = require("vcl_repair_world")
local world, MOVES, DT = World.world, World.MOVES, World.DT
local function one(act, seconds) return world({ { act = act, part = 1, say = "Work" } }, seconds or 6) end

T.test("every incident done by hand has its steps ; a talk has none ; the words can be drawn", function()
    local n = 0
    for _, t in ipairs(Fixtures) do
        local list = Steps.of[t.key]
        if t.anim == "talk" then
            T.equal(list, nil, t.key)
        else
            n += 1
            T.truthy(list ~= nil and #list >= 1 and #list <= 3, t.key .. " has steps")
            local sum = 0
            for _, s in ipairs(list) do
                sum += s.part
                T.truthy(W.ACTS[s.act] ~= nil, t.key .. ": " .. tostring(s.act))
                T.truthy(W.ANIMS[s.anim] ~= nil, t.key .. ": " .. tostring(s.anim))
                T.truthy(#s.say > 0 and #s.say <= 32 and not s.say:find("[^ -~]"), t.key .. ": " .. s.say)
            end
            T.truthy(math.abs(sum - 1) < 1e-9, t.key .. ": the whole of the work")
        end
    end
    T.truthy(n >= 30)
end)

for act, move in pairs(MOVES) do
    T.test(act .. ": the right movement does it in about the time it should take, whatever the speed of the screen's camera", function()
        local w = one(act)
        T.truthy(string.find(w.hint, W.ACTS[act].how, 1, true) ~= nil, w.hint)
        local took = w.run(20, move)
        T.truthy(took ~= nil and took > 3 and took < 13, act .. " took " .. tostring(took))
        T.equal(w.hand_:active(), false)
        -- up and down the other way round (inverted camera): the same
        w = one(act)
        local back = w.run(20, function(t) local p, h = move(t) return -p, h end)
        T.truthy(back ~= nil and math.abs(back - took) < 1.5)
    end)
    T.test(act .. ": still, trembling, or turning one way only, nothing goes forward", function()
        local w = one(act)
        w.run(4)
        w.run(4, function(t) return 0.0008 * math.sin(t * 90), 0.0008 * math.cos(t * 70) end)
        T.truthy(w.share() < 0.02, "trembling " .. w.share())
        local p, h = w.p, w.h
        w.run(5, function(t) h = h + 1.2 * DT return p, h end)
        T.truthy(w.share() < 0.15, "one way " .. w.share())
        T.equal(w.finished, 0)
    end)
end

T.test("each movement is its own: another one does not do the work", function()
    for _, c in ipairs({ { "turn", "scrub" }, { "turn", "pump" }, { "pump", "scrub" }, { "scrub", "pump" }, { "strike", "scrub" } }) do
        local w = one(c[1])
        w.run(8, MOVES[c[2]])
        T.truthy(w.share() < 0.2, c[1] .. " done by " .. c[2] .. ": " .. w.share())
        w.hand_:release("test")
    end
end)

T.test("one flick, one blow: the bar goes forward by as many steps", function()
    local w = one("strike", 13)
    local seen, last = 0, w.share()
    w.run(6, function(t)
        local s = w.share()
        if s > last + 1e-6 then seen += 1 last = s end
        return 0.12 * math.sin(t * 2 * math.pi), 0
    end)
    T.truthy(seen >= 5 and seen <= 7, "blows " .. seen)
    T.truthy(math.abs(w.share() - 0.1 * seen) < 0.11)
end)

T.test("a broken faucet: wrench in hand from end to end ; a leak: the wrench, then the sponge ; nothing left in his hand", function()
    local w = world(Steps.of.faucet, 6)
    w.run(1)
    T.equal(w.hand, Steps.TOOLS.wrench)
    T.truthy(w.run(20, MOVES.turn) ~= nil)
    T.equal(#w.tools, 1)
    T.equal(w.hand, nil)
    w = world(Steps.of.leak, 6)
    T.truthy(string.find(w.hint, "Tighten the pipe (1 / 2)", 1, true) ~= nil, w.hint)
    for _ = 1, 200 do if w.share() < 0.65 then w.run(0.1, MOVES.turn) end end
    T.truthy(w.share() >= 0.65 and w.share() < 0.68)
    w.run(1, MOVES.turn)
    T.truthy(w.share() < 0.74, "the wrench does not wipe: " .. w.share())
    T.equal(w.hand, Steps.TOOLS.sponge)
    T.truthy(string.find(w.hint, "Wipe up the water (2 / 2)", 1, true) ~= nil, w.hint)
    T.truthy(w.run(15, MOVES.scrub) ~= nil)
    T.equal(w.tools[2], Steps.TOOLS.sponge)
    T.equal(w.hand, nil)
    T.equal(w.pose, nil)
end)

T.test("left during the second step, it goes on from there, with the tool of that step", function()
    local w = world(Steps.of.leak, 6)
    w.run(9, MOVES.turn)
    local had = w.share()
    w.back = true
    w.run(1)
    T.equal(w.hand_:active(), false)
    T.equal(w.hand, nil)
    w.e = true
    w.run(1)
    T.truthy(math.abs(w.share() - had) < 0.02)
    T.equal(w.hand, Steps.TOOLS.sponge)
    T.truthy(w.run(15, MOVES.scrub) ~= nil)
end)

T.test("every repair can be done to its end, its clips missing or its calls refused ; a camera that cannot be read costs nothing", function()
    for _, t in ipairs(Fixtures) do
        local list = Steps.of[t.key]
        if list then
            for _, how in ipairs({ "fine", "clips", "start", "tool" }) do
                local w = world(list, 4, { [how] = true })
                w.no_clips = how == "clips"
                local took = w.run(40, function(at)
                    local j = w.hand_.job
                    return MOVES[j and j.step and j.step.act or "turn"](at)
                end)
                T.truthy(took ~= nil, t.key .. " / " .. how)
                for _ = 1, 30 do w.run(DT) end  -- asked to end his pose by himself: seen over a moment later
                T.equal(w.hand_:active(), false, t.key .. " / " .. how)
                T.equal(w.hand, nil)
            end
            T.wait(1)
        end
    end
    local w = world(Steps.of.leak, 6)
    w.blind = true
    T.truthy(w.run(8) ~= nil)
end)
