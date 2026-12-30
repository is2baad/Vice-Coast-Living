-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The side panel (the menu opened with M): what is shown, what it costs, how it moves.
local T = require("vise_test")
local Panel = require("vcl_panel")

-- A stand-in for the drawing module: every piece is kept, a text costs one piece a letter.
local function fake_draw()
    local s = { drawn = {}, alpha = 1, n = 0, clip = nil }
    local function add(kind, x, y, w, h, c, text)
        -- (a space is not drawn)
        s.n = s.n + ((kind == "text") and #string.gsub(text, "%s", "") or (kind == "round" and 7 or 1))
        s.drawn[#s.drawn + 1] = { kind = kind, x = x, y = y, w = w, h = h, c = c, text = text, a = s.alpha, clip = s.clip }
    end
    local d = {}
    function d.rect(x, y, w, h, c) add("rect", x, y, w, h, c) end
    function d.round_rect(x, y, w, h, r, c) add("round", x, y, w, h, c) end
    function d.shape(name, x, y, w, h, c) add("shape:" .. name, x, y, w, h, c) end
    function d.icon(name, x, y, w, h)
        add("icon:" .. name, x, y, w, h)
        s.n = s.n + 2                                       -- a button is a disc, a ring and a letter
        return true
    end
    function d.text(text, x, y, o)
        add("text", x, y, 0, 0, o and o.color, text)
        return #text * 10, 20
    end
    function d.cap_size(cap) return cap * 1.4 end
    function d.set_alpha(a) s.alpha = a end
    function d.clip(r) s.clip = r end
    function d.count() return s.n end
    function d.width() return 1920 end
    function d.reset() s.drawn, s.n = {}, 0 end
    function d.texts()
        local out = {}
        for _, p in ipairs(s.drawn) do if p.kind == "text" then out[#out + 1] = p.text end end
        return out
    end
    function d.find(kind)
        for _, p in ipairs(s.drawn) do if p.kind == kind then return p end end
        return nil
    end
    d.s = s
    return d
end

-- A stand-in for a menu of the library: rows, a selected one, the three functions the panel wraps.
local function fake_menu(title, rows, parent)
    local m = { title = title, rows = rows, selected = 1, parent = parent, calls = {} }
    function m.update(self, dt) self.calls[#self.calls + 1] = "update" return true end
    function m._opened(self) self.calls[#self.calls + 1] = "opened" end
    function m._closed(self) self.calls[#self.calls + 1] = "closed" end
    function m.draw() error("the library's own drawing must not be used") end
    return m
end

local function rows_of(n)
    local out = {}
    for i = 1, n do out[i] = { kind = "action", label = "Row number " .. i } end
    return out
end

local function has(list, text)
    for _, t in ipairs(list) do if t == text then return true end end
    return false
end

T.test("a menu keeps its own behaviour: only the drawing changes, and what it wrapped is still called", function()
    Panel.reset()
    local d = fake_draw()
    local m = fake_menu("Portfolio", rows_of(3))
    T.truthy(Panel.attach(m, { draw = d }) == m, "the same menu comes back")
    m:_opened()
    T.truthy(m:update(0.016) == true, "the library's answer is passed on")
    m:draw(true)
    m:_closed()
    T.equal(table.concat(m.calls, ","), "opened,update,closed")
    T.truthy(Panel.attach("not a menu", { draw = d }) == "not a menu", "anything else is left alone")
    local n = #m.calls
    Panel.attach(m, { draw = d })                           -- twice changes nothing
    m:update(0.016)
    T.equal(#m.calls, n + 1)
end)

T.test("what is drawn: the title, where we come from, every row with its value, the highlight on the chosen row", function()
    Panel.reset()
    local d = fake_draw()
    local root = fake_menu("Vice Coast Living", rows_of(2))
    local m = fake_menu("Capri Villa", {
        { kind = "header", label = "Your home" },
        { kind = "info", label = "Status", text = "Yours" },
        { kind = "info", label = "Description", text = "Private home, 8.0 x 7.0 m, reached from this door." },
        { kind = "action", label = "Set GPS" },
        { kind = "toggle", label = "Door locked", value = true },
        { kind = "choice", label = "Rent", options = { "Low", "Fair", "High" }, index = 2 },
        { kind = "slider", label = "Light", min = 0, max = 10, step = 1, value = 4 },
        { kind = "submenu", label = "Furnishing" },
        { kind = "action", label = "Hidden one", hidden = true },
    }, root)
    m.selected, m.footer = 4, "One line of help."
    Panel.attach(m, { draw = d, buttons = { accept = "btn_a", back = "btn_b" } })
    m:_opened()
    for _ = 1, 60 do m:update(0.016) end                    -- everything has arrived
    local drawn = m:draw(true)
    local texts = d.texts()
    T.equal(drawn, 8)
    for _, want in ipairs({ "CAPRI VILLA", "VICE COAST LIVING", "YOUR HOME", "Status", "Yours", "Set GPS", "Door locked", "Rent", "Fair",
        "Light", "4", "Furnishing", "One line of help.", "DESCRIPTION", "Private home, 8.0 x 7.0 m, reached from this door.", "SELECT", "BACK" }) do
        T.truthy(has(texts, want), "drawn: " .. want)
    end
    T.truthy(not has(texts, "Hidden one"), "a hidden row is not drawn")
    local pill = d.find("round")
    T.truthy(pill ~= nil, "a highlight")
    T.truthy(math.abs(pill.y - (Panel.TOP + 3 * Panel.PITCH)) < 0.01, "on the fourth shown row")
    T.truthy(d.find("icon:btn_a") ~= nil and d.find("icon:btn_b") ~= nil, "the two keys, as the pad's buttons")
    -- a root menu says the motto instead of a parent's name
    d.reset()
    Panel.attach(root, { draw = d })
    Panel.reset()
    root:_opened()
    root:update(1)
    root:draw(true)
    T.truthy(has(d.texts(), Panel.KICKER), "the motto on the first page")
end)

T.test("a long list: the chosen row is always shown, the frame stays within its number of pieces", function()
    Panel.reset()
    local d = fake_draw()
    local rows = {}
    for i = 1, 60 do rows[i] = { kind = "info", label = "A fairly long label for row " .. i, text = "and a long value " .. i } end
    for i = 1, 60, 3 do rows[i].kind = "action" end
    local m = fake_menu("Transactions", rows)
    Panel.attach(m, { draw = d })
    m:_opened()
    for _, sel in ipairs({ 1, 13, 58, 31, 4, 60, 1 }) do
        T.wait(0.05)                                        -- the script budget is per moment of game time
        m.selected = sel
        d.reset()
        m:update(1)
        m:draw(true)
        T.truthy(has(d.texts(), rows[sel].label), "the chosen row " .. sel .. " is drawn")
        T.truthy(d.count() <= Panel.BUDGET, "pieces: " .. d.count())
    end
    -- the window itself: as many rows as the room allows, never more than the screen holds
    local list, first, total, slot = Panel.window(rows_of(40), 30, 1, 10000)
    T.equal(#list, Panel.MAX_ROWS)
    T.equal(total, 40)
    T.equal(list[slot], 30)
    T.equal(first, 30 - Panel.MAX_ROWS + 1)
    list, first = Panel.window(rows_of(40), 2, first, 10000)
    T.equal(first, 2)                                       -- going up: the list starts at the chosen row
    list = Panel.window(rows_of(5), 5, 9, 10000)
    T.equal(#list, 5)                                       -- a short list is shown whole, whatever was asked
    list, first, total, slot = Panel.window(rows_of(40), 40, 1, 60)
    T.truthy(#list >= 1 and #list < Panel.MAX_ROWS and list[slot] == 40, "little room: fewer rows, the chosen one among them")
    list = Panel.window({}, 1, 1, 100)
    T.equal(#list, 0)
end)

T.test("motion: the panel slides in once, a page comes from the side it was asked from, the highlight glides", function()
    Panel.reset()
    local d = fake_draw()
    local root = fake_menu("Vice Coast Living", rows_of(6))
    local sub = fake_menu("Portfolio", rows_of(6), root)
    Panel.attach(root, { draw = d })
    Panel.attach(sub, { draw = d })
    local function glass()
        d.reset()
        Panel.state.live:draw(true)
        return d.find("rect")
    end
    local function label_x(text)
        for _, p in ipairs(d.s.drawn) do if p.text == text then return p.x end end
    end
    root:_opened()
    root:update(0.016)
    local g = glass()
    T.truthy(g.x < 0 and g.a < 1, "opening: the panel is still on its way in")
    for _ = 1, 40 do root:update(0.016) end
    T.wait(0.05)
    g = glass()
    T.truthy(g.x == 0 and g.a == 1, "then it is in place")
    local rest = label_x("Row number 1")
    -- deeper: the page arrives from the right ; back: from the left
    sub:_opened()
    sub:update(0.016)
    glass()
    T.truthy(label_x("Row number 1") > rest, "a sub-menu comes from the right")
    T.truthy(d.find("rect").x == 0, "the panel itself does not slide again")
    for _ = 1, 40 do sub:update(0.016) end
    T.wait(0.05)
    root:_opened()
    root:update(0.016)
    glass()
    T.truthy(label_x("Row number 1") < rest, "going back, the page comes from the left")
    for _ = 1, 40 do root:update(0.016) end
    -- the highlight travels to the row instead of jumping
    glass()
    local y1 = d.find("round").y
    root.selected = 5
    root:update(0.016)
    glass()
    local y2 = d.find("round").y
    T.truthy(y2 > y1 and y2 < Panel.TOP + 4 * Panel.PITCH, "on its way")
    for i = 1, 60 do
        root:update(0.016)
        Panel.state.live:draw(true)
        if i % 10 == 0 then T.wait(0.05) end
    end
    glass()
    T.truthy(math.abs(d.find("round").y - (Panel.TOP + 4 * Panel.PITCH)) < 0.6, "arrived")
    -- closed and opened again at once (a menu that rebuilds itself): no new slide ; later: a new one
    root:_closed()
    Panel.tick(0.1)
    root:_opened()
    root:update(0.016)
    T.truthy(glass().x == 0, "a quick reopening does not slide in again")
    root:_closed()
    for _ = 1, 8 do Panel.tick(0.25) end                    -- (one tick never counts for more than a quarter of a second)
    root:_opened()
    root:update(0.016)
    T.truthy(glass().x < 0, "a new opening does")
end)

T.test("a switch slides, and a row that is off is pale", function()
    Panel.reset()
    local d = fake_draw()
    local t = { kind = "toggle", label = "Door locked", value = false }
    local m = fake_menu("Home", { t, { kind = "action", label = "Sell", disabled = true } })
    Panel.attach(m, { draw = d })
    m:_opened()
    for i = 1, 40 do
        m:update(0.016)
        m:draw(true)
        if i % 10 == 0 then T.wait(0.05) end
    end
    T.equal(t._knob, 0)
    t.value = true
    m:update(0.016)
    m:draw(true)
    T.truthy(t._knob > 0 and t._knob < 1, "the knob is on its way")
    for i = 1, 60 do
        m:update(0.016)
        m:draw(true)
        if i % 10 == 0 then T.wait(0.05) end
    end
    T.truthy(t._knob > 0.99, "then on")
    d.reset()
    m:draw(true)
    for _, p in ipairs(d.s.drawn) do
        if p.text == "Sell" then T.truthy(p.a < 0.5, "a row that cannot be used is pale") end
    end
end)

T.test("the keys at the foot: names in caps with the keyboard, the pad's buttons with a pad", function()
    Panel.reset()
    local d = fake_draw()
    local m = fake_menu("Home", { { kind = "action", label = "One" } })
    local device = "keyboard"
    Panel.attach(m, { draw = d, buttons = { accept = "btn_a", back = "btn_b" }, key = function(action)
        if device == "pad" then return nil end
        return ({ accept = "Enter", back = "Backspace" })[action]
    end })
    m:_opened()
    for _ = 1, 60 do m:update(0.016) end
    m:draw(true)
    local function at(text)
        for _, p in ipairs(d.s.drawn) do if p.kind == "text" and p.text == text then return p.x end end
        return nil
    end
    T.truthy(at("ENTER") ~= nil and at("BACKSPACE") ~= nil, "the names of the keys")
    T.truthy(d.find("icon:btn_a") == nil, "no pad button with the keyboard")
    T.truthy(at("ENTER") < at("SELECT") and at("SELECT") < at("BACKSPACE") and at("BACKSPACE") < at("BACK"), "key, word, key, word")
    device = "pad"
    d.reset()
    m:draw(true)
    T.truthy(at("ENTER") == nil and d.find("icon:btn_a") ~= nil, "the pad's buttons with a pad")
    m:_closed()
end)

T.test("with the real library: a menu made through the VCL wrapper is drawn by the panel, within the game's limit", function()
    local UI = require("vcl_ui").wrap(require("ui_kit"))
    local Draw = require("ui_kit_draw")
    T.wait(0.05)                                            -- the script budget is per moment of game time
    local rows = {}
    for i = 1, 30 do rows[i] = UI.action("A property with a rather long name number " .. i, function() end) end
    rows[2] = UI.toggle("Door locked", true, function() end)
    rows[3] = UI.info("Balance", "3 890 000 $")
    local m = UI.menu("Vice Coast Living", rows, { footer = "Enter: select. Backspace: back." })
    T.truthy(m._vcl_panel == true, "the panel is attached")
    Draw.use("record")
    m:_opened()
    m:update(1)
    T.wait(0.05)
    -- Three whole frames in one moment of game time: one frame costs under a third of what a script may spend.
    for _ = 1, 3 do
        Draw.begin_frame(0.016)
        local ok, err = pcall(m.draw, m, true)
        T.truthy(ok, "drawn without an error: " .. tostring(err))
        T.truthy(Draw.count() > 60 and Draw.count() <= 340, "pieces in a frame: " .. Draw.count())
        Draw.end_frame()
    end
    m:_closed()
end)

-- Seen in game: "Flat free ground, off the r..", "No model at this door in the map fi..". A page of plain lines has no way to
-- show the rest of a cut one.
T.test("a long value goes on up to three lines under its label, and the rows below move down", function()
    local d = fake_draw()
    local long = "Go into your home. Press O, Furnishing, Catalog. Aim at the floor, then left click to place it."
    local m = fake_menu("How to", { { kind = "info", label = "Step 1", text = long }, { kind = "info", label = "Step 2", text = "Short" },
        { kind = "info", label = "Step 3", text = string.rep("word ", 80) } })
    Panel.reset()
    Panel.state.age = 9
    Panel.draw(m, true, { draw = d, buttons = {}, key = function() return "Enter" end })
    local lines = Panel.lines(m.rows[1], d)
    T.truthy(#lines >= 2 and #lines <= Panel.LINES)
    T.equal(table.concat(lines, " "), long)
    T.equal(Panel.lines(m.rows[2], d), nil)
    local cut = Panel.lines(m.rows[3], d)
    T.equal(#cut, Panel.LINES)
    T.equal(string.sub(cut[#cut], -2), "..")
    T.truthy(Panel.height(m.rows[1], d) > Panel.height(m.rows[2], d))
    m.rows[1].text = "Now short"
    T.equal(Panel.lines(m.rows[1], d), nil, "the lines follow the text")
end)

T.test("what a row says about itself is at the foot of the panel while it is chosen, else the page's own words", function()
    local d = fake_draw()
    local m = fake_menu("Page", { { kind = "action", label = "A", detail = "Off: you walk through it." }, { kind = "action", label = "B" } })
    m.footer = "The words of the page"
    Panel.reset()
    Panel.state.age = 9
    local deps = { draw = d, buttons = {}, key = function() return "Enter" end }
    local function shown(text) return string.find(table.concat(d.texts(), "\n"), text, 1, true) ~= nil end
    Panel.draw(m, true, deps)
    T.truthy(shown("Off: you walk through it.") and not shown("The words of the page"))
    d.reset()
    m.selected = 2
    Panel.draw(m, true, deps)
    T.truthy(shown("The words of the page") and not shown("Off: you walk through it."))
end)

T.test("a question over the menu: the panel writes nothing, the letters are for the question", function()
    local d = fake_draw()
    local m = fake_menu("Page", rows_of(8))
    m.footer = "The words of the page"
    Panel.reset()
    Panel.draw(m, true, { draw = d, buttons = {} })
    T.truthy(d.count() > 100)
    d.reset()
    T.equal(Panel.draw(m, false, { draw = d, buttons = {} }), 0)
    T.equal(#d.texts(), 0)
    T.truthy(d.count() < 12)
end)

T.test("a message while a menu is open is on the panel, within the budget ; not read, it goes to the game's notice", function()
    local d = fake_draw()
    local m = Panel.attach(fake_menu("Page", rows_of(30)), { draw = d, buttons = {} })
    local said = "The garage still holds a car. Move it to another garage, or drive it out, then sell the home."
    Panel.reset()
    T.equal(Panel.say(said), false)                     -- no menu: not for the panel
    m:_opened()
    T.equal(Panel.say(said), true)
    m:update(0.25)
    m:draw(true)
    T.truthy(string.find(table.concat(d.texts(), "\n"), said, 1, true))
    T.truthy(d.count() <= Panel.BUDGET)
    T.equal(Panel.unread(), nil)                        -- the menu is still there
    m:_closed()
    T.equal(Panel.unread(), said)
    T.equal(Panel.unread(), nil)                        -- once
    m:_opened()
    Panel.say(said)
    for _ = 1, 10 do m:update(0.25) end
    m:_closed()
    T.equal(Panel.unread(), nil)                        -- read on the panel
    m:_opened()
    Panel.say(said)
    for _ = 1, 40 do m:update(0.25) end
    d.reset()
    m:draw(true)
    T.truthy(not string.find(table.concat(d.texts(), "\n"), said, 1, true))
    Panel.reset()
end)

T.test("a name wider than its place is written smaller, never under the figure beside it", function()
    local d = fake_draw()
    local sizes = {}
    d.measure = function(text, size) return #text * size * 0.5 end
    local text = d.text
    d.text = function(t, x, y, o) sizes[t] = o.size return text(t, x, y, o) end
    local m = fake_menu("P", { { kind = "action", label = "Short", badge = "10x10x10" }, { kind = "action", label = "A rather long name of a thing to place", badge = "196x247x92" } })
    Panel.reset()
    Panel.state.age = 9
    Panel.draw(m, true, { draw = d, buttons = {}, key = function() return "Enter" end })
    T.truthy(sizes["A rather long name of a thing to place"] < sizes["Short"])
    T.truthy(sizes["A rather long name of a thing to place"] >= sizes["Short"] * 0.78 - 0.01)
end)
