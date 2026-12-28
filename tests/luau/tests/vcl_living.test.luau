-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The first interactions of a home: sit, lie, switch a light. The game is a small made-up one: a character, boxes
-- that stop rays, scenarios it accepts or not, and calls that fail when asked to.
local T = require("vise_test")
local L = require("vcl_living")
local G = require("vcl_geometry")
local Lamps = require("vcl_room_lamps")
local Lights = require("vcl_lights")

local CHAIR = { bb_min = { -0.33, -0.39, 0 }, bb_max = { 0.33, 0.24, 0.80 } }
local BOXES = {
    prop_am_chair_modern_12a = CHAIR,
    prop_am_sofa_07a_3s = { bb_min = { -1.22, -0.41, 0 }, bb_max = { 1.22, 0.39, 0.86 } },
    prop_am_bed_queen_02a = { bb_min = { -1.01, -2.42, 0 }, bb_max = { 0.96, 0, 1.16 } },
    prop_am_light_floor_01a = { bb_min = { -0.2, -0.2, 0 }, bb_max = { 0.2, 0.2, 1.6 } },
}
local FLOOR = 50

-- opts: accept(scenario, how) -> taken by the game; delay (seconds before the pose shows); stuck (the pose never
-- ends by itself); ways the calls fail: W.broken[name] = true
local function world(opts)
    opts = opts or {}
    local W = { x = 10, y = 9.2, z = FLOOR + 1, h = 0, frozen = false, solid = true, t = 0, calls = {}, broken = {},
        pieces = {}, walls = {}, lines = {}, moves = 0, busy = false, taken = false, well = true, floor = true }
    local function call(name)
        W.calls[#W.calls + 1] = name
        if W.broken[name] or W.broken.all then error("the game refused " .. name) end
    end
    local P = {}
    W.port = P
    function P.where() call("where") if W.nobody then return nil end return W.x, W.y, W.z, W.h, W.who end
    function P.move(x, y, z, h) call("move") W.x, W.y, W.z, W.h = x, y, z, h W.moves = W.moves + 1 end
    function P.hold(on) call("hold") W.frozen = on end
    function P.collide(on) call("collide") W.solid = on end
    function P.well() call("well") return W.well end
    function P.start(way, x, y, z, h)
        call("start")
        W.asked = W.asked or {}
        W.asked[#W.asked + 1] = { way = way, x = x, y = y, z = z, h = h }
        if opts.accept and not opts.accept(way.scenario, way.how) then return opts.silent == true end
        W.pose, W.pose_at = way.scenario, W.t + (opts.delay or 0.1)
        -- Seen in game (26 Dec 2026): the pose is "used" at once, but only a character who really took it has his origin at
        -- the height asked for; one who refused stays on his feet, one metre above the floor.
        if way.how == "at" and not (opts.standing and opts.standing(way.scenario)) then
            W.x, W.y, W.z, W.h = opts.walk or x, y, z, h
            if opts.walk then W.arrive = { W.t + 4, x } W.z = FLOOR + 1 W.to = z end
        end
        return true
    end
    function P.playing() call("playing") return W.pose ~= nil and W.t >= W.pose_at end
    function P.stop(hard) call("stop") if hard or not opts.stuck then W.pose = nil end W.stopped = hard and "hard" or "soft" end
    function P.pressed() call("pressed") return W.e == true end
    function P.exit() call("exit") return W.e == true or W.back == true end
    function P.moving() call("moving") return W.walk == true end
    -- boxes: { x1, y1, z1, x2, y2, z2 }; the first thing on the way, floor included
    function P.ray(ax, ay, az, bx, by, bz)
        call("ray")
        local a, d, best = { ax, ay, az }, { bx - ax, by - ay, bz - az }, nil
        if W.floor and az > FLOOR and bz <= FLOOR then best = (FLOOR - az) / (bz - az) end
        for _, b in ipairs(W.walls) do
            local near, far = 0, 1
            for i = 1, 3 do
                if math.abs(d[i]) < 1e-9 then
                    if a[i] < b[i] or a[i] > b[i + 3] then far = -1 end
                else
                    local t1, t2 = (b[i] - a[i]) / d[i], (b[i + 3] - a[i]) / d[i]
                    near, far = math.max(near, math.min(t1, t2)), math.min(far, math.max(t1, t2))
                end
            end
            if near <= far and (not best or near < best) then best = near end
        end
        if not best then return nil end
        return ax + d[1] * best, ay + d[2] * best, az + d[3] * best
    end
    W.L = L.new({
        port = P, pieces = function() return W.pieces end,
        piece = function(_, uid) for _, p in ipairs(W.pieces) do if p.uid == uid then return p end end return nil end,
        def = function(m) return BOXES[m] end, busy = function() return W.busy end, taken = function() return W.taken end,
        hint = function(text) W.hint = text end, log = function(s) W.lines[#W.lines + 1] = s end,
        lamp = function(piece, flags) piece.flags = flags return true end,
    })
    function W.run(seconds)
        for i = 1, math.floor(seconds / 0.05 + 0.5) do
            if i % 200 == 0 then T.wait(1) end              -- the host counts the steps of one go
            W.t = W.t + 0.05
            if W.arrive and W.t >= W.arrive[1] then W.x, W.z, W.arrive = W.arrive[2], W.to, nil end
            W.L:step(0.05)
            W.e, W.back = false, false
        end
    end
    function W.press() W.e = true W.run(0.05) end
    function W.has(text)
        for _, s in ipairs(W.lines) do if s:find(text, 1, true) then return true end end
        return false
    end
    -- on his feet, on the floor, with his weight, his collision and no pose, outside the piece
    function W.free(piece)
        T.truthy(W.L.state == "idle" or W.L.state == "prompt", "still " .. W.L.state)
        T.equal(W.L:active(), false)
        T.equal(W.frozen, false)
        T.equal(W.solid, true)
        T.equal(W.pose, nil)
        T.near(W.z, FLOOR + 1, 0.01)
        if piece then
            local b = BOXES[piece.model]
            local x, y = G.to_local({ x = piece.x, y = piece.y, z = 0, heading = piece.h }, W.x, W.y, 0, 0)
            T.truthy(x < b.bb_min[1] or x > b.bb_max[1] or y < b.bb_min[2] or y > b.bb_max[2], "he stands in the furniture")
        end
    end
    return W
end

local function piece(model, x, y, h, flags) return { id = "home", uid = 7, model = model, x = x, y = y, z = FLOOR, h = h or 0, flags = flags or 0 } end
-- In front of a chair at 10,10 that looks at him (its front is -Y, he stands at y = 9.2 looking to +Y).
-- A way that puts him there without weight nor collision is no longer in the list (he stays on his feet, seen in game),
-- but the module still knows how to do it and to undo it: the tests that need one add it.
local CHAIR_WAYS = L.WAYS.chair
local function chair(opts)
    L.WAYS.chair = CHAIR_WAYS
    if opts and opts.accept and opts.accept("", "place") then
        L.WAYS.chair = { CHAIR_WAYS[1], CHAIR_WAYS[2], { scenario = "sit_chair", how = "place", base = "floor", lift = 0, turn = 0 } }
    end
    local W = world(opts)
    W.pieces[1] = piece("prop_am_chair_modern_12a", 10, 10)
    return W, W.pieces[1]
end
local function seated(opts)
    local W, p = chair(opts)
    W.run(0.2)
    W.press()
    W.run(0.5)
    T.equal(W.L.state, "using")
    return W, p
end

-- Points --------------------------------------------------------------------------------------------------------------
T.test("models are sorted by their name", function()
    T.equal(L.classify("prop_am_chair_modern_12a"), "chair")
    T.equal(L.classify("prop_am_chair_arm_03a"), "armchair")
    T.equal(L.classify("prop_am_sofa_35a_1s"), "armchair")
    T.equal(L.classify("prop_am_sofa_35a_2s"), "sofa")
    T.equal(L.classify("prop_am_chair_office_06a"), "office")
    T.equal(L.classify("prop_am_chair_stool_05a"), "stool")
    T.equal(L.classify("prop_am_bed_queen_02a"), "bed")
    T.equal(L.classify("prop_am_light_floor_01a"), "lamp")
    for _, m in ipairs({ "prop_am_workbench_wood_01a", "prop_am_bed_crib_01a", "prop_am_bedpillow_01a", "prop_am_weight_bench_01a",
        "prop_am_dog_bed_01a", "prop_am_table_01a", "prop_am_light_ceiling_recessed_01a" }) do
        T.equal(L.classify(m), nil, m)
    end
end)

T.test("a measured chair gives its own seat, looking where the chair looks", function()
    local list = L.points("prop_am_chair_modern_12a", CHAIR)
    T.equal(#list, 1)
    T.near(list[1].z, 0.45, 0.001)
    T.near(list[1].x, 0, 0.02)
    T.near(list[1].h, math.pi, 0.001)
    T.truthy(list[1].exits[1][2] < CHAIR.bb_min[2], "the first way out is in front")
end)

T.test("a chair nobody measured gets the default of its class", function()
    T.equal(L.exact("prop_am_chair_unknown_99a"), nil)
    local list = L.points("prop_am_chair_unknown_99a", CHAIR)
    T.equal(#list, 1)
    T.near(list[1].z, 0.45, 0.001)
    T.near(list[1].h, math.pi, 0.001)
    T.equal(#L.points("prop_am_chair_unknown_99a", { bb_min = { -0.05, -0.05, 0 }, bb_max = { 0.05, 0.05, 0.1 } }), 0)
end)

T.test("a sofa has several seats, left on the left hand of who sits", function()
    local list = L.points("prop_am_sofa_07a_3s", BOXES.prop_am_sofa_07a_3s)
    T.equal(#list, 3)
    T.equal(list[1].slot, "right")
    T.equal(list[2].slot, "middle")
    T.equal(list[3].slot, "left")
    T.truthy(list[3].x > list[1].x)
    for i = 2, 3 do T.truthy(list[i].x - list[i - 1].x > 0.5, "two people do not share a seat") end
    local other = L.points("prop_am_sofa_unknown_99a", BOXES.prop_am_sofa_07a_3s)
    T.equal(#other, 3)
end)

T.test("a bed has two sides, a narrow one a single place, and a turned one looks the other way", function()
    local list = L.points("prop_am_bed_queen_02a", BOXES.prop_am_bed_queen_02a)
    T.equal(#list, 2)
    for _, p in ipairs(list) do
        T.equal(p.kind, "lie")
        T.truthy(p.exits[1][1] > 0.9 or p.exits[1][1] < -0.9, "out by its own side")
        T.truthy(p.exits[1][1] * p.x > 0, "not over the other one")
    end
    T.equal(#L.points("prop_am_bed_new_99a", { bb_min = { -0.55, -2.1, 0 }, bb_max = { 0.55, 0, 0.9 } }), 1)
    local turned = L.points("prop_am_bed_new_99b", { bb_min = { 0, -0.9, 0 }, bb_max = { 2.3, 0.9, 0.9 } })
    T.equal(#turned, 2)
    T.near(turned[1].x, 1.0, 0.1)          -- the head is at x = 0
    T.near(G.delta(turned[1].h, -math.pi / 2), 0, 0.001)
end)

T.test("a point follows the furniture when it is turned", function()
    local W = world()
    W.pieces[1] = piece("prop_am_chair_modern_12a", 10, 10, math.pi / 2)       -- front towards +X
    W.x, W.y, W.h = 10.8, 10, math.pi / 2                                   -- looking to -X, at it
    W.run(0.2)
    T.equal(W.hint, L.TEXT.sit)
    W.press()
    local a = W.asked[1]
    T.truthy(a.x > 10 and math.abs(a.y - 10) < 0.05)
    T.near(G.delta(a.h, -math.pi / 2), 0, 0.001)
    T.near(a.z, FLOOR + 0.45, 0.001)
end)

T.test("every measured model gives at least one place, inside its flat part", function()
    local Catalog = require("vcl_selection_data")
    T.truthy(Catalog ~= nil)
    for _, m in ipairs({ "prop_am_bed_queen_03a", "prop_am_bed_twin_02a", "prop_am_sofa_38c_l", "prop_am_sofa_corner_02a",
        "prop_am_sofa_09a_r", "prop_am_chair_stool_46a", "prop_am_bench_int_01a", "prop_am_chair_office_06a", "prop_am_chair_arm_04b" }) do
        local e = L.exact(m)
        T.truthy(e and #e.flats > 0, m)
        local list = L.points(m, { bb_min = { -2, -2, 0 }, bb_max = { 2, 2, 1 } })
        T.truthy(#list > 0, m)
        for _, p in ipairs(list) do T.truthy(L.ways(p) ~= nil, m .. " has a way") end
    end
end)

-- The interaction -----------------------------------------------------------------------------------------------------
T.test("idle, prompt, entering, using, leaving, and free again", function()
    local W, p = chair({ delay = 0.4 })
    W.y, W.h = 5, 0
    W.run(0.2)
    T.equal(W.L.state, "idle")
    T.equal(W.hint, nil)
    W.y = 9.2
    W.run(0.2)
    T.equal(W.L.state, "prompt")
    T.equal(W.hint, "E   Sit down")
    W.press()
    T.equal(W.L.state, "entering")
    W.run(0.5)
    T.equal(W.L.state, "using")
    T.equal(W.hint, "E   Get up")
    T.truthy(W.has("VCL|LIVING|WAY|chair|at|sit_chair"))
    W.run(5)
    T.equal(W.L.state, "using")
    T.equal(W.hint, nil)
    W.press()
    T.equal(W.L.state, "leaving")
    T.equal(W.stopped, "soft")
    W.run(1)
    W.free(p)
end)

T.test("no prompt behind his back, through a partition, or on another floor", function()
    local W = chair()
    W.h = math.pi
    W.y = 9.0
    W.run(0.3)
    T.equal(W.L.state, "idle")
    W.h = 0
    W.walls[1] = { 8, 9.3, FLOOR, 12, 9.4, FLOOR + 3 }
    W.run(0.3)
    T.equal(W.L.state, "idle")
    W.walls = {}
    W.run(0.3)
    T.equal(W.L.state, "prompt")
    W.pieces[1].z = FLOOR + 3
    W.run(0.3)
    T.equal(W.L.state, "idle")
end)

T.test("a sofa is offered from its front, not from behind its back or its arm", function()
    local W = world()
    W.pieces[1] = piece("prop_am_sofa_07a_3s", 10, 10)
    for _, c in ipairs({ { 10, 9.2, 0, "prompt" }, { 9, 9.2, 0, "prompt" }, { 10, 10.7, math.pi, "idle" }, { 11.5, 10, math.pi / 2, "idle" } }) do
        W.x, W.y, W.h = c[1], c[2], c[3]
        W.run(0.3)
        T.equal(W.L.state, c[4], c[1] .. ", " .. c[2])
    end
end)

T.test("a move key, or the exit key, ends it", function()
    for _, key in ipairs({ "walk", "e", "back" }) do
        local W, p = seated()
        W[key] = true
        W.run(0.05)
        T.equal(W.L.state, "leaving", key)
        W.walk = false
        W.run(1)
        W.free(p)
    end
end)

T.test("a move key while entering gives the player back at once", function()
    local W, p = chair({ delay = 3 })
    W.run(0.2)
    W.press()
    W.run(0.2)
    T.equal(W.L.state, "entering")
    W.walk = true
    W.run(0.05)
    W.free(p)
end)

T.test("the key he was walking with does not end it, held for long it does", function()
    local W, p = chair({ delay = 0.1 })
    W.run(0.2)
    W.walk = true
    W.press()
    W.run(0.5)
    T.equal(W.L.state, "using")
    W.run(1.2)
    T.truthy(W.L.state ~= "using")
    W.walk = false
    W.run(1)
    W.free(p)
end)

T.test("the game that does not stand him up does not keep him", function()
    local W, p = seated({ stuck = true })
    W.press()
    W.run(1)
    T.equal(W.L.state, "leaving")
    W.run(L.LEAVE_MAX)
    T.equal(W.stopped, "hard")
    W.free(p)
end)

T.test("a time limit on entering: silent refusals, then the player is free and not asked again", function()
    local W, p = chair({ accept = function() return false end, silent = true })
    W.run(0.2)
    W.press()
    W.run(L.ENTER_MAX + 0.3)
    W.free(p)
    T.truthy(#W.asked >= 2, "several ways were tried")
    T.truthy(W.has("VCL|LIVING|NO_WAY|chair"))
    W.run(1)
    T.equal(W.L.state, "idle")
    T.equal(W.hint, nil)
    T.wait(1)
end)

T.test("the next way is tried when the game refuses one, and the good one is kept", function()
    local W, p = chair({ accept = function(_, how) return how == "place" end })
    W.run(0.2)
    W.press()
    W.run(0.6)
    T.equal(W.L.state, "using")
    T.equal(W.asked[#W.asked].way.how, "place")
    T.truthy(W.frozen and not W.solid, "put there without weight nor collision")
    T.truthy(W.has("VCL|LIVING|REFUSED|chair|at|sit_chair"))
    T.truthy(W.has("VCL|LIVING|WAY|chair|place|sit_chair"))
    W.press()
    W.run(1)
    W.free(p)
    local n = #W.asked
    W.x, W.y, W.h = 10, 9.2, 0
    W.run(1)
    W.press()
    W.run(0.4)
    T.equal(W.L.state, "using")
    T.equal(#W.asked, n + 1)
    T.equal(W.asked[n + 1].way.how, "place")
end)

T.test("furniture removed, moved, turned, or its home gone: free at once", function()
    local changes = {
        function(W) W.pieces = {} end,
        function(W) W.pieces[1] = piece("prop_am_chair_modern_12a", 10.2, 10) end,
        function(W) W.pieces[1] = piece("prop_am_chair_modern_12a", 10, 10, 0.5) end,
        function(W) W.pieces[1] = piece("prop_am_sofa_07a_3s", 10, 10) end,
    }
    for i, change in ipairs(changes) do
        local W, p = seated()
        change(W)
        W.run(0.05)
        W.free(p)
        T.truthy(W.has("|END|home|prop_am_chair_modern_12a|"), i)
    end
end)

T.test("he is put beside the furniture, not in a wall", function()
    local W, p = seated()
    -- everything in front is taken: a table against the chair
    W.walls[1] = { 9.2, 8.3, FLOOR, 10.8, 9.55, FLOOR + 1.1 }
    W.pieces = {}
    W.run(0.05)
    W.free(p)
    T.truthy(W.x > 10.8 or W.x < 9.2, "he left by a side")
end)

T.test("he is not put on the other side of a partition", function()
    local W, p = seated()
    W.walls[1] = { 8, 9.5, FLOOR, 12, 9.55, FLOOR + 3 }
    W.pieces = {}
    W.run(0.05)
    W.free(p)
    T.truthy(W.y > 9.55, "he went through the wall")
end)

T.test("no free spot anywhere: back where he stood", function()
    local W, p = chair()
    W.x, W.y = 10.1, 9.15
    W.run(0.2)
    W.press()
    W.run(0.5)
    W.walls[1] = { 8, 8, FLOOR + 0.3, 12, 12, FLOOR + 1.2 }
    W.pieces = {}
    W.run(0.05)
    T.near(W.x, 10.1, 0.001)
    T.near(W.y, 9.15, 0.001)
    W.free(p)
end)

T.test("any call that fails gives the player back", function()
    for _, name in ipairs({ "where", "well", "exit", "moving", "playing", "ray", "stop", "move" }) do
        local W, p = seated()
        W.broken[name] = true
        if name == "stop" or name == "move" or name == "ray" then W.pieces = {} end
        W.run(0.3)
        T.equal(W.frozen, false, name)
        T.equal(W.solid, true, name)
        T.equal(W.L.job, nil, name)
        W.broken = {}
        W.run(0.5)
        W.free(p)
        T.wait(1)
    end
end)

T.test("a call that fails while he is being put on the seat gives everything back", function()
    for _, name in ipairs({ "start", "hold", "collide", "move" }) do
        local W, p = chair({ accept = function(_, how) return how == "place" end })
        W.run(0.2)
        W.broken[name] = true
        W.press()
        W.run(0.3)
        T.equal(W.L.job, nil, name)
        W.broken = {}
        W.run(1)
        W.free(p)
    end
end)

T.test("an error that comes back never leaves him frozen, and the log does not fill up", function()
    local W, p = chair({ accept = function(_, how) return how == "place" end })
    for round = 1, 8 do
        W.x, W.y, W.h = 10, 9.2, 0
        W.run(1)
        W.press()
        W.run(0.4)
        W.broken.playing = true
        W.run(0.3)
        W.free(p)
        W.broken = {}
        W.run(61)
        T.equal(W.frozen, false, round)
        T.wait(1)
    end
    local n = 0
    for _, s in ipairs(W.lines) do if s:find("VCL|LIVING|ERROR", 1, true) then n = n + 1 end end
    T.truthy(n >= 1 and n <= 5, "errors logged: " .. n)
end)

T.test("the whole game refusing for a while: what is owed is asked until it is given", function()
    local W, p = chair({ accept = function(_, how) return how == "place" end })
    W.run(0.2)
    W.press()
    W.run(0.6)
    T.equal(W.frozen, true)
    W.broken.all = true
    W.run(30)
    T.equal(W.L:active(), true)
    T.equal(W.L:start(p, L.points(p.model, CHAIR)[1]), false, "nothing starts meanwhile")
    W.broken = {}
    W.run(0.5)
    T.equal(W.frozen, false)
    T.equal(W.solid, true)
    T.equal(W.L:active(), false)
    T.wait(1)
end)

T.test("the script stopping gives him back", function()
    for _, how in ipairs({ "at", "place" }) do
        T.wait(1)
        local W, p = seated({ accept = function(_, h) return h == how end })
        T.equal(W.L:unload(), true)
        W.free(p)
        T.equal(W.hint, nil)
        T.equal(W.L:unload(), true, "twice does nothing")
    end
end)

T.test("nothing while edit mode, a menu, the phone or the tablet is open", function()
    local W, p = chair()
    W.busy = true
    W.run(0.3)
    T.equal(W.L.state, "idle")
    W.press()
    T.equal(W.asked, nil)
    T.equal(W.hint, nil)
    W.busy = false
    W.run(0.3)
    W.press()
    W.run(0.4)
    T.equal(W.L.state, "using")
    W.busy = true               -- opened while he sits: he gets up at once
    W.run(0.05)
    W.free(p)
end)

T.test("the door keeps its key", function()
    local W = chair()
    W.taken = true
    W.run(0.3)
    T.equal(W.hint, nil)
    W.press()
    T.equal(W.asked, nil)
end)

T.test("one interaction at a time", function()
    local W = seated()
    local other = piece("prop_am_sofa_07a_3s", 10, 8.2, math.pi)
    other.uid = 8
    W.pieces[2] = other
    local ok, why = W.L:start(other, L.points(other.model, BOXES[other.model])[1])
    T.equal(ok, false)
    T.equal(why, "busy")
    W.run(0.5)
    T.equal(#W.asked, 1)
end)

T.test("dead, in a car or taken elsewhere: released, but not moved", function()
    local W = seated()
    W.well = false
    local moves = W.moves
    W.run(0.05)
    T.equal(W.L:active(), false)
    T.equal(W.moves, moves)
    W = seated()
    W.x, W.y = 300, 300
    moves = W.moves
    W.run(0.05)
    T.equal(W.L:active(), false)
    T.equal(W.moves, moves)
end)

T.test("the game that ends the pose by itself frees him too", function()
    local W, p = seated()
    W.pose = nil
    W.run(L.LOST + 0.1)
    W.free(p)
    T.truthy(W.has("|ended|"))
end)

T.test("a bed: he lies down from its side and gets up on it", function()
    local W = world()
    W.pieces[1] = piece("prop_am_bed_queen_02a", 10, 10)
    W.x, W.y, W.h = 11.5, 9, math.pi / 2                                  -- on its +X side, looking at it
    W.run(0.2)
    T.equal(W.hint, "E   Lie down")
    W.press()
    W.run(0.4)
    T.equal(W.L.state, "using")
    T.truthy(W.asked[1].x > 10, "on the side he came from")
    W.press()
    W.run(1)
    W.free(W.pieces[1])
    T.truthy(W.x > 10.9)
end)

-- Lights ----------------------------------------------------------------------------------------------------------------
T.test("a lamp of the furniture is switched, its colour and collision kept", function()
    local W = world()
    W.pieces[1] = piece("prop_am_light_floor_01a", 10, 10, 0, Lights.write(1, false, 5, true))
    W.run(0.2)
    T.equal(W.hint, "E   Turn on the lamp")
    W.press()
    local on, colour, strong = Lights.read(W.pieces[1].flags)
    T.truthy(on and strong)
    T.equal(colour, 5)
    T.equal(W.pieces[1].flags % 2, 1)
    W.run(0.5)
    T.equal(W.hint, "E   Turn off the lamp")
    T.equal(W.L:active(), false)
end)

-- A home of 8 x 8 cut in two by a partition along X at y = 4, with an opening in its middle.
local WALLS = { { x1 = -4, y1 = 4, x2 = 4, y2 = 4, openings = { { at = 3.5, width = 1 } } } }
local function rooms(text, walls)
    local H = { text = text, saves = 0, changed = 0, lines = {} }
    H.home = { frame = { x = 100, y = 200, z = FLOOR, heading = math.pi / 2 }, w = 8, d = 8, walls = walls or WALLS, version = 1 }
    H.home.lamps = Lamps.place(8, 8, H.home.walls) or { { -2, 4 }, { 2, 4 } }
    H.asked = 0
    H.R = L.rooms({ home = function(id) return id == "home" and H.home or nil end, walls = function() return H.home.walls end,
        lamps = function() H.asked = H.asked + 1 return H.home.lamps end, load = function() return H.text end,
        save = function(_, t) H.saves = H.saves + 1 H.text = t return true end, changed = function() H.changed = H.changed + 1 end,
        log = function(s) H.lines[#H.lines + 1] = s end })
    return H
end

T.test("a home without the saved text, or with a damaged one, is fully lit", function()
    for _, text in ipairs({ "none", "", "2 10,10", "1 x,y", "1" }) do
        local H = rooms(text ~= "none" and text or nil)
        T.equal(H.R:dark("home", 0, 2), false, text)
        T.equal(H.R:dark("home", 0, 6), false, text)
    end
    T.equal(rooms().R:dark("elsewhere", 0, 0), false)
end)

T.test("switches stand on both sides of an opening and beside the entrance, each for its own room", function()
    local H = rooms()
    local list = H.R:switches("home")
    T.equal(#list, 3)
    T.equal(list[1].room, L.room_of(H.home.lamps, WALLS, 0, 2))
    T.truthy(list[2].room ~= list[3].room)
    for _, s in ipairs(list) do T.equal(s.on, true) end
    H.R:switches("home")
    T.equal(H.asked, 1, "the lamps are computed once, not at every look around")
    -- the frame looks to -X: 2 m to the right of the entrance is +Y
    T.near(list[1].y, 202, 0.01)
    T.near(list[1].x, 99.7, 0.01)
end)

T.test("one room goes dark, the other stays, and it is written once, a moment later", function()
    local H = rooms()
    local front = L.room_of(H.home.lamps, WALLS, 0, 2)
    local version = H.R:version("home")
    T.equal(H.R:toggle("home", front), false)
    T.truthy(H.R:version("home") ~= version)
    T.equal(H.changed, 1)
    T.equal(H.R:dark("home", 0, 2), true)
    T.equal(H.R:dark("home", 0, 6), false)
    H.R:toggle("home", front)
    H.R:toggle("home", front)
    T.equal(H.saves, 0)
    H.R:tick(1)
    H.R:tick(1.1)
    H.R:tick(5)
    T.equal(H.saves, 1)
    T.truthy(#H.text < 20 and H.text:find("^1 "))
    local again = rooms(H.text)
    T.equal(again.R:dark("home", 0, 2), true)
    T.equal(again.R:dark("home", 0, 6), false)
    again.R:toggle("home", front)
    again.R:flush()
    T.equal(again.text, nil)           -- everything lit again: nothing is kept
end)

T.test("the dark room stays the dark one when the partitions change", function()
    local H = rooms()
    H.R:toggle("home", L.room_of(H.home.lamps, WALLS, 0, 6))
    H.R:flush()
    local moved = { { x1 = -4, y1 = 3, x2 = 4, y2 = 3, openings = {} } }
    local again = rooms(H.text, moved)
    T.equal(again.R:dark("home", 0, 6), true)
    T.equal(again.R:dark("home", 0, 1.5), false)
    -- and in the running home, without reading the save again
    H.home.walls, H.home.version = moved, 2
    H.home.lamps = Lamps.place(8, 8, moved)
    T.equal(H.R:dark("home", 0, 6), true)
    T.equal(H.R:dark("home", 0, 1.5), false)
end)

T.test("a home without partitions is one room; the text always fits", function()
    local H = rooms(nil, {})
    T.equal(H.R:toggle("home", 0), false)
    T.equal(H.R:dark("home", -3, 1), true)
    T.equal(H.R:dark("home", 3, 7), true)
    local many = {}
    for i = 1, 40 do many[i] = { -19.9, 29.9 } end
    T.truthy(#L.pack_dark(many) <= 512)
    T.equal(#L.unpack_dark(L.pack_dark(many)), 24)
end)

T.test("the player switches a room from where he stands", function()
    local W, H = world(), rooms()
    W.L.o.switches = function() return H.R:switches("home") end
    W.L.o.toggle = function(s) H.R:press(s.id, s.room) end
    W.x, W.y, W.h = 99.2, 202, -math.pi / 2             -- looking to the front wall
    W.run(0.2)
    T.equal(W.hint, "E   Dim the light")
    W.press()
    W.run(0.3)
    T.equal(W.hint, "E   Turn off the light")
    W.press()
    W.run(0.3)
    T.equal(W.hint, "E   Turn on the light")
    T.equal(H.changed, 2)
end)

-- The modules of VCL ----------------------------------------------------------------------------------------------------
T.test("only furniture that stands in the home is offered", function()
    local items = { { uid = 1, model = "prop_am_chair_modern_12a", x = 1, y = 2, z = 3, h = 0, flags = 0 },
        { uid = 2, model = "prop_am_chair_modern_12a", x = 5, y = 2, z = 3, h = 0, flags = 0 },
        { uid = 3, model = "prop_am_table_01a", x = 5, y = 2, z = 3, h = 0, flags = 0 } }
    local ents = { [1] = { state = "live" }, [2] = { state = "want" }, [3] = { state = "live" } }
    local app = { where = function() return "home" end, runtime = { active = { home = { ents = ents } } },
        catalog = { def = function() return CHAIR end },
        interiors = { version = function() return 1 end, list = function() return items end,
            get = function(_, _, uid) return items[uid] end, move = function(_, _, uid, _, _, _, _, f) items[uid].flags = f return true end } }
    local S = L.source(app)
    T.equal(#S.pieces(), 1)
    T.equal(S.piece("home", 1).x, 1)
    T.equal(S.piece("home", 2), nil)
    T.equal(S.lamp({ id = "home", uid = 1 }, 2), true)
    T.equal(items[1].flags, 2)
    app.runtime.active.home = nil
    T.equal(S.piece("home", 1), nil)
end)

-- The port, against the natives as the test host knows them --------------------------------------------------------------
T.test("the port calls the game with the documented forms", function()
    T.reset()
    T.fake("PLAYER::PLAYER_PED_ID", "h", 1)
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", true)
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", 1, 2, 3)
    T.fake("ENTITY::GET_ENTITY_HEADING", "f32", 0.5)
    local P = L.game(nil)
    local x, y, z, h = P.where()
    T.equal(x + y + z, 6)
    T.near(h, 0.5)
    T.equal(P.well(), true)
    T.equal(P.start({ scenario = "sit_chair", how = "at" }, 1, 2, 3, 0.7), true)
    local a = T.calls("TASK::TASK_START_SCENARIO_AT_POSITION", "h,u32,v3,f32,i32,b,b,i32,f32,b")
    T.equal(#a, 1)
    T.equal(a[1][2], 0xCE2530B4)
    T.near(a[1][4], 0.7)
    T.equal(a[1][5], -1)
    P.start({ scenario = "sit_chair", how = "place" }, 1, 2, 3, 0.7)
    T.assert_called("TASK::TASK_START_SCENARIO_IN_PLACE_HASH", 1)
    T.equal(P.playing({ scenario = "sit_chair" }), false)
    T.fake("PED::IS_PED_USING_SCENARIO_HASH", "b", true)
    T.equal(P.playing({ scenario = "sit_chair" }), true)
    P.stop(false)
    T.assert_called("TASK::CLEAR_PED_TASKS", 1)
    P.stop(true)
    T.assert_called("TASK::CLEAR_PED_TASKS_IMMEDIATELY", 1)
    P.hold(true)
    P.collide(false)
    P.move(1, 2, 3, 0)
    T.fake("PED::IS_PED_IN_ANY_VEHICLE", "b", true)
    T.equal(P.well(), false)
    T.reset()
    T.equal(L.game(nil).stop(true), false)  -- nobody to act on: said, not hidden
end)

T.test("the player takes the other character while the first one sits: what was done is undone on the first, not on the second", function()
    T.reset()
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", true)
    T.fake("PLAYER::PLAYER_PED_ID", "h", 1)
    local P = L.game(nil)
    local _, _, _, _, first = P.where()
    P.start({ scenario = "sit_chair", how = "at" }, 1, 2, 3, 0)
    T.fake("PLAYER::PLAYER_PED_ID", "h", 2)
    local _, _, _, _, second = P.where()
    T.truthy(first ~= second, "another character, another word")
    P.stop(true)
    local sat = T.calls("TASK::TASK_START_SCENARIO_AT_POSITION", "h,u32,v3,f32,i32,b,b,i32,f32,b")[1][1]
    T.equal(T.calls("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b")[1][1], sat)
    -- The next one who sits is the second.
    P.start({ scenario = "sit_chair", how = "at" }, 1, 2, 3, 0)
    P.stop(true)
    T.truthy(T.calls("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b")[2][1] ~= sat)
    -- One who is gone needs nothing, and that is no failure.
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", false)
    T.truthy(P.stop(true) ~= false)
    T.assert_called("TASK::CLEAR_PED_TASKS_IMMEDIATELY", 2)
    T.reset()
end)

-- Whatever stops him, at whatever moment, for each thing he can do: controls, place, pose, furniture and prompt are back.
local STOPS = {
    death = { function(W) W.well = false end, function(W) W.well = true end },
    ["another character"] = { function(W) W.who, W.pose, W.x, W.y = "lucia", nil, 200, 200 end, function(W) W.who, W.x, W.y, W.z = nil, 10, 9.2, FLOOR + 1 end, moved = true },
    ["another character beside him"] = { function(W) W.who, W.pose, W.x, W.y, W.z = "lucia", nil, 10.6, 9.3, FLOOR + 1 end, function(W) W.who, W.x, W.y = nil, 10, 9.2 end, moved = true },
    nobody = { function(W) W.nobody = true end, function(W) W.nobody = nil end },
    menu = { function(W) W.busy = true end, function(W) W.busy = false end },
    ["home gone"] = { function(W) W.kept, W.pieces = W.pieces, {} end, function(W) W.pieces = W.kept end },
    ["taken elsewhere"] = { function(W) W.x, W.y, W.pose = 400, 400, nil end, function(W) W.x, W.y, W.z = 10, 9.2, FLOOR + 1 end, moved = true },
    unload = { function(W) W.L:unload() end, function() end },
}
T.test("each thing one sits or lies on, stopped at each moment in each way: all is given back, and offered again", function()
    local THINGS = { { "prop_am_chair_modern_12a", 9.2 }, { "prop_am_sofa_07a_3s", 9.2 }, { "prop_am_bed_queen_02a", 0 } }
    local n = 0
    for _, thing in ipairs(THINGS) do
        for why, stop in pairs(STOPS) do
            -- The moments: the key, the pose asked, taken, sat for a while, getting up.
            for step, at in ipairs({ 0.05, 0.1, 0.3, 2, 4.1 }) do
                local W = world()
                W.pieces[1] = piece(thing[1], 10, 10)
                if thing[2] == 0 then W.x, W.y, W.h = 8.6, 8.8, -math.pi / 2 end
                W.run(0.2)
                local name = thing[1] .. " / " .. why .. " / " .. step
                T.truthy(W.hint ~= nil, name .. ": offered")
                W.press()
                T.truthy(W.L:active(), name .. ": begun")
                W.run(math.min(at, 4))
                if at > 4 then W.press() W.run(0.1) end
                stop[1](W)
                local x, y, moves = W.x, W.y, W.moves
                W.run(1)
                T.equal(W.L:active(), false, name)
                T.equal(W.frozen, false, name) T.equal(W.solid, true, name) T.equal(W.pose, nil, name)
                T.equal(W.L.owing, nil, name)
                if stop.moved then T.truthy(W.x == x and W.y == y and W.moves == moves, name .. ": somebody else, or elsewhere, is never moved") end
                stop[2](W)
                if thing[2] == 0 then W.x, W.y, W.z, W.h = 8.6, 8.8, FLOOR + 1, -math.pi / 2 else W.x, W.y, W.z, W.h = 10, 9.2, FLOOR + 1, 0 end
                W.run(1.5)
                T.truthy(W.hint ~= nil, name .. ": offered again")
                n = n + 1
                T.wait(1)
            end
        end
    end
    T.equal(n, 3 * 8 * 5)
end)

T.test("every move key and the exit keys are read", function()
    T.reset()
    local P = L.game(nil)
    T.equal(P.moving(), false)
    for _, key in ipairs({ "W", "A", "S", "D", "Z", "Q", "UP", "DOWN", "LEFT", "RIGHT", "SPACE" }) do
        T.hold(key)
        T.wait(1)
        T.equal(P.moving(), true, key)
        T.release(key)
        T.wait(1)
        T.equal(P.moving(), false, key)
    end
    T.pad_axis("LY", 0.8)
    T.wait(1)
    T.equal(P.moving(), true)
    T.reset()
end)

-- What the laboratory showed in game ----------------------------------------------------------------------------------
T.test("a pose that leaves him on his feet is not a pose: the next way is tried, and that one is kept", function()
    local W = chair({ standing = function(name) return name == "sit_chair" end })
    W.run(0.2)
    W.press()
    W.run(L.POSED + 1)
    T.equal(W.L.state, "using")
    T.equal(W.asked[2].way.scenario, "sit_chair_bored")
    T.truthy(W.has("VCL|LIVING|STANDING|chair|at|sit_chair"))
    W.press()
    W.run(1)
    W.free(W.pieces[1])
    W.x, W.y, W.h = 10, 9.2, 0
    W.run(0.8)
    W.press()
    T.equal(W.asked[3].way.scenario, "sit_chair_bored")
end)

T.test("no way sits him down: he is given back and the seat is no longer offered", function()
    local W, p = chair({ standing = function() return true end })
    W.run(0.2)
    W.press()
    W.run((L.POSED + 1) * 4)
    T.truthy(W.has("VCL|LIVING|NO_WAY|chair"))
    W.free(p)
    T.equal(W.hint, nil)
end)

T.test("he may walk round a bed to reach his side before the distance counts", function()
    local W = world({ walk = 13.4 })
    W.pieces[1] = piece("prop_am_bed_queen_02a", 10, 10)
    W.x, W.y, W.h = 11.5, 9, math.pi / 2
    W.run(0.2)
    T.equal(W.hint, "E   Lie down")
    W.press()
    W.run(2)
    T.equal(W.L.state, "using", "still on his way")
    W.run(4)
    T.equal(W.L.state, "using", "arrived")
    W.x = 15
    W.run(0.2)
    T.truthy(W.L.state ~= "using", "gone for good")
end)

T.test("he stands again although the game still names the pose: he is free at once", function()
    local W, p = seated({ stuck = true })
    W.run(1)
    W.press()
    W.run(0.3)
    T.equal(W.L.state, "leaving")
    W.x, W.y, W.z = 10, 9.2, FLOOR + 1
    W.run(0.8)
    W.free(p)
end)

T.test("a bed: on his back, head on the pillow, and never across it", function()
    for _, slot in ipairs({ "left", "right", "single" }) do
        local list = L.WAYS["bed/" .. slot]
        T.equal(list[1].scenario, "lying_beachchair_flat_sunbathe_faceup")
        for _, w in ipairs(list) do
            T.equal(w.how, "at")
            T.equal(w.base, "seat")
            T.equal(string.find(w.scenario, "cabana", 1, true), nil)
        end
    end
end)

T.test("a seat without room is left out, the others stay, and he is told", function()
    local W, p = chair({ standing = function() return true end })
    local other = piece("prop_am_chair_modern_12a", 13, 10)
    other.uid = 8
    W.pieces[2] = other
    W.run(0.2)
    W.press()
    local told = false
    for _ = 1, (L.POSED + 1) * 4 do
        W.run(1)
        told = told or W.hint == L.TEXT.no_room
    end
    T.truthy(told)
    T.equal(W.hint, nil)
    W.x, W.y, W.z, W.h = 13, 9.2, FLOOR + 1, 0
    W.run(0.3)
    T.equal(W.hint, L.TEXT.sit)
    W.x = 10
    W.run(0.3)
    T.equal(W.hint, nil)
    p.x = 9.8                                           -- moved: worth another try
    W.run(0.3)
    T.equal(W.hint, L.TEXT.sit)
end)

T.test("a light switch he looks at comes before a door, one beside him does not", function()
    local W = world()
    T.equal(W.L:switch_ahead(), false)
    W.L.o.switches = function() return { { id = "home", x = 10, y = 10, z = FLOOR } } end
    T.equal(W.L:switch_ahead(), true)
    W.h = 0.6
    T.equal(W.L:switch_ahead(), false)
    W.h, W.y = 0, 8.9
    T.equal(W.L:switch_ahead(), false)
    W.y, W.z = 9.2, FLOOR + 4
    T.equal(W.L:switch_ahead(), false)
end)

T.test("the prompt: a chair out of reach shows its dot, the one in reach gives its place, and nothing once he sits", function()
    local w = world()
    w.pieces = { { uid = 1, id = "h1", home = "h1", model = "prop_am_chair_modern_12a", x = 10, y = 10, z = FLOOR, h = 0 } }
    w.x, w.y = 10, 7.4
    w.run(0.4)
    T.equal(w.hint, nil)
    T.equal(w.L:spot(), nil)
    local near = w.L:around()
    T.equal(#near, 1)
    T.near(near[1][1], 10, 0.5) T.near(near[1][3], FLOOR + L.UP.sit, 1e-6)
    w.x, w.y = 10, 9.2
    w.run(0.4)
    T.equal(w.hint, L.TEXT.sit)
    local x, y, z = w.L:spot()
    T.near(x, 10, 0.5) T.truthy(math.abs(y - 10) < 0.8) T.near(z, FLOOR + L.UP.sit, 1e-6)
    T.equal(#w.L:around(), 0, "never twice the same thing")
    w.press()
    w.run(1)
    T.equal(w.L:spot(), nil) T.equal(w.L:around(), nil)
end)

T.test("the prompt: no dot behind a wall nor beyond three metres", function()
    local w = world()
    w.pieces = { { uid = 1, id = "h1", home = "h1", model = "prop_am_chair_modern_12a", x = 10, y = 10, z = FLOOR, h = 0 } }
    w.x, w.y = 10, 7.4
    w.walls = { { 5, 8.2, FLOOR, 15, 8.3, FLOOR + 3 } }
    w.run(0.4)
    T.equal(#(w.L:around() or {}), 0)
    w.walls, w.y = {}, 10 - L.DOTS - 1
    w.run(0.4)
    T.equal(#(w.L:around() or {}), 0)
end)

-- The chair itself -----------------------------------------------------------------------------------------------------
-- As seen in game on 27 Dec 2026: he sits only on a chair that does not stop him, and not with a table through his body.
local TABLE = { bb_min = { -0.65, -0.65, 0 }, bb_max = { 0.65, 0.65, 0.75 } }
-- tables: { x, y } ; the chair stands at 10, 10 and looks to -Y.
local function real_chair(tables, opts)
    opts = opts or {}
    local W
    opts.standing = function() return W.object.solid or W.cut end
    W = world(opts)
    local p = piece(opts.model or "prop_am_chair_modern_12a", 10, 10)
    W.object = { x = 10, y = 10, h = 0, solid = true, there = true }
    p.prop = {
        at = function() return W.object.there and p or nil end,
        solid = function(_, _, on) if W.jammed then error("the game refused solid") end W.object.solid = on end,
        place = function(_, _, x, y, z, h) if W.jammed then error("the game refused place") end W.object.x, W.object.y, W.object.h = x, y, h end,
        boxes = function()
            local out = {}
            for i, t in ipairs(tables or {}) do out[i] = G.footprint(TABLE.bb_min, TABLE.bb_max, t[1], t[2], FLOOR, 0) end
            return out
        end,
    }
    W.pieces[1] = p
    W.x, W.y, W.h = 10.75, 10.05, math.pi / 2                    -- beside it, looking at it
    function W.put_back(msg)
        T.near(W.object.x, 10, 0.001, msg) T.near(W.object.y, 10, 0.001, msg) T.equal(W.object.solid, true, msg) T.equal(#W.L.chairs, 0, msg)
    end
    return W, p
end

T.test("a chair stops nobody while he sits on it, is drawn back from the table, and stands as before once he has gone", function()
    -- the edge of the table is over the middle of the seat
    local W = real_chair({ { 10, 10 - 0.06 - 0.65 } })
    W.run(0.2)
    T.equal(W.hint, L.TEXT.sit)
    W.press()
    T.equal(W.asked, nil, "the pose is asked once the chair is back")
    local last = W.object.y
    for _ = 1, 10 do
        W.run(0.05)
        T.truthy(W.object.y >= last - 1e-6 and W.object.y - last < 0.1, "it slides, it does not jump")
        last = W.object.y
    end
    T.near(W.object.y, 10.35, 0.02)
    T.equal(W.object.solid, false)
    W.run(0.5)
    T.equal(W.L.state, "using") T.truthy(W.has("POSED|chair|sit_chair"))
    T.near(W.asked[1].y, 10.35 - 0.115, 0.06)
    W.run(3)
    T.near(W.object.y, 10.35, 0.02)
    W.press()
    W.x, W.y, W.z = 10.4, 10.2, FLOOR + 1                         -- the game stands him up beside it
    W.run(1)
    T.equal(W.L:active(), false) T.equal(W.solid, true) T.equal(W.frozen, false)
    T.near(W.x, 10.4, 0.001, "nothing moves him, he stands free")
    T.equal(W.object.solid, false, "not while he stands in it")
    W.x = 11.2
    W.run(0.6)
    W.put_back()
    T.truthy(W.has("CHAIR|prop_am_chair_modern_12a|back"))
end)

T.test("a chair with no table is not moved, one before a wall goes back no farther than the wall", function()
    local W = real_chair()
    W.run(0.2) W.press() W.run(1)
    T.equal(W.L.state, "using") T.near(W.object.y, 10, 0.001) T.equal(W.object.solid, false)
    W = real_chair({ { 10, 9.29 } })
    W.walls[1] = { 8, 10.44, FLOOR, 12, 10.6, FLOOR + 3 }           -- 0.2 m behind its back
    W.run(0.2) W.press() W.run(1)
    T.truthy(W.object.y > 10.05 and W.object.y + 0.24 < 10.44, W.object.y)
    -- a low table, a lamp hung high and a wall unit behind him are not tables
    T.equal(L.edge({ G.footprint({ -1, -1, 0 }, { 1, 1, 0.4 }, 0, 1.2, 0, 0) }, 0, 0, 0, 0), nil)
    T.equal(L.edge({ G.footprint({ -1, -1, 1.9 }, { 1, 1, 2.3 }, 0, 1.2, 0, 0) }, 0, 0, 0, 0), nil)
    T.equal(L.edge({ G.footprint({ -1, -0.3, 0 }, { 1, 0.3, 2 }, 0, -0.95, 0, 0) }, 0, 0, 0, 0), nil)
    T.near(L.edge({ G.footprint({ -1, -0.5, 0 }, { 1, 0.5, 0.75 }, 0, 0.7, 0, 0) }, 0, 0, 0, 0), 0.2, 0.001)
    T.near(L.edge({ G.footprint({ -1, -0.5, 0 }, { 1, 0.5, 0.75 }, -0.7, 0, 0, 0) }, 0, 0, math.pi / 2, 0), -0.3, 0.001)
end)

T.test("a sofa or an armchair that lets him stand is tried once more without its collision, and so the next time", function()
    BOXES.prop_am_chair_arm_08a = { bb_min = { -0.5, -0.9, 0 }, bb_max = { 0.5, 0.1, 0.9 } }
    local W = real_chair({}, { model = "prop_am_chair_arm_08a" })
    W.x, W.y, W.h = 10, 8.7, 0
    W.run(0.2) W.press() W.run(1)
    T.equal(W.object.solid, true)
    W.run(L.POSED + 1)
    T.equal(W.L.state, "using") T.equal(W.object.solid, false) T.truthy(W.has("POSED|armchair"))
    W.press() W.x, W.y, W.z = 10, 8, FLOOR + 1 W.run(2)
    W.put_back()
    W.x, W.y, W.h = 10, 8.7, 0
    W.run(0.2) W.press() W.run(1)
    T.equal(W.object.solid, false) T.truthy(W.L.job.posed)
end)

T.test("whatever ends it, the chair stands at its place again and stops people", function()
    local ends = {
        cancelled = function(W) W.walk = true end,
        menu = function(W) W.busy = true end,
        death = function(W) W.well = false end,
        error = function(W) W.broken.exit = true end,
        nobody = function(W) W.nobody = true end,
        jammed = function(W) W.jammed = true W.well = false W.run(1) T.equal(#W.L.chairs, 1) W.jammed = false end,
    }
    for name, finish in pairs(ends) do
        for _, wait in ipairs({ 0.2, 2 }) do                     -- while it slides, and once he sits
            local W = real_chair({ { 10, 9.29 } })
            W.run(0.2) W.press() W.run(wait)
            finish(W)
            W.run(0.1)
            W.walk, W.broken = false, {}
            W.x, W.y, W.z = 12, 10, FLOOR + 1
            W.run(1.5)
            T.equal(W.solid, true, name) T.equal(W.frozen, false, name) T.equal(W.L:active(), false, name)
            W.nobody = false
            W.put_back(name)
            T.wait(1)
        end
    end
    -- the script stops: at once, wherever he is
    local W = real_chair({ { 10, 9.29 } })
    W.run(0.2) W.press() W.run(2)
    T.equal(W.L:unload(), true)
    W.put_back("unload")
    -- the home goes, or the chair is moved in the edit mode meanwhile: nothing is put anywhere
    W = real_chair({ { 10, 9.29 } })
    W.run(0.2) W.press() W.run(2)
    W.object.there, W.pieces = false, {}
    local x, y = W.object.x, W.object.y
    W.run(1)
    T.equal(#W.L.chairs, 0) T.equal(W.object.x, x) T.equal(W.object.y, y)
    local p
    W, p = real_chair({ { 10, 9.29 } })
    W.run(0.2) W.press() W.run(2)
    p.x, W.object.x, W.object.y = 13, 13, 10
    W.x, W.y, W.z = 10, 8, FLOOR + 1
    W.run(1.5)
    T.near(W.object.x, 13, 0.001) T.near(W.object.y, 10, 0.001) T.equal(W.object.solid, true)
end)

T.test("the objects of VCL's own runtime: moved and made solid without a word to the save", function()
    local items = { { uid = 1, model = "prop_am_chair_modern_12a", x = 1, y = 2, z = 3, h = 0, flags = 0 },
        { uid = 2, model = "prop_am_table_wood_09a", x = 1, y = 1.2, z = 3, h = 0, flags = 0 },
        { uid = 3, model = "prop_am_sofa_07a_3s", x = 1, y = 4, z = 3, h = 0, flags = 0 } }
    local calls = {}
    local app = { where = function() return "a" end, catalog = { def = function(_, m) return BOXES[m] or TABLE end },
        interiors = { version = function() return 1 end, list = function() return items end, get = function(_, _, uid) return items[uid] end },
        runtime = { active = { a = { ents = { { state = "live", handle = "c" }, { state = "live", handle = "t" }, { state = "live", handle = "s" } } } },
            world = { solid = function(e, on) calls[#calls + 1] = e .. tostring(on) end, place = function(e, x) calls[#calls + 1] = e .. x end } } }
    local S = L.source(app)
    local chair_piece = S.pieces()[1]
    local prop = chair_piece.prop
    T.equal(#prop.boxes("a", 1), 1)
    prop.solid("a", 1, false) prop.place("a", 1, 5, 2, 3, 0) prop.solid("a", 1, true)
    T.equal(table.concat(calls, " "), "cfalse c5 ctrue")
    T.equal(items[1].x, 1)
    app.runtime.active.a.ents[1].ghost = true
    prop.solid("a", 1, true)
    T.equal(calls[4], "cfalse")
    app.runtime.active = {}
    T.equal(prop.at("a", 1), nil)
    prop.solid("a", 1, true)
    T.equal(#calls, 4)
end)

T.test("the pose of the height: a low armchair as a sofa, a chair as high as a bar stool as one", function()
    local box = { bb_min = { -0.6, -0.6, 0 }, bb_max = { 0.6, 0.6, 1.1 } }
    local low = L.points("prop_am_sofa_20a_1s", box)[1]
    T.near(low.z, 0.40, 0.001)
    T.equal(L.ways(low)[1].scenario, "sit_sofa_middle")
    T.equal(L.ways(L.points("prop_am_chair_arm_15a", box)[1])[1].scenario, "sit_armchair")
    T.equal(L.points("prop_am_chair_plastic_01b", box)[1].class, "barstool")
    T.equal(L.points("prop_am_chair_plastic_04a", box)[1].class, "chair")
end)

T.test("between a table and two neighbours he gets up behind his chair", function()
    local W, p = chair()
    -- a table before him, a neighbour on each side
    W.walls = { { 9, 8.6, FLOOR, 11, 9.55, FLOOR + 0.8 }, { 8.6, 9.4, FLOOR, 9.62, 10.5, FLOOR + 0.9 }, { 10.38, 9.4, FLOOR, 11.4, 10.5, FLOOR + 0.9 } }
    W.x, W.y = 10, 9.2
    W.L:start(p, L.points(p.model, BOXES[p.model])[1])
    W.run(1)
    T.equal(W.L.state, "using")
    W.L:release("test")
    T.truthy(W.y > 10.3, "behind it: " .. W.y)
    W.free(p)
end)

T.test("from the second time on he sits another way now and then ; one the game does not take is not asked again", function()
    local function names(W) local out = {} for _, a in ipairs(W.asked) do out[#out + 1] = a.way.scenario end return table.concat(out, " ") end
    local function sit(W) W.x, W.y, W.z, W.h = 10, 9.2, FLOOR + 1, 0 W.run(1) W.press() W.run(9) W.press() W.run(2) W.free() end
    local W = chair()
    for _ = 1, 4 do sit(W) end
    T.equal(names(W), "sit_chair sit_chair_bored sit_chair sit_chair_bored")
    -- he stays on his feet: the usual way follows, the seat is not given up and its collision is not blamed
    W = chair({ standing = function(name) return name == "sit_chair_bored" end })
    for _ = 1, 3 do sit(W) end
    T.equal(names(W), "sit_chair sit_chair_bored sit_chair sit_chair")
    T.equal(next(W.L.loose), nil) T.equal(next(W.L.refused), nil)
    W = chair({ accept = function(name) return name ~= "sit_chair_bored" end })
    for _ = 1, 3 do sit(W) end
    T.equal(names(W), "sit_chair sit_chair_bored sit_chair sit_chair")
    -- every name is one of the list kept by the game's own menu mod, and never one with a thing in the hand
    for _, list in pairs(L.VARIED) do for _, n in ipairs(list) do T.truthy(n:find("^sit_") and (n:find("_bored$") or n:find("_watchtv$")), n) end end
end)
