-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_buildings that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local B = require("vcl_buildings")
local floor, abs = math.floor, math.abs
local own = require("vcl_buildings")._own
local r2 = own.r2
local Page = {}

local atan2 = math.atan2 or math.atan       -- Lua 5.3 and later: math.atan takes two arguments
local function r3(v) return floor(v * 1000 + 0.5) / 1000 end
function Page.get(id)
    for _, b in ipairs(B.LIST) do
        if b.id == id then return b end
    end
    for _, p in ipairs(B.PLACES) do
        if p.id == id then return p end
    end
    return nil
end
-- May a home be made at the doors of this building without being there? Its door must be known to be reached from the
-- street: true for an address, for a surveyed site that belongs to one, and for a building measured in game.
function Page.reachable(id)
    local b = B.get(id)
    return b ~= nil and (b.place == true or b.verified ~= false or B.OF[id] ~= nil)
end
function Page.above_street(x, y, z)
    local best, far = nil, 60 * 60
    for _, p in ipairs(B.PLACES) do
        local d = p.doors[1]
        local q = (d.x - x) ^ 2 + (d.y - y) ^ 2
        if q < far then best, far = p.gps and p.gps.z or d.z, q end
    end
    return best and z - best or nil
end
-- Position of a door along the wall (0 at the first door).
function Page.at(b, n)
    local d, o = b.doors[n], b.doors[1]
    if not d then return nil end
    local rx, ry = b.axis.uy, -b.axis.ux
    return r3((d.x - o.x) * rx + (d.y - o.y) * ry)
end
-- The whole volume, along the wall.
function Page.extent(b)
    return b.doors[1].lo, b.doors[1].hi
