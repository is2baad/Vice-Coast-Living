-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The made-up game of the repairs done step by step (tests vcl_repair_steps and vcl_interrupted).
local T = require("vise_test")
local W = require("vcl_handwork")

-- A small game: a character who stands there, poses taken at once, tools that come after 0.1 s, a camera that `move` turns.
local DT = 1 / 60
local function world(steps, seconds, broken)
    local w = { t = 0, tools = {}, drops = 0, poses = {}, lines = {}, hint = nil, p = 0, h = 0, finished = 0, broken = broken or {} }
    local P = {}
    local function call(n) if w.broken[n] then error("refused " .. n) end end
    function P.where() if w.nobody then return nil end return w.x or 0, 0, 11, 0, w.who or "jason" end
    function P.turn() call("turn") end
    function P.well() return w.down ~= true end
    function P.health() return w.hp or 200 end
    function P.pressed() return w.e == true end
    function P.cancel() return w.back == true end
    function P.moving() return false end
    function P.fits() return true end
    function P.ready() return not w.no_clips end
    function P.start(way, clip) call("start") w.pose = way.name table.insert(w.poses, way.name) return true end
    function P.playing() call("playing") return w.pose ~= nil end
    function P.stop() call("stop") w.pose = nil return true end
    function P.tool(m) call("tool") table.insert(w.tools, m) w.comes, w.hand = w.t + 0.1, nil return true end
    function P.grip() call("grip") if w.comes and w.t >= w.comes then w.hand = w.tools[#w.tools] return true end return nil end
    function P.drop() w.drops += 1 w.hand, w.comes = nil, nil return true end
    function P.look() if w.blind then return nil end return w.p, w.h end
    w.hand_ = W.new({ port = P, hint = function(t) w.hint = t or w.hint end, log = function(s) table.insert(w.lines, s) end,
        busy = function() return w.busy == true end })
    w.hand_:tasks({ { key = "a", kind = "repair", title = "Repair", x = 0, y = 1, z = 10.5, seconds = seconds or 10, anim = "hands", steps = steps,
        finish = function() w.finished += 1 end } })
    -- move(t) -> pitch and heading, radians
    function w.run(s, move)
        local n = 0
        for i = 1, math.floor(s / DT + 0.5) do
            if i % 40 == 0 then T.wait(1) end
            w.t += DT
            if move then w.p, w.h = move(w.t) end
            w.hand_:step(DT)
            w.e, w.back = false, false
            if w.finished > 0 then return i * DT end
        end
        return nil
    end
    function w.share() local b = w.hand_:bar() return b and b.share or w.finished end
    w.run(0.1)
    w.e = true
    w.run(DT)
    return w
end
local MOVES = {
    turn = function(t) return 0.15 * math.sin(t * 5.2), 0.15 * math.cos(t * 5.2) end,
    pump = function(t) return 0.2 * math.sin(t * 7), 0.01 * math.sin(t * 3) end,
    scrub = function(t) return 0.01 * math.sin(t * 3), 0.25 * math.sin(t * 7) end,
}
MOVES.strike = MOVES.pump

return { world = world, MOVES = MOVES, DT = DT }
