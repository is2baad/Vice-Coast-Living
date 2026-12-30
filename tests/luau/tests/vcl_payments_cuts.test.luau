-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Payments, sales and collections cut anywhere (vcl_payments): the account, what waits, what is paid and the homes always add up to the same.
local T = require("vise_test")
local P = require("vcl_payments_world")
local world = P.world

local function start(kind)
    local w = world({ money = 2000000 })
    if kind == "first" then return w, function() w.parts:take("villa.a", 1000000) end end
    if kind == "next" then w.parts:take("villa.a", 500000) return w, function() w.parts:take("villa.a", 1000000) end end
    if kind == "last" then
        for _ = 1, 3 do w.money = 2000000 w.parts:take("villa.a", 1000000) end
        w.money = 2000000
        return w, function() w.parts:take("villa.a", 1250000) end
    end
    if kind == "cancel" then w.parts:take("villa.a", 1000000) w.money = 1500000 return w, function() w.parts:cancel("villa.a") w.run(5) end end
    if kind == "collect" then w.pay:wait_more(1700000) w.money = 900000 return w, function() w.parts:collect() end end
    w.buy("t.top")
    if kind == "sale" then w.money = 1500000 return w, function() w.core:sell("t.top") w.run(5) end end
    if kind == "sale_fits" then return w, function() w.core:sell("t.top") w.run(5) end end
end
local KINDS = { "first", "next", "last", "cancel", "collect", "sale", "sale_fits" }

