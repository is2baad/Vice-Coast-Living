-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL project: the one description of a furnished home shared by VCL Interiors (in the game) and VCL Studio
-- (in the browser). A plain table that is also valid JSON, versioned, in the property's OWN frame: x to the
-- right, y forward, z up, metres, angles in degrees, origin at the property's frame. Nothing in it depends
-- on where the property stands in the world, so a project can be drawn without the game.
--
--   { format = "vcl-project", version = 1,
--     property = { id, name },
--     frame = { x, y, z, heading },            -- where the frame stands in the world (heading in radians); informative
--     zones = { { kind = "interior" | "exterior", x, y, hx, hy, angle, zmin, zmax } },   -- the home's limits
--     floors = { { name, z, height } },
--     models = { "model_name", ... },
--     items = { { model_index, x, y, z, angle, flags }, ... },                           -- packed: one row per item
--     walls = { { x1, y1, x2, y2, z, style, at, width, ... }, ... },    -- version 2, optional: see vcl_architect
--     meta = { ... } }                         -- free: author, note, app; never read by the game
--
-- flags: bit 0 no collision, bit 1 light on, bits 2-4 light colour, bit 5 strong light (see vcl_lights).
--     lift = "b-2.00",                         -- optional: where the player wants a private lift (vcl_private_lift)
--     doors = { { wall, opening, model, hinge, swing, open }, ... },       -- optional: the doors of these openings
-- Version 2 is version 1 plus `walls` (partitions drawn by the player: two ends, the floor they stand on, a
-- finish letter, then the openings as pairs "distance from the first end, width"). A project without walls is
-- still written as version 1, so it stays readable by an older game. A project WITHOUT the walls field says
-- nothing about walls: importing it leaves the walls of the home alone.
-- Rounded as the save rounds: centimetres and tenths of a degree, so nothing drifts over round trips.
-- Common subset of Luau and Lua 5.1.

local G = require("vcl_geometry")
local Architect = require("vcl_architect")
local Finish = require("vcl_finishes")
local Own = require("vcl_private_lift")

local Project = {}
Project.FORMAT = "vcl-project"
Project.VERSION = 2
Project.MAX_ITEMS = 400
Project.MAX_MODELS = 400
Project.MAX_ZONES = 16
Project.MAX_FLOORS = 16
Project.MAX_NATIVES = 200

local floor = math.floor
local function r2(v) return floor(v * 100 + 0.5) / 100 end
local function r1(v) return floor(v * 10 + 0.5) / 10 end
local function num(v) return type(v) == "number" and v == v and v > -1e7 and v < 1e7 end

