-- SPDX-FileCopyrightText: 2026 is2baad
-- Place names: GTADB (https://gtadb.org), changed; see THIRD-PARTY-NOTICES.md
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL sites: buildings found by the offline survey of the map (written by tools/build_sites.py; do not edit).
-- Source: the offline survey of 24 December 2026. Sites: 167.
-- A site is a corridor wall with at least one door and an empty volume behind it, like The Borough.
-- NONE of them has been seen in the game: each one is `verified = false` and has no
-- apartment until the player chooses a layout for it in VCL Studio.
-- places: 240 buildings with a true entrance, one entry each: the doors of its lobby (or its front doors on the
-- street) where a home behind a door can be made. x, y, z: middle of the leaf, on the floor; ux, uy: into the building;
-- road: metres to the nearest lamp, hydrant, meter or road sign standing at that height; gps: the way in from the street.
-- NONE was seen in game. of: the building each site above is in. roofs: 2067 doors that open on a roof or a high deck,
-- "x y z;" from the corner of a cell of 64 m, in tenths of a metre.
-- This module has the ids; vcl_sites_data has the texts, one line per building, and reads them.

local SITES = [[
bldg_m1112_m1478_z2 tower_m765_m1254_z93 tower_m446_m877_z43 heath_tower_z3 bldg_1357_270_z12 bldg_m1009_m1326_z2 tech_point_z33 bldg_2019_1135_z12
bldg_m467_m243_z138 bldg_1447_1982_z4 tower_m762_m1253_z26 heath_tower_z3_2 tequesta_tides_z43_2 bldg_1941_1782_z28 vice_seven_condominiums_
tech_point_z125_2 bldg_1936_1781_z28 tech_point_z125 tower_m765_m1254_z26 bldg_m685_799_z16 bldg_m1918_m366_z2 bldg_m1795_m1078_z10 bldg_1882_1059_z4
gemini_tower_z43 gemini_tower_z43_2 bldg_1885_1059_z4 bldg_m1100_m1448_z2 venture_apartments_z23_2 bldg_m1914_m335_z2 bldg_m1903_m332_z2
bldg_m788_m277_z6 venture_apartments_z2 tower_m1830_m1071_z4 bldg_m2157_m994_z4 national_coast_guard_z4_ bldg_m1921_437_z3 bldg_m2001_336_z3
megamundo_z2 bldg_m2569_m3721_z7 bldg_m2143_446_z4 bldg_m2087_319_z8 bldg_1208_2175_z2 hamlet_medical_center_z9 bldg_m1796_m1077_z4 aichi_z126
wave_surgeon_seashark_se bldg_m2300_3930_z23 bldg_m780_m275_z6 bldg_m783_m277_z6 bldg_m389_1932_z2 buck_jewelry_pawn_shop_z bldg_329_4464_z7
bldg_m2587_1369_z8 bldg_m2590_1372_z8 bldg_m2626_972_z4 bldg_m7566_1973_z2 big_shots_wholesale_weap bldg_m2499_m3624_z7 righto_cash_carry_z4_2
bldg_m1040_1112_z5 bldg_m1011_1361_z4 bldg_m1317_2907_z10 tower_1984_1135_z27 bldg_248_m261_z10 national_coast_guard__2 bldg_m1581_650_z3
bldg_m1554_587_z3 bldg_m1238_m2600_z2 bldg_551_2214_z4 bldg_m6487_3508_z6 bldg_2019_1135_z15 bldg_m1908_420_z3 bldg_m2149_m1026_z4 bldg_531_2216_z4
bldg_m2152_m1025_z4 righto_cash_carry_z4 bldg_m2718_978_z3 venture_apartments_z23 bldg_m7551_1956_z2 bldg_m2766_m3519_z5 bldg_m2900_3731_z17
bldg_m4584_m3228_z8 bldg_m1637_1406_z3 venture_apartments_z23_3 bldg_m7240_164_z5 bldg_m7232_168_z6 bldg_m2060_m480_z4 big_shots_wholesale_w_2
bldg_m2953_m6524_z3 bldg_m1200_m1707_z3 bldg_m2155_m566_z4 bldg_m1304_2905_z10 bldg_m1271_m807_z3 bldg_m5147_m3191_z3 bldg_m1748_340_z2
bldg_m1745_342_z2 bldg_m2056_1155_z6 bldg_m1381_m1092_z2 bldg_m2767_928_z3 bldg_m2954_m3439_z8 euroform_automotive_z1 national_coast_guard_z4
national_coast_guard__3 shiloh_apartments_z4_3 bldg_m6700_m114_z7 bldg_m812_m1114_z2 grassrivers_visitor_cent grassrivers_visitor_c_2
bldg_m2159_m566_z4 bldg_m1642_1405_z3 vape_smoke_shop_z0_2 tequesta_tides_z43 bldg_m2147_m998_z4 bldg_m2_2359_z37 bldg_m6486_3099_z3
bldg_m1272_1195_z3 tower_1503_m64_z73 bldg_m828_m965_z2 bldg_m4566_m3289_z2 bldg_m2015_439_z4 bldg_m2013_442_z4 salon_p_rez_z2 kurt_s_barber_shop_z8
bldg_m1626_1405_z3 bldg_m4562_m3272_z2 bldg_m4559_m3243_z2 roval_z2_2 eager_beaver_express_z12 bldg_551_2214_z8 bldg_529_2210_z8 hamlet_thrift_z8
bldg_m1981_749_z2 bldg_m5120_4265_z15 bldg_m5116_4268_z15 vape_smoke_shop_z4 bldg_m1992_441_z4 bldg_m398_1937_z3 uncle_jack_s_liquor_z17
bldg_m2707_977_z3 randy_s_big_gas_mart_z2 randy_s_big_gas_mart_z2_ bldg_m2688_m3172_z9 nola_z13 bldg_m7313_256_z2 parlor_apartments_z4_2
vice_noveltease_z2 delights_z8 bldg_m6486_3471_z5 bldg_m7556_1961_z2 bldg_m489_4469_z5 bldg_m7437_605_z2 la_vilette_z107 parlor_apartments_rockri
hamlet_town_hall_z9_2 bldg_m2243_m577_z23 bldg_438_m1372_z4 bldg_m1194_m1745_z3 juliet_terrance_apartmen bldg_m1042_2934_z11 bldg_m2191_m3389_z6
heathcliff_heights_z3 tower_m617_76_z2 bldg_m5243_m3029_z2 bldg_m1733_340_z2 vape_smoke_shop_z0 bldg_m1287_2688_z10 roval_z2
]]
local PLACES = [[
at_m2777_4562 at_m1629_449 at_m435_1061 at_m6836_m8 at_m506_1532 at_m687_m134 at_m714_m159 at_m617_76 at_m872_m134 at_m508_42 at_m462_m249
at_m503_m463 at_m760_m136 at_m492_410 at_m769_m397 at_m559_23 at_m529_698 at_m534_206 at_m884_65 at_m682_761 at_m702_m585 at_m2771_m2904 at_m5351_3511
at_m3171_m6669 at_m1081_m357 at_1762_272 at_1912_825 at_1691_66 at_1988_1362 at_1886_1059 at_1712_1061 at_1757_m220 at_1480_m40 at_1680_1132
at_m1105_m1450 at_m1439_m1349 at_m1261_m1773 at_m1040_1112 at_m1324_630 at_m1303_m404 at_m1436_m1241 at_m1437_m1195 at_m1374_m2103 at_m1369_m2032
at_m1369_m2157 at_m1165_m1999 at_m627_m936 at_m744_m964 at_m465_m869 at_m1045_m1049 at_m506_m806 at_m1322_717 at_1634_2549 at_1498_2641 at_1856_1681
at_m4048_m3136 at_m3213_4052 at_m3080_4125 at_m3242_4015 at_m2597_4033 at_m1560_598 at_m346_852 at_m392_1051 at_m1081_2668 at_m1051_2679 at_m1681_2867
at_m1302_2995 at_m1458_2659 at_m6822_163 at_m6792_148 at_m6817_134 at_m6787_m46 at_m6548_m15 at_m6688_57 at_m7232_168 at_m6847_m130 at_m324_2283
at_m612_m180 at_m539_m116 at_298_m461 at_m506_546 at_m577_m573 at_m949_m658 at_m7548_1960 at_m6783_2331 at_m3178_m3391 at_m2801_m3385 at_m2056_m5625
at_m2007_m5527 at_m1983_m5345 at_m1995_m5186 at_m2313_m5724 at_m630_1772 at_m721_1782 at_m1102_m311 at_m1099_42 at_m1122_m190 at_m1513_214
at_m1126_6488 at_1631_m205 at_1815_444 at_1593_m205 at_1863_359 at_1828_226 at_1249_593 at_1307_819 at_1965_726 at_1765_m147 at_1478_86 at_1606_395
at_1659_873 at_2006_117 at_1533_527 at_1599_208 at_1241_948 at_m1098_m1608 at_m1206_m1432 at_m6382_3866 at_m7658_4690 at_m6507_2952 at_m1306_822
at_m1301_646 at_m1274_807 at_m1285_839 at_m1349_632 at_m1188_831 at_m1168_694 at_m1373_m1161 at_412_m301 at_m223_459 at_m216_424 at_m1031_m2675
at_m633_m1355 at_m1117_m1278 at_m812_m1114 at_m866_m818 at_m735_m1489 at_m419_m786 at_m2707_978 at_m2637_993 at_1447_1982 at_1657_1855 at_562_1420
at_1198_2185 at_471_4051 at_166_4892 at_1698_2281 at_1890_1960 at_1933_1778 at_1974_1873 at_1956_1590 at_m4793_m3082 at_m5161_m3483 at_m4901_m3396
at_m3025_3879 at_m2639_4178 at_m443_1158 at_m309_963 at_m387_1340 at_m1375_2943 at_m1472_2944 at_m1212_2978 at_m6778_204 at_m6679_177 at_m7089_498
at_m7173_447 at_m7005_m68 at_m6935_289 at_m6880_294 at_m638_1393 at_m769_1078 at_m10_2352 at_m468_m156 at_m565_129 at_m857_m98 at_m805_m431
at_m410_m506 at_m792_459 at_m485_327 at_m866_321 at_m2958_m4076 at_m2294_m5518 at_m2222_m5467 at_m2748_m6202 at_m898_1272 at_m1297_452 at_m1047_6384
at_1777_212 at_1362_263 at_1310_305 at_1885_m109 at_2067_966 at_880_1276 at_1818_70 at_1582_583 at_1955_1190 at_1361_1260 at_1620_m172 at_m1063_m1726
at_m1243_m1418 at_m6493_2859 at_m1486_895 at_m1372_m481 at_m1498_m301 at_m1391_m446 at_m1354_m1045 at_m1129_m2040 at_m1173_m2670 at_m1663_m2052
at_m1394_m2256 at_m655_m1302 at_m1058_m1330 at_m617_m788 at_m679_m826 at_m470_m797 at_m1104_m1187 at_m1009_m1326 at_323_1128 at_m2348_m734 at_m53_3262
at_m96_3302 at_22_3191 at_149_3487 at_140_3435 at_m315_3793 at_96_3461 at_m344_3755 at_m495_4263 at_m472_4478 at_344_4417 at_144_3578 at_m370_4391
at_m283_3735 at_25_3715 at_m439_4281 at_1745_2170 at_1654_2413 at_1840_1855 at_m4987_m3318 at_m4999_m3378
]]
local OF = [[
aichi_z126=at_1498_2641 bldg_1208_2175_z2=at_1198_2185 bldg_1357_270_z12=at_1362_263 bldg_1447_1982_z4=at_1447_1982 bldg_1882_1059_z4=at_1886_1059
bldg_1885_1059_z4=at_1886_1059 bldg_1936_1781_z28=at_1933_1778 bldg_1941_1782_z28=at_1933_1778 bldg_2019_1135_z12=at_1955_1190
bldg_2019_1135_z15=at_1955_1190 bldg_329_4464_z7=at_344_4417 bldg_m1009_m1326_z2=at_m1009_m1326 bldg_m1040_1112_z5=at_m1040_1112
bldg_m1100_m1448_z2=at_m1105_m1450 bldg_m1112_m1478_z2=at_m1105_m1450 bldg_m1554_587_z3=at_m1560_598 bldg_m2626_972_z4=at_m2637_993
bldg_m2707_977_z3=at_m2707_978 bldg_m2718_978_z3=at_m2707_978 bldg_m2_2359_z37=at_m10_2352 bldg_m467_m243_z138=at_m462_m249
bldg_m489_4469_z5=at_m472_4478 bldg_m685_799_z16=at_m682_761 bldg_m7232_168_z6=at_m7232_168 bldg_m7240_164_z5=at_m7232_168
bldg_m7551_1956_z2=at_m7548_1960 bldg_m7556_1961_z2=at_m7548_1960 bldg_m7566_1973_z2=at_m7548_1960 bldg_m812_m1114_z2=at_m812_m1114
gemini_tower_z43=at_m309_963 gemini_tower_z43_2=at_m309_963 heath_tower_z3=at_m769_m397 heath_tower_z3_2=at_m769_m397
heathcliff_heights_z3=at_323_1128 juliet_terrance_apartmen=at_m1436_m1241 la_vilette_z107=at_1890_1960 megamundo_z2=at_m462_m249 nola_z13=at_m6880_294
parlor_apartments_rockri=at_m1322_717 parlor_apartments_z4_2=at_m1322_717 randy_s_big_gas_mart_z2=at_m4901_m3396
randy_s_big_gas_mart_z2_=at_m4901_m3396 shiloh_apartments_z4_3=at_1777_212 tech_point_z125=at_m679_m826 tech_point_z125_2=at_m679_m826
tech_point_z33=at_m679_m826 tequesta_tides_z43=at_m506_m806 tequesta_tides_z43_2=at_m506_m806 tower_1503_m64_z73=at_1480_m40
tower_1984_1135_z27=at_1955_1190 tower_m446_m877_z43=at_m465_m869 tower_m617_76_z2=at_m617_76 uncle_jack_s_liquor_z17=at_m6382_3866
venture_apartments_z2=at_m1324_630 venture_apartments_z23=at_m1324_630 venture_apartments_z23_2=at_m1324_630 venture_apartments_z23_3=at_m1324_630
vice_seven_condominiums_=at_m1045_m1049
]]
local CELL = 64

-- What a building is, read from its line. The lines are only in memory while something is read in them, and a minute after (vcl_memory).
local Data = require("vcl_memory").spare("vcl_sites_data")

-- A building: a table with its id, that reads the rest when a field is asked. What is written in it stays in it.
-- (weak: what was read serves until the next collection, so that a loop over all of them reads each once.)
local kept = setmetatable({}, { __mode = "v" })
local function list(ids, read, fixed)
    local out = {}
    local mt = { __index = function(b, key)
        local v = fixed[key]
        if v ~= nil then return v end
        local id = b.id
        local all = kept[id]
        if not all then
            all = Data[read](id)
            kept[id] = all
        end
        return all[key]
    end }
    for id in string.gmatch(ids, "%S+") do out[#out + 1] = setmetatable({ id = id }, mt) end
    return out
end

-- (verified: nobody has stood there; place: an address, see above. Both are answered without reading the building.)
local sites = list(SITES, "site", { verified = false })
sites.places = list(PLACES, "place", { verified = false, place = true })
sites.of = {}
for id, main in string.gmatch(OF, "(%S+)=(%S+)") do sites.of[id] = main end
-- roofs.cells["31:29"] -> "68 237 461;78 237 461", or nil
sites.roofs = { cell = CELL, cells = setmetatable({}, { __index = function(_, key) return Data.roof(key) end }) }
return sites
