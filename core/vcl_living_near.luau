-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_living for where he is (a home, a door): in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local G = require("vcl_geometry")
local Lights = require("vcl_lights")
local L = require("vcl_living")
local floor, sqrt, max, min = math.floor, math.sqrt, math.max, math.min
local own = require("vcl_living")._near
local flat = own.flat
local Page = {}

-- Which model is what --------------------------------------------------------------------------------------------
-- By name, first match wins; false = never. Names come from the catalogue (vcl_furniture_data_*).
local KINDS = {
    { "workbench", false }, { "benchpress", false }, { "weight_bench", false }, { "upright_bench", false },
    { "statue", false }, { "_crib", false }, { "animal", false }, { "dog_bed", false }, { "homeless", false },
    { "bunker", false }, { "medical", false }, { "barber", false }, { "tattoo", false }, { "lifeguard", false },
    { "stad_", false }, { "stadium", false }, { "lounger", false }, { "bedpillow", false }, { "bedroom", false },
    { "_street", false }, { "ceiling", false }, { "pendant", false },
    { "_bed_", "bed" },
    { "chair_arm_", "armchair" }, { "chair_club", "armchair" }, { "ball_chair", "armchair" },
    { "sofa_.*_1s$", "armchair" }, { "_sofa_", "sofa" }, { "_couch", "sofa" },
    { "chair_office", "office" }, { "chair_stool", "stool" }, { "makeup_stool", "stool" },
    { "_bench_", "bench" }, { "_chair_", "chair" },
    { "light_floor", "lamp" }, { "floorlight", "lamp" }, { "light_table", "lamp" }, { "light_desk", "lamp" },
    { "_lamp_", "lamp" },
}
function Page.classify(model)
    if type(model) ~= "string" then return nil end
    for _, k in ipairs(KINDS) do
        if model:find(k[1]) then return k[2] or nil end
    end
    return nil
