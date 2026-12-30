-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL remote homes: a home attached to ANY door, whatever stands behind it.
-- The room is not built behind the door (most doors of the map have no usable volume there): it is built
-- straight under the entrance, deep in the ground, and the player is taken there and back by a short scripted
-- passage. Nothing here is specific to a building: a remote home is a point in front of a door, a heading and
-- two sizes. Measured in game on 24 Dec 2026 (test build): a room 60 m under the player is built
-- from where he stands in under a second, its floor, walls and ceiling hold, no daylight comes in, the map and
-- the compass stay right, and the way back lands on the very spot.
-- A home with windows (vcl_windows) is built in the open air instead, straight ABOVE its door and higher than whatever
-- stands around (vcl_skyline): what one sees through them is the city itself, its light, its weather. Seen in game on
-- 26 Dec 2026, 140 m up. The record is the same: take the windows away and the room is under the ground again.
-- A remote home is NEVER a physical opening: the passage is a cut, and the game says so nowhere else.
-- ONE exception, and it is another method altogether: a home "on site" (place = "site"), on a free piece of ground in the
-- open air (vcl_plots). Its room stands where its door is, with a facade; the player walks in. Nothing is hidden there
-- because nothing is moved.
-- This module holds the list (kept by VISE for this script, outside the save games, like the building plans)
-- and turns each record into an ordinary property definition (vcl_definition). No game call.
-- Common subset of Luau and Lua 5.1.

local Shell = require("vcl_shell")
local Finish = require("vcl_finishes")
local Windows = require("vcl_windows")
local Skyline = require("vcl_memory").spare("vcl_skyline")       -- 0.2 MiB, for a home made in the open air only

local Remote = {}

Remote.KEY = "vcl_remote"   -- the name of the list in VISE's storage for this script
Remote.FORMAT = 1
Remote.DEPTH = 60           -- metres under sea level (and at least as many under the door): the first level of rooms
Remote.UNDER = 20           -- a room is never closer than this under its own door
Remote.ADOPT = 3            -- metres around the files' point where a never-visited home can be opened
Remote.STEP = 8             -- metres between two rooms stacked under entrances close to each other
Remote.NEAR = 45            -- entrances closer than this (on the map) never share a level
Remote.APART = 1.5          -- two entrances may not be closer than this
Remote.FACE = 1.5           -- metres: how close the wall or door the player faces must be to make a home there
Remote.MAX = 24             -- homes that can be made; those the save owns come back even past it
Remote.HOLD = 48            -- homes read back at most
Remote.SLOTS = 16           -- levels under one place
Remote.DEFAULT = { w = 8, d = 6 }
Remote.SITE_AHEAD = 1.4     -- a home on site: metres between the spot before its door and its front wall
Remote.SITE_UP = 0.05       -- and its floor over the ground, so that the ground never shows through
Remote.RATE = 7300          -- price per square metre, as for the rooms laid out in VCL Studio (vcl_buildings)
Remote.NAME_MAX = 28
Remote.NEW = Finish.DEFAULT -- what the room of a new home is made of (homes made before finishes stay bare)

local function num(v) return type(v) == "number" and v == v and v > -1e6 and v < 1e6 end
local function round(v, step) return math.floor(v / step + 0.5) * step end

local function name_of(text, n)
    if type(text) == "string" then
        text = text:gsub("[^%w %-%.']", ""):gsub("^%s+", ""):gsub("%s+$", "")
        if #text > Remote.NAME_MAX then text = text:sub(1, Remote.NAME_MAX) end
        if #text > 0 then return text end
    end
    return "Private home " .. n
end

