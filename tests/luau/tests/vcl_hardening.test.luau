-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
local T = require("vise_test")
local Remote = require("vcl_remote")
local Runtime = require("vcl_remote_runtime")
local Shell = require("vcl_shell")
local Finish = require("vcl_finishes")
local Pack = require("vcl_pack")
local Ports = require("vcl_ports")
local Link = require("vcl_studio_link")
local Architect = require("vcl_architect")
local Core = require("vcl_core")
local Rentals = require("vcl_rentals")
local D = require("vcl_development")
local Living = require("vcl_living")

local SPOT = { x = -722.48, y = -1182.10, z = 11, heading = 1.2 }
local WITH = Finish.clean({ walls = "white", floor = "oak", ceiling = "white", light = "warm", windows = "b0.00wc" })

local function world(h, rows)
    local w = { objects = {}, n = 0, me = { x = SPOT.x, y = SPOT.y, z = SPOT.z, h = 0 }, held = false, holds = 0 }
    w.rt = Runtime.new({
        homes = function() return rows end, pressed = function() return false end, curtain = function() end, log = function() end,
        travel = { where = function() return w.me.x, w.me.y, w.me.z, w.me.h end, move = function(x, y, z, hd) w.me = { x = x, y = y, z = z, h = hd } end,
            hold = function(on) w.held = on if on then w.holds = w.holds + 1 end end, collide = function() end, settled = function() return true end },
        props = { valid = function() return true end, freeze = function() end, light = function() end, glow = function() end,
            request = function(m, x, y, z) w.n = w.n + 1 w.objects[w.n] = { m = m, x = x, y = y, z = z + Finish.lift(m) } return true end,
            find = function(m, x, y, z, r)
                local best, d = nil, r * r
                for id, o in pairs(w.objects) do
                    local e = (o.x - x) ^ 2 + (o.y - y) ^ 2 + (o.z - z) ^ 2
                    if o.m == m and e <= d then best, d = id, e end
                end
                return best
            end,
            place = function(e, x, y, z) local o = w.objects[e] o.x, o.y, o.z = x, y, z end, show = function() end,
            exists = function(e) return w.objects[e] ~= nil end, delete = function(e) w.objects[e] = nil end,
            ray = function(x, y, z) return x, y, Remote.floor(h) end } })
    function w.run(sec) for k = 1, sec * 20 do if k % 3 == 0 then T.wait(1) end w.rt:tick(0.05) end end
    return w
end

local function sky()
    local list = {}
    local h = Remote.create(list, SPOT, { w = 6, d = 5, finish = WITH })
    return h, { { id = Remote.id(h), home = h, name = "x", may = true, verb = "Enter" } }
end

T.test("found up there at the first look: held, and the visit goes on", function()
    local h, rows = sky()
    local w = world(h, rows)
    local x, y, z = Shell.arrival(Remote.shell_frame(h))
    w.me = { x = x, y = y, z = z, h = 0 }
    w.run(1)
    T.truthy(w.holds > 0, "held")
end)
T.test("seen in the street first, then a save made up there is loaded: held as well", function()
    local h, rows = sky()
    local w = world(h, rows)
    w.me = { x = SPOT.x + 300, y = SPOT.y, z = SPOT.z, h = 0 }
    w.run(1)
    local x, y, z = Shell.arrival(Remote.shell_frame(h))
    w.me = { x = x, y = y, z = z, h = 0 }
    w.rt:look_again()                                   -- vcl.luau, when another save is there
    w.run(2)
    T.truthy(w.holds > 0, "held")
end)
T.test("the script starts while he falls from up there: caught; a man who stands on a roof below is left alone", function()
    local h, rows = sky()
    local w = world(h, rows)
    local x, y, z = Shell.arrival(Remote.shell_frame(h))
    w.me = { x = x, y = y, z = z - 4, h = 0 }
    for k = 1, 24 do
        if not w.held then w.me.z = w.me.z - 0.5 end
        w.rt:tick(0.05)
        if k % 3 == 0 then T.wait(1) end
    end
    T.truthy(w.holds > 0, "caught")
    local w2 = world(h, rows)
    w2.me = { x = x, y = y, z = z - 12, h = 0 }
    w2.run(3)
    T.truthy(w2.holds == 0 and w2.rt.inside == nil, "a roof is a place to stand")
end)

local function with_kept(box, fn)
    Ports.kept = { get = function(k) return box[k] end, set = function(k, v) box[k] = v return true end }
    local ok, err = pcall(fn)
    Ports.kept = nil
    if not ok then error(err, 0) end
