-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- The game side of the work done by hand (vcl_handwork): the only game calls of it. `view` is Ports.props(), for the tool.
--
-- Nothing here freezes or hides the player, nor touches his collision: what is not taken away cannot be lost. What is done
-- to him is a heading, a few steps to the line he works from, a pose and a tool in his hand; the pose and the tool are undone on the very character
-- they were given to.
--
-- Where each form comes from. Used by VCL before and seen working in game: GET_ENTITY_COORDS "h,b->v3", GET_ENTITY_HEADING
-- "h->f32", SET_ENTITY_HEADING "h,f32->", GET_ENTITY_MODEL "h->u64", IS_PED_DEAD_OR_DYING "h,b->b", IS_PED_RAGDOLL "h->b",
-- IS_PED_IN_ANY_VEHICLE "h,b,b,b->b", CLEAR_PED_TASKS "h,b->", CLEAR_PED_TASKS_IMMEDIATELY "h,b,b->",
-- IS_PED_USING_SCENARIO_HASH "h,u32->b". TASK_START_SCENARIO_IN_PLACE_HASH "h,u32,i32,b,u32,f32,b->" is the form of
-- vcl_living. Never the one without _HASH: it crashes the game.
-- Read in VISE's documentation of this build and NOT seen in game by VCL: GET_ENTITY_HEALTH "h->i32",
-- GET_ENTITY_BONE_INDEX_BY_NAME "h,i32->i32", ATTACH_ENTITY_TO_ENTITY "h,h,i32,v3,v3,b,b,b,b,i32->" (radians),
-- DETACH_ENTITY "h,b,b->"; and for the clips HAS_ANIM_DICT_LOADED, REQUEST_ANIM_DICT, IS_ENTITY_PLAYING_ANIM,
-- STOP_ANIM_TASK (docs/re-shards) and PLAY_ENTITY_SCRIPTED_ANIM "h,buf->", whose block is written below from
-- docs/re-deep/ped-flags-anims-tasks-1.0.2.1.md, section 5.2.
-- Common subset of Luau and Lua 5.1 (but for `buffer`, which only the game's side has).

local Port = {}

Port.FIND = 0.8             -- metres around the asked place where the new tool is looked for
Port.WAIT = 4               -- seconds a tool may take to come
Port.LATE = 30              -- seconds one that comes too late is still looked for, to be taken away
Port.HAND = "PH_R_Hand"
Port.PINS = 20              -- times what he holds is fastened again when the game lets go of it
-- The long roller (prop_am_tool_paintroller_02a): its head at 0, its handle up to 1.46 m; how far from the right hand its
-- head may be, and how thick the head is.
Port.POLE = { right = "skel_r_hand", left = "skel_l_hand", near = 0.7, far = 1.36, thick = 0.04 }
Port.JASON = "fbf1dae41545b75d"        -- the model of Jason (docs/re-deep/randomizer-model-swaps-1.0.2.1.md)
-- The view of a work at a car: from which side (radians, from behind him; the first with room), how far, how much higher than his hands, what
-- it looks at over them, its field (degrees), the least room, how far his hands go before it follows, and how fast.
Port.EYE = { sides = { 0.95, -0.95, 1.5, -1.5, 0.4, -0.4 }, far = 2.1, up = 0.65, over = 0.12, fov = 47, near = 0.9, loose = 0.4, speed = 2.5 }
Port.MOVE_KEYS = { 87, 65, 83, 68, 90, 81, 37, 38, 39, 40, 32 }        -- W A S D, Z Q (AZERTY), arrows, space
Port.STICK = 0.35
Port.SOUND = { near = 1.5, far = 12, volume = 0.35 }

-- The heading, pitch and roll (radians, the game's order 2) of a thing whose top looks along (zx, zy, zz) and whose own x
-- lies flat on a wall that is looked at along (fx, fy).
function Port.turned(zx, zy, zz, fx, fy)
    local xx, xy, xz = -zz * fy, zz * fx, zx * fy - zy * fx
    local n = math.sqrt(xx * xx + xy * xy + xz * xz)
    if n < 1e-3 then xx, xy, xz, n = fy, -fx, 0, 1 end
    xx, xy, xz = xx / n, xy / n, xz / n
    local yx, yy, yz = zy * xz - zz * xy, zz * xx - zx * xz, zx * xy - zy * xx
    -- Pointing straight at the wall, heading and roll are one and the same turn.
    if math.abs(yz) > 0.99999 then return math.atan2(xy, xx), yz > 0 and math.pi / 2 or -math.pi / 2, 0 end
    return math.atan2(-yx, yy), math.asin(math.max(-1, math.min(1, yz))), math.atan2(-xz, zz)
end

-- opts: claims (vcl_claims, optional: so that no other part of VCL takes the tool for a piece of its own), log
function Port.new(view, opts)
    opts = opts or {}
    local N, claims, say = vise.native, opts.claims, opts.log or function() end
    local P = { ray = view and view.ray or nil }
    local posed, held, asked, late = nil, nil, nil, {}
    local health_ok = true
    local function call(name, sig, ...) return N.call(name, sig, ...) end
    local function ped()
        if not N.available() then return nil end
        local p = call("PLAYER::PLAYER_PED_ID", "->h")
        if not N.handle_valid(p) then return nil end
        return p
    end
    local function there(p) return N.handle_valid(p) and call("ENTITY::DOES_ENTITY_EXIST", "h->b", p) == true end
    local function u32(name)
        local n = vise.joaat(name)
        return n < 0 and n + 4294967296 or n
    end
    -- The same bits for a form that takes a signed number: anything over its range is refused before the game sees it.
    local function i32(name)
        local n = u32(name)
        return n >= 2147483648 and n - 4294967296 or n
    end

    -- The player -------------------------------------------------------------------------------------------------
    -- x, y, z, heading, who (changes with the character), or nil
    function P.where()
        local p = ped()
        if not p then return nil end
        local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", p, true)
        return x, y, z, call("ENTITY::GET_ENTITY_HEADING", "h->f32", p), tostring(p)
    end
    function P.turn(h)
        local p = ped()
        if not p then return false end
        call("ENTITY::SET_ENTITY_HEADING", "h,f32->", p, h)
    end
    function P.stand(x, y, z, h)
        local p = ped()
        if not p then return false end
        call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", p, x, y, z, false, false, false, 0)
        call("ENTITY::SET_ENTITY_HEADING", "h,f32->", p, h)
    end
    function P.well()
        local p = ped()
        return p ~= nil and not call("PED::IS_PED_DEAD_OR_DYING", "h,b->b", p, true)
            and not call("PED::IS_PED_RAGDOLL", "h->b", p)
            and not call("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", p, false, false, false)
    end
    -- nil when the game does not tell: then only a fall or a death stops the work.
    function P.health()
        local p = health_ok and ped() or nil
        if not p then return nil end
        local ok, v = pcall(call, "ENTITY::GET_ENTITY_HEALTH", "h->i32", p)
        if ok and type(v) == "number" then return v end
        health_ok = false
        say("VCL|HANDWORK|NO_HEALTH|" .. tostring(v))
        return nil
    end

    -- The poses. way: { scenario } or { dict, clips, jason } (vcl_handwork) -------------------------------------------
    function P.fits(way)
        if not way.jason and not way.lucia then return true end
        local p = ped()
        if not p then return false end
        local jason = string.lower(tostring(call("ENTITY::GET_ENTITY_MODEL", "h->u64", p))):gsub("^0x", "") == Port.JASON
        return jason == (way.jason == true)
    end
    -- Is it loaded? Asked for otherwise.
    function P.ready(way)
        if not way.dict then return true end
        local d = u32(way.dict)
        if call("STREAMING::HAS_ANIM_DICT_LOADED", "u32->b", d) == true then return true end
        call("STREAMING::REQUEST_ANIM_DICT", "u32->", d)
        return false
    end
    function P.block(dict, clip, way)
        -- ScriptedAnimParams, 0x90 bytes. The fields not written stay zero: filter, sync, flags (their values are not
        -- documented), IK, place, turn, face, clip set.
        local b = buffer.create(0x90)
        buffer.writeu32(b, 0x08, u32(dict))
        buffer.writeu32(b, 0x0C, u32(clip))
        buffer.writef32(b, 0x10, way and way.phase or 0)        -- from the start of the clip, or from this share of it
        buffer.writef32(b, 0x14, way and way.rate or 1)         -- at its own speed
        buffer.writef32(b, 0x18, 1)             -- with its whole weight
        buffer.writef32(b, 0x20, 0.25)          -- seconds to blend in
        buffer.writef32(b, 0x24, 0.25)          -- and out
        buffer.writei32(b, 0x28, -1)            -- all of it (0 would end it at once)
        buffer.writef32(b, 0x50, -1)            -- no other blend in: the one at 0x20 counts
        return b
    end
    function P.start(way, clip, h)
        local p = ped()
        if not p then return false end
        posed = { p = p, way = way, clip = clip }
        if way.dict then
            call("TASK::PLAY_ENTITY_SCRIPTED_ANIM", "h,buf->", p, P.block(way.dict, clip, way))
        else
            -- until told otherwise (-1), with its way in, turned to h
            call("TASK::TASK_START_SCENARIO_IN_PLACE_HASH", "h,u32,i32,b,u32,f32,b->", p, u32(way.scenario), -1, true, 0, h, false)
        end
        return true
    end
    function P.playing()
        local q = posed
        if not q or not there(q.p) then return false end
        if q.way.dict then return call("ENTITY::IS_ENTITY_PLAYING_ANIM", "h,u32,u32,i32->b", q.p, u32(q.way.dict), u32(q.clip), 3) == true end
        return call("PED::IS_PED_USING_SCENARIO_HASH", "h,u32->b", q.p, u32(q.way.scenario)) == true
    end
    -- hard: at once ; otherwise he ends it by himself. Dead or in a car the pose is over, and cutting everything would
    -- throw him out of it ; tumbling, he is only asked.
    function P.stop(hard)
        local q = posed
        if not q then return true end
        if not N.available() then return false end
        if there(q.p) then
            if q.way.dict then call("TASK::STOP_ANIM_TASK", "h,u32,u32,f32->", q.p, u32(q.way.dict), u32(q.clip), 0.25) end
            local over = call("PED::IS_PED_DEAD_OR_DYING", "h,b->b", q.p, true) == true
                or call("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", q.p, false, false, false) == true
            if not over and hard and call("PED::IS_PED_RAGDOLL", "h->b", q.p) ~= true then
                call("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", q.p, false, false)
            elseif not over and (hard or not q.way.dict) then
                call("TASK::CLEAR_PED_TASKS", "h,b->", q.p, false)
            end
        end
        if hard then posed = nil end
        return true
    end

    -- The tool ---------------------------------------------------------------------------------------------------------
    local owner = {}
    -- The objects of that model that were there before ours: never touched.
    local function near(model, x, y, z)
        if view.same then return view.same(model, x, y, z, Port.FIND) or {} end
        local e = view.find(model, x, y, z, Port.FIND)
        return e and { e } or {}
    end
    local function ours(a)
        for _, e in ipairs(near(a.model, a.x, a.y, a.z)) do
            local old = claims ~= nil and claims.held[e] ~= nil
            for _, o in ipairs(a.old) do if o == e then old = true end end
            if not old then return e end
        end
        return nil
    end
    local function leave()
        if not asked then return end
        asked.till = Port.LATE
        late[#late + 1], asked = asked, nil
    end
    -- Asks for a tool, at the feet of the player. False when the game has none.
    function P.tool(model)
        if not view or held or asked then return false end
        local x, y, z = P.where()
        if not x or not view.valid(model) then return false end
        local a = { model = model, x = x, y = y, z = z - 0.95, till = Port.WAIT, wait = 0 }
        a.old = near(model, a.x, a.y, a.z)
        if not view.request(model, a.x, a.y, a.z) then return false end
        asked = a
        if claims then claims:ask(a, owner, model, a.x, a.y, a.z) end
        return true
    end
    local pin = nil             -- how what he holds is fastened: { p, bone, grip, n (times it was fastened again) }
    local function fasten()
        local g = pin.grip
        call("ENTITY::ATTACH_ENTITY_TO_ENTITY", "h,h,i32,v3,v3,b,b,b,b,i32->", held, pin.p, pin.bone,
            g[1] or 0, g[2] or 0, g[3] or 0, g[4] or 0, g[5] or 0, g[6] or 0, false, false, false, false, 2)
    end
    -- In his hand? true, false (it will not be), or nil: not yet. grip: { x, y, z, rx, ry, rz }, from the hand ; nil: a tool
    -- held in both, that P.pole puts in place.
    function P.grip(grip, dt)
        if held then return true end
        if not asked then return false end
        asked.till = asked.till - (dt or 0)
        local e = ours(asked)
        if not e then
            if asked.till > 0 then return nil end
            leave()
            return false
        end
        held, pin = e, nil
        if claims then
            claims:done(asked)
            claims:take(e, owner)
        end
        asked = nil
        view.solid(e, false)            -- it must not push him
        if not grip then
            view.freeze(e, true)
            return true
        end
        local p = ped()
        local bone = p and call("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,i32->i32", p, i32(Port.HAND)) or -1
        if type(bone) ~= "number" or bone < 0 then
            say("VCL|HANDWORK|NO_HAND")
            P.drop()
            return false
        end
        if view.freeze then view.freeze(e, true) end           -- let go by the game, it waits there instead of falling (P.hold)
        pin = { p = p, bone = bone, grip = grip, n = 0 }
        fasten()
        return true
    end
    -- Every tick while he holds it. The game lets go of some things once, 0.08 s after they came (a can, seen in game on 28 Dec 2026: it
    -- fell to the floor and he drank from an empty hand ; a hammer stays). Fastened again it stays. False: it is no longer in his hand.
    function P.hold()
        if not held or not pin then return held ~= nil end
        if not view.exists(held) or not there(pin.p) then return false end
        if call("ENTITY::IS_ENTITY_ATTACHED_TO_ENTITY", "h,h->b", held, pin.p) ~= false then return true end
        if pin.n >= Port.PINS then return false end
        pin.n = pin.n + 1
        fasten()
        return true
    end
    -- The long roller through both hands, its head on the wall: x, y a point of the wall, h the way he looks at it.
    local line = nil
    function P.pole(x, y, h)
        local p = ped()
        if not p or not held then return false end
        local function hand(name)
            local i = call("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,i32->i32", p, i32(name))
            if type(i) ~= "number" or i < 0 then error("no " .. name) end
            return call("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", p, i)
        end
        local K = Port.POLE
        local rx, ry, rz = hand(K.right)
        local lx, ly, lz = hand(K.left)
        local dx, dy, dz = lx - rx, ly - ry, lz - rz
        local len = math.sqrt(dx * dx + dy * dy + dz * dz)
        if len > 0.12 then line = { dx / len, dy / len, dz / len } elseif not line then return false end
        dx, dy, dz = line[1], line[2], line[3]          -- from the right hand to the head
        local fx, fy = -math.sin(h), math.cos(h)
        local ahead, slope = (x - rx) * fx + (y - ry) * fy - K.thick, dx * fx + dy * fy
        local far = slope > 0.1 and math.max(K.near, math.min(K.far, ahead / slope)) or K.near
        view.place(held, rx + dx * far, ry + dy * far, rz + dz * far, Port.turned(-dx, -dy, -dz, fx, fy))
        return true
    end
    -- Out of his hand and out of the world. True when nothing of it is left.
    -- Not drawn and frozen before it is let go: it stops nothing, so an open hand sent it through the floor, in plain sight, until the
    -- game took it away (seen in game on 28 Dec 2026, a can). Still there after that: the caller asks again.
    function P.drop()
        leave()
        if not held then return true end
        if not N.available() then return false end
        if view.exists(held) then
            if view.show then pcall(view.show, held, false) end
            pcall(view.freeze, held, true)
            pcall(call, "ENTITY::DETACH_ENTITY", "h,b,b->", held, false, false)
            pcall(view.freeze, held, true)
            view.delete(held)
            if view.exists(held) then return false end
        end
        if claims then claims:free(held, owner) end
        held, pin = nil, nil
        return true
    end
    -- A tool that came after the work was over.
    function P.sweep(dt)
        for i = #late, 1, -1 do
            local a = late[i]
            a.till, a.wait = a.till - dt, a.wait - dt
            local e = nil
            if a.wait <= 0 then
                a.wait = 0.5
                e = ours(a)
                if e then
                    view.delete(e)
                    say("VCL|HANDWORK|LATE|taken away|" .. a.model)
                end
            end
            if e or a.till <= 0 then
                if claims then claims:done(a) end
                table.remove(late, i)
            end
        end
    end

    -- The sound of the work (tools/vcl_reach_sounds.py): "hammer", "ratchet", "scrub", "roller", "plunge". A missing one stops nothing.
    local mute = false
    function P.sound(name, x, y, z)
        local audio = vise.audio
        if mute or not audio or not audio.play_at then return end
        if audio.listener and view and view.camera then
            local ok, cx, cy, cz, _, yaw = pcall(view.camera)
            if ok and cx then pcall(audio.listener, cx, cy, cz, yaw) end
        end
        local ok, id = pcall(audio.play_at, "vcl_assets/work-" .. name .. ".wav", x, y, z, Port.SOUND)
        if not ok or id == nil then
            mute = true
            say("VCL|HANDWORK|MUTE|" .. name .. "|" .. tostring(id))
        end
    end

    -- The keys ---------------------------------------------------------------------------------------------------------
    local function key(name, list)
        local input = vise.input or {}
        for _, vk in ipairs(list) do if input[name] and input[name](vk) == true then return true end end
        return false
    end
    local function pad(name, button)
        return require("vcl_pad").read(vise.input, name, button)
    end
    -- Where the game's own camera looks: pitch and heading, radians, or nil. The mouse and the stick both turn it.
    function P.look() if view.look then return view.look() end end
    -- He works at a car: a camera of ours stands beside him and shows his hands, the tool and the wheel. The game's own one looks where the
    -- head of a man on his feet would be, over the one who kneels, and turns with the mouse, which is what he works with (seen in game on
    -- 30 Dec 2026). The mouse still turns the game's camera behind it: P.look is as before. False: no view, or no room for it.
    local eye = nil
    local function hands()
        local p = ped()
        if not p then return nil end
        local x, y, z = 0, 0, 0
        for _, name in ipairs({ Port.POLE.right, Port.POLE.left }) do
            local i = call("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,i32->i32", p, i32(name))
            if type(i) ~= "number" or i < 0 then return nil end
            local a, b, c = call("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", p, i)
            if type(a) ~= "number" then return nil end
            x, y, z = x + a / 2, y + b / 2, z + c / 2
        end
        return x, y, z
    end
    local function aim()
        local q, E = eye, Port.EYE
        local x, y, z = q.x + math.sin(q.turn) * q.far, q.y - math.cos(q.turn) * q.far, q.z + E.up * q.far / E.far
        return view.view_pose(x, y, z, math.atan2(q.z + E.over - z, q.far), 0, math.atan2(q.x - x, q.y - y) * -1)
    end
    function P.watch(h)
        if eye then return true end
        if not view or not view.view_lock or not P.ray then return false end
        local E = Port.EYE
        local x, y, z = hands()
        if not x then return false end
        local best, room = nil, E.near
        for _, side in ipairs(E.sides) do
            local a = h + side
            local dx, dy = math.sin(a), -math.cos(a)
            local hx, hy, hz = P.ray(x, y, z + E.over, x + dx * (E.far + 0.3), y + dy * (E.far + 0.3), z + E.up)
            local far = type(hx) == "number" and math.sqrt((hx - x) ^ 2 + (hy - y) ^ 2 + (hz - z - E.over) ^ 2) - 0.3 or E.far
            if far > room + 0.2 then best, room = a, math.min(far, E.far) end
        end
        if not best or view.view_lock({ fov = E.fov, focus = room }) ~= true then return false end
        eye = { x = x, y = y, z = z, turn = best, far = room, h = h }
        aim()
        return true
    end
    -- Every tick. It follows his hands when they go elsewhere, not the strokes he makes.
    function P.watching(dt)
        if not eye then return false end
        view.view_hold(dt)
        local x, y, z = hands()
        if not x then return true end
        local d = math.sqrt((x - eye.x) ^ 2 + (y - eye.y) ^ 2 + (z - eye.z) ^ 2)
        if d > Port.EYE.loose then eye.goes = true elseif d < 0.08 then eye.goes = nil end
        if eye.goes then
            local k = math.min(1, dt * Port.EYE.speed)
            eye.x, eye.y, eye.z = eye.x + (x - eye.x) * k, eye.y + (y - eye.y) * k, eye.z + (z - eye.z) * k
            aim()
        end
        return true
    end
    -- The screen is the game's again, its camera behind him: the mouse has turned it anywhere meanwhile. False, or an error: not yet, it is
    -- asked for again (vcl_handwork, _blind). So the view is only forgotten once it is given back.
    function P.unwatch()
        if not eye then return true end
        if not N.available() then return false end
        view.view_unlock()
        eye = nil
        if view.cut then pcall(view.cut, 0, -0.15) end
        return true
    end
    local E, BACK = { 69 }, { 8 }
    function P.pressed() return key("just_pressed", E) or pad("pad_just_pressed", "Y") end
    function P.cancel() return key("just_pressed", BACK) or pad("pad_just_pressed", "B") end
    function P.moving()
        if key("is_down", Port.MOVE_KEYS) or pad("pad_is_down", "A") then return true end
        local input = vise.input or {}
        if not input.pad_axis then return false end
        return math.abs(tonumber(input.pad_axis("LX")) or 0) > Port.STICK or math.abs(tonumber(input.pad_axis("LY")) or 0) > Port.STICK
    end
    return P
end

return Port
