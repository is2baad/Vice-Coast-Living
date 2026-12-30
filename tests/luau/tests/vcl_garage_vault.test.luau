-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL garages, many cars: what is refused and when, no shelf, no room in the files, two
-- stories, the save of before. (The files lost, cut or old: vcl_garage_vault_files.)
local T = require("vise_test")
local S = require("vcl_garage_store")
local Vault = require("vcl_garage_vault")
local Play = require("vcl_vault_play")
local clone = Play.clone

-- Evenings: cars come until one is refused, the game is saved and started again. How many evenings for n cars.
local function collect(p, n)
    local evenings, first = 1, nil
    while #p.d.cars < n do
        local ok, code = p.add(Play.car(p.top()))
        if not ok then
            first = first or #p.d.cars
            if code ~= "save_wait" then return evenings, code, first end
            p.rest() p.w.flush() p.start(p.text) p.rest()
            evenings = evenings + 1
            if evenings > 60 then return evenings, "too many", first end
        end
    end
    return evenings, nil, first
end

T.test("without shelves, or with one only, all is as it was: whole cars, a refusal when the save is full", function()
    for _, how in ipairs({ "none", "one", "refused", "version" }) do
        Play.seed(11)
        local p = Play.new({ start = false, vault = how ~= "none" })
        for i = 1, p.w and 6 or 0 do
            if how == "one" then p.w.gone[i] = i > 1 or nil elseif how == "refused" then p.w.file[i] = false elseif how == "version" then p.w.version[i] = 2 end
        end
        p.start(nil)
        p.tick(16)
        local n, code = 0, nil
        repeat local ok ok, code = p.add(Play.car(p.top())) if ok then n = n + 1 end until not ok
        T.equal(code, "save_full", how) T.truthy(n >= 18, how .. " " .. n)
        p.tick(20)
        T.equal(p.s:told(p.d).lines, 0)
        for b = 1, 3 do T.equal(p.text[b]:sub(1, 6), how == "one" and b == 1 and "VCLG3|" or "VCLG2|") end
        local want = p.truth()
        p.start(p.text) p.check(want)
    end
end)

T.test("a look is trusted only once both copies were read from the files at a start of the game", function()
    Play.seed(21)
    local p = Play.new()
    T.equal(p.fill(), "save_wait")
    p.rest() p.w.flush() p.tick(600)
    T.equal(p.s:told(p.d).lines, 0, "not in the evening that wrote it, however long")
    T.equal(p.fill(), "save_wait")
    -- The files never took anything (a full disk, and VISE does not say it): the next evening trusts nothing, and nothing is lost.
    local want = p.truth()
    for i = 1, 6 do p.w.file[i] = {} end
    p.start(p.text) p.check(want)
    T.equal(p.fill(), "save_wait")
    p.rest() p.w.flush() p.start(p.text)
    p.fill() T.truthy(p.s:told(p.d).lines > 10)
end)

T.test("one copy is not enough: the car stays whole in the save until there are two", function()
    Play.seed(25)
    local p = Play.new()
    p.fill() p.rest() p.w.flush()
    local want, seen = p.truth(), {}
    for i = 1, 6 do for k in pairs(clone(p.w.file[i])) do if seen[k] then p.w.file[i][k] = nil end seen[k] = true end end
    p.start(p.text) p.check(want)
    T.equal(p.fill(), "save_wait") T.equal(p.s:told(p.d).lines, 0)
    p.rest() p.w.flush() p.start(p.text)
    p.fill() T.truthy(p.s:told(p.d).lines > 10)
end)

T.test("a save refused by the game while cars become lines: they are as before, and it can be tried again", function()
    Play.seed(61)
    local p = Play.new()
    collect(p, 30) p.rest() p.w.flush() p.start(p.text)
    local want, n = p.truth(), p.s:told(p.d).lines
    p.fail = { true, true, true }
    for k = 1, 3 do T.equal(select(2, p.add(Play.car(900 + k))), "save_failed") end
    local c = p.d.cars[30]
    T.truthy(not p.set(c, { items = (Play.look(9)) }))
    T.equal(p.s:told(p.d).lines, n)
    p.check(want)
    p.fail = {}
    T.truthy(p.add(Play.car(900)))
end)

T.test("no room left in the files: the second copies of former looks go first, then new looks stay whole in the save", function()
    Play.seed(71)
    local p = Play.new({ limit = 20000 })                   -- 6 files of 20 KB: about 145 texts
    collect(p, 30)
    p.rest() p.w.flush()
    local first, want1 = clone(p.text), p.truth()
    for _ = 1, 9 do                                         -- the looks change again and again
        for i = 1, 30, 2 do p.set(p.d.cars[i], { items = (Play.look(i)) }) end
        p.rest() p.w.flush() p.start(p.text) p.rest() p.w.flush()
    end
    T.truthy(p.heard("VAULT_FULL"))
    local want, last = p.truth(), clone(p.text)
    p.start(last) p.check(want)
    p.start(first) p.check(want1, false, "the oldest save")
    -- He asks for room: only this story's former looks go.
    p.start(last)
    local gone, all = 0, 0
    repeat T.wait(1) gone = p.s:forget(p.d) all = all + gone until gone == 0
    T.truthy(all > 20)
    p.check(want) p.rest() p.w.flush() p.start(p.text) p.check(want)
end)

