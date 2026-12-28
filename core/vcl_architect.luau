-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL Architect: partition walls the player adds inside a property he owns. Logic only: no game call.
--
-- A wall is kept as a DESCRIPTION, in the property's own frame (metres, x right, y forward, z up):
--   { x1, y1, x2, y2, z, style = "a".."m", openings = { { at, width, door = nil or { model, hinge, swing, open } }, ... } }
-- and is turned into panels only when it has to be shown. The game cannot resize an object, so a wall is an
-- assembly of fixed panels of the game (partition family, 3.6 m high, 0.22 m thick, pivot at mid-length on
-- the floor): panels are spread evenly along each solid run and overlap where the run is not a multiple of
-- their length. An opening is a full-height gap between two runs.
-- Styles "h" to "m" are the finished ones of vcl_finishes (paint, stone, wood, slats, glass), made for finished rooms
-- (2.78 m high): a painted wall gets a real doorway with its lintel where it has an opening, the others a dark frame.
--
-- The entities are the business of a second vcl_furniture_runtime, which reads :list() and :version() exactly
-- as it does for furniture. Walls live in their own save blocks (two slots, A and B, written in turn), so a
-- full or damaged wall store can never cost the player a piece of furniture, a property or a dollar.
-- Common subset of Luau and Lua 5.1. Tested outside the game.

local G = require("vcl_geometry")
local Finish = require("vcl_finishes")

local A = {}
A.__index = A

-- Panels by length, longest first. `seen`: this very family was seen standing and solid in the game by this
-- project (the first room builder uses it); the others were not seen there yet.
A.FAMILIES = {
    { length = 3.0, model = "prefab_am_wall_partition_02", letters = "abcdefg", seen = true },
    { length = 1.5, model = "prefab_am_wall_partition_01", letters = "bcdefg", seen = false },
}
A.BARE = "abcdefg"            -- building-site panels
A.STYLES = "abcdefg"          -- every style, the finished ones after the bare ones
for _, p in ipairs(Finish.PARTITIONS) do A.STYLES = A.STYLES .. p.letter end
A.HEIGHT = 3.6
A.THICK = 0.22
A.MIN_LENGTH = 1.5            -- the shortest panel: nothing shorter can be built
A.MAX_LENGTH = 40
A.MIN_OPENING = 0.6
A.MAX_OPENINGS = 4
A.MAX_WALLS = 60              -- per property
A.BYTES = 3900                -- of one 4096-byte save block
A.TAG = "VCLA1"
A.STAGGER = 0.02              -- every other panel steps aside by this much, so overlapping faces do not flicker

-- The doors an opening may be given (vcl_inner_doors says what they are). The save keeps a door as its NUMBER in this
-- list: only ever add at the end. A number this version does not know is kept as "?12" and written back unchanged.
A.DOOR_MODELS = { "oak", "white", "modern", "wide", "wide_panes", "dark", "dark_tall", "glass", "bath", "slim", "dark_narrow", "dark_medium", "slide" }
A.HINGES = { "left", "right" }          -- left: at the end of the opening nearer the wall's first point
A.SWINGS = { "in", "out", "both" }      -- in: towards the left of the wall, walked from its first point to its second
-- "slide" slides along the face of the wall instead of turning. hinge: the end of the opening it goes to when it opens ;
-- swing: the face it slides on ("both" counts as "in").

-- What the wall has to know of a leaf to come up to it (the same sizes as in vcl_inner_doors, D.MODELS): framed: it has a
-- frame of its own where the opening is wide enough ; deep: it stands in the dark frame of the finished partitions.
A.LEAVES = {
    oak = { w = 1.1, framed = true }, white = { w = 1.1, framed = true }, modern = { w = 1.1, framed = true }, dark = { w = 1.1, framed = true },
    glass = { w = 1.1, framed = true }, bath = { w = 1.1, framed = true }, wide = { w = 1.3 }, wide_panes = { w = 1.3 }, slim = { w = 0.825 },
    dark_tall = { w = 1.1, deep = true }, dark_narrow = { w = 0.9 }, dark_medium = { w = 0.973 }, slide = { slides = true },
}
A.EDGE = 0.004                -- metres between a leaf and the wall that comes up to it
A.FRAMED = 1.21               -- between the ends of a wall that go 5 mm into the frame of a leaf (1.22 m)

local floor, ceil, abs = math.floor, math.ceil, math.abs
local function cm(v) return floor(v * 100 + 0.5) end
local function r2(v) return floor(v * 100 + 0.5) / 100 end
local function num(v) return type(v) == "number" and v == v and v > -1e5 and v < 1e5 end

