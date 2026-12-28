-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Furnished homes for sale at doors of the map: the list, the plans, and the whole way from the purchase to a furnished
-- home, with the real Core, the real furniture and partitions, and a disk that outlives the game.
local T = require("vise_test")
local Core = require("vcl_core")
local G = require("vcl_geometry")
local S = require("vcl_furniture_storage")
local Interiors = require("vcl_interiors")
local Architect = require("vcl_architect")
local Project = require("vcl_project")
local Shell = require("vcl_shell")
local Finish = require("vcl_finishes")
local Methods = require("vcl_methods")
local Remote = require("vcl_remote")
local Buildings = require("vcl_buildings")
local L = require("vcl_listings")

T.test("eight to twelve homes and more, each with all that the page shows", function()
    local all = L.list()
    T.truthy(#all >= 8, "eight at least")
    local ids, names, places, last = {}, {}, {}, 0
    for _, h in ipairs(all) do
        T.truthy(not (ids[h.id]), h.id .. " twice")
        T.truthy(not (names[h.name]), h.name .. " twice")
        T.truthy(not places[h.site], "two homes at " .. h.site)
        T.truthy((places[h.place] or 0) < 2, "three homes in " .. h.place)
        ids[h.id], names[h.name], places[h.site], places[h.place] = true, true, true, (places[h.place] or 0) + 1
        T.truthy(#h.name <= Remote.NAME_MAX and not h.name:find("[^%w %-%.']"), h.name .. ": a home keeps this name")
        T.truthy(#h.about > 20 and #h.about <= 80, h.id .. ": one short sentence or two (" .. #h.about .. ")")
        T.truthy(not ((h.name .. h.type .. h.place .. h.about):find("[^\32-\126]")), h.id .. ": plain ASCII")
        T.truthy(#h.includes >= 2, h.id .. ": what is included")
        T.truthy(h.price >= last, "the cheapest first")
        last = h.price
        local w, d = Shell.size(h.w, h.d)
        T.equal(w, h.w)
        T.equal(d, h.d)
        T.equal(h.method, Methods.LABEL.remote)
    end
    T.equal(#L.list("verified") + #L.list("discover"), #all)
    T.truthy(#L.TEXT <= #all * 260, "a small text: " .. #L.TEXT)
end)

T.test("prices follow the size, the place and the empty rooms", function()
    for _, h in ipairs(L.list()) do
        local rate = h.price / (h.w * h.d) / Remote.RATE
        T.truthy(rate >= 0.3 and rate <= 2.1, h.id .. ": " .. string.format("%.2f", rate) .. " times the usual rate")
        T.equal(h.price % 5000, 0)
    end
end)

T.test("a shop, a service or the scene of a story is never sold as a home", function()
    -- Seen in game on 27 Dec 2026 (a jeweller's back room, a vet's store room, the store of a motel), or full of tills,
    -- weapons or police tape in the map files ; the house of a main character ; the prison of Hamlet (seen in game:
    -- a blue metal door in a corridor of bare blocks, zone "Dept. Of Corrections").
    local never = "at_m3171_m6669 at_m6836_m8 at_m5351_3511 at_m1303_m404 at_m4048_m3136 at_m1324_630 at_m1301_646 at_m2294_m5518 at_m2771_m2904 "
    for _, h in ipairs(L.list()) do
        T.equal(string.find(never, h.site .. " ", 1, true), nil)
        T.equal(Methods.warning(h.site), nil, h.id .. ": beside a shop")
    end
end)

T.test("ten to twelve homes in the main list, all of them behind a door seen in the game", function()
    local main = L.list("verified")
    T.truthy(#main >= 10 and #main <= 12, tostring(#main))
    for _, h in ipairs(main) do T.equal(h.verified, true, h.id) end
end)

T.test("every door is a known way in at the level of the street, never a roof", function()
    local spots = {}
    for _, h in ipairs(L.list()) do
        local b = Buildings.get(h.site)
        T.truthy(b, h.id .. ": the address")
        T.truthy(Buildings.reachable(h.site), h.id .. ": a way in from the street")
        T.truthy(b.kind == "street" or b.kind == "lobby", h.id .. ": " .. tostring(b.kind))
        local door, at = b.doors[h.door], Methods.spot(b, h.door)
        T.truthy(door and at, h.id .. ": the door")
        T.truthy(not (Buildings.roof(door.x, door.y, door.z)), h.id .. ": a roof")
        T.truthy(math.abs(Buildings.above_street(door.x, door.y, door.z) or 0) < 1.5, h.id .. ": the level of the street")
        T.truthy(string.find(b.area, h.place, 1, true), h.id .. ": " .. h.place .. " is not " .. b.area)
        spots[#spots + 1] = at
    end
    local list = {}
    for _, h in ipairs(L.list()) do
        local b = Buildings.get(h.site)
        local made, why = Remote.create(list, Methods.spot(b, h.door), { w = h.w, d = h.d, site = h.site, unseen = true, sale = L.sale(h) })
        T.truthy(made, h.id .. ": " .. tostring(why))
    end
    local _, refused = Remote.merge(require("vcl_catalog"), list, Core.check_catalog)
    T.equal(#refused, 0)
end)

T.test("each plan is whole: its size, its pieces, its finish, all inside its room, and light in the save", function()
    for _, h in ipairs(L.list()) do
        vise.wait(0)
        local p, why = L.plan(h.id, "remote.7")
        T.truthy(p, h.id .. ": " .. tostring(why))
        T.equal(p.property.id, "remote.7")
        T.equal(#p.items, h.pieces)
        T.truthy(#require("vcl_listing_" .. h.id) < 5000, h.id .. ": the text kept by the game")
        T.truthy(Finish.clean(p.finish) and Finish.clean(p.finish).floor, h.id .. ": the finish")
        local windows = require("vcl_windows")
        if p.finish.windows then
            local n = select(2, p.finish.windows:gsub("[^;]+", ""))
            T.equal(#windows.fit(p.finish.windows, h.w, h.d), n)
        end
        for _, it in ipairs(p.items) do
            T.truthy(math.abs(it[2]) <= h.w / 2 + 0.05 and it[3] >= -0.05 and it[3] <= h.d + 0.05, h.id .. ": a piece outside the room")
        end
        T.truthy(L.bytes(L.packed(h.id), "remote.7") < 3600, h.id .. ": the furniture in the save")
    end
    T.equal(select(2, L.plan("nothing")), "unknown")
    T.equal(L.price("starter"), L.get("starter").price)
    T.equal(L.get("start"), nil)
end)

T.test("the record of a home keeps where it was bought, as long as the room has that size", function()
    local h = L.get("starter")
    local list = {}
    local r = Remote.create(list, { x = 10, y = 10, z = 5, heading = 0 }, { w = h.w, d = h.d, sale = L.sale(h) })
    T.equal(Remote.sale(r), "starter")
    T.equal(Remote.definition(r).price, h.price)
    local back = Remote.read(Remote.write(list))
    T.equal(Remote.sale(back[1]), "starter")
    -- the record of the save says nothing of it: the list's own word is kept
    r.name = "Other name"
    Remote.reconcile(back, { [r.n] = Remote.pack(r) })
    T.equal(back[1].name, "Other name")
    T.equal(Remote.sale(back[1]), "starter")
    Remote.resize(list, r.n, 8, 6)
    T.equal(Remote.sale(r), nil)
    T.equal(Remote.definition(r).price, Remote.price({ w = 8, d = 6 }))
    for _, bad in ipairs({ "starter", "starter;-5;8;6", "starter;5;9;6", "st arter;5;8;6", 12 }) do
        T.equal(Remote.sale({ w = 8, d = 6, sale = bad }), nil)
        T.truthy(Remote.clean({ n = 1, x = 1, y = 1, z = 1, heading = 0, w = 8, d = 6, sale = bad }), "a bad word never costs the home")
    end
end)

-- THE WHOLE WAY --------------------------------------------------------------------------------------------
local function disk(money) return { money = money, data = {}, homes = nil, gen = 1 } end
local function game(d, opt)
    opt = opt or {}
    local w = { told = {}, log = {}, results = {}, refinished = {} }
    w.homes = Remote.read(d.homes)
    local catalog = {}
    for _, h in ipairs(w.homes) do catalog[#catalog + 1] = Remote.definition(h) end
    w.core = Core.new({ catalog = catalog,
        store = { load = function() return d.gen, d.core, nil end, save = function(_, text) if d.lock then return false end d.core = text return true end },
        bank = { balance = function() return d.money end, room = function() return 1e9 end,
            debit = function(n) if d.refuse or d.money < n then return 0 end d.money -= n return n end, credit = function(n) d.money += n return n end },
        on_result = function(r) w.results[#w.results + 1] = r w.desk:on_result(r) end })
    local slots = { {}, {} }
    for a = 1, 2 do
        for i = 1, 4 do
            local key = "f" .. a .. ":" .. i
            slots[a][i] = { load = function() return 0, d.data[key] end, save = function(_, text) d.data[key] = text return true end }
        end
    end
    local walls = {}
    for a = 1, 2 do
        local key, gen = "w" .. a, "g" .. a
        walls[a] = { load = function() return d.data[gen] or 0, d.data[key] end, save = function(g, text) d.data[gen], d.data[key] = g, text return true end }
    end
    local frames = function(id) local e = w.core.index[id] return e and e.frame or nil end
    local owned = function(id) return w.core.ready == true and w.core:can_change(id) end
    w.int = Interiors.new({ store = S.open({ slots = slots }), frames = frames, owned = owned, log = function() end })
    w.arch = Architect.new({ slots = walls, frames = frames, owned = owned, log = function() end })
    local function keep() d.homes = Remote.write(w.homes) end
    w.keep = keep
    w.desk = L.desk({ core = w.core, homes = function() return w.homes end, building = Buildings.get,
        usable = function(site) return site ~= opt.bad end, interiors = w.int, architect = w.arch, saved = keep,
        make = function(site, n, room)
            local h, why = Remote.create(w.homes, Methods.spot(Buildings.get(site), n), { w = room.w, d = room.d, site = site, unseen = true, finish = room.finish, sale = room.sale })
            if not h then return nil, why end
            Remote.rename(w.homes, h.n, room.name)
            T.truthy(w.core:add(Remote.definition(h)))
            keep()
            return h
        end,
        remove = function(id) T.truthy(w.core:drop(id)) Remote.remove(w.homes, Remote.number(id)) keep() end,
        refinish = function(id, finish) w.refinished[#w.refinished + 1] = id Remote.refinish(w.homes, Remote.number(id), finish) return true end,
        busy = function() return w.placing == true end,
        later = opt.later and function(fn) w.waiting = fn end or nil,
        notify = function(t) w.told[#w.told + 1] = t end, log = function(t) w.log[#w.log + 1] = t end })
    function w.run(seconds)
        for _ = 1, (seconds or 6) * 2 do
            w.core:sync() w.int:tick(0.5) w.arch:tick(0.5)
            vise.wait(0)                        -- as in the game: a turn of the desk has a budget of its own
            w.desk:tick(0.5)
            vise.wait(0)
        end
        return w
    end
    return w.run(2)
end

T.test("bought: one payment, the home at its door, its walls and all its furniture, still there after a restart", function()
    for _, l in ipairs(L.list()) do
        local d = disk(3000000)
        local g = game(d)
        T.equal(g.desk:state(l.id), "for_sale")
        local ok, at = g.desk:buy(l.id)
        T.truthy(ok, l.id .. ": " .. tostring(at))
        T.equal(at.name, l.name)
        T.truthy(G.distance(at.x, at.y, at.z, g.desk:door(l.id).x, g.desk:door(l.id).y, g.desk:door(l.id).z) < 0.01)
        g.run()
        T.equal(d.money, 3000000 - l.price)
        T.equal(g.desk:state(l.id), "mine")
        local id = Remote.id(g.homes[1])
        T.equal(g.int:count(id), l.pieces)
        T.equal(#g.arch:walls(id), #(Project.walls(L.plan(l.id)) or {}))
        T.equal(g.core:get_data(id, "listing"), l.id)
        T.equal(#g.told, 0)
        local again = game(d)
        T.equal(again.int:count(id), l.pieces)
        T.equal(again.desk:state(l.id), "mine")
        T.equal(d.money, 3000000 - l.price)
        -- he empties it: it stays empty
        T.truthy(again.int:set_items(id, {}, "empty"))
        again.run()
        T.equal(again.int:count(id), 0)
    end
end)

T.test("refused by the bank: no home is left behind, no money is gone, and it can be bought later", function()
    local d = disk(100)
    local g = game(d)
    T.truthy(g.desk:buy("starter"))
    g.run()
    T.equal(g.results[1].code, "insufficient")
    T.equal(#g.homes, 0)
    T.equal(#g.core.catalog, 0)
    T.equal(d.money, 100)
    T.equal(g.desk:state("starter"), "for_sale")
    d.money = 500000
    T.truthy(g.desk:buy("starter"))
    g.run()
    T.equal(g.desk:state("starter"), "mine")
end)

T.test("stopped between the purchase and the furniture: it is brought the next time, once", function()
    local d = disk(500000)
    local g = game(d)
    T.truthy(g.desk:buy("starter"))
    for _ = 1, 6 do g.core:sync() end                    -- paid ; the desk never had its turn
    T.equal(g.int:count("remote.1"), 0)
    local again = game(d).run()
    T.equal(again.int:count("remote.1"), L.get("starter").pieces)
    T.equal(d.money, 500000 - L.price("starter"))
end)

T.test("a home made and not paid for yet is sold as it stands ; sold and bought again it is furnished again", function()
    local d = disk(500000)
    local g = game(d)
    T.truthy(g.desk:buy("starter"))
    local before = game(d)                               -- the game stopped before Core did anything
    T.equal(before.desk:state("starter"), "at_door")
    T.truthy(before.desk:buy("starter"))
    before.run()
    T.equal(#before.homes, 1)
    T.equal(before.int:count("remote.1"), 27)
    T.truthy(before.core:sell("remote.1"))
    before.run(2)
    before.int:on_sold("remote.1") before.arch:on_sold("remote.1")
    T.equal(before.int:count("remote.1"), 0)
    before.run(2)
    T.equal(before.desk:state("starter"), "at_door")
    T.truthy(before.core:buy("remote.1"))                -- by the usual page of the homes for sale
    before.run()
    T.equal(before.int:count("remote.1"), 27)
end)

T.test("sold, then bought again after the listing was given a better door: at the new one, not at the old one", function()
    local d = disk(500000)
    local g = game(d)
    T.truthy(g.desk:buy("starter")) g.run()
    T.truthy(g.core:sell("remote.1")) g.run(2)
    g.int:on_sold("remote.1") g.arch:on_sold("remote.1") g.run(2)
    local at = g.desk:door("starter")
    g.homes[1].x, g.homes[1].y = at.x + 400, at.y - 90          -- the door of an earlier version of the listing
    T.near(g.desk:door("starter").x, at.x, 0.01)
    T.truthy(g.desk:buy("starter")) g.run()
    T.equal(#g.homes, 1)
    T.near(g.homes[1].x, at.x, 0.01)
    local id = Remote.id(g.homes[1])
    T.truthy(g.core:owns(id))
    T.equal(g.int:count(id), 27)
    -- a home that is his stays where he bought it
    g.homes[1].x = at.x + 400
    T.near(g.desk:door("starter").x, at.x + 400, 0.01)
    T.equal(select(2, g.desk:buy("starter")), "taken")
end)

T.test("the twelve homes in one save, each with all its furniture, and there after a restart", function()
    local d, spent = disk(20000000), 0
    local g = game(d)
    local ids = {}
    for _, l in ipairs(L.list()) do
        local ok, code = g.desk:buy(l.id)
        T.truthy(ok, l.id .. ": " .. tostring(code))
        g.run(4)
        ids[l.id] = Remote.id(g.homes[#g.homes])
        T.equal(g.int:count(ids[l.id]), l.pieces, l.id)
        spent += l.price
    end
    T.equal(#g.homes, 12)
    T.equal(d.money, 20000000 - spent)
    local used, most = g.int:usage()
    T.truthy(used < most * 2 / 3, used .. " of " .. most)
    vise.wait(0)
    T.truthy(g.int:flush() and g.arch:flush())
    local again = game(d)
    for _, l in ipairs(L.list()) do
        T.equal(again.int:count(ids[l.id]), l.pieces, l.id)
        T.equal(#again.arch:walls(ids[l.id]), #(L.packed(l.id).walls and Project.walls(L.plan(l.id)) or {}), l.id)
        T.equal(again.desk:state(l.id), "mine", l.id)
        vise.wait(0)
    end
end)

-- Every name different and long: the room is gone with few pieces.
local function fill(g, id)
    local list, f = {}, g.core.index[id].frame
    for i = 1, 400 do
        local x, y, z = G.to_world(f, i % 20 / 4, math.floor(i / 20) / 4, 0, 0)
        list[i] = { model = string.char(97 + i % 26, 97 + math.floor(i / 26)) .. "_" .. string.rep("long", 6) .. "er", x = x, y = y, z = z, h = f.heading, flags = 0 }
    end
    return g.int:set_items(id, list)
end

T.test("no room left in the save: said before the purchase, nothing is made and nothing is paid", function()
    local d = disk(9000000)
    local g = game(d)
    T.truthy(g.desk:buy("starter")) g.run()
    vise.wait(0)
    T.truthy(fill(g, "remote.1")) g.run(2)
    local money, homes, bytes = d.money, #g.homes, g.int:usage()
    local ok, why = g.desk:buy("tower")
    T.equal(ok, false) T.equal(why, "furniture")
    T.equal(d.money, money) T.equal(#g.homes, homes) T.equal((g.int:usage()), bytes)
    -- the same home on open ground, bought by the usual page: the menu asks the desk first
    local kits = L.kits()
    local kit
    for _, k in ipairs(kits) do if k.key == "kit_villa" then kit = k end end
    local h = Remote.create(g.homes, { x = 100, y = 0, z = 5, heading = 1 }, { w = kit.w, d = kit.d, place = "site", finish = kit.finish, sale = kit.sale })
    T.truthy(g.core:add(Remote.definition(h)))
    T.equal(g.desk:room(Remote.id(h)), false)
    T.equal(g.desk:room("remote.1"), true, "a home that is furnished already asks for nothing")
    T.equal(g.desk:room("borough.apt1"), true)
    vise.wait(0)
    g.int:set_items("remote.1", {})
    T.equal(g.desk:room(Remote.id(h)), true)
    T.truthy(g.desk:buy("tower"))
end)

T.test("a door that is taken, a place he marked, a room he resized", function()
    local d = disk(5000000)
    local g = game(d, { bad = L.get("motel").site })
    T.equal(g.desk:state("motel"), "closed")
    T.equal(select(2, g.desk:buy("motel")), "taken")
    local l = L.get("havana")
    Remote.create(g.homes, Methods.spot(Buildings.get(l.site), l.door), { w = 6, d = 5 })
    T.equal(g.desk:state("havana"), "door_taken")
    T.equal(select(2, g.desk:buy("havana")), "door_taken")
    for _, rows in ipairs({ g.desk:list(), g.desk:discover() }) do
        for _, r in ipairs(rows) do T.equal(r.taken, (r.id == "havana" or r.id == "motel") and true or nil, r.id) end
    end
    T.equal(select(2, g.desk:buy("nothing")), "taken")
    T.truthy(g.desk:buy("starter"))
    T.equal(select(2, g.desk:buy("family")), "busy")
end)

T.test("it waits while he places furniture, and a home that came back from the save alone is known again", function()
    local d = disk(500000)
    local g = game(d)
    g.placing = true
    T.truthy(g.desk:buy("starter"))
    g.run()
    T.equal(g.int:count("remote.1"), 0)
    g.placing = false
    g.run()
    T.equal(g.int:count("remote.1"), 27)
    d.homes.homes[1].sale = nil                          -- the shared list lost it, the save did not
    local again = game(d)
    T.equal(again.desk:state("starter"), "mine")
    T.equal(again.core.index["remote.1"].price, L.price("starter"))
end)

T.test("the furniture comes in a callback of its own, once, and never in a home that is no longer his", function()
    local d = disk(500000)
    local g = game(d, { later = true })
    T.truthy(g.desk:buy("starter"))
    g.run()
    T.equal(g.int:count("remote.1"), 0)
    local bring = g.waiting
    g.waiting = nil
    g.run()
    T.equal(g.waiting, nil)                              -- asked once
    T.truthy(g.core:sell("remote.1"))
    g.run(2)
    bring()
    T.equal(g.int:count("remote.1"), 0)
    T.truthy(g.desk:buy("starter"))
    g.run()
    g.waiting()
    T.equal(g.int:count("remote.1"), 27)
end)

T.test("what is said to be needed in the save is what is really written", function()
    for _, id in ipairs({ "starter", "tower" }) do
        local d = disk(5000000)
        local g = game(d)
        local empty, wempty = g.int:usage(), g.arch:usage()
        T.truthy(g.desk:buy(id))
        g.run()
        local items, walls = L.bytes(L.packed(id), Remote.id(g.homes[1]))
        T.equal(g.int:usage() - empty, items)
        T.near(g.arch:usage() - wempty, walls, 3)
    end
end)

T.test("the same homes on open ground: their own price, bought by the usual page, furnished the same, as often as he likes", function()
    local d = disk(9000000)
    local g = game(d)
    local kits = L.kits()
    T.truthy(#kits >= 3)
    for _, k in ipairs(kits) do
        T.equal(L.get(k.key).method, Methods.LABEL.standalone)
        T.truthy(k.price >= Remote.price({ w = k.w, d = k.d }) and k.finish and k.finish.windows, k.key)
    end
    for i = 1, 2 do
        local h = Remote.create(g.homes, { x = 100 * i, y = 0, z = 5, heading = 1 }, { w = kits[1].w, d = kits[1].d, place = "site", finish = kits[1].finish, sale = kits[1].sale })
        Remote.rename(g.homes, h.n, kits[1].name)
        T.equal(Methods.of_definition(Remote.definition(h)), "standalone")
        T.equal(Remote.definition(h).price, kits[1].price)
        T.truthy(g.core:add(Remote.definition(h)))
        g.keep()
        local function page() for _, l in ipairs(g.core:listings()) do if l.id == Remote.id(h) then return l.description end end end
        T.truthy(page():find("comes with the purchase", 1, true), "it is empty while it is for sale: said")
        T.truthy(g.core:buy(Remote.id(h)))
        g.run()
        T.equal(g.int:count(Remote.id(h)), 27)
        T.truthy(not page():find("comes with the purchase", 1, true), "and no more once it is his")
    end
    T.equal(g.desk:state("starter"), "for_sale")          -- the one at its door is another home
    local again = game(d)
    T.equal(again.int:count("remote.2"), 27)
    T.equal(again.core:get_data("remote.2", "listing"), "kit_starter")
end)

T.test("every home sold with its furniture can be let: it holds a bed that the rule of the tenants counts", function()
    for _, h in ipairs(L.list()) do
        local beds = 0
        for _, it in ipairs(L.pieces(L.packed(h.id))) do if require("vcl_fixtures").kind(it.model) == "bed" then beds = beds + 1 end end
        T.truthy(beds > 0, h.id .. ": no bed")
    end
end)
