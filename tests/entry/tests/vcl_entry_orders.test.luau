-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The orders VCL Studio leaves about the homes at doors, read by the entry script itself: real storage file,
-- real script, a fake game. A file of its own: the script starts with the storage seeded here.
-- The fake game has no save game, so VCL would never be ready: the script is run in its trial mode, where the
-- save is a value of the same storage. The trial game has its own list of homes and reads its own orders.
local T = require("vise_test")
local Remote = require("vcl_remote")
local Orders = require("vcl_remote_orders")
local Buildings = require("vcl_buildings")
local Methods = require("vcl_methods")
local Ports = require("vcl_ports")
local LIST = Remote.KEY .. "_trial"

-- A building where homes are made at doors (not built inside), and one whose apartments are built inside.
local function sites()
    local open, built = nil, nil
    for _, b in ipairs(Buildings.LIST) do
        if b.verified == false and not open and Methods.spot(b, 1) then open = b end
        if b.verified ~= false and not built then built = b end
    end
    return open, built
end

T.test("orders left by VCL Studio are applied once a save is loaded, said back one by one, and emptied", function()
    local open, built = sites()
    T.truthy(open ~= nil)
    T.truthy(built ~= nil)
    local list = {}
    Remote.create(list, { x = 4000, y = 4000, z = 20, heading = 1 }, { w = 8, d = 6 })
    Remote.create(list, { x = 4300, y = 4000, z = 20, heading = 1 }, { w = 10, d = 8 })
    T.storage_seed("vcl", {
        [Ports.TRIAL_KEY] = { on = true, balance = 1000000, blocks = {} },
        [LIST] = Remote.write(list),
        [Orders.KEY .. "_trial"] = { mode = "trial", orders = {
            ["remote.1"] = "1230x950",             -- a new size, put on the half metre
            ["remote.2"] = "1000x800",             -- the size it already has
            ["remote.9"] = "800x600",              -- no such home
            ["remote.3"] = "200x600",              -- too small for the shell
            [open.id .. "@1"] = "900x700",         -- a new home at the first door of a building
            [built.id .. "@9"] = "900x700",        -- a door this building does not have
            ["nowhere.at.all@1"] = "900x700",
        } },
        -- VCL Studio left a plan with the order for the new home, and one with an order that will be refused
        [Orders.STUDIO_KEY .. "_trial"] = { outbox = {}, inbox = {
            [open.id .. "@1"] = { format = "vcl-project", version = 2, property = { id = open.id .. "@1", name = "T3" },
                models = { "prop_am_chair_01a" }, items = { { 1, 1, 2, -1, 90, 0 } }, walls = { { -4.5, 3, 4.5, 3, -1, "a", 1.6, 0.9 } } },
            [built.id .. "@9"] = { format = "vcl-project", version = 1, property = { id = built.id .. "@9", name = "No" }, models = {}, items = {} },
        } },
    })
    T.reload("vcl")
    T.wait(6000)
    T.equal(T.log_count("VCL|REMOTE|ERROR"), 0)
    T.logged("VCL|REMOTE|ORDER|remote.1|applied|1250x950")
    T.logged("VCL|REMOTE|RESIZE|remote.1|12.5x9.5")
    T.logged("VCL|REMOTE|ORDER|remote.2|applied|1000x800")
    T.logged("VCL|REMOTE|ORDER|remote.9|refused|unknown|800x600")
    T.logged("VCL|REMOTE|ORDER|remote.3|refused|too_small|200x600")
    T.logged("VCL|REMOTE|ORDER|" .. open.id .. "@1|created|remote.3|900x700")
    T.logged("VCL|REMOTE|ORDER|" .. built.id .. "@9|refused|bad_target|900x700")
    T.logged("VCL|REMOTE|ORDER|nowhere.at.all@1|refused|unknown|900x700")
    T.logged("VCL|REMOTE|ORDERS|read=7|emptied=true")

    local data, there = T.storage_read("vcl")
    T.truthy(there)
    -- the orders are gone, their mode stays
    T.equal(data[Orders.KEY .. "_trial"].mode, "trial")
    T.equal(data[Orders.KEY .. "_trial"].orders, nil)
    -- what was done with each
    local status = data[Orders.STATUS_KEY .. "_trial"]
    T.equal(status["remote.1"], "applied|1250x950")
    T.equal(status["remote.9"], "refused|unknown|800x600")
    T.equal(status[open.id .. "@1"], "created|remote.3|900x700")
    T.equal(status[built.id .. "@9"], "refused|bad_target|900x700")
    -- the plan left with the order now waits for the home the game created, under that home's name; the plan of
    -- the refused order stays where the Studio left it
    T.logged("VCL|REMOTE|PLAN|" .. open.id .. "@1|remote.3|kept=true")
    local inbox = data[Orders.STUDIO_KEY .. "_trial"].inbox
    T.equal(inbox[open.id .. "@1"], nil)
    T.equal(inbox["remote.3"].property.id, "remote.3")
    T.equal(inbox["remote.3"].items[1][2], 1)
    T.equal(#inbox["remote.3"].walls, 1)
    T.equal(inbox[built.id .. "@9"].property.id, built.id .. "@9")
    T.equal(T.log_count("VCL|REMOTE|PLAN|"), 1)
    -- the list of homes the game keeps has the new room and the new home
    local kept = Remote.read(data[LIST])
    T.equal(#kept, 3)
    T.equal(Remote.find(kept, 1).w, 12.5)
    T.equal(Remote.find(kept, 1).d, 9.5)
    T.equal(Remote.find(kept, 3).w, 9)
    T.equal(Remote.find(kept, 3).site, open.id)
    T.equal(Remote.find(kept, 3).unseen, true)
    -- and the Studio is told of the three homes, none owned in this save
    local homes = data[Orders.HOMES_KEY .. "_trial"]
    T.equal(homes.mode, "trial")
    T.truthy(string.find(homes.homes["remote.1"], "1250x950|0|-|", 1, true) == 1)
    T.truthy(string.find(homes.homes["remote.3"], "900x700|0|" .. open.id .. "|", 1, true) == 1)
end)

T.test("read once: at the next load nothing is applied again, and a change made in the game stays", function()
    local before = T.log_count("VCL|REMOTE|ORDER|")
    T.reload("vcl")
    T.wait(6000)
    T.equal(T.log_count("VCL|REMOTE|ORDER|"), before)
    T.equal(T.log_count("VCL|REMOTE|ERROR"), 0)
end)

T.test("orders written for the real game are left where they are by the trial game", function()
    local data = T.storage_read("vcl")
    -- what belongs to the real game, under its own names: the trial game must not read or write any of it
    local real = {
        [Orders.KEY] = { mode = "real", orders = { ["remote.2"] = "500x500" } },
        [Orders.STATUS_KEY] = { ["remote.1"] = "applied|700x700" },
        [Orders.HOMES_KEY] = { mode = "real", homes = { ["remote.1"] = "700x700|1|-|Mine" } },
        [Orders.STUDIO_KEY] = { inbox = {}, outbox = { mark = "real" } },
    }
    for k, v in pairs(real) do data[k] = v end
    data[Orders.KEY .. "_trial"] = { mode = "real", orders = { ["remote.1"] = "800x600" } }
    T.storage_seed("vcl", data)
    T.reload("vcl")
    T.wait(6000)
    T.logged("VCL|REMOTE|ORDERS|kept for the other mode|real")
    T.equal(T.log_count("VCL|REMOTE|ORDER|remote.1|applied|800x600"), 0)
    local after = T.storage_read("vcl")
    T.equal(after[Orders.KEY .. "_trial"].orders["remote.1"], "800x600")
    T.equal(Remote.find(Remote.read(after[LIST]), 1).w, 12.5)
    T.equal(after[Orders.KEY].orders["remote.2"], "500x500")
    T.equal(after[Orders.STATUS_KEY]["remote.1"], "applied|700x700")
    T.equal(after[Orders.HOMES_KEY].mode, "real")
    T.equal(after[Orders.HOMES_KEY].homes["remote.1"], "700x700|1|-|Mine")
    T.equal(after[Orders.STUDIO_KEY].outbox.mark, "real")
end)

T.test("no room builder in this edition: a home is made at a door of The Borough like at any other", function()
    T.storage_seed("vcl", {
        [Ports.TRIAL_KEY] = { on = true, balance = 1000000, blocks = {} },
        [Orders.KEY .. "_trial"] = { mode = "trial", orders = { ["borough@1"] = "900x700" } },
    })
    T.reload("vcl")
    T.wait(6000)
    T.logged("VCL|REMOTE|ORDER|borough@1|created|remote.1|900x700")
    T.equal(T.log_count("VCL|REMOTE|ERROR"), 0)
end)
