-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL people port: the only calls to the game of vcl_people.
--
-- Signatures: the 1.0.2.1 tables of VISE (docs/natives-verified, re-shards, re-deep) and its cookbook.
--   seen working in game by VCL     where, near a point, mission entity + DELETE_PED, scenarios of the player, ray, hour
--   called in game by VISE's notes  _CREATE_PED / _CREATE_VEHICLE, visible + alpha, SET_PED_INTO_VEHICLE, the driving
--                                   and braking tasks, TASK_STAND_STILL, CLEAR_PED_TASKS_IMMEDIATELY (out of a car)
--   read in the executable only     TASK_GO_TO_ENTITY, TASK_COMBAT_PED, TASK_FLEE_PED, TASK_TURN_PED_TO_FACE_ENTITY,
--                                   TASK_WANDER_STANDARD, weapons
-- Never TASK_START_SCENARIO_IN_PLACE without _HASH (crashes the game) nor TASK_FOLLOW_NAV_MESH_TO_COORD (its block of
-- values is only partly known).
-- A person or a car is only acted upon while its handle still names the model it was made with: a handle the game gave
-- to somebody else is nobody of ours. Functions raise when the game refuses a call: vcl_people deals with it.
-- Common subset of Luau and Lua 5.1.

local Nearby = require("vcl_nearby")
local Port = {}

Port.PISTOL = 0x5875B5DC        -- the plain pistol of VISE's weapon catalog
Port.AIM = 15                   -- out of 100: he frightens more than he hits
Port.NEAR_KINDS = { ped = { 1, 3 }, car = { 2 } }

-- "0x4BEC..." whatever the case and the zeros in front.
local function key(v)
    if type(v) ~= "string" then return nil end
    return (v:lower():gsub("^0x", ""):gsub("^0+", ""))
end
function Port.hash(model) return model:find("^0x") and model or vise.mm3_64(model) end

