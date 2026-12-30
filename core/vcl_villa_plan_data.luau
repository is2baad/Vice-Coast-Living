-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL villa plan, its data: the models with their measures, the panels with openings, the fences and the three villas.
-- Tables only. [OFFLINE] The plain concrete, its low panel, the bay and the glass were seen in game ; the rest was not.

local D = {}

-- lo, hi: the game's own box around the origin (metres). seen, proud: as in vcl_parking_plan_data. name: for a sentence.
D.MODELS = {
    panel = { model = "prefab_sqr_concretewall_wall_04", lo = { -0.157, -4.024, 0 }, hi = { 0.157, 4.024, 4.102 }, name = "a concrete panel", seen = { -3.929, 4.017, 0.013, 3.992 } },
    square = { model = "prefab_sqr_concretewall_square", lo = { -0.154, -2.129, 0 }, hi = { 0.154, 2.129, 4.101 }, name = "a concrete panel", seen = { -2.034, 2.122, 0.013, 3.992 } },
    half = { model = "prefab_sqr_concretewall_half", lo = { -0.155, -2.129, 0 }, hi = { 0.155, 2.129, 1.406 }, name = "a low concrete panel", seen = { -2.034, 2.122, 0.013, 1.393 } },
    door_window = { model = "prefab_sqr_concretewall_wall_02", lo = { -0.157, -4.024, 0 }, hi = { 0.157, 4.024, 4.102 }, name = "a wall with a door", seen = { -3.929, 4.017, 0.013, 3.992 } },
    windows = { model = "prefab_sqr_concretewall_wall_05", lo = { -0.156, -4.024, 0 }, hi = { 0.156, 4.024, 4.102 }, name = "a wall with windows", seen = { -3.929, 4.017, 0.013, 3.992 } },
    slots = { model = "prefab_sqr_concretewall_wall_08", lo = { -0.156, -4.044, -0.001 }, hi = { 0.157, 4.044, 4.102 }, name = "a wall with tall windows", seen = { -3.95, 4.022, 0.013, 3.992 } },
    bay = { model = "prop_am_door_res_sliding_03a_frame", lo = { 0, -0.064, 0 }, hi = { 4.026, 0.064, 2.8 }, name = "a sliding bay", along = "x" },
    bay_l = { model = "prop_am_door_res_sliding_03a_l", lo = { 0, -0.1, 0 }, hi = { 1.104, 0.1, 2.719 }, name = "a sliding door" },
    bay_r = { model = "prop_am_door_res_sliding_03a_r", lo = { -1.104, -0.1, 0 }, hi = { 0, 0.1, 2.719 }, name = "a sliding door" },
    pane = { model = "glass_frag_bk04_apt_3m_2m95", lo = { -1.5, -0.05, 0 }, hi = { 1.5, 0.05, 2.95 }, name = "a pane of glass" },
    guard = { model = "glass_frag_bk04_apt_2m_1m", lo = { -1, -0.034, -0.034 }, hi = { 1, 0.039, 1.039 }, name = "a glass guard" },
    guard_1 = { model = "glass_frag_bk04_apt_1m_1m", lo = { -0.5, -0.034, -0.034 }, hi = { 0.5, 0.039, 1.039 }, name = "a glass guard" },
    guard_05 = { model = "glass_frag_bk04_apt_m5_1m", lo = { -0.25, -0.034, -0.034 }, hi = { 0.25, 0.039, 1.039 }, name = "a glass guard" },
    frame = { model = "mint_doorframe_1m1_02a", lo = { -0.61, -0.033, 0 }, hi = { 0.611, 0.033, 2.261 }, name = "a door frame" },
    leaf = { model = "mint_door_26a_1m1_xx_b", lo = { -0.007, -0.112, 0 }, hi = { 1.101, 0.112, 2.2 }, name = "a door" },
    roller = { model = "prop_am_door_roller_07a_5mx3m5xm5", lo = { -2.5, -0.813, -0.012 }, hi = { 2.682, 0.105, 4.092 }, name = "the garage door" },
    post = { model = "prop_am_ld_mission_pillar_bk04_02e", lo = { -0.3, -0.3, 0 }, hi = { 0.3, 0.3, 4.005 }, name = "a round pillar" },
    step = { model = "prop_am_bk04_marble_09a_0m53x3m", lo = { 0, 0, 0 }, hi = { 0.02, 0.53, 2.95 }, name = "a stone step" },
    long_rail = { model = "prefab_am_railing_sidemount_01", lo = { -2.557, -0.047, -0.604 }, hi = { 2.557, 0.047, 0.604 }, name = "a railing" },
    block = { model = "prop_am_code_block_5x5", lo = { -2.5, -2.5, 0 }, hi = { 2.5, 2.5, 0.1 }, name = "a slab" },
    teal = { model = "mint_ky35_hse1b_new_wall_green_02", lo = { 0, -2.325, -1.491 }, hi = { 0, 2.325, 1.491 }, name = "the floor of the pool" },
    picket = { model = "prop_am_fencetech_picket_02_2m", lo = { -0.044, -0.013, -0.1 }, hi = { 1.989, 0.038, 0.75 }, name = "a picket fence" },
    bamboo = { model = "prop_am_fence_bamboo_01c", lo = { -0.018, -0.054, 0.003 }, hi = { 5.027, 0.07, 2.179 }, name = "a bamboo screen" },
    rail_fence = { model = "prop_am_fencetech_metal_res_09_3m", lo = { -0.087, -0.095, -0.037 }, hi = { 2.962, 0.087, 1.545 }, name = "a metal fence" },
    lamp = { model = "prop_am_light_panel_fluoro_01b", lo = { -0.735, -0.361, -0.004 }, hi = { 0.736, 0.361, 0.055 }, name = "a ceiling lamp", hung = true, glow = { 230, 255, 232, 205 } },
    path_light = { model = "prop_am_garden_light_04a", lo = { -0.078, -0.078, -0.103 }, hi = { 0.078, 0.079, 0.415 }, name = "a garden lamp", hung = true, glow = { 40, 255, 214, 160 } },
    wall_light = { model = "prop_am_light_sconce_box_03a", lo = { -0.005, -0.079, -0.283 }, hi = { 0.082, 0.079, 0.283 }, name = "a wall lamp", hung = true, glow = { 80, 255, 214, 160 } },
    sofa = { model = "prop_am_sofa_20a_3s", lo = { -1.03, -0.427, 0 }, hi = { 1.03, 0.439, 0.857 }, name = "the sofa" },
    corner_sofa = { model = "prop_am_sofa_09a_l", lo = { -1.769, -1.032, 0 }, hi = { 2.026, 1.144, 0.775 }, name = "the corner sofa" },
    armchair = { model = "prop_am_sofa_20a_1s", lo = { -0.421, -0.427, 0 }, hi = { 0.421, 0.433, 0.857 }, name = "an armchair" },
    table_low = { model = "prop_am_table_coffee_25a", lo = { -0.476, -0.433, 0 }, hi = { 0.476, 0.433, 0.45 }, name = "the low table" },
    rug = { model = "mint_rug_02a", lo = { -1.558, -1.522, 0 }, hi = { 1.5, 1.534, 0.026 }, name = "a rug", flat = true },
    console = { model = "prop_am_table_console_10a", lo = { -0.787, -0.316, 0 }, hi = { 0.787, 0.316, 0.6 }, name = "the console" },
    tv = { model = "prop_am_tv_05a", lo = { -1.13, -0.163, -0.644 }, hi = { 1.13, 0.002, 0.644 }, name = "the television" },
    floor_lamp = { model = "prop_am_light_floor_palm_lamp_01a", lo = { -0.333, -0.284, 0 }, hi = { 0.283, 0.301, 1.728 }, name = "a floor lamp" },
    table = { model = "prop_am_table_dining_26a", lo = { -0.999, -0.5, 0 }, hi = { 0.999, 0.5, 0.75 }, name = "the dining table" },
    long_table = { model = "prop_am_table_dining_08a", lo = { -1.5, -0.5, 0 }, hi = { 1.5, 0.5, 0.75 }, name = "the dining table" },
    chair = { model = "prop_am_chair_wicker_02a", lo = { -0.285, -0.275, 0 }, hi = { 0.285, 0.326, 1.011 }, name = "a chair" },
    kitchen = { model = "mint_kitchen_low_01a", lo = { -1.611, -0.659, -1.194 }, hi = { 1.611, 0.006, 1.199 }, name = "the kitchen" },
    cooker = { model = "prop_am_cooker_01b", lo = { -0.332, -0.663, 0 }, hi = { 0.332, 0.002, 1.046 }, name = "the cooker" },
    fridge = { model = "prop_am_fridge_04a", lo = { -0.387, -0.705, 0 }, hi = { 0.387, 0, 1.621 }, name = "the fridge" },
    bed = { model = "prop_am_bed_queen_02a", lo = { -1.006, -2.42, 0 }, hi = { 0.958, 0, 1.159 }, name = "a bed" },
    bed_king = { model = "prop_am_bed_king_02a", lo = { -1.317, -2.44, 0 }, hi = { 1.231, 0, 1.159 }, name = "the large bed" },
    night = { model = "prop_am_drawers_unit_01a", lo = { -0.311, -0.518, 0 }, hi = { 0.311, 0, 0.6 }, name = "a chest of drawers" },
    wardrobe = { model = "prop_am_wardrobe_01a", lo = { -0.727, -0.684, 0 }, hi = { 0.727, 0, 2.197 }, name = "a wardrobe" },
    bath = { model = "mint_bath_01a", lo = { -0.868, -0.858, 0 }, hi = { 0.867, 0.006, 0.5 }, name = "the bath" },
    sink = { model = "mint_sink_unit_03a", lo = { -0.792, -0.595, 0 }, hi = { 0.795, -0.007, 0.997 }, name = "the sink" },
    toilet = { model = "mint_toilet_01b", lo = { -0.189, -0.644, -0.004 }, hi = { 0.194, -0.002, 0.785 }, name = "the toilet" },
    art = { model = "mint_wall_art_01a", lo = { -0.653, -0.052, -0.644 }, hi = { 0.662, 0, 0.709 }, name = "a picture", hung = true },
    desk = { model = "prop_am_desk_office_06a", lo = { -0.857, -0.4, 0 }, hi = { 0.857, 0.4, 0.75 }, name = "the desk" },
    desk_chair = { model = "prop_am_chair_office_05a", lo = { -0.337, -0.29, 0 }, hi = { 0.341, 0.456, 1.182 }, name = "the office chair" },
    shelves = { model = "mint_shelving_unit_02a", lo = { -1.063, -0.604, 0 }, hi = { 1.06, 0, 2.28 }, name = "the shelves" },
    sideboard = { model = "mint_sideboard_wood_01a", lo = { -0.905, -0.252, -0.001 }, hi = { 0.905, 0.25, 0.9 }, name = "the sideboard" },
    drawers = { model = "prop_am_drawers_unit_01e", lo = { -0.55, -0.552, 0 }, hi = { 0.55, 0, 0.799 }, name = "a chest of drawers" },
    rug_small = { model = "mint_rug_18a", lo = { -1.085, -1.085, 0 }, hi = { 1.085, 1.085, 0.026 }, name = "a rug", flat = true },
    rug_long = { model = "mint_rug_03a", lo = { -2.204, -1.296, 0 }, hi = { 2.2, 1.308, 0.026 }, name = "a rug", flat = true },
    wide_art = { model = "mint_art_canvas_03a", lo = { -1.167, -0.02, -0.658 }, hi = { 1.167, 0, 0.658 }, name = "a picture", hung = true },
    lounger = { model = "prop_am_lounger_08a", lo = { -0.333, -1.31, 0 }, hi = { 0.331, 0.79, 0.82 }, name = "a lounger" },
    daybed = { model = "prop_am_lounger_07a", lo = { -1.114, -1.113, 0 }, hi = { 1.114, 1.113, 0.456 }, name = "a daybed" },
    parasol = { model = "prop_am_parasol_07a", lo = { -1.493, -1.491, 0 }, hi = { 1.493, 1.491, 3 }, name = "a parasol" },
    big_parasol = { model = "prop_am_parasol_06a", lo = { -2.753, -4.875, 0 }, hi = { 2.742, 0.679, 3.464 }, name = "a parasol" },
    patio_table = { model = "prop_am_table_dining_27a", lo = { -2.427, -0.79, 0 }, hi = { 2.427, 0.79, 0.75 }, name = "the garden table" },
    patio_sofa = { model = "prop_am_chair_wicker_08b", lo = { -1.008, -0.395, 0 }, hi = { 1.005, 0.416, 0.853 }, name = "a garden sofa" },
    patio_chair = { model = "prop_am_chair_wicker_08a", lo = { -0.377, -0.395, 0 }, hi = { 0.377, 0.416, 0.853 }, name = "a garden armchair" },
    patio_low = { model = "prop_am_table_wicker_01b", lo = { -0.699, -0.325, 0 }, hi = { 0.699, 0.324, 0.45 }, name = "a garden table" },
    firepit = { model = "prop_am_firepit_05a", lo = { -0.634, -0.271, 0 }, hi = { 0.634, 0.27, 0.655 }, name = "the fire pit" },
    hot_tub = { model = "prefab_am_garden_hottub_01a", lo = { -1.519, -1.635, 0 }, hi = { 1.522, 1.388, 0.907 }, name = "the hot tub" },
    hot_tub_square = { model = "prefab_am_garden_hottub_02a", lo = { -0.998, -0.869, 0 }, hi = { 0.998, 0.869, 0.921 }, name = "the hot tub" },
    pergola = { model = "prop_am_mission_pergola_bk04_01a", lo = { -2.025, -3.779, 0 }, hi = { 2.025, 3.779, 3.214 }, name = "the pergola" },
    bench = { model = "prop_am_bench_garden_01a", lo = { -0.738, -0.225, 0 }, hi = { 0.738, 0.377, 0.45 }, name = "a bench" },
    planter = { model = "mint_nm33_aph1b_planter_01a", lo = { -1.001, -0.301, -0.36 }, hi = { 1.001, 0, 0.001 }, name = "a planter" },
    mailbox = { model = "prop_am_mailbox_res_02a", lo = { -0.094, -0.542, -0.069 }, hi = { 0.102, 0.07, 1.362 }, name = "the mailbox" },
    fence = { model = "prop_am_fence_wood_hotel_01d", lo = { -2.612, -0.029, -0.004 }, hi = { 2.613, 0.146, 2.265 }, name = "a wooden fence" },
    bbq = { model = "prop_am_bbq_05a", lo = { -0.708, -0.273, 0 }, hi = { 0.692, 0.333, 1.089 }, name = "the barbecue" },
    slats = { model = "mint_wall_slats_01l", lo = { -1.3, -0.023, -1.5 }, hi = { 1.3, 0.004, 1.5 }, name = "wooden cladding", hung = true },
    tree = { model = "veg_tree_gumbolimbo_med_ur_01", lo = { -4.34, -3.86, -0.19 }, hi = { 4.1, 3.51, 9.8 }, name = "a big tree", base = { 0, 0 } },
    mango = { model = "veg_tree_mango_med_01", lo = { -1.91, -2.15, -0.02 }, hi = { 2.19, 2.37, 3.71 }, name = "a small tree", base = { 0, 0 } },
    palm = { model = "veg_tree_palm_royal_med_02", lo = { -2.54, -2.95, -0.14 }, hi = { 3.5, 3.06, 10.43 }, name = "a palm", base = { 0, 0 } },
    palm_bend = { model = "veg_tree_palm_coconut_sml_08", lo = { -3.56, -3.38, -0.07 }, hi = { 2.95, 3.1, 9 }, name = "a coconut palm", base = { 0, 0 } },
    palm_low = { model = "veg_tree_palm_bottle_lrg_01", lo = { -2.28, -2.18, -0.08 }, hi = { 2.15, 1.87, 5.02 }, name = "a low palm", base = { 0, 0 } },
    bougain = { model = "veg_bush_bougainvillea_med_01", lo = { -0.86, -0.82, 0 }, hi = { 0.85, 0.92, 1.51 }, name = "a bougainvillea" },
    agave = { model = "veg_bush_agave_med_01", lo = { -0.98, -0.87, -0.09 }, hi = { 0.86, 1.02, 0.92 }, name = "an agave" },
    bird = { model = "veg_bush_birdofparadise_med_01", lo = { -1.85, -1.8, -0.15 }, hi = { 1.58, 2.03, 2.41 }, name = "a bird of paradise" },
    hedge = { model = "veg_hedge_a_5m_01", lo = { -2.79, -0.56, -0.36 }, hi = { 2.83, 0.61, 1.28 }, name = "a hedge" },
    hedge_tall = { model = "veg_hedge_e_10m_01", lo = { -4.74, -0.67, -0.3 }, hi = { 4.46, 0.73, 2.77 }, name = "a tall hedge" },
    pot_palm = { model = "veg_pot_areca_palm_med_01", lo = { -1.16, -1.07, 0 }, hi = { 0.98, 0.97, 2.78 }, name = "a palm in a pot" },
    pot_bird = { model = "veg_pot_birdofparadise_med_02", lo = { -0.63, -0.62, 0 }, hi = { 0.6, 0.55, 1.94 }, name = "a plant in a pot" },
    -- 29 Dec 2026, not seen in game yet: the gates, the ground one walks on, the rest of the garden.
    car_gate = { model = "prop_am_gate_res_16a", lo = { 0, -0.04, 0 }, hi = { 5.5, 0.04, 1.56 }, name = "a gate for cars" },
    car_gate_low = { model = "prop_am_gate_res_03a", lo = { 0, -0.04, 0 }, hi = { 5, 0.04, 1.25 }, name = "a gate for cars" },
    foot_gate = { model = "prop_am_gate_fencewood_07a", lo = { -0.01, -0.05, 0.01 }, hi = { 1.2, 0.03, 1.48 }, name = "a garden gate" },
    -- (what lies on the ground, seen in game on 30 Dec 2026, lab D1: vcl_villa_ground. The top 4 cm over it: a concrete panel, a stack of slabs)
    paving = { model = "prefab_sqr_concretewall_square", lo = { -0.154, -2.129, 0 }, hi = { 0.154, 2.129, 4.101 }, name = "a paved square", seen = { -2.034, 2.122, 0.013, 3.992 },
        proud = 0.1545, mid = { -2.0025, 0.044 }, roll = -90, up = -0.1145, bed = "paving" },
    path = { model = "prop_am_concrete_slabs_01a", lo = { -0.701, -0.617, 0 }, hi = { 0.699, 0.606, 1.1 }, name = "a path stone", sunk = 1.06, bed = "path" },
    fountain = { model = "prop_am_garden_fountain_01a", lo = { -0.7, -0.7, 0 }, hi = { 0.7, 0.7, 1.4 }, name = "a fountain" },
    birdbath = { model = "prop_am_birdbath_01a", lo = { -0.22, -0.22, 0 }, hi = { 0.22, 0.22, 0.69 }, name = "a bird bath" },
    flamingo = { model = "prop_am_garden_ornament_flamingo_01a", lo = { -0.17, -0.3, 0 }, hi = { 0.17, 0.33, 1.24 }, name = "a flamingo" },
    gazebo = { model = "prop_am_gazebo_03a", lo = { -2.05, -2.03, 0 }, hi = { 2.05, 2.03, 3.45 }, name = "a gazebo" },
    garden_swing = { model = "prop_am_excon_sofa_swing_01a", lo = { -1.11, -0.98, -0.01 }, hi = { 1.12, 0, 1.01 }, name = "a garden seat" },
    hoop = { model = "prop_am_basketball_hoop_01a", lo = { -0.69, -2.46, 0 }, hi = { 0.69, 0.21, 3.96 }, name = "a basketball hoop" },
    paint = { model = "mint_ky35_hse1b_new_wall_peach_02", lo = { 0, -2.325, -1.491 }, hi = { 0, 2.325, 1.491 }, name = "the paint of a wall", hung = true },
}

