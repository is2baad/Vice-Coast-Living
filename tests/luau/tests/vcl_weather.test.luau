-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
local T = require("vise_test")
local W = require("vcl_weather")

local function sky(rain, own)
    local s = { rain = rain, own = own, kept = false, calls = {} }
    s.port = {
        rain = function() if s.broken then error("no sky") end return s.rain end,
        now = function() return s.own end,
        set = function(w) s.calls[#s.calls + 1] = tostring(w) s.kept = true if w == W.DRY then s.rain = 0 end end,
        free = function() s.calls[#s.calls + 1] = "free" s.kept = false end }
    s.log = {}
    s.w = W.new({ port = s.port, log = function(t) s.log[#s.log + 1] = t end, on = function() return s.off ~= true end })
    function s.run(seconds, inside) for _ = 1, seconds * 10 do s.w:tick(0.1, inside) end return s end
    return s
end

T.test("no rain in a home: a cloudy sky while he is in, the weather he came with when he leaves", function()
    local s = sky(0.75, 794157758)
    s.run(3, false)
    T.equal(#s.calls, 0)
    s.run(5, true)
    T.equal(table.concat(s.calls, " "), "clouds")
    s.w:tick(0.1, false)                                -- at once: not one second of dry street
    T.equal(table.concat(s.calls, " "), "clouds 794157758 free")
    T.equal(s.kept, false)
    s.run(5, false)
    T.equal(#s.calls, 3)
end)

T.test("dry weather is never touched ; a rain that begins while he is in stops within a second", function()
    local s = sky(0, 12)
    s.run(5, true)
    T.equal(#s.calls, 0)
    s.rain, s.own = 0.3, 77
    s.run(1, true)
    T.equal(table.concat(s.calls, " "), "clouds")
    s.w:unload()
    T.equal(table.concat(s.calls, " "), "clouds 77 free")
    s.w:unload()
    T.equal(#s.calls, 3)
end)

T.test("switched off, an unknown weather, a command that fails: the game keeps its weather", function()
    local s = sky(0.8, 5)
    s.off = true
    s.run(3, true)
    T.equal(#s.calls, 0)
    local u = sky(0.8, 0)
    u.run(3, true)
    T.equal(#u.calls, 0)
    local b = sky(0.8, 5)
    b.broken = true
    b.run(10, true)
    T.equal(#b.log, W.FAULTS)
    T.truthy(b.w.off)
end)

T.test("a rain that comes back while he is in is stopped again, and that weather is the one given back", function()
    local s = sky(0.5, 77)
    s.run(10, true)
    T.equal(table.concat(s.calls, " "), "clouds")
    s.rain, s.own = 0.75, 88                             -- a mission brings its storm
    s.run(8, true)
    T.equal(table.concat(s.calls, " "), "clouds clouds")
    s.run(1, false)
    T.equal(table.concat(s.calls, " "), "clouds clouds 88 free")
end)

T.test("a rain that dies away slowly is left alone, and our own sky is never taken for his weather", function()
    local s = sky(0.5, 77)
    s.port.set = function(w) s.calls[#s.calls + 1] = tostring(w) if w == W.DRY then s.own = 5 end end
    s.port.dry = 5
    s.w:tick(0.1, true)
    for _ = 1, 20 do s.rain = s.rain - 0.02 s.run(1, true) end
    T.equal(table.concat(s.calls, " "), "clouds")
    s.rain = 0.4
    s.run(7, true)
    T.equal(s.w.held, 77)
end)
