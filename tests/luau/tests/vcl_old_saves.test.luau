-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Saves written before tickets, candidates, job numbers, remembered visits and curt messages: every text of a home as it
-- was then, read by the modules of today. Nothing is lost, nothing is paid twice, nobody becomes somebody else.
local T = require("vise_test")
local W = require("vcl_life_world")
local world, A, BASIN = W.world, W.A, W.BASIN

-- A rented home whose tenant is known, then the texts of an older version put in its place, and a new start.
local function older(texts, core)
    local w = world()
    w.thing(A, BASIN, -2, 5)
    w.buy(A)
    w.let(A)
    w.life.incidents.next_in = 1e9
    w.run(20, 1)
    local r = w.life.tenants.homes[A]
    w.who = r.person.name
    for k, v in pairs(texts(r)) do T.truthy(w.life.store:set(A, k, v), k) end
    T.truthy(w.life.store:flush())
    for k, v in pairs(core or {}) do T.truthy(w.core:set_data(A, k, v)) end
    w.start()
    w.run(3)
    return w
end
-- seed;index;base are his own ; the rest is of the older save.
local function ten(r, rest) return "1;" .. r.seed .. ";" .. r.index .. ";" .. r.base .. ";" .. rest end

T.test("the tenant, his request, his messages and the works of the home", function()
    local w = older(function(r)
        return { ten = ten(r, "61;55;20;0;50;40;3;0;0;0;0;w2.l1;r;0;0;" .. r.day), req = "1;3;1;2;40;60;0;30;o;0;0;0;-;0;0;0;0;0",
            hist = "0o0,0w1,0m1.4700*", imp = "floor=5000,spent=9000,walls=4000", cond = "900,900,900,700,900,900" }
    end)
    local t = w.life.tenants:get(A)
    T.equal(t.person.name, w.who)
    T.equal(t.trust, 61)
    T.equal(t.anger, 20)
    T.equal(w.life.tenants:wish(A).title, "White walls")
    T.equal(#w.life.tenants:inbox(), 2, "the request and the message that was not read")
    T.equal(w.life.value:works(A).counted, 9000)
    T.equal(w.life.upkeep:state(A).plumbing, 90)
    w.faults()
end)

T.test("a conflict that was being paid, a job that was being paid: paid, as the version of then had it ; no bill, no debit", function()
    local w = older(function(r)
        return { ten = ten(r, "50;50;50;20;50;40;4;1;0;0;0;-;r;0;0;" .. r.day), con = "1;2;1;6;r;0;-;4", job = "a=1,k=sofa,m=piece,p=1400" }
    end)
    local money = w.money
    T.equal(w.life.tenants:conflict(A), nil, "settled")
    local j = w.life.letting:job(A)
    T.truthy(j ~= nil and j.want == "sofa" and not j.waiting and j.paid == 1400, "the piece is his")
    w.run(30, 1)
    T.equal(w.money, money)
    w.faults()
end)

T.test("an incident of the first version, and a new one after it", function()
    local w = older(function() return {} end, { inc = "1;7;tap;open;80;220;0;0;0;0" })
    local i = w.life.incidents:list()[1]
    T.truthy(i ~= nil and i.type == "tap" and i.pro <= 220, "read, never dearer than it was said")
    local before = w.money
    T.truthy(w.life.incidents:repair(A, "contractor"))
    T.equal(before - w.money, i.pro)
    w.faults()
end)
