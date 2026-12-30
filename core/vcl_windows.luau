-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL windows: openings in the outer walls of a private room, and the smooth painted faces around them.
-- Pure: it knows pieces of the game (names, measures) and where they go; vcl_shell puts them in the world.
--
-- A home's finish may carry `windows`, a short text: entries joined by ";", each <wall><centre><kind><dress>, such as
-- "b-2.00wc;b2.60bn;l3.50g2n". wall: f (front, the entrance), r, b, l. centre: x for f and b, y for r and l, in the
-- plan's own metres (x from -w/2 to w/2, y from 0 to d). VCL Studio writes the same text (js/vcl-project.js).
-- A home with windows is built in the open air above its building (vcl_remote): the view is the real city, its real
-- light and weather, not a picture. Every model here was seen standing in the game on 26 Dec 2026.
-- Common subset of Luau and Lua 5.1.

local W = {}

local floor, ceil, max, min, huge, abs = math.floor, math.ceil, math.max, math.min, math.huge, math.abs

W.MAX = 8
W.END = 0.30            -- metres kept from the end of a wall (glass walls may start at the corner)
W.DOOR = 1.2            -- from the middle of the entrance
W.BETWEEN = 1.25        -- between two openings
W.BESIDE = 1.9          -- the same when one of them is a window (its piece of wall is that wide)
W.TOUCH = 0.02          -- two glass walls closer than this are one
W.HIGH = 2.78           -- what has to be covered, the height of a finished room

-- width: of the opening; sill, head: above the floor (head nil: up to the ceiling).
W.KINDS = {
    w = { name = "Window", width = 1.59, sill = 0.90, head = 2.063, dress = "ncvr" },
    b = { name = "Sliding bay", width = 4.03, sill = 0, dress = "n" },
    g1 = { name = "Glass wall, 3 m", width = 3, sill = 0, dress = "nc", glass = 1 },
    g2 = { name = "Glass wall, 6 m", width = 6, sill = 0, dress = "n", glass = 2 },
    g3 = { name = "Glass wall, 9 m", width = 9, sill = 0, dress = "n", glass = 3 },
    g4 = { name = "Glass wall, 12 m", width = 12, sill = 0, dress = "n", glass = 4 },
}
local EDGE = { f = "front", r = "right", b = "back", l = "left" }
W.EDGE = EDGE
-- The opening of the front door, for vcl_shell only: never written in a home's text. Its frame fills it up to the ceiling.
W.ENTRY = { width = 1.234 }

local function r2(v) return floor(v * 100 + 0.5) / 100 end

