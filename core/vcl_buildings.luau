-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL buildings: a building has an empty volume behind a corridor wall, and corridor doors that lead to it. The
-- player, as a developer, decides in VCL Studio how that volume is shared: one apartment, or one behind each
-- door. This module holds what is known of each building and turns a LAYOUT into the property definitions
-- (vcl_definition) the rest of VCL uses: Core sells and lets each apartment on its own, Interiors and Architect
-- furnish each one in its own frame, and the room builder is told where each room may stand.
--
-- Vocabulary. The wall is measured along `s` (metres), 0 at the first door, positive to the right when facing
-- into the building. A room is one of the ready-made rooms of the room builder (`KITS`, same order as its own
-- list). A PARTY LINE is the position, along the wall, of the separation between two neighbouring apartments.
--
-- A layout is kept as a short text:  "1/<door>:<kit>,<door>:<kit>/<party line in cm>,..."
--   "1/1:1/"            one apartment behind door 1, 8.5 m room (how The Borough has been since the start)
--   "1/1:4,2:1/-495"    a 5 m studio behind door 1 and an 8.5 m flat behind door 2, separated at s = -4.95 m
--
-- Where the numbers come from: the building's volume, doors and axis are the room builder's own table, measured
-- in game. The fitting rule is the builder's own (same margins), so both always agree. Only the
-- 8.5 m room behind door 1 has been walked through and measured in game; every other room is COMPUTED
-- (shell.measured = false) until it is seen in game.
-- Common subset of Luau and Lua 5.1. No game call. Tested outside the game.

local B = {}

-- Ready-made rooms, in the room builder's order (its `kit` number is the index here).
B.KITS = {
    { name = "Living room 8.5 m", w = 8.5, d = 4.10 },
    { name = "Room 7 m", w = 7.0, d = 3.70 },
    { name = "Living room 6 m", w = 6.0, d = 4.10 },
    { name = "Room 5 m", w = 5.0, d = 3.60 },
}
B.SIDE = 0.131          -- free space the builder keeps between a room and the end of its span
B.FRONT = -0.08         -- the room's depth is the kit's depth plus this
B.SLACK = 0.061         -- the door frame may reach this far past the room's side
B.BACK = 0.6            -- a frame's origin is this far behind the corridor threshold (never change it)
B.WALL = 0.11           -- half thickness of the room's front wall
B.MARGIN = 0.1          -- the furnishing box goes this far into the walls
B.RATE = 7300           -- $ per square metre of room, for a computed apartment
B.VERSION = "1"
-- An apartment built INSIDE a building's own empty volume needs a room builder, a separate script that VCL does not
-- contain. Without it: layouts are ignored and no such apartment is offered; homes are made at the doors instead (vcl_remote).
-- The script says it is there with a file of its own, vcl_builder.luau, that returns true.
local okBuilder, builder = pcall(require, "vcl_builder")
B.BUILDER = okBuilder and builder == true
-- A CUSTOM room: any width and depth, placed where the player wants along the wall. Written in a layout as
--   <door>:c<left>_<right>_<depth>     the room's left and right edges measured from its own door, and its depth,
--                                      in centimetres ("1:c-540_100_480": from 5.4 m left of the door to 1 m right
--                                      of it, 4.8 m deep).
-- A layout is either made of ready-made rooms (with party lines) or of custom rooms (no party line: each room says
-- where it stands). The room builder makes a custom room with wall panels, as it does a bare room.
B.MIN_WIDTH, B.MIN_DEPTH = 3.0, 3.0

B.LIST = {
    {
        id = "borough", name = "The Borough", district = "Tequesta", area = "Tequesta, Vice City", kind = "apartment",
        note = "Upper corridor. Two corridor doors lead to one empty volume, 15 m wide.",
        axis = { ux = -0.64279, uy = 0.76604 },        -- into the building, from the corridor
        floor = 116.50, depth = 5.47, hall = 1.81, door = 1.22, height = 3.15,
        back = 2.95,       -- from an inner door to where a person stands in the corridor (the hall, then vcl_methods.BACK)
        -- Inner doors (at the end of each entrance hall), with how far the volume goes on both sides of each.
        doors = {
            { x = -862.258, y = -1558.220, lo = -14.35, hi = 0.68, unit = "borough.apt1" },
            { x = -866.854, y = -1562.077, lo = -8.35, hi = 6.68, unit = "borough.apt2" },
        },
        -- The layout the building has when the player never chose one, and the catalog entry measured in game.
        default = "1/1:1/", measured = { door = 1, kit = 1 }, verified = true,
        gps = { x = -861.10, y = -1559.61, z = 117.50 },
    },
}

