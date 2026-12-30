-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL villa price: what it costs to build a plan of vcl_villa_plan, counted in the GAME from what is in it. No plan, file or text of the
-- Studio says a price: a changed file changes a house, never its bill. VCL Studio shows the same figure (js/villa-rules.js, compared by
-- tests/studio/villa_vectors.py) and sets nothing.
-- Building is dear on purpose, as every home and every work of VCL. The land is the price of the plot (vcl_villa_homes).
-- Pure computation, no game call. Common subset of Luau and Lua 5.1.

local Price = {}
-- Dollars. floors, roofs, pool, terrace: a square metre ; walls, rails, fences, paint: a metre ; the others: one.
Price.RATES = {
    floor = 4600, storey = 0.15, terrace = 1300, roof = 1000, wall = 2200, rail = 1000, fence = 320, paint = 400, pool = 3700, basin = 65000,
    stairs = 65000, post = 6000, place = 110000, station = 40000, lamp = 1000, tree = 10000, thing = 4500,
    openings = { dw = 10000, dm = 10000, ww = 13000, sl = 18000, bay = 26000, glass = 6500, gate = 20000, gap = 1500 },      -- glass: a metre
}
Price.FEE = { share = 0.02, least = 25000 }     -- the builders come: at every change
Price.STEP = 5000                               -- a bill is a multiple of it

local function long(a, b, c, d) return math.sqrt((c - a) ^ 2 + (d - b) ^ 2) end
local function up(v) return math.ceil(v / Price.STEP - 1e-6) * Price.STEP end

-- Does something stand on this slab, or lead to it? The top of the stairs, a wall well inside its edges (the one of the house beside a porch
-- does not count), a thing of the plan. A roof that is used so is a floor, and is paid as one ; a floor that is used so must be reached
-- on foot (vcl_villa_plan). What stands on a floor laid over a roof stands on the floor.
Price.RUN, Price.EDGE = 6.28, 0.3               -- metres from the foot of the stairs to where one arrives (js/villa-plan.js, landing)
-- marks: those things as points, { level, x, y, how far inside the edges, under a floor } (once for a plan: it may have a hundred slabs).
function Price.marks(plan)
    local out = {}
    for _, t in ipairs(plan.stairs or {}) do
        local a = math.rad(t[4] or 0)
        out[#out + 1] = { t[1] + 1, t[2] - math.sin(a) * Price.RUN, t[3] + math.cos(a) * Price.RUN, 0 }
    end
    for _, w in ipairs(plan.walls or {}) do
        for i = 1, 3 do out[#out + 1] = { w[1], w[2] + (w[4] - w[2]) * i / 4, w[3] + (w[5] - w[3]) * i / 4, Price.EDGE } end
    end
    for _, it in ipairs(plan.items or {}) do if (it[5] or -1) >= 0 then out[#out + 1] = { it[5], it[2], it[3], 0 } end end
    for _, q in ipairs(out) do
        for _, s in ipairs(plan.slabs or {}) do
            if s[6] ~= "r" and s[1] == q[1] and q[2] > s[2] and q[2] < s[4] and q[3] > s[3] and q[3] < s[5] then q[5] = true break end
        end
    end
    return out
end
function Price.used(marks, s)
    for _, q in ipairs(marks) do
        local e = q[4]
        if q[1] == s[1] and q[2] > s[2] + e and q[2] < s[4] - e and q[3] > s[3] + e and q[3] < s[5] - e and not (q[5] and s[6] == "r") then return true end
    end
    return false
end

-- What the house and its garden are worth, new. models: Data.MODELS (a thing with a trunk is a tree, one that glows a lamp).
function Price.value(plan, models)
    local R, sum = Price.RATES, 0
    local x0, y0, x1, y1 = 1e9, 1e9, -1e9, -1e9
    for _, w in ipairs(plan.walls or {}) do
        if w[1] == 0 then
            x0, x1 = math.min(x0, w[2], w[4]), math.max(x1, w[2], w[4])
            y0, y1 = math.min(y0, w[3], w[5]), math.max(y1, w[3], w[5])
        end
        sum = sum + R.wall * long(w[2], w[3], w[4], w[5])
        for _, o in ipairs(w[6] or {}) do sum = sum + (R.openings[o[1]] or 0) * (o[1] == "glass" and (o[3] or 3) or 1) end
    end
    local marks = Price.marks(plan)
    for _, s in ipairs(plan.slabs or {}) do
        local area = math.max(0, s[4] - s[2]) * math.max(0, s[5] - s[3])
        local x, y = (s[2] + s[4]) / 2, (s[3] + s[5]) / 2
        if s[6] == "r" and not Price.used(marks, s) then sum = sum + R.roof * area
        elseif s[1] == 0 and not (x > x0 and x < x1 and y > y0 and y < y1) then sum = sum + R.terrace * area
        else sum = sum + R.floor * (1 + R.storey * math.max(0, s[1])) * area end
    end
    sum = sum + R.stairs * #(plan.stairs or {}) + R.post * #(plan.posts or {})
    for _, r in ipairs(plan.rails or {}) do sum = sum + R.rail * long(r[2], r[3], r[4], r[5]) end
    for _, f in ipairs(plan.fences or {}) do sum = sum + R.fence * long(f[2], f[3], f[4], f[5]) end
    for _, f in ipairs(plan.faces or {}) do if f[6] ~= "concrete" then sum = sum + R.paint * long(f[2], f[3], f[4], f[5]) end end
    if plan.pool then sum = sum + R.basin + R.pool * plan.pool.w * plan.pool.d end
    local g = plan.garage
    if g then
        sum = sum + R.place * #g.bays
        for _, k in ipairs({ "repair", "paint", "custom" }) do if g.kit and g.kit[k] then sum = sum + R.station end end
    end
    for _, it in ipairs(plan.items or {}) do
        local m = models[it[1]]
        if m then sum = sum + (m.base and R.tree or m.glow and R.lamp or R.thing) end
    end
    return up(sum)
end
-- The bill of the works that make this plan of a home whose building work was already paid up to `worth`. What is taken down is not paid
-- back, and what was paid once is not paid again: going back to an older plan costs the builders only.
function Price.works(value, worth)
    return up(math.max(Price.FEE.least, value * Price.FEE.share) + math.max(0, value - (worth or 0)))
end
return Price
