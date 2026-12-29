-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Inner doors that give way when he walks into them, to either side, and their lock.
local T = require("vise_test")
local G = require("vcl_geometry")
local A = require("vcl_architect")
local Claims = require("vcl_claims")
local Doors = require("vcl_inner_doors")
local Fake = require("vcl_fake_world")

local WIDE = "mint_door_36a_1m3_xx_b"
local ROOM = { w = 8, d = 8 }
-- One wall along x with a door in its middle: closed, its leaf goes from x = 99.35 to 100.65 on the line y = 103.
local function setup(swing, hinge, open)
    local s = { logs = {}, store = {}, kept = {}, boxes = {}, facing = 0, hand = { starts = 0, stops = 0, sounds = {} } }
    local frame = { x = 100, y = 100, z = 50, heading = 0, n = 1 }
    s.w = Fake.new()
    s.w.port.heading = function(h) return s.w.objects[h].h end
    s.w.player = { x = 100, y = 97, z = 50 }
    local function slot(k) return { load = function() return 0, s.store[k] end, save = function(_, t) s.store[k] = t return true end } end
    local function frames(id) return id == "flat" and frame or nil end
    s.a = A.new({ slots = { slot("A"), slot("B") }, frames = frames, owned = function() return true end, room = function() return ROOM end })
    s.a:tick(1)
    function s.start()
        s.d = Doors.new({ world = s.w.port, architect = s.a, frames = frames, room = function() return ROOM end, ids = function() return { "flat" } end,
            zones = function() return { { x = 100, y = 100, hx = 6, hy = 9, zmin = 48, zmax = 53 } } end, owned = function() return true end,
            claims = Claims.new(), furniture = function() return s.boxes end, editing = function() return s.editing end, facing = function() return s.facing end,
            locks = { load = function() return s.kept.flat end, save = function(_, t) if s.full then return false, "too_large" end s.kept.flat = t return true end },
            pressed = function() local p = s.press s.press = false return p end, next = function() local p = s.turn s.turn = false return p end,
            busy = function() return s.busy end, hint = function(t, _, _, _, m) s.hint, s.more = t, m end, log = function(t) s.logs[#s.logs + 1] = t end })
        s.d.hand = { moving = function() return s.moves end, ready = function() return true end, start = function() s.hand.starts = s.hand.starts + 1 return true end,
            stop = function() s.hand.stops = s.hand.stops + 1 return true end, sound = function(n) s.hand.sounds[#s.hand.sounds + 1] = n end }
    end
    s.start()
    local ticks = 0
    function s.tick(dt)
        ticks = ticks + 1
        if ticks % 60 == 0 then T.wait(0) end
        s.w.advance(dt or 0.02) s.d:tick(dt or 0.02)
    end
    function s.run(seconds) for _ = 1, math.floor(seconds / 0.02 + 0.5) do s.tick() end end
    function s.go(x, y) s.w.player = { x = x, y = y, z = 50 } end
    function s.door() return s.d.homes.flat.doors[1] end
    function s.leaf() for _, o in pairs(s.w.objects) do if o.model == WIDE then return o end end end
    function s.gap(x, y)
        local o = s.leaf()
        local c, k = math.cos(o.h), math.sin(o.h)
        local u = math.max(0, math.min(1.3, (x - o.x) * c + (y - o.y) * k))
        return math.sqrt((x - o.x - c * u) ^ 2 + (y - o.y - k * u) ^ 2)
    end
    -- He walks straight on, and is held by a leaf that is solid, as in the game. Returns the least room he had while it was solid,
    -- and the most the leaf turned.
    function s.walk(tx, ty, speed)
        s.facing = math.atan2(s.w.player.x - tx, ty - s.w.player.y)
        s.moves = true
        local least, most = 9, 0
        for _ = 1, 400 do
            local p = s.w.player
            local dx, dy = tx - p.x, ty - p.y
            local d = math.sqrt(dx * dx + dy * dy)
            if d < 0.02 then break end
            local k = math.min(d, speed * 0.02) / d
            local x, y = p.x + dx * k, p.y + dy * k
            if s.leaf().solid and s.gap(x, y) < 0.3 and s.gap(x, y) < s.gap(p.x, p.y) then x, y = p.x, p.y end
            s.go(x, y)
            s.tick()
            if s.leaf().solid then least = math.min(least, s.gap(x, y)) end
            most = math.max(most, math.abs(s.door().a))
        end
        s.moves = false
        return least, most
    end
    function s.logged(text) for _, l in ipairs(s.logs) do if l:find(text, 1, true) then return true end end return false end
    T.truthy(s.a:set_walls("flat", { { x1 = -4, y1 = 3, x2 = 4, y2 = 3, z = -1, style = "h", openings = { { at = 3.4, width = 1.2, door = { model = "wide", hinge = hinge or "left", swing = swing or "both", open = open or false } } } } }))
    s.run(1)
    return s
end

T.test("walked into, it opens before him to the side he goes to, whatever it was drawn to do, and comes back by itself", function()
    for _, swing in ipairs({ "in", "out", "both" }) do
        for _, hinge in ipairs({ "left", "right" }) do
            for _, speed in ipairs({ 1.4, 5 }) do
                local s = setup(swing, hinge)
                for _, y in ipairs({ 106, 100 }) do
                    T.wait(0)
                    local name = string.format("%s %s %.1f to %d", swing, hinge, speed, y)
                    T.equal(s.leaf().solid, true, name)
                    s.walk(100, y, speed)
                    T.near(s.w.player.y, y, 0.03, name)
                    -- the free edge went the way he goes
                    local o = s.leaf()
                    T.truthy((o.y + math.sin(o.h) * 1.3 - 103) * (y - 103) > 0.3, name .. ": the wrong side")
                    s.run(4)
                    T.equal(s.door().a, 0, name .. ": still open")
                    T.equal(s.leaf().solid, true, name)
                end
                T.equal(s.d.faults, 0, table.concat(s.logs, "\n"))
                T.truthy(s.logged("DOORS|PUSH|"))
            end
        end
    end
end)

T.test("it has turned out of his way before he is there", function()
    for _, speed in ipairs({ 1.4, 2.5, 5 }) do
        local s = setup("both")
        s.facing, s.moves = 0, true
        local deepest = 9
        for i = 1, math.floor(5 / speed / 0.02) do
            s.go(100, 97.5 + i * 0.02 * speed) s.tick()
            deepest = math.min(deepest, s.gap(100, s.w.player.y))
        end
        T.truthy(deepest > 0.1, speed .. " m/s: " .. deepest)
    end
end)

T.test("his legs are never stopped: no gesture is played, only the sound of the handle", function()
    local s = setup("both")
    s.walk(100, 106, 1.4)
    s.run(1)
    T.equal(s.hand.starts, 0) T.equal(s.hand.stops, 0)
    T.equal(s.hand.sounds[1], "handle")
end)

T.test("along the wall, slowly, past it, or thrown there: nothing opens", function()
    local s = setup("both")
    s.go(97, 102.5) s.tick()
    s.walk(103, 102.5, 1.4)              -- along it
    T.equal(s.door().a, 0)
    s.go(97.5, 101) s.tick()
    s.walk(97.5, 102.6, 1.4)             -- against the wall beside it
    T.equal(s.door().a, 0)
    s.go(100, 101) s.tick() s.go(100, 102.4) s.tick() s.run(0.2)
    T.equal(s.door().a, 0)
end)

T.test("he stands against it: a key that sends him into it opens it, another way does not", function()
    local s = setup("both")
    s.go(100, 102.6) s.run(1)
    T.equal(s.door().a, 0)
    s.facing, s.moves = math.pi, true s.run(0.5)
    T.equal(s.door().a, 0)
    s.facing = 0 s.run(0.1)
    T.truthy(s.door().a ~= 0)
end)

T.test("back through it while it closes: it goes over to the other side", function()
    local s = setup("both")
    s.walk(100, 104.6, 1.4)
    for _ = 1, 400 do s.tick() if s.door().move and s.door().move.to == 0 and math.abs(s.door().a) < 0.6 then break end end
    T.truthy(s.door().a ~= 0)
    s.walk(100, 100, 1.6)
    T.near(s.w.player.y, 100, 0.03)
    s.run(4)
    T.equal(s.door().a, 0)
end)

T.test("no room behind it: it does not give way there, and E still opens it to its own side", function()
    local s = setup("in")
    s.boxes = { { x = 100, y = 102.3, hx = 0.7, hy = 0.3, heading = 0, zmin = 49, zmax = 50 } }
    s.go(100, 106) s.run(1)
    s.walk(100, 103.45, 1.4)
    T.equal(s.door().a, 0)
    s.press = true s.run(2)
    T.truthy(s.door().a ~= 0)
end)

T.test("opened with E it stays open ; pushed open, E closes it at once", function()
    local s = setup("both")
    s.go(100, 102) s.run(0.5)
    s.press = true s.run(6)
    T.truthy(s.door().a ~= 0)
    local t = setup("both")
    t.walk(100, 104.2, 2)
    t.go(101.2, 103.9) t.facing = math.pi * 0.7 t.run(0.1)          -- beside its arc, turned to it
    T.equal(t.hint, "E   Close the door")
    t.press = true t.run(1.2)
    T.equal(t.door().a, 0)
end)

T.test("in a menu or while he furnishes, nothing is pushed", function()
    for _, k in ipairs({ "busy", "editing" }) do
        local s = setup("both")
        s[k] = true
        s.go(100, 102) s.tick()
        s.walk(100, 102.7, 1.4)
        T.equal(s.door().a, 0, k)
    end
end)

T.test("the lock: G closes it to his walk and to E, from both sides, and G opens it again", function()
    local s = setup("both")
    s.go(100, 102) s.run(0.5)
    T.equal(s.hint, "E   Open the door") T.equal(s.more, "G   Lock the door")
    s.turn = true s.run(0.1)
    T.equal(s.door().locked, true) T.equal(s.hint, "G   Unlock the door") T.equal(s.more, nil)
    T.equal(#s.kept.flat, 4)
    s.press = true s.run(0.1)
    T.equal(s.hint, "The door is locked")
    s.run(2.2)
    T.equal(s.door().a, 0)
    s.walk(100, 104, 1.4)
    T.truthy(s.w.player.y < 102.8) T.equal(s.door().a, 0)
    -- from the other side he is not shut in
    s.go(100, 104) s.run(0.3)
    s.walk(100, 102, 1.4)
    T.truthy(s.w.player.y > 103.2)
    s.run(0.5)
    T.equal(s.hint, "G   Unlock the door")
    s.turn = true s.run(0.1)
    T.equal(s.door().locked, false) T.equal(s.kept.flat, nil)
    s.go(100, 104.5) s.run(0.1)
    s.walk(100, 100, 1.4)
    T.near(s.w.player.y, 100, 0.03)
end)

T.test("an open door has no lock ; one drawn open and locked starts closed", function()
    local s = setup("both")
    s.go(100, 102) s.run(0.5)
    s.press = true s.run(2)
    T.equal(s.more, nil)
    s.turn = true s.run(0.2)
    T.truthy(not s.door().locked)
    local t = setup("both", "left", true)
    T.truthy(t.door().a ~= 0)
    t.kept.flat = t.door().code
    t.start() t.run(1)
    T.equal(t.door().locked, true) T.equal(t.door().a, 0)
end)

T.test("the lock is kept: after a restart, with another leaf in the opening, and it follows the save that is loaded", function()
    local s = setup("both")
    s.go(100, 102) s.run(0.5)
    s.turn = true s.run(0.1)
    s.start() s.go(100, 97) s.run(1)
    T.equal(s.door().locked, true)
    T.truthy(s.a:set_walls("flat", { { x1 = -4, y1 = 3, x2 = 4, y2 = 3, z = -1, style = "h", openings = { { at = 3.4, width = 1.2, door = { model = "wide", hinge = "right", swing = "in", open = false } } } } }))
    s.run(1)
    T.equal(s.door().locked, true)
    s.kept.flat = nil s.run(0.5)
    T.equal(s.door().locked, false)
    s.kept.flat = "junk!!" s.run(0.5)
    T.equal(s.door().locked, false)
end)

T.test("a lock that cannot be written is not turned, and he is told", function()
    local s = setup("both")
    s.full = true
    s.go(100, 102) s.run(0.5)
    s.turn = true s.run(0.1)
    T.truthy(not s.door().locked) T.equal(s.hint, "The lock could not be saved")
    T.truthy(s.logged("LOCK|not kept"))
end)

T.test("two openings of a home never have the same letters, nor -0 others than 0", function()
    local seen, n = {}, 0
    for x = -40, 40 do for y = -10, 10 do
        local c = Doors.code(x / 4, y / 2, 0)
        T.equal(#c, 4)
        if seen[c] then n = n + 1 end
        seen[c] = true
    end T.wait(0) end
    T.equal(n, 0)
    T.equal(Doors.code(-0.001, 0, 0), Doors.code(0, 0, 0))
end)
