-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL upkeep: the state of a home, in six indicators from 100 (as new) to 0: plumbing, power, furniture, clean, finishes,
-- security ; "general" is their weighted mean. A home wears slowly while somebody lives in it, faster with more people
-- and with a careless tenant, hardly at all when it is empty, and never while the game is not running. Incidents take
-- points away at once (hit) and repairs give them back (restore). Nothing here moves money.
--
-- Cleanliness is different: it does not fall for ever, it goes to the level of the person who lives there, up or down.
--
-- Kept with the home in vcl_home_store, key "cond": six whole numbers in tenths of a point, in the order of KINDS:
-- "932,880,900,700,910,990" (at most 29 characters). A home from an older save has no such text: it starts from the
-- condition written in its lease, and the lease then follows this module (one state, wherever it is shown).
-- Logic only, no game call. Common subset of Luau and Lua 5.1.

local Upkeep = {}
Upkeep.__index = Upkeep

Upkeep.KEY = "cond"
Upkeep.KINDS = { "plumbing", "power", "furniture", "clean", "finishes", "security" }
Upkeep.WEIGHTS = { plumbing = 0.2, power = 0.15, furniture = 0.15, clean = 0.15, finishes = 0.2, security = 0.15 }
-- Points lost in a month of lease by one person of average care, in the standard mode.
Upkeep.RATES = { plumbing = 1.1, power = 0.8, furniture = 1.5, clean = 3, finishes = 1.3, security = 0.6 }
Upkeep.MONTH = 1200         -- seconds of play, as vcl_rentals.PERIOD
Upkeep.STEP = 10            -- seconds of play between two looks: nothing is done at each tick
Upkeep.EMPTY = 0.1          -- share of the wear of a home nobody lives in
Upkeep.MORE = 0.15          -- more wear for each person after the first
Upkeep.CARE = 50            -- care of a tenant nobody knows anything about
Upkeep.TELL = 0.3           -- points of the general state: a smaller change waits before it is written

local INDEX = {}
for i, k in ipairs(Upkeep.KINDS) do INDEX[k] = i end

-- opts: core ; store (vcl_home_store) ; rentals ; rules ; log(text)
--   tenants_care(id) -> 0..100 (how the tenant treats the home) or nil ; household(id) -> people living there or nil
function Upkeep.new(opts)
    local self = setmetatable({}, Upkeep)
    self.core, self.store, self.rentals, self.rules = opts.core, opts.store, opts.rentals, opts.rules
    self.care, self.household = opts.tenants_care, opts.household
    self.log = opts.log or function() end
    self.homes, self.gen, self.wait = {}, nil, 0
    return self
end

local function bound(v, lo, hi) return math.max(lo, math.min(hi, v)) end

function Upkeep.encode(h)
    local t = {}
    for i, k in ipairs(Upkeep.KINDS) do t[i] = string.format("%d", math.floor(bound(h[k], 0, 100) * 10 + 0.5)) end
    return table.concat(t, ",")
end

function Upkeep.decode(text)
    if type(text) ~= "string" or not text:match("^%d+,%d+,%d+,%d+,%d+,%d+$") then return nil end
    local h, i = {}, 0
    for n in text:gmatch("%d+") do
        i = i + 1
        h[Upkeep.KINDS[i]] = bound(tonumber(n) / 10, 0, 100)
    end
    return h
end

local function all(v)
    local h = {}
    for _, k in ipairs(Upkeep.KINDS) do h[k] = v end
    return h
end

local function mean(h)
    local n = 0
    for k, w in pairs(Upkeep.WEIGHTS) do n = n + h[k] * w end
    return n
end

local function points(h) return math.floor(mean(h) + 0.5) end

-- The leases of THIS save are read: an older save gives its condition there.
local function leases_known(self)
    local r = self.rentals
    return r == nil or (r.loaded ~= false and (r.gen == nil or r.gen == self.core.gen))
end

local function ready(self) return self.gen ~= nil and self.gen == self.core.gen and self.store:ready() end

-- Written with the next write of the store.
local function keep(self, id, h)
    local text = Upkeep.encode(h)
    if h.text == text then return end
    if self.store:set(id, Upkeep.KEY, text) then h.text = text end
end

-- The lease shows the same figure as this module.
local function tell_lease(self, id, h)
    local r = self.rentals
    if not (r and r.adjust and r:rented(id)) then return end
    local s = r:status(id)
    local more = s and type(s.condition) == "number" and points(h) - s.condition or 0
    if more ~= 0 then r:adjust(id, { cond = more }) end
