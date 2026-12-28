-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL reach: how the character comes to a thing and puts his hand to it. Shared by the inner doors, the walls, the fridge and
-- the manual works, so that he never jumps nor turns at once, whatever he is about to touch.
--
-- 1. R.path / R.at: from where he stands to where he has to stand, position and heading eased together.
-- 2. R.room: is there room for him there, and nothing between.
-- 3. R.new: the hand on the handle of a door. For a leaf that goes away the clip is the game's own door gesture, the one vcl_entry
--    uses (hand on the handle at 1.40 s, latch down at 1.45 s, he walks straight on along E.ADV). The game has no gesture that
--    pulls: all its doors are pushed. For a leaf that comes to him it is the one of a locked door, where the hand stays on the
--    handle for a second: it stays there while he goes half a step back, out of the way of the leaf that follows. Both were measured
--    in game on 27 Dec 2026, both hands, every 1/20 s ; the step back with the hand held out was NOT seen yet.
-- He is never frozen, never without collision, and never held longer than R.MOST seconds.
-- 4. R:aside: the step out of the way of a leaf, on his own legs.
-- The game is behind port: where, stand(x, y, z, h), shift(x, y, z) (keeps the clip), walk(x, y, z, seconds), halt (both optional), well, health, ready(way), start(way, clip, h), playing, stop(hard), moving,
-- hand(side) (vcl_wall_port), ray(ax..bz) (Ports.props). Common subset of Luau and Lua 5.1.

local G = require("vcl_geometry")
local Entry = require("vcl_entry")

local R = {}
R.__index = R

R.STAND = 1.0           -- the player's origin above the floor
R.MOST = 1.2            -- seconds a door may hold him
R.WALK = 2.0            -- metres a second to his place, on average
R.SPIN = 7.0            -- radians a second
R.LEAST = 0.15          -- seconds: a shorter move would be a jump
R.PLACE = 0.38          -- seconds to come before a handle, at most, from less than a metre ; R.PACE from farther
R.PACE = 2.3            -- metres a second
R.FAR, R.NEAR = 1.3, 0.95       -- metres to that place at most, for a leaf that goes away, and for one that comes: farther, it opens without him
R.PUSH = 0.35           -- seconds he follows a leaf that goes away from him, at most
R.SHORT = 0.60          -- metres from the closed leaf where he stops following it: out of its way when it comes back. 0.1: as far as
                        -- the threshold, as in 0.1.0. His body goes on while the clip fades: with 0.48 he stood, in game on 28 Dec
                        -- 2026, 0.39 m from the leaf (Lucia) and 0.34 m (Jason)
R.OFF = 0.20            -- metres from another doorway where he is never left: he would stand in the way of that one
R.LEGS = true           -- false: no step aside, he walks out of the way of a leaf by himself
R.STEP = 2.0            -- seconds a step aside may take
R.STILL = 0.7           -- seconds after which he must have moved, else this game does not walk him: it is not asked again
R.TURN = math.rad(110)  -- he looks farther than this away from the door: no gesture turns him round, the leaf moves without him
R.BACK = 0.40           -- seconds of his half step back before one that comes to him
R.LATE = 0.25           -- seconds the clip may take to load: asked for as soon as he is near
R.EARLY = 0.35          -- seconds during which a key still held does not end it
R.HALF = 0.30           -- metres free on each side of the middle of his body
-- Where his half step back may end: metres before the leaf, metres from its hinge. All out of the reach of a leaf of 1.10 m.
-- The first follows the way of the handle, his hand stays near it.
R.ASIDE = { { 1.38, 0.72 }, { 1.25, 0.92 }, { 1.00, 1.13 } }

local sin, cos, min, max, abs, sqrt, pi = math.sin, math.cos, math.min, math.max, math.abs, math.sqrt, math.pi

-- The way to a place ----------------------------------------------------------------------------------------------------
-- opts: speed, spin, least, most (seconds)
function R.path(x, y, h, tx, ty, th, opts)
    opts = opts or {}
    local turn = G.delta(th, h)
    local far = sqrt((tx - x) ^ 2 + (ty - y) ^ 2)
    local time = max(opts.least or R.LEAST, far / (opts.speed or R.WALK), abs(turn) / (opts.spin or R.SPIN))
    if opts.most then time = min(time, opts.most) end
    return { x = x, y = y, h = h, dx = tx - x, dy = ty - y, turn = turn, time = time, far = far }
end
-- Where he is t seconds after the start: x, y, heading, and whether he is there.
function R.at(p, t)
    local k = max(0, min(1, t / p.time))
    k = k * k * (3 - 2 * k)
    return p.x + p.dx * k, p.y + p.dy * k, G.norm(p.h + p.turn * k), t >= p.time
