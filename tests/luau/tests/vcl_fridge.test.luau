-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The fridge, with a made-up game: a character, poses and props the game takes or not, a door that turns or not, and calls that
-- fail when asked to. What must always hold: he is given back, with nothing in his hand, no pose, and the door shut.
local T = require("vise_test")
local Fridge = require("vcl_fridge")
local Port = require("vcl_fridge_port")

local HOT, F03, F04 = "prop_am_fridge_nb15b_hot1b_01a", "prop_am_fridge_03a", "prop_am_fridge_04a"

local world = require("vcl_fridge_world")

T.test("the fridges of the catalogue are known, and what is not a fridge is not", function()
    for _, m in ipairs({ HOT, F03, F04, "prop_am_fridge_01a", "prop_am_fridge_half_01b", "prop_am_bar_fridge_03a", "mint_fridge_com_02a" }) do
        local s = Fridge.shape(m)
        T.truthy(s and s.front > 0.3 and s.half > 0.2 and Fridge.SETS[s.set], m)
    end
    T.truthy(Fridge.shape(HOT).exact) T.equal(Fridge.shape(F03).exact, false)
    for _, m in ipairs({ "mint_bk04_fridge_coldroom_01", "mint_fridge_base_high_01a", "prop_am_tv_01a", "prop_am_bed_01a" }) do T.equal(Fridge.shape(m), nil, m) end
    T.equal(Fridge.shape(nil), nil)
end)

