-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL handwork: the player does a job himself, on the spot. Near the thing a line offers it; E, and he turns to it and
-- works, a tool in his hand when the game has one, while a thin bar fills. Backspace, a step away, a blow, a car or a
-- menu stops it.
--
-- The rule, as in vcl_living: he never stays stuck. Whatever ends the work goes through :release(), and here nothing is
-- taken from him that he would need back: he is never frozen, hidden or made hollow. For a wall he is walked to the line
-- he works from (less than a metre, in the open, never through anything). Only a pose and a tool are
-- owed, and asked for until the game gives them up. The poses are an ornament: none of their names was seen in this
-- game yet, so each is tried and forgotten when refused, and without any the character stands facing the thing while
-- the work goes on. A fault in a pose or a tool never costs him the work.
--
-- o.port (vcl_handwork_port) ; o.hint(text or nil) ; o.say(text) ; o.log(line)
-- o.busy()   -> true while a menu, the phone or the tablet is open
-- o.taken()  (optional) -> true while E belongs to something else (a door, a seat in use)
-- Logic only, no game call. Common subset of Luau and Lua 5.1. Metres, seconds, radians (0 looks along +Y, left positive).

local W = {}
W.__index = W

W.STAND = 1.0           -- a standing person's origin above the floor (as vcl_shell)
W.REACH = 1.6           -- metres, when a task does not say
W.UNDER, W.OVER = 0.6, 2.6      -- metres under and over his feet a thing may be: the same floor
W.SEEN = 0.4            -- metres before the thing that the line of sight stops: it may be the thing itself
W.AWAY = 1.2            -- metres from where he began
W.LEVEL = 0.8           -- metres up or down from there
W.ARM = 1.0             -- a move key already down when he begins counts only after this
W.LOAD = 2.0            -- seconds a set of clips may take to load
W.TRY = 1.5             -- seconds a pose has to be taken by the game
W.SOFT = 0.8            -- seconds he may take to end a pose by himself, then it is cut
W.HINT = 4              -- seconds the "stop" line stays
W.REFUSED = 300         -- seconds before a pose the game refused is tried again
W.OWED = 0.25           -- seconds between two attempts to give back what is owed
W.PAUSES = { 5, 15, 60 }        -- seconds without work after an error, the next, all the others
W.PACE = 1.6            -- metres a second, on the way to the place he works from
W.CLOSE = 0.5           -- metres between him and the side of the thing he works on
W.MIDDLE = 0.75         -- metres between him and its middle, when nothing tells where its side is
W.ROUNDS = 1            -- times the plain clip is played before one of the others (W.MORE)
-- A work done with the movement of the player (task.move): the mouse or the right stick, read as the turn of the game's
-- own camera, radians a second. Under `still` nothing moves forward; from `full` on, the work goes at its full speed.
W.MOVE = { still = 0.12, full = 1.1, smooth = 0.25 }
-- The movements a step of a repair asks for (step.act), read the same way. They are told by their shape, never by their
-- sense: an inverted camera changes nothing. how: said to the player.
--   turn: circles. `full` is the speed of the circles, radians a second (one turn in 1.3 s), under `still` it is no circle.
--   pump, scrub: to and fro along one axis ; one way only counts for `stroke` radians, then he has to come back.
--   strike: a flick there and back is one blow ; a blow is worth `each` seconds of the work.
W.ACTS = {
    turn = { how = "Draw circles with the mouse or the right stick.", full = 4.8, still = 1.2, speed = 0.2, smooth = 0.06, over = 0.3 },
    pump = { how = "Push up and down with the mouse or the right stick.", axis = 1, full = 1.2, still = 0.15, stroke = 0.45 },
    scrub = { how = "Rub side to side with the mouse or the right stick.", axis = 2, full = 1.4, still = 0.15, stroke = 0.6 },
    strike = { how = "Flick up and down with the mouse or the right stick: one flick, one blow.", axis = 1, speed = 0.7, travel = 0.06, each = 1.3 },
}
-- What the work sounds like: { sound, seconds between two of them }. A blow is heard at each blow.
W.SOUNDS = { turn = { "ratchet", 0.42 }, scrub = { "scrub", 0.55 }, pump = { "roller", 0.95 }, plunge = { "plunge", 0.8 } }
W.KEPT = 40             -- tasks begun and left whose progress is remembered