-- opts.ray(ax, ay, az, bx, by, bz) -> x, y, z of the first thing hit or nil (Ports.travel().ray)
function Port.new(opts)
    local N = vise.native
    local W = { ray = opts.ray }
    local function call(name, sig, ...) return N.call(name, sig, ...) end
    local function me()
        if not N.available() then return nil end
        local p = call("PLAYER::PLAYER_PED_ID", "->h")
        if not N.handle_valid(p) then return nil end
        return p
    end
    local function exists(e) return N.handle_valid(e) and call("ENTITY::DOES_ENTITY_EXIST", "h->b", e) == true end
    local hashes = {}
    local function hash(model)
        if not hashes[model] then hashes[model] = Port.hash(model) end
        return hashes[model]
    end
    local function is(e, model) return exists(e) and key(call("ENTITY::GET_ENTITY_MODEL", "h->u64", e)) == key(hash(model)) end
    -- Ours, still there: otherwise nothing is asked of the game.
    local function on(e, model, fn)
        if not N.available() or not is(e, model) then return false end
        fn()
        return true
    end

    function W.player()
        local p = me()
        if not p then return nil end
        local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", p, true)
        local dead = call("PED::IS_PED_DEAD_OR_DYING", "h,b->b", p, true) == true
        local vehicle = call("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", p, false, false, false) == true
        return { x = x, y = y, z = z, h = call("ENTITY::GET_ENTITY_HEADING", "h->f32", p), dead = dead, vehicle = vehicle,
            well = not dead and not vehicle and call("PED::IS_PED_RAGDOLL", "h->b", p) ~= true }
    end
    -- Why nobody of ours should be there now: a word, or nil. word, true: only that it cannot be told whether a mission runs.
    function W.blocked()
        if not N.available() then return "no game" end
        if call("ANIMSCENE::_IS_CUTSCENE_PLAYING", "->b") == true then return "cutscene" end
        if call("STREAMING::IS_PLAYER_SWITCH_IN_PROGRESS", "->b") == true then return "switch" end
        if call("CAMERA::IS_SCREEN_FADED_OUT", "->b") == true then return "faded" end
        local p = me()
        if p and call("PLAYER::IS_PLAYER_BEING_ARRESTED", "h,b->b", p, true) == true then return "arrest" end
        local ok, on_mission = pcall(call, "VISE::_IS_MISSION_ACTIVE", "->b")
        if not ok or type(on_mission) ~= "boolean" then return "mission unknown", true end
        return on_mission and "mission" or nil
    end
    function W.hour() return call("CLOCK::GET_CLOCK_HOURS", "->i32") + call("CLOCK::GET_CLOCK_MINUTES", "->i32") / 60 end
    -- Milliseconds since the game started; nil while it cannot be asked.
    function W.now()
        if not N.available() then return nil end
        return call("MISC::GET_GAME_TIMER", "->i32")
    end
    function W.pressed()
        local input = vise.input or {}
        if input.just_pressed and input.just_pressed(69) == true then return true end
        return require("vcl_pad").read(input, "pad_just_pressed", "Y")
    end

    -- Making and finding ------------------------------------------------------------------------------------------
    function W.model(name, kind)
        local h = hash(name)
        return call("STREAMING::IS_MODEL_VALID", "u64->b", h) == true
            and call(kind == "car" and "STREAMING::IS_MODEL_A_VEHICLE" or "STREAMING::IS_MODEL_A_PED", "u64->b", h) == true
    end
    function W.load(model)
        if call("STREAMING::HAS_MODEL_LOADED", "u64->b", hash(model)) == true then return true end
        call("STREAMING::REQUEST_MODEL", "u64->", hash(model))
        return false
    end
    function W.release(model) call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", hash(model)) end
    -- true: the game took the request (it gives no handle). heading in radians.
    function W.ask(kind, model, x, y, z, h)
        return call(kind == "car" and "VISE::_CREATE_VEHICLE" or "VISE::_CREATE_PED", "u64,v3,f32->i32", hash(model), x, y, z, h) == 1
    end
    local told
    function W.find(kind, model, x, y, z, r)
        local out, seen = {}, {}
        if not N.available() then return out end
        local mine, listed = me(), 0
        for _, k in ipairs(Port.NEAR_KINDS[kind]) do
            listed = listed + (Nearby.each(call, N.handle_valid, k, x, y, z, r, 200, function(e)
                if seen[e] or e == mine then return end
                seen[e] = true
                local right = call(kind == "car" and "ENTITY::IS_ENTITY_A_VEHICLE" or "ENTITY::IS_ENTITY_A_PED", "h->b", e) == true
                if right and (kind == "car" or call("PED::IS_PED_A_PLAYER", "h->b", e) ~= true) and is(e, model) then
                    local ex, ey, ez = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", e, true)
                    out[#out + 1] = { handle = e, x = ex, y = ey, z = ez,
                        hidden = call("ENTITY::IS_ENTITY_VISIBLE", "h->b", e) == false }
                end
            end) or 0)
        end
        -- The game gives no list any more: one name at least, the nearest (the call of VISE's own npc_director).
        if #out == 0 and kind == "ped" and listed == 0 then
            if not told then
                told = true
                if opts.log then opts.log("VCL|PEOPLE|NO_LIST|the nearest one is asked for instead") end
            end
            local b = buffer.create(16)
            if call("PED::GET_CLOSEST_PED", "v3,f32,b,b,buf,b,b,b,b->b", x, y, z, r, true, true, b, false, false, false, false) == true then
                local e = buffer.readstring(b, 0, 16)
                if N.handle_valid(e) and e ~= mine and call("PED::IS_PED_A_PLAYER", "h->b", e) ~= true and is(e, model) then
                    local ex, ey, ez = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", e, true)
                    out[1] = { handle = e, x = ex, y = ey, z = ez, hidden = call("ENTITY::IS_ENTITY_VISIBLE", "h->b", e) == false }
                end
            end
        end
        return out
    end
    -- How many more people the game can hold, for the log ; nil when it does not tell.
    function W.room() return call("PED::_GET_NUM_FREE_SLOTS_IN_PED_POOL", "->u32") end
    -- To the place he was asked for.
    function W.bring(e, model, x, y, z, h)
        return on(e, model, function()
            call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", e, x, y, z, false, false, false, 0)
            call("ENTITY::SET_ENTITY_HEADING", "h,f32->", e, h)
        end)
    end
    -- x, y, z, heading ; false when he is not there any more ; nil when the game cannot be asked.
    function W.where(e, model)
        if not N.available() then return nil end
        if not is(e, model) then return false end
        local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", e, true)
        return x, y, z, call("ENTITY::GET_ENTITY_HEADING", "h->f32", e)
    end
    -- He comes unseen and belongs to nobody: ours, shown, and minding his own business (a shot does not make him run
    -- through a room where he cannot find his way).
    function W.dress(kind, e, model)
        return on(e, model, function()
            call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", e, true, true)
            call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", e, true)
            call("ENTITY::SET_ENTITY_ALPHA", "h,i32,b->", e, 255, false)
            if kind == "ped" then
                call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", e, true)
                call("PED::SET_PED_KEEP_TASK", "h,b->", e, true)
            end
        end)
    end
    -- false when the game refused; the next look tells whether he is really gone.
    function W.remove(kind, e, model)
        return on(e, model, function()
            call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", e, true, true)
            local b = buffer.create(16)
            buffer.writestring(b, 0, e, 16)
            call(kind == "car" and "ENTITY::DELETE_ENTITY" or "PED::DELETE_PED", "buf->", b)
        end)
    end
    -- A handle as text, for the note on disk, and back.
    function W.tell(e) return (e:gsub(".", function(c) return string.format("%02x", c:byte()) end)) end
    function W.from(text)
        if type(text) ~= "string" or #text ~= 32 or not text:match("^%x+$") then return nil end
        return (text:gsub("%x%x", function(p) return string.char(tonumber(p, 16)) end))
    end
    function W.health(e, model)
        if not N.available() or not is(e, model) then return nil end
        if call("PED::IS_PED_DEAD_OR_DYING", "h,b->b", e, true) == true then return 0 end
        return math.max(1, call("ENTITY::GET_ENTITY_HEALTH", "h->i32", e) or 1)     -- 0 is for the dead only
    end

    -- What he does ------------------------------------------------------------------------------------------------
    -- At a seat or a bed: z is the height of the seat (measured in game on the player).
    function W.pose_at(e, model, name, x, y, z, h)
        return on(e, model, function()
            call("TASK::TASK_START_SCENARIO_AT_POSITION", "h,u32,v3,f32,i32,b,b,i32,f32,b->", e, vise.joaat(name), x, y, z, h, -1, true, true, 0, -1, false)
        end)
    end
    function W.pose(e, model, name, h)
        return on(e, model, function()
            call("TASK::TASK_START_SCENARIO_IN_PLACE_HASH", "h,u32,i32,b,u32,f32,b->", e, vise.joaat(name), -1, true, 0, h, false)
        end)
    end
    function W.posing(e, model, name)
        return is(e, model) and (call("PED::IS_PED_USING_SCENARIO_HASH", "h,u32->b", e, vise.joaat(name)) == true)
    end
    function W.still(e, model) return on(e, model, function() call("TASK::TASK_STAND_STILL", "h,i32->", e, -1) end) end
    function W.face(e, model)
        local p = me()
        return p ~= nil and on(e, model, function()
            call("TASK::TASK_TURN_PED_TO_FACE_ENTITY", "h,h,i32,f32,f32,f32->", e, p, 2500, 0, 0, 0)
        end)
    end
    function W.go(e, model, stop, run)
        local p = me()
        return p ~= nil and on(e, model, function() call("TASK::TASK_GO_TO_ENTITY", "h,h,i32,f32,f32->", e, p, -1, stop, run and 2 or 1) end)
    end
    -- Walks away, or runs from the player.
    function W.leave(e, model, run)
        local p = me()
        return p ~= nil and on(e, model, function()
            if run then
                call("TASK::TASK_FLEE_PED", "h,h,i32,u64->", e, p, 0, "0x0000000000000000")
            else
                call("TASK::TASK_WANDER_STANDARD", "h,f32,i32->", e, 0, 0)
            end
        end)
    end
    -- Bare hands, but for the one who is armed.
    function W.hostile(e, model, armed)
        return on(e, model, function()
            for class = 1, 3 do call("WEAPON::_REMOVE_ALL_PED_WEAPONS_OF_CATEGORY", "h,i32,u32->", e, class, 0) end
            if armed then
                call("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32->i32", e, Port.PISTOL, 1)
                call("PED::SET_PED_ACCURACY", "h,i32->", e, Port.AIM)
            end
            call("WEAPON::SET_PED_DROPS_WEAPONS_WHEN_DEAD", "h,i32,b->", e, 0, false)
        end)
    end
    function W.fight(e, model)
        local p = me()
        return p ~= nil and on(e, model, function()
            if call("PED::IS_PED_IN_COMBAT", "h,h->b", e, p) ~= true then
                call("TASK::TASK_COMBAT_PED", "h,h,u32,i32,i32,i32->", e, p, 0, 16, 0, 0)
            end
        end)
    end

    -- The car of one who follows -------------------------------------------------------------------------------------
    function W.seat(e, model, car, car_model)
        return is(car, car_model) and on(e, model, function()
            call("PED::SET_PED_INTO_VEHICLE", "h,h,i32->", e, car, -1)
            call("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", car, true, true, false)
        end)
    end
    function W.out(e, model) return on(e, model, function() call("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", e, false, false) end) end
    function W.drive(e, model, car, car_model, x, y, z, speed)
        return is(car, car_model) and on(e, model, function()
            call("TASK::TASK_VEHICLE_DRIVE_STRAIGHT_TO_POINT", "h,h,v3,f32,f32,u32,b->", e, car, x, y, z, speed, 2, 0, false)
        end)
    end
    function W.brake(e, model, car, car_model)
        return is(car, car_model) and on(e, model, function()
            call("TASK::TASK_VEHICLE_TEMP_ACTION", "h,h,i32,i32->", e, car, 27, 1500)
        end)
    end
    -- Is the player in this car, or getting in?
    function W.aboard(car)
        local p = me()
        return p ~= nil and call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", p, false) == car
    end
    return W
end

return Port
