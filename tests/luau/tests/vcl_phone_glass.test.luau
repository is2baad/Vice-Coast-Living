-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The glass of the phone in hand: found, lent to the app, drawn on, given back, whatever fails on the way.
-- The game is a small fake below, reached by name (or by hash when a name is not known).
local T = require("vise_test")
local Glass = require("vcl_phone_glass")

local PHONE_KIND, CUP_KIND = "0x00000000AAAA0001", "0x00000000BBBB0002"
local GAME_PICTURE = 40

local function game()
    local g = { calls = {}, broken = {}, unknown = {}, unknown_names = {}, targets = {}, next_id = 100, aimed = 0,
        ped = "ped", right = "phone", left = "", kind = PHONE_KIND, logs = {}, overlay = {},
        there = { ped = true, phone = true, phone2 = true, cup = true },
        models = { phone = PHONE_KIND, phone2 = PHONE_KIND, cup = CUP_KIND },
        glass = { phone = GAME_PICTURE, phone2 = GAME_PICTURE } }
    local does = {
        character = function() return g.ped end,
        exists = function(h) return g.there[h] == true end,
        model = function(h) return g.models[h] or "0x0000000000000000" end,
        phone_kind = function() return g.kind end,
        right_hand = function() return g.right end,
        left_hand = function() return g.left end,
        held = function() return g.right end,
        shown = function(h, slot) T.equal(slot, 0) return g.glass[h] or -1 end,
        allocate = function(w, h, format)
            if g.full then return -1 end
            g.next_id = g.next_id + 1
            g.targets[g.next_id] = { w, h, format }
            return g.next_id
        end,
        free = function(id) T.truthy(g.targets[id], "freed a target it does not have") g.targets[id] = nil end,
        show = function(h, slot, id) T.equal(slot, 0) T.truthy(g.there[h]) g.glass[h] = id return 1 end,
        unshow = function(h) T.truthy(g.there[h]) g.glass[h] = nil end,
        aim = function(id) g.aimed = id end,
        mute = function() end,
    }
    local by = {}
    for key, n in pairs(Glass.NATIVES) do by[n[1]] = key by[n[2]] = key end
    g.native = {
        handle_valid = function(h) return type(h) == "string" and h ~= "" end,
        call = function(name, sig, ...)
            local key = by[name]
            table.insert(g.calls, { key = key, name = name, ... })
            if g.unknown[key] or (g.unknown_names[key] and string.sub(name, 1, 2) ~= "0x") then
                error("vise.native.call resolve failed for '" .. name .. "': not_found")
            end
            if g.broken[key] then error("vise.native.call failed: fault") end
            T.equal(sig, Glass.NATIVES[key][3])
            return does[key](...)
        end,
    }
    g.draw = { state = { screen_w = 2560, screen_h = 1440, backend = "game", frames = 0 }, clips = 0 }
    g.draw.backend = function() return g.draw.state.backend end
    g.draw.begin_frame = function() g.draw.state.frames = g.draw.state.frames + 1 end
    g.draw.set_screen = function(w, h) g.draw.state.screen_w, g.draw.state.screen_h = w, h end
    g.draw.clip = function(r) g.draw.limit = r end
    g.draw.set_alpha = function(a) g.draw.alpha = a end
    function g.count(key)
        local n = 0
        for _, c in ipairs(g.calls) do if c.key == key then n = n + 1 end end
        return n
    end
    function g.held_targets()
        local n = 0
        for _ in pairs(g.targets) do n = n + 1 end
        return n
    end
    function g.port(more)
        local o = { native = g.native, draw = g.draw, joaat = function(s) return #s end,
            down = function(b) return b == "up" end, tapped = function(b) return b == "back" end,
            overlay = function(on) table.insert(g.overlay, on) end,
            log = function(t) table.insert(g.logs, t) end }
        for k, v in pairs(more or {}) do
            if v == "none" then o[k] = nil else o[k] = v end
        end
        return Glass.new(o)
    end
    return g
