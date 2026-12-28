-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- The game side of what the player does at a wall (vcl_wall_use, vcl_switch, vcl_blinds). `view` is Ports.props(). The
-- player, his poses and his keys are those of vcl_handwork_port, used as they are; added here: the keys G, the hand, the
-- click, and the question whether the game has a clip.
--
-- Where each form comes from. Seen working in game by VCL: those of vcl_handwork_port for a clip
-- (PLAY_ENTITY_SCRIPTED_ANIM "h,buf->", HAS_ANIM_DICT_LOADED "u32->b", REQUEST_ANIM_DICT "u32->", IS_ENTITY_PLAYING_ANIM
-- "h,u32,u32,i32->b", STOP_ANIM_TASK "h,u32,u32,f32->"), SET_ENTITY_COORDS_NO_OFFSET, SET_ENTITY_HEADING, and
-- vise.audio.play_at (the doors). GET_ENTITY_BONE_INDEX_BY_NAME "h,i32->i32" and GET_WORLD_POSITION_OF_ENTITY_BONE
-- "h,i32->v3": as in vcl_handwork_port and vcl_tablet_port.
-- Read in VISE's documentation and not seen in game: STREAMING::DOES_ANIM_DICT_EXIST "u32->b"
-- (docs/re-deep/ped-flags-anims-tasks-1.0.2.1.md: one JOAAT32, BOOL). When it fails it is not asked again.
-- Common subset of Luau and Lua 5.1.

local Hand = require("vcl_handwork_port")

local Port = {}
Port.HAND, Port.LEFT = "skel_r_hand", "skel_l_hand"
Port.DOOR = { near = 1.5, far = 12, volume = 0.45 }
Port.CLICK = { near = 1.5, far = 10, volume = 0.5 }

-- opts: claims, log
function Port.new(view, opts)
    opts = opts or {}
    local N = vise.native
    local say = opts.log or function() end
    local P = Hand.new(view, { claims = opts.claims, log = say })
    P.objects = view
    local function call(name, sig, ...) return N.call(name, sig, ...) end
    local function u32(name)
        local n = vise.joaat(name)
        return n < 0 and n + 4294967296 or n
    end

    -- Moved without ending the clip he plays (seen in game on 27 Dec 2026, reach lab): the first flag of the move, and no turn.
    function P.shift(x, y, z)
        local p = N.available() and call("PLAYER::PLAYER_PED_ID", "->h") or nil
        if not p or not N.handle_valid(p) then return false end
        call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", p, x, y, z, true, false, false, 0)
    end

    -- true: loaded ; false: not yet ; nil: the game has no such clips.
    local exists, ask, load = {}, true, P.ready
    function P.ready(way)
        if ask and way.dict and exists[way.dict] == nil then
            local ok, there = pcall(call, "STREAMING::DOES_ANIM_DICT_EXIST", "u32->b", u32(way.dict))
            if ok and type(there) == "boolean" then exists[way.dict] = there else ask = false end
        end
        if exists[way.dict] == false then return nil end
        return load(way)
    end

    -- Where his right hand is, or nil.
    local deaf = false
    -- side: -1 for the left hand ; the right one otherwise.
    function P.hand(side)
        if deaf or not N.available() then return nil end
        local p = call("PLAYER::PLAYER_PED_ID", "->h")
        if not N.handle_valid(p) then return nil end
        local n = u32(side == -1 and Port.LEFT or Port.HAND)
        local ok, i = pcall(call, "ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,i32->i32", p, n >= 2147483648 and n - 4294967296 or n)
        if not ok or type(i) ~= "number" or i < 0 then
            deaf = true
            say("VCL|WALL|NO_HAND|" .. tostring(i))
            return nil
        end
        return call("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", p, i)
    end

    -- Our own click (the one of the televisions, tools/build_tv_sounds.py). A missing sound never stops anything.
    local mute = false
    function P.click(x, y, z)
        local audio = vise.audio
        if mute or not audio or not audio.play_at then return end
        if audio.listener and view.camera then
            local ok, cx, cy, cz, _, yaw = pcall(view.camera)
            if ok and cx then pcall(audio.listener, cx, cy, cz, yaw) end
        end
        local ok, id = pcall(audio.play_at, "vcl_assets/tv-click.wav", x, y, z, Port.CLICK)
        if not ok or id == nil then
            mute = true
            say("VCL|WALL|MUTE|" .. tostring(id))
        end
    end

    -- The sounds of a door (tools/build_sounds.py, as vcl_entry): "handle", "close".
    local silent = false
    function P.sound(name, x, y, z)
        local audio = vise.audio
        if silent or not audio or not audio.play_at then return end
        if audio.listener and view.camera then
            local ok, cx, cy, cz, _, yaw = pcall(view.camera)
            if ok and cx then pcall(audio.listener, cx, cy, cz, yaw) end
        end
        local ok, id = pcall(audio.play_at, "vcl_assets/door-" .. name .. ".wav", x, y, z, Port.DOOR)
        if not ok or id == nil then
            silent = true
            say("VCL|WALL|MUTE|" .. tostring(id))
        end
    end

    -- G, as for the channels of the televisions. No button of the pad is known to be free for it.
    function P.next()
        local input = vise.input or {}
        return input.just_pressed ~= nil and input.just_pressed(71) == true
    end
    return P
end

return Port
