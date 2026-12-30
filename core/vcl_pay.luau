-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL pay: one bill at a time, never taken twice.
--
-- The bank call cannot be undone nor asked "did it happen?". So the intent (what, how much, the balance just before) is
-- SAVED first, in one short text of the save game (Core global "bill"); then the bank is asked; then the intent is
-- erased. A game that stops in between leaves the intent in the save: at the next load the balance settles it, and
-- when it cannot, the player does. Nothing is ever asked of the bank a second time by itself.
--
-- A TICKET says for certain afterwards whether a bill was taken. Who pays keeps its number with what he pays for, before
-- he asks ; the numbers of the last bills taken are saved in the same breath as the end of the bill (Core global "paid").
-- A number that is not among them was never paid: the game had stopped before the bill was even written.
--
-- WHAT VCL KEEPS FOR HIM (Core global "wait", in dollars): what BuckMe had no room for when a home was sold, or payments given back
-- (vcl_payments). It goes to the bank by Pay:give, with a bill of the same kind, the other way round ("2;" before it, not "1;"): the
-- intent first, then the bank, then the bill is erased and what waits is lowered in ONE writing.
--
-- The rents, the repairs by a contractor and the works ordered from the office keep their own journals, older than
-- this one. This one serves the materials of what the player does himself and the money he offers a tenant.
-- Logic only, no game call. Common subset of Luau and Lua 5.1.

local Pay = {}
Pay.__index = Pay

Pay.KEY = "bill"
Pay.PAID = "paid"           -- the last tickets taken, separated by "."
Pay.KEPT = 12
Pay.WAIT = "wait"
Pay.PART = "part"           -- the kind of a payment for a home (vcl_payments): no expense of a landlord
Pay.FIRST = 2               -- 1 is what the records of older saves have in place of a ticket

-- opts: core ; log(text) ; count(income, expenses) (the totals of vcl_rentals, optional)
function Pay.new(opts)
    local self = setmetatable({}, Pay)
    self.core, self.log, self.count = opts.core, opts.log or function() end, opts.count
    self.gen, self.unsure, self.owners = nil, nil, {}
    return self
end

local function whole(v) return type(v) == "number" and v == v and v % 1 == 0 and v >= 0 and v < 2 ^ 52 end
local function word(v, n) return type(v) == "string" and #v <= n and v:match("^[%w_%.%-:#]*$") ~= nil end

local function idle(self)
    local c = self.core
    return c.ready == true and not c.readonly and c.job == nil and c.state.pending == nil
end

-- on_settled(bill, taken): called once after a load for a bill of this kind that was cut and is now settled.
-- bill = { kind, id, memo, amount }.
function Pay:owner(kind, on_settled) self.owners[kind] = on_settled end

local function booked(self, b)
    if b.kind == Pay.PART then return self.core:note("I", b.id, b.amount) end
    if b.id ~= "" and self.core.note then self.core:note("E", b.id, b.amount) end
    if self.count then self.count(0, b.amount) end
end

