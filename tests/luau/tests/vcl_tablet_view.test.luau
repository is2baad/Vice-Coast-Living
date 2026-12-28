-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The tablet as the player sees it: the fixed frame, the opening, the closing, what stops it, the one clean-up, the
-- keys held back. The game is made up: a body that breathes, a wall, a tablet that comes late, a camera, and calls
-- that fail on demand.
local T = require("vise_test")
local View = require("vcl_tablet_view")
local Ports = require("vcl_ports")

local DT = 1 / 60
local function len(a, b) return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2) end

-- opts: late (ticks before the tablet shows; false: never), wall (metres of free space ahead), backwards (the game
-- counts the pitch of an object the other way), crooked (it cannot be turned at all), deny = { [call] = true },
-- near_bone (metres: a bone that far ahead of the eye; below zero: behind it), side_bone (metres beside it), beside (the game draws the glass that much beside), broken
-- (each call named here raises an error from tick `from`, `times` times)
local function world(opts)
    opts = opts or {}
    local W = { tick = 0, log = {}, id = "jason", model = "m1", at = { 100, 200, 30 }, h = 0.7, signs = {}, calls = {},
        frozen = false, drawn = true, calm = false, posed = false, mark = nil, cam = nil, tab = nil, keep = {},
        view = { x = 98, y = 197, z = 31.4, pitch = -0.2, yaw = 0.9, fov = 50 }, rel = { h = 0.3, p = -0.1 } }
    local port = {}
    function port.usable() if opts.unusable then return false, opts.unusable end return true end
    function port.hands_usable() return opts.no_pose ~= true end
    function port.body()
        if W.nobody then return nil end
        return W.at[1], W.at[2], W.at[3], W.h
    end
    port.frame = port.body
    function port.who() return W.id, W.model end
    function port.signs()
        local s = {}
        for k, v in pairs(W.signs) do s[k] = v end
        return s
    end
    function port.hold(on) W.frozen = on return true end
    function port.show(on) W.drawn = on return true end
    function port.calm(on) W.calm = on return true end
    function port.ray(ax, ay, az, bx, by, bz)
        if not opts.wall then return nil end
        local fx, fy = -math.sin(0.7), math.cos(0.7)
        local b = (bx - 100) * fx + (by - 200) * fy
        if b >= opts.wall then return bx end
        return nil
    end
    function port.make(x, y, z) W.asked = { x, y, z, W.tick + (opts.late == nil and 4 or opts.late or 1e9) } W.made = (W.made or 0) + 1 return true end
    function port.made()
        if W.asked and W.tick >= W.asked[4] then
            W.tab = { x = W.asked[1], y = W.asked[2], z = W.asked[3], h = 0, p = 0 }
            W.asked = nil
        end
        return W.tab ~= nil
    end
    function port.place(x, y, z, h, p)
        if not W.tab then return end
        W.tab.x, W.tab.y, W.tab.z = x, y, z
        W.placed = (W.placed or 0) + 1
        if not opts.crooked then W.tab.h, W.tab.p = h, opts.backwards and -p or p end
    end
    function port.there() return W.tab ~= nil end
    function port.remove() W.tab, W.asked = nil, nil return true end
    function port.sweep() end
    function port.offset(x, y, z)
        local t = W.tab
        if not t then return nil end
        local cp, sp = math.cos(t.p), math.sin(t.p)
        local y2, z2 = y * cp - z * sp, y * sp + z * cp
        return t.x + x * math.cos(t.h) - y2 * math.sin(t.h), t.y + x * math.sin(t.h) + y2 * math.cos(t.h), t.z + z2
    end
    function port.bone(i)
        if i > 5 then return nil end
        if i == 5 and opts.near_bone and W.frame then
            local e, t, X, n, s = W.frame.eye, W.frame.tab, W.frame.X, opts.near_bone, opts.side_bone or 0
            local d = len(t, e)
            return e[1] + (t[1] - e[1]) / d * n + X[1] * s, e[2] + (t[2] - e[2]) / d * n + X[2] * s, e[3] + (t[3] - e[3]) / d * n + X[3] * s
        end
        return W.at[1] + 0.08 * math.sin(W.tick / 40), W.at[2], W.at[3] + 0.1 * i        -- the body sways
    end
    function port.pose() W.posed = true return true end
    function port.clear() W.posed = false return true end
    function port.cam_where() local v = W.cam or W.view return v.x, v.y, v.z, v.pitch, v.yaw, v.fov end
    function port.cam_lock(fov)
        if opts.no_view then return false end
        W.cam = { x = W.view.x, y = W.view.y, z = W.view.z, pitch = W.view.pitch, yaw = W.view.yaw, roll = 0, fov = fov }
        return true
    end
    function port.cam_pose(x, y, z, pitch, roll, yaw)
        local c = W.cam
        c.x, c.y, c.z, c.pitch, c.roll, c.yaw = x, y, z, pitch, roll, yaw
        W.moves = (W.moves or 0) + 1
    end
    function port.cam_fov(f) W.cam.fov = f end
    function port.cam_near(m) W.near = m return true end
    function port.cam_hold() W.holds = (W.holds or 0) + 1 end
    function port.cam_ok() return W.cam ~= nil and not W.cam_dead end
    function port.cam_unlock() W.cam = nil return true end
    function port.cam_seen() local c = W.cam return c.x, c.y, c.z, c.pitch, c.roll, c.yaw end
    function port.look() return { h = W.rel.h, p = W.rel.p } end
    function port.look_back(l) W.rel = { h = l.h, p = l.p } W.looked = true end
    function port.aspect() return 16 / 9 end
    function port.pixels() return 1920, 1080 end
    function port.project(x, y, z)
        local c = W.cam
        if not c then return nil end
        local cy, sy, cp, sp = math.cos(c.yaw), math.sin(c.yaw), math.cos(c.pitch), math.sin(c.pitch)
        local d = { x - c.x, y - c.y, z - c.z }
        local function along(v) return d[1] * v[1] + d[2] * v[2] + d[3] * v[3] end
        local zf = along({ -sy * cp, cy * cp, sp })
        if zf <= 0.01 then return nil end
        local tv = math.tan(math.rad(c.fov) / 2)
        return 0.5 + (opts.beside or 0) + along({ cy, sy, 0 }) / zf / (2 * tv * 16 / 9), 0.5 - along({ sy * sp, -cy * sp, cp }) / zf / (2 * tv)
    end
    function port.mark(x, y, z) W.mark = x and { x, y, z } or nil return true end
    -- Every call may be made to fail.
    W.port = {}
    for name, fn in pairs(port) do
        W.port[name] = function(...)
            W.calls[name] = (W.calls[name] or 0) + 1
            if W.gate then
                -- (the count of game calls of a run, one of which breaks)
                W.count = (W.count or 0) + 1
                if W.count == W.gate then W.broke = name error("broken " .. name) end
            end
            local b = opts.broken
            if b and b.name == name and W.tick >= (b.from or 0) and (b.times or 1e9) > 0 then
                b.times = (b.times or 1e9) - 1
                error("broken " .. name)
            end
            if opts.deny and opts.deny[name] then return false end
            return fn(...)
        end
    end
    function W.said(what)
        for _, l in ipairs(W.log) do if string.find(l, what, 1, true) then return l end end
        return nil
    end
    function W.clean()
        return W.frozen == false and W.drawn == true and W.calm == false and W.posed == false and W.cam == nil
            and W.tab == nil and W.mark == nil
    end
    return W
