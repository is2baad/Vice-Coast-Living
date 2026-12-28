-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Trial tools: a repair by hand tried at once, wherever the player stands. No tenant, no bill, no home changed.
local T = require("vise_test")
local Tools = require("vcl_trial_tools")
local W = require("vcl_handwork")
local Types = require("vcl_incident_types")
local Steps = require("vcl_repair_steps")

local function game()
    local g = { x = 5, y = 7, z = 11, h = 0.6, said = {} }
    local P = {}
    function P.where() return g.x, g.y, g.z, g.h, "jason" end
    function P.turn(h) g.h = h end
    function P.well() return true end
    function P.pressed() return g.e == true end
    function P.cancel() return g.back == true end
    function P.moving() return false end
    function P.fits() return true end
    function P.ready() return true end
    function P.start() g.pose = true return true end
    function P.playing() return g.pose == true end
    function P.stop() g.pose = nil return true end
    function P.tool(m) g.tool = m return true end
    function P.grip() return true end
    function P.drop() g.tool = nil return true end
    g.hand = W.new({ port = P })
    g.letting = { sig = "home" }
    local ui = { notify = function(s) table.insert(g.said, s) end,
        action = function(label, fn) return { label = label, fn = fn } end,
        menu = function(title, rows) return { title = title, rows = rows } end,
        submenu = function(label, m) return { label = label, menu = m } end }
    g.tools = Tools.new({ core = { state = { owned = {} }, index = {} }, rentals = {}, here = function() return g.x, g.y, g.z, g.h end,
        life = { hand = g.hand, letting = g.letting, incidents = { TYPES = Types } } })
    function g.row(label)
        for _, r in ipairs(g.tools:row(ui).menu.rows) do
            if r.label == "Practice a repair" then
                g.count = #r.menu.rows
                for _, a in ipairs(r.menu.rows) do if a.label == label then return a end end
            end
        end
    end
    function g.run(n)
        for _ = 1, n do
            g.hand:step(0.05)
            g.e, g.back = false, false
        end
    end
    return g
end

T.test("every repair with steps can be practised ; E starts it before him, and the real work comes back after", function()
    local g = game()
    local a = g.row("Broken faucet")
    T.truthy(a ~= nil)
    local n = 0
    for _, t in ipairs(Types) do if Steps.of[t.key] and not t.retired then n += 1 end end
    T.equal(g.count, n)
    a.fn()
    T.equal(g.said[1], "Close this and press E.")
    T.equal(g.letting.sig, "home")
    g.run(1)
    T.truthy(g.hand:offering())
    g.e = true
    g.run(10)
    T.truthy(g.hand:active())
    T.equal(g.tool, Steps.TOOLS.wrench)
    T.truthy(math.abs(g.h - 0.6) < 1e-6)
    -- another cannot be asked for meanwhile
    a.fn()
    T.equal(g.said[2], "Not now.")
    g.back = true
    g.run(10)
    T.equal(g.hand:active(), false)
    T.equal(g.letting.sig, nil)
    g.letting.sig = "home"
    g.row("Broken bed").fn()
    g.run(1)
    g.e = true
    g.run(20 * 20)                   -- no camera to read in this small game: it goes by itself
    T.equal(g.hand:active(), false)
    T.equal(g.letting.sig, nil)
end)
