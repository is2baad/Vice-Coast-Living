-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The memory of the app and of a purchase, with many homes: what is made at every tick, every second and at every save.
-- (Seen in game on 27 Dec 2026: nine homes, the app open, one more bought: the heap of the script came near its limit.)
local T = require("vise_test")
local Screen = require("vcl_phone_screen")
local Frame = require("vcl_phone_frame")
local Methods = require("vcl_methods")
local Menu = require("vcl_menu")
local Core = require("vcl_core")
local Letting = require("vcl_letting_pages")
local Dev = require("vcl_development")

-- UI that counts the rows it makes.
local function library()
    local U = { made = 0 }
    local function row(t) U.made += 1 return t end
    U.info = function(label, value) return row({ kind = "info", label = label, value = value }) end
    U.action = function(label, fn) return row({ kind = "action", label = label, fn = fn }) end
    U.toggle = function(label, value, fn) return row({ kind = "toggle", label = label, value = value, fn = fn }) end
    U.submenu = function(label, menu) return row({ kind = "submenu", label = label, menu = menu }) end
    U.menu = function(title, rows) return { title = title, rows = rows } end
    U.tag = function(r, kind, data) r.tag, r.data = kind, data return r end
    U.confirm, U.notify, U.close_all = function() end, function() end, function() end
    return U
end

