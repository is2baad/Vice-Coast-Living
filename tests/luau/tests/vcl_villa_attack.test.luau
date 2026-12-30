-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The villa under attack: he comes back while it goes, a script that stops, faults, a save made upstairs. Nobody falls, nothing is shut for
-- the rest of the evening, never too many objects at once. No game.
local T = require("vise_test")
local Villa = require("vcl_villa")
local Plan = require("vcl_villa_plan")
local Claims = require("vcl_claims")

local FRAME = { x = 1000, y = 500, z = 3, heading = 0.4 }
-- A world where an object asked for comes `lag` ticks later. o: lag, never = { model = true }, ground(x, y), invalid.
local function world(o)
    local w = { dying = {}, most = 0, list = {}, coming = {}, n = 0, made = 0, held = false, me = { 1000, 100, 4, 0 }, o = o or {}, log = {} }
    local function d(a, x, y, z) return math.sqrt((a.x - x) ^ 2 + (a.y - y) ^ 2 + (a.z - z) ^ 2) end
    w.props = {
        valid = function(m) return not (w.o.invalid and w.o.invalid[m]) and not (string.find(m, "pool_water", 1, true) and not w.o.water) end,
        request = function(m, x, y, z)
            w.made = w.made + 1
            if not (w.o.never and w.o.never[m]) then w.coming[#w.coming + 1] = { model = m, x = x, y = y, z = z, wait = w.o.lag or 1 } end
            return true
        end,
        same = function(m, x, y, z, r)
            local out = {}
            for e, a in pairs(w.list) do if a.model == m and d(a, x, y, z) <= r then out[#out + 1] = e end end
            table.sort(out)
            return out
        end,
        where = function(e) local a = w.list[e] return a.x, a.y, a.z end,
        exists = function(e) return w.list[e] ~= nil end,
        place = function(e, x, y, z) local a = w.list[e] a.x, a.y, a.z = x, y, z end,
        freeze = function() end, keep = function() end, tint = function() end, glow = function() end,
        solid = function(e, on) w.list[e].air = not on end,
        delete = function(e) if w.o.slow then if not w.dying[e] then w.dying[e] = w.o.slow end else w.list[e] = nil end return true end,
    }
    w.props.find = function(m, x, y, z, r)
        local best, near = nil, r
        for e, a in pairs(w.list) do if a.model == m then local q = d(a, x, y, z) if q <= near then best, near = e, q end end end
        return best
    end
    w.travel = { where = function() return w.me[1], w.me[2], w.me[3], w.me[4] end, hold = function(on) w.held = on end, well = function() return true end,
        ray = function(x, y) return x, y, (w.o.ground and w.o.ground(x, y) or FRAME.z) end }
    function w.count() local n = 0 for _ in pairs(w.list) do n = n + 1 end return n end
    function w.tick()
        for e, n in pairs(w.dying) do w.dying[e] = n - 1 if n <= 1 then w.list[e], w.dying[e] = nil, nil end end
        w.most = math.max(w.most, w.count() + #w.coming)
        for i = #w.coming, 1, -1 do
            local c = w.coming[i]
            c.wait = c.wait - 1
            if c.wait <= 0 then
                w.n = w.n + 1
                w.list[string.format("h%05d", w.n)] = { model = c.model, x = c.x, y = c.y, z = c.z }
                table.remove(w.coming, i)
            end
        end
    end
    return w
end
local ROWS = { { id = "villa.1", plan = Plan.get("suburban"), frame = FRAME } }
local function villa(w, more)
    local o = { props = w.props, travel = w.travel, plans = Plan, claims = Claims.new(), villas = function() return ROWS end, log = function(l) w.log[#w.log + 1] = l end }
    for k, v in pairs(more or {}) do o[k] = v end
    return Villa.new(o)
end
local function run(w, v, seconds, stop)
    for i = 1, seconds * 10 do
        w.tick()
        T.truthy(v:step(0.1), table.concat(w.log, "\n"))
        if stop and stop() then return true end
        if i % 2 == 0 then vise.wait(0) end
    end
    return false
end
local function go(w, across, deep, up)
    local c, s = math.cos(FRAME.heading), math.sin(FRAME.heading)
    w.me = { FRAME.x + across * c - deep * s, FRAME.y + across * s + deep * c, FRAME.z + up, 0 }
end

-- Is there something of ours under his feet?
local function floor(w)
    for e, a in pairs(w.list) do
        if not w.dying[e] and a.model == "prefab_sqr_concretewall_wall_04" and math.abs(a.x - w.me[1]) < 3.6 and math.abs(a.y - w.me[2]) < 3.6 and a.z < w.me[3] and a.z > w.me[3] - 8 then return true end
    end
    return false
end
local function standing(w, v) return function() return v:ready("villa.1") and v.up.told == true end end

for _, why in ipairs({ "makes room", "far", "another plan" }) do
    T.test("it goes (" .. why .. ") and waits for its cars: he comes back in and up, it stays under him", function()
        local w, may, empty = world(), true, false
        local rows = { { id = "villa.1", plan = ROWS[1].plan, frame = FRAME } }
        local v = villa(w, { may = function() return may end, settled = function() return empty end, villas = function() return rows end })
        go(w, 0, -20, 1)
        T.truthy(run(w, v, 60, standing(w, v)), "built")
        if why == "makes room" then may = false elseif why == "far" then go(w, 0, -250, 1) else rows[1].plan = Plan.get("coastal") end
        run(w, v, 1)
        T.equal(v.up.leaving, why)
        go(w, -5, 11, 5.3)
        may = true
        local always = true
        run(w, v, 8, function() always = always and floor(w) end)
        empty = true
        run(w, v, 12, function() always = always and floor(w) end)
        T.truthy(v.up ~= nil and always, "the floor under him: " .. table.concat(w.log, " ; ", math.max(1, #w.log - 3)))
        -- He leaves the plot: then it may go.
        may = false
        go(w, 0, -250, 1)
        run(w, v, 4)
        T.equal(w.count(), 0)
    end)
end

T.test("three faults while he is upstairs: the house stays under him, and goes when he is off its plot", function()
    local w = world()
    local v = villa(w)
    go(w, 0, -20, 1)
    T.truthy(run(w, v, 60, standing(w, v)), "built")
    go(w, -5, 11, 5.3)
    local work = v._work
    v._work = function() error("broken") end
    for _ = 1, 20 do w.tick() v:step(0.1) end
    T.truthy(floor(w), "the floor under him")
    T.equal(w.held, false)
    go(w, 0, -20, 1)
    for _ = 1, 20 do w.tick() v:step(0.1) end
    T.equal(w.count(), 0)
    v._work = work
end)

T.test("three faults while it is built: its last pieces are taken away too, and the others may build again", function()
    local w = world({ lag = 6 })
    local v = villa(w)
    go(w, 0, -20, 1)
    run(w, v, 2)
    T.truthy(#v.up.pend > 0)
    v._work = function() error("broken") end
    for i = 1, 300 do w.tick() v:step(0.1) if i % 4 == 0 then T.wait(1) end end
    T.equal(w.count(), 0)
    T.equal(v:gone(), true)
end)

T.test("a fault now and then in a long evening does not take the villa away", function()
    local w = world()
    local v = villa(w)
    go(w, 0, -20, 1)
    T.truthy(run(w, v, 60, standing(w, v)), "built")
    local work = v._work
    for _ = 1, 4 do
        v._work = function() v._work = work error("once") end
        w.tick() v:step(0.1)
        for i = 1, 90 do w.tick() v:step(1) if i % 6 == 0 then T.wait(1) end end
    end
    T.truthy(v.up ~= nil and not v.broken, "it stands")
end)

T.test("the script is started again beside it, and the game is slow to take things away: never the old one and the new one together", function()
    local w, kept = world({ slow = 20 }), nil
    local late = { get = function() return kept end, set = function(l) kept = l end }
    local v = villa(w, { late = late })
    go(w, 0, -20, 1)
    T.truthy(run(w, v, 60, standing(w, v)), "built")
    local whole = w.count()
    v:release()
    v = villa(w, { late = late })
    w.most = 0
    T.equal(v:gone(), false)
    T.truthy(run(w, v, 60, standing(w, v)), "built again")
    T.truthy(w.most <= whole + 8, "objects at once: " .. w.most .. ", the villa has " .. whole)
end)

T.test("he drives in while the walls come: none comes across his car", function()
    local w = world()
    w.travel.well = function() return false end
    local v = villa(w)
    go(w, 0, -120, 1)
    local place, close = w.props.request, 1e9
    local size = {}
    for _, m in pairs(require("vcl_villa_plan_data").MODELS) do size[m.model] = m end
    for _, it in ipairs(Plan.pieces(ROWS[1].plan, FRAME)) do size[it.model .. string.format("%.2f %.2f", it.x, it.y)] = it.heading end
    w.props.request = function(m, x, y, z)
        local q = size[m]
        local a, d = Villa.inside({ x = x, y = y, z = 0, heading = size[m .. string.format("%.2f %.2f", x, y)] or 0 }, w.me[1], w.me[2], 0)
        local far = q and math.max(q.lo[1] - a, a - q.hi[1], q.lo[2] - d, d - q.hi[2]) or 1e9
        if m ~= "prefab_sqr_concretewall_wall_04" and z < w.me[3] + 1.5 and z > w.me[3] - 2 then close = math.min(close, far) end
        return place(m, x, y, z)
    end
    run(w, v, 0.6)
    go(w, ROWS[1].plan.entry[1], 9, 1.25)
    run(w, v, 12)
    T.truthy(close >= 2.3 and close < 1e8, string.format("%.2f m from the middle of his car", close))
    go(w, 0, -20, 1)
    T.truthy(run(w, v, 40, standing(w, v)), "whole once he is out")
end)

-- An empty car left where a wall will stand, across it. o.cars tells the cars near a point.
local function left(w)
    local walls = {}
    for _, it in ipairs(Plan.pieces(ROWS[1].plan, FRAME)) do if it.kind == "wall" and it.z < FRAME.z + 1 then walls[#walls + 1] = it end end
    local it = walls[1]
    local car = { x = it.x, y = it.y, z = FRAME.z + 0.7, h = math.deg(it.heading) + 90 }
    local come = {}
    local place = w.props.request
    w.props.request = function(m, x, y, z)
        if m == it.model and math.abs(x - it.x) + math.abs(y - it.y) < 0.01 then come[#come + 1] = z end
        return place(m, x, y, z)
    end
    return car, come
end

T.test("an empty car left where a wall will stand: the wall waits, he is told, and it comes when the car is gone", function()
    local w, said = world(), {}
    local car, come = left(w)
    local cars = { car }
    local v = villa(w, { cars = function() return cars end, say = function(text) said[#said + 1] = text end })
    go(w, 0, -20, 1)
    T.equal(run(w, v, 40, standing(w, v)), false, "not whole with a car in a wall")
    T.equal(#come, 0, "nothing in the car")
    T.truthy(#v.up.queue < 12, "the rest of the house stands: " .. #v.up.queue .. " wait")
    T.equal(#said, 1, "told once")
    cars = {}
    T.truthy(run(w, v, 40, standing(w, v)), "whole once the car is gone")
    T.truthy(#come > 0)
end)

T.test("the cars that stand well, and a game that cannot tell them, keep nothing away", function()
    for _, cars in ipairs({ false, "bays" }) do
        local w, list = world(), nil
        if cars then
            list = {}
            for _, s in ipairs(Plan.spots(ROWS[1].plan, FRAME)) do list[#list + 1] = { x = s.x, y = s.y, z = s.z + 0.6, h = math.deg(s.h) } end
            T.truthy(#list > 0)
        end
        local v = villa(w, { cars = function() return list end })
        go(w, 0, -20, 1)
        T.truthy(run(w, v, 60, standing(w, v)), "whole: " .. tostring(cars))
    end
end)

T.test("the script stops while he is upstairs: he is put before the door, the next one holds nobody in the air", function()
    local w, kept = world({ slow = 20 }), nil
    local late = { get = function() return kept end, set = function(l) kept = l end }
    w.travel.move = function(x, y, z) w.me = { x, y, z, 0 } end
    local v = villa(w, { late = late })
    go(w, 0, -20, 1)
    T.truthy(run(w, v, 60, standing(w, v)), "built")
    go(w, -5, 11, 5.3)
    run(w, v, 1)
    v:release()
    T.truthy(w.me[3] < FRAME.z + 1.6, "on the ground: " .. w.me[3] - FRAME.z)
    v = villa(w, { late = late })
    T.truthy(run(w, v, 60, standing(w, v)), "built again")
    -- The same while he is held and the house has not begun.
    v:release()
    go(w, -5, 11, 5.3)
    v = villa(w, { may = function() return false end })
    run(w, v, 1)
    T.equal(w.held, true)
    v:release()
    T.truthy(not w.held and w.me[3] < FRAME.z + 1.6, "on the ground")
end)

T.test("saved upstairs, and the house has to wait (plans read, another level leaving): held from the first look, never for ever", function()
    for _, waits in ipairs({ 4, 1000 }) do
        local w, clock = world({ lag = 3 }), 0
        go(w, -5, 11, 5.3)
        local v = villa(w, { may = function() return clock > waits end })
        local fell = false
        run(w, v, 14, function() clock = clock + 0.1 if clock > 0.15 and not w.held and not floor(w) then fell = true end end)
        T.equal(fell, false)
        run(w, v, 20)
        T.equal(w.held, false)
    end
end)

T.test("another save, with another plan, while he is upstairs: the house stays, its things and its cars do not take their new places in it", function()
    local w, rows = world(), { { id = "villa.1", plan = ROWS[1].plan, frame = FRAME } }
    local v = villa(w, { villas = function() return rows end })
    go(w, 0, -20, 1)
    T.truthy(run(w, v, 60, standing(w, v)), "built")
    go(w, -5, 11, 5.3)
    rows[1].plan = Plan.get("coastal")
    T.equal(v:ready("villa.1"), false)
    run(w, v, 5)
    T.truthy(floor(w), "the floor under him")
    go(w, 0, -20, 1)
    T.truthy(run(w, v, 60, function() return v:ready("villa.1") and v.up.told == true end), "the new one")
    T.equal(v.up.plan, rows[1].plan)
end)

T.test("a tenant is not put in a villa that does not stand", function()
    local Life = require("vcl_life")
    local there = false
    local e = { entry = { x = 1, y = 2, z = 3 }, interior = { { x = 0, y = 0, hx = 5, hy = 5, heading = 0, zmin = 0, zmax = 4 } } }
    local life = setmetatable({ core = { index = { ["villa.1"] = e } }, o = { home = function() end, furnish = {}, standing = function() return there end } }, { __index = Life })
    T.equal(life:home_of("villa.1").ready, false)
    there = true
    T.equal(life:home_of("villa.1").ready, true)
end)

T.test("an address for the trial mode only: in a real game it is not for sale, not built, and no plan of the Studio reaches it", function()
    local Homes, Core, Link = require("vcl_villa_homes"), require("vcl_core"), require("vcl_villa_link")
    local list, rows = Homes.catalog({}, Plan, false)
    local core = Core.new({ catalog = list, store = { load = function() return 1, nil, nil end, save = function() return true end },
        bank = { balance = function() return 1e8 end, room = function() return 1e9 end, debit = function(n) return n end, credit = function(n) return n end } })
    for _ = 1, 20 do core:sync(0.1) end
    local hidden = 0
    for _, s in ipairs(Homes.SITES) do
        if not s.seen then
            hidden = hidden + 1
            local ok, why = core:buy(s.id)
            T.equal(ok, false)
            T.equal(why, "unknown")
            for _, r in ipairs(rows) do T.truthy(r.id ~= s.id) end
            local link = Link.new({ get = function() end, set = function() end, mode = "real", plan = Plan, list = function() return rows end, own = function() return true end })
            local plan, code = link:judge(s.id, Plan.encode(Plan.get(s.plan or "suburban")))
            T.equal(plan, nil)
            T.equal(code, "unknown")
        end
    end
    T.truthy(hidden > 0)
end)
