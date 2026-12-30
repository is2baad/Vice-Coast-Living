-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The rental life (vcl_life_world) and the garages (vcl_garage) of one save together: two homes in a building whose parking has some
-- places, as vcl.luau puts them together. The street of the cars is that of vcl_garage_world.
local T = require("vise_test")
local G = require("vcl_garage")
local L = require("vcl_life_world")
local Menu = require("vcl_menu")
local P = require("vcl_let_places")
local Port = require("vcl_garage_port")
local World = require("vcl_garage_world")

local SEDAN, FLOOR = "0xBF0A70C52349C98F", 12
local M = { A = L.A, B = L.B, SEDAN = SEDAN, KEY = "pk_test" }

-- o: as L.world ; places (4), included (1), no_garage
function M.world(o)
    o = o or {}
    local w = L.world(o)
    local start, tick = w.start, w.tick
    local homes = { M.A, M.B }
    for i = 3, o.homes or 2 do homes[i] = "remote." .. i end
    w.shut = {}
    w.park = { id = M.KEY, name = "Test Parking", kind = "residential", level = 1, homes = homes, included = o.included or 1, standing = true, spots = {} }
    for n = 1, o.places or 4 do w.park.spots[n] = { n = n, x = n * 2.6, y = 500, z = FLOOR, h = 0, w = 2.6, l = 5.2, t = "standard" } end
    local function store(name)
        return { load = function() if w.shut[name] then return w.gen, nil, "not_read" end return w.gen, w.blocks[name], nil end,
            save = function(_, text)
                if w.refuse(name) or #text > 4096 then return false end
                w.blocks[name] = text
                w.tap(name)
                return true
            end }
    end
    function w.start()
        T.wait(1)
        start()
        w.garage = nil
        if o.no_garage then return end
        w.street = World.new({ floor = FLOOR, models = { [SEDAN] = true } })
        w.street.player.x, w.street.player.y, w.street.player.z = 0, 480, FLOOR + 1
        local log = function(s) table.insert(w.logs, s) end
        local stores = {}
        for i, name in ipairs(G.SAVE_NAMES) do stores[i] = store(name) end
        w.garage = G.new({ core = w.core, stores = stores, parkings = function() return { w.park } end, pay = function() return w.life.pay end, log = log,
            port = Port.new({ vise = w.street.vise, log = log, ray = function(ax, ay, az, _, _, bz)
                local z = w.street.ground(ax, ay, az)
                if z and z > bz then return ax, ay, z end
            end }),
            notes = { get = function() return {} end, set = function() end }, say = function(s) table.insert(w.notes, s) end, hint = function(s) w.hints.garage = s end })
        w.life.garage = w.garage
        w.core.guard = function(id) return w.garage:keeps(id) end
        w.core.on_result = function(r) if r.ok and r.kind == "sell" then w.garage:sold(r.id) end end
    end
    local n = 0
    function w.tick(dt)
        n = n + 1
        if n % 5 == 0 then T.wait(1) end                    -- a script may only do so much in one moment of the game
        tick(dt)
        if not w.garage then return end
        w.street.tick(dt)
        w.garage:tick(dt, w.press == true)
        w.press = false
    end
    function w.menu()
        T.wait(1)
        return w.build(w.UI)
    end
    function w.build(ui)
        return Menu.build(w.core, ui, {}, { rentals = w.rentals, development = w.dev, incidents = w.life.incidents, looks = w.looks, letting = w.life.pages, garages = w.garage,
            waypoint = function(_, name) w.gps = name end })
    end
    -- The value shown on a line, or nil.
    function w.reads(...) local r = w.row(...) return r and r.value end
    function w.name(id) return w.core.index[id].name end
    -- A home of his, with a bed: it can be let.
    function w.home(id)
        w.buy(id)
        w.thing(id, "prop_am_bed_double_01a", 1, 3)
        w.run(1)
    end
    function w.drive(n, c)
        local s = w.park.spots[n]
        c = c or w.street.spawn(SEDAN, s.x, s.y + 7, FLOOR + 0.5, 0)
        w.street.get_in(c)
        w.street.drive(s.x, s.y, FLOOR + 0.5, 0)
        w.run(0.3)
        return c
    end
    function w.keep(n)
        local c = w.drive(n)
        w.press = true
        w.run(0.1)
        w.street.get_out()
        w.street.player.y = 480
        w.run(0.5)
        return c
    end
    function w.bay(n) return w.garage:bays(M.KEY)[n] end
    function w.moved_in(id)
        T.truthy(w.run(2400, 1, function() return w.rentals:rented(id) end), "a tenant moves in")
        T.truthy(w.run(3, 1, function() return w.life.tenants:get(id) ~= nil end), "he is known")
    end
    w.start()
    w.run(1)
    w.life.incidents.next_in = 1e9
    return w
