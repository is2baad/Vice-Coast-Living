-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_handwork that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local Reach = require("vcl_reach")
local W = require("vcl_handwork")
local abs, sqrt, max, min = math.abs, math.sqrt, math.max, math.min
local Page = {}

local NO_GRIP = { 0, 0, 0, 0, 0, 0 }
local function grip(j)
    local of = W.GRIPS[j.tool]
    return of and j.way and of[j.way.name] or NO_GRIP
end
local function flat(ax, ay, bx, by) return sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end
local function delta(a, b)
    local d = (a - b) % (2 * math.pi)
    return d > math.pi and d - 2 * math.pi or d
end
function Page._say(self, key, line)
    if self.said[key] == line then return end
    self.said[key] = line
    pcall(self.log, "VCL|HANDWORK|" .. line)
end
-- Where the task on offer is, for the prompt (vcl_prompt): x, y, z, or nil.
function Page.spot(self)
    local n = self.near
    if self.job or not n then return nil end
    return n.x, n.y, n.task.z
end
function Page.draw(self, D)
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
function Page._look(self, x, y, z, h)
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
function Page._sees(self, t, x, y, feet, tx, ty)
    if not self.port.ray or t.any_height or t.stand and t.stand.x1 then return true end
    local d = flat(x, y, tx, ty)
    if d < W.SEEN + 0.2 then return true end
    local k, z = (d - W.SEEN) / d, feet + 1.35
    return self.port.ray(x, y, z, x + (tx - x) * k, y + (ty - y) * k, z) == nil
end
function Page._begin(self, near, x, y, z, h, who)
    local t = near.task
    self.near, self.quiet_until = nil, self.clock + 0.5
    self:_hint(nil)
    -- What can fail is asked before the materials are paid.
    local health = self.port.health and self.port.health() or nil
    local ok, yes, text = pcall(t.begin or function() return true end)
    if not ok or yes ~= true then
        if not ok then self:_say("begin", "ERROR|begin|" .. tostring(yes)) end
        if self.o.say then self.o.say(ok and type(text) == "string" and text or "This cannot be done right now. Try again in a moment.") end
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
function Page._approach(self, x, y, z, h, near)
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
function Page._walk(self, j)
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
function Page._stage(self, j)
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
function Page._change(self, j, tool, anim)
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
function Page._ornament(self, fn)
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
function Page._next(self, j)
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
function Page._refuse(self, j)
    self.refused[j.way.name] = self.clock + W.REFUSED
    self:_say("no/" .. j.way.name, "REFUSED|" .. j.way.name)
    return self:_next(j)
end
-- One of the other clips of this way, between two rounds of the plain one. True: it plays.
function Page._other(self, j)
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
function Page._pose(self, j)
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
function Page._tool(self, j)
    if j.asked then return end
    if j.way and j.way.pole then
        j.tool, j.pole = j.wall and j.way.pole or nil, true
    end
    if not j.tool then return end
    j.asked, j.tooled = true, true
    if self.port.tool(j.tool) == false then j.held = false end
end
-- How much of its full speed the work goes at, 0 to 1: by itself, or with the player's own movement.
function Page._effort(self, j)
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
function Page._act(self, j)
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
function Page._noise(self, j, effort, blow)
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
-- At a car, once he is in his pose: a view of his hands (vcl_handwork_port, watch). Not for the short gesture that puts a piece of equipment down.
W.WATCH = 0.7               -- seconds in the pose before it
function Page._eye(self, j)
    local port = self.port
    if j.eye then return port.watching(self.dt) end
    if j.eye == false or j.task.kind ~= "car" or j.seconds <= 2 or not port.watch or j.walk or not j.posed or not j.at then return end
    if self.clock - j.at < W.WATCH then return end
    j.eye = port.watch(j.h) == true
end
function Page._run(self)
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
    if j.eye ~= false and not pcall(self._eye, self, j) then     -- without its view the work goes on as it did
        j.eye, self.seeing = false, true
        self:_blind()
    end
end

return require("vcl_memory").page("vcl_handwork_more", Page)
