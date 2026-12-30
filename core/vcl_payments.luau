-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Homes dearer than what BuckMe can hold: bought by payments, and sold with the rest of the money kept for the player.
--
-- BuckMe stops at 2,000,000 $ (measured in the game): the price of such a home can neither be taken nor given in one go.
--   Buying   each payment is a bill of vcl_pay with a ticket. The save says how much of the home is paid (Core global "part.<home>"):
--              "1900000"            paid so far
--              "1900000;7;500000"   and a payment of 500,000 under way, ticket 7: written BEFORE the bill. After a cut the ticket says
--                                   whether it was taken (Pay:was_taken).
--            The home is his in the same writing as the end of the last payment. Given up: what was paid waits for him (Pay:wait_more).
--   Selling  what BuckMe has no room for waits for him too: the home leaves and the money is noted in ONE writing, then Pay:give pays it.
-- A home BuckMe can hold the price of is bought as it always was: nothing here is asked.
-- Real money and trial money never meet: both the save and the bank come from Core, which has one or the other.
-- Logic only ; the pages are in vcl_payments_pages, read when they are opened. Common subset of Luau and Lua 5.1.

local Parts = {}
Parts.__index = Parts

Parts.MOST = 2000000                        -- what BuckMe holds at the end of the story
Parts.STEPS = { 250000, 500000, 1000000 }   -- and "everything left"
Parts.AT_ONCE = 3                           -- homes being paid for at the same time (the save is small)
Parts.KEY = "part."
Parts.TRIES = 200                           -- ticks to wait for a bank that does not answer

-- o: core ; pay (vcl_pay) ; log(text)
function Parts.new(o)
    local self = setmetatable({ core = o.core, pay = o.pay, log = o.log or function() end }, Parts)
    local core = self.core
    core.payments = self
    core.by_parts = function(id, price) return self:by_parts(id, price) end
    core.paying = function(id) return self:paid(id) ~= nil end
    core.keep = function(id, price, got) return self:keep(id, price, got) end
    o.pay:owner(o.pay.PART, function() self:settle() end)
    return self
end

-- What the save says of a home: paid so far, and the ticket and the amount of a payment under way ; or nil.
function Parts:paid(id)
    local text = self.core:get_global(Parts.KEY .. id)
    if not text then return nil end
    local paid, ticket, amount = string.match(text, "^(%d+);?(%d*);?(%d*)")
    return tonumber(paid) or 0, tonumber(ticket), tonumber(amount)
end
function Parts:_write(id, paid) return self.core:set_global(Parts.KEY .. id, paid and paid > 0 and string.format("%d", paid) or nil) end

