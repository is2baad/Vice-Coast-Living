-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_tv for where he is (a home, a door): in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local Tv = require("vcl_tv")
local floor, abs, sqrt, max, min = math.floor, math.abs, math.sqrt, math.max, math.min
local own = require("vcl_tv")._near
local known, along, spot, WHOLE, letter = own.known, own.along, own.spot, own.WHOLE, own.letter
local Page = {}

-- The glass of each model, in millimetres: left, right, bottom, top, then how far in front (-Y) its bottom and its top are.
-- "old": the bulging glass of the TV 07, whose own screens (le_screen_b_tv_07a_*) have their origin at that point: the
-- grid of their shape is the grid of the glass, point for point.
local GLASS = {
    ["01a"] = { -282, 282, 102, 418, -19, -19 }, ["01b"] = { -285, 280, -184, 133, -96, -96 },
    ["02a"] = { -376, 376, 93, 517, -16, -16 }, ["02b"] = { -376, 376, -720, -303, -104, -178 },
    ["02c"] = { -376, 376, -206, 218, -95, -95 }, ["02d"] = { -372, 382, -258, 159, -243, -317 },
    ["03a"] = { -484, 484, 103, 648, -25, -25 }, ["03b"] = { -484, 484, -274, 271, -101, -101 },
    ["04a"] = { -616, 616, 74, 765, -32, -32 }, ["04b"] = { -616, 616, -342, 349, -106, -106 },
    ["05a"] = { -1119, 1119, -634, 634, -162, -162 }, ["06a"] = { -277, 277, 121, 538, -249, -249 },
    ["06b"] = { -434, 434, 106, 599, -214, -214 }, ["07a"] = { -200, 92, 78, 318, -165, -165, old = { -54, -179, 195 } },
    ["08a"] = { -392, 392, -233, 204, -247, -324 }, ["08b"] = { -392, 392, -233, 204, -248, -325 },
    ["09a"] = { -379, 379, -722, -303, -110, -185 }, ["10a"] = { -852, 852, 92, 1051, -15, -15 },
    ["11a"] = { -1471, 1471, -826, 831, -165, -165 },
}
function Page.glass(model)
    if type(model) ~= "string" then return nil end
    if known[model] == nil then
        local r = GLASS[model:match("^prop_am_tv_(%d%d%l)$") or ""]
        if r then
            local k = {}
            for i = 1, 6 do k[i] = r[i] / 1000 end
            known[model] = { x1 = k[1], x2 = k[2], z1 = k[3], z2 = k[4], y1 = k[5], y2 = k[6],
                old = r.old and { r.old[1] / 1000, r.old[2] / 1000, r.old[3] / 1000 } or nil }
        else
            known[model] = false
        end
    end
    return known[model] or nil
end
-- The glass of a TV that stands somewhere (p: x, y, z, h): its middle c, its axes r (to the right of who looks at it), u
-- (up) and n (towards him), its width w and height t.
function Page.place(p, g)
    local cs, sn = math.cos(p.h), math.sin(p.h)
    local function world(x, y, z) return { p.x + x * cs - y * sn, p.y + x * sn + y * cs, p.z + z } end
    local function turn(x, y, z) return { x * cs - y * sn, x * sn + y * cs, z } end
    local dy, dz = g.y2 - g.y1, g.z2 - g.z1
    local t = sqrt(dy * dy + dz * dz)
    dy, dz = dy / t, dz / t
    local out = { c = world((g.x1 + g.x2) / 2, (g.y1 + g.y2) / 2, (g.z1 + g.z2) / 2), r = turn(1, 0, 0), u = turn(0, dy, dz),
        n = turn(0, -dz, dy), w = g.x2 - g.x1, t = t, h = p.h, pitch = math.atan2(dz, dy) }
    if g.old then out.old = world(g.old[1], g.old[2], g.old[3]) end
    return out
end
local function column(V, u)
    local a, b, c, d = V[1], V[2], V[3], V[4]
    local xt, yt, wt = a[1] + (b[1] - a[1]) * u, a[2] + (b[2] - a[2]) * u, a[3] + (b[3] - a[3]) * u
    local xb, yb, wb = c[1] + (d[1] - c[1]) * u, c[2] + (d[2] - c[2]) * u, c[3] + (d[3] - c[3]) * u
    return 0.5 * (xt / wt + xb / wb), yt, wt, yb, wb
