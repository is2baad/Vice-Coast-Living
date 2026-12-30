-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The placement editor, end to end, in a fake game world: the full loop asked for the first Alpha.
local T = require("vise_test")
-- Each test starts with T.wait(1): a fresh tick, so a fresh script budget.
local G = require("vcl_geometry")
local S = require("vcl_furniture_storage")
local Interiors = require("vcl_interiors")
local Runtime = require("vcl_furniture_runtime")
local Placement = require("vcl_placement")
local Fake = require("vcl_fake_world")

local FRAMES = { flat = { x = 100, y = 100, z = 50, heading = 0, n = 1 }, upstairs = { x = 100, y = 100, z = 53.4, heading = 0, n = 1 } }
local ZONES = {
    flat = { { x = 100, y = 100, hx = 5, hy = 4, zmin = 49.8, zmax = 52.8 } },
    upstairs = { { x = 100, y = 100, hx = 5, hy = 4, zmin = 53.2, zmax = 56.2 } },
}
local MODELS = {
    prop_sofa = { name = "Sofa", bb_min = { -1, -0.45, 0 }, bb_max = { 1, 0.45, 0.8 } },
    prop_lamp = { name = "Lamp", bb_min = { -0.15, -0.15, -0.3 }, bb_max = { 0.15, 0.15, 0.3 } },
}

