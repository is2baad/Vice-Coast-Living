-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The fridge, with a made-up game: a character, poses and props the game takes or not, a door that turns or not, and calls that
-- fail when asked to. What must always hold: he is given back, with nothing in his hand, no pose, and the door shut.
local T = require("vise_test")
local Fridge = require("vcl_fridge")
local Port = require("vcl_fridge_port")

local HOT, F03, F04 = "prop_am_fridge_nb15b_hot1b_01a", "prop_am_fridge_03a", "prop_am_fridge_04a"

-- opts: model ; takes(name) -> the game plays this way ; no_prop ; joint (the bone of a hinge) ; no_door_clip ; slow (a pose ends late)
local ticks = 0
local function world(opts)
    opts = opts or {}
    local w = { x = 0, y = -1.9, z = 11, h = 0, who = "jason", hp = 100, well = true, t = 0, home = "a", broken = {}, lines = {}, started = {},
        props = {}, doors = {}, sounds = {}, lights = 0, ratio = 0, pick = nil }
    w.pieces = { { id = "a", uid = 1, model = opts.model or HOT, x = 0, y = 0, z = 10, h = 0, e = "fridge1" } }
    local P = {}
    w.port = P
    local function call(name) if w.broken[name] or w.broken.all then error("the game refused " .. name) end end
    function P.where() call("where") if w.nobody then return nil end return w.x, w.y, w.z, w.h, w.who end
    function P.turn(h) call("turn") w.h = h end
    function P.stand(x, y, z, h) call("stand") w.x, w.y, w.h = x, y, h end
    function P.well() call("well") return w.well end
    function P.health() call("health") return w.hp end
    function P.heal(part) call("heal") local was = w.hp w.hp = math.min(200, w.hp + 200 * part) w.healed = (w.healed or 0) + 1 return was, w.hp end
    function P.pressed() call("pressed") return w.e == true end
    function P.next() return w.g == true end
    function P.cancel() return w.back == true end
    function P.moving() return w.walk == true end
    function P.fits(way) call("fits") return not way.jason and not way.lucia or way.jason == true and w.who == "jason" or way.lucia == true and w.who == "lucia" end
    function P.ready(way) call("ready") return not opts.never_loads end
    function P.start(way, clip)
        table.insert(w.started, way.name .. "/" .. tostring(clip))
        if not opts.takes or opts.takes(way.name) then w.pose = clip or way.name end
        call("start")
        return true
    end
    function P.playing() call("playing") return w.pose ~= nil end
    function P.stop(hard) call("stop") if hard or not opts.slow then w.pose = nil end return true end
    function P.tool(m) call("tool") table.insert(w.props, m) if opts.no_prop then return false end w.comes = w.t + 0.2 w.model = m return true end
    function P.grip() call("grip") if w.comes and w.t >= w.comes then w.hand = w.model return true end return nil end
    function P.drop() call("drop") w.hand, w.comes = nil, nil return true end
    function P.sweep() end
    function P.ray() if w.wall then return 0, 0, 0 end return nil end
    function P.light() call("light") w.lights += 1 end
    function P.sound(name) call("sound") table.insert(w.sounds, name) end
    function P.door_play(e, dict, clip) call("door_play") table.insert(w.doors, clip) if not opts.no_door_clip then w.door = clip end return true end
    function P.door_playing() call("door_playing") return w.door ~= nil end
    function P.door_joint() call("door_joint") return opts.joint end
    function P.door_turn(e, j, r) call("door_turn") w.ratio, w.widest = r, math.max(w.widest or 0, r) return true end
    function P.door_ratio() return w.ratio end
    function P.door_shut() call("door_shut") w.door, w.ratio = nil, 0 return true end
    w.fridge = Fridge.new({ port = P, log = function(s) table.insert(w.lines, s) end, home = function() return w.home end,
        pieces = function() local out = {} for _, p in ipairs(w.pieces) do table.insert(out, table.clone(p)) end return out end,
        busy = function() return w.busy == true end, taken = function() return w.taken == true end, rival = function() return w.rival end,
        broken = function() return w.out_of_order == true end, hint = function(a, b, x, y, z) w.hint, w.more, w.at = a, b, { x, y, z } end })
    function w.run(seconds, each)
        for i = 1, math.max(1, math.floor(seconds / 0.05 + 0.5)) do
            ticks += 1
            if ticks % 40 == 0 then T.wait(1) end
            w.t += 0.05
            w.fridge:step(0.05)
            if each then each() end
            w.e, w.g, w.back = false, false, false
        end
    end
    function w.press() w.run(0.3) w.e = true w.run(0.05) end
    function w.until_(test, limit)
        for _ = 1, (limit or 40) * 20 do if test() then return true end w.run(0.05) end
        return test()
    end
    function w.stage() return w.fridge.job and w.fridge.job.stage end
    function w.has(text) for _, s in ipairs(w.lines) do if s:find(text, 1, true) then return true end end return false end
    function w.free(why)
        T.equal(w.fridge:active(), false, why)
        T.equal(w.pose, nil, why) T.equal(w.hand, nil, why) T.equal(w.door, nil, why) T.equal(w.ratio, 0, why)
    end
    return w
