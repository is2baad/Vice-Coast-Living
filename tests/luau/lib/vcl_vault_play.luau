-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The store of the garages over a pretend save and pretend shelves, for the tests of the vault. Cars are made up, but alike as real ones are (measured
-- on 24 cars of 10 models, 29 Dec 2026): two cars of one model share about 120 parts of 146, two models about 80 ; a car takes 470 characters in a block.
-- p = Play.new() ; p.text: the save as the game would write it now ; p.start(save): the game starts and loads it ; p.load(save): it loads another one
local S = require("vcl_garage_store")
local Vault = require("vcl_garage_vault")
local Shelves = require("vcl_shelf_world")
local Play = {}
function Play.wait(n) require("vise_test").wait(n) end

local seed = 7
function Play.seed(n) seed = n end
local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648 return math.floor(seed / 65536) % n end          -- (the low digits of such a number come round too soon)
Play.rnd = rnd
local function part() return rnd(2048) * 2097152 + rnd(2048) * 1024 + rnd(1024) end
-- The parts of a car: those all share, those of its model, its own.
local models = {}
local function made(n)
    local s = 1000 + n * 77
    return function() s = (s * 1103515245 + 12345) % 2147483648 local a = math.floor(s / 8) % 65536 s = (s * 1103515245 + 12345) % 2147483648 return a * 65536 + math.floor(s / 8) % 65536 end
end
local function model(n)
    if not models[n] then
        local all, own, items = made(0), made(n), {}
        for i = 1, 146 do local a, b = all(), own() items[i] = i % 20 < 11 and a or b end
        models[n] = { name = string.format("0x%08X%08X", own(), own()), items = items }
    end
    return models[n]
end
function Play.look(n)
    local items = table.clone(model(n).items)
    for _ = 1, 4 do local at = rnd(140) for i = 1, 6 do items[at + i] = part() end end
    return S.pack(items), model(n).name
