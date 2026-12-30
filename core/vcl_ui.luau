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
-- The library takes a text apart into letters again at every frame it is drawn: 2 KiB each time for a line of 45. The letters of
-- the last texts are kept (it only reads them). A library without this function draws as before.
Skin.TEXTS = 40
function Skin.keep_letters(font)
    local take = type(font) == "table" and font.decode_utf8
    if type(take) ~= "function" then return false end
    local kept, n = {}, 0
    return (pcall(function()
        font.decode_utf8 = function(text)
            local cs = kept[text]
            if not cs then
                if n >= Skin.TEXTS then kept, n = {}, 0 end
                cs = take(text)
                kept[text], n = cs, n + 1
            end
            return cs
        end
    end))
end
local Hud = require("vcl_hud")
Skin.Panel, Skin.Hud = Panel, Hud
local themed, panel_deps = false, nil
local function theme_once()
    if themed then return end
    themed = true
    pcall(function()
        local look, parts, draw = require("ui_kit_look"), require("ui_kit_parts"), require("ui_kit_draw")
        local okF, font = pcall(require, "ui_kit_font")
        if okF then Skin.keep_letters(font) end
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

-- The game shows its notices one after the other, some seconds each: the same one asked ten times stayed for minutes (seen in game on
-- 30 Dec 2026). The same words are not said again while they are still on the screen.
Skin.AGAIN = 8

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
    local clock, told = 0, {}
    function S.panel_tick(dt)
        clock = clock + (dt or 0)
        for words, at in pairs(told) do if clock - at >= Skin.AGAIN then told[words] = nil end end
        Panel.tick(dt)
        Hud.tick(dt)
        local text = Panel.unread()
        if text then UI.notify(text) end
    end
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
    function S.notify(text, ...)
        local words = fit(text)
        if Panel.say(words) then return true end
        if told[words] then return true end
        told[words] = clock
        return UI.notify(words, ...)
    end
    function S.text(text, x, y, opts) return UI.text(fit(text), x, y, opts) end
    return S
end

Skin.COLORS = {
    panel = { 24, 12, 44, 0.94 }, head = { 255, 62, 150, 1 }, rule = { 255, 150, 70, 0.3 },
    text = { 255, 250, 244, 1 }, soft = { 190, 170, 215, 1 }, key = { 255, 255, 255, 0.09 },
    warn = { 255, 170, 90, 1 }, warn_fill = { 255, 150, 60, 0.16 }, note_fill = { 255, 255, 255, 0.07 },
}

-- A line on the floor, from the middle of the screen: the outline of the piece in hand ("good", "warn", "bad") and the lines of the
-- magnet ("guide").
Skin.STROKES = { good = { 70, 225, 215, 0.9 }, warn = { 255, 170, 90, 1 }, bad = { 255, 80, 80, 1 }, guide = { 255, 62, 150, 1 } }

-- The arrows of the selected piece: red and green along the walls of the home, blue upwards. `hot` is the axis
-- under the pointer. One turned rectangle per arrow and one square for its tip: the game draws at most 360
-- pieces a frame, every letter of a text is one, and a dotted line used them all up (seen in game on
-- 24 Dec 2026: one arrow drawn, the two others and the pointer missing).
Skin.AXES = { x = { 235, 80, 80, 1 }, y = { 90, 210, 120, 1 }, z = { 90, 150, 255, 1 } }

-- Seldom asked for: in vcl_ui_more, loaded when they are asked for.
-- (what the functions below share with this module)
Skin._own = { fit = fit }
require("vcl_memory").parts(Skin, "vcl_ui_more", { "panel", "note", "crosshair", "pointer", "stroke", "gizmo" })

return Skin
