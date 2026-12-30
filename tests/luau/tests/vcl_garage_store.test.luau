-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL garage store: the texts of the records, how many cars the save takes, blocks written one after the other and cut in between, blocks that
-- cannot be read, the first format.
local T = require("vise_test")
local S = require("vcl_garage_store")
local function no(v, text) T.truthy(not v, text) end

local seed = 7
local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648 return math.floor(seed / 8) % n end
local function part() return rnd(65536) * 65536 + rnd(65536) end
local function parts(n) T.wait(1) local out = {} for i = 1, n do out[i] = part() end return out end
local function car(uid, items, more)
    local c = { uid = uid, place = "pk_north_beach", spot = uid, at = "i", model = string.format("0x%08X%08X", part(), part()), plate = "CJ9  34L", ptype = 0,
        state = { dirt = 0.55, inside = 0.1, mud = 0, fuel = 0.43 }, size = "222.546.151", items = S.pack(items) }
    for k, v in pairs(more or {}) do c[k] = v end
    return c
end
-- A disk of three blocks ; tap(name) is called after each write.
local function disk(n)
    local k = { gen = 1, text = {}, shut = {}, fail = {}, asked = {} }
    k.stores = {}
    for b = 1, n or 3 do
        k.stores[b] = { load = function() k.asked[b] = true if k.shut[b] then return k.gen, nil, "not_read" end return k.gen, k.text[b], nil end,
            save = function(g, text)
                T.truthy(#text <= 4096) T.equal(g, k.gen)
                if k.fail[b] then return false end
                k.text[b] = text
                if k.tap then k.tap(b) end
                return true
            end }
    end
    function k.open() T.wait(1) local s = S.new(k.stores, function(l) k.said = (k.said or "") .. l .. "\n" end) local d, why = s:load(k.gen) return s, d, why end
    return k
end
local function add(s, d, c)
    T.wait(1)
    d.cars[#d.cars + 1] = c
    local ok, code = s:put(d, c, nil)
    if not ok then table.remove(d.cars) end
    return ok, code
end
local function all(d) local out = {} for _, c in ipairs(d.cars) do out[c.uid] = c.items end return out end
local function clone(t) local o = {} for k, v in pairs(t) do o[k] = v end return o end

T.test("parts written by what they repeat are read back the same, and never take more room", function()
    for round = 1, 60, 3 do
        local past, back, before = { at = {} }, { at = {} }, {}
        for _ = 1, 5 do
            local items = parts(rnd(200) + 1)
            for i = 1, #items do if #before > 0 and rnd(100) < round * 1.6 then items[i] = before[rnd(#before) + 1] end end
            for i = 1, #items do if #before > i and rnd(3) > 0 then items[i] = before[i] end end
            local text = S.pack(items)
            local short = S.shorten(text, past)
            T.truthy(#short <= #text) no(short:find("[|\n]"))
            T.equal(S.lengthen(short, back), text)
            before = items
        end
    end
    -- Extreme numbers, and texts that are not ours.
    local text = S.pack({ 0, 4294967295, 0 })
    T.equal(S.lengthen(S.shorten(text, { at = {} }), { at = {} }), text)
    for _, bad in ipairs({ "x#", "y###", "y##", "abc", "zzzzz", "x" }) do T.equal(S.lengthen(bad, { at = {} }), nil, bad) end
end)

T.test("twelve cars with nothing in common fit, whatever they are ; more when they look alike", function()
    local k = disk() local s, d = k.open()
    for i = 1, 12 do T.truthy(add(s, d, car(i, parts(147))), "car " .. i) end
    local want = all(d)
    local _, again = k.open()
    T.equal(#again.cars, 12)
    for uid, items in pairs(all(again)) do T.equal(items, want[uid]) end
    -- As measured: two models share 78 parts of 147, in runs of about three ; two cars of one model, 94 in runs of ten.
    local common = parts(147)
    k = disk() s, d = k.open()
    local n = 0
    while true do
        local own = parts(147)
        for i = 1, 147 do if i % 5 < 3 and i <= 130 then own[i] = common[i] end end
        if not add(s, d, car(n + 1, own)) then break end
        n = n + 1
    end
    vise.log("CAPACITY|different models=" .. n)
    T.truthy(n >= 18, "different models: " .. n)
end)

T.test("another name of the save is asked for only when it is needed", function()
    local k = disk() local s, d = k.open()
    no(k.asked[2])
    for i = 1, 3 do add(s, d, car(i, parts(147))) end
    no(k.asked[2])
    for i = 4, 6 do T.truthy(add(s, d, car(i, parts(147)))) end
    T.truthy(k.asked[2]) no(k.asked[3])
    k.asked = {} k.open() T.truthy(k.asked[2]) no(k.asked[3])
end)

T.test("cut after each write, with the blocks of two moments mixed: no car lost, none twice", function()
    -- The same evening each time: ten cars come, four change until they no longer fit, three go.
    local function evening(k, tap)
        seed = 99
        local s, d = k.open()
        k.tap = tap
        d.garages.pk_north_beach = { places = 0, own = { [1] = "remote.1" }, let = {}, rest = "" }
        assert(s:write(d, 1))
        local same = parts(147)
        for i = 1, 10 do assert(add(s, d, car(i, i % 2 == 0 and same or parts(147)))) end
        for _, i in ipairs({ 2, 4, 6, 8 }) do
            local c = d.cars[i]
            local was = clone(c)
            c.items = S.pack(parts(147))
            T.wait(1) assert(s:put(d, c, was))
        end
        for _, uid in ipairs({ 4, 1, 10 }) do for _, c in ipairs(d.cars) do if c.uid == uid then T.wait(1) assert(s:erase(d, c)) break end end end
        k.tap = nil
        return d
    end
    local k, states = disk(), {}
    local last = evening(k, function(b) states[#states + 1] = clone(k.text) end)
    T.truthy(k.said:find("MOVED", 1, true), "a car went to another block")
    T.equal(#last.cars, 7)
    local before = 0
    for n, text in ipairs(states) do
        local j = disk() j.text = clone(text)
        local s, d = j.open()
        T.truthy(d, "moment " .. n)
        local seen = {}
        for _, c in ipairs(d.cars) do no(seen[c.uid], "twice " .. c.uid) seen[c.uid] = true end
        if n <= #states - 4 then T.truthy(#d.cars >= before, "moment " .. n .. ": " .. #d.cars .. " after " .. before) end
        before = #d.cars
        -- One more write of each block (what the tick does), and once more read: the same cars.
        local want = all(d)
        for b = 1, 3 do T.wait(1) if s.open[b] then T.truthy(s:write(d, b)) end end
        local _, e = j.open()
        for uid, items in pairs(all(e)) do T.equal(items, want[uid]) want[uid] = nil end
        T.equal(next(want), nil)
        -- One block of the moment before (a write to the disk that failed): the cars that did not change are all there.
        if n > 1 then
            for b = 1, 3 do
                if text[b] ~= states[n - 1][b] then
                    j = disk() j.text = clone(text) j.text[b] = states[n - 1][b]
                    local _, f = j.open()
                    T.truthy(f and #f.cars >= #d.cars - 1)
                end
            end
        end
    end
end)

T.test("a car that moves to another block keeps its old copy until the new one was read back from a save", function()
    local k = disk() local s, d = k.open()
    local same = parts(147)
    for i = 1, 7 do T.truthy(add(s, d, car(i, same))) end
    local old = clone(k.text)
    -- They all become different: some must leave block 1.
    for i = 1, 7 do local c = d.cars[i] local was = clone(c) c.items = S.pack(parts(147)) local ok, code = s:put(d, c, was) T.equal(code, nil, i .. (k.said or "")) end
    local moved = {} for _, c in ipairs(d.cars) do if c.block ~= 1 then moved[#moved + 1] = c.uid end end
    T.truthy(#moved > 0)
    -- The block it went to never reached the disk: the car is still there, as it was.
    local j = disk() j.text = { k.text[1] }
    local _, e = j.open()
    T.equal(#e.cars, 7)
    -- Block 1 did not: seen, told.
    j = disk() j.text = { old[1], k.text[2] }
    s, e = j.open() T.equal(#e.cars, 7)
    -- Both did: the older copy is known, and wiped by the next write.
    s, d = k.open()
    T.equal(#d.cars, 7) T.truthy(s.wipe[1]) T.truthy(k.said:find("TWICE", 1, true))
    local size = #k.text[1]
    T.truthy(s:write(d, 1)) T.truthy(#k.text[1] < size) no(s.wipe[1])
end)

T.test("a car let go does not come back from its older copy", function()
    for _, reload in ipairs({ false, true }) do
        local k = disk() local s, d = k.open()
        local same = parts(147)
        for i = 1, 7 do add(s, d, car(i, same)) end
        for i = 1, 7 do local c = d.cars[i] local was = clone(c) c.items = S.pack(parts(147)) s:put(d, c, was) end
        if reload then s, d = k.open() end
        for i = #d.cars, 1, -1 do if d.cars[i].block ~= 1 then T.truthy(s:erase(d, d.cars[i])) end end
        local left = #d.cars T.truthy(left > 0 and left < 7)
        local _, e = k.open()
        T.equal(#e.cars, left)
    end
end)

T.test("a half-written pair is seen", function()
    local k = disk() local s, d = k.open()
    for i = 1, 6 do add(s, d, car(i, parts(147))) end
    local two = k.text[2]
    add(s, d, car(7, parts(147)))
    d.garages.villa = { places = 1, rest = "" } T.truthy(s:write(d, 1))
    k.text[2] = two
    k.said = "" local _, e = k.open()
    T.truthy(k.said:find("HALF|block 2 is older", 1, true)) T.equal(#e.cars, 6)
end)

T.test("a block that cannot be read, or that a later version wrote: left as it is, the others go on", function()
    local k = disk() local s, d = k.open()
    for i = 1, 6 do add(s, d, car(i, parts(147))) end
    local good = clone(k.text)
    for _, how in ipairs({ "not_read", "newer", "damaged" }) do
        k.text, k.shut = clone(good), {}
        if how == "not_read" then k.shut[2] = true elseif how == "newer" then k.text[2] = "VCLG4|what" else k.text[2] = k.text[2]:sub(1, -2) end
        local two = k.text[2]
        s, d = k.open()
        T.truthy(d) T.truthy(s:unread()) T.truthy(#d.cars >= 3 and #d.cars < 6)
        T.truthy(s:write(d, 1))
        T.equal(k.text[2], two)
        k.shut = {} if how == "not_read" then _, d = k.open() T.equal(#d.cars, 6, "and it is found again later") end
    end
    k.text = { "VCLG4|1|2" } T.equal(select(3, k.open()), "newer")
    k.text = { "anything" } T.equal(select(3, k.open()), "damaged")
    k.text = good k.shut = { true } T.equal(select(3, k.open()), "not_now")
end)

T.test("a save that refuses: nothing has changed", function()
    for _, before in ipairs({ 1, 4, 5 }) do
        for _, fail in ipairs({ { true, true, true }, { true }, { false, true } }) do
            local k = disk() local s, d = k.open()
            for i = 1, before do T.truthy(add(s, d, car(i, parts(147)))) end
            local text = clone(k.text)
            k.fail = fail
            local ok, code = add(s, d, car(9, parts(147)))
            if not ok then
                T.equal(code, "save_failed") T.equal(d.top, before)
                k.fail = {}
                local _, e = k.open() T.equal(#e.cars, before)
                T.truthy(add(s, d, car(9, parts(147))), "and it can be tried again")
            end
            k.fail = {}
            local _, e = k.open() T.equal(#e.cars, before + 1)
        end
    end
end)

-- The first format, as vcl_garage wrote it in VCL 0.2.0 before the parkings.
local function first_format(rev, body)
    local a, b = 1, 0
    local w = { 1, 3, 5, 7, 11, 13, 17, 19 }
    for i = 1, #body, 8 do
        for k = 0, 7 do a = a + (string.byte(body, i + k) or 0) * w[k + 1] end
        a = a % 65521 b = (b + a) % 65521
    end
    return "VCLG1|" .. rev .. "|" .. #body .. "|" .. b * 65536 + a .. "\n" .. body
end
T.test("a full block of the first format is read, and written again in the new one with nothing lost", function()
    local rows, want = { "g|belville|2|rz", "g|villa|1|pc" }, {}
    for i = 1, 5 do
        want[i] = S.pack(parts(146))
        rows[#rows + 1] = "v|" .. i .. "|belville|" .. i .. "|" .. (i == 2 and "o" or "i") .. "|BF0A70C52349C98F|CJ" .. i .. "|0|55.0.0.43|" .. want[i]
    end
    rows[#rows + 1] = "o|belville|paint|7|0||"
    local text = first_format(12, table.concat(rows, "\n"))
    T.truthy(#text > 3900 and #text <= 4096)
    local k = disk() k.text[1] = text
    local s, d = k.open()
    T.equal(#d.cars, 5) T.equal(d.garages.belville.rest, "z") T.equal(d.garages.villa.custom, true) T.equal(d.order.ticket, 7) T.equal(d.cars[2].at, "o") T.equal(d.top, 5)
    T.equal(k.text[1], text, "reading writes nothing")
    local c = d.cars[3] local was = clone(c) c.at = "o"
    T.truthy(s:put(d, c, was), "the first write")
    local _, e = k.open()
    T.equal(#e.cars, 5)
    for i, items in pairs(all(e)) do T.equal(items, want[i]) end
    T.equal(e.cars[3].at, "o") T.equal(e.order.ticket, 7) T.equal(e.garages.belville.places, 2)
end)
