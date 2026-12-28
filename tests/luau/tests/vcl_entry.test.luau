-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The way in through a door that opens: the doors, the room with its vestibule, and the whole passage in a simulated
-- world where the gesture walks the player as it was measured in game.
local T = require("vise_test")
local Shell = require("vcl_shell")
local Remote = require("vcl_remote")
local Runtime = require("vcl_remote_runtime")
local Entry = require("vcl_entry")
local Finish = require("vcl_finishes")

local function near(a, b, eps) return math.abs(a - b) <= (eps or 1e-6) end
local LEAF = "mint_door_41x_1m_xx_b"
local FINISH = { walls = "white", floor = "marble", ceiling = "white", light = "luxury" }

T.test("a leaf of the map becomes a door to walk through, whichever side he stands on", function()
    -- A leaf along +x (heading 0), hinge at 10, 20. He stands south of it (y smaller) and goes north.
    local d = Entry.of_leaf(10, 20, 5, 0, 1.1, 10.6, 19)
    T.truthy(near(Entry.delta(d.h, 0), 0) and d.side == 1, "towards the north, handle on his right: " .. d.h .. " " .. d.side)
    local a, l = Entry.from(d, 10.7, 19)
    T.truthy(near(a, 1) and near(l, 0.7), "one metre before it, 0.70 m from the hinge")
    local x, y = Entry.at(d, a, l)
    T.truthy(near(x, 10.7) and near(y, 19), "and back")
    -- From the other side: towards the south, handle on his left.
    local r = Entry.of_leaf(10, 20, 5, 0, 1.1, 10.6, 21)
    T.truthy(near(math.abs(Entry.delta(r.h, math.pi)), 0) and r.side == -1, "from behind")
    local b, m = Entry.from(r, 10.7, 21)
    T.truthy(near(b, 1) and near(m, 0.7), "same place, seen from there")
    -- A narrower leaf: the handle stays where the hand goes.
    local n = Entry.of_leaf(10, 20, 5, 0, 1.0, 10.6, 19)
    local hx = Entry.at(n, 0, Entry.HANDLE)
    T.truthy(near(hx, 10.9), "handle 10 cm from the free edge: " .. hx)
end)

T.test("names of leaves: width, and the twin the room gets", function()
    T.truthy(near(Entry.width("mint_door_41x_1m_xx_b"), 1.0) and near(Entry.width("mint_door_36x_1m1_xx_b"), 1.1)
        and near(Entry.width("mint_door_20b_m825_xx_b"), 0.825), "widths")
    T.truthy(Entry.twins(LEAF)[1] == "mint_door_41a_1m1_xx_b", "the leaf that opens, 1.10 m wide: " .. Entry.twins(LEAF)[1])
    T.truthy(Entry.twins("mint_door_36x_1m1_ut_b")[1] == "mint_door_36a_1m1_ut_b", "its own finish first")
    T.truthy(Entry.twins(nil)[1] == Entry.LEAF and Entry.twins("something")[1] == Entry.LEAF, "the usual one otherwise")
    for _, n in ipairs(Entry.KNOWN) do T.truthy(Entry.width(Entry.PREFIX .. n) ~= nil, "width of " .. n) end
end)

