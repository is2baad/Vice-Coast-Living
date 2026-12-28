-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The tenant in person and the scenes of a conflict. The game is a small made-up one: people of its own, people asked for
-- who come a moment later without a handle, and calls that fail when asked to. The tenants module is a fake with the
-- interface of reports/tenants/DESIGN.md. The question behind most tests: is anybody of ours left, was anybody of the
-- game touched?
local T = require("vise_test")
local P = require("vcl_people")
local Port = require("vcl_people_port")

local FLOOR = 50
local goes = 0
local BOXES = {
    prop_am_sofa_07a_3s = { bb_min = { -1.22, -0.41, 0 }, bb_max = { 1.22, 0.39, 0.86 } },
    prop_am_bed_queen_02a = { bb_min = { -1.01, -2.42, 0 }, bb_max = { 0.96, 0, 1.16 } },
    prop_am_fridge_01 = { bb_min = { -0.4, -0.4, 0 }, bb_max = { 0.4, 0.4, 1.9 } },
}
local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- A world. The home "h1" is a room of 10 x 8 whose front wall is y = 0, its door outside at y = -1.5; the street is y < -1.
local function world(opts)
    opts = opts or {}
    local w = { t = 0, timer = 1000000, peds = {}, queue = {}, next = 1, calls = {}, count = {}, broken = {}, touched = {}, removed = 0,
        me = { x = 0, y = -3, z = FLOOR + 1, h = 0, well = true, dead = false, vehicle = false }, hour = 15, lines = {}, said = {},
        opened = {}, told = {}, on = { people = true, hostile = true }, note = opts.note or {}, bad = {}, gen = 1, delay = 0.4, most = 0,
        ready = true, near = { "h1" }, sc = nil, con = nil, roof = false, asked = {}, orders = {} }
    local port = {}
    w.port = port
    local function own(h) local p = w.peds[h] if p and not p.ours then w.touched[#w.touched + 1] = h end return p end
    local function def(name, fn)
        port[name] = function(...)
            w.count[name] = (w.count[name] or 0) + 1
            local b = w.broken[name]
            if b == true or (type(b) == "number" and w.count[name] == b) then
                if w.half and name == "ask" then fn(...) end        -- the call did its work, then failed
                error("the game refused " .. name)
            end
            return fn(...)
        end
    end
    local function ped(h, model)
        local p = own(h)
        if not p or p.model ~= model then return nil end
        return p
    end
    def("player", function() if w.nobody then return nil end local m = {} for k, v in pairs(w.me) do m[k] = v end return m end)
    def("blocked", function() return w.stop, w.unsure end)
    def("hour", function() return w.hour end)
    def("now", function() return w.timer + math.floor(w.t * 1000) end)
    def("pressed", function() return w.e == true end)
    def("model", function(name) return not w.bad[name] end)
    def("load", function() return true end)
    def("release", function() end)
    def("ask", function(kind, model, x, y, z, h)
        w.asked[#w.asked + 1] = { kind = kind, model = model, x = x, y = y, z = z }
        if w.refuse then return false end
        if not w.never then w.queue[#w.queue + 1] = { at = w.t + w.delay, kind = kind, model = model, x = x, y = y, z = z, h = h } end
        return true
    end)
    def("find", function(kind, model, x, y, z, r)
        local out = {}
        for h, p in pairs(w.peds) do
            if p.kind == kind and p.model == model and math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2 + (p.z - z) ^ 2) <= r then
                out[#out + 1] = { handle = h, x = p.x, y = p.y, z = p.z, hidden = p.hidden == true }
            end
        end
        return out
    end)
    def("where", function(h, model)
        local p = w.peds[h]
        if not p or p.model ~= model then return false end
        return p.x, p.y, p.z, p.h
    end)
    def("dress", function(_, h, model) local p = ped(h, model) if not p then return false end p.hidden = false return true end)
    def("remove", function(_, h, model)
        local p = ped(h, model)
        if not p then return false end
        if w.sticky then return true end
        p.dying = true
        for _, q in pairs(w.peds) do if q.car == h then w.crash = true end end
        return true
    end)
    def("tell", function(h) return "h" .. h end)
    def("from", function(s) return type(s) == "string" and tonumber(s:match("^h(%d+)$")) or nil end)
    def("health", function(h, model) local p = w.peds[h] return p and p.model == model and p.hp or nil end)
    local function order(name, fn)
        def(name, function(h, model, ...)
            local p = ped(h, model)
            if not p then return false end
            p.task = name
            w.orders[#w.orders + 1] = name
            if fn then fn(p, ...) end
            return true
        end)
    end
    order("pose_at", function(p, name, x, y, z, h)
        p.pose = not (w.no_pose and w.no_pose(name)) and name or nil
        if p.pose and not (w.on_feet and w.on_feet(name)) then p.x, p.y, p.z, p.h = x, y, z, h end
    end)
    order("pose", function(p, name) p.pose = not (w.no_pose and w.no_pose(name)) and name or nil end)
    def("posing", function(h, _, name) return w.peds[h] ~= nil and w.peds[h].pose == name end)
    order("still")
    order("face", function(p) p.h = math.atan2(-(w.me.x - p.x), w.me.y - p.y) end)
    order("go", function(p, stop, run) p.stop, p.run = stop, run end)
    order("leave", function(p, run) p.run = run end)
    order("hostile", function(p, armed) p.armed = armed end)
    order("fight")
    order("seat", function(p, car) p.car = car end)
    order("out", function(p) p.car = nil end)
    order("drive", function(p, car, _, x, y, z, speed) local c = w.peds[car] c.to = { x = x, y = y } c.speed = speed end)
    order("brake", function(p, car) w.peds[car].to = nil end)
    def("aboard", function(h) return w.stolen == h end)
    def("ray", function(ax, ay, az, bx, by, bz)
        -- The floor everywhere; the front wall of the home (y = 0, 3 m high) parts the room and the street.
        if az > FLOOR and bz <= FLOOR and not w.no_floor then
            local k = (FLOOR - az) / (bz - az)
            return ax + (bx - ax) * k, ay + (by - ay) * k, FLOOR
        end
        if w.roof and bz > FLOOR + 5 then return ax, ay, FLOOR + 5 end
        if (ay < 0) ~= (by < 0) and math.abs(ax) < 6 then return ax, 0, az end
        return nil
    end)
    local row = { id = "h1", person = { name = "Ana Cole", first = "Ana", sex = "f", age = 41, look = 7, household = 1 }, trust = 50, anger = 10 }
    w.row = row
    w.tenants = {
        list = function() return w.row and { w.row } or {} end,
        get = function(_, id) return w.row and w.row.id == id and w.row or nil end,
        scene = function(_, id) return w.sc end,
        conflict = function(_, id) return w.con end,
        wish = function() return nil end,
        scene_done = function(_, id, uid, outcome)
            if w.deaf then error("tenants are deaf") end
            w.told[#w.told + 1] = outcome
            w.sc = nil
        end,
    }
    w.pieces = opts.pieces or { { model = "prop_am_sofa_07a_3s", x = 3, y = 5, z = FLOOR, h = 0 },
        { model = "prop_am_bed_queen_02a", x = -3, y = 7, z = FLOOR, h = 0 }, { model = "prop_am_fridge_01", x = 4, y = 7.4, z = FLOOR, h = 0 } }
    function w.make()
        w.people = P.new({
            port = port, rules = { on = function(_, k) return w.on[k] end }, tenants = w.tenants,
            near = function() return w.near end,
            home = function(id)
                if not w.ready and w.gone then return nil end
                return { id = id, ready = w.ready, inside = function(x, y, z) return math.abs(x) < 5 and y > 0 and y < 8 and math.abs(z - FLOOR - 1) < 2 end,
                    door = { x = 0, y = -1.5, z = FLOOR + 1, h = 0 }, pieces = w.pieces, frame = { x = 0, y = 0, z = FLOOR, heading = 0 }, w = 10, d = 8 }
            end,
            def = function(m) return BOXES[m] end, random = function() return w.dice or 0.9 end,
            log = function(s) w.lines[#w.lines + 1] = s end, hint = function(t) w.hint = t end,
            say = function(t) w.said[#w.said + 1] = t end, open = function(id) w.opened[#w.opened + 1] = id w.busy = true end,
            busy = function() return w.busy == true end, taken = function() return false end, gen = function() return w.gen end,
            note = { get = function() return w.note end, set = function(t) if w.no_disk then error("disk") end w.note = t w.wrote = (w.wrote or 0) + 1 end },
            on_hurt = function(_, dead) w.hurt = dead and "dead" or "hurt" end,
        })
        return w.people
    end
    w.make()
    -- The game itself, between two ticks.
    function w.game(dt)
        w.t = w.t + dt
        for i = #w.queue, 1, -1 do
            local q = w.queue[i]
            if w.t >= q.at then
                table.remove(w.queue, i)
                w.peds[w.next] = { ours = true, kind = q.kind, model = q.model, x = q.x + 0.1, y = q.y, z = q.z, h = q.h, hp = 200, hidden = true }
                w.next = w.next + 1
            end
        end
        for h, p in pairs(w.peds) do
            if p.dying then w.peds[h] = nil w.removed = w.removed + 1
            elseif p.ours and p.hp > 0 then
                local d = dist(p, w.me)
                local v = p.run and 5 or 1.4
                if p.car then p.x, p.y = w.peds[p.car].x, w.peds[p.car].y
                elseif p.task == "go" and d > p.stop then p.x, p.y = p.x + (w.me.x - p.x) / d * v * dt, p.y + (w.me.y - p.y) / d * v * dt
                elseif p.task == "leave" and d > 0 then p.x, p.y = p.x - (w.me.x - p.x) / d * v * dt, p.y - (w.me.y - p.y) / d * v * dt end
                if p.to then
                    local k = math.sqrt((p.to.x - p.x) ^ 2 + (p.to.y - p.y) ^ 2)
                    if k > 0.5 then p.x, p.y = p.x + (p.to.x - p.x) / k * p.speed * dt, p.y + (p.to.y - p.y) / k * p.speed * dt end
                end
            end
        end
        w.most = math.max(w.most, w.ours())
    end
    function w.ours(kind)
        local n = 0
        for _, p in pairs(w.peds) do if p.ours and (not kind or p.kind == kind) then n = n + 1 end end
        return n
    end
    function w.run(seconds, each, step)
        step = step or 0.1
        for i = 1, math.floor(seconds / step + 0.5) do
            goes = goes + 1
            if goes % 200 == 0 then T.wait(1) end           -- the host counts the steps of one go
            w.game(step)
            if each then each(i * step) end
            w.people:tick(step)
            w.e = false
        end
    end
    function w.one() for h, p in pairs(w.peds) do if p.ours then return p, h end end return nil end
    function w.press() w.e = true w.run(0.1) end
    function w.stranger(model, x, y, more)
        w.peds[w.next] = { kind = "ped", model = model, x = x, y = y, z = FLOOR + 1, h = 0, hp = 200 }
        for k, v in pairs(more or {}) do w.peds[w.next][k] = v end
        w.next = w.next + 1
        return w.next - 1
    end
    function w.logged(text) for _, l in ipairs(w.lines) do if l:find(text, 1, true) then return true end end return false end
    -- Enters the room.
    function w.enter() w.me.x, w.me.y, w.me.h = 0, 1.5, 0 end
    -- In the street, his back to the door: nobody appears before his eyes.
    function w.street(y) w.me.x, w.me.y, w.me.h = 0, y, math.pi end
    function w.due(kind) w.sc, w.con = { uid = 5, level = 2, kind = kind }, { uid = 5, level = 2 } end
    return w
end
-- Nobody left, nobody of the game touched, the player's E given back.
local function clean(w, seconds)
    w.run(seconds or 3)
    T.equal(w.ours(), 0)
    T.equal(#w.queue, 0)
    T.equal(#w.touched, 0)
    T.equal(w.crash, nil)
    T.equal(w.hint, nil)
    T.equal(#w.people.recs, 0)
end

-- PRESENCE

T.test("the tenant is there when the owner comes, on the sofa in the afternoon, and greets him once", function()
    local w = world()
    w.run(3)
    T.equal(w.ours(), 1)
    T.equal(w.one().hidden, false)
    T.equal(#w.said, 0)
    w.enter()
    w.run(8)
    local p = w.one()
    T.near(p.z, FLOOR + 0.45, 0.02)
    T.truthy(p.pose:find("sofa"))
    T.equal(#w.said, 1)
    T.truthy(w.said[1]:find("^Ana: "))
    w.run(30)
    T.equal(#w.said, 1)
    T.equal(w.most, 1)
    T.equal(#w.touched, 0)
end)

-- Seen in game with the player on 27 Dec 2026: a chair that stops people is never sat on.
T.test("a tenant sits on a chair that is drawn back for him, and it stands as before whatever takes him away", function()
    local Living = require("vcl_living")
    BOXES.prop_am_chair_modern_12a = { bb_min = { -0.33, -0.39, 0 }, bb_max = { 0.33, 0.24, 0.80 } }
    local function room()
        local p = { uid = 4, model = "prop_am_chair_modern_12a", x = 2, y = 5, z = FLOOR, h = 0 }
        local w = world({ pieces = { p } })
        w.object = { x = 2, y = 5, solid = true }
        w.on_feet = function() return w.object.solid end
        Living.prop = {
            at = function() return p end,
            solid = function(_, _, on) w.object.solid = on end,
            place = function(_, _, x, y) w.object.x, w.object.y = x, y end,
            boxes = function() return { { x = 2, y = 5 - 0.06 - 0.65, z = FLOOR, heading = 0, hx = 0.65, hy = 0.65, zmin = FLOOR, zmax = FLOOR + 0.75 } } end,
        }
        w.hour = 21
        return w
    end
    local function back(w, why)
        T.near(w.object.y, 5, 0.001, why) T.equal(w.object.solid, true, why) T.equal(#w.people.chairs, 0, why)
    end
    local ways = {
        street = function(w) w.street(-60) w.near = {} end,
        lease = function(w) w.row = nil end,
        switch = function(w) w.on.people = false end,
        killed = function(w) w.one().hp = 0 w.run(1) w.street(-60) w.near = {} end,
        unload = function(w) w.people:unload() back(w, "at once") end,
    }
    for why, away in pairs(ways) do
        local w = room()
        w.enter() w.run(8)
        T.truthy(w.logged("POSE|taken|sit_chair") or w.one().pose == "sit_chair", why .. ": " .. table.concat(w.lines, " "))
        T.near(w.object.y, 5.35, 0.02, why) T.equal(w.object.solid, false, why)
        T.near(w.one().y, 5.35 - 0.115, 0.06, why)
        away(w)
        if why ~= "unload" then w.run(3) back(w, why) end
    end
    -- the game refuses every pose: he stands, and the chair is a chair again
    local w = room()
    w.no_pose = function() return true end
    w.enter() w.run(20)
    w.one().x = 0
    w.run(1) back(w, "refused")
    -- without the furniture's own objects: as before
    w = room()
    Living.prop, w.on_feet = nil, nil
    w.enter() w.run(8)
    T.equal(w.one().pose, "sit_chair") T.near(w.object.y, 5, 0.001)
end)

T.test("at night he is in bed", function()
    local w = world()
    w.hour = 2
    w.run(3)
    w.enter()
    w.run(4)
    T.equal(w.one().pose, "lying_beachchair_flat_sunbathe_faceup")
    T.near(w.one().z, FLOOR + 0.61, 0.02)
end)

T.test("the same person has the same looks every time; sex and age decide, nothing else", function()
    local function first()
        local w = world()
        w.run(3)
        return w.one().model
    end
    T.equal(first(), first())
    T.truthy(first():find("^a_f_x_"))
    T.truthy(P.looks("m", 22, 4)[1]:find("^a_m_y_"))
    T.truthy(P.looks("m", 70, 4)[1]:find("^a_m_o_"))
    for look = 0, 40 do
        for _, name in ipairs(P.looks("f", 45, look)) do T.truthy(name:find("^a_f_")) end
    end
end)

T.test("a refused model gives way to the next one, and he keeps that one", function()
    local w = world()
    local list = P.looks("f", 41, 7)
    w.bad[list[1]], w.bad[list[2]] = true, true
    w.run(3)
    T.equal(w.one().model, list[3])
end)

T.test("no model at all: nobody, no error, and the game is left in peace", function()
    local w = world()
    w.port.model = function() w.count.model = (w.count.model or 0) + 1 return false end
    w.run(60)
    T.equal(#w.asked, 0)
    T.equal(w.people.errors, 0)
    T.truthy(w.count.model < 40)
end)

T.test("a game that never brings anybody is asked a few times, then left alone", function()
    local w = world()
    w.never = true
    w.run(600)
    T.truthy(#w.asked >= 2 and #w.asked <= 7, "asked " .. #w.asked)
    T.equal(w.ours(), 0)
end)

-- Seen in the log of 27 December 2026: five times nobody came, and the next try waited 45 seconds, at the same place.
T.test("nobody came: the log says why, and he is asked for again soon, elsewhere", function()
    local w = world()
    w.never = true
    w.enter()
    w.run(12)
    T.equal(#w.asked, 1)
    T.truthy(w.logged("NOSHOW|nobody came|"), table.concat(w.lines, "\n"))
    w.never = false
    w.run(9)
    T.equal(#w.asked, 2, "he is asked for again within seconds")
    local a, b = w.asked[1], w.asked[2]
    T.truthy(dist(a, b) >= P.APART, "not where the first one may still come")
    T.equal(w.ours(), 1)
    w.run(60)
    T.equal(w.ours(), 1)
    T.equal(w.most, 1)
end)

T.test("the first one comes at last, when another was asked for: only one is ever seen", function()
    local w = world()
    w.delay = 20
    w.enter()
    w.run(13)
    w.delay = 0.4
    w.run(40, function() local n = 0 for _, p in pairs(w.peds) do if p.ours and not p.hidden and not p.dying then n = n + 1 end end T.truthy(n <= 1, "seen twice") end)
    T.equal(w.ours(), 1)
    T.equal(#w.people.recs, 1)
end)

T.test("he came far under the room: he is found, brought to his place, and nobody of the game is moved", function()
    local w = world()
    local moved = {}
    w.port.bring = function(h, model, x, y, z)
        local p = w.peds[h]
        T.truthy(p.ours, "one of the game")
        moved[#moved + 1] = p.z
        p.x, p.y, p.z = x, y, z
        return true
    end
    w.stranger("a_m_x_aa_genpop_casual_mixed_mid_00", 0, 3, { z = FLOOR - 20 })
    w.enter()
    w.run(1.2, function() for _, q in ipairs(w.queue) do if q.z > FLOOR - 10 then q.z = q.z - 20 end end end)
    w.run(8)
    T.equal(#moved, 1)
    T.equal(#w.asked, 1)
    T.truthy(w.logged("ASTRAY|"))
    T.equal(w.people:present("h1")[1].state ~= "coming", true)
    T.equal(w.ours(), 1)
end)

T.test("asked for at the door, he is not sent away while the owner goes in", function()
    local w = world()
    w.delay = 3
    w.run(1.5)
    T.equal(#w.asked, 1)
    w.busy, w.me.y = true, -40                      -- the passage takes the owner through nowhere
    w.run(4)
    w.busy = false
    w.enter()
    w.run(4)
    T.equal(#w.asked, 1)
    T.equal(w.logged("|far"), false)
    T.equal(w.ours(), 1)
    -- A menu left open far away keeps nobody.
    w.busy, w.me.y = true, -40
    w.run(P.PASSAGE + 2)
    T.equal(w.ours(), 0)
end)

T.test("far away, he is taken away; back, he is one person", function()
    local w = world()
    for _ = 1, 4 do
        w.me.x, w.me.y = 0, -3
        w.run(4)
        T.equal(w.ours(), 1)
        w.me.y = -40
        w.run(3)
        T.equal(w.ours(), 0)
    end
    T.equal(w.most, 1)
end)

T.test("gone before he came: he is taken away when he arrives", function()
    local w = world()
    w.delay = 6
    w.run(1.5)
    T.equal(#w.asked, 1)
    w.me.y = -40
    w.run(12)
    T.equal(#w.asked, 1)
    clean(w)
end)

T.test("the end of the lease, another tenant, the room taken down, the switch: he leaves at once", function()
    for _, what in ipairs({ "lease", "other", "room", "home", "switch", "clear" }) do
        local w = world()
        w.run(3)
        local _, h = w.one()
        T.truthy(h)
        if what == "lease" then w.row = nil
        elseif what == "other" then w.row.person = { name = "Bob", first = "Bob", sex = "m", age = 30, look = 2 }
        elseif what == "room" then w.ready = false
        elseif what == "home" then w.near = {}
        elseif what == "switch" then w.on.people = false
        else w.people:clear("h1") w.near = {} end
        w.run(1.6)
        T.equal(w.peds[h], nil, what)
        if what ~= "other" then clean(w) end
    end
end)

T.test("no floor there yet: nobody falls, he comes when the room is whole", function()
    local w = world()
    w.no_floor = true
    w.run(5)
    T.equal(#w.asked, 0)
    w.no_floor = false
    w.run(5)
    T.equal(w.ours(), 1)
end)

T.test("a pose the game refuses, or takes while he stays on his feet, gives way to another; without any he stands", function()
    local w = world()
    w.no_pose = function(name) return name == "sit_sofa_leftside" or name == "sit_sofa_rightside" end
    w.on_feet = function(name) return name == "sit_sofa_middle" end
    w.run(3)
    w.enter()
    w.run(25)
    local p = w.one()
    T.equal(w.ours(), 1)
    T.truthy(p.task == "still" or p.pose ~= nil)
    w = world({ pieces = {} })
    w.no_pose = function() return true end
    w.run(14)
    T.equal(w.one().task, "still")
    w.enter()
    w.run(3)
    T.equal(#w.said, 1)
end)

T.test("an empty home, and one of the household", function()
    local w = world({ pieces = {} })
    w.run(5)
    T.equal(w.one().task, "pose")
    w = world()
    w.row.person.household, w.dice = 3, 0.1
    w.run(10)
    T.equal(w.ours(), 2)
    w.me.y = -40
    clean(w)
    T.equal(w.most, 2)
end)

T.test("E near him opens the page; the key is said to be ours only then", function()
    local w = world()
    w.run(3)
    w.enter()
    w.run(3)
    T.equal(w.people:key(), false)
    local p = w.one()
    w.me.x, w.me.y, w.me.h = p.x, p.y - 1.4, 0
    w.run(1)
    T.equal(w.hint, "E   Talk to Ana")
    T.equal(w.people:key(), true)
    w.press()
    T.equal(w.opened[1], "h1")
    w.run(1)
    T.equal(w.hint, nil)
end)

T.test("his mood follows the relation", function()
    for _, c in ipairs({ { 80, 0, "warm" }, { 50, 0, "polite" }, { 10, 0, "cold" }, { 50, 90, "tense" } }) do
        local w = world()
        w.row.trust, w.row.anger = c[1], c[2]
        w.run(3)
        w.enter()
        w.run(5)
        local ok = false
        for _, l in ipairs(P.LINES[c[3]]) do if w.said[1] == "Ana: " .. l then ok = true end end
        T.truthy(ok, c[3])
    end
end)

T.test("killed: told once, taken away, not back at once", function()
    local w = world()
    w.run(3)
    w.enter()
    w.run(3)
    w.one().hp = 0
    w.run(1)
    T.equal(w.hurt, "dead")
    w.run(25)
    T.equal(w.ours(), 0)
    w.run(60)
    T.equal(w.ours(), 0)
end)

T.test("somebody of the game who looks the same is never taken for him, nor touched", function()
    local w = world()
    local model = P.looks("f", 41, 7)[1]
    local a = w.stranger(model, 3, 3.6)
    local b = w.stranger(model, 0, -4)
    w.run(12)
    w.enter()
    w.run(5)
    w.me.y = -60
    w.run(60)
    T.equal(#w.touched, 0)
    T.truthy(w.peds[a] and w.peds[b])
    T.equal(w.ours(), 0)
end)

-- SCENES

T.test("waiting: he stands by the door, says his lines, and goes; told once", function()
    local w = world()
    w.street(-20)
    w.due("wait")
    w.run(5)
    T.equal(w.ours(), 1)
    w.me.y = -6
    w.run(70)
    T.equal(#w.told, 1)
    T.equal(w.told[1], "gone")
    T.truthy(w.said[1]:find("^Ana: "))
    w.near = {}
    clean(w, 30)
end)

T.test("a fight: a warning first, then time, then blows; beaten, he gives up and leaves", function()
    local w = world()
    w.street(-20)
    w.due("fight")
    local first, blow
    w.run(60, function(t)
        if not first and #w.said > 0 then first = t end
        if not blow and w.orders[#w.orders] == "fight" then blow = t w.one().hp = 40 end
    end)
    T.truthy(first and blow and blow - first >= P.GRACE - 0.3, tostring(first) .. " " .. tostring(blow))
    T.equal(w.told[1], "won")
    T.equal(#w.told, 1)
    w.near = {}
    clean(w, 30)
end)

T.test("talking stops it: nobody strikes while the page is open, and a settled conflict ends the scene", function()
    for _, way in ipairs({ "seen", "pay" }) do
        local w = world()
        w.street(-20)
        w.due("fight")
        w.run(14, function()
            local p = w.one()
            if p and p.task == "go" and #w.opened == 0 then
                w.me.h = math.atan2(-(p.x - w.me.x), p.y - w.me.y)
                w.e = true
            end
        end)
        w.run(20)
        T.equal(#w.opened, 1)
        for _, o in ipairs(w.orders) do T.truthy(o ~= "fight") end
        if way == "pay" then w.people:settled("h1", "pay") else w.sc = nil end          -- heard: the conflict goes on, the scene does not
        w.busy = false
        w.run(2)
        T.equal(w.told[1], way == "pay" and "paid" or "talked")
        w.near = {}
        clean(w, 30)
    end
end)

T.test("running away ends it", function()
    local w = world()
    w.street(-20)
    w.due("gang")
    w.run(4)
    T.equal(w.ours(), 2)
    w.run(20, function() w.me.y = w.me.y - 0.75 end)
    T.equal(w.told[1], "fled")
    w.near = {}
    clean(w)
end)

T.test("an ambush: two or three, one weapon at most and never the tenant's", function()
    for _, dice in ipairs({ 0.1, 0.9 }) do
        local w = world()
        w.dice = dice
        w.me.y = -30
        w.due("ambush")
        w.run(14)
        T.equal(w.ours(), dice < 0.4 and 3 or 2)
        local armed = 0
        for _, p in pairs(w.peds) do
            if p.armed then armed = armed + 1 T.truthy(p.model ~= P.looks("f", 41, 7)[1]) end
        end
        T.equal(armed, 1)
        w.me.dead = true
        w.run(1)
        T.equal(w.told[1], "lost")
        w.near = {}
        clean(w)
    end
end)

T.test("nobody is ambushed under a roof, in a car, in a menu, at home, with the switch off or on a mission", function()
    for _, what in ipairs({ "roof", "car", "menu", "home", "switch", "mission", "unsure" }) do
        local w = world()
        w.me.y = -30
        w.due("ambush")
        if what == "roof" then w.roof = true elseif what == "car" then w.me.vehicle, w.me.well = true, false elseif what == "menu" then w.busy = true
        elseif what == "home" then w.enter() w.row.person.sex = "f" elseif what == "switch" then w.on.hostile = false
        elseif what == "mission" then w.stop = "mission" else w.stop, w.unsure = "mission unknown", true end
        w.run(12)
        T.equal(w.people:active(), false, what)
        T.equal(#w.told, 0, what)
    end
end)

T.test("followed on foot, then by car along the way the player drove; the car goes too", function()
    local w = world()
    w.me.y = -30
    w.due("follow")
    w.run(8)
    T.equal(w.ours("ped"), 1)
    w.me.vehicle, w.me.well, w.me.h = true, false, math.pi
    w.run(14, function() w.me.y = w.me.y - 0.8 end)
    T.equal(w.ours("car"), 1)
    T.truthy(w.one())
    local seated = false
    for _, p in pairs(w.peds) do if p.car then seated = true end end
    T.truthy(seated)
    w.run(5, function() w.me.y = w.me.y - 0.5 end)
    w.near = {}
    w.stop = "mission"
    clean(w)
    T.equal(w.told[1], "gone")
end)

T.test("no car to be had: he stays on foot and loses him", function()
    local w = world()
    w.bad[P.CARS[1]] = true
    w.me.y = -30
    w.due("follow")
    w.run(6)
    w.me.vehicle, w.me.well, w.me.h = true, false, math.pi
    w.run(20, function() w.me.y = w.me.y - 1 end)
    T.equal(w.told[1], "fled")
    clean(w)
end)

T.test("a car the player took is left to him until he gets out", function()
    local w = world()
    w.me.y = -30
    w.due("follow")
    w.run(6)
    w.me.vehicle, w.me.well, w.me.h = true, false, math.pi
    w.run(14, function() w.me.y = w.me.y - 0.8 end)
    for h, p in pairs(w.peds) do if p.kind == "car" then w.stolen = h end end
    w.stop = "mission"
    w.run(6)
    T.equal(w.ours("ped"), 0)
    T.equal(w.ours("car"), 1)
    w.stolen = nil
    clean(w)
end)

T.test("he is never twice: a scene takes him out of his home first", function()
    local w = world()
    w.run(3)
    T.equal(w.ours(), 1)
    w.street(-14)
    w.due("wait")
    local most = 0
    w.run(30, function() most = math.max(most, w.ours()) end)
    T.truthy(w.people:active())
    T.equal(most, 1)
end)

T.test("mission, death, arrest, teleport, save, switch: the scene is over at once and nobody stays", function()
    for _, what in ipairs({ "mission", "death", "arrest", "teleport", "save", "switch", "no player", "unload" }) do
        for _, at in ipairs({ 2.3, 3, 8, 20 }) do          -- asked for, just there, talking, fighting
            local w = world()
            w.street(-20)
            w.due("gang")
            w.run(at)
            T.truthy(w.people:active())
            T.truthy(w.ours() + #w.queue >= 2)
            w.near = {}
            if what == "mission" or what == "arrest" then w.stop = what elseif what == "death" then w.me.dead = true
            elseif what == "teleport" then w.me.x = 5000 elseif what == "save" then w.gen = 2 w.sc = nil elseif what == "switch" then w.on.hostile = false
            elseif what == "no player" then w.nobody = true else w.people:unload() w.sc = nil end
            w.sc = nil
            clean(w, 4)
            if what == "save" then T.equal(#w.told, 0) else T.truthy(#w.told <= 1) end
        end
    end
end)

T.test("a scene is never started again, even when the tenants did not hear", function()
    local w = world()
    w.street(-20)
    w.due("wait")
    w.deaf = true
    w.run(75)
    local n = #w.asked
    w.run(200)
    local again = 0
    for i = n + 1, #w.asked do if w.asked[i].y < 0 then again = again + 1 end end
    T.equal(again, 0)
end)

-- ERRORS

local CALLS = { "player", "blocked", "hour", "now", "model", "load", "release", "ask", "find", "where", "dress", "remove", "tell", "health",
    "pose_at", "pose", "posing", "still", "face", "go", "leave", "hostile", "fight", "ray", "pressed", "seat", "out", "drive", "brake", "aboard" }

T.test("an error in any single call, at any time: nobody is left once the game answers again", function()
    -- What goes on when the call fails: each ends with somebody still there or being taken away.
    local PLAYS = {
        home = function(w)
            w.run(4)
            w.enter()
            w.run(4)
            local p = w.one()
            if p then w.me.x, w.me.y, w.me.h = p.x, p.y - 1.4, 0 end
            w.run(2)
        end,
        bare = function(w)
            w.pieces, w.no_pose = {}, function(name) return name ~= "stand_wait" and w.t < 9 end
            w.run(5)
            w.enter()
            w.run(9)
        end,
        dull = function(w)
            w.pieces, w.no_pose = {}, function() return true end
            w.run(14)
        end,
        wait = function(w)
            w.street(-20)
            w.due("wait")
            w.run(4)
            w.me.y = -7
            w.run(6)
            w.me.x, w.me.y = 6, -4
            w.run(24)
        end,
        gang = function(w)
            w.street(-20)
            w.due("gang")
            w.run(17)
            for _, p in pairs(w.peds) do p.hp = 30 end
            w.run(4)
        end,
        follow = function(w)
            w.street(-30)
            w.due("follow")
            w.run(9)
            w.me.vehicle, w.me.well = true, false
            w.run(12, function() w.me.y = w.me.y - 0.8 end)
            w.run(5)
            w.me.vehicle, w.me.well = false, true
            w.run(2)
        end,
    }
    local missed = {}
    for _, name in ipairs(CALLS) do
        local reached = 0
        for kind, play in pairs(PLAYS) do
            for _, nth in ipairs({ 1, 2, 5 }) do
                local w = world()
                w.half = nth == 2
                w.broken[name] = nth
                play(w)
                T.truthy(w.most <= 3, name .. " " .. kind)
                w.near, w.sc = {}, nil
                w.stop = "mission"
                w.run(50, nil, 0.5)
                if (w.count[name] or 0) >= nth then reached = reached + 1 end
                T.equal(w.ours(), 0, name .. " " .. kind .. " " .. nth)
                T.equal(#w.touched, 0, name)
                T.equal(w.crash, nil, name)
                T.equal(w.hint, nil, name .. " " .. kind .. " " .. nth)
                T.equal(#w.people.recs, 0, name .. " " .. kind .. " " .. nth)
            end
        end
        if reached == 0 then missed[#missed + 1] = name end
    end
    T.equal(table.concat(missed, " "), "")              -- every call did fail at least once
end)

T.test("a call that fails for long: a rest longer and longer, and all is given back when it works again", function()
    for _, name in ipairs({ "where", "remove", "find", "dress", "health", "ray", "tell" }) do
        local w = world()
        w.run(3)
        w.broken[name] = true
        w.enter()
        w.run(40)
        w.near = {}
        w.broken[name] = nil
        clean(w, 60)
        T.truthy(#w.lines < 40, name .. " " .. #w.lines)
    end
end)

T.test("an error during a scene tells the tenants it failed, once", function()
    local w = world()
    w.street(-20)
    w.due("fight")
    w.run(4)
    w.broken.go = true
    w.run(10)
    T.equal(#w.told, 1)
    T.equal(w.told[1], "failed")
    w.near = {}
    clean(w)
end)

T.test("without a disk to write on, he still comes and still goes", function()
    local w = world()
    w.no_disk = true
    w.run(4)
    T.equal(w.ours(), 1)
    w.near = {}
    clean(w)
end)

T.test("an error between two people of a scene: the first one is not lost", function()
    local w = world()
    w.street(-20)
    w.due("gang")
    local real, n = w.port.model, 0
    w.port.model = function(...) n = n + 1 if n == 2 then error("no") end return real(...) end
    w.run(1.5)
    w.near, w.sc = {}, nil
    clean(w, 40)
end)

-- STOP AND START AGAIN

T.test("the script stops: everybody goes in that very moment, and the next start finds nothing to do", function()
    local w = world()
    w.run(3)
    w.people:unload()
    w.game(0.1)
    T.equal(w.ours(), 0)
    w.make()
    w.near = {}
    clean(w)
end)

T.test("after a crash, the next start takes away who was left, wherever he is, and nobody else", function()
    for _, at in ipairs({ 1.2, 3, 9, 16 }) do
        local w = world()
        w.delay = at < 2 and 3 or 0.4
        w.street(-20)
        w.due("gang")
        if at < 5 then w.me.y, w.sc, w.con = -3, nil, nil end
        w.run(at)
        T.truthy(w.ours() + #w.queue > 0)
        local s = w.stranger(P.looks("f", 41, 7)[1], 0.5, -5)
        w.make()                                    -- no unload
        w.near = {}
        w.run(50)
        T.equal(w.ours(), 0, "at " .. at)
        T.equal(#w.touched, 0)
        T.truthy(w.peds[s])
        T.equal(next(w.note), nil)
        if at > 5 then
            T.equal(#w.told, 1)                     -- the scene is not played again
            T.equal(w.told[1], "gone")
        end
    end
end)

T.test("after a crash he is not there twice when the player stands in the room", function()
    local w = world()
    w.enter()
    w.run(6)
    T.equal(w.ours(), 1)
    w.make()
    w.run(20)
    T.equal(w.ours(), 1)
    T.equal(w.most, 1)
end)

T.test("another run of the game: what was noted is of no use any more, nobody is looked for", function()
    local w = world()
    w.run(3)
    local note = w.note
    local w2 = world({ note = note })
    w2.timer = 5
    local s = w2.stranger(P.looks("f", 41, 7)[1], 3, 4, { ours = false })
    w2.near = {}
    w2.run(5)
    T.truthy(w2.peds[s])
    T.equal(#w2.touched, 0)
    T.equal(next(w2.note), nil)
end)

T.test("a damaged note does no harm", function()
    for _, note in ipairs({ { list = 3 }, { t = 1, list = { 5, {}, { m = 4 }, { m = "x", x = 1, y = 2, z = 3, e = {} } } }, { t = "a", list = {} } }) do
        local w = world({ note = note })
        w.run(60)
        T.equal(w.people.errors, 0)
        T.equal(w.ours(), 1)
    end
end)

T.test("nothing to do costs almost nothing", function()
    local w = world()
    w.near, w.row = {}, nil
    w.run(60)
    local n = 0
    for _, c in pairs(w.count) do n = n + c end
    T.truthy(n <= 60 * 2 + 5, tostring(n))
    T.equal(w.wrote, nil)
end)

T.test("every line is short, plain ASCII", function()
    for _, list in pairs(P.LINES) do
        for _, l in ipairs(list) do T.truthy(#l <= 130 and not l:find("[^\32-\126]"), l) end
    end
end)

-- THE PORT, on the host's fake game: names and signatures of the calls

local function game_port()
    T.reset()
    T.fake("PLAYER::PLAYER_PED_ID", "h", 1)
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", true)
    T.fake("ENTITY::GET_ENTITY_MODEL", "u64", 0xABCDEF)           -- the host takes a plain number: a small made-up hash
    return Port.new({ ray = function() return nil end }), T.handle(9), "0x0000000000ABCDEF"
end

T.test("port: every order reaches the game with a signature it accepts", function()
    local g, e, m = game_port()
    T.equal(g.dress("ped", e, m), true)
    T.equal(g.pose(e, m, "stand_wait", 1), true)
    T.equal(g.pose_at(e, m, "sit_chair", 1, 2, 3, 1), true)
    T.equal(g.posing(e, m, "stand_wait"), false)
    T.equal(g.still(e, m), true)
    T.equal(g.face(e, m), true)
    T.equal(g.go(e, m, 2, true), true)
    T.equal(g.leave(e, m, true), true)
    T.equal(g.leave(e, m, false), true)
    T.equal(g.hostile(e, m, true), true)
    T.equal(g.fight(e, m), true)
    T.equal(g.seat(e, m, e, m), true)
    T.equal(g.out(e, m), true)
    T.equal(g.drive(e, m, e, m, 1, 2, 3, 10), true)
    T.equal(g.brake(e, m, e, m), true)
    T.equal(g.aboard(e), false)
    T.equal(g.health(e, m), 1)
    T.equal(g.model(m), false)
    T.equal(g.load(m), false)
    g.release(m)
    T.equal(g.ask("ped", m, 1, 2, 3, 0), false)
    T.equal(#g.find("ped", m, 1, 2, 3, 2), 0)
    T.equal(#g.find("car", m, 1, 2, 3, 2), 0)
    T.equal(g.blocked(), nil)
    T.equal(type(g.player().x), "number")
    T.equal(type(g.hour()), "number")
    T.equal(type(g.now()), "number")
    T.equal(g.remove("ped", e, m), true)
    T.equal(T.call_count("PED::DELETE_PED"), 1)
    T.equal(T.call_count("TASK::TASK_COMBAT_PED"), 1)
    T.equal(T.call_count("TASK::TASK_START_SCENARIO_IN_PLACE"), 0)
    local go = T.calls("TASK::TASK_GO_TO_ENTITY", "h,h,i32,f32,f32")[1]
    T.equal(go[1], 9)
    T.equal(go[2], 1)
    T.near(go[4], 2)
end)

T.test("port: a handle that names somebody else now is not acted upon", function()
    local g, e, m = game_port()
    T.fake("ENTITY::GET_ENTITY_MODEL", "u64", 0xABCDE0)
    T.equal(g.where(e, m), false)
    T.equal(g.remove("ped", e, m), false)
    T.equal(g.fight(e, m), false)
    T.equal(T.call_count("PED::DELETE_PED"), 0)
    T.equal(T.call_count("ENTITY::SET_ENTITY_AS_MISSION_ENTITY"), 0)
end)

T.test("port: a handle is written down and read back", function()
    local g, e = game_port()
    T.equal(#g.tell(e), 32)
    T.equal(g.from(g.tell(e)), e)
    T.equal(g.from("zz"), nil)
    T.equal(g.from(nil), nil)
end)

T.test("port: looking near a point gives the people of that model, and whether they are still unseen", function()
    local g, e, m = game_port()
    T.fake("ITEMSETS::IS_ITEMSET_VALID", "b", true)
    T.fake("ITEMSETS::GET_ITEMSET_SIZE", "i32", 2)
    T.fake("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET", "u64", 5)
    T.fake("MISC::_GET_ENTITY_FROM_ITEM", "h", 9)
    T.fake("ENTITY::IS_ENTITY_A_PED", "b", true)
    T.fake("ENTITY::IS_ENTITY_VISIBLE", "b", false)
    local list = g.find("ped", m, 1, 2, 3, 2)
    T.equal(#list, 1)                               -- listed four times, told once
    T.equal(list[1].handle, e)
    T.equal(list[1].hidden, true)
    T.fake("PED::IS_PED_A_PLAYER", "b", true)
    T.equal(#g.find("ped", m, 1, 2, 3, 2), 0)       -- never the player
    T.fake("PED::IS_PED_A_PLAYER", "b", false)
    T.fake("ENTITY::GET_ENTITY_MODEL", "u64", 0xABCDE0)
    T.equal(#g.find("ped", m, 1, 2, 3, 2), 0)
end)

T.test("port: a mission stops everything; one that cannot be told stops the scenes only", function()
    local g = game_port()
    T.fake("VISE::_IS_MISSION_ACTIVE", "b", true)
    local why, unsure = g.blocked()
    T.equal(why, "mission")
    T.equal(unsure, nil)
    T.reset()
    T.fake("ANIMSCENE::_IS_CUTSCENE_PLAYING", "b", true)
    T.equal(g.blocked(), "cutscene")
    T.reset()
end)

T.test("a home full of furniture stays within what the host allows one go", function()
    local pieces = {}
    for i = 1, 90 do pieces[i] = { model = i % 3 == 0 and "prop_am_bed_queen_02a" or "prop_am_sofa_07a_3s", x = -4 + i % 9, y = 1 + i % 7, z = FLOOR, h = i } end
    local w = world({ pieces = pieces })
    w.near = {}
    for i = 1, 9 do w.near[i] = "h1" end
    w.run(0.9)
    T.wait(1)
    w.run(0.3)
    T.wait(1)
    w.run(5)
    T.equal(w.people.errors, 0)
    T.equal(w.ours(), 1)
end)
