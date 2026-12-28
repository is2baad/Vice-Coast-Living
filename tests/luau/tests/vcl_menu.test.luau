-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL real estate menu under the real Luau, with a fake menu library.
-- The strings below are the player-facing texts of the menu, checked as displayed.
local T = require("vise_test")
local Core = require("vcl_core")
local Menu = require("vcl_menu")

local function world(money)
    local w = { money = money, gen = 0, payload = nil, notes = {}, closed = 0, answer = true }
    w.bank = {
        balance = function() return w.money end,
        room = function() return 10000000 - w.money end,
        debit = function(n) if w.money < n then return 0 end w.money -= n return n end,
        credit = function(n) w.money += n return n end,
    }
    w.store = { load = function() return w.gen, w.payload, nil end, save = function(_, text) w.payload = text return true end }
    w.UI = {
        info = function(label, value) return { kind = "info", label = label, value = value } end,
        action = function(label, fn) return { kind = "action", label = label, fn = fn } end,
        toggle = function(label, value, fn) return { kind = "toggle", label = label, value = value, fn = fn } end,
        submenu = function(label, menu) return { kind = "submenu", label = label, menu = menu } end,
        menu = function(title, rows) return { title = title, rows = rows } end,
        confirm = function(title, body, fn) w.asked = { title = title, body = body } fn(w.answer) end,
        notify = function(text) table.insert(w.notes, text) end,
        close_all = function() w.closed += 1 end,
    }
    return w
end
local catalog = { { id = "a", name = "Apartment A", price = 250000, district = "Tequesta" }, { id = "b", name = "House B", price = 1200 } }
local function start(money)
    local w = world(money)
    local c
    c = Core.new({ catalog = catalog, store = w.store, bank = w.bank, on_result = function(r) Menu.announce(c, w.UI, r) end })
    c:sync()
    return w, c
end
local function find(menu, kind, part)
    for _, row in ipairs(menu.rows) do
        if row.kind == kind and string.find(row.label, part, 1, true) then return row end
    end
    return nil
end

T.test("amounts are readable", function()
    T.equal(Menu.money(250000), "250 000 $")
    T.equal(Menu.money(999), "999 $")
    T.equal(Menu.money(1234567), "1 234 567 $")
end)

T.test("buying from the menu, with confirmation", function()
    local w, c = start(300000)
    local menu = Menu.build(c, w.UI)
    T.equal(menu.rows[1].value, "300 000 $")
    local sub = find(menu, "submenu", "Apartment A")
    T.truthy(sub ~= nil and string.find(sub.label, "For sale", 1, true) ~= nil)
    local buy = find(sub.menu, "action", "Buy for 250 000 $")
    T.truthy(buy ~= nil)
    buy.fn()
    T.equal(w.asked.title, "Buy this home?")
    for _ = 1, 4 do c:sync() end
    T.truthy(c:owns("a"))
    T.equal(w.money, 50000)
    T.equal(w.notes[1], "Apartment A is yours. 250 000 $ taken from BuckMe. Press E at its door to go in.")
    T.equal(w.closed, 1)
end)

