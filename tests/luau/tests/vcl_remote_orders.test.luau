-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- What VCL Studio asks about the rooms of the homes at doors, and what the game tells it.
local T = require("vise_test")
local Remote = require("vcl_remote")
local Orders = require("vcl_remote_orders")

local SPOT = { x = -722.48, y = -1182.10, z = 6.36, heading = 5.938 }

T.test("a size is written in centimetres and read back as the room the game builds", function()
    T.equal(Orders.size_text(8, 6.5), "800x650")
    local room = Orders.room("800x650")
    T.equal(room.w, 8)
    T.equal(room.d, 6.5)
    -- on the half metre, as every room the player sets himself
    local r2 = Orders.room("1230x470")
    T.equal(r2.w, 12.5)
    T.equal(r2.d, 4.5)
    T.equal(Orders.size_text(r2.w, r2.d), "1250x450")
end)

T.test("a size the shell cannot build, or one that is not a size, is refused with a reason", function()
    for _, text in ipairs({ "", "800", "800x", "x600", "8x6m", "800x600x300", "-800x600", "8.5x6", "0800x0600 ", "9999999x600" }) do
        local room, why = Orders.room(text)
        T.equal(room, nil)
        T.equal(why, "bad_size")
    end
    local small, why1 = Orders.room("200x600")
    T.equal(small, nil)
    T.equal(why1, "too_small")
    local large, why2 = Orders.room("800x2600")
    T.equal(large, nil)
    T.equal(why2, "too_large")
    local none, why3 = Orders.room(nil)
    T.equal(none, nil)
    T.equal(why3, "bad_size")
end)

T.test("a target names a home, or a door of a building; anything else names nothing", function()
    local a = Orders.target("remote.7")
    T.equal(a.kind, "resize")
    T.equal(a.n, 7)
    local b = Orders.target("ocean.view-2@3")
    T.equal(b.kind, "create")
    T.equal(b.site, "ocean.view-2")
    T.equal(b.door, 3)
    for _, key in ipairs({ "remote.0", "remote.", "remote.x", "remote.1.2", "Remote.1", "site@0", "site@5", "site@", "@1", "site@1@2",
        "si te@1", "borough.apt1", "" }) do
        T.equal(Orders.target(key), nil)
    end
    T.equal(Orders.target(12), nil)
end)

