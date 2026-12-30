-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_hud that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local Hud = require("vcl_hud")
local own = require("vcl_hud")._own
local S = own.S
local Page = {}

local function ease(t)
    if t <= 0 then return 0 end
    if t >= 1 then return 1 end
    local u = 1 - t
    return 1 - u * u * u
end
local function overshoot(t)
    if t <= 0 then return 0 end
    if t >= 1 then return 1 end
    local u = t - 1
    return 1 + 2.2 * u * u * u + 1.2 * u * u
end
local function glyphs(s)
    local _, n = string.gsub(tostring(s or ""), "[^\128-\191%s]", "")
    return n
end
-- "what : does | what : does" as { { key, what } } (the older way of giving the keys).
function Page.split(keys)
    local out = {}
    for part in string.gmatch((keys or "") .. " | ", "(.-) | ") do
        if part ~= "" then
            local a, b = string.match(part, "^(.-)%s*:%s*(.*)$")
            if a and a ~= "" and b ~= "" then out[#out + 1] = { a, b } else out[#out + 1] = { "", part } end
        end
    end
    return out
end
local function with_alpha(c, a)
    return { c[1], c[2], c[3], (c[4] or 1) * a }
end
-- Where the card goes so as not to cover what the pointer is on. (px, py): the pointer from the middle of the screen ; hw: half the
-- width of the screen ; side: where it is now (it stays there until the pointer is well away).
function Page.aside(px, py, hw, side)
    if px == nil then return nil end
    local x, y = px + hw, py + 540
    local far = side == "right" and 140 or 30
    return x < Hud.MARGIN + Hud.W + far and y < Hud.TOP + 330 + far and "right" or nil
end
-- p: { title, name, stats = { { label, value } } (or lines), message, warn, hints = { { key, what } } (or keys) }
-- side: "right" puts the card at the top right (the pointer is under the left one: see Hud.aside).
-- Returns the number of texts drawn, then the number of keys shown (for the tests).
function Page.draw(D, p)
    local C = Hud.COLORS
    local W, PAD, M = Hud.W, Hud.PAD, Hud.MARGIN
    local start = D.count and D.count() or 0
    local est = 0                                   -- our own count, for a drawing module that does not count
    local function spent()
        if D.count then return D.count() - start end
        return est
    end
    local texts = 0
    local function text(s, x, y, o)
        texts = texts + 1
        if not D.count then est = est + glyphs(s) end
        return D.text(tostring(s), x, y, o)
    end
    local function rect(x, y, w, h, c) est = est + 1 D.rect(x, y, w, h, c) end

    -- what moves
    if S.clock - S.seen > Hud.AWAY or S.side ~= p.side then S.in_t, S.name_t, S.msg_t = 0, 0, 0 end
    S.side = p.side
    S.seen = S.clock
    local name = tostring(p.name or "")
    if S.name ~= name then
        if S.name ~= nil and S.in_t >= 1 then S.name_t = 0 end
        S.name = name
    end
    local msg = p.message and tostring(p.message) or nil
    if S.msg ~= msg then
        if msg ~= nil and S.in_t >= 1 then S.msg_t = 0 end
        S.msg = msg
    end
    local intro, swap, pop = ease(S.in_t), ease(S.name_t), ease(S.msg_t)

    local stats = p.stats or p.lines or {}
    local rows = math.ceil(#stats / Hud.COLUMNS)
    local head = 104
    local msg_size = D.cap_size(13, "bold")
    local long = msg ~= nil and D.measure ~= nil and D.measure(msg, msg_size, "bold", 0) > W - PAD * 2 - 8      -- said on two lines
    local h = head + rows * Hud.CELL_H + (msg and (long and 74 or 52) or 0) + 8
    local x0, y0 = M - (1 - intro) * 60, Hud.TOP
    if p.side == "right" then x0 = (D.width and D.width() or 1920) - M - W + (1 - intro) * 60 end

    -- the card
    D.set_alpha(intro)
    rect(x0, y0, W, h, C.night)
    if D.shape then est = est + 1 D.shape("fade_down", x0, y0, W, math.min(h, 130), C.glow) end
    rect(x0, y0, 4, h * intro, C.pink)
    local tx = x0 + PAD
    text(string.upper(tostring(p.title or "")), tx, y0 + 22, { size = D.cap_size(10, "heavy"), face = "heavy", color = C.orange,
        capline = true, tracking = 2.2, max_width = W - PAD * 2 })
    D.set_alpha(intro * swap)
    text(name, tx + (1 - swap) * 16, y0 + 44, { size = D.cap_size(24, "condensed"), face = "condensed", color = C.text,
        capline = true, tracking = 1, max_width = W - PAD * 2 })
    D.set_alpha(intro)
    rect(tx, y0 + 82, 52 * overshoot(S.name_t), 3, C.pink)
    rect(tx, y0 + 92, W - PAD * 2, 1, C.rule)

    -- the figures: a small label, the value under it
    local cw = (W - PAD * 2) / Hud.COLUMNS
    for i, l in ipairs(stats) do
        local col, row = (i - 1) % Hud.COLUMNS, math.floor((i - 1) / Hud.COLUMNS)
        local cx, cy = tx + col * cw, y0 + head + row * Hud.CELL_H
        text(string.upper(tostring(l[1] or "")), cx, cy, { size = D.cap_size(9, "heavy"), face = "heavy", color = C.soft,
            capline = true, tracking = 1.6, max_width = cw - 10 })
        text(tostring(l[2] or ""), cx, cy + 17, { size = D.cap_size(14, "plain"), face = "plain", color = C.text,
            capline = true, max_width = cw - 10 })
    end

    -- the message: a warning breathes
    if msg then
        local my = y0 + head + rows * Hud.CELL_H + 2
        local breath = p.warn and (0.8 + 0.2 * math.sin(S.clock * 5)) or 1
        D.set_alpha(intro * pop)
        local mh = long and 62 or 40
        rect(tx - 8, my, W - PAD * 2 + 16, mh, with_alpha(p.warn and C.warn_fill or C.note_fill, breath))
        rect(tx - 8, my, 4, mh * pop, p.warn and C.warn or C.teal)
        text(msg, tx + 6, my + 13, { size = msg_size, face = "bold", color = p.warn and C.warn or C.text,
            capline = true, wrap = long and W - PAD * 2 - 8 or nil, max_width = not long and W - PAD * 2 - 8 or nil })
    end

    -- the dock of keys: as many as the budget leaves room for, on one line, then a second one
    local hints = p.hints or Hud.split(p.keys)
    local shown = {}
    local room = Hud.BUDGET - spent() - 2
    for _, hnt in ipairs(hints) do
        local cost = glyphs(hnt[1]) + glyphs(hnt[2]) + (hnt[1] ~= "" and 2 or 0)
        if cost > room then break end
        room = room - cost
        shown[#shown + 1] = hnt
    end
    if #shown > 0 then
        local key_size, what_size = D.cap_size(11, "heavy"), D.cap_size(13, "plain")
        local function width(s, size, face, tracking)
            if D.measure then return D.measure(tostring(s), size, face, tracking) end
            return glyphs(s) * size * 0.55
        end
        local sw = D.width and D.width() or 1920
        local limit = sw - (sw >= 1600 and Hud.RADAR or M) * 2
        local lines, line, lw = {}, {}, 0
        for _, hnt in ipairs(shown) do
            local kw = hnt[1] ~= "" and (width(hnt[1], key_size, "heavy", 1.2) + 22) or 0
            local ww = width(hnt[2], what_size, "plain", 0)
            local w = kw + (kw > 0 and 10 or 0) + ww + 30
            if #line > 0 and lw + w > limit then
                lines[#lines + 1] = { items = line, w = lw }
                line, lw = {}, 0
            end
            line[#line + 1] = { hint = hnt, kw = kw, ww = ww, w = w }
            lw = lw + w
        end
        lines[#lines + 1] = { items = line, w = lw }
        local pitch = Hud.CAP_H + 12
        local n = 0
        for li, ln in ipairs(lines) do
            local by = 1080 - M - Hud.CAP_H - (#lines - li) * pitch
            D.set_alpha(intro)
            local x = (sw - (ln.w - 30)) / 2
            rect(x - 14, by - 8, ln.w - 2, Hud.CAP_H + 16, C.dock)
            for _, it in ipairs(ln.items) do
                n = n + 1
                local t = ease((S.in_t * Hud.INTRO - (n - 1) * Hud.STAGGER) / Hud.KEY_IN)
                local y = by + (1 - t) * 14
                D.set_alpha(intro * t)
                if it.kw > 0 then
                    rect(x, y, it.kw, Hud.CAP_H, C.cap)
                    rect(x, y + Hud.CAP_H - 3, it.kw, 3, C.pink)
                    text(it.hint[1], x + 11, y + 11, { size = key_size, face = "heavy", color = C.text, capline = true, tracking = 1.2 })
                    x = x + it.kw + 10
                end
                text(it.hint[2], x, y + 10, { size = what_size, face = "plain", color = C.soft, capline = true })
                x = x + it.ww + 30
            end
        end
    end
    D.set_alpha(1)
    return texts, #shown
end
function Page.note(D, p)
    local C = Hud.COLORS
    local W, PAD = Hud.NOTE_W, Hud.PAD
    if S.clock - (S.note_seen or -9) > Hud.AWAY then S.note_at = S.clock end
    S.note_seen = S.clock
    local t = ease((S.clock - S.note_at) / Hud.INTRO)
    local a = t * math.max(0, math.min(1, p.left or 1))
    local keys = p.keys or {}
    local size = D.cap_size(14, "plain")
    local h = 178 + #keys * (Hud.CAP_H + 10) + 6
    local x, y = Hud.MARGIN - (1 - t) * 60, Hud.TOP
    D.set_alpha(a)
    D.rect(x, y, W, h, C.night)
    if D.shape then D.shape("fade_down", x, y, W, 130, C.glow) end
    D.rect(x, y, 4, h * t, C.pink)
    local tx = x + PAD
    D.text(tostring(p.title), tx, y + 22, { size = D.cap_size(10, "heavy"), face = "heavy", color = C.orange, capline = true, tracking = 2.2 })
    D.text(tostring(p.name), tx, y + 44, { size = D.cap_size(24, "condensed"), face = "condensed", color = C.text, capline = true,
        tracking = 1, max_width = W - PAD * 2 })
    D.rect(tx, y + 82, 52, 3, C.pink)
    D.text(tostring(p.text), tx, y + 102, { size = size, face = "plain", color = C.text, capline = true, wrap = W - PAD * 2 })
    local ky = y + 172
    for _, k in ipairs(keys) do
        local ks = D.cap_size(11, "heavy")
        local kw = (D.measure and D.measure(k[1], ks, "heavy", 1.2) or glyphs(k[1]) * 9) + 22
        D.rect(tx, ky, kw, Hud.CAP_H, C.cap)
        D.rect(tx, ky + Hud.CAP_H - 3, kw, 3, C.pink)
        D.text(k[1], tx + 11, ky + 11, { size = ks, face = "heavy", color = C.text, capline = true, tracking = 1.2 })
        D.text(k[2], tx + 60, ky + 10, { size = size, face = "plain", color = C.soft, capline = true, max_width = W - PAD * 2 - 60 })
        ky = ky + Hud.CAP_H + 10
    end
    D.set_alpha(1)
    return 3 + #keys * 2
end
-- The crosshair of edit mode, in the middle of the screen (cx, cy): a ring that breathes in pink on a piece.
function Page.crosshair(D, cx, cy, hot)
    local C = Hud.COLORS
    if not D.shape then return 0 end
    local r = hot and (15 + 2 * math.sin(S.clock * 7)) or 11
    D.shape("ring", cx - r - 1, cy - r - 1, r * 2 + 2, r * 2 + 2, C.dark)
    D.shape("ring", cx - r, cy - r, r * 2, r * 2, hot and C.pink or C.white)
    D.shape("circle", cx - 2, cy - 2, 4, 4, hot and C.pink or C.white)
    return 3
end
-- The pointer of the locked edit view at (x, y): a dot in a ring, pink and wider on a piece or an arrow.
function Page.pointer(D, x, y, hot)
    local C = Hud.COLORS
    if not D.shape then return 0 end
    local r = hot and (14 + 2 * math.sin(S.clock * 7)) or 10
    D.shape("circle", x - 5, y - 5, 10, 10, C.dark)
    D.shape("ring", x - r, y - r, r * 2, r * 2, hot and C.pink or C.white)
    D.shape("circle", x - 3, y - 3, 6, 6, hot and C.pink or C.white)
    return 3
end
-- The arrows of the selected piece from the middle of the screen (cx, cy): a line and a round tip each.
function Page.gizmo(D, cx, cy, arrows, hot)
    if not (D.line and D.shape) then return 0 end
    local n = 0
    for _, g in ipairs(arrows or {}) do
        local c = Hud.AXES[g.axis] or Hud.COLORS.text
        local big = hot == g.axis
        local vx, vy = g.bx - g.ax, g.by - g.ay
        if vx * vx + vy * vy > 1 then
            n = n + 1
            D.line(cx + g.ax, cy + g.ay, cx + g.bx, cy + g.by, big and 7 or 4, c)
        end
        local tip = big and 22 or 14
        n = n + 1
        D.shape("circle", cx + g.bx - tip / 2, cy + g.by - tip / 2, tip, tip, c)
        if big then
            n = n + 1
            D.shape("ring", cx + g.bx - tip / 2 - 5, cy + g.by - tip / 2 - 5, tip + 10, tip + 10, Hud.COLORS.white)
        end
    end
    return n
end

return require("vcl_memory").page("vcl_hud_more", Page)
