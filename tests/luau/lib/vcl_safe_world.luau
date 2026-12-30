-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- One street for the attacks on kept cars: the real garages (their rules, records and calls) and the real parkings on the same cars, in the
-- order of vcl.luau ; and what a game does to them: another save loaded, the script started again, another character, a death, a car that
-- the game takes away far from him and puts back under another handle. Two buildings, 62 m apart: "ocean" (two homes) and "bay" (one).
local T = require("vise_test")
local Play = require("vcl_garage_game")
local L = require("vcl_parking_world")
local Buildings = require("vcl_buildings")
local Lift = require("vcl_lift")
local Listings = require("vcl_listings")
local Methods = require("vcl_methods")
local Plan = require("vcl_parking_plan")
local Remote = require("vcl_remote")
local Shell = require("vcl_shell")

local W = {}
local count = 0
W.GROUND = 12.27
local GROUND = W.GROUND
W.DEEP = GROUND - 30                -- under it nothing of the pretend town: a car or a person there is on a level, or in the void

-- opts: preset ; own = { names } ; keeps (metres: see vcl_garage_world) ; bay (metres from one entrance to the other) ; guard ; water(x, y)
function W.new(opts)
    opts = opts or {}
    local s = { said = {}, opts = opts }
    local g = Play.game({ parkings = true, floor = GROUND, blocks = opts.blocks })
    s.g = g
    if opts.vault then g.shelf = require("vcl_shelf_world").new(6) end
    g.start()
    g.w.keeps = opts.keeps
    for _, id in ipairs(opts.own or { "suburban" }) do g.own(id) end
    s.homes = {}
    for _, id in ipairs({ "suburban", "starter", "villa" }) do
        local l = Listings.get(id)
        assert(Remote.create(s.homes, assert(Methods.spot(Buildings.get(l.site), l.door)), { w = l.w, d = l.d, site = l.site }))
    end
    local h = s.homes[1]
    local function site(key, name, dx, dy)
        return { key = key, name = name, preset = opts.preset or "compact4", included = 1, access = { x = h.x + dx, y = h.y + dy, z = GROUND, h = 0.7 }, foot = { x = h.x + dx + 12, y = h.y + dy, z = GROUND, h = 0 } }
    end
    s.ocean, s.bay = site("ocean", "Ocean View Parking", 30, 30), site("bay", "Bay Parking", 30 + (opts.bay or 62), 30)
    if opts.turn then s.ocean.access.h, s.bay.access.h = opts.turn[1], opts.turn[2] end
    s.me = { x = s.ocean.access.x, y = s.ocean.access.y - 10, z = GROUND + 1, h = 0 }

    -- The script: its homes, its parkings. The garages are those of g.
    function s.build()
        local w
        w = L.world({ ground = GROUND, plans = Plan, data = require("vcl_parking_plan_data"), delay = 0.02, homes = s.homes, cars = g.w.cars, garage = g.garage, guard = opts.guard,
            owns = function(id) return g.core:owns(id) end, site_of = function(q) if s.no_site and s.no_site(q) then return nil end return (q == s.homes[1] or q == s.homes[2]) and s.ocean or q == s.homes[3] and s.bay or nil end })
        s.w, w.me = w, s.me
        w.o_garage = g.garage
        w.parking.o.garage = function() return g.garage end
        w.parking:watch(g.garage)
        g.garage.o.parkings = function() return w.parking:parkings() end
        local P = w.port
        P.driving = function() return w.seat and g.w.cars[w.seat] and w.seat or nil end
        P.seated = function() return w.seat ~= nil or s.beside ~= nil end
        P.keep = function(e) local c = g.w.cars[e] local was = c.mission == true c.mission = true return was end
        P.release = function(e) if g.w.cars[e] then g.w.cars[e].mission = false end end
        P.who = function() return s.who end
        if opts.water then P.water = opts.water end
        P.trailer = function(e) local c = g.w.cars[e] return c ~= nil and c.trailer == true end
        P.unseen = function(e) return g.w.cars[e] ~= nil and g.w.cars[e].hidden == true end
        P.wades = function() return s.swims == true end
        local put = P.put
        P.put = function(e, ...) if g.w.cars[e] then return put(e, ...) end end
        local hold, settle = P.hold, P.settle
        P.settle = function(e) return g.w.cars[e] ~= nil and settle(e) end
        P.hold = function(e, on) if g.w.cars[e] then return hold(e, on) end end
        s.gen = s.gen or g.core.gen
        return w
    end
    s.who = "jason"
    s.build()

    local function both()
        local p, w = g.w.player, s.w
        p.x, p.y, p.z, p.h, p.car = w.me.x, w.me.y, w.me.z, w.me.h or 0, w.seat
        g.w.levels = {}
        local up = w.parking.up
        if up and up.standing then g.w.levels[1] = { id = up.id, x = up.frame.x, y = up.frame.y, z = up.frame.z, r = 60 } end
    end
    -- One tick, in the order of vcl.luau. The key is pressed in it when s.press.
    function s.tick(dt)
        local w = s.w
        local press = s.press == true
        s.press = nil
        if w.seat and not g.w.cars[w.seat] then w.seat = nil end
        both()
        g.core:sync(dt)
        g.pay:tick()
        if w.parking.trip and not g.core.ready then w.parking:abandon() end
        if g.core.ready and s.gen ~= g.core.gen then
            s.gen = g.core.gen
            w.remote:look_again()
            w.parking:abandon()
            for _, r in ipairs(w.rows) do r.may = g.core:owns(r.id) end
        end
        for _, r in ipairs(w.rows) do r.may = g.core:owns(r.id) end
        w.press = press
        w.tick(dt)
        both()
        g.w.tick(dt)
        local ok, err = pcall(g.garage.tick, g.garage, dt, press and not w.parking:has_key())
        if not ok then s.error = tostring(err) end
        if w.parking.said then s.error = "parking: " .. w.parking.said end
        -- How long is he, or a car of the town, under the ground with nothing under it?
        local up = w.parking.up
        local level = up and up.standing and up.frame or nil
        local function lost(x, y, z) return z < W.DEEP and not (level and z > level.z - 1 and z < level.z + 8) end
        local home = w.remote.inside or w.remote.job
        s.void = lost(w.me.x, w.me.y, w.me.z) and not home and not w.held and (s.void or 0) + dt or 0
        s.worst = math.max(s.worst or 0, s.void)
        for _, c in pairs(g.w.cars) do
            c.void = lost(c.x, c.y, c.z) and not c.held and not c.frozen and (c.void or 0) + dt or 0
        end
    end
    function s.turn(seconds, stop, dt)
        dt = dt or 0.05
        for i = 1, math.max(1, math.floor(seconds / dt + 0.5)) do
            count = count + 1                               -- (a tick here is some 3,000 steps: many in one of the host)
            if count % (s.quick or 20) == 1 then T.wait(1) end
            s.tick(dt)
            if stop and stop() then return true end
        end
        return stop == nil
    end
    function s.key() s.press = true s.turn(0.05) end
    function s.sit(c)
        for _, q in pairs(g.w.cars) do if q.driver == g.w.me then q.driver = nil end end      -- (one seat at a time)
        s.w.seat = c.handle c.driver = g.w.me s.w.me = { x = c.x, y = c.y, z = c.z, h = c.h } s.me = s.w.me end
    function s.rise() local c = s.w.seat and g.w.cars[s.w.seat] s.w.seat = nil if c then c.driver = nil s.w.me = { x = c.x + 1.6, y = c.y, z = c.z, h = 0 } end return c end
    function s.at(x, y, z) if s.w.seat then s.rise() end s.w.me = { x = x, y = y, z = z or GROUND + 1, h = 0 } s.w.held = false end
    function s.away() s.at(s.ocean.access.x - 400, s.ocean.access.y) end
    function s.logs() return table.concat(s.w.logs, " ; ", math.max(1, #s.w.logs - 7)) .. " | " .. table.concat(g.logs, " ; ", math.max(1, #g.logs - 5)) .. " | " .. table.concat(s.w.notes, " ; ") .. " | " .. tostring(s.error) end
    function s.spawn(site, model)
        local a = (site or s.ocean).access
        return g.w.spawn(model or Play.SEDAN, a.x, a.y, GROUND + 0.6, a.h)
    end
    function s.settled() return s.w.parking.trip == nil end
    -- By car, from the entrance to the level.
    function s.drive_in(c, at)
        local a = (at or s.ocean).access
        c.x, c.y, c.z, c.h, c.speed = a.x + 30, a.y, GROUND + 0.6, a.h, 0
        s.sit(c) s.turn(0.3)
        c.x, c.y, c.h = a.x, a.y, a.h
        T.truthy(s.turn(5, function() return s.w.hint == "E   Drive in" end), "at the access: " .. s.logs())
        s.key()
        T.truthy(s.turn(20, function() return s.w.parking.inside ~= nil and s.settled() end), "in: " .. s.logs())
        return s.w.parking.inside
    end
    function s.free(pk, state)
        for _, q in ipairs(pk.spots) do local b = g.garage:bays(pk.id)[q.n] if b and b.state == (state or "free") then return q end end
        return nil
    end
    function s.onto(c, q) c.x, c.y, c.h, c.speed = q.x, q.y, q.h, 0 s.turn(0.05) end
    function s.keep(c, q)
        s.onto(c, q)
        T.truthy(s.turn(3, function() return g.hint == "E   Keep this car here" or g.hint == "E   Put the car back" end), "the key on the place: " .. tostring(g.hint) .. s.logs())
        s.key()
        -- (a tinted car is tried first ; he says yes when he is asked)
        local garage = g.garage
        s.turn(30, function() return garage:uid_of(c.handle) ~= nil or garage.ask ~= nil or garage.proof == nil end)
        if garage:uid_of(c.handle) == nil and garage.ask then s.turn(0.2) s.key() end
        local uid = garage:uid_of(c.handle)
        T.truthy(uid ~= nil, "a record: " .. s.logs())
        return uid
    end
    -- A car of his kept on the level of a building ; he stands beside it.
    function s.kept(at, model)
        local c = s.spawn(at, model)
        local pk = s.drive_in(c, at)
        local uid = s.keep(c, assert(s.free(pk), "a free place"))
        s.rise() s.turn(0.3)
        return uid, c, pk
    end
    function s.to_gate()
        local pk, c = s.w.parking.inside, g.w.cars[s.w.seat]
        local gx, gy, _, gh = Plan.at(pk.plan, pk.frame, pk.plan.gate)
        c.x, c.y, c.h, c.speed = gx - math.sin(gh) * 4, gy + math.cos(gh) * 4, gh + math.pi, 0
        s.turn(2.6)
    end
    function s.drive_out()
        s.to_gate() s.key()
        return s.turn(15, function() return s.w.parking.inside == nil and s.settled() end)
    end
    function s.cabin()
        local pk = s.w.parking.inside
        s.w.me.x, s.w.me.y = Shell.world(Shell.axes(pk.cabin), 0, -2.5, 0)
        s.w.me.z = pk.frame.z + 1
        T.truthy(s.turn(13, function() return s.w.hint == "E   Call the lift" end), "the button: " .. s.logs())
        s.key()
        T.truthy(s.turn(4, function() return s.w.parking.lift:open() end), "its doors")
        local x, y, z, hd = Lift.stand(pk.cabin)
        s.w.me = { x = x, y = y, z = z, h = hd }
        s.turn(0.1)
        s.key()
        T.truthy(s.w.asked ~= nil, "the panel: " .. s.logs())
    end
    function s.lift_up()
        s.cabin()
        T.truthy(L.pick(s.w, "Street"), "the street")
        return s.turn(40, function() return s.w.parking.inside == nil and s.settled() end)
    end
    -- Another save. o.keep: what stood in the street is still there ; o.car: he finds himself in the car he sat in, made again by the game.
    function s.save() return { disk = g.snapshot(), me = table.clone(s.w.me), money = g.money, cars = #g.garage.d.cars, seat = s.w.seat and g.w.cars[s.w.seat] and Play.copy(g.w.cars[s.w.seat]) or nil } end
    function s.load(k, o)
        o = o or {}
        g.load(k.disk)
        if not o.keep then for e in pairs(g.w.cars) do g.w.cars[e] = nil end g.w.stored = {} end
        s.w.seat = nil
        for _, c in pairs(g.w.cars) do if c.driver == g.w.me then c.driver = nil end end
        s.w.me = table.clone(k.me)
        s.w.held, s.w.dead = false, false
        if o.car and k.seat then
            local c = g.w.spawn(k.seat.model, k.seat.x, k.seat.y, k.seat.z, k.seat.h)
            c.slots, c.plate, c.dirt, c.fuel = table.clone(k.seat.slots), k.seat.plate, k.seat.dirt, k.seat.fuel
            s.sit(c)
            return c
        end
    end
    -- The script alone starts again. o.crash: without a word.
    function s.restart(o)
        local w = s.w
        s.me = w.me
        if not (o and o.crash) then w.parking:release() g.garage:unload() w.remote:release() end
        local seat, me = w.seat, w.me
        g.garage.o.parkings = function() return {} end
        g.core, g.garage.tick = g.core, g.garage.tick
        local p = g.w.player
        p.x, p.y, p.z, p.car = me.x, me.y, me.z, seat
        g.parkings = {}
        g.start(true)
        s.me = me
        s.build()
        s.w.seat, s.gen = seat, g.core.gen
    end
    -- The whole game starts again: the street is empty, the shelves of the garages are read from their files.
    function s.boot()
        if g.shelf then g.shelf.flush() g.shelf.restart() end
        s.rise()
        for e in pairs(g.w.cars) do g.w.cars[e] = nil end
        g.w.stored = {}
        s.away()
        s.restart({ crash = true })
    end
    -- More parts on a car, as real ones have, unlike those of another.
    function s.dress(c, k)
        for i = 0, 30 do
            local all = g.w.parts[g.w.BODY + i]
            if all then c.slots[g.w.BODY + i] = all[math.floor(math.sin(i * 7 + k * 31) * 999) % #all + 1] end
        end
    end
    -- The bodies of a record in the town: those that are seen.
    function s.bodies(uid)
        local c, n = g.garage:car(uid), 0
        for _, v in pairs(g.w.cars) do if c and v.model == c.model and (v.plate:gsub("%s+$", "")) == c.plate and not v.hidden then n = n + 1 end end
        return n
    end
    -- A copy that was tried, or a car half made, that nobody will take away: how many of them.
    function s.ghosts()
        local n, garage = 0, g.garage
        for e, v in pairs(g.w.cars) do
            local known = garage:uid_of(e) ~= nil or garage.proof and garage.proof.copy == e
            for _, o in ipairs(garage.orphans) do known = known or o == e end
            if v.hidden and not known then n = n + 1 end
        end
        return n
    end
    function s.count() local n = 0 for _ in pairs(g.w.cars) do n = n + 1 end return n end
    return s
end
return W