T.test("answering no to the confirmation does nothing", function()
    local w, c = start(300000)
    w.answer = false
    find(find(Menu.build(c, w.UI), "submenu", "Apartment A").menu, "action", "Buy").fn()
    for _ = 1, 4 do c:sync() end
    T.truthy(not c:owns("a"))
    T.equal(w.money, 300000)
    T.equal(#w.notes, 0)
end)

T.test("a home sold with its furniture and no room for it in the save: said before the question, nothing taken", function()
    local w, c = start(300000)
    local room, asked = false, nil
    local actions = { listings = { list = function() return {} end, room = function(id) asked = id return room end } }
    local function buy() find(find(Menu.build(c, w.UI, nil, actions), "submenu", "Apartment A").menu, "action", "Buy").fn() end
    buy()
    for _ = 1, 4 do c:sync() end
    T.equal(asked, "a") T.equal(w.asked, nil) T.equal(w.money, 300000) T.truthy(not c:owns("a"))
    T.equal(w.notes[1], "There is no room left in the save for its furniture. Sell a home or remove furniture first.")
    room = true
    buy()
    for _ = 1, 4 do c:sync() end
    T.truthy(c:owns("a"))
end)

T.test("not enough money: clear message, nothing taken", function()
    local w, c = start(1000)
    find(find(Menu.build(c, w.UI), "submenu", "Apartment A").menu, "action", "Buy").fn()
    for _ = 1, 4 do c:sync() end
    T.equal(w.notes[1], "Not enough money on BuckMe: you are short of 249 000 $.")
    T.equal(w.money, 1000)
end)

T.test("owned property: lock, resale and history", function()
    local w, c = start(5000)
    c:buy("b")
    for _ = 1, 4 do c:sync() end
    local menu = Menu.build(c, w.UI)
    local sub = find(menu, "submenu", "House B")
    T.truthy(string.find(sub.label, "Yours", 1, true) ~= nil)
    find(sub.menu, "toggle", "Locked").fn(true)
    T.truthy(c.state.owned.b.locked)
    find(sub.menu, "action", "Sell for 960 $").fn()
    for _ = 1, 4 do c:sync() end
    T.truthy(not c:owns("b"))
    T.equal(w.money, 5000 - 1200 + 960)
    T.equal(w.notes[#w.notes], "House B is sold. 960 $ paid to BuckMe.")
    local past = find(Menu.build(c, w.UI), "submenu", "Transactions")
    T.equal(past.menu.rows[1].label, "Sale - House B")
    T.equal(past.menu.rows[2].value, "1 200 $")
end)

T.test("save not ready: the menu explains it and offers nothing", function()
    local w = world(5000)
    w.store.load = function() return nil, nil, "unavailable" end
    local c = Core.new({ catalog = catalog, store = w.store, bank = w.bank })
    c:sync()
    local menu = Menu.build(c, w.UI)
    T.equal(#menu.rows, 1)
    T.truthy(string.find(menu.rows[1].value, "cannot save", 1, true) ~= nil)
end)

T.test("a room of one's own size: the floor area and the price follow the two sizes, and the action gets the room", function()
    local UI = require("ui_kit")
    local Remote = require("vcl_remote")
    local got, refused, said = nil, nil, nil
    local ui = setmetatable({ notify = function(text) said = text end }, { __index = UI })
    local page = Menu.room_page(ui, {
        title = "New home: your own size", verb = "Create this home", start = { w = 8, d = 6 }, limits = Remote.SIZE,
        price = function(size) return Remote.price(size) end,
        room = function(w, d) return Remote.custom(w, d) end,
        refused = function(why) refused = why end,
        go = function(room) got = room end,
    })
    local width, depth = page:get(1), page:get(2)
    T.equal(width.kind, "slider") T.equal(width.value, 8) T.equal(width.min, Remote.SIZE.min) T.equal(width.max, Remote.SIZE.max)
    T.equal(page:get(Menu.ROOM_AREA).text, "48 m2")
    T.equal(page:get(Menu.ROOM_PRICE).text, Menu.money(Remote.price({ w = 8, d = 6 })))
    -- one step wider, two steps deeper: the library's own way of changing a row
    page:_change(width, 1)
    page:_change(depth, 1)
    page:_change(depth, 1)
    T.equal(width.value, 8.5) T.equal(depth.value, 7)
    T.equal(page:get(Menu.ROOM_AREA).text, "60 m2")
    T.equal(page:get(Menu.ROOM_PRICE).text, Menu.money(Remote.price({ w = 8.5, d = 7 })))
    -- the sizes stop at the limits
    for _ = 1, 80 do page:_change(width, -1) end
    T.equal(width.value, Remote.SIZE.min)
    T.equal(page:get(Menu.ROOM_AREA).text, string.format("%d m2", math.floor(Remote.SIZE.min * 7 + 0.5)))
    -- the action hands over the room as it will be built
    page:get(5).on_select()
    T.equal(got.w, Remote.SIZE.min) T.equal(got.d, 7) T.equal(got.key, "custom")
    T.equal(refused, nil) T.equal(said, nil)
end)

T.test("a size the builder refuses is said, and nothing is created", function()
    local UI = require("ui_kit")
    local got, refused, said = nil, nil, nil
    local ui = setmetatable({ notify = function(text) said = text end }, { __index = UI })
    local page = Menu.room_page(ui, {
        title = "T", verb = "Create", start = { w = 8, d = 6 }, limits = { min = 3, max = 25, step = 0.5 },
        price = function() return 1000 end,
        room = function() return nil, "too_large" end,
        refused = function(why) refused = why end,
        go = function(room) got = room end,
    })
    page:get(5).on_select()
    T.equal(got, nil) T.equal(refused, "too_large") T.equal(said, "This size cannot be built. Try another one.")
end)

T.test("a purchase says what it leaves on BuckMe before it asks; too little money is said without a question", function()
    local World = require("vcl_life_world").world
    local w = World({ homes = 1 })
    local price = w.core.index["remote.1"].price
    T.truthy(type(price) == "number")
    w.money, w.no = price + 1000, true
    local function buy()
        for _, r in ipairs(w.menu().rows) do
            if r.menu and r.label:find("Private home 1", 1, true) then
                for _, a in ipairs(r.menu.rows) do if a.label:find("Buy", 1, true) then return a.fn() end end
            end
        end
        error("no such row")
    end
    w.asked, w.said = nil, nil
    buy()
    T.truthy(w.asked:find("Left on BuckMe: 1 000 $.", 1, true), tostring(w.asked))
    T.equal(w.core:owns("remote.1"), false)
    w.money, w.asked, w.no = price - 5, nil, false
    buy()
    T.equal(w.asked, nil)
    T.truthy(w.said ~= nil and w.said:find("5 $", 1, true) ~= nil, tostring(w.said))
end)

T.test("in a home of the player, Furnishing comes first, once", function()
    local w, c = start(300000)
    local function extra() return { w.UI.action("Homes at doors", function() end), w.UI.action("Furnishing", function() end), w.UI.action("Last", function() end) } end
    local out = Menu.build(c, w.UI, extra(), {})
    local inside = Menu.build(c, w.UI, extra(), { indoors = true })
    T.equal(#inside.rows, #out.rows)
    T.equal(inside.rows[1].label, out.rows[1].label)
    T.equal(inside.rows[2].label, "Furnishing")
    local n = 0
    for _, r in ipairs(inside.rows) do if r.label == "Furnishing" then n += 1 end end
    T.equal(n, 1)
    T.truthy(out.rows[2].label ~= "Furnishing")
end)
