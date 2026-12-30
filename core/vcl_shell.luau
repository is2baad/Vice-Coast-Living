-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL shell: the pieces of an empty room (walls, floor, ceiling), from nothing but a frame and two sizes.
-- No building is named here: the same list is built behind a door of a real volume (physical home) or at a
-- stand-alone anchor (remote home). Models, spacing and angles are the ones the first room builder
-- uses for its bare rooms, seen in game at The Borough; this module only computes, the caller spawns.
-- Common subset of Luau and Lua 5.1.

local Finish = require("vcl_finishes")
local Lighting = require("vcl_lighting")
local Windows = require("vcl_windows")

local Shell = {}

Shell.WALL = { name = "prefab_am_wall_partition_02a", w = 3, h = 3.6, clear = 3.15, front = -1 }
Shell.FLOOR = { name = "prop_am_code_block_5x5", size = 5 }
-- The ceiling lamps. Chosen in game on 24 Dec 2026 among eight ceiling lights of the game hung in turn in a
-- closed room: this panel lights the walls and the floor evenly, four of them for 8 x 7 m. A light drawn by
-- script (DRAW_LIGHT_WITH_RANGE) left the same room almost black.
Shell.LAMP = { name = "prop_am_light_panel_led_01a", drop = 0.07, across = 4, deep = 3.5, most = 24 }
Shell.MIN = 3           -- metres, each way
Shell.MAX = 25
-- Objects one room may be made of. A finished room of 25 x 25 m would take 436, before any furniture; the game has a
-- fixed store of objects (see vcl_remote_runtime). Over this, the trim is left out, then the ceiling is kept plain, then
-- the floor.
Shell.MOST = 200
Shell.HEIGHT = Shell.WALL.clear
Shell.SKIN = 0.106      -- how far a side or back panel stands outside the room's edge
Shell.FLOOR_DROP = 0.12 -- the slab's top stands this far above its origin
Shell.STAND = 1.0       -- a standing person's origin above the floor

local function round(v, step) return math.floor(v / step + 0.5) * step end

