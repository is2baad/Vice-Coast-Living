-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Lives drawn from fixed numbers, where the game is closed and started again after every single step: see lib/vcl_lives.
local T = require("vise_test")
local Lives = require("vcl_lives")

for seed = 1, 3 do
    T.test("a life restarted after every step, " .. seed, function() Lives.play(seed * 7331, 40, { restarts = true }) end)
end