-- o: id, name, frame { x, y, z, heading }, zones (world, with .kind), items (world: model, x, y, z, h, flags)
function Project.build(o)
    local f = o.frame
    local p = {
        format = Project.FORMAT, version = Project.VERSION,
        property = { id = o.id, name = o.name or o.id },
        frame = { x = r2(f.x), y = r2(f.y), z = r2(f.z), heading = floor(f.heading * 10000 + 0.5) / 10000 },
        zones = {}, floors = {}, models = {}, items = {},
        meta = o.meta or { app = "VCL Interiors" },
    }
    local levels, seen = {}, {}
    for i, z in ipairs(o.zones or {}) do
        local lx, ly, _, lh = G.to_local(f, z.x, z.y, f.z, z.heading or 0)
        p.zones[i] = { kind = z.kind or "interior", x = r2(lx), y = r2(ly), hx = r2(z.hx), hy = r2(z.hy),
            angle = r1(G.deg(G.norm(lh))), zmin = r2(z.zmin - f.z), zmax = r2(z.zmax - f.z) }
        local key = p.zones[i].zmin
        if p.zones[i].kind == "interior" and not seen[key] then
            seen[key] = true
            levels[#levels + 1] = { z = key, height = r2(z.zmax - z.zmin) }
        end
    end
    table.sort(levels, function(a, b) return a.z < b.z end)
    -- o.levels: the storeys of the home when it has several inside one zone ({ z, height } from the frame).
    if o.levels and #o.levels > 0 then
        levels = {}
        for i, l in ipairs(o.levels) do levels[i] = { z = r2(l.z), height = r2(l.height) } end
    end
    for i, l in ipairs(levels) do p.floors[i] = { name = "Level " .. i, z = l.z, height = l.height } end
    local index = {}
    for i, it in ipairs(o.items or {}) do
        local mi = index[it.model]
        if not mi then
            mi = #p.models + 1
            p.models[mi] = it.model
            index[it.model] = mi
        end
        local lx, ly, lz, lh = G.to_local(f, it.x, it.y, it.z, it.h or 0)
        p.items[i] = { mi, r2(lx), r2(ly), r2(lz), r1(G.deg(G.norm(lh))) % 360, floor(it.flags or 0) % 64 }
    end
    -- o.natives (optional): objects of the game itself seen in the home, for display only in VCL Studio
    -- ({ model = the game's hash as text, x, y, z, heading }, world). Never read back by the game.
    if o.natives and #o.natives > 0 then
        p.natives = {}
        for i, n in ipairs(o.natives) do
            if i > Project.MAX_NATIVES then break end
            local lx, ly, lz, lh = G.to_local(f, n.x, n.y, n.z, n.heading or 0)
            p.natives[i] = { tostring(n.model), r2(lx), r2(ly), r2(lz), r1(G.deg(G.norm(lh))) % 360 }
        end
    end
    -- o.walls (optional): the player's partitions, already in the property's frame (vcl_architect walls).
    if o.walls then
        p.walls = {}
        for i, w in ipairs(o.walls) do
            local n = Architect.normalize(w)
            local row = { n.x1, n.y1, n.x2, n.y2, n.z, n.style }
            for _, op in ipairs(n.openings) do
                row[#row + 1] = op.at
                row[#row + 1] = op.width
            end
            p.walls[i] = row
            for k, op in ipairs(n.openings) do
                local dr = op.door
                if dr then
                    p.doors = p.doors or {}
                    p.doors[#p.doors + 1] = { i, k, dr.model, dr.hinge, dr.swing, dr.open and 1 or 0 }
                end
            end
        end
    end
    -- o.finish (optional): what the room is made of, { walls, floor, ceiling, light } (vcl_finishes). A game or a
    -- Studio that does not know the field passes over it.
    p.finish = Finish.clean(o.finish)
    -- o.lift (optional): where the private lift of the home is, or is wanted.
    p.lift = Own.parse(o.lift) and o.lift or nil
    if not (p.walls and #p.walls > 0) then p.version = 1 end
    return p
end

local function wall_of(row)
    if type(row) ~= "table" or #row < 6 or (#row - 6) % 2 ~= 0 then return nil end
    local w = { x1 = row[1], y1 = row[2], x2 = row[3], y2 = row[4], z = row[5], style = row[6], openings = {} }
    for i = 7, #row, 2 do w.openings[#w.openings + 1] = { at = row[i], width = row[i + 1] } end
    return w
end

-- The walls of a checked project, in the property's frame; nil when the project says nothing about walls.
function Project.walls(p)
    if type(p.walls) ~= "table" then return nil end
    local out = {}
    for i, row in ipairs(p.walls) do out[i] = wall_of(row) end
    -- A door this version does not know, or for an opening that is not there, is left out: the opening stays free.
    for _, r in ipairs(type(p.doors) == "table" and p.doors or {}) do
        local w = type(r) == "table" and out[r[1]] or nil
        local op = w and w.openings[r[2]] or nil
        if op then op.door = Architect.door({ model = r[3], hinge = r[4], swing = r[5], open = r[6] == 1 }) end
    end
    return out
end

-- What a project says its room is made of: only what this version knows; nil when it says nothing.
function Project.finish(p) return Finish.clean(p.finish) end

-- Where a project puts the private lift, as it is written ; nil when it says nothing. Judged by vcl_private_lift.
function Project.lift(p) return type(p.lift) == "string" and p.lift or nil end

-- True, or nil and a code. Refuses anything the game should not act on; never repairs silently.
function Project.check(p)
    if type(p) ~= "table" or p.format ~= Project.FORMAT then return nil, "not_a_project" end
    if type(p.version) ~= "number" or p.version < 1 then return nil, "not_a_project" end
    if p.version > Project.VERSION then return nil, "newer" end
    if type(p.property) ~= "table" or type(p.property.id) ~= "string" or p.property.id == "" then return nil, "no_property" end
    if type(p.models) ~= "table" or type(p.items) ~= "table" then return nil, "damaged" end
    if #p.items > Project.MAX_ITEMS then return nil, "limit" end
    if #p.models > Project.MAX_MODELS then return nil, "limit" end
    for i = 1, #p.models do
        local m = p.models[i]
        if type(m) ~= "string" or #m == 0 or #m > 80 or m:find("[^%w_]") then return nil, "bad_model" end
    end
    for i = 1, #p.items do
        local it = p.items[i]
        if type(it) ~= "table" then return nil, "damaged" end
        local mi = it[1]
        if type(mi) ~= "number" or mi ~= floor(mi) or mi < 1 or mi > #p.models then return nil, "damaged" end
        for k = 2, 5 do
            if not num(it[k]) then return nil, "damaged" end
        end
        if it[6] ~= nil and (type(it[6]) ~= "number" or it[6] < 0 or it[6] > 63 or it[6] ~= floor(it[6])) then return nil, "damaged" end
    end
    if p.walls ~= nil then
        if type(p.walls) ~= "table" then return nil, "damaged" end
        if #p.walls > Architect.MAX_WALLS then return nil, "limit" end
        for i = 1, #p.walls do
            local w = wall_of(p.walls[i])
            if not w or not Architect.check(w) then return nil, "bad_wall" end
        end
    end
    if p.doors ~= nil and (type(p.doors) ~= "table" or #p.doors > Architect.MAX_WALLS * 8) then return nil, "damaged" end
    if p.zones ~= nil then
        if type(p.zones) ~= "table" or #p.zones > Project.MAX_ZONES then return nil, "damaged" end
        for i = 1, #p.zones do
            local z = p.zones[i]
            if type(z) ~= "table" or not (num(z.x) and num(z.y) and num(z.hx) and num(z.hy) and num(z.zmin) and num(z.zmax)) then
                return nil, "damaged"
            end
        end
    end
    return true
end

-- The items of a checked project, in world values for the frame given (the game's own frame for that
-- property: the one written in the project is not trusted).
function Project.items(p, frame)
    local out = {}
    for i = 1, #p.items do
        local it = p.items[i]
        local x, y, z, h = G.to_world(frame, it[2], it[3], it[4], G.rad(it[5]))
        out[i] = { model = p.models[it[1]], x = x, y = y, z = z, h = h, flags = it[6] or 0 }
    end
    return out
end

-- Puts a project into a property, as ONE undoable step.
-- o: interiors, id, frame, inside(x, y, z) -> boolean, mode ("replace" default, or "add"), label, dry (true: only the
-- answer, nothing changes)
-- Returns { placed, outside, same_spot, total } or nil, code. Items outside the home are left out and counted.
function Project.apply(p, o)
    local ok, code = Project.check(p)
    if not ok then return nil, code end
    if p.property.id ~= o.id and not o.any_property then return nil, "other_property" end
    local list, outside = {}, 0
    if o.mode == "add" then
        for _, it in ipairs(o.interiors:list(o.id)) do list[#list + 1] = it end
    end
    for _, it in ipairs(Project.items(p, o.frame)) do
        if o.inside and not o.inside(it.x, it.y, it.z) then
            outside = outside + 1
        else
            list[#list + 1] = it
        end
    end
    local kept, left_out = o.interiors:set_items(o.id, list, o.label or "VCL Studio import", o.dry)
    if not kept then return nil, left_out end
    return { placed = kept, outside = outside, same_spot = left_out, total = #p.items }
end

return require("vcl_memory").page("vcl_project", Project)
