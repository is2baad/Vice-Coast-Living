-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL incidents: things that go wrong in a home that is let (a leak, a dead fridge, a noisy neighbor...), reported by the
-- tenant on the phone. The owner accepts the job and does it on the spot (vcl_handwork plays it), or orders a contractor
-- who takes a few days. What can happen, its prices and its texts are in vcl_incident_types.
--
-- WHEN. One open incident per home at most, a few at once over the whole portfolio, spaced by a long random delay of play
-- time, shorter with more homes and with homes in a bad state. A home is left alone for a while after a repair, and
-- the same thing never happens there twice in a row. WHAT: drawn among the things possible in THIS home (no washing
-- machine, no washing machine fault), more often where the home is worn (vcl_upkeep).
-- An incident wears the home; a repair gives that back. It never raises the rent or the value.
--
-- SAVED: an incident is one short text kept with the property in the save game (Core data key "inc"). Counters and the
-- old switch are data of the whole game (Core globals "incn", "inct", "incoff"). What happened last in a home and its quiet
-- time are in vcl_home_store (key "inc"): losing them costs nothing.
--
-- MONEY SAFETY: a contractor is paid when he is ordered, through the same kind of journal as the rents (vcl_rentals):
-- the intent (amount, balance just before, days of work) is saved, then the bank is asked, then the order is written. An
-- interrupted payment is never asked again by itself: if the balance shows exactly the amount gone, the order stands;
-- otherwise it becomes "to verify" and the player says what BuckMe shows. The materials of the work by hand are paid
-- by the caller, with vcl_pay.
-- Logic only, no game call. Common subset of Luau and Lua 5.1. Tested outside the game.

local Types = require("vcl_incident_types")
local Store = require("vcl_home_store")

local Incidents = {}
Incidents.__index = Incidents

Incidents.KEY = "inc"
Incidents.MIN_GAP = 1800        -- seconds of play between two incidents, at least
Incidents.MAX_GAP = 3600        -- and at most (one home, in a good state, standard mode)
Incidents.MAX_OPEN = 2          -- open incidents over the whole portfolio, when there are no rules
Incidents.QUIET = 600           -- a home is left alone this long after a repair
Incidents.SNOOZE = 600          -- "remind me later"
Incidents.SAVE_EVERY = 120
Incidents.BANK_WAIT = 30        -- after a cut payment: how long a bank that does not answer is waited for
Incidents.DAY = 40              -- seconds of play in a day
Incidents.NEAR = 25             -- metres from the entrance to repair on site
Incidents.AGAIN = 400           -- a problem the tenant minds goes on wearing the home, this often
Incidents.GRACE = { 2400, 1200, 600 }       -- by severity: seconds before the tenant starts to mind
Incidents.HIT = { 4, 8, 14 }                -- points of the indicator when it happens
Incidents.WORSE = { 3, 6, 10 }              -- and when it is left too long
Incidents.FIX = { 8, 16, 28 }               -- what a repair gives back
Incidents.TYPES = Types
Incidents.SEVERITY = { "Minor", "Serious", "Urgent" }

local BY_KEY = {}
for i, t in ipairs(Types) do BY_KEY[t.key] = i end
local TRAIT = { paint = "paint", window = "windows", inner_door = "inner_doors" }

local function whole(v) return math.max(0, math.floor(tonumber(v) or 0)) end

local function money(n)
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1 "):reverse()
    if out:sub(1, 1) == " " then out = out:sub(2) end
    return out .. " $"
end

local function type_of(i) return Types[BY_KEY[i.type]] end

-- opts: core ; rentals ; log(text) ; notify(text) ; random() -> 0..1 ;
--       distance(id) -> metres between the player and the entrance of that home, or nil when unknown ;
-- and, each of them optional:
--       rules (vcl_rules) ; store (vcl_home_store) ; upkeep (vcl_upkeep) ; care(id) -> 0..100, how the tenant treats the home ;
--       equipment(id) -> { [kind] = count } ; traits(id) -> { paint, windows, inner_doors, remote } (asked only when an
--       incident is due) ; on_new(id, info), on_minded(id, info), on_fixed(id, info)
function Incidents.new(opts)
    local self = setmetatable({}, Incidents)
    self.core, self.rentals = opts.core, opts.rentals
    self.log = opts.log or function() end
    self.notify = opts.notify or function() end
    self.random = opts.random or math.random
    self.distance, self.rules, self.store, self.upkeep = opts.distance, opts.rules, opts.store, opts.upkeep
    self.care, self.equipment, self.traits = opts.care, opts.equipment, opts.traits
    self.on_new, self.on_minded, self.on_fixed = opts.on_new, opts.on_minded, opts.on_fixed
    self.open, self.gen, self.loaded = {}, nil, false
    self.last, self.last_gen = {}, nil          -- [id] = { type = last type, quiet = seconds left }
    self.next_in, self.since, self.fresh = Incidents.MIN_GAP, 0, 0
    return self