T.test("not a letter more goes in the save: it goes on as it was, its cars are copied all the same, and become lines", function()
    Play.seed(73)
    local p = Play.new({ vault = false })
    p.fill()
    local text, want, limit = clone(p.text), p.truth(), S.LIMIT
    S.LIMIT = #text[1]
    local ok, err = pcall(function()
        local q = Play.new({ start = false })
        q.start(text) q.check(want)
        local c = q.d.cars[1]
        T.truthy(q.set(c, { at = "o" }), "a car goes out: the save takes it as before") want[c.uid] = Play.said(c)
        local n = #q.said
        q.rest() q.tick(30)
        T.truthy(#q.said - n < 12, "and it is not said again and again")
        q.w.flush() q.start(q.text) q.rest() q.check(want)
        T.equal(q.fill(), "save_wait") T.truthy(q.s:told(q.d).lines > 0)
    end)
    S.LIMIT = limit
    T.truthy(ok, tostring(err))
end)

T.test("two stories with the same car: neither can take its look from the other", function()
    Play.seed(81)
    local p = Play.new()
    collect(p, 30) p.rest() p.w.flush()
    local one, want = clone(p.text), p.truth()
    p.start(p.text) p.rest() p.w.flush() one, want = clone(p.text), p.truth()
    local same = p.d.cars[1].items
    local name = p.d.cars[1].model
    p.load(nil)
    T.equal(#p.d.cars, 0)
    local c = Play.car(1) c.items, c.model = same, name
    p.add(c) p.rest()
    p.set(c, { items = (Play.look(4)) }) p.rest()
    while p.s:forget(p.d) > 0 do T.wait(1) end
    p.w.flush() p.start(one) p.check(want)
end)

T.test("the save of the first garages (three blocks, whole cars) goes on as it is, and becomes the new one when it must", function()
    Play.seed(91)
    local old = Play.new({ vault = false })
    repeat local ok = old.add(Play.car(old.top())) until not ok
    local text, want = clone(old.text), old.truth()
    for b = 1, 3 do T.equal(text[b]:sub(1, 6), "VCLG2|") end
    local p = Play.new()
    p.start(text, false) p.check(want)
    for b = 1, 3 do T.truthy(p.text[b] == text[b], "reading writes nothing") end
    p.tick(1) p.check(want)
    for b = 2, 3 do T.truthy(p.text[b] == text[b], "only the first block, that gets the name of the story") end
    p.rest() p.w.flush() p.start(p.text) p.check(want)
    for _ = 1, 4 do local c = Play.car(p.top()) T.truthy(p.add(c)) want[c.uid] = Play.said(c) end
    p.start(p.text) p.check(want)
    T.truthy(p.s:told(p.d).lines > 0)
    -- And the older version, given this save, says that it is of a newer one, and writes nothing over it: VCLG3 (see S.decode).
    T.truthy(p.text[1]:sub(1, 6) == "VCLG3|")
end)

-- The program that puts looks back (install/Garage-VCL.ps1) does the same sum: tests/installer.ps1 has these three.
T.test("the name of a look, for ever the same", function()
    for ref, list in pairs({ ["<\\Mn11Hp+A"] = { 1, 2, 3 }, ["?)Ff`,8TR4"] = { 4294967295, 0xFDB508CB, 0x80000000 }, [".jiwa5gI4G"] = { 7 } }) do
        T.equal(Vault.ref("0xBF0A70C52349C98F", S.pack(list)), ref)
    end
end)

T.test("a line keeps all it says, at both ends", function()
    for _, c in ipairs({
        { uid = 1, rev = 1, spot = 1, at = "i", ptype = 0, state = { dirt = 0, inside = 0, mud = 0, fuel = 0 }, size = "", plate = "", model = "0x0000000000000001" },
        { uid = 614124, rev = 614124, spot = 7224, at = "o", ptype = 84, mod = true, state = { dirt = 1, inside = 1, mud = 1, fuel = 1, engine = 100, body = 100, tires = 15 }, size = "1599.1599.1599", plate = "ABCDEFGH", model = "0xFFFFFFFFFFFFFFFF" } }) do
        c.place, c.items, c.block = "belville", S.pack({ 1, 2, 3 }), 1
        c.ref, c.paint = Vault.ref(c.model, c.items), "abcde"
        local text = S.encode({ garages = {}, cars = { c } }, 1, { rev = 1 }, { [c] = c.ref })
        local back = S.decode(text).cars[1]
        T.equal(Play.said(back, ""), Play.said(c, "")) T.equal(back.ref, c.ref) T.equal(back.paint, "abcde") T.equal(back.rev, c.rev) T.equal(back.thin, true)
        -- Any letter that changes is seen.
        for i = 1, #text, 7 do T.equal(S.decode(text:sub(1, i - 1) .. (text:sub(i, i) == "A" and "B" or "A") .. text:sub(i + 1)), nil) end
    end
end)
