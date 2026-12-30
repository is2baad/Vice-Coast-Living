-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL garages, the seams between their parts: what is paid when the save is almost full ; a car of somebody else under a
-- number we knew, after a load.
local T = require("vise_test")
local Play = require("vcl_garage_game")
local Store = require("vcl_garage_store")

-- The save is almost full, by one character more each time.
T.test("a look that is paid is his, however little room the save has left", function()
    local limit, paid, refused, bad = Store.LIMIT, 0, 0, {}
    for over = 0, 130 do
        Store.LIMIT = limit
        local g = Play.game({ blocks = 1 })
        g.start() Play.own(g) assert(g.garage:buy("belville", "paint")) g.run(1)
        assert(g.garage:buy("belville", "place")) g.run(1)
        -- Two cars alike: the second one is written by what it repeats of the first.
        local first = g.park("belville", 1) g.run(1)
        local second = g.bring("belville", 2)
        second.slots = table.clone(first.slots) g.run(0.1, true) g.w.get_out() g.run(1)
        local c = g.garage.d.cars[2]
        g.go(second.x + 2, second.y) g.run(1)
        local e = g.garage.live[c.uid].e
        local money = g.money
        Store.LIMIT = g.garage.store.bytes[1] + over
        local part = 0x11000000 + (g.w.cars[e].slots[g.w.P1] - 0x11000000) % 40 + 1
        local ok, why = g.garage:preview(c.uid, 1, part)
        if ok then g.run(1) ok, why = g.garage:confirm() end
        g.run(12)
        if g.garage.d.order then bad[#bad + 1] = over .. ":stuck paid=" .. (money - g.money) end
        local has = false
        for _, i in ipairs(require("vcl_garage").unpack(c.items)) do has = has or i == part end
        if g.money < money then paid = paid + 1 if not has then bad[#bad + 1] = over .. ":paid, not his" end
        else refused = refused + 1 if has then bad[#bad + 1] = over .. ":his, not paid" end end
        T.wait(1)
    end
    Store.LIMIT = limit
    T.equal(table.concat(bad, " ; "), "")
    T.truthy(paid > 0 and refused > 0)
end)

T.test("after a load, a number that is now the car of somebody else is left alone", function()
    local g = Play.game({ blocks = 1 })
    g.start() Play.own(g) g.run(1)
    local before = g.snapshot()                             -- (no car is kept in that save)
    g.park("belville", 1) g.run(1)
    g.start() g.run(8)
    local l = g.garage.live[g.garage.d.cars[1].uid]
    T.truthy(l and l.e and l.made, "made again by the script")
    local other = g.w.spawn("0x1111111111111111", 0, 0, 0, 0)
    g.w.cars[other.handle] = nil
    other.handle = l.e g.w.cars[l.e] = other                -- the game made its world again, and gave this number to another car
    g.load(before) g.run(4)
    T.equal(#g.garage.d.cars, 0)
    T.truthy(g.w.cars[other.handle] == other, "the car of somebody else is still there")
end)
