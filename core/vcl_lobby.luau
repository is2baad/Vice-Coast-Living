-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL lobby: where the lift of a building opens at the floor of a home: a small corridor common to that floor, with the front
-- door of each home of his there. Only a home with a private lift (Remote.private_lift, vcl_private_lift) is reached straight from the cabin.
--
-- A lobby is a level like the one of a parking, built round the same cabin in its place (vcl_parking: one of the two stands at a
-- time). It is small enough to stand beside a home: the one behind his door is made while he walks to it.
--
-- Its frame: { x, y, z, heading } = the middle of the lift's doorway on the floor, looking out of the cabin. x across, y deep.
-- It is drawn by vcl_parking_plan, as a plan without places nor gate: the walls, the lamps and the doorway of the lift are those
-- of the parkings, seen good in game on 29 Dec 2026 ; the doors are the ones of the homes (vcl_shell).
-- Pure computation, no game call. Common subset of Luau and Lua 5.1.

local Shell = require("vcl_shell")
local Finish = require("vcl_finishes")
local Remote = require("vcl_remote")
local Lift = require("vcl_lift")

local Lobby = {}

Lobby.PLAN = { v = 1, id = "lobby", name = "Lobby", kind = "hotel", level = 0, w = 8, d = 2.8, h = 3, look = "hotel", bays = {}, walls = {}, pillars = {},
    lift = { x = 0, y = 0, yaw = 0 }, items = { { "bench", 2.75, 0.36, 0, 180 } } }
Lobby.FLOOR = "marble"      -- of vcl_finishes, one that is long the y way
-- Where the doors are, in the order they are given: x, y on the wall, yaw looks into the lobby (degrees).
Lobby.DOORS = { { x = -2.5, y = 2.8, yaw = 180 }, { x = 2.5, y = 2.8, yaw = 180 }, { x = 0, y = 2.8, yaw = 180 }, { x = -4, y = 1.4, yaw = 270 }, { x = 4, y = 1.4, yaw = 90 } }
Lobby.MOST = #Lobby.DOORS   -- homes of one lobby ; more on the same floor: another lobby, with its own row in the panel
Lobby.REACH = 1.3           -- metres from a door where its key works
Lobby.SEEN = 3.2            -- metres from which its name is read
Lobby.FACING = math.rad(75) -- how far aside of the door he may look
Lobby.STAND = 0.9           -- metres before his door where he comes out
Lobby.LATE = 3              -- seconds the lamps and the bench are waited for, once all the rest stands
-- { model, x, y, z, yaw, lift }: a floor vase, a canvas over the bench. As in the homes for sale.
Lobby.DECOR = { { "prop_am_vase_06a", -3.55, 0.45, 0, 0, 0 }, { "mint_canvas_artisan_01a", 2.75, 0.04, 1.65, 180, 0.45 } }

