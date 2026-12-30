-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL Interiors as the game runs it: menu, keys, editor, save, sale. Fake game world, fake menu library,
-- the real furniture data.
-- The strings below are the player-facing texts, checked as displayed.
local T = require("vise_test")
local App = require("vcl_interiors_app")
local Data = require("vcl_furniture_data")
local Fake = require("vcl_fake_world")

local PROPS = {
    { id = "flat", name = "Downstairs flat", frame = { x = 100, y = 100, z = 50, heading = 0 },
        interior = { { x = 100, y = 100, hx = 5, hy = 4, zmin = 49.8, zmax = 52.8 } },
        exterior = { { x = 100, y = 110, hx = 5, hy = 4, zmin = 49.8, zmax = 54 } } },        -- its terrace
    { id = "upstairs", name = "Upstairs flat", frame = { x = 100, y = 100, z = 53.4, heading = 0 },
        interior = { { x = 100, y = 100, hx = 5, hy = 4, zmin = 53.2, zmax = 56.2 } } },
    { id = "bare", name = "Property without zone" },
}

local function setup()
    local s = { owned = { flat = true }, logs = {}, notes = {}, data = {}, gen = 0, prefs = {}, keys = {}, pad = {}, stack = {}, closed = 0 }
    s.w = Fake.new({ floor = 50, delay = 0.1 })
    s.w.player = { x = 100, y = 98, z = 50 }
    local index = {}
    for _, e in ipairs(PROPS) do index[e.id] = e end
    s.core = { ready = true, index = index, owns = function(_, id) return s.owned[id] == true end,
        can_change = function(_, id) return s.owned[id] == true end, can_enter = function(_, id) return s.owned[id] == true end }
    local UI = {}
    local function row(kind) return function(label, a, b, c)
        local r = { kind = kind, label = label }
        if kind == "info" then r.text = a
        elseif kind == "action" then r.fn = a r.detail = b and b.detail
        elseif kind == "toggle" then r.value = a r.fn = b
        elseif kind == "choice" then r.options = a r.index = b r.fn = c
        elseif kind == "submenu" then r.menu = a end
        return r
    end end
    UI.info, UI.action, UI.toggle, UI.choice, UI.submenu = row("info"), row("action"), row("toggle"), row("choice"), row("submenu")
    function UI.menu(title, rows, opts)
        local m = { title = title, rows = rows or {}, on_open = opts and opts.on_open }
        function m.set_rows(self, list) self.rows = list end
        function m.open(self)
            if self.on_open then self.on_open(self) end
            s.stack[#s.stack + 1] = self
            return self
        end
        return m
    end
    function UI.confirm(title, body, fn) s.asked = { title = title, body = body } fn(s.answer ~= false) end
    function UI.notify(text) s.notes[#s.notes + 1] = text end
    function UI.close_all() s.stack = {} s.closed += 1 end
    function UI.busy() return #s.stack > 0 end
    function UI.hud(fn) s.hud = fn return { remove = function() s.hud = nil end } end
    function UI.text(text) s.drawn[#s.drawn + 1] = text return 0, 0 end
    function UI.anchor() return 40, 40 end
    UI.draw = { rect = function() end }
    s.UI = UI
    local slots = { {}, {} }
    for a = 1, 2 do
        for i = 1, 2 do
            local key = a .. ":" .. i
            slots[a][i] = { load = function() return s.gen, s.data[key] end, save = function(_, text) s.data[key] = text return true end }
        end
    end
    function s.start()
        s.app = App.start({
            core = s.core, catalog = PROPS, UI = UI, data = Data, log = function(text) s.logs[#s.logs + 1] = text end,
            ports = { architect_slots = s.wall_slots and function() return s.wall_slots end or nil,
                props = function() return s.w.port end, interior_slots = function() return slots end,
                prefs = function() return { get = function(k) return s.prefs[k] end, set = function(k, v) s.prefs[k] = v end } end,
                -- what VISE keeps on disk for the exchange with VCL Studio: a copy each way, as a JSON file gives
                exchange = function() return { read = function() return s.copy(s.box) end, write = function(v) s.box = s.copy(v) return true end } end },
            input = { is_down = function(vk) return s.keys[vk] == true end, pad_is_down = function(b) return s.pad[b] == true end,
                pad_axis = function(a) return s.pad[a] or 0 end, pad_type = function() return s.pad_kind or "xbox" end },
            typing = s.typing, trouble = function() return s.trouble end,
        })
    end
    function s.run(seconds, dt)
        dt = dt or 0.05
        for i = 1, math.floor(seconds / dt + 0.5) do
            if i % 40 == 0 then T.wait(1) end
            s.w.advance(dt)
            s.app.tick(dt)
        end
    end
    function s.top() return s.stack[#s.stack] end
    function s.copy(v)
        if type(v) ~= "table" then return v end
        local out = {}
        for k, x in pairs(v) do out[k] = s.copy(x) end
        return out
    end
    function s.pick(menu, part, kind)
        for _, r in ipairs(menu.rows) do
            if (not kind or r.kind == kind) and string.find(r.label, part, 1, true) then
                if r.kind == "submenu" then return r.menu:open() end
                return r
            end
        end
        error("no row '" .. part .. "' in " .. tostring(menu.title))
    end
    -- The first model of a catalog list: a model with several variants is a submenu, whose first variant is taken.
    function s.first(menu)
        local r = menu.rows[1]
        if r.kind == "submenu" then return r.menu:open().rows[1] end
        return r
    end
    function s.logged(part)
        for _, l in ipairs(s.logs) do
            if string.find(l, part, 1, true) then return true end
        end
        return false
    end
    function s.tap(vk)
        s.keys[vk] = true s.run(0.05)
        s.keys[vk] = nil s.run(0.05)
    end
    s.start()
    s.run(0.6)
    return s
end

T.test("only properties with a zone and a frame can be furnished, and the start is logged", function()
    T.wait(1)
    local s = setup()
    T.equal(#s.app.ids, 2)
    T.truthy(s.logged("VCL|INT|READY|properties=2|catalog_rows=" .. Data.rows))
end)

T.test("outside an owned property the menu does not open, and says why", function()
    T.wait(1)
    local s = setup()
    s.w.player = { x = 100, y = 98, z = 54 }           -- the flat above, not ours
    T.equal(s.app.open("test"), false)
    T.equal(s.notes[#s.notes], "Go into a home you own first, then open Furnishing.")
    s.w.player = { x = 300, y = 98, z = 50 }
    T.equal(s.app.open("test"), false)
    s.core.ready = false
    s.w.player = { x = 100, y = 98, z = 50 }
    T.equal(s.app.open("test"), false)
    T.truthy(s.notes[#s.notes]:find("not ready yet", 1, true) ~= nil)
end)

T.test("from the menu to a sofa standing in the room, with the keyboard, then found again after a restart", function()
    T.wait(1)
    local s = setup()
    T.equal(s.app.open("test"), true)
    local menu = s.top()
    T.equal(menu.title, "Furnishing - Downstairs flat")
    T.equal(s.pick(menu, "Pieces", "info").text, "0 / 400")
    local catalogue = s.pick(menu, "Catalog")
    T.equal(#catalogue.rows, 15)                -- the words to find by, the VCL selection, then the thirteen categories
    local living = s.pick(catalogue, "Living room")
    local sofas = s.pick(living, "Sofas")
    T.truthy(#sofas.rows > 10)
    local first = s.first(sofas)
    T.equal(first.detail:find("in game", 1, true), nil)      -- the size, not our own notes
    T.truthy(first.badge:find("^%d+x%d+x%d+$") ~= nil)            -- the size is on the row, in centimetres
    s.keys[13] = true                               -- Enter is still held from the menu
    first.fn()
    T.equal(#s.stack, 0)
    T.equal(s.app.editor:active(), true)
    s.w.aim = { x = 101, y = 101, z = 50 }
    s.run(0.5)
    T.equal(s.app.editor:active(), true)            -- the held Enter did not validate
    T.truthy(s.w.blocked > 0)                       -- punches and shots are held back while placing
    s.keys[13] = nil
    s.run(0.05)
    local h0 = s.app.editor:status().heading
    s.tap(39)                                       -- right arrow: turn
    T.truthy(s.app.editor:status().heading ~= h0)
    s.tap(85)                                       -- U: raise (the up arrow now asks for another variant)
    T.near(s.app.editor:status().lift, 0.1, 1e-9)
    s.tap(74)                                       -- J: lower (the letter cluster works in both modes)
    T.near(s.app.editor:status().lift, 0, 1e-9)
    s.tap(85)                                       -- U: raise again
    local h1 = s.app.editor:status().heading
    s.tap(72) s.tap(75) s.tap(75)                   -- H then K twice: one step to the right in all
    T.truthy(s.app.editor:status().heading ~= h1)
    s.drawn = {}
    s.hud(0.05)
    -- capitals are drawn without their accent: the game's font has no accented capitals (seen in game, 23 Dec 2026)
    T.equal(s.drawn[1], "FURNISHING - DOWNSTAIRS FLAT")
    T.equal(App.plain_caps("Écran à accoudoirs"), "Ecran à accoudoirs")
    T.truthy(table.concat(s.drawn, "\n"):find("LMB: place", 1, true) ~= nil)
    s.tap(13)                                       -- Enter: validate
    T.equal(s.app.editor:active(), false)
    T.equal(s.app.note(), "Placed. B: another one. C: catalog.")
    s.run(0.6)
    T.equal(s.w.count(), 1)
    T.equal(s.app.interiors:count("flat"), 1)
    T.equal(#s.app.catalog:recents(), 1)
    local model = s.app.catalog:recents()[1]
    -- restart: the script unloads (objects removed), then starts again and reads the save
    s.app.unload()
    T.equal(s.w.count(), 0)
    T.equal(s.hud, nil)
    s.start()
    s.run(1.5)
    T.equal(s.w.count(model), 1)
    T.equal(s.app.interiors:count("flat"), 1)
    T.equal(s.app.catalog:recents()[1], model)
end)

T.test("my furniture: move, duplicate, collision, favourite, delete, then undo from the menu", function()
    T.wait(1)
    local s = setup()
    local uid = s.app.interiors:add("flat", "prop_am_chair_arm_04a", 101, 101, 50, 0)
    s.run(0.6)
    s.app.open("test")
    local mine = s.pick(s.top(), "My furniture")
    T.equal(#mine.rows, 1)
    local item = s.pick(mine, "1. Chair")
    s.pick(item, "Favourite").fn(true)
    T.truthy(s.app.catalog:is_favorite("prop_am_chair_arm_04a"))
    s.pick(item, "Solid").fn(false)
    T.equal(s.app.interiors:get("flat", uid).ghost, true)
    s.pick(item, "Move").fn()
    T.equal(s.app.editor:active(), true)
    T.equal(s.app.editor:status().editing, true)
    s.tap(8)                                        -- Backspace: cancel
    T.equal(s.app.editor:active(), false)
    -- duplicate: the copy is taken in hand as soon as its object stands
    s.pick(item, "Duplicate").fn()
    T.equal(s.app.interiors:count("flat"), 2)
    s.run(1)
    T.equal(s.app.editor:active(), true)
    s.tap(13)
    s.run(0.3)
    T.equal(s.w.count(), 2)
    -- delete the first one, then undo
    s.pick(item, "Delete").fn()
    s.run(0.3)
    T.equal(s.app.interiors:count("flat"), 1)
    T.equal(s.top().title, "Furnishing - Downstairs flat")       -- the menu came back, up to date
    T.truthy(s.pick(s.top(), "Undo").detail:find("removed.", 1, true) ~= nil)
    s.pick(s.top(), "Undo").fn()
    T.truthy(s.notes[#s.notes]:find("^Undone: .+ removed%.") ~= nil)
    s.run(0.6)
    T.equal(s.app.interiors:count("flat"), 2)
    T.equal(s.w.count(), 2)
    local favs = s.pick(s.top(), "Favourites")
    T.equal(#favs.rows, 1)
end)

T.test("placement options (G key): variant, steps, report a broken model", function()
    T.wait(1)
    local s = setup()
    s.app.open("test")
    local chairs = s.pick(s.pick(s.pick(s.top(), "Catalog"), "Living room"), "Armchairs")
    local row
    for _, r in ipairs(chairs.rows) do
        if r.kind == "submenu" then row = r break end
    end
    T.truthy(row ~= nil)
    -- A model with several variants is a submenu: one row per variant, each one starts the placement.
    T.equal(row.kind, "submenu")
    local variants = row.menu:open()
    T.equal(#variants.rows, tonumber(row.label:match("%((%d+)%)$")))
    T.truthy(variants.rows[1].label:find("Colour ", 1, true) ~= nil)
    variants.rows[1].fn()
    s.w.aim = { x = 101, y = 101, z = 50 }
    s.run(0.4)
    local before = s.app.editor:status().model
    s.tap(71)                                       -- G: options
    T.equal(s.top().title, "Placement options")
    s.pick(s.top(), "Next colour").fn()
    T.equal(#s.stack, 0)
    s.run(0.4)
    T.truthy(s.app.editor:status().model ~= before)
    T.equal(s.w.count(), 1)                         -- the first preview is gone, only the new one stands
    s.tap(71)
    s.pick(s.top(), "Move step: 10 cm").fn()
    s.run(0.1)
    T.truthy(s.pick(s.top(), "Move step: 50 cm", "action") ~= nil)
    local model = s.app.editor:status().model
    s.pick(s.top(), "Hide this piece").fn()
    T.equal(s.app.editor:active(), false)
    s.run(0.3)
    T.equal(s.w.count(), 0)
    T.truthy(s.app.catalog:excluded(s.app.catalog:def(model).models[1]))
end)

T.test("gamepad: the same loop with the cross and A", function()
    T.wait(1)
    local s = setup()
    s.app.open("test")
    s.first(s.pick(s.pick(s.pick(s.top(), "Catalog"), "Bedroom"), "Beds")).fn()
    s.w.aim = { x = 101, y = 101, z = 50 }
    s.run(0.4)
    s.pad.DPAD_LEFT = true s.run(0.05) s.pad.DPAD_LEFT = nil s.run(0.05)
    s.drawn = {}
    s.hud(0.05)
    T.truthy(table.concat(s.drawn, "\n"):find("A: place", 1, true) ~= nil)
    s.pad.A = true s.run(0.05) s.pad.A = nil s.run(0.05)
    T.equal(s.app.editor:active(), false)
    T.equal(s.app.interiors:count("flat"), 1)
end)

T.test("selling a property removes its furniture, tells the player, and leaves the other property alone", function()
    T.wait(1)
    local s = setup()
    s.owned.upstairs = true
    s.app.interiors:add("flat", "prop_am_bbq_01a", 101, 101, 50, 0)
    s.app.interiors:add("flat", "prop_am_bbq_01a", 102, 101, 50, 0)
    s.app.interiors:add("upstairs", "prop_am_bbq_01a", 101, 101, 53.4, 0)
    s.run(1)
    T.equal(s.w.count(), 3)
    s.app.on_result({ kind = "buy", id = "flat", ok = true })
    T.equal(s.app.interiors:count("flat"), 2)
    s.app.on_result({ kind = "sell", id = "flat", ok = false })
    T.equal(s.app.interiors:count("flat"), 2)
    s.owned.flat = false
    s.app.on_result({ kind = "sell", id = "flat", ok = true })
    T.equal(s.notes[#s.notes], "Downstairs flat: its furniture went with the sale.")
    s.run(1)
    T.equal(s.w.count(), 1)
    T.equal(s.app.interiors:count("upstairs"), 1)
    -- bought again later: it starts empty
    s.owned.flat = true
    s.run(1)
    T.equal(s.app.interiors:count("flat"), 0)
    T.equal(s.w.count(), 1)
end)

T.test("settings: steps and grid are kept; remove everything asks first and can be undone", function()
    T.wait(1)
    local s = setup()
    for i = 1, 3 do s.app.interiors:add("flat", "prop_am_bbq_01a", 100 + i, 101, 50, 0) end
    s.run(1)
    s.app.open("test")
    local set = s.pick(s.top(), "Settings")
    s.pick(set, "Move step").fn("50 cm", 4)
    s.pick(set, "Grid").fn(true)
    T.equal(s.prefs.step, 4) T.equal(s.prefs.grid, true)
    s.answer = false
    s.pick(set, "Remove everything").fn()
    T.equal(s.app.interiors:count("flat"), 3)
    s.answer = true
    s.pick(set, "Remove everything").fn()
    T.equal(s.asked.title, "Remove all the furniture?")
    T.equal(s.app.interiors:count("flat"), 0)
    s.run(0.5)
    T.equal(s.w.count(), 0)
    s.pick(s.top(), "Undo").fn()
    s.run(1.5)
    T.equal(s.w.count(), 3)
end)

T.test("the survey row logs where the player stands and in which property", function()
    T.wait(1)
    local s = setup()
    local id = s.app.survey()
    T.equal(id, "flat")
    T.truthy(s.logged("VCL|INT|SURVEY|100.00|98.00|50.00|inside=flat"))
end)

T.test("a private outdoor area of the property can be furnished too, and nothing beyond it", function()
    T.wait(1)
    local s = setup()
    s.w.player = { x = 100, y = 110, z = 50 }          -- on the terrace
    T.equal(s.app.where(), "flat")
    T.equal(s.app.open("test"), true)
    s.first(s.pick(s.pick(s.pick(s.top(), "Catalog"), "Outdoor"), "Barbecues")).fn()
    s.w.aim = { x = 101, y = 111, z = 50 }
    s.run(0.5)
    T.equal(s.app.editor:status().outside, false)
    s.w.aim = { x = 101, y = 118, z = 50 }             -- past the end of the terrace
    s.run(0.5)
    T.equal(s.app.editor:status().outside, true)
    s.w.aim = { x = 101, y = 111, z = 50 }
    s.run(0.5)
    s.tap(13)
    T.equal(s.app.interiors:count("flat"), 1)
    s.w.player = { x = 100, y = 120, z = 50 }          -- the street
    T.equal(s.app.where(), nil)
end)

T.test("the key that closes a menu over the editor does not also cancel or validate the placement", function()
    T.wait(1)
    local s = setup()
    s.app.open("test")
    s.first(s.pick(s.pick(s.pick(s.top(), "Catalog"), "Living room"), "Sofas")).fn()
    s.w.aim = { x = 101, y = 101, z = 50 }
    s.run(0.4)
    s.tap(71)                                       -- options
    T.equal(s.top().title, "Placement options")
    s.keys[8] = true                                -- Backspace closes the menu...
    s.run(0.05)
    s.UI.close_all()
    s.run(0.2)
    T.equal(s.app.editor:active(), true)            -- ...and the placement is still there
    s.keys[8] = nil
    s.run(0.05)
    s.tap(71)
    s.keys[13] = true                               -- Enter on a row that closes the menu
    s.run(0.05)
    s.pick(s.top(), "Switch to").fn()
    s.run(0.2)
    T.equal(s.app.editor:active(), true)
    T.equal(s.app.interiors:count("flat"), 0)       -- not validated by that Enter
    s.keys[13] = nil
    s.run(0.05)
    s.tap(13)
    T.equal(s.app.interiors:count("flat"), 1)
end)

T.test("selling one property does not cancel a placement going on in another", function()
    T.wait(1)
    local s = setup()
    s.owned.upstairs = true
    s.run(0.6)
    s.app.open("test")
    s.first(s.pick(s.pick(s.pick(s.top(), "Catalog"), "Living room"), "Sofas")).fn()
    s.run(0.3)
    s.owned.upstairs = false
    s.app.on_result({ kind = "sell", id = "upstairs", ok = true })
    T.equal(s.app.editor:active(), true)
    s.owned.flat = false
    s.app.on_result({ kind = "sell", id = "flat", ok = true })
    T.equal(s.app.editor:active(), false)
end)

T.test("furniture that cannot be written is said to the player once, not at every try", function()
    T.wait(1)
    local s = setup()
    s.app.interiors.store.save = function() return false, "save_failed" end
    s.app.interiors:add("flat", "prop_am_bbq_01a", 101, 101, 50, 0)
    local before = #s.notes
    for _ = 1, 5 do
        T.wait(1)
        s.run(6)
    end
    T.equal(#s.notes, before + 1)
    T.truthy(s.notes[#s.notes]:find("is not saving", 1, true) ~= nil)
end)

T.test("a story save loaded while an item is being moved: the move ends, that save's furniture is shown", function()
    T.wait(1)
    local s = setup()
    s.app.interiors:add("flat", "prop_am_bbq_01a", 101, 101, 50, 0)
    s.app.interiors:flush()
    s.run(1)
    local uid = s.app.interiors:list("flat")[1].uid
    T.truthy(s.app.editor:begin_edit("flat", uid))
    s.tap(39)
    s.gen = 1                                           -- the player loads another story save: no furniture there
    s.data = {}
    T.wait(1)
    s.run(3)
    T.equal(s.app.editor:active(), false)
    T.equal(s.app.interiors:count("flat"), 0)
    T.equal(s.w.count(), 0)
    T.truthy(s.logged("VCL|INT|EDIT|cancel|unknown_item"))
end)

T.test("a saved item whose model left the catalogue is still listed, shown and removable", function()
    T.wait(1)
    local s = setup()
    s.app.interiors:add("flat", "prop_gone_from_catalog_01a", 101, 101, 50, 0)
    s.run(1)
    T.equal(s.w.count("prop_gone_from_catalog_01a"), 1)
    s.app.open("test")
    local mine = s.pick(s.top(), "My furniture")
    T.truthy(mine ~= nil)
    T.equal(s.app.catalog:label("prop_gone_from_catalog_01a"), "prop_gone_from_catalog_01a")
    T.truthy(s.app.interiors:remove("flat", s.app.interiors:list("flat")[1].uid))
    s.run(0.5)
    T.equal(s.w.count(), 0)
end)

-- Mission 2: VCL Studio, compositions and lamps, through the real menu --------------------------------

local function two_pieces(s)
    local cat = s.app.catalog
    local c = cat:categories()[1]
    local list = cat:entries(c.id, cat:subs(c.id)[1].id)
    local a, b = list[1].models[1], list[2].models[1]
    T.truthy(s.app.interiors:add("flat", a, 98, 99, 50, 0))
    T.truthy(s.app.interiors:add("flat", b, 99, 99, 50, 0))
    s.run(1)
    return a, b
end

T.test("VCL Studio from the menu: export, then the edited project comes back in one undoable step", function()
    T.wait(1)
    local s = setup()
    two_pieces(s)
    T.equal(s.app.open("test"), true)
    local studio = s.pick(s.top(), "VCL Studio")
    T.equal(s.pick(studio, "Plan waiting", "info").text, "None. In the Studio: Send to the game")
    s.pick(studio, "Export this home").fn()
    T.truthy(s.notes[#s.notes]:find("Home exported.", 1, true) ~= nil)
    T.truthy(s.logged("VCL|INT|STUDIO|export|flat|2"))
    local p = s.box.outbox.flat
    T.equal(#p.items, 2) T.equal(#p.zones, 2)
    T.equal(p.zones[2].kind, "exterior")
    -- what the editor would hand back: one piece moved, one added outside, one added on the terrace
    p.items[1][2] = p.items[1][2] + 1
    p.items[3] = { 1, 40, 0, 0, 0, 0 }
    p.items[4] = { 2, 0, 10, 0, 90, 2 }
    s.box.inbox = { flat = p }
    s.app.open("test")
    studio = s.pick(s.top(), "VCL Studio")
    T.equal(s.pick(studio, "Plan waiting", "info").text, "4 pieces")
    s.pick(studio, "replace").fn()
    T.equal(s.asked.title, "Replace the furniture?")
    T.truthy(s.asked.body:find("2 here now, 4 in the plan", 1, true) ~= nil, s.asked.body)
    T.truthy(s.notes[#s.notes]:find("Plan imported: 3 pieces, 1 left out", 1, true) ~= nil)
    T.equal(s.app.interiors:count("flat"), 3)
    T.equal(s.box.inbox.flat, nil)
    s.run(1.5)
    local st = s.app.runtime:status("flat")
    T.equal(st.active, true) T.equal(st.loading, 0)        -- the objects followed
    T.truthy(s.app.interiors:undo())
    T.equal(s.app.interiors:count("flat"), 2)
end)

T.test("a Private Lift in the plan: wanted, its price told, bought or refused in words, and in the plan of the next export", function()
    T.wait(1)
    local s = setup()
    two_pieces(s)
    local shown, wanted, says, sentence, asked = nil, false, true, nil, {}
    s.app.private_lift = { shown = function() return shown, wanted end, price = function() return 1500000 end,
        plan = function(_, id, text) table.insert(asked, id .. "=" .. tostring(text)) shown, wanted = text, text ~= nil return text and "wanted" or nil end,
        buy = function() table.insert(asked, "buy") if says then wanted = false return true end return false, sentence end }
    s.app.open("test")
    s.pick(s.pick(s.top(), "VCL Studio"), "Export this home").fn()
    local p = s.box.outbox.flat
    T.equal(p.lift, nil)
    p.lift = "b1.00"
    s.box.inbox = { flat = p }
    s.app.open("test")
    s.pick(s.pick(s.top(), "VCL Studio"), "replace").fn()
    T.equal(asked[1], "flat=b1.00")
    T.truthy(s.notes[#s.notes]:find("The Private Lift is not paid yet", 1, true) ~= nil, s.notes[#s.notes])
    -- No money: said, and the row stays.
    says, sentence = false, "Not enough money in the bank."
    s.app.open("test")
    s.pick(s.pick(s.top(), "VCL Studio"), "Buy the Private Lift of the plan").fn()
    T.truthy(s.asked.body:find("1 500 000 $ from BuckMe", 1, true) ~= nil, s.asked.body)
    T.equal(s.notes[#s.notes], "Not enough money in the bank. This home keeps the lobby.")
    -- He says no: nothing is asked of the bank.
    s.answer = false
    s.app.open("test")
    s.pick(s.pick(s.top(), "VCL Studio"), "Buy the Private Lift").fn()
    T.equal(#asked, 2)
    s.answer, says = nil, true
    s.app.open("test")
    s.pick(s.pick(s.top(), "VCL Studio"), "Buy the Private Lift").fn()
    T.truthy(#asked == 3 and s.notes[#s.notes]:find("The Private Lift is yours", 1, true) ~= nil)
    s.app.open("test")
    local studio = s.pick(s.top(), "VCL Studio")
    T.equal(s.app.private_lift:price(), 1500000)
    T.equal(pcall(s.pick, studio, "Buy the Private Lift"), false)
    s.pick(studio, "Export this home").fn()
    T.equal(s.box.outbox.flat.lift, "b1.00")
    -- The furniture it judges by: from the floor of the home, in the frame of its room.
    local boxes = s.app.boxes("flat")
    T.truthy(#boxes == 2 and #boxes[1].points == 4)
end)

T.test("a plan the save has no room for is refused before the question; an undo and another colour say why too", function()
    T.wait(1)
    local s = setup()
    two_pieces(s)
    s.app.open("test")
    s.pick(s.pick(s.top(), "VCL Studio"), "Export this home").fn()
    local p = s.box.outbox.flat
    for i = 1, 60 do p.items[i] = { 1, i % 9 - 4, math.floor(i / 9) - 3, 0, 0, 0 } end
    s.box.inbox = { flat = p }
    local used = s.app.interiors:usage()
    s.app.interiors.store.capacity = function() return used + 12 end
    s.app.open("test")
    local studio = s.pick(s.top(), "VCL Studio")
    for _, way in ipairs({ "replace", "keep the furniture" }) do
        s.asked = nil
        s.pick(studio, way).fn()
        T.equal(s.asked, nil, "nothing is asked")
        T.equal(s.notes[#s.notes], "No room left in the save for this plan. Nothing was imported: remove some furniture first, here or in another home.")
        T.equal(s.app.interiors:count("flat"), 2)
        T.equal((s.app.interiors:usage()), used)
        T.truthy(s.box.inbox.flat, "the plan is still waiting")
        T.wait(1)
    end
    local Direct = require("vcl_direct")
    local uid = s.app.interiors:list("flat")[1].uid
    T.truthy(s.app.interiors:remove("flat", uid))
    s.app.interiors.store.capacity = function() return 10 end
    local ok, text = Direct.history(s.app.interiors, "flat", false, function() return "Sofa" end)
    T.equal(ok, nil) T.equal(text, "No room left in the save for this step: remove a piece first.")
    T.equal(s.app.interiors:count("flat"), 1)
end)

T.test("a project waiting for an empty home comes in without a question", function()
    T.wait(1)
    local s = setup()
    s.app.open("test")
    s.pick(s.pick(s.top(), "VCL Studio"), "Export this home").fn()
    local p = s.box.outbox.flat
    p.models, p.items = { "prop_am_sofa_01a_3s" }, { { 1, 0, 0, 0, 0, 0 } }
    s.box.inbox = { flat = p }
    s.app.open("test")
    local studio = s.pick(s.top(), "VCL Studio")
    T.equal((pcall(s.pick, studio, "Import: add")), false)
    s.asked = nil
    s.pick(studio, "Import it here").fn()
    T.equal(s.asked, nil)
    T.equal(s.app.interiors:count("flat"), 1)
end)

T.test("a lamp switched on from the menu is drawn every tick, and the collision switch leaves it on", function()
    T.wait(1)
    local s = setup()
    local drawn = {}
    s.w.port.light = function(x, y, z, r, g, b, range) drawn[#drawn + 1] = { r = r, g = g, b = b, range = range } end
    s.start() s.run(0.6)
    two_pieces(s)
    s.app.open("test")
    local mine = s.pick(s.top(), "My furniture")
    local item = mine.rows[1].menu:open()
    local light = s.pick(item, "Light")
    s.pick(light, "On", "toggle").fn(true)
    s.pick(light, "Colour", "choice").fn(nil, 4)          -- Turquoise
    s.run(1)
    T.truthy(#drawn > 5)
    T.equal(drawn[#drawn].r, 0) T.equal(drawn[#drawn].g, 220) T.equal(drawn[#drawn].range, 7)
    s.pick(item, "Solid", "toggle").fn(false)
    local it = s.app.interiors:list("flat")[1]
    T.equal(it.ghost, true)
    T.equal(it.flags, 1 + 2 + 3 * 4)
    s.pick(item, "Solid", "toggle").fn(true)
    T.equal(s.app.interiors:list("flat")[1].flags, 2 + 3 * 4)
    local before = #drawn
    s.pick(light, "On", "toggle").fn(false)
    s.run(1)
    T.truthy(#drawn - before <= 12)                        -- it stops within the half second of the next choice
    local settled = #drawn
    s.run(1)
    T.equal(#drawn, settled)
end)

T.test("a composition kept from the menu is put down whole around the player, or not at all", function()
    T.wait(1)
    local s = setup()
    two_pieces(s)
    s.app.open("test")
    local comps = s.pick(s.top(), "Layouts")
    s.pick(comps, "Keep this furniture").fn()
    T.truthy(s.notes[#s.notes]:find("Layout kept", 1, true) ~= nil)
    s.run(0.2)
    comps = s.pick(s.top(), "Layouts")
    local one = s.pick(comps, "Downstairs flat 1")
    s.w.player = { x = 104.8, y = 98, z = 50 }             -- against the east wall: one piece would be outside
    s.pick(one, "Place around me").fn()
    T.truthy(s.notes[#s.notes]:find("does not fit here", 1, true) ~= nil)
    T.equal(s.app.interiors:count("flat"), 2)
    s.w.player = { x = 100, y = 98, z = 50 }
    s.pick(one, "Place around me").fn()
    T.truthy(s.notes[#s.notes]:find("2 pieces placed", 1, true) ~= nil)
    T.equal(s.app.interiors:count("flat"), 4)
    T.truthy(s.logged("VCL|INT|COMPOSITION|put|flat|2"))
    T.truthy(s.app.interiors:undo())
    T.equal(s.app.interiors:count("flat"), 2)
end)

T.test("edit mode in the game: the menu row opens it, the crosshair picks a sofa, the mouse carries, removes and undoes", function()
    T.wait(1)
    local s = setup()
    s.prefs.edit_view = "aim"                           -- the free view, chosen in the menu
    local uid = s.app.interiors:add("flat", "prop_am_sofa_01a", 101, 101, 50, 0, 0)
    T.truthy(uid)
    s.run(0.5)
    T.equal(s.app.open("test"), true)
    s.keys[13] = true                               -- Enter is still held from the menu
    s.pick(s.top(), "Edit mode").fn()
    T.equal(#s.stack, 0)
    T.equal(s.app.direct:active(), true)
    -- look at the sofa: 1 m right, 3 m ahead, a little above the floor
    s.w.yaw, s.w.pitch = -math.atan(1 / 3), -math.atan(1.2 / math.sqrt(10))
    s.run(0.2)
    s.keys[13] = nil
    s.run(0.05)
    T.equal(s.app.editor:active(), false)           -- the held Enter picked nothing up
    T.truthy(s.w.blocked > 0)                       -- a click does not punch in edit mode
    s.drawn = {}
    s.hud(0.05)
    T.equal(s.drawn[1], "EDIT MODE - DOWNSTAIRS FLAT")
    T.truthy(table.concat(s.drawn, "\n"):find("Hold LMB: carry", 1, true) ~= nil)
    -- hold the left button: carried; look a little to the left; release: put down
    s.keys.LMB = true
    s.run(0.1)
    T.equal(s.app.editor:active(), true)
    T.equal(s.app.editor:status().carry, true)
    s.drawn = {}
    s.hud(0.05)
    T.truthy(table.concat(s.drawn, "\n"):find("Release LMB: put down", 1, true) ~= nil)
    s.w.yaw = -math.atan(1 / 3) + 0.1
    s.run(0.1)
    s.keys.LMB = nil
    s.run(0.1)
    T.equal(s.app.editor:active(), false)
    local it = s.app.interiors:get("flat", uid)
    T.truthy(it.x < 100.95)                         -- it followed the view to the left
    T.equal(s.app.direct:active(), true)
    -- Delete removes the piece under the crosshair, Ctrl+Z puts it back
    s.run(0.3)
    s.tap(46)
    T.equal(s.app.interiors:count("flat"), 0)
    s.keys[17] = true s.tap(90) s.keys[17] = nil
    T.equal(s.app.interiors:count("flat"), 1)
    s.tap(90)                                       -- Z alone does nothing
    T.equal(s.app.interiors:count("flat"), 1)
    -- the right button closes the mode
    s.keys.RMB = true s.run(0.05) s.keys.RMB = nil s.run(0.05)
    T.equal(s.app.direct:active(), false)
    T.truthy(s.logged("VCL|INT|DIRECT|stop|player"))
end)

T.test("edit mode in the game locks the view by default: pointer on screen, Backspace closes, the menu switches views", function()
    T.wait(1)
    local s = setup()
    s.app.interiors:add("flat", "prop_am_sofa_01a", 101, 101, 50, 0, 0)
    s.run(0.5)
    T.equal(s.app.open("test"), true)
    s.pick(s.top(), "Edit mode").fn()
    T.equal(s.app.direct:active(), true)
    T.equal(s.app.direct:locked(), true)
    T.truthy(string.find(s.notes[#s.notes], "hold the left button on a piece", 1, true) ~= nil)
    s.run(0.1)
    s.drawn = {}
    s.hud(0.05)
    T.equal(s.drawn[1], "EDIT MODE - DOWNSTAIRS FLAT")
    T.truthy(table.concat(s.drawn, "\n"):find("RMB: turn view", 1, true) ~= nil)
    -- the right button turns the view and closes nothing
    s.keys.RMB = true s.run(0.1) s.keys.RMB = nil s.run(0.05)
    T.equal(s.app.direct:active(), true)
    s.tap(8)
    T.equal(s.app.direct:active(), false)
    T.equal(s.w.locked, nil)
    -- the menu switches to the free view, and remembers it
    T.equal(s.app.open("test"), true)
    s.pick(s.top(), "Edit mode with a pointer").fn(false)
    T.equal(s.prefs.edit_view, "aim")
    s.pick(s.top(), "Edit mode").fn()
    T.equal(s.app.direct:locked(), false)
end)

-- Locked edit view: moves the mouse so that the pointer goes onto a point of the world.
local function point(s, x, y, z)
    local d = s.app.direct
    local tx, ty = d:project(x, y, z)
    assert(tx, "point behind the view")
    s.w.yaw = s.w.yaw - (tx - d.lock.px) / d.lock.f
    s.w.pitch = s.w.pitch - (ty - d.lock.py) / d.lock.f
    s.run(0.05)
end

T.test("edit mode says a move on its card: no toast and no sound at every nudge of a piece", function()
    T.wait(1)
    local s = setup()
    local uid = s.app.interiors:add("flat", "prop_am_sofa_01a", 101, 101, 50, 0, 0)
    s.run(0.5)
    T.equal(s.app.open("test"), true)
    s.pick(s.top(), "Edit mode").fn()
    T.equal(s.app.direct:locked(), true)
    s.run(0.1)
    point(s, 101, 101, 50.4)
    local toasts = #s.notes
    -- a click selects the sofa (it is carried and put down on the spot), then the left arrow turns it six times
    s.keys.LMB = true s.run(0.1) s.keys.LMB = nil s.run(0.1)
    T.equal(s.app.direct:status().selected.uid, uid)
    local h0 = s.app.interiors:get("flat", uid).h
    for _ = 1, 6 do s.tap(37) end
    T.truthy(math.abs(s.app.interiors:get("flat", uid).h - h0) > 0.5)
    T.equal(#s.notes, toasts)                           -- seen in game on 24 Dec 2026: "Item moved." at each step
    T.equal(s.app.note(), "Moved.")
    s.drawn = {}
    s.hud(0.05)
    T.truthy(table.concat(s.drawn, "\n"):find("Moved.", 1, true) ~= nil)
    -- held, the arrow turns again and again: still not one toast
    s.keys[39] = true s.run(1.5) s.keys[39] = nil s.run(0.1)
    T.equal(#s.notes, toasts)
    -- the card forgets the message after a moment
    s.run(App.NOTE + 0.2)
    T.equal(s.app.note(), nil)
    -- Delete and undo speak on the card too
    point(s, 101, 101, 50.4)
    s.tap(46)
    T.equal(s.app.interiors:count("flat"), 0)
    T.truthy(s.app.note():find("removed", 1, true) ~= nil)
    T.equal(#s.notes, toasts)
    -- leaving edit mode is said aloud, once
    s.tap(8)
    T.equal(s.app.direct:active(), false)
    T.equal(#s.notes, toasts + 1)
end)

T.test("edit mode: the catalog key opens the catalog over the view, and the chosen piece is placed without leaving it", function()
    T.wait(1)
    local s = setup()
    s.run(0.2)
    T.equal(s.app.open("test"), true)
    s.pick(s.top(), "Edit mode").fn()
    s.run(0.2)
    T.equal(s.w.frozen, true)
    s.tap(67)                                           -- C
    T.equal(s.top().title, "Catalog")
    T.truthy(s.logged("VCL|INT|MENU|catalog|flat|by=catalog key"))
    local sofas = s.pick(s.pick(s.top(), "Living room"), "Sofas")
    s.first(sofas).fn()
    T.equal(#s.stack, 0)
    T.equal(s.app.editor:active(), true)
    T.equal(s.app.direct:locked(), true)
    s.run(0.3)
    point(s, 101, 101, 50)
    s.run(0.2)
    s.keys.LMB = true s.run(0.1) s.keys.LMB = nil s.run(0.6)
    T.equal(s.app.editor:active(), false)
    T.equal(s.app.interiors:count("flat"), 1)
    T.equal(s.app.direct:active(), true)                -- still in edit mode, ready for the next piece
    -- the keys the card shows: the catalog and the camera are there
    local names = s.app.key_names()
    T.equal(names.catalog, "C")
    T.equal(names.fly, "WASD")
    T.equal(names.cancel, "Backspace")
    -- Ctrl+Z undoes and does not fly the camera forward (Z)
    local _, y0 = s.w.port.camera()
    s.keys[17] = true s.keys[90] = true s.run(0.3) s.keys[90] = nil s.keys[17] = nil s.run(0.1)
    T.equal(s.app.interiors:count("flat"), 0)
    local _, y1 = s.w.port.camera()
    T.near(y1, y0, 1e-9)
    s.keys[90] = true s.run(0.3) s.keys[90] = nil       -- Z alone flies
    local _, y2 = s.w.port.camera()
    T.truthy(y2 > y0 + 0.5)
    s.tap(8)
    T.equal(s.w.frozen, false)
end)

T.test("controls: the player gives his own key to an action; no key ever does two things; kept after a restart", function()
    T.wait(1)
    local s = setup()
    s.run(0.2)
    T.equal(s.app.open("test"), true)
    local page = s.pick(s.top(), "Controls")
    T.equal(#page.rows, #App.BINDABLE + 1)
    local row = s.pick(page, "Catalog:")
    T.truthy(row.label:find(":  C", 1, true) ~= nil)
    s.keys[13] = true                                   -- Enter is still held from the menu
    row.fn()
    T.equal(#s.stack, 0)
    s.drawn = {}
    s.hud(0.05)
    T.equal(s.drawn[1], "CONTROLS")
    T.truthy(table.concat(s.drawn, "\n"):find("Press the new key", 1, true) ~= nil)
    s.run(0.3)
    T.truthy(s.app.capture ~= nil)                      -- the held Enter is not taken for the new key
    s.keys[13] = nil
    s.run(0.1)
    -- keys that cannot be chosen are not heard: M (it opens the menu), F5, Tab, Ctrl
    for _, vk in ipairs({ 77, 116, 9, 17 }) do
        s.keys[vk] = true s.run(0.1) s.keys[vk] = nil s.run(0.1)
    end
    T.truthy(s.app.capture ~= nil)
    s.keys[66] = true                                   -- B
    s.run(0.1)
    T.equal(s.app.capture, nil)
    T.equal(s.prefs.keys.catalog, 66)
    T.truthy(s.logged("VCL|INT|KEYS|catalog|66"))
    s.run(0.6)
    T.equal(#s.stack, 0)                                -- still held: the page waits for the release
    s.keys[66] = nil
    s.run(0.3)
    T.equal(s.top().title, "Controls")
    T.truthy(s.pick(s.top(), "Catalog:").label:find(":  B", 1, true) ~= nil)
    -- a key another action has: the two change places
    s.pick(s.top(), "Furnishing menu:").fn()
    s.run(0.1)
    s.keys[66] = true s.run(0.1) s.keys[66] = nil s.run(0.4)
    T.equal(s.prefs.keys.options, 66)
    T.equal(s.prefs.keys.catalog, 71)
    T.truthy(s.notes[#s.notes]:find("Catalog takes the key it had", 1, true) ~= nil)
    -- Backspace keeps the key; so does saying nothing
    s.pick(s.top(), "Camera: up:").fn()
    s.run(0.1)
    s.keys[8] = true s.run(0.1) s.keys[8] = nil s.run(0.4)
    T.equal(s.prefs.keys.cam_up, nil)
    T.truthy(s.notes[#s.notes]:find("key unchanged", 1, true) ~= nil)
    local wait = App.CAPTURE
    App.CAPTURE = 0.4
    s.pick(s.top(), "Camera: up:").fn()
    s.run(1)
    App.CAPTURE = wait
    T.equal(s.app.capture, nil)
    T.equal(s.prefs.keys.cam_up, nil)
    -- in edit mode the new keys are the ones that act: G is now the catalog, B the menu
    s.UI.close_all()
    T.equal(s.app.open("test"), true)
    s.pick(s.top(), "Edit mode").fn()
    s.run(0.2)
    s.tap(67)                                           -- C does nothing any more
    T.equal(#s.stack, 0)
    s.tap(71)
    T.equal(s.top().title, "Catalog")
    s.UI.close_all()
    s.run(0.1)
    s.tap(66)
    T.equal(s.top().title, "Furnishing - Downstairs flat")
    s.UI.close_all()
    T.equal(s.app.key_names().catalog, "G")
    T.equal(s.app.key_names().options, "B")
    -- after a restart the keys are still the player's
    s.app.unload()
    s.start()
    s.run(0.6)
    T.equal(s.app.key_names().catalog, "G")
    -- back to the defaults
    T.equal(s.app.open("test"), true)
    s.pick(s.pick(s.top(), "Controls"), "Back to the default keys").fn()
    T.equal(next(s.prefs.keys), nil)
    s.run(0.3)
    T.equal(s.top().title, "Controls")
    T.equal(s.app.key_names().catalog, "C")
    T.equal(s.app.key_names().fly, "WASD")
end)

T.test("the names of the keys, and which keys a player may choose", function()
    T.equal(App.key_name(90), "Z")
    T.equal(App.key_name(53), "5")
    T.equal(App.key_name(32), "Space")
    T.equal(App.key_name(100), "Num 4")
    T.equal(App.key_name(37), "←")
    T.equal(App.key_name("LMB"), "LMB")
    for _, vk in ipairs({ 13, 16, 32, 37, 40, 46, 48, 65, 90, 96, 105 }) do T.equal(App.bindable_key(vk), true) end
    -- M and O open the menus; F keys, Tab, Escape, Ctrl, Alt, Page Up / Down, Insert are not ours to take
    for _, vk in ipairs({ 77, 79, 112, 123, 9, 27, 17, 18, 33, 34, 45, 8 }) do T.equal(App.bindable_key(vk), false) end
    -- every action a player may rebind has a default key, and no default key is given twice
    local seen = {}
    for _, b in ipairs(App.BINDABLE) do
        local keys = App.KEYS[b[1]]
        T.truthy(keys ~= nil and #keys > 0)
        for _, k in ipairs(keys) do
            if type(k) == "number" then
                T.equal(seen[k], nil)
                seen[k] = b[1]
            end
        end
    end
end)

T.test("a furniture save that cannot be read is never exported: the last good export stays", function()
    T.wait(1)
    local s = setup()
    two_pieces(s)
    s.run(5)                                                -- exported by itself, he is at home
    T.equal(s.app.interiors:count("flat"), 2)
    local function pieces()
        local p = s.box and s.box.outbox and s.box.outbox.flat
        return p and require("vcl_pack").count(p)
    end
    T.equal(pieces(), 2)
    T.truthy(s.app.interiors:flush(), "written")
    for k in pairs(s.data) do s.data[k] = "VCLI1|damaged" end
    s.gen = s.gen + 1                                       -- a story save is loaded: the furniture is read again
    s.run(6)
    T.truthy(s.app.interiors:blocked() ~= nil, "the save is known to be unreadable: " .. tostring(s.app.interiors:blocked()))
    T.equal(pieces(), 2)
    T.truthy(s.logged("VCL|INT|STUDIO|export|flat|not written|"), "and it is said")
end)

T.test("partitions that cannot be read: the last good export keeps its own", function()
    T.wait(1)
    local s = setup()
    local text = { [1] = nil, [2] = nil }
    s.wall_slots = {}
    for i = 1, 2 do
        s.wall_slots[i] = { load = function() return s.gen, text[i] end, save = function(_, t) text[i] = t return true end }
    end
    s.start()                                               -- again, with partitions this time
    s.run(2)
    two_pieces(s)
    local A = s.app.architect
    T.truthy(A:set_walls("flat", { { x1 = -1, y1 = 0, x2 = 1, y2 = 0, z = 0, style = "a", openings = {} } }), "a partition")
    s.run(5)
    local Project = require("vcl_project")
    local Pack = require("vcl_pack")
    local function out() return Pack.open(s.copy(s.box.outbox.flat)) end
    T.equal(#Project.walls(out()), 1)
    T.truthy(A:flush(), "written")
    text[1], text[2] = "VCLA1|damaged", "VCLA1|damaged"
    s.gen = s.gen + 1                                       -- a story save is loaded
    s.app.interiors:flush()
    s.run(6)
    T.equal(A.status, "corrupt")
    T.equal(s.app.interiors:blocked(), nil)
    T.equal(#(Project.walls(out()) or {}), 1)
    T.truthy(s.logged("|not written|partitions corrupt"), "and it is said")
end)

T.test("a home made again after an import: the page waits for its owner, without telling him to enter a home", function()
    T.wait(1)
    local s = setup()
    s.app.open("menu M")
    s.app.reopen_in = 0.05                                      -- a row that asks for the page again
    local before = #s.notes
    local at = s.w.player
    s.w.player = { x = 900, y = 900, z = 50 }                   -- held outside while his room is built
    s.run(2)
    T.equal(#s.stack, 0)
    s.w.player = at
    s.run(1)
    T.equal(#s.stack, 1, "the page is back with him")
    for i = before + 1, #s.notes do T.truthy(s.notes[i] ~= "Go into a home you own first, then open Furnishing.", s.notes[i]) end
    -- he left for good: nothing opens later, wherever he goes
    s.app.reopen_in = 0.05
    s.w.player = { x = 900, y = 900, z = 50 }
    s.run(20)
    s.w.player = at
    s.run(2)
    T.equal(#s.stack, 0)
end)

T.test("Furnishing chosen out of a home: said at once, the menu stays, and a menu opened while a page waits is left alone", function()
    T.wait(1)
    local s = setup()
    s.w.player = { x = 900, y = 900, z = 50 }
    s.stack[1] = { title = "Vice Coast Living" }
    s.app.rows()[1].fn()
    T.equal(s.notes[#s.notes], "Go into a home you own first, then open Furnishing.")
    s.run(2)
    T.equal(#s.stack, 1, "the menu he was in")
    -- a page that waits for him, and he opens a menu
    s.stack = {}
    s.app.reopen_in = 0.05
    s.run(1)
    s.stack[1] = { title = "Vice Coast Living" }
    s.run(3)
    T.equal(#s.stack, 1, "it is not closed")
end)

-- Small decor at rest when the game runs slow (vcl_performance): the menu says it, the setting stops it.
local function slow_home()
    local s = setup()
    for i = 1, 20 do s.app.interiors:add("flat", "prop_am_vase_11a", 95.5 + (i % 5) * 1.5, 97 + math.floor(i / 5) * 1.5, 50, 0) end
    s.app.interiors:add("flat", "prop_am_chair_arm_04a", 101, 101, 50, 0)
    s.run(3)
    return s
end
-- The rate climbs when objects go: 21 stand at 20 a second, fewer stand at 26.
local function play(s, seconds)
    for _ = 1, seconds do s.run(1, s.w.count() > 20 and 0.05 or 0.038) end
end

T.test("small decor at rest: the Furnishing menu says how many, a piece can still be moved, the setting brings all back", function()
    T.wait(1)
    local s = slow_home()
    s.app.open("test")
    T.equal(s.pick(s.top(), "Small objects", "info").text, "20, all standing")
    s.UI.close_all()
    play(s, 16)
    local st = s.app.runtime:status("flat")
    T.truthy(st.resting > 0, "resting: " .. tostring(st.resting))
    s.app.open("test")
    T.equal(s.pick(s.top(), "Small objects", "info").text, st.resting .. " of 20 resting, to keep the game smooth")
    -- Move, on a piece that rests: it comes back, then it is in his hand
    local at
    for i, it in ipairs(s.app.interiors:list("flat")) do
        if s.app.runtime:is_resting("flat", it.uid) then at = i break end
    end
    local mine = s.pick(s.top(), "My furniture")
    s.pick(mine.rows[at].menu:open(), "Move").fn()
    s.run(1)
    T.equal(s.app.editor:active(), true)
    s.tap(8)
    s.run(1)
    s.app.open("test")
    local set = s.pick(s.top(), "Settings")
    local row = s.pick(set, "Small objects", "choice")
    T.equal(row.options[1], "Automatic") T.equal(row.options[2], "Always everything") T.equal(row.index, 1)
    row.fn("Always everything", 2)
    s.UI.close_all()
    s.run(2)
    T.equal(s.w.count(), 21) T.equal(s.prefs.small_decor, "all")
    s.app.open("test")
    T.equal(s.pick(s.top(), "Small objects", "info").text, "20, always standing")
    T.truthy(s.logged("VCL|PERF|flat|fps_median="))
    s.app.unload()
    T.equal(s.w.count(), 0)
    T.equal(s.app.interiors:count("flat"), 21)
end)

T.test("small decor at rest: edit mode has everything standing", function()
    T.wait(1)
    local s = slow_home()
    play(s, 16)
    T.truthy(s.app.runtime:status("flat").resting > 0)
    s.app.open("test")
    s.pick(s.top(), "Edit mode").fn()
    s.run(2)
    T.equal(s.app.runtime:status("flat").resting, 0) T.equal(s.w.count(), 21)
end)

T.test("small decor at rest: a fault there is logged once, brings everything back, and the furniture runs on", function()
    T.wait(1)
    local s = slow_home()
    play(s, 16)
    T.truthy(s.app.runtime:status("flat").resting > 0)
    s.app.performance.tick = function() error("broken on purpose") end
    s.run(2)
    T.equal(s.app.runtime:status("flat").resting, 0) T.equal(s.w.count(), 21)
    T.equal(s.app.performance, nil)
    T.truthy(s.logged("VCL|PERF|ERROR|"))
    s.app.open("test")
    T.equal(s.top().title, "Furnishing - Downstairs flat")
    s.app.interiors:add("flat", "prop_am_bbq_01a", 102, 99, 50, 0)
    s.run(1)
    T.equal(s.w.count(), 22)
end)

local function edit(s, model, x, y)
    local uid = s.app.interiors:add("flat", model or "prop_am_sofa_07a_3s", x or 101, y or 101, 50, 0, 0)
    s.run(0.5)
    s.app.open("test")
    s.pick(s.top(), "Edit mode").fn()
    s.run(0.1)
    return uid
end

T.test("after a piece is placed: B gives another one like it, T changes the turn, Ctrl+Z names what it takes back", function()
    T.wait(1)
    local s = setup()
    local uid = edit(s)
    point(s, 101, 101, 50.4)
    s.tap(66)                                       -- B
    local st = s.app.editor:status()
    T.equal(st.model, "prop_am_sofa_07a_3s") T.equal(st.editing, false)
    s.w.aim = { x = 99, y = 101.5, z = 50 }
    s.run(0.3)
    s.tap(13)
    T.equal(s.app.interiors:count("flat"), 2)
    T.equal(s.app.direct:active(), true)            -- still in edit mode, the new piece selected
    T.truthy(s.app.direct.sel ~= uid)
    s.w.aim = nil
    s.w.yaw = s.w.yaw + 2.5 s.run(0.1)              -- nothing under the pointer: the selected one, then the last one
    s.tap(66)
    T.equal(s.app.editor:status().model, "prop_am_sofa_07a_3s")
    s.tap(8)
    s.drawn = {}
    s.tap(84)                                       -- T
    s.run(0.1) s.hud(0.05)
    T.truthy(table.concat(s.drawn, "\n"):find("Each turn: 45 degrees.", 1, true) ~= nil)
    s.keys[17] = true s.tap(90) s.keys[17] = nil
    T.equal(s.app.interiors:count("flat"), 1)
    s.drawn = {} s.hud(0.05)
    T.truthy(table.concat(s.drawn, "\n"):find("Undone: .+ placed%.") ~= nil)
end)

T.test("the selected piece by the keys: turns, small moves, height, colours, one step to undo for each run", function()
    T.wait(1)
    local s = setup()
    local uid = edit(s)
    point(s, 101, 101, 50.4)
    s.keys.LMB = true s.run(0.05) s.keys.LMB = nil s.run(0.1)       -- a click selects it and moves nothing
    T.equal(s.app.direct.sel, uid)
    local int = s.app.interiors
    T.near(int:get("flat", uid).x, 101, 1e-6)
    local steps = int:steps("flat")
    s.tap(39) s.tap(39) s.tap(39)
    T.near(int:get("flat", uid).h, 2 * math.pi - math.rad(45), 0.02)
    T.equal((int:steps("flat")), steps + 1)
    s.keys[16] = true s.tap(39) s.tap(39) s.keys[16] = nil          -- Shift + right: to the right of the view
    local it = int:get("flat", uid)
    T.near(math.sqrt((it.x - 101) ^ 2 + (it.y - 101) ^ 2), 0.2, 0.03)
    T.equal((int:steps("flat")), steps + 2)
    s.tap(85)
    T.near(int:get("flat", uid).z, 50.1, 0.011)
    -- up: its next colour, in its place, still selected ; undone, the first one is back
    local model = int:get("flat", uid).model
    if #s.app.catalog:def(model).models > 1 then
        s.tap(38)
        T.equal(int:count("flat"), 1)
        local new = s.app.direct.sel
        T.truthy(new ~= uid) T.truthy(int:get("flat", new).model ~= model)
        s.keys[17] = true s.tap(90) s.keys[17] = nil
        T.equal(int:get("flat", uid).model, model)
    end
end)

T.test("dead, arrested, a cutscene: edit mode ends at once, the piece goes back, the view and the body are given back", function()
    T.wait(1)
    local s = setup()
    local uid = edit(s)
    point(s, 101, 101, 50.4)
    s.keys.LMB = true s.run(0.1)
    T.equal(s.app.editor:active(), true)
    T.truthy(s.w.locked ~= nil)
    s.trouble = "dead"
    s.run(0.3)
    T.equal(s.app.editor:active(), false) T.equal(s.app.direct:active(), false) T.equal(s.app.busy(), false)
    T.equal(s.w.locked, nil)
    T.near(s.app.interiors:get("flat", uid).x, 101, 1e-6)
    T.truthy(s.logged("VCL|INT|EDIT|ended|dead"))
    -- a new piece in hand: gone, no object left behind
    s.trouble, s.keys.LMB = nil, nil
    s.app.open("test")
    s.first(s.pick(s.pick(s.pick(s.top(), "Catalog"), "Bedroom"), "Beds")).fn()
    s.w.aim = { x = 99, y = 101, z = 50 }
    s.run(0.4)
    T.equal(s.w.count(), 2)
    s.trouble = "arrest"
    s.run(0.6)
    T.equal(s.app.editor:active(), false)
    T.equal(s.w.count(), 1) T.equal(s.app.interiors:count("flat"), 1)
end)

T.test("an error in the middle of edit mode closes it and gives the view back; the rest of the furniture goes on", function()
    T.wait(1)
    local s = setup()
    edit(s)
    local real = s.app.direct.tick
    s.app.direct.tick = function() error("a call of the game failed") end
    s.run(0.1)
    s.app.direct.tick = real
    T.equal(s.app.direct:active(), false) T.equal(s.w.locked, nil)
    T.equal(s.notes[#s.notes], "Edit mode closed after a problem. Your furniture is safe.")
    T.truthy(s.logged("VCL|INT|ERROR|edit|"))
    s.app.open("test")
    s.pick(s.top(), "Edit mode").fn()
    s.run(0.1)
    T.equal(s.app.direct:active(), true)
end)

T.test("the player's body is given back again and again until the game takes it", function()
    T.wait(1)
    local s = setup()
    local asked, taken = {}, false
    s.w.port.player_hold = function(on)
        asked[#asked + 1] = on
        if not on and not taken then error("not now") end
        return true
    end
    edit(s)
    s.app.release("test")
    s.run(0.2)
    T.truthy(#asked >= 4)
    taken = true
    s.run(0.1)
    local n = #asked
    s.run(0.2)
    T.equal(#asked, n)
end)

T.test("gamepad: a whole room without the keyboard", function()
    T.wait(1)
    local s = setup()
    local uid = edit(s)
    local function press(b) s.pad[b] = true s.run(0.05) s.pad[b] = nil s.run(0.05) end
    point(s, 101, 101, 50.4)
    press("A")
    T.equal(s.app.direct.sel, uid)
    local h = s.app.interiors:get("flat", uid).h
    press("DPAD_LEFT")
    T.truthy(s.app.interiors:get("flat", uid).h ~= h)
    s.pad.LT = true press("DPAD_RIGHT") s.pad.LT = nil
    T.truthy(math.abs(s.app.interiors:get("flat", uid).x - 101) > 0.05)
    s.pad.LT = true press("LB") press("LB") s.pad.LT = nil          -- undo twice
    T.near(s.app.interiors:get("flat", uid).x, 101, 0.011) T.near(s.app.interiors:get("flat", uid).h, h, 0.011)
    s.pad.LT = true press("RB") s.pad.LT = nil                      -- redo once
    T.truthy(s.app.interiors:get("flat", uid).h ~= h)
    s.drawn = {} s.run(0.1) s.hud(0.05)
    T.truthy(table.concat(s.drawn, "\n"):find("LT + Y: catalog", 1, true) ~= nil)
    s.pad_kind = "dualsense" s.run(0.2) s.drawn = {} s.hud(0.05)
    T.truthy(table.concat(s.drawn, "\n"):find("L2 + Triangle: catalog", 1, true) ~= nil)
    -- the left stick flies, the catalog opens, another one, its turn, its snap
    local x, y = s.app.direct.lock.x, s.app.direct.lock.y
    s.pad.LY = 1 s.run(0.5) s.pad.LY = nil
    T.truthy(math.abs(s.app.direct.lock.x - x) + math.abs(s.app.direct.lock.y - y) > 0.2)
    s.pad.LT = true press("Y") s.pad.LT = nil
    T.equal(s.top().title, "Catalog") s.UI.close_all() s.run(0.2)
    press("LS")
    T.equal(s.app.editor:active(), true)
    local magnet = s.app.editor.magnet
    press("X") T.equal(s.app.editor.magnet, not magnet)
    press("B") T.equal(s.app.editor:active(), false) T.equal(s.app.direct:active(), true)
    press("B") T.equal(s.app.direct:active(), false)
end)

T.test("keys that also arrive as the buttons of a pad do nothing twice, and Space removes nothing", function()
    T.wait(1)
    local s = setup()
    local uid = edit(s)
    point(s, 101, 101, 50.4)
    s.keys[32], s.pad.X = true, true s.run(0.1)
    T.equal(s.app.interiors:count("flat"), 1)
    s.keys[32] = nil s.run(0.1)                                     -- the key is up a tick before the button
    T.equal(s.app.interiors:count("flat"), 1)
    s.pad.X = nil s.run(0.1)
    s.keys[87], s.pad.LY = true, 1                                  -- W, also the stick
    local L = s.app.direct.lock
    local x, y = L.x, L.y
    s.run(0.5)
    local once = math.sqrt((L.x - x) ^ 2 + (L.y - y) ^ 2)
    s.keys[87], s.pad.LY = nil, nil s.run(0.1)
    s.keys[83] = true x, y = L.x, L.y s.run(0.5) s.keys[83] = nil   -- S: the way back, by the key alone
    T.near(math.sqrt((L.x - x) ^ 2 + (L.y - y) ^ 2), once, 0.05)
    point(s, 101, 101, 50.4)
    s.pad.X = true s.run(0.05) s.pad.X = nil s.run(0.05)            -- a real pad
    T.equal(s.app.interiors:get("flat", uid), nil)
end)

T.test("a word typed at the keyboard finds pieces; without the wiring for it, the row is not there", function()
    T.wait(1)
    local s = setup()
    s.app.open("test")
    for _, r in ipairs(s.pick(s.pick(s.top(), "Catalog"), "Find a piece").rows) do T.equal(r.label:find("Type", 1, true), nil) end
    s.typing = true
    s.app.unload() s.start() s.run(0.5)
    s.app.open("test")
    s.keys[13] = true
    s.pick(s.pick(s.pick(s.top(), "Catalog"), "Find a piece"), "Type a word").fn()
    T.equal(s.app.typing(), true) T.equal(s.app.direct:active(), true)
    s.run(0.2)
    T.equal(s.app.typing(), true)                                   -- the Enter that chose the row is not the end of the word
    s.keys[13] = nil s.run(0.05)
    for _, vk in ipairs({ 77, 83, 8, 8, 67, 72, 65, 73, 82 }) do s.tap(vk) end          -- "ms", twice back, "chair" (M, C: no menu opens)
    T.equal(s.app.word.text, "chair") T.equal(#s.stack, 0)
    s.drawn = {} s.hud(0.05)
    T.truthy(table.concat(s.drawn, "\n"):find("CHAIR_", 1, true) ~= nil)
    s.tap(13) s.run(0.2)
    T.equal(s.app.typing(), false)
    T.equal(s.top().title, "Find: chair") T.truthy(#s.top().rows > 5)
    -- Backspace on an empty word leaves, and does not close edit mode with it
    s.pick(s.top(), "Type another word").fn()
    s.run(0.1)
    s.keys[8] = true s.run(0.3) s.keys[8] = nil s.run(0.1)
    T.equal(s.app.typing(), false) T.equal(s.app.direct:active(), true)
    -- every word of the list gives something
    local FM = require("vcl_furniture_menu")
    for i, w in ipairs(FM.WORDS) do
        if i % 4 == 0 then T.wait(0.1) end
        T.truthy(#s.app.catalog:search(w) > 0, w)
    end
end)

T.test("the catalog opens where he left it, with what he used and his favourites first", function()
    T.wait(1)
    local s = setup()
    s.app.open("test")
    local beds = s.pick(s.pick(s.pick(s.top(), "Catalog"), "Bedroom"), "Beds")
    s.first(beds).fn()
    s.w.aim = { x = 101, y = 101, z = 50 }
    s.run(0.4)
    s.tap(71)
    s.pick(s.top(), "Favourite").fn(true)
    s.UI.close_all()
    s.tap(13)
    s.app.open_page("catalog", "test")
    local rows = s.top().rows
    T.equal(rows[1].label, "Back to Beds")
    T.equal(rows[1].menu:open().rows[1].label, beds.rows[1].label)
    T.truthy(rows[3].label:find("Used recently  (1)", 1, true) ~= nil) T.truthy(rows[4].label:find("Favourites  (1)", 1, true) ~= nil)
end)

T.test("the piece he points at has its page: replaced by a similar one in the same place, several tried in a row", function()
    T.wait(1)
    local s = setup()
    local uid = edit(s)
    point(s, 101, 101, 50.4)
    s.app.open("test")
    local page = s.pick(s.top(), "This piece: ")
    local list = s.pick(page, "Replace by a similar one")
    T.truthy(#list.rows > 5)
    list.rows[1].fn() list.rows[2].fn()
    T.equal(s.app.interiors:count("flat"), 1)
    local it = s.app.interiors:list("flat")[1]
    T.truthy(it.model ~= "prop_am_sofa_07a_3s") T.near(it.x, 101, 0.011) T.near(it.y, 101, 0.011)
    s.app.interiors:undo() s.app.interiors:undo()
    T.equal(s.app.interiors:get("flat", uid).model, "prop_am_sofa_07a_3s")
    s.run(0.5)
    T.equal(s.w.count(), 1)
end)

T.test("a table carried with its chairs: Shift and a click on it", function()
    T.wait(1)
    local s = setup()
    local desk = edit(s, "prop_am_sofa_07a_3s", 101, 101)
    local def = s.app.catalog:def("prop_am_sofa_07a_3s")
    local chair = s.app.interiors:add("flat", "prop_am_bbq_01a", 101, 101 + def.bb_max[2] + 0.5, 50, 0, 1)
    s.run(0.3)
    point(s, 101, 101, 50.4)
    s.keys[16] = true
    s.keys.LMB = true s.run(0.1)
    T.equal(s.app.editor:status().with, 1)
    T.equal(s.app.editor:status().lifting, false)                   -- Shift is not the height until it is let go
    s.keys[16] = nil
    s.app.editor:shift(100, 101, 50)
    s.app.editor.t.mode = "precise"
    s.keys.LMB = nil s.run(0.1)
    T.near(s.app.interiors:get("flat", desk).x, 100, 0.011)
    T.near(s.app.interiors:get("flat", chair).x, 100, 0.011)
    s.app.interiors:undo()
    T.near(s.app.interiors:get("flat", desk).x, 101, 0.011) T.near(s.app.interiors:get("flat", chair).x, 101, 0.011)
end)

T.test("in the free view the player stands still while he types a word, and walks again after it, also when it is cut short", function()
    T.wait(1)
    local s = setup()
    s.typing, s.prefs.edit_view = true, "aim"
    local held = nil
    s.w.port.player_hold = function(on) held = on return true end
    s.app.unload() s.start() s.run(0.5)
    for i = 1, 3 do
        s.app.open("test")
        s.pick(s.pick(s.pick(s.top(), "Catalog"), "Find a piece"), "Type a word").fn()
        s.run(0.1)
        T.equal(held, true)
        if i == 1 then s.keys[8] = true s.run(0.05) s.keys[8] = nil s.run(0.1)
        elseif i == 2 then s.trouble = "dead" s.run(0.4) s.trouble = nil
        else s.app.unload() end
        T.equal(held, false) T.equal(s.app.typing(), false)
    end
end)

T.test("edit mode says how to begin: the catalog in an empty home, carrying in the others", function()
    T.wait(1)
    local s = setup()
    s.app.open("test")
    s.pick(s.top(), "Edit mode").fn()
    T.equal(s.notes[#s.notes], "Edit mode: C opens the catalog. Backspace closes.")
    s.app.release("test")
    s.app.interiors:add("flat", "prop_am_sofa_07a_3s", 101, 101, 50, 0, 0)
    s.app.pad_used = true
    s.app.open("test")
    s.pick(s.top(), "Edit mode").fn()
    T.equal(s.notes[#s.notes], "Edit mode: hold A on a piece to carry it. B closes.")
end)

T.test("a save written, or the script reloaded, while a piece is in his hand: it is where it was, nothing twice, nothing lost", function()
    T.wait(1)
    local s = setup()
    local uid = edit(s)
    point(s, 101, 101, 50.4)
    s.keys.LMB = true s.run(0.1)
    s.app.editor:shift(99, 100, 50)
    s.app.editor.t.mode = "precise"
    s.run(0.2)
    T.truthy(s.app.interiors:flush() ~= nil)
    s.app.unload()
    T.equal(s.w.count(), 0) T.equal(s.w.locked, nil)
    s.keys.LMB = nil
    s.start() s.run(1.5)
    T.equal(s.app.interiors:count("flat"), 1) T.equal(s.w.count(), 1)
    T.near(s.app.interiors:list("flat")[1].x, 101, 0.011)
    T.equal(s.app.busy(), false)
end)

T.test("out of the game's window, every key goes up at once: the piece is put down where it was, and undo knows it", function()
    T.wait(1)
    local s = setup()
    local uid = edit(s)
    point(s, 101, 101, 50.4)
    s.keys.LMB, s.keys[16] = true, true s.run(0.2)
    s.keys = {}                                             -- what VISE says when another window has the keyboard
    s.run(0.3)
    T.equal(s.app.editor:active(), false) T.equal(s.app.direct:active(), true)
    T.near(s.app.interiors:get("flat", uid).x, 101, 0.02)
    T.equal(s.w.count(), 1)
end)

T.test("another piece in its place, then back one page: the page shows the new one, from the piece in hand", function()
    T.wait(1)
    local s = setup()
    local uid = edit(s)
    point(s, 101, 101, 50.4)
    s.app.open("test")
    local page = s.pick(s.top(), "This piece: ")
    local before = page.rows[1].label
    local list = s.pick(page, "Replace by a similar one")
    list.rows[1].fn()
    page.on_open(page)                       -- Backspace: the kit opens the page before again
    T.equal(page.rows[1].label, before)
end)
T.test("another piece in its place, then back one page: the same from My furniture", function()
    T.wait(1)
    local s = setup()
    edit(s)
    s.app.open("test")
    local page = s.pick(s.pick(s.top(), "My furniture"), "1. ")
    local before = page.rows[1].label
    s.pick(page, "Replace by a similar one").rows[1].fn()
    page.on_open(page)
    T.equal(page.rows[1].label, before)
end)
