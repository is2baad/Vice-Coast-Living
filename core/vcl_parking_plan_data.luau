-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL parking plan, its data: the models a level is made of with their measures, the looks, the equipment of a workshop and the
-- ready-made plans. Tables only.

local D = {}

-- lo, hi: the game's own box around the origin (metres). seen: the clean part of a concrete panel's face, { y0, y1, z0, z1 }; the
-- rest is the joint. proud: how far that face stands from the origin. drop: how far under the ceiling the origin of a lamp hangs.
D.MODELS = {
    -- Precast concrete, the same on both sides.
    panel = { model = "prefab_sqr_concretewall_wall_04", lo = { -0.157, -4.024, 0 }, hi = { 0.157, 4.024, 4.102 }, seen = { -3.929, 4.017, 0.013, 3.992 }, proud = 0.1565 },
    square = { model = "prefab_sqr_concretewall_square", lo = { -0.154, -2.129, 0 }, hi = { 0.154, 2.129, 4.101 }, seen = { -2.034, 2.122, 0.013, 3.992 }, proud = 0.1545 },
    half = { model = "prefab_sqr_concretewall_half", lo = { -0.154, -2.129, 0 }, hi = { 0.154, 2.129, 1.406 }, seen = { -2.034, 2.122, 0.013, 1.393 }, proud = 0.1545 },
    post = { model = "mint_rt_pillar_low_01a", lo = { -0.131, -0.131, -0.001 }, hi = { 0.131, 0.132, 3.6 } },
    block = { model = "prop_am_code_block_5x5", lo = { -2.5, -2.5, 0 }, hi = { 2.5, 2.5, 0.1 } },
    -- Pillars, taller than the ceiling or sunk in the floor. Seen in game (29 Dec 2026): pale concrete ; white ; white.
    round = { model = "prop_am_ld_mission_pillar_bk04_02e", lo = { -0.3, -0.3, 0 }, hi = { 0.3, 0.3, 4.005 }, sunk = 0.06 },
    steel = { model = "mint_wh_lg_pillar_01a", lo = { -0.236, -0.238, -0.001 }, hi = { 0.237, 0.237, 4.609 } },
    column = { model = "prefab_am_wall_pillar_01", lo = { -0.242, -0.242, 0 }, hi = { 0.242, 0.242, 3.063 }, sunk = 0.02 },
    -- Doors. Seen in game: red ; white, worn ; dark grey.
    roller = { model = "prop_am_door_roller_02a_5mx3m5xm5", lo = { -2.514, -0.614, -0.023 }, hi = { 2.5, 0.144, 3.908 } },
    roller_white = { model = "prop_am_door_roller_07a_5mx3m5xm5", lo = { -2.5, -0.813, -0.012 }, hi = { 2.682, 0.105, 4.092 } },
    roller_dark = { model = "mint_door_roller_02a_5mx4mxm5", lo = { -2.5, -0.485, -0.01 }, hi = { 2.5, 0.096, 4.468 } },
    barrier = { model = "prop_am_barrier_mechanical_03a", lo = { -0.187, -0.255, -0.056 }, hi = { 4.961, 0.14, 0.952 } },
    ticket = { model = "prop_am_carpark_entry_01a", lo = { -0.215, -0.338, -0.031 }, hi = { 0.215, 0.186, 1.215 } },
    -- The doors of the lift (both leaves in one object), and the frame of an open doorway.
    lift_modern = { model = "mint_elevator_door_modern_02a", lo = { -1.2, -0.085, -0.1 }, hi = { 1.2, 0.2, 2.5 } },
    lift_plain = { model = "mint_elevator_door_functional_02a", lo = { -1.145, -0.153, -0.1 }, hi = { 1.145, 0.201, 2.535 } },
    lift_deco = { model = "mint_elevator_door_deco_02a", lo = { -1.145, -0.152, -0.1 }, hi = { 1.17, 0.211, 2.636 } },
    lift_dated = { model = "mint_elevator_door_dated_02a", lo = { -1.145, -0.101, -0.1 }, hi = { 1.145, 0.201, 2.511 } },
    frame = { model = "mint_doorframe_1m65_02a", lo = { -0.886, -0.033, 0 }, hi = { 0.886, 0.033, 2.261 } },
    -- The door of a private garage, where the others have a lift: the front door of the homes (Shell.DOOR), its hinge at x = 0.
    house_door = { model = "mint_door_26b_1m1_xx_b", lo = { -0.01, -0.03, 0 }, hi = { 1.1, 0.03, 2.2 } },
    house_frame = { model = "mint_doorframe_1m1_01a", lo = { -0.61, -0.03, 0 }, hi = { 0.61, 0.03, 2.26 } },
    -- Lamps, compared in game in the room of compact4, all at the strength 120: clear everywhere ; as clear, elegant ; good ; moodier.
    -- (prop_am_light_panel_led_01a, the one of the homes' lobby, and the bare tubes leave a parking dark.)
    panel_light = { model = "prop_am_light_panel_fluoro_01b", lo = { -0.735, -0.361, -0.004 }, hi = { 0.736, 0.361, 0.055 }, drop = 0.055 },
    bar_light = { model = "prop_am_light_utility_led_02b", lo = { -0.999, -0.063, -0.196 }, hi = { 0.999, 0.063, 0 }, drop = 0 },
    tunnel = { model = "prop_am_light_tunnel_01a", lo = { -0.423, -0.566, -0.388 }, hi = { 0.423, 0.566, 0 }, drop = 0 },
    caged = { model = "prop_am_light_panel_caged_01a", lo = { -0.794, -0.423, -0.015 }, hi = { 0.794, 0.423, 0.063 }, drop = 0.063 },
    strip = { model = "prop_am_ceilinglight_19c", lo = { -2.446, -0.093, -0.021 }, hi = { 2.43, 0.093, 0 }, drop = 0, floor_glow = { 4, 255, 240, 220 } },
    -- On the floor. The tape is a white line on our concrete (seen in game) ; the strip light is sunk in it, turned up (NOT SEEN YET).
    tape = { model = "mint_decal_wh_tape_line_01a", lo = { -0.058, -3.649, 0.001 }, hi = { 0.03, 3.65, 0.004 } },
    turntable = { model = "prop_am_ld_car_turntable_01a", lo = { -3.305, -3.305, 0 }, hi = { 3.305, 3.305, 0.03 } },
    -- Slabs of stone and wood that stand against a wall (as vcl_finishes).
    travertine = { model = "prop_am_bk04_marble_11a_1m3x3m00", along = "y", lo = { 0, 0, 0 }, hi = { 0.02, 1.25, 2.95 } },
    marble = { model = "prop_am_bk04_marble_05a_1m517x3", along = "y", lo = { 0, 0, 0 }, hi = { 0.021, 1.517, 2.95 } },
    granite = { model = "prop_am_bk04_stonepanel_02a_1_3x3_2m", along = "x", lo = { -0.625, -0.02, -1.575 }, hi = { 0.625, 0.002, 1.575 } },
    oak = { model = "prop_am_bk04_wood_01a", along = "x", lo = { -1.25, -0.006, 0 }, hi = { 0, 0.02, 2.95 } },
    -- Dressing. hung: placed by its origin, not by its foot.
    exit = { model = "mint_sign_fireexit_03a", lo = { -0.318, -0.006, -0.123 }, hi = { 0.318, 0, 0.093 }, hung = true },
    extinguisher = { model = "prop_am_extinguisher_box_04a", lo = { -0.184, -0.06, 0.544 }, hi = { 0.182, 0, 1.314 }, hung = true },
    mirror = { model = "mint_am_mirror_convex_01a", lo = { -0.356, -0.348, -0.358 }, hi = { 0.365, -0.012, 0.356 }, hung = true },
    camera = { model = "prop_am_cctv_camera_01b", lo = { -0.066, -0.393, -0.066 }, hi = { 0.066, 0, 0.141 }, hung = true },
    beam = { model = "prop_am_girder_01a", lo = { -0.158, -4, 0 }, hi = { 0.158, 4, 0.511 } },
    duct = { model = "prop_am_duct_01c", lo = { -0.029, -4.006, -0.541 }, hi = { 0.537, 0.014, 0.029 }, hung = true },
    bench = { model = "prop_am_bench_int_08a", lo = { -0.962, -0.269, 0 }, hi = { 0.962, 0.271, 0.461 } },
    bollard = { model = "prop_am_bollard_04a", lo = { -0.15, -0.15, 0 }, hi = { 0.15, 0.15, 1.155 } },
    -- Under the car of a workshop bay (NOT SEEN YET: a plain mat by its measures ; without it the floor is bare).
    mat = { model = "mint_mat_large_01a", lo = { -2.485, -1.226, 0 }, hi = { 2.485, 1.226, 0.01 } },
    -- The workshop.
    chest = { model = "prop_am_tool_drawer_01a", lo = { -0.599, -0.612, 0 }, hi = { 0.5, 0.351, 0.913 } },
    jack = { model = "prop_am_car_jack_02a", lo = { -0.229, -0.577, 0 }, hi = { 0.23, 0.617, 1.054 } },
    pegboard = { model = "prop_am_tool_pegboard_01a", lo = { -0.698, -0.09, -0.346 }, hi = { 0.696, 0, 0.389 }, hung = true },
    vice = { model = "prop_am_tool_bench_vice_01b", lo = { -0.11, -0.223, 0 }, hi = { 0.112, 0.183, 0.23 } },
    shelf = { model = "mint_bike_parts_shelf_01b", lo = { -0.495, -0.247, 0 }, hi = { 0.495, 0.247, 1.92 } },
    compressor = { model = "prop_am_compressor_03a", lo = { -0.287, -0.218, 0 }, hi = { 0.222, 0.217, 1.128 } },
    spraygun = { model = "prop_am_garage_spraygun_01a", lo = { -0.136, -0.048, -0.007 }, hi = { 0.046, 0.048, 0.355 } },
    tin_big = { model = "prop_am_paint_tin_01a", lo = { -0.152, -0.133, 0 }, hi = { 0.152, 0.146, 0.316 } },
    tin = { model = "prop_am_paint_tin_01b", lo = { -0.152, -0.139, 0 }, hi = { 0.152, 0.131, 0.308 } },
    tin_small = { model = "prop_am_paint_tin_02b", lo = { -0.102, -0.087, 0 }, hi = { 0.102, 0.102, 0.205 } },
    tyres = { model = "prop_am_shelf_tyres_03a", lo = { -0.791, -0.438, 0 }, hi = { 0.791, 0.447, 2.145 } },
    -- What he may buy and put where he likes (D.GEAR), and small things (NOT SEEN YET in a level: by their measures).
    wash = { model = "prop_am_hose_stand_01", lo = { -0.508, -0.254, -0.004 }, hi = { 0.2, 0.254, 1.236 } },
    hoist = { model = "prop_am_engine_hoist_01a", lo = { -0.502, -0.753, 0 }, hi = { 0.492, 0.797, 1.6 } },
    charger = { model = "prop_am_car_battery_charger_01a", lo = { -0.295, -0.403, 0 }, hi = { 0.295, 0.438, 1.168 } },
    creeper = { model = "prop_am_car_creeper_01a", lo = { -0.344, -0.815, 0 }, hi = { 0.344, 0.699, 0.145 } },
    locker = { model = "mint_locker_01a", lo = { -0.886, -0.51, -0.003 }, hi = { 0.886, 0, 1.956 } },
    bucket = { model = "prop_am_bucket_02a", lo = { -0.201, -0.184, 0 }, hi = { 0.169, 0.183, 0.343 } },
    jerrycan = { model = "prop_am_jerrycan_01a", lo = { -0.167, -0.082, 0 }, hi = { 0.179, 0.082, 0.467 } },
    oilcan = { model = "prop_am_oil_can_01a", lo = { -0.127, -0.085, 0 }, hi = { 0.126, 0.085, 0.36 } },
    rim = { model = "prop_am_donk_rim_01a", lo = { -0.382, -0.382, 0 }, hi = { 0.382, 0.382, 0.305 } },
}
D.KEY = {}
for k, m in pairs(D.MODELS) do D.KEY[m.model] = k end

-- How much higher than in a home (2.8 m) a painted skin hangs, by the way it is turned (vcl_windows), so that it reaches 3 m.
D.PAINT_UP = { up = 0.15, low = 0, high = 0.165 }

-- bays: what covers the walls the places stand against ; rest: the others: a paint of vcl_windows, a slab above, or nothing (concrete).
-- glow: { strength, r, g, b } of the lamps ; grid: one lamp for so many metres across and deep, and at most so many.
D.LOOKS = {
    compact = { name = "Compact", pillar = "round", door = "roller", lift = "lift_plain", lamp = "panel_light", glow = { 120, 255, 244, 228 }, grid = { 4.5, 4, 12 }, line = "tape" },
    modern = { name = "Modern", pillar = "steel", door = "roller_dark", lift = "lift_modern", lamp = "panel_light", glow = { 150, 255, 244, 228 }, grid = { 5, 4.2, 12 }, line = "tape",
        bays = "white" },
    luxury = { name = "Luxury", pillar = "column", door = "roller_dark", lift = "lift_deco", lamp = "panel_light", glow = { 180, 255, 230, 200 }, grid = { 5.2, 4.8, 16 }, line = "tape",
        kerb = false, bays = "travertine", bench = true },
    hotel = { name = "Hotel", pillar = "round", door = "roller_white", lift = "lift_dated", lamp = "panel_light", glow = { 110, 255, 226, 190 }, grid = { 5.2, 4.2, 18 }, line = "tape",
        bays = "sand", rest = "white", bench = true },
    industrial = { name = "Industrial", pillar = "steel", door = "roller_white", lift = "lift_plain", lamp = "panel_light", glow = { 140, 255, 244, 228 }, grid = { 5.2, 4.4, 15 }, line = "tape",
        beams = true, duct = true },
    collector = { name = "Collector", pillar = "steel", door = "roller_dark", lift = "lift_modern", lamp = "panel_light", glow = { 150, 255, 238, 214 }, grid = { 5.2, 4.8, 16 }, line = "strip",
        kerb = false, bays = "oak" },
}

-- { model, along, up, turn }: see kit() in vcl_parking_plan.
D.KIT = {
    repair = { { "chest", -0.62, 0 }, { "vice", -0.95, 0.911 }, { "pegboard", -0.45, 1.6 }, { "jack", 0.58, 0, 90 } },
    paint = { { "shelf", -0.69, 0 }, { "compressor", 0.1, 0 }, { "tin_big", 0.56, 0 }, { "tin_small", 0.56, 0.316 }, { "tin", 0.95, 0 }, { "spraygun", 0.95, 0.308 } },
    custom = { { "tyres", -0.39, 0 }, { "rim", 0.8, 0 }, { "rim", 0.8, 0.305 }, { "rim", 0.8, 0.61 } },
}

-- What dresses a Private Workshop Bay (vcl_workshop_corner), the first ones first. w, d: what each takes along the wall and out of it ; rows as
-- in KIT, from its middle ; does: the work its first piece answers for ; glow: how strong its two lamps are, those of the levels having 110 to 150.
D.CORNER = {
    kinds = {
        { key = "tools", w = 1.6, d = 1.0, does = "repair", rows = { { "chest", -0.1, 0 }, { "vice", -0.43, 0.911 }, { "pegboard", 0.05, 1.6 } } },
        { key = "tyres", w = 1.65, d = 0.95, does = "custom", rows = { { "tyres", 0, 0 } } },
        { key = "air", w = 1.85, d = 0.55, does = "paint", rows = { { "compressor", -0.62, 0 }, { "jack", 0.3, 0, 90 } } },
        { key = "shelf", w = 1.45, d = 0.55, rows = { { "shelf", -0.2, 0 }, { "tin_big", 0.52, 0 }, { "tin_small", 0.52, 0.316 } } },
    },
    lamp = "bar_light", glow = 200, mat = "mat",
}

-- Among the items of a plan, what is not free: in a level once it was bought in the game (vcl_garage_gear, which has the prices: never here).
D.GEAR = {
    wash = { name = "Wash corner", about = "Wash your parked cars, even without a Repair Station." },
    hoist = { name = "Engine hoist", about = "For the look." }, charger = { name = "Battery charger", about = "For the look." },
    locker = { name = "Lockers", about = "For the look." }, creeper = { name = "Creeper", about = "For the look." },
}
-- Placed by hand, these answer too when their station is his.
D.ANSWERS = { chest = "repair", compressor = "paint", tyres = "custom", wash = "wash" }

-- Ready-made plans ----------------------------------------------------------------------------------------------------
-- n places side by side, the first one's middle at x.
local function row(out, count, x, step, y, yaw, l, t)
    for i = 0, count - 1 do out[#out + 1] = { n = #out + 1, x = x + i * step, y = y, yaw = yaw, w = step, l = l, t = t } end
    return out
end
-- The workshop bay of a level, at the end of its lane: the last number, so that no other place changes its own (cars are saved by it). It has one
-- where a car gets into it, and out of every other place, with a car in all of them. Not modern8, hotel20 nor compact4: no spot does.
local function bay(out, x, y, yaw)
    out[#out + 1] = { n = #out + 1, x = x, y = y, yaw = yaw, w = 3.6, l = 6, t = "workshop" }
    return out
end
D.PRESETS = {
    { v = 1, id = "compact4", name = "Compact Residential Parking", kind = "residential", level = 1, w = 15.3, d = 11.4, h = 3.15, look = "compact",
        bays = row({}, 4, -3.9, 2.6, 8.8, 0, 5.2, "standard"),
        walls = {}, pillars = { { x = -5.6, y = 6.8 }, { x = 5.6, y = 6.8 } },
        gate = { x = -7.65, y = 3.4, yaw = 270, w = 5, kind = "roller" }, drive = { x = -4.6, y = 3.4, yaw = 270 },
        lift = { x = 5.4, y = 0, yaw = 0 },
        kit = { repair = { x = 7.65, y = 8.4, yaw = 90 }, paint = { x = -7.65, y = 8, yaw = 270 }, custom = { x = -6.44, y = 11.4, yaw = 180 } }, items = {} },
    { v = 1, id = "modern8", name = "Modern Residential Parking", kind = "residential", level = 1, w = 15.38, d = 16.6, h = 3, look = "modern",
        bays = row(row({}, 4, -3.9, 2.6, 14, 0, 5.2, "standard"), 4, -3.9, 2.6, 2.6, 180, 5.2, "standard"),
        walls = {}, pillars = { { x = -5.6, y = 4.4 }, { x = 5.6, y = 4.4 }, { x = -5.6, y = 12.2 }, { x = 5.6, y = 12.2 } },
        gate = { x = -7.69, y = 8.3, yaw = 270, w = 5, kind = "roller" }, drive = { x = -4.6, y = 8.3, yaw = 270 },
        lift = { x = 7.69, y = 8.3, yaw = 90 },
        kit = { repair = { x = 7.69, y = 12.6, yaw = 90 }, paint = { x = 7.69, y = 4, yaw = 90 }, custom = { x = -7.69, y = 13, yaw = 270 } }, items = {} },
    { v = 1, id = "luxury12", name = "Luxury Tower Parking", kind = "residential", level = 1, w = 23.32, d = 19.38, h = 3, look = "luxury",
        bays = bay(row(row({}, 6, -7.5, 3, 16.38, 0, 6, "suv"), 6, -7.5, 3, 3, 180, 6, "suv"), 9.3, 9.7, 0),
        walls = {}, pillars = { { x = -9.4, y = 5.4 }, { x = 9.4, y = 5.4 }, { x = -9.4, y = 13.98 }, { x = 9.4, y = 13.98 } },
        gate = { x = -11.66, y = 9.69, yaw = 270, w = 5, kind = "roller" }, drive = { x = -8.5, y = 9.69, yaw = 270 },
        lift = { x = 11.66, y = 2.2, yaw = 90 },       -- (in the corner: the car of the workshop bay stood 1.5 m from its doors)
        kit = { repair = { x = -11.66, y = 14.6, yaw = 270 }, paint = { x = -11.66, y = 17.4, yaw = 270 }, custom = { x = -11.66, y = 4.2, yaw = 270 } }, items = {} },
    { v = 1, id = "hotel20", name = "Hotel Underground Parking", kind = "hotel", level = 1, w = 31.26, d = 16.6, h = 3, look = "hotel",
        bays = row(row({}, 10, -11.7, 2.6, 14, 0, 5.2, "standard"), 10, -11.7, 2.6, 2.6, 180, 5.2, "standard"),
        walls = {}, pillars = { { x = -13.4, y = 4.4 }, { x = 13.4, y = 4.4 }, { x = -13.4, y = 12.2 }, { x = 13.4, y = 12.2 } },
        gate = { x = -15.63, y = 8.3, yaw = 270, w = 5, kind = "barrier" }, drive = { x = -12.2, y = 8.3, yaw = 270 },
        lift = { x = 15.63, y = 8.3, yaw = 90 },
        kit = { repair = { x = 15.63, y = 12.6, yaw = 90 }, paint = { x = 15.63, y = 4, yaw = 90 }, custom = { x = -15.63, y = 13, yaw = 270 } }, items = {} },
    { v = 1, id = "industrial6", name = "Industrial Garage", kind = "industrial", level = 1, w = 23.32, d = 13.2, h = 3.6, look = "industrial",
        bays = bay(row({}, 6, -7.5, 3, 10.2, 0, 6, "suv"), 8.5, 3.5, 90),
        walls = {}, pillars = { { x = -9.4, y = 7.8 }, { x = 9.4, y = 7.8 } },
        gate = { x = -11.66, y = 3.8, yaw = 270, w = 5, kind = "roller" }, drive = { x = -8.5, y = 3.8, yaw = 270 },
        lift = { x = 9.6, y = 0, yaw = 0 },
        kit = { repair = { x = -4, y = 0, yaw = 0 }, paint = { x = 0, y = 0, yaw = 0 }, custom = { x = 4, y = 0, yaw = 0 } }, items = {} },
    { v = 1, id = "collector10", name = "Collector Garage", kind = "collector", level = 1, w = 23.32, d = 19.38, h = 3, look = "collector",
        bays = bay(row(row({}, 5, -6.4, 3.2, 16.48, 180, 5.6, "custom"), 5, -6.4, 3.2, 2.9, 0, 5.6, "custom"), 8.2, 9.7, 0),
        walls = {}, pillars = {},
        gate = { x = -11.66, y = 9.69, yaw = 270, w = 5, kind = "roller" }, drive = { x = -8.5, y = 9.69, yaw = 270 },
        lift = { x = 11.66, y = 9.69, yaw = 90 },
        kit = { repair = { x = 11.66, y = 4.4, yaw = 90 }, paint = { x = -11.66, y = 15, yaw = 270 }, custom = { x = 11.66, y = 15, yaw = 90 } },
        items = { { "turntable", 0, 9.69, -0.02, 0 } } },
    { v = 1, id = "single1", name = "Private Garage", kind = "private", level = 1, w = 7.44, d = 7.44, h = 3, look = "modern",
        bays = row({}, 1, -1, 3, 4.4, 0, 6, "suv"),
        walls = {}, pillars = {},
        gate = { x = -1, y = 0, yaw = 0, w = 5, kind = "roller" }, drive = { x = -1, y = 2.6, yaw = 0 },
        lift = { x = 3.72, y = 2.4, yaw = 90 },
        kit = { repair = { x = 2.3, y = 7.44, yaw = 180 }, paint = { x = 3.72, y = 4.8, yaw = 90 }, custom = { x = -3.72, y = 4.8, yaw = 270 } }, items = {} },
    { v = 1, id = "double2", name = "Double Private Garage", kind = "private", level = 1, w = 7.44, d = 11.4, h = 3, look = "modern",
        bays = row({}, 2, -2.1, 3, 8.4, 0, 6, "suv"),
        walls = {}, pillars = {},
        gate = { x = -0.6, y = 0, yaw = 0, w = 5, kind = "roller" }, drive = { x = -0.6, y = 2.6, yaw = 0 },
        lift = { x = 3.72, y = 2.4, yaw = 90 },
        kit = { repair = { x = 3.72, y = 9.6, yaw = 90 }, paint = { x = 3.72, y = 7.1, yaw = 90 }, custom = { x = 3.72, y = 4.6, yaw = 90 } }, items = {} },
    { v = 1, id = "triple3", name = "Triple Private Garage", kind = "private", level = 1, w = 15.38, d = 11.4, h = 3, look = "luxury",
        bays = bay(row(row({}, 1, -3.1, 3, 8.4, 0, 6, "suv"), 2, 0, 2.8, 8.8, 0, 5.2, "standard"), 4.6, 3, 90),
        walls = {}, pillars = {},
        gate = { x = -7.69, y = 3.4, yaw = 270, w = 5, kind = "roller" }, drive = { x = -4.6, y = 3.4, yaw = 270 },
        lift = { x = 5.4, y = 0, yaw = 0 },
        kit = { repair = { x = 6, y = 11.4, yaw = 180 }, paint = { x = 7.69, y = 7.6, yaw = 90 }, custom = { x = -6, y = 11.4, yaw = 180 } }, items = {} },
    { v = 1, id = "workshop2", name = "Two-Car Workshop", kind = "workshop", level = 1, w = 15.38, d = 13.4, h = 3.6, look = "industrial",
        bays = row({}, 2, -2.2, 4.4, 10.4, 0, 6, "workshop"),
        walls = {}, pillars = {},
        gate = { x = -7.69, y = 3.8, yaw = 270, w = 5, kind = "roller" }, drive = { x = -4.6, y = 3.8, yaw = 270 },
        lift = { x = 5.4, y = 0, yaw = 0 },
        kit = { repair = { x = -6, y = 13.4, yaw = 180 }, paint = { x = 6, y = 13.4, yaw = 180 }, custom = { x = 7.69, y = 8.6, yaw = 90 } }, items = {} },
}

return require("vcl_memory").page("vcl_parking_plan_data", D)
