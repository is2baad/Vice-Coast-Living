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

local More = require("vcl_memory").spare("vcl_incidents_more")        -- (seldom asked for: loaded when used)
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

local function priced(...) return More.priced(...) end

-- The materials: never more than what the contractor asks.
local function materials(self, id, i) return bill(self, math.min(i.cost, priced(self, id, type_of(i).diy))) end

-- THE SWITCH --------------------------------------------------------------------------------------------------
function Incidents:enabled()
    if self.rules then return self.rules:on("incidents") end
    return not (self.core.get_global and self.core:get_global("incoff") == "1")
end

local function remember(...) return More.remember(...) end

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

-- The accepted job of a home: { uid, type, title, trade, needs, anim, seconds, cost, sev, indoor, room_hint } or nil.
function Incidents:job(id)
    local i = self.open[id]
    if not i or not i.taken or i.state ~= "open" or i.paying > 0 or not self.core.state.owned[id] then return nil end
    local t = type_of(i)
    return { uid = i.uid, type = i.type, title = t.title, trade = t.trade, needs = t.needs, anim = t.anim, seconds = t.seconds,
        cost = materials(self, id, i), sev = t.sev, indoor = t.indoor, room_hint = t.room }
end

local function raise(...) return More.raise(...) end

local function gap(...) return More.gap(...) end

local function step(...) return More.step(...) end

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
    verify_first = "A payment for this repair must be checked first, in the Inbox.", booked = "A contractor is already on it.",
    off = "Hands-on work is off in the rules.", not_accepted = "Accept the job first.",
    too_far = "You are not at the home. Go there first, or send a contractor.",
    save_failed = "The save could not be written. Nothing was taken. Try again in a moment.",
    insufficient = "Not enough money on BuckMe. Nothing was taken.",
    bank_busy = "The bank is not answering right now. Nothing was taken. Try again in a moment.",
}

Incidents.money = money

-- Seldom asked for: in vcl_incidents_more, loaded when they are asked for.
-- (what the functions below share with this module)
Incidents._own = { whole = whole, type_of = type_of, idle = idle, name_of = name_of, rule = rule, bill = bill, materials = materials,
    days_of = days_of }
require("vcl_memory").parts(Incidents, "vcl_incidents_more", { "encode", "set_enabled", "count", "snooze", "accept", "hands_done", "repair",
    "resolve", "possible", "say" })

return Incidents