local function length_of(w)
    local dx, dy = w.x2 - w.x1, w.y2 - w.y1
    return math.sqrt(dx * dx + dy * dy)
end
A.length = length_of

local function index_of(list, v)
    for i, x in ipairs(list) do if x == v then return i end end
    return nil
end
local function door_number(model)
    if type(model) ~= "string" then return nil end
    return index_of(A.DOOR_MODELS, model) or tonumber(model:match("^%?(%d%d?)$"))
end

-- The door of an opening with all its parts (hinge left, swing in, closed unless said otherwise), or nil when it is
-- not a door this version can keep.
function A.door(d)
    if type(d) ~= "table" or not door_number(d.model) then return nil end
    local hinge, swing = d.hinge or "left", d.swing or "in"
    if not index_of(A.HINGES, hinge) or not index_of(A.SWINGS, swing) then return nil end
    return { model = d.model, hinge = hinge, swing = swing, open = d.open == true }
end

-- The wall as the save keeps it: whole centimetres, openings in order.
function A.normalize(w)
    local out = { x1 = r2(w.x1), y1 = r2(w.y1), x2 = r2(w.x2), y2 = r2(w.y2), z = r2(w.z or 0),
        style = w.style or "a", openings = {} }
    for i, o in ipairs(w.openings or {}) do out.openings[i] = { at = r2(o.at), width = r2(o.width), door = A.door(o.door) } end
    table.sort(out.openings, function(a, b) return a.at < b.at end)
    return out
end

