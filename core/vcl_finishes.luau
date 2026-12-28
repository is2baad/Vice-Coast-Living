-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-FileCopyrightText: 2026 rage.tools contributors
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception AND MIT
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL finishes: what the walls, the floor, the ceiling and the light of a private room are made of.
-- Pure: this module only knows pieces of the game (names, measures) and where they go; the caller spawns them.
--
-- Every measure below is the model's own box, in metres, and every model
-- was seen standing in the game by this project on 26 Dec 2026. A finish of a home is
-- { walls = id, floor = id, ceiling = id, light = id }; a missing part keeps the look rooms had before finishes
-- existed (bare plasterboard, concrete slabs, cold panels), so older homes do not change by themselves. A fifth part is
-- optional, `trim`: boards at the foot of the walls and under the ceiling; most homes have none.
-- Common subset of Luau and Lua 5.1.

local Windows = require("vcl_windows")

local F = {}

local floor, max, min, huge = math.floor, math.max, math.min, math.huge

-- The painted wall ---------------------------------------------------------------------------------------------
-- One piece of a house of the game, 3.556 m long: a plain painted stretch, then a doorway, then a short stretch.
-- Both faces are painted and flat, 16 cm apart; its ends are open (nothing to see there), the sides of its doorway
-- are finished. Laid so that the plain stretch of one piece covers the doorway of the next, it makes a plain wall
-- of any length; left uncovered, the doorway is a real one. Measures from the piece's origin, at half its height.
F.PAINT = {
    from = -1.778, plain = -0.18, open = 1.157, to = 1.617, over = 1.778,   -- along: plain | doorway | short stretch
    half = 0.081, low = -1.949, top = 0.877, head = 0.281,                  -- thickness; base, full-width top, door head
    models = { white = "mint_ky35_hse1b_new_wall_peach", sage = "mint_ky35_hse1b_new_wall_green", blue = "mint_ky35_hse1b_new_wall_blue" },
}
local P = F.PAINT
P.span = P.over - P.from            -- the whole piece
P.solid = P.plain - P.from          -- its plain stretch
P.doorway = P.open - P.plain        -- its doorway, 1.337 m
P.height = P.top - P.low            -- how high the plain stretch is whole, 2.826 m

