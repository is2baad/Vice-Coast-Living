-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL's own phone on the screen: where the glass stands, how the app's drawing is placed on it, the phone's body.
local T = require("vise_test")
local Frame = require("vcl_phone_frame")

local function fake()
    local d = { calls = {}, clips = {}, alpha = 1 }
    d.rect = function(x, y, w, h, c) table.insert(d.calls, { "rect", x, y, w, h, c }) end
    d.round_rect = function(x, y, w, h, r, c) table.insert(d.calls, { "round", x, y, w, h, r, c }) end
    d.shape = function(name, x, y, w, h, c, heading) table.insert(d.calls, { "shape", x, y, w, h, name, heading }) end
    d.text = function(text, x, y, o) table.insert(d.calls, { "text", x, y, text, o }) return 1, 2 end
    d.set_alpha = function(a) d.alpha = a end
    d.clip = function(r) table.insert(d.clips, r or "none") end
    d.measure = function(text, size) return #text * (size or 10) end
    return d
end

local function near(a, b) return math.abs(a - b) < 0.01 end

T.test("the glass keeps the proportions of the game's phone, stands on the right and inside the screen", function()
    local x, y, w, h = Frame.place(1920, 1080)
    T.truthy(near(h, 1080 * Frame.HEIGHT))
    T.truthy(near(w / h, 690 / 1206))
    T.truthy(x > 1920 / 2)                              -- right half: the character stays in view
    T.truthy(x + w < 1920 and y > 0 and y + h < 1080)
    T.truthy(near(y, (1080 - h) / 2))
    -- a narrower screen: still inside
    local x2, _, w2 = Frame.place(1440, 1080)
    T.truthy(x2 > 0 and x2 + w2 < 1440)
    -- the app is laid out for the very canvas of the phone in hand
    local cw, ch = Frame.canvas(1080)
    T.truthy(near(cw, 1080 * 690 / 1206))
    T.equal(ch, 1080)
end)

T.test("what the app draws lands on the glass: moved, scaled, and its texts shrunk the same way", function()
    local d = fake()
    local F = Frame.new(d)
    F.set(1920, 1080)
    local gx, gy, gw, gh = Frame.place(1920, 1080)
    local cw, ch = Frame.canvas(1080)
    F.draw.rect(0, 0, cw, ch, "c")                      -- the whole canvas is the whole glass
    local r = d.calls[1]
    T.truthy(near(r[2], gx) and near(r[3], gy) and near(r[4], gw) and near(r[5], gh))
    F.draw.round_rect(cw / 2, ch / 2, 100, 50, 20, "c")
    local q = d.calls[2]
    T.truthy(near(q[2], gx + gw / 2) and near(q[3], gy + gh / 2))
    T.truthy(near(q[4], 100 * F.s) and near(q[5], 50 * F.s) and near(q[6], 20 * F.s))
    F.draw.shape("circle", 10, 20, 30, 40, "c", 1.5)
    local s = d.calls[3]
    T.truthy(near(s[2], gx + 10 * F.s) and near(s[4], 30 * F.s))
    T.equal(s[6], "circle")
    T.equal(s[7], 1.5)
    local a, b = F.draw.text("Hi", cw, 0, { size = 40, color = "k", align = "right", tracking = 2, face = "f" })
    local t = d.calls[4]
    T.truthy(near(t[2], gx + gw) and near(t[3], gy))
    T.truthy(near(t[5].size, 40 * F.s) and near(t[5].tracking, 2 * F.s))
    T.equal(t[5].align, "right")
    T.equal(t[5].face, "f")
    T.equal(t[5].color, "k")
    T.equal(a, 1)
    T.equal(b, 2)
    -- the app measures in its own units: untouched
    T.equal(F.draw.measure("abc", 10), 30)
end)

T.test("nothing of the app is drawn outside the glass: no limit means the glass", function()
    local d = fake()
    local F = Frame.new(d)
    F.set(1920, 1080)
    local gx, gy, gw, gh = Frame.place(1920, 1080)
    F.draw.clip({ 0, 100, 200, 300 })
    local c = d.clips[1]
    T.truthy(near(c[1], gx) and near(c[2], gy + 100 * F.s) and near(c[3], 200 * F.s) and near(c[4], 300 * F.s))
    F.draw.clip(nil)
    local g = d.clips[2]
    T.truthy(near(g[1], gx) and near(g[2], gy) and near(g[3], gw) and near(g[4], gh))
end)

