-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Two saves of one player, and a settings file VISE cannot write, with the real entry script. The fake game has no save
-- games: the script runs in its trial mode, whose blocks stand for those of a save.
local T = require("vise_test")
local Remote = require("vcl_remote")
local Orders = require("vcl_remote_orders")
local Buildings = require("vcl_buildings")
local Methods = require("vcl_methods")
local Ports = require("vcl_ports")
local LIST = Remote.KEY .. "_trial"
local CORE = Ports.CORE_SAVE_NAME

local function start(list, blocks)
    T.storage_seed("vcl", { [Ports.TRIAL_KEY] = { on = true, balance = 1000000, blocks = blocks }, [LIST] = Remote.write(list) })
    T.reload("vcl")
    T.wait(8000)
    return (T.storage_read("vcl"))
end

-- Save A owns the home; the player removes it while save B is loaded; save A is loaded again.
local function back(unseen)
    local list = {}
    local h = Remote.create(list, { x = 4000, y = 4000, z = 20, heading = 1 }, { w = 8, d = 6, site = "tower", unseen = unseen, finish = Remote.NEW })
    local a = start(list, { [CORE] = "VCL|1|5\nP|remote.1|350000|0|0" })[Ports.TRIAL_KEY].blocks
    T.truthy(string.find(a[CORE], "D|remote.1|home|", 1, true), "the save keeps its own record")
    Remote.remove(list, h.n)
    start(list, {})
    local n = T.log_count("VCL|REMOTE|KEEP|restored|remote.1|ok")
    local homes = Remote.read(start(list, a)[LIST])
    T.equal(T.log_count("VCL|REMOTE|KEEP|restored|remote.1|ok") - n, 1)
    T.equal(#homes, 1) T.equal(homes[1].x, 4000) T.equal(homes[1].unseen, true)
end
T.test("a home of this save removed in another one comes back", function() back(nil) end)
T.test("so does one that was bought from the list and never opened", function() back(true) end)

T.test("a home VISE cannot write is not made: nothing to buy, and the order is told so", function()
    local open = nil
    for _, b in ipairs(Buildings.LIST) do if b.verified == false and not open and Methods.spot(b, 1) then open = b end end
    local full = { [Ports.TRIAL_KEY] = { on = true, balance = 1000000, blocks = {} },
        [Orders.KEY .. "_trial"] = { mode = "trial", orders = { [open.id .. "@1"] = "900x700" } } }
    -- no key is left for the list of the homes (VISE takes 256): the ones the script writes at start are already there
    for _, k in ipairs({ Ports.ALIVE_KEY }) do full[k] = 1 end
    local n = 0
    for _ in pairs(full) do n += 1 end
    for i = n + 1, 256 do full["fill" .. i] = 1 end
    T.storage_seed("vcl", full)
    local made, undone = T.log_count("VCL|REMOTE|CREATE_AT|"), T.log_count("VCL|REMOTE|CREATE|not kept|")
    T.reload("vcl")
    T.wait(8000)
    T.equal(T.log_count("VCL|REMOTE|CREATE|not kept|") - undone, 1)
    T.equal(T.log_count("VCL|REMOTE|CREATE_AT|") - made, 0)
    T.logged("VCL|REMOTE|ORDER|" .. open.id .. "@1|refused|not_kept|900x700")
    T.logged("VCL|REMOTE|SAVE|homes=1|false")
    T.equal((T.storage_read("vcl"))[LIST], nil)
end)
