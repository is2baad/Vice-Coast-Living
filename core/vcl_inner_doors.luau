-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL inner doors: the doors inside a home, in the openings of its partitions. The player opens and closes them.
--
-- A door is DATA on an opening of a wall (vcl_architect): openings[i].door = { model, hinge, swing, open }.
--   hinge  "left": at the end of the opening nearer the wall's first point ; "right": at the other end
--   swing  "in": the leaf opens towards the left of the wall, walked from its first point to its second ; "out": the
--          other way ; "both": away from the player, whichever side he comes from
--   open   how it stands when the home is built
-- This module puts the leaf (and a frame where the wall has none) in the opening, and turns the leaf by script. The leaf
-- is a frozen object with its origin on its hinge edge: turning it is one heading. The same movement was seen in game on
-- 21 Dec 2026 with the "oak" leaf (first prototype). The leaves marked `seen` were seen in game on 26 Dec 2026, hung, opened and walked through.
-- A door of the model "slide" does not turn: it slides along the face of the wall (hinge: the end of the opening it goes to,
-- swing: the face), for an opening where no leaf can turn. All that is said of a leaf below holds for it, with metres for
-- angles.
-- No hole stays round a door: the wall comes up to the leaf or its frame (Architect.doorway), and what is left above it, or
-- beside it in a painted doorway, is closed by pieces of the wall's own look (D.trim).
--
-- The way must stay open whatever happens. So:
--   * a leaf has a collision only when it stands still AND nobody is in it ; while it turns it has none ;
--   * it stops before it touches the player, or one of the people of the home: an opening leaf waits, a closing one waits a
--     moment, then opens again ;
--   * a door asked to close while somebody stands in its arc closes by itself once the way is clear (r.wish) ; it is given up when
--     he uses the door again, walks away, furnishes, or after D.WISH seconds ;
--   * a door that furniture keeps from opening wide enough is not shown at all: the opening stays free ;
--   * a leaf that does not turn when told to is taken away, and after a few faults all of them are.
-- He opens it himself: his hand goes to the handle and the leaf moves when it is there (vcl_reach). A leaf that comes to him makes
-- him step back out of its way. Without room for it, or without the game's clip, the leaf moves by itself as before.
-- Objects are asked for, found, held and removed by a vcl_furniture_runtime of our own (claims, late arrivals, reload).
-- Its items are all "ghosts" (no collision): only this module ever makes a leaf solid.
-- VISE stops a script whose tick runs past 120 000 steps, pcall or not, and all of VCL shares that tick: so at most one
-- door is placed or measured per tick, and only what stands near it is looked at.
-- Pure logic, the game is behind `world` (Ports.props). Common subset of Luau and Lua 5.1.

local Near = require("vcl_memory").spare("vcl_inner_doors_near")        -- (for where he is: loaded when used)
local More = require("vcl_memory").spare("vcl_inner_doors_more")        -- (seldom asked for: loaded when used)
local G = require("vcl_geometry")
local Architect = require("vcl_architect")
local Finish = require("vcl_finishes")
local Runtime = require("vcl_furniture_runtime")
local Reach = require("vcl_reach")

local D = {}
D.__index = D

-- The leaves, by the ids of Architect.DOOR_MODELS. w, h: the slab itself, without its handles (read from the meshes:
-- it goes from the origin, on the hinge edge, along +x ; its foot is at 0 ; half: half its thickness).
-- frame: put round it where the wall has none. `look` is what the shape shows ; colours are known only where seen.
local LIGHT, PALE = "mint_doorframe_1m1_02a", "mint_doorframe_1m1_01a"
D.MODELS = {
    { id = "oak", name = "Light oak", model = "mint_door_37a_1m1_xx_b", w = 1.1, h = 2.2, half = 0.025, frame = LIGHT, seen = true },
    { id = "white", name = "Six panels", model = "mint_door_26a_1m1_xx_b", w = 1.1, h = 2.2, half = 0.027, frame = PALE, seen = true },
    { id = "modern", name = "Plain, modern", model = "mint_door_36a_1m1_xx_b", w = 1.1, h = 2.2, half = 0.027, frame = PALE, seen = true },
    { id = "wide", name = "Plain, wide", model = "mint_door_36a_1m3_xx_b", w = 1.3, h = 2.2, half = 0.027, seen = true },
    { id = "wide_panes", name = "Small panes, wide", model = "mint_door_20a_1m3_xx_b", w = 1.3, h = 2.2, half = 0.025, seen = true },
    { id = "dark", name = "Dark wood", model = "mint_bk04_penthouse_door_02a", w = 1.1, h = 2.2, half = 0.03, frame = LIGHT, seen = true },
    { id = "dark_tall", name = "Dark wood, full height", model = "mint_bk04_penthouse_door_01a", w = 1.1, h = 2.94, half = 0.03, seen = true },
    { id = "glass", name = "Glass", model = "mint_door_18a_1m1_xx_b", w = 1.1, h = 2.2, half = 0.028, frame = PALE, seen = true },
    { id = "bath", name = "Bathroom", model = "mint_door_36a_1m1_xx_b", w = 1.1, h = 2.2, half = 0.027, frame = PALE, seen = true },
    { id = "slim", name = "Three panels, narrow", model = "mint_door_16a_m825_xx_b", w = 0.825, h = 2.2, half = 0.027, seen = true },
    { id = "dark_narrow", name = "Dark wood, full height, narrow", model = "mint_bk04_penthouse_sliding_door_03", w = 0.9, h = 2.94, half = 0.02, seen = false },
    { id = "dark_medium", name = "Dark wood, full height, medium", model = "mint_bk04_penthouse_sliding_door_02", w = 0.973, h = 2.94, half = 0.02, seen = false },
    -- Slides. It is given the first leaf that covers its opening ; back: the shape goes from its origin along -x.
    { id = "slide", name = "Dark wood, sliding", model = "mint_bk04_penthouse_sliding_door_01", w = 1.251, h = 2.94, half = 0.02, seen = false, slides = true, leaves = {
        { model = "mint_bk04_penthouse_sliding_door_03", w = 0.9 }, { model = "mint_bk04_penthouse_sliding_door_02", w = 0.973 },
        { model = "mint_bk04_penthouse_sliding_door_01", w = 1.251, back = true }, { model = "mint_bk04_penthouse_sliding_door_04", w = 1.601, back = true } } },
}
D.TALL = 2.9            -- a leaf this high goes up to the ceiling of a finished room
-- over: what a sliding leaf covers past the opening, both sides together ; off: how far from the face of the wall ;
-- least: the passage it has to give ; time: seconds for a metre ; step: metres between two looks
D.SLIDE = { over = 0.03, off = 0.006, least = 0.7, time = 0.75, step = 0.025 }
D.FRAME = 1.22          -- outer width of the frames above
D.FRAME_HOLE = 1.1      -- a frame is put only in a hole at least this wide (its sides may stand in the wall)

