-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_living that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local G = require("vcl_geometry")
local Lights = require("vcl_lights")
local L = require("vcl_living")
local floor, abs, max, min = math.floor, math.abs, math.max, math.min
local own = require("vcl_living")._own
local flat, seat_of, world, lamp_room = own.flat, own.seat_of, own.world, own.lamp_room
local Page = {}

-- The default of a class, from the box of the model: { q, z, flats }, or nil when nobody can sit there.
local HEIGHT = { chair = 0.45, armchair = 0.44, sofa = 0.44, office = 0.45, bench = 0.45, bed = 0.60 }
function Page.default(class, lo, hi)
    local w, d, top = hi[1] - lo[1], hi[2] - lo[2], hi[3]
    if class == "bed" then
        -- The head is at the end next to the origin (seen on every bed of the game that is not centred).
        local q, a, b, c, e = 0, lo[1], hi[1], lo[2], hi[2]
        if w > d * 1.1 then
            q = abs(lo[1]) < abs(hi[1]) - 0.5 and 1 or 3
            if q == 1 then a, b, c, e = lo[2], hi[2], -hi[1], -lo[1] else a, b, c, e = -hi[2], -lo[2], lo[1], hi[1] end
        elseif abs(lo[2]) < abs(hi[2]) - 0.5 then
            q, a, b, c, e = 2, -hi[1], -lo[1], -hi[2], -lo[2]
        end
        if b - a < 0.7 or e - c < 1.6 or top < 0.15 or top > 2.5 then return nil end
        return { q = q, z = min(top, HEIGHT.bed), flats = { { a + 0.05, b - 0.05, c + 0.05, e - 0.05 } } }
    end
    if w < 0.25 or d < 0.25 or top < 0.3 then return nil end
    if class == "stool" then
        -- A bar stool with a back is taller than its seat; the others are sat on their top.
        local z = top > 0.85 and 0.75 or top
        return { q = 0, z = z, flats = { { lo[1], hi[1], lo[2], hi[2] } } }
    end
    local side = (class == "sofa" and 0.18) or (class == "armchair" and w > 0.75 and 0.12) or 0.02
    local back = (class == "sofa" and 0.28) or (class == "armchair" and 0.25) or (class == "bench" and 0) or 0.1
    if d - back < 0.3 then back = max(0, d - 0.3) end
    if class == "bench" and d > w * 1.3 then       -- a bench along Y: sat on from its +X side
        return { q = 1, z = min(top, HEIGHT.bench), flats = { { lo[2], hi[2], -hi[1], -lo[1] } } }
    end
    return { q = 0, z = min(top, HEIGHT[class]), flats = { { lo[1] + side, hi[1] - side, lo[2], hi[2] - back } } }
end
-- The chairs of somebody else (vcl_people): _draw(job) and _slide() for him. where() -> his x, y, z, or nil once he is gone.
function Page.keeper(where, ray, def, log)
    return setmetatable({ port = { where = where, ray = ray }, o = { def = def }, log = log, clock = 0, said = {}, chairs = {}, loose = {} }, { __index = L })
end
function Page._say(self, key, line)
    if self.said[key] == line then return end
    self.said[key] = line
    pcall(self.log, "VCL|LIVING|" .. line)
end
function Page._use(self, best)
    self.quiet_until, self.scan_at = self.clock + 0.3, 0
    if best.kind == "lamp" then
        local on, colour, strong = Lights.read(best.piece.flags)
        local ok, code = self.o.lamp(best.piece, Lights.write(best.piece.flags, not on, colour, strong))
        return self.log("VCL|LIVING|LAMP|" .. best.piece.id .. "|" .. best.piece.model .. "|"
            .. (ok and (on and "off" or "on") or "refused " .. tostring(code)))
    end
    if best.kind == "switch" then return self.o.toggle(best.switch) end
    if not self.port.well() then return end
    self:start(best.piece, best.point)