end
-- height from his origin, half width, radius: head, shoulders, chest, hips, knees, feet
local SHAPE = { { 0.75, 0, 0.115 }, { 0.62, 0, 0.09 }, { 0.46, 0.14, 0.08 }, { 0.30, 0.10, 0.15 }, { 0.10, 0.08, 0.14 }, { -0.08, 0.08, 0.13 }, { -0.35, 0.09, 0.09 },
    { -0.60, 0.09, 0.08 }, { -0.88, 0.09, 0.08 } }
local balls, nballs = {}, 0         -- what his body covers on the screen: x, y, half width, half height, metres ahead
local glass_at = nil                -- the glass he may stand before: what is behind it hides nothing
local function ball(lens, x, y, z, radius, kx, ky)
    local c, n = glass_at.c, glass_at.n
    if (x - c[1]) * n[1] + (y - c[2]) * n[2] + (z - c[3]) * n[3] < 0 then return end
    local X, Y, W = lens({ x, y, z })
    if W < 0.25 then return end
    nballs = nballs + 1
    local b = balls[nballs]
    if not b then b = {} balls[nballs] = b end
    b[1], b[2], b[3], b[4], b[5] = X / W, Y / W, radius * kx / W, radius * ky / W, W
end
function Page._body(self, world, lens, x, y, aspect, fov)
    nballs, glass_at = 0, world
    if self.port.visible and not self.port.visible() then return end
    local ky = 0.5 / math.tan(fov / 2)
    local kx = ky / aspect
    local bones = self.port.bones and self.port.bones()
    if bones then
        for _, l in ipairs(Tv.LIMBS) do
            local a, b = bones[l[1]], bones[l[2]]
            if a and b then
                local up = l.up or 0
                local d = sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2)
                local n = max(1, min(4, math.ceil(d / 0.12)))
                for i = 0, d < 0.01 and 0 or n do
                    local k = i / n
                    ball(lens, a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k + up, l[3] + (l[4] - l[3]) * k, kx, ky)
                end
            end
        end
        return
    end
    local bx, by, bz = self.port.where()
    if not bx then return end
    -- Turned to who looks: its width across the view.
    local d = max(0.1, sqrt((x - bx) ^ 2 + (y - by) ^ 2))
    local sx, sy = -(y - by) / d, (x - bx) / d
    for _, q in ipairs(SHAPE) do
        ball(lens, bx + sx * q[2], by + sy * q[2], bz + q[1], q[3], kx, ky)
        if q[2] > 0 then ball(lens, bx - sx * q[2], by - sy * q[2], bz + q[1], q[3], kx, ky) end
    end
end
local rects, count = {}, 0
local function put(u1, v1, u2, v2, r, g, b)
    u1, v1, u2, v2 = max(0, u1), max(0, v1), min(1, u2), min(1, v2)
    if u2 <= u1 or v2 <= v1 then return end
    count = count + 1
    local q = rects[count]
    if not q then q = {} rects[count] = q end
    q[1], q[2], q[3], q[4], q[5], q[6], q[7] = u1, v1, u2, v2, r, g, b
end
-- The parts of the glass that nothing hides, as upright strips, themselves cut in rows when its sides lean: u1, u2 along it, v1, v2
-- down it, where the strip stands on the screen (xa, xb), its upper and lower ends (yt / wt, yb / wb), and the v of its row.
local strips, nstrips, edges = {}, 0, {}
local function strip(ua, ub, v1, v2, xa, xb, yt, wt, yb, wb, vm)
    if v2 - v1 < 0.004 or xb <= xa then return end
    nstrips = nstrips + 1
    local q = strips[nstrips]
    if not q then q = {} strips[nstrips] = q end
    q[1], q[2], q[3], q[4], q[5], q[6], q[7], q[8], q[9], q[10], q[11] = ua, ub, v1, v2, xa, xb, yt, wt, yb, wb, vm
end
-- Where u stands across the screen, at the height v of the glass.
local function across(V, u, v)
    if V.lean then return (spot(V, u, v)) end
    return (column(V, u))
