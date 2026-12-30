-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The files VISE keeps for VCL at their real limit, 64 KiB each, with the real vise.storage and the real scripts: the six shelves of the garages, then
-- the settings of VCL. Nothing that was kept is lost, what is refused is told, and VCL starts.
local T = require("vise_test")
local Ports = require("vcl_ports")
local S = require("vcl_garage_store")
local Vault = require("vcl_garage_vault")

local seed = 9
local function rnd(n) seed = seed * 48271 % 2147483647 return math.floor(seed / 32768) % n end
local function look(n)
    local items = {}
    for i = 1, 146 do items[i] = i % 9 == 0 and rnd(32768) * 65536 + rnd(32768) or (i * 7919 + n % 20 * 104729 * (i % 5)) % 4294967296 end
    return string.format("0x%08X%08X", 77 + n % 20, 991 * (n % 20)), S.pack(items)
end
local function open()
    local v = Vault.new({ shelves = Vault.lent(vise.exports), space = "t" })
    for _ = 1, 20 do v:tick(0.1) end
    return v
end
local function again() for i = 1, Vault.SHELVES do T.reload("vcl_garage_shelf_" .. i) end T.wait(500) end
local function put(v, l, story)
    for _ = 1, 4 do
        local ok = v:put(l.ref, l.model, l.items, "222.546.151", story)
        if ok ~= nil then return ok end
    end
end
local all = {}
local function whole(v, what)
    local n = 0
    for i, l in ipairs(all) do
        if i % 20 == 0 then T.wait(16) end
        T.equal(v:get(l.ref, l.model), l.items, what .. ": look " .. i)
        if v:copies(l.ref) == 2 then n += 1 end
    end
    return n
end

T.test("the six files are filled to 64 KiB: the look that does not go in is refused, all the others are there after a start", function()
    local v = open()
    for n = 1, 400 do
        local model, items = look(n)
        local l = { model = model, items = items, ref = Vault.ref(model, items) }
        if not put(v, l, "0A1B2C3D") then break end
        all[n] = l
        T.wait(16)
    end
    vise.log("SAY|looks in the six files, twice each: " .. #all .. "|bytes " .. table.concat(v.used, " "))
    T.truthy(#all > 200 and #all < 300, "looks: " .. #all)
    for i = 1, Vault.SHELVES do T.truthy(v.used[i] > 64000 and v.used[i] <= 65536, "file " .. i .. ": " .. v.used[i]) end
    again()
    T.equal(whole(open(), "after a start"), #all)
end)

local function save(cars) return { on = true, balance = 1000000, blocks = { [S.NAMES[1]] = S.encode({ garages = { belville = { places = 2 } }, cars = cars, top = #cars }, 1, { rev = 3 }) } } end
local function cars(n, from)
    local out = {}
    for i = 1, n do
        local model, items = look(from + i)
        out[i] = { uid = i, place = "belville", spot = i, at = "i", model = model, plate = "VCL " .. i, ptype = 0, size = "", state = { dirt = 0, inside = 0, mud = 0, fuel = 0.5 }, items = items, block = 1, rev = 1 }
    end
    return out
end
T.test("another story, with the files full: second copies of looks it does not use make room, no look is lost, and its cars get their two copies", function()
    local mine = cars(5, 1000)
    T.storage_seed("vcl", { [Ports.TRIAL_KEY] = save(mine) })
    T.reload("vcl")
    T.wait(40000)
    T.equal(T.log_count("VCL|GARAGE|ERROR"), 0)
    again()
    local v = open()
    for _, c in ipairs(mine) do T.equal(v:copies(Vault.ref(c.model, c.items)), 2) end
    local twice = whole(v, "beside another story")
    vise.log("SAY|looks of the other story still there twice: " .. twice .. " of " .. #all)
    T.truthy(twice < #all)
    T.equal(T.log_count("VCL|VAULT|VAULT_FULL"), 0)
    T.equal(T.log_count("VAULT_FULL"), 0)
end)

T.test("the files hold only last copies: the cars stay whole in the save, and it is told in the log once", function()
    local v, n, dry = open(), 0, 0
    -- One copy of so many looks that no second one is left to give.
    for k = 1, 600 do
        local model, items = look(2000 + k)
        local l = { model = model, items = items, ref = Vault.ref(model, items) }
        if not v:_write(l.ref, "1|" .. string.sub(model, 3) .. "||0A1B2C3D|" .. items, model) then
            dry = v:spare({}, 8) == 0 and dry + 1 or 0
            if dry == 1 then again() v = open() elseif dry > 1 then break end   -- (a first copy counts once it was read from its file)
        else n += 1 end
        T.wait(16)
    end
    again()
    local mine = cars(5, 5000)
    T.storage_seed("vcl", { [Ports.TRIAL_KEY] = save(mine) })
    local was = T.log_count("VAULT_FULL")
    T.reload("vcl")
    T.wait(40000)
    vise.log("SAY|single looks added: " .. n .. "|told " .. T.log_count("VAULT_FULL") - was)
    T.equal(T.log_count("VAULT_FULL") - was, 1)
    whole(open(), "single copies")
    local after = S.decode(T.storage_read("vcl")[Ports.TRIAL_KEY].blocks[S.NAMES[1]])
    T.equal(#after.cars, 5)
    for i, c in ipairs(after.cars) do T.equal(c.thin, nil) T.truthy(c.items == mine[i].items) end
end)
