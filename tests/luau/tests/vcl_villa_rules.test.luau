-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- What a review of the villas left open, second part: what the quote says, floors nobody reaches, roofs that are used, a full storage. No game.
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
local function check(plan)
    vise.wait(0)
    local c = Plan.checker(plan)
    while not c:step() do vise.wait(0) end
    return c.ok, c.list
end
local function paid_ahead(s, text, more)
    local status = send(s, text)
    T.truthy(string.find(status, "^waiting"), status)
    local q
    for _ = 1, 100 do q = s.homes():quote(s.id, number(text)) if q then break end s.run(1) end
    T.truthy(s.homes():pay(s.id, q.due + (more or 0)))
end
T.test("the quote says how many pieces of his furniture will not be shown", function()
    local s = Desk.studio({ pay = true, over = function(_, n) return math.max(0, 150 - (266 - n)) end })
    s.g.own(s.id)
    s.run(4)
    local text = drawn(function(p) p.name = "Wide" p.pool = nil end)
    paid_ahead(s, text)
    local q = s.homes():quote(s.id, number(text))
    local n = tonumber(string.match(q.over or "", "^(%d+) pieces of your furniture"))
    T.equal(n, 150 - (266 - Plan.count(Plan.parts(q.plan))))
    for _, k in ipairs({ 1, 266 }) do T.truthy(#s.homes().over_text(k) <= 120, #s.homes().over_text(k)) end
    s.o.over = nil
end)

T.test("a floor nobody can reach is refused, named room or not ; the top of a porch is left as it is", function()
    local function up(more) return Plan.decode(drawn(function(p)
        p.stairs, p.rooms = {}, {}
        if more then more(p) end
    end)) end
    local ok, list = check(up())
    local seen = false
    for _, f in ipairs(list) do if f.code == "no_way" then seen = true T.equal(f.text, "Nobody can walk to a floor: level 1.") end end
    T.truthy(not ok and seen)
    for _, id in ipairs(Plan.presets()) do T.truthy(check(Plan.get(id)), id) end
end)

T.test("a roof with something on it is paid as a floor ; the villas of the game cost what they did", function()
    local want = { suburban = 2545000, coastal = 3825000, mansion = 4500000 }
    for _, id in ipairs(Plan.presets()) do T.equal(Plan.value(Plan.get(id)), want[id], id) end
    local function roof(kind, item) return Plan.value(Plan.decode(drawn(function(p)
        for i, s in ipairs(p.slabs) do if s[6] == "r" then s = table.clone(s) s[6] = kind p.slabs[i] = s if item then p.items[#p.items + 1] = { "sofa", 0, 12, 0, s[1] } end end end
    end))) end
    local bare = Plan.value(Plan.get("coastal"))
    T.equal(roof("r"), bare)
    T.truthy(roof("r", true) > bare + 100000)
    T.equal(roof("r", true), roof("f", true))
end)

T.test("a plan made to be slow, slabs over slabs and things on them, is priced and looked at within one tick", function()
    local plan = Plan.decode(drawn(function(p)
        p.walls, p.stairs, p.rails, p.rooms, p.faces, p.posts, p.fences, p.items, p.slabs = {}, {}, {}, {}, {}, {}, {}, {}, {}
        for i = 1, 48 do p.slabs[i] = { 1, 0, 8, 2, 10, "r" } end
        for i = 49, 95 do p.slabs[i] = { 1, 3, 8, 5, 10, "f" } end
        p.slabs[96] = { 1, 0, 8, 2, 10, "f" }
        for i = 1, 60 do p.items[i] = { "sofa", 1, 9, 0, 1 } end
    end))
    T.truthy(plan)
    vise.wait(0)
    Plan.value(plan)
    check(plan)
end)

T.test("what VISE keeps is full when a plan is built: said, and no plan of the same name takes its place", function()
    local s
    local full = false
    s = Desk.studio({ pay = true, set = function(k, v)
        if full and k == "vcl_villa_layouts" then return false end
        s.box[k] = v
        return true
    end, get = function(k) return s and s.box[k] end })
    s.g.own(s.id)
    s.run(4)
    local text = drawn(function(p) p.name = "Wide" p.pool = nil end)
    paid_ahead(s, text)
    full = true
    T.truthy(s.homes():order(s.id, number(text)))
    s.run(12)
    T.equal(Plan.encode(s.row().plan), text)
    T.truthy(string.find(table.concat(s.said, " "), "VISE storage is full", 1, true))
    full = false
    local link = s.homes().texts.link
    link:add(s.id, drawn(function(p) p.name = "Wide" p.pool = nil p.fences = {} end))
    T.truthy(link:text(s.id, number(text)), "the built one is still kept")
    s.run(40)
    T.equal(link.unsaved, nil)
end)