-- The poses, tried in order. scenario: one of the game's. dict, clips, each: clips played one after the other, each so
-- many seconds. jason: made for his body only. own: the game is expected to bring the tool, ours is left out.
local function s(name, own) return { name = name, scenario = name, own = own } end
W.ANIMS = {
    hands = { s("stand_inspect"), s("squat_browse_toolbox"), s("prop_generator_repair") },
    crouch = { s("kneel_inspect"), s("kneel_inspect_ground") },
    tool = { s("stand_hammer_wall", true), s("kneel_hammer_wall", true), s("stand_drill_wall", true) },
    clean = { s("stand_mop_floor", true), s("stand_clean_counter_spraybottle", true), s("stand_clean_window", true) },
    paint = {
        -- Seen in game on 27 Dec 2026: he stays on his spot, both hands before him on a long handle.
        { name = "roller", dict = "scripted@safehouse@tasks@ch1@sfh_hrt_ig2_painting", each = 1.6, jason = true, pole = "prop_am_tool_paintroller_02a",
            clips = { "wall_01_up_down_action_01_jason", "wall_01_up_down_action_02_jason", "wall_01_up_down_action_03_jason" } },
        -- The same on Lucia, whose bones have the same names: the pole follows her hands. NOT seen in game.
        { name = "roller_lucia", dict = "scripted@safehouse@tasks@ch1@sfh_hrt_ig2_painting", each = 1.6, lucia = true, pole = "prop_am_tool_paintroller_02a",
            clips = { "wall_01_up_down_action_01_jason", "wall_01_up_down_action_02_jason", "wall_01_up_down_action_03_jason" } },
        s("stand_clean_window", true),
    },
    talk = {},
    -- For the steps of the repairs (vcl_repair_steps). Clips rather than scenarios: they bring no tool of their own, so the
    -- one in his hand is the one asked for. All are in the game's files ; none was seen in game by VCL yet.
    wrench = {
        { name = "wrench", dict = "scripted@contact@con_mec_work@ig6_activity_tinkering", each = 15, clips = { "wrench_idle_02_mo_shaw" } },
        s("stand_inspect"),
    },
    driver = {
        { name = "driver", dict = "scripted@contact@con_mec_work@ig6_activity_tinkering", each = 3.3, clips = { "screwdriver_idle_mo_shaw" } },
        s("stand_inspect"),
    },
    -- Both hands up: the player's own clips at a lock placed high. NOT seen in game ; refused, he does it as with the driver.
    high = {
        { name = "high", dict = "gameplay@interaction_prop@toolkit@screwdriver@safe_keylock@stand@2h@high", each = 4, clips = { "idle_in", "idle_out" } },
        { name = "driver", dict = "scripted@contact@con_mec_work@ig6_activity_tinkering", each = 3.3, clips = { "screwdriver_idle_mo_shaw" } },
        s("stand_inspect"),
    },
    hammer = {
        { name = "hammer", dict = "ambient@scenarios@stand@hammer@wall@male_a@average@base", each = 4, clips = { "base" } },
        s("stand_hammer_wall", true),
    },
    hammer_low = {
        { name = "hammer_low", dict = "ambient@scenarios@kneel@hammer@ground@male_a@average@idles@idle_lo", each = 9.5, clips = { "idle_a", "idle_b", "idle_c" } },
        s("kneel_hammer_ground", true),
    },
    -- On his knees, his right hand before him and at work: the game's own clip at the rim of a car. Measured in game on 30 Dec 2026: that hand is
    -- 0.47 to 0.55 m before him and goes 0.3 m a second ; in "kneel" it lies on his thigh and does not move, he looked frozen.
    wrench_low = {
        { name = "kneel_work", dict = "ambient@scenarios@vehicle@exterior@car@clean@rims@male_a@average@base", each = 4, clips = { "base" } },
        { name = "kneel_lucia", dict = "ambient@scenarios@kneel@inspect@female_a@average@base", each = 4, clips = { "base" }, lucia = true },
        { name = "kneel", dict = "ambient@scenarios@kneel@inspect@male_a@average@base", each = 5.5, clips = { "base" } },
        s("kneel_inspect"),
    },
    wipe = {
        { name = "wipe", dict = "ambient@scenarios@stand@clean@window@male_a@average@base", each = 4.1, clips = { "base" } },
        s("stand_clean_window", true),
    },
    wipe_low = {
        { name = "kneel_floor_lucia", dict = "ambient@scenarios@kneel@inspect@ground@female_a@average@base", each = 4, clips = { "base" }, lucia = true },
        { name = "kneel_floor", dict = "ambient@scenarios@kneel@inspect@ground@male_a@average@base", each = 4, clips = { "base" } },
        s("kneel_inspect_ground"),
    },
    -- No clip of a plunger was found. The nearest: a hand that wipes a counter, or bent over a lower table, the plunger upright
    -- under it. NOT seen in game.
    plunge = {
        { name = "counter_lucia", dict = "ambient@scenarios@stand@clean@bar@female_a@average@base", each = 3.3, clips = { "base" }, lucia = true },
        { name = "counter", dict = "ambient@scenarios@stand@clean@counter@male_a@average@base", each = 4.5, clips = { "base" } },
        s("stand_inspect"),
    },
    plunge_low = {
        { name = "table", dict = "ambient@scenarios@stand@clean@table@male_a@average@base", each = 4, clips = { "base" } },
        s("stand_inspect"),
    },
    mop = { s("stand_mop_floor", true), s("stand_sweep_withpushbroom", true) },
}
-- What the game has besides the plain clip of a way: played now and then between two rounds of it, so that he is not a machine.
-- { dict, clips = { { clip, seconds } } }, the names and the lengths read in the game's files. One that is refused is left out.
local LOW, SCENE = "@average@idles@idle_lo", "ambient@scenarios@"
W.MORE = {
    hammer = { dict = SCENE .. "stand@hammer@wall@male_a" .. LOW, clips = { { "idle_a", 6.9 }, { "idle_b", 6.233 }, { "idle_c", 9.2 } } },
    wipe = { dict = SCENE .. "stand@clean@window@male_a" .. LOW, clips = { { "idle_a", 4.567 }, { "idle_b", 3.533 } } },
    kneel_work = { dict = SCENE .. "vehicle@exterior@car@clean@rims@male_a" .. LOW, clips = { { "idle_c", 6.467 }, { "idle_b", 5.5 } } },
    kneel = { dict = SCENE .. "kneel@inspect@male_a" .. LOW, clips = { { "idle_a", 10.367 } } },
    kneel_lucia = { dict = SCENE .. "kneel@inspect@female_a" .. LOW, clips = { { "idle_a", 10.5 }, { "idle_b", 6.333 } } },
    kneel_floor_lucia = { dict = SCENE .. "kneel@inspect@ground@female_a" .. LOW, clips = { { "idle_b", 6.667 }, { "idle_c", 6.767 } } },
}
-- The tools, by kind of work. A task may also name a model. How each sits in the hand has to be seen in game: { x, y, z,
-- turns } from the hand, in W.GRIPS, by the name of the pose: each clip turns the bone that holds in its own way.
-- Measured in game on 27 Dec 2026 (tool lab). Zero is right for the hammer, the wrench, the screwdriver and the pliers in their own
-- clips, and for the sponge at a wall: in "wipe" that bone lies flat on the wall, 3 to 6 cm before the hand, and the sponge is
-- 2.5 cm thick from its origin. The brush (0.22 m, its middle at 0, its bristles at -y) is turned to point at the wall, held at the metal.
-- The plunger (0.42 m, its rubber at 0) stands under the hand: seen in game the same day, at a sink and at a toilet.
-- In "kneel_floor" that bone lies on the floor, 0.37 m from the hand, and leans: the brush goes along the fingers, its bristles past
-- their tips, the sponge under them, the plunger from the floor up through the palm. Worked out from those figures, NOT seen.
W.TOOLS = { hands = "prop_am_tool_screwdriver_01a", crouch = "prop_am_tool_wrench_01a", tool = "prop_am_tool_hammer_01a",
    clean = "prop_am_bottle_spray_01a" }
