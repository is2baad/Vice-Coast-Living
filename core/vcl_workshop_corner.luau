-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL workshop corner: what stands round a Private Workshop Bay once it is bought: tools, tyres, compressor and jack, shelf, against the
-- walls nearest to it ; two lamps over the car ; a mat under it. A plan says nothing of it: the free places are found here, the same way in
-- VCL Studio (js/garage-rules.js), so that a plan drawn there has its corner too. What it is made of: CORNER in vcl_parking_plan_data.
--
-- The rule: along a wall, everything that is in the way of a strip as deep as the thing makes a stretch that is taken ; the thing goes in what is
-- left, as near to the bay as it can. In the way: the places with the room to work round their cars, walls, pillars, stations, gate, lift, the
-- arrival of the cars and what already dresses the level. That a car still gets everywhere is the business of the check (Plan.checker).
-- Frame, yaws and metres as in vcl_parking_plan. Pure computation, no game call. Common subset of Luau and Lua 5.1.

local C = {}
C.SIDE, C.TAIL = 0.25, 0.5      -- metres kept free beside and before a place, for who works at its car (vcl_workshop, S:_place)
C.GAP, C.CORNER = 0.05, 0.10    -- between two things ; to the end of a wall
C.FAR = 9                       -- metres from the middle of the bay: farther, it is no longer its corner
C.BAYS = 2                      -- bays of one level that have a corner
C.ASIDE = { 1.25, 1.0, 1.45, 0.75, 1.7 }    -- metres from the middle of the bay to a lamp, the first that is free
C.LAMP = { w = 0.25, l = 2.1 }

-- Such a box as a wall sees it: along it from, to, and out of it from, to.
local SEEN = {
    front = function(p, q) return q[1] + p.w / 2, q[3] + p.w / 2, q[2], q[4] end,
    right = function(p, q) return q[2], q[4], p.w / 2 - q[3], p.w / 2 - q[1] end,
    back = function(p, q) return p.w / 2 - q[3], p.w / 2 - q[1], p.d - q[4], p.d - q[2] end,
    left = function(p, q) return p.d - q[4], p.d - q[2], q[1] + p.w / 2, q[3] + p.w / 2 end,
}

-- Seldom asked for: in vcl_workshop_corner_more, loaded when they are asked for.
-- (what the functions below share with this module)
C._own = { SEEN = SEEN }
require("vcl_memory").parts(C, "vcl_workshop_corner_more", { "around", "find" })

return C
