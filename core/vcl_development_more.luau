-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_development that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local Core = require("vcl_core")
local Finish = require("vcl_finishes")
local Architect = require("vcl_architect")
local D = require("vcl_development")
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local own = require("vcl_development")._own
local whole, num, money, walls_text, idle, write, balance_of, forget, spent = own.whole, own.num, own.money, own.walls_text, own.idle, own.write, own.balance_of, own.forget, own.spent
local name_of, settle, billed = own.name_of, own.settle, own.billed
local Page = {}

-- WORKS: kept with the home ----------------------------------------------------------------------------------
-- 1|number|state|left|total|cost|paying|before|due|w|d|finish|windows|partition|door|walls|check
-- left, total: hundredths of a day. finish: "walls,floor,ceiling,light", "-" for what stays. windows: empty = they stay,
-- "0" = taken away. check: over all that is before it, so that a damaged amount is never paid back.
-- State:  paying   the debit was asked, the answer is not written
--         active   paid, under way            ready    done, waiting to be put in the home
--         refund   cancelled, `due` is still to be paid back      backing  that credit was asked, no answer written
--         unsure / unsure_back                an interrupted debit / credit the player has to settle
local STATE = { paying = true, active = true, ready = true, refund = true, backing = true, unsure = true, unsure_back = true }
local function checksum(text)
    local s = 7
    for i = 1, #text do s = (s * 31 + text:byte(i)) % 1000003 end
    return s
end
function Page.encode_job(j)
    local c, f = j.change, nil
    if c.finish then
        f = {}
        for i, k in ipairs(Finish.KINDS) do f[i] = c.finish[k] or "-" end
    end
    local function n(v) return string.format("%d", v) end
    local text = table.concat({ "1", n(j.uid), j.state, n(max(0, ceil(j.left * 100))), n(ceil(j.total * 100)), n(j.cost), n(j.paying), n(j.before), n(j.due),
        c.w and string.format("%g", c.w) or "", c.d and string.format("%g", c.d) or "", f and table.concat(f, ",") or "",
        c.windows == "" and "0" or c.windows or "", c.partition or "", c.door or "", walls_text(c.walls) or "" }, "|")
    return text .. "|" .. checksum(text)
