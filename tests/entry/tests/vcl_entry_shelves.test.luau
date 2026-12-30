-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The shelves of the garages: the real scripts beside the real entry script, over the real files of VISE (vise.storage).
local T = require("vise_test")
local Ports = require("vcl_ports")
local S = require("vcl_garage_store")
local Vault = require("vcl_garage_vault")

local function car(uid)
    local items = {}
    for i = 1, 146 do items[i] = (i * 7919 + uid * 104729 * (i % 5)) % 4294967296 end
    return { uid = uid, place = "belville", spot = uid, at = "i", model = "0xBF0A70C52349C98F", plate = "VCL " .. uid, ptype = 0, size = "", state = { dirt = 0, inside = 0, mud = 0, fuel = 0.5 },
        items = S.pack(items), block = 1, rev = 1 }
end
local function file(n) return (T.storage_read("vcl_garage_shelf_" .. n)) or {} end
local function holding(key) local n = 0 for i = 1, Vault.SHELVES do if file(i)[key] then n = n + 1 end end return n end
local function open()
    local v = Vault.new({ shelves = Vault.lent(vise.exports) })
    for _ = 1, 20 do v:tick(0.1) end
    return v
end

T.test("a look written on the shelves is in two files, and is trusted only after a start that read it there", function()
    local c, v = car(1), open()
    T.equal(v:usable(), Vault.SHELVES)
    local ref = Vault.ref(c.model, c.items)
    for _ = 1, 4 do if v:put(ref, c.model, c.items, "", "TEST") then break end end
    T.equal(v:copies(ref), 2) T.equal(v:safe(ref, c.model), false)
    T.wait(3000)
    T.equal(holding("c1." .. ref), 2)
    T.equal(open():safe(ref, c.model), false, "another look at the same shelves is no proof")
    for i = 1, Vault.SHELVES do T.reload("vcl_garage_shelf_" .. i) end
    T.wait(500)
    v = open()
    T.equal(v:get(ref, c.model), c.items) T.equal(v:safe(ref, c.model), true)
    -- One file is lost.
    for i = 1, Vault.SHELVES do if file(i)["c1." .. ref] then T.storage_seed("vcl_garage_shelf_" .. i, {}) T.reload("vcl_garage_shelf_" .. i) break end end
    T.wait(500)
    v = open()
    T.equal(v:copies(ref), 1) T.equal(v:safe(ref, c.model), false) T.equal(v:get(ref, c.model), c.items)
end)

T.test("the entry script finds its shelves, whatever starts first, and copies there the cars its save holds, in a trial apart from the others", function()
    local cars = { car(1), car(2), car(3) }
    local text = S.encode({ garages = { belville = { places = 2 } }, cars = cars, top = 3 }, 1, { rev = 3 })
    T.storage_seed("vcl", { [Ports.TRIAL_KEY] = { on = true, balance = 1000000, blocks = { [S.NAMES[1]] = text } } })
    T.reload("vcl")
    T.wait(20000)
    T.equal(T.log_count("VCL|GARAGE|ERROR"), 0) T.equal(T.log_count("VCL|VAULT|MISSING"), 0)
    for i = 1, Vault.SHELVES do T.logged("VCL|VAULT|SHELF|" .. i .. "|looks=") end
    for _, c in ipairs(cars) do T.equal(holding("t1." .. Vault.ref(c.model, c.items)), 2) end
    local after = S.decode(T.storage_read("vcl")[Ports.TRIAL_KEY].blocks[S.NAMES[1]])
    T.equal(#after.cars, 3) T.truthy(after.story)
    for i, c in ipairs(after.cars) do T.equal(c.thin, nil) T.truthy(c.items == cars[i].items) end
end)
