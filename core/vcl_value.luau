-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL value: what renovations add to a home, and what neglect takes from it.
--
-- WHAT THE PLAYER SPENDS on works is kept per part of the home ("imp", in vcl_home_store): walls, floor, ceiling, light,
-- windows, partitions, doors, furniture, room. A part counts ONCE, for the dearest work done on it: painting the same
-- walls again and again adds nothing. A repair is never written here: it only puts the home back in its former state.
--
-- WHAT IT BRINGS: a share of that money, smaller and smaller (TIERS), never more than MOST of the price paid. So:
--   resale = what Core gives back, less what a bad state costs, plus SOLD of the credit
--   rent the market would take = the usual rate on the price paid plus the credit, less a bad state
-- The credit is always less than the money spent: buying, renovating and selling again never makes money by itself.
-- Works done in the Creative mode are free: they bring nothing.
-- Logic only, no game call. Common subset of Luau and Lua 5.1.

local Rentals = require("vcl_rentals")

local Value = {}
Value.__index = Value

Value.KEY = "imp"
Value.PARTS = { "walls", "floor", "ceiling", "light", "windows", "partitions", "doors", "furniture", "room" }
-- Of the money spent: the first 10 % of the price paid brings 60 % of itself, the next 15 % 40 %, the next 25 % 20 %.
Value.TIERS = { { 0.10, 0.60 }, { 0.15, 0.40 }, { 0.25, 0.20 } }
Value.SOLD = 0.8            -- share of the credit found again in a sale (as Core.RESALE for the price)
Value.NEGLECT = 0.20        -- off the resale of a home in the worst state
Value.NEGLECT_RENT = 0.25   -- off its market rent
Value.FAIR = 85             -- a state above this costs nothing
Value.RENT = 3              -- the credit counts this much in the rent: works are first of all made to let better. With what
                            -- a sale gives back, the first ones are earned again in some 30 rents, the last ones in 90

local PART = {}
for _, p in ipairs(Value.PARTS) do PART[p] = true end

-- opts: core ; store (vcl_home_store) ; state(id) -> 0..100, the general state of a home, or nil ; log(text) ;
--   more(id, rent) -> what the parking place let with this home adds to its rent (optional, vcl_let_places)
function Value.new(opts)
    local self = setmetatable({}, Value)
    self.core, self.store, self.state, self.log = opts.core, opts.store, opts.state, opts.log or function() end
    self.more = opts.more
    return self
end

function Value.credit(paid, spent)
    local left, out = spent, 0
    for _, t in ipairs(Value.TIERS) do
        local here = math.min(left, paid * t[1])
        out, left = out + here * t[2], left - here
        if left <= 0 then break end
    end
    return math.floor(out)
end

-- { spent = all that was paid, counted = what counts, parts = { [part] = amount }, order = the last job counted }
function Value:works(id)
    local out = { spent = 0, counted = 0, parts = {} }
    for k, v in pairs(require("vcl_home_store").unpack(self.store:get(id, Value.KEY))) do
        if k == "spent" and type(v) == "number" then out.spent = math.max(0, v)
        elseif k == "order" and type(v) == "number" then out.order = v
        elseif PART[k] and type(v) == "number" and v > 0 then
            out.parts[k] = v
            out.counted = out.counted + v
        end
    end
    return out
end

-- Works that were really paid. parts: { walls = 1200, floor = 800 }. Returns what the credit gained. order: the number of
-- the builders' job, when there is one: told a second time (the game had stopped before the job was put away), it counts
-- once. In memory: the caller writes the store, with whatever else goes with it.
function Value:add(id, parts, order)
    local p = self.core.state.owned[id]
    if not p then return 0 end
    local w = self:works(id)
    local before = Value.credit(p.paid, w.counted)
    if order and w.order == order then return 0 end
    local t = { spent = w.spent, order = order or w.order }
    for k, v in pairs(w.parts) do t[k] = v end
    for k, v in pairs(parts) do
        if PART[k] and type(v) == "number" and v >= 1 then
            v = math.floor(v)
            t.spent = t.spent + v
            t[k] = math.max(t[k] or 0, v)
        end
    end
    self.store:set(id, Value.KEY, require("vcl_home_store").pack(t))
    local gain = Value.credit(p.paid, self:works(id).counted) - before
    self.log("VCL|VALUE|" .. id .. "|spent=" .. t.spent .. "|credit+" .. gain)
    return gain
end

local function worn(self, id, most)
    local s = self.state and self.state(id) or nil
    if type(s) ~= "number" or s >= Value.FAIR then return 0 end
    return most * (Value.FAIR - math.max(0, s)) / Value.FAIR
end

-- What the works would add for `more` dollars on these parts, before they are ordered.
function Value:would_add(id, parts)
    local p = self.core.state.owned[id]
    if not p then return 0, 0 end
    local w = self:works(id)
    local after = w.counted
    for k, v in pairs(parts) do if PART[k] then after = after + math.max(0, v - (w.parts[k] or 0)) end end
    local gain = Value.credit(p.paid, after) - Value.credit(p.paid, w.counted)
    return gain, math.floor(gain * Value.RENT * Rentals.RATE)
end

-- For Core (Core.valuer): the resale of a home, `usual` being what Core would give back. Core bounds it as well.
function Value:resale(id, usual, paid)
    local credit = Value.credit(paid, self:works(id).counted)
    return math.max(1, math.floor(usual * (1 - worn(self, id, Value.NEGLECT)) + credit * Value.SOLD))
end

-- The rent the market would take for one period: a new lease asks for it, a negotiation is judged by it.
-- bare: without the parking place that is let with the home.
function Value:rent(id, bare)
    local p = self.core.state.owned[id]
    if not p then return nil end
    local credit = Value.credit(p.paid, self:works(id).counted)
    local rent = math.max(1, math.floor((p.paid + credit * Value.RENT) * Rentals.RATE * (1 - worn(self, id, Value.NEGLECT_RENT))))
    return rent + (not bare and self.more and self.more(id, rent) or 0)
end

-- For the pages: periods of rent before a work is paid back by the rent it adds (nil: never).
function Value.payback(cost, more_rent)
    if not cost or not more_rent or more_rent <= 0 then return nil end
    return math.ceil(cost / more_rent)
end

return Value
