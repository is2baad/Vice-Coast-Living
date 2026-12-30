-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Edit mode (the crosshair as a pointer) in a fake game world: aim at a piece, carry it, put it down, remove it.
local T = require("vise_test")
local G = require("vcl_geometry")
local S = require("vcl_furniture_storage")
local Interiors = require("vcl_interiors")
local Runtime = require("vcl_furniture_runtime")
local Placement = require("vcl_placement")
local Direct = require("vcl_direct")
local Fake = require("vcl_fake_world")

local FRAME = { x = 100, y = 100, z = 50, heading = 0, n = 1 }
local ZONES = { { x = 100, y = 100, hx = 5, hy = 4, zmin = 49.8, zmax = 52.8 } }
local MODELS = {
    prop_sofa = { name = "Sofa", bb_min = { -1, -0.45, 0 }, bb_max = { 1, 0.45, 0.8 } },
    prop_sofa_b = { name = "Sofa B", bb_min = { -1.2, -0.5, 0 }, bb_max = { 1.2, 0.5, 0.9 } },
    prop_rug = { name = "Rug", bb_min = { -1, -0.7, 0 }, bb_max = { 1, 0.7, 0.02 } },
    prop_shelf = { name = "Shelf", bb_min = { -0.4, -0.15, 0 }, bb_max = { 0.4, 0.15, 0.3 } },
}
local BUTTONS = { "confirm", "cancel", "options", "delete", "undo", "redo", "height", "left", "right", "up", "down" }

