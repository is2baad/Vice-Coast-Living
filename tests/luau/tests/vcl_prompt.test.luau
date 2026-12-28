-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The prompts: how a line is read, how it comes and goes, what it draws, and the game's own prompt, which must never
-- outlive its reason. Drawn with VISE's real drawing module in its recording mode; the game is made up.
local T = require("vise_test")
local P = require("vcl_prompt")
local Port = require("vcl_prompt_port")
local Draw = require("ui_kit_draw")

local DT = 1 / 60

-- opts: native, words_fail, make_fail, make_wordless, drop_fail
local function world(opts)
    opts = opts or {}
    local w = { t = 0, live = {}, n = 0, made = 0, lines = {}, device = "keyboard", sx = 0.5, sy = 0.5, max = 0, broken = {} }
    local function guard(name) if w.broken[name] then error("the game refused " .. name) end end
    w.port = {
        project = function(x, y, z) guard("project") if w.away then return nil end return w.sx + (x or 0) * 0.1, w.sy end,
        device = function() return w.device, w.family end,
        make = function(words, x, y, z)
            guard("make")
            if opts.make_fail then return nil, "no" end
            w.n, w.made = w.n + 1, w.made + 1
            w.live[w.n] = { words = words, x = x, y = y, z = z }
            local count = 0
            for _ in pairs(w.live) do count = count + 1 end
            w.max = math.max(w.max, count)
            return w.n, opts.make_wordless and "made without words" or nil
        end,
        words = function(id, text) guard("words") if w.live[id] then w.live[id].words = text end return true end,
        exists = function(id) guard("exists") return w.live[id] ~= nil end,
        done = function(id) guard("done") return w.press_id == id end,
        drop = function(id) guard("drop") if w.stuck then return false, "stuck" end w.live[id] = nil return true end,
    }
    w.prompt = P.new({ port = w.port, native = opts.native, log = function(s) table.insert(w.lines, s) end })
    Draw.use("record")
    function w.tick(o, raw)
        w.t, w.ticks = w.t + DT, (w.ticks or 0) + 1
        if w.ticks % 8 == 0 then T.wait(0) end          -- VISE counts the steps between two waits
        w.prompt:poll(DT, raw)
        Draw.begin_frame(DT)
        local ok = w.prompt:frame(Draw, DT, o or {})
        w.pieces = #Draw.state.record
        return ok
    end
    function w.run(seconds, o) for _ = 1, math.floor(seconds / DT + 0.5) do w.tick(o) end end
    function w.count() local n = 0 for _ in pairs(w.live) do n = n + 1 end return n end
    function w.text()
        for _, l in pairs(w.live) do return l.words end
    end
    return w
end

local function widest()
    local a, b = math.huge, -math.huge
    for _, r in ipairs(Draw.state.record) do a, b = math.min(a, r[2]), math.max(b, r[2] + r[4]) end
    return a, b
end

T.test("every line of today is read", function()
    local r = P.parse("E   Lie down")
    T.equal(r.kind, "key") T.equal(r.key, "E") T.equal(r.words, "Lie down") T.equal(r.count, nil)
    r = P.parse("E - Paint this wall (1 / 5)")
    T.equal(r.kind, "key") T.equal(r.words, "Paint this wall") T.equal(r.count, "1/5")
    r = P.parse("E   Leave Apartment 2")
    T.equal(r.words, "Leave Apartment 2")
    r = P.parse("There is no room to sit here")
    T.equal(r.kind, "note") T.equal(r.words, "There is no room to sit here")
    r = P.parse("E is a letter")
    T.equal(r.kind, "note")
    T.equal(P.parse(nil), nil) T.equal(P.parse("  "), nil) T.equal(P.parse(12), nil)
end)

