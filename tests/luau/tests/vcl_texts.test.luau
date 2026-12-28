-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Every page as the player reads it: nothing cut, nothing the game cannot draw, nothing meant for a developer.
local T = require("vise_test")
local Check = require("vcl_text_check")
local Guide = require("vcl_guide")
local Menu = require("vcl_menu")
local World = require("vcl_life_world").world

local function guide(key)
    return Guide.new({ key = key or "M", prefs = { get = function() return "+w" end, set = function() return true end }, look = function() end,
        busy = function() return false end, say = function() end })
end
local function extra(ui)
    return { ui.submenu("Homes at doors", ui.menu("Homes at doors", {})), ui.action("Furnishing", function() end) }
end

-- A player with a rented home, a repair waiting, a wish, a free home, another for sale.
local made
local function life()
    if made then return made end
    local w = World({ homes = 3 })
    w.thing("remote.1", "mint_sink_01", -2, 5)
    w.buy("remote.1")
    w.buy("remote.2")
    w.let("remote.1")
    w.incident("remote.1", "tap")
    w.wish("remote.1", "paint")
    made = w
    return w
end

-- (the key M or O changes no width: each is read on one of the screens at least)
for i, size in ipairs(Check.SCREENS) do
    local key = i == 2 and "O" or "M"
    local on = ", key " .. key .. ", " .. size[1] .. "x" .. size[2]
    T.test("the Guide on the side menu" .. on, function()
        Check.at(size[1], size[2])
        local w = life()
        T.wait(0.05)
        local more = extra(Check.UI)
        more[3] = w.dev:row(Check.UI)
        local menu = Menu.build(w.core, Check.UI, more, { guide = guide(key), rentals = w.rentals, letting = w.life.pages, development = w.dev, looks = w.looks, waypoint = function() end })
        local out, pages = Check.side(menu)
        T.truthy(pages > 25, "pages read: " .. pages)
        Check.report(out, "side menu")
    end)
    T.test("the Guide in the app" .. on, function()
        Check.at(size[1], size[2])
        local w = life()
        T.wait(0.05)
        local out, pages = Check.app(function(ui)
            local more = extra(ui)
            more[3] = w.dev:row(ui)
            return Menu.build(w.core, ui, more, { guide = guide(key), rentals = w.rentals, letting = w.life.pages, development = w.dev, looks = w.looks, waypoint = function() end })
        end)
        T.truthy(pages > 25, "pages read: " .. pages)
        Check.report(out, "app")
    end)
end
