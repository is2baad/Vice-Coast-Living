-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- The game side of the prompts (vcl_prompt): where a point of the world is on the screen, the device in the player's hands,
-- and the game's own prompt.
--
-- Where each form comes from.
--   GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD "v3,buf,buf->b": used by VCL before (vcl_tablet_port) and seen working in game.
--   The game's own prompt goes through VISE's scripts/lib/prompt_helpers.luau, which holds the calls and their signatures:
--     PLAYER::_REGISTER_STANDALONE_INTERACTION "i32,v3,h,v3,b,b,i32,b->i32" with the definition 0x86466347 (a plain press),
--     VISE::_SET_INTERACTION_PROMPT_TEXT "i32,buf->", PLAYER::_GRANT_INTERACTION "i32->",
--     PLAYER::_GET_HAS_INTERACTION_BEEN_COMPLETED "i32->b", PLAYER::IS_PLAYER_CONTROL_ON "i32->b" (is it still there),
--     PLAYER::_UNREGISTER_STANDALONE_INTERACTION "i32->".
--   Sources: docs/luau-cookbook.md section 5, docs/re-shards/sweep-ped-entity-player-1.0.2.1.md, and
--   core/include/vise/interaction_text.hpp ("seen in game 1.0.2.1", for the words). Other mods use it.
--   NOT seen in game by VCL: from how far the game shows the words, and
--   which key it draws on the keyboard (F is expected: the key the game's launcher gives to the pad's Y).
-- VISE's library takes its prompts back itself when the script is reloaded or removed; vcl_prompt does it before.
-- Common subset of Luau and Lua 5.1 (but for `buffer`, which only the game's side has).

local Port = {}

Port.LOOK = 0.1             -- seconds between two looks at the devices
Port.GRACE = 0.5            -- seconds after a key or the mouse during which a pad is not believed: the launcher plays a pad with them
Port.STICK = 0.35
-- What a player at the keyboard holds or clicks: the mouse buttons, W A S D, Z Q (AZERTY), E F R X C V G, the arrows, space,
-- shift, ctrl, tab, enter, backspace, escape.
Port.KEYS = { 1, 2, 4, 87, 65, 83, 68, 90, 81, 69, 70, 82, 88, 67, 86, 71, 37, 38, 39, 40, 32, 16, 17, 9, 13, 8, 27 }
Port.BUTTONS = { "A", "B", "X", "Y", "LB", "RB", "LT", "RT", "DPAD_UP", "DPAD_DOWN", "DPAD_LEFT", "DPAD_RIGHT" }

-- opts.input: vise.input, or a stand-in ; opts.helpers: prompt_helpers, or a stand-in ; opts.call: vise.native.call
function Port.new(opts)
    opts = opts or {}
    local input = opts.input or vise and vise.input or {}
    local call = opts.call or function(...) return vise.native.call(...) end
    local P = {}

    local sxb, syb = nil, nil
    function P.project(x, y, z)
        if not sxb then sxb, syb = buffer.create(8), buffer.create(8) end
        local on = call("GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD", "v3,buf,buf->b", x, y, z, sxb, syb)
        if on == false then return nil end                      -- not on the screen
        return buffer.readf32(sxb, 0), buffer.readf32(syb, 0)
    end

    -- The device used last: "keyboard" or "pad", and the family of the pad.
    local device, family, calm, wait = "keyboard", nil, Port.GRACE, 0
    function P.watch(dt)
        calm, wait = calm + dt, wait - dt
        if wait > 0 then return end
        wait = Port.LOOK
        if input.is_down then
            for _, vk in ipairs(Port.KEYS) do
                if input.is_down(vk) == true then device, calm = "keyboard", 0 return end
            end
        end
        if calm < Port.GRACE or not input.pad_connected or input.pad_connected() ~= true then return end
        local used = false
        if input.pad_is_down then
            for _, b in ipairs(Port.BUTTONS) do
                if input.pad_is_down(b) == true then used = true break end
            end
        end
        if not used and input.pad_axis then
            used = math.abs(tonumber(input.pad_axis("LX")) or 0) > Port.STICK or math.abs(tonumber(input.pad_axis("LY")) or 0) > Port.STICK
        end
        if used then
            device = "pad"
            family = input.pad_type and input.pad_type() or nil
        end
    end
    function P.device() return device, family end

    -- The game's own prompt. The library is only loaded when it is asked for: that is what makes it clean up at the end.
    local lib = opts.helpers
    local function helpers()
        if not lib then lib = require("prompt_helpers") end
        return lib
    end
    function P.make(words, x, y, z) return helpers().at(x, y, z, words) end
    function P.words(id, words) return helpers().set_text(id, words) end
    function P.exists(id) return helpers().exists(id) end
    function P.done(id) return helpers().pressed(id) end
    function P.drop(id) return helpers().remove(id) end
    return P
end

return Port
