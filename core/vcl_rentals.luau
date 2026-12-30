-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL rentals: the owner puts a home up for rent, a tenant moves in, the rent is paid to the bank at regular
-- intervals. While a home is let the owner is kept out of it (Core hold "rented"): no entry, no furnishing, no sale.
--
-- Time is play time: the script has no clock, so a lease only advances while the game runs.
-- The lease of a home is one short text kept with the property in the save game (Core data key "rent"); it goes away
-- with the property.
--
-- MONEY SAFETY. The bank call (VISE _BANK_CREDIT) cannot be undone and cannot be asked "did it happen?". So every
-- instalment goes through a small journal kept in the lease:
--   1. the amount is moved from "owed" to "paying", with the bank balance read just before, and SAVED;
--   2. the bank is asked;
--   3. the answer is written: paid (earned), still owed (bank full or busy), and "paying" goes back to 0.
-- A game that stops between 1 and 3 leaves "paying" in the save. At the next load that amount is NEVER paid again
-- by itself: if the balance shows exactly the amount on top of the balance noted in step 1, it is recorded as
-- received; otherwise it becomes "to verify" and the player says whether BuckMe shows it. Nothing is lost silently
-- and nothing is paid twice without the player saying so.
-- What cannot be guaranteed with this bank: knowing by ourselves whether an interrupted credit was booked.
--
-- A RENT THAT COMES LATE (Rentals:delay) falls due like any other: it is in "owed", and "held" says how much of "owed"
-- must not be asked of the bank before "hold" seconds. A version that does not know "held" pays it at once: it can be
-- early, never lost, never doubled.
--
-- Logic only, no game call. Common subset of Luau and Lua 5.1. Tested outside the game.

local More = require("vcl_memory").spare("vcl_rentals_more")        -- (seldom asked for: loaded when used)
local Rentals = {}
Rentals.__index = Rentals

Rentals.KEY = "rent"
Rentals.TOTALS = "fin"      -- Core global: "1;income;expenses" over the whole game, kept after a sale
Rentals.RATE = 0.01         -- rent of one period, as a share of the price paid for the home
Rentals.PERIOD = 1200       -- seconds of play between two rents
Rentals.FIND_MIN = 60       -- a tenant is found after 60 to 180 seconds of play
Rentals.FIND_MAX = 180
Rentals.CHOOSE = 300        -- how long the people who came wait for the owner to choose; then one of them moves in
Rentals.SAVE_EVERY = 120    -- the time left is written this often, so a reload loses two minutes at most
Rentals.RETRY = 20          -- seconds before the bank is asked again after it was busy or full
Rentals.WEAR = 1            -- points of condition a home loses at each rent
Rentals.LEAVE_AT = 15       -- a tenant whose satisfaction falls to this leaves

-- Invented names.
Rentals.TENANTS = { "Marisol Vega", "Dwayne Pruitt", "Ines Calloway", "Tobias Renner", "Priya Nandakumar",
    "Luther Okafor", "Camille Duvernay", "Hank Brzezinski", "Noemi Castellanos", "Reggie Santoro",
    "Odalys Ferrer", "Wendell Achterberg" }

-- opts: core ; log(text) ; notify(text) ; random() -> 0..1 ; inside(id) -> true while the player is in that home
-- Optional, for the module that knows the tenants and the value of a home:
--   name_of(id, index) -> the tenant's name ; quote(id) -> the rent a new lease asks for
--   on_let(id, index), on_stop(id, why), on_paid(id, amount, seq): told once it is done. why: "owner", "sold", or the
--   reason given to Rentals:stop. on_stop only speaks of a home that was let, not of a listing.
--   may_offer(id) -> false and a code when nobody would rent it as it is
--   may_leave(id) -> false while an unhappy tenant has something to settle first
--   visitors(id, rent) -> how many people came for this home ; nil or 0: nobody to choose from, a tenant simply moves in
--   chosen(id) -> { seed, rent }: which of them moves in when the owner did not choose. on_let is given the seed.
-- An error in one of them never stops a payment.
function Rentals.new(opts)
    local self = setmetatable({}, Rentals)
    self.core = opts.core
    self.log = opts.log or function() end
    self.notify = opts.notify or function() end
    self.random = opts.random or math.random
    self.inside = opts.inside
    self.name_of, self.quote_of, self.may_leave, self.may_offer = opts.name_of, opts.quote, opts.may_leave, opts.may_offer
    self.on_let, self.on_stop, self.on_paid = opts.on_let, opts.on_stop, opts.on_paid
    self.visitors, self.chosen = opts.visitors, opts.chosen
    self.homes, self.gen, self.loaded = {}, nil, false
    self.fresh, self.since, self.wait, self.full = 0, 0, 0, false
    return self
