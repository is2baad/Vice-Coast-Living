-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL property definition: the one description of a home that every module reads (Core, doors, map, Interiors,
-- Architect, Studio). This module documents the format and checks a definition before it is used. No game call.
--
-- A definition is a table of the catalog (vcl_catalog):
--
--   id, name, price            required (see vcl_core for the rules)
--   building                   optional text: the building this home belongs to ("borough"); several homes of one
--                              building share it
--   kind, district, description  optional texts
--   experimental = true        the home is NOT offered for sale: its interior or its access is not validated in
--                              game yet. Core leaves such entries out unless it is started with experimental = true.
--   entry = { x, y, z }        where the player arrives (threshold of the door): GPS, map icon, "on site" checks
--   doors = { { x, y, z, hash }, ... }   original doors of the game that open for the owner (optional)
--   frame = { x, y, z, heading, n }      the home's own origin and heading (radians). Furniture and walls are stored
--                              against it: NEVER change a frame once players have furniture; add one with n + 1.
--   interior = { box, ... }    where the owner may furnish and build: turned boxes
--                              { x, y, hx, hy, heading, zmin, zmax } (centre, half sizes, floor and ceiling heights)
--   exterior = { box, ... }    private outdoor areas, same boxes (optional)
--   levels = { { z, height }, ... }      storeys, z measured from the frame (for VCL Studio)
--   shell = { ... }            ONLY for a home built in an empty volume of a building (no room of the game there):
--       axis = { ux, uy }      unit vector of the corridor wall the room stands behind
--       floor = z              height of the floor of the built room
--       depth, hall, door      metres: depth of the volume behind the inner door, depth of the entrance hall
--                              (corridor door to inner door), width of the door
--       doors = { { x, y, lo, hi }, ... }   corridor doors that may lead to it, each with how far the room may
--                              slide along the wall on both sides (lo <= 0 <= hi)
--       size = { width, depth, height }     the room that is built
--       offset                 how far the room is slid along the wall from the door (metres)
--       camera = { ... }       free-form constraints for the camera inside (kept as they are)
--       kit                    number of the ready-made room (vcl_buildings.KITS), when the layout sets it
--       measured = true/false  false while the numbers come from data and not from a room really built in game
--   planned = true             the apartment comes from a layout the player chose in VCL Studio (vcl_buildings)
--   remote = { ... }           ONLY for a remote home (vcl_remote): its room is not behind its door but straight
--                              under it, and the player is taken there by a scripted passage.
--       floor = z              height of the room's floor
--       width, depth           the room, metres
--       heading                the way INTO the room (radians), the way the player faced the door
--       door = { x, y, z, heading }   where the player stands at the door (the same point as `entry`)
--
-- What is specific to one home is ONLY in its definition. The first home built this way (The Borough) has its
-- shell numbers in the historical room builder; they are repeated in its definition so that a second building
-- can be described the same way.
-- Common subset of Luau and Lua 5.1. Tested outside the game.

local D = {}

local function num(v) return type(v) == "number" and v == v and v > -1e6 and v < 1e6 end
local function point(p) return type(p) == "table" and num(p.x) and num(p.y) and num(p.z) end

local function box(b)
    return type(b) == "table" and num(b.x) and num(b.y) and num(b.hx) and num(b.hy) and b.hx > 0 and b.hy > 0
        and num(b.heading) and num(b.zmin) and num(b.zmax) and b.zmax > b.zmin
end

