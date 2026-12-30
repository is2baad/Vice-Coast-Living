-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_reach that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local G = require("vcl_geometry")
local Entry = require("vcl_entry")
local R = require("vcl_reach")
local sin, cos, min, max, abs, sqrt, pi = math.sin, math.cos, math.min, math.max, math.abs, math.sqrt, math.pi
local own = require("vcl_reach")._own
local PUSH, TAKE = own.PUSH, own.TAKE
local Page = {}

-- The way to a place ----------------------------------------------------------------------------------------------------
-- opts: speed, spin, least, most (seconds)
function Page.path(x, y, h, tx, ty, th, opts)
    opts = opts or {}
    local turn = G.delta(th, h)
    local far = sqrt((tx - x) ^ 2 + (ty - y) ^ 2)
    local time = max(opts.least or R.LEAST, far / (opts.speed or R.WALK), abs(turn) / (opts.spin or R.SPIN))
    if opts.most then time = min(time, opts.most) end
    return { x = x, y = y, h = h, dx = tx - x, dy = ty - y, turn = turn, time = time, far = far }
end
-- Where he is t seconds after the start: x, y, heading, and whether he is there.
function Page.at(p, t)
    local k = max(0, min(1, t / p.time))
    k = k * k * (3 - 2 * k)
    return p.x + p.dx * k, p.y + p.dy * k, G.norm(p.h + p.turn * k), t >= p.time
end
-- Was he hit between two readings of his health? The game also lets it drift by itself (a switch was once taken for a blow, 27 Dec
-- 2026): less than a fiftieth of it is no blow.
function Page.hurt(was, now)
    return type(was) == "number" and type(now) == "number" and now < was - max(0.5, 0.02 * was)
end
-- Can he stand at tx, ty, coming from x, y ? z: his origin. free: nothing within half a body on the sides of the place either.
function Page.room(ray, x, y, z, tx, ty, free)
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
-- One step to x, y with the game's own walk. The keys end it at once ; so does whatever needs him. False: it cannot be.
function Page.aside(self, x, y)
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
function Page.stay(self, why)
    if not self.walk then return end
    -- Asked again until the game has let him go.
    local ok, done = pcall(self.port.halt)
    if ok and done ~= false then self.walk = nil else self.walk.over = true end
    if why then pcall(self.say, "ASIDE|" .. why) end
end
-- Do the ways a-b and c-d cross?
local function cross(ax, ay, bx, by, cx, cy, dx, dy)
    local function side(px, py, qx, qy, x, y) return (qx - px) * (y - py) - (qy - py) * (x - px) end
    return side(ax, ay, bx, by, cx, cy) * side(ax, ay, bx, by, dx, dy) < 0 and side(cx, cy, dx, dy, ax, ay) * side(cx, cy, dx, dy, bx, by) < 0
end
-- Through one of these doorways ({ x1, y1, x2, y2 }, ...), or, with `off`, to less than that from one?
function Page.through(ways, ax, ay, bx, by, off)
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
function Page.plan(self, leaf, moves)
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
function Page.come(plan, x, y, h)
    local far = sqrt((plan.sx - x) ^ 2 + (plan.sy - y) ^ 2)
    return R.path(x, y, h or plan.h, plan.sx, plan.sy, plan.door.h, { most = max(R.PLACE, far / R.PACE) })
end
-- act(): what happens when his hand is on it. It always happens, once, unless he falls or the script stops.
function Page.begin(self, plan, act)
    if self.job or self.owing then return false end
    self:stay()
    local path = R.come(plan, plan.x, plan.y, plan.h)
    self.job = { plan = plan, act = act, state = "load", t = 0, age = 0, path = path, health = self.port.health and self.port.health() or nil }
    return true
end
function Page._touch(self)
    local j = self.job
    if not j or j.touched then return end
    j.touched = true
    if j.act then j.act() end
end
-- The game has the player again.
function Page._free(self, hard)
    local ok, done = pcall(self.port.stop, hard)
    self.owing = not ok or done == false
    self.owe_at = self.clock + 0.3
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
Page.measure = measure

return require("vcl_memory").page("vcl_reach_more", Page)
