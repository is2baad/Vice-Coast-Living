-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL living: the first things a player can do with the furniture of a home - sit on a chair or a sofa, lie on a
-- bed, switch a light - and the base the next ones stand on.
--
--   L.points(model, def)   where a body goes on a model (relative to it), from its measured seat or from its box
--   L.new(o)               the interaction itself: idle -> prompt -> entering -> using -> leaving
--   L.rooms(o)             which rooms of a home are dark, the switches beside the doors, the text to save
--   L.game(ray)            the game port: the ONLY function here that calls the game
--   L.source(app, remote)  what L.new asks about furniture and homes, answered by VCL's own modules
--
-- The rule everything here serves: the player never stays stuck. Whatever ends an interaction (a key, a time limit,
-- the furniture taken away, an error, the script stopping) goes through :release(), which stops the pose, gives back
-- weight and collision and puts the player on a free spot. What a failing game refuses is owed and asked again.
--
-- Same conventions as vcl_geometry: metres, z up, radians, heading 0 looks along +Y, turning left is positive.
-- Furniture of the game looks along its own -Y (seen on the shapes: backs and headboards are on the +Y side), so a
-- person sitting on it has the heading of the furniture plus half a turn.
-- Common subset of Luau and Lua 5.1. Tested outside the game; what the game alone can tell is written at WAYS.

local Near = require("vcl_memory").spare("vcl_living_near")        -- (for where he is: loaded when used)
local G = require("vcl_geometry")

local L = {}

L.STAND = 1.0           -- a standing person's origin above the floor (as vcl_shell)
L.REACH = 1.35          -- metres to a seat, a bed side or a lamp
L.SWITCH_REACH = 0.95
L.DOTS = 3.0             -- metres: from here a thing he could use shows its white dot
L.LEVEL = 0.7           -- the furniture stands on the same floor as the player, within this
L.CONE = 1.4            -- radians: what is further aside than this is not what the player looks at...
L.CLOSE = 0.5           -- ...unless it is this near
L.SCAN = 0.15           -- seconds between two looks around
L.TRY = 2.5             -- seconds one way of sitting has to be taken by the game
L.ENTER_MAX = 6         -- seconds for all of them
L.POSED = 7             -- seconds from the start of a way to a character who sits: up to 5 were seen, walk included
L.POSED_Z = 0.3         -- metres from the height asked for: nearer than this, he has really taken the pose
L.WALK = 4.5            -- metres from the seat while he walks to it (round a bed)
L.LEAVE_MAX = 5         -- seconds the game has to stand the character up by itself
L.STANDS = 0.4          -- seconds on his feet, clear of the pose, before it is over whatever the game says
L.LEAVE_MIN = 0.2
L.LOST = 0.6            -- seconds without the pose before we say that the game ended it
L.MOVED = 0.03          -- metres: the furniture moved
L.TURNED = 0.03         -- radians: it turned
L.AWAY = 1.6            -- metres from the seat: the player is not on it any more
L.ARM = 1.0             -- a move key already down when the interaction starts counts only after this
L.HINT = 4              -- seconds the "get up" line stays
L.SWITCH_FACE = 0.45     -- radians: nearer than this to where he looks, a light switch comes before a door
L.NOTICE = 3            -- seconds "no room" stays
L.REFUSED = 120         -- seconds before a kind of seat that the game refused is offered again
-- The chair itself. Seen in game on 27 Dec 2026 (prop_am_chair_modern_12a at a round table): with the chair's own collision
-- the game keeps him on his feet beside it, whatever the pose asked for ; without it, and the chair drawn 0.35 m back from
-- the table, sit_chair is taken in 2.7 s, exactly on the seat, the hands under the edge of the table.
L.LOOSE = { chair = true, office = true, stool = true, barstool = true }    -- no collision from the start ; the others when he stays standing
L.KNEES = 0.35          -- metres from his hips to the edge of a table before him
L.PULL = 0.6            -- metres a chair is drawn back at most
L.SLIDE = 0.4           -- seconds it takes
L.CLEAR = 0.25          -- metres he must be out of its box before it goes back and stops people again
L.TABLE = { 0.5, 1.15 } -- metres above the floor: what is as high as that may be a table or a counter
L.PAUSES = { 5, 15, 60 }    -- seconds without interactions after an error, the next, all the others
L.OWED = 0.25           -- seconds between two attempts to give back what is still owed
L.TEXT = {
    sit = "E   Sit down", lie = "E   Lie down", up = "E   Get up",
    lamp_on = "E   Turn on the lamp", lamp_off = "E   Turn off the lamp",
    no_room = "There is no room to sit here",
    light_on = "E   Turn on the light", light_dim = "E   Dim the light", light_off = "E   Turn off the light",
}

local abs, sqrt, min = math.abs, math.sqrt, math.min
local function flat(ax, ay, bx, by) return sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end

