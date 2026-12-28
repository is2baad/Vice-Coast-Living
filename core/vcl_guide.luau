-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL Guide: the first steps of a new player. A card at the very first launch, then one line at a time: what he has just
-- done, what comes next. It never takes a key, never holds the player, never asks a question, and it can be turned off.
--
-- This part watches and is small. The pages (vcl_guide_pages) are only loaded when the player opens the Guide.
--
-- What is kept, for all the saves of this computer, is one short text (`prefs`, key "g"): "+" (it speaks) or "-" (it
-- does not), then one letter for each thing already done or said:
--   w  the card was shown (or was not needed)      b  a home bought      e  a home of his entered
--   p  a piece of furniture placed                 s  a game loaded with his homes in it: he had saved
--   t  told to save                                r  a home put up for rent
-- An unknown letter is kept as it is. No text at all: the first launch.
-- Logic only: the game is reached through the functions given to Guide.new. Common subset of Luau and Lua 5.1.

local Skin = require("vcl_ui")

local Guide = {}
Guide.__index = Guide

Guide.EVERY = 1         -- seconds between two looks
Guide.CALM = 20         -- seconds of play after a load before anything is said (a line shown while the game loads is lost)
Guide.AFTER = 9         -- seconds left to the message of the action itself before the next step is said
Guide.CARD = 22         -- seconds the card stays; it leaves earlier when a menu of VCL opens
Guide.CARD_SEEN = 4     -- seconds after which the card counts as seen

-- The steps, in order. {APP} is the key that opens VCL here, filled in by Guide:words.
Guide.STEPS = {
    { id = "b", name = "Get your first home", say = "First step: a home of your own. Press {APP}, then Guide." },
    { id = "e", name = "Go into your home", say = "Next: go to the door of your home and press E. Its page has Set GPS." },
    { id = "p", name = "Place a piece of furniture", say = "Next: furnish it. Press O, then Furnishing, then Catalog." },
    { id = "s", name = "Save your game", say = "Next: save your game as usual. Your homes are kept in that save." },
    { id = "r", name = "Rent a home out", say = "Next: rent a home out, on its page: Put up for rent. It needs a bed." },
}
Guide.DONE = "That was the last step. The Guide stays in the menu, with How do I...?"
Guide.HOMES = "New: a Guide, with How do I...? Press {APP} to find it in the menu."

Guide.WELCOME = {
    title = "WELCOME",
    name = "VICE COAST LIVING",
    text = "Buy, create, furnish and rent out your own homes. Everything is paid from your BuckMe balance.",
}

-- o: prefs { get(key), set(key, value) } ; key: the key that opens VCL ("M", or "O" beside a room builder)
--    look() -> nil while the game is not ready, else { gen = the save loaded, homes = how many are his, inside = the id of
--              the home of his he stands in or nil, pieces = the furniture of that home, rented = true when one is let or offered }
--    busy() -> true while a menu, a placement or a passage is on the screen
--    say(text) ; log(text)
function Guide.new(o)
    local self = setmetatable({ o = o, key = o.key or "M", log = o.log or function() end, age = 0, calm = 0, wait = 0, card = nil }, Guide)
    local ok, kept = pcall(o.prefs.get, "g")
    kept = ok and kept or nil
    self.first = type(kept) ~= "string" or not string.find(kept, "^[+-]")
    self.on = self.first or string.sub(kept, 1, 1) == "+"
    self.did = self.first and "" or string.sub(kept, 2, 24)
    return self
end

function Guide:has(letter) return string.find(self.did, letter, 1, true) ~= nil end

function Guide:_keep()
    self.first = false
    pcall(self.o.prefs.set, "g", (self.on and "+" or "-") .. self.did)
end

function Guide:_mark(letter)
    if self:has(letter) then return false end
    self.did = self.did .. letter
    self:_keep()
    self.log("VCL|GUIDE|done|" .. letter)
    return true
end

function Guide:words(text) return (string.gsub(text, "{APP}", self.key)) end

-- The step to do now, or nil when all are done. "Save" does not hold the others back once it was said: whether the
-- player saved is only seen when he loads that game again.
function Guide:next()
    for _, s in ipairs(Guide.STEPS) do
        if not self:has(s.id) and not (s.id == "s" and self:has("t")) then return s end
    end
    return nil
end

-- On or off, from the menu.
function Guide:set(on)
    self.on = on == true
    self.card = nil
    self:_keep()
    self.log("VCL|GUIDE|" .. (self.on and "on" or "off"))
end

-- What the player has done since the last look. Returns true when a step was done.
function Guide:_notice(f)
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

