-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The light switches: where the plates go, what E and G do, the gesture, and that he is always given back.
local T = require("vise_test")
local S = require("vcl_switch")
local Use = require("vcl_wall_use")
local World = require("vcl_wall_world")
local Doors = require("vcl_inner_doors")
local G = require("vcl_geometry")

local FOOT, FLOATS = {}, {}
for _, p in ipairs(S.PLATES) do FLOATS[p.model] = { p.up, p.up + 0.14 } end
for _, p in ipairs(S.PLATES) do FOOT[p.model] = -p.up end
local PLATE = S.PLATES[1].model

local function wall(x1, y1, x2, y2, openings, style) return { x1 = x1, y1 = y1, x2 = x2, y2 = y2, z = 0, style = style or "h", openings = openings or {} } end
local function door(hinge) return { model = "oak", hinge = hinge or "left", swing = "in", open = false } end

local function world(opts)
    opts = opts or {}
    opts.foot, opts.floats = FOOT, FLOATS
    local w = World.new(opts)
    w.walls, w.level, w.toggles, w.version = opts.walls or {}, {}, {}, 1
    local o = w.common()
    o.home = function(id) if w.gone then return nil end return { frame = w.frame, w = 10, d = 8, side = opts.side or 1, version = w.version } end
    o.walls = function() return w.walls end
    o.hole = Doors.hole
    o.room = function(id, x, y) if w.unknown then return nil end return #w.walls > 0 and y > 4 and 2 or 1 end
    o.boxes = function() return w.boxes or {} end
    o.stuff = function() return w.stuff end
    o.level = function(id, room) return w.level[room] or 1 end
    o.toggle = function(id, room) table.insert(w.toggles, room) if w.level[room] == nil then w.level[room] = 0 else w.level[room] = nil end end
    o.power = function() return w.cut ~= true end
    w.m = S.new(o)
    function w.front() w.go(0.92, 0.7, 0.92, 0) end
    return w
end

