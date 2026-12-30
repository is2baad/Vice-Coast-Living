-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_inner_doors for where he is (a home, a door): in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local More = require("vcl_memory").spare("vcl_inner_doors_more")
local G = require("vcl_geometry")
local Architect = require("vcl_architect")
local Finish = require("vcl_finishes")
local Reach = require("vcl_reach")
local D = require("vcl_inner_doors")
local cos, sin, abs, min, max = math.cos, math.sin, math.abs, math.min, math.max
local own = require("vcl_inner_doors")._near
local wall_boxes, heading_of, wide_of, least_of, around, sweep, shuts, leaf_from, level = own.wall_boxes, own.heading_of, own.wide_of, own.least_of, own.around, own.sweep, own.shuts, own.leaf_from, own.level
local catches, spot, ways, choose, read_locks, leaf_of, start, sound, SAY = own.catches, own.spot, own.ways, own.choose, own.read_locks, own.leaf_of, own.start, own.sound, own.SAY
local caught, forget, nearest = own.caught, own.forget, own.nearest
local Page = {}

local function sliding(...) return More.sliding(...) end
-- Where a door stands, in the property's frame: the hinge, the heading of the closed leaf, and `turn`: +1 when opening
-- "in" is turning left. nil and a code: "no_door", "unknown", "too_large".
function Page.place(w, index, room)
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
function Page.trim(w, index, room, at, walls)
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
-- Furniture items ({ model, x, y, z, h, ghost }, world) -> the boxes of those around x, y, for opts.furniture.
-- def(model) -> { bb_min, bb_max } or nil.
function Page.boxes(items, def, x, y)
    local out = {}
    for _, it in ipairs(items or {}) do
        local d = not it.ghost and abs(it.x - x) < D.LARGEST and abs(it.y - y) < D.LARGEST and def(it.model) or nil
        if d and d.bb_min and d.bb_max then out[#out + 1] = G.footprint(d.bb_min, d.bb_max, it.x, it.y, it.z, it.h or 0) end
    end
    return out
end
local function shift_of(r, a)
    if not r.slides then return 0, 0 end
    return cos(r.base) * a, sin(r.base) * a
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
Page.meets = meets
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
Page.rested = rested
-- The player's distance from the leaf at an angle, on the ground.
local function gap_to(r, a, px, py)
    local h = heading_of(r, a)
    local dx, dy = cos(h), sin(h)
    local mx, my = shift_of(r, a)
    px, py = px - mx, py - my
    local t = max(0, min(r.m.w, (px - r.x) * dx + (py - r.y) * dy))
    return math.sqrt((px - r.x - dx * t) ^ 2 + (py - r.y - dy * t) ^ 2)
end
Page.gap_to = gap_to
-- Is he in the leaf, as it stands?
local function touches(r, a, p, body) return p ~= nil and level(r, p.z) and gap_to(r, a, p.x, p.y) < (body or D.BODY) end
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
Page.hidden = hidden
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
Page.measure = measure
local function set_angle(r, a)
    r.a = a
    local mx, my = shift_of(r, a)
    r.item.x, r.item.y, r.item.h = r.x + mx, r.y + my, G.norm(heading_of(r, a) + r.spin)
end
-- The locks -------------------------------------------------------------------------------------------------------
-- What is kept of a home: four letters for each locked door, made from where its opening is in the home. Another leaf in the same
-- opening stays locked ; an opening that was moved is not.
local LETTERS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_"
function Page.code(x, y, z)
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
Page.place_one = place_one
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
function Page.version(self, id)
    local home = self.homes[id]
    if not home or home.seen ~= self.architect:version(id) then
        home = build(self, id)
        home.rev = home.rev + 1
    end
    return home.rev
end
function Page.list(self, id)
    self:version(id)
    return items_of(self.homes[id])
end
function Page.count(self, id) return #self:list(id) end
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
Page.doorways = doorways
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
Page.plan_of = plan_of
-- Is one of them in the leaf as it stands? Then it is not made solid.
local function leaned(self, id, r)
    local ok, list = pcall(self.people, id)
    for _, q in ipairs(ok and type(list) == "table" and list or {}) do
        if type(q.x) == "number" and type(q.y) == "number" and touches(r, r.a, { x = q.x, y = q.y, z = q.z or r.z + D.STAND }, D.THEIRS) then return true end
    end
    return false
end
Page.leaned = leaned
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
Page.push_tick = push_tick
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
Page.left_out = left_out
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
Page.door_tick = door_tick
-- The door the player can use: the nearest one that stands, what he looks at first, never through a wall. Returns it, its home,
-- and what it costs: metres, plus half the angle he looks away from it (nothing when it is not known).
local function away(p, x, y)
    if type(p.h) ~= "number" or (x - p.x) ^ 2 + (y - p.y) ^ 2 < 0.01 then return 0 end
    return abs(G.delta(math.atan2(p.x - x, y - p.y), p.h))
end
Page.away = away
-- For the others who have the same key: what the nearest door costs from there, or nil without one.
function Page.near(self, x, y, z, h)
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
Page.beaten = beaten

return require("vcl_memory").page("vcl_inner_doors_near", Page)
