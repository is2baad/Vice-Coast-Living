-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_prompt for where he is (a home, a door): in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local P = require("vcl_prompt")
local max, min = math.max, math.min
local own = require("vcl_prompt")._near
local smooth, letters, words, halo, cap_width, cap = own.smooth, own.letters, own.words, own.halo, own.cap_width, own.cap
local Page = {}

local STOP = "Backspace %- Stop$"
local function trim(s) return (string.gsub(string.gsub(s, "^%s+", ""), "%s+$", "")) end
-- "Paint this wall (1 / 5)" -> "Paint this wall", "1/5"
local function count_of(s)
    local head, a, b = string.match(s, "^(.-)%s*%((%d+) / (%d+)%)$")
    if head then return head, a .. "/" .. b end
    return s, nil
end
-- What a line is: { kind = "key", key, words, count } ; { kind = "work", words, count, how } ; { kind = "note", words }
function Page.parse(line)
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
function Page.capitals(s)
    s = string.upper(s)
    if string.find(s, "[\128-\255]") then s = string.gsub(s, "[\194-\244][\128-\191]*", function(c) return BARE[c] or c end) end
    return s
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
Page.draw_key = draw_key
-- A sentence: the game's plain text, no key.
local function draw_note(D, said, a)
    local x, y = D.width() / 2, D.height() - P.LOW
    local w = min(P.NOTE_W, D.measure(said.words, P.PLAIN, "plain", 0.4))
    halo(D, x - w * 0.62, y - 24, w * 1.24, 66, a)
    words(D, said.words, x, y, P.PLAIN, a, P.passes(letters(said.words)),
        { face = "plain", align = "center", wrap = P.NOTE_W, track = 0.4 })
end
Page.draw_note = draw_note
-- The second line, when it is one with a key.
function Page._second(self, line)
    if line ~= self.line2 then
        self.line2 = line
        local r = P.parse(line and self.fit and self.fit(line) or line)
        self.said2 = r and r.kind == "key" and r or nil
    end
    return self.said2
end
function Page._project(self, x, y, z)
    if not x or not self.port.project then return nil end
    local ok, sx, sy = pcall(self.port.project, x, y, z)
    if not ok or type(sx) ~= "number" or type(sy) ~= "number" or sx ~= sx or sy ~= sy then return nil end
    if sx < 0 or sx > 1 or sy < 0 or sy > 1 then return nil end
    return sx, sy
end

return require("vcl_memory").page("vcl_prompt_near", Page)
