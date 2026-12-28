-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Inner doors: the leaf in its opening, the movement, the player and the furniture in its arc, and every way it can fail.
local T = require("vise_test")
local G = require("vcl_geometry")
local A = require("vcl_architect")
local Claims = require("vcl_claims")
local Finish = require("vcl_finishes")
local Runtime = require("vcl_furniture_runtime")
local Doors = require("vcl_inner_doors")
local Fake = require("vcl_fake_world")

local OAK, WIDE = "mint_door_37a_1m1_xx_b", "mint_door_36a_1m3_xx_b"
local function wall(x1, y1, x2, y2, style, openings)
    return { x1 = x1, y1 = y1, x2 = x2, y2 = y2, z = -1, style = style or "h", openings = openings or {} }
end
local ROOM = { w = 8, d = 8 }        -- painted walls are whole only when they end in the outer walls of a room
local function door(model, hinge, swing, open) return { model = model, hinge = hinge, swing = swing, open = open } end

-- A home whose frame stands at (100, 100, 50), its floor at 49. One wall along x with a door in its middle, unless
-- other walls are given: the closed leaf then goes from x = 99.35 to 100.65 on the line y = 103.
local function setup(opts)
    opts = opts or {}
    local s = { logs = {}, store = {}, boxes = {}, hints = {}, press = false, busy = false, claims = Claims.new() }
    s.frame = { x = 100, y = 100, z = 50, heading = opts.heading or 0, n = 1 }
    s.w = Fake.new()
    s.w.port.heading = function(h) return s.w.objects[h].h end
    s.w.player = { x = 100, y = 95, z = 50 }
    local function slot(k) return { load = function() return 0, s.store[k] end, save = function(_, t) s.store[k] = t return true end } end
    local function frames(id) return id == "flat" and s.frame or nil end
    local function room() return opts.room or ROOM end
    s.a = A.new({ slots = { slot("A"), slot("B") }, frames = frames, owned = function() return true end, room = room })
    s.a:tick(1)
    function s.start()
        s.d = Doors.new({ world = s.w.port, architect = s.a, frames = frames, room = room, ids = function() return { "flat" } end,
            zones = function() return { { x = 100, y = 100, hx = 6, hy = 9, zmin = 48, zmax = 53 } } end, owned = function() return true end,
            reach = opts.reach, people = function() return s.people end, editing = function() return s.editing end, tell = function(t) s.told = t end, claims = s.claims, furniture = function() if s.boxes == "error" then error("no catalog") end return s.boxes end,
            pressed = function() local p = s.press s.press = false return p end, busy = function() return s.busy end,
            hint = function(t) s.hint = t end, log = function(t) s.logs[#s.logs + 1] = t end })
    end
    s.start()
    function s.run(seconds, each)
        for i = 1, math.floor(seconds / 0.05 + 0.5) do
            if i % 40 == 0 then T.wait(1) end
            s.w.advance(0.05)
            s.d:tick(0.05)
            if each then each() end
        end
    end
    function s.go(x, y, z) s.w.player = { x = x, y = y, z = z or 50 } end
    function s.leaf(model)
        for h, o in pairs(s.w.objects) do if o.model == (model or s.model) then return o, h end end
        return nil
    end
    function s.key() s.press = true s.run(0.05) end
    function s.logged(text)
        for _, l in ipairs(s.logs) do if l:find(text, 1, true) then return true end end
        return false
    end
    s.model = opts.model or WIDE
    local walls = opts.walls or { wall(-4, 3, 4, 3, "h", { { at = 3.4, width = 1.2, door = opts.door or door("wide", "left", "in") } }) }
    T.truthy(s.a:set_walls("flat", walls))
    return s
end

-- Never solid while it turns, never solid with the player in it, never closer to him than his body unless it goes away.
local function watch(s)
    local before = nil
    return function()
        local o = s.leaf()
        if not o then before = nil return end
        local moved = before ~= nil and math.abs(G.delta(o.h, before)) > 1e-6
        if moved then T.equal(o.solid, false) end
        before = o.h
    end
end

T.test("models: every number of the save has its leaf, and every leaf fits some opening", function()
    T.wait(1)
    T.equal(#Doors.MODELS, #A.DOOR_MODELS)
    for i, id in ipairs(A.DOOR_MODELS) do
        T.equal(Doors.MODELS[i].id, id)
        T.truthy(#Doors.MODELS[i].model > 5 and Doors.MODELS[i].w > 0.8 and Doors.MODELS[i].h >= 2.2)
    end
    T.equal(Doors.model("nothing"), nil)
end)

T.test("the hole is the one really built: the doorway of a painted wall, the frame of the others, the bare opening", function()
    T.wait(1)
    local function w(style, width) return wall(-4, 3, 4, 3, style, { { at = 4 - width / 2, width = width } }) end
    local painted = Doors.hole(w("h", 0.9), 1, ROOM)
    T.near(painted.width, 1.337, 1e-6) T.near(painted.height, 2.23, 1e-6) T.near(painted.c, 4, 1e-6) T.equal(painted.framed, false)
    T.near(Doors.hole(w("h", 0.9), 1).width, 0.9, 1e-6)      -- no room: this wall is made of slats, with a bare opening
    local stone = Doors.hole(w("i", 1.2), 1)
    T.near(stone.width, 1.1, 1e-6) T.near(stone.n, 0.083, 1e-6) T.equal(stone.framed, true)
    local broad = Doors.hole(w("i", 1.7), 1)
    T.near(broad.c, 4.261, 1e-6) T.near(broad.width, 1.1, 1e-6)
    local bare = Doors.hole(w("b", 0.9), 1)
    T.near(bare.width, 0.9, 1e-6) T.equal(bare.height, nil) T.equal(bare.framed, false)
    T.equal(Doors.hole(w("b", 0.9), 2), nil)
    -- what suits them best comes first, what is too large is not offered
    T.equal(Doors.choices(w("h", 0.9), 1, ROOM)[1].id, "wide")
    T.equal(Doors.choices(w("i", 1.2), 1)[1].id, "dark_tall")
    for _, c in ipairs(Doors.choices(w("h", 0.9), 1, ROOM)) do T.truthy(c.id ~= "dark_tall") end
    local narrow = Doors.choices(w("b", 0.9), 1)
    T.equal(#narrow, 3) T.equal(narrow[1].id, "slim") T.equal(narrow[2].id, "dark_narrow") T.equal(narrow[3].id, "slide")
    T.equal(Doors.choices(w("j", 0.92), 1)[1].id, "dark_narrow")      -- up to the ceiling of a finished room: nothing to close above it
    T.equal(Doors.choices(w("i", 1), 1)[1].id, "dark_medium")
    local small = Doors.choices(w("b", 0.6), 1)
    T.equal(#small, 1) T.equal(small[1].slides, true)                  -- no leaf turns in it
    T.equal(Doors.choices(w("b", 2.2), 1)[#Doors.choices(w("b", 2.2), 1)].slides, nil)      -- too wide for one that slides
    -- the frame of our own only where the wall has none
    T.equal(Doors.fit(Doors.model("oak"), painted).frame, "mint_doorframe_1m1_02a")
    T.equal(Doors.fit(Doors.model("oak"), stone).frame, "mint_doorframe_1m1_02a")      -- instead of the dark one, made for a leaf of 2.94 m
    T.equal(Doors.fit(Doors.model("dark_tall"), stone).frame, nil)
    T.equal(Doors.fit(Doors.model("wide"), painted).frame, nil)
end)

T.test("the closed leaf fills its opening exactly, whatever the hinge, the wall's direction and the home's heading", function()
    T.wait(1)
    for _, heading in ipairs({ 0, 0.7, 3.9 }) do
        for _, hinge in ipairs({ "left", "right" }) do
            for _, ends in ipairs({ { -4, 3, 4, 3 }, { 4, 3, -4, 3 }, { 1, 0, 1, 8 } }) do
                T.wait(1)
                local w = wall(ends[1], ends[2], ends[3], ends[4], "h", { { at = 3.4, width = 1.2, door = door("wide", hinge, "in") } })
                local s = setup({ heading = heading, walls = { w } })
                s.go(100, 80)
                s.run(1)
                local o = s.leaf()
                T.truthy(o ~= nil)
                local lx, ly, lz, lh = G.to_local(s.frame, o.x, o.y, o.z, o.h)
                local ux, uy = (ends[3] - ends[1]) / 8, (ends[4] - ends[2]) / 8
                -- both ends of the leaf, measured along the wall and beside it
                local a = (lx - ends[1]) * ux + (ly - ends[2]) * uy
                local b = a + 1.3 * (math.cos(lh) * ux + math.sin(lh) * uy)
                T.near(math.min(a, b), 3.35, 1e-4) T.near(math.max(a, b), 4.65, 1e-4)
                T.near(a, hinge == "left" and 3.35 or 4.65, 1e-4)
                T.near(-(lx - ends[1]) * uy + (ly - ends[2]) * ux, 0, 1e-4)
                T.near(lz, -1 + Doors.LIFT, 1e-4)
                T.equal(o.frozen, true)
            end
        end
    end
end)

T.test("in, out: the free edge goes to the side the door says, for both hinges", function()
    T.wait(1)
    for _, hinge in ipairs({ "left", "right" }) do
        for _, swing in ipairs({ "in", "out" }) do
            T.wait(1)
            local s = setup({ door = door("wide", hinge, swing) })
            s.run(1)
            s.go(100, swing == "in" and 102.4 or 103.6)
            s.run(0.1)
            s.key()
            s.run(1)
            local o = s.leaf()
            T.near(o.y + 1.3 * math.sin(o.h), swing == "in" and 104.3 or 101.7, 1e-3)
            T.near(o.x, hinge == "left" and 99.35 or 100.65, 1e-3)
        end
    end
end)

T.test("open, walk through, close: about 0.8 s, eased, without collision while it turns, solid again after", function()
    T.wait(1)
    local s = setup()
    s.run(1)
    local o = s.leaf()
    T.equal(o.solid, true)
    T.equal(s.hint, nil)                                  -- too far to use it
    s.go(100, 102.65)                                     -- against the door, as a player stands to open it
    s.run(0.05)
    T.equal(s.hint, "E   Open the door")
    s.press = true
    local steps, last, first = 0, o.h, nil
    local check = watch(s)
    s.run(0.85, function()                                -- the tick of the key, then 0.8 s
        check()
        local d = math.abs(G.delta(o.h, last))
        if d > 1e-6 then steps = steps + 1 first = first or d end
        last = o.h
    end)
    T.truthy(steps >= 15 and steps <= 17)
    T.truthy(first < math.rad(4))                         -- it starts slowly
    T.near(G.delta(o.h, 0), math.pi / 2, 1e-6)
    s.run(0.1)
    T.equal(o.solid, true)
    T.equal(s.hint, "E   Close the door")
    s.go(100, 103) s.run(0.1) s.go(100, 104.2) s.run(0.1) s.go(100, 104.9)      -- through, and past the end of the leaf
    s.run(0.1)
    s.key()
    s.run(1, watch(s))
    T.near(G.delta(o.h, 0), 0, 1e-6)
    T.equal(o.solid, true)
    T.equal(s.w.requests, 4)                              -- one leaf all along, and what closes the wall round it
    T.equal(s.d:status("flat").live, 1) T.equal(s.d:status("flat").open, 0)
    s.go(100, 95) s.run(0.1)
    T.equal(s.hint, nil)
end)

T.test("a door that opens both ways opens away from the player", function()
    T.wait(1)
    for _, side in ipairs({ -1, 1 }) do
        T.wait(1)
        local s = setup({ door = door("wide", "left", "both") })
        s.run(1)
        s.go(100.3, 103 + side * 0.7)
        s.run(0.1)
        s.key()
        s.run(1)
        local o = s.leaf()
        T.near(o.y + 1.3 * math.sin(o.h), 103 - side * 1.3, 1e-3)
        T.equal(o.solid, true)
    end
end)

T.test("a leaf that opens towards the player waits for him, without collision, and goes on when he steps back", function()
    T.wait(1)
    local s = setup()
    s.run(1)
    s.go(100.2, 103.8)
    s.run(0.1)
    s.key()
    s.run(2)
    local o = s.leaf()
    local a = G.delta(o.h, 0)
    T.truthy(a > 0.02 and a < math.pi / 2 - 0.1)
    T.equal(o.solid, false)                               -- stopped half way: he can walk through it, he is never held
    T.equal(s.hint, "Step back from the door")
    local h = o.h                                         -- never against him
    local dx, dy = math.cos(h), math.sin(h)
    local t = math.max(0, math.min(1.3, 0.85 * dx + 0.8 * dy))
    T.truthy(math.sqrt((0.85 - dx * t) ^ 2 + (0.8 - dy * t) ^ 2) >= Doors.BODY - 1e-6)
    s.go(100.2, 105.2)
    s.run(1)
    T.near(G.delta(o.h, 0), math.pi / 2, 1e-6) T.equal(o.solid, true)
end)

T.test("closing with the player in the arc: it waits, closes once he is out, gives way when he walks back in, never solid on him", function()
    T.wait(1)
    local s = setup({ door = door("wide", "left", "in", true) })
    s.run(1)
    local o = s.leaf()
    T.near(G.delta(o.h, 0), math.pi / 2, 1e-6)            -- it stands open from the start
    s.go(100.1, 103)                                      -- in the doorway
    s.run(0.1)
    s.key()
    T.equal(s.hint, "Step aside and the door will close")
    s.run(1)
    T.near(G.delta(o.h, 0), math.pi / 2, 1e-6)
    s.go(100, 102.2)                                      -- clear of it: it starts by itself, and he walks back in
    s.run(0.6)
    T.truthy(G.delta(o.h, 0) < math.pi / 2 - 0.1)
    s.go(100, 103.1)
    local check = watch(s)
    s.run(2, check)
    T.near(G.delta(o.h, 0), math.pi / 2, 1e-6)            -- open again, and still asked to close
    s.go(100, 102.2) s.run(1.3)
    T.near(G.delta(o.h, 0), 0, 1e-6) T.equal(o.solid, true) T.equal(s.hint, "E   Open the door")
    s.key() s.run(1)
    T.near(G.delta(o.h, 0), math.pi / 2, 1e-6)
    -- he stands in the open leaf (put there by something else): it gives way until he is out of it
    s.d.homes.flat.doors[1].solid = nil
    s.go(99.4, 103.8)
    s.run(0.1)
    T.equal(o.solid, false)
    s.go(100, 101.5)
    s.run(0.1)
    T.equal(o.solid, true)
end)

T.test("asked to close while he is in the arc: E takes it back, and it is given up when he waits too long, walks away or furnishes", function()
    T.wait(1)
    local function asked()
        local s = setup({ door = door("wide", "left", "in", true) })
        s.run(1) s.go(100.1, 103) s.run(0.1) s.key()
        T.equal(s.hint, "Step aside and the door will close")
        return s, s.d.homes.flat.doors[1]
    end
    local function stays(s, r, why)
        T.equal(r.wish, nil, why) T.truthy(s.logged("CLOSE|dropped|flat|" .. why), why)
        s.go(100, 102.2) s.run(1.5)
        T.near(G.delta(s.leaf().h, 0), math.pi / 2, 1e-6, why)
    end
    local s, r = asked()
    s.run(Doors.SAY_FOR + 0.1)
    T.equal(s.hint, "E   Leave the door open")
    s.key()
    T.equal(s.hint, "E   Close the door")
    stays(s, r, "key")
    T.wait(1)
    s, r = asked()
    s.run(Doors.WISH)
    T.equal(s.hint, "The door stays open")
    stays(s, r, "late")
    T.wait(1)
    s, r = asked()                                        -- (in one step: he never leaves the arc on foot)
    s.go(100, 103 + Doors.GONE + 0.1) s.run(0.05)
    stays(s, r, "gone")
    T.wait(1)
    s, r = asked()
    s.editing = true s.run(0.1) s.editing = false
    stays(s, r, "furnishing")
    T.wait(1)
    s, r = asked()                                        -- he leaves the home: nothing is left of it
    s.go(400, 400) s.run(1)
    T.equal(r.wish, nil)
    -- a chair put there meanwhile
    T.wait(1)
    s, r = asked()
    s.boxes = { { x = 100.2, y = 103.8, hx = 0.25, hy = 0.25, heading = 0, zmin = 49, zmax = 50 } }
    s.run(1) s.go(100, 102.2) s.run(0.5)
    T.equal(s.hint, "Something is in the way of the door")
    stays(s, r, "blocked")
end)

T.test("E pressed again and again never starts two movements: the leaf goes one way at a time, without a jump", function()
    T.wait(1)
    for _, y in ipairs({ 102.2, 103, 104.6 }) do
        T.wait(1)
        local s = setup()
        s.run(1) s.go(100, y) s.run(0.1)
        local last, n = s.leaf() and G.delta(s.leaf().h, 0), 0
        s.run(6, function()
            n = n + 1
            if n % 7 == 0 then s.press = true end
            local now = s.leaf() and G.delta(s.leaf().h, 0)
            if now and last then T.truthy(math.abs(now - last) < math.rad(12), "no jump") end
            last = now
        end)
        s.go(100, 101) s.run(3)
        local r = s.d.homes.flat.doors[1]
        T.equal(r.move, nil) T.equal(r.wish, nil) T.equal(s.leaf().solid, true)
        T.truthy(r.a == 0 or math.abs(r.a - math.pi / 2) < 1e-6)
    end
end)

T.test("a neighbour that touches the closed leaf lets it open and close: a wall, a piece that was there ; not a chair put there since", function()
    T.wait(1)
    local function box(x, y, hx, hy) return { x = x, y = y, hx = hx, hy = hy, heading = 0, zmin = 49, zmax = 50 } end
    -- a partition that ends against the free edge of the leaf, as in the Starter Home
    local d = { at = 3.4, width = 1.2, door = door("wide", "left", "in") }
    local s = setup({ walls = { wall(-4, 3, 4, 3, "h", { d }), wall(0.65, 0, 0.65, 3, "h") } })
    local function both(name)
        s.run(1)
        local r = s.d.homes.flat.doors[1]
        T.truthy(s.leaf() ~= nil, name)
        s.go(100, 102.4) s.run(0.1) s.key() s.run(1)
        T.near(math.abs(r.a), math.pi / 2, 1e-6, name)
        s.key() T.truthy(s.hint ~= "Something is in the way of the door", name) s.run(1)
        T.equal(r.a, 0, name) T.equal(s.leaf().solid, true, name)
        return r
    end
    local r = both("wall")
    local touched = false
    for _, b in ipairs(r.boxes) do touched = touched or b.rest == true end
    T.truthy(touched, "the wall does touch the leaf")
    T.wait(1)
    s = setup()
    s.boxes = { box(100.6, 102.85, 0.1, 0.16) }           -- a stool against the closed leaf, on the side it does not go to
    both("stool")
    T.wait(1)
    s = setup({ door = door("wide", "left", "in", true) })
    s.run(1)
    s.boxes = { box(100.3, 102.85, 0.1, 0.16) } s.run(1.2)
    s.go(100, 102.2) s.run(0.1) s.key()
    T.equal(s.hint, "Something is in the way of the door")
end)

T.test("somebody else of the home counts: the leaf waits, never solid on them, and does not shut him in for ever", function()
    T.wait(1)
    local s = setup({ door = door("wide", "left", "in", true) })
    s.run(1)
    s.people = { { x = 100.2, y = 103.6, z = 50 } }
    s.go(100, 102.2) s.run(0.1) s.key()
    T.equal(s.hint, "Somebody is in the way of the door")
    s.run(2)
    T.near(G.delta(s.leaf().h, 0), math.pi / 2, 1e-6)
    s.people = { { x = 100.2, y = 106, z = 50 } }
    s.run(1.3)
    T.near(G.delta(s.leaf().h, 0), 0, 1e-6)
    -- a tenant who stands where it opens: it waits, then goes by, without collision ; solid again once they are out of it
    s.people = { { x = 99.6, y = 103.9, z = 50 } }
    s.key() s.run(1.5)
    T.equal(s.hint, "Somebody is in the way of the door")
    T.truthy(G.delta(s.leaf().h, 0) < 1.2) T.equal(s.leaf().solid, false)
    s.run(Doors.PATIENCE + 1)
    T.near(G.delta(s.leaf().h, 0), math.pi / 2, 1e-6) T.equal(s.leaf().solid, false)
    s.people = "broken" s.run(0.2)
    T.equal(s.leaf().solid, true) T.equal(s.d.faults, 0)
end)

T.test("the line at an open door: from both sides, farther than at a closed one, never through a wall ; it leaves the key to others there", function()
    T.wait(1)
    local s = setup({ walls = { wall(-4, 3, 4, 3, "h", { { at = 3.4, width = 1.2, door = door("wide", "left", "in", true) } }), wall(-1.3, 3, -1.3, 8, "h") } })
    s.run(1)
    for _, at in ipairs({ { 100, 101 }, { 100, 104.8 }, { 100.3, 105 }, { 99.7, 101.1 } }) do
        s.go(at[1], at[2]) s.run(0.1)
        T.equal(s.hint, "E   Close the door", at[1] .. " " .. at[2])
    end
    s.go(98.3, 103.6) s.run(0.1)                          -- 1.05 m from its hinge, in the room beside
    T.equal(s.hint, nil)
    s.d.other = function() return 1.6 end
    s.go(100, 101) s.run(0.3) T.equal(s.hint, nil)
    s.go(100, 102.2) s.run(0.3) T.equal(s.hint, "E   Close the door")
    s.d.other = nil
    s.go(100, 102.2) s.run(0.1) s.key() s.run(1.5)
    s.go(100, 101) s.run(0.1) T.equal(s.hint, nil)        -- closed: as before
end)

T.test("a door is there when he comes in beside it, but never on him ; one his furniture takes away is said once", function()
    T.wait(1)
    local s = setup()
    s.go(100, 102)                                        -- 1.2 m from its hinge, 1 m from the leaf
    s.run(1)
    T.truthy(s.leaf() ~= nil) T.equal(s.leaf().solid, true)
    s.boxes = { { x = 100.2, y = 103.6, hx = 0.25, hy = 0.25, heading = 0, zmin = 49, zmax = 50 } }
    s.editing = true s.run(1.2)
    T.equal(s.leaf(), nil) T.equal(s.told, nil)
    s.editing = false s.run(0.2)
    T.equal(s.told, "A door was taken out: it has no room to open") T.truthy(s.logged("LEFT_OUT|flat|wide|opens "))
    s.told = nil s.run(3) T.equal(s.told, nil)
end)

T.test("furniture: the arc is limited, the door refuses to close on it, and one that cannot open is not there at all", function()
    T.wait(1)
    local function box(x, y, hx, hy, z) return { x = x, y = y, hx = hx, hy = hy, heading = 0, zmin = z or 49, zmax = (z or 49) + 1 } end
    -- a cupboard beside the hinge, inside the room: the leaf stops against it
    local s = setup()
    s.boxes = { box(99.0, 104.1, 0.5, 0.3) }
    s.run(1.2)
    s.go(100, 102.6) s.run(0.1) s.key() s.run(1)
    local o = s.leaf()
    local a = G.delta(o.h, 0)
    T.truthy(a >= Doors.LEAST and a < math.pi / 2 - 0.02)
    T.equal(o.solid, true)
    -- a chair is put in the arc of the open door: it stays open, and says why
    s.boxes = { box(100.2, 103.6, 0.25, 0.25) }
    s.go(100, 102.2)
    s.run(1.2)
    T.truthy(s.leaf() ~= nil)
    s.key()
    T.equal(s.hint, "Something is in the way of the door")
    s.run(1)
    T.near(G.delta(o.h, 0), a, 1e-6)
    -- the chair goes: it closes ; the chair comes back while it is closed: no leaf, the way is free
    s.boxes = {}
    s.run(2.2) s.key() s.run(1)
    T.near(G.delta(o.h, 0), 0, 1e-6)
    s.boxes = { box(100.2, 103.6, 0.25, 0.25) }
    s.run(1.2)
    T.equal(s.leaf(), nil)
    T.equal(s.d:status("flat").blocked, 1)
    -- it comes back only once he is away from it
    s.boxes = {}
    s.run(1.5)
    T.equal(s.leaf(), nil)
    s.go(100, 95)
    s.run(1)
    T.truthy(s.leaf() ~= nil)
    -- a rug and a ceiling lamp are not in the way
    T.wait(1)
    s = setup()
    s.boxes = { box(100.2, 103.6, 1, 1, 48.02), box(100.2, 103.6, 0.3, 0.3, 51.4) }
    s.run(1.2) s.go(100, 102.6) s.run(0.1) s.key() s.run(1)
    T.near(G.delta(s.leaf().h, 0), math.pi / 2, 1e-6)
    -- both ways allowed, one of them blocked: the other, even towards him
    T.wait(1)
    s = setup({ door = door("wide", "left", "both") })
    s.boxes = { box(100.2, 103.6, 0.25, 0.25) }
    s.run(1.2) s.go(100, 101.7) s.run(0.1) s.key() s.run(1)
    T.equal(s.hint, "Step back from the door")
    s.go(100, 101) s.run(1)
    T.near(G.delta(s.leaf().h, 0), -math.pi / 2, 1e-6)
end)

T.test("walls: a partition across the arc and the outer wall of the room count as obstacles, the door's own wall does not", function()
    T.wait(1)
    local d = { at = 3.4, width = 1.2, door = door("wide", "left", "in") }
    -- a partition along the wall 0.7 m behind it: the leaf cannot open
    local s = setup({ walls = { wall(-4, 3, 4, 3, "h", { d }), wall(-4, 3.7, 4, 3.7, "h") } })
    s.run(1)
    T.equal(s.leaf(), nil) T.equal(s.d:status("flat").blocked, 1)
    -- a partition that starts beside the hinge, as at the corner of a bedroom: it opens enough
    T.wait(1)
    s = setup({ walls = { wall(-4, 3, 4, 3, "h", { d }), wall(-0.78, 3, -0.78, 7, "h") } })
    s.run(1)
    T.truthy(s.leaf() ~= nil)
    -- the outer wall 0.8 m behind
    T.wait(1)
    s = setup({ room = { w = 8, d = 3.8 } })
    s.run(1)
    T.equal(s.leaf(), nil)
    T.wait(1)
    s = setup({ room = { w = 8, d = 7 } })
    s.run(1)
    T.truthy(s.leaf() ~= nil)
end)

T.test("an unknown or too large door leaves its opening free ; an unreadable catalog does not stop the doors", function()
    T.wait(1)
    local s = setup({ door = door("?42", "left", "in") })
    s.run(1)
    T.equal(s.w.count(), 0) T.truthy(s.logged("|unknown"))
    s = setup({ door = door("dark_tall", "left", "in") })              -- 2.94 m under a 2.23 m doorway
    s.run(1)
    T.equal(s.w.count(), 0) T.truthy(s.logged("|too_large"))
    s = setup()
    s.boxes = "error"
    s.run(1)
    T.truthy(s.leaf() ~= nil)
    T.equal(s.d.faults, 0)
end)

T.test("a frame is added where the wall has none, without collision, and goes with the door", function()
    T.wait(1)
    local s = setup({ door = door("oak", "right", "in"), model = OAK })
    s.run(1.5)
    local f = s.leaf("mint_doorframe_1m1_02a")
    T.truthy(f ~= nil) T.near(f.x, 100, 1e-6) T.near(f.y, 103, 1e-6) T.near(f.z, 49, 1e-6) T.equal(f.solid, false)
    T.near(s.leaf().x, 100.55, 1e-6)
    s.a:clear("flat")
    s.run(0.5)
    T.equal(s.w.count(), 0)
end)

T.test("it is not made on the player, and it is not made solid on him", function()
    T.wait(1)
    local s = setup()
    s.go(100, 103)                                        -- he stands in the opening when the plan arrives
    s.run(2)
    T.equal(s.leaf(), nil)
    s.go(100, 100)
    s.run(1)
    T.truthy(s.leaf() ~= nil) T.equal(s.leaf().solid, true)
end)

T.test("a leaf that does not turn is taken away ; so is one the game lost, until it is made again as it stood", function()
    T.wait(1)
    local s = setup()
    s.run(1)
    s.go(100, 102.6) s.run(0.1)
    local place = s.w.port.place
    s.w.port.place = function(h, x, y, z) return place(h, x, y, z, 0) end      -- the game ignores the heading
    s.key()
    s.run(1)
    T.equal(s.leaf(), nil) T.truthy(s.logged("GAVE_UP"))
    T.equal(s.d:status("flat").failed, 1)
    s.go(100, 95) s.run(2)
    T.equal(s.leaf(), nil)
    T.equal(s.d.faults, 0)
    -- lost while open (a story save loaded): asked for again, open
    T.wait(1)
    s = setup()
    s.run(1) s.go(100, 102.6) s.run(0.1) s.key() s.run(1)
    local _, h = s.leaf()
    s.w.objects[h] = nil
    s.run(1)
    T.near(G.delta(s.leaf().h, 0), math.pi / 2, 1e-6) T.equal(s.leaf().solid, true)
end)

T.test("faults: every leaf loses its collision at once, and after three the doors are gone for good", function()
    T.wait(1)
    local s = setup()
    s.run(1)
    s.go(100, 102.6) s.run(0.1)
    local o = s.leaf()
    T.equal(o.solid, true)
    s.w.port.place = function() error("the game refused") end
    s.key()
    s.w.advance(0.05)
    local ok, err = s.d:tick(0.05)
    T.equal(ok, false) T.truthy(tostring(err):find("the game refused", 1, true))
    T.equal(o.solid, false) T.equal(s.hint, nil)
    s.run(1)
    T.equal(s.w.count(), 0) T.equal(s.d.off, true)
    s.run(1)
    T.equal(s.w.count(), 0) T.equal(s.d.faults, Doors.FAULTS)
    -- a fault while the door stands closed: he can walk through it at once, and it is solid again when all is well
    T.wait(1)
    s = setup()
    s.run(1)
    o = s.leaf()
    T.equal(o.solid, true)
    local player = s.w.port.player
    s.w.port.player = function() error("no player") end
    s.w.advance(0.05) s.d:tick(0.05)
    T.equal(o.solid, false) T.equal(s.d.faults, 1)
    s.w.port.player = player
    s.run(0.1)
    T.equal(o.solid, true)
end)

T.test("claims and unload: ours are held under our name and all go ; what others hold or the game's own stays", function()
    T.wait(1)
    local s = setup()
    -- the same model, held by another part of VCL, and one of the game's own further away
    s.w.objects.theirs = { model = WIDE, x = 99.35, y = 103, z = 49.012, h = 1, solid = true }
    s.w.objects.game = { model = WIDE, x = 97, y = 103, z = 49.012, h = 1, solid = true }
    local other = {}
    s.claims:take("theirs", other)
    s.run(1.5)
    local mine = nil
    for h, o in pairs(s.w.objects) do if h ~= "theirs" and h ~= "game" and o.model == WIDE then mine = h end end
    T.truthy(mine ~= nil) T.equal(s.claims.held[mine], s.d.runtime)
    s.go(100, 102.6) s.run(0.1) s.key() s.run(1)
    T.equal(s.w.objects.theirs.h, 1) T.equal(s.w.objects.game.h, 1)      -- only ours turned
    T.equal(s.d:unload(), 4)
    T.equal(s.w.objects[mine], nil) T.equal(s.claims.held[mine], nil)
    T.truthy(s.w.objects.theirs ~= nil and s.w.objects.game ~= nil)
    T.equal(s.claims.held.theirs, other)
end)

T.test("a reload takes the leaf over instead of making a second one ; a menu takes the key away", function()
    T.wait(1)
    local s = setup()
    s.run(1)
    s.claims = Claims.new()
    s.start()
    s.run(1)
    T.equal(s.w.count(), 4) T.equal(s.w.requests, 4) T.equal(s.leaf().solid, true)
    s.busy = true
    s.go(100, 102.6) s.run(0.1)
    T.equal(s.hint, nil)
    s.key() s.run(1)
    T.near(G.delta(s.leaf().h, 0), 0, 1e-6)
    s.go(100, 102.6, 53.5) s.busy = false s.run(0.1)      -- the storey above
    T.equal(s.hint, nil)
end)

T.test("boxes of the furniture: from its catalog, without ghosts, unknown models and what is far away", function()
    T.wait(1)
    local function def(m) return m == "sofa" and { bb_min = { -1, -0.5, 0 }, bb_max = { 1, 0.5, 0.8 } } or nil end
    local b = Doors.boxes({ { model = "sofa", x = 5, y = 6, z = 1, h = 0 }, { model = "sofa", x = 1, y = 1, z = 1, ghost = true }, { model = "?", x = 0, y = 0, z = 0 },
        { model = "sofa", x = 50, y = 6, z = 1, h = 0 } }, def, 4, 6)
    T.equal(#b, 1) T.equal(b[1].hx, 1) T.near(b[1].zmax, 1.8, 1e-6)
end)

T.test("a large home with many doors and much furniture stays far under what VISE lets a tick run", function()
    T.wait(1)
    local walls = {}
    for i = 1, 14 do
        local list = {}
        for k = 0, 1 do list[k + 1] = { at = 1.5 + k * 3.4, width = 1.2, door = door(k == 0 and "dark_tall" or "oak", "left", "both") } end
        walls[i] = wall(-4, i * 1.5, 4, i * 1.5, i % 2 == 0 and "i" or "b", list)
    end
    local s = setup({ walls = walls, room = { w = 8, d = 24 } })
    for i = 1, 150 do
        s.boxes[i] = { x = 96 + (i % 12) * 0.7, y = 100 + math.floor(i / 12) * 1.7, hx = 0.2, hy = 0.2, heading = i, zmin = 49, zmax = 50 }
    end
    s.go(100, 95)
    -- VISE stops a callback after 120 000 steps, which nothing can catch: five of our ticks run in one of them.
    for i = 1, 200 do
        if i % 5 == 0 then T.wait(1) end
        s.w.advance(0.05)
        s.d:tick(0.05)
    end
    T.equal(s.d.faults, 0)
    T.equal(s.d:status("flat").doors, 28)
end)

T.test("the hinges and swings that work: bedrooms and bathroom of the Studio's two-bedroom plan", function()
    T.wait(1)
    local room = { w = 10, d = 8 }
    local walls = { wall(-5, 3.8, 5, 3.8, "h", { { at = 4.33, width = 1.34 } }), wall(-1.3, 3.8, -1.3, 8, "k", { { at = 0, width = 1.2 } }),
        wall(1.3, 3.8, 1.3, 8, "k", { { at = 0, width = 1.2 } }), wall(-1.3, 5.06, 1.3, 5.06, "i", { { at = 1.5, width = 1.1 } }), wall(0.5, 6.5, 0.5, 8, "i") }
    for i, model in ipairs({ "wide", "dark_tall", "dark_tall", "dark_tall" }) do
        T.wait(1)
        local list = Doors.ways(walls, i, 1, model, room)
        T.truthy(#list >= 1, "wall " .. i)
        for k = 2, #list do T.truthy(list[k - 1].angle >= list[k].angle) end
        for _, way in ipairs(list) do T.truthy(way.angle >= Doors.LEAST) end
        T.equal(walls[i].openings[1].door, nil)                  -- asked, not given
    end
    T.equal(#Doors.ways(walls, 1, 1, "dark_tall", room), 0)      -- too high for this doorway
    local full = { { x = 0, y = 4.4, hx = 5, hy = 0.3, heading = 0, zmin = -1, zmax = 1 } }
    for _, way in ipairs(Doors.ways(walls, 1, 1, "wide", room, full)) do T.equal(way.swing, "out") end
end)

-- The door that slides ------------------------------------------------------------------------------------------------
local SLIDE = "mint_bk04_penthouse_sliding_door_01"
-- One stone wall along x, its opening of 1.2 m from x = 99.4 to 100.6 on the line y = 103. The leaf, 1.251 m wide, hangs
-- on one face of it ; its shape goes from its origin along -x, so its heading is the way it slides turned round.
local function sliding(hinge, swing, more)
    local o = { walls = { wall(-4, 3, 4, 3, "i", { { at = 3.4, width = 1.2, door = door("slide", hinge, swing) } }) }, model = SLIDE }
    for k, v in pairs(more or {}) do o[k] = v end
    return setup(o)
end
-- Both ends of the leaf along x, in the world.
local function span(o)
    local far = o.x - 1.251 * math.cos(o.h)
    return math.min(o.x, far), math.max(o.x, far)
end

T.test("a sliding door covers its opening, on the face and to the end it was told, and leaves all of it free", function()
    T.wait(1)
    for _, hinge in ipairs({ "left", "right" }) do
        for _, swing in ipairs({ "in", "out" }) do
            T.wait(1)
            local s = sliding(hinge, swing)
            s.run(1)
            local o = s.leaf()
            local a, b = span(o)
            T.truthy(a <= 99.4 - 0.015 and b >= 100.6 + 0.015, "it covers the opening")
            T.near(o.y, 103 + (swing == "in" and 1 or -1) * (0.02 + 0.006 + 0.02), 1e-6)       -- 6 mm off the stone
            T.equal(o.solid, true) T.equal(o.frozen, true)
            s.go(100, swing == "in" and 102.4 or 103.6)
            s.run(0.1)
            T.equal(s.hint, "E   Open the door")
            s.press = true
            local last, first, steps, y = o.x, nil, 0, o.y
            s.run(1.1, function()
                local d = math.abs(o.x - last)
                if d > 1e-9 then steps, first = steps + 1, first or d T.equal(o.solid, false) end
                T.equal(o.y, y)
                last = o.x
            end)
            T.truthy(steps >= 15 and steps <= 22 and first < 0.03, "smooth: " .. steps .. " steps, the first " .. tostring(first))
            a, b = span(o)
            if hinge == "left" then T.near(b, 99.4, 0.001) else T.near(a, 100.6, 0.001) end
            T.equal(o.solid, true) T.equal(s.hint, "E   Close the door")
            s.go(100, 103) s.run(0.1) s.go(100, swing == "in" and 103.9 or 102.1) s.run(0.1)
            s.key() s.run(1.1)
            a, b = span(o)
            T.truthy(a <= 99.4 - 0.015 and b >= 100.6 + 0.015 and o.solid == true, "closed again")
            T.equal(s.w.requests, 1) T.equal(s.d.faults, 0)
            T.equal(s.d:unload(), 1) T.equal(s.w.count(), 0)
        end
    end
end)

T.test("a sliding door never comes against him: it waits for the opening to be free, gives way when he walks in, waits beside the wall", function()
    T.wait(1)
    local s = sliding("right", "in")
    s.run(1)
    s.go(100, 102.4) s.run(0.1) s.key() s.run(1.2)
    local o = s.leaf()
    s.go(100, 103) s.run(0.1)
    s.key()
    T.equal(s.hint, "Step aside and the door will close")
    s.go(100, 102.4) s.run(0.55)
    local a = span(o)
    T.truthy(a < 100.6 - 0.05, "it closes")
    s.go(99.9, 103.05)
    s.run(2, function() local l, r = span(o) T.truthy(l > 99.9 + 0.3 or r < 99.9 or not o.solid) end)
    T.near((span(o)), 100.6, 0.001)                                -- open again
    s.go(100, 102.4) s.run(1.5)                                    -- and closed once he is out
    -- He leans on the wall where the leaf goes.
    s.go(101.0, 103.3) s.run(0.1) s.key() s.run(1.5)
    T.equal(o.solid, false) T.equal(s.hint, "Step back from the door")
    s.go(101.0, 104.2) s.run(1.2)
    T.near((span(o)), 100.6, 0.001) T.equal(o.solid, true)
end)

T.test("a sliding door goes as far as the furniture lets it ; under a passage of 0.70 m it is not there ; a neighbour stops it", function()
    T.wait(1)
    local function box(x0, x1, y0, y1) return { x = (x0 + x1) / 2, y = (y0 + y1) / 2, hx = (x1 - x0) / 2, hy = (y1 - y0) / 2, heading = 0, zmin = 49, zmax = 50 } end
    local s = sliding("right", "in")
    s.boxes = { box(101.6, 102.6, 103.03, 103.5) }                -- a cupboard against the wall, 0.97 m past the closed leaf
    s.run(1.2) s.go(100, 102.4) s.run(0.1) s.key() s.run(1.2)
    local a, b = span(s.leaf())
    T.truthy(b <= 101.6 + 0.011 and b >= 101.57, "it stops at the cupboard: " .. b)
    T.truthy(a - 99.4 >= 0.7)
    T.wait(1)
    s = sliding("right", "in")
    s.boxes = { box(101.2, 102.6, 103.03, 103.5) }
    s.run(1.2)
    T.equal(s.leaf(), nil) T.equal(s.d:status("flat").blocked, 1)
    T.wait(1)
    s = sliding("right", "out")                                    -- the same cupboard, the other face
    s.boxes = { box(101.2, 102.6, 103.03, 103.5) }
    s.run(1.2)
    T.truthy(s.leaf() ~= nil)
    -- the next opening of the wall is never covered, nor the end of the wall passed
    local w = wall(-4, 3, 4, 3, "i", { { at = 1.6, width = 1.2, door = door("slide", "right", "in") }, { at = 4.3, width = 1 } })
    local at = Doors.place(w, 1, ROOM)
    T.near(at.wide, 1.2255, 0.001)                                 -- 1.5 m of wall: all of the leaf goes in it
    w.openings[1].door.hinge = "left"
    T.near(Doors.place(w, 1, ROOM).wide, 1.2255, 0.001)
    local short = wall(-4, 3, -1.3, 3, "i", { { at = 0, width = 1.2, door = door("slide", "left", "in") } })
    T.near(Doors.place(short, 1, ROOM).wide, 0, 1e-6)              -- the wall begins there: nowhere to go
end)

T.test("a sliding door in the save: the text of any other door, read back the same ; an older version keeps it", function()
    T.wait(1)
    local w = A.normalize(wall(-4, 3, 4, 3, "i", { { at = 3.4, width = 1.2, door = door("slide", "right", "out", true) } }))
    local doc = { props = { flat = { walls = { w } } } }
    local text, sum = A.encode(doc)
    T.truthy(text:find("120%.013%d%d%d$") ~= nil, text)
    local back, got = A.decode(text)
    T.equal(got, sum)
    local d = back.props.flat.walls[1].openings[1].door
    T.equal(d.model, "slide") T.equal(d.hinge, "right") T.equal(d.swing, "out") T.equal(d.open, true)
    -- what the version before this one does with it: it knows ten doors
    local all = A.DOOR_MODELS
    A.DOOR_MODELS = { unpack(all, 1, 10) }
    local ok, err = pcall(function()
        local old = A.decode(text)
        T.equal(old.props.flat.walls[1].openings[1].door.model, "?13")
        T.equal((A.encode(old)), text)
    end)
    A.DOOR_MODELS = all
    T.truthy(ok, tostring(err))
end)

T.test("what lies on its side is turned over whenever it is put in place, and keeps its place", function()
    T.wait(1)
    local s = setup({ walls = { wall(-4, 3, 4, 3, "j", { { at = 3.4, width = 1.2, door = door("oak", "left", "in") } }) }, model = "prop_am_bk04_wood_02a" })
    local real, seen = s.w.port.place, 0
    s.w.port.place = function(h, x, y, z, heading, pitch, roll)
        if s.w.objects[h].model == "prop_am_bk04_wood_02a" then
            seen = seen + 1
            T.near(roll, -math.pi / 2, 1e-9) T.equal(pitch, 0)
            T.near(z, 49 + 2.215 + 0.728, 1e-6)
        end
        return real(h, x, y, z, heading)
    end
    s.run(1.5)
    T.equal(seen, 2)                                               -- one for each face
    T.truthy(s.leaf(OAK) ~= nil and s.leaf("mint_doorframe_1m1_02a") ~= nil)
    s.a:clear("flat") s.run(0.5)
    T.equal(s.w.count(), 0)
end)

-- His hand on the handle (vcl_reach) -------------------------------------------------------------------------------------------
local Reach = require("vcl_reach")
local Entry = require("vcl_entry")

-- The same home, with a character who plays the clip as the game does: it walks him straight on along Entry.ADV.
local function handed(opts)
    opts = opts or {}
    local s
    local P = { calls = {}, sounds = {}, heading = opts.h or 0, loaded = opts.loaded ~= false, fit = true, blocks = {} }
    opts.reach = P
    s = setup(opts)
    s.p = P
    function P.where() if P.nobody then return nil end return s.w.player.x, s.w.player.y, s.w.player.z, P.heading end
    function P.stand(x, y, z, h)
        if P.broken == "stand" then error("the game refused stand") end
        local far = math.sqrt((x - s.w.player.x) ^ 2 + (y - s.w.player.y) ^ 2)
        P.jump = math.max(P.jump or 0, far) P.spin = math.max(P.spin or 0, math.abs(G.delta(h, P.heading)))
        s.w.player, P.heading = { x = x, y = y, z = z }, h
    end
    function P.shift(x, y, z)
        P.at0 = { P.at0[1] + x - s.w.player.x, P.at0[2] + y - s.w.player.y }
        P.shifts = (P.shifts or 0) + 1
        s.w.player = { x = x, y = y, z = z }
    end
    function P.well() return P.fit end
    function P.ready() P.asked = true return P.loaded end
    function P.start(way, clip, h)
        if P.broken == "start" then error("the game refused start") end
        P.way, P.t, P.at0 = way, way.phase * way.len, { s.w.player.x, s.w.player.y }
        P.clip, P.starts = clip, (P.starts or 0) + 1
        P.adv = clip and way.name == "take" and Entry.locked_adv or Entry.adv
        P.from = P.adv(P.t)
    end
    function P.playing() return P.way ~= nil and not P.deaf end
    function P.stop() if P.stuck then return false end P.way = nil end
    function P.moving() return P.walks == true end
    function P.sound(name) P.sounds[#P.sounds + 1] = name end
    function P.ray(ax, ay, _, bx, by)
        for _, b in ipairs(P.blocks) do
            for i = 0, 20 do
                local x, y = ax + (bx - ax) * i / 20, ay + (by - ay) * i / 20
                if x > b[1] and x < b[3] and y > b[2] and y < b[4] then return x, y, 50 end
            end
        end
        return nil
    end
    function s.play(seconds, each)
        for i = 1, math.floor(seconds / 0.05 + 0.5) do
            if P.way then
                P.t = P.t + 0.05 * P.way.rate
                local d = P.adv(P.t) - P.from
                s.w.player = { x = P.at0[1] - math.sin(P.heading) * d, y = P.at0[2] + math.cos(P.heading) * d, z = 50 }
            end
            s.run(0.05)
            if each then each(i * 0.05) end
        end
    end
    function s.free() T.equal(P.way, nil, "no clip left") T.equal(s.d.reach:active(), false) T.equal(s.d.reach.owing, false) end
    function s.angle() return G.delta(s.leaf().h, 0) end
    return s
end
-- How near his body comes to the leaf while it turns, seen from its hinge.
local function nearest(s)
    local o = s.leaf()
    local dx, dy = s.w.player.x - o.x, s.w.player.y - o.y
    local along = math.max(0, math.min(1.3, dx * math.cos(o.h) + dy * math.sin(o.h)))
    return math.sqrt((dx - along * math.cos(o.h)) ^ 2 + (dy - along * math.sin(o.h)) ^ 2)
end

T.test("the leaf waits for his hand, he comes to it without a jump, and has himself back within 1.2 s", function()
    local s = handed()
    s.run(1)
    s.go(100, 102) s.p.heading = 0.9
    s.run(0.1)
    T.truthy(s.p.asked, "its clip is asked for before he presses")
    s.press = true
    local began, over, near = nil, nil, 9
    s.play(2.5, function(t)
        if not began and math.abs(s.angle()) > 1e-4 then
            began = t
            -- his hand is there: on the line of the handle, looking at the door
            local o = s.leaf()
            T.near(G.delta(s.p.heading, 0), 0, 0.02)
            T.near(s.w.player.x - o.x, 1.23 + 0.1 - 1.1 + Entry.LINE, 0.03)
            T.truthy(103 - s.w.player.y > 0.45 and 103 - s.w.player.y < 0.8, 103 - s.w.player.y)
        end
        if began and not over and not s.d.reach:active() then over = t end
        if s.d.reach:active() or t < 1.5 then near = math.min(near, nearest(s)) end
    end)
    T.truthy(began > 0.45 and began < 0.95, "it starts under his hand: " .. tostring(began))
    T.truthy(over < 1.3, over)
    T.truthy(s.p.jump < 0.2 and s.p.spin < 0.5, s.p.jump .. " " .. s.p.spin)
    T.near(s.angle(), math.pi / 2, 1e-6)
    T.truthy(near > 0.35, "never against him: " .. near)
    T.equal(s.p.clip, Entry.CLIPS[1].clip)
    T.equal(s.p.sounds[1], "handle")
    s.free()
end)

T.test("a leaf that comes to him: half a step back, out of its way, both to open and to close it, from both sides", function()
    for _, case in ipairs({ { "left", "out", 102.1, 0 }, { "right", "out", 102.1, 0 }, { "left", "in", 103.9, math.pi }, { "right", "in", 103.9, math.pi } }) do
        local s = handed({ door = door("wide", case[1], case[2]) })
        local name = case[1] .. " " .. case[2]
        s.run(1)
        s.go(100, case[3]) s.p.heading = case[4]
        s.run(0.1)
        s.press = true
        local near, over = 9, nil
        s.play(2.5, function(t)
            near = math.min(near, nearest(s))
            if t > 0.2 and not over and not s.d.reach:active() then over = t end
        end)
        T.near(math.abs(G.delta(s.leaf().h, case[1] == "left" and 0 or math.pi)), math.pi / 2, 1e-6, name)
        T.truthy(near > 0.36, name .. ": " .. near)
        T.truthy(s.p.clip == Entry.LOCKED[1].clip or s.p.clip == Entry.LOCKED[-1].clip, name .. ": the hand that stays")
        T.truthy((s.p.shifts or 0) > 3, name .. ": it is still out while he goes back")
        T.truthy(over < 1.4, name .. ": " .. over)
        T.truthy(s.p.jump < 0.2, name .. ": " .. s.p.jump)
        T.equal(s.leaf().solid, true, name)
        s.free()
        -- and shut again from where he stands before the open leaf
        local o = s.leaf()
        local c, k = math.cos(o.h), math.sin(o.h)
        local toward = case[3] < 103 and -1 or 1
        local nx = 100 - o.x > 0 and 1 or -1
        s.go(o.x + c * 1.0 + nx * 0.9, o.y + k * 1.0) s.p.heading = nx * math.pi / 2
        s.run(0.1)
        T.equal(s.hint, "E   Close the door", name .. toward)
        s.p.sounds = {}
        s.press = true
        s.play(2.5, function() near = math.min(near, nearest(s)) end)
        T.near(math.abs(math.sin(s.leaf().h)), 0, 1e-6, name .. " shut")
        T.truthy(near > 0.36, name .. " shut: " .. near)
        T.equal(s.p.sounds[#s.p.sounds], "close", name)
        s.free()
        T.wait(1)
    end
end)

T.test("without room, clip or character the door still opens, by itself", function()
    local ways = {
        far = function(s) s.go(98.75, 102.6) s.p.heading = -math.pi / 2 end,
        wall = function(s) s.p.blocks = { { 98, 101, 102, 102.2 } } s.go(100, 102.5) end,
        slow = function(s) s.p.loaded = false end,
        none = function(s) s.p.loaded = nil end,
        silent = function(s) s.p.deaf = true end,
    }
    for name, prepare in pairs(ways) do
        local s = handed()
        s.run(1) s.go(100, 102.2) prepare(s) s.run(0.1)
        s.press = true
        s.play(2.5)
        T.near(s.angle(), math.pi / 2, 1e-6, name)
        s.free()
        T.wait(1)
    end
end)

T.test("whatever ends it he has himself back, and no leaf stays half way", function()
    local ends = {
        menu = function(s) s.busy = true end, falls = function(s) s.p.fit = false end, walks = function(s) s.p.walks = true end,
        nobody = function(s) s.p.nobody = true end, stand = function(s) s.p.broken = "stand" end, start = function(s) s.p.broken = "start" end,
        home = function(s) s.a:set_walls("flat", {}) end, stop = function(s) s.d:unload() end,
    }
    for name, stop in pairs(ends) do
        for _, at in ipairs({ 0.1, 0.3, 0.6, 0.9 }) do
            local s = handed()
            s.run(1) s.go(100, 102) s.run(0.1)
            s.press = true
            s.play(at)
            stop(s)
            if name ~= "stop" then s.play(2) end
            s.free()
            local o = s.leaf()
            if o and name ~= "stop" and name ~= "home" then
                local a = math.abs(s.angle())
                T.truthy(a < 1e-6 or math.abs(a - math.pi / 2) < 1e-6, name .. at .. ": " .. a)
            end
            T.wait(1)
        end
    end
    -- the game does not take the clip back at once: asked again until it does
    local s = handed()
    s.run(1) s.go(100, 102) s.run(0.1)
    s.press = true s.play(0.5) s.p.stuck = true s.play(1)
    T.equal(s.d.reach.owing, true)
    s.p.stuck = false s.play(0.5) s.free()
end)

T.test("a sliding door: he stands before the leaf to open it, in the opening to shut it", function()
    local s = handed({ door = door("slide", "right", "in"), model = "mint_bk04_penthouse_sliding_door_04" })
    s.run(1)
    local o = s.leaf()
    if not o then for _, m in ipairs(Doors.model("slide").leaves) do s.model = m.model o = o or s.leaf() end end
    for _, l in ipairs(Doors.model("slide").leaves) do if s.leaf(l.model) then s.model = l.model end end
    o = s.leaf()
    T.truthy(o ~= nil)
    s.go(100, 103.8) s.p.heading = math.pi s.run(0.1)
    local x = o.x
    s.press = true s.play(2.5)
    T.truthy(math.abs(s.leaf().x - x) > 0.7) T.equal(s.p.starts, 1) s.free()
    s.press = true s.play(2.5)
    T.near(s.leaf().x, x, 1e-6) s.free()
end)

-- What the game showed on 27 Dec 2026: { seconds of the clip, metres of the hand before him, metres on its own side }, right hand ;
-- the left one is its mirror to 2 cm.
local MEASURED = {
    push = { { 1.44, 0.51, 0.29 }, { 1.49, 0.48, 0.28 } },
    take = { { 1.58, 0.58, 0.18 }, { 1.72, 0.53, 0.17 }, { 1.86, 0.45, 0.16 }, { 2.00, 0.41, 0.16 }, { 2.28, 0.40, 0.15 } },
}
T.test("the measured hand is on the handle when the leaf starts, and never through the leaf", function()
    for name, K in pairs({ push = Reach.PUSHES, take = Reach.TAKES }) do
        for i, m in ipairs(MEASURED[name]) do
            local wrist = K.plane - K.way(m[1]) - m[2]
            T.truthy(wrist > 0.08 and wrist < 0.26, name .. i .. ": " .. wrist)          -- the fingers are 0.14 m longer
            T.near(K.line + m[3], Entry.HANDLE, 0.05, name .. i)
        end
    end
end)

T.test("after he pushed it open he stands out of its arc: E closes it at once ; a look away from it and nothing turns him round", function()
    local s = handed()
    s.run(1) s.go(100, 102) s.run(0.1)
    s.press = true s.play(2)
    T.equal(s.p.starts, 1) T.near(s.angle(), math.pi / 2, 1e-6)
    T.truthy(103 - s.w.player.y > Doors.BODY, 103 - s.w.player.y)
    s.press = true s.play(0.1)
    T.truthy(s.hint ~= "Step aside and the door will close")
    s.play(1.6)
    T.near(s.angle(), 0, 1e-6) s.free()
    T.wait(1)
    s = handed()
    s.run(1) s.go(100, 102.6) s.p.heading = math.rad(130) s.run(0.1)
    s.press = true s.play(2)
    T.equal(s.p.starts, nil) T.equal(s.p.spin, nil) T.near(s.angle(), math.pi / 2, 1e-6)
    T.truthy(s.logged("NO_HANDLE|turned away"))
end)

T.test("asked to close while he stands in the way: one step on his own legs, ended at once by a key, and never asked again if it does not work", function()
    local function open(legs)
        local s = handed({ door = door("wide", "left", "in", true) })
        s.p.halts = 0
        function s.p.walk(x, y) s.p.goal, s.p.walked = { x, y }, (s.p.walked or 0) + 1 return legs ~= "no" end
        function s.p.halt() s.p.goal, s.p.halts = nil, s.p.halts + 1 return true end
        -- (too near the leaf and too far aside for a gesture)
        s.run(1) s.go(100.1, 103) s.p.heading = 0 s.run(0.1)
        s.step = function(seconds) s.play(seconds, function()
            if s.p.goal and legs == true then
                local dx, dy = s.p.goal[1] - s.w.player.x, s.p.goal[2] - s.w.player.y
                local d = math.sqrt(dx * dx + dy * dy)
                if d > 0.01 then local k = math.min(1, 0.07 / d) s.w.player = { x = s.w.player.x + dx * k, y = s.w.player.y + dy * k, z = 50 } end
            end
        end) end
        s.press = true s.step(0.4)
        return s
    end
    local s = open(true)
    T.equal(s.p.walked, 1) T.truthy(s.logged("CLOSE|later"))
    s.step(3)
    T.near(math.abs(s.angle()), 0, 1e-6) T.truthy(s.logged("ASIDE|done")) T.equal(s.p.goal, nil) T.equal(s.d.reach.walk, nil)
    T.equal(s.hint, "E   Open the door", "the line is still for that door")
    T.wait(1)
    -- a key: his legs are his in the same tick, and the door still waits
    s = open(true)
    s.p.walks = true s.step(0.05)
    T.equal(s.p.goal, nil) T.equal(s.p.halts, 1) T.truthy(s.logged("ASIDE|he walks"))
    s.go(100.1, 103) s.step(1) T.equal(s.p.walked, 1) T.near(math.abs(s.angle()), math.pi / 2, 1e-6)
    s.go(100, 101.8) s.step(1.5) T.near(math.abs(s.angle()), 0, 1e-6)
    T.wait(1)
    -- E again, a menu, the end of the script: over too
    for name, stop in pairs({ key = function(q) q.press = true end, menu = function(q) q.busy = true end, stop = function(q) q.d:unload() end }) do
        s = open(true) T.truthy(s.p.goal ~= nil, name)
        stop(s) s.play(0.05)
        T.equal(s.p.goal, nil, name) T.equal(s.d.reach.walk, nil, name)
        T.wait(1)
    end
    -- a game that does not walk him: the door waits as without it, and he is not asked again
    for _, legs in ipairs({ "still", "no" }) do
        s = open(legs) s.step(2)
        T.equal(s.p.goal, nil) T.equal(s.d.reach.walk, nil) T.truthy(s.d.homes.flat.doors[1].wish ~= nil, legs)
        s.go(100, 101.8) s.step(1.5) T.near(math.abs(s.angle()), 0, 1e-6, legs)
        T.wait(1)
    end
    T.equal(s.d.reach.job, nil)
end)

T.test("a step farther from the handle he still goes to it", function()
    local s = handed()
    s.run(1)
    s.go(99.2, 102.4) s.p.heading = -math.pi / 2
    s.run(0.1)
    s.press = true
    s.play(3)
    T.equal(s.p.starts, 1) T.near(s.angle(), math.pi / 2, 1e-6)
    T.truthy(s.p.jump < 0.25, s.p.jump)
    s.free()
end)

T.test("a port that cannot move him with his hand out: it lets go first, then he steps back", function()
    local s = handed({ door = door("wide", "left", "out") })
    s.p.shift = nil
    s.run(1) s.go(100, 102.1) s.run(0.1)
    s.press = true
    s.play(2.5)
    T.near(math.abs(s.angle()), math.pi / 2, 1e-6)
    s.free()
end)

T.test("no door of a home carries the plate of a shop: the leaves of the _ba_ family say \"Staff only\" (seen in game)", function()
    for _, m in ipairs(Doors.MODELS) do
        T.truthy(string.find(m.model, "_ba_", 1, true) == nil, m.id .. ": " .. m.model)
        for _, l in ipairs(m.leaves or {}) do T.truthy(string.find(l.model or "", "_ba_", 1, true) == nil, m.id) end
    end
end)
