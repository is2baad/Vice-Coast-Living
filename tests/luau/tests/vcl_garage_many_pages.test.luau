-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL garages, a hundred cars and more: every page of the garages is made within one tick, also in a parking that is full.
-- (Seen in game on 30 Dec 2026: the page of a parking with nine cars was more than VISE lets a call take, and VCL stopped.)
local T = require("vise_test")
local G = require("vcl_garage")
local Play = require("vcl_garage_game")
local Page = require("vcl_garage_pages")

-- Seven parkings of 20 places, all his ; 139 cars: `astray` of them in a garage that is gone, the others on its first places. The save is not what is tried.
local function full(astray)
    local g = Play.game({ parkings = true, catalog = {} }) g.start()
    for k = 1, 7 do g.park_under({ n = 20, id = "pk_" .. k, y = k * 40 }) end
    g.own("suburban") g.run(1)
    local d = g.garage.d
    for k = 1, 7 do
        local own = {} for n = 1, 20 do own[n] = g.suburban end
        if not d.garages["pk_" .. k] then d.garages["pk_" .. k] = { places = 0, own = own } else d.garages["pk_" .. k].own = own end
    end
    for i = 1, 139 do
        local gone, at = i <= astray, i - astray - 1
        d.cars[i] = { uid = i, place = gone and "gone" or "pk_" .. at // 20 + 1, spot = gone and i or at % 20 + 1, at = "i", model = Play.SEDAN, plate = "VCL" .. i, size = "205.500.150", block = 1, items = "", rev = 1 }
    end
    g.garage._put = function() return true end
    return g
end
-- Half of what a call may take is burnt first: the other half must be enough.
local function half() T.wait(1) for _ = 1, 60000 do end end


local names = {}
local UI = { info = function(l, v) return { label = l, value = v } end, action = function(l, f) return { label = l, fn = f } end,
    submenu = function(l, m) return { label = l, menu = m } end, confirm = function() end, notify = function() end }
local function ctx(g)
    g.garage.names = { get = function(id) return names[id] end, set = function(id, v) names[id] = v return true end }
    return { UI = UI, tag = function(r) return r end, lazy = function(_, t, f) return { title = t, fill = f } end, money = function(n) return n .. " $" end,
        balance = function() return 1000000 end, done = function() end, where = function() return nil end, waypoint = function() end, names = g.garage.names }
end
local function made(what, fill)
    half()
    local rows = fill()
    T.truthy(type(rows) == "table" and #rows > 0, what .. " has rows")
    return rows
end

T.test("139 cars: the list of the garages, the page of a full parking, that of a car, and each page of the car", function()
    local g = full(19)
    local c = ctx(g)
    local rows, seen = made("My Garages", function() return Page.rows(c, g.garage) end), 0
    for _, r in ipairs(rows) do
        if r.menu then
            local inside = made(r.label, r.menu.fill)
            for _, q in ipairs(inside) do
                if q.menu and seen < 4 then
                    seen = seen + 1
                    for _, x in ipairs(made(q.label, q.menu.fill)) do if x.menu then made(q.label .. " > " .. x.label, x.menu.fill) end end
                end
            end
        end
    end
    T.truthy(seen == 4, "pages of cars")
end)

T.test("139 cars: what the page of a home says of its parking", function()
    local g = full(0)
    local c = ctx(g)
    half() T.truthy(Page.open_row(c, g.garage, g.suburban))
    half() Page.facts(c, g.garage, g.suburban)
    half() T.truthy(Page.empty_row(c, g.garage, g.suburban))
end)

T.test("two cars of the same name are told apart by their plates, a car alone of its name is not", function()
    local g = full(137)
    local c = ctx(g)
    names["car|" .. Play.SEDAN .. "|VCL139"] = "The old one"
    local labels = {}
    for _, r in ipairs(Page.rows(c, g.garage)) do
        if r.menu and r.badge then for _, q in ipairs(r.menu.fill()) do if string.find(q.label, "^Place %d+: ") then labels[#labels + 1] = q.label end end end
    end
    T.truthy(#labels == 2 and labels[1] == "Place 1: Vapid Stanier G2" and labels[2] == "Place 2: The old one", table.concat(labels, " / "))
    names = {}
    c = ctx(g)
    labels = {}
    for _, r in ipairs(Page.rows(c, g.garage)) do
        if r.menu and r.badge then for _, q in ipairs(r.menu.fill()) do if string.find(q.label, "^Place %d+: ") then labels[#labels + 1] = q.label end end end
    end
    T.truthy(labels[1] == "Place 1: Vapid Stanier G2 (VCL138)" and labels[2] == "Place 2: Vapid Stanier G2 (VCL139)", table.concat(labels, " / "))
end)
