-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL television: the TVs a player puts in his home turn on. Near one, E turns it on or off and G changes the channel
-- (held, G turns it off); from a seat that faces it, G alone does both.
--
--   Tv.glass(model)       where the glass of a TV is, measured on its shape (local files, read only)
--   Tv.new(o)             the TVs of the home the player is in: step(dt) every tick, draw(D) in the frame of the screen
--   Tv.source(app)        the TVs of that home, from VCL's own modules
--   the game itself       vcl_tv_port
--
-- A picture is made in one of several ways, the first the game accepts (Tv.METHODS, one line in the log for each):
--   "movie"   a film of the game on the TV. Names and arguments are not known: OFF (Tv.TRY.movie), for a supervised try.
--   "glass"   what we draw lands on the glass, as on the phone (seen in game there). Only when the model has a target.
--   "screen"  a lit screen of the game (le_screen_*) stands on the glass. They are all 24 inches wide or made for the old
--             TV 07: on the other models it is enlarged. OFF (Tv.TRY.screen): seen in game on 27 Dec 2026, they come nearly black.
--   "photo"   pictures of the game (its own files, none shipped) laid over the glass on the player's screen, in upright strips
--             that follow the slope of the glass, slowly moving, cut or faded from one to the next, with a banner of ours.
--   "drawn"   the same with coloured rectangles, for a game or a VISE that gives no picture.
--             Both are cut where a wall or his body is in front.
--   "light"   none of these: the light and the sound alone.
-- Which TV is on, and its channel, are kept until the script stops ; nothing plays once the player has left the home.
--
-- Metres, z up, radians, as vcl_geometry. A TV looks along its own -Y. Pure: no game call. Common subset of Luau and
-- Lua 5.1. Tested outside the game.

local G = require("vcl_geometry")

local Tv = {}
Tv.__index = Tv

Tv.METHODS = { "movie", "glass", "screen", "photo", "drawn", "light" }
Tv.TRY = { movie = false, glass = true, screen = false, photo = true, drawn = true, light = true }
Tv.REACH = 1.9          -- metres to the nearest point of the TV, on the floor
Tv.SEAT_REACH = 8       -- from a seat
Tv.CONE = 1.0           -- radians: what is further aside is not what he looks at
Tv.SCAN = 0.15          -- seconds between two looks around
Tv.CHECK = 0.25         -- seconds between two looks at the TVs that play
Tv.HOLD = 0.7           -- seconds G is held to turn it off
Tv.HINT = 5             -- seconds the line stays for somebody who sits
Tv.MAX = 3              -- TVs that play at once, the nearest ones
Tv.FAR = 16             -- metres: a drawn picture is not drawn beyond
Tv.PIECES = 70          -- rectangles of a drawn picture in one frame, twice that where something hides a part (the game shows
                        -- 400 for all scripts)
Tv.SPRITES = 58         -- pictures, rectangles and letters of a "photo" in one frame, all counted
Tv.STRIPS = 50          -- upright strips of the glass at most: the steeper it is seen, the more, so that its edges show no steps
Tv.STEP = 2             -- points of 1080 between two of them along the edges ; the strips get what the other things leave
Tv.BODY = 10            -- he adds as many where he stands before it
Tv.FLAT = 0.18          -- slope of its edges on the screen above which nothing is written on it: letters would climb one by one
Tv.SHOT = 6.5           -- seconds a picture stays, when its channel says nothing
Tv.FADE = 0.8           -- seconds two pictures overlap ; every other change is a cut
Tv.AHEAD = 2.5          -- seconds before the end that the next picture is asked for
Tv.WARM = 0.45          -- seconds a TV takes to light up: a white line that opens
Tv.GAP = 0.004          -- metres between the glass and what is put on it
Tv.PAUSES = { 5, 15, 60 }
Tv.TEXT = { on = "E   Turn on the TV", off = "E   Turn off the TV", next = "G   Next channel", seat_on = "G   Turn on the TV",
    seat_next = "G   Next channel, hold to turn off", broken = "The TV does not work" }

local floor, abs, sqrt, max, min = math.floor, math.abs, math.sqrt, math.max, math.min

-- The glass of each model, in millimetres: left, right, bottom, top, then how far in front (-Y) its bottom and its top are.
-- "old": the bulging glass of the TV 07, whose own screens (le_screen_b_tv_07a_*) have their origin at that point: the
-- grid of their shape is the grid of the glass, point for point.
local GLASS = {
    ["01a"] = { -282, 282, 102, 418, -19, -19 }, ["01b"] = { -285, 280, -184, 133, -96, -96 },
    ["02a"] = { -376, 376, 93, 517, -16, -16 }, ["02b"] = { -376, 376, -720, -303, -104, -178 },
    ["02c"] = { -376, 376, -206, 218, -95, -95 }, ["02d"] = { -372, 382, -258, 159, -243, -317 },
    ["03a"] = { -484, 484, 103, 648, -25, -25 }, ["03b"] = { -484, 484, -274, 271, -101, -101 },
    ["04a"] = { -616, 616, 74, 765, -32, -32 }, ["04b"] = { -616, 616, -342, 349, -106, -106 },
    ["05a"] = { -1119, 1119, -634, 634, -162, -162 }, ["06a"] = { -277, 277, 121, 538, -249, -249 },
    ["06b"] = { -434, 434, 106, 599, -214, -214 }, ["07a"] = { -200, 92, 78, 318, -165, -165, old = { -54, -179, 195 } },
    ["08a"] = { -392, 392, -233, 204, -247, -324 }, ["08b"] = { -392, 392, -233, 204, -248, -325 },
    ["09a"] = { -379, 379, -722, -303, -110, -185 }, ["10a"] = { -852, 852, 92, 1051, -15, -15 },
    ["11a"] = { -1471, 1471, -826, 831, -165, -165 },
}
local known = {}
function Tv.glass(model)
    if type(model) ~= "string" then return nil end
    if known[model] == nil then
        local r = GLASS[model:match("^prop_am_tv_(%d%d%l)$") or ""]
        if r then
            local k = {}
            for i = 1, 6 do k[i] = r[i] / 1000 end
            known[model] = { x1 = k[1], x2 = k[2], z1 = k[3], z2 = k[4], y1 = k[5], y2 = k[6],
                old = r.old and { r.old[1] / 1000, r.old[2] / 1000, r.old[3] / 1000 } or nil }
        else
            known[model] = false
        end
    end
    return known[model] or nil
end

-- The glass of a TV that stands somewhere (p: x, y, z, h): its middle c, its axes r (to the right of who looks at it), u
-- (up) and n (towards him), its width w and height t.
function Tv.place(p, g)
    local cs, sn = math.cos(p.h), math.sin(p.h)
    local function world(x, y, z) return { p.x + x * cs - y * sn, p.y + x * sn + y * cs, p.z + z } end
    local function turn(x, y, z) return { x * cs - y * sn, x * sn + y * cs, z } end
    local dy, dz = g.y2 - g.y1, g.z2 - g.z1
    local t = sqrt(dy * dy + dz * dz)
    dy, dz = dy / t, dz / t
    local out = { c = world((g.x1 + g.x2) / 2, (g.y1 + g.y2) / 2, (g.z1 + g.z2) / 2), r = turn(1, 0, 0), u = turn(0, dy, dz),
        n = turn(0, -dz, dy), w = g.x2 - g.x1, t = t, h = p.h, pitch = math.atan2(dz, dy) }
    if g.old then out.old = world(g.old[1], g.old[2], g.old[3]) end
    return out
end
local function add(a, b, k) return { a[1] + b[1] * k, a[2] + b[2] * k, a[3] + b[3] * k } end

