-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- The game side of the fridge (vcl_fridge): the only game calls of it. `view` is Ports.props(). The player, his poses, the
-- thing in his hand and most keys are those of vcl_handwork_port, whose forms are listed there.
--
-- Where each form added here comes from.
-- Seen working in game by VCL, on other things: DOES_ENTITY_EXIST "h->b", GET_ENTITY_MODEL "h->u64", the light and the
-- objects of Ports.props().
-- Seen working in game on 28 Dec 2026, on prop_am_fridge_04a: ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME "h,i32->i32",
--   OBJECT::_HAS_ENTITY_OBJECT_JOINT "h,i32->b", _UNLATCH_OBJECT_JOINT "h,i32->", _LATCH_OBJECT_JOINT "h,i32->",
--   _SNAP_OBJECT_JOINT_TO_RATIO "h,i32,f32->", _GET_CURRENT_OBJECT_JOINT_OPEN_RATIO "h,i32->f32"
--   (docs/re-shards/sweep-veh-obj-systems-1.0.2.1.md ; the i32 is the index of a bone), and a clip on the fridge itself:
-- Read in VISE's documentation of this build:
--   TASK::PLAY_ENTITY_SCRIPTED_ANIM "h,buf->" on an OBJECT (it takes an Entity: docs/re-deep/ped-flags-anims-tasks-1.0.2.1.md,
--     section 5; on Jason it was seen on 27 Dec 2026), ENTITY::IS_ENTITY_PLAYING_ANIM "h,u32,u32,i32->b" and
--     ENTITY::STOP_ENTITY_ANIM "h,u32,u32,f32->" (dictionary, clip), same section
--   ENTITY::GET_ENTITY_HEALTH "h->i32" and SET_ENTITY_HEALTH "h,i32,h,b,b->" (docs/natives-verified-1.0.2.1.md: health, then
--     who did it, sixteen zero bytes for nobody), ENTITY::GET_ENTITY_MAX_HEALTH "h,b->i32"
-- Common subset of Luau and Lua 5.1.

local Hand = require("vcl_handwork_port")

local Port = {}

Port.JOINT = true           -- turn the door by its hinge when no clip of the game does it. Seen in game on 28 Dec 2026 on 04a,
                            -- open on the screen (which end of the hinge is shut: shut_at). false: every door stays shut
-- The bones a door turns on, as the models of the game name them (read in levels.rpf on 27 Dec 2026): 04a, 01a and hot1b ;
-- half_01b ; 03a, whose two doors are side by side: the one hinged on the same side as the clips expect.
Port.DOORS = { "FridgeMain_Door", "Fridge_door", "Door_Left" }
Port.LUCIA = "6b13b6b43f959856"        -- the model of Lucia (docs/re-deep/randomizer-model-swaps-1.0.2.1.md)
-- Our own sounds of a door, low: a fridge has none of its own here.
Port.SOUNDS = {
    open = { file = "vcl_assets/door-handle.wav", near = 1, far = 7, volume = 0.18 },
    close = { file = "vcl_assets/door-close.wav", near = 1, far = 7, volume = 0.22 },
}
local NOBODY = string.rep("\0", 16)