-- Checks what Core does not: the parts used to furnish and to build. Returns true, or false and a list of
-- messages (English, for the log).
function D.check(e)
    local errors = {}
    local function bad(text) errors[#errors + 1] = tostring(e and e.id or "?") .. ": " .. text end
    if type(e) ~= "table" then return false, { "not a table" } end
    if e.building ~= nil and (type(e.building) ~= "string" or not e.building:match("^[a-z0-9_%-]+$")) then
        bad("building must be a short lowercase name")
    end
    if e.experimental ~= nil and type(e.experimental) ~= "boolean" then bad("experimental must be true or false") end
    if e.entry ~= nil and not point(e.entry) then bad("entry needs x, y, z") end
    if e.frame ~= nil then
        local f = e.frame
        if not (point(f) and num(f.heading)) then bad("frame needs x, y, z, heading") end
        if type(f) == "table" and f.n ~= nil and (not num(f.n) or f.n < 1 or f.n % 1 ~= 0) then bad("frame.n must be 1, 2, 3...") end
    end
    for _, field in ipairs({ "interior", "exterior" }) do
        if e[field] ~= nil then
            if type(e[field]) ~= "table" then
                bad(field .. " must be a list of boxes")
            else
                for i, b in ipairs(e[field]) do
                    if not box(b) then bad(field .. " box " .. i .. " is incomplete or flat") end
                end
            end
        end
    end
    if (e.interior ~= nil and #e.interior > 0) and e.frame == nil then bad("an interior needs a frame") end
    if e.levels ~= nil then
        if type(e.levels) ~= "table" or #e.levels == 0 then
            bad("levels must list at least one storey")
        else
            for i, l in ipairs(e.levels) do
                if type(l) ~= "table" or not num(l.z) or not num(l.height) or l.height < 2 or l.height > 12 then
                    bad("level " .. i .. " needs z and a height between 2 and 12 m")
                end
            end
        end
    end
    local s = e.shell
    if s ~= nil then
        if type(s) ~= "table" then
            bad("shell must be a table")
        else
            local a = s.axis
            if type(a) ~= "table" or not num(a.ux) or not num(a.uy) or math.abs(a.ux * a.ux + a.uy * a.uy - 1) > 0.01 then
                bad("shell.axis must be a unit vector (ux, uy)")
            end
            if not num(s.floor) then bad("shell.floor is missing") end
            for _, k in ipairs({ "depth", "hall", "door" }) do
                if not num(s[k]) or s[k] <= 0 then bad("shell." .. k .. " must be a length in metres") end
            end
            if type(s.doors) ~= "table" or #s.doors == 0 then
                bad("shell.doors must list at least one corridor door")
            else
                for i, d in ipairs(s.doors) do
                    if type(d) ~= "table" or not (num(d.x) and num(d.y) and num(d.lo) and num(d.hi)) or d.lo > 0 or d.hi < 0 then
                        bad("shell door " .. i .. " needs x, y and lo <= 0 <= hi")
                    end
                end
            end
            local z = s.size
            if z ~= nil and (type(z) ~= "table" or not (num(z.width) and num(z.depth) and num(z.height))
                or z.width < 3 or z.depth < 3 or z.height < 2.4) then
                bad("shell.size needs a width and a depth of 3 m or more, and a height of 2.4 m or more")
            end
            if type(z) == "table" and num(z.depth) and num(s.depth) and z.depth > s.depth + 0.01 then
                bad("the room is deeper than the volume behind the inner door")
            end
            if s.measured ~= nil and type(s.measured) ~= "boolean" then bad("shell.measured must be true or false") end
            -- `planned`: the player laid this apartment out himself in VCL Studio (vcl_buildings).
            if e.experimental ~= true and e.planned ~= true and s.measured == false then
                bad("a home whose shell is not measured in game must be experimental, or planned by the player")
            end
        end
    end
    local r = e.remote
    if r ~= nil then
        if type(r) ~= "table" then
            bad("remote must be a table")
        else
            if not num(r.floor) then bad("remote.floor is missing") end
            if not num(r.width) or not num(r.depth) or r.width < 3 or r.depth < 3 or r.width > 25 or r.depth > 25 then
                bad("remote needs a width and a depth between 3 and 25 m")
            end
            if not num(r.heading) then bad("remote.heading is missing") end
            if not (point(r.door) and num(r.door.heading)) then bad("remote.door needs x, y, z, heading") end
            if r.place == "site" then
                if point(r.door) and num(r.floor) and math.abs(r.door.z - 1 - r.floor) > 0.5 then bad("a home on site stands at the height of its door") end
            elseif point(r.door) and num(r.floor) and math.abs(r.door.z - r.floor) < (r.floor > r.door.z and 19 or 20) then
                bad("a remote room must be at least 20 m under its door, or above it")
            end
            if s ~= nil then bad("a home is either built behind its door (shell) or remote, not both") end
            if e.frame == nil or e.interior == nil or #e.interior == 0 then bad("a remote home needs its frame and interior") end
        end
    end
    return #errors == 0, errors
end

-- The definitions a player may buy: everything that is not experimental (or everything, when asked).
function D.offered(catalog, with_experimental)
    local out = {}
    for _, e in ipairs(catalog or {}) do
        if type(e) ~= "table" or e.experimental ~= true or with_experimental == true then out[#out + 1] = e end
    end
    return out
end

-- The homes of one building.
function D.of_building(catalog, building)
    local out = {}
    for _, e in ipairs(catalog or {}) do
        if type(e) == "table" and e.building == building then out[#out + 1] = e end
    end
    return out
end

return D
