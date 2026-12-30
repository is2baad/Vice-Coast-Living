-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL garage, the damage of a kept car: its record remembers it, and a car made again from its record has it again. Without this a car came
-- back whole each time he went away, and a paid repair had no meaning. Part of vcl_garage (its functions are G's), in a file of its own.
-- In the record (c.state): engine and body, 0 to 100 by steps of 5, tires, one bit each (1 fl, 2 fr, 4 rl, 8 rr). None of them: a whole car.
-- A repair replaces c.state, so it forgets the damage. The shape of the dents is not remembered.
-- NEVER UNDER A FLOOR: lower, the game sets the car on fire. A wreck comes back at the floor, its four tires burst: the biggest repair that a
-- car made again can need. Logic only. Common subset of Luau and Lua 5.1.
local floor, min, max = math.floor, math.min, math.max

return function(G)

G.FLOOR = { engine = 30, body = 50 }
G.WORN = 1                  -- seconds between two looks at the damage of a car
G.FRESH = 0.5               -- seconds after a car got its damage back: what does the game say of it?
G.LOW = 0.2                 -- an engine that reads less than this then took more than it was given

local function steps(v) return v >= 0.98 and 100 or min(95, floor(v * 20 + 0.5) * 5) end
local function bits(a, b, with)                             -- with: those of a or b ; else those of a that are not in b
    local out = 0
    for _, n in ipairs({ 1, 2, 4, 8 }) do
        local p, q = floor(a / n) % 2 == 1, floor(b / n) % 2 == 1
        if with and (p or q) or not with and p and not q then out = out + n end
    end
    return out
end
G.bits = bits
-- The state of a car that is washed and repaired: what is neither dirt nor damage stays (its fuel, its kit, its roof, its tires).
function G.washed(s) return { fuel = s.fuel, dirt = 0, inside = 0, mud = 0, preset = s.preset, roof = s.roof, tough = s.tough } end

-- What the record of the car e should say: engine, body, tires ; nil: whole. l: what is known of it here ; was: its state in the record.
function G:_read_wear(l, e, was)
    local r = self.port.wear(e)
    if r.dead then return G.FLOOR.engine, G.FLOOR.body, 15 end
    local base = l.base                                     -- what the game said just after it was made: nothing has changed since when it says so still
    local function value(k)
        local v = r[k]
        if base and not (v >= 0.98 and base[k] < 0.98) then v = base.card[k] / 100 + v - base[k] end
        v = max(G.FLOOR[k], steps(v))
        local had = was and was[k] or 100
        return v > had and v < 100 and v < had + 10 and had or v        -- (a value between two steps does not go to and fro)
    end
    local engine, body, tires = value("engine"), value("body"), r.tires or was and was.tires or 0
    if base and r.tires then tires = bits(tires, bits(base.card.tires, base.tires), true) end
    if engine >= 100 and body >= 100 and tires == 0 then return nil end
    return engine, body, tires
end

-- Looks at a car that stands or drives, and writes its damage down when it changed. A save that refuses changes nothing: asked again later.
function G:_wear(c, l)
    if not c or not l or not l.e or l.step or l.fresh or not self.d or self.broken or not self.port.exists(l.e) then return end
    local s = c.state
    local engine, body, tires = self:_read_wear(l, l.e, s)
    if engine == s.engine and body == s.body and tires == s.tires then return end
    -- One in a tick: a block is written whole, and several cars hurt at once would take more than the time a script has.
    if self.wore == self.clock then return end
    self.wore = self.clock
    local state = {}
    for k, v in pairs(s) do state[k] = v end
    state.engine, state.body, state.tires = engine, body, tires
    if self:_set(c, { state = state, clash = c.clash }) then
        self.log("WEAR|" .. c.uid .. "|" .. tostring(engine) .. "." .. tostring(body) .. "." .. tostring(tires))
    else l.worn = self.clock + 30 end
end
function G:_wears(c, l, dt)
    if l.fresh then
        l.fresh = l.fresh - dt
        if l.fresh > 0 then return end
        l.fresh = nil
        local r = self.port.wear(l.e)
        if r.dead or r.engine < G.LOW then
            -- This car takes it otherwise: made again without, once. Its record still knows, and so does the price of its repair.
            self.log("WEAR|" .. c.uid .. "|too much for it|engine=" .. tostring(r.engine))
            self.mild = self.mild or {}
            self.mild[c.uid] = true
            if not self.port.occupied(l.e) then l.lost = true return self:_leave(l) end
        end
        l.base = { engine = r.engine, body = r.body, tires = r.tires or 0, card = { engine = c.state.engine, body = c.state.body, tires = c.state.tires or 0 } }
    end
    if self.clock >= (l.worn or 0) and self.wore ~= self.clock then l.worn = self.clock + G.WORN self:_wear(c, l) end
end
-- Still there after another save was loaded: it is as broken as that save says, no more, no less. base: what was known of it before.
function G:_as_saved(c, l, base)
    if self.port.dead(l.e) then return end
    local s, engine, body, tires = c.state, self:_read_wear({ base = base }, l.e, c.state)
    if engine == s.engine and body == s.body and tires == s.tires then return end
    self.port.fix(l.e)
    self:_wound(c, l)
end
-- A car just made from its record: its damage, after its parts.
function G:_wound(c, l)
    if not c.state.engine then return end
    if not (self.mild and self.mild[c.uid]) then self.port.wound(l.e, c.state.engine / 100, c.state.body / 100, c.state.tires or 0) end
    l.fresh = G.FRESH
end

end
