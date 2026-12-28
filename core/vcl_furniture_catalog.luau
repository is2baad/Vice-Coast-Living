-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL Interiors catalog: reads the generated data (vcl_furniture_data) and answers the menu and the editor.
-- Also keeps the player's own lists: favourites, recently used, and models he reported as broken.
-- The data stays the few texts it is made of (vcl_furniture_data): an index of its 6 000 rows and the rows already read
-- took more than 1 MiB of the 16 the script has. A model is looked for in the texts, one plain search each, and what was
-- found is kept for the last C.KEPT models asked. The rows of a sub-category belong to who asked for them.
-- Common subset of Luau and Lua 5.1. Tested outside the game.

local C = {}
C.__index = C

C.RECENT = 12
C.FAVORITES = 60
C.SEARCH_MAX = 60
C.KEPT = 256            -- models whose entry is kept: more than the most varied home asks for every tick

-- data: the table returned by vcl_furniture_data, or one of the same shape whose sub-categories hold plain `items` and
-- that has neither find nor search. prefs: { get(key), set(key, value) } or nil.
-- selection (optional): one more category, shown first (vcl_selection_data). Its models are all in data too, so
-- searching, variants and labels go on using the whole catalog.
function C.new(data, prefs, selection)
    local self = setmetatable({}, C)
    self.data = data
    self.prefs = prefs
    self.selection = selection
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

local function numbers(text)
    local a, b, c = text:match("^(-?%d+),(-?%d+),(-?%d+)$")
    if not a then return nil end
    return { tonumber(a) / 100, tonumber(b) / 100, tonumber(c) / 100 }
end

-- One catalog row as a text (vcl_selection_data, or plain data) -> { pattern, name, models = { ... }, bb_min, bb_max, confirmed }.
local function parse(row)
    local pattern, letters, name, lo, hi, flag = row:match("^([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)$")
    if not pattern then return nil end
    local e = { pattern = pattern, name = name, bb_min = numbers(lo), bb_max = numbers(hi), confirmed = flag == "g", models = {} }
    if not e.bb_min or not e.bb_max then return nil end
    if letters == "" or not pattern:find("*", 1, true) then
        e.models[1] = (pattern:gsub("%*", ""))
    else
        for i = 1, #letters do
            e.models[i] = (pattern:gsub("%*", letters:sub(i, i)))
        end
    end
    return e
end