D.TIME = 0.8            -- seconds for a quarter turn
D.WIDE = math.pi / 2    -- how far a leaf opens
D.LEAST = math.rad(60)  -- a leaf that cannot open this far is not shown: under it a person does not pass
D.STEP = math.rad(4)    -- between two looks along an arc
D.LIFT = 0.012          -- metres: the leaf stands above the finished floor (as the front door of vcl_shell does)
D.BODY = 0.38           -- metres from the player's middle that a leaf never comes to
D.THEIRS = 0.28         -- the same for the people of the home: they sit and stand close to things
D.REACH = 1.5           -- metres from the door, or from the free edge of its leaf, where the player can use it
D.REACH_OPEN = 2.2      -- the same for a door that is open ; past D.REACH it gives way to all that has the same key nearby
D.YIELD = 1             -- metres added there to what it costs
D.WISH = 12             -- seconds a door asked to close waits for its arc to be clear
D.OUT = 0.12            -- metres more than D.BODY between him and the way of the leaf after the step he takes out of it
D.CLEAR = 0.25          -- seconds it has to be clear, so that the leaf is never at his heels
D.GONE = 4              -- metres from the door: he walked away, it stays open
D.PAUSE = 0.4           -- seconds a closing leaf stands before somebody, before it goes back
D.PATIENCE = 2.5        -- seconds an opening leaf waits for one of the people of the home: they may never move, and he has to pass
D.FACING = math.rad(80) -- how far aside of the door he may look, unless he stands in it
D.IN_IT = 0.5           -- metres
D.HANDLE = { edge = 0.07, up = 1 }      -- of every leaf of the list: from its free edge, and from its foot
D.OTHERS = 0.15         -- seconds between two looks at what else the key would serve
-- The door he has just used keeps the key while he stays there: metres he may move, how far he may turn, and what it then costs.
D.MINE = { move = 0.6, turn = math.rad(35), cost = 0.3 }
D.LEVEL = 1.6           -- metres of height: the same storey
-- Walked into, a leaf that is not locked gives way before him, to the side he goes to, whatever side it was drawn to open to, and
-- comes back by itself. The game's own doors do that, but only those of its map: a leaf of theirs made by a script stands there and
-- never turns, and asking the game which door it is crashes it (seen in game on 28 Dec 2026: OBJECT::_GET_DOOR_FROM_ENTITY). So: ours.
-- lead: seconds of his walk before he would touch it, and near: metres at least (he slows down before a wall) ; speed: metres a second towards it, at least ; share: of his speed that goes to it
-- (along a wall he opens nothing) ; far: metres, never sooner ; lean: metres from it when he stands against it and a key pushes him on ;
-- time: seconds for all of it ; jump: metres a second, he did not walk that ; rest: seconds with nobody in its arc before it comes back ;
-- led: seconds after a gesture of ours during which his way is not his ; back: how much slower it does.
D.PUSH = { near = 0.32, lead = 0.2, speed = 0.5, share = 0.5, far = 1.4, lean = 0.62, turn = math.rad(50), time = 0.45, jump = 9, rest = 0.9, led = 0.8, back = 1.5, most = math.rad(70) }
-- No gesture: the clip of the hand that pushes a door aside (gameplay@interaction_doors@partial@unarmed, r_hand_sweep) stops his legs
-- for 0.7 s in the doorway, whatever flags it is played with (0, 16, 32, 48, 49, 1048624: measured in game on 28 Dec 2026).
D.STAND = 1.0           -- the player's origin above the floor
D.APART = 1.9           -- a leaf comes back only when the player is at least this far from its hinge
D.FRESH = 0.6           -- the same from the leaf itself for one that was never there: he has just come in, nothing appears before him
D.EVERY = 0.1           -- seconds between two doors looked at again (furniture may have moved into an arc)
D.LARGEST = 5           -- metres from its hinge within which the origin of a piece in a door's way may be
D.NEAR = 0.3            -- metres of leaf beside the hinge that may graze a wall or a piece of furniture
D.TIP = 0.04            -- the same at its free edge: openings are often drawn right up to the next wall
D.TURNED = math.rad(4)  -- a leaf further than this from where it was put did not obey
D.FAULTS = 3

