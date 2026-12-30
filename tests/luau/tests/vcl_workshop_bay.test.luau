-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The workshop in a shared parking: a private bay serves the car that stands on it, and no other ; the equipment of the level answers.
-- Needs the garages with parkings and the hook G:station (agents/atelier/proposed/garage-station.patch).
local T = require("vise_test")
local Play = require("vcl_garage_game")
local Shop = require("vcl_workshop")
local Port = require("vcl_workshop_port")
local Kit = require("vcl_workshop_kit")

T.test("a workshop bay in a parking: repair and paint on the bay, not on the place beside it, nor for a level that is above", function()
    local g = Play.game({ parkings = true }) g.start()
    local p = g.park_under()
    p.kit = { repair = { x = p.spots[1].x, y = p.spots[1].y + 7, z = p.spots[1].z - 1 } }
    g.own("suburban") g.run(1)
    T.truthy(g.garage:buy("pk_test", "place"))
    local mine = {}
    for n, b in pairs(g.garage:bays("pk_test")) do if b.state == "free" then mine[#mine + 1] = n end end
    table.sort(mine) T.equal(#mine, 2)
    p.spots[mine[1]].t = "workshop"
    p.spots = table.clone(p.spots) g.run(1)
    T.truthy(g.garage:buy("pk_test", "workshop"))
    local kit = Kit.new({ garage = g.garage, props = {}, ray = function() end })
    local shop = Shop.new({ garage = g.garage, core = g.core, pay = function() return g.pay end, kit = kit, port = Port.new({ vise = g.w.vise, garage = g.port, ray = function() end }) })
    g.down(p)
    local a = g.keep_in(p, mine[1]) g.run(1)
    local b = g.keep_in(p, mine[2]) g.run(1)
    a.engine, b.engine = 0.5, 0.5
    local function look() for _ = 1, 40 do g.run(0.05) shop:tick(0.05) end return shop:works() end
    local ua, ub = g.garage:uid_of(a.handle), g.garage:uid_of(b.handle)
    look()
    T.truthy(shop:quote_of(ua).due > 0) T.equal(select(2, shop:quote_of(ub)), "station")
    g.w.player.x, g.w.player.y = b.x, b.y + 3
    for _, t in ipairs(look()) do T.truthy(not t.key:find("garage:" .. ub .. ":", 1, true), t.key) end
    g.w.player.x, g.w.player.y = a.x, a.y + 3
    T.truthy(#look() >= 1)
    g.w.player.z = 13                                       -- in the street, right above
    T.equal(#look(), 0)
    g.w.player.z = p.spots[1].z
    T.truthy(g.garage:colors(ua, 1)) T.equal(select(2, g.garage:colors(ub, 1)), "station")
    T.truthy(g.garage:preview(ua, 1, g.garage:colors(ua, 1)[1].part))
end)

T.test("the zones of the equipment come from the plan of the level, at their place in the world", function()
    local Plan = require("vcl_parking_plan")
    local plan = nil
    for _, id in ipairs({ "industrial6", "compact4" }) do plan = plan or Plan.get(id) end
    plan = table.clone(plan)
    plan.kit = { repair = { x = 2, y = 0, yaw = 0 } }
    local g = Play.game({ parkings = true }) g.start()
    local pk = { id = "pk_test", plan = plan, frame = { x = 100, y = 50, z = -4, heading = 0.5 } }
    local at = { park = true, raw = {} }
    local kit = Kit.new({ garage = { d = { garages = { pk_test = { repair = true } } }, place = function() at.id = "pk_test" return at end }, props = {}, ray = function() end,
        parking = function() return { list = { pk } } end, at = Plan.at })
    local x, y, z = Plan.at(plan, pk.frame, plan.kit.repair)
    local near = kit:near(x + 0.5, y, z + 1)
    T.equal(#near, 1) T.equal(near[1].what, "repair") T.equal(near[1].x, x) T.equal(near[1].y, y)
    T.equal(#kit:near(x, y, z + 6), 0, "in the street above")
    T.equal(#kit:near(x + 5, y, z + 1), 0)
end)
