-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_incidents that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local Types = require("vcl_incident_types")
local Store = require("vcl_home_store")
local Incidents = require("vcl_incidents")
local own = require("vcl_incidents")._own
local whole, type_of, idle, name_of, rule, bill, materials, days_of = own.whole, own.type_of, own.idle, own.name_of, own.rule, own.bill, own.materials, own.days_of
local Page = {}

local TRAIT = { paint = "paint", window = "windows", inner_door = "inner_doors" }
-- 1;uid;type;state;age;cost;snooze;paying;before;minded[;taken;left;how;sum;text]
-- state: open | unsure (a payment to verify) | booked (a contractor, paid). minded: 1 once the tenant has started to mind.
-- taken: 1 when the player does it himself. left: seconds of the contractor's work (known from the intent on, so that an
-- order is never a longer text than its intent). how: what the payment is for, c(ontractor), s(elf) or n(othing).
-- sum: the amount to verify. text: which wording. The last five are left out when they say nothing: an incident of an older
-- save has none, and reads the same.
function Page.encode(i)
    local out = table.concat({ 1, whole(i.uid), i.type, i.state, whole(i.age), whole(i.cost), whole(i.snooze),
        whole(i.paying), whole(i.before), i.minded and 1 or 0 }, ";")
    local taken, left, how, sum, text = i.taken and 1 or 0, whole(i.left), i.how or "n", whole(i.sum), math.max(1, whole(i.text))
    if taken == 0 and left == 0 and how == "n" and sum == 0 and text == 1 then return out end
    return table.concat({ out, taken, left, how, sum, text }, ";")
end
-- first: a new incident; it may not take the room Core keeps for the payments.
local function write(self, id, i, first)
    local ok, done = pcall(self.core.set_data, self.core, id, Incidents.KEY, i and Incidents.encode(i) or nil, not first)
    -- Core answers true as soon as the value is in memory: "on disk" also needs the save to have gone through.
    if ok and done == true and self.core.dirty ~= true then
        if i then i.dirty = false end
        return true
    end
    if i then i.dirty = true end
    return false
end
local function tell(self, name, id, info)
    local fn = self[name]
    if not fn then return end
    local ok, err = pcall(fn, id, info)
    if not ok then self.log("VCL|INC|ERROR|" .. name .. "|" .. tostring(err)) end