end

T.test("a normal round: found, attached, drawn on, given back", function()
    local g = game()
    local p = g.port()
    T.equal(p.find(), "phone")
    local s = p.attach("phone", 690, 1206)
    T.equal(type(s), "table")
    T.equal(g.targets[101], { 690, 1206, 28 })
    T.equal(g.glass.phone, 101)
    T.equal(p.valid(s), true)
    local seen
    p.paint(s, function(w, h) seen = { w = w, h = h, aimed = g.aimed, sw = g.draw.state.screen_w, sh = g.draw.state.screen_h } end)
    T.near(seen.w, 1080 * 690 / 1206) T.equal(seen.h, 1080)
    T.equal(seen.aimed, 101) T.equal(seen.sw, 690) T.equal(seen.sh, 1206)
    T.equal(g.aimed, 0) T.equal(g.draw.state.screen_w, 2560) T.equal(g.draw.state.screen_h, 1440)
    p.detach(s)
    T.equal(g.glass.phone, GAME_PICTURE)
    T.equal(g.held_targets(), 0)
    T.equal(p.valid(s), false)
end)

T.test("no phone: empty hands, another object, no phone model, no character", function()
    local g = game()
    local p = g.port()
    g.right = "" T.equal(p.find(), nil)
    g.right = "cup" T.equal(p.find(), nil)
    g.right, g.kind = "phone", "0x0000000000000000" T.equal(p.find(), nil)
    g.kind = PHONE_KIND g.there.phone = false T.equal(p.find(), nil)
    g.there.phone, g.ped = true, "" T.equal(p.find(), nil)
    g.ped = "ped" T.equal(p.find(), "phone")
    T.equal(p.attach(nil, 690, 1206), nil)
    T.equal(g.count("allocate"), 0)
end)

T.test("a phone in the left hand is found past what the right hand holds", function()
    local g = game()
    g.right, g.left = "cup", "phone"
    T.equal(g.port().find(), "phone")
end)

T.test("the phone changed or was put away: the session is no longer valid", function()
    local g = game()
    local p = g.port()
    local s = p.attach("phone", 690, 1206)
    g.right = "phone2" T.equal(p.valid(s), false)
    g.right = "" T.equal(p.valid(s), false)
    g.right = "phone" T.equal(p.valid(s), true)
    T.equal(p.valid(nil), false)
end)

T.test("no target to be had: nil, and the glass was not touched", function()
    local g = game()
    local p = g.port()
    g.full = true T.equal(p.attach("phone", 690, 1206), nil)
    g.full = false g.broken.allocate = true T.equal(p.attach("phone", 690, 1206), nil)
    T.equal(g.count("show"), 0) T.equal(g.count("free"), 0)
    T.equal(g.glass.phone, GAME_PICTURE)
end)

T.test("the glass cannot be read, so could not be given back: nil before anything is made", function()
    local g = game()
    g.broken.shown = true
    T.equal(g.port().attach("phone", 690, 1206), nil)
    T.equal(g.count("allocate"), 0)
end)

T.test("putting the target on the phone fails: cleaned up", function()
    local g = game()
    g.broken.show = true
    T.equal(g.port().attach("phone", 690, 1206), nil)
    T.equal(g.count("allocate"), 1)
    T.equal(g.held_targets(), 0)
    T.truthy(g.glass.phone ~= 101)
end)

T.test("an error while drawing: everything restored, then raised again", function()
    local g = game()
    local p = g.port()
    local s = p.attach("phone", 690, 1206)
    local ok, err = pcall(p.paint, s, function() g.draw.clip({ 1, 2, 3, 4 }) g.draw.set_alpha(0.2) error("bad page", 0) end)
    T.equal(ok, false) T.equal(err, "bad page")
    T.equal(g.aimed, 0) T.equal(g.draw.state.screen_w, 2560) T.equal(g.draw.state.screen_h, 1440)
    T.equal(g.draw.limit, nil) T.equal(g.draw.alpha, 1)
    T.equal(p.valid(s), true)
end)

