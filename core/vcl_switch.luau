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

local Near = require("vcl_memory").spare("vcl_switch_near")        -- (for where he is: loaded when used)
local G = require("vcl_geometry")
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

local sqrt, abs = math.sqrt, math.abs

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

local function handle_of(self, id, key)
    local p = self.runtime.active[id]
    local e = p and p.ents[key]
    return e and e.state == "live" and e.handle or nil
end

local function plan(...) return Near.plan(...) end

local function place_one(...) return Near.place_one(...) end

local function check(...) return Near.check(...) end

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

-- For where he is: in vcl_switch_near, loaded when they are asked for.
-- (what the functions below share with this module)
S._near = { handle_of = handle_of }
require("vcl_memory").parts(S, "vcl_switch_near", { "faces", "front", "beside", "_text", "_home", "tone", "version", "list", "count", "get", "serves",
    "_press", "next_tone" })

return S