-- The solid stretches of a wall, as distances from its first end: { { a, b }, ... }.
function A.runs(w)
    local L, at, out = length_of(w), 0, {}
    for _, o in ipairs(w.openings or {}) do
        if o.at > at + 1e-6 then out[#out + 1] = { at, o.at } end
        at = o.at + o.width
    end
    if L > at + 1e-6 then out[#out + 1] = { at, L } end
    return out
end

-- The leaf an opening really gets once the wall is built, or nil: no door, one this version does not know, or too large.
-- finished: the wall has the dark frames of vcl_finishes round its openings.
local function dark_frame(width)
    for _, f in ipairs(Finish.FRAMES) do if width >= f.from and width <= f.to then return f end end
    return nil
end
function A.leaf(o, finished)
    local d = A.door(o.door)
    local leaf = d and A.LEAVES[d.model]
    if not leaf or leaf.slides then return leaf end
    if leaf.w > (finished and dark_frame(o.width) and 1.1 or o.width) + 0.012 then return nil end
    return leaf
end
-- The dark frame round an opening: by its width when it has no door ; with one, only round the leaf made for it.
function A.frame(o, finished)
    if not finished then return nil end
    local leaf = A.leaf(o, finished)
    if not leaf then return dark_frame(o.width) end
    return leaf.deep and (dark_frame(o.width) or Finish.FRAMES[1]) or nil
end
-- What a wall leaves open for an opening, from its first end: from, to. Without a door, the opening as it was drawn. With
-- one, the wall comes up to the leaf, or into its frame, so that no hole stays beside it: in the middle of the opening, or
-- at the end of it where the wall itself ends. (A painted wall has the doorway of its own piece instead.)
function A.doorway(w, o, finished)
    local from, to = o.at, o.at + o.width
    local leaf = A.leaf(o, finished)
    if not leaf or leaf.slides then return from, to end
    local frame = A.frame(o, finished)
    local want = leaf.w + 2 * A.EDGE
    if frame then want = Finish.FRAMES_WIDE[index_of(Finish.FRAMES, frame)] - 0.01 elseif leaf.framed and o.width >= 1.05 then want = A.FRAMED end
    if want >= o.width and leaf.w <= o.width + 0.012 then return from, to end
    local first, last = from < 0.005, to > length_of(w) - 0.005
    if first and not last then return from, from + want end
    if last and not first then return to - want, to end
    local c = (from + to) / 2
    return c - want / 2, c + want / 2
end
-- The solid stretches of a wall as it is built, up to its doors (see A.doorway).
function A.stretches(w, finished)
    local L, at, out = length_of(w), 0, {}
    for _, o in ipairs(w.openings or {}) do
        local from, to = A.doorway(w, o, finished)
        if from > at + 1e-6 then out[#out + 1] = { at, from } end
        at = to
    end
    if L > at + 1e-6 then out[#out + 1] = { at, L } end
    return out
end
local function doored(w, finished)
    for _, o in ipairs(w.openings or {}) do
        local from, to = A.doorway(w, o, finished)
        if abs(to - from - o.width) > 1e-6 then return true end
    end
    return false
end

-- True, or nil and a code: "damaged", "too_short", "too_long", "bad_style", "bad_opening", "bad_door", "short_run".
function A.check(w)
    if type(w) ~= "table" or not (num(w.x1) and num(w.y1) and num(w.x2) and num(w.y2) and num(w.z or 0)) then
        return nil, "damaged"
    end
    local L = length_of(w)
    if L < A.MIN_LENGTH - 0.005 then return nil, "too_short" end
    if L > A.MAX_LENGTH then return nil, "too_long" end
    if type(w.style) ~= "string" or #w.style ~= 1 or not A.STYLES:find(w.style, 1, true) then return nil, "bad_style" end
    local list = w.openings or {}
    if type(list) ~= "table" or #list > A.MAX_OPENINGS then return nil, "bad_opening" end
    local at = 0
    for _, o in ipairs(list) do
        if type(o) ~= "table" or not (num(o.at) and num(o.width)) then return nil, "damaged" end
        if o.width < A.MIN_OPENING - 0.005 or o.at < at - 0.005 or o.at + o.width > L + 0.005 then return nil, "bad_opening" end
        if o.door ~= nil and not A.door(o.door) then return nil, "bad_door" end
        at = o.at + o.width
    end
    for _, run in ipairs(A.runs(w)) do
        if run[2] - run[1] < A.MIN_LENGTH - 0.005 then return nil, "short_run" end
    end
    return true
end

local function model_of(family, style)
    if family.letters:find(style, 1, true) then return family.model .. style end
    return family.model .. family.letters:sub(1, 1)
end

-- Finished walls -------------------------------------------------------------------------------------------
-- put(s, n, yaw, model, up): a piece at s metres along the wall and n beside it, turned by yaw degrees from it.

-- Which ends of the wall touch the outline of the room (room = { w, d }, as vcl_shell: x from -w/2 to w/2, y from 0
-- to d): there, what a painted piece has too much goes through the outer wall and is never seen.
A.TOUCH = 0.3
local function anchored(w, room)
    if type(room) ~= "table" or not (room.w and room.d) then return false, false end
    local L = length_of(w)
    local ux, uy = (w.x2 - w.x1) / L, (w.y2 - w.y1) / L
    local function out(x, y, dx, dy)
        return x <= -room.w / 2 + A.TOUCH and dx < -0.5 or x >= room.w / 2 - A.TOUCH and dx > 0.5
            or y <= A.TOUCH and dy < -0.5 or y >= room.d - A.TOUCH and dy > 0.5
    end
    return out(w.x1, w.y1, -ux, -uy), out(w.x2, w.y2, ux, uy)
end

-- A painted wall. Every opening of about a door's width becomes the doorway of one piece; nil when some stretch is
-- too short for these pieces (the caller then uses another finish).
local function painted(w, room, model, put)
    local P, L = Finish.PAINT, length_of(w)
    local first, last = anchored(w, room)
    local start, stop = first and -math.huge or 0, last and math.huge or L
    local mid = (P.plain + P.open) / 2
    local doors = {}
    for i, o in ipairs(w.openings or {}) do
        if o.width > 1.5 then return nil end
        local c = o.at + o.width / 2
        doors[i] = { from = c - P.doorway / 2, to = c + P.doorway / 2, c = c }
    end
    local lo, a = start, 0          -- how far pieces may reach back, and where the wall still has to be covered from
    local pieces = {}
    for i = 1, #doors + 1 do
        local d = doors[i]
        local hi, b = d and d.from or stop, d and d.from or L
        local after = nil
        if d then
            local limit = doors[i + 1] and doors[i + 1].from or stop
            -- The piece whose doorway this is, one way or the other round, inside what is free on both sides.
            local n0, n1 = d.c - mid + P.from, d.c - mid + P.over
            local f0, f1 = d.c + mid - P.over, d.c + mid - P.from
            if n0 >= lo - 0.02 and n1 <= limit + 0.02 then
                pieces[#pieces + 1] = { at = d.c - mid, flip = false }
                b, after = math.min(b, n0), d.c - mid + P.to
            elseif f0 >= lo - 0.02 and f1 <= limit + 0.02 then
                pieces[#pieces + 1] = { at = d.c + mid, flip = true }
                b, after = math.min(b, d.c + mid - P.to), f1
            else
                return nil
            end
        end
        if b > a + 0.004 then
            local fill = Finish.paint(a, b, lo, hi)
            if not fill then return nil end
            for _, p in ipairs(fill) do pieces[#pieces + 1] = p end
        end
        if d then lo, a = d.to, after end
    end
    for _, p in ipairs(pieces) do put(p.at, 0, p.flip and 180 or 0, model, -P.low) end
    return true
end

-- Panels standing back to back along every solid run, and a frame round the openings it fits.
local function leaved(w, part, put)
    for _, run in ipairs(A.stretches(w, true)) do
        local len = run[2] - run[1]
        local leaf = part.leaves[#part.leaves]
        for _, l in ipairs(part.leaves) do
            if len >= l.w - 0.005 then leaf = l break end
        end
        local m = type(leaf.slab) == "table" and leaf.slab or Finish.SLABS[leaf.slab]
        local n = math.max(1, ceil(len / leaf.w - 0.004))
        for k = 0, n - 1 do
            local from = run[1] + (n > 1 and k * (len - leaf.w) / (n - 1) or (len - leaf.w) / 2)
            -- Where two panels overlap, the second is 3 mm behind, so that the two faces never flicker.
            local step = (n * leaf.w > len + 0.01) and (k % 2) * 0.003 or 0
            if part.both then
                put(from - m.lo[1], step, 0, m.model, -m.lo[3])
            elseif m.along == "y" then
                local t = m.hi[1] - math.min(m.lo[1], 0)
                put(from + m.hi[2], t - step - m.hi[1], 90, m.model, -m.lo[3])        -- shown side to the left
                put(from - m.lo[2], -(t - step - m.hi[1]), -90, m.model, -m.lo[3])    -- and to the right
            else
                local t = m.hi[2] - m.lo[2]
                put(from - m.lo[1], t - step - m.hi[2], 0, m.model, -m.lo[3])
                put(from + m.hi[1], -(t - step - m.hi[2]), 180, m.model, -m.lo[3])
            end
        end
    end
    for _, o in ipairs(w.openings or {}) do
        local f = A.frame(o, true)
        if f then
            local from, to = A.doorway(w, o, true)
            put((from == o.at and to == o.at + o.width) and o.at + o.width / 2 or (from + to) / 2, f.y, 0, f.model, 0)
        end
    end
end

-- What stops a person in a wall whose own pieces do not: panels that are not drawn, along every solid stretch, never
-- in a doorway. real: the doorway of a painted wall is wider or narrower than the opening it stands for.
local function cored(w, room, real, put)
    local L = length_of(w)
    local first, last = anchored(w, room)
    local at, runs = 0, {}
    for _, o in ipairs(w.openings or {}) do
        local from, to = A.doorway(w, o, true)
        local c, half = o.at + o.width / 2, (real and Finish.PAINT.doorway or o.width) / 2
        if real or (from == o.at and to == o.at + o.width) then from, to = c - half, c + half end
        runs[#runs + 1] = { at, from }
        at = to
    end
    runs[#runs + 1] = { at, L }
    for i, run in ipairs(runs) do
        local len = run[2] - run[1]
        local core = Finish.CORES[#Finish.CORES]
        for _, c in ipairs(Finish.CORES) do
            if len >= c.w - 0.005 then core = c break end
        end
        if len > 0.05 then
            local n = math.max(1, ceil(len / core.w - 0.004))
            for k = 0, n - 1 do
                local from = run[1] + (n > 1 and k * (len - core.w) / (n - 1) or 0)
                -- Longer than the stretch: what is too long goes away from the doorway.
                if len < core.w then from = (i == 1 and #runs > 1) and run[2] - core.w or (i == #runs) and run[1] or run[1] + (len - core.w) / 2 end
                if #runs == 1 and len < core.w then from = run[1] + (last and 0 or first and len - core.w or (len - core.w) / 2) end
                put(from + core.w / 2, (k % 2) * 0.01, 0, core.model, 0, true)
            end
        end
    end
end

-- Panels stand on whole centimetres ; beside a door that would leave a line of light, so there to the millimetre.
function A.near(w, finished)
    return doored(w, finished) and function(v) return floor(v * 1000 + 0.5) / 1000 end or r2
end

local function finished(w, room)
    local part = Finish.partition(w.style)
    if not part then return nil end
    local L = length_of(w)
    local ux, uy = (w.x2 - w.x1) / L, (w.y2 - w.y1) / L
    local angle = G.deg(math.atan2(uy, ux))
    local out = {}
    local near = part.paint and r2 or A.near(w, true)
    local function put(s, n, yaw, model, up, hidden)
        out[#out + 1] = { hidden = hidden or nil, model = model, x = near(w.x1 + ux * s - uy * n), y = near(w.y1 + uy * s + ux * n), z = (w.z or 0) + (up or 0),
            angle = floor((angle + yaw) * 10 + 0.5) / 10 % 360, seen = true }
    end
    if part.paint then
        if painted(w, room, Finish.PAINT.models[part.paint], put) then
            cored(w, room, true, put)
            return out, part, true
        end
        near = A.near(w, true)
        -- Too short for the painted pieces: white slats where they fit, else pale stone.
        local short = false
        for _, run in ipairs(A.runs(w)) do if run[2] - run[1] < 1.99 then short = true end end
        part = Finish.partition(short and "i" or "k")
    end
    -- Panels longer than a stretch would stand out into the openings: pale stone, whose panels are the shortest.
    local least = part.leaves[#part.leaves].w
    for _, run in ipairs(A.runs(w)) do if run[2] - run[1] < least - 0.02 then part = Finish.partition("i") end end
    leaved(w, part, put)
    if part.core then cored(w, room, false, put) end
    return out, part, false
end

-- Wall -> its panels, in the property's frame: { { model, x, y, z, angle (degrees), seen }, ... }.
-- A panel's long side follows the wall; `angle` is the heading of the panel in the frame. hidden: not drawn, only solid.
-- room (optional): { w, d } of a room of our own, so that finished walls may end in its outer walls.
-- Also returns the partition of vcl_finishes really built (nil: site panels), and whether it is made of painted pieces.
function A.expand(w, room)
    local done, part, painted_one = finished(w, room)
    if done then return done, part, painted_one end
    local L = length_of(w)
    local ux, uy = (w.x2 - w.x1) / L, (w.y2 - w.y1) / L
    local angle = floor(G.deg(G.norm(math.atan2(uy, ux))) * 10 + 0.5) / 10 % 360
    local out, near = {}, A.near(w, false)
    for _, run in ipairs(A.stretches(w, false)) do
        local len = run[2] - run[1]
        local family = A.FAMILIES[#A.FAMILIES]
        for _, f in ipairs(A.FAMILIES) do
            if len >= f.length - 0.005 then family = f break end
        end
        local n = math.max(1, ceil(len / family.length - 1e-6))
        for k = 0, n - 1 do
            local c = run[1] + family.length / 2 + (n > 1 and k * (len - family.length) / (n - 1) or 0)
            local side = (k % 2) * A.STAGGER
            out[#out + 1] = { model = model_of(family, w.style), x = near(w.x1 + ux * c - uy * side),
                y = near(w.y1 + uy * c + ux * side), z = r2(w.z or 0), angle = angle, seen = family.seen }
        end
    end
    return out
end

-- Floor area, in square metres, of a closed outline given as points { { x, y }, ... } (shoelace).
function A.area(points)
    local s = 0
    for i = 1, #points do
        local a, b = points[i], points[i % #points + 1]
        s = s + a[1] * b[2] - b[1] * a[2]
    end
    return abs(s) / 2
end

-- Text -------------------------------------------------------------------------------------------------
-- One line per property: id <tab> wall;wall;...   A wall: x1,y1,x2,y2,z,style[,at,width...] in centimetres.
-- A door, sliding or not, is written behind the decimal point of its opening's width, as "120.0NNFFC": NN its number in A.DOOR_MODELS, FF
-- hinge, swing and open, C a check digit. A version that knows nothing of doors reads 120.0... centimetres, which it
-- rounds to 120: it loads every wall, the checksum (which leaves doors out) is right, and only the doors are lost if it
-- writes. A door that cannot be read costs the door, never the wall.

local function check_digit(number, flags, at, width) return (number * 7 + flags * 3 + at + width) % 10 end
local function door_text(o)
    local d = A.door(o.door)
    if not d then return "" end
    local number = door_number(d.model)
    local flags = (index_of(A.HINGES, d.hinge) - 1) + 2 * (index_of(A.SWINGS, d.swing) - 1) + (d.open and 6 or 0)
    return string.format(".0%02d%02d%d", number, flags, check_digit(number, flags, cm(o.at), cm(o.width)))
end
-- The text of a width -> the width (a number) and its door, or nil.
local function read_width(text, at)
    local whole, number, flags, digit = text:match("^(%d+)%.0(%d%d)(%d%d)(%d)$")
    if not whole then return tonumber(text), nil end
    local width = tonumber(whole)
    number, flags = tonumber(number), tonumber(flags)
    if flags > 11 or tonumber(digit) ~= check_digit(number, flags, at, width) then return width, nil end
    return width, { model = A.DOOR_MODELS[number] or ("?" .. number), hinge = A.HINGES[flags % 2 + 1],
        swing = A.SWINGS[floor(flags / 2) % 3 + 1], open = flags >= 6 }
end

-- bare: without the doors (what tells two walls apart).
local function wall_text(w, bare)
    local t = { cm(w.x1), cm(w.y1), cm(w.x2), cm(w.y2), cm(w.z or 0), w.style }
    for _, o in ipairs(w.openings or {}) do
        t[#t + 1] = cm(o.at)
        t[#t + 1] = cm(o.width) .. (bare and "" or door_text(o))
    end
    return table.concat(t, ",")
end

local function sum_wall(w, s)
    s = (s * 31 + cm(w.x1) + 3 * cm(w.y1) + 5 * cm(w.x2) + 7 * cm(w.y2) + 11 * cm(w.z or 0) + string.byte(w.style)) % 2147483647
    for _, o in ipairs(w.openings or {}) do s = (s * 31 + cm(o.at) + 13 * cm(o.width)) % 2147483647 end
    return s
end

-- doc = { props = { [id] = { walls = { ... } } } } -> text, checksum
function A.encode(doc)
    local ids = {}
    for id, p in pairs(doc.props) do
        if #p.walls > 0 then ids[#ids + 1] = id end
    end
    table.sort(ids)
    local lines, sum = {}, 7
    for _, id in ipairs(ids) do
        if id:find("[%c|;]") then return nil, "bad_id" end
        local parts = {}
        for i, w in ipairs(doc.props[id].walls) do
            parts[i] = wall_text(w)
            sum = sum_wall(w, sum)
        end
        lines[#lines + 1] = id .. "\t" .. table.concat(parts, ";")
    end
    return table.concat(lines, "\n"), sum
end

local function split(text, sep)
    local out, from = {}, 1
    while true do
        local at = text:find(sep, from, true)
        if not at then
            out[#out + 1] = text:sub(from)
            return out
        end
        out[#out + 1] = text:sub(from, at - 1)
        from = at + 1
    end
end

-- text -> doc, checksum ; or nil, "corrupt"
function A.decode(text)
    local doc, sum = { props = {} }, 7
    if text == "" then return doc, sum end
    local ids = {}
    for _, line in ipairs(split(text, "\n")) do
        local tab = line:find("\t", 1, true)
        if not tab then return nil, "corrupt" end
        local id, walls = line:sub(1, tab - 1), {}
        if id == "" or doc.props[id] then return nil, "corrupt" end
        for _, part in ipairs(split(line:sub(tab + 1), ";")) do
            local f = split(part, ",")
            if #f < 6 or (#f - 6) % 2 ~= 0 then return nil, "corrupt" end
            local v, doors = {}, {}
            for i = 1, #f do
                if i ~= 6 then
                    if i >= 8 and i % 2 == 0 then v[i], doors[i] = read_width(f[i], v[i - 1]) else v[i] = tonumber(f[i]) end
                    if not v[i] then return nil, "corrupt" end
                end
            end
            local w = { x1 = v[1] / 100, y1 = v[2] / 100, x2 = v[3] / 100, y2 = v[4] / 100, z = v[5] / 100, style = f[6], openings = {} }
            for i = 7, #f, 2 do w.openings[#w.openings + 1] = { at = v[i] / 100, width = v[i + 1] / 100, door = doors[i + 1] } end
            if not A.check(w) then return nil, "corrupt" end
            walls[#walls + 1] = w
        end
        doc.props[id] = { walls = walls }
        ids[#ids + 1] = id
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
        for _, w in ipairs(doc.props[id].walls) do sum = sum_wall(w, sum) end
    end
    return doc, sum
end

-- Store ------------------------------------------------------------------------------------------------

-- opts.slots: { store, store } (vcl_ports.store: load() -> gen, payload, err ; save(gen, text) -> boolean)
-- opts.frames(id) -> { x, y, z, heading } or nil ; opts.owned(id) -> boolean ; opts.log(text)
-- opts.room(id) -> { w, d } of a room of our own, or nil
function A.new(opts)
    local self = setmetatable({}, A)
    self.slots = opts.slots
    self.frames = opts.frames
    self.owned = opts.owned
    self.room = opts.room or function() return nil end
    self.log = opts.log or function() end
    self.status = "unavailable"          -- "ok", "unavailable", "corrupt", "newer"
    self.doc = { props = {} }
    self.gen, self.rev, self.current = nil, 0, nil
    self.dirty = false
    self.versions, self.cache, self.before = {}, {}, {}
    self.clock, self.save_failures = 0, 0
    return self
end

local function read_slot(store)
    local gen, payload, err = store.load()
    if type(gen) ~= "number" or err ~= nil then return nil, "unavailable" end
    if payload == nil or payload == "" then return gen, "empty" end
    local tag, rev, sum, text = tostring(payload):match("^(%w+)|(%d+)|(%d+)|(.*)$")
    if not tag then return gen, "corrupt" end
    if tag ~= A.TAG then return gen, (tag:sub(1, 4) == "VCLA") and "newer" or "corrupt" end
    local doc, got = A.decode(text)
    if not doc or got ~= tonumber(sum) then return gen, "corrupt" end
    return gen, "ok", doc, tonumber(rev)
end

local function read(self)
    local gen, best, bad, newer = nil, nil, false, false
    for s, store in ipairs(self.slots) do
        local g, state, doc, rev = read_slot(store)
        if state == "unavailable" then
            self.status = "unavailable"
            return
        end
        if gen ~= nil and g ~= gen then
            self.status = "unavailable"          -- the save is being changed under us: next tick
            return
        end
        gen = g
        if state == "ok" then
            if not best or rev > best.rev then best = { doc = doc, rev = rev, slot = s } end
        elseif state == "newer" then newer = true
        elseif state == "corrupt" then bad = true end
    end
    self.gen = gen
    self.dirty = false
    self.cache, self.before = {}, {}
    for id in pairs(self.versions) do self.versions[id] = self.versions[id] + 1 end
    if newer then
        self.status, self.doc = "newer", { props = {} }
    elseif best then
        self.status, self.doc, self.rev, self.current = "ok", best.doc, best.rev, best.slot
        if bad then self.log("VCL|ARCH|STORE|RECOVERED|slot=" .. best.slot) end
    elseif bad then
        self.status, self.doc = "corrupt", { props = {} }
    else
        self.status, self.doc, self.rev, self.current = "ok", { props = {} }, 0, nil
    end
    local n = 0
    for _, p in pairs(self.doc.props) do n = n + #p.walls end
    self.log("VCL|ARCH|LOAD|gen=" .. tostring(gen) .. "|" .. self.status .. "|walls=" .. n)
end

-- Writes now if something changed. Returns true when nothing is left to write.
function A:flush()
    if not self.dirty then return true end
    if self.status ~= "ok" then return false end
    local text, sum = A.encode(self.doc)
    if not text then return false end
    local target = (self.current == 1) and 2 or 1
    local rev = self.rev + 1
    if self.slots[target].save(self.gen, A.TAG .. "|" .. rev .. "|" .. sum .. "|" .. text) then
        self.current, self.rev, self.dirty = target, rev, false
        self.save_failures = 0
        return true
    end
    self.save_failures = self.save_failures + 1
    if self.save_failures == 1 then self.log("VCL|ARCH|STORE|SAVE_FAILED|slot=" .. target) end
    return false
end

function A:tick(dt)
    self.clock = self.clock + (dt or 0)
    if self.clock < 0.5 and self.status == "ok" then return end
    self.clock = 0
    local gen = self.slots[1].load()
    if type(gen) ~= "number" then
        if self.status == "ok" and not self.dirty then self.status = "unavailable" end
        return
    end
    if self.status ~= "ok" and self.status ~= "corrupt" and self.status ~= "newer" or gen ~= self.gen then
        read(self)
    end
    if self.dirty then self:flush() end
end

function A:version(id) return self.versions[id] or 0 end
local function bump(self, id)
    self.versions[id] = (self.versions[id] or 0) + 1
    self.cache[id] = nil
end

-- Why nothing can be changed right now (nil when a change is possible).
function A:blocked(id)
    if self.status ~= "ok" then return self.status end
    if not self.frames(id) then return "no_frame" end
    if not self.owned(id) then return "not_owned" end
    return nil
end

-- The walls of a property (copies, in the property's frame).
function A:walls(id)
    local p, out = self.doc.props[id], {}
    for i, w in ipairs(p and p.walls or {}) do out[i] = A.normalize(w) end
    return out
end

-- How many: without a copy of each, for who asks at every tick.
function A:wall_count(id)
    local p = self.doc.props[id]
    return p and p.walls and #p.walls or 0
end

function A:usage()
    local text = A.encode(self.doc)
    return text and #text or 0, A.BYTES
end

-- Replaces ALL the walls of a property, as one step that :revert(id) takes back. Walls are checked first:
-- one bad wall refuses the whole list and nothing changes. Identical walls are kept once.
-- Returns the number kept and the number of repeats left out, or nil and a code.
function A:set_walls(id, list)
    local why = self:blocked(id)
    if why then return nil, why end
    local walls, seen, repeats = {}, {}, 0
    for _, w in ipairs(list) do
        local ok, code = A.check(w)
        if not ok then return nil, code end
        local n = A.normalize(w)
        local key = wall_text(n, true)
        if seen[key] then
            repeats = repeats + 1
            for i, o in ipairs(n.openings) do seen[key].openings[i].door = o.door or seen[key].openings[i].door end
        else
            seen[key] = n
            walls[#walls + 1] = n
        end
    end
    if #walls > A.MAX_WALLS then return nil, "limit" end
    local old = self.doc.props[id]
    self.doc.props[id] = { walls = walls }
    local text, code = A.encode(self.doc)
    if not text or #text > A.BYTES then
        self.doc.props[id] = old
        return nil, text and "too_large" or code
    end
    self.before[id] = old and old.walls or {}
    self.dirty = true
    bump(self, id)
    self.log("VCL|ARCH|SET|" .. id .. "|walls=" .. #walls .. "|repeats=" .. repeats .. "|bytes=" .. #text)
    return #walls, repeats
end

function A:add(id, w)
    local list = self:walls(id)
    list[#list + 1] = w
    return self:set_walls(id, list)
end

function A:remove(id, index)
    local list = self:walls(id)
    if not list[index] then return nil, "no_wall" end
    table.remove(list, index)
    return self:set_walls(id, list)
end

function A:clear(id) return self:set_walls(id, {}) end

-- The finish (letter of A.STYLES) most walls of a home have, or nil when it has no wall.
function A:finish(id)
    local count, best, n = {}, nil, 0
    for _, w in ipairs(self:walls(id)) do
        count[w.style] = (count[w.style] or 0) + 1
        if count[w.style] > n then best, n = w.style, count[w.style] end
    end
    return best
end

-- Gives every wall of a home the same finish, as one step that :revert(id) takes back.
-- The short panel has no "a" variant: where a wall needs it, the game model falls back to its first variant.
-- Returns the number of walls, or nil and a code ("bad_style", "none", or a code of :set_walls).
function A:restyle(id, style)
    if type(style) ~= "string" or #style ~= 1 or not A.STYLES:find(style, 1, true) then return nil, "bad_style" end
    local list = self:walls(id)
    if #list == 0 then return nil, "none" end
    for _, w in ipairs(list) do w.style = style end
    return self:set_walls(id, list)
end

-- Takes back the last :set_walls of this property (an import that went wrong, a change of mind).
function A:can_revert(id) return self.before[id] ~= nil end
function A:revert(id)
    local old = self.before[id]
    if not old then return nil, "nothing" end
    local n, code = self:set_walls(id, old)
    if n then self.before[id] = nil end
    return n, code
end

-- The property was sold: its walls go with it. Returns the count.
function A:on_sold(id)
    local p = self.doc.props[id]
    local n = p and #p.walls or 0
    if n > 0 and self.status == "ok" then
        self.doc.props[id] = nil
        self.before[id] = nil
        self.dirty = true
        bump(self, id)
        self.log("VCL|ARCH|SOLD|" .. id .. "|walls=" .. n)
    end
    return n
end

-- What the runtime shows: every panel of every wall, in WORLD values, as furniture items are
-- ({ uid, model, x, y, z, h }). A panel is named after what and where it is, so a wall that does not change
-- keeps its objects when another one is added or removed, and two panels on one spot are shown once.
function A:list(id)
    local list = self.cache[id]
    if list then return list end
    list = {}
    local p, frame = self.doc.props[id], self.frames(id)
    if p and frame and self.status == "ok" then
        local seen, room = {}, self.room(id)
        for _, w in ipairs(p.walls) do
            for _, pn in ipairs(A.expand(w, room)) do
                local uid = (pn.hidden and "~" or "") .. pn.model .. "@" .. cm(pn.x) .. "," .. cm(pn.y) .. "," .. cm(pn.z) .. "," .. floor(pn.angle * 10 + 0.5)
                if not seen[uid] then
                    seen[uid] = true
                    local x, y, z, h = G.to_world(frame, pn.x, pn.y, pn.z, G.rad(pn.angle))
                    list[#list + 1] = { uid = uid, model = pn.model, x = x, y = y, z = z, h = h, flags = 0, hidden = pn.hidden }
                end
            end
        end
    end
    self.cache[id] = list
    return list
end

-- The room of a property changed (its size or its frame): its walls are laid out again.
function A:refresh(id) bump(self, id) end

function A:count(id) return #self:list(id) end

function A:get(id, uid)
    for _, it in ipairs(self:list(id)) do
        if it.uid == uid then return it end
    end
    return nil
end

-- Properties that hold walls in this save.
function A:built()
    local out = {}
    for id, p in pairs(self.doc.props) do
        if #p.walls > 0 then out[#out + 1] = id end
    end
    table.sort(out)
    return out
end

return A
