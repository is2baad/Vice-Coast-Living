-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL methods: how a home is made, for every property and every surveyed building.
local T = require("vise_test")
local Methods = require("vcl_methods")
local Buildings = require("vcl_buildings")
Buildings.BUILDER = true
local Remote = require("vcl_remote")
local Catalog = require("vcl_catalog")

local function near(a, b, eps) return math.abs(a - b) <= (eps or 1e-3) end

T.test("every property of the catalog has a method; a remote home is remote", function()
    local seen = {}
    for _, def in ipairs(Catalog) do
        local m = Methods.of_definition(def)
        T.truthy(Methods.LABEL[m] ~= nil, "a known method for " .. tostring(def.id))
        seen[m] = true
    end
    T.truthy(seen.native and seen.physical, "the catalog has a game interior and a built one")
    local list = {}
    local h = Remote.create(list, { x = 10, y = 20, z = 5, heading = 0 })
    T.equal(Methods.of_definition(Remote.definition(h)), "remote")
    T.equal(Methods.of_definition(nil), "unsupported")
end)

T.test("a building: measured is physical, a visited home makes it remote, a mark makes it unsupported", function()
    local borough, site
    for _, b in ipairs(Buildings.LIST) do
        if b.verified ~= false then borough = borough or b else site = site or b end
    end
    T.equal(Methods.of_building(borough), "physical")
    T.equal(Methods.of_building(site), "unverified")
    T.equal(Methods.of_building(site, { units = 2 }), "unverified")        -- a Studio layout nobody has seen built
    T.equal(Methods.of_building(site, { remote = 1 }), "unverified")       -- created from the list, never opened
    T.equal(Methods.of_building(site, { remote = 1, visited = true }), "remote")
    T.equal(Methods.of_building(site, { remote = 1, visited = true, mark = "bad" }), "unsupported")
    T.equal(Methods.of_building(nil), "unsupported")
end)