-- frame = { x, y, z, heading }: the middle of the front wall on the floor, and the way INTO the room
-- (radians, 0 = the game's north, turning left). Returns the unit vectors the builder works with.
-- Asked several times a tick for frames that do not move (a lift, a parking): the answer of a frame is kept with it, and another one is made
-- when its numbers changed. It is not to be written in: another may hold it.
local kept = setmetatable({}, { __mode = "k" })
function Shell.axes(frame)
    local x, y, z, heading = frame.x, frame.y, frame.z, frame.heading
    local ax = kept[frame]
    if ax and ax.ox == x and ax.oy == y and ax.oz == z and ax.heading == heading then return ax end
    local ux, uy = -math.sin(heading), math.cos(heading)
    ax = { ox = x, oy = y, oz = z, ux = ux, uy = uy, angle = math.atan2(-ux, uy), heading = heading }
    kept[frame] = ax
    return ax
end

-- A point of the room (across: right is positive; deep: into the room; up) in the world.
function Shell.world(ax, across, deep, up)
    return ax.ox + across * ax.uy + deep * ax.ux, ax.oy - across * ax.ux + deep * ax.uy, ax.oz + (up or 0)
end

-- The world point back in the room's own measures: across, deep, up.
function Shell.room(ax, x, y, z)
    local dx, dy = x - ax.ox, y - ax.oy
    return dx * ax.uy - dy * ax.ux, dx * ax.ux + dy * ax.uy, z - ax.oz
end

-- The same with the frame itself, and nothing made (asked at every tick): the unit vectors, then across, deep, up.
local function placed(frame, x, y, z)
    local ux, uy, dx, dy = -math.sin(frame.heading), math.cos(frame.heading), x - frame.x, y - frame.y
    return ux, uy, dx * uy - dy * ux, dx * ux + dy * uy, z - frame.z
end

-- Sizes a room may have: whole centimetres, between MIN and MAX. nil, reason otherwise.
function Shell.size(w, d)
    if type(w) ~= "number" or type(d) ~= "number" or w ~= w or d ~= d then return nil, "bad_size" end
    w, d = round(w, 0.01), round(d, 0.01)
    if w < Shell.MIN or d < Shell.MIN then return nil, "too_small" end
    if w > Shell.MAX or d > Shell.MAX then return nil, "too_large" end
    return w, d
end

local function add(list, ax, model, across, deep, up, yaw, kind)
    local x, y, z = Shell.world(ax, across, deep, up)
    local it = { model = model.name, x = x, y = y, z = z, heading = ax.angle + math.rad(yaw), kind = kind }
    list[#list + 1] = it
    return it
end

-- The game stands a new object on its lowest point, whatever its origin (measured in game on 26 Dec 2026): `lift` is
-- how far its origin then is above the spot asked for. The caller asks that much lower.
local function piece(list, ax, model, across, deep, up, yaw, kind, lift, pitch, roll)
    local it = add(list, ax, { name = model }, across, deep, up, yaw, kind)
    it.lift = lift or 0
    it.pitch, it.roll = pitch and math.rad(pitch) or nil, roll and math.rad(roll) or nil
    return it
end

-- A run of panels from a to b along one edge. `across`: the run goes across the room at depth `fixed`;
-- otherwise it goes deep at across-position `fixed`. `good`: the side the finished face must look to.
local function wall(list, ax, a, b, fixed, across, good)
    local m = Shell.WALL
    local dir, len = b > a and 1 or -1, math.abs(b - a)
    -- Panels always overlap a little: two panels that only touch leave a hairline gap (measured in game on
    -- 24 Dec 2026: a ray went through the joint of a 12 m wall made of four 3 m panels).
    local n = len <= m.w + 1e-6 and 1 or math.ceil((len + 0.05) / m.w - 1e-6)
    local yaw = across and 0 or 90
    if (across and m.front or -m.front) ~= good then yaw = yaw + 180 end
    for k = 0, n - 1 do
        local c = a + dir * (m.w / 2 + (n > 1 and k * (len - m.w) / (n - 1) or 0))
        -- Every other panel stands 4 cm back, so that two overlapping faces never flicker.
        local back = fixed + (k % 2) * 0.04 * (fixed > 0 and 1 or -1)
        if across then add(list, ax, m, c, back, 0, yaw, "wall") else add(list, ax, m, back, c, 0, yaw, "wall") end
    end
end

-- Centres of 5 m slabs covering [lo, hi]: one in the middle when the span is under 5 m.
local function centres(lo, hi)
    local size = Shell.FLOOR.size
    if hi - lo <= size then return { (lo + hi) / 2 } end
    local out, c = {}, lo + size / 2
    while true do
        out[#out + 1] = math.min(c, hi - size / 2)
        if c >= hi - size / 2 then break end
        c = c + size
    end
    return out
end

-- Where the ceiling lamps hang: an even grid, { across, deep } from the middle of the front wall. About one
-- lamp for 4 x 3.5 m, never more than Shell.LAMP.most (a very large room gets them further apart).
function Shell.lamps(w, d)
    local m = Shell.LAMP
    local nx = math.max(1, math.floor(w / m.across + 0.5))
    local ny = math.max(1, math.floor(d / m.deep + 0.5))
    while nx * ny > m.most do
        if w / nx <= d / ny then ny = ny - 1 else nx = nx - 1 end
    end
    local out = {}
    for i = 1, nx do
        for j = 1, ny do
            out[#out + 1] = { -w / 2 + (i - 0.5) * w / nx, (j - 0.5) * d / ny }
        end
    end
    return out
end

-- Finished rooms ------------------------------------------------------------------------------------------------
-- The four edges, walked with the room on the left: start point, direction and heading. A piece put with that
-- heading has its +x along the edge and its +y into the room.
local function edges(lo, hi, d)
    return {
        front = { x = lo, y = 0, dx = 1, dy = 0, yaw = 0, len = hi - lo },
        right = { x = hi, y = 0, dx = 0, dy = 1, yaw = 90, len = d },
        back = { x = hi, y = d, dx = -1, dy = 0, yaw = 180, len = hi - lo },
        left = { x = lo, y = d, dx = 0, dy = -1, yaw = 270, len = d },
    }
end
-- A point of an edge: s along it, n into the room.
local function on(e, s, n) return e.x + e.dx * s - e.dy * n, e.y + e.dy * s + e.dx * n end

-- The pieces of one wall (vcl_windows) along an edge, their face on the edge.
local function face(list, ax, e, pieces, kind)
    for _, p in ipairs(pieces) do
        local a, t = on(e, p.s, p.n)
        local it = piece(list, ax, p.m, a, t, p.u, e.yaw + p.yaw, kind or p.kind, p.lift, p.pitch, p.roll)
        it.hidden, it.wall, it.run, it.tint = p.hidden, p.run and pieces.wall or nil, p.run, p.tint
    end
end

-- Painting by hand, one stretch at a time (vcl_paint) ----------------------------------------------------------------
-- The colour of walls that are only painted (no stone, no wood), or nil.
function Shell.plain(id)
    local r = Finish.get("walls", id)
    return r and not r.slab and not r.back and r.paint or nil
end
function Shell.skin(paint) return Windows.SKIN.models[paint], Windows.SKIN.tints[paint] end
-- What is already painted, as text: for each wall its letter and one figure for each of its stretches, "f10r0b1l0".
function Shell.marks(text)
    local out = {}
    for letter, bits in string.gmatch(type(text) == "string" and text or "", "([frbl])([01]+)") do out[Windows.EDGE[letter]] = bits end
    return out
end
-- Is stretch `run` of the `of` stretches of a wall painted? When their number is not the one written down (the front
-- wall is one stretch or two, with the door that opens or without), only a wall painted all along counts.
function Shell.marked(marks, wall, run, of)
    local bits = marks[wall]
    if not bits then return false end
    if #bits ~= of then return not string.find(bits, "0", 1, true) end
    return string.sub(bits, run, run) == "1"
end
-- The stretches of a room in the order one walks them, from the right of the entrance round to its left. faces: wall ->
-- its runs (Windows.wall). Each one: { n, wall, run, of, x, y, z (its middle, on the wall), h (looking at it), metres,
-- paint (its colour), done, stand = { x, y, z, h, x1, y1, x2, y2, reach } (where one works, and along which line) }.
-- off: how far from the wall: the head of the long roller then touches it (measured in game on 27 Dec 2026).
Shell.WORK = { off = 0.85, reach = 1.0, ends = 0.35, up = 1.2 }
local function stretches(list, ax, E, faces, height, middle)
    local out, by, K = {}, {}, Shell.WORK
    local function add_run(name, i, r)
        local e = E[name]
        local function at(s, n, up)
            local a, t = on(e, s, n)
            return Shell.world(ax, a, t, up)
        end
        local s, gap = (r.a + r.b) / 2, math.min(K.ends, (r.b - r.a) / 2)
        local x, y, z = at(s, 0, K.up)
        local h = ax.angle + math.rad(e.yaw) + math.pi
        local sx, sy, sz = at(s, K.off, 0)
        local x1, y1 = at(r.a + gap, K.off, 0)
        local x2, y2 = at(r.b - gap, K.off, 0)
        local st = { n = #out + 1, wall = name, run = i, of = #faces[name], x = x, y = y, z = z, h = h, paint = r.paint, done = r.done,
            metres = (r.b - r.a) * height - r.glass, stand = { x = sx, y = sy, z = sz, h = h, x1 = x1, y1 = y1, x2 = x2, y2 = y2, reach = K.reach } }
        out[st.n], by[name .. i] = st, st.n
    end
    for step, name in ipairs({ "front", "right", "back", "left", "front" }) do
        for i, r in ipairs(faces[name] or {}) do
            if name ~= "front" or ((r.a + r.b) / 2 >= middle - 1e-6) == (step == 1) then add_run(name, i, r) end
        end
    end
    for _, it in ipairs(list) do
        if it.run then it.stretch, it.run, it.wall = by[it.wall .. it.run], nil, nil end
    end
    return out
end
-- The same without the pieces, for a room that does not stand (opts as for Shell.plan).
function Shell.stretches(frame, w, d, opts)
    local fin = opts.finish or {}
    local _, room = Shell.whole(frame, w, d, { finish = { walls = fin.walls, windows = fin.windows }, entry = opts.entry, outside = opts.outside,
        paint = opts.paint, ceiling = false })
    return type(room) == "table" and room.stretches or {}
end

-- Standing slabs along an edge, their shown side `proud` metres into the room.
local function clad(list, ax, e, m, proud)
    local y = m.along == "y"
    local a0, a1 = m.lo[y and 2 or 1], m.hi[y and 2 or 1]
    local w, n = a1 - a0, 1
    if e.len > w then n = math.ceil(e.len / w - 1e-6) end
    -- Centred: what is too long goes equally into the two side walls.
    local from = (e.len - n * w) / 2
    for k = 0, n - 1 do
        local s = from + k * w
        local a, t
        if y then
            a, t = on(e, s + w + a0, proud - m.hi[1])
            piece(list, ax, m.model, a, t, -m.lo[3], e.yaw + 90, "cladding", -m.lo[3])
        else
            a, t = on(e, s - a0, proud - m.hi[2])
            piece(list, ax, m.model, a, t, -m.lo[3], e.yaw, "cladding", -m.lo[3])
        end
    end
end

-- The trim: boards along an edge, at its foot or under the ceiling. Their back goes 8 mm into the wall, behind every
-- layer of paint; their face stands 28 mm in the room. Boards that overlap, or meet in a corner, are `step` apart in
-- depth and in height, so that no two faces share a plane.
Shell.TRIM = { proud = 0.028, step = 0.0015, foot = -0.006, top = 0.012, door = 0.6, least = 0.05 }
-- [a, b]: a stretch to cover. in0, in1: nothing may go past that end (an opening, or a corner seen through the glass of
-- the next wall). A stretch shorter than a board goes into the hidden corner; shut in at both ends, it stays bare.
local function trimmed(list, ax, e, m, a, b, in0, in1, up, side)
    local size, T = m.hi[2] - m.lo[2], Shell.TRIM
    if b - a < T.least then return end
    local n, from = math.max(1, math.ceil((b - a) / size - 1e-4)), a
    if b - a < size - 1e-4 then
        if in0 and in1 then return end
        if in1 then from = b - size end
    end
    for k = 0, n - 1 do
        local s, off = from + (n > 1 and k * (b - a - size) / (n - 1) or 0), k % 2 * T.step
        local x, y = on(e, s + m.hi[2], T.proud + off - m.hi[1])
        piece(list, ax, m.model, x, y, up + off + side * 2 * T.step, e.yaw + 90, "trim", -m.lo[3])
    end
end
-- One wall. opens: its openings, in order; near0, near1: as for Windows.wall.
local function trim(list, ax, e, style, opens, near0, near1, front, height, side)
    local T = Shell.TRIM
    for _, at in ipairs({ "foot", "top" }) do
        local m = Finish.BOARDS[style[at]]
        if m then
            local holes = {}
            for _, o in ipairs(opens) do
                local k = Windows.KINDS[o.kind]
                -- A window has wall under it and over it; the others go from the floor to the ceiling.
                if k.sill <= 0 or not k.head then holes[#holes + 1] = { o.a, o.b } end
            end
            if front and at == "foot" then holes[#holes + 1] = { e.len / 2 - T.door, e.len / 2 + T.door } end
            table.sort(holes, function(p, q) return p[1] < q[1] end)
            local up = at == "foot" and T.foot or height + T.top - (m.hi[3] - m.lo[3])
            local from, shut = 0, near0 ~= nil and near0 < 3
            for _, h in ipairs(holes) do
                trimmed(list, ax, e, m, from, h[1], shut, true, up, side)
                from, shut = h[2], true
            end
            trimmed(list, ax, e, m, from, e.len, shut, near1 ~= nil and near1 < 3, up, side)
        end
    end
end

-- Slabs laid on the floor, their top `top` metres above it, over [lo, hi] x [0, d]; what is too long goes under
-- the walls.
-- out: metres past the edges, all round, and not one more (a home on site: its floor must not show in the street).
local function laid(list, ax, m, lo, hi, d, top, out)
    local y = m.along == "y"
    local long = m.hi[3] - m.lo[3]
    local wide = y and m.hi[2] - m.lo[2] or m.hi[1] - m.lo[1]
    -- A slab long the x way is tipped forward (pitch): its height goes back towards the door. One long the y way
    -- is tipped sideways (roll): its height goes to the left.
    local pa, pt = y and long or wide, y and wide or long
    local na, nt = math.ceil((hi - lo) / pa - 1e-6), math.ceil(d / pt - 1e-6)
    local a0, t0 = (lo + hi - na * pa) / 2, (d - nt * pt) / 2
    local sa, st = pa, pt
    if out then
        na, nt = math.max(2, math.ceil((hi - lo + 2 * out) / pa - 1e-6)), math.max(2, math.ceil((d + 2 * out) / pt - 1e-6))
        a0, t0 = lo - out, -out
        sa, st = (hi - lo + 2 * out - pa) / (na - 1), (d + 2 * out - pt) / (nt - 1)
    end
    for i = 0, na - 1 do
        for j = 0, nt - 1 do
            local a, t = a0 + i * sa, t0 + j * st
            local top = out and top - (i % 2 * 2 + j % 2) * 0.002 or top
            if y then
                piece(list, ax, m.model, a + m.hi[3], t - m.lo[2], top - m.hi[1], 0, "tile", -m.lo[3], nil, -90)
            else
                piece(list, ax, m.model, a - m.lo[1], t + m.hi[3], top - m.hi[2], 0, "tile", -m.lo[3], 90)
            end
        end
    end
end

-- A smooth ceiling of painted skins laid flat, their face at `up`.
local function ceiled(list, ax, model, lo, hi, d, up)
    for _, p in ipairs(Windows.ceiling(lo, hi, d)) do
        piece(list, ax, model, p.a, p.t, up + p.up, p.yaw, "ceiling", Windows.SKIN.tall, nil, 90)
    end
end

-- The front door as it is seen from inside: closed, on the wall. The passage itself is the runtime's business.
Shell.DOOR = { leaf = "mint_door_26b_1m1_xx_b", frame = "mint_doorframe_1m1_01a", w = 1.1 }

-- A front door that opens (vcl_entry): opts.entry = { model, side }: the leaf, 1.10 m wide, and where its handle is for who
-- comes in (1 right, -1 left). It stands in a real opening of the front wall; before it, a small closed vestibule where
-- the player arrives. Only finished rooms get one.
Shell.ENTRY = { frame = "mint_bk04_penthouse_doorframe_02a", leaf = 1.1, up = 0.012,
    wide = 1.36, deep = 2.96, wall = 0.2, height = 2.45, lamp = "prop_am_light_panel_led_01a",
    glow = { 0.3, 255, 228, 196 } }     -- dim: the eye comes from a corridor, and the home is what must be seen
local function vestibule(list, ax, ground)
    local V, F, W = Shell.ENTRY, Shell.FLOOR, Shell.WALL
    local mid, half = -V.wall - V.deep / 2, V.wide / 2
    -- Its floor goes a little under the room's; its ceiling stops at the wall.
    add(list, ax, F, 0, 0.05 - F.size / 2, -Shell.FLOOR_DROP - 0.012, 0, "floor")
    add(list, ax, F, 0, -V.wall - F.size / 2, V.height, 0, "ceiling")
    if ground and ground.slab then
        local from = #list
        laid(list, ax, Finish.SLABS[ground.slab], -half, half, V.deep + V.wall, 0.009)
        for i = from + 1, #list do
            local it = list[i]
            it.x, it.y = it.x - ax.ux * (V.deep + V.wall), it.y - ax.uy * (V.deep + V.wall)
        end
    end
    local sides = { { x = -half, y = -V.wall, dx = 0, dy = -1, yaw = 270 }, { x = half, y = -V.wall - V.deep, dx = 0, dy = 1, yaw = 90 } }
    for _, e in ipairs(sides) do
        local skins = {}
        Windows.cover(skins, Windows.SKIN.models.white, 0, V.deep, -math.huge, math.huge, 0)
        face(list, ax, e, skins)
        local a, t = on(e, V.deep / 2, -0.126)
        piece(list, ax, W.name, a, t, 0, e.yaw + 180, "wall", 0)
    end
    piece(list, ax, W.name, 0, -V.wall - V.deep - 0.02, 0, 180, "wall", 0)
    add(list, ax, { name = V.lamp }, 0, mid, V.height - Shell.LAMP.drop, 0, "hall_lamp")
    list[#list].glow = V.glow
end

-- What may stand in for a slab of the floor (or of a plain ceiling) that the game does not bring. The first is the panel of
-- the walls, solid, already in every room, tipped as the stone tiles are; the others are of another family. Sizes: the
-- game's own boxes. across, deep: how many cover one slab. NOT SEEN IN GAME YET laid flat (lab 3 of mission 09).
Shell.INSTEAD = {
    { model = "prefab_am_wall_partition_02a", lo = { -1.5, -0.106, -0.006 }, hi = { 1.5, 0.106, 3.594 }, tipped = true, across = 2, deep = 2 },
    { model = "prop_am_steel_sheet_01a", lo = { -1.432, -3.345, 0 }, hi = { 1.307, 3.353, 0.045 }, across = 2, deep = 1 },
    { model = "prefab_am_wall_partition_04a", lo = { -3, -0.106, -0.006 }, hi = { 3, 0.106, 3.594 }, tipped = true, across = 1, deep = 2 },
}
-- The pieces that take the place of `it`, a slab of this room: the k-th choice, or nil. Their top is where its top was (a
-- ceiling: their underside), so the covering laid on it, or painted under it, stays as it is.
function Shell.instead(frame, it, k)
    local m = Shell.INSTEAD[k]
    if not m or it.model ~= Shell.FLOOR.name or it.pitch or it.roll then return nil end
    local ax, half, out = Shell.axes(frame), Shell.FLOOR.size / 2, {}
    local a, t, up = Shell.room(ax, it.x, it.y, it.z)
    local wide, long, thick = m.hi[1] - m.lo[1], m.hi[2] - m.lo[2], m.hi[3] - m.lo[3]
    if m.tipped then long, thick = thick, long end
    -- The corner of the i-th of n over the slab: from edge to edge, or centred when one alone goes past it.
    local function from(i, n, size)
        if n == 1 then return -size / 2 end
        return n * size > 2 * half and size < 2 * half and -half + i * (2 * half - size) / (n - 1) or (i - n / 2) * size
    end
    for i = 0, m.across - 1 do
        for j = 0, m.deep - 1 do
            local a0, t0, step = a + from(i, m.across, wide), t + from(j, m.deep, long), (i * m.deep + j) * 0.002
            -- low: the underside of this one.
            local low = it.kind == "ceiling" and up + step or up + Shell.FLOOR_DROP - 0.002 - step - thick
            local new
            if m.tipped then
                new = piece(out, ax, m.model, a0 - m.lo[1], t0 + m.hi[3], low - m.lo[2], 0, it.kind, -m.lo[3], 90)
            else
                new = piece(out, ax, m.model, a0 - m.lo[1], t0 - m.lo[2], low - m.lo[3], 0, it.kind, -m.lo[3])
            end
            new.hidden = it.hidden
        end
    end
    return out
end

-- One ceiling lamp of a finished room. s: one place of vcl_lighting.
function Shell.lamp(list, ax, s, height)
    local it = piece(list, ax, s.lamp.model, s[1], s[2], height - s.lamp.drop, 0, "lamp", s.lamp.lift)
    it.glow, it.spot = s.glow, s
    return it
end

-- The whole closed room. opts.gap = { at, width }: an opening left in the front wall (a door's place).
-- opts.ceiling == false leaves the room open to the sky (and without lamps); opts.lamps == false: no lamps;
-- opts.walls, opts.things: the partitions and the furniture that say where they hang (vcl_lighting).
-- opts.finish: what it is made of (vcl_finishes); without it, or for a part it does not name, the bare look.
-- opts.paint = { to, done }: walls being painted by hand: this colour already covers the stretches `done` (Shell.marks).
-- Returns the list and the room's measures, `stretches` among them (none when the walls are bare). A piece of a stretch
-- has its number as `stretch`.
function Shell.plan(frame, w, d, opts)
    local list, room = Shell.whole(frame, w, d, opts)
    local fin = list and #list > Shell.MOST and Finish.clean(opts and opts.finish) or nil
    if not fin then return list, room end
    local less, plain = {}, nil
    for k, v in pairs(opts) do less[k] = v end
    for _, part in ipairs({ "trim", "ceiling", "floor" }) do
        if #list > Shell.MOST and fin[part] then
            local height = room.h
            fin[part] = nil
            less.finish, less.height = fin, height          -- the lamps and the walls stay where they were
            local n = #list
            list, room = Shell.whole(frame, w, d, less)
            if #list < n then plain = plain and (plain .. " and " .. part) or part end
        end
    end
    room.plain = plain
    return list, room
end

Shell.THICK = 0.4       -- the walls of a home on site, from the painted face inside to the one outside: the panels, the
                        -- solid slabs and the window frames all stand within it

-- A home on site has no window with a sill: what closes the wall over and under one is higher than its roof.
function Shell.outdoor(o) return o.kind ~= "w" end

-- What is made for a room nobody sees from outside goes higher than its roof: it is sunk by as much. The face that is
-- whole at its foot is only wanted there (the other one covers from 0.94 m up).
local SUNK, FOOT = 0.78, -1.121
local function sink(pieces)
    for _, p in ipairs(pieces) do
        if p.turn == "low" then p.u = FOOT
        elseif p.kind == "solid" and p.pitch then p.u = p.u - SUNK
        elseif p.kind == "wall" and not p.turn then p.u = p.u - SUNK end
    end
    return pieces
end

-- The facade of a home on site: standing slabs of stone THICK metres out from the painted faces, as high as the roof, from
-- one corner of the house to the next. A stretch narrower than a slab: the slab goes a little over the glass beside it
-- (from inside, the edge of a stone pier), never over the door nor past a corner.
local function facade(list, ax, E, order, open, w, slab)
    local m, T = Finish.SLABS[slab], Shell.THICK
    local wide = m.hi[2] - m.lo[2]
    for _, name in ipairs(order) do
        local e, holes = E[name], {}
        for _, o in ipairs(open[name]) do holes[#holes + 1] = { a = o.a, b = o.b } end
        if name == "front" then holes[#holes + 1] = { a = w / 2 - Windows.ENTRY.width / 2, b = w / 2 + Windows.ENTRY.width / 2, hard = true } end
        table.sort(holes, function(p, q) return p.a < q.a end)
        -- The faces of two walls do not share the edge of the corner: they would flicker.
        local past = (name == "left" or name == "right") and T - 0.002 or T
        holes[#holes + 1] = { a = e.len + past, b = e.len + past, hard = true }
        local from, hard = -past, true
        for _, o in ipairs(holes) do
            local len = o.a - from
            if len > 0.02 then
                local starts
                if len >= wide then starts = Windows.spread(from, o.a, wide)
                elseif hard then starts = { from }
                elseif o.hard then starts = { o.a - wide }
                else starts = { (from + o.a - wide) / 2 } end
                for k, s in ipairs(starts) do
                    -- Turned to the street: seen from there, its foot corner is at its other end.
                    local a, t = on(e, s, -T + m.hi[1] + (k - 1) % 2 * 0.003)
                    piece(list, ax, m.model, a, t, 0, e.yaw - 90, "facade", 0)
                end
            end
            if o.b > from then from, hard = o.b, o.hard end
        end
    end
end

-- The same, whatever it weighs.
function Shell.whole(frame, w, d, opts)
    local why
    w, why = Shell.size(w, d)
    if not w then return nil, why end
    d = why
    opts = opts or {}
    local ax, list = Shell.axes(frame), {}
    local lo, hi, skin = -w / 2, w / 2, Shell.SKIN
    local fin = Finish.clean(opts.finish) or {}
    local height = opts.height or Finish.height(fin, Shell.HEIGHT)
    local ceiling = fin.ceiling and Finish.get("ceiling", fin.ceiling) or nil
    local openings = not opts.gap and Windows.fit(fin.windows, w, d) or {}
    if opts.outside then
        local kept = {}
        for _, o in ipairs(openings) do if Shell.outdoor(o) then kept[#kept + 1] = o end end
        openings = kept
    end
    local slabs = 0
    for _, c in ipairs(centres(lo, hi)) do
        for _, t in ipairs(centres(0, d)) do
            slabs = slabs + 1
            add(list, ax, Shell.FLOOR, c, t, -Shell.FLOOR_DROP - (slabs % 2) * 0.005, 0, "floor")
            if opts.outside then
                -- its roof is laid below, once
            elseif opts.ceiling ~= false and not (ceiling and ceiling.paint) then
                add(list, ax, Shell.FLOOR, c, t, height + (slabs % 2) * 0.005, 0, "ceiling")
            elseif opts.ceiling ~= false and #openings > 0 then
                -- In the open air: the painted face lets the sun and the rain through.
                add(list, ax, Shell.FLOOR, c, t, height + 0.03 + (slabs % 2) * 0.005, 0, "ceiling")
            end
        end
    end
    if opts.outside and opts.ceiling ~= false then
        -- The roof, over the thickness of the walls too. Unpainted from below, it is the ceiling as well.
        local over, k, up = Shell.THICK - 0.05, 0, ceiling and ceiling.paint and 0.03 or 0
        for _, c in ipairs(centres(lo - over, hi + over)) do
            for _, t in ipairs(centres(-over, d + over)) do
                k = k + 1
                add(list, ax, Shell.FLOOR, c, t, height + up + (k % 2) * 0.005, 0, "ceiling")
            end
        end
    end
    local ground = fin.floor and Finish.get("floor", fin.floor) or nil
    if ground and ground.slab then laid(list, ax, Finish.SLABS[ground.slab], lo, hi, d, 0.012, opts.outside and Shell.THICK - 0.03 or nil) end
    local walls = Finish.get("walls", fin.walls or ((#openings > 0 or opts.outside) and "white" or nil))
    local parts = nil
    if walls and not opts.gap then
        local E, order, open = edges(lo, hi, d), { "front", "right", "back", "left" }, Windows.curtains(Windows.by_edge(openings, w, d), w, d, opts.walls)
        local style = fin.trim and Finish.get("trim", fin.trim) or nil
        local faces, base = {}, walls.paint or "white"
        local to = opts.paint and Shell.plain(opts.paint.to)
        local marks = to and Shell.marks(opts.paint.done) or {}
        local function colours(name, made)
            made.wall, faces[name] = name, made.runs
            for i, r in ipairs(made.runs) do
                r.done = Shell.marked(marks, name, i, #made.runs)
                r.paint = r.done and to or base
            end
            for _, p in ipairs(made) do
                if p.run then p.m, p.tint = Shell.skin(made.runs[p.run].paint) elseif p.turn then p.tint = Windows.SKIN.tints[base] end
            end
            return made
        end
        for i, name in ipairs(order) do
            local before, after = order[(i + 2) % 4 + 1], order[i % 4 + 1]
            local last, first = open[before][#open[before]], open[after][1]
            local near0, near1 = last and E[before].len - last.b or nil, first and first.a or nil
            -- A wall with openings is painted, whatever covers the others.
            local slab = #open[name] == 0 and (walls.slab or (name == "back" and walls.back)) or nil
            if name == "front" and opts.entry then
                local half, opens = Windows.ENTRY.width / 2, {}
                for _, o in ipairs(open.front) do opens[#opens + 1] = o end
                opens[#opens + 1] = { s = w / 2, a = w / 2 - half, b = w / 2 + half, kind = "entry", dress = "n" }
                table.sort(opens, function(p, q) return p.s < q.s end)
                local made = colours(name, Windows.wall(w, opens, Windows.SKIN.models[base], near0, near1))
                face(list, ax, E.front, opts.outside and sink(made) or made)
                -- The covering of the other walls, from each side of the door outwards.
                if slab then
                    local m = Finish.SLABS[slab]
                    local y = m.along == "y"
                    local wide = y and m.hi[2] - m.lo[2] or m.hi[1] - m.lo[1]
                    for side = -1, 1, 2 do
                        for k = 0, math.ceil((w / 2 - half) / wide - 1e-6) - 1 do
                            local s0 = side < 0 and w / 2 - half - (k + 1) * wide or w / 2 + half + k * wide
                            clad(list, ax, { x = lo + s0, y = 0, dx = 1, dy = 0, yaw = 0, len = wide }, m, 0)
                        end
                    end
                end
            elseif slab then
                clad(list, ax, E[name], Finish.SLABS[slab], 0)
                local solid = {}
                Windows.slabs(solid, 0, E[name].len, -0.035)
                face(list, ax, E[name], opts.outside and sink(solid) or solid)
            else
                local made = colours(name, Windows.wall(E[name].len, open[name], Windows.SKIN.models[base], near0, near1))
                face(list, ax, E[name], opts.outside and sink(made) or made)
            end
            if style then trim(list, ax, E[name], style, open[name], near0, near1, name == "front", height, (i - 1) % 2) end
        end
        parts = stretches(list, ax, E, faces, height, w / 2)
        if opts.outside then facade(list, ax, E, order, open, w, opts.outside) end
        if opts.entry then
            local V, right = Shell.ENTRY, (opts.entry.side or 1) > 0
            local leaf = piece(list, ax, opts.entry.model, right and -V.leaf / 2 or V.leaf / 2, 0, V.up, right and 0 or 180, "leaf", 0)
            leaf.opens = right and 1 or -1
            piece(list, ax, V.frame, 0, 0, 0, 0, "door", 0)
            if opts.outside then
                -- The other half of the frame, up to the facade: the door stands at the back of a deep porch.
                piece(list, ax, V.frame, 0, 0.042 - Shell.THICK, 0, 180, "door", 0)
            else
                vestibule(list, ax, ground)
            end
        else
            piece(list, ax, Shell.DOOR.leaf, -Shell.DOOR.w / 2, 0.03, 0.012, 0, "door", 0)
            piece(list, ax, Shell.DOOR.frame, 0, 0.035, 0.012, 0, "door", 0)
        end
    else
        local gap = opts.gap
        if gap and gap.width and gap.width > 0 then
            local a, b = gap.at - gap.width / 2, gap.at + gap.width / 2
            if a - lo > 0.05 then wall(list, ax, a, lo, 0, true, 1) end
            if hi - b > 0.05 then wall(list, ax, b, hi, 0, true, 1) end
        else
            wall(list, ax, lo, hi, 0, true, 1)
        end
        wall(list, ax, 0, d, lo - skin, false, 1)
        wall(list, ax, 0, d, hi + skin, false, -1)
        wall(list, ax, hi + 0.2, lo - 0.2, d + skin, true, -1)
    end
    local lamps = 0
    if opts.ceiling ~= false then
        if ceiling and ceiling.paint then ceiled(list, ax, Windows.SKIN.models[ceiling.paint], lo, hi, d, height) end
        if opts.lamps ~= false then
            local light = fin.light and Finish.get("light", fin.light) or nil
            for _, s in ipairs(light and Lighting.place(w, d, opts.walls, light, opts.things) or Shell.lamps(w, d)) do
                lamps = lamps + 1
                if light then
                    Shell.lamp(list, ax, s, height)
                else
                    add(list, ax, Shell.LAMP, s[1], s[2], height - Shell.LAMP.drop, 0, "lamp")
                end
            end
        end
    end
    return list, { w = w, d = d, h = height, lo = lo, hi = hi, lamps = lamps, windows = #openings, stretches = parts or {} }
end

-- Where a person arrives: just inside the front wall, looking into the room.
function Shell.arrival(frame, at)
    local ax = Shell.axes(frame)
    local x, y, z = Shell.world(ax, at or 0, 1.2, Shell.STAND)
    return x, y, z, frame.heading
end

-- The way out: the leaf of the front door closes the middle of the front wall, whatever the room is made of.
Shell.OUT = { half = 0.45, stand = 0.6 }
-- How a person at x, y, z looking along h (radians, may be nil) stands to that leaf: how far from it on the floor, by what
-- angle he looks away from it, then his place in the room (across, deep, up) and the point of the leaf nearest to him.
function Shell.to_door(frame, x, y, z, h)
    local ux, uy, a, t, up = placed(frame, x, y, z)
    local p = math.max(-Shell.OUT.half, math.min(Shell.OUT.half, a))
    local off = 0
    if type(h) == "number" then
        -- Right against it, "towards the door" is out of the room.
        local da, dt = p - a, math.min(-t, -0.05)
        local want = math.atan2(-(da * uy + dt * ux), -da * ux + dt * uy)
        off = math.abs((want - h + math.pi) % (2 * math.pi) - math.pi)
    end
    return math.sqrt((p - a) ^ 2 + t * t), off, a, t, up, p
end
-- Where one stands to leave: in front of the leaf, looking at it.
function Shell.leaving(frame)
    local x, y, z = Shell.world(Shell.axes(frame), 0, Shell.OUT.stand, Shell.STAND)
    return x, y, z, frame.heading + math.pi
end

-- The middle of the room, for a light or a camera.
function Shell.middle(frame, w, d, up)
    local ax = Shell.axes(frame)
    return Shell.world(ax, 0, d / 2, up or 2.2)
end

-- Is a world point inside the room (with a margin)? Used to know that the player is at home.
function Shell.inside(frame, w, d, x, y, z, margin)
    local _, _, a, t, up = placed(frame, x, y, z)
    margin = margin or 0
    return a >= -w / 2 - margin and a <= w / 2 + margin and t >= -margin and t <= d + margin
        and up >= -1 - margin and up <= Shell.HEIGHT + 1 + margin
end

return Shell
