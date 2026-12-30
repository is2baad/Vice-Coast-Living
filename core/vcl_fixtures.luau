-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL fixtures: what a piece of furniture IS for the rental life of a home. A home without a washing machine has no
-- broken washing machine, and a tenant who asks for a sofa gets one when a sofa is put down, not a cushion.
--
-- By the name of the model, read word by word ("prop_am_table_coffee_12a" = prop, am, table, coffee, 12a). A rule is
-- tried only when its word is one of them, the first rule of the list that fits wins, and false means "never": a bed
-- pillow is no bed, a table lamp is no table, a cupboard door is no cupboard. What the kitchens and the sinks look like
-- was checked on their 3D shapes (the kitchen units 01 to 05 and "low" hold a sink, office_kitchen_08 does not).
-- Checked against the whole catalogue (see vcl_fixtures.test). When in doubt a model is nothing: better a fault that
-- never happens than one on a thing nobody can find.
-- Logic only, no game call. Common subset of Luau and Lua 5.1.

local Fixtures = {}

Fixtures.KINDS = { "sink", "basin", "toilet", "shower", "bath", "fridge", "stove", "oven", "dishwasher", "washer", "tv", "lamp",
    "sofa", "armchair", "bed", "table", "desk", "chair", "storage", "ac", "computer" }

-- { word, pattern the whole name must hold (nil: the word is enough), kind }
local RULES = {
    -- never, whatever else the name says
    { "clutter", nil, false }, { "widget", nil, false }, { "tool", nil, false }, { "dog", nil, false }, { "animal", nil, false },
    { "homeless", nil, false }, { "medical", nil, false }, { "lounger", nil, false }, { "crib", nil, false },
    { "jewel", nil, false }, { "boxed", nil, false }, { "folded", nil, false }, { "barber", nil, false }, { "tattoo", nil, false },
    { "stadium", nil, false }, { "lifeguard", nil, false }, { "evac", nil, false }, { "tennis", nil, false }, { "pool", nil, false },
    { "bbq", nil, false }, { "beach", nil, false }, { "mirror", nil, false }, { "sign", nil, false }, { "photo", nil, false },
    -- lights: the ones that stand or hang in a room, not the spots, the tubes, the street or the garden
    { "heatlamp", nil, false }, { "tunnel", nil, false },
    { "light", "light_floor_%a", "lamp" }, { "light", "light_table_", "lamp" }, { "light", "_lamp_", "lamp" },
    { "light", "light_pendant_", "lamp" }, { "light", "light_chandelier_", "lamp" }, { "light", "light_semiflush_", "lamp" },
    { "light", "light_sconce_", "lamp" }, { "light", nil, false },
    { "candle", nil, false }, { "lamp", nil, "lamp" },
    -- bathroom
    { "toilet", "_toilet_%d", "toilet" },
    { "bath", "_bath_%d", "bath" }, { "bath", "_bath_low_", "bath" }, { "bathtub", nil, "bath" },
    { "shower", "_wall_shower_", "shower" }, { "shower", "shower_stall_door", "shower" }, { "shower", "shower_door", "shower" },
    { "shower", "_shower_%d", "shower" },
    { "sink", "^mint_sink_%d", "basin" }, { "sink", "^mint_sink_unit_", "basin" },
    -- kitchen
    { "sink", "^mint_sink_", "sink" }, { "sink", "_underbar_sink_", "sink" },
    { "kitchen", "^mint_kitchen_%d", "sink" }, { "kitchen", "^mint_kitchen_low_", "sink" }, { "kitchen", "office_kitchen_0[1-7]", "sink" },
    { "coldroom", nil, false }, { "base", nil, false }, { "fridge", nil, "fridge" },
    { "hood", nil, false }, { "cooker", nil, "stove" }, { "camping", "camping_stove", false }, { "stove", nil, "stove" }, { "oven", nil, "oven" },
    { "dishwasher", nil, "dishwasher" },
    { "washing", "washing_machine", "washer" }, { "washer", "laundry_washer", "washer" }, { "washer", "washer_ind", "washer" },
    -- machines
    { "tv", "_tv_%d", "tv" },
    { "aircon", "aircon_portable", "ac" }, { "aircon", "aircon_int", "ac" },
    { "pc", "_pc_%d", "computer" }, { "pc", "_pc_tower", "computer" },
    -- seats and beds
    { "sofa", "_1s$", "armchair" }, { "sofa", "_1s_", "armchair" }, { "sofa", nil, "sofa" }, { "couches", nil, "sofa" },
    { "bed", nil, "bed" },
    { "chair", "chair_arm_04b", "sofa" }, { "chair", "chair_arm_", "armchair" }, { "chair", "chair_club_", "armchair" },
    { "chair", "ball_chair", "armchair" }, { "chair", "chair_modern_38", "armchair" }, { "chair", "chair_modern_21", "armchair" },
    { "chair", "chair_modern_19", "armchair" }, { "chair", "chair_wicker_08a", "armchair" },
    { "chair", nil, "chair" }, { "stool", nil, "chair" },
    -- desks, before tables and laptops
    { "desk", "_desk_cheap", "desk" }, { "desk", "_desk_metal", "desk" }, { "desk", "_desk_office", "desk" }, { "desk", "_desk_wood", "desk" },
    { "desk", "_desk_ornate", "desk" }, { "desk", "apt1b_desk", "desk" }, { "desk", nil, false },
    { "bag", nil, false }, { "laptop", nil, "computer" },
    { "table", "table_plastic_03b", false }, { "roundtable", nil, "table" }, { "table", nil, "table" },
    -- somewhere to put things away: no doors of cupboards, no shop, garage or warehouse racks
    { "door", nil, false }, { "tyres", nil, false }, { "warehouse", nil, false }, { "grocery", nil, false }, { "com", nil, false },
    { "conv", nil, false }, { "garage", nil, false }, { "autoproducts", nil, false }, { "forecourt", nil, false },
    { "crate", nil, false }, { "server", nil, false }, { "trophy", nil, false }, { "cctv", nil, false }, { "menu", nil, false },
    { "hanging", nil, false }, { "coldstorage", nil, false }, { "filler", nil, false }, { "tarp", nil, false },
    { "scaffold", nil, false }, { "lumber", nil, false }, { "garden", nil, false }, { "poolcue", nil, false }, { "bike", nil, false },
    { "paper", nil, false }, { "trolley", nil, false }, { "condiment", nil, false }, { "ffl", nil, false }, { "crisp", nil, false },
    { "kitchenmessy", nil, false }, { "retail", nil, false }, { "mini", nil, false }, { "boxes", nil, false }, { "h", nil, false },
    { "shelf", "shelf_metal_0[2-9]", false }, { "shelf", "shelf_metal_13", false }, { "shelf", "shelf_glass_", false },
    { "cupboard", "cupboard_wall", false }, { "drawer", "drawer_bk04", false },
    { "wardrobe", nil, "storage" }, { "cabinet", nil, "storage" }, { "oldcabinet", nil, "storage" }, { "cupboard", nil, "storage" },
    { "sideboard", nil, "storage" }, { "drawer", nil, "storage" }, { "drawers", nil, "storage" }, { "dresser", nil, "storage" },
    { "bookcase", nil, "storage" }, { "shelf", nil, "storage" }, { "shelves", nil, "storage" }, { "shelving", nil, "storage" },
}

