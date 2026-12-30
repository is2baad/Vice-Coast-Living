-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The side menu, on its long pages: with the arrows alone the player can read every line, also those that cannot be chosen, and what
-- can be chosen is always on the glass when it is chosen. With the real library (rows, keys) and the worst names and sums.
local T = require("vise_test")
local Panel = require("vcl_panel")
local Draw = require("ui_kit_draw")
local Check = require("vcl_text_check")
local UI = Check.UI

-- What a frame of this menu writes.
local glass, pieces, drawn = nil, 0, 0
local d = setmetatable({}, { __index = Draw })
d.measure = Check.measure
local function add(n) pieces = pieces + n end
function d.count() return pieces end
function d.rect() add(1) end
function d.round_rect() add(7) end
function d.shape() add(1) end
function d.icon() add(1) return true end
function d.clip() end
function d.set_alpha() end
function d.text(text, _, _, o)
    local w = Check.measure(text, o.size, o.face, o.tracking)
    local part = o.max_width and w > o.max_width and o.max_width / w or 1          -- (the library cuts what is too wide)
    add(math.ceil(#(string.gsub(text, "%s", "")) * part))
    glass[text], glass[1] = true, (glass[1] or "") .. text .. " "
    return math.min(w, o.max_width or w), 20
end
local deps = { draw = d, buttons = {}, key = function(a) return a == "accept" and "Enter" or "Backspace" end }
local function draw(m)
    glass, pieces = {}, 0
    Panel.state.age, Panel.state.page_t, Panel.state.open_t = 9, 1, 1
    Panel.draw(m, true, deps)
    drawn += 1
    if drawn % 3 == 0 then T.wait(0.01) end             -- (a script may only do so much in one moment of game time)
    return glass
end
local function on_glass(r)
    local label = tostring(r.label)
    return glass[label] == true or glass[string.upper(label)] == true or string.find(glass[1] or "", label .. " ", 1, true) ~= nil
end
local function chosen(r) return r.kind ~= "info" and r.kind ~= "header" end

-- Goes round the page with one arrow, and says which rows were never seen. Every row that is chosen must be seen while it is.
local function read(m, dir, what)
    m:_opened()
    Panel.state.first = {}
    local seen, start, presses = {}, nil, 0
    draw(m)
    for _ = 1, #m.rows * 2 + 4 do
        for i, r in ipairs(m.rows) do if on_glass(r) then seen[i] = true end end
        local r = m.rows[m.selected]
        T.truthy(on_glass(r), what .. ": the row he is on is not shown: " .. tostring(r.label))
        T.truthy(pieces <= Panel.BUDGET + 12, what .. ": " .. pieces .. " pieces in a frame")
        if chosen(r) then
            if start == m.selected and presses > 0 then break end
            start = start or m.selected
        end
        m:_move(dir)
        presses = presses + 1
        draw(m)
    end
    local lost = {}
    for i, r in ipairs(m.rows) do if not seen[i] then lost[#lost + 1] = tostring(r.label) end end
    m:_closed()
    T.equal(table.concat(lost, " / "), "", what .. ": never seen")
    return presses
end
local function both(m, what)
    read(m, 1, what .. ", down")
    read(m, -1, what .. ", up")
end

local LONG = "a value with a good number of letters in it, as a tenant writes them when something does not work at home"
local function lines(n, text) local out = {} for i = 1, n do out[i] = UI.info("Line " .. i, text or (i .. " 250 000 $")) end return out end

T.test("a page of plain lines only: all of them can be read", function()
    both(UI.menu("Transactions", lines(12, "- 12 250 000 $ at Ocean Drive Penthouse")), "12 lines")
    both(UI.menu("Long", lines(9, LONG)), "9 long lines")
    both(UI.menu("Short", lines(3)), "3 lines")
end)

T.test("plain lines before, between and after what can be chosen", function()
    for _, where in ipairs({ { 0, 14, 0 }, { 11, 1, 0 }, { 0, 2, 13 }, { 9, 9, 9 }, { 1, 1, 1 } }) do
        local rows = {}
        local function some(n, tag) for i = 1, n do rows[#rows + 1] = UI.info(tag .. " " .. i, i % 3 == 0 and LONG or "Good (72 / 100)") end end
        some(where[1], "Before")
        rows[#rows + 1] = UI.action("First thing to do", function() end)
        some(where[2], "Between")
        rows[#rows + 1] = UI.action("Second thing to do", function() end)
        some(where[3], "After")
        both(UI.menu("Page", rows, { footer = "A line of help at the foot of the page." }), table.concat(where, "-"))
    end
end)

T.test("a list of things to choose goes one by one, as before ; a jump of a page moves by a page", function()
    local rows = {}
    for i = 1, 30 do rows[i] = UI.action("Home number " .. i, function() end) end
    local m = UI.menu("Homes", rows)
    m:_opened()
    draw(m)
    for i = 2, 30 do
        m:_move(1)
        T.equal(m.selected, i)
        if i % 3 == 0 then draw(m) end
    end
    draw(m)
    m:_move(1)
    T.equal(m.selected, 1)
    draw(m)
    for _ = 1, 10 do m:_move(1) end
    T.equal(m.selected, 11)
    m:_closed()
end)

T.test("Enter on a line that is only read does nothing", function()
    local done = 0
    local rows = lines(12, LONG)
    table.insert(rows, 1, UI.action("Do it", function() done += 1 end))
    local m = UI.menu("Page", rows)
    m:_opened()
    draw(m)
    m:_move(1)
    T.truthy(not chosen(m.rows[m.selected]), "it stops on the way")
    m:_activate(m.rows[m.selected])
    m:_change(m.rows[m.selected], 1)
    T.equal(done, 0)
    m:_closed()
end)

-- The whole menu, for the richest player there can be: 24 homes with the longest names and sums, some let, twelve garages, a hundred cars.
local Menu = require("vcl_menu")
local NAME = "Ocean Drive Penthouse West %02d"        -- (28 letters, the most a home may have)
local function garages()
    local places, cars = {}, {}
    for i = 1, 14 do
        local own = i <= 12
        places[i] = { id = "pk_at_m" .. i, name = "Bayside Tower Residence Parking", own = own, kind = i % 2 == 0 and "private" or "residential", outdoor = i == 3,
            mine = own and (i == 1 and 40 or 12) or 0, used = 0, total = 40, bays = 1, let = i == 2 and { { t = 1, n = 7, id = "remote.1", name = string.format(NAME, 1) } } or {},
            homes = { "remote." .. i }, home = "remote." .. i, included = 2, by = {} }
    end
    for n = 1, 100 do
        local p = places[n <= 34 and 1 or (n - 35) // 6 + 2]
        p.used += 1
        cars[n] = { uid = n, place = p.id, spot = p.used, plate = "WM88 WWM" }
        p.by[p.used] = { t = n % 9 == 0 and "workshop" or "car" }
    end
    local g = { d = {}, live = { [1] = { lack = { 1, 2, 3 } } } }
    local function place(id) for _, p in places do if p.id == id then return p end end return nil end
    function g:able() return true end
    function g:ready() return true end
    function g:places() return places end
    function g:cars(id) local out = {} for _, c in cars do if id == nil or c.place == id then out[#out + 1] = c end end return out end
    function g:car(uid) return cars[uid] end
    function g:stranded() return { cars[1], cars[2] } end
    function g:spot(c) return place(c.place).by[c.spot] end
    function g:has() return false end
    function g:price(_, what) return what == "garage" and 1250000 or 185000 end
    function g:status(uid) return uid % 5 == 0 and "out" or uid % 7 == 0 and "unavailable" or "parked", uid % 5 == 0 and "Out, last seen near Little Haiti" or "On its place" end
    function g:station() return true end
    function g:targets() local out = {} for i, p in places do if i > 1 and p.own then out[#out + 1] = { place = p.id, name = p.name, n = 12 } end end return out end
    function g:before_sale() return { cars = { 1, 2, 3 }, all = true } end
    function g:goes_with() return nil end
    function g:colors() local out = {} for i = 1, 40 do out[i] = { name = "Metallic Midnight Blue " .. i, part = i } end return out end
    function g:rims() local out = {} for i = 1, 40 do out[i] = { name = "Sport rims with a long name " .. i, part = i } end return out end
    return g
end

local made
local function richest()
    if made then return made end
    local w = require("vcl_life_world").world({ homes = 24, money = 1999999999 })
    for i, h in ipairs(w.homes) do h.name = string.format(NAME, i) end
    w.start()
    w.run(0.5)
    w.thing("remote.1", "mint_sink_01", -2, 5)
    for i = 1, 20 do w.buy("remote." .. i) end
    w.let("remote.1")
    w.incident("remote.1", "tap")
    w.wish("remote.1", "paint")
    w.garages = garages()
    made = w
    return w
end

local function build(w, ui)
    local UI = ui or UI
    local names = { get = function(id) return id == "pk_at_m1" and "The Collection" or nil end, set = function() return true end }
    return Menu.build(w.core, UI, { UI.submenu("Homes at doors", UI.menu("Homes at doors", { UI.action("Create a home here", function() end) })), w.dev:row(UI) }, {
        rentals = w.rentals, letting = w.life.pages, development = w.dev, looks = w.looks, waypoint = function() end, garages = w.garages, garage_names = names,
        garage_where = function(id) return { x = 0, y = 0, z = 0, area = "Little Haiti and Port Gellhorn", home = string.format(NAME, tonumber(string.match(id, "%d+$"))) } end,
        new_story = function() end })
end
-- One page of each sort is enough: the second home, the second car read the same.
local function sort_of(label) return (string.gsub(string.gsub(string.gsub(label, "%d+", "#"), " %- .*$", ""), ":.*$", "")) end

T.test("every page of the menu of the richest player: every line can be read with the arrows, down and up", function()
    local root, pages = build(richest()), 0
    local kinds = {}
    local function visit(m, path)
        pages += 1
        read(m, 1, path .. ", down")
        if #m.rows < 24 then read(m, -1, path .. ", up") end        -- (a long list is made of the same rows)
        m:_opened()
        local subs = {}
        for _, r in m.rows do if r.kind == "submenu" and r.menu then subs[#subs + 1] = r end end
        for _, r in subs do
            local kind = path .. ">" .. sort_of(tostring(r.label))
            kinds[kind] = (kinds[kind] or 0) + 1
            if kinds[kind] == 1 then visit(r.menu, path .. " > " .. sort_of(tostring(r.label))) end
        end
    end
    visit(root, "VCL")
    T.truthy(pages > 30, "pages read: " .. pages)
end)

T.test("the same pages: no word cut", function()
    Check.at(1280, 720)
    local kinds = {}
    local out, pages = Check.side(build(richest()), function(label)
        local kind = sort_of(tostring(label))
        kinds[kind] = (kinds[kind] or 0) + 1
        return kinds[kind] > 2
    end)
    T.truthy(pages > 40, "pages read: " .. pages)
    local cut = {}
    for _, l in out do
        -- (lines out of sight are reached with the arrows: the test above ; "Property" is the owner's word for the home of a garage)
        if not string.find(l, "lines are shown", 1, true) and not string.find(l, "says 'Property': Property", 1, true) then cut[#cut + 1] = l end
    end
    Check.report(cut, "side menu")
end)

T.test("the same pages in the app: no word cut", function()
    Check.at(1280, 720)
    local w, kinds = richest(), {}
    local out, pages = Check.app(function(ui) return build(w, ui) end, function(label)
        local kind = sort_of(tostring(label))
        kinds[kind] = (kinds[kind] or 0) + 1
        return kinds[kind] > 2
    end)
    T.truthy(pages > 20, "pages read: " .. pages)
    local cut = {}
    for _, l in out do if not string.find(l, "says 'Property': Property", 1, true) then cut[#cut + 1] = l end end
    Check.report(cut, "app")
end)

T.test("the question before a sale, with all there is to say: every word is on the glass of the app, within a frame", function()
    local w = richest()
    local _, _, s = Check.app(function(ui) return build(w, ui) end, function() return true end, 1)
    local body = string.format(NAME, 1) .. "\nSell for 12 250 000 $.\nThe furniture goes with the home.\nThe works under way (1 234 567 $) are lost with the sale. "
        .. "Cancel them first to get a part back.\nIts 12 parking places go with the home.\nIts Private Lift goes with the home, and is not paid back."
        .. "\nBuckMe has room for 1 200 000 $: the rest waits for you in this menu."
    s.ask = { title = "Sell this home?", body = body, fn = function() end, sel = 2, t = 1 }
    local all = {}
    for _, p in s:layout(690, 1206) do if p[1] == "text" then all[#all + 1] = p[2] end end
    local text = table.concat(all, " ")
    T.truthy(string.find(text, "the rest waits for you in this menu.", 1, true), "the last words: " .. text)
    T.truthy(s.cost <= 345, s.cost .. " pieces in a frame")
end)