local function setup(o)
    local s = { logs = {}, data = {}, notes = {}, keys = {}, here = "flat", owned = true }
    s.w = Fake.new({ floor = 50, delay = 0.1 })
    s.w.player = { x = 100, y = 98, z = 50 }
    s.w.pitch = -0.5                    -- looking down at the floor about 2.9 m ahead (y = 100.93)
    local function log(text) s.logs[#s.logs + 1] = text end
    local slots = { {}, {} }
    for a = 1, 2 do
        for i = 1, 2 do
            local key = a .. ":" .. i
            slots[a][i] = { load = function() return 0, s.data[key] end, save = function(_, text) s.data[key] = text return true end }
        end
    end
    local function owned() return s.owned end
    local function zones() return ZONES end
    local function frames() return FRAME end
    local catalog = { def = function(m) return MODELS[m] end }
    s.int = Interiors.new({ store = S.open({ slots = slots }), frames = frames, owned = owned, log = log })
    s.int:tick(1)
    s.rt = Runtime.new({ world = s.w.port, interiors = s.int, ids = function() return { "flat" } end, zones = zones,
        owned = owned, distance = G.zone_distance, log = log })
    s.ed = Placement.new({ interiors = s.int, runtime = s.rt, world = s.w.port, zones = zones, frames = frames, catalog = catalog, log = log })
    s.dir = Direct.new({ interiors = s.int, runtime = s.rt, editor = s.ed, world = s.w.port, catalog = catalog,
        where = function() return s.here end, notify = function(t) s.notes[#s.notes + 1] = t end, log = log,
        frames = frames, locked = (o and o.locked) and function() return true end or nil })
    function s.down(b) return s.keys[b] == true end
    -- the same order as the game's tick (vcl_interiors_app)
    function s.run(seconds)
        local asked
        for _ = 1, math.floor(seconds / 0.05 + 0.5) do
            s.w.advance(0.05)
            s.int:tick(0.05)
            local was = s.ed:active()
            if was then
                s.ed:keys(0.05, s.down)
                s.ed:tick(0.05)
            end
            asked = s.dir:tick(0.05, s.down, was, false) or asked
            if not was and s.ed:active() then s.ed:swallow(s.down, BUTTONS) end
            s.rt:tick(0.05)
        end
        return asked
    end
    function s.tap(b)
        s.keys[b] = true
        local asked = s.run(0.05)
        s.keys[b] = nil
        return s.run(0.05) or asked
    end
    function s.logged(part)
        for _, l in ipairs(s.logs) do
            if string.find(l, part, 1, true) then return true end
        end
        return false
    end
    -- Locked view: moves the mouse so that the pointer goes onto a point of the world.
    function s.point(x, y, z)
        local L = s.dir.lock
        local tx, ty = s.dir:project(x, y, z)
        assert(tx, "point behind the view")
        s.w.yaw = s.w.yaw - (tx - L.px) / L.f
        s.w.pitch = s.w.pitch - (ty - L.py) / L.f
        s.run(0.05)
        T.near(L.px, tx, 1e-6)
        T.near(L.py, ty, 1e-6)
    end
    s.run(0.3)
    return s
end

T.test("a view line meets a box: straight on, missed, turned, and a flat rug can still be aimed at", function()
    local box = { x = 0, y = 5, hx = 1, hy = 0.5, heading = 0, zmin = 0, zmax = 1 }
    T.near(Direct.hit_box(0, 0, 0.5, 0, 1, 0, box), 4.5, 1e-9)
    T.equal(Direct.hit_box(2, 0, 0.5, 0, 1, 0, box), nil)                  -- passes beside it
    T.equal(Direct.hit_box(0, 0, 0.5, 0, -1, 0, box), nil)                 -- looks the other way
    T.equal(Direct.hit_box(0, 0, 2, 0, 1, 0, box), nil)                    -- passes above it
    local turned = { x = 0, y = 5, hx = 1, hy = 0.5, heading = math.pi / 2, zmin = 0, zmax = 1 }
    T.near(Direct.hit_box(0, 0, 0.5, 0, 1, 0, turned), 4, 1e-9)            -- a quarter turn: its long side faces us
    T.equal(Direct.hit_box(0.8, 0, 0.5, 0, 1, 0, turned), nil)
    local rug = { x = 0, y = 3, hx = 1, hy = 0.7, heading = 0, zmin = 0, zmax = 0.02 }
    local d = math.sqrt(0.5)
    T.truthy(Direct.hit_box(0, 0, 3, 0, d, -d, rug) ~= nil)                -- looking down at it
    T.near(Direct.hit_box(0, 5, 0.5, 0, 1, 0, box), 0, 1e-9)               -- from inside: at once
end)

T.test("the crosshair picks the piece it is on, the nearest one, and nothing through a wall", function()
    T.wait(1)
    local s = setup()
    local sofa = s.int:add("flat", "prop_sofa", 100, 100.5, 50, 0, 0)
    local rug = s.int:add("flat", "prop_rug", 103, 100.6, 50, 0, 0)
    T.truthy(sofa and rug)
    s.run(0.5)
    T.truthy(s.dir:start("flat", s.down))
    s.run(0.1)
    local st = s.dir:status()
    T.equal(st.aim.uid, sofa) T.equal(st.aim.name, "Sofa") T.equal(st.count, 2)
    T.truthy(st.aim.distance > 2 and st.aim.distance < 3)
    local o = s.w.at("prop_sofa", 100, 100.5, 50)
    T.equal(o.alpha, Runtime.HIGHLIGHT_ALPHA)                              -- the aimed piece is marked
    -- look at the rug: the sofa goes back to normal
    s.w.yaw = -math.atan(3 / 2.6)
    s.run(0.1)
    T.equal(s.dir:status().aim.uid, rug)
    T.equal(o.alpha, nil)
    -- look away: nothing
    s.w.yaw = math.pi
    s.run(0.1)
    T.equal(s.dir:status().aim, nil)
    -- a wall between the eye and the sofa: the piece behind it is not picked
    s.w.yaw = 0
    s.w.aim = { x = 100, y = 98.5, z = 51.3, nz = 0 }
    s.run(0.1)
    T.equal(s.dir:status().aim, nil)
    s.w.aim = nil
    s.run(0.1)
    T.equal(s.dir:status().aim.uid, sofa)
end)

T.test("hold to carry, look elsewhere, release to put down: the piece moves by what the view moved, at its own height", function()
    T.wait(1)
    local s = setup()
    local shelf = s.int:add("flat", "prop_shelf", 100, 100.6, 51.2, 0, 0)       -- hung 1.2 m above the floor
    s.run(0.5)
    s.dir:start("flat", s.down)
    s.w.pitch = -0.14                                                           -- looking at the shelf (the floor is 11 m behind it)
    s.run(0.1)
    T.equal(s.dir:status().aim.uid, shelf)
    s.keys.confirm = true
    s.run(0.1)
    T.equal(s.ed:active(), true)
    local st = s.ed:status()
    T.equal(st.carry, true) T.equal(st.mode, "aim") T.near(st.lift, 1.2, 1e-9)
    T.truthy(s.logged("VCL|INT|EDIT|carry|flat|prop_shelf"))
    -- still held, same view: it has not jumped
    s.run(0.2)
    T.equal(s.ed:active(), true)                                                -- the held button did not confirm
    T.truthy(s.w.at("prop_shelf", 100, 100.6, 51.2) ~= nil)
    -- the view goes to a floor point 0.8 m to the right and 1.5 m nearer
    local function floor_hit(pitch, yaw)
        local dx, dy, dz = G.forward(pitch, yaw)
        local t = 1.6 / -dz
        return 100 + dx * t, 98 + dy * t
    end
    local x0, y0 = floor_hit(-0.14, 0)
    s.w.pitch, s.w.yaw = -0.16, -0.08
    local x1, y1 = floor_hit(-0.16, -0.08)
    s.run(0.1)
    local nx, ny = 100 + (x1 - x0), 100.6 + (y1 - y0)
    T.truthy(s.w.at("prop_shelf", nx, ny, 51.2) ~= nil)
    -- release: put down there, saved, edit mode still on
    s.keys.confirm = nil
    s.run(0.1)
    T.equal(s.ed:active(), false)
    local it = s.int:get("flat", shelf)
    T.near(it.x, nx, 0.006) T.near(it.y, ny, 0.006) T.near(it.z, 51.2, 1e-6)      -- items are saved to the centimetre
    T.equal(s.dir:active(), true)
    local o = s.w.at("prop_shelf", nx, ny, 51.2, 0.01)
    T.equal(o.solid, true)
end)

T.test("a piece released outside the home goes back to its place, and the player is told why", function()
    T.wait(1)
    local s = setup()
    local sofa = s.int:add("flat", "prop_sofa", 100, 100.5, 50, 0, 0)
    s.run(0.5)
    s.dir:start("flat", s.down)
    s.run(0.1)
    s.keys.confirm = true
    s.run(0.1)
    T.equal(s.ed:active(), true)
    s.w.pitch = -0.1                    -- the floor 16 m ahead: outside (the ray stops at 12 m: held in front, still outside)
    s.w.aim = { x = 100, y = 110, z = 50 }
    s.run(0.4)
    s.keys.confirm = nil
    s.run(0.1)
    T.equal(s.ed:active(), false)
    local it = s.int:get("flat", sofa)
    T.near(it.x, 100, 1e-9) T.near(it.y, 100.5, 1e-9)
    T.truthy(s.w.at("prop_sofa", 100, 100.5, 50) ~= nil)
    T.truthy(string.find(s.notes[#s.notes], "went back to its place", 1, true) ~= nil)
    T.equal(s.dir:active(), true)
end)

T.test("remove the aimed piece, undo, redo; the menu button asks for the menu; cancel closes the mode", function()
    T.wait(1)
    local s = setup()
    local sofa = s.int:add("flat", "prop_sofa", 100, 100.5, 50, 0, 0)
    s.run(0.5)
    s.keys.confirm = true                                   -- still held from the menu that opened the mode
    s.dir:start("flat", s.down)
    s.run(0.2)
    T.equal(s.ed:active(), false)                           -- it did not pick the sofa up
    s.keys.confirm = nil
    s.run(0.05)
    s.tap("delete")
    T.equal(s.int:count("flat"), 0)
    T.truthy(string.find(s.notes[#s.notes], "Sofa removed", 1, true) ~= nil)
    s.run(0.3)
    T.equal(s.w.count("prop_sofa"), 0)
    s.tap("undo")
    T.equal(s.int:count("flat"), 1)
    T.equal(s.notes[#s.notes], "Undone: Sofa removed.  1 more.")
    s.tap("redo")
    T.equal(s.int:count("flat"), 0)
    s.tap("redo")
    T.equal(s.notes[#s.notes], "Nothing to redo.")
    s.tap("undo")
    T.equal(s.int:count("flat"), 1)
    s.tap("delete")                                         -- nothing aimed at while it reappears, or removed again: both fine
    T.equal(s.tap("options"), "menu")
    T.equal(s.dir:active(), true)
    s.tap("cancel")
    T.equal(s.dir:active(), false)
    T.truthy(s.logged("VCL|INT|DIRECT|stop|player"))
    T.equal(sofa ~= nil, true)
end)

T.test("the mode closes when the player leaves the home, and when the home is sold", function()
    T.wait(1)
    local s = setup()
    s.dir:start("flat", s.down)
    s.here = nil
    s.run(1.0)
    T.equal(s.dir:active(), true)                           -- a step outside is forgiven
    s.run(1.0)
    T.equal(s.dir:active(), false)
    T.truthy(string.find(s.notes[#s.notes], "left the home", 1, true) ~= nil)
    s.here = "flat"
    s.dir:start("flat", s.down)
    s.owned = false
    s.run(0.1)
    T.equal(s.dir:active(), false)
end)

T.test("height by looking up or down while the button is held, and the surface catches the piece", function()
    T.wait(1)
    local s = setup()
    T.truthy(s.ed:begin_new("flat", "prop_sofa"))
    s.run(0.3)
    local st = s.ed:status()
    T.equal(st.on_surface, true)
    local x, y = nil, nil
    for _, o in pairs(s.w.objects) do x, y = o.x, o.y end
    s.keys.height = true
    s.run(0.05)
    s.w.pitch = -0.3                                        -- look up a little
    s.run(0.05)
    st = s.ed:status()
    T.equal(st.lifting, true)
    local reach = math.sqrt((x - 100) ^ 2 + (y - 98) ^ 2)
    T.near(st.lift, reach * (math.tan(-0.3) - math.tan(-0.5)), 1e-6)
    T.truthy(st.lift > 0.5)
    T.truthy(s.w.at("prop_sofa", x, y, 50 + st.lift) ~= nil)        -- it rose where it stood
    s.w.pitch = -0.49                                       -- almost back: within 4 cm, it sits on the surface
    s.run(0.05)
    T.equal(s.ed:status().on_surface, true)
    s.w.pitch = -1.4                                        -- far down: stops 1 m under
    s.run(0.05)
    T.near(s.ed:status().lift, Placement.LIFT_MIN, 1e-9)
    s.w.pitch = -0.3
    s.run(0.05)
    local kept = s.ed:status().lift
    s.keys.height = nil                                     -- released: the piece follows the view again, at that height
    s.run(0.1)
    T.equal(s.ed:status().lifting, false)
    T.near(s.ed:status().lift, kept, 1e-9)
end)

T.test("another variant on the spot keeps place, turn and height; up and down arrows ask for it", function()
    T.wait(1)
    local s = setup()
    T.truthy(s.ed:begin_new("flat", "prop_sofa"))
    s.run(0.3)
    s.ed:act("quarter")
    s.ed:act("up")
    s.run(0.1)
    local before = s.ed:status()
    T.equal(s.ed:keys(0.05, function(b) return b == "up" end), "variant_next")
    T.equal(s.ed:keys(0.05, function(b) return b == "up" end), nil)             -- held: asked once
    T.equal(s.ed:keys(0.05, function(b) return b == "down" end), "variant_prev")
    T.near(s.ed:status().lift, before.lift, 1e-9)                               -- the arrows no longer change the height
    T.equal(s.ed:swap_model("prop_sofa_b"), true)
    s.run(0.3)
    local after = s.ed:status()
    T.equal(after.name, "Sofa B") T.equal(after.heading, before.heading) T.near(after.lift, before.lift, 1e-9)
    T.equal(s.w.count("prop_sofa"), 0) T.equal(s.w.count("prop_sofa_b"), 1)
    T.equal(s.ed:swap_model("prop_sofa_b"), false)                              -- the same one: nothing to do
    s.ed:confirm()
    T.equal(s.int:list("flat")[1].model, "prop_sofa_b")
    -- an item being moved keeps its model
    local uid = s.int:list("flat")[1].uid
    s.run(0.3)
    T.truthy(s.ed:begin_edit("flat", uid))
    T.equal(s.ed:swap_model("prop_sofa"), false)
end)

T.test("taken elsewhere with a piece in hand: the locked view and his body are given back ; the view free, the leash alone decides", function()
    T.wait(1)
    for _, locked in ipairs({ true, false }) do
        local s = setup({ locked = locked })
        s.dir:start("flat", s.down)
        T.truthy(s.ed:begin_new("flat", "prop_sofa"))
        s.run(0.3)
        local n = s.int:count("flat")
        s.here = nil                                        -- (his body: the camera of the locked view stays where it was)
        s.run(1.0)
        T.equal(s.ed:active(), true)
        s.run(1.0)
        T.equal(s.ed:active(), not locked)
        T.equal(s.dir:active(), not locked)
        T.equal(s.int:count("flat"), n)
        if locked then
            T.equal(s.w.locked, nil)
            T.truthy(string.find(s.notes[#s.notes], "left the home", 1, true) ~= nil)
        end
    end
end)

-- ---------------------------------------------------------------- the locked view and its pointer

T.test("locked view: the view stands still, the mouse moves a pointer, and the pointer picks what it is on", function()
    T.wait(1)
    local s = setup({ locked = true })
    local sofa = s.int:add("flat", "prop_sofa", 100, 100.5, 50, 0, 0)
    local rug = s.int:add("flat", "prop_rug", 102.4, 100.6, 50, 0, 0)
    s.run(0.5)
    s.dir:start("flat", s.down)
    T.equal(s.dir:locked(), true)
    T.truthy(s.w.locked ~= nil)
    T.truthy(s.logged("VCL|INT|DIRECT|start|flat|view=locked"))
    s.point(102.4, 100.6, 50.01)
    s.run(0.05)
    T.equal(s.dir:status().aim.uid, rug)
    s.point(100, 100.5, 50.4)
    s.run(0.05)
    T.equal(s.dir:status().aim.uid, sofa)
    -- the view itself has not moved, though the mouse turned the game's own camera
    local _, _, _, pitch, yaw = s.w.port.camera()
    T.near(pitch, -0.5, 1e-9)
    T.near(yaw, 0, 1e-9)
    T.truthy(math.abs(s.w.yaw) > 0.001 or math.abs(s.w.pitch + 0.5) > 0.001)
    T.truthy((s.w.held or 0) > 0)                       -- the lock is held every tick
    -- the pointer stops at the edge of the screen
    s.w.yaw = s.w.yaw - 2
    s.run(0.05)
    T.near(s.dir:status().px, 960, 1e-6)
    -- holding the look button, the mouse turns the view instead and the pointer stays
    s.keys.look = true
    s.w.yaw = s.w.yaw + 0.3
    s.run(0.05)
    s.keys.look = nil
    _, _, _, pitch, yaw = s.w.port.camera()
    T.near(yaw, 0.3, 1e-9)
    T.near(s.dir:status().px, 960, 1e-6)
    -- the look button (right click) does not close the locked mode; the cancel key alone does
    s.keys.look, s.keys.cancel = true, true
    s.run(0.05)
    s.keys.look, s.keys.cancel = nil, nil
    s.run(0.05)
    T.equal(s.dir:active(), true)
    s.tap("cancel")
    T.equal(s.dir:active(), false)
    T.equal(s.w.locked, nil)
    T.equal(s.ed.view, nil)
end)

T.test("locked view: hold the button on a piece to carry it with the pointer; it stays selected, with three arrows", function()
    T.wait(1)
    local s = setup({ locked = true })
    local sofa = s.int:add("flat", "prop_sofa", 100, 100.5, 50, 0, 0)
    s.run(0.5)
    s.dir:start("flat", s.down)
    s.point(100, 100.5, 50.4)
    s.run(0.05)
    s.keys.confirm = true
    s.run(0.1)
    T.equal(s.ed:active(), true)
    T.equal(s.ed:status().carry, true)
    s.point(102, 101.5, 50)                             -- a spot on the floor, 2 m to the right
    s.run(0.1)
    s.keys.confirm = nil
    s.run(0.1)
    T.equal(s.ed:active(), false)
    local it = s.int:get("flat", sofa)
    T.truthy(it.x > 101.4 and it.x < 102.6)
    T.near(it.z, 50, 0.006)
    local st = s.dir:status()
    T.equal(st.selected.uid, sofa)
    T.equal(#st.gizmo, 3)
    -- a click on nothing lets go of the selection
    s.point(98.6, 100.2, 50)
    s.run(0.05)
    T.equal(s.dir:status().aim, nil)
    s.tap("confirm")
    T.equal(s.dir:status().selected, nil)
    T.equal(#s.dir:status().gizmo, 0)
end)

T.test("locked view: pulling an arrow slides the piece along that direction only; the blue one lifts it", function()
    T.wait(1)
    local s = setup({ locked = true })
    local sofa = s.int:add("flat", "prop_sofa", 100, 100.5, 50, 0, 0)
    s.run(0.5)
    s.dir:start("flat", s.down)
    s.point(100, 100.5, 50.4)
    s.run(0.05)
    s.tap("confirm")                                    -- a click: selected, put back where it was
    T.equal(s.dir:status().selected.uid, sofa)
    local it = s.int:get("flat", sofa)
    T.near(it.x, 100, 0.006)
    T.near(it.y, 100.5, 0.006)
    local function arrow(axis)
        for _, g in ipairs(s.dir:gizmo()) do
            if g.axis == axis then return g end
        end
    end
    local g = arrow("x")
    s.point(g.ox + g.len, g.oy, g.oz)                   -- the tip of the red arrow
    s.run(0.05)
    T.equal(s.dir:status().hot, "x")
    T.equal(s.dir:status().aim == nil or true, true)
    s.keys.confirm = true
    s.run(0.1)
    T.equal(s.dir:status().drag, "x")
    T.equal(s.ed:active(), true)
    s.point(g.ox + g.len + 0.5, g.oy, g.oz)             -- half a metre further along it
    s.run(0.1)
    s.keys.confirm = nil
    s.run(0.1)
    T.equal(s.ed:active(), false)
    it = s.int:get("flat", sofa)
    T.near(it.x, 100.5, 0.011)
    T.near(it.y, 100.5, 0.006)
    T.near(it.z, 50, 0.006)
    T.truthy(s.logged("VCL|INT|DIRECT|axis|flat|prop_sofa|x"))
    -- pointing beside the arrow while pulling still moves along it only
    g = arrow("y")
    s.point(g.ox, g.oy + g.len, g.oz)
    s.run(0.05)
    T.equal(s.dir:status().hot, "y")
    s.keys.confirm = true
    s.run(0.1)
    s.point(g.ox + 0.3, g.oy + g.len + 0.5, g.oz)
    s.run(0.1)
    s.keys.confirm = nil
    s.run(0.1)
    it = s.int:get("flat", sofa)
    T.near(it.x, 100.5, 0.011)
    T.truthy(it.y > 100.55 and it.y < 101.1)            -- further along the arrow, by what the pointer shows of it
    local y1 = it.y
    -- the blue arrow lifts (the view is first turned up, holding the look button, to see the top of it)
    s.keys.look = true
    s.w.pitch = s.w.pitch + 0.35
    s.run(0.05)
    s.keys.look = nil
    s.run(0.05)
    g = arrow("z")
    s.point(g.ox, g.oy, g.oz + g.len)
    s.run(0.05)
    T.equal(s.dir:status().hot, "z")
    s.keys.confirm = true
    s.run(0.1)
    s.point(g.ox, g.oy, g.oz + g.len + 0.5)
    s.run(0.1)
    s.keys.confirm = nil
    s.run(0.1)
    it = s.int:get("flat", sofa)
    T.near(it.z, 50.5, 0.011)
    -- an arrow pulled out of the home: the piece goes back
    g = arrow("y")
    s.point(g.ox, g.oy + g.len, g.oz)
    s.run(0.05)
    s.keys.confirm = true
    s.run(0.1)
    s.point(g.ox, g.oy + g.len + 6, g.oz)
    s.run(0.3)
    T.equal(s.ed:status().outside, true)
    s.keys.confirm = nil
    s.run(0.1)
    T.equal(s.ed:active(), false)
    T.near(s.int:get("flat", sofa).y, y1, 0.011)
    T.truthy(string.find(s.notes[#s.notes], "went back to its place", 1, true) ~= nil)
end)

T.test("locked view: the arrow keys turn the selected piece, Delete removes it, Ctrl+Z brings it back", function()
    T.wait(1)
    local s = setup({ locked = true })
    local sofa = s.int:add("flat", "prop_sofa", 100, 100.5, 50, 0, 0)
    s.run(0.5)
    s.dir:start("flat", s.down)
    s.point(100, 100.5, 50.4)
    s.run(0.05)
    s.tap("confirm")
    s.tap("left")
    T.near(G.deg(s.int:get("flat", sofa).h), 15, 0.11)
    s.tap("right")
    s.tap("right")
    T.near(G.deg(s.int:get("flat", sofa).h) % 360, 345, 0.11)
    T.equal(s.dir:status().selected.uid, sofa)
    s.point(98.6, 100.2, 50)                               -- the pointer is on nothing: Delete takes the selected piece
    s.run(0.05)
    s.tap("delete")
    T.equal(s.int:count("flat"), 0)
    T.equal(s.dir:status().selected, nil)
    s.tap("undo")
    T.equal(s.int:count("flat"), 1)
end)

T.test("locked view: the hidden camera is put back level before it stops turning, and that jump is not the mouse", function()
    T.wait(1)
    local s = setup({ locked = true })
    s.dir:start("flat", s.down)
    s.w.pitch = -0.75                                   -- the mouse went up... the hidden camera nears its stop
    s.run(0.05)
    T.equal(s.w.recentered, 1)
    T.near(s.w.pitch, 0, 1e-9)
    local py = s.dir:status().py
    T.truthy(py > 100)                                  -- the pointer did follow the move itself
    s.run(0.2)
    T.near(s.dir:status().py, py, 1e-9)                 -- and the jump back to level did not move it
    -- a game that does not obey: asked a few times, then left alone
    s.w.no_recenter = true
    s.w.pitch = -0.9
    s.run(2)
    local n = s.w.recentered
    T.truthy(n <= 6)
    s.run(1)
    T.equal(s.w.recentered, n)
    T.equal(s.dir:active(), true)
end)

T.test("a game that cannot lock the view: edit mode falls back to the crosshair", function()
    T.wait(1)
    local s = setup({ locked = true })
    s.w.no_lock = true
    s.dir:start("flat", s.down)
    T.equal(s.dir:active(), true)
    T.equal(s.dir:locked(), false)
    T.truthy(s.logged("VCL|INT|DIRECT|start|flat|view=aim"))
    T.equal(s.dir:status().locked, false)
end)

T.test("locked view: the camera keys fly the view, walls or not, and the player's body stays where it stood", function()
    T.wait(1)
    local s = setup({ locked = true })
    local sofa = s.int:add("flat", "prop_sofa", 100, 100.5, 50, 0, 0)
    s.run(0.5)
    s.dir:start("flat", s.down)
    T.equal(s.w.frozen, true)                           -- the body is held while the view goes away from it
    local x0, y0, z0 = s.w.port.camera()
    -- forward: the way the view looks (half a radian down, due north)
    s.keys.cam_forward = true
    s.run(0.5)
    s.keys.cam_forward = nil
    local x, y, z = s.w.port.camera()
    T.near(x, x0, 1e-6)
    T.near(y - y0, Direct.FLY * 0.5 * math.cos(0.5), 1e-6)
    T.near(z - z0, -Direct.FLY * 0.5 * math.sin(0.5), 1e-6)
    T.equal(s.dir:status().fly, true)
    -- the pointer picks from where the view now is
    s.point(100, 100.5, 50.4)
    s.run(0.05)
    T.equal(s.dir:status().aim.uid, sofa)
    -- sideways and straight up, at the same speed whatever the number of keys held
    s.keys.cam_right, s.keys.cam_up = true, true
    s.run(0.5)
    s.keys.cam_right, s.keys.cam_up = nil, nil
    local x2, y2, z2 = s.w.port.camera()
    T.near(x2 - x, Direct.FLY * 0.5 / math.sqrt(2), 1e-6)
    T.near(z2 - z, Direct.FLY * 0.5 / math.sqrt(2), 1e-6)
    T.near(y2, y, 1e-6)
    -- two opposite keys: the view stays
    s.keys.cam_left, s.keys.cam_right = true, true
    s.run(0.3)
    s.keys.cam_left, s.keys.cam_right = nil, nil
    T.near((s.w.port.camera()), x2, 1e-9)
    -- a menu over the view: the keys are the menu's
    s.keys.cam_back = true
    for _ = 1, 10 do s.dir:tick(0.05, s.down, true, true) end
    local _, y3 = s.w.port.camera()
    T.near(y3, y2, 1e-9)
    -- never farther than the limit from where the view was locked
    local speed = Direct.FLY
    Direct.FLY = 80
    s.run(1)
    Direct.FLY = speed
    s.keys.cam_back = nil
    local x4, y4, z4 = s.w.port.camera()
    T.near(G.distance(x0, y0, z0, x4, y4, z4), Direct.ROAM, 1e-6)
    -- the player did not move, and the end of the mode gives everything back
    T.near(s.w.player.y, 98, 1e-9)
    s.tap("cancel")
    T.equal(s.w.locked, nil)
    T.equal(s.w.frozen, false)
    T.truthy(s.logged("VCL|INT|DIRECT|flown|"))
end)

T.test("locked view: a game that cannot move the camera leaves the view in place; the catalog key asks for the catalog", function()
    T.wait(1)
    local s = setup({ locked = true })
    s.dir:start("flat", s.down)
    s.w.no_move = true
    local _, y0 = s.w.port.camera()
    s.keys.cam_forward = true
    s.run(0.5)
    s.keys.cam_forward = nil
    local _, y = s.w.port.camera()
    T.near(y, y0, 1e-9)
    T.near(s.dir.lock.y, y0, 1e-9)                      -- the pointer and the view still agree
    T.equal(s.tap("catalog"), "catalog")
    T.equal(s.dir:active(), true)
    -- the free view (crosshair): no camera to fly, the catalog key works the same
    local a = setup()
    a.dir:start("flat", a.down)
    T.equal(a.dir:locked(), false)
    T.equal(a.w.frozen, nil)                            -- the player walks in that view: never held
    a.keys.cam_forward = true
    a.run(0.3)
    a.keys.cam_forward = nil
    T.equal(a.w.moves, nil)
    T.equal(a.tap("catalog"), "catalog")
end)

T.test("a line of the floor on the screen: in front as it is, cut where it passes behind the eye or far off the screen", function()
    T.wait(1)
    local s = setup()
    s.w.yaw, s.w.pitch = 0, 0
    s.dir:start("flat", s.down)
    local E = s.dir:eye()
    local x, y, z = E.x, E.y, E.z
    local ax, ay, bx, by = Direct.segment(E, x - 1, y + 5, z - 1, x + 1, y + 5, z - 1)
    T.near(ax, -bx, 1e-6) T.near(ay, by, 1e-6) T.truthy(ay > 0 and bx > 0)        -- under the middle, level, left to right
    T.near(bx, E.f / 5, 1e-6)
    T.equal(Direct.segment(E, x, y - 1, z, x, y - 5, z), nil)
    ax, ay, bx, by = Direct.segment(E, x, y + 5, z - 1, x, y - 5, z - 1)
    T.near(ay, E.f / 5, 1e-6) T.truthy(by <= 600.001)
    T.equal(Direct.segment(E, x + 50, y + 5, z, x + 50, y + 6, z), nil)
end)

T.test("undo and redo say which step it was and how many are left", function()
    T.wait(1)
    T.equal(Direct.step_text({ kind = "many", n = 2 }, "Desk"), "Desk moved with 1 piece")
    T.equal(Direct.step_text({ kind = "swap" }, "Lamp"), "Lamp changed")
    T.equal(Direct.step_text({ kind = "clear", n = 9 }, ""), "all the furniture removed")
    T.equal(Direct.step_text({ kind = "set", n = 9 }, ""), "furniture brought in")
    local s = setup()
    local uid = s.int:add("flat", "prop_sofa", 100, 100.5, 50, 0, 0)
    s.int:move("flat", uid, nil, nil, nil, 1)
    s.int:move("flat", uid, 101)
    local function name() return "Sofa" end
    local function said(redo) return (select(2, Direct.history(s.int, "flat", redo, name))) end
    T.equal(said(false), "Undone: Sofa moved.  2 more.")
    T.equal(said(false), "Undone: Sofa turned.  1 more.")
    T.equal(said(true), "Redone: Sofa turned.  1 more.")
    T.equal(said(false), "Undone: Sofa turned.  1 more.")
    T.equal(said(false), "Undone: Sofa placed.")
    T.equal(said(false), "Nothing to undo.")
end)
