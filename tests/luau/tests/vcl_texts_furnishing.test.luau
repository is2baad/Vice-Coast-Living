-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The furnishing side as the player reads it: see vcl_texts.test.luau.
local T = require("vise_test")
local Check = require("vcl_text_check")
local Fake = require("vcl_fake_world")
local HOME = { id = "flat", name = "Downstairs flat", frame = { x = 100, y = 100, z = 50, heading = 0 },
    interior = { { x = 100, y = 100, hx = 5, hy = 4, zmin = 49.8, zmax = 52.8 } } }
-- The furnishing side as the game runs it, with the real library: menus asked to open are kept instead.
local function furnish()
    local s = { notes = {}, kept = {}, opened = {}, data = {} }
    s.w = Fake.new({ floor = 50, delay = 0.1 })
    s.w.player = { x = 100, y = 98, z = 50 }
    local UI = setmetatable({}, { __index = Check.UI })
    function UI.menu(...)
        local m = Check.UI.menu(...)
        m.open = function() s.opened[#s.opened + 1] = m return m end
        return m
    end
    function UI.notify(t) s.notes[#s.notes + 1] = t end
    function UI.confirm(title, body, fn) s.asked = { title, body } fn(true) end
    function UI.close_all() end
    function UI.busy() return false end
    function UI.hud() return { remove = function() end } end
    s.UI = UI
    local slots, walls = { {}, {} }, {}
    local function slot(key) return { load = function() return 1, s.data[key] end, save = function(_, text) s.data[key] = text return true end } end
    for a = 1, 2 do for i = 1, 2 do slots[a][i] = slot(a .. ":" .. i) end end
    s.app = require("vcl_interiors_app").start({
        core = { ready = true, index = { flat = HOME }, owns = function() return true end, can_change = function() return true end, can_enter = function() return true end },
        catalog = { HOME }, UI = UI, data = require("vcl_furniture_data"), log = function() end,
        ports = { props = function() return s.w.port end, interior_slots = function() return slots end,
            prefs = function() return { get = function(k) return s.kept[k] end, set = function(k, v) s.kept[k] = v end } end,
            exchange = function() return { read = function() return s.box end, write = function(v) s.box = v return true end } end },
        input = { is_down = function() return false end, pad_is_down = function() return false end } })
    function s.run(n) for i = 1, n do s.w.advance(0.05) s.app.tick(0.05) if i % 20 == 0 then T.wait(0.05) end end end
    s.run(20)
    return s
end

for _, size in ipairs(Check.SCREENS) do
T.test("Furnishing on the side menu: every page but the catalog, " .. size[1] .. "x" .. size[2], function()
    Check.at(size[1], size[2])
    T.wait(0.1)
    local s = furnish()
    local int = s.app.interiors
    for i, m in ipairs({ "prop_am_sofa_07a_3s", "prop_am_bed_double_01a", "prop_am_sofa_07a_3s" }) do int:add("flat", m, 98 + i, 100, 50, 0, 0) end
    s.run(20)
    s.app.open("test")
    local menu = s.opened[#s.opened]
    local out, pages = Check.side(menu, function(label) return label == "Catalog" end)
    T.truthy(pages > 10, "pages read: " .. pages)
    Check.report(out, "Furnishing")
end)
end

T.test("the catalog: the first pages of each category", function()
    Check.at(1920, 1080)
    T.wait(0.1)
    local s = furnish()
    s.app.open_page("catalog", "test")
    local out, pages = Check.side(s.opened[#s.opened], nil, 90)
    T.truthy(pages > 30, "pages read: " .. pages)
    Check.report(out, "Catalog")
end)

T.test("edit mode in an empty home says how to begin, with the player's own key", function()
    local FM = require("vcl_furniture_menu")
    local d = { count = 0, locked = true }
    T.equal(FM.direct_panel(d, "Flat", "keys", { catalog = "V" }).name, "Empty home. V: catalog")
    d.count = 2
    T.equal(FM.direct_panel(d, "Flat", "keys", {}).name, "Point at a piece")
    T.equal(FM.direct_panel({ count = 0 }, "Flat", "pad", {}).name, "Empty home. LT + Y: catalog")
end)

-- Every state of the furnishing card: { state, card, the keys that must be among those shown }.
local function cards(K, device)
    local FM = require("vcl_furniture_menu")
    local Placement = require("vcl_placement")
    local out = {}
    local function add(name, card, must) out[#out + 1] = { name = name, card = card, must = must } end
    local LONG = "2d poster movie contemporary 01"
    local function placing(o)
        local s = { name = LONG, mode = "aim", mode_text = "Aim", grid = false, heading = 247.5, lift = 0.35, step = 0.1, turn = 15, magnet = true, snapped = true,
            ghost = false, colours = 4, with = 0 }
        for k, v in pairs(o) do s[k] = v end
        return FM.panel(s, "The Borough - Apartment 1", device, K)
    end
    add("new", placing({}), { "Place", "Cancel", "Turn 15°", "Colour", "Height", "Snap off", "Options" })
    add("new, one colour", placing({ colours = 1, magnet = false }), { "Place", "Cancel", "Snap on", "Face the room", "Options" })
    add("height", placing({ lifting = true }), { "Look up or down: height", "Place", "Step 10 cm" })
    add("carried", placing({ carry = true, editing = true, with = 7 }), { "Put down", "Put back", "Turn 15°", "Height" })
    add("precise", placing({ mode = "precise", mode_text = "Precise", grid = true }), { "Place", "Cancel", "Move 10 cm", "Turn 15°", "Options" })
    for _, m in ipairs({ LONG .. " removed. Ctrl+Z puts it back.", "Undone: " .. LONG .. " moved with 12 pieces.  50 more.",
        "Placed. The save has room for few more pieces: 95 % used.", "Placed. This home holds 400 pieces at most: 399 are there.",
        "Point at a piece first: you get another one like it.", "This piece is still appearing. Try again in a moment.",
        "Outside your home: bring it closer. The piece went back to its place.",
        "Too high, above the ceiling: lower it.", "The same piece is already here: shift it a little.", "In the way of a door. You can still place it.", "Touches another piece. You can still place it.",
        "What comes with it would be outside." }) do add("message", placing({ message = m, outside = true }), { "Place" }) end
    local function editing(o)
        local d = { count = 123, most = 400, used = 85, locked = true, fly = true, turn = 15, step = 0.1, can_undo = true, can_redo = true, last = true }
        for k, v in pairs(o) do d[k] = v end
        return FM.direct_panel(d, "The Borough - Apartment 1", device, K)
    end
    local aim, sel = { name = LONG, distance = 12.3 }, { name = LONG }
    add("edit, empty", editing({ count = 0, last = false, can_undo = false }), { "Catalog", "Menu", "Close" })
    add("edit, nothing", editing({}), { "Catalog", "Undo", "Menu", "Close" })
    add("edit, pointed", editing({ aim = aim }), { "Carry", "Carry with its chairs", "Remove", "Another one", "Catalog" })
    add("edit, selected", editing({ selected = sel, hot = "x" }), { "Turn 15°", "Nudge 10 cm", "Remove", "Another one", "Catalog" })
    add("edit, both", editing({ selected = sel, aim = aim }), { "Carry", "Turn 15°", "Remove", "Another one", "Catalog" })
    add("edit, walking", editing({ locked = false, aim = aim }), { "Carry", "Remove", "Another one", "Catalog", "Menu", "Close" })
    return out
end

T.test("the card and the keys of furnishing: nothing cut, the useful keys always there, on the three screens, keys and pads", function()
    local Hud, Draw = require("vcl_hud"), require("ui_kit_draw")
    local K = { cancel = "Backspace", height = "Shift", another = "B", catalog = "C", options = "G", delete = "Del" }
    for _, size in ipairs(Check.SCREENS) do
        Check.at(size[1], size[2])
        for _, device in ipairs({ "keys", "pad", "ps" }) do
            if device == "ps" then K.ps = "ps" else K.ps = nil end
            for _, c in ipairs(cards(K, device == "ps" and "pad" or device)) do
                T.wait(0.05)
                local where = size[1] .. " " .. device .. " " .. c.name
                local n, d = 0, setmetatable({}, { __index = Draw })
                function d.count() return n end
                function d.rect() n = n + 1 end
                function d.shape() n = n + 1 end
                function d.set_alpha() end
                local shown, low, right = {}, 0, 0
                function d.text(text, x, y, o)
                    n = n + #(string.gsub(string.gsub(text, "%s", ""), "[\128-\191]", ""))
                    local w = Draw.measure(text, o.size, o.face, o.tracking)
                    if o.max_width and text ~= string.upper(c.card.name) then       -- (a long name is the game's own)
                        T.truthy(w <= o.max_width + 0.5 or string.find(c.card.name, text, 1, true) or text == c.card.stats[2][2],
                            where .. ": cut (" .. math.floor(w) .. " for " .. math.floor(o.max_width) .. "): " .. text)
                    end
                    if o.wrap then
                        T.truthy(Check.lines(text, o.wrap, o.size, o.face) <= 2, where .. ": more than two lines: " .. text)
                    elseif not o.max_width then
                        shown[text] = true
                        right = math.max(right, x + w)
                        T.truthy(x >= 0 and right <= Draw.width(), where .. ": off the screen: " .. text)
                    end
                end
                for _ = 1, 3 do Hud.tick(0.1) end
                Hud.draw(d, c.card)
                T.truthy(n <= Hud.BUDGET + 2, where .. ": " .. n .. " pieces")
                for _, key in ipairs(c.must) do T.truthy(shown[key], where .. ": the key is left out: " .. key .. " (" .. n .. ")") end
            end
        end
    end
end)