end

local function hands_of(W)
    local H = { on = false, updates = 0 }
    H.api = {
        start = function() H.on = true W.posed = true end,
        update = function() H.updates = H.updates + 1 if H.raise then error("arms") end end,
        stop = function() H.on = false return W.port.clear() end,
        failed = function() return H.why end,
    }
    return H
end
local function stage(W, hands)
    return View.new(W.port, { log = function(s) table.insert(W.log, s) end, hands = hands and hands.api or nil })
end
local function run(W, V, n, each)
    for i = 1, n do
        W.tick = W.tick + 1
        V:update(DT)
        if each then each(i) end
        if i % 30 == 0 then T.wait(1) end
    end
end
local function opened(opts, mode, hands)
    local W = world(opts)
    local H = hands and hands_of(W) or nil
    local V = stage(W, H)
    T.equal(V:start(mode or "stable"), true)
    run(W, V, 60)
    return W, V, H
end

-- THE FACE ------------------------------------------------------------------------------------------------------
-- A head: 26 cm deep, 28 cm high, 20 cm wide, with a brim, and the sway of an idle body on top (measured in game
-- on 24 Dec 2026: 8 to 13 cm in all).
local function face_seen(c, near)
    local p = math.rad(c.look)
    for _, sway in ipairs({ -0.065, 0, 0.065 }) do
        for a = -0.12, 0.14, 0.02 do
            for up = 0.50, 0.78, 0.02 do
                local d = (a + sway - c.ahead) * math.cos(p) + (up - c.up) * math.sin(p)
                if d > near then return true end
            end
        end
    end
    return false
end

T.test("no face: whatever the place, the whole head is behind what the eye can draw, sway included", function()
    for _, c in ipairs(View.STABLE) do T.equal(face_seen(c, View.NEAR.stable), false) end
    T.equal(face_seen(View.held(), View.NEAR.immersive), false)
    -- where the view stood until 26 Dec 2026 (0.56 m above a tablet tilted by 35 degrees): in the middle of the head
    local was = { ahead = 0.36 - math.sin(math.rad(35)) * 0.56, up = 0.22 + math.cos(math.rad(35)) * 0.56, look = -55 }
    T.truthy(was.ahead < 0.05 and was.up > 0.66 and was.up < 0.70)
    T.equal(face_seen(was, 0.02), true)
    -- nothing of the tablet is cut by it
    for _, c in ipairs(View.STABLE) do T.truthy(c.dist > View.NEAR.stable + 0.1) end
    T.truthy(View.HELD.dist > View.NEAR.immersive + 0.1)
end)

T.test("stable: the character is not drawn while the tablet is used, and is drawn again at the end", function()
    local W, V = opened()
    T.equal(V.state, "use")
    T.equal(W.drawn, false)
    T.equal(W.near, View.NEAR.stable)
    W.drawn = true                                  -- something else shows him again
    run(W, V, 20)
    T.equal(W.drawn, false)
    V:finish("closed")
    run(W, V, 30)
    T.equal(W.drawn, true)
    T.truthy(W.clean())
end)

-- THE FRAME -----------------------------------------------------------------------------------------------------
T.test("open for a minute with a body that sways: the view, the tablet and the picture do not move at all", function()
    for _, mode in ipairs({ "stable", "immersive" }) do
        local W, V = opened(nil, mode, mode == "immersive")
        T.equal(V.state, "use")
        local c, g, tab = W.cam, V.glass, W.tab
        local was = { c.x, c.y, c.z, c.pitch, c.yaw, c.roll, c.fov, g[1], g[2], g[3], g[4], tab.x, tab.y, tab.z, tab.h, tab.p }
        local moves, placed = W.moves, W.placed
        run(W, V, 3600)
        c, g, tab = W.cam, V.glass, W.tab
        local now = { c.x, c.y, c.z, c.pitch, c.yaw, c.roll, c.fov, g[1], g[2], g[3], g[4], tab.x, tab.y, tab.z, tab.h, tab.p }
        T.equal(now, was)
        T.equal(W.moves, moves)                     -- not even asked to
        T.equal(W.placed, placed)
        T.equal(W.frozen, true)
        V:release("end")
    end
end)

