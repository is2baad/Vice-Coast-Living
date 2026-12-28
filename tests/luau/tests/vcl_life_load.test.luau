-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- As many homes as VCL allows, all let: what the pages and the ticks cost, and what the save holds.
local T = require("vise_test")
local W = require("vcl_life_world")
local world, A, B, BASIN, SOFA = W.world, W.A, W.B, W.BASIN, W.SOFA
local Remote = require("vcl_remote")

T.test("every home let at once: the pages and the ticks stay within what a script may do, and everything fits in the save", function()
    local w = world({ homes = Remote.MAX, money = 90000000 })
    local ids = {}
    for i = 1, #w.homes do
        ids[i] = "remote." .. i
        T.truthy(w.core:buy(ids[i]))
        w.run(0.5)
        T.truthy(w.core:owns(ids[i]), "bought " .. i)
        T.truthy(w.offer(ids[i]))
    end
    T.truthy(w.run(4000, 1, function()
        for _, id in ipairs(ids) do if not w.life.tenants:get(id) then return false end end
        return true
    end), "all let")
    -- Every one of them asks for something, and has something broken.
    T.truthy(w.life.rules:set_mode("hard"))
    for _, id in ipairs(ids) do
        for _ = 1, 12 do table.insert(w.things[id], { uid = #w.things[id] + 1, model = ({ BASIN, SOFA })[1 + #w.things[id] % 2], x = 0, y = 0, z = 0, h = 0, flags = 0 }) end
    end
    w.life.incidents.next_in = 1
    w.run(1500, 1)
    local n = 0
    for _ in pairs(w.life.incidents.open) do n += 1 end
    T.truthy(n > 0)
    w.menu()                                    -- raises when it asks for too much
    w.run(5, 1)
    w.start()
    w.run(3)
    for _, id in ipairs(ids) do T.truthy(w.life.tenants:get(id) ~= nil, "kept: " .. id) end
    T.equal(w.logged("LOST"), nil)
    w.faults()
end)
