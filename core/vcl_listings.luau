-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL listings: furnished homes for sale at real doors of the map. A new player buys one and lives in it; nothing to build.
-- Every one of them is a home at a door (vcl_remote): a room of ours, reached from the door. There is no second way to
-- make a home nor to pay for one: the home is created at its door, bought through Core, then its plan comes in by the
-- same way as a plan of VCL Studio (vcl_studio_link).
-- The plans are in vcl_listing_<id>.luau, ONE text each (written by tools/build_listings.js), read only for a home that is
-- bought or previewed. The list below is one text too: this module is meant to be loaded when its page is opened.
--
-- What is kept: the record of the home says which listing it is ("sale", see vcl_remote); Core keeps, with the property,
-- the mark "listing" once its furniture is in. A home of a listing that is owned, empty and without the mark gets its
-- furniture: so a game stopped between the purchase and the delivery finishes the work the next time.
-- Common subset of Luau and Lua 5.1.

local G = require("vcl_geometry")
local Remote = require("vcl_remote")
local Methods = require("vcl_methods")

local L = {}
L.MARK = "listing"          -- Core's data of the property: "<id>" once furnished, "<id>?" while it is waited for
L.EVERY = 1                 -- seconds between two looks at what is still to be furnished
L.TRIES = 3                 -- refusals in a row before the player is told (tried again when the save is loaded)

-- id | name | type | place | site | door | w | d | pieces | price | seen in game (1) or not yet (0) | included | about
-- place: the words of the survey (vcl_sites). Prices: about 7300 $ a square metre (vcl_remote), less far from the city, more
-- near the sea and high up; furniture included.
L.TEXT = [[
starter|Starter Home|Small home|Rockridge|at_m1188_831|1|6|6|27|95000|1|Kitchenette, Bathroom|Plain, cheap and yours. A concrete floor and bare corners to make better.
motel|Capri Motel Room|Motel room|Capri|at_m6822_163|2|4.5|7|23|115000|1|Bathroom, Desk|Room 108, upstairs on the gallery. Bed, desk, shower, and nothing to look after.
minimal|Peacock Bay Studio|Studio|Peacock Bay|at_m1439_m1349|1|6.5|6|27|230000|1|Kitchenette, Bathroom|A few good pieces, a wide window and nothing in the way.
havana|Little Havana Apartment|Apartment|Little Cuba|at_m1099_42|1|9|7.5|70|370000|1|Kitchen, Bathroom, Bedroom|Blue walls, warm lamps, a full kitchen and a porch full of life.
suburban|Belville House|House|Belville|at_m1212_2978|1|10|8|49|380000|1|Kitchen, Bathroom, 2 bedrooms|Two bedrooms behind a picket fence, on a quiet new street.
family|Rockridge Family Home|Family home|Rockridge|at_m1040_1112|1|12|9|69|670000|1|Kitchen, Bathroom, 3 bedrooms|A bright living room with a big sofa, and two rooms for the kids.
ocean|Ocean Beach Flat|Apartment|Ocean Beach|at_1912_825|1|10|8|56|730000|1|Kitchen, Bathroom, Bedroom|Sage walls and tall windows, a short walk from the sand.
loft|Downtown Loft|Loft|Downtown|at_m702_m585|1|12|9|88|870000|1|Open kitchen, Bathroom, Workspace|Concrete, dark wood and an open kitchen, with a place to work.
villa|Coral Bay Villa|Villa|Capri|at_m7173_447|1|12|9.5|66|1050000|1|Open kitchen, Bathroom, 2 bedrooms|Light wood, stone and green plants around one long living room.
tower|Bayside Tower Residence|Tower apartment|Bayside|at_m346_852|5|11.5|8.5|98|1100000|1|Kitchen, Bathroom, Bedroom, Office|Past the elevators, high over Bayside: tall windows and an office.
sunset|Sunset Residence|Family home|Bayside|at_m435_1061|1|13|10.5|80|1250000|1|Kitchen, 2 bathrooms, 3 bedrooms|Three bedrooms, a table for six and evening light over the bay.
penthouse|Ocean Drive Penthouse|Penthouse|Washington Beach|at_1698_2281|1|13|10|78|1900000|1|Kitchen, 2 bathrooms, 2 bedrooms|Marble, white walls and wide glass on two sides, high over the beach.
]]