local function estate(n)
    local catalog, money, payload = {}, 100000000, nil
    for i = 1, n do catalog[i] = { id = "h" .. i, name = "Home " .. i, price = 1000 * i, district = "Tequesta", remote = i % 2 == 0,
        doors = { { x = i * 10, y = 0, z = 0, hash = i } } } end
    local core = Core.new({ catalog = catalog,
        store = { load = function() return 0, payload, nil end, save = function(_, text) payload = text return true end },
        bank = { balance = function() return money end, room = function() return 1e9 end,
            debit = function(v) money -= v return v end, credit = function(v) money += v return v end } })
    core:sync()
    for i = 1, n do
        core:buy("h" .. i)
        for _ = 1, 4 do core:sync() end
        T.wait(1)
    end
    T.equal(#core:owned(), n)
    return core
end

T.test("a save of the homes does not read the buildings nobody has touched", function()
    local reads, list = 0, {}
    for i = 1, 40 do
        list[i] = setmetatable({ id = "b" .. i, verified = false }, { __index = function() reads += 1 return nil end })
    end
    local facts = Methods.facts({ { site = "b7", x = 0, y = 0, z = 0 } }, { b9 = "bad" }, nil, false)
    local out = Methods.report(list, facts)
    T.equal(reads, 0)
    T.equal(out.b7, Methods.of_building(list[7], facts(list[7])) .. "|1")
    T.equal(out.b9, Methods.UNSUPPORTED .. "|0")
    T.equal(out.b8, nil)
    T.equal(facts(list[1]), facts(list[2]))             -- one table for all those without anything to say
    T.equal(facts(list[1]).remote, 0)
    T.equal(facts(list[9]).mark, "bad")
    list[3].units = 4                                   -- written by a layout of the Studio
    T.equal(facts(list[3]).units, 4)
end)

T.test("the pages of the homes are made when they are opened", function()
    local few, many = library(), library()
    Menu.build(estate(2), few)
    local core = estate(12)
    local menu = Menu.build(core, many)
    local each = (many.made - few.made) / 10
    T.truthy(each <= 1, "rows made for each home: " .. each)
    local before = many.made
    local home, past
    for _, r in ipairs(menu.rows) do
        if r.tag == "property" and r.data.id == "h5" then home = r elseif r.tag == "transactions" then past = r end
    end
    local sell
    for _, r in ipairs(home.menu.rows) do sell = sell or r.kind == "action" and r.tag == "danger" and r end
    T.truthy(sell ~= nil and many.made > before)
    T.equal(rawequal(home.menu.rows, home.menu.rows), true)
    T.equal(#past.menu.rows, 12)
end)

T.test("so are the pages about tenants, and the development page", function()
    local U, asked = library(), 0
    local pages = setmetatable({ incidents = { list = function() return {} end }, core = { owned = function() return {} end },
        rentals = {}, tenants = { list = function() asked += 1 return {} end } }, { __index = Letting })
    local rows = Letting.rows(pages, { UI = U, tag = U.tag, lazy = Menu.lazy })
    T.equal(#rows, 3)
    T.equal(asked, 0)
    T.equal(rows[1].menu.rows[1].label, "Tenants")
    T.equal(asked, 1)
    -- A page that fails still says so, and the reason is in the log.
    local said
    pages.tenants.list = function() error("broken") end
    pages.log = function(t) said = t end
    rows = Letting.rows(pages, { UI = U, tag = U.tag, lazy = Menu.lazy })
    T.equal(rows[1].menu.rows[1].label, "Status")
    T.truthy(string.find(said, "VCL|LETTING|ERROR|page tenants", 1, true))

    local dev, paged = Dev.new({ core = estate(1) }), 0
    local page = dev.page
    dev.page = function(self) paged += 1 return page(self) end
    local row = dev:row(U)
    T.equal(paged, 0)
    T.truthy(#row.menu.rows > 0)
    T.equal(paged, 1)
end)

local function app()
    local s = { keys = {}, texts = {}, circles = 0, laid = 0, money = "5 $", cam = { 0, 0 } }
    s.screen = Screen.new({ log = function() end, draw = {
        rect = function() end, round_rect = function() end, set_alpha = function() end, clip = function() end,
        shape = function(name) if name == "circle" then s.circles += 1 end end,
        text = function(text) s.texts[text] = true end },
        port = { find = function() return 1 end, attach = function() return {} end, detach = function() end, valid = function() return true end,
            paint = function(_, fn) fn(618, 1080) end },
        pointer = { look = function() return 0, 0 end, rel = function() return s.cam[1], s.cam[2] end, cut = function() s.cam = { 0, 0 } end },
        build = function(ui)
            s.toggle = ui.toggle("Locked", s.on == true, function(on) s.on = on end)
            return ui.menu("Vice Coast Living", { ui.info("BuckMe", s.money), s.toggle, ui.action("Ping", function() end) })
        end })
    local layout = s.screen.layout
    s.screen.layout = function(...) s.laid += 1 return layout(...) end
    function s.tick(n)
        s.laid = 0
        for i = 1, n do
            s.texts, s.circles = {}, 0
            s.screen:tick(0.05, function(b) return s.keys[b] == true end)
            if i % 6 == 0 then T.wait(1) end
        end
        return s.laid
    end
    function s.press(b) s.keys[b] = true s.tick(1) s.keys[b] = false return s.tick(1) end
    s.screen.opened = Screen.HINTS                      -- without the words of the first openings
    T.truthy(s.screen:open())
    s.tick(60)
    return s
end

T.test("a page where nothing moves is laid out again once a second, not at every tick, and drawn at every tick", function()
    local s = app()
    local n = s.tick(40)                                -- two seconds
    T.truthy(n <= 4, "laid out " .. n .. " times in 40 ticks")
    T.truthy(s.texts["5 $"])
    s.money = "7 $"                                     -- a live figure is on the glass a second later at most
    s.tick(25)
    T.truthy(s.texts["7 $"])
end)

T.test("what a key changes shows at once, and what moves is laid out at every tick", function()
    local s = app()
    s.keys.down = true
    s.tick(1)
    T.equal(s.laid, 1)
    s.keys.down = false
    s.tick(30)
    s.keys.select = true
    s.tick(1)
    T.equal(s.on, true)
    T.equal(s.laid, 1)
    s.keys.select = false
    s.tick(20)
    s.screen.ui.notify("Hello")
    T.equal(s.tick(6), 6)
    T.truthy(s.texts["Hello"])
end)

T.test("the pointer moves over a page that stays as it is", function()
    local s = app()
    s.press("pointer")
    s.tick(120)                                         -- the message about the mouse goes away
    T.truthy(s.screen.ptr ~= nil)
    local seen, x, own = 0, s.screen.ptr.x, s.circles    -- (own: the page has a round mark too; the pointer at rest is not drawn)
    s.laid = 0
    for i = 1, 10 do
        s.cam = { i % 2 == 0 and 0.03 or -0.02, 0 }
        s.texts, s.circles = {}, 0
        s.screen:tick(0.05, function() return false end)
        if s.circles == own + 2 then seen += 1 end
    end
    T.truthy(s.screen.ptr.x ~= x, "it moved")
    T.truthy(seen >= 9, "seen " .. seen .. " times")
    T.truthy(s.laid <= 3, "laid out " .. s.laid .. " times")
end)

T.test("the texts of the phone share one table of options", function()
    local seen, sizes = {}, {}
    local F = Frame.new({ rect = function() end, text = function(_, _, _, o) seen[o] = true sizes[#sizes + 1] = o.size return 1, 1 end })
    F.set(1920, 1080)
    F.draw.text("a", 0, 0, { size = 20, align = "right", tracking = 2 })
    F.draw.text("b", 0, 0, { size = 40 })
    local n = 0
    for o in pairs(seen) do
        n += 1
        T.equal(o.align, nil)                           -- nothing of the text before stays in it
        T.equal(o.tracking, nil)
    end
    T.equal(n, 1)
    T.near(sizes[2], 2 * sizes[1], 0.001)
end)

T.test("the access of the homes at doors is not made for the other scripts", function()
    local core = estate(4)
    T.equal(#core:access(), 4)
    local built = core:access(true)
    T.equal(#built, 2)
    for _, e in ipairs(built) do T.truthy(e.id == "h1" or e.id == "h3") end
end)