end
T.test("doors do not fill the exchange with the Studio", function()
    for _, doors in ipairs({ 0, 6, 10, 20 }) do
        with_kept({}, function()
            T.wait(1) local ex, n, code = Ports.exchange("vcl_studio"), 0, nil
            for k = 1, 40 do
                local walls = {}
                for i = 1, 10 do
                    local ops = {}
                    for o = 1, math.floor(doors / 10) + ((i <= doors % 10) and 1 or 0) do ops[o] = { at = 2 + (o - 1) * 3, width = 1, door = { model = "oak" } } end
                    walls[i] = { x1 = 0, y1 = i, x2 = 9, y2 = i, z = 0, style = "h", openings = ops }
                end
                T.wait(1) local r
                r, code = Link.export({ exchange = ex, id = "remote." .. k, name = "x", frame = { x = 0, y = 0, z = 0, heading = 0 },
                    zones = { { x = 0, y = 0, hx = 5, hy = 5, zmin = 0, zmax = 3 } }, finish = WITH,
                    interiors = { list = function() return { { model = "a", x = 0, y = 0, z = 0, h = 0, flags = 0 } } end },
                    architect = { walls = function() return walls end } })
                if not r then break end
                n = k
            end
            T.truthy(n >= 20, "homes with " .. doors .. " doors: " .. n .. " " .. tostring(code))
        end)
    end
end)

T.test("works done while the partitions cannot be written: the job stays until they are", function()
    local payload, gen, arch_fail, slots, money = nil, 0, false, { "", "" }, 1e7
    local h = assert(Remote.clean({ n = 1, x = 100, y = 0, z = 10, heading = 0, w = 8, d = 6, name = "Home", finish = Remote.NEW }))
    local bank = { balance = function() return money end, room = function() return 1e9 end,
        debit = function(n) money = money - n return n end, credit = function(n) money = money + n return n end }
    local day = 1
    local function start()
        local c = Core.new({ catalog = { Remote.definition(h) }, bank = bank,
            store = { load = function() return gen, payload, nil end, save = function(_, t) payload = t return true end } })
        c:sync()
        local s = {}
        for i = 1, 2 do s[i] = { load = function() return gen, slots[i], nil end, save = function(_, t) if arch_fail then return false end slots[i] = t return true end } end
        local a = Architect.new({ slots = s, frames = function() return { x = 0, y = 0, z = 0, heading = 0 } end, owned = function() return true end })
        a:tick(1)
        local things = { state = "ready", version = function() return 1 end, list = function() return {} end }
        local app = { interiors = things, architect = a, catalog = { def = function() return nil end } }
        local p = D.ports({ core = c, furnish = function() return app end, home = function() return h end, inside = function() return false end,
            looks = { set = function() return true end }, changed = function() end })
        local r = Rentals.new({ core = c, log = function() end, notify = function() end, random = function() return 0.5 end })
        local o = D.new({ core = c, rentals = r, log = function() end, notify = function() end, clock = function() return day end, facts = p.facts, version = p.version, piece = p.piece, apply = p.apply })
        return c, a, o, r
    end
    local c, a, o, r = start()
    c:buy("remote.1") for _ = 1, 5 do c:sync() end
    assert(a:set_walls("remote.1", { { x1 = -4, y1 = 3, x2 = 4, y2 = 3, z = 0, style = "a", openings = { { at = 3, width = 1.2 } } } }))
    assert(a:flush())
    local function run(n, dt) for k = 1, n do if k % 3 == 0 then T.wait(1) end day = day + dt c:sync() r:tick(0) o:tick(30) a:tick(0.6) end end
    run(60, 0)
    local before = money
    T.truthy(o:order("remote.1", { door = "white" }))
    arch_fail = true
    run(20, 1)
    c, a, o, r = start()
    arch_fail = false
    run(20, 1)
    T.truthy(a:walls("remote.1")[1].openings[1].door ~= nil or o:job("remote.1") ~= nil or money == before, "the door, the job or the money")
end)

T.test("a home sold while a refund waits: the refund is paid all the same", function()
    local payload, gen, money, full, day = nil, 0, 1e7, false, 1
    local h = assert(Remote.clean({ n = 1, x = 100, y = 0, z = 10, heading = 0, w = 8, d = 6, name = "Home", finish = Remote.NEW }))
    local bank = { balance = function() return money end, room = function() return 1e9 end,
        debit = function(n) money = money - n return n end, credit = function(n) if full then return -1 end money = money + n return n end }
    local c = Core.new({ catalog = { Remote.definition(h) }, bank = bank, store = { load = function() return gen, payload, nil end, save = function(_, t) payload = t return true end } })
    c:sync()
    local r = Rentals.new({ core = c, log = function() end, notify = function() end, random = function() return 0.5 end })
    local o = D.new({ core = c, rentals = r, log = function() end, notify = function() end, clock = function() return day end,
        facts = function() return { finish = h.finish, items = {}, walls = {} } end, version = function() return 1 end, piece = function() return nil end, apply = function() return true end })
    c:buy("remote.1") for _ = 1, 5 do c:sync() end
    for _ = 1, 60 do T.wait(1) c:sync() r:tick(0) o:tick(0) end
    local m0 = money
    T.truthy(o:order("remote.1", { finish = Finish.LOOKS[3].finish }))
    full = true
    T.truthy(o:cancel("remote.1"))
    full = false
    local due = o:job("remote.1").due
    T.truthy(due > 0 and m0 > money, "a refund waits")
    T.truthy(o:warning("remote.1"):find("paid to you") ~= nil, "the question before the sale says so")
    local m1, resale = money, c:resale_price("remote.1")
    T.truthy(c:sell("remote.1"))
    for _ = 1, 100 do day = day + 0.01 c:sync() r:tick(0) o:tick(1) end
    T.equal(money - m1 - resale, due, "the refund, once")
end)

