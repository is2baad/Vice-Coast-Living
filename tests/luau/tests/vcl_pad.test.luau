-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
local T = vise.test or require("vise_test")
local Pad = require("vcl_pad")
local Ports = require("vcl_ports")
local function input(keys, buttons)
    return { is_down = function(vk) return keys[vk] == true end, just_pressed = function(vk) return keys["new " .. vk] == true end,
        pad_just_pressed = function(b) return buttons[b] == true end, pad_is_down = function(b) return buttons[b] == true end }
end
T.test("a button of a pad is ours; the same one made by a key or by the mouse is not", function()
    T.equal(Pad.read(input({}, { Y = true }), "pad_just_pressed", "Y"), true)
    for _, k in ipairs({ 70, "new 70", 69, 82, 16, "LMB", "XBUTTON1" }) do
        T.equal(Pad.read(input({ [k] = true }, { Y = true, B = true }), "pad_just_pressed", "Y"), false, tostring(k))
        T.equal(Pad.read(input({ [k] = true }, { Y = true, B = true }), "pad_just_pressed", "B"), false, tostring(k))
    end
end)
T.test("no pad, no input and no button are answered plainly", function()
    T.equal(Pad.read(input({}, {}), "pad_just_pressed", "Y"), false)
    T.equal(Pad.read(input({}, {}), "pad_is_down", "Y"), false)
    T.equal(Pad.read(nil, "pad_just_pressed", "Y"), false)
    T.equal(Pad.read({}, "pad_just_pressed", "Y"), false)
    T.equal(Pad.read(input({}, { Y = true }), "pad_just_pressed", nil), false)
end)
T.test("a button held by a key stays the key's until it is up, even when the pad lets go later than the key", function()
    local keys, buttons = { [16] = true }, { A = true }
    local i = input(keys, buttons)
    T.equal(Pad.read(i, "pad_is_down", "A"), false)
    keys[16] = nil                          -- the key is up, the launcher's pad not yet
    T.equal(Pad.read(i, "pad_is_down", "A"), false)
    buttons.A = nil
    T.equal(Pad.read(i, "pad_is_down", "A"), false)
    buttons.A = true                        -- a real press
    T.equal(Pad.read(i, "pad_is_down", "A"), true)
    keys[87] = true                         -- and it stays one, whatever is touched next
    T.equal(Pad.read(i, "pad_is_down", "A"), true)
    buttons.A = nil
    T.equal(Pad.read(i, "pad_is_down", "A"), false)
end)

T.test("a button nobody looked at when it came up is the pad's again after a moment", function()
    local keys, buttons = { [16] = true }, { B = true }
    local i = input(keys, buttons)
    T.equal(Pad.read(i, "pad_is_down", "B"), false)
    keys[16] = nil                          -- the page is closed; later, another one, and the button of a real pad
    local n = 0
    while not Pad.read(i, "pad_is_down", "B") do
        n = n + 1
        T.truthy(n <= Pad.LATE)
    end
    buttons.B = nil
    Pad.read(i, "pad_is_down", "B")
end)

-- The places that read the pad, with the keys and the pad of the test program. key + button: what the launcher does with that key.
local function both(key, button, ask)
    T.hold(key)
    T.pad_hold(button)
    T.wait(1)
    local with_key = ask()
    T.release(key)
    T.pad_release(button)
    T.wait(40)
    ask()                                   -- (the game asks at every tick)
    T.pad_hold(button)
    T.wait(1)
    local alone = ask()
    T.pad_release(button)
    T.wait(40)
    ask()
    return with_key, alone
end
local function check(name, port, ask, key, button)
    T.test(name, function()
        local ok, p = pcall(port)
        T.truthy(ok, tostring(p))
        local with_key, alone = both(key, button, function() return ask(p) end)
        T.equal(with_key, false, key .. " on the keyboard")
        T.equal(alone, true, button .. " on a pad")
    end)
end
local function living() return require("vcl_living").game() end
local function hands() return require("vcl_handwork_port").new(nil, {}) end
check("F is not the E of the doors", Ports.travel, function(p) return p.pressed() end, "F", "Y")
check("F is not the E of sofas and lamps", living, function(p) return p.pressed() end, "F", "Y")
check("F does not get the player up", living, function(p) return p.exit() end, "F", "Y")
check("R does not get the player up", living, function(p) return p.exit() end, "R", "B")
check("Shift does not get the player up", living, function(p) return p.moving() end, "SHIFT", "A")
check("F is not the E of a work", hands, function(p) return p.pressed() end, "F", "Y")
check("R does not stop a work", hands, function(p) return p.cancel() end, "R", "B")
check("F is not the E of a television", function() return require("vcl_tv_port").new({}, {}) end, function(p) return p.pressed() end, "F", "Y")
check("F is not the E of a tenant", function() return require("vcl_people_port").new({}) end, function(p) return p.pressed() end, "F", "Y")
check("Shift chooses nothing in the app", Ports.big_phone, function(p) return p.down("select") or p.tapped("select") end, "SHIFT", "A")
check("R does not go back in the app", Ports.big_phone, function(p) return p.down("back") or p.tapped("back") end, "R", "B")
check("E does not change the page of the app", Ports.big_phone, function(p) return p.down("right") or p.tapped("right") end, "E", "DPAD_RIGHT")
T.test("the keys themselves still work the app, with the pad the launcher makes of them", function()
    local p = Ports.big_phone()
    for _, k in ipairs({ { "ENTER", "A", "select" }, { "BACKSPACE", "B", "back" }, { "UP", "DPAD_UP", "up" }, { "RIGHT", "DPAD_RIGHT", "right" } }) do
        T.hold(k[1])
        T.pad_hold(k[2])
        T.wait(1)
        T.equal(p.down(k[3]), true, k[1])
        T.release(k[1])
        T.pad_release(k[2])
        T.wait(40)
        T.equal(p.down(k[3]), false, k[1])
    end
end)
