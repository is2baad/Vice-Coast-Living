-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The Guide: the card of the first launch, one step at a time, what is kept, and its pages on both screens.
local T = require("vise_test")
local Guide = require("vcl_guide")
local Pages = require("vcl_guide_pages")
local Menu = require("vcl_menu")
local Screen = require("vcl_phone_screen")

local function world(kept, key)
    local w = { kept = kept, said = {}, log = {}, writes = 0, busy = false, f = { gen = 1, homes = 0, pieces = 0 } }
    w.make = function()
        w.g = Guide.new({ key = key or "M",
            prefs = { get = function() return w.kept end, set = function(_, v) w.kept, w.writes = v, w.writes + 1 return true end },
            look = function() return w.f end, busy = function() return w.busy end,
            say = function(t) w.said[#w.said + 1] = t end, log = function(t) w.log[#w.log + 1] = t end })
        return w.g
    end
    function w.run(seconds) for _ = 1, math.ceil(seconds * 5) do w.g:tick(0.2) end end
    w.make()
    return w
end

T.test("the first launch: nothing while the game loads, then the card, then the first step, once", function()
    local w = world(nil)
    w.f = nil
    w.run(60)
    T.equal(w.g:note(), nil)                                -- the game is not ready
    w.f = { gen = 1, homes = 0 }
    w.run(Guide.CALM - 2)
    T.equal(w.g:note(), nil)
    w.run(4)
    local n = w.g:note()
    T.truthy(n ~= nil and n.keys[1][1] == "M" and n.keys[2][1] == "O", "the card, with its keys")
    T.equal(#w.said, 0)
    w.run(Guide.CARD + 1)
    T.equal(w.g:note(), nil)
    T.equal(w.kept, "+w")
    w.run(Guide.AFTER + 2)
    T.equal(#w.said, 1)
    T.equal(w.said[1], "First step: a home of your own. Press M, then Guide.")
    w.run(300)
    T.equal(#w.said, 1)                                     -- not again in this session
    w.make()
    w.run(60)
    T.equal(w.g:note(), nil)                                -- the next launch: no card, the step once
    T.equal(#w.said, 2)
end)

T.test("a menu of VCL opened over the card: the card leaves, and nothing is said over the menu", function()
    local w = world(nil)
    w.run(Guide.CALM + 2)
    T.truthy(w.g:note() ~= nil)
    w.busy = true
    T.equal(w.g:note(), nil)                                -- not drawn over it at once
    w.run(120)
    T.equal(#w.said, 0)
    T.equal(w.kept, "+w")
    w.busy = false
    w.run(Guide.AFTER + 2)
    T.equal(#w.said, 1)
end)

T.test("each thing done is noticed, and the next one is suggested after the message of the action", function()
    local w = world("+w")
    w.run(Guide.CALM + 2)
    w.f.homes = 1
    w.run(2)
    T.equal(#w.said, 1)                                     -- the purchase speaks for itself first
    w.run(Guide.AFTER)
    T.truthy(w.said[2]:find("press E", 1, true))
    w.f.inside, w.f.pieces = "a", 5                         -- a home that comes furnished
    w.run(Guide.AFTER + 3)
    T.truthy(w.said[3]:find("Furnishing", 1, true))
    T.truthy(not w.g:has("p"), "the furniture that was there is not his work")
    w.f.pieces = 6
    w.run(Guide.AFTER + 3)
    T.truthy(w.said[4]:find("save your game", 1, true))
    w.run(Guide.CARD * 3 + 3)
    T.truthy(w.said[5]:find("rent a home out", 1, true))    -- told to save: that does not hold the rest back
    w.f.rented = true
    w.run(Guide.AFTER + 3)
    T.equal(w.said[6], Guide.DONE)
    T.equal(string.sub(w.kept, 1, 1), "-")
    local n = #w.said
    w.f.homes = 9
    w.run(300)
    T.equal(#w.said, n)
end)

T.test("another home entered: its furniture is not counted as placed", function()
    local w = world("+wbe")
    w.f = { gen = 1, homes = 2, inside = "a", pieces = 2 }
    w.run(3)
    w.f.inside, w.f.pieces = "b", 40
    w.run(3)
    T.truthy(not w.g:has("p"))
end)

T.test("a player who has homes already: one line, no card, no step; the Guide can be turned on again", function()
    local w = world(nil)
    w.f.homes = 3
    w.run(400)
    T.equal(#w.said, 1)
    T.equal(w.said[1], "New: a Guide, with How do I...? Press M to find it in the menu.")
    T.equal(w.kept, "-wbs")
    w.make()
    w.run(200)
    T.equal(#w.said, 1)
    w.g:set(true)
    w.run(60)
    T.truthy(w.said[2]:find("press E", 1, true))
    w.g:set(false)
    w.run(300)
    T.equal(#w.said, 2)
end)

T.test("homes in the save that is loaded mean that the player saved; a step he skipped is not asked for", function()
    local w = world("+wbeprt")
    w.f = { gen = 7, homes = 1 }
    w.run(2)
    T.truthy(w.g:has("s"))
    T.equal(w.g:next(), nil)
end)

T.test("what is kept is one short text; a text of a later version keeps its letters; a broken one is a first launch", function()
    local w = world("+wZ")
    w.f.homes = 1
    w.run(2)
    T.truthy(w.kept:find("Z", 1, true))
    for _, bad in ipairs({ 12, {}, "", "hello" }) do
        local b = world(bad)
        T.truthy(b.g.first)
    end
    w = world(nil)
    w.g.o.prefs.set = function() error("disk") end
    w.run(120)                                              -- a refused write breaks nothing
    T.truthy(#w.said >= 1)
end)

T.test("the key of the edition: beside a room builder O opens VCL, and no text says M", function()
    local w = world(nil, "O")
    w.run(Guide.CALM + 2)
    local n = w.g:note()
    T.equal(n.keys[1][1], "O")
    for _, k in ipairs(n.keys) do T.truthy(k[1] ~= "M") end
    for _, t in ipairs(Pages.HOW) do
        for _, line in ipairs(t) do T.truthy(not w.g:words(line):find("%f[%w]M%f[%W]"), line) end
    end
    for _, s in ipairs(Guide.STEPS) do T.truthy(not w.g:words(s.say):find("%f[%w]M%f[%W]"), s.say) end
    T.truthy(w.g:words(Guide.STEPS[1].say):find("Press O", 1, true))
end)

-- The pages, on the app and on the side menu -----------------------------------------------------------------------
local function core(owned)
    local c = { ready = true, index = { v = { id = "v", name = "Capri Villa", price = 900000 } }, state = { owned = {} }, bank = { balance = function() return 1000 end } }
    if owned then c.state.owned.v = { paid = 900000 } end
    function c.listings() return { { id = "v", name = "Capri Villa", owned = owned == true, price = 900000, paid = 900000, resale = 720000 } } end
    function c.history() return {} end
    function c.resale_price() return 720000 end
    return c
end
local function walk(menu, path)
    for _, key in ipairs(path) do
        local found
        for _, r in ipairs(menu.rows) do if r.data and r.data.key == key then found = r end end
        T.truthy(found ~= nil, "a row leads to " .. key)
        menu = found.menu
    end
    return menu
end
local function labels(menu)
    local out = {}
    for _, r in ipairs(menu.rows) do out[r.label] = r end
    return out
end

T.test("the pages: the quick actions lead to the rows of the menu itself", function()
    local w = world("+w")
    local ui = Screen.interface({ paths = { {} }, sels = { {} }, tab = 1 })
    local entered = 0
    local extra = { ui.submenu("Homes at doors", ui.menu("Homes at doors", {})), ui.action("Furnishing (side menu)", function() entered = entered + 1 end) }
    local root = Menu.build(core(false), ui, extra, { guide = w.g })
    T.equal(root.rows[2].label, "Guide: Get your first home")
    local g = labels(walk(root, { "guide" }))
    for _, name in ipairs({ "Buy my first home", "Create an apartment", "Furnishing (side menu)", "Learn VCL Studio", "Manage my homes", "How do I...?", "Keys" }) do
        T.truthy(g[name] ~= nil, name)
    end
    g["Furnishing (side menu)"].fn()
    T.equal(entered, 1)
    T.truthy(labels(walk(root, { "guide", "guide:buy" }))["Capri Villa - For sale"] ~= nil)
    T.truthy(labels(walk(root, { "guide", "guide:create" }))["Homes at doors"] ~= nil)
    T.equal(#walk(root, { "guide", "guide:how" }).rows, 12)
    g["Tell me the next step"].fn(false)
    root = Menu.build(core(true), ui, extra, { guide = w.g })
    T.equal(root.rows[#root.rows].label, "Guide")           -- off: at the end, quiet
    g = labels(walk(root, { "guide" }))
    T.truthy(g["Buy a home"] ~= nil and g["Next step"] == nil)
    T.truthy(labels(walk(root, { "guide", "guide:mine" }))["Capri Villa - Yours"] ~= nil)
end)

T.test("a Guide that breaks takes nothing else with it", function()
    local ui = Screen.interface({ paths = { {} }, sels = { {} }, tab = 1 })
    local root = Menu.build(core(false), ui, nil, { guide = { row = function() error("no") end } })
    T.truthy(#root.rows >= 3)
end)