T.test("nothing is drawn when the drawing cannot be sent to the glass", function()
    local g = game()
    local p = g.port()
    local s = p.attach("phone", 690, 1206)
    local drawn = 0
    g.broken.aim = true
    p.paint(s, function() drawn = drawn + 1 end)
    g.broken.aim = nil g.draw.state.backend = "overlay"
    p.paint(s, function() drawn = drawn + 1 end)
    T.equal(drawn, 0)
    T.equal(p.attach("phone", 690, 1206), nil)
    T.equal(g.draw.state.screen_w, 2560)
    p.detach(s)
    p.paint(s, function() drawn = drawn + 1 end)
    T.equal(drawn, 0)
end)

T.test("a frame of the drawing library is opened only when nobody else did", function()
    local g = game()
    local p = g.port()
    local s = p.attach("phone", 690, 1206)
    local nothing = function() end
    p.paint(s, nothing)
    local first = g.draw.state.frames
    p.paint(s, nothing)
    T.equal(g.draw.state.frames, first + 1)
    g.draw.begin_frame()                -- the side menu's kit, this time
    p.paint(s, nothing)
    T.equal(g.draw.state.frames, first + 2)
end)

T.test("detach twice gives back once", function()
    local g = game()
    local p = g.port()
    local s = p.attach("phone", 690, 1206)
    p.detach(s) p.detach(s) p.detach(nil)
    T.equal(g.count("free"), 1)
    T.equal(g.count("show"), 2)
end)

T.test("the phone object is gone: it is left alone, the target is still released", function()
    local g = game()
    local p = g.port()
    local s = p.attach("phone", 690, 1206)
    g.there.phone = false
    T.equal(p.valid(s), false)
    p.detach(s)
    T.equal(g.count("show"), 1) T.equal(g.count("unshow"), 0)
    T.equal(g.held_targets(), 0)
end)

T.test("a phone that had no picture of its own gets none back", function()
    local g = game()
    g.glass.phone = nil
    local p = g.port()
    local s = p.attach("phone", 690, 1206)
    p.detach(s)
    T.equal(g.glass.phone, nil)
    T.equal(g.count("unshow"), 1)
end)

T.test("a second attach closes the first: the game's picture is never lost", function()
    local g = game()
    local p = g.port()
    local a = p.attach("phone", 690, 1206)
    local b = p.attach("phone", 690, 1206)
    T.equal(p.valid(a), false) T.equal(g.held_targets(), 1)
    p.detach(b)
    T.equal(g.glass.phone, GAME_PICTURE) T.equal(g.held_targets(), 0)
end)

T.test("a name the game does not know is reached by its hash", function()
    local g = game()
    for key in pairs(Glass.NATIVES) do g.unknown_names[key] = true end
    local p = g.port()
    T.equal(p.find(), "phone")
    local before = #g.calls
    T.equal(p.find(), "phone")
    for i = before + 1, #g.calls do T.equal(string.sub(g.calls[i].name, 1, 2), "0x") end
end)

