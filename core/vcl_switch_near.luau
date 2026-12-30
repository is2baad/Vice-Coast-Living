-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_switch for where he is (a home, a door): in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local G = require("vcl_geometry")
local Architect = require("vcl_architect")
local Finish = require("vcl_finishes")
local Use = require("vcl_wall_use")
local S = require("vcl_switch")
local sqrt, max, min = math.sqrt, math.max, math.min
local own = require("vcl_switch")._near
local handle_of = own.handle_of
local Page = {}

local function tone_of(id)
    for i, t in ipairs(S.TONES) do if t.id == id then return i end end
    return 1
end
-- Where the plates go ------------------------------------------------------------------------------------------------
-- How far the face of a partition is from its line: to the left of it (walked from its first point), to the right.
-- nil: nothing to screw a plate on (glass).
function Page.faces(w, room)
    local part = Finish.partition(w.style)
    if not part then return Architect.THICK / 2 + Architect.STAGGER, Architect.THICK / 2 end
    if part.both then return nil end
    if part.paint then
        local ok, pieces = pcall(Architect.expand, w, room)
        if not ok then return Finish.PAINT.half, Finish.PAINT.half end
        for _, p in ipairs(pieces) do
            if p.model == Finish.PAINT.models[part.paint] then return Finish.PAINT.half, Finish.PAINT.half end
        end
    end
    return 0.027, 0.027         -- two slabs back to back: the thickest of them
end
local function to_segment(x, y, w)
    local dx, dy = w.x2 - w.x1, w.y2 - w.y1
    local k = max(0, min(1, ((x - w.x1) * dx + (y - w.y1) * dy) / max(1e-9, dx * dx + dy * dy)))
    return sqrt((x - w.x1 - dx * k) ^ 2 + (y - w.y1 - dy * k) ^ 2)
end
-- Is there wall here, and floor to stand on before it? own: the wall it is on.
local function free(o, own, x, y, nx, ny)
    local hw = o.w / 2
    if x < -hw + 0.05 or x > hw - 0.05 or y < -0.01 or y > o.d - 0.05 then return false end
    local fx, fy = x + nx * 0.55, y + ny * 0.55
    if fx < -hw + 0.25 or fx > hw - 0.25 or fy < 0.25 or fy > o.d - 0.25 then return false end
    for i, w in ipairs(o.walls) do
        if i ~= own and (to_segment(x, y, w) < 0.2 or to_segment(fx, fy, w) < 0.3) then return false end
    end
    return true
end
-- Is no partition between what he does at the opening and the plate? Beyond one, it would be in another room.
local function same_side(o, own, x1, y1, x2, y2)
    local function side(w, x, y) return (w.x2 - w.x1) * (y - w.y1) - (w.y2 - w.y1) * (x - w.x1) end
    for i, w in ipairs(o.walls) do
        if i ~= own and side(w, x1, y1) * side(w, x2, y2) <= 0 then
            local a = (x2 - x1) * (w.y1 - y1) - (y2 - y1) * (w.x1 - x1)
            local b = (x2 - x1) * (w.y2 - y1) - (y2 - y1) * (w.x2 - x1)
            if a * b <= 0 then return false end
        end
    end
    return true
