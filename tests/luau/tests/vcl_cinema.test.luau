-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The promotional shots, with a made-up game. What must always hold: the same shot is the same film, and whatever ends it,
-- the camera, the character, the hour, the weather, the speed of the time and the map are given back.
local T = require("vise_test")
local C = require("vcl_cinema")

local function world(opts)
    opts = opts or {}
    local w = { t = 100, lines = {}, told = {}, said = {}, cam = nil, slow = 1, hour = { 9, 15, 30 }, weather = nil, map = true, hud = true, shown = true,
        at = { 5, 6, 7, 0.5 }, signs = {}, keys = {}, taps = {}, broken = {}, poses = {}, done = {}, trial = true, inside = "remote.2", stands = true, noted = opts.noted,
        look = { 0, 0 }, gen = 1, points = {} }
    local P = {}
    w.port = P
    local function hit(n) if w.broken[n] then error("the game refused " .. n) end end
    function P.now() return w.t end
    function P.wall() return "12:00:00" end
    function P.key(n) return w.keys[n] == true end
    function P.tap(n) local v = w.taps[n] w.taps[n] = nil return v == true end
    function P.signs() return w.signs end
    function P.camera() return 1, 2, 3, 0, 0, 50 end
    function P.lock(f) hit("lock") if w.no_view then return false end w.cam = { fov = f } return true end
    function P.pose(x, y, z, p, _, yaw) hit("pose") w.cam.x, w.cam.y, w.cam.z, w.cam.pitch, w.cam.yaw = x, y, z, p, yaw w.poses[#w.poses + 1] = { t = w.t, x = x, y = y } end
    function P.field(f) w.cam.fov = f end
    function P.near(v) w.cam.near = v end
    function P.look() return w.look[1], w.look[2] end
    function P.recenter() w.look[1] = 0 end
    function P.hold() end
    function P.unlock() hit("unlock") w.cam = nil end
    function P.where() return w.at[1], w.at[2], w.at[3], w.at[4] end
    function P.show(on) hit("show") w.shown = on return true end
    function P.move(x, y, z, h) hit("move") w.at = { x, y, z, h } return true end
    function P.walk(x, y, z) w.walk = { x, y, z } return true end
    function P.halt() w.walk = nil return true end
    function P.slow(k) hit("slow") w.slow = k return true end
    function P.hour() return w.hour[1], w.hour[2], w.hour[3] end
    function P.clock(h, m, s) hit("clock") w.hour = { h, m, s } return true end
    function P.weather(n) hit("weather") w.weather = n return true end
    function P.map(on) hit("map") w.map = on return true end
    function P.hud(on) w.hud = on w.hud_asked = true return true end
    function P.tell(p) w.told[#w.told + 1] = p end
    function P.note(v) w.noted = v end
    function P.noted() return w.noted end
    function P.recover() w.recovered = true return true end
    function P.save(p) w.points[#w.points + 1] = p return #w.points end
    local H = {}
    function H.trial() return w.trial end
    function H.gen() return w.gen end
    function H.inside() return w.inside end
    function H.passage() return w.passage == true end
    function H.seated() return w.seat == true end
    function H.stand() w.seat = false end
    function H.app_open() return w.app == true end
    function H.app_close() w.app = false end
    function H.editing() return false end
    function H.home(n)
        if n and n ~= "here" and n ~= "remote.2" then return nil, "no such home" end
        if not w.inside then return nil, "he is in no home" end
        return { id = "remote.2", frame = { x = 100, y = 200, z = 50, heading = math.pi / 2 }, w = 10, d = 8 }
    end
    function H.stands() return w.stands, w.stands and nil or "its room is being made" end
    function H.start(x)
        w.done[#w.done + 1] = x.order.order
        w.point = x.point
        if w.refuse then return false, "not now" end
        if x.order.order == "sit" then w.seat = true end
        if x.order.order == "app" then w.app = true end
        return true
    end
    function H.done() return not w.slow_order end
    w.c = C.new({ port = P, hooks = H, log = function(s) w.lines[#w.lines + 1] = s end, say = function(s) w.said[#w.said + 1] = s end })
    w.D = { rect = function(_, _, _, _, col) w.rects = (w.rects or 0) + 1 w.colour = col end }
    function w.run(seconds, step)
        step = step or 1 / 60
        local n = math.floor(seconds / step + 0.5)
        for i = 1, n do
            if i % 40 == 0 then T.wait(1) end
            w.t = w.t + step
            w.c:step(step)
            w.hush = w.c:hud(w.D)
        end
    end
    function w.has(text) for _, s in ipairs(w.lines) do if s:find(text, 1, true) then return s end end return nil end
    function w.ask(s) w.c:hear({ cmd = "shot", shot = s }) end
    function w.free(why)
        T.equal(w.cam, nil, why) T.equal(w.slow, 1, why) T.equal(w.shown, true, why) T.equal(w.map, true, why)
        T.equal(w.weather, nil, why) T.equal(w.walk, nil, why) T.equal(w.noted, nil, why) T.equal(w.seat == true, false, why)
        T.equal(w.hour, { 9, 15, 30 }, why)
        T.equal(w.at, { 5, 6, 7, 0.5 }, why)
        T.equal(next(w.c.owed), nil, why) T.equal(w.c:active(), false, why) T.equal(w.c:quiet(), false, why)
    end
    return w
end
local function dolly(more)
    local s = { id = "G01", seconds = 2, before = 0.5, after = 0.5, ease = "linear",
        keys = { { at = 0, eye = { 0, 1, 1.6 }, look = { 0, 5, 1.6 }, fov = 50 }, { at = 1, eye = { 2, 1, 1.6 }, look = { 2, 5, 1.6 }, fov = 40 } } }
    for k, v in pairs(more or {}) do s[k] = v end
    return s
end
local function all()
    return dolly({ slow = 0.5, clock = { from = { 12, 0 }, to = { 21, 30 } }, weather = "extrasunny", near = 0.05,
        actor = { hidden = true, at = { 1, 2 }, heading = 90, walk = { to = { 1, 4 }, t = 0.2 } } })
end

-- t, eye, look, fov: what studio/js/cinema.js (VCLCinema.pose) gives for the shot of the first test.
local FIGURES = {
    { 0, 0, 1, 1.6, 1, 6, 1.4, 60 },
    { 0.1, 0.10279559653210718, 1.1434113832082489, 1.5923251194529202, 1.1389105241427846, 6.070330793985153, 1.3929669206014847, 59.3 },
    { 0.3, 0.7451130428858304, 2.180414592499813, 1.5261347866879358, 2.047931109593278, 6.54973697212915, 1.3450263027870852, 54.6 },
    { 0.45, 1.5861151054627198, 3.050589033062048, 1.5025712539468465, 3.1132002452717313, 7.0460455876074874, 1.2953954412392512, 49.579166666666666 },
    { 0.5, 1.8594397928366317, 3.171893707732926, 1.5158132629466763, 3.4608868300107107, 7.178542470326795, 1.2821457529673208, 48.333333333333336 },
    { 0.7, 3.058989152889639, 3.383465566637886, 1.6154444840351765, 4.891970088053449, 7.6485106303319075, 1.2351489369668092, 43.6 },
    { 0.9, 3.8823068022487197, 3.4782552555778166, 1.6903523930456763, 5.859298391085786, 7.953546360549324, 1.2046453639450674, 40.46666666666667 },
    { 1, 4, 3.5, 1.7, 6, 8, 1.2, 40 },
}
T.test("the path is the one of VCL Studio: through the keys, the same ease, the same curve", function()
    local s = { seconds = 6, ease = "inout", keys = { { at = 0, eye = { 0, 1, 1.6 }, look = { 1, 6, 1.4 }, fov = 60 }, { at = 0.4, eye = { 1.5, 3, 1.5 }, look = { 3, 7, 1.3 }, fov = 50 },
        { at = 1, eye = { 4, 3.5, 1.7 }, look = { 6, 8, 1.2 }, fov = 40 } } }
    for _, r in ipairs(FIGURES) do
        local e, l, f = C.pose(s, r[1])
        for i = 1, 3 do T.near(e[i], r[1 + i], 1e-9) T.near(l[i], r[4 + i], 1e-9) end
        T.near(f, r[8], 1e-9)
    end
    local e, l, f = C.pose({ ease = "linear", orbit = { around = { 1, 2, 1 }, radius = 3, height = 4, from = 0, to = 180, fov = 42 } }, 0.5)
    T.near(e[1], 1, 1e-9) T.near(e[2], 5, 1e-9) T.near(e[3], 4, 1e-9) T.equal(l, { 1, 2, 1 }) T.equal(f, 42)
end)

T.test("the plan of a home and the world, there and back; where the camera looks", function()
    local f = { x = 100, y = 200, z = 50, heading = math.pi / 2 }       -- into the home is the west
    local p = C.world(f, { 2, 3, 1 })
    T.near(p[1], 97, 1e-9) T.near(p[2], 202, 1e-9) T.near(p[3], 51, 1e-9)
    local q = C.plan(f, p)
    T.near(q[1], 2, 1e-9) T.near(q[2], 3, 1e-9) T.near(q[3], 1, 1e-9)
    local G = require("vcl_geometry")
    local gx, gy = G.to_world(f, 2, 3, 1, 0)
    T.near(gx, p[1], 1e-9) T.near(gy, p[2], 1e-9)
    local pitch, yaw = C.aim({ 0, 0, 0 }, { -1, 0, 1 })
    T.near(pitch, math.pi / 4, 1e-9) T.near(yaw, math.pi / 2, 1e-9)
end)

T.test("a shot with a fault is refused before anything is touched", function()
    local bad = { {}, dolly({ id = "" }), dolly({ seconds = 0 }), dolly({ ease = "jump" }), dolly({ keys = {} }), dolly({ clock = { 25 } }), dolly({ weather = "a b" }),
        dolly({ seconds = 1000 }), dolly({ seconds = 30, slow = 0.05 }), dolly({ orders = { { order = "buy" } } }), dolly({ orders = { { order = "app" } } }),
        dolly({ frame = "world", actor = { at = { 1, 2 } } }), dolly({ keys = { { at = 0.5, eye = { 0, 0, 0 }, look = { 1, 1, 1 } }, { at = 0.5, eye = { 0, 0, 0 }, look = { 1, 1, 1 } } } }),
        dolly({ keys = { { at = 0, eye = { 0 / 0, 0, 0 }, look = { 1, 1, 1 } } } }) }
    for i, s in ipairs(bad) do
        local w = world()
        T.truthy(C.check(s), "bad " .. i)
        w.ask(s)
        w.run(0.1)
        T.truthy(w.has("refused"), "bad " .. i)
        w.free("bad " .. i)
    end
    T.equal(C.check(dolly()), nil)
    T.equal(C.check(all()), nil)
end)

T.test("a shot: waits for the room, films, says its start and its end, gives everything back", function()
    local w = world()
    w.stands = false
    w.ask(all())
    w.run(2)
    T.equal(w.cam, nil, "no room yet") T.equal(w.map, true) T.equal(w.c:quiet(), false, "the banner stays while it waits")
    w.stands = true
    w.run(1)
    T.truthy(w.cam) T.equal(w.slow, 0.5) T.equal(w.shown, false) T.equal(w.map, false) T.equal(w.weather, "extrasunny") T.equal(w.cam.near, 0.05)
    T.truthy(w.noted) T.equal(w.hush, "all") T.equal(w.hud_asked, nil, "the doubtful call is never made by default")
    T.near(w.at[1], 98, 1e-6) T.near(w.at[2], 201, 1e-6) T.near(w.at[3], 51, 1e-6) T.near(w.at[4], math.pi, 1e-6)
    T.equal(w.hour[1], 12)
    w.run(3)
    T.truthy(w.walk) T.truthy(w.hour[1] >= 15)
    w.run(5)
    local a, b = w.has("SHOT|G01|start|"), w.has("SHOT|G01|end|")
    local ta, tb = tonumber(a:match("start|([%d%.]+)")), tonumber(b:match("end|([%d%.]+)"))
    T.near(tb - ta, 4, 0.02)                       -- 2 s of film, at half speed
    w.free("done")
    T.equal(w.told[#w.told].filming, false)
    T.equal(w.rects, 2, "one square before, one after")
    T.equal(w.colour, C.MARKS.stop)
end)

T.test("the same film at 60, at 25 and at uneven pictures a second", function()
    local function film(steps)
        local w = world()
        w.ask(dolly())
        local i = 0
        while not w.has("|end|") do
            i = i + 1
            w.run(steps[i % #steps + 1], steps[i % #steps + 1])
        end
        local t0 = tonumber(w.has("|start|"):match("start|([%d%.]+)"))
        local n = 0
        for _, p in ipairs(w.poses) do
            local t = p.t - t0
            if t >= 0 and t <= 2 then T.near(p.y, 200 + t, 2e-3) n = n + 1 end
        end
        T.truthy(n > 20)
        w.run(1) w.free()
    end
    film({ 1 / 60 }) film({ 1 / 25 }) film({ 0.01, 0.05, 0.002, 0.09 })
end)

T.test("whatever ends it, all is given back: the key, death, a cutscene, a switch, another save, an error, the end of the script, the time", function()
    local ends = {
        key = function(w) w.taps.stop = true end, dead = function(w) w.signs = { dead = true } end, cutscene = function(w) w.signs = { cutscene = true } end,
        switch = function(w) w.signs = { switch = true } end, save = function(w) w.gen = 2 end, error = function(w) w.broken.pose = true end,
        unload = function(w) w.c:unload() end, order = function(w) w.c:hear({ cmd = "stop" }) end,
    }
    for name, fn in pairs(ends) do
        for _, at in ipairs({ 1, 2, 3.5, 5.9 }) do
            local w = world()
            w.ask(all())
            w.run(at)
            T.truthy(w.cam, name .. at)
            fn(w)
            w.run(0.3)
            w.free(name .. " at " .. at)
            w.run(2)
            T.equal(w.cam, nil, name)
        end
    end
    local w = world()
    w.ask(dolly({ seconds = 5 }))
    w.run(2)
    w.c.run.limit = w.t                            -- as if the clock of the shot had stopped
    w.run(0.2)
    T.truthy(w.has("time limit"))
    w.free("limit")
end)

T.test("a call that fails is tried again until it works, and nothing new begins before", function()
    for _, n in ipairs({ "slow", "show", "clock", "weather", "map", "unlock", "move" }) do
        local w = world()
        w.ask(all())
        w.run(3)
        w.broken[n] = true
        w.taps.stop = true
        w.run(1)
        T.truthy(next(w.c.owed), n)
        T.truthy(w.noted, n)
        T.equal(w.c:quiet(), false, n .. ": the banner is back at once")
        w.ask(dolly({ id = "G02" }))
        w.run(1)
        T.equal(w.has("G02"), nil, n)
        w.broken[n] = nil
        w.run(0.4)
        T.truthy(w.has("G02"), n)
        w.taps.stop = true
        w.run(1)
        w.free(n)
    end
end)

T.test("the banner comes back by itself when nothing steps this file any more", function()
    local w = world()
    w.ask(dolly({ seconds = 20, show = { prompts = true, map = true } }))
    w.run(3)
    T.equal(w.hush, "prompts") T.equal(w.map, true)
    w.t = w.t + 1.5
    T.equal(w.c:hud(w.D), nil)
end)

T.test("orders: before the camera, during the shot, never outside the trial mode", function()
    local w = world()
    w.trial = false
    w.ask(dolly({ orders = { { t = 0.5, order = "door", at = { 1, 2 } } } }))
    w.run(1)
    T.truthy(w.has("trial mode only")) T.equal(#w.done, 0) w.free()
    w.trial = true
    w.ask(dolly({ first = { { order = "wait", seconds = 1 }, { order = "sit", at = { 0, 3 } } }, orders = { { t = 0.5, order = "door", at = { 1, 2 } }, { t = 1, order = "door" } } }))
    w.run(0.9)
    T.equal(#w.done, 0)
    w.run(1.5)
    T.equal(w.done, { "sit" }) T.truthy(w.seat)
    w.run(0.5)
    T.equal(w.done, { "sit", "door" })
    T.near(w.point[1], 98, 1e-6) T.near(w.point[2], 201, 1e-6)
    w.run(3)
    T.equal(w.done, { "sit", "door", "door" })
    w.free("he is up again")
    w.refuse = true
    w.ask(dolly({ first = { { order = "sit" } } }))
    w.run(1)
    T.truthy(w.has("stopped|order sit: not now"))
    w.free("refused")
end)

T.test("an order alone changes no picture; he may stay seated for the next shot", function()
    local w = world()
    w.ask({ id = "sit", seconds = 0, camera = false, stay = true, first = { { order = "sit" } } })
    w.run(1)
    T.equal(w.cam, nil) T.equal(w.map, true) T.equal(w.c:quiet(), false) T.equal(w.seat, true) T.truthy(w.has("SHOT|sit|ordered")) T.equal(w.noted, nil)
    w.ask(dolly())
    w.run(5)
    T.truthy(w.has("SHOT|G01|end")) T.equal(w.seat, true)
end)

T.test("no camera of ours over the app, and none out of the home", function()
    local w = world()
    w.app = true
    w.ask(dolly()) w.run(2) T.truthy(w.has("the app is open")) w.free("app")
    w.ask({ id = "G09", seconds = 1, camera = false }) w.run(2) T.equal(w.cam, nil) T.equal(w.map, false) T.equal(w.hush, "all")
    w.app = false w.run(4) T.truthy(w.has("SHOT|G09|end")) w.free("no camera")
    w.ask({ id = "G10", seconds = 1, camera = false, first = { { order = "app" } } }) w.run(2.2) T.equal(w.app, true) w.run(3)
    T.truthy(w.has("SHOT|G10|end")) T.equal(w.app, false, "opened by the shot, closed by it") w.free("app of the shot")
    w.inside = nil
    w.ask(dolly()) w.run(2) T.truthy(w.has("he is in no home")) w.free("outside")
    w.inside = "remote.2"
    w.ask(dolly({ actor = { at = { 9, 2 } } })) w.run(2) T.truthy(w.has("outside the home")) w.free("a place in the void")
    w.no_view = true
    w.ask(dolly()) w.run(2) T.truthy(w.has("could not be held")) w.free("no view")
end)

T.test("he is not put back where he was when he is not in the same home any more", function()
    local w = world()
    w.ask(dolly({ actor = { at = { 1, 2 } } }))
    w.run(1.5)
    w.inside, w.at = nil, { 0, 0, 0, 0 }
    w.taps.stop = true
    w.run(0.5)
    T.equal(w.at, { 0, 0, 0, 0 }) T.equal(next(w.c.owed), nil)
end)

T.test("a run that ended without its clean-up is made good at the next start", function()
    local w = world({ noted = { hidden = true } })
    w.run(0.1)
    T.truthy(w.recovered) T.equal(w.noted, nil)
    w = world()
    w.run(0.1)
    T.equal(w.recovered, nil)
end)

T.test("the free camera: moves, turns with the mouse, saves its place in the frame of the home, ends with J or by itself", function()
    local w = world()
    w.c:hear({ cmd = "free" })
    w.run(0.2)
    T.truthy(w.cam) T.equal(w.c:quiet(), false, "the banner stays")
    w.keys.ahead = true w.run(1) w.keys.ahead = nil w.run(1)
    T.truthy(w.cam.y > 3 and w.cam.y < 4.5) T.near(w.cam.x, 1, 1e-6)
    w.look[2] = 0.5 w.run(0.1)
    T.near(w.cam.yaw, 0.5, 1e-6)
    w.keys.tighter = true w.run(0.5) w.keys.tighter = nil
    T.near(w.cam.fov, 44, 0.5)
    w.taps.save = true w.run(0.1)
    local p = w.points[1]
    T.equal(p.frame, "home") T.equal(p.home, "remote.2")
    local back = C.world({ x = 100, y = 200, z = 50, heading = math.pi / 2 }, p.eye)
    T.near(back[1], w.cam.x, 2e-3) T.near(back[2], w.cam.y, 2e-3)
    T.truthy(w.has("CAMERA") == nil and w.has("POINT|1|remote.2|{ eye = {"))
    w.taps.stop = true w.run(0.1)
    w.free("J")
    w.c:hear({ cmd = "free" }) w.run(0.2)
    w.run(C.IDLE + 1, 0.25)
    w.free("nobody")
end)

T.test("again: the last shot once more; a list waits its turn; stop forgets what waits", function()
    local w = world()
    w.ask(dolly()) w.run(5) w.c:hear({ cmd = "again" }) w.run(5)
    local n = 0
    for _, s in ipairs(w.lines) do if s:find("G01|end", 1, true) then n = n + 1 end end
    T.equal(n, 2)
    w.ask(dolly({ id = "a" })) w.ask(dolly({ id = "b" })) w.run(2)
    T.truthy(w.has("SHOT|a|start")) T.equal(w.has("SHOT|b|"), nil)
    w.c:hear({ cmd = "stop" }) w.run(5)
    T.equal(w.has("SHOT|b|"), nil) w.free("stop")
end)
