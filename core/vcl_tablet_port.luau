-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- The game side of the tablet: what vcl_tablet_view and vcl_tablet ask of the game. `view` is Ports.props(), whose
-- objects (the furniture's) and frozen view (the edit mode's) are used as they are.
--
-- Where each form comes from. Used by VCL or by the room builder before, and seen working in game: the objects
-- (Ports.props), FREEZE_ENTITY_POSITION "h,b->", SET_ENTITY_VISIBLE "h,b->" (on furniture; on the player: NOT yet
-- seen), GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS "h,v3->v3", GET_WORLD_POSITION_OF_ENTITY_BONE "h,i32->v3",
-- GET_SCREEN_COORD_FROM_WORLD_COORD "v3,buf,buf->b", IS_PED_DEAD_OR_DYING "h,b->b", IS_PED_RAGDOLL "h->b",
-- IS_PED_IN_ANY_VEHICLE "h,b,b,b->b", vise.anim.pose. Read in VISE's lists of forms for this build (docs/natives-
-- verified-1.0.2.1.md, docs/re-shards) and NOT yet seen in game: IS_ENTITY_VISIBLE "h->b", SET_PED_CAN_HEAD_IK
-- "h,b->", TASK_CLEAR_LOOK_AT "h->", _IS_CUTSCENE_PLAYING "->b", IS_PLAYER_SWITCH_IN_PROGRESS "->b",
-- IS_SCREEN_FADED_OUT "->b". Headings are radians.

local Port = {}

Port.MODEL = "prop_am_tablet_01a"       -- flat, 0.175 x 0.287 x 0.007 m, long side along its own y
Port.FIND = 0.8                         -- metres around the asked place where the new tablet is looked for
Port.OWN = 0.3                          -- metres around its kept place where a tablet left by a former run is ours
Port.HUD = "0xE51744387071BD00"         -- see P.cam_lock
Port.WARM = { 0.25, 2 }                 -- seconds between two looks at the model: while it is not loaded, once it is
Port.LATE = 20                          -- seconds a tablet that never came is still looked for, to be removed