end

-- 1;uid;type;state;age;cost;snooze;paying;before;minded[;taken;left;how;sum;text]
-- state: open | unsure (a payment to verify) | booked (a contractor, paid). minded: 1 once the tenant has started to mind.
-- taken: 1 when the player does it himself. left: seconds of the contractor's work (known from the intent on, so that an
-- order is never a longer text than its intent). how: what the payment is for, c(ontractor), s(elf) or n(othing).
-- sum: the amount to verify. text: which wording. The last five are left out when they say nothing: an incident of an older
-- save has none, and reads the same.
function Incidents.encode(i)
    local out = table.concat({ 1, whole(i.uid), i.type, i.state, whole(i.age), whole(i.cost), whole(i.snooze),
        whole(i.paying), whole(i.before), i.minded and 1 or 0 }, ";")
    local taken, left, how, sum, text = i.taken and 1 or 0, whole(i.left), i.how or "n", whole(i.sum), math.max(1, whole(i.text))
    if taken == 0 and left == 0 and how == "n" and sum == 0 and text == 1 then return out end
    return table.concat({ out, taken, left, how, sum, text }, ";")
end

function Incidents.decode(text)
    if type(text) ~= "string" then return nil end
    local f = {}
    for part in string.gmatch(text, "[^;]+") do f[#f + 1] = part end
    if f[1] ~= "1" or #f < 10 or not BY_KEY[f[3]] then return nil end
    if f[4] ~= "open" and f[4] ~= "unsure" and f[4] ~= "booked" then return nil end
    return { uid = whole(f[2]), type = f[3], state = f[4], age = whole(f[5]), cost = math.max(1, whole(f[6])),
        snooze = whole(f[7]), paying = whole(f[8]), before = whole(f[9]), minded = f[10] == "1",
        taken = f[11] == "1", left = whole(f[12]), how = (f[13] == "c" or f[13] == "s") and f[13] or nil, sum = whole(f[14]),
        text = math.max(1, whole(f[15])) }
end

local function idle(self)
    local c = self.core
    return c.ready == true and not c.readonly and c.job == nil and c.state.pending == nil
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

local function name_of(self, id)
    local e = self.core.index and self.core.index[id]
    return e and e.name or id
end

local function rule(self, name, usual)
    local v = self.rules and self.rules:value(name)
    return type(v) == "number" and v or usual
end

local function bill(self, amount)
    if self.rules then return self.rules:bill(amount) end
    return math.max(0, math.floor(amount))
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

-- The materials: never more than what the contractor asks.
local function materials(self, id, i) return bill(self, math.min(i.cost, priced(self, id, type_of(i).diy))) end

-- THE SWITCH --------------------------------------------------------------------------------------------------
function Incidents:enabled()
    if self.rules then return self.rules:on("incidents") end
    return not (self.core.get_global and self.core:get_global("incoff") == "1")
end

-- Switches the whole system on or off. Open incidents stay until repaired; no new one appears while off.
function Incidents:set_enabled(on)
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

local function read_last(self)
    if self.store and not self.store:ready() then return end
    self.last, self.last_gen = {}, self.core.gen
    if not self.store then return end
    for id in pairs(self.core.state.owned) do
        local text = self.store:get(id, Incidents.KEY)
        if text then
            local t = Store.unpack(text)
            self.last[id] = { type = BY_KEY[t.l] and t.l or nil, quiet = type(t.q) == "number" and math.max(0, t.q) or 0 }
        end
    end
end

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

-- The contractor is paid: he takes i.left seconds from now.
local function booked(self, id, i, amount)
    i.state, i.taken, i.paying, i.before, i.sum, i.how, i.snooze = "booked", false, 0, 0, 0, nil, 0
    if i.left <= 0 then i.left = Incidents.DAY end
    spent(self, id, amount)
    write(self, id, i)
    self.log("VCL|INC|ORDERED|" .. id .. "#" .. i.uid .. "|" .. i.type .. "|paid=" .. amount .. "|days=" .. math.ceil(i.left / Incidents.DAY))
end

-- What a payment that is now certain was for.
local function paid_for(self, id, i, amount)
    if i.how == "s" then
        spent(self, id, amount)
        closed(self, id, i, "self")
    else
        booked(self, id, i, amount)
    end
end

-- LOADING -----------------------------------------------------------------------------------------------------
local function days_of(self, sev) return 4 - sev + (self.random() < 0.5 and 0 or 1) end

local function reload(self)
    local c = self.core
    self.open, self.gen, self.loaded, self.fresh, self.last_gen, self.last = {}, c.gen, true, 0, nil, {}
    self.next_in = whole(c.get_global and c:get_global("inct") or nil)
    if self.next_in <= 0 then self.next_in = Incidents.MIN_GAP end
    local n = 0
    for id in pairs(c.state.owned) do
        local i = Incidents.decode(c:get_data(id, Incidents.KEY))
        if i then
            self.open[id] = i
            n = n + 1
            if i.paying > 0 then
                i.cut = Incidents.BANK_WAIT
                -- The version before kept neither the purpose nor the days: less than the quote was the parts, paid on site.
                if i.how == nil then i.how = i.paying < i.cost and "s" or "c" end
            elseif i.state == "open" then
                i.left, i.how, i.sum = 0, nil, 0
                -- The quotes of the version before followed the rent. Nothing is under way: today's price, when it is lower.
                i.cost = math.min(i.cost, math.max(1, priced(self, id, type_of(i).pro)))
            end
            if (i.cut or i.state == "unsure") and i.left <= 0 then i.left = days_of(self, type_of(i).sev) * Incidents.DAY end
            self.fresh = self.fresh + 1
        elseif self.rentals.lease then
            -- On hold for a problem that is over (the game stopped just after the repair) or cannot be read any more.
            local lease = self.rentals:lease(id)
            if lease and lease.paused then
                self.rentals:adjust(id, { paused = false })
                self.log("VCL|INC|RENT_RESUMED|" .. id)
            end
        end
    end
    self.log("VCL|INC|LOAD|open=" .. n .. "|next_in=" .. self.next_in .. "|enabled=" .. tostring(self:enabled()))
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

function Incidents:news() return self.fresh end
function Incidents:seen() self.fresh = 0 end

-- WHAT THE PAGES SHOW -----------------------------------------------------------------------------------------
-- One entry per open incident. cost, pro, parts and diy are what is really asked, by the mode of the player.
function Incidents:list()
    local out = {}
    for id, i in pairs(self.open) do
        if self.core.state.owned[id] then
            local t = type_of(i)
            local lease = self.rentals:status(id)
            local near = self.distance and self.distance(id) or nil
            local pro, diy = bill(self, i.cost), materials(self, id, i)
            local unsure = i.state == "unsure"
            out[#out + 1] = { id = id, uid = i.uid, type = i.type, title = t.title, text = t.texts[i.text] or t.texts[1],
                severity = t.sev, severity_name = Incidents.SEVERITY[t.sev], state = i.state, age = i.age,
                cost = unsure and (i.sum > 0 and i.sum or i.cost) or pro, parts = diy, pro = pro, diy = diy,
                home = name_of(self, id), tenant = lease and lease.tenant or nil, snoozed = i.snooze > 0, minded = i.minded,
                near = near ~= nil and near <= Incidents.NEAR, trade = t.trade, needs = t.needs, room_hint = t.room, worker = t.worker,
                indoor = t.indoor, taken = i.taken == true,
                booked_days = i.state == "booked" and math.max(1, math.ceil(i.left / Incidents.DAY)) or nil }
        end
    end
    table.sort(out, function(a, b) return a.uid < b.uid end)
    return out
end

-- What is wrong in a home: the type and the number of its open incident, or nil.
function Incidents:type_at(id)
    local i = self.open[id]
    if i then return i.type, i.uid end
end

function Incidents:count()
    local n = 0
    for id in pairs(self.open) do
        if self.core.state.owned[id] then n = n + 1 end
    end
    return n
end

-- "Remind me later": no reminder for a while. The incident stays open and the tenant keeps waiting.
function Incidents:snooze(id)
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
function Incidents:accept(id)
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

-- The accepted job of a home: { uid, type, title, trade, needs, anim, seconds, cost, sev, indoor, room_hint } or nil.
function Incidents:job(id)
    local i = self.open[id]
    if not i or not i.taken or i.state ~= "open" or i.paying > 0 or not self.core.state.owned[id] then return nil end
    local t = type_of(i)
    return { uid = i.uid, type = i.type, title = t.title, trade = t.trade, needs = t.needs, anim = t.anim, seconds = t.seconds,
        cost = materials(self, id, i), sev = t.sev, indoor = t.indoor, room_hint = t.room }
end

-- The work is finished. paid: the materials, taken and counted by the caller (vcl_pay). Returns true, or false and a code:
-- not_ready (ask again), none (another incident, or closed already), not_accepted, verify_first, booked.
function Incidents:hands_done(id, uid, paid)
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
function Incidents:repair(id, how)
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
function Incidents:resolve(id, taken)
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

local function there(t, has, traits)
    if not t.needs then return true end
    local v
    if TRAIT[t.needs] then v = traits[TRAIT[t.needs]] else v = has[t.needs] end
    return v == true or type(v) == "number" and v > 0
end

-- The types possible in this home, each with its weight. last: what happened there before.
function Incidents.possible(has, traits, state, care, last)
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

-- To be called every tick, after the rentals (and after the store and the upkeep, when there are).
function Incidents:tick(dt)
    dt = dt or 0
    local c, r = self.core, self.rentals
    if c.ready ~= true or c.readonly then return end
    -- The leases of this save are not read yet: nobody would seem to live anywhere.
    if r.loaded == false or r.gen ~= nil and r.gen ~= c.gen then return end
    if not self.loaded or self.gen ~= c.gen then reload(self) end
    if self.last_gen ~= c.gen then read_last(self) end
    self.since = self.since + dt
    local flush = self.since >= Incidents.SAVE_EVERY
    if flush then self.since = 0 end
    for id, i in pairs(self.open) do                    -- a step may take its own entry away, never add one
        if not c.state.owned[id] then
            self.open[id] = nil                         -- sold: the incident went with the property
        else
            step(self, id, i, dt, flush)
        end
    end
    for id, m in pairs(self.last) do
        if not c.state.owned[id] then
            self.last[id] = nil
        elseif not r:rented(id) then
            self.last[id] = nil                         -- the lease ended: nothing is left of it
            remember(self, id)
        elseif m.quiet > 0 then
            m.quiet = math.max(0, m.quiet - dt)
            if flush or m.quiet == 0 then remember(self, id) end
        end
    end
    -- The next incident: only while the system is on, a home is let, and few are open.
    if self:enabled() then
        local any = false
        for id in pairs(c.state.owned) do
            if r:rented(id) then any = true break end
        end
        if any then self.next_in = self.next_in - dt end
        if self.next_in <= 0 and any and idle(self) then
            local homes = {}
            for id in pairs(c.state.owned) do if r:rented(id) then homes[#homes + 1] = id end end
            self.next_in = gap(self, homes)
            if self:count() < rule(self, "open", Incidents.MAX_OPEN) then raise(self) end
            c:set_global("inct", tostring(self.next_in))
        elseif flush and any and idle(self) then
            c:set_global("inct", tostring(math.max(1, math.floor(self.next_in))))
        end
    end
end

Incidents.SAY = {
    not_ready = "Not possible right now. Try again in a moment.", none = "This problem is already dealt with.",
    verify_first = "A payment for this repair must be checked first.", booked = "A contractor is already on it.",
    off = "Hands-on work is off in the rules.", not_accepted = "Accept the job first.",
    too_far = "You are not at the home. Go there first, or send a contractor.",
    save_failed = "The save could not be written. Nothing was taken.",
    insufficient = "Not enough money on BuckMe. Nothing was taken.",
    bank_busy = "The bank is not answering right now. Nothing was taken.",
}
function Incidents.say(code) return Incidents.SAY[code] or "This is not possible right now." end

Incidents.money = money

return Incidents
