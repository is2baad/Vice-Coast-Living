-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_inner_doors that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local G = require("vcl_geometry")
local Architect = require("vcl_architect")
local Finish = require("vcl_finishes")
local D = require("vcl_inner_doors")
local cos, sin, abs, min, max, floor = math.cos, math.sin, math.abs, math.min, math.max, math.floor
local own = require("vcl_inner_doors")._own
local wall_boxes, heading_of, wide_of, least_of, around, sweep, HERE, leaf_from, F = own.wall_boxes, own.heading_of, own.wide_of, own.least_of, own.around, own.sweep, own.HERE, own.leaf_from, own.F
local ways, read_locks = own.ways, own.read_locks
local Page = {}

-- The doors an opening can be given, the one that leaves the least to close first: { { id, name, gap, over, seen, slides },
-- ... }. Up to the ceiling of a finished room a leaf of full height needs nothing above it ; between site panels, whose room
-- is higher, it leaves a slit no piece closes, which the others do not. One that slides comes last.
function Page.choices(w, index, room)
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
Page.thick = thick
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
Page.sliding = sliding
-- Does a box stand in the strip one that slides goes through, from end to end? The others need no look at any step.
local function crosses(r, dx, dy, b, bc, bs)
    local mid = (r.m.w + r.wide) / 2
    local lx, ly, c, s = mid - 0.01, r.m.half - 0.01, cos(r.base), sin(r.base)
    dx, dy = dx - c * mid, dy - s * mid
    local cc, ss = abs(c * bc + s * bs), abs(s * bc - c * bs)
    return abs(dx * c + dy * s) < lx + b.hx * cc + b.hy * ss and abs(dy * c - dx * s) < ly + b.hx * ss + b.hy * cc
        and abs(dx * bc + dy * bs) < b.hx + lx * cc + ly * ss and abs(dy * bc - dx * bs) < b.hy + lx * ss + ly * cc
end
Page.crosses = crosses
-- The leaf of a model in an opening, hinged on one side (one that slides: on one face) ; nil when it does not fit.
local function hung(walls, own, index, model, hinge, room, swing)
    local w = walls[own]
    local o = w.openings[index]
    local alone = { x1 = w.x1, y1 = w.y1, x2 = w.x2, y2 = w.y2, z = w.z, style = w.style, openings = {} }
    for i, x in ipairs(w.openings) do alone.openings[i] = i == index and { at = o.at, width = o.width, door = { model = model, hinge = hinge, swing = swing } } or x end
    local at = D.place(alone, index, room)
    return at and leaf_from(at, own) or nil
end
function Page.ways(walls, own, index, model, room, boxes)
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
function Page.fitter(o)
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
function Page._room(self, x, y, z)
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
function Page._hold(self, own, index)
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
function Page._begin(self, job)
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
function Page._near(self, leaf, job, polite)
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
function Page._look(self, job)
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
function Page._slide(self, job)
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
function Page._try(self, job, id)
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
function Page.step(self)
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
Page.choose = choose
-- Locks a closed door, or unlocks it, from whichever side he stands: nobody is ever shut in. Returns true, or nil and why.
function Page.lock(self, id, r, on)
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

return require("vcl_memory").page("vcl_inner_doors_more", Page)
