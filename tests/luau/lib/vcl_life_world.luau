-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- A made-up game for the rental life as a whole (tests vcl_life*): a bank, save blocks, objects and people that come late,
-- a character with hands, and the pages the player clicks on. Every VCL module in it is the real one.
local T = require("vise_test")
local Core = require("vcl_core")
local Development = require("vcl_development")
local Finish = require("vcl_finishes")
local Life = require("vcl_life")
local Menu = require("vcl_menu")
local Remote = require("vcl_remote")
local Rentals = require("vcl_rentals")
local Runtime = require("vcl_remote_runtime")

local A, B = "remote.1", "remote.2"
local BASIN, SOFA = "mint_sink_01", "prop_am_sofa_07a_3s"

local function world(opts)
    opts = opts or {}
    local w = { money = opts.money or 3000000, gen = 1, text = nil, blocks = {}, clock = 0, dice = 0.5, objects = {}, n = 0, me = { x = 0, y = -30, z = 11, h = 0 },
        logs = {}, notes = {}, debits = {}, homes = {}, things = { [A] = {}, [B] = {} }, hints = {}, peds = {}, pn = 0 }
    Remote.create(w.homes, { x = 0, y = 0, z = 11, heading = 0 }, { w = 8, d = 7, finish = { walls = "white", floor = "oak", ceiling = "white", light = "warm" } })
    Remote.create(w.homes, { x = 100, y = 0, z = 11, heading = 0 }, { w = 6, d = 5, finish = { walls = "white", floor = "oak", ceiling = "white", light = "warm" } })
    for i = 3, opts.homes or 2 do Remote.create(w.homes, { x = 100 * i, y = 0, z = 11, heading = 0 }, { w = 6, d = 5 }) w.things["remote." .. i] = {} end
    local function look_home(id) local n = Remote.number(id) return n and (Remote.find(w.homes, n)) or nil end
    w.look_home = look_home
    local bank = { balance = function() return w.money end, room = function() return 1e9 end,
        debit = function(n)
            if w.bank_says then return w.bank_says end
            if w.money < n then return 0 end
            w.money -= n
            table.insert(w.debits, n)
            w.tap("debit", n)
            return n
        end,
        credit = function(n)
            if w.bank_says then return w.bank_says end
            w.money += n
            w.credits += n
            w.tap("credit", n)
            return n
        end }
    w.bank = bank
    -- For the tests of a game that stops: tap(what) is called each time something has left the script (a block of the save, a
    -- movement of money, a home with another look) ; refuse(what) -> true: this block is not written. bank_says: what the
    -- bank answers instead of doing it (-1: it does not answer).
    w.credits = 0
    w.tap = function() end
    w.refuse = function() return false end
    local function slot(name)
        return { load = function() return w.gen, w.blocks[name], nil end,
            save = function(_, t) if w.refuse(name) then return false end w.blocks[name] = t w.tap(name) return true end }
    end
    local log = function(s) table.insert(w.logs, s) end
    local function near(list, model, x, y, z, r)
        local out = {}
        for e, o in pairs(list) do
            if o.model == model and o.at <= w.clock then
                local d = math.sqrt((o.x - x) ^ 2 + (o.y - y) ^ 2 + (o.z - z) ^ 2)
                if d <= r then table.insert(out, { e, d }) end
            end
        end
        table.sort(out, function(p, q) return p[2] < q[2] end)
        return out
    end
    local props = {
        request = function(model, x, y, z) w.n += 1 w.objects[w.n] = { model = model, x = x, y = y, z = z + Finish.lift(model), at = w.clock + 0.02 } return true end,
        find = function(m, x, y, z, r) local l = near(w.objects, m, x, y, z, r) return l[1] and l[1][1] end,
        same = function(m, x, y, z, r) local out = {} for i, p in ipairs(near(w.objects, m, x, y, z, r)) do out[i] = p[1] end return out end,
        where = function(e) local o = w.objects[e] if o then return o.x, o.y, o.z end end,
        place = function(e, x, y, z) local o = w.objects[e] o.x, o.y, o.z = x, y, z end,
        freeze = function() end, show = function() end, exists = function(e) return w.objects[e] ~= nil end, delete = function(e) w.objects[e] = nil end,
        light = function() end, valid = function() return true end, ray = function(x, y, z) return x, y, z - 1 end,
    }
    -- The character's hands: whatever is asked, he does.
    local hand_port = { where = function() return w.me.x, w.me.y, w.me.z, w.me.h, "jason" end, turn = function(h) w.me.h = h end, well = function() return true end,
        health = function() return 200 end, pressed = function() return w.e == true end, cancel = function() return w.back == true end, moving = function() return false end,
        fits = function() return true end, ready = function() return true end, start = function(way) w.pose = way.name return true end, playing = function() return w.pose ~= nil end,
        stop = function() w.pose = nil return true end, tool = function() return true end, grip = function() return true end, drop = function() return true end, sweep = function() end }
    -- People: those asked for stand where they were asked, and take any pose.
    local function ped(e, model) local p = w.peds[e] return p and p.model == model and p or nil end
    local function yes(e, model) return ped(e, model) ~= nil end
    local people_port = { player = function() return { x = w.me.x, y = w.me.y, z = w.me.z, h = w.me.h, well = true, dead = false, vehicle = false } end,
        blocked = function() end, hour = function() return 20 end, now = function() return math.floor(w.clock * 1000) + 1 end, pressed = function() return w.e == true end,
        model = function() return true end, load = function() return true end, release = function() end,
        ask = function(kind, model, x, y, z, h) w.pn += 1 w.peds[w.pn] = { kind = kind, model = model, x = x, y = y, z = z, h = h, at = w.clock + 0.2 } return true end,
        find = function(_, m, x, y, z, r) local out = {} for i, p in ipairs(near(w.peds, m, x, y, z, r)) do local q = w.peds[p[1]] out[i] = { handle = p[1], x = q.x, y = q.y, z = q.z, hidden = false } end return out end,
        where = function(e, m) local p = ped(e, m) if not p then return false end return p.x, p.y, p.z, p.h end, dress = function(_, e, m) return yes(e, m) end,
        remove = function(_, e, m) if not yes(e, m) then return false end w.peds[e] = nil return true end, tell = function(e) return tostring(e) end, from = tonumber,
        health = function(e, m) return yes(e, m) and 200 or nil end, posing = yes, aboard = function() return false end,
        ray = function(ax, ay, az, bx, by, bz)
            local f = az > 5 and 10 or Remote.floor(look_home(A))
            if az > f and bz <= f then local k = (f - az) / (bz - az) return ax + (bx - ax) * k, ay + (by - ay) * k, f end
        end }
    for _, name in ipairs({ "pose_at", "pose", "still", "face", "go", "leave", "hostile", "fight", "seat", "out", "drive", "brake" }) do people_port[name] = yes end

    function w.start()
        w.life, w.objects, w.peds = nil, {}, {}
        local defs = {}
        for i, h in ipairs(w.homes) do defs[i] = Remote.definition(h) end
        local c = Core.new({ catalog = defs, store = { load = function() return w.gen, w.text, nil end,
            save = function(_, t) if w.refuse("core") then return false end w.text = t w.tap("core") return true end }, bank = bank, log = log })
        w.core = c
        local ro = Life.rentals_opts(function() return w.life end)
        ro.core, ro.log, ro.random = c, log, function() return w.dice end
        if not opts.visitors then ro.visitors = nil end         -- the first who comes moves in, as before there was a choice
        ro.notify = function(s) if w.life then w.life.notify(s) else table.insert(w.notes, s) end end
        ro.inside = function(id) return w.rt.inside == id end
        w.rentals = Rentals.new(ro)
        w.life = Life.new({ core = c, rentals = w.rentals, log = log, notify = function(s) table.insert(w.notes, s) end, slots = { slot("HA"), slot("HB") },
            distance = function() return 5 end, random = function() return w.dice end })
        w.rt = Runtime.new({ travel = { where = function() return w.me.x, w.me.y, w.me.z, w.me.h end, move = function(x, y, z, h) w.me = { x = x, y = y, z = z, h = h } end,
                hold = function() end, collide = function() end, settled = function() return true end },
            props = props, log = log, curtain = function() end, pressed = function() return w.e == true end, hint = function(t) w.hints.door = t end,
            homes = function()
                local rows = {}
                for _, h in ipairs(w.homes) do
                    local id = Remote.id(h)
                    local held = c.state.owned[id] ~= nil and c:hold(id) ~= nil
                    rows[#rows + 1] = { id = id, home = h, name = h.name, may = not held or c:pass(id) ~= nil, evict = (held and c:pass(id) == nil) or nil, why = held and "rented" or nil, verb = "Enter" }
                end
                return rows
            end })
        local looks = { can = function(id) return look_home(id) ~= nil end, get = function(id) return look_home(id).finish end,
            set = function(id, f) Remote.refinish(w.homes, look_home(id).n, f) w.tap("look") return true end, size = function(id) local h = look_home(id) return h.w, h.d, false end }
        w.looks = looks
        local furnish = { catalog = { cursor = { done = true }, def = function(_, m) return m == SOFA and { bb_min = { -1.2, -0.4, 0 }, bb_max = { 1.2, 0.4, 0.9 } } or nil end },
            interiors = { state = "ready", list = function(_, id) local out = {} for i, t in ipairs(w.things[id]) do out[i] = t end return out end,
                version = function(_, id) return #w.things[id] end },
            architect = { status = "ok", walls = function() return {} end, version = function() return 0 end, set_walls = function() return 0 end, flush = function() return true end, revert = function() end } }
        local allow = function(id) return w.life.letting ~= nil and w.life.letting:allowed(id) end
        local ports = Development.ports({ core = c, furnish = function() return furnish end, home = look_home, looks = looks, allow = allow,
            inside = function(id) return w.rt.inside == id end, changed = function() end })
        w.dev = Development.new({ core = c, rentals = w.rentals, log = log, notify = function(s) table.insert(w.notes, s) end, facts = ports.facts, version = ports.version,
            piece = ports.piece, apply = ports.apply, allow = allow, bill = function(n) return w.life.rules:bill(n) end,
            on_done = function(id, ch, cost) w.life.letting:contractor_done(id, ch, cost) end })
        w.life:join({ development = w.dev, home = look_home, looks = looks, furnish = furnish, remote = function() return w.rt end,
            here = function() return w.me.x, w.me.y, w.me.z end, hand_port = hand_port, people_port = people_port, props = props,
            note = { get = function() return w.note end, set = function(t) w.note = t end }, busy = function() return w.rt.job ~= nil end,
            door_key = function() return w.hints.door ~= nil or w.rt.job ~= nil end, hint = function(k, t) w.hints[k] = t end,
            say = function(t) table.insert(w.notes, t) end, open = function(id) w.opened = id end, catalog = function() end })
        looks.quote = function(id, f) return w.life:quote(id, f) end
        looks.order = function(id, f) return w.life:order(id, f) end
    end
    function w.tick(dt)
        w.clock += dt
        w.core:sync()
        w.rt:step(dt)
        w.life:hands(dt)
        w.life:before(dt)
        w.rentals:tick(dt)
        w.life:after(dt)
        w.dev:tick(dt)
        w.life:work(dt)
        w.life.people:tick(dt)
        w.e, w.back = false, false
    end
    -- Until something is true, or for so many seconds of play.
    function w.run(seconds, dt, done)
        dt = dt or 0.05
        for k = 1, math.floor(seconds / dt + 0.5) do
            if opts.homes or k % 12 == 0 then T.wait(1) end          -- one tick a callback when it is what is measured
            w.tick(dt)
            if done and done() then return true end
        end
        return done == nil
    end
    -- The pages, as the player sees them. Clicks on the row whose label begins with `label`, inside the pages named before.
    local UI = { info = function(l, v) return { kind = "info", label = l, value = v } end, action = function(l, f) return { kind = "action", label = l, fn = f } end,
        submenu = function(l, m) return { kind = "submenu", label = l, menu = m } end, menu = function(t, r) return { title = t, rows = r } end,
        toggle = function(l, v, f) return { kind = "toggle", label = l, value = v, fn = f } end,
        slider = function(l, o, f) return { kind = "slider", label = l, o = o, fn = f } end,
        confirm = function(t, b, f) w.asked = t .. "\n" .. b f(w.no ~= true) end, notify = function(s) w.said = s end, close_all = function() end }
    w.UI = UI
    function w.menu()
        T.wait(1)
        return Menu.build(w.core, UI, {}, { rentals = w.rentals, development = w.dev, incidents = w.life.incidents, looks = w.looks, letting = w.life.pages,
            waypoint = function(_, name) w.gps = name end })
    end
    function w.row(...)
        local path = { ... }
        local function find(menu, i)
            for _, r in ipairs(menu.rows) do
                if string.sub(r.label, 1, #path[i]) == path[i] then
                    if i == #path then return r end
                    if r.menu then
                        local got = find(r.menu, i + 1)
                        if got then return got end
                    end
                end
            end
        end
        return find(w.menu(), 1)
    end
    function w.click(...)
        local r = w.row(...)
        T.truthy(r ~= nil and r.fn ~= nil, "a row: " .. table.concat({ ... }, " > "))
        w.said = nil
        r.fn()
        return w.said
    end
    -- What is on the disk, and the way back to it: the game stops, and starts again from there.
    local function copy(v)
        if type(v) ~= "table" then return v end
        local out = {}
        for k, x in pairs(v) do out[k] = copy(x) end
        return out
    end
    function w.snap() return { money = w.money, credits = w.credits, debits = copy(w.debits), text = w.text, blocks = copy(w.blocks), homes = copy(w.homes), things = copy(w.things), clock = w.clock, me = copy(w.me) } end
    function w.rewind(s)
        for k, v in pairs(copy(s)) do w[k] = v end
        w.start()
    end
    -- What the disk held after each thing that left the script while `action` ran, the state before it included.
    function w.cuts(action)
        local out = { w.snap() }
        out[1].what = "nothing yet"
        w.tap = function(what) local s = w.snap() s.what = what out[#out + 1] = s end
        local ok, err = pcall(action)
        w.tap = function() end
        if not ok then error(err, 0) end
        return out
    end
    function w.spent() local n = 0 for _, d in ipairs(w.debits) do n += d end return n end
    function w.logged(part) for _, l in ipairs(w.logs) do if string.find(l, part, 1, true) then return l end end return nil end
    function w.faults()
        local out = {}
        for _, l in ipairs(w.logs) do if string.find(l, "ERROR", 1, true) then table.insert(out, l) end end
        T.equal(#out, 0, table.concat(out, "\n"))
    end
    function w.buy(id)
        T.truthy(w.core:buy(id))
        w.run(0.5)
        T.truthy(w.core:owns(id))
    end
    -- Nobody rents a home without a bed: there is one for the visit.
    function w.offer(id)
        local bed = { uid = 999, model = "prop_am_bed_double_01a", x = 0, y = 0, z = -900, h = 0, flags = 0 }
        table.insert(w.things[id], bed)
        w.life.letting.counts = {}
        local ok, code = w.rentals:offer(id)
        table.remove(w.things[id])
        w.life.letting.counts = {}
        return ok, code
    end
    function w.let(id)
        T.truthy(w.offer(id))
        T.truthy(w.run(2400, 1, function() return w.rentals:rented(id) end), "a tenant moves in")
        T.truthy(w.run(3, 1, function() return w.life.tenants:get(id) ~= nil end), "he is known")
    end
    -- Before its door, E ; and out again.
    function w.enter(id)
        local h = look_home(id)
        w.me = { x = h.x, y = h.y, z = h.z, h = 0 }
        w.run(2)
        w.e = true
        w.run(4)
        T.equal(w.rt.inside, id, "inside, door hint " .. tostring(w.hints.door) .. "\n" .. table.concat(w.logs, "\n", math.max(1, #w.logs - 12)))
    end
    function w.leave()
        w.rt:leave()
        w.run(3)
        T.equal(w.rt.inside, nil)
        w.me = { x = 0, y = -30, z = 11, h = 0 }
        w.run(1)
    end
    -- To a point of the home he is in, given from the middle of its front wall.
    function w.go(id, x, y)
        local s = w.rt.shells[id]
        local wx, wy, wz = require("vcl_geometry").to_world(s.frame, x, y, 0, 0)
        w.me = { x = wx, y = wy, z = Remote.floor(look_home(id)) + 1, h = 0 }
    end
    function w.thing(id, model, x, y)
        local h = look_home(id)
        local wx, wy, wz = require("vcl_geometry").to_world(Remote.shell_frame(h), x, y, 0, 0)
        table.insert(w.things[id], { uid = #w.things[id] + 1, model = model, x = wx, y = wy, z = Remote.floor(h), h = 0, flags = 0 })
    end
    -- An incident of this kind, now.
    function w.incident(id, kind)
        local inc = w.life.incidents
        inc.next_in = 1
        for i, t in ipairs(inc.TYPES) do t.was = t.chance t.chance = t.key == kind and 1 or 0 end
        local was = {}                          -- it falls on this home, not on another
        for other in pairs(w.core.state.owned) do if other ~= id then was[other] = inc.last[other] or false inc.last[other] = { type = "", quiet = 1e6 } end end
        w.run(8, 1, function() return inc.open[id] ~= nil end)
        for other, m in pairs(was) do inc.last[other] = m or nil end
        for _, t in ipairs(inc.TYPES) do t.chance, t.was = t.was, nil end
        inc.next_in = 1e9
        T.truthy(inc.open[id] and inc.open[id].type == kind, "the incident " .. kind .. " is there")
    end
    -- A wish of the tenant, as he makes them: his day comes, his choice is the first of the list.
    function w.wish(id, kind)
        local t = w.life.tenants
        for _ = 1, 40 do
            if t:wish(id) then break end
            t.homes[id].next = 0
            local dice = w.dice
            w.dice = 0
            w.run(41, 1, function() return t:wish(id) ~= nil end)
            w.dice = dice
        end
        local got = t:wish(id)
        T.truthy(got and got.kind == kind, "a wish: " .. kind .. ", not " .. tostring(got and got.kind))
        return got
    end
    w.start()
    w.run(1)
    w.life.incidents.next_in = 1e9
    return w
end

return { world = world, A = A, B = B, BASIN = BASIN, SOFA = SOFA }
