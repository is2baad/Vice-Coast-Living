-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Evenings at random over several saves and stories, for vcl_garage_vault_chance and _hurt.
local T = require("vise_test")
local Play = require("vcl_vault_play")
local clone, rnd = Play.clone, Play.rnd
local Chance = {}

function Chance.change(c)
    local how = rnd(6)
    if how == 0 then return { items = (Play.look(rnd(20) + 1)) } end
    if how == 1 then return { place = Play.PLACES[rnd(#Play.PLACES) + 1], spot = 100 + rnd(400) } end
    if how == 2 then return { state = { dirt = rnd(101) / 100, inside = 0, mud = 0, fuel = rnd(101) / 100, engine = 60, body = rnd(100), tires = rnd(16) } } end
    if how == 3 then return { items = c.items } end                          -- parked again as it is: whole again
    return { at = c.at == "i" and "o" or "i" }
end

-- hurt(p): something that befalls the files, between two evenings ; nil: nothing but crashes and writes that did not happen
function Chance.play(seed, evenings, hurt)
    Play.seed(seed)
    local p = Play.new({ limit = seed % 3 == 0 and 24000 or nil })
    local slots, want, last = { { text = {}, want = {} } }, {}, 1
    local all = {}                                                             -- every look that ever was in a file, for the end
    local function flush(i) p.w.flush(i) for k, v in pairs(p.w.file[i] or {}) do all[k] = all[k] or v end end   -- (the first: later ones may be damaged)
    local function save(n) slots[n], last = { text = clone(p.text), want = clone(want) }, n end
    local most, lost, lines = 0, 0, 0
    for _ = 1, 3 do p.fill() p.rest() for i = 1, 6 do flush(i) end p.start(p.text) end      -- three quiet evenings first
    want = p.truth()
    save(1)
    for evening = 1, evenings do
        for _ = 1, 10 + rnd(20) do
            T.wait(1)
            local what, n = rnd(20), #p.d.cars
            if what < 11 or n == 0 then
                local c = Play.car(p.top())
                if p.add(c) then want[c.uid] = Play.said(c) end
            elseif what < 16 then
                local c = p.d.cars[rnd(n) + 1]
                if p.s:look(c) == "ok" and p.set(c, Chance.change(c)) then want[c.uid] = Play.said(c) end
            elseif what < 17 then
                local c = p.d.cars[rnd(n) + 1]
                if p.erase(c) then want[c.uid] = nil end
            elseif what < 18 then if rnd(2) == 0 then p.rest() else p.tick(rnd(8)) end
            elseif what < 19 then flush(rnd(6) + 1)
            else save(rnd(5) + 1) end
        end
        most, lines = math.max(most, #p.d.cars), math.max(lines, p.s:told(p.d).lines)
        if rnd(3) > 0 then p.rest() end
        local how = rnd(10)
        if how < 7 then for i = 1, 6 do if how > 1 or rnd(2) == 0 then flush(i) end end save(rnd(5) + 1) end     -- else a crash: nothing of tonight is saved
        for i = 1, 6 do p.w.deaf[i] = rnd(4) == 0 or nil end                   -- VISE says yes and the disk says no, all the next evening
        if hurt then hurt(p) end
        local n = last                                                           -- most of the time he goes on ; else an older save
        if rnd(4) == 0 then repeat n = rnd(5) + 1 until slots[n] end
        if rnd(25) == 0 then slots[6] = { text = {}, want = {} } n = 6 end       -- a new story
        want = clone(slots[n].want)
        if how == 9 then p.load(slots[n].text) else p.start(slots[n].text) end   -- without leaving the game, or a new start of it
        if hurt then p.tick(17) end
        lost = lost + p.check(want, hurt ~= nil, "seed " .. seed .. ", evening " .. evening)
    end
    -- The files as they were on the best day: every save finds all its looks.
    for i = 1, 6 do p.w.file[i], p.w.gone[i], p.w.deaf[i] = i < 3 and clone(all) or {}, nil, nil end
    for n = 1, 6 do if slots[n] then p.start(slots[n].text) p.check(slots[n].want, false, "seed " .. seed .. ", at the end, save " .. n) end end
    return most, lost, lines
end

return Chance