T.test("a light set while the save is busy is written a moment later", function()
    local busy, kept = true, nil
    local rooms = Living.rooms({ home = function() return { frame = { x = 0, y = 0, z = 0, heading = 0 }, w = 8, d = 6, version = "1" } end,
        walls = function() return {} end, lamps = function() return { { 0, 3, room = 1 } } end, load = function() return nil end,
        save = function(_, t) if busy then return false end kept = t return true end, log = function() end })
    rooms:press("a", 0)
    rooms:tick(10) busy = false
    for _ = 1, 50 do rooms:tick(10) end rooms:flush()
    T.truthy(kept ~= nil, "kept")
end)
T.test("the light of the rooms of the largest home never costs more than a tick", function()
    local Lighting = require("vcl_lighting")
    local walls = {}
    for i = 1, 60 do
        local row, col = math.floor((i - 1) / 5), (i - 1) % 5
        local y = 1.8 + row * 1.9
        walls[i] = { x1 = -12.5 + col * 5, y1 = y, x2 = -7.5 + col * 5, y2 = y, z = 0, openings = { { at = 0.6, width = 1 }, { at = 2, width = 1 }, { at = 3.4, width = 1 } } }
    end
    local version, changed = "1", 0
    local R = Living.rooms({ home = function() return { frame = { x = 0, y = 0, z = 0, heading = 0 }, w = 25, d = 25, version = version } end,
        walls = function() return walls end, lamps = function(w, d, list) return Lighting.place(w, d, list, Finish.LIGHTS[1]) end,
        load = function() return "1 0,30,4 50,120" end, save = function() return true end, changed = function() changed = changed + 1 end, log = function() end })
    local spots = Lighting.place(25, 25, walls, Finish.LIGHTS[1])
    T.wait(1)
    local function visit(n)
        for _ = 1, n do
            R:tick(0.05)
            R:version("a")
            for _, s in ipairs(spots) do R:level("a", s[1], s[2], s.room) end
            R:switches("a")
            T.wait(1)
        end
    end
    visit(1)
    T.equal(#R:switches("a"), 0, "the switches come when they are all known")
    visit(400)
    T.truthy(#R:switches("a") > 100, "and they come")
    local low = 0
    for _, s in ipairs(spots) do if R:level("a", s[1], s[2], s.room) < 1 then low = low + 1 end end
    T.truthy(low >= 1, "the dark rooms of the save are dark")
    R:press("a", spots[1].room)
    visit(3)
    version = "2"
    visit(400)
    T.truthy(#R:switches("a") > 100, "again after a change of the partitions")
end)

T.test("a project of the most pieces and partitions comes in within one tick", function()
    local Interiors, Project = require("vcl_interiors"), require("vcl_project")
    local items, walls = {}, {}
    for i = 1, Project.MAX_ITEMS do
        items[i] = { model = "prop_a_" .. (i % 40), x = (i % 20) - 9.5, y = math.floor(i / 20) * 0.6 + 0.3, z = 0, h = 0, flags = 0 }
    end
    for i = 1, 10 do walls[i] = { x1 = -9.5, y1 = i, x2 = 9.5, y2 = i, z = 0, style = "h", openings = { { at = 2, width = 1 }, { at = 5, width = 1 } } } end
    local frame = { x = 0, y = 0, z = 0, heading = 0, n = 1 }
    T.wait(1)
    local p = Project.build({ id = "remote.1", frame = frame, items = items, walls = walls })
    T.wait(1)
    local small = Pack.close(p)
    local int = Interiors.new({ store = { capacity = function() return 15000 end }, frames = function() return frame end, owned = function() return true end })
    int.state = "ready"
    local arch = Architect.new({ slots = {}, frames = function() return frame end, owned = function() return true end })
    arch.status = "ok"
    T.wait(1)
    local res, why = Link.import({ exchange = { read = function() return Pack.open_box({ inbox = { ["remote.1"] = small } }) end, write = function() return true end },
        id = "remote.1", frame = frame, interiors = int, architect = arch, inside = function() return true end })
    for _ = 1, 30000 do frame.n = frame.n + 1 end           -- what the rest of VCL needs in the same tick
    T.equal(res and res.placed or why, Project.MAX_ITEMS)
end)
