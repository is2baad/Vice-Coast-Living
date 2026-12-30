-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The page of the furnished homes, on both screens: what is said, what is paid, what happens when it cannot be.
local T = require("vise_test")
local Check = require("vcl_text_check")
local Menu = require("vcl_menu")
local Page = require("vcl_guide_listings")
local World = require("vcl_life_world").world

local HOMES = {
    { id = "sunset", name = "Sunset Residence", place = "Ocean Beach", type = "Family home", w = 13, d = 10.5, price = 1450000, pieces = 148,
        includes = { "Kitchen", "Bathroom", "Two bedrooms", "Office" }, about = "A wide home with the evening light on the terrace side." },
    { id = "starter", name = "Starter Home", place = "Little Havana", type = "Studio", w = 6, d = 6, price = 120000, pieces = 44, includes = { "Kitchen", "Bathroom" } },
    { id = "gone", name = "Gone", place = "Downtown", type = "Loft", w = 6, d = 6, price = 1, pieces = 1, taken = true },
}
local function source(answer)
    local src = { bought = {} }
    function src.list() return HOMES end
    function src.buy(id) src.bought[#src.bought + 1] = id if answer then return answer() end return true, { name = "x", x = 1, y = 2, z = 3 } end
    function src.door() return { x = 1, y = 2, z = 3 } end
    return src
end
local function open(src, yes, balance)
    local s = { said = {}, asked = {}, log = {}, gps = 0 }
    local w = World({ homes = 1 })
    if balance then w.money = balance end
    w.UI.lazy = nil
    s.UI = setmetatable({ notify = function(t) s.said[#s.said + 1] = t end, confirm = function(a, b, f) s.asked = { a, b } f(yes ~= false) end,
        close_all = function() s.closed = true end }, { __index = w.UI })
    s.menu = Menu.build(w.core, s.UI, {}, { listings = src, route = function() s.gps = s.gps + 1 return true end, waypoint = function() s.seen = true end,
        log = function(t) s.log[#s.log + 1] = t end })
    local function rows(m) if m._opened and #m.rows == 0 then m:_opened() end return m.rows end
    for _, r in ipairs(s.menu.rows) do if r.label == Page.TITLE then s.list = r.menu.rows end end
    s.first = s.list and s.list[1].menu and s.list[1].menu.rows or nil
    function s.row(part) for _, r in ipairs(s.first) do if string.find(r.label, part, 1, true) then return r end end error("no row " .. part) end
    return s
end

T.test("the cheapest first, those that are gone left out; a page says the place, the size, the price and what is included", function()
    local s = open(source())
    T.equal(#s.list, 2)
    T.equal(s.list[1].label, "Starter Home")
    T.equal(s.list[1].badge, "120 000 $")
    T.equal(s.row("Place").text or s.row("Place").value, "Little Havana")
    T.equal(s.row("Studio").text or s.row("Studio").value, "6 x 6 m, 36 m2")          -- (its type and its size: one row)
    T.equal(s.row("Included").text or s.row("Included").value, "44 pieces of furniture: Kitchen, Bathroom")
end)

T.test("nothing is paid before the player says Yes; the question says what is left; then the GPS leads to the door", function()
    local src = source()
    local s = open(src, false, 500000)
    s.row("Buy furnished").fn()
    T.equal(#src.bought, 0)
    T.equal(s.asked[1], "Buy this home?")
    T.truthy(s.asked[2]:find("120 000 $ from BuckMe, furniture included.", 1, true) and s.asked[2]:find("Left on BuckMe: 380 000 $.", 1, true), s.asked[2])
    s = open(src, true, 500000)
    s.row("Buy furnished").fn()
    T.equal(src.bought, { "starter" })
    T.equal(s.gps, 1)
    T.equal(#s.said, 0, "the answer of the bank is said by Menu.announce, once")
    T.equal(Menu.message({ ok = true, kind = "buy", detail = 120000 }, "Starter Home"),
        "Starter Home is yours. 120 000 $ taken from BuckMe. Press E at its door to go in.")
end)

T.test("too little money is said before the question; a refusal or a fault is told in plain words, and nothing else happens", function()
    local src = source()
    local s = open(src, true, 100000)
    s.row("Buy furnished").fn()
    T.equal(#src.bought, 0) T.equal(#s.asked, 0)
    T.equal(s.said[1], "Your BuckMe balance is short by 20 000 $ for this home.")
    for _, c in ipairs({ { function() return false, "door_taken" end, Page.WHY.door_taken }, { function() return false, "??" end },
        { function() error("broken") end, Page.WHY.not_ready } }) do
        s = open(source(c[1]), true, 500000)
        s.row("Buy furnished").fn()
        T.equal(#s.said, 1)
        if c[2] then T.equal(s.said[1], c[2]) end
        T.equal(string.find(s.said[1], "??", 1, true), nil)
        T.equal(s.gps, 0)
        T.equal(#s.log, 1)
    end
end)

T.test("every text whole on both screens", function()
    local w = World({ homes = 1 })
    T.wait(0.05)
    local extra = { listings = source(), waypoint = function() end }
    local menu = Menu.build(w.core, Check.UI, {}, extra)
    Check.report((Check.side(menu)), "side menu")
    local out, pages = Check.app(function(ui) return Menu.build(w.core, ui, {}, extra) end)
    T.truthy(pages >= 6)
    Check.report(out, "app")
end)

T.test("the homes whose door was not seen in the game yet are said to be so", function()
    local src = source()
    src.discover = function() return { { id = "new", name = "New One", place = "Capri", type = "Villa", w = 12, d = 9.5, price = 5, pieces = 66 } } end
    local s = open(src)
    T.equal(s.list[#s.list].label, "New places  (1)")
    src.list = function() return {} end
    s = open(src)
    T.equal(s.list[1].label, "New places")
    T.equal(s.list[2].label, "New One")
    src.discover = function() return {} end
    s = open(src)
    T.equal(s.list[1].label, "All sold")
end)

T.test("the real list (vcl_listings): every home whole on both screens", function()
    local L = require("vcl_listings")
    local w = World({ homes = 1 })
    T.wait(0.05)
    local extra = { listings = { list = function() return {} end, discover = function() return L.list() end, buy = function() return false, "taken" end,
        door = function() return nil end }, waypoint = function() end }
    local menu = Menu.build(w.core, Check.UI, {}, extra)
    local wrong, n = Check.side(menu)
    T.truthy(n >= #L.list() + 2, "pages: " .. n)
    Check.report(wrong, "side menu")
    Check.report((Check.app(function(ui) return Menu.build(w.core, ui, {}, extra) end)), "app")
end)

T.test("a home for sale says what there is for a car, and says nothing when it does not know", function()
    local src = source()
    src.parking = function(id) return id == "starter" and "Underground parking, 4 places, 1 included" or nil end
    T.equal(open(src).row("Parking").value, "Underground parking, 4 places, 1 included")
    for _, f in ipairs({ function() return nil end, function() error("x") end }) do
        src.parking = f
        for _, r in ipairs(open(src).first) do T.truthy(r.label ~= "Parking") end
    end
end)

T.test("the side menu shows the way there and the price to pay at once, without going down", function()
    -- (the longest of the twelve homes, with the longest garage ; seen in the game: 247 pieces fit in the menu, 261 do not)
    local src = source()
    src.list = function() return { { id = "villa", name = "Coral Bay Villa", place = "Coral Bay", type = "Villa", w = 13, d = 10, price = 1050000, pieces = 116,
        includes = { "Kitchen", "Bathroom", "Bedroom", "Office" }, about = "Marble and white stone, a wide glass on the bay and a terrace of its own." } } end
    src.parking = function() return "Private garage, 3 places, 1 included. And a driveway, sold separately" end
    local s = open(src)
    local cost = 0
    for _, r in ipairs(s.first) do cost = cost + require("vcl_panel").cost(r) end
    T.equal(s.first[#s.first].label, "Buy furnished: 1 050 000 $")
    T.truthy(cost <= 252, "pieces: " .. cost)
end)
