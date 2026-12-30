-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- "My Garages & Parking", for the side menu and for the app: the places of the player, his cars and his equipment, and what he may
-- buy. Loaded when it is opened. It decides nothing: rules, prices and refusals are those of vcl_garage.
-- c: { UI, tag(row, kind, data), lazy(UI, title, fill), money(n), balance() -> n (< 0: unknown), waypoint(entry, name) (says it itself),
--      done(text, up): says it ; the app stays on the page, or goes up so many pages, the side menu closes ;
--      where(id) -> { x, y, z, area, home } or nil (the street entrance of a parking),
--      rentals (vcl_rentals, optional: who has a place that is let) ;
--      names { get(id), set(id, name) -> bool } (optional), workshop (vcl_workshop, optional), clear() (optional: the world without the blur of the menu) }
-- Plain ASCII. Common subset of Luau and Lua 5.1.

local G = require("vcl_garage")
local Page = {}

Page.TITLE = "My Garages & Parking"
Page.KIND = { driveway = "Driveway, in the open air", residential = "Residential parking", hotel = "Hotel parking", private = "Private garage",
    workshop = "Workshop", collector = "Private collection", industrial = "Industrial parking" }
Page.KIT = { { "repair", "Repair Station", "Fix a parked car by hand." }, { "paint", "Paint Station", "Give a parked car another color." },
    { "custom", "Customization", "Other rims, and their color. Not every car takes them." } }
Page.BAY = { "workshop", "Private Workshop Bay", "Your own wide place, with tools, tires, a compressor, a jack, a shelf and brighter lamps. Repair and paint the car on it, or change its rims." }
-- There is no keyboard on the tablet: a garage takes one of these names.
Page.CARS = { "The Daily", "Weekend Car", "The Old One", "Race Car", "Work Truck", "First Love", "Lucky", "Thunder", "Not For Sale", "Getaway Car" }
Page.NAMES = { "City Parking", "Home Garage", "The Basement", "The Vault", "Weekend Cars", "Work Cars", "The Collection", "Night Garage", "Beach Garage", "Workshop" }

local function plate(c) return c.plate and c.plate ~= "" and c.plate or "no plate" end
local function count(n, one) return n .. " " .. one .. (n == 1 and "" or "s") end
local function name_of(c, p)
    local own = c.names and c.names.get(p.id) or nil
    return own or p.name or p.id
