-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_prompt that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local P = require("vcl_prompt")
local min = math.min
local own = require("vcl_prompt")._own
local tint, letters, words, halo, disc, button, cap_width, cap, far = own.tint, own.letters, own.words, own.halo, own.disc, own.button, own.cap_width, own.cap, own.far
local Page = {}

-- The movement, said for the device in his hands.
function Page.moved(how, device)
    if not how then return nil end
    return (string.gsub(how, "the mouse or the right stick", device == "pad" and "the right stick" or "the mouse"))
end
-- What the game's own prompt says.
function Page.label(said)
    return P.capitals(said.words) .. (said.count and "  " .. said.count or "")
end
-- The dot alone.
function Page.dot(D, cx, cy, a)
    halo(D, cx - P.DOT * 1.4, cy - P.DOT * 1.4, P.DOT * 2.8, P.DOT * 2.8, a)
    disc(D, cx, cy, P.DOT, a)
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
Page.draw_work = draw_work
-- Left for the session, for a reason. What is still in the game is taken back all the same (see poll).
function Page._leave(self, why)
    if not self.native then return end
    self.native, self.why = false, why
    pcall(self.log, "VCL|PROMPT|NATIVE|OFF|" .. tostring(why))
end
function Page._native(self)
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
-- Nothing of ours stays in the game. Returns true when that is so.
function Page.close(self)
    self.native, self.want, self.shown, self.dots, self.a, self.g, self.hit = false, nil, nil, {}, 0, 0, false
    pcall(self._drop, self)
    return self:_settle()
end

return require("vcl_memory").page("vcl_prompt_more", Page)
