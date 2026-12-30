-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL fridge: the player uses the fridge of his home. Before one, E: he opens it, takes something, closes it, and drinks or
-- eats it. G changes what he takes. Backspace, a step away, a blow, a car or a menu stops it.
--
--   Fridge.shape(model)   what is known of a fridge: its front, its width, the clips made for it (local files, read only)
--   Fridge.new(o)         the fridges of the home the player is in: step(dt) every tick
--   Fridge.source(app)    the fridges of that home, from VCL's own modules
--   the game itself       vcl_fridge_port
--
-- The rule, as in vcl_handwork: he never stays stuck. He is never frozen, hidden or made hollow; a pose, a thing in his
-- hand and an open door are owed, and asked for until the game gives them up. Each clip, each prop and each way of turning
-- the door may be refused: the next one is tried, and with none of them he still stands there, takes his time, and is free.
--
-- WHAT IS KNOWN OF THE NAMES. Every dictionary and clip below was read in the game's own anim.rpf on 27 Dec 2026, with its
-- length. Seen in game: HAND (the light switches), and TALL, played up to 0.1.0 for 04a from the middle of its front: he went into the shut
-- door and took nothing (28 Dec 2026). In the game's files the clips of a fridge are made for somebody 0.4 to 0.5 m beside its middle, before
-- a door that opens; those of TALL for a hinge on his right, where 04a has it on his left. The clips made for a fridge are all off
-- (Fridge.MADE): on 28 Dec 2026 their door was seen to open in game, him with them not yet. The hinge turns the door instead.
--
-- Metres, z up, radians, as vcl_geometry. A fridge looks along its own -Y, its origin is on the floor at its back.
-- Pure: no game call. Common subset of Luau and Lua 5.1. Tested outside the game.

local G = require("vcl_geometry")

local Fridge = {}
Fridge.__index = Fridge

Fridge.STAND = 1.0          -- a standing person's origin above the floor (as vcl_shell)
Fridge.REACH = 1.5          -- metres to the front of the fridge
Fridge.CONE = 1.0           -- radians: what is further aside is not what he looks at
Fridge.LEVEL = 0.8          -- metres up or down: the same floor
Fridge.BEFORE = 0.55        -- metres between the front and where he stands: his bone is 0.41 m out in the clip HAND, his fingers 0.14 more
Fridge.NEAREST = 0.40       -- metres to the front: nearer than this a pose carries him into it
Fridge.DRIFT = 0.35         -- metres a pose may carry him from his place, on the floor or up and down
Fridge.SHORT = 0.25         -- metres from his place after the walk: he did not get there, and goes on from where he is
Fridge.MADE = false         -- true: the clips made for that very model first, with their door
Fridge.AWAY = 1.2           -- metres from where he stands: he has left
Fridge.PACE = 1.6           -- metres a second, on the way there
Fridge.ARM = 1.0            -- a move key already down when he begins counts only after this
Fridge.SCAN = 0.15          -- seconds between two looks around
Fridge.CHECK = 0.25         -- seconds between two readings of the furniture
Fridge.LOAD = 2.0           -- seconds a set of clips may take to load
Fridge.TRY = 1.0            -- seconds a pose has to be taken by the game
Fridge.HANDED = 0.25        -- seconds after he begins to take it: what he takes comes to his hand
Fridge.CUT = 0.15           -- seconds before the end of a clip that the next one starts: no gap between them
Fridge.SOFT = 0.8           -- seconds he may take to end a pose by himself, then it is cut
Fridge.HINT = 4             -- seconds the "stop" line stays
Fridge.REFUSED = 300        -- seconds before what the game refused is tried again
Fridge.OWED = 0.25          -- seconds between two attempts to give back what is owed
Fridge.PAUSES = { 5, 15, 60 }
Fridge.OPEN = 0.8           -- how far a door goes when it is turned by its joint, 0 to 1
Fridge.SWING = 0.5          -- seconds it takes
Fridge.BODY = 0.30          -- metres from the middle of him to what a leaf may pass: it must not push him
Fridge.BACK = 0.9           -- metres from the front: he steps no farther back to let it pass, the door stays shut instead
Fridge.STEP = 0.8           -- metres a second, for that step
Fridge.LIGHT = { r = 214, g = 232, b = 255, range = 1.8, power = 4 }
Fridge.TEXT = { open = "E   Open the fridge", pick = "G   Take: ", broken = "The fridge does not work", stop = "Backspace - Stop" }

