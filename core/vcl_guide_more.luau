-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_guide that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local Guide = require("vcl_guide")
local Page = {}

function Page._keep(self)
    self.first = false
    pcall(self.o.prefs.set, "g", (self.on and "+" or "-") .. self.did)
end
function Page._mark(self, letter)
    if self:has(letter) then return false end
    self.did = self.did .. letter
    self:_keep()
    self.log("VCL|GUIDE|done|" .. letter)
    return true
end
function Page.words(self, text) return (string.gsub(text, "{APP}", self.key)) end
-- The step to do now, or nil when all are done. "Save" does not hold the others back once it was said: whether the
-- player saved is only seen when he loads that game again.
function Page.next(self)
    for _, s in ipairs(Guide.STEPS) do
        if not self:has(s.id) and not (s.id == "s" and self:has("t")) then return s end
    end
    return nil
end
-- On or off, from the menu.
function Page.set(self, on)
    self.on = on == true
    self.card = nil
    self:_keep()
    self.log("VCL|GUIDE|" .. (self.on and "on" or "off"))
end
-- What the player has done since the last look. Returns true when a step was done.
function Page._notice(self, f)
    local new = false
    if self.gen ~= f.gen then
        self.gen, self.where, self.pieces = f.gen, nil, nil
        self.calm = 0
        if (f.homes or 0) > 0 then
            -- The game came with homes: they were saved.
            self:_mark("b")
            self:_mark("s")
        end
    elseif (f.homes or 0) > 0 then
        new = self:_mark("b") or new
    end
    if f.rented then new = self:_mark("r") or new end
    if f.inside then
        new = self:_mark("e") or new
        -- A furnished home counts for nothing: one piece more than when he came in.
        if self.where == f.inside and self.pieces and (f.pieces or 0) > self.pieces then new = self:_mark("p") or new end
        self.pieces = f.pieces or 0
    end
    self.where = f.inside
    return new
end
-- The card of the first launch, for vcl_hud (Hud.note), or nil. The keys first: that is what has to be remembered.
function Page.note(self)
    if not self.card or self.o.busy() then return nil end
    local w = Guide.WELCOME
    local keys = { { self.key, "Open VCL: start with the Guide" } }
    if self.key == "M" then keys[2] = { "O", "The same pages, as a side menu" } end
    keys[#keys + 1] = { "E", "At a door: go in or out" }
    return { title = w.title, name = w.name, text = w.text, keys = keys, left = Guide.CARD - self.card.age }
end

return require("vcl_memory").page("vcl_guide_more", Page)
