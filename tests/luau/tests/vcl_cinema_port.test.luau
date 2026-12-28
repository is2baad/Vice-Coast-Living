-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The game side of the promotional shots: the forms of the calls, and the functions of the mod they may run.
local T = require("vise_test")
local Port = require("vcl_cinema_port")
local Cinema = require("vcl_cinema")
local Ports = require("vcl_ports")
local Remote = require("vcl_remote")

local now = 0               -- the clock of the port is the one on the wall: the bench runs faster than it
local running = nil         -- stepped by the real ticks: native calls are only allowed there
vise.on_tick(function(dt) now = now + dt if running then running:step(dt) end end)

local function game()
    T.reset()
    T.fake("PLAYER::PLAYER_PED_ID", "h", 1)
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", true)
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", 10, 20, 31)
    T.fake("ENTITY::GET_ENTITY_HEADING", "f32", 0.25)
    T.fake("ENTITY::IS_ENTITY_VISIBLE", "b", true)
    T.fake("CLOCK::GET_CLOCK_HOURS", "i32", 9)
    T.fake("CLOCK::GET_CLOCK_MINUTES", "i32", 41)
    T.fake("CLOCK::GET_CLOCK_SECONDS", "i32", 7)
    T.fake("CAMERA::GET_FINAL_RENDERED_CAM_COORD", "v3", 1, 2, 3)
    T.fake("CAMERA::GET_FINAL_RENDERED_CAM_ROT", "v3", 0, 0, 0)
    T.fake("CAMERA::GET_FINAL_RENDERED_CAM_FOV", "f32", 50)
    T.fake("CAMERA::CREATE_CAMERA_WITH_PARAMS", "i32", 77)
end

