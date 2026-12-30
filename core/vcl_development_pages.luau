-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL Development, what is shown of it: the buildings, the portfolio, the pages (vcl_development does the rest). A module of its
-- own, let go when nobody looks at it (vcl_memory). Every function takes the office itself first.
-- Common subset of Luau and Lua 5.1. Player-facing strings are in English, plain ASCII.

local Buildings = require("vcl_buildings")
local D = require("vcl_development")
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local money, clip, percent, dollars, name_of = D.money, D.clip, D.percent, D.dollars, D.name_of
local Dev = {}

-- BUILDINGS AND PORTFOLIO --------------------------------------------------------------------------------------
local function building_of(self, home)
    -- (an old id and the address that holds it now are one building)
    local site = home.site and (Buildings.main(home.site) or home.site)
    if not site then return "other", "Homes at other doors", nil end
    local b = self.names[site]
    if b == nil then
        b = Buildings.get(site) or false        -- a long list: looked up once
        self.names[site] = b
    end
    return site, b and b.name or home.name, b and #b.doors or nil
end

-- One row per building where the player owns a home, most valuable first: { id, name, doors, units, let, occupancy, value
-- (market, estimate), resale (real), rent (coming in per period), potential (everything let), charges, bonus, net_year,
-- yield, best, worst (valuations; nil with one home), homes = { valuation, ... } }.
-- bonus: the share of the charges saved by looking after several homes in one place. It moves no money.
function Dev:buildings()
    local rows, by = {}, {}
    for _, id in ipairs(self.core:owned()) do
        local home = self:home(id)
        local v = home and self:value(id)
        if v then
            local key, name, doors = building_of(self, home)
            local b = by[key]
            if not b then
                b = { id = key, name = name, doors = doors, units = 0, let = 0, value = 0, resale = 0, rent = 0, potential = 0, charges = 0,
                    base = 0, kept = 0, homes = {} }
                by[key], rows[#rows + 1] = b, b
            end
            b.units, b.homes[#b.homes + 1] = b.units + 1, v
            b.value, b.resale, b.potential = b.value + v.market, b.resale + (v.resale or 0), b.potential + v.rent
            b.charges, b.base = b.charges + v.charges, b.base + v.base
            b.kept = b.kept + dollars(v.rent_year * (1 - v.vacancy))
            if v.let then
                b.let = b.let + 1
                if not home.lease.paused then b.rent = b.rent + v.rent end
            end
        end
    end
    for _, b in ipairs(rows) do
        b.bonus = b.id ~= "other" and min(D.BONUS.most, D.BONUS.each * (b.units - 1)) or 0
        b.charges = dollars(b.charges * (1 - b.bonus))
        b.net_year = b.kept - b.charges
        b.yield = b.base > 0 and b.net_year / b.base or 0
        b.occupancy = floor(100 * b.let / b.units + 0.5)
        if b.units > 1 then
            table.sort(b.homes, function(x, y) return x.net > y.net or x.net == y.net and x.id < y.id end)
            b.best, b.worst = b.homes[1], b.homes[#b.homes]
        end
    end
    table.sort(rows, function(x, y) return x.value > y.value or x.value == y.value and x.id < y.id end)
    return rows
end

local function plural(n, one) return n .. " " .. one .. (n == 1 and "" or "s") end

-- The whole portfolio: totals, one row per building, and lines ready to be shown (never longer than D.LINE).
function Dev:dashboard()
    local t = { homes = 0, let = 0, value = 0, resale = 0, paid = 0, rent = 0, potential = 0, charges = 0, net_year = 0, yield = 0,
        occupancy = 0, works = 0, works_cost = 0, buildings = self:buildings(), lines = {} }
    for _, b in ipairs(t.buildings) do
        t.homes, t.let, t.value, t.resale, t.paid = t.homes + b.units, t.let + b.let, t.value + b.value, t.resale + b.resale, t.paid + b.base
        t.rent, t.potential, t.charges, t.net_year = t.rent + b.rent, t.potential + b.potential, t.charges + b.charges, t.net_year + b.net_year
        b.lines = { clip(b.name), clip(plural(b.units, "home") .. ", " .. b.let .. " let, net " .. percent(b.yield)) }
    end
    if t.homes > 0 then t.occupancy = floor(100 * t.let / t.homes + 0.5) end
    if t.paid > 0 then t.yield = t.net_year / t.paid end
    for _, j in ipairs(self:list()) do t.works, t.works_cost = t.works + 1, t.works_cost + j.cost end
    local l = t.lines
    if t.homes == 0 then
        l[1] = "No home yet"
        return t
    end
    l[1] = clip(plural(t.homes, "home") .. " in " .. plural(#t.buildings, "place"))
    l[2] = clip("Worth " .. money(t.value) .. " (est.)")
    l[3] = clip("Sold today " .. money(t.resale))
    l[4] = clip("Let " .. t.let .. " of " .. t.homes .. " (" .. t.occupancy .. " %)")
    l[5] = clip("Rent " .. money(t.rent) .. " a month")
    l[6] = clip("Charges " .. money(t.charges) .. "/yr (est.)")
    l[7] = clip("Net yield " .. percent(t.yield) .. " (est.)")
    if t.works > 0 then l[8] = clip("Works in " .. plural(t.works, "home")) end
    return t
end

-- PAGES ---------------------------------------------------------------------------------------------------------
-- Plain data: { title, rows }, a row being { kind = "info", label, value } | { kind = "action", label, run, ask = { title,
-- body } } | { kind = "page", key, label, page }. run() does it and returns what to say. D.render hands them to the menu
-- library or to the phone app, which offer the same calls (see vcl_menu).
local function info(label, value) return { kind = "info", label = label, value = tostring(value) } end

local function days_text(d)
    d = max(1, ceil(d))
    return plural(d, "day") .. ", " .. max(1, ceil(d * D.DAY / 60)) .. " min of play"
end

function Dev:_job_rows(id, rows)
    local j = self:job(id)
    if self.damaged[id] then
        rows[#rows + 1] = info("Works", "Record damaged")
        rows[#rows + 1] = { kind = "action", label = "Clear the damaged record", run = function()
            local ok, code = self:clear(id)
            return ok and "The damaged record is cleared." or D.say(code)
        end }
    end
    if not j then return end
    local name = name_of(self, id)
    rows[#rows + 1] = info("Works", j.name)
    if j.state == "active" then
        rows[#rows + 1] = info("Done", j.done .. " %")
        rows[#rows + 1] = info("Finished in", days_text(j.left))
    elseif j.state == "ready" then
        rows[#rows + 1] = info("Done", j.refused and "Cannot be finished" or "Shown once the home is empty")
    elseif j.state == "refund" then
        rows[#rows + 1] = info("Refund waiting", money(j.due))
    elseif j.state == "unsure" or j.state == "unsure_back" then
        local debit = j.state == "unsure"
        rows[#rows + 1] = info("Payment to verify", (debit and "- " or "+ ") .. money(j.paying))
        rows[#rows + 1] = { kind = "action", label = "BuckMe shows it", run = function()
            local ok, code = self:resolve(id, true)
            return ok and (debit and "The works are paid and go on." or "The refund is recorded.") or D.say(code)
        end }
        rows[#rows + 1] = { kind = "action", label = "BuckMe does not show it", run = function()
            local ok, code = self:resolve(id, false)
            return ok and (debit and "Nothing was taken: the works are off." or "The refund will be paid in a moment.") or D.say(code)
        end }
    end
    rows[#rows + 1] = info("Price", money(j.cost))
    local back = self:refund_of(id)
    if back then
        rows[#rows + 1] = { kind = "action", label = "Cancel, " .. money(back) .. " back",
            ask = { title = "Cancel the works?", body = name .. "\n" .. money(back) .. " of " .. money(j.cost) .. " is given back." },
            run = function()
                local ok, got, waiting = self:cancel(id)
                if not ok then return D.say(got) end
                return "The works are cancelled. " .. money(got) .. " paid to BuckMe."
                    .. (waiting > 0 and (" " .. money(waiting) .. " will follow.") or "")
            end }
    end
end

function Dev:home_page(id)
    local v, rows = self:value(id), {}
    if not v then return { title = name_of(self, id), rows = { info("Status", "No estimate right now. Try again in a moment") } } end
    self:_job_rows(id, rows)
    rows[#rows + 1] = info("Standing (est.)", v.level_name .. ", " .. v.score .. " / 100")
    rows[#rows + 1] = info("Worth (est.)", money(v.market))
    if v.resale then rows[#rows + 1] = info("Sold today", money(v.resale)) end
    rows[#rows + 1] = info(v.area_from == "room" and "Area" or "Area (est.)", floor(v.area + 0.5) .. " m2, " .. money(v.price_m2) .. "/m2")
    rows[#rows + 1] = info("Empty home", money(v.shell))
    rows[#rows + 1] = info("Furniture (est.)", v.pending and "Being valued" or (money(v.furniture) .. ", " .. plural(v.pieces, "piece")))
    rows[#rows + 1] = info("Rent a month", money(v.rent))
    rows[#rows + 1] = info("Gross yield a year", percent(v.gross))
    rows[#rows + 1] = info("Charges a year (est.)", money(v.charges))
    rows[#rows + 1] = info("Empty time (est.)", percent(v.vacancy))
    rows[#rows + 1] = info("Net yield (est.)", percent(v.net))
    if not self.jobs[id] and not self.damaged[id] then
        local offers, all = self:offers(id)
        local list = {}
        if self.rentals and self.rentals:status(id) then
            list[1] = info("Works", "End the rental first")
        else
            for _, o in ipairs(offers) do
                local price = money(o.cost)
                local body = { v.name, o.name .. ": " .. price .. ", " .. days_text(o.days) .. "." }
                for _, l in ipairs(o.lines) do body[#body + 1] = l.what .. ", " .. money(l.cost) end
                body[#body + 1] = "Standing after: " .. o.level .. ", " .. o.score .. " / 100 (estimate)."
                list[#list + 1] = { kind = "action", label = o.name .. ", " .. price,
                    ask = { title = "Order these works?", body = table.concat(body, "\n") },
                    run = function()
                        local ok, code, short = self:order(id, o.change, o.cost)
                        if ok and code.cost == 0 then return o.name .. " at " .. v.name .. ": done." end
                        if ok then return "The builders start at " .. v.name .. ". " .. price .. " paid from BuckMe." end
                        if code == "insufficient" and short then return "Not enough money on BuckMe: you are short of " .. money(short) .. "." end
                        return D.say(code)
                    end }
            end
            if not all then list[#list + 1] = info("Estimates", "Being worked out")
            elseif #list == 0 then list[1] = info("Works", "Nothing to offer here") end
        end
        rows[#rows + 1] = { kind = "page", key = "dev:order:" .. id, label = "Order works", page = { title = "Works: " .. v.name, rows = list } }
    end
    return { title = v.name, rows = rows }
end

-- What changes when the page of a home has to be made again.
local function stamp(self, id)
    local k, j, home = self.known[id], self.jobs[id], self:home(id)
    local l = home and home.lease
    return table.concat({ k and k.serial or 0, j and (j.uid .. j.state .. ceil(j.left * 10) .. "," .. j.due .. tostring(j.refused) .. tostring(j.drop)) or "-",
        tostring(self.damaged[id]), home and (home.rent .. "," .. home.price .. "," .. tostring(home.paid) .. "," .. home.name) or "-",
        l and (l.state .. l.satisfaction .. "," .. l.condition) or "-" }, "|")
end

function Dev:page()
    local d, rows = self:dashboard(), {}
    if d.homes == 0 then return { title = "Development", rows = { info("Homes", "None yet") } } end
    rows[1] = info("Homes", d.homes .. ", " .. d.let .. " let (" .. d.occupancy .. " %)")
    rows[2] = info("Worth (est.)", money(d.value))
    rows[3] = info("Sold today", money(d.resale))
    rows[4] = info("Rent a month", money(d.rent) .. " of " .. money(d.potential))
    rows[5] = info("Charges a year (est.)", money(d.charges))
    rows[6] = info("Net yield (est.)", percent(d.yield))
    if d.works > 0 then rows[7] = info("Works", plural(d.works, "home") .. ", " .. money(d.works_cost)) end
    for _, b in ipairs(d.buildings) do
        local sub = { info("Homes", b.units .. (b.doors and (" at " .. plural(b.doors, "door")) or "") .. ", " .. b.let .. " let"),
            info("Worth (est.)", money(b.value)), info("Sold today", money(b.resale)),
            info("Rent a month", money(b.rent) .. " of " .. money(b.potential)),
            info("Charges a year (est.)", money(b.charges)), info("Net yield (est.)", percent(b.yield)) }
        if b.bonus > 0 then sub[#sub + 1] = info("Several homes here", "charges - " .. floor(b.bonus * 100 + 0.5) .. " %") end
        if b.best then
            sub[#sub + 1] = info("Best yield", b.best.name)
            sub[#sub + 1] = info("Weakest yield", b.worst.name)
        end
        for _, v in ipairs(b.homes) do
            sub[#sub + 1] = { kind = "page", key = "dev:home:" .. v.id, home = v.id, label = v.name .. " - " .. v.level_name }
        end
        rows[#rows + 1] = { kind = "page", key = "dev:site:" .. b.id, label = b.name .. " (" .. b.units .. ")", page = { title = b.name, rows = sub } }
    end
    return { title = "Development", rows = rows }
end

-- Rows for a menu library. done(text): says it and closes or refreshes the menu, as vcl_menu does.
local render
local function render_rows(self, UI, page, done)
    local rows = {}
    for _, r in ipairs(page.rows) do
        local row
        if r.kind == "info" then
            row = UI.info(r.label, r.value)
        elseif r.kind == "action" then
            row = UI.action(r.label, function()
                if not r.ask then return done(r.run()) end
                UI.confirm(r.ask.title, r.ask.body, function(yes) if yes then done(r.run()) end end)
            end)
        elseif r.home then
            -- The page of a home is made again only when something in it changed.
            local drawn, now = self.drawn[UI], stamp(self, r.home)
            if not drawn then drawn = {} self.drawn[UI] = drawn end
            local had = drawn[r.home]
            if not had or had.stamp ~= now then
                had = { stamp = now, menu = render(self, UI, self:home_page(r.home), done) }
                drawn[r.home] = had
            end
            row = UI.submenu(r.label, had.menu)
        else
            row = UI.submenu(r.label, render(self, UI, r.page, done))
        end
        if r.key and UI.tag then UI.tag(row, "development", { key = r.key }) end    -- keeps the player on his page
        rows[#rows + 1] = row
    end
    return rows
end
function render(self, UI, page, done) return UI.menu(page.title, render_rows(self, UI, page, done)) end

-- One row to add to the menus: "Development". done is optional.
function Dev:row(UI, done)
    self.drawn_left = self.DRAWN
    done = done or function(text)
        UI.notify(text)
        if UI.close_all then UI.close_all() end
    end
    local label = "Development" .. (self.fresh > 0 and (" (" .. self.fresh .. ")") or "")
    -- Made when it is opened: the app builds its menu again every second.
    local row = UI.submenu(label, require("vcl_memory").spare("vcl_menu").lazy(UI, "Development", function()
        return render_rows(self, UI, self:page(), done)
    end))
    if UI.tag then UI.tag(row, "development", { key = "development" }) end
    return row
end

return require("vcl_memory").page("vcl_development_pages", Dev)
