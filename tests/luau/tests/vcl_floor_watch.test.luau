-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The floor of a home that goes missing (a player's log, 28 Dec 2026: a home of 10 x 8 m built whole, then its four floor slabs
-- gone, and every way in ending after 11 s in the dark). Here the world has weight: with nothing under him, he falls.
local T = require("vise_test")
local Shell = require("vcl_shell")
local Remote = require("vcl_remote")
local Runtime = require("vcl_remote_runtime")

local SPOT = { x = -1212.4, y = 2978.6, z = 10.2, heading = 0.7 }
local SLAB = Shell.FLOOR.name
local FINISH = { walls = "white_granite", floor = "marble", ceiling = "white", light = "luxury" }
local BOX = { [SLAB] = { { -2.5, -2.5, 0 }, { 2.5, 2.5, 0.12 } } }
for _, m in ipairs(Shell.INSTEAD) do BOX[m.model] = { m.lo, m.hi } end
local STEP = 0.05

-- Is a point over an object lying flat, and how high is its top?
local function top_at(ob, x, y)
    local b = BOX[ob.model]
    if not b then return nil end
    local c, n, dx, dy = math.cos(ob.heading or 0), math.sin(ob.heading or 0), x - ob.x, y - ob.y
    local a, t = dx * c + dy * n, dy * c - dx * n
    if ob.pitch then
        if ob.model == SLAB then return nil end         -- a slab stood up, behind a wall
        if a < b[1][1] - 1e-6 or a > b[2][1] + 1e-6 or -t < b[1][3] - 1e-6 or -t > b[2][3] + 1e-6 then return nil end
        return ob.z + b[2][2]
    end
    if ob.model == Shell.WALL.name or b[2][3] > 1 then return nil end
    if a < b[1][1] - 1e-6 or a > b[2][1] + 1e-6 or t < b[1][2] - 1e-6 or t > b[2][2] + 1e-6 then return nil end
    return ob.z + b[2][3]
end

