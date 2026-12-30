-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL parking: the level of a building's parking, the way in and out by car, its gate and its lift.
--
-- The level is built like the room of a remote home, by a second vcl_remote_runtime that only builds: from the pieces of a plan
-- (vcl_parking_plan), straight under the access of the building (vcl_parking_sites), half a step between two levels of homes.
-- ONE thing stands at a time: a home or a level, never both (the game has a fixed store of objects) ; the cabin of the lift, five
-- objects, beside either. The lift opens on the lobby of a floor (vcl_lobby), a level like the other round the same cabin but small:
-- the home behind the door he walks to is made beside it. Only a home with a private lift is entered straight from the cabin. The homes are told through P:only(). Nothing goes dark, and nobody is moved, before what he is
-- moved to stands whole ; whatever fails, he is back where he was, with his car, and told why.
-- The garage of a house has no lift: vcl_house_garage. Who may go in, and who does not come along: vcl_parking_guard.
--
-- o.sites { of(home) } ; o.plans (vcl_parking_plan) ; o.homes() -> { { id, home (record of vcl_remote), name, owned }, ... }
-- o.remote  the homes' runtime ; o.busy_home() (optional) -> true while furniture or partitions of a remote home still stand
-- o.travel, o.props (vcl_ports) ; o.port (vcl_parking_port) ; o.claims, o.late (as in vcl_remote_runtime)
-- o.lift (optional) the private lifts bought and placed (vcl_private_lift): place(id), frame_of(id)
-- o.load(id) (optional) -> how many pieces the partitions of a home are
-- o.garage() (optional) -> the garages (vcl_garage) or nil ; o.plan_of(id) (optional) -> the plan the player made for it
-- o.pressed() ; o.taken() (optional) -> true: the key E is somebody else's now
-- o.menu(title, rows, closed()): the side menu ; a row: { text, note, fn or nil }, fn after the menu is closed ; o.unmenu() closes it
-- o.hint(text or nil, x, y, z): asked again at every tick ; o.curtain(0..1), o.notify(text), o.log(line)
-- Every tick through P:step(dt), under guard. Without a parking of his, one test. Common subset of Luau and Lua 5.1.

local Shell = require("vcl_shell")
local Remote = require("vcl_remote")
local Runtime = require("vcl_remote_runtime")
local Lift = require("vcl_lift")
local Lobby = require("vcl_lobby")
local PrivateLift = require("vcl_private_lift")
local House = require("vcl_house_garage")
local Guard = require("vcl_parking_guard")
local Fit = require("vcl_workshop_fit")

local P = {}
P.__index = P
require("vcl_parking_street")(P)
require("vcl_parking_safety")(P)

P.DEPTH, P.HALF, P.STEP, P.SLOTS = 60, 4, 8, 16         -- as vcl_remote, half a step lower
P.CLOSE = 60            -- metres: two parkings closer than this never share a level
P.NEAR = 15             -- metres from the access, at the wheel: the level is built ahead
P.FAR = 25              -- and past these it is no longer waited for
P.SLOW = 8              -- metres a second: faster, he only drives by
P.REACH = 6             -- metres from the access where the key works
P.STOP = 3              -- metres a second: at most, for the key
P.FOOT = 1.6            -- metres from the door of the lift in the street
P.FADE = 0.35           -- seconds, each way
P.WAIT = 25             -- seconds a level may take, in the light
P.GONE = 5              -- seconds the other thing may take to go away
P.LAND = 3              -- seconds the ground may take to answer, in the dark
P.DARK = 7              -- seconds of dark at most, whatever happens
P.CHECK = 0.35          -- seconds after a car is let go before it is looked at
P.RIDE = 4              -- seconds a ride takes at least
P.TURN = 2.5            -- seconds he takes to turn round in the cabin (seen in game on 30 Dec 2026)
P.CATCH = 4             -- seconds he is held over a floor that went
P.FIRST = 10            -- seconds after a load during which he may be found in a level
P.DEEP = 400            -- metres under a level where he is still caught then
P.WIDE = 15             -- metres round it: another plan may have taken its place since
P.GATE = { near = 7, aside = 4, seconds = 2.2, up = 3.3, stay = 3, nose = 0.2, back = 0.6, tight = 0.15 }
P.NAP = 2.5             -- seconds before the street is asked again
P.PANEL = 60            -- seconds an open panel keeps the key, at most
P.PROVE = 15            -- seconds the garages may take to try a car of another mod, his doors shut
P.ASIDE = { step = 12, rings = 5, grid = 5 }     -- metres: a level over water is built this much further, round after round
P.WET = "There is water under this building. No car can go in, only you on foot."
P.TRAILER = "Leave the trailer in the street first."
P.ASTRAY = { no_place = true, not_owned = true, taken = true, reserved = true, big = true, tight = true }   -- why it is not kept where it stands
P.SETTLE = 4            -- seconds the garages may take to tell whether a car is one of his already
P.VEIL = 1              -- seconds a car that is hidden has to be shown, before he goes without it
P.LOOSE = "This car is not kept here. Stop it on a free place of yours and press E, or it may be lost."

local sin, cos, abs, min, max, sqrt, pi = math.sin, math.cos, math.abs, math.min, math.max, math.sqrt, math.pi
local function flat(ax, ay, bx, by) return sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end
local function turned(a) return (a + pi) % (2 * pi) - pi end
-- The parking a level belongs to: itself, or the one of the building when it is a lobby. nil: nil.
local function base(pk) return pk and pk.of or pk end

function P.new(o)
    local self = setmetatable({ o = o, log = o.log or function() end, clock = 0, list = {}, mine = {}, dirty = true, look = P.FIRST,
        guests = {}, stored = {}, below = {}, netted = {}, sites = {}, aside = {}, soaked = {}, nap = 0, gate = { k = 0, stay = 0 } }, P)
    self.build = Runtime.new({ travel = o.travel, props = o.props, claims = o.claims, late = o.late, homes = function() return {} end, log = o.log })
    self.lift = Lift.new({ place = o.props.place, exists = o.props.exists, sound = o.port.sound })
    return self
end

-- The parkings ---------------------------------------------------------------------------------------------------------
-- (an id of the garages: small letters, digits and _, 24 at most, always the same for a key)
local function id_of(key)
    local text = "pk_" .. string.gsub(string.gsub(string.lower(key), "%-", "m"), "[^a-z0-9_]", "_")
    if #text <= 24 then return text end
    local sum = 0
    for i = 1, #key do sum = (sum * 31 + string.byte(key, i)) % 16777216 end
    return string.sub(text, 1, 17) .. "_" .. string.format("%06x", sum)
end
-- Where one stands before the lift in the street, his back to it: x, y, z of a person, heading.
local function foot_of(pk)
    local s = pk.site.foot or pk.site.access
    return s.x, s.y, s.z + Shell.STAND, s.h
end
local function frame_of(site, plan, level, aside)
    local a, d = site.access, plan.drive or { x = 0, y = 4, yaw = 0 }
    -- He finds himself straight under where he was, looking the same way.
    local f = { x = 0, y = 0, z = level, heading = a.h - math.rad(d.yaw or 0) }
    local x, y = Shell.world(Shell.axes(f), d.x, d.y, 0)
    f.x, f.y = a.x - x + (aside and aside[1] or 0), a.y - y + (aside and aside[2] or 0)
    return f
end
-- The middle of a plan put there, and how far its corners are.
local function round_of(frame, plan)
    local x, y = Shell.world(Shell.axes(frame), 0, plan.d / 2, 0)
    return x, y, sqrt(plan.w ^ 2 + plan.d ^ 2) / 2
end
local function level_of(site, floors, others, aside, plan)
    local ax, ay = site.access.x + (aside and aside[1] or 0), site.access.y + (aside and aside[2] or 0)
    local top = min(site.access.z - P.DEPTH, -P.DEPTH) - P.HALF
    -- (a wide plan reaches further than P.CLOSE: two of them never share a level where they would touch)
    local mx, my, wide = round_of(frame_of(site, plan, 0, aside), plan)
    local function close(q)
        local x, y, r = round_of(q.frame, q.plan)
        return flat(q.frame.x, q.frame.y, ax, ay) < P.CLOSE or flat(x, y, mx, my) < wide + r + 2
    end
    for s = 0, P.SLOTS - 1 do
        local level, free = top - s * P.STEP, true
        for _, h in ipairs(floors) do
            if flat(h.x, h.y, ax, ay) < P.CLOSE and abs(h.z - level) < P.HALF - 0.1 then free = false end
        end
        for _, q in ipairs(others) do
            if close(q) and abs(q.frame.z - level) < P.STEP - 0.1 then free = false end
        end
        if free then return level end
    end
    return nil
end

function P:_valid(model)
    local ok, yes = pcall(self.o.props.valid, model)
    return ok and yes == true