T.test("the 168 buildings are counted by method, and every one is counted once", function()
    local c = Methods.count(Buildings.LIST)
    local total = 0
    for _, k in ipairs(Methods.ORDER) do total = total + c[k] end
    T.equal(total, #Buildings.LIST)
    T.truthy(c.physical >= 1 and c.unverified >= 160, "one measured, the rest to visit")
end)

T.test("the place in front of a surveyed door is the survey's own corridor point, facing the door", function()
    local n = 0
    for _, b in ipairs(Buildings.LIST) do
        if b.verified == false and type(b.gps) == "table" then
            local s = Methods.spot(b, 1)
            T.truthy(s ~= nil, "a spot for " .. b.id)
            -- The survey wrote its GPS point in front of one of the doors, along that door's own direction, which is
            -- not always the building's: the two differ by up to 2.9 m (measured on the 167 sites, 26 Dec 2026). A home
            -- nobody has opened yet can be opened from anywhere within Remote.ADOPT, so either point will do. One site
            -- is known to be out by 10 m.
            local off = math.huge
            for k = 1, #b.doors do
                local q = Methods.spot(b, k)
                off = math.min(off, math.sqrt((q.x - b.gps.x) ^ 2 + (q.y - b.gps.y) ^ 2))
            end
            T.truthy(off <= Remote.ADOPT or b.id == "bldg_1208_2175_z2", "within reach of the GPS point of " .. b.id .. ": " .. off)
            T.truthy(near(s.z, b.floor + 1), "standing height")
            -- Looking into the empty volume: forward = (-sin h, cos h) is the building's axis.
            local len = math.sqrt(b.axis.ux ^ 2 + b.axis.uy ^ 2)
            T.truthy(near(-math.sin(s.heading), b.axis.ux / len, 1e-3) and near(math.cos(s.heading), b.axis.uy / len, 1e-3), "facing the door")
            n = n + 1
        end
    end
    T.truthy(n >= 160, "checked on " .. n .. " buildings")
    T.equal(Methods.spot({}, 1), nil)
    T.equal(Methods.spot(Buildings.LIST[2], 99), nil)
end)

T.test("the door seen in game on 24 Dec 2026 (30th floor) is found from where the player stood", function()
    local id, n, d = Methods.nearest(Buildings.LIST, -763.58, -1254.02, 93.65)
    T.equal(id, "tower_m765_m1254_z93")
    T.equal(n, 1)
    T.truthy(d < 0.3, "at " .. tostring(d) .. " m")
    T.equal(Methods.nearest(Buildings.LIST, -763.58, -1254.02, 60), nil)     -- another floor
    T.equal(Methods.nearest(Buildings.LIST, 5000, 5000, 10), nil)
end)

T.test("a home created from the list takes the place the player first stands at as its door", function()
    local b = Buildings.get("tower_m765_m1254_z93")
    local spot = Methods.spot(b, 1)
    local list = {}
    local h = Remote.create(list, spot, { w = 8, d = 7, site = b.id, unseen = true })
    T.truthy(h ~= nil and h.unseen == true and h.site == b.id, "created, not seen yet")
    local floor = Remote.floor(h)
    -- Saved and read again: still not seen.
    local again = Remote.read(Remote.write(list))
    T.truthy(again[1].unseen == true and again[1].site == b.id, "kept through a save")
    -- He stands 1.2 m to the side of the files' point: that becomes the door; the room stays at its height.
    local _, how = Remote.adopt(list, h.n, { x = spot.x + 1.2, y = spot.y, z = spot.z, heading = 2.0 })
    T.equal(how, "moved")
    T.truthy(near(h.x, spot.x + 1.2, 0.011) and near(h.heading, spot.heading) and h.unseen == nil, "the new door, facing as the files say, not as he looks")
    T.truthy(near(Remote.floor(h), floor), "the same floor")
    T.equal(select(2, Remote.adopt(list, h.n, { x = 0, y = 0, z = 0, heading = 0 })), "seen")
    T.truthy(Remote.write(list).homes[1].unseen == nil, "seen from now on")
    -- Too far from the files' point: the point stays, the home counts as seen.
    local far = Remote.create(list, { x = 100, y = 100, z = 5, heading = 0 }, { unseen = true })
    T.equal(select(2, Remote.adopt(list, far.n, { x = 110, y = 100, z = 5, heading = 0 })), "kept")
    T.truthy(far.x == 100 and far.unseen == nil, "kept where the files put it")
end)

T.test("what the game tells VCL Studio: only the buildings with a home at a door or a mark", function()
    local sites = {}
    for _, b in ipairs(Buildings.LIST) do
        if b.verified == false and #sites < 4 then sites[#sites + 1] = b end
    end
    local facts = {
        [sites[1].id] = { remote = 2, visited = true },
        [sites[2].id] = { remote = 1, visited = false },
        [sites[3].id] = { mark = "bad" },
    }
    local out = Methods.report(Buildings.LIST, function(b) return facts[b.id] end)
    T.equal(out[sites[1].id], "remote|2")
    T.equal(out[sites[2].id], "unverified|1")
    T.equal(out[sites[3].id], "unsupported|0")
    T.truthy(out[sites[4].id] == nil, "nothing for a building the files already describe")
    local n = 0
    for _ in pairs(out) do n = n + 1 end
    T.equal(n, 3)
    n = 0
    for _ in pairs(Methods.report(Buildings.LIST, nil)) do n = n + 1 end
    T.equal(n, 0)
end)

-- TRUE DOORS ---------------------------------------------------------------------------------------------------
local Entry = require("vcl_entry")
local Leaves = require("vcl_doors_data")
local function leaf(x, y, z) return Entry.nearby(Leaves, x, y, z - 1) end
local function look(x, y, z, heading, found)
    return { x = x, y = y, z = z, heading = heading or 0, found = found, leaf = leaf(x, y, z), buildings = Buildings }
end
-- The owner's homes as his file has them (27 Dec 2026): two in the lobby, one on the roof of the same tower.
local LOBBY = { n = 2, x = -1110.94, y = -1477.49, z = 3.03, heading = 2.7009, w = 8, d = 7, site = "bldg_m1112_m1478_z2" }
local ROOF = { n = 3, x = -1114.94, y = -1482.10, z = 89.54, heading = 2.7388, w = 6, d = 5 }

T.test("a home needs a true door: a lobby door will do, a roof, a bare wall and a door of the roof will not", function()
    local at = Methods.true_door(look(LOBBY.x, LOBBY.y, LOBBY.z))
    T.equal(at.how, "address")
    T.equal(at.site, "at_m1105_m1450")
    T.truthy(near(math.sin(at.heading), 0.3297, 0.01), "facing the door")
    -- where Studio 3 was made: nothing around
    local ok, why = Methods.true_door(look(ROOF.x, ROOF.y, ROOF.z, ROOF.heading))
    T.equal(ok, nil)
    T.equal(why, "roof")
    -- the two ways out of the lift onto that roof, a door the game itself lists there
    ok, why = Methods.true_door(look(-1112.0, -1466.3, 89.5, 0, { { id = "ab", x = -1112.0, y = -1465.3, z = 88.5 } }))
    T.equal(why, "roof")
    -- any other door the game lists in the open air up there
    ok, why = Methods.true_door(look(-1120, -1480, 89.5, 0, { { id = "ab", x = -1120, y = -1479, z = 88.5 } }))
    T.equal(why, "roof")
    -- a wall on the street
    ok, why = Methods.true_door(look(-1130, -1500, 3, 0))
    T.equal(why, "wall")
    -- a front door the game lists, on the street, that the map files said nothing of
    ok = Methods.true_door(look(-1130, -1500, 3, 0, { { id = "ab", x = -1130, y = -1501, z = 3 } }))
    T.equal(ok.how, "door")
    T.equal(ok.id, "ab")
    T.truthy(near(math.abs(ok.heading), math.pi, 0.01), "facing it")
    T.truthy(Methods.NO_DOOR.roof and Methods.NO_DOOR.wall)
end)

T.test("the corridor of The Borough, 116 m up, is not a roof: its doors are doors", function()
    -- where the owner's Studio 1 stands
    local at = Methods.true_door(look(-864.96, -1564.34, 117.5))
    T.truthy(at ~= nil and at.how == "leaf", at and at.how)
    T.equal(at.site, "borough")
end)

T.test("homes made before the rule: only the one on the roof is misplaced, and it is offered the nearest free lobby door", function()
    T.equal(Methods.misplaced(LOBBY, leaf(LOBBY.x, LOBBY.y, LOBBY.z), Buildings), nil)
    T.equal(Methods.misplaced({ n = 1, x = -864.96, y = -1564.34, z = 117.5, heading = 2.4, site = "borough" }, leaf(-864.96, -1564.34, 117.5), Buildings), nil)
    T.equal(Methods.misplaced({ n = 4, x = ROOF.x, y = ROOF.y, z = ROOF.z, heading = 0, place = "site" }, nil, Buildings), nil)
    T.equal(Methods.misplaced(ROOF, leaf(ROOF.x, ROOF.y, ROOF.z), Buildings), "roof")
    vise.wait(0)
    local to = Methods.way_out(ROOF, Buildings, { LOBBY })
    T.equal(to.site, "at_m1105_m1450")
    T.equal(to.kind, "lobby")
    T.equal(to.model, "mint_door_41x_1m_xx_b")
    T.truthy(near(to.spot.x, -1111.52, 0.05) and near(to.spot.y, -1473.08, 0.05) and near(to.spot.z, 3.0, 0.05), to.spot.x .. " " .. to.spot.y)
    T.truthy(to.metres < 10)
    T.truthy(leaf(to.spot.x, to.spot.y, to.spot.z) ~= nil, "a leaf of the map files is there")
    -- a home with no neighbour takes the door closest to it
    vise.wait(0)
    T.truthy(Methods.way_out(ROOF, Buildings, {}).metres < to.metres)
end)

T.test("an address beside shops is told, and no home is ever moved there", function()
    local n = 0
    for id in Methods.SHOPS:gmatch("%S+") do
        n = n + 1
        local b = Buildings.get(id)
        T.truthy(b, id .. " is an address of the survey")
        T.equal(Methods.warning(id), Methods.CAREFUL)
        local s = Methods.spot(b, 1)
        T.truthy(Methods.way_out({ n = 1, x = s.x, y = s.y, z = s.z }, Buildings, {}).site ~= id, id)
        vise.wait(0)
    end
    T.equal(n, 27)
    T.equal(Methods.warning("at_m1105_m1450"), nil)
    T.equal(Methods.warning("at_m792"), nil)
    T.equal(Methods.warning(nil), nil)
end)

T.test("moved to a true door: same number, name, room, finish and level; undone when the catalog refuses", function()
    local list = { }
    for _, h in ipairs({ LOBBY, ROOF }) do
        local c = Remote.clean({ n = h.n, x = h.x, y = h.y, z = h.z, heading = h.heading, w = h.w, d = h.d, site = h.site, slot = h.n - 2,
            floor = -60 - 8 * (h.n - 2), name = "Studio " .. h.n, finish = Remote.NEW })
        list[#list + 1] = c
    end
    list.next = 9
    local home = Remote.find(list, 3)
    local before = Remote.pack(home)
    vise.wait(0)
    local to = Methods.way_out(home, Buildings, list)           -- (its own old door is far from any true one)
    local h, undo = Remote.move(list, 3, to.spot, to.site)
    T.equal(h, home)
    T.equal(#list, 2)
    T.equal(list.next, 9)
    T.truthy(h.n == 3 and h.name == "Studio 3" and h.w == 6 and h.d == 5 and h.floor == -68 and h.slot == 1)
    T.truthy(h.unseen == true and h.site == to.site and h.door == nil and near(h.z, 3, 0.05))
    T.truthy(h.finish ~= nil)
    T.equal(Methods.misplaced(h, leaf(h.x, h.y, h.z), Buildings), nil)
    local back = Remote.read(Remote.write(list))
    T.equal(Remote.pack(Remote.find(back, 3)), Remote.pack(h))
    undo()
    T.equal(Remote.pack(home), before)
    T.equal(home.unseen, nil)
    -- not on top of another home, and never a home on its own ground
    local no, why = Remote.move(list, 3, { x = LOBBY.x, y = LOBBY.y, z = LOBBY.z, heading = 0 }, "x")
    T.truthy(no == nil and why == "too_close")
    T.equal(Remote.pack(home), before)
end)

T.test("no building is wider than what the search for the nearest door counts on", function()
    for k, b in ipairs(Buildings.all()) do
        if k % 100 == 0 then T.wait(0.1) end
        for _, d in ipairs(b.doors) do
            T.truthy((d.x - b.doors[1].x) ^ 2 + (d.y - b.doors[1].y) ^ 2 < Methods.SPREAD ^ 2, b.id)
        end
    end
end)

T.test("the facts of all buildings in one go: a home counts for its address too", function()
    local facts = Methods.facts({ { n = 1, site = "bldg_m1112_m1478_z2" }, { n = 2, site = "at_m1105_m1450", unseen = true }, { n = 3 } },
        { at_1956_1590 = "bad" }, Buildings.main)
    local f = facts({ id = "at_m1105_m1450" })
    T.truthy(f.remote == 2 and f.visited == true and f.mark == nil)
    T.equal(facts({ id = "bldg_m1112_m1478_z2" }).remote, 1)
    T.equal(facts({ id = "at_1956_1590" }).mark, "bad")
    T.equal(facts({ id = "borough" }).remote, 0)
    vise.wait(0)
    local c = Methods.count(Buildings.all(), facts)
    T.equal(c.unsupported, 1)
    T.equal(c.remote, 2)
end)
