-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL entry: the way through the front door of a private room, with the game's own door gesture and no black screen.
--
-- WHAT IT IS, HONESTLY. The room does not stand behind the street door: it is somewhere under (or over) the map. The
-- player is moved there. This module hides the move instead of showing a black screen: he puts his hand on the handle,
-- the view comes close to it, and at the instant the latch gives, he and the view are moved together from the street
-- door to an identical door, in a small closed vestibule in front of the room. That second door then opens on the
-- home and he walks in. The method is called "animated", never "physical".
--
-- A HOME ON SITE (vcl_remote, place = "site") uses the same gesture at its own door, and there nothing is hidden: the two
-- doors are one, nobody is moved, no view of ours. start(..., nil, true). That one, and only that one, is "physical".
--
-- What was measured in game before (21 and 22 Dec 2026, first prototype), and is used here as it is:
--   * the clip: 3.4 s, walks him 5.2 m straight on (ADV, every 1/8 s); hand on the handle at 1.40 s, latch down at
--     1.45 s; the handle is then 1.00 m from the hinge, he is 0.82 m from the leaf, on a line 0.70 m from the hinge;
--   * moving him while it plays keeps it playing when the first flag of the move is true; turning him stops it.
--
-- A DOOR here is { x, y, z, h, side }: the foot of its hinge edge, the heading of who walks through it, and which side
-- the handle is on for him: 1 right, -1 left. (d, l): metres before the leaf, metres from the hinge towards the handle.
--
-- o.port    { well(), where() -> x, y, z, heading ; put(x, y, z, heading) ; shift(x, y, z) (keeps the clip) ;
--             ready(clip) -> bool (asks for it) ; play(clip, phase, rate) ; playing(clip) ; stop(clip, blend) ;
--             view_on(), view(x, y, z, tx, ty, tz, fov), view_now() -> x, y, z, tx, ty, tz, fov ; view_off(seconds) ;
--             sound(name, x, y, z) (optional: "handle", "close", "locked", "unlock") ; ray(ax..bz) -> x, y, z ; find(model, x, y, z, r) -> x, y, z, heading ; valid(model) }
-- o.doors   (optional) vcl_doors_data: where the leaves of the game's interiors stand
-- o.leaf    { turn(angle), solid(on) } given to start(): the leaf of the room's own door
-- Common subset of Luau and Lua 5.1. Pure logic: tested outside the game.

local E = {}
E.__index = E

local sin, cos, min, max, abs, floor = math.sin, math.cos, math.min, math.max, math.abs, math.floor

E.CLIPS = {
    [1] = { dict = "gameplay@interaction_doors@unlocked@handle@lever@handle_r@hand_r", clip = "rf_fwd_0" },
    [-1] = { dict = "gameplay@interaction_doors@unlocked@handle@lever@handle_l@hand_l", clip = "lf_fwd_0" },
}
E.LEN, E.RATE = 3.4, 0.85

-- Two other gestures, measured in game on 26 Dec 2026 at the door of a lobby (the player on the line of the door, the
-- hand followed every tenth of a second). Right hand only: their mirrors were not measured.
--   pass    the badge on the reader at 1.2 s, the handle at 1.8 s without a step, then he walks on at the same pace as in
--           the other clip. It needs him 0.50 m from the leaf. Used the first time he comes home.
--   locked  he walks up, tries the handle, gives up: nothing opens. No view of ours, nobody is moved.
E.PASS = { dict = "gameplay@interaction_doors@action@hotel_y_fob_key@handle_r", clip = "rh", len = 4.5, rate = 1, t0 = 0.3, d = 0.50, line = 0.72,
    cut = 1.92, stop = 3.15, latch = 1.85, reader = 1.2 }
