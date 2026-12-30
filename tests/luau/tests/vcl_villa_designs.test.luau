-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The plans kept for a villa (vcl_villa_link): several, up to a limit ; one lost and sent again ; building land, bare and built. No game.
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

T.test("several plans are kept, up to a limit that is said ; one that was built is never thrown away by a new one", function()
    local s = mine()
    local first = bigger("One")
    send(s, first) quote(s, number(first))
    T.truthy(s.homes():order(s.id, number(first))) s.run(8)
    -- the same name again: the one that was built stays beside it
    local again = drawn(function(p) p.name = "One" table.remove(p.items) end)
    send(s, again)
    T.equal(#s.homes():designs(s.id), 3)
    local better = drawn(function(p) p.name = "One" table.remove(p.items) table.remove(p.items) end)
    send(s, better)
    T.equal(#s.homes():designs(s.id), 3)
    T.equal(s.homes().texts.link:text(s.id, number(again)), nil)
    for i = 1, 3 do T.truthy(string.find(send(s, drawn(function(p) p.name = "Other " .. i table.remove(p.items) end)), "^waiting"), i) end
    T.truthy(string.find(send(s, drawn(function(p) p.name = "Too many" end)), "^refused|no room for one more plan: delete one in the game"))
    T.equal(s.homes():forget(s.id, number(first)), false)
    T.truthy(s.homes():forget(s.id, number(better)))
    T.truthy(string.find(send(s, drawn(function(p) p.name = "Fits now" end)), "^waiting"))
    s.script() s.run(200, true)
    T.equal(Plan.encode(s.row().plan), first)
end)

T.test("a plan that is no longer kept: the house as it was sold stands, he is told, and sending it again brings it back", function()
    local s = mine()
    local text = bigger()
    send(s, text) quote(s, number(text))
    T.truthy(s.homes():order(s.id, number(text))) s.run(8)
    s.box.vcl_villa_layouts = nil
    s.script() s.run(8)
    T.equal(s.row().plan, s.row().ready)
    T.truthy(string.find(table.concat(s.said, "\n"), "no longer kept", 1, true))
    send(s, text) s.run(8)
    T.equal(Plan.encode(s.row().plan), text)
end)

T.test("building land: bought bare, and a house is built on it from a plan drawn from nothing", function()
    local land = { id = "villa.plot_test", land = true, w = 24, d = 32, name = "Test Plot", district = "Test", price = 900000, description = "Land.", x = 215, y = 100, z = 9.95, heading = 0 }
    local s = mine({ site = land })
    T.equal(#s.row().plan.walls, 0) T.equal(s.row().plan.w, 24)
    T.equal(Plan.encode(Plan.decode(s.box.vcl_villas.plans[s.id])), s.box.vcl_villas.plans[s.id])
    T.equal(Plan.value(s.row().ready), 0)
    local own = assert(Plan.decode(Plan.encode(Plan.get("suburban"))))
    own.id, own.name = "custom", "From nothing"
    local text = Plan.encode(own)
    T.truthy(string.find(send(s, text), "^waiting"), s.box.vcl_villa_plans_status[s.id])
    local q = quote(s, number(text))
    T.truthy(q.cost > 2000000, q.cost)
    s.g.money = q.cost
    T.truthy(s.homes():order(s.id, number(text))) s.run(8)
    T.equal(s.g.money, 0)
    T.equal(Plan.encode(s.row().plan), text)
    T.truthy(#s.g.core.index[s.id].interior > 0)
    T.equal(#s.homes().places, 1)
end)

T.test("the page of the works: what a plan is, its price, the order ; no money: parts paid ahead ; nothing drawn: where to begin", function()
    local s = mine()
    local Page = require("vcl_villa_pages")
    local done, bodies = nil, {}
    local UI = { info = function(l, v) return { l = l, v = v } end, action = function(l, run) return { l = l, run = run } end, submenu = function(l, rows) return { l = l, rows = rows } end,
        confirm = function(_, body, fn) bodies[#bodies + 1] = body fn(true) end }
    local c = { UI = UI, tag = function(r) return r end, lazy = function(_, _, fn) return fn end, money = Desk.Homes.dollars, balance = function() return s.g.money end, done = function(t) done = t end }
    local function find(rows, word) for _, r in ipairs(rows) do if string.find(r.l, word, 1, true) then return r end end return nil end
    T.equal(Page.row(c, s.homes(), "elsewhere"), nil)
    local rows = Page.row(c, s.homes(), s.id).rows()
    T.truthy(find(rows, "Your own plan"))
    local text = bigger()
    send(s, text)
    rows = Page.row(c, s.homes(), s.id).rows()
    local plan = find(rows, "Bigger")
    T.truthy(find(plan.rows(), "Reading") or find(plan.rows(), "Order"))
    quote(s, number(text))
    s.g.money = 150000
    T.truthy(find(plan.rows(), "Still to pay"))
    find(plan.rows(), "Pay $100,000 ahead").run()
    T.truthy(string.find(done, "$100,000 paid ahead", 1, true), done)
    rows = Page.rows(c, s.homes(), s.id)
    find(rows, "Take this money back").run()
    T.equal(s.g.pay:waiting(), 100000)
    s.g.money = 5000000
    find(plan.rows(), "Order the works").run()
    T.truthy(string.find(done, "The works are paid", 1, true), done)
    s.run(8)
    T.equal(Plan.encode(s.row().plan), text)
    for _, r in ipairs(rows) do T.truthy(#(r.l .. (r.v or "")) <= 200, r.l) end
end)
