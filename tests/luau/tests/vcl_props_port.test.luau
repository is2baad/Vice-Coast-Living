-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The game side of the pieces of a room: taking one away when the game refuses.
local T = require("vise_test")
local Ports = require("vcl_ports")

local todo, done = nil, nil                 -- native calls are only allowed in a tick
vise.on_tick(function() if todo then local f = todo todo = nil done = { pcall(f) } end end)
local function in_tick(f) todo, done = f, nil T.wait(200) T.truthy(done and done[1], tostring(done and done[2])) return done[2] end

T.test("an object the game refuses to delete is made ours, then deleted ; one it deletes is not touched again", function()
    T.reset()
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", true)
    T.fake("PLAYER::PLAYER_PED_ID", "h", 7)
    local P = Ports.props()
    local e = in_tick(function() return vise.native.call("PLAYER::PLAYER_PED_ID", "->h") end)
    T.truthy(e ~= nil, "found")
    in_tick(function() return P.delete(e) end)
    T.equal(#T.calls("OBJECT::DELETE_OBJECT"), 2)
    T.equal(#T.calls("ENTITY::SET_ENTITY_AS_MISSION_ENTITY"), 1)
    T.reset()
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", false)
    in_tick(function() return P.delete(e) end)
    T.equal(#T.calls("OBJECT::DELETE_OBJECT"), 1)
    T.equal(#T.calls("ENTITY::SET_ENTITY_AS_MISSION_ENTITY"), 0)
end)
