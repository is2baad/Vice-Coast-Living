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
local Fixtures = require("vcl_fixtures")
local Reach = require("vcl_reach")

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

-- The fridges ------------------------------------------------------------------------------------------------------------
-- { pattern, how far its front is, half its width, set of clips, low, exact, grip, hinge }. Sizes: the catalogue's.
-- hinge: { metres to his right of the middle, metres before its origin, length of the leaf }: the bone of the door in the model (levels.rpf,
-- read on 27 Dec 2026 for 01a, 03a, 04a, half_01b and hot1b ; the same for their variants). nil: not known, that door is not turned.
-- grip: where its handle is, metres to his right of the middle; from the hinge of its door in the model. nil: not known, the middle.
-- exact: the clips of that set were made for this very model: their "_fridge" twins turn its door (they name its bones).
local SHAPES = {
    { "^prop_am_fridge_nb15b_hot1b_01a$", 0.97, 0.45, "hot1b", exact = true, grip = -0.32, hinge = { 0.41, 0.903, 0.86 } },
    { "^prop_am_fridge_01c$", 0.89, 0.44, "tall", exact = true, grip = -0.32, hinge = { 0.41, 0.819, 0.85 } },
    { "^prop_am_fridge_half_01b$", 0.70, 0.30, "half", low = true, exact = true, grip = -0.20, hinge = { 0.23, 0.629, 0.53 } },
    { "^prop_am_fridge_03", 0.89, 0.47, "tall", hinge = { 0.46, 0.797, 0.46 } },
    { "^prop_am_fridge_04", 0.71, 0.39, "tall", grip = 0.28, hinge = { -0.347, 0.619, 0.74 } },
    { "^prop_am_fridge_02", 0.76, 0.33, "tall" }, { "^prop_am_fridge_05", 0.42, 0.51, "tall" },
    { "^prop_am_fridge_chest", 0.99, 0.66, "half", low = true },
    { "^prop_am_fridge_half", 0.70, 0.30, "half", low = true, grip = -0.20, hinge = { 0.23, 0.629, 0.53 } }, { "^prop_am_fridge_wyman", 0.70, 0.30, "half", low = true },
    { "^prop_am_bar_fridge_01", 0.39, 0.62, "half", low = true }, { "^prop_am_bar_fridge_02", 0.62, 0.42, "tall" },
    { "^prop_am_bar_fridge_03", 0.48, 0.22, "half", low = true }, { "^prop_am_bar_fridge_04", 0.65, 0.45, "half", low = true },
    { "^prop_am_bar_fridge_05", 0.36, 0.55, "half", low = true },
    { "^mint_fridge_com_01", 0.87, 0.60, "tall" }, { "^mint_fridge_com_02", 0.66, 0.50, "half", low = true },
    { "^prop_am_fridge_01", 0.90, 0.44, "tall", grip = -0.32, hinge = { 0.41, 0.819, 0.85 } },
    { "", 0.89, 0.44, "tall" },
}
local known = {}
function Fridge.shape(model)
    if type(model) ~= "string" then return nil end
    if known[model] == nil then
        known[model] = false
        if Fixtures.kind(model) == "fridge" then
            for _, s in ipairs(SHAPES) do
                if string.find(model, s[1]) then
                    known[model] = { front = s[2], half = s[3], set = s[4], low = s.low == true, exact = s.exact == true, grip = s.grip, hinge = s.hinge }
                    break
                end
            end
        end
    end
    return known[model] or nil
end

-- The point (x, y) of a fridge's own axes, in the world.
local function world(p, x, y)
    local cs, sn = math.cos(p.h), math.sin(p.h)
    return p.x + x * cs - y * sn, p.y + x * sn + y * cs
end

-- The same, seen from the fridge: metres to his right of its middle, metres before its front.
local function before(p, s, x, y)
    local cs, sn, dx, dy = math.cos(p.h), math.sin(p.h), x - p.x, y - p.y
    return dx * cs + dy * sn, dx * sn - dy * cs - s.front
end

