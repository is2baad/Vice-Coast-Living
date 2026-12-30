# SPDX-FileCopyrightText: 2026 is2baad
# SPDX-License-Identifier: GPL-3.0-or-later
"""Builds core/vcl_furniture_data.luau and its parts: the furniture catalogue of VCL Interiors.

Input: data/gta6/objects.json of rage.tools, the public list of the game's objects (names, groups and boxes), as its authors
published it under the MIT License: https://github.com/ragetools/rage.tools, commit
e23967b9ce4e6751c339b07ed4e0ca1fa1d1392f. The file is not in this repository. Every entry of the catalogue is in that list;
the choice, the categories and the labels are this project's.

Usage:  python tools/build_furniture_catalog.py <objects.json> [--out core/vcl_furniture_data.luau] [--report file]

Then run tools/build_studio_data.py: it writes the same catalogue for VCL Studio.

Levels written in the catalogue:
  g  seen standing in the game by this project (list CONFIRMED below)
  -  known from the list only: not looked at in the game
"""
import collections
import json
import re
import sys

# Models this project saw standing in the game early on.
CONFIRMED = {
    "prefab_am_wall_partition_02a", "prefab_am_fakeint_house_8_5m", "mint_doorframe_1m1_02a", "prop_am_code_block_5x5",
}

SKIP = re.compile(
    r"(_slod|_lod\d?$|_anim$|_proxy|blood|destroy|damaged|_dmg|broken|_rub_|rubbish|collision|_frag|_l\d$|corpse|"
    r"_cloth$|blockout|_debris|burnt|_dirty|trash|litter|_sticker|crazy_pass|_rope_|_skel|interrogation|prison|"
    # seen in game on 26 Dec 2026: made, but never given back to the script, so it could not be removed any more
    r"^mint_shower_01a$)")

# Small things of everyday life the other rules leave out (their group, their size or the cap). Each was seen standing in
# the game on 26 Dec 2026, where the compositions of VCL Studio put it.
EVERYDAY = {
    "prop_am_bag_laptop_01a", "prop_am_bk04_apt1_cream_parable_01a", "prop_am_candle_06a", "prop_am_candle_07b",
    "prop_am_cleaner_sponge_01a", "prop_am_cottonbuds_01a", "prop_am_cs_keys_fob_01a", "prop_am_cs_perfume_bottle_01a",
    "prop_am_eat_apple_01a", "prop_am_glass_02a", "prop_am_keys_car_01a", "prop_am_magazine_fashion_01a",
    "prop_am_magazine_fashion_01b", "prop_am_magazine_wellness_01a", "prop_am_mail_overdue_bills_01a",
    "prop_am_ped_basket_flowers_01a", "prop_am_ped_sunglasses_02a", "prop_am_phone_stand_01a", "prop_am_wine_chateau_bottle_01a",
}

# (category id, category name, sub id, sub name, group test, name test). First match wins.
def has(*words):
    rx = re.compile("|".join(words))
    return lambda n: rx.search(n) is not None


ANY = lambda n: True
# Renovation kit: the models a building site in a home needs (walls in two states, boards, paint and nail tools).
# Listed by name because they sit in groups the other rules leave out, and the damaged walls would be skipped by name.
RENOVATION = re.compile(
    r"^prop_am_wall_plaster_dmg_|^prop_am_drywall_|^prop_am_wood_planks?_|^prop_am_ld_mission_plank_|^prop_am_front_porch_01a$|"
    r"^prop_am_mission_tool_table_|^prop_am_tool_(paintroller|paintbrush|sandingblock|hammer_0|nail_|nailgun)|^prop_am_paint_(tray|tin)_")
