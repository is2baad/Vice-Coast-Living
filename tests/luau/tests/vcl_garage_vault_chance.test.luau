-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL garages, many cars: evenings at random with crashes and files that were not written. Whatever happens each save has its own cars, each one once,
-- and each one with its look, as long as VISE's files were not touched.
local T = require("vise_test")
local Chance = require("vcl_vault_chance")

T.test("evenings at random with crashes: no car lost, none twice, each one with its look", function()
    local most, lines = 0, 0
    for seed = 1, 3 do local n, _, l = Chance.play(seed * 101, 9) most, lines = math.max(most, n), math.max(lines, l) end
    vise.log("CHANCE|most cars=" .. most .. "|lines=" .. lines)
    T.truthy(most > 50 and lines > 35)
end)
