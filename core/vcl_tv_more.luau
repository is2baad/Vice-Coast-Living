-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_tv that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local G = require("vcl_geometry")
local Tv = require("vcl_tv")
local floor, abs, sqrt, max, min = math.floor, math.abs, math.sqrt, math.max, math.min
local own = require("vcl_tv")._own
local add, dice, ways, key_of, along, spot = own.add, own.dice, own.ways, own.key_of, own.along, own.spot
local Page = {}

-- The picture of a moment: which one of the channel (counted from its first), how far into it (0 to 1), and how much of the
-- next one lies over it.
function Page.shot(row, t)
    local every = row.every or Tv.SHOT
    local k = floor(t / every)
    local left = (k + 1) * every - t
    return k, 1 - left / every, k % 2 == 0 and left < Tv.FADE and 1 - left / Tv.FADE or 0, left
end
-- What part of picture k is seen: u1, v1, u2, v2. It moves slowly across it, nearer or farther, and always fills the glass.
-- glass, a: width over height of the glass and of the picture ; f: 0 to 1 along its time, a little under 0 while it fades in.
function Page.window(k, f, glass, a)
    local d = dice(k + 7)
    local zoom = 1.05 + 0.16 * (d > 0.5 and f or 1 - f)
    local w, h = 1 / zoom, 1 / zoom
    if a > glass then w = w * glass / a else h = h * a / glass end
    local x, y = 0.5 + (dice(k + 21) - 0.5) * 1.1 * (f - 0.5) , 0.5 + (dice(k + 33) - 0.5) * 0.7 * (f - 0.5)
    local u, v = (1 - w) * max(0, min(1, x)), (1 - h) * max(0, min(1, y))
    return u, v, u + w, v + h
end
function Page.canvas(model)
    local g = Tv.glass(model)
    if not g then return nil end
    if ways[model] == nil then
        local shape = (g.x2 - g.x1) / sqrt((g.z2 - g.z1) ^ 2 + (g.y2 - g.y1) ^ 2)
        local k, twin = model:match("(%d%d%l)$"), nil
        if not Tv.CROPS[k] and not g.old and shape >= Tv.TWIN_SHAPE[1] and shape <= Tv.TWIN_SHAPE[2] then k, twin = Tv.TWIN, "prop_am_tv_" .. Tv.TWIN end
        local c = Tv.CROPS[k]
        if c then
            if twin then
                local o = Tv.glass(twin)
                shape = (o.x2 - o.x1) / (o.z2 - o.z1)
            end
            local h = floor(Tv.CANVAS * (c[3] - c[1]) / (c[4] - c[2]) / shape / 32 + 0.5) * 32
            ways[model] = { crop = { u1 = c[1], v1 = c[2], u2 = c[3], v2 = c[4], w = Tv.CANVAS, h = h }, twin = twin,
                key = string.format("%.3f %.3f %.3f %.3f %d", c[1], c[2], c[3], c[4], h) }
        else ways[model] = false end
    end
    return ways[model] or nil
end
-- The channels a method has on this TV.
function Page.channels(method, g)
    if method == "photo" or method == "glass" or method == "dark" then return Tv.PHOTO end
    if method == "screen" then return g.old and Tv.OLD or Tv.WIDE end
    return Tv.DRAWN
end
-- The light a TV throws in the room at this moment: r, g, b and a strength around 1. The picture is cut every second or two.
function Page.glow(row, t)
    local c, k = row.light or { 150, 180, 255 }, floor(t / 1.3)
    if row.pictures then
        -- The room changes when the picture does, with a little life in between.
        local n, _, fade = Tv.shot(row, t)
        local function level(i) return 0.7 + 0.45 * dice(i + 60) end
        local mix = 0.45 * dice(n + 50)
        return floor(c[1] + (255 - c[1]) * mix), floor(c[2] + (255 - c[2]) * mix), floor(c[3] + (255 - c[3]) * mix),
            level(n) + (level(n + 1) - level(n)) * fade + 0.05 * math.sin(t * 5) * dice(floor(t * 2))
    end
    local cut = 0.6 + 0.6 * dice(k)
    if row.flicker then cut = 0.7 + 0.5 * dice(floor(t * 12)) end
    local mix = 0.35 * dice(k + 50)
    return floor(c[1] + (255 - c[1]) * mix), floor(c[2] + (255 - c[2]) * mix), floor(c[3] + (255 - c[3]) * mix), cut