T.test("the glass is upright in the middle of the screen, where the game itself draws it, from any heading", function()
    for _, h in ipairs({ 0, 1.2, 3.1, -2.4 }) do
        local W = world()
        W.h = h
        local V = stage(W)
        V:start("stable")
        run(W, V, 60)
        local g = View.GLASS
        local q = V.glass
        local lift = g[3]
        local a = { W.port.project(W.port.offset(-g[1], g[2], lift)) }
        local b = { W.port.project(W.port.offset(g[1], -g[2], lift)) }
        T.near((a[1] + b[1]) / 2, 0.5, 1e-6)
        T.near((a[2] + b[2]) / 2, 0.5, 1e-6)
        T.near(b[2] - a[2], View.FILL, 1e-6)
        T.near(q[1] + q[3] / 2, 0.5, 1e-6)
        T.near(q[4], View.FILL * View.INSET, 1e-6)
        T.near(q[3], (b[1] - a[1]) * View.INSET, 1e-6)
    end
end)

T.test("a game that counts the pitch of an object the other way: seen on the tablet, turned once, remembered", function()
    local W, V = opened({ backwards = true })
    T.equal(V.state, "use")
    T.truthy(W.said("TURN|") ~= nil)
    local mid = { W.port.project(W.port.offset(0, 0, View.GLASS[3])) }
    T.near(mid[1], 0.5, 1e-6)
    T.near(mid[2], 0.5, 1e-6)
    V:finish("closed")
    run(W, V, 30)
    W.log = {}
    V:start("stable")
    run(W, V, 60)
    T.equal(V.state, "use")
    T.equal(W.said("TURN|"), nil)
    -- one that cannot be turned: the tablet is given up, nothing is left
    local W2, V2 = opened({ crooked = true })
    T.equal(V2.failed, "tablet will not turn")
    T.truthy(W2.clean())
end)

T.test("the game draws the glass a little beside: the picture is put on it once, then never moves", function()
    local W, V = opened({ beside = 0.006 })
    local q = { V.glass[1], V.glass[2], V.glass[3], V.glass[4] }
    T.near(q[1] + q[3] / 2, 0.506, 1e-6)
    run(W, V, 300)
    T.equal(V.glass, q)
end)

