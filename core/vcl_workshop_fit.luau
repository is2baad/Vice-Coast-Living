-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL workshop fit: the equipment he buys, or sells, while the level stands: its pieces come at once, or go, and nothing else moves (a level is
-- otherwise as it was when it was built, until the next way in). Never on him, nor on a car that is not on its place: it waits for them, and is
-- there at the next way in at the latest. Part of vcl_parking: self is its P. Common subset of Luau and Lua 5.1.
local Lobby = require("vcl_lobby")
local Data = require("vcl_memory").spare("vcl_parking_plan")

local Fit = {}
Fit.EVERY = 1           -- seconds between two looks
Fit.HIM = 1.6           -- metres from him to the middle of a new piece
Fit.CAR = { 3.7, 1.9 }      -- metres from the middle of a car to the middle of a new piece: along, across

local abs = math.abs
local function key(it) return it.station and string.format("%s|%s|%s|%.1f|%.1f", it.station, tostring(it.bay), it.model, it.x, it.y) or nil end

-- The garage of a house beside its home: both together stay under what the game bears, so the dressing of the workshop bay takes what is left.
-- First goes what does the work of a station he has there too, then the small things ; the lamps and the tools stay the longest.
Fit.LAST = { tin_small = 1, tin_big = 2, mat = 3, vice = 4, jack = 5, shelf = 6, compressor = 7, tyres = 8, pegboard = 9, chest = 10, bar_light = 11 }
Fit.DOES = { chest = true, compressor = true, tyres = true }        -- what he stands at
-- list: all the pieces ; room: how many may stand ; own: what he bought. The pieces left, and the works whose piece went (nil: none).
-- No use when they cannot stand together without it either: then one goes for the other, and all of it is there.
function Fit.trim(list, room, own)
    local extra = {}
    for i, it in ipairs(list) do
        if it.station == "workshop" then
            local rank = Fit.LAST[Data.KEY[it.model]] or 0
            extra[#extra + 1] = { it = it, rank = (it.does and own and own[it.does] and rank or rank + 100) + i / 1000 }
        end
    end
    local over = #list - room
    if over <= 0 or over > #extra then return list, nil end
    table.sort(extra, function(a, b) return a.rank < b.rank end)
    local gone, less, out = {}, nil, {}
    for i = 1, over do
        local it = extra[i].it
        gone[it] = true
        if it.does and Fit.DOES[Data.KEY[it.model]] then less = less or {} less[it.does] = true end
    end
    for _, it in ipairs(list) do if not gone[it] then out[#out + 1] = it end end
    return out, less
end

-- What he has for this level, in one word. "" for nothing ; nil when it cannot be told now.
function Fit.word(g, up)
    if not g or not g.d or g.broken or not g.has or not g.place then return nil end
    local text, own = "", g.d.garages[up.id]
    if not own then return text end
    for _, what in ipairs({ "repair", "paint", "custom" }) do if own[what] then text = text .. what .. " " end end
    local p = own.workshop and g._shop and g:place(up.id)
    local bay = p and g:_shop(p)
    text = bay and text .. "workshop" .. bay or text
    if g.gear then
        local set, n = g:gear(up.id), {}
        for k in pairs(set) do n[#n + 1] = k end
        table.sort(n)
        if #n > 0 then text = text .. " gear:" .. table.concat(n, ",") end
    end
    return text
end

-- Is this place free of him and of the cars that may move?
local function free(it, x, y, cars)
    if it.kind == "lamp" or it.flat then return true end
    if math.sqrt((it.x - x) ^ 2 + (it.y - y) ^ 2) < Fit.HIM then return false end
    for _, q in ipairs(cars) do
        local fx, fy = -math.sin(q.h or 0), math.cos(q.h or 0)
        local dx, dy = it.x - q.x, it.y - q.y
        if abs(dx * fx + dy * fy) < Fit.CAR[1] and abs(dx * fy - dy * fx) < Fit.CAR[2] then return false end
    end
    return true
end

-- More pieces for a shell that stands ; and some of its pieces taken away (gone: by their key). b: the vcl_remote_runtime of the parkings.
function Fit.add(b, s, list)
    for _, it in ipairs(list) do s.list[#s.list + 1] = it end
    s.done, s.refused, s.refusing, s.t0 = false, {}, nil, b.clock
end
function Fit.drop(b, s, gone)
    local out, objs, pending, lost, had = {}, {}, {}, {}, {}
    for _, it in ipairs(s.list) do if gone[key(it) or 0] then out[it] = true end end
    for _, ob in ipairs(s.objs) do
        if out[ob.it] then
            had[ob.it], s.held[ob.e] = true, nil
            if not pcall(b._remove, b, ob) then b:_leave(ob.it, true) end
        else
            objs[#objs + 1] = ob
        end
    end
    for _, it in ipairs(s.pending) do if out[it] then had[it] = true b:_leave(it) else pending[#pending + 1] = it end end
    for _, it in ipairs(s.lost) do if gone[key(it) or 0] then s.missed = s.missed - 1 else lost[#lost + 1] = it end end
    local n = 0
    for k, it in ipairs(s.list) do
        if out[it] then
            n = n + 1
            if k < s.i and not had[it] then s.dark = s.dark - 1 end      -- (one that never came)
        end
    end
    s.objs, s.pending, s.lost = objs, pending, lost
    b:_unlist(s, out)
    return n
end

function Fit.tick(self, dt)
    local up = self.up
    self.fit_in = (self.fit_in or 0) - dt
    if self.fit_in > 0 or not up or up.of or not up.standing or self.trip then return end
    self.fit_in = Fit.EVERY
    local g, s = self.o.garage and self.o.garage(), self.build.shells[up.id]
    if not s or not s.done or s.bad then return end
    local word = Fit.word(g, up)
    if not word or s.fit == word then return end
    local new = self:_pieces(up, up.frame)
    if type(new) ~= "table" then return end
    local there, wanted, add, gone, less = {}, {}, {}, {}, false
    for _, it in ipairs(s.list) do if it.station then there[key(it)] = true end end
    for _, it in ipairs(s.lost) do if it.station then there[key(it)] = true end end
    for _, it in ipairs(new) do
        if it.station then
            wanted[key(it)] = true
            if not there[key(it)] then add[#add + 1] = it end
        end
    end
    for k in pairs(there) do if not wanted[k] then gone[k], less = true, true end end
    local out = less and Fit.drop(self.build, s, gone) or 0
    if #add > 0 then
        local x, y = self.o.travel.where()
        local cars, e = self:_loose(up), self.o.port.driving()
        if type(x) ~= "number" or not cars then return end
        if e then
            local cx, cy, _, h = self.o.port.pos(e)
            if cx then cars[#cars + 1] = { x = cx, y = cy, h = h } end
        end
        for _, it in ipairs(add) do if not free(it, x, y, cars) then return end end
        -- (beside a home that stands too: only as far as both together stay few enough. Then it is there at the next way in.)
        if up.both and #s.list + #add + (up.beside or 0) > Lobby.STORE then
            s.fit = word
            self.log("VCL|PARKING|FIT|" .. up.key .. "|later: too many objects beside the home")
            return
        end
        Fit.add(self.build, s, add)
    end
    s.fit = word
    if up.pieces then up.pieces = #s.list end
    if #add + out > 0 then self.log("VCL|PARKING|FIT|" .. up.key .. "|" .. word .. "|new=" .. #add .. "|gone=" .. out) end
end

return Fit