RULES = [
    ("deco", "Decoration", "everyday", "Everyday objects", None, lambda n: n in EVERYDAY),
    ("construction", "Construction", "renovation", "Renovation", None, lambda n: RENOVATION.search(n) is not None),
    # Bathroom first: its own group
    ("bathroom", "Bathroom", "bathtubs", "Bathtubs", "furniture/am_furniture_bathroom", has(r"bath_\d", r"bathtub", r"_bath$", r"hottub")),
    ("bathroom", "Bathroom", "showers", "Showers", "furniture/am_furniture_bathroom", has(r"shower")),
    ("bathroom", "Bathroom", "sinks", "Sinks", "furniture/am_furniture_bathroom", has(r"sink", r"basin")),
    ("bathroom", "Bathroom", "toilets", "Toilets", "furniture/am_furniture_bathroom", has(r"toilet", r"urinal", r"bidet")),
    ("bathroom", "Bathroom", "mirrors", "Mirrors", "furniture/am_furniture_bathroom", has(r"mirror")),
    ("bathroom", "Bathroom", "bath_storage", "Storage", "furniture/am_furniture_bathroom", has(r"cabinet", r"shelf", r"cupboard", r"unit")),
    ("bathroom", "Bathroom", "accessories", "Accessories", "furniture/am_furniture_bathroom", ANY),
    # Bedroom
    ("bedroom", "Bedroom", "beds", "Beds", None, has(r"(^|_)bed_", r"_bed$", r"bunkbed", r"mattress")),
    ("bedroom", "Bedroom", "chevets", "Bedside tables", None, has(r"bedside", r"nightstand", r"night_table")),
    ("bedroom", "Bedroom", "wardrobes", "Wardrobes", None, has(r"wardrobe", r"closet")),
    ("bedroom", "Bedroom", "drawers", "Drawers", None, has(r"drawers", r"dresser", r"chest_of")),
    ("bedroom", "Bedroom", "mirrors", "Mirrors", "interiors/am_mirrors", ANY),
    ("bedroom", "Bedroom", "mirrors", "Mirrors", "furniture/am_ornaments", has(r"mirror")),
    ("bedroom", "Bedroom", "linen", "Cushions and linen", "furniture/am_furniture_bedroom", ANY),
    # Office
    ("office", "Office", "bureaux", "Desks", "furniture/am_tables", has(r"desk")),
    ("office", "Office", "chairs", "Office chairs", "furniture/am_chairs", has(r"office", r"swivel", r"exec")),
    ("office", "Office", "computers", "Computers and screens", "electronics/am_electronics", has(r"laptop", r"monitor", r"computer", r"_pc_", r"keyboard", r"printer", r"mouse")),
    ("office", "Office", "office_furniture", "Office furniture and supplies", "commercial/am_office", ANY),
    # Living room
    ("living", "Living room", "sofas", "Sofas", "furniture/am_sofas", has(r"sofa", r"couch", r"bench_seat")),
    ("living", "Living room", "cushions", "Cushions", "furniture/am_sofas", ANY),
    ("living", "Living room", "armchairs", "Armchairs", "furniture/am_chairs", has(r"chair_arm", r"armchair", r"lounge", r"recliner", r"chair_ball", r"ball_chair", r"chair_wing", r"chair_club", r"beanbag")),
    ("living", "Living room", "poufs", "Footstools", None, has(r"footstool", r"pouf", r"ottoman")),
    ("living", "Living room", "coffee_tables", "Coffee and side tables", "furniture/am_tables", has(r"coffee", r"table_low", r"side_table", r"table_side")),
    ("living", "Living room", "tv_units", "TV units", None, has(r"tv_stand", r"tvstand", r"tv_unit", r"tv_cabinet", r"media_unit")),
    ("living", "Living room", "televisions", "Televisions", "electronics/am_electronics", has(r"(^|_)tv_", r"_tv$", r"television")),
    ("living", "Living room", "shelves", "Shelves and cabinets", "furniture/am_furniture_lounge", has(r"shelf", r"shelv", r"bookcase", r"cabinet", r"sideboard", r"unit")),
    ("deco", "Decoration", "rugs", "Rugs", None, has(r"(^|_)rug(_|$)", r"rugfluffy", r"carpet", r"bathmat", r"doormat")),
    ("living", "Living room", "living_other", "Other living room furniture", "furniture/am_furniture_lounge", ANY),
    ("living", "Living room", "hallway", "Hallway", "furniture/am_furniture_hall", ANY),
    # Kitchen and dining
    ("kitchen", "Kitchen", "fridges", "Fridges", "furniture/am_furniture_kitchen", has(r"fridge", r"freezer")),
    ("kitchen", "Kitchen", "appliances", "Appliances", None, has(r"oven", r"microwave", r"dishwasher", r"washer", r"dryer", r"cooker", r"hob_", r"toaster", r"kettle", r"coffee_machine", r"blender")),
    ("kitchen", "Kitchen", "units", "Units and worktops", "furniture/am_furniture_kitchen", ANY),
    ("kitchen", "Kitchen", "stools", "Stools", "furniture/am_chairs", has(r"stool")),
    ("kitchen", "Kitchen", "chairs", "Chairs", "furniture/am_chairs", has(r"chair")),
    ("kitchen", "Kitchen", "tables", "Tables", "furniture/am_tables", has(r"table")),
    ("kitchen", "Kitchen", "service", "Dining", "furniture/am_furniture_dining", ANY),
    ("kitchen", "Kitchen", "utensils", "Utensils and tableware", "furniture/am_kitchen_utensils", ANY),
    ("kitchen", "Kitchen", "food", "Food", "level_design/am_ld_edibles", ANY),
    ("living", "Living room", "seats", "Other seats", "furniture/am_chairs", ANY),
    ("living", "Living room", "other_tables", "Other tables", "furniture/am_tables", ANY),
    # Decoration
    ("deco", "Decoration", "vases", "Vases", "furniture/am_ornaments", has(r"vase", r"urn")),
    ("deco", "Decoration", "clocks", "Clocks", None, has(r"clock")),
    ("deco", "Decoration", "books", "Books", "furniture/am_ornaments", has(r"book", r"magazine")),
    ("deco", "Decoration", "plants", "Plants", None, has(r"potplant", r"pot_plant", r"plant_pot", r"plantpot", r"houseplant", r"(^|_)palm_pot", r"planter", r"bonsai", r"flower")),
    ("deco", "Decoration", "candles", "Candles", "furniture/am_ornaments", has(r"candle")),
    ("deco", "Decoration", "ornaments", "Ornaments", "furniture/am_ornaments", ANY),
    ("deco", "Decoration", "frames", "Frames and photos", "furniture/am_artwork", has(r"photo", r"frame", r"picture")),
    ("deco", "Decoration", "paintings", "Paintings and posters", "furniture/am_artwork", ANY),
    ("deco", "Decoration", "paintings", "Paintings and posters", "furniture/am_artwork_bespoke", ANY),
    ("deco", "Decoration", "sculptures", "Sculptures", "statues/am_statues", ANY),
    ("deco", "Decoration", "curtains", "Curtains", None, has(r"curtain", r"blind_")),
    ("deco", "Decoration", "dressing", "Interior dressing", "interiors/modular_dressing", ANY),
    ("deco", "Decoration", "clutter", "Household clutter", "interiors/am_clutter", ANY),
    # Lighting
    ("lighting", "Lighting", "table_lamps", "Table lamps", "lighting/am_lights_int_furniture", ANY),
    ("lighting", "Lighting", "floor_lamps", "Floor lamps", "lighting/am_lights_int_floor", ANY),
    ("lighting", "Lighting", "ceiling_lights", "Ceiling lights", "lighting/am_lights_int_ceiling", ANY),
    ("lighting", "Lighting", "wall_lights", "Wall lights", "lighting/am_lights_int_wall", ANY),
    ("lighting", "Lighting", "outdoor", "Outdoor lighting", "lighting/am_lights_ext_wall", ANY),
    ("lighting", "Lighting", "outdoor", "Outdoor lighting", "lighting/am_lights_ext_floor", ANY),
    ("lighting", "Lighting", "outdoor", "Outdoor lighting", "lighting/am_lights_ext_path", ANY),
    ("lighting", "Lighting", "outdoor", "Outdoor lighting", "lighting/am_lights_ext_ceiling", ANY),
    # Outdoor
    ("outdoor", "Outdoor", "loungers", "Sun loungers", None, has(r"lounger", r"sunbed", r"deckchair", r"deck_chair")),
    ("outdoor", "Outdoor", "parasols", "Parasols", "recreational/am_parasols", ANY),
    ("outdoor", "Outdoor", "barbecues", "Barbecues", None, has(r"bbq", r"barbecue", r"grill_")),
    ("outdoor", "Outdoor", "pool", "Pool and spa", None, has(r"hottub", r"pool_", r"inflatable", r"poolfloat", r"pool_float", r"lilo")),
    ("outdoor", "Outdoor", "garden", "Garden", "garden/am_garden", ANY),
    ("outdoor", "Outdoor", "beach", "Beach and terrace", "recreational/am_beach", ANY),
    ("outdoor", "Outdoor", "camping", "Camping", "recreational/am_camping", ANY),
    ("outdoor", "Outdoor", "bins", "Bins", "roadside/am_bins", ANY),
    ("outdoor", "Outdoor", "rooftop", "Rooftop equipment", "building/am_rooftop", ANY),
    # Leisure
    ("leisure", "Leisure", "sport", "Gym", "recreational/am_gym", ANY),
    ("leisure", "Leisure", "music", "Music", "recreational/am_instruments", ANY),
    ("leisure", "Leisure", "games", "Pool tables and games", "recreational/am_sport", has(r"pool", r"snooker", r"dart", r"foosball", r"tabletennis", r"table_tennis", r"pingpong", r"arcade", r"chess", r"poker")),
    ("leisure", "Leisure", "games", "Pool tables and games", "electronics/am_electronics", has(r"arcade", r"console", r"jukebox", r"pinball")),
    ("leisure", "Leisure", "sound", "Speakers and hi-fi", "electronics/am_electronics", has(r"speaker", r"hifi", r"stereo", r"radio", r"boombox", r"turntable", r"amp_")),
    ("leisure", "Leisure", "yoga", "Other sports", "recreational/am_sport", ANY),
    ("leisure", "Leisure", "electronics", "Other electronics", "electronics/am_electronics", ANY),
    # Storage
    ("storage", "Storage", "shelves", "Shelving", "storage/am_shelves", ANY),
    ("storage", "Storage", "crates", "Crates", "storage/am_crates", ANY),
    ("storage", "Storage", "containers", "Containers", "storage/am_containers", ANY),
    ("storage", "Storage", "produce", "Produce", "storage/am_produce", ANY),
    # Bar and shop
    ("bar", "Bar and shop", "bar", "Bar", "commercial/am_bar", ANY),
    ("bar", "Bar and shop", "restaurant", "Restaurant kitchen", "commercial/am_fastfood", ANY),
    ("bar", "Bar and shop", "drinks", "Bottles and drinks", "commercial/am_shop_liqour", ANY),
    ("bar", "Bar and shop", "shop_fittings", "Shop fittings", "commercial/am_shop_fixings", ANY),
    ("bar", "Bar and shop", "jewellery", "Jewellery displays", "commercial/am_shop_jewellery", ANY),
    ("bar", "Bar and shop", "groceries", "Groceries", "commercial/am_shop_grocery", ANY),
    # Garage
    ("garage", "Garage", "tools", "Tools", "tools/am_tools", ANY),
    ("garage", "Garage", "workshop", "Workshop", "commercial/am_garage", ANY),
    ("garage", "Garage", "motorsport", "Motorsport", "motorsport/am_motorsport", ANY),
    # Construction
    ("construction", "Construction", "panels", "Partitions and panels", None, has(r"^prefab_am_wall_partition", r"^mint_partition", r"wall_plaster_clean", r"wall_pillar")),
    ("construction", "Construction", "glass_panels", "Glass partitions", "interiors/am_glass_interiors", ANY),
    ("construction", "Construction", "frames", "Door frames", "interiors/modular_doorframes", ANY),
    ("construction", "Construction", "structures", "Structures", "interiors/modular_structures", ANY),
    ("construction", "Construction", "windows", "Windows", "interiors/modular_windows", ANY),
    ("construction", "Construction", "inner_doors", "Interior doors (fixed)", "interiors/modular_doors", ANY),
    ("construction", "Construction", "doors", "Doors (fixed)", "doors/am_door_standard", ANY),
    ("construction", "Construction", "walls", "Walls", "building/am_walls", ANY),
    ("construction", "Construction", "fixtures", "Fixtures", "building/am_fixtures", ANY),
    ("construction", "Construction", "pieces", "Ready-made rooms", None, has(r"^prefab_am_fakeint_house")),
    ("construction", "Construction", "blocks", "Floor blocks", None, has(r"^prop_am_code_block")),
]