local M = D.MODELS
for _, k in ipairs({ "panel", "square", "half" }) do M[k].proud = k == "panel" and 0.1565 or 0.1545 end

-- What a wall may have. A panel that has its openings: how far it goes from its middle (a, b), how much plain concrete is at its two
-- ends (l, r), its holes { y0, y1, z0, z1 } in the model, its glass { model, along, up }, the middle of its door. mirror: turned
-- round. The others stand between plain panels, under a lintel: w wide.
local DW = { { -2.26, -1.04, 0.013, 2.27 }, { 0.56, 2.55, 0.84, 2.27 } }
D.KINDS = {
    dw = { model = "door_window", a = -4.017, b = 3.929, l = 1.4, r = 1.6, holes = DW, glass = { { "pane", -1.555, 0.3 } }, door = 1.65 },
    dm = { model = "door_window", mirror = true, a = -3.929, b = 4.017, l = 1.6, r = 1.4, holes = DW, glass = { { "pane", 1.555, 0.3 } }, door = -1.65 },
    ww = { model = "windows", a = -4.017, b = 3.929, l = 1.4, r = 1.35, holes = { { -2.5, -0.51, 1.18, 2.6 }, { 0.56, 2.55, 1.18, 2.6 } },
        glass = { { "pane", -1.555, 0.6 }, { "pane", 1.505, 0.6 } } },
    sl = { model = "slots", a = -4.022, b = 3.95, l = 0.35, r = 0.35, holes = { { -3.54, -2.51, 0.73, 3.32 }, { -2, -0.97, 0.73, 3.32 }, { -0.47, 0.55, 0.73, 3.32 }, { 1.06, 2.08, 0.73, 3.32 }, { 2.61, 3.63, 0.73, 3.32 } },
        glass = { { "pane", -2.3, 0.5 }, { "pane", -0.02, 0.5 }, { "pane", 2.27, 0.5 } } },
    bay = { w = 4.026, holes = { { 0.95, 3.07, 0.013, 2.72 } } },       -- sliding doors, left open
    glass = { w = 3 },          -- fixed panes
    gate = { w = 5.01 },        -- a garage door
    gap = { w = 1.2 },          -- an open way, up to the ceiling
}

