-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_rentals that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local Rentals = require("vcl_rentals")
local own = require("vcl_rentals")._own
local whole, name_of, tell, money, idle, write, hold, received = own.whole, own.name_of, own.tell, own.money, own.idle, own.write, own.hold, own.received
local Page = {}

-- Adds to the totals in memory; they are written with the next save of the state (the lease write that follows), or at once
-- when nothing follows (now = true). While Core is busy (a purchase or a sale under way) they wait for the next tick.
function Page.count_money(self, income, expenses, now)
    local c = self.core
    if not c.put_global then return false end
    local late = self.late and self.late.gen == c.gen and self.late or { gen = c.gen, income = 0, expenses = 0 }
    late.income, late.expenses = late.income + whole(income), late.expenses + whole(expenses)
    local t = self:totals()
    local text = table.concat({ 1, t.income + late.income, t.expenses + late.expenses }, ";")
    local ok = c[now and "set_global" or "put_global"](c, Rentals.TOTALS, text) == true
    self.late = not ok and late or nil
    return ok
end
-- None of them: other people will come. The same codes.
function Page.look_again(self, id)
    if not idle(self) or not self.loaded or self.gen ~= self.core.gen then return false, "not_ready" end
    local h = self.homes[id]
    if not h or h.state ~= "seeking" or h.seq ~= 1 then return false, "none" end
    local left = h.left
    h.seq, h.left = 0, math.floor(Rentals.FIND_MIN + (Rentals.FIND_MAX - Rentals.FIND_MIN) * math.min(1, math.max(0, self.random())))
    if not write(self, id, h) then
        h.seq, h.left = 1, left
        return false, "save_failed"
    end
    self.log("VCL|RENT|LOOK_AGAIN|" .. id .. "|tenant_in=" .. h.left)
    return true
end
-- One instalment through the journal (see the top of the file). Returns what the bank took, and why when
-- it was not even asked, or did not answer: save_failed, bank_busy.
local function pay(self, id, h)
    local held = h.held
    local amount = h.owed - held          -- a rent held back is not asked for before its time
    local bank = self.core.bank
    local before = bank.balance and bank.balance() or -1
    h.owed, h.paying, h.before = held, amount, before > 0 and before or 0
    if not write(self, id, h) then        -- nothing is asked of the bank until the intent is on disk
        h.owed, h.paying, h.before = held + amount, 0, 0
        self.wait = Rentals.RETRY
        return 0, "save_failed"
    end
    local got = bank.credit(amount)
    h.paying, h.before = 0, 0
    local silent = got < 0
    if silent then got = 0 end            -- -1: the bank could not run, nothing was booked
    if got > amount then got = amount end
    if got < amount then
        h.owed = held + amount - got
        self.wait = Rentals.RETRY
        if got == 0 and not self.full then
            self.full = true
            self.notify("BuckMe cannot take the rent right now: " .. money(amount) .. " is waiting for you.")
        end
    end
    if got > 0 then
        self.full = false
        received(self, id, h, got)
        self.notify("Rent received: " .. money(got) .. " from " .. name_of(self, id) .. ".")
        self.log("VCL|RENT|PAID|" .. id .. "#" .. h.seq .. "|" .. got .. "|waiting=" .. h.owed)
    end
    write(self, id, h)
    return got, silent and "bank_busy" or nil
end
Page.pay = pay
-- The player's answer about a payment "to verify": arrived = true when BuckMe shows it.
-- Returns true, or false and a code: not_ready, none, save_failed.
function Page.resolve(self, id, arrived)
    if not idle(self) then return false, "not_ready" end
    local h = self.homes[id]
    if not h or h.unsure <= 0 then return false, "none" end
    local amount = h.unsure
    h.unsure = 0
    if arrived then
        received(self, id, h, amount)
    else
        h.owed = h.owed + amount        -- asked again by the normal path, through the journal
    end
    if not write(self, id, h) then return false, "save_failed" end
    self.log("VCL|RENT|VERIFIED|" .. id .. "|" .. amount .. "|arrived=" .. tostring(arrived == true))
    return true