end
-- What he covers of an upright line xm between the ys top and foot: y1, y2 (y2 < y1: nothing).
local function covers(xm, far)
    local y1, y2 = 1e9, -1e9
    for k = 1, nballs do
        local b = balls[k]
        local d = abs(xm - b[1])
        if d < b[3] and b[5] < far then
            local h = b[4] * sqrt(1 - (d / b[3]) ^ 2)
            y1, y2 = min(y1, b[2] - h), max(y2, b[2] + h)
        end
    end
    return y1, y2
end
-- n strips across the part that is on the screen, m rows down it.
function Page._strips(self, show, V, n, m)
    m = V.lean and m or 1
    local seen, all, cols, rows = show.seen, true, show.cols, Tv.SIGHT.rows
    local u0, u1, v0, v1 = V.u0, V.u1, V.v0, V.v1
    for i = 1, cols * rows do
        if not seen[i] then
            local c, r = (i - 1) % cols, floor((i - 1) / cols)
            if (c + 1) / cols > u0 and c / cols < u1 and (r + 1) / rows > v0 and r / rows < v1 then all = false end
        end
    end
    local far = V.lean and 1e9 or (V[1][3] + V[4][3]) / 2         -- (what is behind the glass is already left out)
    nstrips = 0
    local e, k = edges, 0
    local function edge(u) if u > u0 + 0.0005 and u < u1 - 0.0005 then k = k + 1 e[k] = u end end
    for i = 1, n - 1 do edge(u0 + (u1 - u0) * i / n) end
    if not all then for i = 1, cols - 1 do edge(i / cols) end end
    -- Finer where he stands before it.
    local lo, hi = 1e9, -1e9
    local xl, xr = min(across(V, u0, v0), across(V, u0, v1)), max(across(V, u1, v0), across(V, u1, v1))
    for i = 1, nballs do
        local b = balls[i]
        if b[5] < far and b[1] + b[3] > xl and b[1] - b[3] < xr then lo, hi = min(lo, b[1] - b[3]), max(hi, b[1] + b[3]) end
    end
    if hi > lo then
        lo, hi = max(lo, xl), min(hi, xr)
        for i = 0, Tv.BODY do
            local x = lo + (hi - lo) * i / Tv.BODY
            edge((along(V[1], V[2], x) + along(V[3], V[4], x)) / 2)
        end
    end
    for i = k + 1, #e do e[i] = nil end
    table.sort(e)
    e[k + 1] = u1
    local ua = u0
    for i = 1, k + 1 do
        local ub = e[i]
        if ub - ua > 0.002 or i == k + 1 then
            local um = (ua + ub) / 2
            local _, yt, wt, yb, wb = column(V, um)
            -- It ends on the inner line of its two sides, above and below: a step of black glass, never a tooth over the frame.
            local _, yta, wta, yba, wba = column(V, ua)
            local _, ytb, wtb, ybb, wbb = column(V, ub)
            local top, foot = max(yta / wta, ytb / wtb), min(yba / wba, ybb / wbb)
            local function down(y) return (yt - y * wt) / (y * (wb - wt) - (yb - yt)) end
            local first, last = max(v0, down(top)), min(v1, down(foot))
            local col = min(cols - 1, floor(um * cols))
            for row = 1, m do
                local ra, rb = v0 + (v1 - v0) * (row - 1) / m, v0 + (v1 - v0) * row / m
                local rm = (ra + rb) / 2
                local xa, xb = across(V, ua, rm), across(V, ub, rm)
                -- The same on its left and right sides.
                if V.lean and ua == u0 then xa = max(across(V, ua, ra), across(V, ua, rb)) end
                if V.lean and ub == u1 then xb = min(across(V, ub, ra), across(V, ub, rb)) end
                if xb > 0 and xa < 1 then
                    -- What he covers of this strip, from top to bottom.
                    local y1, y2 = 1e9, -1e9
                    if hi > lo then y1, y2 = covers(across(V, um, rm), far) end
                    local h1, h2 = 2, 2
                    if y2 > y1 then
                        h1 = y1 <= yt / wt and 0 or y1 >= yb / wb and 2 or down(y1)
                        h2 = y2 >= yb / wb and 1 or y2 <= yt / wt and 0 or down(y2)
                    end
                    local v = ra
                    while v < rb - 1e-6 do
                        local to, clear = rb, true
                        if not all then
                            local line = min(rows - 1, floor(v * rows + 1e-6))
                            clear = seen[line * cols + col + 1] == true
                            while line < rows - 1 and (seen[(line + 1) * cols + col + 1] == true) == clear do line = line + 1 end
                            to = line < rows - 1 and min(rb, (line + 1) / rows) or rb
                        end
                        if clear then
                            local a, b = max(v, first), min(to, last)
                            if h1 >= b or h2 <= a then
                                strip(ua, ub, a, b, xa, xb, yt, wt, yb, wb, rm)
                            else
                                strip(ua, ub, a, h1, xa, xb, yt, wt, yb, wb, rm)
                                strip(ua, ub, h2, b, xa, xb, yt, wt, yb, wb, rm)
                            end
                        end
                        v = to
                    end
                end
            end
            ua = ub
        end
    end
