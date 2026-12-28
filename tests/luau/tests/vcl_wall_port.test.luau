-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The game side of the gestures at a wall: the forms of the calls, and the lamps that take the colour of the switch.
local T = require("vise_test")
local Port = require("vcl_wall_port")
local Ports = require("vcl_ports")
local Use = require("vcl_wall_use")
local Sky = require("vcl_remote_runtime")
local Lighting = require("vcl_lighting")
local Finish = require("vcl_finishes")

T.test("a clip the game says it has not is never asked for; the hand; the player is never frozen, hidden nor made hollow", function()
    T.reset()
    T.fake("PLAYER::PLAYER_PED_ID", "h", 1)
    T.fake("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "i32", 7)
    T.fake("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "v3", 4, 5, 6)
    T.fake("STREAMING::DOES_ANIM_DICT_EXIST", "b", false)
    T.fake("STREAMING::HAS_ANIM_DICT_LOADED", "b", false)
    local P = Port.new({ ray = function() end }, {})
    T.truthy(P.where and P.well and P.start and P.stop and P.stand and P.pressed and P.next and P.click)
    T.equal(P.ready(Use.WAYS.on[1]), nil)
    T.assert_called("STREAMING::REQUEST_ANIM_DICT", 0)
    T.fake("STREAMING::DOES_ANIM_DICT_EXIST", "b", true)
    T.equal(P.ready(Use.WAYS.on[2]), false)
    T.assert_called("STREAMING::REQUEST_ANIM_DICT", 1)
    T.equal(P.ready(Use.WAYS.on[1]), nil)              -- asked once for each
    T.assert_called("STREAMING::DOES_ANIM_DICT_EXIST", 2)
    local x, y, z = P.hand()
    T.truthy(x == 4 and y == 5 and z == 6)
    T.equal(P.pelvis(), 6)                              -- its height
    P.click(1, 2, 3)                                    -- with or without sounds, never an error
    T.fake("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "i32", -1)
    T.equal(P.hand(), nil)
    T.equal(P.pelvis(), nil)
    for _, name in ipairs({ "ENTITY::FREEZE_ENTITY_POSITION", "ENTITY::SET_ENTITY_VISIBLE", "ENTITY::SET_ENTITY_COLLISION" }) do T.assert_called(name, 0) end
    T.reset()
end)

T.test("a step on his own legs: the game's walk, packed as the one of the presentation, and given back once", function()
    T.reset()
    T.fake("PLAYER::PLAYER_PED_ID", "h", 1)
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", true)
    local P = Port.new({ ray = function() end }, {})
    T.equal(P.halt(), true) T.assert_called("TASK::CLEAR_PED_TASKS", 0)            -- nothing to give back
    T.equal(P.walk(1, 2, 3, 2), true)
    T.assert_called("TASK::TASK_GO_STRAIGHT_TO_COORD", 1)
    local sent, wanted = T.calls("TASK::TASK_GO_STRAIGHT_TO_COORD", "h,u64,u64,u64,u64,u64,u64,u64,u64,u64,u64")[1], require("vcl_cinema_port").new(Ports.props(), Ports.travel(), {}).pack(1, 2, 3, 1, nil, 2)
    for i = 1, 10 do T.equal(sent[i + 1], tonumber(wanted[i]), "cell " .. i) end
    T.equal(P.halt(), true) T.equal(P.halt(), true)
    T.assert_called("TASK::CLEAR_PED_TASKS", 1)
    T.reset()
end)

T.test("every way of the gestures has what the port needs, and a time", function()
    for kind, list in pairs(Use.WAYS) do
        T.truthy(#list >= 2, kind)
        for _, w in ipairs(list) do T.truthy(w.name and w.dict and w.clips[1] and w.len >= 1 and (w.till or w.len) < 4 and w.ahead and w.side)   -- what counts is how long he is kept
            -- when the hand is there, and when it is let go, both within the clip
            if w.touch or w.till then T.truthy(w.touch > 0.1 and w.touch < w.till and w.till < w.len) else T.truthy(w.len > 2) end
        end
    end
end)

T.test("the lamps of a home take the colour of the switch at once, and forget the day behind lowered blinds", function()
    local lit = {}
    local model = Finish.LAMPS.spot.model
    local rt = setmetatable({ log = function() end, shells = { a = { done = true, objs = { { kind = "lamp", e = 1, it = { model = model, spot = { 0, 1, room = 0, area = 30 },
        glow = { 200, 255, 172, 98 } } } } } } }, Sky)
    rt.o = { props = { exists = function() return true end, glow = function(e, i, r, g, b) lit = { i, r, g, b, n = (lit.n or 0) + 1 } end }, hour = function() return 13 end }
    local home = { finish = { light = "warm", windows = "b0.00wn" } }
    rt:_relight("a", home)
    local day = 200 * Lighting.stronger(model, 1, 30)
    T.near(lit[1], day, 1e-6) T.equal(lit[4], 98) T.equal(lit.n, 1)
    rt:_relight("a", home) T.equal(lit.n, 1)                -- nothing changed, nothing asked
    local tone, share = nil, 1
    rt.o.tone = function() if tone then return tone[1], tone[2], tone[3] end end
    rt.o.sunlight = function() return share end
    rt:_relight("a", home) T.equal(lit.n, 1)
    tone = { 0, 220, 200 } rt:_relight("a", home) T.equal(lit[2], 0) T.equal(lit[4], 200) T.near(lit[1], day, 1e-6)
    share = 0 rt:_relight("a", home) T.near(lit[1], 200, 1e-6)
    tone = nil rt:_relight("a", home) T.equal(lit[4], 98)
    local n = lit.n
    rt.o.tone = function() error("no") end rt.o.sunlight = function() error("no") end
    rt:_relight("a", home) T.equal(lit[4], 98) T.near(lit[1], day, 1e-6) T.truthy(lit.n == n + 1)
end)