-- The store of the game ------------------------------------------------------------------------------------------------
-- 270 objects of ours are safe, about 370 are not (vcl_remote_runtime). A furnished home is up to 251 with its partitions, the largest
-- lobby and the cabin are 52 more. So the furniture of the home that stands beside a lobby takes what is left: the few pieces that wait
-- come when he is in, and the lobby is gone.
Lobby.STORE = 264        -- (vcl_claims lets a few more be on their way out)
-- pk: the parkings (vcl_parking) ; others: the partitions of the home. How many pieces of furniture may stand ; nil: all of them.
function Lobby.spare(pk, id, others)
    local function small(q) return q and (q.of or q.house and q.both) and q or nil end      -- (or the garage of a house: vcl_house_garage)
    local lob = small(pk.up) or small(pk.want)
    if not lob or not Remote.number(id) then return nil end
    local s, n = pk.o.remote.shells[id], 0
    if not s then return 0 end                              -- (the room first)
    lob.pieces = lob.pieces or #Lobby.pieces(lob.frame, #lob.homes)
    for q, b in pairs(pk.build.shells) do if q ~= lob.id then n = n + #b.list end end
    -- (the cabin comes while the lobby does: counted before it is there, or the furniture would make room for it too late)
    if lob.cab and not pk.build.shells[lob.cab.id] then n = n + #Lift.pieces(lob.cabin) end
    return math.max(0, Lobby.STORE - n - lob.pieces - #s.list - others)
end

-- Ties the furniture and the partitions (vcl_furniture_runtime, each optional) to the parkings: what they may put beside a lobby, and what
-- a level or a lobby waits for. panels(id): how many pieces the partitions of a home are.
function Lobby.share(pk, furniture, walls, panels)
    local both = {}
    if furniture then
        furniture.most = function(id) return Lobby.spare(pk, id, panels(id)) end
        both[1] = furniture
    end
    both[#both + 1] = walls
    -- Does anything of a home still stand (but: of this one it may) ?
    pk.o.busy_home = function(but)
        for _, r in ipairs(both) do for id in pairs(r.active) do if id ~= but and Remote.number(id) then return true end end end
        return but ~= nil and furniture ~= nil and furniture:stands(but) > (furniture.most(but) or math.huge)
    end
end

-- The floors ---------------------------------------------------------------------------------------------------------
-- What the lift says of the homes `rows` ({ id, home, name }): one entry for each lobby, one for each home with its own lift.
-- { n, label, rows, private }, in no order. street: height of the ground at the foot of the building. own(row) (optional): has it one?
function Lobby.floors(rows, street, own)
    own = own or function(r) return Remote.private_lift(r.home) end
    local out, open, sorted = {}, {}, {}
    for i, r in ipairs(rows) do sorted[i] = r end
    table.sort(sorted, function(a, b) return (a.home.n or 0) < (b.home.n or 0) end)
    for _, r in ipairs(sorted) do
        local n, label = Lift.floor_of(r.home, street)
        if own(r) then
            out[#out + 1] = { n = n, label = label, rows = { r }, private = true }
        else
            local f = open[n]
            if not f or #f.rows >= Lobby.MOST then
                f = { n = n, label = label, rows = {} }
                open[n], out[#out + 1] = f, f
            end
            f.rows[#f.rows + 1] = r
        end
    end
    return out
end
-- What is written in the panel for a lobby.
function Lobby.text(floor)
    local names = {}
    for i, r in ipairs(floor.rows) do names[i] = r.name or "Home" end
    local all = table.concat(names, ", ")
    return floor.label .. "  Lobby, " .. ((#names < 2 or #all <= 28) and all or #names .. " homes")
end

-- The lobby of a floor of the parking pk: a level of its building (of), with the same cabin.
function Lobby.new(pk, floor)
    local c, numbers = pk.cabin, {}
    for i, r in ipairs(floor.rows) do numbers[i] = tostring(r.home.n or r.id) end
    local id = pk.id .. ".f" .. floor.n .. "_" .. table.concat(numbers, "_")
    local lob = { of = pk, key = pk.key .. "/" .. floor.label, id = id, name = "Lobby", n = floor.n, homes = floor.rows, site = pk.site, plan = Lobby.PLAN,
        cabin = c, cab = pk.cab, standing = false, frame = { x = c.x, y = c.y, z = c.z, heading = c.heading + math.pi } }
    local f = lob.frame
    lob.row = { id = id, name = "Lobby", may = true, home = { x = f.x, y = f.y, z = pk.row.home.z, heading = f.heading, w = Lobby.PLAN.w, d = Lobby.PLAN.d,
        floor = f.z, slot = 0, pieces = function(frame) return Lobby.pieces(frame, #lob.homes) end } }
    lob.doors = {}
    for i in ipairs(lob.homes) do if Lobby.DOORS[i] then lob.doors[i] = Lobby.door(f, i) end end
    return lob
end

-- The door at place i (or at { x, y, yaw } of another room), in the world: x, y, z its middle on the wall, on the floor ; h: the way of who goes in by it ; stand: where
-- he comes out of it (x, y, z of a person, heading) ; leaf: as vcl_entry wants it (hinge, heading, side of the handle).
function Lobby.door(frame, i)
    local ax, p = Shell.axes(frame), type(i) == "table" and i or Lobby.DOORS[i]
    local r = math.rad(p.yaw)
    local fx, fy, ex, ey = -math.sin(r), math.cos(r), math.cos(r), math.sin(r)       -- into the lobby ; along the wall
    local d = {}
    d.x, d.y, d.z = Shell.world(ax, p.x, p.y, 0)
    d.h = ax.angle + r + math.pi
    local sx, sy, sz = Shell.world(ax, p.x + fx * Lobby.STAND, p.y + fy * Lobby.STAND, Shell.STAND)
    d.stand = { sx, sy, sz, ax.angle + r }
    local half = Shell.DOOR.w / 2
    local hx, hy = Shell.world(ax, p.x + ex * half + fx * 0.03, p.y + ey * half + fy * 0.03, 0)
    d.leaf = { x = hx, y = hy, z = d.z, h = d.h, side = 1 }
    return d
end

-- What it is made of, `homes` doors. must: before the lift opens. The floor first, then what is seen.
function Lobby.pieces(frame, homes)
    local first, rest, lamps, ax = {}, {}, 0, Shell.axes(frame)
    local function keep(it)
        it.must = it.must == true
        if it.kind == "lamp" then lamps = lamps + 1 end
        local to = (it.must or it.kind == "lamp") and first or rest
        to[#to + 1] = it
    end
    for _, it in ipairs(require("vcl_memory").spare("vcl_parking_plan").pieces(Lobby.PLAN, frame, { cabin = false })) do keep(it) end
    local function put(model, x, y, up, yaw, kind, lift, roll)
        local wx, wy, wz = Shell.world(ax, x, y, up)
        local it = { model = model, x = wx, y = wy, z = wz, heading = ax.angle + math.rad(yaw), kind = kind, lift = lift or 0, must = kind == "door", roll = roll }
        keep(it)
    end
    -- Slabs long across, laid on the concrete as vcl_shell lays them in a home ; what is too long goes under the walls.
    local m = Finish.SLABS[Lobby.FLOOR]
    local long, wide, w, d = m.hi[3] - m.lo[3], m.hi[2] - m.lo[2], Lobby.PLAN.w, Lobby.PLAN.d
    local na, nt = math.ceil(w / long), math.ceil(d / wide)
    for i = 0, na - 1 do
        for j = 0, nt - 1 do
            put(m.model, -na * long / 2 + i * long + m.hi[3], (d - nt * wide) / 2 + j * wide - m.lo[2], 0.012 - m.hi[1], 0, "tile", -m.lo[3], -math.pi / 2)
        end
    end
    for i = 1, math.min(homes, Lobby.MOST) do
        local p, d = Lobby.DOORS[i], Lobby.door(frame, i)
        local r = math.rad(p.yaw)
        keep({ model = Shell.DOOR.leaf, x = d.leaf.x, y = d.leaf.y, z = d.leaf.z + 0.012, heading = d.leaf.h, kind = "door", lift = 0, must = true })
        put(Shell.DOOR.frame, p.x - math.sin(r) * 0.035, p.y + math.cos(r) * 0.035, 0.012, p.yaw, "door")
    end
    for _, q in ipairs(Lobby.DECOR) do put(q[1], q[2], q[3], q[4], q[5], "decor", q[6]) end
    for _, it in ipairs(rest) do first[#first + 1] = it end
    return first, { lamps = lamps }
end

-- The door he is at: its number and how far he is from it ; then whether its key works from there. nil: none.
function Lobby.at(lob, x, y, z, h)
    local best, best_d, key = nil, Lobby.SEEN, false
    for i, d in ipairs(lob.doors) do
        local far = math.sqrt((x - d.x) ^ 2 + (y - d.y) ^ 2)
        if far < best_d and math.abs(z - d.z - Shell.STAND) < 1.5 then
            local off = math.abs(((h or d.h) - d.h + math.pi) % (2 * math.pi) - math.pi)
            best, best_d, key = i, far, far <= Lobby.REACH and off <= Lobby.FACING
        end
    end
    return best, best_d, key
end

return Lobby
