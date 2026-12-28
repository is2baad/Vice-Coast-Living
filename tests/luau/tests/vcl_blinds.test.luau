-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The blinds: what covers which window, how they come down, the daylight that is left, the save.
local T = require("vise_test")
local B = require("vcl_blinds")
local Windows = require("vcl_windows")
local World = require("vcl_wall_world")
local G = require("vcl_geometry")

local FOOT, NARROW = {}, B.MODELS.narrow.model
for _, m in pairs(B.MODELS) do FOOT[m.model] = -m.foot end

local function world(opts)
    opts = opts or {}
    opts.foot = FOOT
    local w = World.new(opts)
    w.text = opts.text or "b0.00wn"
    local o = w.common()
    o.home = function() if w.gone then return nil end return { frame = w.frame, w = 10, d = 8, windows = w.text, site = opts.site, objs = w.objs } end
    w.m = B.new(o)
    function w.win(i) return w.m.homes.a.list[i or 1] end
    function w.before(i) local q = w.win(i) local e = q.e
        local x, y = e.x + e.dx * q.s, e.y + e.dy * q.s
        w.go(x - e.dy * 0.9, y + e.dx * 0.9, x, y) end
    return w
end

T.test("every kind of opening is covered from end to end, whichever model the game takes, in front of the wall", function()
    for _, case in ipairs({ { "b0.00wn", "w" }, { "b0.00bn", "b" }, { "b0.00g1n", "g" }, { "b0.00g2n", "g" }, { "b0.00g3n", "g" }, { "l6.00g4n", "g" } }) do
        local win = B.openings(case[1], 14, 13)[1]
        T.truthy(win, case[1])
        for _, name in ipairs(B.CHAINS[case[2]]) do
            local m = B.MODELS[name]
            for _, site in ipairs({ false, true }) do
                local list, low, high = B.sheets(win, m, site)
                local spans = {}
                for i, p in ipairs(list) do spans[i] = { p.s - m.x1, p.s - m.x0 } T.truthy(p.n >= 0.05 and p.n < 0.12) end
                table.sort(spans, function(p, q) return p[1] < q[1] end)
                local at = win.a
                for _, p in ipairs(spans) do T.truthy(p[1] <= at + 1e-6, case[1] .. name) at = math.max(at, p[2]) end
                T.truthy(at >= win.b - 1e-6, case[1] .. name .. " covers its width")
                T.truthy(#list <= 6)
                T.truthy(high + m.foot >= Windows.HIGH, "raised, nothing is left in the room")
                -- the glass of the window of the houses goes from 0.98 to 1.98 m
                T.truthy(low + m.low <= (case[2] == "w" and 0.98 or 0.4), case[1] .. name .. " goes down far enough: " .. low + m.low)
                T.truthy(low + m.top >= (case[2] == "w" and 1.98 or 2.6), case[1] .. name .. " starts high enough")
                if site then T.truthy(low + m.top <= Windows.HIGH, "nothing over a roof that is seen") end
            end
        end
    end
end)

T.test("the openings are those of vcl_windows, wall by wall", function()
    local text = "f3.00wn;r4.00wv;b-3.00wc;b2.60bn;l3.50g2n"
    local edge = Windows.by_edge(Windows.fit(text, 10, 8), 10, 8)
    local all = B.openings(text, 10, 8)
    T.equal(#all, 5)
    for _, o in ipairs(all) do
        local found = false
        for _, q in ipairs(edge[Windows.EDGE[string.sub(o.key, 1, 1)]]) do if math.abs(q.s - o.s) < 1e-9 and q.kind == o.kind then found = true end end
        T.truthy(found, o.key)
        -- its middle, in the measures of the plan
        local x, y, at = o.e.x + o.e.dx * o.s, o.e.y + o.e.dy * o.s, tonumber(string.sub(o.key, 2))
        local wall = string.sub(o.key, 1, 1)
        T.near((wall == "f" or wall == "b") and x or y, at, 1e-9)
    end
end)

T.test("E lowers it little by little after the touch, E raises it; raised it is not drawn", function()
    local w = world({ frame = { x = 50, y = 9, z = 100, heading = 0.7 } })
    w.run(2) w.before()
    w.run(0.3)
    T.equal(w.hint, B.TEXT.lower) T.equal(w.more, nil)
    T.equal(w.count(NARROW), 1)
    local _, e = nil, w.fake.port.find(NARROW, w.fake.objects and w.x or 0, w.y, 104, 20)
    T.equal(w.shown[e], false)
    local function foot() return w.fake.objects[e].z - 3.7 - 100 end
    T.truthy(foot() > 2.78)
    T.equal(w.m:daylight("a"), 1)
    w.press()
    local waited = 0
    while not (w.pose and w.pose.t >= 0.25) and waited < 60 do
        w.run(0.05)
        waited += 1
        T.truthy(foot() > 2.78, "not before his hand is there")
    end
    T.truthy(waited < 60, "the gesture began")
    local last, steps, most = foot(), 0, 0
    for _ = 1, 100 do
        w.run(0.05)
        if foot() < last then steps += 1 most = math.max(most, last - foot()) end
        last = foot()
    end
    T.truthy(steps > 20 and most < 0.06, "smoothly: " .. steps .. " steps, the largest " .. most)
    T.near(foot(), 0.84, 1e-6)
    T.equal(w.shown[e], true)
    T.equal(w.m:daylight("a"), 0)
    T.equal(w.saved.a, "b0.00")
    T.equal(w.hint, B.TEXT.raise)
    T.truthy(w.fake.objects[e].solid == false)
    w.before() w.run(0.2) w.press() w.run(6)
    T.truthy(foot() > 2.78) T.equal(w.shown[e], false) T.equal(w.m:daylight("a"), 1) T.equal(w.saved.a, nil)
    T.equal(w.count(), 1)
end)

T.test("coming home: the blinds are as he left them; another save has its own", function()
    local w = world({ text = "b-2.00wn;b2.00wn" })
    w.saved.a = "b2.00"
    w.run(2)
    T.truthy(w.win(2).k == 1 and w.win(1).k == 0)
    T.equal(w.m:daylight("a"), 0.5)
    local drawn = 0
    for _, on in pairs(w.shown) do if on then drawn += 1 end end
    T.equal(drawn, 1)
    w.saved = {}
    w.m:forget()
    w.run(2)
    T.equal(w.win(2).k, 0) T.equal(w.saved.a, nil)
    drawn = 0
    for e in pairs(w.fake.objects) do if w.shown[e] then drawn += 1 end end
    T.equal(drawn, 0) T.equal(w.count(), 2)
    w.here = nil w.run(1) T.equal(w.count(), 0)
end)

T.test("G lowers them all; a window taken away or moved does not take the others with it", function()
    local w = world({ text = "b-2.00wn;b2.00wn;l4.00wn" })
    w.run(2) w.before(1) w.run(0.3)
    T.equal(w.more, B.TEXT.all_down)
    w.press("g") w.run(7)
    T.equal(w.saved.a, "b-2.00;b2.00;l4.00") T.equal(w.m:daylight("a"), 0)
    w.text = "b-2.00wn;l4.00wn;r4.00wn" w.run(3)
    T.truthy(w.win(1).k == 1 and w.win(2).k == 1 and w.win(3).k == 0)
    T.equal(w.count(), 3)
    T.equal(B.pack(w.m.homes.a.list), "b-2.00;l4.00")
end)

T.test("the blind a player hung himself is the one that moves, and it starts lowered", function()
    local w = world({ text = "b0.00wr" })
    local x, y = 0, 8 - 0.05
    w.fake.objects.own = { model = B.SHELL, x = x, y = y, z = 1.7, h = 0 }
    w.objs = { { e = "own", kind = "curtain", it = { model = B.SHELL, x = x, y = y, z = 1.7, heading = math.pi } } }
    w.run(2) w.before() w.run(0.3)
    T.equal(w.count(), 1) T.equal(w.hint, B.TEXT.raise) T.equal(w.m:daylight("a"), 0)
    T.near(w.fake.objects.own.z, 1.7, 1e-6)
    w.press() w.run(6)
    T.truthy(w.fake.objects.own.z - 0.773 > 2.78 and w.shown.own == false)
    T.equal(w.saved.a, "b0.00")
    -- the shell is made again: the new one goes up too
    w.fake.objects.own = nil
    w.fake.objects.new = { model = B.SHELL, x = x, y = y, z = 1.7, h = 0 }
    w.objs = { { e = "new", kind = "curtain", it = { model = B.SHELL, x = x, y = y, z = 1.7, heading = math.pi } } }
    w.run(1)
    T.truthy(w.shown.new == false and w.fake.objects.new.z > 3)
    w.m:unload()
    T.truthy(w.fake.objects.new, "the shell's own piece is left to the shell")
end)

T.test("a model the game does not make: the next one; none at all: no line, no fault", function()
    local w = world()
    w.fake.invalid[NARROW] = true
    w.run(3) w.before() w.run(0.3)
    T.equal(w.count(B.MODELS.house.model), 1) T.equal(w.hint, B.TEXT.lower)
    T.equal(w.said("VCL|BLINDS|MODEL|refused|" .. NARROW), 1)
    w = world({ text = "b0.00g2n" })
    for _, m in pairs(B.MODELS) do w.fake.invalid[m.model] = true end
    w.run(2) w.before() w.run(1)
    T.equal(w.hint, nil) T.equal(w.count(), 0) T.equal(w.said("ERROR"), 0) T.equal(w.m:daylight("a"), 1)
end)

T.test("the reach: before the window, looking at it, on the same floor, with no wall between, nobody nearer", function()
    local w = world({ text = "b0.00g3n" })
    w.run(2)
    w.go(3.5, 7, 3.5, 8) w.run(0.3) T.equal(w.hint, B.TEXT.lower)          -- anywhere along the glass
    T.near(w.at[1], 3.5, 1e-6)
    w.h = 0 + math.pi w.run(0.3) T.equal(w.hint, nil)
    w.go(3.5, 6, 3.5, 8) w.run(0.3) T.equal(w.hint, nil)
    w.go(3.5, 7, 3.5, 8) w.z = 4 w.run(0.3) T.equal(w.hint, nil)
    w.z = 1 w.wall = function(ax, ay, az) return ax, ay, az end w.run(0.3) T.equal(w.hint, nil)
    w.wall = nil w.rival = 0.5 w.run(0.3) T.equal(w.hint, nil)
    w.rival = nil w.run(0.3) T.equal(w.hint, B.TEXT.lower)
end)

T.test("he is given back, and the blind stays whole, when a call fails or the script stops", function()
    local w = world()
    w.run(2) w.before() w.run(0.3) w.press() w.run(0.5)
    T.truthy(w.pose ~= nil)
    w.broken.where = true w.run(0.1)
    T.truthy(w.pose == nil) T.equal(w.said("VCL|BLINDS|ERROR"), 1)
    w.broken.where = nil w.run(3) T.equal(w.hint, B.TEXT.lower)
    w.press() w.run(2) w.m:unload()
    T.equal(w.count(), 0) T.truthy(w.pose == nil) T.equal(w.hint, nil)
    T.equal(w.saved.a, "b0.00", "what he chose is written")
end)

T.test("he pulls down to lower and pushes up to raise, both characters; the hand of the light switch is next; never the clip of a mission", function()
    local Use = require("vcl_wall_use")
    T.truthy(string.find(Use.WAYS.lower[1].dict, "@rh@high@down", 1, true)) T.truthy(string.find(Use.WAYS.raise[1].dict, "@rh@high@up", 1, true))
    for _, kind in ipairs({ "raise", "lower" }) do
        T.equal(Use.WAYS[kind][2].clips[1], Use.WAYS.on[1].clips[1])
        for _, way in ipairs(Use.WAYS[kind]) do T.equal(string.find(way.dict, "scripted@story", 1, true), nil, way.name) end
    end
    for _, kind in ipairs({ "on", "off" }) do T.equal(Use.WAYS[kind][1].name, "flat_hand") end       -- the light switch keeps its own
    for _, lucia in ipairs({ false, true }) do
        local w = world()
        w.lucia = lucia
        w.run(2) w.before() w.run(0.3) w.press() w.run(6)
        T.equal(table.concat(w.started, " "), "pull_down") T.equal(w.win().k, 1)
        w.before() w.run(0.3) w.press() w.run(6)
        T.equal(table.concat(w.started, " "), "pull_down push_up") T.equal(w.win().k, 0)
        T.equal(w.said("REFUSED"), 0)
    end
end)

T.test("the blind starts within a second of the gesture, and he is let go soon after: the rest of the clip only waits", function()
    local w = world()
    w.run(2) w.before() w.run(0.3) w.press()
    local began, moved, free
    for i = 1, 120 do
        w.run(0.05)
        if w.pose and not began then began = i end
        if began and not moved and w.win().shut then moved = i end
        if began and not free and not w.m:active() then free = i end
    end
    T.truthy(began and moved and free, "all three")
    T.truthy((moved - began) * 0.05 < 0.6, "moves after " .. (moved - began) * 0.05)
    T.truthy((free - began) * 0.05 < 1.5, "free after " .. (free - began) * 0.05)
end)

T.test("a clip that lowers his pelvis is cut and not used again, whatever his height; without the figure the gesture goes on", function()
    for _, lucia in ipairs({ false, true }) do
        local w = world({ clips = { pull_down = "kneels" } })
        w.lucia = lucia
        w.run(2) w.before() w.run(0.3) w.press() w.run(3)
        T.equal(w.said("REFUSED|pull_down|goes down"), 1) T.equal(w.win().k, 1) T.truthy(w.pose == nil and not w.m:active())
        for _ = 1, 2 do w.before() w.run(0.3) w.press() w.run(6) end
        T.equal(table.concat(w.started, " "), "pull_down push_up flat_hand")
    end
    local w = world({ no_pelvis = true })
    w.run(2) w.before() w.run(0.3) w.press() w.run(6)
    T.equal(w.said("REFUSED"), 0) T.equal(w.win().k, 1)
end)

T.test("at every kind of window he stands before the glass, faces it, stays on his feet, and the blind moves whatever the game plays", function()
    for _, text in ipairs({ "b0.00wn", "b0.00bn", "b0.00g1n", "b0.00g2n", "b0.00g3n", "l4.00wn", "r4.00wn", "f-3.00wn" }) do
        for name, clips in pairs({ plays = {}, none = { pull_down = false, flat_hand = false, button_high = false, button = false },
            walks = { pull_down = "walks" }, sinks = { pull_down = "sinks" }, kneels = { pull_down = "kneels" }, next = { pull_down = false },
            mute = { pull_down = "mute", flat_hand = "mute", button_high = "mute", button = "mute" } }) do
            local w = world({ text = text, clips = clips })
            w.run(2) w.before() w.run(0.3)
            local z, q = w.z, w.win()
            w.press()
            for _ = 1, 160 do
                w.run(0.05)
                T.truthy(w.z > z - 0.3, text .. name)
                if w.pose and name == "plays" then
                    local out = -(w.x - q.e.x) * q.e.dy + (w.y - q.e.y) * q.e.dx
                    T.truthy(out > 0.4 and out < 1, text .. " stands " .. out)
                    T.near(-math.sin(w.h) * -q.e.dy + math.cos(w.h) * q.e.dx, -1, 1e-6, text .. " faces it")
                end
            end
            T.equal(w.win().k, 1, text .. name)
            T.truthy(w.pose == nil and not w.m:active(), text .. name)
            T.near(w.z, z, 1e-9, text .. name)
        end
    end
end)

T.test("the save: short, and what cannot be read changes nothing", function()
    local text = "b-3.50wr;b3.50wr"
    for _, s in ipairs({ "", ";;", "x1.00", "b1", "b1.00", string.rep("b9.99;", 80), "b-3.50 b3.50" }) do
        local w = world({ text = text })
        w.saved.a = s w.run(1)
        T.truthy(w.win(1).k == 1 and w.win(2).k == 1, s)
    end
    local list = {}
    for i = 1, Windows.MAX do list[i] = { key = "b-10.00", shut = true, dress = "n" } end
    T.truthy(#B.pack(list) < 80)
end)
