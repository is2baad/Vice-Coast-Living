-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL furnishing HUD: what is on screen while a piece is placed or edit mode is open.
--
-- A card at the top left (where we are, the piece, a few figures, a message) and a dock of keys at the bottom:
-- each key in its own cap, then what it does. Same sunset palette as the phone app and the side panel.
-- What moves: the card slides in when the HUD appears, the name of the piece arrives from the right when it
-- changes, the keys rise one after the other, a warning breathes, the pointer's ring breathes on a piece.
--
-- The game draws 360 pieces a frame at most for a script, each letter being one: the HUD counts what it spends
-- and leaves out the last keys rather than go over Hud.BUDGET. The card and the message are always drawn.
-- Layout and motion only: drawing goes through `D` (ui_kit_draw). Units: the screen is 1080 high.
-- Common subset of Luau and Lua 5.1. Tested outside the game.

local Hud = {}

Hud.BUDGET = 300              -- pieces a frame for the card and the dock (the pointer and the arrows come first)
Hud.MARGIN = 40
Hud.TOP = 66                  -- under the game's own health bars (seen in game on 24 Dec 2026)
Hud.RADAR = 440               -- the game's map takes the bottom left corner: the dock is centred, clear of it
Hud.W, Hud.PAD = 480, 24      -- the card
Hud.CELL_H = 48               -- one row of figures
Hud.COLUMNS = 3
Hud.CAP_H = 34                -- a key cap of the dock
Hud.INTRO, Hud.SWAP, Hud.STAGGER, Hud.KEY_IN = 0.24, 0.16, 0.03, 0.18      -- seconds
Hud.AWAY = 0.3                -- not drawn for this long: the HUD slides in again

Hud.COLORS = {
    night = { 18, 9, 36, 0.9 }, glow = { 255, 62, 150, 0.22 }, pink = { 255, 62, 150, 1 }, orange = { 255, 150, 70, 1 },
    teal = { 70, 225, 215, 1 }, text = { 255, 246, 236, 1 }, soft = { 186, 166, 214, 1 }, rule = { 255, 255, 255, 0.09 },
    cap = { 255, 255, 255, 0.13 }, dock = { 18, 9, 36, 0.78 }, warn = { 255, 170, 90, 1 }, warn_fill = { 255, 150, 60, 0.18 },
    note_fill = { 70, 225, 215, 0.12 }, white = { 255, 255, 255, 0.92 }, dark = { 0, 0, 0, 0.5 },
}
Hud.AXES = { x = { 255, 96, 96, 1 }, y = { 90, 225, 140, 1 }, z = { 90, 160, 255, 1 } }

local S = { clock = 0, seen = -9, in_t = 1, name = nil, name_t = 1, msg = nil, msg_t = 1 }
Hud.state = S

-- Called every tick by the script, HUD shown or not.
function Hud.tick(dt)
    dt = math.max(0, math.min(dt or 0, 0.25))
    S.clock = S.clock + dt
    S.in_t = math.min(1, S.in_t + dt / Hud.INTRO)
    S.name_t = math.min(1, S.name_t + dt / Hud.SWAP)
    S.msg_t = math.min(1, S.msg_t + dt / Hud.SWAP)
end

-- The card of the first launch (vcl_guide): a title, two sentences, then each key with what it does. No key is taken, nothing
-- waits for an answer. It slides in like the card above and fades out in its last second (p.left: seconds left).
-- p: { title, name, text, keys = { { key, what } }, left }. Returns the number of texts drawn.
Hud.NOTE_W = 600

-- For the tests: the moving picture as new.
function Hud.reset()
    S.clock, S.seen, S.in_t, S.name, S.name_t, S.msg, S.msg_t = 0, -9, 1, nil, 1, nil, 1
    S.note_seen, S.note_at = nil, 0
end

-- Seldom asked for: in vcl_hud_more, loaded when they are asked for.
-- (what the functions below share with this module)
Hud._own = { S = S }
require("vcl_memory").parts(Hud, "vcl_hud_more", { "split", "aside", "draw", "note", "crosshair", "pointer", "gizmo" })

return Hud
