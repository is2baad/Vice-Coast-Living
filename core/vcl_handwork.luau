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

local Reach = require("vcl_reach")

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
    wrench_low = {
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
local NO_GRIP = { 0, 0, 0, 0, 0, 0 }

local function grip(j)
    local of = W.GRIPS[j.tool]
    return of and j.way and of[j.way.name] or NO_GRIP
end

local abs, sqrt, max, min = math.abs, math.sqrt, math.max, math.min
local function flat(ax, ay, bx, by) return sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end
local function delta(a, b)
    local d = (a - b) % (2 * math.pi)
    return d > math.pi and d - 2 * math.pi or d
end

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

function W:_say(key, line)
    if self.said[key] == line then return end
    self.said[key] = line
    pcall(self.log, "VCL|HANDWORK|" .. line)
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
-- Where the task on offer is, for the prompt (vcl_prompt): x, y, z, or nil.
function W:spot()
    local n = self.near
    if self.job or not n then return nil end
    return n.x, n.y, n.task.z
end
-- For the bar: { share (0..1), title, kind }, or nil.
function W:bar()
    local j = self.job
    if not j or not j.paid then return nil end
    return { share = j.share, title = j.task.title, kind = j.task.kind }
end
-- The bar itself, thin, over the place of the hint. D: what the HUD draws with (UI.draw).
W.BAR = { w = 260, h = 6, up = 250, back = { 24, 12, 44, 0.75 }, fill = { 255, 62, 150, 1 } }
function W:draw(D)
    local b, K = self:bar(), W.BAR
    if not b or not D or not D.rect then return false end
    local x, y = (D.width() - K.w) / 2, D.height() - K.up
    D.rect(x - 2, y - 2, K.w + 4, K.h + 4, K.back)
    if b.share > 0 then D.rect(x, y, K.w * b.share, K.h, K.fill) end
    return true
end

-- How far he is from where the task is done, and the point of it he would face.
local function place_of(t, x, y)
    local st = t.stand
    if type(st) ~= "table" or type(st.x) ~= "number" then return flat(x, y, t.x, t.y), t.x, t.y, t.reach or W.REACH end
    if type(st.x1) == "number" then
        local dx, dy = st.x2 - st.x1, st.y2 - st.y1
        local len = dx * dx + dy * dy
        local k = len > 0 and max(0, min(1, ((x - st.x1) * dx + (y - st.y1) * dy) / len)) or 0
        local px, py = st.x1 + dx * k, st.y1 + dy * k
        -- the same way from the line to the wall all along it
        return flat(x, y, px, py), px + t.x - st.x, py + t.y - st.y, st.reach or t.reach or W.REACH
    end
    return min(flat(x, y, st.x, st.y), flat(x, y, t.x, t.y)), t.x, t.y, st.reach or t.reach or W.REACH
end

-- The task he would do from where he stands: the nearest, the one he looks at first.
function W:_look(x, y, z, h)
    local feet, best, cost = z - W.STAND, nil, nil
    for _, t in ipairs(self.list) do
        local up = t.z - feet
        if t.any_height or up >= -W.UNDER and up <= W.OVER then
            local d, tx, ty, reach = place_of(t, x, y)
            if d <= reach then
                local dx, dy = tx - x, ty - y
                local off = dx * dx + dy * dy < 0.01 and 0 or abs(delta(math.atan2(-dx, dy), h))
                local c = d + 0.5 * off
                if (not cost or c < cost) and self:_sees(t, x, y, feet, tx, ty) then best, cost = { task = t, x = tx, y = ty }, c end
            end
        end
    end
    return best
end
-- No partition between him and the thing. Not asked for a whole wall: a wardrobe before it does not keep one from
-- painting beside it.
function W:_sees(t, x, y, feet, tx, ty)
    if not self.port.ray or t.any_height or t.stand and t.stand.x1 then return true end
    local d = flat(x, y, tx, ty)
    if d < W.SEEN + 0.2 then return true end
    local k, z = (d - W.SEEN) / d, feet + 1.35
    return self.port.ray(x, y, z, x + (tx - x) * k, y + (ty - y) * k, z) == nil
end

-- One game tick. Never raises; returns true when all went well.
function W:step(dt)
    dt = type(dt) == "number" and dt > 0 and dt or 0
    self.clock, self.dt = self.clock + dt, min(dt, 0.5)
    if self.port.sweep then pcall(self.port.sweep, dt) end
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

function W:_begin(near, x, y, z, h, who)
    local t = near.task
    self.near, self.quiet_until = nil, self.clock + 0.5
    self:_hint(nil)
    -- What can fail is asked before the materials are paid.
    local health = self.port.health and self.port.health() or nil
    local ok, yes, text = pcall(t.begin or function() return true end)
    if not ok or yes ~= true then
        if not ok then self:_say("begin", "ERROR|begin|" .. tostring(yes)) end
        if self.o.say then self.o.say(ok and type(text) == "string" and text or "This cannot be done right now.") end
        return
    end
    -- What he had done of it before he left it, unless the caller keeps the count.
    local seconds = max(0.5, tonumber(t.seconds) or 8)
    local was = self.kept[t.key]
    local from = tonumber(t.share) or was and was.seconds == seconds and was.share or 0
    local ways, stand = W.ANIMS[t.anim] or {}, t.stand
    local face = type(stand) == "table" and stand.h or t.h
    if type(face) ~= "number" then
        face = flat(x, y, near.x, near.y) > 0.15 and math.atan2(-(near.x - x), near.y - y) or h
    end
    self.job = { task = t, paid = true, seconds = seconds, share = max(0, min(0.99, from)), t0 = self.clock, x = x, y = y, z = z, who = who,
        h = face, health = health, ways = ways, n = 0, tool = W.TOOLS[t.tool] or (type(t.tool) == "string" and t.tool:find("_") and t.tool) or nil }
    self:_approach(x, y, z, h, near)
    pcall(self.log, "VCL|HANDWORK|BEGIN|" .. tostring(t.key) .. "|" .. tostring(t.anim))
    if type(t.steps) == "table" and t.steps[1] then
        self:_stage(self.job)
    else
        self:_hint((t.move and self.port.look and "Move the mouse or the right stick to paint. " or "") .. "Backspace - Stop")
    end
    if not self.job.walk then self:_ornament(self._next) end
end

-- To the place he works from, turning to the thing on the way. Before a wall: the line one works from, straight ahead of or
-- behind him. Something in the way: he turns where he is, and the long roller, which would go through the wall, is left out.
function W:_approach(x, y, z, h, near)
    local j, t, ray = self.job, self.job.task, self.port.ray
    local px, py = x, y
    if type(t.stand) == "table" and t.stand.x1 then
        px, py = near.x - (t.x - t.stand.x), near.y - (t.y - t.stand.y)
        j.wall = { x = near.x, y = near.y, h = j.h }
    elseif type(t.stand) == "table" and type(t.stand.x) == "number" then
        px, py = t.stand.x, t.stand.y
    else
        -- Straight to it, as far as its side: never back, never past what stands between.
        local far = flat(x, y, near.x, near.y)
        local go = nil
        for _, up in ipairs({ 0.4, 1.0 }) do
            local at = z - W.STAND + up
            local hx, hy
            if ray and far > 0.05 then hx, hy = ray(x, y, at, near.x, near.y, at) end
            if type(hx) == "number" and type(hy) == "number" then go = min(go or far, flat(x, y, hx, hy) - W.CLOSE) end
        end
        go = go or far - W.MIDDLE
        if go > 0.1 then px, py = x + (near.x - x) / far * go, y + (near.y - y) / far * go end
    end
    local far = flat(x, y, px, py)
    if far > 0 and (far < 0.05 or not self.port.stand or not Reach.room(ray, x, y, z, px, py)) then
        if far >= 0.05 then j.wall = nil end
        px, py, far = x, y, 0
    end
    if far == 0 and abs(delta(j.h, h)) <= 0.05 then return end
    if not self.port.stand then return self.port.turn(j.h) end
    j.walk = Reach.path(x, y, h, px, py, j.h, { speed = W.PACE })
    j.walk.z, j.walk.t = z, 0
end
function W:_walk(j)
    local k, there, h = j.walk, nil, nil
    k.t = k.t + self.dt
    j.x, j.y, h, there = Reach.at(k, k.t)
    self.port.stand(j.x, j.y, k.z, h)
    if there then
        j.walk = nil
        self:_ornament(self._next)
    end
end

-- The step the work is at, from its share. True when it is another than before: its line is said, its tool and its pose
-- are the ones of j from now on.
function W:_stage(j)
    local list, sum, n = j.task.steps, 0, 0
    for _, s in ipairs(list) do sum = sum + (tonumber(s.part) or 1) end
    local till = 0
    for i, s in ipairs(list) do
        n, j.from, till = i, till / sum, till + (tonumber(s.part) or 1)
        if j.share < till / sum - 1e-6 then break end
    end
    if n == j.n_step then return false end
    local s = list[n]
    j.n_step, j.step, j.g, j.look = n, s, {}, nil
    j.anim, j.ways, j.tool = s.anim, W.ANIMS[s.anim] or {}, s.tool
    local act = self.port.look and W.ACTS[s.act]
    local count = #list > 1 and " (" .. n .. " / " .. #list .. ")" or ""
    self:_hint(tostring(s.say or j.task.title or "Work") .. count .. ". " .. (act and act.how .. " " or "") .. "Backspace - Stop")
    pcall(self.log, "VCL|HANDWORK|STEP|" .. tostring(j.task.key) .. "|" .. n .. "|" .. tostring(s.act) .. "|" .. tostring(s.tool))
    return true
end
-- From one step to the next: the tool is changed only when it is another one, and so is the pose.
function W:_change(j, tool, anim)
    if j.tool ~= tool or j.pole or j.anim ~= anim and W.GRIPS[tool] then
        if j.tooled then self.port.drop() end
        j.asked, j.held, j.pole = nil, nil, nil
    end
    if j.anim ~= anim or not j.way then
        j.n = 0
        return self:_next(j)
    end
    if j.seen and not j.way.own then self:_tool(j) end
end

-- A pose or a tool that fails is left out: he goes on without.
function W:_ornament(fn)
    local j = self.job
    if not j or j.plain then return end
    local ok, err = pcall(fn, self, j)
    if ok then return end
    j.plain = true
    self:_say("ornament", "PLAIN|" .. tostring(err))
    if j.posed then
        j.unpose = true         -- he may be half way in it
        if pcall(self.port.stop, true) then j.posed, j.unpose = nil, nil end
    end
    if j.held then pcall(self.port.drop) end
end

-- The next pose the game may take, or none: then he stands.
function W:_next(j)
    local port = self.port
    if j.posed then
        port.stop(true)
        j.posed = nil
    end
    while true do
        j.n = j.n + 1
        local way = j.ways[j.n]
        j.way, j.at, j.clip, j.seen, j.other, j.rounds = way, self.clock, 0, nil, nil, nil
        if not way then
            local anim = j.anim or j.task.anim
            self:_say("still/" .. tostring(anim), "STILL|" .. tostring(anim))
            return self:_tool(j)
        end
        if self.clock >= (self.refused[way.name] or 0) and port.fits(way) then break end
    end
    if not j.way.dict then
        j.posed = true          -- before the call: if it fails half way, it is stopped all the same
        if port.start(j.way, nil, j.h) == false then return self:_refuse(j) end
    end
end
function W:_refuse(j)
    self.refused[j.way.name] = self.clock + W.REFUSED
    self:_say("no/" .. j.way.name, "REFUSED|" .. j.way.name)
    return self:_next(j)
end
-- One of the other clips of this way, between two rounds of the plain one. True: it plays.
function W:_other(j)
    local way, port = j.way, self.port
    local more = W.MORE[way.name]
    if not more or self.refused[more.dict] or port.ready(more) ~= true then return false end
    j.rounds = (j.rounds or 0) + 1
    if j.rounds <= W.ROUNDS then return false end
    self.turn = (self.turn or 0) % #more.clips + 1
    local c = more.clips[self.turn]
    j.rounds, j.at, j.posed, j.other = 0, self.clock, true, { each = c[2], dict = more.dict }
    port.start(more, c[1], j.h)
    return true
end
function W:_pose(j)
    local way, port, t = j.way, self.port, self.clock - j.at
    if j.held == nil and j.asked then
        if j.pole then j.held = port.grip(nil, self.dt) else j.held = port.grip(grip(j), self.dt) end
    end
    if j.held and j.pole then port.pole(j.wall.x, j.wall.y, j.wall.h) elseif j.held and port.hold then port.hold() end
    if not way then return end
    if way.dict then
        if j.clip == 0 then
            if not port.ready(way) then
                if t > W.LOAD then return self:_refuse(j) end
                return
            end
        elseif not j.seen then
            if port.playing() then
                j.seen = true
                self:_say("way/" .. way.name, "WAY|" .. way.name)
                self:_tool(j)
            elseif t > W.TRY then
                return self:_refuse(j)
            end
        end
        if j.other then
            local on = port.playing()
            if on and t < j.other.each then return end
            if not on and t < 0.5 then return end
            if not on and t < 1 then
                self.refused[j.other.dict] = self.clock + W.REFUSED
                self:_say("no/" .. j.other.dict, "REFUSED|" .. way.name .. "|other")
            end
            j.other = nil
            j.clip, j.at, j.posed = 1, self.clock, true
            return port.start(way, way.clips[1], j.h)
        end
        if j.seen and t >= way.each and self:_other(j) then return end
        -- A clip shorter than it was thought to be is followed by the next at once.
        if j.clip == 0 or j.seen and (t >= way.each or t > 0.5 and not port.playing()) then
            j.clip, j.at, j.posed = j.clip % #way.clips + 1, self.clock, true
            port.start(way, way.clips[j.clip], j.h)
        end
        return
    end
    if j.seen then return end
    if port.playing() then
        j.seen = true
        self:_say("way/" .. way.name, "WAY|" .. way.name)
        if not way.own then self:_tool(j) end
    elseif t > W.TRY then
        return self:_refuse(j)
    end
end
function W:_tool(j)
    if j.asked then return end
    if j.way and j.way.pole then
        j.tool, j.pole = j.wall and j.way.pole or nil, true
    end
    if not j.tool then return end
    j.asked, j.tooled = true, true
    if self.port.tool(j.tool) == false then j.held = false end
end

-- How much of its full speed the work goes at, 0 to 1: by itself, or with the player's own movement.
function W:_effort(j)
    if j.walk then return 0 end
    if j.step then return self:_act(j) end
    if not j.task.move or not self.port.look or self.dt <= 0 then return 1 end
    local p, h = self.port.look()
    if type(p) ~= "number" or type(h) ~= "number" then return 1 end      -- cannot be read: the work is not lost for it
    local was = j.look
    j.look = { p, h }
    if not was then return 0 end
    local speed = (abs(p - was[1]) + abs(delta(h, was[2]))) / self.dt
    local k = min(1, self.dt / W.MOVE.smooth)
    j.speed = (j.speed or 0) + (min(speed, W.MOVE.full * 2) - (j.speed or 0)) * k
    if j.speed < W.MOVE.still then return 0 end
    return min(1, j.speed / W.MOVE.full)
end

-- The same for a step of a repair: how much of its full speed, and what is added at once (a blow).
function W:_act(j)
    local A, g, dt = W.ACTS[j.step.act], j.g, self.dt
    if not A or not self.port.look or dt <= 0 then return 1, 0 end
    local p, h = self.port.look()
    if type(p) ~= "number" or type(h) ~= "number" then return 1, 0 end
    local was = j.look
    j.look = { p, h }
    if not was then return 0, 0 end
    local dp, dh = p - was[1], delta(h, was[2])
    if j.step.act == "turn" then
        local k = min(1, dt / A.smooth)
        g.vp, g.vh = (g.vp or 0) + (dp / dt - (g.vp or 0)) * k, (g.vh or 0) + (dh / dt - (g.vh or 0)) * k
        local round = 0
        if sqrt(g.vp * g.vp + g.vh * g.vh) > A.speed then
            local way = math.atan2(g.vp, g.vh)
            local d = g.way and delta(way, g.way) or 0
            g.way = way
            if abs(d) < 1.8 then round = d / dt end          -- straight back is no circle
        else
            g.way = nil
        end
        g.rate = (g.rate or 0) + (max(-3 * A.full, min(3 * A.full, round)) - (g.rate or 0)) * min(1, dt / A.over)
        local r = abs(g.rate)
        return r < A.still and 0 or min(1, r / A.full), 0
    end
    local d, side = dp, dh
    if A.axis == 2 then d, side = dh, dp end
    -- One stroke lasts until he comes back by more than a trembling hand does.
    if d * (g.sign or 0) < 0 then
        g.back = (g.back or 0) + abs(d)
        if g.back > 0.015 then g.sign, g.gone, g.back, g.hit = d > 0 and 1 or -1, g.back, 0, false end
    elseif d ~= 0 then
        g.sign, g.gone, g.back = g.sign or (d > 0 and 1 or -1), (g.gone or 0) + abs(d), 0
    end
    if j.step.act == "strike" then
        g.fast = (g.fast or 0) + (abs(d) / dt - (g.fast or 0)) * min(1, dt / 0.05)
        if g.hit or (g.gone or 0) < A.travel or g.fast < A.speed then return 0, 0 end
        g.hit = true
        g.half = not g.half
        if g.half then return 0, 0 end                  -- the hammer is raised ; the way back is the blow
        return 0, A.each / j.seconds
    end
    local speed = (g.gone or 0) <= A.stroke and abs(d) >= 1.5 * abs(side) and abs(d) / dt or 0      -- a circle is no stroke
    g.speed = (g.speed or 0) + (min(speed, A.full * 2) - (g.speed or 0)) * min(1, dt / W.MOVE.smooth)
    return g.speed < A.still and 0 or min(1, g.speed / A.full), 0
end

-- Heard only while the work goes forward. An ornament: a fault in it is nothing.
function W:_noise(j, effort, blow)
    if not self.port.sound then return end
    local name, every = nil, 0
    if (blow or 0) > 0 then
        name = "hammer"
    elseif effort > 0.2 and (j.step or j.task.move) then
        local s = j.step and W.SOUNDS[j.step.act] or not j.step and W.SOUNDS.pump
        if j.step and j.step.act == "pump" then
            local tool = tostring(j.step.tool)
            s = tool:find("plunger") and W.SOUNDS.plunge or tool:find("brush") and W.SOUNDS.pump or nil
        end
        if s then name, every = s[1], s[2] end
    end
    if not name or self.clock < (j.heard or 0) then return end
    j.heard = self.clock + every
    pcall(self.port.sound, name, j.task.x, j.task.y, j.task.z)
end

function W:_run()
    local o, port, j = self.o, self.port, self.job
    local there = false
    for _, t in ipairs(self.list) do if t.key == j.task.key then there = true break end end
    if not there then return self:release("gone") end
    if o.busy and o.busy() then return self:release("busy") end
    local x, y, z, _, who = port.where()
    if not x then return self:release("no_player") end
    if who ~= j.who then return self:release("other") end
    if j.walk then self:_walk(j) x, y = j.x, j.y end
    if not port.well() then return self:release("unwell") end
    if flat(x, y, j.x, j.y) > W.AWAY or abs(z - j.z) > W.LEVEL then return self:release("away") end
    local health = port.health and port.health() or nil
    if Reach.hurt(j.health, health) then return self:release("hurt") end
    j.health = health or j.health
    local moving = port.moving()
    -- He was still walking when he pressed E: that key counts once it has been let go, or held on purpose.
    if not moving or self.clock - j.t0 > W.ARM then j.armed = true end
    if port.cancel() or moving and j.armed then return self:release("cancelled") end
    if self.clock - j.t0 > W.HINT and not j.task.move and not j.step then self:_hint(nil) end
    local effort, blow = self:_effort(j)
    self:_noise(j, effort, blow)
    j.share = min(1, j.share + self.dt / j.seconds * effort + (blow or 0))
    if j.share >= 1 - 1e-9 then j.share = 1 return self:release("done") end
    if j.step then
        local tool, anim = j.tool, j.anim
        if self:_stage(j) then self:_ornament(function(w, k) return w:_change(k, tool, anim) end) end
    end
    if not j.walk then self:_ornament(self._pose) end
end

-- Ends whatever is in progress, now. Safe to call at any time, never raises. why: a word for the log.
W.HARD = { error = true, unload = true, unwell = true, no_player = true, other = true, away = true, hurt = true }
function W:release(why)
    local j = self.job
    self.job, self.near = nil, nil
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
    return self.owing == nil
end

return W
