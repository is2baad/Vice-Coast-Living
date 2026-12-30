-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- One villa of the player in a pretend game (vcl_garage_game), with the three texts of VCL Studio: the real desk (vcl_villa_homes), link and
-- plans ; its house is not built. Shared by the tests of the villas and by tests/villa_roundtrip.py.
local T = require("vise_test")
local Play = require("vcl_garage_game")
local Homes = require("vcl_villa_homes")
local Stage = require("vcl_stage")
local Villa = require("vcl_villa")
local Plan = require("vcl_villa_plan")
local Desk = { Play = Play, Homes = Homes, Plan = Plan }

local function site(plan, y) return { id = "villa.test_" .. plan, plan = plan, name = "Test " .. plan, district = "Test", description = "A villa.", price = 1000000, seen = true, x = 215, y = y, z = 9.95, heading = 0 } end

-- One villa of his in a pretend game, with the three texts of the Studio. box: what VISE keeps.
-- o.things: his furniture there, o.unread: not read yet, o.over(id, n): vcl_home_full ; o.pay: the works are paid, as in the game ; o.site: another plot ; o.link (get, set): another box than a table.
function Desk.studio(o)
    o = o or {}
    local plot = o.site or site("coastal", 100)
    local list, rows = Homes.catalog({}, Plan, true, { plot })
    local g = Play.game({ catalog = list, parkings = true })
    local id, box, me, logs, said = list[1].id, o.box or {}, { 215, -300, 11 }, {}, {}
    local get, set = o.get or function(k) return box[k] end, o.set or function(k, v) box[k] = v return true end
    g.money = 9000000
    local up = {}
    local homes
    local function script()
        list, rows = Homes.catalog({}, Plan, true, { plot })
        for i, e in ipairs(g.core and g.core.catalog or {}) do if e.id == id then g.core.catalog[i] = list[1] end end
        homes = Homes.new({ rows = rows, plans = Plan, stage = Stage.new({ claims = { held = {}, spots = {} } }), seen = 150, say = function(s) said[#said + 1] = s end, log = function(s) logs[#logs + 1] = s end,
            where = function() return me[1], me[2], me[3] end,
            runtime = function(q) return setmetatable({ step = function() return true end, ready = function() return false end, gone = function() return true end, release = function() end, o = q }, { __index = Villa }) end })
        g.parkings = nil
        g.start()
        g.garage.o.parkings = function() return homes:parkings(nil) end
        homes:follow({ core = g.core, garage = function() return g.garage end, things_at = function() if o.unread then return nil end return o.things or {} end, over = o.over, pay = o.pay and function() return g.pay end or nil,
            texts = function(q)
                return require("vcl_parking_texts").new({ link = require("vcl_villa_link"), plan = Plan, mode = "trial", get = get, set = set, list = q.list, own = q.own, busy = q.busy, loses = q.loses, encode = q.encode, log = function(s) logs[#logs + 1] = s end })
            end })
        return homes
    end
    -- Until its texts are looked at (stop), or so many seconds.
    local function run_it(seconds, stop)
        for i = 1, seconds * 10 do
            if i % 2 == 0 then T.wait(1) end
            if i % 5 == 0 then g.run(0.1) end
            if stop and i > 20 and not homes.texts:waits() then return end
            T.truthy(homes:step(0.1))
            T.equal(homes.texts ~= nil, true, table.concat(logs, "\n"))
        end
    end
    script()
    return { g = g, id = id, box = box, me = me, said = said, o = o, logs = logs, script = script, run = run_it, row = function() return homes.rows[1] end, homes = function() return homes end }
end
-- The Coastal, with something changed: read again from its own text, so that the ready-made one is never touched.
function Desk.drawn(change)
    local text = Plan.encode(Plan.get("coastal"))
    local p = assert(Plan.decode(text))
    for k, v in pairs(p) do if type(v) == "table" then p[k] = table.clone(v) end end
    change(p)
    return Plan.encode(p)
end

return Desk
