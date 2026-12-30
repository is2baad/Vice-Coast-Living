-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Where the ceiling lamps of a home hang once it has partitions: every room gets its own light, and no lamp goes
-- through a wall. Pure computation, no game call. Common subset of Luau and Lua 5.1. Tested outside the game.
--
-- The floor is cut in square cells. Cells under a partition are walls (its openings count as closed: a doorway parts
-- two rooms), the others are gathered into rooms, and each room gets about one lamp for 13 m2 where there is space
-- around it. At most CELLS cells, so that it fits in one tick whatever the size of the home.

local L = {}

L.CELLS = 900
L.CELL = 0.3            -- metres, at least
L.SPACE = 0.75          -- a chandelier wants this much around its rod (it is 1.2 m wide)
L.SMALL = 0.62          -- with less than this, a small lamp instead
L.AREA = 13             -- square metres for one lamp
L.LEAST = 1.0           -- a room smaller than this gets none (a cupboard, a gap between two walls)
L.MOST = 24

-- For where he is: in vcl_room_lamps_near, loaded when they are asked for.
require("vcl_memory").parts(L, "vcl_room_lamps_near", { "rooms", "near", "even", "place" })

return L