T.test("a work is read: what, how far, the movement, and no word of the stop key", function()
    local r = P.parse("Loosen the old faucet (1 / 2). Draw circles with the mouse or the right stick. Backspace - Stop")
    T.equal(r.kind, "work") T.equal(r.words, "Loosen the old faucet") T.equal(r.count, "1/2")
    T.equal(r.how, "Draw circles with the mouse or the right stick.")
    r = P.parse("Loosen the old faucet. Draw circles with the mouse or the right stick. Backspace - Stop")
    T.equal(r.words, "Loosen the old faucet") T.equal(r.how, "Draw circles with the mouse or the right stick.")
    r = P.parse("Tighten it (2 / 2). Backspace - Stop")
    T.equal(r.words, "Tighten it") T.equal(r.count, "2/2") T.equal(r.how, nil)
    r = P.parse("Move the mouse or the right stick to paint. Backspace - Stop")
    T.equal(r.words, nil) T.equal(r.how, "Move the mouse or the right stick to paint.")
    r = P.parse("Work. Backspace - Stop")
    T.equal(r.words, "Work") T.equal(r.how, nil)
    r = P.parse("Backspace - Stop")
    T.equal(r.kind, "work") T.equal(r.words, nil) T.equal(r.how, nil)
    T.equal(P.moved("Draw circles with the mouse or the right stick.", "pad"), "Draw circles with the right stick.")
    T.equal(P.moved("Draw circles with the mouse or the right stick.", "keyboard"), "Draw circles with the mouse.")
end)

T.test("every step of the repairs gives a tidy work", function()
    local W, S = require("vcl_handwork"), require("vcl_repair_steps")
    local seen = 0
    for _, act in pairs(W.ACTS) do
        local r = P.parse("Do this (1 / 3). " .. act.how .. " Backspace - Stop")
        T.equal(r.words, "Do this") T.equal(r.how, act.how)
        seen = seen + 1
    end
    T.truthy(seen >= 4)
    T.equal(type(S), "table")
end)

T.test("it grows from the dot to the key and its words, and fades away", function()
    local w = world()
    local o = { line = "E   Lie down", x = 0, y = 0, z = 0 }
    w.tick(o)
    local first = w.pieces
    T.truthy(first > 0 and first < 8, "at first a dot: " .. first)
    w.run(0.5, o)
    T.equal(w.prompt.a, 1) T.equal(w.prompt.g, 1)
    T.truthy(w.pieces > first + 20)
    w.tick({})
    T.truthy(w.pieces > 0, "it does not vanish at once")
    w.run(P.OUT + 0.05, {})
    T.equal(w.pieces, 0) T.equal(w.prompt.shown, nil)
end)

T.test("the same thing with other words does not blink, another thing starts from the dot", function()
    local w = world()
    w.run(0.5, { line = "E   Turn on the lamp", x = 0, y = 0, z = 0 })
    w.tick({ line = "E   Turn off the lamp", x = 0, y = 0, z = 0 })
    T.equal(w.prompt.g, 1)
    w.tick({ line = "E   Sit down", x = 2, y = 0, z = 0 })
    T.truthy(w.prompt.g < 0.2)
    -- Along a wall he paints, the point goes with him.
    w.run(0.5, { line = "E   Sit down", x = 2, y = 0, z = 0 })
    for i = 1, 60 do w.tick({ line = "E   Sit down", x = 2 + i * 0.02, y = 0, z = 0 }) end
    T.equal(w.prompt.g, 1)
end)

T.test("it stands on the thing, stays on the screen, and goes to the bottom without a place", function()
    local w = world()
    w.sx = 0.3
    w.run(0.5, { line = "E   Lie down", x = 0, y = 0, z = 0 })
    local a = widest()
    T.truthy(math.abs(a - 0.3 * Draw.width()) < 40, "at the thing: " .. a)
    w.sx = 0.999
    w.run(0.5, { line = "E   Leave the penthouse of the Signature Tower", x = 0, y = 0, z = 0 })
    local _, b = widest()
    T.truthy(b <= Draw.width(), "inside the screen: " .. b)
    w.away = true
    w.run(0.5, { line = "E   Lie down", x = 0, y = 0, z = 0 })
    local c, d = widest()
    T.truthy(math.abs((c + d) / 2 - Draw.width() / 2) < 25, "in the middle")
    w.run(0.5, { line = "E   Get up" })
    T.truthy(w.pieces > 10)
end)

T.test("things near by are dots, the one in use is not one of them", function()
    local w = world()
    w.run(0.4, { near = { { 1, 0, 0 }, { x = 2, y = 0, z = 0 } } })
    local two = w.pieces
    T.truthy(two >= 4 and two <= 8)
    w.run(0.4, { near = { { 1, 0, 0 } } })
    T.equal(w.pieces, two / 2)
    w.run(0.6, { line = "E   Sit down", x = 1, y = 0, z = 0, near = { { 1, 0, 0 } } })
    local n = 0
    for _ in pairs(w.prompt.dots) do n = n + 1 end
    T.equal(n, 0)
    local many = {}
    for i = 1, 40 do many[i] = { i, 0, 0 } end
    w.run(0.4, { near = many })
    n = 0
    for _ in pairs(w.prompt.dots) do n = n + 1 end
    T.truthy(n <= P.DOTS)
end)