local function setup(opts)
    local s = { owned = { flat = true, upstairs = true }, logs = {}, data = {}, gen = 0, prefs = {}, done = {} }
    s.w = Fake.new({ floor = 50, delay = opts and opts.delay or 0.1 })
    s.w.player = { x = 100, y = 98, z = 50 }
    local function log(text) s.logs[#s.logs + 1] = text end
    local slots = { {}, {} }
    for a = 1, 2 do
        for i = 1, 2 do
            local key = a .. ":" .. i
            slots[a][i] = { load = function() return s.gen, s.data[key] end, save = function(_, text) s.data[key] = text return true end }
        end
    end
    local function owned(id) return s.owned[id] == true end
    function s.start()
        s.int = Interiors.new({ store = S.open({ slots = slots }), frames = function(id) return FRAMES[id] end, owned = owned, log = log })
        s.int:tick(1)
        s.rt = Runtime.new({ world = s.w.port, interiors = s.int, ids = function() return { "flat", "upstairs" } end,
            zones = function(id) return ZONES[id] end, owned = owned, distance = G.zone_distance, log = log })
        s.ed = Placement.new({ interiors = s.int, runtime = s.rt, world = s.w.port, zones = function(id) return ZONES[id] end,
            frames = function(id) return FRAMES[id] end, catalog = { def = function(m) return MODELS[m] end },
            prefs = { get = function(k) return s.prefs[k] end, set = function(k, v) s.prefs[k] = v end }, log = log,
            on_done = function(r) s.done[#s.done + 1] = r end })
    end
    function s.run(seconds)
        for _ = 1, math.floor(seconds / 0.05 + 0.5) do
            s.w.advance(0.05)
            s.int:tick(0.05)
            s.ed:tick(0.05)
            s.rt:tick(0.05)
        end
    end
    -- look at a point on the floor
    function s.aim(x, y, z, nz) s.w.aim = { x = x, y = y, z = z or 50, nz = nz } end
    s.start()
    s.run(0.6)
    return s
end

T.test("the whole loop: choose, preview, move, turn, raise, validate, reselect, move, duplicate, delete, undo, save, unload, reload", function()
    T.wait(1)
    local s = setup()
    -- choose a sofa: a see-through preview follows the crosshair
    T.truthy(s.ed:begin_new("flat", "prop_sofa"))
    s.aim(101, 101)
    s.run(0.5)
    local pv = s.w.at("prop_sofa", 101, 101, 50)
    T.truthy(pv ~= nil) T.equal(pv.solid, false) T.equal(pv.alpha, Runtime.PREVIEW_ALPHA)
    -- move it by looking elsewhere, turn it, raise it
    s.aim(102, 102)
    s.run(0.1)
    s.ed:act("quarter")
    s.ed:act("up") s.ed:act("up")
    s.run(0.1)
    local st = s.ed:status()
    T.equal(st.name, "Sofa") T.equal(st.mode_text, "Aim") T.near(st.lift, 0.2, 1e-9)
    T.truthy(s.w.at("prop_sofa", 102, 102, 50.2) ~= nil)
    -- validate
    local r = s.ed:act("confirm")
    T.equal(r.ok, true) T.equal(s.ed:active(), false)
    s.run(0.2)
    T.equal(s.w.count(), 1) T.equal(s.w.requests, 1)
    local placed = s.w.at("prop_sofa", 102, 102, 50.2)
    T.equal(placed.solid, true) T.equal(placed.alpha, nil)
    local uid = r.uid
    -- select it again and move it by steps
    T.truthy(s.ed:begin_edit("flat", uid))
    T.equal(s.ed:status().mode_text, "Precise")
    s.w.yaw = 0
    s.ed:act("forward") s.ed:act("forward") s.ed:act("right")
    s.run(0.1)
    T.truthy(s.w.at("prop_sofa", 102.1, 102.2, 50.2) ~= nil)
    T.equal(s.ed:act("confirm").edited, true)
    s.run(0.1)
    T.near(s.int:get("flat", uid).y, 102.2, 1e-6)
    T.equal(s.w.count(), 1) T.equal(s.w.requests, 1)
    -- duplicate, then delete the copy
    local twin = s.int:duplicate("flat", uid, -2, 0, 0)
    s.run(0.5)
    T.equal(s.w.count(), 2)
    s.int:remove("flat", twin)
    s.run(0.2)
    T.equal(s.w.count(), 1)
    -- undo the delete, undo the duplicate, undo the move
    s.int:undo() s.run(0.5) T.equal(s.w.count(), 2)
    s.int:undo() s.run(0.2) T.equal(s.w.count(), 1)
    s.int:undo() s.run(0.2)
    T.truthy(s.w.at("prop_sofa", 102, 102, 50.2) ~= nil)
    s.int:redo() s.run(0.2)
    -- save, unload everything, start again: the sofa is back where it was left
    T.truthy(s.int:flush())
    s.rt:unload()
    T.equal(s.w.count(), 0)
    s.start()
    s.run(1.5)
    T.equal(s.w.count(), 1)
    local back = s.w.at("prop_sofa", 102.1, 102.2, 50.2)
    T.truthy(back ~= nil)
    -- a new item faces the player (furniture looks along its own -Y: yaw 0 -> heading 0); one quarter turn more makes pi/2
    T.near(back.h, math.pi / 2, 0.002)
end)

T.test("cancel: a new preview disappears, a moved item returns to its place", function()
    T.wait(1)
    local s = setup()
    s.ed:begin_new("flat", "prop_sofa")
    s.aim(101, 101)
    s.run(0.5)
    T.equal(s.ed:act("cancel").ok, false)
    s.run(0.2)
    T.equal(s.w.count(), 0) T.equal(s.int:count("flat"), 0)
    local uid = s.int:add("flat", "prop_sofa", 101, 101, 50, 0)
    s.run(0.5)
    s.ed:begin_edit("flat", uid)
    for _ = 1, 10 do s.ed:act("forward") end
    s.ed:act("rot_left")
    s.run(0.1)
    s.ed:act("cancel")
    s.run(0.1)
    local o = s.w.at("prop_sofa", 101, 101, 50)
    T.truthy(o ~= nil) T.near(o.h, 0, 1e-6) T.equal(o.solid, true)
    T.truthy(not s.int:can_undo() or s.int:count("flat") == 1)
end)

T.test("a placement outside the property is refused and the editor stays open", function()
    T.wait(1)
    local s = setup()
    s.ed:begin_new("flat", "prop_sofa")
    s.aim(120, 100)
    s.run(0.5)
    T.equal(s.ed:status().outside, true)
    T.equal(s.ed:act("confirm"), nil)
    T.equal(s.ed:active(), true)
    T.truthy(s.ed:status().message:find("Outside your home", 1, true) ~= nil)
    T.equal(s.int:count("flat"), 0)
    s.aim(101, 101)
    s.run(0.5)
    T.equal(s.ed:status().outside, false)
    T.equal(s.ed:act("confirm").ok, true)
end)

T.test("a piece lowered under the floor is refused with the way out: raise it (seen in game at The Borough)", function()
    T.wait(1)
    local s = setup()
    s.ed:begin_new("flat", "prop_sofa")
    s.aim(101, 101)
    s.run(0.5)
    T.equal(s.ed:status().outside, false)
    for _ = 1, 40 do s.ed:act("down") end
    s.run(0.5)
    local st = s.ed:status()
    T.equal(st.outside, true)
    T.truthy(st.message:find("Too low", 1, true) ~= nil)
    T.equal(s.ed:act("confirm"), nil)
    for _ = 1, 40 do s.ed:act("up") end
    s.run(0.5)
    T.equal(s.ed:status().outside, false)
    T.equal(s.ed:status().message, nil)
end)

T.test("the floor above is not the floor below: an item aimed upstairs is outside the downstairs flat", function()
    T.wait(1)
    local s = setup()
    s.ed:begin_new("flat", "prop_sofa")
    s.aim(101, 101, 53.4)
    s.run(0.5)
    T.equal(s.ed:status().outside, true)
    T.equal(Placement.locate({ "flat", "upstairs" }, function(id) return ZONES[id] end, function() return true end, 101, 101, 50.9), "flat")
    T.equal(Placement.locate({ "flat", "upstairs" }, function(id) return ZONES[id] end, function() return true end, 101, 101, 54.3), "upstairs")
    T.equal(Placement.locate({ "flat", "upstairs" }, function(id) return ZONES[id] end, function() return true end, 101, 101, 60), nil)
    T.equal(Placement.locate({ "flat", "upstairs" }, function(id) return ZONES[id] end, function(id) return id ~= "flat" end, 101, 101, 50.9), nil)
end)

T.test("overlap with other furniture is flagged but allowed", function()
    T.wait(1)
    local s = setup()
    s.int:add("flat", "prop_sofa", 101, 101, 50, 0)
    s.run(0.5)
    s.ed:begin_new("flat", "prop_sofa")
    s.aim(101.5, 101)
    s.run(0.5)
    T.equal(s.ed:status().overlap, 1)
    s.aim(101, 103)
    s.run(0.5)
    T.equal(s.ed:status().overlap, 0)
    s.aim(101.5, 101)
    s.run(0.5)
    T.equal(s.ed:act("confirm").ok, true)
end)

T.test("a model with its origin in the middle sits on the floor, and on a table top", function()
    T.wait(1)
    local s = setup()
    s.ed:begin_new("flat", "prop_lamp")
    s.aim(101, 101, 50)
    s.run(0.5)
    T.truthy(s.w.at("prop_lamp", 101, 101, 50.3) ~= nil)
    s.aim(101, 101, 50.75)            -- the top of a table
    s.run(0.1)
    T.truthy(s.w.at("prop_lamp", 101, 101, 51.05) ~= nil)
end)

T.test("looking at the sky: the item stands on what is under it, not half in a slab", function()
    T.wait(1)
    local s = setup()
    T.truthy(s.ed:begin_new("flat", "prop_sofa"))
    s.aim(101, 101)
    s.run(0.5)
    local real = s.w.port.ray
    -- Nothing far away ; a slab 40 cm over the ground, which only a look straight down meets.
    s.w.port.ray = function(ax, ay, az, bx, by, bz) if ax == bx and ay == by and az > 50.4 and bz < 50.4 then return ax, ay, 50.4, 1 end end
    s.run(0.2)
    T.truthy(math.abs(s.ed.t.z - 50.4) < 0.001, tostring(s.ed.t.z))
    s.w.port.ray = real
end)

T.test("looking at the sky: the item stays as far as it was, and comes nearer when there is nothing under it", function()
    T.wait(1)
    local s = setup()
    T.truthy(s.ed:begin_new("flat", "prop_sofa"))
    s.aim(101, 101)
    s.run(0.5)
    local real, edge = s.w.port.ray, math.huge
    local t = s.ed.t
    -- Nothing far away ; the ground of a balcony, until so many metres from the camera.
    local eye_x, eye_y = 100, 98
    s.w.port.ray = function(ax, ay, az, bx, by, bz)
        if ax ~= bx or ay ~= by then return end
        if math.sqrt((ax - eye_x) ^ 2 + (ay - eye_y) ^ 2) <= edge then return ax, ay, 50, 1 end
    end
    local function far() return math.sqrt((t.x - eye_x) ^ 2 + (t.y - eye_y) ^ 2) end
    t.far = 4.2
    s.run(0.2)
    T.truthy(math.abs(far() - 4.2) < 0.01, "as far as it was: " .. far())
    edge = 2.5
    s.run(0.2)
    T.truthy(math.abs(far() - 2) < 0.01, "on this side of the rail: " .. far())
    T.truthy(math.abs(t.z - 50) < 0.01, tostring(t.z))
    edge = -1
    s.run(0.2)
    T.truthy(math.abs(far() - 3) < 0.01 and math.abs(t.z - 50) < 0.01, "nothing anywhere: before him, at the height it had: " .. far() .. " " .. t.z)
    s.w.port.ray = real
end)

T.test("aiming at the top of a high front: the item is on the ground before it", function()
    T.wait(1)
    local s = setup()
    s.w.yaw, s.w.pitch = 0, 0
    s.ed:begin_new("flat", "prop_sofa")
    s.aim(100, 103.9, 56.5, 0)          -- a front hit 6.5 m over the ground
    local old = s.w.port.ray
    s.w.port.ray = function(ax, ay, az, bx, by, bz)
        if ax == bx and ay == by then if az > 50 and bz <= 50 then return ax, ay, 50, 1 end return nil end
        return old(ax, ay, az, bx, by, bz)
    end
    s.run(0.5)
    T.truthy(math.abs(s.ed.t.z - 50) < 0.01, "height " .. tostring(s.ed.t.z))
    s.w.port.ray = old
end)

T.test("aiming at a wall keeps the item in front of it, on the floor", function()
    T.wait(1)
    local s = setup()
    s.w.yaw, s.w.pitch = 0, 0
    s.ed:begin_new("flat", "prop_sofa")
    s.aim(100, 103.9, 51.2, 0)          -- a wall hit at eye height
    s.w.port.ray = (function(old)
        return function(ax, ay, az, bx, by, bz)
            if ax == bx and ay == by then return ax, ay, 50, 1 end   -- straight down: the floor
            return old(ax, ay, az, bx, by, bz)
        end
    end)(s.w.port.ray)
    s.run(0.5)
    local o = s.w.at("prop_sofa", 100, 103.43, 50, 0.005)       -- its back 2 cm from the wall
    T.truthy(o ~= nil)
end)

T.test("grid, steps and turn steps: values, cycling, and they are remembered", function()
    T.wait(1)
    local s = setup()
    s.ed:begin_new("flat", "prop_sofa")
    T.equal(s.ed:status().step, 0.10) T.equal(s.ed:status().turn, 15)
    s.ed:act("step") T.equal(s.ed:status().step, 0.50)
    s.ed:act("step") s.ed:act("step") T.equal(s.ed:status().step, 0.01)
    s.ed:act("turn_step") s.ed:act("turn_step") T.equal(s.ed:status().turn, 90)
    s.ed:act("rot_left")
    T.near(s.ed:status().heading % 90, 0, 1e-6)
    s.ed:act("step") s.ed:act("step") s.ed:act("step")      -- 0.50 m
    s.ed:act("grid")
    s.aim(101.37, 100.81)
    s.run(0.2)
    T.truthy(s.w.at("prop_sofa", 101.5, 101, 50) ~= nil)
    s.ed:act("cancel")
    s.start()
    T.equal(s.ed.grid, true)
    s.run(0.6)
    s.ed:begin_new("flat", "prop_sofa")
    T.equal(s.ed:status().step, 0.50) T.equal(s.ed:status().turn, 90)
end)

T.test("reset puts the item straight and back on the floor; collision can be switched off", function()
    T.wait(1)
    local s = setup()
    s.ed:begin_new("flat", "prop_sofa")
    s.aim(101, 101)
    s.run(0.3)
    s.ed:act("mode")
    s.ed:act("up") s.ed:act("up") s.ed:act("up")
    s.ed:act("rot_left")
    s.ed:act("reset")
    local st = s.ed:status()
    T.near(st.lift, 0, 1e-9) T.near(st.heading % 90, 0, 1e-6)
    s.ed:act("ghost")
    T.equal(s.ed:status().ghost, true)
    local r = s.ed:act("confirm")
    s.run(0.2)
    T.equal(s.int:get("flat", r.uid).ghost, true)
    T.near(s.int:get("flat", r.uid).z, 50, 1e-6)
    T.equal(s.w.at("prop_sofa", 101, 101, 50).solid, false)
end)

T.test("held keys repeat, a key held when the editor opens does nothing until released", function()
    T.wait(1)
    local s = setup()
    s.ed:begin_new("flat", "prop_sofa")
    s.aim(101, 101)
    s.run(0.3)
    local held = { confirm = true }
    local function down(n) return held[n] == true end
    s.ed:swallow(down, { "confirm", "cancel" })
    s.ed:keys(0.05, down)
    T.equal(s.ed:active(), true)             -- the Enter that picked the model did not validate
    held = { right = true }
    local h0 = s.ed:status().heading
    s.ed:keys(0.05, down)
    T.near((h0 - s.ed:status().heading) % 360, 15, 1e-6)
    for _ = 1, 5 do s.ed:keys(0.05, down) end            -- 0.25 s held: no repeat yet
    T.near((h0 - s.ed:status().heading) % 360, 15, 1e-6)
    for _ = 1, 4 do s.ed:keys(0.05, down) end            -- past 0.35 s: repeats
    T.truthy((h0 - s.ed:status().heading) % 360 >= 30 - 1e-6)
    held = { options = true }
    T.equal(s.ed:keys(0.05, down), "options")
    T.equal(s.ed:keys(0.05, down), nil)
    held = {}
    s.ed:keys(0.05, down)
    held = { confirm = true }
    s.ed:keys(0.05, down)
    T.equal(s.ed:active(), false)
    T.equal(s.int:count("flat"), 1)
end)

T.test("the editor closes by itself when the property is lost or the player walks away, and leaves nothing", function()
    T.wait(1)
    local s = setup()
    s.ed:begin_new("flat", "prop_sofa")
    s.aim(101, 101)
    s.run(0.5)
    s.owned.flat = false
    s.run(0.2)
    T.equal(s.ed:active(), false)
    T.equal(s.done[#s.done].code, "blocked")
    s.run(1)
    T.equal(s.w.count(), 0)
    s.owned.flat = true
    s.run(0.6)
    s.ed:begin_new("flat", "prop_sofa")
    s.run(0.3)
    s.w.aim = nil
    s.w.player = { x = 160, y = 98, z = 50 }
    s.ed:act("mode")
    s.run(0.2)
    T.equal(s.ed:active(), false)
    T.equal(s.done[#s.done].code, "too_far")
end)

T.test("a model the game does not have cannot be validated, and says why", function()
    T.wait(1)
    local s = setup()
    s.w.invalid.prop_ghost_model = true
    s.ed:begin_new("flat", "prop_ghost_model")
    s.aim(101, 101)
    s.run(0.5)
    T.equal(s.ed:act("confirm"), nil)
    T.truthy(s.ed:status().message:find("does not have this piece", 1, true) ~= nil)
    s.ed:act("cancel")
    T.equal(s.int:count("flat"), 0)
end)

T.test("nothing can be started in a property that is not ours", function()
    T.wait(1)
    local s = setup()
    s.owned.upstairs = false
    local ok, why = s.ed:begin_new("upstairs", "prop_sofa")
    T.equal(ok, false) T.equal(why, "not_owned")
    T.equal(s.ed:active(), false)
end)

T.test("quarter turn and reset square the item to the property's walls, not to north", function()
    T.wait(1)
    local old = FRAMES.flat.heading
    FRAMES.flat.heading = 0.698                     -- a room turned 40 degrees, as at The Borough
    local s = setup()
    s.ed:begin_new("flat", "prop_sofa")
    s.aim(100.5, 100.5)
    s.run(0.3)
    s.ed:act("mode")
    s.ed:act("reset")
    local function off()                            -- how far the heading is from a wall direction, in degrees
        local d = (s.ed:status().heading - math.deg(0.698)) % 90
        return math.min(d, 90 - d)
    end
    T.near(off(), 0, 0.06)
    local h1 = s.ed:status().heading
    s.ed:act("quarter")
    T.near(off(), 0, 0.06)
    T.near((s.ed:status().heading - h1) % 360, 90, 0.11)
    s.ed:act("rot_left")
    T.truthy(off() > 1)
    s.ed:act("quarter")
    T.near(off(), 0, 0.06)
    s.ed:act("cancel")
    FRAMES.flat.heading = old
end)

T.test("against the nearest wall: the item turns square, touches the real wall and stays there", function()
    T.wait(1)
    local s = setup()
    s.w.yaw, s.w.pitch = 0, 0
    -- a room with real walls at x 95 and 105, y 96 and 104; rays straight down find the floor
    s.w.port.ray = function(ax, ay, az, bx, by, bz)
        if ax == bx and ay == by then return ax, ay, 50, 1 end
        if s.no_walls then return nil end
        local dx, dy = bx - ax, by - ay
        local best
        for _, wall in ipairs({ { "x", 95 }, { "x", 105 }, { "y", 96 }, { "y", 104 } }) do
            local d, a = wall[1] == "x" and dx or dy, wall[1] == "x" and ax or ay
            if math.abs(d) > 1e-9 then
                local k = (wall[2] - a) / d
                if k > 0 and k <= 1 and (not best or k < best) then best = k end
            end
        end
        if not best then return nil end
        return ax + dx * best, ay + dy * best, az, 0
    end
    s.ed:begin_new("flat", "prop_sofa")
    s.w.aim = nil
    s.ed.t.x, s.ed.t.y, s.ed.t.z, s.ed.t.mode = 102, 103, 50, "precise"
    s.ed.t.h = G.rad(200)                                  -- crooked
    s.ed:act("wall")
    s.run(0.4)
    local st = s.ed:status()
    T.equal(st.mode, "precise") T.equal(st.no_wall, false)
    T.near(st.heading % 90, 0, 0.11)
    T.near(s.ed.t.x, 102, 0.001)                           -- it did not slide along the wall
    T.near(s.ed.t.y, 104 - 0.45 - Placement.WALL_GAP, 0.001)
    T.truthy(s.w.at("prop_sofa", 102, 104 - 0.47, 50, 0.03) ~= nil)
    -- turned a quarter, the long side now points at the wall: asked again, it backs off to touch with its end
    s.ed:act("quarter") s.ed:act("wall")
    T.near(s.ed.t.y, 104 - 1 - Placement.WALL_GAP, 0.001)
    s.ed:act("confirm")
    T.equal(s.int:count("flat"), 1)
    -- no wall in reach: the item is only put square, and the editor says so
    s.no_walls = true
    s.ed:begin_new("flat", "prop_sofa")
    s.ed.t.x, s.ed.t.y, s.ed.t.mode, s.ed.t.h = 100, 100, "precise", G.rad(33)
    s.ed:act("wall")
    T.equal(s.ed:status().no_wall, true)
    T.near(s.ed.t.x, 100, 0.001) T.near(s.ed:status().heading % 90, 0, 0.11)
end)

-- A room of 10 x 8 m with real walls and a floor, for the magnet.
local function room(s)
    function s.w.port.ray(ax, ay, az, bx, by, bz)
        local best, x, y, z, n
        local function plane(a, b, at, nz)
            if (a - at) * (b - at) < 0 then
                local t = (at - a) / (b - a)
                if not best or t < best then best, x, y, z, n = t, ax + (bx - ax) * t, ay + (by - ay) * t, az + (bz - az) * t, nz end
            end
        end
        plane(ax, bx, 95, 0) plane(ax, bx, 105, 0) plane(ay, by, 96, 0) plane(ay, by, 104, 0) plane(az, bz, 50, 1)
        return x, y, z, n
    end
    -- the view from (100, 98) that hits the floor at (x, y)
    function s.look(x, y)
        local dx, dy = x - 100, y - 98
        s.w.yaw, s.w.pitch = math.atan2(-dx, dy), -math.atan2(1.6, math.sqrt(dx * dx + dy * dy))
        s.run(0.2)
    end
end
local function place(s, model, x, y, h)
    local uid = assert(s.int:add("flat", model, x, y, 50, h or 0))
    s.run(0.4)
    return uid
end

T.test("magnet: a new piece goes against the wall it is taken to, its back to it, and lets go when taken away", function()
    T.wait(1)
    local s = setup()
    room(s)
    s.ed:begin_new("flat", "prop_sofa")
    s.look(100.5, 103.4)
    local t = s.ed.t
    T.near(t.h, 0, 1e-6)                                -- its front (-Y) to the player
    T.near(t.y, 104 - 0.02 - 0.45, 1e-6)
    T.equal(s.ed:status().snapped, true)
    s.look(100.5, 102)
    T.near(t.y, 102, 0.01) T.equal(s.ed:status().snapped, false)
    -- the wall on the right: it turns its back to that one, and leaves no hole in the corner
    s.look(104.5, 98.6)
    T.near(math.abs(G.delta(t.h, -math.pi / 2)), 0, 1e-6)
    T.near(t.x, 105 - 0.02 - 0.45, 1e-6)
    -- turned by hand, it keeps its turn whatever the player looks at
    s.ed:act("rot_left")
    local h = t.h
    s.look(100, 102) T.equal(t.h, h)
    -- switched off, nothing is pulled ; the choice is kept
    s.ed:act("magnet") s.ed:act("reset")
    s.look(100.5, 103.4)
    T.near(t.y, 103.4, 0.01) T.equal(s.prefs.magnet, false)
    s.start()
    T.equal(s.ed.magnet, false)
end)

T.test("magnet: side by side with a piece, in line with it, and in the middle of a table", function()
    T.wait(1)
    local s = setup()
    room(s)
    place(s, "prop_sofa", 101, 101)
    s.ed:begin_new("flat", "prop_sofa")
    s.look(98.9, 101.05)                                -- 10 cm from touching, 5 cm out of line
    T.near(s.ed.t.x, 99, 1e-6) T.near(s.ed.t.y, 101, 1e-6)
    s.look(101.05, 102.6)                               -- behind it: in line, not touching
    T.near(s.ed.t.x, 101, 1e-6) T.near(s.ed.t.y, 102.6, 0.01)
    local n, guide = 0, 0
    s.ed:lines(function(_, _, _, _, _, what) if what == "guide" then guide = guide + 1 else n = n + 1 T.equal(what, "good") end end)
    T.equal(n, 4) T.equal(guide, 1)
    -- a lamp on it (its top is 0.8 m high): the middle
    s.ed:cancel()
    s.ed:begin_new("flat", "prop_lamp")
    s.w.port.ray = function(_, _, az, _, _, bz) if az > bz then return 101.04, 101.05, 50.8, 1 end end
    s.run(0.2)
    T.near(s.ed.t.x, 101, 1e-6) T.near(s.ed.t.y, 101, 1e-6) T.near(s.ed.t.z, 50.8 + 0.3, 1e-6)
end)

T.test("magnet: a piece picked up does not move by itself; a home turned to the map has the same walls", function()
    T.wait(1)
    local s = setup()
    room(s)
    local uid = place(s, "prop_sofa", 101, 102.4)
    place(s, "prop_sofa", 101.05, 100.6)                -- 5 cm out of line
    T.truthy(s.ed:begin_edit("flat", uid, { carry = true }))
    s.look(101, 102.4)
    T.near(s.ed.t.x, 101, 1e-6)
    s.look(101, 102.8)
    T.near(s.ed.t.x, 101.05, 1e-6)
    -- pure maths: the same scene turned by any angle gives the same shift
    local Snap = require("vcl_placement_snap")
    for _, base in ipairs({ 0, 0.7, 2.5, -1.2 }) do
        local function at(u, v, h) return { x = u * math.cos(base) - v * math.sin(base), y = u * math.sin(base) + v * math.cos(base), hx = 1, hy = 0.4, heading = base + h, zmin = 0, zmax = 1 } end
        local near, out = {}, {}
        T.truthy(Snap.add(near, at(0, 0, 0), base))
        T.equal(Snap.add(near, at(0, 0, 0.3), base), false)
        local u, v, hu, hv = Snap.along(at(1.5, 0.02, math.pi / 2), base)
        T.near(hu, 0.4, 1e-9) T.near(hv, 1, 1e-9)
        Snap.find(u, v, hu, hv, 0, 1, near, nil, out)
        T.near(out.du, -0.1, 1e-9) T.near(out.dv, -0.02, 1e-9)
    end
end)

T.test("face the room: the back to the nearest wall, then the other way round when asked again", function()
    T.wait(1)
    local s = setup()
    room(s)
    s.ed:begin_new("flat", "prop_sofa")
    s.look(102, 100)
    s.ed:act("mode")
    s.ed.t.x, s.ed.t.y = 95.8, 100
    s.ed:act("face")
    T.near(math.abs(G.delta(s.ed.t.h, math.pi / 2)), 0, 1e-6)       -- its front, (sin h, -cos h), to +x
    s.ed:act("face")
    T.near(math.abs(G.delta(s.ed.t.h, -math.pi / 2)), 0, 1e-6)
end)

T.test("a piece carries what stands on it, and with its chairs when asked, as one step", function()
    T.wait(1)
    MODELS.prop_chair = { name = "Chair", bb_min = { -0.25, -0.25, 0 }, bb_max = { 0.25, 0.25, 0.9 } }
    local s = setup()
    local table_ = place(s, "prop_sofa", 100, 100)
    local vase = s.int:add("flat", "prop_lamp", 100.5, 100, 51.1, 0)
    local chair = place(s, "prop_chair", 100, 99.2)
    local far = place(s, "prop_chair", 103, 102)
    T.equal(#s.ed:gather("flat", table_), 1)
    T.equal(#s.ed:gather("flat", table_, true), 2)
    T.equal(s.ed:gather("flat", chair, true), nil, "a chair does not take the table")
    local steps = s.int:steps("flat")
    T.truthy(s.ed:begin_edit("flat", table_, { with = "around" }))
    T.equal(s.ed:status().with, 2)
    s.ed:shift(101, 101, 50)
    s.ed.t.h = math.pi / 2
    T.equal(s.ed:act("confirm").with, 2)
    local function at(uid, x, y) local it = s.int:get("flat", uid) T.near(it.x, x, 0.011) T.near(it.y, y, 0.011) end
    at(table_, 101, 101) at(vase, 101, 101.5) at(chair, 101.8, 101) at(far, 103, 102)
    T.equal((s.int:steps("flat")), steps + 1)
    s.int:undo()
    at(table_, 100, 100) at(vase, 100.5, 100) at(chair, 100, 99.2)
    -- the table fits, its chair would be outside: nothing moves
    T.truthy(s.ed:begin_edit("flat", table_, { with = "around" }))
    s.ed:shift(100, 96.5, 50)
    T.equal(s.ed:act("confirm"), nil)
    T.truthy(s.ed:status().message:find("outside", 1, true))
    s.ed:cancel()
    at(table_, 100, 100) at(chair, 100, 99.2)
end)

T.test("in a doorway: said, allowed, and not for a rug; the outline says it too", function()
    T.wait(1)
    MODELS.prop_rug = { name = "Rug", bb_min = { -1, -0.7, 0 }, bb_max = { 1, 0.7, 0.02 } }
    local s = setup()
    room(s)
    s.ed.keep_clear = function() return { { x = 101, y = 101, hx = 0.5, hy = 0.5, heading = 0, zmin = 50, zmax = 52 } } end
    s.ed:begin_new("flat", "prop_sofa")
    s.look(101, 101.2) s.run(0.4)
    T.equal(s.ed:status().message, "In the way of a door. You can still place it.")
    s.ed:lines(function(_, _, _, _, _, what) T.equal(what, "warn") end)
    s.ed:cancel()
    s.ed:begin_new("flat", "prop_rug")
    s.run(0.4)
    T.equal(s.ed:status().message, nil)
end)

T.test("carrying a piece past fifty others asks for very little memory at each frame", function()
    T.wait(1)
    local s = setup()
    room(s)
    for i = 0, 49 do s.int:add("flat", "prop_lamp", 96 + i % 10 * 0.9, 97 + math.floor(i / 10) * 1.2, 50.3, 0, 0) end
    s.run(1)
    s.ed:begin_new("flat", "prop_sofa")
    s.look(101, 101)
    T.wait(0.1)
    local tick = s.ed.tick
    for _ = 1, 30 do tick(s.ed, 0.004) end
    local before = gcinfo()
    for _ = 1, 60 do tick(s.ed, 0.001) end
    local each = (gcinfo() - before) / 60
    T.truthy(each < 1.5, "KiB a frame: " .. each)
end)
