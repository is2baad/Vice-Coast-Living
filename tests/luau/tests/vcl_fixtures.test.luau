-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- What the pieces of the catalogue are for the rental life of a home: every model name of the real catalogue is read.
-- T.wait(1) gives the script a fresh budget (VISE stops a callback after 120 000 steps).
local T = require("vise_test")
local Fixtures = require("vcl_fixtures")

-- Every model of the catalogue: fn(model, sub-category). Returns how many rows and how many models.
local function every(fn)
    local n, models = 0, 0
    do
        for _, c in ipairs(require("vcl_furniture_data").categories) do
            for _, s in ipairs(c.subs) do
                for _, row in ipairs(s.items) do
                    n += 1
                    if n % 100 == 0 then T.wait(1) end
                    local pattern, letters = string.match(row, "^([^|]*)|([^|]*)")
                    for i = 1, math.max(1, #letters) do
                        models += 1
                        fn((string.gsub(pattern, "%*", string.sub(letters, i, i))), s.id)
                    end
                end
            end
        end
    end
    return n, models
end

T.test("the taps of the wide sinks: each is a sink of the catalogue, and its tap is on it", function()
    local rows, seen = {}, 0
    for _, c in ipairs(require("vcl_furniture_data").categories) do
        for _, s in ipairs(c.subs) do
            for _, row in ipairs(s.items) do
                seen += 1
                if seen % 200 == 0 then T.wait(1) end
                local pattern, letters, _, lo, hi = string.match(row, "^([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)")
                if string.find(pattern, "sink", 1, true) or string.find(pattern, "kitchen", 1, true) then
                    for i = 1, math.max(1, #letters) do rows[(string.gsub(pattern, "%*", string.sub(letters, i, i)))] = { lo, hi } end
                end
            end
        end
    end
    T.wait(1)
    local n = 0
    for model, at in pairs(Fixtures.TAPS) do
        n += 1
        local k = Fixtures.kind(model)
        T.truthy(k == "sink" or k == "basin", model .. " is " .. tostring(k))
        T.truthy(rows[model], model .. " is not in the catalogue")
        local ax, ay = string.match(rows[model][1], "^(-?[%d%.]+),(-?[%d%.]+)")
        local bx, by = string.match(rows[model][2], "^(-?[%d%.]+),(-?[%d%.]+)")
        T.truthy(at[1] * 100 > tonumber(ax) and at[1] * 100 < tonumber(bx) and at[2] * 100 > tonumber(ay) and at[2] * 100 < tonumber(by), model .. ": beside it")
    end
    T.truthy(n >= 15)
    local x, y = Fixtures.tap("mint_sink_01")
    T.truthy(x == 0 and y == 0, "the others: their origin is at the tap")
end)

T.test("the whole catalogue: how many models of each kind, and none in a place where it cannot be", function()
    local by, wrong = {}, {}
    -- Where each kind may be found. Anything else is a false match.
    local where = {
        sink = "units structures bar", basin = "sinks", toilet = "toilets", shower = "showers", bath = "bathtubs dressing",
        fridge = "fridges bar restaurant", stove = "appliances utensils", oven = "appliances", dishwasher = "appliances", washer = "appliances units",
        tv = "televisions", lamp = "table_lamps ceiling_lights wall_lights", sofa = "sofas armchairs", armchair = "armchairs sofas chairs",
        bed = "beds", table = "tables coffee_tables living_other restaurant electronics", desk = "office_furniture",
        chair = "chairs stools linen", ac = "fixtures electronics", computer = "computers",
        storage = "shelves linen wardrobes drawers units service bath_storage accessories office_furniture dressing garden shop_fittings bar restaurant living_other",
    }
    local rows, models = every(function(model, sub)
        local k = Fixtures.kind(model)
        if k then
            by[k] = (by[k] or 0) + 1
            if not string.find(" " .. where[k] .. " ", " " .. sub .. " ", 1, true) then table.insert(wrong, k .. ":" .. sub .. ":" .. model) end
        end
    end)
    local list = {}
    for _, k in ipairs(Fixtures.KINDS) do
        T.truthy((by[k] or 0) > 0, k .. " is nowhere in the catalogue")
        table.insert(list, k .. "=" .. by[k])
    end
    vise.log("FIXTURES|" .. table.concat(list, " "))
    T.equal(rows, 6247)
    T.equal(models, 6975)
    T.equal(table.concat(wrong, " "), "")
end)

T.test("names that look like something and are not", function()
    for _, m in ipairs({ "prop_am_bedpillow_01a", "prop_am_dog_bed_01a", "prop_am_bed_animal_m_01a", "prop_am_homeless_bed_01a",
        "prop_am_bed_medical_01a", "prop_am_bed_crib_01a", "prop_am_lounger_bed_01a", "prop_am_bedroom_mirror_01a",
        "prop_am_pathlight_01a", "prop_am_light_beacon_01a", "prop_am_bar_clamps_01a", "prop_am_light_heatlamp_01a",
        "prop_am_light_under_cabinet_01a", "prop_am_light_floor_01a", "prop_am_light_track_04_b",
        "prop_am_turntable_01a", "prop_am_tablet_01a", "prop_am_inflatable_01a", "prop_am_pool_table_01a", "prop_am_table_tennis_01a",
        "prop_am_microphone_tabletop_02a", "prop_am_tool_table_01a", "prop_am_aircon_control_01a", "mint_aircon_vent_01a",
        "prop_am_tv_stand_01a", "prop_am_tv_remote_01a", "prop_am_tv_boxed_01a", "prop_am_tv_menu_01a", "prop_am_cooker_hood_01a",
        "prop_am_hairdryer_01a", "prop_am_dryer_01a", "prop_am_pressurewasher_electric_01a", "prop_am_window_washer_01a",
        "prop_am_toilet_brush_01a", "prop_am_toiletroll_01a", "mint_toilet_stall_01a", "mint_toilet_urinal_01a", "mint_sign_toilet_01a",
        "mint_bath_tap_01a", "mint_bathmat_01a", "mint_shower_curtain_01a", "mint_shower_basket_02a", "prop_am_beach_shower_01a",
        "prop_am_desk_blotter_01a", "prop_am_phone_desk_01a", "prop_am_desktop_holder_01a", "prop_am_fan_desk_02a", "prop_am_clutter_desk_01a",
        "prop_am_bag_laptop_01a", "prop_am_pc_mouse_01a", "prop_am_cupboard_door_nb15b_01a", "prop_am_door_sink_lo_int101_01a",
        "prop_am_cupboard_kitchenmessy_sink_01a", "mint_bk04_fridge_coldroom_01", "prop_am_shelf_warehouse_01a", "prop_am_cushion_01a",
        "mint_office_kitchen_08a", "mint_kitchen_units_01a", "", "sofa_", "a|b" }) do
        T.equal(Fixtures.kind(m), m == "sofa_" and "sofa" or nil, m)
    end
    T.equal(Fixtures.kind(nil), nil)
    T.equal(Fixtures.kind(12), nil)
end)

T.test("the pieces of the VCL selection and of the plans are what they look like", function()
    for m, k in pairs({ mint_kitchen_01a = "sink", mint_kitchen_low_01a = "sink", mint_office_kitchen_03a = "sink", mint_sink_steel_03a = "sink",
        mint_sink_03a = "basin", mint_sink_unit_08a = "basin", mint_toilet_05a = "toilet", mint_shower_stall_door_01a_l = "shower",
        mint_bath_01a = "bath", prop_am_bathtub_nm16_apt1b_01a = "bath", prop_am_fridge_nb15b_hot1b_01a = "fridge", prop_am_cooker_02a = "stove",
        prop_am_oven_convection_01a = "oven", prop_am_dishwasher_01a = "dishwasher", prop_am_washing_machine_01a = "washer", prop_am_tv_10a = "tv",
        prop_am_light_table_02a = "lamp", prop_am_light_floor_arc_01a = "lamp", prop_am_sofa_38c_l = "sofa", prop_am_sofa_11a_1s = "armchair",
        prop_am_chair_arm_04b = "sofa", prop_am_chair_modern_21a = "armchair", prop_am_bed_queen_03a = "bed", prop_am_table_dining_26a = "table",
        prop_am_table_console_08a = "table", prop_am_desk_office_03a = "desk", prop_am_desk_office_laptop_01a = "desk", prop_am_laptop_01a = "computer",
        prop_am_chair_office_06a = "chair", prop_am_chair_stool_46a = "chair", mint_wardrobe_wooden_01a = "storage",
        prop_am_drawers_unit_01a = "storage", mint_shelving_unit_02a = "storage", mint_sideboard_wood_02a = "storage", prop_am_aircon_int_02a = "ac" }) do
        T.equal(Fixtures.kind(m), k, m)
    end
end)

T.test("a home: counted and listed, whatever is in the list", function()
    local items = { { model = "prop_am_sofa_07a_3s", x = 1 }, { model = "prop_am_cushion_01a" }, { model = "prop_am_tv_10a" },
        { model = "prop_am_sofa_07a_3s", x = 5 }, {}, "prop_am_fridge_03a" }
    local n = Fixtures.count(items)
    T.equal(n.sofa, 2)
    T.equal(n.tv, 1)
    T.equal(n.fridge, 1)
    T.equal(n.bed, nil)
    local l = Fixtures.list(items)
    T.equal(#l, 4)
    T.equal(l[3].kind, "sofa")
    T.equal(l[3].item.x, 5)
    T.equal(l[3].index, 4)
    T.equal(next(Fixtures.count(nil)), nil)
end)

return T.run and T.run() or nil