-- The channels ---------------------------------------------------------------------------------------------------------
-- Screens of the game. All those of 16 by 9 have the same shape: flat, 0.532 x 0.298 m, 1 cm under their origin, seen from
-- their +Z side (the way their triangles turn, and the bulge of the old ones, agree). What each shows is only known by its
-- name. sound: one of ours (core/vcl_assets/tv-*.wav).
Tv.WIDE = {
    { model = "le_screen_tv_16x9_oled_01a", sound = "talk" }, { model = "le_screen_tv_16x9_oled_02a", sound = "music" },
    { model = "le_screen_tv_16x9_oled_03a", sound = "talk" }, { model = "le_screen_b_boardwalk_hotel_tv_16x9_01a", sound = "music" },
    { model = "le_screen_b_str_big_house_tv_16x9_01a", sound = "talk" }, { model = "le_screen_b_gym_zenith_tv_16x9_01a", sound = "crowd" },
    { model = "le_screen_videogame_tv_16x9_01a", sound = "music" }, { model = "le_screen_tv_16x9_01a", sound = "talk" },
}
Tv.OLD = {
    { model = "le_screen_b_tv_07a_static", sound = "static" }, { model = "le_screen_b_tv_07a_dvd", sound = "music" },
    { model = "le_screen_b_tv_07a_no_signal" },
}
Tv.SCREEN = { w = 0.532, t = 0.298, under = 0.01, near = 0.08 }        -- near: closer than this to its own size, it is not enlarged

-- Our own pictures: rectangles put(u1, v1, u2, v2, r, g, b), from 0 to 1, left to right and top to bottom, the last on top.
local function dice(i)
    local s = math.sin(i * 127.1 + 311.7) * 43758.5453
    return s - floor(s)
