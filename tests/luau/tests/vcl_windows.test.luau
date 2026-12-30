-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Windows, smooth faces and solid walls of a private room, looked at point by point from inside. The pieces are turned
-- and moved the way the game does it (yaw, then pitch, then roll).
local T = require("vise_test")
local Windows = require("vcl_windows")
local Shell = require("vcl_shell")
local Finish = require("vcl_finishes")

local FRAME = { x = 0, y = 0, z = 0, heading = 0 }
local K = Windows.SKIN
local SKINS = {}
for _, m in pairs(K.models) do SKINS[m] = true end
-- lo, hi of what is opaque or solid
local BOX = {
    [Windows.BLOCK.model] = { { -2.5, -2.5, 0 }, { 2.5, 2.5, 0.1 } },
    prefab_am_wall_partition_02a = { { -1.5, -0.106, 0 }, { 1.5, 0.106, 3.594 } },
    prefab_am_wall_partition_01b = { { -0.75, -0.106, 0 }, { 0.75, 0.106, 3.594 } },
}
for _, s in pairs(Finish.SLABS) do BOX[s.model] = { s.lo, s.hi } end
local SOLID = { [Windows.BLOCK.model] = true, prefab_am_wall_partition_02a = true, prefab_am_wall_partition_01b = true }

-- Every piece with its turn worked out once: world -> its own axes.
local function turned(list)
    local out = {}
    for _, it in ipairs(list) do
        local r, p, h = it.roll or 0, it.pitch or 0, it.heading
        out[#out + 1] = { it = it, cr = math.cos(r), sr = math.sin(r), cp = math.cos(p), sp = math.sin(p), ch = math.cos(h), sh = math.sin(h),
            skin = SKINS[it.model], box = BOX[it.model] }
    end
    return out
end
local function own(q, X, Y, Z, free)
    local x, y, z = X, Y, Z
    if not free then x, y, z = X - q.it.x, Y - q.it.y, Z - q.it.z end
    x, y = x * q.ch + y * q.sh, -x * q.sh + y * q.ch
    y, z = y * q.cp + z * q.sp, -y * q.sp + z * q.cp
    x, z = x * q.cr - z * q.sr, x * q.sr + z * q.cr
    return x, y, z
end
-- What a look from (x, y, z) along (dx, dy, dz) meets first, up to `far` metres: "skin", "back" (the wrong side of one),
-- "opaque" or nil; and how far. only: "solid" looks for what stops a person, drawn or not.
local function look(list, x, y, z, dx, dy, dz, far, only)
    local best, what = far, nil
    for _, q in ipairs(list) do
        local px, py, pz = own(q, x, y, z)
        local vx, vy, vz = own(q, dx, dy, dz, true)
        if q.skin and only ~= "solid" then
            if math.abs(vx) > 1e-9 then
                local t = -px / vx
                local a, b = py + vy * t, pz + vz * t
                if t >= -1e-6 and t < best and math.abs(a) <= K.half + 1e-4 and math.abs(b) <= K.tall + 1e-4
                    and not (a > K.y0 and a < K.y1 and b > K.z0 and b < K.z1) then
                    best, what = t, vx < 0 and "skin" or "back"
                end
            end
        elseif q.box and (only == "solid" and SOLID[q.it.model] or only ~= "solid" and not q.it.hidden) then
            local t0, t1, P, V = 0, best, { px, py, pz }, { vx, vy, vz }
            for k = 1, 3 do
                local lo, hi = q.box[1][k], q.box[2][k]
                if math.abs(V[k]) < 1e-9 then
                    if P[k] < lo - 1e-4 or P[k] > hi + 1e-4 then t0 = math.huge end
                else
                    local a, b = (lo - P[k]) / V[k], (hi - P[k]) / V[k]
                    if a > b then a, b = b, a end
                    t0, t1 = math.max(t0, a), math.min(t1, b)
                end
            end
            if t0 <= t1 and t0 < best then best, what = t0, "opaque" end
        end
    end
    return what, best
