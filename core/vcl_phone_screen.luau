-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL on the glass of the game's phone: the real-estate app drawn on the phone the character holds.
--
-- How: while the phone is in hand, a render target of ours is put on the phone object and the app is drawn on it
-- with the same sprite call as the side menu (seen working in game on 24 Dec 2026). When the app closes, or the
-- phone is put away, the phone's own target is put back.
--
-- What the app can do is not written here: the one menu description (vcl_menu) feeds this screen and the side
-- menu, through the same small interface (info, action, toggle, submenu, menu, confirm, notify, close_all). The
-- menu also says what a row IS (ui.tag: a home, the balance, a message, a figure...), and this module turns that
-- into an app: four tabs at the bottom (Home, Estate, Inbox, More), cards, a sheet that slides up to ask a
-- question, a message that comes up above the tabs, pages that slide in. A menu without any tag is shown as plain
-- pages, without tabs. The tree is built again every second and after each action, so values stay live.
--
-- The game draws 360 pieces a frame at most, each letter being one: a frame of ours stays under Screen.BUDGET,
-- by drawing only what is in view and by stopping a list that would go over (the row the player is on is always
-- drawn, with what stands above it in view; a small arrow says that the list goes on below).
-- Logic and layout only: the game is reached through `port`, the drawing through `draw`.
-- Common subset of Luau and Lua 5.1. Tested outside the game.

local Screen = {}
Screen.__index = Screen

Screen.TARGET_W, Screen.TARGET_H = 690, 1206    -- pixels of the render target (portrait)
Screen.WIDE = 690           -- the layout is written for this width and scaled to the target
Screen.ASK = 12             -- lines of a question, at most: what goes with a home is said there, and the last lines count the most
Screen.BUDGET = 330         -- pieces a frame (the game holds 360 for all scripts drawn with this library)
Screen.GRACE = 0.35         -- seconds after opening during which the key that opened the app is ignored
Screen.REFRESH = 1          -- seconds between two rebuilds of the pages
Screen.TOAST = 4.5          -- seconds a message stays up
Screen.SLIDE = 0.16         -- seconds a page takes to slide in
Screen.POINTER_GAIN = 6000  -- how far the pointer travels on the glass for one radian of mouse turn (layout units);
                            -- 2600 was "too slow" in game on 24 Dec 2026
Screen.POINTER_EDGE = 0.7   -- frozen view only: the hidden camera is brought back level beyond this pitch
Screen.POINTER_DEAF = 8     -- ticks in a row with the camera away from its rest and not moving: the game did not
                            -- put it back, the pointer is given up
