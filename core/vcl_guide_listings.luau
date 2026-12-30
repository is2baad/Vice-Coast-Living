-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- "Furnished homes": the page of the homes that are sold ready to live in, on the side menu and in the app. Loaded when it
-- is opened. It knows nothing of how such a home is made: that is behind `src`, given by the entry script.
--
-- src (vcl_listings, its desk): list() -> the homes whose door was seen in the game: { { id, name, place, type ("Studio", "Loft"...: a word the player knows), w, d (metres), price,
--                    pieces (how much furniture), includes { "Kitchen", "Bathroom", ... } (optional), about (optional),
--                    taken = true when it is no longer for sale (optional), mine = true when he bought it (optional) } }
--      discover() -> the same for the homes whose door was not seen in the game yet (optional): said on a page of their own
--      buy(id) -> true, { name, x, y, z } (its door): the purchase is on its way, its result is told as for any home
--      (Menu.announce) ; or false and a code of Page.WHY (or one of Menu.message)
--      door(id) -> { x, y, z } or nil: to go and see the place first (optional)
--      parking(id) -> what there is for his car, in a few words, or nil (optional)
-- o: UI, tag(row, kind, data), lazy(UI, title, fill), money(n), balance() -> n (< 0: unknown), why(code, name) -> text,
--    waypoint(entry, name) (says it itself), route(entry) (says nothing), log(text)
-- Plain ASCII. Common subset of Luau and Lua 5.1.

local Page = {}

Page.TITLE = "Furnished homes"
Page.WHY = {
    taken = "This home is no longer for sale. Choose another one.",
    door_taken = "One of your homes stands at this door. Sell or move that one first.",
    full = "You have as many homes as the mod can hold. Sell or remove one first.",
    furniture = "There is no room left in the save for its furniture. Sell a home or remove furniture first.",
    not_kept = "VCL cannot write its file on the disk, so this home would be lost. Nothing was taken.",
    not_ready = "Not possible right now. Try again in a moment.",
}

local function size(h) return string.format("%g x %g m, %d m2", h.w, h.d, math.floor(h.w * h.d + 0.5)) end

function Page.refusal(o, code, name)
    if Page.WHY[code] then return Page.WHY[code] end
    local said = o.why and o.why(code, name) or nil
    return said or Page.WHY.not_ready
end