-- Exact values per model -------------------------------------------------------------------------------------------
-- Measured on the shapes of the game's models (local files, read only): name = seat height : x1,x2,front,back of the
-- flat part a body sits or lies on, in centimetres, seen with the front of the piece along -Y. Several flats for a
-- corner sofa. "qN@" first: the front of the piece is turned by N quarter turns (1 = +X, 2 = +Y, 3 = -X).
-- "prop_am_" is left out of the names. A model that is not here gets the default of its class, from its box.
local MEASURED = [[
mint_ferry_lounge_seating_01=45:-149,-47,-25,22;-42,-9,-20,17;-7,96,-25,25;98,148,-25,25
mint_lounge_ball_chair_01a_1s=34:-31,17,-49,-21 chair_arm_01a=44:-34,33,-95,-40 chair_arm_03a=44:-33,34,-86,-26
chair_arm_04a=46:-36,38,-73,-16 chair_arm_04b=45:-83,82,-44,13 chair_arm_05a=46:-35,37,-89,-32
chair_arm_06a=47:-28,27,-74,-19 chair_arm_07a=45:-26,24,-43,7 chair_arm_08a=45:-38,36,-81,-23
chair_arm_10a=45:-26,27,-35,5 chair_arm_10b=45:-26,27,-35,5 chair_arm_11a=45:-21,22,-32,10
chair_arm_12a=45:-26,27,-50,4 chair_arm_14a=45:-30,30,-51,6 chair_arm_14a_worn=45:-30,30,-51,-1
chair_arm_14b=50:-30,30,-53,4 chair_arm_14c=54:-38,37,-76,2 chair_arm_15a=45:-30,28,-36,21
chair_arm_18a=45:-27,26,-28,20 chair_arm_19a=45:-37,36,-38,20 chair_arm_20a=45:-27,26,-28,20
chair_club_01a=45:-26,26,-44,8 mint_footstool_01a=45:-47,48,-42,40
mint_modular_couches_01a=47:-139,-89,-76,82;-84,-2,76,132 mint_modular_couches_01b=q2@47:-108,75,84,140;87,137,-80,82
mint_modular_couches_01c=46:-139,-89,-78,82;-86,-1,80,132;1,134,50,120 mint_padded_bench_seat_01a_5s=40:-201,201,-75,8
sofa_01a_1s=40:-31,31,-79,-14 sofa_01a_2s=39:-64,66,-77,-15 sofa_02a_1s=57:-60,-28,-97,-24;27,60,-97,-24
sofa_02a_2s=40:-56,56,-101,-36 sofa_02a_l=40:-230,-97,-100,-36;-97,-37,-303,-36 sofa_03a_1s=46:-35,35,-46,7
sofa_03a_2s=45:-67,66,-56,4 sofa_03a_3s=45:-86,84,-56,4 sofa_05a_3s=40:-125,125,-89,-24 sofa_07a_1s=45:-36,36,-41,14
sofa_07a_2s=45:-75,75,-41,14 sofa_07a_3s=45:-114,114,-41,14 sofa_08a_2s=45:-70,0,-41,11;2,70,-41,11
sofa_08a_3s=45:-104,106,-44,11 sofa_09a_l=39:-174,-74,-103,85;-74,201,22,87
sofa_09a_r=q2@39:-201,74,22,87;74,174,-103,84 sofa_10a_1s=40:-50,53,-38,27 sofa_10a_2s=40:-101,104,-42,23
sofa_11a_1s=44:-21,21,-45,8 sofa_11a_3s=44:-91,94,-45,8 sofa_13a_2s=41:-144,148,-52,10 sofa_15a_3s=44:-109,109,-52,8
sofa_18a_2s=46:-87,88,-42,18 sofa_20a_1s=40:-35,33,-43,12 sofa_20a_3s=39:-93,94,-43,12 sofa_21a_2s=45:-80,80,-52,8
sofa_22a_2s=44:-85,85,-51,4 sofa_23b_2s=46:-77,78,-90,-40 sofa_24a_2s=45:-81,82,-94,-37 sofa_25a_2s=46:-90,90,-90,-32
sofa_28a_3s=40:-118,117,-95,-32 sofa_31a_2s=45:-72,-2,-36,19;1,71,-36,19 sofa_32a_2s=39:-73,72,-45,8
sofa_33a_1s=44:-35,35,-42,13 sofa_34a_1s=45:-38,37,-80,-24 sofa_34a_2s=45:-78,77,-80,-24
sofa_34a_3s=45:-117,116,-79,-24 sofa_35a_1s=44:-38,40,-56,-1 sofa_35a_2s=44:-81,79,-56,2 sofa_36a_1s=42:-40,40,-45,20
sofa_36a_2s=40:-80,80,-45,20 sofa_37a_3s=44:-99,101,-103,-45 sofa_38c_l=42:-100,0,-89,-9;5,100,1,63;102,167,1,41
sofa_39a_4s=40:-136,134,-45,20 sofa_40a_2s=45:-87,88,-85,-27 sofa_41a_2s=44:-59,58,-48,5 sofa_42a_2s=45:-102,98,-25,35
sofa_corner_01a=40:-159,-102,-103,-38;-102,-34,-150,-43 sofa_corner_01b=40:-306,-101,-102,-35;-99,-51,-290,-35
sofa_corner_02a=45:-107,38,0,54;41,128,-88,-3 sofa_corner_04a=45:14,72,-146,-18;72,217,-73,-18
sofa_curved_bk04_01b=46:-226,226,-20,47 sofa_foam_01a_1s=40:-34,34,-42,16 sofa_modern_01a=41:-124,126,-48,19
sofa_modern_15a=45:-90,-35,-90,90;-35,35,35,90;35,90,-90,90 sofa_ratan_01a_1s=44:-38,22,-38,17
sofa_ratan_01a_2s=44:-61,61,-38,17 sofa_ratan_corner_01a=45:-38,17,-38,17 bench_26a=45:-115,115,-20,20
bench_26c=45:-19,19,-46,44 bench_int_01a=45:-60,60,-22,22 bench_int_02b=45:-107,108,-39,36
bench_int_03a=45:-26,26,-79,79 bench_int_04a=45:-90,-32,-75,-28;-27,30,-75,-28;35,93,-75,-25
bench_int_04b=45:-61,-3,-75,-28;4,62,-75,-28 bench_int_07a=45:-120,120,-71,-1 bench_int_08a=45:-96,96,-27,26
bench_int_09a=45:-75,75,-60,60 bench_int_11a=45:-101,79,-23,22 bench_pew_01a=45:-94,94,-34,13
bench_shop_surf_01a=45:-95,0,-30,15 bench_wait_02a=45:-113,-21,17,60;-18,17,-130,32;19,112,14,60
bench_wait_03a=45:-96,-36,-68,-20;-28,29,-68,-20;36,94,-68,-20
bench_wait_03b=45:-128,-68,-68,-20;-61,-3,-68,-20;4,62,-68,-20;69,127,-68,-20 bench_wood_01b=44:-95,95,-50,4
bench_wood_02a=45:-64,66,-24,24 mint_bed_love_hotel_01a=q1@60:-80,87,-112,118 bed_bk04_apt_1_01a=60:-97,98,-237,1
bed_double_02a=60:-76,79,-217,0 bed_double_02b=60:-76,74,-217,0 bed_double_04a=60:-72,72,-105,108
bed_double_05a=61:-75,78,-224,1 bed_double_int101_mot1_01a=60:-88,87,-235,0
bed_double_int101_mot1_01b=60:-88,87,-235,0 bed_double_int101_mot1_01c=62:-85,85,-234,1
bed_double_nb15b_hotel_01a=60:-85,85,-248,2 bed_double_nm16_apt_1_01a=61:-85,85,-257,0
bed_double_ornate_01a=60:-76,74,-242,1 bed_double_ornate_01b=59:-74,76,-237,0 bed_double_ornate_01c=62:-78,77,-246,2
bed_fold_01a=61:-52,52,-105,107 bed_king_02a=61:-112,111,-234,1 bed_queen_01a=60:-83,82,-226,2
bed_queen_02a=61:-88,87,-232,0 bed_queen_03a=62:-83,84,-234,1 bed_queen_04a=60:-82,83,-230,2
bed_queen_nb13b_01a=61:-81,84,-225,2 bed_twin_02a=61:-55,55,-217,1 bed_twin_03a=59:-52,53,-215,2
furnset02_bed_queen_01a=61:-85,85,-239,1 chair_bk04_01a=45:-25,25,-30,16 chair_camping_01a=45:-30,30,-31,14
chair_camping_02a=44:-22,21,-17,20 chair_canvas_01a=q3@45:-24,22,-28,27 chair_dated_01a=44:-28,27,-60,-16
chair_dated_01b=44:-85,-30,-61,-16;-28,27,-61,-16;30,85,-61,-16 chair_dated_02a=44:-28,27,-61,-16
chair_dated_02b=44:-85,-30,-61,-16;-28,27,-61,-16;30,85,-61,-16 chair_deck_01a=34:-30,30,-40,8
chair_fold_01a=45:-20,20,-35,15 chair_gaming_01a=45:-27,25,-27,16 chair_leather_01a=44:-27,28,-34,21
chair_metal_02a=45:-21,24,-5,42 chair_metal_02c=45:-20,24,-6,42 chair_metal_02b=45:-23,22,-32,16
chair_metal_03a=45:-26,24,-24,21 chair_metal_04a=45:-24,23,-26,24 chair_metal_07a=45:-20,20,-28,14
chair_metal_08a=45:-25,25,-27,13 chair_metal_09a=45:-22,21,-57,-14 chair_metal_11a=44:-23,22,-25,23
chair_metal_12a=45:-26,26,-34,8 chair_metal_13a=45:-18,22,-28,12 chair_metal_15a=44:-26,26,-26,19
chair_metal_15b=52:-26,26,-44,6 chair_metal_16a=45:-20,20,-20,22 chair_metal_18a=45:-26,26,-35,8
chair_metalpatio_01a=45:-21,19,-21,17 chair_metalpatio_02a=45:-21,22,-21,19 chair_modern_01a=45:-28,27,-26,22
chair_modern_02a=45:-27,26,-25,23 chair_modern_04a=44:-27,25,-24,26 chair_modern_05a=45:-26,26,-29,21
chair_modern_06a=45:-25,25,-27,13 chair_modern_07a=46:-30,30,-30,25 chair_modern_08a=46:-32,33,-29,21
chair_modern_09a=46:-36,36,-34,24 chair_modern_10a=45:-35,35,-60,-5 chair_modern_11a=45:-26,29,-24,20
chair_modern_12a=45:-26,27,-39,16 chair_modern_14a=45:-33,34,-38,19 chair_modern_14b=45:-69,69,-38,19
chair_modern_19a=43:-41,41,-52,10 chair_modern_21a=41:-39,38,-35,25 chair_modern_23a=45:-26,26,-36,14
chair_modern_24a=45:-25,25,-27,18 chair_modern_26a=45:-25,23,-28,19 chair_modern_30a=45:-27,28,-29,-6
chair_modern_33a=45:-31,32,-31,22 chair_modern_36a=43:-34,33,-37,21 chair_modern_38a=45:-29,29,-33,22
chair_modern_40a=45:-26,27,-36,16 chair_modern_41a=45:-32,33,-36,19 chair_modern_41b=45:-108,107,-36,19
chair_modern_41c=45:-36,19,-36,19 chair_ornate_01a=47:-29,28,-28,19 chair_ornate_01b=47:-29,29,-28,20
chair_plastic_01a=44:-22,23,-19,26 chair_plastic_01b=62:-23,22,-19,26 chair_plastic_02a=45:-25,12,-27,20
chair_plastic_03a=46:-26,26,-28,22 chair_plastic_03b=58:-26,26,-30,22 chair_plastic_04a=45:-27,28,-26,22
chair_plastic_04b=45:-27,28,-24,21 chair_plastic_06a=45:-25,25,-29,19 chair_plastic_06b=58:-25,25,-43,4
chair_plastic_07a=45:-25,27,-31,16 chair_plastic_08a=44:-4,26,-31,17 chair_rocking_01a=45:-28,29,-35,28
chair_waiting_01a=45:-24,26,-25,23 chair_waiting_02a=45:-26,27,-27,16 chair_waiting_03a=40:-28,30,-35,25
chair_wicker_01a=45:-27,28,-65,-17 chair_wicker_01b=45:-27,28,-65,-17 chair_wicker_02a=45:-24,24,-28,18
chair_wicker_02b=45:-23,22,-28,17 chair_wicker_02c=44:-24,24,-28,17 chair_wicker_03a=45:-30,26,-23,22
chair_wicker_04a=44:-25,27,-33,17 chair_wicker_05a=45:-24,24,-33,15 chair_wicker_05b=45:-34,34,-43,12
chair_wicker_05c=44:-68,69,-43,12 chair_wicker_06a=46:-33,32,-40,10 chair_wicker_07a=45:-25,25,-29,26
chair_wicker_08a=44:-33,32,-39,16 chair_wicker_08b=44:-93,94,-39,16 chair_wicker_09a=44:-20,20,-30,20
chair_wood_01a=45:-26,24,-25,22 chair_wood_02a=45:-27,26,-32,16 chair_wood_03a=45:-25,25,-23,24
chair_wood_04a=45:-27,26,-21,6 chair_wood_04b=45:-32,31,-22,25 chair_wood_05b=45:-24,24,-24,29
chair_wood_06a=45:-25,25,-28,17 chair_wood_07a=45:-21,21,-20,25 chair_wood_07b=45:-21,21,-20,25
chair_wood_09a=45:-25,25,-25,23 chair_wood_09b=45:-25,25,-22,23 chair_wood_12a=44:-23,22,-31,12
chair_wood_13a=45:-26,27,-22,22 chair_wood_15a=45:-22,21,-23,22 chair_wood_18a=44:-20,20,-25,20
chair_wood_19a=45:-24,24,-30,13 chair_wood_20a=44:-21,22,-26,21 chair_stool_01a=75:-17,18,-17,18
chair_stool_01b=75:-19,19,-19,19 chair_stool_02a=75:-18,18,-18,18 chair_stool_02b=45:-18,18,-18,18
chair_stool_03a=75:-17,18,-19,18 chair_stool_04a=74:-21,24,-28,22 chair_stool_05a=75:-24,23,-26,24
chair_stool_06a=75:-20,20,-26,16 chair_stool_07a=75:-20,20,-20,20 chair_stool_09a=75:-22,21,-28,18
chair_stool_10a=75:-16,14,-16,17 chair_stool_11a=75:-20,20,-20,20 chair_stool_12a=76:-25,23,-23,22
chair_stool_13a=75:-20,23,-31,9 chair_stool_14a=45:-23,22,-22,22 chair_stool_17a=40:-22,21,-23,22
chair_stool_17b=68:-21,21,-23,22 chair_stool_19a=45:-30,30,-30,30 chair_stool_20a=47:-38,38,-38,38
chair_stool_22a=50:-25,25,-25,25 chair_stool_24a=74:-26,24,-31,16 chair_stool_25a=45:-60,60,-30,30
chair_stool_26a=75:-20,20,-24,16 chair_stool_27a=75:-20,20,-20,20 chair_stool_33a=45:-20,20,-20,20
chair_stool_35a=45:-22,20,-22,20 chair_stool_35b=45:-22,20,-22,20 chair_stool_37a=46:-23,22,-22,23
chair_stool_38a=44:-74,73,-21,21 chair_stool_39a=40:-19,21,-27,25 chair_stool_40a=75:-21,21,-22,23
chair_stool_44a=50:-26,24,-26,24 chair_stool_46a=75:-20,20,-24,19 chair_stool_47a=45:-18,18,-18,18
chair_stool_48a=45:-18,17,-18,17 chair_stool_49a=45:-21,19,-21,19 chair_stool_50a=75:-23,22,-24,21
chair_stool_51a=39:-18,17,-23,22 chair_stool_52a=45:-18,17,-18,19 chair_stool_53a=41:-50,53,-44,44
chair_stool_bk04_01a=75:-14,16,-16,17 chair_office_01a=44:-22,21,-28,19 chair_office_01b=45:-22,20,-23,19
chair_office_02a=44:-26,26,-28,22 chair_office_03a=45:-23,22,-29,23 chair_office_04a=45:-24,24,-29,24
chair_office_05a=45:-29,29,-26,28 chair_office_06a=45:-28,29,-26,24 chair_office_07a=46:-23,24,-29,16
chair_office_08a=45:-26,27,-28,22 chair_office_09a=45:-25,25,-33,17 chair_office_11a=45:-22,23,-27,21
chair_office_sn42_01a=44:-22,23,-28,12]]
-- (kept as this text, a model is read when it is asked: as tables, they took 130 KiB)
MEASURED = " " .. MEASURED:gsub("\n", " ") .. " "
local function measured(...) return Near.measured(...) end
-- Whole points written by hand for a model (as L.points returns them), for the day one needs it.
L.POINTS = {}