end
function Page._say(self, key, line)
    if self.said[key] == line then return end
    self.said[key] = line
    pcall(self.log, "VCL|TV|" .. line)
end
-- Making the picture -------------------------------------------------------------------------------------------------------
-- What the game must do for this method: a table for the port, or nil and why not.
function Page._job(self, show, method, row)
    local g, w = show.g, show.world
    local job = { e = show.piece.e, tv = show.piece.model, model = row.model, w = w.w, t = w.t, h = w.h, pitch = w.pitch, u = w.u }
    if method == "glass" then
        local c = Tv.canvas(show.piece.model)
        if not c then return job end
        job.crop = c.crop
        if c.twin then
            -- As large as the glass it covers, its own glass a little before it, leaning as it does.
            local o = Tv.glass(c.twin)
            local k = max(w.w / (o.x2 - o.x1), w.t / (o.z2 - o.z1))
            local at = add(add(w.c, w.n, Tv.GAP + o.y1 * k), w.u, -(o.z1 + o.z2) / 2 * k)
            at = add(at, w.r, -(o.x1 + o.x2) / 2 * k)
            job.twin = { model = c.twin, x = at[1], y = at[2], z = at[3], h = w.h, pitch = w.pitch - math.pi / 2, u = w.u, stands = true,
                scale = abs(k - 1) > 0.005 and k or nil }
        end
        return job
    end
    if method ~= "screen" then return job end
    local S, k = Tv.SCREEN, 1
    if g.old then
        job.x, job.y, job.z = w.old[1] + w.n[1] * 0.002, w.old[2] + w.n[2] * 0.002, w.old[3] + w.n[3] * 0.002
        return job
    end
    k = min(w.w / S.w, w.t / S.t)
    if abs(k - 1) <= S.near then k = 1 else job.scale = k end
    local at = add(w.c, w.n, Tv.GAP + S.under * k)
    job.x, job.y, job.z = at[1], at[2], at[3]
    return job
