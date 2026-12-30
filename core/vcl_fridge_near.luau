-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_fridge for where he is (a home, a door): in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local Fixtures = require("vcl_memory").spare("vcl_fixtures")
local own = require("vcl_fridge")._near
local known = own.known
local Page = {}

-- The fridges ------------------------------------------------------------------------------------------------------------
-- { pattern, how far its front is, half its width, set of clips, low, exact, grip, hinge }. Sizes: the catalogue's.
-- hinge: { metres to his right of the middle, metres before its origin, length of the leaf }: the bone of the door in the model (levels.rpf,
-- read on 27 Dec 2026 for 01a, 03a, 04a, half_01b and hot1b ; the same for their variants). nil: not known, that door is not turned.
-- grip: where its handle is, metres to his right of the middle; from the hinge of its door in the model. nil: not known, the middle.
-- exact: the clips of that set were made for this very model: their "_fridge" twins turn its door (they name its bones).
local SHAPES = {
    { "^prop_am_fridge_nb15b_hot1b_01a$", 0.97, 0.45, "hot1b", exact = true, grip = -0.32, hinge = { 0.41, 0.903, 0.86 } },
    { "^prop_am_fridge_01c$", 0.89, 0.44, "tall", exact = true, grip = -0.32, hinge = { 0.41, 0.819, 0.85 } },
    { "^prop_am_fridge_half_01b$", 0.70, 0.30, "half", low = true, exact = true, grip = -0.20, hinge = { 0.23, 0.629, 0.53 } },
    { "^prop_am_fridge_03", 0.89, 0.47, "tall", hinge = { 0.46, 0.797, 0.46 } },
    { "^prop_am_fridge_04", 0.71, 0.39, "tall", grip = 0.28, hinge = { -0.347, 0.619, 0.74 } },
    { "^prop_am_fridge_02", 0.76, 0.33, "tall" }, { "^prop_am_fridge_05", 0.42, 0.51, "tall" },
    { "^prop_am_fridge_chest", 0.99, 0.66, "half", low = true },
    { "^prop_am_fridge_half", 0.70, 0.30, "half", low = true, grip = -0.20, hinge = { 0.23, 0.629, 0.53 } }, { "^prop_am_fridge_wyman", 0.70, 0.30, "half", low = true },
    { "^prop_am_bar_fridge_01", 0.39, 0.62, "half", low = true }, { "^prop_am_bar_fridge_02", 0.62, 0.42, "tall" },
    { "^prop_am_bar_fridge_03", 0.48, 0.22, "half", low = true }, { "^prop_am_bar_fridge_04", 0.65, 0.45, "half", low = true },
    { "^prop_am_bar_fridge_05", 0.36, 0.55, "half", low = true },
    { "^mint_fridge_com_01", 0.87, 0.60, "tall" }, { "^mint_fridge_com_02", 0.66, 0.50, "half", low = true },
    { "^prop_am_fridge_01", 0.90, 0.44, "tall", grip = -0.32, hinge = { 0.41, 0.819, 0.85 } },
    { "", 0.89, 0.44, "tall" },
}
function Page.shape(model)
    if type(model) ~= "string" then return nil end
    if known[model] == nil then
        known[model] = false
        if Fixtures.kind(model) == "fridge" then
            for _, s in ipairs(SHAPES) do
                if string.find(model, s[1]) then
                    known[model] = { front = s[2], half = s[3], set = s[4], low = s.low == true, exact = s.exact == true, grip = s.grip, hinge = s.hinge }
                    break
                end
            end
        end
    end
    return known[model] or nil
end
-- How much it wants the key where he stands (as the switches: metres + half the angle), whatever else is there ; nil: not.
function Page.cost(self, x, y, z, h)
    if self:active() then return 0 end
    if #self.list == 0 then return nil end
    local ok, best = pcall(self._look, self, x, y, z, h, true)
    return ok and best and not best.broken and best.cost or nil
end

return require("vcl_memory").page("vcl_fridge_near", Page)