local UNDER = { -0.05, -0.02, -0.37, 0, 0, 0 }
W.GRIPS = {
    prop_am_tool_paintbrush_01a = { wipe = { -0.02, 0, 0.07, math.pi / 2, 0, 0 }, kneel_floor = { 0.075, -0.027, 0.271, 1.081, 2.155, 1.039 } },
    prop_am_cleaner_sponge_01a = { kneel_floor = { 0.075, -0.005, 0.265, 1.081, -0.987, 1.039 } },
    prop_am_plunger_01a = { counter = UNDER, counter_lucia = UNDER, table = UNDER, kneel_floor = { 0.05, -0.01, 0.035, 0, 0, 0 } },
}

local min = math.min

function W.new(o)
    return setmetatable({ o = o, port = o.port, log = o.log or function() end, clock = 0, list = {}, near = nil, job = nil,
        owing = nil, refused = {}, kept = {}, kept_n = 0, errors = 0, fails = 0, calm = 0, pause_until = 0, quiet_until = 0, said = {} }, W)
end

-- What can be done now, replacing what could be before:
--   { key, id, kind, title, x, y, z (the thing), stand (optional), h (optional: the way to look), reach, any_height,
--     seconds, anim, tool, move (optional: it only goes forward while the player moves the mouse or the stick), share (optional: how much is done already),
--     steps (optional: { act, tool, anim, part, say } each, vcl_repair_steps, instead of anim, tool and move),
--     begin = fn() -> true | false, text ; finish = fn() ; stop = fn(share) }
-- stand = { x, y, z, h } is where one works; with x1, y1, x2, y2 it is a whole line (a wall) and reach counts from it.
-- The work in progress goes on whatever the list says as long as its key is in it.
function W:tasks(list)
    local out = {}
    for _, t in ipairs(type(list) == "table" and list or {}) do
        if type(t) == "table" and t.key ~= nil and type(t.x) == "number" and type(t.y) == "number" and type(t.z) == "number" then out[#out + 1] = t end
    end
    self.list = out
end

function W:_hint(text)
    if self.hinted == text then return end
    if self.o.hint then self.o.hint(text) end
    self.hinted = text
end

-- Work is in progress, or something is still being taken back.
function W:active() return self.job ~= nil or self.owing ~= nil end
-- A task is offered: E is for it.
function W:offering() return self.near ~= nil end
-- For the bar: { share (0..1), title, kind }, or nil.
function W:bar()
    local j = self.job
    if not j or not j.paid then return nil end
    return { share = j.share, title = j.task.title, kind = j.task.kind }
end
-- The bar itself, thin, over the place of the hint. D: what the HUD draws with (UI.draw).
W.BAR = { w = 260, h = 6, up = 250, back = { 24, 12, 44, 0.75 }, fill = { 255, 62, 150, 1 } }

-- One game tick. Never raises; returns true when all went well.
function W:step(dt)
    dt = type(dt) == "number" and dt > 0 and dt or 0
    self.clock, self.dt = self.clock + dt, min(dt, 0.5)
    if self.port.sweep then pcall(self.port.sweep, dt) end
    self:_blind()
    if self.owing and not self:_settle(false) then return false end
    if self.clock < self.pause_until then return false end
    local ok, err = pcall(self._tick, self)
    if ok then
        if self.errors > 0 and self.clock - self.calm > 60 then self.errors = 0 end
        return true
    end
    self.errors, self.fails, self.calm = self.errors + 1, self.fails + 1, self.clock
    self.pause_until = self.clock + (W.PAUSES[self.errors] or W.PAUSES[#W.PAUSES])
    if self.fails <= 5 then pcall(self.log, "VCL|HANDWORK|ERROR|" .. (self.job and "work" or "idle") .. "|" .. tostring(err)) end
    self:release("error")
    return false
end
W.tick = W.step         -- the same thing: there is no way to run it without its guard

function W:_tick()
    if self.job then return self:_run() end
    local o, port = self.o, self.port
    if #self.list == 0 or o.busy and o.busy() or o.taken and o.taken() then
        self.near = nil
        return self:_hint(nil)
    end
    local x, y, z, h, who = port.where()
    self.near = x and self:_look(x, y, z, h or 0) or nil
    if not self.near then return self:_hint(nil) end
    self:_hint("E - " .. tostring(self.near.task.title or "Work"))
    if port.pressed() and self.clock >= self.quiet_until and port.well() then self:_begin(self.near, x, y, z, h or 0, who) end
end

-- The view of his hands is over. Asked for again every tick until the game answers: he is never left with it.
function W:_blind()
    if not self.seeing then return end
    local ok, res = pcall(self.port.unwatch)
    if ok and res ~= false then self.seeing = nil end
end
-- Ends whatever is in progress, now. Safe to call at any time, never raises. why: a word for the log.
W.HARD = { error = true, unload = true, unwell = true, no_player = true, other = true, away = true, hurt = true }
function W:release(why)
    local j = self.job
    self.job, self.near = nil, nil
    if j and j.eye then self.seeing = true end
    self:_blind()
    pcall(self._hint, self, nil)
    self.hinted = nil
    if not j then
        if self.owing then self:_settle(true) end
        return
    end
    if j.posed or j.unpose or j.tooled then
        self.owing = { stop = j.posed or j.unpose, hard = W.HARD[why], tool = j.tooled, tries = 0, at = 0 }
    end
    self.quiet_until = self.clock + 0.5
    self:_settle(true)
    local t, done = j.task, why == "done"
    pcall(self.log, string.format("VCL|HANDWORK|END|%s|%s|%d%%", tostring(t.key), tostring(why), math.floor(j.share * 100 + 0.5)))
    if self.kept[t.key] then self.kept[t.key], self.kept_n = nil, self.kept_n - 1 end
    if done then
        -- Not offered again before the caller has said what is left.
        for i, q in ipairs(self.list) do if q.key == t.key then table.remove(self.list, i) break end end
    else
        if self.kept_n >= W.KEPT then self.kept, self.kept_n = {}, 0 end
        self.kept[t.key], self.kept_n = { share = j.share, seconds = j.seconds }, self.kept_n + 1
    end
    local fn = done and t.finish or not done and t.stop or nil
    if fn then
        local ok, err = pcall(fn, not done and j.share or nil)
        if not ok then pcall(self.log, "VCL|HANDWORK|ERROR|" .. (done and "finish" or "stop") .. "|" .. tostring(err)) end
    end
end

-- Gives back what is owed, each thing on its own: a call that fails keeps not the other. True when all is done.
function W:_settle(now)
    local w, port = self.owing, self.port
    if not w then return true end
    if not now and self.clock < w.at then return false end
    w.at, w.tries = self.clock + W.OWED, w.tries + 1
    if w.tool then
        local ok, res = pcall(port.drop)
        if ok and res ~= false then w.tool = nil end
    end
    if w.stop then
        if w.soft then
            -- Asked to end by himself: is it over?
            local ok, on = pcall(port.playing)
            if ok and not on then w.stop = nil elseif not ok or self.clock - w.soft >= W.SOFT then w.hard = true end
        elseif not w.hard then
            local ok, res = pcall(port.stop, false)
            if ok and res ~= false then w.soft = self.clock else w.hard = true end
        end
        if w.stop and w.hard then
            local ok, res = pcall(port.stop, true)
            if ok and res ~= false then w.stop = nil end
        end
    end
    -- Half a minute of refusals: whoever has him now (a cutscene, a death, another character) has ended the pose.
    if w.tries >= 120 then w.stop, w.tool = nil, nil end
    if w.stop or w.tool then
        if w.tries > 8 then self:_say("owed", "OWED|pose=" .. tostring(w.stop ~= nil) .. "|tool=" .. tostring(w.tool ~= nil)) end
        return false
    end
    self.owing = nil
    return true
end

-- The script stops: there is no later tick, so everything is cut and asked for several times. True when all is given back.
function W:unload()
    self:release("unload")
    for _ = 1, 3 do
        if not self.owing then break end
        self.owing.hard = true
        self:_settle(true)
    end
    self:_blind()
    return self.owing == nil
end

-- Seldom asked for: in vcl_handwork_more, loaded when they are asked for.
require("vcl_memory").parts(W, "vcl_handwork_more", { "_say", "spot", "draw", "_look", "_sees", "_begin", "_approach", "_walk", "_stage", "_change",
    "_ornament", "_next", "_refuse", "_other", "_pose", "_tool", "_effort", "_act", "_noise", "_eye", "_run" })

return W
