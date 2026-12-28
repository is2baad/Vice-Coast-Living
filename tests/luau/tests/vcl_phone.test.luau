-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL on the phone: the tile is asked for until the phone accepts it, a tap opens our screen once, the dot follows
-- what is waiting.
local T = require("vise_test")
local Phone = require("vcl_phone")

local function setup()
    local s = { logs = {}, opened = {}, updates = 0, dots = {}, ready = false, busy = false, news = 0, asked = 0 }
    s.port = {
        register = function(opts)
            s.asked = s.asked + 1
            if not s.ready then return nil, "UNAVAILABLE" end
            s.opts = opts
            return 77
        end,
        update = function() s.updates = s.updates + 1 end,
        dot = function(id, on) s.dots[#s.dots + 1] = { id, on } end,
    }
    s.phone = Phone.new({ port = s.port, log = function(t) s.logs[#s.logs + 1] = t end,
        open = function(from) s.opened[#s.opened + 1] = from end,
        busy = function() return s.busy end, news = function() return s.news end })
    function s.run(seconds)
        for _ = 1, math.floor(seconds / 0.05 + 0.5) do s.phone:tick(0.05) end
    end
    function s.count(part)
        local n = 0
        for _, l in ipairs(s.logs) do
            if string.find(l, part, 1, true) then n = n + 1 end
        end
        return n
    end
    return s
end

T.test("the tile is asked for again until the phone takes it, and a refusal is logged once", function()
    local s = setup()
    s.run(12)
    T.equal(s.phone:installed(), false)
    T.equal(s.asked, 3)                                 -- at once, then every five seconds
    T.equal(s.count("VCL|PHONE|TILE|not yet|UNAVAILABLE"), 1)
    s.ready = true
    s.run(5)
    T.equal(s.phone:installed(), true)
    T.equal(s.opts.id, "vice_coast_living")
    T.equal(s.opts.label, "Vice Coast")
    T.equal(s.opts.icon_path, "vcl_assets/icon-home.png")
    T.equal(s.count("VCL|PHONE|TILE|ready|77"), 1)
    local n = s.asked
    s.run(20)
    T.equal(s.asked, n)                                 -- never asked again once it is there
    T.truthy(s.updates > 100)                           -- the bridge is polled every tick
end)

T.test("a tap on the tile opens our screen a moment later, once, and not over a menu that is already open", function()
    local s = setup()
    s.ready = true
    s.run(0.1)
    s.opts.on_open(77)
    T.equal(#s.opened, 0)                               -- not in the same instant: the key is still held
    s.opts.on_open(77)                                  -- the phone repeats the event
    s.run(0.5)
    T.equal(#s.opened, 1)
    T.equal(s.opened[1], "phone")
    s.run(1)
    s.busy = true
    s.opts.on_open(77)
    s.run(0.5)
    T.equal(#s.opened, 1)
    T.equal(s.count("VCL|PHONE|OPEN|ignored"), 1)
end)

T.test("the red dot follows what is waiting for the player", function()
    local s = setup()
    s.ready = true
    s.run(0.2)
    T.equal(#s.dots, 0)
    s.news = 2
    s.run(0.2)
    T.equal(#s.dots, 1)
    T.equal(s.dots[1][1], 77)
    T.equal(s.dots[1][2], true)
    s.run(1)
    T.equal(#s.dots, 1)                                 -- said once, not every tick
    s.news = 0
    s.run(0.2)
    T.equal(s.dots[2][2], false)
end)

T.test("a phone bridge that throws does not stop anything, and a screen that fails is logged", function()
    local s = setup()
    s.port.register = function() error("bridge gone") end
    s.run(6)
    T.equal(s.phone:installed(), false)
    T.equal(s.count("VCL|PHONE|TILE|not yet"), 1)
    local t = setup()
    t.ready = true
    t.phone.open = function() error("menu broke") end
    t.run(0.1)
    t.opts.on_open(77)
    t.run(0.5)
    T.equal(t.count("VCL|PHONE|OPEN|error"), 1)
end)