end
Page.name_of = name_of
local function kind_of(p) return Page.KIND[p.outdoor and "driveway" or p.kind] or "Garage" end
local function free_of(p) return math.max(0, (p.mine or 0) - (p.used or 0) - #(p.let or {})) end
-- How many places there are: a workshop bay counts once it is his (the listing of the home does not count it either).
local function total_of(p) return math.max(p.mine or 0, p.total - (p.bays or 0) + (p.bay and 1 or 0)) end
-- The small line under a garage: whose it is (two homes can have a "Compact Residential Parking" each), and the room left.
local function line_of(c, g, p, first)
    local e, more = p.home and g.core and g.core.index[p.home], 0
    for _, id in ipairs(p.homes or {}) do if id ~= p.home and g:_owned(id) then more = more + 1 end end
    first = first or e and e.name .. (more > 0 and " and " .. count(more, "other home") or "") or kind_of(p)
    return first .. " - " .. free_of(p) .. " free of " .. p.mine .. (#(p.let or {}) > 0 and ", " .. #p.let .. " let" or "")
end

-- Asks, with what it leaves him, then does it.
local function buy(c, g, place, what, title, text, after)
    local amount, why = g:price(place, what)
    if not amount then return c.UI.notify(G.say(why)) end
    local now = c.balance()
    if now >= 0 and now < amount then return c.UI.notify("Your BuckMe balance is short by " .. c.money(amount - now) .. ".") end
    c.UI.confirm(title, text .. "\n" .. c.money(amount) .. " from BuckMe." .. (now >= 0 and "\nLeft on BuckMe: " .. c.money(now - amount) .. "." or ""), function(yes)
        if not yes then return end
        local ok, code = g:buy(place, what)
        c.done(ok and after or G.say(code))
    end)
end

local function gps(c, p)
    local at = c.where and c.where(p.id) or nil
    return at and c.UI.action("Locate Garage", function() c.waypoint({ x = at.x, y = at.y, z = at.z }, name_of(c, p)) end) or nil
end

-- What a car is called ; and its plate with it when another one here has the same name.
local function title(g, k) return g.title and g:title(k) or plate(k) end
-- (cars: all the cars of the page. Their names are read once, and counted: not again for each of them)
local function titles_in(g, cars)
    local names, many = {}, {}
    for i, k in ipairs(cars) do
        names[i] = title(g, k)
        many[names[i]] = (many[names[i]] or 0) + 1
    end
    for i, k in ipairs(cars) do if many[names[i]] > 1 then names[i] = names[i] .. " (" .. plate(k) .. ")" end end
    return names
end

-- The two answers to a look that is only tried, on top of every page that shows one. Without the workshop it is paid here ; with it, the work is
-- done by hand at the car, and paid with its last gesture. A page is made once, when it is opened: they are always there.
local function answers(c, g, uid, rows)
    local UI = c.UI
    table.insert(rows, 1, c.tag(UI.action("Keep it: " .. c.money(G.PRICE.respray), function()
        if not g.session or g.session.uid ~= uid then return UI.notify("Pick a color or rims first.") end
        UI.confirm("Keep this look?", c.money(G.PRICE.respray) .. " from BuckMe, for all you changed." .. (c.workshop and "\nYou do the work at the car. It is paid with the last gesture." or ""), function(yes)
            if not yes then return end
            if c.workshop then
                local ok, code = c.workshop:start(uid)
                if not ok then return UI.notify(c.workshop.say and c.workshop.say(code) or G.say(code)) end
                return c.done(code == "kept" and "The car has its new look." or "Close this and press E at the car.")
            end
            local ok, code = g:confirm()
            UI.notify(ok and "The car has its new look." or G.say(code))
        end)
    end), "primary"))
    table.insert(rows, 2, UI.action("Put it back", function()
        local on = g.session and g.session.uid == uid
        if on then g:cancel() end
        UI.notify(on and "The car has its own look again. Nothing was paid." or "The car has its own look.")
    end))
    return rows
end

-- One coat: the colors, seen on the car at once, then paid or given back.
local function coat(c, g, uid, n, title)
    local UI = c.UI
    return c.tag(UI.submenu(title, c.lazy(UI, title, function()
        local list, why
        if c.workshop then list, why = c.workshop:colors(uid, n) else list, why = g:colors(uid, n) end
        if not list then return { UI.info("Paint", why == "wait" and "Reading the colors. Open this page again in a moment" or G.say(why)) }, why == "wait" end
        local rows = {}
        for _, k in ipairs(list) do
            rows[#rows + 1] = UI.action(k.name, function()
                local ok, code = g:preview(uid, n, k.part)
                if ok and c.clear then c.clear() end
                UI.notify(ok and (k.name .. ": look at the car. Not paid yet.") or G.say(code))
            end)
        end
        return answers(c, g, uid, rows)
    end)), "letting", { key = "garage:coat:" .. n })
end

-- rows: what there is to try.
local function preview(c, g, uid, rows)
    rows[#rows + 1] = c.UI.info("Free to try", "Walk away and the car has its own look again")
    return answers(c, g, uid, rows)
end

local function paint(c, g, uid) return preview(c, g, uid, { coat(c, g, uid, 1, "Main color"), coat(c, g, uid, 2, "Second color") }) end

local function rims(c, g, uid)
    local UI, rows = c.UI, {}
    local list, why = g:rims(uid)
    if not list then return { UI.info("Rims", G.say(why)) } end
    for _, r in ipairs(list) do
        rows[#rows + 1] = UI.action(r.name, function()
            local ok, code = g:preview_rim(uid, r.part)
            if ok and c.clear then c.clear() end
            UI.notify(ok and (r.name .. ": look at the car. Not paid yet.") or G.say(code))
        end)
    end
    rows[#rows + 1] = coat(c, g, uid, 3, "Rim color")
    return preview(c, g, uid, rows)
end

-- What the repair of a car would cost, part by part. The work itself is done at the car, by hand.
-- "Belville House Driveway" -> "Belville House": what is left tells it apart, unless two of a list are alike then.
local function short(name)
    for _, end_ in ipairs({ " Driveway", " Parking", " Garage" }) do
        if #name > #end_ + 2 and string.sub(name, -#end_) == end_ then return string.sub(name, 1, -#end_ - 1) end
    end
    return name
end
local function shorter(names)
    local n, out = {}, {}
    for i, name in ipairs(names) do out[i] = short(name) n[out[i]] = (n[out[i]] or 0) + 1 end
    for i, name in ipairs(names) do if n[out[i]] > 1 then out[i] = name end end
    return out
end
-- Where a car can go: one row for each garage of his with a free place it fits.
local function transfer(c, g, k)
    local UI, rows = c.UI, {}
    local targets, names = g:targets(k.uid) or {}, {}
    local plain, alike = {}, {}
    for i, t in ipairs(targets) do
        local name, at = c.names and c.names.get(t.place) or t.name, c.where and c.where(t.place) or nil
        plain[i], alike[name] = name, (alike[name] or 0) + 1
        names[i] = at and at.home and not string.find(name, at.home, 1, true) and at.home .. ", " .. name or name
    end
    -- (he can have several alike: then with the home)
    for i, name in ipairs(plain) do if alike[name] > 1 then plain[i] = names[i] end end
    local labels = shorter(plain)
    for i, t in ipairs(targets) do
        local name = names[i]
        rows[#rows + 1] = UI.action(labels[i] .. ", place " .. t.n, function()
            UI.confirm("Move this car?", plate(k) .. " goes to " .. name .. ", place " .. t.n .. ".", function(yes)
                if not yes then return end
                local ok, code = g:transfer(k.uid, t.place, t.n)
                c.done(ok and "The car now has its place at " .. name .. "." or G.say(code), ok and 1)
            end)
        end)
    end
    if #rows == 0 then rows[1] = UI.info("Nowhere else", "No free place fits it. Buy a place, or move another car") end
    return rows
end
-- The other places of this garage it fits: a free one, or that of another car, and the two change places.
local function places(c, g, k, seats)
    local UI, rows = c.UI, {}
    for _, s in ipairs(seats) do
        local other = s.car and g:car(s.car) or nil
        local name = other and title(g, other) or nil
        rows[#rows + 1] = UI.action((s.bay and "Workshop bay " or "Place ") .. s.n .. ": " .. (name and "swap with " .. name or "free"), function()
            UI.confirm(name and "Swap the two cars?" or "Change its place?", title(g, k) .. " goes to place " .. s.n .. "." .. (name and "\n" .. name .. " takes place " .. k.spot .. "." or ""), function(yes)
                if not yes then return end
                local ok, code = g:assign(k.uid, k.place, s.n)
                c.done(ok and (name and "The two cars have changed places." or "Its place is now number " .. s.n .. ".") or G.say(code), ok and 1)
            end)
        end)
    end
    return rows
end
-- There is no keyboard: one of these names, or the one the game has for it.
local function call(c, g, k)
    local UI, rows, own = c.UI, {}, g:model_name(k)
    local function set(name)
        local ok = g:rename(k.uid, name)
        c.done(ok and "This car is now called " .. (name or own) .. "." or "The name could not be kept: the settings file of VCL is full or cannot be written.", ok and 1)
    end
    for _, name in ipairs(Page.CARS) do rows[#rows + 1] = UI.action(name, function() set(name) end) end
    rows[#rows + 1] = UI.action("Original name: " .. own, function() set(nil) end)
    return rows
end

local function car(c, g, k)
    local UI = c.UI
    k = g:car(k.uid) or k
    if c.workshop and c.workshop.warm then c.workshop:warm(k.uid) end
    local code, said = g:status(k.uid)
    local rows = { UI.info(g.model_name and g:model_name(k) or "Plate", plate(k)), UI.info("Place " .. k.spot, said or "") }
    if g.store and g.store.look and g.store:look(k) == "lost" then
        rows[#rows + 1] = UI.info("Look", "Its parts are missing: it is plain for now. Close the game and run Restore-Garage.cmd")
    end
    local l = g.live and g.live[k.uid]
    if l and l.lack then rows[#rows + 1] = UI.info("Parts", count(#l.lack, "part") .. " could not be put back this time. Still remembered.") end
    if code == "out" then
        rows[#rows + 1] = c.tag(UI.action("Bring it back", function()
            UI.confirm("Bring it back?", "It stands on its place again, as you last parked it.", function(yes)
                if not yes then return end
                local ok, why = g:bring_back(k.uid)
                c.done(ok and "The car is back in its garage." or G.say(why))
            end)
        end), "primary")
    end
    if g.can_fetch and g:can_fetch(k.uid) then
        rows[#rows + 1] = c.tag(UI.action("Bring it to the gate", function()
            local ok, why = g:fetch(k.uid)
            if ok then c.done("Your car is at the gate.") else UI.notify(G.say(why)) end
        end), "primary")
    end
    if g:station(k, "repair") and c.workshop then
        rows[#rows + 1] = c.tag(UI.submenu("Repair", c.lazy(UI, "Repair", function() return c.workshop:page(c, k.uid) end)), "letting", { key = "garage:repair:" .. k.uid })
    end
    if g:station(k, "paint") then
        rows[#rows + 1] = c.tag(UI.submenu("Paint", c.lazy(UI, "Paint", function() return paint(c, g, k.uid) end)), "letting", { key = "garage:paint:" .. k.uid })
    end
    if not g:station(k, "repair") and not g:station(k, "paint") and not g:station(k, "custom") then
        rows[#rows + 1] = UI.info("Repair, paint, rims", "Buy a station for this garage first: Purchase Upgrade")
    end
    if g:station(k, "custom") then
        rows[#rows + 1] = c.tag(UI.submenu("Rims", c.lazy(UI, "Rims", function() return rims(c, g, k.uid) end)), "letting", { key = "garage:rims:" .. k.uid })
    end
    local seats = g.seats and g:seats(k.uid, k.place) or {}
    if #seats > 0 then
        rows[#rows + 1] = c.tag(UI.submenu("Change its place", c.lazy(UI, "Change its place", function() return places(c, g, k, g:seats(k.uid, k.place)) end)), "letting", { key = "garage:seat:" .. k.uid })
    end
    rows[#rows + 1] = c.tag(UI.submenu("Transfer", c.lazy(UI, "Transfer", function() return transfer(c, g, k) end)), "letting", { key = "garage:move:" .. k.uid })
    if g.rename and g.names then rows[#rows + 1] = UI.submenu("Rename Car", c.lazy(UI, "Rename Car", function() return call(c, g, k) end)) end
    if code == "unavailable" then
        rows[#rows + 1] = UI.action("Forget this car", function()
            UI.confirm("Forget this car?", "Its mod is missing, so it cannot come back today.\nForgetting it is for good, even if the mod returns.", function(yes)
                if not yes then return end
                UI.confirm("Are you sure?", plate(k) .. " is erased from your garage. This cannot be undone.", function(sure)
                    if not sure then return end
                    local ok, why = g:give_up(k.uid)
                    c.done(ok and "The car is forgotten and its place is free." or G.say(why))
                end)
            end)
        end)
    else
        rows[#rows + 1] = UI.action("Let it go", function()
            UI.confirm("Let this car go?", "It stays where it stands, as an ordinary car.\nThe garage does not keep it any more.", function(yes)
                if not yes then return end
                local ok, why = g:let_go(k.uid)
                c.done(ok and "The car is no longer in your garage." or G.say(why))
            end)
        end)
    end
    return rows
end

-- What he can buy first, then what he has.
local function upgrades(c, g, p)
    for _, q in ipairs(g:places()) do if q.id == p.id then p = q end end
    local UI, rows, has = c.UI, {}, {}
    local function offer(what, label, about)
        if g:has(p.id, what) then has[#has + 1] = UI.info(label, "Yours. " .. about) return end
        local amount = g:price(p.id, what)
        if amount then
            rows[#rows + 1] = UI.action(label .. ": " .. c.money(amount), function()
                buy(c, g, p.id, what, "Buy the " .. label .. "?", about, "The " .. label .. " is yours.")
            end)
        end
    end
    for _, k in ipairs(Page.KIT) do offer(k[1], k[2], k[3]) end
    if not p.outdoor then offer(Page.BAY[1], Page.BAY[2], Page.BAY[3]) end
    -- What he drew in the plan of this garage in VCL Studio: it stands there once it is bought.
    local drawn = g.drawn and g:drawn(p.id) or {}
    for _, k in ipairs(drawn) do
        local d = require("vcl_memory").part("vcl_parking_plan").GEAR[k.key]
        offer(k.what, d.name, d.about)
    end
    local more = (p.mine or 0) < (p.total or 0) and g:price(p.id, "place") or nil
    if more then
        rows[#rows + 1] = UI.action("One more place: " .. c.money(more), function()
            buy(c, g, p.id, "place", "Buy one more place?", name_of(c, p) .. ".", "You have one more place.")
        end)
    else rows[#rows + 1] = UI.info("Places", p.mine >= total_of(p) and "They are all yours" or "The others are for the other homes of this building")
    end
    if #drawn == 0 and g.drawn and not p.outdoor then rows[#rows + 1] = UI.info("More equipment", "Place it in VCL Studio, buy it here") end
    for _, r in ipairs(has) do rows[#rows + 1] = r end
    return rows
end

local function rename(c, p)
    local UI, rows = c.UI, {}
    for _, name in ipairs(Page.NAMES) do
        rows[#rows + 1] = UI.action(name, function()
            local ok = c.names.set(p.id, name)
            c.done(ok and "This garage is now called " .. name .. "." or "The name could not be kept: the settings file of VCL is full or cannot be written.", ok and 1)
        end)
    end
    rows[#rows + 1] = UI.action("Original name: " .. (p.name or p.id), function()
        local ok = c.names.set(p.id, nil)
        c.done(ok and "This garage has its original name again." or "The name could not be kept: the settings file of VCL is full or cannot be written.", ok and 1)
    end)
    return rows
end

local function garage(c, g, p)
    local UI = c.UI
    for _, q in ipairs(g:places()) do if q.id == p.id then p = q end end         -- as it is now
    local at, cars = c.where and c.where(p.id) or nil, g:cars(p.id)
    local rows = {}
    rows[#rows + 1] = UI.info("Your places", p.mine .. " of " .. total_of(p) .. " (" .. free_of(p) .. " free" .. (#(p.let or {}) > 0 and ", " .. #p.let .. " let" or "") .. ")")
    table.sort(cars, function(a, b) return a.spot < b.spot end)
    local names = titles_in(g, cars)
    for i, k in ipairs(cars) do
        local _, said = g:status(k.uid)
        local s = g:spot(k)
        local row = UI.submenu((s and s.t == "workshop" and "Workshop bay " or "Place ") .. k.spot .. ": " .. names[i], c.lazy(UI, title(g, k), function() return car(c, g, k) end))
        row.detail = said
        rows[#rows + 1] = c.tag(row, "letting", { key = "garage:car:" .. k.uid })
    end
    for _, t in ipairs(p.let or {}) do
        local lease = c.rentals and c.rentals:status(t.id)
        rows[#rows + 1] = UI.info("Place " .. t.n, (lease and lease.state == "seeking" and "Kept for the tenant of " or "Let with ") .. t.name)
    end
    if free_of(p) > 0 then
        rows[#rows + 1] = UI.info("Register Vehicle", p.outdoor and "Stop it on a free place, then press E" or "Drive it in, stop it on a free place of yours, then press E")
    end
    rows[#rows + 1] = gps(c, p)
    rows[#rows + 1] = c.tag(UI.submenu("Purchase Upgrade", c.lazy(UI, "Purchase Upgrade", function() return upgrades(c, g, p) end)), "letting", { key = "garage:up:" .. p.id })
    if c.names then rows[#rows + 1] = UI.submenu("Rename Garage", c.lazy(UI, "Rename Garage", function() return rename(c, p) end)) end
    rows[#rows + 1] = UI.info("Kind", kind_of(p))
    if at and at.home then rows[#rows + 1] = UI.info("Property", at.home) end
    if at and at.area then rows[#rows + 1] = UI.info("Location", at.area) end
    if not p.outdoor then rows[#rows + 1] = UI.info("Level", p.id:find("^pk_villa_") and "G" or "B1") end    -- (the garage of a villa is at the street)
    rows[#rows + 1] = UI.info("Good to know", G.SAY.damage)
    return rows
end

-- What a home says of its parking before it is bought. nil: it has none.
-- A house can have both: its garage is told first, then its driveway.
function Page.facts(c, g, home)
    local best, drive
    for _, p in ipairs(g:places()) do
        for _, id in ipairs(p.homes or { p.home }) do
            if id == home then
                if p.outdoor then drive = drive or p else best = best or p end
            end
        end
    end
    local p = best or drive
    if not p then return nil end
    local included = p.included or 0
    local parts = { kind_of(p), count(p.total - (p.bays or 0), "place") .. ((p.bays or 0) > 0 and " and " .. (p.bays == 1 and "a workshop bay" or p.bays .. " workshop bays") or ""),
        included > 0 and included .. " included" or p.own and "yours" or "sold separately" }
    return table.concat(parts, ", ") .. (best and drive and ". And a driveway, " .. (drive.own and "yours" or "sold separately") or "")
end

-- One garage of his, as a row that opens its page.
local function garage_row(c, g, p, label, first)
    local name = name_of(c, p)
    local row = c.UI.submenu(label or name, c.lazy(c.UI, name, function() return garage(c, g, p) end))
    row.badge = p.used .. " / " .. p.mine
    row.detail = line_of(c, g, p, first)
    return c.tag(row, "letting", { key = "garage:" .. p.id })
end
-- From the page of a home of his to its garage. nil: he has none there. A house can have two, its garage and its driveway.
function Page.open_row(c, g, home)
    local list = {}
    for _, p in ipairs(g:places()) do
        for _, id in ipairs(p.own and p.homes or {}) do if id == home then list[#list + 1] = p end end
    end
    local title = "Garage & parking"
    if #list < 2 then return list[1] and garage_row(c, g, list[1], title, name_of(c, list[1])) end
    local row = c.UI.submenu(title, c.lazy(c.UI, title, function()
        local rows = {}
        for i, p in ipairs(list) do rows[i] = garage_row(c, g, p) end
        return rows
    end))
    return c.tag(row, "letting", { key = "garages:" .. home })
end

-- The cars in the way of the sale of a home, moved to his other garages. nil: there is none.
function Page.empty_row(c, g, home)
    local s = g:before_sale(home)
    if not s or not s.cars or #s.cars == 0 then return nil end
    if not s.all then return c.UI.info("Before a sale", count(#s.cars, "car") .. " kept here. Your other garages have no room for " .. (#s.cars == 1 and "it" or "them all")) end
    return c.UI.action("Move its cars to your other garages", function()
        c.UI.confirm("Move the cars?", count(#s.cars, "car") .. " leave" .. (#s.cars == 1 and "s" or "") .. " this home for your other garages. It can be sold after that.", function(yes)
            if not yes then return end
            local ok, code = g:empty_home(home)
            c.done(ok and "The cars have moved. The home can be sold." or G.say(code))
        end)
    end)
end

function Page.rows(c, g)
    local UI, rows = c.UI, {}
    local able, why = g:able()
    if not g.d or not g:ready() or g.broken then return { UI.info("Garages", G.say(why or "not_ready")) } end
    if not able then rows[1] = UI.info("Garages", G.say(why)) end
    if able then require("vcl_garage_rescue").rows(c, g, rows, car) end
    local told = able and g.store and g.store.told and g.store:told(g.d)
    if told and told.lost > 0 then rows[#rows + 1] = UI.info("Lost looks", count(told.lost, "car") .. " came back plain. Close the game and run Restore-Garage.cmd") end
    if told and told.full then rows[#rows + 1] = UI.info("Room for new cars", "The files of the garages are full: only a few more cars can be kept.") end
    local sale = {}
    local ok, mx, my, mz = pcall(g.port.me)
    local here, first = ok and mx and g:_level_at(mx, my, mz, true) or nil, #rows + 1
    for _, p in ipairs(g:places()) do
        if p.own then
            table.insert(rows, p.id == here and first or #rows + 1, garage_row(c, g, p))        -- the one he stands in comes first
        else sale[#sale + 1] = p end
    end
    if not able then return rows end
    if #rows == 0 then rows[1] = UI.info("No garage yet", "Buy a furnished home: its listing says what parking comes with it") end
    for _, p in ipairs(sale) do                 -- (its whole name: "Buy Belville House" was taken for the house)
        local amount = g:price(p.id, "garage")
        if amount and (p.home or p.alone) then
            rows[#rows + 1] = UI.action("Buy " .. p.name .. ": " .. c.money(amount), function()
                buy(c, g, p.id, "garage", "Buy this garage?", p.name .. ", " .. kind_of(p) .. ".", "The garage is yours. Stop a car on its place and press E.")
            end)
        else
            rows[#rows + 1] = UI.info(p.name, (amount and c.money(amount) .. ". " or "") .. "Buy its home first")
        end
    end
    return rows
end

return require("vcl_memory").page("vcl_garage_pages", Page)