end

-- Was he hit between two readings of his health? The game also lets it drift by itself (a switch was once taken for a blow, 27 Dec
-- 2026): less than a fiftieth of it is no blow.
function R.hurt(was, now)
    return type(was) == "number" and type(now) == "number" and now < was - max(0.5, 0.02 * was)
end

-- Can he stand at tx, ty, coming from x, y ? z: his origin. free: nothing within half a body on the sides of the place either.
function R.room(ray, x, y, z, tx, ty, free)
    if not ray then return true end
    for _, up in ipairs({ 0.4, 1.2 }) do
        local at = z - R.STAND + up
        if (tx - x) ^ 2 + (ty - y) ^ 2 > 0.0025 and ray(x, y, at, tx, ty, at) ~= nil then return false end
        if free then
            for i = 0, 3 do
                local a = i * pi / 2 + 0.4
                if ray(tx, ty, at, tx + cos(a) * R.HALF, ty + sin(a) * R.HALF, at) ~= nil then return false end
            end
        end
    end
    return true
end

-- The handle of a door --------------------------------------------------------------------------------------------------------
-- The clips of vcl_entry, by the side of the handle for who stands before the door: 1 right, -1 left.
-- t0, t1: the clip starts between these two ; touch: his hand is on the handle, the leaf may move ; plane, line: where the leaf is
-- for the clip, and how far from its hinge he stands ; way(t): how far he has walked.
local PUSH = { t0 = 1.10, t1 = 1.25, touch = 1.45, plane = Entry.PLANE, line = Entry.LINE, way = Entry.adv, when = Entry.time_at }
local TAKE = { t0 = 1.18, t1 = 1.32, touch = 1.62, plane = Entry.LOCKED_PLANE, line = Entry.LOCKED_LINE, way = Entry.locked_adv, when = Entry.locked_time }
local function clip(name, c, side, len, rate) return { name = name, dict = c[side].dict, clips = { c[side].clip }, len = len, rate = rate, side = side } end
for _, side in ipairs({ 1, -1 }) do
    PUSH[side] = clip("push", Entry.CLIPS, side, Entry.LEN, Entry.RATE)
    TAKE[side] = clip("take", Entry.LOCKED, side, Entry.LOCKED_LEN, 1)
end
R.PUSHES, R.TAKES = PUSH, TAKE

function R.new(port, say)
    return setmetatable({ port = port, say = say or function() end, job = nil, clock = 0, refused = false, owing = false }, R)
end
function R:active() return self.job ~= nil end

-- One step to x, y with the game's own walk. The keys end it at once ; so does whatever needs him. False: it cannot be.
function R:aside(x, y)
    local P = self.port
    if self.job or self.owing or self.lame or not R.LEGS or not P.walk or not P.halt then return false end
    if P.well and P.well() ~= true or P.moving and P.moving() == true then return false end
    local px, py, z = P.where()
    if type(px) ~= "number" then return false end
    self.walk = { x = x, y = y, px = px, py = py, t = 0, health = P.health and P.health() or nil }
    local ok, res = pcall(P.walk, x, y, z, R.STEP)
    if ok and res ~= false then return true end
    self.lame = not ok
    self:stay(ok and "no walk" or tostring(res))
    return false
end
function R:stay(why)
    if not self.walk then return end
    -- Asked again until the game has let him go.
    local ok, done = pcall(self.port.halt)
    if ok and done ~= false then self.walk = nil else self.walk.over = true end
    if why then pcall(self.say, "ASIDE|" .. why) end
end
local function step_aside(self, dt)
    local w, P = self.walk, self.port
    if not w then return end
    if w.over then return self:stay() end
    w.t = w.t + dt
    if P.moving and P.moving() == true then return self:stay("he walks") end
    if P.well and P.well() ~= true then return self:stay("not well") end
    local x, y = P.where()
    if type(x) ~= "number" then return self:stay("no player") end
    if w.health and P.health and R.hurt(w.health, P.health()) then return self:stay("hit") end
    if (x - w.x) ^ 2 + (y - w.y) ^ 2 < 0.0144 then return self:stay("done") end
    if w.t >= R.STILL and (x - w.px) ^ 2 + (y - w.py) ^ 2 < 0.0025 then
        self.lame = true
        return self:stay("he did not move")
    end
    if w.t >= R.STEP then return self:stay("late") end
end
-- He is near a door: its clips are asked for, one a call.
function R:warm()
    if self.job or self.refused then return end
    self.turn = (self.turn or 0) % 4 + 1
    pcall(self.port.ready, (self.turn < 3 and PUSH or TAKE)[self.turn % 2 == 0 and 1 or -1])
end

