-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL on screen: every text VCL shows goes through here, and the placement panel is drawn here.
--
-- Why: VISE draws text with glyphs it prepares in advance, and only these exist (VISE 0.9.7,
-- core/src/kit_atlas.cpp): ASCII 32-126, the no-break space, and  £ © ° · é è à ç ö ü ä ñ – — ‘ ’ “ ” • … € × ← ↑ → ↓.
-- Any other letter is drawn as "?" (seen in game on 23 Dec 2026: "AM?NAGEMENT", "?cran"). French needs more
-- (ê â î ô û ù, accented capitals, œ, « »): Skin.fit replaces each by the nearest glyph that exists.
-- Common subset of Luau and Lua 5.1.

local Skin = {}

-- The glyphs that exist beyond ASCII, as UTF-8.
local KEEP = {}
for _, ch in ipairs({ "\194\160", "£", "©", "°", "·", "é", "è", "à", "ç", "ö", "ü", "ä", "ñ", "–", "—", "‘", "’", "“", "”",
    "•", "…", "€", "×", "←", "↑", "→", "↓" }) do
    KEEP[ch] = true
end

-- Nearest existing glyph for what French (and the catalogue) uses.
local NEAR = {
    ["É"] = "E", ["È"] = "E", ["Ê"] = "E", ["Ë"] = "E", ["À"] = "A", ["Â"] = "A", ["Ä"] = "A", ["Ç"] = "C",
    ["Î"] = "I", ["Ï"] = "I", ["Ô"] = "O", ["Ö"] = "O", ["Ù"] = "U", ["Û"] = "U", ["Ü"] = "U", ["Ñ"] = "N",
    ["ê"] = "e", ["ë"] = "e", ["â"] = "a", ["î"] = "i", ["ï"] = "i", ["ô"] = "o", ["û"] = "u", ["ù"] = "u",
    ["á"] = "a", ["í"] = "i", ["ó"] = "o", ["ú"] = "u", ["ã"] = "a", ["õ"] = "o", ["ÿ"] = "y",
    ["œ"] = "oe", ["Œ"] = "OE", ["æ"] = "ae", ["Æ"] = "AE", ["ß"] = "ss",
    ["«"] = "“", ["»"] = "”", ["‹"] = "'", ["›"] = "'", ["‚"] = ",", ["„"] = "“", ["′"] = "'", ["″"] = '"',
    ["\226\128\175"] = "\194\160", ["\226\128\137"] = " ", ["\226\128\138"] = " ", ["\226\128\139"] = "",
    ["‑"] = "-", ["−"] = "-", ["º"] = "°", ["²"] = "2", ["³"] = "3", ["½"] = "1/2", ["✓"] = "ok", ["♥"] = "",
}

-- A text with only glyphs VISE can draw. Unknown letters are dropped (a "?" in the middle of a word helps nobody).
function Skin.fit(text)
    if type(text) ~= "string" then return text end
    if not string.find(text, "[\128-\255]") then return text end
    return (string.gsub(text, "[\194-\244][\128-\191]*", function(ch)
        if KEEP[ch] then return ch end
        return NEAR[ch] or ""
    end))
end

local fit = Skin.fit

-- A shallow copy of an options table with its texts fitted (rows and menus are never passed here).
local function fit_opts(o)
    if type(o) ~= "table" then return o end
    local out = {}
    for k, v in pairs(o) do out[k] = type(v) == "string" and fit(v) or v end
    return out
end

local function fit_list(list)
    if type(list) ~= "table" then return list end
    local out = {}
    for i, v in ipairs(list) do out[i] = fit(v) end
    return out
end