end
-- What is built of a parking: its level, without the cabin and the doors of the plan's own lift (they do not open) ...
function P:_pieces(pk, frame)
    -- (the equipment he bought for it, as the garages know it now)
    local g, kit, bay = self.o.garage and self.o.garage(), nil, nil
    if g and g.places then
        local ok, all = pcall(g.places, g)
        for _, q in ipairs(ok and type(all) == "table" and all or {}) do if q.id == pk.id then kit, bay = q.kit, q.bay end end
    end
    local list, out, lamps = self.o.plans.pieces(pk.plan, frame, { kit = kit, bay = bay, gear = g and g.gear and g:gear(pk.id) or nil, cabin = false, door = pk.house ~= nil }), {}, 0
    if type(list) ~= "table" then return nil, "no pieces" end
    for pass = 1, 2 do
        for _, it in ipairs(list) do
            if (it.must == true) == (pass == 1) and it.kind ~= "lift_door" then
                it.must = it.must == true
                if it.kind == "lamp" then lamps = lamps + 1 end
                if it.kind == "gate" then it.z0, it.roll0 = it.z, it.roll or 0 end
                out[#out + 1] = it
            end
        end
    end
    if pk.room then out, pk.less = Fit.trim(out, pk.room, kit) end
    return out, { lamps = lamps }
end
-- A car comes in along the aisle: a place beside the way in, or just after it, cannot be driven into in one turn. near = the metres that lack.
P.TURNING = 5
function P.turns(plan, spots)
    local d = plan.drive
    if not d then return end
    local fx, fy = -math.sin(math.rad(d.yaw or 0)), math.cos(math.rad(d.yaw or 0))
    for i, b in ipairs(plan.bays or {}) do
        local ahead = (b.x - d.x) * fx + (b.y - d.y) * fy
        if spots[i] and ahead < P.TURNING then spots[i].near = P.TURNING - ahead end
    end
end
-- ... and its lift.
function P:_make(key, site, plan, floors, others)
    local aside = self.aside[key]
    local level = level_of(site, floors, others, aside, plan)
    if not level then return nil end
    local pk = { aside = aside, key = key, id = id_of(key), site = site, plan = plan, homes = {}, name = site.name or plan.name or "Parking", standing = false }
    pk.frame = frame_of(site, plan, level, aside)
    local f = pk.frame
    pk.row = { id = pk.id, name = pk.name, may = true, home = { x = f.x, y = f.y, z = site.access.z, heading = f.heading, w = plan.w, d = plan.d, floor = level,
        slot = 0, pieces = function(frame) return self:_pieces(pk, frame) end } }
    if site.house then House.make(pk, f) elseif plan.lift then
        local x, y, z, h = self.o.plans.at(plan, f, plan.lift)
        local cab = { x = x, y = y, z = z, heading = turned(h + pi) }
        pk.cabin = cab
        pk.cab = { id = pk.id .. ".lift", name = "Lift", may = true, home = { x = x, y = y, z = site.access.z, heading = cab.heading, w = 3, d = 4, floor = z, slot = 0,
            pieces = function(frame) return Lift.pieces(frame, function(m) return self:_valid(m) end) end } }
    end
    pk.spots = self.o.plans.spots(plan, f)
    P.turns(plan, pk.spots)
    return pk
end

-- Another home bought, sold, or made ; another save. Told by who knows (vcl.luau): nothing is looked at at every tick.
function P:changed() self.dirty = true end
-- The garages: a garage bought makes a parking his ; and they read their save a moment after the homes.
function P:watch(garage)
    local given = garage._given
    garage._given = function(...) self.dirty = true return given(...) end
    self.garage = garage
    if garage.o then garage.o.street = function(w, l) return self:_beside(w, l) end end
end
-- The plans drawn in the Studio (vcl_parking_texts).
function P:follow(texts)
    self.texts = texts
    self.o.plan_of = function(id) return texts:layout(id) end
end
-- Does it stand, or a lobby round its cabin, or is he in one of them?
function P:_used(pk) return pk == base(self.up) or pk == base(self.inside) or self.trip ~= nil and self.trip.pk == pk end
-- Why the plan of this parking cannot change now, or nil.
function P:busy(id)
    for _, pk in ipairs(self.list) do
        if pk.id == id and (self:_used(pk) or pk == base(self.want)) then return "standing" end
    end
    return nil
end
-- True: the plans are still looked at, the parkings are not told of yet.
function P:_desk(dt)
    local g = self.garage
    if g and g.d ~= self.read then
        self.read, self.dirty = g.d, true
        if self.texts and g.d and not g.broken then self.texts:look() end
    end
    local texts = self.texts
    if not texts or not texts:waits() then return false end
    local ok, new = pcall(texts.step, texts, dt)
    if not ok then
        self.log("VCL|PARKING|ERROR|plans|" .. tostring(new))
        self.texts, self.o.plan_of = nil, nil
        self.dirty = true
    elseif new then self.dirty = true end
    return ok and not self.refreshed and texts:busy()
end
-- Does this plan lack a place that the loaded save has bought there, or that has a car? The plans of the Studio are the same for every
-- save, the places are not. ready: the plan it had: a workshop bay he paid must be one in this plan too.
function P:_lacks(id, plan, ready)
    local d, has, was = self.garage and self.garage.d, {}, {}
    if not d then return false end
    for _, b in ipairs(plan.bays or {}) do has[b.n] = b.t or "standard" end
    for _, b in ipairs(ready.bays or {}) do was[b.n] = b.t end
    local g = d.garages[id]
    for n in pairs(g and g.own or {}) do if not has[n] or g.workshop and was[n] == "workshop" and has[n] ~= "workshop" then return true end end
    for _, c in ipairs(d.cars) do if c.place == id and not has[c.spot] then return true end end
    return false
end
function P:refresh()
    self.dirty = false
    local o, was, list, by, floors = self.o, {}, {}, {}, {}
    for _, pk in ipairs(self.list) do was[pk.key] = pk end
    local rows = o.homes() or {}
    for _, row in ipairs(rows) do
        if row.home.floor then floors[#floors + 1] = { x = row.home.x, y = row.home.y, z = row.home.floor } end
    end
    for _, row in ipairs(rows) do
        -- (asked once for each home and door: it is looked for in the places of the whole map)
        local at = string.format("%s|%.1f|%.1f", row.id, row.home.x, row.home.y)
        local site = self.sites[at]
        if site == nil then
            local ok, s = pcall(o.sites.of, row.home)
            site = ok and type(s) == "table" and type(s.access) == "table" and s.key and (self.sites[s.key] or s) or false
            self.sites[at] = site
            if site then self.sites[site.key] = House.site(site) end
        end
        local key = site and site.key or nil
        if key then
            local pk = by[key]
            if not pk then
                local plan = o.plan_of and o.plan_of(id_of(key)) or nil
                local ready = o.plans.get(site.preset) or o.plans.get("compact4")
                if plan and ready and self:_lacks(id_of(key), plan, ready) and not self:_lacks(id_of(key), ready, ready) then
                    self.log("VCL|PARKING|PLAN|" .. key .. "|not for this save, it lacks a place of his")
                    plan = nil
                end
                plan = plan or ready
                pk = was[key]
                -- (never changed while it stands or while he is in it)
                if plan and not (pk and (pk.plan == plan and pk.site == site and pk.aside == self.aside[key] or self:_used(pk))) then
                    -- (those that stay where they are count too, those further in the list as well: one may be made nearer to them now)
                    local others = {}
                    for _, q in ipairs(list) do others[#others + 1] = q end
                    for _, q in ipairs(self.list) do if q.key ~= key and not by[q.key] then others[#others + 1] = q end end
                    pk = self:_make(key, site, plan, floors, others)
                end
                if pk then
                    pk.homes, pk.rows, pk.owned = {}, {}, false
                    by[key], list[#list + 1] = pk, pk
                end
            end
            if pk then
                pk.homes[#pk.homes + 1] = row.id
                if row.owned then pk.rows[#pk.rows + 1], pk.owned = row, true end
            end
        end
    end
    -- One he is in, or that stands, does not go from under him.
    for _, pk in ipairs(self.list) do
        if not by[pk.key] and self:_used(pk) then
            pk.owned, pk.rows, list[#list + 1] = false, {}, pk
        end
    end
    self.list, self.mine, self.places = list, {}, nil
    for _, pk in ipairs(list) do
        if pk.house then pk.name = pk.rows[1] and pk.rows[1].name and pk.rows[1].name .. " Garage" or "Private Garage" end
        local g = o.garage and o.garage()
        local ok, may = false, nil
        if g and g.may_enter then ok, may = pcall(g.may_enter, g, pk.id) end
        if pk.owned or ok and may == true then
            self.mine[#self.mine + 1] = pk
            -- The game parks its own cars there: not any more.
            if o.port.reserve and not pk.reserved then pk.reserved = true o.port.reserve(pk.site.access, true) end
        end
    end
    self.refreshed = true
    self.log("VCL|PARKING|LIST|" .. #list .. "|his=" .. #self.mine)
    if self.texts and self.garage and self.garage.d then pcall(self.texts.report, self.texts) end
end

-- Are the plans there? Compiled in ticks of their own (vcl_memory.ready): asked again at the next one. The first list of all waits for
-- nothing, and without a home there is no plan to read.
function P:_plans()
    return not self.refreshed or #(self.o.homes() or {}) == 0 or require("vcl_memory").ready("vcl_workshop_corner", "vcl_parking_plan")
end

-- What the garages are told (vcl_garage, `parkings`): the same table as long as nothing changed.
function P:parkings()
    if self.dirty and (self.refreshed or not self.texts or not self.texts:busy()) and self:_plans() then self:refresh() end
    if not self.places then
        self.places = {}
        for i, pk in ipairs(self.list) do
            self.places[i] = { id = pk.id, name = pk.name, homes = pk.homes, kind = pk.house and "private" or pk.plan.kind, level = pk.plan.level or 1, spots = pk.spots,
                included = pk.site.included or P.standing_of(pk.site), premium = pk.site.premium or P.standing_of(pk.site) > 1, standing = pk.standing,
                gear = self.o.plans.gear and self.o.plans.gear(pk.plan) or nil, wet = pk.nowhere }
        end
    end
    return self.places
end
function P.standing_of(site) return require("vcl_parking_sites").standing_of(site) end
function P.promise(...) return require("vcl_parking_sites").promise(...) end
-- Where a parking is, for the pages: its entrance in the street, and the home of his it serves.
function P:where(id)
    for _, pk in ipairs(self.list) do
        if pk.id == id then
            local at, row = pk.site.access, pk.rows[1]
            return { x = at.x, y = at.y, z = at.z, home = row and row.name or nil }
        end
    end
    return nil
end
function P:_standing(pk, on)
    if pk.standing == on then return end
    pk.standing = on
    for _, p in ipairs(self.places or {}) do if p.id == pk.id then p.standing = on end end
    self.log("VCL|PARKING|" .. (on and "STANDS|" or "GOES|") .. pk.key)
end
function P:of(home)
    for _, pk in ipairs(self.mine) do for _, r in ipairs(pk.rows) do if r.id == home then return pk, r end end end
    return nil
end

-- What the homes ask: nil, any may stand ; false, none ; an id, that one.
function P:only()
    local up = self.up
    local h = up or self.want
    if h and h.house and h.both then                         -- (the garage of a house: a home may stand beside it)
        if self.inside then return self.going or self.door or false end
        return self.going
    end
    if up and not up.of then return false end
    if self.going then return self.going end
    if up and up == self.want then return self.door or false end        -- (in a lobby: the home behind the nearest door)
    if up or self.want then return false end
    return nil
end
function P:_asked() return self.panel ~= nil and self.clock - self.panel < P.PANEL end
-- Is somebody of ours holding the picture, or the key?
function P:dark() return self.trip ~= nil and self.trip.dark == true end
function P:has_key() return self.key == true end

-- What stands ------------------------------------------------------------------------------------------------------------
function P:_keep_up(dt)
    local b, W = self.build, self.o.props
    b.clock = b.clock + dt
    b:_sweep(dt)
    for id, s in pairs(b.shells) do
        if #s.objs > 0 then
            s.seen = (s.seen or 0) % #s.objs + 1
            local ob = s.objs[s.seen]
            if not W.exists(ob.e) then
                b.claims:free(ob.e, b)
                s.hole = true
            end
        end
        if s.done and not s.bad and (s.hole or #s.lost > 0) and b:_due(id) then b:_mend(id, nil, "level") end
    end
end
-- (but: the home that may stay, beside a lobby)
function P:_homes_gone(but)
    local R = self.o.remote
    for id in pairs(R and R.shells or {}) do if id ~= but then return false end end
    if R and R.job and not but then return false end
    return not (self.o.busy_home and self.o.busy_home(but)) and self.build.claims:clear(self.o.props)
end
-- The cars on this level that the garages do not know (but: one left out). Their list, and that of the people there ; or nil.
function P:_loose(pk, but)
    local port, f, g = self.o.port, pk.frame, self.o.garage and self.o.garage()
    local mx, my, mz = Shell.world(Shell.axes(f), 0, pk.plan.d / 2, 1)
    local r = sqrt(pk.plan.w ^ 2 + pk.plan.d ^ 2) / 2 + 5
    local cars, people = port.near(2, mx, my, mz, r), port.near(1, mx, my, mz, r)
    if not cars or not people then return nil end
    local loose, there = {}, {}
    for _, q in ipairs(cars) do
        if q.e ~= but and q.z > f.z - 1 and q.z < f.z + 3 and not (g and g.uid_of and g:uid_of(q.e)) then loose[#loose + 1] = q end
    end
    for _, q in ipairs(people) do if q.z > f.z - 1 and q.z < f.z + 3 then there[#there + 1] = q end end
    return loose, there
end
-- He goes up and leaves a car there that has no record: closing the game would lose it. The garages are asked to keep it, when it stands
-- on a place of his ; in the lane, or on a place that is not his, it is put on the nearest free one of his first. With none he is told, once.
-- True when that is over (one of another mod is tried for some seconds first).
function P:_kept(t)
    local g = self.o.garage and self.o.garage()
    if not t.cars then
        t.cars, t.one = self:_loose(t.pk) or {}, 1
    end
    while t.cars[t.one] do
        local e = t.cars[t.one].e
        local kept = g ~= nil and g.uid_of ~= nil and g:uid_of(e) ~= nil
        -- Hidden: one the game has just put there, shown in a moment ; or what is left of a car of his that was half made (vcl_parking_safety,
        -- ghost). That one is never kept: it would be a second record of the same car.
        local veiled = not kept and self.o.port.exists(e) and self.o.port.unseen ~= nil and self.o.port.unseen(e)
        if veiled then
            t.veil = t.veil or t.t
            if t.t - t.veil < P.VEIL then return false end
            self.log("VCL|PARKING|KEEP|" .. t.pk.key .. "|hidden")
        end
        if not kept and not veiled and g and g.park and self.o.port.exists(e) then
            if t.settles and t.t < t.settles then return false end
            t.settles = nil
            if t.tried then
                if g.proof and t.t < P.PROVE then return false end
            else
                local ok, yes, code = pcall(g.park, g, e, t.pk.id, t.aside)
                kept = ok and yes == true
                self.log("VCL|PARKING|KEEP|" .. t.pk.key .. "|" .. (kept and "yes" or tostring(ok and code or yes)))
                local no = nil
                if ok and not kept and not t.aside and P.ASTRAY[code] and g.aside then
                    local good, s, at = pcall(g.aside, g, e, t.pk.id, function(...) return self.o.port.near(2, ...) end)
                    no = good and not s and at or nil
                    at = at or s                            -- (a long one stands a little back from the wall)
                    local x, y, z, h = self.o.port.pos(e)
                    if good and s and x and self.o.port.put(e, at.x, at.y, at.z + 0.3, at.h) ~= false then
                        t.was = { x, y, z, h or 0 }
                        if self.o.port.settle then self.o.port.settle(e) end
                        t.aside, t.settles = s.n, t.t + 0.5
                        self.log("VCL|PARKING|ASIDE|" .. t.pk.key .. "|" .. s.n)
                        return false
                    end
                end
                -- (it may be a car of his, just made or put there by the game: known in a moment)
                if ok and not kept and no == "wait" and t.t - (t.late or t.t) < P.SETTLE then
                    t.late, t.settles = t.late or t.t, t.t + 0.5
                    return false
                end
                if kept then
                    local where = t.aside and "at your place " .. t.aside or "here"
                    self:_say("Your car is kept " .. where .. "." .. (code == "damaged" and " Its damage stays until you repair it." or ""))
                end
                if ok and code == "proving" then
                    t.tried = true
                    return false
                end
            end
        end
        if not kept and not veiled and self.o.port.exists(e) then
            t.unkept = true
            -- Refused there too: back where he left it, or it would take the place of the next one. (Not while it is tried, or he is asked about it.)
            local on = g and (g.proof and g.proof.e == e or g.ask and g.ask.e == e)
            if t.was and not on then self.o.port.put(e, t.was[1], t.was[2], t.was[3], t.was[4]) end
        end
        t.one, t.tried, t.aside, t.settles, t.was, t.veil, t.late = t.one + 1, nil, nil, nil, nil, nil, nil
    end
    if t.unkept then self:_say(P.LOOSE) end
    return true
end
-- People and cars that are nobody's business but ours, before the floor goes.
function P:_empty(pk)
    local port, cars, people = self.o.port, self:_loose(pk)
    if not cars then return false end
    for _, q in ipairs(cars) do
        -- Left there by him: it stays where it is, held, until the level comes back.
        if not port.keep(q.e) then self.guests[q.e] = true end
        self:_seen(pk, q.e)
        self:_store(pk, q.e)
    end
    local n, fx, fy, fz, fh = 0, foot_of(pk)
    for _, q in ipairs(people) do
        -- (nobody is left sitting in a car that is held there)
        local rides = port.riding(q.e)
        if not rides or port.expel and port.story(q.e) == false then
            (rides and port.expel or port.send)(q.e, fx + 1.2 + n * 0.6, fy, fz, fh)
            n = n + 1
        end
    end
    self.log("VCL|PARKING|TAKEN|" .. pk.key .. "|cars held=" .. #cars .. "|people sent up=" .. n)
    return true
end
-- Does everything that must stand before anybody comes in stand? (a lamp or a bin may still be on its way)
function P:_ready(id)
    local s = self.build.shells[id]
    if not s or s.bad or s.missed > 0 or #s.objs == 0 then return false end
    for k = s.i, #s.list do if s.list[k].must ~= false then return false end end
    for _, it in ipairs(s.pending) do if it.must ~= false then return false end end
    for _, ob in ipairs(s.objs) do if ob.it.must ~= false and not self.build:_stands(ob) then return false end end
    return true
end
-- Is there water over the floor of this level, dx, dy further than it is?
function P:_wet(pk, dx, dy)
    local port, step = self.o.port, P.ASIDE.grid
    if not port.water or pk.of then return false end
    local f, z, ax = pk.frame, pk.site.access.z, Shell.axes(pk.frame)
    local w, d = math.ceil((pk.plan.w / 2 + step) / step), math.ceil((pk.plan.d + step) / step)
    for i = -w, w do
        for j = -1, d do
            local x, y = Shell.world(ax, i * step, j * step, 0)
            local h = port.water(x + dx, y + dy, z)
            if h and h > f.z - 1 then return true end
        end
    end
    return false
end
-- The water of the map comes a moment after him: one that stood already is looked at again until he goes down. True: it goes, and
-- is made again beside.
function P:_flooded(pk)
    if pk.nowhere or not self:_wet(pk, 0, 0) then return false end
    self.log("VCL|PARKING|WATER|" .. pk.key .. "|seen late")
    pk.redo, pk.dry = true, nil
    -- (never tried again, dry as it may look from the street: this ends)
    local list, a = self.soaked[pk.key] or {}, pk.aside or { 0, 0 }
    self.soaked[pk.key], list[#list + 1] = list, a
    return true
end
-- Is there water under or over the place of this level? Then it is made again further, once, before anything is built: nil while it is
-- looked at (a few places a tick: a wet one is known at once), then true. Nowhere dry: where it was, as before.
function P:_dry(pk)
    local port, key = self.o.port, pk.key
    if pk.dry or pk.of or not port.water then return true end
    local L = self.looks
    if not L or L.key ~= key then L = { key = key, k = 0 } self.looks = L end
    local far, dx, dy, wet
    local was = pk.aside or { 0, 0 }
    for try = 1, 8 do
        local turn = (L.k % 8) * pi / 4
        far = math.ceil(L.k / 8) * P.ASIDE.step
        -- (round the access, not round where it is now: never further than the rings)
        dx, dy = far * cos(turn) - was[1], far * sin(turn) - was[2]
        if L.k == 0 then dx, dy = 0, 0 end
        wet = false
        for _, q in ipairs(self.soaked[key] or {}) do if flat(q[1], q[2], was[1] + dx, was[2] + dy) < P.ASIDE.step / 2 then wet = true end end
        wet = wet or self:_wet(pk, dx, dy)
        if not wet or L.k >= 8 * P.ASIDE.rings then break end
        L.k = L.k + 1
        if try == 8 then return nil end
    end
    self.looks, pk.dry, pk.nowhere = nil, true, wet or nil
    if wet then self.places = nil end                       -- (the garages are told: no car is made there)
    if L.k == 0 then return true end
    if wet and self:_used(pk) then return true end
    self.log(string.format("VCL|PARKING|WATER|%s|%s", key, wet and "everywhere" or string.format("%.0f m further", far)))
    if wet then return true end
    if self:_used(pk) then
        if not self.trip or self.trip.dark or self.trip.phase ~= "build" then return true end
        self:_end("made again further")
        self:_say("The " .. (pk.house and "garage" or "parking") .. " is not ready. Try again in a moment.")
    end
    self.aside[key], self.dirty = { was[1] + dx, was[2] + dy }, true
    return nil
end
function P:_level(dt)
    local b, up, want = self.build, self.up, self.want
    if want and not up and not self:_dry(want) then want = nil end
    if up and up ~= want then
        -- First the cars are only records, then the floor may go.
        self:_standing(up, false)
        self.leaving = (self.leaving or 0) + dt
        if not up.of then                                       -- (no car was ever in a lobby)
            local g = self.o.garage and self.o.garage()
            local ok, done = true, true
            if g and g.settled then ok, done = pcall(g.settled, g, up.id) end
            if ok and done ~= true and self.leaving < 3 * P.GONE then return end
            if not self:_empty(up) and self.leaving < 4 * P.GONE then return end
            self:_hold_rest(up)
        end
        b:_wipe(up.id)
        self.gate, up.both = { k = 0, stay = 0 }, nil
        self.up, self.leaving, self.freed = nil, nil, self.clock
        up = nil
    end
    -- The cabin: with the level, or with him in it, or for a ride.
    local cab = base(want or self.inside or self.trip and self.trip.pk)
    if self.cab and self.cab ~= cab then
        b:_wipe(self.cab.cab.id)
        self.cab = nil
        self.lift = Lift.new(self.lift.o)
    end
    -- (a lobby and the parking are of the same pieces in the same places: what the game is still taking away is not taken for new)
    if want and not up and self.clock - (self.freed or -9) >= Runtime.REST then
        if self.o.wait and self.o.wait() then return end        -- (a villa is not all gone: never beside it, however long)
        self.waited = (self.waited or 0) + dt
        if want.house and want.both == nil then House.weigh(self, want) end
        -- Never beside what still stands, however long it takes: the trip gives up, the game would stop.
        -- (beside a lobby, or the garage of a house, one home may: his, or the one that stands ahead of him in the street)
        local R = self.o.remote
        if not self:_homes_gone((want.of or want.both) and (R and (R.inside or self.door or want.both and next(R.shells)) or "") or nil) then
            if self.waited >= P.GONE and self.waited - dt < P.GONE then self.log("VCL|PARKING|LATE|the place before still stands") end
            return
        end
        if not self:_plans() then return end
        self.up, self.waited, up = want, nil, want
    end
    if up then
        local s = b:_build(up.row)
        if not up.standing and self:_ready(up.id) then
            self:_free_below(up)
            self:_standing(up, true)
        end
    end
    -- (nor beside a villa that is not all gone: o.wait)
    if cab and cab.cab and (not up or up.standing or self.trip and self.trip.kind == "ride") and (self.cab or not (self.o.wait and self.o.wait())) then
        if not self.cab then
            self.cab = cab
            self.lift:set(cab.cabin)
        end
        b:_build(cab.cab)
    end
end
function P:_cabin_whole(pk) return pk.cab ~= nil and self.cab == pk and self:_ready(pk.cab.id) end

-- The gate ------------------------------------------------------------------------------------------------------------------
-- A point in the frame of the gate: how far inside, how far aside.
function P:_to_gate(pk, x, y)
    local g = pk.plan.gate
    if not g then return 99, 99 end
    local gx, gy, _, h = self:_gate_at(pk)
    local dx, dy = x - gx, y - gy
    return -dx * sin(h) + dy * cos(h), dx * cos(h) + dy * sin(h), h
end
-- Its movement: vcl_parking_gate.

-- A car --------------------------------------------------------------------------------------------------------------------
-- The trips ----------------------------------------------------------------------------------------------------------------
function P:_say(text) if self.o.notify then self.o.notify(text) end end
function P:_curtain(a) if self.o.curtain then pcall(self.o.curtain, a) end end
function P:_start(kind, pk, more)
    pk = base(pk)
    local t = { kind = kind, pk = pk, phase = "build", t = 0, all = 0 }
    for k, v in pairs(more or {}) do t[k] = v end
    self.trip = t
    self.log("VCL|PARKING|" .. string.upper(kind) .. "|" .. pk.key .. "|start")
    return t
end
function P:_to(phase)
    self.trip.phase, self.trip.t = phase, 0
end
function P:_end(why)
    local t = self.trip
    self.trip = nil
    self:_curtain(0)
    self.log(string.format("VCL|PARKING|%s|%s|%s|dark=%.1f", string.upper(t.kind), t.pk.key, why, t.black or 0))
end
function P:_enter(pk, at)
    self:_let_go()
    self.inside, self.at = pk, at
    self.log("VCL|PARKING|IN|" .. pk.key .. "|" .. at)
    if at == "level" then Guard.arrive(self, pk) end
end
function P:_leave()
    if self.inside then self.log("VCL|PARKING|OUT|" .. self.inside.key) end
    self:_let_go()
    self.inside, self.at, self.want, self.door = nil, nil, nil, nil
end
-- One that was made ours only for the passage is the game's again.
function P:_give_back(e)
    local g = self.o.garage and self.o.garage()
    if self.guests[e] and not (g and g.uid_of and g:uid_of(e)) then self.o.port.release(e) end
    self.guests[e] = nil
end

-- Common to both ways of a car: held over `to` in the dark until the ground answers, let go, looked at, twice at most.
-- True when it stands ; false when it does not.
function P:_landing(t, dt)
    if t.phase == "land" then
        self:_over(t.e, t.to, 1)
        if self:_floor(t.e, t.to.x, t.to.y, t.to.z, t.to.h, t.within) then
            self:_drop(t.e, t.to)
            self:_to("check")
        elseif t.t > (t.lost and P.LOST or P.LAND) then
            return false
        end
    elseif t.t >= P.CHECK then
        if self:_stood(t.e, t.to) then return true end
        if t.again then return false end
        t.again = true
        self:_to("land")
    end
    return nil
end
-- Back where it was, whatever stands there: it was there a moment ago.
function P:_undo(t, text)
    self.log("VCL|PARKING|BACK|" .. t.pk.key .. "|" .. text)
    t.to, t.say, t.back, t.again, t.within = t.from, text, true, true, 1.2
    self:_to("land")
end
function P:_car_trip(t, dt)
    local port, pk, e = self.o.port, t.pk, t.e
    if not port.exists(e) then
        self:_end("the car is gone")
        -- Without it he is in the level already, on foot: the floor stays.
        local x, y, z = self.o.travel.where()
        local f = pk.frame
        if t.dark and not self.inside and x and z < f.z + 8 and Shell.inside(f, pk.plan.w, pk.plan.d, x, y, f.z + 1, 7) then self:_enter(pk, "level") end
        return
    end
    if t.phase == "build" then
        -- In the light, and he keeps the wheel.
        local x, y = port.pos(e)
        local stays, why = Guard.kept(self, t, e)
        if not stays then
            if why then self:_say(why) end
            return self:_end(why or "left the wheel")
        end
        if t.kind == "drive_in" then
            local a = pk.site.access
            if not x or flat(x, y, a.x, a.y) > P.FAR then return self:_end("drove off") end
            local word = pk.house and "garage" or "parking"
            self.o.hint("Opening the " .. word .. "...", a.x, a.y, a.z + 1)
            if pk.nowhere then
                self:_say(P.WET)
                self.want, self.nap = nil, self.clock + P.NAP
                return self:_end("water everywhere")
            end
            if not pk.standing then
                if t.t > P.WAIT then
                    self:_say("The " .. word .. " is still loading. Try again in a moment.")
                    self.want, self.nap = nil, self.clock + P.NAP
                    return self:_end("too long")
                end
                return
            end
            if self:_flooded(pk) then
                self:_say("The " .. word .. " is not ready. Try again in a moment.")
                self.want = nil
                return self:_end("water")
            end
            local dx, dy, dz, dh = self.o.plans.at(pk.plan, pk.frame, pk.plan.drive)
            for _, q in ipairs(port.near(2, dx, dy, dz + 1, 5) or {}) do
                if q.e ~= e and abs(q.z - dz) < 3 then
                    self:_say("A car stands at the entrance of the " .. word .. ". " .. (pk.house and "Go in on foot" or "Take the lift") .. " and move it.")
                    self.nap = self.clock + P.NAP
                    return self:_end("the entrance is taken")
                end
            end
            t.to, t.within = { x = dx, y = dy, z = dz, h = dh }, 0.3
        end
        self:_to("down")
    elseif t.phase == "down" then
        t.dark = true
        self:_curtain(min(1, t.t / P.FADE))
        if t.t < P.FADE then return end
        local stays, why = Guard.kept(self, t, e)
        if not stays then
            if why then self:_say(why) end
            return self:_end(why or "left the wheel")
        end
        local x, y, z, h = port.pos(e)
        local _, _, _, low = port.size(e)
        t.from = { x = x, y = y, z = z - min(1.2, low or 0.6), h = h }
        if not port.keep(e) then self.guests[e] = true end
        if t.kind == "drive_in" then self:_to("land") else
            local a = P.out_of(pk)
            self:_over(e, { x = a.x, y = a.y, z = a.z, h = a.h }, 7)
            self:_to("street")
        end
    elseif t.phase == "street" then
        -- Over the access, seen by nobody, until the street answers: then the first free spot.
        local a = P.out_of(pk)
        self:_over(e, { x = a.x, y = a.y, z = a.z, h = a.h }, 7)
        local spot, known = self:_spot(pk, e)
        if spot then
            t.to, t.within = spot, 0.6
            self:_to("land")
        elseif t.lost then
            -- He cannot go back where he was: the access itself, when nothing better comes.
            if t.t > P.DARK then t.to, t.within = { x = a.x, y = a.y, z = a.z, h = a.h }, 1.5 self:_to("land") end
        elseif known and t.t > 0.5 then
            self:_undo(t, "The street is full. Wait a moment, then try again.")
        elseif t.t > P.LAND + 1 then
            self:_undo(t, "The street is not ready. Try again in a moment.")
        end
    elseif t.phase == "land" or t.phase == "check" then
        local stood = self:_landing(t, dt)
        if stood == nil then return end
        if not stood and not t.back and not t.lost then return self:_undo(t, "The car could not be moved. It is back where it was.") end
        -- (the water of a place far from the street is only seen from there)
        if stood and t.kind == "drive_in" and not t.back and self:_flooded(pk) then return self:_undo(t, "The " .. (pk.house and "garage" or "parking") .. " is not ready. Try again in a moment.") end
        if not stood then self:_drop(e, t.to) end
        port.hold(e, false)
        if (t.kind == "drive_in") == (not t.back) then
            self:_enter(pk, "level")
            self:_seen(pk, e)
        else
            self:_leave()
            self:_give_back(e)
            pk.left = true
        end
        if t.back then
            self.nap = self.clock + P.NAP
            self:_say(t.say)
        end
        if self.o.travel.face then pcall(self.o.travel.face) end
        self:_to("up")
    elseif t.phase == "up" then
        if t.t < P.FADE * 0.4 and self.o.travel.face then pcall(self.o.travel.face) end
        self:_curtain(t.light and 0 or max(0, 1 - t.t / P.FADE))
        if t.t >= P.FADE then self:_end(t.back and "back" or "done") end
    end
end

-- On foot: he is moved to a spot behind the short fade, and let go when the ground answers under him. then: what is done there.
function P:_walk(pk, to, done)
    self:_start("walk", pk, { to = to, done = done, phase = "down" })
end
function P:_walk_trip(t, dt)
    local T = self.o.travel
    if t.phase == "down" then
        t.dark = true
        self:_curtain(min(1, t.t / P.FADE))
        if t.t < P.FADE then return end
        local x, y, z, h = T.where()
        t.from = { x, y, z, h }
        self:_to("land")
    elseif t.phase == "land" then
        local to, x, y = t.to, T.where()
        local was = t.moved and to or t.from
        if x and was[1] and flat(x, y, was[1], was[2]) > P.JUMP then
            -- (a hospital, a mission, another save: the game has other plans for him)
            T.hold(false)
            self:_leave()
            return self:_end("he is somewhere else")
        end
        T.hold(true)
        if not t.moved then
            pcall(T.collide, to[1], to[2], to[3])
            T.move(to[1], to[2], to[3], to[4])
            t.moved = true
        end
        if T.face then pcall(T.face) end
        local _, _, g = self.o.port.ray(to[1], to[2], to[3] + 0.2, to[1], to[2], to[3] - 2.5)
        if g and t.t > 0.1 then
            T.hold(false)
            if t.done and not t.back then t.done() end
            self:_to("up")
        elseif t.t > (t.lost and P.LOST or P.LAND) then
            if t.lost then
                T.hold(false)
                if t.done then t.done() end
                self:_to("up")
            elseif t.back or not t.from[1] then
                T.hold(false)
                self:_to("up")
            else
                t.to, t.back, t.moved = t.from, true, nil
                self:_say(t.pk.house and "The door does not open. Try again in a moment." or "The lift does not answer. Try again in a moment.")
                self.nap = self.clock + P.NAP
                self:_to("land")
            end
        end
    elseif t.phase == "up" then
        if t.t < P.FADE * 0.4 and T.face then pcall(T.face) end
        self:_curtain(t.light and 0 or max(0, 1 - t.t / P.FADE))
        if t.t >= P.FADE then
            local nxt = not t.back and t.next or nil
            self:_end(t.back and "back" or "done")
            if nxt then nxt() end
        end
    end
end

-- The lift -------------------------------------------------------------------------------------------------------------------
-- Does the cabin open inside this home (sold with its lift, or one was bought and placed)? Then the doorway he placed, if he did.
function P:_own(row)
    local L = self.o.lift
    local f = L and L:frame_of(row.id) or nil
    return f ~= nil or Remote.private_lift(row.home), f
end
-- Has the building of this home a lift at all? (asked before one is sold)
function P:has_lift(id)
    local pk = self:of(id)
    return pk ~= nil and pk.cab ~= nil
end
-- The floors: { { n, text, to = "street" | "parking" | "lobby" | "home", id, floor, here }, ... }, the highest first. A lobby has the
-- floor of vcl_lobby it is made of. here: the one he is on (from: "street", "parking", a lobby, or the id of a home with its own lift).
function P:floors(pk, from)
    local out, street = {}, (pk.site.foot or pk.site.access).z
    local open = {}
    for _, r in ipairs(self.o.remote and self.o.remote.rows or {}) do open[r.id] = r.may and not r.evict end
    for _, floor in ipairs(Lobby.floors(pk.rows, street, function(q) return (self:_own(q)) end)) do
        local r, may = floor.rows[1], false                -- (not where all is let, or locked)
        for _, q in ipairs(floor.rows) do may = may or open[q.id] == true end
        if floor.private then
            if r.id == from or may then
                out[#out + 1] = { n = floor.n, text = floor.label .. "  " .. (r.name or "Home"), to = "home", id = r.id, here = r.id == from }
            end
        else
            local here = type(from) == "table" and from.n == floor.n and from.homes[1].id == r.id
            if here or may then out[#out + 1] = { n = floor.n, text = Lobby.text(floor), to = "lobby", floor = floor, here = here } end
        end
    end
    local under = -(pk.plan.level or 1)
    out[#out + 1] = { n = 0, text = "G  Street", to = "street", here = from == "street" }
    out[#out + 1] = { n = under, text = Lift.label(under) .. "  Parking", to = "parking", here = from == "parking" }
    table.sort(out, function(a, b) return a.n > b.n end)
    return out
end
-- The lobby of a floor: the one that stands when it is the same, else a new one. id: the home whose door he goes to (its home is
-- made first), nil: the first that is open.
function P:_lobby(pk, floor, id)
    local lob = Lobby.new(pk, floor)
    for _, q in ipairs({ self.up or false, self.want or false }) do if q and q.id == lob.id and q.of == pk then lob = q end end
    self.door = id
    for _, r in ipairs(self.o.remote and self.o.remote.rows or {}) do
        for _, q in ipairs(lob.homes) do if not self.door and q.id == r.id and r.may and not r.evict then self.door = r.id end end
    end
    return lob
end
-- Does all of it stand? Its lamps and its bench too, unless they take too long.
function P:_lobby_whole(lob, dt)
    if self.up ~= lob or not lob.standing then return false end
    lob.late = (lob.late or 0) + dt
    local s = self.build.shells[lob.id]
    return s ~= nil and (s.done or lob.late > Lobby.LATE)
end
-- The panel: the side menu, a row for each floor. from: where he is ; there(): is he still at the panel? ; fn(floor).
-- title, list (optional): another title, and those of the floors that are offered.
function P:_panel(pk, from, there, fn, title, list)
    local rows = {}
    for i, floor in ipairs(list or self:floors(pk, from)) do
        rows[i] = { text = floor.text, note = floor.here and "You are here" or floor.note }
        -- (in a cabin called from the street the street is the way out: it can be chosen)
        if (not floor.here or from == "street") and not floor.shut then
            rows[i].fn = function()
                self.panel = nil
                fn(floor)
            end
        end
    end
    self.panel, self.there = self.clock, there
    self.o.menu(title or "LIFT", rows, function() self.panel = nil end)
end

-- He is in the cabin, and chose. from: "level" (its doors are open on the parking) or "cabin" (they are shut).
function P:_ride(pk, floor)
    local here = self.inside
    if self.trip or not here or base(here) ~= pk then return end
    local x, y, z = self.o.travel.where()
    if not x or not Lift.holds(pk.cabin, x, y, z, 0.2) then return end
    self:_start("ride", pk, { floor = floor, phase = "close", back = self.at, n0 = self.at ~= "level" and 0 or here.of and here.n or -(pk.plan.level or 1) })
    self.lift:go(false)
end
function P:_ride_trip(t, dt)
    local pk, L, R, T = t.pk, self.lift, self.o.remote, self.o.travel
    local x, y, z = T.where()
    if not x then return end
    local lx, ly, lz = Lift.panel(pk.cabin)
    if t.phase == "close" then
        if not Lift.holds(pk.cabin, x, y, z, 0.2) then
            L:go(true)
            return self:_end("walked out")
        end
        if not L:shut() then
            if Lift.between(pk.cabin, x, y, z) then self.o.hint("Step away from the doors", lx, ly, lz) end
            if L.want == 1 and L:open() then L:go(false) end          -- (somebody stood between them)
            if t.t > 8 then L:go(true) return self:_end("the doors do not shut") end
            return
        end
        if self.at == "level" and not self.inside.of and not self:_kept(t) then
            self.o.hint("Lift   " .. Lift.label(t.n0), lx, ly, lz)
            return
        end
        self.inside, self.at = pk, "cabin"
        self:_to("ride")
        if T.turn then pcall(T.turn, (pk.cabin.heading + pi) % (2 * pi), P.TURN) end      -- to the doors, as one does in a lift
        return
    end
    if not Lift.holds(pk.cabin, x, y, z, P.JUMP) then
        self.noise, self.going = nil, nil
        self:_leave()
        return self:_end("he is somewhere else")
    end
    if t.phase == "back" then
        -- What he was to reach does not come: the parking again, else the street.
        self.going, self.want = nil, pk
        self.o.hint("Lift   " .. Lift.label(-(pk.plan.level or 1)), lx, ly, lz)
        if pk.standing then
            self.at = "level"
            L:ding()
            L:go(true)
            return self:_end("back")
        elseif t.t > P.WAIT then
            return self:_street(pk)
        end
        return
    end
    if t.phase == "ride" and t.t >= P.TURN and not t.turned then
        t.turned = true                                     -- (and the picture behind him: he came in with his back to the doors)
        if T.turn and T.face then pcall(T.face) end
    end
    -- Shut in: behind the doors, one thing goes and the other comes.
    if not self.noise or self.clock > self.noise then
        self.noise = self.clock + 3.9
        self.hum = self.o.port.sound and self.o.port.sound("lift-run", lx, ly, lz + 0.8) or nil
    end
    local to, ready = t.floor, false
    if to.to == "parking" then
        if not t.dry and not pk.standing and self:_flooded(pk) then
            self:_say("The parking is not ready. Try again in a moment.")
            self.want, self.going, self.noise = nil, nil, nil
            return self:_street(pk)
        end
        t.dry, self.want = true, pk
        ready = pk.standing
    elseif to.to == "home" then
        self.want, self.going = nil, to.id
        ready = not self.up and R ~= nil and R:_whole(to.id)
    elseif to.to == "lobby" then
        t.lobby = t.lobby or self:_lobby(pk, to.floor)
        self.want = t.lobby
        ready = self:_lobby_whole(t.lobby, dt)
    else
        ready = true
    end
    t.share = ready and min(1, (t.share or 0) + dt / 1) or min(0.85, t.t / (P.RIDE + 3))
    if ready and t.t < P.RIDE then t.share = max(t.t / P.RIDE, 0) end
    self.o.hint("Lift   " .. Lift.passing(t.n0, to.n, t.share), lx, ly, lz)
    if ready and t.t >= P.RIDE and t.share >= 1 then
        if self.hum and self.o.port.quiet then self.o.port.quiet(self.hum) end
        self.noise = nil
        L:ding()
        if to.to == "parking" or to.to == "lobby" then
            self.inside, self.at = t.lobby or pk, "level"
            Guard.arrive(self, self.inside)
            L:go(true)
            return self:_end("done")
        elseif to.to == "street" then
            return self:_street(pk)
        end
        if R:bring(to.id) then
            self:_to("handed")
            return
        end
    end
    if t.t > P.WAIT then
        self:_say("The lift cannot reach that floor now. Try again in a moment.")
        self.noise = nil
        self:_to("back")
    end
end
function P:_street(pk)
    if self.trip then self:_end("street") end
    self:_walk(pk, { foot_of(pk) }, function() self:_leave() end)
end
-- The home has him, behind its own fade.
function P:_handed(t)
    local R = self.o.remote
    if R.inside == t.floor.id then
        self:_leave()
        if not R.job then
            self.going = nil
            self:_end("done")
        end
    elseif not R.job then
        -- The home's own way back is its street door: is he still in the cabin, or in the lobby?
        local x, y, z = self.o.travel.where()
        self.going = nil
        local lob = self.inside
        if lob and (lob.of or lob.house) and x and Shell.inside(lob.frame, lob.plan.w, lob.plan.d, x, y, z, 1) then
            self:_say("This home is not ready. Try its door again in a moment.")
            self.nap = self.clock + P.NAP
            return self:_end(lob.of and "still in the lobby" or "still in the garage")
        end
        self:_say(t.pk.house and "This home is not ready. Try its door again in a moment." or "The lift cannot reach that floor now. Try again in a moment.")
        if x and t.pk.cabin and Lift.holds(t.pk.cabin, x, y, z, 1) then self:_to("back") else
            self:_leave()
            self:_end("at the door")
        end
    end
end

-- From the street, on foot: into the cabin, whose doors are shut, and its panel.
function P:_call(pk)
    self:_start("call", pk, {})
end
function P:_call_trip(t, dt)
    local pk = t.pk
    local x, y, z = self.o.travel.where()
    local s = t.home and t.home.door or nil
    if not s then
        local fx, fy, fz = foot_of(pk)
        s = { x = fx, y = fy, z = fz }
    end
    local R = self.o.remote
    if t.home then
        if R.inside ~= t.home.id or R.job then return self:_end("he left") end
        self.o.hint(t.floor.to == "lobby" and "Opening the lobby..." or "The lift is coming...", s.x, s.y, s.z)
    else
        if not x or flat(x, y, s.x, s.y) > P.FOOT + 2 then return self:_end("walked away") end
        local no = self:_cabin_whole(pk) and Guard.foot(self, true)
        if no then self:_say(no) self.nap = self.clock + P.NAP return self:_end(no) end
        self.o.hint("The lift is coming...", s.x, s.y, s.z + 0.2)
    end
    local lob = nil
    if t.floor and t.floor.to == "lobby" then
        -- Out by his front door: the lobby is made while he is still at home, and he finds himself before the same door.
        lob = t.lobby or self:_lobby(pk, t.floor.floor, t.home.id)
        t.lobby, self.want = lob, lob
    end
    if not self:_cabin_whole(pk) or lob and not self:_lobby_whole(lob, dt) then
        if t.t > P.WAIT / 2 then
            self:_say(lob and "The lobby is not ready. Try again in a moment, or go out to the street." or "The lift does not answer. Try again in a moment.")
            self.nap = self.clock + P.NAP
            self:_end("no cabin")
        end
        return
    end
    if lob then
        local spot, id = lob.doors[1].stand, t.home.id
        for i, r in ipairs(lob.homes) do if r.id == id then spot = lob.doors[i].stand end end
        self:_end("the lobby is there")
        self:_walk(pk, spot, function()
            self:_enter(lob, "level")
            self.want, self.door = lob, id
            R:let(id)
        end)
        return
    end
    local cx, cy, cz, ch = Lift.stand(pk.cabin)
    local home, floor = t.home, t.floor
    self:_end("the cabin is there")
    self:_walk(pk, { cx, cy, cz, ch }, function()
        self:_enter(pk, "cabin")
        if home then R:let(home.id) end
    end)
    self.trip.next = function()
        if floor then
            self:_start("ride", pk, { floor = floor, phase = "ride", back = "cabin", n0 = home and home.n or 0 })
        else
            self:_choose_floor(pk)
        end
    end
end
function P:_choose_floor(pk)
    local function there()
        local x, y, z = self.o.travel.where()
        return self.trip == nil and base(self.inside) == pk and x ~= nil and Lift.holds(pk.cabin, x, y, z, 0.2)
    end
    self:_panel(pk, self.at ~= "level" and "street" or self.inside.of and self.inside or "parking", there, function(floor) self:_ride(pk, floor) end)
end

-- What the homes ask at their way out (o.ways): true when the lift has the choice. lift: he is at the one he placed, not at his door.
function P:ways(row, lift)
    local pk, r = self:of(row.id)
    local own, placed = false, nil
    if r then own, placed = self:_own(r) end
    -- (with a lift placed elsewhere the front door is the way to the street, and nothing else)
    if (placed ~= nil) ~= (lift == true) then return false end
    if pk and pk.house then return House.ways(self, pk, row) end
    if not pk or not pk.cab or self.trip or self:_asked() or self.clock < self.nap then return false end
    local n, R = Lift.floor_of(r.home, (pk.site.foot or pk.site.access).z), self.o.remote
    local f = Shell.axes({ x = row.home.x, y = row.home.y, z = Remote.floor(row.home), heading = row.home.heading })
    local dx, dy, dz = Shell.world(f, 0, 0, 1.05)
    if placed then dx, dy, dz = PrivateLift.button(placed) end
    local function there()
        local x, y = self.o.travel.where()
        return self.trip == nil and R.inside == row.id and not R.job and x ~= nil and flat(x, y, dx, dy) < 4
    end
    local title, list = nil, nil
    if not own then
        -- His front door: the lobby of his floor, or straight to the street, which never depends on anything.
        for _, floor in ipairs(Lobby.floors(pk.rows, (pk.site.foot or pk.site.access).z, function(q) return (self:_own(q)) end)) do
            for _, q in ipairs(floor.rows) do
                if q.id == row.id then title, list = "FRONT DOOR", { { text = "Lobby", to = "lobby", floor = floor }, { text = "Street", to = "street" } } end
            end
        end
    end
    self:_panel(pk, row.id, there, function(floor)
        if R.inside ~= row.id or R.job or self.trip then return end
        if floor.to == "street" then R:_start("out", row) return end
        self:_start("call", pk, { home = { id = row.id, n = n, door = { x = dx, y = dy, z = dz } }, floor = floor })
    end, title, list)
    return true
end

-- In a lobby: the front doors of his homes. True when he is at one.
function P:_doors(lob, x, y, z, h, pressed)
    local R, i, _, key = self.o.remote, Lobby.at(lob, x, y, z, h)
    if not i or not R then return false end
    local row, d, name = nil, lob.doors[i], lob.homes[i].name or "Home"
    for _, r in ipairs(R.rows or {}) do if r.id == lob.homes[i].id then row = r end end
    local open = row ~= nil and row.may and not row.evict
    -- The home of the door he goes to takes the place of the other.
    if open then self.door = row.id end
    self.key = self.key or key
    if not key then self.o.hint(name, d.x, d.y, d.z + 1.5) return false end
    if not open then self.o.hint(row and row.note or "This home cannot be opened right now.", d.x, d.y, d.z + 1.05) return true end
    if not R:_whole(row.id) then
        self.o.hint("Preparing " .. name .. "...", d.x, d.y, d.z + 1.05)
        return true
    end
    self.o.hint("E   Enter " .. name, d.x, d.y, d.z + 1.05)
    if pressed and R:bring(row.id, d.leaf) then
        self.going = row.id
        self:_start("ride", lob, { floor = { n = lob.n, to = "home", id = row.id }, phase = "handed" })
    end
    return true
end

-- Every tick -------------------------------------------------------------------------------------------------------------------
-- In the street.
function P:_outside(dt, x, y, z, h)
    local o, R = self.o, self.o.remote
    if R and (R.job or R.inside) then
        self.want = nil
        return
    end
    if Guard.back(self, x, y, z) then return end
    self:_net(dt, x, y, z)
    if self.look > 0 then
        self.look = self.look - dt
        -- (his or not any more: the home may be sold ; far under it: he falls while the plans are looked at ; wide: the plan may be another)
        -- (it may have been made further, for the water: the nearest one then)
        local found, at = nil, math.huge
        for _, pk in ipairs(self.list) do
            local f, wide = pk.frame, P.WIDE + 2 * P.ASIDE.step * P.ASIDE.rings       -- (saved before it was moved, or after)
            local far = Shell.inside(f, pk.plan.w, pk.plan.d, x, y, f.z + 1, P.WIDE) and 0 or flat(f.x, f.y, x, y)
            if far < at and z < f.z + 3 and z > f.z - P.DEEP and Shell.inside(f, pk.plan.w, pk.plan.d, x, y, f.z + 1, wide) then found, at = pk, far end
        end
        if found then
            -- Saved there, or the script came back: no floor of ours yet.
            self.look = 0
            self.log("VCL|PARKING|FOUND|" .. found.key)
            return self:_rescue(found, found.house and "You are back in front of the garage." or "You are back at the entrance of the building.")
        end
    end
    -- (before anything of it is built, its cabin included)
    for _, pk in ipairs(self.mine) do
        if flat(x, y, pk.site.access.x, pk.site.access.y) < P.FAR and abs(z - pk.site.access.z) < 12 then
            if pk.dry and self.clock >= (pk.look or 0) then
                pk.look = self.clock + 1
                self:_flooded(pk)
            end
            if pk.redo and self.up ~= pk then pk.redo = nil end
            if pk.redo or not pk.dry and self:_dry(pk) == nil then
                self.want = nil
                return
            end
        end
    end
    local e = o.port.driving()
    local near, d = nil, math.huge
    if e and o.port.speed(e) < P.SLOW then
        for _, pk in ipairs(self.mine) do
            local a = pk.site.access
            local far = flat(x, y, a.x, a.y)
            if far > P.NEAR then pk.left = nil end
            if abs(z - a.z) < 5 and far < (pk == self.want and P.FAR or P.NEAR) and far < d then near, d = pk, far end
        end
    end
    -- (just out of it: not built again for him unless he asks)
    local want = near and not near.left and near or not e and House.near(self, x, y, z) or nil
    if self.want ~= want then self.want = want end      -- (nil written where nothing is: a new block of 1 KiB, at every tick)
    if self.clock < self.nap or self:_asked() then return end
    local pressed = o.pressed() == true
    if near then
        local a = near.site.access
        if d <= P.REACH and o.port.speed(e) < P.STOP and near.plan.gate then
            local no = Guard.car(self, e, pressed)
            if no == false then return end                  -- (he does not sit there yet, or somebody pulls)
            no = no or near.nowhere and P.WET or o.port.trailer and o.port.trailer(e) and P.TRAILER or no
            self.key = true
            o.hint(no or "E   Drive in", a.x, a.y, a.z + 1)
            if pressed and not no then
                if o.port.mission() then return self:_say("Not during a mission. Finish it first.") end
                self:_start("drive_in", near, { e = e })
            end
        end
        return
    end
    if e or o.port.seated() or o.taken and o.taken() or House.outside(self, x, y, z, h, pressed) then return end
    for _, pk in ipairs(self.mine) do
        local sx, sy, sz = foot_of(pk)
        if pk.site.foot and pk.cab and #pk.rows > 0 and flat(x, y, sx, sy) < P.FOOT and abs(z - sz) < 2 then
            local no = Guard.foot(self, pressed)
            self.key = true
            o.hint(no or "E   Take the lift", sx, sy, sz + 0.2)
            if pressed and no then self:_say(no) elseif pressed then self:_call(pk) end
            return
        end
    end
end

-- To the street, with the car he drives when he drives one.
function P:_rescue(pk, text)
    local e = self.o.port.driving()
    self:_say(text)
    if e then
        local t = self:_start("drive_out", pk, { e = e, phase = "down" })
        t.t, t.lost = P.FADE, true
    else
        self:_street(pk)
        self.trip.lost = true                               -- (nothing to go back to)
    end
end

-- In the level, or shut in its cabin.
function P:_within(dt, x, y, z, h)
    self:_net(dt, x, y, z)
    local o, pk, L = self.o, self.inside, self.lift
    local f, gone = pk.frame, "The floor of the " .. (pk.of and "lobby" or pk.house and "garage" or "parking") .. " is missing. You are back in the street."
    if not Shell.inside(f, pk.plan.w, pk.plan.d, x, y, f.z + 1, 7) or z > f.z + 8 or z < f.z - 60 then
        -- Somewhere else altogether: another save, or the game put him there. Nothing moves him.
        self.log("VCL|PARKING|GONE|" .. pk.key)
        return self:_leave()
    end
    self.want = self.at == "level" and pk or nil
    Guard.within(self, pk)
    if not o.port.alive() then return end
    local e = o.port.driving()
    if z < f.z - 2.5 then return self:_rescue(pk, gone) end
    -- The floor under him, four times a second.
    self.foot_in = (self.foot_in or 0) - dt
    if self.foot_in <= 0 and not (o.port.seated() and not e) then
        self.foot_in = 0.25
        local _, _, g = o.port.ray(x, y, z + 0.3, x, y, z - 3.5, e)
        if g and self.catch then
            self.log(string.format("VCL|PARKING|CAUGHT|%s|held=%.1f", pk.key, self.clock - self.catch))
            self:_let_go()
        elseif not g then
            if self.catch and self.caught ~= (e or false) then      -- (he got out of the car it held, or in)
                local since = self.catch
                self:_let_go()
                self:_hold_on(e)
                self.catch = since
            end
            if not self.catch then
                self:_hold_on(e)
                self.build:_mend(self.at == "level" and pk.id or pk.cab.id, 0.8, "under him")
            elseif self.clock - self.catch > P.CATCH then
                self:_let_go()
                return self:_rescue(pk, gone)
            end
        end
    end
    if self.catch then return end
    local pressed = o.pressed() == true and self.clock >= self.nap and not self:_asked()
    if e then
        -- To the gate: it opens for who comes to it, and the street is behind it.
        local ex, ey, _, eh = o.port.pos(e)
        local inward, aside, gh = self:_to_gate(pk, ex, ey)
        local _, long = o.port.size(e)
        -- Nose to the gate, or backing towards it: in a narrow garage nobody turns round.
        local b = self.backing
        if not b or b.e ~= e then b = { e = e, x = ex, y = ey, back = 0 } self.backing = b end
        local ahead = (ey - b.y) * cos(eh) - (ex - b.x) * sin(eh)
        b.x, b.y = ex, ey
        if ahead < 0 then b.back = min(2, b.back - ahead) elseif ahead > 0.005 then b.back = max(0, b.back - 2 * ahead) end
        -- A long one lands with its tail at the gate and has no room to back: asked there, never taken out by itself.
        local tail = inward - (long or 4.6) / 2
        local nose = gh and abs(turned(eh - gh)) > pi / 2
        local backs = gh and (nose or b.back > P.GATE.back)
        local away = backs or gh and tail < P.GATE.back + P.GATE.tight
        local close = away and inward < P.GATE.near and abs(aside) < P.GATE.aside
        self:_gate(dt, pk, close)
        if close and self.wheel == e then
            local gx, gy, gz = o.plans.at(pk.plan, f, pk.plan.gate)
            self.key = true
            -- (his back to the gate, he does not see it: said over the car)
            if not backs then gx, gy = ex, ey end
            if self.clock >= self.nap then o.hint("E   Drive out", gx, gy, gz + 1.2) end
            local through = backs and self.gate.k >= 0.9 and tail < P.GATE.nose
            if self.clock >= self.nap and (pressed or through) then
                -- (when the street can be read from here, it is not left for nothing)
                local spot, known = self:_spot(pk, e)
                if known and not spot then
                    self.nap = self.clock + P.NAP
                    return self:_say("The street is full. Wait a moment, then try again.")
                end
                if #(self:_loose(pk, e) or {}) > 0 then self:_say(P.LOOSE) end
                self:_start("drive_out", pk, { e = e, phase = "down" })
            end
        end
        return
    end
    if o.port.seated() or self:_asked() then
        if self.at == "level" then self:_gate(dt, pk, false) end
        return
    end
    if self.at == "level" and self:_gate_foot(dt, pk, x, y, pressed) then return end
    if pk.house then return House.within(self, pk, x, y, z, h, pressed) end
    if not pk.cab then return end
    if Lift.holds(pk.cabin, x, y, z) then
        local px, py, pz = Lift.panel(pk.cabin)
        self.key = true
        o.hint("E   Choose a floor", px, py, pz)
        if pressed then self:_choose_floor(base(pk)) end
    elseif pk.of and self.at == "level" and self:_doors(pk, x, y, z, h, pressed) then
        return
    elseif self.at == "level" and Lift.before(pk.cabin, x, y, z) and L:shut() and self:_cabin_whole(base(pk)) then
        local px, py, pz = Lift.button(pk.cabin)
        self.key = true
        o.hint(L.call and "The lift is coming..." or "E   Call the lift", px, py, pz)
        if pressed then L:ring() end
    end
end

function P:_tick(dt)
    self.clock = self.clock + dt
    self.key = false
    self.o.hint(nil)
    self:_keep_up(dt)
    Guard.tick(self)
    Fit.tick(self, dt)
    local x, y, z, h = self.o.travel.where()
    local t = self.trip
    if type(x) ~= "number" then return end
    if self:_who(x, y, z) then t = nil end
    if self.panel and self.there and not self.there() and self.o.unmenu then self.o.unmenu() self.panel = nil end
    if t then
        t.t, t.all = t.t + dt, t.all + dt
        if t.dark then t.black = (t.black or 0) + dt end
        self.key = true
        if t.kind == "drive_in" then self.want = t.pk end
        if t.kind == "drive_in" or t.kind == "drive_out" then self:_car_trip(t, dt)
        elseif t.kind == "walk" then self:_walk_trip(t, dt)
        elseif t.kind == "call" then self:_call_trip(t, dt)
        elseif t.phase == "handed" then self:_handed(t)
        elseif t.kind == "house" then House.trip(self, t, dt)
        else self:_ride_trip(t, dt) end
        -- (never long in the dark, even over a street that does not load)
        if t.lost and (t.black or 0) > P.DARK and self.trip == t then t.light = true self:_curtain(0) end
    elseif self.inside then
        self:_within(dt, x, y, z, h)
    else
        self:_outside(dt, x, y, z, h)
    end
    self:_level(dt)
    local pk = self.cab
    if pk then self.lift:tick(dt, self.build.shells[pk.cab.id], x, y, z, self.trip == nil and self.at == "level") end
end

function P:step(dt)
    if (self.garage or self.texts) and self:_desk(dt) then return true end
    if self.dirty and self:_plans() then
        local ok, err = pcall(self.refresh, self)
        if not ok then self.log("VCL|PARKING|ERROR|list|" .. tostring(err)) end
    end
    local okF, fell = pcall(self._falls, self, type(dt) == "number" and dt > 0 and min(dt, 1) or 0)
    if not okF and self.said ~= tostring(fell) then
        self.said = tostring(fell)
        self.log("VCL|PARKING|ERROR|falls|" .. self.said)
    end
    if #self.mine == 0 and self.look <= 0 and not self.inside and not self.trip and not self.up and not self.cab then return true end
    local ok, err = pcall(self._tick, self, type(dt) == "number" and dt > 0 and min(dt, 0.25) or 0)
    if ok then
        self.faults = 0
        return true
    end
    self.faults = (self.faults or 0) + 1
    if self.said ~= tostring(err) then
        self.said = tostring(err)
        self.log("VCL|PARKING|ERROR|tick|" .. self.said)
    end
    -- Never left in the dark by a fault of ours: where he was, or in the street.
    if self.trip and (self.faults >= 3 or self.trip.dark) then pcall(self._break, self) end
    return false
end
function P:_break()
    local t, port = self.trip, self.o.port
    self.trip = nil
    self:_curtain(0)
    self.log("VCL|PARKING|BROKEN|" .. t.kind .. "|" .. t.phase)
    self.going = nil
    if t.e and port.exists(t.e) then
        local a = t.from or P.out_of(t.pk)
        if t.dark and t.from then port.put(t.e, a.x, a.y, a.z + 1, a.h) end
        port.hold(t.e, false)
        port.settle(t.e)
    elseif t.from and t.from[1] then
        self.o.travel.move(t.from[1], t.from[2], t.from[3], t.from[4])
        self.o.travel.hold(false)
    else
        self.o.travel.hold(false)
    end
    self:_say("Something went wrong. You are back where you were.")
end

-- Another save is being loaded: the game places him itself.
function P:abandon()
    local t = self.trip
    if t then
        if t.e and self.o.port.exists(t.e) then self.o.port.hold(t.e, false) end
        pcall(self.o.travel.hold, false)
        self:_curtain(0)
        self.log("VCL|PARKING|ABANDON|" .. t.kind .. "|" .. t.phase)
    end
    if self.panel and self.o.unmenu then pcall(self.o.unmenu) end
    self.trip, self.going, self.panel, self.key = nil, nil, nil, false
    self:_leave()
    self.look, self.dirty, self.fall, self.stood, self.netted, self.ghosts = P.FIRST, true, nil, nil, {}, nil
end

-- The script stops: nobody, and no car, is left in a level that goes.
function P:release()
    local t, port, pk = self.trip, self.o.port, self.inside or self.trip and self.trip.pk
    if pk and (self.inside or t and t.dark) then
        local e = t and t.e or port.driving()
        if e and port.exists(e) then
            self.spot_at = nil
            local ok, spot = pcall(self._spot, self, pk, e)
            spot = ok and spot or P.out_of(pk)
            port.put(e, spot.x, spot.y, spot.z + 1, spot.h)
            port.hold(e, false)
            port.settle(e)
        else
            self.o.travel.move(foot_of(pk))
            self.o.travel.hold(false)
        end
    end
    self.trip = nil
    self:_curtain(0)
    if self.up then
        self:_standing(self.up, false)
        if not self.up.of then
            -- (his kept cars are records: they go before their floor)
            local g = self.o.garage and self.o.garage()
            if g and g.settled then pcall(g.settled, g, self.up.id) end
            pcall(self._empty, self, self.up)
            pcall(self._hold_rest, self, self.up)
        end
    end
    -- What was kept down there for later: to the street, while there is room.
    for _, q in ipairs(self.list) do
        for e in pairs(self.stored[q.key] or {}) do
            self.spot_at = nil
            local ok, s = pcall(self._spot, self, q, e)
            if ok and s and port.exists(e) then
                port.put(e, s.x, s.y, s.z + 1, s.h)
                port.hold(e, false)
                port.settle(e)
                self:_give_back(e)
            end
        end
    end
    self:_leave()
    for _, q in ipairs(self.mine) do if q.reserved then pcall(port.reserve, q.site.access, false) end end
    self.build:release()
end

require("vcl_parking_gate")(P)
require("vcl_parking_lights")(P)
require("vcl_parking_ways")(P)
require("vcl_parking_fetch")(P)

return P
