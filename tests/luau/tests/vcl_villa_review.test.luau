-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- What a review of the villas found: a place taken out of the garage, numbers that no Studio writes, plans that ask for thousands of
-- pieces, a way in that is walled in, a save that refuses to write while works are ordered. No game.
local T = require("vise_test")
local Desk = require("vcl_villa_desk")
local Plan = Desk.Plan
-- (a tick may not take more than 120,000 steps)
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
-- The number at the end, for a text that was changed by hand.
local function signed(body)
    local a, b = 1, 0
    for i = 1, #body do a = (a + string.byte(body, i)) % 65521 b = (b + a) % 65521 end
    return body .. "|" .. string.format("%d", (b % 4096) * 65536 + a)
end
local function no(text, code, what)
    vise.wait(0)
    local p, why = Plan.decode(text)
    T.equal(p, nil, what)
    T.equal(why, code, what)
end
local function bays(list) return function(p) p.garage = table.clone(p.garage) p.garage.bays = list(p.garage.bays) end end
local function with(b, k, v) b = table.clone(b) b[k] = v return b end
local function check(plan)
    vise.wait(0)
    local c = Plan.checker(plan)
    while not c:step() do vise.wait(0) end
    return c.ok, c.list
end

T.test("place 1 is taken out of the garage and place 2 stays: the car of place 1 would lose its place", function()
    local s = mine()
    local h = s.homes()
    local plan = Plan.decode(drawn(bays(function(b) return { b[2] } end)))
    T.equal(plan.garage.bays[1].n, 2)
    local spot = 1
    h.c.garage = function() return { cars = function() return { { spot = spot } } end } end
    T.equal(h:_loses(s.id, plan), "a car of yours would lose its place")
    spot = 2
    T.equal(h:_loses(s.id, plan), nil)
end)

T.test("a pool of less than nothing takes nothing off the bill", function()
    no(drawn(function(p) p.pool = table.clone(p.pool) p.pool.w = -20 p.pool.d = 28 end), "unreadable")
    no(drawn(function(p) p.pool = table.clone(p.pool) p.pool.w, p.pool.d = 0, 0 end), "unreadable")
end)

T.test("the parts of the house are no furniture", function()
    for _, k in ipairs({ "panel", "block", "pane", "step" }) do no(drawn(function(p) p.items = { { k, 0, 25, 0, -1 } } end), "unreadable", k) end
    for _, id in ipairs(Plan.presets()) do for _, it in ipairs(Plan.get(id).items) do T.equal(Plan.BUILT[it[1]], nil, it[1]) end end
end)

T.test("the places of a garage have their own number and a size, and no two are on one spot", function()
    no(drawn(bays(function(b) return { b[1], with(b[2], "n", 1) } end)), "unreadable", "the same number")
    no(drawn(bays(function(b) return { with(b[1], "n", 0) } end)), "unreadable", "no number")
    no(drawn(bays(function(b) return { with(b[1], "w", 0) } end)), "unreadable", "no width")
    for what, list in pairs({ one_on_the_other = function(b) return { b[1], with(b[1], "n", 2) } end, past_the_plot = function(b) return { b[1], b[2], with(with(b[1], "n", 3), "y", -30) } end }) do
        local ok, faults = check(Plan.decode(drawn(bays(list))))
        T.truthy(not ok and faults[1].code == "bay_blocked", what)
    end
end)

T.test("a fence of ten kilometres is refused, not built", function()
    no(drawn(function(p) p.fences = { { "picket", 0, 0, 9999, 0 } } end), "unreadable")
    no(drawn(function(p) p.fences = {} for i = 1, 9 do p.fences[i] = { "picket", -150, 5, 150, 5 } end end), "too_big")
    no(drawn(function(p) p.slabs = { { 0, -150, 0, 150, 300, "f" } } end), "too_big")
    local s = mine()
    T.equal(string.match(send(s, drawn(function(p) p.fences = { { "picket", 0, 0, 9999, 0 } } end)), "^refused|unreadable"), "refused|unreadable")
end)

T.test("the largest plan that may be read is looked at within one tick", function()
    local walls = Plan.decode(drawn(function(p) p.walls, p.fences, p.faces, p.rails = {}, {}, {}, {} for i = 1, 40 do p.walls[i] = { i % 5, -29, 5, 29, 5 } end end))
    check(walls)
    check(Plan.decode(drawn(function(p) p.slabs = {} for i = 1, 5 do p.slabs[i] = { i % 5, -30, 0, 30, 60, "f" } end end)))
    check(Plan.decode(drawn(function(p) p.walls, p.fences, p.faces, p.rails = {}, {}, {}, {} for i = 1, 40 do p.fences[i] = { "picket", -29, 5, 29, 5 } end end)))
end)

