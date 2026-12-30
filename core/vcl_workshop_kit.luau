-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL workshop kit: where the equipment of a garage stands. In a parking the plan has its zones and its pieces ; here only their places are
-- told (the field `kit` of the parking: { repair = { x, y, z }, ... }). In a driveway this file puts at most three pieces of the game, in a
-- free strip of 2.4 x 1.0 m beside a place, and only for what was bought. No free strip: no piece, and the works are offered at the car.
-- The pieces block nothing and nobody (no collision), and go when he leaves and when the script stops.
-- No game call here: the objects go through o.props (Ports.props). Common subset of Luau and Lua 5.1.

local K = {}
K.__index = K

K.EVERY, K.WAIT, K.LATE, K.TRIES, K.FIND = 0.5, 5, 30, 2, 0.35      -- seconds: between two looks, for a piece to come, for one no longer wanted ; tries ; metres
K.NEAR, K.FAR = 40, 55      -- metres from the garage: the pieces are put, are taken away
K.REACH = 2                 -- metres: he is at one of them
-- What stands for each equipment: the model, how far along the strip.
K.PIECES = { { "repair", "prop_am_toolbox_04a", -0.75 }, { "paint", "prop_am_compressor_03a", 0.1 }, { "custom", "prop_am_lowrider_tyre_new_01b", 0.8 } }
K.LONG, K.DEEP = 1.2, 0.5   -- halves of the strip
K.OUT = { 1.95, 2.3 }       -- metres from the middle of a place to the middle of its strip
K.FLAT = 0.2                -- metres the floor of the strip may differ from the one of the place

-- o: parking() -> vcl_parking or nil, at = vcl_parking_plan.at (optional): the zones of a level that stands ; garage ; props (Ports.props()) ; ray(ax, ay, az, bx, by, bz) -> x, y, z ; claims (optional) ; log
function K.new(o) return setmetatable({ o = o, log = o.log or function() end, set = nil, late = {}, since = 0, owner = {}, none = {}, zones = {}, hand = {}, corner = {} }, K) end