-- WALLS ---------------------------------------------------------------------------------------------------------
T.test("a wall ahead: the tablet comes closer and never goes through it; no room at all, no tablet", function()
    local far = {}
    for _, wall in ipairs({ 2, 0.8, 0.6, 0.5 }) do
        local W, V = opened({ wall = wall })
        T.equal(V.state, "use")
        local most = 0
        for _, s in ipairs({ { -1, -1 }, { -1, 1 }, { 1, -1 }, { 1, 1 } }) do
            local x, y = W.port.offset(s[1] * View.BODY[1], s[2] * View.BODY[2], 0)
            most = math.max(most, (x - 100) * -math.sin(0.7) + (y - 200) * math.cos(0.7))
        end
        T.truthy(most < wall)
        far[#far + 1] = most
        V:release("end")
    end
    T.truthy(far[1] > far[2] and far[2] > far[4])
    local W = world({ wall = 0.2 })
    local V = stage(W)
    local ok, why = V:start("stable")
    T.equal(ok, false)
    T.equal(why, "no room")
    T.truthy(W.clean())
    -- in the hands there is no room either 0.3 m from a wall: the steady view is taken instead
    local W3 = world({ wall = 0.45 })
    local V3 = stage(W3, hands_of(W3))
    T.equal(V3:start("immersive"), true)
    T.equal(V3.mode, "stable")
    V3:release("end")
end)

-- OPENING AND CLOSING -------------------------------------------------------------------------------------------
T.test("opening: held at once, no picture before everything is in place, open in about half a second", function()
    local W = world()
    local V = stage(W)
    V:start("stable")
    T.equal(W.frozen, true)
    T.equal(W.cam.x, W.view.x)                      -- from where the player's view was
    T.equal(W.cam.fov, 50)
    local n, shown, step = 0, 0, 0
    local last = { W.cam.x, W.cam.y, W.cam.z }
    while V.state == "open" and n < 200 do
        run(W, V, 1)
        n = n + 1
        if V.glass and V.state == "open" then shown = shown + 1 end
        local now = { W.cam.x, W.cam.y, W.cam.z }
        step = math.max(step, len(now, last))
        last = now
    end
    T.equal(V.state, "use")
    T.equal(shown, 0)
    T.truthy(n * DT < 0.55)
    T.truthy(step < 0.25)                           -- a glide, no jump
end)

T.test("closing: the player is free at once, the view goes back where it was, then everything is given back", function()
    local W, V = opened()
    W.rel = { h = 1.9, p = 0.4 }                    -- the pointer has turned the game's own view meanwhile
    V:finish("closed")
    T.equal(W.frozen, false)                        -- what the app was closed for may take him elsewhere now
    T.equal(V.glass, nil)
    T.equal(W.rel.h, 0.3)
    T.equal(W.rel.p, -0.1)
    local last
    run(W, V, 40, function() if W.cam then last = { W.cam.x, W.cam.y, W.cam.z } end end)
    T.equal(V.on, false)
    T.truthy(W.clean())
    T.truthy(len(last, { W.view.x, W.view.y, W.view.z }) < 0.2)
    T.truthy(W.said("STOP|closed") ~= nil)
    local n = #W.log
    V:finish("again")
    V:release("again")
    run(W, V, 10)
    T.equal(#W.log, n)                              -- twice does no harm
end)

T.test("closed for a move elsewhere: the way back is cut short the moment the player is gone", function()
    local W, V = opened()
    V:finish("closed")
    run(W, V, 2)
    W.at = { 100, 200, -30 }
    run(W, V, 1)
    T.equal(V.on, false)
    T.truthy(W.clean())
end)

T.test("closed while it is still opening, and opened again at once: nothing is left behind", function()
    for _, at in ipairs({ 1, 3, 10, 24, 30 }) do
        local W = world()
        local V = stage(W)
        V:start("stable")
        run(W, V, at)
        V:finish("closed")
        run(W, V, 5)
        T.equal(V:start("stable"), true)
        run(W, V, 60)
        T.equal(V.state, "use")
        V:finish("closed")
        run(W, V, 30)
        T.truthy(W.clean())
    end
end)

T.test("ten openings in a row, in each mode: the same place each time, all given back each time", function()
    for _, mode in ipairs(View.MODES) do
        local W = world()
        local V = stage(W, hands_of(W))
        local eye
        for _ = 1, 10 do
            T.equal(V:start(mode), true)
            run(W, V, 60)
            T.equal(V.state, "use")
            T.equal(W.frozen, true)
            if W.cam then
                local now = { W.cam.x, W.cam.y, W.cam.z, W.cam.pitch, W.cam.yaw }
                T.equal(now, eye or now)
                eye = now
            end
            V:finish("closed")
            run(W, V, 20)
            T.truthy(W.clean())
        end
    end
end)

T.test("a tablet that comes late is waited for; one that never comes is given up", function()
    local W = world({ late = 70 })
    local V = stage(W)
    V:start("stable")
    run(W, V, 60)
    T.equal(V.state, "open")
    T.equal(V.glass, nil)
    run(W, V, 40)
    T.equal(V.state, "use")
    local W2 = world({ late = false })
    local V2 = stage(W2)
    V2:start("stable")
    run(W2, V2, 200)
    T.equal(V2.failed, "tablet did not appear")
    T.truthy(W2.clean())
end)

-- WHAT ENDS IT --------------------------------------------------------------------------------------------------
T.test("death, a scene, another character, a save loaded, a move: the app leaves and the player is whole, in every state", function()
    local ends = {
        dead = function(W) W.signs.dead = true end,
        cutscene = function(W) W.signs.cutscene = true end,
        switch = function(W) W.signs.switch = true end,
        faded = function(W) W.signs.faded = true end,
        vehicle = function(W) W.signs.vehicle = true end,
        tumbling = function(W) W.signs.tumbling = true end,
        ["other character"] = function(W) W.id = "lucia" end,
        ["other body"] = function(W) W.model = "m2" end,
        moved = function(W) W.at = { 500, 200, 30 } end,
        ["no player"] = function(W) W.nobody = true end,
    }
    for _, mode in ipairs(View.MODES) do
        for why, act in pairs(ends) do
            for _, at in ipairs({ 5, 60 }) do
                local W = world()
                local V = stage(W, hands_of(W))
                V:start(mode)
                run(W, V, at)
                act(W)
                run(W, V, 17)
                T.equal(V.gone, why)
                T.equal(V.on, false)
                T.truthy(W.clean())
            end
        end
    end
end)

T.test("a black screen or a scene already there when the app opens is not a reason to leave", function()
    local W = world()
    W.signs.faded, W.signs.cutscene = true, true    -- as if the game answered yes all the time
    local V = stage(W)
    V:start("stable")
    run(W, V, 120)
    T.equal(V.state, "use")
end)

T.test("the tablet deleted, the view destroyed: given up, all given back; a tablet pushed aside is put back", function()
    local W, V = opened()
    W.tab = nil
    run(W, V, 60)
    T.equal(V.failed, "tablet lost")
    T.truthy(W.clean())
    local W2, V2 = opened()
    W2.cam_dead = true
    run(W2, V2, 20)
    T.equal(V2.failed, "view lost")
    T.truthy(W2.clean())
    local W3, V3 = opened()
    local x = W3.tab.x
    W3.tab.x = x + 0.04
    run(W3, V3, 20)
    T.equal(W3.tab.x, x)
    T.equal(V3.state, "use")
end)

-- FAULTS --------------------------------------------------------------------------------------------------------
-- What the wiring does with an error: Ports.tablet.update answers it with release().
local function guarded(W, V, n)
    for _ = 1, n do
        W.tick = W.tick + 1
        if not pcall(V.update, V, DT) then V:release("error") end
    end
end

T.test("an error at ANY game call of an opening, a use and a closing: the player always ends whole", function()
    for _, mode in ipairs({ "stable", "immersive" }) do
        local gate, names = 1, {}
        while gate < 4000 do
            local W = world()
            local V = stage(W, hands_of(W))
            W.gate = gate
            local ok = pcall(V.start, V, mode)
            if not ok then V:release("error") end
            guarded(W, V, 45)
            pcall(V.finish, V, "closed")
            guarded(W, V, 30)
            W.gate = nil
            guarded(W, V, 130)
            if not W.broke then break end           -- past the last call of the run: all were tried
            names[W.broke] = true
            if not W.clean() then T.fail(mode .. ": left something behind after " .. W.broke .. " (call " .. gate .. ")") end
            gate = gate + (gate < 900 and 1 or 5)
            if gate % 5 == 0 then T.wait(1) end
        end
        T.truthy(gate > 400 and names.show and names.place)      -- stable: all of the 423 calls
        -- and each call that gives something back, broken once, by name
        for _, name in ipairs({ "show", "hold", "calm", "clear", "cam_unlock", "remove", "mark" }) do
            local b = { name = name, from = 30, times = 1 }
            local W = world({ broken = b })
            local V = stage(W, hands_of(W))
            V:start(mode)
            guarded(W, V, 60)
            pcall(V.finish, V, "closed")
            guarded(W, V, 60)
            if not W.clean() then T.fail(mode .. ": left something behind after " .. name) end
            if b.times ~= 0 and not (mode == "stable" and (name == "calm" or name == "clear")) then T.fail("never broken: " .. name) end
        end
    end
end)

T.test("a call that gives back fails for a second: the others are done at once, it is asked again until it is", function()
    for _, name in ipairs({ "show", "hold", "cam_unlock", "remove", "calm" }) do
        local W, V = opened(nil, name == "show" and "stable" or "immersive", true)
        W.port[name] = (function(fn)
            local left = 60
            return function(...)
                left = left - 1
                if left > 0 then error("busy") end
                return fn(...)
            end
        end)(W.port[name])
        V:release("test")
        T.equal(V.on, false)
        if name ~= "show" then T.equal(W.drawn, true) end
        if name ~= "hold" then T.equal(W.frozen, false) end
        T.truthy(W.mark ~= nil)                     -- still written on disk, should the script end now
        run(W, V, 130)
        T.truthy(W.clean())
        T.truthy(W.said("OWED|" ) ~= nil)
        T.truthy(W.said("OWED|all given back") ~= nil)
    end
end)

T.test("the game refuses to hold the player, to give the view, to make the tablet: not started, nothing changed", function()
    for name, why in pairs({ cam_lock = "no view", make = "no tablet" }) do
        local W = world({ deny = { [name] = true } })
        local V = stage(W)
        local ok, no = V:start("stable")
        T.equal(ok, false)
        T.equal(no, why)
        T.equal(V.on, false)
        T.truthy(W.clean())
    end
end)

-- IN THE HANDS --------------------------------------------------------------------------------------------------
T.test("immersive: the character is drawn once the view is there, the hands are worked; hands that fail hide him", function()
    local W, V, H = opened(nil, "immersive", true)
    T.equal(V.state, "use")
    T.equal(W.drawn, true)
    T.equal(W.calm, true)
    T.equal(H.on, true)
    T.truthy(H.updates > 5)
    T.truthy(W.said("CLEAR|nothing before the eye") ~= nil)
    H.why = "arm not found"
    run(W, V, 2)
    T.equal(W.drawn, false)
    T.equal(H.on, false)
    T.equal(W.posed, false)
    T.equal(V.state, "use")                         -- the app goes on
    V:finish("closed")
    run(W, V, 30)
    T.truthy(W.clean())
    local W2, V2, H2 = opened(nil, "immersive", true)
    H2.raise = true
    run(W2, V2, 2)
    T.equal(W2.drawn, false)
    T.equal(V2.state, "use")
end)

T.test("immersive: only a part of the body before the eye, over the glass, keeps the character from being drawn", function()
    local function drawn(o)
        local W = world(o)
        local V = stage(W, hands_of(W))
        W.frame = View.frame(W.at, W.h, View.held())
        V:start("immersive")
        run(W, V, 60)
        T.equal(V.state, "use")
        return W.drawn, W
    end
    local on, W = drawn({ near_bone = 0.09 })
    T.equal(on, false)
    T.truthy(W.said("CLEAR|in the way") ~= nil)
    T.equal((drawn({ near_bone = 0.20 })), false)
    -- the jaw and the neck: 2 to 12 cm from the eye, but behind it (measured in game)
    T.equal((drawn({ near_bone = -0.021 })), true)
    T.equal((drawn({ near_bone = -0.119 })), true)
    T.equal((drawn({ near_bone = 0.036, side_bone = -0.108 })), true)      -- nearer than anything is drawn
    T.equal((drawn({ near_bone = 0.09, side_bone = 0.30 })), true)         -- far beside the picture
    T.equal((drawn({ near_bone = 0.45 })), true)                           -- behind the tablet
end)

-- THE MEASURE ---------------------------------------------------------------------------------------------------
T.test("the measure: silent unless asked for, at most a line every five seconds, and it sees what moves", function()
    local W, V = opened()
    run(W, V, 600)
    T.equal(W.said("DRIFT|"), nil)
    V.debug = true
    run(W, V, 31 * 60)
    local line = W.said("DRIFT|window|30 s|camera 0.00 mm 0.000 deg|tablet 0.00 mm 0.000 deg|corners 0.00 px|player 0.00 mm 0.000 deg")
    T.truthy(line ~= nil)
    local n = 0
    for _, l in ipairs(W.log) do
        if string.find(l, "DRIFT|", 1, true) then n = n + 1 T.truthy(#l < 256) end
    end
    T.truthy(n <= 7)
    W.cam.x = W.cam.x + 0.002                       -- two millimetres
    run(W, V, 5)
    local d = V:drift()
    T.near(d.cam, 2, 0.01)
    T.truthy(d.px > 2 and d.px < 12)
    T.equal(d.tab, 0)
end)

-- THROUGH VCL'S OWN WIRING --------------------------------------------------------------------------------------
local function wired(W, store, over)
    local view = { locks = 0, unlocks = 0, at = { 1, 2, 3, -0.1, 0.5 }, field = 50 }
    function view.camera() return view.at[1], view.at[2], view.at[3], view.at[4], view.at[5] end
    function view.fov() return view.field end
    function view.view_lock(o) view.locks = view.locks + 1 view.asked = o return true end
    function view.view_pose(x, y, z, pitch, roll, yaw) view.posed = { x, y, z, pitch, roll, yaw } end
    function view.view_unlock() view.unlocks = view.unlocks + 1 end
    if over then for k, v in pairs(over) do W.port[k] = v end end
    W.port.mark = nil                               -- the wiring keeps it with the settings
    local P = Ports.tablet(view, {
        game = W.port, log = function(s) table.insert(W.log, s) end,
        prefs = { get = function(k) return store[k] end, set = function(k, v) store[k] = v end },
        mode = function() return store.mode end,
    })
    return P, view
end
local function drive(W, P, n)
    for i = 1, n do
        W.tick = W.tick + 1
        P.update(DT)
        if i % 30 == 0 then T.wait(1) end
    end
end

T.test("wiring: the steady tablet unless told otherwise, the pointer uses its view, the app is drawn on its glass", function()
    local store, W = {}, world()
    local P, view = wired(W, store)
    local surface = P.attach("screen", 690, 1206)
    T.equal(P.mode(), "tablet")
    T.equal(P.shown(), false)                       -- nothing to click before it is up
    T.truthy(store.held ~= nil)
    T.equal(P.lock(), true)
    T.equal(view.locks, 0)
    drive(W, P, 60)
    T.equal(P.shown(), true)
    T.equal(P.rig.mode, "stable")
    local drawn = 0
    P.paint(surface, function(w, h) drawn = drawn + 1 T.truthy(w > 0 and h > 0) end)
    T.equal(drawn, 1)
    P.unlock()                                      -- the pointer goes: the tablet keeps its view
    T.truthy(W.cam ~= nil)
    P.detach(surface)
    drive(W, P, 30)
    T.equal(P.mode(), "screen")
    T.equal(store.held, nil)
    T.truthy(W.clean())
    T.equal(W.said("ERROR"), nil)
end)

T.test("wiring: every arrow has a letter beside it, for the keyboards of both kinds", function()
    -- Measured in game on 26 Dec 2026: the right and the down arrow open menus of the game when held 0.25 s, and no
    -- control action switches that off. The letters open nothing.
    local K = Ports.APP_KEYS
    local function has(button, letter)
        for _, vk in ipairs(K[button] or {}) do if vk == string.byte(letter) then return true end end
        return false
    end
    for button, letters in pairs({ up = "WZ", down = "S", left = "AQ", right = "D" }) do
        for i = 1, #letters do T.truthy(has(button, string.sub(letters, i, i))) end
    end
    local owner = {}
    for button, list in pairs(K) do
        for _, vk in ipairs(list) do
            T.equal(owner[vk], nil)                 -- one key, one meaning
            owner[vk] = button
        end
    end
end)

T.test("wiring: a tablet that breaks is put away and the app goes on flat, with the pointer and the player's own view", function()
    local store, W = {}, world({ broken = { name = "there", from = 70 } })
    local P, view = wired(W, store)
    local surface = P.attach("screen", 690, 1206)
    T.equal(P.lock(), true)
    drive(W, P, 60)
    P.unlock()
    view.at = { 9, 9, 9, -1.2, 2 }                  -- from now on the camera on screen is the tablet's
    drive(W, P, 60)
    T.truthy(W.said("VCL|TABLET|ERROR") ~= nil)
    T.truthy(W.said("VCL|TABLET|FALLBACK|screen") ~= nil)
    T.equal(P.valid(), true)
    T.equal(P.mode(), "screen")
    T.equal(P.lock(), true)
    T.truthy(W.clean())
    T.equal(view.locks, 1)
    T.equal(view.asked.fov, 50)
    T.equal(view.posed[1], 1)                       -- from where his view was when the app was opened
    T.equal(view.posed[4], -0.1)
    local drawn = 0
    P.paint(surface, function() drawn = drawn + 1 end)
    T.equal(drawn, 1)
    P.detach(surface)
    T.equal(view.unlocks, 1)
end)

T.test("wiring: a tablet that never comes: flat on the screen, the player still held, still watched", function()
    local store, W = {}, world({ late = false })
    local P = wired(W, store)
    P.attach("screen", 690, 1206)
    drive(W, P, 200)
    T.truthy(W.said("FALLBACK|screen") ~= nil)
    T.equal(P.rig.mode, "overlay")
    T.equal(W.frozen, true)
    T.equal(W.drawn, true)
    T.equal(P.shown(), true)
    W.signs.dead = true
    drive(W, P, 17)
    T.equal(P.valid(), false)                       -- the app closes
    T.equal(W.frozen, false)
end)

T.test("wiring: in a vehicle or with nobody to hold, the app is drawn flat and nothing is touched", function()
    local store, W = {}, world({ unusable = "vehicle" })
    local P = wired(W, store)
    P.attach("screen", 690, 1206)
    drive(W, P, 60)
    T.equal(P.mode(), "screen")
    T.equal(P.shown(), true)
    T.equal(W.calls.hold, nil)
    T.truthy(W.said("SKIP|vehicle") ~= nil)
end)

T.test("wiring: the mode kept by the player is used; hands without the pose service become the steady view", function()
    for mode, got in pairs({ immersive = "immersive", stable = "stable", overlay = "overlay", nonsense = "stable" }) do
        local W = world()
        local P = wired(W, { mode = mode })
        P.attach("screen", 690, 1206)
        T.equal(P.rig.mode, got)
        P.release("end")
    end
    local W = world({ no_pose = true })
    local P = wired(W, { mode = "immersive" })
    P.attach("screen", 690, 1206)
    T.equal(P.rig.mode, "stable")
    P.release("end")
    T.truthy(W.clean())
end)

T.test("wiring: Esc and the pad's menu button close the app; so does a script that asks for it", function()
    for _, how in ipairs({ "ESC", "START", "event" }) do
        local W = world()
        local P = wired(W, {})
        P.attach("screen", 690, 1206)
        drive(W, P, 5)
        if how == "ESC" then T.hold("ESC") elseif how == "START" then T.pad_hold("START") else vise.events.emit("vcl.tablet", { close = true }) end
        T.wait(20)
        for _ = 1, 3 do drive(W, P, 1) T.wait(17) end
        T.release("ESC")
        T.pad_release("START")
        T.equal(P.valid(), false)
        P.release("end")
        T.truthy(W.clean())
        T.wait(40)
    end
end)

local BLOCK = "PAD::DISABLE_CONTROL_ACTION"
-- Whether this tick switched the game's actions off.
local function off_now(P)
    local was, n = P.block, 0
    P.block = function() n = n + 1 end
    P.update(DT)
    P.block = was
    return n > 0
end

T.test("a click or a key still down at the closing: the game's actions stay off until it is up, two seconds at most", function()
    local W = world()
    local P = wired(W, {})
    P.attach("screen", 690, 1206)
    drive(W, P, 60)
    T.hold("LMB")
    T.wait(20)
    P.detach({})
    for _ = 1, 60 do T.equal(off_now(P), true) end  -- one second, the button still down
    T.release("LMB")
    T.wait(20)
    T.equal(off_now(P), true)                       -- up: a moment more, the game must not see the end of it
    for _ = 1, 6 do P.update(DT) end
    T.equal(off_now(P), false)
    T.truthy(W.clean())
    -- a key that never comes up
    P.attach("screen", 690, 1206)
    drive(W, P, 60)
    T.hold("BACKSPACE")
    T.wait(20)
    P.detach({})
    for _ = 1, 110 do P.update(DT) end
    T.equal(off_now(P), true)
    for _ = 1, 15 do P.update(DT) end
    T.equal(off_now(P), false)
    -- a key pressed after the closing is the player's own: it holds nothing back
    T.release("BACKSPACE")
    T.wait(20)
    P.attach("screen", 690, 1206)
    drive(W, P, 60)
    P.detach({})
    T.hold("W")
    T.wait(20)
    for _ = 1, 25 do P.update(DT) end
    T.equal(off_now(P), false)
    T.release("W")
end)

T.test("what is switched off meanwhile: attack, aim, moves, phone, wheels, character, interact, and the pause menu", function()
    local W = world()
    local P = wired(W, {})
    T.reset()
    P.block()
    T.truthy(T.call_count(BLOCK) > 0)
    local all = {}
    for _, id in ipairs(Ports.GAME_ACTIONS) do all[id] = true end
    for _, id in ipairs({ 0x4CF871D0, 0x07CE1E61, 0xF84FA74F, 0xB2F377E8, 0x4D8FB4C1, 0xFDA83190, 0x8FFC75D6, 0xD9D0E1C0, 0x972F8D1E, 0xAC4BD4F1, 0xF6BB7378 }) do
        T.truthy(all[id])
    end
    local pause = vise.joaat("INPUT_FRONTEND_PAUSE")
    local seen = false
    for _, c in ipairs(T.calls(BLOCK, "i32,u32,b")) do if c[2] == pause then seen = true end end
    T.truthy(seen)
end)

-- Seen in game on 28 December 2026: the down arrow of the app showed the health bars and the money behind the tablet.
T.test("the arrows of the app: what they do in the game is off in the three groups with all that shares their key, every tick", function()
    local W = world()
    local P = wired(W, {})
    for _ = 1, 2 do
        T.reset()
        P.block()
        local last = {}
        for _, c in ipairs(T.calls(BLOCK, "i32,u32,b")) do last[c[1] .. ":" .. c[2]] = c[3] end
        for _, name in ipairs({ "DROP_WEAPON", "FRONTEND_DOWN", "PLAYER_MENU", "QUICK_USE_ITEM", "CONTEXT", "TALK", "PHONE" }) do
            local h = vise.joaat("INPUT_" .. name)
            if h < 0 then h += 4294967296 end
            for pad = 0, 2 do T.equal(last[pad .. ":" .. h], true, name .. " in group " .. pad) end
        end
    end
end)

T.test("the main handler stops for good while the app is open: the other one gives everything back", function()
    local store, W = {}, world()
    local P = wired(W, store)
    P.attach("screen", 690, 1206)
    for _ = 1, 60 do drive(W, P, 1) P.guard() end
    T.equal(W.frozen, true)
    for _ = 1, 20 do P.guard() end
    T.equal(W.frozen, true)                         -- a hiccup is not an end
    for _ = 1, 15 do P.guard() end
    T.truthy(W.clean())
    T.equal(store.held, nil)
    T.truthy(W.said("GUARD|") ~= nil)
end)

T.test("a script that ended without its clean-up: at the next start the player is given back, once", function()
    local store, W = { held = { x = 1, y = 2, z = 3 } }, world()
    local n, ready = 0, false
    local P = wired(W, store, { recover = function(m)
        n = n + 1
        T.equal(m.x, 1)
        return ready
    end })
    drive(W, P, 5)
    T.equal(n, 5)                                   -- the game is not there yet: asked again
    T.truthy(store.held ~= nil)
    ready = true
    drive(W, P, 5)
    T.equal(n, 6)
    T.equal(store.held, nil)
end)

-- THE GAME'S SIDE, on the fake game ------------------------------------------------------------------------------
local PORT = require("vcl_tablet_port")
local function last(name, sig)
    local c = T.calls(name, sig)
    return c[#c]
end

T.test("the game's side: what was done to a character is undone on THAT one, and only there", function()
    T.reset()
    T.fake("PLAYER::PLAYER_PED_ID", "h", 7)
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", true)
    T.fake("ENTITY::IS_ENTITY_VISIBLE", "b", true)
    local G = PORT.new(Ports.props(), {})
    T.equal(G.hold(true), true)
    T.equal(G.show(false), true)
    T.equal(G.calm(true), true)
    T.fake("PLAYER::PLAYER_PED_ID", "h", 8)         -- the player is somebody else now
    T.equal(G.show(true), true)
    T.equal(G.hold(false), true)
    T.equal(G.calm(false), true)
    T.equal(last("ENTITY::SET_ENTITY_VISIBLE", "h,b"), { 7, true })
    T.equal(last("ENTITY::FREEZE_ENTITY_POSITION", "h,b"), { 7, false })
    T.equal(last("PED::SET_PED_CAN_HEAD_IK", "h,b"), { 7, true })
    -- done once: asked again, nothing more happens
    local n = T.call_count("ENTITY::SET_ENTITY_VISIBLE")
    G.show(true)
    T.equal(T.call_count("ENTITY::SET_ENTITY_VISIBLE"), n)
    -- a character that is gone needs nothing
    G.hold(true)
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", false)
    n = T.call_count("ENTITY::FREEZE_ENTITY_POSITION")
    T.equal(G.hold(false), true)
    T.equal(T.call_count("ENTITY::FREEZE_ENTITY_POSITION"), n)
end)

T.test("the game's side: a character the game was hiding already stays hidden at the end", function()
    T.reset()
    T.fake("PLAYER::PLAYER_PED_ID", "h", 7)
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", true)
    T.fake("ENTITY::IS_ENTITY_VISIBLE", "b", false)
    local G = PORT.new(Ports.props(), {})
    G.show(false)
    T.equal(G.show(true), true)
    T.equal(last("ENTITY::SET_ENTITY_VISIBLE", "h,b"), { 7, false })
end)

T.test("the game's side: a former run left the player hidden and held: he is given back whole", function()
    T.reset()
    T.fake("PLAYER::PLAYER_PED_ID", "h", 7)
    local G = PORT.new(Ports.props(), {})
    T.equal(G.recover({ x = 1, y = 2, z = 3 }), true)
    T.equal(last("ENTITY::SET_ENTITY_VISIBLE", "h,b"), { 7, true })
    T.equal(last("ENTITY::FREEZE_ENTITY_POSITION", "h,b"), { 7, false })
    T.unfake("PLAYER::PLAYER_PED_ID")
    T.equal(G.recover({ x = 1, y = 2, z = 3 }), false)
end)

T.test("the game's side, whole, through the wiring: a tablet the game puts anywhere is given up and all calls are paired", function()
    T.reset()
    T.fake("PLAYER::PLAYER_PED_ID", "h", 7)
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", true)
    T.fake("ENTITY::IS_ENTITY_VISIBLE", "b", true)
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", 100, 200, 30)
    T.fake("STREAMING::IS_MODEL_VALID", "b", true)
    T.fake("STREAMING::_IS_THIS_MODEL_AN_OBJECT", "b", true)
    T.fake("VISE::_CREATE_OBJECT", "i32", 1)
    T.fake("CAMERA::CREATE_CAMERA_WITH_PARAMS", "i32", 5)
    T.fake("CAMERA::DOES_CAM_EXIST", "b", true)
    T.fake("CAMERA::GET_FINAL_RENDERED_CAM_COORD", "v3", 100, 197, 31)
    T.fake("CAMERA::GET_FINAL_RENDERED_CAM_FOV", "f32", 50)
    local store, log = {}, {}
    local P = Ports.tablet(Ports.props(), { log = function(s) log[#log + 1] = s end,
        prefs = { get = function(k) return store[k] end, set = function(k, v) store[k] = v end } })
    P.attach("screen", 690, 1206)
    T.equal(P.rig.state, "open")
    T.equal(last("ENTITY::FREEZE_ENTITY_POSITION", "h,b"), { 7, true })
    for i = 1, 60 do P.update(DT) if i % 10 == 0 then T.wait(1) end end
    T.equal(last("ENTITY::SET_ENTITY_VISIBLE", "h,b"), { 7, false })
    T.equal(T.call_count("CAMERA::SET_CAM_NEAR_CLIP") > 0, true)
    P.release("test")
    T.equal(last("ENTITY::SET_ENTITY_VISIBLE", "h,b"), { 7, true })
    T.equal(last("ENTITY::FREEZE_ENTITY_POSITION", "h,b"), { 7, false })
    T.equal(T.call_count("CAMERA::DESTROY_CAM"), 1)
    T.equal(store.held, nil)
    for _, l in ipairs(log) do T.equal(string.find(l, "ERROR", 1, true), nil) end
    T.reset()
end)

T.test("wiring: a tablet that breaks while the mouse is in use: the player's own view is frozen in its place", function()
    local W = world({ broken = { name = "there", from = 70 } })
    local P, view = wired(W, {})
    P.attach("screen", 690, 1206)
    T.equal(P.lock(), true)                         -- the pointer is taken and never given back in between
    drive(W, P, 120)
    T.equal(P.mode(), "screen")
    T.equal(view.locks, 1)
    P.unlock()
    T.equal(view.unlocks, 1)
    drive(W, P, 10)
    T.equal(view.locks, 1)
    P.detach("screen")
    T.truthy(W.clean())
end)

T.test("wiring: a tablet that breaks without the mouse: the player's view is left alone", function()
    local W = world({ broken = { name = "there", from = 70 } })
    local P, view = wired(W, {})
    P.attach("screen", 690, 1206)
    P.lock()
    P.unlock()
    drive(W, P, 120)
    T.equal(P.mode(), "screen")
    T.equal(view.locks, 0)
    P.detach("screen")
end)

T.test("wiring: the flat app is watched too: after an error, and in a vehicle", function()
    for name, opts in pairs({ error = { broken = { name = "there", from = 70 } }, vehicle = { unusable = "vehicle" } }) do
        for _, sign in ipairs({ "dead", "cutscene", "switch" }) do
            local W = world(opts)
            if name == "vehicle" then W.signs.vehicle = true end
            local P = wired(W, {})
            P.attach("screen", 690, 1206)
            drive(W, P, 120)
            T.equal(P.mode(), "screen")
            T.equal(P.valid(), true)
            W.signs[sign] = true
            drive(W, P, 20)
            T.equal(P.valid(), false)
            P.detach("screen")
            drive(W, P, 30)
            T.truthy(W.clean())
        end
    end
end)

T.test("the game's side: after a reload, only a tablet of the app's own is removed, and one that comes late is as well", function()
    local objects, gone = {}, {}
    local function near(model, x, y, z, r)
        for id, o in pairs(objects) do
            if math.sqrt((o[1] - x) ^ 2 + (o[2] - y) ^ 2 + (o[3] - z) ^ 2) <= r then return id end
        end
        return nil
    end
    local view = { find = near, delete = function(e) gone[#gone + 1] = e objects[e] = nil end,
        exists = function(e) return objects[e] ~= nil end }
    T.reset()
    T.fake("PLAYER::PLAYER_PED_ID", "h", 7)
    objects[1] = { 10.9, 20, 30.2 }                 -- a tablet of the furniture, on the desk beside him
    local G = PORT.new(view, {})
    T.equal(G.recover({ x = 10, y = 20, z = 30, tab = { 10, 20.3, 30.6 } }), true)
    T.equal(#gone, 0)
    objects[2] = { 10, 20.3, 30.4 }                 -- the one that was still on its way, where it was asked for
    for _ = 1, 10 do G.sweep(0.1) end
    T.equal(gone, { 2 })
    for _ = 1, 300 do G.sweep(0.1) end
    T.equal(gone, { 2 })
    T.truthy(objects[1] ~= nil)
    T.reset()
end)

T.test("where the tablet stands is kept with the mark, unless another one lay there already", function()
    for _, crowded in ipairs({ false, true }) do
        local W, marks = world(), {}
        W.port.crowded = function() return crowded end
        W.port.mark = function(x, y, z, tab) marks[#marks + 1] = { x, tab } return true end
        local V = View.new(W.port, {})
        V:start("stable")
        T.equal(marks[1][1], 100)
        T.equal(marks[#marks][2] ~= nil, not crowded)
        V:release("end")
        T.equal(marks[#marks][1], nil)
    end
end)
