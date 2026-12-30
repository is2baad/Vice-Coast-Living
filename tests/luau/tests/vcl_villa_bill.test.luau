-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The bill of the works of a villa (vcl_villa_homes): ordered while he is there, paid in parts, given back, cut in the middle. No game.
local T = require("vise_test")
local Desk = require("vcl_villa_desk")
local Plan, drawn = Desk.Plan, Desk.drawn

local function send(s, text, id) s.box.vcl_villa_plans = { mode = "trial", plans = { [id or s.id] = text } } s.script() s.run(200, true) return s.box.vcl_villa_plans_status[id or s.id] end
local function number(text) return string.match(text, "%d+$") end
-- The quote of a plan, once it was looked at.
local function quote(s, n)
    for _ = 1, 100 do
        local q = s.homes():quote(s.id, n)
        if q then return q end
        s.run(1)
    end
    error("never read")
end
local function mine(o)
    o = o or {}
    o.pay = true
    local s = Desk.studio(o)
    s.g.own(s.id)
    s.run(4)
    return s
end
local function bigger(name) return drawn(function(p) p.name = name or "Bigger" table.insert(p.slabs, { 0, 1, 2, 7, 7, "f" }) p.pool = { x = 0, y = 24, w = 13, d = 6 } end) end

T.test("he is at home when he orders: the house changes once he has left, and not before", function()
    local s = mine()
    local text = bigger()
    send(s, text) quote(s, number(text))
    s.me[1], s.me[2] = 215, 112
    local ok, said = s.homes():order(s.id, number(text))
    T.truthy(ok) T.truthy(string.find(said, "when you leave the plot", 1, true))
    s.run(8)
    T.equal(s.row().plan, s.row().ready)
    T.equal(s.box.vcl_villa_plans_status[s.id], "waiting|you are there")
    s.me[2] = -300
    s.run(8)
    T.equal(Plan.encode(s.row().plan), text)
end)

T.test("works dearer than BuckMe holds are paid ahead in parts ; the money comes back when he changes his mind", function()
    local s = mine()
    local text = bigger()
    send(s, text)
    local q, h = quote(s, number(text)), s.homes()
    s.g.money = 100000
    local ok, no = h:order(s.id, number(text))
    T.equal(ok, false) T.truthy(no ~= nil)
    T.equal(s.g.money, 100000)
    T.truthy(h:pay(s.id, 60000))
    T.equal(s.g.money, 40000)
    T.equal(quote(s, number(text)).due, q.cost - 60000)
    T.truthy(string.find(h:keeps(s.id), "$60,000 ahead", 1, true))
    s.script() s.run(4) h = s.homes()
    T.equal(h:_record(s.id).ahead, 60000)
    T.equal(h:give_back(s.id), 60000)
    T.equal(s.g.pay:waiting(), 60000)
    T.equal(h:_record(s.id).ahead, 0) T.equal(h:give_back(s.id), nil) T.equal(h:keeps(s.id), nil)
end)

T.test("the game stops in the middle of a payment, at any point: the money is there once, on BuckMe or in the works", function()
    for stop = 1, 6 do
        local s = mine()
        s.run(1)
        local n, snap, money = 0, nil, s.g.money
        s.g.tap = function() n = n + 1 if n == stop then snap = s.g.snapshot() end end
        T.truthy(s.homes():pay(s.id, 60000))
        s.g.tap = nil
        if snap then
            s.g.blocks, s.g.money = snap.blocks, snap.money
            s.script() s.g.run(2) s.run(6)
            local un = s.g.pay:to_verify()
            if un then s.g.pay:resolve(s.g.money < money) s.run(4) end
            local r = s.homes():_record(s.id)
            T.equal(s.g.money + r.ahead, money, "stopped at " .. stop)
            T.equal(r.ticket, nil)
        end
    end
end)