-- One record as it may be kept, or nil and why. A record:
--   n            its number, for good (the property is "remote.<n>")
--   x, y, z      where the player stands in front of the door (the game's own height for a standing person)
--   heading      the way he faces the door there (radians)
--   w, d         the room, metres
--   slot         its level under the entrance (0 = the first)
--   name, door   optional: the owner's name for it, the hash of the game's door it was created at
--   site         optional: the id of the surveyed site it belongs to (vcl_sites)
--   finish       optional: what the room is made of (vcl_finishes); without it, the bare look
--   place        optional: "site" for a home that stands at its own door, on a free plot ; it always has a finish
--   sale         optional: the furnished home it was sold as (vcl_listings), "id;price;w;d" ; it counts while the size is the same
function Remote.clean(r)
    if type(r) ~= "table" then return nil, "bad_record" end
    if not (num(r.n) and r.n >= 1 and r.n % 1 == 0 and r.n < 100000) then return nil, "bad_number" end
    if not (num(r.x) and num(r.y) and num(r.z) and num(r.heading)) then return nil, "bad_spot" end
    local w, d = Shell.size(r.w, r.d)
    if not w then return nil, d end
    local slot = r.slot
    if slot == nil then slot = 0 end
    if not (num(slot) and slot >= 0 and slot % 1 == 0 and slot < Remote.SLOTS) then return nil, "bad_slot" end
    -- The floor of the room is part of the record, so a later change of the rule never moves a furnished room.
    -- A record from before that (no floor) keeps the place the first rule gave it: 60 m under its own door.
    local floor, site_home = r.floor, r.place == "site"
    if site_home then floor, slot = r.z - Shell.STAND + Remote.SITE_UP, 0 end
    if floor == nil then floor = r.z - Shell.STAND - Remote.DEPTH - slot * Remote.STEP end
    if not num(floor) then return nil, "bad_floor" end
    -- The room must stay where VISE creates objects (it refuses heights beyond 2700 m), and well under its door.
    if math.abs(floor) > 2600 or not site_home and floor > r.z - Remote.UNDER then return nil, "bad_floor" end
    return {
        n = r.n, x = round(r.x, 0.01), y = round(r.y, 0.01), z = round(r.z, 0.01), heading = round(r.heading, 0.0001),
        w = w, d = d, slot = slot, floor = round(floor, 0.01), name = name_of(r.name, r.n),
        -- Created from the list of buildings, at the door the map files give: nobody has stood there yet.
        unseen = r.unseen == true or nil,
        finish = Finish.clean(r.finish) or site_home and Finish.clean(Remote.NEW) or nil,
        place = site_home and "site" or nil,
        door = type(r.door) == "string" and r.door:match("^[0-9a-fA-F]+$") and #r.door <= 16 and r.door:lower() or nil,
        site = type(r.site) == "string" and r.site:match("^[a-z0-9_%-%.]+$") and #r.site <= 48 and r.site or nil,
        sale = Remote.sale(r) and r.sale or nil,
    }
end

-- The listing a home was sold as and its price ; nil when there is none, or when the room has another size by now.
function Remote.sale(h)
    if type(h.sale) ~= "string" or #h.sale > 60 then return nil end
    local id, price, w, d = h.sale:match("^([%w_]+);(%d+);([%d%.]+);([%d%.]+)$")
    price = tonumber(price)
    if not id or price < 1 or price > 1e9 or tonumber(w) ~= h.w or tonumber(d) ~= h.d then return nil end
    return id, price
end

-- Whose lift is it? The one of a building opens on the lobby of a floor, and he goes in by his own front door (vcl_lobby). Only the
-- homes sold with a private lift have the cabin open inside: the big penthouse for sale, no other ; never told by a price, a name or a size.
-- (The one a player buys and places himself: vcl_private_lift.)
Remote.PRIVATE_LIFT = { penthouse = true }      -- by listing (vcl_listings)
function Remote.private_lift(h)
    local listing = Remote.sale(h)
    return listing ~= nil and Remote.PRIVATE_LIFT[listing] == true
end

-- The stored value -> the list, and what was dropped: { { n, code }, ... }.
function Remote.read(stored)
    local list, dropped, seen = {}, {}, {}
    if type(stored) ~= "table" or stored.format ~= Remote.FORMAT or type(stored.homes) ~= "table" then
        return list, dropped
    end
    for i, r in ipairs(stored.homes) do
        local h, why = Remote.clean(r)
        if h and seen[h.n] then h, why = nil, "twice" end
        if h and #list >= Remote.HOLD then h, why = nil, "full" end
        if h then
            seen[h.n] = true
            list[#list + 1] = h
        else
            dropped[#dropped + 1] = { n = type(r) == "table" and r.n or i, code = why }
        end
    end
    table.sort(list, function(a, b) return a.n < b.n end)
    -- A number is never given twice, even after its home was removed: furniture or a lease kept under an old id
    -- must never land in a new home.
    local nxt = type(stored.next) == "number" and stored.next == math.floor(stored.next) and stored.next or 1
    for _, h in ipairs(list) do if h.n >= nxt then nxt = h.n + 1 end end
    list.next = nxt
    return list, dropped
end

function Remote.find(list, n)
    for i, h in ipairs(list) do if h.n == n then return h, i end end
    return nil
end

function Remote.height(h) return Finish.height(h.finish, Shell.HEIGHT) end

-- WHAT A SAVE KEEPS OF THE HOMES IT OWNS ------------------------------------------------------------------
-- The list is shared by every save game (it is kept by VISE, outside the saves), but each save says which homes
-- it owns. A home removed, or changed, while ANOTHER save was loaded must not vanish from the save that owns
-- it: so each save keeps, with the property (vcl_core's data, key "home"), a short record of the home, and that
-- record wins in the save that owns the home.
Remote.KEEP_KEY = "home"
Remote.KEEP_FORMAT = "1"
Remote.KEEP_SITE = "3"          -- the same as "2", for a home on site
Remote.KEEP_FINISHED = "2"      -- the same with the finish at the end; a bare home keeps the first form, word for word

function Remote.pack(h)
    local finish = Finish.text(h.finish)
    local text = table.concat({ h.place and Remote.KEEP_SITE or finish and Remote.KEEP_FINISHED or Remote.KEEP_FORMAT, string.format("%.2f", h.x), string.format("%.2f", h.y),
        string.format("%.2f", h.z), string.format("%.4f", h.heading), string.format("%g", h.w), string.format("%g", h.d),
        string.format("%d", h.slot or 0), string.format("%.2f", h.floor), h.site or "", h.name or "" }, "|")
    return finish and (text .. "|" .. finish) or text
end

-- The record back, checked like any other (clean), or nil and why.
function Remote.unpack(n, text)
    if type(text) ~= "string" then return nil, "no_record" end
    local parts = {}
    for piece in (text .. "|"):gmatch("([^|]*)|") do parts[#parts + 1] = piece end
    if not (parts[1] == Remote.KEEP_FORMAT and #parts == 11 or (parts[1] == Remote.KEEP_FINISHED or parts[1] == Remote.KEEP_SITE) and #parts == 12) then
        return nil, "bad_record"
    end
    return Remote.clean({ n = n, x = tonumber(parts[2]), y = tonumber(parts[3]), z = tonumber(parts[4]),
        heading = tonumber(parts[5]), w = tonumber(parts[6]), d = tonumber(parts[7]), slot = tonumber(parts[8]),
        floor = tonumber(parts[9]), site = parts[10] ~= "" and parts[10] or nil, name = parts[11], finish = Finish.parse(parts[12]),
        place = parts[1] == Remote.KEEP_SITE and "site" or nil })
end

-- The record does not say whether somebody ever stood at its door: one made from the list of buildings may still have the
-- point of the map files, a little off. It is opened there once more (Remote.adopt), as the first time.
local function once_more(h)
    h.unseen = h.site ~= nil and h.place ~= "site" or nil
end

-- Brings the list in line with what the save says of the homes it owns. owned = { [n] = record text }.
-- Returns the changes, in the order of the numbers: { { n = , how = "restored" | "replaced" | "bad", code = } }.
--   restored  the list had no such home any more: it is back, as the save knows it
--   replaced  the list had another home under that number: the save's own wins (here, in this save)
--   bad       the save's record cannot be read: nothing changed for that home
function Remote.reconcile(list, owned)
    local out, numbers = {}, {}
    for n in pairs(owned or {}) do if type(n) == "number" then numbers[#numbers + 1] = n end end
    table.sort(numbers)
    for _, n in ipairs(numbers) do
        local h, why = Remote.unpack(n, owned[n])
        local cur, i = Remote.find(list, n)
        if not h then
            if not cur then out[#out + 1] = { n = n, how = "bad", code = why } end
        elseif not cur then
            once_more(h)
            list[#list + 1] = h
            out[#out + 1] = { n = n, how = "restored" }
        elseif Remote.pack(cur) ~= Remote.pack(h) then
            h.door, h.sale = cur.door, cur.sale         -- (the save's record says nothing of these)
            if cur.x == h.x and cur.y == h.y and cur.z == h.z then h.unseen = cur.unseen else once_more(h) end
            list[i] = h
            out[#out + 1] = { n = n, how = "replaced" }
        end
    end
    if #out > 0 then
        table.sort(list, function(a, b) return a.n < b.n end)
        for _, h in ipairs(list) do
            if type(list.next) ~= "number" or h.n >= list.next then list.next = h.n + 1 end
        end
    end
    return out
end

function Remote.id(h) return "remote." .. h.n end
function Remote.number(id)
    local n = type(id) == "string" and id:match("^remote%.(%d+)$")
    return n and tonumber(n) or nil
end

-- The floor of the room, and the frame its shell is built from (vcl_shell): the middle of the front wall,
-- straight under the entrance, looking the way the player looked at the door.
-- Homes in the air over doors close to each other have different slots, and four slots never the same height: the
-- floor is the first height above the roofs that ends on its slot's own place in a ladder of SKY_STEP metres.
Remote.SKY_STEP, Remote.SKY_RUNGS = 20, 4
local skies = setmetatable({}, { __mode = "k" })
-- Is the room in the open air? Only when at least one of its windows can really be built in it.
function Remote.sky(h)
    if h.place then return nil end
    local text = h.finish and h.finish.windows
    if not text then return nil end
    local key = string.format("%s|%.2f|%.2f|%.4f|%g|%g|%d", text, h.x, h.y, h.heading, h.w, h.d, h.slot or 0)
    local s = skies[h]
    if not s or s.key ~= key then
        s = { key = key }
        if #Windows.fit(text, h.w, h.d) > 0 then
            local least = math.max(Skyline.floor(h.x, h.y, h.heading, h.w, h.d), h.z + Remote.UNDER)
            local rung = (h.slot or 0) % Remote.SKY_RUNGS * Remote.SKY_STEP / Remote.SKY_RUNGS
            s.floor = math.ceil((least - rung) / Remote.SKY_STEP) * Remote.SKY_STEP + rung
        end
        skies[h] = s
    end
    return s.floor
end
function Remote.floor(h) return Remote.sky(h) or h.floor end
function Remote.shell_frame(h)
    if h.place then
        return { x = h.x - math.sin(h.heading) * Remote.SITE_AHEAD, y = h.y + math.cos(h.heading) * Remote.SITE_AHEAD,
            z = Remote.floor(h), heading = h.heading }
    end
    return { x = h.x, y = h.y, z = Remote.floor(h), heading = h.heading }
end
-- The same, for who only reads it and asks at every tick: one table as long as the home does not move.
local framed = setmetatable({}, { __mode = "k" })
function Remote.frame_read(h)
    local f, z = framed[h], Remote.floor(h)
    if not (f and f.hx == h.x and f.hy == h.y and f.z == z and f.heading == h.heading and f.place == h.place) then
        f = Remote.shell_frame(h)
        f.hx, f.hy, f.place = h.x, h.y, h.place
        framed[h] = f
    end
    return f
end

function Remote.price(h)
    local listing, asked = Remote.sale(h)
    if listing then return asked end
    return math.max(5000, round(h.w * h.d * Remote.RATE, 5000))
end

-- The ordinary property definition of a remote home (see vcl_definition).
function Remote.definition(h)
    local floor, height = Remote.floor(h), Remote.height(h)
    local sf = Remote.shell_frame(h)
    local ax = Shell.axes(sf)
    local cx, cy = Shell.world(ax, 0, h.d / 2, 0)
    return {
        id = Remote.id(h),
        name = h.name,
        kind = "apartment",
        district = "",
        description = string.format((Remote.sale(h) and "Furnished" or "Private") .. " home, %.1f x %.1f m (%d m2). " ..
            (h.place and "It stands right there: walk in." or "Reached from its door."), h.w, h.d,
            math.floor(h.w * h.d + 0.5)),
        -- Sold by its owner, it is empty until somebody buys it again: said while it is for sale, or a visitor wonders.
        for_sale = Remote.sale(h) and "Its furniture comes with the purchase." or nil,
        price = Remote.price(h),
        entry = { x = h.x, y = h.y, z = h.z },
        -- As everywhere in VCL, the frame stands one metre above the floor (the height the game reports for a
        -- standing person), at the middle of the front wall.
        frame = { x = sf.x, y = sf.y, z = floor + Shell.STAND, heading = h.heading, n = 1 },
        interior = {
            { x = cx, y = cy, hx = h.w / 2 + 0.1, hy = h.d / 2 + 0.1, heading = h.heading,
                zmin = floor - 0.3, zmax = floor + height + 0.3 },
        },
        exterior = {},
        levels = { { z = -Shell.STAND, height = height } },
        remote = { floor = floor, width = h.w, depth = h.d, heading = h.heading, slot = h.slot,
            door = { x = h.x, y = h.y, z = h.z, heading = h.heading, hash = h.door }, site = h.site, place = h.place },
        planned = true,
    }
end

-- The ready-made rooms offered when a home is created (width x depth, metres).
Remote.PRESETS = {
    { key = "studio", label = "Studio", w = 6, d = 5 },
    { key = "apartment", label = "Apartment", w = 8, d = 7 },
    { key = "loft", label = "Loft", w = 12, d = 8 },
    { key = "family", label = "Family home", w = 12, d = 12 },
    { key = "penthouse", label = "Penthouse", w = 16, d = 14 },
}

-- A room of any size, for the pages where the player sets the width and the depth himself. The sizes go by
-- Remote.SIZE.step between the smallest and the largest room the shell can build. Returns what a ready-made
-- room is ({ key, label, w, d }), or nil and why ("bad_size", "too_small", "too_large").
Remote.SIZE = { min = Shell.MIN, max = Shell.MAX, step = 0.5 }
function Remote.custom(w, d)
    if not (num(w) and num(d)) then return nil, "bad_size" end
    local cw, cd = Shell.size(round(w, Remote.SIZE.step), round(d, Remote.SIZE.step))
    if not cw then return nil, cd end
    return { key = "custom", label = "Home", w = cw, d = cd }
end

-- The catalog with the remote homes that pass the catalog's own checks (check = Core.check_catalog): a home whose
-- door is too close to another property's, or whose record is wrong, is left out and reported, and never spoils
-- the rest. Returns the new catalog and the homes left out: { { n, why }, ... }.
function Remote.merge(catalog, list, check)
    local out, taken, refused = {}, {}, {}
    for _, e in ipairs(catalog or {}) do
        out[#out + 1] = e
        if type(e) == "table" and e.id then taken[e.id] = true end
    end
    local _, before = check(out)
    local errors = #(before or {})
    for _, h in ipairs(list or {}) do
        local def = Remote.definition(h)
        if taken[def.id] then
            refused[#refused + 1] = { n = h.n, why = "id already in the catalog" }
        else
            out[#out + 1] = def
            local _, now = check(out)
            if #(now or {}) > errors then
                refused[#refused + 1] = { n = h.n, why = tostring(now[#now]) }
                out[#out] = nil
            end
        end
    end
    return out, refused
end

-- Seldom asked for: in vcl_remote_more, loaded when they are asked for.
-- (what the functions below share with this module)
Remote._own = { num = num, round = round, name_of = name_of }
require("vcl_memory").parts(Remote, "vcl_remote_more", { "write", "create", "adopt", "move", "remove", "resize", "refinish", "rename", "catalog" })

return Remote
