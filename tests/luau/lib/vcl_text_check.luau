-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- For the tests: reads every page of a menu as the player sees it, on the side menu (the real library and vcl_panel) and in
-- the app (vcl_phone_screen), and tells which texts are cut, which hold a letter the game cannot draw, and which speak to a
-- developer. Widths are those of the library's font, made wider by GAME: the game's own font is wider. Measured on pictures of
-- the app in game (27 Dec 2026): 1.03 to 1.09 times the library's.
-- The screen is always 1080 units high: 1280x720, 1920x1080 and 2560x1440 have the same width in units. The library then takes
-- another drawing of the letters for each, not quite as wide: C.at(width, height) before reading the pages.
local T = require("vise_test")
local Panel = require("vcl_panel")
local Screen = require("vcl_phone_screen")
local Draw = require("ui_kit_draw")
local UI = require("vcl_ui").wrap(require("ui_kit"))

local C = { GAME = 1.09, UI = UI }

-- (kept: the same words come back on every page, and a script may only do so much in one moment of game time)
local widths, spent = {}, 0
local function measure(text, size, face, tracking)
    local key = text .. "|" .. tostring(size) .. "|" .. tostring(face) .. "|" .. tostring(tracking)
    local w = widths[key]
    if not w then
        w = Draw.measure(text, size, face, tracking) * C.GAME
        widths[key] = w
        spent = spent + #text
    end
    return w
end
function C.at(width, height)
    Draw.set_screen(width, height)
    widths = {}
end
C.SCREENS = { { 1280, 720 }, { 1920, 1080 }, { 2560, 1440 } }
local function breathe(n)
    spent = spent + (n or 40)
    if spent > 400 then
        spent = 0
        T.wait(0.02)
    end
end
C.measure = measure