end
-- Withdraws a listing or ends a lease. The rent still waiting is paid first if the bank takes it; what the bank
-- does not take is lost with the lease (the caller tells the player before). A payment to verify must be answered
-- first. A bank that does not answer is not a bank that refuses: nothing is ended then, nothing is lost.
-- Returns true, the amount paid and the amount lost; or false and a code: not_ready, none, verify_first, bank_busy,
-- save_failed.
function Page.stop(self, id, reason)
    if not idle(self) then return false, "not_ready" end
    local h = self.homes[id]
    if not h then return false, "none" end
    if h.unsure > 0 or h.paying > 0 then return false, "verify_first" end
    local paid, why = 0, nil
    local held, hold_was, defer = h.held, h.hold, h.defer
    -- The lease goes on: what is still owed of a rent that was promised for later is late as before.
    local function goes_on(code)
        h.held, h.hold, h.defer = math.min(held, h.owed), hold_was, defer
        if h.held <= 0 then h.hold = 0 end
        write(self, id, h)                      -- in Core's memory as well
        return false, code
    end
    h.held, h.hold, h.defer = 0, 0, 0       -- a rent that was late is asked for now
    if h.owed > 0 then paid, why = pay(self, id, h) end
    if h.paying > 0 or why then return goes_on(why or "save_failed") end
    local lost = h.owed
    if not write(self, id, nil) then return goes_on("save_failed") end
    self.homes[id] = nil
    hold(self, id, false)
    self.log("VCL|RENT|STOP|" .. id .. "|was=" .. h.state .. "|paid=" .. paid .. "|lost=" .. lost .. "|why=" .. tostring(reason or "owner"))
    if h.state == "let" then tell(self, self.on_stop, id, tostring(reason or "owner")) end
    return true, paid, lost
end
-- A new rent for the tenant who lives there, from the rent under way on. Asked again with the same figure it changes
-- nothing, so a caller that was cut may ask twice. Returns true once it is saved, or false and a code: not_ready,
-- not_let, bad_rent, save_failed (the rent is then what it was).
function Page.set_rent(self, id, rent, why)
    if not idle(self) or not self.loaded or self.gen ~= self.core.gen then return false, "not_ready" end
    local h = self.homes[id]
    if not h or h.state ~= "let" or not self.core.state.owned[id] then return false, "not_let" end
    if type(rent) ~= "number" or rent % 1 ~= 0 or rent < 1 or rent > 9e12 then return false, "bad_rent" end
    local was = h.rent
    if was == rent and not h.dirty then return true end
    h.rent = rent
    if not write(self, id, h) then
        h.rent = was                      -- the next tick writes the former rent back over what Core kept in memory
        return false, "save_failed"
    end
    self.log("VCL|RENT|NEW_RENT|" .. id .. "|" .. was .. ">" .. rent .. "|why=" .. tostring(why or "-"))
    return true
end
-- The next rent will come `seconds` of play after its day, once: it is owed like any other and paid in full through the
-- journal. Less than one period. Returns true, or false and a code: not_ready, not_let, already (one at a time), bad_delay.
function Page.delay(self, id, seconds)
    if not self.loaded or self.gen ~= self.core.gen then return false, "not_ready" end
    local h = self.homes[id]
    if not h or h.state ~= "let" or not self.core.state.owned[id] then return false, "not_let" end
    if h.defer > 0 or h.held > 0 then return false, "already" end
    if type(seconds) ~= "number" or seconds ~= seconds or seconds < 1 then return false, "bad_delay" end
    h.defer, h.dirty = math.floor(math.min(seconds, Rentals.PERIOD - 1)), true
    self.log("VCL|RENT|LATE|" .. id .. "#" .. (h.seq + 1) .. "|" .. h.defer)
    return true
end

return require("vcl_memory").page("vcl_rentals_more", Page)
