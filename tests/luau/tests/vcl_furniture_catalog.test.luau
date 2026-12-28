-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The furniture catalog: the generated data as shipped, and the player's own lists.
local T = require("vise_test")
local Catalog = require("vcl_furniture_catalog")
local Data = require("vcl_furniture_data")

local function prefs()
    local kept = {}
    return { get = function(k) return kept[k] end, set = function(k, v) kept[k] = v end }, kept
end

T.test("the shipped catalog has the thirteen categories, in the menu order, none empty", function()
    T.wait(1)
    local c = Catalog.new(Data)
    local names = {}
    for i, cat in ipairs(c:categories()) do
        names[i] = cat.name
        T.truthy(cat.count > 0)
        T.truthy(#c:subs(cat.id) > 0)
    end
    T.equal(table.concat(names, "|"), "Living room|Bedroom|Kitchen|Bathroom|Office|Decoration|Lighting|Outdoor|Leisure|Storage|Bar and shop|Garage|Construction")
end)

T.test("every row of the shipped catalog parses: a name, a real size (flat models allowed), model names in lower case", function()
    T.wait(1)
    local c = Catalog.new(Data)
    local rows, models = 0, 0
    for _, cat in ipairs(c:categories()) do
        T.wait(1)
        for _, sub in ipairs(c:subs(cat.id)) do
            local list = c:entries(cat.id, sub.id)
            T.equal(#list, sub.count)
            for _, e in ipairs(list) do
                rows += 1
                models += #e.models
                -- Flat models are real (27 rugs, wall mirrors and panels have no thickness on one axis in the
                -- survey): a row must have no negative size and at least two real dimensions.
                local thick = 0
                for i = 1, 3 do
                    if e.bb_max[i] < e.bb_min[i] then error("negative size: " .. e.pattern) end
                    if e.bb_max[i] > e.bb_min[i] then thick += 1 end
                end
                if e.name == "" or thick < 2 or #e.models < 1 or e.models[1]:find("[^a-z0-9_]") then
                    error("bad row: " .. e.pattern)
                end
            end
        end
    end
    T.equal(rows, Data.rows)
    T.equal(models, Data.models)
end)

T.test("only models this project saw standing in the game are marked as seen in game", function()
    T.wait(1)
    local c = Catalog.new(Data)
    local seen = {}
    for _, cat in ipairs(c:categories()) do
        T.wait(1)
        for _, sub in ipairs(c:subs(cat.id)) do
            for _, e in ipairs(c:entries(cat.id, sub.id)) do
                if e.confirmed then seen[#seen + 1] = e.models[1] end
            end
        end
    end
    table.sort(seen)
    T.equal(table.concat(seen, " "), "mint_doorframe_1m1_02a prefab_am_fakeint_house_8_5m prefab_am_wall_partition_02a prop_am_code_block_5x5")
    T.equal(Data.confirmed, 4)
end)

T.test("a model is found by its name, with its variants; an unknown model gives nil", function()
    T.wait(1)
    local c = Catalog.new(Data)
    local e = c:def("prop_am_chair_arm_10b")
    T.truthy(e ~= nil)
    T.equal(#e.models, 2)
    T.equal(e.models[1], "prop_am_chair_arm_10a")
    T.near(e.bb_max[3], 0.80, 1e-9)
    T.equal(c:next_variant("prop_am_chair_arm_10a"), "prop_am_chair_arm_10b")
    T.equal(c:next_variant("prop_am_chair_arm_10b"), "prop_am_chair_arm_10a")
    T.equal(c:next_variant("prop_am_chair_arm_01a"), "prop_am_chair_arm_01a")
    T.equal(c:def("prop_that_does_not_exist"), nil)
    T.equal(c:label("prop_that_does_not_exist"), "prop_that_does_not_exist")
    T.truthy(c:label("prop_am_chair_arm_10b"):find("(2/2)", 1, true) ~= nil)
    T.equal(Catalog.size_text(e), "W 0.76 x D 0.66 x H 0.80 m")
    T.equal(Catalog.size_short(e), "76x66x80")
end)

T.test("search finds by model name (case ignored, spaces as underscores), and is capped", function()
    T.wait(1)
    local c = Catalog.new(Data)
    T.equal(#c:search("x"), 0)
    local found = c:search("Chair Arm")
    T.truthy(#found > 5)
    T.truthy(#c:search("chair") == Catalog.SEARCH_MAX)
    T.truthy(#c:search("PROP_AM_BBQ") > 0)
end)

T.test("favourites, recents and reported models are kept, bounded, and survive a restart", function()
    T.wait(1)
    local p = prefs()
    local c = Catalog.new(Data, p)
    T.truthy(c:favorite("prop_am_bbq_01a", true))
    c:favorite("prop_am_bbq_01a", true)
    T.equal(#c:favorites(), 1)
    T.truthy(c:is_favorite("prop_am_bbq_01a"))
    for i = 1, 20 do c:used("model_" .. i) end
    c:used("model_15")
    local r = c:recents()
    T.equal(#r, Catalog.RECENT) T.equal(r[1], "model_15") T.equal(r[2], "model_20")
    c:exclude("prop_am_chair_arm_01a", true)
    local again = Catalog.new(Data, p)
    T.truthy(again:is_favorite("prop_am_bbq_01a"))
    T.equal(again:recents()[1], "model_15")
    T.truthy(again:excluded("prop_am_chair_arm_01a"))
    local shown = false
    for _, e in ipairs(again:entries("living", "armchairs")) do
        if e.models[1] == "prop_am_chair_arm_01a" then shown = true end
    end
    T.equal(shown, false)
    again:exclude("prop_am_chair_arm_01a", false)
    T.equal(#again:excluded_list(), 0)
    again:favorite("prop_am_bbq_01a", false)
    T.equal(#again:favorites(), 0)
    for i = 1, Catalog.FAVORITES do again:favorite("m" .. i, true) end
    T.equal(again:favorite("one_too_many", true), false)
end)

T.test("damaged preferences are ignored, not trusted", function()
    T.wait(1)
    local p = { get = function(k) return k == "favorites" and { 1, "ok_model", {} } or "nonsense" end, set = function() end }
    local c = Catalog.new(Data, p)
    T.equal(#c:favorites(), 1)
    T.equal(#c:recents(), 0)
end)

T.test("a variant with a size of its own is found under its full name, with its own box, not the family's", function()
    T.wait(1)
    local data = { categories = { { id = "living", name = "Living room", subs = { { id = "sofas", name = "Sofas", items = {
        "prop_am_sofa_90*_3s|abc|Sofa 90 3s|-100,-45,0|100,45,80|",
        "prop_am_sofa_90d_3s||Sofa 90d 3s|-160,-45,0|160,45,80|",
    } } } } } }
    local c = Catalog.new(data)
    local family, own = c:def("prop_am_sofa_90b_3s"), c:def("prop_am_sofa_90d_3s")
    T.equal(#family.models, 3)
    T.equal(family.bb_max[1], 1.0)
    T.equal(#own.models, 1)
    T.equal(own.bb_max[1], 1.6)
    T.equal(c:def("prop_am_sofa_90e_3s"), nil)
    -- the shipped catalog: a string of lights of 1 m is not sized like its 8 m sibling
    local shipped = Catalog.new(Data)
    while not shipped:warm(1000) do T.wait(1) end
    local long, short = shipped:def("prop_am_festoonlight_01a"), shipped:def("prop_am_festoonlight_01d")
    T.truthy(long and short)
    T.truthy(long.bb_max[1] > 7 and short.bb_max[1] < 1.5)
end)

T.test("the VCL selection comes first; every model of it is in the catalog, with the same size, none twice", function()
    T.wait(1)
    local Selection = require("vcl_selection_data")
    local c = Catalog.new(Data, nil, Selection)
    T.equal(c:categories()[1].name, "VCL selection")
    T.equal(#c:categories(), 14)
    local seen, n = {}, 0
    for _, sub in ipairs(c:subs("selection")) do
        T.wait(1)
        local list = c:entries("selection", sub.id)
        T.equal(#list, sub.count)
        T.truthy(#list > 0)
        for _, e in ipairs(list) do
            local m = e.models[1]
            T.equal(seen[m], nil)
            seen[m] = e
            n += 1
            T.equal(e.confirmed, true)
        end
    end
    T.equal(c:categories()[1].count, n)
    T.truthy(n >= 50)
    repeat T.wait(1) until c:warm(400)
    local k = 0
    for m, e in pairs(seen) do
        k += 1
        if k % 20 == 0 then T.wait(1) end
        local whole = c:def(m)
        T.truthy(whole ~= nil and whole ~= e)       -- the whole catalog still answers, with its variants
        for i = 1, 3 do
            T.near(whole.bb_min[i], e.bb_min[i], 0.001)
            T.near(whole.bb_max[i], e.bb_max[i], 0.001)
        end
    end
    T.equal(#Catalog.new(Data):categories(), 13)
end)
