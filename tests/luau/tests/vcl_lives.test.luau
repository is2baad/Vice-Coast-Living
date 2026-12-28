-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Lives drawn from fixed numbers, with everything checked after each step: see lib/vcl_lives.
local T = require("vise_test")
local Lives = require("vcl_lives")

for seed = 1, 4 do
    T.test("a life with everything in it, " .. seed, function() Lives.play(seed * 104729, 60) end)
end
