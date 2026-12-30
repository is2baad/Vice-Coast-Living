-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- What dresses a Private Workshop Bay once it is bought (vcl_workshop_corner), and the three stations: there, seen, few, and never in the way.
local T = require("vise_test")
local Data = require("vcl_parking_plan_data")
local Lobby = require("vcl_lobby")
local Plan = require("vcl_parking_plan")
local Shop = require("vcl_workshop")

local HERE = { x = 0, y = 0, z = 0, heading = 0 }
local ALL = { repair = true, paint = true, custom = true, workshop = true }
local WITH = { "luxury12", "industrial6", "triple3", "collector10" }      -- tower and penthouse, loft, villa ; one more of the Studio
local MODEL = {}
for _, m in pairs(Data.MODELS) do MODEL[m.model] = m end
local function pieces(plan, kit, bay) return Plan.pieces(plan, HERE, { cabin = false, kit = kit, bay = bay }) end
local function of(list, station) local out = {} for _, it in ipairs(list) do if it.station == station then out[#out + 1] = it end end return out end
local function check(plan)
    local c = Plan.checker(plan)
    while not c:step() do vise.wait(0) end
    return c
end
local function bay_of(plan) for _, b in ipairs(plan.bays) do if b.t == "workshop" then return b end end end

-- The box of a piece on the floor: middle, axes, halves, from and to in height.
local function solid(it)
    local m, c, s = MODEL[it.model], math.cos(it.heading), math.sin(it.heading)
    local mx, my = (m.lo[1] + m.hi[1]) / 2, (m.lo[2] + m.hi[2]) / 2
    return { x = it.x + c * mx - s * my, y = it.y + s * mx + c * my, c = c, s = s, a = (m.hi[1] - m.lo[1]) / 2, b = (m.hi[2] - m.lo[2]) / 2, z0 = it.z + m.lo[3], z1 = it.z + m.hi[3] }
end
-- A ray against those boxes and the walls of the plan.
local function rays(plan, list)
    local boxes = {}
    for _, it in ipairs(list) do if MODEL[it.model] and it.kind ~= "lamp" and not it.flat then boxes[#boxes + 1] = solid(it) end end
    -- (from t0 to t1 of the way: what a box, seen along one of its axes, leaves)
    local function cut(from, step, half, t0, t1)
        if math.abs(step) < 1e-9 then if math.abs(from) > half then return 1, 0 end return t0, t1 end
        local a, b = (-half - from) / step, (half - from) / step
        return math.max(t0, math.min(a, b)), math.min(t1, math.max(a, b))
    end
    return function(ax, ay, az, bx, by)
        if math.max(math.abs(ax), math.abs(bx)) > plan.w / 2 or math.min(ay, by) < 0 or math.max(ay, by) > plan.d then return bx, by, az end
        for _, q in ipairs(boxes) do
            if az > q.z0 and az < q.z1 then
                local dx, dy, ex, ey = ax - q.x, ay - q.y, bx - ax, by - ay
                local t0, t1 = cut(dx * q.c + dy * q.s, ex * q.c + ey * q.s, q.a, 0, 1)
                if t0 <= t1 then t0, t1 = cut(dy * q.c - dx * q.s, ey * q.c - ex * q.s, q.b, t0, t1) end
                if t0 <= t1 then return ax + ex * t0, ay + ey * t0, az end
            end
        end
        return nil
    end
end

T.test("bought: tools, tyres, compressor and jack, shelf, two brighter lamps, a mat ; not bought: nothing", function()
    for _, id in ipairs(WITH) do
        vise.wait(0)
        local plan = Plan.get(id)
        T.equal(#of(pieces(plan, { repair = true, paint = true, custom = true }), "workshop"), 0, id)
        local got, n = of(pieces(plan, { workshop = true }), "workshop"), {}
        for _, it in ipairs(got) do
            local key = Data.KEY[it.model]
            n[key] = (n[key] or 0) + 1
            T.truthy(not it.must, id .. ": a level is entered without it")
            T.equal(it.bay, bay_of(plan).n)
            T.truthy(it.kind == "lamp" or math.abs(it.x) <= plan.w / 2 and it.y >= 0 and it.y <= plan.d, id .. ": in the room")
        end
        for _, key in ipairs({ "chest", "vice", "pegboard", "tyres", "compressor", "jack", "shelf", "mat" }) do T.equal(n[key], 1, id .. ": " .. key) end
        T.equal(n.bar_light, 2, id)
        for _, it in ipairs(got) do
            if it.kind == "lamp" then T.truthy(it.glow[1] > Data.LOOKS[plan.look].glow[1] and it.glow[1] <= 480, id .. ": brighter than the level") end
        end
    end
end)

T.test("a level without a workshop bay is as before, whatever was bought", function()
    for _, id in ipairs({ "compact4", "modern8", "double2" }) do
        vise.wait(0)
        T.equal(#pieces(Plan.get(id), ALL), #pieces(Plan.get(id), { repair = true, paint = true, custom = true }), id)
    end
end)

T.test("few enough, for the level alone and beside a home", function()
    for _, id in ipairs(WITH) do
        vise.wait(0)
        local plan = Plan.get(id)
        local c = check(plan)
        T.truthy(c.ok and c.bare == nil, id .. ": passes with all of it")
        T.truthy(#Plan.pieces(plan, HERE, { kit = ALL }) <= Plan.most(#plan.bays, true), id)
        T.truthy(#Plan.pieces(plan, HERE, { kit = ALL }) < Lobby.STORE, id)
    end
    T.truthy(#Plan.pieces(Plan.get("industrial6"), HERE, { kit = ALL }) <= 120 and #Plan.pieces(Plan.get("triple3"), HERE, { kit = ALL, cabin = false, door = true }) <= 120)
end)

T.test("round every car of the level he works where he worked before", function()
    for _, id in ipairs(WITH) do
        vise.wait(0)
        local plan = Plan.get(id)
        local bare, full = rays(plan, pieces(plan, { })), rays(plan, pieces(plan, ALL))
        for _, size in ipairs({ { 1.9, 4.6, 1.4 }, { 2.05, 5.2, 1.7 }, { 2.1, 5.6, 1.9 } }) do
            for _, b in ipairs(plan.bays) do
                for _, turn in ipairs({ 0, math.pi }) do
                    local gp = { pos = function() return b.x, b.y, 0, math.rad(b.yaw) + turn end, size = function() return size[1], size[2], size[3] end }
                    for _, side in ipairs({ "front", "rear", "left", "right", "fl", "fr", "rl", "rr" }) do
                        local function at(ray) return Shop._place({ garage = { port = gp }, port = { ray = ray } }, 1, { side }) end
                        local before, after = at(bare), at(full)
                        T.truthy((before ~= nil) == (after ~= nil), id .. ", place " .. b.n .. ", " .. side .. ", " .. size[2] .. " m")
                    end
                end
                vise.wait(0)
            end
        end
    end
end)

T.test("nothing stands on a place, on the way of its doors, before the lift nor in the gate", function()
    for _, id in ipairs(WITH) do
        vise.wait(0)
        local plan = Plan.get(id)
        for _, it in ipairs(of(pieces(plan, ALL), "workshop")) do
            if it.kind ~= "lamp" and not it.flat then
                local q = solid(it)
                for _, k in ipairs({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 }, { 0, 0 } }) do
                    local x, y = q.x + q.c * q.a * k[1] - q.s * q.b * k[2], q.y + q.s * q.a * k[1] + q.c * q.b * k[2]
                    for _, b in ipairs(plan.bays) do
                        local h = math.rad(b.yaw)
                        local along, across = -(x - b.x) * math.sin(h) + (y - b.y) * math.cos(h), (x - b.x) * math.cos(h) + (y - b.y) * math.sin(h)
                        T.truthy(math.abs(across) > b.w / 2 + 0.2 or math.abs(along) > b.l / 2 + 0.2, id .. ": " .. it.model .. " and place " .. b.n)
                    end
                    for _, d in ipairs({ { plan.gate, (plan.gate.w or 5) / 2 }, { plan.lift, 0.7 } }) do
                        T.truthy(math.sqrt((x - d[1].x) ^ 2 + (y - d[1].y) ^ 2) > d[2], id .. ": " .. it.model .. " in a doorway")
                    end
                end
            end
        end
    end
end)

T.test("two pieces never stand in one another", function()
    for _, id in ipairs(WITH) do
        vise.wait(0)
        local list, boxes = pieces(Plan.get(id), ALL), {}
        for _, it in ipairs(list) do if it.kind == "kit" and not it.flat or it.kind == "decor" then boxes[#boxes + 1] = { it, solid(it) } end end
        for i, p in ipairs(boxes) do
            for j = i + 1, #boxes do
                local q, a, b = boxes[j], p[2], nil
                b = q[2]
                if p[1].station == "workshop" or q[1].station == "workshop" then
                    local ax, ay = math.abs(a.c) * a.a + math.abs(a.s) * a.b, math.abs(a.s) * a.a + math.abs(a.c) * a.b
                    local bx, by = math.abs(b.c) * b.a + math.abs(b.s) * b.b, math.abs(b.s) * b.a + math.abs(b.c) * b.b
                    local hit = math.abs(a.x - b.x) < ax + bx - 0.02 and math.abs(a.y - b.y) < ay + by - 0.02 and a.z0 < b.z1 - 0.02 and b.z0 < a.z1 - 0.02
                    T.truthy(not hit, id .. ": " .. p[1].model .. " and " .. q[1].model)
                end
            end
        end
    end
end)

T.test("a plan with no room for it is not refused: it is dressed as far as it can be", function()
    -- (the loft, its other walls full, then a level with too many objects)
    local plan = Plan.get("industrial6")
    local p = {}
    for k, v in pairs(plan) do p[k] = v end
    p.bare = "floor"
    local got = of(pieces(p, ALL), "workshop")
    T.equal(#got, 3, "two lamps and the mat")
    p.bare = "all"
    T.equal(#of(pieces(p, ALL), "workshop"), 0)
    p.bare, p.items = nil, {}
    for i = 1, 12 do p.items[i] = { "bollard", -7 + i * 0.4, 5.6, 0, 0 } end
    local c = check(p)
    T.truthy(c.bare == nil or c.bare == "all" or c.bare == "floor")
    if c.ok and c.bare then p.bare = c.bare T.truthy(#Plan.pieces(p, HERE, { kit = ALL }) <= Plan.most(#p.bays, true)) end
end)

T.test("two workshop bays: the corner is at his", function()
    local plan = Plan.get("workshop2")
    for n = 1, 2 do
        local got = of(pieces(plan, ALL, n), "workshop")
        T.truthy(#got >= 3, "place " .. n .. ": " .. #got)
        local x = 0
        for _, it in ipairs(got) do T.equal(it.bay, n) if it.flat then x = it.x end end
        T.truthy(math.abs(x - plan.bays[n].x) < 0.2, "the mat is under his car")
    end
end)

T.test("the stations: in every ready-made plan each one that is bought is seen, and only that one", function()
    for _, id in ipairs(Plan.presets()) do
        vise.wait(0)
        local plan = Plan.get(id)
        for _, what in ipairs({ "repair", "paint", "custom" }) do
            local got = of(pieces(plan, { [what] = true }), what)
            T.truthy(#got >= 2, id .. ": " .. what)
            for _, other in ipairs({ "repair", "paint", "custom" }) do if other ~= what then T.equal(#of(pieces(plan, { [what] = true }), other), 0, id) end end
        end
    end
end)

T.test("where he presses the key: at what stands there, and nowhere else", function()
    local Kit = require("vcl_workshop_kit")
    local plan = Plan.get("industrial6")
    local own = { workshop = true }
    local pk = { id = "pk", plan = plan, frame = { x = 100, y = 50, z = -4, heading = 0.5 } }
    local kit = Kit.new({ garage = { d = { garages = { pk = own } }, place = function() return { id = "pk", park = true, raw = {} } end, _shop = function() return 7 end }, props = {},
        ray = function() end, parking = function() return { list = { pk } } end, at = Plan.at, corners = Plan.corners })
    local function near(q) local x, y, z = Plan.at(plan, pk.frame, q) return kit:near(x, y, z + 1) end
    local n = 0
    for _, u in ipairs(Plan.corners(plan)[1].units) do
        if u.does then
            n = n + 1
            local found = false
            for _, k in ipairs(near(u)) do if k.what == u.does then found = true end end
            T.truthy(found, u.key .. " answers for " .. u.does)
        end
    end
    T.equal(n, 3)
    T.equal(#near(plan.kit.repair), 0, "a station he did not buy is an empty corner")
    own.repair = true
    T.equal(near(plan.kit.repair)[1].what, "repair")
end)

-- Seen in game on 30 Dec 2026: on a car with a long nose he tightened the nuts 0.6 m before its wheel.
T.test("he kneels at the wheel itself, where the game says it is ; else by the length of the car", function()
    local gp = { pos = function() return 10, 20, 0, math.pi / 2 end, size = function() return 2, 4.8, 1.2 end }      -- it looks to -x
    local function at(side, wheel) return Shop._place({ garage = { port = gp }, port = { wheel = wheel } }, 1, { side }).stand end
    local real = { fl = 1.06, fr = 1.06, rl = -1.62, rr = -1.62 }
    for side, along in pairs(real) do
        T.near(at(side, function(_, s) return real[s] end).x, 10 - along, 1e-6)
        T.near(at(side, function() return nil end).x, at(side, nil).x, 1e-6)
    end
    T.near(at("fl", nil).x, 10 - 0.62 * 2.4, 1e-6)
    T.near(at("left", function() error("asked for a side") end).x, 10 - 0.1 * 2.4, 1e-6)
end)
T.test("the bench of a level leaves its place to what he put there", function()
    local function benches(items)
        local plan = Plan.get("luxury12")
        plan.items, plan.bays[13] = items, nil              -- (a level with a workshop bay has no bench)
        local n, where = 0, nil
        for _, p in ipairs(pieces(plan, {})) do if p.model == Data.MODELS.bench.model then n = n + 1 where = p end end
        return n, where
    end
    local n, was = benches({})
    T.equal(n, 1)
    local _, now = benches({ { "locker", was.x, was.y, 0, 0 } })
    T.truthy(not now or math.abs(now.x - was.x) + math.abs(now.y - was.y) > 1, "it is elsewhere, or gone")
    vise.wait(0)
    T.equal(benches({ { "locker", 0, 9, 0, 0 } }), 1)
end)

-- Seen in game on 30 Dec 2026: the hand that rubs at the height of a wall went over the roof of a low car.
T.test("beside a low car he works on his knees, at its hood and beside the others as before", function()
    local function low(tall)
        local gp = { pos = function() return 0, 0, 0, 0 end, size = function() return 2, 4.6, tall end }
        return Shop._place({ garage = { port = gp }, port = {} }, 1, { "left" }).low
    end
    T.truthy(low(1.15) and not low(1.45) and not low(nil))
    for name in pairs(Shop.AT_LOW) do
        T.equal(Shop.work(name, "left", false), Shop.WORK[name])
        T.equal(Shop.work(name, "left", true), Shop.AT_LOW[name])
        T.equal(Shop.work(name, "front", true), Shop.AT_HOOD[name] or Shop.WORK[name])
        for _, k in ipairs(Shop.AT_LOW[name]) do T.equal(k.anim, "wipe_low") end
    end
    T.equal(Shop.work("wheel", "fl", true), Shop.WORK.wheel)
end)

return nil
