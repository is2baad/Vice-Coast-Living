-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- No hole round a door: every piece of a wall with a door, as boxes seen from the front, and what stays open between them.
-- The boxes are the models' own (public survey of the game's objects) ; turned as the game turns them (vcl_shell lays its
-- slabs the same way). Geometry only: how the pieces look together has to be seen in the game.
local T = require("vise_test")
local A = require("vcl_architect")
local D = require("vcl_inner_doors")
local Finish = require("vcl_finishes")

local BOX = {
    prefab_am_wall_partition_01 = { { -0.75, -0.106, 0 }, { 0.75, 0.106, 3.594 } }, prefab_am_wall_partition_02 = { { -1.5, -0.106, 0 }, { 1.5, 0.106, 3.594 } },
    mint_doorframe_1m1_01a = "frame", mint_doorframe_1m1_02a = "frame", mint_bk04_penthouse_doorframe_01a = "dark", mint_bk04_penthouse_doorframe_03a = "side",
    [Finish.SHEET.model] = { Finish.SHEET.lo, Finish.SHEET.hi },
}
for _, m in pairs(Finish.SLABS) do BOX[m.model] = { m.lo, m.hi } end
for _, p in ipairs(Finish.PARTITIONS) do for _, l in ipairs(p.leaves or {}) do if type(l.slab) == "table" then BOX[l.slab.model] = { l.slab.lo, l.slab.hi } end end end
for _, l in pairs(Finish.LINTELS) do BOX[l.slab.model] = { l.slab.lo, l.slab.hi } end
for _, t in ipairs(Finish.TRANSOMS) do BOX[t.model] = { { -t.w / 2, -0.05, 0 }, { t.w / 2, 0.05, t.h } } end
local P = Finish.PAINT
for _, m in pairs(P.models) do BOX[m] = "paint" end
-- The solid parts of a model that has a hole in it, in its own axes.
local PARTS = {
    frame = { { { -0.61, -0.033, 0 }, { -0.55, 0.033, 2.261 } }, { { 0.55, -0.033, 0 }, { 0.61, 0.033, 2.261 } }, { { -0.61, -0.033, 2.202 }, { 0.61, 0.033, 2.261 } } },
    dark = { { { -0.617, -0.208, 0 }, { -0.55, 0.042, 3.008 } }, { { 0.55, -0.208, 0 }, { 0.617, 0.042, 3.008 } }, { { -0.617, -0.208, 2.94 }, { 0.617, 0.042, 3.008 } } },
    side = { { { -0.871, -0.125, 0 }, { -0.289, 0.125, 3.008 } }, { { 0.811, -0.125, 0 }, { 0.871, 0.125, 3.008 } }, { { -0.871, -0.125, 2.94 }, { 0.871, 0.125, 3.008 } } },
    paint = { { { P.from, -P.half, P.low }, { P.plain, P.half, P.top } }, { { P.plain, -P.half, P.head }, { P.open, P.half, P.top } }, { { P.open, -P.half, P.low }, { P.over, P.half, P.top } } },
}
local function parts_of(model)
    local b = BOX[model] or BOX[model:sub(1, -2)]
    if not b then error("no box for " .. model) end
    return type(b) == "string" and PARTS[b] or { b }