-- Do the ways a-b and c-d cross?
local function cross(ax, ay, bx, by, cx, cy, dx, dy)
    local function side(px, py, qx, qy, x, y) return (qx - px) * (y - py) - (qy - py) * (x - px) end
    return side(ax, ay, bx, by, cx, cy) * side(ax, ay, bx, by, dx, dy) < 0 and side(cx, cy, dx, dy, ax, ay) * side(cx, cy, dx, dy, bx, by) < 0
end
-- Through one of these doorways ({ x1, y1, x2, y2 }, ...), or, with `off`, to less than that from one?
function R.through(ways, ax, ay, bx, by, off)
    for _, w in ipairs(ways or {}) do
        if cross(ax, ay, bx, by, w[1], w[2], w[3], w[4]) then return true end
        if off then
            local dx, dy = w[3] - w[1], w[4] - w[2]
            local t = max(0, min(1, ((bx - w[1]) * dx + (by - w[2]) * dy) / (dx * dx + dy * dy)))
            if (bx - w[1] - dx * t) ^ 2 + (by - w[2] - dy * t) ^ 2 < off * off then return true end
        end
    end
    return false
end

-- leaf: { x, y (its hinge edge), h (from there to its free edge), w, handle (metres from the hinge) } as it stands now, and
-- ways: the other doorways around, no gesture takes him through one ;
-- moves: 1 when it will go away from side `s` of its line, which is his, -1 when it comes to him, 0 when it slides.
-- Returns the plan of a gesture, or nil and why there is none. plan.ex, plan.ey: where he will be when it is over.
function R:plan(leaf, moves)
    if self.job or self.owing or self.refused then return nil, "busy" end
    local P = self.port
    if P.well and P.well() ~= true then return nil, "not well" end
    local x, y, z, h = P.where()
    if type(x) ~= "number" then return nil, "no player" end
    -- As vcl_entry sees a door: the handle at E.HANDLE from its origin, whatever the width of the leaf.
    local door = Entry.of_leaf(leaf.x, leaf.y, z - R.STAND, leaf.h, leaf.handle + Entry.WIDTH - Entry.HANDLE, x, y)
    local d, l = Entry.from(door, x, y)
    if d < 0.05 then return nil, "in the leaf" end
    if h and abs(G.delta(door.h, h)) > R.TURN then return nil, "turned away" end
    local K = moves > 0 and PUSH or TAKE
    local t0 = max(K.t0, min(K.t1, K.when(K.plane - d)))
    local sx, sy = Entry.at(door, K.plane - K.way(t0), K.line)
    local far = sqrt((sx - x) ^ 2 + (sy - y) ^ 2)
    if far > (moves > 0 and R.FAR or R.NEAR) then return nil, string.format("far %.2f", far) end
    if not R.room(P.ray, x, y, z, sx, sy) then return nil, "no room" end
    if R.through(leaf.ways, x, y, sx, sy) then return nil, "another doorway" end
    local plan = { door = door, x = x, y = y, z = z, h = h or door.h, sx = sx, sy = sy, t0 = t0, moves = moves, clip = K, way = K[door.side], ex = sx, ey = sy }
    -- Where he will be when his hand touches it.
    plan.tx, plan.ty = Entry.at(door, K.plane - K.way(K.touch), K.line)
    if moves > 0 then plan.ex, plan.ey = Entry.at(door, R.SHORT, Entry.LINE)
    elseif moves < 0 then
        plan.ex = nil
        for _, a in ipairs(R.ASIDE) do
            -- Farther for a wider leaf: he stays as far from its edge.
            local out = max(0, leaf.w - 1.1)
            local ex, ey = Entry.at(door, a[1] + out, a[2])
            if not R.through(leaf.ways, sx, sy, ex, ey, R.OFF) and R.room(P.ray, sx, sy, z, ex, ey, true) then plan.ex, plan.ey = ex, ey break end
        end
        if not plan.ex then return nil, "no room behind him" end
    else plan.ex, plan.ey = plan.tx, plan.ty end
    return plan
end

-- To the place where his gesture starts.
function R.come(plan, x, y, h)
    local far = sqrt((plan.sx - x) ^ 2 + (plan.sy - y) ^ 2)
    return R.path(x, y, h or plan.h, plan.sx, plan.sy, plan.door.h, { most = max(R.PLACE, far / R.PACE) })
end
-- act(): what happens when his hand is on it. It always happens, once, unless he falls or the script stops.
function R:begin(plan, act)
    if self.job or self.owing then return false end
    self:stay()
    local path = R.come(plan, plan.x, plan.y, plan.h)
    self.job = { plan = plan, act = act, state = "load", t = 0, age = 0, path = path, health = self.port.health and self.port.health() or nil }
    return true
