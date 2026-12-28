-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The bags a tenant leaves (vcl_mess), and the home without a bed nobody rents, in the whole rental life.
local T = require("vise_test")
local world, A = require("vcl_life_world").world, "remote.1"
local Claims = require("vcl_claims")
local G = require("vcl_geometry")
local Mess = require("vcl_mess")

-- A bare room of 8 x 7 and objects that come late.
local function room(o)
    o = o or {}
    local w = { objects = {}, n = 0, clock = 0, inside = "remote.1", kind = "trash", uid = 1, items = {}, walls = {}, logs = {} }
    w.claims = Claims.new()
    w.frame = { x = 100, y = 50, z = 10, h = 0.7, heading = 0.7 }
    local props = { valid = function(m) return m ~= o.missing end, solid = function(e, on) w.objects[e].solid = on end,
        request = function(m, x, y, z) w.n += 1 w.objects[w.n] = { model = m, x = x, y = y, z = z, at = w.clock + (o.late or 0.4) } return true end,
        find = function(m, x, y, z, r)
            for e, p in pairs(w.objects) do
                if p.model == m and p.at <= w.clock and math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2 + (p.z - z) ^ 2) <= r then return e end
            end
        end,
        where = function(e) local p = w.objects[e] return p.x, p.y, p.z end, freeze = function(e) w.objects[e].frozen = true end,
        place = function(e, x, y, z, h) local p = w.objects[e] p.x, p.y, p.z, p.h = x, y, z, h end,
        exists = function(e) return w.objects[e] ~= nil end, delete = function(e) w.objects[e] = nil end }
    w.mess = Mess.new({ props = props, claims = w.claims, log = function(s) table.insert(w.logs, s) end, where = function() return w.inside end,
        incident = function() if w.kind then return w.kind, w.uid end end, frame = function() return not o.unbuilt and w.frame or nil end,
        home = function() return { w = o.w or 8, d = o.d or 7 } end, items = function() return w.items end, walls = function() return w.walls end,
        def = function(m) return m == "wide" and { bb_min = { -1.5, -0.5, 0 }, bb_max = { 1.5, 0.5, 0.8 } } or m == "rug" and { bb_min = { -4, -4, 0 }, bb_max = { 4, 4, 0.02 } } or nil end })
    function w.run(s) for _ = 1, math.floor(s / 0.05 + 0.5) do w.clock += 0.05 w.mess:tick(0.05) end end
    function w.count() local n = 0 for _ in pairs(w.objects) do n += 1 end return n end
    function w.put(model, lx, ly, h)
        local x, y, z, wh = G.to_world(w.frame, lx, ly, 0, h or 0)
        table.insert(w.items, { model = model, x = x, y = y, z = z, h = wh })
    end
    return w
end

T.test("three bags, inside, on the floor, never in the way ; gone with the incident, the visit or the script", function()
    for _, size in ipairs({ { 8, 7 }, { 3, 3 }, { 14, 10 } }) do
        local w = room({ w = size[1], d = size[2] })
        w.run(3)
        T.equal(w.count(), 3)
        for _, p in pairs(w.objects) do
            local lx, ly = G.to_local(w.frame, p.x, p.y, p.z, 0)
            T.truthy(math.abs(lx) <= size[1] / 2 - 0.3 and ly >= 0.3 and ly <= size[2] - 0.3, "inside")
            T.truthy(p.solid == false and p.frozen and math.abs(p.z - 10) < 0.05)
        end
        local at = w.mess:at("remote.1", "trash")
        local lx, ly = G.to_local(w.frame, at.x, at.y, at.z, 0)
        if size[1] >= 8 then T.truthy(math.sqrt(lx * lx + ly * ly) > 2.5, "far from the way out") end
        w.kind = nil
        w.run(1)
        T.equal(w.count(), 0)
        T.equal(next(w.claims.held), nil)
        w.kind = "party"
        w.run(3)
        T.equal(w.count(), 3)
        w.inside = nil
        w.run(1)
        T.equal(w.count(), 0)
        w.inside = "remote.1"
        w.run(3)
        w.mess:clear()
        T.equal(w.count(), 0)
        T.equal(next(w.claims.spots), nil)
    end
end)

T.test("not in the furniture nor in a partition ; a rug does not count ; the work stays where the bags are", function()
    local w = room()
    w.put("wide", 3.4, 2.8, math.rad(90))
    w.put("rug", 0, 3.5)
    w.walls = { { x1 = -4, y1 = 2.8, x2 = 0, y2 = 2.8 } }
    w.run(3)
    T.equal(w.count(), 3)
    for _, p in pairs(w.objects) do
        local lx, ly = G.to_local(w.frame, p.x, p.y, p.z, 0)
        T.truthy(not (lx > 2.6 and ly > 1.0 and ly < 4.6), "not in the sofa")
        T.truthy(not (lx < 0.3 and math.abs(ly - 2.8) < 0.39), "not in the partition")
    end
    local a = w.mess:at("remote.1", "trash")
    w.items = {}
    local b = w.mess:at("remote.1", "trash")
    T.near(a.x, b.x, 1e-6)
    T.equal(w.mess:at("remote.1", "leak"), nil)
end)

T.test("late, refused, already there, or left before they came: never a double, never one left behind", function()
    local w = room({ late = 2 })
    w.run(1)
    w.inside = nil
    w.run(4)
    T.equal(w.count(), 0)
    T.equal(#w.mess.late, 0)
    w = room({ missing = "prop_am_binbag_07a" })
    w.run(3)
    T.equal(w.count(), 2)
    -- the script stopped without cleaning: the next one takes them over
    local old = w.objects
    local v = room()
    v.objects, v.n, v.clock = old, w.n, w.clock
    v.run(3)
    T.equal(v.count(), 3)
    v = room({ unbuilt = true })
    v.run(3)
    T.equal(v.count(), 0)
    v = room()
    v.kind = "leak"
    v.run(3)
    T.equal(v.count(), 0)
end)

T.test("in the game: nobody rents a home without a bed ; the garbage stands in the room and is carried out by hand", function()
    local w = world()
    w.start()
    w.run(1)
    w.buy(A)
    local ok, code = w.rentals:offer(A)
    T.truthy(ok == false and code == "no_bed")
    w.let(A)
    w.incident(A, "trash")
    local function bags() local n = 0 for _, o in pairs(w.objects) do if string.find(o.model, "binbag", 1, true) then n += 1 end end return n end
    T.equal(bags(), 0, "nobody is there")
    T.truthy(w.life.incidents:accept(A))
    w.enter(A)
    w.run(3)
    T.equal(bags(), 3)
    local at = w.life.mess:at(A, "trash")
    w.me = { x = at.x, y = at.y, z = at.z + 1, h = 0 }
    w.run(2)
    w.e = true
    w.run(20)
    T.equal(w.life.incidents:type_at(A), nil, "done by hand")
    w.run(1)
    T.equal(bags(), 0)
    w.faults()
end)
