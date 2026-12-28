-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- The line of what E does, in the way of the game's own prompts: a small white dot on the thing, which grows into the key
-- once the key works, and the words beside it. No box.
--
-- Two roads:
--   drawn   (always there) by this file, with the shapes, the font and the pad buttons VISE has of the game.
--   native  (asked for with native = true) the game's own prompt, made through VISE's prompt_helpers: see vcl_prompt_port.
--           At the first fault it is left for the session, and the drawn one takes over in the same tick.
--
-- What the look comes from. Seen in game, 26 Dec 2026 (the game's prompt "RAINE WATER", and the key hints
-- of its phone): on the keyboard a white key with round corners and a dark letter, then white narrow capitals with a dark
-- edge, no box. The sizes are those VISE measured on the game's screens (ui_kit_look, Look.hints): capitals 17,
-- a button of 30, 1.5 of edge, 1.3 between letters.
--
-- Use, once a tick, in this order:
--   prompt:poll(dt, raw)      before anything reads the key. raw: E or Y was pressed (Ports.travel().pressed()).
--   prompt:frame(D, dt, o)    where the HUD is drawn, every frame, also with nothing to say. D: UI.draw. o:
--       line        the line of today: "E   Lie down", "E - Paint this wall (1 / 5)", a sentence, or a work with its
--                   movement and its "Backspace - Stop". nil: nothing to say.
--       more        a second line with a key of its own, under the first ("G   Next channel"), optional
--       x, y, z     where the thing is, or nil: the line then stands at the bottom, in the middle.
--       near        { { x, y, z }, ... } things in sight whose key does not work yet: a dot each, optional
--       share       0..1: how much of the work is done, for its bar, optional
--     Returns false when it could not draw (the caller then writes the line in its own way).
--   prompt:close()            when the script stops.
-- Common subset of Luau and Lua 5.1.

local P = {}
P.__index = P

local floor, max, min, abs = math.floor, math.max, math.min, math.abs

P.CAP = 29                  -- height of the key; UI units: the screen is 1080 high
P.DOT = 11                  -- the dot, across
P.EDGE = 1.5                -- the dark edge round the key and the words
P.WORDS = 18                -- height of the capitals beside the key
P.TRACK = 1.3               -- between two letters
P.GAP = 12                  -- from the key to its words
P.SMALL = 14                -- capitals of the count and of the stop key
P.PLAIN = 22                -- size of a sentence
P.NOTE_W = 860              -- a sentence is cut in two lines past this
P.IN, P.OUT, P.GROW = 0.12, 0.14, 0.16      -- seconds: to appear, to go, from the dot to the key
P.JUMP = 0.6                -- metres: farther than this it is another thing
P.DOTS = 6                  -- dots at once, at most
P.PIECES = 170              -- of the 360 pieces a frame has for everybody, what one prompt may take
P.LOW = 205                 -- from the bottom of the screen, a line with no place in the world
P.AGAIN = 0.7               -- seconds after a press during which the game's own report of it is not a second press
P.STILL = 0.4               -- seconds between two prompts asked of the game
P.CHECK = 1.0               -- seconds between two looks at whether the game still has it
P.IDLE = 0.3                -- seconds without a frame before the game's prompt is taken away
P.LOST = 3                  -- prompts the game may drop by itself, in a row, before this road is left

P.WHITE = { 255, 255, 255, 1 }
P.INK = { 28, 28, 33, 1 }
P.DARK = { 0, 0, 0, 0.62 }
P.HALO = { 0, 0, 0, 0.5 }
P.SOFT = { 255, 255, 255, 0.72 }

-- The line, read ---------------------------------------------------------------------------------------------------------

local STOP = "Backspace %- Stop$"
local function trim(s) return (string.gsub(string.gsub(s, "^%s+", ""), "%s+$", "")) end

-- "Paint this wall (1 / 5)" -> "Paint this wall", "1/5"
local function count_of(s)
    local head, a, b = string.match(s, "^(.-)%s*%((%d+) / (%d+)%)$")
    if head then return head, a .. "/" .. b end
    return s, nil
end

