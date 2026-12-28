-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The trial tools of the rental life: each event of a tenant on demand, through the rows of the trial menu, with the
-- line it writes in the log. They hurry what the modules do by themselves: the money stays right.
local T = require("vise_test")
local W = require("vcl_life_world")
local Tools = require("vcl_trial_tools")
local A = W.A

local function fresh(rented)
    local w = W.world({ visitors = true })
    w.tools = Tools.new({ life = w.life, core = w.core, rentals = w.rentals, log = function(s) table.insert(w.logs, s) end, say = function() end,
        move = function() end, hold = function() end, collide = function() end, ground = function() return true end,
        here = function() return w.me.x, w.me.y, w.me.z, w.me.h end })
    -- As vcl.luau does: the tools first, then the leases at their pace.
    function w.play(ticks)
        for _ = 1, ticks do
            T.wait(0)
            w.tools:tick(1)
            w.tick(w.tools:pace())
        end
    end
    function w.press(...)
        local menu = w.tools:row(w.UI).menu
        for i, label in ipairs({ ... }) do
            local found
            for _, r in ipairs(menu.rows) do if r.label:sub(1, #label) == label then found = r break end end
            T.truthy(found, "a row: " .. label)
            if i == select("#", ...) then found.fn() else menu = found.menu end
        end
        return w.said
    end
    w.buy(A)
    w.name = w.core.index[A].name
    if rented then w.let(A) end
    return w
end

T.test("people come at once ; the days jump, the rent is paid once", function()
    local w = fresh()
    w.thing(A, "prop_am_bed_double_01a", 1, 3)
    w.press(w.name, "People come")
    w.play(2)
    T.truthy(w.rentals:status(A).choosing, w.said)
    T.truthy(w.logged("VCL|TRIAL|VISITORS|" .. A))
    local p = w.life.tenants:candidates(A)[1]
    T.truthy(w.life.tenants:choose(A, p.seed))
    w.play(2)
    local before = w.money
    w.press("Jump 30 days")
    w.play(64)
    T.equal(w.rentals:status(A).count, 1)
    T.equal(w.money - before, p.rent)
    T.truthy(w.logged("VCL|TRIAL|JUMPED"))
    T.equal(w.tools:pace(), 1, "ordinary time again")
    w.faults()
end)

T.test("each kind of wish, before the first ones are due", function()
    for _, kind in ipairs({ "paint", "floor", "light", "piece" }) do
        local w = fresh(true)
        for _, k in ipairs(Tools.KINDS) do if k[1] == kind then w.press(w.name, "The tenant asks for", k[2]) end end
        w.play(5)
        local wish = w.life.tenants:wish(A)
        T.equal(wish and wish.kind, kind)
        T.truthy(w.logged("VCL|TENANT|WISH|" .. A .. "|" .. kind))
        w.faults()
    end
end)

T.test("a complaint, a late rent that is paid in the end, a departure", function()
    local w = fresh(true)
    w.press(w.name, "The tenant complains")
    w.play(4)
    T.equal(w.life.tenants:conflict(A) and w.life.tenants:conflict(A).level, 1)
    w.press(w.name, "The next rent is late")
    w.play(4)
    T.truthy(w.logged("VCL|RENT|LATE|" .. A))
    local before = w.money
    w.press("Jump 30 days")
    w.press("Jump 10 days")
    w.play(90)
    T.truthy(w.money > before, "paid, later")
    w.press(w.name, "The tenant moves out")
    w.play(8)
    T.equal(w.rentals:status(A), nil)
    T.truthy(w.logged("VCL|TENANT|GONE|" .. A .. "|moved out"))
    w.faults()
end)

T.test("furious: the steps of a conflict, each after its warning", function()
    local w = fresh(true)
    w.press(w.name, "The tenant is furious")
    w.play(4)
    T.truthy(w.logged("VCL|TENANT|CONFLICT|" .. A .. "|level=1"))
    w.press("Jump 10 days")
    w.play(24)
    T.truthy(w.logged("VCL|TENANT|CONFLICT|" .. A .. "|level=2"))
    w.faults()
end)
