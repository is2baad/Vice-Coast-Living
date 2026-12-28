-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The common definition of a home: the real catalog passes, mistakes are named, experimental homes stay unsold.
local T = require("vise_test")
local D = require("vcl_definition")
local Core = require("vcl_core")
local Architect = require("vcl_architect")

T.test("every home of the real catalog is a valid definition, and The Borough carries its shell", function()
    local catalog = require("vcl_catalog")
    for _, e in ipairs(catalog) do
        local ok, errors = D.check(e)
        T.equal(table.concat(errors, " / "), "")
        T.truthy(ok)
    end
    local b = D.of_building(catalog, "borough")
    T.equal(#b, 1)
    T.equal(b[1].shell.floor, 116.5)
    T.equal(b[1].shell.measured, true)
    T.equal(#D.offered(catalog), #catalog)                  -- nothing experimental is shipped
end)

T.test("mistakes in a definition are named one by one", function()
    local ok, errors = D.check({ id = "x", building = "Bad Name", entry = { x = 1 }, frame = { x = 0, y = 0, z = 0 },
        interior = { { x = 0, y = 0, hx = 0, hy = 1, heading = 0, zmin = 1, zmax = 1 } }, levels = { { z = 0, height = 1 } },
        shell = { axis = { ux = 1, uy = 1 }, depth = 3.5, hall = 2, door = 1, doors = { { x = 0, y = 0, lo = 1, hi = 2 } },
            size = { width = 8, depth = 4, height = 3 }, measured = false } })
    T.equal(ok, false)
    local all = table.concat(errors, "\n")
    for _, part in ipairs({ "building must be", "entry needs", "frame needs", "interior box 1", "level 1 needs",
        "shell.axis must be a unit vector", "shell.floor is missing", "shell door 1 needs",
        "the room is deeper than the volume", "must be experimental" }) do
        T.truthy(string.find(all, part, 1, true) ~= nil)
    end
    T.equal(select(1, D.check("nothing")), false)
end)

T.test("an experimental home is defined but not for sale, unless the tester asks for it", function()
    local catalog = { { id = "a", name = "Home A", price = 1000 },
        { id = "lab", name = "Lab Flat", price = 2000, experimental = true } }
    local w = { money = 10000, payload = nil }
    local bank = { balance = function() return w.money end, room = function() return 1e7 end,
        debit = function(n) w.money -= n return n end, credit = function(n) w.money += n return n end }
    local store = { load = function() return 0, w.payload, nil end, save = function(_, t) w.payload = t return true end }
    local c = Core.new({ catalog = catalog, store = store, bank = bank })
    c:sync()
    T.equal(#c:listings(), 1)
    T.equal(c.index.lab, nil)
    T.equal(c:buy("lab"), false)
    T.equal(#catalog, 2)                                    -- the caller's list is not touched
    local c2 = Core.new({ catalog = catalog, store = store, bank = bank, experimental = true })
    c2:sync()
    T.equal(#c2:listings(), 2)
    T.truthy(c2:buy("lab"))
end)

T.test("one finish for all the partitions of a home, taken back in one step", function()
    local blocks = {}
    local function slot(name)
        return { load = function() return 0, blocks[name] end, save = function(_, t) blocks[name] = t return true end }
    end
    local a = Architect.new({ slots = { slot("A"), slot("B") }, frames = function() return { x = 0, y = 0, z = 0, heading = 0 } end,
        owned = function() return true end })
    a:tick(1)
    T.equal(a:finish("home"), nil)
    T.equal(select(2, a:restyle("home", "c")), "none")
    T.truthy(a:set_walls("home", { { x1 = 0, y1 = 0, x2 = 4, y2 = 0, z = 0, style = "a" },
        { x1 = 0, y1 = 2, x2 = 4, y2 = 2, z = 0, style = "a" }, { x1 = 0, y1 = 4, x2 = 2, y2 = 4, z = 0, style = "d" } }))
    T.equal(a:finish("home"), "a")
    T.equal(select(2, a:restyle("home", "z")), "bad_style")
    T.equal(a:restyle("home", "e"), 3)
    T.equal(a:finish("home"), "e")
    for _, p in ipairs(a:list("home")) do T.truthy(string.sub(p.model, -1) == "e") end
    T.truthy(a:revert("home"))
    T.equal(a:finish("home"), "a")
end)

T.test("the phone offers the wall finish of a home that has partitions, and only then", function()
    local Menu = require("vcl_menu")
    local w = { money = 10000, payload = nil, notes = {}, finish = { a = "c" }, set = {} }
    local bank = { balance = function() return w.money end, room = function() return 1e7 end,
        debit = function(n) w.money -= n return n end, credit = function(n) w.money += n return n end }
    local store = { load = function() return 0, w.payload, nil end, save = function(_, t) w.payload = t return true end }
    local c = Core.new({ catalog = { { id = "a", name = "Home A", price = 1000 }, { id = "b", name = "Home B", price = 1000 } },
        store = store, bank = bank })
    c:sync()
    for _, id in ipairs({ "a", "b" }) do
        T.truthy(c:buy(id))
        for _ = 1, 4 do c:sync() end
    end
    local UI = {
        info = function(label, value) return { kind = "info", label = label, value = value } end,
        action = function(label, fn) return { kind = "action", label = label, fn = fn } end,
        toggle = function(label, value, fn) return { kind = "toggle", label = label, value = value, fn = fn } end,
        submenu = function(label, menu) return { kind = "submenu", label = label, menu = menu } end,
        menu = function(title, rows) return { title = title, rows = rows } end,
        confirm = function(_, _, fn) fn(true) end,
        notify = function(text) table.insert(w.notes, text) end,
        close_all = function() end,
    }
    local function find(menu, part)
        for _, row in ipairs(menu.rows) do
            if string.find(row.label, part, 1, true) then return row end
        end
        return nil
    end
    local act = { finish = { get = function(id) return w.finish[id] end,
        set = function(id, letter) w.set[id] = letter return 3 end } }
    local menu = Menu.build(c, UI, nil, act)
    local home = find(menu, "Home A").menu
    local page = find(home, "Wall finish: Site panel C").menu
    T.equal(#page.rows, 13)                                          -- six finished ones, then the seven panels
    T.equal(page.rows[1].label, "White paint")
    T.equal(page.rows[9].label, "Site panel C (current)")
    page.rows[11].fn()
    T.equal(w.set.a, "e")
    T.truthy(string.find(w.notes[#w.notes], "Partitions of Home A: Site panel E.", 1, true) ~= nil)
    page.rows[1].fn()
    T.equal(w.set.a, "h")
    T.equal(find(find(menu, "Home B").menu, "Wall finish"), nil)     -- no partition there
    T.equal(find(find(Menu.build(c, UI), "Home A").menu, "Wall finish"), nil)
    -- What a room of our own is made of: whole looks, then one part at a time; only for such a home.
    local made = { a = { walls = "white", floor = "oak", ceiling = "white", light = "warm" } }
    act.looks = { can = function(id) return id == "a" end, get = function(id) return made[id] end,
        set = function(id, f) made[id] = f return true end }
    menu = Menu.build(c, UI, nil, act)
    T.equal(find(find(menu, "Home B").menu, "Materials"), nil)
    local mat = find(find(menu, "Home A").menu, "Materials and light").menu
    T.equal(mat.rows[1].label, "Look: Modern (current)")
    find(find(mat, "Floor: Black oak").menu, "Travertine").fn()
    T.equal(made.a.floor, "travertine")
    T.equal(made.a.walls, "white")                                    -- the other parts stay
    mat.rows[2].fn()
    T.equal(made.a.walls, "white_stone")
end)
