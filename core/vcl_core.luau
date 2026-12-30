-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL Core: properties, purchase, resale, versioned save.
-- Vice Coast Living. Original code.
--
-- This module knows neither the game nor VISE: everything goes through "ports" given to Core.new.
--   store : { load = function() -> generation, text|nil, error|nil ; save = function(generation, text) -> bool }
--   bank  : { balance() , room() , debit(n) , credit(n) } ; each returns an integer, -1 = "not now"
--   clock : function() -> integer (date of the operation)
--   log   : function(line)
-- It is written in the common subset of Luau and Lua 5.1, so that it can be tested outside the game.
--
-- Purchase and resale are asynchronous: buy()/sell() check and queue, sync() (to be called
-- on every tick) does the work, then the result arrives in core.result and through opts.on_result.

local Core = {}
Core.__index = Core

Core.SCHEMA = 1      -- version of the save format
Core.LIMIT = 4096    -- maximum size of the saved text (limit of one VISE save block)
Core.RESALE = 0.8    -- share of the price paid that is given back on resale
Core.TRIES = 180     -- number of ticks during which a busy bank is retried
Core.SPARE = 96      -- bytes of it kept free, so that a sale and a rent can always be written
Core.GROWN = { rent = 60 }      -- values that get longer with time: counted at least at this length
Core.SETTLE = 20     -- seconds the balance must stay the same after a load before an interrupted operation is judged by it
Core.LEDGER = 12     -- number of operations kept in the history
Core.RETRY = 30      -- ticks to wait before retrying a refused save
Core.RECOVER = 3     -- attempts to recover an interrupted operation before waiting for the next load

local function clean(id)
    return type(id) == "string" and #id >= 1 and #id <= 32 and id:match("^[a-z0-9_%.%-]+$") ~= nil
end

local function whole(n)
    return type(n) == "number" and n == math.floor(n) and n >= 0 and n <= 9e15
end