function C:categories()
    local out = {}
    local function add(c)
        local n = 0
        for _, s in ipairs(c.subs) do n = n + (s.count or #s.items) end
        out[#out + 1] = { id = c.id, name = c.name, count = n }
    end
    if self.selection then add(self.selection) end
    for _, c in ipairs(self.data.categories) do add(c) end
    return out
end

local function category(self, id)
    if self.selection and self.selection.id == id then return self.selection end
    for _, c in ipairs(self.data.categories) do
        if c.id == id then return c end
    end
    return nil
end

function C:subs(cat)
    local c = category(self, cat)
    local out = {}
    for _, s in ipairs(c and c.subs or {}) do
        out[#out + 1] = { id = s.id, name = s.name, count = s.count or #s.items }
    end
    return out
end

-- Entries of one sub-category, models the player excluded left out.
function C:entries(cat, sub)
    local c = category(self, cat)
    local out = {}
    for _, s in ipairs(c and c.subs or {}) do
        if s.id == sub then
            for _, row in ipairs(s.at and self.data.entries(c, s) or s.items) do
                local e = type(row) == "table" and row or parse(row)
                if e and (not self.bad[1] or not self:excluded(e.models[1])) then out[#out + 1] = e end
            end
        end
    end
    return out
end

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
        for _, m in ipairs(e and e.models or {}) do
            if m == model then found = e end
        end
        if found then break end
    end
    if self.known_count >= C.KEPT then self.known, self.known_count = {}, 0 end
    self.known[model], self.known_count = found, self.known_count + 1
    return found or nil
end

-- The next variant of a model (colour or finish), or the model itself when it has none.
function C:next_variant(model, back)
    local e = self:def(model)
    if not e or #e.models < 2 then return model end
    for i, m in ipairs(e.models) do
        if m == model then return e.models[(i + (back and #e.models - 2 or 0)) % #e.models + 1] end
    end
    return model
end

-- Entries whose model name holds the text (case ignored, spaces as "_"; labels are made of the same words).
-- At most SEARCH_MAX. One plain search per row: the catalog is too long for more inside one callback.
function C:search(text)
    local out = {}
    text = (tostring(text or ""):lower():gsub("%s+", "_"))
    if #text < 2 then return out end
    local rows = {}
    -- (as many more as the player excluded: they are left out below)
    if self.data.search then rows = self.data.search(text, C.SEARCH_MAX + #self.bad)
    else
        for _, c in ipairs(self.data.categories) do
            for _, s in ipairs(c.subs) do
                for _, row in ipairs(s.items) do
                    local at = string.find(row, text, 1, true)
                    if at and at < (string.find(row, "|", 1, true) or 0) then rows[#rows + 1] = row end
                end
            end
        end
    end
    for _, row in ipairs(rows) do
        local e = type(row) == "table" and row or parse(row)
        if e and not self:excluded(e.models[1]) then
            out[#out + 1] = e
            if #out >= C.SEARCH_MAX then break end
        end
    end
    return out
end

-- "W 2.00 x D 0.90 x H 0.80 m" for the menu.
function C.size_text(e)
    if not e or not e.bb_min then return "" end
    local function m(i) return string.format("%.2f", e.bb_max[i] - e.bb_min[i]) end
    return "W " .. m(1) .. " x D " .. m(2) .. " x H " .. m(3) .. " m"
end

-- "200x90x80" (centimetres) for a menu label.
function C.size_short(e)
    if not e or not e.bb_min then return "" end
    local function cm(i) return tostring(math.floor((e.bb_max[i] - e.bb_min[i]) * 100 + 0.5)) end
    return cm(1) .. "x" .. cm(2) .. "x" .. cm(3)
end

local function position(list, model)
    for i, m in ipairs(list) do
        if m == model then return i end
    end
    return nil
end

local function store(self, key, list)
    if self.prefs then self.prefs.set(key, list) end
end

function C:is_favorite(model) return position(self.fav, model) ~= nil end

function C:favorite(model, on)
    local at = position(self.fav, model)
    if on and not at then
        if #self.fav >= C.FAVORITES then return false end
        self.fav[#self.fav + 1] = model
    elseif not on and at then
        table.remove(self.fav, at)
    end
    store(self, "favorites", self.fav)
    return true
end

function C:favorites()
    local out = {}
    for i, m in ipairs(self.fav) do out[i] = m end
    return out
end

-- The model was just placed: most recent first.
function C:used(model)
    local at = position(self.recent, model)
    if at then table.remove(self.recent, at) end
    table.insert(self.recent, 1, model)
    while #self.recent > C.RECENT do table.remove(self.recent) end
    store(self, "recents", self.recent)
end

function C:recents()
    local out = {}
    for i, m in ipairs(self.recent) do out[i] = m end
    return out
end

-- A model the player reported as broken is hidden from the catalog until he puts it back.
function C:excluded(model) return position(self.bad, model) ~= nil end

function C:exclude(model, on)
    local at = position(self.bad, model)
    if on and not at then self.bad[#self.bad + 1] = model
    elseif not on and at then table.remove(self.bad, at) end
    store(self, "excluded", self.bad)
end

function C:excluded_list()
    local out = {}
    for i, m in ipairs(self.bad) do out[i] = m end
    return out
end

-- A label for any model, in the catalog or not.
function C:label(model)
    local e = self:def(model)
    if not e then return model end
    if #e.models > 1 then
        local at = position(e.models, model) or 1
        return e.name .. " (" .. at .. "/" .. #e.models .. ")"
    end
    return e.name
end

return C
