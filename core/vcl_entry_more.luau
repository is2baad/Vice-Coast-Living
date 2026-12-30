-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_entry that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local E = require("vcl_entry")
local sin, cos, min, max, abs, floor = math.sin, math.cos, math.min, math.max, math.abs, math.floor
local own = require("vcl_entry")._own
local smooth, delta = own.smooth, own.delta
local Page = {}

local function lerp(a, b, k) return a + (b - a) * k end
local function walked(list, t)
    local x = max(0, min(#list - 1.001, t / 0.125))
    local i = floor(x)
    return lerp(list[i + 1], list[i + 2], x - i)
end
local function when(list, way, last)
    for i = 1, #list - 1 do
        local a, b = list[i], list[i + 1]
        if way <= b then return ((i - 1) + (b > a and max(0, way - a) / (b - a) or 0)) * 0.125 end
    end
    return last
end
function Page.adv(t) return walked(E.ADV, t) end
function Page.time_at(way) return when(E.ADV, way, E.LEN) end
function Page.locked_adv(t) return walked(E.LOCKED_ADV, t) end
function Page.locked_time(way) return when(E.LOCKED_ADV, way, E.LOCKED_LEN) end
function Page.angle(t)
    local s = E.SWING
    if t <= s[1][1] then return 0 end
    for i = 2, #s do
        if t <= s[i][1] then return lerp(s[i - 1][2], s[i][2], (t - s[i - 1][1]) / (s[i][1] - s[i - 1][1])) end
    end
    return s[#s][2]
end
-- (d, l) of a door, in the world.
function Page.at(door, d, l)
    local fx, fy, rx, ry = -sin(door.h), cos(door.h), cos(door.h), sin(door.h)
    local s = l * door.side
    return door.x - fx * d + rx * s, door.y - fy * d + ry * s
end
-- A world point as (d, l) of a door.
function Page.from(door, x, y)
    local fx, fy, rx, ry = -sin(door.h), cos(door.h), cos(door.h), sin(door.h)
    local dx, dy = x - door.x, y - door.y
    return -(dx * fx + dy * fy), (dx * rx + dy * ry) * door.side
end
-- The same door walked through the other way.
function Page.reverse(door)
    return { x = door.x, y = door.y, z = door.z, h = door.h + math.pi, side = -door.side }
end
-- The width told by the name of a door of the game: "_1m1_" is 1.10 m, "_m825_" 0.825 m.
function Page.width(model)
    if type(model) ~= "string" then return nil end
    local a, b = string.match(model, "_(%d?)m(%d*)_%w+_%w+$")
    if not a or (a == "" and b == "") then return nil end
    return tonumber((a == "" and "0" or a) .. "." .. (b == "" and "0" or b))
end
-- Without a leaf that is known: a door on the wall he faces, the handle on his right.
function Page.of_wall(x, y, z, h, wx, wy)
    local door = { x = wx, y = wy, z = z, h = h, side = 1 }
    door.x, door.y = E.at(door, 0, -E.LINE)
    return door
end
-- The street door of a home, for who comes in.
function Page.street(self, id, h, x, y, z, heading)
    local f, foot = self.doors[id], z - 1
    if f and f.model then return E.of_leaf(f.x, f.y, foot, f.h, f.width, x, y), true end
    -- The wall in front of the spot of the home, else the one he looks at (a home saved while he walked past its door).
    for _, way in ipairs({ h.heading, heading }) do
        local fx, fy = -sin(way), cos(way)
        local ok, wx, wy = pcall(self.port.ray, x, y, z + 0.1, x + fx * 2.2, y + fy * 2.2, z + 0.1)
        if ok and wx then return E.of_wall(x, y, foot, way, wx, wy), false end
    end
    return nil
end
-- kind: "in" or "out". from, to: the door he uses and the one he comes out of, both for the way he walks.
-- leaf: { turn(degrees), solid(on) } of the room's door. pass: he opens with his badge (right-hand doors only).
-- real: from and to are the same door, and he simply walks through it.
function Page.start(self, kind, from, to, leaf, pass, real)
    if not self:able() then return false, "off" end
    local x, y, z, h = self.port.where()
    if type(x) ~= "number" then return false, "no player" end
    local d, l = E.from(from, x, y)
    if d < 0.1 or d > 2.6 or abs(l - E.LINE) > 1.6 then return false, "too far" end
    self.job = { kind = kind, from = from, to = to, leaf = leaf, phase = "load", t = 0, age = 0, d = d, l = l, h = h, z = z, clip = E.CLIPS[from.side] }
    local j = self.job
    j.real = real or nil
    if pass and not real and from.side == 1 then
        j.clip, j.pass = E.PASS, true
    end
    j.len, j.rate, j.line = j.clip.len or E.LEN, j.clip.rate or E.RATE, j.clip.line or E.LINE
    j.cut, j.stop, j.latch = j.clip.cut or E.CUT, j.clip.stop or E.STOP, j.clip.latch or E.LATCH
    j.late = j.cut - E.CUT      -- the leaf follows the same table, this much later
    return true
end
-- He tries the handle of a door that stays shut. Only at a leaf that is known. Changes nothing but his gesture.
-- own: the door of a home on site, which is ours.
function Page.refuse(self, id, own)
    local f = self.doors[id]
    if not (own or f and f.model) or self.trying or not self:able() then return false end
    local x, y, z, heading = self.port.where()
    if type(x) ~= "number" then return false end
    local door = own or E.of_leaf(f.x, f.y, z - 1, f.h, f.width, x, y)
    local d, l = E.from(door, x, y)
    if d < 0.1 or d > 1.9 or abs(l - E.LINE) > 1.2 then return false end
    self.trying = { door = door, d = d, l = l, h = heading, z = z, t = 0, phase = "load", clip = E.LOCKED[door.side] }
    return true
end
-- Where he stands now, for a gesture about to begin. False when that is no longer at the door.
function Page._stands(self, j, door, far, aside)
    local x, y, z, h = self.port.where()
    if type(x) ~= "number" then return false end
    local d, l = E.from(door, x, y)
    if d < 0.1 or d > far or abs(l - E.LINE) > aside then return false end
    j.d, j.l, j.h, j.z = d, l, h, z
    return true
end
function Page._try(self, dt)
    local j, P = self.trying, self.port
    j.t = j.t + dt
    if j.phase == "load" then
        if P.ready(j.clip) and not self:_stands(j, j.door, 1.9, 1.2) then
            self.trying = nil
        elseif P.ready(j.clip) then
            j.t0 = max(E.T0, min(1.3, E.locked_time(E.LOCKED_PLANE - j.d)))
            j.d0, j.turn = E.LOCKED_PLANE - E.locked_adv(j.t0), delta(j.h, j.door.h)
            j.need = max(E.PLACE, abs(j.d0 - j.d) / 1.6, abs(E.LOCKED_LINE - j.l) / 1.6, abs(j.turn) / E.SPIN)
            j.phase, j.t = "place", 0
        elseif j.t > E.WAIT then
            self.trying = nil
        end
    elseif j.phase == "place" then
        local k = smooth(j.t / j.need)
        local x, y = E.at(j.door, lerp(j.d, j.d0, k), lerp(j.l, E.LOCKED_LINE, k))
        P.put(x, y, j.z, j.h + j.turn * k)
        if j.t >= j.need then
            P.play(j.clip, j.t0 / E.LOCKED_LEN, E.RATE)
            j.phase, j.t = "try", 0
        end
    else
        local clock = j.t0 + j.t * E.RATE
        if clock >= E.LOCKED_TOUCH and not j.heard then
            j.heard = true
            self:_sound("locked", j.door)
        end
        if clock >= E.LOCKED_STOP or j.t > 0.4 and not P.playing(j.clip) then
            P.stop(j.clip, 0.3)
            self.trying = nil
        end
    end
end
local function follow(door, d, l, z, low)
    local F = E.FOLLOW
    -- He leaves the line of the vestibule only once inside: the view stays in the middle of the doorway.
    local cd, cl = d + F.back, lerp(l, E.WIDTH / 2, 0.5) - F.aside
    local x, y = E.at(door, cd, cl)
    local tx, ty = E.at(door, d - F.ahead, lerp(l, E.WIDTH / 2, 0.3))
    return x, y, min(z + F.up, low or 99), tx, ty, z + F.tup, F.fov
end
local function closeup(door)
    local C = E.CLOSEUP
    local x, y = E.at(door, C.d, C.l)
    local tx, ty = E.at(door, C.td, C.tl)
    return x, y, door.z + C.up, tx, ty, door.z + C.tup, C.fov
end
local function blend(a, b, k)
    local out = {}
    for i = 1, 7 do out[i] = lerp(a[i], b[i], k) end
    return out
end
-- From the view of the game to another one: round him, never through him nor through the door.
local function around(a, b, cx, cy, door, k)
    local out = blend(a, b, k)
    local ax, ay, bx, by = a[1] - cx, a[2] - cy, b[1] - cx, b[2] - cy
    local ra, rb = math.sqrt(ax * ax + ay * ay), math.sqrt(bx * bx + by * by)
    if ra < 0.05 or rb < 0.05 then return out end
    -- The angle is counted from behind him, so that the way round never crosses the door.
    local back = door.h - math.pi / 2
    local ta, tb = delta(back, math.atan2(ay, ax)), delta(back, math.atan2(by, bx))
    local t, r = back + lerp(ta, tb, k), lerp(ra, rb, k)
    out[1], out[2] = cx + cos(t) * r, cy + sin(t) * r
    local d, l = E.from(door, out[1], out[2])
    if d < E.NEAR then out[1], out[2] = E.at(door, E.NEAR, l) end
    return out
end
function Page._sound(self, name, door)
    if not self.port.sound then return end
    local x, y = E.at(door, 0, E.HANDLE)
    pcall(self.port.sound, name, x, y, door.z + 1.05)
end
-- One tick. Returns nil while nothing special happens, "cut" on the tick he was moved, "done" at the end, or "failed"
-- and why: before the cut he is where he was; after it he is at the other door.
function Page.step(self, dt)
    local j, P = self.job, self.port
    if not j then return "failed", "no passage" end
    local ok, a, b = pcall(self._step, self, j, P, dt)
    if ok then
        if a == "failed" then self:_drop(b) end
        return a, b
    end
    self.faults = self.faults + 1
    self.log("VCL|ENTRY|ERROR|" .. self.faults .. "|" .. tostring(a))
    self:_drop("error")
    return "failed", "error"
end
function Page._step(self, j, P, dt)
    j.t = j.t + dt
    if j.phase == "load" then
        if not P.ready(j.clip) then
            if j.t > E.WAIT then return "failed", "gesture not read" end
            return nil
        end
        if not j.real then
            if not P.view_on() then return "failed", "no view" end
            j.eye = { P.view_now() }
            if type(j.eye[7]) ~= "number" then return "failed", "no view" end
        end
        -- He could still walk while the gesture was read.
        if not self:_stands(j, j.from, 2.6, 1.6) then return "failed", "moved" end
        -- Where the clip starts: where he stands, when that is in its range.
        if j.pass then
            j.t0, j.d0 = j.clip.t0, j.clip.d
        else
            j.t0 = max(E.T0, min(E.T1, E.time_at(E.PLANE - j.d)))
            j.d0 = E.PLANE - E.adv(j.t0)
        end
        j.turn = delta(j.h, j.from.h)
        j.need = max(E.PLACE, abs(j.d0 - j.d) / 1.6, abs(j.line - j.l) / 1.6, abs(j.turn) / E.SPIN)
        j.phase, j.t = "place", 0
        return nil
    end
    if j.phase == "place" then
        local k = smooth(j.t / j.need)
        local x, y = E.at(j.from, lerp(j.d, j.d0, k), lerp(j.l, j.line, k))
        P.put(x, y, j.z, j.h + j.turn * k)
        if not j.real then
            local v = around(j.eye, { closeup(j.from) }, x, y, j.from, k * 0.6)
            P.view(v[1], v[2], v[3], v[4], v[5], v[6], v[7])
        end
        if j.t >= j.need then
            P.play(j.clip, j.t0 / j.len, j.rate)
            j.phase, j.t, j.clock = "hand", 0, j.t0
        end
        return nil
    end
    j.clock = j.clock + dt * j.rate
    j.age = j.age + dt
    if j.age > 0.4 and j.clock < j.stop - 0.1 and not P.playing(j.clip) then
        return "failed", "the game stopped the gesture"
    end
    if j.phase == "hand" then
        local span = min(1.1, (j.cut - 0.06 - j.t0) / j.rate)
        if not j.real then
            local cx, cy = P.where()
            local v = around(j.eye, { closeup(j.from) }, cx, cy, j.from, lerp(0.6, 1, smooth(j.t / max(0.05, span))))
            P.view(v[1], v[2], v[3], v[4], v[5], v[6], v[7])
        end
        if j.pass and j.clock >= j.clip.reader and not j.badge then
            j.badge = true
            self:_sound("unlock", j.from)
        end
        if j.clock >= j.latch - 0.10 and not j.heard then
            j.heard = true
            self:_sound("handle", j.from)
        end
        if j.kind == "out" and not j.real and j.clock > E.SWING[1][1] then
            if not j.soft then j.leaf.solid(false) j.soft = true end
            j.leaf.turn(-min(E.AJAR, E.angle(j.clock)))
        end
        if j.clock >= j.cut then
            local x, y, z = P.where()
            local d, l = E.from(j.from, x, y)
            if j.real then
                j.leaf.solid(false)
                j.phase, j.t, j.floor, j.last = "through", 0, z, { d = d, l = l }
                self:_after(j, P)
                return "cut"
            end
            local turn = delta(j.from.h, j.to.h)
            if j.kind == "out" then d = -E.OUTSIDE end
            j.leaf.solid(false)
            x, y = E.at(j.to, d, l)
            z = j.to.z + (z - j.from.z)
            if abs(turn) > E.TURN then
                P.put(x, y, z, j.to.h)
                P.play(j.clip, j.clock / j.len, j.rate)
                j.age = 0
            else
                P.shift(x, y, z)
            end
            j.phase, j.t, j.floor = "through", 0, z
            j.last = { d = d, l = l }
            self:_after(j, P)
            return "cut"
        end
        return nil
    end
    -- Through: he walks on by himself, the view opens.
    if j.phase == "through" then
        local x, y, z = P.where()
        if type(x) ~= "number" then return "failed", "no player" end
        if z < j.floor - 0.6 then return "failed", "no floor" end
        j.last.d, j.last.l = E.from(j.to, x, y)
        self:_after(j, P)
        local over = (j.real or j.kind == "in") and j.stop or j.cut + 0.75
        if j.clock >= over or (j.real or j.kind == "in") and j.age > 0.6 and not P.playing(j.clip) then
            P.stop(j.clip, 0.25)
            if not j.real then P.view_off(E.BACK) end
            local wide = E.angle(j.clock - j.late)
            self.closing = { leaf = j.leaf, door = j.to, t = -0.8, watch = (j.real or j.kind == "in") and (j.real and 0.7 or 3) or nil, from = j.kind == "in" and wide or j.real and -wide or -E.AJAR }
            self.job = nil
            self.warm = j.kind == "in" and math.huge or self.clock + E.AHEAD
            return "done"
        end
        return nil
    end
    return "failed", "phase"
end
-- The view after the cut, and the leaf.
function Page._after(self, j, P)
    if j.real then
        -- The door of a home on site opens the way he walks: into the room, or out to the street.
        j.leaf.turn((j.kind == "in" and 1 or -1) * E.angle(j.clock - j.late))
        return
    end
    if j.kind == "in" then
        j.leaf.turn(E.angle(j.clock - j.late))
        local near = { closeup(j.to) }
        local far = { follow(j.to, j.last.d, j.last.l, j.to.z, j.to.z + E.CEILING - 0.25) }
        local v = blend(near, far, smooth(j.t / 0.75))
        P.view(v[1], v[2], v[3], v[4], v[5], v[6], v[7])
    else
        -- In the street: behind him, along the wall of the door, as near as the place allows.
        local x, y = E.at(j.to, j.last.d + 0.28, j.last.l - 1.0)
        local tx, ty = E.at(j.to, j.last.d - 2.5, E.LINE)
        if not j.street then
            local hx, hy = E.at(j.to, j.last.d, j.last.l)
            local ok, wx, wy = pcall(P.ray, hx, hy, j.to.z + 1.6, x, y, j.to.z + 1.6)
            j.street = ok and wx and 0.45 or 1
        end
        x, y = E.at(j.to, j.last.d + 0.28, j.last.l - 1.0 * j.street)
        P.view(x, y, j.to.z + 1.62, tx, ty, j.to.z + 1.4, 50)
    end
end

return require("vcl_memory").page("vcl_entry_more", Page)
