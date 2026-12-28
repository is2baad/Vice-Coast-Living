-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Furniture storage: text format, save blocks, two slots.
local T = require("vise_test")
-- Each test starts with T.wait(1): a fresh tick, so a fresh script budget (120 000 VM steps per resume).
local S = require("vcl_furniture_storage")

-- A fake set of save names, shaped like Ports.store. `fail_after` makes the n-th write fail (interrupted write).
local function names(blocks)
    local w = { gen = 0, data = {}, writes = 0, fail_at = nil, slots = { {}, {} }, logs = {} }
    for s = 1, 2 do
        for i = 1, blocks do
            local key = s .. ":" .. i
            w.slots[s][i] = {
                load = function() return w.gen, w.data[key], w.err end,
                save = function(gen, text)
                    w.writes = w.writes + 1
                    if gen ~= w.gen or w.fail_at == w.writes or #text > 4096 then return false end
                    w.data[key] = text
                    return true
                end,
            }
        end
    end
    w.store = S.open({ slots = w.slots, log = function(s) w.logs[#w.logs + 1] = s end })
    return w
end

local function item(model, x, y, z, h, flags)
    return { model = model, x = x, y = y, z = z, h = h or 0, flags = flags or 0 }
end

local function furnished(n, id, models)
    local items = {}
    for i = 1, n do
        items[i] = item("prop_model_number_" .. (i % (models or 12)), (i % 17) - 8.37, (i % 11) * 0.73 - 4, (i % 3) * 0.45,
            (i % 360) * math.pi / 180, i % 2)
    end
    return { props = { [id or "borough.apt1"] = { frame = 1, items = items } } }
end

T.test("an item comes back to the centimetre and the tenth of a degree", function()
    T.wait(1)
    local doc = { props = { ["capri.villa"] = { frame = 1, items = { item("prop_sofa_01a", -12.346, 7.891, 0.004, 1.23456, 1) } } } }
    local back = S.decode(S.encode(doc))
    local it = back.props["capri.villa"].items[1]
    T.equal(it.model, "prop_sofa_01a")
    T.near(it.x, -12.35, 1e-9) T.near(it.y, 7.89, 1e-9) T.near(it.z, 0, 1e-9)
    T.near(it.h, 1.23456, math.pi / 3600 + 1e-9)
    T.equal(it.flags, 1)
end)

T.test("quantize gives exactly what a reload gives", function()
    T.wait(1)
    local q = S.quantize(item("m", 1.23456, -9.87654, 2.5049, 6.2, 3))
    local back = S.decode(S.encode({ props = { p = { frame = 1, items = { q } } } })).props.p.items[1]
    T.equal(back.x, q.x) T.equal(back.y, q.y) T.equal(back.z, q.z) T.equal(back.h, q.h) T.equal(back.flags, 3)
end)

T.test("a heading of a full turn is stored as zero, a negative one is brought back", function()
    T.wait(1)
    local back = S.decode(S.encode({ props = { p = { frame = 1, items = { item("m", 0, 0, 0, 2 * math.pi), item("m", 0, 0, 0, -math.pi / 2) } } } }))
    T.equal(back.props.p.items[1].h, 0)
    T.near(back.props.p.items[2].h, 3 * math.pi / 2, 1e-9)
end)

T.test("properties are independent and an empty one takes no room", function()
    T.wait(1)
    local doc = furnished(3, "borough.apt1")
    doc.props["capri.villa"] = { frame = 2, items = { item("prop_bed_01a", 1, 2, 3) } }
    doc.props["empty.flat"] = { frame = 1, items = {} }
    local text = S.encode(doc)
    local back = S.decode(text)
    T.equal(#back.props["borough.apt1"].items, 3)
    T.equal(#back.props["capri.villa"].items, 1)
    T.equal(back.props["capri.villa"].frame, 2)
    T.equal(back.props["empty.flat"], nil)
    T.truthy(not text:find("empty.flat", 1, true))
end)

T.test("the text is the same whatever the order the properties were added in", function()
    T.wait(1)
    local a = { props = {} }
    a.props.zeta = { frame = 1, items = { item("m", 1, 1, 1) } }
    a.props.alpha = { frame = 1, items = { item("m", 2, 2, 2) } }
    local b = { props = {} }
    b.props.alpha = { frame = 1, items = { item("m", 2, 2, 2) } }
    b.props.zeta = { frame = 1, items = { item("m", 1, 1, 1) } }
    T.equal(S.encode(a), S.encode(b))
end)

T.test("what cannot be stored is refused, never cut short", function()
    T.wait(1)
    local _, why = S.encode({ props = { p = { frame = 1, items = { item("m", 1500, 0, 0) } } } })
    T.equal(why, "out_of_range")
    _, why = S.encode({ props = { p = { frame = 1, items = { item("bad;name", 0, 0, 0) } } } })
    T.equal(why, "bad_model")
    _, why = S.encode({ props = { ["bad id"] = { frame = 1, items = { item("m", 0, 0, 0) } } } })
    T.equal(why, "bad_id")
end)

T.test("damaged text is refused as corrupt, a later format as newer", function()
    T.wait(1)
    local text = S.encode(furnished(4))
    local _, why = S.decode(text:sub(1, #text - 3))
    T.equal(why, "corrupt")
    _, why = S.decode("hello")
    T.equal(why, "corrupt")
    _, why = S.decode((text:gsub("VCLI;2", "VCLI;3")))
    T.equal(why, "newer")
    _, why = S.decode(text .. "\nP;borough.apt1;1;000000000")
    T.equal(why, "corrupt", "the same home twice")
    _, why = S.decode(text .. "\nP;capri.villa;1;")
    T.equal(why, "corrupt")
    _, why = S.decode(nil)
    T.equal(why, "corrupt")
end)

T.test("a fresh save is empty, not corrupt", function()
    T.wait(1)
    local w = names(4)
    local r = w.store:load()
    T.equal(r.status, "empty") T.equal(r.gen, 0) T.equal(r.rev, 0)
end)

T.test("save then load gives the document back; each save takes the other slot", function()
    T.wait(1)
    local w = names(4)
    w.store:load()
    T.truthy(w.store:save(0, furnished(10)))
    T.truthy(w.data["1:1"] ~= nil) T.equal(w.data["2:1"], nil)
    T.truthy(w.store:save(0, furnished(11)))
    T.truthy(w.data["2:1"] ~= nil)
    local r = names(4)
    r.data = w.data
    local got = r.store:load()
    T.equal(got.status, "ok") T.equal(got.rev, 2) T.equal(got.slot, 2)
    T.equal(#got.doc.props["borough.apt1"].items, 11)
end)

T.test("a document larger than one block is cut and joined again", function()
    T.wait(1)
    local w = names(4)
    w.store:load()
    local ok, bytes = w.store:save(0, furnished(600))
    T.truthy(ok) T.truthy(bytes > 4096 + 2000)
    for _, text in pairs(w.data) do T.truthy(#text <= 4096) end
    local got = w.store:load()
    T.equal(#got.doc.props["borough.apt1"].items, 600)
    T.near(got.doc.props["borough.apt1"].items[600].x, (600 % 17) - 8.37, 1e-9)
    T.truthy(w.data["1:2"] ~= nil)
end)

T.test("too much furniture is refused whole and what was saved stays", function()
    T.wait(1)
    local w = names(2)
    w.store:load()
    T.truthy(w.store:save(0, furnished(100)))
    local ok, why = w.store:save(0, furnished(2000))
    T.equal(ok, false) T.equal(why, "too_large")
    T.equal(#w.store:load().doc.props["borough.apt1"].items, 100)
end)

T.test("an interrupted write loses nothing: the other slot still holds the last good state", function()
    T.wait(1)
    local w = names(4)
    w.store:load()
    T.truthy(w.store:save(0, furnished(600)))          -- slot 1, several blocks
    T.truthy(w.store:save(0, furnished(601)))          -- slot 2
    w.fail_at = w.writes + 2                            -- the next save dies on its second block (slot 1)
    local ok, why = w.store:save(0, furnished(650))
    T.equal(ok, false) T.equal(why, "save_failed")
    local r = names(4)
    r.data = w.data
    local got = r.store:load()
    T.equal(got.status, "ok") T.equal(got.recovered, true)
    T.equal(#got.doc.props["borough.apt1"].items, 601)
    -- and the next save repairs the broken slot
    T.truthy(r.store:save(0, furnished(602)))
    local again = names(4)
    again.data = r.data
    got = again.store:load()
    T.equal(got.recovered, false) T.equal(#got.doc.props["borough.apt1"].items, 602)
end)

T.test("a block from another revision is not mixed in", function()
    T.wait(1)
    local w = names(4)
    w.store:load()
    T.truthy(w.store:save(0, furnished(600)))
    local old = w.data["1:2"]
    T.truthy(w.store:save(0, furnished(10)))
    T.truthy(w.store:save(0, furnished(640)))          -- slot 1 again
    w.data["1:2"] = old                                 -- a stale block comes back
    local r = names(4)
    r.data = w.data
    local got = r.store:load()
    T.equal(got.status, "ok") T.equal(#got.doc.props["borough.apt1"].items, 10)
end)

T.test("both slots damaged: corrupt, nothing is overwritten until the player says so", function()
    T.wait(1)
    local w = names(2)
    w.data["1:1"] = "VCLI1|3|1|1|12345|10|garbage!!!"
    w.data["2:1"] = "not ours"
    local got = w.store:load()
    T.equal(got.status, "corrupt")
    T.truthy(w.store:reset(0))
    got = w.store:load()
    T.equal(got.status, "ok") T.equal(got.recovered, false)
    T.truthy(w.store:save(0, furnished(2)))
    T.equal(#w.store:load().doc.props["borough.apt1"].items, 2)
end)

T.test("a store written by a later VCL is read only", function()
    T.wait(1)
    local w = names(2)
    w.data["1:1"] = "VCLI9|1|1|1|1|0|"
    T.equal(w.store:load().status, "newer")
end)

T.test("a save that cannot be read yet is unavailable, not empty", function()
    T.wait(1)
    local w = names(2)
    w.err = "not_read"
    T.equal(w.store:load().status, "unavailable")
    w.err = nil
    w.gen = false
    T.equal(w.store:load().status, "unavailable")
    T.equal(w.store:generation(), nil)
end)

T.test("a write aimed at an older generation is refused: the loaded save wins", function()
    T.wait(1)
    local w = names(2)
    w.store:load()
    T.truthy(w.store:save(0, furnished(5)))
    w.gen = 1
    local ok, why = w.store:save(0, furnished(6))
    T.equal(ok, false) T.equal(why, "save_failed")
    T.equal(#w.store:load().doc.props["borough.apt1"].items, 5)
end)

T.test("one block holds at least 200 items of 40 different models", function()
    T.wait(1)
    -- The exact limits are measured by tests/interiors_capacity.py; here only the promise we rely on.
    for _, blocks in ipairs({ 1, 4 }) do
        local text = S.encode(furnished(200 * blocks, "borough.apt1", 40))
        T.truthy(#text <= S.capacity(blocks))
    end
end)

T.test("600 items are written and read back three times inside the script budget of one tick", function()
    T.wait(1)
    -- VISE stops a callback after 120 000 VM steps: this whole test is one callback.
    local doc = furnished(600)
    for _ = 1, 3 do
        for _, it in ipairs(doc.props["borough.apt1"].items) do it._c = nil end
        local text, sum = S.encode(doc)
        local back, sum2 = S.decode(text)
        T.equal(sum, sum2)
        T.equal(#back.props["borough.apt1"].items, 600)
    end
end)

T.test("one changed character is noticed", function()
    T.wait(1)
    local w = names(2)
    w.store:load()
    T.truthy(w.store:save(0, furnished(20)))
    local text = w.data["1:1"]
    local at = #text - 20
    local other = text:sub(at, at) == "A" and "B" or "A"
    w.data["1:1"] = text:sub(1, at - 1) .. other .. text:sub(at + 1)
    T.equal(w.store:load().status, "corrupt")
end)

-- FORMAT 2 ---------------------------------------------------------------------------------------------------
-- What format 1 wrote, kept here to make old saves with (its encoder left the game with format 2).
local DIGITS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_"
local function digits(v, n)
    local out = ""
    for _ = 1, n do out = DIGITS:sub(v % 64 + 1, v % 64 + 1) .. out v = math.floor(v / 64) end
    return out
end
local function encode_1(doc)
    local ids, lines, sum = {}, { "VCLI;1" }, 7
    for id in pairs(doc.props) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local p, index, names, cells = doc.props[id], {}, {}, {}
        for i, it in ipairs(p.items) do
            if not index[it.model] then names[#names + 1] = it.model index[it.model] = #names - 1 end
            local k = index[it.model]
            local x, y, z = math.floor(it.x * 100 + 0.5) + 131072, math.floor(it.y * 100 + 0.5) + 131072, math.floor(it.z * 100 + 0.5) + 131072
            local t = math.floor(it.h * 1800 / math.pi + 0.5) % 3600
            cells[i] = digits(k, 2) .. digits(x, 3) .. digits(y, 3) .. digits(z, 3) .. digits(t, 2) .. digits(it.flags, 1)
            sum = (sum * 31 + x + y * 3 + z * 7 + t * 11 + it.flags * 13 + k) % 2147483647
        end
        sum = (sum * 31 + #id + #names * 131 + p.frame) % 2147483647
        lines[#lines + 1] = "P;" .. id .. ";" .. p.frame .. ";" .. table.concat(names, ",") .. ";" .. table.concat(cells)
    end
    return table.concat(lines, "\n"), sum
end
-- The blocks of one slot as version 1 wrote them.
local function blocks_1(doc, rev)
    local text, sum = encode_1(doc)
    local n, out = math.max(1, math.ceil(#text / 4048)), {}
    for i = 1, n do
        out[i] = "VCLI1|" .. rev .. "|" .. i .. "|" .. n .. "|" .. sum .. "|" .. #text .. "|" .. text:sub((i - 1) * 4048 + 1, i * 4048)
    end
    return out
end
local function same(a, b, what)
    local n, m = 0, 0
    for id, p in pairs(a.props) do
        if #p.items > 0 then
            n = n + 1
            local q = b.props[id]
            T.truthy(q, what .. ": " .. id .. " is lost")
            T.equal(q.frame, p.frame)
            T.equal(#q.items, #p.items, what)
            for i = 1, #p.items do
                local u, v = p.items[i], q.items[i]
                if u.model ~= v.model or u.x ~= v.x or u.y ~= v.y or u.z ~= v.z or u.h ~= v.h or u.flags ~= v.flags then
                    error(what .. ": piece " .. i .. " of " .. id .. " changed: " .. u.model .. " " .. u.x .. " " .. u.y .. " " .. u.z .. " " .. u.h .. " " .. u.flags
                        .. " / " .. v.model .. " " .. v.x .. " " .. v.y .. " " .. v.z .. " " .. v.h .. " " .. v.flags)
                end
            end
        end
    end
    for _ in pairs(b.props) do m = m + 1 end
    T.equal(m, n, what .. ": homes")
end

local function exact(doc)
    for _, p in pairs(doc.props) do for i, it in ipairs(p.items) do p.items[i] = S.quantize(it) end end
    return doc
end
-- Usual pieces only (turned by quarters), each on its own spot.
local function usual(n, id, models)
    local items = {}
    for i = 1, n do items[i] = item("prop_model_" .. i % models, i % 40 / 2 - 10, math.floor(i / 40) / 4, 0, i % 4 * math.pi / 2, 0) end
    return exact({ props = { [id] = { frame = 1, items = items } } })
end

-- Random furniture: near, at the edges of the short form, far, at the very limits; any turn, any flag, odd names.
local random = math.random
local EDGES = { 20.47, 20.48, -20.47, -20.48, 20.46, 0, -0.01, 0.01, 1310.71, -1310.71, 655.36, -655.36 }
local WORDS = { "prop", "am", "mint", "sofa", "x", "01a", "01b", "2", "light_table", "Z", "a.b", "c-d" }
local function place()
    local k = random(10)
    if k == 1 then return EDGES[random(#EDGES)] elseif k == 2 then return random(-131071, 131071) / 100 end
    return random(-1100, 1100) / 100
end
local function name()
    local out = WORDS[random(#WORDS)]
    for _ = 1, random(0, 5) do out = out .. "_" .. WORDS[random(#WORDS)] end
    return random(60) == 1 and out .. string.rep("long_", random(20)) or out
end
local function any(homes, pieces)
    local doc = { props = {} }
    for h = 1, homes do
        local items = {}
        for i = 1, pieces do
            local turn = random(3) == 1 and random(0, 3599) * math.pi / 1800 or random(0, 24) * math.pi / 12
            items[i] = S.quantize(item(name(), place(), place(), place(), turn, random(4) == 1 and random(0, 63) or random(0, 1)))
        end
        doc.props["home." .. h] = { frame = random(1, 9), items = items }
    end
    return doc
end

T.test("thousands of random pieces come back exactly: every form of a piece, the edges, any name", function()
    math.randomseed(20261227)
    for round = 1, 60 do
        T.wait(1)
        local doc = any(random(1, 4), random(1, 60))
        local text, sum = S.encode(doc)
        T.truthy(text, tostring(sum))
        T.truthy(not text:find("[^%w%-_%.;,\n]"), "only plain characters")
        local back, sum2 = S.decode(text)
        T.equal(sum2, sum)
        same(doc, back, "round " .. round)
        T.wait(1)
        T.equal(S.encode(back), text, "written again: the same text")
        for _, p in pairs(back.props) do for _, it in ipairs(p.items) do it._c = nil end end
        T.equal(S.encode(back), text, "and without what is kept on the pieces")
    end
end)

T.test("a usual piece takes 9 characters, any other turn 12, far away 15, and nothing is rounded for it", function()
    T.wait(1)
    local function size(it)
        local other = item("m", 0, 0, 0)
        return #S.encode({ props = { p = { frame = 1, items = { other, it } } } }) - #S.encode({ props = { p = { frame = 1, items = { other } } } })
    end
    T.equal(size(item("m", 20.47, -20.47, 3, math.pi / 12, 0)), 9)
    T.equal(size(item("m", 1, 2, 3, math.pi / 2, 1)), 9)
    T.equal(size(item("m", 1, 2, 3, math.pi / 1800, 0)), 12)
    T.equal(size(item("m", 1, 2, 3, 0, 2)), 12)
    T.equal(size(item("m", 20.48, 2, 3, 0, 0)), 15)
    T.equal(size(item("m", 1310.71, 2, -1310.71, 1, 63)), 15)
    local _, why = S.encode({ props = { p = { frame = 1, items = { item("m", 1310.72, 0, 0) } } } })
    T.equal(why, "out_of_range")
    for _, bad in ipairs({ 0 / 0, 1 / 0, -1 / 0 }) do
        T.equal(select(2, S.encode({ props = { p = { frame = 1, items = { item("m", bad, 0, 0) } } } })), "out_of_range")
        T.equal(select(2, S.encode({ props = { p = { frame = 1, items = { item("m", 0, 0, 0, bad) } } } })), "out_of_range")
    end
end)

T.test("a name is written once for all the homes, in full in the text or after the one it shares letters with", function()
    T.wait(1)
    local one = { props = { a = { frame = 1, items = { item("prop_am_sofa_01a", 1, 1, 1) } } } }
    local two = { props = { a = one.props.a, b = { frame = 1, items = { item("prop_am_sofa_01a", 2, 1, 1) } } } }
    T.equal(#S.encode(two) - #S.encode(one), #"\nP;b;1;" + 9)
    local three = { props = { a = { frame = 1, items = { item("prop_am_sofa_01a", 1, 1, 1), item("prop_am_sofa_01b", 1, 1, 1), item("mod_by_someone.v2", 1, 1, 1) } } } }
    local text = S.encode(three)
    T.truthy(text:find("\nN;0mod_by_someone.v2,0prop_am_sofa_01a,Fb\n", 1, true), text)
    T.equal(S.decode(text).props.a.items[3].model, "mod_by_someone.v2", "a model nobody knows is kept")
end)

T.test("a save of format 1 is read, never touched by reading, and written as format 2 by the next save", function()
    math.randomseed(1)
    for round = 1, 12 do
        T.wait(1)
        local w, doc = names(4), any(random(1, 3), random(1, 40))
        for i, b in ipairs(blocks_1(doc, 7)) do w.data["2:" .. i] = b end
        local old = w.data["2:1"]
        T.wait(1)
        local got = w.store:load()
        T.equal(got.status, "ok") T.equal(got.rev, 7) T.equal(got.recovered, false)
        same(doc, got.doc, "read " .. round)
        T.equal(got.bytes, #S.encode(doc), "the room is counted as the next save writes it")
        T.equal(w.writes, 0) T.equal(w.data["2:1"], old)
        T.wait(1)
        T.truthy(w.store:save(0, got.doc))
        T.equal(w.data["1:1"]:sub(1, 6), "VCLI2|")
        T.equal(w.data["2:1"], old, "the old one stays in the other slot")
        T.wait(1)
        local r = names(4)
        r.data = w.data
        got = r.store:load()
        T.equal(got.rev, 8) T.equal(got.slot, 1) T.equal(got.recovered, false)
        same(doc, got.doc, "written again " .. round)
        -- the new one damaged: the old one is still there
        w.data["1:1"] = w.data["1:1"]:sub(1, -4)
        r = names(4)
        r.data = w.data
        T.wait(1)
        got = r.store:load()
        T.equal(got.status, "ok") T.equal(got.rev, 7) T.equal(got.recovered, true)
        same(doc, got.doc, "back to format 1 " .. round)
    end
end)

T.test("a damaged save of format 1 is noticed as before", function()
    T.wait(1)
    local doc = furnished(20)
    local text, sum = encode_1(doc)
    -- (what it counted: the pieces. The letters of the names and of the homes were not, format 2 counts them)
    for at = #text - 20 * 14 + 1, #text do
        local other = text:sub(1, at - 1) .. (text:sub(at, at) == "5" and "6" or "5") .. text:sub(at + 1)
        local back, got = S.decode(other)
        T.truthy(back == nil or got ~= sum or other == text, "character " .. at)
    end
end)

T.test("every character of the text counts: changed, exchanged, taken out, cut anywhere", function()
    T.wait(1)
    local doc = furnished(40)
    doc.props.other = { frame = 3, items = { item("another_model", 40, 2, 3, 0.123, 9) } }
    local text, sum = S.encode(doc)
    local function refused(other, what)
        if other == text then return end
        local ok, back, got = pcall(S.decode, other)
        T.truthy(ok, what .. ": " .. tostring(back))
        T.truthy(back == nil or got ~= sum, what)
    end
    for at = 1, #text do
        if at % 60 == 0 then T.wait(1) end
        local c = text:sub(at, at)
        refused(text:sub(1, at - 1) .. (c == "0" and "1" or "0") .. text:sub(at + 1), "changed at " .. at)
        refused(text:sub(1, at - 1) .. ";" .. text:sub(at + 1), "a separator at " .. at)
        refused(text:sub(1, at - 1) .. "\0" .. text:sub(at + 1), "a zero at " .. at)
        refused(text:sub(1, at - 1) .. text:sub(at + 1), "one less at " .. at)
        refused(text:sub(1, at - 1), "cut at " .. at)
        refused(text:sub(1, at - 1) .. text:sub(at + 1, at + 1) .. c .. text:sub(at + 2), "exchanged at " .. at)
    end
end)

T.test("random bytes in the blocks: never an error, never a wrong home, the other slot is taken", function()
    math.randomseed(5)
    for round = 1, 60 do
        T.wait(1)
        local w = names(4)
        w.store:load()
        local a, b = exact(furnished(300 + round)), exact(furnished(301 + round))
        T.truthy(w.store:save(0, a)) T.truthy(w.store:save(0, b))
        local key = "2:" .. random(1, #b.props["borough.apt1"].items * 9 > 4000 and 2 or 1)
        local text = w.data[key] or w.data["2:1"]
        local at, n = random(#text), random(1, 30)
        w.data[w.data[key] and key or "2:1"] = random(3) == 1 and text:sub(1, at - 1)
            or text:sub(1, at - 1) .. string.rep(string.char(random(0, 255)), n) .. text:sub(at + n)
        local r = names(4)
        r.data = w.data
        T.wait(1)
        local got = r.store:load()
        T.truthy(got.status == "ok" or got.status == "newer", got.status)
        if got.status == "ok" then same(got.slot == 1 and a or b, got.doc, "round " .. round) end
    end
end)

T.test("a write that stops at any block, from format 1 or 2, leaves the last good state", function()
    T.wait(1)
    local start = exact(furnished(400, "borough.apt1", 90))
    for _, old in ipairs({ 1, 2 }) do
        for stop = 1, 3 do
            T.wait(1)
            local w = names(4)
            if old == 1 then for i, b in ipairs(blocks_1(start, 3)) do w.data["1:" .. i] = b end
            else w.store:load() T.truthy(w.store:save(0, start)) end
            w.store:load()
            w.fail_at = w.writes + stop
            local ok, why = w.store:save(0, furnished(900, "borough.apt1", 90))
            T.equal(ok, false) T.equal(why, "save_failed")
            T.wait(1)
            local r = names(4)
            r.data = w.data
            local got = r.store:load()
            T.equal(got.status, "ok")
            same(start, got.doc, "format " .. old .. ", stopped at " .. stop)
            T.wait(1)
            T.truthy(r.store:save(0, furnished(900, "borough.apt1", 90)), "and the next save goes through")
            T.equal(#r.store:load().doc.props["borough.apt1"].items, 900)
        end
    end
end)

T.test("a later format in either slot: nothing is read as ours, nothing is written over it", function()
    T.wait(1)
    for _, slot in ipairs({ "1:1", "2:1" }) do
        local w = names(4)
        w.store:load()
        T.truthy(w.store:save(0, furnished(5))) T.truthy(w.store:save(0, furnished(6)))
        w.data[slot] = "VCLI3|9|1|1|5|9|something"
        T.equal(w.store:load().status, "newer")
        T.truthy(require("vcl_compat").newer(w.data[slot]))
        w.data[slot] = (w.data[slot == "1:1" and "2:1" or "1:1"]:gsub("VCLI;2", "VCLI;3"))
        T.equal(w.store:load().status, "newer")
    end
    T.equal(require("vcl_compat").newer("VCLI2|1|1|1|5|3|abc"), false)
end)

T.test("exactly full is written and read; one character more is refused and nothing moves", function()
    T.wait(1)
    local w = names(4)
    w.store:load()
    local doc = usual(1780, "borough.apt1", 12)
    local left = S.capacity(4) - #S.encode(doc)
    T.wait(1)
    -- filled up to the last byte with the length of the name of the home
    local id = "b" .. string.rep("x", #"borough.apt1" - 1 + left)
    doc = { props = { [id] = doc.props["borough.apt1"] } }
    T.equal(#S.encode(doc), S.capacity(4))
    T.wait(1)
    T.truthy(w.store:save(0, doc))
    for _, text in pairs(w.data) do T.truthy(#text <= S.BLOCK) end
    T.wait(1)
    T.equal(#w.store:load().doc.props[id].items, 1780)
    T.wait(1)
    local before = {}
    for k, v in pairs(w.data) do before[k] = v end
    local ok, why = w.store:save(0, { props = { [id .. "x"] = doc.props[id] } })
    T.equal(ok, false) T.equal(why, "too_large")
    for k, v in pairs(w.data) do T.equal(v, before[k]) end
end)

T.test("a nearly full save of 1200 models, all different: a change, a save and a load inside one callback, with room to spare", function()
    T.wait(1)
    local items = {}
    for i = 1, 1200 do items[i] = S.quantize(item("prop_am_thing_" .. i * 7919 % 9973, i % 20 - 9.5, i % 11, i % 3, 0, 0)) end
    local doc = { props = { home = { frame = 1, items = items } } }
    T.wait(1)
    local w = names(4)
    w.store:load()
    T.truthy(w.store:save(0, doc))
    T.wait(1)
    -- (one callback from here on: VISE would stop it after 120 000 steps)
    local text = S.encode(doc)
    T.truthy(#text > S.capacity(4) * 0.8 and #text <= S.capacity(4), #text .. " bytes")
    T.truthy(w.store:save(0, doc))
    T.equal(#w.store:load().doc.props.home.items, 1200)
    for _ = 1, 50000 do text = nil end          -- what the rest of VCL needs in the same callback
end)

T.test("the twelve furnished homes fit in one save with a third of it left", function()
    T.wait(1)
    local L = require("vcl_listings")
    local doc, pieces, n = { props = {} }, 0, 0
    for _, which in ipairs({ "verified", "discover" }) do
        for _, h in ipairs(L.list(which)) do
            T.wait(1)
            n = n + 1
            local items = L.pieces(L.packed(h.id))
            T.equal(#items, h.pieces, h.id)
            for i, it in ipairs(items) do items[i] = S.quantize(it) end
            pieces = pieces + #items
            doc.props["remote." .. n] = { frame = 1, items = items }
        end
    end
    T.wait(1)
    T.equal(n, 12)
    local text = S.encode(doc)
    T.truthy(#text < S.capacity(4) * 2 / 3, n .. " homes, " .. pieces .. " pieces: " .. #text .. " bytes")
    same(doc, S.decode(text), "the twelve homes")
end)