ORDER = ["living", "bedroom", "kitchen", "bathroom", "office", "deco", "lighting", "outdoor", "leisure", "storage", "bar", "garage",
         "construction"]
PER_SUB = 150         # model families per sub-category (variants, and variants with a size of their own, not counted)
PART_BYTES = 80 * 1024    # one VISE module holds 256 KiB at most; small parts keep the heap low while they load
PART = 1000000            # a place in the texts: PART x the number of the part + the position
MAX_SIDE = 9.0        # metres: larger models are scenery, not furniture
MIN_SIDE = 0.02
SAME_BOX = 0.03       # metres: variants whose boxes differ by more than this do not share a row

# Glued or shortened words of the model names, spelled out.
WORDS = {
    "orn": "ornament", "l": "left", "r": "right", "med": "medium", "sml": "small", "sm": "small", "lrg": "large",
    "lg": "large", "dsp": "display", "dmg": "damaged", "cor": "corner", "ind": "industrial", "comind":
    "commercial", "bot": "bottle", "mag": "magazine", "mtl": "metal", "led": "LED", "lcd": "LCD", "crt": "CRT",
    "dj": "DJ", "cd": "CD", "vhs": "VHS", "vcr": "VCR", "dvr": "DVR", "cbd": "CBD", "vip": "VIP", "inv":
    "inverted",
    "tv": "TV", "bbq": "BBQ", "hottub": "hot tub", "rugfluffy": "fluffy rug", "pillowfluffy": "fluffy pillow",
    "yogamat": "yoga mat", "coatrack": "coat rack", "doorframe": "door frame", "potplant": "pot plant", "plantpot": "plant pot",
    "bunkbed": "bunk bed", "tvstand": "TV stand", "tabletennis": "table tennis", "poolfloat": "pool float", "bathmat": "bath mat",
    "doormat": "door mat", "houseplant": "house plant", "deckchair": "deck chair", "sunbed": "sun bed", "hifi": "hi-fi",
    "pc": "PC", "cctv": "CCTV", "dvd": "DVD", "atm": "ATM", "ac": "AC",
}
# How the rows are written. The whole mod shares one heap of 16 MiB: 6000 rows as texts of their own in tables, and an index
# of them, took 1.3 MiB of it. Each part is ONE text now, a line per row, its sub-categories one after the other:
#     <pattern, with the pieces of TOKENS as capital letters>|<variant letters>|<the box: six numbers of two digits><g>
# and a sub-category says how many rows it has and where they start. The label is not written: it is made of the pattern
# (english() below, and the same rule in the module).
# A digit is a character of DIGITS (89 of them: none that means something in a long text or in a row), numbers are in
# centimetres, OFFSET added so that none is negative. tools/catalog_rows.py reads the files back for the other tools.
DIGITS = "".join(chr(c) for c in range(35, 127) if chr(c) not in "\\]|")
OFFSET = 3000
# The pieces of names that save the most, in the order they are replaced (counted once on the whole list: any list works;
# each one is also a step of every search, and VISE counts them).
TOKENS = ["prop_am_", "_01*", "mint_", "_0", "light_", "er_"]


