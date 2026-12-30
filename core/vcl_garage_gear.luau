-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL garage, the equipment he puts where he likes: drawn in VCL Studio in the plan of a parking (Data.GEAR), bought here, built by the parking
-- once it is his. Bought once for a garage, whatever the number of times it is drawn there. It goes with its garage. Part of vcl_garage.
--
-- In the save it is one capital letter among those of the stations (g.rest): an older VCL keeps the letters it does not know, and an order cut by
-- the end of the game is settled as any other. The Studio never knows a price.
-- Logic only. Common subset of Luau and Lua 5.1.

return function(G)

-- DOLLARS. Here and nowhere else. what: its name in an order (small letters only) ; key: in the plans.
G.GEAR = {
    { what = "gearwash", key = "wash", letter = "W", price = 9000 },
    { what = "gearhoist", key = "hoist", letter = "H", price = 6500 },
    { what = "gearcharger", key = "charger", letter = "B", price = 3500 },
    { what = "gearlocker", key = "locker", letter = "L", price = 2400 },
    { what = "gearcreeper", key = "creeper", letter = "S", price = 900 },
}
local BY = {}
for _, k in ipairs(G.GEAR) do BY[k.what], BY[k.key] = k, k end
G.SAY.not_drawn = "Put it in the plan of this garage first, in VCL Studio."
local function find(g, k) return g ~= nil and type(g.rest) == "string" and string.find(g.rest, k.letter, 1, true) ~= nil end

function G:geared(place, key)
    local k = BY[key]
    return k ~= nil and self.d ~= nil and find(self.d.garages[place], k)
end
-- { [key] = true } of what is his in this garage: for the pieces of its level.
function G:gear(place)
    local out = {}
    for _, k in ipairs(G.GEAR) do if self:geared(place, k.key) then out[k.key] = true end end
    return out
end
-- What the plan of this garage has, for the pages: { { what, key, price, own }, ... } ; the parking tells it (raw.gear).
function G:drawn(place)
    local p, out = self:place(place), {}
    local has = p and p.park and type(p.raw) == "table" and p.raw.gear or nil
    for _, k in ipairs(has and G.GEAR or {}) do
        if has[k.key] then out[#out + 1] = { what = k.what, key = k.key, price = k.price, own = self:geared(place, k.key) } end
    end
    return out
end

local price, give, has = G.price, G._give, G.has
function G:price(place, what)
    local k = BY[what]
    if not k or k.what ~= what then return price(self, place, what) end
    local g = self.d and self.d.garages[place]
    if not g then return nil, "not_owned" end
    if self:geared(place, what) then return nil, "owned" end
    for _, q in ipairs(self:drawn(place)) do if q.what == what then return k.price end end
    return nil, "not_drawn"
end
function G:has(place, what)
    if BY[what] and BY[what].what == what then return self:geared(place, what) end
    return has(self, place, what)
end
-- Given even when nobody tells of the plan now: it is paid.
function G:_give(o)
    local k = BY[o.what]
    if not k or k.what ~= o.what then return give(self, o) end
    local g = self.d.garages[o.place]
    if g and not find(g, k) then g.rest = (g.rest or "") .. k.letter end
    return nil
end

-- ONLY WASHED: the dirt goes, what is broken stays broken.
function G:wash_done(uid)
    local c, l = self:car(uid), self.live[uid]
    if not c or not l or not l.e or l.step or not self.port.exists(l.e) then return false end
    self.port.clean(l.e)
    local state = {}
    for k, v in pairs(c.state) do state[k] = v end
    state.dirt, state.inside, state.mud = 0, 0, 0
    if not self:_set(c, { state = state, clash = c.clash }) then c.state, self.later[c.block] = state, true end
    self.log("WASHED|" .. uid)
    if self.o.say then self.o.say("The car is clean.") end
    return true
end

end
