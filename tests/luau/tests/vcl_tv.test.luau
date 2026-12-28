-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The televisions, with a made-up game: a home, TVs, ways of making a picture that the game takes or not, calls that fail when
-- asked to. What must always hold: nothing of ours is left once he is gone, and no film is ever asked for by default.
local T = require("vise_test")
local Tv = require("vcl_tv")
local Port = require("vcl_tv_port")
local Claims = require("vcl_claims")
local Canvas = require("vcl_canvas")

local AS_IS = table.clone(Tv.TRY)

local EVERY = { "01a", "01b", "02a", "02b", "02c", "02d", "03a", "03b", "04a", "04b", "05a", "06a", "06b", "07a", "08a", "08b", "09a", "10a", "11a" }

-- opts.takes: { [method] = "ok" | why not }, "ok" when left out for "drawn" and "light" ; opts.models: screens the game lacks
local function world(opts)
    opts = opts or {}
    Tv.TRY.screen = opts.screen ~= false            -- off for the players (see below): the tests of that way ask for it
    local w = { x = 0, y = -1.2, z = 11, h = 0, home = "a", t = 0, lines = {}, open = {}, opened = 0, sounds = {}, lights = 0, n = 0, broken = {}, methods = {} }
    w.pieces = { { id = "a", uid = 1, model = "prop_am_tv_04a", x = 0, y = 0, z = 10.5, h = 0, e = "tv1" } }
    local takes = opts.takes or { movie = "ok", glass = "no target", screen = "not enlarged" }
    local P = {}
    w.port = P
    local function call(name) if w.broken[name] or w.broken.all then error("the game refused " .. name) end end
    function P.where() call("where") return w.x, w.y, w.z, w.h end
    function P.ray(...) call("ray") if w.wall then return w.wall(...) end return nil end
    function P.camera() call("camera") return w.x, w.y - 1.5, w.z + 0.7, w.pitch or 0, w.h, 16 / 9, math.rad(50) end
    function P.project(...) if w.project then return w.project(...) end end
    function P.light() call("light") w.lights += 1 end
    function P.open(m, job)
        call("open")
        table.insert(w.methods, m)
        if m == "screen" and opts.lacks and opts.lacks[job.model] then return nil, "no model" end
        if (takes[m] or "ok") ~= "ok" then return nil, takes[m] end
        if m == "drawn" or m == "light" or m == "photo" then return true end
        w.opened += 1
        local h = { m = m, job = job, n = w.opened }
        w.open[h] = true
        return h
    end
    function P.poll(m, h) call("poll") if w.gone then return "no", "gone" end if w.late then return "wait" end return "ok" end
    function P.close(m, h) call("close") if w.stuck then return false end if m == "photo" then w.holds[h] = nil return true end w.open[h] = nil return true end
    function P.sweep() end
    -- The pictures: only in the worlds that have some (opts.pictures), so that the drawn ones are seen without them.
    w.holds, w.most, w.sprites = {}, 0, {}
    if not opts.pictures then takes.photo = takes.photo or "no pictures" end
    function P.picture(name)
        call("picture")
        if opts.missing and opts.missing[name] then return nil, "not_found" end
        w.holds[name] = w.holds[name] or w.t
        local n = 0 for _ in w.holds do n += 1 end
        w.most = math.max(w.most, n)
        return w.t - w.holds[name] >= (opts.slow or 0.1)
    end
    function P.unpicture(name) call("unpicture") if w.stuck then return false end w.holds[name] = nil return true end
    function P.sprite(...) call("sprite") table.insert(w.sprites, { ... }) end
    function P.bones() return w.bones end
    function P.visible() return not w.unseen end
    function P.time() return "21:47" end
    function P.paint(h, fn) call("paint") w.painted = (w.painted or 0) + 1 
        w.on_glass, w.said_on_glass = {}, {}
        fn({ rect = function(...) w.n += 1 table.insert(w.on_glass, { ... }) end, text = function(...) table.insert(w.said_on_glass, { ... }) end }, 1000, 1000) end
    function P.canvas_free() return not w.phone end
    function P.play(name) call("play") if name == "click" then return 99 end if w.silent then return nil end
        local id = #w.sounds + 1 w.sounds[id] = { name = name, on = true } return id end
    function P.playing(id) return w.sounds[id].on end
    function P.hush(id) call("hush") w.sounds[id].on = false end
    function P.ears() end
    function P.pressed() call("pressed") return w.e == true end
    function P.next() return w.g == true end
    function P.next_down() return w.g_down == true end
    w.tv = Tv.new({ port = P, log = function(s) table.insert(w.lines, s) end, home = function() return w.home end,
        pieces = function() local out = {} for _, p in ipairs(w.pieces) do table.insert(out, table.clone(p)) end return out end,
        busy = function() return w.busy == true end, taken = function() return w.taken == true end, rival = function() return w.rival end,
        seated = function() return w.seated == true end, broken = function() return w.out_of_order == true end,
        hint = function(a, b) w.hint, w.more = a, b end })
    function w.run(seconds)
        for i = 1, math.max(1, math.floor(seconds / 0.05 + 0.5)) do if i % 20 == 0 then T.wait(1) end w.t += 0.05 w.tv:step(0.05) w.e, w.g = false, false end
    end
    function w.press() w.e = true w.run(0.05) w.run(0.3) end
    function w.channel(held) w.g, w.g_down = true, true w.run(0.05) if held then w.run(1) end w.g_down = false w.run(0.3) end
    function w.held() local n = 0 for _ in pairs(w.open) do n += 1 end return n end
    function w.playing() local n, name = 0, nil for _, s in ipairs(w.sounds) do if s.on then n += 1 name = s.name end end return n, name end
    function w.said(text) for _, l in ipairs(w.lines) do if string.find(l, text, 1, true) then return true end end return false end
    w.D = { width = function() return 1920 end, height = function() return 1080 end, rects = {}, rect = function(x, y, a, b, c) table.insert(w.D.rects, { x, y, a, b, c }) end }
    w.D.text = function(s, x, y, o) table.insert(w.letters, { s, x, y, o.size }) end
    function w.draw() T.wait(1) w.D.rects, w.sprites, w.letters = {}, {}, {} return w.tv:draw(w.D) end
    return w
end