def shorten(pattern):
    for k, piece in enumerate(TOKENS):
        pattern = pattern.replace(piece, chr(65 + k))
    return pattern


def box_text(values):
    out = ""
    for v in values:
        n = v + OFFSET
        assert 0 <= n < len(DIGITS) ** 2, "a box passes what two digits hold"
        out += DIGITS[n // len(DIGITS)] + DIGITS[n % len(DIGITS)]
    return out


# The end of the index module: what reads the rows. Tested by tests/luau/tests/vcl_memory.test.luau.
# (VISE stops a callback after 120 000 steps, and every place where a pattern is tried is a step: the rows are cut with
# plain searches, and a label is made when somebody reads it.)
READER = r"""
local gsub, find, byte, cut = string.gsub, string.find, string.byte, string.sub
local V = {}                -- [character code] = digit
for c = 35, 126 do
    if c ~= 92 and c ~= 93 and c ~= 124 then V[c] = c - (c > 124 and 38 or c > 93 and 37 or 35) end
end

-- The label of a row: the words of its model name in their own order, prefixes dropped.
local function label(pattern, sub_name)
    local words = {}
    for _, word in ipairs(string.split(pattern, "_")) do
        if byte(word, -1) == 42 then word = cut(word, 1, -2) end        -- the star of the variants
        local said = WORDS[word]
        if word == "" or not said and (#word == 4 or #word == 5) and find(word, "^%l%l%d%d%l?$") then said = "" end
        if said ~= "" then words[#words + 1] = said or word end
    end
    if not words[1] or find(words[1], "^[%dx]+%l?$") then table.insert(words, 1, string.lower(sub_name)) end
    local text = table.concat(words, " ")
    return string.upper(cut(text, 1, 1)) .. cut(text, 2)
end

-- What a row says: { pattern, models, bb_min, bb_max (metres), confirmed (seen in game by this project), cat, sub, name }.
-- text: the text it is in; at: the end of the line before it. Second value: where it ends.
-- (name and models are made when they are asked: most rows are read for their box alone. vary: the letters of its variants)
local entry = { __index = function(e, key)
    if key == "name" then
        e.name = label(e.pattern, e.sub.name)
        return e.name
    end
    if key ~= "models" then return nil end
    local pattern, vary, models = e.pattern, e.vary, {}
    local star = find(pattern, "*", 1, true)
    if star then
        local before, after = cut(pattern, 1, star - 1), cut(pattern, star + 1)
        for k = 1, #vary do models[k] = before .. cut(vary, k, k) .. after end
        if not models[1] then models[1] = before .. after end
    else
        models[1] = pattern
    end
    e.models = models
    return models
end }
local function read(text, at, cat, sub)
    local one = find(text, "|", at, true)
    local two = find(text, "|", one + 1, true)
    local pattern = gsub(cut(text, at + 1, one - 1), "%u", LONG)
    local a, b, c, d, e, f, g, h, i, j, k, l, seen = byte(text, two + 1, two + 13)
    return setmetatable({ pattern = pattern, vary = cut(text, one + 1, two - 1), confirmed = seen == 103, cat = cat, sub = sub,
        bb_min = { (V[a] * 89 + V[b] - 3000) / 100, (V[c] * 89 + V[d] - 3000) / 100, (V[e] * 89 + V[f] - 3000) / 100 },
        bb_max = { (V[g] * 89 + V[h] - 3000) / 100, (V[i] * 89 + V[j] - 3000) / 100, (V[k] * 89 + V[l] - 3000) / 100 },
    }, entry), two + (seen == 103 and 14 or 13)
end

-- The rows of a sub-category, made anew each time (nothing is kept).
function data.entries(cat, sub)
    local out, text, at = {}, TEXTS[math.floor(sub.at / PART)], sub.at % PART
    for n = 1, sub.count do out[n], at = read(text, at, cat, sub) end
    return out
end

-- The category and the sub-category of a place in the texts.
local function place(p, at)
    at = p * PART + at
    local cat, sub = nil, nil
    for _, c in ipairs(data.categories) do
        if c.subs[1].at > at then break end
        cat = c
    end
    for _, s in ipairs(cat.subs) do
        if s.at > at then break end
        sub = s
    end
    return cat, sub
end

-- The row of a pattern, or nil when there is none. One plain search in each text: no index is kept.
function data.find(pattern)
    if type(pattern) ~= "string" then return nil end
    local short = pattern
    for k = 1, #TOKENS do short = gsub(short, PLAIN[k], string.char(64 + k)) end
    short = "\n" .. short .. "|"
    for p = 1, PARTS do
        local text = TEXTS[p]
        local at = find(text, short, 1, true)
        if at then
            local e = read(text, at, place(p, at))
            return e.pattern == pattern and e or nil
        end
    end
    return nil
end

-- The rows whose model name holds the text, at most `most`. The names of a sub-category are spelled out at once
-- (string.split tries no pattern: 6 000 rows one by one would be too many steps for one callback).
function data.search(words, most)
    local out = {}
    for _, c in ipairs(data.categories) do
        for _, s in ipairs(c.subs) do
            local text, at, names = TEXTS[math.floor(s.at / PART)], s.at % PART, {}
            for n = 1, s.count do
                local bar = find(text, "|", at, true)
                names[n] = cut(text, at + 1, bar - 1)
                at = find(text, "\n", bar, true)
            end
            local whole = "\n" .. table.concat(names, "\n") .. "\n"
            for k, piece in ipairs(TOKENS) do whole = table.concat(string.split(whole, string.char(64 + k)), piece) end
            at = find(whole, words, 1, true)
            while at do
                local stop = find(whole, "\n", at, true)
                local start = at
                while byte(whole, start - 1) ~= 10 do start = start - 1 end
                out[#out + 1] = data.find(cut(whole, start, stop - 1))
                if #out >= most then return out end
                at = find(whole, words, stop, true)
            end
        end
    end
    return out
end

-- sub.items: the rows of a sub-category as texts, for who reads the whole list (VCL Studio, the tests):
--   pattern|variant letters|label|bb_min x,y,z|bb_max x,y,z (centimetres)|g when seen in game by this project
local lazy = { __index = function(sub, key)
    if key ~= "items" then return nil end
    local out = {}
    for n, e in ipairs(data.entries(nil, sub)) do
        local star, letters, cm = find(e.pattern, "*", 1, true), {}, {}
        for k, m in ipairs(star and e.models or {}) do letters[k] = cut(m, star, star) end
        for k = 1, 3 do cm[k], cm[k + 3] = math.floor(e.bb_min[k] * 100 + 0.5), math.floor(e.bb_max[k] * 100 + 0.5) end
        out[n] = string.format("%s|%s|%s|%d,%d,%d|%d,%d,%d|%s", e.pattern, table.concat(letters), e.name,
            cm[1], cm[2], cm[3], cm[4], cm[5], cm[6], e.confirmed and "g" or "")
    end
    return out
end }
for _, c in ipairs(data.categories) do
    for _, s in ipairs(c.subs) do setmetatable(s, lazy) end
end
return data
""".lstrip("\n")

DROP = {"prop", "am", "mint", "prefab", "int", "ext", "le", "code", "ib", "excon", "nm", "dn", "bk", "ky", "hse", "apt",
        "s", "u", "a", "b", "c", "x",
        # places and makers the models are named after: they say nothing to a player
        "com", "xx", "of", "fo", "to", "sr", "st", "ut", "dr", "fr", "wa", "ba", "ma", "tl", "ld", "mission", "dd",
        "ffl", "lo", "joh", "pw", "cy", "tb", "ck", "mb", "pd", "ls", "sby", "sfm", "lel", "nb", "he", "clb", "evi",
        "cs", "fin", "ec", "sqr", "m", "w", "con", "jwl", "har", "kg", "gr", "sbs", "hsb", "mar", "sth", "ecl",
        "hsp", "prn", "rob"}


def english(pattern, sub_name):
    """A readable English label from the model name: its own words in their own order, prefixes dropped."""
    words = []
    for tok in [x for x in pattern.replace("*", "").split("_") if x]:
        if tok in DROP or re.fullmatch(r"[a-z]{2}\d{2}[a-z]?", tok):
            continue
        words.append(WORDS.get(tok, tok))
    if not words or re.fullmatch(r"[\dx]+[a-z]?", words[0]):
        words.insert(0, sub_name.lower())
    label = " ".join(words)
    return label[0].upper() + label[1:]


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    out = "core/vcl_furniture_data.luau"
    report = None
    if "--out" in argv:
        out = argv[argv.index("--out") + 1]
    if "--report" in argv:
        report = argv[argv.index("--report") + 1]
    with open(argv[1], encoding="utf-8") as f:
        survey = json.load(f)
    # a row of the list: name, group, archive, kind, detail levels, and the box (absent for a few objects)
    objects = [{"name": r[0], "group": survey["groups"][r[1]],
                "archetype": {"bb_min": r[5][2:5], "bb_max": r[5][5:8]} if len(r) > 5 else None} for r in survey["rows"]]
    seen, groups = set(), collections.OrderedDict()
    stats = collections.Counter()
    for o in sorted(objects, key=lambda x: x["name"]):
        name, group, arch = o["name"], o["group"], o.get("archetype") or {}
        stats["survey"] += 1
        if name in seen or not re.fullmatch(r"[a-z0-9_]+", name) or "bb_min" not in arch:
            continue
        if SKIP.search(name) and name not in CONFIRMED and name not in EVERYDAY and not RENOVATION.search(name):
            stats["skipped_name"] += 1
            continue
        lo, hi = arch["bb_min"], arch["bb_max"]
        size = [hi[i] - lo[i] for i in range(3)]
        # Sizes are written in whole centimetres: a model must keep at least two real dimensions once rounded
        # (a chopstick does not; a rug or a wall mirror, flat on one axis, does).
        rounded = [int(round(hi[i] * 100)) - int(round(lo[i] * 100)) for i in range(3)]
        if max(size) > MAX_SIDE or (max(size) < MIN_SIDE * 5 and name not in EVERYDAY) or min(size) < 0 or sum(1 for v in rounded if v > 0) < 2:
            stats["skipped_size"] += 1
            continue
        for cat, cat_name, sub, sub_name, want_group, test in RULES:
            if (want_group is None or group == want_group) and test(name):
                break
        else:
            continue
        if want_group is None and group.split("/")[0] in ("signs", "batchslod", "vfx", "cvar", "destruction", "vehicles_static",
                                                           "secmotion_hair", "code", "animation", "level_design"):
            if name not in CONFIRMED and name not in EVERYDAY and not RENOVATION.search(name) and not name.startswith(("prefab_am_wall_partition", "prefab_am_fakeint_house", "prop_am_code_block")):
                stats["skipped_group"] += 1
                continue
        seen.add(name)
        # colour or finish variants (…_01a, …_01b) are one menu row
        pattern = re.sub(r"(_\d\d)([a-z])(?=$|_)", r"\1*", name, count=1)
        letter = re.search(r"_\d\d([a-z])(?=$|_)", name)
        key = (cat, sub, pattern)
        g = groups.get(key)
        if g is None:
            g = groups[key] = {"cat": cat, "cat_name": cat_name, "sub": sub, "sub_name": sub_name, "pattern": pattern,
                               "letters": [], "lo": lo, "hi": hi, "confirmed": False, "members": []}
        g["members"].append((letter.group(1) if letter and "*" in pattern else "", name, lo, hi, name in CONFIRMED))

    # One row carries ONE bounding box, so only the variants that really share a size stay together (a 1 m and an
    # 8 m string of lights are not "finishes" of each other). The largest set of same-sized variants keeps the
    # starred row; every other variant gets a row of its own, under its full model name, with its own box.
    def same_box(a, b):
        return all(abs(a[2][i] - b[2][i]) <= SAME_BOX and abs(a[3][i] - b[3][i]) <= SAME_BOX for i in range(3))
    split = collections.OrderedDict()
    taken = set()
    for key, g in groups.items():
        buckets = []
        for m in g["members"]:
            for b in buckets:
                if same_box(b[0], m):
                    b.append(m)
                    break
            else:
                buckets.append([m])
        main = max(buckets, key=len)                       # ties: the first one met (alphabetical order)
        if g["pattern"] in taken:                          # the same family already has its starred row in another
            main = None                                    # sub-category: here every variant goes under its own name
        taken.add(g["pattern"])
        if main is not None:
            g["letters"] = [m[0] for m in main]
            g["lo"], g["hi"] = main[0][2], main[0][3]
            g["confirmed"] = any(m[4] for m in main)
            split[key] = g
        for b in buckets:
            if b is main:
                continue
            for letter_, name_, lo_, hi_, conf_ in b:
                stats["own_size_rows"] += 1
                split[(key[0], key[1], name_)] = {"cat": g["cat"], "cat_name": g["cat_name"], "sub": g["sub"], "sub_name": g["sub_name"],
                                                  "pattern": name_, "letters": [""], "lo": lo_, "hi": hi_, "confirmed": conf_,
                                                  "family": g["pattern"]}
    groups = split

    tree = collections.OrderedDict((c, collections.OrderedDict()) for c in ORDER)
    names = {}
    for g in groups.values():
        names[g["cat"]] = g["cat_name"]
        tree[g["cat"]].setdefault((g["sub"], g["sub_name"]), []).append(g)

    head = [
        "-- SPDX-FileCopyrightText: 2026 is2baad",
        "-- SPDX-FileCopyrightText: 2026 rage.tools contributors",
        "-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception AND MIT",
        "-- Additional permission for the game: see LICENSE-EXCEPTION.txt",
        "-- GENERATED by tools/build_furniture_catalog.py. Do not edit by hand: change the rules and build again.",
        "-- Names, groups and boxes: data/gta6/objects.json of rage.tools, commit e23967b, MIT (see THIRD-PARTY-NOTICES.md).",
        "-- The choice, the categories and the labels are this project's. No file of the game is here.",
        "-- One text, one line per row: short pattern|variant letters|box, g when seen in game by this project. Where the rows of a",
        "-- sub-category start in it: `at`, in vcl_furniture_data.",
        "-- vcl_furniture_data reads them (data.entries, data.find). '*' in a pattern is replaced by a variant letter.",
    ]
    rows = models = confirmed = dropped = 0
    blocks = []                                   # one text block per sub-category, with its category
    for cat in ORDER:
        for (sub, sub_name), items in tree[cat].items():
            items.sort(key=lambda g: (not g["confirmed"], g["pattern"]))
            # the cap counts families, so that giving a variant its own row never pushes another model out
            families = []
            for g in items:
                f = g.get("family", g["pattern"])
                if f not in families:
                    families.append(f)
            dropped += max(0, len(families) - PER_SUB)
            kept = set(families[:PER_SUB])
            items = [g for g in items if g.get("family", g["pattern"]) in kept]
            lines, listed = [], 0
            for g in items:
                cm = lambda v: int(round(v * 100))
                letters = "".join(sorted(set(g["letters"])))
                assert re.fullmatch(r"[a-z0-9_*]+", g["pattern"]) and '"' not in english(g["pattern"], sub_name)
                lines.append("%s|%s|%s%s" % (shorten(g["pattern"]), letters, box_text([cm(v) for v in g["lo"]] + [cm(v) for v in g["hi"]]),
                                             "g" if g["confirmed"] else ""))
                listed += 1
                rows += 1
                models += max(1, len(set(g["letters"])))
                confirmed += 1 if g["confirmed"] else 0
            blocks.append((cat, sub, sub_name, lines))
    # Parts of at most PART_BYTES: a category may continue in the next part (the index module joins them again).
    parts, current, size = [], [], 0
    for block in blocks:
        n = sum(len(line) + 1 for line in block[3])
        if current and size + n > PART_BYTES:
            parts.append(current)
            current, size = [], 0
        current.append(block)
        size += n
    if current:
        parts.append(current)
    base = out[:-len(".luau")] if out.endswith(".luau") else out
    total, last, listing = 0, None, []
    for k, part in enumerate(parts, 1):
        lines, text = head + ['return require("vcl_memory").page("%s_%d", { text = [[' % (base.replace("\\", "/").split("/")[-1], k)], ""
        for cat, sub, sub_name, block in part:
            if cat != last:                       # (a category split over two parts is one here)
                if last is not None:
                    listing.append("    } },")
                listing.append('    { id = "%s", name = "%s", subs = {' % (cat, names[cat]))
                last = cat
            listing.append('        { id = "%s", name = "%s", count = %d, at = %d },' % (sub, sub_name, len(block), PART * k + len(text) + 1))
            text += "".join("\n" + line for line in block)
        assert len(text) < PART and text.isascii()
        # (Luau drops the first line of a long text when it is empty: hence two of them)
        lines += [text + "]] })", ""]
        text = "\n".join(lines)
        total += len(text.encode("utf-8"))
        assert len(text.encode("utf-8")) < 250 * 1024, "a part passes VISE's module size"
        open("%s_%d.luau" % (base, k), "w", encoding="utf-8", newline="\n").write(text)
    words = sorted([(w, "") for w in DROP] + list(WORDS.items()))
    index = head[:7] + [
        "-- The rows are in the parts (VISE loads at most 256 KiB per module). The categories are here, so that a start reads no part.",
        "-- The rows stay the short texts they are in the parts; what is asked is read from them, and nothing more is kept.",
        "local data = { version = 1, categories = {}, rows = %d, models = %d, confirmed = %d }" % (rows, models, confirmed),
        "local PART, PARTS = %d, %d      -- a place: PART x the number of the text + the position in it" % (PART, len(parts)),
        "-- The texts are only there while something is read in them: they go a minute later (vcl_memory).",
        'local function part_of(i) return require("vcl_memory").part("%s_" .. i) end' % base.replace("\\", "/").split("/")[-1],
        "local TEXTS = setmetatable({}, { __index = function(_, i) return part_of(i).text end })",
        "data.categories = {",
        *listing,
        "    } },",
        "}",
        "",
        "-- The pieces of names written as one capital letter in the rows (A for the first), in the order they were replaced.",
        "local TOKENS = { %s }" % ", ".join('"%s"' % x for x in TOKENS),
        "local LONG, PLAIN = {}, {}",
        "for k, piece in ipairs(TOKENS) do LONG[string.char(64 + k)], PLAIN[k] = piece, (string.gsub(piece, \"%*\", \"%%*\")) end",
        "-- Words that are not part of a label, and those written otherwise.",
        "local WORDS = {",
        *("    " + " ".join('%s = "%s",' % x for x in words[k:k + 6]) for k in range(0, len(words), 6)),
        "}",
        "",
    ] + READER.split("\n")
    text = "\n".join(index)
    total += len(text.encode("utf-8"))
    open(out, "w", encoding="utf-8", newline="\n").write(text)
    summary = ("rows=%d models=%d confirmed_in_game=%d not_listed_over_cap=%d bytes=%d parts=" + str(len(parts)) + " survey=%d") % (
        rows, models, confirmed, dropped, total, stats["survey"])
    print(summary)
    for cat in ORDER:
        for (sub, sub_name), items in tree[cat].items():
            print("  %-12s %-28s %4d rows" % (cat, sub_name, min(len(items), PER_SUB)))
    if report:
        open(report, "w", encoding="utf-8", newline="\n").write(summary + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
