-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- A home with windows stands in the open air above its door; the player is never left up there without a floor.
local T = require("vise_test")
local Remote = require("vcl_remote")
local Runtime = require("vcl_remote_runtime")
local Shell = require("vcl_shell")
local Finish = require("vcl_finishes")
local Lighting = require("vcl_lighting")
local Skyline = require("vcl_skyline")
local Definition = require("vcl_definition")
local Link = require("vcl_studio_link")
local Project = require("vcl_project")
local Menu = require("vcl_menu")

local SPOT = { x = -722.48, y = -1182.10, z = 11, heading = 1.2 }
local WITH = Finish.clean({ walls = "white", floor = "oak", ceiling = "white", light = "warm", windows = "b0.00wc" })
local function near(a, b, e) return math.abs(a - b) <= (e or 0.01) end

T.test("windows put a home above everything around it; without them it goes back under the ground", function()
    local list = {}
    local h = Remote.create(list, SPOT, { w = 9, d = 7, finish = Finish.DEFAULT })
    local under = Remote.floor(h)
    T.truthy(under < -50, "under the map")
    Remote.refinish(list, h.n, WITH)
    local up = Remote.floor(h)
    T.truthy(up >= Skyline.top(SPOT.x, SPOT.y, 45) + 9, "over the roofs: " .. up)
    T.equal(Remote.floor(h), up)
    local ok, errors = Definition.check(Remote.definition(h))
    T.truthy(ok, table.concat(errors or {}, "; "))
    T.truthy(near(Remote.definition(h).frame.z, up + 1), "its frame follows")
    -- kept by the save, both ways
    local kept = Remote.unpack(h.n, Remote.pack(h))
    T.equal(kept.finish.windows, "b0.00wc")
    T.equal(Remote.floor(kept), up)
    T.equal(Remote.floor(Remote.read(Remote.write(list))[1]), up)
    Remote.refinish(list, h.n, Finish.DEFAULT)
    T.equal(Remote.floor(h), under)
    -- a window its room has no place for is no window
    Remote.refinish(list, h.n, Finish.clean({ walls = "white", windows = "b9.00wc" }))
    T.equal(Remote.floor(h), under)
    -- two doors side by side: never at the same height
    Remote.refinish(list, h.n, WITH)
    local other = Remote.create(list, { x = SPOT.x + 3, y = SPOT.y, z = 11, heading = 0 }, { w = 9, d = 7, finish = WITH })
    T.truthy(math.abs(Remote.floor(other) - Remote.floor(h)) >= 5, "apart")
end)

