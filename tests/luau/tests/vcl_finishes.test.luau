-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Finished rooms: every piece is where it should be. The models' own boxes are turned and moved the way the game
-- does it (yaw, then pitch, then roll), and the inside of the room is looked at point by point: no hole.
local T = require("vise_test")
local Shell = require("vcl_shell")
local Finish = require("vcl_finishes")
local Remote = require("vcl_remote")

local function near(a, b, eps) return math.abs(a - b) <= (eps or 1e-6) end
local FRAME = { x = 0, y = 0, z = 0, heading = 0 }
local P = Finish.PAINT

-- Local point of a piece -> room (the frame above is the world's own: across = x, deep = y).
local function place(it, x, y, z)
    local r, p, h = it.roll or 0, it.pitch or 0, it.heading
    x, z = x * math.cos(r) + z * math.sin(r), -x * math.sin(r) + z * math.cos(r)
    y, z = y * math.cos(p) - z * math.sin(p), y * math.sin(p) + z * math.cos(p)
    x, y = x * math.cos(h) - y * math.sin(h), x * math.sin(h) + y * math.cos(h)
    return it.x + x, it.y + y, it.z + z
end
-- The room point seen from the piece.
local function back(it, X, Y, Z)
    local r, p, h = it.roll or 0, it.pitch or 0, it.heading
    local x, y, z = X - it.x, Y - it.y, Z - it.z
    x, y = x * math.cos(h) + y * math.sin(h), -x * math.sin(h) + y * math.cos(h)
    y, z = y * math.cos(p) + z * math.sin(p), -y * math.sin(p) + z * math.cos(p)
    x, z = x * math.cos(r) - z * math.sin(r), x * math.sin(r) + z * math.cos(r)
    return x, y, z
end
local PAINTED = {}
for _, m in pairs(P.models) do PAINTED[m] = true end
-- The smooth skins of the outer walls and the ceiling (vcl_windows): one plane, with a hole.
local Windows = require("vcl_windows")
local K = Windows.SKIN
for _, m in pairs(K.models) do PAINTED[m] = true end
local SKIN = {}
for _, m in pairs(K.models) do SKIN[m] = true end
local SLAB = {}
for _, m in pairs(Finish.SLABS) do SLAB[m.model] = m end

-- Does the shown face of a painted piece (either side) cover this room point, within a millimetre or so?
local function paint_covers(it, X, Y, Z)
    local x, y, z = back(it, X, Y, Z)
    if SKIN[it.model] then
        return near(x, 0, 0.013) and math.abs(y) <= K.half + 0.001 and math.abs(z) <= K.tall + 0.001
            and not (y > K.y0 and y < K.y1 and z > K.z0 and z < K.z1)
    end
    if not near(math.abs(y), P.half, 0.002) or z < P.low - 0.001 or z > P.top + 0.001 then return false end
    if x >= P.from - 0.001 and x <= P.plain + 0.001 then return true end
    if x >= P.open - 0.001 and x <= P.to then return true end
    return z > P.head and x >= P.from and x <= P.to
end
local function slab_covers(it, X, Y, Z)
    local m = SLAB[it.model]
    local x, y, z = back(it, X, Y, Z)
    local v = { x, y, z }
    for k = 1, 3 do if v[k] < m.lo[k] - 0.002 or v[k] > m.hi[k] + 0.002 then return false end end
    return true
end
local function covered(list, X, Y, Z)
    for _, it in ipairs(list) do
        if PAINTED[it.model] and paint_covers(it, X, Y, Z) or SLAB[it.model] and slab_covers(it, X, Y, Z) then return true end
    end
    return false
end

T.test("painted pieces cover a stretch, alone or shut in", function()
    local free = Finish.paint(0, 8)
    T.truthy(#free == 6, "six pieces for 8 m: " .. #free)
    T.truthy(Finish.paint(0, 2, 0, 2) == nil, "a 2 m wall shut in at both ends cannot be painted")
    for _, len in ipairs({ 4, 4.4, 5, 7.3, 12 }) do
        T.wait(1)
        local list = Finish.paint(0, len, 0, len)
        T.truthy(list ~= nil, "shut in, " .. len)
        for i = 0, math.floor(len * 20) do
            local s, on = i / 20, false
            for _, p in ipairs(list) do
                local from, to = p.at + P.from, p.at + P.plain
                if p.flip then from, to = p.at - P.plain, p.at - P.from end
                T.truthy(p.at + (p.flip and -P.over or P.from) >= -1e-6 and p.at + (p.flip and -P.from or P.over) <= len + 1e-6, "stays inside " .. len)
                if s >= from - 1e-6 and s <= to + 1e-6 then on = true end
            end
            T.truthy(on, "covered at " .. s .. " of " .. len)
        end
    end
end)

T.test("a finished room has no hole: floor, ceiling and the four walls, whatever its size and finish", function()
    for _, case in ipairs({ { 4, 3, "white,oak,white,warm" }, { 8.5, 6.2, "white_stone,travertine,white,neutral" },
        { 10, 9, "white_granite,marble,white,luxury" }, { 6, 7.7, "white_oak,granite,white,modern" }, { 5, 5, "stone,oak,white,warm" } }) do
        local w, d, f = case[1], case[2], Finish.parse(case[3])
        local list, room = Shell.plan(FRAME, w, d, { finish = f })
        T.truthy(near(room.h, 2.78), "lower than a bare room")
        local e = 0.004
        for i = 0, 24 do
            local a = room.lo + e + (w - 2 * e) * i / 24
            local t = e + (d - 2 * e) * i / 24
            for j = 0, 8 do
                T.wait(1)       -- lets the test host breathe: the work of one callback is counted
                local up = 0.02 + 2.75 * j / 8
                T.truthy(covered(list, a, d, up), string.format("%s back wall at %.2f, %.2f", case[3], a, up))
                T.truthy(covered(list, a, 0, up), string.format("%s front wall at %.2f, %.2f", case[3], a, up))
                T.truthy(covered(list, room.lo, t, up), string.format("%s left wall at %.2f, %.2f", case[3], t, up))
                T.truthy(covered(list, room.hi, t, up), string.format("%s right wall at %.2f, %.2f", case[3], t, up))
                local t2 = e + (d - 2 * e) * j / 8
                T.truthy(covered(list, a, t2, 0.012), string.format("%s floor at %.2f, %.2f", case[3], a, t2))
                T.truthy(covered(list, a, t2, room.h), string.format("%s ceiling at %.2f, %.2f", case[3], a, t2))
            end
        end
    end
end)

T.test("nothing of a finished room comes into it, except the door and the lamps", function()
    local w, d = 9, 7
    local list, room = Shell.plan(FRAME, w, d, { finish = Finish.parse("white_stone,travertine,white,warm") })
    for _, it in ipairs(list) do
        local lo, hi
        if SKIN[it.model] then lo, hi = { 0, -K.half, -K.tall }, { 0, K.half, K.tall }
        elseif PAINTED[it.model] then lo, hi = { P.from, -P.half, P.low }, { P.over, P.half, -P.low }
        elseif SLAB[it.model] then lo, hi = SLAB[it.model].lo, SLAB[it.model].hi end
        if lo then
            T.wait(1)
            -- The box, sampled: no point of it in the room's own air (4 mm of play).
            for i = 0, 8 do for j = 0, 1 do for k = 0, 8 do
                local X, Y, Z = place(it, lo[1] + (hi[1] - lo[1]) * i / 8, lo[2] + (hi[2] - lo[2]) * j, lo[3] + (hi[3] - lo[3]) * k / 8)
                local inside = X > room.lo + 0.004 and X < room.hi - 0.004 and Y > 0.004 and Y < d - 0.004 and Z > 0.016 and Z < room.h - 0.004
                T.truthy(not inside, string.format("%s %s at %.2f, %.2f, %.2f", it.kind, it.model, X, Y, Z))
            end end end
        end
    end
end)

T.test("the objects of a room stay in reasonable number", function()
    local list = Shell.plan(FRAME, 10, 9, { finish = Finish.DEFAULT })
    T.truthy(#list < 150, "10 x 9 m: " .. #list .. " pieces")
    list = Shell.plan(FRAME, 25, 25, { finish = Finish.DEFAULT })
    T.truthy(#list < 600, "25 x 25 m: " .. #list .. " pieces")
end)

T.test("without a finish a room is, piece for piece, the bare one", function()
    local a, ra = Shell.plan(FRAME, 8, 7)
    local b, rb = Shell.plan(FRAME, 8, 7, { finish = { walls = "unknown" } })
    T.truthy(#a == #b and ra.h == rb.h and near(ra.h, 3.15), "same count and height")
    for i = 1, #a do T.truthy(a[i].model == b[i].model and a[i].x == b[i].x and a[i].z == b[i].z, "piece " .. i) end
end)

T.test("a finish as text, and in the records of a home", function()
    T.truthy(Finish.text({ walls = "white", light = "warm" }) == "white,-,-,warm", "text")
    T.truthy(Finish.text({ walls = "lava" }) == nil and Finish.text(nil) == nil, "nothing known, nothing written")
    T.truthy(Finish.parse("white,-,-,warm").floor == nil and Finish.parse("white,-,-,warm").light == "warm", "and back")
    T.truthy(Finish.parse("a,b") == nil and Finish.parse(12) == nil, "bad text")
    for _, l in ipairs(Finish.LOOKS) do T.truthy(Finish.text(l.finish) and #Finish.text(l.finish) > 10 and not Finish.text(l.finish):find("-"), l.id) end

    local list = {}
    local h = Remote.create(list, { x = 1, y = 2, z = 30, heading = 1 }, { w = 8, d = 7, finish = Finish.DEFAULT })
    local def = Remote.definition(h)
    T.truthy(near(def.levels[1].height, 2.78), "the property knows its ceiling")
    local kept = Remote.unpack(h.n, Remote.pack(h))
    T.truthy(Finish.text(kept.finish) == Finish.text(Finish.DEFAULT), "kept with the save")
    local again = Remote.read(Remote.write(list))
    T.truthy(Finish.text(again[1].finish) == Finish.text(Finish.DEFAULT), "kept in the list")
    Remote.refinish(list, h.n, nil)
    T.truthy(string.sub(Remote.pack(h), 1, 2) == "1|" and near(Remote.definition(h).levels[1].height, 3.15), "a bare home keeps the first form")
end)

-- Finished partitions ------------------------------------------------------------------------------------------
local A = require("vcl_architect")
local ROOM = { w = 10, d = 8 }
-- What is drawn of a wall (the panels that only make it solid: vcl_solid_walls.test.luau).
local function drawn(w, room)
    local out = {}
    for _, p in ipairs(A.expand(w, room)) do if not p.hidden then out[#out + 1] = p end end
    return out
end
local function panels(w, room)
    local out = {}
    for i, p in ipairs(drawn(w, room)) do
        out[i] = { model = p.model, x = p.x, y = p.y, z = p.z, heading = math.rad(p.angle) }
    end
    return out
end
-- What a painted wall shows at s metres along it, on its left face: "wall", "door" or "nothing".
local function shows(list, w, s, up)
    local L = A.length(w)
    local ux, uy = (w.x2 - w.x1) / L, (w.y2 - w.y1) / L
    local solid = false
    for _, side in ipairs({ -1, 1 }) do
        local n = side * P.half
        for _, it in ipairs(list) do
            if PAINTED[it.model] and paint_covers(it, w.x1 + ux * s - uy * n, w.y1 + uy * s + ux * n, up) then solid = true end
        end
    end
    return solid
end

T.test("a painted partition: whole, with a real doorway and its lintel, and nothing out of its ends", function()
    for _, c in ipairs({
        { { x1 = -5, y1 = 4, x2 = 5, y2 = 4 }, 2, 1.2 },            -- wall to wall, a door
        { { x1 = -5, y1 = 4, x2 = 3.5, y2 = 4 }, 3, 1.1 },          -- one end in the air
        { { x1 = 0, y1 = 0, x2 = 0, y2 = 8 }, 5.5, 1.3 },
        { { x1 = -2, y1 = 3, x2 = 4, y2 = 3 } },                    -- both ends in the air, no door
        { { x1 = 1, y1 = 8, x2 = 1, y2 = 6 } },                     -- short, from the back wall
    }) do
        T.wait(1)
        local w = c[1]
        w.z, w.style, w.openings = 0, "h", c[2] and { { at = c[2], width = c[3] } } or {}
        local list = panels(w, ROOM)
        local L = A.length(w)
        for _, p in ipairs(list) do T.truthy(PAINTED[p.model], "painted all along: " .. p.model) end
        local mid = c[2] and c[2] + c[3] / 2
        for k = 1, 59 do
            local s = L * k / 60
            local door = mid and math.abs(s - mid) < P.doorway / 2 - 0.02
            local edge = mid and math.abs(math.abs(s - mid) - P.doorway / 2) <= 0.03
            if not edge then
                T.truthy(shows(list, w, s, 1) == not door, string.format("at %.2f of %.1f m, door at %s", s, L, tostring(mid)))
                T.truthy(shows(list, w, s, 2.6), string.format("whole above the door at %.2f", s))
            end
        end
        -- What sticks out only does so through an outer wall.
        local ux, uy = (w.x2 - w.x1) / L, (w.y2 - w.y1) / L
        for _, p in ipairs(list) do for _, x in ipairs({ P.from, P.over }) do
            local X, Y = place(p, x, 0, 0)
            local s = (X - w.x1) * ux + (Y - w.y1) * uy
            local inside = X > -ROOM.w / 2 + 0.01 and X < ROOM.w / 2 - 0.01 and Y > 0.01 and Y < ROOM.d - 0.01
            if s < -0.03 or s > L + 0.03 then T.truthy(not inside, string.format("sticks out into the room at %.2f, %.2f", X, Y)) end
        end end
    end
end)

T.test("a painted partition too short for the painted pieces is made of slats or stone, never left out", function()
    local list = A.expand({ x1 = 0, y1 = 3, x2 = 2.5, y2 = 3, z = 0, style = "h", openings = {} }, ROOM)
    T.truthy(#list >= 2 and list[1].model:find("slats", 1, true), "slats")
    list = A.expand({ x1 = 0, y1 = 3, x2 = 1.5, y2 = 3, z = 0, style = "h", openings = {} }, ROOM)
    T.truthy(#list >= 2 and list[1].model:find("marble", 1, true), "stone")
end)

T.test("stone, wood, slats and glass partitions cover their runs, both sides, with a frame at the opening", function()
    for _, letter in ipairs({ "i", "j", "k", "l", "m" }) do
        local w = { x1 = -2, y1 = 1, x2 = 4.4, y2 = 1, z = 0, style = letter, openings = { { at = 3, width = 1.2 } } }
        T.truthy(A.check(w), letter)
        local list, frame, lo, hi = drawn(w, ROOM), 0, 9, -9
        for _, p in ipairs(list) do
            if p.model:find("doorframe", 1, true) then frame = frame + 1 end
            T.truthy(near(p.y, 1, 0.11), letter .. " stays on the wall: " .. p.y)
        end
        T.truthy(frame == 1, letter .. " has its frame")
        T.truthy(#list <= 13, letter .. " pieces: " .. #list)
    end
end)

T.test("the styles of before are laid out as before", function()
    local w = { x1 = 0, y1 = 0, x2 = 7, y2 = 0, z = 0, style = "b", openings = { { at = 3, width = 1 } } }
    local a, b = A.expand(w), A.expand(w, ROOM)
    T.truthy(#a == #b and #a == 2, "same panels: " .. #a)
    T.truthy(a[1].model == "prefab_am_wall_partition_02b", a[1].model)
end)

T.test("a project carries what the room is made of, both ways", function()
    local Project = require("vcl_project")
    local frame = { x = 0, y = 0, z = 0, heading = 0 }
    local p = Project.build({ id = "remote.1", frame = frame, items = {}, finish = Finish.DEFAULT })
    T.truthy(Project.check(p), "a good project")
    T.truthy(Finish.text(Project.finish(p)) == Finish.text(Finish.DEFAULT), "read back")
    T.truthy(Project.build({ id = "a", frame = frame, items = {} }).finish == nil, "nothing said, nothing written")
    p.finish = { walls = "lava", floor = 12, light = "warm" }
    T.truthy(Project.check(p) and Finish.text(Project.finish(p)) == "-,-,-,warm", "what is not known is passed over")
    p.finish = "white"
    T.truthy(Project.check(p) and Project.finish(p) == nil, "bad finish")
    local Link = require("vcl_studio_link")
    local box = { inbox = { ["remote.1"] = p } }
    p.finish = { walls = "sage" }
    local given
    local res = Link.import({ exchange = { read = function() return box end, write = function() return true end }, id = "remote.1", frame = frame,
        interiors = { list = function() return {} end, set_items = function(_, _, list) return #list, 0 end },
        refinish = function(f) given = f return true end })
    T.truthy(res and res.finish == true and given.walls == "sage", "given to the home at the import")
end)

-- How far above its lowest point the game reports a model.
local function lift_of(m)
    return Finish.lift(m)
end

-- As the game answers: the NEAREST object of that model within r metres.
local function nearest(w, m, x, y, z, r)
    local best, d = nil, r * r
    for id, o in pairs(w.objects) do
        local e = (o.x - x) ^ 2 + (o.y - y) ^ 2 + (o.z - z) ^ 2
        if o.m == m and e <= d then best, d = id, e end
    end
    return best
end

T.test("a room refitted while its owner stands in it: held in the dark, on his feet again, never without a floor", function()
    local Runtime = require("vcl_remote_runtime")
    local list = {}
    local h = Remote.create(list, { x = 0, y = 0, z = 10, heading = 0 }, { w = 5, d = 5, finish = Finish.DEFAULT })
    local w = { clock = 0, objects = {}, n = 0, me = { x = 0, y = 0, z = 10, h = 0 }, held = false, curtain = 0, logs = {} }
    local row = { id = Remote.id(h), home = h, name = "x", may = true, verb = "Enter" }
    local press = false
    local rt = Runtime.new({
        homes = function() return { row } end, pressed = function() local p = press press = false return p end,
        curtain = function(a) w.curtain = a end, log = function(s) w.logs[#w.logs + 1] = s end,
        travel = { where = function() return w.me.x, w.me.y, w.me.z, w.me.h end, move = function(x, y, z, hd) w.me = { x = x, y = y, z = z, h = hd } end,
            hold = function(on) w.held = on end, collide = function() end, settled = function() return true end },
        props = {
            valid = function() return true end,
            -- As the game does: a new object stands on its lowest point.
            request = function(m, x, y, z) w.n = w.n + 1 w.objects[w.n] = { m = m, x = x, y = y, z = z + lift_of(m) } return true end,
            find = function(m, x, y, z, r) return nearest(w, m, x, y, z, r) end,
            place = function(e, x, y, z) local o = w.objects[e] o.x, o.y, o.z = x, y, z end, freeze = function() end, light = function() end,
            exists = function(e) return w.objects[e] ~= nil end, delete = function(e) w.objects[e] = nil end,
            ray = function(x, y, z) return x, y, Remote.floor(h) end,
        } })
    local function run(sec) for k = 1, sec * 20 do
        if k % 5 == 0 then T.wait(1) end
        rt:tick(0.05)
        local floor = false
        for _, o in pairs(w.objects) do if o.m == Shell.FLOOR.name then floor = true end end
        if rt.inside then T.truthy(floor or w.held, "never free without a floor") end
    end end
    run(2)
    press = true
    run(2)
    T.truthy(rt.inside == row.id and not w.held, "inside")
    local before = w.objects[1]
    Remote.refinish(list, h.n, Finish.LOOKS[2].finish)
    run(5)
    T.truthy(rt.inside == row.id and not w.held and w.curtain == 0, "still inside, free, in the light")
    local oak, stone = 0, 0
    for _, o in pairs(w.objects) do
        if o.m == Finish.SLABS.oak.model then oak = oak + 1 elseif o.m == Finish.SLABS.travertine.model then stone = stone + 1 end
    end
    T.truthy(oak == 0 and stone > 0, "the old floor is gone, the new one is there: " .. oak .. ", " .. stone)
    -- Another light on the same lamps: nothing is made again, the lamps change where they hang.
    local made, x0 = w.n, w.me.x
    local lit = {}
    rt.o.props.glow = function(e, i) lit[e] = i end
    local f = Finish.clean(h.finish)
    f.light = "off"
    Remote.refinish(list, h.n, f)
    run(1)
    local lamps = 0
    local is = {}
    for _, m in pairs(Finish.LAMPS) do is[m.model] = true end
    for _, o in pairs(w.objects) do if is[o.m] then lamps = lamps + 1 end end
    local n = 0
    for _, i in pairs(lit) do n = n + 1 T.truthy(i == 0, "off") end
    T.truthy(w.n == made and n == lamps and n > 0 and w.me.x == x0 and not w.held, "switched off without a refit: " .. n .. " of " .. lamps)
end)

local Lamps = require("vcl_room_lamps")
local function seg(x1, y1, x2, y2) return { x1 = x1, y1 = y1, x2 = x2, y2 = y2, z = 0, style = "h", openings = {} } end

T.test("lamps by room: every room is lit, none hangs through a wall, small rooms get a small one", function()
    T.truthy(Lamps.place(10, 8, {}) == nil and Lamps.place(10, 8, nil) == nil, "no partition: the even grid")
    -- 11 x 8.5 m: living room in front, two bedrooms and a 2 x 3 m bathroom behind, a 0.9 m wide cupboard
    local walls = { seg(-5.5, 5, 5.5, 5), seg(-1.5, 5, -1.5, 8.5), seg(0.5, 5, 0.5, 8.5), seg(4.6, 5, 4.6, 8.5) }
    local list = Lamps.place(11, 8.5, walls)
    local rooms = { living = 0, left = 0, bath = 0, right = 0, cupboard = 0 }
    for _, l in ipairs(list) do
        local x, y = l[1], l[2]
        local r = y < 5 and "living" or x < -1.5 and "left" or x < 0.5 and "bath" or x < 4.6 and "right" or "cupboard"
        rooms[r] = rooms[r] + 1
        local near = math.min(x + 5.5, 5.5 - x, y, 8.5 - y)
        for _, w in ipairs(walls) do
            local dx, dy = w.x2 - w.x1, w.y2 - w.y1
            local t = math.max(0, math.min(1, ((x - w.x1) * dx + (y - w.y1) * dy) / (dx * dx + dy * dy)))
            near = math.min(near, math.sqrt((x - w.x1 - dx * t) ^ 2 + (y - w.y1 - dy * t) ^ 2))
        end
        T.truthy(near >= (l.small and 0.25 or 0.6), string.format("clear of the walls: %.2f at %.2f %.2f", near, x, y))
    end
    T.truthy(rooms.living >= 3 and rooms.left == 1 and rooms.bath == 1 and rooms.right == 1 and rooms.cupboard == 1,
        string.format("%d %d %d %d %d", rooms.living, rooms.left, rooms.bath, rooms.right, rooms.cupboard))
    T.wait(1)
    -- the largest home, cut in many rooms, still fits in one tick
    local many = {}
    for i = 1, 4 do many[#many + 1] = seg(-12.5, i * 5, 12.5, i * 5) many[#many + 1] = seg(-12.5 + i * 5, 0, -12.5 + i * 5, 25) end
    local big = Lamps.place(25, 25, many)
    T.truthy(#big == Lamps.MOST, "never more than the limit: " .. #big)
end)

T.test("partitions brought in while the owner is there: the lamps move to their rooms, nothing else is made again", function()
    local Runtime = require("vcl_remote_runtime")
    local list = {}
    local h = Remote.create(list, { x = 0, y = 0, z = 10, heading = 0 }, { w = 8, d = 7, finish = Finish.DEFAULT })
    local w = { objects = {}, n = 0, me = { x = 0, y = 0, z = 10, h = 0 }, held = false }
    local walls, version = nil, 0
    local row = { id = Remote.id(h), home = h, name = "x", may = true, verb = "Enter" }
    local press = false
    local rt = Runtime.new({
        homes = function() return { row } end, pressed = function() local p = press press = false return p end,
        curtain = function() end, log = function() end, walls = function() return walls, version end,
        travel = { where = function() return w.me.x, w.me.y, w.me.z, w.me.h end, move = function(x, y, z, hd) w.me = { x = x, y = y, z = z, h = hd } end,
            hold = function(on) w.held = on end, collide = function() end, settled = function() return true end },
        props = {
            valid = function() return true end,
            request = function(m, x, y, z) w.n = w.n + 1 w.objects[w.n] = { m = m, x = x, y = y, z = z + lift_of(m) } return true end,
            find = function(m, x, y, z, r) return nearest(w, m, x, y, z, r) end,
            place = function(e, x, y, z) local o = w.objects[e] o.x, o.y, o.z = x, y, z end, freeze = function() end, light = function() end,
            exists = function(e) return w.objects[e] ~= nil end, delete = function(e) w.objects[e] = nil end, glow = function() end,
            ray = function(x, y, z) return x, y, Remote.floor(h) end,
        } })
    local function run(sec) for k = 1, sec * 20 do if k % 4 == 0 then T.wait(1) end rt:tick(0.05) end end
    local function count() local n, big, small = 0, 0, 0
        for _, o in pairs(w.objects) do n = n + 1
            if o.m == Finish.LAMPS.flat.model then small = small + 1 end
            for _, m in pairs(Finish.LAMPS) do if o.m == m.model and m ~= Finish.LAMPS.flat then big = big + 1 end end
        end
        return n, big, small end
    run(2) press = true run(2)
    T.truthy(rt.inside == row.id and not w.held, "inside")
    local n0, big0 = count()
    local made = w.n
    walls, version = { seg(-4, 4.5, 4, 4.5), seg(-2.7, 4.5, -2.7, 7) }, 1
    run(3)
    local n1, big1, small1 = count()
    T.truthy(small1 == 1 and big1 >= 2, "a small lamp in the bathroom: " .. big1 .. ", " .. small1)
    T.truthy(n1 - big1 - small1 == n0 - big0, "the rest of the room was not touched")
    T.truthy(w.n - made <= big1 + small1 and not w.held, "only lamps were asked for: " .. (w.n - made))
    T.truthy(rt:_whole(row.id) == true, "the room is whole")
    walls, version = nil, 2
    run(3)
    local n2, big2, small2 = count()
    T.truthy(n2 == n0 and big2 == big0 and small2 == 0, "back to the grid")
end)

-- Trim: skirting boards and cornices ---------------------------------------------------------------------------
local function boards(list)
    local out, rest = {}, {}
    for _, it in ipairs(list) do
        if it.kind == "trim" then out[#out + 1] = it else rest[#rest + 1] = it end
    end
    return out, rest
end
-- The box of a board in the room: { x0, x1, y0, y1, z0, z1 }.
local function box_of(it)
    local m = Finish.BOARDS.wood
    local x0, y0, z0 = place(it, m.lo[1], m.lo[2], m.lo[3])
    local x1, y1, z1 = place(it, m.hi[1], m.hi[2], m.hi[3])
    return { math.min(x0, x1), math.max(x0, x1), math.min(y0, y1), math.max(y0, y1), math.min(z0, z1), math.max(z0, z1) }
end

T.test("the trim as text: nothing for the homes of before, a sixth field for the others", function()
    for _, text in ipairs({ "white,oak,white,warm", "white,-,-,warm", "-,-,-,-,b0.00wc", "white,oak,white,warm,b-2.00wc;b2.00wc" }) do
        T.equal(Finish.text(Finish.parse(text)), text)
        T.equal(Finish.parse(text).trim, nil)
    end
    for _, text in ipairs({ "white,oak,white,warm,,wood", "white,oak,white,warm,b-2.00wc;b2.00wc,wood_cornice" }) do
        T.equal(Finish.text(Finish.parse(text)), text)
    end
    T.equal(Finish.parse("white,oak,white,warm,b0.00wc,wood").windows, "b0.00wc")
    T.equal(Finish.parse("white,oak,white,warm,b0.00wc,wood").trim, "wood")
    T.equal(Finish.text({ walls = "white", trim = "none" }), "white,-,-,-")
    T.equal(Finish.text({ walls = "white", trim = "gold" }), "white,-,-,-")
    T.equal(Finish.text(Finish.parse("white,oak,white,warm,b0.00wc,gold")), "white,oak,white,warm,b0.00wc")
    T.equal(Finish.text({ trim = "wood" }), nil)
    T.equal(#Finish.KINDS, 4)
    for _, t in ipairs(Finish.TRIMS) do if t.id ~= "none" then T.equal(t.seen, true) end end         -- in game, 26 Dec 2026
    local list = {}
    local h = Remote.create(list, { x = 1, y = 2, z = 30, heading = 1 }, { w = 8, d = 7, finish = Finish.parse("white,oak,white,warm,b0.00wc,wood") })
    T.equal(Finish.text(Remote.unpack(h.n, Remote.pack(h)).finish), "white,oak,white,warm,b0.00wc,wood")
    T.equal(Finish.text(Remote.read(Remote.write(list))[1].finish), "white,oak,white,warm,b0.00wc,wood")
end)

T.test("a room with trim is the same room with boards added, few of them", function()
    for _, windows in ipairs({ "", ",b-2.90wc;b2.90wc" }) do
        local without = Shell.plan(FRAME, 11.5, 8.5, { finish = Finish.parse("white,oak,white,warm" .. windows) })
        for _, c in ipairs({ { "wood", 14 }, { "wood_cornice", 28 } }) do
            T.wait(1)
            local list = Shell.plan(FRAME, 11.5, 8.5, { finish = Finish.parse("white,oak,white,warm" .. (windows == "" and "," or windows) .. "," .. c[1]) })
            local trim, rest = boards(list)
            T.equal(#trim, c[2])
            T.equal(#rest, #without)
            for i, p in ipairs(rest) do T.truthy(p.model == without[i].model and p.x == without[i].x and p.y == without[i].y and p.z == without[i].z, "piece " .. i) end
        end
    end
    -- nothing to stand on in a room with bare walls
    T.equal(#boards(Shell.plan(FRAME, 8, 7, { finish = { floor = "oak", trim = "wood" } })), 0)
end)

-- Along a wall, is there a board at s, foot or top? name: "f", "r", "b", "l".
local function board_at(trim, w, d, name, s, up)
    local e = 0.015
    local X, Y = s - w / 2, e
    if name == "r" then X, Y = w / 2 - e, s elseif name == "b" then X, Y = w / 2 - s, d - e elseif name == "l" then X, Y = -w / 2 + e, d - s end
    for _, it in ipairs(trim) do
        local b = box_of(it)
        if X >= b[1] - 1e-6 and X <= b[2] + 1e-6 and Y >= b[3] - 1e-6 and Y <= b[4] + 1e-6 and up >= b[5] and up <= b[6] then return true end
    end
    return false
end

T.test("the boards follow the walls with no gap, and stop at the door and at what is glazed to the floor", function()
    local w, d = 11.5, 8.5
    for _, c in ipairs({ { "", {} }, { "b0.00bn;r4.25wc", { b = { 5.75 - 2.015, 5.75 + 2.015, true } } },
        { "b0.00g1n", { b = { 4.25, 7.25, true } } }, { "b-2.75g2n;l5.50g2n", { b = { 5.5, 11.5, true }, l = { 0, 6, true } } } }) do
        local list = Shell.plan(FRAME, w, d, { finish = Finish.parse("white,oak,white,warm," .. c[1] .. ",wood_cornice") })
        local trim = boards(list)
        T.truthy(#trim > 0, "boards")
        for _, name in ipairs({ "f", "r", "b", "l" }) do
            local len = (name == "f" or name == "b") and w or d
            local hole = c[2][name]
            for i = 0, 100 do
                if i % 10 == 0 then T.wait(1) end
                local s = 0.03 + (len - 0.06) * i / 100
                local glass = hole and s > hole[1] + 0.005 and s < hole[2] - 0.005
                local beside = hole and not glass and (s > hole[1] - 0.005 and s < hole[2] + 0.005)
                local door = name == "f" and math.abs(s - w / 2) < 0.6
                if not beside then
                    T.equal(board_at(trim, w, d, name, s, 0.05), not glass and not door)
                    T.equal(board_at(trim, w, d, name, s, 2.73), not glass)
                end
            end
        end
    end
end)

T.test("no board in front of an opening, none out of a glazed corner, no two faces in the same plane", function()
    for _, c in ipairs({ { 11.5, 8.5, "b-2.90wc;b2.90wv" }, { 5, 4.5, "" }, { 6, 5, "b0.00wc;l1.50g1n" }, { 7.5, 6, "r1.50g1n;b0.00bn" }, { 12, 9, "b-4.50g1n;b0.00g1n;l1.60wr" } }) do
        T.wait(1)
        local w, d = c[1], c[2]
        local trim = boards(Shell.plan(FRAME, w, d, { finish = Finish.parse("white,oak,white,warm," .. c[3] .. ",wood_cornice") }))
        local open = Windows.by_edge(Windows.fit(c[3], w, d), w, d)
        for i, it in ipairs(trim) do
            T.equal(it.model, "prop_am_tilable_wood_02a")
            local b = box_of(it)
            T.truthy(b[6] < 0.13 or b[5] > 2.6, "at the foot or at the ceiling")
            -- the face stands in the room, clear of the wall and of the pier of stone (7 mm), and never far from it
            local n = b[2] - b[1] > 1 and math.min(b[4], d - b[3]) or math.min(b[2] + w / 2, w / 2 - b[1])
            T.truthy(n > 0.015 and n < 0.04, "face at " .. n)
            for name, list in pairs(open) do for _, o in ipairs(list) do
                local flat = b[2] - b[1] > 1
                local on_it = name == "front" and flat and b[3] < 1 or name == "back" and flat and b[4] > d - 1
                    or name == "left" and not flat and b[1] < 0 or name == "right" and not flat and b[2] > 0
                if on_it then
                    local s0, s1 = b[1] + w / 2, b[2] + w / 2
                    if name == "back" then s0, s1 = w / 2 - b[2], w / 2 - b[1] elseif name == "right" then s0, s1 = b[3], b[4] elseif name == "left" then s0, s1 = d - b[4], d - b[3] end
                    if o.kind ~= "w" then T.truthy(s1 <= o.a + 1e-6 or s0 >= o.b - 1e-6, c[3] .. ": a board across " .. name) end
                end
                -- seen through the glass of the next wall: nothing may stick out beside it
                if o.kind ~= "w" and (name == "left" or name == "right") and flat then
                    -- the right wall is walked from the front to the back, the left one the other way
                    local corner = (b[3] < 1) == (name == "right") and o.a or d - o.b
                    if corner < 3 then T.truthy(name == "left" and b[1] >= -w / 2 - 1e-6 or name == "right" and b[2] <= w / 2 + 1e-6, c[3] .. ": sticks out") end
                end
            end end
            -- two boards that meet or overlap never share a face
            for j = 1, i - 1 do
                local q = box_of(trim[j])
                local meet = true
                for k = 1, 5, 2 do if b[k] >= q[k + 1] or q[k] >= b[k + 1] then meet = false end end
                if meet then
                    T.truthy(math.abs(b[6] - q[6]) > 0.001 and math.abs(b[5] - q[5]) > 0.001, "tops apart")
                    if (b[2] - b[1] > 1) == (q[2] - q[1] > 1) then
                        T.truthy(math.abs(b[1] - q[1]) > 0.001 and math.abs(b[3] - q[3]) > 0.001, "faces apart")
                    end
                end
            end
        end
    end
end)

T.test("too many pieces: the trim goes first, before the ceiling and the floor", function()
    local seen = {}
    for size = 10, 25 do
        T.wait(1)
        local with, room = Shell.plan(FRAME, size, size, { finish = Finish.parse("white,oak,white,warm,,wood_cornice") })
        local without, bare = Shell.plan(FRAME, size, size, { finish = Finish.parse("white,oak,white,warm") })
        if room.plain then
            T.equal(string.sub(room.plain, 1, 4), "trim")
            T.equal(#boards(with), 0)
            T.equal(#with, #without)
            T.equal(room.plain, bare.plain and "trim and " .. bare.plain or "trim")
            seen[bare.plain and "more" or "trim"] = true
        else
            T.truthy(#with <= Shell.MOST and #boards(with) > 0, "kept")
            seen.kept = true
        end
    end
    T.truthy(seen.kept and seen.trim and seen.more, "all three met")
end)

T.test("the menu: a trim is offered where walls are finished, and stays when something else is chosen", function()
    local Menu = require("vcl_menu")
    local UI = { action = function(l, f) return { label = l, run = f } end, submenu = function(l, m) return { label = l, menu = m } end, menu = function(t, r) return { title = t, rows = r } end }
    local now, set
    local looks = { get = function() return now end, set = function(_, f) set = f return true end, size = function() return 9, 7 end }
    local function row(start)
        for _, r in ipairs(Menu.looks_page(UI, { id = "remote.1", name = "x" }, looks, function() end).rows) do
            if string.sub(r.label, 1, #start) == start then return r end
        end
    end
    now = Finish.parse("white,oak,white,warm")
    T.equal(row("Trim").label, "Trim: None")
    T.equal(row("Trim").menu.rows[1].label, "None (current)")
    row("Trim").menu.rows[2].run()
    T.equal(Finish.text(set), "white,oak,white,warm,,wood")
    now = Finish.clean(set)
    T.equal(row("Trim").label, "Trim: Wood skirting")
    T.equal(row("Look: Modern").label, "Look: Modern (current)")
    row("Look: Coastal").run()
    T.equal(Finish.clean(set).trim, "wood")
    row("Floor").menu.rows[2].run()
    T.equal(Finish.text(set), "white,travertine,white,warm,,wood")
    row("Windows").menu.rows[2].run()
    T.equal(Finish.clean(set).trim, "wood")
    row("Trim").menu.rows[1].run()
    T.equal(Finish.text(set), "white,oak,white,warm")
    now = nil
    T.equal(row("Trim"), nil)
    row("Look: Modern").run()
    T.equal(Finish.text(set), "white,oak,white,warm")
end)

T.test("another trim builds the room again; a board that does not come leaves the room whole", function()
    local Runtime = require("vcl_remote_runtime")
    T.truthy(Runtime.DRESS.trim, "only dresses the room")
    local list = {}
    local h = Remote.create(list, { x = 0, y = 0, z = 10, heading = 0 }, { w = 5, d = 5, finish = Finish.DEFAULT })
    local objects, n, me, press = {}, 0, { x = 0, y = 0, z = 10, h = 0 }, false
    local row = { id = Remote.id(h), home = h, name = "x", may = true, verb = "Enter" }
    local rt = Runtime.new({
        homes = function() return { row } end, pressed = function() local p = press press = false return p end, curtain = function() end, log = function() end,
        travel = { where = function() return me.x, me.y, me.z, me.h end, move = function(x, y, z, hd) me = { x = x, y = y, z = z, h = hd } end,
            hold = function() end, collide = function() end, settled = function() return true end },
        props = { valid = function() return true end, freeze = function() end, light = function() end, glow = function() end,
            request = function(m, x, y, z) n = n + 1 objects[n] = { m = m, x = x, y = y, z = z + Finish.lift(m) } return true end,
            find = function(m, x, y, z, r) return nearest({ objects = objects }, m, x, y, z, r) end,
            place = function(e, x, y, z) local o = objects[e] o.x, o.y, o.z = x, y, z end,
            exists = function(e) return objects[e] ~= nil end, delete = function(e) objects[e] = nil end,
            ray = function(x, y) return x, y, Remote.floor(h) end } })
    local function run(sec) for k = 1, sec * 20 do if k % 5 == 0 then T.wait(1) end rt:tick(0.05) end end
    local function count() local c = 0 for _, o in pairs(objects) do if o.m == Finish.BOARDS.wood.model then c = c + 1 end end return c end
    run(2) press = true run(2)
    T.equal(rt.inside, row.id)
    T.equal(count(), 0)
    local f = Finish.clean(h.finish)
    f.trim = "wood"
    Remote.refinish(list, h.n, f)
    run(5)
    T.equal(count(), #boards(Shell.plan(FRAME, 5, 5, { finish = f })))
    T.truthy(count() > 0 and rt.inside == row.id and rt:_whole(row.id), "built again, whole")
end)
