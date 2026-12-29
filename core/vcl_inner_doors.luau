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

local cos, sin, abs, min, max, floor = math.cos, math.sin, math.abs, math.min, math.max, math.floor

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

-- The doors an opening can be given, the one that leaves the least to close first: { { id, name, gap, over, seen, slides },
-- ... }. Up to the ceiling of a finished room a leaf of full height needs nothing above it ; between site panels, whose room
-- is higher, it leaves a slit no piece closes, which the others do not. One that slides comes last.
function D.choices(w, index, room)
    local hole, out = D.hole(w, index, room), {}
    if not hole then return out end
    for i, m in ipairs(D.MODELS) do
        local f = D.fit(m, hole)
        if f then out[#out + 1] = { id = m.id, name = m.name, gap = f.gap, over = f.over, seen = m.seen, slides = m.slides, order = i, tall = m.h >= D.TALL } end
    end
    local function rank(r)                  -- whole centimetres
        if r.slides then return 1000 end
        local more = hole.height == nil and (hole.part and not r.tall and 0.06 or not hole.part and r.tall and 0.2) or 0
        return floor((r.gap + max(0, (r.over or 0) - 0.05) + more) * 100 + 0.5)
    end
    table.sort(out, function(a, b)
        local ra, rb = rank(a), rank(b)
        if ra ~= rb then return ra < rb end
        return a.order < b.order
    end)
    return out
end

-- Half the thickness of a wall as it is built.
local function thick(hole)
    if hole.painted then return Finish.PAINT.half end
    if not hole.part then return Architect.THICK / 2 + Architect.STAGGER end
    local out = 0
    for _, l in ipairs(hole.part.leaves) do
        local m = type(l.slab) == "table" and l.slab or Finish.SLABS[l.slab]
        out = max(out, hole.part.both and m.hi[2] + 0.003 or m.along == "y" and m.hi[1] or m.hi[2] - m.lo[2])
    end
    return out
end
-- A door that slides: x, y is the end of the leaf that crosses the opening, h the way it goes ; wide: the metres to go for
-- the opening to be free, as far as the wall goes, without covering another opening ; least: under them it is no door ;
-- skip: the metres it goes before the opening begins to show.
local function sliding(w, index, d, m, fit, hole)
    local L, leaf = Architect.length(w), fit.leaf
    local along = math.atan2(w.y2 - w.y1, w.x2 - w.x1)
    local lo = max(0, min(L - leaf.w, (hole.from + hole.to - leaf.w) / 2))
    local ahead = d.hinge == "right"
    local stop = ahead and L or 0
    for i, o in ipairs(w.openings) do
        local wider = hole.painted and (Finish.PAINT.doorway - o.width) / 2 or 0
        if ahead and i > index then stop = min(stop, o.at - wider) elseif not ahead and i < index then stop = max(stop, o.at + o.width + wider) end
    end
    local full = ahead and hole.to - lo or lo + leaf.w - hole.from
    local skip = ahead and hole.from - lo or lo + leaf.w - hole.to
    local wide = min(full, ahead and stop - lo - leaf.w or lo - stop)
    local n = (d.swing == "out" and -1 or 1) * (thick(hole) + D.SLIDE.off + m.half)
    local c, s = (w.x2 - w.x1) / L, (w.y2 - w.y1) / L
    local function at(v, n2) return w.x1 + c * v - s * n2, w.y1 + s * v + c * n2 end
    local x, y = at(ahead and lo or lo + leaf.w, n)
    local cx, cy = at(hole.c, 0)
    return { m = { id = m.id, name = m.name, model = leaf.model, w = leaf.w, h = m.h, half = m.half, slides = true }, door = d, slides = true, x = x, y = y, z = (w.z or 0) + D.LIFT,
        h = G.norm(ahead and along or along + math.pi), spin = leaf.back and math.pi or 0, turn = 1, cx = cx, cy = cy, along = G.norm(along), floor = w.z or 0,
        wide = max(0, wide), least = skip + min(D.SLIDE.least, hole.to - hole.from - 0.02), skip = skip, full = full, hole = hole, c = hole.c }
end

-- Where a door stands, in the property's frame: the hinge, the heading of the closed leaf, and `turn`: +1 when opening
-- "in" is turning left. nil and a code: "no_door", "unknown", "too_large".
function D.place(w, index, room)
    local o = w.openings and w.openings[index]
    local d = o and Architect.door(o.door)
    if not d then return nil, "no_door" end
    local m = D.model(d.model)
    if not m then return nil, "unknown" end
    local hole = D.hole(w, index, room)
    local fit = D.fit(m, hole)
    if not fit then return nil, "too_large" end
    if m.slides then return sliding(w, index, d, m, fit, hole) end
    -- The wall comes up to it (see Architect.doorway): it hangs in the middle of what is left.
    local c, n = hole.c, 0
    if not hole.painted then
        local from, to = Architect.doorway(w, o, hole.part ~= nil)
        c = (from + to) / 2
        local dark = Architect.frame(o, hole.part ~= nil)
        if dark then c, n = c + (dark == Finish.FRAMES[2] and 0.261 or 0), dark.y end
    end
    local L = Architect.length(w)
    local ux, uy = (w.x2 - w.x1) / L, (w.y2 - w.y1) / L
    local left = d.hinge == "left"
    local s = c + (left and -m.w / 2 or m.w / 2)
    local along = math.atan2(uy, ux)
    local function at(v) return w.x1 + ux * v - uy * n, w.y1 + uy * v + ux * n end
    local x, y = at(s)
    local cx, cy = at(c)
    return { m = m, door = d, x = x, y = y, z = (w.z or 0) + D.LIFT, h = G.norm(left and along or along + math.pi),
        turn = left and 1 or -1, cx = cx, cy = cy, along = G.norm(along), frame = fit.frame, floor = w.z or 0, hole = hole, c = c }
end

-- What closes the hole round a door ---------------------------------------------------------------------------------
D.OUTER = 0.38          -- metres a hidden piece may go into the outer wall of a room of our own (0.4 thick)
D.HEAD = 0.003          -- between the top of a leaf and what closes the wall above it

-- How far a piece hidden in a wall may go past its ends: into the outer wall, or into the partition it ends against.
local function past(w, room, walls)
    local L = Architect.length(w)
    local ux, uy = (w.x2 - w.x1) / L, (w.y2 - w.y1) / L
    local function beyond(x, y, dx, dy)
        local out = 0
        if type(room) == "table" and room.w and room.d then
            local near = math.huge              -- to the inner face of the outer wall it runs into
            if dx < -0.98 then near = x + room.w / 2 elseif dx > 0.98 then near = room.w / 2 - x
            elseif dy < -0.98 then near = y elseif dy > 0.98 then near = room.d - y end
            if near < 0.02 and near > -0.3 then out = D.OUTER + near end
        end
        for _, o in ipairs(walls or {}) do
            local l = Architect.length(o)
            local vx, vy = (o.x2 - o.x1) / l, (o.y2 - o.y1) / l
            if o ~= w and abs((o.z or 0) - (w.z or 0)) < 0.5 and abs(vx * dx + vy * dy) < 0.05 then
                local far = abs((o.x1 - x) * dx + (o.y1 - y) * dy) < 0.4 and (o.x1 - x) * dx + (o.y1 - y) * dy or nil
                local s = (x - o.x1) * vx + (y - o.y1) * vy
                local thin = Finish.partition(o.style)
                local half = thin and (thin.paint and 0.075 or 0.015) or 0.1
                for _, run in ipairs(far and far > -half - 0.02 and far < half + 0.02 and Architect.runs(o) or {}) do
                    if s > run[1] + 0.02 and s < run[2] - 0.02 then
                        out = max(out, far + half)
                    end
                end
            end
        end
        return max(0, out)
    end
    return beyond(w.x1, w.y1, -ux, -uy), beyond(w.x2, w.y2, ux, uy)
end

-- The pieces that close the wall round a door: at = D.place(w, index, room) ; walls (optional): those of the home. In the
-- property's frame: { { model, x, y, z, h, pitch, roll }, ... }, radians. Nothing scaled ; whatever is too long is hidden
-- in the wall or above the ceiling. All of them are higher than a person, or inside the wall: they need no collision.
function D.trim(w, index, room, at, walls)
    local out = {}
    local hole, m = at.hole, at.m
    if at.slides then return out end
    local L = Architect.length(w)
    local ux, uy = (w.x2 - w.x1) / L, (w.y2 - w.y1) / L
    local function put(model, s, n, up, yaw, pitch, roll)
        out[#out + 1] = { model = model, x = w.x1 + ux * s - uy * n, y = w.y1 + uy * s + ux * n, z = (w.z or 0) + up,
            h = G.norm(at.along + math.rad(yaw)), pitch = pitch and math.rad(pitch) or nil, roll = roll and math.rad(roll) or nil }
    end
    -- Where hidden pieces may be: from the opening before to the one after, or a little past the ends of the wall.
    local a, b = past(w, room, walls)
    local lo, hi, from, to = -a, L + b, nil, nil
    for i, o in ipairs(w.openings) do
        local f, t = Architect.doorway(w, o, hole.part ~= nil)
        if hole.painted then f, t = o.at + o.width / 2 - Finish.PAINT.doorway / 2, o.at + o.width / 2 + Finish.PAINT.doorway / 2 end
        if i < index then lo = t elseif i > index then hi = min(hi, f) else from, to = f, t end
    end
    -- The first end of a piece `len` long that covers the opening, or nil.
    local function start(len, slack)
        slack = slack or 0
        if hi - lo + slack < len then return nil end
        return max(lo - slack / 2, min(hi + slack / 2 - len, (from + to - len) / 2))
    end
    local top = D.LIFT + m.h + D.HEAD
    if hole.painted then
        -- Beside the leaf, or its frame: pale stone inside the thickness of the wall. Above it: a white board in the head.
        local e = at.frame and D.FRAME / 2 - 0.005 or m.w / 2 + Architect.EDGE
        local J = Finish.JAMB
        local wide, deep = J.hi[2], J.hi[1] / 2
        if to - at.c > e + 0.002 then
            if at.c - e - wide >= lo then put(J.model, at.c - e, -deep, 0, 90) end
            if at.c + e + wide <= hi then put(J.model, at.c + e, deep, 0, -90) end
        end
        if not at.frame then
            local K = Finish.LINTELS.k
            local s = start(K.slab.hi[1] - K.slab.lo[1])
            if s then put(K.slab.model, s - K.slab.lo[1], K.n, top - K.slab.lo[3], 0) end
        end
        return out
    end
    if m.h >= D.TALL then return out end
    if not hole.part then
        local S = Finish.SHEET
        local s = start(S.hi[2] - S.lo[2], 0.1)
        if s then put(S.model, s - S.lo[2], -S.hi[3] / 2, top - S.lo[1], -90, nil, -90) end
        return out
    end
    if hole.part.both then
        for _, t in ipairs(Finish.TRANSOMS) do
            if t.w >= to - from + 0.02 then
                local s = start(t.w)
                if s then put(t.model, s + t.w / 2, -0.0015, top, 0) return out end
            end
        end
        return out
    end
    local K = Finish.LINTELS[hole.part.letter]
    local len = K.laid and K.slab.hi[3] - K.slab.lo[3]
    local s = len and start(len)
    if s then
        for k, up in ipairs(K.ups) do
            local n, S = K.n - (k - 1) * 0.003, K.slab
            if S.along == "y" then
                put(S.model, s - S.lo[3], n, top + up - S.lo[2], 90, 90)
                put(S.model, s + S.hi[3], -n, top + up - S.lo[2], -90, 90)
            else
                put(S.model, s + S.hi[3], n, top + up - S.lo[1], 0, nil, -90)
                put(S.model, s - S.lo[3], -n, top + up - S.lo[1], 180, nil, -90)
            end
        end
        return out
    end
    -- White slats, 2 m long: they need no turning, and fit in every wall.
    K = Finish.LINTELS.k
    s = start(K.slab.hi[1] - K.slab.lo[1])
    if s then
        for k, up in ipairs(K.ups) do put(K.slab.model, s - K.slab.lo[1], K.n + (k == 1 and 0.0004 or -0.0004), top + up - K.slab.lo[3], 0) end
    end
    return out
end

-- What stands in the way ------------------------------------------------------------------------------------------

-- Furniture items ({ model, x, y, z, h, ghost }, world) -> the boxes of those around x, y, for opts.furniture.
-- def(model) -> { bb_min, bb_max } or nil.
function D.boxes(items, def, x, y)
    local out = {}
    for _, it in ipairs(items or {}) do
        local d = not it.ghost and abs(it.x - x) < D.LARGEST and abs(it.y - y) < D.LARGEST and def(it.model) or nil
        if d and d.bb_min and d.bb_max then out[#out + 1] = G.footprint(d.bb_min, d.bb_max, it.x, it.y, it.z, it.h or 0) end
    end
    return out
end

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
local function shift_of(r, a)
    if not r.slides then return 0, 0 end
    return cos(r.base) * a, sin(r.base) * a
end
local function wide_of(r) return r.slides and r.wide or D.WIDE end          -- fully open
local function least_of(r) return r.slides and r.least or D.LEAST end       -- under this a person does not pass
local function step_of(r) return r.slides and D.SLIDE.step or D.STEP end

-- Does a box stand in the strip one that slides goes through, from end to end? The others need no look at any step.
local function crosses(r, dx, dy, b, bc, bs)
    local mid = (r.m.w + r.wide) / 2
    local lx, ly, c, s = mid - 0.01, r.m.half - 0.01, cos(r.base), sin(r.base)
    dx, dy = dx - c * mid, dy - s * mid
    local cc, ss = abs(c * bc + s * bs), abs(s * bc - c * bs)
    return abs(dx * c + dy * s) < lx + b.hx * cc + b.hy * ss and abs(dy * c - dx * s) < ly + b.hx * ss + b.hy * cc
        and abs(dx * bc + dy * bs) < b.hx + lx * cc + ly * ss and abs(dy * bc - dx * bs) < b.hy + lx * ss + ly * cc
end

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

-- Does the leaf meet one of them at this angle? Two turned rectangles are apart when one of their four axes tells so.
-- 1 cm of overlap is let through: touching is fine.
local function meets(r, a, boxes)
    if #boxes == 0 then return false end
    local h, mid, lx, ly = heading_of(r, a), (D.NEAR + r.m.w - D.TIP) / 2, (r.m.w - D.TIP - D.NEAR) / 2 - 0.01, r.m.half - 0.01
    -- One that slides never grazes: all of it counts, and it has to be free in front of it to the centimetre.
    if r.slides then mid, lx = a + r.m.w / 2, r.m.w / 2 - 0.01 end
    local c, s = cos(h), sin(h)
    local mx, my = c * mid, s * mid
    for _, b in ipairs(boxes) do
        local dx, dy = b.x - mx, b.y - my
        local cc, ss = abs(c * b.c + s * b.s), abs(s * b.c - c * b.s)
        if abs(dx * c + dy * s) < lx + b.hx * cc + b.hy * ss and abs(dy * c - dx * s) < ly + b.hx * ss + b.hy * cc
            and abs(dx * b.c + dy * b.s) < b.hx + lx * cc + ly * ss and abs(dy * b.c - dx * b.s) < b.hy + lx * ss + ly * cc then
            return true
        end
    end
    return false
end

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
-- Marks the boxes that touch the leaf at rest: walls always, furniture only if it did while the door was shut.
local function rested(r)
    local was, now = r.rest or {}, {}
    local shut = r.a == 0 and not r.move
    for _, b in ipairs(r.slides and {} or r.boxes) do
        if meets(r, 0, { b }) then
            local key = string.format("%.2f %.2f %.2f %.2f", b.x, b.y, b.hx, b.hy)
            b.rest = b.wall or shut or was[key] == true
            now[key] = b.rest or nil
        end
    end
    r.rest = now
end

-- For who gives an opening its door (the Studio, a menu): the hinges and swings that work there, the widest first:
-- { { hinge, swing, angle (radians ; metres for a door that slides) }, ... }. walls: those of the home ; own: which one ; model: an id of D.MODELS ;
-- boxes (optional): furniture, in the property's frame like the walls. Empty: no door can open there.
local HERE = { x = 0, y = 0, z = 0, heading = 0 }
-- The leaf of a door that stands at `at` (D.place), as :sweep and :around want it.
local function leaf_from(at, own)
    return { m = at.m, x = at.x, y = at.y, z = at.z, base = at.h, turn = at.turn, own = own, slides = at.slides, wide = at.wide, least = at.least, skip = at.skip, full = at.full }
end
-- The leaf of a model in an opening, hinged on one side (one that slides: on one face) ; nil when it does not fit.
local function hung(walls, own, index, model, hinge, room, swing)
    local w = walls[own]
    local o = w.openings[index]
    local alone = { x1 = w.x1, y1 = w.y1, x2 = w.x2, y2 = w.y2, z = w.z, style = w.style, openings = {} }
    for i, x in ipairs(w.openings) do alone.openings[i] = i == index and { at = o.at, width = o.width, door = { model = model, hinge = hinge, swing = swing } } or x end
    local at = D.place(alone, index, room)
    return at and leaf_from(at, own) or nil
end

function D.ways(walls, own, index, model, room, boxes)
    local out = {}
    local all = wall_boxes(walls, HERE, room)
    local slides = (D.model(model) or {}).slides
    for _, hinge in ipairs(Architect.HINGES) do
        local r, near = nil, {}
        for i, swing in ipairs({ "in", "out" }) do
            if i == 1 or slides then
                r, near = hung(walls, own, index, model, hinge, room, swing), {}
                if r then
                    around(r, all, near)
                    around(r, boxes or {}, near)
                end
            end
            if r then
                local angle = abs(sweep(r, 0, (slides or swing == "in") and wide_of(r) or -D.WIDE, near))
                if angle >= least_of(r) then out[#out + 1] = { hinge = hinge, swing = swing, angle = angle, order = #out } end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.angle ~= b.angle then return a.angle > b.angle end
        return a.order < b.order
    end)
    return out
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
function D.fitter(o)
    local self = setmetatable({ o = o, walls = o.walls, room = o.room, items = o.items or {}, given = 0, had = 0, wide = 0, blocked = 0, replaced = 0, sliding = 0,
        things = {}, seen = 0, jobs = {}, at = 1, keep = {}, all = wall_boxes(o.walls, HERE, o.room) }, F)
    for i, w in ipairs(o.walls) do
        for k, op in ipairs(w.openings) do self.jobs[#self.jobs + 1] = { own = i, index = k, had = op.door ~= nil } end
    end
    -- The doors that are there first: the others keep out of their way.
    table.sort(self.jobs, function(a, b)
        if a.had ~= b.had then return a.had end
        if a.own ~= b.own then return a.own < b.own end
        return a.index < b.index
    end)
    return self
end

local function crosses(w, ax, ay, bx, by)
    local function side(x1, y1, x2, y2, x, y) return (x2 - x1) * (y - y1) - (y2 - y1) * (x - x1) end
    return side(w.x1, w.y1, w.x2, w.y2, ax, ay) * side(w.x1, w.y1, w.x2, w.y2, bx, by) < 0
        and side(ax, ay, bx, by, w.x1, w.y1) * side(ax, ay, bx, by, w.x2, w.y2) < 0
end
-- What the room at this point is for: "bath", "bed" or nil. A doorway parts two rooms, as for the lights.
function F:_room(x, y, z)
    local found, left = nil, D.FIT.looks
    for _, t in ipairs(self.things) do
        if (t.x - x) ^ 2 + (t.y - y) ^ 2 < D.FIT.sees ^ 2 and abs(t.z - z) < D.LEVEL and (t.kind == "bath" or not found) and left > 0 then
            local open = true
            left = left - #self.walls
            for _, w in ipairs(self.walls) do if abs((w.z or 0) - z) < D.LEVEL and crosses(w, x, y, t.x, t.y) then open = false break end end
            if open then found = t.kind end
            if found == "bath" then return found end
        end
    end
    return found
end

-- The floor a leaf sweeps on one side, as a box: nothing else should open into it.
local function swept(at, side)
    local a, b = at.h, at.h + at.turn * side * D.WIDE
    local w = at.m.w / 2
    return { x = at.x + (cos(a) + cos(b)) * w, y = at.y + (sin(a) + sin(b)) * w, hx = w, hy = w, heading = a, zmin = at.z, zmax = at.z + 2 }
end
function F:_hold(own, index)
    local at = D.place(self.walls[own], index, self.room)
    if not at then return end
    if at.slides then           -- the strip it slides in
        local v = (at.m.w + at.wide) / 2
        self.keep[#self.keep + 1] = { x = at.x + cos(at.h) * v, y = at.y + sin(at.h) * v, hx = v, hy = at.m.half, heading = at.h, zmin = at.z, zmax = at.z + 2 }
        return
    end
    local s = at.door.swing
    if s ~= "out" then self.keep[#self.keep + 1] = swept(at, 1) end
    if s ~= "in" then self.keep[#self.keep + 1] = swept(at, -1) end
end

-- How good a way to open is: more is better.
local function worth(way, job)
    return (way.angle >= D.FIT.full and 0 or -6) + (way.swing == job.into and 2 or 0) + (way.hinge == job.corner and 1 or 0) - (way.tight and 3 or 0) - (way.buried and 8 or 0)
end
-- Open, does the leaf stand across a passage: nothing behind it, and less than a person's width past its free edge?
-- boxes: those around it (see around), its own wall left out.
local function across(r, side, boxes)
    local a = heading_of(r, side * D.WIDE)
    local c, s = cos(a), sin(a)
    local function hits(from, to, n, times)
        for _, b in ipairs(boxes) do
            for i = 0, times do
                local v = from + (to - from) * i / times
                local dx, dy = c * v - s * n - b.x, s * v + c * n - b.y
                if abs(dx * b.c + dy * b.s) < b.hx and abs(dy * b.c - dx * b.s) < b.hy then return true end
            end
        end
        return false
    end
    if not hits(r.m.w + 0.05, r.m.w + D.FIT.pass, 0, 3) then return false end
    -- Along a wall it is in nobody's way: the hinge side of it is the side it came from, the other one is behind.
    return not hits(0.3, r.m.w, 0.35 * r.turn * side, 2)
end

function F:_begin(job)
    local w = self.walls[job.own]
    local op = w.openings[job.index]
    local L = Architect.length(w)
    local ux, uy, m = (w.x2 - w.x1) / L, (w.y2 - w.y1) / L, op.at + op.width / 2
    local x, y, n = w.x1 + ux * m, w.y1 + uy * m, D.FIT.beside
    local left, right = self:_room(x - uy * n, y + ux * n, w.z or 0), self:_room(x + uy * n, y - ux * n, w.z or 0)
    job.bath = left == "bath" or right == "bath"
    if left ~= right then
        local of = job.bath and "bath" or "bed"
        job.into = left == of and "in" or right == of and "out" or nil
    end
    job.corner = op.at <= L - op.at - op.width and "left" or "right"
    job.boxes = D.boxes(self.items, self.o.def, x, y)
    -- The leaves that fill it. Among those that fill it as well as the best one, the ones asked for first.
    local fits, order, least = {}, {}, nil
    for _, c in ipairs(D.choices(w, job.index, self.room)) do
        if c.slides then job.slides = c.id
        elseif c.gap <= D.FIT.gap then
            fits[#fits + 1] = c
            least = min(least or c.gap, c.gap)
        end
    end
    for _, tall in ipairs({ true, false }) do
        local function add(c)
            if not order[c.id] and ((c.over or 0) <= D.FIT.over) == tall then
                order[c.id] = true
                order[#order + 1] = c.id
            end
        end
        for _, id in ipairs(job.bath and { "bath" } or self.o.prefer or {}) do
            for _, c in ipairs(fits) do if c.id == id and c.gap <= least + D.FIT.same then add(c) end end
        end
        for _, c in ipairs(fits) do if c.id ~= "bath" or job.bath then add(c) end end
    end
    -- The leaf that was there first: another hinge may do.
    if job.old and order[job.old.model] and not (D.model(job.old.model) or {}).slides then
        for i, id in ipairs(order) do if id == job.old.model then table.remove(order, i) break end end
        table.insert(order, 1, job.old.model)
    end
    job.models, job.tried, job.next, job.polite, job.any = order, {}, 1, true, #order > 0 or job.slides ~= nil
end

-- Is the closed leaf in another partition or in a piece of furniture? Openings are often drawn over the end of the next
-- wall: 4 cm of it are let through.
local function buried(r, boxes)
    local mid, lx, ly = r.m.w / 2, r.m.w / 2 - 0.04, r.m.half
    local c, s = cos(r.base), sin(r.base)
    for _, b in ipairs(boxes) do
        local dx, dy = b.x - c * mid, b.y - s * mid
        local cc, ss = abs(c * b.c + s * b.s), abs(s * b.c - c * b.s)
        if abs(dx * c + dy * s) < lx + b.hx * cc + b.hy * ss and abs(dy * c - dx * s) < ly + b.hx * ss + b.hy * cc
            and abs(dx * b.c + dy * b.s) < b.hx + lx * cc + ly * ss and abs(dy * b.c - dx * b.s) < b.hy + lx * ss + ly * cc then return true end
    end
    return false
end

-- What a leaf has to keep out of: the walls, the furniture and, polite, the arcs of the other doors and the arrival.
function F:_near(leaf, job, polite)
    local near = {}
    around(leaf, self.all, near)
    around(leaf, job.boxes, near)
    if polite then
        around(leaf, self.keep, near)
        if self.room then
            local z = self.walls[job.own].z or 0
            around(leaf, { { x = 0, y = D.FIT.deep / 2, hx = D.FIT.half, hy = D.FIT.deep / 2, heading = 0, zmin = z, zmax = z + 2 } }, near)
        end
    end
    return near
end

-- A door that is there: does it open all the way? A side a step. Returns done, hindered.
function F:_look(job)
    local t = job.look
    if not t then
        local at = D.place(self.walls[job.own], job.index, self.room)
        if not at then return true, false end                 -- not one of ours to judge: it stays as it is
        job.boxes = D.boxes(self.items, self.o.def, at.x, at.y)
        local leaf = leaf_from(at, job.own)
        job.look = { leaf = leaf, near = self:_near(leaf, job), sides = at.slides and { 1 } or at.door.swing == "both" and { 1, -1 } or { at.door.swing == "in" and 1 or -1 }, next = 1, most = 0, short = false }
        return false
    end
    local side = t.sides[t.next]
    if side then
        local a = abs(sweep(t.leaf, 0, side * wide_of(t.leaf), t.near))
        t.most = max(t.most, a)
        -- A side it never opens to does not count, when the other one is free.
        if a >= least_of(t.leaf) and a < (t.leaf.slides and least_of(t.leaf) or D.FIT.full) then t.short = true end
        t.next = t.next + 1
        return false
    end
    return true, t.short or t.most < least_of(t.leaf) or not t.leaf.slides and buried(t.leaf, t.near)
end

-- One that slides, on each face and to each side: one of the four a step. True once all of them are known.
local WAYS = { { "in", "left" }, { "in", "right" }, { "out", "left" }, { "out", "right" } }
function F:_slide(job)
    local t = job.slide
    if not t then
        t = { next = 1 }
        job.slide = t
    end
    local way = WAYS[t.next]
    if not way then return true end
    t.next = t.next + 1
    local leaf = hung(self.walls, job.own, job.index, job.slides, way[2], self.room, way[1])
    if leaf then
        local a = sweep(leaf, 0, leaf.wide, self:_near(leaf, job, job.polite))
        if a >= leaf.least then
            -- The widest passage ; as wide, on the face the bedroom or the bathroom does not see.
            local v = floor((a - leaf.skip) * 100 + 0.5) + (job.into and way[1] ~= job.into and 5 or 0)
            if not t.value or v > t.value then t.value, t.door = v, { model = job.slides, hinge = way[2], swing = way[1], open = false } end
        end
    end
    return false
end

-- One leaf in one opening, a step at a time: how it opens with each hinge, to each side. True once all four are known.
function F:_try(job, id)
    local t = job.try
    if not t then
        t = { hinge = 1, side = 0, ways = {} }
        job.try = t
    end
    if t.side == 0 then
        t.leaf = hung(self.walls, job.own, job.index, id, Architect.HINGES[t.hinge], self.room)
        t.near, t.solid = {}, {}
        if t.leaf then
            around(t.leaf, self.all, t.solid, D.FIT.pass)
            around(t.leaf, job.boxes, t.solid, D.FIT.pass)
            t.near = self:_near(t.leaf, job, job.polite)
            t.buried = buried(t.leaf, t.solid)
        end
    elseif t.leaf then
        local side = t.side == 1 and 1 or -1
        local angle = abs(sweep(t.leaf, 0, side * D.WIDE, t.near))
        if angle >= D.LEAST then
            t.ways[#t.ways + 1] = { hinge = Architect.HINGES[t.hinge], swing = side == 1 and "in" or "out", angle = angle, tight = across(t.leaf, side, t.solid), buried = t.buried }
        end
    end
    t.side = t.side + 1
    if t.side > 2 then t.hinge, t.side = t.hinge + 1, 0 end
    return t.hinge > #Architect.HINGES
end

-- The best of the ways a leaf can open -> the door, and how far it opens.
local function best_of(job, id, ways)
    local best, value, free = nil, nil, {}
    for _, way in ipairs(ways) do
        local v = worth(way, job)
        if way.angle >= D.FIT.full and not way.tight and not way.buried then free[way.hinge] = (free[way.hinge] or 0) + 1 end
        if not value or v > value then best, value = way, v end
    end
    if not best then return nil end
    -- Both sides free: it opens away from him, he never has to step back.
    local both = free[best.hinge] == 2 and best.hinge or free[job.corner] == 2 and job.corner or free.left == 2 and "left" or free.right == 2 and "right" or nil
    return { model = id, hinge = both or best.hinge, swing = both and "both" or best.swing, open = false }, best.buried and min(best.angle, D.LEAST) or best.angle
end

function F:step()
    -- What the furniture tells, some pieces at a time.
    if self.seen < #self.items then
        for i = self.seen + 1, min(#self.items, self.seen + 40) do
            local it = self.items[i]
            local kind = self.o.kind and self.o.kind(it.model) or nil
            if kind == "bath" or kind == "bed" then self.things[#self.things + 1] = { x = it.x, y = it.y, z = it.z, kind = kind } end
            self.seen = i
        end
        return false
    end
    local job = self.jobs[self.at]
    if not job then return true end
    if job.had and not job.old then
        local known, hindered = self:_look(job)
        if not known then return false end
        self.at = self.at + 1
        if hindered then
            -- Its turn comes again after the others, as an opening without a door.
            job.old = self.walls[job.own].openings[job.index].door
            self.jobs[#self.jobs + 1] = job
        else
            self.had = self.had + 1
            self:_hold(job.own, job.index)
        end
        return self.jobs[self.at] == nil
    end
    if not job.models then
        self:_begin(job)
        return false
    end
    local id = job.models[job.next]
    local door, done = nil, false
    if id then
        local m = D.model(id)
        local size = m.w .. "x" .. m.h
        if not job.tried[size] then
            if not self:_try(job, id) then return false end
            job.tried[size] = true
            local best, angle = best_of(job, id, job.try.ways)
            job.try = nil
            if best and (not job.best or angle > job.angle + 0.05) then job.best, job.angle = best, angle end
            if job.best and job.angle >= D.FIT.full then door = job.best end
        end
        job.next = job.next + 1
    elseif job.slides and not (job.slide and job.slide.done) then
        -- No leaf turns all the way: one that slides, if it can.
        if self:_slide(job) then
            job.slide.done = true
            door = job.slide.door
        end
    elseif not job.best and job.polite then
        job.polite, job.next, job.tried, job.slide = false, 1, {}, nil        -- in the way of another door rather than none
    else
        door, done = job.best, true
    end
    if door or done then
        local op = self.walls[job.own].openings[job.index]
        -- A door that was there only leaves for a better one.
        if job.old and done and (not door or job.look.most >= D.LEAST) then
            self.had = self.had + 1
            self:_hold(job.own, job.index)
        elseif door then
            op.door = door
            self.given = self.given + 1
            if job.old then self.replaced = self.replaced + 1 end
            if (D.model(door.model) or {}).slides then self.sliding = self.sliding + 1 end
            self:_hold(job.own, job.index)
        elseif not job.any then
            self.wide = self.wide + 1
        else
            self.blocked = self.blocked + 1
        end
        self.at = self.at + 1
    end
    return self.jobs[self.at] == nil
end

-- The player's distance from the leaf at an angle, on the ground.
local function gap_to(r, a, px, py)
    local h = heading_of(r, a)
    local dx, dy = cos(h), sin(h)
    local mx, my = shift_of(r, a)
    px, py = px - mx, py - my
    local t = max(0, min(r.m.w, (px - r.x) * dx + (py - r.y) * dy))
    return math.sqrt((px - r.x - dx * t) ^ 2 + (py - r.y - dy * t) ^ 2)
end

-- On the same storey as the door?
local function level(r, pz) return abs(pz - D.STAND - r.z) < D.LEVEL end

-- Is he in the leaf, as it stands?
local function touches(r, a, p, body) return p ~= nil and level(r, p.z) and gap_to(r, a, p.x, p.y) < (body or D.BODY) end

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

-- Does a wall stand between two points? The last centimetres do not count: a leaf may lie against it.
local function hidden(walls, ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    local far = math.sqrt(dx * dx + dy * dy)
    if far < 0.3 then return false end
    local cut = (far - 0.15) / far
    dx, dy = dx * cut, dy * cut
    for _, b in ipairs(walls) do
        local c, s = cos(b.heading), sin(b.heading)
        local u, v, du, dv = (ax - b.x) * c + (ay - b.y) * s, (ay - b.y) * c - (ax - b.x) * s, dx * c + dy * s, dy * c - dx * s
        -- The part of the way inside its length, then inside its thickness.
        local a, e = 0, 1
        if abs(du) > 1e-9 then
            local p, q = (-b.hx - u) / du, (b.hx - u) / du
            a, e = max(a, min(p, q)), min(e, max(p, q))
        elseif abs(u) >= b.hx then e = -1 end
        if abs(dv) > 1e-9 then
            local p, q = (-b.hy - v) / dv, (b.hy - v) / dv
            a, e = max(a, min(p, q)), min(e, max(p, q))
        elseif abs(v) >= b.hy then e = -1 end
        if a < e then return true end
    end
    return false
end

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
    self.tilts = {}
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
    return { x = x, y = y, z = z }
end

local function ways(r)
    if r.slides or r.door.swing == "in" then return { 1 } elseif r.door.swing == "out" then return { -1 } end
    return { 1, -1 }
end

-- How far each way is free, and whether the door can be shown at all.
local function measure(self, id, r)
    -- Nothing was moved in this home since the last look at this door: the answer is the same.
    local ok, state = pcall(self.furnished, id)
    if ok and state ~= nil and r.state == state then r.looked = self.clock return end
    r.state = ok and state or nil
    local boxes = {}
    around(r, self.homes[id].walls, boxes)
    local ok, list = pcall(self.furniture, id, r.x, r.y)
    if ok and type(list) == "table" then around(r, list, boxes) end
    r.looked = self.clock
    r.boxes, r.free, r.usable = boxes, { [1] = 0, [-1] = 0 }, false
    rested(r)
    for _, s in ipairs(ways(r)) do
        r.free[s] = abs(sweep(r, 0, s * wide_of(r), boxes))
        if r.free[s] >= least_of(r) then r.usable = true end
    end
end

-- The way to open: the only one there is, or away from the player.
local function choose(r, p)
    local best = nil
    local side = 0
    if p and not r.slides then
        local h = heading_of(r, D.WIDE)
        side = (p.x - r.x) * cos(h) + (p.y - r.y) * sin(h)
    end
    for _, s in ipairs(ways(r)) do
        if r.free[s] >= least_of(r) and (best == nil or side * s < 0) then best = s end
    end
    return best
end

local function set_angle(r, a)
    r.a = a
    local mx, my = shift_of(r, a)
    r.item.x, r.item.y, r.item.h = r.x + mx, r.y + my, G.norm(heading_of(r, a) + r.spin)
end

-- The locks -------------------------------------------------------------------------------------------------------
-- What is kept of a home: four letters for each locked door, made from where its opening is in the home. Another leaf in the same
-- opening stays locked ; an opening that was moved is not.
local LETTERS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_"
function D.code(x, y, z)
    local n = 7
    for c in string.gmatch(string.format("%.2f %.2f %.2f", x + 0, y + 0, z + 0):gsub("%-0%.00", "0.00"), ".") do n = (n * 31 + string.byte(c)) % 16777216 end
    local out = ""
    for _ = 1, 4 do
        local k = n % 64
        out = out .. string.sub(LETTERS, k + 1, k + 1)
        n = (n - k) / 64
    end
    return out
end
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
-- Locks a closed door, or unlocks it, from whichever side he stands: nobody is ever shut in. Returns true, or nil and why.
function D:lock(id, r, on)
    local home = self.homes[id]
    if not self.locks or not home then return nil, "no_lock" end
    if r.a ~= 0 or r.move then return nil, "open" end
    local list = {}
    for _, o in ipairs(home.doors) do
        if o == r and on or o ~= r and o.locked then list[#list + 1] = o.code end
    end
    table.sort(list)
    local text = table.concat(list)
    local ok, kept, why = pcall(self.locks.save, id, text ~= "" and text or nil)
    if not ok or kept ~= true then
        self.log("VCL|DOORS|LOCK|not kept|" .. id .. "|" .. tostring(ok and why or kept))
        return nil, "not_kept"
    end
    r.locked = on or false
    home.locked_text = nil
    read_locks(self, id, home)
    self.log("VCL|DOORS|LOCK|" .. (on and "locked" or "unlocked") .. "|" .. id .. "|" .. r.code .. "|" .. #list)
    return true
end

-- The walls of a home changed: the doors that did not are kept as they stand, the others wait for their turn.
local function build(self, id)
    local old = self.homes[id]
    local home = { rev = old and old.rev or 0, doors = {}, by = {}, todo = {}, walls = {}, seen = self.architect:version(id) }
    self.homes[id] = home
    local frame, room = self.frames(id), self.room(id)
    if not frame then return home end
    local walls = self.architect:walls(id)
    home.frame, home.room, home.plan = frame, room, walls
    local where = string.format("%.2f,%.2f,%.2f,%.3f,%s,%s", frame.x, frame.y, frame.z, frame.heading or 0, tostring(room and room.w), tostring(room and room.d))
    for i, w in ipairs(walls) do
        for k, o in ipairs(w.openings) do
            local d = o.door
            if d then
                local key = string.format("%s %s %s,%s %.2f,%.2f,%.2f,%.2f,%.2f %s %.2f,%.2f %s", d.model, d.hinge, d.swing, k, w.x1, w.y1, w.x2, w.y2, w.z, w.style, o.at, o.width, where)
                local r = old and old.by[key]
                if r then
                    r.own, r.state = i, nil           -- (the walls changed: looked at again)
                    home.by[key] = r
                    home.doors[#home.doors + 1] = r
                else
                    home.todo[#home.todo + 1] = { wall = w, index = k, own = i, key = key }
                end
            end
        end
    end
    if #home.doors + #home.todo > 0 then home.walls = wall_boxes(walls, frame, room) end
    return home
end

-- Places one door that waits.
local function place_one(self, id, home)
    local job = table.remove(home.todo, 1)
    local at, why = D.place(job.wall, job.index, home.room)
    if not at then
        self.log("VCL|DOORS|SKIP|" .. id .. "|" .. tostring(job.wall.openings[job.index].door.model) .. "|" .. tostring(why))
        return
    end
    local x, y, z, h = G.to_world(home.frame, at.x, at.y, at.z, at.h)
    local cx, cy, fz, fh = G.to_world(home.frame, at.cx, at.cy, at.floor, at.along)
    local r = leaf_from({ m = at.m, x = x, y = y, z = z, h = h, turn = at.turn, slides = at.slides, wide = at.wide, least = at.least, skip = at.skip }, job.own)
    r.key, r.door, r.cx, r.cy, r.a, r.shown, r.spin = job.key, at.door, cx, cy, 0, false, at.spin or 0
    r.code = D.code(at.cx, at.cy, at.floor)
    read_locks(self, id, home)
    r.locked = home.locked ~= nil and home.locked[r.code] == true
    r.item = { uid = job.key, model = at.m.model, x = x, y = y, z = z, h = G.norm(h + r.spin), ghost = true }
    -- What closes the wall round it stands as long as the wall does, like a frame.
    r.trim = {}
    for i, t in ipairs(D.trim(job.wall, job.index, home.room, at, home.plan)) do
        local tx, ty, tz, th = G.to_world(home.frame, t.x, t.y, t.z, t.h)
        r.trim[i] = { uid = "trim " .. i .. " " .. job.key, model = t.model, x = tx, y = ty, z = tz, h = th, ghost = true }
        if t.pitch or t.roll then self.tilts[spot(tx, ty, tz)] = { t.pitch or 0, t.roll or 0 } end
    end
    if at.frame then r.frame = { uid = "frame " .. job.key, model = at.frame, x = cx, y = cy, z = fz, h = fh, ghost = true } end
    measure(self, id, r)
    if at.door.open and r.usable and not r.locked then
        local s = choose(r, nil)
        set_angle(r, s * r.free[s])
    end
    home.by[job.key] = r
    home.doors[#home.doors + 1] = r
    home.rev = home.rev + 1
end

-- What the runtime reads, as it reads furniture: the leaves that may be shown, the frames and what closes the walls.
local function items_of(home)
    local out = {}
    for _, r in ipairs(home.doors) do
        if r.frame then out[#out + 1] = r.frame end
        for _, t in ipairs(r.trim) do out[#out + 1] = t end
        if r.shown then out[#out + 1] = r.item end
    end
    return out
end
function D:version(id)
    local home = self.homes[id]
    if not home or home.seen ~= self.architect:version(id) then
        home = build(self, id)
        home.rev = home.rev + 1
    end
    return home.rev
end
function D:list(id)
    self:version(id)
    return items_of(self.homes[id])
end
function D:count(id) return #self:list(id) end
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

local function show(home, r, on)
    if r.shown == on then return end
    r.shown = on
    if not on then r.move, r.solid, r.handle, r.wish, r.out = nil, nil, nil, nil, nil end
    home.rev = home.rev + 1
end

local function harden(self, r, e, on)
    if r.solid == on then return end
    self.world.solid(e.handle, on)
    r.solid = on
end

-- The leaf did not do what it was told: it goes, and does not come back before the script starts again.
local function give_up(self, id, home, r, why)
    r.failed = true
    show(home, r, false)
    self.log("VCL|DOORS|GAVE_UP|" .. id .. "|" .. r.key .. "|" .. tostring(why))
end

local function start(r, target, push)
    r.out = nil
    local time = push and D.PUSH.time or D.TIME * (r.wish and r.wish.auto and D.PUSH.back or 1)
    r.move = { from = r.a, to = target, t = 0, time = max(0.15, r.slides and D.SLIDE.time * abs(target - r.a) or time * abs(target - r.a) / D.WIDE), push = push }
    r.waits = false
end

-- The other doorways of the home, as lines: no gesture nor step takes him through one of them.
local function doorways(self, id, r)
    local out = {}
    for _, o in ipairs(self.homes[id].doors) do
        if o ~= r and level(o, r.z + D.STAND) then
            local c, s, e = cos(o.base), sin(o.base), 0.15
            out[#out + 1] = { o.x - c * e, o.y - s * e, o.x + c * (o.m.w + e), o.y + s * (o.m.w + e) }
        end
    end
    return out
end

-- Moves it to `target` with his hand on it, when he can stand before the handle: the plan of that, or nil.
local function plan_of(self, id, r, target)
    if not self.reach or r.move then return nil end
    local h = heading_of(r, r.a)
    local moves, leaf = 0, nil
    if r.slides then
        -- He stands on the side of the handle where the leaf is, or in the opening once it is open.
        local at = r.a + D.HANDLE.edge
        if r.a < r.m.w / 2 then
            leaf = { x = r.x + cos(h) * (at + 1.03), y = r.y + sin(h) * (at + 1.03), h = h + math.pi, w = 1.1, handle = 1.03 }
        else
            leaf = { x = r.x, y = r.y, h = h, w = r.m.w, handle = at }
        end
    else
        leaf = { x = r.x, y = r.y, h = h, w = r.m.w, handle = r.m.w - D.HANDLE.edge }
        local px, py = self.world.player()
        local side = (px - r.x) * -sin(h) + (py - r.y) * cos(h)
        moves = side * r.turn * (target - r.a) > 0 and -1 or 1
    end
    leaf.ways = doorways(self, id, r)
    local ok, plan, why = pcall(self.reach.plan, self.reach, leaf, moves)
    if ok and plan then return plan end
    self.log("VCL|DOORS|NO_HANDLE|" .. tostring(ok and why or plan))
    return nil
end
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
-- Is one of them in the leaf as it stands? Then it is not made solid.
local function leaned(self, id, r)
    local ok, list = pcall(self.people, id)
    for _, q in ipairs(ok and type(list) == "table" and list or {}) do
        if type(q.x) == "number" and type(q.y) == "number" and touches(r, r.a, { x = q.x, y = q.y, z = q.z or r.z + D.STAND }, D.THEIRS) then return true end
    end
    return false
end

-- The nearest place out of the way of a leaf that comes to him, down or open, one ring a tick: on the side of the door where he stands, not
-- through a wall, the leaf, another doorway, nor into furniture. He walks there by himself ; a key of his ends it.
local RINGS = { 0.3, 0.45, 0.6, 0.8, 1.0, 1.25, 1.5 }
local function step_out(self, id, r, p, to)
    if not r.out then return end
    local ring = RINGS[r.out]
    r.out = ring and r.out + 1 or nil
    if not ring then return self.log("VCL|DOORS|ASIDE|no room") end
    local c, s, h = cos(r.base), sin(r.base), heading_of(r, r.a)
    local mx, my = shift_of(r, r.a)
    local lx, ly = r.x + mx, r.y + my
    local function side(x, y) return (y - r.y) * c - (x - r.x) * s end
    local mine, best, most, others = side(p.x, p.y), nil, -math.huge, doorways(self, id, r)
    for i = 0, 11 do
        local a = i * math.pi / 6
        local x, y = p.x + cos(a) * ring, p.y + sin(a) * ring
        -- In the doorway itself both sides are his.
        if (abs(mine) < 0.3 or side(x, y) * mine > 0) and not catches(r, r.a, to, { x = x, y = y, z = p.z }, D.BODY + D.OUT)
            and gap_to(r, r.a, x, y) > D.BODY and gap_to(r, to, x, y) > D.BODY
            and not Reach.through({ { lx, ly, lx + cos(h) * r.m.w, ly + sin(h) * r.m.w } }, p.x, p.y, x, y) then
            -- Of those as near, the one farthest from the leaf's hinge.
            local v = (x - r.x) ^ 2 + (y - r.y) ^ 2
            if v > most and not Reach.through(others, p.x, p.y, x, y, Reach.OFF) and Reach.room(self.hand.ray, p.x, p.y, p.z, x, y, true) then best, most = { x, y }, v end
        end
    end
    if best then
        r.out = nil
        self.reach:aside(best[1], best[2])
    end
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

-- A door he asked to close: it does as soon as nobody is where the leaf comes down.
local function wish_tick(self, id, r, p, dt)
    local w = r.wish
    if r.a == 0 and not r.move then
        if self.reach and self.reach:active() then return end
        r.wish = nil
        return
    end
    if r.move and r.move.to == 0 or self.reach and self.reach:active() then return end
    w.left, w.age = w.left - dt, w.age + dt
    local ok, furnishes = pcall(self.editing)
    if ok and furnishes == true then return forget(self, id, r, "furnishing") end
    if w.auto then
        -- Pushed open, it comes back when nobody is in its way any more, however long that takes and wherever he went.
        if r.move then return end
        w.clear = caught(self, id, r, r.a, 0, p) and 0 or w.clear + dt
        if w.clear < D.PUSH.rest then return end
        w.clear = 0
        measure(self, id, r)
        if shuts(r) then start(r, 0) end
        return
    end
    if not p or not level(r, p.z) or (p.x - r.cx) ^ 2 + (p.y - r.cy) ^ 2 > D.GONE ^ 2 then return forget(self, id, r, "gone") end
    if w.left <= 0 then
        self.said = { text = "The door stays open", left = D.SAY_FOR, r = r }
        return forget(self, id, r, "late")
    end
    if r.move then return end
    local who = caught(self, id, r, r.a, 0, p)
    if who == "player" then step_out(self, id, r, p, 0) else r.out = nil end
    w.who, w.clear = who or w.who, who and 0 or w.clear + dt
    if w.clear < D.CLEAR then return end
    measure(self, id, r)
    if not shuts(r) then
        self.said = { text = SAY.blocked, left = D.SAY_FOR, r = r }
        return forget(self, id, r, "blocked")
    end
    self.log(string.format("VCL|DOORS|CLOSE|clear|%s|%.1f", id, w.age))
    start(r, 0)
end

-- Pushed, it goes the other way too, where that is free: looked at only then.
local function pushed(r, way)
    if #ways(r) == 1 and way ~= ways(r)[1] and r.beyond ~= r.boxes then
        r.beyond = r.boxes
        r.free[way] = abs(sweep(r, 0, way * D.WIDE, r.boxes))
    end
    return r.free[way]
end

-- Does he walk into it? Then it opens before him, away from him.
local function push_tick(self, id, home, r, p, dt)
    local P, v = D.PUSH, self.walks
    if not p or not v or r.slides or r.locked or r.waits and r.move and r.move.push or r.solid == nil and not r.move then return end
    if r.move and r.move.to ~= 0 or not r.move and r.a ~= 0 or abs(r.a) > P.most or not level(r, p.z) then return end
    if self.clock < (self.led or 0) then return end
    local h = heading_of(r, r.a)
    local c, s = cos(h), sin(h)
    local dx, dy = p.x - r.x, p.y - r.y
    local u, n = dx * c + dy * s, dy * c - dx * s
    local side, far = n >= 0 and 1 or -1, abs(n)
    if far > P.far then return end
    local vu, vn = v.x * c + v.y * s, -(v.y * c - v.x * s) * side           -- along it, and towards it
    local there = nil
    if vn >= P.speed and vn >= P.share * v.speed and far - D.BODY <= max(P.near, vn * P.lead) then
        there = u + vu * max(0, far - D.BODY) / vn
    elseif far <= P.lean and v.speed < P.speed and self.hand and self.hand.moving then
        -- He stands against it and goes on: it does not let him move, only his keys tell.
        local ok, on = pcall(self.hand.moving)
        local ok2, look = pcall(self.facing)
        if ok and on == true and ok2 and type(look) == "number" and -(-sin(look) * -s + cos(look) * c) * side >= cos(P.turn) then there = u end
    end
    if not there or there < 0 or there > r.m.w then return end
    local way = side * r.turn > 0 and -1 or 1
    if pushed(r, way) < least_of(r) then
        -- Said once in the journal: from this side it only opens with the key, towards him.
        if not r.stiff then r.stiff = true self.log(string.format("VCL|DOORS|STIFF|%s|%s|%d degrees free", id, r.m.id, math.deg(r.free[way]))) end
        return
    end
    if hidden(home.walls, p.x, p.y, r.x + c * there, r.y + s * there) then return end
    local ok, no = pcall(self.busy)
    local ok2, furnishes = pcall(self.editing)
    if not ok or no or not ok2 or furnishes == true then return end
    measure(self, id, r)          -- as things stand now
    if pushed(r, way) < least_of(r) then return end
    if r.a == 0 and not r.move then sound(self, "handle", r) end
    r.wish = { auto = true, left = 0, clear = 0, age = 0 }
    start(r, way * r.free[way], true)
    self.log(string.format("VCL|DOORS|PUSH|%s|%.1f m/s|%.2f m", id, v.speed, far))
end

local function animate(self, id, home, r, e, p, dt)
    local m = r.move
    harden(self, r, e, false)
    local t = min(m.time, m.t + dt)
    local k = t / m.time
    local a = m.from + (m.to - m.from) * (m.push and 1 - (1 - k) * (1 - k) or k * k * (3 - 2 * k))          -- pushed, it goes at once
    local who = caught(self, id, r, r.a, a, p)
    if who == "player" and m.push then who = nil end            -- he goes through as it opens: it never holds him
    if who == "people" and m.to ~= 0 and (m.held or 0) >= D.PATIENCE then who = nil end
    if who then
        -- Never against him: an opening leaf waits ; a closing one waits a moment, goes back, and closes later.
        if who == "player" and m.to ~= 0 then
            -- It opens towards him and he has no room to pull it: he makes way, once.
            if not m.held and self.reach and Reach.LEGS and self.hand.walk and not self.reach:active() then r.out = 1 end
            step_out(self, id, r, p, m.to)
        end
        m.held = (m.held or 0) + dt
        if m.to == 0 and abs(r.a) > 1e-6 and m.held >= D.PAUSE then
            local way = r.a > 0 and 1 or -1
            if r.free[way] >= least_of(r) then start(r, way * r.free[way]) end
            if r.wish then r.wish.who, r.wish.clear, r.wish.age = who, 0, 0 end
        end
        r.waits = who
        return
    end
    if r.waits and m.t > 0 then
        -- It starts again as it started, slowly.
        local held = m.held
        start(r, m.to)
        r.move.held = held
        return
    end
    r.waits, m.t = false, t
    set_angle(r, t >= m.time and m.to or a)
    e.x, e.y, e.h = r.item.x, r.item.y, r.item.h          -- the runtime puts it back there if it ever has to
    self.world.place(e.handle, r.item.x, r.item.y, r.z, r.item.h)
    if t >= m.time then
        r.move = nil
        if m.to == 0 then
            r.wish = nil
            sound(self, "close", r)
        end
        if r.slides and self.world.where then
            local x, y = self.world.where(e.handle)
            if type(x) == "number" and (x - r.item.x) ^ 2 + (y - r.item.y) ^ 2 > 0.0025 then return give_up(self, id, home, r, "did not slide") end
        end
        if self.world.heading then
            local h = self.world.heading(e.handle)
            if type(h) == "number" and abs(G.delta(h, r.item.h)) > D.TURNED then give_up(self, id, home, r, "did not turn") end
        end
    end
end

-- A door without room to open is not there: said in the log, and to him when it was there and something he put took it away.
local function left_out(self, id, r)
    if r.usable or r.failed or r.a ~= 0 then r.told = nil return end
    if r.told then return end
    local ok, furnishes = pcall(self.editing)
    if ok and furnishes == true then return end            -- he is not done
    r.told = true
    local most = max(r.free[1], r.free[-1])
    self.log(string.format(r.slides and "VCL|DOORS|LEFT_OUT|%s|%s|opens %.2f m" or "VCL|DOORS|LEFT_OUT|%s|%s|opens %.0f degrees", id, r.door.model, r.slides and most or math.deg(most)))
    if r.stood then pcall(self.tell, "A door was taken out: it has no room to open") end
end

local function door_tick(self, id, home, r, p, dt)
    local away = not p or not level(r, p.z) or math.sqrt((p.x - (r.slides and r.cx or r.x)) ^ 2 + (p.y - (r.slides and r.cy or r.y)) ^ 2) > D.APART
        or not r.stood and gap_to(r, r.a, p.x, p.y) > D.FRESH
    -- An open door stays, even with something put in its arc since: it only cannot be closed.
    local wanted = not r.failed and (r.usable or r.a ~= 0)
    left_out(self, id, r)
    if r.shown and not wanted then show(home, r, false)
    elseif not r.shown and wanted and away then show(home, r, true) end
    if not r.shown then return end
    r.stood = true
    if r.wish then wish_tick(self, id, r, p, dt) end
    local e = leaf_of(self, id, r)
    if not e then
        -- Not there (yet, or any more): it will be made where the movement was going.
        if r.move then set_angle(r, r.move.to) end
        r.move, r.solid, r.handle = nil, nil, nil
        return
    end
    if r.handle ~= e.handle then r.handle, r.solid = e.handle, nil end
    push_tick(self, id, home, r, p, dt)
    if r.move then
        animate(self, id, home, r, e, p, dt)
    else
        -- Made solid only when he is out of it ; and it stays so while he leans on it.
        if r.solid ~= true then harden(self, r, e, p ~= nil and not touches(r, r.a, p) and not leaned(self, id, r)) end
    end
end

-- The door the player can use: the nearest one that stands, what he looks at first, never through a wall. Returns it, its home,
-- and what it costs: metres, plus half the angle he looks away from it (nothing when it is not known).
local function nearest(self, p)
    local best, best_id, bd = nil, nil, math.huge
    local function away(x, y)
        if type(p.h) ~= "number" or (x - p.x) ^ 2 + (y - p.y) ^ 2 < 0.01 then return 0 end
        return abs(G.delta(math.atan2(p.x - x, y - p.y), p.h))
    end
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
                        local off = min(away(r.cx, r.cy), away(ex, ey))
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

-- For the others who have the same key: what the nearest door costs from there, or nil without one.
function D:near(x, y, z, h)
    if self.off then return nil end
    local best, _, cost = nearest(self, { x = x, y = y, z = z, h = h })
    return best and cost or nil
end

-- Is something else nearer than the door?
local function beaten(self, p, cost, pressed)
    if not self.other then return false end
    if pressed or self.clock >= (self.others_at or 0) then
        self.others_at = self.clock + D.OTHERS
        local ok, c = pcall(self.other, p.x, p.y, p.z, p.h)
        self.others = ok and type(c) == "number" and c or nil
    end
    return self.others ~= nil and self.others < cost
end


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
        if speed < D.PUSH.jump then self.walks = { x = vx, y = vy, speed = speed } end
    end
    if dt > 0 then self.was = p and { x = p.x, y = p.y } or nil end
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

return D
