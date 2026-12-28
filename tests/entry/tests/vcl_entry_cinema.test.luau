-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL Cinematic inside the real entry script, with the storage of a trial game and a fake game around it.
local T = require("vise_test")
local Remote = require("vcl_remote")
local Ports = require("vcl_ports")
local LIST = Remote.KEY .. "_trial"

local function seed(on)
    local list = {}
    Remote.create(list, { x = 4000, y = 4000, z = 20, heading = 1 }, { w = 8, d = 6 })
    T.wait(2500)            -- since VISE 1.0 a script's file is written a moment later: the last writing of the test before must be over
    T.storage_seed("vcl", { [Ports.TRIAL_KEY] = { on = on, balance = 1000000, blocks = {} }, [on and LIST or Remote.KEY] = Remote.write(list) })
    T.reload("vcl")
    T.fake("PLAYER::PLAYER_PED_ID", "h", 1)
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", true)
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", 100, 200, 30)
    T.fake("CAMERA::GET_FINAL_RENDERED_CAM_COORD", "v3", 1, 2, 3)
    T.fake("CAMERA::GET_FINAL_RENDERED_CAM_ROT", "v3", 0, 0, 0)
    T.fake("CAMERA::GET_FINAL_RENDERED_CAM_FOV", "f32", 50)
    T.fake("CAMERA::CREATE_CAMERA_WITH_PARAMS", "i32", 77)
end
local SHOT = { id = "W1", frame = "world", seconds = 0.4, before = 0.1, after = 0.1, keys = { { at = 0, eye = { 0, 0, 10 }, look = { 0, 5, 10 }, fov = 45 } } }
-- The clock of a shot is the one on the wall, and the bench runs faster than it: some real time is spent in each wait.
local function until_true(fn)
    for _ = 1, 1500 do
        if fn() then return true end
        local t0 = vise.time.clock()
        for _ = 1, 25000 do if vise.time.clock() - t0 > 0.012 then break end end
        T.wait(10)
    end
    return false
end
local function until_logged(text) return until_true(function() return T.log_count(text) > 0 end) end

T.test("a shot asked by another script is played and everything is given back", function()
    seed(true)
    T.wait(3000)
    T.equal(T.log_count("VCL|CINEMA|ERROR"), 0)
    T.equal(T.log_count("VCL|CINEMA|"), 0, "silent until it is asked")
    vise.events.emit("vcl.cinema", { cmd = "shot", shot = SHOT })
    T.truthy(until_logged("VCL|CINEMA|SHOT|W1|end"))
    until_true(function() return T.call_count("CAMERA::DESTROY_CAM") > 0 end)
    T.logged("VCL|CINEMA|SHOT|W1|start|")
    T.assert_called("CAMERA::DESTROY_CAM", 1)
    local m = T.calls("MAP::_SET_SHOW_MINIMAP_OVERRIDE", "b")
    T.equal(m[1][1], false) T.equal(m[#m][1], true)
    T.equal(T.log_count("VCL|CINEMA|ERROR"), 0)
    T.equal(T.storage_read("vcl").vcl_cinema_open, nil)
end)

T.test("orders reach the functions of the mod: the app opens on a page, a refusal is said", function()
    vise.events.emit("vcl.cinema", { cmd = "shot", shot = { id = "APP", seconds = 0, camera = false, stay = true, first = { { order = "app", tab = "estate" }, { order = "app_key", key = "down" } } } })
    T.truthy(until_logged("VCL|CINEMA|SHOT|APP|ordered"))
    T.logged("VCL|PHONE|BIG|by=cinema")
    vise.events.emit("vcl.cinema", { cmd = "shot", shot = { id = "SHUT", seconds = 0, camera = false, first = { { order = "app_close" } } } })
    T.truthy(until_logged("VCL|CINEMA|SHOT|SHUT|ordered"))
    vise.events.emit("vcl.cinema", { cmd = "shot", shot = { id = "OUT", seconds = 0, camera = false, first = { { order = "leave" } } } })
    T.truthy(until_logged("VCL|CINEMA|SHOT|OUT|stopped|order leave: he is in no home"))
    T.equal(T.log_count("VCL|CINEMA|ERROR"), 0)
end)

T.test("a home by its id: the way in by its door is the one of the mod", function()
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", 4000, 4000, 20)
    T.wait(500)
    vise.events.emit("vcl.cinema", { cmd = "shot", shot = { id = "IN", seconds = 0, camera = false, first = { { order = "enter", home = "remote.1" } } } })
    T.truthy(until_logged("VCL|REMOTE|IN|remote.1|"))
    vise.events.emit("vcl.cinema", { cmd = "stop" })
    T.wait(1000)
    T.equal(T.log_count("VCL|CINEMA|ERROR"), 0)
end)

T.test("the script ends in the middle of a shot: nothing of it stays", function()
    T.reload("vcl") T.wait(3000)
    vise.events.emit("vcl.cinema", { cmd = "shot", shot = { id = "LONG", frame = "world", seconds = 60, slow = 0.5, keys = SHOT.keys } })
    until_true(function() return T.call_count("MISC::SET_TIME_SCALE") > 0 end)
    T.reload("vcl")
    T.logged("VCL|CINEMA|SHOT|LONG|stopped|unload")
    local s = T.calls("MISC::SET_TIME_SCALE", "f32")
    T.equal(s[#s][1], 1)
    T.equal(T.log_count("VCL|CINEMA|ERROR"), 0)
end)

T.test("outside the trial mode: no order", function()
    seed(false)
    T.wait(3000)
    vise.events.emit("vcl.cinema", { cmd = "shot", shot = { id = "REAL", seconds = 0, camera = false, first = { { order = "app" } } } })
    T.truthy(until_logged("VCL|CINEMA|refused|trial mode only"))
end)
