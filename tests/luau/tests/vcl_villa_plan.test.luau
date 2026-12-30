-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Villa plans: every floor reached on foot, no fall, nothing in a wall, budgets, the garage's contract, the text. No game.
local T = require("vise_test")
local Plan = require("vcl_villa_plan")
local Data = require("vcl_villa_plan_data")
local Parking = require("vcl_parking_plan")

local abs = math.abs
local FRAME = { x = 100, y = -200, z = 3, heading = 0.7 }
local function rest() vise.wait(0) end           -- the next tick: one may not take more than 120,000 steps
local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end
-- The whole check, a step per tick as in the game.
local function check(plan)
    rest()
    local c = Plan.checker(plan)
    while not (c:step() or c:step()) do rest() end
    rest()
    return c.ok, c.list, c
end
local function has(list, code, word)
    for _, l in ipairs(list) do if l.code == code and (not word or string.find(l.text, word, 1, true)) then return true end end
    return false
end
local function first(list) return list[1] and list[1].text or "nothing" end

T.test("the three villas have no fault and stay under the budget", function()
    T.equal(table.concat(Plan.presets(), ","), "suburban,coastal,mansion")
    for _, id in ipairs(Plan.presets()) do
        local ok, list, c = check(Plan.get(id))
        T.truthy(ok, id .. ": " .. first(list))
        T.truthy(c.count < 250, id .. " has " .. c.count .. " pieces")
    end
end)