end
local function high(q, v) return (q[7] + (q[9] - q[7]) * v) / (q[8] + (q[10] - q[8]) * v) end
-- A part of the picture (u1, v1, u2, v2) laid on the strips: fn(x, y, w, h, u1, v1, u2, v2) for each, in parts of the screen.
local function lay(V, u1, v1, u2, v2, fn)
    local n = 0
    for i = 1, nstrips do
        local q = strips[i]
        local a, b, t, d = max(q[1], u1), min(q[2], u2), max(q[3], v1), min(q[4], v2)
        if b - a > 1e-6 and d - t > 1e-6 then
            local xa = a == q[1] and q[5] or max(q[5], across(V, a, q[11]))
            local xb = b == q[2] and q[6] or min(q[6], across(V, b, q[11]))
            local ya, yb = high(q, t), high(q, d)
            if yb > ya and xb > xa then
                n = n + 1
                if fn then fn(xa, ya, xb - xa, yb - ya, a, t, b, d) end
            end
        end
    end
    return n
end
-- The glass on the screen, cut in strips. Returns V, or nil when nothing of it is seen.
function Page._glass(self, show, most, x, y, z, pitch, yaw, aspect, fov, ox, oy, oz, opitch, oyaw)
    local world = show.world
    local lens = Tv.lens(x, y, z, pitch, yaw, aspect, fov)
    local V, aside = Tv.view(world, lens, x, y, z)
    if not V then
        -- Its parts are looked at all the same: the view may turn to it at the next moment.
        if aside then self:_parts(show, x, y, z, WHOLE) end
        return nil
    end
    self:_parts(show, x, y, z, V)
    local any = false
    for i = 1, show.cols * Tv.SIGHT.rows do if show.seen[i] then any = true end end
    if not any then return nil end
    self:_compare(show, ox, oy, oz, opitch, oyaw, aspect, fov)
    -- How many: small steps along the edges.
    local u0, u1, v0, v1 = V.u0, V.u1, V.v0, V.v1
    local xl, tl = spot(V, u0, v0)
    local xr, tr = spot(V, u1, v0)
    local xm, bl = spot(V, u0, v1)
    local xn, br = spot(V, u1, v1)
    if not V.lean then xl, xr = (column(V, 0)), (column(V, 1)) end
    if xr <= xl or xl > 1 and xm > 1 or xr < 0 and xn < 0 then return nil end
    self:_body(world, lens, x, y, aspect, fov)
    local rise, lean = max(abs(tr - tl), abs(br - bl)), V.lean and max(abs(xm - xl), abs(xn - xr)) * aspect or 0
    local n, m = Tv.cuts(rise * 1080, lean * 1080, most)
    self:_strips(show, V, n, m)
    -- Where he stands before it a strip is two pieces: fewer of them then, never more pieces than there may be.
    local limit = most
    while nstrips > limit and most > 1 do
        most = max(1, most - max(1, nstrips - limit))
        n, m = Tv.cuts(rise * 1080, lean * 1080, most)
        if n * m > 4 then self:_strips(show, V, n, m) else self:_strips(show, V, n, 1) most = 1 end
    end
    return V, rise / ((xr - xl) * aspect), n, m