local cos, sin, abs, min, max = math.cos, math.sin, math.abs, math.min, math.max

function D.model(id)
    for _, m in ipairs(D.MODELS) do if m.id == id then return m end end
    return nil
end

-- The hole of an opening ----------------------------------------------------------------------------------------
-- What an opening really is once the wall is built: { c, width, height, n, framed }: its middle along the wall, its
-- width and height (nil: up to the ceiling), how far beside the wall's line the leaf hangs, and whether the wall
-- already has a frame there. A painted wall always gets the doorway of its own piece, whatever the width drawn. The door
-- the opening may already have does not count. from, to: the opening without any frame ; part, painted: what the wall is
-- made of (Architect.expand).
function D.hole(w, index, room)
    local o = w.openings and w.openings[index]
    if not o then return nil end
    if o.door then
        local bare = { x1 = w.x1, y1 = w.y1, x2 = w.x2, y2 = w.y2, z = w.z, style = w.style, openings = {} }
        for i, x in ipairs(w.openings) do bare.openings[i] = i == index and { at = o.at, width = o.width } or x end
        w = bare
    end
    local c = o.at + o.width / 2
    local L = Architect.length(w)
    local ux, uy = (w.x2 - w.x1) / L, (w.y2 - w.y1) / L
    local painted = {}
    for _, m in pairs(Finish.PAINT.models) do painted[m] = true end
    local list, part, is_painted = Architect.expand(w, room)
    local from, to = o.at, o.at + o.width
    if is_painted then from, to = c - Finish.PAINT.doorway / 2, c + Finish.PAINT.doorway / 2 end
    for _, p in ipairs(list) do
        if painted[p.model] then
            return { c = c, width = Finish.PAINT.doorway, height = Finish.PAINT.head - Finish.PAINT.low, n = 0, framed = false, from = from, to = to, part = part, painted = true }
        end
        for i, f in ipairs(Finish.FRAMES) do
            if p.model == f.model and abs((p.x - w.x1) * ux + (p.y - w.y1) * uy - c) < 0.05 then
                -- The first frame holds a leaf of 1.10 m in its middle. The second has a fixed side: its hole is off centre.
                return { c = c + (i == 1 and 0 or 0.261), width = 1.1, height = 2.94, n = f.y, framed = true, from = from, to = to, part = part }
            end
        end
    end
    return { c = c, width = o.width, height = nil, n = 0, framed = false, from = from, to = to, part = part }
end

-- How a leaf suits a hole: { gap, over, frame, leaf } (metres the wall has to close beside it and above it, the frame to
-- add, the leaf itself for a door that slides), or nil when it is too large for it.
function D.fit(m, hole)
    if m.slides then
        for _, l in ipairs(m.leaves) do
            if l.w >= hole.to - hole.from + D.SLIDE.over - 1e-6 then return { gap = 0, leaf = l } end
        end
        return nil
    end
    if m.w > hole.width + 0.012 or (hole.height and m.h > hole.height + 0.012) then return nil end
    local frame = nil
    if m.frame and hole.width >= D.FRAME_HOLE then frame = m.frame end
    return { gap = max(0, hole.width - (frame and D.FRAME or m.w)), over = hole.height and hole.height - m.h or nil, frame = frame }
end

-- What closes the hole round a door ---------------------------------------------------------------------------------
D.OUTER = 0.38          -- metres a hidden piece may go into the outer wall of a room of our own (0.4 thick)
D.HEAD = 0.003          -- between the top of a leaf and what closes the wall above it

-- What stands in the way ------------------------------------------------------------------------------------------

