-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL light switches: a plate on the wall beside the front door and beside every opening of the partitions, on the side of
-- the handle when there is room. E turns the light of that room on or off, his hand going to the plate; G goes through a few colours, the
-- same for the whole home. The light itself is not made here: which rooms are dark is kept by Living.rooms (vcl_living),
-- and vcl_remote_runtime sets every ceiling lamp, in the colour :tone gives it.
--
-- The plates are the game's own; their origin is on the FLOOR and the plate itself 1.13 to 1.27 m above it, which is where
-- the game's clips for it put the hand. All three models stood at their place in game (27 Dec 2026).
-- Objects are asked for, found, held and removed by a vcl_furniture_runtime of our own. Without a plate (the game refuses
-- them all, or no free place on the wall) :serves says no, and the unseen switch of vcl_living stays for that room.
-- Pure logic, the game is behind the port (vcl_wall_port). Common subset of Luau and Lua 5.1.

local G = require("vcl_geometry")
local Architect = require("vcl_architect")
local Finish = require("vcl_finishes")
local Runtime = require("vcl_furniture_runtime")
local Use = require("vcl_wall_use")

local S = {}
S.__index = S
Use.module(S, "SWITCH")

-- up: from the floor to the lowest point of the model (its origin is on the floor).
S.PLATES = {
    { model = "mint_lightswitch_03a", up = 1.13 },
    { model = "mint_lightswitch_01a", up = 1.13 },
    { model = "prop_am_light_lightswitch_01a", up = 1.145 },
}
S.HIGH = 1.2            -- metres above the floor: the middle of the plate
S.PROUD = 0.004         -- metres between the wall and the plate's own origin
S.FRONT = { 0.92, 1.06 }        -- metres from the middle of the front door: its frame ends at 0.68
S.BESIDE = { 0.15, 0.3 }        -- metres from the edge of an opening, its frame counted
-- When none of these is free (the opening is at the end of its wall, a wardrobe stands there): a little farther on that side,
-- then the side of the hinge, never on the face the leaf opens over. Rather that than a home without one switch.
S.FRONT_FAR, S.BESIDE_FAR = { 1.25, 1.5 }, { 0.5, 0.8 }
S.FRAME = 0.13          -- metres a frame covers of the wall
S.CORNER = 0.12         -- metres kept from the end of a wall
S.CLEAR = 0.35          -- metres in front of the plate that no furniture may take
S.REACH = 1.15          -- metres from which it is used
S.CONE = math.rad(60)
S.LEVEL = 1.6
S.MOST = 16             -- plates in one home

-- The colours, after the look's own. Saved by name: a name this version does not know is the look's own colour. The game's
-- picture is cold at night (vcl_finishes), hence a warm one that is nearly orange.
S.TONES = {
    { id = "own", name = "as decorated" },
    { id = "warm", name = "warm", 255, 160, 80 },
    { id = "neutral", name = "neutral", 255, 214, 165 },
    { id = "cool", name = "cool", 190, 220, 255 },
    { id = "sunset", name = "sunset", 255, 90, 40 },
    { id = "pink", name = "pink", 255, 60, 160 },
    { id = "violet", name = "violet", 150, 80, 255 },
    { id = "turquoise", name = "turquoise", 0, 220, 200 },
}
S.TEXT = { on = "E   Turn on the light", off = "E   Turn off the light", tone = "G   Colour: ", dead = "The light has no power" }
S.KEY = "tone"          -- its name in the save of a home

local sqrt, abs, max, min = math.sqrt, math.abs, math.max, math.min

local function tone_of(id)
    for i, t in ipairs(S.TONES) do if t.id == id then return i end end
    return 1
end

-- Where the plates go ------------------------------------------------------------------------------------------------
-- How far the face of a partition is from its line: to the left of it (walked from its first point), to the right.
-- nil: nothing to screw a plate on (glass).
function S.faces(w, room)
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
function S.front(o)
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
function S.beside(o, i, k, hole)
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

-- The module ------------------------------------------------------------------------------------------------------------
-- o.port       vcl_wall_port
-- o.here()     -> id of the home of the player he stands in, or nil
-- o.home(id)   -> { frame, w, d, side, windows, version } or nil when it does not stand, or has no lamps ; cheap
-- o.walls(id)  -> its partitions ; o.hole(wall, k, room) -> { c, width } (vcl_inner_doors.hole), optional
-- o.boxes(id, x, y) -> boxes of the furniture round a point of the world (G.footprint) ; o.stuff(id) -> a value that
--              changes with the furniture
-- o.room(id, x, y) -> the room of a point of the home, or nil when it is not known yet
-- o.level(id, room) -> 0 (off) to 1 ; o.toggle(id, room): between off and on, as Living.rooms does it
-- o.power(id)  -> false when the home has no electricity, optional
-- o.load(id) -> text or nil ; o.save(id, text or nil) -> true when kept
-- o.busy(), o.taken(), o.rival(x, y, z, h) -> cost, o.hint(text, more, x, y, z), o.log, o.claims, o.prefs
function S.new(o)
    local self = setmetatable({ o = o, port = o.port, log = o.log or function() end, clock = 0, homes = {}, plate = 1, errors = 0,
        pause_until = 0, scan_at = 0, check_at = 0, best = nil }, S)
    self.use = Use.new(o.port, function(line) self:_say(line) end)
    self.runtime = Runtime.new({ world = Use.objects(o.port.objects, function() return self.clock end), interiors = self, claims = o.claims, prefs = o.prefs, log = o.log, tag = "VCL|SWITCH",
        ids = function() return self.id and { self.id } or {} end, zones = function() return { {} } end, distance = function() return 0 end,
        owned = function() return true end,
        lift = function(model) for _, p in ipairs(S.PLATES) do if p.model == model then return -p.up end end return 0 end })
    return self