T.test("the game stops after any writing and any movement of money: nothing lost, nothing made, nothing left open", function()
    for _, kind in ipairs(KINDS) do
        local w, act = start(kind)
        local want = w.total()
        local cuts = w.cuts(act)
        T.equal(w.total(), want, kind .. ", not cut")
        T.truthy(#cuts >= 4, kind .. " " .. #cuts)
        for i, s in ipairs(cuts) do
            w.back(s).again()
            local at = kind .. ", cut " .. i .. " after " .. s.what
            T.equal(w.total(), want, at)
            T.equal(w.quiet(), true, at)
            w.back(s).run(120)
            w.again()
            T.equal(w.total(), want, at .. ", loaded twice")
        end
    end
end)

T.test("the same cuts, the disk refusing any one writing before", function()
    for _, kind in ipairs(KINDS) do
        for refused = 1, 5 do
            T.wait(1)
            local w, act = start(kind)
            local want, n = w.total(), 0
            w.refuse = function() n = n + 1 return n == refused end
            local cuts = w.cuts(act)
            w.refuse = function() return false end
            w.run(60)
            T.equal(w.total(), want, kind .. ", writing " .. refused .. " refused")
            for i, s in ipairs(cuts) do
                w.back(s).again()
                T.equal(w.total(), want, kind .. ", writing " .. refused .. " refused, cut " .. i .. " after " .. s.what)
                T.equal(w.quiet(), true)
            end
        end
    end
end)

T.test("cut, then another balance (the other character, money earned meanwhile): nothing is guessed, the player says it", function()
    local asked = 0
    for _, kind in ipairs({ "first", "next", "last", "cancel", "collect" }) do
        local w, act = start(kind)
        local want = w.total()
        local cuts = w.cuts(act)
        for i, s in ipairs(cuts) do
            w.back(s)
            w.money, w.cap = w.money + 12345, w.cap + 12345
            w.run(120)
            if w.pay:to_verify() then
                asked = asked + 1
                T.equal(select(2, w.parts:take("t.big", 250000)), "verify_first")
                T.equal(select(2, w.parts:collect()), "verify_first")
                T.equal(w.pay:resolve(w.moved == true), true)
                w.run(3)
            end
            T.equal(w.total(), want + 12345, kind .. ", cut " .. i .. " after " .. s.what)
            T.equal(w.quiet(), true)
        end
    end
    T.truthy(asked >= 8, "asked " .. asked)
end)

T.test("200 evenings of purchases, payments, cancels, sales and collections, cut at any call, with older saves loaded: always the same sum", function()
    local n = { stops = 0, back = 0, asked = 0, yours = 0, cancelled = 0, kept = 0, given = 0, paid = 0, refused = 0 }
    for evening = 1, 200 do
        T.wait(1)
        local seed = evening * 7919 + 13
        local function rnd(k) seed = (seed * 16807) % 2147483647 return seed % k + 1 end
        local w = world({ money = 1200000 })
        local want, dead, calm, old = w.total(), false, true, {}
        local function stops() if not calm and not dead and rnd(40) == 1 then dead = true n.stops = n.stops + 1 end if dead then error("the game stops") end end
        w.before = function(what)
            stops()
            w.says = not calm and rnd(12) == 1 and what ~= "save" and -1 or nil
        end
        w.refuse = function() return not calm and rnd(10) == 1 end
        w.after = function()
            old[#old + 1] = { disk = w.disk, money = w.money, moved = w.moved, want = want }
            stops()
        end
        local function step(fn) if not dead then pcall(fn) end end
        local function again()          -- a load: what was cut is settled, by the balance or by him
            dead, calm = false, true
            if w.again() then n.asked = n.asked + 1 end
        end
        for turn = 1, 40 do
            local id, what = P.IDS[rnd(#P.IDS)], rnd(10)
            calm = false
            if what <= 4 then
                local e, left = w.core.index[id], nil
                left = e.price - (w.parts:paid(id) or 0)
                local sums = { 250000, 500000, 1000000, left }
                step(function()
                    if w.parts:by_parts(id, e.price) then
                        local ok, how = w.parts:take(id, left <= w.money and rnd(4) > 1 and left or sums[rnd(4)])
                        if ok then n.paid = n.paid + 1 if how == "yours" then n.yours = n.yours + 1 end else n.refused = n.refused + 1 end
                    else w.core:buy(id) end
                end)
            elseif what == 5 and rnd(2) == 1 then step(function() if w.parts:cancel(id) then n.cancelled = n.cancelled + 1 end end)
            elseif what <= 7 then step(function() w.core:sell(id) end)
            elseif what == 8 then step(function() if w.parts:collect() then n.given = n.given + 1 end end) end
            for _ = 1, 6 do step(w.tick) end
            if w.result and w.result.code == "kept" then n.kept = n.kept + 1 w.result = nil end
            calm = true
            if dead then
                -- Sometimes money came in before he plays again ; not while Core itself has a purchase or a sale to settle.
                dead = false
                if rnd(3) == 1 and not string.find(w.disk or "", "\n[XY]|") then
                    local more = math.min(rnd(300000), w.cap - w.money)
                    w.money, want = w.money + more, want + more
                end
                again()
            elseif #old > 0 and rnd(12) == 1 then
                local s = old[rnd(#old)]
                w.disk, w.money, w.moved, want = s.disk, s.money, s.moved, s.want
                n.back = n.back + 1
                again()
            else
                w.run(35)
                if w.quiet() then local more = math.min(rnd(1500000), w.cap - w.money) w.money, want = w.money + more, want + more end
            end
            T.truthy(w.quiet(), "evening " .. evening .. ", turn " .. turn .. ": something is left open\n" .. tostring(w.disk))
            if w.total() ~= want then error(string.format("evening %d, turn %d: %d instead of %d\n%s", evening, turn, w.total(), want, table.concat(w.log, "\n", math.max(1, #w.log - 25)))) end
            T.truthy(w.money <= w.cap and w.money >= 0 and #(w.disk or "") <= 4096)
        end
    end
    local said = {}
    for k, v in pairs(n) do said[#said + 1] = k .. "=" .. v end
    table.sort(said)
    vise.log("VCL|TEST|EVENINGS|" .. table.concat(said, " "))
    for k, v in pairs(n) do T.truthy(v >= 10, k .. " only " .. v .. ": " .. table.concat(said, " ")) end
end)
