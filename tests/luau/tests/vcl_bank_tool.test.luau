-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- "Bank" test tool: one request = one movement, whatever happens.
local T = require("vise_test")
local Tool = require("vcl_bank_tool")

local function world(money, cap)
    local w = { money = money, cap = cap or 2000000, debits = 0, credits = 0, busy = 0, logs = {}, said = {}, boom = false }
    w.bank = {
        balance = function() return w.money end,
        room = function() return w.cap - w.money end,
        debit = function(n)
            if w.busy > 0 then w.busy = w.busy - 1 return -1 end
            if n > w.money then return 0 end
            w.money = w.money - n w.debits = w.debits + 1 return n
        end,
        credit = function(n)
            if w.busy > 0 then w.busy = w.busy - 1 return -1 end
            local fit = math.min(n, w.cap - w.money)
            w.money = w.money + fit w.credits = w.credits + 1 return fit
        end,
    }
    w.tool = Tool.new(w.bank, function(s) table.insert(w.logs, s) end,
        function(s) table.insert(w.said, s) if w.boom then error("display is down") end end)
    return w
end
local function run(w, n) for _ = 1, n or 20 do pcall(w.tool.tick, w.tool) end end

T.test("withdrawal: a single debit, even after many ticks", function()
    local w = world(2000000)
    T.truthy(w.tool:ask("debit", 200000))
    run(w, 50)
    T.equal(w.money, 1800000) T.equal(w.debits, 1)
    T.equal(w.logs[1], "VCL|TOOL|debit|asked=200000|done=200000")
end)

T.test("display down: still a single debit", function()
    local w = world(2000000)
    w.boom = true
    w.tool:ask("debit", 500000)
    run(w, 50)
    T.equal(w.money, 1500000) T.equal(w.debits, 1)
end)

T.test("bank busy then ready: a single debit", function()
    local w = world(1000000)
    w.busy = 5
    w.tool:ask("debit", 50000)
    run(w, 30)
    T.equal(w.money, 950000) T.equal(w.debits, 1)
end)

T.test("bank busy forever: nothing moves and the queue empties", function()
    local w = world(1000000)
    w.busy = 100000
    w.tool:ask("debit", 50000)
    run(w, Tool.TRIES + 5)
    T.equal(w.money, 1000000) T.equal(w.tool.job, nil)
end)

T.test("withdrawal larger than the balance: refused, nothing moves", function()
    local w = world(10000)
    w.tool:ask("debit", 50000)
    run(w)
    T.equal(w.money, 10000) T.equal(w.debits, 0)
end)

T.test("deposit at the cap: only what fits, once only", function()
    local w = world(1900000)
    w.tool:ask("credit", 500000)
    run(w, 50)
    T.equal(w.money, 2000000) T.equal(w.credits, 1)
end)

T.test("no two requests at once, no nonsense amount", function()
    local w = world(1000000)
    T.truthy(w.tool:ask("debit", 50000))
    T.truthy(not w.tool:ask("debit", 50000))
    run(w)
    T.truthy(not w.tool:ask("debit", -5))
    T.truthy(not w.tool:ask("debit", 1.5))
    T.truthy(not w.tool:ask("theft", 100))
    T.equal(w.money, 950000)
end)

T.test("amounts are readable", function() T.equal(Tool.money(1000000), "1 000 000 $") end)
