-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Buildings and their layouts: the default layout gives back the apartment measured in game, a two-apartment
-- layout gives two rooms that never overlap, and the catalog follows the layout the player chose.
local T = require("vise_test")
local B = require("vcl_buildings")
B.BUILDER = true          -- the rules of layouts; the edition without a room builder: vcl_no_builder.test.luau
local D = require("vcl_definition")
local Core = require("vcl_core")

local function near(a, b, tol) return math.abs(a - b) <= (tol or 0.02) end

T.test("the default layout computes the very apartment that was measured in game", function()
    local b = B.get("borough")
    T.equal(B.at(b, 1), 0)
    T.truthy(near(B.at(b, 2), -6.0, 0.005))                  -- the builder's own table: -8.35 against -14.35
    local list = B.solve(b, B.decode(b.default))
    T.equal(#list, 1)
    T.equal(list[1].unit, "borough.apt1")
    T.truthy(near(list[1].shift, -3.70, 0.006))             -- the room's place seen in game on 23 Dec 2026
    local def = B.definition(b, list[1])
    T.equal(def.shell.measured, true)
    local real
    for _, e in ipairs(require("vcl_catalog")) do
        if e.id == "borough.apt1" then real = e end
    end
    for _, k in ipairs({ "x", "y", "z" }) do
        T.truthy(near(def.entry[k], real.entry[k]))
        T.truthy(near(def.frame[k], real.frame[k]))
    end
    T.truthy(near(def.frame.heading, real.frame.heading, 0.001))
    for i = 1, 2 do
        for _, k in ipairs({ "x", "y", "hx", "hy", "zmin", "zmax" }) do
            T.truthy(near(def.interior[i][k], real.interior[i][k], 0.03))
        end
    end
    T.equal(def.price, real.price)
    T.truthy(D.check(def))
end)

T.test("a layout text is read and written back, and a damaged one is refused", function()
    local plan = B.decode("1/1:4,2:1/-495")
    T.equal(#plan.units, 2)
    T.equal(plan.units[2].door, 2)
    T.equal(plan.parties[1], -4.95)
    T.equal(B.encode(plan), "1/1:4,2:1/-495")
    T.equal(B.encode(B.decode("1/1:1/")), "1/1:1/")
    for _, bad in ipairs({ "", "1/1:1", "1/a:1/", "1/1:1/x", "1//", 5 }) do
        T.equal(select(2, B.decode(bad)), "damaged")
    end
    T.equal(select(2, B.decode("2/1:1/")), "newer")
end)

T.test("two apartments: each room holds its own door and they never overlap", function()
    local b = B.get("borough")
    local list = B.solve(b, B.decode("1/1:4,2:1/-495"))
    T.equal(#list, 2)
    local spans = {}
    for i, u in ipairs(list) do
        local k = B.KITS[u.kit]
        local left, right = u.at + u.shift - k.w / 2, u.at + u.shift + k.w / 2
        -- (positions are kept to the centimetre: half a centimetre of rounding is allowed)
        T.truthy(left <= u.at - 0.549 + 0.006 and right >= u.at + 0.549 - 0.006)    -- the door is inside the room
        T.truthy(left >= -14.35 + B.SIDE - 0.006 and right <= 0.68 - B.SIDE + 0.006) -- inside the volume
        spans[i] = { left, right }
        local def = B.definition(b, u)
        T.equal(def.planned, true)
        T.equal(def.building, "borough")
        local ok, errors = D.check(def)
        T.equal(table.concat(errors, " / "), "")
        T.truthy(ok)
    end
    T.truthy(spans[2][2] + 2 * B.SIDE <= spans[1][1] + 0.012)                      -- room 2 ends before room 1 starts
    T.equal(list[1].unit, "borough.apt1")
    T.equal(list[2].unit, "borough.apt2")
    T.equal(B.definition(b, list[1]).shell.measured, false)                        -- a 5 m studio: computed
    -- The two frames are 6 m apart and have the same heading.
    local f1, f2 = B.definition(b, list[1]).frame, B.definition(b, list[2]).frame
    T.truthy(near(math.sqrt((f1.x - f2.x) ^ 2 + (f1.y - f2.y) ^ 2), 6.0, 0.02))
    T.equal(f1.heading, f2.heading)
end)

T.test("layouts that cannot be built are refused with a reason", function()
    local b = B.get("borough")
    local function code(text) return select(2, B.solve(b, B.decode(text))) end
    T.equal(code("1/1:1,2:1/-495"), "no_fit")               -- an 8.5 m room behind door 1 covers door 2
    T.equal(code("1/1:4,2:1/"), "parties")
    T.equal(code("1/1:4,2:1/100"), "party_order")           -- the party line must be between the two doors
    T.equal(code("1/3:1/"), "bad_door")
    T.equal(code("1/1:9/"), "bad_kit")
    T.equal(code("1/1:4,1:1/-495"), "twice")
    T.equal(select(2, B.solve(b, { units = {} })), "no_unit")
end)

T.test("every layout offered to the player can be built, and the default one is among them", function()
    local b = B.get("borough")
    local all = B.layouts(b)
    local texts, two = {}, 0
    for _, l in ipairs(all) do
        texts[l.text] = true
        local list = B.solve(b, B.decode(l.text))
        T.truthy(list ~= nil)
        if #list == 2 then two = two + 1 end
        for _, u in ipairs(list) do T.truthy(D.check(B.definition(b, u))) end
    end
    T.truthy(texts[b.default])
    T.truthy(two >= 2)                                      -- a studio behind door 1, several rooms behind door 2
    T.truthy(texts["1/1:1,2:1/-495"] == nil)
end)

T.test("the catalog follows the layout: same first apartment by default, two apartments when chosen", function()
    local static = require("vcl_catalog")
    local same, problems = B.catalog(static, nil)
    T.equal(#problems, 0)
    T.equal(#same, #static)
    for i, e in ipairs(static) do T.truthy(same[i] == e) end -- the very same entries
    local two = B.catalog(static, { borough = "1/1:4,2:1/-495" })
    T.equal(#two, #static + 1)
    T.equal(two[1].id, "borough.apt1")
    T.equal(two[1].name, "The Borough - Apartment 1")
    T.equal(two[1].shell.kit, 4)
    T.equal(two[2].id, "borough.apt2")
    T.equal(two[3].id, "capri.villa")
    T.truthy(select(1, Core.check_catalog(two)))            -- two doors 6 m apart: not confused with each other
    local kept, bad = B.catalog(static, { borough = "1/1:1,2:1/-495" })
    T.equal(#kept, #static)                                 -- cannot be built: the building keeps its default
    T.equal(bad[1].building, "borough")
    T.equal(bad[1].code, "no_fit")
    T.equal(B.catalog(static, { borough = "rubbish" })[1], static[1])
end)

T.test("the room builder is told each apartment's span; a layout also sets its room", function()
    local static = require("vcl_catalog")
    local r = B.room_of(static[1])
    T.equal(r.lo, -14.35)
    T.equal(r.hi, 0.68)
    T.equal(r.kit, nil)                                     -- by default the player still picks his room in game
    local two = B.catalog(static, { borough = "1/1:4,2:1/-495" })
    local a, c = B.room_of(two[1]), B.room_of(two[2])
    T.equal(a.kit, 4)
    T.equal(a.lo, -4.95)
    T.equal(c.kit, 1)
    T.equal(c.hi, 1.05)
    T.equal(c.lo, -8.35)
    T.equal(B.room_of(static[2]), nil)                      -- the villa is a real house of the game
end)

T.test("two apartments of one building are bought, let and sold one by one, and survive a restart", function()
    local Rentals = require("vcl_rentals")
    local catalog = B.catalog(require("vcl_catalog"), { borough = "1/1:4,2:1/-495" })
    local w = { money = 2000000, payload = nil }
    local bank = { balance = function() return w.money end, room = function() return 1e7 - w.money end,
        debit = function(n) if w.money < n then return 0 end w.money -= n return n end,
        credit = function(n) w.money += n return n end }
    local store = { load = function() return 0, w.payload, nil end, save = function(_, t) w.payload = t return true end }
    local function start()
        local c = Core.new({ catalog = catalog, store = store, bank = bank })
        c:sync()
        return c, Rentals.new({ core = c, random = function() return 0 end })
    end
    local c, r = start()
    for _, id in ipairs({ "borough.apt1", "borough.apt2" }) do
        T.truthy(c:buy(id))
        for _ = 1, 4 do c:sync() end
        T.truthy(c:owns(id))
    end
    for _ = 1, 4 do c:sync() r:tick(0.1) end
    T.truthy(r:offer("borough.apt2"))
    for _ = 1, 40 do c:sync() r:tick(10) end
    T.equal(r:status("borough.apt2").state, "let")
    T.equal(r:rented("borough.apt1"), false)                -- its neighbour is still the owner's home
    local c2, r2 = start()
    for _ = 1, 4 do c2:sync() r2:tick(0.1) end
    T.truthy(c2:owns("borough.apt1") and c2:owns("borough.apt2"))
    T.equal(r2:status("borough.apt2").state, "let")
    T.equal(r2:rented("borough.apt1"), false)
    local access = {}
    for _, e in ipairs(c2:access()) do access[e.id] = e end
    T.truthy(access["borough.apt1"].owned and access["borough.apt2"].owned)
    T.truthy(near(math.sqrt((access["borough.apt1"].x - access["borough.apt2"].x) ^ 2
        + (access["borough.apt1"].y - access["borough.apt2"].y) ^ 2), 6.0, 0.02))
end)

T.test("a door left without an apartment is reported, but only for a building with a layout of its own", function()
    T.equal(#B.spare(nil), 0)
    T.equal(#B.spare({}), 0)
    T.equal(#B.spare({ borough = "1/1:4,2:1/-495" }), 0)     -- both doors have their apartment
    local spare = B.spare({ borough = "1/1:2/" })           -- one apartment, chosen in the Studio: door 2 is free
    T.equal(#spare, 1)
    T.truthy(near(spare[1].x, -865.69) and near(spare[1].y, -1563.46) and spare[1].z == 117.5)
    T.equal(#B.spare({ borough = "rubbish" }), 0)
end)

T.test("an apartment's frame is the same to the digit in every layout", function()
    local static = require("vcl_catalog")
    local b = B.get("borough")
    local frames = {}
    for _, l in ipairs(B.layouts(b)) do
        for _, e in ipairs(B.catalog(static, { borough = l.text })) do
            if e.building == "borough" then
                local f = e.frame
                local text = f.x .. "|" .. f.y .. "|" .. f.z .. "|" .. f.heading
                frames[e.id] = frames[e.id] or text
                T.equal(text, frames[e.id])
                T.equal(e.entry.x .. "|" .. e.entry.y, (e.id == "borough.apt1") and "-861.1|-1559.61" or e.entry.x .. "|" .. e.entry.y)
            end
        end
    end
    T.equal(frames["borough.apt1"], "-861.49|-1559.15|117.5|0.698")      -- the frame players already have furniture in
    T.truthy(frames["borough.apt2"] ~= nil)
end)

-- A surveyed site (never seen in the game): a wall 20 m wide with three doors, 8 m apart.
local function site()
    return { id = "testsite", name = "Test Tower", district = "Nowhere", kind = "apartment", verified = false,
        axis = { ux = 0, uy = 1 }, floor = 50, depth = 6, hall = 0.4, door = 1.22, height = 3.0,
        gps = { x = 0, y = -2, z = 51 },
        doors = { { x = 0, y = 0, lo = -2, hi = 18, unit = "testsite.apt1" }, { x = 8, y = 0, lo = -10, hi = 10, unit = "testsite.apt2" },
            { x = 16, y = 0, lo = -18, hi = 2, unit = "testsite.apt3" } } }
end

T.test("a surveyed site has no apartment until a layout is chosen, then as many as the layout says", function()
    local b = site()
    table.insert(B.LIST, b)
    local static = require("vcl_catalog")
    T.equal(#B.catalog(static, nil), #static)                -- nothing for sale there by default
    local texts = {}
    for _, l in ipairs(B.layouts(b)) do texts[l.text] = l end
    T.truthy(texts["1/2:1/"] ~= nil)                         -- one apartment behind the middle door
    local pair
    for text, l in pairs(texts) do
        if #l.units == 2 and l.units[1].door == 2 and l.units[2].door == 3 and l.units[1].kit == 2 then pair = text end
    end
    T.truthy(pair ~= nil)                                    -- two neighbours on doors 2 and 3
    local list = B.catalog(static, { testsite = pair })
    T.equal(#list, #static + 2)
    local a, c = list[#list - 1], list[#list]
    T.equal(a.id, "testsite.apt2")
    T.equal(c.id, "testsite.apt3")
    T.equal(a.planned, true)
    T.equal(a.shell.measured, false)
    T.truthy(D.check(a) and D.check(c))
    T.truthy(select(1, Core.check_catalog(list)))
    -- The frame looks into the building and sits 0.6 m behind the corridor threshold.
    T.truthy(near(a.frame.heading, 0, 0.001) and near(a.entry.y, -0.4) and near(a.frame.y, 0.2))
    -- The room builder gets the volume (it does not know this building) and the door left without an apartment.
    local v = B.volumes({ testsite = pair })
    T.equal(#v, 1)
    T.equal(v[1].name, "Test Tower")
    T.equal(#v[1].doors, 3)
    T.equal(v[1].sas, 0.4)
    T.equal(#B.volumes(nil), 0)
    T.equal(#B.spare({ testsite = pair }), 1)
    T.equal(#B.volumes({ borough = "1/1:4,2:1/-495" }), 0)   -- The Borough is in the builder's own table
    table.remove(B.LIST)
end)

T.test("three doors: rooms of neighbours never overlap, whatever pair is chosen", function()
    local b = site()
    local n = 0
    for _, l in ipairs(B.layouts(b)) do
        if #l.units == 2 then
            n = n + 1
            local u1, u2 = l.units[1], l.units[2]
            local r1 = u1.at + u1.shift + B.KITS[u1.kit].w / 2
            local l2 = u2.at + u2.shift - B.KITS[u2.kit].w / 2
            T.truthy(u1.at < u2.at and r1 + 2 * B.SIDE <= l2 + 0.012)
        end
    end
    T.truthy(n >= 8)
end)

T.test("a room deeper than the volume is refused, and no such layout is offered", function()
    local b = { id = "shallow", name = "Shallow", kind = "apartment", verified = false, axis = { ux = -1, uy = 0 }, floor = 12.5,
        depth = 3.9, hall = 0.15, door = 1.22, height = 2.8, doors = { { x = -40, y = 30, lo = -5, hi = 4, unit = "shallow.apt1" } } }
    T.equal(select(2, B.solve(b, B.decode("1/1:1/"))), "no_depth")
    T.truthy(B.solve(b, B.decode("1/1:4/")) ~= nil)
    for _, l in ipairs(B.layouts(b)) do
        for _, u in ipairs(l.units) do T.truthy(B.KITS[u.kit].d + B.FRONT <= b.depth) end
    end
end)

T.test("the phone lists the buildings: measured first, a surveyed one says it was never seen, with its GPS", function()
    local b = site()
    b.confidence = "A"
    b.checks = { "One object of the map is in the volume." }
    -- The page is tested on these two buildings only (the surveyed list is long and changes).
    local whole, places = B.LIST, B.PLACES
    B.PLACES = {}
    B.LIST = { B.get("borough") }
    table.insert(B.LIST, b)
    local rows = B.summary(nil)
    T.equal(#rows, 1)                                        -- a surveyed volume is listed once a layout was sent for it
    T.equal(rows[1].id, "borough")
    T.equal(rows[1].verified, true)
    T.equal(rows[1].units, 1)
    rows = B.summary({ testsite = "1/1:1,2:1,3:1/400,1200" })
    local s = rows[#rows]
    T.equal(s.id, "testsite")
    T.equal(s.verified, false)
    T.equal(s.units, 0)
    T.equal(s.doors, 3)
    T.equal(B.summary({ testsite = "1/1:4,2:4,3:4/400,1200" })[2].units, 3)
    local bad = B.summary({ testsite = "1/1:1,2:1,3:1/400,1200", borough = "1/1:4,2:1/-300" })
    T.equal(bad[1].refused, "no_fit")
    T.equal(bad[1].units, 1)                    -- The Borough keeps its usual apartment
    T.equal(bad[#bad].refused, "no_fit")
    T.equal(bad[#bad].units, 0)
    -- The page itself.
    local shown, way = {}, nil
    local UI = {
        info = function(l, v) return { label = l, value = v } end,
        action = function(l, f) return { label = l, run = f } end,
        submenu = function(l, m) return { label = l, menu = m } end,
        menu = function(t, r) return { title = t, rows = r } end,
        toggle = function(l) return { label = l } end, notify = function() end, confirm = function() end, close = function() end,
    }
    local Menu = require("vcl_menu")
    local w = { money = 2000000, payload = nil }
    local c = Core.new({ catalog = require("vcl_catalog"),
        store = { load = function() return 0, w.payload, nil end, save = function(_, text) w.payload = text return true end },
        bank = { balance = function() return w.money end, room = function() return 1e7 - w.money end,
            debit = function(n) return n end, credit = function(n) return n end } })
    c:sync()
    local m = Menu.build(c, UI, nil, { waypoint = function(p, name) way = name .. "@" .. p.z end,
        buildings = { list = function() return B.summary({ testsite = "1/2:1/" }) end } })
    local page
    for _, r in ipairs(m.rows) do
        if r.menu and r.menu.title == "Buildings" then page = r.menu end
    end
    T.truthy(page ~= nil and #page.rows == 2)
    local last = page.rows[2]
    T.equal(last.label, "Test Tower (not checked yet)")
    for _, r in ipairs(last.menu.rows) do
        shown[r.label] = r.value or true
        if r.label == "Set GPS" then r.run() end
    end
    T.equal(shown["Status"], "Not checked in the game yet.")
    T.equal(shown["Apartments"], "1")
    -- (the notes of the survey are for the workshop: nothing a player could do with them)
    for label in pairs(shown) do T.truthy(not string.find(label, "To check", 1, true) and not string.find(label, "Survey", 1, true)) end
    T.equal(way, "Test Tower@51")
    B.LIST, B.PLACES = whole, places
end)

T.test("the addresses: one entry per building, a name of its own, true doors only, and the old ids still answer", function()
    local Methods = require("vcl_methods")
    T.truthy(#B.PLACES >= 200, #B.PLACES)
    local names, ids, districts, kinds = {}, {}, {}, {}
    for k, p in ipairs(B.PLACES) do
        if k % 40 == 0 then T.wait(0.1) end
        T.truthy(not ids[p.id] and #p.id <= 24 and string.match(p.id, "^[a-z0-9_]+$") ~= nil, p.id)
        T.truthy(not names[p.name], p.name)
        T.truthy(not string.find(p.name, "(z ", 1, true) and not string.find(p.name, "Site L", 1, true) and not string.find(p.name, "[^ -~]"), p.name)
        T.truthy(p.area and p.area ~= "" and #p.name <= 48, p.name)
        names[p.name], ids[p.id], districts[p.area], kinds[p.kind] = true, true, true, true
        T.equal(p.verified, false)
        for n, d in ipairs(p.doors) do
            T.truthy(math.abs(d.ux ^ 2 + d.uy ^ 2 - 1) < 0.001, p.id)
            local s = Methods.spot(p, n)
            T.truthy(math.abs(math.sqrt((s.x - d.x) ^ 2 + (s.y - d.y) ^ 2) - 1) < 0.01, p.id)
            T.truthy(not B.roof(d.x, d.y, d.z) or p.kind == "upstairs", p.id .. " opens on a roof")
        end
        if p.kind ~= "upstairs" then T.truthy(math.abs(B.above_street(p.doors[1].x, p.doors[1].y, p.doors[1].z)) < 3, p.id) end
    end
    local n = 0
    for _ in pairs(districts) do n = n + 1 end
    T.truthy(n >= 25, n)
    T.truthy(kinds.street and kinds.lobby and kinds.upstairs)
    -- the building of the owner's homes
    T.equal(B.main("bldg_m1112_m1478_z2"), "at_m1105_m1450")
    T.truthy(B.get("bldg_m1112_m1478_z2").axis ~= nil)
    T.truthy(B.reachable("bldg_m1112_m1478_z2") and B.reachable("at_m1105_m1450") and B.reachable("borough"))
    T.truthy(not B.reachable("tower_m765_m1254_z93") and not B.reachable("nowhere"))
    for id, main in pairs(B.OF) do T.truthy(B.get(id) ~= nil and B.get(main) ~= nil, id) end
end)

T.test("the list by distance: every address once, the nearest first; a layout stands for its address", function()
    local rows = B.summary(nil, { x = -1110, y = -1478 })
    T.equal(#rows, B.count())
    T.equal(rows[1].id, "at_m1105_m1450")
    for i = 2, #rows do T.truthy(rows[i].metres >= rows[i - 1].metres) end
    local with = B.summary({ bldg_m1112_m1478_z2 = "1/1:4/" }, { x = -1110, y = -1478 })
    T.equal(#with, #rows)
    local old, new = 0, 0
    for _, r in ipairs(with) do
        if r.id == "bldg_m1112_m1478_z2" then old = old + 1 T.equal(r.units, 1) end
        if r.id == "at_m1105_m1450" then new = new + 1 end
    end
    T.equal(old, 1)
    T.equal(new, 0)
end)

T.test("the page of the buildings: the nearest, then the districts, made only when opened, within a tick", function()
    vise.wait(0)
    local Menu, lists, called = require("vcl_menu"), 0, 0
    local UI = {
        info = function(l, v) return { kind = "info", label = l, value = v } end, action = function(l, f) return { kind = "action", label = l, fn = f } end,
        submenu = function(l, m) return { kind = "submenu", label = l, menu = m } end, menu = function(t, r) return { title = t, rows = r } end,
    }
    local function tag(row, kind, data) row.tag, row.data = kind, data return row end
    local actions = { buildings = { count = B.count, list = function() lists = lists + 1 return B.summary(nil, { x = -1110, y = -1478 }) end,
        rows = function() called = called + 1 return {} end }, waypoint = function() end }
    local page = Menu.lazy(UI, "Buildings", function() return Menu.buildings(UI, actions, tag) end)
    T.equal(lists, 0)
    local rows = page.rows
    T.equal(page.rows, rows)
    T.equal(lists, 1)
    T.equal(called, 0)                       -- no page of a building was made yet
    T.equal(rows[1].value, B.count() .. " buildings in 30 districts")
    local near, areas, sum = 0, 0, 0
    for _, r in ipairs(rows) do
        if r.tag == "building" then near = near + 1 end
        if r.tag == "district" then areas, sum = areas + 1, sum + #r.menu.rows end
    end
    T.equal(near, Menu.NEAREST)
    T.equal(areas, 30)
    T.equal(sum, B.count())
    local first = rows[2].menu.rows
    T.equal(called, 1)
    local seen = {}
    for _, r in ipairs(first) do seen[r.label] = r.value or true end
    T.equal(seen["Status"], "Found on the map. Not checked in the game yet.")
    T.equal(seen["The door"], "A door inside its lobby")
    T.equal(seen["Address"], "Peacock Bay, Vice City")
    T.truthy(seen["Set GPS"])
    -- the side menu's own library copies the rows it is given: it is filled when it opens, once
    local kit = { rows = {}, add = function(self, r) self.rows[#self.rows + 1] = r end }
    UI.menu = function() return kit end
    Menu.lazy(UI, "x", function() return { UI.info("a", "b") } end)
    T.equal(#kit.rows, 0)
    kit:on_open()
    kit:on_open()
    T.equal(#kit.rows, 1)
    -- rows that were not ready are asked again at the next opening, and take the place of what stood there
    kit = { rows = {}, add = function(self, r) self.rows[#self.rows + 1] = r end }
    local asked = 0
    Menu.lazy(UI, "x", function()
        asked = asked + 1
        if asked == 1 then return { UI.info("Reading", "") }, true end
        return { UI.info("a", "b"), UI.info("c", "d") }
    end)
    kit:on_open() T.equal(#kit.rows, 1)
    kit:on_open() T.equal(#kit.rows, 2) T.equal(kit.rows[1].label, "a")
    kit:on_open() T.equal(asked, 2)
end)

T.test("every surveyed site is sound: unverified, no apartment by default, and at least one room can be built", function()
    local static = require("vcl_catalog")
    local n, doors = 0, 0
    T.equal(#B.catalog(static, nil), #static)                -- no layout sent: nothing more is for sale
    for _, b in ipairs(B.LIST) do
        if b.id ~= "borough" then
            n = n + 1
            doors = doors + #b.doors
            T.equal(b.verified, false)
            T.equal(b.default, nil)
            T.truthy(#b.id <= 24 and string.match(b.id, "^[a-z0-9_]+$") ~= nil)
            T.truthy(math.abs(b.axis.ux ^ 2 + b.axis.uy ^ 2 - 1) < 0.001)
            -- One room at least stands behind the first door (the smallest that fits is enough here).
            local list
            for kit = #B.KITS, 1, -1 do
                list = list or B.solve(b, { units = { { door = 1, kit = kit } }, parties = {} })
            end
            T.truthy(list ~= nil)
            if list and n % 12 == 1 then T.truthy(D.check(B.definition(b, list[1]))) end
        end
    end
    T.truthy(select(1, Core.check_catalog(B.catalog(static, nil))))
end)

T.test("a custom room: any width and depth, placed where the player drew it", function()
    local b = B.get("borough")
    local text = "1/1:c-540_55_480/"
    local plan = B.decode(text)
    T.truthy(near(plan.units[1].left, -5.4, 0.001))
    T.truthy(near(plan.units[1].right, 0.55, 0.001))
    T.truthy(near(plan.units[1].depth, 4.8, 0.001))
    T.equal(B.encode(plan), text)
    local list = B.solve(b, plan)
    T.equal(#list, 1)
    local u = list[1]
    T.equal(u.custom, true)
    T.equal(u.kit, nil)
    T.truthy(near(u.width, 5.95, 0.001))
    T.truthy(near(u.shift, -2.425, 0.001))                    -- the middle of what was drawn
    T.truthy(near(u.lo, -5.4 - B.SIDE, 0.001))              -- the builder keeps this much on each side
    T.truthy(near(u.hi, 0.55 + B.SIDE, 0.001))
    local real
    for _, e in ipairs(require("vcl_catalog")) do
        if e.id == "borough.apt1" then real = e end
    end
    local def = B.definition(b, u, real)
    T.truthy(D.check(def))
    T.equal(def.shell.custom, true)
    T.equal(def.shell.measured, false)
    T.truthy(near(def.shell.size.width, 5.95, 0.001))
    T.truthy(near(def.shell.size.depth, 4.8, 0.001))
    T.equal(def.frame.x, real.frame.x)                      -- the frame never moves: furniture is stored against it
    T.equal(def.frame.y, real.frame.y)
    T.truthy(string.find(def.description, "Custom room 6.0 x 4.8 m", 1, true) ~= nil)
    T.equal(def.price, math.floor(5.95 * 4.8 * B.RATE / 5000 + 0.5) * 5000)
    T.truthy(near(def.interior[1].hx, 2.975 + B.MARGIN, 0.006))
    -- What the room builder is told: the span and the size, no ready-made room.
    local room = B.room_of(def)
    T.equal(room.kit, nil)
    T.truthy(near(room.w, 5.95, 0.001) and near(room.d, 4.8, 0.001))
    T.truthy(near(room.lo, u.lo, 0.001) and near(room.hi, u.hi, 0.001))
    -- The builder's own rule, written out: the room it places in that span is the room that was drawn.
    local half, side = b.door / 2, B.SIDE
    local lo = math.max(room.lo + side + room.w / 2, half - 0.061 - room.w / 2)
    local hi = math.min(room.hi - side - room.w / 2, room.w / 2 - half + 0.061)
    T.truthy(lo <= hi + 1e-6)
    T.truthy(near(math.max(lo, math.min(math.max(lo, hi), (room.lo + room.hi) / 2)), -2.425, 0.002))
end)

T.test("custom rooms that cannot be built are refused, each with its reason", function()
    local b = B.get("borough")
    local function code(text)
        local plan, c = B.decode(text)
        if not plan then return c end
        local list, c2 = B.solve(b, plan)
        return list and "ok" or c2
    end
    T.equal(code("1/1:c-540_55_480/"), "ok")
    T.equal(code("1/1:c-540_55_546/"), "ok")               -- as deep as the volume (5.47 m)
    T.equal(code("1/1:c-540_55_560/"), "no_depth")
    T.equal(code("1/1:c-150_100_400/"), "too_small")        -- 2.5 m wide
    T.equal(code("1/1:c-540_55_250/"), "too_small")        -- 2.5 m deep
    T.equal(code("1/1:c-540_40_400/"), "no_door")
    T.equal(code("1/1:c-540_100_400/"), "no_fit")           -- the volume ends 0.68 m right of this door           -- the door is not in the front wall
    T.equal(code("1/1:c80_500_400/"), "no_door")
    T.equal(code("1/1:c-1500_60_400/"), "no_fit")           -- past the end of the volume (14.35 m)
    T.equal(code("1/1:c-540_55_480,1:c-540_55_480/"), "twice")
    T.equal(code("1/1:c-540_55_480,2:1/"), "mixed")
    T.equal(code("1/1:c-540_55_480/-300"), "parties")
    T.equal(code("1/3:c-540_55_480/"), "bad_door")
    T.equal(code("1/1:c-540_100/"), "damaged")
    T.equal(code("1/1:c-540_55_48x/"), "damaged")
end)

T.test("two custom apartments in one volume: each its own room, never on the same stretch of wall", function()
    local b = B.get("borough")
    -- Door 2 is 6 m to the left of door 1. Apartment 1: 4 m to the left of its door; apartment 2: up to 1.5 m right of its own.
    local good = "1/1:c-400_55_500,2:c-700_150_350/"
    local list = B.solve(b, B.decode(good))
    T.equal(#list, 2)
    T.equal(list[1].unit, "borough.apt1")
    T.equal(list[2].unit, "borough.apt2")
    local a1, a2 = list[1], list[2]
    T.truthy(a2.at + a2.hi <= a1.at + a1.lo + 1e-6)         -- apartment 2 ends before apartment 1 starts
    local _, why = B.solve(b, B.decode("1/1:c-400_55_500,2:c-700_250_350/"))
    T.equal(why, "overlap")
    -- The catalog follows: two homes, different sizes and prices, and both pass the definition check.
    local out, problems = B.catalog(require("vcl_catalog"), { borough = good })
    T.equal(#problems, 0)
    local n = 0
    for _, e in ipairs(out) do
        if e.building == "borough" or e.id == "borough.apt1" or e.id == "borough.apt2" then
            n += 1
            T.truthy(D.check(e))
            T.equal(e.shell.custom, true)
        end
    end
    T.equal(n, 2)
    -- A custom layout that cannot be built leaves the building on its default, and says why.
    local out2, problems2 = B.catalog(require("vcl_catalog"), { borough = "1/1:c-540_55_560/" })
    T.equal(problems2[1].code, "no_depth")
    local kept
    for _, e in ipairs(out2) do if e.id == "borough.apt1" then kept = e end end
    T.truthy(kept ~= nil and not (kept.shell and kept.shell.custom))
end)

T.test("a custom room in a surveyed site that is deeper than 5 m", function()
    local site
    for _, b in ipairs(B.LIST) do
        if b.verified == false and b.depth >= 8 and (b.doors[1].hi - b.doors[1].lo) >= 9 and b.doors[1].lo <= -4 and b.doors[1].hi >= 4 then site = b break end
    end
    T.truthy(site ~= nil)
    local plan = { units = { { door = 1, left = -3.5, right = 3.5, depth = 7.5 } }, parties = {} }
    local list = B.solve(site, B.decode(B.encode(plan)))
    T.truthy(list ~= nil)
    local def = B.definition(site, list[1])
    T.truthy(D.check(def))
    T.truthy(near(def.shell.size.depth, 7.5, 0.001))
    T.truthy(near(B.room_of(def).d, 7.5, 0.001))
end)