-- The homes being paid for: { id, ... }
function Parts:list()
    local out = {}
    for key in pairs(self.core.state.global or {}) do
        if string.sub(key, 1, #Parts.KEY) == Parts.KEY then out[#out + 1] = string.sub(key, #Parts.KEY + 1) end
    end
    table.sort(out)
    return out
end

-- Can BuckMe never hold this price?
function Parts:above(price)
    if type(price) ~= "number" or price <= Parts.MOST then return false end
    local bank = self.core.bank
    local has, room = bank.balance(), bank.room()
    return has >= 0 and room >= 0 and price > has + room
end
-- Is this home paid for in parts?
function Parts:by_parts(id, price)
    return self:paid(id) ~= nil or #Parts.KEY + #id <= 32 and self:above(price)
end

-- Nothing under way, and what was cut before the last load is settled?
function Parts:_why_not()
    local c, pay = self.core, self.pay
    if c:_refuse() or pay.gen ~= c.gen then return "not_ready" end
    if pay:to_verify() then return "verify_first" end
    if self.gen ~= c.gen then return "not_ready" end
    return nil
end

-- One payment. true (and "yours" with the last one), or false and a code: those of vcl_pay, and unknown, owned, too_much, save_full, too_many.
function Parts:take(id, amount)
    local c, pay = self.core, self.pay
    local why = self:_why_not()
    if why then return false, why end
    local e = c.index[id]
    if not e then return false, "unknown" end
    if c.state.owned[id] then return false, "owned" end
    local paid = self:paid(id)
    if not paid and #self:list() >= Parts.AT_ONCE then return false, "too_many" end
    paid = paid or 0
    if type(amount) ~= "number" or amount < 1 or amount % 1 ~= 0 or amount > e.price - paid then return false, "too_much" end
    -- Room for the home itself, which takes the place of this line: once he has begun, the last payment is not refused for want of room.
    local all, key = c.state.global, Parts.KEY .. id
    local was = all[key]
    all[key] = nil
    local fits = c:_holds(id, e.price)
    all[key] = was
    if not fits then return false, "save_full" end
    local ticket = pay:ticket()
    if c:set_global(key, string.format("%d;%d;%d", paid, ticket, amount)) ~= true or c.dirty == true then
        self:_write(id, paid)
        return false, "save_failed"
    end
    local ok, code = pay:take(pay.PART, id, amount, "", ticket)
    -- (taken: the ticket already says so in the save ; should this last word not be written, the next load reads it)
    if not ok then
        self:_write(id, paid)
        return false, code
    end
    self.log("VCL|PARTS|PAID|" .. id .. "|" .. amount .. "|" .. (paid + amount) .. "/" .. e.price)
    return true, self:_reach(id, paid + amount) and "yours" or nil
end

-- So much of the home is paid. All of it: it is his, and what is over (its price fell) waits for him, in one writing. True when it is his.
function Parts:_reach(id, paid)
    local c = self.core
    local e = c.index[id]
    if not e or c.state.owned[id] or paid < e.price then
        self:_write(id, paid)
        return false
    end
    c:put_global(Parts.KEY .. id, nil)
    if paid > e.price then c:put_global(self.pay.WAIT, string.format("%d", self.pay:waiting() + paid - e.price)) end
    self.log("VCL|PARTS|BOUGHT|" .. id .. "|" .. e.price)
    return c:grant(id, e.price)
end

-- He gives up: all he paid waits for him, and goes to BuckMe at the next tick, as much as fits. The amount, or nil and a code.
function Parts:cancel(id)
    local c = self.core
    local why = self:_why_not()
    if why then return nil, why end
    local paid = self:paid(id)
    if not paid then return nil, "unknown" end
    c:put_global(Parts.KEY .. id, nil)
    c:note("C", id, paid)
    self.pay:wait_more(paid)                -- (not written now: Core writes it again, and BuckMe is not asked before)
    self.due = 0
    self.log("VCL|PARTS|CANCELLED|" .. id .. "|" .. paid)
    return paid
end

-- Core sells a home BuckMe has no room for (see Core:_kept). got: what it took all the same and did not give back.
function Parts:keep(id, price, got)
    local c, s = self.core, self.core.state
    local home, data, place = s.owned[id], s.data[id], nil
    for i, o in ipairs(s.order) do if o == id then place = i end end
    local waited = c:get_global(self.pay.WAIT)
    c:_remove(id)
    c:_note("S", id, price)
    c:put_global(self.pay.WAIT, string.format("%d", self.pay:waiting() + price - got))
    if not c:_save() and got == 0 then      -- the disk refuses: the home stays his, nothing was paid
        s.owned[id], s.data[id] = home, data
        table.insert(s.order, place or #s.order + 1, id)
        table.remove(s.ledger)
        c:put_global(self.pay.WAIT, waited)
        return false
    end
    self.due = 0
    self.log("VCL|PARTS|KEPT|" .. id .. "|" .. (price - got) .. "|waiting=" .. self.pay:waiting())
    return true
end

-- What waits goes to BuckMe, as much as fits. The amount, or nil and a code of Pay:give.
function Parts:collect()
    local why = self:_why_not()
    if why then return nil, why end
    return self.pay:give()
end

-- After a load, once vcl_pay has settled its bill (or the player has).
function Parts:settle()
    local c = self.core
    if c:_refuse() then return end
    self.gen, self.due = c.gen, nil
    for _, id in ipairs(self:list()) do
        local paid, ticket, amount = self:paid(id)
        if ticket and amount then
            local taken = self.pay:was_taken(ticket)
            self.log("VCL|PARTS|SETTLED|" .. id .. "|" .. amount .. "|taken=" .. tostring(taken))
            self:_reach(id, taken and paid + amount or paid)
        elseif c.index[id] and paid >= c.index[id].price then
            self:_reach(id, paid)
        end
    end
end

-- Right after Pay:tick, every tick.
function Parts:tick()
    local c, pay = self.core, self.pay
    if c:_refuse() or pay.gen ~= c.gen or pay:to_verify() then return end
    if self.gen ~= c.gen then self:settle() end
    if self.due and not c.dirty then
        local got, code = self:collect()
        self.due = not got and (code == "bank_busy" or code == "not_ready") and self.due < Parts.TRIES and self.due + 1 or nil
    end
end

-- PAGES: ctx is made by vcl_menu. ------------------------------------------------------------------------------------------------------
-- The rows at the top of the menu: the money that waits, the payments for a home that is not for sale any more.
function Parts:top(ctx)
    local lost = false
    for _, id in ipairs(self:list()) do if not self.core.index[id] then lost = true end end
    if self.pay:waiting() <= 0 and not lost then return {} end
    return require("vcl_memory").part("vcl_payments_pages").top(self, ctx)
end
-- The page of a home that is not his: true when it is paid for in parts, and its rows are in.
function Parts:page(ctx, row, rows)
    if not self:by_parts(row.id, row.amount) then return false end
    require("vcl_memory").part("vcl_payments_pages").home(self, ctx, row, rows)
    return true
end

return Parts
