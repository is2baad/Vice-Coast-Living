-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL repair steps: what the player does with his own hands for each kind of incident (vcl_incident_types), step by step.
-- Plain data for vcl_handwork. A kind that is not here (a talk with a neighbor) goes by itself, as it did.
--
-- act: the movement asked of him, with the mouse or the right stick (vcl_handwork, W.ACTS): turn (circles), strike (one
--   flick up and down, one blow), pump (up and down), scrub (side to side).
-- tool: a name of S.TOOLS, or nil: his bare hands. anim: the pose (vcl_handwork, W.ANIMS). part: the share of the work.
-- say: what he is doing, plain ASCII, short: the movement is said after it.

local S = {}

-- All in the list of the game's objects (build 1.0.2.1).
S.TOOLS = {
    wrench = "prop_am_tool_wrench_01a", driver = "prop_am_tool_screwdriver_01a", hammer = "prop_am_tool_hammer_01a",
    pliers = "prop_am_tool_pliers_01a", plunger = "prop_am_plunger_01a", sponge = "prop_am_cleaner_sponge_01a",
    brush = "prop_am_tool_paintbrush_01a",
}

local function step(act, tool, anim, part, say) return { act = act, tool = tool and S.TOOLS[tool] or nil, anim = anim, part = part, say = say } end

S.of = {
    -- plumbing
    leak = { step("turn", "wrench", "wrench_low", 0.65, "Tighten the pipe"), step("scrub", "sponge", "wipe_low", 0.35, "Wipe up the water") },
    faucet = { step("turn", "wrench", "wrench", 0.5, "Loosen the old faucet"), step("turn", "wrench", "wrench", 0.5, "Tighten the new faucet") },
    tap = { step("turn", "driver", "driver", 0.4, "Open the tap"), step("turn", "wrench", "wrench", 0.6, "Tighten the new washer") },
    clog = { step("pump", "plunger", "plunge", 1, "Unblock the sink") },
    wc = { step("pump", "plunger", "plunge_low", 0.7, "Unblock the toilet"), step("scrub", nil, "mop", 0.3, "Mop the floor") },
    shower = { step("turn", "wrench", "wrench", 0.6, "Tighten the shower valve"), step("scrub", "sponge", "wipe", 0.4, "Clean the shower") },
    drain = { step("pump", "plunger", "wipe_low", 1, "Unblock the drain") },
    -- electrics
    bulb = { step("turn", nil, "high", 1, "Screw in the new bulb") },
    lamp = { step("turn", "driver", "driver", 1, "Fix the lamp") },
    power = { step("turn", "driver", "driver", 0.6, "Open the panel"), step("pump", nil, "driver", 0.4, "Reset the breakers") },
    fuse = { step("turn", "driver", "driver", 0.6, "Open the fuse box"), step("pump", nil, "driver", 0.4, "Push in the new fuse") },
    socket = { step("turn", "driver", "wrench_low", 0.5, "Unscrew the old socket"), step("turn", "driver", "wrench_low", 0.5, "Screw in the new socket") },
    -- appliances
    fridge = { step("turn", "driver", "wrench_low", 0.55, "Open the back"), step("scrub", "brush", "wipe_low", 0.45, "Brush the coils clean") },
    tv = { step("turn", "driver", "driver", 0.6, "Open the back"), step("turn", "pliers", "driver", 0.4, "Reconnect the cable") },
    ac = { step("turn", "driver", "driver", 0.5, "Open the unit"), step("scrub", "sponge", "wipe", 0.5, "Clean the filter") },
    washer = { step("turn", "wrench", "wrench_low", 0.65, "Tighten the hose"), step("scrub", "sponge", "wipe_low", 0.35, "Wipe up the water") },
    dishes = { step("turn", "wrench", "wrench_low", 0.65, "Tighten the hose"), step("scrub", "sponge", "wipe_low", 0.35, "Clean the filter") },
    cooker = { step("turn", "driver", "driver", 0.6, "Change the burner"), step("scrub", "sponge", "wipe", 0.4, "Clean the stove") },
    oven = { step("turn", "driver", "driver", 0.6, "Change the heating element"), step("scrub", "sponge", "wipe", 0.4, "Clean the oven") },
    -- doors, windows, walls, floors
    door = { step("strike", "hammer", "hammer", 0.5, "Knock the hinge pins in"), step("turn", "driver", "driver", 0.5, "Tighten the hinges") },
    inner = { step("strike", "hammer", "hammer", 0.4, "Free the door"), step("turn", "driver", "driver", 0.6, "Tighten the hinges") },
    lock = { step("turn", "driver", "driver", 0.5, "Take the old lock out"), step("turn", "driver", "driver", 0.5, "Screw in the new lock") },
    window = { step("strike", "hammer", "hammer", 0.5, "Tap the new pane in"), step("scrub", "sponge", "wipe", 0.5, "Clean the glass") },
    damp = { step("scrub", "sponge", "wipe", 0.5, "Clean the damp wall"), step("pump", "brush", "wipe", 0.5, "Paint over it") },
    wall = { step("scrub", "sponge", "wipe", 0.4, "Smooth the filler"), step("pump", "brush", "wipe", 0.6, "Paint over it") },
    paint = { step("scrub", "sponge", "wipe", 0.3, "Clean the wall"), step("pump", "brush", "wipe", 0.7, "Give it a fresh coat") },
    floor = { step("strike", "hammer", "hammer_low", 0.7, "Nail the boards down"), step("scrub", "sponge", "wipe_low", 0.3, "Clean the floor") },
    -- furniture
    bed = { step("strike", "hammer", "hammer_low", 0.5, "Nail the slats"), step("turn", "wrench", "wrench_low", 0.5, "Tighten the frame") },
    sofa = { step("strike", "hammer", "hammer_low", 1, "Nail the frame") },
    chair = { step("strike", "hammer", "hammer_low", 1, "Fix the leg") },
    table = { step("turn", "wrench", "wrench_low", 1, "Tighten the legs") },
    closet = { step("strike", "hammer", "hammer", 0.5, "Nail the back panel"), step("turn", "driver", "driver", 0.5, "Tighten the hinges") },
    -- cleaning up
    trash = { step("pump", nil, "wipe_low", 0.6, "Fill the garbage bags"), step("scrub", nil, "mop", 0.4, "Mop the floor") },
    party = { step("scrub", nil, "mop", 0.6, "Mop the floor"), step("scrub", "sponge", "wipe", 0.4, "Wipe the stains") },
    -- a car of the player (vcl_garage)
    car = { step("turn", "wrench", "wrench", 0.6, "Tighten the bolts"), step("scrub", "sponge", "wipe", 0.4, "Polish the body") },
    -- older saves
    furniture = { step("strike", "hammer", "hammer_low", 1, "Fix the furniture") },
    upkeep = { step("scrub", "sponge", "wipe", 1, "Clean and check everything") },
}

return require("vcl_memory").page("vcl_repair_steps", S)