T.test("a finished room with a door that opens: nothing stands in the doorway, the vestibule is closed", function()
    local frame = { x = 0, y = 0, z = 0, heading = 0 }
    for _, walls in ipairs({ "white", "white_granite", "sage" }) do
        for _, size in ipairs({ { 3, 3 }, { 6.5, 6 }, { 10, 8 }, { 25, 6 } }) do
            T.wait(1)          -- the test host counts the work of one callback
            local f = { walls = walls, floor = "marble", ceiling = "white", light = "luxury" }
            local plain = Shell.whole(frame, size[1], size[2], { finish = f })
            local list, room = Shell.whole(frame, size[1], size[2], { finish = f, entry = { model = "leaf", side = 1 } })
            local leaf, halls, solid = nil, 0, 0
            for _, p in ipairs(list) do
                if p.kind == "leaf" then leaf = p end
                if p.kind == "hall_lamp" then halls = halls + 1 end
                -- Solid slabs and panels along the front wall: none reaches into the hole.
                if (p.kind == "solid" or p.model == "prefab_am_wall_partition_02a" or p.model == "prefab_am_wall_partition_01b")
                    and p.y > -0.5 and p.y < 0.1 and math.abs(math.sin(p.heading)) < 0.01 then
                    local half = p.kind == "solid" and 2.5 or p.model == "prefab_am_wall_partition_02a" and 1.5 or 0.75
                    T.truthy(p.x - half >= 0.6 or p.x + half <= -0.6, walls .. " " .. size[1] .. ": " .. p.model .. " at " .. p.x)
                    solid = solid + 1
                end
            end
            T.truthy(leaf and near(leaf.x, -0.55) and near(leaf.y, 0) and leaf.opens == 1, "the leaf on its hinge")
            T.truthy(halls == 1 and solid >= 4, "a lamp in the vestibule, walls on both sides: " .. solid)
            T.wait(1)
            T.truthy(#list - #plain <= 26, "not many more pieces: " .. #list .. " for " .. #plain)
            T.truthy(room.lamps == select(2, Shell.whole(frame, size[1], size[2], { finish = f })).lamps, "the same lamps in the room")
        end
    end
    local list = Shell.whole(frame, 8, 6, { finish = FINISH, entry = { model = "leaf", side = -1 } })
    for _, p in ipairs(list) do if p.kind == "leaf" then T.truthy(near(p.x, 0.55) and p.opens == -1, "handle on the left: hinge on the right") end end
end)

-- The world -------------------------------------------------------------------------------------------------------
local HEAD = 2.7909
local DOOR = { x = -1110.698, y = -1477.951, z = 2.03 }     -- hinge of the street door
local function world(opts)
    opts = opts or {}
    local w = { objects = {}, next = 1, clock = 0, logs = {}, events = {}, notes = {}, held = false, curtain = 0, darkest = 0, press = false,
        view = nil, views = {}, plays = 0, moves = 0, shifts = 0, heard = {}, stops = 0, deaf = opts.deaf, door = opts.door ~= false }
    -- The leaf of the street goes from its hinge to his right.
    w.street = { h = HEAD, x = DOOR.x, y = DOOR.y }
    local d = Entry.of_leaf(DOOR.x, DOOR.y, DOOR.z, HEAD, 1.0, DOOR.x + math.sin(HEAD), DOOR.y - math.cos(HEAD))
    local sx, sy = Entry.at(d, 0.34, 0.6)
    w.spot = { x = sx, y = sy, z = DOOR.z + 1, heading = HEAD }
    w.me = { x = sx, y = sy, z = DOOR.z + 1, h = HEAD }
    w.props = {
        valid = function() return true end,
        request = function(model, x, y, z)
            -- The game stands a new object on its lowest point.
            for _, sh in pairs(w.rt.shells) do for _, p in ipairs(sh.list) do if p.model == model and p.lift then z = z + p.lift break end end end
            w.objects[w.next] = { model = model, x = x, y = y, z = z, at = w.clock + (opts.delay or 0), solid = true }
            w.next = w.next + 1
            return true
        end,
        find = function(model, x, y, z, r)
            local best, best_d = nil, r
            for id, ob in pairs(w.objects) do
                if ob.model == model and ob.at <= w.clock then
                    local far = math.sqrt((ob.x - x) ^ 2 + (ob.y - y) ^ 2 + (ob.z - z) ^ 2)
                    if far <= best_d then best, best_d = id, far end
                end
            end
            return best
        end,
        same = function(model, x, y, z, r)
            local out = {}
            for id, ob in pairs(w.objects) do
                if ob.model == model and ob.at <= w.clock and math.sqrt((ob.x - x) ^ 2 + (ob.y - y) ^ 2 + (ob.z - z) ^ 2) <= r then out[#out + 1] = id end
            end
            return out
        end,
        place = function(e, x, y, z, heading) local ob = w.objects[e] ob.x, ob.y, ob.z, ob.heading = x, y, z, heading end,
        freeze = function() end, glow = function() end, show = function() end,
        solid = function(e, on) w.objects[e].solid = on end,
        exists = function(e) return w.objects[e] ~= nil end,
        delete = function(e) w.objects[e] = nil end,
        where = function(e) local ob = w.objects[e] if ob then return ob.x, ob.y, ob.z end end,
        light = function() end,
        ray = function(ax, ay, az, bx, by, bz)
            if math.abs(ax - bx) + math.abs(ay - by) > 0.01 then
                if not w.wall then return nil end
                return w.wall[1], w.wall[2], az
            end
            local best = nil
            for _, ob in pairs(w.objects) do
                if ob.model == Shell.FLOOR.name and math.abs(ob.x - ax) <= 2.5 and math.abs(ob.y - ay) <= 2.5 then
                    local top = ob.z + Shell.FLOOR_DROP
                    if top <= az and top >= bz and (not best or top > best) then best = top end
                end
            end
            if best then return ax, ay, best, 1 end
        end,
    }
    w.travel = {
        where = function() return w.me.x, w.me.y, w.me.z, w.me.h end,
        move = function(x, y, z, h) w.me = { x = x, y = y, z = z, h = h } w.clip = nil w.moves = w.moves + 1 end,
        hold = function(on) w.held = on end, collide = function() end, settled = function() return true end,
    }
    w.port = {
        ray = w.props.ray, valid = w.props.valid, where = w.travel.where, put = w.travel.move,
        well = function() return not w.ill end,
        find = function(model, x, y, z, r)
            if w.door and model == LEAF and math.sqrt((x - DOOR.x) ^ 2 + (y - DOOR.y) ^ 2 + (z - DOOR.z) ^ 2) <= r then return DOOR.x, DOOR.y, DOOR.z, HEAD end
        end,
        shift = function(x, y, z) w.me.x, w.me.y, w.me.z = x, y, z w.shifts = w.shifts + 1 end,
        ready = function(c) w.asked = w.asked or {} w.asked[c.dict] = w.asked[c.dict] or w.clock return not w.deaf and w.clock - w.asked[c.dict] >= (w.slow or 0) end,
        play = function(c, phase, rate) w.plays = w.plays + 1 w.clip = { c = c, t = phase * (c.len or (c == Entry.LOCKED[1] or c == Entry.LOCKED[-1]) and Entry.LOCKED_LEN or Entry.LEN), rate = rate, h = w.me.h } w.played = c.clip .. c.dict end,
        playing = function() return w.clip ~= nil and not w.breaks end,
        stop = function() w.clip = nil w.stops = w.stops + 1 end,
        view_on = function() w.view = { on = true } return true end,
        view_now = function() return w.me.x, w.me.y - 3, w.me.z + 0.7, w.me.x, w.me.y, w.me.z + 0.6, 50 end,
        view = function(x, y, z, tx, ty, tz, fov) w.view.at = { x, y, z, tx, ty, tz, fov } w.views[#w.views + 1] = { x, y, z, me = { w.me.x, w.me.y, w.me.z } } end,
        view_off = function() w.view = nil end,
        sound = function(name) w.heard[#w.heard + 1] = name end,
    }
    return w
end
local function setup(opts)
    local w = world(opts)
    local list = {}
    local h = Remote.create(list, w.spot, { w = 8, d = 6, name = "Bay loft", finish = opts and opts.finish or FINISH })
    local rows = { { id = Remote.id(h), home = h, name = h.name, may = true, verb = "Enter" } }
    local entry = Entry.new({ port = w.port, log = function(s) w.logs[#w.logs + 1] = s end, on = function() return not w.fade end })
    local rt = Runtime.new({ travel = w.travel, props = w.props, homes = function() return rows end, entry = entry,
        pressed = function() local p = w.press w.press = false return p end, hint = function(t) w.hint = t end,
        curtain = function(a) w.curtain = a w.darkest = math.max(w.darkest, a) end, notify = function(t) w.notes[#w.notes + 1] = t end,
        log = function(s) w.logs[#w.logs + 1] = s end, emit = function(_, p) w.events[#w.events + 1] = tostring(p.inside) end })
    w.rt = rt
    -- Inside, in front of the front door, looking at it.
    function w.at_door()
        local x, y, z, hd = Shell.leaving(Remote.shell_frame(h))
        w.me = { x = x, y = y, z = z, h = hd }
    end
    return w, rt, h, entry, rows
end
local STEP = 1 / 30
local function run(w, rt, seconds, each)
    for k = 1, math.floor(seconds / STEP + 0.5) do
        if k % 15 == 0 then T.wait(1) end
        w.clock = w.clock + STEP
        if w.clip then
            local c = w.clip
            local way = (c.c == Entry.LOCKED[1] or c.c == Entry.LOCKED[-1]) and Entry.locked_adv or Entry.adv
            local go = way(c.t + STEP * c.rate) - way(c.t)
            -- The badge: he stands until 1.9 s, then walks. A door that stays shut: he stops before it.
            if c.c == Entry.PASS then go = c.t < 1.9 and 0 or 1.45 * STEP * c.rate end
            c.t = c.t + STEP * c.rate
            w.me.x, w.me.y = w.me.x - math.sin(w.me.h) * go, w.me.y + math.cos(w.me.h) * go
            if c.t > (c.c.len or Entry.LEN) then w.clip = nil end
        end
        rt:step(STEP)
        if each then each() end
    end
end
local function logged(w, part)
    for _, l in ipairs(w.logs) do if string.find(l, part, 1, true) then return l end end
end
-- He has been in already: the lever, not the badge.
local function known(rt) rt.greeted["remote.1"] = true end
local function leaf_of(w)
    for _, ob in pairs(w.objects) do if ob.model == "mint_door_41a_1m1_xx_b" then return ob end end
end

T.test("in and out through the door that opens: never dark, never held, the view keeps its place at the cut", function()
    local w, rt, h = setup()
    run(w, rt, 9)
    T.truthy(logged(w, "VCL|REMOTE|BUILT|remote.1") and logged(w, "missed=0"), "the room is built ahead: " .. table.concat(w.logs, " ; "))
    T.truthy(logged(w, "VCL|ENTRY|DOOR|remote.1|" .. LEAF), "its street door is known")
    local leaf = leaf_of(w)
    T.truthy(leaf ~= nil and leaf.solid, "the room got a leaf of the same style, shut and solid")
    local shut = leaf.heading
    w.press = true
    known(rt)
    local widest, jump, before = 0, nil, nil
    run(w, rt, 4, function()
        widest = math.max(widest, math.abs(leaf.heading - shut))
        -- What the view sees of him, just before and just after he is moved.
        if rt.inside and not jump and w.view and w.view.at then
            local v = w.view.at
            jump = { v[1] - w.me.x, v[2] - w.me.y, v[3] - w.me.z }
            jump.was = before
        elseif w.view and w.view.at then
            local v = w.view.at
            before = { v[1] - w.me.x, v[2] - w.me.y, v[3] - w.me.z }
        end
    end)
    T.truthy(rt.inside == "remote.1" and rt.job == nil and w.view == nil, "inside, the view is the game's again: " .. tostring(w.logs[#w.logs]))
    T.truthy(w.darkest == 0 and not w.held, "no black screen, not held")
    T.truthy(w.shifts == 1 and w.plays == 1, "moved once, the gesture never started again")
    for i = 1, 3 do T.truthy(math.abs(jump[i] - jump.was[i]) < 0.12, "the view keeps its place " .. i .. ": " .. jump[i] .. " " .. jump.was[i]) end
    T.truthy(widest > math.rad(70), "the leaf opened wide: " .. math.deg(widest))
    T.truthy(near(leaf.heading, shut, 1e-6) and leaf.solid, "and closed behind him, solid again")
    local frame = Remote.shell_frame(h)
    local a, t = Shell.room(Shell.axes(frame), w.me.x, w.me.y, w.me.z)
    T.truthy(t > 0.8 and t < 2 and math.abs(a) < 0.6, string.format("he stands inside, %.2f m from the door", t))
    T.truthy(near(w.me.z, frame.z + 1, 0.05), "on its floor")
    T.truthy(w.events[1] == "true", "the other scripts are told")
    -- Out again.
    w.at_door()
    w.press = true
    run(w, rt, 4)
    T.truthy(rt.inside == nil and rt.job == nil and w.view == nil and w.darkest == 0, "outside, never dark: " .. tostring(w.logs[#w.logs]))
    local d = Entry.of_leaf(DOOR.x, DOOR.y, DOOR.z, HEAD, 1.0, w.spot.x, w.spot.y)
    local far = Entry.from(d, w.me.x, w.me.y)
    T.truthy(far > 0.5 and far < 3 and near(w.me.z, DOOR.z + 1, 0.05), "in front of the street door: " .. far)
    T.truthy(near(leaf.heading, shut, 1e-6) and leaf.solid, "the leaf is shut")
    T.truthy(table.concat(w.heard, " ") == "handle close handle close", "the door is heard: " .. table.concat(w.heard, " "))
    T.truthy(w.events[2] == "false" and #w.notes == 0, "told, nothing to complain about")
end)

T.test("the first time he comes home, the badge ; then the handle alone", function()
    local w, rt, h = setup()
    run(w, rt, 9)
    w.press = true
    local close = 9
    run(w, rt, 5, function()
        if w.view and w.view.at and not rt.inside then
            local d = Entry.from(Entry.of_leaf(DOOR.x, DOOR.y, DOOR.z, HEAD, 1.0, w.spot.x, w.spot.y), w.view.at[1], w.view.at[2])
            close = math.min(close, d)
        end
    end)
    T.truthy(rt.inside == "remote.1" and rt.job == nil and w.darkest == 0 and w.shifts == 1, "in: " .. tostring(w.logs[#w.logs]))
    T.truthy(string.find(w.played, "fob_key", 1, true) and table.concat(w.heard, " ") == "unlock handle close", "badge, handle, door: " .. table.concat(w.heard, " "))
    T.truthy(close >= Entry.NEAR - 1e-6, "the view stays on his side of the door: " .. close)
    local _, t = Shell.room(Shell.axes(Remote.shell_frame(h)), w.me.x, w.me.y, w.me.z)
    T.truthy(t > 0.8 and t < 2.2, "inside, " .. t)
    w.at_door()
    w.press = true
    run(w, rt, 4)
    w.me = { x = w.spot.x, y = w.spot.y, z = w.spot.z, h = HEAD }
    w.press = true
    run(w, rt, 4)
    T.truthy(rt.inside == "remote.1" and not string.find(w.played, "fob_key", 1, true), "the second time, the handle alone")
end)

T.test("a home that is locked: he tries the handle, nothing opens, he is not moved elsewhere", function()
    local w, rt, _, entry, rows = setup()
    rows[1].may, rows[1].why, rows[1].note = false, "locked", "Bay loft is locked"
    run(w, rt, 1)
    w.press = true
    run(w, rt, 4)
    T.truthy(w.played and string.find(w.played, "locked", 1, true) and w.heard[1] == "locked" and #w.heard == 1, "tried")
    T.truthy(rt.inside == nil and w.shifts == 0 and entry.trying == nil and w.clip == nil and w.view == nil, "given back")
    local d = Entry.of_leaf(DOOR.x, DOOR.y, DOOR.z, HEAD, 1.0, w.spot.x, w.spot.y)
    local a = Entry.from(d, w.me.x, w.me.y)
    T.truthy(a > 0.5 and a < 1.2, "still in the street: " .. a)
    -- The script stops meanwhile.
    w.press = true
    run(w, rt, 1)
    T.truthy(entry.trying ~= nil, "trying")
    rt:release()
    T.truthy(entry.trying == nil and w.clip == nil, "given back at once")
end)

T.test("the view never goes through the door, wherever the game's own was", function()
    for _, at in ipairs({ { 0.2, 3 }, { 1.5, 0.2 }, { -1.2, 0.8 }, { 0, -3 } }) do
        local w, rt = setup()
        run(w, rt, 9)
        w.me.h = HEAD + math.pi
        w.port.view_now = function() return w.me.x + at[1], w.me.y + at[2], w.me.z + 0.7, w.me.x, w.me.y, w.me.z + 0.6, 50 end
        w.press = true
        local d = Entry.of_leaf(DOOR.x, DOOR.y, DOOR.z, HEAD, 1.0, w.spot.x, w.spot.y)
        run(w, rt, 5, function()
            if w.view and w.view.at and not rt.inside then T.truthy(Entry.from(d, w.view.at[1], w.view.at[2]) >= Entry.NEAR - 1e-6, "through") end
        end)
        T.truthy(rt.inside == "remote.1", "in")
        T.wait(1)
    end
end)

local function site(opts)
    local w, rt, h, entry, rows = setup(opts)
    h.place = "site"
    local clean = Remote.clean(h)
    for k in pairs(clean) do h[k] = clean[k] end
    return w, rt, h, entry, rows
end

T.test("a home on site: its record, its frame, what a save keeps ; a remote home stays one", function()
    local list = {}
    local h = Remote.create(list, { x = 100, y = 50, z = 24.7, heading = 0.5 }, { w = 10, d = 8, place = "site" })
    T.truthy(h and h.place == "site" and h.finish ~= nil and math.abs(Remote.floor(h) - 23.75) < 1e-6 and h.slot == 0, "made")
    T.equal(Remote.sky(h), nil)
    local f = Remote.shell_frame(h)
    T.truthy(math.abs(math.sqrt((f.x - 100) ^ 2 + (f.y - 50) ^ 2) - Remote.SITE_AHEAD) < 1e-6, "the wall stands before him")
    local back = Remote.unpack(1, Remote.pack(h))
    T.equal(back.place, "site")
    T.equal(back.floor, h.floor)
    T.equal(Remote.read(Remote.write(list))[1].place, "site")
    T.equal(Remote.definition(h).remote.place, "site")
    local plain = Remote.create(list, { x = 300, y = 50, z = 24.7, heading = 0.5 }, { finish = FINISH })
    T.truthy(plain.place == nil and string.sub(Remote.pack(plain), 1, 2) == "2|" and plain.floor < 0, "remote")
end)

T.test("a home on site: he walks in and out, never moved, no view of ours, never dark", function()
    local w, rt, h = site()
    run(w, rt, 9)
    T.truthy(logged(w, "VCL|REMOTE|BUILT|remote.1") and logged(w, "missed=0"), "built: " .. table.concat(w.logs, " ; "))
    local leaf, facade, hall = nil, 0, 0
    for _, ob in ipairs(rt.shells["remote.1"].objs) do
        if ob.kind == "leaf" then leaf = w.objects[ob.e] end
        if ob.kind == "facade" then facade = facade + 1 end
        if ob.kind == "hall_lamp" then hall = hall + 1 end
    end
    T.truthy(leaf and facade >= 4 and hall == 0, "a facade, and no vestibule: " .. facade)
    local jump, widest, last = 0, 0, nil
    local function watch()
        if last then jump = math.max(jump, math.sqrt((w.me.x - last[1]) ^ 2 + (w.me.y - last[2]) ^ 2) + math.abs(w.me.z - last[3])) end
        last = { w.me.x, w.me.y, w.me.z }
        widest = math.max(widest, math.abs(Entry.delta(h.heading, leaf.heading or h.heading)))
        if w.view then T.truthy(false, "the game keeps its own view") end
    end
    for turn = 1, 3 do
        w.press = true
        run(w, rt, 5, watch)
        T.truthy(rt.inside == "remote.1" and rt.job == nil and leaf.solid and logged(w, "VCL|REMOTE|IN|remote.1|physical"), "in " .. turn .. ": " .. tostring(w.logs[#w.logs]))
        local _, t = Shell.room(Shell.axes(Remote.shell_frame(h)), w.me.x, w.me.y, w.me.z)
        T.truthy(t > 0.8 and t < 2.4, "inside: " .. t)
        w.at_door()
        last = nil
        w.press = true
        run(w, rt, 5, watch)
        T.truthy(rt.inside == nil and rt.job == nil and leaf.solid, "out " .. turn .. ": " .. tostring(w.logs[#w.logs]))
        local _, o = Shell.room(Shell.axes(Remote.shell_frame(h)), w.me.x, w.me.y, w.me.z)
        T.truthy(o < -0.8, "outside: " .. o)
        w.me = { x = h.x, y = h.y, z = h.z, h = h.heading }
        last = nil
        T.wait(1)
    end
    T.truthy(jump < 0.15, "never moved: " .. jump)
    T.truthy(widest > math.rad(60), "the leaf opened: " .. math.deg(widest))
    T.truthy(w.darkest == 0 and w.shifts == 0 and not w.held, "no curtain, no move")
end)

T.test("a home on site: locked it still stands and the handle is tried ; on foot, in and out are known", function()
    local w, rt, h, _, rows = site()
    rows[1].may, rows[1].why, rows[1].note = false, "locked", "locked"
    run(w, rt, 9)
    T.truthy(logged(w, "BUILT|remote.1"), "stands")
    w.press = true
    run(w, rt, 4)
    T.truthy(rt.inside == nil and w.heard[1] == "locked", "tried")
    rows[1].may = true
    local x, y, z = Shell.arrival(Remote.shell_frame(h))
    w.me = { x = x, y = y, z = z, h = h.heading }
    run(w, rt, 0.2)
    T.equal(rt.inside, "remote.1")
    w.me = { x = h.x, y = h.y, z = h.z, h = h.heading }
    run(w, rt, 0.2)
    T.truthy(rt.inside == nil and rt.job == nil and w.darkest == 0, "out: " .. table.concat(w.logs, " ; "))
end)

T.test("a home on site: the gesture is refused, the short fade still takes him in", function()
    local w, rt = site({ deaf = true })
    run(w, rt, 9)
    w.press = true
    run(w, rt, 6)
    T.truthy(rt.inside == "remote.1" and rt.job == nil and w.curtain == 0 and w.darkest == 1 and not w.held, "in: " .. tostring(w.logs[#w.logs]))
end)

T.test("ten times in and out, from several places: always on his feet on the right side", function()
    local w, rt = setup()
    run(w, rt, 9)
    for k = 1, 10 do
        w.me.x, w.me.y, w.me.h = w.spot.x + 0.12 * (k % 3 - 1), w.spot.y - 0.1 * (k % 2), HEAD + 0.3 * (k % 3 - 1)
        w.press = true
        run(w, rt, 4)
        T.truthy(rt.inside == "remote.1" and rt.job == nil, "in " .. k)
        w.at_door()
        w.press = true
        run(w, rt, 4)
        T.truthy(rt.inside == nil and rt.job == nil and w.view == nil, "out " .. k)
        T.wait(1)
    end
    T.truthy(w.darkest == 0 and not logged(w, "FAILED") and not logged(w, "ERROR"), "no failure")
end)

T.test("a gesture the game refuses, or stops: the short fade takes over and he gets in all the same", function()
    local w, rt = setup({ deaf = true })
    run(w, rt, 9)
    w.press = true
    run(w, rt, 5)
    T.truthy(rt.inside == "remote.1" and w.darkest == 1 and not w.held and w.curtain == 0 and w.view == nil, "in, by the fade")
    T.truthy(logged(w, "VCL|REMOTE|FADE|remote.1|gesture not read"), "and why is written")
    -- Stopped by the game after he was moved: put on his feet inside.
    local w2, rt2 = setup()
    run(w2, rt2, 9)
    w2.press = true
    run(w2, rt2, 5, function() if rt2.inside then w2.breaks = true end end)
    T.truthy(rt2.inside == "remote.1" and not w2.held and w2.curtain == 0 and w2.view == nil and rt2.job == nil, "in, on his feet")
    -- Stopped before: still outside, then in by the fade.
    local w3, rt3 = setup()
    w3.breaks = true
    run(w3, rt3, 9)
    w3.press = true
    run(w3, rt3, 5)
    T.truthy(rt3.inside == "remote.1" and rt3.job == nil, "in")
end)

T.test("no floor after the move: caught at once and put on the floor of the room", function()
    local w, rt, h = setup()
    run(w, rt, 9)
    w.press = true
    local fell = false
    run(w, rt, 5, function() if rt.inside and not fell then fell = true w.me.z = w.me.z - 1 end end)
    T.truthy(rt.inside == "remote.1" and near(w.me.z, Remote.shell_frame(h).z + 1, 0.05) and not w.held and w.curtain == 0, "on the floor: " .. w.me.z)
    T.truthy(logged(w, "VCL|ENTRY|FAILED|in|through|no floor"), "written")
end)

T.test("three failures: the fade from then on ; an error in our code counts as one", function()
    local w, rt, _, entry = setup()
    run(w, rt, 9)
    w.port.view = function() error("broken") end
    for k = 1, 3 do
        w.press = true
        run(w, rt, 4)
        T.truthy(rt.inside == "remote.1", "in " .. k)
        rt.inside = nil
        w.me = { x = w.spot.x, y = w.spot.y, z = w.spot.z, h = HEAD }
    end
    T.truthy(entry.off and logged(w, "VCL|ENTRY|OFF"), "off")
    run(w, rt, 1)
    w.press = true
    run(w, rt, 4)
    T.truthy(rt.inside == "remote.1" and w.darkest == 1, "still gets in")
end)

T.test("asked for the fade, not on foot, a bare room, no street door: the ordinary passage", function()
    for i, opts in ipairs({ { fade = true }, { ill = true }, { door = false } }) do
        local w, rt = setup(opts)
        w.fade, w.ill = opts.fade, opts.ill
        run(w, rt, 9)
        w.press = true
        run(w, rt, 4)
        T.truthy(rt.inside == "remote.1" and w.shifts == 0 and w.darkest == 1, "by the fade, case " .. i)
        T.wait(1)
    end
    -- No leaf of the game there, but a wall: the gesture is made on it.
    local w, rt = setup({ door = false })
    w.wall = { w.spot.x - math.sin(HEAD) * 0.6, w.spot.y + math.cos(HEAD) * 0.6 }
    run(w, rt, 9)
    w.press = true
    run(w, rt, 4)
    T.truthy(rt.inside == "remote.1" and w.darkest == 0, "through a wall that stands for the door")
end)

T.test("the script stops in the middle of the gesture: the view, the gesture and the player are given back", function()
    local w, rt = setup()
    run(w, rt, 9)
    w.press = true
    run(w, rt, 0.9)
    T.truthy(rt.job ~= nil and w.view ~= nil, "in the middle")
    rt:release()
    T.truthy(w.view == nil and w.clip == nil and not w.held and w.curtain == 0 and rt.job == nil, "all given back")
end)

T.test("the smallest room, whose panels stand 2 cm apart, is whole too", function()
    local w, rt, h = setup({ delay = 0.1 })
    h.w, h.d = 3, 3
    run(w, rt, 9)
    T.truthy(logged(w, "missed=0") and rt:_whole("remote.1"), tostring(logged(w, "BUILT")))
end)

T.test("another finish: the door stays the same, the room is made again with it", function()
    local w, rt, h = setup()
    run(w, rt, 9)
    h.finish = Finish.clean({ walls = "sage", floor = "marble", ceiling = "white", light = "luxury" })
    run(w, rt, 9)
    T.truthy(leaf_of(w) ~= nil and rt.shells["remote.1"].done, "a leaf again")
end)

-- After the independent review of 26 Dec 2026 --------------------------------------------------------------------------
T.test("another save is loaded in the middle of a passage: given up, nothing dark, nothing held, nobody moved", function()
    for _, opts in ipairs({ {}, { deaf = true } }) do
        local w, rt = setup(opts)
        run(w, rt, 9)
        w.press = true
        run(w, rt, opts.deaf and 2 or 0.8)
        T.truthy(rt.job ~= nil, "under way")
        w.me = { x = 500, y = 500, z = 30, h = 0 }
        local moves = w.moves
        T.truthy(rt:abandon(), "given up")
        run(w, rt, 3)
        T.truthy(rt.job == nil and w.curtain == 0 and not w.held and w.view == nil and w.moves == moves and w.me.x == 500, "left alone: " .. tostring(w.logs[#w.logs]))
        T.truthy(not rt:abandon(), "nothing more to give up")
    end
end)

T.test("in a car or dead: no passage starts, and the one under way does not end in the fade", function()
    local w, rt = setup()
    local well = true
    w.travel.well = function() return well end
    w.port.well = function() return well end
    run(w, rt, 9)
    well, w.press = false, true
    run(w, rt, 2)
    T.truthy(rt.job == nil and rt.inside == nil and w.moves == 0 and w.hint == nil, "not from a car")
    well, w.press = true, true
    run(w, rt, 0.5)
    T.truthy(rt.job ~= nil, "on foot it starts")
    well, w.breaks = false, true
    run(w, rt, 5)
    T.truthy(rt.job == nil and rt.inside == nil and w.darkest == 0 and not w.held, "dropped: " .. tostring(w.logs[#w.logs]))
end)

T.test("a home on site that loses a piece is made again, a few times at most ; its leaf counts as a wall", function()
    local w, rt = site()
    run(w, rt, 9)
    local function lose(kind)
        for _, ob in ipairs(rt.shells["remote.1"].objs) do if ob.kind == kind then w.objects[ob.e] = nil return end end
    end
    lose("leaf")
    run(w, rt, 14)
    T.truthy(logged(w, "VCL|REMOTE|MEND|remote.1|1") and leaf_of(w) == nil and rt:_whole("remote.1"), "made again")
    for _ = 1, 5 do lose("facade") run(w, rt, 14) end
    T.truthy(logged(w, "MEND|remote.1|3") and not logged(w, "MEND|remote.1|4"), "not for ever")
end)

T.test("he turns back in the doorway: the leaf waits, then closes", function()
    local w, rt, h = site()
    run(w, rt, 9)
    local leaf
    for _, ob in ipairs(rt.shells["remote.1"].objs) do if ob.kind == "leaf" then leaf = w.objects[ob.e] end end
    w.press = true
    run(w, rt, 5, function()
        if rt.inside and not rt.job then        -- he stands on the threshold
            local f = Remote.shell_frame(h)
            w.me.x, w.me.y = f.x, f.y
        end
    end)
    T.truthy(not leaf.solid, "open while he stands there")
    local x, y, z = Shell.arrival(Remote.shell_frame(h))
    w.me = { x = x, y = y, z = z, h = h.heading }
    run(w, rt, 3)
    T.truthy(leaf.solid, "shut behind him")
end)

T.test("he walks on while the gesture is read: it starts from where he then is ; too far, no gesture", function()
    local w, rt = setup({ deaf = true })
    run(w, rt, 9)
    known(rt)
    w.press = true
    run(w, rt, 0.3)
    w.me.x, w.me.y = w.me.x + 0.3 * math.sin(HEAD), w.me.y - 0.3 * math.cos(HEAD)
    local x, y = w.me.x, w.me.y
    w.deaf = false
    run(w, rt, STEP * 2)
    T.truthy(rt.job and math.sqrt((w.me.x - x) ^ 2 + (w.me.y - y) ^ 2) < 0.1, "no step back")
end)

T.test("the game refuses every piece: a few lines a tick, never a flood", function()
    local w, rt = setup()
    w.props.request = function() return false end
    local most, before = 0, #w.logs
    run(w, rt, 4, function() most = math.max(most, #w.logs - before) before = #w.logs end)
    T.truthy(most > 0 and most <= 8, "lines in one tick: " .. most)
end)

T.test("a home on site is built from its own distance, though another one still stands", function()
    local w, rt, h, _, rows = setup()
    run(w, rt, 9)
    local list = {}
    local s = Remote.create(list, { x = w.spot.x + 95, y = w.spot.y, z = w.spot.z, heading = 0 }, { w = 8, d = 6, place = "site" })
    rows[2] = { id = "remote.2", home = s, name = "Bungalow", may = true }
    w.me.x = w.spot.x + 47
    run(w, rt, 9)
    T.equal(rt.pick, "remote.2")
end)

T.test("a slow disk: the gestures are read before the key, on the way in and on the way out ; slowness never turns them off", function()
    local w, rt, _, entry = setup()
    w.slow = 3
    run(w, rt, 9)
    w.press = true
    run(w, rt, 5)
    T.truthy(rt.inside == "remote.1" and w.darkest == 0 and w.plays == 1, "in by the door: " .. tostring(w.logs[#w.logs]))
    run(w, rt, 120)
    w.asked = nil
    run(w, rt, 5)
    w.at_door()
    w.press = true
    run(w, rt, 5)
    T.truthy(rt.inside == nil and w.darkest == 0, "out by the door")
    for _ = 1, 5 do
        entry.job = { kind = "in", phase = "load", clip = Entry.CLIPS[1], leaf = { turn = function() end, solid = function() end } }
        entry:_drop("gesture not read")
    end
    T.equal(entry.off, false)
end)

T.test("the locked handle: the measured hand reaches the leaf and does not go through it", function()
    -- { seconds of the clip, metres of the hand before him } as the game showed on 27 Dec 2026
    for _, m in ipairs({ { 1.45, 0.52 }, { 1.58, 0.58 }, { 1.72, 0.53 }, { 2.00, 0.41 }, { 2.43, 0.40 } }) do
        local wrist = Entry.LOCKED_PLANE - Entry.locked_adv(m[1]) - m[2]
        T.truthy(wrist > 0.08 and wrist < 0.42, m[1] .. ": " .. wrist)
    end
    T.near(Entry.locked_time(Entry.locked_adv(1.3)), 1.3, 1e-6)
end)

T.test("a street door without a leaf that is known, long after it was looked for: the gesture plays once its clip is read", function()
    local w, rt, _, entry = setup({ door = false })
    w.wall = { w.spot.x - math.sin(w.spot.heading) * 0.8, w.spot.y + math.cos(w.spot.heading) * 0.8 }
    -- He is before it for longer than E.AHEAD, and the disk has forgotten the clips meanwhile.
    run(w, rt, 9)
    entry.warm = entry.clock                    -- (E.AHEAD seconds later)
    T.truthy(logged(w, "VCL|ENTRY|DOOR|remote.1|none"), "no leaf there")
    w.asked, w.slow = nil, 4
    run(w, rt, 6)
    w.press = true
    run(w, rt, 6)
    T.truthy(rt.inside == "remote.1" and w.plays == 1 and w.darkest == 0, "in by the gesture: " .. tostring(w.logs[#w.logs]))
    T.truthy(logged(w, "VCL|REMOTE|IN|remote.1|animated|door=false"))
    w.at_door()
    w.press = true
    run(w, rt, 6)
    T.truthy(rt.inside == nil and w.plays >= 2 and w.darkest == 0, "and out")
    -- Far from every home nothing is asked for.
    w.me.x = w.me.x + 500
    entry.warm, w.asked = 0, nil
    run(w, rt, 2)
    T.equal(w.asked, nil)
end)

T.test("in by the fade because the clip was late: it is read for the way out, however long he stays", function()
    local w, rt, _, entry = setup()
    run(w, rt, 9)
    entry.job = { kind = "in", phase = "load", clip = Entry.CLIPS[1], leaf = { turn = function() end, solid = function() end } }
    entry:_drop("gesture not read")
    T.equal(entry.warm, math.huge)
end)

T.test("a home saved along its wall: the wall he looks at is his door", function()
    local tries = 0
    local e = Entry.new({ doors = {}, port = { ray = function(ax, ay, _, bx) tries = tries + 1 if bx > ax + 1 then return ax + 0.8, ay end end } })
    local door, known = e:street("h", { heading = 0 }, 10, 20, 5, -math.pi / 2)
    T.equal(known, false)
    T.truthy(door ~= nil and math.abs(door.h + math.pi / 2) < 0.001, "it faces the wall")
    T.equal(tries, 2)
    T.equal(e:street("h", { heading = 0 }, 10, 20, 5, 0), nil)
end)

-- The floor goes missing (28 Dec 2026) ---------------------------------------------------------------------------
local function drop_floor(w, rt)
    local n = 0
    for _, ob in ipairs(rt.shells["remote.1"].objs) do if ob.kind == "floor" and w.objects[ob.e] then w.objects[ob.e] = nil n = n + 1 end end
    return n
end
T.test("the floor is gone when he presses the key: made again while he stands at the door, then the door opens, never dark", function()
    local w, rt = setup()
    run(w, rt, 9)
    known(rt)
    T.truthy(drop_floor(w, rt) >= 3, "slabs taken")
    w.press = true
    run(w, rt, 6)
    T.truthy(rt.inside == "remote.1" and w.darkest == 0 and w.plays == 1 and rt:_whole("remote.1"), "in by the door: " .. table.concat(w.logs, " ; "))
end)
T.test("the floor goes while he walks through the door: asked for again before the gesture ends", function()
    local w, rt = setup()
    run(w, rt, 9)
    known(rt)
    w.press = true
    local done
    run(w, rt, 6, function()
        if rt.inside and not done then
            done = drop_floor(w, rt)
            w.opened = w.clock
        elseif done and not w.back and rt:_whole("remote.1") then
            w.back = w.clock - w.opened
        end
    end)
    T.truthy(done and w.back and w.back < 0.5, "back after " .. tostring(w.back))
    T.truthy(rt.inside == "remote.1" and w.darkest == 0 and not w.held, "and he walks on")
end)