-- The numbers of the last bills taken, the oldest first.
local function tickets(self)
    local out = {}
    for n in string.gmatch(self.core:get_global(Pay.PAID) or "", "%d+") do out[#out + 1] = tonumber(n) end
    return out
end
local function punched(self, ticket)
    local t = tickets(self)
    t[#t + 1] = ticket
    while #t > Pay.KEPT do table.remove(t, 1) end
    return table.concat(t, ".")
end

-- A number for the next bill, never given twice in one game.
function Pay:ticket()
    local t = tickets(self)
    local n = math.max(Pay.FIRST, (t[#t] or 0) + 1, (self.given_gen == self.core.gen and self.given or 0) + 1)
    self.given, self.given_gen = n, self.core.gen
    return n
end
-- Was it paid? Only to be asked when no bill of it waits (to_verify).
function Pay:was_taken(ticket)
    for _, n in ipairs(tickets(self)) do if n == ticket then return true end end
    return false
end

-- The end of a bill: it is erased and, when it was taken, its number noted, in ONE writing. The bill leaves first: in a save that is
-- almost full the number has the room only then, and what was paid would be forgotten without it.
local function erase(self, ticket)
    local c = self.core
    if ticket then
        c:put_global(Pay.KEY, nil)
        return c:set_global(Pay.PAID, punched(self, ticket)) == true and c.dirty ~= true
    end
    return self.core:set_global(Pay.KEY, nil) == true and self.core.dirty ~= true
end

-- What VCL keeps for him.
function Pay:waiting() return math.max(0, tonumber(self.core:get_global(Pay.WAIT)) or 0) end
-- n more dollars wait for him (less, when n is negative), in one writing with what the caller has just changed. True when it is written.
function Pay:wait_more(n)
    local left = self:waiting() + n
    return self.core:set_global(Pay.WAIT, left > 0 and string.format("%d", left) or nil) == true and self.core.dirty ~= true
end
local function given(self, amount)
    self.core:put_global(Pay.KEY, nil)
    self.core:_note("M", "buckme", amount)
    return self:wait_more(-math.min(amount, self:waiting()))
end

local function settled(self, b, taken, how)
    self.unsure = nil
    if b.back and taken then given(self, b.amount) else
        if taken then booked(self, b) end
        erase(self, taken and b.ticket or nil)
    end
    self.log("VCL|PAY|SETTLED|" .. b.kind .. "|" .. b.id .. "|" .. b.amount .. "|taken=" .. tostring(taken) .. "|" .. how)
    local tell = self.owners[b.kind]
    if tell then
        local ok, err = pcall(tell, b, taken)
        if not ok then self.log("VCL|PAY|ERROR|" .. tostring(err)) end
    end
end

-- To be called every tick, before the modules that pay.
-- dt (optional): before it judges by the balance a bill of vcl_payments (large sums), the balance has to stay the same (Core:_settled).
function Pay:tick(dt)
    local c = self.core
    if not idle(self) or self.gen == c.gen then return end
    local text = c:get_global(Pay.KEY)
    if text == nil then self.gen, self.unsure = c.gen, nil return end
    local way, kind, id, memo, amount, before = string.match(text, "^([12]);([^;]*);([^;]*);([^;]*);(%d+);(%d+)$")
    amount, before = tonumber(amount), tonumber(before)
    if not kind or not whole(amount) then
        self.gen = c.gen
        self.log("VCL|PAY|DAMAGED|" .. tostring(text))
        erase(self)
        return
    end
    local now = c.bank.balance()
    if now < 0 then return end                          -- the bank does not answer yet: asked again at the next tick
    if (way == "2" or kind == Pay.PART) and not c:_settled(dt) then return end
    self.gen = c.gen
    local b = { kind = kind, id = id, memo = memo, amount = amount }
    local plain, ticket = string.match(memo, "^(.*)#t(%d+)$")
    if plain then b.memo, b.ticket = plain, tonumber(ticket) end
    if way == "2" then
        b.back = true
        -- (a full account proves nothing: any money that came in since fills it to the same dollar. The player says it then)
        if now == before + amount and c.bank.room() > 0 then return settled(self, b, true, "balance") end
        if now == before then return settled(self, b, false, "balance") end
    elseif before > 0 and now == before - amount then return settled(self, b, true, "balance")
    elseif before > 0 and now == before then return settled(self, b, false, "balance") end
    self.unsure = b
    self.log("VCL|PAY|TO_VERIFY|" .. kind .. "|" .. id .. "|" .. amount)
end

-- The bill the player has to settle himself, or nil. The answer: taken = true when BuckMe shows it.
function Pay:to_verify() return self.unsure end
function Pay:resolve(taken)
    if not idle(self) then return false, "not_ready" end
    if not self.unsure then return false, "none" end
    settled(self, self.unsure, taken == true, "player")
    return true
end

-- Pays now. kind: who pays (a word), id: the home or "", memo: up to 40 plain characters given back after a cut ;
-- ticket: from Pay:ticket, optional.
-- Returns true, or false and a code: bad_bill, not_ready, verify_first, insufficient, bank_busy, save_failed.
-- An amount of 0 is a success that asks nothing of the bank.
function Pay:take(kind, id, amount, memo, ticket)
    local ok, code = self:_take(kind, id, amount, memo, ticket)
    if not ok then self.log("VCL|PAY|REFUSED|" .. tostring(kind) .. "|" .. tostring(id) .. "|" .. tostring(amount) .. "|" .. tostring(code)) end
    return ok, code
end
function Pay:_take(kind, id, amount, memo, ticket)
    id, memo = id or "", memo or ""
    if not (word(kind, 12) and kind ~= "" and word(id, 32) and word(memo, 40) and whole(amount)) then return false, "bad_bill" end
    if amount == 0 then return true end
    if not idle(self) or self.gen ~= self.core.gen then return false, "not_ready" end
    if self.unsure then return false, "verify_first" end
    local bank = self.core.bank
    local before = bank.balance()
    if before < 0 then return false, "bank_busy" end
    if before < amount then return false, "insufficient" end
    local ok = self.core:set_global(Pay.KEY, table.concat({ 1, kind, id, memo .. (ticket and "#t" .. ticket or ""), amount, before }, ";"))
    if ok ~= true or self.core.dirty == true then
        if ok == true then self.core:put_global(Pay.KEY, nil) end
        return false, "save_failed"
    end
    local got = bank.debit(amount)                      -- all or nothing: the amount, 0 (not enough), -1 (could not run)
    if got == amount then
        booked(self, { kind = kind, id = id, amount = amount })
    end
    erase(self, got == amount and ticket or nil)
    if got ~= amount then return false, got == 0 and "insufficient" or "bank_busy" end
    self.log("VCL|PAY|TAKEN|" .. kind .. "|" .. id .. "|" .. amount .. "|" .. memo)
    return true
end

-- Pays to BuckMe what waits for him, as much as it can hold. The amount, or nil and a code: none, full, not_ready, verify_first,
-- bank_busy, save_failed.
function Pay:give()
    local left, bank = self:waiting(), self.core.bank
    if left <= 0 then return nil, "none" end
    if not idle(self) or self.gen ~= self.core.gen then return nil, "not_ready" end
    if self.unsure then return nil, "verify_first" end
    local before, room = bank.balance(), bank.room()
    if before < 0 or room < 0 then return nil, "bank_busy" end
    local amount = math.min(left, room)
    if amount <= 0 then return nil, "full" end
    local ok = self.core:set_global(Pay.KEY, string.format("2;back;;;%d;%d", amount, before))
    if ok ~= true or self.core.dirty == true then
        if ok == true then self.core:put_global(Pay.KEY, nil) end
        return nil, "save_failed"
    end
    local got = math.min(bank.credit(amount), amount)   -- what it took: all, a part, 0 (full), -1 (could not run)
    if got <= 0 then
        erase(self)
        return nil, got == 0 and "full" or "bank_busy"
    end
    given(self, got)
    self.log("VCL|PAY|GIVEN|" .. got .. "|left=" .. self:waiting())
    return got
end

Pay.SAY = {
    not_ready = "One moment, then try again.", verify_first = "A bill was cut by a crash. Answer it first, in Maintenance.",
    insufficient = "Not enough money on BuckMe.", bank_busy = "BuckMe does not answer. Try again in a moment.",
    save_failed = "The game could not save. Nothing was paid. Try again in a moment.", bad_bill = "This bill is not valid.",
}
function Pay.say(code) return Pay.SAY[code] or "The payment did not go through. Look at BuckMe before you try again." end

return Pay