end
local function measured(value)
    local q, rest = value:match("^q(%d)@(.+)$")
    local height, list = (rest or value):match("^(%d+):(.+)$")
    local e = { q = tonumber(q) or 0, z = tonumber(height) / 100, flats = {} }
    for a, b, c, d in list:gmatch("(-?%d+),(-?%d+),(-?%d+),(-?%d+)") do
        e.flats[#e.flats + 1] = { a / 100, b / 100, c / 100, d / 100 }
    end
    return e
end
Page.measured = measured
-- A point of a piece whose front is turned by q quarter turns, back in the piece's own axes.
local function unturn(q, x, y)
    if q == 1 then return -y, x end
    if q == 2 then return -x, -y end
    if q == 3 then return y, -x end
    return x, y
end
local SEAT = 0.62       -- metres of sofa for one person
local function seats(model, class, flats, width)
    if class ~= "sofa" and class ~= "bench" then return width > 1.3 and floor(width / 0.75) or 1 end
    local named = #flats == 1 and tonumber(model:match("_(%d)s$") or "") or nil
    if named and named > 0 and width / named >= 0.5 and width / named <= 1.1 then return named end
    return max(1, min(5, floor(width / SEAT + 0.05)))
end
-- Where a body goes on a model, in the model's own axes: a list of
--   { kind = "sit" | "lie" | "lamp", class, slot, x, y, z (height of the seat), h (added to the piece's heading),
--     exits = { { x, y }, ... } (the best first) }
-- slot: single, or left / middle / right of the person who sits there.
function Page.points(model, def)
    local class = L.classify(model)
    if not class or not def or not def.bb_min or not def.bb_max then return {} end
    if L.POINTS[model] then return L.POINTS[model] end
    local lo, hi = def.bb_min, def.bb_max
    if class == "lamp" then
        return { { kind = "lamp", class = class, slot = "single", x = 0, y = 0, z = min(hi[3], 1.2), h = 0, exits = {} } }
    end
    local e = L.exact(model) or L.default(class, lo, hi)
    if not e then return {} end
    local out, turn = {}, G.norm(math.pi + e.q * math.pi / 2)
    local function put(kind, slot, x, y, exits)
        local wx, wy = unturn(e.q, x, y)
        local list = {}
        for i, s in ipairs(exits) do
            local sx, sy = unturn(e.q, s[1], s[2])
            list[i] = { sx, sy }
        end
        local c = class
        if c == "armchair" and #e.flats == 1 and e.flats[1][2] - e.flats[1][1] > 1.3 then c = "sofa" end
        if (c == "stool" or c == "chair") and e.z > 0.6 then c = "barstool" end
        out[#out + 1] = { kind = kind, class = c, slot = slot, x = wx, y = wy, z = e.z, h = turn, exits = list }
    end
    if class == "bed" then
        local f = e.flats[1]
        local x1, x2, feet, head = f[1], f[2], f[3], f[4]
        local y, w = head - 0.95, x2 - x1
        local left, right, foot = { x2 + 0.5, y }, { x1 - 0.5, y }, { (x1 + x2) / 2, feet - 0.5 }
        if w >= 1.2 then
            put("lie", "left", x2 - w / 4, y, { left, foot, right })
            put("lie", "right", x1 + w / 4, y, { right, foot, left })
        else
            put("lie", "single", (x1 + x2) / 2, y, { left, right, foot })
        end
        return out
    end
    for _, f in ipairs(e.flats) do
        local x1, x2, front, back = f[1], f[2], f[3], f[4]
        local n = seats(model, class, e.flats, x2 - x1)
        local y = back - front < 0.45 and (front + back) / 2 or min(back - 0.22, front + 0.5)
        for i = 1, n do
            local x = x1 + (i - 0.5) * (x2 - x1) / n
            -- The person looks along -Y here: their left hand is on the +X side.
            local slot = (n == 1 and "single") or (i == 1 and "right") or (i == n and "left") or "middle"
            local exits = { { x, front - 0.45 }, { x - 0.35, front - 0.55 }, { x + 0.35, front - 0.55 },
                { x2 + 0.7, y }, { x1 - 0.7, y }, { x, front - 0.9 } }
            -- Between a table and its neighbours, only the way behind is left (12 seats of the ready-made plans).
            if class == "chair" or class == "office" or class == "stool" then
                exits[7], exits[8] = { x, back + 0.55 }, { x, back + 0.85 }
            end
            put("sit", slot, x, y, exits)
        end
    end
    return out
end
function Page.ways(point)
    if point.class == "armchair" and point.z and point.z < 0.425 then return L.WAYS["armchair/low"], "armchair/low" end
    local key = point.class .. "/" .. point.slot
    if L.WAYS[key] then return L.WAYS[key], key end
    return L.WAYS[point.class], point.class
end
function Page._points(self, model)
    local list = self.points[model]
    if not list then
        local def = self.o.def(model)
        if not def then return {} end
        list = L.points(model, def)
        self.points[model] = list
    end
    return list
end
-- Nothing solid between the player and what he would use (a partition). The last stretch is left out: it may be
-- the thing itself.
function Page._sees(self, px, py, base, x, y)
    if not self.port.ray then return true end
    local d = flat(px, py, x, y)
    if d < 0.5 then return true end
    local k, z = (d - 0.4) / d, base + 1.35
    return self.port.ray(px, py, z, px + (x - px) * k, py + (y - py) * k, z) == nil
end
local function text_of(best)
    if best.kind == "lamp" then return Lights.read(best.piece.flags) and L.TEXT.lamp_off or L.TEXT.lamp_on end
    if best.kind == "switch" then
        local sw = best.switch
        return sw.on and (sw.level == 1 and L.TEXT.light_dim or L.TEXT.light_off) or L.TEXT.light_on
    end
    return L.TEXT[best.kind]
end
Page.text_of = text_of
function Page.spot(self)
    local b = self.best
    if self.job or not b then return nil end
    return b.x, b.y, (b.piece or b.switch).z + (L.UP[b.kind] or 0.5)
end
-- Anything that is not understood is lit: a damaged value never leaves a home in the dark.
function Page.unpack_dark(text)
    local out = {}
    if type(text) ~= "string" or not text:find("^1 ") then return out end
    for x, y, l in text:sub(2):gmatch(" (-?%d+),(-?%d+),?(%d*)") do
        if #out < 24 then out[#out + 1] = { tonumber(x) / 10, tonumber(y) / 10, min(1, (tonumber(l) or 0) / 10) } end
    end
    return out
end
local function crosses(ax, ay, bx, by, w)
    local function side(px, py, qx, qy, rx, ry) return (qx - px) * (ry - py) - (qy - py) * (rx - px) end
    local a, b = side(w.x1, w.y1, w.x2, w.y2, ax, ay), side(w.x1, w.y1, w.x2, w.y2, bx, by)
    local c, d = side(ax, ay, bx, by, w.x1, w.y1), side(ax, ay, bx, by, w.x2, w.y2)
    return a * b <= 0 and c * d <= 0 and (a ~= 0 or b ~= 0)
end
-- The room of a point: the one whose lamp it sees (a doorway parts two rooms, as in vcl_room_lamps), the nearest lamp
-- when it sees none (round a corner). lamps: vcl_room_lamps' list; walls: the partitions. 0 = a home of one room.
function Page.room_of(lamps, walls, x, y)
    if not walls or #walls == 0 or not lamps or not lamps[1] or lamps[1].room == nil then return 0 end
    local best, cost
    for _, s in ipairs(lamps) do
        local blocked = 0
        for _, w in ipairs(walls) do
            if crosses(x, y, s[1], s[2], w) then blocked = blocked + 1 end
        end
        local c = flat(x, y, s[1], s[2]) + blocked * 100
        if not cost or c < cost then best, cost = s.room, c end
    end
    return best
end
function Page.switch_places(w, d, walls, lamps, later)
    local out = {}
    local function put(x, y)
        if x < -w / 2 or x > w / 2 or y < 0 or y > d then return end
        out[#out + 1] = { x = x, y = y, room = not later and L.room_of(lamps, walls, x, y) or nil }
    end
    put(min(L.ENTRANCE, w / 2 - 0.3), 0.3)
    for _, p in ipairs(walls or {}) do
        local dx, dy = p.x2 - p.x1, p.y2 - p.y1
        local len = sqrt(dx * dx + dy * dy)
        if len > 0 then
            dx, dy = dx / len, dy / len
            for _, op in ipairs(p.openings or {}) do
                local at = op.at + op.width + L.SWITCH_ASIDE
                if at > len then at = op.at - L.SWITCH_ASIDE end
                if at >= 0 then
                    local x, y = p.x1 + dx * at, p.y1 + dy * at
                    put(x - dy * L.SWITCH_OFF, y + dx * L.SWITCH_OFF)
                    put(x + dy * L.SWITCH_OFF, y - dx * L.SWITCH_OFF)
                end
            end
        end
    end
    return out
end
-- room (optional): the room of that point when the caller knows it (every ceiling lamp does): nothing to work out then.
function Page.level(self, id, x, y, room)
    local s = self:_home(id)
    if not s or next(s.rooms) == nil then return 1 end
    if room ~= nil and #s.walls > 0 and s.known[room] then return s.rooms[room] or 1 end
    if room ~= nil and #s.walls > 0 then return 1 end
    return s.rooms[L.room_of(s.lamps, s.walls, x, y)] or 1
end
-- A value that changes whenever a lamp may have to be set again.
function Page.version(self, id)
    local s = self:_home(id)
    return s and s.n or 0
end
-- The switches of a home in the world, as L.new wants them.
function Page.switches(self, id)
    local s, h = self:_home(id)
    if not s then return {} end
    -- The same list as long as nothing changed: it is asked several times a second.
    local f, k = h.frame, s.list
    if k and k.n == s.n and k.places == s.places and k.x == f.x and k.y == f.y and k.z == f.z and k.heading == f.heading then return k.out end
    local out = {}
    for i, p in ipairs(s.places) do
        local x, y, z = G.to_world(f, p.x, p.y, 0, 0)
        out[i] = { id = id, x = x, y = y, z = z, room = p.room, on = s.rooms[p.room] ~= 0, level = s.rooms[p.room] or 1 }
    end
    s.list = { n = s.n, places = s.places, x = f.x, y = f.y, z = f.z, heading = f.heading, out = out }
    return out
end

return require("vcl_memory").page("vcl_living_near", Page)
