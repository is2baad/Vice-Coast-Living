-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_remote that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local Shell = require("vcl_shell")
local Finish = require("vcl_finishes")
local Windows = require("vcl_windows")
local Remote = require("vcl_remote")
local own = require("vcl_remote")._own
local num, round, name_of = own.num, own.round, own.name_of
local Page = {}

function Page.write(list)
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
function Page.create(list, spot, opts)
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
function Page.adopt(list, n, spot)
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
function Page.move(list, n, spot, site)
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
function Page.remove(list, n)
    local _, i = Remote.find(list, n)
    if not i then return false end
    table.remove(list, i)
    return true
end
-- New sizes for a room. The front wall's middle stays under the entrance, so furniture near the door stays put.
function Page.resize(list, n, w, d)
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
function Page.refinish(list, n, finish)
    local h = Remote.find(list, n)
    if not h then return nil, "unknown" end
    h.finish = Finish.clean(finish)
    return h
end
function Page.rename(list, n, name)
    local h = Remote.find(list, n)
    if not h then return nil, "unknown" end
    h.name = name_of(name, n)
    return h
end
-- The catalog with one entry per remote home added (ids already in the catalog are left alone).
function Page.catalog(catalog, list)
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

return require("vcl_memory").page("vcl_remote_more", Page)
