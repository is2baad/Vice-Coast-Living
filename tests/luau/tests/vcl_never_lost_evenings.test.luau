-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Long evenings of anything in any order, in two buildings: cars kept, driven, lent to thieves, burnt, towed ; saves loaded back and forth, the
-- script started again, another character, deaths, missions, a building that is gone, a game that refuses or does not answer, at any moment of a
-- passage. What must be true after each step: every car he kept is exactly once in the record, with one body at most, a page reaches it, nothing
-- is paid, and neither he nor a car is under a level. And at the end each car is there again as he had it. The numbers are fixed: a failure
-- comes again.
local T = require("vise_test")
local G = require("vcl_garage")
local L = require("vcl_parking_world")
local W = require("vcl_safe_world")
local Store = require("vcl_garage_store")
local GROUND = W.GROUND

-- Two evenings in three with the vault, and a save so small that most of the looks are only there.
local LIMIT, SPARE, LINE = Store.LIMIT, Store.SPARE, Store.LINE
local function evening(seed, steps)
    local first = seed
    local vault = seed % 3 ~= 0
    if vault then Store.LIMIT, Store.SPARE, Store.LINE = 620, { 40, 10, 10 }, 160 else Store.LIMIT, Store.SPARE, Store.LINE = LIMIT, SPARE, LINE end
    local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648 return math.floor(seed / 64) % n + 1 end
    local s = W.new({ own = { "suburban", "starter", "villa" }, keeps = 150, vault = vault, blocks = vault and 1 or nil, preset = rnd(2) == 1 and "luxury12" or "compact4" })
    local g = s.g
    s.turn(1) T.truthy(g.garage:buy("pk_ocean", "place")) s.turn(1)
    s.turn(1) T.truthy(g.garage:buy("pk_ocean", "paint")) s.turn(1)
    local looks, his, saves, money, last, done = {}, {}, {}, g.money, "", {}
    local trail, heard = {}, 0
    local function check()
        for _, c in ipairs(g.garage.d and g.garage.d.cars or {}) do if c.thin then done.lines = (done.lines or 0) + 1 end end
        local at = "evening " .. first .. ", " .. table.concat(trail, ",", math.max(1, #trail - 7)) .. ": "
        local d, seen, spots = g.garage.d, {}, {}
        T.truthy(not s.error, at .. tostring(s.error))
        -- (one he left on a place of his is kept for him when he goes up)
        for k = heard + 1, #g.logs do
            local uid, plate = tonumber(string.match(g.logs[k], "GARAGE|PARKED|(%d+)|")), nil
            local c = uid and not his[uid] and g.garage:car(uid)
            if c then his[uid], plate = true, c.plate end
            if plate and not looks[plate] then looks[plate] = {} for _, i in ipairs(G.unpack(c.items)) do looks[plate][g.w.slot_of[i]] = i end end
        end
        heard = #g.logs
        for _, c in ipairs(d.cars) do
            T.truthy(not seen[c.uid], at .. "a car twice in the record")
            seen[c.uid] = true
            T.truthy(his[c.uid], at .. "a car that he never kept")
            local key = c.place .. ":" .. c.spot
            T.truthy(c.clash or not spots[key], at .. "two on one place")
            spots[key] = true
            T.truthy(s.bodies(c.uid) <= 1, at .. "two bodies of one car, " .. s.logs())
            local l = g.garage.live[c.uid]
            T.truthy(c.at ~= "o" or l and l.e, at .. "out, and nowhere: " .. s.logs())
            -- A page reaches it: that of its garage, or the one of the cars without a place.
            local found = false
            for _, p in ipairs(g.garage:places()) do if p.own and p.id == c.place then found = true end end
            for _, k in ipairs(g.garage:stranded()) do if k.uid == c.uid then found = true end end
            T.truthy(found, at .. "no page reaches a car")
        end
        for uid in pairs(his) do T.truthy(seen[uid], at .. "a car is lost, " .. s.logs()) end
        T.equal(g.money, money, at .. "money")
        T.equal(s.ghosts(), 0, at .. "a hidden car stays, " .. s.logs())
        T.truthy((s.worst or 0) < 12, at .. "he fell for " .. math.floor(s.worst or 0) .. " s, " .. s.logs())
        -- (a car of nobody under a building that no script knows is out of reach)
        for e, c in pairs(g.w.cars) do T.truthy((c.void or 0) < 12 or s.no_site and not g.garage:uid_of(e), at .. "a car falls, z=" .. math.floor(c.z) .. " " .. s.logs()) end
    end
    local function calm()
        s.w.dead, g.w.mission, s.w.mission = false, false, false
        local ok = s.turn(45, function() return s.settled() and s.w.curtain == 0 and not s.w.held and (s.w.me.z > W.DEEP or s.w.parking.inside ~= nil or s.w.remote.inside ~= nil) end)
        T.truthy(ok, "evening " .. first .. ", " .. table.concat(trail, ",", math.max(1, #trail - 7)) .. ": it never ends: held=" .. tostring(s.w.held) .. " dark=" .. s.w.curtain .. " " .. s.logs())
        s.turn(3)
    end
    local function outside()                                -- he is in the street, by whatever way
        if s.w.parking.inside then
            if s.w.seat then pcall(s.drive_out) else pcall(s.lift_up) end
            if s.w.parking.inside then last = last .. "!" end
        end
        if s.w.parking.inside or s.w.me.z < GROUND - 5 or s.w.remote.inside then s.away() s.turn(2) end
    end
    -- (a car of nobody at the gate shuts it, as it must: somebody took them away)
    local function tidy() for e, c in pairs(g.w.cars) do if not g.garage:uid_of(e) and e ~= s.w.seat then g.w.cars[e] = nil end end g.w.stored = {} end
    local function some() local list = g.garage.d.cars return #list > 0 and list[rnd(#list)] or nil end
    local function body(c) local l = c and g.garage.live[c.uid] return l and l.e and not l.step and g.w.cars[l.e] or nil end
    local function down() if not s.w.parking.inside then outside() tidy() s.drive_in(s.spawn()) s.rise() s.turn(6) end end
    local function at() return rnd(3) == 1 and s.bay or s.ocean end
    -- What comes in the middle of what he does.
    local function blow(what)
        if what == 1 and #saves > 0 then
            local k = saves[rnd(#saves)]
            trail[#trail + 1] = "load"
            check()                                         -- (what was kept until now is known)
            local keep = rnd(3) == 1
            s.load(k.disk, { keep = keep, car = not keep and rnd(2) == 1 })
            his, money = table.clone(k.his), k.money
        elseif what == 2 and vault and rnd(2) == 1 then trail[#trail + 1] = "boot" s.boot()
        elseif what == 2 then trail[#trail + 1] = "restart" s.restart({ crash = rnd(2) == 1 })
        elseif what == 3 then
            trail[#trail + 1] = "other"
            s.who = s.who == "jason" and "lucia" or "jason"
            if s.w.seat then s.rise() end
            s.away()
        elseif what == 4 then
            trail[#trail + 1] = "dies"
            s.w.dead = true s.turn(2) s.w.dead = false
            s.away()
        elseif what == 5 then trail[#trail + 1] = "mission" g.w.mission, s.w.mission = true, true
        elseif what == 6 then trail[#trail + 1] = "slow" s.turn(6, nil, 0.5) end
    end
    -- One passage, cut after some ticks by something else.
    local function cut(start)
        if not pcall(start) then return end
        s.turn(rnd(80) * 0.05)
        blow(rnd(6))
    end
    local acts = {
        function()                                          -- a new car, kept
            outside() tidy()
            local pk, c = nil, s.spawn(s.ocean)
            c.slots[g.w.WHEEL] = 0x20000000 + rnd(5)
            -- (tinted: a copy is tried first. One time in three the game may still refuse, and the save too)
            if vault then s.dress(c, rnd(900)) end
            if rnd(2) == 1 then c.slots[g.w.TINT] = 0x30000000 + rnd(3) end
            if rnd(3) > 1 then g.w.refuse, g.w.stuck, g.fail = nil, nil, {} end
            pk = s.drive_in(c, at())
            local q = s.free(pk)
            if q then
                local uid = s.keep(c, q)
                his[uid], looks[c.plate] = true, table.clone(c.slots)
                done.kept = (done.kept or 0) + 1
            end
            if rnd(2) == 1 then s.rise() end
        end,
        function()                                          -- one of his cars, out
            local c = some()
            down()
            local b = body(c)
            for _, k in ipairs(g.garage.d.cars) do local q = body(k) if not (b and b.z < 0) and q and q.z < 0 then b = q end end
            if b and b.z < 0 then s.sit(b) s.turn(0.2) if s.drive_out() then done.out = (done.out or 0) + 1 end end
        end,
        function() outside() done.up = (done.up or 0) + 1 end,
        function() outside() s.away() s.turn(3) s.at(s.ocean.access.x + 5, s.ocean.access.y) s.turn(4) end,
        function() saves[#saves + 1] = { disk = s.save(), his = table.clone(his), money = money } if #saves > 5 then table.remove(saves, 1) end end,
        function() blow(1) end,
        function() blow(2) end,
        function() blow(2 + rnd(2)) end,
        function()                                          -- cut on the way in
            outside()
            local c = body(some())
            local a = at().access
            cut(function()
                if not c or c.z < 0 then c = s.spawn() end
                c.x, c.y, c.z, c.speed = a.x, a.y, GROUND + 0.6, 0
                s.sit(c) s.turn(1) s.key()
            end)
        end,
        function()                                          -- cut on the way out, by car or by the lift
            local pk = s.w.parking.inside
            if not pk then return end
            cut(function() if s.w.seat then s.to_gate() s.key() else s.cabin() L.pick(s.w, "Street") end end)
        end,
        function()                                          -- something happens to one of his cars
            local c = some()
            local b = body(c)
            if not b or b.handle == s.w.seat then return end
            local what = rnd(4)
            if what == 1 then b.dead = true
            elseif what == 2 and b.z > 0 then b.x, b.y = b.x + 30, b.y + 4                       -- towed
            elseif what == 3 and b.z > 0 then b.driver, b.x = string.rep("n", 16), b.x + 90 s.turn(3) g.w.cars[b.handle] = nil      -- a thief, then the game has it
            else g.w.cars[b.handle] = nil end                                                    -- the game takes it
        end,
        function()                                          -- the building is gone for a while
            local gone = rnd(2)
            s.no_site = function(q) return (q == s.homes[3]) == (gone == 2) end
            s.w.parking.sites = {} s.w.parking:changed()
            s.turn(4)
            check()
            if rnd(2) == 1 then g.garage:rescue() else local c = some() if c then g.garage:bring_here(c.uid) end end
            s.turn(rnd(120) * 0.05)
            if rnd(2) == 1 then s.no_site = nil s.w.parking.sites = {} s.w.parking:changed() end
        end,
        function() local c = some() if c then g.garage:bring_back(c.uid) end end,
        function()
            local c = some()
            local t = c and g.garage:targets(c.uid) or {}
            if #t > 0 then t = t[rnd(#t)] if g.garage:transfer(c.uid, t.place, t.n) then done.moved = (done.moved or 0) + 1 end end
        end,
        function() g.w.refuse = rnd(2) == 1 or nil g.w.stuck = rnd(3) == 1 or nil end,
        function() g.fail = rnd(2) == 1 and { [G.SAVE_NAMES[rnd(3)]] = true } or {} end,
        function() local c = some() local b = body(c) if b and b.z < 0 then s.sit(b) b.x, b.y = b.x + 1, b.y + 4 s.turn(1.5) s.rise() end end,
        function() outside() local c = body(some()) if c and c.z > 0 then s.drive_in(c, at()) s.rise() end end,        -- into any of the two
        function()                                          -- two of his cars change places, now or in the middle of something
            local a, b = some(), some()
            if a and b and a ~= b then
                if rnd(3) == 1 then cut(function() if not g.garage:swap(a.uid, b.uid) then error("no") end end)
                elseif g.garage:swap(a.uid, b.uid) then done.swapped = (done.swapped or 0) + 1 end
            end
        end,
        function()                                          -- one is brought to the gate
            down()
            if s.w.seat then s.rise() end
            tidy()
            for _, c in ipairs(g.garage.d.cars) do
                local b = body(c)
                if b and b.z < 0 then
                    s.w.me.x, s.w.me.y = b.x + 1.8, b.y s.turn(0.2)
                    if rnd(3) == 1 then return cut(function() if not g.garage:fetch(c.uid) then error("no") end end) end
                    if g.garage:fetch(c.uid) then done.fetched = (done.fetched or 0) + 1 s.turn(4) return end
                end
            end
        end,
        function()                                          -- a color is looked at, and he does not pay
            down()
            if s.w.seat then s.rise() end
            for _, c in ipairs(g.garage.d.cars) do
                local b = body(c)
                if s.w.parking.inside and not s.w.seat and b and b.z < 0 then
                    s.w.me.x, s.w.me.y = b.x + 1.8, b.y s.turn(0.2)
                    local list = g.garage:colors(c.uid, 1)
                    if list and g.garage:preview(c.uid, 1, list[rnd(#list)].part) then
                        done.colors = (done.colors or 0) + 1
                        s.turn(rnd(20) * 0.05)
                        if rnd(2) == 1 then blow(rnd(6)) end
                        return
                    end
                end
            end
        end,
    }
    for n = 1, steps do
        local what = (n < 3 or n == 4) and 1 or rnd(#acts)   -- (two cars to begin with ; the game starts again, and a third)
        if n == 4 and vault then g.w.refuse, g.w.stuck, g.fail = nil, nil, {} s.boot() calm() check() end
        trail[#trail + 1] = tostring(what)
        s.worst = 0
        local ok, err = pcall(acts[what])
        if not ok then done["fail" .. what .. " " .. string.sub(tostring(err), 1, 330)] = 1 end
        calm()
        check()
    end
    -- The end of the evening: nothing refuses any more, and each car is there as he had it.
    g.w.refuse, g.w.stuck, g.fail, s.no_site = nil, nil, {}, nil
    s.w.parking.sites = {} s.w.parking:changed()
    trail[#trail + 1] = "end"
    outside() s.away() s.turn(12)
    for _, c in ipairs(table.clone(g.garage.d.cars)) do g.garage:bring_back(c.uid) end
    g.garage:rescue()
    s.turn(8) check()
    local seen = 0
    for _, a in ipairs({ s.ocean, s.bay }) do
        outside()
        for e in pairs(g.w.cars) do if not g.garage:uid_of(e) then g.w.cars[e] = nil end end
        g.w.stored = {}
        local came = s.spawn(a)
        local pk = s.drive_in(came, a)
        s.turn(40)
        for _, c in ipairs(g.garage:cars(pk.id)) do
            local l = g.garage.live[c.uid]
            local b = l and l.e and not l.step and g.w.cars[l.e]
            T.truthy(b and not b.hidden and c.at == "i", "evening " .. first .. ": not on its place at the end, " .. tostring(l and l.step) .. " " .. s.logs())
            for slot, i in pairs(looks[c.plate] or {}) do T.truthy(b.slots[slot] == i, "evening " .. first .. ": its look, " .. string.format("%x", slot)) end
            seen = seen + 1
        end
    end
    T.equal(seen, #g.garage.d.cars, "all of them seen")
    check()
    return done
end

local total = {}
for block = 0, 3 do
    T.test("evenings of anything, part " .. block + 1, function()
        local all = {}
        for k = 1, 3 do for name, n in pairs(evening(1000 * block + 17 * k, 30)) do all[name] = (all[name] or 0) + n end end
        for name, n in pairs(all) do total[name] = (total[name] or 0) + n end
    end)
end
T.test("they were full evenings", function() for _, name in ipairs({ "kept", "out", "up", "moved", "swapped", "fetched", "colors", "lines" }) do T.truthy((total[name] or 0) >= 2, name .. ": " .. tostring(total[name])) end end)
