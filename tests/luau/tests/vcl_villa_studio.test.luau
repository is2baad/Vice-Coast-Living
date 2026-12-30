-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The villas drawn in VCL Studio (vcl_villa_link): told, taken, kept, refused when he would lose something, waiting while he is there. No game.
local T = require("vise_test")
local Desk = require("vcl_villa_desk")
local Plan, studio, drawn = Desk.Plan, Desk.studio, Desk.drawn

T.test("the Studio: told of the villas, its plan is taken once a save is loaded, kept, and stands after a restart", function()
    local s = studio()
    s.run(4)
    T.equal(s.box.vcl_villas.mode, "trial")
    T.equal(string.sub(s.box.vcl_villas.villas[s.id], 1, 4), "0|2|")
    T.equal(Plan.encode(Plan.decode(s.box.vcl_villas.plans[s.id])), Plan.encode(Plan.get("coastal")))
    s.g.own(s.id)
    s.run(4)
    T.truthy(string.match(s.box.vcl_villas.villas[s.id], "^1|2|%d+x%d+|Test coastal$"), s.box.vcl_villas.villas[s.id])
    -- the game is closed, the Studio leaves a plan
    local text = drawn(function(p) table.remove(p.items) table.remove(p.items) end)
    s.box.vcl_villa_plans = { mode = "trial", plans = { [s.id] = text } }
    s.script()
    s.run(200, true)
    T.equal(string.match(s.box.vcl_villa_plans_status[s.id], "^%a+"), "applied", s.box.vcl_villa_plans_status[s.id])
    T.equal(s.box.vcl_villa_plans.plans, nil)
    T.equal(Plan.encode(s.row().plan), text)
    -- (told by its number: the text itself is in what is kept, once)
    T.equal(s.box.vcl_villas.plans[s.id], "@" .. string.match(text, "%d+$"))
    T.equal(#s.box.vcl_villa_layouts[s.id], 1)
    T.equal(s.box.vcl_villa_layouts[s.id][1], "+" .. text)
    s.script()
    s.run(200, true)
    T.equal(Plan.encode(s.row().plan), text)
    T.truthy(s.g.core:owns(s.id))
end)

T.test("the Studio: a plan that takes something from him, is wrong, or is not for him, is refused ; he is there: it waits", function()
    local s = studio({ things = { { x = -3, y = 12, z = 4.3 } } })
    s.g.own(s.id)
    s.run(4)
    local function send(text, id) s.box.vcl_villa_plans = { mode = "trial", plans = { [id or s.id] = text } } s.script() s.run(200, true) return s.box.vcl_villa_plans_status[id or s.id] end
    local hole = drawn(function(p)
        local keep = {}
        for _, q in ipairs(p.slabs) do if q[1] ~= 1 then keep[#keep + 1] = q end end
        p.slabs = keep
    end)
    T.equal(string.match(send(hole), "^%a+"), "refused")
    T.equal(string.match(send("VV1|nonsense"), "^refused|unreadable"), "refused|unreadable")
    T.equal(string.match(send(drawn(function() end), "villa.other"), "^refused|unknown"), "refused|unknown")
    T.equal(s.row().plan, s.row().ready)
    s.me[1], s.me[2] = 215, 112
    local text = drawn(function(p) table.remove(p.items) end)
    T.equal(send(text), "waiting|you are there")
    T.equal(s.row().plan, s.row().ready)
    s.me[2] = -300
    s.run(8)
    T.equal(Plan.encode(s.row().plan), text)
    -- For the other mode: left where it is.
    s.box.vcl_villa_plans = { mode = "real", plans = { [s.id] = text } }
    s.script() s.run(5)
    T.equal(s.box.vcl_villa_plans.plans[s.id], text)
end)

T.test("the Studio: furniture or a car that would lose its floor keeps the plan away", function()
    local s = studio()
    s.g.own(s.id)
    s.run(4)
    local h = s.homes()
    local small = table.clone(Plan.get("coastal"))
    small.slabs = {}
    h.c.things_at = function() return { { x = -3, y = 12, z = 0.3 } } end
    T.equal(h:_loses(s.id, small), "a piece of your furniture would lose its floor")
    T.equal(h:_loses(s.id, Plan.get("coastal")), nil)
    h.c.garage = function() return { cars = function() return { { spot = 2 } } end } end
    T.equal(h:_loses(s.id, Plan.get("suburban")), "a car of yours would lose its place")
end)