end

function S:_text(s) return s.tone > 1 and S.TONES[s.tone].id or nil end
function S:_home(id)
    local s = self.homes[id]
    if not s then
        local ok, text = pcall(self.o.load, id)
        s = { tone = tone_of(ok and text or nil), rev = 0, plates = {}, todo = {}, items = {} }
        self.homes[id] = s
    end
    return s
end

-- The colour of the lamps of this home: r, g, b, or nil: the one its look gives them. For vcl_remote_runtime, every tick.
function S:tone(id)
    local t = S.TONES[self:_home(id).tone]
    return t[1], t[2], t[3]
end

-- What the runtime reads, as it reads furniture.
function S:version(id) return self:_home(id).rev end
function S:list(id) return self:_home(id).items end
function S:count(id) return #self:_home(id).items end
function S:get(id, uid)
    for _, it in ipairs(self:list(id)) do if it.uid == uid then return it end end
    return nil
end

local function handle_of(self, id, key)
    local p = self.runtime.active[id]
    local e = p and p.ents[key]
    return e and e.state == "live" and e.handle or nil
end

-- Does a plate we can see switch this room? Then the unseen switch of vcl_living is not needed there.
function S:serves(id, room)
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

function S:_look(x, y, z, h)
    local id = self.id
    local s = id and self.homes[id]
    if not s then return nil end
    local best
    for _, p in ipairs(s.plates) do
        local dx, dy = p.x - x, p.y - y
        local d = sqrt(dx * dx + dy * dy)
        if d <= S.REACH and abs(p.z - (z - Use.STAND)) <= S.LEVEL and -(dx * p.nx + dy * p.ny) > 0.05 then
            local off = d < 0.1 and 0 or abs(G.delta(math.atan2(-dx, dy), h))
            local cost = d + 0.5 * off
            if off <= S.CONE and (not best or cost < best.cost) and handle_of(self, id, p.key) then best = { p = p, cost = cost, id = id } end
        end
    end
    if not best then return nil end
    local p = best.p
    if self.port.ray and self.port.ray(x, y, p.z + S.HIGH, p.x + p.nx * 0.12, p.y + p.ny * 0.12, p.z + S.HIGH) ~= nil then return nil end
    return best
end

function S:_press(b)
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
function S:next_tone(id)
    local s = self:_home(id)
    s.tone = s.tone % #S.TONES + 1
    self:_keep(id, s)
    self:_say("COLOUR|" .. id .. "|" .. S.TONES[s.tone].id)
    return S.TONES[s.tone].name
end

function S:_tick(dt)
    self:_writes()
    if self.clock >= self.check_at then
        self.check_at = self.clock + 0.5
        local id = self.o.here()
        local h = id and self.o.home(id) or nil
        self.id = h and id or nil
        if h then
            local s = self:_home(id)
            local f = h.frame
            local seen = table.concat({ tostring(h.version), tostring(self.o.stuff and self.o.stuff(id)), f.x, f.y, f.z, f.heading or 0 }, "|")
            if s.stuff ~= seen then
                -- Furniture on the move: once it has stayed the same between two looks.
                if s.next == seen or not s.stuff then s.stuff = seen plan(self, s, h) end
                s.next = seen
            end
            check(self, id)
        end
    end
    local id = self.id
    if id and not self.off and self.homes[id] and #self.homes[id].todo > 0 then place_one(self, id, self.homes[id]) end
    if not self.off or next(self.runtime.active) then self.runtime:tick(dt) end
    local e, g = self.port.pressed(), self.port.next()
    self.use:step(dt)
    if self.use:active() then
        if self.o.busy and self.o.busy() then self.use:release("menu") end
        -- His hand is on the plate: G again goes on through the colours, without a gesture for each.
        local c = self.colouring
        if g and c and self.use:active() then c.act() end
        self.best = nil
        return self:_hint(nil)
    end
    if self.off then self.best = nil return self:_hint(nil) end
    local b = self:_before(e or g)
    if not b then return self:_hint(nil) end
    local p = b.p
    if self.o.power and self.o.power(b.id) == false then return self:_hint(S.TEXT.dead, nil, p.x, p.y, p.z + S.HIGH) end
    local on = self.o.level(b.id, p.room) > 0
    if e then
        self:_press(b)
        return self:_hint(nil)
    end
    if g and on then
        self.colouring = { act = function()
            pcall(self.port.click, p.x, p.y, p.z + S.HIGH)
            self:next_tone(b.id)
        end }
        self.use:begin("on", p, self.colouring.act)
        return self:_hint(nil)
    end
    self.use:warm(on and "off" or "on")
    self:_hint(on and S.TEXT.off or S.TEXT.on, on and S.TEXT.tone .. S.TONES[self:_home(b.id).tone].name or nil, p.x, p.y, p.z + S.HIGH)
end

return S
