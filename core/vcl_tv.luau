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
--   "glass"   what we draw lands on the glass itself, in the scene: nothing to follow, nothing to cut, whatever the angle. Seen in
--             game on 28 Dec 2026. Tv.CROPS has the TVs that take it ; before the others stands an enlarged twin that does (Tv.TWIN).
--   "screen"  a lit screen of the game (le_screen_*) stands on the glass. They are all 24 inches wide or made for the old
--             TV 07: on the other models it is enlarged. OFF (Tv.TRY.screen): seen in game on 27 Dec 2026, they come nearly black.
--   "photo"   pictures of the game (its own files, none shipped) laid over the glass on the player's screen, in upright strips
--             that follow the slope of the glass, slowly moving, cut or faded from one to the next, with a banner of ours.
--   "drawn"   the same with coloured rectangles, for a game or a VISE that gives no picture.
--             Both are cut where a wall or his body is in front.
--   "light"   none of these: the light and the sound alone.
--   "dark"    not a way but a wait: another TV, or the phone, has the only canvas (vcl_canvas).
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
Tv.LEAD = 1             -- metres another TV must be nearer by before it takes the canvas
Tv.PAUSES = { 5, 15, 60 }
-- How the glass is found on the screen. "new": since 0.1.1 ; "old": as in 0.1.0, kept as a way back (Tv.SIGHT = Tv.SIGHTS.old).
--   lead    frames the camera is carried on: the game gives the camera of the last picture, ours is seen in the next one
--   lean    the left and right edges of the glass may lean on the screen (a camera that looks down): cut in rows as well
--   clip    a corner beside or behind the eye cuts the glass there instead of hiding all of it
--   near    metres ahead under which a point is not drawn ; edge: how flat it may be seen (the cosine of the angle)
--   cols, rows, rays   the parts of the glass a wall may hide, and how many of them are looked at in a frame
--   forget  seconds out of view after which what was known of these parts is not trusted any more
Tv.SIGHTS = {
    new = { lead = 1, lean = true, clip = true, near = 0.10, edge = 0.05, cols = 5, rows = 4, rays = 2, forget = 1 },
    old = { lead = 0, lean = false, clip = false, near = 0.15, edge = 0.1, cols = 3, rows = 3, rays = 1 },
}
Tv.SIGHT = Tv.SIGHTS.new
-- More than this between two frames is a cut to another camera, not a movement: seconds, metres, radians.
Tv.CUT = { t = 0.1, d = 0.6, a = 0.3 }
Tv.TEXT = { on = "E   Turn on the TV", off = "E   Turn off the TV", next = "G   Next channel", seat_on = "G   Turn on the TV",
    seat_next = "G   Next channel, hold to turn off", broken = "The TV does not work" }

local floor, abs, sqrt, max, min = math.floor, math.abs, math.sqrt, math.max, math.min
local unpack = table.unpack or unpack

-- The TVs whose glass takes a picture, and the part of the canvas it shows: left, top, right, bottom. From the shapes of the game
-- (read only), the same as what was measured in game with a numbered grid. The game also says it of 02d, 04a, 05a, 07a and 08a,
-- but nothing comes on them.
Tv.CROPS = {
    ["01a"] = { 0, 0.2535, 1, 0.8141 }, ["01b"] = { 0, 0.2535, 1, 0.8141 }, ["02a"] = { 0, 0, 1, 1 }, ["02b"] = { 0, 0, 1, 1 },
    ["02c"] = { 0, 0, 1, 1 }, ["03a"] = { 0, 0, 1, 1 }, ["03b"] = { 0, 0, 1, 1 }, ["04b"] = { 0, 0.4376, 1, 0.999 },
    ["06a"] = { 0.0428, 0.0283, 0.9742, 0.5939 }, ["06b"] = { 0, 0.004, 1, 0.996 },
}
Tv.CANVAS = 1024        -- its width ; its height is such that nothing is stretched, by steps of 32
Tv.TWIN = "04b"         -- a wall TV that is nearly all glass, for the wide ones ; not for the old round ones
Tv.TWIN_SHAPE = { 1.6, 2.0 }
local known = {}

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
-- How the glass of a TV gets our picture: { crop = { u1, v1, u2, v2, w, h }, key (what must be the same to share the canvas), twin (its
-- model) }, or nil.
local ways = {}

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