end
-- The front door. o: { w, d, walls, side (1: its handle is at the right of who comes in, -1: at the left), windows (of
-- the front wall: { { a, b } } from its middle) }
-- -> { key, spots: the places in the order to try them, far: those for when none of them is free }
function Page.front(o)
    local handle = o.side == -1 and -1 or 1
    local function along(out, way, offs, far)
        for _, off in ipairs(offs) do
            local x, ok = way * off, true
            for _, k in ipairs(o.windows or {}) do if x > k[1] - 0.1 and x < k[2] + 0.1 then ok = false end end
            if ok and free(o, nil, x, 0, 0, 1) and (not far or same_side(o, nil, 0, 0.4, x, 0.4)) then
                out[#out + 1] = { x = x, y = S.PROUD, nx = 0, ny = 1 }
            end
        end
        return out
    end
    return { key = "front", spots = along({}, handle, S.FRONT),
        far = along(along(along({}, handle, S.FRONT_FAR, true), -handle, S.FRONT, true), -handle, S.FRONT_FAR, true) }
end
-- The two plates of one opening: { { key, spots, far }, { key, spots, far } }, as above.
function Page.beside(o, i, k, hole)
    local w = o.walls[i]
    local op, L = w.openings[k], Architect.length(w)
    local left, right = S.faces(w, o)
    if not left then return {} end
    local ux, uy = (w.x2 - w.x1) / L, (w.y2 - w.y1) / L
    local c = hole and hole.c or op.at + op.width / 2
    local half = max(op.width / 2 + S.FRAME, (hole and hole.width or 0) / 2)
    -- The handle is at the end of the opening the hinge is not at. With no door, either side will do.
    local ways = { 1, -1 }
    if op.door then ways = { op.door.hinge == "right" and -1 or 1 } end
    local out = {}
    for _, face in ipairs({ { 1, left }, { -1, right } }) do
        local nx, ny = -uy * face[1], ux * face[1]
        local function along(list, way, offs, far)
            for _, off in ipairs(offs) do
                local at = c + way * (half + off)
                local ok = at > S.CORNER and at < L - S.CORNER
                for n, q in ipairs(w.openings) do
                    if n ~= k and at > q.at - S.FRAME - 0.06 and at < q.at + q.width + S.FRAME + 0.06 then ok = false end
                end
                local x, y = w.x1 + ux * at + nx * (face[2] + S.PROUD), w.y1 + uy * at + ny * (face[2] + S.PROUD)
                if ok and free(o, i, x, y, nx, ny) and (not far
                    or same_side(o, i, w.x1 + ux * c + nx * 0.4, w.y1 + uy * c + ny * 0.4, x + nx * 0.4, y + ny * 0.4)) then
                    list[#list + 1] = { x = x, y = y, nx = nx, ny = ny }
                end
            end
            return list
        end
        local spots, far = {}, {}
        for _, way in ipairs(ways) do along(spots, way, S.BESIDE) end
        for _, way in ipairs(ways) do along(far, way, S.BESIDE_FAR, true) end
        -- The leaf covers the side of its hinge on the face it opens over: "in" is the left of the wall.
        local d = op.door
        if d and d.swing ~= "both" and (d.swing == "out") == (face[1] > 0) then
            along(along(far, -ways[1], S.BESIDE, true), -ways[1], S.BESIDE_FAR, true)
        end
        out[#out + 1] = { key = i .. "/" .. k .. (face[1] > 0 and "l" or "r"), spots = spots, far = far }
    end
    return out
end
function Page._text(self, s) return s.tone > 1 and S.TONES[s.tone].id or nil end
function Page._home(self, id)
    local s = self.homes[id]
    if not s then
        local ok, text = pcall(self.o.load, id)
        s = { tone = tone_of(ok and text or nil), rev = 0, plates = {}, todo = {}, items = {} }
        self.homes[id] = s
    end
    return s
end
-- The colour of the lamps of this home: r, g, b, or nil: the one its look gives them. For vcl_remote_runtime, every tick.
function Page.tone(self, id)
    local t = S.TONES[self:_home(id).tone]
    return t[1], t[2], t[3]
end
-- What the runtime reads, as it reads furniture.
function Page.version(self, id) return self:_home(id).rev end
function Page.list(self, id) return self:_home(id).items end
function Page.count(self, id) return #self:_home(id).items end
function Page.get(self, id, uid)
    for _, it in ipairs(self:list(id)) do if it.uid == uid then return it end end
    return nil
end
-- Does a plate we can see switch this room? Then the unseen switch of vcl_living is not needed there.
function Page.serves(self, id, room)
    local s = self.homes[id]
    if self.off or not s then return false end
    for _, p in ipairs(s.plates) do if p.room == room and handle_of(self, id, p.key) then return true end end
    return false
end
-- One count for all homes and all saves: the runtime must never take a new list for the one it knows.
local function changed(self, s)
    self.revs = (self.revs or 0) + 1
    s.rev = self.revs
end
local function item(self, p)
    local m = S.PLATES[self.plate]
    p.item = { uid = p.key, model = m.model, x = p.x, y = p.y, z = p.z, h = p.h, ghost = true }
    return p.item
end
-- The home changed: its plates are found again, one opening a tick.
local function plan(self, s, h)
    s.seen, s.frame, s.w, s.d = h.version, h.frame, h.w, h.d
    s.at = { w = h.w, d = h.d, side = h.side, windows = h.windows, walls = self.o.walls(self.id) or {} }
    s.todo, s.found = { { front = true } }, {}
    for i, w in ipairs(s.at.walls) do
        for k in ipairs(w.openings or {}) do s.todo[#s.todo + 1] = { wall = i, opening = k } end
    end
end
Page.plan = plan
local function place_one(self, id, s)
    local job, o = s.todo[1], s.at
    if not job.left then
        if job.front then
            job.left = { S.front(o) }
        else
            local w, hole = o.walls[job.wall], nil
            if self.o.hole then
                local ok, found = pcall(self.o.hole, w, job.opening, o)
                hole = ok and found or nil
            end
            job.left = S.beside(o, job.wall, job.opening, hole)
        end
        return
    end
    local q = job.left[1]
    if not q then
        table.remove(s.todo, 1)
        if #s.todo > 0 then return end
        -- All of them: shown together.
        s.plates, s.items = s.found, {}
        changed(self, s)
        for i, p in ipairs(s.plates) do s.items[i] = item(self, p) end
        self:_say(string.format("PLACED|%s|plates=%d|without=%d", id, #s.plates, s.bare or 0))
        s.bare = 0
        return
    end
    -- Which room it is for: known a little later in a large home. Not one step farther until then.
    local places = {}
    for _, list in ipairs({ q.spots, q.far or {} }) do for _, at in ipairs(list) do places[#places + 1] = at end end
    for _, at in ipairs(places) do
        local x, y, z, h = G.to_world(s.frame, at.x, at.y, 0, Use.facing(at.nx, at.ny))
        local fx, fy = G.to_world(s.frame, at.x + at.nx * S.CLEAR / 2, at.y + at.ny * S.CLEAR / 2, 0, 0)
        local room = { x = fx, y = fy, hx = 0.08, hy = S.CLEAR / 2, heading = h, zmin = z + S.HIGH - 0.15, zmax = z + S.HIGH + 0.15 }
        local ok = true
        for _, b in ipairs(self.o.boxes and self.o.boxes(id, x, y) or {}) do if G.overlap(room, b) then ok = false break end end
        if ok then
            local n = self.o.room(id, at.x + at.nx * 0.3, at.y + at.ny * 0.3)
            if n == nil then return end
            if #s.found < S.MOST then
                local ax, ay = G.to_world(s.frame, at.x + at.nx, at.y + at.ny, 0, 0)
                s.found[#s.found + 1] = { key = q.key, x = x, y = y, z = z, h = h, nx = ax - x, ny = ay - y, room = n }
            end
            table.remove(job.left, 1)
            return
        end
    end
    s.bare = (s.bare or 0) + 1
    table.remove(job.left, 1)
end
Page.place_one = place_one
-- A plate the game does not make: the next model. After the last one, none at all.
local function check(self, id)
    local p = self.runtime.active[id]
    if not p then return end
    for _, e in pairs(p.ents) do
        if (e.state == "invalid" or e.state == "failed") and Use.given_up(p.ents, e.model) then
            self:_say("PLATE|refused|" .. e.model .. "|" .. e.state)
            self.plate = self.plate + 1
            local s = self.homes[id]
            changed(self, s)
            s.items = {}
            if not S.PLATES[self.plate] then
                self.off = true
                self:_say("PLATE|none")
                return
            end
            for i, q in ipairs(s.plates) do
                q.key = q.key:gsub("#.*", "") .. "#" .. self.plate          -- another thing for the runtime
                s.items[i] = item(self, q)
            end
            return
        elseif e.state == "live" and self.told ~= e.model then
            self.told = e.model
            self:_say("PLATE|" .. e.model)
        end
    end
end
Page.check = check
function Page._press(self, b)
    self.colouring = nil
    local p, id = b.p, b.id
    local on = self.o.level(id, p.room) > 0
    self.use:begin(on and "off" or "on", p, function()
        pcall(self.port.click, p.x, p.y, p.z + S.HIGH)
        if self.o.power and self.o.power(id) == false then return end
        -- A dimmed room goes through full light first (Living.rooms): twice then.
        for _ = 1, 2 do if (self.o.level(id, p.room) > 0) == on then self.o.toggle(id, p.room) end end
        self:_say("LIGHT|" .. id .. "|" .. tostring(p.room) .. "|" .. (on and "off" or "on"))
    end)
end
-- The next colour (of a menu too). Returns its name.
function Page.next_tone(self, id)
    local s = self:_home(id)
    s.tone = s.tone % #S.TONES + 1
    self:_keep(id, s)
    self:_say("COLOUR|" .. id .. "|" .. S.TONES[s.tone].id)
    return S.TONES[s.tone].name
end

return require("vcl_memory").page("vcl_switch_near", Page)
