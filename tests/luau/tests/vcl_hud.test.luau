-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The furnishing HUD (vcl_hud): the card, the dock of keys, what moves, and the budget of pieces a frame.
-- A stand-in drawing module records what is drawn; one test goes through the real library.

local T = require("vise_test")
local Hud = require("vcl_hud")

local function recorder(width)
    local s = { list = {}, n = 0, alpha = 1 }
    local d = {}
    local function add(kind, x, y, w, h, extra)
        s.n = s.n + 1
        s.list[#s.list + 1] = { kind = kind, x = x, y = y, w = w, h = h, alpha = s.alpha, extra = extra }
    end
    function d.set_alpha(a) s.alpha = a end
    function d.rect(x, y, w, h, c) add("rect", x, y, w, h, c) end
    function d.shape(name, x, y, w, h, c) add("shape:" .. name, x, y, w, h, c) end
    function d.line(x1, y1, x2, y2, thick, c) add("line", x1, y1, x2 - x1, y2 - y1, c) end
    function d.cap_size(cap) return cap * 1.4 end
    function d.measure(text, size) return #text * size * 0.5 end
    function d.width() return width or 1920 end
    function d.count() return s.n end
    function d.text(text, x, y, o)
        T.equal(type(x), "number") T.equal(type(y), "number")
        for k, v in pairs(o or {}) do
            if k == "size" or k == "max_width" or k == "tracking" then T.equal(type(v), "number") end
        end
        local letters = 0
        for _ in string.gmatch(text, "%S") do letters = letters + 1 end
        s.n = s.n + letters - 1
        add("text", x, y, 0, 0, text)
        return #text * (o and o.size or 16) * 0.5, 20
    end
    function d.find(what)
        for _, e in ipairs(s.list) do
            if e.kind == "text" and e.extra == what then return e end
        end
    end
    function d.clear() s.list, s.n = {}, 0 end
    d.state = s
    return d
end

local function settle()
    for _ = 1, 40 do Hud.tick(0.016) end
end

local SOFA = {
    title = "FURNISHING - TRIAL HOME 1", name = "Modular couch 01",
    stats = { { "Mode", "Aim + grid" }, { "Rotation", "90.0°" }, { "Height", "On surface" }, { "Step", "10 cm / 15°" }, { "Collision", "On" } },
    hints = { { "LMB", "Place" }, { "RMB", "Cancel" }, { "← →", "Rotate" }, { "↑ ↓", "Variant" }, { "Shift", "Height" }, { "G", "Options" } },
}

T.test("the card shows where we are, the piece and its figures; the dock shows every key in its cap", function()
    Hud.reset()
    local d = recorder()
    settle()
    local texts, keys = Hud.draw(d, SOFA)
    T.equal(keys, 6)
    T.equal(texts, 2 + 5 * 2 + 6 * 2)
    for _, want in ipairs({ "FURNISHING - TRIAL HOME 1", "Modular couch 01", "MODE", "Aim + grid", "ROTATION", "90.0°", "COLLISION", "On",
        "LMB", "Place", "← →", "Rotate", "G", "Options" }) do
        T.truthy(d.find(want) ~= nil, "drawn: " .. want)
    end
    -- the card is at the top left, the dock at the bottom, and the keys go from left to right
    T.truthy(d.find("Modular couch 01").y < 140, "the name near the top")
    T.truthy(d.find("LMB").y > 960, "the keys at the bottom")
    T.truthy(d.find("LMB").x > Hud.RADAR, "clear of the game's map in the bottom left corner")
    T.truthy(d.find("FURNISHING - TRIAL HOME 1").y > Hud.TOP, "the card under the game's health bars")
    T.truthy(d.find("LMB").x < d.find("RMB").x and d.find("RMB").x < d.find("G").x, "in the order given")
    T.truthy(d.find("Place").x > d.find("LMB").x, "what a key does comes after it")
    T.truthy(d.state.n <= Hud.BUDGET + 12, "pieces: " .. d.state.n)
end)

T.test("the older way of giving the keys still works, and a key with no name is only its text", function()
    local list = Hud.split("Mouse: aim | Left click or Enter: place | Close")
    T.equal(#list, 3)
    T.equal(list[1][1], "Mouse") T.equal(list[1][2], "aim")
    T.equal(list[2][1], "Left click or Enter") T.equal(list[2][2], "place")
    T.equal(list[3][1], "") T.equal(list[3][2], "Close")
    Hud.reset()
    local d = recorder()
    settle()
    local texts, keys = Hud.draw(d, { title = "T", name = "N", lines = { { "Pieces", "3" } }, keys = "Mouse: aim | Close" })
    T.equal(keys, 2)
    T.equal(texts, 2 + 2 + 3)
    T.truthy(d.find("PIECES") ~= nil and d.find("Close") ~= nil, "lines are taken as figures")
end)

T.test("a frame never goes over the budget: the last keys are left out, the card and the message stay", function()
    Hud.reset()
    local d = recorder()
    settle()
    local many = {}
    for i = 1, 40 do many[i] = { "Key" .. i, "does something long " .. i } end
    local _, keys = Hud.draw(d, { title = "EDIT MODE - A HOME WITH A VERY LONG NAME INDEED", name = "A piece with a long name too",
        stats = SOFA.stats, message = "Outside your home: bring the piece closer.", warn = true, hints = many })
    T.truthy(keys < 40 and keys >= 4, "some keys only: " .. keys)
    T.truthy(d.state.n <= Hud.BUDGET, "pieces: " .. d.state.n)
    T.truthy(d.find("Outside your home: bring the piece closer.") ~= nil, "the message is drawn")
    T.truthy(d.find("Key1") ~= nil and d.find("Key40") == nil, "the first keys are the ones kept")
end)

T.test("a narrow screen: the dock goes on two lines", function()
    Hud.reset()
    local d = recorder(700)
    settle()
    Hud.draw(d, SOFA)
    T.truthy(d.find("LMB").y < d.find("G").y, "the last key is on the line below")
    T.truthy(d.find("G").x > 0 and d.find("G").x < 700 and d.find("LMB").x > 0, "each line in the middle of the screen: " .. d.find("LMB").x .. ", " .. d.find("G").x)
end)

T.test("motion: the HUD slides in, the name of a new piece arrives from the right, a message pops", function()
    Hud.reset()
    local d = recorder()
    Hud.tick(1)                                         -- a second without the HUD
    Hud.draw(d, SOFA)
    local first = d.find("FURNISHING - TRIAL HOME 1")
    T.truthy(first.alpha < 0.2, "it starts see-through: " .. first.alpha)
    local x_start = first.x
    for _ = 1, 6 do Hud.tick(0.016) end
    T.wait(0.05)
    d.clear()
    Hud.draw(d, SOFA)
    local mid = d.find("FURNISHING - TRIAL HOME 1")
    T.truthy(mid.x > x_start and mid.alpha > first.alpha, "then comes in from the left")
    for i = 1, 40 do
        Hud.tick(0.016) d.clear() Hud.draw(d, SOFA)
        if i % 8 == 0 then T.wait(0.05) end             -- the script budget is per moment of game time
    end
    local rest = d.find("Modular couch 01").x
    T.equal(d.find("FURNISHING - TRIAL HOME 1").alpha, 1)
    -- another piece
    local other = { title = SOFA.title, name = "Floor lamp 02", stats = SOFA.stats, hints = SOFA.hints }
    d.clear()
    Hud.draw(d, other)
    local n = d.find("Floor lamp 02")
    T.truthy(n.x > rest and n.alpha < 0.2, "the new name starts on the right, see-through")
    T.equal(d.find("FURNISHING - TRIAL HOME 1").alpha, 1)       -- the rest of the card does not move
    for i = 1, 30 do
        Hud.tick(0.016) d.clear() Hud.draw(d, other)
        if i % 8 == 0 then T.wait(0.05) end
    end
    T.equal(d.find("Floor lamp 02").x, rest)
    -- a message
    other.message, other.warn = "Too low: under the floor of the home.", true
    d.clear()
    Hud.draw(d, other)
    T.truthy(d.find(other.message).alpha < 0.2, "the message pops in")
    for i = 1, 30 do
        Hud.tick(0.016) d.clear() Hud.draw(d, other)
        if i % 8 == 0 then T.wait(0.05) end
    end
    T.equal(d.find(other.message).alpha, 1)
    -- gone for a moment, then back: it slides in again
    Hud.tick(0.25) Hud.tick(0.25)
    d.clear()
    Hud.draw(d, other)
    T.truthy(d.find("FURNISHING - TRIAL HOME 1").alpha < 0.2, "slides in again after a pause")
end)

T.test("the pointer, the crosshair and the arrows: few pieces, wider and pink on a piece", function()
    Hud.reset()
    local d = recorder()
    T.equal(Hud.pointer(d, 960, 540, false), 3)
    local ring
    for _, e in ipairs(d.state.list) do if e.kind == "shape:ring" then ring = e end end
    local cold = ring.w
    d.clear()
    T.equal(Hud.pointer(d, 960, 540, true), 3)
    for _, e in ipairs(d.state.list) do if e.kind == "shape:ring" then ring = e end end
    T.truthy(ring.w > cold, "wider on a piece")
    T.equal(ring.extra[1], 255) T.equal(ring.extra[2], 62)
    d.clear()
    T.equal(Hud.crosshair(d, 960, 540, false), 3)
    d.clear()
    local arrows = { { axis = "x", ax = 0, ay = 0, bx = 80, by = 0 }, { axis = "y", ax = 0, ay = 0, bx = 0, by = -80 },
        { axis = "z", ax = 0, ay = 0, bx = 40, by = 40 } }
    T.equal(Hud.gizmo(d, 960, 540, arrows, nil), 6)
    d.clear()
    T.equal(Hud.gizmo(d, 960, 540, arrows, "y"), 7)        -- the arrow under the pointer gets a ring
    T.equal(Hud.gizmo(d, 960, 540, {}, nil), 0)
end)

T.test("through the skin: a library with shapes gets the card, one with rectangles only keeps the plain panel", function()
    local Skin = require("vcl_ui")
    Hud.reset()
    local d = recorder()
    local UI = { draw = d }
    function UI.anchor() return 960, 540 end
    function UI.text() error("the plain panel was used") end
    settle()
    local n = Skin.panel(UI, { title = "AMÉNAGEMENT - VILLA", name = "Écran 01", lines = { { "Mode", "Viser" } },
        hints = { { "LMB", "Place" } } })
    T.equal(n, 2 + 2 + 2)
    T.truthy(d.find("AMENAGEMENT - VILLA") ~= nil, "texts are fitted to the game's letters")
    T.truthy(d.find("Ecran 01") ~= nil, "the name too")
    T.equal(Skin.pointer(UI, 10, 10, true), 3)
    T.equal(Skin.crosshair(UI, false), 3)
    -- switched off: the plain panel
    Skin.HUD = false
    local plain = 0
    function UI.text() plain = plain + 1 return 0, 0 end
    Skin.panel(UI, { title = "T", name = "N", lines = {} })
    Skin.HUD = nil
    T.equal(plain, 2)
end)

T.test("with the game's own library: the HUD of a placement fits in a frame", function()
    local Draw = require("ui_kit_draw")
    T.wait(0.05)
    Hud.reset()
    Draw.use("record")
    settle()
    -- a new HUD starts transparent and slides in: drawn at every frame, as in the game
    for k = 1, 40 do
        Hud.tick(0.016)
        Draw.begin_frame(0.016)
        Hud.draw(Draw, SOFA)
        Draw.end_frame()
        if k % 5 == 0 then T.wait(0.05) end
    end
    for _ = 1, 2 do
        Draw.begin_frame(0.016)
        local ok, a, b = pcall(Hud.draw, Draw, SOFA)
        T.truthy(ok, "drawn without an error: " .. tostring(a))
        T.equal(b, 6)
        T.truthy(Draw.count() > 60 and Draw.count() <= Hud.BUDGET, "pieces in a frame: " .. Draw.count())
        Hud.pointer(Draw, 900, 500, true)
        Hud.gizmo(Draw, 960, 540, { { axis = "x", ax = 0, ay = 0, bx = 80, by = 0 } }, "x")
        Draw.end_frame()
        T.wait(0.05)
    end
end)

T.test("the card of the first launch: its words stand above its keys on every screen, it fades, and it costs little", function()
    local Check = require("vcl_text_check")
    local Guide = require("vcl_guide")
    local g = Guide.new({ key = "M", prefs = { get = function() end, set = function() end }, look = function() end, busy = function() return false end, say = function() end })
    g.card = { age = 0 }
    local card = g:note()
    for _, size in ipairs(Check.SCREENS) do
        Check.at(size[1], size[2])
        local Draw = require("ui_kit_draw")
        local cap = Draw.cap_size(14, "plain")
        T.truthy(Check.lines(card.text, Hud.NOTE_W - Hud.PAD * 2, cap, "plain") <= 2, "lines")
        for _, k in ipairs(card.keys) do
            T.truthy(Check.measure(k[2], cap, "plain") <= Hud.NOTE_W - Hud.PAD * 2 - 60, k[2])
        end
        T.wait(0.05)
    end
    Hud.reset()
    local d = recorder()
    settle()
    Hud.note(d, { title = card.title, name = card.name, text = card.text, keys = card.keys, left = 9 })
    T.truthy(d.state.n > 40 and d.state.n < 260, "pieces: " .. d.state.n)
    T.truthy(d.find(card.keys[1][1]) ~= nil and d.find(card.name) ~= nil)
end)

T.test("the card leaves the corner where the pointer is, and comes back once it is well away", function()
    T.equal(Hud.aside(nil, nil, 960, "right"), nil)
    T.equal(Hud.aside(0, 0, 960, nil), nil)
    T.equal(Hud.aside(-700, -400, 960, nil), "right")
    T.equal(Hud.aside(-400, -400, 960, nil), nil)
    T.equal(Hud.aside(-290, -400, 960, "right"), nil)
    T.equal(Hud.aside(-400, -400, 960, "right"), "right")       -- not back and forth at the edge
    local d = recorder(1920)
    local card = { title = "T", name = "N", lines = {}, hints = {}, side = "right" }
    for _ = 1, 20 do Hud.tick(0.05) d.clear() Hud.draw(d, card) end
    T.near(d.state.list[1].x, 1920 - 40 - 480, 1)
    card.side = nil
    for _ = 1, 20 do Hud.tick(0.05) d.clear() Hud.draw(d, card) end
    T.near(d.state.list[1].x, 40, 1)
end)
