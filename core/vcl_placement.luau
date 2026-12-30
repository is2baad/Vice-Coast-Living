-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL Interiors editor: places a new item or moves an existing one, with a live preview.
-- Logic only. The game is reached through `world` (camera and ray) and through vcl_furniture_runtime (preview).
--
-- Two modes:
--   "aim"     the item follows the point the camera looks at (floor, table top, shelf); the player walks freely;
--   "precise" the item moves by fixed steps, relative to the camera, and never jumps.
-- In both: turn, raise / lower, quarter turn, grid, steps, collision on or off, validate, cancel.
-- While it follows the aim the magnet (vcl_placement_snap) puts the piece against the walls, beside or in line with the pieces
-- near it, and a new piece keeps its back to where the player looks, square to the walls, until he turns it himself.
-- A placement outside the property is refused; one that overlaps other furniture or stands in a doorway is allowed but flagged.
-- Common subset of Luau and Lua 5.1. Tested outside the game.

local G = require("vcl_geometry")
local Snap = require("vcl_memory").spare("vcl_placement_snap")
local Full = require("vcl_home_full")

local P = {}
P.__index = P

P.STEPS = { 0.01, 0.05, 0.10, 0.50, 1.00 }       -- metres
P.TURNS = { 1, 5, 15, 45, 90 }                   -- degrees
P.REACH = 12                                     -- metres the aim ray goes
P.LEASH = 30                                     -- metres from the player beyond which the editor closes
P.CHECK = 0.25                                   -- seconds between two overlap checks
P.REPEAT_AFTER, P.REPEAT_EVERY = 0.35, 0.08      -- held key: first repeat, then pace
P.DEFAULT_BOX = { { -0.5, -0.5, 0 }, { 0.5, 0.5, 1 } }
P.FLAG_GHOST = 1
P.LET_GO = 0.12                                  -- metres a carried piece moves before the magnet takes it: a click moves nothing
P.WALLS_EVERY = 0.12                             -- seconds between two looks at the walls around the piece
P.AROUND = 0.75                                  -- metres round a piece: what belongs to it (the chairs of a table)
P.WITH_MAX = 24                                  -- pieces that move with another one

-- opts: interiors, runtime, world { camera() -> x, y, z, pitch, yaw ; ray(ax, ay, az, bx, by, bz) -> x, y, z, nz },
-- zones(id) -> list, frames(id) -> frame, catalog { def(model) -> { name, bb_min, bb_max } or nil },
-- prefs { get(key), set(key, value) } (optional), log, on_done(result) (optional),
-- keep_clear(id) -> { box } (optional): the floor in front of the doors of a home, as footprints (vcl_geometry)
P.WALL_REACH = 6        -- metres searched for a wall
P.WALL_GAP = 0.02       -- left between the item and the wall