local function world(h, rows)
    local w = { objects = {}, n = 0, me = { x = SPOT.x, y = SPOT.y, z = SPOT.z, h = 0 }, held = false, curtain = 0, logs = {}, hidden = {} }
    local lamp = {}
    for _, l in ipairs(Finish.LIGHTS) do lamp[l.lamp] = l.lift end
    local function lift(m) return lamp[m] or Finish.lift(m) end
    w.rt = Runtime.new({
        homes = function() return rows end, pressed = function() local p = w.press w.press = false return p end,
        curtain = function(a) w.curtain = a end, log = function(s) w.logs[#w.logs + 1] = s end,
        travel = { where = function() return w.me.x, w.me.y, w.me.z, w.me.h end, move = function(x, y, z, hd) w.me = { x = x, y = y, z = z, h = hd } end,
            hold = function(on) w.held = on end, collide = function() end, settled = function() return true end },
        props = { valid = function() return true end, freeze = function() end, light = function() end, glow = function() end,
            request = function(m, x, y, z) w.n = w.n + 1 w.objects[w.n] = { m = m, x = x, y = y, z = z + lift(m) } return true end,
            find = function(m, x, y, z, r)
                local best, d = nil, r * r
                for id, o in pairs(w.objects) do
                    local e = (o.x - x) ^ 2 + (o.y - y) ^ 2 + (o.z - z) ^ 2
                    if o.m == m and e <= d then best, d = id, e end
                end
                return best
            end,
            place = function(e, x, y, z) local o = w.objects[e] o.x, o.y, o.z = x, y, z end, show = function(e, on) w.hidden[e] = not on end,
            exists = function(e) return w.objects[e] ~= nil end, delete = function(e) w.objects[e] = nil end,
            ray = function(x, y, z) return x, y, Remote.floor(h) end } })
    function w.run(sec) for k = 1, sec * 20 do if k % 3 == 0 then T.wait(1) end w.rt:tick(0.05) end end
    function w.count() local n = 0 for _ in pairs(w.objects) do n = n + 1 end return n end
    return w
end

T.test("in, a look at the sea, the windows changed under his feet, a fall, and out", function()
    local list = {}
    local h = Remote.create(list, SPOT, { w = 6, d = 5, finish = WITH })
    local rows = { { id = Remote.id(h), home = h, name = "x", may = true, verb = "Enter" } }
    local w = world(h, rows)
    w.run(4) w.press = true w.run(3)
    local up = Remote.floor(h)
    T.equal(w.rt.inside, rows[1].id) T.equal(w.held, false)
    T.truthy(near(w.me.z, up + Shell.STAND), "on his feet up there")
    local hid = 0
    for e, on in pairs(w.hidden) do if on and w.objects[e] then hid = hid + 1 end end
    T.truthy(hid >= 1, "the slabs behind the window are not drawn")
    -- windows taken away: the room goes under the ground, with him, held in the dark meanwhile
    Remote.refinish(list, h.n, Finish.DEFAULT)
    w.run(0.3)
    T.truthy(w.held and w.curtain == 1, "held in the dark")
    w.run(5)
    T.truthy(w.rt.inside == rows[1].id and not w.held and near(w.me.z, Remote.floor(h) + 1) and w.me.z < 0, "in the new room")
    Remote.refinish(list, h.n, WITH)
    w.run(6)
    T.truthy(w.rt.inside == rows[1].id and not w.held and near(w.me.z, up + 1), "and up again")
    -- he falls, even well away from the room: back to the door
    w.me.x, w.me.z = w.me.x + 25, up - 9
    w.run(2)
    T.truthy(w.rt.inside == nil and near(w.me.z, SPOT.z) and near(w.me.x, SPOT.x) and not w.held, "at the door")
    -- a save loaded from inside: he stands in a street, nothing moves him
    w.press = true w.run(4)
    T.equal(w.rt.inside, rows[1].id)
    w.me = { x = SPOT.x + 20, y = SPOT.y, z = 4, h = 0 }
    w.run(1)
    T.truthy(w.rt.inside == nil and w.me.z == 4, "left where he is")
    -- the script stops while he is up there: at the door, and nothing stays in the sky
    w.me = { x = SPOT.x, y = SPOT.y, z = SPOT.z, h = 0 }
    w.run(1) w.press = true w.run(4)
    T.equal(w.rt.inside, rows[1].id)
    w.rt:release()
    T.truthy(near(w.me.z, SPOT.z) and not w.held and w.count() == 0, "nobody and nothing up there: " .. w.count())
end)

T.test("the lamps of a home with windows are stronger by day; without windows, or when the hour is unknown, never", function()
    for _, case in ipairs({ { WITH, true }, { Finish.DEFAULT, false } }) do
        local list, hour, lit = {}, 23, {}
        local h = Remote.create(list, SPOT, { w = 6, d = 5, finish = case[1] })
        local w = world(h, { { id = Remote.id(h), home = h, name = "x", may = true, verb = "Enter" } })
        w.rt.o.hour = function() if hour == "broken" then error("no clock") end return hour end
        w.rt.o.props.glow = function(e, i) lit[e] = i end
        w.run(4) w.press = true w.run(3)
        T.truthy(w.rt.inside ~= nil, "inside")
        local night, n = {}, 0
        for e, i in pairs(lit) do night[e] = i n = n + 1 end
        T.truthy(n > 0, "lamps")
        local function all(factor, say) for e, i in pairs(night) do T.truthy(near(lit[e], i * (factor and Lighting.stronger(w.objects[e].m, 1, 30, Lighting.share(case[1])) or 1), 0.1), say .. ": " .. lit[e] .. " for " .. i) end end
        hour = 13 w.run(2) all(case[2], "noon")
        hour = 23 w.run(2) all(false, "night again")
        hour = 13 w.run(2)
        hour = "broken" w.run(2) all(false, "no clock")
        w.rt:release()
    end
end)

T.test("an import without windows takes them away, one with windows gives them", function()
    local frame, given = { x = 0, y = 0, z = 0, heading = 0 }, nil
    local function import(finish)
        local p = Project.build({ id = "remote.1", frame = frame, items = {}, finish = finish })
        return Link.import({ exchange = { read = function() return { inbox = { ["remote.1"] = p } } end, write = function() return true end }, id = "remote.1",
            frame = frame, interiors = { list = function() return {} end, set_items = function(_, _, l) return #l, 0 end },
            refinish = function(f) given = f return true end })
    end
    import(WITH) T.equal(given.windows, "b0.00wc")
    import(Finish.DEFAULT) T.equal(given.windows, "")
    T.equal(Finish.clean(given).windows, nil)
end)

T.test("the menu offers only windows that fit, and says which are there", function()
    local set
    local looks = { get = function() return WITH end, set = function(_, f) set = f return true end, size = function() return 9, 7 end }
    local UI = { action = function(l, f) return { label = l, run = f } end, submenu = function(l, m) return { label = l, menu = m } end, menu = function(t, r) return { title = t, rows = r } end }
    local page = Menu.looks_page(UI, { id = "remote.1", name = "x" }, looks, function() end)
    local last = page.rows[#page.rows]
    T.equal(last.label, "Windows: One window")
    T.truthy(#last.menu.rows >= 6)
    last.menu.rows[1].run()
    T.equal(set.windows, "") T.equal(set.floor, "oak")
    looks.size = function() return 3, 3 end
    T.truthy(#Menu.looks_page(UI, { id = "remote.1", name = "x" }, looks, function() end).rows[page.rows and #page.rows].menu.rows >= 2)
end)
