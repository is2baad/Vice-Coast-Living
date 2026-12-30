-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- A simulated street with a car and a lift: what vcl_parking is tested with, outside the game. Objects come a moment after they
-- are asked for ; a ray meets the street (z = 10), or the slabs of ours ; the car falls when nothing is under it.
local Shell = require("vcl_shell")
local Remote = require("vcl_remote")
local Runtime = require("vcl_remote_runtime")
local Parking = require("vcl_parking")
local Windows = require("vcl_windows")

local L = {}
L.GROUND = 10
L.CAR = "car0000000000001"
L.SITE = { key = "ocean", name = "Ocean View Parking", preset = "test", access = { x = 200, y = 100, z = 10, h = 0.7 }, foot = { x = 212, y = 100, z = 10, h = 0 } }

-- A small plan and what makes its pieces, by the contract of vcl_parking_plan.
L.PLAN = { v = 1, id = "test", name = "Test", kind = "residential", level = 1, w = 15, d = 10, h = 3.15,
    bays = { { n = 1, x = -2, y = 7, yaw = 0, w = 2.6, l = 5.2 }, { n = 2, x = 1, y = 7, yaw = 0, w = 2.6, l = 5.2 } },
    gate = { x = -7.5, y = 3, yaw = 270, w = 5, kind = "roller" }, drive = { x = -3.5, y = 3, yaw = 270 }, lift = { x = 5, y = 0, yaw = 0 } }
L.PLANS = {}
function L.PLANS.get(id) return id == "test" and L.PLAN or nil end
function L.PLANS.at(_, frame, p)
    local ax = Shell.axes(frame)
    local x, y, z = Shell.world(ax, p.x, p.y, 0)
    return x, y, z, frame.heading + math.rad(p.yaw or 0)
end
function L.PLANS.spots(plan, frame)
    local out = {}
    for i, b in ipairs(plan.bays) do
        local x, y, z, h = L.PLANS.at(plan, frame, b)
        out[i] = { n = b.n, x = x, y = y, z = z, h = h, w = b.w, l = b.l }
    end
    return out
