-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_mess that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local G = require("vcl_geometry")
local Mess = require("vcl_mess")
local Page = {}

-- WHERE ---------------------------------------------------------------------------------------------------------
-- Is a point of the floor free of furniture and partitions? items: the furniture, walls: the partitions (local).
local function free(self, f, floor, lx, ly, items, walls)
    local r = Mess.CLEAR
    for _, w in ipairs(walls) do
        local dx, dy = w.x2 - w.x1, w.y2 - w.y1
        local n = dx * dx + dy * dy
        local t = n > 0 and math.max(0, math.min(1, ((lx - w.x1) * dx + (ly - w.y1) * dy) / n)) or 0
        if math.sqrt((w.x1 + dx * t - lx) ^ 2 + (w.y1 + dy * t - ly) ^ 2) < r then return false end
    end
    local x, y = G.to_world(f, lx, ly, 0, 0)
    for _, it in ipairs(items) do
        local d = self.o.def and self.o.def(it.model) or nil
        local a, b = d and d.bb_min or { -0.4, -0.4, 0 }, d and d.bb_max or { 0.4, 0.4, 1 }
        -- A rug, or what hangs higher than a bag, is not in the way.
        if it.z + b[3] > floor + 0.06 and it.z + a[3] < floor + 0.8 then
            local h = it.h or 0
            local c, s, dx, dy = math.cos(h), math.sin(h), x - it.x, y - it.y
            local ix, iy = dx * c + dy * s, dy * c - dx * s
            local ox, oy = ix - math.max(a[1], math.min(b[1], ix)), iy - math.max(a[2], math.min(b[2], iy))
            if math.sqrt(ox * ox + oy * oy) < r then return false end
        end
    end
    return true
end
-- Along the side walls first, away from the entrance: its key is the same as the one of the work.
function Page._lay(self, id, kind)
    local pile, f, h = Mess.PILES[kind], self.o.frame(id), self.o.home(id)
    if not pile or not f or not h then return nil end
    local items, walls = self.o.items(id) or {}, self.o.walls(id) or {}
    local hw, d, off = h.w / 2, h.d, 0.6
    local best
    for _, s in ipairs({
        { hw - off, d * 0.4, 0, 1, -1, 0 }, { -hw + off, d * 0.4, 0, 1, 1, 0 }, { hw - off, d * 0.7, 0, 1, -1, 0 }, { -hw + off, d * 0.7, 0, 1, 1, 0 },
        { hw - 1.3, d - off, 1, 0, 0, -1 }, { -hw + 1.3, d - off, 1, 0, 0, -1 }, { hw - 1.3, off, 1, 0, 0, 1 }, { -hw + 1.3, off, 1, 0, 0, 1 },
    }) do
        local out = {}
        for _, p in ipairs(pile) do
            local lx, ly = s[1] + s[3] * p[2] + s[5] * p[3], s[2] + s[4] * p[2] + s[6] * p[3]
            if free(self, f, f.z, lx, ly, items, walls) then
                local x, y, z, wh = G.to_world(f, lx, ly, p[4], math.rad(p[5]))
                out[#out + 1] = { model = p[1], x = x, y = y, z = z, h = wh, tries = 0 }
            end
        end
        if #out > (best and #best or 0) then best = out end
        if #out == #pile then break end
    end
    return best
end
-- Where the work on this incident is done: { x, y, z }, or nil when nothing lies there.
function Page.at(self, id, kind)
    local pile = self.pile
    local list = pile and pile.id == id and pile.kind == kind and pile.list or self:_lay(id, kind)
    local p = list and list[1]
    return p and { x = p.x, y = p.y, z = p.z } or nil
end
-- THE OBJECTS ---------------------------------------------------------------------------------------------------
function Page._find(self, p)
    local props, claims = self.o.props, self.o.claims
    local e = props.find(p.model, p.x, p.y, p.z, Mess.FIND)
    if e and claims and claims:theirs(e, self.owner, p.model, props.where, p.x, p.y, p.z) then return nil end
    return e
end
function Page._remove(self, e)
    local props, claims = self.o.props, self.o.claims
    if props.exists(e) then props.delete(e) end
    if props.exists(e) then return false end
    if claims then claims:free(e, self.owner) end
    return true
end
function Page.clear(self)
    local pile = self.pile
    self.pile = nil
    if not pile then return end
    for _, p in ipairs(pile.list) do
        if p.e or p.asked then
            p.till = Mess.LATE
            self.late[#self.late + 1] = p
        end
    end
    self:_sweep(0)
    self.log("VCL|MESS|GONE|" .. pile.id .. "|" .. pile.kind)
end
-- What is no longer wanted: taken away, also when it only comes now.
function Page._sweep(self, dt)
    for i = #self.late, 1, -1 do
        local p = self.late[i]
        p.till = p.till - dt
        p.e = p.e or self:_find(p)
        if p.e and self:_remove(p.e) or p.till <= 0 then
            if self.o.claims then self.o.claims:done(p) end
            table.remove(self.late, i)
        end
    end
end
function Page._put(self, p, dt)
    local props, claims = self.o.props, self.o.claims
    if p.e then
        if props.exists(p.e) then return end
        if claims then claims:free(p.e, self.owner) end
        p.e, p.asked = nil, nil
    end
    if p.given_up then return end
    -- Also one that a script stopped in the middle left there.
    local e = self:_find(p)
    if e then
        p.e, p.asked = e, nil
        if claims then
            claims:done(p)
            claims:take(e, self.owner)
        end
        if props.solid then props.solid(e, false) end
        props.freeze(e, true)
        props.place(e, p.x, p.y, p.z, p.h)
        return
    end
    if p.asked then
        p.asked = p.asked - dt
        if p.asked > 0 then return end
        p.asked = nil
    end
    if p.tries >= Mess.TRIES or not props.valid(p.model) then
        p.given_up = true
        if claims then claims:done(p) end
        self.log("VCL|MESS|MISSING|" .. p.model)
        return
    end
    p.tries = p.tries + 1
    if props.request(p.model, p.x, p.y, p.z) then
        p.asked = Mess.WAIT
        if claims then claims:ask(p, self.owner, p.model, p.x, p.y, p.z) end
    end
end

return require("vcl_memory").page("vcl_mess_more", Page)
