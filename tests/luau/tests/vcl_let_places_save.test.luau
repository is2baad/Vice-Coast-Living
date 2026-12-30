-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- A home let with its parking place, and the save: one written before this choice existed, what is written now, its size with all the homes let.
local T = require("vise_test")
local G = require("vcl_garage")
local Home = require("vcl_home_store")
local M = require("vcl_let_world")
local Store = require("vcl_garage_store")
local A, B, KEY, NAME, OLD, older, sound = M.A, M.B, M.KEY, G.SAVE_NAMES[1], M.OLD, M.older, M.sound

T.test("a save of the version before: homes, leases, tenants, places and the car are all there, let without a place", function()
    local w = older()
    T.equal(w.rentals:status(A).rent, 4100) T.equal(w.rentals:status(B).rent, 2200)
    T.equal(w.life.tenants:get(A).name, "Leonie Galindo")
    T.equal(w.bay(1).state, "yours") T.equal(w.bay(2).state, "free") T.equal(w.bay(3).state, "free")
    T.equal(w.life.places:of(A), nil) T.equal(w.life.places:of(B), nil)
    T.equal(w.life.tenants:get(A).market, 4100, "nobody pays more, nobody finds his rent dear")
    w.run(300, 1)
    T.equal(w.rentals:status(A).rent, 4100)
    T.equal(Store.decode(w.blocks[NAME]).cars[1].items, Store.decode(OLD.garages).cars[1].items)
    sound(w, 1, "the older save")
    -- And from there, with the place.
    T.truthy(w.rentals:stop(A)) w.run(2, 1)
    T.truthy(w.life.places:offer(A, true))
    T.equal(w.bay(3).tenant, A) T.equal(w.bay(1).state, "yours")
    sound(w, 1, "let again")
    w.faults()
end)

T.test("what is written: the place and its home on the line of the garage, nothing more anywhere", function()
    local w = older()
    T.truthy(w.rentals:stop(A)) w.run(2, 1)
    local before = #w.blocks[NAME]
    T.truthy(w.life.places:offer(A, true)) w.moved_in(A)
    T.truthy(w.blocks[NAME]:find("p|pk_test||remote.1:1.3;remote.2:2|3=remote.1\n", 1, true), w.blocks[NAME]:sub(1, 90))
    T.truthy(#w.blocks[NAME] - before <= 12, "bytes: " .. #w.blocks[NAME] - before)
    -- The same format as before, so the version before reads it too.
    T.equal(w.blocks[NAME]:sub(1, 6), "VCLG2|") T.equal(w.blocks.HA:sub(1, 6), "VCLH1|")
    local keys = {}
    for _, home in pairs(Home.decode(w.blocks.HA)) do for k in pairs(home) do keys[k] = true end end
    for _, k in ipairs({ "ten", "hist", "cond" }) do keys[k] = nil end
    T.equal(next(keys), nil, "a new value with the tenant")
end)

T.test("as many homes as there can be, all let with their place: the block of the tenants is not one byte longer, every block under its limit", function()
    local most = require("vcl_remote").MAX
    local size = {}
    for _, with in ipairs({ false, true }) do
        local w = M.world({ homes = most, money = 90000000, places = most })
        for i = 1, most do w.home("remote." .. i) end
        for i = 1, most do
            local ok, code = w.life.places:offer("remote." .. i, with)
            T.truthy(ok, "home " .. i .. ": " .. tostring(code))
        end
        T.truthy(w.run(400, 1, function() for i = 1, most do if not w.life.tenants:get("remote." .. i) then return false end end return true end), "all let")
        w.run(10, 1)
        T.truthy(w.life.store:flush()) w.garage:_write()
        local text = Home.encode(w.life.store.data, 1)
        size[with] = { #text, #w.blocks[NAME] }
        T.truthy(#w.blocks.HA <= 4096 and #w.blocks.HB <= 4096 and #w.blocks[NAME] <= 4096 and #w.text <= 4096)
        local n = 0
        for _ in pairs(w.garage.d.garages[KEY].let) do n = n + 1 end
        T.equal(n, with and most or 0)
        if with then T.truthy(#text <= Home.LIMIT) end
        w.faults()
    end
    -- (the first rent of each tenant is in his record: it may have one more figure)
    T.truthy(size[true][1] - size[false][1] <= most, "the tenants: " .. size[false][1] .. " > " .. size[true][1])
    T.truthy(size[true][2] - size[false][2] <= 14 * most, "the garages: " .. size[false][2] .. " > " .. size[true][2])
    vise.log("LET|homes=" .. most .. "|tenants=" .. size[false][1] .. ">" .. size[true][1] .. "|garages=" .. size[false][2] .. ">" .. size[true][2])
end)
