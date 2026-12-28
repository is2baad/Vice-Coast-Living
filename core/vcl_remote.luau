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
local Skyline = require("vcl_memory").lazy("vcl_skyline")       -- 0.2 MiB, for a home made in the open air only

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

function Remote.write(list)
    local homes = {}
    for i, h in ipairs(list) do
        homes[i] = { n = h.n, x = h.x, y = h.y, z = h.z, heading = h.heading, w = h.w, d = h.d, slot = h.slot,
            floor = h.floor, name = h.name, door = h.door, site = h.site, unseen = h.unseen, place = h.place, sale = h.sale, finish = Finish.clean(h.finish) }
    end
    local nxt = type(list.next) == "number" and list.next or 1
    for _, h in ipairs(list) do if h.n >= nxt then nxt = h.n + 1 end end
    return { format = Remote.FORMAT, next = nxt, homes = homes }
end

local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- A new home in front of a door. spot = { x, y, z, heading }, opts = { w, d, name, door, site }.
-- Returns the record (already in the list), or nil and a code: full, too_close, bad_spot, too_small, too_large, no_level.
function Remote.create(list, spot, opts)
    opts = opts or {}
    if #list >= Remote.MAX then return nil, "full" end
    if type(spot) ~= "table" or not (num(spot.x) and num(spot.y) and num(spot.z) and num(spot.heading)) then
        return nil, "bad_spot"
    end
    local n, near = type(list.next) == "number" and list.next or 1, {}
    for _, h in ipairs(list) do
        if h.n >= n then n = h.n + 1 end
        if flat(h, spot) < Remote.APART and math.abs(h.z - spot.z) < 2 then return nil, "too_close" end
        if flat(h, spot) < Remote.NEAR then near[#near + 1] = h end
    end
    -- Under the map, whatever the height of the door (seen in game: 60 m under a door of the 30th floor is still
    -- in the open air, 30 m above the street): the first level, from DEPTH under sea level down, that no room of
    -- a neighbouring door uses. A door that is itself under sea level keeps DEPTH between it and its room.
    local top = math.min(spot.z - Shell.STAND - Remote.DEPTH, -Remote.DEPTH)
    local slot, floor = nil, nil
    for s = 0, Remote.SLOTS - 1 do
        local level, free = top - s * Remote.STEP, true
        for _, h in ipairs(near) do
            if math.abs(h.floor - level) < Remote.STEP - 0.01 then
                free = false
                break
            end
        end
        if free then
            slot, floor = s, level
            break
        end
    end
    if not slot then return nil, "no_level" end
    local finish = opts.finish
    if opts.place == "site" and not finish then
        -- The point of a home on open ground is what is seen from it.
        finish = {}
        for k, v in pairs(Remote.NEW) do finish[k] = v end
        for _, p in ipairs(Windows.presets(opts.w or Remote.DEFAULT.w, opts.d or Remote.DEFAULT.d, true)) do
            if p.id == "glass" then finish.windows = p.windows end
        end
    end
    local h, why = Remote.clean({ n = n, x = spot.x, y = spot.y, z = spot.z, heading = spot.heading,
        w = opts.w or Remote.DEFAULT.w, d = opts.d or Remote.DEFAULT.d, slot = slot, floor = floor,
        name = opts.name, door = opts.door, site = opts.site, unseen = opts.unseen, place = opts.place, sale = opts.sale, finish = finish })
    if not h then return nil, why end
    list[#list + 1] = h
    list.next = n + 1
    return h
end

-- The first time the player uses a home that was created from the list: the place he really stands at becomes
-- its door (the files' point may be a little off, or inside a wall; where a person stands is always a good place
-- to come back to). The room does not move in height. Returns the home and "moved", "kept" (he stands too far,
-- or too close to another home's door: the files' point stays) or nil, "seen". The way the door faces is always the one
-- of the files: he may press E while he walks past it, and the room, the gesture and the way out would then be turned
-- along the wall (seen in game, 27 Dec 2026).
function Remote.adopt(list, n, spot)
    local h = Remote.find(list, n)
    if not h or not h.unseen then return nil, "seen" end
    h.unseen = nil
    if type(spot) ~= "table" or not (num(spot.x) and num(spot.y) and num(spot.z) and num(spot.heading)) then
        return h, "kept"
    end
    if flat(h, spot) > Remote.ADOPT or math.abs(h.z - spot.z) > 2 then return h, "kept" end
    for _, o in ipairs(list) do
        if o ~= h and flat(o, spot) < Remote.APART and math.abs(o.z - spot.z) < 2 then return h, "kept" end
    end
    h.x, h.y, h.z = round(spot.x, 0.01), round(spot.y, 0.01), round(spot.z, 0.01)
    return h, "moved"
end

-- A home that stood at a bad place (a roof, a bare wall) goes to a true door: same number, name, room, finish; its
-- furniture and its lease are kept under its number and never look at where the door is. Its room follows under the new
-- door, at the level it had unless a neighbour there uses it. Returns the home and what puts it back as it was (undo),
-- or nil and why: "unknown", "site" (a home on its own ground does not move), "too_close", "bad_spot", "no_level".
function Remote.move(list, n, spot, site)
    local h = Remote.find(list, n)
    if not h then return nil, "unknown" end
    if h.place then return nil, "site" end
    local rest = {}
    for _, o in ipairs(list) do if o ~= h then rest[#rest + 1] = o end end
    rest.next = h.n
    local new, why = Remote.create(rest, spot, { w = h.w, d = h.d, site = site, unseen = true, finish = h.finish })
    if not new then return nil, why end
    -- (create gives the next free number, and the lowest free level: both are put right here)
    local was, kept = {}, true
    for k, v in pairs(h) do was[k] = v end
    for _, o in ipairs(rest) do
        if o ~= new and flat(o, new) < Remote.NEAR and math.abs(o.floor - h.floor) < Remote.STEP - 0.01 then kept = false end
    end
    if kept and h.floor <= new.z - Shell.STAND - Remote.UNDER then new.floor, new.slot = h.floor, h.slot end
    h.x, h.y, h.z, h.heading, h.floor, h.slot = new.x, new.y, new.z, new.heading, new.floor, new.slot
    h.site, h.unseen, h.door = new.site, true, nil
    return h, function()
        for k in pairs(h) do h[k] = nil end
        for k, v in pairs(was) do h[k] = v end
    end
end

function Remote.find(list, n)
    for i, h in ipairs(list) do if h.n == n then return h, i end end
    return nil
end

function Remote.remove(list, n)
    local _, i = Remote.find(list, n)
    if not i then return false end
    table.remove(list, i)
    return true
end

-- New sizes for a room. The front wall's middle stays under the entrance, so furniture near the door stays put.
function Remote.resize(list, n, w, d)
    local h = Remote.find(list, n)
    if not h then return nil, "unknown" end
    local cw, cd = Shell.size(w, d)
    if not cw then return nil, cd end
    -- On open ground nothing says that there is room for more: only the check made when it is built does.
    if h.place and (cw > h.w or cd > h.d) then return nil, "site" end
    h.w, h.d = cw, cd
    return h
end

-- What the room is made of (nil: the bare look). Parts not named are left bare.
function Remote.refinish(list, n, finish)
    local h = Remote.find(list, n)
    if not h then return nil, "unknown" end
    h.finish = Finish.clean(finish)
    return h
end
function Remote.height(h) return Finish.height(h.finish, Shell.HEIGHT) end

function Remote.rename(list, n, name)
    local h = Remote.find(list, n)
    if not h then return nil, "unknown" end
    h.name = name_of(name, n)
    return h
end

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

-- The catalog with one entry per remote home added (ids already in the catalog are left alone).
function Remote.catalog(catalog, list)
    local out, taken = {}, {}
    for _, e in ipairs(catalog or {}) do
        out[#out + 1] = e
        if type(e) == "table" and e.id then taken[e.id] = true end
    end
    for _, h in ipairs(list or {}) do
        if not taken[Remote.id(h)] then out[#out + 1] = Remote.definition(h) end
    end
    return out
end

return Remote
