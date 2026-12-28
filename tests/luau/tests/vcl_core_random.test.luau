-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Purchases and sales while everything goes wrong: the bank does not answer, pays in part or raises, the save is refused,
-- the game stops at any call. The account always tells the same story as the list of homes.
local T = require("vise_test")
local Core = require("vcl_core")

local PRICE = { ["t.a"] = 100000, ["t.b"] = 45000, ["t.c"] = 250000 }
local IDS = { "t.a", "t.b", "t.c" }
local function catalog()
    local list = {}
    for i, id in ipairs(IDS) do
        list[i] = { id = id, name = "Home " .. i, price = PRICE[id], doors = { { x = i * 500, y = 0, z = 10, heading = 0 } }, entry = { x = i * 500, y = 0, z = 10 }, x = i * 500, y = 0, z = 10 }
    end
    return list
end
local STOP = "the game stops"

local function world(seed, calm)
    local w = { money = 400000, cap = 700000, disk = nil, gen = 1, seed = seed, trouble = true, log = {} }
    local function rnd(n) w.seed = (w.seed * 16807) % 2147483647 return w.seed % n + 1 end
    w.rnd = rnd
    -- Before or after the call does its work, the game may stop: nothing after that is run (see step).
    local function stops() if w.trouble and not w.dead and rnd(calm) == 1 then w.dead = true end if w.dead then error(STOP) end end
    w.bank = {
        balance = function() stops() if w.trouble and rnd(9) == 1 then return -1 end return w.money end,
        room = function() stops() if w.trouble and rnd(9) == 1 then return -1 end return w.cap - w.money end,
        debit = function(n) stops()
            if w.trouble and rnd(6) == 1 then return -1 end
            if w.money < n then return 0 end
            w.money = w.money - n
            stops()
            return n
        end,
        credit = function(n) stops()
            if w.trouble and rnd(6) == 1 then return -1 end
            local got = math.min(n, w.cap - w.money)
            w.money = w.money + got
            stops()
            return got
        end,
    }
    w.store = {
        load = function() return w.gen, w.disk end,
        save = function(_, text) stops()
            if w.trouble and rnd(5) == 1 then return false end
            w.disk = text
            stops()
            return true
        end,
    }
    function w.start()
        w.dead = false
        w.core = Core.new({ catalog = catalog(), bank = w.bank, store = w.store, clock = function() return 1000 end, log = function(s) w.log[#w.log + 1] = s end })
    end
    -- Core catches what its ports raise ; a game that stopped runs nothing more, so what it did after that is thrown away.
    function w.step(fn)
        if w.dead then return end
        pcall(fn)
    end
    return w
end

T.test("a thousand games stopped at any moment: never the home and the money, never neither", function()
    local bought, sold, stopped, recovered = 0, 0, 0, 0
    for game = 1, 1000 do
        if game % 4 == 0 then T.wait(1) end
        local w = world(game * 7919 + 13, 25)
        w.start()
        local spent = 0         -- what the homes owned cost, and what the sales lost
        for _ = 1, 40 do
            local id = IDS[w.rnd(3)]
            local what = w.rnd(5)
            w.step(function() if what == 1 then w.core:buy(id) elseif what == 2 then w.core:sell(id) end w.core:sync(0.5) end)
            if w.dead then stopped = stopped + 1 w.start() end
        end
        w.trouble = false
        for _ = 1, 60 do w.core:sync(0.5) end
        T.truthy(w.core.ready and w.core.job == nil and w.core.state.pending == nil, "game " .. game .. " at rest")
        -- The ledger is kept with the homes: the account must be the start, less the purchases, plus the sales.
        local want = 400000
        for _, l in ipairs(w.core.state.ledger) do
            if l.kind == "B" or l.kind == "R" then want = want - l.amount bought = bought + 1 else want = want + l.amount sold = sold + 1 end
            if l.kind == "R" or l.kind == "V" then recovered = recovered + 1 end
        end
        T.truthy(want == w.money, string.format("game %d: %d on the account, %d in the ledger: %s", game, w.money, want, table.concat(w.log, "\n")))
        for _, id in ipairs(IDS) do
            local n = 0
            for _, l in ipairs(w.core.state.ledger) do if l.id == id then n = n + ((l.kind == "B" or l.kind == "R") and 1 or -1) end end
            T.equal(n, w.core.state.owned[id] and 1 or 0)
        end
        if w.disk then T.equal(Core.encode(Core.decode(w.disk)), w.disk) end
    end
    T.truthy(bought > 500 and sold > 200 and stopped > 500 and recovered > 20, string.format("%d %d %d %d", bought, sold, stopped, recovered))
end)

T.test("a save block cut or altered anywhere is read or refused, never raises, and a refused one is not written over", function()
    local w = world(5, 1000000)
    w.trouble = false
    w.start()
    w.core:sync(0.5)
    for _, id in ipairs(IDS) do w.core:buy(id) for _ = 1, 4 do w.core:sync(0.5) end end
    w.core:set_data("t.b", "k", "some|text")
    local whole = w.disk
    for i = 0, #whole do
        if i % 20 == 0 then T.wait(1) end
        for _, text in ipairs({ string.sub(whole, 1, i), string.sub(whole, 1, i) .. "\0" .. string.sub(whole, i + 2), string.sub(whole, 1, i) .. "9" .. string.sub(whole, i + 1) }) do
            local ok, s, why = pcall(Core.decode, text)
            T.truthy(ok and (s ~= nil or type(why) == "string"), "at " .. i)
            if s == nil then
                w.disk = text
                w.start()
                for _ = 1, 3 do w.core:sync(0.5) end
                w.core:buy("t.a")
                w.core:sync(0.5)
                T.truthy(w.disk == text, "left as it is, at " .. i)
            end
        end
    end
end)