-- model, length of one, how far its origin is from its start.
D.FENCES = {
    picket = { "picket", 1.945, 0 }, wood = { "fence", 5.2, -2.6 }, bamboo = { "bamboo", 5, 0 }, rail = { "rail_fence", 2.95, 0 },
    hedge = { "hedge", 5.4, -2.7 }, tall_hedge = { "hedge_tall", 9.1, -4.6 },
    -- Gates: one piece, in the middle of its row. Then: how far it slides along its row (metres), how far it turns about its start (degrees).
    car_gate = { "car_gate", 5.5, 0, 5.2, 0 }, car_gate_low = { "car_gate_low", 5, 0, 4.7, 0 }, foot_gate = { "foot_gate", 1.2, 0, 0, 88 },
}

-- The city's own pool waters that are plain rectangles: model, across, deep ; surface at the origin, 3 m of water under it. Which
-- ones exist somewhere depends on the place ([IG]: only the first of eight, near its own pool).
D.WATERS = {
    { "sb_49_pool_water_01", 13.22, 5.87 },
    { "ss_01_pool_water_04", 12.20, 5.70 },
    { "nb_13_pool_water_15", 12.03, 4.02 },
    { "sb_01b_pool_water_03", 7.27, 4.66 },
    { "sb_40_pool_water_31", 6.85, 4.22 },
    { "sb_40_pool_water_12", 5.06, 5.46 },
    { "sb_40_pool_water_29", 6.42, 4.22 },
    { "sb_40_pool_water_30", 5.90, 4.22 },
    { "sb_40_pool_water_08", 5.88, 4.22 },
    { "sb_40_pool_water_33", 5.82, 4.22 },
    { "sb_40_pool_water_32", 5.75, 4.22 },
    { "fi_05_pool_water_03", 5.14, 3.86 },
}