E.LOCKED = {
    [1] = { dict = "gameplay@interaction_doors@locked@handle@lever@handle_r@hand_r", clip = "rf_fwd_0" },
    [-1] = { dict = "gameplay@interaction_doors@locked@handle@lever@handle_l@hand_l", clip = "lf_fwd_0" },
}
E.LOCKED_LEN, E.LOCKED_STOP = 5.0, 3.3
-- Measured in game on 27 Dec 2026, both hands: from 1.62 s to 2.5 s the hand stays on the handle, 0.40 m before him and 0.17 m aside.
-- He walks farther than in the other clip: placed as for that one, his hand went through the leaf.
E.LOCKED_PLANE, E.LOCKED_LINE, E.LOCKED_TOUCH = 3.20, 0.82, 1.62
E.LOCKED_ADV = { 0, .10, .32, .58, .83, 1.08, 1.30, 1.51, 1.72, 1.91, 2.08, 2.22, 2.35, 2.47, 2.57, 2.64, 2.66, 2.67, 2.67, 2.67, 2.67, 2.67, 2.65, 2.59, 2.51 }
E.PLANE, E.LINE, E.WIDTH = 2.80, 0.70, 1.1
E.HANDLE = 1.0          -- metres from the hinge
E.T0, E.T1 = 0.90, 1.20 -- the clip starts between these two (he is then 1.47 to 1.00 m from the leaf)
E.CUT = 1.47            -- the latch is down: both are moved
E.LATCH = 1.45          -- the handle is down
E.STOP = 2.75           -- he is in: his legs are given back to the player
E.ADV = { 0, .08, .27, .47, .67, .88, 1.09, 1.29, 1.49, 1.69, 1.88, 2.06, 2.24, 2.41, 2.60, 2.79, 2.97, 3.17, 3.37, 3.57, 3.77,
    3.97, 4.17, 4.38, 4.58, 4.79, 4.99, 5.18, 5.21 }
E.SWING = { { 1.44, 0 }, { 1.51, 5 }, { 1.56, 9 }, { 1.61, 14 }, { 1.67, 20 }, { 1.70, 27 }, { 1.73, 38 }, { 1.85, 55 }, { 2, 66 }, { 2.4, 78 } }
E.AJAR = 6.5            -- degrees the room's door gives before the cut on the way out
E.PLACE = 0.35          -- seconds to come in line with the door
E.SPIN = 3.6            -- radians a second at most while he turns to it
E.NEAR = 0.30           -- metres: the view never comes nearer to the plane of the door, nor through it
E.CLOSE = 0.6           -- seconds the leaf takes to close
E.WAIT = 3.0            -- seconds the gesture may take to be read from the disk, once it is asked for by the key
E.AHEAD = 90            -- seconds after a door was near during which its gestures are kept read ; for ever while he is in a home
E.ASK = 0.3             -- seconds between two of these requests
E.CLOSEBY = 40          -- metres from the spot of a home whose door was looked for: they are kept read, however long he stays there
E.BACK = 0.5            -- seconds for the view to go back behind him
E.OUTSIDE = 0.55        -- metres beyond the street door where he appears on the way out
E.TURN = math.rad(4)    -- more than this between the two doors: he is turned at the cut, and the clip started again there
E.FAULTS = 3

-- The view close to the handle, before and after the cut: (d, l, up), what it looks at, field in degrees.
-- Over his shoulder, on the side of the handle: the leaf fills the picture, no floor and no ceiling in it.
E.CLOSEUP = { d = 0.95, l = 1.24, up = 1.56, td = 0, tl = 0.82, tup = 1.10, fov = 34 }
-- The view behind him while he goes in: from him, metres.
E.FOLLOW = { back = 1.15, aside = 0.10, up = 1.66, ahead = 2.2, tup = 1.28, fov = 52 }

-- The vestibule (Shell.ENTRY): the view stays under its ceiling.
E.CEILING = 2.45

local function smooth(k)
    k = max(0, min(1, k))
    return k * k * (3 - 2 * k)
end
local function lerp(a, b, k) return a + (b - a) * k end
local function delta(a, b) return (b - a + math.pi) % (2 * math.pi) - math.pi end
E.delta = delta

