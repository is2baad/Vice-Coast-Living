-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL garage: the places of the player and his cars. A garage is a driveway (measured places in the open air, G.TEXT) or a PARKING (o.parkings:
-- a level built about 60 m under a building, that stands only while he is there).
--
-- ONE RECORD, AT MOST ONE CAR. A car that is kept has a record in the save, and the record alone says that it exists:
--   "i"  in: it stands on its place. The place is always its own, so that it can come back whatever happens.
--   "o"  out: the player drove it away.
-- The car in the street (an entity) is only the shape of a record. self.live[uid] holds it, or the making of it; nothing makes a car for
-- a record that has one. So a crash or a loaded save, at any moment, leaves the record and no second car: the cars a script made go
-- with the game that made them, and one that is still there is found again (its handle, noted outside the save; then its model and plate).
--   parking     the record is saved FIRST. Refused by the save: the car stays the player's, and nothing was promised.
--   moving      to another place, however far: the record is saved with its new place, then the car goes, then it is made again there.
--   removing    only a car made here from a record, empty and far away, or a wreck ; and the cars of a parking that is taken away, whose
--               floor goes with it. Outdoors the car he brought himself is never removed while he plays, unless he asks for it.
--   letting go  the record is erased first, then the car is given back to the street.
-- A record is never erased but by him (let_go, give_up). Its model is gone (a mod taken away), or its place: it waits.
-- Damage is in the record (vcl_garage_wear): engine, body and burst tires come back with a car made again, until it is repaired. The shape
-- of the dents is not, and the player is told so.
--
-- PLACES OF A PARKING have a number and an owner: a home of his in the building (some come with it, free ; more are bought), or "own" (a garage
-- bought alone). They go with the home. The plan of a parking can change: a record follows the number of its place, and waits when there is none.
--
-- The save is vcl_garage_store's. Written by a later version, or damaged: nothing is written over it, and nothing can be parked. What is
-- bought is ordered in the save, then paid (vcl_pay, by a ticket), then given: a cut in between is settled at the next load, never paid twice.
-- The prices are here and nowhere else: no page, no preference and no file changes them.
-- Logic only: the game is in o.port (vcl_garage_port). Common subset of Luau and Lua 5.1. Metres, seconds, radians.

local Store = require("vcl_garage_store")

local G = {}
G.__index = G

G.SAVE_NAMES, G.SAVE_NAME = Store.NAMES, Store.NAMES[1]
G.PRICE = { place = 5000, residential = 15000, premium = 25000, repair = 12500, paint = 20000, custom = 30000, workshop = 45000,
    respray = 1500 }        -- place: outdoors ; residential, premium: one more in a parking ; respray: a preview that is kept, whatever it changes
G.ALONE = { 35000, 100000 } -- a garage bought without a home costs no less, no more
G.FIX = 60000               -- the most a repair can cost
G.NEAR, G.FAR = 90, 180     -- metres: a car is made again under the first, one made here is taken away over the second
G.DOOR = 40                 -- metres round the door where parking is looked at
G.STAND = { 2.2, 0.9 }      -- metres from the middle of a place outdoors to the middle of a car that stands in it: along it, across it
G.LONE = 1.2                -- the same in a garage that has one place only
G.ALONG = 1.6                -- the same along the place: nobody is touched, he only stands forward or back (0.9 left a car that
                               -- looked parked outside of its place: driven in the garage of the mansion on 30 Dec 2026)
G.ASIDE = 1.4                -- the same across it, towards a place of his that has no car (one door in the middle of two places: driven in
                               -- straight at Hamlet on 30 Dec 2026, a car stood between them and was refused)
G.BESIDE = 5                 -- metres: the place he is nearly on is the one that is shown
G.LEVEL = 5                 -- metres up or down: another level
G.ROUND_LEVEL = 60          -- metres round the places of a parking, at their height, that are still inside it (lanes, ramps)
-- Metres a vehicle may be longer than its place in a parking: 5.85 m on one of 5.20 (measured in game on 30 Dec 2026: pickups 5.4 to 5.8, vans
-- 5.65). It is set back by half of it (G:back): its nose is to the wall, its tail in the lane, 6.2 m wide.
G.OVER = 0.65
G.AT_ONCE = 3               -- cars being made at the same time
G.YOUNG = 20                -- seconds after a car is made during which its plate is looked at again
G.PLATE = { 1, 0.5, 0.5, 4 }        -- seconds from one of these looks to the next, from the second again once it was put back ; then once, at the end
G.LEFT = 8                  -- metres from its place: it is out
G.BATCH = 8                 -- parts put on or off in one tick
G.ROUNDS, G.PAUSE = 10, 0.6 -- times what is missing is asked again, seconds between two
G.MODEL, G.RETRY, G.SOON = 10, 20, 3    -- seconds: for a model to load, before another try, before looking again at a place that is taken
G.SIZE = { w = 2.95, l = 6.2, h = 2.6 }
-- The width the game gives counts the mirrors: 2.52 m for a family SUV, 2.73 for a pickup, 2.90 for a van (measured in game on 30 Dec 2026).
-- Up to this much over its place, as long as the cars on both sides leave it that room (G:_elbow).
G.WIDE = 0.35
G.PLATES = { 5, 5, 10 }          -- a plate the game takes off again and again: after so many times it is put back every so many seconds only, and after
                               -- the third number of times the car keeps the game's own (each look stops the picture)
G.GRACE = 3                    -- seconds near the place before a car is made: the game may put back the one he left (see _strays)
G.SELDOM = 30               -- seconds, at most, between two looks at a car that was no record of his
G.STRAY, G.ROUND = 2, 60       -- seconds between two looks for a car of his left somewhere ; metres round him
G.STEP = 0.5                -- seconds between two looks at the cars
G.FIT, G.LATE = 0.6, 3      -- seconds before new wheels are looked at (0.6 was enough in game), and before they are refused
G.QUIET = 30                -- seconds between two times the game is told to park no car of its own on the places

-- id | the front door of the home: x, y, z | price | places at first | seen in game (1) or not (0) | places: x, y, z, heading ; ...
-- A garage that was not seen is not for sale. The places of a garage are its measured room: none is ever added beyond them.
-- These were measured in game on 28 Dec 2026 (flat, free box of 5.8 x 2.6 m, no roof). Belville: 3.2 m from one to the other.
G.TEXT = [[
belville|-1212.58,2976.93,13.68|35000|1|1|-1216.59,2971.20,12.27,2.531;-1213.97,2969.36,12.29,2.531
starter|-1188.45,831.36,4.92|25000|1|1|-1170.72,832,4.28,1.571
villa|-7173.19,446.97,3.82|75000|1|1|-7159.73,449.939,3.85,2.344
]]
G.NAMES = { belville = "Belville House Driveway", starter = "Starter Home Driveway", villa = "Coral Bay Villa Driveway" }

local sqrt, max, min, abs, huge = math.sqrt, math.max, math.min, math.abs, math.huge

