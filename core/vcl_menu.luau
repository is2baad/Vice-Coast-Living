-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Vice Coast Living real estate menu: property list, purchase, resale, lock, history.
-- The menu library (VISE's ui_kit) is passed as an argument: the module can be tested outside the game.
-- Common subset of Luau and Lua 5.1. Player-facing strings are in English.

local Finish = require("vcl_finishes")
local Windows = require("vcl_windows")

local Menu = {}

Menu.TITLE = "Vice Coast Living"

-- 1234567 -> "1 234 567 $"
function Menu.money(n)
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1 "):reverse()
    if out:sub(1, 1) == " " then out = out:sub(2) end
    return out .. " $"
end

local REFUSALS = {
    not_ready = "The game save is not read yet. Try again in a moment.",
    readonly = "This save was made with a newer version of Vice Coast Living. Update it to change your homes.",
    busy = "One moment: the last purchase or sale is not finished.",
    unknown = "This home is no longer for sale. Open the list again to see the others.",
    owned = "This home is already yours.",
    not_owned = "This home is not yours.",
    worthless = "This home is worth nothing: nobody would buy it.",
    bank_busy = "The bank is not answering right now. Nothing was taken. Try again in a moment.",
    bank_error = "The bank gave a wrong answer. Nothing was taken. Try again in a moment.",
    save_failed = "It could not be saved. Nothing was taken. Try again in a moment.",
    save_full = "Your save cannot hold one more home. Nothing was taken. Sell a home or end a lease first.",
    reloaded = "A save was loaded meanwhile: cancelled. Nothing was taken.",
    held = "A tenant lives there: end the lease first.",
    by_parts = "BuckMe cannot hold the price of this home: you pay for it in parts. Open its page in the list of homes.",
}

-- Text to show for a Core result (core.result) or an immediate refusal ({ok=false, code=...}).
function Menu.message(r, name)
    name = name or r.id or "this home"
    if r.ok and r.code == "by_parts" then return name .. " is yours: all of its " .. Menu.money(r.detail) .. " is paid." end
    if r.ok and r.code == "kept" then return name .. " is sold for " .. Menu.money(r.detail) .. ". BuckMe takes what it can hold, the rest waits for you in this menu." end
    if r.ok and r.kind == "buy" then return name .. " is yours. " .. Menu.money(r.detail) .. " taken from BuckMe. " .. (string.find(r.id or "", "^villa%.") and "Its door is open: walk in." or "Press E at its door to go in.") end
    if r.ok and r.kind == "sell" and r.code == "partial" then
        return name .. " is sold, but BuckMe was almost full: only " .. Menu.money(r.detail) .. " paid."
    end
    if r.ok and r.kind == "sell" then return name .. " is sold. " .. Menu.money(r.detail) .. " paid to BuckMe." end
    if r.code == "insufficient" then
        if type(r.detail) == "number" and r.detail > 0 then
            return "Not enough money on BuckMe: you are short of " .. Menu.money(r.detail) .. "."
        end
        return "Not enough money on BuckMe."
    end
    if r.code == "bank_full" then return "BuckMe is full: the sale is cancelled, the home stays yours. Spend some money first." end
    return REFUSALS[r.code] or "This did not work. Nothing was taken. Try again in a moment."
end

-- Why the menu cannot offer anything (nil when all is well).
function Menu.blocked(core)
    if core.readonly then return REFUSALS.readonly end
    if not core.ready then
        if core.why == "unavailable" then return "VCL cannot save with this version of VISE. Install VISE 0.9.7 or later." end
        return REFUSALS.not_ready
    end
    return nil
end

-- Menu data, without drawing: one row per property.
function Menu.model(core)
    local rows = {}
    for _, l in ipairs(core:listings()) do
        local row = { id = l.id, name = l.name, owned = l.owned, locked = l.locked, district = l.district, kind = l.kind,
            description = l.description, parking = l.parking, doors = l.doors }
        if l.owned then
            row.state = l.locked and "Yours (locked)" or "Yours"
            row.detail = "Paid " .. Menu.money(l.paid)
            row.offer = "Sell for " .. Menu.money(l.resale)
            row.amount = l.resale
        else
            row.state = "For sale"
            row.detail = "Price " .. Menu.money(l.price)
            row.offer = "Buy for " .. Menu.money(l.price)
            row.amount = l.price
        end
        row.label = l.name .. " - " .. row.state
        rows[#rows + 1] = row
    end
    return rows
end

local KINDS = { B = "Purchase", S = "Sale", R = "Purchase recovered", V = "Sale recovered", T = "Rent", E = "Repair",
    W = "Works", U = "Works refund", I = "Payment", C = "Payments given back", M = "Collected" }
local SIGNS = { T = "+ ", S = "+ ", V = "+ ", B = "- ", R = "- ", E = "- ", W = "- ", U = "+ ", I = "- ", M = "+ " }

-- The game's own BuckMe list shows every movement made by a mod as "Unknown": the name and the reason are here.
-- rentals (optional) gives the tenant's name for a rent.
function Menu.history(core, rentals)
    local out = {}
    local h = core:history()
    for i = #h, 1, -1 do
        local e = core.index[h[i].id] or h[i].kind == "M" and { name = "BuckMe" } or nil
        local label = (KINDS[h[i].kind] or h[i].kind) .. " - " .. (e and e.name or h[i].id)
        local value = Menu.money(h[i].amount)
        if h[i].kind == "T" or h[i].kind == "E" or h[i].kind == "W" or h[i].kind == "U" then
            local st = rentals and rentals:status(h[i].id)
            if h[i].kind == "T" and st and type(st.tenant) == "string" and st.tenant ~= "" then
                label = label .. " (" .. st.tenant .. ")"
            end
            value = SIGNS[h[i].kind] .. value
        end
        out[#out + 1] = { label = label, value = value, kind = h[i].kind, what = KINDS[h[i].kind] or h[i].kind,
            name = e and e.name or h[i].id, amount = Menu.money(h[i].amount), plus = SIGNS[h[i].kind] == "+ " }
    end
    return out
end

-- What the player owns, in one line: how many homes, what they cost and what they would sell for today.
function Menu.portfolio(core)
    local n, paid, resale = 0, 0, 0
    for id, o in pairs(core.state.owned) do
        n = n + 1
        paid = paid + (tonumber(o.paid) or 0)
        resale = resale + (tonumber(core:resale_price(id)) or 0)
    end
    return { count = n, paid = paid, resale = resale,
        text = n == 0 and "No home yet" or (n .. (n > 1 and " homes" or " home") .. ", paid " .. Menu.money(paid) .. ", resale " .. Menu.money(resale)) }
end

-- 4000 seconds -> "1 h 06 of play"
function Menu.playtime(seconds)
    local m = math.max(0, math.floor((tonumber(seconds) or 0) / 60))
    if m < 60 then return m .. " min of play" end
    return math.floor(m / 60) .. " h " .. string.format("%02d", m % 60) .. " of play"
end

-- The figures of the Portfolio page. "game" values are the game's money actually moved; "estimate" values are
-- VCL's own (what a sale would pay today).
function Menu.dashboard(core, rentals)
    local p = Menu.portfolio(core)
    local d = { homes = p.count, paid = p.paid, resale = p.resale, let = 0, seeking = 0, vacant = p.count,
        per_period = 0, income = 0, expenses = 0, net = 0, occupancy = 0, next_due = nil, next_name = nil, waiting = 0,
        unsure = 0 }
    if rentals then
        local s = rentals:summary()
        local t = rentals.totals and rentals:totals() or { income = s.earned, expenses = 0 }
        d.let, d.seeking, d.vacant = s.let, s.seeking, math.max(0, p.count - s.let)
        d.per_period, d.income, d.expenses, d.net = s.per_period, t.income, t.expenses, t.income - t.expenses
        d.waiting, d.unsure = s.owed, s.unsure or 0
        if p.count > 0 then d.occupancy = math.floor(100 * s.let / p.count + 0.5) end
        if s.next_due then
            local e = core.index[s.next_id]
            d.next_due, d.next_name = s.next_due, e and e.name or s.next_id
        end
    end
    return d
end

local REPAIR = {
    not_ready = "Not possible right now. Try again in a moment.",
    verify_first = "A payment for this repair must be checked first, in the Inbox.",
    too_far = "You are not at the home. Go there first, or send a contractor.",
    save_failed = "It could not be saved. Nothing was taken. Try again in a moment.",
    insufficient = "Not enough money on BuckMe. Nothing was taken.",
    bank_busy = "The bank is not answering right now. Nothing was taken. Try again in a moment.",
}

-- What a home of our own is made of: a whole look in one step, or one part at a time.
-- looks = { get(id) -> finish or nil, set(id, finish) -> boolean }
-- A finish without its windows, as text: two homes of the same look may have different windows.
local function bare(f)
    local out = {}
    for _, k in ipairs(Finish.KINDS) do out[k] = f[k] end
    return Finish.text(out)
end
function Menu.looks_page(UI, row, looks, done)
    local now, kinds = Finish.shown(looks.get(row.id))
    local function give(finish, what)
        local all = { trim = now.trim }         -- a look, or another part, leaves the trim as it is
        for k, v in pairs(finish) do all[k] = v end
        -- looks.quote(id, finish) -> what the works cost and how many days they take, 0 when they are free ; or nil and
        -- why not. looks.order(id, finish) -> true, or false and what to say.
        if looks.quote then
            local cost, days = looks.quote(row.id, all)
            if not cost then return done(days) end
            if cost > 0 then
                UI.confirm("Order these works?", row.name .. "\n" .. what .. "\n" .. Menu.money(cost) .. " from BuckMe, about " .. days
                    .. (days == 1 and " day." or " days."), function(yes)
                    if not yes then return end
                    local okO, say = looks.order(row.id, all, cost)
                    done(okO and ("The builders start at " .. row.name .. ".") or say)
                end)
                return
            end
        end
        local ok = looks.set(row.id, all)
        done(ok and (row.name .. ": " .. what .. ".") or "This could not be changed right now. Try again in a moment.")
    end
    local rows = {}
    for _, l in ipairs(Finish.LOOKS) do
        rows[#rows + 1] = UI.action("Look: " .. l.name .. (bare(now) == bare(l.finish) and " (current)" or ""),
            function() give(l.finish, l.name .. " look") end)
    end
    local titles = { walls = "Walls", floor = "Floor", ceiling = "Ceiling", light = "Light", trim = "Trim" }
    for _, kind in ipairs(kinds) do
        local cur, list = now[kind] and Finish.get(kind, now[kind]), {}
        for _, f in ipairs(Finish.LISTS[kind]) do
            list[#list + 1] = UI.action(f.name .. (now[kind] == f.id and " (current)" or ""), function()
                local next_ = {}
                for _, k in ipairs(Finish.KINDS) do next_[k] = now[k] end
                next_[kind] = f.id
                give(next_, titles[kind] .. ": " .. f.name)
            end)
        end
        rows[#rows + 1] = UI.submenu(titles[kind] .. ": " .. (cur and cur.name or "Bare"), UI.menu(titles[kind], list))
    end
    -- Windows: a few ready-made ways; one by one in VCL Studio. looks.size(id) -> width, depth of the room.
    local w, d, outdoor
    if looks.size then w, d, outdoor = looks.size(row.id) end
    if w then
        local list, title = {}, now.windows and "Your own" or "None"
        for _, p in ipairs(Windows.presets(w, d, outdoor)) do
            local here = (now.windows or "") == p.windows
            if here and now.windows then title = p.name end
            list[#list + 1] = UI.action(p.name .. (here and " (current)" or ""), function()
                local next_ = { windows = p.windows }
                for _, k in ipairs(Finish.KINDS) do next_[k] = now[k] end
                give(next_, "windows: " .. p.name)
            end)
        end
        rows[#rows + 1] = UI.submenu("Windows: " .. title, UI.menu("Windows", list))
    end
    return UI.menu("Materials and light", rows)
end

-- A page whose rows are made when it is opened: the list of the buildings has hundreds of them, each with a page of its
-- own, and the app on the phone builds its pages again every second. fill() returns the rows, and true when they are not ready:
-- the side menu asks again the next time the page is opened.
--   the side menu (ui_kit)   filled by its own on_open, once
--   the phone (vcl_phone_screen), the tests: a plain table, whose `rows` are made the first time they are read
function Menu.lazy(UI, title, fill)
    local m = UI.menu(title, {})
    if type(m) ~= "table" then return UI.menu(title, fill()) end
    local function rows()
        local ok, out, later = pcall(fill)
        return ok and type(out) == "table" and out or { UI.info("Unavailable right now", "") }, ok and later == true
    end
    if type(m.add) == "function" then
        local before, done = m.on_open, false
        m.on_open = function(self, ...)
            if not done then
                local list, later = rows()
                done = not later
                if type(self.rows) == "table" then table.clear(self.rows) end          -- (what stood there while it was not ready)
                for _, r in ipairs(list) do self:add(r) end
            end
            if before then return before(self, ...) end
        end
        return m
    end
    if getmetatable(m) ~= nil then return UI.menu(title, rows()) end
    m.rows = nil
    return setmetatable(m, { __index = function(t, k)
        if k ~= "rows" then return nil end
        local out = rows()
        rawset(t, "rows", out)
        return out
    end })
end

-- "80 m", "1.4 km"
function Menu.metres(v)
    if type(v) ~= "number" then return nil end
    if v < 995 then return string.format("%d m", math.max(1, math.floor(v / 10 + 0.5)) * 10) end
    return string.format("%.1f km", v / 1000)
end

-- One building of the page, and what can be done there.
local function building(UI, actions, tag, s)
    local far = Menu.metres(s.metres)
    local label = s.name .. (s.place and far and "  -  " .. far or "") .. ((s.verified or s.place and s.method == "unverified") and "" or (s.method == "remote" and " (home at its door)"
        or s.method == "unsupported" and " (marked not usable)" or " (not checked yet)"))
    local page = Menu.lazy(UI, s.name, function()
        local sub = {}
        if s.place then
            sub[#sub + 1] = UI.info("Status", s.method == "remote" and "You have a home here."
                or "Found on the map. Not checked in the game yet.")
            local way = require("vcl_methods").WAY[s.kind]
            if way then sub[#sub + 1] = UI.info("The door", way) end
            sub[#sub + 1] = UI.info("Address", tostring(s.district or ""))
            if s.metres then sub[#sub + 1] = UI.info("Distance", Menu.metres(s.metres)) end
            sub[#sub + 1] = UI.info("Doors", tostring(s.doors))
        else
            sub[#sub + 1] = UI.info("Status", s.verified and "Checked in the game." or "Not checked in the game yet.")
            if s.method_label then sub[#sub + 1] = UI.info("Homes here", s.method_label) end
            sub[#sub + 1] = UI.info("Corridor doors", tostring(s.doors))
            if s.builder ~= false then
                sub[#sub + 1] = UI.info("Apartments", s.units > 0 and tostring(s.units) or "None yet. Draw them in VCL Studio.")
            end
        end
        if s.refused then
            sub[#sub + 1] = UI.info("Plan from the Studio", "It does not fit here. Send another one.")
        end
        if actions.waypoint and type(s.gps) == "table" then
            sub[#sub + 1] = UI.action("Set GPS", function() actions.waypoint(s.gps, s.name) end)
        end
        if actions.buildings.rows then
            local okR, more = pcall(actions.buildings.rows, s, UI)
            for _, r in ipairs(okR and type(more) == "table" and more or {}) do sub[#sub + 1] = r end
        end
        return sub
    end)
    return tag(UI.submenu(label, page), "building",
        { key = "site:" .. tostring(s.id), name = far and (s.name .. "  -  " .. far) or s.name, verified = s.verified, units = s.units,
            doors = s.doors, method = s.method })
end

-- The page itself: the nearest buildings, then one page per district when there are more than that.
Menu.NEAREST = 12
function Menu.buildings(UI, actions, tag)
    local sites, out = actions.buildings.list() or {}, {}
    if #sites == 0 then return { UI.info("No building known", "") } end
    if #sites <= Menu.NEAREST + 3 then
        for i, s in ipairs(sites) do out[i] = building(UI, actions, tag, s) end
        return out
    end
    local groups, by, rest = {}, {}, {}
    for _, s in ipairs(sites) do
        local a = type(s.area) == "string" and s.area ~= "" and s.area or "Elsewhere"
        if not by[a] then
            by[a] = { name = a, list = {} }
            groups[#groups + 1] = by[a]
        end
        table.insert(by[a].list, s)
    end
    out[1] = UI.info("Where a home can be made", #sites .. " buildings in " .. #groups .. " districts")
    for i = 1, Menu.NEAREST do out[#out + 1] = building(UI, actions, tag, sites[i]) end
    -- The districts come in the order of their nearest building.
    for _, g in ipairs(groups) do
        rest[#rest + 1] = tag(UI.submenu(g.name .. " (" .. #g.list .. ")", Menu.lazy(UI, g.name, function()
            local list = {}
            for i, s in ipairs(g.list) do list[i] = building(UI, actions, tag, s) end
            return list
        end)), "district", { key = "area:" .. g.name })
    end
    for _, r in ipairs(rest) do out[#out + 1] = r end
    return out
end


-- Builds the menu with the UI library (ui_kit, or the phone screen which offers the same calls). To be rebuilt on
-- every opening.
-- extra: rows appended to the main menu (tools), optional.
-- actions: optional callbacks; actions.waypoint(entry_point, name) adds a "GPS" row to every property.
--          actions.buildings.list() (vcl_buildings.summary) adds the "Buildings" page.
--          actions.rentals (vcl_rentals) adds the rental rows; actions.incidents (vcl_incidents) the inbox;
--          actions.development (vcl_development) warns before a sale that would lose works;
--          actions.changed() is called after a rental action.
--          actions.guide (vcl_guide) adds the Guide.
--          actions.listings (see vcl_guide_listings) adds the homes sold with their furniture ; actions.route(entry) -> true
--          sets the GPS without a word ; actions.log(text).
--          actions.letting (vcl_letting_pages) adds Tenants, Maintenance, Renovations and the rules; the repairs of
--          the inbox are then its own.
-- A screen that can do more than a list (the phone app) offers UI.tag(row, kind, data): it tells what a row is,
-- so that the screen can show it as a card, a figure or a tab. The side menu has no such call and ignores it.
function Menu.build(core, UI, extra, actions)
    local rows = {}
    local function tag(row, kind, data)
        if UI.tag then UI.tag(row, kind, data) end
        return row
    end
    local why = Menu.blocked(core)
    if why then
        rows[1] = UI.info("Status", why)
        return UI.menu(Menu.TITLE, rows)
    end
    actions = actions or {}
    local balance = core.bank.balance()
    rows[#rows + 1] = tag(UI.info("BuckMe", balance >= 0 and Menu.money(balance) or "unavailable"), "balance",
        { key = "balance", text = balance >= 0 and Menu.money(balance) or "unavailable" })
    -- Something was bought or changed from a page he goes on with: the app stays there, or goes up so many pages, with the new figures ;
    -- the side menu, whose rows are made once, closes.
    local function stay(text, up)
        UI.notify(text)
        if actions.changed then actions.changed() end
        if UI.stay then UI.stay(up or 0) elseif UI.close_all then UI.close_all() end
    end
    -- A home dearer than what BuckMe can hold, and the money that waits for him (vcl_payments).
    local parts = core.payments
    local parts_ctx = parts and { UI = UI, tag = tag, lazy = Menu.lazy, money = Menu.money, message = Menu.message, room = actions.listings and actions.listings.room,
        done = stay } or nil
    for _, r in ipairs(parts and parts:top(parts_ctx) or {}) do rows[#rows + 1] = r end
    local function ask(row, kind)
        local title = kind == "buy" and "Buy this home?" or "Sell this home?"
        local body = row.name .. "\n" .. row.offer .. "."
        if kind == "buy" then
            -- Sold with its furniture, and no room for it in the save: said before anything is paid.
            if actions.listings and actions.listings.room then
                local okR, room = pcall(actions.listings.room, row.id)
                if okR and room == false then return UI.notify(require("vcl_memory").spare("vcl_guide_listings").WHY.furniture) end
            end
            -- What it leaves him, read again: the menu may have been open for a while.
            local now = core.bank.balance()
            if now >= 0 and now < row.amount then
                return UI.notify(Menu.message({ ok = false, code = "insufficient", detail = row.amount - now }))
            end
            if now >= 0 then body = body .. "\nLeft on BuckMe: " .. Menu.money(now - row.amount) .. "." end
        else
            -- Cars in its garage, a work that is kept: said before he is asked, not after his Yes (seen in game on 30 Dec 2026).
            local why = core.guard and core.guard(row.id)
            if why then return UI.notify(why) end
            body = body .. "\nThe furniture goes with the home."
            -- Works in progress are lost with the home: said before, not after.
            local warn = actions.development and actions.development:warning(row.id) or nil
            if warn then body = body .. "\n" .. warn end
            warn = actions.garages and actions.garages:goes_with(row.id) or nil
            if warn then body = body .. "\n" .. warn end
            warn = actions.private_lift and actions.private_lift:goes_with(row.id) or nil
            if warn then body = body .. "\n" .. warn end
            warn = actions.villas and actions.villas:goes_with(row.id) or nil
            if warn then body = body .. "\n" .. warn end
            -- (last: nothing is lost by it)
            local room = parts and core.bank.room() or -1
            if room >= 0 and room < row.amount then body = body .. "\nBuckMe has room for " .. Menu.money(room) .. ": the rest waits for you in this menu." end
        end
        UI.confirm(title, body, function(yes)
            if not yes then return end
            local ok, code, text
            if kind == "buy" then ok, code = core:buy(row.id) else ok, code, text = core:sell(row.id) end
            if not ok then UI.notify(text or Menu.message({ ok = false, code = code }, row.name)) end
        end)
    end
    -- The Guide and what it leads to. Where it has a next step it stands at the top, else at the end, with the tools.
    local guide, lead = actions.guide, { tag = tag, lazy = Menu.lazy, sale = {}, mine = {}, letting = {} }
    local guide_row = nil
    if guide then
        local okG, r = pcall(guide.row, guide, UI, lead)
        if okG then guide_row = r end
        if guide_row and guide.on then
            rows[#rows + 1], guide_row = guide_row, nil
        end
    end
    -- Homes sold with their furniture (vcl_guide_listings): the page is only made when it is opened.
    if actions.listings then
        local src = actions.listings
        local o = { UI = UI, tag = tag, lazy = Menu.lazy, money = Menu.money, balance = core.bank.balance, waypoint = actions.waypoint, route = actions.route,
            log = actions.log, parts = parts and function(price) return parts:above(price) end, why = function(code, name) return Menu.message({ ok = false, code = code }, name) end }
        rows[#rows + 1] = tag(UI.submenu("Furnished homes", Menu.lazy(UI, "Furnished homes", function()
            return require("vcl_memory").spare("vcl_guide_listings").rows(o, src)
        end)), "listings", { key = "listings" })
        lead.listings = rows[#rows]
    end
    local rentals, incidents = actions.rentals, actions.incidents
    local minutes = rentals and math.floor(rentals.PERIOD / 60) or 0
    local function per(amount) return Menu.money(amount) .. " every " .. minutes .. " min of play" end
    local function done(text)
        UI.notify(text)
        if actions.changed then actions.changed() end
        if UI.close_all then UI.close_all() end
    end
    local function gps(id, name)
        local entry = core.index[id] and core.index[id].entry
        if actions.waypoint and type(entry) == "table" then actions.waypoint(entry, name) return true end
        return false
    end

    -- The end of a lease, asked from the page of the home or of the tenant.
    local function end_lease(id)
        local e, lease = core.index[id], rentals:status(id)
        local name = e and e.name or tostring(id)
        if not lease then return done(REPAIR.not_ready) end
        local places = actions.letting and actions.letting.places
        local body = lease.tenant .. " leaves " .. name .. ".\n" .. (places and places:of(id) and "The home and its parking place are yours to use again."
            or "The home is yours to use again.")
        if lease.owed > 0 then
            body = body .. "\n" .. Menu.money(lease.owed) .. " of rent is waiting: it is paid if BuckMe takes it, lost otherwise."
        end
        UI.confirm("End the lease?", body, function(yes)
            if not yes then return end
            local ok, paid, lost = rentals:stop(id)
            if ok then
                done("The lease is over: " .. name .. " is yours to use again."
                    .. ((lost or 0) > 0 and (" " .. Menu.money(lost) .. " of rent was lost (BuckMe full).") or ""))
            else
                done(paid == "verify_first" and "Answer the rent to verify first (Inbox)."
                    or "The lease could not be ended right now. Try again in a moment.")
            end
        end)
    end
    local letting = actions.letting
    local ctx = letting and { UI = UI, tag = tag, lazy = Menu.lazy, done = done, gps = gps, end_lease = end_lease } or nil

    -- The garages (vcl_garage), when there are any in this game.
    local garage_ctx = actions.garages and { UI = UI, tag = tag, lazy = Menu.lazy, money = Menu.money, balance = core.bank.balance, waypoint = actions.waypoint,
        done = stay, where = actions.garage_where, names = actions.garage_names, workshop = actions.workshop, clear = actions.clear, rentals = rentals } or nil
    if garage_ctx then
        rows[#rows + 1] = tag(UI.submenu("My Garages & Parking", Menu.lazy(UI, "My Garages & Parking", function()
            return require("vcl_memory").spare("vcl_garage_pages").rows(garage_ctx, actions.garages)
        end)), "letting", { key = "garages" })
    end

    -- Inbox: what needs the owner's attention (incidents, payments to verify).
    local inbox = {}
    if letting then
        local okI, list = pcall(letting.inbox, letting, ctx)
        if okI then inbox = list elseif letting.log then letting.log("VCL|LETTING|ERROR|inbox|" .. tostring(list)) end
    end
    for _, it in ipairs(incidents and not letting and incidents:list() or {}) do
        local sub = { UI.info("From", (it.tenant or "Your tenant") .. ", " .. it.home),
            UI.info("Problem", it.title .. " (" .. it.severity_name .. ")"),
            UI.info("Message", '"' .. it.text .. '"'),
            UI.info("Reported", Menu.playtime(it.age) .. " ago") }
        if it.minded then
            sub[#sub + 1] = UI.info("Tenant", it.severity >= 3 and "Unhappy: the rent is on hold until it is fixed" or "Unhappy about the wait")
        end
        if it.state == "unsure" then
            sub[#sub + 1] = UI.info("Payment to verify", "The game stopped while " .. Menu.money(it.cost)
                .. " was being paid for this repair. Look at BuckMe's transactions.")
            sub[#sub + 1] = UI.action("BuckMe shows it: the repair is paid", function()
                local ok = incidents:resolve(it.id, true)
                done(ok and (it.title .. " at " .. it.home .. ": repair recorded as paid.") or REPAIR.not_ready)
            end)
            sub[#sub + 1] = UI.action("BuckMe does not show it", function()
                local ok = incidents:resolve(it.id, false)
                done(ok and "Nothing was taken: the repair is still to be done." or REPAIR.not_ready)
            end)
        else
            sub[#sub + 1] = UI.action("Send a contractor: " .. Menu.money(it.cost), function()
                UI.confirm("Send a contractor?", it.title .. " at " .. it.home .. ".\n" .. Menu.money(it.cost)
                    .. " will be taken from BuckMe.", function(yes)
                    if not yes then return end
                    local ok, res = incidents:repair(it.id, "contractor")
                    done(ok and ("Repair done at " .. it.home .. ". Invoice: " .. Menu.money(res) .. " paid from BuckMe.")
                        or (REPAIR[res] or REPAIR.not_ready))
                end)
            end)
            sub[#sub + 1] = UI.action("Repair it myself: " .. Menu.money(it.parts) .. " in parts", function()
                if not it.near then
                    gps(it.id, it.home)
                    UI.notify("Go to " .. it.home .. " first: the GPS is set. Then open this message again.")
                    return
                end
                UI.confirm("Repair it yourself?", it.title .. " at " .. it.home .. ".\n" .. Menu.money(it.parts)
                    .. " in parts will be taken from BuckMe.", function(yes)
                    if not yes then return end
                    local ok, res = incidents:repair(it.id, "self")
                    done(ok and ("You fixed it. Parts: " .. Menu.money(res) .. " paid from BuckMe.")
                        or (REPAIR[res] or REPAIR.not_ready))
                end)
            end)
            sub[#sub + 1] = UI.action("Set GPS", function()
                UI.notify(gps(it.id, it.home) and ("GPS set to " .. it.home .. ".") or "The GPS does not answer right now. Try again in a moment.")
            end)
            sub[#sub + 1] = UI.action("Remind me later", function()
                incidents:snooze(it.id)
                done("Noted. " .. (it.tenant or "Your tenant") .. " is still waiting.")
            end)
        end
        inbox[#inbox + 1] = tag(UI.submenu(it.title .. " - " .. it.home, UI.menu(it.title, sub)), "message",
            { key = "msg:" .. tostring(it.id), title = it.title, home = it.home, severity = it.severity, tenant = it.tenant })
    end

    local listing = Menu.model(core)
    for _, row in ipairs(listing) do
        local lease = rentals and row.owned and rentals:status(row.id) or nil
        if lease and lease.unsure > 0 then
            local sub = { UI.info("Rent to verify", "The game stopped while " .. Menu.money(lease.unsure)
                    .. " of rent was being paid for " .. row.name .. ". Look at BuckMe's transactions."),
                UI.action("BuckMe shows it: I received it", function()
                    local ok = rentals:resolve(row.id, true)
                    done(ok and (Menu.money(lease.unsure) .. " recorded as received.") or REPAIR.not_ready)
                end),
                UI.action("BuckMe does not show it: pay me", function()
                    local ok = rentals:resolve(row.id, false)
                    done(ok and (Menu.money(lease.unsure) .. " will be paid in a moment.") or REPAIR.not_ready)
                end) }
            inbox[#inbox + 1] = tag(UI.submenu("Rent to verify - " .. row.name, UI.menu("Rent to verify", sub)), "message",
                { key = "verify:" .. tostring(row.id), title = "Rent to verify", home = row.name, severity = 3 })
        end
    end
    if #inbox > 0 then
        rows[#rows + 1] = tag(UI.submenu("Inbox (" .. #inbox .. ")", UI.menu("Inbox", inbox)), "inbox", { key = "inbox", count = #inbox })
    end

    -- Portfolio: the whole estate at a glance.
    do
        local d = Menu.dashboard(core, rentals)
        local sub = { UI.info("Homes", tostring(d.homes)),
            UI.info("Price paid", Menu.money(d.paid)),
            UI.info("Resale value (estimate)", Menu.money(d.resale)) }
        if rentals then
            sub[#sub + 1] = UI.info("Rented", d.let .. " of " .. d.homes .. " (" .. d.occupancy .. " %)")
            sub[#sub + 1] = UI.info("Vacant", d.vacant .. (d.seeking > 0 and (", " .. d.seeking .. " looking for a tenant") or ""))
            sub[#sub + 1] = UI.info("Rent coming in", d.per_period > 0 and per(d.per_period) or "None")
            sub[#sub + 1] = UI.info("Next rent", d.next_due and (d.next_name .. " in " .. math.max(1, math.ceil(d.next_due / 60)) .. " min of play") or "None")
            sub[#sub + 1] = UI.info("Rental income so far", Menu.money(d.income))
            sub[#sub + 1] = UI.info("Repairs and works so far", Menu.money(d.expenses))
            sub[#sub + 1] = UI.info("Net rental result", (d.net < 0 and "- " or "") .. Menu.money(math.abs(d.net)))
            if d.waiting > 0 then sub[#sub + 1] = UI.info("Rent waiting: BuckMe full", Menu.money(d.waiting)) end
        end
        rows[#rows + 1] = tag(UI.submenu("Portfolio", UI.menu("Portfolio", sub)), "portfolio",
            { key = "portfolio", figures = d, minutes = minutes, rentals = rentals ~= nil })
        lead.portfolio = rows[#rows]
    end

    -- The page of a home. Made when it is opened: the app builds its menu again every second, and the pages of twelve homes
    -- nobody looked at were most of its garbage.
    local function home_rows(row, lease, amount)
        local sub = { tag(UI.info("Status", row.state), "hero"), tag(UI.info(row.owned and "Paid" or "Price", Menu.money(amount)), "hero") }
        if garage_ctx then
            local okP, facts, empty, open = pcall(function()
                local Page = require("vcl_memory").spare("vcl_garage_pages")
                return Page.facts(garage_ctx, actions.garages, row.id), row.owned and Page.empty_row(garage_ctx, actions.garages, row.id) or nil, row.owned and Page.open_row(garage_ctx, actions.garages, row.id) or nil
            end)
            if okP and facts then sub[#sub + 1] = UI.info(string.find(facts, "^Private") and "Garage" or "Parking", facts) end
            if okP and open then sub[#sub + 1] = open end
            if okP and empty then sub[#sub + 1] = empty end
        end
        if row.district and row.district ~= "" then sub[#sub + 1] = tag(UI.info("District", row.district), "hero") end
        if row.description then sub[#sub + 1] = UI.info("About this home", row.description) end
        if (row.parking or 0) > 0 then sub[#sub + 1] = UI.info("Parking", row.parking .. (row.parking > 1 and " spaces" or " space")) end
        local entry = core.index[row.id] and core.index[row.id].entry
        if actions.waypoint and type(entry) == "table" then
            sub[#sub + 1] = UI.action("Set GPS", function() actions.waypoint(entry, row.name) end)
        end
        if lease and lease.state == "let" then
            sub[#sub + 1] = UI.info("Tenant", lease.tenant)
            sub[#sub + 1] = UI.info("Tenant for", Menu.playtime(lease.age))
            sub[#sub + 1] = UI.info("Rent", per(lease.rent))
            sub[#sub + 1] = letting and letting:place_row(ctx, row.id) or nil
            sub[#sub + 1] = UI.info("Next rent in", lease.paused and "On hold: a repair is waiting"
                or (math.max(1, math.ceil(lease.left / 60)) .. " min of play"))
            sub[#sub + 1] = UI.info("Rents received", lease.count .. ", " .. Menu.money(lease.earned))
            sub[#sub + 1] = UI.info("The tenant likes the home", lease.satisfaction .. " / 100")
            sub[#sub + 1] = UI.info("Home condition", lease.condition .. " / 100")
            local held = lease.held or 0
            if held > 0 then sub[#sub + 1] = UI.info("Late rent", Menu.money(held)) end
            if lease.owed > held then sub[#sub + 1] = UI.info("Rent waiting: BuckMe full", Menu.money(lease.owed - held)) end
            if lease.unsure > 0 then sub[#sub + 1] = UI.info("Rent to verify", Menu.money(lease.unsure) .. ": see the Inbox") end
            if letting then
                local t = letting.tenants:get(row.id)
                local okT, page = pcall(function() return t and letting:tenant_page(ctx, t) end)
                if okT and page then sub[#sub + 1] = page end
                sub[#sub + 1] = letting:figures(ctx, row.id)
            end
            sub[#sub + 1] = tag(UI.action("End the lease", function() end_lease(row.id) end), "danger")
            sub[#sub + 1] = UI.info("Sell", "End the lease first")
        elseif row.owned then
            sub[#sub + 1] = UI.toggle("Locked", row.locked, function(on) core:set_locked(row.id, on) end)
            -- The building works of a villa (vcl_villa_pages).
            local okV, works = pcall(function()
                return actions.villas and require("vcl_memory").spare("vcl_villa_pages").row({ UI = UI, tag = tag, lazy = Menu.lazy, money = Menu.money, balance = core.bank.balance, done = stay }, actions.villas, row.id)
            end)
            if okV and works then sub[#sub + 1] = works end
            local finish = actions.finish and actions.finish.get(row.id) or nil
            if finish then
                -- The finished ones first (vcl_finishes), then the building-site panels, named by their letter.
                local list, names, order = {}, {}, {}
                for _, p in ipairs(Finish.PARTITIONS) do
                    names[p.letter] = p.name
                    order[#order + 1] = p.letter
                end
                for letter in string.gmatch("abcdefg", ".") do
                    names[letter] = "Site panel " .. string.upper(letter)
                    order[#order + 1] = letter
                end
                for _, letter in ipairs(order) do
                    local name = names[letter]
                    list[#list + 1] = UI.action(name .. (letter == finish and " (current)" or ""), function()
                        local n = actions.finish.set(row.id, letter)
                        done(n and ("Partitions of " .. row.name .. ": " .. name .. ". Go inside to see them.")
                            or "This could not be changed right now. Try again in a moment.")
                    end)
                end
                sub[#sub + 1] = UI.submenu("Wall finish: " .. (names[finish] or string.upper(finish)), UI.menu("Wall finish", list))
            end
            if actions.looks and actions.looks.can(row.id) then
                sub[#sub + 1] = UI.submenu("Materials and light", Menu.looks_page(UI, row, actions.looks, done))
            end
            if lease then
                sub[#sub + 1] = UI.info("Rental", "Looking for a tenant")
                sub[#sub + 1] = letting and letting:place_row(ctx, row.id) or nil
                sub[#sub + 1] = UI.action("Stop looking for a tenant", function()
                    local ok = rentals:stop(row.id)
                    done(ok and (row.name .. " is no longer for rent.") or "Not possible right now. Try again in a moment.")
                end)
            elseif rentals and rentals:quote(row.id) then
                -- with: true, with the parking place of the home ; false, without ; nil, there is none to speak of
                local function offer(with, rent)
                    UI.confirm("Put up for rent?", row.name .. (with and ", with its parking place" or "") .. "\n" .. per(rent)
                        .. (letting and ".\nOnce a tenant moves in, you come in when invited, or to repair and renovate."
                            or ".\nOnce a tenant moves in, you cannot enter, furnish or sell it until you end the lease."), function(yes)
                        if not yes then return end
                        local ok, code
                        if with ~= nil then ok, code = letting.places:offer(row.id, with) else ok, code = rentals:offer(row.id) end
                        done(ok and (row.name .. " is up for rent. A tenant should turn up within a few minutes.")
                            or code == "no_bed" and "Nobody rents a home without a bed. Furnish it first."
                            or with and code ~= "not_ready" and letting.places.say(code) or "Not possible right now. Try again in a moment.")
                    end)
                end
                sub[#sub + 1] = letting and letting:offer_row(ctx, row.id, offer)
                    or UI.action("Put up for rent: " .. per(rentals:quote(row.id)), function() offer(nil, rentals:quote(row.id)) end)
            end
            if letting then sub[#sub + 1] = letting:figures(ctx, row.id) end
            sub[#sub + 1] = tag(UI.action(row.offer, function() ask(row, "sell") end), "danger")
        elseif not (parts and parts:page(parts_ctx, row, sub)) then
            sub[#sub + 1] = tag(UI.action(row.offer, function() ask(row, "buy") end), "primary")
        end
        return sub
    end
    for _, row in ipairs(listing) do
        local lease = rentals and row.owned and rentals:status(row.id) or nil
        if lease and lease.state == "let" then
            row.state = "Rented"
        elseif lease then
            row.state = row.state .. ", looking for a tenant"
        end
        if lease then row.label = row.name .. " - " .. row.state end
        local amount = row.owned and core.state.owned[row.id].paid or row.amount
        local page = Menu.lazy(UI, row.name, function() return home_rows(row, lease, amount) end)
        rows[#rows + 1] = tag(UI.submenu(row.label, page), "property", {
            key = "home:" .. tostring(row.id), id = row.id, name = row.name, state = row.state, owned = row.owned == true,
            rented = lease ~= nil and lease.state == "let", seeking = lease ~= nil and lease.state ~= "let",
            locked = row.locked == true, district = row.district, amount = Menu.money(amount),
            rent = lease and lease.state == "let" and Menu.money(lease.rent) or nil,
            next_min = lease and lease.state == "let" and not lease.paused and math.max(1, math.ceil(lease.left / 60)) or nil,
            paused = lease ~= nil and lease.paused == true })
        table.insert(row.owned and lead.mine or lead.sale, rows[#rows])
    end
    if letting then
        for _, r in ipairs(letting:rows(ctx)) do
            rows[#rows + 1] = r
            lead.letting[#lead.letting + 1] = r
        end
    end
    if #core:history() > 0 then
        rows[#rows + 1] = tag(UI.submenu("Transactions", Menu.lazy(UI, "Transactions", function()
            local past = {}
            for _, h in ipairs(Menu.history(core, rentals)) do past[#past + 1] = tag(UI.info(h.label, h.value), "tx", h) end
            return past
        end)), "transactions", { key = "transactions" })
    end
    local settings = letting and letting:rules_rows(ctx) or incidents and {
        UI.toggle("Incidents and repairs", incidents:enabled(), function(on) incidents:set_enabled(on) end),
        UI.info("About repairs", "On: tenants report a problem now and then. Off: no new problem, but those already reported stay."),
    } or {}
    if actions.new_story then settings[#settings + 1] = Menu.new_story(UI, actions.new_story) end
    if #settings > 0 then rows[#rows + 1] = tag(UI.submenu("Settings", UI.menu("Settings", settings)), "settings", { key = "settings" }) end
    -- Buildings: where a home can be made, nearest first. The page is only built when it is opened.
    if actions.buildings and actions.buildings.list then
        local list = Menu.lazy(UI, "Buildings", function() return Menu.buildings(UI, actions, tag) end)
        local n = actions.buildings.count and actions.buildings.count() or nil
        rows[#rows + 1] = tag(UI.submenu("Buildings" .. (n and " (" .. n .. ")" or ""), list), "buildings", { key = "buildings" })
    end
    for _, r in ipairs(extra or {}) do
        rows[#rows + 1] = r
        local label = tostring(type(r) == "table" and r.label or "")
        if label == "Homes at doors" then lead.homes = r elseif string.sub(label, 1, 10) == "Furnishing" then lead.furnish = r end
    end
    if guide_row then rows[#rows + 1] = guide_row end
    -- In a home of his the player opens this menu to furnish it: that row comes first, under the balance (it stood
    -- some twenty rows down; seen in game on 27 Dec 2026).
    if actions.indoors and lead.furnish then
        for i, r in ipairs(rows) do if r == lead.furnish then table.remove(rows, i) break end end
        table.insert(rows, 2, lead.furnish)
    end
    return UI.menu(Menu.TITLE, rows)
end

-- After "New Game" the game goes on with what VCL kept in the story played before: the player says so here. go() does it.
function Menu.new_story(UI, go)
    return UI.submenu("I started a new game", UI.menu("I started a new game", {
        UI.info("When", "Right after New Game in the pause menu, if homes of the story you played before are still yours here."),
        UI.info("What it does", "In the game being played now, VCL forgets every home, its furniture and its tenants. No money moves."),
        UI.info("Your saves", "The saves on your disk are not touched. Load one and its homes are back."),
        UI.info("Other mods", "Those that keep data in your save are reset too in this game."),
        UI.action("Forget these homes", function()
            UI.confirm("Forget these homes?", "Only if you have just started a new game.\nVCL forgets all the homes of the game being played now.", function(yes)
                if yes then go() end
            end)
        end),
    }))
end

-- To be wired to Core's opts.on_result: announces the result and closes the stale menu.
function Menu.announce(core, UI, r)
    local e = core.index[r.id]
    UI.notify(Menu.message(r, e and e.name or r.id))
    UI.close_all()
end

-- A page where the player sets a room himself: width, depth, then the floor area and the price that follow, then
-- the action.
--   o.title, o.verb    the page's title and the words of its action
--   o.start            { w, d } shown first
--   o.limits           { min, max, step }, metres
--   o.price(size)      the price of a room { w, d }
--   o.most             optional: what BuckMe can hold at most; a price above it says so
--   o.room(w, d)       the room as it will be built, or nil and why
--   o.go(room)         called with that room when the player confirms
--   o.refused(why)     optional: told why a size was refused
-- The menu keeps its own copy of each row (seen in game: the figures did not follow the sizes), so the two
-- figures are found again by their id in the menu the library hands to a row's function.
Menu.ROOM_AREA, Menu.ROOM_PRICE = "vcl_room_area", "vcl_room_price"
function Menu.room_page(UI, o)
    local lim = o.limits
    local size = { w = o.start.w, d = o.start.d }
    local function figures()
        local price = o.price(size)
        local text = Menu.money(price)
        if o.most and price > o.most then text = text .. ". BuckMe holds " .. Menu.money(o.most) .. " at most: " .. (price > 2000000 and "you pay for this home in parts." or "you could not buy this home.") end
        return string.format("%d m2", math.floor(size.w * size.d + 0.5)), text
    end
    local function refresh(menu)
        if type(menu) ~= "table" or type(menu.get) ~= "function" then return end
        local a, p = figures()
        local ra, rp = menu:get(Menu.ROOM_AREA), menu:get(Menu.ROOM_PRICE)
        if ra then ra.text = a end
        if rp then rp.text = p end
    end
    local a0, p0 = figures()
    local rows = {
        UI.slider("Width (m)", { min = lim.min, max = lim.max, step = lim.step, value = size.w, format = "%.1f" }, function(v, menu)
            size.w = v
            refresh(menu)
        end),
        UI.slider("Depth (m)", { min = lim.min, max = lim.max, step = lim.step, value = size.d, format = "%.1f" }, function(v, menu)
            size.d = v
            refresh(menu)
        end),
        UI.info("Floor area", a0, { id = Menu.ROOM_AREA }),
        UI.info("Price", p0, { id = Menu.ROOM_PRICE }),
        UI.action(o.verb, function()
            local room, why = o.room(size.w, size.d)
            if not room then
                if o.refused then o.refused(why) end
                return UI.notify("This size cannot be built. Try another one.")
            end
            o.go(room)
        end),
    }
    return UI.menu(o.title, rows, { footer = "Left / Right: change a size, by " .. lim.step .. " m. The price follows the floor area." })
end

return require("vcl_memory").page("vcl_menu", Menu)
