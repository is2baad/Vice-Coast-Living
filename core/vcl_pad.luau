-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL Pad: was this button pressed on a pad? VODKA hands the keyboard and the mouse to the game as a pad (bindings.ini: Y = F,
-- B = R and Backspace, A = Shift and Enter, right = E...), so F, the key of the game's own actions, was also read as our Y: using
-- the game's stereo turned the television on (seen in game on 2026-12-27). The player may change that file, so no list of
-- keys is kept here: a button that goes down while any key or mouse button is held is that key, until it is up again. The app
-- of the furniture does the same (vcl_interiors_app).
local Pad = {}
Pad.MOUSE = { "LMB", "RMB", "MMB", "XBUTTON1", "XBUTTON2" }

function Pad.any_key(input)
    if not input or not input.is_down then return false end
    for _, k in ipairs(Pad.MOUSE) do if input.is_down(k) == true then return true end end
    for vk = 8, 222 do
        -- (166 to 185: the keys of a browser or of a player; 195 to 218: the numbers Windows gives to the buttons of a pad)
        if (vk < 166 or vk > 185 and vk < 195 or vk > 218)
            and (input.is_down(vk) == true or input.just_pressed ~= nil and input.just_pressed(vk) == true) then return true end
    end
    return false
end

-- While a button is held: 0, it is the pad's; else it is the keyboard's, and the number of reads it stays so after the last key is
-- up (the launcher's pad may let go a little later than the key).
local held = {}
Pad.LATE = 12

-- what: "pad_just_pressed" or "pad_is_down". false when there is no pad, no such button, or when it is the keyboard's.
function Pad.read(input, what, button)
    if not input or button == nil or input[what] == nil then return false end
    if what == "pad_just_pressed" then return input[what](button) == true and not Pad.any_key(input) end
    if input[what](button) ~= true then
        held[button] = nil
        return false
    end
    local left = held[button]
    if left == nil then left = Pad.any_key(input) and Pad.LATE or 0
    elseif left > 0 then left = Pad.any_key(input) and Pad.LATE or left - 1 end
    held[button] = left
    return left == 0
end

return Pad