end

function R:_touch()
    local j = self.job
    if not j or j.touched then return end
    j.touched = true
    if j.act then j.act() end
end
-- The game has the player again.
function R:_free(hard)
    local ok, done = pcall(self.port.stop, hard)
    self.owing = not ok or done == false
    self.owe_at = self.clock + 0.3
end
-- why: for the log. lost: what he came for does not happen (he fell, the home is gone).
function R:release(why, lost)
    self:stay()
    local j = self.job
    if not j then return end
    if not lost then pcall(self._touch, self) end
    self.job = nil
    if j.played then self:_free(lost == true) end
    pcall(self.say, "HANDLE|" .. tostring(why) .. string.format("|held=%.1f", j.held or 0))
end

-- Where the hand that works is at the touch: once, or every time with self.each (trial mode).
local function measure(self, j)
    if self.told and not self.each or not self.port.hand then return end
    local side = j.plan.way.side
    local ok, x, y, z = pcall(self.port.hand, side)
    if not ok or type(x) ~= "number" then return end
    self.told = true
    local d, l = Entry.from(j.plan.door, x, y)
    pcall(self.say, string.format("HAND|%s|from the leaf=%.2f|from the handle=%.2f|up=%.2f", side == 1 and "right" or "left", d, l - Entry.HANDLE, z - (j.plan.z - R.STAND)))
end

-- Every tick. May raise: the caller has the guard, and calls release.
function R:step(dt)
    self.clock = self.clock + dt
    if self.owing and self.clock >= self.owe_at then self:_free(true) end
    step_aside(self, dt)
    local j, P = self.job, self.port
    if not j then return end
    j.t = j.t + dt
    if P.well and P.well() ~= true then return self:release("not well", true) end
    if j.health and P.health then
        local now = P.health()
        if R.hurt(j.health, now) then return self:release(string.format("hit %.1f to %.1f", j.health, now), true) end
    end
    local plan = j.plan
    if j.state == "load" then
        local ready = P.ready(plan.way)
        if ready == nil then
            self.refused = true
            return self:release("not in the game")
        end
        if ready ~= true then
            if j.t > R.LATE then return self:release("slow") end
            return
        end
        -- He could still walk meanwhile.
        local x, y, _, h = P.where()
        if type(x) ~= "number" then return self:release("no player", true) end
        if sqrt((plan.sx - x) ^ 2 + (plan.sy - y) ^ 2) > R.FAR then return self:release("moved") end
        j.path = R.come(plan, x, y, h)
        j.state, j.t = "place", 0
    end
    if j.held == nil then j.held = 0 else j.held = j.held + dt end
    if j.state == "place" then
        local x, y, h, there = R.at(j.path, j.t)
        P.stand(x, y, plan.z, h)
        if not there then return end
        plan.way.phase = plan.t0 / plan.way.len
        j.state, j.t, j.played = "hand", 0, true
        if P.start(plan.way, plan.way.clips[1], plan.door.h) == false then return self:release("no player", true) end
        return
    end
    if j.t > 0.25 and j.played and P.playing() ~= true then return self:release("the game stopped it") end
    local clock = plan.t0 + j.t * plan.way.rate
    if j.state == "hand" then
        if clock < plan.clip.touch then
            if P.moving and P.moving() == true and j.held > R.EARLY + j.path.time then return self:release("he walks") end
            return
        end
        measure(self, j)
        self:_touch()
        if self.job ~= j then return end
        j.state, j.t2 = "after", j.t
        if plan.moves < 0 then
            local x, y, _, h = P.where()
            if type(x) ~= "number" then return self:release("no player", true) end
            j.back = R.path(x, y, h or plan.door.h, plan.ex, plan.ey, plan.door.h, { least = R.BACK, most = R.BACK })
            -- Without a way to move him that keeps the clip, his hand lets go first.
            if not P.shift then
                self:_free(false)
                j.played = nil
            end
        end
        return
    end
    -- His hand has been on it: a leaf that goes away is followed as far as the threshold, one that comes makes him step back.
    local t = j.t - j.t2
    if plan.moves == 0 then
        if t >= 0.2 then return self:release("done") end
        return
    end
    if plan.moves > 0 then
        if t >= R.PUSH or plan.clip.plane - plan.clip.way(clock) <= R.SHORT or j.held >= R.MOST or P.moving and P.moving() == true and t > 0.15 then return self:release("done") end
        return
    end
    local x, y, h, there = R.at(j.back, t)
    if j.played then P.shift(x, y, plan.z) else P.stand(x, y, plan.z, h) end
    if there or j.held >= R.MOST + 0.1 then return self:release("done") end
end

return R
