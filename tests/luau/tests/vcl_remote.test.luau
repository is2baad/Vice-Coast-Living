-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Remote homes: the list, the definitions, and the passage with a simulated world.
local T = require("vise_test")
local Shell = require("vcl_shell")
local Remote = require("vcl_remote")
local Runtime = require("vcl_remote_runtime")
local Definition = require("vcl_definition")
local Core = require("vcl_core")

local function near(a, b, eps) return math.abs(a - b) <= (eps or 1e-6) end
local SPOT = { x = -722.48, y = -1182.10, z = 6.36, heading = 5.938 }

T.test("a home is created in front of a door, with defaults, and read back as written", function()
    local list = {}
    local h, why = Remote.create(list, SPOT, { door = "40E6500E46DCABE2" })
    T.truthy(h ~= nil, "created: " .. tostring(why))
    T.truthy(h.n == 1 and h.w == 8 and h.d == 6 and h.slot == 0 and h.name == "Private home 1", "defaults")
    T.truthy(h.door == "40e6500e46dcabe2", "door hash kept, lower case")
    local back, dropped = Remote.read(Remote.write(list))
    T.truthy(#back == 1 and #dropped == 0, "read back")
    for _, k in ipairs({ "n", "x", "y", "z", "heading", "w", "d", "slot", "name", "door" }) do
        T.truthy(back[1][k] == h[k], "same " .. k)
    end
end)

T.test("refusals: bad spot, too close, sizes, full list", function()
    local list = {}
    local _, why = Remote.create(list, { x = 1, y = 2 })
    T.truthy(why == "bad_spot", "no height, no heading")
    T.truthy(Remote.create(list, SPOT) ~= nil, "first")
    _, why = Remote.create(list, { x = SPOT.x + 1, y = SPOT.y, z = SPOT.z, heading = 0 })
    T.truthy(why == "too_close", "one metre away")
    _, why = Remote.create(list, { x = SPOT.x + 10, y = SPOT.y, z = SPOT.z, heading = 0 }, { w = 2, d = 6 })
    T.truthy(why == "too_small", "two metres wide")
    _, why = Remote.create(list, { x = SPOT.x + 10, y = SPOT.y, z = SPOT.z, heading = 0 }, { w = 8, d = 40 })
    T.truthy(why == "too_large", "forty metres deep")
    _, why = Remote.create(list, { x = 0, y = 0, z = 2650, heading = 0 })
    T.truthy(Remote.create(list, { x = 0, y = 0, z = -2600, heading = 0 }) == nil, "too deep for the game")
    local far = {}
    for i = 1, Remote.MAX do
        T.truthy(Remote.create(far, { x = i * 100, y = 0, z = 10, heading = 0 }) ~= nil, "home " .. i)
    end
    _, why = Remote.create(far, { x = -500, y = 0, z = 10, heading = 0 })
    T.truthy(why == "full", "the list is full")
end)

T.test("homes at neighbouring doors never share a level; far ones reuse the first", function()
    local list = {}
    local a = Remote.create(list, SPOT)
    local b = Remote.create(list, { x = SPOT.x + 4, y = SPOT.y, z = SPOT.z, heading = 1 })
    local c = Remote.create(list, { x = SPOT.x + 8, y = SPOT.y + 3, z = SPOT.z + 3, heading = 2 })
    local d = Remote.create(list, { x = SPOT.x + 900, y = SPOT.y, z = SPOT.z, heading = 0 })
    T.truthy(a.slot == 0 and b.slot == 1 and c.slot == 2 and d.slot == 0, "levels")
    T.truthy(near(Remote.floor(a) - Remote.floor(b), Remote.STEP), "one step apart")
    -- Their rooms cannot touch: 8 m between floors, 3.15 m of room.
    T.truthy(Remote.STEP > Shell.HEIGHT + 1, "a step is taller than a room")
    -- A removed home frees its level for the next one; the others keep theirs.
    T.truthy(Remote.remove(list, b.n), "removed")
    local e = Remote.create(list, { x = SPOT.x + 2, y = SPOT.y + 2, z = SPOT.z, heading = 0 })
    T.truthy(e.slot == 1 and e.n == 5, "level reused, number never reused: " .. e.slot .. " " .. e.n)
    T.truthy(Remote.find(list, c.n).slot == 2, "the others did not move")
end)

T.test("a stored list with damaged records keeps the good ones", function()
    local list, dropped = Remote.read({ format = 1, homes = {
        { n = 1, x = 1, y = 2, z = 3, heading = 0, w = 8, d = 6, slot = 0 },
        { n = 1, x = 50, y = 2, z = 3, heading = 0, w = 8, d = 6, slot = 0 },
        { n = 3, x = 1, y = 2, z = 3, heading = 0, w = 1, d = 6 },
        "junk",
        { n = 5, x = 9, y = 9, z = 9, heading = 0, w = 5, d = 5, slot = 99 },
        { n = 6, x = 80, y = 2, z = 3, heading = 0.5, w = 5, d = 5, name = "My <b>loft</b>!" },
    } })
    T.truthy(#list == 2 and list[1].n == 1 and list[2].n == 6, "two good ones")
    T.truthy(#dropped == 4, "four dropped: " .. #dropped)
    T.truthy(list[2].name == "My bloftb", "the name is cleaned: " .. list[2].name)
    T.truthy(#Remote.read(nil) == 0 and #Remote.read({ format = 2, homes = {} }) == 0, "unknown formats give an empty list")
end)

T.test("the definition is an ordinary property: it passes every check and Core takes it", function()
    local list = {}
    local h = Remote.create(list, SPOT, { w = 6.4, d = 4.8, name = "Bay loft" })
    local def = Remote.definition(h)
    local ok, errors = Definition.check(def)
    T.truthy(ok, "definition check: " .. table.concat(errors or {}, "; "))
    T.truthy(def.id == "remote.1" and def.name == "Bay loft", "id and name")
    T.truthy(near(def.frame.z, Remote.floor(h) + 1, 1e-6) and Remote.floor(h) <= SPOT.z - 60, "the frame stands 1 m above a floor at least 60 m under the door")
    T.truthy(def.price == 225000, "price by area: " .. def.price)
    local okC, errs = Core.check_catalog({ def })
    T.truthy(okC, "core check: " .. table.concat(errs or {}, "; "))
    -- The furnishing box holds the whole room and nothing of the street above.
    local b = def.interior[1]
    local ax = Shell.axes(Remote.shell_frame(h))
    for _, p in ipairs({ { -3.2, 0 }, { 3.2, 0 }, { -3.2, 4.8 }, { 3.2, 4.8 } }) do
        local x, y = Shell.world(ax, p[1], p[2], 0)
        local dx, dy = x - b.x, y - b.y
        local c, s = math.cos(-b.heading), math.sin(-b.heading)
        local lx, ly = dx * c - dy * s, dx * s + dy * c
        T.truthy(math.abs(lx) <= b.hx + 1e-6 and math.abs(ly) <= b.hy + 1e-6, "corner inside the box")
    end
    T.truthy(b.zmax < SPOT.z - 50, "the box stays under the ground")
    local cat = Remote.catalog({ { id = "remote.1", name = "taken" }, { id = "x" } }, list)
    T.truthy(#cat == 2, "an id already in the catalog is left alone")
    T.truthy(Remote.number("remote.12") == 12 and Remote.number("borough.apt1") == nil, "ids")
end)

T.test("a number is never given twice, even after the list was stored with its last home removed", function()
    local list = {}
    Remote.create(list, SPOT)
    local b = Remote.create(list, { x = SPOT.x + 300, y = SPOT.y, z = SPOT.z, heading = 0 })
    T.truthy(Remote.remove(list, b.n), "the last one is removed")
    local back = Remote.read(Remote.write(list))
    local c = Remote.create(back, { x = SPOT.x + 600, y = SPOT.y, z = SPOT.z, heading = 0 })
    T.truthy(c.n == 3, "the next number is 3, not 2 again: " .. c.n)
end)

T.test("joining the catalog: a home too close to another property's door is left out, the rest stays sound", function()
    local base = { { id = "villa", name = "Villa", price = 100000, entry = { x = 10, y = 10, z = 5 } } }
    local list = {}
    Remote.create(list, { x = 11, y = 10, z = 5, heading = 0 })        -- 1 m from the villa's door
    Remote.create(list, { x = 400, y = 10, z = 5, heading = 0 })
    local merged, refused = Remote.merge(base, list, Core.check_catalog)
    T.truthy(#merged == 2 and merged[2].id == "remote.2", "only the far one joins")
    T.truthy(#refused == 1 and refused[1].n == 1 and string.find(refused[1].why, "door closer", 1, true), "the reason is given")
    T.truthy(Core.check_catalog(merged), "the catalog is still sound")
    T.truthy(#base == 1, "the catalog given is not changed")
end)

T.test("Core takes, replaces and drops a home while the game runs", function()
    local store = { text = nil }
    local core = Core.new({
        catalog = { { id = "villa", name = "Villa", price = 100000, entry = { x = 10, y = 10, z = 5 } } },
        store = { read = function() return store.text end, write = function(s) store.text = s return true end },
        bank = { balance = function() return 500000 end, add = function() return true end, remove = function() return true end },
        clock = function() return 0 end,
    })
    local list = {}
    local h = Remote.create(list, { x = 400, y = 10, z = 5, heading = 0 })
    T.truthy(core:add(Remote.definition(h)), "added")
    T.truthy(core.index["remote.1"] ~= nil and #core.catalog == 2, "in the catalog")
    local again, why = core:add(Remote.definition(h))
    T.truthy(not again and string.find(why, "duplicate", 1, true), "not twice")
    local near = Remote.create(list, { x = 11, y = 10, z = 5, heading = 0 })
    local ok2, why2 = core:add(Remote.definition(near))
    T.truthy(ok2, "a single entry checks alone: " .. tostring(why2))
    T.truthy(core:drop("remote.2"), "and can be dropped")
    Remote.resize(list, h.n, 12, 8)
    T.truthy(core:replace(Remote.definition(h)), "replaced")
    T.truthy(core.index["remote.1"].remote.width == 12 and core.index["remote.1"].price == Remote.price(h), "new size, new price")
    T.truthy(core:drop("remote.1") and core.index["remote.1"] == nil and #core.catalog == 1, "dropped")
    T.truthy(not core:drop("nothing"), "unknown ids are refused")
end)

T.test("a remote definition with a wrong room is refused by the definition checks", function()
    local list = {}
    local h = Remote.create(list, SPOT)
    local def = Remote.definition(h)
    def.remote.floor = SPOT.z - 5
    local ok, errors = Definition.check(def)
    T.truthy(not ok and string.find(table.concat(errors, ";"), "20 m under", 1, true), "a room 5 m under the door")
    def = Remote.definition(h)
    def.remote.width = 40
    T.truthy(not Definition.check(def), "a room 40 m wide")
    def = Remote.definition(h)
    def.remote.door = nil
    T.truthy(not Definition.check(def), "no door")
end)

-- A simulated world ---------------------------------------------------------------------------------------------
local function world(opts)
    opts = opts or {}
    local w = { objects = {}, next = 1, me = { x = SPOT.x, y = SPOT.y, z = SPOT.z, h = SPOT.heading }, held = false,
        logs = {}, hints = {}, curtain = 0, notes = {}, explained = {}, events = {}, lights = 0, press = false,
        moves = {}, settled = true, delay = opts.delay or 0, clock = 0, refuse = opts.refuse }
    w.props = {
        valid = function() return true end,
        request = function(model, x, y, z)
            if w.refuse and w.refuse(model) then return false end
            w.objects[w.next] = { model = model, x = x, y = y, z = z, at = w.clock + w.delay }
            w.next = w.next + 1
            return true
        end,
        -- The nearest one, as the game answers.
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
        place = function(e, x, y, z, heading) local ob = w.objects[e] ob.x, ob.y, ob.z, ob.heading = x, y, z, heading end,
        freeze = function() end,
        exists = function(e) return w.objects[e] ~= nil end,
        delete = function(e) w.objects[e] = nil end,
        where = function(e) local ob = w.objects[e] if ob then return ob.x, ob.y, ob.z end end,
        same = function(model, x, y, z, r)
            local out = {}
            for id, ob in pairs(w.objects) do
                if ob.model == model and ob.at <= w.clock and math.sqrt((ob.x - x) ^ 2 + (ob.y - y) ^ 2 + (ob.z - z) ^ 2) <= r then out[#out + 1] = id end
            end
            return out
        end,
        light = function() w.lights = w.lights + 1 end,
        ray = function(ax, ay, az, bx, by, bz)
            -- Straight down: the highest slab top under the start, within the slab's 5 m square.
            local best = nil
            for _, ob in pairs(w.objects) do
                if ob.model == Shell.FLOOR.name and math.abs(ob.x - ax) <= 2.5 and math.abs(ob.y - ay) <= 2.5 then
                    local top = ob.z + Shell.FLOOR_DROP
                    if top <= az and top >= bz and (not best or top > best) then best = top end
                end
            end
            if best then return ax, ay, best, 1 end
            return nil
        end,
    }
    w.travel = {
        where = function() return w.me.x, w.me.y, w.me.z, w.me.h end,
        move = function(x, y, z, h)
            w.me = { x = x, y = y, z = z, h = h }
            w.moves[#w.moves + 1] = { x = x, y = y, z = z, h = h, held = w.held, curtain = w.curtain }
        end,
        hold = function(on) w.held = on end,
        collide = function() end,
        settled = function() return w.settled end,
    }
    return w
end
local function runtime(w, rows, more)
    return Runtime.new({
        arrive = more and more.arrive or nil,
        travel = w.travel, props = w.props, homes = function() return rows end,
        pressed = function() local p = w.press w.press = false return p end,
        hint = function(t) w.hint = t end, curtain = function(a) w.curtain = a end,
        notify = function(t) w.notes[#w.notes + 1] = t end,
        explain = function(id, why) w.explained[#w.explained + 1] = id .. ":" .. tostring(why) end,
        log = function(s) w.logs[#w.logs + 1] = s end,
        emit = function(name, p) w.events[#w.events + 1] = name .. ":" .. p.id .. ":" .. tostring(p.inside) end,
    })
end
local function run(w, rt, seconds)
    for k = 1, math.floor(seconds / 0.05 + 0.5) do
        if k % 20 == 0 then T.wait(1) end       -- the test host counts the work of one callback
        w.clock = w.clock + 0.05
        rt:tick(0.05)
    end
end
local function count(w) local n = 0 for _ in pairs(w.objects) do n = n + 1 end return n end
local function logged(w, part)
    for _, l in ipairs(w.logs) do if string.find(l, part, 1, true) then return l end end
    return nil
end
local function home(opts)
    local list = {}
    local h = Remote.create(list, SPOT, opts or { w = 6.4, d = 4.8, name = "Bay loft" })
    return h, { { id = Remote.id(h), home = h, name = h.name, may = true, verb = "Enter" } }
end

-- In front of the front door, inside, looking at it.
local function leaving(h)
    local x, y, z, hd = Shell.leaving(Remote.shell_frame(h))
    return { x = x, y = y, z = z, h = hd }
end

T.test("near its door the room is built ahead, and the key takes the player in and back to the very spot", function()
    local h, rows = home()
    local w = world({ delay = 0.1 })
    local rt = runtime(w, rows)
    run(w, rt, 2)
    T.truthy(logged(w, "VCL|REMOTE|BUILT|remote.1|pieces=16|placed=16|missed=0"), "built ahead")
    T.truthy(w.hint == "E   Enter Bay loft", "the hint at the door: " .. tostring(w.hint))
    T.truthy(#w.moves == 0 and not w.held, "the player has not been touched")
    w.press = true
    run(w, rt, 1.5)
    T.truthy(rt.inside == "remote.1" and not w.held and w.curtain == 0, "inside, free, curtain gone")
    T.truthy(#w.moves == 1 and w.moves[1].held and w.moves[1].curtain >= 1, "moved once, held, behind the curtain")
    local frame = Remote.shell_frame(h)
    T.truthy(Shell.inside(frame, h.w, h.d, w.me.x, w.me.y, w.me.z), "he stands in the room")
    T.truthy(near(w.me.z, Remote.floor(h) + 1, 1e-6), "one metre above its floor")
    T.truthy(w.events[1] == "vcl.remote:remote.1:true", "the other scripts are told")
    T.truthy(w.lights > 0, "the room is lit")
    T.truthy(w.hint == nil, "where he arrives, his back to the door, nothing is offered")
    w.me = leaving(h)
    run(w, rt, 0.1)
    T.truthy(w.hint == "E   Leave Bay loft", "the way out is offered at the door")
    -- Walking into the room: no hint; back at the door: the key leaves.
    local ax = Shell.axes(frame)
    w.me.x, w.me.y = Shell.world(ax, 2, 4, 0)
    run(w, rt, 0.2)
    T.truthy(w.hint == nil, "no hint in the middle of the room")
    w.press = true
    run(w, rt, 0.2)
    T.truthy(rt.inside == "remote.1", "the key does nothing away from the door")
    w.me = leaving(h)
    w.press = true
    run(w, rt, 1.5)
    T.truthy(rt.inside == nil and not w.held and w.curtain == 0, "outside, free")
    T.truthy(near(w.me.x, SPOT.x) and near(w.me.y, SPOT.y) and near(w.me.z, SPOT.z), "on the very spot")
    T.truthy(near(w.me.h, SPOT.heading + math.pi), "his back to the door")
    T.truthy(w.events[2] == "vcl.remote:remote.1:false", "and the other scripts are told")
    T.truthy(count(w) == 16, "the room stays while he is near")
end)

T.test("the passage waits for a slow room in the light and never moves the player before it is whole", function()
    local _, rows = home()
    local w = world({ delay = 3 })
    local rt = runtime(w, rows)
    run(w, rt, 0.3)
    w.press = true
    run(w, rt, 2)
    T.truthy(rt.job ~= nil and #w.moves == 0 and w.curtain == 0 and not w.held, "waiting at the door, in the light, free")
    T.truthy(w.hint == "Preparing Bay loft...", "and told so: " .. tostring(w.hint))
    run(w, rt, 14)
    T.truthy(rt.inside == "remote.1" and #w.moves == 1, "in, once the room is whole")
end)

T.test("a room the game cannot make is not entered: the player stays at the door and is told", function()
    local _, rows = home()
    local w = world({ refuse = function(model)
        for _, m in ipairs(Shell.INSTEAD) do if m.model == model then return true end end
        return model == Shell.FLOOR.name
    end })
    local rt = runtime(w, rows)
    run(w, rt, 1)
    w.press = true
    run(w, rt, 3)
    T.truthy(rt.inside == nil and #w.moves == 0 and not w.held and w.curtain == 0, "not moved, free, curtain gone")
    T.truthy(w.notes[1] == "Unable to load the floor of this home. Please try again.", "told: " .. tostring(w.notes[1]))
    T.truthy(logged(w, "VCL|REMOTE|FAILED|remote.1|the room is not whole"), "logged")
    T.truthy(count(w) == 0 and rt.job == nil, "nothing half made stays: " .. count(w))
end)

T.test("a home he may not enter: no passage, the reason is explained", function()
    local _, rows = home()
    rows[1].may, rows[1].why, rows[1].note = false, "locked", "Bay loft is locked"
    local w = world()
    local rt = runtime(w, rows)
    run(w, rt, 1)
    T.truthy(count(w) == 0, "no room is built for a closed home")
    T.truthy(w.hint == "Bay loft is locked", "the door says why")
    w.press = true
    run(w, rt, 1)
    T.truthy(rt.inside == nil and #w.moves == 0 and w.explained[1] == "remote.1:locked", "explained, not moved")
end)

T.test("far from the door the room is taken away; it comes back on the way back", function()
    local _, rows = home()
    local w = world()
    local rt = runtime(w, rows)
    run(w, rt, 1)
    T.truthy(count(w) == 16, "built")
    w.me.x = SPOT.x + 200
    run(w, rt, 0.5)
    T.truthy(count(w) == 0 and logged(w, "VCL|REMOTE|UNLOAD|remote.1|pieces=16"), "taken away")
    w.me.x = SPOT.x + 10
    run(w, rt, 1)
    T.truthy(count(w) == 16, "built again")
end)

T.test("found in the room's place with no room (a save made inside): held, the room is made, the visit goes on", function()
    local h, rows = home()
    local w = world({ delay = 0.2 })
    w.me.x, w.me.y, w.me.z = Shell.arrival(Remote.shell_frame(h))
    local rt = runtime(w, rows)
    rt:tick(0.05)
    T.truthy(w.held and w.curtain >= 1, "held in the dark at the first tick")
    run(w, rt, 2)
    T.truthy(rt.inside == "remote.1" and not w.held and w.curtain == 0, "the visit goes on")
    T.truthy(count(w) == 16, "in a whole room")
end)

T.test("found in the room's place of a home that cannot be made or is no longer his: taken to the door", function()
    local h, rows = home()
    local w = world({ refuse = function() return true end })
    w.me.x, w.me.y, w.me.z = Shell.arrival(Remote.shell_frame(h))
    local rt = runtime(w, rows)
    run(w, rt, 3)
    T.truthy(rt.inside == nil and not w.held, "out and free")
    T.truthy(near(w.me.x, SPOT.x) and near(w.me.z, SPOT.z), "at the door")
    local h2, rows2 = home()
    rows2[1].may, rows2[1].evict, rows2[1].why = false, true, "rented"
    local w2 = world()
    w2.me.x, w2.me.y, w2.me.z = Shell.arrival(Remote.shell_frame(h2))
    local rt2 = runtime(w2, rows2)
    run(w2, rt2, 2)
    T.truthy(rt2.inside == nil and near(w2.me.z, SPOT.z), "a let home puts him at the door")
end)

T.test("falling under the floor, or a home let while he is in: back to the door", function()
    local h, rows = home()
    local w = world()
    local rt = runtime(w, rows)
    run(w, rt, 1)
    w.press = true
    run(w, rt, 1.5)
    T.truthy(rt.inside == "remote.1", "in")
    w.me.z = Remote.floor(h) - 6
    run(w, rt, 1.5)
    T.truthy(rt.inside == nil and near(w.me.z, SPOT.z), "rescued to the door")
    T.truthy(logged(w, "VCL|REMOTE|RESCUE|remote.1|fell"), "logged")
    w.press = true
    run(w, rt, 1.5)
    T.truthy(rt.inside == "remote.1", "in again")
    -- Locked from inside: he stays. Let: he is put out.
    rows[1].may, rows[1].why = false, "locked"
    run(w, rt, 0.5)
    T.truthy(rt.inside == "remote.1", "locking does not put the owner out")
    rows[1].evict, rows[1].why = true, "rented"
    run(w, rt, 1.5)
    T.truthy(rt.inside == nil and near(w.me.z, SPOT.z), "a tenant moving in puts him at the door")
end)

T.test("a room resized while he is away is rebuilt to its new size; reloading the script makes no second room", function()
    local h, rows = home()
    local w = world()
    local rt = runtime(w, rows)
    run(w, rt, 1)
    T.truthy(count(w) == 16, "6.4 x 4.8")
    h.w, h.d = 12, 9
    run(w, rt, 2)
    local list = Shell.plan(Remote.shell_frame(h), 12, 9)
    T.truthy(count(w) == #list, "rebuilt: " .. count(w) .. " of " .. #list)
    -- A new script instance over the same world: every piece is taken over.
    local rt2 = runtime(w, rows)
    run(w, rt2, 2)
    T.truthy(count(w) == #list, "no piece made twice")
    T.truthy(logged(w, "placed=" .. #list .. "|missed=0"), "all taken over")
    rt2:release()
    T.truthy(count(w) == 0, "release leaves nothing behind")
end)

T.test("the script stops while he is inside: he is put at the door and nothing is left", function()
    local _, rows = home()
    local w = world()
    local rt = runtime(w, rows)
    run(w, rt, 1)
    w.press = true
    run(w, rt, 1.5)
    T.truthy(rt.inside == "remote.1", "in")
    rt:release()
    T.truthy(near(w.me.x, SPOT.x) and near(w.me.z, SPOT.z) and not w.held and w.curtain == 0, "at the door, free")
    T.truthy(count(w) == 0, "no piece left")
end)

T.test("the way out from a menu works anywhere in the room, and the camera is put behind the player each way", function()
    local h, rows = home()
    local w = world()
    w.faced = 0
    w.travel.face = function() w.faced = w.faced + 1 end
    local rt = runtime(w, rows)
    T.truthy(rt:leave() == false, "nothing to leave on the street")
    run(w, rt, 1)
    w.press = true
    run(w, rt, 1.5)
    T.truthy(rt.inside == "remote.1" and w.faced >= 1, "in, camera behind him")
    local faced = w.faced
    w.me.x, w.me.y = Shell.world(Shell.axes(Remote.shell_frame(h)), 2, 5, 0)
    T.truthy(rt:leave() == true, "asked from the middle of the room")
    T.truthy(rt:leave() == false, "not twice")
    run(w, rt, 1.5)
    T.truthy(rt.inside == nil and near(w.me.x, SPOT.x) and near(w.me.z, SPOT.z), "at the door")
    T.truthy(w.faced > faced, "camera behind him again")
end)

T.test("a wall whose length is a whole number of panels still overlaps them (no hairline gap)", function()
    local list = Shell.plan({ x = 0, y = 0, z = 0, heading = 0 }, 12, 9)
    local front = {}
    for _, it in ipairs(list) do
        if it.kind == "wall" and math.abs(it.y) < 0.1 then front[#front + 1] = it.x end
    end
    table.sort(front)
    T.truthy(#front == 5, "five panels for 12 m: " .. #front)
    for i = 2, #front do
        T.truthy(front[i] - front[i - 1] < Shell.WALL.w - 0.02, "neighbours overlap: " .. (front[i] - front[i - 1]))
    end
    T.truthy(near(front[1], -4.5) and near(front[#front], 4.5), "the ends stay at the corners")
end)

T.test("two homes at neighbouring doors: each door leads to its own room", function()
    local list = {}
    local a = Remote.create(list, SPOT, { w = 6, d = 5, name = "A" })
    local b = Remote.create(list, { x = SPOT.x + 5, y = SPOT.y, z = SPOT.z, heading = 1 }, { w = 9, d = 7, name = "B" })
    local rows = {
        { id = Remote.id(a), home = a, name = "A", may = true }, { id = Remote.id(b), home = b, name = "B", may = true },
    }
    local w = world()
    local rt = runtime(w, rows)
    run(w, rt, 2)
    T.truthy(w.hint == "E   Enter A", "at A's door")
    w.me.x = SPOT.x + 5
    run(w, rt, 0.2)
    T.truthy(w.hint == "E   Enter B", "at B's door")
    w.press = true
    run(w, rt, 1.5)
    T.truthy(rt.inside == "remote.2", "in B")
    T.truthy(Shell.inside(Remote.shell_frame(b), b.w, b.d, w.me.x, w.me.y, w.me.z), "in B's room")
    T.truthy(not Shell.inside(Remote.shell_frame(a), a.w, a.d, w.me.x, w.me.y, w.me.z, 0.5), "not in A's")
end)

T.test("four homes side by side: one stands at a time, and it is always the one he goes to or is in", function()
    local list, rows = {}, {}
    for i = 1, 4 do
        local h = Remote.create(list, { x = SPOT.x + 3.6 * (i - 1), y = SPOT.y, z = SPOT.z, heading = SPOT.heading }, { w = 6.4, d = 4.8, name = "H" .. i })
        rows[i] = { id = Remote.id(h), home = h, name = h.name, may = true }
    end
    local w = world()
    local rt = runtime(w, rows)
    local worst = 0
    local function go(seconds)
        for _ = 1, math.floor(seconds / 0.1 + 0.5) do
            run(w, rt, 0.1)
            local n = 0
            for _ in pairs(rt.shells) do n = n + 1 end
            worst = math.max(worst, n)
        end
    end
    local one
    for i = 1, 4 do
        w.me = { x = SPOT.x + 3.6 * (i - 1), y = SPOT.y, z = SPOT.z, h = 0 }
        go(2)
        one = one or count(w)
        T.truthy(rt:standing(rows[i].id) and count(w) == one, "only home " .. i .. " stands: " .. count(w))
        w.press = true
        go(1.5)
        T.truthy(rt.inside == rows[i].id, "in home " .. i)
        for k = 1, 4 do T.truthy(rt:standing(rows[k].id) == (k == i), "furniture of " .. k .. " while in " .. i) end
        w.me = leaving(rows[i].home)
        w.press = true
        go(1.5)
        T.truthy(rt.inside == nil and rt:standing(rows[i].id), "out, and it stays")
        T.truthy(count(w) == one, "nothing else is built as he steps out")
        T.wait(1)
    end
    T.truthy(worst == 1, "never two rooms at once: " .. worst)
    T.truthy(rt:standing("borough.apt1"), "a property that is not a home at a door is not concerned")
end)

T.test("between two doors the standing home does not flicker; the key still opens the door he is at", function()
    local list = {}
    local a = Remote.create(list, SPOT, { w = 6, d = 5, name = "A" })
    local b = Remote.create(list, { x = SPOT.x + 3.2, y = SPOT.y, z = SPOT.z, heading = SPOT.heading }, { w = 6, d = 5, name = "B" })
    local rows = { { id = Remote.id(a), home = a, name = "A", may = true }, { id = Remote.id(b), home = b, name = "B", may = true } }
    local w = world()
    local rt = runtime(w, rows)
    run(w, rt, 1)
    w.me.x = SPOT.x + 1.9
    run(w, rt, 1)
    T.truthy(rt.pick == Remote.id(a), "A still stands, B is nearer by less than a metre")
    T.truthy(w.hint == "E   Enter B", "but B's door is the one he is at: " .. tostring(w.hint))
    w.press = true
    run(w, rt, 3)
    T.truthy(rt.inside == Remote.id(b) and rt.pick == Remote.id(b), "in B")
    T.truthy(rt.shells[Remote.id(a)] == nil, "A gave its place")
end)

T.test("a save loaded inside: the view the game left in the street comes back to the player", function()
    local h, rows = home()
    local w = world()
    local rt = runtime(w, rows)
    local away, back = 60, 0
    rt.o.travel.view_away = function() return away end
    rt.o.travel.view_back = function() back = back + 1 away = 3 end
    w.me.x, w.me.y, w.me.z = Shell.arrival(Remote.shell_frame(h))
    run(w, rt, 4)
    T.truthy(rt.inside == Remote.id(h), "the visit goes on")
    T.truthy(back == 1, "the view is brought back once: " .. back)
    away = 60
    run(w, rt, 16)
    local before = back
    away = 60
    run(w, rt, 1)
    T.truthy(back == before, "and left alone after a while (a camera of another script)")
end)

T.test("moved somewhere else by the game while inside: he is no longer inside, and nothing moves him", function()
    local h, rows = home()
    local w = world()
    local rt = runtime(w, rows)
    w.press = true
    run(w, rt, 3)
    T.truthy(rt.inside == Remote.id(h), "inside")
    local moves = #w.moves
    -- The game's own loading puts him on a street 100 m away (seen in game after a save made inside).
    w.me = { x = SPOT.x - 98, y = SPOT.y + 11, z = SPOT.z - 3.4, h = 2.8 }
    run(w, rt, 0.2)
    T.truthy(rt.inside == nil, "no longer inside")
    T.truthy(logged(w, "VCL|REMOTE|GONE|" .. Remote.id(h)) ~= nil, "it is logged")
    T.truthy(#w.moves == moves and not w.held and w.curtain == 0, "nothing moved him, nothing holds him, no curtain")
    T.truthy(w.events[#w.events] == "vcl.remote:" .. Remote.id(h) .. ":false", "the others are told")
    T.truthy(rt:leave() == false, "and there is nothing to leave")
end)

T.test("fallen under the floor inside the room's column: still a rescue to the door, not 'somewhere else'", function()
    local h, rows = home()
    local w = world()
    local rt = runtime(w, rows)
    w.press = true
    run(w, rt, 3)
    T.truthy(rt.inside == Remote.id(h), "inside")
    w.me.z = w.me.z - 9
    run(w, rt, 3)
    T.truthy(logged(w, "VCL|REMOTE|RESCUE|" .. Remote.id(h) .. "|fell") ~= nil, "rescued")
    T.truthy(logged(w, "VCL|REMOTE|GONE|") == nil, "not counted as gone")
    T.truthy(math.abs(w.me.x - SPOT.x) < 0.01 and math.abs(w.me.z - SPOT.z) < 0.01, "back at the door")
end)

T.test("the room is under the map whatever the height of the door", function()
    local list = {}
    -- Seen in game: a door on the 30th floor (z 93.65). Sixty metres under it is still in the open air.
    local high = Remote.create(list, { x = -763.58, y = -1254.02, z = 93.65, heading = 1.222 })
    T.truthy(near(Remote.floor(high), -Remote.DEPTH), "30th floor: " .. Remote.floor(high))
    local street = Remote.create(list, { x = 500, y = 500, z = 6.36, heading = 0 })
    T.truthy(near(Remote.floor(street), -Remote.DEPTH), "street level: " .. Remote.floor(street))
    -- A door that is itself under sea level keeps the whole depth between it and its room.
    local cellar = Remote.create(list, { x = 1500, y = 500, z = -10, heading = 0 })
    T.truthy(near(Remote.floor(cellar), -10 - Shell.STAND - Remote.DEPTH), "cellar: " .. Remote.floor(cellar))
    for _, h in ipairs(list) do
        local def = Remote.definition(h)
        T.truthy(Definition.check(def) == true, "definition accepted for home " .. h.n)
        T.truthy(def.remote.floor <= h.z - Remote.UNDER, "well under its door")
    end
end)

T.test("two doors of the same tower, 60 m apart in height, never get the same level", function()
    local list = {}
    local a = Remote.create(list, { x = 10, y = 20, z = 93.65, heading = 0 })
    local b = Remote.create(list, { x = 10.5, y = 20, z = 33.65, heading = 0 })
    T.truthy(a ~= nil and b ~= nil, "both created")
    T.truthy(math.abs(Remote.floor(a) - Remote.floor(b)) >= Remote.STEP - 0.01, "one level apart at least")
end)

T.test("a record from before the floor was stored keeps its place, and its neighbours keep clear of it", function()
    -- The first rule: 60 m under its own door (z 6.36 -> -54.64), no floor in the record.
    local stored = { format = Remote.FORMAT, next = 2, homes = { { n = 1, x = -722.48, y = -1182.1, z = 6.36,
        heading = 5.938, w = 8, d = 7, slot = 0, name = "Trial home 1" } } }
    local list = Remote.read(stored)
    T.truthy(#list == 1 and near(Remote.floor(list[1]), 6.36 - 1 - 60, 0.011), "kept where it was: " .. Remote.floor(list[1]))
    -- Written and read again: the floor is now in the record.
    local again = Remote.read(Remote.write(list))
    T.truthy(near(Remote.floor(again[1]), Remote.floor(list[1])), "the same after a save")
    T.truthy(Remote.write(list).homes[1].floor ~= nil, "stored from now on")
    -- A new neighbour: -60 would overlap the old room (-54.64 to -51.49 is 5.4 m away, less than a level).
    local nb = Remote.create(list, { x = -720, y = -1180, z = 6.36, heading = 0 })
    T.truthy(math.abs(Remote.floor(nb) - Remote.floor(list[1])) >= Remote.STEP - 0.01,
        "a level away: " .. Remote.floor(nb))
end)

T.test("a floor that is not under its door, or not a number, is refused", function()
    local ok, why = Remote.clean({ n = 1, x = 0, y = 0, z = 10, heading = 0, w = 8, d = 6, slot = 0, floor = 5 })
    T.truthy(ok == nil and why == "bad_floor", "too close under the door")
    ok, why = Remote.clean({ n = 1, x = 0, y = 0, z = 10, heading = 0, w = 8, d = 6, slot = 0, floor = "low" })
    T.truthy(ok == nil and why == "bad_floor", "not a number")
    ok, why = Remote.clean({ n = 1, x = 0, y = 0, z = 10, heading = 0, w = 8, d = 6, slot = 0, floor = -5000 })
    T.truthy(ok == nil and why == "bad_floor", "beyond what the game creates")
end)

T.test("the camera is asked behind the player again and again while the screen is black", function()
    local h, rows = home()
    local w = world()
    local faces = 0
    w.travel.face = function() faces = faces + 1 end
    local rt = runtime(w, rows)
    w.press = true
    run(w, rt, 3)
    T.truthy(rt.inside == Remote.id(h), "inside")
    T.truthy(faces >= 3, "asked several times on the way in: " .. faces)
    local before = faces
    w.me = leaving(h)
    w.press = true
    run(w, rt, 3)
    T.truthy(rt.inside == nil, "outside")
    T.truthy(faces - before >= 3, "and on the way out: " .. (faces - before))
end)

T.test("ceiling lamps: an even grid, four for 8 x 7 m, never more than the limit", function()
    local spots = Shell.lamps(8, 7)
    T.truthy(#spots == 4, "8 x 7: " .. #spots)
    for _, s in ipairs(spots) do
        T.truthy(math.abs(s[1]) < 4 and s[2] > 0 and s[2] < 7, "inside the room")
        T.truthy(math.abs(s[1]) > 1 and s[2] > 1 and s[2] < 6, "away from the walls and from the middle")
    end
    T.truthy(#Shell.lamps(3, 3) == 1, "the smallest room has one")
    T.truthy(#Shell.lamps(25, 25) <= Shell.LAMP.most, "the largest stays under the limit: " .. #Shell.lamps(25, 25))
    T.truthy(#Shell.lamps(25, 25) >= 16, "and is not left dark")
    local list, room = Shell.plan({ x = 0, y = 0, z = -60, heading = 0.7 }, 12, 8)
    local n = 0
    for _, it in ipairs(list) do
        if it.kind == "lamp" then
            n = n + 1
            T.truthy(it.model == Shell.LAMP.name, "the lamp model")
            T.truthy(near(it.z, -60 + Shell.HEIGHT - Shell.LAMP.drop, 1e-6), "just under the ceiling")
        end
    end
    T.truthy(n == room.lamps and n == 6, "12 x 8: " .. n)
    local open = Shell.plan({ x = 0, y = 0, z = 0, heading = 0 }, 8, 7, { ceiling = false })
    for _, it in ipairs(open) do T.truthy(it.kind ~= "lamp", "no ceiling, no lamp") end
end)

T.test("a lamp the game does not give leaves the room usable; a wall that does not come does not", function()
    local h, rows = home()
    local w = world()
    local real = w.props.request
    w.props.request = function(model, x, y, z)
        if model == Shell.LAMP.name then return false end
        return real(model, x, y, z)
    end
    local rt = runtime(w, rows)
    w.press = true
    run(w, rt, 3)
    T.truthy(rt.inside == Remote.id(h), "inside without its lamps")
end)

T.test("a home never visited opens from a little further, and the place of the key press is reported once", function()
    local h, rows = home()
    rows[1].reach = 3
    local w = world()
    local told = {}
    local rt = runtime(w, rows, { arrive = function(row, x, y, z, hd) told[#told + 1] = { row.id, x, y, z } end })
    w.me.x = h.x + 2.4                      -- beyond the usual reach, inside the wider one
    w.press = true
    run(w, rt, 3)
    T.truthy(rt.inside == Remote.id(h), "inside")
    T.truthy(#told == 1 and told[1][1] == Remote.id(h) and near(told[1][2], h.x + 2.4, 1e-6), "told once, with his place")
end)

T.test("a door moved at the key press (first visit): the room is rebuilt and entered, though the game deletes late", function()
    -- Seen in game on 24 Dec 2026: the first E at a home created from the list failed with "the room is not
    -- whole", because the pieces of the room just taken away could still be found for a moment.
    local h, rows = home()
    rows[1].reach = 3
    local w = world()
    local dying = {}
    local function purge()
        for id, at in pairs(dying) do
            if w.clock >= at then
                w.objects[id] = nil
                dying[id] = nil
            end
        end
    end
    local find, exists = w.props.find, w.props.exists
    w.props.delete = function(e) if w.objects[e] then dying[e] = w.clock + 0.4 end end
    w.props.find = function(...) purge() return find(...) end
    w.props.exists = function(e) purge() return exists(e) end
    local rt = runtime(w, rows, { arrive = function(row)
        row.home.x = row.home.x + 0.8           -- what Remote.adopt does: the door becomes where he stands
    end })
    run(w, rt, 2)                               -- the room is built ahead, at the files' place
    w.me.x = h.x + 0.8
    w.press = true
    run(w, rt, 6)
    T.truthy(rt.inside == Remote.id(h), "inside at the first key press")
    for _, n in ipairs(w.notes) do T.truthy(not string.find(n, "cannot be opened", 1, true), "no failure message") end
end)

T.test("a save keeps its own record of a home it owns: the text goes there and back unchanged", function()
    local list = {}
    local h = Remote.create(list, { x = -763.58, y = -1254.02, z = 93.65, heading = 1.2218 }, { w = 12, d = 8, name = "Loft 3", site = "sample_tower_z93" })
    local text = Remote.pack(h)
    T.truthy(#text <= 200 and not text:find("%c"), "a short line: " .. text)
    local back = Remote.unpack(h.n, text)
    T.truthy(back ~= nil, "read back")
    T.equal(Remote.pack(back), text)
    T.truthy(back.x == h.x and back.y == h.y and back.z == h.z and back.heading == h.heading, "same door")
    T.truthy(back.w == 12 and back.d == 8 and back.floor == h.floor and back.site == h.site and back.name == "Loft 3", "same room")
    -- damaged records are refused, never guessed
    for _, bad in ipairs({ "", "1|a|b", "2" .. text:sub(2), text .. "|x", text:gsub("|12|", "|900|"), text:gsub("^1|[^|]*", "1|nan") }) do
        T.truthy(Remote.unpack(h.n, bad) == nil, "refused: " .. tostring(bad))
    end
    T.truthy(Remote.unpack(h.n, nil) == nil, "no record")
end)

T.test("a home removed while another save was loaded comes back in the save that owns it, with its room where it was", function()
    local list = {}
    local a = Remote.create(list, { x = 0, y = 0, z = 10, heading = 0 }, { w = 8, d = 7, name = "Mine" })
    local b = Remote.create(list, { x = 300, y = 0, z = 10, heading = 1 }, { w = 6, d = 5, name = "Other" })
    local mine = { [a.n] = Remote.pack(a) }
    local floor = a.floor
    -- nothing to do while the list agrees with the save
    T.equal(#Remote.reconcile(list, mine), 0)
    -- another save removed it
    T.truthy(Remote.remove(list, a.n), "removed")
    local changes = Remote.reconcile(list, mine)
    T.truthy(#changes == 1 and changes[1].how == "restored" and changes[1].n == a.n, "restored")
    local back = Remote.find(list, a.n)
    T.truthy(back and back.floor == floor and back.name == "Mine" and back.w == 8, "the same home")
    T.truthy(Remote.find(list, b.n) ~= nil and #list == 2, "the other home is untouched")
    T.truthy(list[1].n < list[2].n and list.next > b.n, "the list stays in order, and no number is given twice")
    -- the number was given again to another home in the meantime: the save's own home wins in that save
    Remote.remove(list, a.n)
    list[#list + 1] = Remote.clean({ n = a.n, x = 900, y = 900, z = 5, heading = 0, w = 6, d = 5, name = "Stranger" })
    changes = Remote.reconcile(list, mine)
    T.truthy(#changes == 1 and changes[1].how == "replaced", "replaced")
    T.truthy(Remote.find(list, a.n).name == "Mine" and Remote.find(list, a.n).x == 0, "mine again")
    -- a record that cannot be read never removes or changes a home that is there
    changes = Remote.reconcile(list, { [b.n] = "garbage" })
    T.equal(#changes, 0)
    T.truthy(Remote.find(list, b.n).name == "Other", "left as it is")
    -- nor does it invent one
    changes = Remote.reconcile(list, { [77] = "garbage" })
    T.truthy(#changes == 1 and changes[1].how == "bad" and Remote.find(list, 77) == nil, "nothing invented")
end)

T.test("a room of one's own size: rounded to half a metre, refused outside what the shell can build", function()
    local room = Remote.custom(9.26, 5.74)
    T.equal(room.w, 9.5) T.equal(room.d, 5.5)
    T.equal(room.key, "custom")
    T.equal(Remote.price(room), Remote.price({ w = 9.5, d = 5.5 }))
    local r, why = Remote.custom(2, 8)
    T.equal(r, nil) T.equal(why, "too_small")
    r, why = Remote.custom(8, 40)
    T.equal(r, nil) T.equal(why, "too_large")
    r, why = Remote.custom("wide", 8)
    T.equal(r, nil) T.equal(why, "bad_size")
    r, why = Remote.custom(0 / 0, 8)
    T.equal(r, nil) T.equal(why, "bad_size")
    -- the limits themselves can be built, and a home is created with such a room like with a ready-made one
    T.truthy(Remote.custom(Remote.SIZE.min, Remote.SIZE.max))
    local list = Remote.read(nil)
    local h = Remote.create(list, { x = 10, y = 20, z = 30, heading = 0 }, { w = room.w, d = room.d })
    T.truthy(h)
    T.equal(h.w, 9.5) T.equal(h.d, 5.5)
    local def = Remote.definition(h)
    T.equal(def.remote.width, 9.5)
    T.equal(def.price, Remote.price(room))
end)

-- Found by an independent review on 26 Dec 2026 ------------------------------------------------------------------
T.test("the script stops while the room is made again around him, or on his arrival: at the door, never in the void", function()
    local h, rows = home()
    local w = world({ delay = 0.1 })
    local rt = runtime(w, rows)
    run(w, rt, 2)
    w.press = true
    run(w, rt, 2)
    T.truthy(rt.inside == "remote.1", "in")
    h.w = 8                                                 -- the room changes under him
    run(w, rt, 0.3)
    T.truthy(rt.job ~= nil and rt.job.resumed and w.held, "held while it is made again")
    rt:release()
    T.truthy(near(w.me.x, SPOT.x) and near(w.me.z, SPOT.z) and not w.held and w.curtain == 0, "at the door")
    -- on arrival, before the floor has answered
    local w2 = world()
    local rt2 = runtime(w2, rows)
    run(w2, rt2, 1)
    w2.props.ray = function() return nil end
    w2.press = true
    run(w2, rt2, 0.6)
    T.truthy(rt2.job and rt2.job.phase == "floor", "waiting for the floor")
    rt2:release()
    T.truthy(near(w2.me.z, SPOT.z) and not w2.held, "at the door too")
end)

T.test("pieces on their way when a room is taken away are taken away when they come, or used by the room made again", function()
    local h, rows = home()
    local w = world({ delay = 1 })
    local rt = runtime(w, rows)
    run(w, rt, 0.5)
    h.w = 9
    run(w, rt, 25)
    T.truthy(count(w) == #Shell.plan(Remote.shell_frame(h), 9, h.d), "resized while it was built: only the new room, " .. count(w))
    -- gone before anything came
    local h3, rows3 = home()
    local w3 = world({ delay = 1 })
    local rt3 = runtime(w3, rows3)
    run(w3, rt3, 0.3)
    w3.me.x = SPOT.x + 300
    run(w3, rt3, 4)
    T.truthy(count(w3) == 0, "nothing left: " .. count(w3))
    -- away and back at once: the open requests are used, nothing is made twice
    local w4 = world({ delay = 2 })
    local rt4 = runtime(w4, rows3)
    run(w4, rt4, 0.3)
    w4.me.x = SPOT.x + 300
    run(w4, rt4, 0.8)
    w4.me.x = SPOT.x
    run(w4, rt4, 20)
    T.truthy(count(w4) == 16, "one room: " .. count(w4))
    -- the script stops meanwhile: its next start takes them away
    local kept
    local late = { get = function() return kept end, set = function(l) kept = l end }
    local w5 = world({ delay = 1 })
    local rt5 = runtime(w5, rows3)
    rt5.o.late = late
    run(w5, rt5, 0.3)
    rt5:release()
    T.truthy(kept and #kept == Runtime.BATCH, "written down")
    w5.me.x = SPOT.x + 300
    local next_ = Runtime.new({ travel = w5.travel, props = w5.props, homes = function() return rows3 end, late = late })
    run(w5, next_, 3)
    T.truthy(count(w5) == 0 and #kept == 0, "taken away by the next one")
end)

T.test("the room changes while he is in a home he locked: he stays in; a tenant would put him out", function()
    local h, rows = home()
    local w = world()
    local rt = runtime(w, rows)
    run(w, rt, 1)
    w.press = true
    run(w, rt, 1.5)
    rows[1].may, rows[1].why = false, "locked"
    h.w = 8
    run(w, rt, 4)
    T.truthy(rt.inside == "remote.1" and near(w.me.z, Remote.floor(h) + 1) and not w.held, "still in, on his feet")
end)

T.test("a room that gets further is waited for; one that does not is given up", function()
    local h, rows = home({ w = 25, d = 25 })
    local w = world({ delay = 0.6 })                        -- 107 pieces, four at a time: 16 s
    local rt = runtime(w, rows)
    w.press = true
    run(w, rt, 30)
    T.truthy(rt.inside == "remote.1", "in, although it took more than BUILD_WAIT")
    local w2 = world({ delay = 999 })
    local rt2 = runtime(w2, rows)
    w2.press = true
    run(w2, rt2, 20)
    T.truthy(rt2.inside == nil and rt2.job == nil and #w2.moves == 0 and w2.curtain == 0, "given up")
end)

T.test("a room and a partition of the same model never take each other's pieces", function()
    local Claims = require("vcl_claims")
    local Furniture = require("vcl_furniture_runtime")
    local Architect = require("vcl_architect")
    local Finish = require("vcl_finishes")
    for _, at in ipairs({ 1.5, 2, 2.5, 3, 3.5, 4, 4.5, 5, 5.5 }) do
        local h, rows = home({ w = 8, d = 7, finish = Finish.DEFAULT })
        local w = world({ delay = 0.1 })
        -- as the game does: a new object stands on its lowest point
        local request = w.props.request
        local lamp = Finish.get("light", Finish.DEFAULT.light)
        w.props.request = function(m, x, y, z) return request(m, x, y, z + (m == lamp.lamp and lamp.lift or Finish.lift(m))) end
        w.props.solid, w.props.alpha = function() end, function() end
        w.props.player = function() return w.me.x, w.me.y, w.me.z end
        local claims = Claims.new()
        local rt = Runtime.new({ travel = w.travel, props = w.props, homes = function() return rows end, claims = claims })
        local wall = { x1 = -4, y1 = at, x2 = 4, y2 = at, z = 0, style = "h", openings = { { at = 2.5, width = 0.9 } } }
        local ax, items = Shell.axes(Remote.shell_frame(h)), {}
        for k, p in ipairs(Architect.expand(wall, { w = 8, d = 7 })) do
            local x, y, z = Shell.world(ax, p.x, p.y, p.z or 0)
            items[k] = { uid = k, model = p.model, x = x, y = y, z = z, h = 0 }
        end
        local list, version = items, 1
        local arch = Furniture.new({ world = w.props, claims = claims, lift = Finish.lift, ids = function() return { "remote.1" } end,
            zones = function() return { 1 } end, owned = function() return true end, distance = function() return 0 end,
            interiors = { list = function() return list end, version = function() return version end, count = function() return #list end } })
        local function both(sec)
            for k = 1, sec * 20 do
                if k % 5 == 0 then T.wait(1) end
                w.clock = w.clock + 0.05
                rt:tick(0.05) arch:tick(0.05)
            end
        end
        both(8)
        local s = rt.shells["remote.1"]
        T.truthy(s and s.done and rt:_whole("remote.1"), "the room is whole, partition at " .. at)
        T.truthy(arch:status("remote.1").live == #items, "the partition too, at " .. at)
        list, version = {}, 2                               -- the partition is cleared
        both(1)
        T.truthy(rt:_whole("remote.1"), "the outer walls are all there after it is gone, at " .. at)
        local extra = ""
        for id, ob in pairs(w.objects) do if not s.held[id] then extra = extra .. string.format(" %s %.2f %.2f %.2f", ob.model, ob.x, ob.y, ob.z) end end
        T.truthy(count(w) == #s.objs, "and nothing else is, at " .. at .. ":" .. extra)
    end
end)

T.test("a very large finished room keeps a plain ceiling and floor rather than weigh too much", function()
    local Finish = require("vcl_finishes")
    for _, q in ipairs({ { 11.5, 8.5 }, { 16, 14 }, { 20, 20 }, { 25, 25 } }) do
        for _, look in ipairs(Finish.LOOKS) do
            T.wait(1)
            local list, room = Shell.plan({ x = 0, y = 0, z = 0, heading = 0 }, q[1], q[2], { finish = look.finish })
            T.truthy(#list <= Shell.MOST, string.format("%g x %g %s: %d", q[1], q[2], look.id, #list))
            if q[1] < 12 then T.truthy(room.plain == nil, "a usual home has all it asked for") end
            local up = 0
            for _, p in ipairs(list) do if p.kind == "ceiling" then up = up + 1 end end
            T.truthy(up > 0, "it always has a ceiling")
        end
    end
end)

-- Found by a second independent review, the same morning ----------------------------------------------------------
local function beside(w, off)                               -- objects land `off` metres beside the spot asked for
    local q = w.props.request
    w.props.request = function(m, x, y, z) return q(m, x + off, y, z) end
end
T.test("a late piece hidden behind the one asked for again is taken away too", function()
    for _, off in ipairs({ 0, 0.01, 0.05 }) do
        -- the script is reloaded while pieces are on their way, the player at the door
        local kept
        local late = { get = function() return kept end, set = function(l) kept = l end }
        local _, rows = home()
        local w = world({ delay = 1 }) beside(w, off)
        local rt = runtime(w, rows) rt.o.late = late
        run(w, rt, 0.3)
        rt:release()
        local n = Runtime.new({ travel = w.travel, props = w.props, homes = function() return rows end, late = late })
        run(w, n, 20)
        T.truthy(n:_whole("remote.1") and count(w) == 16, "reloaded, off " .. off .. ": " .. count(w))
        w.me.x = SPOT.x + 300 run(w, n, 3)
        T.truthy(count(w) == 0, "nothing left: " .. count(w))
        -- pieces slower than PIECE_WAIT, then E again
        local w2 = world({ delay = 9 }) beside(w2, off)
        local rt2 = runtime(w2, rows)
        run(w2, rt2, 6.5)
        w2.delay = 0.1
        w2.press = true run(w2, rt2, 20)
        w2.press = true run(w2, rt2, 20)
        T.truthy(rt2.inside == "remote.1" and count(w2) == 16, "slow, off " .. off .. ": " .. count(w2))
    end
end)

T.test("one wall the game loses is asked for once more, alone: the room is not taken down for it", function()
    local _, rows = home()
    for _, comes in ipairs({ false, 7 }) do          -- the first one never comes, or comes after the second was asked for
        local w = world()
        local request, lost, asked = w.props.request, nil, 0
        w.props.request = function(model, x, y, z)
            asked = asked + 1
            if not lost and model ~= Shell.FLOOR.name then
                lost = { model, x, y, z, at = w.clock }
                return true
            end
            return request(model, x, y, z)
        end
        local rt = runtime(w, rows)
        run(w, rt, 6.8)
        if comes then request(lost[1], lost[2], lost[3], lost[4]) end
        run(w, rt, 20)
        T.truthy(logged(w, "VCL|REMOTE|AGAIN|"), "asked for again")
        T.truthy(not logged(w, "VCL|REMOTE|UNLOAD|") and not logged(w, "VCL|REMOTE|LACK|"), "the rest of the room stayed")
        T.truthy(rt:_whole("remote.1") and count(w) == 16, "whole, nothing twice: " .. count(w))
        T.truthy(asked == 17, "one request more: " .. asked)
    end
end)

T.test("a fault never leaves him held, in the dark or in the void, the first time or the next ones", function()
    local h, rows = home()
    local w = world()
    local rt = runtime(w, rows)
    local function host(sec)
        for k = 1, sec * 20 do
            if k % 20 == 0 then T.wait(1) end
            w.clock = w.clock + 0.05
            rt:step(0.05)
        end
    end
    local place, asked = w.props.place, 0
    local request = w.props.request
    w.props.request = function(...) asked = asked + 1 return request(...) end
    for n = 1, 4 do
        w.props.place = place
        host(65) w.press = true host(3)
        T.truthy(rt.inside == "remote.1", "in, visit " .. n)
        w.props.place = function() error("native") end
        h.w = 7 + n * 0.5
        host(1.5)
        T.truthy(not w.held and w.curtain == 0 and near(w.me.z, SPOT.z), "at the door, free, in the light: fault " .. n)
        local before = asked
        host(70)
        T.truthy(not w.held and w.curtain == 0 and near(w.me.z, SPOT.z), "still, a minute later")
        T.truthy(asked - before < 60, "and the game is not flooded with requests: " .. asked - before)
    end
    T.truthy(logged(w, "VCL|REMOTE|ERROR|tick|1|"), "said in the log")
end)

T.test("a handle the game gave to something else is neither deleted nor kept as ours", function()
    local _, rows = home()
    local w = world()
    local rt = runtime(w, rows)
    run(w, rt, 2)
    local ob = rt.shells["remote.1"].objs[5]
    w.objects[ob.e] = nil
    run(w, rt, 2)
    T.truthy(rt.claims.held[ob.e] == nil, "given up")
    w.objects[ob.e] = { model = "game_car", x = 1, y = 2, z = 3, at = 0 }
    w.me.x = SPOT.x + 300 run(w, rt, 2)
    T.truthy(w.objects[ob.e] ~= nil and count(w) == 1, "the game's object is still there, ours are gone")
end)

T.test("a partition cleared on its way is never taken for the wall of the room beside it", function()
    local Claims = require("vcl_claims")
    local Furniture = require("vcl_furniture_runtime")
    local h, rows = home()
    local w = world({ delay = 1 })
    w.props.solid, w.props.alpha = function() end, function() end
    w.props.player = function() return w.me.x, w.me.y, w.me.z end
    local claims = Claims.new()
    local rt = Runtime.new({ travel = w.travel, props = w.props, homes = function() return rows end, claims = claims })
    local wall
    for _, p in ipairs(Shell.plan(Remote.shell_frame(h), h.w, h.d, {})) do if p.kind == "wall" then wall = p break end end
    local list, version = { { uid = 1, model = wall.model, x = wall.x + 0.3, y = wall.y, z = wall.z, h = 0 } }, 1
    local arch = Furniture.new({ world = w.props, claims = claims, ids = function() return { "remote.1" } end,
        zones = function() return { 1 } end, owned = function() return true end, distance = function() return 0 end,
        interiors = { list = function() return list end, version = function() return version end, count = function() return #list end } })
    local function both(sec)
        for k = 1, sec * 20 do
            if k % 10 == 0 then T.wait(1) end
            w.clock = w.clock + 0.05
            rt:tick(0.05) arch:tick(0.05)
        end
    end
    both(0.35)
    T.truthy(arch.stats.asked == 1, "asked")
    list, version = {}, 2
    both(20)
    T.truthy(rt:_whole("remote.1") and count(w) == 16, "one room, nothing else: " .. count(w))
    T.truthy(next(claims.spots) == nil, "and nobody waits for anything any more")
end)

T.test("someone else lets go of the player during a passage (the app being closed): held again at once", function()
    -- a refit in the home: the old room is gone, nothing but the hold keeps him up
    local h, rows = home()
    local w = world({ delay = 0.6 })
    local rt = runtime(w, rows)
    run(w, rt, 5) w.press = true run(w, rt, 3)
    T.equal(rt.inside, "remote.1")
    h.w = 8
    local seen = 0
    for i = 1, 200 do
        w.held = false
        run(w, rt, 0.05)
        if rt.job and rt.job.phase == "room" then
            seen = seen + 1
            T.equal(w.held, true)
        end
        if i % 10 == 0 then T.wait(1) end
    end
    T.truthy(seen > 5)
    T.equal(rt.job, nil)
    T.equal(rt.inside, "remote.1")
    -- on the way out, while the street is awaited
    w.settled = false
    w.held = false
    rt:leave()
    seen = 0
    for i = 1, 60 do
        run(w, rt, 0.05)
        if rt.job and rt.job.phase == "street" then
            seen = seen + 1
            T.equal(w.held, true)
            w.held = false
        end
        if i % 10 == 0 then T.wait(1) end
    end
    T.truthy(seen > 5)
    w.settled = true
    run(w, rt, 3)
    T.equal(rt.job, nil)
    T.equal(w.held, false)                          -- and free at the end
end)

T.test("one plain paint for another is a new room, unless the walls are being painted by hand", function()
    local h, rows = home({ w = 5, d = 5, name = "x", finish = { walls = "white", floor = "oak", ceiling = "white", light = "warm" } })
    local w = world({ delay = 0.1 })
    -- As the game does: a new object stands on its lowest point.
    local request = w.props.request
    w.props.request = function(model, x, y, z) return request(model, x, y, z + require("vcl_finishes").lift(model)) end
    local rt = runtime(w, rows)
    run(w, rt, 6)
    local room = rt.shells["remote.1"]
    T.truthy(room.done)
    h.finish.walls = "sage"
    run(w, rt, 8)
    local other = rt.shells["remote.1"]
    T.truthy(other ~= room and other.done, "chosen in a menu: the room is made again, as before")
    local job = { to = "blue", done = "f0r0b0l0" }
    rt.paint = function(id) return id == "remote.1" and job or nil end
    run(w, rt, 1)
    job.done = "f0r1b0l0"
    run(w, rt, 3)
    T.truthy(rt.shells["remote.1"] == other and logged(w, "VCL|REMOTE|REPAINT|remote.1|2|blue"), "one wall")
    h.finish.walls, job = "blue", nil
    run(w, rt, 8)
    T.truthy(rt.shells["remote.1"] == other, "the others follow, in the same room")
    for _, s in ipairs(other.room.stretches) do T.truthy(s.paint == "blue", s.wall) end
    T.truthy(count(w) == #other.list, "and nothing is left behind")
    h.finish.floor = "travertine"
    run(w, rt, 8)
    T.truthy(rt.shells["remote.1"] ~= other, "another floor is another room")
    -- What tells of the paint fails: the homes go on without it.
    rt.paint = function() error("x") end
    run(w, rt, 1)
    T.truthy(rt.shells["remote.1"].done)
end)

T.test("the stretches of a home are known whether its room stands or not", function()
    local h, rows = home({ w = 6, d = 5, name = "x", finish = { walls = "white", floor = "oak" } })
    local w = world()
    local rt = runtime(w, rows)
    local before = rt:stretches("remote.1", h)
    T.truthy(#before == 4 and rt:stretches("remote.1", h) == before, "worked out once")
    run(w, rt, 4)
    local now = rt:stretches("remote.1", h)
    T.truthy(now ~= before and #now == 4 and near(now[2].x, before[2].x) and near(now[2].h, before[2].h))
    h.w = 7
    T.truthy(not near(rt:stretches("remote.1", h)[2].x, before[2].x), "another size, other walls")
end)

-- The way out ---------------------------------------------------------------------------------------------------
-- Inside a home of 8 x 7 m, at (across, deep) of its room, looking `turn` radians away from the front door.
local function inside(more)
    local h, rows = home({ w = 8, d = 7, name = "Bay loft" })
    local w = world()
    local rt = runtime(w, rows)
    for k, v in pairs(more or {}) do rt.o[k] = v end
    run(w, rt, 2)
    w.press = true
    run(w, rt, 1.5)
    T.truthy(rt.inside == "remote.1", "inside")
    local frame = Remote.shell_frame(h)
    local function at(a, t, turn, seconds)
        local x, y, z = Shell.world(Shell.axes(frame), a, t, 1)
        w.me = { x = x, y = y, z = z, h = frame.heading + math.pi + (turn or 0) }
        run(w, rt, seconds or 0.1)
        return w.hint == "E   Leave Bay loft"
    end
    return at, w, rt, frame
end

T.test("the way out is offered at the leaf of the front door, looked at, and nowhere else", function()
    local at, _, rt, frame = inside()
    T.truthy(at(0, 0.4) and at(0, 0.95) and at(0.5, 0.6) and at(-0.9, 0.7), "about a metre from the leaf")
    T.truthy(at(0, 0.6, 1) and at(0, 0.6, -1), "roughly facing it")
    T.truthy(not at(0, 0.6, 1.6) and not at(0, 0.6, math.pi), "not aside of it, not with his back to it")
    T.truthy(not at(0, 1.2) and not at(0, 1.6, 0, 6) and not at(0, 2.7, 0, 6), "not from the room, however long he stands there")
    T.truthy(not at(2, 0.4), "not along the wall")
    at(0.3, 0.8)
    local _, t, up = Shell.room(Shell.axes(frame), rt.at[1], rt.at[2], rt.at[3])
    T.truthy(math.abs(t) < 0.01 and math.abs(up - 1.05) < 0.01, "the line is drawn on the door")
end)

T.test("the way out is never offered through a partition ; its doorway lets it through", function()
    local walls = { { x1 = -0.7, y1 = 0, x2 = -0.7, y2 = 3, z = -1, style = "h", openings = {} } }
    local at = inside({ walls = function() return walls, 1 end })
    T.truthy(at(-0.3, 0.5), "this side")
    T.truthy(not at(-1, 0.5, 0.8) and not at(-1, 0.5, 0.8, 6), "not the other one")
    walls[1].openings = { { at = 0, width = 1.2 } }
    T.truthy(at(-1, 0.5, 0.8), "through the doorway")
end)

T.test("furniture in front of the door never keeps him in: offered from where he can stand, once he stands there", function()
    local at, w, rt, frame = inside()
    -- A chest 1.1 m deep right in front of the door: a ray towards the leaf meets it.
    local ray, asked = w.props.ray, 0
    w.props.ray = function(ax, ay, az, bx, by, bz)
        if az ~= bz then return ray(ax, ay, az, bx, by, bz) end
        asked = asked + 1
        local ax0 = Shell.axes(frame)
        local _, t0, up = Shell.room(ax0, ax, ay, az)
        local _, t1 = Shell.room(ax0, bx, by, bz)
        if t0 > 1.1 and t1 < 1.1 and up < 0.5 then return bx, by, bz end
        return nil
    end
    T.truthy(not at(0.2, 1.5, 0, 0.3), "not at once")
    T.truthy(at(0.2, 1.5, 0, 1), "a moment later, yes")
    T.truthy(asked <= 9, "looked for once: " .. asked)
    w.press = true
    run(w, rt, 1.5)
    T.truthy(rt.inside == nil, "and he is out")
    -- A game that does not answer is taken for a door out of reach.
    local at2, w2 = inside()
    local ray2 = w2.props.ray
    w2.props.ray = function(ax, ay, az, bx, by, bz) if az == bz then error("no ray") end return ray2(ax, ay, az, bx, by, bz) end
    T.truthy(at2(0, 1.5, 0, 1), "no answer: offered")
end)

T.test("the key goes to what is nearer: an inner door, a bed, a lamp ; but never for good at the front door", function()
    local cost = nil
    local at, w, rt = inside({ other = function() if cost == "error" then error("no list") end return cost end })
    T.truthy(at(0, 0.8), "nothing else")
    cost = 0.4
    T.truthy(not at(0, 0.8, 0, 1), "a lamp nearer")
    w.press = true
    run(w, rt, 0.2)
    T.truthy(rt.inside == "remote.1" and rt.job == nil, "its key is not taken")
    cost = 1.3
    T.truthy(at(0, 0.8), "a door farther")
    cost = 0.4
    T.truthy(at(0, 0.8, 0, 5), "he stays at the front door: it is his way out")
    cost = 0
    T.truthy(not at(0, 0.8, 0, 5), "unless something has the key for now (he sits)")
    cost = "error"
    T.truthy(at(0, 0.8), "a fault there changes nothing")
end)