-- The villas ----------------------------------------------------------------------------------------------------------------
D.PRESETS = {
    -- Two storeys under one wide flat roof, a garage beside it, a small garden behind.
    { v = 1, id = "suburban", name = "Suburban Family Home", w = 22, d = 30, raise = 0.25, entry = { -3.39, 0.5 },
        walls = {
            { 0, -8.9, 8, 2.19, 8, { { "dw", 3.86 } } }, { 0, 2.19, 8, 2.19, 15.946, { { "dw", 3.86 } } },
            { 0, 2.19, 15.946, -8.9, 15.946, { { "bay", 3.25 } } }, { 0, -8.9, 15.946, -8.9, 8, { { "sl", 3.865 } } },
            { 0, -5.93, 12.46, -5.93, 15.946, { { "gap", 0.343, 1 } } },
            { 1, -8.9, 8, 2.19, 8, { { "sl", 3.865 } } }, { 1, 2.19, 8, 2.19, 15.946, { { "ww", 3.86 } } },
            { 1, 2.19, 15.946, -8.9, 15.946, { { "ww", 3.86 } } }, { 1, -8.9, 15.946, -8.9, 8 },
            { 1, -4.35, 9.95, -4.35, 14.106 }, { 1, -4.036, 12.2, 2.19, 12.2 },
            { 0, 2.504, 8, 8.907, 8, { { "gate", 2.348 } } }, { 0, 8.907, 8, 8.907, 15.946 }, { 0, 8.907, 15.946, 2.19, 15.946 },
        },
        slabs = {
            { 0, -9.1, 8, 9.1, 15.946, "f" }, { 0, -7, 15.94, 0.95, 19.92, "f" }, { 0, -5.47, 4.02, -1.31, 8, "f" },
            { 1, -5.77, 8, 2.19, 15.946, "f" }, { 1, -8.9, 14.566, -4.74, 15.946, "f" }, { 1, 2.19, 8, 9.06, 15.946, "f" }, { 1, -5.47, 3.84, -1.31, 7.82, "f" },
            { 2, -9.6, 7.2, 2.9, 16.75, "r" },
        },
        stairs = { { 0, -7.248, 8.686, 0, 2 } }, rails = { { 1, -5.71, 8.17, -5.71, 14.5 }, { 1, -6.2, 14.5, -5.7, 14.5 } }, posts = { { 0, -5.1, 4.25 }, { 0, -1.68, 4.25 } },
        faces = { { 0, -0.635, 8, 2.347, 8, "white" }, { 1, -0.635, 8, 2.347, 8, "white" }, { 1, -8.9, 16.1, -8.9, 7.843, "white", true }, { 0, 8.907, 7.843, 8.907, 16.1, "white" } },
        fences = {
            { "picket", -11, 0.1, -5.2, 0.1 }, { "picket", -1.4, 0.1, 2.4, 0.1 }, { "picket", 7.2, 0.1, 11, 0.1 },
            { "tall_hedge", -10.2, 14, -10.2, 29 }, { "wood", 10.9, 28.4, 10.9, 14 }, { "tall_hedge", -10.1, 29.2, 10.1, 29.2 },
        },
        garage = { x = 5.548, y = 8.157, w = 6.4, d = 7.63, bays = { { n = 1, x = -0.7, y = 4.4, yaw = 0, w = 2.6, l = 5.2, t = "standard" } },
            gates = { { x = -0.696, w = 5.01 } }, drive = { x = -0.7, y = 2.6, yaw = 0 }, door = { x = -3.2, y = 5.35, yaw = 270 },
            kit = { repair = { x = 2, y = 7.63, yaw = 180 }, custom = { x = 3.2, y = 3.2, yaw = 90 } } },
        items = {
            -- downstairs: the kitchen by the door, the living room in the middle, the table by the bay, a bathroom under the stairs
            { "kitchen", 0.42, 8.17, 180, 0 }, { "fridge", -1.62, 8.17, 180, 0 },
            { "console", 1.68, 10.8, 270, 0 }, { "tv", 2, 10.8, 270, 0, 0.8 }, { "rug", -0.4, 10.8, 0, 0 }, { "table_low", -0.4, 10.8, 90, 0 }, { "sofa", -2.1, 10.8, 90, 0 },
            { "armchair", 0.3, 12.35, 0, 0 }, { "floor_lamp", -2.1, 12.3, 0, 0 },
            { "table", -3.7, 13.9, 0, 0 }, { "chair", -4.2, 13.15, 180, 0 }, { "chair", -3.2, 13.15, 180, 0 }, { "chair", -4.2, 14.65, 0, 0 }, { "chair", -3.2, 14.65, 0, 0 },
            { "pot_bird", 1.3, 15.1, 0, 0 },
            { "toilet", -8.2, 15.76, 0, 0 }, { "sink", -7, 15.79, 0, 0 }, { "art", -5.76, 14.4, 90, 0, 1.6 },
            { "lamp", -4, 9.6, 0, 0, 3.61 }, { "lamp", 0.2, 10.4, 0, 0, 3.61 }, { "lamp", -3.6, 13.6, 0, 0, 3.61 }, { "lamp", 0, 14, 0, 0, 3.61 }, { "lamp", -7.4, 15.1, 0, 0, 3.61 },
            -- upstairs: two bedrooms, the first with a desk
            { "bed", -0.9, 12.02, 0, 1 }, { "night", 0.5, 12.02, 0, 1 }, { "night", -2.3, 12.02, 0, 1 }, { "wardrobe", 1.25, 8.18, 180, 1 }, { "rug", -0.9, 9.6, 0, 1 }, { "wide_art", -0.9, 12.03, 0, 1, 1.9 },
            { "desk", 1.6, 10, 270, 1 }, { "desk_chair", 0.9, 10, 90, 1 },
            { "bed", -0.9, 12.38, 180, 1 }, { "night", 0.6, 12.38, 180, 1 }, { "night", -2.25, 12.38, 180, 1 }, { "wardrobe", -3.35, 12.38, 180, 1 }, { "wide_art", -0.9, 12.37, 180, 1, 1.9 },
            { "rug_small", -0.9, 14.66, 0, 1 }, { "armchair", 1.4, 15.2, 0, 1 }, { "floor_lamp", 0.5, 15.4, 0, 1 }, { "pot_bird", -3.5, 11.35, 0, 1 },
            { "lamp", -1, 10, 0, 1, 3.92 }, { "lamp", -1, 14, 0, 1, 3.92 }, { "lamp", -7.2, 11.5, 90, 1, 3.92 },
            -- in front
            { "wall_light", -4.35, 7.84, 270, 0, 1.9 }, { "wall_light", -2.4, 7.84, 270, 0, 1.9 }, { "mailbox", -5.6, 0.7, 0, -1 }, { "path_light", -5.2, 2.6, 0, -1, 0.1 }, { "path_light", -1.6, 2.6, 0, -1, 0.1 },
            { "palm", -9, 3.6, 0, -1 }, { "bougain", -7.6, 6.3, 0, -1 }, { "agave", 1.4, 3, 0, -1 }, { "planter", -7.6, 7.72, 0, -1 }, { "planter", 0.9, 7.72, 0, -1 },
            -- behind
            { "table", -3.2, 18.1, 0, 0 }, { "patio_chair", -4.7, 18.1, 90, 0 }, { "patio_chair", -1.7, 18.1, 270, 0 }, { "bbq", 5.4, 16.6, 180, -1 },
            { "hot_tub_square", 8.2, 18.6, 0, -1 }, { "lounger", 3.2, 22.6, 0, -1 }, { "lounger", 5.6, 22.6, 0, -1 }, { "parasol", 4.4, 23.4, 0, -1 }, { "firepit", -3, 25, 0, -1 }, { "bench", -3, 26.8, 0, -1 }, { "bench", -3, 23.2, 180, -1 },
            { "tree", -7, 24.4, 0, -1 }, { "palm_low", 8.6, 26.6, 0, -1 }, { "bird", -9, 18.6, 0, -1 }, 
        },
        rooms = { { 0, -3.4, 9.2, "entrance" }, { 0, -1.2, 9.4, "living room" }, { 0, -2.6, 14.6, "dining room" }, { 0, -7.6, 14, "bathroom" }, { 0, 3.1, 13.5, "garage" }, { 0, -5, 19, "terrace" }, { 1, -5, 11, "upstairs hall" }, { 1, -2.9, 9.3, "front bedroom" },
            { 1, -0.9, 15.3, "back bedroom" }, { -1, 0, 25, "garden" } } },
    -- Two storeys open to the back: a covered terrace, a balcony over it, a roof terrace on the garage, a long pool.
    { v = 1, id = "coastal", name = "Modern Coastal Villa", w = 26, d = 36, raise = 0.25, entry = { -6, 0.5 },
        walls = {
            { 0, -11.52, 8, 3.55, 8, { { "dw", 3.86 } } }, { 0, 3.55, 8, 3.55, 15.946, { { "dw", 3.86 } } },
            { 0, 3.55, 15.946, -11.52, 15.946, { { "bay", 3.25 }, { "glass", 8.01, 5.49 } } }, { 0, -11.52, 15.946, -11.52, 8, { { "sl", 3.865 } } },
            { 0, -8.52, 12.46, -8.52, 15.946, { { "gap", 0.343, 1 } } },
            { 1, -11.52, 8, 3.55, 8, { { "sl", 3.865 }, { "glass", 11.35, 4.33 } } }, { 1, 3.55, 8, 3.55, 15.946, { { "bay", 3.25 } } },
            { 1, 3.55, 15.946, -11.52, 15.946, { { "bay", 3.25 }, { "glass", 8.01, 5.49 } } }, { 1, -11.52, 15.946, -11.52, 8, { { "sl", 3.865 } } },
            { 1, -6.95, 9.95, -6.95, 14.106 }, { 1, -1.6, 8.214, -1.6, 12.37 },
            { 0, 3.864, 8, 11.66, 8, { { "gate", 3.73 } } }, { 0, 11.66, 8, 11.66, 15.946 }, { 0, 11.66, 15.946, 3.55, 15.946 },
        },
        slabs = {
            { 0, -11.75, 8, 11.85, 15.946, "f" }, { 0, -8.5, 15.94, 3.6, 19.92, "f" }, { 0, -8.09, 4.02, -3.93, 8, "f" },
            { 1, -8.36, 8, 3.55, 15.946, "f" }, { 1, -8.09, 3.84, -3.93, 7.82, "f" }, { 1, -11.52, 14.566, -7.36, 15.946, "f" }, { 1, 3.55, 8, 11.508, 15.946, "f" }, { 1, -8.5, 16.105, 3.6, 20.085, "f" },
            { 2, -12.2, 7.2, 4.25, 16.75, "r" },
        },
        stairs = { { 0, -9.858, 8.686, 0, 2 } },
        rails = { { 1, -8.31, 8.17, -8.31, 14.5, true }, { 1, -8.8, 14.5, -8.3, 14.5 }, { 1, -8.45, 16.15, -8.45, 20.03 }, { 1, -8.45, 20.03, 3.55, 20.03, true }, { 1, 3.55, 20.03, 3.55, 16.15 },
            { 1, 3.75, 8, 11.62, 8, true }, { 1, 11.62, 8, 11.62, 15.946, true }, { 1, 11.62, 15.946, 3.6, 15.946, true } },
        posts = { { 0, -7.72, 4.25 }, { 0, -4.3, 4.25 }, { 0, -8.05, 19.6 }, { 0, -2.45, 19.6 }, { 0, 3.15, 19.6 } },
        faces = { { 0, -5.05, 8, 3.707, 8, "white" }, { 0, 11.66, 7.843, 11.66, 16.1, "sand" } },
        fences = { { "tall_hedge", -12.5, 17, -12.5, 35.4 }, { "tall_hedge", 12.5, 35.4, 12.5, 17 }, { "hedge", -12.7, 0.9, -7.3, 0.9 } },
        pool = { x = -2.45, y = 25, w = 9, d = 4.8 },
        garage = { x = 7.605, y = 8.157, w = 7.79, d = 7.63, bays = { { n = 1, x = -1.3, y = 4.4, yaw = 0, w = 2.6, l = 5.2, t = "standard" }, { n = 2, x = 1.3, y = 4.4, yaw = 0, w = 2.6, l = 5.2, t = "standard" } },
            gates = { { x = -0.011, w = 5.01 } }, drive = { x = 0, y = 2.6, yaw = 0 }, door = { x = -3.895, y = 5.35, yaw = 270 },
            kit = { repair = { x = 3.895, y = 3, yaw = 90 }, custom = { x = 3.895, y = 5.8, yaw = 90 } } },
        items = {
            { "kitchen", -0.9, 8.18, 180, 0 }, { "fridge", 1.9, 8.18, 180, 0 }, { "long_table", -0.6, 10.9, 0, 0 },
            { "chair", -1.6, 10.05, 180, 0 }, { "chair", 0.4, 10.05, 180, 0 }, { "chair", -1.6, 11.75, 0, 0 }, { "chair", 0.4, 11.75, 0, 0 },
            { "rug_long", -6.4, 14, 90, 0 }, { "corner_sofa", -4.8, 13.8, 270, 0 }, { "table_low", -6.7, 14.1, 90, 0 }, { "console", -7.9, 14.5, 90, 0 }, { "tv", -8.17, 14.5, 90, 0, 0.8 },
            { "armchair", -6.3, 12.2, 180, 0 }, { "floor_lamp", -3.2, 15.3, 0, 0 }, { "pot_bird", 2.6, 15.1, 0, 0 }, { "sideboard", -3.1, 8.43, 180, 0 },
            { "toilet", -10.8, 15.76, 0, 0 }, { "sink", -9.6, 15.79, 0, 0 },
            { "lamp", 1.4, 10.4, 0, 0, 3.61 }, { "lamp", -2.2, 10.4, 0, 0, 3.61 }, { "lamp", -6, 10, 0, 0, 3.61 }, { "lamp", 0, 14, 0, 0, 3.61 }, { "lamp", -4.6, 14, 0, 0, 3.61 },
            -- upstairs: the main bedroom, a second one with its desk, a sitting corner before the balcony
            { "bed_king", 1, 8.2, 180, 1 }, { "night", 2.66, 8.2, 180, 1 }, { "night", -0.72, 8.2, 180, 1 }, { "rug", 1, 12, 0, 1 }, { "wardrobe", -1.42, 11.5, 90, 1 },
            { "bed", -4.2, 8.2, 180, 1 }, { "night", -2.75, 8.2, 180, 1 }, { "wardrobe", -1.78, 11.5, 270, 1 }, { "desk", -6.36, 11.2, 90, 1 }, { "desk_chair", -5.65, 11.2, 270, 1 },
            { "sofa", -4.6, 13.4, 180, 1 }, { "table_low", -4.6, 14.7, 0, 1 }, { "pot_bird", -2.6, 15.1, 0, 1 }, { "drawers", 2.6, 15.76, 0, 1 },
            { "lamp", 1, 11, 0, 1, 3.92 }, { "lamp", -4.2, 11, 0, 1, 3.92 }, { "lamp", -9.8, 11.5, 90, 1, 3.92 },
            { "wall_light", -6.95, 7.84, 270, 0, 1.9 }, { "wall_light", -5.05, 7.84, 270, 0, 1.9 }, 
            { "palm", -10.6, 3.4, 0, -1 }, { "palm", 1.8, 3.4, 90, -1 }, { "agave", -9.6, 6, 0, -1 }, { "bougain", 2.6, 6.4, 0, -1 }, 
            { "patio_table", -5, 18.1, 0, 0 }, { "patio_chair", -6.2, 19.2, 0, 0 }, { "patio_chair", -3.8, 19.2, 0, 0 }, { "patio_sofa", 1, 17, 180, 0 },
            { "daybed", 7.6, 13, 0, 1 }, { "parasol", 9.7, 11, 0, 1 }, { "lounger", 5.6, 9.8, 0, 1 }, 
            { "bbq", 7.6, 16.9, 180, -1 }, { "lounger", 6, 23.4, 0, -1 }, { "lounger", 7.4, 23.4, 0, -1 }, { "parasol", 9.2, 23.6, 0, -1 }, 
            { "firepit", -8, 31.4, 0, -1 }, { "tree", 7.6, 32, 0, -1 }, { "palm_bend", -10.6, 21, 0, -1 }, { "palm_low", 11, 20.4, 0, -1 }, 
        },
        rooms = { { 0, -0.6, 12.8, "dining room" }, { 0, -3, 13.4, "living room" }, { 0, 4.3, 13.5, "garage" }, { 0, -1, 18.8, "terrace" }, { 1, -7.7, 11, "upstairs hall" }, { 1, -5.6, 11.5, "second bedroom" },
            { 1, 1, 12.6, "main bedroom" }, { 1, -1, 18.6, "balcony" }, { 1, 9.8, 13.5, "roof terrace" }, { -1, 0, 30, "garden" } } },
    -- Three levels above a garage for three cars: a long glass storey with its deck, the main suite above, a roof terrace beside it.
    { v = 1, id = "mansion", name = "Vice Hills Mansion", w = 28, d = 38, raise = 0.25, entry = { -4.4, 0.5 },
        walls = {
            { 0, -9.52, 8, -2.197, 8, { { "bay", 5.153 } } }, { 0, -2.197, 8, -2.197, 15.946, { { "dw", 3.86 } } }, { 0, -1.883, 8, 9.53, 8, { { "gate", 2.348 }, { "gate", 8.751 } } },
            { 0, 9.53, 8, 9.53, 15.946 }, { 0, 9.53, 15.946, -9.52, 15.946, { { "bay", 13.85 } } }, { 0, -9.52, 15.946, -9.52, 8 },
            { 1, -9.52, 8, 9.53, 8, { { "sl", 3.865 }, { "glass", 13.343, 8.31 } } }, { 1, 9.53, 8, 9.53, 15.946 },
            { 1, 9.53, 15.946, -9.52, 15.946, { { "bay", 3.25 }, { "glass", 9.763, 9 } } }, { 1, -9.52, 15.946, -9.52, 8, { { "sl", 3.865 } } },
            { 2, -9.52, 8, 1.57, 8, { { "sl", 3.865 } } }, { 2, 1.57, 8, 1.57, 15.946, { { "bay", 3.25 } } }, { 2, 1.57, 15.946, -9.52, 15.946, { { "glass", 3.25, 4 } } }, { 2, -9.52, 15.946, -9.52, 8 },
            { 1, 5.374, 12.4, 9.53, 12.4 },
        },
        slabs = {
            { 0, -9.52, 8, 9.53, 15.946, "f" }, { 0, -6.45, 4.02, -2.29, 8, "f" }, { 0, -6.46, 15.94, -2.3, 19.92, "f" },
            { 1, -6.36, 8, 9.53, 15.946, "f" }, { 1, -9.52, 14.566, -5.36, 15.946, "f" }, { 1, -9.52, 8, -5.36, 9.38, "f" }, { 1, -6.3, 16.105, 9.59, 20.085, "f" },
            { 2, -6.36, 8, 9.53, 15.946, "f" }, { 2, -9.52, 14.566, -5.36, 15.946, "f" }, { 3, -10.2, 7.2, 2.3, 16.75, "r" },
        },
        stairs = { { 0, -7.858, 8.686, 0, 1 }, { 1, -7.858, 8.686, 0, 1 } },
        rails = { { 1, -6.31, 9.85, -6.31, 14.5 }, { 2, -6.31, 8.17, -6.31, 14.5, true }, { 1, -6.25, 16.15, -6.25, 20.03 }, { 1, -6.25, 20.03, 9.54, 20.03, true }, { 1, 9.54, 20.03, 9.54, 16.15 },
            { 2, 1.77, 8, 9.49, 8, true }, { 2, 9.49, 8, 9.49, 15.946, true }, { 2, 9.49, 15.946, 1.77, 15.946, true } },
        posts = { { 0, -5.85, 19.6 }, { 0, 1.65, 19.6 }, { 0, 9.15, 19.6 } },
        faces = { { 0, 9.53, 7.843, 9.53, 16.1, "white" }, { 1, 9.53, 7.843, 9.53, 16.1, "white" } },
        fences = { { "hedge", -13.7, 0.9, -8.3, 0.9 }, { "tall_hedge", -13.1, 10, -13.1, 37 }, { "tall_hedge", 13.1, 37, 13.1, 10 } },
        pool = { x = 1.6, y = 25, w = 9, d = 4.8 },
        garage = { x = 3.667, y = 8.157, w = 11.41, d = 7.63, bays = { { n = 1, x = -3, y = 4.4, yaw = 0, w = 2.6, l = 5.2, t = "standard" }, { n = 2, x = 1.9, y = 4.4, yaw = 0, w = 2.6, l = 5.2, t = "standard" },
                { n = 3, x = 4.5, y = 4.4, yaw = 0, w = 2.4, l = 5.2, t = "standard" } },
            gates = { { x = -3.202, w = 5.01 }, { x = 3.201, w = 5.01 } }, drive = { x = -3, y = 2.6, yaw = 0 }, door = { x = -5.705, y = 5.35, yaw = 270 },
            kit = { repair = { x = -4.4, y = 7.63, yaw = 180 } } },
        items = {
            -- the entrance lounge ; behind the glass, plants under the stairs
            { "rug", -4.2, 11.6, 0, 0 }, { "sofa", -5.8, 11.6, 90, 0 }, { "table_low", -4.3, 11.6, 90, 0 }, { "console", -2.72, 11.6, 270, 0 }, { "tv", -2.39, 11.6, 270, 0, 0.8 },
            { "armchair", -4.8, 13.3, 0, 0 }, { "armchair", -5.7, 13.3, 0, 0 }, { "floor_lamp", -5.9, 10.2, 0, 0 }, { "sideboard", -2.62, 9.4, 270, 0 }, { "pot_bird", -2.95, 15.1, 0, 0 },
            { "pot_bird", -8.5, 13, 0, 0 }, { "pot_bird", -7.2, 13.9, 90, 0 }, { "sideboard", -8, 15.5, 0, 0 }, { "wide_art", -8, 15.78, 0, 0, 1.9 }, { "lamp", -4.3, 11.5, 90, 0, 3.61 },
            -- the glass storey: a sitting corner by the deck, the office, the main bedroom and its bathroom
            { "corner_sofa", -2.4, 12.2, 180, 1 }, { "table_low", -2.1, 14.1, 0, 1 },
            { "desk", 2.3, 10, 90, 1 }, { "desk_chair", 3.1, 10, 270, 1 }, { "shelves", 5.4, 9.4, 270, 1 },
            { "bath", 7, 8.2, 180, 1 }, { "sink", 9.36, 10, 270, 1 }, { "toilet", 8.7, 12.24, 0, 1 }, { "wardrobe", 6.4, 12.23, 0, 1 }, { "pot_bird", 4.5, 15, 0, 1 },
            { "bed_king", 9.36, 13.9, 270, 1 }, { "night", 9.36, 15.47, 270, 1 }, { "rug", 6.4, 13.9, 0, 1 }, { "patio_sofa", -2, 17.2, 180, 1 }, { "patio_low", -2, 18.5, 0, 1 },
            { "lamp", -3.6, 12, 0, 1, 3.61 }, { "lamp", 1.6, 11.5, 0, 1, 3.61 }, { "lamp", 6.6, 10.4, 0, 1, 3.61 }, { "lamp", 6.8, 14.2, 0, 1, 3.61 },
            -- the top: a lounge with its bar kitchen and its table, open to the roof terrace
            { "kitchen", -0.25, 8.17, 180, 2 }, { "long_table", -3.7, 10.1, 0, 2 }, { "chair", -4.5, 9.3, 180, 2 }, { "chair", -2.9, 9.3, 180, 2 }, { "chair", -4.5, 10.9, 0, 2 }, { "chair", -2.9, 10.9, 0, 2 },
            { "rug", -1.1, 14.2, 0, 2 }, { "sofa", -2.8, 14.4, 90, 2 }, { "table_low", -1.2, 14.4, 90, 2 }, { "armchair", -1.2, 12.8, 180, 2 }, { "console", 1.05, 14.5, 270, 2 }, { "tv", 1.37, 14.5, 270, 2, 0.8 },
            { "lamp", -1.6, 11, 0, 2, 3.92 }, { "lamp", -7.8, 11.5, 90, 2, 3.92 },
            { "hot_tub", 7.3, 13.6, 0, 2 }, { "daybed", 4.3, 9.6, 0, 2 }, { "parasol", 7.3, 10, 0, 2 },
            { "palm", -11.6, 10, 0, -1 },  { "palm", 11.9, 5, 90, -1 }, 
            { "lounger", -6.8, 23.6, 0, -1 }, { "bbq", 11.6, 18.5, 270, -1 },
            { "pergola", 8.6, 32.6, 0, -1 }, { "patio_table", 8.6, 32.6, 90, -1 }, { "firepit", -6, 32.4, 0, -1 }, { "tree", -11, 33, 0, -1 }, { "palm_bend", 12, 26, 0, -1 },
        },
        rooms = { { 0, -3.5, 10.2, "living room" }, { 0, -1.3, 11, "garage" }, { 1, -5.6, 12, "sitting room" }, { 1, 1, 10.5, "office" }, { 1, 6.6, 11.2, "bathroom" }, { 1, 6, 14.6, "main bedroom" }, { 1, -3.8, 18.6, "deck" }, { 2, -5.6, 12, "lounge" }, { 2, -1, 9.5, "kitchen" }, { 2, 3.4, 13, "roof terrace" }, { -1, -3, 30, "garden" } } },
}

return require("vcl_memory").page("vcl_villa_plan_data", D)