T.test("every TV of the catalogue has its glass, in front of it, and what is not a TV has none", function()
    for _, m in ipairs(EVERY) do
        local g = Tv.glass("prop_am_tv_" .. m)
        T.truthy(g, m)
        T.truthy(g.x2 - g.x1 > 0.25 and g.z2 - g.z1 > 0.2 and g.y1 < 0 and g.y2 < 0, m)
        local ratio = (g.x2 - g.x1) / (g.z2 - g.z1)
        T.truthy(ratio > 1.1 and ratio < 1.95, m .. " " .. ratio)
    end
    for _, m in ipairs({ "prop_am_tv_stand_01", "prop_am_tv_remote_01", "prop_am_tv_cablebox_01", "prop_am_tv_menu_01", "prop_am_lamp_01a" }) do T.equal(Tv.glass(m), nil) end
    T.equal(Tv.glass(nil), nil)
    -- and no TV of the catalogue is left out
    local cat, n = require("vcl_furniture_catalog").new(require("vcl_furniture_data")), 0
    while not cat:warm(400) do T.wait(1) end
    for i = 1, 30 do
        for _, l in ipairs({ "a", "b", "c", "d", "e", "f" }) do
            local m = string.format("prop_am_tv_%02d%s", i, l)
            if cat:def(m) then n += 1 T.truthy(Tv.glass(m), m) end
        end
    end
    T.equal(n, #EVERY)
end)

T.test("the glass follows the TV: turned, and leaning", function()
    local p = Tv.place({ x = 10, y = 20, z = 5, h = math.pi / 2 }, Tv.glass("prop_am_tv_04a"))
    T.near(p.n[1], 1, 1e-6)                     -- its front, -Y, now looks along +X
    T.near(p.r[2], 1, 1e-6)
    T.near(p.c[1], 10.032, 1e-6)
    T.near(p.pitch, math.pi / 2, 1e-6)
    local lean = Tv.place({ x = 0, y = 0, z = 0, h = 0 }, Tv.glass("prop_am_tv_02b"))
    T.truthy(lean.n[3] < -0.1 and lean.n[2] < -0.9)     -- hung high, it looks down
    T.near(lean.n[2] * lean.u[2] + lean.n[3] * lean.u[3], 0, 1e-9)
end)

T.test("E turns it on and off, G changes the channel, held G turns it off", function()
    local w = world()
    w.run(0.3)
    T.equal(w.hint, Tv.TEXT.on)
    T.truthy(w.tv:has_key())
    w.press()
    T.equal(w.hint, Tv.TEXT.off)
    T.equal(w.more, Tv.TEXT.next)
    T.truthy(w.said("VCL|TV|SHOW|prop_am_tv_04a|drawn|news"))
    T.truthy(w.said("METHOD|prop_am_tv_04a|glass|refused|no target"))
    T.truthy(w.lights > 0)
    local n, name = w.playing()
    T.equal(n, 1) T.equal(name, "talk")
    w.channel()
    n, name = w.playing()
    T.equal(n, 1) T.equal(name, "music")
    T.truthy(w.said("CHANNEL|a/1|2|drawn|sunset"))
    w.press()
    T.equal(w.playing(), 0)
    T.equal(w.hint, Tv.TEXT.on)
    w.channel()                                 -- off: G turns it on, where it was
    T.equal(w.tv.on["a/1"].channel, 2)
    w.channel(true)
    T.equal(w.tv.on["a/1"], nil)
end)

T.test("not from behind, from afar, looking away, through a wall, nor when something else has the key", function()
    local w = world()
    local function offered() w.run(0.4) return w.hint ~= nil end
    T.truthy(offered())
    w.y = 1.2 w.h = math.pi T.truthy(not offered())
    w.y, w.h = -3, 0 T.truthy(not offered())
    w.y, w.h = -1.2, math.pi T.truthy(not offered())
    w.h = 0 w.wall = function() return 0, 0, 0 end T.truthy(not offered())
    w.wall = nil w.taken = true T.truthy(not offered())
    w.taken = false w.busy = true T.truthy(not offered())
    w.busy = false w.rival = 0.1 T.truthy(not offered())
    T.truthy(not w.tv:has_key())
    w.rival = 5 T.truthy(offered())
    w.z = 14 T.truthy(not offered())
end)

T.test("from a seat: G alone, the line goes after a while, E stays to who wants to get up", function()
    local w = world()
    w.seated, w.taken, w.y = true, true, -4
    w.run(0.4)
    T.equal(w.hint, Tv.TEXT.seat_on)
    T.truthy(not w.tv:has_key())
    w.press()
    T.equal(next(w.tv.on), nil)
    w.channel()
    T.truthy(w.tv.on["a/1"])
    T.equal(w.hint, Tv.TEXT.seat_next)
    w.run(6)
    T.equal(w.hint, nil)
    w.channel()
    T.equal(w.tv.on["a/1"].channel, 2)
    w.channel(true)
    T.equal(next(w.tv.on), nil)
end)

T.test("the first way the game takes is the one, and films are never asked for by default", function()
    local w = world({ takes = {} })
    w.press()
    T.equal(w.methods[1], "glass")
    T.equal(table.find(w.methods, "movie"), nil)
    T.equal(w.held(), 1)
    w.run(1) w.draw() w.run(0.3) w.draw()
    T.truthy(w.painted == 2 and #w.on_glass == 2 and #w.sprites == 1)
    T.equal(#w.D.rects, 0)
    w.channel()                                 -- the same canvas, another picture: nothing is taken nor given back
    T.equal(w.opened, 1)
    T.equal(w.held(), 1)
end)

T.test("a screen the game lacks is one channel less ; one that goes comes back ; a refused way is not asked again", function()
    local w = world({ takes = { glass = "no target" }, lacks = { [Tv.WIDE[1].model] = true } })
    w.press()
    T.equal(next(w.open).job.model, Tv.WIDE[2].model)
    T.truthy(w.said("NO_CHANNEL|" .. Tv.WIDE[1].model))
    T.truthy(next(w.open).job.scale > 2)
    w.channel() w.channel()
    T.equal(w.held(), 1)
    T.equal(next(w.open).job.model, Tv.WIDE[3].model)
    w.gone = true w.run(0.05) w.gone = false w.run(0.3)
    T.equal(w.held(), 1)
    T.truthy(not w.said("screen|refused"))
    w.gone = true w.run(1)
    T.truthy(w.said("screen|refused|gone"))
    T.truthy(w.said("SHOW|prop_am_tv_04a|drawn"))
    T.equal(w.held(), 0)
    local n = #w.methods
    w.press() w.press()
    T.equal(#w.methods, n + 1)
end)

T.test("a small TV takes the screen as it is, the old TV has its own", function()
    local w = world({ takes = { glass = "no target" } })
    w.pieces[1].model = "prop_am_tv_01a"
    w.press()
    T.equal(next(w.open).job.scale, nil)
    local z = world({ takes = { glass = "no target" } })
    z.pieces[1].model = "prop_am_tv_07a"
    z.press()
    T.equal(next(z.open).job.model, "le_screen_b_tv_07a_static")
    T.equal(next(z.open).job.scale, nil)
end)

T.test("he leaves: nothing is left ; he comes back: it is on, on the same channel", function()
    local w = world({ takes = { glass = "no target" } })
    w.press() w.channel()
    w.home = nil w.run(0.4)
    T.equal(w.held(), 0) T.equal(w.playing(), 0) T.equal(w.hint, nil)
    T.equal(w.draw(), 0)
    w.home = "a" w.run(0.4)
    T.equal(w.held(), 1)
    T.equal(next(w.open).job.model, Tv.WIDE[2].model)
end)

T.test("moved, taken away, out of order: the picture follows or goes", function()
    local w = world({ takes = { glass = "no target" } })
    w.press()
    local first = next(w.open)
    w.pieces[1].x = 0.4 w.run(0.4)
    T.equal(w.held(), 1)
    T.near(next(w.open).job.x, first.job.x + 0.4, 1e-6)
    w.out_of_order = true w.run(0.4)
    T.equal(w.held(), 0) T.equal(w.hint, Tv.TEXT.broken)
    w.out_of_order = false w.run(0.4)
    T.equal(w.held(), 1)
    w.pieces = {} w.run(0.4)
    T.equal(w.held(), 0) T.equal(w.hint, nil)
end)

T.test("only the nearest ones play, and one sound", function()
    local w = world()
    for i = 2, 6 do w.pieces[i] = { id = "a", uid = i, model = "prop_am_tv_04a", x = i * 2, y = 0, z = 10.5, h = 0, e = "tv" .. i } end
    for i = 1, 6 do w.tv.on["a/" .. i] = { channel = i } end
    w.run(0.5)
    local n = 0
    for _ in pairs(w.tv.shows) do n += 1 end
    T.equal(n, Tv.MAX)
    T.truthy(w.tv.shows["a/1"] and w.tv.shows["a/2"] and w.tv.shows["a/3"])
    T.equal(w.playing(), 1)
    w.x = 8 w.run(0.5)
    T.truthy(w.tv.shows["a/4"])
    T.equal(w.playing(), 1)
end)

T.test("the sound starts again when it ends, and a sound that cannot play stops nothing", function()
    local w = world()
    w.press()
    w.sounds[1].on = false
    w.run(0.3)
    T.equal(w.playing(), 1)
    local s = world()
    s.silent = true
    s.press()
    T.truthy(s.said("MUTE|talk"))
    T.truthy(s.said("SHOW|"))
end)

T.test("whatever call fails, all is given back, and it starts again later", function()
    for _, name in ipairs({ "where", "ray", "light", "poll", "pressed" }) do
        local w = world({ takes = { glass = "no target" } })
        w.press()
        T.wait(1)
        w.broken[name] = true
        w.run(1)
        T.equal(w.held(), 0, name) T.equal(w.playing(), 0, name)
        T.truthy(w.said("VCL|TV|ERROR|"), name)
        w.broken = {}
        w.run(6)
        T.equal(w.held(), 1, name)
    end
end)

T.test("what the game does not take back is asked again ; the end of the script leaves nothing", function()
    local w = world({ takes = { glass = "no target" } })
    w.press()
    w.stuck = true
    w.press()
    T.equal(w.held(), 1)
    w.stuck = false w.run(0.1)
    T.equal(w.held(), 0)
    w.press()
    T.truthy(w.tv:unload())
    T.equal(w.held(), 0) T.equal(w.playing(), 0)
    T.equal(next(w.tv.on), nil)
end)

-- The drawn picture ----------------------------------------------------------------------------------------------------------------
local function area(list) local a = 0 for _, q in ipairs(list) do a += q[3] * q[4] end return a end

T.test("the drawn picture lies on the glass, corner on corner", function()
    local w = world()
    w.press() w.run(0.5)
    for _ = 1, 9 do w.draw() end
    T.truthy(w.draw() > 0)
    local x1, x2, y1, y2 = 1e9, -1e9, 1e9, -1e9
    for _, q in ipairs(w.D.rects) do
        x1, x2, y1, y2 = math.min(x1, q[1]), math.max(x2, q[1] + q[3]), math.min(y1, q[2]), math.max(y2, q[2] + q[4])
    end
    -- By hand: the eye 2.668 m before the glass, 0.7805 m above its middle, 50 degrees high.
    local k = 540 / math.tan(math.rad(25)) / 2.668
    T.near(x1, 960 - 0.616 * k, 1) T.near(x2, 960 + 0.616 * k, 1.5)
    T.near(y1, 540 + (11.7 - 11.265) * k, 1) T.near(y2, 540 + (11.7 - 10.574) * k, 1.5)
end)

T.test("seen from the side it is cut in columns that follow the slope ; from behind, edge on, or in a menu it is not drawn", function()
    local w = world()
    w.press()
    w.x, w.h = -1.6, -0.9
    for _ = 1, 10 do w.draw() end
    local n = w.draw()
    T.truthy(n > 0 and n <= Tv.PIECES * 2, tostring(n))
    w.busy = true T.equal(w.draw(), 0) w.busy = false
    w.y = 4 T.equal(w.draw(), 0)
    w.y, w.x = 1.45, -2 T.equal(w.draw(), 0)
end)

T.test("a wall hides the part that is behind it, his body cuts what is behind him", function()
    local w = world()
    w.press()
    w.y = -3
    for _ = 1, 9 do w.draw() end
    w.x = 5                                     -- the body is aside: the camera follows w.x, so it is moved below
    local cam = w.port.camera
    w.port.camera = function() return 0, -3, 11.7, 0, 0, 16 / 9, math.rad(50) end
    for _ = 1, 9 do w.draw() end
    w.draw()
    local whole = area(w.D.rects)
    w.wall = function(_, _, _, x) if x < -0.2 then return x, 0, 0 end return nil end
    for _ = 1, 9 do w.draw() end
    w.draw()
    local left = 1e9
    for _, q in ipairs(w.D.rects) do left = math.min(left, q[1]) end
    T.truthy(left > 800, tostring(left))
    T.truthy(area(w.D.rects) < 0.8 * whole)
    w.wall = function() return 0, 0, 0 end
    for _ = 1, 9 do w.draw() end
    T.equal(w.draw(), 0)
    w.wall = nil
    for _ = 1, 9 do w.draw() end
    w.x, w.y = 0, -1.2                          -- he stands in the way
    w.draw()
    T.truthy(area(w.D.rects) < 0.8 * whole)
    w.port.camera = cam
end)

T.test("a drawn picture that is not where the game says the glass is, is given up", function()
    local w = world()
    w.project = function() return 0.1, 0.1 end
    w.press()
    for _ = 1, 200 do w.draw() end
    T.truthy(w.said("PROJECT|off by"))
    T.truthy(w.said("SHOW|prop_am_tv_04a|light"))
    T.equal(w.draw(), 0)
    T.equal(Tv.TRY.photo, false)
    Tv.TRY.drawn, Tv.TRY.photo = true, true
end)

T.test("every channel paints within its picture, at any time, within the count", function()
    for _, row in ipairs(Tv.DRAWN) do
        for i = 0, 400 do
            if i % 100 == 0 then T.wait(1) end
            local n = 0
            row.paint(function(a, b, c, d, r, g, bl)
                n += 1
                assert(type(d) == "number" and r >= 0 and r <= 255 and g >= 0 and g <= 255 and bl >= 0 and bl <= 255)
            end, i * 0.37)
            assert(n <= 40, row.name .. n)
            local r, g, b, k = Tv.glow(row, i * 0.37)
            assert(r <= 255 and g <= 255 and b <= 255 and k > 0.3 and k < 1.6)
        end
        assert(row.sound == nil or table.find({ "talk", "music", "crowd", "static" }, row.sound))
    end
end)

-- The pictures of the game -----------------------------------------------------------------------------------------------------------
-- A home whose game gives pictures, seen by a camera that stands still while he goes elsewhere.
local function cinema(opts)
    opts = opts or {}
    opts.pictures, opts.screen = true, false
    local w = world(opts)
    w.press()
    w.cam = { 0, -3, 11.7, 0, 0 }
    w.port.camera = function() return w.cam[1], w.cam[2], w.cam[3], w.cam[4], w.cam[5], 16 / 9, math.rad(50) end
    w.x, w.y = 5, -1.2
    function w.watch(seconds)
        for i = 1, math.ceil(seconds / 0.1) do
            w.t += 0.1 w.tv.clock += 0.1
            if i % 4 == 0 then T.wait(1) end
            w.D.rects, w.sprites, w.letters = {}, {}, {}
            w.tv:draw(w.D)
        end
    end
    return w
end
-- The pieces of the picture that stand side by side in one row of it, as pairs: the left one, the right one. (Since 0.1.1 a glass whose
-- sides lean on the screen is cut in rows as well: sorting by x alone no longer gives neighbours.)
local function pairs_of(w)
    local out = {}
    for _, a in ipairs(w.sprites) do for _, b in ipairs(w.sprites) do
        if a ~= b and a[1] == b[1] and math.abs(b[6] - a[8]) < 1e-9 and math.abs((a[7] + a[9]) - (b[7] + b[9])) < math.min(a[9] - a[7], b[9] - b[7]) then out[#out + 1] = { a, b } end
    end end
    return out
end
local function covered(w) local a = 0 for _, q in ipairs(w.sprites) do a += q[4] * q[5] end return a end

T.test("by default the unlit screens of the game are off, and its pictures come before our drawing", function()
    T.equal(AS_IS.screen, false) T.equal(AS_IS.movie, false) T.equal(AS_IS.photo, true) T.equal(AS_IS.drawn, true)
    local w = world({ pictures = true, screen = false })
    w.press()
    T.truthy(w.said("SHOW|prop_am_tv_04a|photo|news"), table.concat(w.lines, "\n"))
    w = world({ screen = false })                                   -- a VISE without pictures: the drawing, as before
    w.press()
    T.truthy(w.said("photo|refused|no pictures")) T.truthy(w.said("SHOW|prop_am_tv_04a|drawn|news"))
end)

T.test("a picture fills the glass to its corners, whole, the part of it that is shown always inside it", function()
    local w = cinema()
    w.watch(2)
    local k = 540 / math.tan(math.rad(25)) / 2.968
    local x1, x2, y1, y2, u1, u2 = 9, -9, 9, -9, 9, -9
    T.truthy(#w.sprites >= 1 and #w.sprites <= 3, "seen from the front one strip or two are enough: " .. #w.sprites)
    for _, q in ipairs(w.sprites) do
        x1, x2, y1, y2 = math.min(x1, q[2] - q[4] / 2), math.max(x2, q[2] + q[4] / 2), math.min(y1, q[3] - q[5] / 2), math.max(y2, q[3] + q[5] / 2)
        u1, u2 = math.min(u1, q[6]), math.max(u2, q[8])
    end
    T.near(x1 * 1920, 960 - 0.616 * k, 1.5) T.near(x2 * 1920, 960 + 0.616 * k, 1.5)
    T.near(y1 * 1080, 540 + (11.7 - 11.265) * k, 1.5) T.near(y2 * 1080, 540 + (11.7 - 10.574) * k, 1.5)
    T.truthy(u1 >= 0 and u2 <= 1)
    -- at any time, for a wide, a square and an old glass
    for i = 0, 300 do
        for _, glass in ipairs({ 1.78, 1.22, 2.3 }) do for _, a in ipairs({ 1, 2 }) do for _, f in ipairs({ -0.12, 0, 0.5, 1 }) do
            local ua, va, ub, vb = Tv.window(i, f, glass, a)
            assert(ua >= 0 and va >= 0 and ub <= 1 and vb <= 1 and ub > ua and vb > va)
            assert(math.abs((ub - ua) * a / (vb - va) - glass) < 0.001, "not stretched")
        end end end
        if i % 50 == 0 then T.wait(1) end
    end
end)

T.test("from the side it is cut in strips that follow the slope, each with its own part of the picture", function()
    local w = cinema()
    w.cam = { -1.6, -1.6, 11.7, -0.2, -0.8 }
    w.watch(2)
    T.truthy(#w.sprites >= 6)
    local beside = pairs_of(w)
    T.truthy(#beside >= 6, #beside)
    for _, p in ipairs(beside) do T.near(p[2][2] - p[2][4] / 2, p[1][2] + p[1][4] / 2, 5e-4, "no gap, no overlap") end
end)

T.test("two pictures are held at most, one after the other, all given back when he looks away, turns it off or leaves", function()
    local w = cinema({ slow = 0.4 })
    local names = {}
    for i = 1, 350 do
        if i % 4 == 0 then T.wait(1) end
        w.watch(0.1)
        for name in w.holds do names[name] = true end
    end
    local n = 0 for _ in names do n += 1 end
    T.truthy(n >= 5, n) T.truthy(w.most <= 2, "held at once: " .. w.most)
    w.watch(1) T.truthy(next(w.holds) ~= nil)
    w.cam = { 0, -3, 11.7, 0, math.pi } w.run(2)                       -- his back to it
    T.equal(next(w.holds), nil)
    w.cam = { 0, -3, 11.7, 0, 0 } w.watch(1)
    w.x, w.y = 0, -1.2 w.press()                                        -- off
    w.run(0.3) T.equal(next(w.holds), nil)
    w.press() w.watch(1) T.truthy(next(w.holds) ~= nil)
    w.home = nil w.run(0.5) T.equal(next(w.holds), nil)
    w.home = "a" w.run(0.5) w.watch(1)
    w.stuck = true w.tv:release() w.stuck = false                       -- the game does not take them back now
    w.home = nil w.run(1) T.equal(next(w.holds), nil)
    w.home = "a" w.run(0.5) w.watch(1) w.tv:unload() T.equal(next(w.holds), nil)
    w.home = "a" w.press() w.watch(1) w.broken.sprite = true w.watch(0.1) w.broken = {}
    T.equal(next(w.holds), nil)
end)

T.test("never more than 58 things in a frame, whatever stands before it, on every channel", function()
    local w = cinema()
    for i = 1, #Tv.PHOTO do
        w.x, w.y = 0, -1.2 w.channel()
        for _, at in ipairs({ { 0, -3, 0 }, { -1.6, -1.6, -0.8 }, { 1.4, -1.0, 0.95 } }) do
            w.cam = { at[1], at[2], 11.7, -0.1, at[3] }
            w.x, w.y = at[1] * 0.4, at[2] * 0.4
            for i = 1, 40 do
                if i % 2 == 0 then T.wait(1) end
                w.watch(0.3)
                T.truthy(#w.sprites + #w.D.rects + #w.letters <= Tv.SPRITES, #w.sprites .. "+" .. #w.D.rects .. "+" .. #w.letters)
            end
        end
    end
    T.equal(w.said("ERROR"), false)
end)

T.test("his body hides what is behind it and nothing more", function()
    local w = cinema()
    w.watch(1.5)
    local whole = covered(w)
    w.x, w.y = 0, -1.2
    w.watch(0.1)
    local part = covered(w) / whole
    T.truthy(part > 0.35 and part < 0.85, "a narrow shape before a TV of 1.23 m: " .. part)
    -- what is left on both sides of him, right up to his shoulders
    local left, right = false, false
    for _, q in ipairs(w.sprites) do
        if q[2] < 0.42 then left = true elseif q[2] > 0.58 then right = true end
    end
    T.truthy(left and right)
    -- by his bones: sitting low, only his head is before it
    local function at(x, y, z) return { x, y, z } end
    w.bones = {}
    for _, name in ipairs(Port.BONES) do w.bones[name] = at(0, -1.2, 9.8) end
    w.bones.skel_head = at(0, -1.2, 10.75)
    w.watch(0.1)
    T.truthy(covered(w) / whole > 0.85, covered(w) / whole)
    -- behind the TV, or behind the eye, he hides nothing
    for _, name in ipairs(Port.BONES) do w.bones[name] = at(0, 0.6, 11) end
    w.watch(0.1) T.near(covered(w), whole, whole * 0.02)
    for _, name in ipairs(Port.BONES) do w.bones[name] = at(0, -3.5, 11) end
    w.watch(0.1) T.near(covered(w), whole, whole * 0.02)
end)

-- Seen in game on 27 Dec 2026 (alpha30a), at 45 degrees: a staircase of 8 points along the lower edge, over the frame of the TV.
T.test("seen at 45 degrees its edges are smooth, inside the frame, and nothing is written on them", function()
    local w = cinema()
    w.cam = { -2.2, -2.2, 11.5, -0.2, -math.pi / 4 }
    w.watch(2)
    T.truthy(#w.sprites > 25 and #w.sprites + #w.D.rects + #w.letters <= Tv.SPRITES, #w.sprites)
    T.equal(#w.letters, 0)
    local V = Tv.view(w.tv.shows["a/1"].world, Tv.lens(-2.2, -2.2, 11.5, -0.2, -math.pi / 4, 16 / 9, math.rad(50)), -2.2, -2.2, 11.5)
    local beside = pairs_of(w)
    T.truthy(#beside > 15, #beside)
    for _, p in ipairs(beside) do
        -- 5 points when it was cut in strips only ; the pieces are now shared with the sides, which lean here.
        local a, b = p[1], p[2]
        T.truthy(math.abs((a[3] - a[5] / 2) - (b[3] - b[5] / 2)) * 1080 < 12 and math.abs((a[3] + a[5] / 2) - (b[3] + b[5] / 2)) * 1080 < 12, "a step")
    end
    for _, q in ipairs(w.sprites) do
        local top, foot = (q[3] - q[5] / 2) * 1080, (q[3] + q[5] / 2) * 1080
        -- the corners of the strip are within the four lines of the glass
        for _, x in ipairs({ q[2] - q[4] / 2 + 0.0002, q[2] + q[4] / 2 - 0.0002 }) do
            local function line(p, r) local k = (x - p[1] / p[3]) / (r[1] / r[3] - p[1] / p[3]) return (p[2] / p[3] + (r[2] / r[3] - p[2] / p[3]) * k) * 1080 end
            T.truthy(top >= line(V[1], V[2]) - 1.5 and foot <= line(V[3], V[4]) + 1.5, "over the frame: " .. top - line(V[1], V[2]) .. " " .. foot - line(V[3], V[4]))
        end
    end
end)

-- Seen in game on 0.1.0: the picture slid beside the TV while the view turned, went away from some places, and lay over furniture.
-- The game is played as it is here: what is drawn with the camera the game tells is seen with the camera of the next frame.
local ALL = { { -0.5, 0.5, -1, -1 }, { 0.5, 0.5, 1, -1 }, { -0.5, -0.5, -1, 1 }, { 0.5, -0.5, 1, 1 } }
-- In points of 1920 x 1080: the worst corner of the glass, and how far the picture goes over its edges, for the camera c.
local function beside_the_glass(w, c)
    local W, lens, at = w.tv.shows["a/1"].world, Tv.lens(c[1], c[2], c[3], c[4], c[5], 16 / 9, math.rad(50)), {}
    local worst, over = 0, 0
    for i, s in ipairs(ALL) do
        local p = {}
        for k = 1, 3 do p[k] = W.c[k] + W.r[k] * s[1] * W.w + W.u[k] * s[2] * W.t end
        local X, Y, Z = lens(p)
        at[i] = { X / Z * 1920, Y / Z * 1080 }
        local best = 1e9
        for _, q in ipairs(w.sprites) do
            best = math.min(best, math.sqrt(((q[2] + s[3] * q[4] / 2) * 1920 - at[i][1]) ^ 2 + ((q[3] + s[4] * q[5] / 2) * 1080 - at[i][2]) ^ 2))
        end
        worst = math.max(worst, best)
    end
    for _, e in ipairs({ { 1, 2 }, { 2, 4 }, { 4, 3 }, { 3, 1 } }) do
        local a, b = at[e[1]], at[e[2]]
        local dx, dy = b[1] - a[1], b[2] - a[2]
        for _, q in ipairs(w.sprites) do for sx = -1, 1, 2 do for sy = -1, 1, 2 do
            over = math.max(over, (((q[2] + sx * q[4] / 2) * 1920 - a[1]) * dy - ((q[3] + sy * q[5] / 2) * 1080 - a[2]) * dx) / math.sqrt(dx * dx + dy * dy))
        end end end
    end
    return worst, over
end

T.test("while the view turns, walks or comes nearer the picture stays on the glass", function()
    for _, move in ipairs({ { 0, 0, 0, 0, 0.05 }, { 0, 0, 0, 0.02, -0.05 }, { 0.05, 0, 0, 0, 0.02 }, { 0, 0.05, 0.01, 0, 0 } }) do
        local w = cinema()
        local function at(k) local c = { 0, -3, 11.3, 0, 0 } for i = 1, 5 do c[i] += move[i] * (k - 5) end return c end
        w.cam = at(0) w.watch(2)
        for k = 1, 9 do
            w.cam = at(k - 1) w.tv.clock += 0.02 w.sprites = {}
            w.tv:draw(w.D)
            if k > 2 then
                local worst, over = beside_the_glass(w, at(k))
                T.truthy(#w.sprites > 0 and worst < 6 and over < 2, k .. ": " .. worst .. " " .. over)
            end
        end
        -- it stops: where the glass is, two frames later
        for _ = 1, 2 do w.tv.clock += 0.02 w.sprites = {} w.tv:draw(w.D) end
        T.truthy(beside_the_glass(w, w.cam) < 6)
    end
end)

T.test("a jump to another camera is not a movement, nor is a pause", function()
    local w = cinema()
    w.watch(2)
    for _, c in ipairs({ { 0.4, -2.2, 11.3, 0, 0.18 }, { -0.8, -2.5, 11.4, -0.02, -0.25 } }) do
        w.cam = c w.tv.clock += 0.02 w.sprites = {}
        w.tv:draw(w.D)                          -- 0.6 m and more in one frame: a cut
        for i = 1, 5 do T.near(({ w.tv:_eye() })[i], c[i], 1e-9) end
    end
    local c = { -0.8, -2.5, 11.4, -0.02, -0.15 }
    w.cam = c w.tv.clock += 0.5                 -- the same turn, half a second later
    T.near(({ w.tv:_eye() })[5], -0.15, 1e-9)
    w.cam = { -0.8, -2.5, 11.4, -0.02, -0.12 } w.tv.clock += 0.02
    T.near(({ w.tv:_eye() })[5], -0.09, 1e-9)
    T.near(({ w.tv:_eye() })[5], -0.09, 1e-9)   -- asked twice in a frame: the same
end)

T.test("seen from above and aside, its sides lean: the picture leans with them, and stays inside the frame", function()
    for _, c in ipairs({ { 0.9, -2.6, 12.6, -0.42, 0.75 }, { -1.4, -2.2, 12.3, -0.3, -0.1 }, { 0.3, -1.6, 12.2, -0.5, 0.0 } }) do
        local w = cinema()
        w.cam = c
        w.watch(2)
        local _, over = beside_the_glass(w, c)
        T.truthy(#w.sprites > 0 and over < 2, over)
        local before = over
        Tv.SIGHT = Tv.SIGHTS.old
        w.watch(2)
        _, over = beside_the_glass(w, c)
        Tv.SIGHT = Tv.SIGHTS.new
        T.truthy(over > 8, "the old way went over it: " .. over)
    end
end)

T.test("close to it, with a corner beside or behind the eye, what is on the screen is still pictured", function()
    local w = cinema()
    -- 0.27 m before the glass, at its right end, looking along it: its near corners are beside the eye
    w.cam = { 0.6, -0.3, 11.0, 0, 1.5 }
    w.watch(2)
    T.truthy(#w.sprites > 0, "nothing")
    for _, q in ipairs(w.sprites) do for i = 2, 9 do T.truthy(q[i] == q[i] and math.abs(q[i]) < 5, "piece " .. i .. " = " .. q[i]) end end
    T.truthy(#w.sprites + #w.D.rects + #w.letters <= Tv.SPRITES)
    Tv.SIGHT = Tv.SIGHTS.old
    w.watch(2)
    T.equal(#w.sprites, 0)
    Tv.SIGHT = Tv.SIGHTS.new
    -- and never from behind, all round
    for a = 0, 350, 10 do
        T.wait(1)
        local x, y = math.sin(math.rad(a)) * 1.1, -math.cos(math.rad(a)) * 1.1
        w.cam = { x, y, 11.1, 0, math.atan2(x, -y) }
        w.watch(1.5)
        if y > -0.032 then T.equal(#w.sprites, 0, "from behind, at " .. a) end
        if a <= 80 or a >= 280 then T.truthy(#w.sprites > 0, "missing at " .. a) end
    end
end)

T.test("two looks a frame at most ; what stands before it hides it whole, and what comes into view is hidden until looked at", function()
    local w = cinema()
    local looks = 0
    w.wall = function(_, _, _, x) looks += 1 return x, 0, 0 end
    w.cam = { 0, -3, 11, 0, 0 }
    for _ = 1, 40 do
        looks = 0
        w.watch(0.1)
        T.truthy(looks <= 2, looks) T.equal(#w.sprites, 0)
    end
    w.wall = nil w.watch(2.2)
    T.truthy(#w.sprites > 0)
    -- a cupboard to a third of its width: nothing over it, once looked at
    w.wall = function(_, _, _, x) if x < -0.21 then return x, 0, 0 end return nil end
    w.watch(2.2)
    for _, q in ipairs(w.sprites) do T.truthy(q[2] - q[4] / 2 > 0.5 - 0.21 / 2.968 * 540 / math.tan(math.rad(25)) / 1920, q[2]) end
    -- he looked elsewhere for a while: nothing is taken for seen
    w.cam = { 0, -3, 11, 0, math.pi } w.watch(1.5)
    w.wall = function(_, _, _, x) return x, 0, 0 end
    w.cam = { 0, -3, 11, 0, 0 }
    for _ = 1, 12 do w.watch(0.1) T.equal(#w.sprites, 0) end
end)

T.test("a camera that films without him cuts nothing out ; between belt and knees he has no hole", function()
    local w = cinema()
    w.watch(1.5)
    local whole = covered(w)
    w.x, w.y = -0.3, -1.4
    w.unseen = true
    w.watch(0.1) T.near(covered(w), whole, 1e-6)
    w.unseen = false
    w.watch(0.1) T.truthy(covered(w) < whole * 0.9)
    -- standing with his feet apart, low enough for his thighs to be before the glass
    local x, z = 0, 11.1
    w.bones = { skel_head = { x, -1.5, z + 0.68 }, skel_spine3 = { x, -1.5, z + 0.4 }, skel_pelvis = { x, -1.5, z },
        skel_l_upperarm = { x - 0.19, -1.5, z + 0.45 }, skel_l_forearm = { x - 0.24, -1.5, z + 0.17 }, skel_l_hand = { x - 0.26, -1.5, z - 0.08 },
        skel_r_upperarm = { x + 0.19, -1.5, z + 0.45 }, skel_r_forearm = { x + 0.24, -1.5, z + 0.17 }, skel_r_hand = { x + 0.26, -1.5, z - 0.08 },
        skel_l_thigh = { x - 0.13, -1.5, z - 0.05 }, skel_l_calf = { x - 0.2, -1.5, z - 0.48 }, skel_l_foot = { x - 0.15, -1.5, z - 0.88 },
        skel_r_thigh = { x + 0.13, -1.5, z - 0.05 }, skel_r_calf = { x + 0.2, -1.5, z - 0.48 }, skel_r_foot = { x + 0.15, -1.5, z - 0.88 } }
    w.cam = { 0, -3, 11, 0, 0 }
    w.watch(0.1)
    local lens = Tv.lens(0, -3, 11, 0, 0, 16 / 9, math.rad(50))
    for dx = -0.16, 0.161, 0.04 do for dz = -0.24, 0.4, 0.04 do
        local X, Y, W = lens({ x + dx, -1.5, z + dz })
        for _, q in ipairs(w.sprites) do
            T.truthy(math.abs(X / W - q[2]) > q[4] / 2 - 0.004 or math.abs(Y / W - q[3]) > q[5] / 2 - 0.002, dx .. "," .. dz .. " shows the picture")
        end
    end end
end)

T.test("a channel whose pictures are all missing gives way to the next ; without any, our own drawing", function()
    local missing = {}
    for _, name in ipairs(Tv.PHOTO[1].pictures) do missing[name] = true end
    local w = cinema({ missing = missing })
    w.watch(3)
    T.truthy(#w.sprites > 0) T.truthy(string.find(w.sprites[1][1], "ac_", 1, true))
    for _, row in ipairs(Tv.PHOTO) do for _, name in ipairs(row.pictures) do missing[name] = true end end
    w = cinema({ missing = missing })
    w.watch(12)
    T.truthy(w.said("photo|refused|no picture")) T.truthy(w.said("SHOW|prop_am_tv_04a|drawn"))
    T.equal(#w.sprites, 0) T.truthy(#w.D.rects > 5)
end)

T.test("it lights up with a white line, the news have their banner and the time, and no story picture is ever named", function()
    local w = cinema()
    w.watch(1)                                                      -- each part of the glass has been looked at
    w.tv.shows["a/1"].lit = w.tv.clock
    w.watch(0.1)
    T.equal(#w.sprites, 0) T.truthy(#w.D.rects >= 2)
    w.watch(1.5)
    T.truthy(#w.sprites > 0)
    local text = ""
    for _, l in ipairs(w.letters) do text ..= l[1] end
    T.equal(text, "COASTNEWS21:47")
    for _, row in ipairs(Tv.PHOTO) do
        T.truthy(row.title and row.bar and #row.pictures >= 2 and Tv.shot(row, 100) >= 0)
        for _, name in ipairs(row.pictures) do T.truthy(not name:find("_ch%d_") and not name:find("logo"), name) end
    end
end)

-- The game side ------------------------------------------------------------------------------------------------------------------------
-- A made-up game under the port: opts.target (the TV has one), opts.scale (the size can be read), opts.turn (it comes out wrong)
local function game(opts)
    opts = opts or {}
    local g = { calls = {}, objects = {}, n = 0, lines = {}, asked = {} }
    local N = { available = function() return not g.away end, handle_valid = function(e) return e ~= nil end }
    function N.call(name, sig, ...)
        local a = { ... }
        g.calls[name] = (g.calls[name] or 0) + 1
        if name == "HUD::_GET_ENTITY_RENDER_TARGET_ID" then return opts.target or -1 end
        if name == "GRAPHICS::_ALLOCATE_RENDER_TARGET" then return 77 end
        if name == "GRAPHICS::_UPDATE_RENDER_TARGET_ON_ENTITY" then g.on = a[3] return 1 end
        if name == "GRAPHICS::_GET_RENDERTARGET_NUM_OF_MODEL" then return opts.targets or 0 end
        if name == "GRAPHICS::_REMOVE_PER_ENTITY_RENDER_TARGET" then g.on = nil return end
        if name == "GRAPHICS::_DEALLOCATE_RENDER_TARGET" then g.freed = a[1] return true end
        if name == "HUD::GET_DEFAULT_SCRIPT_RENDERTARGET_RENDER_ID" then return 1 end
        if name == "HUD::SET_TEXT_RENDER_ID" then g.render = a[1] return true end
        if name == "OBJECT::_SET_OBJECT_SCALE" then g.objects[a[1]].scale = opts.scale and a[2] or 1 return true end
        if name == "ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS" then
            local o = g.objects[a[1]]
            local k, c, s = o.scale or 1, math.cos(o.pitch or 0), math.sin(o.pitch or 0)
            if opts.turn then s = -s end
            local x, y, z = a[2] * k, a[3] * k * c - a[4] * k * s, a[3] * k * s + a[4] * k * c
            local ch, sh = math.cos(o.h or 0), math.sin(o.h or 0)
            return o.x + x * ch - y * sh, o.y + x * sh + y * ch, o.z + z
        end
        error("not expected: " .. name)
    end
    local V = { ray = function() end, light = function() end, camera = function() return 0, 0, 0, 0, 0 end, screen = function() return 1.7, 0.8 end }
    function V.exists(e) return e == "tv" or g.objects[e] ~= nil end
    function V.valid() return not opts.lacks end
    function V.request(m, x, y, z) table.insert(g.asked, { m = m, x = x, y = y, z = z }) return true end
    function V.same(m, x, y, z, r)
        local out = {}
        for e, o in pairs(g.objects) do if o.m == m and math.abs(o.x - x) + math.abs(o.y - y) + math.abs(o.z - z) < r then table.insert(out, e) end end
        return out
    end
    function V.show(e, on) g.objects[e].shown = on end
    function V.solid(e, on) g.objects[e].solid = on end
    function V.freeze(e, on) g.objects[e].frozen = on end
    function V.place(e, x, y, z, h, pitch) local o = g.objects[e] o.x, o.y, o.z, o.h, o.pitch = x, y, z, h, pitch end
    function V.delete(e) g.objects[e] = nil return true end
    function g.come() for _, a in ipairs(g.asked) do g.n += 1 g.objects["o" .. g.n] = { m = a.m, x = a.x, y = a.y, z = a.z } end g.asked = {} end
    g.claims = Claims.new()
    g.size = { 1920, 1080 }
    local D = { width = function() return g.size[1] end, height = function() return g.size[2] end, set_screen = function(a, b) g.size = { a, b } end, rect = function() end }
    g.port = Port.new(V, { native = N, claims = g.claims, draw = D, input = {}, audio = {}, log = function(s) table.insert(g.lines, s) end })
    function g.job(model, scale)
        local w = Tv.place({ x = 3, y = 4, z = 5, h = 0.7 }, Tv.glass(model))
        return { e = "tv", tv = model, model = "le_screen_tv_16x9_01a", x = w.c[1], y = w.c[2], z = w.c[3], h = w.h, pitch = w.pitch, u = w.u, w = w.w, t = w.t, scale = scale }
    end
    function g.poll(h, seconds) local a, b for _ = 1, math.floor(seconds / 0.05) do a, b = g.port.poll("screen", h, 0.05) if a ~= "wait" then break end end return a, b end
    function g.count() local n = 0 for _ in pairs(g.objects) do n += 1 end return n end
    return g
end

T.test("game side: a screen comes, is turned, checked, shown, and taken away", function()
    for _, model in ipairs({ "prop_am_tv_01a", "prop_am_tv_02b" }) do
        local g = game()
        g.objects.other = { m = "le_screen_tv_16x9_01a", x = g.job(model).x, y = g.job(model).y, z = g.job(model).z }      -- the game's own, at the same place
        local h = g.port.open("screen", g.job(model))
        T.equal(g.poll(h, 0.3), "wait")
        g.come()
        T.equal(g.poll(h, 2), "ok")
        T.truthy(h.e ~= "other")
        local o = g.objects[h.e]
        T.truthy(o.shown and o.frozen and o.solid == false)
        T.equal(g.calls["OBJECT::_SET_OBJECT_SCALE"], nil)
        T.truthy(g.port.close("screen", h))
        T.equal(g.count(), 1)
        T.truthy(g.objects.other)
        T.equal(next(g.claims.held), nil) T.equal(next(g.claims.spots), nil)
    end
end)

T.test("game side: an enlarged screen is kept only when its size can be read back, and never when it stands wrong", function()
    local TvPort = require("vcl_tv_port")
    -- Seen in game on 27 Dec 2026: the screen is really that much bigger, and its axes still read 1. So by default it is trusted.
    T.equal(TvPort.SCALE, true) T.equal(TvPort.TRUST_SCALE, true)
    local real = game()
    local held = real.port.open("screen", real.job("prop_am_tv_04a", 2.3))
    real.come()
    T.equal(real.poll(held, 2), "ok")
    TvPort.SCALE, TvPort.TRUST_SCALE = false, false
    local none, small = game().port.open("screen", game().job("prop_am_tv_04a", 2.3))
    T.equal(none, nil) T.equal(small, "too small")
    TvPort.SCALE = true
    local g = game({ scale = true })
    local h = g.port.open("screen", g.job("prop_am_tv_04a", 2.3))
    g.come()
    T.equal(g.poll(h, 2), "ok")
    T.near(g.objects[h.e].scale, 2.3, 1e-9)
    local bad = game()
    h = bad.port.open("screen", bad.job("prop_am_tv_04a", 2.3))
    bad.come()
    local a, why = bad.poll(h, 2)
    T.equal(a, "no") T.equal(why, "not enlarged")
    T.equal(bad.objects[h.e].shown, false)
    bad.port.close("screen", h)
    T.equal(bad.count(), 0)
    local wrong = game({ turn = true })
    h = wrong.port.open("screen", wrong.job("prop_am_tv_01a"))
    wrong.come()
    a, why = wrong.poll(h, 2)
    T.equal(why, "wrong way")
    TvPort.SCALE, TvPort.TRUST_SCALE = true, true
end)

T.test("game side: pictures by the hash of their name, held and given back ; his bones ; the time", function()
    local calls, held, answer, ped = {}, {}, false, "p"
    local N = { available = function() return true end, handle_valid = function(e) return e ~= nil end }
    local bad = false
    function N.call(name, sig, ...)
        local a = { ... }
        calls[#calls + 1] = { name, sig, a }
        if name == "PLAYER::PLAYER_PED_ID" then return ped end
        if name == "ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME" then return bad and -1 or 7 end
        if name == "ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE" then return 1, 2, 3 end
        if name == "CLOCK::GET_CLOCK_HOURS" then return 9 elseif name == "CLOCK::GET_CLOCK_MINUTES" then return 5 end
    end
    local why = nil
    local ui = { texture_set = function(k) if why then return nil, why end held[k] = true return answer end,
        texture_set_release = function(k) if why then return false, why end held[k] = nil return true end }
    local D = { rect = function() end }
    local V = { camera = function() end, screen = function() end }
    local P = Port.new(V, { native = N, gameui = ui, draw = D, input = {}, audio = {} })
    T.equal(P.open("photo", {}), true)
    T.equal(P.picture("radio_v_rock"), false)
    answer = true
    T.equal(P.picture("radio_v_rock"), true)
    T.equal(next(held), vise.mm3_64("radio_v_rock"))
    P.sprite("radio_v_rock", 0.5, 0.5, 0.1, 0.1, 0, 0, 1, 1, 255)
    local c = calls[#calls]
    local n = 0
    for _ in string.gmatch(c[2]:sub(1, -3), "[^,]+") do n += 1 end
    T.equal(#c[3], n) T.equal(c[3][1], c[3][2]) T.equal(c[1], "GRAPHICS::_DRAW_SPRITE_WITH_UV")
    why = "unavailable" T.equal(P.close("photo", "radio_v_rock"), false) T.equal(P.picture("radio_v_rock"), false)
    why = "out_of_memory" T.equal(P.picture("radio_v_rock"), false)
    why = "not_found" T.equal(P.picture("radio_v_rock"), nil) T.equal(P.unpicture("radio_v_rock"), true)
    why = nil T.equal(P.unpicture("radio_v_rock"), true) T.equal(next(held), nil)
    T.equal(P.time(), "09:05")
    T.near(P.bones().skel_head[3], 3, 0)
    n = #calls P.bones() T.equal(#calls - n, 1 + #Port.BONES)             -- the numbers of the bones are asked once
    for _, l in ipairs(Tv.LIMBS) do T.truthy(table.find(Port.BONES, l[1]) and table.find(Port.BONES, l[2])) end
    ped, bad = "lucia", true
    T.equal(P.bones(), nil)
    -- a VISE without them
    P = Port.new(V, { native = N, gameui = {}, draw = D, input = {}, audio = {} })
    local none, no = P.open("photo", {})
    T.equal(none, nil) T.equal(no, "no pictures")
end)

T.test("a frame of a television costs little of what one tick may cost", function()
    local w = cinema()
    w.bones = {}
    for i, name in ipairs(Port.BONES) do w.bones[name] = { 0.1 * math.sin(i), -1.2, 9.9 + 0.07 * i } end
    w.cam = { -1.6, -1.6, 11.7, -0.2, -0.8 }
    w.watch(2)
    T.wait(1)
    for _ = 1, 8 do w.D.rects, w.sprites, w.letters = {}, {}, {} w.tv:draw(w.D) end       -- 8 in one go: under 15 000 steps each
    T.truthy(#w.sprites > 0)
end)

T.test("game side: a screen that comes too late is taken away", function()
    local g = game()
    local h = g.port.open("screen", g.job("prop_am_tv_01a"))
    local a, why = g.poll(h, 6)
    T.equal(a, "no") T.equal(why, "no object")
    g.port.close("screen", h)
    g.port.sweep(0.05)
    g.come()
    for _ = 1, 30 do g.port.sweep(0.05) end
    T.equal(g.count(), 0)
    T.equal(next(g.claims.spots), nil)
end)

T.test("every TV takes a picture on its glass, or has a twin before it that does ; the old round one has neither", function()
    for _, k in ipairs(EVERY) do
        local model = "prop_am_tv_" .. k
        local c, g = Tv.canvas(model), Tv.glass(model)
        if k == "07a" then T.equal(c, nil)
        else
            T.truthy(c, model)
            T.equal(c.twin == nil, Tv.CROPS[k] ~= nil, model)
            local q = c.crop
            local shape = (g.x2 - g.x1) / math.sqrt((g.z2 - g.z1) ^ 2 + (g.y2 - g.y1) ^ 2)
            -- the part that is seen has the shape of the glass: nothing is stretched
            T.truthy(math.abs((q.u2 - q.u1) * q.w / ((q.v2 - q.v1) * q.h) / shape - 1) < 0.05, model)
        end
    end
    T.equal(Tv.canvas("prop_am_tv_04a").key, Tv.canvas("prop_am_tv_04b").key)
    T.equal(Tv.canvas("prop_am_lamp_01a"), nil)
end)

T.test("on the glass: the picture covers what the glass shows, exactly ; the banner is inside ; nothing on the player's screen", function()
    for _, k in ipairs({ "02a", "04b", "05a", "06a" }) do
        local w = world({ takes = {}, pictures = true })
        w.pieces[1].model = "prop_am_tv_" .. k
        w.press() w.run(1) w.draw() w.run(0.3) w.draw()
        local c = Tv.canvas("prop_am_tv_" .. k).crop
        T.equal(#w.D.rects, 0) T.equal(#w.letters, 0)
        T.equal(#w.sprites, 1)
        local q = w.sprites[1]
        T.near(q[2] - q[4] / 2, c.u1, 1e-9) T.near(q[2] + q[4] / 2, c.u2, 1e-9)
        T.near(q[3] - q[5] / 2, c.v1, 1e-9) T.near(q[3] + q[5] / 2, c.v2, 1e-9)
        T.equal(#w.said_on_glass, 2)
        T.equal(w.said_on_glass[1][1], "COAST NEWS") T.equal(w.said_on_glass[2][1], "21:47")
        for _, l in ipairs(w.said_on_glass) do
            T.truthy(l[2] > c.u1 * 1000 and l[2] < c.u2 * 1000 and l[3] > c.v1 * 1000 and l[3] + l[4].size < c.v2 * 1000)
        end
    end
end)

T.test("one canvas: the nearest TV has it, one that shows another part of it waits dark, and it follows him", function()
    local w = world({ takes = {} })
    w.pieces[2] = { id = "a", uid = 2, model = "prop_am_tv_02a", x = 6, y = 0, z = 10.5, h = 0, e = "tv2" }
    w.pieces[3] = { id = "a", uid = 3, model = "prop_am_tv_04b", x = 9, y = 0, z = 11, h = 0, e = "tv3" }
    for i = 1, 3 do w.tv.on["a/" .. i] = { channel = i } end
    w.run(0.6)
    local S = w.tv.shows
    T.equal(S["a/1"].method, "glass") T.equal(S["a/2"].method, "dark") T.equal(S["a/3"].method, "glass")       -- 3 shows the same part
    T.equal(w.held(), 2)
    w.painted = 0 w.draw() T.equal(w.painted, 1)
    w.x = 3.2 w.run(0.6)                                    -- hardly nearer to the other one: it stays
    T.equal(w.tv.leads, "a/1")
    w.x = 5.5 w.run(0.6)
    T.equal(w.tv.leads, "a/2") T.equal(S["a/2"].method, "glass") T.equal(S["a/1"].method, "dark")
    T.equal(w.held(), 1)
    -- the phone takes it, then gives it back
    w.phone = true w.run(0.6)
    T.equal(w.held(), 0) T.equal(S["a/2"].method, "dark")
    w.painted = 0 w.draw() T.equal(w.painted, 0)
    w.phone = false w.run(0.6)
    T.equal(S["a/2"].method, "glass")
    w.tv:unload() T.equal(w.held(), 0)
end)

T.test("game side: the canvas is only taken when the model has a target, is shared, and given back ; the drawing too, on error", function()
    local function job(g, k) local j = g.job("prop_am_tv_" .. k) local c = Tv.canvas(j.tv) j.crop = c.crop return j end
    local g = game()
    local h, why = g.port.open("glass", job(g, "04b"))
    T.equal(h, nil) T.equal(why, "no target")
    T.equal(g.calls["GRAPHICS::_ALLOCATE_RENDER_TARGET"], nil)
    g = game({ targets = 1 })
    h = g.port.open("glass", job(g, "04b"))
    T.equal(g.on, 77) T.equal(Canvas.owner, "tv")
    T.equal(g.port.poll("glass", h, 0.05), "ok")
    local two = g.port.open("glass", job(g, "04b"))
    T.truthy(two)
    T.equal(g.calls["GRAPHICS::_ALLOCATE_RENDER_TARGET"], 1)
    local no, other = g.port.open("glass", job(g, "02a"))
    T.equal(no, nil) T.equal(other, "another canvas")
    T.truthy(not pcall(g.port.paint, h, function() T.equal(g.render, 77) error("x") end))
    T.equal(g.render, 1) T.equal(g.size[1], 1920)
    g.port.close("glass", two)
    T.equal(g.freed, nil)
    g.port.close("glass", h)
    T.equal(g.on, nil) T.equal(g.freed, 77) T.equal(Canvas.owner, nil)
    -- the phone takes it: put away at once, before the phone asks for its own
    h = g.port.open("glass", job(g, "04b"))
    g.freed = nil
    Canvas.take("phone", function() end)
    T.equal(g.freed, 77) T.equal(g.on, nil)
    T.equal(g.port.canvas_free(), false)
    T.equal(g.port.poll("glass", h, 0.05), "wait")
    local painted = false
    g.port.paint(h, function() painted = true end)
    T.equal(painted, false)
    g.port.close("glass", h)
    T.equal(Canvas.owner, "phone")
    no, other = g.port.open("glass", job(g, "04b"))
    T.equal(no, nil) T.equal(other, "canvas taken")
    Canvas.free("phone")
    g.away = true
    T.equal(g.port.close("glass", h), false)
end)

T.test("game side: the twin stands with its glass just before the glass of the TV, as large and leaning as it, and goes with the picture", function()
    for _, k in ipairs({ "04a", "05a", "10a", "11a", "02d", "08a", "09a" }) do
        local model = "prop_am_tv_" .. k
        local g = game({ targets = 1, scale = true })
        local place = Tv.place({ x = 3, y = 4, z = 5, h = 0.7 }, Tv.glass(model))
        local job = Tv._job(nil, { g = Tv.glass(model), world = place, piece = { e = "tv", model = model } }, "glass", {})
        local h = g.port.open("glass", job)
        T.truthy(h, model)
        T.equal(g.on, nil)
        g.come()
        local state, why
        for _ = 1, 40 do state, why = g.port.poll("glass", h, 0.05) if state ~= "wait" then break end end
        T.equal(state, "ok", model .. " " .. tostring(why))
        T.equal(g.on, 77)
        local _, o = next(g.objects)
        T.equal(o.m, "prop_am_tv_04b") T.truthy(o.shown and o.frozen and o.solid == false)
        -- the middle of its glass, by hand: turned by its lean, then by its heading
        local t, scale = Tv.glass("prop_am_tv_04b"), o.scale or 1
        local x, y, z = (t.x1 + t.x2) / 2 * scale, t.y1 * scale, (t.z1 + t.z2) / 2 * scale
        local c, sn = math.cos(o.pitch), math.sin(o.pitch)
        y, z = y * c - z * sn, y * sn + z * c
        c, sn = math.cos(o.h), math.sin(o.h)
        x, y = o.x + x * c - y * sn, o.y + x * sn + y * c
        z += o.z
        for i, v in ipairs({ x, y, z }) do T.near(v, place.c[i] + place.n[i] * Tv.GAP, 1e-6, model) end
        T.truthy((t.x2 - t.x1) * scale >= place.w - 1e-6 and (t.x2 - t.x1) * scale < place.w * 1.12, model)
        T.truthy(g.port.close("glass", h))
        T.equal(g.count(), 0) T.equal(g.freed, 77)
    end
end)

T.test("game side: no film is asked for while no name is known", function()
    local g = game()
    local h, why = g.port.open("movie", g.job("prop_am_tv_04a"))
    T.equal(h, nil) T.equal(why, "no name known")
    T.equal(next(g.calls), nil)
    T.equal(Tv.TRY.movie, false)
end)

T.test("the TVs of the home, from VCL's own modules: only those that stand there", function()
    local list = { { uid = 1, model = "prop_am_tv_04a", x = 1, y = 2, z = 3, h = 0 }, { uid = 2, model = "prop_am_tv_04b", x = 1, y = 2, z = 3, h = 0 },
        { uid = 3, model = "prop_am_tv_stand_01", x = 1, y = 2, z = 3, h = 0 }, { uid = 4, model = "prop_am_tv_04b", x = 1, y = 2, z = 3, h = 0 } }
    local where = "a"
    local S = Tv.source({ where = function() return where end, interiors = { version = function() return 1 end, list = function() return list end },
        runtime = { active = { a = { ents = { [1] = { state = "live", handle = "x" }, [2] = { state = "want" }, [3] = { state = "live", handle = "y" },
            [4] = { state = "live", handle = "z", preview = true } } } } } })
    local got = S.pieces()
    T.equal(#got, 1) T.equal(got[1].e, "x")
    where = nil
    T.equal(#S.pieces(), 0)
end)
