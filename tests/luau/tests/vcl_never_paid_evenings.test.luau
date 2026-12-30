-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL garages, evenings with money and changes of place: looks seen, paid or left in the middle, repairs and stations paid, two cars that change
-- places, the garage of the street and a parking under it, saves that fail, older saves, the script or the game started again, a street the game
-- empties or does not tell of. After each step: each car is once in the record, its look is the last one that was paid, on its body too, and the
-- money is what was asked for. The numbers are fixed: a failure comes again.
local T = require("vise_test")
local G = require("vcl_garage")
local Play = require("vcl_garage_game")
local Shelves = require("vcl_shelf_world")
local Store = require("vcl_garage_store")
local S = G.places_of()
-- One evening in two, every look that may leave the save is only in the files, as when it is full.
local fit = Store._fit
local function thin(self, d, b, more, spare, but)
    local text, lines = fit(self, d, b, more, spare, but)
    if not text then return text, lines end
    lines = {}
    for _, list in ipairs({ d.ghosts or {}, d.cars }) do for _, c in ipairs(list) do if (c.block or 1) == b and c ~= but then lines[c] = self:_safe(c) end end end
    return self:_text(d, b, more, lines), lines
end
local function set_of(items) local o = {} for _, i in ipairs(G.unpack(items)) do o[#o + 1] = i end table.sort(o) return table.concat(o, ".") end
local function worn(c) local o = {} for _, i in pairs(c.slots) do o[#o + 1] = i end table.sort(o) return table.concat(o, ".") end
local all = {}
local function evening(seed, o)
    local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648 return math.floor(seed / 65536) % n + 1 end
    local g = Play.game({ parkings = true })
    g.money = 9000000
    g.shelf = Shelves.new(6)
    local function start(street)
        if not street then g.shelf.flush() g.shelf.restart() end
        local next_ = g.w and g.w.next or 0
        g.start(street)
        g.w.next = math.max(g.w.next, next_)                -- (no plate comes twice)
        local w = g.w
        if not street then
            local make = w.spawn
            w.spawn = function(...) local c = make(...) for i = 0, 30 do c.slots[w.BODY + i] = w.parts[w.BODY + i][math.floor(math.sin(i * 7 + c.id * 31) * 999) % 2 + 1] end return c end
            w.keeps = o.keeps and 120 or nil
        end
    end
    start()
    local p = g.park_under({ n = 8 })
    g.own("suburban") g.own("starter") g.run(1)
    for _, b in ipairs({ { "belville", "garage" }, { "belville", "place" }, { "pk_test", "place" }, { "pk_test", "place" }, { "pk_test", "paint" }, { "pk_test", "custom" }, { "pk_test", "repair" }, { "belville", "paint" } }) do local ok, why = g.garage:buy(b[1], b[2]) T.truthy(ok, b[1] .. b[2] .. tostring(why)) g.run(0.5) end
    local below, saves, want, money = false, {}, {}, g.money
    local GEAR, bought = { "repair", "custom" }, {}
    local function off() if g.w.player.car then g.w.get_out() end end
    local function copy(t) local out = {} for k, v in pairs(t) do out[k] = v end return out end
    local function reset() below = false g.stand(p, false) g.w.player.x, g.w.player.y, g.w.player.z, g.w.player.car = S.belville.x, S.belville.y + 12, g.w.floor, nil end
    local function check(what)
        local d, n, spots, used = g.garage.d, 0, {}, {}
        for _ in pairs(want) do n = n + 1 end
        T.equal(#d.cars, n, "cars, " .. what) T.equal(g.money, money, "money, " .. what)
        for _, c in ipairs(d.cars) do
            local w = want[c.uid] T.truthy(w, "unknown " .. c.uid .. ", " .. what)
            T.equal(c.plate, w.plate, what)
            if g.garage.store:look(c) == "ok" then T.equal(set_of(c.items), w.look, "the look of " .. c.uid .. " in its record, " .. what) else T.truthy(not c.lost, "lost, " .. what) end
            local k = c.place .. ":" .. c.spot T.truthy(c.clash or not spots[k], "two on one place, " .. what) spots[k] = true
        end
        for uid, l in pairs(g.garage.live) do
            T.truthy(want[uid], "a car of nobody, " .. what)
            if l.e then
                T.truthy(not used[l.e], what) used[l.e] = true
                local v = g.w.cars[l.e]
                if v and not l.step and not l.mend and not g.garage.session and not l.lack then T.equal(worn(v), want[uid].look, "what " .. uid .. " wears, " .. what) end
            end
        end
        -- never two bodies of one record
        local by = {}
        for _, v in pairs(g.w.cars) do if not v.hidden then local k = v.plate:gsub("%s+$", "") by[k] = (by[k] or 0) + 1 end end
        for uid, w in pairs(want) do if (by[w.plate] or 0) > 1 then return w.plate end end
        T.truthy(not g.fell, "fell, " .. what)
        return nil
    end
    local function settle() for _ = 1, 8 do if not check("later") then return end g.run(3, false, 0.1) end error("two bodies stay: " .. tostring(check("x"))) end
    for step = 1, o.steps do
        local what, list = rnd(20), g.garage.d.cars
        local c = #list > 0 and list[rnd(#list)] or nil
        g.fail = rnd(7) == 1 and { [G.SAVE_NAMES[rnd(3)]] = true } or rnd(14) == 1 and { core = true } or {}
        local name = nil
        local before = g.money
        if what <= 3 then
            local free = g.garage:free_spot(below and "pk_test" or "belville")
            if free then
                local top, had = g.garage.d.top, #list
                if below then g.keep_in(p, free) else g.park("belville", free) end
                if #g.garage.d.cars > had then local k = g.garage.d.cars[#g.garage.d.cars] want[k.uid] = { plate = k.plate, look = set_of(k.items) } T.equal(k.uid, top + 1) name = "keep" end
                off()
            end
        elseif what == 4 then off() if below then g.up(p) else g.down(p) end below = not below name = "level"
        elseif what == 5 and c then if g.garage:transfer(c.uid, ({ "belville", "pk_test" })[rnd(2)]) then name = "transfer" end
        elseif what == 6 and #list > 1 then local ok, why = g.garage:swap(c.uid, list[rnd(#list)].uid) if ok then name = "swap" end
        elseif what == 7 and c and rnd(3) == 1 then if g.garage:let_go(c.uid) or g.garage:give_up(c.uid) then want[c.uid] = nil name = "gone" end
        elseif what == 8 and c then if g.garage:bring_back(c.uid) then name = "back" end
        elseif what == 9 then
            for uid, l in pairs(g.garage.live) do
                if l.e and not l.step and g.w.cars[l.e] and (g.w.cars[l.e].z < 0) == below then
                    local v = g.w.cars[l.e] g.w.get_in(v) local far = below and p.spots[1] or S.belville g.w.drive(far.x + 8 + rnd(16), far.y + 9 + rnd(16), v.z) g.run(0.6) off() name = "drive" break
                end
            end
        elseif what <= 13 then                              -- a look: seen, then paid, or left in the middle of something
            local uid = nil
            for _, k in ipairs(list) do local l = g.garage.live[k.uid] if l and l.e and not l.step and k.at == "i" and (k.place == "pk_test") == below then uid = uid or k.uid if rnd(2) == 1 then uid = k.uid end end end
            if uid then
                local v = g.w.cars[g.garage.live[uid].e]
                g.w.player.x, g.w.player.y, g.w.player.z = v.x + 2, v.y, v.z
                local coat = rnd(2)
                local ok = g.garage:preview(uid, coat, (coat == 1 and 0x11000000 or 0x12000000) + rnd(40))
                g.run(0.3)
                if ok and rnd(3) > 1 and g.garage.session then
                    local shown, twice = worn(v), rnd(4) == 1
                    ok = g.garage:confirm()
                    if ok then money = money - G.PRICE.respray want[uid].look = shown name = "paid" end
                    if twice then T.truthy(not g.garage:confirm()) end
                elseif ok then name = "seen" if rnd(3) == 1 then g.garage:cancel() end end
            end
        elseif what == 14 and c then local ok = g.garage:pay_repair(c.uid, 500) if ok then money = money - 500 name = "fix" end
        elseif what == 15 then local k = GEAR[rnd(2)] local place = rnd(2) == 1 and "belville" or "pk_test" local ok = g.garage:buy(place, k) if ok then money = money - G.PRICE[k] name = "station" end
        elseif what == 16 and not next(g.fail) then g.shelf.flush() saves[#saves + 1] = { snap = g.snapshot(), want = {} , money = money } for k, w in pairs(want) do saves[#saves].want[k] = copy(w) end if #saves > 4 then table.remove(saves, 1) end name = "save"
        elseif what == 17 and #saves > 0 then
            local s = saves[rnd(#saves)]
            local how = rnd(3)
            if how == 1 then local seen = {} for e, v in pairs(g.w.cars) do local k = v.plate:gsub("%s+$", "") for _, w in pairs(s.want) do if w.plate == k and w.look == worn(v) then seen[e] = true end end end
                for e in pairs(g.w.cars) do if not seen[e] then g.w.cars[e] = nil end end end
            g.fail = {} g.load(s.snap) want, money = {}, s.money for k, w in pairs(s.want) do want[k] = copy(w) end
            if how > 1 then g.w.cars = {} end               -- (else: the street of before is still there, as after a load without the world)
            g.w.stored = {} reset() g.run(1) name = "load" .. (how > 1 and "" or "_street")
        elseif what == 18 then
            g.fail = {} g.run(6) g.w.stored = {}
            if rnd(2) == 1 and not below then off() if rnd(2) == 1 then g.garage:unload() end start(true) name = "script" else start() reset() name = "start" end
            g.run(1)
        elseif what == 19 and not below then off() g.go(S.belville.x + 400, S.belville.y) g.run(4) g.go(S.belville.x, S.belville.y + 12) g.run(1) name = "far"
        elseif what == 20 then                              -- the game takes one away, or tells no list for a while
            if rnd(2) == 1 then for e, v in pairs(g.w.cars) do if v.handle ~= g.w.player.car then g.w.cars[e] = nil break end end name = "taken"
            else local n = g.w.places g.w.places = 0 g.run(2) g.w.places = n name = "blind" end
        end
        if g.money ~= before and money ~= g.money and not (what == 17) then error("money moved: " .. before .. " > " .. g.money .. " at step " .. step .. " what " .. what) end
        if name then all[name] = (all[name] or 0) + 1 end
        g.run(0.3)
        local at = "step " .. step .. " what " .. what .. " " .. tostring(name)
        check(at)
        if next(g.fail) then g.fail = {} g.run(6, false, 0.1) check(at .. " later") end
        if rnd(4) == 1 then g.run(4, false, 0.1) local ok, err = pcall(settle) if not ok then error(at .. ": " .. tostring(err)) end end
    end
    g.fail = {} off() if below then g.up(p) end g.run(8, false, 0.1) check("the end")
    start() reset() g.run(16, false, 0.1) check("the end, again") settle()
    g.down(p) g.run(20, false, 0.1) check("the end, below")
    for _, c in ipairs(g.garage:cars("pk_test")) do local l = g.garage.live[c.uid] T.truthy(l and l.e and not l.step, "it stands: " .. c.uid) end
end
for seed = 1, 2 do T.test("evening " .. seed, function()
    Store._fit = seed % 2 == 0 and thin or fit
    local ok, err = pcall(evening, seed * 104729, { steps = 60, keeps = seed == 2 })
    Store._fit = fit
    T.truthy(ok, tostring(err))
end) end
T.test("events", function() local t = {} for k, n in pairs(all) do t[#t + 1] = k .. "=" .. n end table.sort(t) T.truthy(all.paid and all.keep and all.load, table.concat(t, " ")) end)
