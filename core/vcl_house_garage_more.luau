-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_house_garage that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local Shell = require("vcl_shell")
local Lobby = require("vcl_lobby")
local Guard = require("vcl_parking_guard")
local House = require("vcl_house_garage")
local sin, cos, max = math.sin, math.cos, math.max
local own = require("vcl_house_garage")._own
local flat, way_in, alone = own.flat, own.way_in, own.alone
local Page = {}

function Page.is(site) return way_in(site) ~= nil end
local function objects(self, id, home)
    local R = self.o.remote
    local s = R and R.shells[id]
    local n = s and s.list and #s.list > 0 and #s.list or home and math.ceil((home.w or 12) * (home.d or 10) * House.SQUARE) or 0
    local ok, more = pcall(self.o.load or function() return 0 end, id)
    return n + (ok and type(more) == "number" and more or 0)
end
-- May a home stand beside this garage? Said once for each time it stands: pk.both.
function Page.weigh(self, pk)
    local R, most = self.o.remote, 0
    for _, r in ipairs(pk.rows) do most = max(most, objects(self, r.id, r.home)) end
    for id in pairs(R and R.shells or {}) do most = max(most, objects(self, id)) end
    pk.room = Lobby.STORE - most                    -- (what dresses his workshop bay takes what is left: vcl_workshop_fit)
    local list = self:_pieces(pk, pk.frame)
    local n = type(list) == "table" and #list or Lobby.STORE
    pk.pieces, pk.beside, pk.both = n, most, n + most <= Lobby.STORE
    self.log(string.format("VCL|PARKING|HOUSE|%s|garage=%d|home=%d|%s", pk.key, n, most, pk.both and "together" or "one at a time"))
end
local function row_of(self, id)
    for _, r in ipairs(self.o.remote and self.o.remote.rows or {}) do if r.id == id then return r end end
    return nil
end
local function open(self, id)
    local r = row_of(self, id)
    return r ~= nil and r.may and not r.evict, r
