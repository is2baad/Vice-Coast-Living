-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_fridge that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local G = require("vcl_geometry")
local Reach = require("vcl_reach")
local Fridge = require("vcl_fridge")
local abs, sqrt, max, min = math.abs, math.sqrt, math.max, math.min
local own = require("vcl_fridge")._own
local flat, world, HAND = own.flat, own.world, own.HAND
local Page = {}

-- The same, seen from the fridge: metres to his right of its middle, metres before its front.
local function before(p, s, x, y)
    local cs, sn, dx, dy = math.cos(p.h), math.sin(p.h), x - p.x, y - p.y
    return dx * cs + dy * sn, dx * sn - dy * cs - s.front
end
-- Where he is out of the way of the leaf, however far it opens: outside the circle its end goes round. From (side, gap): there already, or
-- a step back, by itself or with one away from the hinge: the places, the best first ; none: too far from the front, or no known hinge.
local function round(s) local q = s.hinge return sqrt(q[3] ^ 2 + (s.front - q[2]) ^ 2) + Fridge.BODY end
function Page.clear(s, side, gap)
    return s.hinge ~= nil and flat(side, gap + s.front, s.hinge[1], s.hinge[2]) >= round(s) - 0.01
end
function Page.aside(s, side, gap)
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
-- The ways for a fridge: the clips made for it only on the very model they were made for.
function Page.ways(s) return Fridge.MADE and s.exact and Fridge.SETS[s.set] or { HAND } end
-- Where he may stand for it, the best first: metres to the right of the middle, metres before the front.
function Page.places(s)
    local out, first = {}, Fridge.ways(s)[1].at
    if first then out[1] = first end
    if s.grip then out[#out + 1] = { max(0.1 - s.half, min(s.half - 0.1, s.grip - 0.12)), Fridge.BEFORE } end      -- his hand is 0.12 m to his right
    -- Then its middle, and its two sides: a wardrobe or a chair may stand before the other half.
    for _, x in ipairs({ 0, s.half, -s.half }) do out[#out + 1] = { x, Fridge.BEFORE } end
    return out
end
local NO_GRIP = { 0, 0, 0, 0, 0, 0 }
function Page._say(self, key, line)
    if self.said[key] == line then return end
    self.said[key] = line
    pcall(self.log, "VCL|FRIDGE|" .. line)
end
local function same(a, b)
    return a.e == b.e and a.model == b.model and abs(a.x - b.x) + abs(a.y - b.y) + abs(a.z - b.z) < 0.01 and abs(G.delta(a.h, b.h)) < 0.01
end
function Page._begin(self, n, x, y, z, h, who)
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
function Page._stage(self, name)
    self.job.stage, self.job.at = name, self.clock
end
-- A call of the game that is only an ornament: when it fails the scene goes on without it.
function Page._ask(self, what, fn, ...)
    local ok, res = pcall(fn, ...)
    if ok then return res end
    self:_say("ask/" .. what, "FAILED|" .. what .. "|" .. tostring(res))
    return false
end
-- The poses of the scene -----------------------------------------------------------------------------------------------------
-- A clip is asked to end and the next one blends in; a scenario is cut. He stays "posed" for release, which makes sure.
function Page._unpose(self, j)
    if j.posed then self:_ask("stop", self.port.stop, j.scenario == true) end
end
-- The next way he may take of j.ways, or none. Then the stage "load", which waits for its clips.
function Page._next(self)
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
function Page._refuse(self, why)
    local way = self.job.way
    self.refused[way.name] = self.clock + Fridge.REFUSED
    self:_say("no/" .. way.name, "REFUSED|" .. way.name .. "|" .. why)
    self:_next()
end
function Page._play(self, clip)
    local j = self.job
    j.posed, j.seen, j.clip_at, j.clip, j.scenario = true, nil, self.clock, clip, j.way.scenario ~= nil
    return self:_ask("start", self.port.start, j.way, clip, j.h) ~= false
end
-- The pose carries him into the fridge, or off: it is cut, he is put back, and the scene goes on without it.
function Page._carried(self, x, y, z)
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
function Page._taken(self)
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
function Page._door_clip(self, clip)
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
function Page._door_watch(self)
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
function Page._open(self)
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
function Page._shut(self)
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
function Page._fetch(self)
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
function Page._run(self)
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
function Page._enter(self, stage)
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
function Page._at_fridge(self, t)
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
function Page._use(self, t)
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

return require("vcl_memory").page("vcl_fridge_more", Page)