Screen.POINTER_TRACE = 96   -- ticks written to the log after the mouse is taken (what the camera did, for us to read)
Screen.POINTER_ON = "Mouse on. Click: open. Right click: back. Tab: release the mouse."
Screen.POINTER_OFF = "Mouse released."
Screen.POINTER_NONE = "The mouse cannot be used here."
Screen.REPEAT_AFTER, Screen.REPEAT_EVERY = 0.4, 0.12
Screen.PEEK = 48            -- how much of the next row stays in view past the chosen one (the mouse scrolls by it)
Screen.STIR = 1             -- layout units the pointer has to travel to count as moved: the angles of a camera at rest
                            -- change in their last digits at every tick (game's log of 27 Dec 2026)
Screen.HINTS = 3            -- openings of the app that begin with the keys, in a band under the title
Screen.REST = 3             -- seconds without a move after which the pointer leaves the glass
Screen.FADE = 0.4           -- seconds it takes to leave
Screen.HINT = "Arrows: move and change tab. Enter: open. Backspace: back."
Screen.PAD_HINT = "D-pad: move and change tab. A: open. B: back."
Screen.PAD_HINT_PS = "D-pad: move and change tab. Cross: open. Circle: back."

Screen.TABS = {
    { id = "home", label = "Home", title = "VICE COAST LIVING" },
    { id = "estate", label = "Estate", title = "Estate" },
    { id = "inbox", label = "Inbox", title = "Inbox" },
    { id = "more", label = "More", title = "More" },
}

-- Sunset palette: night purple, hot pink, orange, teal.
Screen.COLORS = {
    night = { 18, 9, 36, 1 }, panel = { 46, 26, 78, 1 }, raised = { 66, 38, 106, 1 }, bar = { 28, 14, 52, 1 },
    pink = { 255, 62, 150, 1 }, orange = { 255, 150, 70, 1 }, teal = { 70, 225, 215, 1 }, text = { 255, 246, 236, 1 },
    soft = { 186, 166, 214, 1 }, dark = { 20, 10, 38, 1 }, danger = { 255, 96, 96, 1 }, dim = { 8, 4, 16, 0.66 },
}

-- opts: port (see Ports.phone_screen, Ports.big_phone) ; draw (ui_kit_draw) ; build(ui) -> root menu ; log(text) ;
--       fit(text) -> text the game font can draw (optional) ; on_close(reason) (optional) ;
--       hint (the words said at the first openings) ; openings { get() -> n, set(n) } (how many there were, kept) ; mouse_first (the mouse is taken as the app opens) ;
--       gain() -> pointer travel for one radian of mouse turn ; no_pointer (what to say when Tab finds no mouse)
-- Whether the app may come up now, and what has to leave first: two things that read the same keys, or that both hold
-- the player, are never up together. o: passage(), editing(), menu(), close_menu(), seated(), stand().
function Screen.clear_way(o)
    if o.passage() then return false, "passage" end
    if o.editing() then return false, "editing" end
    if o.menu() then o.close_menu() end
    if o.seated() then o.stand() end
    return true
end

function Screen.new(opts, into)
    local self = setmetatable(into or {}, Screen)
    self.port, self.draw, self.build = opts.port, opts.draw, opts.build
    self.log = opts.log or function() end
    self.fit = opts.fit or function(t) return t end
    self.on_close = opts.on_close
    self.hint, self.mouse_first, self.gain, self.no_pointer = opts.hint, opts.mouse_first == true, opts.gain, opts.no_pointer
    self.surface, self.root, self.app = nil, nil, false
    self.tab, self.paths, self.sels = 1, { {}, {}, {}, {} }, { {}, {}, {}, {} }
    self.ask, self.toast, self.age, self.since, self.opened = nil, nil, 0, 0, 0
    self.openings, self.tip = opts.openings, nil
    self.held, self.hold_t = {}, {}
    self.fx, self.cur, self.scroll, self.want_scroll, self.pill = nil, nil, 0, 0, nil
    -- The mouse (optional): opts.pointer = { look() -> pitch, yaw of the game's camera in radians, lock() -> true
    -- when the view now stands still, hold(dt) every tick meanwhile, unlock(), recenter() }. VISE gives scripts no
    -- pointer position: the pointer is moved by how much the mouse turns the game's own, hidden, camera.
    self.pointer, self.ptr, self.zones = opts.pointer, nil, {}
    self.cost = 0
    self.ui = Screen.interface(self)
    return self
end

-- The side-menu library's interface, as far as vcl_menu uses it, plus `tag`.
function Screen.interface(self)
    local ui = {}
    function ui.info(label, value, opts)
        return { kind = "info", label = label, value = value, id = type(opts) == "table" and opts.id or nil }
    end
    -- A figure the player sets, as in the side menu: { min, max, step, value, format }, then fn(value, page).
    function ui.slider(label, o, fn)
        o = type(o) == "table" and o or {}
        local lo = tonumber(o.min) or 0
        return { kind = "slider", label = label, min = lo, max = tonumber(o.max) or 100, step = tonumber(o.step) or 1,
            value = tonumber(o.value) or lo, format = o.format, fn = fn or o.on_change, id = o.id }
    end
    function ui.action(label, fn) return { kind = "action", label = label, fn = fn } end
    function ui.toggle(label, value, fn) return { kind = "toggle", label = label, value = value == true, fn = fn } end
    function ui.submenu(label, menu) return { kind = "submenu", label = label, menu = menu } end
    function ui.menu(title, rows) return { title = title, rows = rows or {}, open = function() end } end
    function ui.tag(row, kind, data)
        if type(row) == "table" then row.tag, row.data = kind, data end
        return row
    end
    function ui.confirm(title, body, fn) self.ask = { title = title, body = body, fn = fn, sel = 2, t = 0 } end
    function ui.notify(text) self.toast = { text = tostring(text), left = self.TOAST, age = 0 } end
    -- Back to the first page of the tab, the selection staying on the row the player came through.
    -- Called when an operation ends, often a moment after the key: the pages are built again at the next tick.
    function ui.close_all()
        if #self.paths[self.tab] > 0 then self.fx, self.cur = { t = 0, dir = -1 }, nil end
        self.paths[self.tab] = {}
        self.sels[self.tab] = { self.sels[self.tab][1] }
        self.since = self.REFRESH
    end
    -- The same page, or so many pages up, with the figures of now: for what is bought or changed on a page he goes on with.
    function ui.stay(up)
        local path, sels = self.paths[self.tab], self.sels[self.tab]
        for _ = 1, math.min(up or 0, #path) do
            sels[#path + 1], path[#path] = nil, nil
            self.fx, self.cur = { t = 0, dir = -1 }, nil
        end
        self.since = self.REFRESH
    end
    function ui.busy() return self.surface ~= nil end
    return ui
end

function Screen:is_open() return self.surface ~= nil end

local APP_TAGS = { balance = true, property = true, portfolio = true, inbox = true, transactions = true, letting = true, guide = true, listings = true }

local function rebuild(self)
    local ok, root = pcall(self.build, self.ui)
    if ok and type(root) == "table" and type(root.rows) == "table" then
        self.root = root
        self.app = false
        for _, row in ipairs(root.rows) do
            if APP_TAGS[row.tag or ""] and type(row.data) == "table" then self.app = true end
        end
        if not self.app then self.tab = 1 end
    elseif not ok and self.said ~= tostring(root) then
        self.said = tostring(root)
        self.log("VCL|PHONE|SCREEN|build error|" .. self.said)
    end
    self.since = 0
end

-- What names a row from one rebuild to the next (labels change: "Inbox (2)", "Capri Villa - Rented").
local function key_of(row)
    if type(row.data) == "table" and row.data.key ~= nil then return tostring(row.data.key) end
    return tostring(row.kind) .. ":" .. tostring(row.label)
end

-- The rows a tab starts with.
local function tab_rows(self, tab)
    local root = self.root or { rows = {} }
    if not self.app then return root.rows end
    local id, out = Screen.TABS[tab].id, {}
    if id == "home" then
        for _, row in ipairs(root.rows) do              -- the next step of the Guide, while it has one
            if row.tag == "guide" and type(row.data) == "table" and row.data.next then out[1] = row end
        end
        for pass = 1, 2 do                              -- the player's homes first, then what is for sale
            for _, row in ipairs(root.rows) do          -- the furnished ones at the head of these
                if pass == 2 and row.tag == "listings" and type(row.data) == "table" then out[#out + 1] = row end
            end
            for _, row in ipairs(root.rows) do
                if row.tag == "property" and type(row.data) == "table" and (row.data.owned == true) == (pass == 1) then
                    out[#out + 1] = row
                end
            end
        end
        return out
    end
    for _, row in ipairs(root.rows) do
        local t = row.tag
        if id == "estate" then
            if t == "portfolio" or t == "transactions" or t == "letting" then out[#out + 1] = row end
        elseif id == "inbox" then
            if t == "inbox" and type(row.menu) == "table" then
                for _, m in ipairs(row.menu.rows) do out[#out + 1] = m end
            end
        elseif t == "guide" and type(row.data) == "table" then
            table.insert(out, 1, row)                   -- always there, whether it speaks or not
        elseif not APP_TAGS[t or ""] then
            out[#out + 1] = row
        end
    end
    return out
end

local function tagged(self, tag)
    for _, row in ipairs(self.root and self.root.rows or {}) do
        if row.tag == tag and type(row.data) == "table" then return row end
    end
    return nil
end

-- The page shown: the tab's first page, or the page reached through its path. A path that no longer exists is
-- cut short. page.rows: what can be walked through with the keys.
function Screen:page()
    local tab = self.tab
    local path, sels = self.paths[tab], self.sels[tab]
    local page = { title = self.app and Screen.TABS[tab].title or string.upper(tostring(self.root and self.root.title or "")),
        rows = tab_rows(self, tab), first = true }
    for i, key in ipairs(path) do
        local found
        for _, row in ipairs(page.rows) do
            if row.kind == "submenu" and type(row.menu) == "table" and key_of(row) == key then found = row break end
        end
        if not found then
            for j = #path, i, -1 do
                path[j] = nil
                sels[j + 1] = nil
            end
            break
        end
        page = { title = tostring(found.menu.title or ""), rows = found.menu.rows, owner = found }
    end
    -- A home's page opens with a header that already says its status, price and district.
    if page.owner and page.owner.tag == "property" and type(page.owner.data) == "table" then
        local rows = {}
        for _, row in ipairs(page.rows) do
            if row.tag ~= "hero" then rows[#rows + 1] = row end
        end
        page.rows, page.hero = rows, page.owner.data
    end
    local depth = #path + 1
    local n = #page.rows
    local sel = sels[depth] or 1
    if sel > n then sel = n end
    if sel < 1 then sel = 1 end
    sels[depth] = sel
    page.sel, page.depth, page.count = sel, depth, n
    return page, sel, depth
end

-- Takes the glass of the phone in hand. False when there is no phone or the game refuses.
function Screen:open()
    if self.surface then return true end
    local port = self.port
    local ok, entity = pcall(port.find)
    if not ok or not entity then
        self.log("VCL|PHONE|SCREEN|no phone in hand")
        return false
    end
    local ok2, surface = pcall(port.attach, entity, Screen.TARGET_W, Screen.TARGET_H)
    if not ok2 or type(surface) ~= "table" then
        self.log("VCL|PHONE|SCREEN|refused|" .. tostring(surface))
        return false
    end
    self.surface, self.age, self.ask, self.toast, self.tip = surface, 0, nil, nil, nil
    self.tab, self.paths, self.sels = 1, { {}, {}, {}, {} }, { {}, {}, {}, {} }
    self.held, self.hold_t, self.zones = {}, {}, {}
    self.fx, self.cur, self.scroll, self.want_scroll, self.pill = { t = 0, dir = 0 }, nil, 0, 0, nil
    self.rest_sel = nil
    if port.claim then pcall(port.claim, true) end
    rebuild(self)
    -- The keys, said the first times the app is opened. In a band of its own: as a message it lay for seconds over the very
    -- rows a new player looks for (seen in game on 27 Dec 2026: "For sale" on Home, "Renovations" on Estate).
    local kept = self.openings
    if kept then
        local okN, n = pcall(kept.get)
        if okN and type(n) == "number" then self.opened = math.max(self.opened, n) end
    end
    if self.opened < Screen.HINTS then
        self.opened = self.opened + 1
        if kept then pcall(kept.set, self.opened) end
        self.tip = { text = self.hint or Screen.HINT, left = Screen.TOAST, age = 0 }
    end
    self.take = self.mouse_first
    self.log("VCL|PHONE|SCREEN|open")
    return true
end

-- The same words with the buttons of a pad, once one of them is pressed; nil: no pad in use. (A key that also arrives as the
-- button of a pad is a key: see vcl_interiors_app.) Asked only while the words are on the screen.
function Screen.pad_words(input)
    input = input or vise and vise.input
    if not input or not input.pad_is_down then return nil end
    local on = false
    for _, b in ipairs({ "DPAD_UP", "DPAD_DOWN", "DPAD_LEFT", "DPAD_RIGHT", "A", "B" }) do on = on or input.pad_is_down(b) == true end
    if not on then return nil end
    for vk = 8, 105 do
        if input.is_down and input.is_down(vk) == true then return nil end
    end
    local kind = input.pad_type and input.pad_type()
    return (kind == "dualsense" or kind == "dualshock") and Screen.PAD_HINT_PS or Screen.PAD_HINT
end

-- Straight to a page: the id of a tab, then the keys of the rows that lead there. Whatever does not exist is left out.
function Screen:go(tab, path)
    if not self.surface or not self.app then return false end
    for i, t in ipairs(Screen.TABS) do
        if t.id == tab then
            self.tab, self.paths[i], self.sels[i], self.touched = i, {}, {}, true
            for k, key in ipairs(path or {}) do self.paths[i][k] = key end
            self:page()
            return true
        end
    end
    return false
end

-- What the game's camera did, tick by tick, for the first moments after the mouse is taken: two figures and a
-- mark a tick, twelve ticks a line. Read after a session to know why a pointer did or did not move.
local function trace_flush(self, t)
    if not t.buf or #t.buf == 0 then return end
    self.log("VCL|PHONE|SCREEN|ptrace|" .. t.way .. "|" .. (t.n - #t.buf + 1) .. "|" .. table.concat(t.buf, ";"))
    t.buf = {}
end
local function trace(self, t, a, b, mark)
    if t.n >= Screen.POINTER_TRACE then return end
    t.n = t.n + 1
    t.buf[#t.buf + 1] = string.format("%.4f,%.4f,%d", a, b, mark)
    if #t.buf >= 12 or t.n >= Screen.POINTER_TRACE then trace_flush(self, t) end
end

local function pointer_off(self)
    local t = self.ptr
    if not t then return false end
    trace_flush(self, t)
    self.log(string.format("VCL|PHONE|SCREEN|pointer|off|%s|ticks=%d|cuts=%d|travel=%.3f|at=%d,%d", t.way, t.ticks, t.all_cuts, t.travel, t.x, t.y))
    self.ptr = nil
    if t.locked and self.pointer and self.pointer.unlock then pcall(self.pointer.unlock) end
    return true
end

local function pointer_on(self)
    local p = self.pointer
    if type(p) ~= "table" then return false end
    -- PINNED camera (when the port can read and set where the game's camera looks). The mouse turns the game's
    -- camera; each tick that turn is read, moves the pointer, and the camera is put back where it stood. The view
    -- therefore stays still by itself: no camera of ours, so the phone stays sharp (a frozen script camera blurred
    -- it, seen in game on 24 Dec 2026), and the game has nothing to bring back when the mouse rests (that return
    -- carried the pointer to the middle). Measured in game the same day: the "cut" call moves the camera by the
    -- next tick, both angles are radians, heading turns as the yaw does.
    local function start(o)
        o.x, o.y, o.moved, o.n, o.buf, o.ticks, o.all_cuts, o.travel = Screen.WIDE / 2, 600, false, 0, {}, 0, 0, 0
        o.mx, o.my = o.x, o.y           -- where the pointer was when it last counted as moved
        o.still = 0                     -- seconds since then
        self.ptr = o
        return true
    end
    -- The player may prefer the MOVING view (p.mode() == "free", a setting of the app): nothing holds the game's
    -- camera, the view turns behind the phone and the pointer follows that turn. For a game where the pinned
    -- camera does not let the mouse through (said in game on 24 Dec 2026: "the cursor does not work").
    local free = p.mode ~= nil and p.mode() == "free"
    if not free and p.rel and p.cut then
        local ok, h, r = pcall(p.rel)
        if ok and type(h) == "number" and type(r) == "number" then
            return start({ way = "pin", pin = { h = h, p = r }, deaf = 0, turn = 0, told = 0, cuts = 0 })
        end
    end
    if not p.look then return false end
    local ok, lp, ly = pcall(p.look)
    if not ok or type(lp) ~= "number" or type(ly) ~= "number" then return false end
    if free then return start({ way = "free", lp = lp, ly = ly, skip = 1, tries = 0 }) end
    -- Without the pinned camera: the view is frozen with a camera of ours and the turn of the hidden camera is followed.
    if not p.lock then return false end
    local ok2, locked = pcall(p.lock)
    if not ok2 or locked ~= true then return false end
    return start({ way = "lock", locked = true, lp = lp, ly = ly, skip = 1, tries = 0 })
end

function Screen:close(reason)
    local surface = self.surface
    if not surface then return end
    self.surface, self.root, self.laid = nil, nil, nil          -- (its pages are made again when it opens: 0.15 MiB)
    pointer_off(self)
    self.cool = 0.4     -- the game's phone keys stay off a moment more: the key that closed us is still down
    pcall(self.port.detach, surface)
    if self.port.claim then pcall(self.port.claim, false) end
    self.ask = nil
    self.log("VCL|PHONE|SCREEN|close|" .. tostring(reason))
    if self.on_close then pcall(self.on_close, reason) end
end

local function turn(self, dir)
    self.fx, self.cur, self.want_cur, self.scroll, self.want_scroll = { t = 0, dir = dir }, nil, nil, 0, 0
    self.rest_sel = nil
end

-- A page where a figure is being set is left alone by the rebuilds: built again, it would forget what was set.
local function setting(self)
    local page = self:page()
    for _, row in ipairs(page.rows) do
        if row.kind == "slider" then return true end
    end
    return false
end

-- One step on a figure. Its function gets the value and the page, where it finds the rows it named (as in the
-- side menu), to write the figures that follow.
local function slide(self, page, row, by, wrap)
    local lo, hi, step = row.min, row.max, row.step
    if step <= 0 then step = 1 end
    local v = row.value + by * step
    if v > hi + step / 1000 then v = wrap and lo or hi end
    if v < lo - step / 1000 then v = lo end
    v = lo + math.floor((v - lo) / step + 0.5) * step
    if v > hi then v = hi end
    if v == row.value then return end
    row.value = v
    if type(row.fn) ~= "function" then return end
    local shown = { get = function(_, id)
        for _, r in ipairs(page.rows) do
            if r.id ~= nil and r.id == id then return r end
        end
        return nil
    end }
    local ok, err = pcall(row.fn, v, shown, row)
    if not ok then self.log("VCL|PHONE|SCREEN|action error|" .. tostring(err)) end
    for _, r in ipairs(page.rows) do            -- the side menu keeps the words of such a row in .text
        if r.kind == "info" and r.text ~= nil then r.value, r.text = r.text, nil end
    end
end

local function act(self)
    if self.ask then
        local a = self.ask
        self.ask = nil
        local ok, err = pcall(a.fn, a.sel == 1)
        if not ok then self.log("VCL|PHONE|SCREEN|action error|" .. tostring(err)) end
        if not setting(self) then rebuild(self) end
        return
    end
    local page, sel = self:page()
    local row = page.rows[sel]
    if not row then return end
    -- Enter on words (most pages open on them) did nothing: it goes to the button under them (seen in game on 30 Dec 2026).
    if row.kind == "info" then
        for i = sel + 1, #page.rows do
            if page.rows[i].kind ~= "info" then self.sels[self.tab][#self.paths[self.tab] + 1] = i break end
        end
        return
    end
    if row.kind == "submenu" then
        local path = self.paths[self.tab]
        path[#path + 1] = key_of(row)
        return turn(self, 1)
    end
    if row.kind == "slider" then return slide(self, page, row, 1, true) end      -- Enter, or a click: one step up
    if row.kind == "action" or row.kind == "toggle" then
        local ok, err
        if row.kind == "toggle" then
            row.value = not row.value
            ok, err = pcall(row.fn, row.value)
        else
            ok, err = pcall(row.fn)
        end
        if not ok then self.log("VCL|PHONE|SCREEN|action error|" .. tostring(err)) end
        if self.surface and not setting(self) then rebuild(self) end
    end
end

local function move(self, by)
    if self.ask then
        self.ask.sel = self.ask.sel == 1 and 2 or 1
        return
    end
    local page, sel, depth = self:page()
    local n = #page.rows
    if n == 0 then return end
    local to = ((sel - 1 + by) % n) + 1
    -- Plain information that is read without moving the list is passed over in one press: six presses led from the top
    -- of a building's page to its first button (seen in game on 27 Dec 2026). Information out of view is still
    -- gone through line by line: that is how the list moves to it.
    if page.rows[to].kind == "info" and to == sel + by then
        local plain = {}
        for _, z in ipairs(self.zones or {}) do
            if z.kind == "row" and not z.cut and not z.unseen then plain[z.row] = true end
        end
        local i = to
        while page.rows[i] and page.rows[i].kind == "info" and plain[i] do i = i + by end
        if page.rows[i] then
            if page.rows[i].kind ~= "info" and plain[i] then to = i end
        elseif i < 1 then
            to = n                          -- nothing to press above: round to the end, as from the first line
        end
    end
    self.sels[self.tab][depth] = to
end

local function back(self)
    if self.ask then
        local a = self.ask
        self.ask = nil
        pcall(a.fn, false)
        return
    end
    local path = self.paths[self.tab]
    if #path > 0 then
        self.sels[self.tab][#path + 1] = nil
        path[#path] = nil
        return turn(self, -1)
    end
    self:close("back")
end

-- Left and right: the other answer of a question, one step on a figure, else the next tab, from ANY page (asked
-- in game on 24 Dec 2026: "to change tab you have to be on the first page, otherwise the switch does not work").
-- Each tab keeps the page it was on. Without tabs (a plain menu), left goes back from a page as before.
local function side(self, by)
    if self.ask then
        self.ask.sel = self.ask.sel == 1 and 2 or 1
        return
    end
    local page, sel = self:page()
    local row = page.rows[sel]
    if row and row.kind == "slider" then return slide(self, page, row, by, false) end
    if not self.app then
        if by < 0 and #self.paths[self.tab] > 0 then back(self) end
        return
    end
    self.tab = ((self.tab - 1 + by) % #Screen.TABS) + 1
    turn(self, by)
    self.log("VCL|PHONE|SCREEN|tab|" .. tostring(Screen.TABS[self.tab].id) .. "|keys")
end

-- The row, tab or answer under a point of the glass (layout units), from the zones of the last frame drawn.
local function zone_at(self, x, y)
    for _, z in ipairs(self.zones or {}) do
        if x >= z.x and x < z.x + z.w and y >= z.y and y < z.y + z.h then return z end
    end
    return nil
end

-- Whether the pointer has really moved since the last time it had. A camera at rest is never read twice quite the
-- same: taken for a move, that chose the row under the pointer again at every tick, against the arrows.
local function stirred(t)
    if math.abs(t.x - t.mx) + math.abs(t.y - t.my) < Screen.STIR then return false end
    t.mx, t.my = t.x, t.y
    return true
end

-- The mouse turns the game's camera; that turn moves the pointer over the glass.
local function follow(self, dt)
    local t, p = self.ptr, self.pointer
    local gain = Screen.POINTER_GAIN
    if type(self.gain) == "function" then
        local ok, g = pcall(self.gain)
        if ok and type(g) == "number" and g > 0 then gain = g end
    end
    t.moved = false
    t.ticks = t.ticks + 1
    if t.pin then
        local ok, h, r = pcall(p.rel)
        if not ok or type(h) ~= "number" or type(r) ~= "number" then return end
        local dh, dr = h - t.pin.h, r - t.pin.p
        if dh > math.pi then dh = dh - 2 * math.pi elseif dh < -math.pi then dh = dh + 2 * math.pi end
        trace(self, t, dh, dr, (dh ~= 0 or dr ~= 0) and 1 or 0)
        t.travel = t.travel + math.abs(dh) + math.abs(dr)
        if dh ~= 0 or dr ~= 0 then
            -- The very same offset tick after tick, before the camera was ever seen back at its rest: it is not
            -- being put back, and the mouse is still.
            if not t.obeyed and t.last_h == dh and t.last_r == dr then t.deaf = t.deaf + 1 else t.deaf = 0 end
            t.last_h, t.last_r = dh, dr
            if t.deaf >= Screen.POINTER_DEAF then
                self.log("VCL|PHONE|SCREEN|pointer|deaf")
                self.ptr = nil
                self.toast = { text = self.no_pointer or Screen.POINTER_NONE, left = Screen.TOAST, age = 0 }
                return
            end
            t.x = math.max(0, math.min(Screen.WIDE, t.x - dh * gain))
            t.y = math.max(0, math.min(t.max or Screen.TARGET_H, t.y - dr * gain))
            t.moved = stirred(t)
            t.turn = t.turn + math.abs(dh) + math.abs(dr)
            pcall(p.cut, t.pin.h, t.pin.p)
            t.cuts, t.sent, t.all_cuts = t.cuts + 1, true, t.all_cuts + 1
        else
            if t.sent then t.obeyed = true end      -- sent back, and found there: the game obeys
            t.deaf, t.last_h, t.last_r = 0, nil, nil
        end
        -- One line every five seconds, for the log to tell what the camera did.
        t.told = t.told + (dt or 0)
        if t.told >= 5 then
            t.told = 0
            self.log(string.format("VCL|PHONE|SCREEN|pointer|pin|cuts=%d|turn=%.3f|at=%d,%d", t.cuts, t.turn, t.x, t.y))
            t.turn, t.cuts = 0, 0
        end
        return
    end
    if t.locked and p.hold then pcall(p.hold, dt) end
    local ok, lp, ly = pcall(p.look)
    if not ok or type(lp) ~= "number" or type(ly) ~= "number" then return end
    local dp, dy = lp - t.lp, ly - t.ly
    if dy > math.pi then dy = dy - 2 * math.pi elseif dy < -math.pi then dy = dy + 2 * math.pi end
    t.lp, t.ly = lp, ly
    trace(self, t, dy, dp, t.skip > 0 and 2 or 0)
    if t.skip > 0 then
        t.skip = t.skip - 1         -- the hidden camera was just put back level: that jump is not the mouse
        return
    end
    if dp ~= 0 or dy ~= 0 then
        t.x = math.max(0, math.min(Screen.WIDE, t.x - dy * gain))
        t.y = math.max(0, math.min(t.max or Screen.TARGET_H, t.y - dp * gain))
        t.moved = stirred(t)
        t.travel = t.travel + math.abs(dp) + math.abs(dy)
    end
    -- Given up after three tries without effect: the pointer then stops at that height until the mouse comes back.
    if math.abs(lp) > Screen.POINTER_EDGE and p.recenter and t.tries < 3 then
        if t.asked and math.abs(lp) >= math.abs(t.asked) - 0.05 then t.tries = t.tries + 1 else t.tries = 0 end
        t.asked = lp
        pcall(p.recenter)
        t.skip, t.all_cuts = 2, t.all_cuts + 1
    elseif math.abs(lp) <= Screen.POINTER_EDGE then
        t.asked = nil
    end
end

-- A button just pressed, or held long enough to repeat (up and down only). `tapped` (optional) tells of a press
-- the game saw between two ticks: a short tap is then never lost.
local function pressed(self, down, button, dt, repeats, tapped)
    local now = down(button) == true
    local was = self.held[button] == true
    -- Asked every tick, so that a press already counted below is not told again later.
    local tap = tapped ~= nil and tapped(button) == true
    self.held[button] = now
    if not now then
        self.hold_t[button] = nil
        return tap and not was
    end
    if not was then
        self.hold_t[button] = 0
        return true
    end
    if not repeats then return false end
    local t = (self.hold_t[button] or 0) + dt
    if t >= Screen.REPEAT_AFTER + Screen.REPEAT_EVERY then
        self.hold_t[button] = Screen.REPEAT_AFTER
        return true
    end
    self.hold_t[button] = t
    return false
end

-- ---------------------------------------------------------------------------------------------------------
-- Layout. Everything below is written for a screen 690 wide and scaled to the target when it is emitted.
-- ---------------------------------------------------------------------------------------------------------

local function ease(t)
    if t <= 0 then return 0 end
    if t >= 1 then return 1 end
    local u = 1 - t
    return 1 - u * u * u
end

local function glyphs(s)
    local n = 0
    for _ in string.gmatch(s, "%S") do n = n + 1 end
    return n
end

-- Words wrapped on at most `max` lines of `n` letters; the last one is cut when the text is longer. fits: how much of a line goes on the
-- screen, 1 for all of it, by the true width of its letters. n is only their mean: a line of wide ones ran under the bar on the right (seen on 30 Dec 2026).
local function wrap(s, n, max, fits)
    local lines, line = {}, ""
    -- A line that is done. What does not fit is given back, for the next one. (Measured once a line, and only when it is nearly full:
    -- a measure for each word cost more than the game gives a script for a frame, on a long page.)
    local function keep(l)
        local rest = nil
        while fits and (rest or #l > n * 0.85) do
            local most = math.floor(#l * fits(l))           -- (what of it goes on the line, were all its letters alike)
            if most >= #l then break end
            local cut = l
            while #cut > most do
                local a = string.match(cut, "^(.+) %S+$")
                if not a then break end
                cut = a
            end
            if cut == l then break end
            l, rest = cut, string.sub(l, #cut + 2) .. (rest and " " .. rest or "")
        end
        lines[#lines + 1] = l
        return rest
    end
    for part in string.gmatch(tostring(s) .. "\n", "(.-)\n") do
        for word in string.gmatch(part, "%S+") do
            if line == "" then
                line = word
            elseif #line + 1 + #word <= n then
                line = line .. " " .. word
            else
                local rest = keep(line)
                line = rest and rest .. " " .. word or word
            end
        end
        while line and line ~= "" do line = keep(line) end
        line = ""
    end
    if #lines > max then
        lines[max] = lines[max] .. " " .. lines[max + 1]
        for i = #lines, max + 1, -1 do lines[i] = nil end
    end
    for i, l in ipairs(lines) do
        if #l > n then lines[i] = string.sub(l, 1, math.max(1, n - 2)) .. ".." end
    end
    return lines
end

local TONES = { danger = "danger", primary = "teal" }

-- The blocks of a page, from top to bottom. A block: { h, row = index among page.rows (when it can be walked
-- to), quiet (plain information: a thin mark instead of the cursor), tone, bg(x, y, w), fg(x, y, w, on) }.
-- P holds the drawing calls and the text measures.
local function blocks_of(self, page, P)
    local C = Screen.COLORS
    local list = {}
    local function add(b) list[#list + 1] = b end
    local tab = Screen.TABS[self.tab].id
    local first = page.first and self.app

    -- Written smaller before it is cut.
    local function size_of(text, room, face, big, small) return P.width(text, big, face) <= room and big or small end
    local function card(i, title, line, dot)
        add({ h = 138, row = i,
            bg = function(x, y, w) P.rect(x, y, w, 138, C.panel) end,
            fg = function(x, y, w, on)
                local size = size_of(tostring(title), w - 96, "bold", 32, 26)
                P.text(P.fit(title, w - 96, size, "bold"), x + 26, y + (size == 32 and 22 or 25), size, C.text, { face = "bold" })
                local tx = x + 26
                if dot then
                    P.shape("circle", x + 26, y + 90, 18, 18, on and C.text or dot)
                    tx = x + 56
                end
                local small = size_of(tostring(line), w - 124, nil, 27, 23)
                P.text(P.fit(line, w - 124, small), tx, y + (small == 27 and 80 or 82), small, on and C.text or C.soft)
                P.shape("chevron_right", x + w - 48, y + 50, 24, 38, on and C.text or C.teal)
            end })
    end
    -- A row that leads to a page and says a word of it (its `detail`, as at the foot of the side menu): a card. What is too long for a
    -- card is written on two lines.
    local function detail_row(i, row)
        local function lines_of(text, room, size, face)
            return P.width(text, size, face) > room and P.lines(text, room, size, face, 2) or { text }
        end
        local a, b = lines_of(row.label, P.wide - 96, 26, "bold"), lines_of(row.detail, P.wide - 124, 23)
        if #a + #b == 2 then return card(i, row.label, row.detail) end
        local h = 74 + 36 * #a + 32 * (#b - 1)
        add({ h = h, row = i,
            bg = function(x, y, w) P.rect(x, y, w, h, C.panel) end,
            fg = function(x, y, w, on)
                for n, l in ipairs(a) do P.text(l, x + 26, y + 22 + (n - 1) * 36, 26, C.text, { face = "bold" }) end
                for n, l in ipairs(b) do P.text(l, x + 26, y + 30 + 36 * #a + (n - 1) * 32, 23, on and C.text or C.soft) end
                P.shape("chevron_right", x + w - 48, y + h / 2 - 19, 24, 38, on and C.text or C.teal)
            end })
    end
    local function line_row(i, row)
        local label = row.tag == "portfolio" and "All figures" or tostring(row.label)
        local tone = TONES[row.tag or ""]
        -- Too long even smaller: on two lines (a price at its end was cut off).
        local act = row.kind == "action"
        local small, face, room = act and 25 or 27, act and "bold" or nil, P.wide - (act and 36 or 100)
        local two = P.width(label, small, face) > room and P.lines(label, room, small, face, 2) or nil
        if two and #two < 2 then two = nil end
        add({ h = two and 112 or 94, row = i, tone = tone,
            bg = function(x, y, w) P.rect(x, y, w, two and 112 or 94, C.panel) end,
            fg = function(x, y, w, on)
                local c = C.text
                if tone and not on then c = C[tone] end
                if tone == "teal" and on then c = C.dark end
                if two then
                    for n, l in ipairs(two) do
                        P.text(l, act and x + w / 2 or x + 26, y + 22 + (n - 1) * 36, small, c, { face = face, align = act and "center" or nil })
                    end
                    if not act then P.shape("chevron_right", x + w - 48, y + 37, 24, 38, on and C.text or C.teal) end
                elseif act then
                    -- A long action is written smaller before it is cut.
                    local size = P.width(label, 29, "bold") <= w - 36 and 29 or 25
                    P.text(P.fit(label, w - 30, size, "bold"), x + w / 2, y + (size == 29 and 28 or 31), size, c, { face = "bold", align = "center" })
                else
                    local size = size_of(label, w - 100, nil, 30, 27)
                    P.text(P.fit(label, w - 100, size), x + 26, y + (size == 30 and 28 or 30), size, c)
                    P.shape("chevron_right", x + w - 48, y + 28, 24, 38, on and C.text or C.teal)
                end
            end })
    end
    local function toggle_row(i, row)
        add({ h = 94, row = i,
            bg = function(x, y, w) P.rect(x, y, w, 94, C.panel) end,
            fg = function(x, y, w, on)
                P.text(P.fit(row.label, w - 170, 30), x + 26, y + 28, 30, C.text)
                P.round(x + w - 122, y + 23, 96, 48, 24, row.value and C.teal or C.night)
                P.shape("circle", x + w - 122 + (row.value and 52 or 4), y + 27, 40, 40, row.value and C.dark or C.soft)
            end })
    end
    local function slider_row(i, row)
        local value = string.format(type(row.format) == "string" and row.format or "%g", row.value)
        add({ h = 94, row = i,
            bg = function(x, y, w) P.rect(x, y, w, 94, C.panel) end,
            fg = function(x, y, w, on)
                P.text(P.fit(row.label, w - 300, 30), x + 26, y + 28, 30, C.text)
                P.round(x + w - 256, y + 23, 230, 48, 24, C.night)
                P.shape("chevron_left", x + w - 240, y + 30, 22, 34, on and C.text or C.teal)
                P.text(value, x + w - 141, y + 32, 28, C.text, { align = "center" })
                P.shape("chevron_right", x + w - 64, y + 30, 22, 34, on and C.text or C.teal)
            end })
    end
    local function info_row(i, row)
        local value = tostring(row.value)
        local lines = P.lines(value, P.wide - 30, 29, nil, 4)
        if #lines == 0 then lines = { "-" } end
        add({ h = 46 + 38 * #lines, row = i, quiet = true,
            fg = function(x, y, w)
                P.text(P.fit(row.label, w - 20, 24), x + 10, y + 2, 24, C.soft)
                for n, l in ipairs(lines) do P.text(l, x + 10, y + 38 * n - 4, 29, C.text) end
            end })
    end
    local function tx_row(i, row)
        local d = row.data
        add({ h = 108, row = i, quiet = true,
            fg = function(x, y, w)
                P.text(P.fit(d.what, w * 0.5, 29, "bold"), x + 10, y + 10, 29, C.text, { face = "bold" })
                P.text((d.plus and "+ " or "- ") .. tostring(d.amount), x + w - 10, y + 10, 29, d.plus and C.teal or C.text, { align = "right" })
                P.text(P.fit(d.name, w - 30, 25), x + 10, y + 54, 25, C.soft)
            end })
    end
    local function message(i, row)
        local d = row.data
        local sev = tonumber(d.severity) or 1
        card(i, d.title or row.label, (d.home or "") .. (d.note and ": " .. d.note or ""), sev >= 3 and C.danger or (sev == 2 and C.orange or C.teal))
    end
    local function generic(i, row)
        local d = type(row.data) == "table" and row.data or nil
        if row.kind == "toggle" then return toggle_row(i, row) end
        if row.kind == "slider" then return slider_row(i, row) end
        if row.kind == "info" then
            if row.tag == "tx" and d then return tx_row(i, row) end
            return info_row(i, row)
        end
        if row.tag == "message" and d then return message(i, row) end
        if row.tag == "listing" and d then
            return add({ h = 172, row = i,
                bg = function(x, y, w) P.rect(x, y, w, 172, C.panel) end,
                fg = function(x, y, w, on)
                    P.text(P.fit(d.name, w - 96, 32, "bold"), x + 26, y + 20, 32, C.text, { face = "bold" })
                    P.text(P.fit(d.line, w - 96, 26), x + 26, y + 72, 26, on and C.text or C.soft)
                    P.text(P.fit(d.price, w - 96, 28, "bold"), x + 26, y + 116, 28, on and C.text or C.orange, { face = "bold" })
                    P.shape("chevron_right", x + w - 48, y + 67, 24, 38, on and C.text or C.teal)
                end })
        end
        if row.tag == "building" and d then
            local units = tonumber(d.units) or 0
            local state = d.verified and "Checked" or (d.method == "remote" and "Home at its door"
                or d.method == "unsupported" and "Marked not usable" or "Not checked yet")
            local line = state .. " - "
                .. (units > 0 and (units .. (units > 1 and " apartments" or " apartment")) or "empty")
            return card(i, d.name, line, (d.verified or d.method == "remote") and C.teal
                or (d.method == "unsupported" and C.danger or C.orange))
        end
        if row.kind == "submenu" and type(row.detail) == "string" and row.detail ~= "" then return detail_row(i, row) end
        return line_row(i, row)
    end
    local function section(label)
        add({ h = 42, title = label, fg = function(x, y) P.text(label, x + 4, y + 10, 24, C.soft, { tracking = 2 }) end })
    end

    if first and tab == "home" then
        local balance = tagged(self, "balance")
        local homes, let = 0, 0
        for _, row in ipairs(page.rows) do
            if row.data.owned then homes = homes + 1 end
            if row.data.rented then let = let + 1 end
        end
        add({ h = 208,
            bg = function(x, y, w)
                P.round(x, y, w, 208, 26, C.raised)
                P.rect(x + 28, y + 146, 60, 5, C.pink)
            end,
            fg = function(x, y, w)
                P.text("BUCKME BALANCE", x + 28, y + 24, 24, C.soft, { tracking = 2 })
                P.text(P.fit(balance and tostring(balance.data.text) or "-", w - 56, 60, "bold"), x + 28, y + 62, 60, C.text, { face = "bold" })
                local line = homes == 0 and "No home yet" or (homes .. (homes > 1 and " homes" or " home") .. (let > 0 and (" - " .. let .. " rented") or ""))
                P.text(line, x + 28, y + 160, 27, C.teal)
            end })
        local said
        for i, row in ipairs(page.rows) do
            local d = row.data
            local step = row.tag == "guide"
            local head = d.owned and "YOUR HOMES" or "FOR SALE"
            if head ~= said and not step then
                said = head
                section(head)
            end
            local line, dot
            if row.tag == "listings" then
                line, dot = "Ready to live in, furniture included", C.orange
            elseif step then
                line, dot = tostring(d.next), C.pink
            elseif d.rented then
                line = "Rented" .. (d.paused and " - rent on hold" or (d.next_min and (" - rent in " .. d.next_min .. " min") or ""))
                dot = C.orange
            elseif d.seeking then
                line, dot = "Looking for a tenant", C.pink
            elseif d.owned then
                line, dot = d.locked and "Yours - locked" or "Yours", C.teal
            else
                line, dot = "For sale - " .. tostring(d.amount), C.soft
            end
            card(i, step and "Guide: next step" or row.tag == "listings" and row.label or d.name, line, dot)
        end
        if not said then section("NOTHING FOR SALE RIGHT NOW") end
    elseif first and tab == "estate" then
        local row = tagged(self, "portfolio")
        local f = row and type(row.data.figures) == "table" and row.data.figures or nil
        if f then
            local function money(n)
                local s = tostring(math.floor(math.abs(n)))
                local out = string.reverse((string.gsub(string.reverse(s), "(%d%d%d)", "%1 ")))
                if string.sub(out, 1, 1) == " " then out = string.sub(out, 2) end
                return (n < 0 and "- " or "") .. out .. " $"
            end
            local tiles = {
                { tostring(f.homes), f.homes == 1 and "home" or "homes", C.pink },
                { f.let .. " / " .. f.homes, "rented (" .. f.occupancy .. " %)", C.orange, f.homes > 0 and f.let / f.homes or 0 },
                { money(f.paid), "paid", C.teal },
                { money(f.resale), "resale estimate", C.teal },
            }
            if row.data.rentals then
                tiles[#tiles + 1] = { money(f.per_period), "rent / " .. tostring(row.data.minutes) .. " min", C.orange }
                tiles[#tiles + 1] = { money(f.net), "net rental result", f.net < 0 and C.danger or C.pink }
            end
            for k = 1, #tiles, 2 do
                local function each(fn, x, w)
                    local tw = (w - 14) / 2
                    for j = 0, 1 do
                        if tiles[k + j] then fn(tiles[k + j], x + j * (tw + 14), tw) end
                    end
                end
                add({ h = 146,
                    bg = function(x, y, w)
                        each(function(t, tx, tw)
                            P.rect(tx, y, tw, 146, C.panel)
                            P.rect(tx, y, tw, 5, t[3])
                            if t[4] then
                                P.rect(tx + 22, y + 124, tw - 44, 6, C.night)
                                if t[4] > 0 then P.rect(tx + 22, y + 124, (tw - 44) * math.min(1, t[4]), 6, t[3]) end
                            end
                        end, x, w)
                    end,
                    fg = function(x, y, w)
                        each(function(t, tx, tw)
                            P.text(P.fit(t[1], tw - 40, 36, "bold"), tx + 22, y + 24, 36, C.text, { face = "bold" })
                            P.text(P.fit(t[2], tw - 40, 24), tx + 22, y + 78, 24, C.soft)
                        end, x, w)
                    end })
            end
            if f.next_due then
                local line = "Next rent: " .. tostring(f.next_name) .. " in " .. math.max(1, math.ceil(f.next_due / 60)) .. " min"
                add({ h = 44, fg = function(x, y, w)
                    local size = size_of(line, w - 20, nil, 26, 22)
                    P.text(P.fit(line, w - 20, size), x + 4, y + 6, size, C.soft)
                end })
            end
        end
        for i, r in ipairs(page.rows) do line_row(i, r) end
    elseif first and tab == "inbox" then
        if #page.rows == 0 then
            add({ h = 420, fg = function(x, y, w)
                P.shape("check", x + w / 2 - 50, y + 110, 100, 100, C.teal)
                P.text("All quiet", x + w / 2, y + 240, 36, C.text, { face = "bold", align = "center" })
                P.text("No message from your tenants.", x + w / 2, y + 296, 27, C.soft, { align = "center" })
            end })
        end
        for i, row in ipairs(page.rows) do generic(i, row) end
    else
        if page.hero then
            local d = page.hero
            local chip = d.rented and C.orange or (d.seeking and C.pink or (d.owned and C.teal or C.soft))
            local state = P.fit(d.seeking and "Looking for a tenant" or d.state, 380, 25, "bold")
            add({ h = 196,
                bg = function(x, y, w)
                    P.round(x, y, w, 196, 26, C.raised)
                    P.round(x + 26, y + 24, P.width(state, 25, "bold") + 40, 48, 24, chip)
                end,
                fg = function(x, y, w)
                    P.text(state, x + 46, y + 34, 25, C.dark, { face = "bold" })
                    P.text(d.owned and "PAID" or "PRICE", x + w - 28, y + 36, 24, C.soft, { align = "right", tracking = 2 })
                    P.text(P.fit(d.amount, w - 52, 52, "bold"), x + 26, y + 86, 52, C.text, { face = "bold" })
                    if d.district then P.text(P.fit(d.district, w - 60, 26), x + 26, y + 150, 26, C.soft) end
                end })
        end
        if #page.rows == 0 and not page.hero then
            -- Pages that could not be built are not an empty app: say it (the reason is in the log).
            if not self.root and self.said then
                section("THE APP COULD NOT LOAD")
                section("USE THE SIDE MENU FOR NOW")
            else
                section("NOTHING HERE YET")
            end
        end
        for i, row in ipairs(page.rows) do generic(i, row) end
    end
    return list
end

-- The mouse pointer, over everything: apart from the page, which stays as it is while only the pointer moves.
local function pointer_ops(self, W, H)
    local ptr = self.ptr
    if not ptr then return nil end
    local C, k = Screen.COLORS, W / Screen.WIDE
    ptr.max = H / k
    local a = math.max(0, math.min(1, 1 - ((ptr.still or 0) - Screen.REST) / Screen.FADE))
    if a <= 0 then return nil end
    return { { "alpha", a }, { "shape", "circle", (ptr.x - 16) * k, (ptr.y - 16) * k, 32 * k, 32 * k, C.dark },
        { "shape", "circle", (ptr.x - 11) * k, (ptr.y - 11) * k, 22 * k, 22 * k, C.text }, { "alpha", 1 } }
end

-- The page as it was laid out at the last tick, as long as nothing that shows has changed; second result: the pointer.
-- (Laid out again at every tick, a page nobody touched was 2 MiB of garbage a second.) What is written in the rows by a
-- key or by rebuild() comes with self.touched or with a new root; whatever else could change waits Screen.REFRESH at most.
function Screen:still_layout(W, H)
    local s, tab = self.laid, self.tab
    local cur, ask = self.cur, self.ask
    local moving = self.fx or self.toast or self.tip or ask and (ask.t or 1) < 1
    local sel = self.sels[tab][#self.paths[tab] + 1]
    if s and not moving and not self.touched and s.left > 0 and s.W == W and s.H == H and s.root == self.root and s.tab == tab
        and s.depth == #self.paths[tab] and s.sel == sel and s.scroll == self.scroll and s.want == self.want_scroll and s.rest == self.rest_sel
        and s.pill == self.pill and s.cy == (cur and cur.y) and s.ch == (cur and cur.h) and s.ask == ask and s.answer == (ask and ask.sel) then
        self.zones, self.cost = s.zones, s.cost
    else
        self.laid, self.touched = nil, nil
        local was = { W = W, H = H, root = self.root, tab = tab, depth = #self.paths[tab], sel = sel, scroll = self.scroll, want = self.want_scroll,
            rest = self.rest_sel, pill = self.pill, cy = cur and cur.y, ch = cur and cur.h, ask = ask, answer = ask and ask.sel, left = Screen.REFRESH }
        was.list = self:layout(W, H)
        was.zones, was.cost = self.zones, self.cost
        if not moving then self.laid = was end
        s = was
    end
    local over = pointer_ops(self, W, H)
    if over then self.cost = self.cost + 2 end
    return s.list, over
end

function Screen:layout(W, H)
    local C = Screen.COLORS
    local k = W / Screen.WIDE
    local HD = H / k
    local out, cost = {}, 0
    local measure = self.draw and self.draw.measure
    local P = {}
    function P.clean(s) return self.fit(tostring(s)) end
    function P.rect(x, y, w, h, c)
        out[#out + 1] = { "rect", x * k, y * k, w * k, h * k, c }
        cost = cost + 1
    end
    function P.round(x, y, w, h, r, c)
        out[#out + 1] = { "round", x * k, y * k, w * k, h * k, r * k, c }
        cost = cost + 7
    end
    function P.shape(name, x, y, w, h, c)
        out[#out + 1] = { "shape", name, x * k, y * k, w * k, h * k, c }
        cost = cost + 1
    end
    function P.text(s, x, y, size, c, o)
        s = P.clean(s)
        o = o or {}
        out[#out + 1] = { "text", s, x * k, y * k, size * k, c,
            { size = size * k, color = c, face = o.face, align = o.align, tracking = o.tracking and o.tracking * k or nil } }
        cost = cost + glyphs(s)
    end
    -- Width of a text in layout units: the game font's own measure when there is one, an estimate otherwise.
    function P.width(s, size, face)
        s = P.clean(s)
        if measure then
            local ok, w = pcall(measure, s, size * k, face)
            if ok and type(w) == "number" and w > 0 then return w / k end
        end
        return #s * size * (face == "bold" and 0.6 or 0.54)
    end
    -- The text, cut with ".." when it is wider than `width`.
    function P.fit(s, width, size, face)
        s = P.clean(s)
        local w = P.width(s, size, face)
        if w <= width or #s <= 3 then return s end
        return string.sub(s, 1, math.max(1, math.floor(#s * width / w) - 2)) .. ".."
    end
    -- Letters of this text that fit on a line of `width`.
    function P.chars(s, width, size, face)
        s = P.clean(s)
        local w = P.width(s, size, face)
        if #s == 0 or w <= 0 then return 40 end
        return math.max(8, math.floor(#s * width / w))
    end
    -- The text on at most `max` lines of `width`.
    function P.lines(s, width, size, face, max)
        local key = table.concat({ tostring(s), width, size, tostring(face), max }, "|")
        local was = self.cut and self.cut[key]
        if was then return was end
        if not self.cut or self.cuts >= 160 then self.cut, self.cuts = {}, 0 end
        local lines = wrap(P.clean(s), P.chars(s, width, size, face), max, function(l) return width / math.max(1, P.width(l, size, face)) end)
        self.cut[key], self.cuts = lines, self.cuts + 1
        return lines
    end
    local function alpha(a) out[#out + 1] = { "alpha", a } end
    local function clip(x, y, w, h) out[#out + 1] = { "clip", x and { x * k, y * k, w * k, h * k } or nil } end
    -- Draws into a side list and gives it back with its cost.
    local function aside(fn)
        local keep, kept = out, cost
        out, cost = {}, 0
        fn()
        local list, n = out, cost
        out, cost = keep, kept
        return list, n
    end
    local function put(list)
        for _, op in ipairs(list) do out[#out + 1] = op end
    end

    local pad = 30
    local wide = Screen.WIDE - 2 * pad
    P.wide = wide
    local page, sel = self:page()
    local head = 128
    local bar = self.app and 112 or 0

    -- Background, header, tab bar.
    P.rect(0, 0, Screen.WIDE, HD, C.night)
    P.rect(0, 0, Screen.WIDE, head, C.pink)
    P.shape("fade_right", 0, 0, Screen.WIDE, head, C.orange)
    local deep = #self.paths[self.tab] > 0
    local fx = self.fx
    local slide = fx and ease(fx.t / Screen.SLIDE) or 1
    local zones, ask_zones = {}, nil
    if deep then zones[#zones + 1] = { kind = "back", x = 0, y = 0, w = 150, h = head } end
    alpha(0.5 + 0.5 * slide)
    if deep then P.shape("chevron_left", 24, 46, 22, 36, C.text) end
    local tsize = P.width(tostring(page.title), 38, "bold") <= wide - (deep and 40 or 0) and 38 or 29        -- (smaller before it is cut)
    P.text(P.fit(page.title, wide - (deep and 40 or 0), tsize, "bold"), deep and 62 or pad, tsize == 38 and 44 or 49, tsize, C.text, { face = "bold" })
    alpha(1)
    if self.app then
        local y0 = HD - bar
        P.rect(0, y0, Screen.WIDE, bar, C.bar)
        local tw = Screen.WIDE / #Screen.TABS
        self.want_pill = (self.tab - 1) * tw
        local px = self.pill or self.want_pill
        P.round(px + 12, y0 + 22, tw - 24, 60, 30, C.pink)
        local inbox = tagged(self, "inbox")
        for i, t in ipairs(Screen.TABS) do
            local on = i == self.tab
            zones[#zones + 1] = { kind = "tab", tab = i, x = (i - 1) * tw, y = y0, w = tw, h = bar }
            P.text(t.label, (i - 0.5) * tw, y0 + 36, 27, on and C.text or C.soft, { face = on and "bold" or nil, align = "center" })
            if t.id == "inbox" and inbox and (tonumber(inbox.data.count) or 0) > 0 then
                P.shape("circle", i * tw - 44, y0 + 8, 32, 32, C.orange)
                P.text(tostring(math.min(9, inbox.data.count)), i * tw - 28, y0 + 14, 20, C.dark, { face = "bold", align = "center" })
            end
        end
    end

    -- What goes over the page: the question, the message. Built first, so that its cost is known.
    local over, over_cost = {}, 0
    if self.ask then
        over, over_cost = aside(function()
            local a = self.ask
            local up = ease(a.t or 1)
            local lines = P.lines(a.body, wide - 50, 28, nil, Screen.ASK)
            local sh = 108 + 38 * #lines + 142
            local sy = HD - (sh + 24) * up
            alpha(up)
            P.rect(0, 0, Screen.WIDE, HD, C.dim)
            alpha(1)
            P.round(pad - 10, sy, wide + 20, sh, 30, C.raised)
            P.rect(Screen.WIDE / 2 - 36, sy + 16, 72, 6, C.soft)
            P.text(P.fit(a.title, wide - 40, 34, "bold"), pad + 20, sy + 44, 34, C.text, { face = "bold" })
            for n, l in ipairs(lines) do P.text(l, pad + 20, sy + 60 + 38 * n, 28, C.text) end
            local by = sy + sh - 112
            local bw = (wide - 20 - 16) / 2
            ask_zones = {}
            for i, word in ipairs({ "No", "Yes" }) do
                local on = (i == 1) == (a.sel == 2)
                local bx = pad + 10 + (i - 1) * (bw + 16)
                ask_zones[i] = { kind = "answer", sel = i == 1 and 2 or 1, x = bx, y = by, w = bw, h = 84 }
                P.round(bx, by, bw, 84, 26, on and C.pink or C.night)
                P.text(word, bx + bw / 2, by + 26, 30, C.text, { face = "bold", align = "center" })
            end
        end)
    elseif self.toast then
        over, over_cost = aside(function()
            local t = self.toast
            local lines = P.lines(t.text, wide - 56, 27, nil, 3)
            local h = 44 + 36 * #lines
            local a = ease(math.min(1, (t.age or 1) / 0.2, math.max(0, t.left) / 0.3))
            local y = HD - bar - h - 18 + (1 - a) * 40      -- it comes up from the bottom, above the tabs
            alpha(a)
            P.round(pad, y, wide, h, 24, C.teal)
            for n, l in ipairs(lines) do P.text(l, pad + 28, y - 14 + 36 * n, 27, C.dark) end
            alpha(1)
        end)
    end

    -- A long question takes nearly all that a frame may hold: what is behind it, in the dark already, gives its letters.
    local bare = self.ask ~= nil and cost + over_cost > Screen.BUDGET - 60
    if bare then
        local kept = {}
        for _, op in ipairs(out) do if op[1] ~= "text" then kept[#kept + 1] = op else cost = cost - glyphs(op[2]) end end
        out = kept
    end

    -- The keys, at the first openings: a band under the title. The list begins below it.
    local band = 0
    if self.tip and not self.ask then
        local t = self.tip
        local lines = P.lines(t.text, wide - 30, 25, nil, 3)
        local a = ease(math.min(1, (t.age or 1) / 0.2, math.max(0, t.left) / 0.3))
        band = (28 + 34 * #lines) * a
        local list, n = aside(function()
            P.rect(0, head, Screen.WIDE, band, C.raised)
            if a > 0.9 then
                for i, l in ipairs(lines) do P.text(l, pad + 14, head - 16 + 34 * i, 25, C.teal) end
            end
        end)
        put(list)
        cost = cost + n
    end

    -- The page: only what is in view, and never past the budget.
    local top, bottom = head + band + 16, HD - bar - 10
    local area = bottom - top
    local list = bare and {} or blocks_of(self, page, P)
    local gap = 14
    local y, target, first_row = 0, nil, nil
    for _, b in ipairs(list) do
        b.y = y
        if b.row and not first_row then first_row = b end
        if b.row == sel then target = b end
        y = y + b.h + gap
    end
    local total = y - gap
    local scroll = self.scroll or 0
    local dx = fx and (1 - slide) * 150 * (fx.dir or 0) or 0
    local limit = Screen.BUDGET - over_cost - 11       -- 11: the cursor, the two scroll marks and the mouse pointer
    local used = cost
    -- What a block draws where the list stands now, and what it costs. Built once a frame at most.
    local function build(b)
        if b.cost then return b.cost end
        local by = top + b.y - scroll
        local on = b == target and not b.quiet
        local n1, n2
        b.bgl, n1 = aside(function() if b.bg and not on then b.bg(pad + dx, by, wide) end end)
        b.fgl, n2 = aside(function() b.fg(pad + dx, by, wide, on) end)
        b.cost = n1 + n2
        return b.cost
    end

    -- Where the list has to rest. Told from the chosen row and from what the rows cost, never from where the list
    -- stands meanwhile (`scroll`, on its way): read from there, the answer changed as the list moved, and the list went
    -- up and down without end (reported in game on 27 Dec 2026).
    local want = self.want_scroll or 0
    if not self.ask then                                -- behind a question the list stays where it is
        local last = math.max(0, total - area)
        local least, most = 0, last
        if target then
            least = math.min(last, target.y + target.h + Screen.PEEK - area)
            -- The rows from the top of the glass to the chosen one must all be drawn: when they cost too much the
            -- list goes further up, past its usual end if need be.
            local sum = used + build(target)
            for i = #list, 1, -1 do
                local b = list[i]
                if b.y < target.y then
                    if b.y + b.h <= target.y + target.h - area then break end
                    sum = sum + build(b)
                    if sum > limit then
                        least = math.max(least, b.y + b.h + gap)
                        break
                    end
                end
            end
            -- The first row keeps what stands above it in view (the balance, a home's header).
            if target == first_row then most = 0
            -- The same row as before: the list moves only if it must (a message that comes or goes, a live figure one
            -- letter longer: what the rows cost changes, and the list must not follow it to and fro).
            elseif self.rest_sel == sel then most = math.min(target.y, math.max(0, total - 60))
            else most = math.min(last, target.y - Screen.PEEK) end
        end
        want = math.max(0, least, math.min(want, most))
        self.rest_sel = target and sel or nil
    end
    self.want_scroll = want

    -- What is drawn: the chosen row, then the rows in view where the list will rest, from the top, then those on their
    -- way out. The first that does not fit stops the list.
    local seen, more = {}, false
    for _, b in ipairs(list) do
        local by = top + b.y - scroll
        if by + b.h > top and by < bottom then seen[#seen + 1] = b elseif by >= bottom then more = true end
        if b == target and seen[#seen] == b then
            used = used + build(b)
            b.drawn = true
        end
    end
    local full = false
    local function take(b)
        if b.drawn or full then return end
        if used + build(b) > limit then
            full, more = true, true
        else
            used = used + b.cost
            b.drawn = true
        end
    end
    for _, b in ipairs(seen) do if b.y + b.h > want then take(b) end end
    for i = #seen, 1, -1 do if seen[i].y + seen[i].h <= want then take(seen[i]) end end
    local shown, left = {}, nil                         -- left: the first row in view that is not drawn, under the others
    for _, b in ipairs(seen) do
        if b.drawn then shown[#shown + 1], left = b, nil elseif not left then left = b end
    end
    clip(0, top, Screen.WIDE, area)
    alpha(slide)
    for _, b in ipairs(shown) do put(b.bgl) end
    cost = used
    self.want_cur = target and { y = target.y, h = target.h } or nil
    if target and target.drawn then
        -- The cursor glides from row to row; a quiet row (plain information) gets a thin mark instead.
        local cur = self.cur or self.want_cur
        local cy = top + cur.y - scroll
        if target.quiet then
            P.rect(pad + dx - 16, cy + 4, 5, cur.h - 8, C.teal)
        else
            P.round(pad + dx, cy, wide, cur.h, 20, target.tone and C[target.tone] or C.pink)
        end
    end
    for _, b in ipairs(shown) do put(b.fgl) end
    if left then
        P.shape("tri_down", Screen.WIDE / 2 - 17, top + left.y - scroll + 16, 34, 20, C.teal)
    elseif more and not self.ask then
        -- What is further down is named at the foot of the list: its next heading, or how many rows there are. (Seen in
        -- game on 27 Dec 2026: nothing told that the homes for sale were under those of the player.)
        local n, name = 0, nil
        for _, b in ipairs(list) do
            local mid = top + b.y - scroll + b.h / 2
            if mid > bottom - 40 then
                if b.title and not name then name = b.title elseif b.row then n = n + 1 end
            end
        end
        local text = name and ("BELOW: " .. name) or (n > 0 and n .. " MORE BELOW") or nil
        if text and used + glyphs(P.clean(text)) + 1 <= limit then
            P.rect(0, bottom - 40, Screen.WIDE, 44, C.night)
            local w = P.width(text, 23, "bold")
            P.shape("tri_down", Screen.WIDE / 2 - w / 2 - 30, bottom - 25, 20, 12, C.teal)
            P.text(text, Screen.WIDE / 2 + 8, bottom - 31, 23, C.teal, { face = "bold", align = "center" })
        elseif text then
            P.shape("tri_down", Screen.WIDE / 2 - 17, bottom - 24, 34, 20, C.teal)
        end
    end
    -- Rows the mouse can point at. The ones under the last drawn have their place too, and so has what stands between
    -- two rows (it leads to the next one): there the mouse found nothing, and the list stopped before its end.
    local function zone(row, from, h, unseen)
        local zy = math.max(top, top + from - scroll)
        local zh = math.min(bottom, top + from - scroll + h) - zy
        if zh > 0 then
            zones[#zones + 1] = { kind = "row", row = row, x = pad, y = zy, w = wide, h = zh, unseen = unseen, cut = zh < h - 1 }
        end
    end
    local above = nil
    for _, b in ipairs(list) do
        if b.row then
            if above then zone(b.row, above.y + above.h, b.y - above.y - above.h, true) end
            if b.drawn or (left and b.y >= left.y) then zone(b.row, b.y, b.h, not b.drawn) end
            above = b
        end
    end
    -- Under the last row of a list that scrolls (it may rest higher than its end): that row.
    if above and total > area then zone(above.row, above.y + above.h, HD, true) end
    alpha(1)
    clip(nil)
    if more or scroll > 1 then
        local track = area - 40
        local size = math.max(60, track * math.min(1, area / math.max(area, total)))
        local at = total > area and math.min(1, scroll / (total - area)) or 0
        P.rect(Screen.WIDE - 14, top + 20 + (track - size) * at, 5, size, C.teal)
    end
    put(over)
    cost = cost + over_cost
    -- While a question is up, only its two answers can be clicked.
    self.zones = ask_zones or zones
    self.cost = cost
    return out
end

function Screen.paint(draw, list)
    for _, p in ipairs(list) do
        local kind = p[1]
        if kind == "rect" then
            draw.rect(p[2], p[3], p[4], p[5], p[6])
        elseif kind == "round" then
            if draw.round_rect then draw.round_rect(p[2], p[3], p[4], p[5], p[6], p[7]) else draw.rect(p[2], p[3], p[4], p[5], p[7]) end
        elseif kind == "shape" then
            if draw.shape then draw.shape(p[2], p[3], p[4], p[5], p[6], p[7]) end
        elseif kind == "alpha" then
            if draw.set_alpha then draw.set_alpha(p[2]) end
        elseif kind == "clip" then
            if draw.clip then draw.clip(p[2]) end
        else
            draw.text(p[2], p[3], p[4], p[7])
        end
    end
    if draw.set_alpha then draw.set_alpha(1) end
    if draw.clip then draw.clip(nil) end
end

-- What moves by itself: the slide of a page, the cursor, the scroll, the tab mark, the question, the message.
local function animate(self, dt)
    local f = math.min(1, dt * 16)
    if self.fx then
        self.fx.t = self.fx.t + dt
        if self.fx.t >= Screen.SLIDE then self.fx = nil end
    end
    local function toward(now, want)
        if now == nil or math.abs(want - now) < 0.6 then return want end
        return now + (want - now) * f
    end
    self.scroll = toward(self.scroll, self.want_scroll or 0)
    if self.want_pill then self.pill = toward(self.pill, self.want_pill) end
    if self.want_cur then
        local c = self.cur
        self.cur = { y = toward(c and c.y, self.want_cur.y), h = toward(c and c.h, self.want_cur.h) }
    end
    if self.ask then self.ask.t = math.min(1, (self.ask.t or 0) + dt / 0.2) end
    if self.tip and not self.ask then
        self.tip.text = Screen.pad_words() or self.tip.text
        self.tip.age = self.tip.age + dt
        self.tip.left = self.tip.left - dt
        if self.tip.left <= 0 then self.tip = nil end
    end
    if self.toast then
        self.toast.age = (self.toast.age or 0) + dt
        self.toast.left = self.toast.left - dt
        if self.toast.left <= 0 then self.toast = nil end
    end
end

-- Every tick. down(button) tells whether "up", "down", "left", "right", "select", "back", "pointer" (the key that
-- takes or releases the mouse), "click" or "alt" (the mouse buttons) is held; tapped(button), optional, whether the
-- game saw a press since the last tick.
function Screen:tick(dt, down, tapped)
    dt = dt or 0
    local port = self.port
    if not self.surface then
        if (self.cool or 0) > 0 then
            self.cool = self.cool - dt
            if port.block then pcall(port.block) end
        end
        return
    end
    local okV, alive = pcall(port.valid, self.surface)
    if not okV or alive ~= true then return self:close("phone away") end
    if port.block then pcall(port.block) end
    self.age = self.age + dt
    self.since = self.since + dt
    animate(self, dt)
    if self.laid then self.laid.left = self.laid.left - dt end
    if down then
        local up, dn = pressed(self, down, "up", dt, true, tapped), pressed(self, down, "down", dt, true, tapped)
        local lf, rt = pressed(self, down, "left", dt, false, tapped), pressed(self, down, "right", dt, false, tapped)
        local go, out = pressed(self, down, "select", dt, false, tapped), pressed(self, down, "back", dt, false, tapped)
        local mouse = pressed(self, down, "pointer", dt, false, tapped)
        local click, alt = pressed(self, down, "click", dt, false, tapped), pressed(self, down, "alt", dt, false, tapped)
        if up or dn or lf or rt or go or out or mouse or click or alt then self.touched = true end
        if self.ptr then follow(self, dt) end
        local gone = false                              -- the pointer had left the glass
        if self.ptr then
            gone = (self.ptr.still or 0) >= Screen.REST + Screen.FADE
            self.ptr.still = self.ptr.moved and 0 or (self.ptr.still or 0) + dt
        end
        -- A port may say that the app is not on the screen yet (the tablet coming up): nothing is clicked or
        -- chosen meanwhile, only the way out stays.
        local shown = true
        if port.shown then
            local okH, yes = pcall(port.shown)
            if okH and yes == false then shown = false end
        end
        if not shown then
            self.zones = {}
            if self.age >= Screen.GRACE and out then back(self) end
        elseif self.age >= Screen.GRACE then
            -- An app that is used with the mouse first takes it by itself, once, as it opens.
            if self.take then
                self.take = nil
                if not self.ptr then
                    local got = pointer_on(self)
                    self.log("VCL|PHONE|SCREEN|mouse|auto|" .. tostring(got))
                end
            end
            if mouse then
                local text
                if pointer_off(self) then text = Screen.POINTER_OFF
                elseif pointer_on(self) then text = Screen.POINTER_ON
                else text = self.no_pointer or Screen.POINTER_NONE end
                self.toast = { text = text, left = Screen.TOAST, age = 0 }
                self.log("VCL|PHONE|SCREEN|mouse|" .. tostring(self.ptr ~= nil))
            end
            local ptr = self.ptr
            local z = ptr and zone_at(self, ptr.x, ptr.y) or nil
            -- The row under a pointer that moves becomes the selected one, as with the arrows.
            if z and ptr.moved and not click then
                -- One that is not whole in view makes the list move: one at a time, not all those that pass by.
                local gliding = math.abs((self.want_scroll or 0) - (self.scroll or 0)) > 30
                if z.kind == "row" and not self.ask and not (gliding and (z.unseen or z.cut)) then
                    local _, _, depth = self:page()
                    self.sels[self.tab][depth] = z.row
                elseif z.kind == "answer" and self.ask then
                    self.ask.sel = z.sel
                end
            end
            if up then move(self, -1) elseif dn then move(self, 1) elseif lf then side(self, -1) elseif rt then side(self, 1)
            elseif go then act(self) elseif out then back(self)
            elseif ptr and click and gone and not (z and z.kind == "row" and not self.ask and z.row == select(2, self:page())) then
                ptr.still = 0           -- a click with a pointer nobody sees only shows it, unless it is on the chosen row
            elseif ptr and click and z then
                ptr.still = 0
                if z.kind == "answer" and self.ask then
                    self.ask.sel = z.sel
                    act(self)
                elseif z.kind == "row" then
                    local _, _, depth = self:page()
                    self.sels[self.tab][depth] = z.row
                    if not z.unseen then act(self) end      -- a row that is not drawn is only brought into view
                elseif z.kind == "tab" then
                    if z.tab ~= self.tab then
                        local dir = z.tab > self.tab and 1 or -1
                        self.tab = z.tab
                        turn(self, dir)
                        self.log("VCL|PHONE|SCREEN|tab|" .. tostring(Screen.TABS[self.tab].id) .. "|click")
                    end
                elseif z.kind == "back" then
                    back(self)
                end
            elseif ptr and alt and (self.ask or #self.paths[self.tab] > 0) then
                back(self)      -- right click goes back; on a tab's first page it does nothing (it never closes the app)
            end
        end
    end
    if not self.surface then return end
    if self.since >= Screen.REFRESH and not self.ask and not setting(self) then rebuild(self) end
    local ok, err = pcall(port.paint, self.surface, function(W, H)
        local list, over = self:still_layout(W, H)
        Screen.paint(self.draw, list)
        if over then Screen.paint(self.draw, over) end
    end)
    if not ok and self.said_paint ~= tostring(err) then
        self.said_paint = tostring(err)
        self.log("VCL|PHONE|SCREEN|paint error|" .. self.said_paint)
    end
end

return require("vcl_memory").page("vcl_phone_screen", Screen)
