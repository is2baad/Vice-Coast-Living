-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- A look he only tries: whatever happens before he pays, the car has its own again, and its record never had another.
local T = require("vise_test")
local G = require("vcl_garage")
local Play = require("vcl_garage_game")

local same, copy, only = Play.same, Play.copy, Play.only
local S = G.places_of()

-- His car on its place, with the two stations ; then a color and rims on it that are not paid.
local function trying(made)
    local g = Play.game()
    g.start()
    Play.own(g) g.run(1)
    T.truthy(g.garage:buy("belville", "paint")) T.truthy(g.garage:buy("belville", "custom"))
    g.park("belville", 1) g.run(1)
    if made then g.start() g.run(12) end                    -- (one made from its record)
    local c = only(g)
    local was, items, money = copy(c), g.garage:car(1).items, g.money
    local function try()
        local red = nil
        for _, k in ipairs(g.garage:colors(1, 1)) do if k.part ~= c.slots[g.w.P1] then red = k.part end end
        T.truthy(g.garage:preview(1, 1, red))
        T.truthy(g.garage:preview_rim(1, g.w.RIMS[2])) g.run(1)
        T.truthy(not same(was, c), "seen on the car")
        T.equal(g.garage:car(1).items, items, "the record does not know of it")
        T.truthy(g.blocks[G.SAVE_NAME] ~= nil)
    end
    try()
    local function old(what)
        for _, k in pairs(g.w.cars) do T.truthy(same(was, k), what .. ": its own look") end
        T.equal(#g.garage.d.cars, 1, what) T.equal(g.garage:car(1).items, items, what .. ": the record")
        T.equal(g.money, money, what .. ": nothing paid") T.equal(g.garage.session, nil, what)
    end
    return g, c, old, try, was
end

T.test("put back by him, by walking away, by getting in, by dying", function()
    for _, made in ipairs({ false, true }) do
        local g, c, old, try = trying(made)
        g.garage:cancel() g.run(3) old("he puts it back")
        try()
        local x, y = g.w.player.x, g.w.player.y
        g.go(x + 40, y) g.run(4) old("he walks away")
        g.go(x, y) g.run(2)
        try()
        g.w.get_in(c) g.run(3) old("he gets in") g.w.get_out()
        try()
        local dead = false
        g.garage.o.alive = function() return not dead end
        dead = true
        g.run(3) old("he dies beside it")
        dead = false g.run(1)
        T.truthy(g.garage:preview_rim(1, g.w.RIMS[3]), "alive again, he can go on")
        g.garage:cancel() g.run(3) old("at last")
    end
end)

T.test("the script stops, and starts again, in the middle of it", function()
    for _, how in ipairs({ "stopped", "killed" }) do
        local g, _, old = trying()
        if how == "stopped" then g.garage:unload() end
        g.start(true) g.run(6) old(how)
    end
end)

T.test("another save is loaded in the middle of it", function()
    local g, _, old = trying()
    g.load(g.snapshot()) g.run(8) old("the same street")
    local h, c, oldh = trying()
    -- (the street is made again: the car of before is gone)
    local cut = h.snapshot()
    h.w.cars[c.handle] = nil
    h.load(cut) h.run(12) oldh("another street")
    T.equal(h.w.count(), 1)
end)

T.test("the game saved during a preview, and puts that car back when the save is loaded days later", function()
    local g, c, old = trying()
    local cut, worn = g.snapshot(), copy(c)
    -- He put it back since, and the notes outside the saves know of nothing.
    g.garage:cancel() g.run(3)
    g.blocks, g.money = cut.blocks, cut.money
    g.notes = {}
    g.start()
    local back = g.w.spawn(Play.SEDAN, worn.x, worn.y, worn.z, worn.h, { mission = true })
    back.slots, back.plate, back.dirt, back.fuel = table.clone(worn.slots), worn.plate, worn.dirt, worn.fuel
    g.run(14)
    T.equal(g.w.count(), 1, "one car")
    old("put back by the game")
    -- And it is parked again only with what is his.
    T.equal(G.unpack(g.garage:car(1).items) ~= nil, true)
end)

T.test("kept: paid once, in the record, and there after a restart", function()
    local g, c = trying()
    local paid = g.money
    local look = copy(c)
    T.truthy(g.garage:confirm()) g.run(2)
    T.equal(g.money, paid - G.PRICE.respray)
    g.start() g.run(12)
    T.truthy(same(look, only(g)), "the new look")
    T.truthy(S.belville ~= nil)
end)