end

T.test("windows as text: read, written, refused", function()
    local text = "b-2.00wc;b2.60bn;l3.50g2n"
    T.equal(Windows.format(Windows.parse(text)), text)
    T.equal(#Windows.parse("x1.00wn;b1wn;b1.00zz;b1.00bc;b1.00g5n"), 0)
    T.equal(Windows.clean("nonsense"), nil)
    T.equal(Windows.clean(nil), nil)
    T.equal(Windows.clean("b0.00wn;junk"), "b0.00wn")
    T.equal(#Windows.parse(string.rep("b1.00wn;", 12)), 8)
    local room = { 10, 8 }
    local function why(o, others) return Windows.problem(Windows.parse(o)[1], Windows.parse(others or ""), room[1], room[2]) end
    T.equal(why("b0.00wn"), nil)
    T.equal(why("b4.00wn"), "end")
    T.equal(why("f1.50wn"), "door")
    T.equal(why("f2.00wn"), nil)
    T.equal(why("f-2.00wn"), nil)
    T.equal(why("b3.00wn", "b0.00wn"), "near")
    T.equal(why("b3.50wn", "b0.00wn"), nil)
    T.equal(why("b3.50g1n", "b0.50g1n"), nil)
    T.equal(why("b3.00g1n", "b0.50g1n"), "near")
    T.equal(why("b3.50g1n"), nil)
    T.equal(why("r7.50g1n"), "end")
    local good, bad = Windows.fit("b0.00wn;b1.00wn;l4.00bn", 10, 8)
    T.truthy(#good == 2 and bad == 1)
end)

T.test("a finish carries its windows, and the finishes of before read as before", function()
    local f = Finish.parse("white,oak,white,warm,b-2.00wc;l3.50g2n")
    T.equal(f.windows, "b-2.00wc;l3.50g2n")
    T.equal(Finish.text(f), "white,oak,white,warm,b-2.00wc;l3.50g2n")
    T.equal(Finish.parse("white,oak,white,warm").windows, nil)
    T.equal(Finish.text(Finish.parse("white,oak,white,warm")), "white,oak,white,warm")
    T.equal(Finish.parse("white,oak,white,warm;x"), nil)
    T.equal(Finish.clean({ windows = "b0.00wn" }).windows, "b0.00wn")
    T.equal(Finish.height({ windows = "b0.00wn" }, 3.15), 2.78)
end)

local CASES = {
    { 10, 8, "" }, { 3, 3, "" }, { 4.2, 3.7, "" }, { 11.5, 8.5, "" }, { 25, 6, "" },
    { 9.3, 7, "b-2.66wc;b2.00wv;l3.30bn" },
    { 10, 8, "b0.00wn" }, { 6, 5, "r2.50wn;l2.50wn;b-1.00wn" },
    { 12, 9, "b-3.50bn;b3.50bn;l4.50wr" }, { 10, 8, "b0.00g3n;l6.50g1n;r6.50g1n" },
    { 9, 8, "b0.00g3n" }, { 8, 7, "f-2.80wn;f2.80wn" }, { 6, 6, "b0.00bn" }, { 5, 4.7, "b0.00bn;r2.35bn" },
    { 12, 8, "b-4.80wn;b-1.00wn;b2.60wn" }, { 16, 8, "b-5.40bn;b0.00wn;b5.40bn" }, { 7, 7, "b2.40wn;r5.80wn" }, { 7, 7, "b-2.40wn;l5.80wn" },
}
for _, c in ipairs(CASES) do
    local w, d, text = c[1], c[2], c[3]
    T.test(string.format("%g x %g m, %s: every wall is whole, painted, solid; every opening is open", w, d, text == "" and "no window" or text), function()
        local list, room = Shell.plan(FRAME, w, d, { finish = { walls = "white", floor = "oak", ceiling = "white", light = "warm", windows = text } })
        T.wait(1)
        local good, bad = Windows.fit(text, w, d)
        T.equal(bad, 0)
        T.equal(room.windows, #good)
        local open, T_ = Windows.by_edge(good, w, d), turned(list)
        local E = { front = { -w / 2, 0, 1, 0, w }, right = { w / 2, 0, 0, 1, d }, back = { w / 2, d, -1, 0, w }, left = { -w / 2, d, 0, -1, d } }
        for name, e in pairs(E) do
            local len = e[5]
            for i = 0, 60 do
                if i % 4 == 0 then T.wait(1) end
                local s = 0.012 + (len - 0.024) * i / 60
                for _, up in ipairs({ 0.03, 0.5, 0.92, 1.5, 2.04, 2.5, 2.77 }) do
                    local hole, margin = nil, false
                    for _, o in ipairs(open[name]) do
                        local k = Windows.KINDS[o.kind]
                        if s > o.a - 0.05 and s < o.b + 0.05 and up > k.sill - 0.05 and up < (k.head or 9) + 0.05 then
                            if s > o.a + 0.03 and s < o.b - 0.03 and up > k.sill + 0.015 and up < (k.head or 9) - 0.015 then hole = o else margin = true end
                        end
                    end
                    -- from 0.3 m inside, straight at the wall
                    local x, y = e[1] + e[3] * s - e[4] * 0.3, e[2] + e[4] * s + e[3] * 0.3
                    local what, far = look(T_, x, y, up, e[4], -e[3], 0, 3)
                    local where = string.format("%s wall at %.2f, %.2f up", name, s, up)
                    if hole then
                        T.equal(what, nil, where .. " is open")
                    elseif not margin then
                        T.truthy(what == "skin" or what == "opaque" and far < 0.3, where .. " shows " .. tostring(what))
                        T.truthy(far > 0.29 and far < 0.325, where .. " is where the wall is: " .. far)
                    end
                    if up > 0.4 and up < 2.6 then
                        local s2, f2 = look(T_, x, y, up, e[4], -e[3], 0, 3, "solid")
                        T.truthy(s2 and f2 < 0.62, where .. " stops a person")
                    end
                end
            end
        end
        -- the ceiling, from below
        for i = 0, 40 do
            T.wait(1)
            for j = 0, 24 do
                local a, t = -w / 2 + 0.012 + (w - 0.024) * i / 40, 0.012 + (d - 0.024) * j / 24
                local what, far = look(T_, a, t, 2.4, 0, 0, 1, 1)
                T.truthy(what == "skin" and far > 0.379 and far < 0.4, string.format("ceiling at %.2f, %.2f: %s", a, t, tostring(what)))
                if #good > 0 then
                    local hit = look(T_, a, t, 4, 0, 0, -1, 1.21)
                    T.equal(hit, "opaque", "a roof over it")
                end
            end
        end
        T.truthy(#list <= Shell.MOST, "pieces: " .. #list)
        vise.log(string.format("PIECES %g x %g %s: %d", w, d, text, #list))
    end)
end

T.test("a corner window shows no wall standing outside", function()
    -- bays close to the same corner on two walls: what sticks out of a wall there would be seen through the other
    local w, d = 6, 6
    local list = Shell.plan(FRAME, w, d, { finish = { walls = "white", windows = "b0.60bn;r3.60bn" } })
    local L = turned(list)
    for i = 0, 20 do
        local what, far = look(L, 0, 3, 1.5, (3.2 + i * 0.1) / 5, 1, 0, 8)
        local x = (3.2 + i * 0.1) / 5 * (far or 0)
        if what then T.truthy(x < 3 + 1.3 and 3 + far < 6 + 1.3, "at most a metre or so of it") end
    end
end)

-- Seen in the game on 26 Dec 2026 through a glass wall: the ceiling went on outside, with holes in it.
T.test("a smooth ceiling is whole over the room and does not hang outside it", function()
    for _, c in ipairs({ { 11.5, 8.5 }, { 5, 5 }, { 8, 6.5 }, { 9.5, 13 }, { 16, 14 }, { 7, 10 } }) do
        local w, d = c[1], c[2]
        local list = Windows.ceiling(-w / 2, w / 2, d)
        local function on(p, a, t)
            local r = math.rad(p.yaw)
            local da, dt = a - p.a, t - p.t
            -- its own axes on the ceiling: z goes across, y deep, both turned by the yaw
            return da * math.cos(r) + dt * math.sin(r), -da * math.sin(r) + dt * math.cos(r)
        end
        for _, p in ipairs(list) do
            local deep = p.yaw % 180 == 0
            local ha, ht = deep and K.tall or K.half, deep and K.half or K.tall
            T.truthy(p.a - ha >= -w / 2 - 0.01 and p.a + ha <= w / 2 + 0.01, w .. "x" .. d .. ": across, at " .. p.a)
            T.truthy(p.t - ht >= -0.01 and p.t + ht <= d + 0.01, w .. "x" .. d .. ": deep, at " .. p.t)
        end
        for i = 0, 40 do
            T.wait(1)
            for j = 0, 30 do
                local a, t = -w / 2 + 0.02 + (w - 0.04) * i / 40, 0.02 + (d - 0.04) * j / 30
                local whole = false
                for _, p in ipairs(list) do
                    local z, y = on(p, a, t)
                    if math.abs(z) <= K.tall and math.abs(y) <= K.half and not (y > K.y0 and y < K.y1 and z > K.z0 and z < K.z1) then
                        whole = true
                        break
                    end
                end
                T.truthy(whole, string.format("%sx%s: a hole at %.2f, %.2f", w, d, a, t))
            end
        end
    end
end)
-- Seen in game on 30 Dec 2026: the curtain of the living room hung through the partition, into the bedroom behind it.
T.test("open curtains beside a partition move aside, or stay away", function()
    local W = require("vcl_windows")
    local function hung(windows, w, d, walls)
        local e = W.curtains(W.by_edge(W.fit(windows, w, d), w, d), w, d, walls)
        for _, name in ipairs({ "front", "right", "back", "left" }) do for _, o in ipairs(e[name]) do return o.hang or o.s, o.dress, o.s end end
    end
    local wall = function(x1, y1, x2, y2) return { x1 = x1, y1 = y1, x2 = x2, y2 = y2, openings = {} } end
    -- left wall, 9 m deep: measured from the back
    local s, dress = hung("l1.95wc", 12, 9, { wall(-6, 3.5, 6, 3.5) })
    T.truthy(dress == "c" and math.abs(s - (9 - 3.5 + 1.645 + 0.08)) < 1e-6, tostring(s))
    s = hung("r1.95wc", 12, 9, { wall(-6, 3.5, 6, 3.5) })
    T.truthy(math.abs(s - (3.5 - 1.725)) < 1e-6, tostring(s))
    s = hung("b2.00wc", 12, 9, { wall(0.4, 4, 0.4, 9) })
    T.truthy(math.abs(s - (6 - 0.4 - 1.725)) < 1e-6, tostring(s))
    s, dress = hung("l1.95wc", 12, 9, { wall(-6, 3, 6, 3) })
    T.equal(dress, "n", "no room for them")
    s, dress = hung("l3.00wc", 12, 9, { wall(-6, 1.6, 0, 1.6), wall(-6, 4.4, 0, 4.4) })
    T.equal(dress, "n", "a partition on both sides")
    for _, walls in ipairs({ {}, { wall(-6, 7, 6, 7) }, { wall(-3, 0, -3, 9) }, { wall(-5, 2.5, 0, 2.5) } }) do
        local at, how, was = hung("l1.95wc", 12, 9, walls)
        T.truthy(at == was and how == "c", "nothing in the way")
    end
end)

