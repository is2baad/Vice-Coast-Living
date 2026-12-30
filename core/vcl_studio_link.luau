-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL Studio link: the game's side of the exchange with VCL Studio (the editor in the browser), and the
-- player's compositions (groups of furniture kept to be put down again).
--
-- Exchange: one value kept by VISE on disk for this script (vise.storage, a JSON file), key "vcl_studio":
--   { outbox = { [property id] = project }, inbox = { [property id] = project } }
-- In the file each project is packed (vcl_pack); the exchange given here packs and opens them.
-- The game writes outbox (Export) and reads inbox (Import); tools/studio_bridge.py does the opposite, with
-- the game closed. NOT validated in game: where VISE keeps that file and when it re-reads it are taken from
-- its documentation only.
-- Common subset of Luau and Lua 5.1.

local G = require("vcl_geometry")
local Project = require("vcl_memory").spare("vcl_project")
local Pack = require("vcl_pack")

local Link = {}
Link.KEY = "vcl_studio"
Link.COMPOSITIONS = 12          -- kept at most
Link.COMPOSITION_ITEMS = 60     -- per composition
Link.PIECES = 450               -- pieces of all the exported homes together. VISE caps the file of the whole script at 64 KiB, about
                                -- 48 bytes a piece: past it nothing of VCL could be written any more (seen in game, 27 Dec 2026)
Link.PIECES_LEAST = 150         -- what is still tried when the file is refused

local floor = math.floor
local function r2(v) return floor(v * 100 + 0.5) / 100 end