end
function Page.within(self, pk, x, y, z, h, pressed)
    local d = pk.door
    local far, one = flat(x, y, d.x, d.y), #pk.rows == 1 and pk.rows[1].id or nil
    if pk.both and one and far < House.SEEN and open(self, one) then self.door = one elseif far > House.LEFT then self.door = nil end
    alone.doors[1] = d
    local i, _, key = Lobby.at(alone, x, y, z, h)
    if not i or not key then return end
    self.key = true
    self.o.hint("E   Leave the garage", d.x, d.y, d.z + 1.05)
    if not pressed then return end
    if #pk.rows == 0 then return self:_start("house", pk, { way = "out", to = "street" }) end
    local list = {}
    for _, r in ipairs(pk.rows) do
        local may, row = open(self, r.id)
        list[#list + 1] = { text = one and "Home" or r.name or "Home", note = not may and (row and row.note or "Closed right now") or one and r.name or nil, shut = not may,
            to = "home", id = r.id, name = r.name or "your home" }
    end
    list[#list + 1] = { text = "Street", to = "street" }
    local function there()
        local px, py = self.o.travel.where()
        return self.trip == nil and self.inside == pk and px ~= nil and flat(px, py, d.x, d.y) < 2.5
    end
    self:_panel(pk, pk.id, there, function(floor)
        if self.trip or self.inside ~= pk then return end
        self:_start("house", pk, { way = "out", to = floor.to, id = floor.id, name = floor.name })
    end, "GARAGE DOOR", list)
end
-- At the front door of the home (P:ways) ------------------------------------------------------------------------------------
function Page.ways(self, pk, row)
    if self.trip or self:_asked() or self.clock < self.nap then return false end
    local R = self.o.remote
    local f = Shell.axes({ x = row.home.x, y = row.home.y, z = require("vcl_remote").floor(row.home), heading = row.home.heading })
    local dx, dy, dz = Shell.world(f, 0, 0, 1.05)
    local function there()
        local x, y = self.o.travel.where()
        return self.trip == nil and R.inside == row.id and not R.job and x ~= nil and flat(x, y, dx, dy) < 4
    end
    self:_panel(pk, row.id, there, function(floor)
        if R.inside ~= row.id or R.job or self.trip then return end
        if floor.to == "street" then R:_start("out", row) return end
        self:_start("house", pk, { way = "down", id = row.id, x = dx, y = dy, z = dz })
    end, "FRONT DOOR", { { text = "Garage", to = "garage" }, { text = "Street", to = "street" } })
    return true
end
-- The passages ----------------------------------------------------------------------------------------------------------------
local function refused(self, text, why)
    self:_say(text)
    self.nap = self.clock + self.NAP
    self:_end(why)
end
-- In the light until what he goes to stands whole ; then the short dark of any passage on foot (P:_walk), or the door of the home.
function Page.trip(self, t, dt)
    local pk, R = t.pk, self.o.remote
    local x, y = self.o.travel.where()
    if t.way == "in" then
        local d = pk.house
        if not x or flat(x, y, d.x, d.y) > House.AWAY or self.o.port.driving() then return self:_end("walked away") end
        self.want = pk
        self.o.hint("Opening the garage...", d.x, d.y, d.z + 1.2)
        if not pk.standing then
            if t.t > self.WAIT then refused(self, "The garage is still loading. Try again in a moment.", "too long") end
            return
        end
        if self:_flooded(pk) then return refused(self, "The garage is not ready. Try again in a moment.", "water") end
        local no = Guard.foot(self, true)
        if no then return refused(self, no, no) end
        self:_end("it stands")
        return self:_walk(pk, pk.door.stand, function() self:_enter(pk, "level") end)
    elseif t.way == "down" then
        if R.inside ~= t.id or R.job then return self:_end("he left") end
        if pk.both == nil then House.weigh(self, pk) end
        if not pk.both then
            -- Too much for both: he is put before the garage door, in the street.
            local b, id = pk.site.back, t.id
            self:_end("by the street")
            self:_walk(pk, { b.x, b.y, b.z + Shell.STAND, b.h }, function()
                pk.gone = nil
                self:_leave()
                R:let(id)
            end)
            self.trip.next = function() self:_start("house", pk, { way = "in" }) end
            return
        end
        self.want = pk
        self.o.hint("Opening the garage...", t.x, t.y, t.z)
        if not pk.standing then
            if t.t > self.WAIT then refused(self, "The garage is not ready. Try again in a moment, or go out to the street.", "too long") end
            return
        end
        if self:_flooded(pk) then return refused(self, "The garage is not ready. Try again in a moment, or go out to the street.", "water") end
        local id = t.id
        self:_end("it stands")
        return self:_walk(pk, pk.door.stand, function()
            self:_enter(pk, "level")
            self.want, self.door = pk, id
            R:let(id)
        end)
    end
    if t.way == "knock" then
        -- Before his front door: once the garage has gone, it is the usual way in.
        local may, row = open(self, t.id)
        local h = row and row.home
        self.want = nil
        if not may or R.job or R.inside or not x or flat(x, y, h.x, h.y) > self.FOOT + 1 then return self:_end("walked away") end
        self.o.hint("Preparing " .. t.name .. "...", h.x - sin(h.heading) * 0.6, h.y + cos(h.heading) * 0.6, h.z)
        if not self.up and R:_well() or t.t > self.WAIT then
            local ready = not self.up
            self:_end("at the front door")
            if ready then R:_start("in", row) end
        end
        return
    end
    -- Out by the door inside.
    local d = pk.door
    if not x or flat(x, y, d.x, d.y) > self.FOOT + 2 then return self:_end("walked away") end
    self.want = pk
    if not self:_kept(t) then return self.o.hint("One moment...", d.x, d.y, d.z + 1.05) end
    if t.to ~= "home" then
        pk.gone = true
        return self:_street(pk)
    end
    local may, row = open(self, t.id)
    if not may then return refused(self, "This home cannot be opened right now. Try again in a moment.", "closed") end
    if not pk.both then
        local h, id, name = row.home, t.id, t.name
        pk.gone = true
        self:_end("by the street")
        self:_walk(pk, { h.x, h.y, h.z, h.heading }, function() self:_leave() end)
        self.trip.next = function() self:_start("house", pk, { way = "knock", id = id, name = name }) end
        return
    end
    self.door = t.id
    self.o.hint("Preparing " .. t.name .. "...", d.x, d.y, d.z + 1.05)
    if R:_whole(t.id) and R:bring(t.id, d.leaf) then
        self.going, t.floor = t.id, { n = 0, to = "home", id = t.id }
        self:_to("handed")
    elseif t.t > self.WAIT then
        refused(self, "Your home is not ready. Try again in a moment, or go out to the street.", "too long")
    end
end

return require("vcl_memory").page("vcl_house_garage_more", Page)