-- text -> { { wall, at, kind, dress }, ... } (what cannot be read is left out)
function W.parse(text)
    local out = {}
    if type(text) ~= "string" or #text > 160 then return out end
    for row in string.gmatch(text, "[^;]+") do
        local wall, at, rest = string.match(row, "^([frbl])(%-?%d%d?%.%d%d)(%w+)$")
        if wall and #out < W.MAX then
            local kind, dress = string.sub(rest, 1, -2), string.sub(rest, -1)
            local k = W.KINDS[kind]
            if k and string.find(k.dress, dress, 1, true) then
                out[#out + 1] = { wall = wall, at = tonumber(at) + 0, kind = kind, dress = dress }
            end
        end
    end
    return out
end

function W.format(list)
    local t = {}
    for i, o in ipairs(list) do
        local at = r2(o.at)
        if at == 0 then at = 0 end
        t[i] = o.wall .. string.format("%.2f", at) .. o.kind .. o.dress
    end
    return table.concat(t, ";")
end

-- The text with only what this version can read, or nil when nothing is left.
function W.clean(text)
    local list = W.parse(text)
    return #list > 0 and W.format(list) or nil
end

local function ends(o)
    local half = W.KINDS[o.kind].width / 2
    return o.at - half, o.at + half
end

-- Why `o` cannot be in a room of w x d beside `others`: "end", "door", "near", or nil.
function W.problem(o, others, w, d)
    local k, a, b = W.KINDS[o.kind], ends(o)
    local lo, hi = 0, d
    if o.wall == "f" or o.wall == "b" then lo, hi = -w / 2, w / 2 end
    local keep, tol = k.glass and 0 or W.END, 0.0005
    if a < lo + keep - tol or b > hi - keep + tol then return "end" end
    if o.wall == "f" and a < W.DOOR - tol and b > -W.DOOR + tol then return "door" end
    for _, q in ipairs(others) do
        if q.wall == o.wall then
            local c, e = ends(q)
            local gap = max(c - b, a - e)
            local need = (o.kind == "w" or q.kind == "w") and W.BESIDE or W.BETWEEN
            local joined = k.glass and W.KINDS[q.kind].glass and math.abs(gap) < W.TOUCH
            if gap < need - tol and not joined then return "near" end
        end
    end
    return nil
end

-- The openings of a room of w x d that can be built: each against those before it. Second value: how many cannot.
function W.fit(text, w, d)
    local good, bad = {}, 0
    for _, o in ipairs(W.parse(text)) do
        if W.problem(o, good, w, d) then bad = bad + 1 else good[#good + 1] = o end
    end
    return good, bad
end

-- The openings of each edge as vcl_shell walks them (s metres from its start, the room on the left):
-- { front = { { s, a, b, kind, dress }, ... }, ... }, in order.
function W.by_edge(list, w, d)
    local out = { front = {}, right = {}, back = {}, left = {} }
    for _, o in ipairs(list) do
        local s = o.at
        if o.wall == "f" then s = o.at + w / 2 elseif o.wall == "b" then s = w / 2 - o.at elseif o.wall == "l" then s = d - o.at end
        local half = W.KINDS[o.kind].width / 2
        local e = out[EDGE[o.wall]]
        e[#e + 1] = { s = s, a = s - half, b = s + half, kind = o.kind, dress = o.dress }
    end
    for _, e in pairs(out) do table.sort(e, function(p, q) return p.s < q.s end) end
    return out
end

-- Ready-made windows for a room of w x d, for the menus: { { id, name, windows (text) }, ... }, only what fits.
-- outdoor: a home on open ground, whose openings all go up to the roof (vcl_shell).
-- The open curtains are wider than their window (half: metres to each side) and went through a partition that meets the wall beside it (seen in
-- game on 30 Dec 2026). They move aside a little (most), or stay away. edges: from W.by_edge ; walls: { x1, y1, x2, y2 } in the home's frame.
W.CURTAIN = { half = 1.645, gap = 0.08, most = 0.35, near = 0.2 }
function W.curtains(edges, w, d, walls)
    local C = W.CURTAIN
    local need = C.half + C.gap
    for _, p in ipairs(walls or {}) do
        for _, e in ipairs({ { p.x1, p.y1, p.x2, p.y2 }, { p.x2, p.y2, p.x1, p.y1 } }) do
            local x, y = e[1], e[2]
            local along = abs(e[3] - x) > abs(e[4] - y)         -- it runs across the home: it meets the walls at the sides
            for name, on in pairs({ front = not along and y < C.near and x + w / 2, back = not along and y > d - C.near and w / 2 - x,
                left = along and x < C.near - w / 2 and d - y, right = along and x > w / 2 - C.near and y }) do
                for _, o in ipairs(on and edges[name] or {}) do
                    if o.dress == "c" then
                        if on < o.s then o.from = max(o.from or -huge, on + need) else o.to = min(o.to or huge, on - need) end
                    end
                end
            end
        end
    end
    for _, name in ipairs({ "front", "right", "back", "left" }) do
        for _, o in ipairs(edges[name]) do
            if o.from or o.to then
                local from, to = o.from or -huge, o.to or huge
                local s = max(from, min(to, o.s))
                if from > to or abs(s - o.s) > C.most then o.dress = "n" else o.hang = s end
            end
        end
    end
    return edges
end
function W.presets(w, d, outdoor)
    local out = { { id = "none", name = "No window", windows = "" } }
    local function add(id, name, list)
        if outdoor then for _, o in ipairs(list) do if o.kind == "w" then return end end end
        local text = W.format(list)
        local good, bad = W.fit(text, w, d)
        if bad == 0 and #good > 0 then out[#out + 1] = { id = id, name = name, windows = text } end
    end
    local function o(wall, at, kind, dress) return { wall = wall, at = r2(at), kind = kind, dress = dress or "n" } end
    add("one", "One window", { o("b", 0, "w", "c") })
    add("two", "Two windows", { o("b", -w / 4, "w", "c"), o("b", w / 4, "w", "c") })
    add("sides", "Windows on three sides", { o("b", -w / 4, "w", "c"), o("b", w / 4, "w", "c"), o("l", d / 2, "w", "v"), o("r", d / 2, "w", "v") })
    add("bay", "Sliding bay", { o("b", 0, "b") })
    add("bays", "Two sliding bays", { o("b", -w / 4, "b"), o("b", w / 4, "b") })
    -- Outdoors the corners of the house are of stone: something is left for them beside the glass.
    local n = min(4, floor((w - (outdoor and 1.7 or -0.001)) / 3))
    if n >= 1 then add("glass", "Glass wall", { o("b", 0, "g" .. n) }) end
    local m = min(4, floor((d + 0.001) / 3))
    if n >= 1 and m >= 1 and not outdoor then
        add("corner", "Glass corner", { o("b", -w / 2 + n * 1.5, "g" .. n), o("l", d - m * 1.5, "g" .. m) })
    end
    return out
end

-- The painted skin ------------------------------------------------------------------------------------------------
-- One plane of a house of the game, 4.65 m long and 2.98 m high, painted on one side, with a window hole. It has no
-- joint and no thickness, and does not stop a person: vcl_shell stands solid slabs behind it. Two skins, one behind
-- the hole of the other, make a plain face. Measures from its origin: y along, z up, the painted side is x+.
W.SKIN = {
    -- A colour is a model and a line of its palette (OBJECT::SET_OBJECT_TINT_INDEX). Seen in game on 27 Dec 2026: whatever
    -- the name of the model, line 0 is the same off-white; 1 terracotta, 2 sand, 3 green, 4 teal, 5 to 15 off-white again.
    models = { white = "mint_ky35_hse1b_new_wall_peach_02", sage = "mint_ky35_hse1b_new_wall_green_02", blue = "mint_ky35_hse1b_new_wall_green_02",
        terracotta = "mint_ky35_hse1b_new_wall_peach_02", sand = "mint_ky35_hse1b_new_wall_peach_02" },
    tints = { white = 0, terracotta = 1, sand = 2, sage = 3, blue = 4 },
    half = 2.325, tall = 1.491,                     -- half its length, half its height
    y0 = -0.468, y1 = 1.121, z0 = -0.440, z1 = 0.722,   -- its hole
}
local K = W.SKIN
W.LAYER = 0.0015        -- between two faces that overlap, so that they never flicker (seen in game)
local WIDE, TALL = 2 * K.half, 2 * K.tall

-- The three ways a skin stands on a wall. s0, s1: what it covers from its origin along the wall; u likewise; hole.
--   up:   as it was made.  low, high: turned on its short side, 2.98 m wide; `low` is whole at the bottom, `high` at the top.
local TURN = {
    up = { pitch = nil, s0 = -K.half, s1 = K.half, u0 = -K.tall, u1 = K.tall, h0 = -K.y1, h1 = -K.y0, v0 = K.z0, v1 = K.z1 },
    low = { pitch = 90, s0 = -K.tall, s1 = K.tall, u0 = -K.half, u1 = K.half, h0 = K.z0, h1 = K.z1, v0 = K.y0, v1 = K.y1 },
    high = { pitch = -90, s0 = -K.tall, s1 = K.tall, u0 = -K.half, u1 = K.half, h0 = -K.z1, h1 = -K.z0, v0 = -K.y1, v1 = -K.y0 },
}
W.TURN = TURN
local UP_U, LOW_U, HIGH_U = 1.341, 2.32, 0.47        -- height of the origin above the floor, each way
W.UP_U = UP_U
local HOLE_LO, HOLE_HI = UP_U + K.z0, UP_U + K.z1   -- the hole of a skin that stands as it was made

local function skin(out, model, turn, s, u, n, kind)
    local p = { m = model, s = s, n = n, u = u, yaw = 90, pitch = TURN[turn].pitch, kind = kind or "wall", lift = K.tall, turn = turn }
    out[#out + 1] = p
    return p
end

-- n places of a thing `size` wide, spread over [a, b]: where each one starts.
local function spread(a, b, size)
    local n = max(1, ceil((b - a) / size - 1e-4))
    local t = {}
    for k = 0, n - 1 do t[k + 1] = n > 1 and a + k * (b - a - size) / (n - 1) or a end
    return t
end

-- Covers [a, b] of a wall with skins that never go out of [lo, hi]. depth: how far behind the face it starts.
-- Returns false when they cannot.
local function cover(out, model, a, b, lo, hi, depth)
    if b - a < 0.002 then return true end
    local L = W.LAYER
    if b - a >= WIDE or (b - a > TALL and hi - lo >= WIDE and (lo > -huge or hi < huge)) then
        local starts = b - a >= WIDE and spread(a, b, WIDE)
            or { max(lo, min(hi - WIDE, lo > -huge and b - WIDE or a)) }
        for i, t in ipairs(starts) do
            local s = t + K.half
            skin(out, model, "up", s, UP_U, -depth - (i - 1) % 2 * L)
            -- its hole, unless the whole of it lies behind a plain stretch of a neighbour
            local h0, h1 = max(s + TURN.up.h0, a), min(s + TURN.up.h1, b)
            local shut = h1 <= h0
            for j, q in ipairs(starts) do
                local o = q + K.half
                if j ~= i and (h0 >= o - K.half and h1 <= o + TURN.up.h0 or h0 >= o + TURN.up.h1 and h1 <= o + K.half) then shut = true end
            end
            if not shut then
                -- `high` is whole from 0.94 m up, `low` up to 1.85 m: the hole is 0.90 to 2.06 m, so the origin moves up a little.
                local c = max(max(lo, a - 1) + K.tall, min(min(hi, b + 1) - K.tall, (h0 + h1) / 2))
                skin(out, model, "high", c, HIGH_U - 0.06, -depth - (2 + (i - 1) % 2) * L)
            end
        end
        return true
    end
    if hi - lo < TALL then return false end
    local starts = b - a >= TALL and spread(a, b, TALL)
        or { lo > -huge and max(lo, min(a, hi - TALL)) or b - TALL }
    for i, t in ipairs(starts) do
        skin(out, model, "high", t + K.tall, HIGH_U, -depth - (i - 1) % 2 * L)
        skin(out, model, "low", t + K.tall, LOW_U, -depth - (2 + (i - 1) % 2) * L)
    end
    return true
end
W.cover = cover
W.spread = spread

-- What stands behind the faces -----------------------------------------------------------------------------------
W.BLOCK = { model = "prop_am_code_block_5x5", size = 5, thick = 0.1, up = 1.2 }    -- 5 x 5 m, stood up; solid, opaque
W.PANELS = { { model = "prefab_am_wall_partition_02a", w = 3 }, { model = "prefab_am_wall_partition_01b", w = 1.5 } }
W.STONE = { model = "prop_am_bk04_marble_11a_1m3x3m00", w = 1.25, t = 0.02 }

-- Slabs that nobody walks through, over [a, b]. hidden: not drawn, still solid (seen in game on 26 Dec 2026).
function W.slabs(out, a, b, n, hidden)
    local B = W.BLOCK
    local starts = b - a > B.size and spread(a, b, B.size) or { (a + b - B.size) / 2 }
    for i, t in ipairs(starts) do
        out[#out + 1] = { m = B.model, s = t + B.size / 2, n = n - (i - 1) % 2 * 0.004, u = B.up, yaw = 0, pitch = 90,
            kind = "solid", lift = 0, hidden = hidden or nil }
    end
end

-- One wall `len` metres long with its openings (W.by_edge), painted `model`. near0, near1: how far the first opening
-- of the wall at its start (its end) is from the corner, or nil: what sticks out there would be seen from inside.
-- The list also carries `runs`, the painted stretches that can be painted one without the other (vcl_paint), in order:
-- { a, b (what is seen of it, metres along the wall), glass (square metres of window in it) }. The skins of a stretch
-- say which one they are of (`run`): the hole of one is often closed by the next, so they change colour together. The
-- skin around a window is a stretch; so is what lies between two openings. A strip narrower than W.STRIP beside a
-- window goes with it.
W.STRIP = 0.6
function W.wall(len, opens, model, near0, near1)
    local out = {}
    out.runs = {}
    if #opens == 0 then
        if len >= TALL then cover(out, model, 0, len, 0, len, 0) else cover(out, model, 0, len, -huge, huge, 0) end
        if #out > 0 then out.runs[1] = { a = 0, b = len, glass = 0 } end
        for _, p in ipairs(out) do p.run = 1 end
        W.slabs(out, 0, len, -0.012)
        return out
    end
    local seen0, seen1 = near0 ~= nil and near0 < 3, near1 ~= nil and near1 < 3
    local runs, around = out.runs, {}       -- around: the stretch of each window
    -- the piece of wall around each window
    for i, o in ipairs(opens) do
        o.left, o.right = o.a, o.b
        if o.kind == "w" then
            local s, k = o.s + 0.3265, W.KINDS.w
            local p = skin(out, model, "up", s, UP_U, -(i % 2) * W.LAYER)
            o.left, o.right = s - K.half, s + K.half
            local r = { a = max(0, o.left), b = min(len, o.right), glass = k.width * (k.head - k.sill), skins = { p } }
            runs[#runs + 1], around[i] = r, r
        end
    end
    -- What is seen of it: up to the next opening, or to the edge of the skin that lies over the other (the even ones).
    for i, r in pairs(around) do
        local p, q = opens[i - 1], opens[i + 1]
        if p then r.a = max(r.a, p.kind == "w" and (i % 2 == 1 and min(p.right, opens[i].a) or 0) or p.b) end
        if q then r.b = min(r.b, q.kind == "w" and (i % 2 == 1 and max(q.left, opens[i].b) or len) or q.a) end
    end
    for i = 1, #opens + 1 do
        local p, q = opens[i - 1], opens[i]
        local lo, hi = p and p.b or -huge, q and q.a or huge
        local a, b = p and p.right or 0, q and q.left or len
        local w0, w1 = max(lo, 0), min(hi, len)          -- the stretch of wall itself
        local wide = w1 - w0
        if wide > W.TOUCH then
            local l, h = lo, hi
            if not p and (seen0 or wide >= TALL) then l = wide >= TALL and 0 or -0.95 end
            if not q and (seen1 or wide >= TALL) then h = wide >= TALL and len or len + 0.95 end
            local first, from, to = #out + 1, max(a, w0), min(b, w1)
            if cover(out, model, from, to, l, h, 3 * W.LAYER) then
                if #out >= first then
                    local r = to - from < W.STRIP and (around[i - 1] or around[i]) or nil
                    if r then
                        r.a, r.b = min(r.a, from), max(r.b, to)
                    else
                        r = { a = from, b = to, glass = 0, skins = {} }
                        runs[#runs + 1] = r
                    end
                    for k = first, #out do r.skins[#r.skins + 1] = out[k] end
                end
            else
                -- A pier too narrow for the painted pieces: a stone one, on purpose.
                local S = W.STONE
                local from = wide >= S.w and spread(w0, w1, S.w) or { p and w0 or w1 - S.w }
                for k, t in ipairs(from) do
                    out[#out + 1] = { m = S.model, s = t + S.w, n = 0.004 - S.t + ((k - 1) % 2) * 0.003, u = 0, yaw = 90, kind = "cladding", lift = 0 }
                end
            end
            -- opaque behind it, against the sun and the rain
            for _, g in ipairs(W.PANELS) do
                local fits = wide >= g.w or g.w == 1.5 and (not p and not seen0 or not q and not seen1)
                if fits then
                    for k, t in ipairs(wide >= g.w and spread(w0, w1, g.w) or { p and w0 or w1 - g.w }) do
                        out[#out + 1] = { m = g.model, s = t + g.w / 2, n = -0.126 - (k - 1) % 2 * 0.03, u = 0, yaw = 180, kind = "wall", lift = 0 }
                    end
                    break
                end
            end
        end
    end
    table.sort(runs, function(p, q) return p.a < q.a end)
    for n, r in ipairs(runs) do
        for _, p in ipairs(r.skins) do p.run = n end
        r.skins = nil
    end
    local function put(m, s, n, u, yaw, lift, kind) out[#out + 1] = { m = m, s = s, n = n, u = u, yaw = yaw, lift = lift, kind = kind } end
    for _, o in ipairs(opens) do
        local k = W.KINDS[o.kind]
        if o.kind == "entry" then
            -- nothing here: the frame and the leaf are put by vcl_shell
        elseif o.kind == "w" then
            put("prop_am_window_tw2_01a", o.s - 0.8525, 0, 0.88, 0, 0, "window")
            -- opaque under and over the hole
            put(W.PANELS[1].model, o.s, -0.19, 0.875 - 3.594, 180, 0, "wall")
            put(W.PANELS[1].model, o.s, -0.19, 2.09, 180, 0, "wall")
        elseif o.kind == "b" then
            put("prop_am_door_res_sliding_03a_frame", o.s - 2.013, -0.06, 0, 0, 0, "window")
            put("prop_am_door_res_sliding_03a_l", o.s - 1.06, -0.06, 0.03, 0, 0, "window")
            put("prop_am_door_res_sliding_03a_r", o.s + 1.06, -0.06, 0.03, 0, 0, "window")
        else
            for i = 1, k.glass do put("glass_frag_bk04_apt_3m_2m95", o.a + 3 * i - 1.5, -0.05, 0, 0, 0, "window") end
        end
        if o.dress == "c" then put("mint_dd_curtain_01b", o.hang or o.s, 0.06, 0.02, 180, 0, "curtain")
        elseif o.dress == "v" then put("mint_blind_vertical_1m9_1m2_01a", o.s, 0.13, 2.16, 180, 1.283, "curtain")
        elseif o.dress == "r" then put("mint_ky35_hse1b_rollerblind_down_01a", o.s, 0.05, 1.70, 180, 0.77, "curtain") end
    end
    local door = nil
    for _, o in ipairs(opens) do if o.kind == "entry" then door = o end end
    if door then
        -- From each side of the door outwards; what is too long goes past the corners, where nobody is.
        local B = W.BLOCK
        for side, edge in pairs({ [-1] = door.a, [1] = door.b }) do
            local to, k = side < 0 and edge or len - edge, 0
            while k * B.size < to do
                out[#out + 1] = { m = B.model, s = edge + side * (k + 0.5) * B.size, n = -0.29 - k % 2 * 0.004, u = B.up, yaw = 0, pitch = 90,
                    kind = "solid", lift = 0, hidden = true }
                k = k + 1
            end
        end
    else
        W.slabs(out, 0, len, -0.29, true)
    end
    return out
end

-- The ceiling ---------------------------------------------------------------------------------------------------
-- A place in [from, to] for the middle of a thing `half` to each side, as far inside [lo, hi] as it can be; and how
-- much of it stays outside.
local function mid(from, to, lo, hi, half)
    local c = lo + half <= hi - half and max(lo + half, min(hi - half, (from + to) / 2)) or (lo + hi) / 2
    c = max(from, min(to, c))
    return c, max(0, lo - c + half) + max(0, c + half - hi)
end
-- A plain painted face laid flat over [lo, hi] x [0, d]: whole tiles, and one more skin over each hole that shows.
-- Returns { { a, t, up, yaw }, ... } (roll 90): a across, t deep, up above the face.
local function tiles(lo, hi, d, turned)
    -- not turned: long side deep. turned: long side across (the rest is the same with the two swapped).
    local x0, x1, y1 = lo, hi, d
    local y0 = 0
    if turned then x0, x1, y0, y1 = 0, d, lo, hi end
    local function starts(a, b, size) return b - a >= size and spread(a, b, size) or { (a + b - size) / 2 } end
    local xs, ys, out, holes = starts(x0, x1, TALL), starts(y0, y1, WIDE), {}, {}
    for i, x in ipairs(xs) do
        for j, y in ipairs(ys) do
            local cx, cy = x + K.tall, y + K.half
            out[#out + 1] = { cx, cy, ((i - 1) % 2 + 2 * ((j - 1) % 2)) * W.LAYER }
            holes[#holes + 1] = { i, j, cx, cy }
        end
    end
    -- the hole of a tile: across [z0, z1], deep [y0, y1] of the skin (turned: across the other way, see below)
    local z0, z1 = K.z0, K.z1
    if turned then z0, z1 = K.z0, K.z1 end
    for n, h in ipairs(holes) do
        local a0, a1 = max(h[3] + z0, x0), min(h[3] + z1, x1)
        local b0, b1 = max(h[4] + K.y0, y0), min(h[4] + K.y1, y1)
        local shut = a1 <= a0 or b1 <= b0
        for _, q in ipairs(holes) do
            if q ~= h and not shut and a0 >= q[3] - K.tall and a1 <= q[3] + K.tall and b0 >= q[4] - K.half and b1 <= q[4] + K.half
                and (b1 <= q[4] + K.y0 or b0 >= q[4] + K.y1 or a1 <= q[3] + z0 or a0 >= q[3] + z1) then shut = true end
        end
        if not shut then
            -- A skin whose plain stretch lies over the hole: along the tile or across it, either way round, whichever
            -- hangs least outside the room (seen from inside through a glass wall, 26 Dec 2026).
            local best, least
            for _, way in ipairs({ { b0, b1, y0, y1, a0, a1, x0, x1 }, { a0, a1, x0, x1, b0, b1, y0, y1 } }) do
                local c, side = mid(way[6] - K.tall, way[5] + K.tall, way[7], way[8], K.tall)
                for _, flip in ipairs({ false, true }) do
                    local from, to = way[2] - K.y0, way[1] + K.half
                    if flip then from, to = way[2] - K.half, way[1] + K.y0 end
                    local far, over = mid(from, to, way[3], way[4], K.half)
                    if not best or over + side < least - 1e-6 then
                        least = over + side
                        best = way[1] == b0 and way[3] == y0 and { c, far, flip = flip } or { far, c, flip = flip, quarter = true }
                    end
                end
            end
            best[3], best.patch = (4 + n % 4) * W.LAYER, true
            out[#out + 1] = best
        end
    end
    return out
end
function W.ceiling(lo, hi, d)
    local a, b = tiles(lo, hi, d, false), tiles(lo, hi, d, true)
    local best, turned = a, false
    if #b < #a then best, turned = b, true end
    local out = {}
    for i, p in ipairs(best) do
        -- roll 90 brings z across and x down. Turned a quarter to the right, y goes across and z towards the door.
        local yaw = (turned and -90 or 0) + (p.quarter and -90 or 0) + (p.flip and 180 or 0)
        if turned then
            if p.quarter then yaw = yaw + 360 end
            out[i] = { a = p[2], t = d - p[1], up = p[3], yaw = yaw }
        else
            out[i] = { a = p[1], t = p[2], up = p[3], yaw = yaw }
        end
    end
    return out
end

return W
