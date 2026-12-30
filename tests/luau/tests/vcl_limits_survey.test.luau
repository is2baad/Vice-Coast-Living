-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The survey of a home for VCL Studio (vcl_interiors_app): the objects of the game that stand in it. VISE stops a tick past 120,000 steps, and VCL has
-- other things to do in that tick: a full home among many objects must stay well under it.
local T = require("vise_test")
local App = require("vcl_interiors_app")
local Data = require("vcl_furniture_data")
local Fake = require("vcl_fake_world")

local function setup(entry)
    local s = { logs = {}, gen = 0, data = {}, asked = 0, found = {} }
    s.w = Fake.new({ floor = 50, delay = 0.1 })
    s.w.player = { x = 100, y = 98, z = 50 }
    entry.id, entry.name, entry.frame = "flat", "Flat", { x = 100, y = 100, z = 50, heading = 0 }
    entry.interior = { { x = 100, y = 100, hx = 15, hy = 14, zmin = 49.8, zmax = 52.8 } }
    s.port = setmetatable({ objects = function()
        s.asked += 1
        for _ = 1, 80000 do end                 -- what the rest of that tick may have taken
        return s.found
    end }, { __index = s.w.port })
    local slots = { {}, {} }
    for a = 1, 2 do for i = 1, 2 do slots[a][i] = { load = function() return 0, s.data[a .. i] end, save = function(_, text) s.data[a .. i] = text return true end } end end
    local function nothing() end
    local yes = function() return true end
    s.app = App.start({ core = { ready = true, index = { flat = entry }, owns = yes, can_change = yes, can_enter = yes }, catalog = { entry }, data = Data,
        UI = setmetatable({ busy = function() return false end, draw = { rect = nothing } }, { __index = function() return nothing end }), log = function(text) s.logs[#s.logs + 1] = text end,
        ports = { props = function() return s.port end, interior_slots = function() return slots end, prefs = function() return { get = nothing, set = nothing } end,
            exchange = function() return { read = function() return s.box end, write = function(v) s.box = v return true end } end },
        input = { is_down = nothing, pad_is_down = nothing, pad_axis = function() return 0 end, pad_type = function() return "xbox" end } })
    function s.run(ticks) for _ = 1, ticks do T.wait(1) s.w.advance(0.05) s.app.tick(0.05) end end
    function s.said(part) for _, l in ipairs(s.logs) do if string.find(l, part, 1, true) then return l end end return nil end
    return s
end

T.test("a full home among as many objects as are looked at: the survey is done in its tick, and leaves out his furniture alone", function()
    local s = setup({})
    s.run(5)
    local list = {}
    for i = 0, 219 do list[i + 1] = { "prop_am_sofa_20a_1s", 87 + i % 20, 88 + i // 20 * 0.9, 50 } end
    for i, q in ipairs(list) do T.wait(i % 20 == 0 and 1 or 0) assert(s.app.interiors:add("flat", q[1], q[2], q[3], q[4], 0)) end
    for i, q in ipairs(list) do s.found[i] = { model = 1, x = q[2] + (i % 3 - 1) * 0.1, y = q[3] - 0.1, z = q[4], h = 0 } end         -- a little off, as they stand
    for i = 1, 180 do s.found[#s.found + 1] = { model = 2, x = 87.5 + i % 18, y = 88.45 + i // 18 * 0.9, z = 51, h = 0 } end          -- the game's own
    s.found[#s.found + 1] = { model = 3, x = 130, y = 100, z = 50, h = 0 }                                                             -- and one outside
    s.asked = 0
    s.run(120)
    T.truthy(s.asked > 0)
    T.equal(s.said("SYNC_ERROR"), nil)
    T.equal(#s.box.outbox.flat.items, 220)
    T.equal(#s.box.outbox.flat.natives, 180)
end)

T.test("a villa of ours: its own walls are not told to the Studio as objects of the game", function()
    local s = setup({ villa = "coastal" })
    for i = 1, 200 do s.found[i] = { model = 2, x = 90 + i % 20, y = 90 + i // 20, z = 50, h = 0 } end
    s.run(5)
    assert(s.app.interiors:add("flat", "prop_am_sofa_20a_1s", 100, 100, 50, 0))
    s.run(120)
    T.equal(#s.box.outbox.flat.items, 1)
    T.equal(s.box.outbox.flat.natives, nil)
end)
