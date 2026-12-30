-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL garage, the places: whose each one is, what a home brings, what can be bought, what is told to the parking and to the pages, and the sale
-- of a home. Part of vcl_garage (its functions are G's), in a file of its own. Logic only. Common subset of Luau and Lua 5.1.
local Store = require("vcl_garage_store")
local min = math.min
local function standing(p) return not p.park or p.raw.standing == true end

return function(G)

-- WHAT IS BOUGHT ----------------------------------------------------------------------------------------------------------------------
-- what: "garage", "place", "repair", "paint", "custom", "workshop". The price, or nil and why it cannot be bought.
function G:price(place, what)
    local p, g = self:place(place), self.d and self.d.garages[place]
    if not p or not self.d then return nil, "not_ready" end
    if what == "garage" then
        if g then return nil, "owned" end
        if p.park then
            if not p.alone then return nil, "not_home" end
            return p.price
        end
        if not p.seen then return nil, "not_ready" end
        return p.price
    end
    if not g then return nil, p.park and not p.alone and "not_home" or "not_owned" end
    if what == "place" then
        if not p.park then
            if g.places >= #p.spots then return nil, "full_room" end
            return G.PRICE.place
        end
        if not self:_buyer(p) then return nil, "not_home" end
        local free, wait = self:_nobody(p)
        if #free <= wait then return nil, "full_room" end    -- those of the homes that are not his yet are not sold to him
        return p.more
    end
    if what ~= "repair" and what ~= "paint" and what ~= "custom" and what ~= "workshop" then return nil, "not_ready" end
    if self:has(place, what) then return nil, "owned" end
    if what == "workshop" then
        local mine, free = self:_shop(p)
        if not mine and not free then return nil, "no_bay" end
        if not mine and not self:_buyer(p) then return nil, "not_home" end
    end
    return G.PRICE[what]
end
-- Whose is a place he buys there: his home of the building, or "own".
function G:_buyer(p)
    if p.alone then return "own" end
    return (self:home(p))
end

-- THE WORKSHOP BAY. A place whose kind is "workshop" is no ordinary place: it does not come with a home, it does not wait for one, it is not
-- sold as one more place. "workshop" is what buys it: the place itself, for the home that buys, and the works on the car that stands on it, both
-- in one order. Where such a place is his already (a garage bought alone, a plan drawn again) only the works are bought. It goes with its home
-- like his other places, and can then be bought again. In a level that has no other kind of place they are ordinary ones too.
local function shop(p, s)
    if s.t ~= "workshop" then return false end
    for _, k in ipairs(p.spots) do if k.t ~= "workshop" then return true end end
    return false
end
-- Is it one? (It is not let with a home: vcl_let_places.)
function G:bay(p, s) return shop(p, s) end
-- The number of a workshop bay that is his, and of one that is nobody's ; nil: none.
function G:_shop(p)
    local g, mine, free = p and self.d.garages[p.id], nil, nil
    for _, s in ipairs(p and p.spots or {}) do
        if s.t == "workshop" then
            if self:_his(p, s.n) then mine = mine or s.n elseif not (g and g.own and g.own[s.n]) then free = free or s.n end
        end
    end
    return mine, free
end
-- Gives a workshop bay that was paid. Done twice, it is as done once. p is nil when nobody tells of the parking now.
function G:_give_shop(p, g, o)
    g.workshop = true
    local mine, free = self:_shop(p)
    local n = o.uid
    if mine or not n or n < 1 or not g.own then return end      -- (the save writes 0 for none)
    if g.own[n] then n = free end
    if n then g.own[n] = o.on ~= "" and o.on or "own" end
end

-- THE PLACES OF A PARKING -------------------------------------------------------------------------------------------------------------
-- How many places wait for the homes of the building he does not have, and which are nobody's: those a car drives into in one turn come first.
function G:_nobody(p)
    local g, out, wait = self.d.garages[p.id], {}, 0
    for _, s in ipairs(p.spots) do if not (g and g.own[s.n]) and not shop(p, s) then out[#out + 1] = s.n end end
    table.sort(out, function(a, b)
        local x, y = p.by[a].near or 0, p.by[b].near or 0
        if x ~= y then return x < y end
        return a < b
    end)
    for _, id in ipairs(p.homes) do if not self:_owned(id) then wait = wait + p.included end end
    return out, wait
end
-- The places that come with his homes, given as soon as he has them ; those of a home he sold, gone with it. Written at once.
function G:_claim()
    if not self:ready() or self.broken or self.d.order or self.core.job ~= nil or self.core.state.pending ~= nil then return end
    local changed = false
    for id, g in pairs(self.d.garages) do
        if g.own then
            local full = {}
            for _, c in ipairs(self.d.cars) do if c.place == id then full[c.spot] = true end end
            for n, who in pairs(g.own) do
                if not self:_owned(who) and not full[n] then
                    changed = changed or self:_kept()
                    g.own[n], g.let[n] = nil, nil
                    self.log("PLACE|" .. id .. "|" .. n .. "|gone with " .. who)
                end
            end
            if next(g.own) == nil then changed = changed or self:_kept() self.d.garages[id] = nil end
        end
    end
    for _, p in ipairs(self.parks) do
        if not p.alone then
            local all = #p.homes == 1 and p.included >= #p.spots      -- (a villa: every place comes with it, those of a new plan too)
            for _, home in ipairs(p.homes) do
                local g, has = self.d.garages[p.id], false
                for _, who in pairs(g and g.own or {}) do if who == home then has = true end end
                if self:_owned(home) and (all or not has) and p.included > 0 then
                    local free = self:_nobody(p)
                    if #free > 0 then
                        changed = changed or self:_kept()
                        if not g then g = { places = 0, own = {}, let = {}, rest = "" } self.d.garages[p.id] = g end
                        for i = 1, min(p.included, #free) do
                            g.own[free[i]] = home
                            self.log("PLACE|" .. p.id .. "|" .. free[i] .. "|comes with " .. home)
                        end
                    end
                end
            end
        end
    end
    if changed and not self:_write() then self.d.garages = changed end          -- tried again at the next look
end
-- A copy of the garages, to go back to.
function G:_kept()
    local out = {}
    for id, g in pairs(self.d.garages) do
        local t = {}
        for k, v in pairs(g) do t[k] = v end
        for _, k in ipairs({ "own", "let" }) do
            if g[k] then t[k] = {} for n, v in pairs(g[k]) do t[k][n] = v end end
        end
        out[id] = t
    end
    return out
end

-- { [n] = { owner = home or "own", car = uid, state, tenant } } ; state: "yours" his, a car is recorded there ; "free" his, empty ;
-- "sale" he can buy it now ; "other" not his, or let to a tenant.
function G:bays(place)
    local p, out = self:place(place), {}
    if not p or not self:ready() or self.broken then return out end
    local g = self.d.garages[place]
    local free, wait = {}, 0
    if p.park then free, wait = self:_nobody(p) end
    local rank = {}
    for i, n in ipairs(free) do rank[n] = i end
    local sale, whole = self:price(place, "place") ~= nil, p.alone and not g
    local works = p.park and self:price(place, "workshop") ~= nil
    for _, s in ipairs(p.spots) do
        local b = { state = "other", workshop = s.t == "workshop" or nil }
        for _, c in ipairs(self.d.cars) do if c.place == place and c.spot == s.n and not c.clash then b.car = c.uid end end
        if p.park then b.owner = g and g.own[s.n] else b.owner = g and s.n <= g.places and self:home(p) or nil end
        if g and self:_his(p, s.n) then
            b.tenant = g.let and g.let[s.n] or nil
            b.state = b.car and "yours" or b.tenant and "other" or "free"
        elseif not b.car and (whole or sale and (not p.park or rank[s.n] and rank[s.n] > wait) or works and not b.owner and shop(p, s)) then b.state = "sale" end
        out[s.n] = b
    end
    return out
end
function G:may_enter(place)
    if self.broken then return false, "broken" end
    if not self:ready() then return false, "not_ready" end
    local p = self:place(place)
    if not p then return false, "not_ready" end
    for _, s in ipairs(p.spots) do if self:_his(p, s.n) then return true end end
    return false, "not_owned"
end
-- The vehicle he drives, and its number when it is one of his cars.
function G:driving()
    local e = self.port.driving()
    if not e then return nil end
    return e, self:uid_of(e)
end
-- The number of a free place of his this vehicle fits, or nil and why.
function G:room_for(e, place)
    if not self:ready() or self.broken then return nil, "not_ready" end
    local p, uid = self:place(place), self:uid_of(e)
    local c = uid and self:car(uid)
    if not p then return nil, "not_ready" end
    local w, l, h = self.port.size(e)
    local n, why = self:_free(p, c and c.place == place and self:spot(c) and self:_his(p, c.spot) and c.spot or nil, nil, nil, nil, w, l, h, c)
    if not n then return nil, why end
    return n
end
-- Every garage he has (own) or may have one day.
function G:places()
    local out = {}
    if not self:ready() or self.broken then return out end
    for _, list in ipairs({ self.list, self.parks }) do
        for _, p in ipairs(list) do
            local g = self.d.garages[p.id]
            if p.park or p.seen or g then
                local home, homes, mine, let = self:home(p), {}, 0, {}
                if p.park then for i, id in ipairs(p.homes) do homes[i] = id end
                else for id in pairs(self.core.index) do if self:_at(p, id) then homes[#homes + 1] = id end end end
                for _, s in ipairs(p.spots) do
                    if self:_his(p, s.n) then
                        mine = mine + 1
                        local who = g.let and g.let[s.n]            -- kept for the tenant of this home
                        if who then let[#let + 1] = { n = s.n, id = who, name = (self.core.index[who] or {}).name or who } end
                    end
                end
                local kit = {}
                for _, k in ipairs(Store.KIT) do kit[k[2]] = self:has(p.id, k[2]) end
                local bays = 0
                for _, s in ipairs(p.spots) do if shop(p, s) then bays = bays + 1 end end
                out[#out + 1] = { id = p.id, name = p.name, bays = bays, kind = p.park and p.kind or "driveway", outdoor = not p.park, own = g ~= nil and mine > 0, home = home, homes = homes, total = #p.spots,
                    mine = mine, used = #self:cars(p.id), let = let, bay = kit.workshop and self:_shop(p) or nil, included = p.park and p.included or 0, alone = p.alone == true, standing = standing(p), kit = kit }
            end
        end
    end
    return out
end
-- A place of his kept for the tenant of a home (who: its id), or given back (nil): always, even if the place is not told of any more.
function G:tenant(place, n, who)
    if self.broken then return false, "broken" end
    if not self:ready() then return false, "not_ready" end
    local p, g = self:place(place), self.d.garages[place]
    if not g or not g.own then return false, "not_owned" end
    if who ~= nil then
        local ok, code = self:able()
        if not ok then return false, code end
        if not p or not self:_his(p, n) then return false, "not_owned" end
        if type(who) ~= "string" or #who > 16 or not string.match(who, "^[%w_%.%-]+$") then return false, "not_ready" end
        if g.let[n] ~= nil and g.let[n] ~= who then return false, "reserved" end
        for _, c in ipairs(self.d.cars) do if c.place == place and c.spot == n then return false, "taken" end end
    end
    local was = g.let[n]
    g.let[n] = who
    local saved, no = self:_write()
    if not saved then g.let[n] = was return false, no end
    return true
end

-- THE SALE OF A HOME --------------------------------------------------------------------------------------------------------------------
function G:_in_the_way(id)
    local out, p = {}, self:place_of(id)
    for _, c in ipairs(self.d.cars) do
        local g = self.d.garages[c.place]
        if p and c.place == p.id or g and g.own and g.own[c.spot] == id then out[#out + 1] = c end
    end
    return out
end
-- What to tell before this home is sold, or nil: no car ever goes with a home (Core asks, see Core:sell).
function G:keeps(id)
    local tied = self:place_of(id) ~= nil
    for _, p in ipairs(self.parks) do for _, h in ipairs(p.homes) do if h == id then tied = true end end end
    for _, g in pairs(self.d and self.d.garages or {}) do for _, who in pairs(g.own or {}) do if who == id then tied = true end end end
    if not tied then return nil end
    if self.broken then return G.SAY.broken end
    if not self:ready() then return G.SAY.not_ready end
    if self.store:unread() then return G.SAY.unread_cars end
    local n = #self:_in_the_way(id)
    if n == 0 then return nil end
    return "The garage still holds " .. (n == 1 and "a car" or n .. " cars") .. ". Move " .. (n == 1 and "it" or "them") .. " to another place of yours, or let " .. (n == 1 and "it" or "them") .. " go, in My Garages."
end
-- What to tell before this home changes door, or nil: its garage is the one of its building, and nothing of it moves along.
function G:stays(id)
    local why, p = self:keeps(id), self:place_of(id)
    if why then return why end
    if not self.d then return nil end
    for _, g in pairs(self.d.garages) do
        for _, who in pairs(g.let or {}) do if who == id then return "Its parking place is let with it. This home cannot move now." end end
    end
    local paid = p ~= nil and self.d.garages[p.id] ~= nil
    for _, k in ipairs(self.parks) do
        local g, here, shared, n = self.d.garages[k.id], false, false, 0
        for _, h in ipairs(k.homes) do if h == id then here = true elseif self:_owned(h) then shared = true end end
        for _, who in pairs(g and g.own or {}) do if who == id then n = n + 1 end end
        if n > (k.included or 0) then paid = true end
        if g and here and not shared then for _, s in ipairs(Store.KIT) do if g[s[2]] then paid = true end end end
    end
    return paid and "You paid for places or stations in the garage of this home. They cannot move with it." or nil
end
-- The garage that would go with this home, or nil: said before the sale.
-- Where a garage in the open air is, for the pages.
function G:street(id)
    local p = self:place(id)
    local s = p and p.by and (p.by[1] or select(2, next(p.by))) or nil
    if not s then return nil end
    local _, name = self:home(p)
    return { x = s.x, y = s.y, z = s.z, home = name }
end
function G:goes_with(id)
    if not self:ready() or self.broken then return nil end
    local p, n = self:place_of(id), 0
    if p and self.d.garages[p.id] then return "The garage goes with the home." end
    for _, g in pairs(self.d.garages) do for _, who in pairs(g.own or {}) do if who == id then n = n + 1 end end end
    return n > 0 and (n == 1 and "Its parking place goes with the home." or "Its " .. n .. " parking places go with the home.") or nil
end
-- The cars in the way, and where they could go: { cars = { uid... }, moves = { { uid, place, n }... }, all }.
function G:before_sale(id)
    local out = { cars = {}, moves = {}, all = true }
    if not self:ready() or self.broken then out.all = false return out end
    local used = {}
    -- (nor beside one that goes there before it, when both are wide)
    local function room(t, n, w)
        local p = self:place(t.place)
        for _, m in ipairs(w and p and out.moves or {}) do
            if m.place == t.place and p.by[n] and p.by[m.n] and G.squeezed(p.by[n], p.by[m.n], w, (self:_size(self:car(m.uid))) or 2.1) then return false end
        end
        return true
    end
    local sorted = self:_sorted()
    for _, c in ipairs(self:_in_the_way(id)) do
        out.cars[#out.cars + 1] = c.uid
        local to, w = nil, (self:_size(c))
        for _, t in ipairs(self:_targets(c, id, sorted)) do
            for _, n in ipairs(t.all) do if not to and not used[t.place .. ":" .. n] and room(t, n, w) then to = { uid = c.uid, place = t.place, n = n } end end
        end
        if to then used[to.place .. ":" .. to.n] = true out.moves[#out.moves + 1] = to else out.all = false end
    end
    return out
end
-- Does these moves. true ; or false, why, and how many cars are left: what was moved stays moved.
function G:empty_home(id)
    local ok, code = self:able()
    if not ok then return false, code end
    local plan, why = self:before_sale(id), nil
    for _, m in ipairs(plan.moves) do
        local done, no = self:transfer(m.uid, m.place, m.n)
        if not done then why = why or no end
    end
    local left = #self:_in_the_way(id)
    if left > 0 then return false, why or "no_place", left end
    return true
end
-- A home was sold (Core's result): its garage, and its places, go with it. There is no car there, see above.
function G:sold(id)
    if not self:ready() or self.broken then return end
    self:_claim()
    local p = self:place_of(id)
    if not p or not self.d.garages[p.id] or self:home(p) or #self:cars(p.id) > 0 then return end
    local g = self.d.garages[p.id]
    self.d.garages[p.id] = nil
    self.log("SOLD|" .. p.id)
    if not self:_write() then self.later[1] = true end
    return g
end

end
