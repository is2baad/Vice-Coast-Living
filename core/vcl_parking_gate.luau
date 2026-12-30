-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL parking gate: the door of a level, or its barrier, that opens for him and closes behind him. A part of vcl_parking, apart because
-- of the size of its file: called with its table once that one is complete, it adds to it.
--   by car     it stands open when he arrives, and closes behind his car ; on the way out it opens as he comes to it (P:_within)
--   on foot    it opens for who walks up to it, and the street is behind it
--   closing    never on his car, on him, on another car or on somebody: it waits, and goes up again when one comes under it
-- How far it is open is G.k (0 to 1) ; it starts and stops softly. Common subset of Luau and Lua 5.1.

local Lift = require("vcl_lift")

local abs, sin, cos, min, max = math.abs, math.sin, math.cos, math.min, math.max

return function(P)

P.UNDER = { car = 0.35, man = 0.6, side = 0.3, look = 0.25, blind = 1 }     -- metres round a car, a person ; seconds between two looks
P.ON_FOOT = { near = 2.4, beyond = 3.4, away = 4 }                  -- metres from the gate, inside and behind it ; he walks away

local function draw(self, pk)
    local G, s, W = self.gate, self.build.shells[pk.id], self.o.props
    local k = G.k * G.k * (3 - 2 * G.k)
    for _, ob in ipairs(s and s.objs or {}) do
        local it = ob.it
        if ob.kind == "gate" and it.z0 and W.exists(ob.e) then
            if pk.plan.gate.kind == "barrier" then it.roll = it.roll0 - k * math.rad(80) else it.z = it.z0 + k * P.GATE.up end
            W.place(ob.e, it.x, it.y, it.z, it.heading, it.pitch, it.roll)
        end
    end
end

-- Is something in its way? q: { x, y, h } ; long, wide: of a car ; nil: a person.
local function under(self, pk, q, long, wide)
    local U, half = P.UNDER, (pk.plan.gate.w or 5) / 2
    local inward, aside, gh = self:_to_gate(pk, q.x, q.y)
    if not long then return abs(inward) < U.man and abs(aside) < half + U.side end
    local a = (q.h or 0) - gh
    local s, c = abs(sin(a)), abs(cos(a))
    return abs(inward) < (long * c + wide * s) / 2 + U.car and abs(aside) < (long * s + wide * c) / 2 + half + U.side
end
-- Can it come down? His own car and himself at every tick, the others some times a second (a dear list). Not known: it waits.
function P:_gate_clear(pk)
    local port, G, U = self.o.port, self.gate, P.UNDER
    local x, y = self.o.travel.where()
    if type(x) == "number" and under(self, pk, { x = x, y = y }) then return false end
    local e = port.driving()
    local function car(q)
        local wide, long = port.size(q.e)
        return under(self, pk, q, long or 5.2, wide or 2.1)
    end
    if e then
        local cx, cy, _, h = port.pos(e)
        if cx and car({ e = e, x = cx, y = cy, h = h }) then return false end
    end
    if G.looked and self.clock - G.looked < (G.clear == nil and U.blind or U.look) then return G.clear == true end
    G.looked = self.clock
    local gx, gy, gz = self:_gate_at(pk)
    local r = (pk.plan.gate.w or 5) / 2 + 4.5
    local cars, people = port.near(2, gx, gy, gz + 1, r), port.near(1, gx, gy, gz + 1, r)
    if not cars or not people then G.clear = nil return false end
    G.clear = true
    for _, q in ipairs(cars) do if q.e ~= e and abs(q.z - gz) < 3 and car(q) then G.clear = false end end
    for _, q in ipairs(people) do if abs(q.z - gz) < 3 and under(self, pk, q) then G.clear = false end end
    return G.clear
end

-- Every tick of a level he is in. open: somebody wants it open.
function P:_gate(dt, pk, open)
    local G, port = self.gate, self.o.port
    if not pk.plan.gate then return end
    if open then G.stay = P.GATE.stay else G.stay = max(0, G.stay - dt) end
    if G.stay <= 0 and G.k <= 0 then return end
    -- (what stands under it keeps it open, and one that comes while it closes sends it up again)
    if G.stay <= 0 and not self:_gate_clear(pk) then
        if G.k >= 1 then return end
        G.stay = 0.5
    end
    local want = G.stay > 0 and 1 or 0
    if want == G.k then return end
    if G.way ~= want then
        G.way = want
        local x, y, z = self:_gate_at(pk)
        if port.sound and self.clock - (G.heard or -9) > 1 then G.heard = self.clock port.sound("gate", x, y, z + 2) end
    end
    G.k = want == 1 and min(1, G.k + dt / P.GATE.seconds) or max(0, G.k - dt / P.GATE.seconds)
    draw(self, pk)
end

-- The middle of the gate in the world: x, y, z, heading. Asked at every tick: kept, so that the plans can be let go (vcl_memory).
function P:_gate_at(pk)
    local a = pk.gate_at
    if not a or a.plan ~= pk.plan or a.frame ~= pk.frame then
        local x, y, z, h = self.o.plans.at(pk.plan, pk.frame, pk.plan.gate)
        a = { plan = pk.plan, frame = pk.frame, x = x, y = y, z = z, h = h }
        pk.gate_at = a
    end
    return a.x, a.y, a.z, a.h
end

-- On foot: it opens for him, and he walks out. True when the key is taken.
function P:_gate_foot(dt, pk, x, y, pressed)
    local g, F = pk.plan.gate, P.ON_FOOT
    if not g then return false end
    local inward, aside = self:_to_gate(pk, x, y)
    local half = (g.w or 5) / 2
    local there = not pk.of and inward < F.near and inward > -F.beyond and abs(aside) < half
    self:_gate(dt, pk, there)
    local out = self.leaves
    if out and (out.pk ~= pk or abs(inward) > F.away or abs(aside) > half + 1.5) then self.leaves, out = nil, nil end
    if not out and not there then return false end
    -- (a plan of his own may have its lift, or its door, right beside: those first)
    local d, _, _, z = pk.door, self.o.travel.where()
    if d and math.sqrt((d.x - x) ^ 2 + (d.y - y) ^ 2) < 1.6 or pk.cabin and (Lift.holds(pk.cabin, x, y, z) or Lift.before(pk.cabin, x, y, z)) then return false end
    local gx, gy, gz = self:_gate_at(pk)
    self.key = true
    if not out then
        self.o.hint("E   Walk out", gx, gy, gz + 1.2)
        if not pressed then return true end
        out = { pk = pk, t = 0 }
        self.leaves = out
    end
    -- (his cars down there first, as by any other way out)
    out.t = out.t + dt
    if not self:_kept(out) then self.o.hint("One moment...", gx, gy, gz + 1.2) return true end
    self.leaves, pk.gone = nil, true
    self:_street(pk)
    return true
end

-- He arrives by car: it stands open behind him, and closes once his car is clear of it. (Still in the dark: nobody sees it jump.)
local enter = P._enter
function P:_enter(pk, at)
    enter(self, pk, at)
    self.leaves = nil
    local t = self.trip
    if at == "level" and pk.plan.gate and t and t.kind == "drive_in" and not t.back then
        self.gate.k, self.gate.way, self.gate.stay = 1, 1, 1
        draw(self, pk)
    end
end

end
