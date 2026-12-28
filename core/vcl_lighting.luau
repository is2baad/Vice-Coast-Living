-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL lighting: which ceiling light hangs where in a home, and how strong it is.
--
-- A home used to get the same chandelier every 13 m2. Now each room is lit for what it is: at most one or two lights to
-- look at (over the sofas or the dining table when there are some), small downlights in the ceiling for the rest, one
-- softer light in a bedroom, a flat one where the ceiling is narrow. What a light is worth is set by the style.
-- Pure computation, no game call. Common subset of Luau and Lua 5.1.

local Lamps = require("vcl_room_lamps")
local Finish = require("vcl_finishes")

local L = {}
L.MOST = 24             -- lights in one home
L.NARROW = 6            -- square metres: under this a room gets one flat light
L.BEDROOM = 18          -- square metres: up to this, one light in the middle is enough
L.LARGE = 20            -- square metres: over this, a bedroom has two downlights beside its light
L.OPEN = 26             -- square metres: over this, a bed in one room with the sofa or the kitchen makes a studio, lit as a living room
L.EACH = 24             -- square metres for one light to look at
L.SPOT = 8              -- square metres for one downlight
L.APART = 1.7           -- metres between two lights of a room
L.BESIDE = 1.0          -- metres between the light of a large bedroom and its two downlights
L.AHEAD = 0.4           -- metres in front of a piece where the room it stands in is read (its own point is on the wall)

-- What a piece of furniture tells of the room it stands in; nil: nothing.
local KINDS = {
    { "toilet", "bath" }, { "bathtub", "bath" }, { "_shower", "bath" }, { "bath_", "bath" },
    { "bedpillow", nil }, { "bedroom", nil }, { "dog_bed", nil }, { "_bed_", "bed" },
    { "sofa", "seats" }, { "couch", "seats" }, { "table_dining", "table" }, { "dining_table", "table" },
    { "kitchen", "kitchen" }, { "stove", "kitchen" }, { "fridge", "kitchen" }, { "refrigerator", "kitchen" },
}
function L.kind(model)
    if type(model) ~= "string" then return nil end
    for _, k in ipairs(KINDS) do if model:find(k[1], 1, true) then return k[2] end end
    return nil
end

-- walls: the partitions, light: a row of Finish.LIGHTS, things (optional): { { x, y, kind, angle }, ... } (L.kind; the
-- angle in degrees is optional), all in the frame of the home. A bed, a bath or a toilet is placed by the middle of its
-- back, on the wall itself: read there, most of them counted for no room at all, and bedrooms were lit as empty rooms.
-- Returns { { x, y, room, use, part = "main"|"room"|"spot"|"small", lamp = row of Finish.LAMPS,
-- glow = { intensity, r, g, b } }, ... } ; [1], [2] are x and y, as vcl_room_lamps gives them.
function L.place(w, d, walls, light, things)
    local rooms, g = Lamps.rooms(w, d, walls)
    local seen = {}                                     -- [room] = { kind = { n, sum x, sum y } }
    for _, t in ipairs(things or {}) do
        local a = t[4] and math.rad(t[4])
        local x, y = t[1] + (a and math.sin(a) * L.AHEAD or 0), t[2] - (a and math.cos(a) * L.AHEAD or 0)
        local i = math.max(0, math.min(g.nx - 1, math.floor((x + w / 2) / g.cx)))
        local j = math.max(0, math.min(g.ny - 1, math.floor(y / g.cy)))
        local n = g.of[j * g.nx + i]
        if n and t[3] then
            seen[n] = seen[n] or {}
            local k = seen[n][t[3]] or { 0, 0, 0 }
            seen[n][t[3]] = { k[1] + 1, k[2] + t[1], k[3] + t[2] }
        end
    end
    local out = {}
    local function put(room, use, part, px, py, apart)
        local role = light[part] or light.room
        local row = role and Finish.LAMPS[role[1]]
        if not row or #out >= L.MOST then return false end
        local x, y, around = Lamps.near(room, g, px, py, row.space)
        if around < row.space * 0.8 and part ~= "small" and part ~= "spot" then
            return put(room, use, "small", px, py, apart)
        end
        for _, o in ipairs(out) do
            if o.room == room.id and (o[1] - x) ^ 2 + (o[2] - y) ^ 2 < apart * apart then return false end
        end
        out[#out + 1] = { x, y, room = room.id, area = room.area, use = use, part = part, lamp = row,
            glow = { role[2], light.rgb[1], light.rgb[2], light.rgb[3] } }
        return true
    end
    for n, room in ipairs(rooms) do
        if room.area >= Lamps.LEAST then
            local has = seen[n] or {}
            local open = room.area > L.OPEN and (has.seats or has.table or has.kitchen)
            local use = has.bath and "bath" or has.bed and not open and "bedroom" or (open or has.seats or has.table) and "living" or has.kitchen and "kitchen"
                or room.area < L.NARROW and "narrow" or room.area <= L.BEDROOM and "room" or "living"
            local middle = Lamps.even(room, g, 1)[1]
            if use == "bath" or use == "narrow" or room.area < L.NARROW then
                for _, p in ipairs(Lamps.even(room, g, math.max(1, math.floor(room.area / 9 + 0.5)))) do
                    put(room, use, "small", p[1], p[2], L.APART)
                end
            elseif use == "bedroom" or use == "room" or room.area <= L.BEDROOM and use ~= "kitchen" then
                for _, p in ipairs(Lamps.even(room, g, room.area > L.OPEN and 2 or 1)) do put(room, use, "room", p[1], p[2], L.APART) end
                if room.area > L.LARGE and light.spot then
                    for _, p in ipairs(Lamps.even(room, g, 2)) do put(room, use, "spot", p[1], p[2], L.BESIDE) end
                end
            else
                -- The lights to look at: over the seats, over the table, then evenly.
                if light.main and use ~= "kitchen" then
                    local want, got = math.max(1, math.floor(room.area / L.EACH + 0.5)), 0
                    for _, k in ipairs({ "seats", "table" }) do
                        local t = has[k]
                        if t and got < want and put(room, use, "main", t[2] / t[1] + w / 2, t[3] / t[1], 3.2) then got = got + 1 end
                    end
                    if got == 0 then
                        for _, p in ipairs(want == 1 and { middle } or Lamps.even(room, g, want)) do
                            if got < want and put(room, use, "main", p[1], p[2], 3.2) then got = got + 1 end
                        end
                    end
                end
                if light.spot then
                    for _, p in ipairs(Lamps.even(room, g, math.max(2, math.floor(room.area / L.SPOT + 0.5)))) do
                        put(room, use, "spot", p[1], p[2], L.APART)
                    end
                end
            end
        end
    end
    return out