-- Surveyed sites join the list (never twice the same id; a site cannot replace a building measured in game).
-- B.PLACES: the addresses, one per building with a true entrance (vcl_sites.places), where homes behind a door can be
-- made. Nothing is built inside them, so they have no volume and no layout: they are kept apart from B.LIST.
-- B.OF: the address each surveyed site belongs to.
-- The buildings of vcl_sites are read from a text when a field of theirs is asked: keep the id of one, not its fields, and
-- ask the cheapest first (id, verified and place are known without reading it).
B.PLACES, B.OF = {}, {}
local ROOFS = nil
do
    local ok, sites = pcall(require, "vcl_sites")
    if not ok or type(sites) ~= "table" then sites = {} end
    local known = {}
    for _, b in ipairs(B.LIST) do known[b.id] = true end
    for _, s in ipairs(sites) do
        if not known[s.id] then
            known[s.id] = true
            B.LIST[#B.LIST + 1] = s
        end
    end
    for _, p in ipairs(sites.places or {}) do
        if not known[p.id] then
            known[p.id] = true
            B.PLACES[#B.PLACES + 1] = p
        end
    end
    for id, main in pairs(sites.of or {}) do
        if known[id] and known[main] then B.OF[id] = main end
    end
    ROOFS = sites.roofs
end

local floor = math.floor
local function r2(v) return floor(v * 100 + 0.5) / 100 end

-- Every building there is a word to say about: the surveyed volumes, then the addresses.
function B.all()
    local out = {}
    for _, b in ipairs(B.LIST) do out[#out + 1] = b end
    for _, p in ipairs(B.PLACES) do out[#out + 1] = p end
    return out
end

-- How many buildings the phone lists: the addresses, and the buildings measured in game.
function B.count()
    local n = #B.PLACES
    for _, b in ipairs(B.LIST) do if b.verified ~= false then n = n + 1 end end
    return n
end

-- The address a building is listed under: two surveyed floors of one tower are one address.
function B.main(id) return B.OF[id] or id end

-- Is this door one that opens on a roof or on a high deck, for the map files? (x, y, z): the middle of the door, on the
-- floor.
function B.roof(x, y, z)
    if not ROOFS then return false end
    local cell = ROOFS.cell
    for a = math.floor((x - 1.5) / cell), math.floor((x + 1.5) / cell) do
        for b = math.floor((y - 1.5) / cell), math.floor((y + 1.5) / cell) do
            for rx, ry, rz in string.gmatch(ROOFS.cells[a .. ":" .. b] or "", "(%d+) (%d+) (-?%d+)") do
                if (a * cell + rx / 10 - x) ^ 2 + (b * cell + ry / 10 - y) ^ 2 < 1.5 ^ 2 and math.abs(rz / 10 - z) < 1.5 then return true end
            end
        end
    end
    return false
end

-- Metres above the street of the nearest address (60 m around at most), or nil when none is near. z: the ground there.
B.HIGH = 8              -- metres: higher than this in the open air is a roof or a deck

-- The catalog with the buildings' apartments as the layouts say. `plans`: { [building id] = layout text }.
-- An apartment that is exactly the one measured in game keeps its hand-written catalog entry. A layout that
-- cannot be read or built is ignored (the building keeps its default) and reported in `problems`.
-- Returns the new list, and the problems as { { building, code }, ... }.
function B.catalog(static, plans)
    local out, problems, done = {}, {}, {}
    local units_of = {}
    -- (a surveyed site names its apartments after itself: it is not read for that)
    for _, b in ipairs(B.LIST) do
        for _, d in ipairs(rawget(b, "doors") or {}) do units_of[d.unit] = b end
    end
    for _, e in ipairs(static) do
        local stem = type(e) == "table" and type(e.id) == "string" and string.match(e.id, "^(.+)%.apt%d+$")
        local b = stem and not units_of[e.id] and B.get(stem)
        for _, d in ipairs(b and b.doors or {}) do
            if d.unit == e.id then units_of[e.id] = b end
        end
    end
    if not B.BUILDER then
        for _, e in ipairs(static) do
            if not (type(e) == "table" and units_of[e.id]) then out[#out + 1] = e end
        end
        return out, problems
    end
    local function units(b)
        local text = type(plans) == "table" and plans[b.id] or nil
        if text ~= nil then
            local plan, code = B.decode(text)
            local list = plan and B.solve(b, plan)
            if list then return list, text end
            if plan then code = select(2, B.solve(b, plan)) end
            problems[#problems + 1] = { building = b.id, code = code or "damaged" }
        end
        if b.default == nil then return {}, nil end
        return B.solve(b, B.decode(b.default)), b.default
    end
    local function add(b, at)
        if done[b.id] then return end
        done[b.id] = true
        local list = units(b)
        local original = {}
        for _, e in ipairs(static) do
            if type(e) == "table" and units_of[e.id] == b then original[e.id] = e end
        end
        for _, u in ipairs(list) do
            local keep = original[u.unit]
            local def = B.definition(b, u, keep)
            if keep and def.shell.measured then
                out[#out + 1] = keep
            else
                -- A price or a name set by hand in the catalog stays the apartment's.
                if keep and keep.name then def.name = keep.name end
                out[#out + 1] = def
            end
        end
    end
    for _, e in ipairs(static) do
        local b = type(e) == "table" and units_of[e.id] or nil
        if b then add(b) else out[#out + 1] = e end
    end
    for _, b in ipairs(B.LIST) do add(b) end
    return out, problems
end

-- The volumes the room builder does not know by itself (surveyed sites that have a layout), in its own form:
-- { name, ux, uy, z, depth, sas, door, doors = { { x, y, lo, hi } } }.
function B.volumes(plans)
    local out = {}
    if not B.BUILDER then return out end
    for _, b in ipairs(B.LIST) do
        if b.verified == false and type(plans) == "table" and plans[b.id] ~= nil then
            local doors = {}
            for n, d in ipairs(b.doors) do doors[n] = { x = d.x, y = d.y, lo = d.lo, hi = d.hi } end
            out[#out + 1] = { name = b.name, ux = b.axis.ux, uy = b.axis.uy, z = b.floor, depth = b.depth,
                sas = b.hall, door = b.door, doors = doors }
        end
    end
    return out
end

-- What to look at, in this order, the first time one goes to a surveyed site.
B.CHECKS = {
    "Can you walk to the corridor (lift or stairs)?",
    "Is the door there, closed, with a plain wall behind?",
    "Bare room built: are you and the walls drawn inside?",
    "Is the ceiling high enough, and is there a floor?",
    "Is anything of the building inside the room?",
}

-- Corridor doors that have no apartment in the layout the player chose: { { x, y, z }, ... } (their thresholds).
-- The room builder takes away a room it may have built there. Only for a building with a layout of its own: a
-- building left on its default layout is never touched.
function B.spare(plans)
    local out = {}
    if not B.BUILDER then return out end
    for _, b in ipairs(B.LIST) do
        local text = type(plans) == "table" and plans[b.id] or nil
        local plan = text ~= nil and B.decode(text) or nil
        local list = plan and B.solve(b, plan) or nil
        if list then
            local used = {}
            for _, u in ipairs(list) do used[u.door] = true end
            for n, d in ipairs(b.doors) do
                if not used[n] then
                    out[#out + 1] = { x = r2(d.x - b.axis.ux * b.hall), y = r2(d.y - b.axis.uy * b.hall), z = b.floor + 1 }
                end
            end
        end
    end
    return out
end

-- What the room builder needs to know about an apartment: its span and its room, measured from its own door.
function B.room_of(def)
    local s = type(def) == "table" and def.shell or nil
    local d = s and s.doors and s.doors[1]
    if not d then return nil end
    if def.planned and s.custom and type(s.size) == "table" then
        return { lo = d.lo, hi = d.hi, w = s.size.width, d = s.size.depth }
    end
    return { lo = d.lo, hi = d.hi, kit = def.planned and s.kit or nil }
end

-- Seldom asked for: in vcl_buildings_more, loaded when they are asked for.
-- (what the functions below share with this module)
B._own = { r2 = r2 }
require("vcl_memory").parts(B, "vcl_buildings_more", { "get", "reachable", "above_street", "at", "extent", "decode", "encode", "fit", "party_range",
    "solve", "definition", "layouts", "summary" })

return B
