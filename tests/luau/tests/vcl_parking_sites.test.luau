-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Where a car reaches a building: the twelve homes for sale, then any door of the map.
local T = require("vise_test")
local S = require("vcl_parking_sites")
local L = require("vcl_listings")
local B = require("vcl_buildings")
local M = require("vcl_methods")

local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function record(l)                       -- as vcl_remote keeps a home at the door of a listing
    local at = M.spot(B.get(l.site), l.door)
    return { n = 3, x = at.x, y = at.y, z = at.z, heading = at.heading, site = l.site, door = l.door, sale = L.sale(l) }
end

T.test("every home for sale has a site, whole and never told as seen", function()
    local n, keys = 0, {}
    for _, l in ipairs(L.list()) do
        local s = S.of(l.id)
        T.truthy(s, l.id)
        T.equal(s.seen, false)
        T.truthy(string.find("ABCD", s.class, 1, true) and #s.class == 1, l.id)
        T.truthy(not keys[s.key], "two addresses, one key: " .. s.key)
        keys[s.key] = true
        T.equal(table.concat(s.homes, ","), l.id)
        T.truthy(s.preset ~= "" and s.foot, l.id)
        if s.class == "D" then T.equal(s.access, nil) else T.truthy(s.access, l.id) end
        T.truthy((s.class ~= "A" and s.class ~= "B") or s.native, l.id .. ": a class without its car park")
        T.truthy(s.class ~= "B" or s.native.lacks, l.id .. ": what is missing is not said")
        n = n + 1
    end
    T.equal(n, 12)
    T.equal(#S.list(), 12)
end)

T.test("the places are near the door, on its level, and apart from one another", function()
    for _, l in ipairs(L.list()) do
        local s, home = S.of(l.id), record(l)
        T.truthy(dist(s.foot, home) < 30, l.id .. " foot")
        local all = { s.access, table.unpack(s.spare) }
        for i, p in ipairs(all) do
            T.truthy(dist(p, home) < 95 and math.abs(p.z - home.z) < 9, l.id .. " place " .. i)
            T.truthy(p.h >= -math.pi - 0.001 and p.h <= math.pi + 0.001, l.id .. " heading " .. i)
            for k = i + 1, #all do T.truthy(dist(p, all[k]) > 2.4, l.id .. " places " .. i .. " and " .. k) end
        end
    end
end)

T.test("a car park of the map: its entrance, what is missing, the places inside", function()
    local villa, starter = S.of("villa"), S.of("starter")
    T.equal(starter.native, nil)
    T.equal(villa.class, "A")
    T.equal(villa.native.lacks, nil)
    T.equal(#villa.native.places, 2)
    for _, id in ipairs({ "villa", "suburban" }) do
        local n = S.of(id).native
        T.equal(n.kind, "garage")
        for _, p in ipairs(n.places) do T.truthy(dist(p, n) < 7 and math.abs(p.z - n.z) < 0.5, id) end
    end
    for _, s in ipairs(S.list()) do
        if s.native then T.truthy(s.native.name ~= "" and s.native.x and s.native.y and s.native.z, s.key) end
    end
end)

T.test("a home, its listing and its record give the same key", function()
    for _, l in ipairs(L.list()) do
        T.equal(S.key(l.id), l.site)
        T.equal(S.key(record(l)), l.site)
        T.equal(S.of(record(l)).access.x, S.of(l.id).access.x)
    end
    -- another door of the same building
    local tower = L.get("tower")
    local other = record({ site = tower.site, door = 1, id = "x", price = 1, w = 8, d = 6 })
    T.equal(S.key(other), S.key("tower"))
end)

T.test("the id of a record goes through the finder", function()
    T.equal(S.of("remote.3"), nil)
    local r = record(L.get("loft"))
    S.find = function(id) return id == "remote.3" and r or nil end
    T.equal(S.key("remote.3"), S.key("loft"))
    S.find = nil
end)

T.test("nothing sensible asked, nothing answered", function()
    for _, v in ipairs({ "", "nobody", 12, true, {} }) do
        T.equal(S.of(v), nil)
        T.equal(S.key(v), nil)
    end
    T.equal(S.of(nil), nil)
    T.equal(S.get(""), nil)
    T.equal(S.get("at_m1188"), nil)
    T.equal(S.near(0 / 0, 0, 0), nil)
    T.equal(S.near(1e9, 0, 0), nil)
    T.equal(S.near("1", 0, 0), nil)
end)

T.test("a fresh table each time", function()
    local a = S.of("starter")
    a.access.x, a.homes[1] = 0, "x"
    T.truthy(S.of("starter").access.x ~= 0)
    T.equal(S.of("starter").homes[1], "starter")
end)

T.test("any place of the map: the nearest point where the map parks a car", function()
    -- Four points of the map files, one in each part of the map. The index keeps one every 20 m.
    for _, p in ipairs({ { -1170.721, 832.485, 4.295 }, { -6812.943, 177.703, 10.942 }, { 1694.577, 2340.942, 2.091 }, { -714.537, -576.927, 1.975 } }) do
        local n = S.near(p[1], p[2], p[3])
        T.truthy(n and n.d < 20.5, p[1] .. " " .. tostring(n and n.d))
        T.truthy(math.abs(n.z - p[3]) < 3)
        T.truthy(math.abs(dist(n, { x = p[1], y = p[2] }) - n.d) < 1e-6)
    end
    T.equal(S.near(-20000 + 1, 0, 0), nil)
    T.equal(S.near(-1170, 832, 104), nil)       -- a hundred metres up: not a place for this door
end)

T.test("the nearest is the nearest, across the edges of the tiles and the two files", function()
    -- compared with a wider look from the same point: nothing nearer may appear
    for k = 0, 40 do
        T.wait(0.02)
        local x, y = S.SPLIT * S.TILE - 60 + k * 3, -6000 + k * 260
        local n, wide = S.near(x, y, 4, 60), S.near(x, y, 4, 250)
        if n then T.equal(n.d, wide.d) elseif wide then T.truthy(wide.d > 60) end
    end
end)

T.test("a home at any door: class C with a place, D without ; neighbours share the key of their place", function()
    local a = { n = 1, x = -1150, y = 830, z = 5.3, heading = 1.0 }
    local s = S.of(a)
    T.equal(s.class, "C")
    T.truthy(s.generic and s.seen == false and s.away <= S.REACH)
    T.equal(S.key(a), s.key)
    T.truthy(math.abs(s.foot.z - 4.3) < 1e-9 and math.abs(math.abs(s.foot.h - 1.0) - math.pi) < 1e-9)
    local b = { n = 2, x = -1149, y = 830.5, z = 5.3, heading = 1.0 }
    T.equal(S.key(b), s.key)
    local far = S.of({ x = 9000, y = 9000, z = 5, heading = 0 })
    T.equal(far.class, "D")
    T.equal(far.access, nil)
    T.truthy(far.key ~= s.key)
end)

T.test("an address that is not in the list goes by its way in from the street", function()
    local n, with = 0, 0
    for i, b in ipairs(B.PLACES) do
        if i % 8 == 0 then
            T.wait(0.05)
            local at = M.spot(b, 1)
            local s = S.of({ x = at.x, y = at.y, z = at.z, heading = at.heading, site = b.id })
            T.equal(s.key, b.id)
            n = n + 1
            if s.access then with = with + 1 end
        end
    end
    vise.log(string.format("addresses with a place for a car within %d m: %d of %d", S.REACH, with, n))
    T.truthy(n >= 25 and with > n / 2)
end)

T.test("what each home for sale promises for a car: its kind, its places, two of them in a building of high standing", function()
    local Sites, Plans, P = require("vcl_parking_sites"), require("vcl_parking_plan"), require("vcl_parking")
    local n = 0
    for _, s in ipairs(Sites.list()) do
        for _, id in ipairs(s.homes) do
            n = n + 1
            local said = P.promise(Sites, Plans, id)
            local places = 0                                -- (a workshop bay is bought apart: it is not promised)
            for _, b in ipairs(Plans.get(s.preset).bays) do if b.t ~= "workshop" then places = places + 1 end end
            T.truthy(said:find(", " .. places .. " places, ", 1, true), id .. ": " .. said)
            T.truthy(said:find((id == "tower" or id == "penthouse") and "2 included" or "1 included", 1, true), id .. ": " .. said)
        end
    end
    T.equal(n, 12)
    T.equal(P.promise(Sites, Plans, "villa"), "Private garage, 3 places, 1 included")
    T.equal(P.promise(Sites, Plans, "nowhere"), nil)
end)
