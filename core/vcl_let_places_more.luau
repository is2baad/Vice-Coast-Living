-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_let_places that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local P = require("vcl_let_places")
local floor, max = math.floor, math.max
local own = require("vcl_let_places")._own
local garages = own.garages
local Page = {}

function Page.more(rent) return max(1, floor((tonumber(rent) or 0) * P.MORE + 0.5)) end
-- The place that can be let with this home: its garage and its number. Or nil, and "car" when a car of the player has it (and
-- its number) ; nil alone when the home has no place of its own in the parking of its building.
function Page.free(self, id)
    local g, held = garages(self), nil
    if not g or not g:able() then return nil end
    for _, p in ipairs(g.parks) do
        local k, here = g.d.garages[p.id], false
        for _, h in ipairs(p.homes) do here = here or h == id end
        if here and k and k.own then
            local full = {}
            for _, c in ipairs(g:cars(p.id)) do full[c.spot] = true end
            for _, s in ipairs(p.spots) do
                if k.own[s.n] == id and not g:bay(p, s) then
                    if full[s.n] then held = held or s.n
                    elseif k.let[s.n] == nil or k.let[s.n] == id then return p.id, s.n end
                end
            end
        end
    end
    if held then return nil, "car", held end
    return nil
end
-- What the page of a home offers: { without = rent, with = rent or nil, car = number or nil } ; nil: no parking, let as before.
function Page.choice(self, id)
    local place, why, held = self:free(id)
    if not place and why ~= "car" or not self.store:ready() then return nil end
    local rent = self.value:rent(id, true)
    if not rent then return nil end
    return { without = rent, with = place and rent + P.more(rent) or nil, car = held }
end
function Page._keep(self, id)
    if not self.store:ready() then return false, "not_ready" end
    local place, n = self:free(id)
    if not place then return false, n or "not_ready" end
    local ok, code = self.garage():tenant(place, n, id)
    if ok then self.log("VCL|PLACE|KEPT|" .. id .. "|" .. place .. "|" .. n) end
    return ok, code
end
-- Gives back what is kept for this home. True when nothing is left.
function Page._back(self, id)
    local place, n = self:of(id)
    while place do
        if not self.garage():tenant(place, n, nil) then self.wait = P.RETRY return false end
        self.log("VCL|PLACE|BACK|" .. id .. "|" .. place .. "|" .. n)
        place, n = self:of(id)
    end
    return true
end
-- Puts a home up for rent. The answers of Rentals:offer ; and "car", or a code of vcl_garage.
function Page.offer(self, id, with)
    if self.rentals.homes[id] then return false, "already" end
    if not self:_back(id) then return false, "save_failed" end
    if with then
        local ok, code = self:_keep(id)
        if not ok then return false, code end
    end
    local ok, code = self.rentals:offer(id)
    if not ok and with then self:_back(id) end
    return ok, code
end
-- The owner chooses one of those who came. with: he gives him the place he asks for, though the home was offered without.
function Page.choose(self, id, seed, with)
    local tenants = self.tenants()
    if not with or self:of(id) then return tenants:choose(id, seed) end
    for _, c in ipairs(tenants:candidates(id) or {}) do
        if c.seed == seed then
            local ok, code = self:_keep(id)
            if not ok then return false, code end
            ok, code = self.rentals:accept(id, { seed = seed, rent = c.rent + P.more(c.rent) })
            if not ok then self:_back(id) end
            return ok, code
        end
    end
    return false, "none"
end
-- nil: not a code of ours.
function Page.say(code) return P.SAY[code] or require("vcl_garage").SAY[code] end

return require("vcl_memory").page("vcl_let_places_more", Page)
