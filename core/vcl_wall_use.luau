-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL wall use: the character puts his hand to something on a wall (a light switch, a blind), and what the light switches
-- and the blinds have in common. vcl_switch and vcl_blinds use it; the game is behind their port (vcl_wall_port).
--
-- One gesture: he is brought before the thing in a few tenths of a second, plays a clip of the game once, and what he came
-- for happens when his hand is farthest out. Whatever goes wrong (no clip, something in the way), it happens at once and
-- he simply stands: the light never depends on the picture. He is never frozen: moving ends the clip.
--
-- The clips are named in the game's files (ragetools/vi-data, clip_interaction_prop.json, build 1.0.2.1). flat_hand, pull_down and push_up were seen
-- working in game; the buttons were not used by VCL. Where a clip puts the hand is not known, so it is MEASURED while it plays: the next time he stands where the
-- hand meets the plate. The measure is in the log (VCL|SWITCH|HAND|...), to be written in WAYS one day.
-- Common subset of Luau and Lua 5.1.

local G = require("vcl_geometry")
local Reach = require("vcl_reach")

local U = {}
U.__index = U

local PROP = "gameplay@interaction_prop@ambient@"
local BUTTON = PROP .. "button_press_wall@default@stand@left@rh@"
-- name, dict, clips { the one to play }, len (seconds, from the game's files), ahead: metres from the wall he stands at,
-- side: how far to his right the thing is. ahead and side are first guesses, corrected by the measure.
local function way(name, dict, clip, len)
    return { name = name, dict = dict, clips = { clip }, len = len, ahead = 0.55, side = 0.15 }
end
-- The clip the game has for a light switch ("...button_switch_light@partial...", front_0) is not used: played alone it raises neither hand
-- (measured in game on 27 Dec 2026, both hands: 0.09 to 0.14 m before him all along). This one is the hand that pushes a door aside,
-- upper body only: 0.41 m out after 0.15 s, 0.39 m out, 0.11 m to his right and 1.18 m up at 0.28 s. till: it is let go there.
local function flat_hand() return { name = "flat_hand", dict = "gameplay@interaction_doors@partial@unarmed", clips = { "r_hand_sweep" }, len = 1, ahead = 0.45,
    side = 0.12, palm = 0.06, touch = 0.28, till = 0.55 } end
-- out: metres from him to his hand, touch: the second it is farthest (both measured in game). In the game's files the lever turns from 0.2 to 0.6 s
-- and the rest of the clip only waits: till, he is let go.
local function lever(name, dir, clip, len, out, touch) return { name = name, dict = PROP .. "lever_electric_box@default@stand@rh@high@" .. dir,
    clips = { clip }, len = len, ahead = out + 0.1, side = 0.1, palm = 0.1, touch = touch, till = 1.1 } end
U.WAYS = {
    on = { flat_hand(), way("button", BUTTON .. "mid", "lf_base", 2.467) },
    off = { flat_hand(), way("button", BUTTON .. "mid", "lf_base", 2.467) },
    -- The gesture of the light switch: his hand goes to the edge of the window, and the blind follows. Up to 0.1.0 a clip of a mission was
    -- played first (scripted@story@air_gang@ig3_open_curtains, win_01_open_curtain_jason): in the game's own file his pelvis is 0.46 m too low
    -- for its first 0.8 s, then he gets up, turns and goes 0.7 m aside. Seen in game: he drops to the floor and stands up again. Never again.
    -- Now: the lever of a wall cabinet, up to raise and down to lower. Played before a wall in game on 28 Dec 2026 (Lucia): he stands straight, the
    -- hand is 1.35 and 1.37 m up. If the game does not play it: the hand of the light switch, as before.
    raise = { lever("push_up", "up", "rf_base", 5.967, 0.49, 0.5), flat_hand(), way("button_high", BUTTON .. "high", "lf_base", 2.467), way("button", BUTTON .. "mid", "lf_base", 2.467) },
    lower = { lever("pull_down", "down", "lf_base", 5.433, 0.53, 0.3), flat_hand(), way("button_high", BUTTON .. "high", "lf_base", 2.467), way("button", BUTTON .. "mid", "lf_base", 2.467) },
}
U.STAND = 1.0           -- the player's origin above the floor
U.LOAD = 1.2            -- seconds a clip may take to load; after that the next one, or none
U.WALK = 1.6            -- metres a second, to his place
U.FAR = 1.3             -- metres: farther than this from his place he is not moved
U.TOUCH = 0.45          -- share of the clip at which it happens when the hand cannot be read
U.EARLY = 0.35          -- seconds during which a key still held does not end the clip
U.DRIFT = 0.35          -- metres a clip may carry him from his place: a gesture of the hand carries nobody
U.DROP = 0.25           -- metres up or down
U.SINK = 0.2            -- metres his pelvis may go down from where it was when the gesture began. Never a fixed height: Lucia stands with it at 0.78 m,
                        -- the hand of the light switch lowers it by 0.05, the clip that threw him to the floor by 0.46.
U.PALM = 0.14           -- metres from the bone of the hand to the tip of the fingers
U.OUT = 0.25            -- metres: a hand that never goes farther out than this did not reach for anything

local sqrt, abs, max, min, sin, cos = math.sqrt, math.abs, math.max, math.min, math.sin, math.cos
local function clamp(v, a, b) return max(a, min(b, v)) end

-- port: vcl_wall_port ; say(line): a line of the log, without its start
function U.new(port, say)
    return setmetatable({ port = port, say = say or function() end, job = nil, clock = 0, learned = {}, refused = {}, owing = false }, U)
end
function U:active() return self.job ~= nil end

-- The way somebody looks who faces a wall whose shown side looks along nx, ny; also the heading of a plate on that wall
-- (the front of the game's plates is their -Y).
function U.facing(nx, ny) return math.atan2(nx, -ny) end

local function fits(self, w)
    return not self.refused[w.name]
end
-- The clips of `kind` asked for ahead of time: he is near.
function U:warm(kind)
    if self.job then return end
    for _, w in ipairs(U.WAYS[kind] or {}) do
        if fits(self, w) then pcall(self.port.ready, w) return end
    end
end

-- spot: { x, y (the point he touches), z (the floor), nx, ny (from the wall into the room) } ; act(): what happens at the touch
function U:begin(kind, spot, act)
    if self.job or self.owing then return false end
    self.job = { kind = kind, spot = spot, act = act, n = 0, state = "next", t = 0, health = self.port.health and self.port.health() or nil }
    return true
end

function U:_touch()
    local j = self.job
    if not j or j.touched then return end
    j.touched = true
    if j.act then j.act() end
end

-- The game has the player again. hard: at once (he is hit, the script stops); else the clip fades.
function U:_free(hard)
    local ok, done = pcall(self.port.stop, hard)
    self.owing = not ok or done == false
    self.owe_at = self.clock + 0.5
end
function U:release(why)
    local j = self.job
    self.job = nil
    if j and (j.state == "play" or j.state == "end") then self:_free(true) end
    if j then pcall(self.say, "STOP|" .. tostring(why)) end
end

-- Where he must stand for this clip.
local function place(self, w, s)
    local k = self.learned[w.name] or w
    local h = U.facing(s.nx, s.ny)
    local rx, ry = cos(h), sin(h)
    return s.x + s.nx * k.ahead - rx * k.side, s.y + s.ny * k.ahead - ry * k.side, h
end

local function next_way(self, j)
    j.n, j.t = j.n + 1, 0
    j.way = U.WAYS[j.kind][j.n]
    if not j.way then
        pcall(self.say, "CLIP|none|" .. j.kind)
        self:_touch()
        self.job = nil
        return
    end
    j.state = fits(self, j.way) and "load" or "next"
end

local function start(self, j)
    local x, y, z, h = self.port.where()
    if not x then return self:release("no player") end
    local sx, sy, sh = place(self, j.way, j.spot)
    local far = sqrt((sx - x) ^ 2 + (sy - y) ^ 2)
    local blocked = far > U.FAR
    if not blocked then blocked = not Reach.room(self.port.ray, x, y, z, sx, sy) end
    if blocked then
        pcall(self.say, string.format("NO_ROOM|%.2f", far))
        self:_touch()
        self.job = nil
        return
    end
    j.x, j.y, j.z, j.h = sx, sy, z, sh
    j.path, j.state, j.t = Reach.path(x, y, h or sh, sx, sy, sh, { speed = U.WALK }), "walk", 0
end

-- How high his pelvis is, or nil.
local function pelvis(self)
    if not self.port.pelvis then return nil end
    local ok, z = pcall(self.port.pelvis)
    return ok and type(z) == "number" and z or nil
end

local function walk(self, j)
    local x, y, h, there = Reach.at(j.path, j.t)
    self.port.stand(x, y, j.z, h)
    if not there then return end
    j.state, j.t, j.pelvis = "play", 0, pelvis(self)
    if self.port.start(j.way, j.way.clips[1], j.h) == false then return self:release("no player") end
end

-- The hand, seen from where he stands: how far out, how far to his right, how high above the floor.
local function reach(self, j)
    if not self.port.hand then return nil end
    local ok, x, y, z = pcall(self.port.hand)
    if not ok or type(x) ~= "number" then return nil end
    local dx, dy = x - j.x, y - j.y
    return -dx * sin(j.h) + dy * cos(j.h), dx * cos(j.h) + dy * sin(j.h), z - (j.z - U.STAND)
end

local function finish(self, j, hard)
    self:_touch()
    self:_free(hard)
    local b = j.best
    if b and b.out <= U.OUT and not j.cut then
        -- It was played, and no hand went out: not again.
        self.refused[j.way.name] = true
        pcall(self.say, string.format("REFUSED|%s|no hand goes out|%.2f", j.way.name, b.out))
    end
    if b and b.out > U.OUT and not j.cut then
        local w = j.way
        if not self.learned[w.name] then
            pcall(self.say, string.format("HAND|%s|out=%.2f|right=%.2f|up=%.2f|at=%.2f", w.name, b.out, b.right, b.up, b.at))
        end
        self.learned[w.name] = { ahead = clamp((j.out or b.out) + (w.palm or U.PALM), 0.35, 0.9), side = clamp(j.right or b.right, -0.5, 0.5) }
    end
    self.job = nil
end

local function play(self, j)
    local w = j.way
    local on = self.port.playing() == true
    if on and not j.seen then
        j.seen = true
        if not self.accepted then self.accepted = {} end
        if not self.accepted[w.name] then
            self.accepted[w.name] = true
            pcall(self.say, "CLIP|" .. w.name .. "|" .. w.clips[1])
        end
    end
    if not j.seen then
        if j.t < 0.5 then return end
        -- The game took the order and plays nothing: another clip.
        self.refused[w.name] = true
        pcall(self.say, "REFUSED|" .. w.name .. "|not played")
        self:_free(false)
        j.state = "next"
        return
    end
    local x, y, z = self.port.where()
    local moves = x and (sqrt((x - j.x) ^ 2 + (y - j.y) ^ 2) > U.DRIFT or abs(z - j.z) > U.DROP)
    local low = not moves and j.pelvis and pelvis(self)
    if moves or low and j.pelvis - low > U.SINK then
        -- This clip walks him away, or puts him on the floor: he is put back, and it is not used again.
        self.refused[w.name] = true
        pcall(self.say, "REFUSED|" .. w.name .. (moves and "|moves him" or string.format("|goes down %.2f", j.pelvis - low)))
        j.cut = true
        finish(self, j, true)
        self.port.stand(j.x, j.y, j.z, j.h)
        return
    end
    local out, right, up = reach(self, j)
    if out then
        if not j.best or out > j.best.out then j.best = { out = out, right = right, up = up, at = j.t } end
        if w.touch then
            if j.t >= w.touch and not j.out then j.out, j.right = out, right end
        -- The hand comes back: it was there.
        elseif j.best.out > U.OUT and out < j.best.out - 0.02 and j.t > 0.3 then self:_touch() end
    end
    if j.t >= (w.touch or w.len * (out and 0.65 or U.TOUCH)) then self:_touch() end
    if self.port.moving and self.port.moving() == true then
        if j.t > U.EARLY then
            j.cut = true
            return finish(self, j, false)
        end
    end
    if not on or j.t > (w.till or w.len + 0.6) then finish(self, j, false) end
end

-- Every tick, with or without a gesture. May raise: the caller has the guard.
function U:step(dt)
    self.clock = self.clock + dt
    if self.owing and self.clock >= self.owe_at then self:_free(true) end
    local j = self.job
    if not j then return end
    j.t = j.t + dt
    if self.port.well and self.port.well() ~= true then return self:release("not well") end
    if j.health and self.port.health then
        local now = self.port.health()
        if Reach.hurt(j.health, now) then return self:release(string.format("hit %.1f to %.1f", j.health, now)) end
    end
    if j.state == "next" then next_way(self, j) end
    if self.job ~= j then return end
    if j.state == "load" then
        local ok = self.port.ready(j.way)
        if ok == true then
            start(self, j)
        elseif ok == nil or j.t > U.LOAD then
            -- nil: the game has no such clip. Slow: only this time without it.
            if ok == nil then
                self.refused[j.way.name] = true
                pcall(self.say, "REFUSED|" .. j.way.name .. "|not in the game")
            else
                pcall(self.say, "SLOW|" .. j.way.name)
            end
            j.state = "next"
        end
    elseif j.state == "walk" then
        walk(self, j)
    elseif j.state == "play" then
        play(self, j)
    end
end

-- The objects of a wall, for the runtime that holds them --------------------------------------------------------------------
-- A light switch has its origin on the floor and its plate 1.13 m higher. The game's search for the closest object does not
-- measure to the origin: 12 cm round the very spot of a plate it finds nothing, 2.5 m round it does (seen in game on 27 Dec
-- 2026, with the three models: each stood exactly at its place and was only found by the wide look). And the wide look of the
-- runtime takes nothing that also stands near another awaited spot, so the two plates of one partition, 6 cm apart, kept each
-- other waiting for two minutes, and the model was given up. Here the narrow look is made from the wide list, by the origins.
-- view: the game's objects (Ports.props) ; now(): seconds.
U.WIDE = 2.6            -- metres round a spot in which the objects are listed
U.LIST = 0.5            -- seconds the same list is good for
function U.objects(view, now)
    if not (view.same and view.where) then return view end
    local W, lists = setmetatable({}, { __index = view }), {}
    local function listed(model, x, y, z)
        local t, old = now(), nil
        for _, l in ipairs(lists) do
            if l.model == model and abs(l.x - x) + abs(l.y - y) + abs(l.z - z) < 0.02 then
                if t - l.at < U.LIST then return l.rows end
                old = l
                break
            end
            if not old and t - l.at > 10 then old = l end
        end
        if not old then old = {} lists[#lists + 1] = old end
        old.model, old.x, old.y, old.z, old.at = model, x, y, z, t
        old.rows = view.same(model, x, y, z, U.WIDE) or {}
        return old.rows
    end
    -- How far its origin is, or nil when it is gone.
    local function off(h, x, y, z)
        if view.exists and not view.exists(h) then return nil end
        local hx, hy, hz = view.where(h)
        if type(hx) ~= "number" then return nil end
        return sqrt((hx - x) ^ 2 + (hy - y) ^ 2 + (hz - z) ^ 2)
    end
    function W.same(model, x, y, z, r)
        if r > U.WIDE - 0.05 then return view.same(model, x, y, z, r) end
        local out = {}
        for _, h in ipairs(listed(model, x, y, z)) do
            local d = off(h, x, y, z)
            if d and d <= r then out[#out + 1] = h end
        end
        return out
    end
    function W.find(model, x, y, z, r)
        local h = view.find(model, x, y, z, r)
        if h ~= nil or r > 1 then return h end
        local best, bd = nil, r
        for _, o in ipairs(listed(model, x, y, z)) do
            local d = off(o, x, y, z)
            if d and d <= bd then best, bd = o, d end
        end
        return best
    end
    return W
end

-- Has the game given this model up? "invalid": it does not know it. "failed" is only an object that did not come in time, or a
-- request that found no room: the model is given up when none of them stands and each was asked for twice.
function U.given_up(ents, model)
    local all = true
    for _, e in pairs(ents) do
        if e.model == model then
            if e.state == "invalid" then return true end
            if e.state ~= "failed" or (e.tries or 0) < 2 then all = false end
        end
    end
    return all
end

-- What a module of the wall has besides: the line on screen, the guard round its tick, what E is worth to it. ------------
-- M needs: _tick(dt), _look(x, y, z, h) -> { cost, ... } or nil, _away() (puts its own things away after an error).
U.PAUSES = { 2, 10, 60 }
U.SCAN = 0.1
function U.module(M, tag)
    function M:_say(line) pcall(self.log, "VCL|" .. tag .. "|" .. line) end
    function M:_hint(text, more, x, y, z)
        if text == nil and self.hinted == nil then return end
        self.hinted = text
        if self.o.hint then self.o.hint(text, more, x, y, z) end
    end
    -- Does the key belong to it now? What else uses E then leaves it.
    function M:has_key() return self.best ~= nil or self.use:active() end
    function M:active() return self.use:active() end
    -- How much it wants the key where he stands (metres + half the angle), or nil: for the others.
    function M:cost(x, y, z, h)
        if self.use:active() then return 0 end
        local ok, b = pcall(self._look, self, x, y, z, h or 0)
        return ok and b and b.cost or nil
    end
    -- What is before him and his alone, looked at a few times a second. fresh: a key was pressed.
    function M:_before(fresh)
        local o = self.o
        if (o.busy and o.busy()) or (o.taken and o.taken()) then self.best = nil return nil end
        if fresh or self.clock >= self.scan_at then
            self.scan_at = self.clock + U.SCAN
            local x, y, z, h = self.port.where()
            local b = x and self:_look(x, y, z, h or 0) or nil
            if b and o.rival then
                local other = o.rival(x, y, z, h or 0)
                if other and other < b.cost then b = nil end
            end
            self.best = b
        end
        return self.best
    end
    -- Every tick. Never raises. After an error he is given back, and it starts again a while later.
    function M:step(dt)
        dt = type(dt) == "number" and dt > 0 and dt or 0
        self.clock = self.clock + dt
        if self.clock < self.pause_until then return false end
        local ok, err = pcall(self._tick, self, dt)
        if ok then return true end
        self.errors = self.errors + 1
        self.pause_until = self.clock + (U.PAUSES[self.errors] or U.PAUSES[#U.PAUSES])
        if self.errors <= 5 then self:_say("ERROR|" .. tostring(err)) end
        self:release("error")
        return false
    end
    -- The player, the line and the key. What stands on the walls stays.
    function M:release(why)
        self.use:release(why)
        self.best = nil
        pcall(self._hint, self, nil)
    end
    -- Another save (nothing of the old one may be written in it), or a home that was sold.
    function M:forget(id)
        if id then self.homes[id] = nil return end
        self:release("save")
        self.homes = {}
    end
    function M:unload()
        self:release("unload")
        self:flush()
        local ok, n = pcall(self.runtime.unload, self.runtime)
        return ok and n or 0
    end
    -- What the player chose is written a moment later, and asked again as long as the save is busy.
    function M:_keep(id, s) s.save_at = self.clock + 1 s.owed = true end
    function M:_write(id, s)
        s.save_at = nil
        local ok, kept = pcall(self.o.save, id, self:_text(s))
        if ok and kept ~= false and kept ~= nil then s.owed, s.told = nil, nil return end
        s.save_at = self.clock + 3
        if not s.told then self:_say("NOT_SAVED|" .. id) end
        s.told = true
    end
    function M:_writes()
        for id, s in pairs(self.homes) do if s.save_at and self.clock >= s.save_at then self:_write(id, s) end end
    end
    function M:flush()
        for id, s in pairs(self.homes) do if s.owed then self:_write(id, s) end end
    end
end

return U
