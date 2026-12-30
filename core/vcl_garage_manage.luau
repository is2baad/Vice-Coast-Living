-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL garage, who stands where: what a car is called, two cars that change places, a car put on a place he picked, and the one that is brought
-- to the gate. Part of vcl_garage (its functions are G's), in a file of its own.
--
-- TWO CARS THAT CHANGE PLACES. Only the records move, as in G:transfer: both are written with their new place, then what stood goes and is made
-- again there. Written in one block, it is done or not done. In two, a cut between the writes leaves both cars on one place in the save: the load
-- tells it (CLASH), both are kept, and one of them asks for another place. Never a car less, never one more.
-- Logic only. Common subset of Luau and Lua 5.1.

return function(G)

G.SAY.gate = "Something stands at the gate. Make room there first."
G.SAY.no_gate = "Go into the garage first."
G.SAY.swap_big = "One of the two cars is too big for the other place. Pick a wider one."

-- NAMES -------------------------------------------------------------------------------------------------------------------------------
-- The one he gave it (self.names: kept outside the save games, by its model and its plate), else that of the game, else what it is.
local function key(c) return "car|" .. c.model .. "|" .. (c.plate or "") end
function G:nick(c) return self.names and self.names.get(key(c)) or nil end
function G:model_name(c) return require("vcl_memory").spare("vcl_garage_names").of(c.model) or "Modded car" end
function G:title(c) return self:nick(c) or self:model_name(c) end
function G:rename(uid, name)
    local c = self:car(uid)
    if not c or not self.names then return false end
    return self.names.set(key(c), name) ~= false
end

-- PLACES ------------------------------------------------------------------------------------------------------------------------------
local function copy(c)
    local out = {}
    for k, v in pairs(c) do out[k] = v end
    return out
end
local function restore(c, was)
    for k in pairs(c) do if was[k] == nil then c[k] = nil end end
    for k, v in pairs(was) do c[k] = v end
end
-- Can this car leave its place now? nil: yes ; else why not.
function G:_moves(c)
    local p = self:place(c.place)
    if not p or not self:spot(c) or not self:_his(p, c.spot) then return "not_owned" end
    if self.session and self.session.uid == c.uid then return "trying" end
    if self.live[c.uid] and self.live[c.uid].mend then return "wait" end
    local _, why = self:_there(c.uid)
    return why
end
-- Is this place wide enough for that car? Everything of it is left out but its size: the car that has it goes, and that car
-- leaves its own place (it is not its own neighbour).
function G:_suits(c, place, n, but)
    local w, l, h = self:_size(c)
    local free, why = self:_free(self:place(place), n, nil, nil, nil, w, l, h, but, c)
    return free ~= nil or why == "taken"
end
function G:swap(uid, other)
    local ok, code = self:able()
    if not ok then return false, code end
    self:_survey()
    local a, b = self:car(uid), self:car(other)
    if not a or not b then return false, "none" end
    if a == b then return false, "same_place" end
    if self.port.mission() then return false, "mission" end
    local why = self:_moves(a) or self:_moves(b)
    if why then return false, why end
    if not self:_suits(a, b.place, b.spot, b) or not self:_suits(b, a.place, a.spot, a) then return false, "swap_big" end
    local was_a, was_b = copy(a), copy(b)
    local one = a.block == b.block
    a.place, a.spot, a.at, a.clash = was_b.place, was_b.spot, "i", nil
    if one then b.place, b.spot, b.at, b.clash, b.rev = was_a.place, was_a.spot, "i", nil, (b.rev or 0) + 1 end
    local saved, no = self:_put(a, was_a)
    if not saved then
        restore(a, was_a)
        restore(b, was_b)
        return false, no
    end
    if not one or a.block ~= was_a.block then
        b.place, b.spot, b.at, b.clash, b.rev = was_a.place, was_a.spot, "i", nil, was_b.rev
        saved, no = self:_put(b, was_b)
        if not saved then
            -- The first one goes back. The save refuses that too: here everything is as it has it, and he is told.
            restore(b, was_b)
            local now = copy(a)
            a.place, a.spot, a.at = was_a.place, was_a.spot, was_a.at
            if not self:_put(a, now) then
                restore(a, now)
                a.clash = true
                self:_vanish(a.uid)
                self.log("CLASH|" .. a.uid .. "|" .. a.place .. ":" .. a.spot)
            end
            return false, no
        end
    end
    self:_vanish(a.uid)
    self:_vanish(b.uid)
    self.log("SWAP|" .. a.uid .. "|" .. a.place .. ":" .. a.spot .. "|" .. b.uid .. "|" .. b.place .. ":" .. b.spot)
    return true, "swapped"
end
-- On the place he picked: free, it goes there ; taken by another of his cars, the two change places.
function G:assign(uid, place, n)
    for _, c in ipairs(self.d and self.d.cars or {}) do
        if c.place == place and c.spot == n and not c.clash and c.uid ~= uid then return self:swap(uid, c.uid) end
    end
    return self:transfer(uid, place, n)
end
-- The places of a garage this car can take: { { n, car = uid of who has it or nil, bay }, ... }, by number.
function G:seats(uid, place)
    local out, c, p = {}, self:car(uid), self:place(place)
    if not c or not p or not self:ready() or self.broken then return out end
    for _, s in ipairs(p.spots) do
        local there = nil
        for _, k in ipairs(self:cars(place)) do if k.spot == s.n and not k.clash and k ~= c then there = k end end
        local g, mine = self.d.garages[p.id], c.place == place and c.spot == s.n
        if not mine and self:_his(p, s.n) and not (g.let and g.let[s.n]) and self:_suits(c, place, s.n, there)
            and (not there or self:spot(c) and self:_suits(there, c.place, c.spot, c)) then
            out[#out + 1] = { n = s.n, car = there and there.uid or nil, bay = s.t == "workshop" or nil }
        end
    end
    table.sort(out, function(x, y) return x.n < y.n end)
    return out
end

-- A LOOK THAT IS NOT PAID ----------------------------------------------------------------------------------------------------------------
-- He dies in the middle of a preview: it is over at once, wherever he wakes up. (Walking away, driving off, another save: vcl_garage_looks.)
local paintable = G._paintable
function G:_paintable(uid, what)
    if self.o.alive and self.o.alive() == false then return nil, "away" end
    return paintable(self, uid, what)
end
-- What the game does not take back, once a car has its own look again, is remembered as for any car made from its record.
local mend = G._mend
function G:_mend(uid, l)
    mend(self, uid, l)
    local c = not l.mend and self:car(uid) or nil
    if c and l.e and not l.step and self.live[uid] == l and self.port.exists(l.e) then self:_lacks(c) end
end

-- TO THE GATE ----------------------------------------------------------------------------------------------------------------------------
-- His car, on its place in the level he is in, is brought to the gate with its nose to the street (o.fetch: vcl_parking_fetch). Its record does
-- not change: it is as when he had driven it there himself.
function G:can_fetch(uid)
    if not self.o.fetch then return false, "no_gate" end
    local e, c = self:_paintable(uid)
    if not e then return false, c end
    local l = self.live[uid]
    if self.session and self.session.uid == uid then return false, "trying" end
    if l.mend or l.young and l.wrong then return false, "wait" end
    if not l.level or l.level ~= c.place then return false, "no_gate" end
    return true, e
end
function G:fetch(uid)
    local ok, e = self:can_fetch(uid)
    if not ok then return false, e end
    local done, why = self.o.fetch(e, self:car(uid).place)
    if done then self.log("FETCH|" .. uid) end
    return done, why
end

end