-- The same library with every text fitted on the way in. Everything else is the library's own.
-- ---------------------------------------------------------------------------------------------------------
-- The VCL look of the side menu: the same sunset palette as the phone app (night purple, hot pink, orange,
-- teal) instead of the kit's grey panel. The kit reads its colours from one table when it draws, and asks its
-- parts module for the highlight of the chosen row: both are replaced here, once, for the script that calls it.
-- NOT yet seen in game.
Skin.THEME = {
    panel = { 24, 12, 44, 0.94 }, box = { 24, 12, 44, 1 }, ink = { 255, 250, 244, 1 }, logo = { 255, 62, 150, 1 },
    pink = { 255, 62, 150, 1 }, footer = { 190, 170, 215, 1 }, thumb = { 70, 225, 215, 0.6 },
    divider = { 255, 150, 70, 0.22 }, list_line = { 255, 150, 70, 0.3 },
}
Skin.HIGHLIGHT, Skin.EDGE = { 255, 62, 150, 1 }, { 255, 150, 70, 1 }

-- look: the kit's ui_kit_look ; parts: its ui_kit_parts ; draw: its ui_kit_draw. Returns what was changed.
function Skin.theme(look, parts, draw)
    local done = {}
    if type(look) == "table" and type(look.colors) == "table" then
        for name, c in pairs(Skin.THEME) do
            if look.colors[name] ~= nil then
                look.colors[name] = { c[1], c[2], c[3], c[4] }
                done[#done + 1] = name
            end
        end
    end
    if type(parts) == "table" and type(parts.highlight) == "function" and type(draw) == "table" and draw.rect then
        parts.highlight = function(x, y, w, h)
            draw.rect(x, y, w, h, Skin.HIGHLIGHT)
            draw.rect(x, y, 6, h, Skin.EDGE)
        end
        done[#done + 1] = "highlight"
    end
    table.sort(done)
    return done
end

-- The side menu itself is drawn by vcl_panel (our own panel, which moves): the library keeps the rows and the
-- keys. Without the library's drawing module (a test with a stand-in library), menus are left as they are.
local Panel = require("vcl_panel")
local Hud = require("vcl_hud")
Skin.Panel, Skin.Hud = Panel, Hud
local themed, panel_deps = false, nil
local function theme_once()
    if themed then return end
    themed = true
    pcall(function()
        local look, parts, draw = require("ui_kit_look"), require("ui_kit_parts"), require("ui_kit_draw")
        Skin.theme(look, parts, draw)
        if type(draw.rect) == "function" and type(draw.shape) == "function" and type(draw.text) == "function" then
            panel_deps = { draw = draw, buttons = parts.BUTTON }
            local ok, input = pcall(require, "ui_kit_input")
            if ok and type(input) == "table" and type(input.device) == "function" and type(input.name) == "function" then
                panel_deps.key = function(action)
                    if input.device() == "pad" then return nil end
                    local name = input.name(action)
                    if type(name) ~= "string" or name == action then return nil end
                    return name
                end
            end
        end
    end)
end

function Skin.wrap(UI)
    theme_once()
    local S = setmetatable({}, { __index = UI })
    S.fit = fit
    function S.menu(title, rows, opts)
        local m = UI.menu(fit(title), rows, fit_opts(opts))
        if panel_deps and Skin.PANEL ~= false then
            if panel_deps.world_dim == nil then panel_deps.world_dim = UI.world_dim end
            Panel.attach(m, panel_deps)
        end
        return m
    end
    -- Every tick, menu open or not (the panel tells a quick reopening from a new opening by it).
    function S.panel_tick(dt) Panel.tick(dt) Hud.tick(dt) end
    function S.submenu(label, menu, opts) return UI.submenu(fit(label), menu, fit_opts(opts)) end
    function S.header(label) return UI.header(fit(label)) end
    function S.info(label, text, opts) return UI.info(fit(label), fit(text), fit_opts(opts)) end
    function S.action(label, fn, opts) return UI.action(fit(label), fn, fit_opts(opts)) end
    function S.toggle(label, value, fn, opts) return UI.toggle(fit(label), value, fn, fit_opts(opts)) end
    function S.slider(label, o, fn) return UI.slider(fit(label), fit_opts(o), fn) end
    -- The callback still receives the caller's own option text, not the fitted one.
    function S.choice(label, options, index, fn, opts)
        return UI.choice(fit(label), fit_list(options), index, fn and function(_, i, ...) return fn(options[i], i, ...) end or nil, fit_opts(opts))
    end
    function S.confirm(title, body, fn, opts) return UI.confirm(fit(title), fit(body), fn, fit_opts(opts)) end
    function S.choose(title, body, options, fn, opts)
        return UI.choose(fit(title), fit(body), fit_list(options), fn and function(i, ...) return fn(i, i and options[i] or nil) end or nil, fit_opts(opts))
    end
    function S.notify(text, ...) return UI.notify(fit(text), ...) end
    function S.text(text, x, y, opts) return UI.text(fit(text), x, y, opts) end
    return S
end

-- ---------------------------------------------------------------------------------------------------------
-- The furnishing HUD (placing a piece, edit mode). With the library's drawing module it is vcl_hud's card and
-- dock of keys (Skin.HUD = false goes back to the plain panel below); with a library that only has rectangles
-- and texts, the plain panel. UI units: the screen is 1080 high; colours are { r, g, b, alpha 0..1 }.
local function rich(UI)
    local D = UI.draw
    return Skin.HUD ~= false and type(D) == "table" and type(D.shape) == "function" and type(D.text) == "function"
        and type(D.set_alpha) == "function" and type(D.cap_size) == "function"
end

Skin.COLORS = {
    panel = { 24, 12, 44, 0.94 }, head = { 255, 62, 150, 1 }, rule = { 255, 150, 70, 0.3 },
    text = { 255, 250, 244, 1 }, soft = { 190, 170, 215, 1 }, key = { 255, 255, 255, 0.09 },
    warn = { 255, 170, 90, 1 }, warn_fill = { 255, 150, 60, 0.16 }, note_fill = { 255, 255, 255, 0.07 },
}

-- p: { title, name, lines = { { label, value } }, message, warn, keys = "what : does | what : does" }
-- Returns the number of texts drawn (for the tests). Uses only calls seen working in game: rect, text.
function Skin.panel(UI, p)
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
function Skin.note(UI, p)
    if not rich(UI) then return false end
    local q = { title = fit(p.title), name = fit(p.name), text = fit(p.text), left = p.left, keys = p.keys }
    Hud.note(UI.draw, q)
    return true
end

-- The crosshair of edit mode, in the middle of the screen: the pointer. `hot` when it is on a piece (or on a
-- valid spot while placing): pink, else white.
function Skin.crosshair(UI, hot)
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
function Skin.pointer(UI, px, py, hot)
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

-- A line on the floor, from the middle of the screen: the outline of the piece in hand ("good", "warn", "bad") and the lines of the
-- magnet ("guide").
Skin.STROKES = { good = { 70, 225, 215, 0.9 }, warn = { 255, 170, 90, 1 }, bad = { 255, 80, 80, 1 }, guide = { 255, 62, 150, 1 } }
function Skin.stroke(UI, x1, y1, x2, y2, what)
    local D = UI.draw
    if not (D and D.line) then return 0 end
    local cx, cy = UI.anchor("center", 0, 0, 0)
    D.line(cx + x1, cy + y1, cx + x2, cy + y2, what == "guide" and 2 or 3, Skin.STROKES[what] or Skin.STROKES.good)
    return 1
end

-- The arrows of the selected piece: red and green along the walls of the home, blue upwards. `hot` is the axis
-- under the pointer. One turned rectangle per arrow and one square for its tip: the game draws at most 360
-- pieces a frame, every letter of a text is one, and a dotted line used them all up (seen in game on
-- 24 Dec 2026: one arrow drawn, the two others and the pointer missing).
Skin.AXES = { x = { 235, 80, 80, 1 }, y = { 90, 210, 120, 1 }, z = { 90, 150, 255, 1 } }
function Skin.gizmo(UI, arrows, hot)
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

return Skin
