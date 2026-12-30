-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL Interiors catalog: reads the generated data (vcl_furniture_data) and answers the menu and the editor.
-- Also keeps the player's own lists: favourites, recently used, and models he reported as broken.
-- The data stays the few texts it is made of (vcl_furniture_data): an index of its 6 000 rows and the rows already read
-- took more than 1 MiB of the 16 the script has. A model is looked for in the texts, one plain search each, and what was
-- found is kept for the last C.KEPT models asked. The rows of a sub-category belong to who asked for them.
-- Common subset of Luau and Lua 5.1. Tested outside the game.

local More = require("vcl_memory").spare("vcl_furniture_catalog_more")        -- (seldom asked for: loaded when used)
local C = {}
C.__index = C

C.RECENT = 12
C.FAVORITES = 60
C.SEARCH_MAX = 60
C.KEPT = 256            -- models whose entry is kept: more than the most varied home asks for every tick

-- data: the table returned by vcl_furniture_data, or one of the same shape whose sub-categories hold plain `items` and
-- that has neither find nor search. prefs: { get(key), set(key, value) } or nil.
-- selection (optional): one more category, shown first (vcl_selection_data), or the function that gives it. Its models are all in data too, so
-- searching, variants and labels go on using the whole catalog.
function C.new(data, prefs, selection)
    local self = setmetatable({}, C)
    self.data = data
    self.prefs = prefs
    self.selection = type(selection) == "function" and selection or function() return selection end
    self.known, self.known_count = {}, 0        -- [model] = entry, or false for a model that is not in the catalog
    local function list(key)
        local v = prefs and prefs.get(key)
        local out = {}
        if type(v) == "table" then
            for _, m in ipairs(v) do
                if type(m) == "string" then out[#out + 1] = m end
            end
        end
        return out
    end
    self.fav, self.recent, self.bad = list("favorites"), list("recents"), list("excluded")
    return self
end

local function parse(...) return More.parse(...) end

-- Always ready: kept for the callers of the time when an index was built a little every tick.
function C:warm() return true end

-- The entry of one pattern.
local function entry_of(data, pattern)
    if data.find then return data.find(pattern) end
    for _, c in ipairs(data.categories) do
        for _, s in ipairs(c.subs) do
            for _, row in ipairs(s.items) do
                if string.sub(row, 1, #pattern + 1) == pattern .. "|" then return parse(row) end
            end
        end
    end
    return nil
end

-- The catalog pattern a model belongs to: its first "_NNx" (two digits and a variant letter, at the end of the
-- name or before "_") becomes "_NN*", as tools/build_furniture_catalog.py does.
local function pattern_of(model)
    local from = 1
    while true do
        local a, b = string.find(model, "_%d%d%l", from)
        if not a then return model end
        local nxt = string.sub(model, b + 1, b + 1)
        if nxt == "" or nxt == "_" then
            return string.sub(model, 1, b - 1) .. "*" .. string.sub(model, b + 1)
        end
        from = a + 1
    end
end
C.pattern_of = pattern_of

-- Is this model one of that entry? Without making the names of all its variants (vcl_furniture_data: vary).
local function holds(e, model)
    local vary, pattern = e.vary, e.pattern
    if not vary then
        for _, m in ipairs(e.models or {}) do if m == model then return true end end
        return false
    end
    local star = string.find(pattern, "*", 1, true)
    if not star then return pattern == model end
    local before, after = string.sub(pattern, 1, star - 1), string.sub(pattern, star + 1)
    if vary == "" then return model == before .. after end
    local letter = string.sub(model, star, star)
    return letter ~= "" and model == before .. letter .. after and string.find(vary, letter, 1, true) ~= nil
end

-- What we know of a model: { name, bb_min, bb_max, confirmed, models (its variants) }, or nil for a model
-- that is not in the catalog (kept and shown anyway by the runtime if the game knows it).
function C:def(model)
    if type(model) ~= "string" then return nil end
    local known = self.known[model]
    if known ~= nil then return known or nil end
    local found = false
    -- A variant whose size differs from its siblings has a row of its own, under its full name: that row wins
    -- over the starred row of the family.
    local key = pattern_of(model)
    for n = 1, key ~= model and 2 or 1 do
        local e = entry_of(self.data, n == 1 and model or key)
        if e and holds(e, model) then found = e end
        if found then break end
    end
    if self.known_count >= C.KEPT then self.known, self.known_count = {}, 0 end
    self.known[model], self.known_count = found, self.known_count + 1
    return found or nil
end

-- Seldom asked for: in vcl_furniture_catalog_more, loaded when they are asked for.
require("vcl_memory").parts(C, "vcl_furniture_catalog_more", { "categories", "subs", "entries", "next_variant", "search", "size_text", "size_short",
    "is_favorite", "favorite", "favorites", "used", "recents", "excluded", "exclude", "excluded_list", "label" })

return C
