-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- What the script really holds, in KiB, exactly. The collector of Luau goes at a pace that follows the clock of the PC: garbage made on purpose
-- and the lowest of many figures gave 200 KiB more or less from one run to the next (a test failed for it on 30 Dec 2026). VISE collects all
-- at the start of a tick when more than 14 of the 16 MiB are used: so they are used, for one tick, by a table nobody keeps.
local T = require("vise_test")
local function goes_in(kib)
    local t = table.create(kib * 64)
    t[0] = true                         -- (Luau counts again what its array holds, nothing, and gives the room back at once)
end
return function()
    local left = 15360
    while left > 1024 and not pcall(goes_in, left) do left -= 128 end
    table.create((left - 512) * 64)
    local before = gcinfo()
    T.wait(1)
    local now = gcinfo()
    assert(now < before - 1024, "VISE did not collect: " .. before .. " -> " .. now .. " KiB")
    return now
end
