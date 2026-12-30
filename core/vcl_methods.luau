-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL methods: how a home is made. One answer for every property and every surveyed building, so that the
-- menus, the phone and VCL Studio speak of all of them in the same words (the hybrid system).
-- Pure: no game call, no storage.
--
--   native       the game's own interior, opened by VCL (Capri Villa)
--   physical     a room built by VCL inside the building's real empty volume (The Borough)
--   standalone   a home of ours on a free plot, in the open air: one walks in
--   remote       a private room of ours under the map, reached from the door by a short scripted passage
--   unverified   a building found by the offline survey that nobody has stood in front of yet
--   unsupported  a building the player marked as unusable (no way to its door)
local M = {}

M.NATIVE, M.PHYSICAL, M.REMOTE, M.UNVERIFIED, M.UNSUPPORTED = "native", "physical", "remote", "unverified", "unsupported"
M.STANDALONE = "standalone"
M.ORDER = { M.NATIVE, M.PHYSICAL, M.STANDALONE, M.REMOTE, M.UNVERIFIED, M.UNSUPPORTED }
M.LABEL = {
    native = "Game interior",
    physical = "Built inside the building",
    standalone = "House on its own ground",
    remote = "Private room at the door",
    unverified = "Not visited yet",
    unsupported = "Marked as not usable",
}
M.HELP = {
    native = "The interior the game already has. VCL opens its doors.",
    physical = "A room built in the real empty space behind the corridor wall.",
    standalone = "A house of its own on open ground. You walk straight in.",
    remote = "A room of its own, reached from the door. Works at any door.",
    unverified = "Found on the map files, never seen in game. Create a home there and go to its door.",
    unsupported = "You marked it. Clear the mark to try again.",
}
-- Addresses that are not for living: a till, a doctor's bed, a jeweller's window or an armoury stands within a few metres
-- of their doors (the pieces of the map files, 27 Dec 2026), cells or evidence rooms of the law, or the game was seen
-- there: a store room, the house of a main character, the prison of Hamlet. One may still make a home there; the page
-- warns, and no home is ever moved there by VCL.
M.SHOPS = " at_m792_459 at_m884_65 at_m612_m180 at_m1031_m2675 at_m529_698 at_1198_2185 at_1691_66 at_m1274_807 at_m1324_630"
    .. " at_m1297_452 at_m1303_m404 at_m2777_4562 at_m6836_m8 at_m4901_m3396 at_m1126_6488 at_m3171_m6669 at_m539_m116"
    .. " at_m283_3735 at_1765_m147 at_m1301_646 at_m6847_m130 at_m344_3755 at_m5351_3511 at_m2294_m5518"
    .. " at_m2771_m2904 at_m7548_1960 at_m7658_4690 "
M.CAREFUL = "Shops or public services use these doors. Another address will feel more like home."

-- Metres from a door's threshold back into the corridor: where a person stands to open it. The survey's own
-- "gps" point of each site is at this distance from its first door (checked in game at one site, 24 Dec 2026).
M.BACK = 1.14
M.NEAR = 4          -- metres: a home created this close to a surveyed door belongs to that building

-- How homes are made in a surveyed building. b: a building of vcl_buildings, or a row of its summary.
-- facts = { units = apartments of a Studio layout applied there, remote = remote homes at its doors,
--           visited = the player stood at one of its doors (a remote home of his was entered there),
--           mark = "bad" when the player marked it as unusable, builder = false without a room builder }
function M.of_building(b, facts)
    facts = facts or {}
    if type(b) ~= "table" then return M.UNSUPPORTED end
    if b.verified ~= false and facts.builder ~= false then return M.PHYSICAL end
    if facts.mark == "bad" then return M.UNSUPPORTED end
    if b.verified ~= false then return M.REMOTE end          -- seen in the game, and no room builder here
    if (facts.remote or 0) > 0 and facts.visited then return M.REMOTE end
    -- A layout from the Studio is built in the real volume, but nobody has seen this volume: still to visit.
    return M.UNVERIFIED
end

-- What one is to look for at an address (kind of vcl_sites.places).
M.WAY = {
    street = "A front door on the street",
    lobby = "A door inside its lobby",
    upstairs = "A corridor door upstairs. Take the lift",
}

-- Where a person stands in front of door n of a building, looking at it: { x, y, z, heading }.
-- z is the height the game reports for a standing person (one metre above the floor).
-- A door of a surveyed volume is a point on the face of the volume, looking along the building's axis. A door of an
-- address is the middle of its leaf, and says itself which way the building is: one stands a metre before it.
M.BEFORE = 1