end
local function split(text, sep)
    local out = {}
    for part in string.gmatch(text .. sep, "(.-)" .. sep) do out[#out + 1] = part end
    return out
end
-- Text -> { units = { { door, kit }, ... }, parties = { s, ... } }, or nil and a code.
function Page.decode(text)
    if type(text) ~= "string" or #text > 120 then return nil, "damaged" end
    local version, units, parties = string.match(text, "^(%d+)/([%d:,c_%-]*)/([%-%d,]*)$")
    if not version then return nil, "damaged" end
    if version ~= B.VERSION then return nil, "newer" end
    local plan = { units = {}, parties = {} }
    for _, part in ipairs(split(units, ",")) do
        local door, kit = string.match(part, "^(%d+):(%d+)$")
        if door then
            plan.units[#plan.units + 1] = { door = tonumber(door), kit = tonumber(kit) }
        else
            local d2, left, right, depth = string.match(part, "^(%d+):c(%-?%d+)_(%-?%d+)_(%d+)$")
            if not d2 then return nil, "damaged" end
            plan.units[#plan.units + 1] = { door = tonumber(d2), left = tonumber(left) / 100, right = tonumber(right) / 100,
                depth = tonumber(depth) / 100 }
        end
    end
    if parties ~= "" then
        for _, part in ipairs(split(parties, ",")) do
            local cm = string.match(part, "^(%-?%d+)$")
            if not cm then return nil, "damaged" end
            plan.parties[#plan.parties + 1] = tonumber(cm) / 100
        end
    end
    return plan
end
function Page.encode(plan)
    local units, parties = {}, {}
    local function cm(v) return string.format("%d", floor(v * 100 + 0.5)) end
    for i, u in ipairs(plan.units) do
        if u.kit then units[i] = u.door .. ":" .. u.kit
        else units[i] = u.door .. ":c" .. cm(u.left) .. "_" .. cm(u.right) .. "_" .. cm(u.depth) end
    end
    for i, p in ipairs(plan.parties or {}) do parties[i] = tostring(floor(p * 100 + 0.5)) end
    return B.VERSION .. "/" .. table.concat(units, ",") .. "/" .. table.concat(parties, ",")
end
-- Where a room of this kit may stand behind a door whose span is lo..hi (measured from that door): the centre's
-- lowest and highest positions, or nil when it does not fit. The room builder's own rule.
function Page.fit(b, kit, lo, hi)
    local k = B.KITS[kit]
    if not k then return nil end
    local half = b.door / 2 - B.SLACK
    local cmin = math.max(lo + B.SIDE + k.w / 2, half - k.w / 2)
    local cmax = math.min(hi - B.SIDE - k.w / 2, k.w / 2 - half)
    if cmin > cmax + 1e-6 or k.d + B.FRONT > b.depth then return nil end
    return cmin, math.max(cmin, cmax)
end
-- Where the party line between two neighbouring doors may be, for these two rooms: lowest and highest s, or
-- nil. `left` is the door further to the left (smaller s).
function Page.party_range(b, left, left_kit, right, right_kit)
    local sl, sr = B.at(b, left), B.at(b, right)
    local kl, kr = B.KITS[left_kit], B.KITS[right_kit]
    if not (sl and sr and kl and kr) or sl >= sr then return nil end
    local half = b.door / 2 - B.SLACK
    -- The right room must still reach its door, and the left room too.
    local lowest = sl + half + B.SIDE                    -- the left room ends at or after its door's right edge
    local highest = sr - half - B.SIDE                   -- the right room starts at or before its door's left edge
    -- The right room is flush with whatever stops it on the right: its left edge cannot be further right than this.
    local lo_r, hi_r = b.doors[right].lo, b.doors[right].hi
    local _, cmax = B.fit(b, right_kit, lo_r, hi_r)
    if not cmax then return nil end
    highest = math.min(highest, sr + cmax - kr.w / 2 - B.SIDE)
    local cmin = B.fit(b, left_kit, b.doors[left].lo, b.doors[left].hi)
    if not cmin then return nil end
    lowest = math.max(lowest, sl + cmin + kl.w / 2 + B.SIDE)
    if lowest > highest + 1e-6 then return nil end
    return r2(lowest + 0.004), r2(highest - 0.004)
end
-- Checks a layout and places every room. Returns a list of units, from the first door on:
--   { door, kit, unit (property id), at, lo, hi (span, measured from its own door), shift (room centre, same) }
-- or nil and a code: "no_unit", "bad_door", "bad_kit", "no_depth" (the room is deeper than the volume), "twice",
-- "parties", "party_order", "no_fit".
-- A custom room adds: custom = true, width, depth, and no kit. Its codes: "mixed" (ready-made and custom rooms in
-- one layout), "too_small", "no_door" (its door is not in its front wall), "no_fit" (it leaves the volume),
-- "overlap" (two rooms on the same stretch of wall).
local function solve_custom(b, plan)
    local seen, list = {}, {}
    local half = b.door / 2 - B.SLACK
    for _, u in ipairs(plan.units) do
        if type(u) ~= "table" or not b.doors[u.door] then return nil, "bad_door" end
        if u.kit ~= nil or type(u.left) ~= "number" or type(u.right) ~= "number" or type(u.depth) ~= "number" then return nil, "mixed" end
        if seen[u.door] then return nil, "twice" end
        seen[u.door] = true
        local own = b.doors[u.door]
        local width = u.right - u.left
        if width < B.MIN_WIDTH - 1e-6 or u.depth < B.MIN_DEPTH - 1e-6 then return nil, "too_small" end
        if u.depth > b.depth + 0.005 then return nil, "no_depth" end
        if u.left > -half + 1e-6 or u.right < half - 1e-6 then return nil, "no_door" end
        -- Half a centimetre of grace: edges are written in whole centimetres, the volume is measured in millimetres.
        if u.left - B.SIDE < own.lo - 0.005 or u.right + B.SIDE > own.hi + 0.005 then return nil, "no_fit" end
        list[#list + 1] = { door = u.door, unit = own.unit, at = B.at(b, u.door), custom = true,
            width = r2(width), depth = r2(u.depth),
            -- The span given to the room builder: the room, plus the space the builder keeps on each side. The
            -- builder puts a room in the middle of its span: exactly where the player drew it.
            lo = r3(u.left - B.SIDE), hi = r3(u.right + B.SIDE), shift = r3((u.left + u.right) / 2) }
    end
    if #(plan.parties or {}) ~= 0 then return nil, "parties" end
    table.sort(list, function(x, y) return x.at < y.at end)
    for i = 2, #list do
        if list[i - 1].at + list[i - 1].hi > list[i].at + list[i].lo + 1e-6 then return nil, "overlap" end
    end
    table.sort(list, function(x, y) return x.door < y.door end)
    return list
end
function Page.solve(b, plan)
    if type(plan) ~= "table" or type(plan.units) ~= "table" or #plan.units == 0 then return nil, "no_unit" end
    for _, u in ipairs(plan.units) do
        if type(u) == "table" and u.kit == nil then return solve_custom(b, plan) end
    end
    local seen, list = {}, {}
    for _, u in ipairs(plan.units) do
        if type(u) ~= "table" or not b.doors[u.door] then return nil, "bad_door" end
        if not B.KITS[u.kit] then return nil, "bad_kit" end
        if B.KITS[u.kit].d + B.FRONT > b.depth + 0.005 then return nil, "no_depth" end
        if seen[u.door] then return nil, "twice" end
        seen[u.door] = true
        list[#list + 1] = { door = u.door, kit = u.kit, unit = b.doors[u.door].unit, at = B.at(b, u.door) }
    end
    table.sort(list, function(x, y) return x.at < y.at end)          -- from left to right along the wall
    local parties = {}
    for i, p in ipairs(plan.parties or {}) do parties[i] = p end
    table.sort(parties)
    if #parties ~= #list - 1 then return nil, "parties" end
    for i, u in ipairs(list) do
        local own = b.doors[u.door]
        local left = i > 1 and parties[i - 1] or (u.at + own.lo)
        local right = i < #list and parties[i] or (u.at + own.hi)
        if left >= u.at or right <= u.at then return nil, "party_order" end
        u.lo, u.hi = r2(left - u.at), r2(right - u.at)
        local cmin, cmax = B.fit(b, u.kit, u.lo, u.hi)
        if not cmin then return nil, "no_fit" end
        -- The builder puts a room in the middle of its span when it can, else against the nearest limit.
        u.shift = r2(math.max(cmin, math.min(cmax, (u.lo + u.hi) / 2)))
    end
    table.sort(list, function(x, y) return x.door < y.door end)
    return list
end
local function world(b, frame, x, y)
    local rx, ry = b.axis.uy, -b.axis.ux
    return r2(frame.x + x * rx + y * b.axis.ux), r2(frame.y + x * ry + y * b.axis.uy)
end
-- The property definition of one solved unit. `known`: the catalog entry this apartment already has, if any:
-- its entry and its frame are kept to the digit, because furniture and partitions are stored against the frame
-- (a frame must never move, even by a centimetre of rounding, when the layout changes).
function Page.definition(b, u, known)
    local k, d = B.KITS[u.kit], b.doors[u.door]
    if u.custom then k = { name = string.format("Custom room %.1f x %.1f m", u.width, u.depth), w = u.width, d = u.depth - B.FRONT } end
    local entry = { x = r2(d.x - b.axis.ux * b.hall), y = r2(d.y - b.axis.uy * b.hall), z = b.floor + 1 }
    local heading = r3(atan2(-b.axis.ux, b.axis.uy))
    local frame = { x = r2(entry.x + b.axis.ux * B.BACK), y = r2(entry.y + b.axis.uy * B.BACK), z = entry.z, heading = heading, n = 1 }
    if type(known) == "table" and type(known.frame) == "table" and type(known.entry) == "table" then
        local f, e = known.frame, known.entry
        entry = { x = e.x, y = e.y, z = e.z }
        frame = { x = f.x, y = f.y, z = f.z, heading = f.heading, n = f.n or 1 }
        heading = f.heading
    end
    local front = b.hall - B.BACK                          -- the inner door's plane, from the frame
    local depth = k.d + B.FRONT
    local y1, y2 = front + B.WALL, front + depth
    local cx, cy = world(b, frame, u.shift, (y1 + y2) / 2)
    local hx, hy = world(b, frame, 0, (y1 - B.BACK) / 2)
    local zmin, zmax = r2(b.floor - 0.3), r2(b.floor + 4.1)
    local area = k.w * depth
    local measured = not u.custom and b.measured ~= nil and b.measured.door == u.door and b.measured.kit == u.kit
        and abs(u.lo - d.lo) < 0.005 and abs(u.hi - d.hi) < 0.005
    return {
        id = u.unit, name = b.name .. " - Apartment " .. u.door, building = b.id, kind = b.kind, district = b.district,
        description = k.name .. ", " .. string.format("%.0f", area) .. " m2, built behind corridor door " .. u.door .. ".",
        price = math.max(5000, floor(area * B.RATE / 5000 + 0.5) * 5000),
        entry = entry, frame = frame,
        interior = {
            { x = cx, y = cy, hx = r2(k.w / 2 + B.MARGIN), hy = r2((y2 - y1) / 2 + B.MARGIN), heading = heading, zmin = zmin, zmax = zmax },
            { x = hx, y = hy, hx = 0.75, hy = r2((y1 + B.BACK) / 2), heading = heading, zmin = zmin, zmax = zmax },
        },
        levels = { { z = -1.0, height = b.height } },
        exterior = {},
        planned = true,
        shell = {
            axis = { ux = b.axis.ux, uy = b.axis.uy }, floor = b.floor, depth = b.depth, hall = b.hall, door = b.door,
            doors = { { x = d.x, y = d.y, lo = u.lo, hi = u.hi } },
            size = { width = k.w, depth = r2(depth), height = b.height }, offset = u.shift, kit = u.kit,
            custom = u.custom == true or nil,
            measured = measured,
        },
    }
end
-- Every layout the player may choose for a building, for VCL Studio: one apartment behind the first door (each
-- room that fits), then one behind each door (each pair of rooms that fits, party line in the middle of what
-- is possible). Each: { text, label, units = solved units }.
function Page.layouts(b)
    local out = {}
    -- One apartment: behind the first door for a building measured in game (its historical apartment), behind
    -- any door for a surveyed site.
    for door = 1, (b.verified == false) and #b.doors or 1 do
        for kit = 1, #B.KITS do
            local plan = { units = { { door = door, kit = kit } }, parties = {} }
            local list = B.solve(b, plan)
            if list then
                out[#out + 1] = { text = B.encode(plan), units = list,
                    label = "1 apartment: " .. B.KITS[kit].name .. ((b.verified == false and #b.doors > 1) and (" (door " .. door .. ")") or "") }
            end
        end
    end
    -- Doors from left to right along the wall; then every pair of neighbours.
    local order = {}
    for n = 1, #b.doors do order[n] = n end
    table.sort(order, function(x, y) return B.at(b, x) < B.at(b, y) end)
    for i = 1, #order - 1 do
        local left, right = order[i], order[i + 1]
        for kl = 1, #B.KITS do
            for kr = 1, #B.KITS do
                local lo, hi = B.party_range(b, left, kl, right, kr)
                if lo then
                    local plan = { units = { { door = left, kit = kl }, { door = right, kit = kr } }, parties = { r2((lo + hi) / 2) } }
                    table.sort(plan.units, function(x, y) return x.door < y.door end)
                    local list = B.solve(b, plan)
                    if list then
                        local a, c = plan.units[1], plan.units[2]
                        out[#out + 1] = { text = B.encode(plan), units = list,
                            label = "2 apartments: " .. B.KITS[a.kit].name .. " (door " .. a.door .. ") + "
                                .. B.KITS[c.kit].name .. " (door " .. c.door .. ")" }
                    end
                end
            end
        end
    end
    return out
end
-- One row per building, for the phone: what the game knows about it and what it does with it right now.
--   { id, name, district, verified, confidence, doors, units (apartments in the current layout), layout (text or
--     nil), refused (code or nil: the layout in `plans` could not be built), gps, checks,
--     area (what the page groups them by), place (true: an address, where homes behind a door are made), kind, metres }
-- One building, one row: the addresses (B.PLACES), the buildings measured in game, and a surveyed volume once the player
-- sent a layout for it (it then stands for its address). at = { x, y } (the player): nearest first, with the metres.
function Page.summary(plans, at)
    local out, shown = {}, {}
    for _, b in ipairs(B.LIST) do
        local text = B.BUILDER and type(plans) == "table" and plans[b.id] or nil
        local list, code
        if text ~= nil then
            local plan, c = B.decode(text)
            if plan then list, c = B.solve(b, plan) end
            if not list then code, text = c or "damaged", nil end
        end
        if B.BUILDER and not list and b.default ~= nil then
            text = b.default
            list = B.solve(b, B.decode(text))
        end
        -- A surveyed volume is shown once the player planned something in it; its building is listed anyway, below.
        if b.verified ~= false or list or code then
            shown[B.main(b.id)] = true
            out[#out + 1] = { id = b.id, name = b.name, district = b.district, area = b.area or b.district, verified = b.verified ~= false,
                confidence = b.confidence, doors = #b.doors, units = list and #list or 0, layout = text, refused = code, gps = b.gps,
                checks = b.verified == false and (B.BUILDER and B.CHECKS or { B.CHECKS[1], B.CHECKS[2] }) or nil, notes = b.checks,
                builder = B.BUILDER }
        end
    end
    for _, p in ipairs(B.PLACES) do
        if not shown[p.id] then
            local d = p.doors[1]
            out[#out + 1] = { id = p.id, name = p.name, district = p.street and (p.street .. ", " .. p.area) or p.area, area = p.area,
                verified = false, place = true, kind = p.kind, confidence = p.confidence, doors = #p.doors, units = 0,
                gps = p.kind == "upstairs" and p.gps or { x = d.x - d.ux, y = d.y - d.uy, z = d.z + 1 } }
        end
    end
    if type(at) == "table" and type(at.x) == "number" and type(at.y) == "number" then
        for _, r in ipairs(out) do
            if r.gps then r.metres = math.sqrt((r.gps.x - at.x) ^ 2 + (r.gps.y - at.y) ^ 2) end
        end
        table.sort(out, function(x, y)
            if x.metres ~= y.metres then return (x.metres or 1e9) < (y.metres or 1e9) end
            return x.id < y.id
        end)
        return out
    end
    table.sort(out, function(x, y)
        if x.verified ~= y.verified then return x.verified end
        if (x.units > 0) ~= (y.units > 0) then return x.units > 0 end
        if x.name ~= y.name then return x.name < y.name end
        return x.id < y.id
    end)
    return out
end

return require("vcl_memory").page("vcl_buildings_more", Page)
