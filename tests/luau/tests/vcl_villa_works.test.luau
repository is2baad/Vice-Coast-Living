-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The works of a villa (vcl_villa_homes, vcl_villa_price): a plan of VCL Studio comes, is kept, is paid in the game at the price the game counts,
-- is built, stays in ITS save ; what he put there is never lost ; a payment cut in the middle is settled. No game.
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

T.test("a plan sent is kept with its price, and nothing changes before he orders and pays it", function()
    local s = mine()
    local text, before = bigger(), s.g.money
    local said = send(s, text)
    T.truthy(string.find(said, "^waiting|the works cost %$[%d,]+: order them in the game"), said)
    T.equal(s.row().plan, s.row().ready)
    T.equal(s.g.money, before)
    T.truthy(string.find(s.said[#s.said], "is here: the works cost $", 1, true), s.said[#s.said])
    local list = s.homes():designs(s.id)
    T.equal(#list, 2) T.equal(list[2].name, "Bigger") T.equal(list[1].now, true) T.equal(list[2].now, false)
    local q = quote(s, number(text))
    local ready, new = Plan.value(s.row().ready), Plan.value(q.plan)
    T.truthy(new > ready)
    T.equal(q.cost, Plan.works(new, ready)) T.equal(q.due, q.cost) T.equal(q.no, nil)
    T.truthy(s.homes():order(s.id, number(text)))
    T.equal(s.g.money, before - q.cost)
    s.run(8)
    T.equal(Plan.encode(s.row().plan), text)
    T.truthy(string.find(s.box.vcl_villa_plans_status[s.id], "^applied|"))
    -- the game is started again: it stands ; going back to the first house costs the builders only, and coming back too
    s.script() s.run(200, true)
    T.equal(Plan.encode(s.row().plan), text)
    q = quote(s, nil)
    T.equal(q.cost, Plan.works(ready, new)) T.truthy(q.cost >= 25000 and q.cost < 200000)
    T.truthy(s.homes():order(s.id, nil)) s.run(8)
    T.equal(s.row().plan, s.row().ready)
    T.equal(quote(s, number(text)).cost, Plan.works(new, new))
end)

T.test("the price is counted by the game: nothing in a text, in the box or in what is kept changes it", function()
    local s = mine()
    local text = bigger()
    send(s, text)
    local cost = quote(s, number(text)).cost
    s.box.vcl_villas.worth = { [s.id] = 999999999 }
    s.box.vcl_villa_plans_status = { [s.id] = "waiting|the works cost $1" }
    s.script() s.run(4)
    T.equal(quote(s, number(text)).cost, cost)
    T.equal(string.match(send(s, (string.gsub(text, "Bigger", "Bigger;price=1"))), "^refused|unreadable"), "refused|unreadable")
end)

T.test("another save of the same game keeps its own house", function()
    local s = mine()
    local early = s.g.snapshot()
    local text = bigger()
    send(s, text)
    quote(s, number(text))
    T.truthy(s.homes():order(s.id, number(text))) s.run(8)
    local late = s.g.snapshot()
    s.g.load(early) s.run(10)
    T.truthy(s.g.core:owns(s.id))
    T.equal(s.row().plan, s.row().ready)
    s.g.load(late) s.run(10)
    T.equal(Plan.encode(s.row().plan), text)
    -- sold, and bought again: the house as it is sold
    s.g.core:sell(s.id) s.g.run(2) s.run(5)
    T.equal(s.g.core:owns(s.id), false)
    T.equal(s.row().plan, s.row().ready)
end)

T.test("furniture that would lose its floor or stand in a new wall, a car without its place: said, and nothing is paid", function()
    local s = mine({ things = { { x = -3, y = 12, z = 4.3 }, { x = -4, y = 12, z = 4.3 } } })
    local open_ = drawn(function(p) p.name = "Open" local keep = {} for _, q in ipairs(p.slabs) do if q[1] ~= 1 then keep[#keep + 1] = q end end p.slabs = keep end)
    local money = s.g.money
    -- (this one has walls nobody can reach: the checks refuse it, whatever he has there)
    T.truthy(string.find(send(s, open_), "^refused|plan|%u"), s.box.vcl_villa_plans_status[s.id])
    T.truthy(string.find(s.said[#s.said], "was refused: something in it is wrong. ", 1, true), s.said[#s.said])
    local h = s.homes()
    local why, what = h:_loses(s.id, Plan.decode(open_))
    T.equal(why, "2 pieces of your furniture would lose their floor")
    T.equal(what, "the first one on the first floor: put it away first, or keep that floor in the plan")
    local walled = Plan.decode(open_)
    walled.slabs = s.row().ready.slabs
    walled.walls = table.clone(walled.walls)
    table.insert(walled.walls, { 1, -5, 12, 0, 12 })
    T.equal((h:_loses(s.id, walled)), "2 pieces of your furniture would stand in a wall or other new parts")
    -- a plan the checks take, ordered while a car stands on a place it does not have
    local text = bigger()
    send(s, text) quote(s, number(text))
    s.homes().c.garage = function() return { d = s.homes().read, cars = function() return { { spot = 9 } } end } end
    local ok, no = s.homes():order(s.id, number(text))
    T.equal(ok, false)
    T.truthy(string.find(no, "A car of yours would lose its place. Place 9 of the garage", 1, true), no)
    T.truthy(string.find(no, "Nothing was paid", 1, true), no)
    T.equal(s.g.money, money)
end)
