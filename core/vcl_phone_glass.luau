-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-FileCopyrightText: 2026 letilav0 (VISE)
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception AND MIT
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- The glass of the phone the character holds, lent to our app: a canvas of ours takes the place of the picture
-- the game shows there, the app draws on it, and the game's picture comes back at the end.
--
-- Written for Vice Coast Living from VISE's documentation. The list of controls comes from its sources (MIT).
--
-- Three layers: NATIVES describes the game functions; a guarded caller runs them and never raises; a session
-- keeps the list of what must be undone, so a refusal half-way and a normal end go through the same cleanup.
-- Common subset of Luau and Lua 5.1.

local Canvas = require("vcl_canvas")

local Glass = {}

Glass.SLOT = 0              -- the render-target slot of the phone object that is its glass (seen in game)
Glass.FORMAT = 28           -- 8-bit RGBA, the format the game's own phone script asks for (0x1C)
Glass.SCREEN = 0            -- the drawing target of the normal screen: the game's "default" native is a constant 0
Glass.UNITS_HIGH = 1080     -- the drawing library's canvas is always this high

-- Name, hash and signature. Some names are absent from the game's table at run time: the hash is then used.
local NATIVES = {
    character  = { "PLAYER::PLAYER_PED_ID", "0x6471F11FF69D8A77", "->h" },
    exists     = { "ENTITY::DOES_ENTITY_EXIST", "0xD1F0E9882BD42914", "h->b" },
    model      = { "ENTITY::GET_ENTITY_MODEL", "0x6DEF2C9A2589560C", "h->u64" },
    phone_kind = { "MOBILE::_GET_MOBILE_PHONE_MODEL_FOR_PED", "0xC9C4698B309482AE", "h->u64" },
    right_hand = { "ENTITY::_GET_ENTITY_ATTACHED_TO_PED_RIGHT_HAND", "0x562E4C2A72A20A2F", "h->h" },
    left_hand  = { "ENTITY::_GET_ENTITY_ATTACHED_TO_PED_LEFT_HAND", "0xECDA45FE2912BC38", "h->h" },
    held       = { "PED::_GET_CURRENTLY_HELD_ENTITY", "0x4B9A8E71926063E3", "h->h" },
    shown      = { "HUD::_GET_ENTITY_RENDER_TARGET_ID", "0x05DB53CE80F94EE6", "h,i32->i32" },
    allocate   = { "GRAPHICS::_ALLOCATE_RENDER_TARGET", "0x1C97BB4B57671734", "i32,i32,i32,b->i32" },
    free       = { "GRAPHICS::_DEALLOCATE_RENDER_TARGET", "0xB349B42239365CDF", "i32->" },
    show       = { "GRAPHICS::_UPDATE_RENDER_TARGET_ON_ENTITY", "0x8322B5196D98C143", "h,i32,i32->i32" },
    unshow     = { "GRAPHICS::_REMOVE_PER_ENTITY_RENDER_TARGET", "0x6CEAB8DEDA79634D", "h->" },
    aim        = { "HUD::SET_TEXT_RENDER_ID", "0xD72A98A81AAF321E", "i32->" },
    mute       = { "PAD::DISABLE_CONTROL_ACTION", "0xF863094301664992", "i32,u32,b->" },
}
Glass.NATIVES = NATIVES

-- Where a phone can be, the most likely place first.
local HANDS = { "right_hand", "left_hand", "held" }

-- The game's phone and menu controls. The pause buttons are left alone: the player can always pause.
Glass.CONTROLS = {
    "INPUT_PHONE", "INPUT_CELLPHONE_CANCEL",
    "INPUT_FRONTEND_UP", "INPUT_FRONTEND_DOWN", "INPUT_FRONTEND_LEFT", "INPUT_FRONTEND_RIGHT",
    "INPUT_FRONTEND_ACCEPT", "INPUT_FRONTEND_CANCEL", "INPUT_FRONTEND_X", "INPUT_FRONTEND_Y",
    "INPUT_GAME_MENU_UP", "INPUT_GAME_MENU_DOWN", "INPUT_GAME_MENU_LEFT", "INPUT_GAME_MENU_RIGHT",
    "INPUT_GAME_MENU_ACCEPT", "INPUT_GAME_MENU_CANCEL", "INPUT_GAME_MENU_OPTION",
    "INPUT_GAME_MENU_TAB_LEFT", "INPUT_GAME_MENU_TAB_RIGHT",
}

-- Runs natives by their key in NATIVES. Returns run(key, ...) -> done, value. A native the game does not know
-- is remembered and not asked for again; any other failure is said once and tried again the next time.
local function guarded(native, say)
    local target, absent, told = {}, {}, {}
    local function try(key, ...)
        local entry = NATIVES[key]
        return pcall(native.call, target[key] or entry[1], entry[3], ...)
    end
    local function unknown(err)
        return string.find(string.lower(tostring(err)), "not_found", 1, true) ~= nil
    end
    return function(key, ...)
        if absent[key] or type(native) ~= "table" then return false end
        local done, value = try(key, ...)
        if not done and unknown(value) and not target[key] then
            target[key] = NATIVES[key][2]
            done, value = try(key, ...)
        end
        if done then return true, value end
        if unknown(value) then absent[key] = true end
        if not told[key] then
            told[key] = true
            say("native|" .. NATIVES[key][1] .. "|" .. tostring(value))
        end
        return false
    end
end

-- A target number the game can have given: 0 is the screen, -1 is "none" in the game's own scripts.
local function is_target(id)
    return type(id) == "number" and id > 0
end

-- A 64-bit model key comes back as text ("0x" and 16 digits).
local function is_model(key)
    return key ~= nil and (tonumber(key) or 1) ~= 0