function P.new(opts, into)
    local self = setmetatable(into or {}, P)
    self.interiors, self.runtime, self.world = opts.interiors, opts.runtime, opts.world
    self.zones, self.frames, self.catalog = opts.zones, opts.frames, opts.catalog
    self.prefs, self.keep_clear = opts.prefs, opts.keep_clear
    self.log = opts.log or function() end
    self.on_done = opts.on_done or function() end
    local function pref(key, default, max)
        local v = self.prefs and self.prefs.get(key)
        if type(v) == "number" and v >= 1 and v <= max and v == math.floor(v) then return v end
        return default
    end
    self.step = pref("step", 3, #P.STEPS)
    self.turn = pref("turn", 3, #P.TURNS)
    self.grid = self.prefs ~= nil and self.prefs.get("grid") == true
    self.magnet = not (self.prefs ~= nil and self.prefs.get("magnet") == false)
    self.snap, self.mine = {}, {}       -- the magnet's last answer and the box of the piece, always the same tables
    self.t = nil            -- the placement in progress
    self.held = {}
    return self
end

P.locate = G.locate

function P:active() return self.t ~= nil end

-- The view the editor aims with: the camera, unless edit mode gave its own (`self.view`: the line of its pointer
-- while the view is locked).
local function cam(self)
    if self.view then return self.view() end
    return self.world.camera()
end

-- The name of a piece without the one of its group when it begins with it ("Office furniture and supplies 2d poster 01").
function P.short_name(name, group)
    if group and #name > #group + 1 and string.sub(name, 1, #group + 1) == group .. " " then
        local rest = string.sub(name, #group + 2)
        return string.upper(string.sub(rest, 1, 1)) .. string.sub(rest, 2)
    end
    return name
end
function P.name(def, model)
    if not def or not def.name then return model end
    return P.short_name(def.name, type(def.sub) == "table" and def.sub.name or nil)
end

local function box_of(self, model)
    local d = self.catalog and self.catalog.def(model)
    if d and d.bb_min and d.bb_max then return d.bb_min, d.bb_max, P.name(d, model) end
    return P.DEFAULT_BOX[1], P.DEFAULT_BOX[2], P.name(d, model)
end

local function start(self, t)
    t.bb_min, t.bb_max, t.name = box_of(self, t.model)
    t.lift, t.check_in, t.warn = t.lift or 0, 0, {}
    t.walls, t.walls_in = { false, false, false, false }, 0
    self.snap.u, self.snap.v = nil, nil
    self.t = t
    self.held = {}
end

-- Quarter turns are counted from the property's own heading, not from north: a room is rarely square to the
-- map, and furniture must end up square to its walls.
local function square(self, t, extra)
    local frame = self.frames(t.id)
    local base = frame and frame.heading or 0
    return G.norm(G.snap(t.h - base + (extra or 0), math.pi / 2) + base)
end

-- Starts placing a new item of `model` in property `id`. Returns true, or false and a code.
-- like (optional): { h, flags } of the piece it is one more of. Else it faces the player (furniture looks along its own -Y).
function P:begin_new(id, model, like)
    self:cancel("replaced")
    local why = self.interiors:blocked(id)
    if why then return false, why end
    if self.interiors.full and self.interiors:full(id) then return false, "limit" end
    local cx, cy, cz, _, yaw = cam(self)
    if not cx then return false, "no_camera" end
    local fx, fy = G.flat(yaw)
    local t = { id = id, model = model, mode = "aim", x = cx + fx * 2, y = cy + fy * 2, z = cz - 1.6, h = G.norm(yaw), flags = 0 }
    if like then
        t.h, t.flags, t.turned = like.h or t.h, like.flags or 0, true
    elseif self.magnet then
        t.h = square(self, t)
    end
    start(self, t)
    self.runtime:preview_begin(model, t.x, t.y, t.z, t.h)
    self.log("VCL|INT|EDIT|new|" .. id .. "|" .. model)
    return true
end

-- Starts moving the existing item `uid`. Returns true, or false and a code.
-- opts.carry: the item follows the aim at once (edit mode: aim at a piece, hold the button, look elsewhere);
-- it keeps its height above the floor and its distance to the point that was aimed at when it was picked up.
-- opts.with: "on" (what stands on it comes along) or "around" (its chairs too). opts.merge: see Interiors:move.
function P:begin_edit(id, uid, opts)
    self:cancel("replaced")
    local why = self.interiors:blocked(id)
    if why then return false, why end
    local it = self.interiors:get(id, uid)
    if not it then return false, "unknown_item" end
    if not self.runtime:preview_borrow(id, uid) then return false, self.runtime.kept and self.runtime:kept(id, uid) and "kept" or "not_loaded" end
    start(self, { id = id, uid = uid, model = it.model, mode = "precise", x = it.x, y = it.y, z = it.z, h = it.h, flags = it.flags,
        from = { x = it.x, y = it.y, z = it.z, h = it.h } })
    self.t.manual = true        -- keep its height until the player asks for the floor
    self.t.turned, self.t.merge = true, opts and opts.merge
    if opts and opts.with then self.t.with = self:gather(id, uid, opts.with == "around") end
    if opts and opts.carry then
        local t = self.t
        t.mode, t.manual, t.carry = "aim", nil, true
        local fx, fy, fz = self.world.ray(t.x, t.y, t.z + t.bb_min[3] + 0.3, t.x, t.y, t.z + t.bb_min[3] - 4)
        t.lift = fx and math.max(0, G.round((t.z + t.bb_min[3] - fz) * 100) / 100) or 0
    end
    self.log("VCL|INT|EDIT|" .. (opts and opts.carry and "carry" or "move") .. "|" .. id .. "|" .. it.model
        .. (self.t.with and "|with=" .. #self.t.with or ""))
    return true
end

-- What goes with a piece when it moves: what stands on it (and on that), and with `around` the smaller pieces close to it on the
-- same floor (the chairs of a table) with what stands on them. { { uid, x, y, z, h } } as they are now, or nil when there is none.
function P:gather(id, uid, around)
    local list, boxes, taken, out = self.interiors:list(id), {}, {}, {}
    local lead
    for i, it in ipairs(list) do
        local a, b = box_of(self, it.model)
        boxes[i] = G.footprint(a, b, it.x, it.y, it.z, it.h)
        if it.uid == uid then lead = i end
    end
    if not lead then return nil end
    local function take(i)
        if taken[i] or #out >= P.WITH_MAX then return end
        taken[i] = true
        local it = list[i]
        if i ~= lead then out[#out + 1] = { uid = it.uid, x = it.x, y = it.y, z = it.z, h = it.h } end
        local s = boxes[i]
        if s.zmax - s.zmin < 0.1 then return end                -- a rug carries nobody: what stands on it stays
        for k, b in ipairs(boxes) do
            if not taken[k] and b.zmin > s.zmin + 0.1 and b.zmin < s.zmax + 0.06 and b.hx * b.hy < s.hx * s.hy * 1.2
                and G.inside(s, b.x, b.y, s.zmin, 0) then take(k) end
        end
    end
    take(lead)
    if around then
        local s = boxes[lead]
        for k, b in ipairs(boxes) do
            if not taken[k] and math.abs(b.zmin - s.zmin) < 0.15 and b.zmax - b.zmin > 0.1 and b.hx * b.hy < s.hx * s.hy
                and G.inside(s, b.x, b.y, s.zmin, P.AROUND) then take(k) end
        end
    end
    return #out > 0 and out or nil
end

-- Where the ones that come along are once the piece is at (x, y, z, h): the same place, seen from it.
local function followers(t)
    local from, to, out = { x = t.from.x, y = t.from.y, z = t.from.z, heading = t.from.h }, { x = t.x, y = t.y, z = t.z, heading = t.h }, {}
    for i, m in ipairs(t.with) do
        local x, y, z, h = G.to_local(from, m.x, m.y, m.z, m.h)
        x, y, z, h = G.to_world(to, x, y, z, h)
        out[i] = { uid = m.uid, x = x, y = y, z = z, h = h }
    end
    return out
end

local function finish(self, result)
    self.t = nil
    self.held = {}
    self.on_done(result)
    return result
end

-- Stops without changing anything: a new preview is deleted, a borrowed item goes back to its place.
function P:cancel(why)
    if not self.t then return nil end
    local id = self.t.id
    self.runtime:preview_end()
    self.log("VCL|INT|EDIT|cancel|" .. tostring(why or "player"))
    return finish(self, { ok = false, code = why or "cancelled", id = id })
end

local function footprint(t)
    return G.footprint(t.bb_min, t.bb_max, t.x, t.y, t.z, t.h)
end

local function inside_property(self, t)
    local mid = t.z + (t.bb_min[3] + t.bb_max[3]) / 2
    for _, zone in ipairs(self.zones(t.id) or {}) do
        if G.inside(zone, t.x, t.y, mid, 0.05) then return true end
    end
    return false
end

-- For an item that is outside: "low" or "high" when only its height puts it out (it stands within the walls
-- of a zone, under its floor or over its ceiling), so the screen can say which way to move it.
local function height_fault(self, t)
    local mid = t.z + (t.bb_min[3] + t.bb_max[3]) / 2
    for _, zone in ipairs(self.zones(t.id) or {}) do
        if G.inside(zone, t.x, t.y, (zone.zmin + zone.zmax) / 2, 0.05) then
            return mid < zone.zmin and "low" or "high"
        end
    end
    return nil
end

-- The other pieces of the home as boxes, those that come along left out. Made when a placement starts and again only when the
-- furniture changes: the magnet reads it at every frame.
local function others(self, t)
    local version = self.interiors:version(t.id)
    if t.boxes and t.boxes_at == version then return t.boxes end
    local boxes, near = {}, {}
    local frame = self.frames(t.id)
    local base = frame and frame.heading or 0
    for _, it in ipairs(self.interiors:list(t.id)) do
        local mine = it.uid == t.uid
        for _, m in ipairs(t.with or {}) do mine = mine or m.uid == it.uid end
        if not mine then
            local a, b = box_of(self, it.model)
            local box = G.footprint(a, b, it.x, it.y, it.z, it.h)
            boxes[#boxes + 1] = box
            Snap.add(near, box, base)
        end
    end
    t.boxes, t.near, t.boxes_at = boxes, near, version
    return boxes
end

local function overlaps(self, t)
    local mine = footprint(t)
    local reach = math.max(mine.hx, mine.hy) + 3
    local n = 0
    for _, b in ipairs(others(self, t)) do
        if math.abs(b.x - t.x) < reach and math.abs(b.y - t.y) < reach and G.overlap(mine, b) then n = n + 1 end
    end
    return n
end

-- Does it stand in a doorway? (A rug or a picture high on the wall does not stop anybody.)
local function in_the_way(self, t)
    if not self.keep_clear or t.flags % 2 == 1 or t.bb_max[3] - t.bb_min[3] < 0.1 then return false end
    if t.clear == nil then
        local ok, list = pcall(self.keep_clear, t.id)
        t.clear = ok and type(list) == "table" and list or {}
    end
    local mine = footprint(t)
    for _, b in ipairs(t.clear) do
        if G.overlap(mine, b) then return true end
    end
    return false
end

-- Height that puts the bottom of the model on a surface at z.
local function seat(t, z)
    return z - t.bb_min[3] + t.lift
end

local function snap_xy(self, t)
    if not self.grid then return end
    local frame = self.frames(t.id)
    local step = P.STEPS[self.step]
    local lx, ly, lz, lh = G.to_local(frame, t.x, t.y, t.z, t.h)
    t.x, t.y = G.to_world(frame, G.snap(lx, step), G.snap(ly, step), lz, lh)
end

local function floor_under(self, t)
    local x, y, z = self.world.ray(t.x, t.y, t.z + t.bb_min[3] - t.lift + 1.2, t.x, t.y, t.z + t.bb_min[3] - t.lift - 4)
    if x then return z end
    return nil
end

-- Where a wall stands on each side of the piece, along the axes of the home: asked of the game a few times per second.
local function look_at_walls(self, t, base, u, v, hu, hv, z)
    local c, s = math.cos(base), math.sin(base)
    for k = 1, 4 do
        local dx, dy = c, s
        if k > 2 then dx, dy = -s, c end
        local way = k % 2 == 0 and 1 or -1
        local reach = (k > 2 and hv or hu) + 0.6
        local x, y = u * c - v * s, u * s + v * c
        local hx, hy, _, nz = self.world.ray(x, y, z, x + dx * way * reach, y + dy * way * reach, z)
        local at = false
        if hx and math.abs(nz or 0) < 0.5 then
            at = k > 2 and (-hx * s + hy * c) or (hx * c + hy * s)
            if math.abs(at - (k > 2 and v or u)) < 0.05 then at = false end         -- its own middle: not a wall
        end
        t.walls[k] = at
    end
end

local function pull(self, t)
    local out = self.snap
    out.u, out.v = nil, nil
    if not self.magnet or t.lifting then return end
    if t.from and not t.free then
        if (t.x - t.from.x) ^ 2 + (t.y - t.from.y) ^ 2 < P.LET_GO ^ 2 then return end
        t.free = true
    end
    local frame = self.frames(t.id)
    local base = frame and frame.heading or 0
    local mine, a, b = self.mine, t.bb_min, t.bb_max
    local ch, sh, mx, my = math.cos(t.h), math.sin(t.h), (a[1] + b[1]) / 2, (a[2] + b[2]) / 2
    mine.x, mine.y, mine.hx, mine.hy, mine.heading = t.x + mx * ch - my * sh, t.y + mx * sh + my * ch, (b[1] - a[1]) / 2, (b[2] - a[2]) / 2, t.h
    mine.zmin, mine.zmax = t.z + a[3], t.z + b[3]
    local u, v, hu, hv = Snap.along(mine, base)
    if not u then return end
    others(self, t)
    -- (with its chairs around it, the lines to the walls would meet the chairs, which stand where they were)
    local walls = nil
    if not t.with then
        if t.walls_in <= 0 then
            t.walls_in = P.WALLS_EVERY
            look_at_walls(self, t, base, u, v, hu, hv, math.max(mine.zmin + 0.05, math.min((mine.zmin + mine.zmax) / 2, mine.zmin + 1.2)))
        end
        walls = t.walls
    end
    Snap.find(u, v, hu, hv, mine.zmin, mine.zmax, t.near, walls, out)
    if out.du ~= 0 or out.dv ~= 0 then
        local c, s = math.cos(base), math.sin(base)
        t.x, t.y = t.x + out.du * c - out.dv * s, t.y + out.du * s + out.dv * c
    end
    out.base, out.z = base, mine.zmin
end

P.SKY = { 5, 3, 2, 1.2 }        -- metres before the camera when nothing is aimed at: the most, then what is tried
P.DEEP = 12                     -- metres under the point of a wall, to find its floor
local function follow_aim(self, t)
    local cx, cy, cz, pitch, yaw = cam(self)
    if not cx then return end
    local dx, dy, dz = G.forward(pitch, yaw)
    if self.magnet and not t.turned then
        -- Its back to where he looks: at a wall, its back goes to that wall. It turns once he looks well past the corner.
        local was = t.h
        t.h = yaw
        t.h = square(self, t)
        if t.h ~= was and math.abs(G.delta(yaw, was)) < math.pi / 4 + 0.14 then t.h = was end
    end
    local hx, hy, hz, nz = self.world.ray(cx, cy, cz, cx + dx * P.REACH, cy + dy * P.REACH, cz + dz * P.REACH)
    t.surface = nil
    if hx then
        if (nz or 1) < 0.5 then
            -- A wall (or a ceiling): step back from it by half the depth of the model, then look for the floor.
            -- The step back is horizontal (the camera may look up or down); under a ceiling the search for the
            -- floor starts below it, never above.
            local back = math.max(t.bb_max[2] - t.bb_min[2], 0.2) / 2 + 0.05
            local flat = math.sqrt(dx * dx + dy * dy)
            if flat > 0.1 then
                t.x, t.y = hx - dx / flat * back, hy - dy / flat * back
            else
                t.x, t.y = hx, hy
            end
            local top = ((nz or 0) < -0.5) and hz - 0.05 or hz + 0.3
            local fx, fy, fz = self.world.ray(t.x, t.y, top, t.x, t.y, hz - 4)
            if not fx then fx, fy, fz = self.world.ray(t.x, t.y, hz - 4, t.x, t.y, hz - P.DEEP) end     -- the top of a high front
            if fx then
                t.z, t.surface = seat(t, fz), "wall"
            else
                t.z = seat(t, hz)
            end
        else
            t.x, t.y, t.z, t.surface = hx, hy, seat(t, hz), "floor"
            t.far = math.min(P.SKY[1], math.sqrt((hx - cx) ^ 2 + (hy - cy) ^ 2))
        end
    else
        -- Nothing under the crosshair (the sky, far away): hold the item in front of the camera, on what is under it there (seen in game on
        -- 29 Dec 2026: a sofa half sunk in a terrace, he was looking at the sky). As far as it was when he raised his eyes, else nearer: past
        -- the rail of a balcony there is nothing under it. At the height it had when there is nothing anywhere.
        local fx, fy = G.flat(yaw)
        local free = not t.lifting and t.lift == 0
        t.x, t.y = cx + fx * P.SKY[2], cy + fy * P.SKY[2]
        for i = 0, #P.SKY - 1 do
            local d = i == 0 and (t.far or P.SKY[2]) or P.SKY[i + 1]
            local x, y = cx + fx * d, cy + fy * d
            local ux, _, uz = self.world.ray(x, y, cz, x, y, cz - 4)
            if ux then
                t.x, t.y = x, y
                if free then t.z, t.surface = seat(t, uz), "floor" end
                break
            end
        end
    end
    if t.carry and t.from then
        -- A carried item does not jump under the crosshair: it keeps the offset it had when picked up.
        if not t.grab then t.grab = { t.from.x - t.x, t.from.y - t.y } end
        t.x, t.y = t.x + t.grab[1], t.y + t.grab[2]
    end
    snap_xy(self, t)
    pull(self, t)
end

-- Height by looking up or down while the height button is held: the item stays where it is on the floor plan and
-- rises or sinks as the view does (what a hand holding it at that distance would do). Within 4 cm of the surface
-- it sits on it.
P.LIFT_MIN, P.LIFT_MAX = -1, 4
local function follow_lift(self, t)
    local cx, cy, _, pitch = cam(self)
    if not cx then return end
    local L = t.lifting
    if L == true then
        L = { pitch = pitch, lift = t.lift, reach = math.max(0.8, math.sqrt((t.x - cx) ^ 2 + (t.y - cy) ^ 2)) }
        t.lifting = L
    end
    local want = L.lift + L.reach * (math.tan(pitch) - math.tan(L.pitch))
    if want < P.LIFT_MIN then want = P.LIFT_MIN elseif want > P.LIFT_MAX then want = P.LIFT_MAX end
    if math.abs(want) < 0.04 then want = 0 end
    t.z, t.lift = t.z + (want - t.lift), want
end

-- Called every tick with whether the height button is held.
function P:lifting(on)
    local t = self.t
    if not t then return end
    if not on then t.wait_height = nil end
    if t.wait_height then on = false end        -- held since the piece was picked up: it meant something else (see vcl_direct)
    if on and not t.lifting then t.lifting = true elseif not on then t.lifting = nil end
end

-- Another variant of the model being placed (a new item only), on the spot: position, turn and height are kept.
function P:swap_model(model)
    local t = self.t
    if not t or t.uid or type(model) ~= "string" or model == t.model then return false end
    t.model = model
    t.bb_min, t.bb_max, t.name = box_of(self, model)
    t.refused, t.check_in = nil, 0
    self.runtime:preview_begin(model, t.x, t.y, t.z, t.h)
    self.log("VCL|INT|EDIT|variant|" .. model)
    return true
end

local ACTS = {}

function ACTS.rot_left(self, t) t.h, t.turned = G.norm(t.h + G.rad(P.TURNS[self.turn])), true end
function ACTS.rot_right(self, t) t.h, t.turned = G.norm(t.h - G.rad(P.TURNS[self.turn])), true end
function ACTS.quarter(self, t) t.h, t.turned = square(self, t, math.pi / 2), true end
function ACTS.up(self, t)
    t.lift = t.lift + P.STEPS[self.step]
    t.z = t.z + P.STEPS[self.step]
end
function ACTS.down(self, t)
    t.lift = t.lift - P.STEPS[self.step]
    t.z = t.z - P.STEPS[self.step]
end
local function nudge(self, t, forward, right)
    local _, _, _, _, yaw = cam(self)
    local fx, fy, rx, ry = G.flat(yaw or 0)
    local step = P.STEPS[self.step]
    t.x, t.y = t.x + (fx * forward + rx * right) * step, t.y + (fy * forward + ry * right) * step
    snap_xy(self, t)
end
function ACTS.forward(self, t) nudge(self, t, 1, 0) end
function ACTS.back(self, t) nudge(self, t, -1, 0) end
function ACTS.left(self, t) nudge(self, t, 0, -1) end
function ACTS.right(self, t) nudge(self, t, 0, 1) end
function ACTS.mode(_, t)
    t.mode = (t.mode == "aim") and "precise" or "aim"
    if t.mode == "aim" then t.manual = nil end
end
function ACTS.grid(self)
    self.grid = not self.grid
    if self.prefs then self.prefs.set("grid", self.grid) end
end
function ACTS.magnet(self)
    self.magnet = not self.magnet
    if not self.magnet then self.snap.u, self.snap.v = nil, nil end
    if self.prefs then self.prefs.set("magnet", self.magnet) end
end
function ACTS.step(self)
    self.step = self.step % #P.STEPS + 1
    if self.prefs then self.prefs.set("step", self.step) end
end
function ACTS.turn_step(self)
    self.turn = self.turn % #P.TURNS + 1
    if self.prefs then self.prefs.set("turn", self.turn) end
end
function ACTS.ghost(_, t) t.flags = (t.flags % 2 == 1) and t.flags - 1 or t.flags + 1 end
-- Puts the item straight and back on the floor: square to the property's walls, no lift.
function ACTS.reset(self, t)
    t.h, t.turned = square(self, t, 0), true
    t.z = t.z - t.lift
    t.lift = 0
    local z = floor_under(self, t)
    if z then t.z = seat(t, z) end
end
-- Against the nearest wall: the item is put square to the home, then pushed until its side touches the first
-- thing the game reports (wall, window, large furniture) in one of the home's four directions, within
-- P.WALL_REACH. The real geometry is asked, not the surveyed limits. Nothing near: the item only turns square
-- and status().no_wall says so. The item then stays where it is (precise mode) instead of following the aim.
local function nearest_wall(self, t)
    local frame = self.frames(t.id)
    local base = frame and frame.heading or 0
    local box = footprint(t)
    local mid = t.z + (t.bb_min[3] + t.bb_max[3]) / 2
    local best
    for k = 0, 3 do
        local a = base + k * math.pi / 2
        local dx, dy = math.cos(a), math.sin(a)
        -- how far the box reaches in that direction from its middle
        local rel = a - t.h
        local reach = math.abs(math.cos(rel)) * box.hx + math.abs(math.sin(rel)) * box.hy
        local hx, hy = self.world.ray(box.x, box.y, mid, box.x + dx * P.WALL_REACH, box.y + dy * P.WALL_REACH, mid)
        if hx then
            local gap = (hx - box.x) * dx + (hy - box.y) * dy - reach
            if not best or gap < best.gap then best = { gap = gap, dx = dx, dy = dy } end
        end
    end
    return best
end
function ACTS.wall(self, t)
    t.h, t.turned = square(self, t, 0), true
    local best = nearest_wall(self, t)
    t.no_wall = best == nil
    if not best then return end
    local move = best.gap - P.WALL_GAP
    t.x, t.y = t.x + best.dx * move, t.y + best.dy * move
    t.mode, t.manual = "precise", true
end
-- Its back to the nearest wall, its front to the room ; no wall near: its front to the middle of the home. Asked again: the other
-- way round (a few models look the other way). Furniture looks along its own -Y (vcl_living, vcl_tv).
function ACTS.face(self, t)
    local best = nearest_wall(self, t)
    local dx, dy
    if best then
        dx, dy = best.dx, best.dy
    else
        local zone = (self.zones(t.id) or {})[1]
        if not zone then return end
        dx, dy = t.x - zone.x, t.y - zone.y
        if dx * dx + dy * dy < 0.01 then return end
    end
    local was = t.h
    t.h = math.atan2(-dx, dy)
    t.h, t.turned = square(self, t, 0), true
    if math.abs(G.delta(t.h, was)) < 0.02 then t.h = G.norm(t.h + math.pi) end
end
function ACTS.floor(self, t)
    local z = floor_under(self, t)
    if z then
        t.lift = 0
        t.z = seat(t, z)
    end
end

-- Puts the item being placed at a given spot (edit mode: an arrow is pulled). Its height above the surface
-- follows. The item then stays there instead of following the aim.
function P:shift(x, y, z)
    local t = self.t
    if not t or type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then return false end
    t.lift = G.round((t.lift + (z - t.z)) * 1000) / 1000
    t.x, t.y, t.z = x, y, z
    t.mode, t.manual = "precise", true
    t.check_in = 0
    self.runtime:preview_move(t.x, t.y, t.z, t.h)
    return true
end

-- One editor action by name. Unknown names are ignored. Returns the result table when the editor closed.
function P:act(name)
    local t = self.t
    if not t then return nil end
    if name == "confirm" then return self:confirm() end
    if name == "cancel" then return self:cancel() end
    local fn = ACTS[name]
    if not fn then return nil end
    fn(self, t)
    t.check_in = 0
    self.runtime:preview_move(t.x, t.y, t.z, t.h)
    return nil
end

-- "step", "turn_step" or "magnet" changed while nothing is held (edit mode), and what it is now, in words.
function P:setting(name) ACTS[name](self) end
function P:setting_text(name)
    if name == "magnet" then return self.magnet and "Snap is on: pieces line up by themselves." or "Snap is off: pieces go exactly where you aim." end
    local v = P.STEPS[self.step]
    if name == "step" then return "Each move: " .. (v < 1 and math.floor(v * 100 + 0.5) .. " cm." or v .. " m.") end
    return "Each turn: " .. P.TURNS[self.turn] .. " degrees."
end

-- Validates the placement. Refusals keep the editor open so the player can correct.
function P:confirm()
    local t = self.t
    if not t then return nil end
    if not inside_property(self, t) then
        t.refused = "outside"
        return nil
    end
    local state = self.runtime:preview_state()
    if state == "invalid" or state == "failed" then
        t.refused = state
        return nil
    end
    local uid, code
    if t.uid then
        local ok
        local moved = t.with and followers(t)
        if moved then
            for _, m in ipairs(moved) do
                local inside = false
                for _, zone in ipairs(self.zones(t.id) or {}) do inside = inside or G.inside(zone, m.x, m.y, m.z + 0.1, 0.1) end
                if not inside then
                    t.refused = "with_outside"
                    return nil
                end
            end
            moved[#moved + 1] = { uid = t.uid, x = t.x, y = t.y, z = t.z, h = t.h, flags = t.flags }
            ok, code = self.interiors:move_many(t.id, moved, t.merge)
        else
            ok, code = self.interiors:move(t.id, t.uid, t.x, t.y, t.z, t.h, t.flags, t.merge)
        end
        uid = ok and t.uid or nil
        if uid then self.runtime:preview_end() end
    else
        uid, code = self.interiors:add(t.id, t.model, t.x, t.y, t.z, t.h, t.flags)
        if uid then self.runtime:preview_commit(t.id, uid) end
    end
    if not uid then
        t.refused = code
        self.log("VCL|INT|EDIT|refused|" .. tostring(code))
        return nil
    end
    self.log(string.format("VCL|INT|EDIT|placed|%s|%s|%.2f|%.2f|%.2f|%.1f", t.id, t.model, t.x, t.y, t.z, G.deg(t.h)))
    return finish(self, { ok = true, id = t.id, uid = uid, model = t.model, edited = t.uid ~= nil, with = t.with and #t.with or 0 })
end

-- Key handling with repeat. `down(name)` says whether an abstract button is held:
-- left, right, up, down, turn_left, turn_right, raise, lower, confirm, cancel, options.
-- Returns "options" when the player asks for the options menu, else nil.
local MOVES = {
    aim = { left = "rot_left", right = "rot_right", up = "variant_next", down = "variant_prev" },
    precise = { left = "left", right = "right", up = "forward", down = "back" },
}
local ALWAYS = { turn_left = "rot_left", turn_right = "rot_right", raise = "up", lower = "down" }
local ONCE = { confirm = "confirm", cancel = "cancel", options = "options", magnet = "magnet", face = "face", turn_step = "turn_step" }

function P:keys(dt, down)
    local t = self.t
    if not t then return nil end
    local ask = nil
    local function fire(button, act, repeats)
        local h = self.held[button]
        if not down(button) then
            self.held[button] = nil
            return
        end
        if h == nil then
            self.held[button] = 0
        elseif h == false or not repeats then
            return
        else
            h = h + dt
            if h < P.REPEAT_AFTER then
                self.held[button] = h
                return
            end
            self.held[button] = P.REPEAT_AFTER - P.REPEAT_EVERY
        end
        if act == "options" or act == "variant_next" or act == "variant_prev" then ask = act else self:act(act) end
    end
    self:lifting(down("height") == true)
    for button, act in pairs(ONCE) do
        if self.t then fire(button, (act == "turn_step" and t.lifting) and "step" or act, false) end
    end
    if not self.t then return ask end
    for button, act in pairs(MOVES[t.mode]) do fire(button, act, act ~= "variant_next" and act ~= "variant_prev") end
    for button, act in pairs(ALWAYS) do fire(button, act, true) end
    return ask
end

-- Buttons held when the editor opens must be released before they count (the Enter that chose the model).
function P:swallow(down, names)
    for _, n in ipairs(names) do
        if down(n) then self.held[n] = false end
    end
end

function P:tick(dt)
    local t = self.t
    if not t then return end
    if self.interiors:blocked(t.id) then return self:cancel("blocked") end
    -- The item being moved is gone (another story save was loaded, or it was removed elsewhere): stop here,
    -- otherwise the editor would keep steering an object that is no longer ours.
    if t.uid and not self.interiors:get(t.id, t.uid) then return self:cancel("unknown_item") end
    local cx, cy, cz = cam(self)
    if cx and G.distance(cx, cy, cz, t.x, t.y, t.z) > P.LEASH then return self:cancel("too_far") end
    t.walls_in = t.walls_in - dt
    if t.lifting then
        follow_lift(self, t)
    elseif t.mode == "aim" then
        follow_aim(self, t)
    end
    self.runtime:preview_move(t.x, t.y, t.z, t.h)
    t.check_in = t.check_in - dt
    if t.check_in <= 0 then
        t.check_in = P.CHECK
        t.warn = { outside = not inside_property(self, t), overlap = overlaps(self, t) }
        t.warn.height = t.warn.outside and height_fault(self, t) or nil
        t.warn.door = not t.warn.outside and in_the_way(self, t)
        if not t.warn.outside and t.refused == "outside" then t.refused = nil end
    end
end

-- The piece on the floor and the lines of the magnet, as segments of the world, for who draws them: calls line(x1, y1, x2, y2, z, what),
-- what: "bad" (outside), "warn" (touches another piece, in a doorway), "good", or "guide". No table is made.
function P:lines(line)
    local t = self.t
    if not t then return end
    local w, b = t.warn, t.bb_min
    local what = (w.outside or t.refused) and "bad" or ((w.overlap or 0) > 0 or w.door) and "warn" or "good"
    local c, s, z = math.cos(t.h), math.sin(t.h), t.z + b[3] + 0.02
    local x0, y0, x1, y1 = b[1], b[2], t.bb_max[1], t.bb_max[2]
    local ax, ay, bx, by = t.x + x0 * c - y0 * s, t.y + x0 * s + y0 * c, t.x + x1 * c - y0 * s, t.y + x1 * s + y0 * c
    local cx, cy, dx, dy = t.x + x1 * c - y1 * s, t.y + x1 * s + y1 * c, t.x + x0 * c - y1 * s, t.y + x0 * s + y1 * c
    line(ax, ay, bx, by, z, what)
    line(bx, by, cx, cy, z, what)
    line(cx, cy, dx, dy, z, what)
    line(dx, dy, ax, ay, z, what)
    local m = self.snap
    if t.mode ~= "aim" or not self.magnet then return end
    if m.u or m.v then
        c, s = math.cos(m.base), math.sin(m.base)
        if m.u then line(m.u * c - m.u_from * s, m.u * s + m.u_from * c, m.u * c - m.u_to * s, m.u * s + m.u_to * c, z, "guide") end
        if m.v then line(m.v_from * c - m.v * s, m.v_from * s + m.v * c, m.v_to * c - m.v * s, m.v_to * s + m.v * c, z, "guide") end
    end
end

-- What the screen shows while placing (for the player).
local WHY = {
    outside = "Outside your home: bring it closer.",
    storage_full = "No room left in the save: remove a piece first.",
    same_spot = "The same piece is already here: shift it a little.",
    limit = "This home is full. Remove something first.",
    invalid = "This version of the game does not have this piece.",
    failed = "The game did not show it. Try another piece.",
    not_owned = "This home is no longer yours: nothing can be placed here.",
    out_of_range = "Too far from the home. Aim inside it.",
    with_outside = "What comes with it would be outside.",
}

function P:status()
    local t = self.t
    if not t then return nil end
    local state = self.runtime:preview_state()
    local s = {
        id = t.id, name = t.name, model = t.model, editing = t.uid ~= nil,
        mode = t.mode, mode_text = t.mode == "aim" and "Aim" or "Precise",
        carry = t.carry == true, lifting = t.lifting ~= nil, on_surface = t.lift == 0,
        heading = G.round(G.deg(t.h) * 10) / 10,
        lift = t.lift,
        step = P.STEPS[self.step], turn = P.TURNS[self.turn], grid = self.grid,
        ghost = t.flags % 2 == 1,
        loading = state == "loading",
        outside = t.warn.outside == true, overlap = t.warn.overlap or 0,
        no_wall = t.no_wall == true,
        magnet = self.magnet, door = t.warn.door == true, with = t.with and #t.with or 0,
        snapped = self.magnet and t.mode == "aim" and (self.snap.u ~= nil or self.snap.v ~= nil),
    }
    if t.refused == "limit" then s.message = Full.text(self.interiors:count(t.id))
    elseif t.refused then s.message = WHY[t.refused] or "It cannot be placed here."
    elseif state == "invalid" then s.message = WHY.invalid
    elseif state == "failed" then s.message = WHY.failed
    elseif s.outside and t.warn.height == "low" then s.message = "Too low, under the floor: raise it."
    elseif s.outside and t.warn.height == "high" then s.message = "Too high, above the ceiling: lower it."
    elseif s.outside then s.message = WHY.outside
    elseif s.door then s.message = "In the way of a door. You can still place it."
    elseif s.overlap > 0 then s.message = "Touches another piece. You can still place it."
    elseif s.loading then s.message = "One moment..." end
    return s
end

return require("vcl_memory").page("vcl_placement", P)