-- What a line is: { kind = "key", key, words, count } ; { kind = "work", words, count, how } ; { kind = "note", words }
function P.parse(line)
    if type(line) ~= "string" then return nil end
    line = trim(line)
    if line == "" then return nil end
    local at = string.find(line, STOP)
    if at then
        local body = trim(string.sub(line, 1, at - 1))
        -- The movement is the sentence that names the mouse; what comes before it is what is being done.
        local words, count, how = nil, nil, nil
        local head, n, m, rest = string.match(body, "^(.-)%s*%((%d+) / (%d+)%)%.%s*(.*)$")
        if head then
            words, count, how = head, n .. "/" .. m, rest
        else
            local first, tail = string.match(body, "^(.-)%.%s+(.+)$")
            if first and not string.find(first, "mouse", 1, true) then words, how = first, tail
            elseif string.find(body, "mouse", 1, true) then how = body
            else words = string.gsub(body, "%.$", "") end
        end
        if words == "" then words = nil end
        if how == "" then how = nil end
        return { kind = "work", words = words, count = count, how = how }
    end
    local key, words = string.match(line, "^(%u)%s%s+(.+)$")
    if not key then key, words = string.match(line, "^(%u)%s+%-%s+(.+)$") end
    if key then
        local head, count = count_of(words)
        return { kind = "key", key = key, words = head, count = count }
    end
    return { kind = "note", words = line }
end

-- string.upper leaves accented letters alone, and VISE has no accented capitals.
local BARE = { ["é"] = "E", ["è"] = "E", ["à"] = "A", ["ç"] = "C", ["ö"] = "O", ["ü"] = "U", ["ä"] = "A", ["ñ"] = "N" }
function P.capitals(s)
    s = string.upper(s)
    if string.find(s, "[\128-\255]") then s = string.gsub(s, "[\194-\244][\128-\191]*", function(c) return BARE[c] or c end) end
    return s
end

-- The movement, said for the device in his hands.
function P.moved(how, device)
    if not how then return nil end
    return (string.gsub(how, "the mouse or the right stick", device == "pad" and "the right stick" or "the mouse"))
end

-- What the game's own prompt says.
function P.label(said)
    return P.capitals(said.words) .. (said.count and "  " .. said.count or "")
end

-- Drawing ----------------------------------------------------------------------------------------------------------------

local function tint(c, a) return { c[1], c[2], c[3], (c[4] or 1) * a } end
local function smooth(t) t = max(0, min(1, t)) return t * t * (3 - 2 * t) end
local function letters(s) return s and #string.gsub(string.gsub(s, "%s", ""), "[\128-\191]", "") or 0 end

-- How many times the edge of the words is drawn: 4 as the game's, fewer when there is much to say.
function P.passes(n)
    if n < 1 then return 4 end
    return max(1, min(4, floor(P.PIECES / n) - 1))
end
local ROUND = {
    { { 0.7, 1 } },
    { { 1, 1 }, { -1, -1 } },
    { { 1, 1 }, { -1, 1 }, { 0, -1 } },
    { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } },
}

-- Words with their dark edge. y: the top of the capitals.
local function words(D, text, x, y, size, a, passes, o)
    o = o or {}
    local function put(dx, dy, c)
        D.text(text, x + dx, y + dy, { size = size, face = o.face or "heavy", align = o.align, capline = true, wrap = o.wrap,
            tracking = o.track or P.TRACK, color = c })
    end
    for _, d in ipairs(ROUND[passes]) do put(d[1] * P.EDGE, d[2] * P.EDGE, tint(P.DARK, a)) end
    put(0, 0, tint(o.color or P.WHITE, a))
end

-- A soft dark cloud behind white things: what keeps them readable on a white wall.
local function halo(D, x, y, w, h, a) D.shape("soft", x, y, w, h, tint(P.HALO, a)) end

local function disc(D, cx, cy, d, a)
    local e = P.EDGE
    D.shape("circle", cx - d / 2 - e, cy - d / 2 - e, d + e * 2, d + e * 2, tint(P.DARK, a))
    D.shape("circle", cx - d / 2, cy - d / 2, d, d, tint(P.WHITE, a))
end

-- The dot alone.
function P.dot(D, cx, cy, a)
    halo(D, cx - P.DOT * 1.4, cy - P.DOT * 1.4, P.DOT * 2.8, P.DOT * 2.8, a)
    disc(D, cx, cy, P.DOT, a)
end