T.test("the phone's body is drawn first, around the glass, and the drawing library is given back without a limit", function()
    local d = fake()
    local F = Frame.new(d)
    F.set(1920, 1080)
    local gx, gy, gw, gh = Frame.place(1920, 1080)
    d.alpha = 0.3
    F.body()
    T.equal(d.alpha, 1)
    T.equal(d.clips[1], "none")                         -- the body itself is not cut by an old limit
    local body = d.calls[2]
    T.equal(body[1], "round")
    T.truthy(body[2] < gx and body[3] < gy and body[2] + body[4] > gx + gw and body[3] + body[5] > gy + gh)
    local glass = d.calls[3]
    T.equal(glass[1], "rect")
    T.truthy(near(glass[2], gx) and near(glass[4], gw) and near(glass[5], gh))
    -- pieces: a rounded rectangle is seven, a rectangle one. The app keeps 330 of the game's 360 a frame.
    local n = 0
    for _, c in ipairs(d.calls) do n += c[1] == "round" and 7 or 1 end
    F.done()
    n += 1
    T.truthy(n <= 22)
    T.equal(d.clips[#d.clips], "none")
    T.equal(d.alpha, 1)
end)

T.test("a point of the screen is told in the app's units, and whether it is on the glass", function()
    local F = Frame.new(fake())
    F.set(1920, 1080)
    local gx, gy, gw, gh = Frame.place(1920, 1080)
    local cw, ch = Frame.canvas(1080)
    local x, y, on = F.inside(gx + gw / 2, gy + gh / 2)
    T.truthy(near(x, cw / 2) and near(y, ch / 2))
    T.equal(on, true)
    local _, _, off = F.inside(gx - 5, gy + 10)
    T.equal(off, false)
end)

T.test("a drawing library without rounded shapes, limits or alpha: the app still lands on the glass", function()
    local calls = {}
    local F = Frame.new({ rect = function(x, y, w, h) table.insert(calls, { x, y, w, h }) end, text = function() end })
    F.set(1920, 1080)
    F.body()
    F.draw.rect(0, 0, 10, 10)
    F.done()
    T.equal(F.draw.round_rect, nil)
    T.equal(F.draw.clip, nil)
    T.truthy(#calls >= 3)
end)

T.test("on a real glass (the tablet): the app stands in the middle of it, keeps its proportions, and no phone is drawn", function()
    local d = fake()
    local F = Frame.new(d)
    -- a glass a little wider than the app's proportions, as the tablet's is
    F.set_rect(700, 150, 520, 880, 1080)
    T.truthy(near(F.h, 880))
    T.truthy(near(F.w, 880 * 690 / 1206))
    T.truthy(near(F.x + F.w / 2, 700 + 260))            -- centred
    T.truthy(near(F.y, 150))
    T.truthy(near(F.s, 880 / 1080))
    F.body()
    T.equal(#d.calls, 1)                                -- the lit glass, nothing around it
    T.equal(d.calls[1][2], 700)
    T.equal(d.calls[1][4], 520)
    local clip = d.clips[#d.clips]
    T.truthy(near(clip[1], F.x) and near(clip[3], F.w)) -- the app never leaves its own part of the glass
    F.draw.rect(0, 0, 100, 100, {})
    local r = d.calls[2]
    T.truthy(near(r[2], F.x) and near(r[3], 150) and near(r[4], 100 * 880 / 1080))
    local before = #d.calls
    F.done()
    T.equal(#d.calls, before)                           -- no notch on a real glass
    -- a glass narrower than the app: fitted by its width, centred by its height
    F.set_rect(0, 0, 300, 880, 1080)
    T.truthy(near(F.w, 300) and near(F.h, 300 * 1206 / 690) and near(F.y, (880 - F.h) / 2))
    -- back on the screen: the phone is drawn again
    F.set(1920, 1080)
    d.calls = {}
    F.body()
    T.truthy(#d.calls >= 2)
end)