end
-- The channel of a show by this method: the first one from its number on that the game has.
function Page._row(self, show, method)
    local list = Tv.channels(method, show.g)
    for i = 0, #list - 1 do
        local row = list[(show.state.channel - 1 + i) % #list + 1]
        if not (method == "screen" and self.bad[row.model]) and not (row.pictures and not self:_name(row, 0)) then return row end
    end
    -- None of the game's pictures: ours, in coloured rectangles.
    if method == "glass" or method == "dark" then return Tv.DRAWN[(show.state.channel - 1) % #Tv.DRAWN + 1] end
    return nil
end
-- Starts the picture by the first way that is left.
function Page._start(self, show)
    self:_drop(show)
    local model = show.piece.model
    show.lit = show.lit or show.state.lit or self.clock
    show.state.lit = show.lit
    if show.dark then
        show.method, show.h, show.row, show.since, show.ready = "dark", true, self:_row(show, "dark"), self.clock, true
        return
    end
    for _, m in ipairs(Tv.METHODS) do
        while Tv.TRY[m] and not self.no[model .. "/" .. m] do
            local row = self:_row(show, m)
            local h, why
            if row then h, why = self.port.open(m, self:_job(show, m, row)) else why = "no screen left" end
            if h then
                show.method, show.h, show.row, show.since, show.ready = m, h, row, self.clock, h == true
                if show.ready then self:_say(model, "SHOW|" .. model .. "|" .. m .. "|" .. tostring(row.name)) end
                return
            end
            self:_refuse(model, m, row, why)
        end
    end
    show.method, show.row, show.ready = "none", Tv.DRAWN[1], false
end
-- A screen the game does not have is one channel less ; anything else, and this way is over for this model.
function Page._refuse(self, model, m, row, why)
    why = tostring(why)
    if m == "screen" and row and (why == "no model" or why == "no object") then
        self.bad[row.model] = true
        return self:_say("bad/" .. row.model, "NO_CHANNEL|" .. row.model .. "|" .. why)
    end
    self.no[model .. "/" .. m] = why
    self:_say(model .. "/" .. m, "METHOD|" .. model .. "|" .. m .. "|refused|" .. why)
end
function Page._poll(self, show, dt)
    if show.h == nil or show.h == true then return end
    local state, why = self.port.poll(show.method, show.h, dt)
    if state == "ok" then
        if not show.ready then
            show.ready = true
            self:_say(show.piece.model, string.format("SHOW|%s|%s|%s|seconds=%.1f", show.piece.model, show.method,
                tostring(show.row.model or show.row.name), self.clock - show.since))
        end
    elseif state ~= "wait" then
        self:_drop(show)
        -- It played and went (the area was streamed out): the same way again, a few times.
        if why == "gone" and (show.lost or 0) < 3 then show.lost = (show.lost or 0) + 1
        else self:_refuse(show.piece.model, show.method, show.row, why) end
        self:_start(show)
    end
end
function Page._end(self, key)
    local show = self.shows[key]
    if not show then return end
    self.shows[key] = nil
    self:_drop(show)
    if self.voice and self.voice.key == key then self:_hush() end
end
function Page._hush(self)
    if self.voice then pcall(self.port.hush, self.voice.id) end
    self.voice = nil
end
function Page._turn(self, p, on)
    local key = key_of(p)
    self.memory = self.memory or {}
    if on then
        self.on[key] = { channel = self.memory[key] or 1 }
    else
        if self.on[key] then self.memory[key] = self.on[key].channel end
        self.on[key] = nil
        self:_end(key)
    end
    pcall(self.port.play, "click", p.x, p.y, p.z)
    self.log("VCL|TV|" .. (on and "ON|" or "OFF|") .. key .. "|" .. p.model)
    self.check_at, self.hint_until = 0, self.clock + Tv.HINT
end
function Page._next(self, p)
    local key = key_of(p)
    local s, show = self.on[key], self.shows[key]
    if not s then return end
    s.channel = s.channel % 1000 + 1
    if show then
        if show.h ~= true and show.method ~= "glass" then
            self:_start(show)           -- another screen
        else
            show.row, show.since = self:_row(show, show.method) or show.row, self.clock
        end
        self.log("VCL|TV|CHANNEL|" .. key .. "|" .. s.channel .. "|" .. show.method .. "|" .. tostring(show.row.model or show.row.name))
    end
    self.check_at, self.hint_until = 0, self.clock + Tv.HINT
end
-- The picture on the player's screen ----------------------------------------------------------------------------------------
-- Where a point is on the screen of a view that stands at x, y, z, looks along pitch and yaw, fov (vertical) wide:
-- X, Y, W with X / W and Y / W from 0 to 1, W the metres ahead.
function Page.lens(x, y, z, pitch, yaw, aspect, fov)
    local cp, sp, cy, sy = math.cos(pitch), math.sin(pitch), math.cos(yaw), math.sin(yaw)
    local ky = 0.5 / math.tan(fov / 2)
    local kx = ky / aspect
    return function(p)
        local dx, dy, dz = p[1] - x, p[2] - y, p[3] - z
        local w = -dx * sy * cp + dy * cy * cp + dz * sp
        return 0.5 * w + kx * (dx * cy + dy * sy), 0.5 * w - ky * (dx * sy * sp - dy * cy * sp + dz * cp), w
    end
end
-- Where the camera will be in the picture that is being made: the game only tells where it was in the last one, a frame ago.
-- It goes on as it went, unless it jumped. Returns x, y, z, pitch, yaw, aspect, fov, then the x, y, z, pitch, yaw it had.
function Page._eye(self)
    local x, y, z, pitch, yaw, aspect, fov = self.port.camera()
    if not x then return nil end
    local lead, e = Tv.SIGHT.lead, self.eye
    if not e then
        e = { x = x, y = y, z = z, p = pitch, h = yaw, t = self.clock, dx = 0, dy = 0, dz = 0, dp = 0, dh = 0 }
        self.eye = e
    elseif e.t ~= self.clock then
        local cut, since = Tv.CUT, self.clock - e.t
        local dx, dy, dz, dp, dh = x - e.x, y - e.y, z - e.z, pitch - e.p, G.delta(yaw, e.h)
        if since > cut.t or dx * dx + dy * dy + dz * dz > cut.d * cut.d or abs(dp) > cut.a or abs(dh) > cut.a then dx, dy, dz, dp, dh = 0, 0, 0, 0, 0 end
        e.dx, e.dy, e.dz, e.dp, e.dh = dx, dy, dz, dp, dh
        e.x, e.y, e.z, e.p, e.h, e.t = x, y, z, pitch, yaw, self.clock
    elseif e.x ~= x or e.y ~= y or e.z ~= z or e.p ~= pitch or e.h ~= yaw then
        -- Moved while the clock stands: nothing says how fast.
        e.x, e.y, e.z, e.p, e.h, e.dx, e.dy, e.dz, e.dp, e.dh = x, y, z, pitch, yaw, 0, 0, 0, 0, 0
    end
    return x + e.dx * lead, y + e.dy * lead, z + e.dz * lead, pitch + e.dp * lead, yaw + e.dh * lead, aspect, fov, x, y, z, pitch, yaw
end
-- The same for the level line y, down its left or its right edge: v.
local function below(a, b, y)
    local up, down = a[2] - y * a[3], y * (b[3] - a[3]) - (b[2] - a[2])
    if abs(down) < 1e-9 then return 0.5 end
    return up / down
end
-- The glass seen by that lens: its four corners, and u0, u1, v0, v1, the part of it that is on the screen (all of it in the old
-- way) ; nil when it is behind or edge on, nil and true when it is only beside the screen.
function Page.view(world, lens, x, y, z)
    local S = Tv.SIGHT
    local c, n = world.c, world.n
    local dx, dy, dz = x - c[1], y - c[2], z - c[3]
    local far = sqrt(dx * dx + dy * dy + dz * dz)
    if far > Tv.FAR or (dx * n[1] + dy * n[2] + dz * n[3]) < S.edge * far then return nil end
    local V = { far = far, lean = S.lean, u0 = 0, u1 = 1, v0 = 0, v1 = 1 }
    local ahead = 0
    for i, s in ipairs({ { -0.5, 0.5 }, { 0.5, 0.5 }, { -0.5, -0.5 }, { 0.5, -0.5 } }) do
        local X, Y, W = lens(add(add(c, world.r, s[1] * world.w), world.u, s[2] * world.t))
        if W >= S.near then ahead = ahead + 1 elseif not S.clip then return nil end
        V[i] = { X, Y, W }
    end
    if ahead == 0 then return nil end
    if not S.clip then return V end
    local u0, u1, v0, v1 = 0, 1, 0, 1
    if ahead < 4 then
        for i = 1, 3, 2 do
            local wa, wb = V[i][3], V[i + 1][3]
            if wa < S.near and wb < S.near then return nil end
            local u = (S.near - wa) / (wb - wa)
            if wa < S.near then u0 = max(u0, u) elseif wb < S.near then u1 = min(u1, u) end
        end
        if u1 - u0 < 0.002 then return nil end
    end
    -- Beyond the left and the right of the screen, then above and below it.
    local a, b, e, f = spot(V, u0, 0), spot(V, u0, 1), spot(V, u1, 0), spot(V, u1, 1)
    if max(a, b, e, f) <= 0 or min(a, b, e, f) >= 1 then return nil, true end
    local l, r = u0, u1
    if max(a, b) < 0 then l = max(l, min(e > 0 and along(V[1], V[2], 0) or 1, f > 0 and along(V[3], V[4], 0) or 1)) end
    if min(e, f) > 1 then r = min(r, max(a < 1 and along(V[1], V[2], 1) or 0, b < 1 and along(V[3], V[4], 1) or 0)) end
    if r - l < 0.0005 then return nil, true end
    u0, u1 = l, r
    local _, ta = spot(V, u0, 0)
    local _, tb = spot(V, u1, 0)
    local _, da = spot(V, u0, 1)
    local _, db = spot(V, u1, 1)
    if max(da, db) <= 0 or min(ta, tb) >= 1 then return nil, true end
    -- The edges of the part that is left: made of the corners at u0 and u1.
    local function side(p, q, u) return { p[1] + (q[1] - p[1]) * u, p[2] + (q[2] - p[2]) * u, p[3] + (q[3] - p[3]) * u } end
    local lt, lb, rt, rb = side(V[1], V[2], u0), side(V[3], V[4], u0), side(V[1], V[2], u1), side(V[3], V[4], u1)
    if max(ta, tb) < 0 then v0 = min(da > 0 and below(lt, lb, 0) or 1, db > 0 and below(rt, rb, 0) or 1) end
    if min(da, db) > 1 then v1 = max(ta < 1 and below(lt, lb, 1) or 0, tb < 1 and below(rt, rb, 1) or 0) end
    if v1 - v0 < 0.0005 then return nil, true end
    V.u0, V.u1, V.v0, V.v1 = u0, u1, v0, v1
    return V
end
function Page._parts(self, show, x, y, z, V)
    local S = Tv.SIGHT
    local cols, rows, w = S.cols, S.rows, show.world
    local count = cols * rows
    local last = show.eye
    if not show.seen or show.cols ~= cols or S.forget and (self.clock - (show.looked or 0) > S.forget
        or last and (last[1] - x) ^ 2 + (last[2] - y) ^ 2 + (last[3] - z) ^ 2 > 1) then
        show.seen, show.at, show.cols, show.turn = {}, {}, cols, 0
    end
    last = last or {}
    last[1], last[2], last[3], show.eye, show.looked = x, y, z, last, self.clock
    local seen, at = show.seen, show.at
    if not self.port.ray then
        for i = 1, count do seen[i] = true end
        return
    end
    for _ = 1, S.rays do
        show.turn = show.turn + 1
        local pick
        if S.rays == 1 then pick = (show.turn - 1) % count + 1 else
            local rim, oldest, when = show.turn % 2 == 0, 1e9, 1e9
            local other, unknown = nil, nil
            for i = 1, count do
                local c, r = (i - 1) % cols, floor((i - 1) / cols)
                if not at[i] then unknown = unknown or i end
                if (c + 1) / cols > V.u0 and c / cols < V.u1 and (r + 1) / rows > V.v0 and r / rows < V.v1 then
                    local t = at[i] or -1
                    if t < oldest then other, oldest = i, t end
                    if rim and t < when then
                        local s = seen[i]
                        if c > 0 and seen[i - 1] ~= s or c < cols - 1 and seen[i + 1] ~= s or r > 0 and seen[i - cols] ~= s or r < rows - 1 and seen[i + cols] ~= s then
                            pick, when = i, t
                        end
                    end
                end
            end
            if oldest < 0 then pick = other else pick = unknown or pick or other end
        end
        if not pick then return end
        local c, r = (pick - 1) % cols, floor((pick - 1) / cols)
        local p = add(add(add(w.c, w.r, ((c + 0.5) / cols - 0.5) * w.w), w.u, (0.5 - (r + 0.5) / rows) * w.t), w.n, 0.08)
        seen[pick], at[pick] = self.port.ray(x, y, z, p[1], p[2], p[3]) == nil, show.turn
    end
end
-- How many strips and rows: steps of the same height along the upper and lower edges as of width along its sides, small, and
-- never more pieces than there may be. rise, lean: in points of 1080.
function Page.cuts(rise, lean, most)
    local step = Tv.STEP
    local n, m = max(1, math.ceil(rise / step)), max(1, math.ceil(lean / step))
    if m == 1 then return min(n, most), 1 end
    while n * m > most and step < 1e6 do
        step = step * 1.1
        n, m = max(1, math.ceil(rise / step)), max(1, math.ceil(lean / step))
    end
    return n, m
end
-- The name of picture k of a channel, those the game lacks left out ; nil when none is left.
function Page._name(self, row, k)
    local n = #row.pictures
    for i = 0, n - 1 do
        local name = row.pictures[(k + i) % n + 1]
        if not self.lost[name] then return name end
    end
    return nil
end
-- Is the glass where the game itself says its corners are? Looked at a few times, because one look while the view turns can
-- be a frame apart. If it never is: no picture rather than one beside the TV.
function Page._compare(self, show, ex, ey, ez, pitch, yaw, aspect, fov)
    if self.compared or not self.port.project then return end
    show.frames = (show.frames or 0) + 1
    if show.frames % 10 ~= 0 then return end
    -- The game answers for the last picture: with the camera of that one, not with the one carried on.
    local off, lens = 0, Tv.lens(ex, ey, ez, pitch, yaw, aspect, fov)
    for _, s in ipairs({ { -0.5, 0.5 }, { 0.5, 0.5 }, { -0.5, -0.5 }, { 0.5, -0.5 } }) do
        local w = show.world
        local p = add(add(w.c, w.r, s[1] * w.w), w.u, s[2] * w.t)
        local x, y = self.port.project(p[1], p[2], p[3])
        if not x then return end                -- not all of it is on the screen: another time
        local X, Y, W = lens(p)
        off = max(off, abs(x - X / W), abs(y - Y / W))
    end
    self.looks = (self.looks or 0) + 1
    self.off = min(self.off or off, off)
    if self.off > 0.01 and self.looks < 12 then return end
    self.compared = true
    self:_say("project", string.format("PROJECT|off by %.4f of the screen|looks=%d", self.off, self.looks))
    if self.off > 0.03 then show.beside = true end
end

return require("vcl_memory").page("vcl_tv_more", Page)