local function walked(list, t)
    local x = max(0, min(#list - 1.001, t / 0.125))
    local i = floor(x)
    return lerp(list[i + 1], list[i + 2], x - i)
end
local function when(list, way, last)
    for i = 1, #list - 1 do
        local a, b = list[i], list[i + 1]
        if way <= b then return ((i - 1) + (b > a and max(0, way - a) / (b - a) or 0)) * 0.125 end
    end
    return last
end
function E.adv(t) return walked(E.ADV, t) end
function E.time_at(way) return when(E.ADV, way, E.LEN) end
function E.locked_adv(t) return walked(E.LOCKED_ADV, t) end
function E.locked_time(way) return when(E.LOCKED_ADV, way, E.LOCKED_LEN) end
function E.angle(t)
    local s = E.SWING
    if t <= s[1][1] then return 0 end
    for i = 2, #s do
        if t <= s[i][1] then return lerp(s[i - 1][2], s[i][2], (t - s[i - 1][1]) / (s[i][1] - s[i - 1][1])) end
    end
    return s[#s][2]
end

-- Doors ---------------------------------------------------------------------------------------------------------

-- (d, l) of a door, in the world.
function E.at(door, d, l)
    local fx, fy, rx, ry = -sin(door.h), cos(door.h), cos(door.h), sin(door.h)
    local s = l * door.side
    return door.x - fx * d + rx * s, door.y - fy * d + ry * s
end
-- A world point as (d, l) of a door.
function E.from(door, x, y)
    local fx, fy, rx, ry = -sin(door.h), cos(door.h), cos(door.h), sin(door.h)
    local dx, dy = x - door.x, y - door.y
    return -(dx * fx + dy * fy), (dx * rx + dy * ry) * door.side
end
-- The same door walked through the other way.
function E.reverse(door)
    return { x = door.x, y = door.y, z = door.z, h = door.h + math.pi, side = -door.side }
end

-- The width told by the name of a door of the game: "_1m1_" is 1.10 m, "_m825_" 0.825 m.
function E.width(model)
    if type(model) ~= "string" then return nil end
    local a, b = string.match(model, "_(%d?)m(%d*)_%w+_%w+$")
    if not a or (a == "" and b == "") then return nil end
    return tonumber((a == "" and "0" or a) .. "." .. (b == "" and "0" or b))
end

-- A door leaf of the map as a door to walk through. x, y, z, h: its origin (on its hinge edge) and heading; px, py:
-- where the player stands. The hinge is told so that the handle is where the gesture puts the hand, whatever its width.
function E.of_leaf(x, y, z, h, width, px, py)
    local ex, ey = cos(h), sin(h)                       -- from the hinge to the free edge
    local nx, ny = -ey, ex                              -- one of the two sides
    local side = (px - x) * nx + (py - y) * ny
    -- He walks away from the side he stands on.
    local fx, fy = nx, ny
    if side > 0 then fx, fy = -nx, -ny end
    local heading = math.atan2(-fx, fy)
    local hand = (ex * cos(heading) + ey * sin(heading)) > 0 and 1 or -1
    local more = width - E.WIDTH
    return { x = x + ex * more, y = y + ey * more, z = z, h = heading, side = hand }
end

-- Without a leaf that is known: a door on the wall he faces, the handle on his right.
function E.of_wall(x, y, z, h, wx, wy)
    local door = { x = wx, y = wy, z = z, h = h, side = 1 }
    door.x, door.y = E.at(door, 0, -E.LINE)
    return door
end

-- The leaves of the corridors and houses of the game, by how many of the buildings of vcl_sites have them (survey of
-- the map files, 24 Dec 2026). "x": the fixed twin of a leaf that also exists as one that opens ("a").
E.KNOWN = { "36x_1m1_xx_b", "40x_1m1_xx_b", "40x_1m_xx_b", "26x_1m1_xx_b", "36x_1m_xx_b", "30x_1m1_xx_b", "41x_1m_xx_b", "41x_1m1_xx_b",
    "40x_1m1_st_b", "36x_1m1_ut_b", "07x_1m1_xx_b", "37x_1m1_xx_b", "20b_m825_xx_b", "20x_1m_xx_b", "30x_1m_st_b", "30x_1m_xx_b",
    "39x_1m1_xx_b", "28x_1m1_xx_b", "30x_1m1_st_b", "26x_1m1_fr_b", "28x_1m1_fo_b", "15x_1m1_xx_b", "37x_1m_xx_b", "20x_m825_xx_b",
    "39x_1m_fo_b", "26x_1m_xx_b", "36x_1m1_st_b", "40x_1m_st_b", "16x_m825_xx_b", "30x_1m1_fr_b", "26a_1m1_xx_b", "44x_1m1_xx_b",
    "40a_1m1_xx_b", "36x_1m1_to_b", "28x_1m_fo_b", "28x_1m_xx_b", "39x_1m_xx_b", "36a_1m1_sr_r", "41x_1m1_st_b", "30a_1m1_xx_b",
    "36a_1m1_dr_b", "27x_1m1_xx_b", "39x_1m1_fo_b", "26a_1m1_sr_b", "20x_1m1_fr_b", "36a_1m1_ba_l", "15x_1m_xx_b", "36a_1m1_xx_b",
    "37a_1m1_xx_b", "41a_1m1_xx_b", "36a_1m1_fo_b", "26a_1m1_fr_b" }
E.PREFIX = "mint_door_"
E.LEAF = "mint_door_26a_1m1_xx_b"       -- when the street door is not known: six panels, with a handle (seen in game)

-- The leaf the room gets to look like that street door: the same style, 1.10 m wide. In order of preference.
function E.twins(model)
    local out, style, ending = {}, string.match(model or "", "^mint_door_(%d+)%a_%d?m%d*_(%w+_%w+)$")
    if style then
        if string.match(ending, "^xx") == nil then out[#out + 1] = E.PREFIX .. style .. "a_1m1_" .. ending end
        out[#out + 1] = E.PREFIX .. style .. "a_1m1_xx_b"
        out[#out + 1] = E.PREFIX .. style .. "x_1m1_xx_b"
    end
    out[#out + 1] = E.LEAF
    return out
end

-- The passage -----------------------------------------------------------------------------------------------------

function E.new(o)
    local self = setmetatable({}, E)
    self.port, self.log = o.port, o.log or function() end
    self.data = o.doors
    self.on = o.on or function() return true end
    self.clock, self.faults, self.off = 0, 0, false
    self.doors = {}         -- id of a home -> { model, x, y, z, h, width } or { none = true }, { at = index } while looking
    self.job, self.closing = nil, nil
    self.warm, self.ask_at, self.ask = 0, 0, 0
    return self
end

-- Looks for the leaf of the street door of a home, a few models at a time. Returns the finding once it is done.
E.LOOKED = 6
E.REACH = 1.9           -- metres between the spot of the home and the hinge of its door
function E:look(id, x, y, z)
    self.warm = max(self.warm, self.clock + E.AHEAD)
    local f = self.doors[id]
    if f and (f.model or f.none) and abs(f.fx - x) + abs(f.fy - y) + abs(f.fz - z) < 0.05 then return f end
    if not f or f.model or f.none or abs(f.fx - x) + abs(f.fy - y) + abs(f.fz - z) >= 0.05 then
        f = { at = 0, fx = x, fy = y, fz = z }
        self.doors[id] = f
        local ok, best = pcall(E.nearby, self.data or {}, x, y, z - 1)
        if ok and best then
            for k, v in pairs(best) do f[k] = v end
            self.log("VCL|ENTRY|DOOR|" .. tostring(id) .. "|" .. f.model .. "|map")
            return f
        end
    end
    for _ = 1, E.LOOKED do
        f.at = f.at + 1
        local name = E.KNOWN[f.at]
        if not name then
            f.none = f.best == nil
            if f.best then for k, v in pairs(f.best) do f[k] = v end end
            self.log("VCL|ENTRY|DOOR|" .. tostring(id) .. "|" .. (f.model or "none"))
            return f
        end
        local model = E.PREFIX .. name
        local ok, ex, ey, ez, eh = pcall(self.port.find, model, x, y, z - 1, E.REACH)
        if ok and ex and abs(ez - (z - 1)) < 0.8 then
            local far = math.sqrt((ex - x) ^ 2 + (ey - y) ^ 2)
            if not f.best or far < f.best.far then f.best = { model = model, x = ex, y = ey, z = ez, h = eh, width = E.width(model) or E.WIDTH, far = far } end
        end
    end
    return nil
end

-- What the room's own door is made like: { model, side }, or nil while the street door is being looked for.
function E:style(id, h)
    local f = self:look(id, h.x, h.y, h.z)
    if not f then return nil end
    local model = E.LEAF
    if f.model then
        for _, m in ipairs(E.twins(f.model)) do
            local ok, good = pcall(self.port.valid, m)
            if ok and good then model = m break end
        end
    end
    return { model = model, side = f.model and E.of_leaf(f.x, f.y, f.z, f.h, f.width, h.x, h.y).side or 1 }
end

-- The leaf of the survey nearest to a spot (z: the ground there): what E:look gives, or nil.
function E.nearby(data, x, y, z)
    local cell, best, best_d = data.cell, nil, E.REACH
    for a = floor((x - E.REACH) / cell), floor((x + E.REACH) / cell) do
        for b = floor((y - E.REACH) / cell), floor((y + E.REACH) / cell) do
            for lx, ly, lz, lh, m in string.gmatch(data.cells[a .. ":" .. b] or "", "(%d+) (%d+) (-?%d+) (%d+) (%d+)") do
                local ex, ey, ez = a * cell + lx / 100, b * cell + ly / 100, lz / 100
                m = tonumber(m)
                local span = data.spans[m] / 100
                if abs(ez - z) < 0.8 and abs(span) > 0.7 and abs(span) < 1.35 then
                    local h = lh / 1000
                    if span < 0 then h, span = h + math.pi, -span end
                    -- Told from the middle of the leaf, on the way he stands before it.
                    local mx, my = ex + cos(h) * span / 2, ey + sin(h) * span / 2
                    local far = math.sqrt((mx - x) ^ 2 + (my - y) ^ 2)
                    if far < best_d then
                        best, best_d = { model = E.PREFIX .. data.models[m], x = ex, y = ey, z = ez, h = h, width = span, far = far }, far
                    end
                end
            end
        end
    end
    return best
end

-- The street door of a home, for who comes in.
function E:street(id, h, x, y, z, heading)
    local f, foot = self.doors[id], z - 1
    if f and f.model then return E.of_leaf(f.x, f.y, foot, f.h, f.width, x, y), true end
    -- The wall in front of the spot of the home, else the one he looks at (a home saved while he walked past its door).
    for _, way in ipairs({ h.heading, heading }) do
        local fx, fy = -sin(way), cos(way)
        local ok, wx, wy = pcall(self.port.ray, x, y, z + 0.1, x + fx * 2.2, y + fy * 2.2, z + 0.1)
        if ok and wx then return E.of_wall(x, y, foot, way, wx, wy), false end
    end
    return nil
end

-- May this passage be tried now?
function E:able()
    if self.off or self.job or self.trying then return false end
    local ok, on = pcall(self.on)
    if not (ok and on) then return false end
    local ok2, well = pcall(self.port.well)
    return ok2 and well == true
end

-- kind: "in" or "out". from, to: the door he uses and the one he comes out of, both for the way he walks.
-- leaf: { turn(degrees), solid(on) } of the room's door. pass: he opens with his badge (right-hand doors only).
-- real: from and to are the same door, and he simply walks through it.
function E:start(kind, from, to, leaf, pass, real)
    if not self:able() then return false, "off" end
    local x, y, z, h = self.port.where()
    if type(x) ~= "number" then return false, "no player" end
    local d, l = E.from(from, x, y)
    if d < 0.1 or d > 2.6 or abs(l - E.LINE) > 1.6 then return false, "too far" end
    self.job = { kind = kind, from = from, to = to, leaf = leaf, phase = "load", t = 0, age = 0, d = d, l = l, h = h, z = z, clip = E.CLIPS[from.side] }
    local j = self.job
    j.real = real or nil
    if pass and not real and from.side == 1 then
        j.clip, j.pass = E.PASS, true
    end
    j.len, j.rate, j.line = j.clip.len or E.LEN, j.clip.rate or E.RATE, j.clip.line or E.LINE
    j.cut, j.stop, j.latch = j.clip.cut or E.CUT, j.clip.stop or E.STOP, j.clip.latch or E.LATCH
    j.late = j.cut - E.CUT      -- the leaf follows the same table, this much later
    return true
end

-- He tries the handle of a door that stays shut. Only at a leaf that is known. Changes nothing but his gesture.
-- own: the door of a home on site, which is ours.
function E:refuse(id, own)
    local f = self.doors[id]
    if not (own or f and f.model) or self.trying or not self:able() then return false end
    local x, y, z, heading = self.port.where()
    if type(x) ~= "number" then return false end
    local door = own or E.of_leaf(f.x, f.y, z - 1, f.h, f.width, x, y)
    local d, l = E.from(door, x, y)
    if d < 0.1 or d > 1.9 or abs(l - E.LINE) > 1.2 then return false end
    self.trying = { door = door, d = d, l = l, h = heading, z = z, t = 0, phase = "load", clip = E.LOCKED[door.side] }
    return true
end

-- Where he stands now, for a gesture about to begin. False when that is no longer at the door.
function E:_stands(j, door, far, aside)
    local x, y, z, h = self.port.where()
    if type(x) ~= "number" then return false end
    local d, l = E.from(door, x, y)
    if d < 0.1 or d > far or abs(l - E.LINE) > aside then return false end
    j.d, j.l, j.h, j.z = d, l, h, z
    return true
end

function E:_try(dt)
    local j, P = self.trying, self.port
    j.t = j.t + dt
    if j.phase == "load" then
        if P.ready(j.clip) and not self:_stands(j, j.door, 1.9, 1.2) then
            self.trying = nil
        elseif P.ready(j.clip) then
            j.t0 = max(E.T0, min(1.3, E.locked_time(E.LOCKED_PLANE - j.d)))
            j.d0, j.turn = E.LOCKED_PLANE - E.locked_adv(j.t0), delta(j.h, j.door.h)
            j.need = max(E.PLACE, abs(j.d0 - j.d) / 1.6, abs(E.LOCKED_LINE - j.l) / 1.6, abs(j.turn) / E.SPIN)
            j.phase, j.t = "place", 0
        elseif j.t > E.WAIT then
            self.trying = nil
        end
    elseif j.phase == "place" then
        local k = smooth(j.t / j.need)
        local x, y = E.at(j.door, lerp(j.d, j.d0, k), lerp(j.l, E.LOCKED_LINE, k))
        P.put(x, y, j.z, j.h + j.turn * k)
        if j.t >= j.need then
            P.play(j.clip, j.t0 / E.LOCKED_LEN, E.RATE)
            j.phase, j.t = "try", 0
        end
    else
        local clock = j.t0 + j.t * E.RATE
        if clock >= E.LOCKED_TOUCH and not j.heard then
            j.heard = true
            self:_sound("locked", j.door)
        end
        if clock >= E.LOCKED_STOP or j.t > 0.4 and not P.playing(j.clip) then
            P.stop(j.clip, 0.3)
            self.trying = nil
        end
    end
end

local function follow(door, d, l, z, low)
    local F = E.FOLLOW
    -- He leaves the line of the vestibule only once inside: the view stays in the middle of the doorway.
    local cd, cl = d + F.back, lerp(l, E.WIDTH / 2, 0.5) - F.aside
    local x, y = E.at(door, cd, cl)
    local tx, ty = E.at(door, d - F.ahead, lerp(l, E.WIDTH / 2, 0.3))
    return x, y, min(z + F.up, low or 99), tx, ty, z + F.tup, F.fov
end
local function closeup(door)
    local C = E.CLOSEUP
    local x, y = E.at(door, C.d, C.l)
    local tx, ty = E.at(door, C.td, C.tl)
    return x, y, door.z + C.up, tx, ty, door.z + C.tup, C.fov
end

local function blend(a, b, k)
    local out = {}
    for i = 1, 7 do out[i] = lerp(a[i], b[i], k) end
    return out
end

-- From the view of the game to another one: round him, never through him nor through the door.
local function around(a, b, cx, cy, door, k)
    local out = blend(a, b, k)
    local ax, ay, bx, by = a[1] - cx, a[2] - cy, b[1] - cx, b[2] - cy
    local ra, rb = math.sqrt(ax * ax + ay * ay), math.sqrt(bx * bx + by * by)
    if ra < 0.05 or rb < 0.05 then return out end
    -- The angle is counted from behind him, so that the way round never crosses the door.
    local back = door.h - math.pi / 2
    local ta, tb = delta(back, math.atan2(ay, ax)), delta(back, math.atan2(by, bx))
    local t, r = back + lerp(ta, tb, k), lerp(ra, rb, k)
    out[1], out[2] = cx + cos(t) * r, cy + sin(t) * r
    local d, l = E.from(door, out[1], out[2])
    if d < E.NEAR then out[1], out[2] = E.at(door, E.NEAR, l) end
    return out
end

function E:_sound(name, door)
    if not self.port.sound then return end
    local x, y = E.at(door, 0, E.HANDLE)
    pcall(self.port.sound, name, x, y, door.z + 1.05)
end

-- One tick. Returns nil while nothing special happens, "cut" on the tick he was moved, "done" at the end, or "failed"
-- and why: before the cut he is where he was; after it he is at the other door.
function E:step(dt)
    local j, P = self.job, self.port
    if not j then return "failed", "no passage" end
    local ok, a, b = pcall(self._step, self, j, P, dt)
    if ok then
        if a == "failed" then self:_drop(b) end
        return a, b
    end
    self.faults = self.faults + 1
    self.log("VCL|ENTRY|ERROR|" .. self.faults .. "|" .. tostring(a))
    self:_drop("error")
    return "failed", "error"
end

function E:_step(j, P, dt)
    j.t = j.t + dt
    if j.phase == "load" then
        if not P.ready(j.clip) then
            if j.t > E.WAIT then return "failed", "gesture not read" end
            return nil
        end
        if not j.real then
            if not P.view_on() then return "failed", "no view" end
            j.eye = { P.view_now() }
            if type(j.eye[7]) ~= "number" then return "failed", "no view" end
        end
        -- He could still walk while the gesture was read.
        if not self:_stands(j, j.from, 2.6, 1.6) then return "failed", "moved" end
        -- Where the clip starts: where he stands, when that is in its range.
        if j.pass then
            j.t0, j.d0 = j.clip.t0, j.clip.d
        else
            j.t0 = max(E.T0, min(E.T1, E.time_at(E.PLANE - j.d)))
            j.d0 = E.PLANE - E.adv(j.t0)
        end
        j.turn = delta(j.h, j.from.h)
        j.need = max(E.PLACE, abs(j.d0 - j.d) / 1.6, abs(j.line - j.l) / 1.6, abs(j.turn) / E.SPIN)
        j.phase, j.t = "place", 0
        return nil
    end
    if j.phase == "place" then
        local k = smooth(j.t / j.need)
        local x, y = E.at(j.from, lerp(j.d, j.d0, k), lerp(j.l, j.line, k))
        P.put(x, y, j.z, j.h + j.turn * k)
        if not j.real then
            local v = around(j.eye, { closeup(j.from) }, x, y, j.from, k * 0.6)
            P.view(v[1], v[2], v[3], v[4], v[5], v[6], v[7])
        end
        if j.t >= j.need then
            P.play(j.clip, j.t0 / j.len, j.rate)
            j.phase, j.t, j.clock = "hand", 0, j.t0
        end
        return nil
    end
    j.clock = j.clock + dt * j.rate
    j.age = j.age + dt
    if j.age > 0.4 and j.clock < j.stop - 0.1 and not P.playing(j.clip) then
        return "failed", "the game stopped the gesture"
    end
    if j.phase == "hand" then
        local span = min(1.1, (j.cut - 0.06 - j.t0) / j.rate)
        if not j.real then
            local cx, cy = P.where()
            local v = around(j.eye, { closeup(j.from) }, cx, cy, j.from, lerp(0.6, 1, smooth(j.t / max(0.05, span))))
            P.view(v[1], v[2], v[3], v[4], v[5], v[6], v[7])
        end
        if j.pass and j.clock >= j.clip.reader and not j.badge then
            j.badge = true
            self:_sound("unlock", j.from)
        end
        if j.clock >= j.latch - 0.10 and not j.heard then
            j.heard = true
            self:_sound("handle", j.from)
        end
        if j.kind == "out" and not j.real and j.clock > E.SWING[1][1] then
            if not j.soft then j.leaf.solid(false) j.soft = true end
            j.leaf.turn(-min(E.AJAR, E.angle(j.clock)))
        end
        if j.clock >= j.cut then
            local x, y, z = P.where()
            local d, l = E.from(j.from, x, y)
            if j.real then
                j.leaf.solid(false)
                j.phase, j.t, j.floor, j.last = "through", 0, z, { d = d, l = l }
                self:_after(j, P)
                return "cut"
            end
            local turn = delta(j.from.h, j.to.h)
            if j.kind == "out" then d = -E.OUTSIDE end
            j.leaf.solid(false)
            x, y = E.at(j.to, d, l)
            z = j.to.z + (z - j.from.z)
            if abs(turn) > E.TURN then
                P.put(x, y, z, j.to.h)
                P.play(j.clip, j.clock / j.len, j.rate)
                j.age = 0
            else
                P.shift(x, y, z)
            end
            j.phase, j.t, j.floor = "through", 0, z
            j.last = { d = d, l = l }
            self:_after(j, P)
            return "cut"
        end
        return nil
    end
    -- Through: he walks on by himself, the view opens.
    if j.phase == "through" then
        local x, y, z = P.where()
        if type(x) ~= "number" then return "failed", "no player" end
        if z < j.floor - 0.6 then return "failed", "no floor" end
        j.last.d, j.last.l = E.from(j.to, x, y)
        self:_after(j, P)
        local over = (j.real or j.kind == "in") and j.stop or j.cut + 0.75
        if j.clock >= over or (j.real or j.kind == "in") and j.age > 0.6 and not P.playing(j.clip) then
            P.stop(j.clip, 0.25)
            if not j.real then P.view_off(E.BACK) end
            local wide = E.angle(j.clock - j.late)
            self.closing = { leaf = j.leaf, door = j.to, t = -0.8, watch = (j.real or j.kind == "in") and (j.real and 0.7 or 3) or nil, from = j.kind == "in" and wide or j.real and -wide or -E.AJAR }
            self.job = nil
            self.warm = j.kind == "in" and math.huge or self.clock + E.AHEAD
            return "done"
        end
        return nil
    end
    return "failed", "phase"
end

-- The view after the cut, and the leaf.
function E:_after(j, P)
    if j.real then
        -- The door of a home on site opens the way he walks: into the room, or out to the street.
        j.leaf.turn((j.kind == "in" and 1 or -1) * E.angle(j.clock - j.late))
        return
    end
    if j.kind == "in" then
        j.leaf.turn(E.angle(j.clock - j.late))
        local near = { closeup(j.to) }
        local far = { follow(j.to, j.last.d, j.last.l, j.to.z, j.to.z + E.CEILING - 0.25) }
        local v = blend(near, far, smooth(j.t / 0.75))
        P.view(v[1], v[2], v[3], v[4], v[5], v[6], v[7])
    else
        -- In the street: behind him, along the wall of the door, as near as the place allows.
        local x, y = E.at(j.to, j.last.d + 0.28, j.last.l - 1.0)
        local tx, ty = E.at(j.to, j.last.d - 2.5, E.LINE)
        if not j.street then
            local hx, hy = E.at(j.to, j.last.d, j.last.l)
            local ok, wx, wy = pcall(P.ray, hx, hy, j.to.z + 1.6, x, y, j.to.z + 1.6)
            j.street = ok and wx and 0.45 or 1
        end
        x, y = E.at(j.to, j.last.d + 0.28, j.last.l - 1.0 * j.street)
        P.view(x, y, j.to.z + 1.62, tx, ty, j.to.z + 1.4, 50)
    end
end

-- The gestures of a door are read before he presses the key: the first one took more than 1.5 s, and he went in by the fade (seen
-- in game on 27 Dec 2026).
-- The home looks for its street door once only: who came back to it, or stayed before it, later than E.AHEAD had them read too late
-- (27 Dec 2026, "gesture not read" at the first way in).
function E:_near()
    local ok, x, y, z = pcall(self.port.where)
    if not ok or type(x) ~= "number" then return false end
    for _, f in pairs(self.doors) do
        if abs(f.fx - x) < E.CLOSEBY and abs(f.fy - y) < E.CLOSEBY and abs(f.fz - z) < E.CLOSEBY then return true end
    end
    return false
end
function E:_ahead()
    if self.clock < self.ask_at or self.job or self.trying then return end
    if self.clock >= self.warm and not self:_near() then
        self.ask_at = self.clock + E.ASK
        return
    end
    self.ask_at, self.ask = self.clock + E.ASK, self.ask % 3 + 1
    pcall(self.port.ready, self.ask == 1 and E.CLIPS[1] or self.ask == 2 and E.CLIPS[-1] or E.PASS)
end

-- The leaf closes by itself behind him: it has no collision until it is shut.
function E:tick(dt)
    self.clock = self.clock + dt
    self:_ahead()
    if self.trying then
        local ok, err = pcall(self._try, self, dt)
        if not ok then
            pcall(self.port.stop, self.trying and self.trying.clip or {}, 0.15)
            self.trying = nil
            self.log("VCL|ENTRY|ERROR|try|" .. tostring(err))
        end
    end
    local c = self.closing
    if not c or self.job then return end
    c.t = c.t + dt
    if c.watch and c.t > -0.3 then
        -- Never shut on him, nor behind him in the vestibule: it waits, and opens again.
        local okW, x, y = pcall(self.port.where)
        if okW and type(x) == "number" then
            local d, l = E.from(c.door, x, y)
            if d > -0.6 and d < c.watch and l > -0.35 and l < E.WIDTH + 0.35 then c.t = max(-0.3, c.t - 3 * dt) end
        end
    end
    local ok, err = pcall(function()
        c.leaf.turn(c.from * (1 - smooth(max(0, c.t) / E.CLOSE)))
        if c.t >= E.CLOSE then
            c.leaf.solid(true)
            self:_sound("close", c.door)
        end
    end)
    if not ok then self.log("VCL|ENTRY|ERROR|leaf|" .. tostring(err)) end
    if c.t >= E.CLOSE or not ok then self.closing = nil end
end

-- Gives everything back at once: the gesture, the view, the leaf.
function E:_drop(why)
    local j, P = self.job, self.port
    self.job = nil
    if not j then return end
    pcall(P.stop, j.clip, 0.15)
    if not j.real then pcall(P.view_off, 0) end
    pcall(j.leaf.turn, 0)
    pcall(j.leaf.solid, true)
    self.closing = nil
    self.log("VCL|ENTRY|FAILED|" .. j.kind .. "|" .. j.phase .. "|" .. tostring(why))
    -- He goes in by the fade: he will want to come out.
    if j.kind == "in" and not j.real then self.warm = math.huge end
    -- A slow disk is no fault of the gesture: it is asked for again, and will be there next time.
    if why ~= "asked" and why ~= "moved" and why ~= "gesture not read" then
        self.fails = (self.fails or 0) + 1
        if self.fails >= E.FAULTS then
            self.off = true
            self.log("VCL|ENTRY|OFF|the short fade is used until the script starts again")
        end
    end
end
function E:cancel()
    if self.trying then
        pcall(self.port.stop, self.trying.clip, 0.15)
        self.trying = nil
    end
    self:_drop("asked")
end

return E
