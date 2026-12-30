-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL letting pages: Tenants, Maintenance, Renovations and the rules of the game, for the side menu and for the app (both
-- offer the same calls, see vcl_menu). Reads the modules, changes nothing by itself.
-- Common subset of Luau and Lua 5.1. Player-facing strings are in English, plain ASCII.

local Talk = require("vcl_memory").spare("vcl_tenant_talk")
local Letting = require("vcl_letting")
local Rules = require("vcl_rules")
local Pay = require("vcl_pay")
local Value = require("vcl_value")
local Tenants = require("vcl_tenants")
local Incidents = require("vcl_incidents")
local Places = require("vcl_let_places")

local Pages = {}
Pages.__index = Pages

local function money(n)
    n = math.floor((tonumber(n) or 0) + 0.5)
    local s = string.reverse((string.gsub(string.reverse(tostring(math.abs(n))), "(%d%d%d)", "%1 ")))
    if string.sub(s, 1, 1) == " " then s = string.sub(s, 2) end
    return (n < 0 and "- " or "") .. s .. " $"
end
local function talk_say(code) return Tenants.say(code) or Places.say(code) or Letting.say(code) end
local function fix_say(code) return Incidents.SAY[code] or Letting.say(code) end
-- What he answers, in his own words when he has some.
local function said(text, words) return type(words) == "string" and words ~= "" and (text .. "\n\"" .. words .. "\"") or text end
local function minutes(seconds) return math.max(1, math.ceil((seconds or 0) / 60)) .. " min of play" end
local function days(n) return n == 1 and "1 day" or (math.floor(n + 0.5) .. " days") end

-- opts: core, rentals, tenants, incidents, letting, value, upkeep, development, rules, pay ; catalog() (opens the furnishing) or nil ;
--   on_calm(id, way), optional: a conflict was settled from here ; places (vcl_let_places), optional
function Pages.new(opts)
    local self = setmetatable({}, Pages)
    for k, v in pairs(opts) do self[k] = v end
    self.draft = {}         -- [home] = { uid, rent }: the rent being prepared, not proposed yet
    return self
end

local WORDS = { { 80, "Excellent" }, { 60, "Good" }, { 40, "Fair" }, { 20, "Poor" }, { -1, "Bad" } }
local function word(v)
    for _, w in ipairs(WORDS) do if (v or 0) > w[1] then return w[2] end end
    return "Bad"
end
local function mood(v) return word(v) .. " (" .. math.floor((v or 0) + 0.5) .. " / 100)" end
local URGENT = { "Can wait", "Soon", "Urgent" }

-- c: { UI, tag(row, kind, data), done(text), gps(id, name) }
function Pages:_home(c, id) return self.letting:name(id) end

local function ask(c, title, body, fn)
    c.UI.confirm(title, body, function(yes) if yes then fn() end end)
end

local function gps_row(self, c, id)
    return c.UI.action("Set GPS", function()
        c.UI.notify(c.gps(id, self:_home(c, id)) and "The GPS is set." or "The GPS does not answer right now. Try again in a moment.")
    end)
end

-- The parking place that goes with a home that is let, or up for rent ; nil: none.
function Pages:place_row(c, id)
    if not self.places then return nil end
    local _, n = self.places:of(id)
    return n and c.UI.info("Parking place", "Place " .. n .. " goes with the lease") or nil
end

-- Up for rent, from the page of a home whose building has a place of its own for it: with the place, or without. nil: no such place.
-- offer(with, rent) asks, then does it.
function Pages:offer_row(c, id, offer)
    local k = self.places and self.places:choice(id)
    if not k then return nil end
    local UI, rows = c.UI, {}
    if k.with then
        rows[1] = UI.action("With a parking place: " .. money(k.with), function() offer(true, k.with) end)
    else rows[1] = UI.info("With a parking place", "Not now. " .. Places.SAY.car) end
    rows[2] = UI.action("Without: " .. money(k.without), function() offer(false, k.without) end)
    if k.with then rows[3] = UI.info("Good to know", "While the place is let you cannot park on it. It comes back with the end of the lease.") end
    return c.tag(UI.submenu("Put up for rent", UI.menu("Put up for rent", rows)), "letting", { key = "offer:" .. id })