T.test("it keeps to its share of the pieces of a frame", function()
    local w = world()
    for _, line in ipairs({ "E   Lie down", "E - Paint this wall (1 / 5)", "E   Leave the penthouse of the Signature Tower at Vice Beach",
        "Loosen the old faucet with the wrench (1 / 2). Flick up and down with the mouse or the right stick: one flick, one blow. Backspace - Stop",
        "Something is in the way of the door, and the door is far too heavy to be pushed against it" }) do
        for _, dev in ipairs({ "keyboard", "pad" }) do
            w.device = dev
            w.run(0.5, { line = line, x = 0, y = 0, z = 0, share = 0.5 })
            T.truthy(w.pieces <= P.PIECES + 45, line .. ": " .. w.pieces)
            T.equal(Draw.state.dropped, 0)
        end
    end
end)

T.test("a fault while drawing is told, and the caller writes the line", function()
    local w = world()
    T.equal(w.prompt:frame({ shape = function() error("x") end, text = function() end, round_rect = function() end, measure = function() return 1 end,
        cap_size = function() return 1 end, rect = function() end, line = function() end, frame = function() end, width = function() return 1920 end,
        height = function() return 1080 end }, DT, { line = "E   Sit down" }), false)
    T.equal(#w.lines, 1)
    T.equal(w.prompt:frame(nil, DT, { line = "E   Sit down" }), false)
    T.equal(w.prompt:frame(nil, DT, {}), true)
    w.broken.project = true
    T.equal(w.tick({ line = "E   Sit down", x = 0, y = 0, z = 0 }), true)
end)

-- The game's own prompt --------------------------------------------------------------------------------------------------

local BED = { line = "E   Lie down", x = 1, y = 2, z = 3 }

T.test("the game's prompt is only asked for when it is wanted", function()
    local w = world()
    w.run(1, BED)
    T.equal(w.made, 0)
    w = world({ native = true })
    w.run(1, { line = "E   Get up" })               -- no place
    w.run(1, { line = "There is no room", x = 1, y = 2, z = 3 })
    T.equal(w.made, 0)
    w.run(1, BED)
    T.equal(w.made, 1) T.equal(w.text(), "LIE DOWN")
    T.equal(w.pieces, 0, "one prompt, not two")
end)

T.test("it goes with its reason: no line, another thing, nobody drawing", function()
    local w = world({ native = true })
    w.run(1, BED)
    T.equal(w.count(), 1)
    w.tick({}) w.tick({})
    T.equal(w.count(), 0)
    w.run(1, BED)
    w.run(1, { line = "E   Sit down", x = 5, y = 2, z = 3 })
    T.equal(w.count(), 1) T.equal(w.text(), "SIT DOWN")
    w.run(1, { line = "E - Sit (2 / 3)", x = 5, y = 2, z = 3 })
    T.equal(w.text(), "SIT  2/3") T.equal(w.max, 1)
    for _ = 1, 60 do w.prompt:poll(DT, false) end   -- the HUD stopped
    T.equal(w.count(), 0)
end)

T.test("a second key stands under the first, and then the game's prompt is not asked for", function()
    local w = world({ native = true })
    local o = { line = "E   Turn off the TV", more = "G   Next channel", x = 1, y = 2, z = 3 }
    w.run(1, o)
    T.equal(w.made, 0)
    local top, bottom = math.huge, -math.huge
    for _, r in ipairs(Draw.state.record) do top, bottom = math.min(top, r[3]), math.max(bottom, r[3] + r[5]) end
    T.truthy(bottom - top > P.STEP + P.CAP * 0.9)
    T.truthy(w.pieces <= P.PIECES + 45, "" .. w.pieces)
    local both = w.pieces
    o.more = nil
    w.run(0.5, { line = "E   Turn off the TV" })
    T.truthy(w.pieces < both)
    w.run(1, { line = "G   Turn on the TV", x = 1, y = 2, z = 3 })
    T.equal(w.made, 0, "the game's prompt is not for G")
    for _, family in ipairs({ "xbox", "dualsense" }) do
        w.device, w.family = "pad", family
        T.equal(w.tick({ line = "E   Turn off the TV", more = "G   Next channel", x = 1, y = 2, z = 3 }), true)
    end
end)

T.test("its press counts once, whichever way it came", function()
    local w = world({ native = true })
    w.run(1, BED)
    local port = w.prompt:share({ pressed = function() return w.e == true end })
    T.equal(port.pressed(), false)
    w.press_id = w.n
    w.tick(BED)
    T.equal(port.pressed(), true) T.equal(w.prompt:used(), true)
    w.tick(BED)
    T.equal(port.pressed(), false, "one tick only")
    w.press_id = nil
    w.run(1, BED)
    -- On a pad: Y is seen by us, then the game says its prompt was used.
    w.e = true
    w.tick(BED, true)
    T.equal(port.pressed(), true)
    w.e = false
    w.press_id = w.n
    for _ = 1, 10 do w.tick(BED) T.equal(port.pressed(), false) end
end)

T.test("at any fault it is left for the session, nothing stays, and ours is drawn", function()
    for _, name in ipairs({ "make", "words", "exists", "done" }) do
        local w = world({ native = true })
        if name ~= "make" then w.run(0.5, BED) end
        w.broken[name] = true
        w.run(1.5, { line = "E   Lie down here", x = 1, y = 2, z = 3 })
        T.equal(w.count(), 0, name) T.equal(w.prompt.native, false, name)
        T.truthy(w.pieces > 20, name .. ": ours is drawn")
        w.broken[name] = nil
        w.run(2, BED)
        T.equal(w.count(), 0, name .. ": not asked for again")
    end
    for _, o in ipairs({ { native = true, make_fail = true }, { native = true, make_wordless = true } }) do
        local w = world(o)
        w.run(1, BED)
        T.equal(w.count(), 0) T.equal(w.prompt.native, false) T.truthy(w.pieces > 20)
    end
end)

T.test("one that will not go is asked again until it does, and no other is made meanwhile", function()
    local w = world({ native = true })
    w.run(0.5, BED)
    w.stuck = true
    w.run(1, {})
    T.equal(w.count(), 1) T.equal(w.prompt.native, false)
    w.run(1, BED)
    T.equal(w.made, 1) T.truthy(w.pieces > 20)
    T.equal(w.prompt:close(), false)
    w.stuck = nil
    w.run(1, BED)
    T.equal(w.count(), 0)
end)

T.test("one the game took away (a save is loaded) is made again, not for ever", function()
    local w = world({ native = true })
    w.run(0.5, BED)
    w.live = {}
    w.run(2, BED)
    T.equal(w.made, 2) T.equal(w.count(), 1)
    for _ = 1, 600 do w.live = {} w.tick(BED) end
    T.equal(w.prompt.native, false) T.truthy(w.made < 8)
end)

T.test("closing takes it back", function()
    local w = world({ native = true })
    w.run(0.5, BED)
    T.equal(w.prompt:close(), true) T.equal(w.count(), 0)
    w.run(1, BED)
    T.equal(w.count(), 0)
end)

T.test("random days never leave two prompts, nor one without a reason", function()
    local seed = 7
    local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648 return math.floor(seed / 65536) % n end
    local w = world({ native = true })
    local o = {}
    for i = 1, 3000 do
        if rnd(20) == 0 then
            local k = rnd(4)
            o = k == 0 and {} or k == 1 and { line = "E   Get up" } or { line = "E   Thing " .. rnd(3), x = rnd(4), y = 0, z = 0 }
        end
        if rnd(300) == 0 then w.live = {} end
        w.tick(o, rnd(30) == 0)
    end
    T.equal(w.max, 1)
    w.tick({}) w.tick({})
    T.equal(w.count(), 0)
end)

T.test("the device in his hands: a pad emulated from the keys is not believed", function()
    local keys, pad, connected = {}, {}, true
    local p = Port.new({ input = { is_down = function(k) return keys[k] == true end, pad_connected = function() return connected end,
        pad_is_down = function(b) return pad[b] == true end, pad_axis = function() return 0 end, pad_type = function() return "xbox" end } })
    local function pass(s) for _ = 1, math.floor(s / DT) do p.watch(DT) end end
    pass(0.3)
    T.equal(p.device(), "keyboard")
    keys[87], pad.A = true, true                    -- W, and a pad emulated from the keys
    pass(1)
    T.equal(p.device(), "keyboard")
    keys[87], pad.A = nil, nil
    pass(1)
    pad.A = true
    pass(0.3)
    local d, family = p.device()
    T.equal(d, "pad") T.equal(family, "xbox")
    pad.A, keys[69] = nil, true
    pass(0.3)
    T.equal(p.device(), "keyboard")
end)