local function away(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end

local function place(g, id) if type(g.place) == "function" then return g:place(id) end return g.list[id] end
-- The places of the equipment as the parking tells them, or as its plan has them ; nil: a driveway.
function K:_told(p)
    if not p then return nil end
    local kit = p.kit or type(p.raw) == "table" and p.raw.kit or nil
    if kit or not p.park or not self.o.parking or not self.o.at then return kit end
    local all = self.o.parking()
    for _, pk in ipairs(all and all.list or {}) do
        if pk.id == p.id and pk.plan and pk.frame then
            local had = self.zones[pk.id]
            if had and had.pk == pk and had.plan == pk.plan then return had.kit end
            kit = {}
            for _, k in ipairs(K.PIECES) do
                local q = pk.plan.kit and pk.plan.kit[k[1]]
                if q then
                    local x, y, z = self.o.at(pk.plan, pk.frame, q)
                    kit[k[1]] = { x = x, y = y, z = z }
                end
            end
            self.zones[pk.id] = { pk = pk, plan = pk.plan, kit = kit }
            return kit
        end
    end
    return nil
end
local function kit_of(g) return (g.repair and "r" or "") .. (g.paint and "p" or "") .. (g.custom and "c" or "") end

-- With a workshop bay: what dresses its corner answers too, the tools for the repairs, the compressor for the paint, the tyres for the rims.
-- Of a parking whose level stands ; {}: nothing of it there.
function K:_corner(p, own)
    if not own.workshop or not p.park or not self.o.corners or not self.o.parking then return {} end
    local g, all = self.o.garage, self.o.parking()
    local bay = g._shop and g:_shop(p)
    for _, pk in ipairs(bay and all and all.list or {}) do
        if pk.id == p.id and pk.plan and pk.frame then
            local c = self.corner[pk.id]
            if c and c.pk == pk and c.plan == pk.plan and c.bay == bay and c.less == pk.less then return c.kit end
            c = { pk = pk, plan = pk.plan, bay = bay, less = pk.less, kit = {} }
            for _, one in ipairs(pk.plan.bare == nil and self.o.corners(pk.plan) or {}) do
                for _, u in ipairs(one.n == bay and one.units or {}) do
                    if u.does and not (pk.less and pk.less[u.does]) then
                        local x, y, z = self.o.at(pk.plan, pk.frame, u)
                        c.kit[u.does] = { x = x, y = y, z = z }
                    end
                end
            end
            self.corner[pk.id] = c
            return c.kit
        end
    end
    return {}
end

-- The equipment he put himself in the plan (VCL Studio): { { what, x, y, z }, ... } ; {}: none, or that level does not stand.
function K:_put_by_him(p)
    local all = p and p.park and self.o.answers and self.o.parking and self.o.parking() or nil
    for _, pk in ipairs(all and all.list or {}) do
        if pk.id == p.id and pk.plan and pk.frame then
            local c = self.hand[pk.id]           -- (one for each garage: the plans are let go when nobody asks)
            if not c or c.pk ~= pk or c.plan ~= pk.plan then c = { pk = pk, plan = pk.plan, list = self.o.answers(pk.plan, pk.frame) } self.hand[pk.id] = c end
            return c.list
        end
    end
    return {}
end

-- What he stands at: { { place, what, x, y, z }, ... }.
function K:near(mx, my, mz)
    local out, g = {}, self.o.garage
    for id, own in pairs(g.d and g.d.garages or {}) do
        local p, seen = place(g, id), {}
        -- (only at what stands there: a zone of the plan is empty until its equipment is bought)
        local function look(what, at)
            if type(at) == "table" and type(at.x) == "number" and type(at.z) == "number" and not seen[what] and away(at.x, at.y, mx, my) < K.REACH
                and math.abs(at.z + 1 - mz) < 2.5 then
                seen[what] = true
                out[#out + 1] = { place = id, what = what, x = at.x, y = at.y, z = at.z + 0.6 }
            end
        end
        for what, at in pairs(self:_told(p) or {}) do if own[what] then look(what, at) end end
        for what, at in pairs(p and self:_corner(p, own) or {}) do look(what, at) end
        for _, q in ipairs(self:_put_by_him(p)) do if own[q.what] or q.what == "wash" and g.geared and g:geared(id, "wash") then look(q.what, q) end end
    end
    for _, q in ipairs(self.set and self.set.list or {}) do
        if q.e and away(q.x, q.y, mx, my) < K.REACH then out[#out + 1] = { place = self.set.id, what = q.what, x = q.x, y = q.y, z = q.z + 0.6 } end
    end
    table.sort(out, function(a, b) return a.place .. a.what < b.place .. b.what end)
    return out
end

function K:tick(dt)
    if self.help then self:_put(self.help, dt or 0) end
    self.since = self.since + (dt or 0)
    if self.since < K.EVERY then return end
    dt, self.since = self.since, 0
    if #self.late > 0 then self:_sweep(dt) end
    local g = self.o.garage
    local mx, my = g.port.me()
    if not mx or not g:ready() or g.broken then return end
    local set = self.set
    if set then
        local own, p = g.d.garages[set.id], place(g, set.id)
        if not own or not p or kit_of(own) ~= set.kit or away(mx, my, set.at.x, set.at.y) > K.FAR then return self:clear() end
        for _, q in ipairs(set.list) do self:_put(q, dt) end
        return
    end
    if #self.late > 0 then return end
    for id, own in pairs(g.d.garages) do
        local p, kit = place(g, id), kit_of(own)
        local s = p and p.spots[1]
        if s and kit ~= "" and not p.park and not self:_told(p) and not string.find(id, "^pk_") and away(mx, my, s.x, s.y) < K.NEAR and (self.none[id] or 0) < 3 then
            local at = self:_strip(p)
            if not at then
                -- Looked at again twice, some seconds apart: the ground may not be there yet, or a car stood on it.
                self.none[id] = (self.none[id] or 0) + 1
                self.since = -10
                self.log("VCL|WORKSHOP|NO_STRIP|" .. id)
                return
            end
            local list, fx, fy = {}, -math.sin(at.h), math.cos(at.h)
            for _, k in ipairs(K.PIECES) do
                if own[k[1]] then
                    list[#list + 1] = { what = k[1], model = k[2], x = at.x + fx * k[3], y = at.y + fy * k[3], z = at.z, h = at.h + math.pi / 2 * at.side, tries = 0 }
                end
            end
            self.set = { id = id, kit = kit, at = at, list = list }
            self.log("VCL|WORKSHOP|PUT|" .. id .. "|" .. #list)
            return
        end
    end
end
function K:unload() self:aid(nil) self:clear() end

-- Seldom asked for: in vcl_workshop_kit_more, loaded when they are asked for.
-- (what the functions below share with this module)
K._own = { away = away }
require("vcl_memory").parts(K, "vcl_workshop_kit_more", { "_free", "_strip", "_find", "_sweep", "clear", "_put", "aid" })

return K
