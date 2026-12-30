-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_listings that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local G = require("vcl_geometry")
local Remote = require("vcl_remote")
local Methods = require("vcl_methods")
local L = require("vcl_listings")
local own = require("vcl_listings")._own
local told = own.told
local Page = {}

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
function Page.list(which)
    local out = {}
    for line in L.TEXT:gmatch("[^\n]+") do
        local h = row_of(line)
        if h and (which == nil or h.verified == (which == "verified")) then out[#out + 1] = h end
    end
    return out
end
-- "kit_<id>": the same home without its address, built on open ground (place = "site" of vcl_remote): see L.kits.
function Page.get(id)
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
function Page.price(id)
    local h = L.get(id)
    return h and h.price or nil
end
function Page.kits()
    local out = {}
    for i, base in ipairs(L.KITS) do
        local h = L.get("kit_" .. base)
        out[i] = { key = h.id, label = h.type, name = h.name, w = h.w, d = h.d, price = h.price, pieces = h.pieces, about = h.about,
            finish = require("vcl_finishes").clean(L.packed(h.id, h.id).finish), sale = L.sale(h) }
    end
    return out
end
-- What the record of a home keeps of its listing, and the way back: "id;price;w;d".
function Page.sale(h) return string.format("%s;%d;%g;%g", h.id, h.price, h.w, h.d) end
-- The plan as it is stored (vcl_pack), for the property `target`: or nil and why. Cheap: its long lists stay texts.
function Page.packed(id, target)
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
            for k, v in pairs(L.KIT_FINISH[id:match("^kit_([%w_]+)$") or ""] or {}) do packed.finish[k] = v end
        else
            packed[key] = value
        end
    end
    return packed
end
-- The plan as a project, checked: or nil and why. Nothing of it is kept here (the text stays with the module that holds it,
-- a few KiB). It takes a good part of what one callback may do: never two in the same turn.
function Page.plan(id, target)
    local packed, bad = L.packed(id, target)
    if not packed then return nil, bad end
    local p = require("vcl_pack").open(packed)
    local ok, why = require("vcl_memory").spare("vcl_project").check(p)
    if not ok then return nil, why end
    return p
end
-- The furniture of a stored plan as vcl_furniture_storage writes it (in the frame of the home). For the count only: the
-- furniture itself comes in by L.plan, checked.
function Page.pieces(packed)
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
function Page.bytes(packed, target)
    local items = #require("vcl_furniture_storage").encode({ props = { [target] = { items = L.pieces(packed) } } })
    local walls = require("vcl_memory").spare("vcl_project").walls(require("vcl_pack").open({ packed = 1, walls = packed.walls, doors = packed.doors }))
    local text = walls and #walls > 0 and require("vcl_architect").encode({ props = { [target] = { walls = walls } } }) or nil
    return items, text and #text + 1 or 0
end
function Page._log(self, text) if self.o.log then self.o.log("VCL|LISTINGS|" .. text) end end
-- The home made from a listing, when it still has the size it was sold with.
function Page.home(self, id)
    for _, h in ipairs(self.o.homes()) do
        if Remote.sale(h) == id then return h end
    end
    return nil
end
function Page.spot(self, l)
    local b = self.o.building(l.site)
    return b and Methods.spot(b, l.door) or nil
end
-- A home left from an earlier purchase (sold since): is it still the one that is for sale? The listing may have been
-- given a better door or another room by a later version (seen in game, 27 Dec 2026: bought again, at the old door).
function Page._same(self, l, h)
    local at = self:spot(l)
    return at == nil or (h.site == l.site and h.w == l.w and h.d == l.d and math.abs(h.z - at.z) < 2
        and math.sqrt((h.x - at.x) ^ 2 + (h.y - at.y) ^ 2) < Remote.APART)
end
-- "mine", "at_door" (made, not bought: another save has it, or the game stopped), "door_taken" (another home of his is
-- there), "closed" (he marked the place as not usable, or its door is not known), "for_sale".
function Page.state(self, id)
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
function Page.discover(self) return told(self, "discover") end
-- Its door, for the GPS: { x, y, z } or nil.
function Page.door(self, id)
    local h = self:home(id)
    local l = L.get(id)
    if h and (l == nil or self.core:owns(Remote.id(h)) or self:_same(l, h)) then return { x = h.x, y = h.y, z = h.z } end
    local at = l and self:spot(l)
    return at and { x = at.x, y = at.y, z = at.z } or nil
end
-- Is there room in the save for its furniture and its partitions? true, or false and "furniture".
function Page.fits(self, p, target)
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
function Page.room(self, id)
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
function Page.buy(self, id)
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
        if made and code ~= "by_parts" then self.o.remove(home) end       -- (paid in parts: it waits at its door, on its page)
        return false, code
    end
    self.made = made and home or nil
    return true, { name = l.name, x = h.x, y = h.y, z = h.z }
end
-- Core's answer. A home made for a purchase that failed goes again (at the next tick: Core is still speaking).
function Page.on_result(self, r)
    if type(r) ~= "table" or r.kind ~= "buy" then return end
    if r.id == self.made then
        self.made = nil
        if r.ok ~= true then self.drop = r.id end
    end
    self.wait = 0
end
-- Brings the furniture of one home. Returns true when something was done (one home a look).
function Page._deliver(self, h, id, lid)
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
function Page._bring(self, h, id, lid)
    local interiors, architect = self.o.interiors, self.o.architect
    local p, code = L.plan(lid, id)
    local res = nil
    if p then
        local def = self.core.index[id]
        res, code = require("vcl_memory").spare("vcl_studio_link").import({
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

return require("vcl_memory").page("vcl_listings_more", Page)