end

-- REPAIRS -----------------------------------------------------------------------------------------------------
function Pages:repair_page(c, it)
    local UI, rows = c.UI, {}
    local inc = self.incidents
    rows[#rows + 1] = UI.info("Home", it.home)
    if it.tenant then rows[#rows + 1] = UI.info("From", it.tenant) end
    if it.text then rows[#rows + 1] = UI.info("Message", it.text) end
    if it.room_hint then rows[#rows + 1] = UI.info("Where", it.room_hint) end
    rows[#rows + 1] = UI.info("Urgency", URGENT[it.severity] or it.severity_name or "Soon")
    rows[#rows + 1] = UI.info("Reported", minutes(it.age) .. " ago")
    if it.minded then rows[#rows + 1] = UI.info("Tenant", "Tired of waiting") end
    if it.state == "unsure" then
        rows[#rows + 1] = UI.info("Bill to check", money(it.cost) .. ": is it in BuckMe's transactions?")
        rows[#rows + 1] = UI.action("BuckMe shows it", function()
            c.done(inc:resolve(it.id, true) and "Recorded as paid." or Letting.say("not_ready"))
        end)
        rows[#rows + 1] = UI.action("BuckMe does not show it", function()
            c.done(inc:resolve(it.id, false) and "Nothing was taken." or Letting.say("not_ready"))
        end)
    elseif it.state == "booked" then
        rows[#rows + 1] = UI.info("Contractor", "On it, " .. days(math.max(1, math.ceil(it.booked_days or 1))) .. " left")
    else
        local bought = self.letting and self.letting:materials_paid(it.id, it.uid) or false
        if self.rules:on("manual") then
            if it.taken then
                rows[#rows + 1] = UI.info("You do it", "Go in, up to the spot, press E")
                rows[#rows + 1] = UI.info("Materials", bought and "Paid" or money(it.diy or it.parts) .. ", when you start")
            else
                rows[#rows + 1] = UI.action("Do it myself, " .. money(it.diy or it.parts), function()
                    local ok, code = inc:accept(it.id)
                    if ok then c.gps(it.id, it.home) end
                    c.done(ok and "Job accepted. The GPS is set. You pay when you start." or fix_say(code))
                end)
            end
        end
        local price = it.pro or it.cost
        rows[#rows + 1] = UI.action("Send a contractor, " .. money(price), function()
            ask(c, "Send a contractor?", it.title .. "\n" .. it.home .. "\n" .. money(price) .. " from BuckMe."
                .. (bought and "\nYour own materials are lost." or ""), function()
                local ok, code = inc:repair(it.id, "contractor")
                c.done(ok and "A contractor is on the way. You will be told when it is fixed." or fix_say(code))
            end)
        end)
        rows[#rows + 1] = gps_row(self, c, it.id)
        rows[#rows + 1] = UI.action("Later", function()
            inc:snooze(it.id)
            c.done("Noted. The problem stays.")
        end)
    end
    return c.tag(UI.submenu(it.title .. " - " .. it.home, UI.menu(it.title, rows)), "message",
        { key = "msg:" .. it.id, title = it.title, home = it.home, severity = it.severity, tenant = it.tenant })
end

local STATES = { { "plumbing", "Plumbing" }, { "power", "Electricity" }, { "furniture", "Furniture" }, { "clean", "Cleanliness" },
    { "finishes", "Finishes" }, { "security", "Security" } }
function Pages:state_page(c, id)
    local s = self.upkeep:state(id)
    if not s then return nil end
    local rows = { c.UI.info("Overall", mood(s.general)) }
    for _, r in ipairs(STATES) do rows[#rows + 1] = c.UI.info(r[2], mood(s[r[1]])) end
    return c.UI.submenu(self:_home(c, id) .. ": " .. string.lower(word(s.general)), c.UI.menu("State of the home", rows))
end

function Pages:maintenance(c)
    local rows = {}
    local bill = self.pay:to_verify()
    if bill then
        rows[#rows + 1] = c.UI.info("Bill to check", money(bill.amount) .. " when the game stopped. Is it in BuckMe's transactions?")
        rows[#rows + 1] = c.UI.action("BuckMe shows it", function()
            c.done(self.pay:resolve(true) and (bill.back and "Recorded as received." or "Recorded as paid.") or Letting.say("not_ready"))
        end)
        rows[#rows + 1] = c.UI.action("BuckMe does not show it", function()
            c.done(self.pay:resolve(false) and (bill.back and "It still waits for you: collect it again." or "Nothing was taken.") or Letting.say("not_ready"))
        end)
    end
    for _, it in ipairs(self.incidents:list()) do rows[#rows + 1] = self:repair_page(c, it) end
    if #rows == 0 then rows[1] = c.UI.info("Repairs", "Nothing to fix") end
    for _, id in ipairs(self.core:owned()) do rows[#rows + 1] = self:state_page(c, id) end
    return rows
end

-- WISHES AND RENT ---------------------------------------------------------------------------------------------
local ANSWERS = {
    accept = "Agreed. Now order it under Estate, Renovations. The new rent starts once it is done.", refuse = "The answer is no.", think = "Your tenant wants to think about it.",
    drop = "Your tenant gives up the idea.",
}

local function round_to(v, step) return math.floor(v / step + 0.5) * step end

function Pages:deal_page(c, id, w)
    local UI, rows, T = c.UI, {}, self.tenants
    local cost = self.letting:cost(id, w)
    local lease = self.rentals:status(id)
    local rent = lease and lease.rent or 0
    if w.text then rows[#rows + 1] = UI.info("Message", w.text) end
    if not cost then
        rows[#rows + 1] = UI.info("Cost", "Being worked out")
        return rows
    end
    if cost.pro then rows[#rows + 1] = UI.info("Contractor", money(cost.pro) .. ", " .. days(math.max(1, math.ceil(cost.days or 1)))) end
    if cost.self then rows[#rows + 1] = UI.info(w.kind == "piece" and "The piece" or "By yourself", money(cost.self)) end
    rows[#rows + 1] = UI.info("Next", "Agree first. You order and pay the work after")
    rows[#rows + 1] = UI.info("Rent now", money(rent))
    if w.state == "counter" and w.counter then
        rows[#rows + 1] = UI.info("Your tenant offers", money(w.counter))
        rows[#rows + 1] = UI.action("Accept " .. money(w.counter), function()
            local ok, code = T:take_counter(id)
            c.done(ok and ANSWERS.accept or talk_say(code))
        end)
    end
    local step = math.max(10, round_to(rent * 0.01, 10))
    local d = self.draft[id]
    if not d or d.uid ~= w.uid then
        d = { uid = w.uid, rent = rent + round_to(math.max(step, math.min(rent * 0.12, cost.gain_rent)), step) }
        self.draft[id] = d
    end
    local _, chance = T:odds(id, d.rent)
    if UI.slider then
        rows[#rows + 1] = UI.slider("New rent", { min = rent, max = rent + step * 60, step = step, value = d.rent, format = "%d $", id = "rent:" .. id },
            function(v) d.rent = math.floor(v + 0.5) end)
    end
    rows[#rows + 1] = UI.info("Chances", tostring(chance))
    local least = cost.self and cost.pro and math.min(cost.self, cost.pro) or cost.self or cost.pro
    local back = Value.payback(least, d.rent - rent)
    rows[#rows + 1] = UI.info("Paid back", back and ("after " .. back .. (back == 1 and " rent" or " rents")) or "never, it is a gift")
    if d.rent > rent then
        rows[#rows + 1] = UI.action("Propose " .. money(d.rent), function()
            local answer, amount, words = T:propose(id, d.rent)
            if answer == "counter" then
                c.done("Your tenant could pay " .. money(amount) .. ".")
            else
                c.done(ANSWERS[answer] and said(ANSWERS[answer], words) or talk_say(amount))
            end
        end)
    end
    rows[#rows + 1] = UI.action("Agree, same rent", function()
        local answer, code = T:propose(id, rent)
        c.done(answer == "accept" and "Agreed at the same rent. Now order it under Estate, Renovations." or ANSWERS[answer] or talk_say(code))
    end)
    rows[#rows + 1] = UI.action("Not now", function()
        local ok, code = T:postpone(id)
        c.done(ok and said("Your tenant will wait a little.", code) or talk_say(code))
    end)
    rows[#rows + 1] = UI.action("Refuse", function()
        local ok, code = T:refuse(id)
        c.done(ok and said("You said no.", code) or talk_say(code))
    end)
    return rows
end

function Pages:work_page(c, id, a)
    local UI, rows, L = c.UI, {}, self.letting
    local lease = self.rentals:status(id)
    if lease and a.rent then rows[#rows + 1] = UI.info("Rent once done", money(a.rent) .. (a.rent == lease.rent and ", as now" or "")) end
    local by_hand, order = L:job(id), self.development and self.development:job(id) or nil
    if by_hand then
        if by_hand.mode == "paint" then
            rows[#rows + 1] = UI.info("You are painting", (by_hand.done or 0) .. " of " .. (by_hand.total or "?") .. " walls")
            rows[#rows + 1] = UI.info("How", "Go in, up to a wall, press E")
        else
            rows[#rows + 1] = UI.info("Delivered", "Place " .. (Letting.PIECE_NAMES[by_hand.want or ""] or "it") .. " in the home")
            if self.catalog then rows[#rows + 1] = UI.action("Open the catalog", self.catalog) end
        end
        rows[#rows + 1] = gps_row(self, c, id)
        rows[#rows + 1] = c.tag(UI.action("Give up this work", function()
            ask(c, "Give up?", "The materials are lost." .. (a.uid and " What you agreed on still stands." or ""), function()
                local ok, code = L:give_up(id)
                c.done(ok and "The work is off." or Letting.say(code))
            end)
        end), "danger")
    elseif order then
        rows[#rows + 1] = UI.info("Contractor", order.state == "active" and (order.done .. " % done") or "Done, shown once you are out")
        local back = order.state == "active" and self.development:refund_of(id)
        if back then
            rows[#rows + 1] = c.tag(UI.action("Cancel, " .. money(back) .. " back", function()
                ask(c, "Cancel the works?", money(back) .. " comes back to BuckMe. What you agreed on still stands.", function()
                    local ok, got = self.development:cancel(id)
                    c.done(ok and "The works are cancelled." or Letting.say(got))
                end)
            end), "danger")
        end
    else
        local cost = L:cost(id, a)
        if not cost then
            rows[#rows + 1] = UI.info("Cost", "Being worked out")
            return rows
        end
        if cost.self then
            local label = a.kind == "piece" and "Buy it, " or "Do it myself, "
            rows[#rows + 1] = UI.action(label .. money(cost.self), function()
                ask(c, a.kind == "piece" and "Buy the piece?" or "Buy the materials?", self:_home(c, id) .. "\n" .. money(cost.self) .. " from BuckMe.", function()
                    local ok, code = L:start(id, cost.self)
                    if ok then c.gps(id, self:_home(c, id)) end
                    c.done(ok and (a.kind == "piece" and "Delivered. Go in and place it where you like." or "The paint is there. Go in and press E at a wall.")
                        or Letting.say(code))
                end)
            end)
        end
        if cost.pro then
            rows[#rows + 1] = UI.action("Send a contractor, " .. money(cost.pro), function()
                ask(c, "Send a contractor?", self:_home(c, id) .. "\n" .. money(cost.pro) .. " from BuckMe, about " .. days(math.max(1, math.ceil(cost.days or 1))) .. ".", function()
                    local ok, code = L:hire(id, cost.pro)
                    c.done(ok and "The builders start today." or Letting.say(code))
                end)
            end)
        end
        if a.uid then
            rows[#rows + 1] = c.tag(UI.action("Take your word back", function()
                ask(c, "Take your word back?", "Your tenant counts on it and will not like that.", function()
                    local ok, code = self.tenants:cancel(id)
                    c.done(ok and said("The agreement is off.", code) or talk_say(code))
                end)
            end), "danger")
        end
    end
    return rows
end

local function wish_rows(self, c, id)
    local w = self.tenants:wish(id)
    if w then return w, self:deal_page(c, id, w), "asked" end
    local a = self.tenants:agreed(id)
    if a then return a, self:work_page(c, id, a), "agreed" end
    return nil
end

local COLOURS = { { "white", "White" }, { "sage", "Green" }, { "blue", "Teal" }, { "terracotta", "Terracotta" }, { "sand", "Sand" } }

-- The owner's own ideas in a home nobody lives in: painting by hand. The rest is under Development.
function Pages:own_page(c, id)
    local L = self.letting
    local rows, j = {}, L:job(id)
    if self.rentals:status(id) and not j then return nil end        -- one begun for a former tenant: to finish, or to give up
    if j then
        rows = self:work_page(c, id, { kind = j.mode })
    else
        for _, k in ipairs(COLOURS) do
            if L:can_paint(id, k[1]) then
                local cost = L:cost(id, { kind = "paint", change = { finish = { walls = k[1] } } })
                if cost and cost.self then
                    rows[#rows + 1] = c.UI.action("Paint it " .. string.lower(k[2]) .. " myself, " .. money(cost.self), function()
                        ask(c, "Buy the paint?", self:_home(c, id) .. "\n" .. money(cost.self) .. " from BuckMe.", function()
                            local ok, code = L:paint_by_hand(id, k[1], 0, cost.self)
                            c.done(ok and "The paint is there. Go in and press E at a wall." or Letting.say(code))
                        end)
                    end)
                end
            end
        end
    end
    if #rows == 0 then return nil end
    return c.tag(c.UI.submenu(self:_home(c, id), c.UI.menu("Work by hand", rows)), "letting", { key = "own:" .. id })
end

function Pages:renovations(c)
    local rows = {}
    for _, id in ipairs(self.core:owned()) do
        local w, sub, state = wish_rows(self, c, id)
        if w then
            local title = w.title or "Works"
            rows[#rows + 1] = c.tag(c.UI.submenu(title .. " - " .. self:_home(c, id), c.UI.menu(title, sub)), "message",
                { key = "wish:" .. id, title = title, home = self:_home(c, id) .. (state == "agreed" and ", agreed" or ""), severity = state == "agreed" and 1 or 2 })
        end
        if state ~= "agreed" then rows[#rows + 1] = self:own_page(c, id) end
    end
    if #rows == 0 then rows[1] = c.UI.info("Renovations", "No request from your tenants") end
    return rows
end

-- TENANTS -----------------------------------------------------------------------------------------------------
local WAYS = {
    talk = { "Talk it over", "Try to calm things down with words." }, pay = { "Offer money", "" },
    fix = { "Promise the repairs", "Open repairs must then be done quickly." }, rent = { "Lower the rent", "10 % less, for as long as the lease lasts." },
    evict = { "End the lease", "Your tenant leaves the home." },
}

function Pages:conflict_rows(c, id, rows)
    local k = self.tenants:conflict(id)
    if not k then return end
    rows[#rows + 1] = c.UI.info("Conflict", tostring(k.reason or "Your tenant is angry") .. " (level " .. k.level .. " of 4)")
    for _, way in ipairs(k.ways or {}) do
        local w = WAYS[way]
        if w and way ~= "evict" then
            local label = w[1] .. (way == "pay" and k.price and (", " .. money(k.price)) or "")
            rows[#rows + 1] = c.UI.action(label, function()
                ask(c, w[1] .. "?", way == "pay" and (money(k.price) .. " from BuckMe.") or w[2], function()
                    local ok, text = self.tenants:calm(id, way)
                    if ok and self.on_calm then self.on_calm(id, way) end
                    c.done(ok and (type(text) == "string" and text or "Your tenant calms down.") or talk_say(text))
                end)
            end)
        end
    end
end

function Pages:tenant_page(c, t)
    local UI, rows, id = c.UI, {}, t.id
    local lease, p = self.rentals:status(id), t.person or t
    if not lease then return nil end
    self:conflict_rows(c, id, rows)         -- what can be done comes first: a page opens at its top
    local held = lease.held or 0
    if held > 0 then rows[#rows + 1] = UI.info("Late rent", money(held) .. ", promised in " .. minutes(lease.held_for)) end
    if lease.owed > held then rows[#rows + 1] = UI.info("Rent waiting (BuckMe full)", money(lease.owed - held)) end
    if lease.unsure > 0 then rows[#rows + 1] = UI.info("Rent to verify", money(lease.unsure) .. ": see the Inbox") end
    local w, sub, state = wish_rows(self, c, id)
    if w then rows[#rows + 1] = c.tag(UI.submenu((state == "asked" and "Request: " or "Agreed: ") .. tostring(w.title or "works"), UI.menu(tostring(w.title or "Works"), sub)), "letting", { key = "wish:" .. id }) end
    for _, it in ipairs(self.incidents:list()) do if it.id == id then rows[#rows + 1] = self:repair_page(c, it) end end
    if self.letting:may_visit(id) then
        rows[#rows + 1] = UI.info("Visit", "You may go in now")
        rows[#rows + 1] = gps_row(self, c, id)
    else
        rows[#rows + 1] = UI.action("Ask to come over", function()
            local ok, code = self.letting:visit(id)
            if ok then c.gps(id, self:_home(c, id)) end
            c.done(ok and "You are expected. The GPS is set." or Letting.say(code))
        end)
    end
    rows[#rows + 1] = UI.info("Home", self:_home(c, id))
    rows[#rows + 1] = UI.info("Who", (p.age and (p.age .. ", ") or "") .. tostring(p.job or "-") .. ((p.household or 1) > 1 and (", household of " .. p.household) or ""))
    if p.income then rows[#rows + 1] = UI.info("Income a month", money(p.income)) end
    rows[#rows + 1] = UI.info("Rent", money(lease.rent) .. " every " .. math.floor(self.rentals.PERIOD / 60) .. " min of play")
    rows[#rows + 1] = self:place_row(c, id)
    rows[#rows + 1] = UI.info("Next rent", lease.paused and "On hold: a repair is waiting" or ("in " .. minutes(lease.left)))
    rows[#rows + 1] = UI.info("Rents paid", lease.count .. ", " .. money(lease.earned))
    rows[#rows + 1] = UI.info("Likes the home", mood(lease.satisfaction))
    rows[#rows + 1] = UI.info("Trust", mood(t.trust))
    rows[#rows + 1] = UI.info("Respect", mood(t.respect))
    rows[#rows + 1] = UI.info("Anger", math.floor((t.anger or 0) + 0.5) .. " / 100")
    if t.risk then rows[#rows + 1] = UI.info("May leave", t.risk >= 60 and "Likely" or t.risk >= 30 and "Possible" or "Unlikely") end
    if type(t.history) == "table" and #t.history > 0 then
        local past = {}
        for _, h in ipairs(t.history) do past[#past + 1] = UI.info(tostring(h.label or "Event"), tostring(h.value or h.text or "")) end
        rows[#rows + 1] = c.tag(UI.submenu("History", UI.menu("History", past)), "letting", { key = "hist:" .. id })
    end
    if c.end_lease then rows[#rows + 1] = c.tag(UI.action("End the lease", function() c.end_lease(id) end), "danger") end
    return c.tag(UI.submenu(p.name .. " - " .. self:_home(c, id), UI.menu(p.name, rows)), "message",
        { key = "tenant:" .. id, title = p.name, home = self:_home(c, id) .. ", " .. (self.tenants:conflict(id) and "in conflict with you" or string.lower(word(lease.satisfaction))),
            severity = self.tenants:conflict(id) and 3 or lease.satisfaction < 40 and 2 or 1 })
end

-- The people who came for a home put up for rent: one page for each home, one for each of them.
function Pages:choice_page(c, id)
    local lease = self.rentals:status(id)
    local list = lease and lease.choosing and self.tenants:candidates(id)
    if not list then return nil end
    local UI, home, rows = c.UI, self:_home(c, id), {}
    rows[1] = UI.info("If you do not choose", list[1].person.first .. " takes it in " .. minutes(lease.left))
    rows[2] = UI.info("You ask for", money(lease.rent) .. " every " .. math.floor(self.rentals.PERIOD / 60) .. " min of play")
    local given = self:place_row(c, id)
    rows[3] = given
    for _, k in ipairs(list) do
        local p = k.person
        -- with: the place this person asks for, though the home is offered without one
        local function choose(with)
            local rent = with and k.rent + Places.more(k.rent) or k.rent
            return UI.action("Choose " .. p.first .. (with and " with a place, " or ", ") .. money(rent), function()
                ask(c, "Rent to " .. p.name .. "?", home .. (with and ", with its parking place" or "") .. "\n" .. money(rent) .. " every " .. math.floor(self.rentals.PERIOD / 60)
                    .. " min of play. To go in, you will have to ask.", function()
                    local ok, code
                    if with then ok, code = self.places:choose(id, k.seed, true) else ok, code = self.tenants:choose(id, k.seed) end
                    c.done(ok and (p.name .. " has moved in.") or code == "none" and "Too late, this person is not waiting any more." or talk_say(code))
                end)
            end)
        end
        local sub = {
            UI.info("Who", p.age .. ", " .. p.job .. (p.household > 1 and ", household of " .. p.household or "")),
            UI.info("Income a month", money(p.income)),
            UI.info("Offers", money(k.rent) .. (k.rent < lease.rent and " (less than you ask)" or k.rent > lease.rent and " (more than you ask)" or "")),
            UI.info("Keeps a home", self.tenants.keeps(p)),
            UI.info("Former owner says", self.tenants.reference(p)),
        }
        if self.places and Places.asks(k.seed) then
            local place, why = nil, nil
            if not given then place, why = self.places:free(id) end
            if given or place or why == "car" then
                sub[#sub + 1] = UI.info("Parking", "Asks for a place" .. (why == "car" and ". Yours holds your car: move it first, in My Garages" or place and ", and pays for it" or ""))
            end
            if place then sub[#sub + 1] = choose(true) end
        end
        sub[#sub + 1] = choose(false)
        rows[#rows + 1] = c.tag(UI.submenu(p.name .. ", " .. money(k.rent), UI.menu(p.name, sub)), "letting", { key = "cand:" .. id .. ":" .. k.seed })
    end
    rows[#rows + 1] = UI.action("None of them, look again", function()
        ask(c, "Look for other people?", "They go home. Others come in a few minutes of play.", function()
            local ok, code = self.tenants:turn_down(id)
            c.done(ok and "Other people will come." or code == "none" and "Nobody is waiting any more." or talk_say(code))
        end)
    end)
    return c.tag(UI.submenu("Choose a tenant - " .. home, UI.menu("Choose a tenant", rows)), "message",
        { key = "choose:" .. id, title = "Choose a tenant", home = home .. ", " .. #list .. " waiting", severity = 2 })
end

function Pages:tenants_rows(c)
    local rows = {}
    for _, id in ipairs(self.core:owned()) do rows[#rows + 1] = self:choice_page(c, id) end
    for _, t in ipairs(self.tenants:list()) do rows[#rows + 1] = self:tenant_page(c, t) end
    if #rows == 0 then rows[1] = c.UI.info("Tenants", "None yet. Open the page of a home of yours: Put up for rent") end
    return rows
end

-- What the inbox shows, besides the repairs: wishes, conflicts, thanks. The messages open what they are about.
function Pages:inbox(c)
    local rows = {}
    for _, m in ipairs(self.tenants:inbox()) do
        local sub = { c.UI.info("From", tostring(m.name)), c.UI.info("Message", tostring(m.text)) }
        if m.kind == "wish" then
            local _, more = wish_rows(self, c, m.id)
            for i, r in ipairs(more or {}) do if not (i == 1 and r.label == "Message") then sub[#sub + 1] = r end end
        elseif m.kind == "warn" then
            self:conflict_rows(c, m.id, sub)
        end
        if m.kind ~= "wish" then
            sub[#sub + 1] = c.UI.action("Got it", function()
                self.tenants:read(m.key)
                c.done("Message put away.")
            end)
        end
        rows[#rows + 1] = c.tag(c.UI.submenu(tostring(m.name) .. " - " .. tostring(m.home), c.UI.menu(tostring(m.name), sub)), "message",
            { key = "talk:" .. tostring(m.key), title = tostring(m.name), home = tostring(m.home), note = (Talk.EVENTS[m.event] or {}).label, severity = m.severity or 1, tenant = m.name })
    end
    -- What still waits for the owner comes first, the most serious on top; a repair already under way comes last.
    -- Seen in game on 28 Dec 2026: an urgent water leak stood below three read-and-forget messages.
    local waiting, under_way = {}, {}
    for i, it in ipairs(self.incidents:list()) do
        local to = it.state == "booked" and under_way or waiting
        to[#to + 1] = { it = it, i = i }
    end
    table.sort(waiting, function(a, b)
        local x, y = a.it.severity or 1, b.it.severity or 1
        if x ~= y then return x > y end
        return a.i < b.i
    end)
    local out = {}
    for _, w in ipairs(waiting) do out[#out + 1] = self:repair_page(c, w.it) end
    for _, r in ipairs(rows) do out[#out + 1] = r end
    for _, w in ipairs(under_way) do out[#out + 1] = self:repair_page(c, w.it) end
    return out
end

-- MONEY -------------------------------------------------------------------------------------------------------
function Pages:figures(c, id)
    local w, v = self.value:works(id), self.development and self.development:value(id) or nil
    local lease = self.rentals:status(id)
    local rows = { c.UI.info("Market rent", money(self.value:rent(id) or 0)) }
    if lease and lease.state == "let" then
        rows[#rows + 1] = c.UI.info("Rent now", money(lease.rent))
        rows[#rows + 1] = c.UI.info("Rents received", money(lease.earned))
    end
    rows[#rows + 1] = c.UI.info("Spent on works", money(w.spent))
    rows[#rows + 1] = c.UI.info("Resale today", money(self.core:resale_price(id) or 0))
    if v then rows[#rows + 1] = c.UI.info("Net yield (est.)", string.format("%.1f %%", (v.net or 0) * 100)) end
    return c.tag(c.UI.submenu("Money", c.UI.menu("Money", rows)), "letting", { key = "money:" .. id })
end

-- RULES -------------------------------------------------------------------------------------------------------
function Pages:rules_rows(c)
    local UI, rows, now = c.UI, {}, self.rules:mode()
    local list = {}
    for _, m in ipairs(Rules.MODES) do
        list[#list + 1] = UI.action(m.name .. (m.id == now.id and " (current)" or ""), function()
            local ok = self.rules:set_mode(m.id)
            c.done(ok and (m.name .. ": " .. m.text) or Letting.say("not_ready"))
        end)
        list[#list + 1] = UI.info(m.name, m.text)
    end
    rows[1] = c.tag(UI.submenu("Difficulty: " .. now.name, UI.menu("Difficulty", list)), "letting", { key = "rules:mode" })
    for _, s in ipairs(Rules.SWITCHES) do
        local row = UI.toggle(s.name, self.rules:on(s.id), function(on) self.rules:set(s.id, on) end)
        if type(row) == "table" then row.detail = s.text end       -- (at the foot of the side menu)
        rows[#rows + 1] = row
    end
    return rows
end

-- The rows of the first page. n: what waits for an answer.
function Pages:rows(c)
    -- c.lazy (vcl_menu): the page is made when it is opened, not each time the app builds its menu.
    local lazy = c.lazy or function(UI, title, fill) return UI.menu(title, fill()) end
    local function page(key, label, build)
        local menu = lazy(c.UI, (string.gsub(label, " %(%d+%)$", "")), function()
            local ok, rows = pcall(build)
            if ok then return rows end
            if self.log then self.log("VCL|LETTING|ERROR|page " .. key .. "|" .. tostring(rows)) end
            return { c.UI.info("Status", "This page could not be opened. Try again in a moment.") }
        end)
        return c.tag(c.UI.submenu(label, menu), "letting", { key = key })
    end
    local open, wishes, choices = #self.incidents:list(), 0, 0
    for _, id in ipairs(self.core:owned()) do
        local l = self.rentals:status(id)
        if l and l.choosing then choices = choices + 1 end
    end
    for _, id in ipairs(self.core:owned()) do if self.tenants:wish(id) then wishes = wishes + 1 end end
    return {
        page("tenants", "Tenants" .. (choices > 0 and (" (" .. choices .. ")") or ""), function() return self:tenants_rows(c) end),
        page("maintenance", "Maintenance" .. (open > 0 and (" (" .. open .. ")") or ""), function() return self:maintenance(c) end),
        page("renovations", "Renovations" .. (wishes > 0 and (" (" .. wishes .. ")") or ""), function() return self:renovations(c) end),
    }
end

Pages.money, Pages.Pay = money, Pay
return require("vcl_memory").page("vcl_letting_pages", Pages)