end
local function wave(t, every) return 0.5 + 0.5 * math.sin(t * 2 * math.pi / every) end
Tv.DRAWN = {
    { name = "news", sound = "talk", light = { 120, 165, 255 }, paint = function(put, t)
        put(0, 0, 1, 1, 18, 40, 96)
        local x = (t * 0.05) % 1
        put(x * 0.8, 0, x * 0.8 + 0.2, 0.74, 26, 58, 130)
        put(0.06, 0.12, 0.36, 0.52, 40, 120, 190)                       -- the picture beside the speaker
        put(0.06, 0.38, 0.36, 0.52, 30, 90, 60)
        put(0.10 + 0.14 * wave(t, 5), 0.30, 0.18 + 0.14 * wave(t, 5), 0.42, 235, 200, 90)
        local nod = 0.01 * math.sin(t * 3)
        put(0.54, 0.44, 0.82, 0.76, 52, 52, 66)
        put(0.655, 0.44, 0.705, 0.70, 235, 235, 240)
        put(0.61, 0.18 + nod, 0.75, 0.46 + nod, 214, 160, 124)
        put(0.60, 0.13 + nod, 0.76, 0.24 + nod, 58, 38, 28)
        put(0.655, 0.385 + nod, 0.705, 0.395 + nod + 0.03 * dice(floor(t * 8)), 120, 40, 40)
        put(0, 0.76, 1, 0.88, 200, 24, 44)
        put(0.04, 0.80, 0.42, 0.84, 255, 255, 255)
        put(0, 0.88, 1, 1, 240, 240, 245)
        for i = 0, 3 do
            local a = (i * 0.3 - t * 0.12) % 1.2 - 0.2
            put(max(0, a), 0.92, min(1, a + 0.12 + 0.12 * dice(i)), 0.96, 40, 40, 60)
        end
    end },
    { name = "sunset", sound = "music", light = { 255, 140, 90 }, paint = function(put, t)
        for i, c in ipairs({ { 70, 30, 110 }, { 150, 44, 120 }, { 226, 84, 100 }, { 255, 150, 84 } }) do
            put(0, (i - 1) * 0.15, 1, i * 0.15 + 0.01, c[1], c[2], c[3])
        end
        local y = 0.26 + 0.12 * wave(t, 40)
        put(0.44, y, 0.60, y + 0.26, 255, 226, 120)
        put(0.41, y + 0.05, 0.63, y + 0.21, 255, 226, 120)
        put(0, 0.60, 1, 0.84, 30, 70, 120)
        for i = 0, 4 do
            local w = 0.05 + 0.1 * wave(t + i * 1.7, 2.6)
            put(0.52 - w, 0.62 + i * 0.045, 0.52 + w, 0.635 + i * 0.045, 255, 190, 120)
        end
        put(0, 0.84, 1, 1, 196, 150, 100)
        local s = 0.01 * math.sin(t * 1.3)
        put(0.13, 0.34, 0.155, 0.92, 26, 16, 26)
        put(0.02 + s, 0.29, 0.27 + s, 0.34, 26, 16, 26)
        put(0.05 + s, 0.34, 0.10 + s, 0.42, 26, 16, 26)
        put(0.19 + s, 0.34, 0.24 + s, 0.42, 26, 16, 26)
    end },
    { name = "match", sound = "crowd", light = { 130, 230, 140 }, paint = function(put, t)
        put(0, 0, 1, 1, 40, 128, 56)
        for i = 0, 2 do
            local a = (i / 3 - t * 0.03) % 1
            put(a, 0.14, min(1, a + 1 / 6), 1, 48, 146, 64)
        end
        put(0, 0, 1, 0.14, 70, 70, 92)
        local mid = (0.5 - t * 0.03) % 1
        put(mid, 0.14, min(1, mid + 0.008), 1, 230, 240, 230)
        local x = 0.5 + 0.32 * math.sin(t * 0.8) + 0.06 * math.sin(t * 2.3)
        for i = 1, 6 do
            local red = i % 2 == 0
            local px = min(0.95, max(0.02, x + 0.3 * (dice(i) - 0.5) + 0.10 * math.sin(t * (0.6 + 0.2 * i) + i)))
            local py = 0.22 + 0.11 * i + 0.03 * math.sin(t * 1.7 + i * 2)
            put(px, py, px + 0.024, py + 0.10, red and 220 or 240, red and 44 or 240, red and 50 or 250)
        end
        put(x, 0.60 + 0.12 * math.sin(t * 1.9), x + 0.014, 0.625 + 0.12 * math.sin(t * 1.9), 255, 255, 255)
        put(0.05, 0.04, 0.30, 0.11, 20, 20, 30)
        put(0.06, 0.05, 0.10, 0.10, 220, 44, 50)
        put(0.25, 0.05, 0.29, 0.10, 240, 240, 250)
    end },
    { name = "race", sound = "music", light = { 200, 120, 255 }, paint = function(put, t)
        put(0, 0, 1, 0.46, 26, 14, 60)
        for i = 0, 5 do
            local h = 0.12 + 0.24 * dice(i + 3)
            local a = (i / 6 - t * 0.02) % 1
            put(a, 0.46 - h, min(1, a + 0.12), 0.46, 70, 26, 110)
        end
        put(0, 0.46, 1, 1, 36, 20, 60)
        for i = 0, 3 do
            local w = 0.10 + 0.13 * i
            put(0.5 - w, 0.46 + i * 0.135, 0.5 + w, 0.60 + i * 0.135, 60, 60, 76)
        end
        for i = 0, 2 do
            local k = ((i / 3 + t * 0.9) % 1) ^ 2
            put(0.5 - 0.004 - 0.012 * k, 0.47 + 0.46 * k, 0.5 + 0.004 + 0.012 * k, 0.49 + 0.51 * k, 255, 240, 140)
        end
        local x = 0.5 + 0.17 * math.sin(t * 0.9)
        put(x - 0.09, 0.74, x + 0.09, 0.90, 255, 50, 150)
        put(x - 0.06, 0.68, x + 0.06, 0.76, 30, 200, 220)
        put(x - 0.08, 0.82, x - 0.04, 0.86, 255, 230, 200)
        put(x + 0.04, 0.82, x + 0.08, 0.86, 255, 230, 200)
    end },
    { name = "static", sound = "static", light = { 190, 200, 220 }, flicker = 1, paint = function(put, t)
        local k = floor(t * 15) * 61
        put(0, 0, 1, 1, 96, 98, 104)
        for i = 1, 26 do
            local u, v, c = dice(k + i), dice(k + i + 400), floor(40 + 200 * dice(k + i + 800))
            put(u * 0.92, v * 0.95, min(1, u * 0.92 + 0.05 + 0.25 * dice(k + i + 90)), v * 0.95 + 0.04, c, c, c)
        end
    end },
}
-- Pictures of the game, by name (data/ttdb/ui: a picture's key is the hash of its name, see vcl_tv_port). Seen in game on 27 Dec
-- 2026: sharp photographs without a plain background. None shows the story. a: width over height ; look: "news" has a banner
-- all the time, the others their name now and then.
local function card(names)
    local out = {}
    for n in names:gmatch("%S+") do out[#out + 1] = "grid_sml_l_" .. n end
    return out
end
Tv.PHOTO = {
    { name = "news", title = "COAST NEWS", look = "news", sound = "talk", light = { 150, 180, 255 }, a = 2, bar = { 200, 24, 44 }, every = 6, pictures = card(
        "photo_vc_sign photo_aqua_stadium photo_sera_spacelaunch_01 photo_office_tower_keylento photo_beached_cargo photo_big_sugar_03"
        .. " photo_blimp_station photo_radar_dome photo_sera_vc_monument photo_paper_mill") },
    { name = "sport", title = "SPORT", sound = "crowd", light = { 150, 225, 150 }, a = 2, bar = { 20, 120, 60 }, every = 5, pictures = card(
        "ac_sports_basketball ac_racing_gr ac_sports_golf_leaf_links ac_stunt_bj ac_sports_pool ac_racing_mud ac_sports_fishing ac_racing_vc"
        .. " ac_stunt_kf ac_racechal_bmx") },
    { name = "motors", title = "MOTORS", sound = "music", light = { 255, 200, 150 }, a = 2, bar = { 220, 110, 20 }, every = 5, pictures = card(
        "veh_cars_super veh_cars_muscle veh_cars_coupe veh_cars_unique_lowrider veh_cars_offroad veh_cars_sport_coupe veh_cars_unique_hotrod"
        .. " veh_cars_suv") },
    { name = "travel", title = "SKY VIEW", sound = "music", light = { 130, 200, 255 }, a = 2, bar = { 20, 110, 180 }, every = 8, pictures = card(
        "race_drone_vice_beach race_drone_capri race_drone_hamlet race_drone_port_gellhorn race_drone_balsero race_drone_ambrosia"
        .. " race_drone_waning_sands race_drone_moreau") },
    { name = "wild", title = "WILDLIFE", sound = "talk", light = { 170, 220, 140 }, a = 2, bar = { 70, 120, 40 }, every = 7, pictures = card(
        "anml_flamingo_american anml_alligator_american anml_manatee_florida anml_panther_florida anml_eagle_bald anml_dolphin_bottlenose"
        .. " anml_turtle_greensea anml_pelican_easternbrown") },
    { name = "weather", title = "WEATHER", look = "news", sound = "talk", light = { 160, 200, 255 }, a = 1, bar = { 24, 80, 170 }, every = 8,
        pictures = { "weather_bg_sun_clouds", "weather_bg_storm", "weather_bg_hurricane" } },
    { name = "music", title = "MUSIC", sound = "music", light = { 220, 130, 255 }, a = 1, bar = { 130, 30, 160 }, every = 6, pictures = {
        "radio_vice_city_fm", "radio_flash_fm", "radio_v_rock", "radio_la_ola", "radio_wktt" } },
}
-- The picture of a moment: which one of the channel (counted from its first), how far into it (0 to 1), and how much of the
-- next one lies over it.
function Tv.shot(row, t)
    local every = row.every or Tv.SHOT
    local k = floor(t / every)
    local left = (k + 1) * every - t
    return k, 1 - left / every, k % 2 == 0 and left < Tv.FADE and 1 - left / Tv.FADE or 0, left
end
-- What part of picture k is seen: u1, v1, u2, v2. It moves slowly across it, nearer or farther, and always fills the glass.
-- glass, a: width over height of the glass and of the picture ; f: 0 to 1 along its time, a little under 0 while it fades in.
function Tv.window(k, f, glass, a)
    local d = dice(k + 7)
    local zoom = 1.05 + 0.16 * (d > 0.5 and f or 1 - f)
    local w, h = 1 / zoom, 1 / zoom
    if a > glass then w = w * glass / a else h = h * a / glass end
    local x, y = 0.5 + (dice(k + 21) - 0.5) * 1.1 * (f - 0.5) , 0.5 + (dice(k + 33) - 0.5) * 0.7 * (f - 0.5)
    local u, v = (1 - w) * max(0, min(1, x)), (1 - h) * max(0, min(1, y))
    return u, v, u + w, v + h
end
-- The channels a method has on this TV.
function Tv.channels(method, g)
    if method == "photo" then return Tv.PHOTO end
    if method == "screen" then return g.old and Tv.OLD or Tv.WIDE end
    return Tv.DRAWN
end

-- The light a TV throws in the room at this moment: r, g, b and a strength around 1. The picture is cut every second or two.
function Tv.glow(row, t)
    local c, k = row.light or { 150, 180, 255 }, floor(t / 1.3)
    if row.pictures then
        -- The room changes when the picture does, with a little life in between.
        local n, _, fade = Tv.shot(row, t)
        local function level(i) return 0.7 + 0.45 * dice(i + 60) end
        local mix = 0.45 * dice(n + 50)
        return floor(c[1] + (255 - c[1]) * mix), floor(c[2] + (255 - c[2]) * mix), floor(c[3] + (255 - c[3]) * mix),
            level(n) + (level(n + 1) - level(n)) * fade + 0.05 * math.sin(t * 5) * dice(floor(t * 2))
    end
    local cut = 0.6 + 0.6 * dice(k)
    if row.flicker then cut = 0.7 + 0.5 * dice(floor(t * 12)) end
    local mix = 0.35 * dice(k + 50)
    return floor(c[1] + (255 - c[1]) * mix), floor(c[2] + (255 - c[2]) * mix), floor(c[3] + (255 - c[3]) * mix), cut
end

-- The television ----------------------------------------------------------------------------------------------------------
-- o.port       the game (vcl_tv_port)
-- o.home()     -> the id of the home the player is in, or nil
-- o.pieces()   -> its TVs: { id, uid, model, x, y, z, h, e (the object) }
-- o.busy()     -> a menu, the edit mode, the tablet or a passage has the player: no key, nothing drawn over it
-- o.taken()    -> E belongs to something else (a door, a work, somebody to talk to)
-- o.rival(x, y, z, h) -> how much something else wants the E (metres + half the angle, as here), or nil
-- o.seated()   -> he sits or lies
-- o.broken(id) -> the TV of this home is out of order
-- o.hint(text or nil, second line or nil, x, y, z), o.log(line)
function Tv.new(o)
    return setmetatable({ o = o, port = o.port, log = o.log or function() end, clock = 0, on = {}, shows = {}, no = {}, bad = {},
        said = {}, owed = {}, pics = {}, lost = {}, scan_at = 0, check_at = 0, errors = 0, pause_until = 0, hint_until = 0, best = nil }, Tv)
end

function Tv:_say(key, line)
    if self.said[key] == line then return end
    self.said[key] = line
    pcall(self.log, "VCL|TV|" .. line)
end
local function key_of(p) return tostring(p.id) .. "/" .. tostring(p.uid) end

function Tv:_hint(text, more, at)
    if self.hinted == text and self.hinted_more == more then return end
    self.hinted, self.hinted_more = text, more
    if self.o.hint then
        if at then self.o.hint(text, more, at[1], at[2], at[3]) else self.o.hint(text, more) end
    end
end

-- Does the E belong to a TV now? (the furniture then leaves it)
function Tv:has_key() return self.best ~= nil and self.best.near == true end

-- Making the picture -------------------------------------------------------------------------------------------------------
-- What the game must do for this method: a table for the port, or nil and why not.
function Tv:_job(show, method, row)
    local g, w = show.g, show.world
    local job = { e = show.piece.e, tv = show.piece.model, model = row.model, w = w.w, t = w.t, h = w.h, pitch = w.pitch, u = w.u }
    if method ~= "screen" then return job end
    local S, k = Tv.SCREEN, 1
    if g.old then
        job.x, job.y, job.z = w.old[1] + w.n[1] * 0.002, w.old[2] + w.n[2] * 0.002, w.old[3] + w.n[3] * 0.002
        return job
    end
    k = min(w.w / S.w, w.t / S.t)
    if abs(k - 1) <= S.near then k = 1 else job.scale = k end
    local at = add(w.c, w.n, Tv.GAP + S.under * k)
    job.x, job.y, job.z = at[1], at[2], at[3]
    return job
end

-- Gives back what a show has of the game. What the game does not take back now is asked again.
function Tv:_drop(show)
    local h, m = show.h, show.method
    show.h, show.ready = nil, false
    if h == nil or h == true then return end
    local ok, done = pcall(self.port.close, m, h)
    if not ok or done == false then self.owed[#self.owed + 1] = { m = m, h = h, n = 0 } end
end
function Tv:_settle()
    for i = #self.owed, 1, -1 do
        local w = self.owed[i]
        w.n = w.n + 1
        local ok, done = pcall(self.port.close, w.m, w.h)
        if ok and done ~= false or w.n > 600 then table.remove(self.owed, i) end
    end
end

-- The channel of a show by this method: the first one from its number on that the game has.
function Tv:_row(show, method)
    local list = Tv.channels(method, show.g)
    for i = 0, #list - 1 do
        local row = list[(show.state.channel - 1 + i) % #list + 1]
        if not (method == "screen" and self.bad[row.model]) and not (method == "photo" and not self:_name(row, 0)) then return row end
    end
    return nil
end

-- Starts the picture by the first way that is left.
function Tv:_start(show)
    self:_drop(show)
    local model = show.piece.model
    for _, m in ipairs(Tv.METHODS) do
        while Tv.TRY[m] and not self.no[model .. "/" .. m] do
            local row = self:_row(show, m)
            local h, why
            if row then h, why = self.port.open(m, self:_job(show, m, row)) else why = "no screen left" end
            if h then
                show.method, show.h, show.row, show.since, show.ready = m, h, row, self.clock, h == true
                show.lit = show.lit or self.clock
                if show.ready then self:_say(model, "SHOW|" .. model .. "|" .. m .. "|" .. tostring(row.name)) end
                return
            end
            self:_refuse(model, m, row, why)
        end
    end
    show.method, show.row, show.ready = "none", Tv.DRAWN[1], false
end
-- A screen the game does not have is one channel less ; anything else, and this way is over for this model.
function Tv:_refuse(model, m, row, why)
    why = tostring(why)
    if m == "screen" and row and (why == "no model" or why == "no object") then
        self.bad[row.model] = true
        return self:_say("bad/" .. row.model, "NO_CHANNEL|" .. row.model .. "|" .. why)
    end
    self.no[model .. "/" .. m] = why
    self:_say(model .. "/" .. m, "METHOD|" .. model .. "|" .. m .. "|refused|" .. why)
end

function Tv:_poll(show, dt)
    if show.h == nil or show.h == true then return end
    local state, why = self.port.poll(show.method, show.h, dt)
    if state == "ok" then
        if not show.ready then
            show.ready = true
            self:_say(show.piece.model, string.format("SHOW|%s|%s|%s|seconds=%.1f", show.piece.model, show.method,
                tostring(show.row.model or show.row.name), self.clock - show.since))
        end
    elseif state ~= "wait" then
        self:_drop(show)
        -- It played and went (the area was streamed out): the same way again, a few times.
        if why == "gone" and (show.lost or 0) < 3 then show.lost = (show.lost or 0) + 1
        else self:_refuse(show.piece.model, show.method, show.row, why) end
        self:_start(show)
    end
end

function Tv:_end(key)
    local show = self.shows[key]
    if not show then return end
    self.shows[key] = nil
    self:_drop(show)
    if self.voice and self.voice.key == key then self:_hush() end
end
function Tv:_hush()
    if self.voice then pcall(self.port.hush, self.voice.id) end
    self.voice = nil
end

-- The TVs that should play, and those that no longer should.
function Tv:_sync(x, y)
    local list = {}
    for _, p in ipairs(self.list or {}) do
        local s = self.on[key_of(p)]
        if s and not (self.o.broken and self.o.broken(p.id)) then list[#list + 1] = { p = p, s = s, d = (p.x - x) ^ 2 + (p.y - y) ^ 2 } end
    end
    table.sort(list, function(a, b) return a.d < b.d end)
    local want = {}
    for i = 1, min(Tv.MAX, #list) do want[key_of(list[i].p)] = list[i] end
    for key, show in pairs(self.shows) do
        local w = want[key]
        local a, b = show.piece, w and w.p
        if not w or a.model ~= b.model or a.e ~= b.e or abs(a.x - b.x) + abs(a.y - b.y) + abs(a.z - b.z) > 0.003 or abs(G.delta(a.h, b.h)) > 0.002 then
            self:_end(key)
        end
    end
    for key, w in pairs(want) do
        if not self.shows[key] then
            local g = Tv.glass(w.p.model)
            local show = { key = key, piece = w.p, g = g, world = Tv.place(w.p, g), state = w.s }
            self.shows[key] = show
            self:_start(show)
        end
    end
    -- One sound: the nearest TV that plays.
    local first = list[1] and self.shows[key_of(list[1].p)]
    local name = first and first.row and first.row.sound
    local v = self.voice
    if v and (not name or v.key ~= first.key or v.name ~= name) then self:_hush() v = nil end
    if name and not self.mute and (not v or not self.port.playing(v.id)) then
        local c = first.world.c
        local id = self.port.play(name, c[1], c[2], c[3])
        if id then
            self.voice = { id = id, name = name, key = first.key }
        else
            self.mute, self.voice = true, nil
            self:_say("mute", "MUTE|" .. name)
        end
    end
end

-- The keys -------------------------------------------------------------------------------------------------------------------
-- The TV he looks at within reach: { p, world, near (he stands at it), cost }.
function Tv:_look(x, y, z, h, seated)
    local best
    for _, p in ipairs(self.list or {}) do
        local w = Tv.place(p, Tv.glass(p.model))
        local along = max(-w.w / 2, min(w.w / 2, (x - w.c[1]) * w.r[1] + (y - w.c[2]) * w.r[2]))
        local nx, ny = w.c[1] + w.r[1] * along, w.c[2] + w.r[2] * along
        local dx, dy = nx - x, ny - y
        local d = sqrt(dx * dx + dy * dy)
        local off = d < 0.1 and 0 or abs(G.delta(math.atan2(-dx, dy), h))
        local ahead = (x - w.c[1]) * w.n[1] + (y - w.c[2]) * w.n[2]
        if d <= (seated and Tv.SEAT_REACH or Tv.REACH) and off <= Tv.CONE and ahead > 0 and w.c[3] > z - 1.4 and w.c[3] < z + 2.4 then
            local cost = d + 0.5 * off
            if not best or cost < best.cost then best = { p = p, world = w, near = not seated, cost = cost } end
        end
    end
    if not best then return nil end
    local c = best.world
    local eye = add(c.c, c.n, 0.25)
    if self.port.ray and self.port.ray(x, y, z + 0.5, eye[1], eye[2], eye[3]) then return nil end
    if best.near and self.o.rival then
        local other = self.o.rival(x, y, z, h)
        if other and other <= best.cost then return nil end
    end
    return best
end

function Tv:_turn(p, on)
    local key = key_of(p)
    self.memory = self.memory or {}
    if on then
        self.on[key] = { channel = self.memory[key] or 1 }
    else
        if self.on[key] then self.memory[key] = self.on[key].channel end
        self.on[key] = nil
        self:_end(key)
    end
    pcall(self.port.play, "click", p.x, p.y, p.z)
    self.log("VCL|TV|" .. (on and "ON|" or "OFF|") .. key .. "|" .. p.model)
    self.check_at, self.hint_until = 0, self.clock + Tv.HINT
end
function Tv:_next(p)
    local key = key_of(p)
    local s, show = self.on[key], self.shows[key]
    if not s then return end
    s.channel = s.channel % 1000 + 1
    if show then
        if show.h ~= true then
            self:_start(show)           -- another screen
        else
            show.row, show.since = self:_row(show, show.method) or show.row, self.clock
        end
        self.log("VCL|TV|CHANNEL|" .. key .. "|" .. s.channel .. "|" .. show.method .. "|" .. tostring(show.row.model or show.row.name))
    end
    self.check_at, self.hint_until = 0, self.clock + Tv.HINT
end

function Tv:_keys()
    local o, port = self.o, self.port
    local seated = o.seated ~= nil and o.seated() == true
    if (o.busy and o.busy()) or (not seated and o.taken and o.taken()) then
        self.best, self.held = nil, nil
        return self:_hint(nil)
    end
    local e, g = port.pressed(), port.next()
    if e or g or self.clock >= self.scan_at then
        self.scan_at = self.clock + Tv.SCAN
        local x, y, z, h = port.where()
        local old = self.best
        self.best = x and self:_look(x, y, z, h or 0, seated) or nil
        if seated and self.best and (not old or old.near or key_of(old.p) ~= key_of(self.best.p)) then self.hint_until = self.clock + Tv.HINT end
    end
    local b = self.best
    if not b then self.held = nil return self:_hint(nil) end
    local p, on = b.p, self.on[key_of(b.p)] ~= nil
    if o.broken and o.broken(p.id) then return self:_hint(b.near and Tv.TEXT.broken or nil, nil, b.world.c) end
    if e and b.near then
        self:_turn(p, not on)
        on = not on
    elseif g then
        if on then self.held = self.clock else self:_turn(p, true) on = true end
    end
    if self.held then
        if self.clock - self.held >= Tv.HOLD then
            self.held = nil
            if on then self:_turn(p, false) on = false end
        elseif not port.next_down() then
            self.held = nil
            if on then self:_next(p) end
        end
    end
    if b.near then
        self:_hint(on and Tv.TEXT.off or Tv.TEXT.on, on and Tv.TEXT.next or nil, b.world.c)
    else
        self:_hint(self.clock < self.hint_until and (on and Tv.TEXT.seat_next or Tv.TEXT.seat_on) or nil, nil, b.world.c)
    end
end

-- One tick -------------------------------------------------------------------------------------------------------------------
function Tv:_tick(dt)
    if #self.owed > 0 then self:_settle() end
    self.port.sweep(dt)
    if self.clock >= self.check_at then
        self.check_at = self.clock + Tv.CHECK
        self.home = self.o.home()
        self.list = {}
        for _, p in ipairs(self.home and self.o.pieces() or {}) do
            if Tv.glass(p.model) then self.list[#self.list + 1] = p end
        end
        local x, y = self.port.where()
        if x then self:_sync(x, y) end
    end
    if #self.list == 0 and next(self.shows) == nil then
        self:_pictures()
        self.best, self.held = nil, nil
        return self:_hint(nil)
    end
    for _, show in pairs(self.shows) do
        self:_poll(show, dt)
        if show.ready then
            local r, g, b, k = Tv.glow(show.row, self.clock)
            local at = add(show.world.c, show.world.n, 0.5)
            -- The screens of the game shine by themselves.
            self.port.light(at[1], at[2], at[3], r, g, b, 3 + show.world.w, (show.method == "screen" and 3 or 7) * k)
        end
    end
    -- Nobody looks at it any more: its pictures go back to the game.
    if next(self.pics) and (next(self.shows) == nil or self.clock - (self.drawn_at or 0) > 1) then self:_pictures() end
    if self.voice then self.port.ears() end
    self:_keys()
end

-- Every tick. Never raises. After an error everything is put away, and it starts again a while later.
function Tv:step(dt)
    dt = type(dt) == "number" and dt > 0 and dt or 0
    self.clock = self.clock + dt
    if self.clock < self.pause_until then return false end
    local ok, err = pcall(self._tick, self, dt)
    if ok then return true end
    self.errors = self.errors + 1
    self.pause_until = self.clock + (Tv.PAUSES[self.errors] or Tv.PAUSES[#Tv.PAUSES])
    if self.errors <= 5 then pcall(self.log, "VCL|TV|ERROR|" .. tostring(err)) end
    self:release()
    return false
end

-- Puts everything away ; what was on stays noted.
function Tv:release()
    for key in pairs(self.shows) do self:_end(key) end
    pcall(self._pictures, self)
    self:_hush()
    self.best, self.held, self.check_at = nil, nil, 0
    pcall(self._hint, self, nil)
end
-- Another save, or the script stops.
function Tv:forget()
    self:release()
    self.on, self.memory = {}, {}
end
function Tv:unload()
    self:forget()
    for _ = 1, 3 do if #self.owed > 0 then self:_settle() end end
    pcall(self.port.sweep, 1)
    return #self.owed == 0
end

-- The picture on the player's screen ----------------------------------------------------------------------------------------
-- Where a point is on the screen of a view that stands at x, y, z, looks along pitch and yaw, fov (vertical) wide:
-- X, Y, W with X / W and Y / W from 0 to 1, W the metres ahead.
function Tv.lens(x, y, z, pitch, yaw, aspect, fov)
    local cp, sp, cy, sy = math.cos(pitch), math.sin(pitch), math.cos(yaw), math.sin(yaw)
    local ky = 0.5 / math.tan(fov / 2)
    local kx = ky / aspect
    return function(p)
        local dx, dy, dz = p[1] - x, p[2] - y, p[3] - z
        local w = -dx * sy * cp + dy * cy * cp + dz * sp
        return 0.5 * w + kx * (dx * cy + dy * sy), 0.5 * w - ky * (dx * sy * sp - dy * cy * sp + dz * cp), w
    end
end

-- The glass seen by that lens: at(u) -> what is needed for a column ; nil when it is behind, edge on, or too near.
function Tv.view(world, lens, x, y, z)
    local c, n = world.c, world.n
    local dx, dy, dz = x - c[1], y - c[2], z - c[3]
    local far = sqrt(dx * dx + dy * dy + dz * dz)
    if far > Tv.FAR or (dx * n[1] + dy * n[2] + dz * n[3]) < 0.1 * far then return nil end
    local V = { far = far }
    for i, s in ipairs({ { -0.5, 0.5 }, { 0.5, 0.5 }, { -0.5, -0.5 }, { 0.5, -0.5 } }) do
        local X, Y, W = lens(add(add(c, world.r, s[1] * world.w), world.u, s[2] * world.t))
        if W < 0.15 then return nil end
        V[i] = { X, Y, W }
    end
    return V
end
local function column(V, u)
    local a, b, c, d = V[1], V[2], V[3], V[4]
    local xt, yt, wt = a[1] + (b[1] - a[1]) * u, a[2] + (b[2] - a[2]) * u, a[3] + (b[3] - a[3]) * u
    local xb, yb, wb = c[1] + (d[1] - c[1]) * u, c[2] + (d[2] - c[2]) * u, c[3] + (d[3] - c[3]) * u
    return 0.5 * (xt / wt + xb / wb), yt, wt, yb, wb
end

-- The nine parts of the glass a wall may hide: one looked at each frame, hidden until it has been.
function Tv:_parts(show, x, y, z)
    show.seen = show.seen or {}
    if self.port.ray then
        show.turn = (show.turn or 0) % 9 + 1
        local i = show.turn - 1
        local w = show.world
        local p = add(add(add(w.c, w.r, ((i % 3) / 3 - 1 / 3) * w.w), w.u, (1 / 3 - floor(i / 3) / 3) * w.t), w.n, 0.08)
        show.seen[show.turn] = self.port.ray(x, y, z, p[1], p[2], p[3]) == nil
    else
        for i = 1, 9 do show.seen[i] = true end
    end
end

-- His body, as a chain of balls: x, y, z, radius of one end, then of the other. By his bones (vcl_tv_port), which are where
-- he really is, sitting, leaning or lying ; without them, somebody who stands or sits straight.
-- from, to: bones ; the radii in metres, a little less than his clothes: a rim of picture on his shoulder rather than a halo.
Tv.LIMBS = {
    { "skel_head", "skel_head", 0.115, 0.115, up = 0.07 }, { "skel_head", "skel_spine3", 0.07, 0.15 }, { "skel_l_upperarm", "skel_r_upperarm", 0.08, 0.08 },
    { "skel_spine3", "skel_pelvis", 0.16, 0.16 }, { "skel_l_upperarm", "skel_l_forearm", 0.065, 0.05 }, { "skel_l_forearm", "skel_l_hand", 0.05, 0.06 },
    { "skel_r_upperarm", "skel_r_forearm", 0.065, 0.05 }, { "skel_r_forearm", "skel_r_hand", 0.05, 0.06 }, { "skel_l_thigh", "skel_l_calf", 0.12, 0.08 },
    { "skel_pelvis", "skel_l_thigh", 0.15, 0.13 }, { "skel_pelvis", "skel_r_thigh", 0.15, 0.13 }, { "skel_l_thigh", "skel_r_thigh", 0.13, 0.13, up = -0.09 },
    { "skel_l_calf", "skel_l_foot", 0.07, 0.06 }, { "skel_r_thigh", "skel_r_calf", 0.12, 0.08 }, { "skel_r_calf", "skel_r_foot", 0.07, 0.06 },
}
-- height from his origin, half width, radius: head, shoulders, chest, hips, knees, feet
local SHAPE = { { 0.75, 0, 0.115 }, { 0.62, 0, 0.09 }, { 0.46, 0.14, 0.08 }, { 0.30, 0.10, 0.15 }, { 0.10, 0.08, 0.14 }, { -0.08, 0.08, 0.13 }, { -0.35, 0.09, 0.09 },
    { -0.60, 0.09, 0.08 }, { -0.88, 0.09, 0.08 } }
local balls, nballs = {}, 0         -- what his body covers on the screen: x, y, half width, half height, metres ahead
local glass_at = nil                -- the glass he may stand before: what is behind it hides nothing
local function ball(lens, x, y, z, radius, kx, ky)
    local c, n = glass_at.c, glass_at.n
    if (x - c[1]) * n[1] + (y - c[2]) * n[2] + (z - c[3]) * n[3] < 0 then return end
    local X, Y, W = lens({ x, y, z })
    if W < 0.25 then return end
    nballs = nballs + 1
    local b = balls[nballs]
    if not b then b = {} balls[nballs] = b end
    b[1], b[2], b[3], b[4], b[5] = X / W, Y / W, radius * kx / W, radius * ky / W, W
end
function Tv:_body(world, lens, x, y, aspect, fov)
    nballs, glass_at = 0, world
    if self.port.visible and not self.port.visible() then return end
    local ky = 0.5 / math.tan(fov / 2)
    local kx = ky / aspect
    local bones = self.port.bones and self.port.bones()
    if bones then
        for _, l in ipairs(Tv.LIMBS) do
            local a, b = bones[l[1]], bones[l[2]]
            if a and b then
                local up = l.up or 0
                local d = sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2)
                local n = max(1, min(4, math.ceil(d / 0.12)))
                for i = 0, d < 0.01 and 0 or n do
                    local k = i / n
                    ball(lens, a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k + up, l[3] + (l[4] - l[3]) * k, kx, ky)
                end
            end
        end
        return
    end
    local bx, by, bz = self.port.where()
    if not bx then return end
    -- Turned to who looks: its width across the view.
    local d = max(0.1, sqrt((x - bx) ^ 2 + (y - by) ^ 2))
    local sx, sy = -(y - by) / d, (x - bx) / d
    for _, q in ipairs(SHAPE) do
        ball(lens, bx + sx * q[2], by + sy * q[2], bz + q[1], q[3], kx, ky)
        if q[2] > 0 then ball(lens, bx - sx * q[2], by - sy * q[2], bz + q[1], q[3], kx, ky) end
    end
end

local rects, count = {}, 0
local function put(u1, v1, u2, v2, r, g, b)
    u1, v1, u2, v2 = max(0, u1), max(0, v1), min(1, u2), min(1, v2)
    if u2 <= u1 or v2 <= v1 then return end
    count = count + 1
    local q = rects[count]
    if not q then q = {} rects[count] = q end
    q[1], q[2], q[3], q[4], q[5], q[6], q[7] = u1, v1, u2, v2, r, g, b
end

-- The parts of the glass that nothing hides, as upright strips: u1, u2 along it, v1, v2 down it, where the strip stands on the
-- screen (xa, xb), and its upper and lower ends (yt / wt, yb / wb).
local strips, nstrips, edges = {}, 0, {}
local function strip(ua, ub, v1, v2, xa, xb, yt, wt, yb, wb)
    if v2 - v1 < 0.004 then return end
    nstrips = nstrips + 1
    local q = strips[nstrips]
    if not q then q = {} strips[nstrips] = q end
    q[1], q[2], q[3], q[4], q[5], q[6], q[7], q[8], q[9], q[10] = ua, ub, v1, v2, xa, xb, yt, wt, yb, wb
end
-- Where the upright line x of the screen crosses the glass: u, along its upper or its lower edge.
local function along(a, b, x)
    local up, down = a[1] - x * a[3], x * (b[3] - a[3]) - (b[1] - a[1])
    if abs(down) < 1e-9 then return 0.5 end
    return up / down
end
function Tv:_strips(show, V, n)
    local seen, all = show.seen, true
    for i = 1, 9 do if not seen[i] then all = false end end
    local far = (V[1][3] + V[4][3]) / 2
    nstrips = 0
    local e, m = edges, 0
    local function edge(u) if u > 0.0005 and u < 0.9995 then m = m + 1 e[m] = u end end
    for i = 1, n - 1 do edge(i / n) end
    if not all then edge(1 / 3) edge(2 / 3) end
    -- Finer where he stands before it.
    local lo, hi = 1e9, -1e9
    local xl, xr = column(V, 0), column(V, 1)
    for i = 1, nballs do
        local b = balls[i]
        if b[5] < far and b[1] + b[3] > xl and b[1] - b[3] < xr then lo, hi = min(lo, b[1] - b[3]), max(hi, b[1] + b[3]) end
    end
    if hi > lo then
        lo, hi = max(lo, xl), min(hi, xr)
        for i = 0, Tv.BODY do
            local x = lo + (hi - lo) * i / Tv.BODY
            edge((along(V[1], V[2], x) + along(V[3], V[4], x)) / 2)
        end
    end
    for i = m + 1, #e do e[i] = nil end
    table.sort(e)
    e[m + 1] = 1
    local ua, xa = 0, xl
    for i = 1, m + 1 do
        local ub = e[i]
        if ub - ua > 0.002 or i == m + 1 then
            local xb = column(V, ub)
            local um = (ua + ub) / 2
            local xm, yt, wt, yb, wb = column(V, um)
            -- It ends on the inner line of its two sides, above and below: a step of black glass, never a tooth over the frame.
            local _, yta, wta, yba, wba = column(V, ua)
            local _, ytb, wtb, ybb, wbb = column(V, ub)
            local top, foot = max(yta / wta, ytb / wtb), min(yba / wba, ybb / wbb)
            if xb > 0 and xa < 1 then
                -- What he covers of this strip, from top to bottom.
                local y1, y2 = 1e9, -1e9
                for k = 1, hi > lo and nballs or 0 do
                    local b = balls[k]
                    local d = abs(xm - b[1])
                    if d < b[3] and b[5] < far then
                        local h = b[4] * sqrt(1 - (d / b[3]) ^ 2)
                        y1, y2 = min(y1, b[2] - h), max(y2, b[2] + h)
                    end
                end
                local function down(y) return (yt - y * wt) / (y * (wb - wt) - (yb - yt)) end
                local first, last = max(0, down(top)), min(1, down(foot))
                local h1, h2 = 2, 2
                if y2 > y1 then
                    h1 = y1 <= yt / wt and 0 or y1 >= yb / wb and 2 or down(y1)
                    h2 = y2 >= yb / wb and 1 or y2 <= yt / wt and 0 or down(y2)
                end
                local col, v = min(2, floor(um * 3)), 0
                while v < 1 do
                    local to, clear = 1, true
                    if not all then
                        local line = min(2, floor(v * 3 + 1e-6))
                        clear = seen[line * 3 + col + 1] == true
                        while line < 2 and (seen[(line + 1) * 3 + col + 1] == true) == clear do line = line + 1 end
                        to = line < 2 and (line + 1) / 3 or 1
                    end
                    if clear then
                        local a, b = max(v, first), min(to, last)
                        if h1 >= b or h2 <= a then
                            strip(ua, ub, a, b, xa, xb, yt, wt, yb, wb)
                        else
                            strip(ua, ub, a, h1, xa, xb, yt, wt, yb, wb)
                            strip(ua, ub, h2, b, xa, xb, yt, wt, yb, wb)
                        end
                    end
                    v = to
                end
            end
            ua, xa = ub, xb
        end
    end
end
local function high(q, v) return (q[7] + (q[9] - q[7]) * v) / (q[8] + (q[10] - q[8]) * v) end
-- A part of the picture (u1, v1, u2, v2) laid on the strips: fn(x, y, w, h, u1, v1, u2, v2) for each, in parts of the screen.
local function lay(V, u1, v1, u2, v2, fn)
    local n = 0
    for i = 1, nstrips do
        local q = strips[i]
        local a, b, t, d = max(q[1], u1), min(q[2], u2), max(q[3], v1), min(q[4], v2)
        if b - a > 1e-6 and d - t > 1e-6 then
            local xa = a == q[1] and q[5] or (column(V, a))
            local xb = b == q[2] and q[6] or (column(V, b))
            local ya, yb = high(q, t), high(q, d)
            if yb > ya and xb > xa then
                n = n + 1
                if fn then fn(xa, ya, xb - xa, yb - ya, a, t, b, d) end
            end
        end
    end
    return n
end

-- The glass on the screen, cut in strips. Returns V, or nil when nothing of it is seen.
function Tv:_glass(show, most)
    local x, y, z, pitch, yaw, aspect, fov = self.port.camera()
    if not x then return nil end
    local lens = Tv.lens(x, y, z, pitch, yaw, aspect, fov)
    local V = Tv.view(show.world, lens, x, y, z)
    if not V then return nil end
    self:_parts(show, x, y, z)
    local any = false
    for i = 1, 9 do if show.seen[i] then any = true end end
    if not any then return nil end
    self:_compare(show, V)
    -- How many: small steps along the upper and lower edges.
    local xl, tl, wl, bl, vl = column(V, 0)
    local xr, tr, wr, br, vr = column(V, 1)
    if xr <= xl or xl > 1 or xr < 0 then return nil end
    self:_body(show.world, lens, x, y, aspect, fov)
    local rise = max(abs(tr / wr - tl / wl), abs(br / vr - bl / vl))
    self:_strips(show, V, max(1, min(most, math.ceil(rise * 1080 / Tv.STEP))))
    -- Where he stands before it a strip is two pieces: fewer of them then, never more pieces than there may be.
    while nstrips > most and most > 4 do
        most = most - max(1, nstrips - most)
        self:_strips(show, V, max(3, most))
    end
    return V, rise / ((xr - xl) * aspect)
end

-- box(x, y, w, h, r, g, b) in parts of the screen. Returns how many were drawn.
function Tv:_project(show, box)
    local most = 12
    local V = self:_glass(show, most)
    if not V then return 0 end
    count = 0
    show.row.paint(put, self.clock)
    while true do
        local total = 0
        for i = 1, count do
            local q = rects[i]
            total = total + lay(V, q[1], q[2], q[3], q[4])
        end
        if total <= Tv.PIECES * 2 or most <= 2 then break end
        most = floor(most / 2)
        self:_strips(show, V, most)
    end
    local drawn = 0
    for i = 1, count do
        if drawn >= Tv.PIECES * 2 then break end
        local q = rects[i]
        drawn = drawn + lay(V, q[1], q[2], q[3], q[4], function(x, y, w, h) box(x, y, w, h, q[5], q[6], q[7]) end)
    end
    return drawn
end

-- The pictures ------------------------------------------------------------------------------------------------------------------
-- Holds these pictures and gives the others back to the game. Returns whether each can be drawn.
function Tv:_pictures(a, b)
    for name in pairs(self.pics) do
        if name ~= a and name ~= b then
            self.pics[name] = nil
            local ok, done = pcall(self.port.unpicture, name)
            if not ok or done == false then self.owed[#self.owed + 1] = { m = "photo", h = name, n = 0 } end
        end
    end
    local function ask(name)
        if not name then return false end
        self.pics[name] = true
        local got, why = self.port.picture(name)
        if got == nil then
            self.lost[name] = true
            self:_say("lost/" .. name, "PICTURE|" .. name .. "|" .. tostring(why))
        end
        return got == true
    end
    local one = ask(a)
    return one, b ~= a and ask(b) or b == a and one
end
-- The name of picture k of a channel, those the game lacks left out ; nil when none is left.
function Tv:_name(row, k)
    local n = #row.pictures
    for i = 0, n - 1 do
        local name = row.pictures[(k + i) % n + 1]
        if not self.lost[name] then return name end
    end
    return nil
end

-- One frame of a "photo". P: the port ; D: the drawing library. Returns how many things were drawn.
local letter = { size = 20, face = "bold", align = "center", capline = true, color = { 255, 255, 255, 1 } }
function Tv:_photo(show, D)
    local row, t, port = show.row, self.clock, self.port
    local V, slope = self:_glass(show, Tv.STRIPS)
    if not V then return 0 end
    self.drawn_at = self.clock
    local W, H, used, most = D.width(), D.height(), 0, Tv.SPRITES
    local paint = { 0, 0, 0, 1 }
    -- A rectangle of ours over it, when there is room for all of it.
    local function bar(u1, v1, u2, v2, r, g, b, a)
        if used + lay(V, u1, v1, u2, v2) > most then return false end
        paint[1], paint[2], paint[3], paint[4] = r, g, b, a
        used = used + lay(V, u1, v1, u2, v2, function(x, y, w, h) D.rect(x * W, y * H, w * W + 0.5, h * H, paint) end)
        return true
    end
    local k, f, fade, left = Tv.shot(row, t)
    local first, second = self:_name(row, k), nil
    if not first then return -1 end
    if left < Tv.AHEAD then second = self:_name(row, k + 1) end
    local ready, next_ready = self:_pictures(first, second)
    local lit = t - (show.lit or 0)
    if lit < Tv.WARM then
        -- It lights up: a white line, then the picture opens.
        bar(0, 0, 1, 1, 6, 6, 8, 1)
        local q = lit / Tv.WARM
        local half = q < 0.4 and 0.006 or 0.006 + 0.494 * ((q - 0.4) / 0.6) ^ 2
        local wide = min(0.5, 0.05 + q * 1.2)
        bar(0.5 - wide, 0.5 - half, 0.5 + wide, 0.5 + half, 255, 255, 255, q < 0.4 and 1 or 1 - 0.7 * q)
        return used
    end
    local glass = show.world.w / show.world.t
    local function picture(name, n, at, alpha)
        local u1, v1, u2, v2 = Tv.window(n, at, glass, row.a or 2)
        used = used + lay(V, 0, 0, 1, 1, function(x, y, w, h, a, b, c, d)
            port.sprite(name, x + w / 2, y + h / 2, w + 0.0003, h, u1 + (u2 - u1) * a, v1 + (v2 - v1) * b, u1 + (u2 - u1) * c, v1 + (v2 - v1) * d, alpha)
        end)
    end
    if ready then picture(first, k, f, 255) else bar(0, 0, 1, 1, 6, 6, 8, 1) end
    if fade > 0 and next_ready and second ~= first and used * 2 <= most - 14 then
        picture(second, k + 1, -left / (row.every or Tv.SHOT), floor(255 * fade))
    end
    -- The banner, or the name of the channel now and then ; the time of the game beside it.
    local wide = (V[2][1] / V[2][3] - V[1][1] / V[1][3]) * W
    local since = t - (show.since or 0)
    local news = row.look == "news"
    if slope < Tv.FLAT and (news or since < 5 or t % 40 < 4) then
        local v1, v2 = news and 0.82 or 0.05, news and 0.94 or 0.16
        local title, clock = row.title, news and port.time and port.time() or nil
        local c = row.bar
        local slot = 0.034
        local u2 = news and 1 or 0.05 + slot * (#title + 1)
        local under = bar(news and 0 or 0.03, v1, u2, v2, c[1], c[2], c[3], 0.9)
        local function words(text, u)
            if not under or wide * slot < 7 then return end          -- too small to be read
            for i = 1, #text do
                local ch, at = text:sub(i, i), u + (i - 0.5) * slot
                if ch ~= " " and used < most then
                    for n = 1, nstrips do
                        local q = strips[n]
                        if at >= q[1] and at < q[2] and q[3] <= v1 and q[4] >= v2 then
                            local x, ya, yb = column(V, at), high(q, v1), high(q, v2)
                            letter.size = (yb - ya) * H * 0.78
                            D.text(ch, x * W, (ya + (yb - ya) * 0.24) * H, letter)
                            used = used + 1
                            break
                        end
                    end
                end
            end
        end
        words(title, news and 0.02 or 0.045)
        if clock then words(clock, 0.98 - slot * #clock) end
    end
    -- Light of the room on the glass: a veil that is stronger at the top, and a pale band that goes down it.
    bar(0, 0, 1, 0.16, 255, 255, 255, 0.05)
    local s = (t * 0.11) % 1.6 - 0.2
    bar(0, max(0, s), 1, min(1, s + 0.10), 255, 255, 255, 0.035)
    return used
end

-- Is the glass where the game itself says its corners are? Looked at a few times, because one look while the view turns can
-- be a frame apart. If it never is: no picture rather than one beside the TV.
function Tv:_compare(show, V)
    if self.compared or not self.port.project then return end
    show.frames = (show.frames or 0) + 1
    if show.frames % 10 ~= 0 then return end
    local off = 0
    for i, s in ipairs({ { -0.5, 0.5 }, { 0.5, 0.5 }, { -0.5, -0.5 }, { 0.5, -0.5 } }) do
        local w = show.world
        local p = add(add(w.c, w.r, s[1] * w.w), w.u, s[2] * w.t)
        local x, y = self.port.project(p[1], p[2], p[3])
        if not x then return end                -- not all of it is on the screen: another time
        off = max(off, abs(x - V[i][1] / V[i][3]), abs(y - V[i][2] / V[i][3]))
    end
    self.looks = (self.looks or 0) + 1
    self.off = min(self.off or off, off)
    if self.off > 0.01 and self.looks < 12 then return end
    self.compared = true
    self:_say("project", string.format("PROJECT|off by %.4f of the screen|looks=%d", self.off, self.looks))
    if self.off > 0.03 then show.beside = true end
end

-- In the frame of the screen (UI.hud), every frame. D: the drawing library. Never raises.
function Tv:draw(D)
    if next(self.shows) == nil or self.clock < self.pause_until then return 0 end
    local ok, n = pcall(function()
        local total, best = 0, nil
        local hidden = self.o.busy ~= nil and self.o.busy() == true
        for _, show in pairs(self.shows) do
            if show.ready and show.method == "glass" then
                self.port.paint(show.h, function(C, W, H)
                    count = 0
                    show.row.paint(put, self.clock)
                    for i = 1, count do
                        local q = rects[i]
                        C.rect(q[1] * W, q[2] * H, (q[3] - q[1]) * W, (q[4] - q[2]) * H, { q[5], q[6], q[7], 1 })
                    end
                    total = total + count
                end)
            elseif show.ready and (show.method == "drawn" or show.method == "photo") and not hidden then
                -- One at a time: the nearest.
                local x, y, z = self.port.camera()
                local d = x and (show.world.c[1] - x) ^ 2 + (show.world.c[2] - y) ^ 2 + (show.world.c[3] - z) ^ 2
                if d and (not best or d < best.d) then best = { d = d, show = show } end
            end
        end
        if best and D and D.rect then
            local W, H = D.width(), D.height()
            if best.show.method == "photo" then
                local n = self:_photo(best.show, D)
                if n < 0 then
                    -- The game has none of the pictures of this channel: the next one, or no picture at all.
                    local row = self:_row(best.show, "photo")
                    if row then best.show.row = row else
                        self:_refuse(best.show.piece.model, "photo", nil, "no picture")
                        self:_start(best.show)
                    end
                else
                    total = total + n
                end
            else total = total + self:_project(best.show, function(x, y, w, h, r, g, b) D.rect(x * W, y * H, w * W + 0.6, h * H + 0.6, { r, g, b, 1 }) end) end
            if best.show.beside then
                self:_refuse(best.show.piece.model, best.show.method, nil, "beside the glass")
                Tv.TRY.drawn, Tv.TRY.photo = false, false
                self:_start(best.show)
            end
        end
        return total
    end)
    if ok then return n end
    self.errors = self.errors + 1
    self.pause_until = self.clock + (Tv.PAUSES[self.errors] or Tv.PAUSES[#Tv.PAUSES])
    if self.errors <= 5 then pcall(self.log, "VCL|TV|ERROR|draw|" .. tostring(n)) end
    self:release()
    return 0
end

-- VCL's own modules, as Tv.new asks them -----------------------------------------------------------------------------------------
-- app: what vcl_interiors_app returns ; it is only read.
function Tv.source(app)
    local S = {}
    function S.home() return (app.where()) end
    function S.pieces()
        local id, out = app.where(), {}
        if not id then return out end
        local version = app.interiors:version(id)
        if S.id ~= id or S.version ~= version then
            S.id, S.version, S.items = id, version, {}
            for _, it in ipairs(app.interiors:list(id)) do
                if Tv.glass(it.model) then S.items[#S.items + 1] = it end
            end
        end
        local room = app.runtime.active[id]
        for _, it in ipairs(S.items) do
            local e = room and room.ents[it.uid]
            -- Still loading, or in the hand of the editor: no TV.
            if e and e.state == "live" and e.handle and not e.preview then
                out[#out + 1] = { id = id, uid = it.uid, model = it.model, x = it.x, y = it.y, z = it.z, h = it.h, e = e.handle }
            end
        end
        return out
    end
    return S
end

return Tv