-- Every tick. Costs nothing once the guide is off, and one look a second otherwise.
function Guide:tick(dt)
    if not self.on then return end
    dt = math.max(0, math.min(dt or 0, 0.25))
    local card = self.card
    if card then
        card.age = card.age + dt
        if card.age >= Guide.CARD_SEEN then self:_mark("w") end
        if card.age >= Guide.CARD or card.age >= Guide.CARD_SEEN and self.o.busy() then
            self.card = nil
            self.wait = Guide.AFTER
        end
    end
    self.age = self.age + dt
    if self.age < Guide.EVERY then return end
    local gone = self.age
    self.age = 0
    local f = self.o.look()
    if type(f) ~= "table" then
        self.calm = 0
        return
    end
    if self.gen == nil and self.first and (f.homes or 0) > 0 then
        -- He played with VCL before the Guide came: one line, and no steps.
        self.did, self.on, self.veteran = "wbs", true, true
    end
    if self:_notice(f) then self.wait = Guide.AFTER end
    if self.o.busy() then return end                    -- nothing is said over a menu; the time does not run either
    self.calm = self.calm + gone
    if self.calm < Guide.CALM then return end
    if self.veteran then
        self.veteran, self.on = nil, false
        self:_keep()
        self.o.say(self:words(Guide.HOMES))
        self.log("VCL|GUIDE|said|homes")
        return
    end
    if not self:has("w") then
        if not card then
            self.card = { age = 0 }
            self.log("VCL|GUIDE|card")
        end
        return
    end
    if self.card then return end
    self.wait = self.wait - gone
    if self.wait > 0 then return end
    local s = self:next()
    if not s then
        self.on = false
        self:_keep()
        self.o.say(Guide.DONE)
        self.log("VCL|GUIDE|said|end")
    elseif self.said ~= s.id then
        -- Once a session for each step: a player who does something else is left in peace.
        self.said = s.id
        self.o.say(self:words(s.say))
        self.log("VCL|GUIDE|said|" .. s.id)
        if s.id == "s" then
            self:_mark("t")
            self.wait = Guide.CARD * 3
        end
    end
end

-- The card of the first launch, for vcl_hud (Hud.note), or nil. The keys first: that is what has to be remembered.
function Guide:note()
    if not self.card or self.o.busy() then return nil end
    local w = Guide.WELCOME
    local keys = { { self.key, "Open VCL: start with the Guide" } }
    if self.key == "M" then keys[2] = { "O", "The same pages, as a side menu" } end
    keys[#keys + 1] = { "E", "At a door: go in or out" }
    return { title = w.title, name = w.name, text = w.text, keys = keys, left = Guide.CARD - self.card.age }
end

-- The Guide beside the rest of VCL, as vcl.luau starts it. o: UI (vcl_ui), core, rentals, prefs, key, log ;
--    quiet() -> true while nothing of VCL may be drawn (a shot being filmed), optional ; furnish() -> VCL Interiors or nil ; remote() -> vcl_remote_runtime or nil ; app() -> the app that is open, or nil.
-- Gives the guide, with step(dt) for each tick. The card is drawn by the library's own frame, and only while there is one.
function Guide.start(o)
    local UI, core = o.UI, o.core
    local hud = nil
    local self = Guide.new({ key = o.key, prefs = o.prefs, log = o.log, say = function(text) UI.notify(text) end,
        busy = function()
            if UI.busy() == true or o.app() ~= nil or o.quiet and o.quiet() == true then return true end
            local f, r = o.furnish(), o.remote()
            return f ~= nil and (f.busy() == true or f.capture ~= nil) or r ~= nil and r.job ~= nil
        end,
        look = function()
            if not core.ready then return nil end
            local homes = 0
            for _ in pairs(core.state.owned) do homes = homes + 1 end
            local f, r = o.furnish(), o.remote()
            local id = r and r.inside or f and f.where() or nil
            if id and not core:owns(id) then id = nil end
            local let = false
            for home in pairs(core.state.owned) do if o.rentals:status(home) then let = true end end
            return { gen = core.gen, homes = homes, inside = id, pieces = id and f and f.interiors:count(id) or 0, rented = let }
        end })
    function self.step(_, dt)
        self:tick(dt)
        if self.card and not hud and UI.hud then
            hud = UI.hud(function()
                local p = self:note()
                if p and not Skin.note(UI, p) then
                    self.card = nil                         -- it cannot be drawn here: said in one line instead
                    self:_mark("w")
                    UI.notify(self:words("Vice Coast Living is ready. Press {APP}, then Guide, to start."))
                end
            end)
        elseif hud and not self.card then
            hud:remove()
            hud = nil
        end
    end
    return self
end

-- The row of the menus: "Guide", with the next step in its name while it is on. c: see vcl_guide_pages.
function Guide:row(UI, c)
    local s = self.on and not self.veteran and self:next() or nil
    local menu = c.lazy(UI, "Guide", function() return require("vcl_guide_pages").root(self, UI, c) end)
    return c.tag(UI.submenu("Guide" .. (s and (": " .. s.name) or ""), menu), "guide", { key = "guide", next = s and s.name or nil })
end

return Guide
