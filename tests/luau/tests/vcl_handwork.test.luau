-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The work done by hand, with a made-up game: a character, poses it takes or not, a tool that comes late, and calls that
-- fail when asked to. What must always hold: he is given back, with nothing in his hand and no pose.
local T = require("vise_test")
local W = require("vcl_handwork")
local Port = require("vcl_handwork_port")

-- opts: takes(name) -> the game knows this pose ; loads (seconds for the clips, nil: never) ; brings (seconds for a tool)
local function world(opts)
    opts = opts or {}
    local w = { x = 0, y = 0, z = 11, h = 0, who = "jason", hp = 200, well = true, t = 0, broken = {}, calls = {}, lines = {}, said = {}, down = {},
        started = {}, begun = 0, finished = 0, stops = {}, tools = 0 }
    local P = {}
    w.port = P
    local function call(name)
        w.calls[name] = (w.calls[name] or 0) + 1
        if w.broken[name] or w.broken.all then error("the game refused " .. name) end
    end
    function P.where() call("where") if w.nobody then return nil end return w.x, w.y, w.z, w.h, w.who end
    function P.turn(h) call("turn") w.h = h end
    function P.well() call("well") return w.well end
    function P.health() call("health") return w.hp end
    function P.pressed() call("pressed") return w.e == true end
    function P.cancel() call("cancel") return w.back == true end
    function P.moving() call("moving") return w.walk == true end
    function P.fits(way) call("fits") return not (way.jason or way.lucia) or (w.who == "jason") == (way.jason == true) end
    function P.ready() call("ready") return opts.loads ~= nil and w.t >= opts.loads end
    function P.start(way, clip, h)
        table.insert(w.started, clip or way.name)
        w.half = w.broken.start                 -- the game did it, and the call failed all the same
        if not opts.takes or opts.takes(way.name) then w.pose = clip or way.name else w.pose = nil end
        call("start")
        return true
    end
    function P.playing() call("playing") return w.pose ~= nil end
    function P.stop(hard)
        call("stop")
        w.stopped = hard and "hard" or "soft"
        if hard or not opts.slow then w.pose = nil end
        return true
    end
    function P.tool(model) call("tool") w.tools += 1 w.model, w.comes = model, w.t + (opts.brings or 0.1) return not opts.no_tool end
    function P.grip(g) call("grip") w.gripped = g if w.comes and w.t >= w.comes then w.hand = w.model return true end return nil end
    function P.stand(x, y, z, h) call("stand")
        w.jump = math.max(w.jump or 0, math.sqrt((x - w.x) ^ 2 + (y - w.y) ^ 2))
        w.spin = math.max(w.spin or 0, math.abs((h - w.h + math.pi) % (2 * math.pi) - math.pi))
        w.x, w.y, w.h, w.steps = x, y, h, (w.steps or 0) + 1 end
    function P.pole(x, y, h) call("pole") w.pole = { x, y, h } end
    function P.drop() call("drop") w.hand, w.comes = nil, nil return true end
    function P.sweep() call("sweep") end
    function P.ray(...) call("ray") if type(w.wall) == "function" then return w.wall(...) end return w.wall end
    w.hand_ = W.new({ port = P, hint = function(t) w.hint = t end, say = function(t) table.insert(w.said, t) end, log = function(s) table.insert(w.lines, s) end,
        busy = function() call("busy") return w.busy == true end, taken = function() return w.taken == true end })
    function w.task(more)
        local t = { key = "a", id = "home", kind = "repair", title = "Repair: tap", x = 0, y = 1, z = 10.5, reach = 1.6, seconds = 4, anim = "hands", tool = "hands",
            begin = function() w.begun += 1 return true end, finish = function() w.finished += 1 end, stop = function(share) table.insert(w.stops, share) end }
        for k, v in pairs(more or {}) do t[k] = v end
        w.hand_:tasks({ t })
        return t
    end
    function w.run(seconds)
        for i = 1, math.floor(seconds / 0.05 + 0.5) do
            if i % 60 == 0 then T.wait(1) end
            w.t += 0.05
            w.hand_:step(0.05)
            w.e, w.back = false, false
        end
    end
    -- A long moment where nothing is looked at: one step a second.
    function w.rest(seconds) for _ = 1, seconds do w.t += 1 w.hand_:step(1) end end
    function w.press() w.e = true w.run(0.05) end
    function w.has(text) for _, s in ipairs(w.lines) do if s:find(text, 1, true) then return true end end return false end
    function w.free(why)
        T.equal(w.hand_:active(), false, why)
        T.equal(w.pose, nil, (why or "") .. ": no pose")
        T.equal(w.hand, nil, (why or "") .. ": nothing in his hand")
        T.equal(w.hand_:bar(), nil, why)
    end
    return w
end

