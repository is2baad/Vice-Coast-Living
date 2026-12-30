-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_furniture_catalog that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local C = require("vcl_furniture_catalog")
local Page = {}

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
Page.parse = parse
function Page.categories(self)
    local out = {}
    local function add(c)
        local n = 0
        for _, s in ipairs(c.subs) do n = n + (s.count or #s.items) end
        out[#out + 1] = { id = c.id, name = c.name, count = n }
    end
    local first = self.selection()
    if first then add(first) end
    for _, c in ipairs(self.data.categories) do add(c) end
    return out
end
local function category(self, id)
    local first = self.selection()
    if first and first.id == id then return first end
    for _, c in ipairs(self.data.categories) do
        if c.id == id then return c end
    end
    return nil
end
function Page.subs(self, cat)
    local c = category(self, cat)
    local out = {}
    for _, s in ipairs(c and c.subs or {}) do
        out[#out + 1] = { id = s.id, name = s.name, count = s.count or #s.items }
    end
    return out
end
-- Entries of one sub-category, models the player excluded left out.
function Page.entries(self, cat, sub)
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
-- The next variant of a model (colour or finish), or the model itself when it has none.
function Page.next_variant(self, model, back)
    local e = self:def(model)
    if not e or #e.models < 2 then return model end
    for i, m in ipairs(e.models) do
        if m == model then return e.models[(i + (back and #e.models - 2 or 0)) % #e.models + 1] end
    end
    return model
end
-- Entries whose model name holds the text (case ignored, spaces as "_"; labels are made of the same words).
-- At most SEARCH_MAX. One plain search per row: the catalog is too long for more inside one callback.
function Page.search(self, text)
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
function Page.size_text(e)
    if not e or not e.bb_min then return "" end
    local function m(i) return string.format("%.2f", e.bb_max[i] - e.bb_min[i]) end
    return "W " .. m(1) .. " x D " .. m(2) .. " x H " .. m(3) .. " m"
end
-- "200x90x80" (centimetres) for a menu label.
function Page.size_short(e)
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
function Page.is_favorite(self, model) return position(self.fav, model) ~= nil end
function Page.favorite(self, model, on)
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
function Page.favorites(self)
    local out = {}
    for i, m in ipairs(self.fav) do out[i] = m end
    return out
end
-- The model was just placed: most recent first.
function Page.used(self, model)
    local at = position(self.recent, model)
    if at then table.remove(self.recent, at) end
    table.insert(self.recent, 1, model)
    while #self.recent > C.RECENT do table.remove(self.recent) end
    store(self, "recents", self.recent)
end
function Page.recents(self)
    local out = {}
    for i, m in ipairs(self.recent) do out[i] = m end
    return out
end
-- A model the player reported as broken is hidden from the catalog until he puts it back.
function Page.excluded(self, model) return position(self.bad, model) ~= nil end
function Page.exclude(self, model, on)
    local at = position(self.bad, model)
    if on and not at then self.bad[#self.bad + 1] = model
    elseif not on and at then table.remove(self.bad, at) end
    store(self, "excluded", self.bad)
end
function Page.excluded_list(self)
    local out = {}
    for i, m in ipairs(self.bad) do out[i] = m end
    return out
end
-- A label for any model, in the catalog or not.
function Page.label(self, model)
    local e = self:def(model)
    if not e then return model end
    if #e.models > 1 then
        local at = position(e.models, model) or 1
        return e.name .. " (" .. at .. "/" .. #e.models .. ")"
    end
    return e.name
end

return require("vcl_memory").page("vcl_furniture_catalog_more", Page)
