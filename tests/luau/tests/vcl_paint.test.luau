-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Painting by hand: the walls change one stretch at a time, with no hole and no double wall, in a simulated world whose
-- objects come late, are refused, or make a call fail; half-done work comes back after a restart.
local T = require("vise_test")
local Finish = require("vcl_finishes")
local Paint = require("vcl_paint")
local Remote = require("vcl_remote")
local Runtime = require("vcl_remote_runtime")
local Shell = require("vcl_shell")
local Store = require("vcl_home_store")
local Windows = require("vcl_windows")

local COLOUR = {}
for id, model in pairs(Windows.SKIN.models) do COLOUR[model .. Windows.SKIN.tints[id]] = id end
local function colour_of(o) return COLOUR[o.model .. (o.tint or 0)] or string.find(o.model, "new_wall", 1, true) and "white" or nil end
local ID = "remote.1"

-- opts: finish, w, d, delay (seconds before an object comes: never in the tick that asks for it), refuse(model)
local function world(opts)
    opts = opts or {}
    local w = { objects = {}, n = 0, clock = 0, delay = opts.delay or 0.02, refuse = opts.refuse, broken = {}, blocks = {}, saves = true,
        logs = {}, me = { x = 0, y = 0, z = 10, h = 0 }, asked = 0, calls = {}, set = 0, core = { gen = 1, ready = true, state = { owned = { [ID] = {} } } } }
    local list = {}
    w.home = Remote.create(list, { x = 0, y = 0, z = 10, heading = 0.7 }, { w = opts.w or 6, d = opts.d or 5,
        finish = opts.finish or { walls = "white", floor = "oak", ceiling = "white", light = "warm" } })
    w.rows = { { id = ID, home = w.home, name = "x", may = true, verb = "Enter" } }
    local function call(name)
        w.calls[name] = (w.calls[name] or 0) + 1
        if w.broken[name] then error("the game refused " .. name) end
    end
    local function near(model, x, y, z, r)
        local out = {}
        for e, o in pairs(w.objects) do
            if o.model == model and o.at <= w.clock then
                local far = math.sqrt((o.x - x) ^ 2 + (o.y - y) ^ 2 + (o.z - z) ^ 2)
                if far <= r then table.insert(out, { e, far }) end
            end
        end
        table.sort(out, function(a, b) return a[2] < b[2] end)
        return out
    end
    w.props = {
        request = function(model, x, y, z)
            call("request")
            if w.refuse and w.refuse(model) then return false end
            w.n += 1
            w.asked += 1
            -- As the game does: a new object stands on its lowest point.
            w.objects[w.n] = { model = model, x = x, y = y, z = z + Finish.lift(model), at = w.clock + w.delay, seen = true }
            return true
        end,
        find = function(model, x, y, z, r) call("find") local l = near(model, x, y, z, r) return l[1] and l[1][1] end,
        same = function(model, x, y, z, r) call("same") local out = {} for i, p in ipairs(near(model, x, y, z, r)) do out[i] = p[1] end return out end,
        where = function(e) call("where") local o = w.objects[e] if o then return o.x, o.y, o.z end end,
        place = function(e, x, y, z) call("place") local o = w.objects[e] o.x, o.y, o.z = x, y, z end,
        freeze = function(e) call("freeze") w.objects[e].frozen = true end,
        show = function(e, on) call("show") w.objects[e].seen = on end,
        exists = function(e) call("exists") return w.objects[e] ~= nil end,
        delete = function(e) call("delete") w.objects[e] = nil end,
        tint = function(e, line) call("tint") w.objects[e].tint = line end,
        light = function() end, valid = function() return true end,
        ray = function(x, y, z) return x, y, Remote.floor(w.home) end,
    }
    local function slot(name)
        return { load = function() return w.core.gen, w.blocks[name], nil end,
            save = function(_, t) if not w.saves then return false end w.blocks[name] = t return true end }
    end
    w.log = function(s) table.insert(w.logs, s) end
    -- The script starts (again): everything it knew is gone, the saves stay.
    function w.start()
        w.store = Store.new({ slots = { slot("A"), slot("B") }, core = w.core, log = w.log })
        w.store:tick(0)
        w.rt = Runtime.new({ travel = { where = function() return w.me.x, w.me.y, w.me.z, w.me.h end,
                move = function(x, y, z, h) w.me = { x = x, y = y, z = z, h = h } w.moved = true end,
                hold = function(on) w.held = on end, collide = function() end, settled = function() return true end },
            props = w.props, homes = function() return w.rows end, pressed = function() local p = w.press w.press = false return p end,
            curtain = function(a) w.curtain = a end, log = w.log })
        w.paint = Paint.new({ store = w.store, shells = w.rt, log = w.log, home = function(id) return id == ID and w.rows[1] and w.home or nil end,
            set_finish = function(_, f)
                w.set += 1
                if w.no_finish then return false end
                Remote.refinish(list, w.home.n, f)
                return true
            end })
    end
    function w.run(seconds, each)
        for k = 1, math.floor(seconds / 0.05 + 0.5) do
            if k % (each and 10 or 20) == 0 then T.wait(1) end
            w.clock += 0.05
            w.store:tick(0.05)
            w.paint:tick(0.05)
            local ok = w.rt:step(0.05)
            if each then each(ok) end
        end
    end
    function w.shell() return w.rt.shells[ID] end
    -- What is seen of each stretch: every one of its pieces, in one colour only. Returns the colours by number.
    function w.seen()
        local s, out = w.shell(), {}
        for _, st in ipairs(s.room.stretches) do
            local colour, spots = nil, {}
            for _, it in ipairs(s.list) do
                if it.stretch == st.n then
                    local here = {}
                    for _, o in pairs(w.objects) do
                        if colour_of(o) and o.seen and o.frozen and math.abs(o.x - it.x) < 1e-6 and math.abs(o.y - it.y) < 1e-6 and math.abs(o.z - it.z) < 1e-6 then
                            table.insert(here, colour_of(o))
                        end
                    end
                    T.equal(#here, 1, "one piece, no more, at each place of stretch " .. st.n)
                    colour = colour or here[1]
                    T.equal(here[1], colour, "stretch " .. st.n .. " is of one colour")
                    spots[#spots + 1] = it
                end
            end
            T.truthy(#spots > 0)
            out[st.n] = colour
        end
        return out
    end
    function w.count() local n = 0 for _ in pairs(w.objects) do n += 1 end return n end
    function w.logged(part) for _, l in ipairs(w.logs) do if string.find(l, part, 1, true) then return true end end return false end
    w.start()
    return w
end
local function join(t) return table.concat(t, " ") end
local function enter(w)
    w.run(3 + w.delay * 25)
    w.press = true
    w.run(3)
    T.equal(w.rt.inside, ID, table.concat(w.logs, "; "))
end

local PLANS = { { 6, 5, "" }, { 10, 8, "b0.00wn" }, { 9.3, 7, "b-2.66wc;b2.00wv;l3.30bn" }, { 12, 9, "b-3.50bn;b3.50bn;l4.50wr" }, { 9, 8, "b0.00g3n" },
    { 12, 8, "b-4.80wn;b-1.00wn;b2.60wn" }, { 5, 4.7, "b0.00bn;r2.35bn" }, { 8, 7, "f-2.80wn;f2.80wn" }, { 7, 7, "b2.40wn;r5.80wn" }, { 25, 25, "" } }

T.test("what is seen of a wall belongs to the stretch that says so, and to one only", function()
    for _, c in ipairs(PLANS) do
        for name, opens in pairs(Windows.by_edge(Windows.fit(c[3], c[1], c[2]), c[1], c[2])) do
            local len = (name == "front" or name == "back") and c[1] or c[2]
            local made = Windows.wall(len, opens, "m", nil, nil)
            local area = 0
            for _, r in ipairs(made.runs) do T.truthy(r.b > r.a) area += r.b - r.a end
            T.truthy(area <= len + 1e-6, "no wall counted twice")
            for i = 0, 50 do
                if i % 10 == 0 then T.wait(1) end
                local s = 0.01 + (len - 0.02) * i / 50
                for _, u in ipairs({ 0.1, 0.8, 1.5, 2.3, 2.7 }) do
                    local best = nil
                    for _, p in ipairs(made) do
                        local t = p.turn and Windows.TURN[p.turn]
                        if t then
                            local a, b = s - p.s, u - p.u
                            local hole = a > t.h0 and a < t.h1 and b > t.v0 and b < t.v1
                            if a >= t.s0 and a <= t.s1 and b >= t.u0 and b <= t.u1 and not hole and (not best or p.n > best.n) then best = p end
                        end
                    end
                    local edge = false          -- on the very line between two stretches, or the edge of an opening
                    for _, r in ipairs(made.runs) do if math.abs(s - r.a) < 0.02 or math.abs(s - r.b) < 0.02 then edge = true end end
                    for _, o in ipairs(opens) do if s > o.a - 0.02 and s < o.b + 0.02 and o.kind ~= "w" then edge = true end end
                    if best and not edge then
                        local r = made.runs[best.run]
                        T.truthy(r and s >= r.a and s <= r.b, string.format("%s of %s at %.2f, %.2f", name, c[3], s, u))
                    end
                end
            end
        end
    end
end)

T.test("the stretches go round the room from the right of the door, with their place, their surface and where to stand", function()
    local frame = { x = 100, y = 50, z = 20, heading = 1.1 }
    local opts = { finish = { walls = "white", floor = "oak", ceiling = "white", light = "warm", windows = "b0.00wn" }, entry = { model = "mint_door_26b_1m1_xx_b", side = 1 } }
    local _, room = Shell.plan(frame, 10, 8, opts)
    local walls = {}
    for i, s in ipairs(room.stretches) do
        T.equal(s.n, i)
        walls[i] = s.wall
        local ax = Shell.axes(frame)
        local a, t, up = Shell.room(ax, s.x, s.y, s.z)
        T.near(up, Shell.WORK.up, 1e-6)
        T.truthy(math.abs(math.abs(a) - 5) < 1e-6 or math.abs(t) < 1e-6 or math.abs(t - 8) < 1e-6, "on a wall")
        local sa, st = Shell.room(ax, s.stand.x, s.stand.y, s.stand.z)
        T.truthy(math.abs(sa) < 5 and st > 0 and st < 8, "one stands in the room")
        -- He looks at the wall: one step ahead brings him nearer.
        local fx, fy = s.stand.x - math.sin(s.h) * Shell.WORK.off, s.stand.y + math.cos(s.h) * Shell.WORK.off
        T.near(fx, s.x, 1e-6)
        T.near(fy, s.y, 1e-6)
        T.truthy(s.metres > 0)
    end
    T.equal(join(walls), "front right back back back left front")
    local all = 0
    for _, s in ipairs(room.stretches) do all += s.metres end
    local want = 36 * room.h - Windows.ENTRY.width * room.h - 1.59 * 1.163
    T.near(all, want, 0.05)
    -- The same list without the room, and nothing where nothing is painted.
    local list = Shell.stretches(frame, 10, 8, opts)
    T.equal(#list, #room.stretches)
    T.near(list[4].x, room.stretches[4].x, 1e-9)
    T.equal(#Shell.stretches(frame, 6, 5, { finish = { floor = "oak" } }), 0)
    local _, bare = Shell.plan(frame, 6, 5)
    T.equal(#bare.stretches, 0)
end)

T.test("which walls can be painted, and in what", function()
    local w = world()
    T.truthy(w.paint:can(ID, "sage"))
    T.equal(select(2, w.paint:can(ID, "white")), "same")
    T.equal(select(2, w.paint:can(ID, "white_stone")), "colour")
    T.equal(select(2, w.paint:can(ID, "pink")), "colour")
    T.equal(select(2, w.paint:can("other", "sage")), "no_home")
    T.equal(w.paint:job(ID), nil)
    T.equal(#w.paint:plan(ID), 4, "there would be four walls to paint")
    T.truthy(w.paint:start(ID, "sage") and w.paint:start(ID, "sage"))
    T.equal(select(2, w.paint:start(ID, "blue")), "another")
    w.home.finish = Finish.clean({ walls = "white_stone", floor = "oak" })
    T.equal(select(2, w.paint:can(ID, "sage")), "not_painted")
    w.home.finish = nil
    T.equal(select(2, w.paint:can(ID, "sage")), "not_painted")
    w.core.ready = false
    T.equal(select(2, w.paint:can(ID, "sage")), "not_ready")
end)

T.test("a stretch changes alone, the new pieces there before the old ones go, and the last one makes the finish without a new room", function()
    for _, delay in ipairs({ 0.02, 0.3 }) do
        local w = world({ delay = delay, w = 10, d = 8, finish = { walls = "white", floor = "oak", ceiling = "white", light = "warm", windows = "b0.00wn;l4.00bn" } })
        enter(w)
        local first, made = w.shell(), w.asked
        T.truthy(w.paint:start(ID, "sage"))
        w.run(1)
        T.equal(w.asked, made, "nothing changes when the job begins")
        local plan = w.paint:plan(ID)
        local total = #plan
        T.truthy(total >= 7)
        w.moved = false
        for k = 1, total do
            local n = plan[k].n
            local ok, left = w.paint:done(ID, n)
            T.truthy(ok)
            T.equal(left, total - k)
            local before = w.asked
            w.run(4, function(ok)
                T.truthy(ok)
                T.truthy(w.asked - before <= Runtime.BATCH, "no more asked for in a tick than when a room is built")
                before = w.asked
                w.seen()
            end)
            for i, colour in ipairs(w.seen()) do T.equal(colour, i <= k and "sage" or "white", "stretch " .. i .. " after " .. k) end
            if k < total then T.equal(w.paint:job(ID).done, k) end
        end
        T.equal(w.paint:job(ID), nil)
        T.equal(w.home.finish.walls, "sage")
        T.equal(w.home.finish.windows, "b0.00wn;l4.00bn")
        T.equal(w.store:get(ID, "paint"), nil)
        T.equal(w.set, 1)
        T.truthy(w.shell() == first, "it is still the same room")
        T.truthy(not w.moved and not w.held and w.rt.job == nil and w.curtain == 0, "the player was left alone")
        T.equal(w.count(), #first.list, "nothing left behind")
        T.truthy(w.rt:_whole(ID))
    end
end)

T.test("half-done work survives a restart: the room is made in both colours, and the work goes on", function()
    local w = world({ delay = 0.1 })
    enter(w)
    w.paint:start(ID, "blue")
    w.paint:done(ID, 1)
    w.paint:done(ID, 3)
    w.run(5)
    local text = w.store:get(ID, "paint")
    w.log("PAINT TEXT " .. text)
    w.rt:release()
    T.equal(w.count(), 0)
    w.start()
    w.rt.look = 0
    w.run(0.2)
    local asked = w.asked
    w.run(6)
    T.equal(join(w.seen()), "blue white blue white")
    T.equal(w.asked - asked + 0 <= #w.shell().list, true, "made once, in both colours")
    T.equal(w.logged("REPAINT|" .. ID .. "|2"), false)
    local j = w.paint:job(ID)
    T.equal(j.to .. j.from .. j.done .. j.total, "bluewhite24")
    local plan = w.paint:plan(ID)
    T.truthy(plan[1].done and not plan[2].done and plan[3].done and not plan[4].done)
    w.paint:done(ID, 2)
    w.paint:done(ID, 4)
    w.run(5)
    T.equal(join(w.seen()), "blue blue blue blue")
    T.equal(w.home.finish.walls, "blue")
end)

T.test("a store that is only read after the room was built: the walls follow", function()
    local w = world()
    w.run(3)
    w.paint:start(ID, "sage")
    w.paint:done(ID, 2)
    w.rt:release()
    w.core.ready = false
    w.start()
    w.run(3)
    T.equal(join(w.seen()), "white white white white")
    w.core.ready = true
    w.run(3)
    T.equal(join(w.seen()), "white sage white white")
end)

T.test("a stretch marked while the room is not there, or being made, is there when it stands", function()
    local w = world({ delay = 0.3 })
    w.paint:start(ID, "sage")
    w.paint:done(ID, 4)
    w.run(0.5)
    T.truthy(not w.shell().done)
    w.paint:done(ID, 1)
    w.run(25)
    T.equal(join(w.seen()), "sage white white sage")
end)

T.test("given up: the walls go back one after the other, in the same room", function()
    local w = world({ delay = 0.1 })
    enter(w)
    local room = w.shell()
    w.paint:start(ID, "sage")
    for n = 1, 3 do w.paint:done(ID, n) end
    w.run(0.2)              -- the first is on its way
    local ok, lost = w.paint:abandon(ID)
    T.truthy(ok)
    T.equal(lost, 3)
    w.run(8, function() w.seen() end)
    T.equal(join(w.seen()), "white white white white")
    T.truthy(w.shell() == room)
    T.equal(w.count(), #room.list)
    T.equal(select(2, w.paint:abandon(ID)), "no_job")
    T.equal(select(2, w.paint:done(ID, 1)), "no_job")
    T.equal(w.home.finish.walls, "white")
end)

T.test("a colour of the same model: every piece of the stretch is tinted where it stands, nothing new is asked for", function()
    local w = world({ finish = { walls = "white", floor = "oak", ceiling = "white", light = "warm" } })
    enter(w)
    for _, c in ipairs({ { "terracotta", "white" }, { "sand", "terracotta" }, { "white", "sand" } }) do
        local asked, n = w.asked, w.count()
        T.truthy(w.paint:start(ID, c[1]))
        for i = 1, #w.seen() do
            w.paint:done(ID, i)
            w.run(1.5, function() w.seen() end)
            for k, colour in ipairs(w.seen()) do T.equal(colour, k <= i and c[1] or c[2]) end
        end
        T.equal(w.home.finish.walls, c[1])
        T.equal(w.asked, asked)
        T.equal(w.count(), n)
    end
    -- Made again in a colour: tinted from the start.
    w.home.finish.walls = "blue"
    w.rt:release()
    w.objects = {}
    w.start()
    w.run(4)
    T.equal(join(w.seen()), "blue blue blue blue")
end)

T.test("a piece refused or late never leaves a hole: the old colour stays, tried again a few times", function()
    for _, how in ipairs({ "refused", "late" }) do
        local w = world()
        enter(w)
        w.paint:start(ID, "sage")
        if how == "refused" then w.refuse = function(m) return m == Windows.SKIN.models.sage end else w.delay = 1000 end
        w.paint:done(ID, 2)
        local before = w.asked
        w.run(60, function() w.seen() end)
        T.equal(join(w.seen()), "white white white white")
        T.truthy(w.asked - before <= 3 * 8, "not asked for without end: " .. w.asked - before)
        T.truthy(w.rt.inside == ID and not w.held, "he is still at home")
        T.equal(w.paint:job(ID).done, 1, "the work he did is kept")
        -- The game gives again: seen the next time the room is made.
        w.refuse, w.delay = nil, 0.02
        w.rt:release()
        w.objects = {}
        w.start()
        w.run(4)
        T.equal(join(w.seen()), "white sage white white")
    end
end)

T.test("a call that fails while a wall changes costs neither the room nor the player, nor leaves two walls", function()
    for _, name in ipairs({ "request", "find", "same", "where", "place", "freeze", "show", "exists", "delete" }) do
        local w = world({ delay = 0.1 })
        enter(w)
        local room = w.shell()
        w.paint:start(ID, "sage")
        w.paint:done(ID, 1)
        -- Fails for a moment, from the first call of its kind that the change makes.
        w.run(0.05)
        local real = w.rt._colour
        w.rt._colour = function(self, row)
            w.broken[name] = true
            real(self, row)
            w.broken[name] = nil
        end
        w.run(4, function(ok) T.truthy(ok, name .. " did not stop the homes") end)
        w.rt._colour = nil
        w.run(14)
        T.truthy(w.shell() == room and w.rt.inside == ID and not w.held, name .. ": same room, player free")
        T.equal(join(w.seen()), "sage white white white", name)
        T.equal(w.count(), #room.list, name .. ": nothing left behind")
    end
end)

T.test("another finish, size or window meanwhile: the job is dropped, the room is what the home says", function()
    local cases = {
        { "colour", function(h) h.finish.walls = "blue" end, "blue blue blue blue" },
        { "stone", function(h) h.finish.walls = "white_stone" end },
        { "size", function(h) h.w = 7 end, "white white white white" },
        { "windows", function(h) h.finish.windows = "b0.00wn" end },
        { "target", function(h) h.finish.walls = "sage" end, "sage sage sage sage" },
    }
    for _, c in ipairs(cases) do
        local w = world()
        w.run(3)
        w.paint:start(ID, "sage")
        w.paint:done(ID, 1)
        w.run(3)
        c[2](w.home)
        T.equal(w.paint:job(ID), nil, c[1])
        T.equal(select(2, w.paint:done(ID, 2)), "no_job")
        w.run(3)
        T.truthy(w.store:get(ID, "paint") ~= nil, c[1] .. ": not forgotten at once")
        w.run(9)
        T.equal(w.store:get(ID, "paint"), nil, c[1])
        T.truthy(w.logged("PAINT|DROPPED"), c[1])
        if c[3] then T.equal(join(w.seen()), c[3], c[1]) else w.seen() end
        T.equal(w.count(), #w.shell().list, c[1])
        T.equal(w.set, 0, c[1])
    end
end)

T.test("a home that is another one for a moment keeps its job; another floor does not touch it", function()
    local w = world()
    w.run(3)
    w.paint:start(ID, "sage")
    w.paint:done(ID, 1)
    w.home.w = 7
    w.run(2)
    w.home.w = 6
    w.run(8)
    T.equal(w.paint:job(ID).done, 1)
    w.home.finish.floor = "travertine"
    w.run(8)
    T.equal(w.paint:job(ID).done, 1)
    T.equal(join(w.seen()), "sage white white white")
end)

T.test("a finish that is refused is given later, and a stop in between loses nothing", function()
    local w = world()
    w.run(3)
    local room = w.shell()
    w.paint:start(ID, "sage")
    w.no_finish = true
    for n = 1, 4 do T.truthy(w.paint:done(ID, n)) end
    w.run(12)
    T.equal(w.home.finish.walls, "white")
    T.equal(join(w.seen()), "sage sage sage sage")
    T.equal(w.paint:job(ID).done, 4)
    T.truthy(w.set <= 4, "not asked every tick")
    w.rt:release()
    w.start()
    w.no_finish = false
    w.run(4)
    T.equal(w.home.finish.walls, "sage")
    T.equal(w.store:get(ID, "paint"), nil)
    T.truthy(w.shell() ~= room and w.shell().done)
end)

T.test("a save that will not write keeps the work in memory and writes it later; another save, a sale are seen at once", function()
    local w = world()
    w.run(3)
    w.paint:start(ID, "sage")
    w.saves = false
    T.truthy(w.paint:done(ID, 1))
    T.equal(w.paint:job(ID).done, 1)
    w.saves = true
    w.run(7)
    local kept = w.blocks
    w.rt:release()
    w.start()
    T.equal(w.paint:job(ID).done, 1, "written by itself")
    w.blocks, w.core.gen = {}, 2
    w.store:tick(0)
    T.equal(w.paint:job(ID), nil, "another save")
    w.run(3)
    T.equal(join(w.seen()), "white white white white")
    w.blocks, w.core.gen = kept, 3
    w.store:tick(0)
    T.equal(w.paint:job(ID).done, 1)
    w.core.state.owned[ID] = nil
    T.equal(w.paint:job(ID), nil, "sold")
    w.run(1)
    T.equal(next(w.paint.jobs), nil)
end)

T.test("a damaged text is erased, the front wall may have gained or lost its door, and the text stays short", function()
    local w = world()
    w.run(3)
    for _, text in ipairs({ "x", "t=sage", "d=f1,f=white,s=600x500,t=marble,w=0" }) do
        w.store:set(ID, "paint", text)
        T.equal(w.paint:job(ID), nil)
        w.run(1)
        T.equal(w.store:get(ID, "paint"), nil, text)
    end
    -- Written with a door that opens (two stretches in front), read without: only a wall all painted counts.
    w.store:set(ID, "paint", "d=f11r0b1l0,f=white,s=600x500,t=sage,w=0")
    T.equal(w.paint:job(ID).done, 2)
    w.store:set(ID, "paint", "d=f10r0b1l0,f=white,s=600x500,t=sage,w=0")
    T.equal(w.paint:job(ID).done, 1)
    local most = 0
    for _, c in ipairs({ { 25, 25, "b-10.00wn;b-6.00wn;b-2.00wn;b2.00wn;b6.00wn;b10.00wn;l5.00bn;r5.00bn" }, { 6, 5, "" } }) do
        local v = world({ w = c[1], d = c[2], finish = { walls = "white", floor = "oak", ceiling = "white", light = "warm", windows = c[3] } })
        T.truthy(v.paint:start(ID, "sage"))
        most = math.max(most, #v.store:get(ID, "paint"))
        vise.log("PAINT TEXT " .. #v.store:get(ID, "paint") .. " " .. v.store:get(ID, "paint") .. " stretches=" .. #v.paint:plan(ID))
    end
    T.truthy(most <= 80, "short: " .. most)
end)

T.test("a stop while a wall changes leaves nothing behind, and a piece that comes after it is taken away", function()
    local w = world({ delay = 2 })
    enter(w)
    w.paint:start(ID, "sage")
    w.paint:done(ID, 2)
    w.run(0.5)
    T.truthy(w.shell().swap ~= nil)
    w.me = { x = 5000, y = 0, z = 0, h = 0 }
    w.rt.inside = nil
    w.run(6)
    T.equal(w.count(), 0)
end)