local function split(line)
    local out = {}
    for part in (line .. "|"):gmatch("(.-)|") do out[#out + 1] = part end
    return out
end

-- CATALOG -----------------------------------------------------------------------------------
-- One entry (one property):
--   id          unique and PERMANENT identifier (it is written in the saves: never change it)
--   name        displayed name
--   description free text, one line, optional
--   price       purchase price
--   resale      fixed resale price, optional (otherwise: share of the price paid); never more than the price paid
--   entry       {x, y, z} entry point, optional
--   doors       list of {x, y, z, hash?}: the doors of the property, optional (otherwise: the entry point).
--               hash = identifier of an ORIGINAL game door (16 hex digits); without hash: door of a built room
--   parking     list of {x, y, z, heading?}: parking spots, optional
--   kind, district, building: classification, optional

Core.DOOR_GAP = 3    -- two properties cannot have doors less than 3 m apart

local function point(p)
    return type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" and type(p.z) == "number"
end

-- The doors of an entry: its "doors" list, otherwise its entry point.
local function doors_of(e)
    if type(e.doors) == "table" and #e.doors > 0 then return e.doors end
    if point(e.entry) then return { e.entry } end
    return {}
end

-- The error messages below are written to the log and checked by the tests.
function Core.check_catalog(list)
    local errors, index = {}, {}
    if type(list) ~= "table" then return false, { "the catalog is not a list" }, index end
    local seen = {}
    for i, e in ipairs(list) do
        local where = "entry " .. i
        if type(e) ~= "table" then
            errors[#errors + 1] = where .. " : not a table"
        else
            if not clean(e.id) then
                errors[#errors + 1] = where .. " : invalid id (a-z 0-9 _ . - ; 32 characters at most)"
            elseif index[e.id] then
                errors[#errors + 1] = where .. " : duplicate id (" .. e.id .. ")"
            else
                index[e.id] = e
            end
            if type(e.name) ~= "string" or e.name == "" then errors[#errors + 1] = where .. " : missing name" end
            if not whole(e.price) or e.price < 1 then errors[#errors + 1] = where .. " : invalid price" end
            if e.description ~= nil and (type(e.description) ~= "string" or #e.description > 240 or e.description:find("\n")) then
                errors[#errors + 1] = where .. " : invalid description (one line, 240 characters at most)"
            end
            if e.resale ~= nil and (not whole(e.resale) or (whole(e.price) and e.resale > e.price)) then
                errors[#errors + 1] = where .. " : invalid resale price (whole number, never more than the price)"
            end
            if e.entry ~= nil and not point(e.entry) then
                errors[#errors + 1] = where .. " : invalid entry (x, y, z)"
            end
            for _, field in ipairs({ "doors", "parking" }) do
                local l = e[field]
                if l ~= nil then
                    if type(l) ~= "table" then
                        errors[#errors + 1] = where .. " : " .. field .. " is not a list"
                    else
                        for j, q in ipairs(l) do
                            if not point(q) then errors[#errors + 1] = where .. " : " .. field .. " " .. j .. " : invalid (x, y, z)" end
                            if type(q) == "table" and q.hash ~= nil and (type(q.hash) ~= "string" or not q.hash:match("^%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x$")) then
                                errors[#errors + 1] = where .. " : " .. field .. " " .. j .. " : invalid door id (16 hexadecimal digits)"
                            end
                        end
                    end
                end
            end
            if type(e.doors) ~= "table" or #e.doors == 0 or point(e.doors[1]) then
                for _, d in ipairs(doors_of(e)) do
                    if point(d) then
                        for _, o in ipairs(seen) do
                            if o.id ~= e.id and (o.x - d.x) ^ 2 + (o.y - d.y) ^ 2 < Core.DOOR_GAP ^ 2 and math.abs(o.z - d.z) < 2.5 then
                                errors[#errors + 1] = where .. " : door closer than " .. Core.DOOR_GAP .. " m to a door of " .. tostring(o.id)
                            end
                        end
                        seen[#seen + 1] = { id = e.id, x = d.x, y = d.y, z = d.z }
                    end
                end
            end
        end
    end
    return #errors == 0, errors, index
end

-- SAVE FORMAT -------------------------------------------------------------------------------
-- Text, one line per fact:
--   VCL|<schema>|<revision>
--   P|<id>|<price paid>|<date>|<lock 0/1>         owned property
--   X|<id>|<price>|<balance before>               purchase started, not yet confirmed
--   Y|<id>|<amount>|<balance before>              sale started, not yet confirmed
--   L|<B purchase, S resale, R recovered purchase, V recovered sale>|<id>|<amount>|<date>
--   D|<id>|<key>|<value>                          data attached to an owned property (furnishing...)
--   G|<key>|<value>                               data of the whole game (totals, settings), kept after a sale
-- Unknown lines are kept as they are and written back (forward compatibility).

local function fresh()
    return { rev = 0, owned = {}, order = {}, pending = nil, ledger = {}, extra = {}, data = {}, global = {} }
end

-- Upgrades from an older schema: migrations[n] turns the lines of schema n into schema n+1.
Core.migrations = {}

function Core.decode(text)
    if text == nil or text == "" then return fresh() end
    if type(text) ~= "string" then return nil, "bad_type" end
    local lines = {}
    for line in (text .. "\n"):gmatch("(.-)\n") do
        if line ~= "" then lines[#lines + 1] = line end
    end
    local head = split(lines[1] or "")
    if head[1] ~= "VCL" then return nil, "bad_header" end
    local schema, rev = tonumber(head[2]), tonumber(head[3])
    if not schema or not rev or not whole(schema) or not whole(rev) or schema < 1 then return nil, "bad_header" end
    if schema > Core.SCHEMA then return nil, "newer_schema" end
    while schema < Core.SCHEMA do
        local up = Core.migrations[schema]
        if not up then return nil, "no_migration" end
        lines = up(lines)
        schema = schema + 1
    end
    local s = fresh()
    s.rev = rev
    for i = 2, #lines do
        local f = split(lines[i])
        local kind = f[1]
        if kind == "P" and clean(f[2]) and whole(tonumber(f[3])) and whole(tonumber(f[4])) then
            if not s.owned[f[2]] then s.order[#s.order + 1] = f[2] end
            s.owned[f[2]] = { paid = tonumber(f[3]), at = tonumber(f[4]), locked = f[5] == "1" }
        elseif kind == "X" and clean(f[2]) and whole(tonumber(f[3])) and whole(tonumber(f[4])) then
            s.pending = { id = f[2], price = tonumber(f[3]), before = tonumber(f[4]) }
        elseif kind == "Y" and clean(f[2]) and whole(tonumber(f[3])) and whole(tonumber(f[4])) then
            s.pending = { sell = true, id = f[2], price = tonumber(f[3]), before = tonumber(f[4]) }
        elseif kind == "D" and clean(f[2]) and clean(f[3]) and #f >= 4 then
            local value = table.concat(f, "|", 4)
            s.data[f[2]] = s.data[f[2]] or {}
            s.data[f[2]][f[3]] = value
        elseif kind == "G" and clean(f[2]) and #f >= 3 then
            s.global[f[2]] = table.concat(f, "|", 3)
        elseif kind == "L" and type(f[2]) == "string" and f[2]:match("^%u$") and clean(f[3]) and whole(tonumber(f[4])) and whole(tonumber(f[5])) then
            s.ledger[#s.ledger + 1] = { kind = f[2], id = f[3], amount = tonumber(f[4]), at = tonumber(f[5]) }
        else
            s.extra[#s.extra + 1] = lines[i]
        end
    end
    -- Data only exists for an owned property: orphans are dropped.
    for id in pairs(s.data) do
        if not s.owned[id] then s.data[id] = nil end
    end
    return s
end

function Core.encode(s)
    local function build(skip)
        local out = { "VCL|" .. Core.SCHEMA .. "|" .. s.rev }
        for _, id in ipairs(s.order) do
            local p = s.owned[id]
            if p then out[#out + 1] = string.format("P|%s|%d|%d|%d", id, p.paid, p.at, p.locked and 1 or 0) end
        end
        if s.pending then
            out[#out + 1] = string.format("%s|%s|%d|%d", s.pending.sell and "Y" or "X", s.pending.id,
                s.pending.price, s.pending.before)
        end
        for _, id in ipairs(s.order) do
            local d = s.owned[id] and s.data and s.data[id]
            if d then
                local keys = {}
                for k in pairs(d) do keys[#keys + 1] = k end
                table.sort(keys)
                for _, k in ipairs(keys) do out[#out + 1] = "D|" .. id .. "|" .. k .. "|" .. d[k] end
            end
        end
        local gkeys = {}
        for k in pairs(s.global or {}) do gkeys[#gkeys + 1] = k end
        table.sort(gkeys)
        for _, k in ipairs(gkeys) do out[#out + 1] = "G|" .. k .. "|" .. s.global[k] end
        for i = 1 + skip, #s.ledger do
            local l = s.ledger[i]
            out[#out + 1] = string.format("L|%s|%s|%d|%d", l.kind, l.id, l.amount, l.at)
        end
        for _, line in ipairs(s.extra) do out[#out + 1] = line end
        return table.concat(out, "\n")
    end
    -- Too long: the history is dropped first, oldest entries first.
    for skip = 0, #s.ledger do
        local text = build(skip)
        if #text <= Core.LIMIT then return text end
    end
    return nil, "too_large"
end

-- What the save block still holds, the history left out (it gives way): does it fit at all, and the bytes left.
function Core.room(s)
    local text = Core.encode({ rev = s.rev + 1, owned = s.owned, order = s.order, pending = s.pending,
        ledger = {}, extra = s.extra, data = s.data, global = s.global })
    if not text then return false, 0 end
    local left = Core.LIMIT - #text
    for id, d in pairs(s.data or {}) do
        for key, n in pairs(Core.GROWN) do
            if s.owned[id] and d[key] then left = left - math.max(0, n - #d[key]) end
        end
    end
    return true, left
end

-- OBJECT ------------------------------------------------------------------------------------

-- opts.experimental = true also offers the definitions marked `experimental` (homes not validated in game).
function Core.new(opts)
    if type(opts.catalog) == "table" and opts.experimental ~= true then
        local kept = {}
        for _, e in ipairs(opts.catalog) do
            if type(e) ~= "table" or e.experimental ~= true then kept[#kept + 1] = e end
        end
        if #kept ~= #opts.catalog then
            local copy = {}
            for k, v in pairs(opts) do copy[k] = v end
            copy.catalog = kept
            opts = copy
        end
    end
    assert(type(opts) == "table", "Core.new: missing options")
    local ok, errors, index = Core.check_catalog(opts.catalog)
    local self = setmetatable({}, Core)
    self.catalog, self.index = opts.catalog or {}, index
    self.catalog_ok, self.catalog_errors = ok, errors
    -- Nothing coming from outside must be able to interrupt an operation in progress:
    -- an error between the debit and the recording of the property would debit twice.
    local function amount(port, name)
        return function(n)
            local ok, v = pcall(port[name], n)
            if ok and type(v) == "number" then return v end
            return -1
        end
    end
    local bank, store = opts.bank, opts.store
    self.bank = { balance = amount(bank, "balance"), room = amount(bank, "room"),
        debit = amount(bank, "debit"), credit = amount(bank, "credit") }
    self.store = {
        load = function()
            local ok, gen, payload, err = pcall(store.load)
            if not ok then return nil, nil, "unavailable" end
            return gen, payload, err
        end,
        save = function(gen, text)
            local ok, res = pcall(store.save, gen, text)
            return ok and res == true
        end,
    }
    local clock, log, on_result = opts.clock, opts.log, opts.on_result
    self.clock = function()
        if not clock then return 0 end
        local ok, v = pcall(clock)
        if ok and type(v) == "number" and v >= 0 and v <= 9e15 then return math.floor(v) end
        return 0
    end
    self.log = function(line) if log then pcall(log, line) end end
    self.on_result = on_result and function(r) pcall(on_result, r) end or nil
    self.resale = opts.resale or Core.RESALE
    self.state = fresh()
    self.gen, self.ready, self.readonly, self.why = nil, false, false, "not_loaded"
    self.dirty, self.job, self.result = false, nil, nil
    self.wait, self.loaded, self.recover_tries = 0, false, 0
    self.holds = {}     -- property id -> reason, see Core:set_hold
    self.passes = {}    -- property id -> "visit" or "works", see Core:set_pass
    self.valuer = nil   -- function(id, usual, paid) -> resale, see Core:resale_price
    self.spent_on = nil -- function(id) -> what was really paid in works there
    self.record_of = nil -- function(id) -> bytes the save will need for the home's own record once it is bought
    if not ok then
        for _, e in ipairs(errors) do self.log("VCL|CORE|CATALOG_ERROR|" .. e) end
    end
    return self
end

function Core:_save()
    if self.readonly or self.gen == nil then return false end
    local s = self.state
    s.rev = s.rev + 1
    local text, err = Core.encode(s)
    if not text then
        s.rev = s.rev - 1
        self.log("VCL|CORE|SAVE_ERROR|" .. tostring(err))
        return false
    end
    local ok = self.store.save(self.gen, text)
    if not ok then
        s.rev = s.rev - 1
        self.dirty, self.wait = true, Core.RETRY
        return false
    end
    self.dirty, self.wait = false, 0
    return true
end

function Core:_note(kind, id, amount)
    local l = self.state.ledger
    l[#l + 1] = { kind = kind, id = id, amount = amount, at = self.clock() }
    while #l > Core.LEDGER do table.remove(l, 1) end
end

function Core:_own(id, paid, kind)
    local s = self.state
    local at = self.clock()
    local known = false
    for _, o in ipairs(s.order) do if o == id then known = true end end
    if not known then s.order[#s.order + 1] = id end
    s.owned[id] = { paid = paid, at = at, locked = false }
    self:_note(kind, id, paid)
end

function Core:_finish(ok, code, detail)
    local job = self.job
    self.job = nil
    self.result = { kind = job.kind, id = job.id, ok = ok, code = code, detail = detail }
    self.log(string.format("VCL|CORE|%s|id=%s|ok=%s|code=%s|detail=%s", job.kind:upper(), job.id,
        tostring(ok), code, tostring(detail)))
    if self.on_result then self.on_result(self.result) end
end

-- A started operation was found in the save (the game stopped between the money movement
-- and the confirmation). The balance decides. Purchase: if it dropped by at least the price, the property
-- is ours. Sale: if it rose by at least the amount, the property is sold.
function Core:_remove(id)
    local s = self.state
    s.owned[id] = nil
    s.data[id] = nil
    for i, o in ipairs(s.order) do
        if o == id then table.remove(s.order, i) break end
    end
end

function Core:_recover()
    local p = self.state.pending
    local bal = self.bank.balance()
    if bal < 0 then return end
    local kept
    if p.sell then
        kept = bal >= p.before + p.price and self.state.owned[p.id] ~= nil
        if kept then
            self:_remove(p.id)
            self:_note("V", p.id, p.price)
        end
        self.log("VCL|CORE|RECOVER|sell|id=" .. p.id .. "|sold=" .. tostring(kept))
    else
        kept = bal <= p.before - p.price and not self.state.owned[p.id]
        if kept then self:_own(p.id, p.price, "R") end
        self.log("VCL|CORE|RECOVER|id=" .. p.id .. "|kept=" .. tostring(kept))
    end
    self.state.pending = nil
    self:_save()
end

-- Is the balance the one of the save just loaded? It may still be that of the game played before. Without dt (a caller that
-- has no clock) there is nothing to wait for.
function Core:_settled(dt)
    if type(dt) ~= "number" then return true end
    local ok, bal = pcall(self.bank.balance)
    if not ok then return true end          -- _recover meets the same error, and counts it
    if bal < 0 or bal ~= self.steady_at then
        self.steady_at, self.steady = bal, 0
        return false
    end
    self.steady = self.steady + math.max(0, math.min(dt, 0.5))
    return self.steady >= Core.SETTLE
end

-- Can the save hold one more home, its own record, and still what its sale needs?
function Core:_holds(id, price)
    local s, owned, order = self.state, {}, {}
    for k, v in pairs(s.owned) do owned[k] = v end
    for i, o in ipairs(s.order) do order[i] = o end
    owned[id], order[#order + 1] = { paid = price, at = self.clock(), locked = false }, id
    local ok, more = pcall(self.record_of or function() return 0 end, id)
    local fits, left = Core.room({ rev = s.rev, owned = owned, order = order, extra = s.extra, data = s.data, global = s.global })
    return fits and left >= Core.SPARE + (ok and type(more) == "number" and more or 0)
end

function Core:_buy(job)
    local s = self.state
    if job.step == "check" then
        local bal = self.bank.balance()
        if bal < 0 then
            job.tries = job.tries + 1
            if job.tries > Core.TRIES then self:_finish(false, "bank_busy") end
            return
        end
        if bal < job.price then return self:_finish(false, "insufficient", job.price - bal) end
        if not self:_holds(job.id, job.price) then return self:_finish(false, "save_full") end
        s.pending = { id = job.id, price = job.price, before = bal }
        job.before = bal
        if not self:_save() then
            s.pending = nil
            return self:_finish(false, "save_failed")
        end
        job.step, job.tries = "debit", 0
        return
    end
    if job.step == "debit" then
        local paid = self.bank.debit(job.price)
        if paid == -1 then
            job.tries = job.tries + 1
            if job.tries > Core.TRIES then
                s.pending = nil
                self:_save()
                self:_finish(false, "bank_busy")
            end
            return
        end
        -- The bank has answered: from here on we never ask it again for this purchase.
        job.paid, job.step = paid, "commit"
    end
    local paid = job.paid
    s.pending = nil
    if paid == job.price then
        self:_own(job.id, job.price, "B")
        self:_save() -- on failure, dirty stays true and sync() retries
        return self:_finish(true, "ok", job.price)
    end
    if paid > 0 then -- unexpected partial debit: we give it back, once only, and log it
        local back = self.bank.credit(paid)
        self.log("VCL|CORE|REFUND|id=" .. job.id .. "|taken=" .. paid .. "|returned=" .. tostring(back))
    end
    self:_save()
    return self:_finish(false, paid == 0 and "insufficient" or "bank_error", paid)
end

-- BuckMe cannot take all of a sale. keep(id, price, got) (vcl_payments): the home is sold in one writing, and what the bank did not take is
-- kept for him in the save -> true ; false: the save refused, nothing has changed. Without it the sale is refused, as before.
function Core:_kept(job, got)
    self.job = nil                          -- (globals are refused during a job)
    local ok = self.keep(job.id, job.price, got)
    self.job = job
    if ok then return self:_finish(true, "kept", job.price) end
    return self:_finish(false, "save_failed")
end

-- A home all of which was paid before, by payments (vcl_payments): his, in one writing with what the caller has just changed.
function Core:grant(id, price)
    if self:_refuse() or not self.index[id] or self.state.owned[id] then return false end
    self:_own(id, price, "B")
    self:_save()
    self.job = { kind = "buy", id = id }
    self:_finish(true, "by_parts", price)
    return true
end

function Core:_sell(job)
    local s = self.state
    if job.step == "check" then
        local room, bal = self.bank.room(), self.bank.balance()
        if room < 0 or bal < 0 then
            job.tries = job.tries + 1
            if job.tries > Core.TRIES then self:_finish(false, "bank_busy") end
            return
        end
        if room < job.price and self.keep then return self:_kept(job, 0) end
        if room < job.price then return self:_finish(false, "bank_full", job.price - room) end
        -- The intent is written BEFORE the money moves: if the write fails, nothing has moved; if the game
        -- stops after the payment, the recovery on load removes the property.
        s.pending = { sell = true, id = job.id, price = job.price, before = bal }
        job.before = bal
        if not self:_save() then
            s.pending = nil
            return self:_finish(false, "save_failed")
        end
        job.step, job.tries = "credit", 0
        return
    end
    if job.step == "credit" then
        local room = self.keep and self.bank.room() or -1
        if room >= 0 and room < job.price then                  -- (money came in since: BuckMe is not asked for a part)
            s.pending = nil
            return self:_kept(job, 0)
        end
        local got = self.bank.credit(job.price)
        if got == -1 then
            job.tries = job.tries + 1
            if job.tries > Core.TRIES then
                s.pending = nil
                self:_save()
                self:_finish(false, "bank_busy")
            end
            return
        end
        -- The bank has answered: we never ask it for this payment again.
        job.got, job.step = got, "commit"
    end
    local got = job.got
    s.pending = nil
    if got <= 0 then
        if self.keep then return self:_kept(job, 0) end
        self:_save()
        return self:_finish(false, "bank_full", job.price)
    end
    if got < job.price and self.keep then return self:_kept(job, got) end
    if got < job.price then
        -- Partial payment (room ran out between the check and the payment): we take back what
        -- was paid, once only. Taken back: sale cancelled, nothing has changed. Not taken back: the property
        -- is sold for what was paid, and the player is told (never the property AND the money).
        local back = self.bank.debit(got)
        self.log("VCL|CORE|PARTIAL|id=" .. job.id .. "|credited=" .. got .. "|taken_back=" .. tostring(back))
        if back == got then
            self:_save()
            return self:_finish(false, "bank_full", job.price - got)
        end
        self:_remove(job.id)
        self:_note("S", job.id, got)
        self:_save()
        return self:_finish(true, "partial", got)
    end
    self:_remove(job.id)
    self:_note("S", job.id, got)
    self:_save()
    return self:_finish(true, "ok", got)
end

-- To be called on every tick. dt: seconds since the last one (optional, see _settled). Returns true when the module is ready.
function Core:sync(dt)
    local gen, payload, err = self.store.load()
    if type(gen) ~= "number" then
        -- Save momentarily unreachable: we keep the in-memory state and do nothing.
        self.ready, self.why = false, err or "unavailable"
        return false
    end
    if gen == self.gen and self.loaded and not self.readonly and err ~= "not_read" then
        -- Same save as before the outage: the in-memory state is the right one (it may hold a
        -- paid operation not yet written). Above all, do not read it back from disk.
        self.ready, self.why = true, nil
    elseif gen ~= self.gen or (not self.ready and not self.readonly) then
        if self.job then
            self.gen = gen
            self:_finish(false, "reloaded")
        end
        self.gen, self.dirty, self.wait, self.loaded, self.recover_tries = gen, false, 0, false, 0
        self.steady_at = nil
        if err == "not_read" then
            -- The save could not be read: above all, do not write anything over it.
            self.ready, self.readonly, self.why = false, false, "not_read"
            self.gen = nil
            return false
        end
        local state, why = Core.decode(payload)
        if not state then
            self.state, self.ready, self.readonly, self.why = fresh(), false, true, why
            self.log("VCL|CORE|LOAD|gen=" .. gen .. "|ok=false|why=" .. tostring(why))
            return false
        end
        self.state, self.ready, self.readonly, self.why, self.loaded = state, true, false, nil, true
        self.log(string.format("VCL|CORE|LOAD|gen=%d|ok=true|rev=%d|owned=%d", gen, state.rev, #state.order))
        if #state.extra > 0 then
            self.log("VCL|CORE|LOAD_WARN|unknown_lines=" .. #state.extra .. "|kept as they are")
        end
    end
    if not self.ready then return false end
    if self.dirty then
        self.wait = (self.wait or 0) - 1
        if self.wait <= 0 then self:_save() end
    end
    if self.job then
        local job = self.job
        local ok, err = pcall(job.kind == "buy" and self._buy or self._sell, self, job)
        if not ok then
            self.log("VCL|CORE|INTERNAL_ERROR|" .. job.kind .. "|" .. tostring(job.step) .. "|" .. tostring(err))
            if self.job == job then
                -- Before the money movement: we cancel. After: we give up without asking the bank for
                -- anything again; for a purchase, the "started" line stays and will be settled on load.
                if job.step ~= "commit" and self.state.pending and self.state.pending.id == job.id then
                    self.state.pending = nil
                end
                if job.step == "commit" and job.kind == "sell" and (job.got or 0) > 0 and self.state.owned[job.id] then
                    self.state.pending = { sell = true, id = job.id, price = job.got, before = job.before or 0 }
                end
                if job.step == "commit" and job.kind == "buy" and job.paid == job.price then
                    self.state.pending = { id = job.id, price = job.price, before = job.before or job.price }
                end
                pcall(self._finish, self, false, "internal_error", job.step)
                self.job = nil
            end
        end
    elseif self.state.pending and (self.recover_tries or 0) < Core.RECOVER and self:_settled(dt) then
        local ok, err = pcall(self._recover, self)
        if not ok then
            -- No endless retrying: after a few failures, we wait for the next save load.
            self.recover_tries = (self.recover_tries or 0) + 1
            self.log("VCL|CORE|INTERNAL_ERROR|recover|" .. tostring(err))
        end
    end
    return true
end

-- REQUESTS ----------------------------------------------------------------------------------
-- They return true, "queued" or false, <code>. The final result arrives through sync().

function Core:_refuse()
    if self.readonly then return "readonly" end
    if not self.ready then return "not_ready" end
    if self.job or self.state.pending then return "busy" end
    return nil
end

function Core:buy(id)
    local no = self:_refuse()
    if no then return false, no end
    local e = self.index[id]
    if not e then return false, "unknown" end
    if self.state.owned[id] then return false, "owned" end
    if self.by_parts and self.by_parts(id, e.price) then return false, "by_parts" end     -- (vcl_payments)
    self.job = { kind = "buy", id = id, price = e.price, step = "check", tries = 0 }
    return true, "queued"
end

-- Never more than the price paid: buying then reselling cannot create money. The valuer (vcl_value) may lower it for a
-- neglected home, or raise it for works; never above what this rule gives plus what was really paid in works.
function Core:resale_price(id)
    local p = self.state.owned[id]
    if not p then return nil end
    local e = self.index[id]
    if not e then return p.paid end         -- the home is not in the catalogue any more: the whole price back
    local usual = math.min(p.paid, math.floor(p.paid * math.min(self.resale, 1)))
    if whole(e.resale) then usual = math.min(e.resale, p.paid) end
    if self.valuer then
        local ok, v = pcall(self.valuer, id, usual, p.paid)
        local okS, spent = pcall(self.spent_on or function() return 0 end, id)
        spent = okS and type(spent) == "number" and spent > 0 and math.floor(spent) or 0
        if ok and type(v) == "number" and v == v then return math.max(1, math.min(math.floor(v), usual + spent)) end
    end
    return usual
end

function Core:sell(id)
    local no = self:_refuse()
    if no then return false, no end
    if not self.state.owned[id] then return false, "not_owned" end
    if self.holds[id] then return false, "held" end
    -- Another module keeps something of the player in this home (guard(id) -> what to tell him, or nil).
    local why = self.guard and self.guard(id)
    if why then return false, "guarded", why end
    local amount = self:resale_price(id)
    if amount < 1 then return false, "worthless" end
    self.job = { kind = "sell", id = id, price = amount, step = "check", tries = 0 }
    return true, "queued"
end

function Core:set_locked(id, locked)
    local no = self:_refuse()
    if no then return false, no end
    local p = self.state.owned[id]
    if not p then return false, "not_owned" end
    p.locked = locked and true or false
    self:_save()
    return true, "ok"
end

-- Data attached to an owned property (furnishing, settings): small, textual, independent from one
-- property to the next. They go away with the property on resale. value = nil erases the key.
-- What grows leaves Core.SPARE bytes free. journal = true: part of a payment, or of something already accepted; it may use them.
Core.DATA_VALUE = 512

function Core:set_data(id, key, value, journal)
    local no = self:_refuse()
    if no then return false, no end
    if not self.state.owned[id] then return false, "not_owned" end
    if not clean(key) then return false, "bad_key" end
    if value ~= nil and (type(value) ~= "string" or #value > Core.DATA_VALUE or value:find("[%c]")) then
        return false, "bad_value"
    end
    local s = self.state
    local d = s.data[id] or {}
    local old = d[key]
    if old == value then return true, "ok" end
    d[key] = value
    s.data[id] = next(d) and d or nil
    -- Space is limited: if the save block overflows, we refuse and nothing changes.
    local fits, left = Core.room(s)
    local grows = value ~= nil and #value > #(old or "")
    if not fits or (grows and journal ~= true and left < Core.SPARE) then
        d[key] = old
        s.data[id] = next(d) and d or nil
        return false, "too_large"
    end
    self:_save()
    return true, "ok"
end

-- Data of the whole game (totals, settings): short texts that stay when a property is sold.
-- put_global changes the value in memory only: it is written with the next save (the caller saves something
-- right after). set_global also saves. Both return true, or false and a code.
Core.GLOBAL_VALUE = 120

function Core:put_global(key, value)
    local no = self:_refuse()
    if no then return false, no end
    if not clean(key) then return false, "bad_key" end
    if value ~= nil and (type(value) ~= "string" or #value > Core.GLOBAL_VALUE or value:find("[%c]")) then
        return false, "bad_value"
    end
    local s = self.state
    s.global = s.global or {}
    local old = s.global[key]
    if old == value then return true, "ok" end
    s.global[key] = value
    local fits = Core.encode({ rev = s.rev + 1, owned = s.owned, order = s.order, pending = s.pending,
        ledger = {}, extra = s.extra, data = s.data, global = s.global })
    if not fits then
        s.global[key] = old
        return false, "too_large"
    end
    return true, "ok"
end

function Core:set_global(key, value)
    local ok, code = self:put_global(key, value)
    if not ok then return false, code end
    self:_save()
    return true, "ok"
end

function Core:get_global(key)
    local g = self.state.global
    return g and g[key] or nil
end

function Core:get_data(id, key)
    local d = self.state.owned[id] and self.state.data[id]
    if not d then return nil end
    return d[key]
end

function Core:data_keys(id)
    local out = {}
    local d = self.state.owned[id] and self.state.data[id]
    if d then
        for k in pairs(d) do out[#out + 1] = k end
        table.sort(out)
    end
    return out
end

-- QUERIES -----------------------------------------------------------------------------------

-- A property that joins the catalog while the game runs (a home the player just created). The same checks as at
-- the start; an id already there is refused. Returns true, or false and the first problem.
function Core:add(entry)
    local ok, errors = Core.check_catalog({ entry })
    if not ok then return false, errors[1] end
    if self.index[entry.id] then return false, "duplicate id (" .. entry.id .. ")" end
    self.catalog[#self.catalog + 1] = entry
    self.index[entry.id] = entry
    return true
end

-- The same property with a new definition (its room was resized). The id must already be there.
function Core:replace(entry)
    local ok, errors = Core.check_catalog({ entry })
    if not ok then return false, errors[1] end
    if not self.index[entry.id] then return false, "unknown id" end
    for i, e in ipairs(self.catalog) do
        if type(e) == "table" and e.id == entry.id then self.catalog[i] = entry end
    end
    self.index[entry.id] = entry
    return true
end

-- A property that leaves the catalog. Never one the player owns (he sells it first), nor one in a transaction.
function Core:drop(id)
    if not self.index[id] then return false, "unknown" end
    if self.state.owned[id] then return false, "owned" end
    if self.job and self.job.id == id then return false, "busy" end
    if self.paying and self.paying(id) then return false, "paying" end                    -- (vcl_payments)
    for i, e in ipairs(self.catalog) do
        if type(e) == "table" and e.id == id then
            table.remove(self.catalog, i)
            break
        end
    end
    self.index[id] = nil
    return true
end

function Core:owns(id) return self.state.owned[id] ~= nil end

function Core:can_enter(id) return self.state.owned[id] ~= nil and (self.holds[id] == nil or self.passes[id] ~= nil) end

-- A pass lets the owner into a home that is held, for a reason the tenant knows of: "visit" (to come in, to repair) or
-- "works" (to furnish and change the room as well). Like a hold it is not saved. It never allows a sale.
function Core:set_pass(id, kind)
    self.passes[id] = (kind == "visit" or kind == "works") and kind or nil
end
function Core:pass(id) return self.state.owned[id] and self.passes[id] or nil end
-- May the owner change what is in there (furniture, partitions, materials)?
function Core:can_change(id) return self.state.owned[id] ~= nil and (self.holds[id] == nil or self.passes[id] == "works") end

-- A hold keeps the owner out of a property they still own (a tenant lives there): no entry, no furnishing, no
-- sale. It is not saved: the module that sets it (rentals) sets it again from its own data after each load.
-- reason = nil lifts the hold.
function Core:set_hold(id, reason)
    self.holds[id] = (type(reason) == "string" and reason ~= "") and reason or nil
end

function Core:hold(id)
    if not self.state.owned[id] then return nil end
    return self.holds[id]
end

function Core:owned()
    local out = {}
    for _, id in ipairs(self.state.order) do out[#out + 1] = id end
    return out
end

-- The whole catalog, with the state of each property. Properties that are owned but no longer in the catalog
-- stay listed (and can be resold).
Core.RETIRED = "Not part of this edition: sell it to get back all you paid."
function Core:listings()
    local out, seen = {}, {}
    for _, e in ipairs(self.catalog) do
        if clean(e.id) and not seen[e.id] then
            seen[e.id] = true
            local p = self.state.owned[e.id]
            out[#out + 1] = { id = e.id, name = e.name, price = e.price, entry = e.entry, kind = e.kind,
                district = e.district, building = e.building,
                description = p == nil and e.description and e.for_sale and (e.description .. " " .. e.for_sale) or e.description,
                doors = #doors_of(e), parking = type(e.parking) == "table" and #e.parking or 0,
                owned = p ~= nil, paid = p and p.paid or nil,
                resale = p and self:resale_price(e.id) or nil, locked = p and p.locked or false }
        end
    end
    for _, id in ipairs(self.state.order) do
        if not seen[id] then
            local p = self.state.owned[id]
            out[#out + 1] = { id = id, name = "Former home (" .. id .. ")", description = Core.RETIRED, price = p.paid, owned = true, paid = p.paid, doors = 0, parking = 0,
                resale = self:resale_price(id), locked = p.locked, retired = true }
        end
    end
    return out
end

-- What the other scripts need to know to open a door or not: one row per DOOR
-- of each catalog property, with the state of the property. Published by vcl.luau as the "vcl.access" event.
-- room = the owner's choices for a built room (walls, ceiling, light), kept in this save game; nil until chosen.
-- built: without the homes at doors, which no other script is told of.
-- (asked several times a second for every home: the row of a door is made again only when something in it changed)
function Core:access(built)
    local out = {}
    if not self.ready then return out end
    local rows = self.rows
    if not rows then rows = setmetatable({}, { __mode = "k" }) self.rows = rows end
    for _, e in ipairs(self.catalog) do
        if type(e) == "table" and clean(e.id) and not (built and e.remote) then
            local p = self.state.owned[e.id]
            local held = p ~= nil and self.holds[e.id] or nil
            local locked = p ~= nil and (p.locked or held ~= nil and self.passes[e.id] == nil) or false
            local room = p ~= nil and self:get_data(e.id, "room") or nil
            local many = type(e.doors) == "table" and #e.doors > 0
            for i = 1, many and #e.doors or 1 do
                local d = e.entry
                if many then d = e.doors[i] end
                if point(d) then
                    local r = rows[d]
                    if not (r and r.id == e.id and r.x == d.x and r.y == d.y and r.z == d.z and r.door == d.hash and r.owned == (p ~= nil)
                        and r.locked == locked and r.held == held and r.room == room) then
                        r = { id = e.id, x = d.x, y = d.y, z = d.z, door = d.hash, owned = p ~= nil, locked = locked, held = held, room = room }
                        rows[d] = r
                    end
                    out[#out + 1] = r
                end
            end
        end
    end
    return out
end

-- The parking spots of the owned properties (for a future garage module).
function Core:parking()
    local out = {}
    for _, e in ipairs(self.catalog) do
        if type(e) == "table" and clean(e.id) and self.state.owned[e.id] and type(e.parking) == "table" then
            for i, q in ipairs(e.parking) do
                if point(q) then out[#out + 1] = { id = e.id, slot = i, x = q.x, y = q.y, z = q.z, heading = q.heading } end
            end
        end
    end
    return out
end

-- A line of the history written by another module (T: a rent received). Saved with the module's next write.
function Core:note(kind, id, amount)
    if type(kind) ~= "string" or not kind:match("^%u$") or self.index[id] == nil and not (self.state and self.state.owned[id]) then return false end
    if type(amount) ~= "number" or amount < 0 or amount % 1 ~= 0 then return false end
    self:_note(kind, id, amount)
    return true
end

function Core:history()
    local out = {}
    for i, l in ipairs(self.state.ledger) do out[i] = { kind = l.kind, id = l.id, amount = l.amount, at = l.at } end
    return out
end

return Core
