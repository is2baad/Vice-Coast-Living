-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The game side of the tablet: the little map while it is up, and what is given back.
local T = require("vise_test")
local Port = require("vcl_tablet_port")

local todo = nil            -- native calls are only allowed in a tick
vise.on_tick(function() if todo then local f = todo todo = nil f() end end)
local function now(f)
    local ok, err = false, "never run"
    todo = function() ok, err = pcall(f) end
    T.wait(60)
    if not ok then error(err, 0) end
end

local function view(locked)
    return { view_lock = function() return locked ~= false end, view_hold = function() end, view_unlock = function() end, view_pose = function() end,
        view_field = function() end, view_near = function() end, view_alive = function() return true end, view_seen = function() return true end }
end
local function map() return T.calls("MAP::_SET_SHOW_MINIMAP_OVERRIDE", "b") end
local function hud() return T.calls("PLAYER::_SET_IDENTITY_DISCOVERY_BLOCKED", "b") end

T.test("the map is asked away at every frame while the tablet is up, said once, and given back", function()
    T.reset()
    local lines = {}
    local P = Port.new(view(), { log = function(s) lines[#lines + 1] = s end })
    now(function()
        T.equal(P.cam_lock(50), true)
        for _ = 1, 5 do P.cam_hold(0.016) end
    end)
    T.equal(#map(), 6)
    for _, c in ipairs(map()) do T.equal(c[1], false) end
    T.equal(#lines, 1)
    T.truthy(lines[1]:find("VCL|TABLET|HUD|every frame|MAP::_SET_SHOW_MINIMAP_OVERRIDE(false)=called", 1, true), lines[1])
    now(function() T.equal(P.cam_unlock(), true) end)
    T.equal(map()[7][1], true)
    T.equal(#hud(), 0, "the switch nobody has seen working is not touched in the player's game")
    now(function() T.equal(P.cam_unlock(), true) end)       -- asked twice (death, then unload): nothing more
    T.equal(#map(), 7)
    T.reset()
end)

T.test("a view that could not be taken leaves the map alone; a run that broke off gives it back", function()
    T.reset()
    local P = Port.new(view(false), {})
    now(function() T.equal(P.cam_lock(50), false) end)
    T.equal(#map(), 0)
    T.fake("PLAYER::PLAYER_PED_ID", "h", 1)
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", true)
    now(function() T.equal(P.recover({}), true) end)
    T.equal(map()[#map()][1], true)
    T.reset()
end)

T.test("trial game only: the switch of the whole HUD goes with it, both ways", function()
    T.reset()
    local P = Port.new(view(), { hud = true })
    now(function() P.cam_lock(50) P.cam_hold(0.016) end)
    T.equal(#hud(), 2)
    T.equal(hud()[1][1], false)
    now(function() T.equal(P.cam_unlock(), true) end)
    T.equal(hud()[3][1], true)
    T.reset()
end)

T.test("the tablet's model is loaded ahead: asked for until it is there, then only looked at now and then", function()
    T.reset()
    local asked, valid, loaded, looks, lines = 0, 0, false, 0, {}
    local v = view()
    v.valid = function(m) valid = valid + 1 T.equal(m, Port.MODEL) return true end
    v.loaded = function() looks = looks + 1 if not loaded then asked = asked + 1 end return loaded end
    local P = Port.new(v, { log = function(s) lines[#lines + 1] = s end })
    T.fake("PLAYER::PLAYER_PED_ID", "h", 0)
    now(function() T.equal(P.warm(1), false) end)
    T.equal(looks, 0, "nothing is asked before the player is there")
    T.fake("PLAYER::PLAYER_PED_ID", "h", 1)
    now(function() for _ = 1, 8 do T.equal(P.warm(0.125), false) end end)
    T.equal(asked, 4, "four times in a second")
    loaded = true
    now(function() P.warm(0.25) T.equal(P.warm(0.01), true) end)
    looks = 0
    now(function() for _ = 1, 80 do T.equal(P.warm(0.125), true) end end)
    T.equal(looks, 5, "every two seconds")
    T.equal(asked, 4)
    loaded = false                                          -- the game dropped it: asked for again
    now(function() P.warm(2) T.equal(P.warm(0.01), false) end)
    T.equal(asked, 5)
    T.equal(valid, 1)
    T.equal(#lines, 1)
    T.reset()
end)

T.test("a game without this tablet is not asked for it", function()
    T.reset()
    local v, looks = view(), 0
    v.valid = function() return false end
    v.loaded = function() looks = looks + 1 return false end
    local P = Port.new(v, {})
    T.fake("PLAYER::PLAYER_PED_ID", "h", 1)
    now(function() for _ = 1, 20 do T.equal(P.warm(1), false) end end)
    T.equal(looks, 0)
    T.reset()
end)
