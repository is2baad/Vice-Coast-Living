-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-FileCopyrightText: 2026 letilav0 (VISE)
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception AND MIT
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VISE ports for VCL Core: the game's bank and the save.
-- Validated in game on 2026-12-23 (bank and per-save storage). Written from the VISE 0.9.7 documentation (luau-cookbook,
-- "BuckMe through the game's own transactions" and "Data in the Player's Saves").

local Pack = require("vcl_pack")
local Nearby = require("vcl_nearby")
local Ports = {}

local function number(name, sig, ...)
    local ok, v = pcall(vise.native.call, name, sig, ...)
    if ok and type(v) == "number" then return v end
    return -1
end

-- TRIAL MODE: a simulated bank and a save of its own, for trying things without touching the player's money or
-- save games. It is switched on and off with the game closed (tools/vcl_trial.py), by a value VISE keeps for this
-- script ("vcl_trial": { on = true, balance = n, blocks = { [save name] = text } }). While it is on, NOTHING of
-- VCL reads or writes the save games or BuckMe: the homes owned in the real save are simply not seen.
local trial = nil
Ports.TRIAL_KEY = "vcl_trial"
Ports.TRIAL_BALANCE = 5000000
function Ports.trial() return trial end
-- Ports.kept: what keeps the value (VISE's storage for this script); the tests put a table of their own here.
Ports.kept = nil
local function kept() return Ports.kept or vise.storage end
function Ports.use_trial()
    trial = nil
    local s = kept()
    if not (s and s.get) then return nil end
    local ok, v = pcall(s.get, Ports.TRIAL_KEY)
    if ok and type(v) == "table" and v.on == true then
        if type(v.balance) ~= "number" or v.balance < 0 then v.balance = Ports.TRIAL_BALANCE end
        if type(v.blocks) ~= "table" then v.blocks = {} end
        if type(v.cap) ~= "number" or v.cap < 1 then v.cap = nil end
        trial = v
    end
    return trial
end
-- VISE keeps one file for this script and, when it cannot read it, answers "nothing" to every question and refuses
-- every write. VCL then cannot know whether trial mode is on: the real bank is left alone (seen on 26 Dec 2026).
Ports.ALIVE_KEY = "vcl_alive"
local blind = false
function Ports.check_kept()
    local s = kept()
    local ok, res = pcall(function() return s.set(Ports.ALIVE_KEY, 1) end)
    blind = not (ok and res ~= false and res ~= nil)
    return not blind
end
-- What must be kept shares one capped file with the copies made for VCL Studio: it comes first, and a copy comes back at the
-- next visit (seen in game, 27 Dec 2026: with ten large trial homes the furniture could no longer be saved).
-- VISE says no without an error (file full, or not writable). Returns true only when the value is kept.
function Ports.keep(key, value)
    local s = kept()
    if not (s and s.set) then return false end
    local ok, res = pcall(s.set, key, value)
    if ok and res ~= false then return true end
    local studio = trial and "vcl_studio_trial" or "vcl_studio"
    local got, box = pcall(s.get, studio)
    if not (got and type(box) == "table" and type(box.outbox) == "table" and next(box.outbox)) then return false end
    pcall(s.set, studio, { inbox = box.inbox, outbox = {} })
    ok, res = pcall(s.set, key, value)
    vise.log("VCL|KEPT|ROOM|copies for the Studio taken out|" .. key .. "|" .. tostring(ok and res ~= false))
    return ok and res ~= false
end
local function trial_write() return Ports.keep(Ports.TRIAL_KEY, trial) end

-- A story started again from the pause menu loads no save: VISE goes on giving what the story played before had, and VCL
-- cannot tell (nothing says it, up to VISE 1.1.0). VISE forgets it when a script asks, from a tick. A function that asks
-- (true, or false and why), or nil: this VISE cannot, or trial mode, whose save is not VISE's.
Ports.gameui = nil      -- (the tests put a table of their own here)
function Ports.new_story()
    local g = Ports.gameui or vise.gameui
    if trial or not (g and type(g.save_reset) == "function") then return nil end
    return function()
        local ok, gen, why = pcall(g.save_reset)
        if ok and type(gen) == "number" then return true end
        return false, tostring(ok and why or gen)
    end
end

-- BuckMe, through the game's own transactions. -1 = not now (inventory still loading,
-- or previous transaction not yet recorded).
function Ports.bank()
    if trial then
        return {
            trial = true,
            balance = function() return trial.balance end,
            room = function() return math.max(0, (trial.cap or 2000000000) - trial.balance) end,     -- cap: as BuckMe has one (tools/vcl_trial.py --cap)
            debit = function(n)
                if type(n) ~= "number" or n < 0 then return -1 end
                if n > trial.balance then return 0 end
                trial.balance = trial.balance - n
                if not trial_write() then
                    trial.balance = trial.balance + n
                    return -1
                end
                return n
            end,
            credit = function(n)
                if type(n) ~= "number" or n < 0 then return -1 end
                if trial.cap then n = math.min(n, math.max(0, trial.cap - trial.balance)) end
                trial.balance = trial.balance + n
                if not trial_write() then
                    trial.balance = trial.balance - n
                    return -1
                end
                return n
            end,
        }
    end
    return {
        balance = function() return number("VISE::_GET_BANK_BALANCE", "u32->i64", 0) end,
        room = function() return number("VISE::_BANK_ROOM", "->i64") end,
        debit = function(n) return blind and -1 or number("VISE::_BANK_DEBIT", "i64->i64", n) end,
        credit = function(n) return blind and -1 or number("VISE::_BANK_CREDIT", "i64->i64", n) end,
    }
end

-- Storage inside the player's saves (one 4096-byte block per save): loading an
-- older save gives the money back AND removes the property, together. Call from a tick.
local function block(name)
    if trial then
        return {
            kind = "trial",
            load = function() return 1, trial.blocks[name], nil end,
            save = function(_, text)
                local before = trial.blocks[name]
                trial.blocks[name] = text
                if trial_write() then return true end
                trial.blocks[name] = before
                return false
            end,
        }
    end
    local g = vise.gameui
    if g and g.save_get and g.save_set then
        return {
            kind = "save",
            load = function()
                local ok, gen, payload, err = pcall(g.save_get, name)
                if not ok or type(gen) ~= "number" then return nil, nil, "unavailable" end
                return gen, payload, err
            end,
            save = function(gen, text)
                local ok, res = pcall(g.save_set, name, gen, text)
                return ok and res ~= false and res ~= nil
            end,
        }
    end
    -- No fallback to vise.storage: that file is shared by all saves, so loading an
    -- older save would give the money back while keeping the property. Without per-save storage, VCL
    -- stays "not ready" and neither sells nor buys anything.
    return {
        kind = "none",
        load = function() return nil, nil, "unavailable" end,
        save = function() return false end,
    }
end
-- Ports.guard (optional): wraps every block of the save (vcl_compat). Set by the entry script before the first store.
Ports.guard = nil
function Ports.store(name)
    local store = block(name)
    return Ports.guard and Ports.guard(store) or store
end