-- opts: claims (vcl_claims, optional), log
function Port.new(view, opts)
    opts = opts or {}
    local N, say = vise.native, opts.log or function() end
    local P = Hand.new(view, { claims = opts.claims, log = function(s) say((string.gsub(tostring(s), "^VCL|HANDWORK|", "VCL|FRIDGE|"))) end })
    local function call(name, sig, ...) return N.call(name, sig, ...) end
    local function u32(name)
        local n = vise.joaat(name)
        return n < 0 and n + 4294967296 or n
    end
    local function i32(name)
        local n = u32(name)
        return n >= 2147483648 and n - 4294967296 or n
    end
    local function ped()
        if not N.available() then return nil end
        local p = call("PLAYER::PLAYER_PED_ID", "->h")
        if not N.handle_valid(p) then return nil end
        return p
    end

    P.light = view.light
    local fits = P.fits
    function P.fits(way)
        if not way.lucia then return fits(way) end
        local p = ped()
        return p ~= nil and string.lower(tostring(call("ENTITY::GET_ENTITY_MODEL", "h->u64", p))):gsub("^0x", "") == Port.LUCIA
    end

    -- The door: a clip on the fridge itself, or its hinge ---------------------------------------------------------------------
    function P.door_play(e, dict, clip)
        if not view.exists(e) then return false end
        call("TASK::PLAY_ENTITY_SCRIPTED_ANIM", "h,buf->", e, P.block(dict, clip))
        return true
    end
    function P.door_playing(e, dict, clip)
        return view.exists(e) and call("ENTITY::IS_ENTITY_PLAYING_ANIM", "h,u32,u32,i32->b", e, u32(dict), u32(clip), 3) == true
    end
    -- The ratio of a hinge runs from one end of its travel to the other, and which end is shut depends on the model: on 04a it is 1, and
    -- 0 is wide open (seen in game on 28 Dec 2026: "shut" at 0, its door stayed open). So it is read before VCL ever turns that door,
    -- when it is shut, and kept. In between: nobody knows, the door is left alone.
    local shut = {}             -- [fridge .. bone] = 0 or 1
    local function shut_at(e, joint)
        local k = tostring(e) .. "|" .. joint
        if shut[k] == nil then
            local ok, r = pcall(call, "OBJECT::_GET_CURRENT_OBJECT_JOINT_OPEN_RATIO", "h,i32->f32", e, joint)
            r = ok and tonumber(r) or nil
            if not r then return nil end
            shut[k] = r < 0.05 and 0 or r > 0.95 and 1 or false
        end
        return shut[k] or nil
    end
    -- How far open (0 shut, 1 wide open), in the game's own ratio, and back.
    local function turned(e, joint, open)
        return shut_at(e, joint) == 1 and 1 - open or open
    end
    -- The bone its door turns on, when the game says there is a hinge there ; nil: none.
    function P.door_joint(e)
        if not Port.JOINT or not view.exists(e) then return nil end
        for _, name in ipairs(Port.DOORS) do
            local i = call("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,i32->i32", e, i32(name))
            if type(i) == "number" and i >= 0 and call("OBJECT::_HAS_ENTITY_OBJECT_JOINT", "h,i32->b", e, i) == true then
                return shut_at(e, i) and i or nil
            end
        end
        return nil
    end
    -- Moved without ending the clip he plays (as vcl_wall_port): the first flag of the move, and no turn.
    function P.shift(x, y, z)
        local p = ped()
        if not p then return false end
        call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", p, x, y, z, true, false, false, 0)
    end
    local loose = {}            -- [fridge] = true: its latch is off ; "again": it was still open after it was shut
    function P.door_turn(e, joint, ratio)
        if not view.exists(e) then return false end
        if not loose[e] then
            loose[e] = true
            call("OBJECT::_UNLATCH_OBJECT_JOINT", "h,i32->", e, joint)
        end
        call("OBJECT::_SNAP_OBJECT_JOINT_TO_RATIO", "h,i32,f32->", e, joint, turned(e, joint, ratio))
        return true
    end
    -- How far open it is now, 0 shut.
    function P.door_ratio(e, joint)
        local r = call("OBJECT::_GET_CURRENT_OBJECT_JOINT_OPEN_RATIO", "h,i32->f32", e, joint)
        return type(r) == "number" and turned(e, joint, r) or r
    end
    -- d: { kind, e, dict, clip } or { kind, e, joint }. True when nothing is left to do.
    function P.door_shut(d)
        if not N.available() then return false end
        if view.exists(d.e) then
            if d.kind == "clip" then
                call("ENTITY::STOP_ENTITY_ANIM", "h,u32,u32,f32->", d.e, u32(d.dict), u32(d.clip), 0.25)
            elseif loose[d.e] then
                if loose[d.e] == "again" then call("OBJECT::_UNLATCH_OBJECT_JOINT", "h,i32->", d.e, d.joint) end
                call("OBJECT::_SNAP_OBJECT_JOINT_TO_RATIO", "h,i32,f32->", d.e, d.joint, turned(d.e, d.joint, 0))
                call("OBJECT::_LATCH_OBJECT_JOINT", "h,i32->", d.e, d.joint)
                local ok, r = pcall(P.door_ratio, d.e, d.joint)
                if ok and type(r) == "number" and r > 0.05 then
                    loose[d.e] = "again"
                    return false
                end
            end
        end
        loose[d.e] = nil
        return true
    end

    -- A part of his whole health back, never over it. Returns what it was and what was asked, or nil and why not.
    function P.heal(part)
        local p = ped()
        if not p or not P.well() then return nil, "unwell" end
        local now = call("ENTITY::GET_ENTITY_HEALTH", "h->i32", p)
        local top = call("ENTITY::GET_ENTITY_MAX_HEALTH", "h,b->i32", p, false)
        if type(now) ~= "number" or type(top) ~= "number" or now <= 0 or top <= 0 then return nil, "not read" end
        local to = math.min(top, now + math.floor(top * part))
        if to > now then call("ENTITY::SET_ENTITY_HEALTH", "h,i32,h,b,b->", p, to, NOBODY, false, false) end
        return now, math.max(now, to)
    end

    -- The ears are put where the camera is, as for the televisions.
    function P.sound(name, x, y, z)
        local s, audio = Port.SOUNDS[name], vise.audio
        if not s or not audio or not audio.play_at then return nil end
        if audio.listener and view.camera then
            local cx, cy, cz, _, yaw = view.camera()
            if cx then audio.listener(cx, cy, cz, yaw) end
        end
        return audio.play_at(s.file, x, y, z, { near = s.near, far = s.far, volume = s.volume })
    end

    -- G, as the channel of a television. No button of the pad is known to be free: there E alone works.
    function P.next()
        local input = vise.input or {}
        return input.just_pressed ~= nil and input.just_pressed(71) == true
    end
    return P
end

return Port