-- Where he is out of the way of the leaf, however far it opens: outside the circle its end goes round. From (side, gap): there already, or
-- a step back, by itself or with one away from the hinge: the places, the best first ; none: too far from the front, or no known hinge.
local function round(s) local q = s.hinge return sqrt(q[3] ^ 2 + (s.front - q[2]) ^ 2) + Fridge.BODY end
function Fridge.clear(s, side, gap)
    return s.hinge ~= nil and flat(side, gap + s.front, s.hinge[1], s.hinge[2]) >= round(s) - 0.01
end
function Fridge.aside(s, side, gap)
    if not s.hinge then return {} end
    if Fridge.clear(s, side, gap) then return { { side, gap } } end
    local out, q, r = {}, s.hinge, round(s)
    for _, by in ipairs({ 0.13, 0, -0.08 }) do
        local x = max(0.1 - s.half, min(s.half - 0.1, side + (side >= q[1] and by or -by)))
        local y = max(gap, sqrt(max(0, r * r - (x - q[1]) ^ 2)) + q[2] - s.front)
        if y <= Fridge.BACK then out[#out + 1] = { x, y } end
    end
    return out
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
-- The ways for a fridge: the clips made for it only on the very model they were made for.
function Fridge.ways(s) return Fridge.MADE and s.exact and Fridge.SETS[s.set] or { HAND } end
-- Where he may stand for it, the best first: metres to the right of the middle, metres before the front.
function Fridge.places(s)
    local out, first = {}, Fridge.ways(s)[1].at
    if first then out[1] = first end
    if s.grip then out[#out + 1] = { max(0.1 - s.half, min(s.half - 0.1, s.grip - 0.12)), Fridge.BEFORE } end      -- his hand is 0.12 m to his right
    -- Then its middle, and its two sides: a wardrobe or a chair may stand before the other half.
    for _, x in ipairs({ 0, s.half, -s.half }) do out[#out + 1] = { x, Fridge.BEFORE } end
    return out
end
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
local NO_GRIP = { 0, 0, 0, 0, 0, 0 }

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

function Fridge:_say(key, line)
    if self.said[key] == line then return end
    self.said[key] = line
    pcall(self.log, "VCL|FRIDGE|" .. line)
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

local function same(a, b)
    return a.e == b.e and a.model == b.model and abs(a.x - b.x) + abs(a.y - b.y) + abs(a.z - b.z) < 0.01 and abs(G.delta(a.h, b.h)) < 0.01
end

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

-- How much it wants the key where he stands (as the switches: metres + half the angle), whatever else is there ; nil: not.
function Fridge:cost(x, y, z, h)
    if self:active() then return 0 end
    if #self.list == 0 then return nil end
    local ok, best = pcall(self._look, self, x, y, z, h, true)
    return ok and best and not best.broken and best.cost or nil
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

function Fridge:_begin(n, x, y, z, h, who)
    local p, s = n.p, n.s
    local item = Fridge.ITEMS[self.pick]
    self.near = nil
    local health = self.port.health()
    local j = { p = p, s = s, item = item, who = who, x = x, y = y, z = z, h = p.h, t0 = self.clock, health = health, n = 0, ways = Fridge.ways(s), light = false }
    self.job = j
    self:_hint(Fridge.TEXT.stop, nil, n.at)
    -- Before its handle, or its middle, where there is room for him ; else he turns to it from where he is.
    local tx, ty
    for _, at in ipairs(Fridge.places(s)) do
        local ax, ay = world(p, at[1], -s.front - at[2])
        if Reach.room(self.port.ray, x, y, z, ax, ay, true) then tx, ty = ax, ay break end
    end
    if not tx then
        tx, ty = x, y
        local fx, fy = world(p, 0, -s.front)
        j.h = math.atan2(-(fx - x), fy - y)
    end
    j.walk = Reach.path(x, y, h, tx, ty, j.h, { speed = Fridge.PACE })
    local side, gap = before(p, s, tx, ty)
    pcall(self.log, string.format("VCL|FRIDGE|BEGIN|%s|%s|walk=%.2f|side=%.2f|gap=%.2f", p.model, item.key, j.walk.far, side, gap))
    self:_stage("walk")
end

function Fridge:_stage(name)
    self.job.stage, self.job.at = name, self.clock
end

-- A call of the game that is only an ornament: when it fails the scene goes on without it.
function Fridge:_ask(what, fn, ...)
    local ok, res = pcall(fn, ...)
    if ok then return res end
    self:_say("ask/" .. what, "FAILED|" .. what .. "|" .. tostring(res))
    return false
end

-- The poses of the scene -----------------------------------------------------------------------------------------------------
-- A clip is asked to end and the next one blends in; a scenario is cut. He stays "posed" for release, which makes sure.
function Fridge:_unpose(j)
    if j.posed then self:_ask("stop", self.port.stop, j.scenario == true) end
end
-- The next way he may take of j.ways, or none. Then the stage "load", which waits for its clips.
function Fridge:_next()
    local j = self.job
    self:_unpose(j)
    if j.door and j.door.kind == "clip" and self:_ask("door_stop", self.port.door_shut, j.door) ~= false then j.door = nil end
    j.way, j.seen = nil, nil
    while j.ways[j.n + 1] do
        j.n = j.n + 1
        local way = j.ways[j.n]
        if self.clock >= (self.refused[way.name] or 0) and (j.held or j.stage ~= "use" or way.scenario) and self:_ask("fits", self.port.fits, way) then
            j.way = way
            break
        end
    end
    j.wait = self.clock
    if j.using then return self:_stage("use") end
    self:_stage("load")
end
function Fridge:_refuse(why)
    local way = self.job.way
    self.refused[way.name] = self.clock + Fridge.REFUSED
    self:_say("no/" .. way.name, "REFUSED|" .. way.name .. "|" .. why)
    self:_next()
end
function Fridge:_play(clip)
    local j = self.job
    j.posed, j.seen, j.clip_at, j.clip, j.scenario = true, nil, self.clock, clip, j.way.scenario ~= nil
    return self:_ask("start", self.port.start, j.way, clip, j.h) ~= false
end
-- The pose carries him into the fridge, or off: it is cut, he is put back, and the scene goes on without it.
function Fridge:_carried(x, y, z)
    local j = self.job
    if not (j.way and j.posed) then return false end
    local side, gap = before(j.p, j.s, x, y)
    local off = flat(x, y, j.x, j.y)
    local into = gap < j.nearest and abs(side) < j.s.half + 0.3
    if not into and off <= Fridge.DRIFT and abs(z - j.z) <= Fridge.DRIFT then return false end
    self.refused[j.way.name] = self.clock + Fridge.REFUSED
    self:_say("no/" .. j.way.name, string.format("REFUSED|%s|carries him|side=%.2f|gap=%.2f|off=%.2f|up=%.2f", j.way.name, side, gap, off, z - j.z))
    self:_ask("stop", self.port.stop, true)
    self.port.stand(j.x, j.y, j.z, j.h)
    if j.using then j.on = nil self:_next() else j.way, j.seen, j.till = nil, true, nil end
    return true
end
-- Did the game take the pose just asked? true, false, or nil: not known yet.
function Fridge:_taken()
    local j = self.job
    if j.seen then return true end
    if self:_ask("playing", self.port.playing) then
        j.seen = true
        self:_say("way/" .. j.way.name, "WAY|" .. j.way.name .. "|" .. tostring(j.clip or j.way.scenario))
        return true
    end
    if self.clock - j.clip_at > Fridge.TRY then return false end
    return nil
end

-- The door -------------------------------------------------------------------------------------------------------------------
-- kind "clip": the game's own clip of that very model, played on the fridge together with his. kind "joint": the hinge of
-- the model is turned bit by bit. Neither: the door stays shut, and nothing pretends otherwise.
function Fridge:_door_clip(clip)
    local j = self.job
    local no = "door/" .. j.p.model .. "/clip"
    if not (j.way and j.way.at) or self.refused[no] or not clip then return false end
    local d = { kind = "clip", e = j.p.e, dict = j.way.dict, clip = clip .. "_fridge", at = self.clock }
    j.door = d                  -- before the call: half done, it is stopped all the same
    if self:_ask("door_play", self.port.door_play, d.e, d.dict, d.clip) == false then
        self.refused[no] = true
        if self:_ask("door_stop", self.port.door_shut, d) ~= false then j.door = nil end
        return false
    end
    return true
end
function Fridge:_door_watch()
    local j = self.job
    local d = j.door
    if not d then return end
    local no = "door/" .. j.p.model .. "/" .. d.kind
    if d.kind == "clip" then
        if d.seen or self.refused[no] then return end
        if self:_ask("door_playing", self.port.door_playing, d.e, d.dict, d.clip) then
            d.seen = true
            self:_say(no, "DOOR|" .. j.p.model .. "|clip|playing")
        elseif self.clock - d.at > Fridge.TRY then
            self.refused[no] = true
            self:_say(no, "DOOR|" .. j.p.model .. "|clip|refused")
            if self:_ask("door_stop", self.port.door_shut, d) ~= false then j.door = nil end
        end
        return
    end
    -- He steps out of its way first ; where he does not get there it stays shut.
    if d.step then
        local h, there
        j.x, j.y, h, there = Reach.at(d.step, self.clock - d.at)
        self:_ask("shift", self.port.shift, j.x, j.y, j.z)
        if there then d.step, d.at = nil, self.clock end
        return
    end
    if d.ratio == 0 and d.to > 0 and not Fridge.clear(j.s, before(j.p, j.s, j.rx, j.ry)) then
        if self.clock - d.at > 0.3 then
            self:_say(no, "DOOR|" .. j.p.model .. "|joint|he is in its way")
            j.door = nil
        end
        return
    end
    if d.ratio == d.to then return end
    local by = self.dt / Fridge.SWING * Fridge.OPEN
    d.ratio = d.to > d.ratio and min(d.to, d.ratio + by) or max(d.to, d.ratio - by)
    if self:_ask("door_turn", self.port.door_turn, d.e, d.joint, d.ratio) == false then
        self.refused[no] = true
        if self:_ask("door_stop", self.port.door_shut, d) ~= false then j.door = nil end
    elseif d.ratio == d.to and d.to > 0 then
        self:_say(no, "DOOR|" .. j.p.model .. "|joint " .. tostring(d.joint) .. "|asked=" .. d.to .. "|read=" .. tostring(self:_ask("door_ratio", self.port.door_ratio, d.e, d.joint)))
    end
end
-- Room for him at (x, y), and nothing between: as Reach.room, and all round him (a corner of a worktop passes between its four rays).
local function room(ray, j, x, y)
    if not Reach.room(ray, j.rx, j.ry, j.z, x, y, true) then return false end
    for i = 0, ray and 7 or -1 do
        local a = i * math.pi / 4
        for _, up in ipairs({ 0.4, 1.2 }) do
            local at = j.z - Fridge.STAND + up
            if ray(x, y, at, x + math.cos(a) * 0.3, y + math.sin(a) * 0.3, at) ~= nil then return false end
        end
    end
    return true
end
-- The moment the door gives: its light, its sound, and its hinge when no clip does it.
function Fridge:_open()
    local j = self.job
    if j.light then return end
    j.light = true
    self:_ask("sound", self.port.sound, "open", j.p.x, j.p.y, j.p.z + 1)
    local no = "door/" .. j.p.model .. "/joint"
    if j.door or self.refused[no] then return end
    local joint = self:_ask("door_joint", self.port.door_joint, j.p.e)
    if type(joint) ~= "number" then
        self.refused[no] = true
        return self:_say(no, "DOOR|" .. j.p.model .. "|joint|none")
    end
    local tx, ty
    for _, at in ipairs(self.port.shift and Fridge.aside(j.s, before(j.p, j.s, j.rx, j.ry)) or {}) do
        local ax, ay = world(j.p, at[1], -j.s.front - at[2])
        if flat(ax, ay, j.rx, j.ry) < 0.02 or room(self.port.ray, j, ax, ay) then tx, ty = ax, ay break end
    end
    if not tx then return self:_say(no, "DOOR|" .. j.p.model .. "|joint " .. joint .. "|no room for it to open") end
    j.door = { kind = "joint", e = j.p.e, joint = joint, ratio = 0, to = Fridge.OPEN, at = self.clock,
        step = Reach.path(j.rx, j.ry, j.h, tx, ty, j.h, { speed = Fridge.STEP }) }
end
function Fridge:_shut()
    local j = self.job
    if not j.light then return end
    if j.door and j.door.kind == "joint" then
        j.door.to = 0
        if j.door.ratio > 0 then return end
    end
    j.light = false
    self:_ask("sound", self.port.sound, "close", j.p.x, j.p.y, j.p.z + 1)
    if j.door and self:_ask("door_stop", self.port.door_shut, j.door) ~= false then j.door = nil end
end

-- What he takes --------------------------------------------------------------------------------------------------------------
function Fridge:_fetch()
    local j = self.job
    if j.held ~= nil then return end
    if not j.model then
        for _, m in ipairs(j.item.models) do
            if not self.refused[m] then
                j.model, j.tooled = m, true             -- before the call, as the pose
                if self:_ask("tool", self.port.tool, m) == true then return end
                self.refused[m] = true
                self:_say("prop/" .. m, "PROP|" .. m .. "|refused")
                j.model = nil
            end
        end
        j.held = false
        return
    end
    local got = self:_ask("grip", self.port.grip, Fridge.GRIPS[j.model] or NO_GRIP, self.dt)
    if got == nil then return end
    j.held, j.got = got == true, got == true
    self:_say("prop/" .. j.model, "PROP|" .. j.model .. "|" .. (j.held and "in his hand" or "did not come"))
end

-- The scene, one tick -----------------------------------------------------------------------------------------------------------
function Fridge:_run()
    local o, port, j = self.o, self.port, self.job
    local there = false
    for _, p in ipairs(self.list) do if p.id == j.p.id and p.uid == j.p.uid and same(p, j.p) then there = true end end
    if not there then return self:release("gone") end
    if o.busy and o.busy() then return self:release("busy") end
    local x, y, z, _, who = port.where()
    if not x then return self:release("no_player") end
    if who ~= j.who then return self:release("other") end
    if not port.well() then return self:release("unwell") end
    local health = port.health()
    if Reach.hurt(j.health, health) then
        local side, gap = before(j.p, j.s, x, y)
        pcall(self.log, string.format("VCL|FRIDGE|HURT|%.1f to %.1f|side=%.2f|gap=%.2f", j.health, health, side, gap))
        return self:release("hurt")
    end
    j.health = health or j.health
    local moving = port.moving()
    -- He was still walking when he pressed E: that key counts once it has been let go, or held on purpose.
    if not moving or self.clock - j.t0 > Fridge.ARM then j.armed = true end
    if port.cancel() or moving and j.armed then return self:release("cancelled") end
    if o.broken and not j.using and o.broken(j.p.id) then return self:release("broken") end
    if self.clock - j.t0 > Fridge.HINT then self:_hint(nil) end
    local t = self.clock - j.at

    if j.stage == "walk" then
        local h, there
        j.x, j.y, h, there = Reach.at(j.walk, t)
        port.stand(j.x, j.y, j.z, h)
        if there then self:_next() end
        return
    end
    if not j.nearest then
        -- Where he really is after the walk.
        local off = flat(x, y, j.x, j.y)
        if off > Fridge.SHORT then
            self:_say("short", string.format("SHORT|%.2f", off))
            j.x, j.y = x, y
        end
        j.nearest = min(Fridge.NEAREST, select(2, before(j.p, j.s, j.x, j.y)) - 0.1)
    end
    if flat(x, y, j.x, j.y) > Fridge.AWAY or abs(z - j.z) > Fridge.LEVEL then return self:release("away") end
    j.rx, j.ry = x, y
    if self:_carried(x, y, z) then return end
    self:_door_watch()
    if j.held and port.hold then self:_ask("hold", port.hold) end
    if j.light then
        local lx, ly = world(j.p, 0, -j.s.front - 0.1)
        local L = Fridge.LIGHT
        self:_ask("light", port.light, lx, ly, j.p.z + (j.s.low and 0.5 or 1.2), L.r, L.g, L.b, L.range, L.power)
    end

    if j.stage == "load" then
        if j.way then
            local ready = self:_ask("ready", port.ready, j.way)
            if not ready then
                if t > Fridge.LOAD then self:_refuse("not loaded") end
                return
            end
        else
            self:_say("still", "STILL|" .. j.p.model)
        end
        return self:_enter("enter")
    elseif j.stage == "enter" or j.stage == "take" or j.stage == "exit" then
        return self:_at_fridge(t)
    elseif j.stage == "use" then
        return self:_use(t)
    end
end

function Fridge:_enter(stage)
    local j = self.job
    local step = j.way and (j.way[stage] or stage == "exit" and j.door and j.door.kind == "joint" and j.way.close or nil)
    j.time, j.till = step and (step.hold or step[2]) or stage == "exit" and not j.door and Fridge.NOTHING or Fridge.STILL[stage], step and step.till
    self:_stage(stage)
    if not step then
        j.seen = true
        return self:_unpose(j)
    end
    if not self:_play(step[1]) then
        if stage == "enter" then return self:_refuse("start failed") end
    end
    self:_door_clip(step[1])
end
function Fridge:_at_fridge(t)
    local j = self.job
    if j.way and not j.seen and self:_taken() == false then
        if j.stage == "enter" then return self:_refuse("not played") end
        j.seen = true                       -- the first clip was taken: this one is only skipped
        self:_say("skip/" .. j.way.name .. j.stage, "SKIPPED|" .. j.way.name .. "|" .. j.stage)
    end
    -- His hand is back: nothing of the clip after that.
    if j.till and j.seen and t >= j.till then
        j.till = nil
        self:_unpose(j)
    end
    local share = t / j.time
    if j.stage == "enter" then
        if share >= 0.5 then self:_open() end
        if t >= j.time - Fridge.CUT then
            if not j.seen then return self:_refuse("not played") end        -- a clip shorter than the wait for it
            self:_open()
            -- A hinge takes its time: nothing is taken through a shut door.
            local d = j.door
            if d and d.kind == "joint" and d.ratio < d.to and t < j.time + 2 then return end
            self:_enter("take")
        end
    elseif j.stage == "take" then
        if t >= Fridge.HANDED then self:_fetch() end
        if t >= j.time - Fridge.CUT then self:_enter("exit") end
    else
        self:_fetch()
        -- A door that a clip closes is shut when the clip is over.
        if share >= 0.5 and not (j.door and j.door.kind == "clip") then self:_shut() end
        -- A hinge takes its time ; one that does not shut is left to release, which goes on asking.
        if t >= j.time and (not (j.door and j.door.kind == "joint") or t > j.time + 2) then
            self:_shut()
            if j.held == nil then return end                -- on its way: the port gives up by itself after a few seconds
            j.using, j.ways, j.n, j.stage = true, Fridge.USES[j.item.use], 0, "use"
            self:_next()
        end
    end
end

function Fridge:_use(t)
    local j, port = self.job, self.port
    local way = j.way
    if not way then return self:release(j.got and "done" or "nothing") end
    if not j.on then
        if not self:_ask("ready", port.ready, way) then
            if self.clock - j.wait > Fridge.LOAD then self:_refuse("not loaded") end
            return
        end
        if way.scenario then
            -- It brings its own thing.
            if j.tooled and self:_ask("drop", port.drop) ~= false then j.tooled = nil end
            j.held = false
        end
        j.on = 1
        self:_stage("use")
        if not self:_play(way.clips and way.clips[1][1] or nil) then j.on = nil self:_refuse("start failed") end
        return
    end
    if self:_taken() == false then
        if j.on == 1 then j.on = nil return self:_refuse("not played") end
        j.seen = true
    end
    local last = way.scenario ~= nil or j.on >= #way.clips
    local time = way.scenario and way.seconds or way.clips[j.on][2] - (last and 0 or Fridge.CUT)
    if t < time then return end
    if last then return self:release("done") end
    j.on = j.on + 1
    self:_stage("use")
    self:_play(way.clips[j.on][1])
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

return Fridge
