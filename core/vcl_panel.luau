-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL side panel: how the menu opened with M looks and moves. Same sunset palette as the phone app.
--
-- The menus themselves stay the library's (rows, keys, values, sub-menus, saved toggles): only what is drawn, and
-- how it moves, is ours. Panel.attach(menu, deps) replaces the menu's draw and wraps three of its functions to
-- keep time. What moves: the panel slides in when the menu opens, a page slides in from the side it comes from
-- (right when going deeper, left when coming back), its rows arrive one after the other, the highlight glides
-- from row to row, a switch slides, the list glides when it scrolls.
--
-- The game draws 360 pieces a frame at most for a script, each letter being one (and all scripts share 400): a
-- frame of ours stays under Panel.BUDGET by showing only as many rows as fit in it. The row the player is on is
-- always drawn.
-- Layout and motion only: drawing goes through deps.draw (ui_kit_draw). Units: the screen is 1080 high.
-- Common subset of Luau and Lua 5.1. Tested outside the game.

local Panel = {}

Panel.W = 560                 -- width of the panel
Panel.PAD = 40                -- left and right margins of the texts
Panel.TOP, Panel.BOTTOM = 176, 944      -- the rows live between these two heights
Panel.PITCH, Panel.ROW_H = 62, 54
Panel.MAX_ROWS = 12
Panel.BUDGET = 330            -- pieces a frame for the whole panel (seen in game on 24 Dec 2026: the library's own
                              -- button hints, drawn five times for their dark edge, took 52 of them: ours take 16)
Panel.STACK = 22              -- an info whose value is longer than this is written under its label
Panel.LINES, Panel.LEAD = 3, 24         -- ... on this many lines at most, this far apart
Panel.CHARS = 50              -- letters on such a line, for a drawing module that cannot measure
Panel.FOOT = 140              -- letters of the help at the foot of the panel, on two lines
Panel.OPEN, Panel.PAGE, Panel.STAGGER, Panel.ROW_IN = 0.24, 0.2, 0.022, 0.16     -- seconds
Panel.GLIDE = 20              -- how fast the highlight and the list catch up (per second)
Panel.REOPEN = 0.35           -- a menu closed and opened again within this time does not slide in again
Panel.KICKER = "BUILD. OWN. LIVE."

Panel.COLORS = {
    night = { 18, 9, 36, 0.93 }, glow = { 255, 62, 150, 0.2 }, ember = { 255, 150, 70, 0.12 },
    edge = { 255, 62, 150, 0.7 }, pink = { 255, 62, 150, 1 }, orange = { 255, 150, 70, 1 }, teal = { 70, 225, 215, 1 },
    text = { 255, 246, 236, 1 }, soft = { 186, 166, 214, 1 }, rule = { 255, 255, 255, 0.09 },
    track = { 255, 255, 255, 0.18 }, dim = { 0, 0, 0, 0.5 }, ink = { 255, 255, 255, 1 },
}

-- One moving picture for all the menus of a script: they are shown one at a time.
-- first: where each menu's list starts, forgotten with the menu
local function weak() return setmetatable({}, { __mode = "k" }) end
local S = { clock = 0, live = nil, closed_at = nil, open_t = 1, page_t = 1, age = 9, dir = 0, bar_y = nil, glide = 0, first = weak() }
Panel.state = S

local function ease(t)
    if t <= 0 then return 0 end
    if t >= 1 then return 1 end
    local u = 1 - t
    return 1 - u * u * u
end
Panel.ease = ease

-- A little past the end, then back: for what lands.
local function overshoot(t)
    if t <= 0 then return 0 end
    if t >= 1 then return 1 end
    local u = t - 1
    return 1 + 2.2 * u * u * u + 1.2 * u * u
end
Panel.overshoot = overshoot

local function glyphs(s)
    -- one call: letters, not bytes ; a space is not a piece
    local _, n = string.gsub(tostring(s or ""), "[^\128-\191%s]", "")
    return n
end

local function selectable(r)
    return r ~= nil and r.kind ~= "header" and r.kind ~= "info" and not r.hidden
end

