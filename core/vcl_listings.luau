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

local Remote = require("vcl_remote")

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
family|Rockridge Family Home|Family home|Rockridge|at_m1040_1112|1|12|9|43|670000|1|Kitchen, Bathroom, 3 bedrooms|A bright living room with a big sofa, and two rooms for the kids.
ocean|Ocean Beach Flat|Apartment|Ocean Beach|at_1912_825|1|10|8|56|730000|1|Kitchen, Bathroom, Bedroom|Sage walls and tall windows, a short walk from the sand.
loft|Downtown Loft|Loft|Downtown|at_m702_m585|1|12|9|66|870000|1|Open kitchen, Bathroom, Workspace|Concrete, dark wood and an open kitchen, with a place to work.
villa|Coral Bay Villa|Villa|Capri|at_m7173_447|1|12|9.5|39|1050000|1|Open kitchen, Bathroom, 2 bedrooms|Light wood, stone and green plants around one long living room.
tower|Bayside Tower Residence|Tower apartment|Bayside|at_m346_852|5|11.5|8.5|62|1100000|1|Kitchen, Bathroom, Bedroom, Office|Past the elevators, high over Bayside: tall windows and an office.
sunset|Sunset Residence|Family home|Bayside|at_m435_1061|1|13|10.5|41|1250000|1|Kitchen, 2 bathrooms, 3 bedrooms|Three bedrooms, a table for six and evening light over the bay.
penthouse|Ocean Drive Penthouse|Penthouse|Washington Beach|at_1698_2281|1|13|10|40|1900000|1|Kitchen, 2 bathrooms, 2 bedrooms|Marble and wide glass, high over the beach. Its own lift from the parking.
]]

-- The homes that also make a house on open ground (vcl_plot): what a ready-made room is for the page that builds there
-- ({ key, label, name, w, d }), with its price, its finish and the listing. Bought like any home, then furnished by the desk.
L.KITS = { "starter", "family", "villa", "sunset" }
-- What is lighter in the finish of some of them: their walls have an outside too, in slabs, and a home stands whole with its furniture
-- (vcl_home_full). The dark ceiling is made of large pieces, one for four.
L.KIT_FINISH = { family = { ceiling = "dark" }, villa = { ceiling = "dark" } }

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

local function told(self, which)
    local list = L.list(which)
    for _, l in ipairs(list) do
        local s = self:state(l.id)
        l.state, l.mine, l.taken = s, s == "mine" or nil, (s == "door_taken" or s == "closed") or nil
    end
    return list
end
function Desk:list() return told(self, "verified") end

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
                -- (what brings it is compiled first, a module a tick)
                if not require("vcl_memory").ready("vcl_project", "vcl_studio_link") then self.wait = 0 return end
                if self:_deliver(h, id, lid) then return end
            end
        end
    end
end

-- Seldom asked for: in vcl_listings_more, loaded when they are asked for.
-- (what the functions below share with this module)
L._own = { told = told }
require("vcl_memory").parts(L, "vcl_listings_more", { "list", "get", "price", "kits", "sale", "packed", "plan", "pieces", "bytes" })
require("vcl_memory").parts(Desk, "vcl_listings_more", { "_log", "home", "spot", "_same", "state", "discover", "door", "fits", "room", "buy",
    "on_result", "_deliver", "_bring" })

return L