T.test("the plate of the front door is on the side of its handle, clear of the frame, the windows and the corner", function()
    local o = { w = 10, d = 8, walls = {}, side = 1 }
    local p = S.front(o).spots
    T.equal(#p, 2)
    T.truthy(p[1].x > 0.68 + 0.05 and p[1].x < 1.2 and p[1].ny == 1)
    o.side = -1
    T.truthy(S.front(o).spots[1].x < -0.7)
    o.windows = { { -3, -0.95 } }
    T.equal(#S.front(o).spots, 0)
    o.windows, o.side = nil, 1
    o.walls = { wall(1, 0, 1, 5) }              -- a partition right there
    T.equal(#S.front(o).spots, 0)
    T.equal(#S.front({ w = 1.9, d = 8, walls = {}, side = 1 }).spots, 0)
end)

T.test("beside an opening: one plate on each face, at the end the hinge is not at, never in an opening nor in a corner", function()
    for _, style in ipairs({ "a", "h", "i", "k" }) do
        for _, hinge in ipairs({ "left", "right" }) do
            local w = wall(-5, 4, 5, 4, { { at = 4, width = 1.1, door = door(hinge) } }, style)
            local o = { w = 10, d = 8, walls = { w } }
            local both = S.beside(o, 1, 1, Doors.hole(w, 1, o))
            T.equal(#both, 2)
            for i, q in ipairs(both) do
                T.truthy(#q.spots > 0, style .. hinge)
                for _, s in ipairs(q.spots) do
                    local along = s.x + 5
                    if hinge == "left" then T.truthy(along > 5.1 + 0.13 and along < 5.8) else T.truthy(along < 4 - 0.13 and along > 3.3) end
                    T.truthy((s.y - 4) * s.ny > 0.02 and math.abs(s.y - 4) < 0.15, "on its face")
                    T.equal(s.ny, i == 1 and 1 or -1)
                end
            end
        end
    end
    -- glass: nothing to put it on
    local g = wall(-5, 4, 5, 4, { { at = 4, width = 1.1 } }, "l")
    T.equal(#S.beside({ w = 10, d = 8, walls = { g } }, 1, 1), 0)
    -- the wall stops right after the handle: no plate rather than one behind the leaf
    local e = wall(-5, 4, 0.2, 4, { { at = 4, width = 1.1, door = door("left") } })
    T.equal(#S.beside({ w = 10, d = 8, walls = { e } }, 1, 1)[1].spots, 0)
    -- without a door the other end does
    e.openings[1].door = nil
    T.truthy(#S.beside({ w = 10, d = 8, walls = { e } }, 1, 1)[1].spots > 0)
end)

T.test("no room at the handle: farther on that side, then the side of the hinge, never behind the leaf nor in the next room", function()
    -- the front door, with a partition 1.1 m to the right of it, as in Ocean Beach Walk-up: 1.5 is free, but in the next room
    local o = { w = 8.5, d = 7.5, side = 1, walls = { wall(1.1, 0, 1.1, 7.5) } }
    local q = S.front(o)
    T.equal(#q.spots, 0)
    T.equal(#q.far, 4)
    for _, p in ipairs(q.far) do T.truthy(p.x < 0) end
    T.near(q.far[1].x, -0.92, 1e-9)
    -- with nothing in the way: farther at the handle first
    T.near(S.front({ w = 10, d = 8, side = 1, walls = {} }).far[1].x, 1.25, 1e-9)
    -- an opening at the end of its wall: only the hinge has wall beside it
    for _, swing in ipairs({ "in", "out" }) do
        local w = wall(-5, 4, 0.2, 4, { { at = 4, width = 1.1, door = { model = "oak", hinge = "left", swing = swing, open = false } } })
        local both = S.beside({ w = 10, d = 8, walls = { w } }, 1, 1)
        local covered, clear = both[swing == "in" and 1 or 2], both[swing == "in" and 2 or 1]
        T.equal(#covered.spots, 0) T.equal(#covered.far, 0, "the leaf opens over it")
        T.equal(#clear.spots, 0) T.equal(#clear.far, 4)
        for _, p in ipairs(clear.far) do T.truthy(p.x < -1 - 0.13) end
    end
    -- a leaf that opens both ways covers both faces
    local w = wall(-5, 4, 0.2, 4, { { at = 4, width = 1.1, door = { model = "oak", hinge = "left", swing = "both", open = false } } })
    for _, p in ipairs(S.beside({ w = 10, d = 8, walls = { w } }, 1, 1)) do T.equal(#p.far, 0) end
    -- a partition that meets this one between the opening and the place: another room
    local a, t = wall(-5, 4, 5, 4, { { at = 4, width = 1.1, door = door("left") } }), wall(0.45, 4, 0.45, 8)
    for _, p in ipairs(S.beside({ w = 10, d = 8, walls = { a, t } }, 1, 1)[1].far) do T.truthy(p.x < 0.45) end
end)

T.test("the plate faces the room, stands on the floor, and is the game's", function()
    for _, heading in ipairs({ 0, 1.1, 4 }) do
        local w = world({ frame = { x = 100, y = -50, z = 20, heading = heading } })
        w.go(3, 4, 0, 4)
        w.run(3)
        T.equal(w.count(PLATE), 1)
        local x, y = G.to_world(w.frame, 0.92, S.PROUD, 0, 0)
        local o = w.fake.at(PLATE, x, y, 20)
        T.truthy(o, "on its spot")
        T.truthy(o.solid == false, "it stops nobody")
        -- its front, -Y, looks into the room
        local ax, ay = G.to_world(w.frame, 0.92, 1, 0, 0)
        T.near(math.sin(o.h) * (ax - x) - math.cos(o.h) * (ay - y), 1 - S.PROUD, 1e-6)
        T.equal(w.said("VCL|SWITCH|PLATE|" .. PLATE), 1)
    end
end)

T.test("E: his hand goes to the plate, the light changes at the touch, and he is free", function()
    local w = world()
    w.front()
    w.run(3)
    T.equal(w.hint, S.TEXT.off)
    T.equal(w.more, "G   Colour: as decorated")
    T.near(w.at[3], 1.2, 1e-6)
    T.truthy(w.m:has_key())
    w.press()
    T.equal(#w.toggles, 0)
    T.equal(w.hint, nil)
    w.run(0.4)
    T.equal(w.started[1], "flat_hand")
    T.equal(#w.toggles, 0)                      -- the hand is on its way
    w.run(1)
    T.equal(#w.toggles, 1)
    T.equal(w.clicks, 1)
    w.run(3)
    T.truthy(not w.m:active() and w.pose == nil)
    T.equal(w.hint, S.TEXT.on)
    T.equal(w.more, nil)
    T.equal(w.said("VCL|SWITCH|CLIP|flat_hand|r_hand_sweep"), 1)
    T.equal(w.said("VCL|SWITCH|HAND|flat_hand"), 1)
    w.press()
    w.run(4)
    T.equal(w.started[2], "flat_hand")
    T.equal(w.level[1], nil)
end)

T.test("the second time he stands where the measured hand meets the plate", function()
    local w = world()
    w.front() w.run(3) w.press() w.run(5)
    w.level = {}
    w.front() w.run(0.5) w.press() w.run(1)
    local out = math.abs(w.y - S.PROUD)
    T.near(out, 0.38 + 0.06, 0.05)              -- the made-up hand is 0.38 m out at the touch, its palm flat
    -- facing the front wall, his right is -x
    T.near(w.x - 0.92, 0.22, 0.03)
end)

T.test("a clip the game lacks, does not play, or that walks him away: the next one, and the light works all the same", function()
    local w = world({ clips = { flat_hand = false } })
    w.front() w.run(3) w.press() w.run(4)
    T.equal(w.started[1], "button") T.equal(#w.toggles, 1)
    w = world({ clips = { flat_hand = "mute", button = "mute" } })
    w.front() w.run(3) w.press() w.run(4)
    T.equal(#w.toggles, 1) T.truthy(not w.m:active())
    T.equal(w.said("REFUSED|flat_hand|not played"), 1)
    w = world({ clips = { flat_hand = "walks" } })
    w.front() w.run(3) w.press() w.run(4)
    T.equal(#w.toggles, 1) T.equal(w.stops[1], "hard")
    T.truthy(w.y < 1.2, "put back")
    w = world({ no_hand = true })
    w.front() w.run(3) w.press() w.run(5)
    T.equal(#w.toggles, 1) T.equal(w.said("HAND|"), 0)
end)

T.test("something between him and his place: no gesture, the light changes at once", function()
    local w = world()
    w.go(1.5, 0.9, 0.92, 0)
    w.run(3)
    T.equal(w.hint, S.TEXT.off)
    w.wall = function(ax, ay, az) if az < 0.5 then return ax, ay, az end return nil end
    w.press() w.run(0.2)
    T.equal(#w.toggles, 1) T.equal(#w.started, 0)
end)

T.test("he walks, is hit, falls, a menu opens, the script stops, a call fails: he is given back each time", function()
    local function begun() local w = world() w.front() w.run(3) w.press() w.run(0.5) T.truthy(w.pose ~= nil) return w end
    local w = begun() w.walk = true w.run(0.3)
    T.truthy(w.pose == nil and not w.m:active()) T.equal(w.stops[1], "soft") T.equal(#w.toggles, 1)
    w = begun() w.hp = 150 w.run(0.1) T.truthy(w.pose == nil) T.equal(w.stops[1], "hard") T.equal(#w.toggles, 0)
    w = begun() w.well = false w.run(0.1) T.truthy(w.pose == nil)
    w = begun() w.busy = true w.run(0.1) T.truthy(w.pose == nil and w.hint == nil)
    w = begun() w.m:forget() T.truthy(w.pose == nil)
    w = begun() w.m:unload() T.truthy(w.pose == nil) T.equal(w.count(), 0)
    w = begun() w.broken.playing = true w.run(0.1) T.truthy(w.pose == nil) T.equal(w.said("VCL|SWITCH|ERROR|"), 1)
    -- the stop itself fails: asked again until it is done
    w = begun() w.hp, w.broken.stop = 100, true w.run(0.3) T.truthy(w.pose ~= nil)
    w.broken.stop = nil w.run(1) T.truthy(w.pose == nil)
end)

T.test("no power: the line says so and nothing turns", function()
    local w = world()
    w.front() w.run(3)
    w.cut = true w.run(0.1)
    T.equal(w.hint, S.TEXT.dead)
    w.press() w.press("g") w.run(3)
    T.equal(#w.toggles, 0) T.equal(w.m:tone("a"), nil) T.equal(#w.started, 0)
    -- cut while his hand is on its way
    w.cut = false w.run(0.2) w.press() w.cut = true w.run(4)
    T.equal(#w.toggles, 0) T.truthy(#w.started > 0)
end)

T.test("G goes through the colours, the choice is kept, and the first one is the look's own", function()
    local w = world()
    w.front() w.run(3)
    T.equal(w.m:tone("a"), nil)
    w.press("g")
    for _ = 1, 40 do if w.m:tone("a") then break end w.run(0.05) end
    T.truthy(w.pose ~= nil)
    T.equal((w.m:tone("a")), 255) T.equal(select(3, w.m:tone("a")), 80)
    w.press("g")                                -- his hand is still there: at once
    T.equal(select(3, w.m:tone("a")), 165)
    w.run(5)
    T.equal(w.saved.a, "neutral") T.equal(#w.started, 1)
    T.equal(w.more, "G   Colour: neutral")
    for _ = 3, #S.TONES do w.press("g") w.run(5) end
    T.equal(w.m:tone("a"), nil)
    T.equal(w.saved.a, nil)
    -- a save that is busy is asked again
    w.save_busy = true w.press("g") w.run(4) T.equal(w.saved.a, nil) T.equal(w.said("NOT_SAVED"), 1)
    w.save_busy = false w.run(5) T.equal(w.saved.a, "warm")
end)

T.test("another save: read again, and nothing of the old one is written in it", function()
    local w = world()
    w.saved.a = "pink"
    w.front() w.run(3)
    T.equal((w.m:tone("a")), 255) T.equal(select(2, w.m:tone("a")), 60)
    w.press("g") w.run(1.2)
    w.saved = { a = "future colour" }
    w.m:forget()
    T.equal(w.m:tone("a"), nil)
    w.run(4)
    T.equal(w.saved.a, "future colour")
    T.equal(w.count(PLATE), 1)
    T.equal(w.hint, S.TEXT.off)
end)

T.test("a dimmed room is turned off in one press", function()
    local w = world()
    w.front() w.run(3)
    w.level[1] = 0.4
    w.press() w.run(4)
    T.equal(w.level[1], 0)
end)

T.test("furniture before the plate: the next place, or none and the room keeps its unseen switch", function()
    local w = world()
    w.boxes = { { x = 0.8, y = 0.2, hx = 0.15, hy = 0.2, heading = 0, zmin = 0, zmax = 2 } }
    w.front() w.run(3)
    T.truthy(w.fake.at(PLATE, 1.06, S.PROUD, 0))
    T.truthy(w.m:serves("a", 1)) T.truthy(not w.m:serves("a", 2))
    w.boxes[1].hx, w.stuff = 1, 2               -- a wide one: the other side of the door
    w.run(3)
    T.equal(w.count(PLATE), 1) T.truthy(w.fake.at(PLATE, -0.92, S.PROUD, 0)) T.truthy(w.m:serves("a", 1))
    w.boxes[1].hx, w.stuff = 3, 4               -- and one all along the wall
    w.run(3)
    T.equal(w.count(PLATE), 0) T.truthy(not w.m:serves("a", 1)) T.equal(w.hint, nil)
    w.boxes[1].zmax, w.stuff = 0.8, 3           -- a low cupboard: the plate is over it
    w.run(3)
    T.equal(w.count(PLATE), 1)
end)

T.test("plates the game does not make: the next model, then none", function()
    local w = world()
    w.fake.invalid[PLATE] = true
    w.front() w.run(4)
    T.equal(w.count(S.PLATES[2].model), 1)
    T.equal(w.hint, S.TEXT.off)
    w = world()
    for _, p in ipairs(S.PLATES) do w.fake.invalid[p.model] = true end
    w.front() w.run(6)
    T.equal(w.count(), 0) T.equal(w.hint, nil) T.truthy(not w.m:serves("a", 1)) T.equal(w.said("PLATE|none"), 1) T.equal(w.said("ERROR"), 0)
end)

T.test("the two plates of one partition, 6 cm apart and hung high above their origin, both come, at once", function()
    local w = world({ walls = { wall(-5, 4, 5, 4, { { at = 4, width = 1.1, door = door("left") } }) } })
    w.go(1, 2, 1, 4)
    w.run(5)
    T.equal(w.count(PLATE), 3)
    T.truthy(w.m:serves("a", 1) and w.m:serves("a", 2))
    T.equal(w.m.runtime:status("a").live, 3)
    T.equal(w.said("SLOW") + w.said("STRAY") + w.said("MISS") + w.said("refused"), 0)
    -- the script starts again: those that stand are taken over, none is asked for twice
    local n = w.fake.requests
    w.m.runtime = nil
    local again = w.common()
    again.home, again.walls, again.hole, again.room, again.level = w.m.o.home, w.m.o.walls, w.m.o.hole, w.m.o.room, w.m.o.level
    again.toggle, again.claims = w.m.o.toggle, require("vcl_claims").new()
    w.m = S.new(again)
    w.run(5)
    T.equal(w.fake.requests, n) T.equal(w.count(PLATE), 3) T.equal(w.m.runtime:status("a").live, 3)
end)

T.test("a plate that is late, or that a full queue refuses, never costs the model", function()
    local w = world()
    w.fake.delays[PLATE] = 20
    w.front() w.run(25)
    T.equal(w.count(PLATE), 1) T.equal(w.said("refused"), 0) T.equal(w.m.runtime:status("a").live, 1)
    w = world()
    w.fake.refuse = true
    w.front() w.run(4)
    w.fake.refuse = false
    w.run(32)
    T.equal(w.count(PLATE), 1) T.equal(w.said("refused"), 0) T.equal(w.hint, S.TEXT.off)
end)

T.test("each plate turns its own room, and a partition moved moves them", function()
    local w = world({ walls = { wall(-5, 4, 5, 4, { { at = 4, width = 1.1, door = door("left") } }) } })
    w.go(1, 2, 1, 4)
    w.run(4)
    T.equal(w.count(PLATE), 3)
    w.go(0.6, 3.3, 0.6, 4) w.run(0.3) w.press() w.run(4)
    T.equal(w.toggles[1], 1)
    w.go(0.6, 4.8, 0.6, 4) w.run(0.3) w.press() w.run(4)
    T.equal(w.toggles[2], 2)
    w.walls, w.version = {}, 2
    w.run(3)
    T.equal(w.count(PLATE), 1)
    w.here = nil w.run(1)
    T.equal(w.count(), 0)
end)

T.test("the key is left to who is nearer, and to who has it", function()
    local w = world()
    w.front() w.run(3)
    w.rival = 0.1 w.run(0.2) T.truthy(w.hint == nil and not w.m:has_key())
    w.rival = 3 w.run(0.2) T.truthy(w.m:has_key())
    w.taken = true w.run(0.1) T.truthy(not w.m:has_key())
    w.taken = false w.h = 0 w.run(0.2) T.equal(w.hint, nil)              -- his back to it
    T.equal(w.m:cost(w.x, w.y, w.z, w.h), nil)
    T.truthy(w.m:cost(w.x, w.y, w.z, math.pi) < 1)
end)

T.test("a large home stays far under what one tick may cost", function()
    local walls = {}
    for i = 1, 12 do walls[i] = wall(-5, 0.6 * i, 5, 0.6 * i, { { at = 1.6, width = 1.1, door = door() }, { at = 5, width = 1.1 } }) end
    local w = world({ walls = walls })
    w.front() w.run(8)
    T.truthy(w.count(PLATE) <= S.MOST)
    T.equal(w.said("ERROR"), 0)
end)

T.test("with the real rooms of vcl_living: each plate turns the lamps of the room it stands in, and only those", function()
    local Living, Lighting, Finish = require("vcl_living"), require("vcl_lighting"), require("vcl_finishes")
    local walls = { wall(-5, 4, 5, 4, { { at = 1.5, width = 1.1, door = door("left") }, { at = 7, width = 1.1, door = door("right") } }), wall(0, 4, 0, 8) }
    local w = world({ walls = walls })
    local kept = {}
    local rooms = Living.rooms({ home = function() return { frame = w.frame, w = 10, d = 8, version = 1 } end, walls = function() return walls end,
        lamps = function(a, b, c) return Lighting.place(a, b, c, Finish.LIGHTS[1]) end, load = function() return nil end, save = function(_, t) kept.t = t return true end })
    -- as in core/vcl.luau
    w.m.o.room = function(id, x, y) local s = rooms:_home(id) if not s or s.todo then return nil end return Living.room_of(s.lamps, s.walls, x, y) end
    w.m.o.level = function(id, room) local s = rooms:_home(id) return s and s.rooms[room] or 1 end
    w.m.o.toggle = function(id, room) return rooms:toggle(id, room) end
    w.go(0, 2, 0, 4)
    for _ = 1, 8 do rooms:tick(0.5) w.run(0.5) end
    T.equal(w.count(PLATE), 5)
    local function lit(x, y) return rooms:level("a", x, y) end
    -- into the room at the back on the left: its plate is beside the door, on the side of the handle
    w.go(-1.9 + 0.2, 4.8, -1.9, 4) w.run(0.3)
    T.equal(w.hint, S.TEXT.off)
    w.press() w.run(4)
    T.equal(lit(-3, 6), 0) T.equal(lit(3, 6), 1) T.equal(lit(0, 2), 1)
    w.front() w.run(0.3) w.press() w.run(4)
    T.equal(lit(-3, 6), 0) T.equal(lit(3, 6), 1) T.equal(lit(0, 2), 0)
    rooms:flush()
    T.truthy(type(kept.t) == "string")
    for _, s in ipairs(rooms:switches("a")) do T.truthy(w.m:serves("a", s.room)) end
end)

T.test("a health that drifts by itself is no blow: the switch still turns", function()
    local w = world() w.front() w.run(3) w.press() w.run(0.5)
    w.hp = w.hp - 1 w.run(4)
    T.equal(#w.toggles, 1) T.truthy(w.pose == nil)
    T.equal(w.said("VCL|SWITCH|STOP|"), 0)
end)

T.test("a clip that raises no hand is not used a second time", function()
    local w = world({ clips = { flat_hand = "low" } })
    w.front() w.run(3) w.press() w.run(4)
    T.equal(#w.toggles, 1) T.equal(w.said("REFUSED|flat_hand|no hand goes out"), 1)
    w.press() w.run(5)
    T.equal(w.started[2], "button") T.equal(#w.toggles, 2)
end)