T.test("E: he walks to it, his hand goes to the handle, takes a drink, drinks it, gets a little health and is free", function()
    local w = world({ model = F04 })
    w.run(0.3)
    T.equal(w.hint, "E   Open the fridge") T.equal(w.more, "G   Take: a cold soda")
    w.press()
    T.equal(w.hint, "Backspace - Stop")
    local began, handed, lit_after, hand_shut = w.t, nil, nil, nil
    w.until_(function()
        if w.hand then handed = handed or w.t end
        if w.stage() == "use" then lit_after = lit_after or w.lights hand_shut = w.hand end
        return w.stage() == nil
    end)
    -- The handle of 04a is on his right: he stands so that his right hand is before it, and the middle of him before the door.
    T.near(w.x, 0.16, 0.01) T.near(w.y, -0.71 - Fridge.BEFORE, 0.01) T.near(w.h, 0, 1e-6)
    T.equal(table.concat(w.started, " "), "hand/r_hand_sweep hand/r_hand_sweep can_jason/chug_c")
    T.equal(#w.doors, 0) T.equal(table.concat(w.sounds, " "), "open close")
    T.equal(hand_shut, "prop_am_drinkable_ecola_can_01a_open")
    T.truthy(handed and handed - began < 2.5, "in his hand after " .. tostring(handed and handed - began))
    T.truthy(w.lights > 20) T.equal(w.lights, lit_after)
    T.equal(w.hp, 110) T.equal(w.healed, 1)
    w.run(1) w.free()
    for _, s in ipairs({ "BEGIN|prop_am_fridge_04a|soda|walk=", "WAY|hand|r_hand_sweep", "WAY|can_jason|chug_c", "|in his hand", "|soda|done" }) do T.truthy(w.has(s), s) end
    -- Another fridge has its handle on his left, and one with two doors in the middle.
    for m, x in pairs({ prop_am_fridge_01a = -0.34, [F03] = 0 }) do
        w = world({ model = m }) w.press() w.run(2)
        T.near(w.x, x, 0.01, m)
    end
end)

T.test("with the clips made for that model: from where they were made, with their door", function()
    local w = world({ made = true })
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
    T.near(w.x, -0.38, 0.01) T.near(w.y, -0.97 - 0.69, 0.01)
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
        table.insert(seen, w.started[3])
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
        T.equal(w.started[3], first)
    end
end)

T.test("a pose that carries him into the fridge is cut, he is put back, and he has his drink all the same", function()
    for _, made in ipairs({ true, false }) do
        for _, clip in ipairs(made and { "enter_rf", "base_drink", "exit", "chug_c" } or { "r_hand_sweep", "chug_c" }) do
            local w = world({ made = made, into = { [clip] = true } })
            w.press()
            local held
            w.until_(function() held = held or w.hand return w.stage() == nil end)
            T.truthy(w.has("|carries him|"), clip) T.truthy(w.has("|soda|done"), clip) T.truthy(held, clip)
            T.truthy(w.nearest > 0.25, clip .. " " .. w.nearest)
            T.near(w.y, -0.97 - (made and 0.69 or Fridge.BEFORE), 0.02, clip)
            w.run(1) w.free(clip)
        end
    end
end)

T.test("he cannot be brought to his place: he does it from where he stands, and the time is counted", function()
    local w = world({ model = F04, stuck = true })
    w.press()
    T.truthy(w.until_(function() return w.stage() == nil end, 15))
    T.truthy(w.has("SHORT|") and w.has("|soda|done")) T.equal(w.healed, 1)
    w.run(1) w.free()
    -- Hit while he is at it: the log says how much, and how near he was.
    w = world({ model = F04 })
    w.press() w.run(1.5) w.hp = 90 w.run(0.1)
    T.truthy(w.has("HURT|100.0 to 90.0|side=0.16|gap=0.55"), table.concat(w.lines, " / ")) w.run(1) w.free()
end)

T.test("clips the game refuses: the next ones, and with none he still has his drink", function()
    local w = world({ made = true, takes = function(n) return n == "hand" or n == "stand_drink" end })
    w.press()
    w.until_(function() return w.stage() == nil end)
    T.truthy(w.has("REFUSED|hot1b|not played") and w.has("WAY|hand") and w.has("WAY|stand_drink"))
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
    T.truthy(w.has("REFUSED|hand|not loaded"))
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
    -- No clip is asked of a fridge while the clips made for it are off.
    w = world() w.press() w.run(3) T.equal(#w.doors, 0)
    -- The clip refused by the fridge: the hinge is tried.
    w = world({ made = true, no_door_clip = true, joint = 9 })
    w.press()
    w.until_(function() return w.stage() == nil end)
    T.truthy(w.has("|clip|refused") and w.widest and w.has("|done"))
    w.run(1) w.free()
end)

T.test("the leaf turns bit by bit and never touches him: he steps out of its way first, whatever its hinge, and it is shut before he drinks", function()
    for _, m in ipairs({ F04, F03, HOT, "prop_am_fridge_01a", "prop_am_fridge_half_01b" }) do
        local s = Fridge.shape(m)
        local q = s.hinge
        local far = math.sqrt(q[3] ^ 2 + (s.front - q[2]) ^ 2) + 0.28           -- the end of the leaf, and half a body
        local w, was, most, opened, shut = world({ model = m, joint = 10 }), 0, 0, nil, nil
        w.y = -s.front - 0.9
        w.press()
        w.until_(function()
            if w.ratio > 0 then
                T.truthy(math.sqrt((w.x - q[1]) ^ 2 + (w.y + q[2]) ^ 2) >= far, m .. " touched at " .. w.ratio)
                opened = opened or w.t
            end
            if w.hand and not shut then T.near(w.widest or 0, Fridge.OPEN, 1e-9, m .. ": taken before the door is open") end
            if w.stage() == "use" then shut = true T.equal(w.ratio, 0, m) end
            most, was = math.max(most, math.abs(w.ratio - was)), w.ratio
            return w.stage() == nil
        end)
        T.truthy(opened and shut and most <= Fridge.OPEN * 0.05 / 0.5 + 1e-6, m .. " turns by " .. most)
        T.truthy(-w.y - s.front <= Fridge.BACK and w.nearest > 0.5, m)
        T.equal(table.concat(w.started, " "), "hand/r_hand_sweep hand/r_hand_sweep hand/r_hand_sweep can_jason/chug_c")
        T.equal(table.concat(w.sounds, " "), "open close") T.truthy(w.has("|soda|done"))
        w.run(1) w.free(m)
    end
end)

T.test("no room behind him, a step the game refuses, a hinge that is not known: the door stays shut and he takes it all the same", function()
    local wall = function(x, y, z, x2, y2) if y2 < -0.71 - 0.6 then return x2, -0.71 - 0.6, z end end
    for name, w in pairs({ wall = world({ model = F04, joint = 10, ray = wall }), stuck = world({ model = F04, joint = 10, stuck = true }),
        unknown = world({ model = "prop_am_fridge_02a", joint = 10 }) }) do
        if name == "wall" then w.y = -0.71 - 0.56 elseif name == "stuck" then w.y = -0.71 - 0.5 end
        w.press()
        w.until_(function() return w.stage() == nil end)
        T.equal(w.widest, nil, name) T.truthy(w.has("|soda|done"), name)
        w.run(1) w.free(name)
    end
end)

T.test("whatever stops him, at any moment, gives him back", function()
    local stops = {
        cancelled = function(w) w.back = true end, hurt = function(w) w.hp -= 5 end, unwell = function(w) w.well = false end,
        away = function(w) w.x += 3 end, busy = function(w) w.busy = true end, other = function(w) w.who = "lucia" end,
        no_player = function(w) w.nobody = true end, gone = function(w) w.pieces = {} end,
    }
    for why, stop in pairs(stops) do
        for _, at in ipairs({ 0.9, 1.2, 1.5, 2.1, 3, 3.6, 5.5, 8, 12, 15 }) do
            for _, slow in ipairs({ false, true }) do
                local w = world({ slow = slow, model = at > 6 and HOT or F04, made = at > 6, joint = 10 })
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
        "light", "sound", "shift", "door_play", "door_playing", "door_joint", "door_turn", "door_shut", "all" }) do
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
    local w = world({ made = true })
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
            w = world({ slow = true, made = true })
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

-- Seen in game on 28 Dec 2026: on 04a the hinge reads 1 when the door is shut, and VCL shut it at 0, wide open.
T.test("the port: a door is shut where its hinge stood before, whichever end that is, and one that stands in between is left alone", function()
    local READ, SNAP = "OBJECT::_GET_CURRENT_OBJECT_JOINT_OPEN_RATIO", "OBJECT::_SNAP_OBJECT_JOINT_TO_RATIO"
    local function asked()
        local all = T.calls(SNAP, "h,i32,f32")
        local last = all[#all]
        return tonumber(last[#last])
    end
    for _, end_ in ipairs({ 1, 0 }) do
        base()
        local P = Port.new(view())
        T.fake("OBJECT::_HAS_ENTITY_OBJECT_JOINT", "b", true)
        T.fake(READ, "f32", end_)
        T.equal(P.door_joint(H(5)), 9)
        T.equal(P.door_ratio(H(5), 9), 0)
        P.door_turn(H(5), 9, 0.75)
        T.equal(asked(), end_ == 1 and 0.25 or 0.75)
        T.fake(READ, "f32", end_ == 1 and 0.25 or 0.75)
        T.equal(P.door_ratio(H(5), 9), 0.75)
        T.equal(P.door_shut({ kind = "joint", e = H(5), joint = 9 }), false)      -- it still reads open
        T.equal(asked(), end_)
        T.fake(READ, "f32", end_)
        T.equal(P.door_shut({ kind = "joint", e = H(5), joint = 9 }), true)
        T.equal(asked(), end_)
    end
    base()
    T.fake("OBJECT::_HAS_ENTITY_OBJECT_JOINT", "b", true)
    T.fake(READ, "f32", 0.4)
    T.equal(Port.new(view()).door_joint(H(5)), nil)
end)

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
    T.equal(P.door_joint(H(5)), 9)
    P.door_turn(H(5), 9, 0.2) P.door_turn(H(5), 9, 0.4)
    T.assert_called("OBJECT::_UNLATCH_OBJECT_JOINT", 1)
    T.assert_called("OBJECT::_SNAP_OBJECT_JOINT_TO_RATIO", 2)
    T.equal(P.door_shut({ kind = "joint", e = H(5), joint = 9 }), true)
    T.assert_called("OBJECT::_LATCH_OBJECT_JOINT", 1)
    T.assert_called("OBJECT::_SNAP_OBJECT_JOINT_TO_RATIO", 3)
    -- Still open when it is read after that: not done, and asked again with its latch off.
    P.door_turn(H(5), 9, 0.4)
    T.fake("OBJECT::_GET_CURRENT_OBJECT_JOINT_OPEN_RATIO", "f32", 0.4)
    T.equal(P.door_shut({ kind = "joint", e = H(5), joint = 9 }), false)
    T.fake("OBJECT::_GET_CURRENT_OBJECT_JOINT_OPEN_RATIO", "f32", 0)
    T.equal(P.door_shut({ kind = "joint", e = H(5), joint = 9 }), true)
    T.assert_called("OBJECT::_UNLATCH_OBJECT_JOINT", 3)
    T.assert_called("OBJECT::_SNAP_OBJECT_JOINT_TO_RATIO", 6)
    v.gone = true
    T.equal(P.door_play(d.e, d.dict, d.clip), false) T.equal(P.door_joint(H(5)), nil) T.equal(P.door_turn(H(5), 9, 0.4), false) T.equal(P.door_shut(d), true)
    T.assert_called("TASK::PLAY_ENTITY_SCRIPTED_ANIM", 1)
    T.assert_called("OBJECT::_SNAP_OBJECT_JOINT_TO_RATIO", 6)
    v.gone = false
    Port.JOINT = false                                  -- the switch that keeps every door shut
    T.equal(P.door_joint(H(5)), nil)
    Port.JOINT = true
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