-- The walls of a home and the outer walls of its room, as boxes of the world ; own: which wall of the list it is.
local function wall_boxes(walls, frame, room)
    local out = {}
    local function add(own, x1, y1, x2, y2, a, b, thick, z)
        local L = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
        local ux, uy, mid = (x2 - x1) / L, (y2 - y1) / L, (a + b) / 2
        local x, y, wz, h = G.to_world(frame, x1 + ux * mid, y1 + uy * mid, z, math.atan2(uy, ux))
        out[#out + 1] = { x = x, y = y, hx = (b - a) / 2, hy = thick, heading = h, zmin = wz, zmax = wz + 2.6, own = own }
    end
    local levels = {}
    for i, w in ipairs(walls) do
        local z = w.z or 0
        local part = Finish.partition(w.style)
        for _, run in ipairs(part and part.paint and Architect.runs(w) or Architect.stretches(w, part ~= nil)) do
            add(i, w.x1, w.y1, w.x2, w.y2, run[1], run[2], Finish.partition(w.style) and 0.08 or Architect.THICK / 2, z)
        end
        if type(room) == "table" and room.w and room.d and not levels[z] then
            levels[z] = true
            local l, r, d = -room.w / 2, room.w / 2, room.d
            for _, e in ipairs({ { l, -0.1, r, -0.1, room.w }, { l, d + 0.1, r, d + 0.1, room.w }, { l - 0.1, 0, l - 0.1, d, d }, { r + 0.1, 0, r + 0.1, d, d } }) do
                add(0, e[1], e[2], e[3], e[4], 0, e[5], 0.1, z)
            end
        end
    end
    return out
end

-- How a leaf stands when it is open by a: radians from its closed heading, or metres along the wall for one that slides.
-- The place of its first edge (the hinge), seen from where that edge is when it is closed, and its heading.
local function heading_of(r, a) return r.slides and r.base or G.norm(r.base + r.turn * a) end
local function wide_of(r) return r.slides and r.wide or D.WIDE end          -- fully open
local function least_of(r) return r.slides and r.least or D.LEAST end       -- under this a person does not pass
local function step_of(r) return r.slides and D.SLIDE.step or D.STEP end

local function crosses(...) return More.crosses(...) end

-- Adds the boxes the leaf could ever meet, seen from its hinge ; more (optional): metres farther than that.
local function around(r, boxes, out, more)
    for _, b in ipairs(boxes) do
        local dx, dy = b.x - r.x, b.y - r.y
        local reach = r.m.w + (r.slides and r.wide or 0) + b.hx + b.hy + (more or 0)
        if b.own ~= r.own and dx * dx + dy * dy <= reach * reach and b.zmax > r.z + 0.03 and b.zmin < r.z + r.m.h then
            local h = b.heading or 0
            local bc, bs = cos(h), sin(h)
            if not r.slides or crosses(r, dx, dy, b, bc, bs) then out[#out + 1] = { x = dx, y = dy, hx = b.hx, hy = b.hy, c = bc, s = bs, wall = b.own ~= nil } end
        end
    end
end

local function meets(...) return Near.meets(...) end

-- How far the leaf can go from `from` towards `to` (signed angles, + is "in") before it meets a box.
local function sweep(r, from, to, boxes)
    local way = to >= from and 1 or -1
    local a, last = from, from
    -- One that slides may not even hang there: something stands against the wall beside the opening.
    if r.slides and from == 0 and meets(r, 0, boxes) then return 0 end
    while (to - a) * way > 1e-6 do
        a = a + way * step_of(r)
        if (a - to) * way > 0 then a = to end
        if meets(r, a, boxes) then return last end
        last = a
    end
    return to
end

-- Can the leaf come back from where it stands to its opening? The same looks as when it opened, so that what let it open lets it
-- close ; and nothing new may stand in the opening. What touched the closed leaf from the start (the next wall, often drawn
-- up to the opening) never holds it: see rested.
local function shuts(r)
    if abs(sweep(r, 0, r.a, r.boxes)) < abs(r.a) - step_of(r) - 1e-6 then return false end
    for _, b in ipairs(r.boxes) do
        if not b.rest and meets(r, 0, { b }) then return false end
    end
    return true
end

-- For who gives an opening its door (the Studio, a menu): the hinges and swings that work there, the widest first:
-- { { hinge, swing, angle (radians ; metres for a door that slides) }, ... }. walls: those of the home ; own: which one ; model: an id of D.MODELS ;
-- boxes (optional): furniture, in the property's frame like the walls. Empty: no door can open there.
local HERE = { x = 0, y = 0, z = 0, heading = 0 }
-- The leaf of a door that stands at `at` (D.place), as :sweep and :around want it.
local function leaf_from(at, own)
    return { m = at.m, x = at.x, y = at.y, z = at.z, base = at.h, turn = at.turn, own = own, slides = at.slides, wide = at.wide, least = at.least, skip = at.skip, full = at.full }
end

-- Doors for a home already built ----------------------------------------------------------------------------------
-- D.fitter(o) looks at every opening without a door and gives it one where a leaf can open. One movement of one leaf a
-- step (about 10 000 of the 120 000 steps a tick may take), so that it can run in the game: call :step() until it returns
-- true, then read
--   .walls   the walls with their doors ; .given: how many were given ; .had: how many were there already
--   .wide    openings left free because no leaf fills them ; .blocked: because no leaf can open there
--   .replaced  among those given: the doors that were there and could not open all the way (furniture, another wall) ;
--              .sliding: among those given, the ones that slide
-- o.walls    the walls of the home (copies: they are changed) ; o.room: { w, d } of a room of our own, or nil
-- o.items    its furniture, { model, x, y, z, h, ghost }, in the property's frame ; o.def(model) -> { bb_min, bb_max }
-- o.kind(model) -> "bath", "bed" or anything else: what a piece tells of the room it stands in (vcl_lighting)
-- o.prefer   ids of the leaves to take first when several fill the opening as well (a bathroom has its own)
-- A leaf opens both ways, away from whoever comes, where both sides are free ; else into the bedroom or the bathroom
-- if it can. It keeps out of the arc of the other doors and of the arrival at the front door where it can.
-- Where no leaf turns all the way, or only through a piece of furniture or a wall, the opening gets a door that slides, on
-- the face of the wall that is free. A door already there that cannot open all the way is worked out again, and replaced
-- when a better one is found ; the others are left alone.
D.FIT = { gap = 0.2, same = 0.05, over = 0.15, full = math.rad(84), sees = 6, looks = 300, beside = 0.5, pass = 0.6, half = 0.6, deep = 1.5 }

local F = {}
F.__index = F

local function gap_to(...) return Near.gap_to(...) end

-- On the same storey as the door?
local function level(r, pz) return abs(pz - D.STAND - r.z) < D.LEVEL end

-- Would the leaf come against the player between these two angles? One that goes away from him never does, however
-- close he stands: he is at the door when he opens it.
local function catches(r, from, to, p, body)
    if not p or not level(r, p.z) then return false end
    local n = max(1, math.ceil(abs(to - from) / step_of(r)))
    local last = gap_to(r, from, p.x, p.y)
    for i = 1, n do
        local g = gap_to(r, from + (to - from) * i / n, p.x, p.y)
        if g < (body or D.BODY) and g < last - 1e-5 then return true end
        last = g
    end
    return false
end

local function hidden(...) return Near.hidden(...) end

-- A place, as a key.
local function spot(x, y, z) return string.format("%.4f %.4f %.4f", x, y, z) end

-- The module ------------------------------------------------------------------------------------------------------
-- opts.world      Ports.props() (see vcl_furniture_runtime), and heading(handle) -> radians when the port has it: a leaf
--                 is then made solid only once it is known to have turned
-- opts.architect  the vcl_architect of the homes ; opts.frames(id), opts.room(id): the same as it was given
-- opts.ids, opts.zones, opts.owned, opts.distance, opts.claims, opts.prefs, opts.lift: as for the runtime of the walls
--                 (prefs under a name of its own)
-- opts.furnished(id) -> what changes when the furniture of the home does (its version), optional: without it, always looked at
-- opts.furniture(id, x, y) -> boxes of the world (G.footprint) of what stands around that point (see D.boxes), optional
-- opts.pressed() -> true on the tick the key is pressed ; opts.hint(text or nil, x, y, z): the line at the door, and where its handle is
-- opts.next() -> true on the tick the key of the lock is pressed (G) ; without it, that of the hand
-- opts.locks { load(id) -> text or nil, save(id, text or nil) -> true when kept }: which doors are locked, optional: no lock without it
-- opts.hint's last argument: a second line, with the key of the lock, or nil
-- opts.busy() -> true while a menu, or another line with the same key, has the player's attention
-- opts.facing() -> the way he looks (radians), optional: a door behind his back does not take the key
-- opts.other(x, y, z, heading) -> what else the key would serve there (a bed, a lamp), as D:near says it, optional: the
--                 door leaves it the key when it is nearer
-- opts.people(id) -> who else is in the home: { { x, y, z }, ... } (z: as the player's), optional
-- opts.editing() -> true while he furnishes, optional: no door then closes by itself
-- opts.tell(text): a message for him, optional
-- opts.log
function D.new(opts)
    local self = setmetatable({}, D)
    self.world = opts.world
    self.architect, self.frames = opts.architect, opts.frames
    self.room = opts.room or function() return nil end
    self.furniture = opts.furniture or function() return {} end
    self.furnished = opts.furnished or function() return nil end
    self.pressed = opts.pressed or function() return false end
    self.hint = opts.hint or function() end
    self.busy = opts.busy or function() return false end
    self.facing, self.other = opts.facing or function() return nil end, opts.other
    self.people, self.editing = opts.people or function() return nil end, opts.editing or function() return false end
    self.log, self.tell = opts.log or function() end, opts.tell or function() end
    -- Who puts his hand on the handle: opts.reach (a port of vcl_reach, false: nobody), else that of the walls when the world is the
    -- game itself (the made-up ones of the tests have no view_leave).
    local hand = opts.reach
    if hand == nil and opts.world.view_leave then
        local ok, res = pcall(function() return require("vcl_wall_port").new(opts.world, { claims = opts.claims, log = self.log }) end)
        hand = ok and res or nil
        if not ok then self.log("VCL|DOORS|NO_HAND|" .. tostring(res)) end
    end
    self.hand = hand or nil
    self.locks = opts.locks
    self.next = opts.next or hand and hand.next or function() return false end
    self.reach = hand and Reach.new(hand, function(line) self.log("VCL|DOORS|" .. line) end) or nil
    if self.reach and opts.reach == nil then
        -- In trial mode the place of the hand is written at every door, not only the first.
        local ok, on = pcall(function() return require("vcl_ports").trial() ~= nil end)
        self.reach.each = ok and on
    end
    -- [id] = { seen (version of the walls), rev, doors, by = { [key] = door }, todo (doors to place), walls (boxes) }
    self.homes = {}
    self.clock, self.look_at, self.faults, self.off, self.said = 0, 0, 0, false, nil
    -- The runtime only knows headings: a slab that lies on its side is turned over here, whenever it is put in its place.
    self.tilts, self.him, self.pace = {}, {}, { was = {}, walks = {} }
    local world = setmetatable({ place = function(h, x, y, z, heading)
        local t = self.tilts[spot(x, y, z)]
        if t then return opts.world.place(h, x, y, z, heading, t[1], t[2]) end
        return opts.world.place(h, x, y, z, heading)
    end }, { __index = opts.world })
    self.runtime = Runtime.new({ world = world, interiors = self, ids = opts.ids, zones = opts.zones, owned = opts.owned,
        distance = opts.distance or G.zone_distance, claims = opts.claims, prefs = opts.prefs, lift = opts.lift, log = opts.log, tag = "VCL|DOORS" })
    return self
end

local function player(self)
    local x, y, z = self.world.player()
    if type(x) ~= "number" then return nil end
    local p = self.him              -- (one table, filled again at each tick: nobody keeps it)
    p.x, p.y, p.z, p.h = x, y, z, nil
    return p
end

local function ways(r)
    if r.slides or r.door.swing == "in" then return { 1 } elseif r.door.swing == "out" then return { -1 } end
    return { 1, -1 }
end

local function measure(...) return Near.measure(...) end

local function choose(...) return More.choose(...) end

-- What is kept may have changed under us (another save was loaded).
local function read_locks(self, id, home)
    if not self.locks then return end
    local ok, text = pcall(self.locks.load, id)
    if not ok then return end
    text = type(text) == "string" and text or ""
    if home.locked_text == text then return end
    home.locked_text, home.locked = text, {}
    for c in string.gmatch(text, "[%w%-_][%w%-_][%w%-_][%w%-_]") do home.locked[c] = true end
    for _, r in ipairs(home.doors) do r.locked = home.locked[r.code] == true end
end

local function place_one(...) return Near.place_one(...) end

function D:get(id, uid)
    for _, it in ipairs(self:list(id)) do if it.uid == uid then return it end end
    return nil
end

-- The object of a door, once it stands.
local function leaf_of(self, id, r)
    local p = self.runtime.active[id]
    local e = p and p.ents[r.key]
    if e and e.state == "live" and e.handle then return e end
    return nil
end

local function start(r, target, push)
    r.out = nil
    local time = push and D.PUSH.time or D.TIME * (r.wish and r.wish.auto and D.PUSH.back or 1)
    r.move = { from = r.a, to = target, t = 0, time = max(0.15, r.slides and D.SLIDE.time * abs(target - r.a) or time * abs(target - r.a) / D.WIDE), push = push }
    r.waits = false
end

local function plan_of(...) return Near.plan_of(...) end
local function sound(self, name, r)
    if self.hand and self.hand.sound then
        local h = heading_of(r, r.a)
        pcall(self.hand.sound, name, r.x + cos(h) * r.m.w, r.y + sin(h) * r.m.w, r.z + D.HANDLE.up)
    end
end
local function go(self, r, target, plan)
    if not plan then
        start(r, target)
        sound(self, "handle", r)
        return true
    end
    r.held = true
    return self.reach:begin(plan, function()
        r.held = nil
        if not r.shown or r.move then return end
        start(r, target)
        sound(self, "handle", r)
    end)
end

local SAY = { locked = "The door is locked", not_kept = "The lock could not be saved", blocked = "Something is in the way of the door", loading = "The door is not ready" }
local LATER = { player = "Step aside and the door will close", people = "Somebody is in the way of the door" }
D.SAY_FOR = 2           -- seconds a refusal stays

-- Who the leaf would come against between these two angles: "player", "people" (somebody else of the home), or nil.
local function caught(self, id, r, from, to, p)
    if catches(r, from, to, p) then return "player" end
    local ok, list = pcall(self.people, id)
    for _, q in ipairs(ok and type(list) == "table" and list or {}) do
        if type(q.x) == "number" and type(q.y) == "number" and catches(r, from, to, { x = q.x, y = q.y, z = q.z or r.z + D.STAND }, D.THEIRS) then return "people" end
    end
    return nil
end

-- The door stays open after all.
local function forget(self, id, r, why)
    if r.wish and self.reach then self.reach:stay() end
    r.wish = nil
    self.log("VCL|DOORS|CLOSE|dropped|" .. id .. "|" .. why)
end

-- Opens or closes a door as the player asks. Returns true, or nil and what keeps it: "loading", "blocked" (furniture).
-- true, "later": somebody stands where the leaf would come down, it closes once the way is clear ; true, "stays": he asked that
-- before, and takes it back.
function D:use(id, r, p)
    if not r.shown or not leaf_of(self, id, r) then return nil, "loading" end
    if self.reach and self.reach:active() then return true end          -- his hand is on its way
    self.mine = { r = r }
    if r.locked and r.a == 0 and not r.move then
        sound(self, "locked", r)
        return nil, "locked"
    end
    if r.wish and r.wish.auto then r.wish = nil end          -- it was coming back by itself: now it does as he says
    if r.wish then
        local shutting = r.move and r.move.to == 0
        forget(self, id, r, "key")
        if not shutting then return true, "stays" end                  -- (one that is closing opens again, as ever)
    end
    measure(self, id, r)          -- as things stand now
    local closing = r.a ~= 0
    if r.move then closing = r.move.to ~= 0 end
    if closing then
        if not shuts(r) then return nil, "blocked" end
        r.wish = { left = D.WISH, clear = 0, age = 0 }
        local plan = plan_of(self, id, r, 0)
        if plan and caught(self, id, r, r.a, 0, { x = plan.ex, y = plan.ey, z = p.z }) then plan = nil end
        local who = not plan and caught(self, id, r, r.a, 0, p)
        if who then
            r.wish.who = who
            r.out = who == "player" and self.reach and Reach.LEGS and self.hand.walk and 1 or nil
            self.log("VCL|DOORS|CLOSE|later|" .. id .. "|" .. who)
            return true, "later"
        end
        return go(self, r, 0, plan)
    end
    local way = r.a ~= 0 and (r.a > 0 and 1 or -1) or choose(r, p)
    if not way or r.free[way] < least_of(r) then return nil, "blocked" end
    return go(self, r, way * r.free[way], plan_of(self, id, r, way * r.free[way]))
end

local function door_tick(...) return Near.door_tick(...) end

local function away(...) return Near.away(...) end
local function nearest(self, p)
    local best, best_id, bd = nil, nil, math.huge
    if not p then return nil end
    for id, home in pairs(self.homes) do
        if self.runtime.active[id] then
            for _, r in ipairs(home.doors) do
                if r.shown and level(r, p.z) and leaf_of(self, id, r) then
                    local h = heading_of(r, r.a)
                    local ex, ey = r.x + cos(h) * r.m.w, r.y + sin(h) * r.m.w
                    if r.slides then ex, ey = r.item.x, r.item.y end            -- the edge that leaves the opening
                    local reach = (r.a ~= 0 or r.move) and D.REACH_OPEN or D.REACH
                    local d1, d2 = math.sqrt((p.x - r.cx) ^ 2 + (p.y - r.cy) ^ 2), math.sqrt((p.x - ex) ^ 2 + (p.y - ey) ^ 2)
                    if d1 < reach and hidden(home.walls, p.x, p.y, r.cx, r.cy) then d1 = math.huge end
                    if d2 < reach and hidden(home.walls, p.x, p.y, ex, ey) then d2 = math.huge end
                    local d = min(d1, d2)
                    if d < reach then
                        local off = min(away(p, r.cx, r.cy), away(p, ex, ey))
                        local cost = d + 0.5 * off + (d < D.REACH and 0 or D.YIELD)
                        -- (Whichever way a step of ours has turned him: he has not turned since.)
                        if self.mine and self.mine.r == r and self.mine.x then return r, id, min(cost, D.MINE.cost) end
                        if (off <= D.FACING or d <= D.IN_IT) and cost < bd then best, best_id, bd = r, id, cost end
                    end
                end
            end
        end
    end
    return best, best_id, bd
end

-- The door he used last is his until he goes or turns away: two doors stand side by side in many homes, and the key pressed twice
-- is for one of them (seen in game on 28 Dec 2026: the second press opened the neighbour).
local function keep(self, p)
    local m = self.mine
    if not m then return end
    local ok, h = pcall(self.facing)
    h = ok and type(h) == "number" and h or nil
    -- Where a gesture or a step of ours leaves him is where he stays.
    if p and (not m.x or self.reach and (self.reach:active() or self.reach.walk)) then m.x, m.y, m.h = p.x, p.y, h return end
    if not p or (p.x - m.x) ^ 2 + (p.y - m.y) ^ 2 > D.MINE.move ^ 2 or h and m.h and abs(G.delta(h, m.h)) > D.MINE.turn then self.mine = nil end
end

local function beaten(...) return Near.beaten(...) end

function D:_tick(dt)
    self.runtime:tick(dt)
    if self.reach then
        if (self.reach:active() or self.reach.walk) and self.busy() then self.reach:release("busy") end
        self.reach:step(dt)
    end
    local p = player(self)
    keep(self, p)
    -- A gesture or a step of ours moves him, and carries him on a little: that is not his walk.
    if self.reach and (self.reach:active() or self.reach.walk) then self.led = self.clock + D.PUSH.led end
    -- How he goes: from where he was a tick ago. A leap is no walk.
    local last = self.was
    self.walks = nil
    if p and last and dt > 0 then
        local vx, vy = (p.x - last.x) / dt, (p.y - last.y) / dt
        local speed = math.sqrt(vx * vx + vy * vy)
        if speed < D.PUSH.jump then
            local w = self.pace.walks
            w.x, w.y, w.speed = vx, vy, speed
            self.walks = w
        end
    end
    if dt > 0 then
        self.was = p and self.pace.was or nil
        if p then self.was.x, self.was.y = p.x, p.y end
    end
    -- One door a tick, no more: one that waits for its place first, else one to look at again.
    self.clock = self.clock + dt
    local worked, due, due_id = false, nil, nil
    for id, home in pairs(self.homes) do
        if self.runtime.active[id] then
            if not worked and #home.todo > 0 then
                worked = true
                place_one(self, id, home)
            end
            for _, r in ipairs(home.doors) do
                if not r.move and self.clock - r.looked >= D.EVERY and (due == nil or r.looked < due.looked) then due, due_id = r, id end
            end
            for _, r in ipairs(home.doors) do door_tick(self, id, home, r, p, dt) end
        else
            for _, r in ipairs(home.doors) do r.solid, r.handle, r.wish = nil, nil, nil end      -- he went away: its leaves are gone
        end
    end
    if due and not worked and self.clock - self.look_at >= D.EVERY then
        self.look_at = self.clock
        measure(self, due_id, due)
        read_locks(self, due_id, self.homes[due_id])
    end
    if self.said then
        self.said.left = self.said.left - dt
        if self.said.left <= 0 then self.said = nil end
    end
    local text, hx, hy, hz, more = nil, nil, nil, nil, nil
    if not self.busy() then
        if p then
            local ok, h = pcall(self.facing)
            p.h = ok and h or nil
        end
        local r, id, cost = nearest(self, p)
        local pressed = r ~= nil and self.pressed() == true
        if r and self.reach then self.reach:warm() end
        local turned = r ~= nil and self.locks ~= nil and r.a == 0 and not r.move and self.next() == true
        if r and not beaten(self, p, cost, pressed or turned) then
            if turned and not (self.reach and self.reach:active()) then
                local ok, why = self:lock(id, r, not r.locked)
                if ok then sound(self, "unlock", r) end
                self.said = not ok and { text = SAY[why] or SAY.not_kept, left = D.SAY_FOR, r = r } or nil
            end
            if pressed then
                local ok, why = self:use(id, r, p)
                self.said = not ok and { text = SAY[why], left = D.SAY_FOR, r = r } or nil
            end
            local closes = r.a ~= 0
            if r.move then closes = r.move.to ~= 0 end
            if self.said and self.said.r == r then text = self.said.text
            elseif r.wish and not r.wish.auto and (r.waits or not r.move or r.move.to ~= 0) and not (self.reach and self.reach:active()) then
                -- It closes by itself, unless he says no.
                local note = r.waits or r.wish.age < D.SAY_FOR
                text = note and LATER[r.waits or r.wish.who or "player"] or "E   Leave the door open"
            elseif r.move and r.waits and not r.wish then text = r.waits == "people" and LATER.people or "Step back from the door"
            elseif r.locked then text = "G   Unlock the door"
            else
                text = closes and "E   Close the door" or "E   Open the door"
                if self.locks and r.a == 0 and not r.move then more = "G   Lock the door" end
            end
            -- Its handle, for whoever draws the line on the thing.
            local a = heading_of(r, r.a)
            local far = r.slides and r.a + D.HANDLE.edge or r.m.w - D.HANDLE.edge
            hx, hy, hz = r.x + cos(a) * far, r.y + sin(a) * far, r.z + D.HANDLE.up
        end
    end
    self.hint(text, hx, hy, hz, more)
end

-- What the script calls every tick. A fault never leaves a leaf in the way: they all lose their collision, and after
-- D.FAULTS of them the doors are taken away until the script starts again. Returns false and the error on a fault.
function D:tick(dt)
    if self.off then return true end
    dt = max(0, min(dt or 0, 0.25))
    local ok, err = pcall(self._tick, self, dt)
    if ok then return true end
    self.faults = self.faults + 1
    self.log("VCL|DOORS|ERROR|" .. self.faults .. "|" .. tostring(err))
    if self.reach then pcall(self.reach.release, self.reach, "error", true) end
    self:_loosen()
    pcall(self.hint, nil)
    if self.faults >= D.FAULTS then
        self:unload()
        self.off = true
    end
    return false, err
end

-- Every leaf we hold loses its collision.
function D:_loosen()
    for id, home in pairs(self.homes) do
        for _, r in ipairs(home.doors) do
            local e = leaf_of(self, id, r)
            if e then pcall(self.world.solid, e.handle, false) end
            r.solid = nil
        end
    end
end

-- For the Studio and the menus: { doors, live, open, blocked, failed } of a home.
function D:status(id)
    local s = { doors = 0, live = 0, open = 0, blocked = 0, failed = 0 }
    local home = self.homes[id]
    for _, r in ipairs(home and home.doors or {}) do
        s.doors = s.doors + 1
        if leaf_of(self, id, r) then s.live = s.live + 1 end
        if r.a ~= 0 then s.open = s.open + 1 end
        if r.failed then s.failed = s.failed + 1 elseif not r.usable then s.blocked = s.blocked + 1 end
    end
    return s
end

-- The script stops: every leaf and frame of ours goes. Returns how many.
function D:unload()
    if self.reach then pcall(self.reach.release, self.reach, "unload", true) end
    self:_loosen()
    pcall(self.hint, nil)
    local ok, n = pcall(self.runtime.unload, self.runtime)
    self.homes = {}
    return ok and n or 0
end

-- Seldom asked for: in vcl_inner_doors_more, loaded when they are asked for.
-- (what the functions below share with this module)
D._own = { wall_boxes = wall_boxes, heading_of = heading_of, wide_of = wide_of, least_of = least_of, around = around, sweep = sweep, HERE = HERE,
    leaf_from = leaf_from, F = F, ways = ways, read_locks = read_locks }
require("vcl_memory").parts(D, "vcl_inner_doors_more", { "choices", "ways", "fitter", "lock" })
require("vcl_memory").parts(F, "vcl_inner_doors_more", { "_room", "_hold", "_begin", "_near", "_look", "_slide", "_try", "step" })

-- For where he is: in vcl_inner_doors_near, loaded when they are asked for.
-- (what the functions below share with this module)
D._near = { wall_boxes = wall_boxes, heading_of = heading_of, wide_of = wide_of, least_of = least_of, around = around, sweep = sweep, shuts = shuts,
    leaf_from = leaf_from, level = level, catches = catches, spot = spot, ways = ways, choose = choose, read_locks = read_locks, leaf_of = leaf_of,
    start = start, sound = sound, SAY = SAY, caught = caught, forget = forget, nearest = nearest }
require("vcl_memory").parts(D, "vcl_inner_doors_near", { "place", "trim", "boxes", "code", "version", "list", "count", "near" })

return D