local FIELDS = { "id", "name", "type", "place", "site", "door", "w", "d", "pieces", "price", "seen", "includes", "about" }
local NUMBER = { door = true, w = true, d = true, pieces = true, price = true }

local function row_of(line)
    local h, k = {}, 0
    for cell in (line .. "|"):gmatch("([^|]*)|") do
        k = k + 1
        local name = FIELDS[k]
        if name then h[name] = NUMBER[name] and tonumber(cell) or cell end
    end
    if k ~= #FIELDS then return nil end
    h.verified, h.seen = h.seen == "1", nil
    local parts = {}
    for word in h.includes:gmatch("[^,]+") do parts[#parts + 1] = word:match("^%s*(.-)%s*$") end
    h.includes = parts
    h.method = Methods.LABEL.remote
    return h
end

-- The homes, the cheapest first. which: "verified" (their door was seen in game), "discover" (not yet), nil (all).
-- Always fresh tables: nothing of them is kept here.
function L.list(which)
    local out = {}
    for line in L.TEXT:gmatch("[^\n]+") do
        local h = row_of(line)
        if h and (which == nil or h.verified == (which == "verified")) then out[#out + 1] = h end
    end
    return out
end

-- "kit_<id>": the same home without its address, built on open ground (place = "site" of vcl_remote): see L.kits.
function L.get(id)
    if type(id) ~= "string" then return nil end
    local base = id:match("^kit_([%w_]+)$")
    if base then
        local h = L.get(base)
        if not h then return nil end
        h.id, h.site, h.door, h.place, h.method = id, nil, nil, "Your own ground", Methods.LABEL.standalone
        h.price = math.max(h.price, Remote.price({ w = h.w, d = h.d }))      -- never less than the empty room there
        return h
    end
    for line in L.TEXT:gmatch("[^\n]+") do
        if line:sub(1, #id + 1) == id .. "|" then return row_of(line) end
    end
    return nil
end

function L.price(id)
    local h = L.get(id)
    return h and h.price or nil
end

-- The homes that also make a house on open ground (vcl_plot): what a ready-made room is for the page that builds there
-- ({ key, label, name, w, d }), with its price, its finish and the listing. Bought like any home, then furnished by the desk.
L.KITS = { "starter", "family", "villa", "sunset" }
function L.kits()
    local out = {}
    for i, base in ipairs(L.KITS) do
        local h = L.get("kit_" .. base)
        out[i] = { key = h.id, label = h.type, name = h.name, w = h.w, d = h.d, price = h.price, pieces = h.pieces, about = h.about,
            finish = require("vcl_finishes").clean(L.packed(h.id, h.id).finish), sale = L.sale(h) }
    end
    return out
end

-- What the record of a home keeps of its listing, and the way back: "id;price;w;d".
function L.sale(h) return string.format("%s;%d;%g;%g", h.id, h.price, h.w, h.d) end

-- The plan as it is stored (vcl_pack), for the property `target`: or nil and why. Cheap: its long lists stay texts.
function L.packed(id, target)
    local h = L.get(id)
    if not h then return nil, "unknown" end
    local okT, text = pcall(require, "vcl_listing_" .. (id:match("^kit_([%w_]+)$") or id))
    if not okT or type(text) ~= "string" then return nil, "no_plan" end
    local packed = { packed = 1, format = "vcl-project", version = 2, property = { id = target or ("listing." .. id), name = h.name },
        frame = { x = 0, y = 0, z = 0, heading = 0 }, meta = { app = "VCL" } }
    for key, value in text:gmatch("(%w+)=([^\r\n]*)") do
        if key == "finish" then
            packed.finish = {}
            for k, v in value:gmatch("(%w+):([^,]*)") do packed.finish[k] = v end
        else
            packed[key] = value
        end
    end
    return packed
end

-- The plan as a project, checked: or nil and why. Nothing of it is kept here (the text stays with the module that holds it,
-- a few KiB). It takes a good part of what one callback may do: never two in the same turn.
function L.plan(id, target)
    local packed, bad = L.packed(id, target)
    if not packed then return nil, bad end
    local p = require("vcl_pack").open(packed)
    local ok, why = require("vcl_project").check(p)
    if not ok then return nil, why end
    return p
end

-- The furniture of a stored plan as vcl_furniture_storage writes it (in the frame of the home). For the count only: the
-- furniture itself comes in by L.plan, checked.
function L.pieces(packed)
    local models, out = {}, {}
    for m in packed.models:gmatch("[^,]+") do models[#models + 1] = m end
    for m, x, y, z, deg, flags in packed.items:gmatch("(%d+),([^,;]+),([^,;]+),([^,;]+),([^,;]+),?([^;]*)") do
        out[#out + 1] = { model = models[tonumber(m)], x = tonumber(x), y = tonumber(y), z = tonumber(z), h = math.rad(tonumber(deg)),
            flags = tonumber(flags) or 0 }
    end
    return out
end

-- What a stored plan takes in an empty save: bytes of furniture (vcl_furniture_storage), bytes of partitions
-- (vcl_architect). Next to other homes its furniture takes less: the names they share are written once.
function L.bytes(packed, target)
    local items = #require("vcl_furniture_storage").encode({ props = { [target] = { items = L.pieces(packed) } } })
    local walls = require("vcl_project").walls(require("vcl_pack").open({ packed = 1, walls = packed.walls, doors = packed.doors }))
    local text = walls and #walls > 0 and require("vcl_architect").encode({ props = { [target] = { walls = walls } } }) or nil
    return items, text and #text + 1 or 0
end

-- THE DESK -------------------------------------------------------------------------------------------------
-- What the pages need (vcl_guide_listings: list, buy, door) and what the entry script calls (on_result, tick).
-- o.core        vcl_core
-- o.homes()     the list of vcl_remote
-- o.building(site), o.usable(site)   vcl_buildings.get ; false when the player marked it
-- o.make(site, door, room)           creates the home at its door (the usual way): the record, or nil and why
-- o.remove(id)  takes back a home nobody bought (the usual way)
-- o.saved()     to be called when a record was changed here
-- o.interiors, o.architect (optional)
-- o.later(fn) (optional)  runs fn in a callback of its own (vise.timer.after): the furniture of a home comes in at once
-- o.refinish(id, finish) (optional), o.busy() (optional: he is placing furniture), o.notify(text), o.log(text)
local Desk = {}
Desk.__index = Desk

function L.desk(o)
    return setmetatable({ o = o, core = o.core, wait = 0, tries = {}, said = {} }, Desk)
end

function Desk:_log(text) if self.o.log then self.o.log("VCL|LISTINGS|" .. text) end end

-- The home made from a listing, when it still has the size it was sold with.
function Desk:home(id)
    for _, h in ipairs(self.o.homes()) do
        if Remote.sale(h) == id then return h end
    end
    return nil
end

function Desk:spot(l)
    local b = self.o.building(l.site)
    return b and Methods.spot(b, l.door) or nil
end

-- A home left from an earlier purchase (sold since): is it still the one that is for sale? The listing may have been
-- given a better door or another room by a later version (seen in game, 27 Dec 2026: bought again, at the old door).
function Desk:_same(l, h)
    local at = self:spot(l)
    return at == nil or (h.site == l.site and h.w == l.w and h.d == l.d and math.abs(h.z - at.z) < 2
        and math.sqrt((h.x - at.x) ^ 2 + (h.y - at.y) ^ 2) < Remote.APART)
end

-- "mine", "at_door" (made, not bought: another save has it, or the game stopped), "door_taken" (another home of his is
-- there), "closed" (he marked the place as not usable, or its door is not known), "for_sale".
function Desk:state(id)
    local l = L.get(id)
    if not l then return nil end
    local h = self:home(id)
    if h then return self.core:owns(Remote.id(h)) and "mine" or "at_door", h end
    local at = self:spot(l)
    if not at or (self.o.usable and self.o.usable(l.site) == false) then return "closed" end
    for _, o in ipairs(self.o.homes()) do
        if math.sqrt((o.x - at.x) ^ 2 + (o.y - at.y) ^ 2) < Remote.APART and math.abs(o.z - at.z) < 2 then return "door_taken", o end
    end
    return "for_sale"
end

local function told(self, which)
    local list = L.list(which)
    for _, l in ipairs(list) do
        local s = self:state(l.id)
        l.state, l.mine, l.taken = s, s == "mine" or nil, (s == "door_taken" or s == "closed") or nil
    end
    return list
end
function Desk:list() return told(self, "verified") end
function Desk:discover() return told(self, "discover") end

-- Its door, for the GPS: { x, y, z } or nil.
function Desk:door(id)
    local h = self:home(id)
    local l = L.get(id)
    if h and (l == nil or self.core:owns(Remote.id(h)) or self:_same(l, h)) then return { x = h.x, y = h.y, z = h.z } end
    local at = l and self:spot(l)
    return at and { x = at.x, y = at.y, z = at.z } or nil
end

-- Is there room in the save for its furniture and its partitions? true, or false and "furniture".
function Desk:fits(p, target)
    if not self.o.interiors:room_for(target, L.pieces(p)) then return false, "furniture" end
    local _, walls = L.bytes(p, target)
    if self.o.architect and walls > 0 then
        local wused, wmost = self.o.architect:usage()
        if wused + walls > wmost then return false, "furniture" end
    end
    return true
end

-- The same for a home bought by the usual pages (made here and not bought yet, or built on open ground "with its
-- furniture"): true, or false and "furniture". True for any other home.
function Desk:room(id)
    for _, h in ipairs(self.o.homes()) do
        if Remote.id(h) == id then
            local lid = Remote.sale(h)
            local p = lid and self.o.interiors:count(id) == 0 and L.packed(lid, id) or nil
            if p then return self:fits(p, id) end
        end
    end
    return true
end

local WHY = { too_close = "door_taken", door_taken = "door_taken", full = "full", no_level = "full", not_kept = "not_kept" }

-- Buys a listing. true and { name, x, y, z } when the purchase is on its way (its result comes by Core, as for any home), or
-- false and why: taken, door_taken, full, furniture, not_ready, or a code of Core.
function Desk:buy(id)
    local l = L.get(id)
    if not l then return false, "taken" end
    if not self.core.ready then return false, "not_ready" end
    if self.core.job or self.core.state.pending or self.drop then return false, "busy" end
    if self.o.interiors.state ~= "ready" then return false, "not_ready" end      -- its furniture could not be kept
    local state, h = self:state(id)
    if state == "at_door" and not self:_same(l, h) then
        self:_log("STALE|" .. id .. "|" .. Remote.id(h))
        self.o.remove(Remote.id(h))
        state, h = self:state(id)
        if state == "at_door" then return false, "not_ready" end
    end
    if state == "mine" or state == "closed" then return false, "taken" end
    if state == "door_taken" then return false, "door_taken" end
    local p, bad = L.packed(id, "remote.99999")
    if not p then
        self:_log("ERROR|plan|" .. id .. "|" .. tostring(bad))
        return false, "not_ready"
    end
    local ok, why = self:fits(p, "remote.99999")
    if not ok then return false, why end
    local made = false
    if not h then
        h, why = self.o.make(l.site, l.door, { w = l.w, d = l.d, name = l.name, finish = require("vcl_finishes").clean(p.finish), sale = L.sale(l) })
        if not h then return false, WHY[why] or "not_ready" end
        made = true
    end
    local home = Remote.id(h)
    local okB, code = self.core:buy(home)
    self:_log("BUY|" .. id .. "|" .. home .. "|" .. tostring(okB) .. "|" .. tostring(code) .. (made and "|made" or ""))
    if not okB then
        if made then self.o.remove(home) end
        return false, code
    end
    self.made = made and home or nil
    return true, { name = l.name, x = h.x, y = h.y, z = h.z }
end

-- Core's answer. A home made for a purchase that failed goes again (at the next tick: Core is still speaking).
function Desk:on_result(r)
    if type(r) ~= "table" or r.kind ~= "buy" then return end
    if r.id == self.made then
        self.made = nil
        if r.ok ~= true then self.drop = r.id end
    end
    self.wait = 0
end

local function plan_id(mark) return type(mark) == "string" and mark:match("^([%w_]+)%??$") or nil end

-- A home that came back from the save alone (vcl_remote's own record does not say where it was bought) is told again.
function Desk:_remember(h, mark)
    local l = not h.sale and L.get(plan_id(mark) or "") or nil
    if l and l.w == h.w and l.d == h.d and l.site == h.site then
        h.sale = L.sale(l)
        self.core:replace(Remote.definition(h))
        if self.o.saved then self.o.saved() end
    end
end

-- Brings the furniture of one home. Returns true when something was done (one home a look).
function Desk:_deliver(h, id, lid)
    local interiors, architect = self.o.interiors, self.o.architect
    if interiors:blocked(id) or (architect and architect:blocked(id)) then return false end
    if interiors:count(id) > 0 then
        -- It is in. The mark waits until the furniture is written: it must never be the only thing that is kept.
        if select(3, interiors:usage()) == true then
            local ok, code = self.core:set_data(id, L.MARK, lid)
            if ok then
                self:_log("READY|" .. lid .. "|" .. id .. "|" .. interiors:count(id))
            elseif code == "too_large" then
                self.tries[id] = L.TRIES            -- no room for the mark in this save: the home is furnished all the same
                self:_log("NO_MARK|" .. lid .. "|" .. id)
            end
        end
        return true
    end
    if self.core:get_data(id, L.MARK) == nil then
        local ok, code = self.core:set_data(id, L.MARK, lid .. "?")
        if not ok and code ~= "too_large" then return false end
    end
    if not self.o.later then
        self:_bring(h, id, lid)
        return true
    end
    self.bringing = true
    local gen = self.core.gen
    self.o.later(function()
        self.bringing = nil
        if self.core.gen ~= gen or not self.core:can_change(id) or interiors:blocked(id) or interiors:count(id) > 0 then return end
        self:_bring(h, id, lid)
    end)
    return true
end

function Desk:_bring(h, id, lid)
    local interiors, architect = self.o.interiors, self.o.architect
    local p, code = L.plan(lid, id)
    local res = nil
    if p then
        local def = self.core.index[id]
        res, code = require("vcl_studio_link").import({
            exchange = { read = function() return { inbox = { [id] = p } } end, write = function() return true end },
            interiors = interiors, architect = architect, id = id, frame = def.frame, mode = "replace",
            inside = function(x, y, z)
                for _, zone in ipairs(def.interior) do if G.inside(zone, x, y, z, 0.05) then return true end end
                return false
            end,
            refinish = self.o.refinish and function(finish) return self.o.refinish(id, finish) end or nil })
    end
    self:_log("FURNISH|" .. lid .. "|" .. id .. "|" .. (res and (res.placed .. " of " .. res.total .. "|walls=" .. tostring(res.walls)) or tostring(code)))
    if res then
        self.tries[id] = nil
        return
    end
    self.tries[id] = (self.tries[id] or 0) + 1
    if self.tries[id] == L.TRIES then
        self.o.notify(h.name .. ": its furniture could not be brought in. It is tried again the next time you load the game.")
    end
end

function Desk:tick(dt)
    local core = self.core
    if not core.ready then return end
    if self.gen ~= core.gen then self.gen, self.tries, self.made, self.drop, self.bringing = core.gen, {}, nil, nil, nil end
    if self.drop then
        if core.job then return end
        local id = self.drop
        self.drop = nil
        self.o.remove(id)
        self:_log("REMOVED|" .. id)
        return
    end
    self.wait = self.wait - (dt or 0)
    if self.wait > 0 or self.bringing then return end
    self.wait = L.EVERY
    if core.job or core.state.pending or (self.o.busy and self.o.busy()) then return end
    for _, h in ipairs(self.o.homes()) do
        local id = Remote.id(h)
        if core.index[id] and core:owns(id) then
            local mark = core:get_data(id, L.MARK)
            if mark then self:_remember(h, mark) end
            local lid = Remote.sale(h)
            if lid and mark ~= lid and (self.tries[id] or 0) < L.TRIES and core:can_change(id) and L.get(lid) then
                if self:_deliver(h, id, lid) then return end
            end
        end
    end
end

return L