local BY = {}
for n, r in ipairs(RULES) do
    BY[r[1]] = BY[r[1]] or {}
    table.insert(BY[r[1]], { n = n, find = r[2], kind = r[3] })
end

-- The equipment a model is, or nil.
function Fixtures.kind(model)
    if type(model) ~= "string" then return nil end
    local best, kind = nil, nil
    for word in string.gmatch(model, "[^_]+") do
        for _, r in ipairs(BY[word] or {}) do
            if (best == nil or r.n < best) and (r.find == nil or string.find(model, r.find)) then best, kind = r.n, r.kind end
        end
    end
    return kind or nil
end

-- Where the tap of a sink is, from the origin of its model: { along, away from the wall }, metres. Only the wide ones: the
-- origin of the others is within a hand of their tap. Measured on their 3D shapes. With several taps: the one nearest the middle.
Fixtures.TAPS = {
    mint_kitchen_01a = { -0.89, -0.18 }, mint_kitchen_low_01a = { 0.20, -0.18 },
    mint_office_kitchen_01a = { -1.25, -0.17 }, mint_office_kitchen_02a = { -0.43, -0.17 }, mint_office_kitchen_03a = { -0.26, -0.19 },
    mint_office_kitchen_04a = { 0.56, -0.15 }, mint_office_kitchen_05a = { -0.50, -0.19 },
    mint_sink_04a = { 0.45, -0.2 }, mint_sink_unit_03a = { 0.45, -0.2 }, mint_sink_unit_07a = { 0.44, -0.2 }, mint_sink_unit_08a = { -0.51, -0.18 },
    mint_sink_steel_02a = { 0.39, -0.12 },
    mint_underbar_sink_01a = { 0.62, -0.3 }, mint_underbar_sink_01b = { -0.61, -0.3 }, mint_underbar_sink_01c = { -0.62, -0.3 },
}
function Fixtures.tap(model)
    local t = Fixtures.TAPS[model]
    return t and t[1] or 0, t and t[2] or 0
end

-- items: { { model = ..., ... }, ... } (or names). Returns { { kind, model, item, index }, ... } in the same order: only what
-- is an equipment. A name is looked at once, however many times it is there.
function Fixtures.list(items)
    local out, known = {}, {}
    for i, it in ipairs(type(items) == "table" and items or {}) do
        local model = type(it) == "table" and it.model or it
        if type(model) == "string" then
            local k = known[model]
            if k == nil then
                k = Fixtures.kind(model) or false
                known[model] = k
            end
            if k then out[#out + 1] = { kind = k, model = model, item = it, index = i } end
        end
    end
    return out
end

-- { [kind] = how many }
function Fixtures.count(items)
    local out = {}
    for _, f in ipairs(Fixtures.list(items)) do out[f.kind] = (out[f.kind] or 0) + 1 end
    return out
end

return require("vcl_memory").page("vcl_fixtures", Fixtures)