end

-- By day the game sets the eye for the bright sky in the windows, and lamps right for the night leave the room dark.
-- How far into the day it is: 0 at night, 1 in full day, steps of ten minutes between (hour: 0-24, minutes as a fraction).
L.DAWN, L.DUSK, L.TURN = 6.5, 18, 2     -- the lamps rise from DAWN and fall from DUSK, during TURN hours
function L.daylight(hour)
    if type(hour) ~= "number" or hour ~= hour then return 0 end
    hour = math.floor(hour * 6) / 6
    return math.max(0, math.min(1, (hour - L.DAWN) / L.TURN, 1 - (hour - L.DUSK) / L.TURN))
end
-- How many times stronger a lamp burns then. The models do not answer alike: compared in game on 26 Dec 2026, a downlight
-- and the glass orb need 100 times their strength of the night to light a room as well as the sky does, the big lights 5
-- to 10 (at 100 the bowls burn the picture out). At night 1: more, and the city goes out in the windows.
-- area: square metres of the room. A room has one big light however small it is, so under L.WIDE it gets its share only
-- (nine square metres at 10 were white, 26 Dec 2026); downlights are already counted by the room.
-- share (optional): L.share of the home's finish.
L.DAY = 10
L.WIDE = 24
-- Pale walls send the light back and forth: by day such rooms were burnt out, the stone of the walls and the face of the player
-- were gone. Compared in game on 28 Dec 2026 in a white room with a pale floor, at 100, 55, 35 and 20 %: the walls are best seen
-- between 55 and 35 %. By night nothing changes. A home with a wall of glass keeps its full strength: there the eye is set for
-- the sky, and the same three strengths, compared the same day in a white flat with two of them, only made it darker.
L.PALE, L.PALER = 0.6, 0.45             -- pale walls ; pale walls and a pale floor
local function pale(kind, id)
    local row = id and Finish.get(kind, id)
    local r, g, b = string.match(row and row.color or "", "^#(%x%x)(%x%x)(%x%x)$")
    return r ~= nil and (tonumber(r, 16) + tonumber(g, 16) + tonumber(b, 16)) / 3 >= 190
end
function L.share(finish)
    if type(finish) ~= "table" or not pale("walls", finish.walls) then return 1 end
    if type(finish.windows) == "string" and finish.windows:find("g%d") then return 1 end
    return pale("floor", finish.floor) and L.PALER or L.PALE
end
local own
function L.stronger(model, day, area, share)
    if not own then
        own = {}
        for _, lamp in pairs(Finish.LAMPS) do own[lamp.model] = lamp.day end
    end
    local most = own[model] or L.DAY
    if area and model ~= Finish.LAMPS.spot.model then most = math.max(1, most * math.min(1, area / L.WIDE)) end
    if share then most = math.max(1, most * share) end
    return most ^ (day or 0)
end

return L