end

local function load(self)
    self.homes, self.gen, self.wait = {}, self.core.gen, 0
    local n, old = 0, 0
    for id in pairs(self.core.state.owned) do
        local text = self.store:get(id, Upkeep.KEY)
        local h = Upkeep.decode(text)
        if h then
            h.text = text
        else
            local lease = self.rentals and self.rentals:status(id) or nil
            h = all(lease and type(lease.condition) == "number" and bound(lease.condition, 0, 100) or 100)
            old = old + 1
        end
        self.homes[id] = h
        keep(self, id, h)
        n = n + 1
    end
    self.log("VCL|UPKEEP|LOAD|homes=" .. n .. "|first=" .. old)
end

local function wear(self, id, h, dt)
    local speed = self.rules and self.rules:value("wear") or 1
    if speed <= 0 then return end
    speed = speed * dt / Upkeep.MONTH
    if not (self.rentals and self.rentals:rented(id)) then
        speed = speed * Upkeep.EMPTY
        for k, r in pairs(Upkeep.RATES) do if k ~= "clean" then h[k] = math.max(0, h[k] - r * speed) end end
        return
    end
    local care = bound(self.care and tonumber(self.care(id)) or Upkeep.CARE, 0, 100)
    local people = bound(self.household and tonumber(self.household(id)) or 1, 1, 8)
    local crowd = 1 + Upkeep.MORE * (people - 1)
    for k, r in pairs(Upkeep.RATES) do
        if k == "clean" then
            local level = 45 + care / 2
            if h.clean > level then h.clean = math.max(level, h.clean - r * speed * crowd)
            else h.clean = math.min(level, h.clean + r * speed) end
        else
            h[k] = math.max(0, h[k] - r * speed * crowd * (1.6 - care / 100))
        end
    end
end

-- To be called every tick, after the store and the rentals.
function Upkeep:tick(dt)
    local c = self.core
    if c.ready ~= true or c.readonly or not self.store:ready() then return end
    if self.gen ~= c.gen then
        if not leases_known(self) then return end
        load(self)
    end
    self.wait = self.wait + math.max(0, dt or 0)
    if self.wait < Upkeep.STEP then return end
    local gone = self.wait
    self.wait = 0
    for id in pairs(self.homes) do
        if not c.state.owned[id] then self.homes[id] = nil end          -- sold: its data go with it
    end
    for id in pairs(c.state.owned) do
        local h = self.homes[id]
        if not h then                                                   -- bought since: as new, whatever was there before
            h = all(100)
            self.homes[id] = h
            keep(self, id, h)
        else
            wear(self, id, h, gone)
            if math.abs(mean(h) - (h.last or -1)) >= Upkeep.TELL then
                h.last = mean(h)
                keep(self, id, h)
            end
            tell_lease(self, id, h)
        end
    end
end

-- { plumbing, power, furniture, clean, finishes, security, general }, whole numbers 0..100 ; nil: not a home of the player,
-- or not read yet.
function Upkeep:state(id)
    local h = ready(self) and self.core.state.owned[id] and self.homes[id] or nil
    if not h then return nil end
    local out = { general = points(h) }
    for _, k in ipairs(Upkeep.KINDS) do out[k] = math.floor(h[k] + 0.5) end
    return out
end

function Upkeep:general(id)
    local h = ready(self) and self.core.state.owned[id] and self.homes[id] or nil
    return h and points(h) or nil
end

local function change(self, id, indicator, n)
    local h = ready(self) and self.core.state.owned[id] and self.homes[id] or nil
    if not h then return false, "not_ready" end
    if indicator ~= "all" and not INDEX[indicator] or type(n) ~= "number" or n ~= n then return false, "unknown" end
    for _, k in ipairs(Upkeep.KINDS) do
        if indicator == "all" or indicator == k then h[k] = bound(h[k] + n, 0, 100) end
    end
    keep(self, id, h)
    tell_lease(self, id, h)
    self.log("VCL|UPKEEP|" .. id .. "|" .. indicator .. "|" .. (n < 0 and "" or "+") .. math.floor(n + 0.5) .. "|general=" .. points(h))
    return true
end

-- Damage and repairs. indicator: one of KINDS, or "all". n: points, positive. Both return true, or false and a code.
function Upkeep:hit(id, indicator, n) return change(self, id, indicator, -math.abs(tonumber(n) or 0)) end
function Upkeep:restore(id, indicator, n) return change(self, id, indicator, math.abs(tonumber(n) or 0)) end

return Upkeep