end

local function whole(v) return math.max(0, math.floor(tonumber(v) or 0)) end
local function pct(v, default)
    local n = tonumber(v)
    if not n then return default end
    return math.max(0, math.min(100, math.floor(n)))
end

-- Lease text, version 2 (version 1, seven fields, is still read):
-- 2;state;tenant;rent;left;earned;owed;seq;paying;before;unsure;age;count;sat;cond;paused[;defer;held;hold]
-- The last three are only written while a rent is late (see Rentals:delay); older versions of the module skip them.
-- While seeking, seq = 1 says that people came and wait for an answer: an older version lets one of them in.
function Rentals.encode(h)
    local text = table.concat({ 2, h.state, h.tenant, whole(h.rent), whole(h.left), whole(h.earned), whole(h.owed),
        whole(h.seq), whole(h.paying), whole(h.before), whole(h.unsure), whole(h.age), whole(h.count),
        pct(h.sat, 80), pct(h.cond, 100), h.paused and 1 or 0 }, ";")
    if whole(h.defer) > 0 or whole(h.held) > 0 then
        text = text .. ";" .. whole(h.defer) .. ";" .. whole(h.held) .. ";" .. whole(h.hold)
    end
    return text
end

function Rentals.decode(text)
    if type(text) ~= "string" then return nil end
    local f = {}
    for part in string.gmatch(text, "[^;]+") do f[#f + 1] = part end
    if (f[1] ~= "1" and f[1] ~= "2") or (f[2] ~= "seeking" and f[2] ~= "let") or #f < 7 then return nil end
    local tenant = whole(f[3])
    if f[2] == "let" and (tenant < 1 or tenant > #Rentals.TENANTS) then tenant = 1 end
    local h = { state = f[2], tenant = tenant, rent = math.max(1, whole(f[4])), left = whole(f[5]),
        earned = whole(f[6]), owed = whole(f[7]), seq = 0, paying = 0, before = 0, unsure = 0, age = 0, count = 0,
        sat = 80, cond = 100, paused = false, defer = 0, held = 0, hold = 0 }
    if f[1] == "2" then
        h.seq, h.paying, h.before, h.unsure = whole(f[8]), whole(f[9]), whole(f[10]), whole(f[11])
        h.age, h.count, h.sat, h.cond = whole(f[12]), whole(f[13]), pct(f[14], 80), pct(f[15], 100)
        h.paused = f[16] == "1"
        h.defer, h.held, h.hold = whole(f[17]), math.min(h.owed, whole(f[18])), whole(f[19])
    end
    return h
end

local function name_of(self, id)
    local e = self.core.index and self.core.index[id]
    return e and e.name or id
end

-- Tells another module; what goes wrong there stays there.
local function tell(self, fn, ...)
    if not fn then return nil end
    local ok, v = pcall(fn, ...)
    if ok then return v end
    self.log("VCL|RENT|ERROR|" .. tostring(v))
    return nil
end

local function tenant_of(self, id, h)
    local name = tell(self, self.name_of, id, h.tenant)
    return type(name) == "string" and name ~= "" and name or Rentals.TENANTS[h.tenant]
end

local function money(n)
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1 "):reverse()
    if out:sub(1, 1) == " " then out = out:sub(2) end
    return out .. " $"
end

local function idle(self)
    local c = self.core
    return c.ready == true and not c.readonly and c.job == nil and c.state.pending == nil
end

-- first: a home just put up for rent; it may not take the room Core keeps for the payments.
local function write(self, id, h, first)
    local ok, done = pcall(self.core.set_data, self.core, id, Rentals.KEY, h and Rentals.encode(h) or nil, not first)
    -- Core answers true as soon as the value is in memory: "on disk" also needs the save to have gone through.
    if ok and done == true and self.core.dirty ~= true then
        if h then h.dirty = false end
        return true
    end
    if h then h.dirty = true end
    return false
end

local function hold(self, id, on)
    if self.core.set_hold then self.core:set_hold(id, on and "rented" or nil) end
end

-- Income and expenses of the whole game (they outlive a lease and a sale).
function Rentals:totals()
    local text = self.core.get_global and self.core:get_global(Rentals.TOTALS) or nil
    local f = {}
    for part in string.gmatch(type(text) == "string" and text or "", "[^;]+") do f[#f + 1] = part end
    if f[1] ~= "1" then return { income = 0, expenses = 0 } end
    return { income = whole(f[2]), expenses = whole(f[3]) }
end

-- An instalment is recorded as received.
local function received(self, id, h, amount)
    h.earned = h.earned + amount
    h.count = h.count + 1
    h.seq = h.seq + 1
    h.cond = math.max(0, h.cond - Rentals.WEAR)
    self.fresh = self.fresh + 1
    self:count_money(amount, 0)
    if self.core.note then self.core:note("T", id, amount) end
    tell(self, self.on_paid, id, amount, h.seq)
end

-- Reads the leases again from the save game (at start and after each load of a game).
local function reload(self)
    local c = self.core
    for id in pairs(self.homes) do hold(self, id, false) end
    self.homes, self.gen, self.loaded, self.fresh, self.full = {}, c.gen, true, 0, false
    local n, unsure = 0, 0
    local balance = c.bank and c.bank.balance and c.bank.balance() or -1
    for id in pairs(c.state.owned) do
        local h = Rentals.decode(c:get_data(id, Rentals.KEY))
        if h then
            self.homes[id] = h
            n = n + 1
            hold(self, id, h.state == "let")
            if h.paying > 0 then
                -- A payment was interrupted. It is never asked again here.
                local amount = h.paying
                h.paying = 0
                if balance >= 0 and h.before > 0 and balance == h.before + amount then
                    received(self, id, h, amount)       -- the balance shows it: recorded, no money moves
                    self.log("VCL|RENT|RECOVERED|" .. id .. "#" .. h.seq .. "|" .. amount .. "|seen on the balance")
                else
                    h.unsure = h.unsure + amount
                    self.log("VCL|RENT|TO_VERIFY|" .. id .. "#" .. (h.seq + 1) .. "|" .. amount)
                end
                h.before = 0
                h.dirty = true
            end
            if h.unsure > 0 then unsure = unsure + 1 end
        end
    end
    if unsure > 0 then self.fresh = self.fresh + unsure end
    self.log("VCL|RENT|LOAD|leases=" .. n .. "|to_verify=" .. unsure)
end

-- The rent of one period for a home the player owns (nil when it is not theirs).
function Rentals:quote(id)
    local p = self.core.state.owned[id]
    if not p then return nil end
    local asked = tell(self, self.quote_of, id)
    if type(asked) == "number" and asked >= 1 and asked < 2 ^ 52 then return math.floor(asked) end
    return math.max(1, math.floor((tonumber(p.paid) or 0) * Rentals.RATE))
end

function Rentals:status(id)
    local h = self.homes[id]
    if not h or not self.core.state.owned[id] then return nil end
    return { state = h.state, tenant = h.state == "let" and tenant_of(self, id, h) or nil, rent = h.rent,
        left = h.left, earned = h.earned, owed = h.owed, period = Rentals.PERIOD, unsure = h.unsure,
        age = h.age, count = h.count, satisfaction = h.sat, condition = h.cond, paused = h.paused == true,
        choosing = h.state == "seeking" and h.seq == 1,
        instalment = h.seq + 1, held = h.held, held_for = h.held > 0 and h.hold or 0 }
end

-- The lease of a home that is let, as a copy, or nil: for the modules that follow a tenant from day to day.
function Rentals:lease(id)
    local h = self.homes[id]
    if not h or h.state ~= "let" or not self.core.state.owned[id] then return nil end
    return { index = h.tenant, rent = h.rent, left = h.left, age = h.age, count = h.count, seq = h.seq, earned = h.earned,
        owed = h.owed, unsure = h.unsure, satisfaction = h.sat, condition = h.cond, paused = h.paused == true,
        held = h.held, held_for = h.held > 0 and h.hold or 0, defer = h.defer }
end

function Rentals:rented(id)
    local h = self.homes[id]
    return h ~= nil and h.state == "let"
end

function Rentals:summary()
    local out = { let = 0, seeking = 0, earned = 0, owed = 0, per_period = 0, unsure = 0, next_due = nil, next_id = nil }
    for id, h in pairs(self.homes) do
        if self.core.state.owned[id] then
            out[h.state] = out[h.state] + 1
            out.earned, out.owed, out.unsure = out.earned + h.earned, out.owed + h.owed, out.unsure + h.unsure
            if h.state == "let" and not h.paused then
                out.per_period = out.per_period + h.rent
                if out.next_due == nil or h.left < out.next_due then out.next_due, out.next_id = h.left, id end
            end
        end
    end
    return out
end

-- Things that happened since the player last looked (the red dot on the phone tile).
function Rentals:news() return self.fresh end
function Rentals:seen() self.fresh = 0 end

-- Puts a home up for rent. Returns true, or false and a code: not_ready, not_owned, already, save_failed,
-- or the one of may_offer.
function Rentals:offer(id)
    if not idle(self) or not self.loaded then return false, "not_ready" end
    if not self.core.state.owned[id] then return false, "not_owned" end
    if self.homes[id] then return false, "already" end
    if self.may_offer then
        local ok, may, code = pcall(self.may_offer, id)
        if ok and may == false then return false, code or "not_ready" end
    end
    local find = Rentals.FIND_MIN + (Rentals.FIND_MAX - Rentals.FIND_MIN) * math.min(1, math.max(0, self.random()))
    local h = Rentals.decode("1;seeking;0;" .. self:quote(id) .. ";" .. math.floor(find) .. ";0;0")
    if not write(self, id, h, true) then
        write(self, id, nil)                    -- not in Core's memory either: it would reach the disk later
        return false, "save_failed"
    end
    self.homes[id] = h
    self.log("VCL|RENT|OFFER|" .. id .. "|rent=" .. h.rent .. "|tenant_in=" .. h.left)
    return true
end

-- Somebody moves in. person: { seed, rent } or nil ; quiet: the player has just chosen. Returns true once it is saved.
local function move_in(self, id, h, person, quiet)
    local pick = 1 + math.floor(math.min(0.999999, math.max(0, self.random())) * #Rentals.TENANTS)
    local rent, left, seq = h.rent, h.left, h.seq
    h.state, h.tenant, h.left, h.age, h.seq = "let", pick, Rentals.PERIOD, 0, 0
    if person and type(person.rent) == "number" and person.rent >= 1 then h.rent = math.floor(person.rent) end
    if not write(self, id, h) then
        h.state, h.tenant, h.rent, h.left, h.seq = "seeking", 0, rent, math.max(0, left), seq
        return false                            -- the next tick writes it back over what Core kept in memory
    end
    hold(self, id, true)
    self.fresh = self.fresh + 1
    tell(self, self.on_let, id, pick, person and person.seed or nil)
    if not quiet then
        self.notify(tenant_of(self, id, h) .. " moved into " .. name_of(self, id) .. ". Rent: " .. money(h.rent)
            .. " every " .. math.floor(Rentals.PERIOD / 60) .. " min of play.")
    end
    self.log("VCL|RENT|LET|" .. id .. "|tenant=" .. pick .. "|rent=" .. h.rent)
    return true
end

-- The owner chooses one of the people who came: { seed, rent }. Returns true, or false and a code: not_ready, none (nobody
-- waits for an answer there), inside (he stands in the home), save_failed.
function Rentals:accept(id, person)
    if not idle(self) or not self.loaded or self.gen ~= self.core.gen then return false, "not_ready" end
    local h = self.homes[id]
    if not h or h.state ~= "seeking" or h.seq ~= 1 or not self.core.state.owned[id] then return false, "none" end
    if self.inside and self.inside(id) == true then return false, "inside" end
    if not move_in(self, id, h, person, true) then return false, "save_failed" end
    return true
end

local function pay(...) return More.pay(...) end

-- Used by other modules (incidents): changes the tenant's satisfaction or the home's condition, pauses the rent.
-- change: { sat = +/-n, cond = +/-n, paused = true/false }. Written with the lease at the next tick.
function Rentals:adjust(id, change)
    local h = self.homes[id]
    if not h or h.state ~= "let" then return false end
    if change.sat then h.sat = pct(h.sat + change.sat, 80) end
    if change.cond then h.cond = pct(h.cond + change.cond, 100) end
    if change.paused ~= nil then h.paused = change.paused == true end
    h.dirty = true
    return true
end

function Rentals:tick(dt)
    dt = dt or 0
    local c = self.core
    if c.ready ~= true or c.readonly then return end
    if not self.loaded or self.gen ~= c.gen then reload(self) end
    if self.late then self:count_money(0, 0, true) end
    if self.wait > 0 then self.wait = self.wait - dt end
    self.since = self.since + dt
    local flush = self.since >= Rentals.SAVE_EVERY
    if flush then self.since = 0 end
    for id, h in pairs(self.homes) do
        if not c.state.owned[id] then
            self.homes[id] = nil            -- sold or recovered: the lease went with the property
            hold(self, id, false)
            if h.state == "let" then tell(self, self.on_stop, id, "sold") end
        elseif h.state == "seeking" then
            h.left = h.left - dt
            if h.left <= 0 and idle(self) then
                h.ask = (h.ask or 0) - dt           -- refused (the save is full, or not written): not at every frame
                local ask = h.seq == 0 and h.ask <= 0
                if ask then h.ask = 5 end
                local came = ask and tell(self, self.visitors, id, h.rent) or 0
                if type(came) == "number" and came >= 1 then
                    h.seq, h.left, h.dirty, h.ask = 1, Rentals.CHOOSE, true, nil
                    self.fresh = self.fresh + 1
                    self.notify(came == 1 and "Somebody would like to rent " .. name_of(self, id) .. ". Have a look under Tenants."
                        or came .. " people would like to rent " .. name_of(self, id) .. ". Choose under Tenants.")
                    self.log("VCL|RENT|VISITORS|" .. id .. "|" .. came)
                elseif not (self.inside and self.inside(id) == true) then
                    move_in(self, id, h, h.seq == 1 and tell(self, self.chosen, id) or nil)
                end
            end
            if (flush or h.dirty) and self.homes[id] and idle(self) then write(self, id, h) end
        else
            h.age = h.age + dt
            if not h.paused then h.left = h.left - dt end
            if h.held > 0 then
                h.hold = h.hold - dt
                if h.hold <= 0 then h.held, h.hold, h.dirty = 0, 0, true end        -- payable from now on
            end
            if h.left <= 0 then
                h.owed = h.owed + h.rent
                if h.defer > 0 then h.held, h.hold, h.defer = h.rent, h.defer, 0 end
                h.left = h.left + Rentals.PERIOD
                if h.left <= 0 then h.left = Rentals.PERIOD end      -- one rent per tick at most, no catching up
                h.dirty = true
                self.log("VCL|RENT|DUE|" .. id .. "#" .. (h.seq + 1) .. "|" .. h.rent .. "|waiting=" .. h.owed)
            end
            if h.owed > h.held and h.unsure == 0 and self.wait <= 0 and idle(self) then pay(self, id, h) end
            if h.sat <= Rentals.LEAVE_AT and h.owed == 0 and h.unsure == 0 and idle(self)
                and tell(self, self.may_leave, id) ~= false then
                local who = tenant_of(self, id, h)
                if self:stop(id, "unhappy tenant") then
                    self.fresh = self.fresh + 1
                    self.notify(who .. " has left " .. name_of(self, id) .. ": too many problems were left unsolved.")
                end
            elseif (flush or h.dirty) and self.homes[id] and idle(self) then
                write(self, id, h)
            end
        end
    end
end

-- Seldom asked for: in vcl_rentals_more, loaded when they are asked for.
-- (what the functions below share with this module)
Rentals._own = { whole = whole, name_of = name_of, tell = tell, money = money, idle = idle, write = write, hold = hold, received = received }
require("vcl_memory").parts(Rentals, "vcl_rentals_more", { "count_money", "look_again", "resolve", "stop", "set_rent", "delay" })

return Rentals
