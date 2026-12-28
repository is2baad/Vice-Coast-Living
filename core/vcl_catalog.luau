-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL catalog. Original project data: every entry comes from our own in-game surveys.
-- The ids of the villa's doors are the game's own; positions were read in the game by this project.
-- Prices are provisional.

return {
    {
        id = "borough.apt1",
        name = "The Borough - Apartment 1",
        building = "borough",
        kind = "apartment",
        district = "Tequesta",
        description = "Upper-floor apartment, built in the empty space behind the corridor door.",
        price = 250000,
        -- Threshold of the corridor door (measured in the game).
        entry = { x = -861.10, y = -1559.61, z = 117.50 },
        -- VCL Interiors. frame: the origin furniture positions are stored against (the room's own origin and
        -- heading, from the first room builder: 0.6 m behind the threshold, heading 0.698 rad). Never change a
        -- frame once players have furniture: add a new one with n = 2 instead.
        frame = { x = -861.49, y = -1559.15, z = 117.50, heading = 0.698, n = 1 },
        -- interior: turned boxes with a floor and a ceiling height (the z range is what separates this flat from
        -- the storeys above and below). MEASURED from the room the builder really placed (its wall panels as the
        -- game exported them on 23 Dec 2026, bare room 8.5 x 4.0 m, offset -3.70 m): inner faces of the walls at
        -- x -7.94 .. 0.56 and y 1.32 .. 5.23 in the frame; the frame's origin is in the entrance hall, 1.2 m in
        -- front of the front wall. Second box: that entrance hall. Seen in game the same day: with the former
        -- box (y -0.8 .. 4.8) a partition snapped to the limits stopped 0.4 m short of the back wall.
        -- The box goes to the middle of the wall panels (0.1 m past the inner faces), so a partition drawn up to the
        -- limit ends inside the wall, and furniture set against a wall is not counted as outside.
        -- If the owner moves the room (offset), these boxes must be measured again.
        interior = {
            -- The floor of the built room is at 116.5 (the room builder's own record; 117.5 is the height the game
            -- reports for the player standing on it, one metre above the floor). Seen in game on 23 Dec 2026:
            -- furniture sent from the Studio at 117.2 floated 0.7 m above the carpet.
            { x = -866.42, y = -1559.01, hx = 4.36, hy = 2.06, heading = 0.698, zmin = 116.2, zmax = 120.6 },
            { x = -861.72, y = -1558.87, hx = 0.75, hy = 0.96, heading = 0.698, zmin = 116.2, zmax = 120.6 },
        },
        -- One level; z is measured from the frame, which sits one metre above the floor (see above).
        levels = { { z = -1.0, height = 3.15 } },   -- the bare room's ceiling (3.15 m, under the open band of the panels)
        -- exterior: private outdoor areas (balcony, terrace). None surveyed yet.
        exterior = {},
        -- The room is built in an empty volume behind the corridor wall. These are the numbers of the historical
        -- room builder (its table of volumes), repeated here in the common format (see vcl_definition): today
        -- the builder still reads its own copy. Measured in game (23 Dec 2026).
        shell = {
            axis = { ux = -0.64279, uy = 0.76604 }, floor = 116.50, depth = 5.47, hall = 1.81, door = 1.22,
            doors = { { x = -862.258, y = -1558.220, lo = -14.35, hi = 0.68 },
                { x = -866.854, y = -1562.077, lo = -8.35, hi = 6.68 } },
            size = { width = 8.5, depth = 4.02, height = 3.15 }, offset = -3.70, kit = 1, measured = true,
        },
    },
    {
        id = "capri.villa",
        name = "Capri Villa",
        building = "capri",
        kind = "villa",
        district = "Capri",
        description = "Original three-storey villa. Its doors open for its owner.",
        price = 900000,
        -- Original game doors, from our in-game door survey (23 Dec 2026).
        entry = { x = -6660.30, y = -262.84, z = 4.62 },
        frame = { x = -6655.34, y = -255.06, z = 4.62, heading = -0.6575, n = 1 },
        -- PROVISIONAL: the turned box that holds our 12 surveyed doors on the three floors, plus 2.5 m.
        -- The real walls, the garden and the pool have not been surveyed.
        interior = {
            { x = -6655.34, y = -255.06, hx = 9.4, hy = 11.7, heading = -0.6575, zmin = 4.3, zmax = 16.4 },
        },
        -- exterior: garden, terrace, pool, garage. To be surveyed in game before they can be furnished.
        exterior = {},
        -- Storeys, from the frame (for VCL Studio). PROVISIONAL: from the height of our surveyed doors
        -- (z 4.62, 8.62 and 12.62).
        levels = { { z = 0, height = 4.0 }, { z = 4.0, height = 4.0 }, { z = 8.0, height = 3.8 } },
        doors = {
            -- front double glass door
            { x = -6659.51, y = -263.45, z = 4.62, hash = "40e6500e46dcabe2" },
            { x = -6661.10, y = -262.23, z = 4.62, hash = "bd6d0756f5094ce1" },
            -- ground floor
            { x = -6656.92, y = -250.49, z = 4.62, hash = "3002243ade6bddbd" },
            { x = -6655.34, y = -251.71, z = 4.62, hash = "a0d429e59430c79c" },
            { x = -6648.03, y = -256.95, z = 4.73, hash = "a746a433b81cf206" },
            -- ground floor, glass doors to the garden and pool (second survey, 23 Dec 2026)
            { x = -6648.81, y = -248.48, z = 4.62, hash = "585d074ac928b27b" },
            { x = -6655.21, y = -243.54, z = 4.63, hash = "590500b91cfce1f6" },
            { x = -6645.98, y = -250.69, z = 4.62, hash = "17f2deada907e3d7" },
            -- first floor
            { x = -6654.16, y = -251.55, z = 8.62, hash = "22bc15dccbb290f3" },
            { x = -6650.36, y = -254.48, z = 8.62, hash = "4882fa369bfd6b7d" },
            -- second floor
            { x = -6658.36, y = -259.36, z = 12.62, hash = "ce7280ea30f38808" },
            { x = -6653.52, y = -251.29, z = 12.62, hash = "e3a3cbed38e43903" },
        },
    },
}