-- The text on the right of a row, or nil.
function Panel.value_text(r)
    if r.kind == "choice" then
        return tostring((r.options or {})[r.index or 1] or "")
    elseif r.kind == "slider" then
        local step = r.step or 1
        return string.format(r.format or ((step % 1 == 0) and "%d" or "%.1f"), r.value or 0)
    elseif r.kind == "info" then
        if r.text ~= nil then return tostring(r.text) end
        return nil
    elseif r.badge ~= nil then
        return tostring(r.badge)
    end
    return nil
end

-- The lines of a long value written under its label, or nil for a row of the usual height. Kept with the row: worked out
-- again only when its text changes. A text longer than Panel.LINES lines ends with "..".
function Panel.lines(r, D)
    if r.kind ~= "info" or r.label == nil or r.label == "" then return nil end
    local v = Panel.value_text(r)
    if v == nil then return nil end
    local had = r._lines
    if had ~= nil and (had == false or had.text == v) and r._lines_of == v then return had or nil end
    r._lines_of = v
    local small = glyphs(v) <= Panel.STACK
    if small and D and D.measure and D.cap_size then
        -- a short one goes under its label as well when the two do not fit side by side
        local s, room = D.cap_size(16, "plain"), Panel.W - Panel.PAD * 2
        local w = D.measure(v, s, "plain")
        small = w <= room * 0.58 and w + 14 + D.measure(tostring(r.label), s, "plain", 0.6) <= room
    end
    if small then
        r._lines = false
        return nil
    end
    local size = D and D.cap_size and D.cap_size(14, "plain") or 0
    local function fits(s)
        if D and D.measure then return D.measure(s, size, "plain") <= Panel.W - Panel.PAD * 2 end
        return #s <= Panel.CHARS
    end
    local out, line = { text = v }, ""
    for word in string.gmatch(v, "%S+") do
        local longer = line == "" and word or (line .. " " .. word)
        if line ~= "" and not fits(longer) then
            out[#out + 1] = line
            line = word
        else
            line = longer
        end
    end
    if line ~= "" then out[#out + 1] = line end
    if #out > Panel.LINES then
        for i = #out, Panel.LINES + 1, -1 do out[i] = nil end
        local last = out[Panel.LINES]
        while #last > 1 and not fits(last .. "..") do last = string.sub(last, 1, -2) end
        out[Panel.LINES] = last .. ".."
    end
    r._lines = out
    return out
end

-- The height a row takes in the list.
function Panel.height(r, D)
    local l = Panel.lines(r, D)
    return Panel.PITCH + (l and (#l - 1) * Panel.LEAD or 0)
end

-- About how many pieces a row costs.
function Panel.cost(r)
    local n = math.min(32, glyphs(r.label)) + 2
    local v = Panel.value_text(r)
    if v then n = n + math.min(r.kind == "info" and Panel.LINES * Panel.CHARS or 22, glyphs(v)) end
    if r.kind == "toggle" then n = n + 4 elseif r.kind == "choice" then n = n + 2 elseif r.kind == "slider" then n = n + 2 end
    return n
end

-- Which rows are shown: indexes into menu.rows, starting at the `first` shown one (a position among the rows
-- that are not hidden), as many as fit in `room` pieces and in the height, the selected one always among them.
-- Returns the list, first, how many are not hidden, and the position of the selected one in the list (or nil).
function Panel.window(rows, selected, first, room, D)
    local shown = {}
    local tall = Panel.BOTTOM - Panel.TOP
    for i, r in ipairs(rows) do
        if not r.hidden then shown[#shown + 1] = i end
    end
    local at = 1
    for n, i in ipairs(shown) do
        if i == selected then at = n end
    end
    first = math.max(1, math.min(first or 1, #shown))
    if at < first then first = at end
    local list, slot
    for _ = 1, #shown + 1 do
        list, slot = {}, nil
        local spent, high = 0, 0
        for n = first, #shown do
            local c, h = Panel.cost(rows[shown[n]]), Panel.height(rows[shown[n]], D)
            if #list >= Panel.MAX_ROWS or (#list >= 1 and (spent + c > room or high + h > tall)) then break end
            spent, high = spent + c, high + h
            list[#list + 1] = shown[n]
            if n == at then slot = #list end
        end
        if slot or #shown == 0 or first >= at then break end
        first = first + 1
    end
    -- no hole at the end of a list that could show more from higher up
    while first > 1 and #list < Panel.MAX_ROWS do
        local spent, high = Panel.cost(rows[shown[first - 1]]), Panel.height(rows[shown[first - 1]], D)
        for _, i in ipairs(list) do spent, high = spent + Panel.cost(rows[i]), high + Panel.height(rows[i], D) end
        if spent > room or high > tall then break end
        first = first - 1
        table.insert(list, 1, shown[first])
        if slot then slot = slot + 1 end
    end
    return list, first, #shown, slot
end

-- Called every tick by the script, menu open or not: the time that tells a quick reopening from a new opening.
function Panel.tick(dt)
    S.clock = S.clock + math.max(0, math.min(dt or 0, 0.25))
end

local function opened(menu)
    local was = S.live
    if was == nil then
        S.dir = 0
        if S.closed_at == nil or S.clock - S.closed_at > Panel.REOPEN then
            S.open_t, S.bar_y = 0, nil
        end
    elseif menu.parent == was then
        S.dir = 1
    elseif was.parent == menu then
        S.dir = -1
    else
        S.dir = 0
    end
    if was ~= menu then S.page_t, S.age = 0, 0 end
    S.live, S.glide = menu, 0
end

local function closed(menu)
    if S.live == menu then
        S.live, S.closed_at = nil, S.clock
    end
end

local function advance(dt)
    dt = math.max(0, math.min(dt or 0, 0.25))
    S.open_t = math.min(1, S.open_t + dt / Panel.OPEN)
    S.page_t = math.min(1, S.page_t + dt / Panel.PAGE)
    S.age = math.min(9, S.age + dt)            -- seconds since this page was asked for
    S.dt = dt
end

local function with_alpha(c, a)
    return { c[1], c[2], c[3], (c[4] or 1) * a }
end

-- The help at the foot of the panel: what the chosen row says of itself (its `detail`), else the page's own line.
function Panel.help(menu)
    local r = menu.rows[menu.selected]
    if selectable(r) and type(r.detail) == "string" and r.detail ~= "" then return r.detail end
    if menu.footer ~= nil and menu.footer ~= "" then return tostring(menu.footer) end
    return nil
end
-- A text written smaller rather than cut, down to `least` of its size. Without a measure: its usual size.
local function sized(D, text, cap, face, tracking, room, least)
    local size = D.cap_size(cap, face)
    if not D.measure then return size end
    local w = D.measure(text, size, face, tracking)
    if w <= room - 1 then return size end
    local gaps = (tracking or 0) * #text            -- the space between the letters does not shrink with them
    local low, now = size * least, size
    for _ = 1, 3 do                                 -- (a smaller size can be another drawing of the letters, a little wider)
        now = math.max(low, now * (room - 1 - gaps) / math.max(1, w - gaps))
        if now <= low then break end
        w = D.measure(text, now, face, tracking)
        if w <= room then break end
    end
    return now
end

-- The room kept for it is that of the longest of the page: the list does not move because the help is longer.
local function foot_cost(menu)
    local had = menu._foot
    if had and had.rows == menu.rows and had.n == #menu.rows and had.footer == menu.footer then return had.cost end
    local most = menu.footer ~= nil and glyphs(menu.footer) or 0
    for _, r in ipairs(menu.rows) do
        if type(r.detail) == "string" then most = math.max(most, #r.detail) end       -- (bytes: a list can be long)
    end
    local cost = most > 0 and math.min(Panel.FOOT, most) + 2 or 0
    menu._foot = { rows = menu.rows, n = #menu.rows, footer = menu.footer, cost = cost }
    return cost
end

-- Draws the menu. Returns the number of rows drawn (for the tests).
function Panel.draw(menu, on_top, deps)
    local D, C = deps.draw, Panel.COLORS
    local W, PAD, H = Panel.W, Panel.PAD, 1080
    local dt = S.dt or 0
    S.dt = 0
    local start = D.count and D.count() or 0
    local open = ease(S.open_t)
    local page = ease(S.page_t)
    local ox = -(1 - open) * W * 0.4
    local px = (1 - page) * S.dir * 46            -- the page comes from the side it was asked from

    D.set_alpha(1)
    if deps.world_dim and deps.world_dim() then D.rect(0, 0, D.width(), H, C.dim) end
    D.set_alpha(open)
    -- the glass: night purple, a pink glow coming down from the top, an ember one rising from the bottom
    D.rect(ox, 0, W, H, C.night)
    D.shape("fade_down", ox, 0, W, 300, C.glow)
    D.shape("fade_down", ox, H - 240, W, 240, C.ember, 180)
    D.rect(ox + W - 2, 0, 2, H * open, C.edge)

    -- the head: where we are, then the title, then a pink line that grows
    local x = ox + PAD
    local parent = menu.parent
    local kicker = Panel.KICKER
    if parent ~= nil and parent.title ~= nil then kicker = string.upper(tostring(parent.title)) end
    D.set_alpha(open * page)
    D.text(kicker, x + px, 54, { size = D.cap_size(11, "heavy"), face = "heavy", color = C.orange, capline = true,
        tracking = 2.4, max_width = W - PAD * 2 })
    local title = string.upper(tostring(menu.title or "Vice Coast Living"))
    D.text(title, x + px, 82, { size = sized(D, title, 30, "condensed", 1.2, W - PAD * 2, 0.6),
        face = "condensed", color = C.text, capline = true, tracking = 1.2, max_width = W - PAD * 2 })
    D.set_alpha(open)
    D.rect(x, 136, 64 * overshoot(S.page_t), 4, C.pink)
    D.rect(x, 150, W - PAD * 2, 1, C.rule)

    -- the rows that fit
    local spent = (D.count and D.count() or 0) - start
    local hint_list = {}
    if on_top then
        for _, h in ipairs(menu.extra_hints or {}) do hint_list[#hint_list + 1] = h end
        hint_list[#hint_list + 1] = { "accept", "Select" }
        hint_list[#hint_list + 1] = { "back", "Back" }
    end
    -- with the keyboard, the name of the key in a cap; with a pad, the picture of its button
    local hints = 0
    for _, h in ipairs(hint_list) do
        h.key = deps.key and deps.key(tostring(h[1])) or nil
        hints = hints + 3 + glyphs(h[2]) + (h.key and glyphs(h.key) or 0)
    end
    local foot = foot_cost(menu)
    local room = math.max(40, Panel.BUDGET - spent - hints - foot - 14)
    local list, first, total, slot = Panel.window(menu.rows, menu.selected, S.first[menu], room, D)
    local before = S.first[menu]
    S.first[menu] = first
    menu.first = first
    if before ~= nil and before ~= first and S.page_t >= 1 then
        S.glide = S.glide + (first - before) * Panel.PITCH       -- the list glides to its new place
    end
    local k = math.min(1, dt * Panel.GLIDE)
    S.glide = S.glide * (1 - k)
    if math.abs(S.glide) < 0.5 then S.glide = 0 end

    local top = Panel.TOP
    local sel_row = slot and menu.rows[list[slot]] or nil
    local at_y, down = {}, top                  -- where each row shown starts: a long text makes its row taller
    for n, i in ipairs(list) do
        at_y[n] = down
        down = down + Panel.height(menu.rows[i], D)
    end
    local want = slot and at_y[slot] or nil
    if want and selectable(sel_row) then
        if S.bar_y == nil then S.bar_y = want end
        S.bar_y = S.bar_y + (want - S.bar_y) * k
        if math.abs(want - S.bar_y) < 0.5 then S.bar_y = want end
    end

    D.clip({ 0, top - 6, W, Panel.BOTTOM - top + 12 })
    if want and selectable(sel_row) then
        -- the highlight: a pink pill with an orange lip, a little wider while it travels
        local stretch = math.min(10, math.abs(want - S.bar_y) * 0.25)
        D.set_alpha(open * page)
        D.round_rect(ox + 22, S.bar_y + S.glide - stretch / 2, W - 44, Panel.ROW_H + stretch, 14, C.pink)
        D.rect(ox + 22, S.bar_y + S.glide + 14, 5, Panel.ROW_H - 28, C.orange)
    end
    local drawn = 0
    for n, i in ipairs(list) do
        local r = menu.rows[i]
        local t = ease((S.age - (n - 1) * Panel.STAGGER) / Panel.ROW_IN)
        local y = at_y[n] + S.glide
        local mid = y + Panel.ROW_H / 2
        local chosen = n == slot and selectable(r)
        local rx = x + (1 - t) * (S.dir == 0 and 18 or S.dir * 34) + (chosen and 8 or 0)
        local fade = open * t * (r.disabled and 0.45 or 1)
        D.set_alpha(fade)
        if t > 0 then
            drawn = drawn + 1
            local right = ox + W - PAD
            if r.kind == "header" then
                D.text(string.upper(tostring(r.label or "")), x, mid - 5, { size = D.cap_size(11, "heavy"), face = "heavy",
                    color = C.orange, capline = true, tracking = 2.2, max_width = W - PAD * 2 })
                D.rect(x, mid + 14, W - PAD * 2, 1, C.rule)
            else
                local ink = chosen and C.ink or (r.kind == "info" and C.soft or C.text)
                local size = D.cap_size(16, "plain")
                local left = right
                if r.kind == "toggle" then
                    -- a switch whose knob slides
                    local on = r.value == true
                    r._knob = (r._knob or (on and 1 or 0))
                    r._knob = r._knob + ((on and 1 or 0) - r._knob) * math.min(1, dt * 16)
                    local tw, th = 46, 24
                    local tx, ty = right - tw, mid - th / 2
                    local track = on and (chosen and C.ink or C.teal) or C.track
                    D.shape("circle", tx, ty, th, th, track)
                    D.shape("circle", tx + tw - th, ty, th, th, track)
                    D.rect(tx + th / 2, ty, tw - th, th, track)
                    D.shape("circle", tx + 3 + r._knob * (tw - th), ty + 3, th - 6, th - 6, on and (chosen and C.pink or C.night) or C.soft)
                    left = tx - 12
                elseif r.kind == "submenu" then
                    D.shape("chevron_right", right - 16, mid - 8, 16, 16, chosen and C.ink or C.teal)
                    left = right - 28
                elseif Panel.lines(r, D) then
                    -- a long value: the label small above it, the value on the whole width, on as many lines as it takes
                    D.text(string.upper(tostring(r.label)), rx, mid - 19, { size = D.cap_size(10, "heavy"), face = "heavy", color = C.soft,
                        capline = true, tracking = 1.6, max_width = W - PAD * 2 })
                    for l, words in ipairs(Panel.lines(r, D)) do
                        D.text(words, rx, mid + 2 + (l - 1) * Panel.LEAD, { size = D.cap_size(14, "plain"), face = "plain", color = C.text,
                            capline = true, max_width = W - PAD * 2 })
                    end
                    left = nil
                else
                    local v = Panel.value_text(r)
                    if r.kind == "choice" then
                        D.shape("chevron_right", right - 12, mid - 6, 12, 12, chosen and C.ink or C.teal)
                        right = right - 18
                    end
                    if v ~= nil and v ~= "" then
                        local vc = chosen and C.ink or (r.kind == "info" and C.text or C.teal)
                        local room_v = (r.kind == "info" and (r.label == nil or r.label == "")) and (W - PAD * 2) or (W - PAD * 2) * 0.58
                        local vw = D.text(v, right, mid - 8, { size = size, face = r.kind == "info" and "plain" or "bold", color = vc,
                            align = "right", capline = true, max_width = room_v })
                        left = right - (vw or 0) - 14
                    end
                    if r.kind == "choice" then
                        D.shape("chevron_left", left - 14, mid - 6, 12, 12, chosen and C.ink or C.teal)
                        left = left - 22
                    elseif r.kind == "slider" and (r.max or 0) > (r.min or 0) then
                        local bw = 110
                        local bx = left - bw
                        local part = math.max(0, math.min(1, ((r.value or 0) - r.min) / (r.max - r.min)))
                        D.rect(bx, mid - 2, bw, 4, C.track)
                        D.rect(bx, mid - 2, bw * part, 4, chosen and C.ink or C.teal)
                        left = bx - 14
                    end
                end
                if left ~= nil then
                    -- (the size is that of the chosen look, the wider one: a row does not change size as it is chosen)
                    local fitted = r.kind == "info" and size or sized(D, tostring(r.label or ""), 16, "bold", 0.6, math.max(40, left - x - 8), 0.78)
                    D.text(tostring(r.label or ""), rx, mid - 8, { size = fitted, face = chosen and "bold" or "plain", color = ink,
                        capline = true, tracking = 0.6, max_width = math.max(40, left - rx) })
                end
            end
        end
    end
    D.clip(nil)

    -- what is above and below: a thin teal thumb, and where we are in the list
    D.set_alpha(open)
    if total > #list and #list > 0 then
        local th = Panel.BOTTOM - top
        local bar = math.max(28, th * #list / total)
        local at = top + (th - bar) * (first - 1) / math.max(1, total - #list)
        D.rect(ox + W - 12, top, 3, th, C.rule)
        D.rect(ox + W - 12, at, 3, bar, with_alpha(C.teal, 0.8))
    end
    local help = Panel.help(menu)
    if help then
        -- on two lines when it is long (seen in game on 24 Dec 2026: a help line cut short)
        D.rect(x, 956, W - PAD * 2, 1, C.rule)
        D.text(help, x, 970, { size = D.cap_size(12, "plain"), face = "plain", color = C.soft, capline = true,
            wrap = W - PAD * 2 })
    end
    -- the keys, at the foot of the panel: the button, then its word (no dark edge needed on our own glass)
    local hx = x
    for _, h in ipairs(hint_list) do
        if h.key ~= nil and h.key ~= "" then
            local label = string.upper(tostring(h.key))
            local size = D.cap_size(10, "heavy")
            local kw = (D.measure and D.measure(label, size, "heavy", 1.2) or glyphs(label) * 9) + 18
            D.rect(hx, 1018, kw, 28, C.track)
            D.rect(hx, 1044, kw, 2, C.pink)
            D.text(label, hx + 9, 1027, { size = size, face = "heavy", color = C.text, capline = true, tracking = 1.2 })
            hx = hx + kw + 10
        else
            local name = (deps.buttons and deps.buttons[tostring(h[1])]) or tostring(h[1])
            local shown = D.icon and D.icon(name, hx, 1022, 24, 24)
            if shown then hx = hx + 32 end
        end
        local w = D.text(string.upper(tostring(h[2] or "")), hx, 1028, { size = D.cap_size(11, "heavy"), face = "heavy",
            color = (h.disabled == true or h[3] == true) and C.track or C.soft, capline = true, tracking = 1.6 })
        hx = hx + (w or 0) + 26
    end
    D.set_alpha(1)
    return drawn
end

-- menu: a menu of the library (ui_kit_pause). deps: { draw, buttons = { action -> button picture }, world_dim(),
-- key(action) -> the key's name when the keyboard is in use, nil with a pad }.
-- Returns the menu. A menu that is not a table with an update is returned untouched.
function Panel.attach(menu, deps)
    if type(menu) ~= "table" or type(menu.update) ~= "function" or menu._vcl_panel then return menu end
    local base_update, base_opened, base_closed = menu.update, menu._opened, menu._closed
    menu._vcl_panel = true
    menu.update = function(self, dt)
        advance(dt)
        return base_update(self, dt)
    end
    menu._opened = function(self)
        opened(self)
        if base_opened then return base_opened(self) end
    end
    menu._closed = function(self)
        closed(self)
        if base_closed then return base_closed(self) end
    end
    menu.draw = function(self, on_top)
        return Panel.draw(self, on_top, deps)
    end
    return menu
end

-- For the tests: the moving picture as new.
function Panel.reset()
    S.clock, S.live, S.closed_at, S.open_t, S.page_t, S.dir, S.bar_y, S.glide, S.first, S.dt = 0, nil, nil, 1, 1, 0, nil, 0, weak(), 0
    S.age = 9
end

return Panel