function L.exact(model)
    local _, at = MEASURED:find(" " .. model:gsub("^prop_am_", "") .. "=", 1, true)
    return at and measured(MEASURED:sub(at + 1, MEASURED:find(" ", at, true) - 1)) or nil
end

-- The ways to take a pose, best first --------------------------------------------------------------------------------
-- { scenario, how, lift }. how "at": the game plays the scenario at the computed place (TASK_START_SCENARIO_AT_POSITION);
-- how "place": the player is put there, without weight nor collision, and plays it where he is
-- (TASK_START_SCENARIO_IN_PLACE_HASH, the form working scripts use in game). lift: metres added to the height given.
-- The names are the game's own (list of 1.0.2.1 scenarios kept by VISE's menu, from the public gta6-runtime-hashes
-- table). SEEN IN GAME on 26 Dec 2026 (24 tries on a chair, a sofa and a bed):
--   "at" + the height of the seat: he turns round, sits down and gets up by himself, on all three;
--   "at" + the floor, and "place" at any height: he stays on his feet, though the game says the scenario is in use.
-- On a bed, lying_beachchair_flat_sunbathe_faceup lays him on his back, head on the pillow; sit_bed_watchtv sits him
-- against the headboard; the cabana poses lie across the bed whatever the heading asked for; lying_ground_sleep_pillow
-- stands on the mattress or lies head to foot.
-- So the game's word is not enough: the origin of a character who sits is AT the height asked for (within a centimetre),
-- one metre above the floor when he stands. `base`: "seat" gives the height of the seat, "floor" the floor.
-- The heights the clips themselves were made for (their entries, read on this machine): 0.50 m for a chair, an armchair and a
-- bench, 0.45 for a sofa, 0.75 for a bar stool, 0.60 for the TV in bed. Every seat of the plans is within 6 cm of its own.
local function ways(names)
    local out = {}
    for _, n in ipairs(names) do out[#out + 1] = { scenario = n, how = "at", base = "seat", lift = 0, turn = 0 } end
    return out
end
L.WAYS = {
    chair = ways({ "sit_chair", "sit_chair_bored" }),
    armchair = ways({ "sit_armchair", "sit_chair" }),
    ["armchair/low"] = ways({ "sit_sofa_middle", "sit_armchair" }),
    office = ways({ "sit_officechair", "sit_chair" }),
    stool = ways({ "sit_chair_noback", "sit_bench_noback" }),
    barstool = ways({ "sit_barstool", "sit_chair_noback" }),
    bench = ways({ "sit_bench", "sit_bench_noback" }),
    ["sofa/left"] = ways({ "sit_sofa_leftside", "sit_sofa_middle" }),
    ["sofa/middle"] = ways({ "sit_sofa_middle", "sit_armchair" }),
    ["sofa/right"] = ways({ "sit_sofa_rightside", "sit_sofa_middle" }),
    ["sofa/single"] = ways({ "sit_sofa_middle", "sit_armchair" }),
    ["bed/left"] = ways({ "lying_beachchair_flat_sunbathe_faceup", "sit_bed_watchtv" }),
    ["bed/right"] = ways({ "lying_beachchair_flat_sunbathe_faceup", "sit_bed_watchtv" }),
    ["bed/single"] = ways({ "lying_beachchair_flat_sunbathe_faceup", "sit_bed_watchtv" }),
}
-- Other ways to sit there, without anything in the hands: from the second time on, turn by turn with the first one. Names of the
-- same list, NOT seen in game: one that leaves him on his feet is not asked again, and he sits down the usual way at once.
L.VARIED = {
    chair = { "sit_chair_bored" }, armchair = { "sit_armchair_bored" }, barstool = {},
    bench = { "sit_bench_bored" },
    ["sofa/left"] = { "sit_sofa_leftside_bored" }, ["sofa/middle"] = { "sit_sofa_middle_watchtv", "sit_sofa_middle_bored" },
    ["sofa/right"] = { "sit_sofa_rightside_watchtv", "sit_sofa_rightside_bored" }, ["sofa/single"] = { "sit_sofa_middle_watchtv", "sit_sofa_middle_bored" },
}
L.VARY = true

-- The interaction ----------------------------------------------------------------------------------------------------
-- o.port      the game (see L.game)
-- o.pieces()  -> the pieces of the home the player is in: { id, uid, model, x, y, z, h, flags }, or nil outside
-- o.piece(id, uid) -> the same piece as it stands now, or nil when it or its home is gone
-- o.def(model) -> { bb_min, bb_max }
-- o.busy()    -> true while edit mode, a menu, the phone or the tablet is open
-- o.taken()   -> true while E belongs to something else (a door in reach, a passage in progress)
-- o.hint(text or nil), o.log(line)
-- o.lamp(piece, flags) -> true when a lamp of the furniture got these flags (kept with the furniture), or nil, code
-- o.switches() -> { { x, y, z, on, ... }, ... } (see L.rooms), o.toggle(switch)
function L.new(o)
    local self = { o = o, port = o.port, log = o.log or function() end, clock = 0, state = "idle", points = {},
        job = nil, best = nil, owing = nil, scan_at = 0, errors = 0, fails = 0, calm = 0, pause_until = 0,
        choice = {}, sat = {}, dull = {}, refused = {}, said = {}, quiet_until = 0, chairs = {}, loose = {} }
    return setmetatable(self, { __index = L })
end

function L:_hint(text)
    if self.hinted == text then return end
    if self.o.hint then self.o.hint(text) end
    self.hinted = text
end

-- One seat, where its furniture stands now: moved, it is another one.
local function seat_of(p, pt)
    return string.format("%s/%s/%.2f/%.2f/%.2f/%.2f/%.2f", tostring(p.id), tostring(p.uid), p.x, p.y, p.h, pt.x, pt.y)
end

function L:_state(name)
    if self.state == name then return end
    self.state, self.since = name, self.clock
end

-- An interaction is in progress (or the player is still being given back).
function L:active() return self.job ~= nil or self.owing ~= nil end

local spot = {}
local function world(piece, x, y)
    spot.x, spot.y, spot.z, spot.heading = piece.x, piece.y, piece.z, piece.h
    local wx, wy = G.to_world(spot, x, y, 0, 0)
    return wx, wy
end

-- Seats with a back and arms: from behind or from the side the game walks him into them, and he stays on his feet
-- (seen in game, 26 Dec 2026). How far the player is in front of the seat, the way it looks: metres.
L.CLOSED = { sofa = true, armchair = true }
L.FRONT = 0.25
local function ahead(piece, pt, x, y, px, py)
    local h = piece.h + pt.h
    return (py - y) * math.cos(h) - (px - x) * math.sin(h)
end

-- What the player could use from where he stands: the nearest, what he looks at first.
function L:_look(px, py, pz, ph)
    local base, list, more = pz - L.STAND, {}, {}
    local function offer(d, reach, x, y, kind, piece, point, switch)
        if d > reach then
            if d < L.DOTS then more[#more + 1] = { x, y, (piece or switch).z + (L.UP[kind] or 0.5), d = d } end
            return
        end
        local dx, dy = x - px, y - py
        local off = (dx * dx + dy * dy < 0.01) and 0 or abs(G.delta(math.atan2(-dx, dy), ph))
        if off > L.CONE and d > L.CLOSE then return end
        list[#list + 1] = { kind = kind, piece = piece, point = point, switch = switch, cost = d + 0.5 * off, x = x, y = y }
    end
    for _, p in ipairs(self.o.pieces() or {}) do
        if abs(p.z - base) <= L.LEVEL and flat(px, py, p.x, p.y) < 5 then
            for _, pt in ipairs(self:_points(p.model)) do
                local _, key = L.ways(pt)
                local seat = self.refused[seat_of(p, pt)]
                local sx, sy = world(p, pt.x, pt.y)
                -- Somebody of ours sits there (vcl_people).
                if self.o.occupied and self.o.occupied(sx, sy) then seat = math.huge end
                if not (self.refused[key] and self.clock < self.refused[key]) and not (seat and self.clock < seat) then
                    local x, y = sx, sy
                    local d = flat(px, py, x, y)
                    -- A bed is reached from its side: the way there counts, not the middle of the mattress.
                    if pt.kind == "lie" and pt.exits[1] then
                        local ex, ey = world(p, pt.exits[1][1], pt.exits[1][2])
                        d = min(d, flat(px, py, ex, ey))
                    end
                    if not (pt.kind == "sit" and L.CLOSED[pt.class]) or ahead(p, pt, x, y, px, py) >= L.FRONT then
                        offer(d, L.REACH, x, y, pt.kind, p, pt)
                    end
                end
            end
        end
    end
    for _, s in ipairs(self.o.switches and self.o.switches() or {}) do
        if abs(s.z - base) <= L.LEVEL then
            offer(flat(px, py, s.x, s.y), L.SWITCH_REACH, s.x, s.y, "switch", nil, nil, s)
        end
    end
    table.sort(more, function(a, b) return a.d < b.d end)
    self.seen = {}
    for i = 1, min(4, #more) do
        if self:_sees(px, py, base, more[i][1], more[i][2]) then self.seen[#self.seen + 1] = more[i] end
    end
    table.sort(list, function(a, b) return a.cost < b.cost end)
    for i = 1, min(3, #list) do
        if self:_sees(px, py, base, list[i].x, list[i].y) then return list[i] end
    end
    return nil
end

-- Is he looking at a light switch within reach? A door in reach leaves him the key then.
function L:switch_ahead()
    if self.job or not self.o.switches then return false end
    local x, y, z, h = self.port.where()
    if not x then return false end
    for _, s in ipairs(self.o.switches()) do
        if abs(s.z - (z - L.STAND)) <= L.LEVEL and flat(x, y, s.x, s.y) <= L.SWITCH_REACH
            and abs(G.delta(math.atan2(-(s.x - x), s.y - y), h or 0)) <= L.SWITCH_FACE then return true end
    end
    return false
end

local function text_of(...) return Near.text_of(...) end

-- Where the thing its line speaks of is, for the prompt (vcl_prompt): x, y, z, or nil.
L.UP = { sit = 0.55, lie = 0.6, switch = 1.2, lamp = 0.5 }      -- metres above the thing's own place
-- What he sees near by and cannot use yet: { { x, y, z }, ... }, or nil.
function L:around()
    if self.job or self.clock > self.scan_at + 0.3 then return nil end
    return self.seen
end

-- One game tick. Never raises; returns true when all went well.
function L:step(dt)
    self.clock = self.clock + (type(dt) == "number" and dt > 0 and dt or 0)
    if #self.chairs > 0 then self:_slide() end
    if self.owing and not self:_settle(false) then return false end
    if self.clock < self.pause_until then return false end
    local ok, err = pcall(self._tick, self)
    if ok then
        if self.errors > 0 and self.clock - self.calm > 60 then self.errors = 0 end
        return true
    end
    self.errors, self.fails, self.calm = self.errors + 1, self.fails + 1, self.clock
    self.pause_until = self.clock + (L.PAUSES[self.errors] or L.PAUSES[#L.PAUSES])
    if self.fails <= 5 then pcall(self.log, "VCL|LIVING|ERROR|" .. self.state .. "|" .. tostring(err)) end
    self:release("error")
    return false
end

-- He sits, lies, comes or goes: every tick. (_changed: what he uses is no longer what or where it was.)
function L:_changed()
    local job = self.job
    local a, b = job.piece, self.o.piece(job.piece.id, job.piece.uid)
    if not b then return "gone" end
    if a.model ~= b.model then return "gone" end
    if G.distance(a.x, a.y, a.z, b.x, b.y, b.z) > L.MOVED or abs(G.delta(a.h, b.h)) > L.TURNED then return "moved" end
    return nil
end

function L:_run()
    local o, port, job = self.o, self.port, self.job
    local why = self:_changed()
    if why then return self:release(why) end
    if o.busy and o.busy() then return self:release("busy") end
    local x, y, height, _, who = port.where()
    if not x then return self:release("no_player") end
    if who ~= job.who then return self:release("other") end        -- the player is somebody else now, who sits nowhere
    if not port.well() then return self:release("unwell") end
    local exit, moving = port.exit(), port.moving()
    -- He was still walking when he pressed E: that key counts once it has been let go (or held on purpose).
    if not moving or self.clock - job.t0 > L.ARM then job.armed = true end
    local out = (exit and self.clock > job.t0) or (moving and job.armed)
    if self.state == "entering" then
        if out then return self:release("cancelled") end
        -- Taken elsewhere before he sat (a mission, another mod): the next way would bring him back here.
        if flat(x, y, job.x, job.y) > L.WALK then return self:release("away") end
        if job.wait then
            -- The chair is being drawn back. If it cannot be, he sits all the same.
            local c = job.chair
            if (c.solid or c.off ~= c.to) and self.clock - job.drawn < L.SLIDE + 1 then return end
            job.wait = nil
            if not self:_next() then return self:_refuse("refused") end
            return
        end
        if port.playing(job.way) then
            if not job.way.extra then self.choice[job.key] = job.order[job.n] end
            self:_say("way/" .. job.key, string.format("WAY|%s|%s|%s|seconds=%.1f", job.key, job.way.how, job.way.scenario, self.clock - job.tried))
            self:_state("using")
            job.seen = self.clock
            self.log(string.format("VCL|LIVING|USE|%s|%s|%s|%s", job.piece.id, job.piece.model, job.key, job.way.scenario))
            return self:_hint(L.TEXT.up)
        end
        if self.clock - job.tried > L.ENTER_MAX then return self:_refuse("timeout") end
        if not job.asked or self.clock - job.tried > L.TRY then
            if job.way.extra then self.dull[job.way.scenario] = true end
            self:_say("no/" .. job.key .. job.n, string.format("REFUSED|%s|%s|%s", job.key, job.way.how, job.way.scenario))
            if not self:_next() then return self:_refuse("refused") end
        end
        return
    end
    if self.state == "using" then
        if self.clock - self.since > L.HINT then self:_hint(nil) end
        if out then
            self:_state("leaving")
            self:_hint(nil)
            return port.stop(false)
        end
        if port.playing(job.way) then job.seen = self.clock end
        if self.clock - job.seen > L.LOST then return self:release("ended") end
        local d = flat(x, y, job.x, job.y)
        if not job.posed then
            if d < 0.6 and abs(height - job.z) < L.POSED_Z then
                job.posed = true
                self.sat[job.key] = (self.sat[job.key] or 0) + 1
                self:_say("posed/" .. job.key, string.format("POSED|%s|%s|seconds=%.1f", job.key, job.way.scenario, self.clock - job.tried))
            elseif d > L.WALK then
                return self:release("away")
            elseif self.clock - job.tried > L.POSED then
                self:_say("standing/" .. job.key .. job.n, string.format("STANDING|%s|%s|%s", job.key, job.way.how, job.way.scenario))
                if job.way.extra then self.dull[job.way.scenario] = true else self.choice[job.key] = nil end
                if not job.way.extra and not job.chair and job.prop and job.point.kind == "sit" then
                    -- What he wanted to sit on stopped him: once more without its collision, and so from now on.
                    self.loose[job.piece.model] = true
                    port.stop(true)
                    job.n = 0
                    self:_draw(job)
                    return self:_state("entering")
                end
                if not self:_next() then return self:_refuse("standing") end
                self:_state("entering")
                return
            end
            return
        end
        if d > L.AWAY then return self:release("away") end
        return
    end
    -- leaving: the game stands him up by itself, for a while
    local t = self.clock - self.since
    if t >= L.LEAVE_MIN and not port.playing(job.way) then
        job.up = true           -- he got up by himself: nothing left to interrupt
        return self:release("left")
    end
    -- On his feet although the game still names the pose: the pose is cut, he does not wait for it.
    if abs(height - job.floor - L.STAND) < 0.15 then
        job.feet = job.feet or self.clock
        if self.clock - job.feet >= L.STANDS then return self:release("left") end
    else
        job.feet = nil
    end
    if t > L.LEAVE_MAX then return self:release("left") end
end

function L:_tick()
    if self.job then return self:_run() end
    local o, port = self.o, self.port
    if (o.busy and o.busy()) or (o.taken and o.taken()) then
        self.best = nil
        self:_state("idle")
        return self:_hint(nil)
    end
    -- Read every tick: a press must not wait for the next look around.
    local pressed = port.pressed()
    if pressed or self.clock >= self.scan_at then
        self.scan_at = self.clock + L.SCAN
        local x, y, z, h = port.where()
        self.best = x and self:_look(x, y, z, h or 0) or nil
    end
    if not self.best then
        self:_state("idle")
        return self:_hint(self.clock < (self.notice or 0) and L.TEXT.no_room or nil)
    end
    self:_state("prompt")
    self:_hint(text_of(self.best))
    if pressed and self.clock >= self.quiet_until then self:_use(self.best) end
end

-- The chair he sits on -------------------------------------------------------------------------------------------------
-- piece.prop (see L.source) moves the object of a piece without touching what is saved. A record of self.chairs lives from
-- the moment a chair is taken until it stands at its place again, solid: longer than the pose, whatever ended it.

-- Ends whatever is in progress, now. Safe to call at any time, never raises. why: a word for the log.
function L:release(why)
    local job = self.job
    self.job, self.best = nil, nil
    self:_state("idle")
    pcall(self._hint, self, nil)
    if self.hinted then self.hinted = nil end
    if not job then
        if self.owing then self:_settle(true) end
        return
    end
    local ok, must = pcall(self._must_place, self, job, why)
    local spot
    if not ok or must then
        local found, s = pcall(self._spot, self, job)
        spot = found and s or job.from
    end
    self.owing = { stop = not job.up or nil, collide = job.ghost, spot = spot, hold = job.held, tries = 0, at = 0 }
    self.quiet_until = self.clock + 0.5
    if job.chair then job.chair.want = "wait" end
    pcall(self.log, string.format("VCL|LIVING|END|%s|%s|%s|placed=%s", job.piece.id, job.piece.model, tostring(why), tostring(spot ~= nil)))
    self:_settle(true)
end

-- Gives back what is owed, each thing on its own: a call that fails keeps none of the others. True when all is done.
function L:_settle(now)
    local w, port = self.owing, self.port
    if not w then return true end
    if not now and self.clock < w.at then return false end
    w.at, w.tries = self.clock + L.OWED, w.tries + 1
    local function try(fn, ...)
        local ok, res = pcall(fn, ...)
        return ok and res ~= false
    end
    if w.stop and try(port.stop, true) then w.stop = nil end
    if w.collide and try(port.collide, true) then w.collide = nil end
    if w.spot and try(port.move, w.spot[1], w.spot[2], w.spot[3], w.spot[4]) then w.spot = nil end
    if w.hold and try(port.hold, false) then w.hold = nil end
    -- A pose and a place are only worth a few seconds of asking; weight and collision are asked until given.
    if w.tries >= 20 then w.stop, w.spot = nil, nil end
    if w.stop or w.collide or w.spot or w.hold then
        self:_say("owed", "OWED|stop=" .. tostring(w.stop or false) .. "|place=" .. tostring(w.spot ~= nil) .. "|weight=" .. tostring(w.hold or false))
        return false
    end
    if w.tries > 1 then self:_say("owed", "GIVEN_BACK|tries=" .. w.tries) end
    self.owing = nil
    return true
end

-- The script stops: there is no later tick to pay what is owed, so it is asked several times at once.
function L:unload()
    self:release("unload")
    for _ = 1, 3 do
        if self.owing then self:_settle(true) end
        if #self.chairs > 0 then self:_slide(true) end
    end
    return self.owing == nil and #self.chairs == 0
end

-- The light of each room ---------------------------------------------------------------------------------------------
-- A home remembers its DARK rooms only, each by one point of it (tenths of a metre in the frame of the home, the first
-- lamp of the room): "1 12,34 -20,51" ; a third figure when it is dimmed, not off, in tenths: "12,34,4". A home without the text, or saved before this existed, is fully lit. When the
-- partitions change, the point still falls in the room that is there now.
L.LIGHT_KEY = "lights"          -- name of the value in the home's own data (Core:set_data)
L.LIGHT_SAVE = 2                -- seconds after the last press before it is written

-- Where the switches are, in the frame of the home: beside every opening of a partition, on both sides, and one
-- beside the entrance, out of reach of the door's own E. { x, y, room }.
-- later: the rooms are left out, to be asked one by one (see Rooms:_work).
L.SWITCH_ASIDE = 0.3            -- metres beside the opening
L.SWITCH_OFF = 0.3              -- metres in front of the wall
L.ENTRANCE = 2.0

-- o.home(id) -> { frame = { x, y, z, heading }, w, d, version (changes with the partitions) }, or nil when it does not
--    stand; asked often, so it must be cheap. o.walls(id) -> its partitions, o.lamps(w, d, walls) -> its lamps: asked
--    only when the version changed
-- o.load(id) -> text or nil, o.save(id, text or nil) -> true when kept, o.log
-- o.changed(id): the lamps of this home must be set again (they ask :dark(id, x, y) for each)
local Rooms = {}
Rooms.__index = Rooms
function L.rooms(o)
    return setmetatable({ o = o, log = o.log or function() end, homes = {}, clock = 0, left = L.LIGHT_WORK }, Rooms)
end
-- VISE stops a script that does too much in one tick (120,000 steps, and VCL has one tick for everything): which room a
-- point is in looks at every lamp through every partition, so a large home is worked out over several ticks. Until then
-- its lamps are as the last known, and it has no switches yet.
L.LIGHT_WORK = 1500             -- lamps looked at through a partition, in one tick
function Rooms:_work(s, h)
    local each = math.max(1, #s.lamps * #s.walls)
    while s.todo and self.left > 0 do
        local job = s.todo
        self.left = self.left - each
        local p = s.dark[job.dark]
        if p then
            job.rooms[L.room_of(s.lamps, s.walls, p[1], p[2])] = p[3] or 0
            job.dark = job.dark + 1
        elseif job.rooms then
            s.rooms, job.rooms, s.n = job.rooms, nil, s.n + 1
        else
            local q = job.places[job.at]
            if q then
                q.room = L.room_of(s.lamps, s.walls, q.x, q.y)
                job.at = job.at + 1
            else
                s.places, s.todo = job.places, nil
            end
        end
    end
end
-- The room of a lamp as vcl_room_lamps numbers them; 0 = a home of one room.
local function lamp_room(s, p)
    if #s.walls == 0 or not s.lamps[1] or s.lamps[1].room == nil then return 0 end
    return p.room
end
function Rooms:_home(id)
    local h = self.o.home(id)
    if not h then return nil end
    local s = self.homes[id]
    if not s then
        s = { dark = L.unpack_dark(self.o.load(id)), n = 0, rooms = {}, places = {} }
        self.homes[id] = s
    end
    if s.version ~= h.version then
        s.version, s.n = h.version, s.n + 1
        s.walls = self.o.walls(id) or {}
        s.lamps = self.o.lamps(h.w, h.d, s.walls) or {}
        s.known = {}
        for _, p in ipairs(s.lamps) do s.known[lamp_room(s, p)] = true end
        s.places = {}
        s.todo = { dark = 1, rooms = {}, at = 1, places = L.switch_places(h.w, h.d, s.walls, s.lamps, true) }
    end
    if s.todo then self:_work(s, h) end
    return s, h
end
-- How much light there is at this point of the home (its own measures): 1, L.DIM, or 0 when it is off.
L.DIM = 0.4
function Rooms:tick(dt)
    self.clock, self.left = self.clock + (dt or 0), L.LIGHT_WORK
    for id, s in pairs(self.homes) do
        if s.save_at and self.clock >= s.save_at then self:_write(id, s) end
    end
end
-- Writes what waits (the script stops).
function Rooms:flush()
    for id, s in pairs(self.homes) do if s.save_at then self:_write(id, s) end end
end
-- The home was sold, or the save changed: read again next time.
function Rooms:forget(id)
    if id then self.homes[id] = nil else self.homes = {} end
end

-- VCL's own modules, as L.new and L.rooms ask them -----------------------------------------------------------------------
-- app: what vcl_interiors_app returns; it is only read, but for the light of a lamp.
function L.source(app)
    local S = {}
    local function live(id, it)
        local p = app.runtime.active[id]
        local e = p and p.ents[it.uid]
        -- Not standing in the world (still loading, or in the hand of the editor): nothing to sit on.
        if not e or e.state ~= "live" or e.preview then return nil end
        return { id = id, uid = it.uid, model = it.model, x = it.x, y = it.y, z = it.z, h = it.h, flags = it.flags, prop = S.prop }
    end
    -- The object of a piece, moved without a word to what is saved. nil: there is no such object any more.
    local function object(id, uid)
        local p = app.runtime.active[id]
        local e = p and p.ents[uid]
        if not e or e.state ~= "live" or e.preview or not e.handle then return nil end
        return e, app.runtime.world
    end
    S.prop = {
        at = function(id, uid) return object(id, uid) and app.interiors:get(id, uid) or nil end,
        solid = function(id, uid, on)
            local e, W = object(id, uid)
            if e then W.solid(e.handle, on and not e.ghost) end
        end,
        place = function(id, uid, x, y, z, h)
            local e, W = object(id, uid)
            if e then W.place(e.handle, x, y, z, h) end
        end,
        -- What stands near and could be a table: everything but seats and beds.
        boxes = function(id, uid)
            local out, me = {}, app.interiors:get(id, uid)
            for _, it in ipairs(me and app.interiors:list(id) or {}) do
                local class = L.classify(it.model)
                if it.uid ~= uid and (class == nil or class == "lamp") and flat(it.x, it.y, me.x, me.y) < 4 and object(id, it.uid) then
                    local def = app.catalog:def(it.model)
                    if def and def.bb_min and def.bb_max then
                        out[#out + 1] = G.footprint(def.bb_min, def.bb_max, it.x, it.y, it.z, it.h)
                    end
                end
            end
            return out
        end,
    }
    L.prop = S.prop             -- for whoever sits on the same furniture (vcl_people)
    function S.pieces()
        local id = app.where()
        if not id then return nil end
        if S.id == id and S.version == app.interiors:version(id) and S.list and S.left > 0 then
            S.left = S.left - 1
            return S.list
        end
        local list = {}
        local function seat(it) return L.classify(it.model) ~= nil end
        for _, it in ipairs(app.interiors:list(id, seat)) do
            if seat(it) then list[#list + 1] = live(id, it) end
        end
        S.id, S.version, S.list, S.left = id, app.interiors:version(id), list, 5
        return list
    end
    function S.piece(id, uid)
        local it = app.interiors:get(id, uid)
        return it and live(id, it) or nil
    end
    function S.def(model) return app.catalog:def(model) end
    function S.lamp(piece, flags) return app.interiors:move(piece.id, piece.uid, nil, nil, nil, nil, flags) end
    return S
end

-- The game -----------------------------------------------------------------------------------------------------------------
-- The only calls of this module. Signatures: the 1.0.2.1 table; CLEAR_PED_TASKS*, SCENARIO_IN_PLACE_HASH and the move,
-- freeze and collision calls are used by scripts that work in game. SCENARIO_AT_POSITION is documented, not seen used.
-- Never TASK_START_SCENARIO_IN_PLACE without _HASH: it is a trap that crashes the game.
-- ray(ax, ay, az, bx, by, bz) -> x, y, z of the first thing hit, or nil (Ports.travel().ray).
-- Every function returns false when there is no character to act on.
L.MOVE_KEYS = { 87, 65, 83, 68, 90, 81, 37, 38, 39, 40, 32 }        -- W A S D, Z Q (AZERTY), arrows, space
L.EXIT_KEYS = { 69, 8 }                                              -- E, Backspace
L.STICK = 0.35
function L.game(ray)
    local N = vise.native
    local P = { ray = ray }
    local function call(name, sig, ...) return N.call(name, sig, ...) end
    local function ped()
        if not N.available() then return nil end
        local p = call("PLAYER::PLAYER_PED_ID", "->h")
        if not N.handle_valid(p) then return nil end
        return p
    end
    -- The very character who sits: when the player takes the other one meanwhile, what was done to the first is undone on
    -- them. One who is no longer in the game needs nothing: ok is then nil.
    local mine = nil
    local function sitter()
        if not mine then return ped(), true end
        if not N.available() then return nil end
        return mine, N.handle_valid(mine) and call("ENTITY::DOES_ENTITY_EXIST", "h->b", mine) == true
    end
    -- x, y, z, heading, who (changes with the character)
    function P.where()
        local p = ped()
        if not p then return nil end
        local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", p, true)
        return x, y, z, call("ENTITY::GET_ENTITY_HEADING", "h->f32", p), tostring(p)
    end
    function P.move(x, y, z, h)
        local p = ped()
        if not p then return false end
        call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", p, x, y, z, false, false, false, 0)
        call("ENTITY::SET_ENTITY_HEADING", "h,f32->", p, h)
    end
    function P.hold(on)
        if on == true then mine = ped() end
        local p, there = sitter()
        if not p then return false end
        if not there then return end
        call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", p, on == true)
    end
    function P.collide(on)
        if on ~= true then mine = ped() end
        local p, there = sitter()
        if not p then return false end
        if not there then return end
        call("ENTITY::SET_ENTITY_COLLISION", "h,b,b->", p, on == true, on == true)
    end
    -- Is he on his feet and free to sit?
    function P.well()
        local p = ped()
        return p ~= nil and not call("PED::IS_PED_DEAD_OR_DYING", "h,b->b", p, true)
            and not call("PED::IS_PED_RAGDOLL", "h->b", p)
            and not call("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", p, false, false, false)
    end
    function P.start(way, x, y, z, h)
        local p = ped()
        if not p then return false end
        mine = p
        local scenario = vise.joaat(way.scenario)
        if way.how == "at" then
            -- until told otherwise (-1), sitting straight away, put at the place
            call("TASK::TASK_START_SCENARIO_AT_POSITION", "h,u32,v3,f32,i32,b,b,i32,f32,b->", p, scenario, x, y, z, h, -1, true, true, 0, -1, false)
        else
            call("TASK::TASK_START_SCENARIO_IN_PLACE_HASH", "h,u32,i32,b,u32,f32,b->", p, scenario, -1, true, 0, h, false)
        end
        return true
    end
    function P.playing(way)
        local p = ped()
        if not p then return false end
        return call("PED::IS_PED_USING_SCENARIO_HASH", "h,u32->b", p, vise.joaat(way.scenario)) == true
            or call("PED::IS_PED_USING_ANY_SCENARIO", "h,b->b", p, false) == true
    end
    -- hard: at once; otherwise the character gets up by himself.
    function P.stop(hard)
        local p, there = sitter()
        if not p then return false end
        if not there then return end
        if hard then
            call("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", p, false, false)
        else
            call("TASK::CLEAR_PED_TASKS", "h,b->", p, false)
        end
    end
    local function any(list, name)
        local input = vise.input or {}
        for _, vk in ipairs(list) do
            if input[name] and input[name](vk) == true then return true end
        end
        return false
    end
    local function pad(name, button)
        return require("vcl_pad").read(vise.input, name, button)
    end
    local E = { 69 }
    function P.pressed() return any(E, "just_pressed") or pad("pad_just_pressed", "Y") end
    function P.exit()
        return any(L.EXIT_KEYS, "just_pressed") or pad("pad_just_pressed", "Y") or pad("pad_just_pressed", "B")
    end
    function P.moving()
        if any(L.MOVE_KEYS, "is_down") or pad("pad_is_down", "A") then return true end
        local input = vise.input or {}
        if not input.pad_axis then return false end
        local x, y = input.pad_axis("LX"), input.pad_axis("LY")
        return abs(tonumber(x) or 0) > L.STICK or abs(tonumber(y) or 0) > L.STICK
    end
    return P
end

-- Seldom asked for: in vcl_living_more, loaded when they are asked for.
-- (what the functions below share with this module)
L._own = { flat = flat, seat_of = seat_of, world = world, lamp_room = lamp_room }
require("vcl_memory").parts(L, "vcl_living_more", { "default", "keeper", "_say", "_use", "start", "edge", "_draw", "_clear", "_slide_one", "_slide",
    "_next", "_refuse", "_free", "_spot", "_must_place", "pack_dark" })
require("vcl_memory").parts(Rooms, "vcl_living_more", { "dark", "toggle", "press", "_set", "_write" })

-- For where he is: in vcl_living_near, loaded when they are asked for.
-- (what the functions below share with this module)
L._near = { flat = flat }
require("vcl_memory").parts(L, "vcl_living_near", { "classify", "points", "ways", "_points", "_sees", "spot", "unpack_dark", "room_of",
    "switch_places" })
require("vcl_memory").parts(Rooms, "vcl_living_near", { "level", "version", "switches" })

return L