T.test("an opening has a width, a name has a length", function()
    local text = drawn(function(p) p.walls = { { 0, 0, 5, 9, 5, { { "glass", 4, 3 } } } } end)
    T.truthy(Plan.decode(text))
    local body = string.match(text, "^(.*)|%d+$")
    no(signed((string.gsub(body, "glass:400:300", "glass:400:0"))), "unreadable")
    no(signed((string.gsub(body, "glass:400:300", "glass:400:9000"))), "unreadable")
    local name = "|" .. Plan.decode(text).name .. "|"
    for _, bad in ipairs({ "|<b>x</b>|", "|~r~x|", "|" .. string.rep("x", 41) .. "|" }) do
        local at, stop = string.find(body, name, 1, true)
        no(signed(string.sub(body, 1, at - 1) .. bad .. string.sub(body, stop + 1)), "unreadable", bad)
    end
end)

T.test("one comes in from the street, not from inside a closed house", function()
    local p = Plan.decode(drawn(function(q) q.entry = { -3, 13 } end))
    T.truthy(check(p), "the way in is moved, the doors are open")
    local walls = {}
    for i, w in ipairs(p.walls) do walls[i] = table.clone(w) if w[1] == 0 then walls[i][6] = nil end end
    p.walls = walls
    local ok, list = check(p)
    T.truthy(not ok and list[1].text == "Nobody can walk to this place: the street.", list[1] and list[1].text)
end)

T.test("one walks along the pavement to a gate that is not in front of the arrow, and no further round the plot", function()
    local shut = { { "picket", -12.9, 0.8, -6.6, 0.8 }, { "foot_gate", -6.6, 0.8, -5.4, 0.8 }, { "hedge", -5.4, 0.8, 12.9, 0.8 }, { "wood", -12.9, 0.8, -12.9, 35 }, { "wood", 12.9, 0.8, 12.9, 35 } }
    local function walked(fences, entry)
        local p = Plan.decode(drawn(function(q)
            q.fences, q.entry = fences, entry or { 0, 0.5 }
            local kept = {}
            for _, i in ipairs(q.items) do if (i[5] or -1) >= 0 then kept[#kept + 1] = i end end
            q.items = kept
        end))
        local _, list = check(p)
        local n = 0
        for _, q in ipairs(list) do if string.find(q.text, "Nobody can walk", 1, true) then n = n + 1 end end
        return n
    end
    T.equal(walked(shut), 0, "the gate is five metres to the left")
    T.equal(walked(shut, { 3, 0.5 }), 0, "the arrow stands before the hedge")
    local none = { { "hedge", -12.9, 0.8, 12.9, 0.8 }, shut[4], shut[5] }
    T.truthy(walked(none) > 3, "no gate, no way in")
    local side = { { "hedge", -12.9, 0.8, 12.9, 0.8 }, { "wood", -12.9, 4, -12.9, 35 }, shut[5] }
    T.truthy(walked(side) > 3, "an opening on the side is not one on the street")
end)

T.test("one level is said as one", function()
    local p = Plan.decode(drawn(function(q)
        for _, name in ipairs({ "walls", "slabs", "rails", "posts", "stairs", "rooms" }) do
            local kept = {}
            for _, r in ipairs(q[name] or {}) do if r[1] == 0 then kept[#kept + 1] = r end end
            q[name] = kept
        end
        q.stairs = {}
    end))
    T.truthy(string.find(Plan.facts(p)[1], "^1 level, about "), Plan.facts(p)[1])
    T.truthy(string.find(Plan.facts(Plan.decode(drawn(function() end)))[1], "^2 levels, about "))
end)

local function paid_ahead(s, text, more)
    local status = send(s, text)
    T.truthy(string.find(status, "^waiting"), status)
    local q
    for _ = 1, 100 do q = s.homes():quote(s.id, number(text)) if q then break end s.run(1) end
    T.truthy(s.homes():pay(s.id, q.due + (more or 0)))
end
T.test("ordered while the save refuses to write: the works wait until he has left, as always, and are paid once", function()
    local s = mine()
    local text = drawn(function(p) p.name = "Wide" p.pool = nil end)
    paid_ahead(s, text)
    local money = s.g.money
    s.me[1], s.me[2] = 215, 112
    s.run(3)
    s.g.fail.core = true
    T.truthy(s.homes():order(s.id, number(text)))
    s.run(10)
    T.equal(s.row().plan, s.row().ready, "nothing is built around him")
    s.g.fail.core = nil
    s.me[2] = -300
    s.run(20)
    T.equal(Plan.encode(s.row().plan), text)
    T.equal(s.homes():_record(s.id).ahead, 0)
    T.equal(s.g.money, money)
end)

T.test("money asked back while the save refuses to write is not lost", function()
    local s = mine()
    paid_ahead(s, drawn(function(p) p.name = "Wide" p.pool = nil end), 50000)
    local h, wait = s.homes(), s.g.pay:waiting()
    local ahead = h:_record(s.id).ahead
    s.g.fail.core = true
    T.equal(h:give_back(s.id), nil)
    s.g.fail.core = nil
    s.run(20)
    T.equal(h:_record(s.id).ahead + s.g.pay:waiting() - wait, ahead)
    T.equal(h:give_back(s.id), ahead)
    T.equal(h:_record(s.id).ahead, 0)
    T.equal(s.g.pay:waiting() - wait, ahead)
end)
