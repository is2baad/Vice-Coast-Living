-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL: "Bank" test tool (requested by the project owner, 2026-12-23). Withdraws or deposits a chosen amount on BuckMe,
-- from the menu, through the game's own transactions. Used for trials (making room under the cap, etc.).
-- Golden rule, learned on 2026-12-23: ONE request = ONE movement. The operation is removed from the queue as soon
-- as the bank has answered, before any display; we only ask again if the bank says "not now" (-1).

local Tool = {}
Tool.__index = Tool
Tool.AMOUNTS = { 50000, 200000, 500000, 1000000 }
Tool.TRIES = 180

local function money(n)
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1 "):reverse():gsub("^ ", "")
    return out .. " $"
end
Tool.money = money

-- bank: { balance(), room(), debit(n), credit(n) }, each returns an integer, -1 = "not now".
function Tool.new(bank, log, notify)
    local function safe(name)
        return function(n)
            local ok, v = pcall(bank[name], n)
            if ok and type(v) == "number" then return v end
            return -1
        end
    end
    return setmetatable({
        bank = { balance = safe("balance"), room = safe("room"), debit = safe("debit"), credit = safe("credit") },
        log = function(s) if log then pcall(log, s) end end,
        notify = function(s) if notify then pcall(notify, s) end end,
        job = nil, moves = 0,
    }, Tool)
end

-- kind: "debit" or "credit". Returns true if the request is accepted, false + reason otherwise.
function Tool:ask(kind, amount)
    if self.job then return false, "busy" end
    if (kind ~= "debit" and kind ~= "credit") or type(amount) ~= "number" or amount <= 0 or amount ~= math.floor(amount) then
        return false, "bad_request"
    end
    self.job = { kind = kind, amount = amount, tries = 0 }
    return true
end

function Tool:tick()
    local job = self.job
    if not job then return end
    local got = self.bank[job.kind](job.amount)
    if got == -1 then
        job.tries = job.tries + 1
        if job.tries >= Tool.TRIES then
            self.job = nil
            self.log("VCL|TOOL|" .. job.kind .. "|asked=" .. job.amount .. "|done=0|bank busy")
            self.notify("Bank busy: nothing moved.")
        end
        return
    end
    self.job = nil -- the bank has answered: we will not ask it again for this request
    if got < 0 then got = 0 end
    if got > 0 then self.moves = self.moves + 1 end
    self.log("VCL|TOOL|" .. job.kind .. "|asked=" .. job.amount .. "|done=" .. got)
    if job.kind == "debit" then
        self.notify(got > 0 and (money(got) .. " taken from BuckMe.") or "Withdrawal refused: BuckMe does not hold that much. Nothing moved.")
    else
        self.notify(got >= job.amount and (money(got) .. " added to BuckMe.")
            or got > 0 and (money(got) .. " added: BuckMe is at its cap.")
            or "Deposit refused: BuckMe is full. Nothing moved.")
    end
end

-- The rows to add to the VCL menu.
function Tool:rows(UI)
    local function list(kind, verb)
        local rows = {}
        for _, a in ipairs(Tool.AMOUNTS) do
            rows[#rows + 1] = UI.action(verb .. " " .. money(a), function()
                UI.confirm(verb .. " " .. money(a) .. " ?", "Test tool: the money " ..
                    (kind == "debit" and "vanishes from BuckMe." or "is added to BuckMe."), function(yes)
                    if not yes then return end
                    local ok = self:ask(kind, a)
                    if not ok then UI.notify("Another operation is still running.") end
                    UI.close_all()
                end)
            end)
        end
        return rows
    end
    local balance = self.bank.balance()
    local rows = { UI.info("BuckMe", balance >= 0 and money(balance) or "unavailable") }
    for _, r in ipairs(list("debit", "Withdraw")) do rows[#rows + 1] = r end
    for _, r in ipairs(list("credit", "Deposit")) do rows[#rows + 1] = r end
    return { UI.submenu("Bank (test tool)", UI.menu("Bank (test tool)", rows)) }
end

return Tool