-- One home: what it is, what is in it, what it costs, then the two things to do.
function Page.home(o, src, h)
    require("vcl_memory").ready("vcl_skyline", "vcl_project", "vcl_studio_link")        -- (what a purchase asks for, loaded while he reads)
    local UI = o.UI
    local rows = {}
    if h.about then rows[#rows + 1] = UI.info("About", h.about) end
    rows[#rows + 1] = UI.info("Place", h.place)
    rows[#rows + 1] = UI.info(h.type, size(h))          -- (one row for both: with a parking the price and "Buy" were pushed out of sight)
    local inside = h.includes and #h.includes > 0 and table.concat(h.includes, ", ") or nil
    rows[#rows + 1] = UI.info("Included", (h.pieces and (h.pieces .. " pieces of furniture") or "All its furniture") .. (inside and (": " .. inside) or ""))
    local okP, parking = pcall(function() return src.parking and src.parking(h.id) or nil end)
    if okP and parking then rows[#rows + 1] = UI.info(string.find(parking, "^Private") and "Garage" or "Parking", parking) end
    -- (the price is on the button: with a row of its own as well, the menu had no room left to show "Buy" under the GPS)
    if h.mine or h.taken then rows[#rows + 1] = UI.info("Price", o.money(h.price)) end
    if src.door and o.waypoint then
        rows[#rows + 1] = UI.action("Set GPS", function()
            local okD, at = pcall(src.door, h.id)
            if okD and type(at) == "table" then return o.waypoint(at, h.name) end
            UI.notify("The way to this place is not known. Its place is written above.")
        end)
    end
    if h.mine or h.taken then
        rows[#rows + 1] = UI.info("Buy", h.mine and "It is yours already" or "No longer for sale")
        return rows
    end
    local parts = o.parts and o.parts(h.price)          -- dearer than what BuckMe can hold (vcl_payments): nothing is taken here
    rows[#rows + 1] = o.tag(UI.action((parts and "Buy it in parts, furnished, for " or "Buy furnished: ") .. o.money(h.price), function()
        local now = o.balance()
        if now >= 0 and now < h.price and not parts then
            return UI.notify("Your BuckMe balance is short by " .. o.money(h.price - now) .. " for this home.")
        end
        UI.confirm("Buy this home?", h.name .. ", " .. h.place .. ".\n" .. (parts and "BuckMe cannot hold its price: you pay in parts, on its page. Nothing is taken now." or o.money(h.price) .. " from BuckMe, furniture included."
            .. (now >= 0 and ("\nLeft on BuckMe: " .. o.money(now - h.price) .. ".") or "")), function(yes)
            if not yes then return end
            local ok, bought, at = pcall(src.buy, h.id)
            if not ok then
                if o.log then o.log("VCL|LISTINGS|ERROR|" .. tostring(h.id) .. "|" .. tostring(bought)) end
                return UI.notify(Page.WHY.not_ready)
            end
            if bought ~= true then
                if o.log then o.log("VCL|LISTINGS|refused|" .. tostring(h.id) .. "|" .. tostring(at)) end
                return UI.notify(Page.refusal(o, at, h.name))
            end
            -- Nothing is said here: the answer of the bank is, in a moment (two messages would cover each other).
            if type(at) == "table" and o.route then pcall(o.route, at) end
        end)
    end), "primary")
    return rows
end

-- The rows of these homes, the cheapest first. A home already sold stays out, one of the player's own too.
local function cards(o, src, list)
    local UI, free, rows = o.UI, {}, {}
    for _, h in ipairs(list) do if not h.taken and not h.mine then free[#free + 1] = h end end
    table.sort(free, function(a, b) return a.price ~= b.price and a.price < b.price or a.price == b.price and a.id < b.id end)
    for _, h in ipairs(free) do
        local row = UI.submenu(h.name, o.lazy(UI, h.name, function() return Page.home(o, src, h) end))
        row.badge = o.money(h.price)                -- the side menu writes it on the right
        row.detail = h.type .. " in " .. h.place .. ". " .. size(h) .. "."
        rows[#rows + 1] = o.tag(row, "listing", { key = "listing:" .. tostring(h.id), name = h.name, price = o.money(h.price),
            line = h.type .. ", " .. math.floor(h.w * h.d + 0.5) .. " m2, " .. h.place })
    end
    return rows
end

-- The page. The homes nobody has checked in the game yet are behind a row that says so.
function Page.rows(o, src)
    local UI = o.UI
    local okL, list = pcall(src.list)
    local okD, more = true, nil
    if src.discover then okD, more = pcall(src.discover) end
    if not okL or type(list) ~= "table" or not okD then
        if o.log then o.log("VCL|LISTINGS|ERROR|list|" .. tostring(okL and more or list)) end
        return { UI.info("Not now", "This page could not be opened. Try again in a moment") }
    end
    local rows, new = cards(o, src, list), type(more) == "table" and cards(o, src, more) or {}
    if #rows == 0 then
        if #new > 0 then
            rows[1] = UI.info("New places", "Nobody has checked their doors in the game yet. See the place before you buy")
            for _, r in ipairs(new) do rows[#rows + 1] = r end
        else
            rows[1] = UI.info("All sold", "You own them all, or their doors are taken")
        end
    elseif #new > 0 then
        rows[#rows + 1] = o.tag(UI.submenu("New places  (" .. #new .. ")", o.lazy(UI, "New places", function()
            table.insert(new, 1, UI.info("New places", "Nobody has checked their doors in the game yet. See the place before you buy"))
            return new
        end)), "listing_page", { key = "listings:new" })
    end
    return rows
end

return require("vcl_memory").page("vcl_guide_listings", Page)