-- The TVs that should play, and those that no longer should.
function Tv:_sync(x, y)
    local list = {}
    for _, p in ipairs(self.list or {}) do
        local s = self.on[key_of(p)]
        if s and not (self.o.broken and self.o.broken(p.id)) then list[#list + 1] = { p = p, s = s, d = (p.x - x) ^ 2 + (p.y - y) ^ 2 } end
    end
    table.sort(list, function(a, b) return a.d < b.d end)
    -- The one canvas goes to the nearest TV that takes a picture, and to those that show the same part of it. The one that has it keeps
    -- it until another is clearly nearer.
    local free, lead = self.port.canvas_free == nil or self.port.canvas_free(), nil
    local function way(p) return Tv.TRY.glass and not self.no[p.model .. "/glass"] and Tv.canvas(p.model) or nil end
    for i = 1, min(Tv.MAX, #list) do
        local e = list[i]
        if way(e.p) and (not lead or key_of(e.p) == self.leads and sqrt(e.d) < sqrt(lead.d) + Tv.LEAD) then lead = e end
    end
    self.leads = lead and key_of(lead.p) or nil
    local sheet = lead and free and way(lead.p).key or nil
    local want = {}
    for i = 1, min(Tv.MAX, #list) do want[key_of(list[i].p)] = list[i] end
    for key, show in pairs(self.shows) do
        local w = want[key]
        local a, b = show.piece, w and w.p
        local c = b and way(b)
        if w then w.dark = c ~= nil and c.key ~= sheet end
        if not w or show.dark ~= w.dark or a.model ~= b.model or a.e ~= b.e or abs(a.x - b.x) + abs(a.y - b.y) + abs(a.z - b.z) > 0.003 or abs(G.delta(a.h, b.h)) > 0.002 then
            self:_end(key)
        end
    end
    for key, w in pairs(want) do
        if not self.shows[key] then
            local g = Tv.glass(w.p.model)
            local c = way(w.p)
            local show = { key = key, piece = w.p, g = g, world = Tv.place(w.p, g), state = w.s, dark = c ~= nil and c.key ~= sheet }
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

-- Where the upright line x of the screen crosses the glass: u, along its upper or its lower edge.
local function along(a, b, x)
    local up, down = a[1] - x * a[3], x * (b[3] - a[3]) - (b[1] - a[1])
    if abs(down) < 1e-9 then return 0.5 end
    return up / down
end
-- The point u, v of the glass on the screen.
local function spot(V, u, v)
    local a, b, c, d = V[1], V[2], V[3], V[4]
    local x, y, w = a[1] + (b[1] - a[1]) * u, a[2] + (b[2] - a[2]) * u, a[3] + (b[3] - a[3]) * u
    x, y, w = x + (c[1] + (d[1] - c[1]) * u - x) * v, y + (c[2] + (d[2] - c[2]) * u - y) * v, w + (c[3] + (d[3] - c[3]) * u - w) * v
    return x / w, y / w
end

-- The parts of the glass a wall may hide (cols x rows): a few are looked at each frame, hidden until they have been. First those
-- never looked at, those on the screen (V) before the others, then in turn one beside a part that is not as it is (the rim of what
-- hides) and the one seen longest ago, on the screen only. x, y, z: the eye.
local WHOLE = { u0 = 0, u1 = 1, v0 = 0, v1 = 1 }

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
    if not (a or b) then return false, false end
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

-- One frame of a "photo". P: the port ; D: the drawing library. Returns how many things were drawn.
local letter = { size = 20, face = "bold", align = "center", capline = true, color = { 255, 255, 255, 1 } }

-- In the frame of the screen (UI.hud), every frame. D: the drawing library. Never raises.
function Tv:draw(D)
    if next(self.shows) == nil or self.clock < self.pause_until then return 0 end
    local ok, n = pcall(function()
        local total, best = 0, nil
        local hidden = self.o.busy ~= nil and self.o.busy() == true
        local eye = nil             -- asked once a frame, and only when there is something to lay over the glass
        for _, show in pairs(self.shows) do
            if show.ready and show.method == "glass" then
                -- One canvas, one picture: that of the TV that leads.
                if show.key == self.leads then self.port.paint(show.h, function(C, W, H) total = total + self:_canvas(show, C, W, H) end) end
            elseif show.ready and (show.method == "drawn" or show.method == "photo") and not hidden then
                -- One at a time: the nearest.
                eye = eye or { self:_eye() }
                local x, y, z = eye[1], eye[2], eye[3]
                local d = x and (show.world.c[1] - x) ^ 2 + (show.world.c[2] - y) ^ 2 + (show.world.c[3] - z) ^ 2
                if d and (not best or d < best.d) then best = { d = d, show = show } end
            end
        end
        if best and D and D.rect then
            local W, H = D.width(), D.height()
            if best.show.method == "photo" then
                local n = self:_photo(best.show, D, unpack(eye, 1, 12))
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
            else total = total + self:_project(best.show, function(x, y, w, h, r, g, b) D.rect(x * W, y * H, w * W + 0.6, h * H + 0.6, { r, g, b, 1 }) end, unpack(eye, 1, 12)) end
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

-- Seldom asked for: in vcl_tv_more, loaded when they are asked for.
-- (what the functions below share with this module)
Tv._own = { add = add, dice = dice, ways = ways, key_of = key_of, along = along, spot = spot }
require("vcl_memory").parts(Tv, "vcl_tv_more", { "shot", "window", "canvas", "channels", "glow", "_say", "_job", "_row", "_start", "_refuse", "_poll",
    "_end", "_hush", "_turn", "_next", "lens", "_eye", "view", "_parts", "cuts", "_name", "_compare" })

-- For where he is: in vcl_tv_near, loaded when they are asked for.
-- (what the functions below share with this module)
Tv._near = { known = known, along = along, spot = spot, WHOLE = WHOLE, letter = letter }
require("vcl_memory").parts(Tv, "vcl_tv_near", { "glass", "place", "_body", "_strips", "_glass", "_project", "_photo", "_canvas" })

return Tv
