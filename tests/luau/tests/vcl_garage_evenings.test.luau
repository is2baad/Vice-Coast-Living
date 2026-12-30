-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL garages: whole evenings of anything in any order. The numbers of the evenings are fixed: a failure comes again.
local T = require("vise_test")
local G = require("vcl_garage")
local Play = require("vcl_garage_game")
local Shelves = require("vcl_shelf_world")
local Store = require("vcl_garage_store")
local S = G.places_of()
local function no(v, text) T.truthy(not v, text) end
-- vault: with shelves, and no two cars of the street alike. g.again(): the game starts again, its files written.
local function start(o, vault)
    local g = Play.game({ parkings = true })
    function g.again()
        if not vault then return g.start() end
        g.shelf = g.shelf or Shelves.new(6)
        g.shelf.flush() g.shelf.restart() g.start()
        local w, make = g.w, g.w.spawn
        w.spawn = function(...) local c = make(...) for i = 0, 30 do c.slots[w.BODY + i] = w.parts[w.BODY + i][math.floor(math.sin(i * 7 + c.id * 31) * 999) % 2 + 1] end return c end
    end
    g.again()
    return g, g.park_under(o)
end
local function under(g) local n = 0 for _, c in pairs(g.w.cars) do if c.z < 0 then n = n + 1 end end return n end