-- o: exchange { read() -> table or nil, write(table) -> boolean }, interiors, id, name, frame, zones (world)
-- o.place (optional): "site" for a home that stands on open ground: the Studio then says that one walks in.
-- What stays of the exported homes: this one, then the last ones visited, as long as they fit. A home left out comes back
-- at the next visit ; one he sold goes for good.
local function trim(box, id, owned, most)
    local seen, order, rest = { [id] = true }, { id }, {}
    for _, x in ipairs(type(box.recent) == "table" and box.recent or {}) do
        if type(x) == "string" and not seen[x] and box.outbox[x] then seen[x] = true order[#order + 1] = x end
    end
    for x in pairs(box.outbox) do if not seen[x] then rest[#rest + 1] = x end end
    table.sort(rest)
    for _, x in ipairs(rest) do order[#order + 1] = x end
    local keep, total, dropped = {}, 0, 0
    for i, x in ipairs(order) do
        local n = Pack.count(box.outbox[x]) or 0
        if i > 1 and (total + n > most or owned and not owned(x)) then
            box.outbox[x] = nil
            dropped = dropped + 1
        else
            total = total + n
            keep[#keep + 1] = x
        end
    end
    box.recent = keep
    return dropped
end

-- o.owned(id) (optional): is this home still his?  o.pieces (optional): instead of Link.PIECES.
-- Returns the number of items written, or nil and a code.
function Link.export(o)
    local step, done, n, code = Link.steps(o), nil, nil, nil
    repeat done, n, code = step() until done
    if n then return n end
    return nil, code
end
-- The same in three steps, for who has other things to do in a tick: the project, the file, the reading back. Each call does one ; it
-- answers false, or true and what Link.export answers.
function Link.steps(o)
    local p, wrote = nil, false
    local function build()
        local zones = {}
        for i, z in ipairs(o.zones or {}) do
            zones[i] = { kind = z.kind or "interior",
                x = z.x, y = z.y, hx = z.hx, hy = z.hy, heading = z.heading, zmin = z.zmin, zmax = z.zmax }
        end
        p = Project.build({ id = o.id, name = o.name, frame = o.frame, zones = zones, items = o.interiors:list(o.id),
            levels = o.levels, natives = o.natives, meta = { app = "VCL Interiors", place = o.place, extra = o.extra },
            walls = o.architect and o.architect:walls(o.id) or nil, finish = o.finish, lift = o.lift })
    end
    local function write()
        local box = o.exchange.read()
        if type(box) ~= "table" then box = {} end
        if type(box.outbox) ~= "table" then box.outbox = {} end
        box.outbox[o.id] = p
        local most = o.pieces or Link.PIECES
        trim(box, o.id, o.owned, most)
        while not o.exchange.write(box) do
            most = most / 2
            if most < Link.PIECES_LEAST or trim(box, o.id, o.owned, most) == 0 and most <= #p.items then return false end
        end
        return true
    end
    return function()
        if not p then build() return false end
        if not wrote then
            wrote = write()
            if not wrote then return true, nil, "write_failed" end
            return false
        end
        -- Read back: a refused write (the file is capped) must not be told as a success.
        local back = o.exchange.read()
        local got = type(back) == "table" and type(back.outbox) == "table" and back.outbox[o.id]
        if Pack.count(got or nil) ~= #p.items then return true, nil, "write_failed" end
        return true, #p.items
    end
end

-- The project waiting for this property, checked; or nil and a code ("nothing", or why it is refused).
function Link.waiting(exchange, id)
    local box = exchange.read()
    local p = type(box) == "table" and type(box.inbox) == "table" and box.inbox[id] or nil
    if p == nil then return nil, "nothing" end
    local ok, code = Project.check(p)
    if not ok then return nil, code end
    if p.property.id ~= id then return nil, "other_property" end
    return p
end

-- o: exchange, interiors, id, frame, inside(x, y, z), mode ("replace" or "add"), architect (optional)
-- Returns Project.apply's result, or nil and a code. The waiting project is removed once it is in.
-- Walls and furniture go in together or not at all: the walls are set first and taken back if the furniture
-- is refused. A project that says nothing about walls leaves the walls of the home as they are.
-- o.refinish(finish) (optional): the home is a room of ours, and the project says what it is made of. Called last,
-- once everything is in, never in mode "add".
-- o.lift(text or nil) (optional): where the plan puts the private lift, told once everything else is in, never in mode "add" ; its
-- two answers are the .lift and .lift_why of the result. Nothing is paid here.
-- The result also has .walls (kept) and .walls_outside (left out: an end outside the home) when walls came.
function Link.import(o)
    local p, code = Link.waiting(o.exchange, o.id)
    if not p then return nil, code end
    local walls = o.architect and Project.walls(p) or nil
    local kept, outside = nil, 0
    if walls then
        local list = (o.mode == "add") and o.architect:walls(o.id) or {}
        for _, w in ipairs(walls) do
            local ax, ay, az = G.to_world(o.frame, w.x1, w.y1, w.z + 0.5, 0)
            local bx, by, bz = G.to_world(o.frame, w.x2, w.y2, w.z + 0.5, 0)
            if o.inside and not (o.inside(ax, ay, az) and o.inside(bx, by, bz)) then
                outside = outside + 1
            else
                list[#list + 1] = w
            end
        end
        local n, why = o.architect:set_walls(o.id, list)
        if not n then return nil, "walls" end
        kept = n
    end
    local res, why = Project.apply(p, { interiors = o.interiors, id = o.id, frame = o.frame, inside = o.inside, mode = o.mode })
    if not res then
        if kept then o.architect:revert(o.id) end
        return nil, why
    end
    res.walls, res.walls_outside = kept, outside
    local finish = Project.finish(p)
    if finish and o.refinish and o.mode ~= "add" then
        -- The project says everything of the room: no windows in it, no windows in the home.
        finish.windows = finish.windows or ""
        local okF, done = pcall(o.refinish, finish)
        res.finish = okF and done == true
    end
    if o.lift and o.mode ~= "add" then
        local okL, how, why = pcall(o.lift, Project.lift(p))
        if okL then res.lift, res.lift_why = how, why end
    end
    local box = o.exchange.read()
    if type(box) == "table" and type(box.inbox) == "table" then
        box.inbox[o.id] = nil
        o.exchange.write(box)
    end
    return res
end

-- Would the furniture of the waiting project fit in the save? Same o as import; nothing changes. true, or nil and a code.
function Link.check(o)
    local p, code = Link.waiting(o.exchange, o.id)
    if not p then return nil, code end
    local res, why = Project.apply(p, { interiors = o.interiors, id = o.id, frame = o.frame, inside = o.inside, mode = o.mode, dry = true })
    if not res then return nil, why end
    return true
end

-- Compositions ---------------------------------------------------------------------------------------
-- A composition keeps each piece relative to the middle of the group, in the axes of the home it was made
-- in, and its height above the lowest piece. Put down in another home, it follows that home's axes.

-- items: world items (model, x, y, z, h, flags); frame: the property's frame.
function Link.compose(name, items, frame)
    if #items == 0 then return nil, "empty" end
    if #items > Link.COMPOSITION_ITEMS then return nil, "limit" end
    local loc, cx, cy, low = {}, 0, 0, math.huge
    for i, it in ipairs(items) do
        local lx, ly, lz, lh = G.to_local(frame, it.x, it.y, it.z, it.h or 0)
        loc[i] = { model = it.model, x = lx, y = ly, z = lz, h = lh, flags = it.flags or 0 }
        cx, cy = cx + lx, cy + ly
        if lz < low then low = lz end
    end
    cx, cy = cx / #items, cy / #items
    local c = { name = name, items = {} }
    for i, it in ipairs(loc) do
        c.items[i] = { it.model, r2(it.x - cx), r2(it.y - cy), r2(it.z - low), floor(G.deg(G.norm(it.h)) * 10 + 0.5) / 10 % 360, it.flags }
    end
    return c
end

function Link.compositions(prefs)
    local list, out = prefs.get("compositions"), {}
    if type(list) ~= "table" then return out end
    for _, kept in ipairs(list) do
        local c = Pack.open_group(kept)
        if type(c) == "table" and type(c.name) == "string" and type(c.items) == "table" and #c.items > 0 and #c.items <= Link.COMPOSITION_ITEMS then
            local good = true
            for _, it in ipairs(c.items) do
                if type(it) ~= "table" or type(it[1]) ~= "string" or it[1]:find("[^%w_]") or #it[1] == 0 then good = false break end
                for k = 2, 5 do
                    if type(it[k]) ~= "number" or it[k] ~= it[k] then good = false end
                end
            end
            if good then out[#out + 1] = c end
        end
    end
    return out
end

local function keep_all(prefs, list)
    local small = {}
    for i, c in ipairs(list) do small[i] = Pack.close_group(c) end
    return prefs.set("compositions", small)
end

function Link.keep(prefs, c)
    local list = Link.compositions(prefs)
    if #list >= Link.COMPOSITIONS then return nil, "full" end
    list[#list + 1] = c
    if keep_all(prefs, list) == false then return nil, "full" end
    return #list
end

function Link.forget(prefs, index)
    local list = Link.compositions(prefs)
    if not list[index] then return false end
    table.remove(list, index)
    keep_all(prefs, list)
    return true
end

-- Puts a composition down around (x, y), its lowest piece at height z, as ONE undoable step.
-- o: interiors, id, frame, inside(x, y, z). ALL or nothing: a composition that does not fit entirely inside
-- the home is refused ("outside"), so a group never ends up cut in two.
function Link.put(c, x, y, z, o)
    local cx, cy = G.to_local(o.frame, x, y, z, 0)
    local list = {}
    for _, it in ipairs(o.interiors:list(o.id)) do list[#list + 1] = it end
    local before = #list
    if o.interiors:full(o.id, #c.items) then return nil, "limit" end
    for _, it in ipairs(c.items) do
        local wx, wy, _, wh = G.to_world(o.frame, cx + it[2], cy + it[3], 0, G.rad(it[5]))
        local wz = z + it[4]
        if o.inside and not o.inside(wx, wy, wz) then return nil, "outside" end
        list[#list + 1] = { model = it[1], x = wx, y = wy, z = wz, h = wh, flags = it[6] or 0 }
    end
    local kept, left_out = o.interiors:set_items(o.id, list, "composition " .. tostring(c.name))
    if not kept then return nil, left_out end
    return { placed = kept - before, same_spot = left_out, total = #c.items }
end

return require("vcl_memory").page("vcl_studio_link", Link)
