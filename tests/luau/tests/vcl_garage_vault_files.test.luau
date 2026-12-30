-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL garages, many cars: the files of the looks gone, cut, damaged, of another computer or of another day, and put back.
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

T.test("the files are gone, cut, or of another computer: every car is there, plain, says so, and finds its look again with its files", function()
    Play.seed(31)
    local p = Play.new()
    collect(p, 60) p.rest() p.w.flush() p.start(p.text) p.rest() p.w.flush()
    local want, text, files = p.truth(), clone(p.text), {}
    for i = 1, 6 do files[i] = clone(p.w.file[i]) end
    local lines = p.s:told(p.d).lines
    T.truthy(lines > 30)
    for _, how in ipairs({ "gone", "cut", "other", "no scripts" }) do
        local other = Play.new() Play.seed(77) for _ = 1, 5 do other.add(Play.car(other.top())) end other.rest() other.w.flush()
        for i = 1, 6 do
            if how == "gone" then p.w.file[i] = {} elseif how == "cut" then p.w.file[i] = false elseif how == "other" then p.w.file[i] = clone(other.w.file[i]) else p.w.gone[i] = true end
        end
        p.start(text, false)
        for _, c in ipairs(p.d.cars) do if c.thin then T.equal(p.s:look(c), "wait") end end          -- nothing is said before the shelves had time to come
        p.tick(16)
        T.equal(p.check(want, true, how), lines, how)
        T.truthy(p.heard("LOST_LOOK"))
        -- He plays with them: they move, go out, are written again. Their looks go on being named.
        local now = clone(want)
        for i = 1, 60, 7 do
            local c = p.d.cars[i]
            T.truthy(p.set(c, { at = "o", spot = 200 + i }))
            local items = want[c.uid]:match("|([^|]*)$")
            now[c.uid] = Play.said(c, items)
        end
        p.rest()
        local after = clone(p.text)
        for i = 1, 6 do p.w.file[i], p.w.gone[i] = clone(files[i]), nil end
        p.start(after) p.check(now, false, how .. ", put back")
        p.start(text) p.check(want, false, how .. ", the save of before")
    end
end)

T.test("one file is gone, cut, or an older one: no look is lost, and the copies are made again", function()
    Play.seed(41)
    local p = Play.new()
    collect(p, 40) p.rest() p.w.flush() p.start(p.text)
    local older = {} for i = 1, 6 do older[i] = clone(p.w.file[i]) end
    collect(p, 60) p.rest() p.w.flush() p.start(p.text) p.rest() p.w.flush()
    local want, text, files = p.truth(), clone(p.text), {}
    for i = 1, 6 do files[i] = clone(p.w.file[i]) end
    for n = 1, 6 do
        for _, how in ipairs({ "gone", "cut", "older", "letters" }) do
            for i = 1, 6 do p.w.file[i] = clone(files[i]) end
            if how == "gone" then p.w.file[n] = {} elseif how == "cut" then p.w.file[n] = false elseif how == "older" then p.w.file[n] = clone(older[n])
            else for k, v in pairs(p.w.file[n]) do p.w.file[n][k] = v:sub(1, 60) .. "$$$" .. v:sub(64) end end
            p.start(text) p.check(want, false, how .. " " .. n)
            p.rest() p.w.flush()
            for _, c in ipairs(p.d.cars) do T.truthy(p.v:copies(c.thin and c.ref or p.s:_name(c)) >= 2, how .. " " .. n) end
            -- So another one may go afterwards.
            p.w.file[n % 6 + 1] = {}
            p.start(text) p.check(want, false, how .. " " .. n .. ", then the next")
        end
    end
end)

T.test("a lost look: the plain car parked as it is goes on waiting for it, changed it has the new one", function()
    Play.seed(51)
    local p = Play.new()
    collect(p, 40) p.rest() p.w.flush() p.start(p.text) p.rest() p.w.flush()
    local want, files = p.truth(), {}
    for i = 1, 6 do files[i] = clone(p.w.file[i]) p.w.file[i] = {} end
    p.start(p.text)
    local a, b = nil, nil
    for _, c in ipairs(p.d.cars) do if c.thin then p.s:look(c) if not a then a = c elseif not b then b = c end end end
    T.truthy(a.lost and b.lost)
    local plain = (Play.look(1))
    p.s:plain(a, plain) p.s:plain(b, plain)
    T.equal(a.items, plain)
    local turned = plain:sub(6) .. plain:sub(1, 5)          -- the same parts, told in another order
    T.truthy(p.set(a, { items = turned, spot = 300 })) T.truthy(a.thin and a.lost)
    for i = #p.d.cars, 1, -1 do local c = p.d.cars[i] if not c.thin and c.block == b.block then want[c.uid] = nil p.erase(c) end end   -- (the files gone, nothing makes room)
    local new = (Play.look(2))
    T.truthy(p.set(b, { items = new, spot = 301 })) T.truthy(not b.thin and not b.lost)
    local wa, wb = Play.said(a, want[a.uid]:match("|([^|]*)$")), Play.said(b)
    want[a.uid], want[b.uid] = wa, wb
    for i = 1, 6 do p.w.file[i] = files[i] end
    p.start(p.text) p.check(want)
end)