T.test("their storeys, stairs and gardens are what is announced", function()
    local levels = { suburban = 2, coastal = 2, mansion = 3 }
    for id, n in pairs(levels) do
        local p, top = Plan.get(id), 0
        for _, s in ipairs(p.slabs) do if s[6] == "f" then top = math.max(top, s[1]) end end
        T.equal(top + 1, n, id)
        T.equal(#p.stairs, n - 1, id .. ": one flight for each storey")
        T.truthy(p.garage and #p.garage.bays >= 1, id .. " has its garage")
        T.equal(p.pool ~= nil, id ~= "suburban")
    end
end)

T.test("a step is between 17 and 20 centimetres high", function()
    local rise = Plan.H / Plan.STEP.risers
    T.truthy(rise >= 0.17 and rise <= 0.2, tostring(rise))
end)

T.test("without its stairs nobody gets upstairs", function()
    local p = copy(Plan.get("suburban"))
    p.stairs = {}
    local ok, list = check(p)
    T.truthy(not ok and has(list, "unreachable", "front bedroom"))
    T.truthy(not has(list, "unreachable", "living room"), "downstairs is still reached")
end)

T.test("without its guard one falls into the stairwell, or from the terrace", function()
    local p = copy(Plan.get("suburban"))
    p.rails = {}
    local ok, list = check(p)
    T.truthy(not ok and has(list, "fall"))
    p = copy(Plan.get("coastal"))
    table.remove(p.rails, 4)
    ok, list = check(p)
    T.truthy(not ok and has(list, "fall"), "the balcony")
end)

T.test("a thing in a wall, past the plot, or on a place is found", function()
    local p = copy(Plan.get("suburban"))
    p.items[#p.items + 1] = { "wardrobe", 2.19, 9, 0, 0 }
    p.items[#p.items + 1] = { "bench", 0, -4, 0, -1 }
    p.items[#p.items + 1] = { "table", p.garage.x + p.garage.bays[1].x, p.garage.y + 4, 0, 0 }
    local ok, list = check(p)
    T.truthy(not ok)
    T.truthy(has(list, "in_wall", "wardrobe") and has(list, "outside", "bench") and has(list, "bay_blocked"), first(list))
end)

T.test("a car on the way to its place is stopped by what stands on the drive", function()
    local p = copy(Plan.get("suburban"))
    p.items[#p.items + 1] = { "table", p.garage.x + p.garage.bays[1].x, 4, 0, -1 }
    local ok, list = check(p)
    T.truthy(not ok and has(list, "way_blocked"))
end)

T.test("the pool says it is not for swimming, and one steps out of it", function()
    T.equal(Plan.POOL_TEXT, "Ornamental pool: you cannot swim in it")
    T.truthy(Plan.POOL.up - Plan.POOL.floor <= Plan.BODY.step and Plan.POOL.up <= Plan.BODY.step)
    T.equal(Plan.facts(Plan.get("coastal"))[3], Plan.POOL_TEXT)
    T.equal(#Plan.facts(Plan.get("suburban")), 2)
end)

T.test("the water: the largest the place has, none past the basin, glass without any", function()
    local p = copy(Plan.get("coastal"))
    p.pool.w, p.pool.d = 13.22, 5.9         -- a long basin: the villa's own is smaller since 29 Dec 2026, to save objects
    T.equal(Plan.water(p, function() return true end)[1], "sb_49_pool_water_01")
    T.equal(Plan.water(p, function(m) return m == "sb_01b_pool_water_03" end)[1], "sb_01b_pool_water_03")
    T.equal(Plan.water(p, function() return false end), nil)
    T.equal(Plan.water(Plan.get("suburban"), function() return true end), nil)
    local small = copy(p)
    small.pool.w, small.pool.d = 6, 4.3
    local w = Plan.water(small, function() return true end)
    T.truthy(w and w[2] <= 6.05 and w[3] <= 4.35)
    local real, fake = Plan.pieces(p, FRAME, nil, Plan.water(p, function() return true end)), Plan.pieces(p, FRAME)
    local n = 0
    for _, q in ipairs(real) do if q.kind == "water" then n = n + 1 T.truthy(q.air, "it stops nobody") end end
    T.equal(n, 1)
    T.truthy(#real < #fake)
end)

T.test("the basin: no stone past its corners, and it stands on the highest ground", function()
    for _, id in ipairs({ "coastal", "mansion" }) do
        local p = Plan.get(id)
        local q = p.pool
        for _, b in ipairs(Plan.boxes(Plan.parts(p, { garden = true }))) do
            if b[7].kind == "pool" then
                T.truthy(b[1] > q.x - q.w / 2 - 0.2 and b[4] < q.x + q.w / 2 + 0.2, id .. " across")
                T.truthy(b[2] > q.y - q.d / 2 - 0.2 and b[5] < q.y + q.d / 2 + 0.2, id .. " deep")
            end
        end
        T.equal(#Plan.pool_points(p, FRAME), 20)
        local n = 0
        for _, it in ipairs(Plan.pieces(p, FRAME)) do if it.basin then n = n + 1 T.truthy(it.kind == "pool" or it.kind == "water") end end
        T.truthy(n > 8)
    end
    T.equal(Plan.basin(-0.1), 0)
    T.truthy(math.abs(Plan.basin(0.2) - 0.17) < 1e-9)
    T.equal(Plan.basin(5), 0.8)
    T.equal(#Plan.pool_points(Plan.get("suburban"), FRAME), 0)
end)

T.test("the garage follows the contract of the garages", function()
    for _, id in ipairs(Plan.presets()) do
        rest()
        local p = Plan.get(id)
        local g, f = Plan.garage(p, FRAME)
        T.equal(g.kind, "private")
        T.truthy(g.gate.w == 5.01 and g.drive.x and g.lift.yaw and g.kit)
        local a, b = Plan.spots(p, FRAME), Parking.spots(g, f)
        T.equal(#a, #b, id)
        for i, s in ipairs(a) do
            T.truthy(abs(s.x - b[i].x) < 1e-6 and abs(s.y - b[i].y) < 1e-6 and abs(s.z - b[i].z) < 1e-6 and s.n == b[i].n, id .. " place " .. i)
        end
    end
end)

T.test("pieces turn with the plot", function()
    local p = Plan.get("suburban")
    local a = Plan.pieces(p, { x = 0, y = 0, z = 0, heading = 0 })
    rest()
    local b = Plan.pieces(p, { x = 5, y = 6, z = 7, heading = math.pi / 2 })
    for i, q in ipairs(a) do
        T.truthy(abs(b[i].x - (5 - q.y)) < 1e-6 and abs(b[i].y - (6 + q.x)) < 1e-6 and abs(b[i].z - q.z - 7) < 1e-6)
    end
end)

T.test("every key of the villas has its model", function()
    for _, p in ipairs(Data.PRESETS) do
        for _, it in ipairs(p.items) do T.truthy(Data.MODELS[it[1]], p.id .. ": " .. it[1]) end
        for _, w in ipairs(p.walls) do for _, o in ipairs(w[6] or {}) do T.truthy(Data.KINDS[o[1]], o[1]) end end
        for _, f in ipairs(p.fences) do T.truthy(Data.FENCES[f[1]], f[1]) end
    end
    for k, m in pairs(Data.MODELS) do
        for _, n in ipairs(m.also or {}) do T.truthy(Data.MODELS[n], k .. " needs " .. n) end
        T.truthy(m.hi[1] >= m.lo[1] and m.hi[2] >= m.lo[2] and m.hi[3] > m.lo[3], k)
    end
end)

T.test("an unchanged villa is a short text, a changed one comes back the same", function()
    for _, id in ipairs(Plan.presets()) do
        rest()
        local p = Plan.get(id)
        local short = Plan.encode(p)
        T.truthy(#short < 80, id .. " " .. #short)
        T.equal(Plan.encode((Plan.decode(short))), short)
        rest()
        local own = copy(p)
        own.id, own.name = "custom", "My house"
        local long = Plan.encode(own)
        T.truthy(#long < Plan.LIMITS.text, id .. " " .. #long)
        rest()
        local back, why = Plan.decode(long)
        T.truthy(back, tostring(why))
        T.equal(Plan.encode(back), long)
        -- (a wall one centimetre longer or shorter may need one panel more or less, never a hole)
        T.truthy(abs(#Plan.parts(back) - #Plan.parts(p)) <= 2, id .. ": the same pieces")
        local ok, list = check(back)
        T.truthy(ok, id .. ": " .. first(list))
    end
end)

T.test("a text that is not ours is refused, never an error", function()
    local good = Plan.encode(Plan.get("coastal"))
    local function no(text, code) local p, why = Plan.decode(text) T.equal(p, nil) T.equal(why, code) end
    no(nil, "unreadable") no("", "unreadable") no("VV1|", "unreadable") no("VP1|x", "unreadable")
    no("VV2|coastal|x|1", "version") no(string.rep("a", 5000), "too_big") no(good .. "1", "unreadable")
    no((string.gsub(good, "Coastal", "Coastel")), "unreadable")
    no((string.gsub(good, "|", "\n", 1)), "unreadable")
    local own = copy(Plan.get("suburban"))
    own.id = "custom"
    rest()
    local long = Plan.encode(own)
    for i = 1, #long, 97 do
        if i % 5 == 0 then rest() end
        T.equal((Plan.decode(string.sub(long, 1, i))), nil)
    end
end)

-- Every end of every wall, at five heights. Where the line of another wall comes near, the end must be solid ; and what is left between
-- this end and the next piece must be nothing, or wide enough to be meant (0.6 m). A slit counts when it goes through the wall.
local function open_corners(plan)
    local out, solid = {}, {}
    rest()
    local parts = Plan.parts(plan)
    rest()
    for i, p in ipairs(parts) do
        if p.kind == "wall" or p.kind == "window" then for _, b in ipairs(Plan.boxes({ p })) do solid[#solid + 1] = b end end
        if i % 40 == 0 then rest() end
    end
    local function near(w, x, y)
        local len, dx, dy = Plan.line(w)
        local s = math.max(0, math.min(len, (x - w[2]) * dx + (y - w[3]) * dy))
        return math.sqrt((w[2] + dx * s - x) ^ 2 + (w[3] + dy * s - y) ^ 2)
    end
    for i, w in ipairs(plan.walls) do
        local len, dx, dy = Plan.line(w)
        for _, e in ipairs({ { 0, -1 }, { len, 1 } }) do
            local ex, ey = w[2] + dx * e[1], w[3] + dy * e[1]
            local meets, open = false, false
            for j, q in ipairs(plan.walls) do if j ~= i and q[1] == w[1] and near(q, ex, ey) < 0.35 then meets = true end end
            for _, o in ipairs(w[6] or {}) do                  -- a gate that goes up to the corner is not a hole
                local k = Data.KINDS[o[1]]
                if not k.model and abs(e[1] - o[2]) < (o[3] or k.w) / 2 + 0.02 then open = true end
            end
            local close = {}
            for _, b in ipairs(solid) do if b[1] < ex + 1.1 and b[4] > ex - 1.1 and b[2] < ey + 1.1 and b[5] > ey - 1.1 then close[#close + 1] = b end end
            local said
            for _, up in ipairs({ 0.1, 1, 2, 3, 3.8 }) do
                rest()
                local z = Plan.level(plan, w[1]) + up
                local here = {}
                for _, b in ipairs(close) do if z > b[3] and z < b[6] then here[#here + 1] = b end end
                local function full(x, y)
                    for _, b in ipairs(here) do if x > b[1] - 0.004 and x < b[4] + 0.004 and y > b[2] - 0.004 and y < b[5] + 0.004 then return true end end
                    return false
                end
                local free, slit, was = 0, 0, false
                for k = -20, 45 do                              -- 2 cm at a time, from 0.4 m inside to 0.9 m beyond
                    local x, y = ex + dx * e[2] * k / 50, ey + dy * e[2] * k / 50
                    if full(x, y) or full(x - dy * 0.12, y + dx * 0.12) or full(x + dy * 0.12, y - dx * 0.12) then
                        if was and free > 0 and free < 30 then slit = math.max(slit, free * 2) end
                        was, free = true, 0
                    else free = free + 1 end
                end
                if slit > 0 then said = said or string.format("a slit of about %d cm", slit)
                elseif meets and not open and not full(ex, ey) then said = said or "an open corner" end
            end
            if said then out[#out + 1] = string.format("%s, level %d, wall %d at %.2f %.2f: %s", plan.id, w[1], i, ex, ey, said) end
        end
    end
    return out
end

T.test("what is seen from one place only is counted once: the garden, or the fullest storey with its lamps ; trees and what is tall always stand", function()
    for _, id in ipairs(Plan.presets()) do
        rest()
        local plan, by, always = Plan.get(id), {}, 0
        for _, p in ipairs(Plan.parts(plan)) do
            if p.storey then
                by[p.storey] = (by[p.storey] or 0) + 1
                T.truthy(p.kind == "item" or p.kind == "lamp")
                local k = plan.items[p.item][5] or -1
                if p.kind == "lamp" then T.equal(p.storey, k < 0 and -1 or Plan.LAMPS + k)
                elseif p.storey == -1 then T.truthy(k < 0 or k == 0 and (p.y > 16 or p.y < 7.9), id .. ": " .. p.m.name) T.truthy(not p.m.base and p.m.hi[3] <= Plan.TALL)
                else T.equal(p.storey, k) end
            else
                always = always + 1
                T.truthy(p.kind ~= "lamp")
                if p.kind == "item" then T.truthy(p.m.base or p.m.hi[3] > Plan.TALL, id .. ": " .. p.m.name) end
            end
        end
        local most = by[-1] or 0
        for k = 0, #plan.stairs do T.truthy((by[k] or 0) >= 12, id .. ": storey " .. k .. " is furnished") most = math.max(most, by[k] + (by[Plan.LAMPS + k] or 0)) end
        T.equal(Plan.count(Plan.parts(plan)), always + most)
        rest()
        T.equal(Plan.count(Plan.pieces(plan, FRAME)), always + most, "the pieces know their storey too")
    end
end)

-- A mansion with a floor copied and furnished is about 4,500 bytes: read in one tick, by the game's own allowance of steps.
T.test("the longest text a villa may have is read and written in one tick", function()
    local p = Plan.decode(Plan.encode(Plan.get("mansion")))
    for k, v in pairs(p) do if type(v) == "table" then p[k] = table.clone(v) end end
    p.id = "custom"
    local text = Plan.encode(p)
    rest()
    while #text < Plan.LIMITS.text - 40 and #p.items < Plan.LIMITS.rows do
        for i = 1, 5 do p.items[#p.items + 1] = { "patio_chair", -10.25 + i, 25.75 + i, 90, -1, 0 } end
        rest()
        text = Plan.encode(p)
        rest()
    end
    T.truthy(#text > 4200 and #text <= Plan.LIMITS.text, #text)
    local back, why = Plan.decode(text)
    T.truthy(back, why)
    T.equal(#back.items, #p.items)
    rest()
    T.equal(Plan.encode(back), text)
end)

-- The hooks on a panel are 11 cm high: none may come through a floor.
T.test("no hook of a panel comes through the floor of a room", function()
    for _, id in ipairs(Plan.presets()) do
        rest()
        local plan = Plan.get(id)
        for _, p in ipairs(Plan.parts(plan, { house = true })) do
            if p.kind == "wall" and p.m.hi[3] > 4 and not p.pitch then
                local top = p.z + p.m.hi[3]
                for _, s in ipairs(plan.slabs) do
                    local z = Plan.level(plan, s[1])
                    if s[6] == "f" and top > z + 0.01 and top < z + 0.3 then
                        T.truthy(p.x < s[2] + 0.4 or p.x > s[4] - 0.4 or p.y < s[3] + 0.4 or p.y > s[5] - 0.4, string.format("%s: a hook on level %d at %.1f, %.1f", id, s[1], p.x, p.y))
                    end
                end
            end
        end
    end
end)

T.test("no daylight in a corner: every wall goes up to the next one", function()
    for _, id in ipairs(Plan.presets()) do
        local list = open_corners(Plan.get(id))
        T.equal(#list, 0, table.concat(list, " ; "))
    end
end)

T.test("a wall that stops short of its corner is found", function()
    -- as it was until 29 December 2026: the back wall of the garage stopped 31 cm before the wall of the house
    for id, x in pairs({ suburban = 2.504, coastal = 3.864 }) do
        local own = copy(Plan.get(id))
        own.walls[14][4] = x
        T.truthy(#open_corners(own) > 0, id)
    end
    local own = copy(Plan.get("mansion"))
    own.walls[4][5] = 15.7
    T.truthy(#open_corners(own) > 0, "mansion")
end)
