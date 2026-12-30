-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The drive, the paved squares and the path stones on the real ground: over every bump, never high over it, one plane for what touches. No game.
local T = require("vise_test")
local Villa = require("vcl_villa")
local Plan = require("vcl_villa_plan")
local Ground = require("vcl_villa_ground")
local Claims = require("vcl_claims")
local sin, cos, abs, rad = math.sin, math.cos, math.abs, math.rad

-- The top face of a piece of the world: its height over x, y (nil: not over it), by the turns the game makes.
local function top(it, x, y)
    local m = Plan.BOXES[it.model]
    local ch, sh, cp, sp, cr, sr = cos(it.heading), sin(it.heading), cos(it.pitch), sin(it.pitch), cos(it.roll), sin(it.roll)
    local function turn(a, b, c)
        local u, w = a * cr + c * sr, -a * sr + c * cr
        local v, z = b * cp - w * sp, b * sp + w * cp
        return u * ch - v * sh, u * sh + v * ch, z
    end
    local lo1, hi1, lo2, hi2, P, U, V, N
    if m.seen then
        lo1, hi1, lo2, hi2 = m.seen[1], m.seen[2], m.seen[3], m.seen[4]
        P, U, V, N = { turn(m.proud or m.hi[1], 0, 0) }, { turn(0, 1, 0) }, { turn(0, 0, 1) }, { turn(1, 0, 0) }
    else
        lo1, hi1, lo2, hi2 = m.lo[1], m.hi[1], m.lo[2], m.hi[2]
        P, U, V, N = { turn(0, 0, m.hi[3]) }, { turn(1, 0, 0) }, { turn(0, 1, 0) }, { turn(0, 0, 1) }
    end
    local dx, dy = x - it.x - P[1], y - it.y - P[2]
    local dz = -(N[1] * dx + N[2] * dy) / N[3]
    local a, b = dx * U[1] + dy * U[2] + dz * U[3], dx * V[1] + dy * V[2] + dz * V[3]
    if a < lo1 or a > hi1 or b < lo2 or b > hi2 then return nil end
    return it.z + P[3] + dz, N[3]
end
local function highest(list, x, y)
    local best
    for _, it in ipairs(list) do local z = top(it, x, y) if z and (not best or z > best) then best = z end end
    return best
end

