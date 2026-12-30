-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The pages of the garages and of the villas on the glass of the tablet, played with its keys: which home a garage belongs to, the way from a
-- home to its garage, the page he comes back to once something is bought or changed, what can be bought before what he has.
local T = require("vise_test")
local Check = require("vcl_text_check")
local Desk = require("vcl_villa_desk")
local Menu = require("vcl_menu")
local Play = require("vcl_garage_game")
local Screen = require("vcl_phone_screen")

local MY = "My Garages & Parking"
-- The app over a pretend game. w.go(labels...): the pages one after the other, from the root of the tab where the first is ; w.press(label): the row
-- is chosen, and the question answered yes ; w.where(): the titles of the pages he is in ; w.row(label) ; w.glass(): all that is written on it.
local function app(g, actions)
    local w, s = {}, nil
    local down = {}
    actions = actions or {}
    actions.garages = g.garage
    s = Screen.new({ port = { find = function() return 1 end, attach = function() return {} end, detach = function() end, valid = function() return true end, paint = function() end },
        draw = { measure = Check.measure }, build = function(ui) return Menu.build(g.core, ui, {}, actions) end, fit = Check.UI.fit })
    s:open()
    local function tick(key)
        T.wait(1)
        if key then s:tick(0.05, {}, nil) down[key] = true end
        s:tick(key and 0.05 or 1.1, function(k) return down[k] == true end, nil)
        down = {}
    end
    w.s, w.tick = s, tick
    function w.row(label)
        T.wait(1)
        local page = s:page()
        for i, r in ipairs(page.rows) do if r.label:sub(1, #label) == label then return r, i end end
        return nil
    end
    function w.labels() local out = {} for i, r in ipairs(s:page().rows) do out[i] = r.label end return table.concat(out, "\n") end
    local function select()
        s:tick(1, function() return false end, nil)
        T.wait(1)
        s:tick(0.05, function(k) return k == "select" end, nil)
        T.wait(1)
        s:tick(0.05, function() return false end, nil)
    end
    function w.press(label)
        local r, i = w.row(label)
        T.truthy(r, "no row " .. label .. " in " .. w.where() .. ":\n" .. w.labels())
        s.toast = nil
        s.sels[s.tab][#s.paths[s.tab] + 1] = i
        select()
        if s.ask then s.ask.sel = 1 select() end
        T.equal(s.ask, nil, "answered")
        s:tick(0.05, function() return false end, nil)
        return s.toast and s.toast.text
    end
    function w.go(tab, ...)
        for i, t in ipairs(Screen.TABS) do if t.id == tab then s.tab, s.paths[i], s.sels[i] = i, {}, {} end end
        for _, label in ipairs({ ... }) do w.press(label) end
    end
    function w.where()
        local out = {}
        for i, k in ipairs(s.paths[s.tab]) do out[i] = k end
        return Screen.TABS[s.tab].id .. (#out > 0 and " > " or "") .. table.concat(out, " > ")
    end
    function w.glass()
        local out = {}
        for _, p in ipairs(s:layout(Screen.TARGET_W, Screen.TARGET_H)) do if p[1] == "text" then out[#out + 1] = p[2] end end
        return table.concat(out, "\n")
    end
    return w
end
local function names()
    local list = {}
    return { get = function(id) return list[id] end, set = function(id, n) list[id] = n return true end }
end

T.test("two garages of the same name: the tablet writes under each whose it is, and the free places", function()
    local g = Play.game({ parkings = true }) g.start()
    g.park_under({ id = "pk_a", name = "Compact Residential Parking", homes = { g.suburban }, included = 2 })
    g.park_under({ id = "pk_b", name = "Compact Residential Parking", homes = { g.starter }, included = 1, y = 40 })
    g.own("suburban") g.own("starter") g.run(1)
    local w = app(g)
    w.go("estate", MY)
    local a, b = g.core.index[g.suburban].name, g.core.index[g.starter].name
    local glass = w.glass()
    T.truthy(select(2, glass:gsub("Compact Residential Parking", "")) == 2, glass)
    T.truthy(glass:find(a .. " - 2 free of 2", 1, true), glass)
    T.truthy(glass:find(b .. " - 1 free of 1", 1, true), glass)
end)

T.test("one parking for two homes of his: the first is named, the other is counted", function()
    local g = Play.game({ parkings = true }) g.start()
    g.park_under({ included = 1 })
    g.own("suburban") g.own("starter") g.run(1)
    local w = app(g)
    w.go("estate", MY)
    T.truthy(w.row("Test Parking").detail:find(" and 1 other home - 2 free of 2", 1, true), w.row("Test Parking").detail)
end)

T.test("from the page of a home to its garage: only a home of his", function()
    local g = Play.game({ parkings = true }) g.start()
    g.park_under({ homes = { g.suburban } })
    local w = app(g)
    local name = g.core.index[g.suburban].name
    w.go("home", name)
    T.truthy(w.row("Parking")) T.equal(w.row("Garage & parking"), nil, "for sale: nothing to open")
    g.own("suburban") g.run(1) w.tick()
    w.go("home", name)
    local _, at = w.row("Parking")
    local r, i = w.row("Garage & parking")
    T.truthy(r and i == at + 1, "right under what it is\n" .. w.labels())
    T.equal(r.detail, "Test Parking - 1 free of 1")
    w.press("Garage & parking")
    T.equal(w.row("Your places").value, "1 of 6 (1 free)")
    -- Its driveway as well: both are listed.
    T.truthy(g.garage:buy("belville", "garage")) g.run(1) w.tick()
    w.go("home", name, "Garage & parking")
    T.truthy(w.row("Test Parking") and w.row("Belville House Driveway"), w.labels())
    w.press("Belville House Driveway")
    T.equal(w.row("Your places").value, "1 of 2 (1 free)")
end)

T.test("one more place, a station: he stays on Purchase Upgrade, with the new price and figures ; what can be bought is first", function()
    local g = Play.game({ parkings = true }) g.start()
    g.park_under({ homes = { g.suburban }, n = 3 })
    g.own("suburban") g.run(1)
    local w = app(g)
    w.go("estate", MY, "Test Parking", "Purchase Upgrade")
    local here = w.where()
    T.equal(w.press("Paint Station: "), "The Paint Station is yours.")
    T.equal(w.where(), here)
    local function first_owned()
        for i, r in ipairs(w.s:page().rows) do if r.kind == "info" and r.value:sub(1, 6) == "Yours." then return i end end
        return nil
    end
    local _, place = w.row("One more place: ")
    local _, paint = w.row("Paint Station")
    T.truthy(place < paint and first_owned() == paint, w.labels())
    for i, r in ipairs(w.s:page().rows) do if r.kind == "action" then T.truthy(i < paint, w.labels()) end end
    T.equal(w.press("One more place: "), "You have one more place.")
    T.equal(w.where(), here) T.truthy(w.row("One more place: "), "one is left")
    w.press("One more place: ")
    T.equal(w.where(), here) T.equal(w.row("One more place: "), nil)
    T.equal(w.row("Places").value, "They are all yours")
    w.go("estate", MY)
    T.truthy(w.row("Test Parking").detail:find(" - 3 free of 3", 1, true))
    -- From the home as well.
    w.go("home", g.core.index[g.suburban].name, "Garage & parking", "Purchase Upgrade")
    here = w.where()
    w.press("Customization: ")
    T.equal(w.where(), here)
end)

T.test("places that wait for the other homes of the building: he reads why no more is sold", function()
    local g = Play.game({ parkings = true }) g.start()
    g.park_under({ n = 2 })
    g.own("suburban") g.run(1)
    local w = app(g)
    w.go("estate", MY, "Test Parking", "Purchase Upgrade")
    T.equal(w.row("One more place: "), nil)
    T.equal(w.row("Places").value, "The others are for the other homes of this building")
end)

T.test("a name, another place, another garage, a colour kept: each comes back to the page it was chosen from", function()
    local g = Play.game({ parkings = true }) g.start()
    local p = g.park_under({ homes = { g.suburban } })
    g.own("suburban") g.run(1)
    T.truthy(g.garage:buy("pk_test", "place")) T.truthy(g.garage:buy("pk_test", "paint")) T.truthy(g.garage:buy("belville", "garage"))
    g.down(p) g.keep_in(p, 1) g.run(1)
    g.garage.names = names()
    local shop = { colors = function(_, uid, n) return g.garage:colors(uid, n) end, start = function(_, uid) return uid == 1, "wait" end, page = function() return {} end }
    local w = app(g, { garage_names = g.garage.names, workshop = shop })
    w.go("estate", MY, "Test Parking")
    local garage = w.where()
    w.press("Rename Garage") w.press("The Vault")
    T.equal(w.where(), garage) T.equal(w.s:page().title, "The Vault")
    w.press("Place 1: ")
    local car = w.where()
    T.truthy(w.row("Repair, paint, rims") == nil and w.row("Paint"))
    w.press("Rename Car") w.press("Thunder")
    T.equal(w.where(), car)
    w.press("Change its place") w.press("Place ")
    T.equal(w.where(), car) T.truthy(g.garage:car(1).spot ~= 1)
    g.run(4) w.tick()
    w.press("Paint")
    local paint = w.where()
    w.press("Main color") w.press("Red") g.run(1)
    w.go("estate", MY, "The Vault", "Place ", "Paint")
    T.equal(w.press("Keep it"), "Close this and press E at the car.")
    T.equal(w.where(), paint)
    w.press("Put it back") T.equal(w.where(), paint)
    g.run(4)
    -- To another garage: this car is no longer on the page of this one.
    w.go("estate", MY, "The Vault", "Place ") w.press("Transfer")
    T.equal(w.press("Belville House, place 1"), "The car now has its place at Belville House Driveway.")
    T.equal(g.garage:car(1).place, "belville") T.equal(w.where(), garage)
end)

T.test("a garage without any station: the page of a car says where one is bought", function()
    local g = Play.game({ parkings = true }) g.start()
    local p = g.park_under({ homes = { g.suburban } })
    g.own("suburban") g.run(1)
    g.down(p) g.keep_in(p, 1) g.run(1)
    local w = app(g)
    w.go("estate", MY, "Test Parking", "Place 1: ")
    T.truthy(w.row("Repair, paint, rims").value:find("Purchase Upgrade", 1, true))
end)

local function send(s, text) s.box.vcl_villa_plans = { mode = "trial", plans = { [s.id] = text } } s.script() s.run(200, true) end
T.test("the works of a villa: paid ahead, taken back, ordered: he stays on the page, even when the plan becomes the one it has now", function()
    local s = Desk.studio({ pay = true })
    s.g.own(s.id) s.run(4)
    local text = Desk.drawn(function(p) p.name = "Bigger" table.insert(p.slabs, { 0, 1, 2, 7, 7, "f" }) p.pool = { x = 0, y = 24, w = 13, d = 6 } end)
    local number = string.match(text, "%d+$")
    send(s, text)
    for _ = 1, 100 do if s.homes():quote(s.id, number) then break end s.run(1) end
    s.g.money = 150000
    local w = app(s.g, { villas = s.homes() })
    w.go("home", s.g.core.index[s.id].name, "Building works", "Bigger")
    local plan = w.where()
    T.truthy(w.press("Pay 100 000 $ ahead"):find("paid ahead", 1, true))
    T.equal(w.where(), plan) T.equal(w.row("Paid ahead").value, "100 000 $")
    w.go("home", s.g.core.index[s.id].name, "Building works")
    local works = w.where()
    T.truthy(w.press("Take this money back"):find("under More", 1, true))
    T.equal(w.where(), works) T.equal(w.row("Take this money back"), nil)
    s.g.money = 5000000
    w.press("Bigger") w.press("Order the works: ")
    T.equal(w.where(), plan)
    s.run(8) w.tick()
    T.equal(w.where(), plan, "built: still its page")
    T.truthy(w.row("Now"), w.labels())
end)

T.test("nothing cut: the garages, their upgrades and the home, with long names, on the side menu and in the app", function()
    local g = Play.game({ parkings = true }) g.start()
    local p = g.park_under({ name = "Compact Residential Parking", n = 6 })
    g.own("suburban") g.own("starter") g.run(1)
    T.truthy(g.garage:buy("belville", "garage"))
    g.down(p) g.keep_in(p, 1) g.run(1)
    local function build(ui) return Menu.build(g.core, ui, {}, { garages = g.garage, garage_names = names() }) end
    Check.at(1280, 720)
    local out, n = Check.app(build)
    T.truthy(n > 10, n) Check.report(out, "in the app")
    Check.report((Check.side(build(Check.UI))), "on the side menu")
end)

T.test("the garage he stands in is the first of the list ; the others keep their order", function()
    local g = Play.game({ parkings = true }) g.start()
    g.park_under({ id = "pk_a", name = "Compact Residential Parking", homes = { g.suburban }, included = 2 })
    g.park_under({ id = "pk_b", name = "Sunset Parking", homes = { g.starter }, included = 1, y = 40 })
    g.own("suburban") g.own("starter") g.run(1)
    g.garage.names = names()
    local function list()
        local t = {}
        for _, r in ipairs(require("vcl_garage_pages").rows({ UI = Check.UI, money = tostring, tag = function(r, _, v) r.k = v.key return r end, lazy = function(_, _, f) return f end }, g.garage)) do
            if r.k then t[#t + 1] = r.k:sub(8) end
        end
        return t
    end
    local far = list()
    T.truthy(#far > 1, #far)
    local old = g.garage._level_at
    g.garage._level_at = function() return far[#far] end
    local near = list()
    g.garage._level_at = old
    T.equal(near[1], far[#far])
    table.remove(near, 1) table.remove(far)
    T.equal(table.concat(near, " "), table.concat(far, " "))
end)

T.test("the parts of a repair, ordered from the page of a car: he stays there and reads what to do ; paint and rims: nothing cut", function()
    local g = require("vcl_workshop_world")()
    g.car.engine, g.car.body = 0.5, 0.75 g.run(1)
    g.garage.names = names()
    local actions = { workshop = g.shop, garage_names = g.garage.names }
    local w = app(g, actions)
    w.go("estate", MY, "Belville House Driveway", "Place 1: ", "Repair")
    local here = w.where()
    T.equal(w.press("Order the parts: "), "The parts are yours. Repair the car when you like.")
    T.equal(w.where(), here) T.truthy(w.row("Parts paid").value:find("at the car", 1, true))
    g.car.engine = 0.1 g.run(2)
    actions.garages = g.garage
    local function build(ui) return Menu.build(g.core, ui, {}, actions) end
    -- (the colors are read a few at a time: once read, the pages list them)
    for _ = 1, 40 do for coat = 1, 3 do g.shop:colors(1, coat) end g.run(0.1) end
    local function skip(label) return label:sub(1, 5) == "Order" or label:find("Portfolio", 1, true) ~= nil end
    Check.at(1280, 720)
    Check.report((Check.app(build, skip)), "in the app")
    Check.report((Check.side(build(Check.UI), skip)), "on the side menu")
end)