end
-- box(x, y, w, h, r, g, b) in parts of the screen. Returns how many were drawn.
function Page._project(self, show, box, ...)
    local V, _, n, m = self:_glass(show, 12, ...)
    if not V then return 0 end
    count = 0
    show.row.paint(put, self.clock)
    while true do
        local total = 0
        for i = 1, count do
            local q = rects[i]
            total = total + lay(V, q[1], q[2], q[3], q[4])
        end
        if total <= Tv.PIECES * 2 or n * m <= 2 then break end
        if m > n then m = floor(m / 2) else n = max(1, floor(n / 2)) end
        self:_strips(show, V, n, m)
    end
    local drawn = 0
    for i = 1, count do
        if drawn >= Tv.PIECES * 2 then break end
        local q = rects[i]
        drawn = drawn + lay(V, q[1], q[2], q[3], q[4], function(x, y, w, h) box(x, y, w, h, q[5], q[6], q[7]) end)
    end
    return drawn
end
function Page._photo(self, show, D, ...)
    local row, t, port = show.row, self.clock, self.port
    local V, slope = self:_glass(show, Tv.STRIPS, ...)
    if not V then return 0 end
    self.drawn_at = self.clock
    local W, H, used, most = D.width(), D.height(), 0, Tv.SPRITES
    local paint = { 0, 0, 0, 1 }
    -- A rectangle of ours over it, when there is room for all of it.
    local function bar(u1, v1, u2, v2, r, g, b, a)
        if used + lay(V, u1, v1, u2, v2) > most then return false end
        paint[1], paint[2], paint[3], paint[4] = r, g, b, a
        used = used + lay(V, u1, v1, u2, v2, function(x, y, w, h) D.rect(x * W, y * H, w * W + 0.5, h * H, paint) end)
        return true
    end
    local k, f, fade, left = Tv.shot(row, t)
    local first, second = self:_name(row, k), nil
    if not first then return -1 end
    if left < Tv.AHEAD then second = self:_name(row, k + 1) end
    local ready, next_ready = self:_pictures(first, second)
    local lit = t - (show.lit or 0)
    if lit < Tv.WARM then
        -- It lights up: a white line, then the picture opens.
        bar(0, 0, 1, 1, 6, 6, 8, 1)
        local q = lit / Tv.WARM
        local half = q < 0.4 and 0.006 or 0.006 + 0.494 * ((q - 0.4) / 0.6) ^ 2
        local wide = min(0.5, 0.05 + q * 1.2)
        bar(0.5 - wide, 0.5 - half, 0.5 + wide, 0.5 + half, 255, 255, 255, q < 0.4 and 1 or 1 - 0.7 * q)
        return used
    end
    local glass = show.world.w / show.world.t
    local function picture(name, n, at, alpha)
        local u1, v1, u2, v2 = Tv.window(n, at, glass, row.a or 2)
        used = used + lay(V, 0, 0, 1, 1, function(x, y, w, h, a, b, c, d)
            port.sprite(name, x + w / 2, y + h / 2, w + 0.0003, h, u1 + (u2 - u1) * a, v1 + (v2 - v1) * b, u1 + (u2 - u1) * c, v1 + (v2 - v1) * d, alpha)
        end)
    end
    if ready then picture(first, k, f, 255) else bar(0, 0, 1, 1, 6, 6, 8, 1) end
    if fade > 0 and next_ready and second ~= first and used * 2 <= most - 14 then
        picture(second, k + 1, -left / (row.every or Tv.SHOT), floor(255 * fade))
    end
    -- The banner, or the name of the channel now and then ; the time of the game beside it.
    local wide = (across(V, V.u1, V.v0) - across(V, V.u0, V.v0)) / (V.u1 - V.u0) * W
    local since = t - (show.since or 0)
    local news = row.look == "news"
    if slope < Tv.FLAT and (news or since < 5 or t % 40 < 4) then
        local v1, v2 = news and 0.82 or 0.05, news and 0.94 or 0.16
        local title, clock = row.title, news and port.time and port.time() or nil
        local c = row.bar
        local slot = 0.034
        local u2 = news and 1 or 0.05 + slot * (#title + 1)
        local under = bar(news and 0 or 0.03, v1, u2, v2, c[1], c[2], c[3], 0.9)
        local function words(text, u)
            if not under or wide * slot < 7 then return end          -- too small to be read
            for i = 1, #text do
                local ch, at = text:sub(i, i), u + (i - 0.5) * slot
                if ch ~= " " and used < most then
                    for n = 1, nstrips do
                        local q = strips[n]
                        if at >= q[1] and at < q[2] and q[3] <= v1 and q[4] >= v2 then
                            local x, ya, yb = across(V, at, (v1 + v2) / 2), high(q, v1), high(q, v2)
                            letter.size = (yb - ya) * H * 0.78
                            D.text(ch, x * W, (ya + (yb - ya) * 0.24) * H, letter)
                            used = used + 1
                            break
                        end
                    end
                end
            end
        end
        words(title, news and 0.02 or 0.045)
        if clock then words(clock, 0.98 - slot * #clock) end
    end
    -- Light of the room on the glass: a veil that is stronger at the top, and a pale band that goes down it.
    bar(0, 0, 1, 0.16, 255, 255, 255, 0.05)
    local s = (t * 0.11) % 1.6 - 0.2
    bar(0, max(0, s), 1, min(1, s + 0.10), 255, 255, 255, 0.035)
    return used
end
-- One frame of the picture on the canvas, W by H: only the part of it that the glass shows. Returns how many things were drawn.
function Page._canvas(self, show, D, W, H)
    local row, t, port, c, used = show.row, self.clock, self.port, Tv.canvas(show.piece.model).crop, 0
    local du, dv = c.u2 - c.u1, c.v2 - c.v1
    self.drawn_at = self.clock
    local function bar(u1, v1, u2, v2, r, g, b, a)
        D.rect((c.u1 + u1 * du) * W, (c.v1 + v1 * dv) * H, (u2 - u1) * du * W, (v2 - v1) * dv * H, { r, g, b, a })
        used = used + 1
    end
    bar(-0.02, -0.02, 1.02, 1.02, 6, 6, 8, 1)
    local lit = t - (show.lit or 0)
    if lit < Tv.WARM then
        local q = lit / Tv.WARM
        local half, wide = q < 0.4 and 0.006 or 0.006 + 0.494 * ((q - 0.4) / 0.6) ^ 2, min(0.5, 0.05 + q * 1.2)
        bar(0.5 - wide, 0.5 - half, 0.5 + wide, 0.5 + half, 255, 255, 255, q < 0.4 and 1 or 1 - 0.7 * q)
        return used
    end
    if not row.pictures then
        count = 0
        row.paint(put, t)
        for i = 1, count do
            local q = rects[i]
            bar(q[1], q[2], q[3], q[4], q[5], q[6], q[7], 1)
        end
        return used
    end
    local k, f, fade, left = Tv.shot(row, t)
    local first, second = self:_name(row, k), nil
    if not first then
        show.row = self:_row(show, "glass")         -- the game has none of them: the next channel, or ours
        return used
    end
    if left < Tv.AHEAD then second = self:_name(row, k + 1) end
    local ready, next_ready = self:_pictures(first, second)
    local shape = du * W / (dv * H)
    local function picture(name, n, at, alpha)
        local u1, v1, u2, v2 = Tv.window(n, at, shape, row.a or 2)
        port.sprite(name, c.u1 + du / 2, c.v1 + dv / 2, du, dv, u1, v1, u2, v2, alpha)
        used = used + 1
    end
    if ready then picture(first, k, f, 255) end
    if fade > 0 and next_ready and second ~= first then picture(second, k + 1, -left / (row.every or Tv.SHOT), floor(255 * fade)) end
    -- The banner with the time of the game, or the name of the channel now and then.
    local news = row.look == "news"
    if news or t - (show.since or 0) < 5 or t % 40 < 4 then
        local v1, v2, b = news and 0.82 or 0.05, news and 0.94 or 0.17, row.bar
        local size = (v2 - v1) * dv * H * 0.72
        local function words(text, u, align)
            D.text(text, (c.u1 + u * du) * W, (c.v1 + (v1 + (v2 - v1) * 0.16) * dv) * H, { size = size, face = "bold", align = align, color = { 255, 255, 255, 1 } })
            used = used + 1
        end
        bar(news and 0 or 0.03, v1, news and 1 or 0.09 + 0.045 * #row.title, v2, b[1], b[2], b[3], 0.9)
        words(row.title, news and 0.03 or 0.055, "left")
        local clock = news and port.time and port.time() or nil
        if clock then words(clock, 0.97, "right") end
    end
    return used
end

return require("vcl_memory").page("vcl_tv_near", Page)
