-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL Compat inside the real entry script: the verdict comes first, and a save made by a later VCL stays as it is.
local T = require("vise_test")
local Ports = require("vcl_ports")
local LATER = "VCL|2|7\nP|villa.capri|1|2|0\nNEW|something"

T.test("the verdict on the host is written before anything else of VCL, and the script starts", function()
    T.logged("VCL|COMPAT|")
    T.logged("VCL|CORE|READY|")
    T.equal(T.log_count("VCL|COMPAT|MISSING"), 0)
    T.equal(T.log_count("VCL|COMPAT|SAVE_REFUSED"), 0)
end)

T.test("a save of a later VCL is not written over by the entry script", function()
    T.storage_seed("vcl", { [Ports.TRIAL_KEY] = { on = true, balance = 1000000, blocks = { [Ports.CORE_SAVE_NAME] = LATER } } })
    T.reload("vcl")
    T.wait(3000)
    T.logged("newer_schema")
    T.equal(T.storage_read("vcl")[Ports.TRIAL_KEY].blocks[Ports.CORE_SAVE_NAME], LATER)
end)

T.test("every block VCL opens goes through the keeper", function()
    T.equal(type(Ports.guard), "nil")          -- this file's own copy of the module: the keeper is the script's
    Ports.guard = function(store) store.kept = true return store end
    for _, s in ipairs({ Ports.store("Vice Coast Living"), Ports.home_slots()[1], Ports.architect_slots()[2], Ports.interior_slots()[2][4] }) do
        T.equal(s.kept, true)
    end
    Ports.guard = nil
end)