end
function Page.decode_job(text)
    if type(text) ~= "string" or #text > Core.DATA_VALUE then return nil, "damaged" end
    local body, check = text:match("^(.*)|(%d+)$")
    if not body or tonumber(check) ~= checksum(body) then return nil, "damaged" end
    local p = {}
    for piece in (body .. "|"):gmatch("([^|]*)|") do p[#p + 1] = piece end
    if #p ~= 16 or p[1] ~= "1" or not STATE[p[3]] then return nil, "damaged" end
    local v = {}
    for _, i in ipairs({ 2, 4, 5, 6, 7, 8, 9 }) do
        v[i] = tonumber(p[i])
        if not whole(v[i]) then return nil, "damaged" end
    end
    local j = { uid = v[2], state = p[3], left = v[4] / 100, total = v[5] / 100, cost = v[6], paying = v[7], before = v[8], due = v[9] }
    if j.cost < 1 or j.total <= 0 or j.total > D.MAX_DAYS or j.left > j.total or j.paying > j.cost or j.due > j.cost
        or j.state == "paying" and j.paying ~= j.cost or (j.state == "backing" or j.state == "unsure_back") and j.paying < 1
        or j.state == "refund" and j.due < 1 then
        return nil, "damaged"
    end
    local raw = { w = tonumber(p[10]), d = tonumber(p[11]), partition = p[14] ~= "" and p[14] or nil, door = p[15] ~= "" and p[15] or nil }
    if p[12] ~= "" then
        raw.finish = {}
        local i = 0
        for id in p[12]:gmatch("[^,]+") do
            i = i + 1
            if i > #Finish.KINDS then return nil, "damaged" end
            if id ~= "-" then raw.finish[Finish.KINDS[i]] = id end
        end
    end
    if p[13] ~= "" then raw.windows = p[13] == "0" and "" or p[13] end
    if p[16] == "0" then
        raw.walls = {}
    elseif p[16] ~= "" then
        local ok, doc = pcall(Architect.decode, "x\t" .. p[16])
        if not ok or not doc then return nil, "damaged" end
        raw.walls = doc.props.x.walls
    end
    j.change = D.change(raw)
    if not j.change then return nil, "damaged" end
    return j
end
-- { name, change, cost, days, lines, level, score, gain } of every ready-made change, and true once the list is complete.
function Page.offers(self, id)
    local k = self.known[id]
    if not k then return {}, false end
    if k.at <= #k.ideas then self.first, self.looked = self.first or id, D.LOOKED end
    local out = {}
    for i, o in ipairs(k.offers) do
        local lines = {}
        for cost, what in string.gmatch(o.lines, "([^|\n]+)|([^\n]*)") do lines[#lines + 1] = { what = what, cost = tonumber(cost) } end
        out[i] = billed(self, { name = o.name, change = o.change, cost = o.cost, days = o.days, lines = lines, level = o.level,
            score = o.score, gain = o.gain })
    end
    return out, k.at > #k.ideas
end
function Page.job(self, id)
    local j = self.jobs[id]
    if not j or j.drop then return nil end
    return { id = id, uid = j.uid, state = j.state, name = D.describe(j.change), cost = j.cost, due = j.due, paying = j.paying,
        left = j.left, total = j.total, done = floor(100 * (1 - j.left / j.total) + 0.5), refused = j.refused, change = j.change }
end
function Page.list(self)
    local out = {}
    for id in pairs(self.jobs) do out[#out + 1] = self:job(id) end
    table.sort(out, function(a, b) return a.uid < b.uid or a.uid == b.uid and a.id < b.id end)
    return out
end
-- Gives money back: `due` through the journal. Returns what the bank took.
local function pay_back(self, id, j)
    local amount, before = j.due, balance_of(self)
    j.state, j.paying, j.due, j.before = "backing", amount, 0, before > 0 and before or 0
    if not write(self, id, j) then              -- nothing is asked of the bank until the intent is on disk
        j.state, j.paying, j.due, j.before, j.wait = "refund", 0, amount, 0, D.RETRY
        write(self, id, j)
        return 0
    end
    local ok, got = pcall(self.core.bank.credit, amount)
    got = ok and num(got) and max(0, min(amount, got)) or 0
    j.paying, j.before = 0, 0
    if got > 0 then
        spent(self, id, got, "U")
        self.log("VCL|DEV|REFUND|" .. id .. "#" .. j.uid .. "|" .. got .. "|waiting=" .. (amount - got))
    end
    if got < amount then
        j.state, j.due, j.wait = "refund", amount - got, D.RETRY
        write(self, id, j)
    else
        forget(self, id)
    end
    return got
end
Page.pay_back = pay_back
-- What cancelling would give back now: a share of what is left to do; everything when the home refused the works.
function Page.refund_of(self, id)
    local j = self.jobs[id]
    if not j or j.state ~= "active" and j.state ~= "ready" then return nil end
    if j.refused then return j.cost end
    return min(j.cost, floor(j.cost * D.CANCEL * max(0, j.left) / j.total))
end
-- What to add to the question before a sale, or nil: works that are paid for go with the home.
function Page.warning(self, id)
    local j = self:job(id)
    if not j then return nil end
    if j.state == "refund" then return "A refund of " .. money(j.due or 0) .. " for works here still waits: it is paid to you all the same." end
    if j.state == "unsure" or j.state == "unsure_back" then
        return "A payment for works here is still to be checked: do that first, it is forgotten with the sale."
    end
    return "The works under way (" .. money(j.cost) .. ") are lost with the sale. Cancel them first to get a part back."
end
-- The player's answer about an interrupted payment. moved = true: BuckMe shows it. Returns true, or false and a code.
function Page.resolve(self, id, moved)
    if not idle(self) then return false, "not_ready" end
    local j = self.jobs[id]
    if not j or j.state ~= "unsure" and j.state ~= "unsure_back" then return false, "none" end
    local debit = j.state == "unsure"
    self.log("VCL|DEV|VERIFIED|" .. id .. "#" .. j.uid .. "|" .. (debit and "debit" or "credit") .. "|moved=" .. tostring(moved == true))
    if debit and moved then
        j.state, j.paying, j.before = "active", 0, 0
        spent(self, id, j.cost, "W")
        write(self, id, j)
    elseif not debit and not moved then
        j.state, j.due, j.paying, j.before, j.wait = "refund", j.paying, 0, 0, 0      -- asked again by the normal path
        write(self, id, j)
    else
        if not debit then spent(self, id, j.paying, "U") end
        forget(self, id)
    end
    return true
end
-- Throws away a record of works that cannot be read. No money moves.
function Page.clear(self, id)
    if not idle(self) then return false, "not_ready" end
    if not self.damaged[id] then return false, "none" end
    self.damaged[id] = nil
    write(self, id, nil)
    self.log("VCL|DEV|CLEARED|" .. id)
    return true
end
local function work(self, id, j, dt, days)
    if j.asked then                             -- the bank did not answer when the save was read
        j.asked = j.asked + (num(dt) and dt or 0)
        local bal = balance_of(self)
        if bal < 0 and j.asked < D.ASK then return end
        settle(self, id, j, bal)
    end
    if j.wait and j.wait > 0 then j.wait = j.wait - (num(dt) and dt or 0) end
    if j.drop then
        if idle(self) then forget(self, id) end
        return
    end
    if j.state == "active" then
        local before = j.left
        j.left = max(0, j.left - days)
        if j.left <= 0 then
            j.state, j.dirty = "ready", true
        elseif ceil(j.left) ~= ceil(before) then
            j.dirty = true                      -- written once a day: a reload loses one day of works at most
        end
    end
    if j.state == "ready" and (j.wait or 0) <= 0 and idle(self) then
        local ok, done, code = false, false, "no_port"
        if self.apply then ok, done, code = pcall(self.apply, id, j.change) end
        if ok and done == true then
            self.log("VCL|DEV|DONE|" .. id .. "#" .. j.uid .. "|" .. D.describe(j.change))
            -- Told before the job is forgotten: cut in between, it is told again, and those who listen take that.
            if self.on_done then
                local okD, errD = pcall(self.on_done, id, j.change, j.cost)
                if not okD then self.log("VCL|DEV|ERROR|on_done|" .. tostring(errD)) end
            end
            -- Counted in the same write as the end of the job.
            if self.rentals and self.rentals.count_money then self.rentals:count_money(0, j.cost) end
            forget(self, id)
            self.fresh = self.fresh + 1
            self.notify("Works finished at " .. name_of(self, id) .. ": " .. D.describe(j.change) .. ".")
            return
        end
        j.wait = D.RETRY
        code = ok and code or (self.apply and done) or code
        if not (ok and code == "later") then
            if not j.refused then self.log("VCL|DEV|REFUSED|" .. id .. "#" .. j.uid .. "|" .. tostring(code)) end
            j.refused = tostring(code)
        end
        if not j.told then
            j.told = true
            self.fresh = self.fresh + 1
            self.notify(name_of(self, id) .. (j.refused and ": the works cannot be finished. Cancel them for a full refund."
                or ": the works are done. They show once the home is empty."))
        end
    end
    if j.state == "refund" and (j.wait or 0) <= 0 and idle(self) then
        pay_back(self, id, j)
        return
    end
    if j.dirty and idle(self) then write(self, id, j) end
end
Page.work = work

return require("vcl_memory").page("vcl_development_more", Page)