local abs, sqrt, max, min = math.abs, math.sqrt, math.max, math.min
local function flat(ax, ay, bx, by) return sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end

local known = {}

-- The point (x, y) of a fridge's own axes, in the world.
local function world(p, x, y)
    local cs, sn = math.cos(p.h), math.sin(p.h)
    return p.x + x * cs - y * sn, p.y + x * sn + y * cs
end

-- The poses --------------------------------------------------------------------------------------------------------------
-- At the fridge, in order: { name, dict, enter, take, exit, at }, each step { clip, seconds }. The door's twin of a clip is
-- its name with "_fridge". at: where that clip has him stand, metres to the right of the middle, metres before the front.
-- till: the clip is let go there ; hold: seconds the step takes all the same.
local OURS = "gameplay@interaction_prop@ambient@player_fridge@"
-- The hand of the light switches (vcl_wall_use), upper body only: once to the handle, once for what he takes. close: once more for a door that
-- was turned by its hinge.
local HAND = { name = "hand", dict = "gameplay@interaction_doors@partial@unarmed",
    enter = { "r_hand_sweep", 1, till = 0.55, hold = 0.9 }, take = { "r_hand_sweep", 1, till = 0.55, hold = 1.5 },
    close = { "r_hand_sweep", 1, till = 0.55, hold = 0.9 } }
local HOT1B = { name = "hot1b", dict = OURS .. "fridge_nb15b_hot1b_01a@open", at = { -0.38, 0.69 },
    enter = { "enter_rf", 2.667 }, take = { "base_drink", 4.267 }, exit = { "exit", 4.367 } }
local TALL = { name = "tall", dict = OURS .. "fridge_01c@open", at = { -0.49, 0.72 },
    enter = { "enter_rf", 2.067 }, take = { "base_drink", 3.167 }, exit = { "exit", 3.367 } }
local HALF = { name = "half", dict = OURS .. "fridge_half_01b@open", at = { -0.42, 0.66 },
    enter = { "enter_rf", 3.0 }, take = { "base_drink", 2.867 }, exit = { "exit", 2.967 } }
Fridge.SETS = { hot1b = { HOT1B, HAND }, tall = { TALL, HAND }, half = { HALF, HAND } }
Fridge.STILL = { enter = 0.9, take = 1.4, exit = 0.9 }        -- seconds of each step when no pose is taken
Fridge.NOTHING = 0.15                                          -- seconds of the last one when no door is open: nothing to shut, he drinks