-- The game world for vcl_doors: the player, the original doors, the people around.
-- Every command below was seen working in game on 2026-12-23 (Capri villa). Signatures come from the VISE SDK
-- (vise.d.luau) and from VISE's own libraries (npc_director for the removal of a person, game_ui for the waypoint).
-- Seen NOT working and therefore not used: OBJECT::_SET_DOOR_LOCK_STATE(door, 1) and MISC::CLEAR_AREA_OF_PEDS.
function Ports.world()
    local N = vise.native
    local function call(name, sig, ...) return N.call(name, sig, ...) end
    local function raw(id) return "0x" .. id end
    -- The entities of one kind (1 or 3: the game lists people under one of them, objects under 3) near a point.
    local function near(kind, x, y, z, r, cap)
        local out = {}
        if not N.available() then return out end
        Nearby.each(call, N.handle_valid, kind, x, y, z, r, cap, function(e) out[#out + 1] = e end)
        return out
    end
    local function ped()
        if not N.available() then return nil end
        local p = call("PLAYER::PLAYER_PED_ID", "->h")
        if not N.handle_valid(p) then return nil end
        return p
    end
    local W = {}
    function W.player()
        local p = ped()
        if not p then return nil end
        local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", p, true)
        return { x = x, y = y, z = z }
    end
    function W.doors(x, y, z, r)
        local out, seen = {}, {}
        for _, e in ipairs(near(3, x, y, z, r, 800)) do
            if call("ENTITY::IS_ENTITY_AN_OBJECT", "h->b", e) == true and call("OBJECT::_IS_PROP_A_DOOR", "h->b", e) == true then
                local id = call("OBJECT::_GET_DOOR_FROM_ENTITY", "h->u64", e)
                if type(id) == "string" and not seen[id] then
                    seen[id] = true
                    local dx, dy, dz = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", e, true)
                    out[#out + 1] = { id = id, x = dx, y = dy, z = dz }
                end
            end
        end
        return out
    end
    function W.is_locked(id) return call("OBJECT::_IS_LOCKED_DOOR", "u64->b", raw(id)) == true end
    function W.close(id) call("OBJECT::_SET_DOOR_OPEN_RATIO", "u64,f32,b,i32->", raw(id), 0, false, 1) end
    -- Flags request: mask 1, value 1 locks; mask 1, value 0 unlocks.
    function W.lock(id)
        W.close(id)
        call("OBJECT::_REQUEST_SET_DOOR_FLAGS", "u64,b,i32,i32,i32->", raw(id), true, 1, 1, 0)
    end
    function W.unlock(id) call("OBJECT::_REQUEST_SET_DOOR_FLAGS", "u64,b,i32,i32,i32->", raw(id), true, 1, 0, 0) end
    function W.open(id)
        W.unlock(id)
        call("OBJECT::_SET_DOOR_OPEN_RATIO", "u64,f32,b,i32->", raw(id), 1, false, 1)
    end
    -- Everyone near a point except the player.
    function W.people(x, y, z, r)
        local out, seen = {}, {}
        local me = ped()
        local mine = me and W.player()
        for _, kind in ipairs({ 1, 3 }) do
            for _, e in ipairs(near(kind, x, y, z, r, 400)) do
                if not seen[e] and e ~= me and call("ENTITY::IS_ENTITY_A_PED", "h->b", e) == true
                    and call("PED::IS_PED_A_PLAYER", "h->b", e) ~= true then
                    seen[e] = true
                    local px, py, pz = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", e, true)
                    local self_ = mine and (px - mine.x) ^ 2 + (py - mine.y) ^ 2 + (pz - mine.z) ^ 2 < 0.25
                    if not self_ then out[#out + 1] = { handle = e, x = px, y = py, z = pz } end
                end
            end
        end
        return out
    end
    function W.remove(handle)
        if type(buffer) ~= "table" then return false end
        pcall(call, "ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", handle, true, true)
        local b = buffer.create(16)
        buffer.writestring(b, 0, handle, 16)
        local ok = pcall(call, "PED::DELETE_PED", "buf->", b)
        if not ok then
            local b2 = buffer.create(16)
            buffer.writestring(b2, 0, handle, 16)
            ok = pcall(call, "ENTITY::DELETE_ENTITY", "buf->", b2)
        end
        return ok
    end
    -- Puts the player's map waypoint (and the route to it) on a point.
    function W.waypoint(x, y, z)
        if not N.available() then return false end
        return (pcall(call, "HUD::_SET_NEW_WAYPOINT_AT_COORD", "f32,f32,f32,i32->", x, y, z, 0))
    end
    -- Takes away the blurred look the side menu puts on the world (ui_kit_game: HUD_PauseMenu), so that a color can be judged on the car.
    -- The menu puts it back by itself the next time it is opened.
    function W.sharp()
        return (pcall(call, "GRAPHICS::_STOP_ANIMPOSTFX_STACKHASH", "u32->", 0xF4089660))
    end
    return W
end

-- The game map for vcl_map, through VISE's game_ui library (docs: game-ui-framework, ui/map).
-- NOT VALIDATED IN GAME yet. The icon uses the game's own safehouse style. A free-text name needs VISE's native
-- text hook; without it the icon is still placed, without a name.
function Ports.map()
    local ok, G = pcall(require, "game_ui")
    if not ok or type(G) ~= "table" or type(G.blip) ~= "function" then
        return {
            add = function() return nil, "game_ui library missing" end,
            remove = function() return false end,
            update = function() end,
        }
    end
    local SAFEHOUSE = 0xFA79D23F     -- BLIP_STYLE_SAFEHOUSE
    return {
        add = function(x, y, z, opts)
            opts = opts or {}
            local id, err = G.blip({ coords = { x = x, y = y, z = z }, style = SAFEHOUSE, scale = opts.scale, text = opts.text })
            if not id and opts.text then
                local first = err
                id, err = G.blip({ coords = { x = x, y = y, z = z }, style = SAFEHOUSE, scale = opts.scale })
                if id then vise.log("VCL|MAP|NO_NAME|" .. tostring(first)) end
            end
            return id, err
        end,
        remove = function(id) return G.remove_blip(id) end,
        update = function() G.update() end,
    }
end

-- The game world for VCL Interiors (vcl_furniture_runtime and vcl_placement): objects, camera, ray.
-- Every command and signature below is the one the first room builder already uses in the game (objects created,
-- found, moved, frozen and deleted at The Borough, 2026-12-21 to 23), EXCEPT the two marked "not tried in game":
-- they are documented by VISE but this project has never called them, so they are wrapped and optional.
-- Headings are in radians, as the game takes them here.
Ports.TAKE_OVER = true          -- an object the game refuses to delete is made ours, then deleted
function Ports.props()
    local N = vise.native
    local function call(name, sig, ...) return N.call(name, sig, ...) end
    local hashes = {}
    local function hash(model)
        local h = hashes[model]
        if not h then
            h = vise.mm3_64(model)
            hashes[model] = h
        end
        return h
    end
    local function ped()
        if not N.available() then return nil end
        local p = call("PLAYER::PLAYER_PED_ID", "->h")
        if not N.handle_valid(p) then return nil end
        return p
    end
    local W = {}
    function W.player()
        local p = ped()
        if not p then return nil end
        return call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", p, true)
    end
    function W.valid(model)
        local h = hash(model)
        return call("STREAMING::IS_MODEL_VALID", "u64->b", h) == true
            and call("STREAMING::_IS_THIS_MODEL_AN_OBJECT", "u64->b", h) == true
    end
    -- Whether the model of an object is in memory; asks the game for it when it is not. The same calls as for the
    -- people (vcl_people_port), where they were seen working in game.
    function W.loaded(model)
        local h = hash(model)
        if call("STREAMING::HAS_MODEL_LOADED", "u64->b", h) == true then return true end
        call("STREAMING::REQUEST_MODEL", "u64->", h)
        return false
    end
    -- Asks VISE for the object. No handle comes back: the object appears a moment later at this very spot.
    function W.request(model, x, y, z)
        return call("VISE::_CREATE_OBJECT", "u64,v3,b->i32", hash(model), x, y, z, false) == 1
    end
    local BOTH = { true, false }
    function W.find(model, x, y, z, radius)
        local h = hash(model)
        for _, flag in ipairs(BOTH) do
            local e = call("OBJECT::GET_CLOSEST_OBJECT_OF_TYPE", "v3,f32,u64,u64,b->h", x, y, z, radius, h, 0, flag)
            if e and N.handle_valid(e) and string.lower(tostring(call("ENTITY::GET_ENTITY_MODEL", "h->u64", e))) == string.lower(h) then
                return e
            end
        end
        return nil
    end
    -- Where an object stands now.
    function W.where(e)
        return call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", e, true)
    end
    -- pitch and roll (radians, optional): a panel laid flat, for instance. Seen working in game on 26 Dec 2026.
    function W.place(e, x, y, z, heading, pitch, roll)
        call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", e, x, y, z, false, false, false, 0)
        call("ENTITY::SET_ENTITY_HEADING", "h,f32->", e, heading)
        if pitch or roll then
            call("ENTITY::SET_ENTITY_ROTATION", "h,v3,i32,b->", e, pitch or 0, roll or 0, heading, 2, true)
            call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", e, x, y, z, false, false, false, 0)
        end
    end
    -- How strong a lamp of the game shines, and its colour (0-255). Seen working in game on 26 Dec 2026.
    function W.glow(e, intensity, r, g, b)
        call("GRAPHICS::_SET_LIGHTS_INTENSITY_FOR_ENTITY", "h,f32->", e, intensity)
        if r then call("GRAPHICS::_SET_LIGHTS_COLOR_FOR_ENTITY", "h,i32,i32,i32->", e, r, g, b) end
    end
    -- The line of the palette an object is painted with. Seen working in game on 27 Dec 2026 (the painted walls).
    function W.tint(e, line) call("OBJECT::SET_OBJECT_TINT_INDEX", "h,i32->", e, line) end
    function W.freeze(e, on)
        call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", e, on)
        if on then pcall(call, "ENTITY::SET_ENTITY_LOD_DIST", "h,i32->", e, 300) end
    end
    function W.solid(e, on) call("ENTITY::SET_ENTITY_COLLISION", "h,b,b->", e, on, on) end
    -- Drawn or not. An object that is not drawn still stops the player (measured in game on 26 Dec 2026).
    function W.show(e, on) call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", e, on) end
    function W.heading(e) return call("ENTITY::GET_ENTITY_HEADING", "h->f32", e) end
    -- Not tried in game: see-through preview. If the game refuses, the preview is simply opaque.
    function W.alpha(e, a)
        if a then
            pcall(call, "ENTITY::SET_ENTITY_ALPHA", "h,i32,b->", e, a, false)
        else
            pcall(call, "ENTITY::RESET_ENTITY_ALPHA", "h->", e)
        end
    end
    -- A light for this frame only: it must be drawn again every tick. The call and its form are the ones the first
    -- prototype used for its room lights. Not tried for furniture yet.
    function W.light(x, y, z, r, g, b, range, power)
        call("GRAPHICS::DRAW_LIGHT_WITH_RANGE", "v3,i32,i32,i32,f32,f32->", x, y, z, r, g, b, range, power)
    end
    function W.exists(e) return N.handle_valid(e) and call("ENTITY::DOES_ENTITY_EXIST", "h->b", e) == true end
    -- The objects the game lists near a point, read only: { model (the game's hash, as text), x, y, z, heading }.
    -- Same calls as the door and people scans. Furniture that is part of a building's model is not an object
    -- and is not listed; which of a home's own furniture the game lists is only known by looking (survey).
    local function listed(x, y, z, r, cap, only)
        local out = {}
        if not N.available() then return out end
        Nearby.each(call, N.handle_valid, 3, x, y, z, r, cap or 200, function(e)
            local ok2, model = pcall(call, "ENTITY::GET_ENTITY_MODEL", "h->u64", e)
            if ok2 and (only == nil or string.lower(tostring(model)) == only) then
                local ok, ex, ey, ez = pcall(call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", e, true)
                local ok3, heading = pcall(call, "ENTITY::GET_ENTITY_HEADING", "h->f32", e)
                if ok and type(ex) == "number" then
                    out[#out + 1] = { model = string.lower(tostring(model)), x = ex, y = ey, z = ez, heading = ok3 and tonumber(heading) or 0, e = e }
                end
            end
        end)
        return out
    end
    function W.objects(x, y, z, r, cap)
        local out = listed(x, y, z, r, cap)
        for _, o in ipairs(out) do o.e = nil end
        return out
    end
    -- Every object of this model within r metres (find only tells the nearest one).
    function W.same(model, x, y, z, r)
        local out, h = {}, string.lower(tostring(hash(model)))
        for _, o in ipairs(listed(x, y, z, r, 200, h)) do
            if o.model == h and math.sqrt((o.x - x) ^ 2 + (o.y - y) ^ 2 + (o.z - z) ^ 2) <= r then out[#out + 1] = o.e end
        end
        return out
    end
    function W.delete(e)
        if type(buffer) ~= "table" then return false end
        local b = buffer.fromstring(e)
        if not pcall(call, "OBJECT::DELETE_OBJECT", "buf->", b) then return false end
        -- The game empties the handle it is given when it takes the object away (VISE's notes on this call). Still full: it
        -- refused, the object belongs to another of its scripts. Then it is made ours first, as for the people. Not seen yet.
        if Ports.TAKE_OVER and buffer.len(b) == 16 and buffer.readstring(b, 0, 16) == e and W.exists(e) then
            W.keep(e)
            pcall(call, "OBJECT::DELETE_OBJECT", "buf->", buffer.fromstring(e))
        end
        return true
    end
    -- Ours, and no longer something the game may clear away when one of its scripts ends.
    function W.keep(e) return (pcall(call, "ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", e, true, true)) end
    -- The locked view of edit mode: a script camera of ours that stands still while the game's own camera keeps
    -- turning with the mouse (measured in game on 23 Dec 2026). nil when the view is free.
    local view = nil
    local function emit(name, payload)
        if vise and vise.events and vise.events.emit then pcall(vise.events.emit, name, payload) end
    end
    -- Camera position, pitch and yaw (radians): vectors derived from them.
    function W.camera()
        if view then return view.x, view.y, view.z, view.pitch, view.yaw end
        if not N.available() then return nil end
        -- The camera on screen, not the gameplay camera: another script may be showing a camera of its own (the
        -- room builder holds one inside the walls of The Borough), and the gameplay camera then sits elsewhere,
        -- looking elsewhere. Seen in game on 23 Dec 2026: the item aimed with the gameplay camera landed 8 m outside.
        local ok, x, y, z = pcall(call, "CAMERA::GET_FINAL_RENDERED_CAM_COORD", "->v3")
        local ok2, rx, _, rz = pcall(call, "CAMERA::GET_FINAL_RENDERED_CAM_ROT", "i32->v3", 2)
        if not ok or not ok2 or type(x) ~= "number" or type(rx) ~= "number" then
            x, y, z = call("CAMERA::GET_GAMEPLAY_CAM_COORD", "->v3")
            rx, _, rz = call("CAMERA::GET_GAMEPLAY_CAM_ROT", "i32->v3", 2)
        end
        if type(x) ~= "number" or type(rx) ~= "number" then return nil end
        -- The game gives these angles in radians (VISE cookbook: "never call math.rad() on their output"; the room
        -- builder's camera reads them so, seen in game). They were converted once more here until 23 Dec 2026,
        -- which left the aim almost flat and due north whatever the player looked at.
        return x, y, z, rx, rz
    end
    -- Pitch and yaw of the game's own camera (radians), whatever camera is on screen.
    function W.look()
        if not N.available() then return nil end
        local ok, rx, _, rz = pcall(call, "CAMERA::GET_GAMEPLAY_CAM_ROT", "i32->v3", 2)
        if not ok or type(rx) ~= "number" or type(rz) ~= "number" then return nil end
        return rx, rz
    end
    -- Screen width over height, and the vertical field of view of the camera on screen (radians).
    function W.screen()
        local ok, aspect = pcall(call, "GRAPHICS::GET_SCREEN_ASPECT_RATIO", "->f32")
        local ok2, fov = pcall(call, "CAMERA::GET_FINAL_RENDERED_CAM_FOV", "->f32")
        if not ok or type(aspect) ~= "number" or aspect < 1 or aspect > 4 then aspect = 16 / 9 end
        if view then fov = view.fov elseif not ok2 or type(fov) ~= "number" or fov < 15 or fov > 120 then fov = 50 end
        return aspect, math.rad(fov)
    end
    local VIEW_CAMERA = 26379945        -- DEFAULT_SCRIPTED_CAMERA, the one the room builder uses (seen in game)
    local RENDER = "b,b,i32,b,b,i32->"
    -- Freezes the view where it is. The room builder is told first, so that it lets go of its own camera.
    -- opts.focus (metres, optional): what the frozen camera focuses on. Without it a thing held close to the
    -- camera is blurred (seen in game on 24 Dec 2026: the phone, with the view frozen). The call is VISE's listed
    -- form for this build ("i32,f32->", low confidence): EXPERIMENTAL until the phone is seen sharp.
    -- The field of the camera on screen, in degrees.
    function W.fov()
        if view then return view.fov end
        local ok2, fov = pcall(call, "CAMERA::GET_FINAL_RENDERED_CAM_FOV", "->f32")
        if not ok2 or type(fov) ~= "number" or fov < 15 or fov > 120 then fov = 50 end
        return fov
    end
    function W.view_lock(opts)
        if view then return true end
        local x, y, z, pitch, yaw = W.camera()
        if not x then return false end
        local fov = W.fov()
        -- opts.fov (degrees, optional): the view's own field, fixed when it is made (the tablet's close view).
        if type(opts) == "table" and type(opts.fov) == "number" then fov = opts.fov end
        emit("vcl.view", { lock = true })
        local ok, cam = pcall(call, "CAMERA::CREATE_CAMERA_WITH_PARAMS", "u32,v3,v3,f32,b,i32->i32", VIEW_CAMERA, x, y, z, pitch, 0, yaw, fov, true, 2)
        if not ok or type(cam) ~= "number" or cam == 0 then
            emit("vcl.view", { lock = false })
            return false
        end
        pcall(call, "CAMERA::SET_CAM_ACTIVE", "i32,b->", cam, true)
        pcall(call, "CAMERA::RENDER_SCRIPT_CAMS", RENDER, true, false, 0, true, false, 0)
        if type(opts) == "table" and type(opts.focus) == "number" then
            pcall(call, "CAMERA::_SET_CAM_FOCUS_DISTANCE", "i32,f32->", cam, opts.focus)
        end
        view = { cam = cam, x = x, y = y, z = z, pitch = pitch, yaw = yaw, fov = fov, beat = 0 }
        return true
    end
    function W.view_set(pitch, yaw)
        if not view then return end
        view.pitch, view.yaw = pitch, yaw
        pcall(call, "CAMERA::SET_CAM_ROT", "i32,v3,i32,b->", view.cam, pitch, 0, yaw, 2, false)
    end
    -- Every tick while the view is locked: our camera stays the one on screen, the player stands still (his keys
    -- would walk him where the hidden camera looks), and the room builder hears that the lock still holds.
    local VIEW_BLOCK = { 0x4D8FB4C1, 0xFDA83190, 0x8FFC75D6, 0xD9D0E1C0, 0xDB096B85 }  -- move l/r, move u/d, sprint, jump, duck
    function W.view_hold(dt)
        if not view then return end
        pcall(call, "CAMERA::SET_CAM_ACTIVE", "i32,b->", view.cam, true)
        pcall(call, "CAMERA::RENDER_SCRIPT_CAMS", RENDER, true, false, 0, true, false, 0)
        for _, id in ipairs(VIEW_BLOCK) do
            pcall(call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, id, false)
        end
        view.beat = view.beat - (dt or 0)
        if view.beat <= 0 then
            view.beat = 0.5
            emit("vcl.view", { lock = true })
        end
    end
    -- Moves the frozen view (edit mode's free camera). The call form is the one in VISE's verified list for this
    -- build ("i32,v3,b->"), which the room builder's camera already uses in game.
    function W.view_move(x, y, z)
        if not view then return false end
        local ok = pcall(call, "CAMERA::SET_CAM_COORD", "i32,v3,b->", view.cam, x, y, z, false)
        if ok then view.x, view.y, view.z = x, y, z end
        return ok
    end
    -- The frozen view put somewhere whole: place, pitch, roll, yaw (radians). Same two calls as above; the roll
    -- is the second of the three angles (seen in game on 24 Dec 2026: the tablet's view, rolled by a degree or so).
    function W.view_pose(x, y, z, pitch, roll, yaw)
        if not view then return false end
        local ok = pcall(call, "CAMERA::SET_CAM_COORD", "i32,v3,b->", view.cam, x, y, z, false)
        local ok2 = pcall(call, "CAMERA::SET_CAM_ROT", "i32,v3,i32,b->", view.cam, pitch, roll, yaw, 2, false)
        if ok then view.x, view.y, view.z = x, y, z end
        if ok2 then view.pitch, view.yaw = pitch, yaw end
        return ok and ok2
    end
    -- The player's body kept where it stands while the view is away from it (edit mode), and let go afterwards.
    local held = false
    function W.player_hold(on)
        on = on == true
        if on == held then return true end
        local p = ped()
        if not p then return false end
        local ok = pcall(call, "ENTITY::FREEZE_ENTITY_POSITION", "h,b->", p, on)
        if ok then held = on end
        return ok
    end
    function W.view_unlock()
        if not view then return end
        pcall(call, "CAMERA::RENDER_SCRIPT_CAMS", RENDER, false, false, 0, true, false, 0)
        pcall(call, "CAMERA::SET_CAM_ACTIVE", "i32,b->", view.cam, false)
        pcall(call, "CAMERA::DESTROY_CAM", "i32,b->", view.cam, false)
        view = nil
        if held then W.player_hold(false) end       -- never left frozen behind a view that is gone
        emit("vcl.view", { lock = false })
    end
    -- The field of the frozen view, in degrees (call form of the room builder's camera, seen in game).
    function W.view_field(fov)
        if view and pcall(call, "CAMERA::SET_CAM_FOV", "i32,f32->", view.cam, fov) then view.fov = fov end
    end
    -- Nothing closer than this (metres) is drawn in the frozen view; nil: as it was. SET_CAM_NEAR_CLIP "i32,f32->" and
    -- GET_FINAL_RENDERED_CAM_NEAR_CLIP "->f32" are in VISE's list of forms for this build (docs/natives-verified-
    -- 1.0.2.1.md); NOT yet seen in game. Our camera is destroyed with what was set on it.
    function W.view_near(m)
        if not view then return false end
        if view.near == nil then
            local ok, v = pcall(call, "CAMERA::GET_FINAL_RENDERED_CAM_NEAR_CLIP", "->f32")
            view.near = ok and type(v) == "number" and v > 0 and v < 1 and v or 0.1
        end
        return (pcall(call, "CAMERA::SET_CAM_NEAR_CLIP", "i32,f32->", view.cam, m or view.near))
    end
    -- Whether our camera is still there. DOES_CAM_EXIST "i32->b" (VISE's cookbook).
    function W.view_alive()
        if not view then return false end
        local ok, yes = pcall(call, "CAMERA::DOES_CAM_EXIST", "i32->b", view.cam)
        return ok and yes == true
    end
    -- The picture really on the screen: place, pitch, roll, yaw (radians). Read from the game, never from what we set.
    function W.view_seen()
        local ok, x, y, z = pcall(call, "CAMERA::GET_FINAL_RENDERED_CAM_COORD", "->v3")
        local ok2, rx, ry, rz = pcall(call, "CAMERA::GET_FINAL_RENDERED_CAM_ROT", "i32->v3", 2)
        if not ok or not ok2 or type(x) ~= "number" or type(rx) ~= "number" then return nil end
        return x, y, z, rx, ry, rz
    end
    -- Gives the screen back to the game's own camera over some seconds. Our camera is only destroyed once it is over
    -- (W.view_tick), else the picture would jump.
    local leaving = nil
    function W.view_leave(seconds)
        if not view then return end
        if not seconds or seconds <= 0 then return W.view_unlock() end
        pcall(call, "CAMERA::RENDER_SCRIPT_CAMS", RENDER, false, true, math.floor(seconds * 1000), true, false, 0)
        leaving = { cam = view.cam, left = seconds + 0.1 }
        view = nil
        if held then W.player_hold(false) end
        emit("vcl.view", { lock = false })
    end
    function W.view_tick(dt)
        if not leaving then return end
        leaving.left = leaving.left - (dt or 0)
        if leaving.left > 0 then return end
        pcall(call, "CAMERA::SET_CAM_ACTIVE", "i32,b->", leaving.cam, false)
        pcall(call, "CAMERA::DESTROY_CAM", "i32,b->", leaving.cam, false)
        leaving = nil
    end
    -- Where the game's own camera looks, measured from behind the player: heading and pitch, in the game's units.
    function W.rel()
        local ok, h = pcall(call, "CAMERA::GET_GAMEPLAY_CAM_RELATIVE_HEADING", "->f32")
        local ok2, p = pcall(call, "CAMERA::GET_GAMEPLAY_CAM_RELATIVE_PITCH", "->f32")
        if not ok or not ok2 or type(h) ~= "number" or type(p) ~= "number" then return nil end
        return h, p
    end
    -- Puts the game's own camera at that heading and pitch at once (same units as W.rel).
    function W.cut(h, p)
        return (pcall(call, "CAMERA::_CUT_GAMEPLAY_CAM_TO_RELATIVE_HEADING_AND_PITCH", "f32,f32->", h, p))
    end
    -- Brings the game's own camera back level, keeping where it looks sideways. Seen working in game on 26 Dec 2026:
    -- edit mode stops asking after three tries without effect.
    function W.recenter()
        local ok, heading = pcall(call, "CAMERA::GET_GAMEPLAY_CAM_RELATIVE_HEADING", "->f32")
        if not ok or type(heading) ~= "number" then return false end
        return (pcall(call, "CAMERA::_CUT_GAMEPLAY_CAM_TO_RELATIVE_HEADING_AND_PITCH", "f32,f32->", heading, 0))
    end
    -- First thing hit between two points, the player ignored: x, y, z and the vertical part of the surface normal.
    function W.ray(ax, ay, az, bx, by, bz)
        local p = ped()
        if not p or type(buffer) ~= "table" then return nil end
        local id = call("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE", "v3,v3,i32,h,i32->i32", ax, ay, az, bx, by, bz, -1, p, 4)
        if not id or id == 0 then return nil end
        local hit, xyz, normal, entity = buffer.create(16), buffer.create(16), buffer.create(16), buffer.create(16)
        local code = call("SHAPETEST::GET_SHAPE_TEST_RESULT", "i32,buf,buf,buf,buf,b->i32", id, hit, xyz, normal, entity, false)
        if code ~= 2 or buffer.readi32(hit, 0) == 0 then return nil end
        return buffer.readf32(xyz, 0), buffer.readf32(xyz, 4), buffer.readf32(xyz, 8), buffer.readf32(normal, 8)
    end
    -- While placing: the game must not act on the editor's keys. The player still walks, runs, jumps and looks
    -- around. Hashes and call form are the ones VISE's own menu library (ui_kit_game, list BLOCK) switches off
    -- every tick while one of its menus is open; only the gameplay ones the editor's keys could trigger are taken.
    local EDIT_BLOCK = {
        0x07CE1E61, 0xF84FA74F, 0xB2F377E8, 0xE30CD707,     -- attack, aim, melee, reload
        0x4CF871D0, 0x0F39B3D4, 0x972F8D1E, 0xAC4BD4F1,     -- phone, radar mode, character wheel, weapon wheel
        0xF1301666, 0xB73BCA77, 0xF19BE385,                 -- headlight, context, context secondary
        0x9469BE68, 0xCEE12B50, 0xD0842EDF, 0xF78D7337,     -- draw weapon, special ability, next / previous weapon
        0xDE794E3E, 0xCEFD9220,                             -- cover, enter vehicle
    }
    function W.block()
        for _, id in ipairs(EDIT_BLOCK) do
            pcall(call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, id, false)
        end
    end
    return W
end

-- The game's phone, through VISE's phone bridge (libraries phone_app and game_ui, as VISE's own examples and
-- other installed mods use them). NOT yet seen in game for VCL.
function Ports.phone()
    local P = {}
    local okA, PhoneApp = pcall(require, "phone_app")
    local okG, GameUI = pcall(require, "game_ui")
    function P.register(opts)
        if not okA or type(PhoneApp) ~= "table" or not PhoneApp.register_home then return nil, "phone library missing" end
        return PhoneApp.register_home(opts)
    end
    function P.update()
        if okG and type(GameUI) == "table" and GameUI.update then GameUI.update() end
    end
    function P.dot(id, on)
        local phone = vise and vise.gameui and vise.gameui.phone
        if phone and phone.app_dot then return phone.app_dot(id, on == true) end
        return false
    end
    return P
end

-- The keys of the phone app, wherever it is drawn. Keyboard: arrows, Enter or Space, Backspace. Pad: the cross,
-- A, B. Tab takes or releases the mouse; the mouse buttons are named as VISE names them (seen working in the
-- edit mode). Returns down(button) and tapped(button): a press the game saw since the last tick, even when the
-- key is already up again (VISE: just_pressed).
-- Where the character is held (the tablet, VCL's own phone), the letters he walks with work the app too, on both
-- kinds of keyboard (W A S D, Z Q S D). Measured in game on 26 Dec 2026: the right arrow held 0.25 s opens the
-- game's change of character and the down arrow another menu of the game; 229 control actions switched off in
-- three groups, and the player's control taken away, change nothing; a short tap, and the letters, open nothing.
Ports.APP_KEYS = { up = { 38, 87, 90 }, down = { 40, 83 }, left = { 37, 65, 81 }, right = { 39, 68 },
    select = { 13, 32 }, back = { 8 }, pointer = { 9 } }
local function phone_keys(letters)
    local KEYS = { up = { 38 }, down = { 40 }, left = { 37 }, right = { 39 }, select = { 13, 32 }, back = { 8 },
        pointer = { 9 }, click = { "LMB" }, alt = { "RMB" } }
    if letters then for k, v in pairs(Ports.APP_KEYS) do KEYS[k] = v end end
    local PAD = { up = "DPAD_UP", down = "DPAD_DOWN", left = "DPAD_LEFT", right = "DPAD_RIGHT", select = "A", back = "B" }
    local function down(button)
        local input = vise and vise.input or {}
        for _, vk in ipairs(KEYS[button] or {}) do
            if input.is_down and input.is_down(vk) == true then return true end
        end
        return require("vcl_pad").read(input, "pad_is_down", PAD[button])
    end
    local function tapped(button)
        local input = vise and vise.input or {}
        for _, vk in ipairs(KEYS[button] or {}) do
            if input.just_pressed and input.just_pressed(vk) == true then return true end
        end
        return require("vcl_pad").read(input, "pad_just_pressed", PAD[button])
    end
    return down, tapped
end

-- The app on the glass of the phone in the character's hand: vcl_phone_glass. token() gives the id of our home tile,
-- used to tell VISE that the phone is ours while the app is on it.
function Ports.phone_screen(token)
    local okD, Draw = pcall(require, "ui_kit_draw")
    local down, tapped = phone_keys()
    return require("vcl_phone_glass").new({
        native = vise and vise.native, joaat = vise and vise.joaat, draw = okD and Draw or nil,
        log = vise and vise.log, down = down, tapped = tapped,
        overlay = function(on)
            local phone = vise and vise.gameui and vise.gameui.phone
            if phone and phone.overlay_set then return phone.overlay_set(token and token() or nil, on == true, "Vice Coast Living") end
            return false
        end,
    })
end

-- The player's own actions, switched off for this frame while the app is up: the keys and the mouse that work
-- the app must not also work the character. The list comes from VISE's ui_kit_game (MIT, Copyright (c) 2026 letilav0; see THIRD-PARTY-NOTICES.md), which switches it off while one
-- of its menus is open; the look of the camera is not in it (the pointer is that look).
-- Seen in game on 24 Dec 2026: the up arrow moved in the app AND took the game's phone out; the
-- clicks made the character aim and strike with the tablet in his hands, which threw it about.
local GAME_ACTIONS = {
    0x4CF871D0,                             -- phone
    0x0F39B3D4, 0x972F8D1E, 0xE8342FF2, 0x580C4473, 0xF1301666, 0xAC4BD4F1,   -- radar mode, character wheel, info, HUD, headlight, wheel menu
    0xD9D0E1C0, 0x8FFC75D6, 0xCEFD9220,     -- jump, sprint, enter vehicle
    0x07CE1E61, 0xF84FA74F, 0xB2F377E8, 0xE30CD707, 0xDE794E3E,               -- attack, aim, melee, reload, cover
    0xDB096B85, 0x06052D11, 0x7DCA9C75, 0xB73BCA77, 0xF19BE385,               -- duck, dive, talk, context, context secondary
    0x9469BE68, 0xCEE12B50, 0xD0842EDF, 0xF78D7337,                           -- draw weapon, special ability, next / previous weapon
    0x7F8D09B8, 0x9959A6F0, 0xF8982F00, 0xF63A17F9, 0x26A18F47, 0x09A92B8B,   -- next camera, look behind, lock-on and its options
    0xF6BB7378, 0x424BD2D2, 0xFEFAB9B4, 0x63A0D258, 0x65D24C98,               -- interact, vehicle exit, horn, handbrake
    0x22E0F7E7, 0x9785CE13, 0x889A626F,     -- radio, vehicle weapon
    0x4D8FB4C1, 0xFDA83190,                 -- move
}
Ports.GAME_ACTIONS = GAME_ACTIONS
-- Seen in game on 24 Dec 2026 : with the list above switched off, the right arrow still started the
-- game's change of character. Which action that is, is not known. The codes of the list above are the hash
-- (joaat) of the action names of the series ("INPUT_PHONE", "INPUT_JUMP"...: 29 of 32 checked by computation),
-- so the names below are tried: the first rows exist in the earlier games, the last four are GUESSES. A code the
-- game does not know does nothing. Each is read (PAD::IS_CONTROL_PRESSED "i32,u32->b", the form ui_kit_game
-- uses) when an arrow goes down, before it is switched off, and what fires is written to the journal.
local MAYBE = {
    { 0xD25EFDCD, "CELLPHONE_RIGHT" }, { 0x3ABBE990, "CELLPHONE_LEFT" }, { 0xD2EE3B1E, "CELLPHONE_UP" }, { 0x82196002, "CELLPHONE_DOWN" },
    { 0xDC264018, "CELLPHONE_SELECT" }, { 0xDD833287, "CELLPHONE_CANCEL" },
    { 0xEA9256B8, "SELECT_CHARACTER_MICHAEL" }, { 0x8E8B08CB, "SELECT_CHARACTER_FRANKLIN" }, { 0xB00CC093, "SELECT_CHARACTER_TREVOR" },
    { 0xDFB2B3B8, "SELECT_CHARACTER_MULTIPLAYER" }, { 0x73846677, "DETONATE" }, { 0xCC510E59, "INTERACTION_MENU" },
    { 0x159200B6, "SELECT_CHARACTER_JASON" }, { 0xFCA14582, "SELECT_CHARACTER_LUCIA" }, { 0x970EED9E, "SWITCH_CHARACTER" }, { 0x7444A036, "CHARACTER_SWITCH" },
}
local SEEN = {
    { 0x4CF871D0, "PHONE" }, { 0x972F8D1E, "CHARACTER_WHEEL" }, { 0xB73BCA77, "CONTEXT" }, { 0xF19BE385, "CONTEXT_SECONDARY" },
    { 0xF1301666, "VEH_HEADLIGHT" }, { 0x0F39B3D4, "radar mode" }, { 0xE8342FF2, "MULTIPLAYER_INFO" }, { 0x580C4473, "HUD_SPECIAL" },
    { 0xAC4BD4F1, "OPEN_WHEEL_MENU" }, { 0xCEE12B50, "SPECIAL_ABILITY" }, { 0x82A9B758, "SCRIPT_PAD_RIGHT" }, { 0xDEB34313, "FRONTEND_RIGHT" },
    { 0x65F9EC5B, "GAME_MENU_RIGHT" },
}
Ports.MAYBE_ACTIONS = MAYBE
local ARROWS = { { 37, "left" }, { 38, "up" }, { 39, "right" }, { 40, "down" } }
local arrowDown, told = {}, 0
local function probe()
    local input = vise.input
    if told >= 16 or not input or not input.is_down then return end
    for _, k in ipairs(ARROWS) do
        local down = input.is_down(k[1]) == true
        if down and not arrowDown[k[1]] then
            local fires = {}
            for _, list in ipairs({ SEEN, MAYBE }) do
                for _, row in ipairs(list) do
                    local ok, yes = pcall(vise.native.call, "PAD::IS_CONTROL_PRESSED", "i32,u32->b", 0, row[1])
                    if ok and yes == true then fires[#fires + 1] = row[2] end
                end
            end
            told = told + 1
            pcall(vise.log, "VCL|KEYS|" .. k[2] .. " arrow|game actions pressed: " .. (#fires > 0 and table.concat(fires, ", ") or "none seen (one we switch off never shows here)"))
        end
        arrowDown[k[1]] = down
    end
end
local MORE, HELD = nil, nil
local HELD_ACTIONS = { "PHONE", "FRONTEND_UP", "FRONTEND_DOWN", "FRONTEND_LEFT", "GAME_MENU_UP", "GAME_MENU_DOWN", "GAME_MENU_LEFT",
    "CELLPHONE_UP", "CELLPHONE_CAMERA_FOCUS_LOCK", "CELLPHONE_CAMERA_SELFIE", "CELLPHONE_CAMERA", "PHONE_CAMERA", "CAMERA", "QUICK_CAMERA",
    "SNAPMATIC", "SCRIPT_PAD_UP", "FRONTEND_AXIS_Y", "SELFIE", "PHONE_HOLD", "OPEN_CAMERA", "CELL_CAMERA", "PHOTO_MODE", "PHOTO_MODE_PC" }
-- Seen in game on 28 Dec 2026: the down arrow shows the health of the characters and the money behind the app. Measured on 27 Dec
-- 2026 (PAD::IS_CONTROL_PRESSED, groups 0 and 2, nothing switched off): down fires DROP_WEAPON and FRONTEND_DOWN, left CONTEXT_SECONDARY
-- and PLAYER_MENU, right CONTEXT, TALK, DETONATE and QUICK_USE_ITEM. DROP_WEAPON, PLAYER_MENU and QUICK_USE_ITEM were never switched
-- off, and most others in one group only. REVEAL_HUD is what this studio's game before this one calls it. The last argument, true, takes
-- with each the actions that share its key (VISE's docs/ui/kit.md): whichever shows the bars, it is on that key.
-- That the bars stay away is NOT yet seen in game (lab 01 of the 0.1.1).
local ARROW_ACTIONS = { "DROP_WEAPON", "REVEAL_HUD", "HUD_SPECIAL", "PLAYER_MENU", "QUICK_USE_ITEM", "CONTEXT", "CONTEXT_SECONDARY", "TALK", "DETONATE",
    "PHONE", "FRONTEND_UP", "FRONTEND_DOWN", "FRONTEND_LEFT", "FRONTEND_RIGHT" }
Ports.ARROW_ACTIONS = ARROW_ACTIONS
local ARROW = nil
local function no_arrow_action()
    if not ARROW then
        ARROW = {}
        for _, name in ipairs(ARROW_ACTIONS) do
            local ok, h = pcall(vise.joaat, "INPUT_" .. name)
            if ok and type(h) == "number" then ARROW[#ARROW + 1] = h < 0 and h + 4294967296 or h end
        end
    end
    for _, h in ipairs(ARROW) do
        for pad = 0, 2 do pcall(vise.native.call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", pad, h, true) end
    end
end
Ports.no_arrow_action = no_arrow_action
local function no_game_phone()
    pcall(probe)
    for _, id in ipairs(GAME_ACTIONS) do
        pcall(vise.native.call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, id, false)
    end
    for _, row in ipairs(MAYBE) do
        pcall(vise.native.call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, row[1], false)
    end
    -- Seen in game on 24 Dec 2026: the right arrow fires FRONTEND_RIGHT and GAME_MENU_RIGHT, and held long it
    -- offers the change of character. Both are switched off, in the player's and the frontend's groups (that
    -- this stops the offer is NOT yet seen in game).
    for _, id in ipairs({ 0xDEB34313, 0x65F9EC5B }) do
        for pad = 0, 2 do pcall(vise.native.call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", pad, id, false) end
    end
    -- Seen in game on 27 Dec 2026: the up arrow held for two seconds opened the camera of the game's phone over the
    -- app. With these switched off in the three groups it stays shut (tried with and without, same place). Which
    -- one of them does it is not known, so all are kept.
    if not HELD then
        HELD = {}
        for _, name in ipairs(HELD_ACTIONS) do
            local ok, h = pcall(vise.joaat, "INPUT_" .. name)
            if ok and type(h) == "number" then HELD[#HELD + 1] = h < 0 and h + 4294967296 or h end
        end
    end
    for _, h in ipairs(HELD) do
        for pad = 0, 2 do pcall(vise.native.call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", pad, h, false) end
    end
    -- The pause menu, the second attack buttons, the wheels. Names of the series, hashed as the ones above; which of
    -- them this game knows is NOT yet seen (a code it does not know does nothing). The look is left on purpose: it
    -- is the pointer, and it turns a view nobody sees.
    if not MORE then
        MORE = {}
        for _, name in ipairs({ "FRONTEND_PAUSE", "FRONTEND_PAUSE_ALTERNATE", "ATTACK2", "MELEE_ATTACK_LIGHT",
            "MELEE_ATTACK_HEAVY", "MELEE_ATTACK_ALTERNATE", "MELEE_BLOCK", "SELECT_WEAPON", "WEAPON_WHEEL_NEXT",
            "WEAPON_WHEEL_PREV", "ENTER", "PICKUP", "THROW_GRENADE" }) do
            local ok, h = pcall(vise.joaat, "INPUT_" .. name)
            if ok and type(h) == "number" then MORE[#MORE + 1] = h < 0 and h + 4294967296 or h end
        end
    end
    for i, h in ipairs(MORE) do
        for pad = 0, i <= 2 and 2 or 0 do
            pcall(vise.native.call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", pad, h, false)
        end
    end
    no_arrow_action()                       -- last: what was switched off above without its neighbours is asked again with them
end

-- VCL's own phone, drawn on the screen (vcl_phone_frame): the same app, where the mouse can be used. Nothing of
-- the game's phone is touched. Seen in game on 24 Dec 2026 (the tabs, by the keys and by the mouse).
function Ports.big_phone()
    local P = {}
    P.block = no_game_phone
    local okD, Draw = pcall(require, "ui_kit_draw")
    local okF, Frame = pcall(require, "vcl_phone_frame")
    local frame = (okD and okF) and Frame.new(Draw) or nil
    P.draw = frame and frame.draw or nil
    function P.find() return frame and "screen" or nil end
    function P.attach(_, w, h) return frame and { w = w, h = h } or nil end
    function P.detach() end
    function P.valid() return true end
    function P.paint(_, fn)
        frame.set(Draw.width(), Draw.height())
        frame.body()
        local ok, err = pcall(fn, Frame.canvas(Draw.height()))
        frame.done()
        if not ok then error(err) end
    end
    P.down, P.tapped = phone_keys(true)
    return P
end

-- What is held down now, keyboard, mouse and pad, as functions that say whether it still is. A key that closed
-- the app must not act in the game when the game gets its controls back.
local function held_now()
    local input, out = vise and vise.input or {}, {}
    local function note(fn, k)
        if fn and fn(k) == true then out[#out + 1] = function() return fn(k) == true end end
    end
    for _, b in ipairs({ "LMB", "RMB", "MMB" }) do note(input.is_down, b) end
    for vk = 8, 222 do note(input.is_down, vk) end
    for _, b in ipairs({ "A", "B", "X", "Y", "LB", "RB", "LT", "RT", "L3", "R3", "START", "BACK", "DPAD_UP", "DPAD_DOWN", "DPAD_LEFT", "DPAD_RIGHT" }) do
        note(input.pad_is_down, b)
    end
    return out
end

-- The app on a tablet (vcl_tablet_view: the fixed frame, the view, the character held, the clean-up; vcl_tablet:
-- the hands), with VCL's own phone on the screen whenever the tablet cannot be shown (in a vehicle, no room, a
-- library missing) and as the "overlay" mode.
-- view: Ports.props(), whose frozen view and objects the tablet uses. opts: mode() (the player's setting, see
-- View.MODES), prefs (what the arms' fit and the mark are kept in), log, game (the tablet's game side, given by
-- the tests in place of vcl_tablet_port).
-- An error or a failure puts the tablet away and the app goes on in the phone drawn on the screen (seen in game on
-- 24 Dec 2026: without this the tablet floated and the app was nowhere).
Ports.RELEASE_MAX = 2       -- seconds a key still down at the closing keeps the game's actions off, at most
Ports.RELEASE_MIN = 3       -- ticks they stay off at least, so that the game never sees the end of the press
Ports.DEAD_TICKS = 30       -- ticks without a sign of life of the main handler before everything is given back
function Ports.tablet(view, opts)
    opts = opts or {}
    local P = {}
    local say = opts.log or function() end
    local okD, Draw = pcall(require, "ui_kit_draw")
    local okF, Frame = pcall(require, "vcl_phone_frame")
    -- (the two big ones are there while a tablet is: made when the app opens, let go a minute after)
    local Memory = require("vcl_memory")
    local Tablet, View = Memory.spare("vcl_tablet"), Memory.spare("vcl_tablet_view")
    local okG, Game = pcall(require, "vcl_tablet_port")
    local frame = (okD and okF) and Frame.new(Draw) or nil
    -- Written on disk while the player is held: a script that ends without its clean-up finds it at its next start.
    local function mark(x, y, z, tab)
        if opts.prefs then
            opts.prefs.set("held", x and { x = x, y = y, z = z, tab = tab and { tab[1], tab[2], tab[3] } or nil } or nil)
        end
        return true
    end
    local game = opts.game or ((okG and view) and Game.new(view, { log = opts.log, mark = mark, hud = opts.hud == true,
        pixels = okD and function() return Draw.width(), Draw.height() end or nil }) or nil)
    if opts.game and not game.mark then game.mark = mark end
    local wantLock, fell, gone, open = false, false, nil, false
    local pointing = false      -- the mouse is in use, whichever view is frozen for it
    local plain = nil           -- what the player was like when the app went flat with nobody holding him
    local latch, latch_t, latch_n = nil, 0, 0
    local beat, beat_seen, beat_still = 0, -1, 0
    -- Where the player's own view was when the app was opened. Seen in game on 24 Dec 2026 : when the
    -- tablet gave up, the plain frozen view was taken from the camera on screen, which was still the tablet's
    -- (close, looking down): the phone was drawn over a view of the ground.
    local home = nil
    local function plain_lock()
        if not view then return false end
        local was = fell and home or nil
        if view.view_lock(was and { fov = was.fov } or nil) ~= true then return false end
        if was and view.view_pose then view.view_pose(was.x, was.y, was.z, was.pitch, 0, was.yaw) end
        return true
    end
    local arms, rig, rested = nil, nil, 0
    local learned = { flip = nil, debug = false }       -- what the next one is told of the one before
    local function make_rig()
        if rig or not game then return end
        arms = Tablet.new(game, {
        log = opts.log,
        -- "fit2": what was kept under "fit" before 26 Dec 2026 could be a pose read while the hands were lost.
        fit = function() return opts.prefs and opts.prefs.get("fit2") or nil end,
        save = function(fit) if opts.prefs then opts.prefs.set("fit2", fit) end end,
        })
        rig = View.new(game, { log = opts.log, hands = {
        start = function() arms:start() end,
        update = function(dt) arms:update(dt) end,
        stop = function()
            pcall(arms.stop, arms, "closed")
            return game.clear()
        end,
        failed = function() return not arms:active() and (arms.failed or "stopped") or nil end,
        } })
        rig.flip, rig.debug = learned.flip or rig.flip, learned.debug
        P.rig = rig             -- for the tests and the measures
    end
    -- Nothing of it is on the screen and nothing is owed to the game: it goes after a minute.
    local function rest(dt)
        rested = (open or rig.on or rig:changed()) and 0 or rested + dt
        if rested < Memory.KEEP then return end
        learned.flip, rested = rig.flip, 0
        arms, rig, P.rig = nil, nil, nil
    end
    -- For whoever tests in game, from any script: vise.events.emit("vcl.tablet", { measure = true / false }) turns the
    -- measure of what moves on or off; { close = true } closes the app. The second name is VISE's own request to
    -- every script to put the game back in order. No game call may be made here: flags only.
    local want_out = nil
    if vise and vise.events and vise.events.on then
        pcall(vise.events.on, "vcl.tablet", function(e)
            if type(e) ~= "table" then return end
            if e.measure ~= nil then learned.debug = e.measure == true end
            if e.measure ~= nil and rig then rig.debug = learned.debug end
            if e.close == true then want_out = "asked" end
        end)
        pcall(vise.events.on, "vise.mods.restore_all", function() want_out = "restore all" end)
    end
    -- The app is flat on the screen and nothing holds the player (in a vehicle, after an error): what must close the
    -- app is looked at all the same. Things that were already so do not count.
    local function watch_plain()
        plain = nil
        if not game or (rig and rig.on) then return end
        local ok, id = pcall(game.who)
        local okS, signs = pcall(game.signs)
        plain = { id = ok and id or nil, signs = okS and type(signs) == "table" and signs or {}, t = 0 }
    end
    local function flat_trouble(dt)
        plain.t = plain.t + dt
        if plain.t < View.WATCH then return nil end
        plain.t = 0
        local ok, id = pcall(game.who)
        if ok and plain.id ~= nil and id ~= plain.id then return "other character" end
        local okS, signs = pcall(game.signs)
        if not okS or type(signs) ~= "table" then return nil end
        for _, name in ipairs({ "dead", "cutscene", "switch", "faded" }) do
            if signs[name] and not plain.signs[name] then return name end
        end
        return nil
    end
    -- Everything given back at once, whatever the state. The one door every exit goes through.
    function P.release(reason)
        if rig then pcall(rig.release, rig, reason) end
        if wantLock and view then pcall(view.view_unlock) end
        wantLock = false
    end
    P.draw = frame and frame.draw or nil
    function P.find() return frame and "screen" or nil end
    function P.attach(_, w, h)
        if not frame then return nil end
        if rig and rig.on then P.release("opened again") end
        fell, home, gone, open, latch, want_out = false, nil, nil, true, nil, nil
        pointing, plain = false, nil
        if view and view.camera then
            local x, y, z, pitch, yaw = view.camera()
            if x then home = { x = x, y = y, z = z, pitch = pitch, yaw = yaw, fov = view.fov and view.fov() or nil } end
        end
        local okR, errR = pcall(make_rig)
        if not okR then
            arms, rig = nil, nil
            say("VCL|TABLET|ERROR|" .. tostring(errR))
        end
        if rig then
            local mode = View.known(opts.mode and opts.mode() or nil)
            local ok, why = game.usable()
            if ok and mode == "immersive" and not (arms and game.hands_usable()) then
                say("VCL|TABLET|SKIP|hands: no pose service")
                mode = "stable"
            end
            if ok then
                local fine, started, no = pcall(rig.start, rig, mode)
                if not fine then
                    say("VCL|TABLET|ERROR|" .. tostring(started))
                    P.release("error")
                elseif not started then
                    say("VCL|TABLET|SKIP|" .. tostring(no))
                    if mode ~= "overlay" then pcall(rig.start, rig, "overlay") end
                end
            else
                say("VCL|TABLET|SKIP|" .. tostring(why))
            end
            watch_plain()
        end
        return { w = w, h = h }
    end
    function P.detach()
        open, pointing, plain = false, false, nil
        latch, latch_t, latch_n = held_now(), 0, 0
        if rig then
            local ok, err = pcall(rig.finish, rig, "closed")
            if not ok then
                say("VCL|TABLET|ERROR|" .. tostring(err))
                P.release("error")
            end
        end
        if wantLock and view then view.view_unlock() end
        wantLock = false
    end
    -- False when the app has to close: the player died, changed, was taken elsewhere, a scene began, Esc.
    function P.valid() return gone == nil end
    P.block = no_game_phone
    -- Every tick, whether the app is open or not (the way back, a clean-up still owed, the keys still down).
    function P.update(dt)
        dt = dt or 0
        beat = beat + 1
        if opts.prefs and not P.recovered and game and game.recover then
            local left = opts.prefs.get("held")
            if left == nil or (rig and rig.on) then
                P.recovered = true
            else
                local ok, done = pcall(game.recover, left)
                if not ok or done == true then
                    P.recovered = true
                    opts.prefs.set("held", nil)
                    say("VCL|TABLET|RECOVER|" .. (ok and "the player is given back" or tostring(done)))
                end
            end
        end
        if want_out then
            if want_out == "restore all" then P.release(want_out) end
            if open then gone = want_out end
            want_out = nil
        end
        if open then
            local input = vise and vise.input or {}
            if (input.just_pressed and input.just_pressed(27) == true) or (input.pad_just_pressed and input.pad_just_pressed("START") == true) then
                gone = "escape"
            end
        elseif latch then
            latch_t, latch_n = latch_t + dt, latch_n + 1
            for i = #latch, 1, -1 do
                local ok, still = pcall(latch[i])
                if not ok or not still then table.remove(latch, i) latch_n = 0 end
            end
            if latch_t >= Ports.RELEASE_MAX or (#latch == 0 and latch_n >= Ports.RELEASE_MIN and not (rig and rig.on)) then
                latch = nil
            else
                P.block()
            end
        end
        if not rig then
            if game and game.sweep then pcall(game.sweep, dt) end       -- (as the rig does while it rests)
            return
        end
        local ok, err = pcall(rig.update, rig, dt)
        if not ok then
            say("VCL|TABLET|ERROR|" .. tostring(err))
            P.release("error")
        end
        if not open then return rig and rest(dt) end
        if rig.gone then gone = rig.gone end
        if plain and not rig.on then gone = gone or flat_trouble(dt) end
        if fell then return end
        if not ok or rig.failed then
            -- The tablet gave up and took its view with it: the app goes on flat on the screen.
            fell = true
            say("VCL|TABLET|FALLBACK|screen")
            if ok then pcall(rig.start, rig, "overlay") end
            watch_plain()
            if pointing then wantLock = plain_lock() end
        end
    end
    -- For a tick handler of its own: when the main one was stopped for good (an error, or more steps than VISE
    -- allows), nobody else would give the character and the view back.
    -- The tablet's model, loaded ahead (vcl_tablet_port).
    if game and game.warm and view.loaded then P.warm = game.warm end
    function P.guard()
        if beat ~= beat_seen then
            beat_seen, beat_still = beat, 0
            return
        end
        if not (rig and (rig.on or rig:changed())) and not wantLock then return end
        beat_still = beat_still + 1
        if beat_still >= Ports.DEAD_TICKS then
            if beat_still == Ports.DEAD_TICKS then say("VCL|TABLET|GUARD|the script has stopped: everything is given back") end
            P.release("script stopped")
        end
    end
    -- False while the tablet is on its way up: nothing of the app is on the screen yet, so nothing is clicked.
    function P.shown() return not (rig and rig:seeing() and rig.glass == nil) end
    -- "tablet" while the app is on one, "screen" when it is drawn flat on the screen.
    function P.mode() return rig and rig:seeing() and "tablet" or "screen" end
    -- The frozen view the pointer asks for: the tablet's own while there is one (it stays when the pointer goes).
    function P.lock()
        pointing = true
        if rig and rig:seeing() then return true end
        wantLock = plain_lock()
        return wantLock
    end
    function P.unlock()
        if wantLock and view then view.view_unlock() end
        wantLock, pointing = false, false
    end
    function P.paint(_, fn)
        local sw, sh = Draw.width(), Draw.height()
        if rig and rig:seeing() then
            local g = rig.glass
            if not g then return end        -- the tablet is on its way up: nothing to draw on yet
            frame.set_rect(g[1] * sw, g[2] * sh, g[3] * sw, g[4] * sh, sh)
        else
            frame.set(sw, sh)
        end
        frame.body()
        local ok, err = pcall(fn, Frame.canvas(sh))
        frame.done()
        if not ok then error(err) end
    end
    P.down, P.tapped = phone_keys(true)
    return P
end

-- The player's own moves for the remote homes (vcl_remote_runtime): where he is, a move at once, a hold while
-- the ground is not there yet. Every call below was seen working in game on 24 Dec 2026 (test build:
-- a room 60 m under the player, there and back to the very spot), except `settled`, read once per tick
-- under pcall. Headings are radians.
function Ports.travel()
    local N = vise.native
    local function call(name, sig, ...) return N.call(name, sig, ...) end
    local function ped()
        if not N.available() then return nil end
        local p = call("PLAYER::PLAYER_PED_ID", "->h")
        if not N.handle_valid(p) then return nil end
        return p
    end
    local T = {}
    function T.where()
        local p = ped()
        if not p then return nil end
        local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", p, true)
        local ok, h = pcall(call, "ENTITY::GET_ENTITY_HEADING", "h->f32", p)
        return x, y, z, ok and type(h) == "number" and h or 0
    end
    function T.move(x, y, z, heading)
        local p = ped()
        if not p then return false end
        call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", p, x, y, z, false, false, false, 0)
        call("ENTITY::SET_ENTITY_HEADING", "h,f32->", p, heading)
        return true
    end
    -- He turns on his feet, with the game's own steps. seconds: the time he is given.
    function T.turn(heading, seconds)
        local p = ped()
        if p then call("TASK::TASK_ACHIEVE_HEADING", "h,f32,i32->", p, heading, math.floor(seconds * 1000)) end
    end
    function T.hold(on)
        local p = ped()
        if p then call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", p, on == true) end
    end
    -- The ground's own grass and small plants (not the bushes, not the trees) go within r metres of a point, until the game is started
    -- again. Seen in game on 29 Dec 2026 (villas, lab V13): 1 = taken away ; 283 = debris, grass, weeds, flowers, long grass. Returns the
    -- game's number for it. NEVER call GRAPHICS::REMOVE_VEG_MODIFIER_SPHERE with that number: it is read as an address, the game stops.
    function T.mow(x, y, z, r) return call("GRAPHICS::ADD_VEG_MODIFIER_SPHERE", "v3,f32,i32,i32,h->i32", x, y, z, r, 1, 283, string.rep("\0", 16)) end
    -- The hour of the game, minutes as a fraction: 13.5 is half past one.
    function T.hour() return call("CLOCK::GET_CLOCK_HOURS", "->i32") + call("CLOCK::GET_CLOCK_MINUTES", "->i32") / 60 end
    function T.collide(x, y, z) call("STREAMING::REQUEST_COLLISION_AT_COORD", "v3->", x, y, z) end
    -- The game's own camera, put behind the player (seen in game: after a move it keeps the angle it had, and a
    -- player who was seen from the front arrives looking at himself, back to the room).
    function T.face() call("CAMERA::_CUT_GAMEPLAY_CAM_TO_RELATIVE_HEADING_AND_PITCH", "f32,f32->", 0, 0) end
    -- How far the camera on screen is from this point, in metres, and the game's own view of the player again.
    function T.view_away(x, y, z)
        local cx, cy, cz = call("CAMERA::GET_FINAL_RENDERED_CAM_COORD", "->v3")
        if type(cx) ~= "number" then return 0 end
        return math.sqrt((cx - x) ^ 2 + (cy - y) ^ 2 + (cz - z) ^ 2)
    end
    function T.view_back()
        call("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", false, false, 0, true, false, 0)
        T.face()
    end
    local rays = nil
    function T.ray(ax, ay, az, bx, by, bz)
        rays = rays or Ports.props().ray            -- (a port of its own is 60 functions: made once, not at every ray)
        return rays(ax, ay, az, bx, by, bz)
    end
    function T.settled()
        local p = ped()
        return p ~= nil and call("ENTITY::HAS_COLLISION_LOADED_AROUND_ENTITY", "h->b", p) == true
    end
    -- On his feet: alive, not in a car, not tumbling.
    function T.well()
        local p = ped()
        return p ~= nil and not call("PED::IS_PED_DEAD_OR_DYING", "h,b->b", p, true) and not call("PED::IS_PED_RAGDOLL", "h->b", p)
            and not call("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", p, false, false, false)
    end
    -- The passage key: E on the keyboard, Y on a pad. A press the game saw since the last tick.
    function T.pressed()
        local input = vise and vise.input or {}
        if input.just_pressed and input.just_pressed(69) == true then return true end
        return require("vcl_pad").read(input, "pad_just_pressed", "Y")
    end
    return T
end

-- What the game reads when it is asked to play a clip (TASK::PLAY_ENTITY_SCRIPTED_ANIM): a record of 0x90 bytes. The place
-- and the meaning of each field are those of VISE's documentation, ped-flags-anims-tasks-1.0.2.1, section 5.2. What is
-- not named here stays 0, as it says.
local CLIP = {
    size = 0x90,
    dict = { 0x08, "u32" }, clip = { 0x0C, "u32" },         -- joaat of both names
    phase = { 0x10, "f32" }, rate = { 0x14, "f32" }, weight = { 0x18, "f32" },
    fade_in = { 0x20, "f32" }, fade_out = { 0x24, "f32" },  -- seconds
    length = { 0x28, "i32" },                               -- milliseconds; -1: the whole clip
    flags = { 0x38, "u32" },
    fade_other = { 0x50, "f32" },                           -- below 0: fade_in is the one that counts
}
local STAY = 2              -- flag: the last picture is held once the clip is over
Ports.CLIP_FADE = 0.25

-- o: dict, clip (joaat) ; phase 0..1 where it starts ; rate, its speed ; stay: holds the last picture.
function Ports.clip_block(o)
    local values = { dict = o.dict, clip = o.clip, phase = o.phase or 0, rate = o.rate or 1, weight = 1,
        fade_in = Ports.CLIP_FADE, fade_out = Ports.CLIP_FADE, length = -1, flags = o.stay and STAY or 0, fade_other = -1 }
    local record = buffer.create(CLIP.size)
    for name, value in pairs(values) do
        local at, kind = CLIP[name][1], CLIP[name][2]
        if kind == "f32" then buffer.writef32(record, at, value)
        elseif kind == "i32" then buffer.writei32(record, at, value)
        else buffer.writeu32(record, at, value) end
    end
    return record
end

-- What vcl_weather needs. Signatures: VISE's verified list ; measured in game on 27 Dec 2026.
function Ports.weather()
    local call = vise.native.call
    local P = { dry = vise.joaat("clouds") % 4294967296 }
    function P.rain() return call("MISC::GET_RAIN_LEVEL", "->f32") end
    function P.now() return call("MISC::GET_NEXT_WEATHER_TYPE_HASH_NAME", "->u32") end
    -- weather: its name, or its number. At once, and kept until free().
    function P.set(weather)
        local n = type(weather) == "string" and vise.joaat(weather) or weather
        call("MISC::SET_WEATHER_TYPE", "u32,b,b,b,f32,b,b->", n % 4294967296, true, true, false, 0, false, false)
    end
    function P.free()
        call("MISC::CLEAR_OVERRIDE_WEATHER", "->")
        call("MISC::CLEAR_WEATHER_TYPE_PERSIST", "->")
    end
    return P
end

-- The numbers of a clip, kept in it. Names of their own: vcl_entry's badge gesture has a d (its distance to the door), which was
-- taken for the number of the gesture, so that it was never read (seen in game, 27 Dec 2026).
function Ports.clip_ids(c)
    local function u32(name)
        local n = vise.joaat(name)
        return n < 0 and n + 4294967296 or n
    end
    c.dict_id, c.clip_id = c.dict_id or u32(c.dict), c.clip_id or u32(c.clip)
    return c.dict_id, c.clip_id
end

-- What vcl_entry needs: the game's own door gesture on the player, moved with it, and a view of ours meanwhile.
-- The calls and the times of the gesture were measured in game on 21 and 22 Dec 2026 (first prototype).
function Ports.entry()
    local N, W, T = vise.native, Ports.props(), Ports.travel()
    local function call(name, sig, ...) return N.call(name, sig, ...) end
    local function ped()
        if not N.available() then return nil end
        local p = call("PLAYER::PLAYER_PED_ID", "->h")
        if not N.handle_valid(p) then return nil end
        return p
    end
    local P = { ray = W.ray, valid = W.valid, where = T.where }
    P.well = T.well
    function P.find(model, x, y, z, r)
        local e = W.find(model, x, y, z, r)
        if not e then return nil end
        local ex, ey, ez = W.where(e)
        return ex, ey, ez, W.heading(e)
    end
    P.put = T.move
    function P.shift(x, y, z)
        local p = ped()
        if p then call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", p, x, y, z, true, false, false, 0) end
    end
    function P.ready(c)
        Ports.clip_ids(c)
        if call("STREAMING::HAS_ANIM_DICT_LOADED", "u32->b", c.dict_id) == true then return true end
        call("STREAMING::REQUEST_ANIM_DICT", "u32->", c.dict_id)
        return false
    end
    function P.play(c, phase, rate)
        local p = ped()
        if not p then return end
        call("TASK::PLAY_ENTITY_SCRIPTED_ANIM", "h,buf->", p,
            Ports.clip_block({ dict = c.dict_id, clip = c.clip_id, phase = phase, rate = rate, stay = true }))
    end
    function P.playing(c)
        local p = ped()
        return p ~= nil and call("ENTITY::IS_ENTITY_PLAYING_ANIM", "h,u32,u32,i32->b", p, c.dict_id, c.clip_id, 3) == true
    end
    function P.stop(c, blend)
        local p = ped()
        if p and c.dict_id then call("TASK::STOP_ANIM_TASK", "h,u32,u32,f32->", p, c.dict_id, c.clip_id, blend) end
    end
    function P.view_on() return W.view_lock({}) end
    function P.view_now()
        local x, y, z, pitch, yaw = W.camera()
        if not x then return nil end
        local flat = math.cos(pitch) * 2
        return x, y, z, x - math.sin(yaw) * flat, y + math.cos(yaw) * flat, z + math.sin(pitch) * 2, W.fov()
    end
    function P.view(x, y, z, tx, ty, tz, fov)
        local dx, dy, dz = tx - x, ty - y, tz - z
        W.view_pose(x, y, z, math.atan2(dz, math.sqrt(dx * dx + dy * dy)), 0, math.atan2(-dx, dy))
        W.view_field(fov)
        W.view_hold(0.016)
    end
    function P.view_off(seconds)
        pcall(T.face)
        W.view_leave(seconds)
    end
    P.view_tick = W.view_tick
    -- Our own door sounds (tools/build_sounds.py), at the door. A missing sound never stops anything.
    local mute = false
    function P.sound(name, x, y, z)
        local audio = vise.audio
        if mute or not audio or not audio.play_at then return end
        if audio.listener then
            local cx, cy, cz, _, yaw = W.camera()
            if cx then pcall(audio.listener, cx, cy, cz, yaw) end
        end
        local ok, id = pcall(audio.play_at, "vcl_assets/door-" .. name .. ".wav", x, y, z, { near = 2, far = 18, volume = 0.6 })
        if not ok or id == nil then
            mute = true
            vise.log("VCL|ENTRY|MUTE|" .. name .. "|" .. tostring(id))
        end
    end
    return P
end

-- The furniture save: its own names in the player's saves, apart from the real-estate one, so that furniture can
-- never fill or damage the block that holds the properties and the money trail.
-- Two slots (A and B) of `blocks` names each; VISE allows 16 names of 4096 bytes per save in all.
Ports.INTERIOR_BLOCKS = 4
Ports.SAVE_NAMES_MAX = 16       -- VISE: names per save game, all scripts of VCL together
Ports.CORE_SAVE_NAME = "Vice Coast Living"
function Ports.interior_names(blocks)
    local names = {}
    for a, letter in ipairs({ "A", "B" }) do
        names[a] = {}
        for i = 1, blocks or Ports.INTERIOR_BLOCKS do names[a][i] = "VCL Interiors " .. letter .. i end
    end
    return names
end
function Ports.interior_slots(blocks)
    local slots = {}
    for a, list in ipairs(Ports.interior_names(blocks)) do
        slots[a] = {}
        for i, name in ipairs(list) do slots[a][i] = Ports.store(name) end
    end
    return slots
end

-- VCL Architect: the player's partitions, in two save blocks of their own, written in turn (A, then B).
function Ports.architect_slots()
    return { Ports.store("VCL Architect A"), Ports.store("VCL Architect B") }
end

-- The rental life of the homes (vcl_home_store): two blocks of its own, written in turn.
function Ports.home_slots()
    return { Ports.store("VCL Homes A"), Ports.store("VCL Homes B") }
end

-- The player's own lists and habits (favourites, steps): the same for every save, kept by VISE on disk.
-- In trial mode they live under a name of their own (seen on 24 Dec 2026: furniture tried in trial mode showed
-- up in the real "recent items", and trial homes in the list VCL Studio reads from the game).
local function kept_name(name) return trial and (name .. "_trial") or name end
function Ports.prefs(name)
    local cache = nil
    local function load()
        if cache then return cache end
        cache = {}
        local k = kept()
        if k and k.get then
            local ok, v = pcall(k.get, kept_name(name))
            if ok and type(v) == "table" then cache = v end
        end
        return cache
    end
    return {
        get = function(key) return load()[key] end,
        set = function(key, value)
            load()[key] = value
            local k = kept()
            if not (k and k.set) or Pack.nodes(cache) > Pack.NODES - 24 then return false end
            local ok, res = pcall(k.set, kept_name(name), cache)
            return ok and res ~= false
        end,
    }
end

-- One value kept by VISE on disk for this script, read afresh at each call (no cache): what VCL Studio and the
-- game hand to each other. write() says whether VISE took the value.
function Ports.exchange(name)
    return {
        read = function()
            local k = kept()
            if not (k and k.get) then return nil end
            local ok, v = pcall(k.get, kept_name(name))
            if ok and type(v) == "table" then return Pack.open_box(v) end
            return nil
        end,
        write = function(value)
            local k = kept()
            if not (k and k.set) then return false end
            local small = Pack.close_box(value)
            -- More would be taken by some versions of VISE and then make the whole file unreadable.
            if Pack.nodes(small) > Pack.NODES - 24 then return false end
            local ok, res = pcall(k.set, kept_name(name), small)
            return ok and res ~= false
        end,
    }
end

return Ports