end
-- Starts a pose. One at a time: refused while another is in progress.
function Page.start(self, piece, point)
    if self.job or self.owing then return false, "busy" end
    local x, y, z, h, who = self.port.where()
    if not x then return false, "no_player" end
    local list, key = L.ways(point)
    if not list then return false, "no_way" end
    local wx, wy = world(piece, point.x, point.y)
    local order, first = {}, self.choice[key]
    if first then order[1] = first end
    for i = 1, #list do if i ~= first then order[#order + 1] = i end end
    self.job = { piece = { id = piece.id, uid = piece.uid, model = piece.model, x = piece.x, y = piece.y, z = piece.z, h = piece.h },
        point = point, key = key, ways = list, order = order, n = 0, x = wx, y = wy, floor = piece.z,
        h = G.norm(piece.h + point.h), from = { x, y, z, h or 0 }, who = who, t0 = self.clock }
    local more = L.VARY and self.choice[key] and L.VARIED[key]
    if more and #more > 0 then
        local k = (self.sat[key] or 0) % (#more + 1)
        local name = more[k]
        if name and not self.dull[name] then self.job.extra = { scenario = name, how = "at", base = "seat", lift = 0, turn = 0, extra = true } end
    end
    self:_state("entering")
    self:_hint(nil)
    self.job.prop = piece.prop
    if point.kind == "sit" and piece.prop and (L.LOOSE[point.class] or self.loose[piece.model]) then
        self:_draw(self.job)
    else
        self:_next()
    end
    return true
end
-- How far ahead of a point the nearest of these boxes begins, looking along h: metres (negative when the point is under it),
-- or nil. boxes: G.footprint. Looked at across the width of a body.
function Page.edge(boxes, x, y, h, floor_z)
    local best = nil
    local c, s = math.cos(h), math.sin(h)
    for _, b in ipairs(boxes) do
        if b.zmax - floor_z >= L.TABLE[1] and b.zmin - floor_z <= L.TABLE[2] then
            for side = -0.2, 0.21, 0.2 do
                -- From 0.6 m behind to 1 m ahead, in the axes of the box.
                local ox, oy = x + side * c + 0.6 * s, y + side * s - 0.6 * c
                local lx, ly, _, turned = G.to_local({ x = b.x, y = b.y, z = 0, heading = b.heading }, ox, oy, 0, h)
                local dx, dy = -math.sin(turned), math.cos(turned)
                local near, far = 0, 1.6
                for _, a in ipairs({ { lx, dx, b.hx }, { ly, dy, b.hy } }) do
                    if abs(a[2]) < 1e-6 then
                        if abs(a[1]) > a[3] then far = -1 end
                    else
                        local t1, t2 = (-a[3] - a[1]) / a[2], (a[3] - a[1]) / a[2]
                        near, far = max(near, min(t1, t2)), min(far, max(t1, t2))
                    end
                end
                -- What already stands round his back is not a table he sits at.
                if near <= far and near > 0.01 and (not best or near - 0.6 < best) then best = near - 0.6 end
            end
        end
    end
    return best
end
-- Takes the chair of this job: no collision, and far enough from the table. The pose is asked once that is done.
function Page._draw(self, job)
    local p, prop = job.piece, job.prop
    local rec = nil
    for _, c in ipairs(self.chairs) do if c.id == p.id and c.uid == p.uid then rec = c end end
    if not rec then
        rec = { id = p.id, uid = p.uid, model = p.model, x = p.x, y = p.y, z = p.z, h = p.h, off = 0, prop = prop, solid = true }
        self.chairs[#self.chairs + 1] = rec
    end
    job.sx, job.sy = job.sx or job.x, job.sy or job.y
    local bx, by = math.sin(job.h), -math.cos(job.h)        -- behind him
    local edge = L.edge(prop.boxes(p.id, p.uid) or {}, job.sx, job.sy, job.h, job.floor)
    local pull = edge and max(0, min(L.PULL, L.KNEES - edge)) or 0
    if pull < 0.03 then pull = 0 end
    local def = self.o.def(p.model)
    if pull > 0 and def and self.port.ray then
        -- Not into what stands behind it.
        local back = 0
        for _, a in ipairs({ def.bb_min[1], def.bb_max[1] }) do
            for _, b in ipairs({ def.bb_min[2], def.bb_max[2] }) do
                local wx, wy = world(p, a, b)
                back = max(back, (wx - job.sx) * bx + (wy - job.sy) * by)
            end
        end
        local x, y = job.sx + bx * (back + 0.02), job.sy + by * (back + 0.02)
        for _, up in ipairs({ 0.25, 0.8 }) do
            local hx, hy = self.port.ray(x, y, job.floor + up, x + bx * (pull + 0.05), y + by * (pull + 0.05), job.floor + up)
            if hx then pull = max(0, min(pull, flat(x, y, hx, hy) - 0.03)) end
        end
    end
    rec.dx, rec.dy, rec.from, rec.to, rec.t0, rec.want = bx, by, rec.off, pull, self.clock, "out"
    job.x, job.y = job.sx + bx * pull, job.sy + by * pull
    job.chair, job.wait, job.drawn = rec, true, self.clock
    self.log(string.format("VCL|LIVING|CHAIR|%s|drawn=%.2f|edge=%s", p.model, pull, edge and string.format("%.2f", edge) or "none"))
end
-- Is he out of the way of this chair, where it stands and where it goes?
function Page._clear(self, c)
    local x, y, z = self.port.where()
    if not x or abs(z - c.z - L.STAND) > 1.5 then return true end
    local def = self.o.def(c.model)
    if not def then return flat(x, y, c.x, c.y) > 1 end
    for _, off in ipairs({ 0, c.off }) do
        local lx, ly = G.to_local({ x = c.x + c.dx * off, y = c.y + c.dy * off, z = 0, heading = c.h }, x, y, 0, 0)
        if lx > def.bb_min[1] - L.CLEAR and lx < def.bb_max[1] + L.CLEAR and ly > def.bb_min[2] - L.CLEAR and ly < def.bb_max[2] + L.CLEAR then
            return false
        end
    end
    return true
end
-- One tick of one chair. True when it stands at its place again and stops people: nothing left to do.
function Page._slide_one(self, c, now)
    local at = c.prop.at(c.id, c.uid)
    if not at or at.model ~= c.model then return true end       -- gone with its home, sold, changed
    if G.distance(at.x, at.y, at.z, c.x, c.y, c.z) > 0.002 or abs(G.delta(at.h, c.h)) > 0.002 then
        -- Moved by the player meanwhile: whoever moved it has placed it.
        c.x, c.y, c.z, c.h, c.off, c.from, c.to = at.x, at.y, at.z, at.h, 0, 0, 0
    end
    if c.want == "out" and not now then
        if c.solid then
            c.prop.solid(c.id, c.uid, false)
            c.solid = false
        end
    elseif not now then
        if c.off ~= 0 and self.o.busy and self.o.busy() then
            -- The edit mode shows things where they are saved.
            c.prop.place(c.id, c.uid, c.x, c.y, c.z, c.h)
            c.off, c.from, c.to = 0, 0, 0
        end
        if c.want == "wait" then
            if not self:_clear(c) then return false end
            c.want, c.from, c.to, c.t0 = "back", c.off, 0, self.clock
        end
    end
    if now then c.from, c.to = 0, 0 end
    local k = now and 1 or min(1, (self.clock - c.t0) / L.SLIDE)
    local off = c.from + (c.to - c.from) * k * k * (3 - 2 * k)
    if off ~= c.off or now then
        c.prop.place(c.id, c.uid, c.x + c.dx * off, c.y + c.dy * off, c.z, c.h)
        c.off = off
    end
    if not now and (c.want == "out" or k < 1) then return false end
    c.prop.solid(c.id, c.uid, true)
    c.solid = true
    return true
end
-- now: at once, wherever he is (the script stops).
function Page._slide(self, now)
    for i = #self.chairs, 1, -1 do
        local c = self.chairs[i]
        if now or self.clock >= (c.again or 0) then
            local ok, done = pcall(self._slide_one, self, c, now)
            if ok and done then
                table.remove(self.chairs, i)
                pcall(self.log, "VCL|LIVING|CHAIR|" .. tostring(c.model) .. "|back")
            elseif not ok then
                c.again = self.clock + L.OWED
                self:_say("chair", "CHAIR|error|" .. tostring(done))
            end
        end
    end
end
-- The next way the game may accept; false when there is none left.
function Page._next(self)
    local job = self.job
    local way, port = job.extra, self.port
    job.extra = nil
    if not way then
        job.n = job.n + 1
        way = job.ways[job.order[job.n]]
    end
    if not way then return false end
    if job.way then port.stop(true) end
    job.way, job.tried, job.posed = way, self.clock, nil
    local z = job.floor + (way.base == "seat" and job.point.z or 0) + way.lift
    job.z = z
    if way.how == "place" then
        -- Marked before the calls: if one of them fails half way, both are given back.
        job.held, job.ghost = true, true
        port.collide(false)
        port.hold(true)
        port.move(job.x, job.y, z + L.STAND, G.norm(job.h + way.turn))
    end
    job.asked = port.start(way, job.x, job.y, z, G.norm(job.h + way.turn)) ~= false
    return true
end
-- Has the furniture gone, moved or turned? A word, or nil.
function Page._refuse(self, why)
    local key = self.job.key
    -- On his feet although the game took the pose: something is in the way of THIS seat (seen in game with a coffee
    -- table where the feet go), the others stay offered. Otherwise the game does not know the pose: the whole kind.
    if why == "standing" then
        self.refused[seat_of(self.job.piece, self.job.point)] = self.clock + L.REFUSED
        self.notice = self.clock + L.NOTICE
    else
        self.refused[key] = self.clock + L.REFUSED
    end
    self.choice[key] = nil
    self.log("VCL|LIVING|NO_WAY|" .. key .. "|" .. why)
    return self:release(why)
end
-- Giving the player back ----------------------------------------------------------------------------------------------
-- Is this a place to stand: a floor at the right height, nothing across a body, nothing between the seat and it.
function Page._free(self, x, y, base, sx, sy)
    local ray = self.port.ray
    local _, _, z = ray(x, y, base + 1.2, x, y, base - 0.6)
    if not z or abs(z - base) > 0.3 then return nil end
    if ray(sx, sy, base + 1.35, x, y, base + 1.35) then return nil end
    for _, up in ipairs({ 0.4, 1.0 }) do
        if ray(x - 0.27, y, base + up, x + 0.27, y, base + up) then return nil end
        if ray(x, y - 0.27, base + up, x, y + 0.27, base + up) then return nil end
    end
    return z
end
-- Where the player gets up: beside the furniture when there is room, else where he stood before (he was there).
function Page._spot(self, job)
    if self.port.ray then
        for _, s in ipairs(job.point.exits) do
            local x, y = world(job.piece, s[1], s[2])
            local z = self:_free(x, y, job.floor, job.x, job.y)
            if z then return { x, y, z + L.STAND, job.h } end
        end
    end
    return job.from
end
-- Does he have to be put somewhere? Not when he already stands clear of the furniture, nor when something else took
-- him over (a car, a fall, another place).
function Page._must_place(self, job, why)
    if why == "unwell" or why == "no_player" or why == "other" then return false end
    local x, y, z = self.port.where()
    if not x then return false end
    if flat(x, y, job.x, job.y) > L.AWAY + 0.9 then return false end
    if job.held or job.ghost then return true end
    if abs(z - job.floor - L.STAND) > 0.3 then return true end
    if job.chair then return false end          -- it stops nobody: it waits until he has walked off
    local def = self.o.def(job.piece.model)
    if not def then return true end
    local lx, ly = G.to_local({ x = job.piece.x, y = job.piece.y, z = 0, heading = job.piece.h }, x, y, 0, 0)
    return lx > def.bb_min[1] - 0.2 and lx < def.bb_max[1] + 0.2 and ly > def.bb_min[2] - 0.2 and ly < def.bb_max[2] + 0.2
end
function Page.pack_dark(list)
    if #list == 0 then return nil end
    local out = { "1" }
    for i, p in ipairs(list) do
        if i > 24 then break end
        out[#out + 1] = string.format("%d,%d", floor(p[1] * 10 + 0.5), floor(p[2] * 10 + 0.5))
            .. ((p[3] or 0) > 0 and "," .. floor(p[3] * 10 + 0.5) or "")
    end
    return table.concat(out, " ")
end
function Page.dark(self, id, x, y) return self:level(id, x, y) == 0 end
function Page.toggle(self, id, room) return self:_set(id, room, function(now) if now == nil then return 0 end return nil end) end
-- One press of a switch: full, dimmed, off, full again.
function Page.press(self, id, room)
    return self:_set(id, room, function(now) if now == nil then return L.DIM elseif now > 0 then return 0 end return nil end)
end
function Page._set(self, id, room, next_level)
    local s = self:_home(id)
    if not s or s.todo and s.todo.rooms then return nil end         -- the dark rooms are not known yet: not to be lost
    s.rooms[room] = next_level(s.rooms[room])
    s.dark, s.n, s.save_at = {}, s.n + 1, self.clock + L.LIGHT_SAVE
    local seen = {}
    for _, p in ipairs(s.lamps) do
        local r = lamp_room(s, p)
        if s.rooms[r] and not seen[r] then
            seen[r] = true
            s.dark[#s.dark + 1] = { p[1], p[2], s.rooms[r] }
        end
    end
    self.log(string.format("VCL|LIVING|ROOM|%s|%s|%s|dark=%d", id, tostring(room), s.rooms[room] and (s.rooms[room] > 0 and "dim" or "off") or "on", #s.dark))
    if self.o.changed then self.o.changed(id) end
    return not s.rooms[room]
end
function Page._write(self, id, s)
    s.save_at = nil
    local ok, kept = pcall(self.o.save, id, L.pack_dark(s.dark))
    if ok and kept ~= false then
        s.refused = nil
        return
    end
    -- The save was busy (a purchase, a sale): asked again, said once.
    s.save_at = self.clock + L.LIGHT_SAVE
    if not s.refused then self.log("VCL|LIVING|ROOM|NOT_SAVED|" .. id) end
    s.refused = true
end

return require("vcl_memory").page("vcl_living_more", Page)