local FORBIDDEN = { "see the log", "%(nil%)", "nil", "refused %(", "VCL|", "error", "Error", "property", "Property", "Menu M", "menu M" }
C.FORBIDDEN = FORBIDDEN
local function speech(out, where, text)
    text = tostring(text)
    -- (the arrows and the degree sign are among the few the game has beyond ASCII: see vcl_ui)
    if string.find((string.gsub(string.gsub(text, "\226\134[\144-\147]", ""), "\194\176", "")), "[\128-\255]") then out[#out + 1] = where .. ": letters beyond ASCII: " .. text end
    for _, p in ipairs(FORBIDDEN) do
        if string.find(text, p) then out[#out + 1] = where .. ": says '" .. p .. "': " .. text end
    end
end
C.speech = speech

-- How many lines a text takes on a width.
function C.lines(text, width, size, face)
    local n, line = 1, ""
    for word in string.gmatch(text, "%S+") do
        local longer = line == "" and word or (line .. " " .. word)
        if line ~= "" and measure(longer, size, face) > width then n, line = n + 1, word else line = longer end
    end
    return n
end

-- The side menu: this menu and all those it leads to. Returns what is wrong, one text each, and how many pages were read.
-- skip(label) -> true: that sub-menu is left out. most: pages at most.
function C.side(menu, skip, most)
    local out, seen, pages = {}, {}, 0
    local d = setmetatable({}, { __index = Draw })
    local at = ""
    d.measure = measure
    function d.count() return d.n end
    local function add(n) d.n = d.n + n end
    function d.rect() add(1) end
    function d.round_rect() add(7) end
    function d.shape() add(1) end
    function d.icon() add(1) return true end
    function d.clip() end
    function d.set_alpha() end
    function d.text(text, x, y, o)
        add(#(string.gsub(text, "%s", "")))
        local w = measure(text, o.size, o.face, o.tracking)
        if o.wrap then
            if C.lines(text, o.wrap, o.size, o.face) > 2 then out[#out + 1] = at .. ": help longer than two lines: " .. text end
        elseif o.max_width and w > o.max_width + 0.5 then
            out[#out + 1] = string.format("%s: cut (%d for %d): %s", at, w, o.max_width, text)
        end
        return math.min(w, o.max_width or w), 20
    end
    local deps = { draw = d, buttons = {}, key = function(a) return a == "accept" and "Enter" or "Backspace" end }
    local function visit(m, path)
        if seen[m] or pages >= (most or 400) then return end
        seen[m] = true
        pages = pages + 1
        at = path
        m:_opened()
        Panel.reset()
        local rows = m.rows
        local chosen = false
        for i, r in ipairs(rows) do
            breathe(60)
            speech(out, path, r.label)
            if r.text then speech(out, path, r.text) end
            if r.detail then speech(out, path, r.detail) end
            if r.kind ~= "info" and r.kind ~= "header" then chosen = true end
        end
        if m.footer then speech(out, path, m.footer) end
        for i, r in ipairs(rows) do
            -- (the longer a list, the fewer of its rows are chosen: the others are on the glass all the same, and measured)
            if i > 10 and i % 5 ~= 0 and i ~= #rows and r.kind ~= "submenu" and #tostring(r.detail or "") < 90 then
            elseif not chosen or r.kind ~= "info" and r.kind ~= "header" then
                if i > 40 then break end                    -- long lists are made of the same rows
                breathe(100)
                m.selected = i
                Panel.state.age, d.n = 9, 0
                Panel.draw(m, true, deps)
                if d.n > 345 then out[#out + 1] = path .. ": " .. d.n .. " pieces in a frame" end
                if not chosen then
                    -- A page of plain lines cannot be scrolled: all of it has to be there at once.
                    local n = Panel.draw(m, true, deps)
                    if n < #rows then out[#out + 1] = path .. ": only " .. n .. " of " .. #rows .. " lines are shown" end
                    break
                end
            end
            if r._lines and string.sub(r._lines[#r._lines], -2) == ".." and string.sub(r._lines.text, -2) ~= ".." then
                out[#out + 1] = path .. ": cut after three lines: " .. r._lines.text
            end
        end
        for _, r in ipairs(rows) do
            if r.kind == "submenu" and r.menu and not (skip and skip(r.label)) then visit(r.menu, path .. " > " .. tostring(r.label)) end
        end
    end
    visit(menu, tostring(menu.title))
    return out, pages
end

-- The app: every page that build(ui) leads to, tab by tab.
function C.app(build, skip, most)
    local out, pages = {}, 0
    local s
    s = Screen.new({ port = { find = function() return 1 end, attach = function() return {} end, detach = function() end, valid = function() return true end,
        paint = function() end }, draw = { measure = measure }, build = build, fit = UI.fit })
    s:open()
    s.toast, s.fx = nil, nil
    local function look(path)
        breathe(200)
        local list = s:layout(Screen.TARGET_W, Screen.TARGET_H)
        for _, p in ipairs(list) do
            if p[1] == "text" then
                if string.sub(p[2], -2) == ".." and string.sub(p[2], -3) ~= "..." then out[#out + 1] = path .. ": cut: " .. p[2] end
                speech(out, path, p[2])
            end
        end
        if s.cost > Screen.BUDGET + 11 then out[#out + 1] = path .. ": " .. s.cost .. " pieces in a frame" end
    end
    local function visit(tab, keys, path)
        if pages >= (most or 400) then return end
        pages = pages + 1
        s.paths[tab], s.sels[tab] = table.clone(keys), {}
        s.tab, s.rest_sel = tab, nil
        local page = s:page()
        if #s.paths[tab] < #keys then return end
        local subs = {}
        for i, r in ipairs(page.rows) do
            if r.kind == "submenu" and not (skip and skip(r.label)) then
                subs[#subs + 1] = { type(r.data) == "table" and r.data.key or ("submenu:" .. r.label), r.label }
            end
            if i <= 40 and (i % 4 == 1 or i == #page.rows) then     -- four rows further, the glass shows others
                s.sels[tab][#keys + 1] = i
                look(path)
                s.scroll = s.want_scroll
                look(path)
            end
        end
        if #page.rows == 0 then look(path) end
        for _, sub in ipairs(subs) do
            local deeper = table.clone(keys)
            deeper[#deeper + 1] = sub[1]
            visit(tab, deeper, path .. " > " .. sub[2])
        end
    end
    for i, t in ipairs(Screen.TABS) do visit(i, {}, t.label) end
    return out, pages, s
end

-- One line of the game's notices: how long a message may be. It leaves after 7.5 seconds: about 17 letters are read in a second.
C.NOTICE = 120
function C.report(out, what)
    if #out > 0 then
        local seen, text = {}, {}
        for _, l in ipairs(out) do if not seen[l] then seen[l] = true text[#text + 1] = l end end
        error(what .. ": " .. #text .. " problem(s)\n" .. string.sub(table.concat(text, "\n"), 1, 3000), 0)
    end
end

return C