end
local function say(self, text, kind) self.notify(#text > 150 and text:sub(1, 147) .. "..." or text, kind) end
-- PRICES ------------------------------------------------------------------------------------------------------
-- Those of the type, a little more or less with the standing of the home (the price paid), never with its rent.
local function priced(self, id, amount)
    if amount <= 0 then return 0 end
    local p = self.core.state.owned[id]
    local paid = p and tonumber(p.paid) or 0
    local by = paid < 100000 and 0.75 or paid < 200000 and 0.85 or paid < 400000 and 1 or paid < 900000 and 1.1
        or paid < 1100000 and 1.25 or paid < 2500000 and 1.6 or 2.2
    return math.max(5, math.floor(amount * by / 5 + 0.5) * 5)
end
Page.priced = priced
-- Switches the whole system on or off. Open incidents stay until repaired; no new one appears while off.
function Page.set_enabled(self, on)
    if self.rules then return (self.rules:set("incidents", on == true)) == true end
    if not self.core.set_global then return false end
    return self.core:set_global("incoff", (not on) and "1" or nil) == true
end
-- WHAT A HOME REMEMBERS ----------------------------------------------------------------------------------------
local function remember(self, id)
    if not self.store then return end
    local m = self.last[id]
    self.store:set(id, Incidents.KEY, m and Store.pack({ l = m.type, q = m.quiet > 0 and math.ceil(m.quiet) or nil }) or nil)
end
Page.remember = remember
-- ENDS --------------------------------------------------------------------------------------------------------
-- An expense, counted once: when the money left. Written with the text that follows.
local function spent(self, id, paid)
    if paid <= 0 then return end
    if self.rentals.count_money then self.rentals:count_money(0, paid) end
    if self.core.note then self.core:note("E", id, paid) end
end
-- The repair is done. how: "contractor" | "self". quiet: nobody lives there any more.
local function closed(self, id, i, how, quiet)
    local t = type_of(i)
    self.open[id] = nil
    if self.upkeep then self.upkeep:restore(id, t.indicator, Incidents.FIX[t.sev] + (i.minded and Incidents.WORSE[t.sev] or 0)) end
    if not quiet then
        self.rentals:adjust(id, { sat = 8 + 2 * t.sev, cond = not self.upkeep and 10 or nil, paused = false })
        self.last[id] = { type = i.type, quiet = math.floor(Incidents.QUIET * rule(self, "gap", 1)) }
        remember(self, id)
    end
    write(self, id, nil)
    self.log("VCL|INC|FIXED|" .. id .. "#" .. i.uid .. "|" .. i.type .. "|how=" .. how .. "|days=" .. math.floor(i.age / Incidents.DAY))
    if not quiet then
        tell(self, "on_fixed", id, { how = how, days = math.floor(i.age / Incidents.DAY), sev = t.sev, type = i.type, uid = i.uid })
    end
end
Page.closed = closed
-- The contractor is paid: he takes i.left seconds from now.
local function booked(self, id, i, amount)
    i.state, i.taken, i.paying, i.before, i.sum, i.how, i.snooze = "booked", false, 0, 0, 0, nil, 0
    if i.left <= 0 then i.left = Incidents.DAY end
    spent(self, id, amount)
    write(self, id, i)
    self.log("VCL|INC|ORDERED|" .. id .. "#" .. i.uid .. "|" .. i.type .. "|paid=" .. amount .. "|days=" .. math.ceil(i.left / Incidents.DAY))
end
Page.booked = booked
-- What a payment that is now certain was for.
local function paid_for(self, id, i, amount)
    if i.how == "s" then
        spent(self, id, amount)
        closed(self, id, i, "self")
    else
        booked(self, id, i, amount)
    end
end
-- A payment was cut: the balance says whether it went through. The bank is never asked again here.
local function settle(self, id, i, dt)
    local balance = self.core.bank and self.core.bank.balance and self.core.bank.balance() or -1
    if balance < 0 then
        i.cut = i.cut - dt
        if i.cut > 0 then return end
    end
    local amount = i.paying
    if balance >= 0 and i.before > 0 and balance == i.before - amount then
        self.log("VCL|INC|RECOVERED|" .. id .. "#" .. i.uid .. "|" .. amount .. "|seen on the balance")
        i.recovered = amount                    -- written when the core is idle
    else
        i.state, i.sum = "unsure", amount
        self.log("VCL|INC|TO_VERIFY|" .. id .. "#" .. i.uid .. "|" .. amount)
    end
    i.cut, i.paying, i.before, i.dirty = nil, 0, 0, true
end
function Page.count(self)
    local n = 0
    for id in pairs(self.open) do
        if self.core.state.owned[id] then n = n + 1 end
    end
    return n
end
-- "Remind me later": no reminder for a while. The incident stays open and the tenant keeps waiting.
function Page.snooze(self, id)
    local i = self.open[id]
    if not i then return false, "none" end
    i.snooze, i.dirty = Incidents.SNOOZE, true
    return true
end
-- An incident the player may act on, or nil and why not.
local function free(self, id)
    if not idle(self) or not self.loaded or self.gen ~= self.core.gen then return nil, "not_ready" end
    local i = self.open[id]
    if not i or not self.core.state.owned[id] then return nil, "none" end
    if i.state == "unsure" or i.paying > 0 or i.recovered then return nil, "verify_first" end
    if i.state == "booked" then return nil, "booked" end
    return i
end
-- BY HAND -----------------------------------------------------------------------------------------------------
-- The player takes the job: the work itself is done there. Returns true, or false and a code: not_ready, none,
-- verify_first, booked, off (hands-on work is switched off), save_failed.
function Page.accept(self, id)
    local i, code = free(self, id)
    if not i then return false, code end
    if self.rules and not self.rules:on("manual") then return false, "off" end
    if i.taken then return true end
    i.taken, i.snooze = true, 0
    if not write(self, id, i) then
        i.taken = false
        return false, "save_failed"
    end
    self.log("VCL|INC|TAKEN|" .. id .. "#" .. i.uid .. "|" .. i.type)
    return true
end
-- The work is finished. paid: the materials, taken and counted by the caller (vcl_pay). Returns true, or false and a code:
-- not_ready (ask again), none (another incident, or closed already), not_accepted, verify_first, booked.
function Page.hands_done(self, id, uid, paid)
    local i, code = free(self, id)
    if not i then return false, code end
    if i.uid ~= uid then return false, "none" end
    if not i.taken then return false, "not_accepted" end
    self.log("VCL|INC|HANDS|" .. id .. "#" .. i.uid .. "|materials=" .. whole(paid))
    closed(self, id, i, "self")
    return true
end
-- A CONTRACTOR ------------------------------------------------------------------------------------------------
-- how "contractor": paid now, once, and the repair is done when he has finished. Returns true, the amount paid and the
-- days he takes ; or false and a code: not_ready, none, verify_first, booked, save_failed, insufficient, bank_busy.
-- how "self" (no longer offered in the game): the parts, paid on site ; the repair is done at once. One more code: too_far.
function Page.repair(self, id, how)
    local i, code = free(self, id)
    if not i then return false, code end
    local amount, days = nil, nil
    if how == "self" then
        local d = self.distance and self.distance(id) or nil
        if d == nil or d > Incidents.NEAR then return false, "too_far" end
        amount = materials(self, id, i)
    else
        how, amount, days = "contractor", bill(self, i.cost), days_of(self, type_of(i).sev)
    end
    local function undo() i.paying, i.before, i.left, i.how = 0, 0, 0, nil end
    i.left, i.how = (days or 0) * Incidents.DAY, how == "self" and "s" or "c"
    if amount > 0 then
        local bank = self.core.bank
        local before = bank.balance and bank.balance() or -1
        if before >= 0 and before < amount then
            undo()
            return false, "insufficient"
        end
        i.paying, i.before = amount, before > 0 and before or 0
        if not write(self, id, i) then          -- nothing is asked of the bank until the intent is on disk
            undo()
            return false, "save_failed"
        end
        local got = bank.debit(amount)          -- all or nothing: the amount, 0 (not enough), -1 (could not run)
        if got ~= amount then
            undo()
            write(self, id, i)
            return false, got == 0 and "insufficient" or "bank_busy"
        end
    end
    i.paying, i.before = 0, 0
    paid_for(self, id, i, amount)
    return true, amount, days
end
-- The player's answer about a payment "to verify": taken = true when BuckMe shows the money gone.
function Page.resolve(self, id, taken)
    if not idle(self) then return false, "not_ready" end
    local i = self.open[id]
    if not i or i.state ~= "unsure" then return false, "none" end
    self.log("VCL|INC|VERIFIED|" .. id .. "#" .. i.uid .. "|taken=" .. tostring(taken == true))
    if taken then
        paid_for(self, id, i, i.sum > 0 and i.sum or i.cost)
        return true
    end
    local left, how, sum = i.left, i.how, i.sum
    i.state, i.left, i.how, i.sum = "open", 0, nil, 0
    if not write(self, id, i) then
        i.state, i.left, i.how, i.sum = "unsure", left, how, sum
        return false, "save_failed"
    end
    return true
end
-- A NEW INCIDENT ----------------------------------------------------------------------------------------------
local function dice(self) return math.min(0.999999, math.max(0, self.random())) end
-- One of the rows, by their weights ; nil when none has any.
local function draw(self, rows)
    local sum = 0
    for _, r in ipairs(rows) do sum = sum + r[2] end
    if sum <= 0 then return nil end
    local at = dice(self) * sum
    for _, r in ipairs(rows) do
        at = at - r[2]
        if at < 0 then return r[1] end
    end
    return rows[#rows][1]
end
local function care_of(self, id)
    local ok, v = pcall(self.care or function() end, id)
    return ok and type(v) == "number" and math.max(0, math.min(100, v)) or 50
end
Page.care_of = care_of
local function there(t, has, traits)
    if not t.needs then return true end
    local v
    if TRAIT[t.needs] then v = traits[TRAIT[t.needs]] else v = has[t.needs] end
    return v == true or type(v) == "number" and v > 0
end
-- The types possible in this home, each with its weight. last: what happened there before.
function Page.possible(has, traits, state, care, last)
    local rows = {}
    for _, t in ipairs(Types) do
        if not t.retired and t.key ~= last and there(t, has or {}, traits or {}) then
            local bad = state and (100 - (state[t.indicator] or 100)) / 100 or 0
            local w = t.chance * (1 + 3 * bad)
            if t.care then w = w * (1.6 - 1.4 * (care or 50) / 100) end
            rows[#rows + 1] = { t, w }
        end
    end
    return rows
end
-- In one of the homes that are let, have none and are not left alone. Returns the home, or nil.
local function raise(self)
    local homes = {}
    for id in pairs(self.core.state.owned) do
        local m = self.last[id]
        if self.rentals:rented(id) and not self.open[id] and not (m and m.quiet > 0) then
            local state = self.upkeep and self.upkeep:general(id) or 100
            homes[#homes + 1] = { id, 1 + (100 - state) / 50 + (100 - care_of(self, id)) / 200 }
        end
    end
    if #homes == 0 then return nil end
    table.sort(homes, function(a, b) return a[1] < b[1] end)
    local id = draw(self, homes)
    local function ask(fn)
        if not fn then return {} end
        local ok, v = pcall(fn, id)
        if not ok then self.log("VCL|INC|ERROR|" .. id .. "|" .. tostring(v)) end
        return ok and type(v) == "table" and v or {}
    end
    local t = draw(self, Incidents.possible(ask(self.equipment), ask(self.traits), self.upkeep and self.upkeep:state(id) or nil,
        care_of(self, id), self.last[id] and self.last[id].type))
    if not t then return nil end
    local lease = self.rentals:status(id)
    local uid = whole(self.core:get_global("incn")) + 1
    local i = { uid = uid, type = t.key, state = "open", age = 0, snooze = 0, paying = 0, before = 0, minded = false,
        taken = false, left = 0, sum = 0, text = 1 + math.floor(dice(self) * #t.texts), cost = priced(self, id, t.pro) }
    self.core:put_global("incn", tostring(uid))
    if not write(self, id, i, true) then
        write(self, id, nil)                            -- not in Core's memory either: nobody was told of it
        return nil
    end
    self.open[id] = i
    self.fresh = self.fresh + 1
    if self.upkeep then self.upkeep:hit(id, t.indicator, Incidents.HIT[t.sev]) end
    say(self, (lease and lease.tenant or "Your tenant") .. ", " .. name_of(self, id) .. ": " .. t.title
        .. ". Open Vice Coast on your phone.", t.sev >= 3 and "urgent" or nil)
    self.log("VCL|INC|NEW|" .. id .. "#" .. uid .. "|" .. t.key .. "|cost=" .. i.cost)
    tell(self, "on_new", id, { type = t.key, sev = t.sev, uid = uid, title = t.title, trade = t.trade, text = t.texts[i.text] })
    return id
end
Page.raise = raise
-- The delay before the next one, for `homes` let homes.
local function gap(self, homes)
    local g = Incidents.MIN_GAP + (Incidents.MAX_GAP - Incidents.MIN_GAP) * math.min(1, math.max(0, self.random()))
    g = g * rule(self, "gap", 1) / math.min(2.5, 1 + 0.25 * (#homes - 1))
    if self.upkeep and #homes > 0 then
        local sum = 0
        for _, id in ipairs(homes) do sum = sum + (self.upkeep:general(id) or 100) end
        g = g * (0.6 + 0.4 * math.min(1, sum / #homes / 85))        -- worn homes: up to 40 % sooner
    end
    return math.max(60, math.floor(g))
end
Page.gap = gap
-- TICK --------------------------------------------------------------------------------------------------------
-- "The water leak", but "The TV breakdown".
local function the(title) return title:match("^%u%u") and title or title:sub(1, 1):lower() .. title:sub(2) end
local function step(self, id, i, dt, flush)
    if i.cut then settle(self, id, i, dt) end
    if i.cut then return end
    if not self.rentals:rented(id) then
        -- The tenant left: nobody waits for the repair. One that was paid is done all the same.
        if not idle(self) then return end
        if i.recovered and i.how ~= "s" or i.state == "booked" then
            if i.recovered then spent(self, id, i.recovered) end
            closed(self, id, i, "contractor", true)
        elseif i.recovered then
            spent(self, id, i.recovered)
            closed(self, id, i, "self", true)
        elseif i.state == "unsure" then
            return                              -- a bill nobody answered for: kept until the player says what BuckMe shows
        elseif write(self, id, nil) then
            self.open[id] = nil
            self.log("VCL|INC|DROPPED|" .. id .. "#" .. i.uid .. "|no tenant any more")
        end
        return
    end
    if i.recovered then
        if idle(self) then
            local paid = i.recovered
            i.recovered = nil
            paid_for(self, id, i, paid)
        end
        return
    end
    i.age = i.age + dt
    if i.snooze > 0 then i.snooze = math.max(0, i.snooze - dt) end
    local t = type_of(i)
    if i.state == "booked" then
        local days = math.ceil(i.left / Incidents.DAY)
        i.left = math.max(0, i.left - dt)
        if i.left <= 0 then
            if idle(self) then
                closed(self, id, i, "contractor")
                self.fresh = self.fresh + 1
                say(self, name_of(self, id) .. ": the " .. t.worker .. " is done. " .. t.title .. ": fixed.")
            end
            return
        end
        if math.ceil(i.left / Incidents.DAY) < days then i.dirty = true end     -- a restart resumes on the same day
    else
        -- Left too long: the tenant minds, and an urgent problem stops the rent until it is fixed. He is more patient
        -- when the owner said he would come himself.
        local grace = Incidents.GRACE[t.sev] * rule(self, "patience", 1) * (i.taken and 1.5 or 1)
        if not i.minded and i.age >= grace then
            i.minded, i.dirty = true, true
            self.rentals:adjust(id, { sat = -math.floor(10 * t.sev * rule(self, "mood", 1)),
                cond = not self.upkeep and -5 * t.sev or nil, paused = t.sev >= 3 or nil })
            if self.upkeep then self.upkeep:hit(id, t.indicator, Incidents.WORSE[t.sev]) end
            self.fresh = self.fresh + 1
            say(self, name_of(self, id) .. ": the " .. the(t.title) .. " is still not " .. (t.trade == "nuisance" and "settled." or "fixed.")
                .. (t.sev >= 3 and " The rent is on hold until it is." or ""), t.sev >= 3 and "urgent" or nil)
            self.log("VCL|INC|MINDED|" .. id .. "#" .. i.uid .. "|" .. i.type)
            tell(self, "on_minded", id, { sev = t.sev, type = i.type, uid = i.uid })
        elseif i.minded and self.upkeep and math.floor(i.age / Incidents.AGAIN) > math.floor((i.age - dt) / Incidents.AGAIN) then
            self.upkeep:hit(id, t.indicator, t.sev)
        end
    end
    if (flush or i.dirty) and idle(self) then write(self, id, i) end
end
Page.step = step
function Page.say(code) return Incidents.SAY[code] or "This is not possible right now. Try again in a moment." end

return require("vcl_memory").page("vcl_incidents_more", Page)
