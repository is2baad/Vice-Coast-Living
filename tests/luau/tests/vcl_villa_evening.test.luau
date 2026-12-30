-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Random evenings at a villa: the real villa, its real garage, the real rules and payments, in one pretend street. He comes, parks, goes
-- upstairs, drives off while it is built, sells, loads a save ; the script and the game start again at any moment. His cars are all there, once
-- each, as he left them, and he always has a floor. No game.
local T = require("vise_test")
local Play = require("vcl_garage_game")
local Homes = require("vcl_villa_homes")
local Stage = require("vcl_stage")
local Villa = require("vcl_villa")
local Plan = require("vcl_villa_plan")
local Claims = require("vcl_claims")

local X, Y, Z = 215, 190, 9.95
local SITE = { id = "villa.test", plan = "coastal", name = "Test", district = "Test", description = "A villa.", price = 1000000, seen = true, x = X, y = Y, z = Z, heading = 0 }
local ORDER = { 1, 1, 1, 2, 3, 4, 4, 4, 4, 5, 5, 5, 5, 6, 6, 7, 8, 9 }       -- how often each thing he does (ops)
local FLOOR = "prefab_sqr_concretewall_wall_04"

local function evening(seed, steps)
    local function rnd(n) seed = (seed * 16807) % 2147483647 return seed % n + 1 end
    local list, rows = Homes.catalog({}, Plan, true, { SITE })
    local g = Play.game({ catalog = list, parkings = true, floor = Z })
    local objs, dying, next_e, clock, kept, held = {}, {}, 1, 0, nil, false
    local props = { valid = function(m) return not string.find(m, "pool_water", 1, true) end,
        request = function(m, x, y, z) objs[next_e] = { model = m, x = x, y = y, z = z, at = clock + 0.1 } next_e = next_e + 1 return true end,
        exists = function(e) return objs[e] ~= nil end, where = function(e) local a = objs[e] if a then return a.x, a.y, a.z end end,
        place = function(e, x, y, z) local a = objs[e] a.x, a.y, a.z = x, y, z end, freeze = function() end,
        delete = function(e) if objs[e] and not dying[e] then dying[e] = clock + 0.5 + (e % 10) / 5 end end }
    function props.same(m, x, y, z, r)
        local out = {}
        for e, a in pairs(objs) do if a.model == m and a.at <= clock and math.abs(a.x - x) <= r and math.abs(a.y - y) <= r and math.abs(a.z - z) <= r then out[#out + 1] = e end end
        table.sort(out)
        return out
    end
    function props.find(m, x, y, z, r) return props.same(m, x, y, z, r)[1] end
    local homes, garage_id, p
    local function me() return g.w.player end
    local travel = { where = function() return me().x, me().y, me().z, 0 end, move = function(x, y, z) me().x, me().y, me().z = x, y, z end, hold = function(on) held = on end,
        well = function() return me().car == nil end, ray = function(x, y) return x, y, Z end }
    local function build()
        local claims = Claims.new()
        local stage = Stage.new({ claims = claims })
        local own = table.clone(props)
        stage:watch(own)
        homes = Homes.new({ rows = rows, plans = Plan, stage = stage, seen = Villa.SEEN, claims = claims, props = own, travel = travel, runtime = Villa.new, where = travel.where, log = function(s) g.logs[#g.logs + 1] = s end,
            late = { get = function() return kept end, set = function(l) kept = l end }, settled = function(id) return not g.garage or g.garage:settled(id) == true end })
        g.parkings = homes:parkings(nil)
        p = g.parkings[1]
        garage_id = p.id
    end
    build()
    g.money = 9e8
    g.start()
    g.own(SITE.id)
    local up, cars, n = false, {}, 0                    -- up: he is upstairs ; cars: uid -> what it was when he kept it
    local function log() return "seed step " .. n .. ": " .. table.concat(g.logs, " ; ", math.max(1, #g.logs - 6)) end
    local function count(t) local k = 0 for _ in pairs(t) do k = k + 1 end return k end
    local function tick(seconds)
        for _ = 1, math.floor(seconds / 0.1 + 0.5) do
            vise.wait(0)
            clock = clock + 0.1
            for e, at in pairs(dying) do if at <= clock then objs[e], dying[e] = nil, nil end end
            g.w.tick(0.1)
            g.core:sync(0.1)
            g.pay:tick()
            T.truthy(homes:step(0.1), log())
            g.garage:tick(0.1, g.press == true)
            g.press = false
            if up and not held then
                local ok = false
                for e, a in pairs(objs) do if a.model == FLOOR and not dying[e] and math.abs(a.x - me().x) < 3.7 and math.abs(a.y - me().y) < 3.7 and a.z < me().z and a.z > me().z - 2 then ok = true end end
                T.truthy(ok, "he falls ; " .. log())
            end
            T.truthy(count(objs) <= 270, "objects " .. count(objs))
        end

        if g.garage.d then
            T.equal(#g.garage:cars(garage_id), count(cars), log())
            for _, c in ipairs(g.garage:cars(garage_id)) do
                T.truthy(cars[c.uid], "a car nobody kept")
                T.truthy(g.w.like(c.model, cars[c.uid]) <= 1, "twice in the street ; " .. log())
            end
        end
    end
    local function street() me().x, me().y, me().z, up = X, Y - 12, Z + 1, false end
    local function out() if me().car then g.w.get_out() end end
    local ops = {
        function() out() street() end,
        function() out() me().x, me().y, me().z, up = X, Y - 300, Z + 1, false end,
        function() out() me().x, me().y, me().z, up = X, Y - 160, Z + 1, false end,
        function()                                      -- upstairs, by the stairs: only in a house that stands
            if homes.villa:ready(SITE.id) and not me().car then
                local s
                for _, q in ipairs(rows[1].plan.slabs) do if q[1] == 1 and q[6] ~= "r" then s = s or q end end
                me().x, me().y, me().z, up = X + (s[2] + s[4]) / 2, Y + (s[3] + s[5]) / 2, Z + Plan.level(rows[1].plan, 1) + 1, true
            end
        end,
        function()                                      -- parks a new car
            if not homes.villa:ready(SITE.id) or count(cars) >= #p.spots or up then return end
            local free
            for _, s in ipairs(p.spots) do
                local used = false
                for _, c in ipairs(g.garage:cars(garage_id)) do if c.spot == s.n then used = true end end
                for _, c in pairs(g.w.cars) do if math.abs(c.x - s.x) + math.abs(c.y - s.y) < 2 then used = true end end
                if not used then free = free or s.n end
            end
            if not free then return end
            out()
            local c = g.w.spawn(Play.SEDAN, X, Y - 14, Z + 0.5, 0)
            c.plate = "N" .. n                  -- (a game started again counts its cars from one)
            g.w.get_in(c)
            g.w.drive(p.spots[free].x, p.spots[free].y, p.spots[free].z + 0.5, p.spots[free].h)
            g.run_tick(0.2)
            g.press = true
            local before = {}
            for _, k in ipairs(g.garage:cars(garage_id)) do before[k.uid] = true end
            for _ = 1, 5 do g.press_only(0.1) end
            for _, k in ipairs(g.garage:cars(garage_id)) do if not before[k.uid] then cars[k.uid] = c.plate:gsub("%s+$", "") end end
            g.w.get_out()
            me().y = Y - 12
            me().z = Z + 1
        end,
        function()                                      -- takes one and drives away, at once and far, or stops in the street
            for e, c in pairs(g.w.cars) do
                if g.garage:uid_of(e) and not me().car and not up and not c.frozen then
                    g.w.get_in(c)
                    g.w.drive(X + rnd(20), Y - 20 - rnd(300), Z + 0.5, 0)
                    return
                end
            end
        end,
        function()                                      -- the script again: beside the villa, upstairs, at the wheel
            homes:release()
            if up then T.truthy(me().z < Z + 1.7, "put on the ground") up = false end
            if g.garage.unload then g.garage:unload() end
            build()
            g.start(true)
        end,
        function()                                      -- the game again
            local x, y, z = me().x, me().y, me().z
            objs, dying = {}, {}
            homes:release()
            objs = {}
            build()
            g.start()
            me().x, me().y, me().z = x, y, z
            if up then held = false end
        end,
        function() T.equal(count(cars) > 0 and g.core:sell(SITE.id) or false, false, "sold with cars in it") end,
    }
    g.run_tick = tick
    g.press_only = function(s)
        clock = clock + s
        g.w.tick(s) g.core:sync(s) g.pay:tick() homes:step(s) g.garage:tick(s, g.press == true) g.press = false
    end
    street()
    tick(10)
    for k = 1, steps do
        n = k
        ops[ORDER[rnd(#ORDER)]]()
        tick(rnd(3) == 1 and 9 or rnd(30) / 10)
    end
    -- The end: he comes home, everything is there.
    out()
    street()
    tick(30)
    T.truthy(homes.villa:ready(SITE.id), "it stands ; " .. log())
    return count(cars), g
end
for seed = 1, 2 do
    T.test("evening " .. seed, function() evening(seed * 7919, 14) end)
end
