-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The villa in a pretend world: it comes when he is near, whole, and goes without leaving anything ; nobody falls. No game.
local T = require("vise_test")
local Villa = require("vcl_villa")
local Plan = require("vcl_villa_plan")
local Claims = require("vcl_claims")

local FRAME = { x = 1000, y = 500, z = 3, heading = 0.4 }
-- A world where an object asked for comes `lag` ticks later. o: lag, never = { model = true }, ground(x, y), invalid.
local function world(o)
    local w = { list = {}, coming = {}, n = 0, made = 0, held = false, me = { 1000, 100, 4, 0 }, o = o or {}, log = {} }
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
        delete = function(e) w.list[e] = nil return true end,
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

T.test("far away nothing is built ; near, the whole villa ; far again, nothing is left", function()
    local w = world()
    local v = villa(w)
    run(w, v, 2)
    T.equal(w.made, 0)
    go(w, 0, -110, 1)
    T.truthy(run(w, v, 90, function() local _, whole = v:standing() return whole end), "the house stands")
    local house = w.count()
    T.truthy(house > 80 and house < 178, tostring(house))
    go(w, 0, -5, 1)
    T.truthy(run(w, v, 90, function() local _, whole = v:standing() return whole and w.count() > house end), "and its garden")
    -- the furniture upstairs stands when he is there ; all the lamps and the garden do, there is room for them
    local all, up = Plan.parts(ROWS[1].plan), 0
    for _, p in ipairs(all) do if p.storey == 1 then up = up + 1 end end
    T.truthy(up > 10)
    T.equal(w.count(), #all - up)
    go(w, 0, -400, 1)
    run(w, v, 3)
    T.equal(w.count(), 0)
    T.equal(v:standing(), nil)
end)

T.test("every piece is where the plan says, the garden on the real ground", function()
    local w = world({ ground = function(x) return FRAME.z + (x - FRAME.x) * 0.02 end })
    local v = villa(w)
    go(w, 0, -5, 1)
    run(w, v, 90, function() local _, whole = v:standing() return whole and #v.up.near == 0 end)
    local on, n = 0, 0
    for _, it in ipairs(v.up.objs) do
        local a = w.list[it.e]
        n = n + 1
        T.truthy(math.abs(a.x - it.x) + math.abs(a.y - it.y) + math.abs(a.z - it.z) < 1e-6, it.model)
        if it.model == "prop_am_bbq_05a" then on = it.z - FRAME.z end
    end
    T.truthy(n > 170, tostring(n))
    T.truthy(math.abs(on) > 0.02, "the barbecue follows the slope")
end)

T.test("he saved upstairs: held until there is a floor, then let go", function()
    local w = world({ lag = 3 })
    go(w, -5, 11, 5.3)
    local v = villa(w)
    run(w, v, 1)
    T.equal(w.held, true)
    T.truthy(run(w, v, 20, function() return not w.held end))
    local floor = false
    for _, it in ipairs(v.up.objs) do if it.kind == "floor" then floor = true end end
    T.truthy(floor)
end)

T.test("a floor that never comes does not hold him for ever", function()
    local w = world({ never = { prefab_sqr_concretewall_wall_04 = true } })
    go(w, -5, 11, 5.3)
    local v = villa(w)
    run(w, v, 1)
    T.equal(w.held, true)
    T.truthy(run(w, v, 20, function() return not w.held end))
end)

T.test("he drives away while it is built: what comes late goes too", function()
    local w = world({ lag = 15 })
    local v = villa(w)
    go(w, 0, -60, 1)
    run(w, v, 2)
    T.truthy(#w.coming > 0)
    go(w, 0, -400, 1)
    run(w, v, 12)
    T.equal(w.count(), 0)
    T.equal(#w.coming, 0)
end)

T.test("a piece the game took away comes back, one it refuses is given up", function()
    local w = world({ invalid = { mint_rug_02a = true }, never = { prop_am_bbq_05a = true } })
    local v = villa(w)
    go(w, 0, -5, 1)
    T.truthy(run(w, v, 120, function() local _, whole = v:standing() return whole and #v.up.near == 0 end))
    T.equal(v.up.lost, 2)               -- the rug of the ground floor and the barbecue
    local n = w.count()
    w.list[v.up.objs[40].e] = nil
    run(w, v, 30)
    T.equal(w.count(), n)
end)

T.test("the garage door goes down before him and comes back", function()
    local w = world()
    local v = villa(w)
    go(w, 5, -40, 1)
    run(w, v, 60, function() local _, whole = v:standing() return whole and #v.up.near == 0 end)
    local gate
    for _, it in ipairs(v.up.objs) do if it.kind == "gate" then gate = it end end
    go(w, 5, 3, 1)
    run(w, v, 3)
    T.truthy(math.abs(w.list[gate.e].z - gate.z + Villa.GATE.down) < 1e-6, "open")
    go(w, 5, -40, 1)
    run(w, v, 3)
    T.truthy(math.abs(w.list[gate.e].z - gate.z) < 1e-6, "shut")
end)

T.test("nothing is built while something else of ours stands ; the script ends: nothing stays", function()
    local w, may = world(), false
    local v = villa(w, { may = function() return may end })
    go(w, 0, -20, 1)
    run(w, v, 2)
    T.equal(w.made, 0)
    may = true
    run(w, v, 5)
    T.truthy(w.count() > 5)
    local kept
    v.o.late = { get = function() return kept end, set = function(l) kept = l end }
    v:release()
    T.equal(w.count(), 0)
    -- the next script takes away what this one had asked for
    local v2 = villa(w, { late = v.o.late, may = function() return false end })
    run(w, v2, 14)
    T.equal(w.count(), 0)
end)

T.test("three faults and it is taken away, for good", function()
    local w = world()
    local v = villa(w)
    go(w, 0, -20, 1)
    run(w, v, 3)
    w.props.valid = function() error("no") end
    v._work = function() error("broken") end
    for _ = 1, 4 do v:step(0.1) end
    T.equal(w.count(), 0)
    T.equal(v:step(0.1), false)
    T.equal(w.held, false)
end)

T.test("the two zones without grass hold the whole house and its drive, and little of the neighbors", function()
    for _, id in ipairs(Plan.presets()) do
        local p = Plan.get(id)
        local two = Villa.lawn(p)
        T.equal(#two, 2)
        local function bare(x, y)
            for _, q in ipairs(two) do if (x - q[1]) ^ 2 + (y - q[2]) ^ 2 <= q[3] ^ 2 + 1e-6 then return true end end
            return false
        end
        for i = -20, 20 do for j = 0, 40 do
            local x, y = i / 40 * p.w, j / 40 * p.d
            local corner = p.w / 2 - math.abs(x) + math.min(y, p.d - y) < 3.001
            T.truthy(corner or bare(x, y), id .. ": grass at " .. x .. " " .. y)
        end end
        vise.wait(0)
        for _, b in ipairs(p.slabs) do if b[1] == 0 then for _, x in ipairs({ b[2], b[4] }) do for _, y in ipairs({ b[3], b[5] }) do T.truthy(bare(x, y), id) end end end end
        for _, q in ipairs(two) do T.truthy(q[3] < p.w / 2 + 2.5, id .. " goes too far at its sides") end
    end
end)

T.test("the grass goes once for each plot and each game, also when the script is started again", function()
    local w, cuts, kept, born = world(), {}, nil, 5000
    w.travel.mow = function(x, y, z, r) cuts[#cuts + 1] = { x, y, z, r } return 14 + #cuts end
    local more = { late = { get = function() return kept end, set = function(l) kept = l end }, born = function() return born end }
    local v = villa(w, more)
    go(w, 0, -20, 1)
    run(w, v, 40, function() return #cuts > 0 end)
    T.equal(#cuts, 2)
    T.truthy(v:ready("villa.1"))                                -- not before the house stands
    T.near(cuts[1][3], FRAME.z, 0.01)
    T.equal(#kept, 1)                                           -- known from now on, however this script ends
    go(w, 0, -400, 1) run(w, v, 20) T.equal(v.up, nil)
    go(w, 0, -20, 1) run(w, v, 40, function() return v:ready("villa.1") end) run(w, v, 3)
    T.equal(#cuts, 2)
    v:release()
    born = 5001.2                                               -- the same game, measured again
    v = villa(w, more)
    run(w, v, 60, function() return v:ready("villa.1") end) run(w, v, 3)
    T.truthy(v:ready("villa.1"))
    T.equal(#cuts, 2)
    v:release()
    born = 9000                                                 -- the game was started again: its grass is back
    v = villa(w, more)
    run(w, v, 60, function() return #cuts > 2 end) run(w, v, 3)
    T.equal(#cuts, 4)
end)

T.test("a game that refuses to take the grass away: the same villa, said once", function()
    for _, how in ipairs({ function() error("no such native") end, function() return 0 end, function() return nil end }) do
        local w, asked = world(), 0
        w.travel.mow = function() asked = asked + 1 return how() end
        local v = villa(w, { born = function() error("no clock") end })
        go(w, 0, -20, 1)
        run(w, v, 40, function() return v:ready("villa.1") end) run(w, v, 5)
        T.truthy(v:ready("villa.1"))
        T.equal(asked, 1)
        local said = 0
        for _, l in ipairs(w.log) do if string.find(l, "VCL|VILLA|GRASS|", 1, true) then said = said + 1 T.truthy(string.find(l, "NOT TAKEN", 1, true)) end end
        T.equal(said, 1)
        T.equal(v.faults, nil)
        v:release()
        vise.wait(0)
    end
end)