-- Covers [a, b] with painted pieces that never go out of [lo, hi]. Returns { { at = , flip = }, ... } (at: the
-- piece's origin along the wall; flip: turned round, its plain stretch at the far end), or nil when they cannot.
function F.paint(a, b, lo, hi)
    lo, hi = lo or -huge, hi or huge
    local out, t, guard = {}, a, 0
    while t < b - 0.004 do
        guard = guard + 1
        if guard > 60 then return nil end
        local best, reach = nil, t
        -- As it comes: plain stretch first, the rest beyond.
        local s = min(t, hi - P.span)
        if s >= lo - 1e-6 and s + P.solid > reach + 1e-6 and s <= t + 1e-6 then
            best, reach = { at = s - P.from, flip = false }, s + P.solid
        end
        -- Turned round: the plain stretch ends the piece, the rest lies before it.
        local e = min(t + P.solid, hi)
        if e - P.span >= lo - 1e-6 and e > reach + 1e-6 then
            best, reach = { at = e + P.from, flip = true }, e
        end
        if not best or reach < t + 0.01 then return nil end
        out[#out + 1] = best
        t = reach
    end
    return out
end

-- Slabs that stand or lie: the model's box (lo, hi: x, y, z), the way it is long ("x" or "y"), the side to show.
F.SLABS = {
    travertine = { model = "prop_am_bk04_marble_11a_1m3x3m00", along = "y", lo = { 0, 0, 0 }, hi = { 0.02, 1.25, 2.95 } },
    marble = { model = "prop_am_bk04_marble_05a_1m517x3", along = "y", lo = { 0, 0, 0 }, hi = { 0.021, 1.517, 2.95 } },
    granite = { model = "prop_am_bk04_stonepanel_02a_1_3x3_2m", along = "x", lo = { -0.625, -0.02, -1.575 }, hi = { 0.625, 0.002, 1.575 } },
    oak = { model = "prop_am_bk04_wood_01a", along = "x", lo = { -1.25, -0.006, 0 }, hi = { 0, 0.02, 2.95 } },
}

-- What a home may be given. `walls`: paint = colour of vcl_windows' SKIN ; slab = of F.SLABS ; back = the same, for the wall facing
-- the door only. `color` is the look on a plan (VCL Studio): an average, not the game's own texture.
F.WALLS = {
    { id = "white", name = "White paint", paint = "white", color = "#e9e4dc" },
    { id = "sage", name = "Green paint", paint = "sage", color = "#4e7f62" },
    { id = "blue", name = "Teal paint", paint = "blue", color = "#35605c" },
    { id = "terracotta", name = "Terracotta paint", paint = "terracotta", color = "#a8695a" },
    { id = "sand", name = "Sand paint", paint = "sand", color = "#b8935f" },
    { id = "white_stone", name = "White, stone feature wall", paint = "white", back = "travertine", color = "#e4dccf" },
    { id = "white_oak", name = "White, black oak feature wall", paint = "white", back = "oak", color = "#ddd6cc" },
    { id = "white_granite", name = "White, granite feature wall", paint = "white", back = "granite", color = "#d9d6d2" },
    { id = "stone", name = "Travertine all round", slab = "travertine", color = "#d8cdba" },
}
F.FLOORS = {
    { id = "oak", name = "Black oak", slab = "oak", color = "#3b2f29" },
    { id = "travertine", name = "Travertine", slab = "travertine", color = "#d8cdba" },
    { id = "marble", name = "Pale marble", slab = "marble", color = "#dedad3" },
    { id = "granite", name = "Dark granite", slab = "granite", color = "#4a4a4c" },
    { id = "concrete", name = "Dark concrete", color = "#34353a" },
}
F.CEILINGS = {
    { id = "white", name = "White", paint = "white", color = "#efece6" },
    { id = "dark", name = "Dark", color = "#2f2e2d" },
}
-- The ceiling lights, each seen lit in game (26 Dec 2026). The game's picture is cold at night: a pale colour looks
-- blue, hence the ambers below. drop: how far under the ceiling the origin hangs; under 0 the rod starts inside the
-- ceiling, so that the light stays above 2.1 m and nobody walks into it. space: what it wants free around it.
F.LAMPS = {
    globes = { model = "prop_am_light_chandelier_semiflush_14a", drop = -0.35, lift = 0.995, space = 0.75, day = 5 },
    deco = { model = "prop_am_light_chandelier_semiflush_03a", drop = -0.2, lift = 0.844, space = 0.7, day = 5 },
    bowl = { model = "prop_am_light_pendant_bowl_01a", drop = 0, lift = 0.635, space = 0.6 },
    orb = { model = "prop_am_light_pendant_orb_01b", drop = -0.15, lift = 0.821, space = 0.5, day = 100 },
    strip = { model = "prop_am_light_track_strip_01a", drop = -0.25, lift = 0.642, space = 0.6 },
    spot = { model = "prop_am_light_ceiling_recessed_02a", drop = 0, lift = 0.007, space = 0.45, day = 100 },
    flat = { model = "prop_am_light_flush_bowl_04a", drop = 0, lift = 0.096, space = 0.3 },
}
-- A light style: main = the light to look at in a living room, room = the one of a bedroom, spot = the downlights
-- between them, small = a bathroom, a corridor ({ lamp, intensity }, see vcl_lighting for where they go). A style
-- without main has downlights only. lamp, drop, lift, intensity: what a list of styles shows (VCL Studio).
-- The orb is a bare bulb in clear glass: the eye of the game settles on it and the room stays dark, even 25 times stronger (compared
-- with the globes in the same room at night, 27 Dec 2026). No style hangs it any more.
F.LIGHTS = {
    { id = "warm", name = "Warm evening", main = { "globes", 190 }, room = { "bowl", 150 }, spot = { "spot", 200 }, small = { "flat", 420 }, rgb = { 255, 172, 98 }, color = "#ffd6aa" },
    { id = "neutral", name = "Modern neutral", main = { "globes", 230 }, room = { "bowl", 190 }, spot = { "spot", 240 }, small = { "flat", 480 }, rgb = { 255, 203, 146 }, color = "#fff0dc" },
    { id = "modern", name = "Track strips", main = { "strip", 200 }, room = { "strip", 150 }, spot = { "spot", 200 }, small = { "flat", 440 }, rgb = { 255, 196, 134 }, color = "#ffecd6" },
    { id = "luxury", name = "Luxury hotel", main = { "deco", 240 }, room = { "bowl", 150 }, spot = { "spot", 200 }, small = { "flat", 440 }, rgb = { 255, 188, 122 }, color = "#ffdcb4" },
    { id = "miami", name = "Miami day", main = { "globes", 260 }, room = { "bowl", 210 }, spot = { "spot", 300 }, small = { "flat", 560 }, rgb = { 255, 214, 165 }, color = "#fff4e2" },
    { id = "cozy", name = "Cozy", main = { "bowl", 220 }, room = { "bowl", 170 }, spot = { "spot", 230 }, small = { "flat", 380 }, rgb = { 255, 158, 82 }, color = "#ffc890" },
    { id = "minimal", name = "Downlights only", room = { "spot", 350 }, spot = { "spot", 350 }, small = { "spot", 350 }, rgb = { 255, 196, 134 }, color = "#ffeeda" },
    { id = "evening", name = "Night", main = { "globes", 50 }, room = { "bowl", 45 }, spot = { "spot", 40 }, small = { "flat", 150 }, rgb = { 255, 160, 80 }, color = "#ffbe82" },
    { id = "off", name = "Off (your own lamps only)", main = { "globes", 0 }, room = { "bowl", 0 }, spot = { "spot", 0 }, small = { "flat", 0 }, rgb = { 255, 200, 140 }, color = "#3a3530" },
}
for _, l in ipairs(F.LIGHTS) do
    local role = l.main or l.spot
    local m = F.LAMPS[role[1]]
    l.lamp, l.drop, l.lift, l.intensity = m.model, m.drop, m.lift, role[2]
end

-- The boards of the trim, 3 m long and 12 cm high, stood on their edge along the walls: the longest thin ones of the
-- game that need no turning over. Seen in game on 26 Dec 2026: dark varnished wood.
F.BOARDS = {
    wood = { model = "prop_am_tilable_wood_02a", along = "y", lo = { -0.036, -1.5, 0 }, hi = { 0, 1.5, 0.119 }, seen = true },
}
-- foot: the board at the foot of the walls ; top: the one under the ceiling. "none" is never written down: it is the
-- same as no trim at all. The colours are the ones seen in game.
F.TRIMS = {
    { id = "none", name = "None" },
    { id = "wood", name = "Wood skirting", foot = "wood", color = "#5b3a26", seen = true },
    { id = "wood_cornice", name = "Wood skirting and cornice", foot = "wood", top = "wood", color = "#5b3a26", seen = true },
}

-- Partitions of a finished room, after the site panels "a".."g" of vcl_architect. `paint`: painted pieces, with their
-- own doorway where the wall has an opening. `leaves`: panels standing back to back, from the longest to the
-- shortest; one leaf only when the model is good on both sides (`both`). `face`: the side to show is y+ (1) or y- (-1).
-- `core`: these pieces do not stop a person, or only here and there (rays and a walk in game, 26 Dec 2026): panels that
-- are not drawn stand inside the wall and do.
F.PARTITIONS = {
    { letter = "h", name = "White paint", paint = "white", color = "#e9e4dc", core = true },
    { letter = "i", name = "Travertine", color = "#d8cdba", core = true, leaves = {
        { w = 1.25, slab = "travertine" } } },
    { letter = "j", name = "Black oak", color = "#3b2f29", core = true, leaves = { { w = 1.25, slab = "oak" } } },
    { letter = "k", name = "White slats", color = "#ecebe6", leaves = {
        { w = 2.6, slab = { model = "mint_wall_slats_01l", along = "x", lo = { -1.3, -0.023, -1.5 }, hi = { 1.3, 0.004, 1.5 } } },
        { w = 2.002, slab = { model = "mint_wall_slats_01b", along = "x", lo = { -1.001, -0.028, -1.436 }, hi = { 1.001, 0.004, 1.436 } } } } },
    { letter = "l", name = "Glass", color = "#bfd8de", both = true, leaves = {
        { w = 3.0, slab = { model = "glass_frag_bk04_apt_3m_2m95", along = "x", lo = { -1.5, -0.05, 0 }, hi = { 1.5, 0.05, 2.95 } } },
        { w = 1.55, slab = { model = "glass_frag_bk04_apt_1m55_2m95", along = "x", lo = { -0.775, -0.05, 0 }, hi = { 0.775, 0.05, 2.95 } } },
        { w = 1.0, slab = { model = "glass_frag_bk04_apt_1m_2m95", along = "x", lo = { -0.5, -0.05, 0 }, hi = { 0.5, 0.05, 2.95 } } } } },
    { letter = "m", name = "Dark granite", color = "#4a4a4c", core = true, leaves = { { w = 1.25, slab = "granite" } } },
}
F.CORES = { { w = 3, model = "prefab_am_wall_partition_02a" }, { w = 1.5, model = "prefab_am_wall_partition_01b" }, { w = 1, model = "glass_frag_bk04_apt_1m_2m95" } }
-- The dark frame put round an opening of these partitions, by width of the opening ; F.FRAMES_WIDE: from outside to outside.
F.FRAMES = {
    { from = 1.05, to = 1.35, model = "mint_bk04_penthouse_doorframe_01a", y = 0.083 },
    { from = 1.55, to = 1.9, model = "mint_bk04_penthouse_doorframe_03a", y = 0 },
}
F.FRAMES_WIDE = { 1.234, 1.742 }
-- What closes the wall above a leaf that does not reach the ceiling, and beside it in a painted doorway (vcl_inner_doors
-- says where). `laid`: a standing slab laid on its side, its height along the wall ; the slabs of one family share their
-- textures (read from the models), so a lintel looks like its wall. n: where the origin of the skin that looks to the left
-- of the wall stands beside its line: its face is then behind the one of the wall, which hides its ends. ups: how high the
-- pieces stand above the leaf. Without `laid`, one piece good for both sides. Measures as in F.SLABS. NOT seen in game yet.
F.LINTELS = {
    i = { laid = true, n = -0.009, ups = { 0, 0.2 }, slab = { model = "prop_am_bk04_marble_09a_0m53x3m", along = "y", lo = { 0, 0, 0 }, hi = { 0.02, 0.53, 2.95 } } },
    j = { laid = true, n = -0.003, ups = { 0 }, slab = { model = "prop_am_bk04_wood_02a", along = "x", lo = { -0.728, -0.006, 0 }, hi = { 0, 0.02, 2.95 } } },
    k = { n = 0.012, ups = { 0, 0.125 }, slab = { model = "mint_wall_slats_01f", along = "x", lo = { -1.001, -0.028, -0.25 }, hi = { 1.001, 0.004, 0.25 } } },
    m = { laid = true, n = 0.0115, ups = { 0 }, slab = { model = "prop_am_bk04_stonepanel_07a_0699x3m", along = "x", lo = { -0.35, -0.02, -1.475 }, hi = { 0.35, 0.005, 1.475 } } },
}
F.TRANSOMS = { { w = 1.1, h = 0.6, model = "glass_frag_bk04_apt_1m1_m6" }, { w = 1.25, h = 0.65, model = "glass_frag_bk04_apt_1m25_m65" }, { w = 1.45, h = 0.65, model = "glass_frag_bk04_apt_1m45_m65" }, { w = 1.55, h = 0.65, model = "glass_frag_bk04_apt_1m55_m65" } }
F.SHEET = { model = "prop_am_drywall_sheet_01a", lo = { -0.611, -1.22, 0 }, hi = { 0.611, 1.22, 0.018 } }      -- above a door between site panels
F.JAMB = F.LINTELS.i.slab           -- stands on both sides of a leaf in a painted doorway, inside the wall
function F.partition(letter)
    for _, p in ipairs(F.PARTITIONS) do if p.letter == letter then return p end end
    return nil
end

F.HEIGHT = 2.78         -- under the ceiling of a finished room: the painted pieces are whole up to 2.82 m
-- The parts every finished home has. The trim is apart: what counts on these four (works, their saves) does not know it.
F.KINDS = { "walls", "floor", "ceiling", "light" }
local LISTS = { walls = F.WALLS, floor = F.FLOORS, ceiling = F.CEILINGS, light = F.LIGHTS, trim = F.TRIMS }
F.LISTS = LISTS

-- Whole looks, one step for the player.
F.LOOKS = {
    { id = "modern", name = "Modern", finish = { walls = "white", floor = "oak", ceiling = "white", light = "warm" } },
    { id = "coastal", name = "Coastal", finish = { walls = "white_stone", floor = "travertine", ceiling = "white", light = "neutral" } },
    { id = "luxury", name = "Luxury", finish = { walls = "white_granite", floor = "marble", ceiling = "white", light = "luxury" } },
    { id = "night", name = "Night club", finish = { walls = "white_oak", floor = "granite", ceiling = "dark", light = "evening" } },
}
F.DEFAULT = F.LOOKS[1].finish       -- what a new home gets

function F.get(kind, id)
    for _, r in ipairs(LISTS[kind] or {}) do if r.id == id then return r end end
    return nil
end

-- A finish with only the parts this version knows, or nil when nothing is left of it.
function F.clean(f)
    if type(f) ~= "table" then return nil end
    local out, any = {}, false
    for _, k in ipairs(F.KINDS) do
        if type(f[k]) == "string" and F.get(k, f[k]) then
            out[k] = f[k]
            any = true
        end
    end
    -- The openings of its outer walls (vcl_windows), a text of its own.
    out.windows = Windows.clean(f.windows)
    if not any and out.windows == nil then return nil end
    if type(f.trim) == "string" and f.trim ~= "none" and F.get("trim", f.trim) then out.trim = f.trim end
    return out
end

-- For a menu: the finish of a home with its trim said even when it has none, and the parts to offer. The trim needs
-- finished walls to stand against.
function F.shown(f)
    local now, kinds = {}, {}
    for k, v in pairs(F.clean(f) or {}) do now[k] = v end
    for i, k in ipairs(F.KINDS) do kinds[i] = k end
    if now.walls or now.windows then kinds[#kinds + 1] = "trim" end
    now.trim = now.trim or "none"
    return now, kinds
end

-- "white,oak,white,warm"; "-" for a part left as it was; the windows, when there are some, after a fourth comma; the
-- trim, when there is one, after a fifth ("white,oak,white,warm,,wood" without windows). nil <-> no finish.
function F.text(f)
    f = F.clean(f)
    if not f then return nil end
    local t = {}
    for i, k in ipairs(F.KINDS) do t[i] = f[k] or "-" end
    t[#t + 1] = f.windows or f.trim and "" or nil
    t[#t + 1] = f.trim
    return table.concat(t, ",")
end
function F.parse(text)
    if type(text) ~= "string" or #text > 240 then return nil end
    local a, b, c, d, rest = string.match(text, "^([%w_%-]+),([%w_%-]+),([%w_%-]+),([%w_%-]+)(.*)$")
    if not a or rest ~= "" and string.sub(rest, 1, 1) ~= "," then return nil end
    local windows, trim = string.match(rest, "^,([^,]*),([%w_]+)$")
    return F.clean({ walls = a, floor = b, ceiling = c, light = d, windows = windows or string.sub(rest, 2), trim = trim })
end

-- How far the origin of a model is above its lowest point, for the models of this module (0 for any other).
local LIFTS = nil
function F.lift(model)
    if not LIFTS then
        LIFTS = {}
        for _, m in pairs(P.models) do LIFTS[m] = -P.low end
        for _, m in pairs(Windows.SKIN.models) do LIFTS[m] = Windows.SKIN.tall end
        for _, m in pairs(F.LAMPS) do LIFTS[m.model] = m.lift end
        for _, m in pairs(F.SLABS) do LIFTS[m.model] = -m.lo[3] end
        for _, q in ipairs(F.PARTITIONS) do
            for _, l in ipairs(q.leaves or {}) do if type(l.slab) == "table" then LIFTS[l.slab.model] = -l.slab.lo[3] end end
        end
        for _, q in pairs(F.LINTELS) do LIFTS[q.slab.model] = -q.slab.lo[3] end
    end
    return LIFTS[model] or 0
end

-- How high the room is: a finished room is a little lower than a bare one.
function F.height(f, bare)
    f = F.clean(f)
    if f and (f.walls or f.ceiling or f.windows) then return F.HEIGHT end
    return bare
end

return F