T.test("a whole shot through the real port: each call with its form, and its way back", function()
    game()
    local kept, told = {}, {}
    local P = Port.new(Ports.props(), Ports.travel(), { get = function(k) return kept[k] end, set = function(k, v) kept[k] = v end, emit = function(n, p) told[#told + 1] = { n, p } end })
    T.truthy(type(P.now()) == "number")
    P.now = function() return now end
    local lines = {}
    local c = Cinema.new({ port = P, hooks = {}, log = function(s) lines[#lines + 1] = s end })
    running = c
    c:hear({ cmd = "shot", shot = { id = "W", frame = "world", seconds = 0.5, before = 0.1, after = 0.1, slow = 0.5, mark = false, clock = { 18, 30 }, weather = "extrasunny",
        actor = { hidden = true, at = { 5, 6, 7 }, heading = 90 }, keys = { { at = 0, eye = { 0, 0, 10 }, look = { 0, 5, 10 }, fov = 45 } } } })
    T.wait(1300)
    T.equal(#T.calls("MISC::SET_TIME_SCALE", "f32"), 1, table.concat(lines, "\n"))
    T.equal(T.calls("MISC::SET_TIME_SCALE", "f32")[1][1], 0.5)
    T.truthy(kept[Port.MARK])
    T.wait(3000)
    running = nil
    local s = T.calls("MISC::SET_TIME_SCALE", "f32")
    T.equal(s[#s][1], 1)
    local h = T.calls("CLOCK::SET_CLOCK_TIME", "i32,i32,i32,b")
    T.equal(h[1], { 18, 30, 0, false }) T.equal(h[#h], { 9, 41, 7, false })
    T.equal(T.calls("MISC::SET_WEATHER_TYPE", "u32,b,b,b,f32,b,b")[1], { vise.joaat("extrasunny"), true, true, false, 0, false, false })
    T.assert_called("MISC::CLEAR_WEATHER_TYPE_PERSIST", 1) T.assert_called("MISC::CLEAR_OVERRIDE_WEATHER", 1)
    local v = T.calls("ENTITY::SET_ENTITY_VISIBLE", "h,b")
    T.equal(v[1][2], false) T.equal(v[#v][2], true)
    local m = T.calls("MAP::_SET_SHOW_MINIMAP_OVERRIDE", "b")
    T.equal(m[1][1], false) T.equal(m[#m][1], true)
    local p = T.calls("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32")
    T.near(p[1][2].x, 5) T.near(p[#p][2].x, 10) T.near(p[#p][2].z, 31)
    T.assert_called("CAMERA::DESTROY_CAM", 1)
    T.assert_called("PLAYER::_SET_IDENTITY_DISCOVERY_BLOCKED", 0)
    T.equal(kept[Port.MARK], nil)
    T.equal(told[#told][1], "vcl.cinema.state") T.equal(told[#told][2].filming, false)
    local text = table.concat(lines, "\n")
    T.truthy(text:find("SHOT|W|start|", 1, true) and text:find("SHOT|W|end|", 1, true) and not text:find("ERROR", 1, true), text)
    T.reset()
end)

T.test("the walk: the numbers where the game reads them", function()
    local P = Port.new(Ports.props(), Ports.travel(), {})
    local c = P.pack(1, 2, 3, 1, nil, 4)
    T.equal(#c, 10)
    T.equal(c[1], "0x400000003F800000") T.equal(c[2], "0x0000000040400000")
    T.equal(c[3], "0x00000FA03F800000")             -- 4000 ms over the speed
    T.equal(c[4], "0x0000000000000001") T.equal(c[5], "0x00000000471C4000") T.equal(c[10], "0x0000000000000000")
    T.equal(P.pack(0, 0, 0, 1, 0, 0)[3], "0x000003E83F800000")      -- never a time of 0
end)

-- A small mod around the hooks.
local function mod(trial)
    local m = { log = {}, t = 0 }
    local list = {}
    Remote.create(list, { x = 0, y = 0, z = 20, heading = 0 }, { w = 10, d = 8 })
    Remote.create(list, { x = 300, y = 0, z = 20, heading = 0 }, { w = 6, d = 5 })
    list[1].name = "VCL Signature II, Peacock Ba"
    local rows = { { id = "remote.1", home = list[1], name = list[1].name, may = true }, { id = "remote.2", home = list[2], name = "Studio", may = true } }
    m.rows, m.at, m.list = rows, { 0, 0, 20, 0 }, list
    m.remote = { shells = {}, _sig = function(_, id) return m.sig or "a" end, _well = function() return true end,
        _start = function(self, kind, row) m.log[#m.log + 1] = kind .. " " .. row.id self.job = { row = row } end,
        leave = function(self) m.log[#m.log + 1] = "leave" self.inside = nil return true end }
    function m.arrive(id) m.remote.job, m.remote.inside, m.remote.shells[id] = nil, id, { done = true, sig = "a" } end
    m.living = { o = { pieces = function() return { { id = "remote.1", model = "sofa", x = 1, y = 3, z = 19, h = 0 }, { id = "remote.1", model = "bed", x = -3, y = 3, z = 19, h = 0 } } end },
        port = { well = function() return true end }, active = function(self) return self.job ~= nil end,
        _points = function(_, model) return { { kind = model == "bed" and "lie" or "sit", x = 0, y = 0, h = 0 } } end,
        start = function(self, p) self.job = p.model return true end, release = function(self) self.job = nil end }
    m.doors = { homes = { ["remote.1"] = { doors = { { cx = 0, cy = 4, x = 0, y = 4 }, { cx = 3, cy = 4, x = 3, y = 4 } } } }, use = function(_, id, r) m.log[#m.log + 1] = "door " .. r.cx return true end }
    m.tools = { door = function(self, id) m.log[#m.log + 1] = "to " .. id self.trip = {} return true end }
    m.big = { open = false, is_open = function(self) return self.open end, go = function(_, tab, path) m.page = tab .. "/" .. table.concat(path, "/") return true end, close = function(self) self.open = false end }
    m.finish = { walls = "white", floor = "oak" }
    m.big_port = { tapped = function() return false end }
    m.H = Port.hooks({ trial = trial ~= false, core = { gen = 1, ready = true }, rows = function() return rows end, travel = { where = function() return m.at[1], m.at[2], m.at[3], m.at[4] end },
        remote = function() return m.remote end, living = function() return m.living end, furnish = function() return { inner_doors = m.doors, busy = function() return false end } end,
        tools = function() return m.tools end, big = m.big, big_port = m.big_port, screen = { is_open = function() return false end }, open_big = function() m.big.open = true end,
        looks = { get = function() return m.finish end, set = function(_, f) m.finish = f return true end } })
    function m.go(o, home) local x = { order = o, home = home, point = o.point } local ok, why = m.H.start(x) return x, ok, why end
    return m
end

T.test("outside the trial mode no order is ever run", function()
    local m = mod(false)
    for name in pairs(Cinema.ORDERS) do
        local _, ok, why = m.go({ order = name }, "remote.1")
        T.equal(ok, false, name) T.equal(why, "trial mode only", name)
    end
    T.equal(#m.log, 0) T.equal(m.living.job, nil) T.equal(m.big.open, false) T.equal(m.finish.walls, "white")
end)

T.test("a home by its id, by the long name of its plan, or the one he is in; its room ready or not", function()
    local m = mod()
    T.equal(m.H.home("VCL Signature II, Peacock Bay").id, "remote.1")
    T.equal(m.H.home("studio").id, "remote.2")
    T.equal(m.H.home("Villa"), nil) T.equal(m.H.home(nil), nil)
    T.equal(m.H.stands("remote.1"), false)
    m.arrive("remote.1")
    T.equal(m.H.home(nil).id, "remote.1") T.equal(m.H.home(nil).w, 10) T.equal(m.H.home(nil).frame.z, Remote.shell_frame(m.list[1]).z)
    T.equal(m.H.stands("remote.1"), true)
    m.sig = "b" T.equal(m.H.stands("remote.1"), false)
end)

T.test("in by the door, or first to the door; out again", function()
    local m = mod()
    local x, ok = m.go({ order = "enter" }, "remote.1")
    T.equal(ok, true) T.equal(m.H.done(x), false) T.equal(m.log, { "in remote.1" })
    T.equal(m.H.done(x), false)
    m.arrive("remote.1") T.equal(m.H.done(x), true)
    local _, no, why = m.go({ order = "to_door" }, "remote.2")
    T.equal(no, false) T.truthy(why:find("leave it first", 1, true))
    x, ok = m.go({ order = "enter" }, "remote.2")       -- from one home to another: out by the door first
    T.equal(ok, true) T.equal(m.log[#m.log], "leave") T.equal(m.H.done(x), false) T.equal(m.log[#m.log], "to remote.2")
    m.tools.trip, m.at = nil, { 0, 0, 20, 0 }
    m.arrive("remote.1")
    x, ok = m.go({ order = "leave" }) T.equal(ok, true) T.equal(m.H.done(x), true)
    x, ok = m.go({ order = "to_door" }, "remote.1") T.equal(ok, true) T.equal(m.H.done(x), true)
    x, ok = m.go({ order = "enter" }, "remote.2")
    T.equal(ok, true) T.equal(m.log[#m.log], "to remote.2") T.equal(m.H.done(x), false)
    m.at, m.tools.trip = { 300, 0, 20, 0 }, nil
    T.equal(m.H.done(x), false) T.equal(m.log[#m.log], "in remote.2")
    m.remote.job = nil
    T.equal(m.H.done(x), nil, "thrown out on the way: said, not asked again for ever")
end)

T.test("an inner door, a seat, a bed, by their place; the app and its keys; the walls and back", function()
    local m = mod()
    m.arrive("remote.1")
    m.at = { 0, 2, 20, 0 }
    local _, ok = m.go({ order = "door", point = { 3, 4, 0 } }) T.equal(ok, true) T.equal(m.log[#m.log], "door 3")
    _, ok = m.go({ order = "door" }) T.equal(ok, true) T.equal(m.log[#m.log], "door 0")
    _, ok = m.go({ order = "door", point = { 9, 9, 0 } }) T.equal(ok, false)
    _, ok = m.go({ order = "sit" }) T.equal(ok, true) T.equal(m.living.job, "sofa")
    _, ok = m.go({ order = "lie" }) T.equal(ok, false)
    m.go({ order = "stand" }) T.equal(m.living.job, nil)
    _, ok = m.go({ order = "lie", point = { -3, 3, 0 } }) T.equal(ok, false, "3 m away is too far")
    m.at = { -2, 2, 20, 0 }
    _, ok = m.go({ order = "lie", point = { -3, 3, 0 } }) T.equal(ok, true) T.equal(m.living.job, "bed")
    m.go({ order = "stand" })
    _, ok = m.go({ order = "app", tab = "estate", path = { "tenants", "tenant:{home}" } }, "remote.2")
    T.equal(ok, true) T.equal(m.page, "estate/tenants/tenant:remote.2")
    local x = m.go({ order = "app_key", key = "select" })
    T.equal(m.H.done(x), false) T.equal(m.big_port.tapped("up"), false) T.equal(m.big_port.tapped("select"), true)
    T.equal(m.big_port.tapped("select"), false) T.equal(m.H.done(x), true)
    _, ok = m.go({ order = "app_key", key = "click" }) T.equal(ok, false)
    T.equal(m.H.app_open(), true) m.H.app_close() T.equal(m.H.app_open(), false)
    x = m.go({ order = "app_close" }) T.equal(m.H.done(x), true)
    _, ok = m.go({ order = "finish_back" }) T.equal(ok, false)
    m.go({ order = "finish", finish = { walls = "sage" } }) m.go({ order = "finish", finish = { walls = "black" } })
    T.equal(m.finish, { walls = "black", floor = "oak" })
    _, ok = m.go({ order = "finish_back" }) T.equal(ok, true) T.equal(m.finish, { walls = "white", floor = "oak" })
end)