end


-- Written by the version before this one (29 Dec 2026), as it was: home 1 is let, home 2 too ; places 1 and 3 are of home 1, 2 of home 2,
-- a car is kept on place 1.
M.OLD = {
    core = [==[VCL|1|14
P|remote.1|410000|0|0
P|remote.2|220000|0|0
D|remote.1|rent|2;let;7;4100;1084;0;0;0;0;0;0;116;0;80;100;0
D|remote.2|rent|2;let;7;2200;1200;0;0;0;0;0;0;0;0;80;100;0
G|fin|1;0;15000
G|inct|999999883
G|paid|2
L|B|remote.1|410000|0
L|B|remote.2|220000|0
L|E|remote.1|15000|0]==],
    HA = [==[VCLH1|3|255|1859215433
remote.1|cond|1000,1000,1000,1000,1000,1000
remote.1|hist|0o0*
remote.1|ten|1;50000;-7;4100;50;50;0;0;57;25;0;0;0;0;0;-;r;0;0;0
remote.2|cond|1000,1000,1000,1000,1000,1000
remote.2|hist|0o0*
remote.2|ten|1;50000;-7;2200;50;50;0;0;57;25;0;0;0;0;0;-;r;0;0;0]==],
    HB = [==[VCLH1|4|255|1859215433
remote.1|cond|1000,1000,1000,1000,1000,1000
remote.1|hist|0o0*
remote.1|ten|1;50000;-7;4100;50;50;0;0;57;25;0;0;0;0;0;-;r;0;0;0
remote.2|cond|1000,1000,1000,1000,1000,1000
remote.2|hist|0o0*
remote.2|ten|1;50000;-7;2200;50;50;0;0;57;25;0;0;0;0;0;-;r;0;0;0]==],
    garages = [==[VCLG2|1|5|1|0.0.0|320|2962129682
p|pk_test||remote.1:1.3;remote.2:2|
v|1|1|pk_test|1|i|BF0A70C52349C98F|R101|0|10.0.0.83|190.500.150|'BH8`)b^6;(JFgS(eapT(sDta),($7)GC-8-;4DD7SEed7SEhe7SEkf7SEng7SEqh7SEti7SEwj7SF%k7SF(l7SF+m7SF.n7SF1o7SF4p7SF7q7SF:r7SF=s7SF@t7SFCu7SFFv7SFIw7SFM#7SFP$7SFS%7SFV&7SFY'7SF\(7SF_)7SFb*7SFe+7SFh,7SFk->bFWh?M.RE@.VrrKwfAmj1fQ&]==],
}
function M.older(change)
    local w = M.world()
    for _, id in ipairs({ M.A, M.B }) do w.thing(id, "prop_am_bed_double_01a", 1, 3) end
    w.text, w.blocks = M.OLD.core, { HA = M.OLD.HA, HB = M.OLD.HB, [G.SAVE_NAMES[1]] = M.OLD.garages }
    if change then change(w) end
    w.start()
    w.run(3, 1)
    return w
end
-- What must be true whatever happened: a place is kept for a home only while it is let or up for rent, one place for one home, with the rent
-- that goes with it ; the car of the player is there once.
function M.sound(w, cars, what)
    local seen = {}
    for n, who in pairs(w.garage.d.garages[M.KEY] and w.garage.d.garages[M.KEY].let or {}) do
        T.truthy(w.rentals:status(who) ~= nil, what .. ": place " .. n .. " is kept for a home with no lease")
        T.truthy(not seen[who], what .. ": two places for one home")
        seen[who] = true
        for _, c in ipairs(w.garage:cars(M.KEY)) do T.truthy(c.spot ~= n, what .. ": a car on a place that is let") end
    end
    for _, id in ipairs({ M.A, M.B }) do
        local l = w.rentals:status(id)
        local bare = w.life.value:rent(id, true)
        if l and bare then T.equal(l.rent, seen[id] and bare + P.more(bare) or bare, what .. ": the rent of " .. id) end
    end
    T.equal(#w.garage:cars(M.KEY), cars, what .. ": cars")
end

return M