end
-- A piece in the wall's frame -> { s0, s1, n0, n1, z0, z1 } for each of its parts: tipped (about its own x), rolled (about its
-- own y), then turned.
local function boxes(out, w, model, x, y, z, h, pitch, roll, what)
    local L = A.length(w)
    local a = math.atan2(w.y2 - w.y1, w.x2 - w.x1)
    local c, s = math.cos(h - a), math.sin(h - a)
    local cp, sp, cr, sr = math.cos(pitch or 0), math.sin(pitch or 0), math.cos(roll or 0), math.sin(roll or 0)
    local dx, dy = x - w.x1, y - w.y1
    local os, on = dx * math.cos(a) + dy * math.sin(a), -dx * math.sin(a) + dy * math.cos(a)
    for _, b in ipairs(parts_of(model)) do
        local r = { 1e9, -1e9, 1e9, -1e9, 1e9, -1e9, what = what, model = model }
        for i = 0, 7 do
            local px, py, pz = b[i % 2 + 1][1], b[math.floor(i / 2) % 2 + 1][2], b[math.floor(i / 4) + 1][3]
            px, pz = px * cr + pz * sr, -px * sr + pz * cr
            py, pz = py * cp - pz * sp, py * sp + pz * cp
            local v = { os + px * c - py * s, on + px * s + py * c, z - (w.z or 0) + pz }
            for k = 1, 3 do r[2 * k - 1], r[2 * k] = math.min(r[2 * k - 1], v[k]), math.max(r[2 * k], v[k]) end
        end
        out[#out + 1] = r
    end
    return L
end
local function scene(w, room, walls)
    local out = {}
    for _, p in ipairs(A.expand(w, room)) do if not p.hidden then boxes(out, w, p.model, p.x, p.y, p.z, math.rad(p.angle), nil, nil, "wall") end end
    local at, why = D.place(w, 1, room)
    if not at then return nil, why end
    BOX[at.m.model] = { { 0, -at.m.half, 0 }, { at.m.w, at.m.half, at.m.h } }
    boxes(out, w, at.m.model, at.x, at.y, at.z, at.h, nil, nil, "leaf")
    if at.frame then boxes(out, w, at.frame, at.cx, at.cy, at.floor, at.along, nil, nil, "frame") end
    for _, t in ipairs(D.trim(w, 1, room, at, walls)) do boxes(out, w, t.model, t.x, t.y, t.z, t.h, t.pitch, t.roll, "trim") end
    return out, at
end
-- The largest hole left between s0 and s1, from the floor to `top`, metres, and where.
local function hole(list, s0, s1, top)
    local ss, zs = { s0, s1 }, { D.LIFT, top }
    for _, b in ipairs(list) do
        for k = 1, 2 do
            if b[k] > s0 and b[k] < s1 then ss[#ss + 1] = b[k] end
            if b[4 + k] > D.LIFT and b[4 + k] < top then zs[#zs + 1] = b[4 + k] end
        end
    end
    table.sort(ss) table.sort(zs)
    local open = {}
    for i = 1, #ss - 1 do
        open[i] = {}
        for j = 1, #zs - 1 do
            local s, z = (ss[i] + ss[i + 1]) / 2, (zs[j] + zs[j + 1]) / 2
            local free = ss[i + 1] - ss[i] > 1e-7 and zs[j + 1] - zs[j] > 1e-7
            if free then for _, b in ipairs(list) do if s > b[1] and s < b[2] and z > b[5] and z < b[6] then free = false break end end end
            open[i][j] = free
        end
    end
    -- The widest square that fits in an open part: a slit is as wide as it is narrow.
    local worst, where = 0, ""
    for i = 1, #ss - 1 do
        local row, any = {}, true
        for j = 1, #zs - 1 do row[j] = true end
        for b = i, #ss - 1 do
            if not any then break end
            any = false
            local from = nil
            for j = 1, #zs do
                if j < #zs then row[j] = row[j] and (open[b][j] or ss[b + 1] - ss[b] <= 1e-7 or zs[j + 1] - zs[j] <= 1e-7) end
                if j < #zs and row[j] then
                    any, from = true, from or j
                elseif from then
                    local size = math.min(ss[b + 1] - ss[i], zs[j] - zs[from])
                    if size > worst then worst, where = size, string.format("%.3f x %.3f m at s=%.2f z=%.2f", ss[b + 1] - ss[i], zs[j] - zs[from], ss[i], zs[from]) end
                    from = nil
                end
            end
        end
    end
    return worst, where
end

local ROOM = { w = 8, d = 8 }
local WIDTHS = { 0.9, 0.92, 1.0, 1.1, 1.2, 1.22, 1.34, 1.7 }       -- of the ready-made plans, of the trial home, and between
local function wall(style, width, where)
    if where == "end" then return { x1 = -4, y1 = 3, x2 = 0, y2 = 3, z = -1, style = style, openings = { { at = 4 - width, width = width } } } end
    if where == "bath" then return { x1 = -1, y1 = 0, x2 = -1, y2 = 1.5 + width, z = -1, style = style, openings = { { at = 1.5, width = width } } } end
    return { x1 = -4, y1 = 3, x2 = 4, y2 = 3.0, z = -1, style = style, openings = { { at = 3.37, width = width } } }
end

local seen = {}
for _, style in ipairs({ "h", "i", "j", "k", "l", "m", "b" }) do
    T.test("no hole over 1 cm round any leaf in any opening: finish " .. style, function()
        T.wait(1)
        local n, worst, tilted, thin = 0, 0, 0, 1
        for _, where in ipairs({ "middle", "end", "bath" }) do
            for _, width in ipairs(WIDTHS) do
                for _, m in ipairs(D.MODELS) do
                    T.wait(1)
                    local w = wall(style, width, where)
                    if A.check(w) and not (style == "h" and where == "end") then
                        w.openings[1].door = { model = m.id, hinge = "left", swing = "in" }
                        local list, at = scene(w, ROOM)
                        if list and not at.slides then
                            local o = w.openings[1]
                            local top = style == "b" and (m.h > 2.9 and 2.94 or 3.15) or Finish.HEIGHT
                            -- past the ends of the wall there is another wall
                            local v, spot = hole(list, math.max(0, o.at - 0.4), math.min(A.length(w), o.at + o.width + 0.4), top)
                            n = n + 1
                            if v > worst then worst, seen[style] = v, spot end
                            T.truthy(v <= 0.01, string.format("%s %s %.2f %s: %s", style, m.id, width, where, spot))
                            for _, b in ipairs(list) do
                                if b.what == "trim" then
                                    T.truthy(b[6] <= (style == "b" and 3.6 or 2.951), "not through the roof: " .. b.model .. " " .. b[6])
                                    T.truthy(b[5] > D.LIFT + m.h or b[2] <= at.c - m.w / 2 + 1e-6 or b[1] >= at.c + m.w / 2 - 1e-6, "in the passage: " .. b.model)
                                    T.truthy(b[1] >= -D.OUTER - 0.01 and b[2] <= A.length(w) + D.OUTER + 0.051, "out of the wall: " .. b.model)
                                    -- Beside a piece of the wall it is behind both faces (glass: beside them), never in their plane.
                                    for _, q in ipairs(list) do
                                        if q ~= b and q.what ~= "leaf" and b[1] < q[2] - 0.001 and b[2] > q[1] + 0.001 and b[5] < q[6] - 0.001 and b[6] > q[5] + 0.001 then
                                            thin = math.min(thin, math.abs(b[3] - q[3]), math.abs(b[4] - q[4]))
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
        T.truthy(n >= 15, "doors measured: " .. n)
        T.truthy(thin >= 0.0004, "faces in one plane: " .. thin)
        vise.log(string.format("     %s: %d doors, largest hole %.1f mm (%s), nearest faces %.1f mm apart", style, n, worst * 1000, seen[style] or "-", thin * 1000))
    end)
end

T.test("before: the same measure finds the holes the owner saw", function()
    T.wait(1)
    -- his bathroom: black oak, 0.92 m, the narrow leaf in its middle and nothing else
    local w = wall("j", 0.92, "bath")
    local list = {}
    for _, p in ipairs(A.expand(w, ROOM)) do if not p.hidden then boxes(list, w, p.model, p.x, p.y, p.z, math.rad(p.angle), nil, nil, "wall") end end
    list[#list + 1] = { 1.96 - 0.4125, 1.96 + 0.4125, -0.027, 0.027, 0.012, 2.212 }
    local above = hole(list, 1.55, 2.37, Finish.HEIGHT)
    T.near(above, 0.568, 0.002)
    T.near(hole(list, 1.4, 1.6, 2.2), 0.0475, 0.006)
end)

T.test("an opening without a door is built as before, to the piece ; so is one whose door does not fit or is not known", function()
    T.wait(1)
    local function text(w) local t = {} for i, p in ipairs(A.expand(w, ROOM)) do t[i] = table.concat({ p.model, p.x, p.y, p.z, p.angle, tostring(p.hidden) }, " ") end return table.concat(t, "\n") end
    for _, style in ipairs({ "h", "i", "j", "k", "l", "m", "b" }) do
        for _, width in ipairs(WIDTHS) do
            T.wait(1)
            local w = wall(style, width)
            local bare = text(w)
            w.openings[1].door = { model = "?42" }
            T.equal(text(w), bare)
            if width < 1.05 then w.openings[1].door = { model = "wide" } T.equal(text(w), bare) end
        end
    end
end)

T.test("the sizes the architect knows are those of the leaves", function()
    for _, m in ipairs(D.MODELS) do
        local l = A.LEAVES[m.id]
        T.truthy(l ~= nil, m.id)
        T.equal(l.slides, m.slides)
        if not m.slides then T.equal(l.w, m.w) T.equal(l.framed or false, m.frame ~= nil) end
    end
end)

-- Where two partitions meet, the end of a painted one (16 cm thick) must not show beside a thin one: seen by the owner on
-- 28 December 2026, as a bright strip beside the bathroom door of the Starter Home.
local function stored(raw, key)
    local out = {}
    for part in (raw:match(key .. "=([^\n]*)") or ""):gmatch("[^;]+") do
        local f = {}
        for v in part:gmatch("[^,]+") do f[#f + 1] = tonumber(v) or v end
        out[#out + 1] = f
    end
    return out
end
-- The ends of painted walls that show inside the room, with a height: { "wall 1 at x=1.00: 7.1 cm", ... }.
local function bare_ends(walls, room)
    local base, all, found = { x1 = 0, y1 = 0, x2 = 1, y2 = 0, z = -1, openings = {} }, {}, {}
    local function add(k, wi, paint) for q = k + 1, #all do all[q].w, all[q].paint = wi, paint and all[q].model:find("new_wall", 1, true) ~= nil end end
    for wi, w in ipairs(walls) do
        for _, p in ipairs(A.expand(w, room)) do
            if not p.hidden then local k = #all boxes(all, base, p.model, p.x, p.y, p.z, math.rad(p.angle), nil, nil, "wall") add(k, wi, true) end
        end
        for oi, o in ipairs(w.openings) do
            local at = o.door and D.place(w, oi, room)
            if at then
                local k = #all
                BOX[at.m.model] = { { 0, -at.m.half, 0 }, { at.m.w, at.m.half, at.m.h } }
                boxes(all, base, at.m.model, at.x, at.y, at.z, at.h, nil, nil, "leaf")
                if at.frame then boxes(all, base, at.frame, at.cx, at.cy, at.floor, at.along, nil, nil, "frame") end
                for _, t in ipairs(D.trim(w, oi, room, at, walls)) do boxes(all, base, t.model, t.x, t.y, t.z, t.h, t.pitch, t.roll, "trim") end
                add(k, wi, false)
            end
        end
    end
    for wi, w in ipairs(walls) do
        local a = math.abs(w.x2 - w.x1) > math.abs(w.y2 - w.y1) and 1 or 3        -- which way the wall runs in a box
        local c = 4 - a
        local lo, hi, s0, s1 = 1e9, -1e9, 1e9, -1e9
        for _, b in ipairs(all) do
            if b.w == wi and b.paint and b[5] < 1 and b[6] > 1 then
                lo, hi, s0, s1 = math.min(lo, b[a]), math.max(hi, b[a + 1]), math.min(s0, b[c]), math.max(s1, b[c + 1])
            end
        end
        for _, e in ipairs(lo < hi and { { lo, lo - 0.004 }, { hi, hi + 0.004 } } or {}) do
            local inside = a == 1 and math.abs(e[1]) < room.w / 2 or a == 3 and e[1] > 0 and e[1] < room.d
            if inside then
                local bare = 0
                for i = 0, 32 do
                    local s, free = s0 + (s1 - s0) * i / 32, true
                    for _, b in ipairs(all) do
                        if b.w ~= wi and b[5] < 1 and b[6] > 1 and e[2] >= b[a] and e[2] <= b[a + 1] and s >= b[c] - 0.001 and s <= b[c + 1] + 0.001 then free = false break end
                    end
                    if free then bare = bare + (s1 - s0) / 32 end
                end
                if bare > 0.02 then found[#found + 1] = string.format("wall %d at %.2f: %.1f cm", wi, e[1], bare * 100) end
            end
        end
    end
    return found
end

T.test("no end of a painted partition shows in a home sold with its furniture", function()
    T.wait(1)
    local Listings, n = require("vcl_listings"), 0
    for _, h in ipairs(Listings.list()) do
        T.wait(1)
        local id = type(h) == "table" and h.id or h
        local info, raw, walls = Listings.get(id), require("vcl_listing_" .. id), {}
        for i, f in ipairs(stored(raw, "walls")) do
            walls[i] = { x1 = f[1], y1 = f[2], x2 = f[3], y2 = f[4], z = f[5], style = f[6], openings = {} }
            for k = 7, #f, 2 do walls[i].openings[#walls[i].openings + 1] = { at = f[k], width = f[k + 1] } end
        end
        for _, f in ipairs(stored(raw, "doors")) do walls[f[1]].openings[f[2]].door = { model = f[3], hinge = f[4], swing = f[5] } end
        T.equal(table.concat(bare_ends(walls, { w = info.w, d = info.d }), "; "), "", id)
        n = n + 1
    end
    T.equal(n, 12)
    -- The Starter Home as it was: the same measure finds the strip he saw.
    local was = { { x1 = 1, y1 = 3.1, x2 = 3, y2 = 3.1, z = -1, style = "h", openings = {} },
        { x1 = 1, y1 = 0, x2 = 1, y2 = 3.1, z = -1, style = "h", openings = { { at = 1.9, width = 1.2, door = { model = "bath", hinge = "left", swing = "in" } } } } }
    T.truthy(table.concat(bare_ends(was, { w = 6, d = 6 })):find("wall 1 at 1.00", 1, true), "the strip is found")
end)
