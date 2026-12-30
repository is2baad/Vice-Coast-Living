-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL side panel: how the menu opened with M looks and moves. Same sunset palette as the phone app.
--
-- The menus themselves stay the library's (rows, keys, values, sub-menus, saved toggles): only what is drawn, and
-- how it moves, is ours. Panel.attach(menu, deps) replaces the menu's draw and wraps three of its functions to
-- keep time. What moves: the panel slides in when the menu opens, a page slides in from the side it comes from
-- (right when going deeper, left when coming back), its rows arrive one after the other, the highlight glides
-- from row to row, a switch slides, the list glides when it scrolls.
--
-- The game draws 360 pieces a frame at most for a script, each letter being one (and all scripts share 400): a
-- frame of ours stays under Panel.BUDGET by showing only as many rows as fit in it. The row the player is on is
-- always drawn.
-- Layout and motion only: drawing goes through deps.draw (ui_kit_draw). Units: the screen is 1080 high.
-- Common subset of Luau and Lua 5.1. Tested outside the game.

local Panel = {}

Panel.W = 560                 -- width of the panel
Panel.PAD = 40                -- left and right margins of the texts
Panel.TOP, Panel.BOTTOM = 176, 944      -- the rows live between these two heights
Panel.PITCH, Panel.ROW_H = 62, 54
Panel.MAX_ROWS = 12
Panel.BUDGET = 330            -- pieces a frame for the whole panel (seen in game on 24 Dec 2026: the library's own
                              -- button hints, drawn five times for their dark edge, took 52 of them: ours take 16)
Panel.STACK = 22              -- an info whose value is longer than this is written under its label
Panel.LINES, Panel.LEAD = 3, 24         -- ... on this many lines at most, this far apart
Panel.CHARS = 50              -- letters on such a line, for a drawing module that cannot measure
Panel.FOOT = 140              -- letters of the help at the foot of the panel, on two lines
Panel.OPEN, Panel.PAGE, Panel.STAGGER, Panel.ROW_IN = 0.24, 0.2, 0.022, 0.16     -- seconds
Panel.GLIDE = 20              -- how fast the highlight and the list catch up (per second)
Panel.REOPEN = 0.35           -- a menu closed and opened again within this time does not slide in again
Panel.KICKER = "BUILD. OWN. LIVE."
Panel.SAID, Panel.READ = 7, 2 -- seconds a message stays on the panel ; seconds after which it was read
Panel.SAY = 150               -- letters of a message, on up to four lines

Panel.COLORS = {
    night = { 18, 9, 36, 0.93 }, glow = { 255, 62, 150, 0.2 }, ember = { 255, 150, 70, 0.12 },
    edge = { 255, 62, 150, 0.7 }, pink = { 255, 62, 150, 1 }, orange = { 255, 150, 70, 1 }, teal = { 70, 225, 215, 1 },
    text = { 255, 246, 236, 1 }, soft = { 186, 166, 214, 1 }, rule = { 255, 255, 255, 0.09 },
    track = { 255, 255, 255, 0.18 }, dim = { 0, 0, 0, 0.5 }, ink = { 255, 255, 255, 1 },
}

-- One moving picture for all the menus of a script: they are shown one at a time.
-- first: where each menu's list starts, forgotten with the menu
local function weak() return setmetatable({}, { __mode = "k" }) end
local S = { clock = 0, live = nil, closed_at = nil, open_t = 1, page_t = 1, age = 9, dir = 0, bar_y = nil, glide = 0, first = weak() }
Panel.state = S

local function ease(t)
    if t <= 0 then return 0 end
    if t >= 1 then return 1 end
    local u = 1 - t
    return 1 - u * u * u
end
Panel.ease = ease

-- A little past the end, then back: for what lands.
local function overshoot(t)
    if t <= 0 then return 0 end
    if t >= 1 then return 1 end
    local u = t - 1
    return 1 + 2.2 * u * u * u + 1.2 * u * u
end
Panel.overshoot = overshoot

-- LINES THAT ARE ONLY READ. The library goes from one row that can be chosen to the next, and never stops on a plain line: what
-- stood between two of them, or before the first, was never on the glass when it did not fit with one of them (the page of a tenant:
-- twelve lines between "Ask to come over" and "End the lease" ; Transactions: only plain lines, five of the twelve were seen).
-- So the arrows stop on the way, on a plain line, as often as it takes to see them all. Nothing happens there with Enter.
Panel.STEP = 4                -- plain lines passed at once, at most

-- Called every tick by the script, menu open or not: the time that tells a quick reopening from a new opening.
function Panel.tick(dt)
    S.clock = S.clock + math.max(0, math.min(dt or 0, 0.25))
end

-- A message while a menu is open is written on the panel: the game's own notice would be under it, and nobody would read it
-- (seen in game on 29 Dec 2026: a sale refused, and no word of it). False: no menu is open, the notice is the place for it.
function Panel.say(text)
    if S.live == nil or type(text) ~= "string" or text == "" then return false end
    S.note, S.noted = text, 0
    return true
end

-- The menu went away before the message could be read: the text for the game's notice, once.
function Panel.unread()
    local text = S.note
    if text == nil or S.live ~= nil then return nil end
    S.note = nil
    return S.noted < Panel.READ and text or nil
end

-- For the tests: the moving picture as new.
function Panel.reset()
    S.clock, S.live, S.closed_at, S.open_t, S.page_t, S.dir, S.bar_y, S.glide, S.first, S.dt = 0, nil, nil, 1, 1, 0, nil, 0, weak(), 0
    S.age, S.note, S.noted = 9, nil, 0
end

-- For where he is: in vcl_panel_near, loaded when they are asked for.
-- (what the functions below share with this module)
Panel._near = { S = S, ease = ease, overshoot = overshoot }
require("vcl_memory").parts(Panel, "vcl_panel_near", { "value_text", "lines", "height", "cost", "window", "move", "help", "draw", "attach" })

return Panel