-- LONG EVENINGS OF ANYTHING: whatever he does in whatever order, with saves that fail, old saves loaded, the game stopped and levels that go.
-- hits: his cars are hit too, burst their tires or burn, at any moment.
-- vault: no two cars are alike, and their looks go to the shelves (vcl_garage_vault).
local function evening(seed, hits, vault)
    local dice, struck = seed, 0
    local function throw(n) dice = (dice * 69069 + 12345) % 2147483648 return math.floor(dice / 64) % n + 1 end
    local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648 return math.floor(seed / (vault and 65536 or 64)) % n + 1 end
    local g, p = start({ n = 8 }, vault)
    local lines = 0
    g.own("suburban") g.own("starter") g.run(1)
    T.truthy(g.garage:buy("belville", "garage")) T.truthy(g.garage:buy("pk_test", "place")) T.truthy(g.garage:buy("pk_test", "place")) g.run(1)
    local function off() if g.w.player.car then g.w.get_out() end end
    local below, places, saved, said = false, { "belville", "pk_test" }, nil, {}
    local money = g.money
    -- What must be true at any moment.
    local function check(what)
        local at, d = "seed step " .. what, g.garage.d
        local seen, spots = {}, {}
        for _, c in ipairs(d.cars) do
            no(seen[c.uid], "twice, " .. at) seen[c.uid] = true
            local k = c.place .. ":" .. c.spot
            if not c.clash then no(spots[k], "two on one place, " .. at) spots[k] = true end
        end
        if vault then lines = math.max(lines, g.garage.store:told(d).lines) T.equal(g.garage.store:told(d).lost, 0) end
        local used = {}
        for uid, l in pairs(g.garage.live) do
            T.truthy(seen[uid], "a car of nobody, " .. at)
            if l.e then no(used[l.e], "one car for two records, " .. at) used[l.e] = true end
        end
        T.equal(g.money, money, "money, " .. at)
        no(g.fell, "fell, " .. at)
        return #d.cars
    end
    local function rows() local n = 0 for b = 1, 3 do for _ in (g.blocks[G.SAVE_NAMES[b]] or ""):gmatch("\n[vt]|") do n = n + 1 end end return n end
    local n = 0
    for step = 1, 45 do
        local what = rnd(12)
        local list = g.garage.d.cars
        local c = #list > 0 and list[rnd(#list)] or nil
        g.fail = rnd(6) == 1 and { [G.SAVE_NAMES[rnd(3)]] = true } or {}
        local ok, code = nil, nil
        if what <= 3 then                                   -- a new car
            local free = g.garage:free_spot(below and "pk_test" or "belville")
            if free then
                if below then g.keep_in(p, free) else g.park("belville", free) end
                off()
            end
        elseif what == 4 then if below then g.up(p) else g.down(p) end below = not below
        elseif what == 5 and c then ok, code = g.garage:transfer(c.uid, places[rnd(2)])
        elseif what == 6 and c then ok, code = g.garage:bring_back(c.uid)
        elseif what == 7 and c and rnd(3) == 1 then ok, code = g.garage:let_go(c.uid)
        elseif what == 8 and c and rnd(3) == 1 then ok, code = g.garage:give_up(c.uid)
        elseif what == 9 then                               -- a drive
            for uid, l in pairs(g.garage.live) do
                if l.e and not l.step and g.w.cars[l.e] and (g.w.cars[l.e].z < 0) == below then
                    local v = g.w.cars[l.e]
                    g.w.get_in(v) local far = below and p.spots[1] or S.belville g.w.drive(far.x + 8 + rnd(16), far.y + 9 + rnd(16), v.z) g.run(0.6) off()
                    break
                end
            end
        elseif what == 10 and not next(g.fail) then if vault then g.shelf.flush() end saved = { snap = g.snapshot(), cars = #list, below = below }
        elseif what == 11 and saved then                    -- the old save is loaded, on foot in the street ; every car of before is in the world no more
            g.load(saved.snap) money = g.money
            g.w.cars = {} below = false g.stand(p, false)
            g.w.player.x, g.w.player.y, g.w.player.z, g.w.player.car = S.belville.x, S.belville.y + 12, g.w.floor, nil
            g.fail = {} g.run(1)
            T.equal(#g.garage.d.cars, saved.cars, "the cars of the save, step " .. step)
        elseif what == 12 then                              -- the game, or the script, starts again
            g.fail = {} g.run(6)
            n = #g.garage.d.cars
            if rnd(2) == 1 and not below and not vault then g.start(true) else
                g.again() below = false g.stand(p, false)
                g.w.player.x, g.w.player.y, g.w.player.z, g.w.player.car = S.belville.x, S.belville.y + 12, g.w.floor, nil
            end
            g.run(1) T.equal(#g.garage.d.cars, n, "after a start, step " .. step)
        end
        if code then said[code] = true end
        if hits and throw(2) == 1 then
            local all = {}
            for _, v in pairs(g.w.cars) do if g.garage:uid_of(v.handle) and not v.dead then all[#all + 1] = v end end
            table.sort(all, function(a, b) return a.id < b.id end)
            local v = all[throw(math.max(1, #all))]
            if v then
                struck = struck + 1
                if throw(3) == 1 then v.dead, v.engine = true, 0 else v.engine, v.body, v.burst = 0.2 + throw(80) / 100, throw(100) / 100, { [({ 0, 1, 4, 5 })[throw(4)]] = true } end
            end
        end
        g.run(0.3)
        check(step)
        if rnd(3) == 1 then g.fail = {} g.run(6, false, 0.1) check(step .. " later") end
    end
    -- In the end: quiet, all in the save, and every car on its place.
    g.fail = {} if below then g.up(p) end off() g.run(8, false, 0.1)
    n = check("the end")
    for _, c in ipairs(g.garage.d.cars) do g.garage:bring_back(c.uid) end
    g.run(8, false, 0.1)
    g.again() g.stand(p, false) g.w.player.x, g.w.player.y, g.w.player.z = S.belville.x, S.belville.y + 12, g.w.floor g.run(16, false, 0.1)
    T.equal(#g.garage.d.cars, n) T.equal(rows(), n)
    local out, live = #g.garage:cars("belville"), 0
    for _, c in pairs(g.w.cars) do if c.z > 0 and g.garage:uid_of(c.handle) then live = live + 1 end end
    T.equal(live, out, "outdoors in the end")
    g.down(p) g.run(20, false, 0.1) T.equal(under(g), #g.garage:cars("pk_test"), "in the level in the end")
    if hits then
        T.truthy(struck > 0, "hit " .. struck)
        for _, v in pairs(g.w.cars) do
            local uid = g.garage:uid_of(v.handle)
            local s = uid and g.garage:car(uid).state
            if s then
                no(v.dead, "a wreck in the end")
                T.truthy((s.engine or 100) >= 30 and (s.body or 100) >= 50 and (s.tires or 0) <= 15, "under the floor")
                T.truthy(math.abs(v.engine - (s.engine or 100) / 100) < 0.06, "engine " .. v.engine .. ", its record " .. tostring(s.engine))
            end
        end
    end
    if vault then T.truthy(lines > 0, "cars whose look is in the vault only, of " .. n) end
    return n
end
for seed = 1, 3 do T.test("anything in any order, evening " .. seed, function() evening(seed * 7919) end) end
for seed = 4, 6 do T.test("the same, and his cars are hit or burn, evening " .. seed, function() evening(seed * 7919, true) end) end
-- As if the save were full all the time: every car that may be a line is one as soon as its block is written.
local function thin(self, d, b, more)
    local lines = {}
    for _, list in ipairs({ d.ghosts or {}, d.cars }) do
        for _, c in ipairs(list) do if (c.block or 1) == b then lines[c] = self:_safe(c) end end
    end
    return self:_text(d, b, more, lines), lines
end
for seed = 7, 10 do T.test("the same, all that may be is in the vault only, evening " .. seed, function()
    local fit = Store._fit
    Store._fit = thin
    local ok, err = pcall(evening, seed * 7919, seed > 8, true)
    Store._fit = fit
    T.truthy(ok, tostring(err))
end) end