T.test("any native missing: nil or nothing, never an error; a missing one is not asked for again", function()
    for key in pairs(Glass.NATIVES) do
        for _, how in ipairs({ "unknown", "broken" }) do
            local g = game()
            g[how][key] = true
            local p = g.port()
            local thing = p.find()
            local s = p.attach("phone", 690, 1206)
            p.valid(s)
            if s then p.paint(s, function() end) end
            p.block()
            p.detach(s)
            T.truthy(thing == nil or thing == "phone")
            if key ~= "free" then T.equal(g.held_targets(), 0, key) end
        end
    end
    local g = game()
    g.unknown.character = true
    local p = g.port()
    p.find() p.find() p.find()
    T.equal(g.count("character"), 2)    -- by name, by hash, then never again
    T.equal(#g.logs, 1)
end)

T.test("no native interface at all: nil and nothing", function()
    for _, native in ipairs({ "none", {} }) do
        local p = game().port({ native = native })
        T.equal(p.find(), nil)
        T.equal(p.attach("phone", 690, 1206), nil)
        T.equal(p.valid({}), false)
        p.block() p.detach({})
    end
end)

T.test("block: each control off for the frame; a failing joaat is no error", function()
    local g = game()
    g.port().block()
    T.equal(g.count("mute"), #Glass.CONTROLS)
    T.equal(g.calls[1][1], 0) T.equal(g.calls[1][2], #"INPUT_PHONE")
    local bad = game()
    bad.port({ joaat = function() error("no hash") end }).block()
    bad.port({ joaat = "none" }).block()
    T.equal(bad.count("mute"), 0)
end)

T.test("passed through: draw, the buttons, the overlay; no drawing library, no overlay", function()
    local g = game()
    local p = g.port()
    T.equal(p.draw == g.draw, true)
    T.equal(p.down("up"), true) T.equal(p.tapped("up"), false)
    T.equal(p.claim(true), true) T.equal(p.claim(false), true)
    T.equal(g.overlay, { true, false })
    T.equal(g.port({ overlay = function() error("no") end }).claim(true), false)
    local bare = g.port({ overlay = "none", draw = "none", log = "none" })
    T.equal(bare.claim(true), false)
    local s = bare.attach("phone", 690, 1206)
    local w
    bare.paint(s, function(a) w = a end)
    T.near(w, 617.91, 0.01)
    bare.detach(s)
end)

T.test("with VISE's own drawing library and the fake game of the test host", function()
    local draw = require("ui_kit_draw")
    draw.use("record")
    T.fake("PLAYER::PLAYER_PED_ID", "h", 1)
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", true)
    T.fake("MOBILE::_GET_MOBILE_PHONE_MODEL_FOR_PED", "u64", 77)
    T.fake("ENTITY::GET_ENTITY_MODEL", "u64", 77)
    T.fake("ENTITY::_GET_ENTITY_ATTACHED_TO_PED_RIGHT_HAND", "h", 9)
    T.fake("HUD::_GET_ENTITY_RENDER_TARGET_ID", "i32", 40)
    T.fake("GRAPHICS::_ALLOCATE_RENDER_TARGET", "i32", 101)
    T.fake("GRAPHICS::_UPDATE_RENDER_TARGET_ON_ENTITY", "i32", 1)
    T.wait(50)
    local p = Glass.new({ native = vise.native, draw = draw, joaat = vise.joaat })
    local w0 = draw.width()
    local phone = p.find()
    T.equal(phone, T.handle(9))
    local s = p.attach(phone, 690, 1206)
    T.truthy(s)
    p.paint(s, function(w, h)
        T.near(draw.width(), w, 0.001)
        draw.rect(0, 0, w, h, { 1, 2, 3, 1 })
    end)
    T.equal(#draw.state.record, 1)
    T.near(draw.width(), w0)
    p.block()
    p.detach(s)
    T.equal(#T.calls("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b"), #Glass.CONTROLS)
    local aims = T.calls("HUD::SET_TEXT_RENDER_ID", "i32")
    T.equal(#aims, 2) T.equal(aims[1][1], 101) T.equal(aims[2][1], 0)
    local shows = T.calls("GRAPHICS::_UPDATE_RENDER_TARGET_ON_ENTITY", "h,i32,i32")
    T.equal(shows[1], { 9, 0, 101 }) T.equal(shows[2], { 9, 0, 40 })
    T.equal(T.calls("GRAPHICS::_DEALLOCATE_RENDER_TARGET", "i32")[1][1], 101)
end)
