-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- A home of the list or a ready-made plan of the Studio, whole: its walls, its doors, its furniture as boxes, and a player who has
-- a body (he does not stand in a wall, a piece of furniture nor a solid leaf), a hand (the clips move him as in the game) and
-- legs (he walks round what is in his way). For the tests of the inner doors.
local G = require("vcl_geometry")
local A = require("vcl_architect")
local Catalog = require("vcl_furniture_catalog")
local Claims = require("vcl_claims")
local Doors = require("vcl_inner_doors")
local Entry = require("vcl_entry")
local Fake = require("vcl_fake_world")
local Listings = require("vcl_listings")

local W = {}
W.STEP = 0.25               -- metres between two places
W.HALF = 0.25               -- half his body, for the walls and the furniture
W.PACE = 1.5                -- metres a second
W.rest = nil                -- called now and then: VISE stops a callback that runs too long
local sin, cos, abs, sqrt, max, min = math.sin, math.cos, math.abs, math.sqrt, math.max, math.min

local function stored(raw, key)
    local out = {}
    for part in (raw:match(key .. "=([^\n]*)") or ""):gmatch(key == "models" and "[^,]+" or "[^;]+") do
        local f = {}
        for v in part:gmatch("[^,]+") do f[#f + 1] = tonumber(v) or v end
        out[#out + 1] = f
    end
    return out
end

-- { id, w, d, text } of the twelve homes, then of the plans that are not sold.
function W.plans()
    local out = {}
    for _, h in ipairs(Listings.list()) do
        local info = Listings.get(h.id)
        out[#out + 1] = { id = h.id, name = info.name, w = info.w, d = info.d, text = require("vcl_listing_" .. h.id), sold = true }
    end
    for _, p in ipairs(require("vcl_door_plans")) do p.name = p.id out[#out + 1] = p end
    return out
end

local catalog = nil
-- Its furniture in the property's frame.
function W.items(plan)
    local names, out = stored(plan.text, "models"), {}
    for i, f in ipairs(stored(plan.text, "items")) do out[i] = { model = names[f[1]][1], x = f[2], y = f[3], z = f[4], h = math.rad(f[5]), ghost = f[6] == 1 } end
    return out
end
function W.def(model)
    catalog = catalog or Catalog.new(require("vcl_furniture_data"))
    return catalog:def(model)
end

-- Metres his body still goes on while the clip of a pushed door fades, in a quarter of a second. Set so that the code played in game on
-- 28 Dec 2026 leaves them here where it left them there: 0.39 m from the closed leaf (Lucia), 0.34 m (Jason).
W.DRIFT = { lucia = 0.05, jason = 0.10 }
-- o: who ("jason", "lucia" when not said), legs (false: this game does not walk him), furnished, and what Doors.new is given besides (people, editing). The frame stands at (100, 100, 50), its floor at 49.
function W.new(plan, o)
    o = o or {}
    local s = { plan = plan, press = false, busy = false, logs = {}, w = Fake.new({ delay = 0 }), frame = { x = 100, y = 100, z = 50, heading = 0, n = 1 } }
    s.w.port.heading = function(h) return s.w.objects[h].h end
    s.w.player = { x = 100, y = 60, z = 50 }
    local room, store = { w = plan.w, d = plan.d }, {}
    local function slot(k) return { load = function() return 0, store[k] end, save = function(_, t) store[k] = t return true end } end
    local function frames() return s.frame end
    s.a = A.new({ slots = { slot("A"), slot("B") }, frames = frames, owned = function() return true end, room = function() return room end })
    s.a:tick(1)
    local walls = {}
    for i, f in ipairs(stored(plan.text, "walls")) do
        walls[i] = { x1 = f[1], y1 = f[2], x2 = f[3], y2 = f[4], z = f[5], style = f[6], openings = {} }
        for k = 7, #f, 2 do walls[i].openings[#walls[i].openings + 1] = { at = f[k], width = f[k + 1] } end
    end
    for _, f in ipairs(stored(plan.text, "doors")) do walls[f[1]].openings[f[2]].door = { model = f[3], hinge = f[4], swing = f[5], open = f[6] == 1 } end
    local world = {}
    for i, it in ipairs(o.furnished and W.items(plan) or {}) do world[i] = { model = it.model, x = 100 + it.x, y = 100 + it.y, z = 50 + it.z, h = it.h, ghost = it.ghost } end
    -- The boxes of all of it once, then those around a door, as vcl_interiors_app does.
    s.boxes = {}
    for _, it in ipairs(world) do
        local d = not it.ghost and W.def(it.model)
        if d and d.bb_min then
            local b = G.footprint(d.bb_min, d.bb_max, it.x, it.y, it.z, it.h)
            b.ox, b.oy, b.model = it.x, it.y, it.model
            s.boxes[#s.boxes + 1] = b
        end
    end
    local function near(_, x, y)
        local out = {}
        for _, b in ipairs(s.boxes) do if abs(b.ox - x) < Doors.LARGEST and abs(b.oy - y) < Doors.LARGEST then out[#out + 1] = b end end
        return out
    end

    -- The player.
    local P = { heading = 0 }
    s.p = P
    function P.where() return s.w.player.x, s.w.player.y, s.w.player.z, P.heading end
    function P.stand(x, y, z, h)
        P.jump = max(P.jump or 0, sqrt((x - s.w.player.x) ^ 2 + (y - s.w.player.y) ^ 2))
        P.spin = max(P.spin or 0, abs(G.delta(h, P.heading)))
        s.w.player, P.heading = { x = x, y = y, z = z }, h
    end
    function P.shift(x, y, z)
        P.at0 = { P.at0[1] + x - s.w.player.x, P.at0[2] + y - s.w.player.y }
        s.w.player = { x = x, y = y, z = z }
    end
    function P.well() return true end
    function P.ready() return true end
    function P.start(way)
        P.way, P.t, P.at0, P.starts = way, way.phase * way.len, { s.w.player.x, s.w.player.y }, (P.starts or 0) + 1
        P.adv = way.name == "take" and Entry.locked_adv or Entry.adv
        P.from = P.adv(P.t)
    end
    function P.playing() return P.way ~= nil end
    function P.stop()
        if P.way and P.way.name == "push" then P.fade, P.faded = W.DRIFT[o.who or "lucia"], 0 end
        P.way = nil
    end
    function P.moving() return s.keys == true end
    -- The game's own walk, 1.4 m a second ; he turns to where he goes.
    if o.legs ~= false then
        function P.walk(x, y) P.goal, P.walks = { x, y }, (P.walks or 0) + 1 return true end
    end
    function P.halt() P.goal = nil return true end
    function P.sound() end
    local function box_hit(b, ax, ay, bx, by, grow)
        local c, k = cos(b.heading or 0), sin(b.heading or 0)
        local px, py, dx, dy = ax - b.x, ay - b.y, bx - ax, by - ay
        local u, v, du, dv = px * c + py * k, py * c - px * k, dx * c + dy * k, dy * c - dx * k
        local t0, t1 = 0, 1
        for _, q in ipairs({ { u, du, b.hx + grow }, { v, dv, b.hy + grow } }) do
            if abs(q[2]) < 1e-9 then if abs(q[1]) >= q[3] then return false end
            else
                local a, e = (-q[3] - q[1]) / q[2], (q[3] - q[1]) / q[2]
                if a > e then a, e = e, a end
                t0, t1 = max(t0, a), min(t1, e)
                if t0 >= t1 then return false end
            end
        end
        return true
    end
    s.box_hit = box_hit
    -- What stops a ray at height z, or a body: walls always, furniture as high as that.
    function s.hit(ax, ay, bx, by, z, grow, around)
        for _, b in ipairs(around or s.d.homes.flat and s.d.homes.flat.walls or {}) do if box_hit(b, ax, ay, bx, by, grow or 0) then return true end end
        for _, b in ipairs(around and {} or s.boxes) do
            if (z and b.zmin < z and b.zmax > z or not z and b.zmin < 50.6 and b.zmax > 49.25) and box_hit(b, ax, ay, bx, by, grow or 0) then return true end
        end
        return false
    end
    function P.ray(ax, ay, az, bx, by) if s.hit(ax, ay, bx, by, az) then return ax, ay, az end return nil end

    s.d = Doors.new({ world = s.w.port, architect = s.a, frames = frames, room = function() return room end, ids = function() return { "flat" } end,
        zones = function() return { { x = 100, y = 100 + plan.d / 2, hx = plan.w / 2 + 60, hy = 60, zmin = 48, zmax = 53 } } end, owned = function() return true end,
        reach = o.hand ~= false and P or false, claims = Claims.new(), furniture = near, furnished = function() return 1 end, people = o.people, editing = o.editing,
        facing = function() return P.heading end, pressed = function() local p = s.press s.press = false return p end, busy = function() return s.busy end,
        hint = function(t, x, y) s.hint, s.hint_x, s.hint_y = t, x, y end, log = function(t) s.logs[#s.logs + 1] = t end })
    assert(s.a:set_walls("flat", walls))
    function s.tick(dt)
        if P.way then
            P.t = P.t + dt * P.way.rate
            local d = P.adv(P.t) - P.from
            s.w.player = { x = P.at0[1] - sin(P.heading) * d, y = P.at0[2] + cos(P.heading) * d, z = 50 }
        end
        if P.fade then
            -- As fast at first as he walked, then slower: at the end of the quarter of a second he stands.
            local a = min(0.25, P.faded + dt)
            local function k(t) return 1 - (1 - t / 0.25) ^ 2 end
            local d = P.fade * (k(a) - k(P.faded))
            P.faded = a
            s.w.player = { x = s.w.player.x - sin(P.heading) * d, y = s.w.player.y + cos(P.heading) * d, z = 50 }
            if a >= 0.25 then P.fade = nil end
        end
        if P.goal then
            local dx, dy = P.goal[1] - s.w.player.x, P.goal[2] - s.w.player.y
            local d = sqrt(dx * dx + dy * dy)
            if d > 0.01 then
                local n = min(1, 1.4 * dt / d)
                P.heading = math.atan2(-dx, dy)
                s.w.player = { x = s.w.player.x + dx * n, y = s.w.player.y + dy * n, z = 50 }
            end
        end
        s.w.advance(dt)
        s.d:tick(dt)
    end
    function s.run(seconds, each)
        for _ = 1, math.floor(seconds / 0.05 + 0.5) do
            s.tick(0.05)
            if each then each() end
        end
    end
    function s.go(x, y) s.w.player = { x = x, y = y, z = 50 } end
    function s.look(x, y) P.heading = math.atan2(s.w.player.x - x, y - s.w.player.y) end
    return s
end

-- The leaf of a door as it stands: its hinge, its free edge.
function W.leaf(r, a)
    a = a or r.a
    if r.slides then
        local c, k = cos(r.base), sin(r.base)
        return r.x + c * a, r.y + k * a, r.x + c * (a + r.m.w), r.y + k * (a + r.m.w)
    end
    local h = r.base + r.turn * a
    return r.x, r.y, r.x + cos(h) * r.m.w, r.y + sin(h) * r.m.w
end
function W.gap(r, a, px, py)
    local x1, y1, x2, y2 = W.leaf(r, a)
    local t = max(0, min(1, ((px - x1) * (x2 - x1) + (py - y1) * (y2 - y1)) / r.m.w ^ 2))
    return sqrt((px - x1 - (x2 - x1) * t) ^ 2 + (py - y1 - (y2 - y1) * t) ^ 2)
end

-- Every place round a door where he can stand and come to, while its leaf stands open by a: a grid from the middle of the
-- opening, as far as `far`. Returns the list, and by[ix][iy]. Each: { x, y, ix, iy, from (towards the opening), steps }.
function W.places(s, r, a, far)
    local c, k = cos(r.base), sin(r.base)
    local list, by, n = {}, {}, math.floor(far / W.STEP)
    local near = {}                 -- what may be in his way there
    for k, all in ipairs({ s.d.homes.flat.walls, s.boxes }) do
        for _, b in ipairs(all) do
            local dx, dy, c2, k2 = r.cx - b.x, r.cy - b.y, cos(b.heading or 0), sin(b.heading or 0)
            local reach = far * 1.5 + W.HALF
            if (k == 1 or b.zmin < 50.6 and b.zmax > 49.25) and abs(dx * c2 + dy * k2) < b.hx + reach and abs(dy * c2 - dx * k2) < b.hy + reach then near[#near + 1] = b end
        end
    end
    local function free(x, y) return W.gap(r, a, x, y) > 0.30 and not s.hit(x, y, x, y, nil, W.HALF, near) end
    local function put(ix, iy, from)
        if abs(ix) > n or abs(iy) > n or by[ix] and by[ix][iy] ~= nil then return end
        local x, y = r.cx + (c * ix - k * iy) * W.STEP, r.cy + (k * ix + c * iy) * W.STEP
        by[ix] = by[ix] or {}
        if from then
            -- not through a solid leaf
            local mx, my = (x + from.x) / 2, (y + from.y) / 2
            if W.gap(r, a, mx, my) < 0.15 then return end
        end
        local ok = free(x, y)
        by[ix][iy] = false
        if ok then
            local q = { x = x, y = y, ix = ix, iy = iy, from = from, steps = from and from.steps + 1 or 0 }
            by[ix][iy] = q
            list[#list + 1] = q
        end
    end
    for iy = -2, 2 do put(0, iy) end
    local at = 1
    while list[at] do
        if at % 120 == 0 and W.rest then W.rest() end
        local q = list[at]
        at = at + 1
        put(q.ix + 1, q.iy, q) put(q.ix - 1, q.iy, q) put(q.ix, q.iy + 1, q) put(q.ix, q.iy - 1, q)
    end
    return list, by
end

return W
