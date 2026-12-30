-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_wall_use that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local Reach = require("vcl_reach")
local U = require("vcl_wall_use")
local sqrt, abs, max, min, sin, cos = math.sqrt, math.abs, math.max, math.min, math.sin, math.cos
local own = require("vcl_wall_use")._own
local fits = own.fits
local Page = {}

local function clamp(v, a, b) return max(a, min(b, v)) end
-- spot: { x, y (the point he touches), z (the floor), nx, ny (from the wall into the room) } ; act(): what happens at the touch
function Page.begin(self, kind, spot, act)
    if self.job or self.owing then return false end
    self.job = { kind = kind, spot = spot, act = act, n = 0, state = "next", t = 0, health = self.port.health and self.port.health() or nil }
    return true
end
function Page._touch(self)
    local j = self.job
    if not j or j.touched then return end
    j.touched = true
    if j.act then j.act() end
end
-- The game has the player again. hard: at once (he is hit, the script stops); else the clip fades.
function Page._free(self, hard)
    local ok, done = pcall(self.port.stop, hard)
    self.owing = not ok or done == false
    self.owe_at = self.clock + 0.5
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
Page.next_way = next_way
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
Page.start = start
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
Page.walk = walk
-- The hand, seen from where he stands: how far out, how far to his right, how high above the floor.
local function reach(self, j)
    if not self.port.hand then return nil end
    local ok, x, y, z = pcall(self.port.hand)
    if not ok or type(x) ~= "number" then return nil end
    local dx, dy = x - j.x, y - j.y
    return -dx * sin(j.h) + dy * cos(j.h), dx * cos(j.h) + dy * sin(j.h), z - (j.z - U.STAND)
end
Page.reach = reach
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
Page.finish = finish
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
Page.play = play
-- Has the game given this model up? "invalid": it does not know it. "failed" is only an object that did not come in time, or a
-- request that found no room: the model is given up when none of them stands and each was asked for twice.
function Page.given_up(ents, model)
    local all = true
    for _, e in pairs(ents) do
        if e.model == model then
            if e.state == "invalid" then return true end
            if e.state ~= "failed" or (e.tries or 0) < 2 then all = false end
        end
    end
    return all
end

return require("vcl_memory").page("vcl_wall_use_more", Page)