local function world(opts)
    opts = opts or {}
    local w = { objects = {}, next = 1, clock = 0, me = { x = SPOT.x, y = SPOT.y, z = SPOT.z, h = SPOT.heading }, held = false, curtain = 0,
        dark = 0, darkest = 0, logs = {}, notes = {}, press = false, delay = opts.delay or 0.1, fell = 0, asked = 0, moves = 0, bare = {} }
    local function each(model, x, y, z, r, fn)
        for id, ob in pairs(w.objects) do
            if ob.model == model and ob.at <= w.clock then
                local far = math.sqrt((ob.x - x) ^ 2 + (ob.y - y) ^ 2 + (ob.z - z) ^ 2)
                if far <= r then fn(id, far) end
            end
        end
    end
    w.props = {
        valid = function(m) return not (w.unknown and w.unknown[m]) end,
        request = function(m, x, y, z)
            w.asked = w.asked + 1
            local how = w.game and w.game(m, x, y, z)       -- "refused", "lost", or seconds
            if how == "refused" then return false end
            if how == "lost" then return true end
            -- The game stands a new object on its lowest point.
            for _, sh in pairs(w.rt.shells) do for _, p in ipairs(sh.list) do if p.model == m and p.lift then z = z + p.lift break end end end
            w.objects[w.next] = { model = m, x = x, y = y, z = z, at = w.clock + (type(how) == "number" and how or w.delay) }
            w.next = w.next + 1
            return true
        end,
        find = function(m, x, y, z, r)
            local best, best_d
            each(m, x, y, z, r, function(id, far) if not best or far < best_d then best, best_d = id, far end end)
            return best
        end,
        same = function(m, x, y, z, r) local out = {} each(m, x, y, z, r, function(id) out[#out + 1] = id end) return out end,
        place = function(e, x, y, z, h, pitch, roll) local ob = w.objects[e] ob.x, ob.y, ob.z, ob.heading, ob.pitch, ob.roll = x, y, z, h, pitch, roll end,
        freeze = function() end, show = function() end, glow = function() end,
        exists = function(e) return w.objects[e] ~= nil end,
        delete = function(e) w.objects[e] = nil end,
        where = function(e) local ob = w.objects[e] if ob then return ob.x, ob.y, ob.z end end,
        light = function() end,
        ray = function(ax, ay, az, bx, by, bz)
            local best
            for _, ob in pairs(w.objects) do
                if ob.at <= w.clock and not w.bare[ob.model] then
                    local top = top_at(ob, ax, ay)
                    if top and top <= az and top >= bz and (not best or top > best) then best = top end
                end
            end
            if best then return ax, ay, best end
        end,
    }
    w.travel = {
        where = function() return w.me.x, w.me.y, w.me.z, w.me.h end,
        move = function(x, y, z, h) w.me = { x = x, y = y, z = z, h = h } w.moves = w.moves + 1 end,
        hold = function(on) w.held = on end, collide = function() end, settled = function() return true end,
    }
    return w
end
local function setup(opts, size)
    local w, list = world(opts), {}
    local h = Remote.create(list, SPOT, { w = size and size[1] or 10, d = size and size[2] or 8, name = "Belville House", finish = not (opts and opts.plain) and FINISH or nil })
    local rows = { { id = Remote.id(h), home = h, name = h.name, may = true, verb = "Enter" } }
    local rt = Runtime.new({ travel = w.travel, props = w.props, homes = function() return rows end,
        pressed = function() local p = w.press w.press = false return p end, hint = function(t) w.hint = t end,
        curtain = function(a) w.curtain = a end, notify = function(t) w.notes[#w.notes + 1] = t end, log = function(s) w.logs[#w.logs + 1] = s end })
    w.rt, w.floor = rt, Remote.floor(h)
    return w, rt, h, rows
end
local function run(w, rt, seconds, each)
    for k = 1, math.floor(seconds / STEP + 0.5) do
        if k % (w.stride or 12) == 0 then T.wait(1) end
        w.clock = w.clock + STEP
        -- Under the ground, only a floor or a hold keeps him up.
        if w.me.z < w.floor + 5 and not w.held then
            local _, _, z = w.props.ray(w.me.x, w.me.y, w.me.z, w.me.x, w.me.y, w.me.z - 1.05)
            if z then w.me.z, w.speed = math.max(w.me.z, z + 1), 0 else
                w.speed = (w.speed or 0) + 9.8 * STEP
                w.me.z = w.me.z - w.speed * STEP
                w.fell = math.max(w.fell, w.floor + 1 - w.me.z)
            end
        else
            w.speed = 0
        end
        rt:step(STEP)
        w.dark = w.curtain >= 0.99 and w.dark + STEP or 0
        w.darkest = math.max(w.darkest, w.dark)
        if each then each() end
    end
end
local function logged(w, part) local n, line = 0, nil for _, l in ipairs(w.logs) do if string.find(l, part, 1, true) then n, line = n + 1, l end end return line, n end
local function count(w) local n = 0 for _ in pairs(w.objects) do n = n + 1 end return n end
-- The slabs of the room itself lose their object.
local function lose(w, rt, how)
    local n = 0
    for _, ob in ipairs(rt.shells["remote.1"].objs) do
        if ob.kind == "floor" and w.objects[ob.e] and (not how or how(ob)) then w.objects[ob.e] = nil n = n + 1 end
    end
    return n
end
local function street(w) return math.abs(w.me.x - SPOT.x) < 0.01 and math.abs(w.me.z - SPOT.z) < 0.01 and not w.held and w.curtain == 0 end

T.test("what replaces a slab covers all of it, its top no higher than the slab's, and a ceiling keeps its underside", function()
    for _, heading in ipairs({ 0, 0.7, 4 }) do
        local frame = { x = 100, y = -50, z = 7, heading = heading }
        local ax = Shell.axes(frame)
        for k = 1, #Shell.INSTEAD do
            for _, kind in ipairs({ "floor", "ceiling" }) do
                local x, y, z = Shell.world(ax, 2.5, 5.5, -0.125)
                local it = { model = SLAB, x = x, y = y, z = z, heading = ax.angle, kind = kind }
                local new = Shell.instead(frame, it, k)
                T.truthy(#new <= 4, "a few pieces: " .. #new)
                for i = 0, 10 do for j = 0, 10 do
                    local px, py = Shell.world(ax, 2.5 - 2.499 + i * 0.4998, 5.5 - 2.499 + j * 0.4998, 0)
                    local top, low = nil, nil
                    for _, p in ipairs(new) do
                        local t = top_at(p, px, py)
                        if t then
                            local m = Shell.INSTEAD[k]
                            top = math.max(top or t, t)
                            low = math.min(low or 1e9, t - (m.tipped and m.hi[2] - m.lo[2] or m.hi[3] - m.lo[3]))
                        end
                    end
                    T.truthy(top, string.format("choice %d: a hole at %d %d", k, i, j))
                    if kind == "floor" then
                        T.truthy(top <= z + Shell.FLOOR_DROP and top > z + Shell.FLOOR_DROP - 0.012, "flush with the slab: " .. top - z)
                    else
                        T.truthy(low >= z - 1e-6 and low < z + 0.012, "the same underside: " .. low - z)
                    end
                end end
            end
        end
    end
    T.truthy(Shell.instead({ x = 0, y = 0, z = 0, heading = 0 }, { model = SLAB, x = 0, y = 0, z = 0, heading = 0, kind = "floor" }, 9) == nil, "no other choice")
end)

T.test("the slabs go while he is in the street: put back before he comes, that alone, and he goes in at once", function()
    local w, rt = setup()
    run(w, rt, 6)
    T.truthy(rt:_whole("remote.1"), "built")
    local asked = w.asked
    T.equal(lose(w, rt), 4)
    run(w, rt, 8)
    T.truthy(rt:_whole("remote.1") and w.asked == asked + 4, "four requests, not a hundred: " .. w.asked - asked)
    T.truthy(not logged(w, "UNLOAD"), "the room was never taken down")
    T.truthy(logged(w, "VCL|REMOTE|VANISHED|remote.1|pieces=4|floor=4|" .. SLAB), "said in one line")
    w.press = true
    run(w, rt, 1.5)
    T.truthy(rt.inside == "remote.1" and w.darkest < 1 and w.fell < 0.1, "in: " .. w.darkest)
end)

T.test("the slabs go the instant before the key: he waits at the door in the light, then goes in", function()
    local w, rt = setup()
    run(w, rt, 6)
    lose(w, rt)
    w.press = true
    run(w, rt, 4)
    T.truthy(rt.inside == "remote.1" and w.darkest < 1 and w.fell < 0.1 and #w.notes == 0, "in, the dark " .. w.darkest)
end)

T.test("the player's case: the slabs never come back. Others take their place, never 5 s of dark, the covering stays", function()
    for _, before in ipairs({ 0, 1, 4, 9, 30 }) do
        local w, rt = setup()
        run(w, rt, 6)
        lose(w, rt, function(ob) return ob.it.z > w.floor - 0.13 end)
        w.game = function(m, _, _, z) if m == SLAB and z < w.floor and z > w.floor - 0.13 then return "lost" end end
        run(w, rt, before)
        w.press = true
        run(w, rt, 10)
        T.truthy(rt.inside == "remote.1" and w.darkest < 1 and w.fell < 0.1, before .. " s before: " .. tostring(w.logs[#w.logs]))
        T.truthy(logged(w, "VCL|REMOTE|INSTEAD|remote.1|floor:prefab_am_wall_partition_02a=4"), "said")
        local tiles = 0
        for _, ob in ipairs(rt.shells["remote.1"].objs) do if ob.kind == "tile" then tiles = tiles + 1 end end
        T.truthy(tiles > 20, "the marble is still there")
        w.me.x = SPOT.x + 500 w.me.z = SPOT.z
        run(w, rt, 4)
        T.equal(count(w), 0)
    end
end)

T.test("a slab comes late, after its replacement was asked for: one of the two stays, nothing twice", function()
    for _, late in ipairs({ 2.7, 4.9, 5.1, 5.6, 9 }) do
        local w, rt = setup()
        run(w, rt, 6)
        lose(w, rt)
        w.game = function(m) if m == SLAB then return late end end
        run(w, rt, 25)
        local s = rt.shells["remote.1"]
        T.truthy(rt:_whole("remote.1") and count(w) == #s.objs, string.format("late by %.1f: %d there, %d held", late, count(w), #s.objs))
    end
end)

T.test("nothing at all can be the floor: never dark, he is told what, and after some tries to restart ; the log stays short", function()
    local w, rt = setup()
    run(w, rt, 6)
    lose(w, rt)
    w.game = function(m, _, _, z) if BOX[m] and z < w.floor + 0.05 and z > w.floor - 0.4 then return "lost" end end
    local lines = #w.logs
    for _ = 1, 8 do
        w.press = true
        run(w, rt, 26)
        T.truthy(rt.job == nil and rt.inside == nil and street(w) and w.moves == 0, "in the street, not moved")
    end
    T.equal(w.darkest, 0)
    T.equal(w.notes[1], "Unable to load the floor of this home. Please try again.")
    T.equal(w.notes[3], "The floor of this home still does not load. Restart the game.")
    T.truthy(#w.logs - lines < 90, "eight tries in " .. #w.logs - lines .. " lines")
    -- the game gets better
    w.game = nil
    run(w, rt, 12)
    w.press = true
    run(w, rt, 5)
    T.truthy(rt.inside == "remote.1" and rt.fails["remote.1"] == nil, "in at last")
end)

T.test("he is in, and the slab under him goes: held at once, and let go once it is back", function()
    for _, never in ipairs({ false, true }) do
        local w, rt = setup()
        run(w, rt, 6)
        w.press = true
        run(w, rt, 2)
        T.equal(rt.inside, "remote.1")
        if never then w.game = function(m) if m == SLAB then return "lost" end end end
        lose(w, rt)
        run(w, rt, 5)
        T.truthy(rt.inside == "remote.1" and not w.held and w.curtain == 0 and w.fell < 0.3, "still in, on his feet: fell " .. w.fell)
        T.truthy(logged(w, "VCL|REMOTE|CAUGHT|remote.1|held="), "said")
        T.truthy(w.moves <= 2 and math.abs(w.me.z - w.floor - 1) < 0.05, "at his height")
    end
end)

T.test("he is in, and no floor can be made any more: taken to the door, told, not held", function()
    local w, rt = setup()
    run(w, rt, 6)
    w.press = true
    run(w, rt, 2)
    w.game = function() return "lost" end
    lose(w, rt)
    run(w, rt, 6)
    T.truthy(rt.inside == nil and street(w) and w.fell < 0.3 and w.darkest < 5, "in the street, fell " .. w.fell)
    T.truthy(string.find(w.notes[1], "missing", 1, true), "told")
end)

T.test("a slab given up while he was at the other end of the room: tried again the moment he comes to it", function()
    local w, rt = setup()
    run(w, rt, 6)
    w.press = true
    run(w, rt, 2)
    local far, far_d
    for _, ob in ipairs(rt.shells["remote.1"].objs) do
        local d = (ob.it.x - w.me.x) ^ 2 + (ob.it.y - w.me.y) ^ 2
        if ob.kind == "floor" and (not far or d > far_d) then far, far_d = ob, d end
    end
    rt.fixes["remote.1"] = { n = 4, at = w.clock, last = w.clock }
    w.objects[far.e] = nil
    w.game = function() return "lost" end
    run(w, rt, 14)
    T.truthy(rt.inside == "remote.1" and #rt.shells["remote.1"].lost == 1 and not w.held, "given up, and he is free")
    w.game = nil
    w.me.x, w.me.y = far.it.x, far.it.y
    run(w, rt, 1.5)
    T.truthy(rt.inside == "remote.1" and not w.held and rt:_whole("remote.1") and w.fell < 0.3, "back under him")
end)

T.test("a seat holds him: his floor is mended without a second hold", function()
    local w, rt = setup()
    run(w, rt, 6)
    w.press = true
    run(w, rt, 2)
    rt.o.seated = function() return true end
    local touched = 0
    w.travel.hold = function() touched = touched + 1 end
    w.held = true
    lose(w, rt)
    run(w, rt, 3)
    T.truthy(rt:_whole("remote.1") and touched == 0 and rt.inside == "remote.1", "mended, not touched: " .. touched)
end)

T.test("the handle of a slab answers for something else: seen before he goes in", function()
    local w, rt = setup()
    run(w, rt, 6)
    for _, ob in ipairs(rt.shells["remote.1"].objs) do
        if ob.kind == "floor" then w.objects[ob.e] = { model = "game_car", x = 5, y = 5, z = 5, at = 0 } end
    end
    w.press = true
    run(w, rt, 4)
    T.truthy(rt.inside == "remote.1" and w.fell < 0.1, "in, on a floor")
    local cars = 0
    for _, ob in pairs(w.objects) do if ob.model == "game_car" then cars = cars + 1 end end
    T.equal(cars, 4)
end)

T.test("slabs that stand but hold nobody: back at the door, and the next try stands on others", function()
    local w, rt = setup()
    w.bare[SLAB] = true
    run(w, rt, 6)
    w.press = true
    run(w, rt, 4)
    T.truthy(rt.inside == nil and street(w) and w.darkest < 5, "back at the door, dark " .. w.darkest)
    T.equal(w.notes[1], "Unable to load the floor of this home. Please try again.")
    w.press = true
    run(w, rt, 5)
    T.truthy(rt.inside == "remote.1" and w.fell < 0.1, "in, on what replaces them")
end)

T.test("a save made inside, and its floor does not come: in the dark less than 5 s, then at the door", function()
    for _, how in ipairs({ "lost", 7 }) do
        local w, rt, h = setup()
        w.me.x, w.me.y, w.me.z = Shell.arrival(Remote.shell_frame(h))
        w.game = function(m) if BOX[m] then return how end end
        run(w, rt, 9)
        T.truthy(rt.inside == nil and street(w) and w.darkest < 4.8 and #w.notes == 1, how .. ": dark " .. w.darkest)
    end
end)

T.test("a slow computer: the floor is there and the rest keeps coming, he is not put out of his home", function()
    for _, d in ipairs({ 0.1, 0.2, 0.3 }) do
        local w, rt, h = setup({ delay = d })
        w.me.x, w.me.y, w.me.z = Shell.arrival(Remote.shell_frame(h))
        run(w, rt, 20)
        T.truthy(rt.inside == "remote.1" and #w.notes == 0 and w.fell < 0.1 and w.darkest < 11, d .. " s a piece: dark " .. w.darkest .. ", " .. tostring(w.notes[1]))
    end
    -- So slow that it would be endless: at the door all the same.
    local w, rt, h = setup({ delay = 0.45 })
    w.me.x, w.me.y, w.me.z = Shell.arrival(Remote.shell_frame(h))
    run(w, rt, 20)
    T.truthy(rt.inside == nil and street(w) and w.darkest < 11, "dark " .. w.darkest)
end)

T.test("VISE refuses for a moment, its list being full: no piece is given up for it", function()
    local w, rt = setup()
    w.game = function() if w.clock % 1 < 0.4 then return "refused" end end
    run(w, rt, 14)
    T.truthy(rt:_whole("remote.1") and not logged(w, "LACK"), "whole: " .. tostring(w.logs[#w.logs]))
end)

T.test("he walks away while it is prepared: the passage is over, nothing moves him", function()
    local w, rt = setup()
    w.game = function(m) if m == SLAB then return "lost" end return 0.5 end
    run(w, rt, 0.5)
    w.press = true
    run(w, rt, 1)
    T.equal(w.hint, "Preparing Belville House...")
    w.me.x = SPOT.x + 6
    run(w, rt, 0.2)
    T.truthy(rt.job == nil and w.hint == nil and w.moves == 0 and w.curtain == 0, "over")
end)

-- Anything, in any order: the game loses, delays, refuses and moves pieces, he goes in and out, away and back, the home
-- changes, the script stops. Whatever happens he is never left in the dark, held, or in the void, and nothing piles up.
T.test("many nights of trouble", function()
    local seed = 7
    local function rnd(n) seed = (seed * 16807) % 2147483647 return seed % n + 1 end
    for night = 1, 8 do
        local size = ({ { 10, 8 }, { 4, 3 }, { 7, 6 } })[night % 3 + 1]
        local w, rt, h, rows = setup({ plain = night % 2 == 0 }, size)
        w.stride = 24
        w.game = function()
            local k = rnd(40)
            return k == 1 and "lost" or k == 2 and "refused" or k == 3 and rnd(9) or k < 10 and 1 or nil
        end
        local held = 0
        local function watch()
            held = w.held and held + STEP or 0
            if held > 12 then T.truthy(false, "held for ever, night " .. night) end
            if w.darkest > 5.2 then T.truthy(false, "dark for " .. w.darkest .. ", night " .. night .. ": " .. w.logs[#w.logs]) end
            if w.fell > 3.5 then T.truthy(false, "fell " .. w.fell .. ", night " .. night .. ": " .. w.logs[#w.logs]) end
            if w.me.z < SPOT.z - 1 then w.fell = 0 end
        end
        for _ = 1, 14 do
            local what = rnd(9)
            if what <= 3 then w.press = true
            elseif what == 4 and not w.held and w.curtain == 0 and rt.inside then rt:leave()
            elseif what == 5 then
                local s = rt.shells["remote.1"]
                for _ = 1, rnd(8) do
                    local ob = s and s.objs[rnd(math.max(1, #s.objs))]
                    if ob then w.objects[ob.e] = nil end
                end
            elseif what == 6 and rt.shells["remote.1"] then lose(w, rt)
            elseif what == 7 and not rt.inside and not rt.job then w.me = { x = SPOT.x + 400, y = SPOT.y, z = SPOT.z, h = 0 }
            elseif what == 8 and not rt.inside and not rt.job then w.me = { x = SPOT.x, y = SPOT.y, z = SPOT.z, h = 0 }
            elseif what == 9 then h.w = size[1] + rnd(3) * 0.5
            end
            run(w, rt, 0.3 + rnd(40) / 10, watch)
        end
        -- the trouble is over
        w.game = nil
        run(w, rt, 36, watch)
        T.truthy(rt.job == nil and not w.held and w.curtain == 0, "at rest, night " .. night)
        if rt.inside == nil then
            w.me = { x = SPOT.x, y = SPOT.y, z = SPOT.z, h = 0 }
            run(w, rt, 12, watch)
            w.press = true
            run(w, rt, 8, watch)
        end
        T.truthy(rt.inside == "remote.1" and rt:_whole("remote.1"), "home at last, night " .. night .. ": " .. w.logs[#w.logs])
        rt:release()
        w.me = { x = SPOT.x + 400, y = SPOT.y, z = SPOT.z, h = 0 }
        run(w, rt, 12)
        T.truthy(count(w) == 0, "nothing left behind, night " .. night .. ": " .. count(w))
        T.truthy(#rows == 1)
    end
end)

local TURNS = 12
T.test("in and out again and again, from one district to another, while the game gives old handles to its own objects", function()
    local w, rt, _, rows = setup()
    w.stride = 30
    local list = { rows[1].home }
    for i, at in ipairs({ { 1800, -900 }, { 1812, -900 }, { -400, 2500 } }) do
        local h = Remote.create(list, { x = SPOT.x + at[1], y = SPOT.y + at[2], z = SPOT.z + 30 * i, heading = i }, { w = 3 + 2 * i, d = 4 + i, name = "Home " .. i, finish = FINISH })
        rows[#rows + 1] = { id = Remote.id(h), home = h, name = h.name, may = true, verb = "Enter" }
    end
    local events, cars, seed = {}, 0, 3
    rt.o.emit = function(_, p) events[#events + 1] = p.inside end
    local function rnd(n) seed = (seed * 16807) % 2147483647 return seed % n + 1 end
    for turn = 1, TURNS do
        local row = rows[rnd(#rows)]
        local h = row.home
        w.floor = Remote.floor(h)
        w.me = { x = h.x, y = h.y, z = h.z, h = h.heading }
        run(w, rt, 0.1 + rnd(30) / 10)
        -- a slab in five goes, and its handle answers for a car somewhere in town
        local s = rt.shells[row.id]
        for _, ob in ipairs(s and s.objs or {}) do
            if ob.kind == "floor" and rnd(5) == 1 then w.objects[ob.e] = { model = "game_car", x = 9, y = 9, z = 9, at = 0 } cars = cars + 1 end
        end
        w.press = true
        run(w, rt, 9)
        T.truthy(rt.inside == row.id and w.darkest < 5, "turn " .. turn .. ": in " .. row.id .. ": " .. w.logs[#w.logs])
        T.truthy(rt:_whole(row.id), "whole, turn " .. turn)
        rt:leave()
        run(w, rt, 3)
        T.truthy(rt.inside == nil and not w.held and w.curtain == 0 and math.abs(w.me.x - h.x) < 0.1, "out, turn " .. turn)
        local n = 0
        for _, ob in pairs(w.objects) do if ob.model ~= "game_car" then n = n + 1 end end
        T.truthy(n == #rt.shells[row.id].objs, string.format("one room at a time, turn %d: %d objects", turn, n))
    end
    local kept = 0
    for _, ob in pairs(w.objects) do if ob.model == "game_car" and ob.x == 9 then kept = kept + 1 end end
    T.truthy(cars > 2 and kept == cars, "none of the game's own objects was touched: " .. kept .. " of " .. cars)
    T.equal(#events, 2 * TURNS)
    T.equal(#w.notes, 0)
end)