end
Play.PLACES = { "belville", "pk_at_m7173_447", "pk_villa_mansion", "pk_at_m346_852", "pk_at_m1040_1112" }
function Play.car(uid, n)
    local items, name = Play.look(n or rnd(20) + 1)
    return { uid = uid, place = Play.PLACES[rnd(#Play.PLACES) + 1], spot = uid, at = "i", model = name, plate = string.format("%02X%02X  %03d", rnd(256), rnd(256), rnd(1000)), ptype = rnd(4), mod = rnd(9) == 0 or nil,
        state = { dirt = rnd(101) / 100, inside = rnd(101) / 100, mud = rnd(101) / 100, fuel = rnd(101) / 100, engine = rnd(4) == 0 and 60 or nil, body = nil, tires = nil }, size = rnd(5) > 0 and "222.546.151" or "", items = items }
end
local function fill(c) if c.state.engine then c.state.body, c.state.tires = c.state.body or 90, c.state.tires or 5 end return c end

function Play.clone(t) local o = {} for k, v in pairs(t) do o[k] = v end return o end
local clone = Play.clone
-- What a car is, as a text.
function Play.said(c, items)
    local s = {}
    for _, k in ipairs({ "dirt", "inside", "mud", "fuel" }) do s[#s + 1] = math.floor((c.state[k] or 0) * 100 + 0.5) end
    for _, k in ipairs({ "engine", "body", "tires" }) do s[#s + 1] = c.state[k] or "-" end
    return table.concat({ c.uid, c.place, c.spot, c.at, c.model, c.plate, c.ptype, tostring(c.mod), c.size, table.concat(s, "."), items or c.items }, "|")
end

function Play.new(o)
    o = o or {}
    local p = { gen = 0, text = {}, w = o.vault ~= false and Shelves.new(o.n or 6, o.limit) or nil, fail = {}, said = {}, logs = 0 }
    p.stores = {}
    for b = 1, 3 do
        p.stores[b] = { load = function() return p.gen, p.text[b], nil end, save = function(g, text)
            assert(g == p.gen and #text <= 4096)
            if p.fail[b] then return false end
            p.text[b] = text
            if p.tap then p.tap("save") end
            return true
        end }
    end
    local function log(l) p.said[#p.said + 1] = l end
    function p.heard(word) for _, l in ipairs(p.said) do if l:find(word, 1, true) then return true end end return false end
    -- text: what the save holds (nil: a new story)
    function p.load(text, wait)
        Play.wait(1)
        p.gen, p.text = p.gen + 1, clone(text or {})
        local d, why = p.s:load(p.gen)
        assert(d, why)
        p.d = d
        if wait ~= false then p.tick(1) end
        return d
    end
    function p.start(text, wait)
        if p.w then p.w.restart() end
        p.v = p.w and Vault.new({ shelves = p.w.shelves, log = log }) or nil
        p.s = S.new(p.stores, log, { vault = p.v, paint = function(items) return items:sub(6, 10) end, seed = function() return rnd(30000) * 30000 + rnd(30000) end })
        return p.load(text, wait)
    end
    function p.tick(seconds) for i = 1, math.ceil(seconds / 0.1) do if i % 10 == 0 then Play.wait(1) end p.s:tick(0.1, p.d) end end
    -- Until the archive has nothing to do.
    function p.rest() for _ = 1, #p.d.cars * 0.7 + 8 do p.tick(1) if p.s.idle > #p.d.cars then break end end end
    function p.add(c)
        Play.wait(1)
        fill(c)
        p.d.cars[#p.d.cars + 1] = c
        local ok, code = p.s:put(p.d, c, nil)
        if not ok then table.remove(p.d.cars) end
        return ok, code
    end
    -- change: fields ; as vcl_garage does it
    function p.set(c, change)
        Play.wait(1)
        local was = clone(c)
        for k, v in pairs(change) do c[k] = v end
        local ok, code = p.s:put(p.d, c, was)
        if not ok then
            for k in pairs(c) do if was[k] == nil then c[k] = nil end end
            for k, v in pairs(was) do c[k] = v end
        end
        return ok, code
    end
    -- Cars until four in a row are refused. Why the last one was.
    function p.fill()
        local no, why = 0, nil
        while no < 4 do
            local ok, code = p.add(Play.car(p.top()))
            if ok then no = 0 else no, why = no + 1, code end
        end
        return why
    end
    function p.erase(c) Play.wait(1) return p.s:erase(p.d, c) end
    function p.top() return p.d.top + 1 end
    function p.truth() local out = {} for i, c in ipairs(p.d.cars) do if i % 20 == 0 then Play.wait(1) end out[c.uid] = Play.said(c) end return out end
    -- The cars that are there now against what they were: each one there once, the same ; or, with lost, plain but for its look, whose name it keeps.
    function p.check(want, lost, text)
        local seen, plain = {}, 0
        for i, c in ipairs(p.d.cars) do
            if i % 10 == 0 then Play.wait(1) end
            assert(not seen[c.uid], (text or "") .. ": twice " .. c.uid)
            seen[c.uid] = true
            assert(want[c.uid], (text or "") .. ": a car that should not be there " .. c.uid)
            local how = p.s:look(c)
            assert(how ~= "wait", (text or "") .. ": still waits")
            if how == "lost" then
                plain = plain + 1
                assert(lost, (text or "") .. ": look lost " .. c.uid)
                local items = want[c.uid]:match("|([^|]*)$")
                assert(Play.said(c, "") == want[c.uid]:sub(1, -#items - 1), (text or "") .. ": plain car is another " .. c.uid)
                assert(c.ref == Vault.ref(c.model, items) and c.items == items:sub(6, 10), "its name and its color")
            else assert(Play.said(c) == want[c.uid], (text or "") .. ": not the same " .. c.uid .. (c.thin and " line " or " whole ") .. tostring(c.block) .. "\n" .. Play.said(c):sub(1, 90) .. "\n" .. want[c.uid]:sub(1, 90)) end
        end
        for uid in pairs(want) do assert(seen[uid], (text or "") .. ": missing " .. uid) end
        return plain
    end
    if o.start ~= false then p.start(nil) end
    return p
end
return Play
