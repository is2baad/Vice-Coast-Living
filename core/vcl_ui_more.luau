-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_ui that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local Skin = require("vcl_ui")
local Hud = require("vcl_hud")
local own = require("vcl_ui")._own
local fit = own.fit
local Page = {}

-- ---------------------------------------------------------------------------------------------------------
-- The furnishing HUD (placing a piece, edit mode). With the library's drawing module it is vcl_hud's card and
-- dock of keys (Skin.HUD = false goes back to the plain panel below); with a library that only has rectangles
-- and texts, the plain panel. UI units: the screen is 1080 high; colours are { r, g, b, alpha 0..1 }.
local function rich(UI)
    local D = UI.draw
    return Skin.HUD ~= false and type(D) == "table" and type(D.shape) == "function" and type(D.text) == "function"
        and type(D.set_alpha) == "function" and type(D.cap_size) == "function"
end
-- p: { title, name, lines = { { label, value } }, message, warn, keys = "what : does | what : does" }
-- Returns the number of texts drawn (for the tests). Uses only calls seen working in game: rect, text.
function Page.panel(UI, p)
    if rich(UI) then
        local q = { title = fit(p.title), name = fit(p.name), message = fit(p.message), warn = p.warn, side = p.side, stats = {}, keys = fit(p.keys) }
        for i, l in ipairs(p.stats or p.lines or {}) do q.stats[i] = { fit(l[1]), fit(l[2]) } end
        if p.hints then
            q.hints = {}
            for i, h in ipairs(p.hints) do q.hints[i] = { fit(h[1]), fit(h[2]) } end
        end
        return Hud.draw(UI.draw, q)
    end
    local C = Skin.COLORS
    local hints = {}
    for part in string.gmatch((p.keys or "") .. " | ", "(.-) | ") do
        if part ~= "" then hints[#hints + 1] = part end
    end
    local w, pad, line, hint_line = 500, 18, 27, 23
    local h = pad + 22 + 34 + 10 + #p.lines * line + (p.message and 44 or 0) + 12 + #hints * hint_line + pad - 6
    local x, y = UI.anchor("top_left", w, h, 40)
    local D = UI.draw
    local function rect(rx, ry, rw, rh, c) if D and D.rect then pcall(D.rect, rx, ry, rw, rh, c) end end
    local n = 0
    local function text(s, tx, ty, o) n = n + 1 UI.text(fit(s), tx, ty, o) end

    rect(x, y, w, h, C.panel)
    rect(x, y, 5, h, C.head)
    local tx, ty = x + pad + 4, y + pad - 6
    text(p.title, tx, ty, { size = 14, face = "bold", color = C.head })
    ty = ty + 22
    text(p.name, tx, ty, { size = 23, face = "bold", color = C.text })
    ty = ty + 34
    rect(tx, ty, w - pad * 2 - 4, 1, C.rule)
    ty = ty + 10
    for _, l in ipairs(p.lines) do
        text(l[1], tx, ty, { size = 16, color = C.soft })
        text(l[2], tx + 160, ty, { size = 16, color = C.text })
        ty = ty + line
    end
    if p.message then
        rect(tx - 6, ty + 2, w - pad * 2 + 8, 34, p.warn and C.warn_fill or C.note_fill)
        text(p.message, tx, ty + 9, { size = 15, face = "bold", color = p.warn and C.warn or C.text, max_width = w - pad * 2 })
        ty = ty + 44
    end
    rect(tx, ty, w - pad * 2 - 4, 1, C.rule)
    ty = ty + 12
    for _, hint in ipairs(hints) do
        text(hint, tx, ty, { size = 14, color = C.soft })
        ty = ty + hint_line
    end
    return n
end
-- The card of the first launch (vcl_guide, Guide:note). False when the library cannot draw it: the caller then says it.
function Page.note(UI, p)
    if not rich(UI) then return false end
    local q = { title = fit(p.title), name = fit(p.name), text = fit(p.text), left = p.left, keys = p.keys }
    Hud.note(UI.draw, q)
    return true
end
-- The crosshair of edit mode, in the middle of the screen: the pointer. `hot` when it is on a piece (or on a
-- valid spot while placing): pink, else white.
function Page.crosshair(UI, hot)
    local D = UI.draw
    if not (D and D.rect) then return 0 end
    local x, y = UI.anchor("center", 0, 0, 0)
    if rich(UI) then return Hud.crosshair(D, x, y, hot) end
    local c = hot and Skin.COLORS.head or { 255, 255, 255, 0.85 }
    local dark = { 0, 0, 0, 0.55 }
    local n = 0
    local function rect(rx, ry, rw, rh, col) n = n + 1 pcall(D.rect, rx, ry, rw, rh, col) end
    for _, s in ipairs({ { -15, -2, 10, 4 }, { 5, -2, 10, 4 }, { -2, -15, 4, 10 }, { -2, 5, 4, 10 } }) do
        rect(x + s[1] - 1, y + s[2] - 1, s[3] + 2, s[4] + 2, dark)
    end
    for _, s in ipairs({ { -15, -2, 10, 4 }, { 5, -2, 10, 4 }, { -2, -15, 4, 10 }, { -2, 5, 4, 10 } }) do
        rect(x + s[1], y + s[2], s[3], s[4], c)
    end
    rect(x - 1, y - 1, 2, 2, c)
    return n
end
-- The pointer of the locked edit view, at (px, py) from the middle of the screen. `hot` on a piece or an arrow.
function Page.pointer(UI, px, py, hot)
    local D = UI.draw
    if not (D and D.rect) then return 0 end
    local cx, cy = UI.anchor("center", 0, 0, 0)
    local x, y = cx + px, cy + py
    if rich(UI) then return Hud.pointer(D, x, y, hot) end
    local c = hot and Skin.COLORS.head or { 255, 255, 255, 0.95 }
    local dark = { 0, 0, 0, 0.6 }
    local n = 0
    local function rect(rx, ry, rw, rh, col) n = n + 1 pcall(D.rect, rx, ry, rw, rh, col) end
    rect(x - 2, y - 14, 4, 28, dark) rect(x - 14, y - 2, 28, 4, dark)
    rect(x - 1, y - 13, 2, 26, c) rect(x - 13, y - 1, 26, 2, c)
    rect(x - 3, y - 3, 6, 6, c)
    return n
end
function Page.stroke(UI, x1, y1, x2, y2, what)
    local D = UI.draw
    if not (D and D.line) then return 0 end
    local cx, cy = UI.anchor("center", 0, 0, 0)
    D.line(cx + x1, cy + y1, cx + x2, cy + y2, what == "guide" and 2 or 3, Skin.STROKES[what] or Skin.STROKES.good)
    return 1
end
function Page.gizmo(UI, arrows, hot)
    local D = UI.draw
    if not (D and D.rect) then return 0 end
    local cx, cy = UI.anchor("center", 0, 0, 0)
    if rich(UI) and D.line then return Hud.gizmo(D, cx, cy, arrows, hot) end
    local n = 0
    for _, g in ipairs(arrows or {}) do
        local c = Skin.AXES[g.axis] or Skin.COLORS.text
        local big = hot == g.axis
        local vx, vy = g.bx - g.ax, g.by - g.ay
        local len = math.sqrt(vx * vx + vy * vy)
        local thick = big and 7 or 4
        if len > 1 then
            n = n + 1
            local x1, y1, x2, y2 = cx + g.ax, cy + g.ay, cx + g.bx, cy + g.by
            if D.line then
                pcall(D.line, x1, y1, x2, y2, thick, c)
            else
                pcall(D.rect, (x1 + x2) / 2 - len / 2, (y1 + y2) / 2 - thick / 2, len, thick, c, math.deg(math.atan2(vy, vx)))
            end
        end
        local tip = big and 18 or 13
        n = n + 1
        pcall(D.rect, cx + g.bx - tip / 2, cy + g.by - tip / 2, tip, tip, c)
    end
    return n
end

return require("vcl_memory").page("vcl_ui_more", Page)
