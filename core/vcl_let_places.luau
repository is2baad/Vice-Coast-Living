-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL homes let with their parking place. The owner puts a home up for rent "with a parking place" or "without": with it the rent is
-- MORE higher, and the place is kept from that moment until the lease ends, whoever ends it. A few of the people who come ask for one.
--
-- ONE PLACE SAYS IT: `let` in the block of the garages ({ [number of the place] = home }, see vcl_garage_store). Nothing is written with the
-- tenant nor with the lease: the rent of the lease is the whole rent. So there is nothing to keep in step but this:
--   to let       the place is kept and saved FIRST, then the home is put up for rent ; refused, the place is given back
--   to end       the lease ends first, the place comes back at the next look (tick), and again until the save takes it
--   a game cut in between, a home sold, a lease that cannot be read: a place kept for a home with no lease comes back by itself
-- A place that holds a car is never let, and no car is moved or forgotten here. A workshop bay he bought stays his.
-- Without garages (an older VISE, garages that cannot be read) nothing is offered and nothing is changed.
-- Logic only, no game call. Common subset of Luau and Lua 5.1.

local People = require("vcl_memory").spare("vcl_tenant_people")

local P = {}
P.__index = P

P.MORE = 0.06               -- THE RENT OF THE PLACE, as a share of the rent of the home without it
P.ASKS = 35                 -- of a hundred people who come, how many ask for a place
P.EVERY, P.RETRY = 1, 10    -- seconds between two looks ; after a refusal of the save

-- o: core ; rentals (vcl_rentals) ; tenants() -> vcl_tenants ; store (vcl_home_store) ; value (vcl_value) ; garage() -> vcl_garage or nil ; log(text)
function P.new(o)
    local self = setmetatable({}, P)
    self.core, self.rentals, self.tenants, self.store, self.value, self.garage = o.core, o.rentals, o.tenants, o.store, o.value, o.garage
    self.log, self.wait = o.log or function() end, 0
    return self
end

-- The garages of this save, when they can be read now.
local function garages(self)
    local g = self.garage()
    return g and g:ready() and not g.broken and g or nil
end

-- Does this person ask for a place? Always the same answer for the same one.
function P.asks(seed) return People.hash(seed, 23, 5) % 100 < P.ASKS end

-- The place kept for the tenant of this home, or let to him: the garage and its number ; or nil.
function P:of(id)
    local g = garages(self)
    for place, k in pairs(g and g.d.garages or {}) do
        for n, who in pairs(k.let or {}) do if who == id then return place, n end end
    end
    return nil
end

-- What the place adds to the market rent of this home: 0 when it is let without one.
function P:adds(id, rent) return self:of(id) and P.more(rent) or 0 end

-- The places of the leases that are over come back.
function P:tick(dt)
    self.wait = self.wait - (dt or 0)
    if self.wait > 0 then return end
    self.wait = P.EVERY
    local c, r, g = self.core, self.rentals, garages(self)
    if not g or c.ready ~= true or c.readonly or not r.loaded or r.gen ~= c.gen then return end
    local over = {}
    for _, k in pairs(g.d.garages) do
        for _, id in pairs(k.let or {}) do if not r.homes[id] then over[id] = true end end
    end
    for id in pairs(over) do self:_back(id) end
end

P.SAY = { car = "Its place holds your car. Move the car first, in My Garages." }

-- Seldom asked for: in vcl_let_places_more, loaded when they are asked for.
-- (what the functions below share with this module)
P._own = { garages = garages }
require("vcl_memory").parts(P, "vcl_let_places_more", { "more", "free", "choice", "_keep", "_back", "offer", "choose", "say" })

return P