T.test("orders are read in a fixed order, each with the room it asks for", function()
    local orders, refused = Orders.read({ mode = "real", orders = {
        ["tower.b@2"] = "600x500", ["remote.12"] = "1000x800", ["remote.3"] = "800x650", ["tower.a@1"] = "1230x470",
    } }, "real")
    T.equal(#refused, 0)
    T.equal(#orders, 4)
    T.equal(orders[1].target, "remote.3")
    T.equal(orders[1].w, 8)
    T.equal(orders[1].d, 6.5)
    T.equal(orders[1].text, "800x650")
    T.equal(orders[2].target, "remote.12")
    T.equal(orders[3].target, "tower.a@1")
    T.equal(orders[3].text, "1250x450")            -- the size said back is the one built
    T.equal(orders[3].site, "tower.a")
    T.equal(orders[3].door, 1)
    T.equal(orders[4].target, "tower.b@2")
end)

T.test("what cannot be read is refused one by one, and never spoils the rest", function()
    local orders, refused = Orders.read({ mode = "real", orders = {
        ["remote.1"] = "800x600", ["remote.2"] = "200x600", ["nowhere"] = "800x600", ["remote.4"] = 800,
        ["BAD KEY"] = "800x600", [7] = "800x600",
    } }, "real")
    T.equal(#orders, 1)
    T.equal(orders[1].target, "remote.1")
    local by = {}
    for _, r in ipairs(refused) do by[r.target] = r end
    T.equal(by["remote.2"].code, "too_small")
    T.equal(by["remote.2"].text, "200x600")
    T.equal(by["nowhere"].code, "bad_target")
    T.equal(by["remote.4"].code, "bad_size")
    T.equal(by["remote.4"].text, "")               -- what was sent was not a size text: nothing is said back
    T.equal(by["BAD KEY"], nil)                     -- a key that could not be written back is left out
    T.equal(#refused, 3)
end)

T.test("an order written for the other game (real / trial) is never applied", function()
    local orders, refused = Orders.read({ mode = "trial", orders = { ["remote.1"] = "800x600" } }, "real")
    T.equal(#orders, 0)
    T.equal(#refused, 1)
    T.equal(refused[1].code, "mode")
    local o2, r2 = Orders.read({ orders = { ["remote.1"] = "800x600" } }, "real")      -- no mode said: not ours
    T.equal(#o2, 0)
    T.equal(r2[1].code, "mode")
end)

T.test("nothing stored, or something that is not orders, reads as no order at all", function()
    for _, stored in ipairs({ false, "x", 3, {}, { mode = "real" }, { mode = "real", orders = "x" } }) do
        local orders, refused = Orders.read(stored, "real")
        T.equal(#orders, 0)
        T.equal(#refused, 0)
    end
    local orders, refused = Orders.read(nil, "real")
    T.equal(#orders, 0)
    T.equal(#refused, 0)
end)

T.test("more orders than the game reads at once: the rest is refused, not dropped silently", function()
    local stored = { mode = "real", orders = {} }
    for n = 1, Orders.MAX + 3 do stored.orders["remote." .. n] = "800x600" end
    local orders, refused = Orders.read(stored, "real")
    T.equal(#orders, Orders.MAX)
    T.equal(#refused, 3)
    for _, r in ipairs(refused) do T.equal(r.code, "too_many") end
end)

T.test("the game tells the Studio its homes: room, whether this save owns them, building, name", function()
    local list = {}
    local a = Remote.create(list, SPOT, { w = 8, d = 6.5 })
    local b = Remote.create(list, { x = SPOT.x + 300, y = SPOT.y, z = SPOT.z, heading = 0 }, { w = 12, d = 10, site = "tower.a" })
    Remote.rename(list, b.n, "Loft 2")
    local report = Orders.homes(list, function(id) return id == Remote.id(b) end, "trial")
    T.equal(report.mode, "trial")
    T.equal(report.homes[Remote.id(a)], "800x650|0|-|Private home 1")
    T.equal(report.homes[Remote.id(b)], "1200x1000|1|tower.a|Loft 2")
    -- one line that changes when, and only when, the report changes
    local line = Orders.line(report)
    T.equal(Orders.line(Orders.homes(list, function(id) return id == Remote.id(b) end, "trial")), line)
    T.truthy(Orders.line(Orders.homes(list, function() return false end, "trial")) ~= line)
    Remote.resize(list, a.n, 9, 6.5)
    T.truthy(Orders.line(Orders.homes(list, function(id) return id == Remote.id(b) end, "trial")) ~= line)
    T.truthy(Orders.line(Orders.homes(list, function(id) return id == Remote.id(b) end, "real")) ~= line)
    -- no home: an empty report, still with its mode
    local none = Orders.homes({}, nil, "real")
    T.equal(none.mode, "real")
    T.equal(next(none.homes), nil)
end)

T.test("a plan left with an order follows the home the order made, and nothing else moves", function()
    local box = { outbox = {}, inbox = {
        ["tower.a@2"] = { format = "vcl-project", property = { id = "tower.a@2", name = "T3" }, items = {} },
        ["remote.1"] = { format = "vcl-project", property = { id = "remote.1" }, items = {} },
    } }
    T.equal(Orders.plan(box, "tower.a@1", "remote.4"), false)      -- nothing was left for that door
    T.equal(Orders.plan(box, "tower.a@2", "remote.4"), true)
    T.equal(box.inbox["tower.a@2"], nil)
    T.equal(box.inbox["remote.4"].property.id, "remote.4")
    T.equal(box.inbox["remote.4"].property.name, "T3")
    T.equal(box.inbox["remote.1"].property.id, "remote.1")
    T.equal(Orders.plan(box, "tower.a@2", "remote.4"), false)      -- moved once
    T.equal(Orders.plan(box, "remote.1", "remote.1"), false)
    T.equal(Orders.plan(nil, "a@1", "remote.1"), false)
    T.equal(Orders.plan({ inbox = { ["a@1"] = "junk" } }, "a@1", "remote.1"), false)
end)