end

T.test("the fridges of the catalogue are known, and what is not a fridge is not", function()
    for _, m in ipairs({ HOT, F03, F04, "prop_am_fridge_01a", "prop_am_fridge_half_01b", "prop_am_bar_fridge_03a", "mint_fridge_com_02a" }) do
        local s = Fridge.shape(m)
        T.truthy(s and s.front > 0.3 and s.half > 0.2 and Fridge.SETS[s.set], m)
    end
    T.truthy(Fridge.shape(HOT).exact) T.equal(Fridge.shape(F03).exact, false)
    for _, m in ipairs({ "mint_bk04_fridge_coldroom_01", "mint_fridge_base_high_01a", "prop_am_tv_01a", "prop_am_bed_01a" }) do T.equal(Fridge.shape(m), nil, m) end
    T.equal(Fridge.shape(nil), nil)
end)

T.test("E: he walks to it, opens, takes a drink, shuts the door, drinks it, gets a little health and is free", function()
    local w = world()
    w.run(0.3)
    T.equal(w.hint, "E   Open the fridge") T.equal(w.more, "G   Take: a cold soda")
    T.truthy(w.at[3] > 10.5 and w.fridge:has_key())
    w.press()
    T.equal(w.hint, "Backspace - Stop")
    local lit_after, hand_shut
    w.until_(function()
        if w.stage() == "use" then lit_after = lit_after or w.lights hand_shut = w.hand end
        return w.stage() == nil
    end)
    T.near(w.x, 0, 0.01) T.near(w.y, -0.97 - Fridge.BEFORE, 0.01)
    T.equal(table.concat(w.started, " "), "hot1b/enter_rf hot1b/base_drink hot1b/exit can_jason/chug_c")
    T.equal(table.concat(w.doors, " "), "enter_rf_fridge base_drink_fridge exit_fridge")
    T.equal(hand_shut, "prop_am_drinkable_ecola_can_01a_open")
    T.equal(table.concat(w.sounds, " "), "open close")
    T.truthy(w.lights > 50) T.equal(w.lights, lit_after)            -- the light goes out with the door
    T.equal(w.hp, 110) T.equal(w.healed, 1)
    w.run(1)
    w.free()
    for _, s in ipairs({ "WAY|hot1b|enter_rf", "WAY|can_jason|chug_c", "PROP|prop_am_drinkable_ecola_can_01a_open|in his hand", "|clip|playing", "HEALTH|100 to 110", "|soda|done" }) do T.truthy(w.has(s), s) end
    T.equal(w.hint, "E   Open the fridge")
end)