-- The surveyed door nearest to a point, within M.NEAR and on the same floor: building id, door number, metres.
M.SPREAD = 90           -- metres: no door of a building is further than this from its first one

-- A TRUE DOOR ------------------------------------------------------------------------------------------------
-- A home behind a door needs a door: one a person reaches from the street or from a corridor. Never a roof, never a bare
-- wall. The game lists few of its doors to a script (the leaves of the corridors are scenery), so the map files say the
-- rest.
--   look = { x, y, z, heading             where the player stands
--            found = { { id, x, y, z } }  the doors the game knows around him (Ports.world().doors)
--            leaf = { x, y, z, h, width } the leaf of an interior the map files know there (vcl_entry.nearby), or nil
--            buildings = vcl_buildings }
-- Returns { how = "address" | "leaf" | "door", heading, id (the game's door), site } ; or nil and why: "roof", "wall".
M.REACH = 3             -- metres: how far a door the game knows may be
M.NO_DOOR = {
    roof = "This is a roof or a deck. A home needs a door people reach from the street or a corridor.",
    wall = "There is no door here. Stand in front of a real door, or pick one in Buildings.",
}

-- Homes made before that rule may stand on a roof or against a wall. Why this one cannot stay where it is ("roof",
-- "wall"), or nil when it is all right, or when nothing proves it wrong. leaf: as above, around the home's own spot.
function M.misplaced(h, leaf, B)
    -- On its own ground it has a door of its own; filed under a building, it was made at one of its doors.
    if type(h) ~= "table" or h.place or h.site then return nil end
    local ok, why = M.true_door({ x = h.x, y = h.y, z = h.z, heading = h.heading, leaf = leaf, buildings = B,
        found = h.door and { { id = h.door, x = h.x, y = h.y, z = h.z } } or nil })
    if ok then return nil end
    return why
end

-- Where a misplaced home could go: the nearest true entrance nobody uses. The doors of its own building come first,
-- because they are the nearest ones on the map, whatever the height. taken: { { x, y, z } }, the doors in use.
-- Returns { site, door, spot, name, model, kind, metres (on the map) } or nil.
M.GAP = 3.05            -- metres: two properties cannot have their doors closer than 3 m (vcl_core)

-- The facts of every building at once, for the pages that list hundreds of them: facts(b) then costs nothing. A home
-- counts for the building it was made at and for the address that building belongs to.
function M.facts(homes, marks, main, builder)
    local by = {}
    local function add(id, h)
        local f = by[id]
        if not f then f = { remote = 0, visited = false } by[id] = f end
        f.remote = f.remote + 1
        if not h.unseen then f.visited = true end
    end
    for _, h in ipairs(homes or {}) do
        if type(h.site) == "string" then
            add(h.site, h)
            local up = main and main(h.site) or h.site
            if up ~= h.site then add(up, h) end
        end
    end
    local plain = { remote = 0, visited = false, builder = builder }        -- nearly all of them: one table for all
    return function(b)
        local f = by[b.id]
        -- (rawget: asked in the plain way, each of the 400 buildings was decoded whole, at every save of the homes)
        local units = rawget(b, "units")
        if not f and units == nil and not (marks and marks[b.id]) then return plain end
        return { units = units, remote = f and f.remote or 0, visited = f and f.visited or false, mark = marks and marks[b.id] or nil, builder = builder }
    end
end

-- How many buildings of each method: { native = 0, physical = 1, remote = 2, unverified = 164, unsupported = 0 }.
-- facts_of(b) gives the facts of one building (see of_building).
function M.count(list, facts_of)
    local out = {}
    for _, k in ipairs(M.ORDER) do out[k] = 0 end
    for _, b in ipairs(list or {}) do
        local k = M.of_building(b, facts_of and facts_of(b) or nil)
        out[k] = out[k] + 1
    end
    return out
end

-- What the game tells VCL Studio about the buildings, kept by VISE on disk: only what the files do not already
-- say. { [building id] = "<method>|<homes at its doors>" } for the buildings that have a home at a door or a mark.
M.SHARED_KEY = "vcl_site_methods"
function M.report(list, facts_of)
    local out = {}
    for _, b in ipairs(list or {}) do
        local f = facts_of and facts_of(b) or nil
        local n = f and tonumber(f.remote) or 0
        local m = M.of_building(b, f)
        if type(b.id) == "string" and (n > 0 or m == M.UNSUPPORTED) then
            out[b.id] = m .. "|" .. math.floor(n)
        end
    end
    return out
end

-- Seldom asked for: in vcl_methods_more, loaded when they are asked for.
require("vcl_memory").parts(M, "vcl_methods_more", { "warning", "of_definition", "spot", "nearest", "true_door", "way_out" })

return M