-- With the thing in his hand, in order. clips: { clip, seconds } one after the other. jason, lucia: made for that body.
-- scenario: a pose of the game that brings its own thing (ours is put away first), for so many seconds.
local CAN, FOOD = "ambient@iteminteraction@drink@can@righthand@", "ambient@iteminteraction@eat@multibite@"
Fridge.USES = {
    can = {
        { name = "can_jason", dict = CAN .. "male@storyped@mid", jason = true, clips = { { "chug_c", 5.167 } } },
        { name = "can_lucia", dict = CAN .. "female@storyped@mid", lucia = true, clips = { { "chug_c", 5.167 } } },
        { name = "can", dict = CAN .. "male", clips = { { "chug_c", 5.9 } } },
        { name = "drink_idle", dict = "ambient@scenarios@stand@drink@male_a@average@idles@idle_lo", clips = { { "idle_a", 4.667 } } },
        { name = "stand_drink", scenario = "stand_drink", seconds = 7 },
    },
    sandwich = {
        { name = "sandwich_lucia", dict = FOOD .. "sandwich@righthand@female@storyped@1h", lucia = true, clips = { { "chug_b", 5.7 } } },
        { name = "sandwich", dict = FOOD .. "sandwich@righthand@male@1h", clips = { { "bite_a", 1.667 }, { "bite_b", 1.967 }, { "chug_c", 3.3 } } },
        { name = "eat_idle", dict = "ambient@scenarios@stand@eat@handheldfood@sandwich@male_a@average@idles@idle_lo", clips = { { "idle_a", 5.033 } } },
        { name = "stand_eat", scenario = "stand_eat_handheldfood", seconds = 7 },
    },
    apple = {
        { name = "apple", dict = FOOD .. "smallwcore@righthand@male", clips = { { "bite_a", 2.367 }, { "bite_b", 2.0 }, { "bite_c", 3.0 } } },
        { name = "eat_idle", dict = "ambient@scenarios@stand@eat@handheldfood@sandwich@male_a@average@idles@idle_lo", clips = { { "idle_a", 5.033 } } },
        { name = "stand_eat", scenario = "stand_eat_handheldfood", seconds = 7 },
    },
}
-- What there is to take. models: the first the game has (all in the game's list of objects, none seen in a hand yet).
-- heal: the part of his whole health it gives back.
Fridge.ITEMS = {
    { key = "soda", title = "a cold soda", use = "can", heal = 0.05,
        models = { "prop_am_drinkable_ecola_can_01a_open", "prop_am_drinkable_sprunk_can_01a_open", "prop_am_drinkable_ecola_can_01a" } },
    { key = "sandwich", title = "a sandwich", use = "sandwich", heal = 0.10,
        models = { "prop_am_eat_sandwich_sub_01a", "prop_am_eat_sandwich_bagel_01a", "prop_am_food_sandwich_hamcheese_01a" } },
    { key = "apple", title = "an apple", use = "apple", heal = 0.05, models = { "prop_am_eat_apple_01a" } },
}
-- How a thing sits in the hand: { x, y, z, turns } from the hand. Nothing known: they start at zero.
Fridge.GRIPS = {}

-- The fridge -------------------------------------------------------------------------------------------------------------
-- o.port       the game (vcl_fridge_port)
-- o.home()     -> the id of the home the player is in, or nil
-- o.pieces()   -> its fridges: { id, uid, model, x, y, z, h, e (the object) }
-- o.busy()     -> a menu, the edit mode, the tablet or a passage has the player
-- o.taken()    -> E belongs to something else (a door, a work, somebody to talk to), or he sits
-- o.rival(x, y, z, h) -> how much something else wants the E (metres + half the angle, as here), or nil
-- o.broken(id) -> the fridge of this home is out of order
-- o.hint(text or nil, second line or nil, x, y, z), o.log(line)
function Fridge.new(o)
    return setmetatable({ o = o, port = o.port, log = o.log or function() end, clock = 0, list = {}, near = nil, job = nil, owing = nil,
        pick = 1, refused = {}, said = {}, scan_at = 0, check_at = 0, errors = 0, calm = 0, pause_until = 0, quiet_until = 0 }, Fridge)
end

function Fridge:_hint(text, more, at)
    if self.hinted == text and self.hinted_more == more then return end
    if self.o.hint then
        if at then self.o.hint(text, more, at[1], at[2], at[3]) else self.o.hint(text, more) end
    end
    self.hinted, self.hinted_more = text, more
end

-- He is at it, or something is still being taken back.
function Fridge:active() return self.job ~= nil or self.owing ~= nil end
-- Does the E belong to a fridge now? A broken one leaves it: it may be what he came to repair.
function Fridge:has_key() return self:active() or self.near ~= nil and not self.near.broken end

-- The fridge he stands before and looks at: { p, s, cost, at }, or nil.
-- alone: whatever else wants the key there.
function Fridge:_look(x, y, z, h, alone)
    local best = nil
    for _, p in ipairs(self.list) do
        local s = Fridge.shape(p.model)
        local cs, sn = math.cos(p.h), math.sin(p.h)
        local dx, dy = x - p.x, y - p.y
        local lx, ly = dx * cs + dy * sn, -dx * sn + dy * cs
        if ly < -s.front + 0.05 and abs(z - Fridge.STAND - p.z) <= Fridge.LEVEL then
            local fx, fy = world(p, max(-s.half, min(s.half, lx)), -s.front)
            local d = flat(x, y, fx, fy)
            local off = d < 0.1 and 0 or abs(G.delta(math.atan2(-(fx - x), fy - y), h))
            local cost = d + 0.5 * off
            if d <= Fridge.REACH and off <= Fridge.CONE and (not best or cost < best.cost) then
                local ax, ay = world(p, 0, -s.front - 0.05)
                best = { p = p, s = s, cost = cost, at = { ax, ay, p.z + (s.low and 0.6 or 1.2) }, side = max(0.1 - s.half, min(s.half - 0.1, lx)) }
            end
        end
    end
    if not best then return nil end
    local ex, ey = world(best.p, best.side, -best.s.front - 0.25)         -- the part of the front that is nearest to him
    if self.port.ray and flat(x, y, ex, ey) > 0.2 and self.port.ray(x, y, z + 0.4, ex, ey, z + 0.2) ~= nil then return nil end
    if self.o.rival and not alone then
        local other = self.o.rival(x, y, z, h)
        if other and other <= best.cost then return nil end
    end
    best.broken = self.o.broken ~= nil and self.o.broken(best.p.id) == true
    return best
end

-- One game tick. Never raises; true when all went well.
function Fridge:step(dt)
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
    self.errors, self.calm = self.errors + 1, self.clock
    self.pause_until = self.clock + (Fridge.PAUSES[self.errors] or Fridge.PAUSES[#Fridge.PAUSES])
    self:_say("error", "ERROR|" .. (self.job and self.job.stage or "idle") .. "|" .. tostring(err))
    self:release("error")
    return false
end

function Fridge:_tick()
    if self.clock >= self.check_at then
        self.check_at = self.clock + Fridge.CHECK
        self.list = {}
        for _, p in ipairs(self.o.home() and self.o.pieces() or {}) do
            if Fridge.shape(p.model) then self.list[#self.list + 1] = p end
        end
    end
    if self.job then return self:_run() end
    local o, port = self.o, self.port
    if #self.list == 0 or o.busy and o.busy() or o.taken and o.taken() then
        self.near = nil
        return self:_hint(nil)
    end
    local e, g = port.pressed(), port.next()
    local x, y, z, h, who
    if e or g or self.clock >= self.scan_at then
        self.scan_at = self.clock + Fridge.SCAN
        x, y, z, h, who = port.where()
        self.near = x and self:_look(x, y, z, h or 0) or nil
        if self.near then self:_ask("ready", port.ready, Fridge.ways(self.near.s)[1]) end           -- its clips are asked for ahead
    end
    local n = self.near
    if not n then return self:_hint(nil) end
    if n.broken then return self:_hint(Fridge.TEXT.broken, nil, n.at) end
    if g then self.pick = self.pick % #Fridge.ITEMS + 1 end
    if e and self.clock >= self.quiet_until and port.well() then return self:_begin(n, x, y, z, h or 0, who) end
    self:_hint(Fridge.TEXT.open, Fridge.TEXT.pick .. Fridge.ITEMS[self.pick].title, n.at)
end

-- The end ---------------------------------------------------------------------------------------------------------------------
Fridge.HARD = { error = true, unload = true, unwell = true, no_player = true, other = true, away = true, hurt = true, save = true, travel = true }
-- Ends whatever is in progress, now. Safe to call at any time, never raises. why: a word for the log.
function Fridge:release(why)
    local j = self.job
    self.job, self.near = nil, nil
    pcall(self._hint, self, nil)
    if not j then
        if self.owing then self:_settle(true) end
        return
    end
    self.quiet_until = self.clock + 0.5
    if j.posed or j.tooled or j.door then
        self.owing = { stop = j.posed, tool = j.tooled, door = j.door, hard = Fridge.HARD[why], tries = 0, at = 0 }
    end
    if j.light then pcall(self.port.sound, "close", j.p.x, j.p.y, j.p.z + 1) end
    self:_settle(true)
    if why == "done" and self.port.heal then
        local ok, was, now = pcall(self.port.heal, j.item.heal)
        self:_say("health", "HEALTH|" .. (ok and was and tostring(was) .. " to " .. tostring(now) or "not given|" .. tostring(was)))
    end
    pcall(self.log, "VCL|FRIDGE|END|" .. j.p.model .. "|" .. j.item.key .. "|" .. tostring(why) .. "|" .. tostring(j.stage))
end

-- Gives back what is owed, each thing on its own: a call that fails keeps not the others. True when all is done.
function Fridge:_settle(now)
    local w, port = self.owing, self.port
    if not w then return true end
    if not now and self.clock < w.at then return false end
    w.at, w.tries = self.clock + Fridge.OWED, w.tries + 1
    if w.tool then
        local ok, res = pcall(port.drop)
        if ok and res ~= false then w.tool = nil end
    end
    if w.door then
        local ok, res = pcall(port.door_shut, w.door)
        if ok and res ~= false then w.door = nil end
    end
    if w.stop then
        if w.soft then
            local ok, on = pcall(port.playing)
            if ok and not on then w.stop = nil elseif not ok or self.clock - w.soft >= Fridge.SOFT then w.hard = true end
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
    if w.tries >= 120 then w.stop, w.tool, w.door = nil, nil, nil end
    if w.stop or w.tool or w.door then
        if w.tries > 8 then self:_say("owed", "OWED|pose=" .. tostring(w.stop ~= nil) .. "|prop=" .. tostring(w.tool ~= nil) .. "|door=" .. tostring(w.door ~= nil)) end
        return false
    end
    self.owing = nil
    return true
end

-- Another save.
function Fridge:forget()
    self:release("save")
    self.list, self.check_at, self.pick = {}, 0, 1
end
-- The script stops: there is no later tick, so everything is cut and asked for several times. True when all is given back.
function Fridge:unload()
    self:release("unload")
    for _ = 1, 3 do
        if not self.owing then break end
        self.owing.hard = true
        self:_settle(true)
    end
    if self.port.sweep then pcall(self.port.sweep, 1) end
    return self.owing == nil
end

-- VCL's own modules, as Fridge.new asks them ----------------------------------------------------------------------------------
-- app: what vcl_interiors_app returns ; it is only read.
function Fridge.source(app)
    local S = {}
    function S.home() return (app.where()) end
    function S.pieces()
        local id, out = app.where(), {}
        if not id then return out end
        local version = app.interiors:version(id)
        if S.id ~= id or S.version ~= version then
            S.id, S.version, S.items = id, version, {}
            for _, it in ipairs(app.interiors:list(id)) do
                if Fridge.shape(it.model) then S.items[#S.items + 1] = it end
            end
        end
        local room = app.runtime.active[id]
        for _, it in ipairs(S.items) do
            local e = room and room.ents[it.uid]
            -- Still loading, or in the hand of the editor: no fridge.
            if e and e.state == "live" and e.handle and not e.preview then
                out[#out + 1] = { id = id, uid = it.uid, model = it.model, x = it.x, y = it.y, z = it.z, h = it.h, e = e.handle }
            end
        end
        return out
    end
    return S
end

-- Seldom asked for: in vcl_fridge_more, loaded when they are asked for.
-- (what the functions below share with this module)
Fridge._own = { flat = flat, world = world, HAND = HAND }
require("vcl_memory").parts(Fridge, "vcl_fridge_more", { "clear", "aside", "ways", "places", "_say", "_begin", "_stage", "_ask", "_unpose", "_next",
    "_refuse", "_play", "_carried", "_taken", "_door_clip", "_door_watch", "_open", "_shut", "_fetch", "_run", "_enter", "_at_fridge", "_use" })

-- For where he is: in vcl_fridge_near, loaded when they are asked for.
-- (what the functions below share with this module)
Fridge._near = { known = known }
require("vcl_memory").parts(Fridge, "vcl_fridge_near", { "shape", "cost" })

return Fridge