T.test("G changes what he takes, and each thing has its own way of being eaten", function()
    local seen = {}
    for n = 0, #Fridge.ITEMS - 1 do
        local w = world()
        w.run(0.3)
        for _ = 1, n do w.g = true w.run(0.05) w.run(0.1) end
        T.equal(w.more, "G   Take: " .. Fridge.ITEMS[n + 1].title)
        w.press()
        w.until_(function() return w.stage() == nil end)
        table.insert(seen, w.started[4])
        T.truthy(w.has("|" .. Fridge.ITEMS[n + 1].key .. "|done"))
        w.run(1) w.free()
    end
    T.equal(table.concat(seen, " "), "can_jason/chug_c sandwich/bite_a apple/bite_a")
end)

T.test("Lucia has her own clips, and somebody else the common ones", function()
    for who, first in pairs({ lucia = "can_lucia/chug_c", other = "can/chug_c" }) do
        local w = world()
        w.who = who
        w.press()
        w.until_(function() return w.stage() == nil end)
        T.equal(w.started[4], first)
    end
end)

T.test("clips the game refuses: the next ones, and with none he still has his drink", function()
    local w = world({ takes = function(n) return n == "reach" or n == "stand_drink" end })
    w.press()
    w.until_(function() return w.stage() == nil end)
    T.truthy(w.has("REFUSED|hot1b|not played") and w.has("REFUSED|tall") and w.has("WAY|reach") and w.has("WAY|stand_drink"))
    T.truthy(w.has("|done"))
    w.run(1) w.free()
    w = world({ takes = function() return false end })
    w.press()
    w.until_(function() return w.stage() == nil end)
    T.truthy(w.has("STILL|") and w.has("|done"), table.concat(w.lines, " / "))
    w.run(1) w.free()
    -- What was refused is not asked again each time.
    local n = #w.started
    w.press()
    w.until_(function() return w.stage() == nil end)
    T.equal(#w.started, n)
    w = world({ never_loads = true })
    w.press()
    T.truthy(w.until_(function() return w.stage() == nil end))
    T.truthy(w.has("REFUSED|hot1b|not loaded"))
    w.run(1) w.free()
end)

T.test("no prop: only a pose of the game that brings its own thing", function()
    local w = world({ no_prop = true })
    w.press()
    w.until_(function() return w.stage() == nil end)
    T.equal(#w.props, 3)
    T.equal(w.started[#w.started], "stand_drink/nil")
    w.run(1) w.free()
    -- And without that pose either: nothing taken, no health for nothing.
    w = world({ no_prop = true, takes = function(n) return n ~= "stand_drink" end })
    w.press()
    w.until_(function() return w.stage() == nil end)
    T.truthy(w.has("|nothing")) T.equal(w.healed, nil)
    w.run(1) w.free()
end)

T.test("the door: its hinge where no clip was made for the model, and shut when neither turns it", function()
    for _, m in ipairs({ F03, F04 }) do
        local w = world({ model = m, joint = 10 })
        w.press()
        w.until_(function() return w.stage() == nil end)
        T.equal(#w.doors, 0) T.near(w.widest, Fridge.OPEN, 1e-9)
        T.truthy(w.has("|joint 10|asked=0.8|read=0.8"))
        w.run(1) w.free(m)
    end
    local w = world({ model = F04 })
    w.press()
    w.until_(function() return w.stage() == nil end)
    T.truthy(w.has("|joint|none") and w.has("|done") and w.lights > 20)
    T.equal(w.widest, nil)
    -- The clip refused by the fridge: the hinge is tried.
    w = world({ no_door_clip = true, joint = 9 })
    w.press()
    w.until_(function() return w.stage() == nil end)
    T.truthy(w.has("|clip|refused") and w.widest and w.has("|done"))
    w.run(1) w.free()
end)

T.test("whatever stops him, at any moment, gives him back", function()
    local stops = {
        cancelled = function(w) w.back = true end, hurt = function(w) w.hp -= 5 end, unwell = function(w) w.well = false end,
        away = function(w) w.x += 3 end, busy = function(w) w.busy = true end, other = function(w) w.who = "lucia" end,
        no_player = function(w) w.nobody = true end, gone = function(w) w.pieces = {} end,
    }
    for why, stop in pairs(stops) do
        for _, at in ipairs({ 1.2, 3, 5.5, 8, 12, 15 }) do
            for _, slow in ipairs({ false, true }) do
                local w = world({ slow = slow, model = at > 6 and HOT or F04, joint = 10 })
                w.press()
                w.run(at)
                T.truthy(w.fridge.job, why .. at)
                stop(w)
                w.run(0.5)
                T.equal(w.fridge.job, nil, why .. at)
                w.run(1.5)
                w.free(why .. at)
                T.equal(w.healed, nil)
                T.truthy(w.has("|" .. why .. "|"), why .. at)
            end
        end
        T.wait(1)
    end
    -- The key he still held from walking there is forgiven for a second, not more.
    local w = world()
    w.walk = true
    w.press()
    w.run(0.8)
    T.truthy(w.fridge.job)
    w.run(0.5)
    T.equal(w.fridge.job, nil)
    w.free()
end)

T.test("a call that fails, any of them, at any moment: he ends free, and nothing raises", function()
    for _, name in ipairs({ "where", "turn", "stand", "well", "health", "heal", "pressed", "fits", "ready", "start", "playing", "stop", "tool", "grip", "drop",
        "light", "sound", "door_play", "door_playing", "door_joint", "door_turn", "door_shut", "all" }) do
        for _, at in ipairs({ 0, 1, 4, 7, 10, 14 }) do
            local w = world({ model = at % 2 == 0 and HOT or F04, joint = 10 })
            w.press()
            w.run(at)
            w.broken[name] = true
            w.run(6)
            w.broken = {}
            T.truthy(w.until_(function() return not w.fridge:active() end, 40), name .. at)
            w.free(name .. at)
        end
        T.wait(1)
    end
end)

T.test("what the game does not take back at once is asked again; unload and another save cut everything", function()
    local w = world()
    w.press() w.run(9)
    T.truthy(w.hand and w.pose)
    w.broken = { drop = true, stop = true, door_shut = true }
    w.back = true
    w.run(3)
    T.truthy(w.fridge:active() and w.fridge:has_key())
    w.broken = {}
    w.run(1.5)
    w.free()
    for _, how in ipairs({ "unload", "forget" }) do
        for _, at in ipairs({ 1, 4, 9, 14 }) do
            w = world({ slow = true })
            w.press() w.run(at)
            T.truthy(w.fridge.job)
            w.fridge[how](w.fridge)
            w.free(how .. at)
            T.equal(w.hint, nil)
        end
    end
end)

T.test("no offer from behind, too far, turned away, through a wall, on another floor, or when E is for something else", function()
    local function offered(set) local w = world() set(w) w.run(0.5) return w.hint ~= nil, w end
    T.truthy(offered(function() end))
    for name, set in pairs({ behind = function(w) w.y, w.h = 1, math.pi end, far = function(w) w.y = -2.8 end, turned = function(w) w.h = math.pi end,
        wall = function(w) w.wall = true end, floor = function(w) w.z = 14 end, busy = function(w) w.busy = true end, taken = function(w) w.taken = true end,
        rival = function(w) w.rival = 0.1 end, out = function(w) w.home = nil end, nobody = function(w) w.nobody = true end }) do
        local yes, w = offered(set)
        T.equal(yes, false, name) T.equal(w.fridge:has_key(), false, name)
        w.e = true w.run(0.05)
        T.equal(w.fridge.job, nil, name)
    end
    -- A thing further than the fridge does not take the key.
    T.truthy(offered(function(w) w.rival = 5 end))
    -- The same for a fridge that is turned.
    local w = world()
    w.pieces[1].h, w.x, w.y, w.h = math.pi / 2, 1.6, 0, math.pi / 2
    w.run(0.5)
    T.equal(w.hint, "E   Open the fridge")
end)

T.test("out of order: it says so, does nothing, and leaves the E to the repair", function()
    local w = world()
    w.out_of_order = true
    w.run(0.5)
    T.equal(w.hint, "The fridge does not work") T.equal(w.more, nil) T.equal(w.fridge:has_key(), false)
    w.press()
    T.equal(w.fridge.job, nil)
    w.out_of_order = false
    w.press()
    T.truthy(w.fridge.job)
end)

T.test("something in the way: he does not walk, and turns to it", function()
    local w = world()
    w.x, w.y, w.h = 0.5, -1.7, 0.3
    w.run(0.3)
    T.truthy(w.fridge.near)
    w.wall = true
    w.fridge:_begin(w.fridge.near, w.x, w.y, w.z, w.h, w.who)
    T.near(w.h, 0.3, 1e-9, "not at once")
    w.run(0.4)
    T.near(w.x, 0.5, 1e-9) T.near(w.y, -1.7, 1e-9)
    T.near(w.h, math.atan2(0.5, 0.73), 1e-6)
end)

T.test("the lines are read by the prompt", function()
    local Prompt = require("vcl_prompt")
    T.equal(Prompt.parse(Fridge.TEXT.open).key, "E")
    T.equal(Prompt.parse(Fridge.TEXT.pick .. "an apple").key, "G")
    T.equal(Prompt.parse(Fridge.TEXT.broken).kind, "note")
    T.equal(Prompt.parse(Fridge.TEXT.stop).kind, "work")
end)

T.test("the fridges of a home, from VCL's own modules", function()
    local version, ents = 1, { [1] = { state = "live", handle = "h1" }, [2] = { state = "loading" }, [3] = { state = "live", handle = "h3" }, [4] = { state = "live", handle = "h4", preview = true } }
    local app = { where = function() return "a" end, runtime = { active = { a = { ents = ents } } }, interiors = { version = function() return version end,
        list = function() return { { uid = 1, model = HOT, x = 1, y = 2, z = 3, h = 0 }, { uid = 2, model = F03, x = 1, y = 2, z = 3, h = 0 },
            { uid = 3, model = "prop_am_tv_01a", x = 1, y = 2, z = 3, h = 0 }, { uid = 4, model = F04, x = 1, y = 2, z = 3, h = 0 } } end } }
    local out = Fridge.source(app).pieces()
    T.equal(#out, 1) T.equal(out[1].e, "h1") T.equal(out[1].model, HOT)
end)

-- The forms of the game calls --------------------------------------------------------------------------------------------
local H = T.handle
local function view()
    local v = { list = {} }
    v.exists = function() return not v.gone end
    v.same = function() return v.list end
    v.request = function() return true end
    v.solid, v.delete = function() end, function() end
    v.light = function() end
    v.valid = function() return true end
    return v
end
local function base()
    T.reset()
    T.fake("PLAYER::PLAYER_PED_ID", "h", 1)
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", true)
    T.fake("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "i32", 9)
end

T.test("the port: the door by a clip and by its hinge, shut again, and nothing asked of a fridge that is gone", function()
    base()
    local v = view()
    local P = Port.new(v)
    local d = { kind = "clip", e = H(5), dict = "a@b", clip = "exit_fridge" }
    T.fake("ENTITY::IS_ENTITY_PLAYING_ANIM", "b", true)
    T.equal(P.door_play(d.e, d.dict, d.clip), true)
    T.assert_called("TASK::PLAY_ENTITY_SCRIPTED_ANIM", 1)
    T.equal(P.door_playing(d.e, d.dict, d.clip), true)
    T.equal(P.door_shut(d), true)
    T.assert_called("ENTITY::STOP_ENTITY_ANIM", 1)
    T.equal(P.door_joint(H(5)), nil)                   -- the game says there is no hinge
    T.fake("OBJECT::_HAS_ENTITY_OBJECT_JOINT", "b", true)
    T.equal(P.door_joint(H(5)), nil)                   -- off as delivered
    Port.JOINT = true
    T.equal(P.door_joint(H(5)), 9)
    P.door_turn(H(5), 9, 0.2) P.door_turn(H(5), 9, 0.4)
    T.assert_called("OBJECT::_UNLATCH_OBJECT_JOINT", 1)
    T.assert_called("OBJECT::_SNAP_OBJECT_JOINT_TO_RATIO", 2)
    T.equal(P.door_shut({ kind = "joint", e = H(5), joint = 9 }), true)
    T.assert_called("OBJECT::_LATCH_OBJECT_JOINT", 1)
    T.assert_called("OBJECT::_SNAP_OBJECT_JOINT_TO_RATIO", 3)
    v.gone = true
    T.equal(P.door_play(d.e, d.dict, d.clip), false) T.equal(P.door_joint(H(5)), nil) T.equal(P.door_turn(H(5), 9, 0.4), false) T.equal(P.door_shut(d), true)
    T.assert_called("TASK::PLAY_ENTITY_SCRIPTED_ANIM", 1)
    T.assert_called("OBJECT::_SNAP_OBJECT_JOINT_TO_RATIO", 3)
    v.gone = false
    Port.JOINT = false
    T.equal(P.door_joint(H(5)), nil)
    T.reset()
end)

T.test("the port: a little health, never over his whole, never to somebody down", function()
    base()
    local P = Port.new(view())
    T.fake("ENTITY::GET_ENTITY_MAX_HEALTH", "i32", 200)
    T.fake("ENTITY::GET_ENTITY_HEALTH", "i32", 100)
    local was, now = P.heal(0.05)
    T.equal(was, 100) T.equal(now, 110)
    T.assert_called("ENTITY::SET_ENTITY_HEALTH", 1)
    T.fake("ENTITY::GET_ENTITY_HEALTH", "i32", 195)
    was, now = P.heal(0.05)
    T.equal(now, 200)
    T.fake("ENTITY::GET_ENTITY_HEALTH", "i32", 200)
    P.heal(0.05)
    T.assert_called("ENTITY::SET_ENTITY_HEALTH", 2)
    T.fake("PED::IS_PED_DEAD_OR_DYING", "b", true)
    T.fake("ENTITY::GET_ENTITY_HEALTH", "i32", 50)
    T.equal(P.heal(0.05), nil)
    T.assert_called("ENTITY::SET_ENTITY_HEALTH", 2)
    T.reset()
end)

T.test("the port: whose clips, and its lines carry the name of the fridge", function()
    base()
    local lines = {}
    local v = view()
    local P = Port.new(v, { log = function(s) table.insert(lines, s) end })
    local lucia = Port.LUCIA
    Port.LUCIA = "0000000000abcde0"        -- the host takes a plain number: a small made-up hash
    T.fake("ENTITY::GET_ENTITY_MODEL", "u64", 0xABCDE0)
    T.equal(P.fits({ lucia = true }), true) T.equal(P.fits({ jason = true }), false) T.equal(P.fits({}), true)
    T.fake("ENTITY::GET_ENTITY_MODEL", "u64", 0xABCDE1)
    T.equal(P.fits({ lucia = true }), false)
    Port.LUCIA = lucia
    -- No hand found: the line comes from the port of the handwork, under our name.
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", 1, 2, 3)
    T.fake("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "i32", -1)
    T.equal(P.tool("prop_am_eat_apple_01a"), true)
    v.list = { H(91) }
    T.equal(P.grip({}, 0.05), false)
    T.equal(lines[1], "VCL|FRIDGE|NO_HAND")
    T.reset()
end)

T.test("he turns to the fridge on the way to it, not at once", function()
    local w = world()
    w.x, w.y = 0.5, -1.7
    w.run(0.3)
    local near = assert(w.fridge.near)
    w.h = 1.2
    w.fridge:_begin(near, w.x, w.y, w.z, w.h, w.who)
    local last, most = w.h, 0
    for _ = 1, 20 do w.run(0.05) most = math.max(most, math.abs((w.h - last + math.pi) % (2 * math.pi) - math.pi)) last = w.h end
    T.near(math.sin(w.h), 0, 1e-6)
    T.truthy(most > 0 and most < 0.7, "the biggest turn of a tick: " .. most)
end)