local PLAY = { dualsense = true, dualshock = true }
-- The button of a pad that does what the key does: a, b, x or y. G has none as long as vcl_tv_port gives it none (PAD_NEXT).
P.PAD = { E = "y", BACKSPACE = "b" }
local MARK = { y = "Y", b = "B", x = "X", a = "A" }
-- What stands on the button: { icon } for the game's own picture of it, { play } for a PlayStation one, { text }.
local function button(key, device, family)
    local b = device == "pad" and P.PAD[key]
    if b then
        if PLAY[family] then return { play = b } end
        return { icon = "btn_" .. b }
    end
    return { text = key }
end

-- How wide a key is.
local function cap_width(D, b, h)
    if not b.text or #b.text == 1 then return h end
    return max(h, D.measure(b.text, D.cap_size(h * 0.36, "heavy"), "heavy", 0.8) + h * 0.6)
end

-- The key, its middle at cx, cy. g: 0 the dot, 1 the key.
local function cap(D, b, cx, cy, h, a, g)
    local w = cap_width(D, b, h)
    local s = smooth(g)
    local ch, cw = P.DOT + (h - P.DOT) * s, P.DOT + (w - P.DOT) * s
    if s >= 0.999 and b.icon and D.has_icon and D.has_icon(b.icon) then
        if D.icon(b.icon, cx - h / 2, cy - h / 2, h, h, { 255, 255, 255, a }) then return end
    end
    if not b.text or s < 0.5 and cw - ch < 2 then
        disc(D, cx, cy, ch, a)
    else
        local e, r = P.EDGE, ch * (0.5 - 0.28 * s)
        D.round_rect(cx - cw / 2 - e, cy - ch / 2 - e, cw + e * 2, ch + e * 2, r + e, tint(P.DARK, a))
        D.round_rect(cx - cw / 2, cy - ch / 2, cw, ch, r, tint(P.WHITE, a))
    end
    local ink = tint(P.INK, a * max(0, min(1, (g - 0.45) / 0.4)))
    if ink[4] <= 0.02 then return end
    if b.play == "y" then
        local r = ch * 0.27
        local ax, ay, bx, by, dx, dy = cx, cy - r, cx - r * 0.95, cy + r * 0.65, cx + r * 0.95, cy + r * 0.65
        D.line(ax, ay, bx, by, 2.4, ink) D.line(bx, by, dx, dy, 2.4, ink) D.line(dx, dy, ax, ay, 2.4, ink)
    elseif b.play or b.icon then
        if b.play == "x" then D.frame(cx - ch * 0.21, cy - ch * 0.21, ch * 0.42, ch * 0.42, 2.4, ink)
        elseif b.play then D.shape("ring", cx - ch * 0.28, cy - ch * 0.28, ch * 0.56, ch * 0.56, ink)
        else
            local size = D.cap_size(ch * 0.46, "heavy")
            D.text(MARK[string.sub(b.icon, -1)] or "", cx, cy - ch * 0.23, { size = size, face = "heavy", align = "center", capline = true, color = ink })
        end
    else
        local k = ch * (#b.text == 1 and 0.48 or 0.36)
        D.text(b.text, cx + (#b.text > 1 and 0.4 or 0), cy - k / 2, { size = D.cap_size(k, "heavy"), face = "heavy", align = "center",
            capline = true, tracking = #b.text > 1 and 0.8 or 0, color = ink })
    end
end

-- The key and its words. cx, cy: the middle of the key; centred: cx is the middle of the whole.
local function draw_key(D, said, b, cx, cy, a, g, centred, passes)
    local size, text = D.cap_size(P.WORDS, "heavy"), P.capitals(said.words)
    local w = cap_width(D, b, P.CAP)
    local tw = D.measure(text, size, "heavy", P.TRACK)
    local small = D.cap_size(P.SMALL, "heavy")
    local cw = said.count and P.GAP + D.measure(said.count, small, "heavy", P.TRACK) or 0
    local all, W, H = w + P.GAP + tw + cw, D.width(), D.height()
    if centred then
        cx = W / 2 - all / 2 + w / 2
    else
        cx = max(W * 0.05 + w / 2, min(W * 0.95 - all + w / 2, cx))
        cy = max(H * 0.08, min(H * 0.88, cy))
    end
    -- The words come out of the key once it has begun to open.
    local t = smooth((g - 0.35) / 0.65)
    halo(D, cx - w * 0.95, cy - P.CAP * 0.95, w * 1.9 + (all - w) * 1.12 * t, P.CAP * 1.9, a)
    cap(D, b, cx, cy, P.CAP, a, g)
    if t > 0.02 then
        local x = cx + w / 2 + P.GAP - 6 * (1 - t)
        words(D, text, x, cy - P.WORDS / 2, size, a * t, passes)
        if said.count then
            words(D, said.count, x + tw + P.GAP, cy + P.WORDS / 2 - P.SMALL, small, a * t, passes, { color = P.SOFT })
        end
    end
    return cx, cy
end

-- A sentence: the game's plain text, no key.
local function draw_note(D, said, a)
    local x, y = D.width() / 2, D.height() - P.LOW
    local w = min(P.NOTE_W, D.measure(said.words, P.PLAIN, "plain", 0.4))
    halo(D, x - w * 0.62, y - 24, w * 1.24, 66, a)
    words(D, said.words, x, y, P.PLAIN, a, P.passes(letters(said.words)),
        { face = "plain", align = "center", wrap = P.NOTE_W, track = 0.4 })
end

-- A work: what is being done and its count, the bar, the movement, and the key that stops it.
local function draw_work(D, said, device, family, share, a)
    local mid, y = D.width() / 2, D.height() - 268
    local how = P.moved(said.how, device)
    local stop = button("BACKSPACE", device, family)
    local passes = P.passes(letters(said.words) + letters(said.count) + letters(how) + 4 + letters(stop.text))
    halo(D, mid - 330, y - 34, 660, 176, a * 0.9)
    if said.words then
        local size, small = D.cap_size(P.WORDS + 1, "heavy"), D.cap_size(P.SMALL, "heavy")
        local text = P.capitals(said.words)
        local tw = D.measure(text, size, "heavy", P.TRACK)
        local cw = said.count and P.GAP + D.measure(said.count, small, "heavy", P.TRACK) or 0
        local x = mid - (tw + cw) / 2
        words(D, text, x, y, size, a, passes)
        if said.count then words(D, said.count, x + tw + P.GAP, y + P.WORDS + 1 - P.SMALL, small, a, passes, { color = P.SOFT }) end
    end
    y = y + P.WORDS + 13
    if share then
        local w, h = 260, 4
        D.rect(mid - w / 2 - 1, y - 1, w + 2, h + 2, tint(P.DARK, a * 0.85))
        if share > 0 then D.rect(mid - w / 2, y, w * min(1, share), h, tint(P.WHITE, a)) end
    end
    y = y + 18
    if how then
        words(D, how, mid, y, P.PLAIN - 1, a, passes, { face = "plain", align = "center", track = 0.4 })
        y = y + 34
    end
    -- STOP and its key, small, under it all.
    local h, size = 24, D.cap_size(P.SMALL, "heavy")
    local w = cap_width(D, stop, h)
    local all = w + 9 + D.measure("STOP", size, "heavy", P.TRACK)
    cap(D, stop, mid - all / 2 + w / 2, y + h / 2, h, a, 1)
    words(D, "STOP", mid - all / 2 + w + 9, y + h / 2 - P.SMALL / 2, size, a, passes)
end

-- The prompt itself ------------------------------------------------------------------------------------------------------

-- o.port (vcl_prompt_port) ; o.native: the game's own prompts are asked for ; o.fit(text): letters VISE can draw ; o.log
function P.new(o)
    o = o or {}
    return setmetatable({ port = o.port or {}, native = o.native == true, fit = o.fit, log = o.log or function() end,
        clock = 0, a = 0, g = 0, shown = nil, dots = {}, hit = false, pressed_at = -10,
        want = nil, want_at = -10, id = nil, owing = {}, ask_at = 0, check_at = 0, lost = 0, faults = 0 }, P)
end

P.STEP = 38                 -- from one key to the one under it
local function letters_of(said) return said and letters(said.words) + letters(said.count) or 0 end
local function far(ax, ay, az, bx, by, bz)
    return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2 + (az - bz) ^ 2)
end

function P:_read(line)
    if line ~= self.line then
        self.line = line
        self.said = P.parse(line and self.fit and self.fit(line) or line)
    end
    return self.said
end
-- The second line, when it is one with a key.
function P:_second(line)
    if line ~= self.line2 then
        self.line2 = line
        local r = P.parse(line and self.fit and self.fit(line) or line)
        self.said2 = r and r.kind == "key" and r or nil
    end
    return self.said2
end

function P:_project(x, y, z)
    if not x or not self.port.project then return nil end
    local ok, sx, sy = pcall(self.port.project, x, y, z)
    if not ok or type(sx) ~= "number" or type(sy) ~= "number" or sx ~= sx or sy ~= sy then return nil end
    if sx < 0 or sx > 1 or sy < 0 or sy > 1 then return nil end
    return sx, sy
end

function P:_dots(D, dt, near, shown)
    for _, d in pairs(self.dots) do d.on = false end
    local n = 0
    for _, p in ipairs(type(near) == "table" and near or {}) do
        local x, y, z = p.x or p[1], p.y or p[2], p.z or p[3]
        if n < P.DOTS and x and y and z and not (shown and shown.x and far(x, y, z, shown.x, shown.y, shown.z) < P.JUMP) then
            n = n + 1
            local key = string.format("%.1f/%.1f/%.1f", x, y, z)
            local d = self.dots[key] or { a = 0 }
            d.x, d.y, d.z, d.on = x, y, z, true
            self.dots[key] = d
        end
    end
    for key, d in pairs(self.dots) do
        d.a = d.on and min(1, d.a + dt / P.IN) or d.a - dt / P.OUT
        if d.a <= 0 then
            self.dots[key] = nil
        else
            local sx, sy = self:_project(d.x, d.y, d.z)
            if sx then P.dot(D, sx * D.width(), sy * D.height(), smooth(d.a) * 0.9) end
        end
    end
end

function P:_frame(D, dt, o)
    dt = type(dt) == "number" and max(0, min(dt, 0.1)) or 0
    local said = self:_read(o.line)
    local x, y, z = o.x, o.y, o.z
    if type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then x, y, z = nil, nil, nil end
    self.want_at = self.clock
    local more = said and said.kind == "key" and self:_second(o.more) or nil
    -- The game's own prompt is a press of its pad's Y: for E, alone.
    self.want = said and said.kind == "key" and said.key == "E" and not more and x and { said = said, x = x, y = y, z = z } or nil
    if not (type(D) == "table" and D.shape and D.text and D.round_rect and D.measure and D.cap_size and D.rect and D.line and D.frame) then
        return said == nil
    end
    if self.id then         -- the game draws it
        self.shown, self.a, self.g = nil, 0, 0
        self:_dots(D, dt, nil, nil)
        return true
    end
    local s = self.shown
    if said then
        if not s or s.said.kind ~= said.kind or (s.x == nil) ~= (x == nil) or x and far(x, y, z, s.x, s.y, s.z) > P.JUMP then
            -- Another thing: from the dot again. The same thing with other words changes them where they are.
            self.g, self.a = 0, 0
        end
        s = s or {}
        s.said, s.more, s.x, s.y, s.z, s.share = said, more, x, y, z, o.share
        self.shown = s
        self.a, self.g = min(1, self.a + dt / P.IN), min(1, self.g + dt / P.GROW)
    elseif s then
        self.a = self.a - dt / P.OUT
        if self.a <= 0 then self.shown, s, self.g, self.a = nil, nil, 0, 0 end
    end
    self:_dots(D, dt, o.near, s)
    if not s then return true end
    local device, family = "keyboard", nil
    if self.port.device then
        local ok, d, f = pcall(self.port.device)
        if ok and d then device, family = d, f end
    end
    local a = smooth(self.a)
    if s.said.kind == "note" then
        draw_note(D, s.said, a)
    elseif s.said.kind == "work" then
        draw_work(D, s.said, device, family, s.share, a)
    else
        local b = button(s.said.key, device, family)
        local sx, sy = self:_project(s.x, s.y, s.z)
        local passes = P.passes(letters_of(s.said) + letters_of(s.more))
        local cx, cy
        if sx then cx, cy = draw_key(D, s.said, b, sx * D.width(), min(sy, s.more and 0.84 or 1) * D.height(), a, self.g, false, passes)
        else cx, cy = draw_key(D, s.said, b, 0, D.height() - P.LOW, a, self.g, true, passes) end
        -- With a pad in his hands, a second key that has no button is no news.
        if s.more and (device ~= "pad" or P.PAD[s.more.key]) then draw_key(D, s.more, button(s.more.key, device, family), cx, cy + P.STEP, a, self.g, false, passes) end
    end
    return true
end

function P:frame(D, dt, o)
    local ok, done = pcall(self._frame, self, D, dt, o or {})
    if ok then return done end
    self.faults = self.faults + 1
    if self.faults <= 3 then pcall(self.log, "VCL|PROMPT|ERROR|frame|" .. tostring(done)) end
    self.shown, self.a, self.g, self.dots = nil, 0, 0, {}
    return false
end

-- The game's own prompt --------------------------------------------------------------------------------------------------

-- Left for the session, for a reason. What is still in the game is taken back all the same (see poll).
function P:_leave(why)
    if not self.native then return end
    self.native, self.why = false, why
    pcall(self.log, "VCL|PROMPT|NATIVE|OFF|" .. tostring(why))
end

function P:_drop()
    local id = self.id
    if not id then return end
    self.id, self.at = nil, nil
    local ok, gone, why = pcall(self.port.drop, id)
    if not ok or gone ~= true then
        self.owing[#self.owing + 1] = id
        self:_leave("drop: " .. tostring(ok and why or gone))
    end
end

function P:_settle()
    for i = #self.owing, 1, -1 do
        local ok, gone = pcall(self.port.drop, self.owing[i])
        if ok and gone == true then table.remove(self.owing, i) end
    end
    return #self.owing == 0
end

function P:_native()
    local w, port = self.want, self.port
    if self.clock - self.want_at > P.IDLE then w = nil end      -- nobody draws any more: nothing is wanted
    if not self.native then w = nil end
    if self.id then
        local at = self.at
        if not w or far(w.x, w.y, w.z, at.x, at.y, at.z) > P.JUMP then
            self:_drop()
        else
            local ok, done = pcall(port.done, self.id)
            if not ok then self:_leave("done: " .. tostring(done)) return self:_drop() end
            if done == true and self.clock - self.pressed_at > P.AGAIN then self.hit, self.pressed_at = true, self.clock end
            local label = P.label(w.said)
            if label ~= at.label then
                local okW, yes, why = pcall(port.words, self.id, label)
                if not okW or yes ~= true then self:_leave("words: " .. tostring(okW and why or yes)) return self:_drop() end
                at.label = label
            end
            if self.clock >= self.check_at then
                self.check_at = self.clock + P.CHECK
                local okE, there = pcall(port.exists, self.id)
                if not okE then self:_leave("exists: " .. tostring(there)) return self:_drop() end
                if there == true then
                    self.lost = 0
                else                                            -- its script ended (a save is loaded): made again
                    self:_drop()
                    self.lost = self.lost + 1
                    if self.lost >= P.LOST then self:_leave("the game drops it") end
                end
            end
        end
    end
    if w and not self.id and self.native and self.clock >= self.ask_at and #self.owing == 0 then
        self.ask_at = self.clock + P.STILL
        local label = P.label(w.said)
        local ok, id, why = pcall(port.make, label, w.x, w.y, w.z)
        if ok and id then
            self.id, self.at, self.check_at = id, { x = w.x, y = w.y, z = w.z, label = label }, self.clock + P.CHECK
            if why then                                         -- made, but without its words
                self:_leave("made: " .. tostring(why))
                self:_drop()
            elseif not self.told then
                self.told = true
                pcall(self.log, "VCL|PROMPT|NATIVE|ON")
            end
        else
            self:_leave("make: " .. tostring(ok and why or id))
        end
    end
end

-- First thing of a tick, before anything reads the key. Never raises.
function P:poll(dt, raw)
    self.clock = self.clock + (type(dt) == "number" and dt > 0 and dt or 0)
    self.hit = false
    if raw == true then self.pressed_at = self.clock end
    if #self.owing > 0 and self.clock >= self.ask_at then
        self.ask_at = self.clock + P.STILL
        self:_settle()
    end
    if self.native or self.id then
        local ok, err = pcall(self._native, self)
        if not ok then
            self:_leave(err)
            pcall(self._drop, self)
        end
    end
end

-- The game's prompt was used in this tick, and the key was not seen by us (on the keyboard its key is not E: the launcher puts
-- the pad's Y on F). A pad gives both: only one of the two counts.
function P:used() return self.hit end

-- A port whose pressed() also hears the game's prompt.
function P:share(port)
    if type(port) ~= "table" or type(port.pressed) ~= "function" then return port end
    local own = port.pressed
    port.pressed = function(...) return own(...) == true or self.hit end
    return port
end

-- Nothing of ours stays in the game. Returns true when that is so.
function P:close()
    self.native, self.want, self.shown, self.dots, self.a, self.g, self.hit = false, nil, nil, {}, 0, 0, false
    pcall(self._drop, self)
    return self:_settle()
end

return P