-- A villa built in a world whose ground is ground(x, y), in the plan ; far: how he comes. Returns what lies on the ground, and the log.
local function built(plan, ground, frame, before)
    local list, n, log, me = {}, 0, {}, { 0, 0, 0 }
    local w = { rays = 0, most = 0, deaf = false }
    local c, s = cos(frame.heading), sin(frame.heading)
    local function go(a, d) me = { frame.x + a * c - d * s, frame.y + a * s + d * c, frame.z + 1 } end
    local function near(m, x, y, z, r, all)
        for e, a in pairs(list) do if a.model == m and (a.x - x) ^ 2 + (a.y - y) ^ 2 + (a.z - z) ^ 2 <= r * r then all[#all + 1] = e end end
        table.sort(all)
        return all
    end
    local props = {
        valid = function(m) return not string.find(m, "pool_water", 1, true) end,
        request = function(m, x, y, z) n = n + 1 list[string.format("h%05d", n)] = { model = m, x = x, y = y, z = z } return true end,
        find = function(m, x, y, z, r) return near(m, x, y, z, r, {})[1] end,
        same = function(m, x, y, z, r) return near(m, x, y, z, r, {}) end,
        where = function(e) local a = list[e] return a.x, a.y, a.z end,
        exists = function(e) return list[e] ~= nil end,
        place = function(e, x, y, z) local a = list[e] a.x, a.y, a.z = x, y, z end,
        freeze = function() end, keep = function() end, tint = function() end, glow = function() end, solid = function() end,
        delete = function(e) list[e] = nil return true end,
    }
    local travel = { where = function() return me[1], me[2], me[3], 0 end, hold = function() end, well = function() return true end,
        ray = function(x, y)
            w.rays = w.rays + 1
            if w.deaf then return nil end
            local dx, dy = x - frame.x, y - frame.y
            local z = ground(dx * c + dy * s, -dx * s + dy * c)
            if not z then return nil end
            return x, y, frame.z + z
        end }
    local rows = { { id = "villa.1", plan = plan, frame = frame } }
    local v = Villa.new({ props = props, travel = travel, plans = Plan, claims = Claims.new(), villas = function() return rows end, log = function(l) log[#log + 1] = l end })
    local function run(seconds, stop)
        for i = 1, seconds * 10 do
            w.rays = 0
            T.truthy(v:step(0.1), table.concat(log, "\n"))
            if w.rays > w.most then w.most = w.rays end
            if stop and stop() then return end
            if i % 2 == 0 then vise.wait(0) end
        end
    end
    if before then before(go, run, w, v) end
    go(plan.w / 2 + 3, 8)
    run(120, function() local _, whole = v:standing() return whole and #v.up.near == 0 end)
    T.truthy(v.up, "nothing stands: " .. table.concat(log, " / "))
    local out = {}
    for _, it in ipairs(v.up.objs) do if it.foot then out[#out + 1] = it end end
    -- a point of the plan in the world, and back to a height of the plan
    local function at(a, d) return frame.x + a * c - d * s, frame.y + a * s + d * c end
    return out, log, at, w, v
end
local FRAME = { x = 1000, y = 500, z = 3, heading = 0.4 }
local GROUNDS = {
    flat = function() return 0 end,
    slope = function(x, y) return 0.01 * x - 0.01 * y + 0.15 end,         -- (steeper than any plot of VCL)
    bumps = function(x, y) return 0.04 * sin(x * 1.3) * cos(y * 1.1) end,
    lawn = function(x, y) return 0.012 * x + 0.01 * y + 0.03 * sin(x * 0.9 + y * 0.4) end,
}

T.test("the drive of the three houses: from the floor of the garage to the ground, over it everywhere, its underside in it", function()
    for _, id in ipairs({ "suburban", "coastal", "mansion" }) do for name, ground in pairs(GROUNDS) do
        local plan = Plan.get(id)
        local list, log, at, w = built(plan, ground, FRAME)
        local say = id .. " " .. name
        T.equal(#list, #plan.garage.gates * 2, say)
        -- (63: what the furniture of these houses asked for at most in one tick before the drive did)
        T.truthy(w.most <= 63, say .. ": rays in a tick " .. w.most)
        local y0 = plan.garage.y - Plan.THICK / 2
        for _, a in ipairs(plan.garage.gates) do
            local gx, last = plan.garage.x + a.x, nil
            -- where the wheels go: from the street to the floor, no step over 3 cm for 10 cm
            for _, side in ipairs({ -0.9, 0, 0.9 }) do
                last = nil
                for i = 0, 98 do
                    local d = y0 - Ground.AHEAD + 0.05 + i * 0.1
                    if d < y0 - 0.02 then
                        local x, y = at(gx + side, d)
                        local z = highest(list, x, y)
                        T.truthy(z, say .. ": a hole at " .. d)
                        z = z - FRAME.z
                        T.truthy(z > ground(gx + side, d), string.format("%s: the ground comes through at %.2f %.2f", say, gx + side, d))
                        if last then T.truthy(abs(z - last) < 0.03, string.format("%s: a step of %.3f at %.2f", say, z - last, d)) end
                        last = z
                    end
                end
                T.truthy(abs(last - plan.raise) < 0.025, say .. ": the floor of the garage, " .. last)
            end
        end
        for _, it in ipairs(list) do
            local x, y = it.foot.x, it.foot.y
            local z, up = top(it, x, y)
            T.truthy(up > 0.99, say)
            if it.foot.hy > it.foot.hx then             -- a strip: no light under its edges, and none stands high over the ground
                for i = -1, 1 do for j = -4, 4 do
                    local a, b = i * (it.foot.hx - 0.05), j / 4 * (it.foot.hy - 0.05)
                    local c, s = cos(it.foot.heading), sin(it.foot.heading)
                    local px, py = x + a * c - b * s, y + a * s + b * c
                    local dx, dy = px - FRAME.x, py - FRAME.y
                    local g = FRAME.z + ground(dx * cos(FRAME.heading) + dy * sin(FRAME.heading), -dx * sin(FRAME.heading) + dy * cos(FRAME.heading))
                    local h = top(it, px, py) - g
                    T.truthy(h > 0 and h < 0.2, string.format("%s: %.3f over the ground", say, h))
                end end
            end
        end
        T.truthy(string.find(table.concat(log, "\n"), "VCL|VILLA|LIES|villa.1|drive|", 1, true), say)
    end end
end)

-- The suburban house with paved squares side by side, one turned, and path stones.
local function paved()
    local p = {}
    for k, v in pairs(Plan.get("suburban")) do p[k] = v end
    p.items = { unpack(p.items) }                       -- (the plan of the house itself stays as it is)
    local first = #p.items
    for i = 0, 2 do p.items[#p.items + 1] = { "paving", -6 + i * 3.979, 24, 0, -1 } end
    p.items[#p.items + 1] = { "paving", -8, 28, 30, -1 }
    for i = 0, 3 do p.items[#p.items + 1] = { "path", -9, 2 + i * 1.3, 15 * i, -1 } end
    return p, #p.items - first
end
T.test("paved squares that touch share one plane ; each lies between 3 and 12 cm over the ground's plane, its underside in the ground", function()
    for name, ground in pairs(GROUNDS) do
        local plan, more = paved()
        local list, _, at = built(plan, ground, FRAME)
        T.equal(#list, 2 + more, name)
        local squares = {}
        for _, it in ipairs(list) do if it.kind == "item" then
            local hx, hy, c, s = it.foot.hx - 0.05, it.foot.hy - 0.05, cos(it.foot.heading), sin(it.foot.heading)
            if it.model ~= "prop_am_concrete_slabs_01a" then squares[#squares + 1] = it end
            local worst, deep = 1, 1
            for i = -4, 4 do for j = -4, 4 do
                local a, b = i / 4 * hx, j / 4 * hy
                local x, y = it.foot.x + a * c - b * s, it.foot.y + a * s + b * c
                local z = top(it, x, y)
                T.truthy(z, name .. ": its size, " .. it.model)
                local dx, dy = x - FRAME.x, y - FRAME.y
                local g = FRAME.z + ground(dx * cos(FRAME.heading) + dy * sin(FRAME.heading), -dx * sin(FRAME.heading) + dy * cos(FRAME.heading))
                worst, deep = math.min(worst, z - g), math.min(deep, g - (z - 0.308))
            end end
            T.truthy(worst > 0.005, string.format("%s: %s, the ground at %.3f", name, it.model, worst))
            T.truthy(deep > 0.08, string.format("%s: %s, its underside at %.3f", name, it.model, deep))
        end end
        T.equal(#squares, 4)
        -- across the joints of the three in a row: no step
        for i = 0, 1 do for _, d in ipairs({ 22.2, 24, 25.8 }) do
            local e = -6 + i * 3.979 + 3.979 / 2
            local x1, y1 = at(e - 0.03, d)
            local x2, y2 = at(e + 0.03, d)
            local z1, z2 = highest(squares, x1, y1), highest(squares, x2, y2)
            T.truthy(z1 and z2 and abs(z1 - z2) < 0.01, name .. ": the joint")
        end end
    end
end)

T.test("a planter or a car on the ground is not the ground", function()
    local plan = Plan.get("suburban")
    local g = plan.garage.x + plan.garage.gates[1].x
    local list, _, at = built(plan, function(x, y) return x > g and x < g + 1.6 and y > 0 and y < 2.4 and 0.7 or 0 end, FRAME)
    local x, y = at(g, 1)
    local z = highest(list, x, y) - FRAME.z
    T.truthy(z > 0.02 and z < 0.09, tostring(z))
end)

T.test("the ground does not answer from afar: the drive waits until he is near, then lies on it", function()
    local plan = Plan.get("coastal")
    local ground = function() return -0.15 end
    local early
    local list, log = built(plan, ground, FRAME, function(go, run, w, v)
        w.deaf = true
        go(0, -110)
        run(60, function() local _, whole = v:standing() return whole end)
        early = 0
        for _, it in ipairs(v.up.objs) do if it.kind == "drive" then early = early + 1 end end
        w.deaf = false
    end)
    T.equal(early, 0)
    T.equal(#list, 2, table.concat(log, "\n"))
    for _, it in ipairs(list) do T.equal(it.kind, "drive") end
    local low = 9
    for _, it in ipairs(list) do local z = top(it, it.foot.x, it.foot.y) low = math.min(low, z - FRAME.z) end
    T.truthy(abs(low + 0.11) < 0.02, tostring(low))
end)

T.test("a ground that never answers: they lie as drawn, and the villa is whole", function()
    local plan, more = paved()
    local list, _, at = built(plan, function() return nil end, FRAME)
    T.equal(#list, 2 + more)
    for _, it in ipairs(list) do
        local z = top(it, it.foot.x, it.foot.y) - FRAME.z
        T.truthy(z > 0.02 and z < 0.16, it.model .. " " .. z)
    end
end)

T.test("no more pieces than before ; a plan saved with paved squares and path stones loads the same", function()
    for id, most in pairs({ suburban = 157, coastal = 208, mansion = 242 }) do T.truthy(Plan.count(Plan.parts(Plan.get(id))) <= most, id) end
    local plan = paved()
    local text = Plan.encode(plan)
    local back = Plan.decode(text)
    T.truthy(back, "decoded")
    T.equal(Plan.encode(back), text)
    T.equal(#Plan.parts(back), #Plan.parts(plan))
end)