T.test("near the thing the work is offered; E does it, a bar fills, and it is done once", function()
    local w = world()
    w.task()
    w.y = -2
    w.run(0.2)
    T.equal(w.hint, nil, "too far")
    w.y = 0
    w.run(0.1)
    T.equal(w.hint, "E - Repair: tap")
    T.truthy(w.hand_:offering() and not w.hand_:active())
    w.press()
    T.equal(w.begun, 1)
    T.equal(w.hint, "Backspace - Stop")
    w.run(2.15)                                    -- the step to it first
    T.near(w.hand_:bar().share, 0.5, 0.03)
    T.equal(w.pose, "stand_inspect")
    T.equal(w.hand, "prop_am_tool_screwdriver_01a")
    w.run(2.6)
    T.equal(w.finished, 1)
    T.equal(#w.stops, 0)
    w.free()
    w.run(1)
    T.equal(w.hint, nil, "not offered again before the caller says so")
    w.task({ key = "b" })
    w.run(0.1)
    T.equal(w.hint, "E - Repair: tap")
end)

T.test("he turns to the thing, or to the wall; the same floor only; nothing through a partition", function()
    local w = world()
    w.task({ x = 1, y = 0 })
    w.run(0.1)
    w.press()
    T.truthy(w.h > -0.5, "not at once")
    w.run(0.5)
    T.near(math.sin(w.h), -1, 1e-6, "to his right")
    w = world()
    w.task({ z = 14 })
    w.run(0.1)
    T.equal(w.hint, nil, "upstairs")
    w.task({ z = 14, any_height = true })
    w.run(0.1)
    T.truthy(w.hint)
    w.task({ y = 1.5 })
    w.wall = 0.5
    w.run(0.1)
    T.equal(w.hint, nil, "behind a wall")
    -- A wall ten metres long: offered all along it, from near only, and looked at straight.
    w.task({ kind = "paint", anim = "paint", x = 0, y = 2, z = 11.2, reach = 2.4,
        stand = { x = 0, y = 1.3, z = 10, h = 0.25, x1 = -4.6, y1 = 1.3, x2 = 4.6, y2 = 1.3, reach = 1 } })
    for _, p in ipairs({ { 0, 0.5, true }, { -4, 1.6, true }, { 5.2, 1, true }, { 0, 0, false }, { 7, 1.3, false } }) do
        w.x, w.y = p[1], p[2]
        w.run(0.1)
        T.equal(w.hint ~= nil, p[3], p[1] .. ", " .. p[2])
    end
    w.x, w.y = -4, 1
    w.run(0.1)
    w.press()
    w.run(0.5)
    T.near(w.h, 0.25, 1e-9)
end)

T.test("of two walls in a corner, the one he looks at", function()
    local w = world()
    local function wall(key, x, y) return { key = key, title = key, x = x, y = y, z = 11, seconds = 4, reach = 2 } end
    w.hand_:tasks({ wall("north", 0, 1), wall("east", 1, 0) })
    w.run(0.1)
    T.equal(w.hint, "E - north")
    w.h = -math.pi / 2
    w.run(0.1)
    T.equal(w.hint, "E - east")
end)

T.test("materials refused: he is told, and nothing begins", function()
    local w = world()
    w.task({ begin = function() return false, "Not enough money." end })
    w.run(0.1)
    w.press()
    T.equal(w.said[1], "Not enough money.")
    w.free()
    w.task({ begin = function() error("bank") end })
    w.run(1)
    w.press()
    T.equal(w.said[2], "This cannot be done right now. Try again in a moment.")
    w.free()
    T.equal(#w.stops, 0)
end)

T.test("whatever stops the work gives him back, once, and says how far it went", function()
    local cases = {
        Backspace = function(w) w.back = true end, step = function(w) w.walk = true end, away = function(w) w.x = 3 end,
        teleport = function(w) w.z = 500 end, hurt = function(w) w.hp = 150 end, car = function(w) w.well = false end,
        menu = function(w) w.busy = true end, nobody = function(w) w.nobody = true end, other = function(w) w.who = "lucia" end,
        gone = function(w) w.hand_:tasks({}) end, unload = function(w) w.unloaded = w.hand_:unload() end,
    }
    for name, stop in pairs(cases) do
        for _, slow in ipairs({ false, true }) do
            local w = world({ slow = slow })
            w.task()
            w.run(0.1)
            w.press()
            w.run(2)
            T.truthy(w.pose and w.hand, name)
            stop(w)
            w.run(0.05)
            T.equal(w.hand_:bar(), nil, name .. ": over at once")
            if name == "unload" then
                T.equal(w.unloaded, true)
                w.free(name .. " at once")
            end
            w.run(1.5)
            w.free(name)
            T.equal(#w.stops, 1, name)
            T.near(w.stops[1], 0.5, 0.05, name)
            T.equal(w.finished, 0, name)
            T.equal(w.begun, 1, name)
        end
    end
end)

T.test("the key he was walking with counts once let go, or when he holds it on purpose", function()
    local w = world()
    w.task()
    w.run(0.1)
    w.walk = true
    w.press()
    w.run(0.5)
    T.truthy(w.hand_:bar())
    w.run(0.7)
    T.equal(w.hand_:bar(), nil)
    T.equal(#w.stops, 1)
end)

T.test("left half done, it goes on from there; the caller's own count comes first", function()
    local w = world()
    w.task()
    w.run(0.1)
    w.press()
    w.run(2)
    w.back = true
    w.run(1.5)
    w.press()
    T.near(w.hand_:bar().share, w.stops[1], 0.03)
    w.back = true
    w.run(1.5)
    w.task({ share = 0.9 })
    w.press()
    T.near(w.hand_:bar().share, 0.9, 0.03)
    w.run(1)
    T.equal(w.finished, 1)
    w.task()
    w.run(1)
    w.press()
    T.truthy(w.hand_:bar().share < 0.05, "a new one begins at the start")
end)

T.test("the poses are tried in order, those refused are not tried again, and without any the work is done all the same", function()
    local w = world({ takes = function(n) return n == "prop_generator_repair" end })
    w.task({ seconds = 6 })
    w.run(0.1)
    w.press()
    w.run(4)
    T.equal(w.pose, "prop_generator_repair")
    T.equal(table.concat(w.started, " "), "stand_inspect squat_browse_toolbox prop_generator_repair")
    w.back = true
    w.run(1)
    w.press()
    T.equal(w.started[4], "prop_generator_repair", "straight to the one that works")
    w = world({ takes = function() return false end, no_tool = true })
    w.task({ seconds = 6 })
    w.run(0.1)
    w.press()
    w.run(6.2)
    T.equal(w.finished, 1)
    w.free()
    T.truthy(w.has("STILL|hands"))
    for _, anim in ipairs({ "talk", "unknown" }) do
        w = world()
        w.task({ anim = anim, tool = anim })
        w.run(0.1)
        w.press()
        w.run(4.2)
        T.equal(w.finished, 1, anim)
        T.equal(#w.started, 0)
        T.equal(w.tools, 0)
    end
end)

T.test("painting: the three strokes one after the other with the roller; without them the window pose, without it still", function()
    local w = world({ loads = 0.5 })
    w.task({ anim = "paint", tool = "paint", seconds = 9 })
    w.run(0.1)
    w.press()
    w.run(7)
    local a, b, c = unpack(W.ANIMS.paint[1].clips)
    T.equal(table.concat(w.started, " "), table.concat({ a, b, c, a, b }, " "))
    T.equal(w.tools, 0, "no wall told: no long roller")
    w.back = true
    w.run(1)
    w.free()
    -- Lucia: the same strokes.
    w = world({ loads = 0 })
    w.who = "lucia"
    w.task({ anim = "paint", tool = "paint", seconds = 9 })
    w.run(0.1)
    w.press()
    w.run(3)
    T.equal(w.started[1], a) T.equal(w.started[2], b)
    w.back = true
    w.run(1)
    w.free("lucia")
    -- A set of clips that never loads: the window pose, with its own cloth.
    for _, who in ipairs({ "lucia", "jason" }) do
        w = world()
        w.who = who
        w.task({ anim = "paint", tool = "paint", seconds = 6 })
        w.run(0.1)
        w.press()
        w.run(3)
        T.equal(w.pose, "stand_clean_window", who)
        T.equal(w.tools, 0, "the game brings its own")
        w.run(4)
        T.equal(w.finished, 1)
        w.free(who)
    end
    -- Loaded but never played: refused, then the next.
    w = world({ loads = 0, takes = function(n) return n == "stand_clean_window" end })
    w.task({ anim = "paint", seconds = 8 })
    w.run(0.1)
    w.press()
    w.run(4)
    T.equal(w.pose, "stand_clean_window")
end)

local WALL = { x = 0, y = 2, z = 10.5, h = 0, anim = "paint", seconds = 9, stand = { x = 0, y = 1.15, z = 11, h = 0, x1 = -2, y1 = 1.15, x2 = 2, y2 = 1.15, reach = 1 } }
T.test("before a wall he goes to the line one works from, then the long roller is on the wall; never through anything", function()
    -- too near, and beside the middle: straight back
    local w = world({ loads = 0 })
    w.x, w.y = 1, 1.8
    w.task(WALL)
    w.run(0.1)
    w.press()
    w.run(0.2)
    T.truthy(w.y < 1.8 and w.y > 1.15, "on his way")
    T.equal(#w.started, 0, "no pose yet")
    w.run(1)
    T.near(w.y, 1.15, 1e-6)
    T.near(w.x, 1, 1e-6)
    T.equal(w.hand, "prop_am_tool_paintroller_02a")
    T.near(w.pole[1], 1, 1e-6)
    T.near(w.pole[2], 2, 1e-6)
    local steps = w.steps
    w.run(9)
    T.equal(w.steps, steps, "moved no more")
    T.equal(w.finished, 1)
    w.free()
    -- something behind him: he stays, without the roller
    w = world({ loads = 0 })
    w.y, w.wall = 1.8, 0.2
    w.task(WALL)
    w.run(0.1)
    w.press()
    w.run(2)
    T.equal(w.steps, nil)
    T.equal(w.tools, 0)
    T.truthy(w.pose ~= nil)
    w.run(8)
    T.equal(w.finished, 1)
    w.free()
end)

T.test("the long roller: its handle in both hands, its head flat on the wall", function()
    for _, c in ipairs({ { -0.8, 0.44, 0.4, 0 }, { 0.3, 0.5, 0.8, 1.1 }, { 0.1, 0.9, -0.3, -2.4 }, { 0, 1, 0, 0.5 } }) do
        local h, n = c[4], math.sqrt(c[1] ^ 2 + c[2] ^ 2 + c[3] ^ 2)
        local fx, fy = -math.sin(h), math.cos(h)
        -- right, ahead, up of the wall into the world; the top of the handle looks the other way
        local zx, zy, zz = -(c[1] * fy + c[2] * fx) / n, -(-c[1] * fx + c[2] * fy) / n, -c[3] / n
        local yaw, p, r = Port.turned(zx, zy, zz, fx, fy)
        local cy, sy, cp, sp, cr, sr = math.cos(yaw), math.sin(yaw), math.cos(p), math.sin(p), math.cos(r), math.sin(r)
        -- Rz(yaw) Rx(pitch) Ry(roll)
        T.near(cy * sr + sy * sp * cr, zx, 1e-6)
        T.near(sy * sr - cy * sp * cr, zy, 1e-6)
        T.near(cp * cr, zz, 1e-6)
        local x1, x2 = cy * cr - sy * sp * sr, sy * cr + cy * sp * sr
        T.near(x1 * fx + x2 * fy, 0, 1e-6)
    end
end)

T.test("painting goes with the movement of the player ; still, it waits ; unreadable, it goes by itself", function()
    local w = world()
    local p, h, turn = 0, 3.1, 0
    w.port.look = function() h = h + turn * 0.05 if h > math.pi then h -= 2 * math.pi end return p, h end
    w.task({ move = true, seconds = 4 })
    w.run(0.1)
    w.press()
    w.run(5)
    T.equal(w.finished, 0)
    T.truthy(w.hint ~= nil and string.find(w.hint, "Move the mouse", 1, true) ~= nil)
    T.truthy(w.hand_:active())
    turn = 0.05                                     -- a trembling camera is no work
    w.run(5)
    T.equal(w.finished, 0)
    turn = 1.5
    w.run(2)
    turn = 0
    w.run(3)
    T.equal(w.finished, 0, "half done, and it waits")
    turn = -1.5
    w.run(3)
    T.equal(w.finished, 1)
    w.free()
    w = world()
    w.port.look = function() return nil end
    w.task({ move = true, seconds = 4 })
    w.run(0.1)
    w.press()
    w.run(4.5)
    T.equal(w.finished, 1)
    w.free()
end)

local CALLS = { "where", "turn", "well", "health", "pressed", "cancel", "moving", "fits", "ready", "start", "playing", "stop", "tool", "grip", "drop", "stand", "pole",
    "sweep", "ray", "busy" }
T.test("any call that fails, at any moment, gives him back; a pose or a tool that fails does not cost the work", function()
    local ORNAMENT = { fits = true, ready = true, start = true, playing = true, tool = true, grip = true, sweep = true, stop = true, drop = true, ray = true, pressed = true, turn = false }
    for _, name in ipairs(CALLS) do
        for _, at in ipairs({ 0, 0.05, 1, 2 }) do
            for _, anim in ipairs({ "hands", "paint" }) do
                local w = world({ loads = 0.2 })
                w.task({ anim = anim, tool = anim, y = 1.5 })
                if at > 0 then
                    w.run(0.1)
                    w.press()
                    w.run(at)
                end
                w.broken[name] = true
                if at == 0 then w.press() end
                w.run(6)
                local what = name .. " at " .. at .. " " .. anim
                T.equal(w.hand_:bar(), nil, what)
                if at > 0 then
                    T.equal(w.finished + #w.stops, 1, what .. ": ended once, one way or the other")
                    if ORNAMENT[name] then T.equal(w.finished, 1, what .. ": the work is done all the same") end
                end
                w.broken = {}
                w.run(6)
                w.free(what)
                T.equal(w.finished + #w.stops, w.begun, what .. ": what was paid for has an end")
                -- And he may work again.
                w.rest(61)
                w.task({ key = "again" })
                w.run(0.1)
                w.press()
                w.run(5)
                T.truthy(w.finished >= 1, what .. ": works again")
                w.free(what .. " again")
            end
        end
    end
end)

T.test("every call failing for good: he is let go, the log stays short, and all is given back when the game answers", function()
    local w = world()
    w.task()
    w.run(0.1)
    w.press()
    w.run(1)
    w.broken.all = true
    w.run(20)
    T.equal(w.hand_:bar(), nil)
    T.equal(w.hand_:unload(), false, "it says that something is left")
    T.truthy(#w.lines < 15, "lines: " .. #w.lines)
    w.broken = {}
    w.run(1)
    w.free()
end)

T.test("an error of the caller's own functions stops nothing", function()
    local w = world()
    w.task({ finish = function() error("x") end, stop = function() error("y") end })
    w.run(0.1)
    w.press()
    w.run(1)
    w.back = true
    w.run(1)
    w.press()
    w.run(5)
    w.free()
    T.truthy(w.has("ERROR|stop") and w.has("ERROR|finish"))
end)

T.test("the bar is two rectangles, and only there while he works", function()
    local w, rects = world(), {}
    local D = { width = function() return 1920 end, height = function() return 1080 end, rect = function(...) table.insert(rects, { ... }) end }
    w.task()
    T.equal(w.hand_:draw(D), false)
    w.run(0.1)
    w.press()
    w.run(2.15)
    T.equal(w.hand_:draw(D), true)
    T.equal(#rects, 2)
    T.near(rects[2][3], W.BAR.w * 0.5, 8)
end)

-- The forms of the game calls ----------------------------------------------------------------------------------------
local function view(list)
    local v = { asked = {}, gone = {}, list = list or {} }
    v.valid = function() return true end
    v.request = function(...) table.insert(v.asked, { ... }) return true end
    v.same = function() return v.list end
    v.solid = function() end
    v.exists = function(e)
        for _, g in ipairs(v.gone) do if g == e then return false end end          -- what was deleted is no longer there
        return true
    end
    v.delete = function(e) table.insert(v.gone, e) end
    return v
end
local H = T.handle
T.test("the port: the calls and their forms; never a freeze, a hiding, a move or a collision", function()
    T.reset()
    T.fake("PLAYER::PLAYER_PED_ID", "h", 1)
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", true)
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", 1, 2, 3)
    T.fake("ENTITY::GET_ENTITY_HEADING", "f32", 0.5)
    T.fake("ENTITY::GET_ENTITY_HEALTH", "i32", 180)
    T.fake("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "i32", 7)
    T.fake("STREAMING::HAS_ANIM_DICT_LOADED", "b", true)
    local v = view({ H(90) })
    local P = Port.new(v)
    local x, y, z, h, who = P.where()
    T.truthy(x == 1 and y == 2 and z == 3 and math.abs(h - 0.5) < 1e-6 and type(who) == "string")
    T.equal(P.health(), 180)
    P.turn(1)
    local clip = W.ANIMS.paint[1]
    T.equal(P.ready(clip), true)
    P.start(clip, clip.clips[1], 0)
    T.assert_called("TASK::PLAY_ENTITY_SCRIPTED_ANIM", 1)
    local b = P.block(clip.dict, clip.clips[1])         -- docs/re-deep/ped-flags-anims-tasks-1.0.2.1.md, 5.2
    T.equal(buffer.len(b), 0x90)
    T.equal(buffer.readu32(b, 0x08), vise.joaat(clip.dict) % 4294967296)
    T.equal(buffer.readu32(b, 0x0C), vise.joaat(clip.clips[1]) % 4294967296)
    for at, value in pairs({ [0x10] = 0, [0x14] = 1, [0x18] = 1, [0x20] = 0.25, [0x24] = 0.25, [0x50] = -1 }) do T.equal(buffer.readf32(b, at), value) end
    T.equal(buffer.readi32(b, 0x28), -1)
    P.stop(false)
    T.assert_called("TASK::STOP_ANIM_TASK", 1)
    P.start({ scenario = "stand_inspect" }, nil, 0.5)
    T.assert_called("TASK::TASK_START_SCENARIO_IN_PLACE_HASH", 1)
    P.stop(false)
    T.assert_called("TASK::CLEAR_PED_TASKS", 1)
    P.stop(true)
    T.assert_called("TASK::CLEAR_PED_TASKS_IMMEDIATELY", 1)
    -- In a car the pose is over: cutting everything would throw him out of it.
    P.start({ scenario = "stand_inspect" }, nil, 0.5)
    T.fake("PED::IS_PED_IN_ANY_VEHICLE", "b", true)
    P.stop(true)
    T.assert_called("TASK::CLEAR_PED_TASKS_IMMEDIATELY", 1)
    -- The tool: the one that lay there before is not ours.
    T.equal(P.tool("prop_am_tool_hammer_01a"), true)
    T.equal(P.grip({}, 0.05), nil)
    v.list = { H(90), H(91) }
    T.equal(P.grip({}, 0.05), true)
    T.assert_called("ENTITY::ATTACH_ENTITY_TO_ENTITY", 1)
    T.equal(P.drop(), true)
    T.truthy(#v.gone == 1 and v.gone[1] == H(91))
    -- One that comes after the work is over is taken away.
    v.list = { H(90) }
    P.tool("prop_am_tool_hammer_01a")
    P.drop()
    P.sweep(0.1)
    v.list = { H(90), H(92) }
    P.sweep(1)
    P.sweep(1)
    T.truthy(#v.gone == 2 and v.gone[2] == H(92))
    for _, name in ipairs({ "ENTITY::FREEZE_ENTITY_POSITION", "ENTITY::SET_ENTITY_VISIBLE", "ENTITY::SET_ENTITY_COLLISION", "ENTITY::SET_ENTITY_COORDS_NO_OFFSET",
        "TASK::TASK_START_SCENARIO_IN_PLACE" }) do T.assert_called(name, 0) end
    -- No hand found: no tool floating beside him.
    T.fake("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "i32", -1)
    v.list = {}
    P.tool("prop_am_tool_hammer_01a")
    v.list = { H(93) }
    T.equal(P.grip({}, 0.05), false)
    T.equal(v.gone[3], H(93))
    T.reset()
end)

T.test("what he holds is never seen to fall: out of sight and still before the hand opens, and asked for again when the game keeps it", function()
    T.reset()
    T.fake("PLAYER::PLAYER_PED_ID", "h", 1)
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", true)
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", 1, 2, 3)
    T.fake("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "i32", 7)
    local v, said, kept = view(), {}, true
    v.show = function(_, on) table.insert(said, on and "shown" or "hidden") end
    v.freeze = function(_, on) table.insert(said, on and "still" or "loose") T.assert_called("ENTITY::DETACH_ENTITY", #said > 2 and 1 or 0) end
    local delete = v.delete
    v.delete = function(e) table.insert(said, "deleted") if not kept then delete(e) end end
    local P = Port.new(v)
    P.tool("prop_am_drinkable_ecola_can_01a_open")
    v.list = { H(94) }
    T.equal(P.grip({}, 0.05), true)
    for i = #said, 1, -1 do said[i] = nil end
    T.equal(P.drop(), false)                       -- the game kept it: still owed
    T.equal(table.concat(said, " "), "hidden still still deleted")
    kept = false
    v.freeze = function() end
    T.equal(P.drop(), true)
    T.equal(v.gone[1], H(94))
    T.equal(P.drop(), true)
    T.reset()
end)

T.test("what he holds and the game lets go of is fastened again, never more than so many times", function()
    T.reset()
    T.fake("PLAYER::PLAYER_PED_ID", "h", 1)
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", true)
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", 1, 2, 3)
    T.fake("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "i32", 7)
    T.fake("ENTITY::IS_ENTITY_ATTACHED_TO_ENTITY", "b", true)
    local v = view()
    local P = Port.new(v)
    T.equal(P.hold(), false)                        -- nothing in his hand
    P.tool("prop_am_drinkable_ecola_can_01a_open")
    v.list = { H(95) }
    T.equal(P.grip({}, 0.05), true)
    T.equal(P.hold(), true)
    T.assert_called("ENTITY::ATTACH_ENTITY_TO_ENTITY", 1)
    T.fake("ENTITY::IS_ENTITY_ATTACHED_TO_ENTITY", "b", false)
    T.equal(P.hold(), true)
    T.assert_called("ENTITY::ATTACH_ENTITY_TO_ENTITY", 2)
    for _ = 1, 40 do P.hold() end
    T.equal(P.hold(), false)
    T.assert_called("ENTITY::ATTACH_ENTITY_TO_ENTITY", 1 + Port.PINS)
    T.equal(P.drop(), true)
    T.equal(P.hold(), false)
    T.reset()
end)

T.test("the port with nobody, and the module on it: nothing is offered and nothing raised", function()
    T.reset()
    T.fake("PLAYER::PLAYER_PED_ID", "h", 0)
    local P = Port.new(view())
    local w = W.new({ port = P })
    w:tasks({ { key = 1, x = 0, y = 0, z = 0 }, { x = 1 }, "junk" })
    T.equal(#w.list, 1)
    T.equal(w:step(0.05), true)
    T.equal(P.tool("prop_am_tool_hammer_01a"), false)
    T.equal(P.start({ scenario = "x" }, nil, 0), false)
    T.equal(w:unload(), true)
    T.reset()
end)

T.test("the prompt: the place of the work on offer, and none once it is begun", function()
    local w = world()
    w.task()
    w.y = -2
    w.run(0.2)
    T.equal(w.hand_:spot(), nil)
    w.y = 0
    w.run(0.1)
    local x, y, z = w.hand_:spot()
    T.near(x, 0, 0.3) T.near(y, 1, 0.3) T.near(z, 10.5, 1e-6)
    w.press()
    T.equal(w.hand_:spot(), nil)
end)

T.test("he comes to the side of the thing and turns to it little by little, and only works once he is there", function()
    -- a cabinet whose side is at y = 1.4, seen from 1.6 m, his back half turned
    local w = world()
    w.x, w.y, w.h = 0, 0, 2.4
    w.wall = function(_, ay, az, _, by) if ay < 1.4 and by > 1.4 then return 0, 1.4, az end return nil end
    w.task({ x = 0, y = 1.55 })
    w.run(0.1)
    w.hand_:_begin({ task = w.hand_.list[1], x = 0, y = 1.55 }, w.x, w.y, w.z, w.h, w.who)
    w.run(0.1)
    T.equal(#w.started, 0, "no pose on the way")
    T.equal(w.hand_:bar().share, 0)
    w.run(1.2)
    T.near(w.y, 1.4 - W.CLOSE, 1e-6) T.near(w.h, 0, 1e-6)
    T.truthy(w.jump < 0.15 and w.spin < 0.6, w.jump .. " " .. w.spin)
    T.truthy(#w.started > 0)
    -- nothing tells where its side is: not into its middle ; too near already: he stays, never back
    w = world() w.task({ y = 1.5 }) w.run(0.1) w.press() w.run(1)
    T.near(w.y, 1.5 - W.MIDDLE, 1e-6)
    w = world() w.task({ y = 0.4 }) w.run(0.1) w.press() w.run(1)
    T.near(w.y, 0, 1e-9)
    -- a place that was told, and one he cannot reach
    w = world() w.task({ y = 1.5, stand = { x = 0.6, y = 0.6, z = 11, h = 0.5 } }) w.run(0.1) w.press() w.run(1)
    T.near(w.x, 0.6, 1e-6) T.near(w.h, 0.5, 1e-6)
    w = world() w.task({ y = 1.5, stand = { x = 0.6, y = 0.6, z = 11, h = 0.5 } }) w.run(0.1)
    w.press()
    w.back = true w.run(0.05)
    w.free("stopped on the way")
end)

T.test("other clips between two rounds of the plain one ; those the game refuses are left out", function()
    for _, takes in ipairs({ true, false }) do
        local w = world({ loads = 0, takes = function(n) return n == "hammer" or takes end })
        w.task({ anim = "hammer", tool = "tool", seconds = 60 })
        w.run(0.1) w.press() w.run(40)
        local n = {}
        for _, c in ipairs(w.started) do n[c] = (n[c] or 0) + 1 end
        T.truthy(n.base >= 3, "the plain one again")
        if takes then T.truthy(n.idle_a and n.idle_b, table.concat(w.started, " ")) else T.equal(n.idle_b, nil, table.concat(w.started, " ")) end
        T.equal(w.hand, "prop_am_tool_hammer_01a")
        w.back = true w.run(1) w.free()
        T.wait(1)
    end
end)

T.test("a health that drifts by itself is no blow", function()
    local w = world()
    w.task() w.run(0.1) w.press() w.run(1)
    w.hp -= 1 w.run(0.2)
    T.truthy(w.hand_:active())
    w.hp -= 15 w.run(0.2)
    w.free() T.truthy(w.has("hurt"))
end)

T.test("a bulb is screwed in with the hands up ; without that clip, as with the driver", function()
    local steps = require("vcl_repair_steps").of.bulb
    for _, there in ipairs({ true, false }) do
        local w = world({ loads = 0, takes = function(n) return there or n ~= "high" end })
        w.task({ steps = steps, seconds = 30 })
        w.run(0.1) w.press() w.run(8)
        T.equal(w.pose, there and "idle_out" or "screwdriver_idle_mo_shaw")
        w.back = true w.run(1) w.free()
    end
end)

T.test("the work is heard while it goes forward, a blow at each blow ; a sound that fails costs nothing", function()
    local steps = require("vcl_repair_steps").of
    local function heard(kind, swing, broken)
        local w = world({ loads = 0 })
        local n, last, a = 0, nil, 0
        w.port.sound = function(name) if broken then error("no sound") end n, last = n + 1, name end
        w.port.look = function() a = a + 1 return swing(a) end
        w.task({ steps = steps[kind], seconds = 60 })
        w.run(0.1) w.press() w.run(6)
        T.truthy(w.hand_:active())
        w.back = true w.run(1) w.free(kind)
        return n, last
    end
    local function still() return 0, 0 end
    local function rub(a) return (a % 12 < 6 and a % 12 or 12 - a % 12) * 0.05, 0 end
    local function circle(a) return 0.2 * math.sin(a * 0.3), 0.2 * math.cos(a * 0.3) end
    T.equal(heard("clog", still), 0)
    local n, name = heard("clog", rub) T.equal(name, "plunge") T.truthy(n >= 3 and n <= 8, n)
    n, name = heard("leak", circle) T.equal(name, "ratchet") T.truthy(n >= 6 and n <= 15, n)
    n, name = heard("sofa", function(a) return a % 10 < 3 and (a % 10) * 0.08 or 0.16 - math.min(2, a % 10 - 3) * 0.08, 0 end) T.equal(name, "hammer") T.truthy(n >= 2, n)
    heard("clog", rub, true)
end)

T.test("each tool sits in the hand as its pose needs it ; the plunger is not held above his head", function()
    local steps = require("vcl_repair_steps").of
    local function held(kind, step, lucia)
        local w = world({ loads = 0 })
        w.port.fits = function(way) return (not way.jason or not lucia) and (not way.lucia or lucia == true) end
        w.task({ steps = { steps[kind][step] }, seconds = 30 })
        w.run(0.1) w.press() w.run(3)
        local g, name = w.gripped, w.hand_.job.way.name
        w.back = true w.run(1) w.free()
        return g, name
    end
    local g, name = held("clog", 1) T.equal(name, "counter") T.near(g[3], -0.37, 1e-9)
    g, name = held("clog", 1, true) T.equal(name, "counter_lucia") T.near(g[3], -0.37, 1e-9)
    g, name = held("wc", 1) T.equal(name, "table") T.near(g[3], -0.37, 1e-9)
    g, name = held("wall", 2) T.equal(name, "wipe") T.near(g[4], math.pi / 2, 1e-9)
    g, name = held("wall", 1) T.equal(name, "wipe") T.near(g[3], 0, 1e-9) T.near(g[4], 0, 1e-9)
end)

T.test("the brush, from what the game showed: its bristles at the wall, its metal in the hand", function()
    -- Along the bone that holds, away from the wall, in metres: the finger tip and the wrist (tool lab, 27 Dec 2026).
    local tip, wrist = 0.034, 0.059
    local g = W.GRIPS.prop_am_tool_paintbrush_01a.wipe
    local bristles, metal, handle = g[3] - 0.108, g[3] - 0.045, g[3] + 0.108
    T.truthy(bristles < 0 and bristles > -0.05, bristles)
    T.truthy(metal <= tip and g[3] >= wrist, "the hand is round the metal and the start of the handle")
    T.truthy(handle > wrist)
end)

T.test("on his knees at the floor each tool is in the hand, and none points back at him", function()
    -- Tool lab 2, 27 Dec 2026, along the bone that holds, in metres: the wrist, the tip of the index ; what is up, what is before him.
    local wrist, tip = { 0.032, -0.019, 0.368 }, { 0.089, -0.0525, 0.244 }
    local function world(v)     -- that bone in the world (rotation of the tool at a zero offset)
        local a, b, c = -0.427, -0.357, -1.223
        local x, y, z = v[1] * math.cos(b) + v[3] * math.sin(b), v[2], -v[1] * math.sin(b) + v[3] * math.cos(b)
        y, z = y * math.cos(a) - z * math.sin(a), y * math.sin(a) + z * math.cos(a)
        return { x * math.cos(c) - y * math.sin(c), x * math.sin(c) + y * math.cos(c), z }
    end
    local function place(g, p)  -- a point of the tool, along the bone: turns about y, then x, then z
        local x, y, z = p[1] * math.cos(g[5]) + p[3] * math.sin(g[5]), p[2], -p[1] * math.sin(g[5]) + p[3] * math.cos(g[5])
        y, z = y * math.cos(g[4]) - z * math.sin(g[4]), y * math.sin(g[4]) + z * math.cos(g[4])
        x, y = x * math.cos(g[6]) - y * math.sin(g[6]), x * math.sin(g[6]) + y * math.cos(g[6])
        return { x + g[1], y + g[2], z + g[3] }
    end
    local function far(a, b) return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2) end
    local palm = { (wrist[1] + tip[1]) / 2, (wrist[2] + tip[2]) / 2, (wrist[3] + tip[3]) / 2 }
    local brush = W.GRIPS.prop_am_tool_paintbrush_01a.kneel_floor
    T.truthy(far(place(brush, { 0, 0.05, 0 }), palm) < 0.05, "its handle is in the palm")
    local bristles, handle = world(place(brush, { 0, -0.108, 0 })), world(place(brush, { 0, 0.108, 0 }))
    T.truthy(bristles[3] < handle[3] - 0.05 and bristles[1] < handle[1], "bristles down and before him (-x), not at him")
    local sponge = W.GRIPS.prop_am_cleaner_sponge_01a.kneel_floor
    T.truthy(far(place(sponge, { 0, 0, 0.0125 }), palm) < 0.06, "the sponge is under his fingers")
    local plunger = W.GRIPS.prop_am_plunger_01a.kneel_floor
    T.truthy(far(place(plunger, { 0, 0, 0.27 }), palm) < 0.05, "its stick is in the palm: " .. far(place(plunger, { 0, 0, 0.27 }), palm))
    T.near(world(place(plunger, { 0, 0, 0 }))[3], 0.05, 0.02)            -- the bone is 0.05 m under the floor
end)

local function eyes(w)
    w.watch, w.held, w.unwatch, w.eye = 0, 0, 0, false
    local function call(name) if w.broken[name] then error("no " .. name) end end
    function w.port.watch(h) w.watch += 1 T.truthy(h) if w.no_room then return false end w.eye = true call("watch") return true end
    function w.port.watching(dt) call("watching") T.truthy(w.eye and dt > 0) w.held += 1 return true end
    function w.port.unwatch() call("unwatch") w.unwatch += 1 w.eye = false return true end
end
T.test("at a car a view of his hands, for a real work only, and always given back", function()
    for _, c in ipairs({ { "car", 8, 1 }, { "car", 1, 0 }, { "repair", 8, 0 } }) do
        local w = world({ loads = 0 })
        eyes(w)
        w.task({ kind = c[1], seconds = c[2] })
        w.run(0.2) w.press() w.run(0.4) T.equal(w.watch, 0, "not before he is in his pose")
        w.run(3)
        T.equal(w.watch, c[3], c[1] .. " " .. c[2])
        T.truthy(c[3] == 0 or w.held > 30, "held every tick")
        w.back = true w.run(1)
        T.truthy(not w.eye and w.unwatch == c[3], "given back")
        w.free()
    end
    -- However it ends.
    for name, fn in pairs({ done = function() end, dies = function(w) w.well = false end, hurt = function(w) w.hp = 50 end, other = function(w) w.who = "lucia" end, gone = function(w) w.hand_:tasks({}) end,
        busy = function(w) w.busy = true end, nobody = function(w) w.nobody = true end, script = function(w) w.hand_:unload() end, error = function(w) w.broken.well = true end }) do
        local w = world({ loads = 0 })
        eyes(w)
        w.task({ kind = "car", seconds = 4 })
        w.run(0.2) w.press() w.run(2) T.truthy(w.eye, name .. ": he sees them")
        fn(w) w.run(4)
        T.truthy(not w.eye, name .. ": the screen is the game's again")
    end
    -- What fails costs the view, never the work ; what cannot be given back is asked for again.
    for _, name in ipairs({ "watch", "watching", "no_room" }) do
        local w = world({ loads = 0 })
        eyes(w)
        w.broken[name], w.no_room = true, name == "no_room"
        w.task({ kind = "car", seconds = 4 })
        w.run(0.2) w.press() w.run(6)
        T.truthy(w.finished == 1 and not w.eye and w.watch == 1, name)
    end
    local w = world({ loads = 0 })
    eyes(w)
    w.task({ kind = "car", seconds = 4 })
    w.run(0.2) w.press() w.run(2)
    w.broken.unwatch = true w.back = true w.run(1)
    T.truthy(w.eye, "the game does not answer")
    w.broken = {} w.run(0.1)
    T.truthy(not w.eye and w.unwatch == 1, "asked for again")
end)

T.test("that view: beside him, where there is room, at his hands ; it follows them when they go elsewhere, not a stroke", function()
    T.reset()
    T.fake("PLAYER::PLAYER_PED_ID", "h", 1)
    T.fake("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "i32", 7)
    T.fake("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "v3", 10, 20, 0.5)
    local v = view()
    local pose, locked, wall = nil, false, nil
    v.view_lock = function(o) T.truthy(o.fov > 30 and o.fov < 60) locked = true return true end
    v.view_pose = function(...) pose = { ... } return true end
    v.view_hold = function() T.truthy(locked) end
    v.view_unlock = function() locked = false end
    v.cut = function(h) v.behind = h end
    v.ray = function(...) if wall then return wall(...) end end
    local P = Port.new(v)
    local function seen(x, y, z)                           -- how far from the middle of the picture this point is, in radians
        local cx, cy, cz, pitch, _, yaw = table.unpack(pose, 1, 6)
        local dx, dy, dz = x - cx, y - cy, z - cz
        local n = math.sqrt(dx * dx + dy * dy + dz * dz)
        return math.acos((-math.sin(yaw) * math.cos(pitch) * dx + math.cos(yaw) * math.cos(pitch) * dy + math.sin(pitch) * dz) / n), n
    end
    for _, h in ipairs({ 0, 1, 3, -2 }) do
        T.equal(P.watch(h), true)
        local off, far = seen(10, 20, 0.5)
        T.truthy(off < 0.1 and far > 1.5 and far < 2.6, "his hands in the middle: " .. off .. " " .. far)
        T.truthy((pose[1] - 10) * -math.sin(h) + (pose[2] - 20) * math.cos(h) < -0.5, "from behind his shoulder, not from before the car")
        P.unwatch() T.truthy(not locked and v.behind == 0)
    end
    -- the game does not take it back at once: it is still ours, and asked for again
    T.equal(P.watch(0), true)
    local unlock = v.view_unlock
    v.view_unlock = function() error("refused") end
    T.truthy(not pcall(P.unwatch) and locked)
    v.view_unlock = unlock
    T.truthy(P.unwatch() == true and not locked, "the second time")
    -- a wall 1 m to his right: from the other side
    wall = function(ax, ay, az, bx, by, bz) if bx > 11 then return 11, ay + (by - ay) / (bx - ax), az end end
    T.equal(P.watch(0), true)
    T.truthy(pose[1] < 10, "the side with room")
    local at = { pose[1], pose[2] }
    T.fake("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "v3", 10.2, 20.1, 0.6)
    for _ = 1, 40 do P.watching(0.02) end
    T.truthy(pose[1] == at[1] and pose[2] == at[2], "a stroke: it stands still")
    T.fake("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "v3", 9.4, 20, 1.3)
    for _ = 1, 150 do P.watching(0.02) end
    T.truthy(seen(9.4, 20, 1.3) < 0.13, "it went with them")
    P.unwatch()
    -- shut in on all sides, or no list of bones: none
    wall = function(ax, ay, az, bx, by) return ax + (bx - ax) * 0.3, ay + (by - ay) * 0.3, az end
    T.truthy(P.watch(0) == false and not locked, "no room")
    wall = nil
    T.fake("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "i32", -1)
    T.truthy(P.watch(0) == false and not locked and P.watching(0.1) == false and P.unwatch() == true)
end)