end

function Glass.new(opts)
    local draw = opts.draw
    local port = { draw = draw, down = opts.down, tapped = opts.tapped }
    local current               -- the open session: there is one glass, so one at a time
    local frames_seen           -- the drawing library's frame count when we last drew

    local function say(text)
        if opts.log then pcall(opts.log, "VCL|PHONE|GLASS|" .. text) end
    end
    local run = guarded(opts.native, say)

    -- The answer of a native, nil when it could not be had.
    local function ask(key, ...)
        local done, value = run(key, ...)
        if done then return value end
        return nil
    end

    -- handle_valid only looks at the handle itself; the game is asked whether the thing is still there.
    local function alive(entity)
        local ok, good = pcall(function() return opts.native.handle_valid(entity) end)
        return ok and good == true and ask("exists", entity) ~= false
    end

    function port.find()
        local ped = ask("character")
        if not alive(ped) then return nil end
        local kind = ask("phone_kind", ped)
        if not is_model(kind) then return nil end
        for _, hand in ipairs(HANDS) do
            local thing = ask(hand, ped)
            if alive(thing) and ask("model", thing) == kind then return thing end
        end
        return nil
    end

    -- Undoes what the session did, last thing first.
    local function close(session)
        if session.closed then return end
        session.closed = true
        if current == session then current = nil end
        for i = #session.undo, 1, -1 do
            session.undo[i]()
        end
        session.undo = {}
    end

    -- Sprites that miss the game's own backend would land on the screen, not on the glass.
    local function off_glass()
        if not (draw and draw.backend) then return false end
        local ok, name = pcall(draw.backend)
        return ok and name == "overlay"
    end

    function port.attach(entity, w, h)
        if type(w) ~= "number" or type(h) ~= "number" or w < 1 or h < 1 then return nil end
        if off_glass() or not alive(entity) then return nil end
        if current then close(current) end

        -- Without knowing what the glass shows now, it could not be given back: nothing is touched.
        local before = ask("shown", entity, Glass.SLOT)
        if type(before) ~= "number" then return nil end

        local session = { entity = entity, w = w, h = h, undo = {}, closed = false }
        -- The televisions paint on the same canvas: they leave it first.
        Canvas.take("phone", function() close(session) end)
        table.insert(session.undo, function() Canvas.free("phone") end)
        local canvas = ask("allocate", w, h, Glass.FORMAT, false)
        if not is_target(canvas) then
            say("no canvas|" .. tostring(canvas))
            close(session)
            return nil
        end
        table.insert(session.undo, function() run("free", canvas) end)

        -- Noted before the call: a call that fails half-way is undone too.
        table.insert(session.undo, function()
            if not alive(entity) then return end
            if is_target(before) and run("show", entity, Glass.SLOT, before) then return end
            run("unshow", entity)
        end)
        -- The value this native returns is a constant: only a raised error tells of a failure.
        if not run("show", entity, Glass.SLOT, canvas) then
            close(session)
            return nil
        end

        -- The glass is asked which number it is drawn by; ours is used unless it gives a new one.
        local now = ask("shown", entity, Glass.SLOT)
        session.canvas = (is_target(now) and now ~= before) and now or canvas
        say("attached|before " .. tostring(before) .. "|canvas " .. tostring(canvas) .. "|now " .. tostring(now))
        current = session
        return session
    end

    function port.valid(session)
        if type(session) ~= "table" or session.closed ~= false then return false end
        return port.find() == session.entity
    end

    -- The library counts its pieces per frame. When nobody else opened a frame since our last one, we do.
    local function open_frame()
        if not (draw and draw.begin_frame) then return end
        local state = draw.state
        if type(state) ~= "table" or state.backend == nil or state.frames == frames_seen then
            pcall(draw.begin_frame)
        end
        frames_seen = type(state) == "table" and state.frames or nil
    end

    -- The size the library draws for, and the way back to it.
    local function screen_size()
        local state = draw and draw.state
        if type(state) == "table" and state.screen_w and state.screen_h then return state.screen_w, state.screen_h end
        if draw and draw.width and draw.height then
            local ok, w, h = pcall(function() return draw.width(), draw.height() end)
            if ok then return w, h end
        end
        return nil
    end

    function port.paint(session, fn)
        if type(session) ~= "table" or session.closed ~= false then return false end
        open_frame()
        if off_glass() then return false end
        local resize = draw and draw.set_screen
        local sw, sh = screen_size()
        local ok, problem = true, nil
        local aimed = run("aim", session.canvas)
        if aimed then
            ok, problem = pcall(function()
                if resize then resize(session.w, session.h) end
                fn(Glass.UNITS_HIGH * session.w / session.h, Glass.UNITS_HIGH)
            end)
        end
        run("aim", Glass.SCREEN)
        if resize and sw then pcall(resize, sw, sh) end
        if not ok then
            -- The drawing stopped anywhere: its limits must not stay on what is drawn next.
            if draw and draw.clip then pcall(draw.clip, nil) end
            if draw and draw.set_alpha then pcall(draw.set_alpha, 1) end
            error(problem, 0)
        end
        return aimed
    end

    function port.detach(session)
        if type(session) == "table" and session.closed == false then close(session) end
    end

    local hashes = {}
    function port.block()
        for _, name in ipairs(Glass.CONTROLS) do
            if not hashes[name] then
                local ok, hash = pcall(opts.joaat, name)
                if ok and type(hash) == "number" then hashes[name] = hash end
            end
            if hashes[name] then run("mute", 0, hashes[name], false) end
        end
    end

    function port.claim(on)
        if not opts.overlay then return false end
        return (pcall(opts.overlay, on))
    end

    return port
end

return Glass
