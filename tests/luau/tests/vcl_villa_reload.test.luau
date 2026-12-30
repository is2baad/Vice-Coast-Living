-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- What a review of the villas left open, first part: works that were ordered and a save that is loaded before the builders came. No game.
local T = require("vise_test")
local Desk = require("vcl_villa_desk")
local Plan = Desk.Plan
local function drawn(change)
    vise.wait(0)
    local text = Desk.drawn(change)
    vise.wait(0)
    return text
end
local function send(s, text) s.box.vcl_villa_plans = { mode = "trial", plans = { [s.id] = text } } s.script() s.run(200, true) return s.box.vcl_villa_plans_status[s.id] end
local function number(text) return string.match(text, "%d+$") end
local function mine()
    local s = Desk.studio({ pay = true })
    s.g.own(s.id)
    s.run(4)
    return s
end
local function bays(list) return function(p) p.garage = table.clone(p.garage) p.garage.bays = list(p.garage.bays) end end
local function paid_ahead(s, text, more)
    local status = send(s, text)
    T.truthy(string.find(status, "^waiting"), status)
    local q
    for _ = 1, 100 do q = s.homes():quote(s.id, number(text)) if q then break end s.run(1) end
    T.truthy(s.homes():pay(s.id, q.due + (more or 0)))
end
local function low(name) return drawn(function(p)
    p.name, p.rooms, p.rails, p.stairs, p.faces, p.items, p.posts = name, {}, {}, {}, {}, {}, {}
    for _, k in ipairs({ "walls", "slabs" }) do local l = {} for _, q in ipairs(p[k]) do if q[1] < 1 then l[#l + 1] = q end end p[k] = l end
end) end
local function status(s) return s.box.vcl_villa_plans_status[s.id] end
local function away(s) s.me[1], s.me[2] = 215, -300 end
local function here(s) s.me[1], s.me[2] = 215, 112 end
local function reload(s, text) s.g.load(text or s.g.snapshot()) s.run(12) end
local function ordered(s, text)
    paid_ahead(s, text)
    here(s)
    s.run(3)
    local ok, why = s.homes():order(s.id, number(text))
    T.truthy(ok, why)
    s.run(6)
end
local function upstairs(s) return { { x = -4, y = 10.2, z = Plan.level(s.row().plan, 1) } } end

T.test("works ordered, then a save and a load: his furniture and himself are looked at again, and what stood stays", function()
    local s = mine()
    local text = low("Low")
    ordered(s, text)
    local money = s.g.money
    reload(s)
    T.equal(s.row().plan, s.row().ready, "he is there")
    T.equal(status(s), "waiting|you are there")
    s.o.things = upstairs(s)
    away(s)
    reload(s)
    T.equal(s.row().plan, s.row().ready, "his furniture upstairs")
    T.truthy(string.find(status(s), "^waiting|a piece of your furniture would lose its floor"), status(s))
    T.equal(s.g.money, money)
    T.equal(s.homes():_record(s.id).worth >= s.homes():_value(s.row().ready), true, "what he paid counts")
    s.o.things = {}
    s.run(12)
    T.equal(Plan.encode(s.row().plan), text, "put away: built")
    reload(s)
    T.equal(Plan.encode(s.row().plan), text, "and there after a load, with nothing to look at")
    s.o.things = { { x = -4, y = 10.2, z = 0 } }
    here(s)
    reload(s)
    T.equal(Plan.encode(s.row().plan), text, "he loads a save while he is in it")
    T.equal(s.g.money, money)
end)

T.test("works ordered, then a load: a car that would lose its place holds them back", function()
    local s = mine()
    local text = drawn(bays(function(b) return { b[2] } end))
    ordered(s, text)
    local spots = s.homes()._car_lost
    s.homes()._car_lost = function(_, _, plan) return #plan.garage.bays < 2 and 1 or nil end
    away(s)
    reload(s)
    T.equal(s.row().plan, s.row().ready)
    T.truthy(string.find(status(s), "^waiting|a car of yours would lose its place"), status(s))
    s.homes()._car_lost = spots
    s.run(12)
    T.equal(Plan.encode(s.row().plan), text)
end)

T.test("the second works, ordered and loaded again, are looked at against the house they replace", function()
    local s = mine()
    local first, second = drawn(function(p) p.name = "Wide" p.pool = nil end), low("Low")
    ordered(s, first)
    away(s)
    s.run(12)
    T.equal(Plan.encode(s.row().plan), first)
    ordered(s, second)
    T.equal(s.homes():forget(s.id, number(first)), false, "the plan that stands cannot be deleted")
    s.o.things = upstairs(s)
    away(s)
    reload(s)
    T.equal(Plan.encode(s.row().plan), first, "the house he had stands")
    T.truthy(string.find(status(s), "^waiting|a piece"), status(s))
    s.o.things = {}
    s.run(12)
    T.equal(Plan.encode(s.row().plan), second)
end)

T.test("a save written before the mark: its works count as done, unless a piece of his hangs in the air", function()
    local s = mine()
    local text = low("Low")
    ordered(s, text)
    away(s)
    s.run(12)
    local mark = require("vcl_villa_homes").MARK
    s.g.core:set_data(s.id, mark, nil, true)
    s.o.things = { { x = -4, y = 10.2, z = 0 } }
    here(s)
    reload(s)
    T.equal(Plan.encode(s.row().plan), text)
    T.equal(s.g.core:get_data(s.id, mark), "b")
    s.g.core:set_data(s.id, mark, nil, true)
    s.o.things = { { x = -4, y = 10.2, z = Plan.level(s.row().ready, 1) } }
    reload(s)
    T.equal(s.row().plan, s.row().ready)
    T.truthy(string.find(status(s), "^waiting|a piece"), status(s))
end)

T.test("nothing is judged before his furniture is read", function()
    local s = mine()
    local text = low("Low")
    ordered(s, text)
    s.o.things, s.o.unread = upstairs(s), true
    away(s)
    reload(s)
    T.equal(s.row().plan, s.row().ready)
    T.equal(s.homes():quote(s.id, number(text)), nil)
    s.o.unread = nil
    s.run(6)
    T.equal(s.row().plan, s.row().ready)
end)