function Port.new(view, opts)
    opts = opts or {}
    local N = vise.native
    local function call(name, sig, ...) return N.call(name, sig, ...) end
    local say = opts.log or function() end
    local obj, asked, old, late = nil, nil, nil, {}
    local sxb, syb = nil, nil
    local held, hidden, calmed, posed = nil, nil, nil, nil      -- the very character each thing was done to
    local function ped()
        if not N.available() then return nil end
        local p = call("PLAYER::PLAYER_PED_ID", "->h")
        if not N.handle_valid(p) then return nil end
        return p
    end
    local function poses()
        local a = vise.anim and vise.anim.pose
        if a and a.is_available and a.is_available() == true then return a end
        return nil
    end
    -- Whether a character is still in the game: what was done to one that is gone needs no undoing.
    -- nil while the game cannot be asked.
    local function alive(p)
        if not N.available() then return nil end
        return N.handle_valid(p) and call("ENTITY::DOES_ENTITY_EXIST", "h->b", p) == true
    end
    -- Undoes one thing on the character it was done to. True once done, or once he is gone.
    local function undo(p, fn)
        local there = alive(p)
        if there == nil then return false end
        if there then fn(p) end
        return true
    end
    local P = {}
    -- Whether the app may hold the player and show a tablet now, and why not.
    function P.usable()
        if type(buffer) ~= "table" then return false, "no buffer" end
        local p = ped()
        if not p then return false, "no player" end
        local s = P.signs()
        for _, name in ipairs({ "dead", "vehicle", "tumbling" }) do
            if s[name] then return false, name end
        end
        return true
    end
    function P.hands_usable() return poses() ~= nil end

    -- The player.
    function P.body()
        local p = ped()
        if not p then return nil end
        local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", p, true)
        local ok, h = pcall(call, "ENTITY::GET_ENTITY_HEADING", "h->f32", p)
        return x, y, z, ok and type(h) == "number" and h or 0
    end
    P.frame = P.body
    function P.who()
        local p = ped()
        if not p then return nil end
        return p, tostring(call("ENTITY::GET_ENTITY_MODEL", "h->u64", p))
    end
    function P.signs()
        local p = ped()
        local function yes(name, sig, ...)
            local ok, v = pcall(call, name, sig, ...)
            return ok and v == true
        end
        return {
            dead = p ~= nil and yes("PED::IS_PED_DEAD_OR_DYING", "h,b->b", p, true),
            vehicle = p ~= nil and yes("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", p, false, false, false),
            tumbling = p ~= nil and yes("PED::IS_PED_RAGDOLL", "h->b", p),
            cutscene = yes("ANIMSCENE::_IS_CUTSCENE_PLAYING", "->b"),
            switch = yes("STREAMING::IS_PLAYER_SWITCH_IN_PROGRESS", "->b"),
            faded = yes("CAMERA::IS_SCREEN_FADED_OUT", "->b"),
        }
    end
    function P.hold(on)
        if on then
            local p = ped()
            if not p then return false end
            held = p
            call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", p, true)
            return true
        end
        if held and not undo(held, function(p) call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", p, false) end) then return false end
        held = nil
        return true
    end
    -- Drawn or not. A character the game was already hiding is left hidden at the end.
    function P.show(on)
        if not on then
            local p = hidden or ped()
            if not p then return false end
            if not hidden then
                local ok, seen = pcall(call, "ENTITY::IS_ENTITY_VISIBLE", "h->b", p)
                P.was_hidden = ok and seen == false
                hidden = p
            end
            call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", p, false)
            return true
        end
        if hidden and not undo(hidden, function(p)
            if not P.was_hidden then call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", p, true) end
        end) then return false end
        hidden = nil
        return true
    end
    -- The head no longer turns after what the character notices. The game tells no script what it was: on is its
    -- usual state, and what it is given back.
    function P.calm(on)
        if on then
            local p = ped()
            if not p then return false end
            calmed = p
            call("PED::SET_PED_CAN_HEAD_IK", "h,b->", p, false)
            call("TASK::TASK_CLEAR_LOOK_AT", "h->", p)
            return true
        end
        if calmed and not undo(calmed, function(p) call("PED::SET_PED_CAN_HEAD_IK", "h,b->", p, true) end) then return false end
        calmed = nil
        return true
    end
    P.ray = view.ray

    -- The tablet.
    local function find(x, y, z) return view.find(Port.MODEL, x, y, z, Port.FIND) end
    function P.make(x, y, z)
        if not view.valid(Port.MODEL) then return false end
        old = find(x, y, z)             -- one that lies there already is the game's own: never touched
        if not view.request(Port.MODEL, x, y, z) then return false end
        asked, obj = { x = x, y = y, z = z }, nil
        return true
    end
    -- The model is loaded before the app is opened for the first time: read from the disk only then, it once took the
    -- game more than the time the view waits (28 Dec 2026), and the app came flat on the screen after three seconds.
    -- True once it is loaded. It is looked at again now and then: the game may drop it.
    local warm = { wait = 0 }
    function P.warm(dt)
        if warm.off then return false end
        warm.wait = warm.wait - dt
        if warm.wait > 0 then return warm.ready == true end
        warm.wait = Port.WARM[1]
        if not ped() then return false end
        if warm.valid == nil then warm.valid = view.valid(Port.MODEL) end
        if not warm.valid then warm.off = true return false end
        local loaded = view.loaded(Port.MODEL)
        if loaded and not warm.ready then say("VCL|TABLET|MODEL|loaded") end
        warm.ready = loaded
        if loaded then warm.wait = Port.WARM[2] end
        return loaded
    end
    -- One lay there before ours was asked for: after a reload the two could not be told apart.
    function P.crowded() return old ~= nil end
    function P.made()
        if obj then return true end
        if not asked then return false end
        local e = find(asked.x, asked.y, asked.z)
        if not e or e == old then return false end
        obj, asked = e, nil
        view.solid(e, false)            -- it must not push the character
        view.freeze(e, true)
        return true
    end
    function P.place(x, y, z, heading, pitch)
        if obj then view.place(obj, x, y, z, heading, pitch, 0) end
    end
    function P.there() return obj ~= nil and view.exists(obj) end
    function P.remove()
        if asked then                   -- still on its way: removed when it comes (sweep)
            late[#late + 1] = { x = asked.x, y = asked.y, z = asked.z, old = old, left = Port.LATE, wait = 0 }
            asked = nil
        end
        if not obj then return true end
        if not N.available() then return false end
        if view.exists(obj) then view.delete(obj) end
        if view.exists(obj) then return false end
        obj = nil
        return true
    end
    -- A tablet that came after the app was closed.
    function P.sweep(dt)
        for i = #late, 1, -1 do
            local l = late[i]
            l.left, l.wait = l.left - dt, l.wait - dt
            if l.left <= 0 then
                table.remove(late, i)
            elseif l.wait <= 0 then
                l.wait = 0.5
                local e = view.find(Port.MODEL, l.x, l.y, l.z, l.r or Port.FIND)
                if e and e ~= l.old then
                    say("VCL|TABLET|LATE|removed")
                    view.delete(e)
                    table.remove(late, i)
                end
            end
        end
    end
    function P.offset(x, y, z)
        if not obj then return nil end
        local ok, a, b, c = pcall(call, "ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", obj, x, y, z)
        if not ok or type(a) ~= "number" then return nil end
        return a, b, c
    end

    -- The skeleton (immersive).
    function P.bone(i)
        local p = ped()
        if not p then return nil end
        local ok, a, b, c = pcall(call, "ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", p, i)
        if not ok or type(a) ~= "number" then return nil end
        return a, b, c
    end
    function P.pose(rows)
        local p, a = ped(), poses()
        if not p or not a then return false end
        posed = p
        local ok, done, why = pcall(a.set_many, p, rows, { weight = 1 })
        if (not ok or done ~= true) and not P.said_pose then
            P.said_pose = true
            say("VCL|TABLET|pose refused|" .. tostring(ok and why or done))
        end
        return ok and done == true
    end
    function P.clear()
        if posed and not undo(posed, function(p)
            local a = poses()
            if a then a.clear(p) end
        end) then return false end
        posed = nil
        return true
    end

    -- The view.
    function P.cam_where()
        local x, y, z, pitch, yaw = view.camera()
        return x, y, z, pitch, yaw, view.fov()
    end
    -- The little map turns with the game's own camera, which the mouse still moves behind the tablet: it is put away as
    -- long as the tablet is looked at. (The form is the one of VISE's own helpers and of its photo mode.)
    -- Asked once, it changed nothing in game (27 Dec 2026): it is asked again at every frame while the tablet is up, in case the
    -- game sets it back each time. NOT yet seen working. No call with a known form is known for the compass.
    -- opts.hud (the trial game only): the switch of the whole HUD as well. VISE's notes for this build read it as such
    -- (0xE51744387071BD00 "b->": writes a global flag); a table of names calls the same hash PLAYER::_SET_IDENTITY_DISCOVERY_
    -- BLOCKED. Until it was seen, it stays out of the player's own game.
    local mapped, whole, told = false, false, false
    local function map(on) return (pcall(call, "MAP::_SET_SHOW_MINIMAP_OVERRIDE", "b->", on)) end
    local function hud(on) return (pcall(call, Port.HUD, "b->", on)) end
    local function hide()
        local okM = map(false)
        mapped = mapped or okM
        local okH = nil
        if opts.hud == true then
            okH = hud(false)
            whole = whole or okH
        end
        if not told then
            told = true
            say("VCL|TABLET|HUD|every frame|MAP::_SET_SHOW_MINIMAP_OVERRIDE(false)=" .. (okM and "called" or "refused")
                .. (okH ~= nil and ("|" .. Port.HUD .. "(false)=" .. (okH and "called" or "refused")) or ""))
        end
    end
    function P.cam_lock(fov)
        if view.view_lock({ fov = fov }) ~= true then return false end
        told = false
        hide()
        return true
    end
    P.cam_pose = view.view_pose
    P.cam_fov = view.view_field
    P.cam_near = view.view_near
    function P.cam_hold(dt)
        if N.available() then hide() end
        return view.view_hold(dt)
    end
    P.cam_ok = view.view_alive
    function P.cam_unlock()
        if not N.available() then return false end
        if mapped and map(true) then mapped = false end
        if whole and hud(true) then whole = false end
        view.view_unlock()
        return not mapped and not whole
    end
    P.cam_seen = view.view_seen
    function P.look()
        local h, p = view.rel()
        return h and { h = h, p = p } or nil
    end
    function P.look_back(l) return view.cut(l.h, l.p) end
    function P.aspect() return (view.screen()) end
    function P.project(x, y, z)
        if not sxb then sxb, syb = buffer.create(8), buffer.create(8) end
        local ok, on = pcall(call, "GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD", "v3,buf,buf->b", x, y, z, sxb, syb)
        if not ok or on == false then return nil end       -- false: the point is not on the screen
        return buffer.readf32(sxb, 0), buffer.readf32(syb, 0)
    end
    P.pixels = opts.pixels or function() return 1920, 1080 end
    P.mark = opts.mark or function() return true end

    -- A former run of the script that ended without its clean-up (mark: where the player was held). Gives the
    -- character back whole and removes the tablet left there. True once done.
    function P.recover(mark)
        local p = ped()
        if not p then return false end
        call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", p, true)
        call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", p, false)
        call("PED::SET_PED_CAN_HEAD_IK", "h,b->", p, true)
        map(true)
        if opts.hud == true then hud(true) end
        local a = poses()
        if a then pcall(a.clear, p) end
        -- Its tablet, by the very place it stood at (the model is in VCL's own catalogue: one on a desk nearby is the
        -- player's). One that was still on its way is looked for a while longer.
        local s = type(mark) == "table" and mark.tab or nil
        if type(s) == "table" and type(s[1]) == "number" then
            late[#late + 1] = { x = s[1], y = s[2], z = s[3], r = Port.OWN, left = Port.LATE, wait = 0 }
            P.sweep(0)
        end
        return true
    end
    return P
end

return Port