function G.places_of(text)
    local out = {}
    for line in string.gmatch(text or G.TEXT, "[^\n]+") do
        local id, x, y, z, price, first, seen, list = string.match(line, "^([%w_]+)|([^,|]+),([^,|]+),([^,|]+)|(%d+)|(%d+)|([01])|(.+)$")
        if id then
            local p = { id = id, name = G.NAMES[id] or id, x = tonumber(x), y = tonumber(y), z = tonumber(z), price = tonumber(price), first = tonumber(first), seen = seen == "1", spots = {} }
            for a, b, c, h in string.gmatch(list, "([^,;]+),([^,;]+),([^,;]+),([^,;]+)") do
                local n = #p.spots + 1
                p.spots[n] = { n = n, x = tonumber(a), y = tonumber(b), z = tonumber(c), h = tonumber(h) }
            end
            p.by = p.spots
            out[#out + 1], out[id] = p, p
        end
    end
    return out
end

G.pack, G.unpack, G.swapped, G.NONE, G.decode = Store.pack, Store.unpack, Store.swapped, Store.NONE, Store.decode

-- THE GARAGES ----------------------------------------------------------------------------------------------------------------------
G.SAY = {
    not_ready = "One moment, then try again.", no_native = "Garages need VISE 1.0 or newer.",
    broken = "The garages of this save cannot be read. Nothing is written over them. Try to load the save again.",
    not_home = "Buy the home of this garage first.", owned = "You already have it.", not_owned = "Buy the garage first.",
    full_room = "Every place here is taken. Look at your other garages.", no_bay = "This garage has no workshop bay. Draw one in VCL Studio, or buy the stations one by one.", save_failed = "The game could not save. Nothing was changed. Try again in a moment.",
    no_place = "The garage is full. Buy one more place in My Garages, or move a car.", taken = "This place is not free. Pick another one, or swap the two cars in My Garages.", save_full = "The save has no room for another car. Let one go first.",
    save_wait = "No room for one more car yet. Save, then start the game again: there will be room.",
    lost_look = "A car has lost its look and comes back plain. Put the files of the garages back to find it again.",
    mission = "Not during a mission. Finish it first.", story = "This car belongs to the story. It cannot be kept.",
    foreign = "The game cannot make this vehicle again. It cannot be kept.", big = "This vehicle is too big for the place. Try a bigger one.", tight = "The car on the next place leaves too little room. Try another place.",
    parts = "The game does not know some parts of this car. It cannot be kept.", unread = "This car cannot be read. It was not kept. Try again in a moment.",
    proving = "A car of another mod. Stay here: a copy is tried first.", unproved = "The game does not make this car again as it is. It was not kept.",
    wreck = "This car is too damaged. It was not kept. Repair it first.", people = "Somebody is in the car. Wait until it is empty.", inside = "Get out of the car first.",
    away = "The car is not here. Go to the garage first.", here = "The car is already there.", none = "This car is not in your garages.",
    same_place = "This is already its place.", unavailable = "Vehicle unavailable - required model or mod missing.",
    unread_cars = "Some of your cars cannot be read now. Load the save again first.", reserved = "This place is kept for a tenant. Pick another one.",
    station = "Buy this station first: My Garages, Purchase Upgrade.", no_rims = "The game has no other rims for this car.", wait = "One moment: the car is not ready yet.", trying = "You are trying a look on this car. Keep it or put it back first.",
    refused = "This car does not take it. It has its own look again. Nothing was paid.", color = "This car cannot take that color. Nothing was paid. Try another one.", same = "Pick something else first.",
    damage = "Damage stays until you repair the car. The shape of the dents is not remembered.",
}
G.STATUS = { ["in"] = "On its place", kept = "Kept. It is there when you come near.", making = "Coming", blocked = "Something stands on its place", out = "Out",
    unavailable = G.SAY.unavailable, homeless = "Its place is gone. Move it to another garage." }
function G.say(code) return G.SAY[code] or require("vcl_pay").say(code) end

-- o: core ; stores { of G.SAVE_NAMES, in this order } or store (the first alone) ; pay() -> vcl_pay or nil ; port (vcl_garage_port) ;
--   vault (optional): vcl_garage_vault, the looks outside the save ; seed (see Store.new) ; parkings() -> { parking... } (optional, see _survey) ; notes { get(), set(table) }: what is kept outside the saves ; log(line) ; say(text) ;
--   hint(text or nil, x, y, z) ; busy() -> a menu is open ; text (optional): other places than G.TEXT
function G.new(o)
    local self = setmetatable({}, G)
    self.o, self.core, self.port = o, o.core, o.port
    self.log = function(line) (o.log or function() end)("VCL|GARAGE|" .. line) end
    self.store = Store.new(o.stores or { o.store }, self.log, { vault = o.vault, seed = o.seed, paint = function(items, model) return self:_paint(items, model) end })
    self.list, self.parks, self.told = G.places_of(o.text), {}, nil
    self.d, self.live, self.orphans, self.clock, self.look, self.gen, self.quiet = nil, {}, {}, 0, 0, nil, 0
    self.later = {}                                         -- [block] = true: to be written again
    self.undo = {}                                          -- uid -> true: it went away with a preview on
    self.seat = {}                                          -- since when he sits at the wheel
    self.grace = {}                                         -- uid -> seconds he has been near its empty place
    self.off, self.line, self.lined, self.turns, self.slow0, self.reads0 = {}, {}, {}, 0, o.port.slow, o.port.reads   -- uid -> what waits for the next tick ; in which order: see _turn
    return self
end

-- The part that gives a car its color, packed, or "": all that is left of its look when the vault is lost (vcl_garage_store).
function G:_paint(items)
    local first, second, found = self.port.coat(1), self.port.coat(2), nil
    for _, i in ipairs(G.unpack(items) or {}) do
        local slot = self.port.slot(i)
        if slot == first then return G.pack({ i }) elseif slot == second then found = found or i end
    end
    return found and G.pack({ found }) or ""
end

function G:ready() return self.d ~= nil and self.gen == self.core.gen and self.core.ready == true and not self.core.readonly end
function G:_owned(id) return id == "own" or type(id) == "string" and self.core.state.owned[id] ~= nil and self.core.state.owned[id] ~= false end

-- THE PARKINGS, as they are told: { id, name, kind, level, homes = { ids }, spots = { { n, x, y, z, h, w, l, t }... }, included, premium or
-- price_place, alone, price, standing }. Asked for at each look ; read again when the table, or the list of places of one, is another.
-- `standing` is read as it is now.
local function good(p)
    return type(p) == "table" and type(p.id) == "string" and #p.id <= 32 and string.match(p.id, "^%l[%l%d_%.%-]*$") ~= nil and type(p.spots) == "table"
end
function G:_survey()
    if not self.o.parkings then return end
    local ok, list = pcall(self.o.parkings)
    if not ok or type(list) ~= "table" then return end
    local same = list == self.told
    for i, p in ipairs(list) do
        local q = self.parks[i]
        if not q or q.raw ~= p or q.raw_spots ~= p.spots or q.count ~= #p.spots or q.raw_homes ~= p.homes then same = false end
    end
    if same and #self.parks == #list then return end
    local out = {}
    for _, p in ipairs(list) do
        if good(p) and not self.list[p.id] and not out[p.id] then
            local q = { id = p.id, name = type(p.name) == "string" and p.name or "Parking", kind = p.kind, level = p.level, park = true, raw = p, raw_spots = p.spots, raw_homes = p.homes, count = #p.spots,
                homes = type(p.homes) == "table" and p.homes or {}, alone = p.alone == true, spots = {}, by = {} }
            q.included = type(p.included) == "number" and p.included >= 0 and math.floor(p.included) or q.alone and 0 or 1
            q.more = (p.premium == true or p.price_place == G.PRICE.premium) and G.PRICE.premium or G.PRICE.residential
            if q.alone then q.price = min(G.ALONE[2], max(G.ALONE[1], math.floor(tonumber(p.price) or G.ALONE[2]))) end
            for _, s in ipairs(p.spots) do
                if type(s) == "table" and type(s.n) == "number" and s.n >= 1 and s.n % 1 == 0 and not q.by[s.n] and type(s.x) == "number" and type(s.y) == "number" and type(s.z) == "number" then
                    local t = { n = s.n, x = s.x, y = s.y, z = s.z, h = s.h or 0, w = s.w or 2.6, l = s.l or 5.2, t = s.t, near = s.near }
                    q.spots[#q.spots + 1], q.by[s.n] = t, t
                end
            end
            table.sort(q.spots, function(a, b) return a.n < b.n end)
            out[#out + 1], out[q.id] = q, q
        end
    end
    self.parks, self.told = out, list
end
-- A garage by its id: a driveway or a parking ; nil when nobody tells of it now.
function G:place(id) return self.list[id] or self.parks[id] end
local function standing(p) return not p.park or p.raw.standing == true end

-- The home of a driveway, when the player owns it: its id and its name. A home is told by its front door.
function G:_at(p, id)
    local e = self.core.index[id]
    local at = e and e.entry
    return type(at) == "table" and type(at.x) == "number" and (at.x - p.x) ^ 2 + (at.y - p.y) ^ 2 < 9 and abs((at.z or p.z) - p.z) < 3
end
local function name_of(self, id) local e = self.core.index[id] return e and e.name or id end
function G:home(p)
    if type(p) == "string" then p = self:place(p) end
    if not p then return nil end
    if p.park then
        for _, id in ipairs(p.homes) do if self:_owned(id) then return id, name_of(self, id) end end
        return nil
    end
    for id in pairs(self.core.state.owned) do if self:_at(p, id) then return id, name_of(self, id) end end
    return nil
end
function G:place_of(id)
    for _, p in ipairs(self.list) do if self:_at(p, id) then return p end end
    return nil
end

-- Read only. Without a place: all of them.
function G:cars(place)
    local out = {}
    for _, c in ipairs(self.d and self.d.cars or {}) do if place == nil or c.place == place then out[#out + 1] = c end end
    return out
end
function G:car(uid)
    for _, c in ipairs(self.d and self.d.cars or {}) do if c.uid == uid then return c end end
    return nil
end
-- Where this car stands, or nil: its garage, or the number of its place, is not there (any more), or another car has it.
-- (a vehicle longer than its place stands a little back from the wall: x, y are its middle then)
function G.back(p, s, l)
    if not s or not p.park or not l or not s.l or l <= s.l then return s end
    local k, out = (l - s.l) / 2, table.clone(s)
    out.x, out.y = s.x + math.sin(s.h or 0) * k, s.y - math.cos(s.h or 0) * k
    return out
end
function G:spot(c)
    local p = self:place(c.place)
    local s = p and not c.clash and p.by[c.spot] or nil
    if not s or not p.park then return s end
    self.backs = self.backs or setmetatable({}, { __mode = "k" })
    local b = self.backs[c]
    if not b or b.s ~= s or b.size ~= c.size then
        local _, l = self:_size(c)
        b = { s = s, size = c.size, out = G.back(p, s, l) }
        if l then self.backs[c] = b end
    end
    return b.out
end

-- Is place n of this garage his? (Its owner is a home he has, or "own".)
function G:_his(p, n)
    local g = self.d.garages[p.id]
    if not g or not p.by[n] then return false end
    if p.park then return g.own ~= nil and self:_owned(g.own[n]) end
    return n <= g.places and self:home(p) ~= nil
end
function G:has(place, what)
    local g = self.d and self.d.garages[place]
    return g ~= nil and g[what] == true and (what ~= "workshop" or self:_shop(self:place(place)) ~= nil)
end

-- Does a vehicle of this size (metres) go in that place? An unknown size does.
local function fits(p, s, w, l, h)
    if not w then return true end
    if h > G.SIZE.h then return false end
    if p.park then return w <= s.w + G.WIDE and l <= s.l + G.OVER end
    return w <= G.SIZE.w and l <= G.SIZE.l
end
local function size_text(w, l, h) return w and string.format("%d.%d.%d", math.floor(w * 100 + 0.5), math.floor(l * 100 + 0.5), math.floor(h * 100 + 0.5)) or "" end
function G:_size(c)
    local w, l, h = string.match(c.size or "", "^(%d+)%.(%d+)%.(%d+)$")
    if w then return tonumber(w) / 100, tonumber(l) / 100, tonumber(h) / 100 end
    return self.port.size_of(c.model)
end

-- Is there no room for a vehicle w wide on place s beside one v wide on place o?
function G.squeezed(s, o, w, v)
    local dx, dy = o.x - s.x, o.y - s.y
    if dx * dx + dy * dy > 21 then return false end         -- (3.4 m across and 3 along: most are far from there)
    local c, k = math.cos(s.h or 0), math.sin(s.h or 0)
    local across, along = math.abs(dx * c + dy * k), math.abs(dy * c - dx * k)
    return across > 1 and across < 3.4 and along < 3 and max(w, v) > (s.w or 2.5) and (w + v) / 2 > across + 0.05
end
-- The cars on the places against this one leave a vehicle of this width its room: two wide ones do not stand side by side.
-- gone: one more record that does not count, the car that leaves its place for this one.
-- here: the cars of this garage, when the caller has them sorted (see _sorted).
function G:_elbow(p, s, w, but, gone, here)
    if not w then return true end
    for _, q in ipairs(here or self.d.cars) do
        local o = q ~= but and q ~= gone and q.place == p.id and q.spot ~= s.n and p.by[q.spot]
        if o and (o.x - s.x) ^ 2 + (o.y - s.y) ^ 2 < 21 and G.squeezed(s, o, w, (self:_size(q)) or 2.1) then return false end
    end
    return true
end

-- A place of his in this garage that no car has, for a vehicle of this size: n when it is given, the nearest to x, y, z otherwise.
-- Its number and itself ; or nil and why. but: a record that does not count (the car that moves).
-- gone: one that has its place still, and is no neighbour (see _elbow).
function G:_free(p, n, x, y, z, w, l, h, but, gone, here)
    local g = self.d.garages[p.id]
    if not g then return nil, "not_owned" end
    local taken, best, cost, why = {}, nil, nil, "no_place"
    for _, c in ipairs(here or self.d.cars) do if c.place == p.id and c ~= but then taken[c.spot] = true end end
    for i, s in ipairs(n and { p.by[n] } or p.spots) do
        if (n == nil or s.n == n) and self:_his(p, s.n) then
            if taken[s.n] then if n then why = "taken" end
            elseif g.let and g.let[s.n] then if n then why = "reserved" end
            elseif not fits(p, s, w, l, h) then why = "big"
            elseif not self:_elbow(p, s, w, but, gone, here) then why = "tight"
            else
                local d = x and (s.x - x) ^ 2 + (s.y - y) ^ 2 + (s.z - (z or s.z)) ^ 2 or i + (s.near and 100 or 0)
                if not cost or d < cost then best, cost = s, d end
            end
        elseif n and s.n == n then why = "not_owned" end
    end
    if not best then return nil, why end
    return best.n, best
end
function G:free_spot(place, x, y, z)
    local p = self:place(place)
    if not p or not self.d.garages[place] then return nil end
    return self:_free(p, nil, x, y, z)
end

-- SAVE AND LOAD ----------------------------------------------------------------------------------------------------------------------
-- Writes the garages, the places and the order. True, or false and why: then nothing was written.
function G:_write()
    if self.broken or not self.d then return false, "broken" end
    local ok, code = self.store:write(self.d, 1)
    if ok then self.later[1] = nil end
    return ok, code
end
-- Writes one record. was: a copy of it as the save has it, nil for a new one.
function G:_put(c, was)
    if self.broken or not self.d then return false, "broken" end
    local ok, code = self.store:put(self.d, c, was)
    if ok then self.later[c.block] = nil end
    return ok, code
end
local function copy(c)
    local out = {}
    for k, v in pairs(c) do out[k] = v end
    return out
end
local function restore(c, was)
    for k in pairs(c) do if was[k] == nil then c[k] = nil end end
    for k, v in pairs(was) do c[k] = v end
end
-- Changes a record and writes it ; refused, it is as it was.
function G:_set(c, change)
    local was = copy(c)
    for k, v in pairs(change) do c[k] = v end
    c.clash = change.clash
    local ok, code = self:_put(c, was)
    if not ok then restore(c, was) return false, code end
    return true
end
-- In or out, as the car already is: when the save refuses, it is written later.
function G:_now(c, at)
    if c.at == at then return end
    if not self:_set(c, { at = at, clash = c.clash }) then c.at, self.later[c.block] = at, true end
end

-- The handles of the cars, outside the save: a script that is started again finds its cars. "+": made here ; "?": not finished ; "!": it wears what is not paid.
-- With the model and the plate: once the game was closed, the same number may be the car of somebody else.
function G:_note()
    local t = {}
    for uid, l in pairs(self.live) do
        local c = l.e and (self:car(uid) or l.c)
        if c then
            l.c = c
            t["u" .. uid] = self.port.tell(l.e) .. (l.made and (l.step and "?" or "+") or "") .. ((l.mend or self.session and self.session.uid == uid) and "!" or "") .. "|" .. c.model .. "|" .. c.plate
        end
    end
    if self.proof and self.proof.copy then t.proof = self.port.tell(self.proof.copy) .. "?|" .. self.proof.model .. "|" end
    pcall(self.o.notes.set, t)
end

-- Is this point inside the level of the parking p? (A street above it, or below, is not.)
local function inside(p, x, y, z)
    for _, s in ipairs(p.spots) do if abs(z - s.z) < G.LEVEL and (x - s.x) ^ 2 + (y - s.y) ^ 2 < (p.raw and p.raw.round or G.ROUND_LEVEL) ^ 2 then return true end end
    return false
end
-- The number of the parking whose level this point is in: the nearest one. up: of those that stand only.
function G:_level_at(x, y, z, up)
    local best, cost = nil, huge
    for _, p in ipairs(self.parks) do
        if (standing(p) or not up) and inside(p, x, y, z) then
            for _, s in ipairs(p.spots) do
                local d = (x - s.x) ^ 2 + (y - s.y) ^ 2
                if d < cost then best, cost = p.id, d end
            end
        end
    end
    return best
end

function G:_load()
    local d, why = self.store:load(self.core.gen)
    if not d and why == "not_now" then return false end
    self:_survey()
    local old, port = self.live, self.port
    self:_renew()
    if self.proof then self:_unprove() end
    self.grace, self.undo, self.later, self.work, self.off, self.line, self.lined, self.more = {}, {}, {}, nil, {}, {}, {}, nil
    self.gen, self.live, self.broken, self.session, self.sorry = self.core.gen, {}, false, nil, nil
    if not d then
        self.broken = true
        self.log("UNREADABLE|" .. tostring(why))
    end
    self.d = d or { garages = {}, cars = {}, ghosts = {}, top = 0 }
    self.loaded = self.clock
    -- Two cars on one place (blocks of two moments): the first keeps it, the other waits for him to move it.
    local taken = {}
    for _, c in ipairs(self.d.cars) do
        local key = c.place .. ":" .. c.spot
        if taken[key] then c.clash = true self.log("CLASH|" .. c.uid .. "|" .. key) else taken[key] = true end
    end
    -- The cars of before: kept when a record of this save is theirs ; those made here go otherwise, or a copy would stay.
    local ours = {}
    local okN, kept = pcall(self.o.notes.get)
    for _, l in pairs(old) do
        -- (its number may be the car of somebody else by now: the game made its world again)
        if l.e and (not l.c or port.like(l.e, l.c)) then ours[#ours + 1] = l end
        if l.ticket then self:_orphan(l.ticket) end
    end
    for _, n in pairs(okN and type(kept) == "table" and kept or {}) do
        local hex, how, tried, model, text = string.match(tostring(n), "^(%x+)([%+%?]?)(!?)|(%w+)|([^|]*)$")
        local e, known = hex and port.from(hex), false
        if e and not port.same(e, { model = model, plate = how ~= "?" and text or nil }) then e = nil end
        for _, l in ipairs(ours) do if l.e == e then known = true end end
        if e and not known then ours[#ours + 1] = { e = e, made = how ~= "", step = how == "?" and "cut" or nil, tried = tried == "!" } end
    end
    local back = 0
    for _, l in ipairs(ours) do
        if port.exists(l.e) then
            local mine = nil
            for _, c in ipairs(self.d.cars) do if not l.step and not self.live[c.uid] and port.same(l.e, c) then mine = c break end end
            if mine then
                self.live[mine.uid], back = { e = l.e, made = l.made }, back + 1
                -- The script stopped in the middle of a preview: what was not paid comes off. (l.c: still there after another save was loaded. It
                -- may wear, or be repaired of, what this save has not paid)
                if l.tried or l.mend or l.c then self.live[mine.uid].mend = { n = 0 } else self:_lacks(mine) end
                if l.c then self:_as_saved(mine, self.live[mine.uid], l.base) end
                self:_whereabouts(mine, self.live[mine.uid])
            elseif self.broken then self.log("LEFT|a car of ours stays, the save cannot be read")
            elseif l.made and not port.occupied(l.e) then port.delete(l.e)
            else port.free(l.e) end                         -- his own, or somebody sits in it: an ordinary car again
        end
    end
    -- What was in the street when the game was saved is back on its place, unless it is really still there.
    for _, c in ipairs(self.d.cars) do
        if c.at == "o" and not self.live[c.uid] then c.at, self.later[c.block] = "i", true
        elseif not self.live[c.uid] then self.undo[c.uid] = true end        -- (the game saved during a preview: the car it puts back may wear what was not paid)
    end
    for b in pairs(self.store.wipe) do self.later[b] = true end
    self:_note()
    local n = 0
    for _ in pairs(self.d.garages) do n = n + 1 end
    self.quiet = 0
    local bytes = {}
    for b = 1, #self.store.stores do bytes[b] = tostring(self.store.bytes[b] or "-") end
    self.log("LOAD|garages=" .. n .. "|cars=" .. #self.d.cars .. "|found again=" .. back .. "|bytes=" .. table.concat(bytes, "+") .. (self.d.order and "|order=" .. self.d.order.what or ""))
    return true
end
-- Found again on its place without parts of its record: the game had not taken them. Remembered, or parking it again would lose them.
-- on (optional): the parts it lacks, when they were just compared.
function G:_lacks(c, on)
    if c.at ~= "i" then return end
    if not on then on = select(2, self.port.compare(self.live[c.uid].e, G.unpack(c.items))) end
    self:_short(self.live[c.uid], on)
end
-- A car found again that its record says is in, and that is somewhere else. On another place of his: a move was cut, it goes and is made at the
-- new one. In a parking that does not stand: it goes too. Anywhere else, or somebody in it: it is out.
function G:_whereabouts(c, l)
    local s, x, y, z = self:spot(c), self.port.pos(l.e)
    if not x then return end
    l.level = self:_level_at(x, y, z)
    -- Under the town with no floor: it fell while the script was away.
    if self:_fell(c, l, x, y, z) or c.at ~= "i" or s and (x - s.x) ^ 2 + (y - s.y) ^ 2 + (z - s.z) ^ 2 < G.LEFT ^ 2 then return end
    local moved = l.level ~= nil
    for _, list in ipairs({ self.list, self.parks }) do
        for _, p in ipairs(list) do for _, k in ipairs(p.spots) do if (x - k.x) ^ 2 + (y - k.y) ^ 2 + (z - k.z) ^ 2 < 9 then moved = true end end end
    end
    if moved and not self.port.occupied(l.e) then self:_leave(l) else c.at, self.later[c.block] = "o", true end
end

-- WHAT IS BOUGHT ------------------------------------------------------------------------------------------------------------------------
-- (the prices, and whose is a place that is bought: vcl_garage_places)
-- Gives what was paid. Done twice, it is as done once. The record it changed, and that record as it was.
function G:_give(o)
    local p, g = self:place(o.place), self.d.garages[o.place]
    if o.what == "respray" or o.what == "fix" then
        local c = self:car(o.uid)
        if not c then return nil end
        local was = copy(c)
        if o.what == "respray" and self.store:look(c) == "lost" and not c.plain then c.paint = string.sub(o.on, 1, 5)     -- all that is known of it
        elseif o.what == "respray" then c.items = Store.swapped(c.items, o.off, o.on)
        else
            c.state = G.washed(c.state)
            local l = self.live[c.uid]
            if l then l.base, l.fresh = nil, nil end
            if l and l.e and self.port.exists(l.e) then self.port.fix(l.e) end
        end
        return c, was
    elseif o.what == "garage" then
        if not g then
            if tonumber(o.on) then                          -- a garage bought alone: all its places, as many as there were
                g = { places = 0, own = {}, let = {}, rest = "" }
                if p then for _, s in ipairs(p.spots) do g.own[s.n] = "own" end else for n = 1, tonumber(o.on) do g.own[n] = "own" end end
                self.d.garages[o.place] = g
            elseif p then self.d.garages[o.place], self.quiet = { places = p.first, rest = "" }, 0 end
        end
    elseif g then
        if o.what == "workshop" then self:_give_shop(p, g, o)
        elseif o.what ~= "place" then g[o.what] = true
        elseif not g.own then g.places, self.quiet = g.places + 1, 0
        else
            local n = o.uid
            if g.own[n] and p then for _, k in ipairs((self:_nobody(p))) do n = k end end     -- it went to a home of his meanwhile: another one
            g.own[n] = o.on ~= "" and o.on or "own"
        end
    end
    return nil
end
-- What was given is written, then the order is forgotten. False: the save refused, the order stays and is settled later.
function G:_given(o)
    local c, was = self:_give(o)
    -- (the order leaves in the same writing: it takes no room there. Counted with it, what is paid could wait for ever in a save that is almost full)
    self.d.order = nil
    local apart = c and (c.block ~= 1 or not self.store:_room(self.d, c, 1, 0))
    self.d.order = o
    if apart then
        if not self:_put(c, was) then restore(c, was) return false end
        self.d.order = nil
        if not self:_write() then self.later[1] = true end
        return true
    end
    self.d.order = nil
    if c then c.rev = (c.rev or 0) + 1 end
    if not self:_write() then self.later[1] = true end       -- written again by the tick, and the ticket still tells
    return true
end

function G:_order(o, amount, home)
    local pay = self.o.pay()
    if not pay or self.d.order then return false, "not_ready" end           -- (an order that waits is being settled)
    o.ticket = pay:ticket()
    self.d.order = o
    local ok, code = self:_write()
    if not ok then self.d.order = nil return false, code end
    local paid, why = pay:take("garage", home or "", amount, o.what, o.ticket)
    if paid then self:_given(o)
    else
        self.d.order = nil
        if not self:_write() then self.later[1] = true end
    end
    self.log((paid and "BOUGHT|" or "REFUSED|") .. o.place .. "|" .. o.what .. "|" .. amount .. "|" .. tostring(why or "paid"))
    return paid, why
end

function G:able()
    if self.broken then return false, "broken" end
    if not self:ready() then return false, "not_ready" end
    if not self.port.able() then return false, "no_native" end
    return true
end

function G:buy(place, what)
    local ok, code = self:able()
    if not ok then return false, code end
    self:_survey()
    local amount, why = self:price(place, what)
    if not amount then return false, why end
    local p = self:place(place)
    local home = self:_buyer(p)
    if not home then return false, "not_home" end
    local o = { place = place, what = what }
    if p.park and what == "garage" then o.on = tostring(#p.spots)
    elseif p.park and what == "place" then
        local free, wait = self:_nobody(p)
        o.uid, o.on = free[wait + 1], home
    elseif what == "workshop" then
        local mine, free = self:_shop(p)
        if not mine then o.uid, o.on = free, home end
    end
    return self:_order(o, amount, home ~= "own" and home or "")
end

-- An order cut by the end of the game: given when its ticket was taken, forgotten otherwise.
function G:_settle()
    local o, pay = self.d.order, self.o.pay()
    if not pay or pay.gen ~= self.core.gen or pay:to_verify() or self.clock < (self.settle_at or 0) then return end
    local taken = pay:was_taken(o.ticket)
    if taken then
        -- Its car cannot be read in this load: what is paid stays owed until it can.
        if (o.what == "respray" or o.what == "fix") and not self:car(o.uid) and self.store:hidden() then self.settle_at = self.clock + 5 return end
        local c = o.what == "respray" and self:car(o.uid)   -- (its parts are not there yet)
        if c and self.store:look(c) == "wait" or not self:_given(o) then self.settle_at = self.clock + 5 return end
    else
        self.d.order = nil
        if not self:_write() then self.later[1] = true end
    end
    self.log("SETTLED|" .. o.place .. "|" .. o.what .. "|taken=" .. tostring(taken))
end

-- KEEPING A CAR ----------------------------------------------------------------------------------------------------------------------------
function G:uid_of(e)
    for uid, l in pairs(self.live) do if l.e == e then return uid end end
    return nil
end

-- A demand nobody waits for any more: what comes of it is taken away (see tick).
function G:_orphan(ticket) self.orphans[#self.orphans + 1], self.orphan_at = ticket, self.clock end

local function away(ax, ay, az, bx, by, bz) return sqrt((ax - bx) ^ 2 + (ay - by) ^ 2 + (az - bz) ^ 2) end

-- The vehicle `e` stands in a place of this garage: which one it would have (n: only that one) ; its own when it has one there.
-- Or nil, and why when it stands in one that it cannot have.
-- Beside the middle of place s, on the side of x, y: is there a place of his, with no car on it?
function G:_open_side(p, s, x, y)
    local c, k = math.cos(s.h or 0), math.sin(s.h or 0)
    local side = (x - s.x) * c + (y - s.y) * k
    for _, o in ipairs(p.spots) do
        local dx, dy = o.x - s.x, o.y - s.y
        local across, along = dx * c + dy * k, dy * c - dx * k
        if o ~= s and across * side > 0 and abs(across) > 1 and abs(across) < 3.4 and abs(along) < 1 and abs(o.z - s.z) < 1 then
            for _, q in ipairs(self.d.cars) do if q.place == p.id and q.spot == o.n then return false end end
            local let = self.d.garages[p.id] and self.d.garages[p.id].let
            return self:_his(p, o.n) and not (let and let[o.n])
        end
    end
    return false
end
function G:_stands(e, place, n)
    local p = self:place(place)
    local x, y, z = self.port.pos(e)
    if not x or not p or not standing(p) then return nil end
    -- Not between two places: the car of the other one would touch it.
    local w, l, h = self.port.size(e)
    local function on(s)
        if not s or abs(z - s.z) > 2.5 then return false end
        local along, across = self.port.within(s, x, y)
        if not p.park then return along <= G.STAND[1] and across <= G.STAND[2] end
        -- (one place in the whole garage: nobody beside it, and he comes in by the middle of the door)
        if #p.spots == 1 then return along <= G.LONE and across <= G.LONE end
        return along <= max(G.ALONG, (s.l - (l or s.l)) / 2 + 0.4) and across <= max(0.35, (s.w - (w or s.w)) / 2 + 0.3)
    end
    local uid = self:uid_of(e)
    local c = uid and self:car(uid)
    local why = nil
    for _, s in ipairs(p.spots) do
        if (n == nil or s.n == n) and on(s) then
            if c and c.place == place and not c.clash and c.spot == s.n and self:_his(p, s.n) then return s.n, s end
            local ok, code = self:_free(p, s.n, nil, nil, nil, w, l, h, c)
            if ok then return s.n, s end
            why = code
        end
    end
    -- Between two places of his, the other one empty: on the nearest of the two. (Made again later, it stands in the middle of its place.)
    local best, off = nil, G.ASIDE
    for _, s in ipairs(p.park and p.spots or {}) do
        if (n == nil or s.n == n) and abs(z - s.z) <= 2.5 then
            local along, across = self.port.within(s, x, y)
            if across <= off and along <= max(G.ALONG, (s.l - (l or s.l)) / 2 + 0.4) and self:_open_side(p, s, x, y)
                and (c and c.place == place and not c.clash and c.spot == s.n and self:_his(p, s.n) or (self:_free(p, s.n, nil, nil, nil, w, l, h, c))) then best, off = s, across end
        end
    end
    if best then return best.n, best end
    return nil, why
end

-- Keeps the car he sits in, or puts it back on a place. n (optional): that place. Returns true (and "damaged"), or false and why ; nothing
-- changes when it is refused. "proving": a car of another mod is tried first, and kept by the tick if it can be.
function G:park(e, place, n, proved)
    local ok, code = self:able()
    if not ok then return false, code end
    if self.core.job ~= nil then return false, "wait" end      -- (a home is being sold: whose the place is, is known after)
    self:_survey()
    local port, p = self.port, self:place(place)
    if not p or not standing(p) then return false, "not_ready" end
    if not self.d.garages[place] then return false, "not_owned" end
    if not p.park and not self:home(p) then return false, "not_home" end
    if port.mission() then return false, "mission" end
    if self.proof then return false, "proving" end
    local uid = self:uid_of(e)
    if uid and (self.live[uid].mend or self.live[uid].step or self.session and self.session.uid == uid) then return false, "not_ready" end      -- it wears what is not paid
    local strange = false
    if not uid then
        if port.story(e) then return false, "story" end
        if not port.known(e) then
            if not port.road(e) then return false, "foreign" end
            strange = true
        end
    end
    local w, l, h = port.size(e)
    if not w then return false, "unread" end
    local spot, why = self:_stands(e, place, n)
    if not spot and not p.park and why ~= "big" and why ~= "tight" then why = nil end
    if not spot then return false, why or (w > G.SIZE.w or l > G.SIZE.l or h > G.SIZE.h) and "big" or "no_place" end
    if port.dead(e) then return false, "wreck" end
    local c = uid and self:car(uid) or nil
    local text = nil
    if c and self.live[uid].young and c.plate ~= "" then
        if self.live[uid].wrong or port.wrong_plate(e, c) then port.set_plate(e, c) self.live[uid].wrong = nil end
        text = c.plate
    end
    local r, bad = port.look(e, text)
    if not r then return false, bad or "unread" end
    if not uid and not proved and (strange or self:_doubt(e, r.items)) then      -- (vcl_garage_proof)
        self:_twin(e, place, spot, r, strange)
        return false, "proving"
    end
    r.state.engine, r.state.body, r.state.tires = self:_read_wear(uid and self.live[uid] or {}, e, c and c.state)
    local new = { place = place, spot = spot, at = "i", model = r.model, plate = r.plate, ptype = r.ptype, state = r.state, size = size_text(w, l, h) }
    if c then
        -- What could not be put back on it the last time is not lost by reading it again.
        self:_recall(self.live[uid], e, r.items)
        new.items = G.pack(r.items)
        local saved, no = self:_set(c, new)
        if not saved then return false, no end
    else
        if self.store:unread() then return false, "unread_cars" end
        new.items, new.mod, new.uid = G.pack(r.items), strange or nil, (self.d.top or 0) + 1
        c = new
        self.d.cars[#self.d.cars + 1] = c
        local saved, no = self:_put(c, nil)
        if not saved then table.remove(self.d.cars) return false, no end
    end
    port.keep(e)
    if not uid then self.live[c.uid] = { e = e, made = false } end
    self.live[c.uid].hurt, self.live[c.uid].level = nil, p.park and p.id or nil
    self:_note()
    self.log("PARKED|" .. c.uid .. "|" .. place .. "|" .. spot .. "|" .. c.model .. "|parts=" .. #r.items .. "|block=" .. c.block .. "|bytes=" .. tostring(self.store.bytes[c.block]))
    return true, port.hurt(e) and "damaged" or nil
end

-- WHAT HE DOES WITH A CAR ---------------------------------------------------------------------------------------------------------------------------
-- The car of this record, when it is somewhere in the game: itself ; then why it cannot be taken from there now.
function G:_there(uid)
    local l = self.live[uid]
    if not l or not l.e or l.step == "leaving" or not self.port.exists(l.e) then return nil end
    if self.port.mine(l.e) then return l.e, "inside" end
    if self.port.occupied(l.e) then return l.e, "people" end
    return l.e, nil
end
-- Its record says that it is elsewhere now: what there is of it goes. Until the game says it is gone, no other is made.
function G:_leave(l)
    if not l.lost then for uid, k in pairs(self.live) do if k == l then self:_wear(self:car(uid), l) end end end
    l.step, l.t = "leaving", 0
    self.port.delete(l.e)
end
function G:_vanish(uid)
    local l = self.live[uid]
    if not l or l.step == "leaving" then return end
    if l.ticket then self:_orphan(l.ticket) l.ticket = nil end
    if l.e and self.port.exists(l.e) then self:_leave(l) else self.live[uid] = nil end
    self.grace[uid] = nil
    self:_note()
end

-- He gives the car up: it stays in the street, an ordinary car.
function G:let_go(uid)
    local ok, code = self:able()
    if not ok then return false, code end
    local c, l = self:car(uid), self.live[uid]
    if not c then return false, "none" end
    if not l or not l.e or l.step or not self.port.exists(l.e) then return false, "away" end
    local p = self:place(c.place)
    if l.level and p and p.park and not standing(p) then return false, "away" end
    if self.store:hidden() then return false, "unread_cars" end
    if self.session and self.session.uid == uid then self:cancel() end
    local saved, no = self.store:erase(self.d, c)
    if not saved then return false, no end
    self.live[uid] = nil
    self.port.free(l.e)
    self:_note()
    self.log("LET_GO|" .. uid)
    return true
end
-- Erases the record of a car that is not there. For good: who asks for it is asked twice (the pages).
function G:give_up(uid)
    local ok, code = self:able()
    if not ok then return false, code end
    local c = self:car(uid)
    if not c then return false, "none" end
    if self:_there(uid) then return false, "here" end
    if self.store:hidden() then return false, "unread_cars" end
    local saved, no = self.store:erase(self.d, c)
    if not saved then return false, no end
    self:_vanish(uid)
    self.log("GIVEN_UP|" .. uid .. "|" .. c.model)
    return true
end

-- A car he left somewhere, or wrecked, stands on its place again, as it was when it was last parked.
function G:bring_back(uid)
    local ok, code = self:able()
    if not ok then return false, code end
    local c = self:car(uid)
    if not c then return false, "none" end
    if c.at == "i" then return false, "here" end
    local _, why = self:_there(uid)
    if why then return false, why end
    local saved, no = self:_set(c, { at = "i", clash = c.clash })
    if not saved then return false, no end
    self:_vanish(uid)
    self.log("BACK|" .. uid)
    return true
end

-- Where a car can go: one entry for each garage of his with a free place it fits, its own included. but: not on the places of this home.
-- sorted (_sorted): asked for many cars in one tick, the list is gone through once. first: the first place is enough.
-- (seen in game on 30 Dec 2026: with 66 cars, looking for the places of a few of them was more than one tick may take)
function G:_sorted()
    local out = {}
    for _, c in ipairs(self.d.cars) do
        local t = out[c.place]
        if t then t[#t + 1] = c else out[c.place] = { c } end
    end
    return out
end
function G:_targets(c, but, sorted, first)
    local out, w, l, h = {}, self:_size(c)
    sorted = sorted or self:_sorted()
    for _, list in ipairs({ self.list, self.parks }) do
        for _, p in ipairs(list) do
            local g, all = self.d.garages[p.id], {}
            local here = sorted[p.id] or {}
            if g and #here < #p.spots and not (but and not g.own and self:_at(p, but)) then
                local taken = {}
                for _, k in ipairs(here) do taken[k.spot] = true end
                for _, s in ipairs(p.spots) do
                    if not taken[s.n] and not (but and g.own and g.own[s.n] == but) and self:_free(p, s.n, nil, nil, nil, w, l, h, nil, c, here) then
                        all[#all + 1] = s.n
                        if first then return { { place = p.id, name = p.name, n = s.n, all = all } } end
                    end
                end
            end
            if #all > 0 then out[#out + 1] = { place = p.id, name = p.name, n = all[1], all = all } end
        end
    end
    return out
end
function G:targets(uid)
    local c = self:car(uid)
    if not c or not self:ready() or self.broken then return {} end
    return self:_targets(c)
end

-- To another place of his, at any distance. Only the record says where the car is: it is written with its new place, in one block, then what
-- stands at the old one goes, and the new one is made when he is there. n: optional.
function G:transfer(uid, place, n)
    local ok, code = self:able()
    if not ok then return false, code end
    self:_survey()
    local c, p = self:car(uid), self:place(place)
    if not c then return false, "none" end
    if not p then return false, "not_ready" end
    if self.core.job ~= nil then return false, "wait" end
    if self.port.mission() then return false, "mission" end
    if c.place == place and (n == nil or n == c.spot) and self:spot(c) then return false, "same_place" end
    if self.session and self.session.uid == uid then return false, "trying" end
    if self.live[uid] and self.live[uid].mend then return false, "wait" end
    local _, why = self:_there(uid)
    if why then return false, why end
    local w, l, h = self:_size(c)
    local spot, no = self:_free(p, n, nil, nil, nil, w, l, h, c)
    if not spot then return false, no end
    local from = c.place .. ":" .. c.spot
    local saved, bad = self:_set(c, { place = place, spot = spot, at = "i" })
    if not saved then return false, bad end
    self:_vanish(uid)
    self.log("TRANSFER|" .. uid .. "|" .. from .. "|" .. place .. ":" .. spot)
    return true, spot
end
function G:move(uid, n)
    local c = self:car(uid)
    if not c then return false, "none" end
    return self:transfer(uid, c.place, n)
end
-- Empties a place: its car goes to another one of his, in the same garage when there is room. true, and where it went.
function G:free_place(place, n)
    local ok, code = self:able()
    if not ok then return false, code end
    local c = nil
    for _, k in ipairs(self.d.cars) do if k.place == place and k.spot == n and not k.clash then c = k end end
    if not c then return true end
    local to = nil
    for _, t in ipairs(self:_targets(c)) do if not to or t.place == place then to = t end end
    if not to then return false, "no_place" end
    local done, no = self:transfer(c.uid, to.place, to.n)
    if not done then return false, no end
    return true, to.place, to.n
end

-- What to say of a car now: a code of G.STATUS and its text.
function G:status(uid)
    local c, l = self:car(uid), self.live[uid]
    local code = "kept"
    if not c then return "none", G.SAY.none end
    if l and l.e and not l.step then code = c.at == "o" and "out" or "in"
    elseif self.port.available(c.model) == false then code = self:_late(uid) and "late" or "unavailable"
    elseif self.changed[uid] == "big" or self.changed[uid] == "kind" then code = "changed"
    elseif c.at == "o" then code = "out"
    elseif not self:spot(c) then code = "homeless"
    elseif l and l.step == "wait" then code = l.taken and "blocked" or "kept"
    elseif l then code = "making" end
    return code, G.STATUS[code]
end

-- Was a plate read or written in this tick already? Then not another one: it waits for the next tick (see port.slow).
function G:_slow() return self.port.slow ~= self.slow0 end
-- The same, or the parts of a car: slow to read too, but the key does not wait for that.
function G:_heavy() return self:_slow() or self.port.reads ~= self.reads0 end
-- One after the other, who asked first before the others, and G.TURNS in a tick (their parts are read, and there may be a hundred of them). Not his
-- turn: this car is looked at again in the next tick.
G.TURNS = 2
function G:_turn(uid, dt)
    local line = self.line
    if not self:_heavy() and self.turns < G.TURNS and (line[1] == nil or line[1] == uid) then
        table.remove(line, 1)
        self.turns, self.lined[uid] = self.turns + 1, nil
        return true
    end
    self.off[uid] = dt or 0
    if not self.lined[uid] then line[#line + 1], self.lined[uid] = uid, true end
    return false
end

-- THE CARS ON THEIR PLACES ----------------------------------------------------------------------------------------------------------------------
-- One car being made from its record: model, making, dressing, checking. The player never sees it before it is done.
function G:_make(c, l, dt)
    local port, s = self.port, l.to or self:spot(c)         -- (to: beside him, in the street, see vcl_garage_rescue)
    l.t = (l.t or 0) + dt
    if l.step == "leaving" then
        if not port.exists(l.e) then self.live[c.uid] = nil self:_note()
        elseif l.t > 3 then
            if port.occupied(l.e) then self.live[c.uid] = { e = l.e, made = l.made } self:_now(c, "o")       -- somebody got in meanwhile: it is theirs to drive
            else l.t = 0 port.delete(l.e) end
        end
    elseif l.step == "wait" then                            -- a try that failed, or a place something stands on
        if l.t > ((l.taken or self.absent[c.uid] and self:_late(c.uid)) and G.SOON or G.RETRY) then self.live[c.uid] = nil end
    elseif not s then self:_vanish(c.uid)                   -- its place went away meanwhile
    elseif l.step == "model" then
        if port.load(c.model) then
            if not port.clear(s) then l.step, l.t, l.taken = "wait", 0, true return end
            l.ticket = port.make(c.model, s.x, s.y, s.z + 0.6, s.h)
            l.step, l.t = l.ticket and "making" or "wait", 0
        elseif l.t > G.MODEL then
            l.step, l.t = "wait", 0
            self.log("MAKE|" .. c.uid .. "|the model did not load")
        end
    elseif l.step == "making" then                          -- as long as the game has not answered, nothing else is asked of it
        local state, e = port.made(l.ticket)
        if state == "ready" then
            l.ticket, l.e, l.made, l.step, l.t = nil, e, true, "settle", 0
            port.keep(e)
            port.hide(e, true)
            self:_note()
        elseif state == "failed" then
            l.ticket, l.step, l.t = nil, "wait", 0
            self.log("MAKE|" .. c.uid .. "|the game refused")
        elseif l.t > G.ANSWER then                          -- should it come after all, it goes (see tick)
            self:_orphan(l.ticket)
            l.ticket, l.step, l.t = nil, "wait", 0
            self.log("MAKE|" .. c.uid .. "|no answer")
        end
    elseif not port.exists(l.e) then
        self.live[c.uid] = nil
        self:_note()
    elseif l.step == "settle" and l.t >= 0.3 and self:_kitted(c, l) then l.t = -0.5      -- first its kit, then its parts, once they are there
    elseif l.step == "settle" then
        if l.t < 0.3 or self:_heavy() or self.store:look(c) == "wait" then return end       -- (its parts are slow to read too)
        l.want = G.unpack(c.items)
        l.off, l.on = port.compare(l.e, l.want)
        if c.lost and l.off then l.off = {} end             -- nobody knows its parts: it keeps those it was made with
        if l.off then l.step, l.t = "dress", 0 elseif l.t > 5 then self:_leave(l) end
    elseif l.step == "dress" then
        for _ = 1, G.BATCH do
            local i = table.remove(l.off)
            if i then port.take_off(l.e, i) else
                i = table.remove(l.on, 1)                   -- in the order of the record: the kind of a paint, then its color
                if not i then l.step, l.t, l.round = "check", 0, 0 return end
                port.put(l.e, i)
            end
        end
    elseif l.step == "check" and l.t >= (l.round == 0 and 0.2 or G.PAUSE) then
        if self:_heavy() then return end
        l.t, l.round = 0, l.round + 1
        local off, on, all = port.compare(l.e, l.want)
        if not off and l.round < G.ROUNDS then return end
        off, on = off or {}, on or not off and l.want or {}     -- (never read: all of it stays remembered)
        if c.lost then off, all = {}, #on end
        if (all or #on) > 0 and l.round < G.ROUNDS then
            for i = 1, min(#on, G.BATCH) do port.put(l.e, on[i]) end
            for i = 1, min(#off, G.BATCH) do port.take_off(l.e, off[i]) end
            return
        end
        l.lack = #on > 0 and on or nil                      -- the record stays as it is: it remembers what the game did not take
        l.step, l.t, l.left = "plate", 0, all
    elseif l.step == "plate" then                           -- (alone in its tick, see port.slow)
        if not self:_turn(c.uid) then return end
        port.set_plate(l.e, c)
        l.step = "last"
    elseif l.step == "last" then
        port.finish(l.e, c)
        port.hide(l.e, false)
        self:_wound(c, l)
        l.step, l.want, l.off, l.on, l.young, l.right, l.next = nil, nil, nil, nil, G.YOUNG, 0, nil
        self:_note()
        self.undo[c.uid] = nil                              -- a new one, made from the record
        self:_rebuilt(c, l)
        self.log("REBUILT|" .. c.uid .. "|rounds=" .. l.round .. "|missing=" .. (l.lack and #l.lack or 0) .. "|differences=" .. tostring(l.left))
    end
end

-- The level of a parking goes away, and its floor with it: his cars that are inside go first, each one written on its place before.
-- True when none is left ; false and "people" when somebody sits in one.
function G:_empty_level(p)
    local left, why = false, nil
    for _, c in ipairs(self.d.cars) do
        local l = self.live[c.uid]
        if l and l.step and l.step ~= "leaving" and not l.to and c.place == p.id then self:_vanish(c.uid) l = self.live[c.uid] end
        local there = l and l.e and self.port.exists(l.e)
        local x, y, z = nil, nil, nil
        if there then x, y, z = self.port.pos(l.e) end
        if there and not l.level and x then l.level = self:_level_at(x, y, z) end       -- one that was just made
        if there and l.level == p.id then
            if l.step == "leaving" then left = true
            elseif not x or not inside(p, x, y, z) then l.level = nil
            elseif self.port.occupied(l.e) then left, why = true, "people"
            else
                left = true
                if self.session and self.session.uid == c.uid then self:cancel() end
                -- (the floor goes whatever the save says: refused, it is written later)
                if c.at ~= "i" and c.place ~= p.id and self.o.say then self.o.say("Your car went back to its place" .. (self:place(c.place) and " at " .. self:place(c.place).name or "") .. ".") end
                self:_now(c, "i")
                self:_vanish(c.uid)
            end
        end
    end
    if self.proof and self.proof.place == p.id then self:_unprove() if self.o.say then self.o.say(G.SAY.wait) end end
    -- A car still asked for may come at any moment, and would fall.
    if #self.orphans > 0 and self.clock - (self.orphan_at or 0) < G.MODEL then left = true end
    return not left, why
end
function G:settled(place)
    if not self:ready() or self.broken then return true end
    self:_survey()
    local p = self:place(place)
    if not p or not p.park then return true end
    if standing(p) then return false, "standing" end
    return self:_empty_level(p)
end

function G:_keep(c, dt, mx, my, mz)
    local port, l, s = self.port, self.live[c.uid], self:spot(c)
    local p = self:place(c.place)
    if l and l.step then
        if p and not standing(p) and l.step ~= "leaving" and not l.to then return self:_vanish(c.uid) end
        return self:_make(c, l, dt)
    end
    if l and l.e and not port.exists(l.e) then              -- the game took it away: it is on its place again
        self.live[c.uid], l = nil, nil
        self:_note()
        if c.at == "o" then c.at, self.later[c.block] = "i", true end
        return
    end
    if l and l.e then
        if l.young then
            l.young = l.young - dt
            -- (each reading stops the picture for 30 to 57 ms: few of them, close together at first, the game gives it another one twice)
            l.next = (l.next or G.PLATE[1]) - dt
            if dt > 0 and not l.wrong and (l.next <= 0 or l.young <= 0) then l.ask = true end
            if l.wrong and self:_turn(c.uid) then
                l.wrong, l.puts = nil, (l.puts or 0) + 1
                if l.puts > G.PLATES[1] then l.next = G.PLATES[2] l.young = max(l.young, l.next + 1) end
                port.set_plate(l.e, c)
                self.log("PLATE|" .. c.uid .. "|put back")
            elseif l.ask and not l.wrong and self:_turn(c.uid) then
                l.ask = nil
                l.wrong = port.wrong_plate(l.e, c) or nil
                l.right = l.wrong and 1 or (l.right or 0) + 1
                l.next = G.PLATE[l.right + 1] or huge
                if l.wrong and (l.puts or 0) >= G.PLATES[3] then
                    l.wrong, l.young, l.next = nil, nil, nil
                    self.log("PLATE|" .. c.uid .. "|the game keeps its own")
                    return
                end
                if l.wrong then self:_turn(c.uid) end
            end
            if l.young <= 0 and not l.wrong and not l.ask then l.young, l.next = nil, nil end
            if dt == 0 then return end                      -- (that tick was for its plate only)
        end
        if l.mend then self:_mend(c.uid, l) end
        if c.lost and not c.plain and not l.step then
            local now = port.parts(l.e)
            if now then self.store:plain(c, G.pack(now)) end
            if not self.sorry then self.sorry = true if self.o.say then self.o.say(G.SAY.lost_look) end end
        end
        self:_wears(c, l, dt)
        if l.step then return end
        local mine = port.mine(l.e)
        if mine then port.his(l.e) end
        local x, y, z = port.pos(l.e)
        if not x then return end
        if self:_fell(c, l, x, y, z) then return end
        local old = l.level and self:place(l.level)
        l.level = self:_level_at(x, y, z, true) or old and inside(old, x, y, z) and old.id or nil      -- one that goes away keeps its cars until they are settled
        if c.at ~= "i" or not s then return end
        local off, he = away(x, y, z, s.x, s.y, s.z), away(x, y, z, mx, my, mz)
        if port.dead(l.e) then                              -- burnt on its place: made again from its record
            if away(mx, my, mz, s.x, s.y, s.z) > 30 and not port.occupied(l.e) then self:_leave(l) end
        elseif off > G.LEFT then
            if not mine and he > 30 and not port.occupied(l.e) then return self:_vanish(c.uid) end     -- it was pushed away, he is far: on its place again
            self.log("OUT|" .. c.uid)
            self:_now(c, "o")
        elseif not mine and not p.park and he > G.FAR and l.made and not port.occupied(l.e) then self:_leave(l) end
        return
    end
    if not s or p.raw and p.raw.wet then return end         -- a place nobody tells of: the record waits
    local close = away(mx, my, mz, s.x, s.y, s.z)
    if p.park then close = standing(p) and inside(p, mx, my, mz) and 0 or standing(p) and abs(mz - s.z) < G.LEVEL and close or huge end
    if c.at == "i" and close < G.NEAR and port.able() then
        if not self:_turn(c.uid, dt) or self.store:look(c) == "wait" then return end
        -- Is it here already? On its place, with its model, its plate and its parts.
        local e, sure, lack = port.find(c, s.x, s.y, s.z, G.unpack(c.items))
        if e and not self:uid_of(e) then
            self.live[c.uid] = { e = e, made = false, mend = self.undo[c.uid] and { n = 0 } or nil }
            self.undo[c.uid] = nil
            if not self.live[c.uid].mend then self:_lacks(c, lack) end
            port.keep(e)
            self:_note()
            self.log("FOUND|" .. c.uid)
        elseif sure and self.making < G.AT_ONCE and port.clear(s) and (not self.o.room or self.o.room()) then
            local g = (self.grace[c.uid] or 0) + dt
            self.grace[c.uid] = g
            if g >= (p.park and 0 or G.GRACE) then
                self.grace[c.uid] = nil
                if not self:_modelled(c, s) then self.live[c.uid] = { step = "wait", t = 0 }
                else self.live[c.uid], self.making = { step = "model", t = 0 }, self.making + 1 end
            end
        end
    else self.grace[c.uid] = nil end
end

-- A car of his that the game put back where he had left it (see P.kept): it is his car again, wherever it stands. Never two of them: the one
-- made here meanwhile goes, or, when that one is in use, the one found.
function G:_strays()
    local port = self.port
    if #self.d.cars == 0 or not port.able() then return end
    -- (the plate and the parts are slow to read: a car that was no record of his is looked at again less and less often)
    -- One car a tick is read: the others of this round are for the next ticks.
    local was, now = self.others or {}, {}
    self.others = now
    if not self.more then self.round = (self.round or 0) + 1 end
    self.more = nil
    for _, e in ipairs(port.around(self:_reach()) or {}) do
        local o = was[e] or { n = 0, at = 0 }
        now[e] = o
        local due = self.clock >= o.at and o.round ~= self.round and not self:uid_of(e) and not (self.proof and (self.proof.copy == e or self.proof.e == e)) and not port.dead(e)
            and (port.kept(e) or self.clock < (self.loaded or -99) + G.ADOPT and port.mine(e))
        if due and self:_slow() then self.more = true
        elseif due then
            o.n, o.round = o.n + 1, self.round
            o.at = o.n > 2 and self.clock + min(G.SELDOM, G.STRAY * 2 ^ (o.n - 2)) - 0.1 or 0
            local seen, like, n, all = {}, {}, 0, {}                 -- (there may be a hundred cars: the model of this one is asked once, and past a few of its kind its plate first)
            for _, c in ipairs(self.d.cars) do
                if like[c.model] == nil then like[c.model] = port.like(e, c) end
                if like[c.model] then
                    n = n + 1
                    if n == 4 and seen.plate == nil then seen.plate = port.plate(e) or false end
                end
                if like[c.model] and (n < 4 or c.plate == nil or port.bare(seen.plate) == port.bare(c.plate)) and self.store:look(c) ~= "wait" and port.is(e, c, G.unpack(c.items), seen) then all[#all + 1] = c end
            end
            -- (two cars alike: the one that has no body yet)
            for i, c in ipairs(all) do if not self.live[c.uid] then all[1], all[i] = c, all[1] break end end
            for _, c in ipairs(all) do
                local s, l = self:spot(c), self.live[c.uid]
                do
                    now[e] = nil                            -- his: looked at each time until it is settled
                    local x, y, z = port.pos(e)
                    local used = l and l.e and port.exists(l.e) and (not l.made or port.occupied(l.e) or self.session and self.session.uid == c.uid)
                    if l and l.step == "leaving" then       -- it goes already: next time
                    elseif used then
                        if not port.occupied(e) then port.delete(e) self.log("DOUBLE|" .. c.uid .. "|the one found goes") end
                    elseif x then
                        if l and l.ticket then self:_orphan(l.ticket) end
                        if l and l.e then port.delete(l.e) self.log("DOUBLE|" .. c.uid .. "|the one made goes") end
                        self.live[c.uid] = { e = e, made = false, mend = self.undo[c.uid] and { n = 0 } or nil }
                        if not port.kept(e) then port.keep(e) end      -- (an ordinary car for the game: it would take it away)
                        self.undo[c.uid] = nil
                        local off = s and away(x, y, z, s.x, s.y, s.z) or huge
                        self:_now(c, off > G.LEFT and "o" or "i")
                        self:_note()
                        self.log(string.format("BACK|%d|%s|%.0f m from its place", c.uid, c.at, min(off, 99999)))
                    end
                    break
                end
            end
        end
    end
end

-- What is told once a car was asked to be kept.
function G:_said(ok, code)
    if not self.o.say then return end
    self.o.say(ok and (code == "damaged" and "The car is in your garage. Its damage stays until you repair it."
        or "The car is in your garage. Save your game to keep it.") or G.say(code))
end
-- The line of the key: he sits at the wheel, stopped in a place of a garage of his.
function G:_prompt(pressed)
    local line, x, y, z = nil, nil, nil, nil
    local e = not (self.o.busy and self.o.busy()) and not self.proof and self.port.driving() or nil
    -- (somebody still pulls at the door, or he has just got in: vcl_parking_guard)
    if not require("vcl_parking_guard").held(self.seat, self.clock, e, e and self.port.calm and self.port.calm()) then e = nil end
    if e and self.port.still(e) then
        local mx, my, mz = self.port.me()
        local ids = {}
        for id in pairs(self.d.garages) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, id in ipairs(ids) do
            local p = self:place(id)
            local near = p and mx and (p.park and standing(p) and inside(p, mx, my, mz) or not p.park and away(mx, my, mz, p.x, p.y, p.z) < G.DOOR and self:home(p))
            if near and not line then
                local uid = self:uid_of(e)
                local c = uid and self:car(uid)
                local n, s = self:_stands(e, id)
                if n and not (c and c.at == "i" and c.place == id and c.spot == n and not c.clash) then
                    line, x, y, z = c and "E   Put the car back" or self:_asked(e) and "E   Keep it anyway" or "E   Keep this car here", s.x, s.y, s.z + 1.6
                    if pressed then
                        local ok, code = self:park(e, id, n, self:_agreed(e))
                        self.log("PARK|" .. id .. "|" .. (ok and "yes" or tostring(code)))
                        self:_said(ok, code)
                        if ok then line = nil end
                    end
                elseif not n and p.park and (s == "not_owned" or s == "taken" or s == "reserved" or s == "big" or s == "tight") then
                    line = s == "not_owned" and (self:bays(id)[self:_bay_under(e, p)] or {}).state == "sale" and "This place is for sale. See My Garages." or s == "not_owned" and "This place is not yours." or G.SAY[s]
                elseif not n and not c and not self:free_spot(id) and away(mx, my, mz, p.spots[1].x, p.spots[1].y, p.spots[1].z) < 6 then
                    line = G.SAY.no_place
                end
            end
        end
    end
    if not line and e then line, x, y, z = self:_way(e) end
    if self.o.hint then self.o.hint(line, x, y, z) end
end
-- Which way the car has to go, as its driver sees it. Far from the place: the side it is on ("" when it is in front, where the text stands
-- over it). Nearly on it, and still: the last push ; "" when it moves or stands across the place.
function G:_nudge(e, s)
    local x, y, _, h = self.port.pos(e)
    if not x or not h then return "" end
    local dx, dy = s.x - x, s.y - y
    local ahead, right = dy * math.cos(h) - dx * math.sin(h), dx * math.cos(h) + dy * math.sin(h)
    if abs(ahead) > 3 or abs(right) > 2 then
        if ahead < 0 and -ahead >= abs(right) then return " (behind you)" end
        if abs(right) > ahead then return right > 0 and " (on your right)" or " (on your left)" end
        return ""
    end
    if not self.port.still(e) or abs(math.sin(h - s.h)) > 0.5 then return "" end
    if abs(right) >= abs(ahead) then return right > 0 and " (more to the right)" or " (more to the left)" end
    return ahead > 0 and " (further forward)" or " (back a little)"
end
-- At the wheel in a parking of his: which place is his, shown over it, until he stands on it. Looked for twice a second.
function G:_way(e)
    local mx, my, mz = self.port.me()
    local w = self.way
    if not w or w.e ~= e or self.clock - w.at >= 0.5 or self.clock < w.at then
        w = { e = e, at = self.clock }
        self.way = w
        for id in pairs(self.d.garages) do
            local p = self:place(id)
            if mx and p and p.park and standing(p) and inside(p, mx, my, mz) and not self:_stands(e, id) then
                local n = self:_beside(e, p) or self:room_for(e, id)
                local s = n and p.by[n]
                if s then w.text, w.x, w.y, w.z = "Your place: " .. n .. self:_nudge(e, s), s.x, s.y, s.z + 1.2 end
            end
        end
    end
    return w.text, w.x, w.y, w.z
end
-- The place of his, free and wide enough, that the car is nearly on: the nearest one within G.BESIDE. nil when there is none, or when
-- the car already has its place here.
function G:_beside(e, p)
    local x, y, z = self.port.pos(e)
    local uid = self:uid_of(e)
    local c = uid and self:car(uid)
    if not x or c and c.place == p.id and self:spot(c) and self:_his(p, c.spot) then return nil end
    local w, l, h = self.port.size(e)
    local best, cost = nil, G.BESIDE ^ 2
    for _, s in ipairs(p.spots) do
        local d = (s.x - x) ^ 2 + (s.y - y) ^ 2
        if d < cost and abs(z - s.z) < 2.5 and self:_free(p, s.n, nil, nil, nil, w, l, h, c) then best, cost = s.n, d end
    end
    return best
end
function G:_bay_under(e, p)
    local x, y = self.port.pos(e)
    local best, cost = 0, huge
    for _, s in ipairs(p.spots) do
        local d = (s.x - x) ^ 2 + (s.y - y) ^ 2
        if d < cost then best, cost = s.n, d end
    end
    return best
end

-- Every tick. pressed: the key E was pressed in this one.
function G:tick(dt, pressed)
    dt = type(dt) == "number" and dt > 0 and min(dt, 0.5) or 0
    local c = self.core
    if c.ready ~= true or c.readonly then
        if self.o.hint then self.o.hint(nil) end
        -- Core cannot be read: the names of the cars are asked for once, or the saves made now would not have them.
        if c.readonly and self.asked ~= c.gen then self.asked = c.gen self.store:load(c.gen) end
        return
    end
    -- A car asked for before another save was loaded: when it comes, it goes.
    for i = #self.orphans, 1, -1 do
        local o = self.orphans[i]
        if type(o) == "string" then                         -- it came, and was taken away: until the game says so
            if not self.port.exists(o) or self.port.occupied(o) then table.remove(self.orphans, i) else self.port.delete(o) end
        else
            local state, e = self.port.made(o)
            if state == "ready" then self.port.keep(e) self.port.hide(e, true) self.port.delete(e) self.orphans[i], self.orphan_at = e, self.clock
            elseif state ~= "wait" then table.remove(self.orphans, i) end
        end
    end
    if self.gen ~= c.gen then
        if self.session then self:cancel() end
        if not self:_load() then return end
    end
    if self.broken then return end
    self.store:tick(dt, self.d)
    self.clock, self.look, self.quiet = self.clock + dt, self.look - dt, self.quiet - dt
    local slow = self.look <= 0
    self.slow0, self.reads0 = self.port.slow, self.port.reads
    if self.d.order then self:_settle() end
    if slow then self:_survey() self:_claim() end
    if next(self.later) ~= nil and self.clock > (self.again or 0) then
        self.again = self.clock + 5
        for b = 1, #self.store.stores do if self.later[b] and self.store:write(self.d, b) then self.later[b] = nil end end
    end
    if next(self.d.garages) == nil and #self.d.cars == 0 then
        if slow then self.look = G.STEP end
        if self.o.hint then self.o.hint(nil) end
        return
    end
    local mx, my, mz = self.port.me()
    if not mx then return end
    if self.quiet <= 0 then
        self.quiet = G.QUIET
        for id, g in pairs(self.d.garages) do
            for i = 1, self.list[id] and min(g.places, #self.list[id].spots) or 0 do self.port.reserve(self.list[id].spots[i], true) end
        end
    end
    if self.session and not self:_paintable(self.session.uid) then self:cancel() end
    local try = self.session
    if try and try.check then                               -- new wheels: does the car really wear them?
        try.check = try.check + dt
        if try.check >= G.FIT then
            if self:_fits(try) then try.check = nil
            elseif try.check >= G.LATE then
                self.log("PREVIEW|" .. try.uid .. "|refused by the car")
                self:cancel()
                if self.o.say then self.o.say(G.SAY.refused) end
            end
        end
    end
    if self.proof then self:_prove(dt) end
    local since = dt
    if slow then
        since, self.look, self.work = G.STEP, G.STEP, self:tasks()
        for _, p in ipairs(self.parks) do if not standing(p) then self:_empty_level(p) end end
    end
    if self.clock >= (self.roam or 0) then self.roam = self.clock + G.STRAY self:_strays()
    elseif self.more then self:_strays() end
    self.making, self.turns = 0, 0
    for _, l in pairs(self.live) do if l.step and l.step ~= "wait" and l.step ~= "leaving" then self.making = self.making + 1 end end
    for _, car in ipairs(self.d.cars) do
        local l = self.live[car.uid]
        local late = self.off[car.uid]                      -- (what waited for a tick of its own)
        if late then self.off[car.uid] = nil end
        if l and l.step then self:_keep_one(car, dt, mx, my, mz) elseif slow or late then self:_keep_one(car, slow and since + (late or 0) or late, mx, my, mz) end
    end
    pressed = pressed == true or self.key == true           -- (a car is kept in a tick where no other plate was read)
    self.key = pressed and self:_slow()
    self:_prompt(pressed and not self.key)
    if self.line[1] and self.off[self.line[1]] == nil then self.lined[table.remove(self.line, 1)] = nil end      -- (it is gone, or wants nothing any more)
end

-- The script stops: a preview is undone, a car half made is taken away. The others stay where they are, and are noted.
function G:unload()
    pcall(self.cancel, self)
    pcall(self._unprove, self)
    for uid, l in pairs(self.live) do
        if l.e and l.step and l.step ~= "leaving" then pcall(self.port.delete, l.e) self.live[uid] = nil end
    end
    pcall(self._note, self)
    if self.d then
        for id in pairs(self.d.garages) do
            for _, s in ipairs(self.list[id] and self.list[id].spots or {}) do pcall(self.port.reserve, s, false) end
        end
    end
end

require("vcl_garage_proof")(G)
require("vcl_garage_rescue").extend(G)
require("vcl_garage_places")(G)
require("vcl_garage_looks")(G)
require("vcl_garage_wear")(G)
require("vcl_garage_manage")(G)
require("vcl_garage_gear")(G)
return G
