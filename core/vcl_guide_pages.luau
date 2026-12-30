-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- The pages of the Guide (vcl_guide): what VCL is, the first things to do, "How do I...?". Loaded when they are opened.
-- One line of a page is one row of a menu. Kept short: the side menu shows a page of this kind whole, without scrolling, and
-- the game draws a limited number of letters in a frame (checked by the tests). Plain ASCII.
-- {APP} is the key that opens VCL on this computer.
-- Common subset of Luau and Lua 5.1.

local Pages = {}

-- "How do I...?": { name, line, line..., title = a shorter name for the head of the page }
Pages.HOW = {
    { "Buy a home", "Press {APP} and choose a home for sale, or Guide, Buy a home.", "Choose Buy and say Yes. BuckMe pays.",
        "Set GPS on its page shows the way." },
    { "Go in and out", "Walk up to the door of your home and press E.", "Inside, press E at the same door to leave.",
        "Stuck inside? Homes at doors, Leave this home." },
    { "Furnish", "Go into your home. Press O, Furnishing, Catalog.", "Aim, left click: placed. Right click: cancel.",
        "Then B: another one like it. C: the catalog.",
        "To move a piece: Furnishing, Edit mode.", "Mistake? Ctrl+Z in Edit mode, or Undo." },
    { title = "Paint", "Paint and change the look", "On the page of your home: Materials and light.", "The price is said before any paid work.",
        "By hand: Renovations, Paint it myself." },
    { "Rent a home out", "Furnish it first: it needs a bed.", "On its page: Put up for rent.", "A tenant comes in a few minutes, then pays rent.",
        "To take it back: End the lease." },
    { "Repair", "A tenant writes to you: open the Inbox.", "Send a contractor, or Do it myself.",
        "Yourself: buy the parts, go in, press E at the spot." },
    { title = "Keep a car", "Keep a car in my garage", "Most homes have a parking place: see their page.", "My Garages & Parking, your garage: Locate Garage.",
        "Drive in, stop on your place, press E. Save.", "Repair, paint, more places: Purchase Upgrade." },
    { title = "My own villa", "Build my own villa", "Buy a villa, or a building plot when one is for sale.", "Draw the house in VCL Studio (Villas).", "Close the game. In the Studio: Send to the game.",
        "On its page: Building works, then order your plan." },
    { "Sell a home", "No tenant? On its page, choose Sell.", "The price is on the button: about 80 % of what you paid.", "Its furniture goes with it." },
    { title = "Plan from the Studio", "Import a plan from VCL Studio", "Close the game. In the Studio: Send to the game.", "Start the game and go into that home.",
        "Press O, Furnishing, VCL Studio, Import.", "Not as you like? Undo takes it back." },
    { title = "Save and recover", "Save and recover my homes", "Save your game as usual: your homes are in it.", "Home gone? Load a save made after you bought it.",
        "Keep copies of your saves in a safe place." },
    { "Uninstall VCL", "Sell your homes first: removing VCL pays nothing back.", "Save, then close the game.",
        "Follow UNINSTALL.md, in the folder you downloaded." },
}

Pages.STUDIO = { "Draw homes in your web browser. In the VCL folder: studio, Start-VCL-Studio.",
    "From a home: O, Furnishing, VCL Studio, Export. In the Studio: From the game.",
    "Close the game. In the Studio: Send to the game.",
    "Back in the home: VCL Studio, Import." }

Pages.CREATE = { "Go to a real door, or stand on flat free ground.", "Choose a size below. Creating is free.",
    "The home is then for sale: visit it, then buy it." }

local function lines(self, UI, list)
    local rows = {}
    for i, text in ipairs(list) do rows[#rows + 1] = UI.info("Step " .. i, self:words(text)) end
    return rows
end

-- One topic as rows. i: its place in Pages.HOW (from 1).
function Pages.topic(self, UI, i)
    local t, list = Pages.HOW[i], {}
    for k = 2, #t do list[k - 1] = t[k] end
    return lines(self, UI, list)
end

-- c: tag(row, kind, data) ; lazy(UI, title, fill) ; close() ; what the menu can lead to, each optional:
--    listings: the row of the ready-made homes ; sale, mine: the rows of the homes for sale, of the player's ;
--    homes: the row "Homes at doors" ; furnish: the row that opens Furnishing ; portfolio, letting: rows
-- A row that is already in the menu is shown here as well: it is the same row, it does the same thing.
function Pages.root(self, UI, c)
    local rows = {}
    local function page(key, label, title, fill)
        rows[#rows + 1] = c.tag(UI.submenu(label, c.lazy(UI, title, fill)), "guide_page", { key = "guide:" .. key })
    end
    local function put(out, list, most)
        for i, r in ipairs(list or {}) do if i <= (most or 99) then out[#out + 1] = r end end
    end
    local s = self:next()
    if self.on and s then rows[1] = UI.info("Next step", s.name) end
    local mine = #(c.mine or {})
    page("buy", mine == 0 and "Buy my first home" or "Buy a home", "Buy a home", function()
        local out = lines(self, UI, { "Choose a home. Nothing is paid before you say Yes.", "Then go to its door and press E." })
        if c.listings then out[#out + 1] = c.listings end
        put(out, c.sale, 6)
        if not c.listings and #(c.sale or {}) == 0 then out[#out + 1] = UI.info("For sale", "Nothing right now: create a home") end
        return out
    end)
    page("create", "Create an apartment", "Create an apartment", function()
        local out = lines(self, UI, Pages.CREATE)
        if c.homes then out[#out + 1] = c.homes else out[#out + 1] = UI.info("Not now", "Homes cannot be created right now") end
        return out
    end)
    if c.furnish then rows[#rows + 1] = c.furnish end
    page("studio", "Learn VCL Studio", "VCL Studio", function() return lines(self, UI, Pages.STUDIO) end)
    page("mine", "Manage my homes", "My homes", function()
        local out = {}
        if mine == 0 then return { UI.info("My homes", "None yet. Start with: Buy my first home") } end
        if c.portfolio then out[1] = c.portfolio end
        put(out, c.mine)
        put(out, c.letting)
        return out
    end)
    page("how", "How do I...?", "How do I...?", function()
        local out = {}
        for i, t in ipairs(Pages.HOW) do
            out[i] = c.tag(UI.submenu(t[1], c.lazy(UI, t.title or t[1], function() return Pages.topic(self, UI, i) end)), "guide_page", { key = "how:" .. i })
        end
        return out
    end)
    page("keys", "Keys", "Keys", function()
        local out = { UI.info(self.key, "Open VCL") }
        if self.key ~= "O" then out[2] = UI.info("O", "The same pages, as a side menu") end
        out[#out + 1] = UI.info("E", "At a door or a garage: go in or out")
        out[#out + 1] = UI.info("In a menu", "Arrows, Enter to open, Backspace to go back")
        out[#out + 1] = UI.info("Close a menu", "Backspace on its first page")
        out[#out + 1] = UI.info("In Furnishing", "The keys are at the foot of the screen")
        return out
    end)
    rows[#rows + 1] = UI.toggle("Tell me the next step", self.on, function(on) self:set(on) end)
    return rows
end

return require("vcl_memory").page("vcl_guide_pages", Pages)
