-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- A save as the published 0.1.3 wrote it (made with it over the pretend game, 29 Dec 2026): four homes, one locked, two let, a rent to
-- check with BuckMe. It is read and written again word for word. No game.
local T = require("vise_test")
local Core = require("vcl_core")
local Rentals = require("vcl_rentals")

local SAVE = table.concat({
    "VCL|1|80",
    "P|remote.1|380000|0|0",
    "P|remote.2|95000|0|1",
    "P|remote.3|670000|0|0",
    "P|remote.4|870000|0|0",
    "D|remote.1|home|2|-1212.58|2976.93|13.68|-0.6109|10|8|0|-60.00|at_m1212_2978|Belville House|blue,travertine,white,neutral",
    "D|remote.1|listing|suburban",
    "D|remote.2|home|2|-1189.45|831.36|5.92|-1.5708|6|6|0|-60.00|at_m1188_831|Starter Home|white,concrete,white,warm,l3.00wc;r4.20wc",
    "D|remote.2|listing|starter",
    "D|remote.3|home|2|-1038.82|1112.54|5.97|1.9042|12|9|0|-60.00|at_m1040_1112|Rockridge Family Home|white,travertine,white,miami,l1.95wc;l6.98wn;r1.70wn",
    "D|remote.3|listing|family",
    "D|remote.3|rent|2;let;4;6744;1060;11065;4321;2;0;0;0;1339;2;80;97;0",
    "D|remote.4|home|2|-702.58|-586.24|3.33|-0.1745|12|9|0|-60.00|at_m702_m585|Downtown Loft|white_granite,concrete,white,cozy,b-2.40g2n;r7.10wc;l4.50g1n;b4.40wc;f-2.70g1n",
    "D|remote.4|listing|loft",
    "D|remote.4|rent|2;let;2;8646;1067;8646;0;1;777;5;0;1332;1;80;98;0",
    "G|fin|1;19711;0",
    "G|inct|493",
    "L|B|remote.1|380000|0",
    "L|T|remote.3|6744|0",
}, "\n")

T.test("a save of 0.1.3: every home, lock, lease and rent that waits, word for word", function()
    local s = assert(Core.decode(SAVE))
    T.equal(Core.encode(s), SAVE)
    T.equal(s.owned["remote.2"].locked, true)
    T.equal(s.owned["remote.1"].locked, false)
    local let = Rentals.decode(s.data["remote.3"].rent)
    T.equal(let.state .. " " .. let.owed .. " " .. let.earned, "let 4321 11065")
    local cut = Rentals.decode(s.data["remote.4"].rent)
    T.equal(cut.paying, 777)
    T.equal(Rentals.encode(cut), s.data["remote.4"].rent)
end)

-- What the way back rests on (docs/UPGRADING.md): a home that is not in the catalog, and what a module of tomorrow noted, stay in the save.
T.test("a home the catalog does not have and the notes nobody knows stay in the save", function()
    local gen, text, writes = 1, SAVE:gsub("\nD|remote.1|home", "\nP|villa.none|2450000|0|0\nD|villa.none|rent|2;let;9;23662;838;23662;0;1;0;0;0;1560;1;80;98;0%0", 1)
        :gsub("\nL|B", "\nG|part.villa.other|500000;3;250000\nG|wait|123456%0", 1), 0
    local c = Core.new({ catalog = {}, log = function() end, clock = function() return 0 end, bank = { balance = function() return 5000 end, room = function() return 5000 end },
        store = { load = function() return gen, text, nil end, save = function(_, t) text, writes = t, writes + 1 return true end } })
    for _ = 1, 20 do c:sync(0.1) end
    T.equal(c.ready, true)
    T.equal(c:set_global("fin", "1;1;1"), true)
    for _ = 1, 20 do c:sync(0.1) end
    T.truthy(writes > 0)
    for _, line in ipairs({ "P|villa.none|2450000|0|0", "D|villa.none|rent|2;let;9;", "G|part.villa.other|500000;3;250000", "G|wait|123456" }) do
        T.truthy(string.find(text, line, 1, true), line .. " is lost")
    end
end)
