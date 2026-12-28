-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- A home put up for rent: people come, the owner reads who they are, chooses one, sends them away, or lets it happen.
local T = require("vise_test")
local W = require("vcl_life_world")
local People = require("vcl_tenant_people")
local A, B = W.A, W.B

local function waiting(w, id)
    T.truthy(w.offer(id))
    T.equal(w.rentals:status(id).choosing, false)
    T.truthy(w.run(400, 1, function() return w.rentals:status(id).choosing end), "people come")
    w.run(2, 1)
    return w.life.tenants:candidates(id)
end

T.test("people come, each with an offer ; the one who is chosen moves in, at that rent, and is the person who was shown", function()
    local w = W.world({ visitors = true })
    w.buy(A)
    local list = waiting(w, A)
    T.truthy(#list >= 2 and #list <= 3)
    local names = {}
    for _, k in ipairs(list) do
        T.truthy(not names[k.person.name], "nobody twice")
        names[k.person.name] = true
    end
    local asked = w.rentals:status(A).rent
    for _, k in ipairs(list) do T.truthy(k.rent >= asked * 0.93 and k.rent <= asked * 1.06 and k.rent <= k.person.budget, "an offer in reason: " .. k.rent) end
    T.truthy(w.notes[#w.notes]:find("Choose under Tenants", 1, true), tostring(w.notes[#w.notes]))
    T.truthy(w.logged("VCL|RENT|VISITORS|" .. A))
    T.truthy(w.row("Tenants (1)", "Choose a tenant", "If you do not choose") ~= nil)
    local k = list[2]
    -- He looks, says no to the question, then yes.
    w.no = true
    w.click("Tenants", "Choose a tenant", k.person.name, "Choose " .. k.person.first)
    T.equal(w.rentals:rented(A), false)
    T.truthy(w.asked:find(k.person.name, 1, true), w.asked)
    w.no = false
    local said = w.click("Tenants", "Choose a tenant", k.person.name, "Choose " .. k.person.first)
    T.equal(said, k.person.name .. " has moved in.")
    local t = w.life.tenants:get(A)
    T.equal(t.name, k.person.name)
    T.equal(t.income, k.person.income)
    T.equal(t.job, k.person.job)
    T.equal(w.rentals:lease(A).rent, k.rent)
    w.run(3, 1)
    T.equal(w.life.store:get(A, "cand"), nil, "the others went home")
    T.equal(w.row("Tenants", "Choose a tenant"), nil)
    w.start()
    w.run(3, 1)
    T.equal(w.life.tenants:get(A).name, k.person.name, "the same person after a restart")
    w.faults()
end)

T.test("nobody is chosen: the first of them moves in after a while, also when the game was closed meanwhile", function()
    local w = W.world({ visitors = true })
    w.buy(A)
    local first = waiting(w, A)[1]
    local rent = first.rent
    w.start()
    w.run(2, 1)
    T.equal(w.life.tenants:candidates(A)[1].seed, first.seed, "the same people")
    T.truthy(w.rentals:status(A).choosing)
    T.truthy(w.run(500, 1, function() return w.rentals:rented(A) end))
    w.run(2, 1)
    T.equal(w.life.tenants:get(A).name, first.person.name)
    T.equal(w.rentals:lease(A).rent, rent)
    w.faults()
end)

T.test("none of them: others come later, not the same ; the home can be taken off the market", function()
    local w = W.world({ visitors = true })
    w.buy(A)
    local before = waiting(w, A)
    w.dice = 0.7
    T.equal(w.click("Tenants", "Choose a tenant", "None of them"), "Other people will come.")
    T.equal(w.life.tenants:candidates(A), nil)
    T.truthy(w.run(400, 1, function() return w.rentals:status(A).choosing end))
    w.run(1, 1)
    local names = {}
    for _, k in ipairs(before) do names[k.person.name] = true end
    for _, k in ipairs(w.life.tenants:candidates(A)) do T.truthy(not names[k.person.name], k.person.name .. " again") end
    T.truthy(w.rentals:stop(A))
    w.run(3, 1)
    T.equal(w.life.tenants:candidates(A), nil)
    T.equal(w.life.store:get(A, "cand"), nil)
    T.equal(w.rentals:status(A), nil)
    w.faults()
end)

T.test("the choice comes too late, is refused by the disk, or is made twice: one tenant at most", function()
    local w = W.world({ visitors = true })
    w.buy(A)
    local list = waiting(w, A)
    w.refuse = function(what) return what == "core" end
    T.equal(select(2, w.life.tenants:choose(A, list[1].seed)), "save_failed")
    T.equal(w.rentals:status(A).state, "seeking")
    T.equal(w.rentals:status(A).choosing, true)
    w.refuse = function() return false end
    w.run(60, 1)
    T.equal(w.rentals:status(A).state, "seeking")
    T.truthy(w.life.tenants:choose(A, list[1].seed))
    T.equal(select(2, w.life.tenants:choose(A, list[2].seed)), "none")
    T.equal(w.life.tenants:get(A).name, list[1].person.name)
    T.equal(w.life.tenants:choose(B, 5), false)
    w.faults()
end)

T.test("cut while somebody moves in: he lives there, or everybody still waits", function()
    local w = W.world({ visitors = true })
    w.buy(A)
    local list = waiting(w, A)
    w.run(6, 1)
    local cuts = w.cuts(function() T.truthy(w.life.tenants:choose(A, list[2].seed)) w.run(6, 1) end)
    for n, cut in ipairs(cuts) do
        w.rewind(cut)
        w.run(3, 1)
        local t = w.life.tenants:get(A)
        if t then
            T.equal(w.rentals:lease(A).rent, list[2].rent, "cut " .. n)
            T.equal(t.name, list[2].person.name, "cut " .. n)
        else
            T.equal(#w.life.tenants:candidates(A), #list, "cut " .. n)
        end
        T.wait(0)
    end
    w.faults()
end)

T.test("a home that was seeking a tenant in an older save: somebody comes as before", function()
    local w = W.world({ visitors = true })
    w.buy(A)
    T.truthy(w.core:set_data(A, "rent", "2;seeking;0;4100;30;0;0;0;0;0;0;0;0;80;100;0"))
    w.start()
    T.truthy(w.run(60, 1, function() return w.rentals:status(A).choosing end))
    T.truthy(w.run(400, 1, function() return w.rentals:rented(A) end))
    w.faults()
end)

T.test("what is said of a person goes with who he is", function()
    local Tenants = require("vcl_tenants")
    local calm, careful = {}, {}
    for seed = 1, 400 do
        local p = People.person(seed * 97, 0, 2000)
        local r, k = Tenants.reference(p), Tenants.keeps(p)
        calm[r], careful[k] = (calm[r] or 0) + 1, (careful[k] or 0) + 1
        if p.temper >= 72 then T.equal(r, "Quick to get angry") end
        if p.care < 40 then T.equal(k, "Careless") end
    end
    for _, n in pairs(calm) do T.truthy(n >= 20) end
    for _, n in pairs(careful) do T.truthy(n >= 20) end
end)
