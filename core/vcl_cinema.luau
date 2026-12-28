-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL Cinematic: the camera shots of the promotional films, inside the game. It does nothing until it is told to, by the
-- interscript event "vcl.cinema" (see C:hear) ; nothing of the mod depends on it.
-- This file is the logic only: the mathematics of a shot, the order in which things are done, and what is given back. The
-- game is reached through a port, the functions of the mod through hooks (both in vcl_cinema_port).
--
-- A shot (metres ; x to the right of the entrance, y into the home, z up from the floor: the plan of VCL Studio) is played
-- the way studio/js/cinema.js plays it, so that a film can go from one to the other. The same shot is always the same
-- film: the camera is where the CLOCK says, whatever the number of pictures a second.
--   { id, home = "remote.2" | a name | nil (the one he is in), frame = "home" | "world", seconds, ease,
--     keys = { { at = 0..1, eye = {x,y,z}, look = {x,y,z}, fov } } | orbit = { around, radius, height, from, to, fov } |
--     camera = false (the picture is the game's, or the one of our app),
--     before, after (seconds the first and the last picture stay), near (metres),
--     slow = 0.5 (the game and the camera at half speed: the film is then played twice as fast),
--     show = { prompts = true, map = true, hud = false },
--     actor = { hidden = true, at = {x,y[,z]}, heading = degrees (0: into the home, positive: to the left),
--               walk = { to = {x,y[,z]}, t = seconds, heading, speed }, stay = true },
--     clock = { 12, 30 } | { from = {12, 0}, to = {21, 30} }, weather = "extrasunny",
--     first = { orders done before the camera }, orders = { { t = seconds, order = "door", ... } }, mark = true,
--     stay = true (he stays seated, or the app open, for the next shot) }
-- An order: { order = "to_door" | "enter" | "leave" | "door" | "sit" | "lie" | "stand" | "app" | "app_key" | "app_close" | "finish" |
-- "finish_back" | "wait", ... }: the mod's own functions, in trial mode only.
-- Common subset of Luau and Lua 5.1.

local C = {}
C.__index = C

C.LIMIT = 240           -- seconds: nothing is ever filmed longer than this, whatever was asked
C.SPARE = 20            -- seconds a shot may take over its own time before it is ended
C.READY = 60            -- seconds the room of the home may take to stand
C.STEADY = 0.6          -- seconds it has to stand without a change
C.ORDER = 75            -- seconds one order may take
C.IDLE = 300            -- seconds without a key after which the free camera ends by itself
C.OWED = 0.25           -- seconds between two attempts to give back what is owed
C.WATCH = 0.1           -- seconds between two looks at the player's state
C.BEAT = 0.5            -- seconds between two "still filming" for the other scripts
C.STALE = 1.0           -- seconds without a step after which nothing is kept quiet any more
C.SLOW = { 0.05, 1 }
C.FOV = { 5, 120 }
C.QUEUE = 24
C.MARK = 72             -- pixels: the square drawn for one picture just before and just after the shot
C.MARKS = { start = { 0, 255, 0, 1 }, stop = { 255, 0, 255, 1 } }
C.ROAM = 80             -- metres the free camera may go from where it started
C.STAND = 1.0           -- a standing person's origin above the floor (as vcl_shell)
C.WALL = 0.3            -- metres the character stays from the edge of a room
C.WALK = 1.4            -- metres a second (read in VISE's notes), to know how long a walk takes
C.ALIVE = { dead = true, cutscene = true, switch = true, faded = true }

-- The mathematics of a shot: the same as studio/js/cinema.js ----------------------------------------------------------------

local function clamp(v, a, b) return math.max(a, math.min(b, v)) end
local function mix(a, b, k) return a + (b - a) * k end
local function mix3(a, b, k) return { mix(a[1], b[1], k), mix(a[2], b[2], k), mix(a[3], b[3], k) } end
local function far(a, b) return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2) end
local function real(v) return type(v) == "number" and v == v and v > -1e7 and v < 1e7 end

C.EASE = {
    linear = function(t) return t end,
    ["in"] = function(t) return t * t end,
    out = function(t) return t * (2 - t) end,
    inout = function(t) return t * t * (3 - 2 * t) end,
}

-- Centripetal Catmull-Rom (Barry and Goldman) between b and c, s from 0 to 1. Two equal points do no harm.
local function curve(a, b, c, d, s)
    local function step(p, q) return math.max(math.sqrt(far(p, q)), 1e-4) end
    local t1 = step(a, b)
    local t2 = t1 + step(b, c)
    local t3 = t2 + step(c, d)
    local t = t1 + (t2 - t1) * s
    local function part(p, q, from, to) return mix3(p, q, (t - from) / (to - from)) end
    local x, y, z = part(a, b, 0, t1), part(b, c, t1, t2), part(c, d, t2, t3)
    return part(part(x, y, 0, t2), part(y, z, t1, t3), t1, t2)
end
-- Before the first point and after the last: the mirror of the neighbour.
local function past(p, q) return { 2 * p[1] - q[1], 2 * p[2] - q[2], 2 * p[3] - q[3] } end
local function along(keys, what, i, s)
    local n = #keys
    local b, c = keys[i][what], keys[i + 1][what]
    return curve(i > 1 and keys[i - 1][what] or past(b, c), b, c, i + 2 <= n and keys[i + 2][what] or past(c, b), s)
end

-- Where the camera is at t (0..1) of a shot: eye, look, fov. The ease is applied once, to the whole shot.
function C.pose(shot, t)
    local u = (C.EASE[shot.ease] or C.EASE.inout)(clamp(t, 0, 1))
    local o = shot.orbit
    if o then
        local a = math.rad(mix(o.from, o.to, u))
        local r, h = mix(o.radius, o.radiusTo or o.radius, u), mix(o.height, o.heightTo or o.height, u)
        return { o.around[1] + math.cos(a) * r, o.around[2] + math.sin(a) * r, h }, { o.around[1], o.around[2], o.around[3] }, o.fov or 45
    end
    local keys = shot.keys
    if #keys == 1 then return keys[1].eye, keys[1].look, keys[1].fov or 50 end
    local i = 1
    while i < #keys - 1 and u > keys[i + 1].at do i = i + 1 end
    local a, b = keys[i], keys[i + 1]
    local s = clamp((u - a.at) / math.max(b.at - a.at, 1e-6), 0, 1)
    return along(keys, "eye", i, s), along(keys, "look", i, s), mix(a.fov or 50, b.fov or 50, s)
end

-- Pitch and yaw (radians, the game's: 0 looks north, positive turns left) from one point to another.
function C.aim(eye, look)
    local dx, dy, dz = look[1] - eye[1], look[2] - eye[2], look[3] - eye[3]
    return math.atan2(dz, math.sqrt(dx * dx + dy * dy)), math.atan2(-dx, dy)
end

-- A point of a home in the world. frame = { x, y, z (the floor), heading (the way into the home) }
function C.world(frame, p)
    local c, s = math.cos(frame.heading), math.sin(frame.heading)
    return { frame.x + p[1] * c - p[2] * s, frame.y + p[1] * s + p[2] * c, frame.z + (p[3] or 0) }
end
-- And back.
function C.plan(frame, p)
    local c, s = math.cos(frame.heading), math.sin(frame.heading)
    local dx, dy = p[1] - frame.x, p[2] - frame.y
    return { dx * c + dy * s, -dx * s + dy * c, p[3] - frame.z }
end

local function point(p, n)
    if type(p) ~= "table" then return false end
    for i = 1, n or 3 do if not real(p[i]) then return false end end
    return p[3] == nil or real(p[3])
end
local function hour(c) return type(c) == "table" and real(c[1]) and c[1] >= 0 and c[1] < 24 and (c[2] == nil or real(c[2]) and c[2] >= 0 and c[2] < 60) end
local function angle(f) return f == nil or real(f) and f > C.FOV[1] and f < C.FOV[2] end
local function secs(v, most) return v == nil or real(v) and v >= 0 and v <= most end

-- The orders of the mod: the ones that have a picture of their own (the app holds the view, a passage too) cannot be
-- given under a camera of ours.
C.ORDERS = { to_door = "view", enter = "view", leave = "view", door = true, sit = true, lie = true, stand = true, app = "view", app_key = "view", app_close = "view",
    finish = true, finish_back = true, wait = true }

local function orders_wrong(list, camera)
    if list == nil then return nil end
    if type(list) ~= "table" then return "orders are a list" end
    for _, o in ipairs(list) do
        if type(o) ~= "table" or not C.ORDERS[o.order] then return "unknown order " .. tostring(type(o) == "table" and o.order or o) end
        if o.at ~= nil and not point(o.at, 2) then return "an order's at is a point" end
        if not secs(o.t, C.LIMIT) or not secs(o.seconds, C.LIMIT) then return "bad time of an order" end
        if camera and C.ORDERS[o.order] == "view" then return o.order .. " has a view of its own: camera = false" end
    end
end

-- What is wrong with a shot, or nil.
function C.check(s)
    if type(s) ~= "table" then return "no shot" end
    if type(s.id) ~= "string" or s.id == "" then return "a shot needs an id" end
    if s.frame ~= nil and s.frame ~= "home" and s.frame ~= "world" then return "unknown frame" end
    if not real(s.seconds) or s.seconds < 0 then return "a shot needs a length in seconds" end
    if s.ease ~= nil and not C.EASE[s.ease] then return "unknown ease" end
    if not secs(s.before, 30) or not secs(s.after, 30) then return "bad before or after" end
    if s.slow ~= nil and not real(s.slow) then return "bad slow" end
    if s.near ~= nil and not (real(s.near) and s.near > 0 and s.near < 5) then return "bad near" end
    if s.camera ~= false then
        if s.seconds <= 0 then return "a shot needs a length in seconds" end
        local o, k = s.orbit, s.keys
        if o then
            if type(o) ~= "table" or not (point(o.around) and real(o.radius) and real(o.height) and real(o.from) and real(o.to) and angle(o.fov)) then
                return "an orbit needs around, radius, height, from and to"
            end
        else
            if type(k) ~= "table" or #k == 0 then return "a shot needs keys with at, eye and look" end
            for i, q in ipairs(k) do
                if type(q) ~= "table" or not (point(q.eye) and point(q.look) and q.eye[3] and q.look[3] and angle(q.fov) and real(q.at) and q.at >= 0 and q.at <= 1)
                    or far(q.eye, q.look) < 1e-3 then return "a shot needs keys with at, eye and look" end
                if i > 1 and q.at <= k[i - 1].at then return "the keys go forward in time" end
            end
        end
    end
    local c = s.clock
    if c ~= nil and not hour(c) and not (type(c) == "table" and hour(c.from) and hour(c.to)) then return "bad clock" end
    if s.weather ~= nil and (type(s.weather) ~= "string" or not s.weather:match("^[%w_]+$")) then return "bad weather" end
    local a = s.actor
    if a ~= nil then
        if type(a) ~= "table" or a.at ~= nil and not point(a.at, 2) or a.heading ~= nil and not real(a.heading) then return "bad actor" end
        if a.walk ~= nil and not (type(a.walk) == "table" and point(a.walk.to, 2) and secs(a.walk.t, C.LIMIT)) then return "bad walk" end
        if s.frame == "world" and (a.at and not a.at[3] or a.walk and not a.walk.to[3]) then return "in the world a place needs its height" end
    end
    if C.time(s) > C.LIMIT then return "too long: " .. C.LIMIT .. " s at most, slow time counted" end
    return orders_wrong(s.first, false) or orders_wrong(s.orders, s.camera ~= false)
end
function C.slow(s) return clamp(real(s.slow) and s.slow or 1, C.SLOW[1], C.SLOW[2]) end
-- The real seconds a shot takes, from its first picture to its last.
function C.time(s) return ((s.before or 1) + s.seconds + (s.after or 1)) / C.slow(s) end

-- The hour of the game at t (0..1) of a shot: hours, minutes, seconds. Through midnight when the end is the earlier one.
function C.hour(c, t)
    local function of(h) return h[1] * 3600 + (h[2] or 0) * 60 end
    local v
    if c.from then
        local a, b = of(c.from), of(c.to)
        if b <= a then b = b + 86400 end
        v = mix(a, b, clamp(t, 0, 1))
    else
        v = of(c)
    end
    v = math.floor(v + 0.5) % 86400
    return math.floor(v / 3600), math.floor(v % 3600 / 60), v % 60
end

-- The runner ------------------------------------------------------------------------------------------------------------------

-- o.port: the game ; o.hooks: the functions of the mod ; o.log ; o.say(text): a line for the owner (free camera only)
function C.new(o)
    local self = setmetatable({ port = o.port, hooks = o.hooks or {}, log = o.log or function() end, say = o.say or function() end,
        queue = {}, owed = {}, run = nil, free = nil, at = 0, owed_at = 0, watch_at = 0, beat_at = 0, stepped = nil, faults = 0, saved = 0 }, C)
    self.lost = false           -- a former run that ended in the middle of a shot: looked for at the first step
    return self
end

local function line(self, ...)
    local t = { ... }
    for i = 1, #t do t[i] = tostring(t[i]) end
    pcall(self.log, "VCL|CINEMA|" .. table.concat(t, "|"))
end
local function hook(self, name, ...)
    local f = self.hooks[name]
    if not f then return nil end
    local ok, a, b, c = pcall(f, ...)
    if not ok then return nil, tostring(a) end
    return a, b, c
end

-- An order from another script. Only kept here: the game may not be called while an event is delivered.
--   { cmd = "shot", shot = { ... } }   { cmd = "stop" }   { cmd = "again" }   { cmd = "free" }
function C:hear(p)
    if type(p) ~= "table" then return end
    if p.cmd == "stop" then self.queue = { p } return end           -- what waited is forgotten
    if #self.queue < C.QUEUE then self.queue[#self.queue + 1] = p end
end

function C:active() return self.run ~= nil or self.free ~= nil end
-- Is a shot being filmed at this very moment? What is ours is drawn again by itself when this file is no longer stepped.
function C:quiet()
    local r = self.run
    if not r or not r.quiet or not self.stepped then return false end
    local ok, now = pcall(self.port.now)
    return ok and now - self.stepped < C.STALE
end
-- For the drawing of VCL: "all" (nothing of ours), "prompts" (they stay), or nil (nothing is filmed). Draws the mark.
function C:hud(D)
    if not self:quiet() then return nil end
    local r = self.run
    if r.mark and D and D.rect then
        if pcall(D.rect, 0, 0, C.MARK, C.MARK, C.MARKS[r.mark]) then r.drawn = (r.drawn or 0) + 1 end
    end
    return r.shot.show and r.shot.show.prompts and "prompts" or "all"
end

-- What was changed in the game, by name, with what undoes it. Each on its own, until it is done.
local BACK = { "slow", "app", "seat", "hidden", "walk", "place", "clock", "weather", "hud", "map", "camera" }

local function owe(self, name, v)
    self.owed[name] = v == nil and true or v
    -- Written down before the thing is done: a run that ends without its clean-up is made good by the next.
    if not self.marked then
        self.marked = true
        pcall(self.port.note, { hidden = true })
    end
end

function C:_give(name, v)
    local port = self.port
    if name == "slow" then return port.slow(1) end
    if name == "app" then
        if hook(self, "app_open") == true then hook(self, "app_close") end
        return hook(self, "app_open") ~= true
    end
    if name == "seat" then
        -- He gets up as the mod has it ; his place is given back once he is on his feet.
        if hook(self, "seated") == true then hook(self, "stand") return hook(self, "seated") ~= true end
        return true
    end
    if name == "hidden" then return port.show(true) end
    if name == "walk" then return port.halt() end
    if name == "place" then
        if self.owed.seat or self.owed.walk then return false end
        -- Not when he is in another home, or on his way to one: his old place is not under him any more.
        if hook(self, "passage") == true or hook(self, "inside") ~= v.inside then return true end
        return port.move(v[1], v[2], v[3], v[4])
    end
    if name == "clock" then return port.clock(v[1], v[2], v[3]) end
    if name == "weather" then return port.weather(nil) end
    if name == "hud" then return port.hud(true) end
    if name == "map" then
        if hook(self, "app_open") == true then return true end      -- the tablet of the app gives the map back itself
        return port.map(true)
    end
    if name == "camera" then port.unlock() return true end
    return true
end
-- Gives back all that is owed. True when nothing is left.
function C:_settle()
    for _, name in ipairs(BACK) do
        local v = self.owed[name]
        if v ~= nil then
            local ok, done = pcall(self._give, self, name, v)
            if ok and done ~= false and done ~= nil then self.owed[name] = nil end
        end
    end
    if next(self.owed) ~= nil then return false end
    if self.marked and pcall(self.port.note, nil) then self.marked = false end
    return true
end

local function tell(self, now)
    self.beat_at = now + C.BEAT
    local r = self.run
    pcall(self.port.tell, { filming = r ~= nil and r.quiet == true, busy = self:active(), id = r and r.shot.id or nil, phase = r and r.phase or self.free and "free" or nil })
end

-- Ends what is going on, for a reason, and gives everything back.
function C:stop(why)
    local r, f = self.run, self.free
    self.run, self.free = nil, nil
    if r and why ~= "done" then line(self, "SHOT", r.shot.id, "stopped", why, "phase=" .. tostring(r.phase)) end
    if f then line(self, "FREE", "end", why) end
    if not self:_settle() then self.owed_at = 0 end
    if r or f then tell(self, self.at) end
end

-- The home of a shot: its id, its frame, its size ; or nil and why.
local function home_of(self, s)
    if s.frame == "world" then return { frame = { x = 0, y = 0, z = 0, heading = 0 }, world = true } end
    local h, why = hook(self, "home", s.home)
    if not h then return nil, why or "no such home: " .. tostring(s.home) end
    return h
end

function C:_shot(s)
    local why = C.check(s)
    if why then return line(self, "SHOT", type(s) == "table" and s.id, "refused", why) end
    if (s.first or s.orders) and hook(self, "trial") ~= true then
        return line(self, "SHOT", s.id, "refused", "orders are for the trial mode only")
    end
    self.last = s
    self.run = { shot = s, phase = "first", i = 1, since = self.at, t0 = self.at, slow = C.slow(s), next = 1 }
    line(self, "SHOT", s.id, "asked", "seconds=" .. s.seconds, "slow=" .. C.slow(s))
    tell(self, self.at)
end

-- One order of the mod, followed until it is done. True: done ; false: going on ; nil, why: it cannot be.
local function follow(self, r, o)
    if not r.doing then
        r.doing, r.doing_at = o, self.at
        if o.order == "wait" then return false end
        local s = r.shot
        local ctx = { order = o, home = o.home or s.home }
        if o.at then
            local h, why = home_of(self, { frame = s.frame, home = ctx.home })
            if not h then return nil, why end
            ctx.point = C.world(h.frame, o.at)
        end
        r.ctx = ctx
        if o.order == "sit" or o.order == "lie" then owe(self, "seat") end
        if o.order == "app" and hook(self, "app_open") ~= true then owe(self, "app") end
        local ok, why = hook(self, "start", ctx)
        line(self, "ORDER", s.id, o.order, ok and "given" or "refused", not ok and why or "")
        if not ok then return nil, why end
    end
    if o.order == "wait" then return self.at - r.doing_at >= (o.seconds or 1) end
    local done, why = hook(self, "done", r.ctx)
    if done == nil then return nil, why end
    if done == true then return true end
    if self.at - r.doing_at > C.ORDER then return nil, "too long" end
    return false
end

-- Places the character, the hour, the weather, the camera: all that is seen on the first picture.
local function set_up(self, r)
    local s, port = r.shot, self.port
    if s.camera ~= false then
        if hook(self, "app_open") == true then return nil, "the app is open: it has a view of its own" end
        if hook(self, "editing") == true then return nil, "the edit mode is on" end
    end
    local h, why = home_of(self, s)
    if not h then
        if s.camera == false and not s.actor then h = nil else return nil, why end
    end
    r.home = h
    local a, frame = s.actor or {}, h and h.frame
    local function spot(p)
        if h.w and (math.abs(p[1]) > h.w / 2 - C.WALL or p[2] < C.WALL or p[2] > h.d - C.WALL) then return nil end
        local q = C.world(frame, p)
        if not h.world then q[3] = q[3] + C.STAND end
        return q
    end
    if a.at or a.walk then
        if hook(self, "seated") == true then return nil, "he is seated: he cannot be placed" end
        local x, y, z, hd = port.where()
        if not x then return nil, "no player" end
        if not a.stay then owe(self, "place", { x, y, z, hd, inside = hook(self, "inside") }) end
        if a.at then
            local q = spot(a.at)
            if not q then return nil, "the character would stand outside the home" end
            if port.move(q[1], q[2], q[3], frame.heading + math.rad(a.heading or 0)) ~= true then return nil, "he could not be placed" end
        end
        if a.walk then
            r.walk = spot(a.walk.to)
            if not r.walk then return nil, "the character would walk out of the home" end
        end
    end
    if a.hidden then
        owe(self, "hidden")
        port.show(false)
    end
    if s.clock then
        local hh, mm, ss = port.hour()
        if hh then
            owe(self, "clock", { hh, mm, ss })
            port.clock(C.hour(s.clock, 0))
        end
    end
    if s.weather then
        owe(self, "weather")
        port.weather(s.weather)
    end
    local show = s.show or {}
    if show.map ~= true then
        owe(self, "map")
        port.map(false)
    end
    if show.hud == false then
        owe(self, "hud")
        port.hud(false)
    end
    if s.camera ~= false then
        owe(self, "camera")
        local eye, look, fov = C.pose(s, 0)
        if port.lock(fov) ~= true then return nil, "the view could not be held" end
        if s.near then port.near(s.near) end
    end
    if r.slow < 1 then
        owe(self, "slow")
        port.slow(r.slow)
    end
    return true
end

-- The camera and the clock at t seconds of the film (under 0: before it).
local function draw(self, r, t, dt)
    local s, port = r.shot, self.port
    local k = s.seconds > 0 and clamp(t / s.seconds, 0, 1) or 0
    if s.camera ~= false then
        local eye, look, fov = C.pose(s, k)
        eye, look = C.world(r.home.frame, eye), C.world(r.home.frame, look)
        local pitch, yaw = C.aim(eye, look)
        port.hold(dt)
        port.pose(eye[1], eye[2], eye[3], pitch, 0, yaw)
        if fov ~= r.fov then
            port.field(fov)
            r.fov = fov
        end
    end
    if self.owed.clock and (s.clock.from or self.at >= (r.clock_at or 0)) then
        r.clock_at = self.at + 0.2
        port.clock(C.hour(s.clock, k))
    end
    -- The app gives the little map back when it is put away: asked again now and then.
    if self.owed.map and self.at >= (r.map_at or 0) then
        r.map_at = self.at + C.BEAT
        port.map(false)
    end
end

local function phase(self, r, name)
    r.phase, r.since = name, self.at
end

function C:_play(r, dt)
    local s, port = r.shot, self.port
    if r.phase == "first" then
        local o = s.first and s.first[r.i]
        if not o then return phase(self, r, "ready") end
        local done, why = follow(self, r, o)
        if done == nil then return self:stop("order " .. o.order .. ": " .. tostring(why)) end
        if done then r.i, r.doing = r.i + 1, nil end
        return
    end
    if r.phase == "ready" then
        -- An order alone: nothing is filmed.
        if s.seconds == 0 then
            line(self, "SHOT", s.id, "ordered")
            if s.stay then self.owed.seat, self.owed.app = nil, nil end
            return self:stop("done")
        end
        local ok, why = true, nil
        if s.frame ~= "world" and (s.camera ~= false or s.actor) then
            local h
            h, why = home_of(self, s)
            if not h then return self:stop(why) end
            ok, why = hook(self, "stands", h.id)
        elseif hook(self, "passage") == true then
            ok = false
        end
        if ok ~= true then
            r.steady = nil
            if self.at - r.since > C.READY then return self:stop("the home is not ready: " .. tostring(why)) end
            return
        end
        r.steady = r.steady or self.at
        if self.at - r.steady < C.STEADY then return end
        r.limit = self.at + C.time(s) + C.SPARE
        local set, no = set_up(self, r)
        if not set then return self:stop(no) end
        r.quiet = true
        phase(self, r, "before")
        tell(self, self.at)
        return draw(self, r, 0, dt)
    end
    if self.at > r.limit then return self:stop("time limit") end
    if r.phase == "before" then
        draw(self, r, 0, dt)
        if self.at - r.since < (s.before or 1) / r.slow then return end
        if s.mark ~= false and not r.mark then
            r.mark, r.drawn, r.mark_at = "start", 0, self.at
            return
        end
        if r.mark and r.drawn < 1 and self.at - r.mark_at < 0.25 then return end
        r.mark = nil
        phase(self, r, "roll")
        r.t0, r.frames, r.worst = self.at, 0, 0
        line(self, "SHOT", s.id, "start", string.format("%.3f", self.at), "wall=" .. tostring(port.wall and port.wall() or ""), "seconds=" .. s.seconds, "slow=" .. r.slow)
        tell(self, self.at)
    end
    if r.phase == "roll" then
        local t = (self.at - r.t0) * r.slow
        if t < s.seconds then
            if r.frames > 0 then r.worst = math.max(r.worst, self.at - r.last) end
            r.frames, r.last = r.frames + 1, self.at
            draw(self, r, t, dt)
            if r.walk and not self.owed.walk and t >= (s.actor.walk.t or 0) then
                owe(self, "walk")
                local w = s.actor.walk
                port.walk(r.walk[1], r.walk[2], r.walk[3], w.speed or 1, w.heading and r.home.frame.heading + math.rad(w.heading) or nil, (s.seconds + (s.after or 1)) / r.slow + 2)
            end
            local list = s.orders or {}
            if r.doing then
                local done, why = follow(self, r, r.doing)
                if done == nil then line(self, "ORDER", s.id, r.doing.order, "failed", why) end
                if done ~= false then r.doing, r.next = nil, r.next + 1 end
            elseif list[r.next] and t >= (list[r.next].t or 0) then
                local done, why = follow(self, r, list[r.next])
                if done == nil then line(self, "ORDER", s.id, list[r.next].order, "failed", why) end
                if done ~= false then r.doing, r.next = nil, r.next + 1 end
            end
            return
        end
        draw(self, r, s.seconds, dt)
        line(self, "SHOT", s.id, "end", string.format("%.3f", self.at), "frames=" .. r.frames, string.format("worst=%.0fms", r.worst * 1000))
        phase(self, r, "after")
        if s.mark ~= false then r.mark, r.drawn = "stop", 0 end
        return
    end
    if r.phase == "after" then
        draw(self, r, s.seconds, dt)
        if r.mark and (r.drawn >= 1 or self.at - r.since > 0.25) then r.mark = nil end
        if self.at - r.since < (s.after or 1) / r.slow then return end
        if s.stay then self.owed.seat, self.owed.app = nil, nil end
        self:stop("done")
    end
end

-- The free camera ---------------------------------------------------------------------------------------------------------------

function C:_free()
    if hook(self, "app_open") == true or hook(self, "editing") == true then return line(self, "FREE", "refused", "the app or the edit mode is open") end
    local x, y, z, pitch, yaw, fov = self.port.camera()
    if not x then return line(self, "FREE", "refused", "no camera") end
    owe(self, "camera")
    if self.port.lock(fov) ~= true then
        self:_settle()
        return line(self, "FREE", "refused", "the view could not be held")
    end
    self.free = { x = x, y = y, z = z, pitch = pitch, yaw = yaw, fov = fov, speed = 2, x0 = x, y0 = y, z0 = z, used = self.at, skip = 2 }
    line(self, "FREE", "start")
    pcall(self.say, "Free camera. Mouse and W A S D (or Z Q S D). E up, C down. 1 2: speed. 3 4: field. B: save. J: stop.")
    tell(self, self.at)
end

function C:_fly(f, dt)
    local port = self.port
    port.hold(dt)
    local function down(n) local on = port.key(n) == true if on then f.used = self.at end return on end
    -- The mouse turns the game's own camera, which is hidden: ours turns as much.
    local lp, ly = port.look()
    if lp then
        if f.skip > 0 or not f.lp then
            f.skip = math.max(0, f.skip - 1)
        else
            local dy = (ly - f.ly + math.pi) % (2 * math.pi) - math.pi
            local dp = lp - f.lp
            if math.abs(dy) + math.abs(dp) > 1e-5 then f.used = self.at end
            local k = f.fov / 50
            f.yaw, f.pitch = f.yaw + dy * k, clamp(f.pitch + dp * k, -1.5, 1.5)
        end
        f.lp, f.ly = lp, ly
        -- It stops near one radian up or down: put back level before it gets there.
        if math.abs(lp) > 0.7 and f.skip == 0 and (f.tries or 0) < 3 then
            f.tries = (f.asked and math.abs(lp) >= math.abs(f.asked) - 0.05) and (f.tries or 0) + 1 or 0
            f.asked = lp
            port.recenter()
            f.skip = 2
        elseif math.abs(lp) <= 0.7 then
            f.asked = nil
        end
    end
    if down("slower") then f.speed = math.max(0.1, f.speed * (1 - dt)) elseif down("faster") then f.speed = math.min(30, f.speed * (1 + dt)) end
    if down("tighter") then f.fov = math.max(10, f.fov - 12 * dt) elseif down("wider") then f.fov = math.min(100, f.fov + 12 * dt) end
    local a = (down("ahead") and 1 or 0) - (down("back") and 1 or 0)
    local r = (down("right") and 1 or 0) - (down("left") and 1 or 0)
    local u = (down("up") and 1 or 0) - (down("down") and 1 or 0)
    -- Never a jerk: the speed comes and goes in a third of a second.
    local cp, sp, cy, sy = math.cos(f.pitch), math.sin(f.pitch), math.cos(f.yaw), math.sin(f.yaw)
    local want = { (-sy * cp * a + cy * r) * f.speed, (cy * cp * a + sy * r) * f.speed, (sp * a + u) * f.speed }
    local k = math.min(1, dt * 6)
    f.v = mix3(f.v or { 0, 0, 0 }, want, k)
    local p = { f.x + f.v[1] * dt, f.y + f.v[2] * dt, f.z + f.v[3] * dt }
    local home = { f.x0, f.y0, f.z0 }
    local d = far(p, home)
    if d > C.ROAM then p = mix3(home, p, C.ROAM / d) end
    f.x, f.y, f.z = p[1], p[2], p[3]
    port.pose(f.x, f.y, f.z, f.pitch, 0, f.yaw)
    port.field(f.fov)
    if port.tap("save") then
        f.used = self.at
        self:save()
    end
    if self.at - f.used > C.IDLE then self:stop("nobody at the keys") end
end

-- The place of the free camera, in the frame of the home he is in when there is one: to the log and to the storage.
function C:save()
    local f = self.free
    if not f then return nil end
    local eye = { f.x, f.y, f.z }
    local cp = math.cos(f.pitch)
    local look = { f.x - math.sin(f.yaw) * cp * 3, f.y + math.cos(f.yaw) * cp * 3, f.z + math.sin(f.pitch) * 3 }
    local h = hook(self, "home", nil)
    local p = { home = h and h.id or nil, frame = h and "home" or "world", fov = f.fov }
    p.eye, p.look = h and C.plan(h.frame, eye) or eye, h and C.plan(h.frame, look) or look
    for _, q in ipairs({ p.eye, p.look }) do for i = 1, 3 do q[i] = math.floor(q[i] * 1000 + 0.5) / 1000 end end
    p.fov = math.floor(p.fov * 10 + 0.5) / 10
    local ok, n = pcall(self.port.save, p)
    self.saved = ok and n or self.saved + 1
    line(self, "POINT", self.saved, p.home or "world", string.format("{ eye = { %.3f, %.3f, %.3f }, look = { %.3f, %.3f, %.3f }, fov = %.1f }",
        p.eye[1], p.eye[2], p.eye[3], p.look[1], p.look[2], p.look[3], p.fov))
    pcall(self.say, "Camera position " .. tostring(self.saved) .. " saved.")
    return p
end

-- Every tick -----------------------------------------------------------------------------------------------------------------------

function C:_step(dt)
    local port = self.port
    if self.lost == false then
        self.lost = port.noted() or nil
        if self.lost then line(self, "RECOVER", "a former run ended in the middle of a shot") end
    end
    if self.lost and port.recover(self.lost) == true then
        self.lost = nil
        pcall(port.note, nil)
    end
    if self:active() then
        if port.tap("stop") then
            self.queue = {}
            self:stop("key")
        elseif self.at >= self.watch_at then
            self.watch_at = self.at + C.WATCH
            local s, why = port.signs(), nil
            for name in pairs(C.ALIVE) do if s[name] then why = name end end
            local gen = hook(self, "gen")
            if self.gen ~= nil and gen ~= self.gen then why = why or "another save" end
            self.gen = gen
            if why then
                self.queue = {}
                self:stop(why)
            end
        end
    else
        self.gen = hook(self, "gen")
    end
    -- What is owed first: nothing new begins before the game is as it was.
    if not self:active() and next(self.owed) ~= nil then
        if self.at < self.owed_at then return end
        self.owed_at = self.at + C.OWED
        if not self:_settle() then return end
    end
    local p = self.queue[1]
    if p and (p.cmd == "stop" or not self:active() or self.free) then
        table.remove(self.queue, 1)
        if p.cmd == "stop" then return self:stop(p.why or "asked") end
        if self.free then self:stop("a shot is asked") if next(self.owed) ~= nil then table.insert(self.queue, 1, p) return end end
        if p.cmd == "shot" then self:_shot(p.shot)
        elseif p.cmd == "again" then if self.last then self:_shot(self.last) end
        elseif p.cmd == "free" then self:_free()
        else line(self, "UNKNOWN", p.cmd) end
    end
    if self.run then self:_play(self.run, dt) elseif self.free then self:_fly(self.free, dt) end
    if self:active() and self.at >= self.beat_at then tell(self, self.at) end
end

-- Never raises. An error ends the shot and gives everything back.
function C:step(dt)
    local okN, now = pcall(self.port.now)
    self.at = okN and type(now) == "number" and now or self.at + (dt or 0)
    self.stepped = self.at
    local ok, err = pcall(self._step, self, dt or 0)
    if ok then return true end
    self.faults = self.faults + 1
    if self.faults <= 10 then line(self, "ERROR", err) end
    self.queue = {}
    pcall(self.stop, self, "error")
    return false
end

-- The script ends: all that can be given back is, now.
function C:unload()
    self.queue = {}
    pcall(self.stop, self, "unload")
    if next(self.owed) ~= nil then pcall(self._settle, self) end
end

return C