end
function L.PLANS.pieces(plan, frame)
    local out, ax = {}, Shell.axes(frame)
    local function put(model, a, t, up, kind, must)
        local x, y, z = Shell.world(ax, a, t, up)
        out[#out + 1] = { model = model, x = x, y = y, z = z, heading = frame.heading, kind = kind, must = must, lift = 0 }
    end
    for a = -10, 10, 5 do for t = 0, 10, 5 do put(Shell.FLOOR.name, a, t, -Shell.FLOOR_DROP, "floor", true) end end
    for a = -6, 6, 3 do put("wall", a, 0, 0, "wall", true) put("wall", a, 10, 0, "wall", true) end
    put("roller", plan.gate.x, plan.gate.y, 0, "gate", true)
    put("lift_front", plan.lift.x, plan.lift.y, 0, "lift_door", true)
    put("lamp", 0, 5, 3, "lamp")
    put("bin", 3, 5, 0, "decor")
    return out
end

-- opts: late, late_homes: what a script that stops leaves for the next one ({ get, set }), before: the world of that script, whose objects stay ;
-- slow(): seconds the game takes to take an object away once it is asked to (nil: at once) ; until then it stands, and is found. nil from it: never.
-- furnish: { [number of the home] = { furniture, partitions } }: put there by the real vcl_furniture_runtime, wired as in the entry script.
-- site, plans, data, garage ; cars, homes, owns: those of another pretend game (vcl_garage_game), to play both together.
function L.world(opts)
    opts = opts or {}
    local GROUND = opts.ground or L.GROUND
    local before = opts.before or {}
    local w = { objects = before.objects or {}, next = before.next or 1, clock = before.clock or 0, delay = opts.delay or 0.1, me = { x = 200, y = 90, z = 11, h = 0 }, logs = {}, notes = {}, most = 0,
        cars = opts.cars or {}, peds = {}, curtain = 0, held = false, sounds = {}, dead = false, street = true, moves = {}, calls = 0 }
    local function vec(ob) return ob.x, ob.y, ob.z end
    w.props = {
        valid = function(m) return not (opts.unknown and opts.unknown[m]) end,
        request = function(model, x, y, z)
            if w.refuse and w.refuse(model) then return false end
            -- (the game stands a model on its foot: the origin of one whose box goes under it comes higher)
            local m = nil
            for _, q in pairs(require("vcl_parking_plan_data").MODELS) do if q.model == model then m = q end end
            for _, skin in pairs(Windows.SKIN.models) do if skin == model then m = { lo = { 0, 0, -Windows.SKIN.tall } } end end
            if model == "mint_canvas_artisan_01a" then m = { lo = { 0, 0, -0.45 } } end
            -- (the lamps and the panels of a home with its finish: the same ; a blind hangs 0.77 m over its foot)
            if model == require("vcl_blinds").SHELL then m = { lo = { 0, 0, -0.77 } } end
            if m then z = z - m.lo[3] else z = z + require("vcl_finishes").lift(model) end
            w.objects[w.next] = { model = model, x = x, y = y, z = z, at = w.clock + w.delay }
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
        place = function(e, x, y, z, h) local ob = w.objects[e] ob.x, ob.y, ob.z, ob.h = x, y, z, h end,
        freeze = function() end, exists = function(e) return w.objects[e] ~= nil end,
        delete = function(e)
            local ob = w.objects[e]
            if not ob or ob.dying then return end
            if not opts.slow then w.objects[e] = nil return end
            local s = opts.slow()
            ob.dying = s and w.clock + s or math.huge
        end,
        player = function() return w.me.x, w.me.y, w.me.z end, solid = function() end, alpha = function() end,
        where = function(e) if w.objects[e] then return vec(w.objects[e]) end end, light = function() end,
        ray = function(ax, ay, az, bx, by, bz) return w.ray(ax, ay, az, bx, by, bz) end,
    }
    -- Straight down: the highest ground under the start. Across: a wall put there by a test.
    function w.ray(ax, ay, az, bx, by, bz)
        w.calls = w.calls + 1
        if math.abs(az - bz) < 0.01 then return w.solid and w.solid(ax, ay, bx, by) and ax or nil, ay, az end
        local best = nil
        if w.street and az >= GROUND and bz <= GROUND then best = GROUND end
        for _, ob in pairs(w.objects) do
            if ob.model == Shell.FLOOR.name and ob.at <= w.clock and math.abs(ob.x - ax) <= 3.6 and math.abs(ob.y - ay) <= 3.6 then
                local top = ob.z + Shell.FLOOR_DROP
                if top <= az and top >= bz and (not best or top > best) then best = top end
            end
        end
        -- (a real plan is made of other models: its floor answers where the level stands whole)
        local up = w.parking and w.parking.up
        if up and not up.of and not opts.plans then up = nil end
        -- (one that goes away: its pieces stand until they are taken away, whatever is told of it before)
        if up and (up.standing or w.parking.leaving) and require("vcl_shell").inside(up.frame, up.plan.w, up.plan.d, ax, ay, up.frame.z + 1, 0.3) then
            local top = up.frame.z
            if top <= az and top >= bz and (not best or top > best) then best = top end
        end
        if best then return ax, ay, best end
        return nil
    end
    w.travel = {
        where = function() return w.me.x, w.me.y, w.me.z, w.me.h end,
        turn = function(h) w.me.h = h w.turns = (w.turns or 0) + 1 end,
        move = function(x, y, z, h) w.me = { x = x, y = y, z = z, h = h } w.moves[#w.moves + 1] = { x = x, y = y, z = z, curtain = w.curtain } end,
        hold = function(on) w.held = on end, collide = function() end, settled = function() return true end, face = function() end,
        well = function() return w.seat == nil and not w.dead end,
    }
    function w.car(e, x, y, h) w.cars[e] = { e = e, x = x, y = y, z = GROUND + 0.6, h = h or 0, v = 0, held = false, alive = true } return w.cars[e] end
    local C = w.cars
    local port = {
        driving = function() return w.seat end, seated = function() return w.seat ~= nil end, alive = function() return not w.dead end, mission = function() return w.mission == true end,
        exists = function(e) return C[e] ~= nil end, pos = function(e) local c = C[e] if c then return c.x, c.y, c.z, c.h end end,
        speed = function(e) return C[e].v or C[e].speed or 0 end, size = function() return 1.9, 4.6, 1.4, 0.6 end,
        hold = function(e, on) C[e].held = on end,
        put = function(e, x, y, z, h)
            local c = C[e]
            if w.stuck and w.stuck(x, y, z) then return true end
            c.x, c.y, c.z, c.h, c.v = x, y, z, h, nil
            w.moves[#w.moves + 1] = { car = e, x = x, y = y, z = z, curtain = w.curtain }
            if w.seat == e then w.me.x, w.me.y, w.me.z = x, y, z end
            return true
        end,
        settle = function(e) local c = C[e] local _, _, g = w.ray(c.x, c.y, c.z, c.x, c.y, c.z - 3) if g then c.z = g + 0.6 end return g ~= nil end,
        start = function() end, upright = function() return true end,
        keep = function(e) local was = C[e].kept == true C[e].kept = true return was end, release = function(e) C[e].kept = false end,
        ray = function(ax, ay, az, bx, by, bz) return w.ray(ax, ay, az, bx, by, bz) end,
        near = function(kind, x, y, z, r)
            if w.blind then return nil end
            local out = {}
            for e, q in pairs(kind == 1 and w.peds or C) do
                if math.sqrt((q.x - x) ^ 2 + (q.y - y) ^ 2 + (q.z - z) ^ 2) <= r then out[#out + 1] = { e = e, x = q.x, y = q.y, z = q.z, h = q.h } end
            end
            return out
        end,
        riding = function(e) return w.peds[e].car ~= nil end, send = function(e, x, y, z) local q = w.peds[e] q.x, q.y, q.z = x, y, z end,
        reserve = function(s, yes) w.reserved = yes and s or nil end, sound = function(name) w.sounds[#w.sounds + 1] = name return 1 end, quiet = function() end,
    }
    w.port = port
    -- opts.guard: the game tells who sits, pulls, fights and is with him (vcl_parking_guard). A person: { x, y, z, h, car, friend, story, fights }.
    if opts.guard then
        w.sits = true
        function port.calm() return w.sits end
        function port.companion(e) return w.peds[e].friend == true end
        function port.aboard(e) for _, q in pairs(w.peds) do if q.car == e and not q.friend then return true end end return false end
        function port.wanted() return w.stars or 0 end
        function port.fights(e) return w.peds[e].fights == true end
        function port.story(e) return w.peds[e].story == true end
        function port.expel(e, x, y, z) w.peds[e].car = nil port.send(e, x, y, z) end
    end
    -- Two homes of one building, and one across the town.
    w.list = opts.homes or {}
    if not opts.homes then
        Remote.create(w.list, { x = 215, y = 100, z = 11, heading = 0 }, { w = 6.4, d = 4.8, name = "Bay loft" })
        -- (the one with a private lift)
        Remote.create(w.list, { x = 219, y = 100, z = 11, heading = 0 }, { w = 6.4, d = 4.8, name = "Ocean Penthouse", sale = "penthouse;1900000;6.4;4.8" })
        Remote.create(w.list, { x = 900, y = 100, z = 11, heading = 0 }, { w = 6.4, d = 4.8, name = "Far flat" })
        w.owned = { [Remote.id(w.list[1])] = true, [Remote.id(w.list[2])] = true }
        if opts.none then w.owned = {} end
    end
    w.home, w.home2 = Remote.id(w.list[1]), w.list[2] and Remote.id(w.list[2]) or nil
    w.rows = {}
    for i, h in ipairs(w.list) do w.rows[i] = { id = Remote.id(h), home = h, name = h.name, may = true, verb = "Enter" } end
    local function log(s) w.logs[#w.logs + 1] = s end
    local function pressed() return w.press == true end
    w.remote = Runtime.new({ late = opts.late_homes, travel = w.travel, props = w.props, homes = function() return w.rows end, pressed = pressed, log = log,
        hint = function(t) w.rhint = t end, curtain = function(c) w.curtain = c end, notify = function(t) w.notes[#w.notes + 1] = t end })
    w.parking = Parking.new({ late = opts.late, sites = { of = opts.site_of or function(h) return h.x < 500 and (opts.site or L.SITE) or nil end }, plans = opts.plans or L.PLANS, remote = w.remote, claims = w.remote.claims,
        homes = function()
            local out = {}
            for i, r in ipairs(w.rows) do out[i] = { id = r.id, home = r.home, name = r.name, owned = opts.owns and opts.owns(r.id) or not opts.owns and w.owned[r.id] == true } end
            return out
        end,
        travel = w.travel, props = w.props, port = port, pressed = pressed, taken = function() return w.rhint ~= nil end, log = log, garage = opts.garage and function() return opts.garage end or nil, load = opts.load,
        -- The side menu: one at a time ; what closes it tells who opened it.
        menu = function(title, rows, closed) w.asked = { title = title, rows = rows, closed = closed } end,
        unmenu = function() w.close() end,
        hint = function(t) w.hint = t end, curtain = function(c) w.curtain = c end, notify = function(t) w.notes[#w.notes + 1] = t end })
    if opts.furnish then
        local Furniture = require("vcl_furniture_runtime")
        local function runtime(which, tag, prefs)
            local lists, versions = {}, {}
            local function list(id)
                if lists[id] then return lists[id] end
                local out = {}
                for i, h in ipairs(w.list) do
                    if Remote.id(h) == id and opts.furnish[i] then
                        local ax = Shell.axes(Remote.shell_frame(h))
                        for k = 1, opts.furnish[i][which] do
                            local x, y, z = Shell.world(ax, -h.w / 2 + 0.3 + (k % 12) * (h.w - 0.6) / 12, 0.4 + math.floor(k / 12) * 0.6, which == 1 and 0.4 or 0.9)
                            out[k] = { uid = tostring(k), model = which == 1 and "chair" or "panel", x = x, y = y, z = z, h = 0, flags = 0 }
                        end
                    end
                end
                lists[id] = out
                return out
            end
            local rt = Furniture.new({ world = w.props, claims = w.remote.claims, tag = tag, log = function(s) w.logs[#w.logs + 1] = s end, prefs = prefs,
                ids = function() local out = {} for i, h in ipairs(w.list) do out[i] = Remote.id(h) end return out end,
                zones = function(id) for _, h in ipairs(w.list) do if Remote.id(h) == id then local f = Remote.shell_frame(h) return { { x = f.x, y = f.y, z = f.z } } end end end,
                owned = function(id)
                    local may = false
                    for _, r in ipairs(w.rows) do may = may or r.id == id and r.may end
                    return may and w.remote:standing(id)
                end,
                distance = function(q, x, y) return math.sqrt((q.x - x) ^ 2 + (q.y - y) ^ 2) end,       -- (near enough from the street too: the worst case)
                interiors = { list = function(_, id) return list(id) end, version = function(_, id) return versions[id] or 1 end, count = function(_, id) return #list(id) end } })
            -- (all of them are replaced: an import)
            function rt.again(id)
                local old, new = list(id), {}
                for k, it in ipairs(old) do new[k] = { uid = it.uid .. "n", model = it.model, x = it.x + 0.1, y = it.y, z = it.z, h = 0, flags = 0 } end
                lists[id], versions[id] = new, (versions[id] or 1) + 1
            end
            return rt, function(id) return #list(id) end
        end
        w.furniture = runtime(1, "VCL|INT", opts.prefs and opts.prefs[1])
        w.walls, w.panels = runtime(2, "VCL|ARCH", opts.prefs and opts.prefs[2])
        require("vcl_lobby").share(w.parking, w.furniture, w.walls, w.panels)
    end
    if not opts.alone then
        w.remote.o.only = function() return w.parking:only() end
        w.remote.o.ways = function(row, lift) return w.parking:ways(row, lift) end
        w.remote.o.lift, w.parking.o.lift = opts.lift, opts.lift
    end
    function w.close()
        local q = w.asked
        w.asked = nil
        if q and q.closed then q.closed() end
    end
    -- One tick of the world: what is not held and has nothing under it falls.
    function w.tick(dt)
        w.clock = w.clock + dt
        for e, ob in pairs(w.objects) do if ob.dying and ob.dying <= w.clock then w.objects[e] = nil end end
        w.remote:step(dt)
        w.parking:step(dt)
        if w.furniture then w.furniture:tick(dt) w.walls:tick(dt) end
        w.press = false
        local n, level, home, hall = 0, false, false, false
        for _ in pairs(w.objects) do n = n + 1 end
        if n > w.most then
            w.most = n
            if n > 270 then
                local by, dying = {}, 0
                for _, ob in pairs(w.objects) do if ob.dying then dying = dying + 1 end end
                for id, s in pairs(w.parking.build.shells) do by[#by + 1] = id .. " " .. #s.objs end
                for id, s in pairs(w.remote.shells) do by[#by + 1] = id .. " " .. #s.objs end
                for _, r in ipairs({ w.furniture, w.walls }) do for id in pairs(r.active) do by[#by + 1] = r.tag .. " " .. id .. " " .. r:status(id).live end end
                w.over = n .. ": " .. dying .. " going, " .. table.concat(by, ", ")
            end
        end
        for id, s in pairs(w.parking.build.shells) do if not string.find(id, ".", 1, true) and #s.objs > 0 then level = true end if string.find(id, ".f", 1, true) and #s.objs > 0 then hall = true end end
        for _, s in pairs(w.remote.shells) do if #s.objs > 0 then home = true end end
        -- (a lobby is small: it may stand beside a home, never beside a parking)
        -- (the garage of a house may, when both together are few enough: vcl_house_garage)
        local up = w.parking.up
        if level and (home or hall) and not (up and up.house and up.both) then w.both = true end
        for e, c in pairs(C) do
            if not c.held and not c.frozen then
                local _, _, g = w.ray(c.x, c.y, c.z + 0.5, c.x, c.y, c.z - 1.2)
                if g then c.z = g + 0.6 else c.z = c.z - 5 * dt w.fell = true end
                if w.seat == e then w.me.x, w.me.y, w.me.z, w.me.h = c.x, c.y, c.z, c.h end
            end
        end
        if w.seat == nil and not w.held then
            local _, _, g = w.ray(w.me.x, w.me.y, w.me.z, w.me.x, w.me.y, w.me.z - 2)
            if g then w.me.z = g + 1 else w.me.z = w.me.z - 5 * dt w.fell = true end
        end
        if w.curtain > 0.9 then w.black = (w.black or 0) + dt w.longest = math.max(w.longest or 0, w.black) else w.black = 0 end
    end
    return w
end
-- What is written in the panel, a line for each row.
function L.read(w)
    local out = {}
    for i, r in ipairs(w.asked and w.asked.rows or {}) do out[i] = r.text .. (r.note and " (" .. r.note .. ")" or "") .. (r.fn and "" or " -") end
    return table.concat(out, " / ")
end
-- Choose in the panel by a part of the text ; true when it was there and can be chosen.
function L.pick(w, part)
    local q = w.asked
    w.close()
    for _, r in ipairs(q and q.rows or {}) do
        if r.fn and string.find(r.text, part, 1, true) then r.fn() return true end
    end
    return false
end
-- In a lobby, before the door of a home, looking at it: true when there is one.
function L.at_door(w, id)
    local lob = w.parking.inside
    for i, r in ipairs(lob and lob.homes or {}) do
        if r.id == id then
            local s = lob.doors[i].stand
            w.me = { x = s[1], y = s[2], z = s[3], h = s[4] + math.pi }
            return true
        end
    end
    return false
end
function L.logged(w, part) for _, l in ipairs(w.logs) do if string.find(l, part, 1, true) then return l end end return nil end
return L
