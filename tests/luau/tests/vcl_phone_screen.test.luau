-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The VCL app on the glass of the phone: taking and giving back the glass, the tabs, the pages, the question
-- sheet, the message, what moves by itself, the drawing budget, and the same menu description as the side menu.
local T = require("vise_test")
local Screen = require("vcl_phone_screen")
local Core = require("vcl_core")
local Menu = require("vcl_menu")
local Rentals = require("vcl_rentals")

local C = Screen.COLORS

local function setup(build, opts)
    local s = { phone = "phone-1", attached = 0, detached = 0, blocks = 0, claims = {}, keys = {}, logs = {}, frames = 0,
        drawn = {}, alive = true, refuse = false, alpha = 1 }
    s.port = {
        find = function() return s.phone end,
        attach = function(entity, w, h)
            if s.refuse then return nil end
            s.attached += 1
            return { entity = entity, w = w, h = h }
        end,
        detach = function() s.detached += 1 end,
        valid = function() return s.alive end,
        block = function() s.blocks += 1 end,
        claim = function(on) table.insert(s.claims, on) end,
        paint = function(_, fn) s.frames += 1 fn(618, 1080) end,
    }
    -- The drawing calls of ui_kit_draw the app uses, each kept with the alpha it was drawn under.
    s.draw = {
        rect = function(x, y, w, h, c) table.insert(s.drawn, { "rect", x, y, w, h, c, a = s.alpha }) end,
        round_rect = function(x, y, w, h, r, c) table.insert(s.drawn, { "round", x, y, w, h, c, a = s.alpha }) end,
        shape = function(name, x, y, w, h, c) table.insert(s.drawn, { "shape", x, y, w, h, c, name = name, a = s.alpha }) end,
        text = function(text, x, y, o) table.insert(s.drawn, { "text", text, x, y, o, a = s.alpha }) end,
        set_alpha = function(a) s.alpha = a end,
        clip = function() end,
    }
    -- The mouse: a camera the test turns (s.view.pitch, s.view.yaw), and a view that can be frozen.
    -- `game = true` makes it the game's camera: once the mouse rests half a second it eases back to its rest
    -- (home_pitch, home_yaw), as the game's hidden camera does behind the player. `bare = true`: a port without
    -- rel / cut (the pointer then has no way to keep the camera at rest).
    s.view = { pitch = 0, yaw = 0, locked = false, locks = 0, unlocks = 0, holds = 0, refuse = false,
        home_pitch = 0, home_yaw = 0, game = false, cuts = 0, idle = 0, deaf = false }
    s.taps = {}
    s.screen = Screen.new({ port = s.port, draw = s.draw, build = build, log = function(t) table.insert(s.logs, t) end,
        pointer = {
            look = function() return s.view.pitch, s.view.yaw end,
            lock = function(o)
                s.view.focus = type(o) == "table" and o.focus or nil
                if s.view.refuse then return false end
                s.view.locked = true
                s.view.locks += 1
                return true
            end,
            hold = function() s.view.holds += 1 end,
            unlock = function() s.view.locked = false s.view.unlocks += 1 end,
            rel = function() return s.view.yaw - s.view.home_yaw, s.view.pitch - s.view.home_pitch end,
            cut = function(h, r)
                s.view.cuts += 1
                if s.view.deaf then return end              -- a game that does not obey the call
                s.view.yaw, s.view.pitch = s.view.home_yaw + h, s.view.home_pitch + r
                s.view.last_yaw, s.view.last_pitch = s.view.yaw, s.view.pitch
            end,
        } })
    if opts and opts.bare then s.screen.pointer.rel, s.screen.pointer.cut = nil, nil end
    -- The game gives a script a budget of steps for each of its ticks, and so does the test host for each
    -- stretch of a test: the test lets the host breathe every few frames (T.wait), as game frames would.
    -- Whether one frame of the app fits in one tick is a test of its own, at the end of this file.
    s.ticks = 0
    function s.tick(seconds)
        for _ = 1, math.max(1, math.floor((seconds or 0.05) / 0.05 + 0.5)) do
            s.drawn = {}
            if s.view.game then
                local v = s.view
                if v.yaw == v.last_yaw and v.pitch == v.last_pitch then v.idle += 0.05 else v.idle = 0 end
                if v.idle >= 0.5 then
                    v.yaw += (v.home_yaw - v.yaw) * 0.2
                    v.pitch += (v.home_pitch - v.pitch) * 0.2
                    if math.abs(v.yaw - v.home_yaw) < 1e-5 then v.yaw = v.home_yaw end
                    if math.abs(v.pitch - v.home_pitch) < 1e-5 then v.pitch = v.home_pitch end
                end
                v.last_yaw, v.last_pitch = v.yaw, v.pitch
            end
            s.screen:tick(0.05, function(b) return s.keys[b] == true end, function(b)
                local t = s.taps[b] == true
                s.taps[b] = nil
                return t
            end)
            s.ticks += 1
            if s.ticks % 6 == 0 then T.wait(1) end
        end
    end
    function s.press(button)
        s.keys[button] = true
        s.tick()
        s.keys[button] = false
        s.tick()
    end
    -- A press, then the time for what moves to come to rest.
    function s.go(button)
        s.press(button)
        s.tick(0.5)
    end
    function s.shows(part)
        for _, p in ipairs(s.drawn) do
            if p[1] == "text" and string.find(p[2], part, 1, true) then return true end
        end
        return false
    end
    function s.find(part)
        for _, p in ipairs(s.drawn) do
            if p[1] == "text" and string.find(p[2], part, 1, true) then return p end
        end
        return nil
    end
    -- Pieces the game would draw for this frame: a letter is one, a rounded rectangle seven.
    function s.pieces()
        local n = 0
        for _, p in ipairs(s.drawn) do
            if p[1] == "text" then
                for _ in string.gmatch(p[2], "%S") do n += 1 end
            elseif p[1] == "round" then
                n += 7
            else
                n += 1
            end
        end
        return n
    end
    -- The cursor: the wide rounded rectangle in the given colour.
    function s.cursor(color)
        for _, p in ipairs(s.drawn) do
            if p[1] == "round" and p[6] == (color or C.pink) and p[4] > 500 then return p end
        end
        return nil
    end
    return s
end

-- A menu without any tag, as a script that knows nothing of the app would give: plain pages, no tabs.
local function sample(state)
    return function(ui)
        local sub = ui.menu("Capri Villa", {
            ui.info("Status", "Yours"),
            ui.toggle("Locked", state.locked, function(on) state.locked = on end),
            ui.action("Sell for 720 000 $", function()
                ui.confirm("Sell this property?", "Capri Villa\nSell for 720 000 $.", function(yes)
                    state.answer = yes
                    if yes then
                        ui.notify("Capri Villa is sold.")
                        ui.close_all()
                    end
                end)
            end),
        })
        return ui.menu("Vice Coast Living", {
            ui.info("BuckMe", state.money .. " $"),
            ui.submenu("Capri Villa - Yours", sub),
            ui.action("Ping", function() state.pings = (state.pings or 0) + 1 end),
        })
    end
end

-- A tagged menu, as vcl_menu gives it: the app with its four tabs.
local function estate(state)
    return function(ui)
        local rows = { ui.tag(ui.info("BuckMe", state.money .. " $"), "balance", { key = "balance", text = state.money .. " $" }) }
        local inbox = {}
        for i = 1, state.messages or 0 do
            inbox[i] = ui.tag(ui.submenu("Water leak - Capri Villa", ui.menu("Water leak", {
                ui.info("Problem", "Water leak (Urgent)"),
                ui.action("Send a contractor", function() state.sent = i end),
            })), "message", { key = "msg:" .. i, title = "Water leak " .. i, home = "Capri Villa", severity = 3 })
        end
        if #inbox > 0 then
            rows[#rows + 1] = ui.tag(ui.submenu("Inbox (" .. #inbox .. ")", ui.menu("Inbox", inbox)), "inbox", { key = "inbox", count = #inbox })
        end
        rows[#rows + 1] = ui.tag(ui.submenu("Portfolio", ui.menu("Portfolio", { ui.info("Homes", "2") })), "portfolio",
            { key = "portfolio", rentals = true, minutes = 20, figures = { homes = 2, let = 1, occupancy = 50, paid = 1150000,
                resale = 920000, per_period = 9000, net = -4050, next_due = 600, next_name = "Capri Villa" } })
        for _, h in ipairs(state.homes) do
            local sub = { ui.tag(ui.info("Status", h.state), "hero"), ui.tag(ui.info("Paid", h.amount), "hero"),
                ui.info("Tenant", "Camille Duvernay"),
                ui.tag(ui.action("Sell for 720 000 $", function()
                    ui.confirm("Sell this property?", h.name, function(yes) state.sold = yes and h.id or false end)
                end), "danger") }
            rows[#rows + 1] = ui.tag(ui.submenu(h.name .. " - " .. h.state, ui.menu(h.name, sub)), "property",
                { key = "home:" .. h.id, id = h.id, name = h.name, state = h.state, owned = h.owned, rented = h.rented,
                    amount = h.amount, district = "Capri Island", next_min = h.rented and 12 or nil })
        end
        rows[#rows + 1] = ui.tag(ui.submenu("Transactions", ui.menu("Transactions", {
            ui.tag(ui.info("Rent - Capri Villa", "+ 9 000 $"), "tx", { what = "Rent", name = "Capri Villa (Camille Duvernay)", amount = "9 000 $", plus = true }),
        })), "transactions", { key = "transactions" })
        rows[#rows + 1] = ui.submenu("Settings", ui.menu("Settings", { ui.toggle("Incidents and repairs", true, function() end) }))
        rows[#rows + 1] = ui.action("Furnishing (side menu)", function() state.furnish = true end)
        return ui.menu("Vice Coast Living", rows)
    end
end

local function homes()
    return { { id = "loft", name = "Ocean View Loft", state = "For sale", owned = false, amount = "480 000 $" },
        { id = "capri", name = "Capri Villa", state = "Rented", owned = true, rented = true, amount = "900 000 $" },
        { id = "borough", name = "The Borough - Apartment 1", state = "Yours", owned = true, amount = "250 000 $" } }
end

T.test("the app takes the glass of the phone in hand, and gives it back when it closes", function()
    local st = { money = 5, locked = false }
    local s = setup(sample(st))
    T.equal(s.screen:is_open(), false)
    T.truthy(s.screen:open())
    T.equal(s.attached, 1)
    T.equal(s.claims[1], true)
    s.tick(0.5)
    T.truthy(s.frames >= 10)
    T.truthy(s.blocks >= 10)                            -- the game's own phone keys are switched off every tick
    T.truthy(s.shows("VICE COAST LIVING"))
    T.truthy(s.shows("BuckMe"))
    T.truthy(s.shows("5 $"))
    T.truthy(s.shows("Capri Villa - Yours"))
    T.equal(s.shows("Home"), false)                     -- no tag in this menu: plain pages, no tabs
    s.press("back")                                     -- Back on the first page closes the app
    T.equal(s.screen:is_open(), false)
    T.equal(s.detached, 1)
    T.equal(s.claims[2], false)
    local frames = s.frames
    s.tick(0.5)
    T.equal(s.frames, frames)
end)

T.test("no phone in hand, or a refusal from the game: nothing is taken and the caller is told", function()
    local s = setup(sample({ money = 0 }))
    s.phone = nil
    T.equal(s.screen:open(), false)
    s.phone, s.refuse = "phone-1", true
    T.equal(s.screen:open(), false)
    T.equal(s.attached, 0)
    T.equal(s.screen:is_open(), false)
end)

T.test("the phone put away while the app is up closes it and gives the glass back", function()
    local s = setup(sample({ money = 0 }))
    s.screen:open()
    s.tick(0.5)
    s.alive = false
    s.tick()
    T.equal(s.screen:is_open(), false)
    T.equal(s.detached, 1)
end)

T.test("the keys move through the pages, flip a switch, ask before selling, and show the answer", function()
    local st = { money = 5, locked = false }
    local s = setup(sample(st))
    s.screen:open()
    s.keys.select = true                                -- the key that opened the app is still held: ignored
    s.tick(0.2)
    s.keys.select = false
    s.tick(0.3)
    T.equal(st.pings, nil)
    s.press("down")
    s.go("select")                                      -- into Capri Villa
    T.truthy(s.shows("Status"))
    T.truthy(s.shows("Yours"))
    T.truthy(s.shows("Locked"))
    T.equal(s.shows("BuckMe"), false)
    s.press("down")
    s.press("select")
    T.equal(st.locked, true)
    s.press("down")
    s.go("select")                                      -- Sell: a question, "No" first
    T.truthy(s.shows("Sell this property?"))
    T.truthy(s.shows("Sell for 720 000 $."))
    T.truthy(s.shows("Yes"))
    s.press("select")
    T.equal(st.answer, false)
    T.truthy(s.shows("Locked"))                         -- still on the property page
    s.press("select")
    s.press("left")                                     -- the other answer, by any arrow
    s.press("right")
    s.press("up")
    s.press("select")                                   -- Yes
    T.equal(st.answer, true)
    s.tick(0.5)
    T.truthy(s.shows("Capri Villa is sold."))           -- the message, on the first page again
    T.truthy(s.shows("BuckMe"))
    s.tick(Screen.TOAST + 0.2)
    T.equal(s.shows("Capri Villa is sold."), false)
    s.go("select")                                      -- the selection stayed on the property: in again
    T.truthy(s.shows("Status"))
    s.go("left")                                        -- Left inside a page goes up one level, like Back
    T.truthy(s.screen:is_open())
    T.truthy(s.shows("BuckMe"))
    s.go("select")
    s.go("back")
    T.truthy(s.screen:is_open())
    T.truthy(s.shows("BuckMe"))
end)

T.test("the pages are built again every second, so the figures stay live", function()
    local st = { money = 5, locked = false }
    local s = setup(sample(st))
    s.screen:open()
    s.tick(0.5)
    st.money = 9005
    s.tick(1.2)
    T.truthy(s.shows("9005 $"))
end)

T.test("an arrow held down goes on down the list", function()
    local s = setup(function(ui)
        local rows = {}
        for i = 1, 8 do rows[i] = ui.action("Row " .. i, function() end) end
        return ui.menu("List", rows)
    end)
    s.screen:open()
    s.tick(0.5)
    s.keys.down = true
    s.tick(1.2)
    s.keys.down = false
    s.tick(0.5)
    local _, sel = s.screen:page()
    T.truthy(sel >= 4)
end)

T.test("the first three openings say which keys to use; after that the app keeps quiet", function()
    local s = setup(sample({ money = 0 }))
    for n = 1, 5 do
        s.screen:open()
        s.tick(0.5)
        T.equal(s.shows("Arrows:"), n <= 3)
        s.press("back")
    end
end)

T.test("a tagged menu becomes an app: the balance, the homes as cards, four tabs", function()
    local st = { money = 199000, homes = homes(), messages = 2 }
    local s = setup(estate(st))
    s.screen:open()
    s.tick(0.5)
    T.truthy(s.shows("VICE COAST LIVING"))
    T.truthy(s.shows("BUCKME BALANCE"))
    T.truthy(s.shows("199000 $"))
    T.truthy(s.shows("2 homes - 1 rented"))
    for _, tab in ipairs({ "Home", "Estate", "Inbox", "More" }) do T.truthy(s.shows(tab)) end
    -- The player's homes come first, whatever the order of the menu; what is for sale comes after.
    local own, sale, capri, loft = s.find("YOUR HOMES"), s.find("FOR SALE"), s.find("Capri Villa"), s.find("Ocean View Loft")
    T.truthy(own and sale and capri and loft)
    T.truthy(own[4] < capri[4] and capri[4] < sale[4] and sale[4] < loft[4])
    T.truthy(s.shows("Rented - rent in 12 min"))
    T.truthy(s.shows("For sale - 480 000 $"))
    T.equal(s.shows("Transactions"), false)             -- not on this tab
    T.equal(s.shows("BuckMe"), false)                   -- the balance is the card, not a row to walk through
    T.truthy(s.find("2") ~= nil)                        -- the badge of the Inbox tab
    local _, sel = s.screen:page()
    T.equal(sel, 1)
    T.truthy(s.cursor() ~= nil)                         -- the cursor is on the first home
    s.go("select")                                      -- Capri Villa, the first of the player's homes
    T.truthy(s.shows("Capri Villa"))
    T.truthy(s.shows("Rented"))                         -- the header of a home: status, price paid, district
    T.truthy(s.shows("PAID"))
    T.truthy(s.shows("900 000 $"))
    T.truthy(s.shows("Capri Island"))
    T.equal(s.shows("Status"), false)                   -- said by the header: not repeated as rows
    T.truthy(s.shows("Tenant"))
    T.truthy(s.shows("Camille Duvernay"))
    s.press("down")
    s.tick(0.5)
    T.truthy(s.cursor(C.danger) ~= nil)                 -- selling is shown as what it is
    s.go("select")
    T.truthy(s.shows("Sell this property?"))
    s.press("up")
    s.press("select")
    T.equal(st.sold, "capri")
end)

T.test("left and right change tab; each tab keeps its place; Back on a tab closes the app", function()
    local st = { money = 199000, homes = homes(), messages = 2 }
    local s = setup(estate(st))
    s.screen:open()
    s.tick(0.5)
    s.go("down")
    s.go("select")                                      -- Home: into the second home
    T.truthy(s.shows("The Borough - Apartment 1"))
    T.equal(s.shows("BUCKME BALANCE"), false)
    s.go("back")
    s.go("right")                                       -- Estate: the figures as tiles
    T.truthy(s.shows("Estate"))
    T.truthy(s.shows("1 / 2"))
    T.truthy(s.shows("rented (50 %)"))
    T.truthy(s.shows("1 150 000 $"))
    T.truthy(s.shows("resale estimate"))
    T.truthy(s.shows("- 4 050 $"))                      -- a loss is said as one
    T.truthy(s.shows("Next rent: Capri Villa in 10 min"))
    T.truthy(s.shows("All figures"))
    T.truthy(s.shows("Transactions"))
    T.equal(s.shows("BUCKME BALANCE"), false)
    s.go("select")                                      -- All figures: the full list of the menu
    T.truthy(s.shows("Portfolio"))
    T.truthy(s.shows("Homes"))
    s.go("back")
    s.go("down")
    s.go("select")
    T.truthy(s.shows("Rent"))                           -- a movement: what, for which home, how much
    T.truthy(s.shows("Capri Villa (Camille Duvernay)"))
    T.truthy(s.shows("+ 9 000 $"))
    s.go("back")
    s.go("right")                                       -- Inbox: the messages themselves, not a row "Inbox (2)"
    T.truthy(s.shows("Water leak 1"))
    T.truthy(s.shows("Water leak 2"))
    T.equal(s.shows("Inbox (2)"), false)
    s.go("down")
    s.go("select")
    T.truthy(s.shows("Send a contractor"))
    s.press("down")
    s.press("select")
    T.equal(st.sent, 2)
    s.go("back")
    s.go("right")                                       -- More: everything the app has no tab for
    T.truthy(s.shows("Settings"))
    T.truthy(s.shows("Furnishing (side menu)"))
    T.equal(s.shows("Transactions"), false)
    s.go("right")                                       -- round again
    T.truthy(s.shows("BUCKME BALANCE"))
    local _, sel = s.screen:page()
    T.equal(sel, 2)                                     -- Home kept its place
    s.go("left")
    T.truthy(s.shows("Settings"))
    s.press("back")
    T.equal(s.screen:is_open(), false)
end)

T.test("left and right change tab from inside a page too, and each tab comes back on the page it was left on", function()
    local st = { money = 199000, homes = homes(), messages = 2 }
    local s = setup(estate(st))
    s.screen:open()
    s.tick(0.5)
    s.go("down")
    s.go("select")                                      -- Home: inside the page of the second home
    T.truthy(s.shows("The Borough - Apartment 1"))
    T.equal(s.shows("BUCKME BALANCE"), false)
    s.go("right")                                       -- no need to go back first
    T.truthy(s.shows("resale estimate"))                -- Estate
    T.equal(s.shows("250 000 $"), false)
    s.go("select")                                      -- inside "All figures"
    T.truthy(s.shows("Portfolio"))
    s.go("right")                                       -- Inbox, from inside a page again
    T.truthy(s.shows("Water leak 1"))
    s.go("left")                                        -- Estate: still inside "All figures"
    T.truthy(s.shows("Portfolio"))
    T.equal(s.shows("resale estimate"), false)
    s.go("left")                                        -- Home: still inside the home's page
    T.truthy(s.shows("The Borough - Apartment 1"))
    T.equal(s.shows("BUCKME BALANCE"), false)
    s.go("back")                                        -- Back still goes up one level
    T.truthy(s.shows("BUCKME BALANCE"))
    T.truthy(s.screen:is_open())
    -- each change of tab is in the log, with how it was asked
    local keys = 0
    for _, l in ipairs(s.logs) do
        if string.find(l, "VCL|PHONE|SCREEN|tab|", 1, true) and string.find(l, "|keys", 1, true) then keys += 1 end
    end
    T.equal(keys, 4)
end)

T.test("an empty inbox says so; a tab with nothing says so", function()
    local st = { money = 1, homes = {}, messages = 0 }
    local s = setup(estate(st))
    s.screen:open()
    s.tick(0.5)
    T.truthy(s.shows("No home yet"))
    T.truthy(s.shows("NOTHING FOR SALE RIGHT NOW"))
    s.go("right")
    s.go("right")
    T.truthy(s.shows("All quiet"))
end)

T.test("a home that leaves the menu while its page is open: back to the tab, nothing breaks", function()
    local st = { money = 1, homes = homes(), messages = 0 }
    local s = setup(estate(st))
    s.screen:open()
    s.tick(0.5)
    s.go("select")
    T.truthy(s.shows("Camille Duvernay"))
    table.remove(st.homes, 2)                           -- Capri Villa is gone (sold from the side menu, say)
    s.tick(1.5)
    T.truthy(s.shows("BUCKME BALANCE"))
    T.truthy(s.shows("1 home"))
    for _, l in ipairs(s.logs) do T.equal(string.find(l, "error", 1, true), nil) end
end)

T.test("pages slide in, the cursor glides, the question comes up: then everything is at rest", function()
    local st = { money = 1, homes = homes(), messages = 0 }
    local s = setup(estate(st))
    s.screen:open()
    s.tick(Screen.TOAST + 0.5)
    local first = s.cursor()
    s.press("down")                                     -- two frames later the cursor is on its way
    local mid = s.cursor()
    s.tick(0.5)
    local last = s.cursor()
    T.truthy(first and mid and last)
    T.truthy(mid[3] > first[3] and mid[3] < last[3])
    T.truthy(last[3] - first[3] > 100)
    T.truthy(s.find("VICE COAST LIVING") ~= nil)
    s.keys.select = true                                -- into the home: the page comes from the right, fading in
    s.tick()
    local moving = s.find("Sell for 720 000 $")
    T.truthy(moving and moving.a < 1)
    s.keys.select = false
    s.tick(0.5)
    local still = s.find("Sell for 720 000 $")
    T.truthy(still.a == 1)
    T.truthy(moving[3] > still[3] + 20)
    T.truthy(s.find("VICE COAST LIVING") == nil)
    s.press("down")
    s.keys.select = true                                -- the question comes up from the bottom
    s.tick()
    local rising = s.find("Sell this property?")
    s.keys.select = false
    s.tick(0.5)
    local up = s.find("Sell this property?")
    T.truthy(rising and up and rising[4] > up[4] + 50)
    s.press("back")                                     -- Back on a question answers No
    T.equal(st.sold, false)
    s.screen.ui.notify("Capri Villa is up for rent.")   -- a message comes up above the tabs, then leaves
    s.tick()
    local coming = s.find("Capri Villa is up for rent.")
    s.tick(0.5)
    local there = s.find("Capri Villa is up for rent.")
    T.truthy(coming and there and coming.a < 1 and there.a == 1)
    T.truthy(there[4] > 800)
    s.tick(Screen.TOAST)
    T.equal(s.shows("Capri Villa is up for rent."), false)
end)

-- 30 Dec 2026, seen in game: "Water is coming out from under the bathroom" ran under the bar on the right.
T.test("a line of wide letters stays on the screen", function()
    local long = "WWWW WWWW WWWW WWWW WWWW WWWW WWWW iiii iiii iiii iiii iiii iiii iiii iiii iiii iiii iiii iiii iiii iiii iiii iiii iiii iiii iiii iiii"
    local function wide(text) local w = 0 for c in string.gmatch(text, ".") do w = w + (c == "W" and 1 or 0.3) end return w end
    local s = setup(function(ui) return ui.menu("A page", { ui.info("Message", long) }) end)
    s.draw.measure = function(text, size) return wide(text) * size end
    s.screen:open()
    s.tick(Screen.TOAST + 0.5)
    local words = {}
    for _, p in ipairs(s.drawn) do
        if p[1] == "text" and string.find(p[2], "^[Wi ]+$") then
            words[#words + 1] = p[2]
            T.truthy(wide(p[2]) * 29 <= Screen.WIDE - 60, p[2])
        end
    end
    T.equal(table.concat(words, " "), long)
end)

T.test("a long text is wrapped without losing a word; a long list scrolls with the selection", function()
    local long = "The game stopped while 9 000 $ of rent was being paid for Capri Villa. Look at BuckMe's transactions."
    local s = setup(function(ui)
        local rows = { ui.info("Rent to verify", long) }
        for i = 1, 14 do rows[#rows + 1] = ui.action("Row number " .. i .. " of the list", function() end) end
        return ui.menu("A long page", rows)
    end)
    s.screen:open()
    s.tick(Screen.TOAST + 0.5)
    local words = {}
    for _, p in ipairs(s.drawn) do
        if p[1] == "text" and p[2] ~= "Rent to verify" and p[2] ~= "A LONG PAGE" and not string.find(p[2], "Row number", 1, true)
            and not string.find(p[2], "MORE BELOW", 1, true) then
            table.insert(words, p[2])
        end
    end
    T.truthy(#words >= 2)
    T.equal(table.concat(words, " "), long)
    T.truthy(s.shows("Row number 1 of"))
    T.equal(s.shows("Row number 14 of"), false)
    for _ = 1, 14 do s.press("down") end
    s.tick(0.5)
    T.truthy(s.shows("Row number 14 of"))
    T.equal(s.shows("Row number 1 of"), false)
    T.equal(s.shows("Rent to verify"), false)
    s.go("down")                                        -- past the end: back to the top
    T.truthy(s.shows("Rent to verify"))
end)

T.test("no frame goes over the game's budget, and the row the player is on is always drawn", function()
    T.truthy(Screen.BUDGET <= 340)                      -- the game draws 360 pieces a frame at most
    local text = "Tenants report a problem now and then. Off: no new problem appears; those already reported stay until repaired."
    local s = setup(function(ui)
        local rows = {}
        for i = 1, 12 do rows[i] = ui.info("Paragraph " .. i, i .. ". " .. text) end
        rows[#rows + 1] = ui.action("The last row", function()
            ui.confirm("A question with a long text?", text .. " " .. text, function() end)
        end)
        return ui.menu("Too much to read at once", rows)
    end)
    s.screen:open()
    local worst = 0
    local function frame()
        s.tick()
        worst = math.max(worst, s.pieces())
        T.truthy(s.pieces() <= Screen.BUDGET)
        T.equal(s.screen.cost, s.pieces())              -- the app's own count is the true one
    end
    for _ = 1, 10 do frame() end
    for i = 2, 13 do
        s.keys.down = true
        frame()
        s.keys.down = false
        for _ = 1, 12 do frame() end
        T.truthy(s.shows(i <= 12 and ("Paragraph " .. i) or "The last row"))
    end
    s.keys.select = true
    frame()
    s.keys.select = false
    for _ = 1, 8 do frame() end
    T.truthy(s.shows("A question with a long text?"))
    T.truthy(s.shows("Yes"))
    T.truthy(worst > 200)                               -- the page really was a heavy one
end)

T.test("the real menu, with rentals, runs in the app as it does in the side menu", function()
    local w = { money = 2000000, payload = nil }
    local bank = {
        balance = function() return w.money end, room = function() return 10000000 - w.money end,
        debit = function(n) if w.money < n then return 0 end w.money -= n return n end,
        credit = function(n) w.money += n return n end,
    }
    local store = { load = function() return 0, w.payload, nil end, save = function(_, text) w.payload = text return true end }
    local catalog = { { id = "a", name = "Apartment A", price = 250000, district = "Ocean Beach" } }
    local s
    local core
    core = Core.new({ catalog = catalog, store = store, bank = bank,
        on_result = function(r) Menu.announce(core, s.screen.ui, r) end })
    core:sync()
    local rentals = Rentals.new({ core = core, random = function() return 0 end })
    s = setup(function(ui) return Menu.build(core, ui, nil, { rentals = rentals }) end)
    local function settle() for _ = 1, 6 do core:sync() rentals:tick(0.05) s.tick() end end
    s.screen:open()
    s.tick(0.5)
    T.truthy(s.shows("BUCKME BALANCE"))
    T.truthy(s.shows("2 000 000 $"))
    T.truthy(s.shows("FOR SALE"))
    T.truthy(s.shows("Apartment A"))
    T.truthy(s.shows("For sale - 250 000 $"))
    s.go("select")                                      -- the home: its price and district in the header
    T.truthy(s.shows("PRICE"))
    T.truthy(s.shows("Ocean Beach"))
    T.truthy(s.shows("Buy for 250 000 $"))
    T.truthy(s.cursor(C.teal) ~= nil)                   -- buying is the one thing to do here
    s.go("select")
    T.truthy(s.shows("Buy this home?"))
    s.press("up")
    s.press("select")
    settle()
    s.tick(0.5)
    T.truthy(core:owns("a"))
    T.equal(w.money, 1750000)
    T.truthy(s.shows("Apartment A is yours."))
    T.truthy(s.shows("YOUR HOMES"))
    T.truthy(s.shows("1 750 000 $"))
    s.go("select")                                      -- the selection stayed on the home
    T.truthy(s.shows("Put up for rent: 2 500 $"))
    T.truthy(s.shows("Sell for"))
    s.go("back")
    s.go("right")
    T.truthy(s.shows("250 000 $"))                      -- Estate: what was paid
    T.truthy(s.shows("0 / 1"))
    s.go("down")
    s.go("select")                                      -- Transactions: the purchase, named
    T.truthy(s.shows("Purchase"))
    T.truthy(s.shows("Apartment A"))
    T.truthy(s.shows("- 250 000 $"))
end)

T.test("eight frames of the heaviest pages, built again each time, fit in the budget of ONE game tick", function()
    -- The host stops a stretch of script that runs past the game's budget (120 000 steps), and the test fails.
    -- In the game the app draws one frame a tick, with the rest of VCL: one eighth leaves that room.
    local text = "Tenants report a problem now and then. Off: no new problem appears; those already reported stay until repaired."
    local heavy = setup(function(ui)
        local rows = {}
        for i = 1, 12 do rows[i] = ui.info("Paragraph " .. i, i .. ". " .. text) end
        return ui.menu("Too much to read at once", rows)
    end)
    local app = setup(estate({ money = 199000, homes = homes(), messages = 2 }))
    for _, s in ipairs({ heavy, app }) do
        s.screen:open()
        T.wait(1)
        for _ = 1, 8 do
            s.screen.since = Screen.REFRESH             -- the pages are built again on this very frame
            s.drawn = {}
            s.screen:tick(0.05, function() return false end)
        end
        T.truthy(s.pieces() > 150)
        T.wait(1)
    end
end)

T.test("a key tapped between two ticks is not lost, and a key held is counted once", function()
    local st = { money = 5, locked = false }
    local s = setup(sample(st))
    s.screen:open()
    s.tick(0.5)
    s.taps.down = true                                  -- pressed and released before the script looked
    s.tick()
    local _, sel = s.screen:page()
    T.equal(sel, 2)
    s.taps.select = true
    s.tick(0.5)
    T.truthy(s.shows("Locked"))                         -- in the home's page
    s.taps.back = true
    s.tick(0.5)
    T.truthy(s.shows("BuckMe"))
    s.keys.select, s.taps.select = true, true           -- seen held AND told as a press: one press only
    s.tick()
    s.taps.select = true                                -- the game tells it a tick late: still one press
    s.tick()
    s.keys.select = false
    s.tick(0.5)
    T.truthy(s.shows("Locked"))
    T.equal(st.locked, false)                           -- a second press would have flipped the switch... no: it is on row 1
    local _, sel2, depth = s.screen:page()
    T.equal(depth, 2)
    T.equal(sel2, 1)
end)

for _, way in ipairs({ "pinned", "frozen" }) do
T.test("Tab takes the mouse (" .. way .. " camera): the view stands still, a pointer moves on the glass, a click opens, right click goes back", function()
    local st = { money = 199000, homes = homes(), messages = 2 }
    local s = setup(estate(st), way == "frozen" and { bare = true } or nil)
    -- Pinned: the game's camera is put back each tick, no camera of ours. Frozen: a port that cannot do that.
    local function held()
        if way == "frozen" then return s.view.locked end
        return s.screen.ptr ~= nil and s.view.locks == 0 and s.view.yaw == s.view.home_yaw and s.view.pitch == s.view.home_pitch
    end
    s.screen:open()
    s.tick(Screen.TOAST + 0.5)
    local function pointer()
        for _, p in ipairs(s.drawn) do
            if p[1] == "shape" and p.name == "circle" and math.abs(p[4] - 22 * 618 / Screen.WIDE) < 0.01 then return p end
        end
        return nil
    end
    -- Puts the pointer on a text of the page, by turning the camera as the mouse would.
    local function point_at(part, dy)
        local p = s.find(part)
        T.truthy(p ~= nil)
        local k = 618 / Screen.WIDE
        local ptr = s.screen.ptr
        local x, y = p[3] / k, p[4] / k + (dy or 10)
        if p[5] and p[5].align == "center" then x = x else x = x + 20 end
        s.view.yaw = s.view.yaw - (x - ptr.x) / Screen.POINTER_GAIN
        s.view.pitch = s.view.pitch - (y - ptr.y) / Screen.POINTER_GAIN
        s.tick()
        s.tick()
    end
    T.equal(pointer(), nil)
    s.keys.click = true                                 -- without the mouse taken, a click does nothing
    s.tick()
    s.keys.click = false
    s.tick()
    T.truthy(s.shows("BUCKME BALANCE"))
    s.press("pointer")
    T.truthy(held())
    T.truthy(s.shows("Mouse on."))
    T.truthy(pointer() ~= nil)
    s.tick(Screen.TOAST + 0.5)
    if way == "frozen" then T.truthy(s.view.holds > 10) end     -- the frozen view is held still every tick
    T.equal(pointer(), nil)                             -- not moved for a while: it left the glass
    local x0 = s.screen.ptr.x - 16
    s.view.yaw = s.view.yaw - 0.05                      -- the mouse goes right
    s.tick()
    T.truthy(pointer()[2] > x0)
    T.truthy(held())                                    -- and the view has not turned
    point_at("The Borough - Apartment 1")               -- hovering selects, as the arrows do
    local _, sel = s.screen:page()
    T.equal(sel, 2)
    s.press("click")
    s.tick(0.5)
    T.truthy(s.shows("250 000 $"))                      -- the home's page
    T.equal(s.shows("BUCKME BALANCE"), false)
    point_at("Sell for 720 000 $")
    s.press("click")
    s.tick(0.5)
    T.truthy(s.shows("Sell this property?"))
    point_at("Yes", 20)
    s.press("click")
    T.equal(st.sold, "borough")
    s.tick(0.5)
    s.press("alt")                                      -- right click: back to the tab
    s.tick(0.5)
    T.truthy(s.shows("BUCKME BALANCE"))
    s.press("alt")                                      -- on a tab's first page it does nothing
    T.truthy(s.screen:is_open())
    point_at("Estate", 10)
    s.press("click")
    s.tick(0.5)
    T.truthy(s.shows("resale estimate"))
    T.truthy(s.pieces() <= Screen.BUDGET)
    T.equal(s.screen.cost, s.pieces())
    s.press("down")                                     -- the keys still work with the mouse taken
    local _, sel3 = s.screen:page()
    T.equal(sel3, 2)
    s.press("pointer")
    T.equal(s.view.locked, false)
    T.truthy(s.shows("Mouse released."))
    T.equal(pointer(), nil)
    s.press("pointer")
    T.truthy(held())
    s.press("back") s.press("back")                     -- closing the app always gives the view back
    s.go("left") s.press("back")
    if s.screen:is_open() then s.screen:close("test") end
    T.equal(s.view.locked, false)
    T.equal(s.screen.ptr, nil)
    T.equal(s.view.locks, s.view.unlocks)
    if way == "pinned" then T.equal(s.view.locks, 0) end
end)
end

T.test("a view that cannot be frozen: the app says so and goes on with the keys", function()
    local s = setup(sample({ money = 5 }), { bare = true })
    s.view.refuse = true
    s.screen:open()
    s.tick(Screen.TOAST + 0.5)
    s.press("pointer")
    T.truthy(s.shows("The mouse cannot be used here."))
    T.equal(s.screen.ptr, nil)
    s.press("down")
    local _, sel = s.screen:page()
    T.equal(sel, 2)
end)

T.test("the game brings its camera back when the mouse rests: the pointer stays where it was put", function()
    local function run(opts, deaf)
        local s = setup(sample({ money = 5 }), opts)
        s.view.game, s.view.deaf = true, deaf == true
        s.view.home_yaw, s.view.home_pitch = 1.2, -0.1      -- the rest is not "zero": it is where the camera stood
        s.view.yaw, s.view.pitch = 1.2, -0.1
        s.screen:open()
        s.tick(Screen.TOAST + 0.5)
        s.press("pointer")
        T.truthy(s.screen.ptr ~= nil)
        local x0, y0 = s.screen.ptr.x, s.screen.ptr.y
        for _ = 1, 4 do                                     -- the mouse goes right and up, over four frames
            s.view.yaw -= 0.01
            s.view.pitch += 0.005
            s.tick()
            if s.screen.ptr == nil then return s end
        end
        local x1, y1 = s.screen.ptr.x, s.screen.ptr.y
        T.truthy(x1 > x0 + 0.03 * Screen.POINTER_GAIN and y1 < y0)
        s.tick(4)                                           -- the mouse rests four seconds
        return s, x1, y1
    end
    -- Pinned camera: nothing moves, the camera was put back after each of the four frames, no camera of ours.
    local s, x1, y1 = run()
    T.equal(s.screen.ptr.x, x1)
    T.equal(s.screen.ptr.y, y1)
    T.equal(s.view.cuts, 4)
    T.equal(s.view.locks, 0)
    T.equal(s.view.yaw, 1.2)
    -- The pointer still follows the mouse afterwards, from where it stands.
    s.view.yaw -= 0.01
    s.tick()
    T.truthy(s.screen.ptr.x > x1)
    local seen = false
    s.tick(6)
    for _, line in ipairs(s.logs) do
        if string.find(line, "VCL|PHONE|SCREEN|pointer|pin|cuts=", 1, true) then seen = true end
    end
    T.truthy(seen)                                          -- the log tells what the camera did
    -- A port that cannot put the camera back (the first version): the pointer is carried back, as seen in game.
    local s2, x2 = run({ bare = true })
    T.truthy(s2.screen.ptr.x < x2 - 0.02 * Screen.POINTER_GAIN)
    T.equal(s2.view.cuts, 0)
    -- A game that does not obey the call: the pointer does not run away, it is given up and the app says so.
    local s3 = setup(sample({ money = 5 }))
    s3.view.deaf = true
    s3.screen:open()
    s3.tick(Screen.TOAST + 0.5)
    s3.press("pointer")
    local x3 = s3.screen.ptr.x
    s3.view.yaw -= 0.01                                     -- one turn of the mouse, then nothing
    s3.tick()
    T.truthy(s3.screen.ptr.x > x3)
    s3.tick(0.6)                                            -- carried along a few ticks, then given up
    T.equal(s3.screen.ptr, nil)
    T.truthy(s3.shows("The mouse cannot be used here."))
    local told = false
    for _, line in ipairs(s3.logs) do
        if line == "VCL|PHONE|SCREEN|pointer|deaf" then told = true end
    end
    T.truthy(told)
end)

T.test("the pointer crosses the glass with a small turn of the mouse", function()
    T.truthy(Screen.WIDE / Screen.POINTER_GAIN < 0.13)     -- side to side in under 0.13 radian
    T.truthy(Screen.WIDE / Screen.POINTER_GAIN > 0.05)     -- and not at the slightest touch
end)

-- Seen in game on 24 Dec 2026: the "Custom size" pages use a slider, the phone had no such row, the whole menu
-- failed to build and the app came up empty. These three tests are that case and its two guards.
T.test("a page where the player sets a size: the arrows change it, the figures follow, nothing is forgotten", function()
    local got
    local s = setup(function(ui)
        return ui.menu("Vice Coast", {
            ui.submenu("Custom size", Menu.room_page(ui, {
                title = "Your own size", verb = "Create this home", start = { w = 8, d = 7 },
                limits = { min = 3, max = 25, step = 0.5 },
                price = function(size) return size.w * size.d * 1000 end,
                room = function(w, d) return { w = w, d = d } end,
                go = function(room) got = room end,
            })),
        })
    end)
    s.screen:open()
    s.tick(0.5)
    for _, l in ipairs(s.logs) do T.equal(string.find(l, "build error", 1, true), nil) end
    T.truthy(s.shows("Custom size"))
    s.go("select")
    T.truthy(s.shows("Width (m)"))
    T.truthy(s.shows("Depth (m)"))
    T.truthy(s.shows("8.0"))
    T.truthy(s.shows("56 m2"))
    T.truthy(s.shows("56 000 $"))
    s.go("right")                                       -- the width, one step up
    T.truthy(s.shows("8.5"))
    T.truthy(s.shows("60 m2"))
    T.truthy(s.shows("59 500 $"))
    s.tick(3)                                           -- the other pages are built again every second: not this one
    T.truthy(s.shows("8.5"))
    T.truthy(s.shows("59 500 $"))
    s.go("left")
    s.go("left")
    T.truthy(s.shows("7.5"))
    s.go("select")                                      -- Enter (or a click) on a figure: one step up
    T.truthy(s.shows("8.0"))
    s.go("down")
    s.go("right")                                       -- the depth
    T.truthy(s.shows("7.5"))
    T.truthy(s.shows("60 m2"))
    T.truthy(s.shows("60 000 $"))
    s.go("down")                                        -- past the figures, all in view, in one press
    T.truthy(s.shows("Create this home"))
    s.go("select")
    T.truthy(got ~= nil)
    T.equal(got.w, 8)
    T.equal(got.d, 7.5)
    for _, l in ipairs(s.logs) do T.equal(string.find(l, "action error", 1, true), nil) end
    s.go("back")                                        -- left, the page starts again from its first size
    s.tick(1.5)
    s.go("select")
    T.truthy(s.shows("56 m2"))
end)

T.test("a figure stops at its limits with the arrows, and goes round with Enter", function()
    local last
    local s = setup(function(ui)
        return ui.menu("Vice Coast", {
            ui.slider("Floors", { min = 1, max = 3, step = 1, value = 3 }, function(v) last = v end),
        })
    end)
    s.screen:open()
    s.tick(0.5)
    s.go("right")
    T.equal(last, nil)                                  -- already at the top: nothing is called
    s.go("select")
    T.equal(last, 1)                                    -- Enter goes round to the lowest
    s.go("left")
    T.equal(last, 1)
    s.go("right")
    T.equal(last, 2)
end)

T.test("every row the side menu's skin can make is known to the phone, or is listed here as side-menu only", function()
    local S = require("vcl_ui").wrap(require("ui_kit"))
    local SIDE_ONLY = { fit = true, panel_tick = true, header = true, choice = true, choose = true, text = true }
    local s = setup(function(ui) return ui.menu("Vice Coast", {}) end)
    local seen = 0
    for name, v in pairs(S) do
        if type(v) == "function" and not SIDE_ONLY[name] then
            seen += 1
            T.equal(name .. ": " .. type(s.screen.ui[name]), name .. ": function")
        end
    end
    T.truthy(seen >= 8)
end)

T.test("pages that cannot be built: the glass says so, the log says why, and the app does not pass for empty", function()
    local s = setup(function(ui) return ui.menu("Vice Coast", { ui.no_such_row("x") }) end)
    s.screen:open()
    s.tick(0.5)
    T.truthy(s.shows("THE APP COULD NOT LOAD"))
    T.truthy(s.shows("USE THE SIDE MENU FOR NOW"))
    T.equal(s.shows("NOTHING HERE YET"), false)
    local told = 0
    for _, l in ipairs(s.logs) do
        if string.find(l, "VCL|PHONE|SCREEN|build error|", 1, true) then told += 1 end
    end
    T.equal(told, 1)
end)

T.test("the mouse with the moving view (a setting): nothing holds the game's camera, the pointer follows its turn", function()
    local st = { money = 199000, homes = homes(), messages = 2 }
    local s = setup(estate(st))
    local mode = "free"
    s.screen.pointer.mode = function() return mode end
    s.screen:open()
    s.tick(Screen.TOAST + 0.5)
    s.press("pointer")
    T.truthy(s.screen.ptr ~= nil)
    T.equal(s.screen.ptr.way, "free")
    T.truthy(s.shows("Mouse on."))
    local x0, y0 = s.screen.ptr.x, s.screen.ptr.y
    for _ = 1, 10 do
        s.view.yaw = s.view.yaw - 0.002
        s.view.pitch = s.view.pitch - 0.001
        s.tick()
    end
    T.near(s.screen.ptr.x - x0, 0.02 * Screen.POINTER_GAIN, 1e-6)
    T.near(s.screen.ptr.y - y0, 0.01 * Screen.POINTER_GAIN, 1e-6)
    T.equal(s.view.locks, 0)                            -- no camera of ours: the phone stays sharp
    T.equal(s.view.cuts, 0)                             -- and the game's camera is never put back
    T.near(s.view.yaw, -0.02, 1e-9)
    s.press("pointer")
    T.equal(s.screen.ptr, nil)
    T.equal(s.view.unlocks, 0)
    -- what the camera did is in the log: the first ticks one by one, then the sum when the mouse is released
    local traced, summed = false, false
    for _, l in ipairs(s.logs) do
        if string.find(l, "VCL|PHONE|SCREEN|ptrace|free|1|", 1, true) then traced = true end
        if string.find(l, "VCL|PHONE|SCREEN|pointer|off|free|ticks=", 1, true) then summed = true end
    end
    T.truthy(traced)
    T.truthy(summed)
    -- the setting read at each take: back to the still view
    mode = "pin"
    s.press("pointer")
    T.equal(s.screen.ptr.way, "pin")
    s.view.yaw = s.view.yaw - 0.05
    s.tick()
    T.truthy(s.view.cuts > 0)
    s.press("pointer")
    local pin = false
    for _, l in ipairs(s.logs) do
        if string.find(l, "VCL|PHONE|SCREEN|ptrace|pin|1|", 1, true) then pin = true end
    end
    T.truthy(pin)
end)

-- VCL's own phone on the screen (Ports.big_phone): the same class, with the mouse first.
local function own(build, opts)
    local s = setup(build, { bare = true })
    s.speed = 2200
    s.screen = Screen.new({ port = s.port, draw = s.draw, build = build, log = function(t) table.insert(s.logs, t) end,
        mouse_first = opts == nil or opts.mouse_first ~= false, hint = "MOUSE HINT", no_pointer = "NO MOUSE HERE",
        gain = function() return s.speed end,
        pointer = {
            look = function() return s.view.pitch, s.view.yaw end,
            lock = function()
                if s.view.refuse then return false end
                s.view.locked = true
                s.view.locks += 1
                return true
            end,
            hold = function() s.view.holds += 1 end,
            unlock = function() s.view.locked = false s.view.unlocks += 1 end,
        } })
    if opts and opts.no_pointer then s.screen.pointer = nil end
    return s
end

T.test("VCL's own phone takes the mouse by itself as it opens, once, with the view frozen, and says its own words", function()
    local s = own(sample({ money = 5 }))
    T.truthy(s.screen:open())
    s.tick(0.5)
    T.equal(s.view.locked, true)
    T.equal(s.view.locks, 1)
    T.truthy(s.screen.ptr ~= nil)
    T.equal(s.screen.ptr.way, "lock")
    T.truthy(s.shows("MOUSE HINT"))
    local auto = 0
    for _, l in ipairs(s.logs) do
        if l == "VCL|PHONE|SCREEN|mouse|auto|true" then auto += 1 end
    end
    T.equal(auto, 1)
    -- Tab releases it, and it is not taken again behind the player's back
    s.press("pointer")
    T.equal(s.view.locked, false)
    s.tick(1)
    T.equal(s.screen.ptr, nil)
    T.equal(s.view.locks, 1)
    -- closed and opened again: taken again
    s.press("back")
    T.equal(s.screen:is_open(), false)
    T.truthy(s.screen:open())
    s.tick(0.5)
    T.equal(s.view.locks, 2)
    s.screen:close("test")
    T.equal(s.view.locked, false)
end)

T.test("the pointer of VCL's own phone travels by the speed the player chose", function()
    local s = own(sample({ money = 5 }))
    s.screen:open()
    s.tick(0.5)
    local x0 = s.screen.ptr.x
    s.view.yaw -= 0.05
    s.tick()
    local slow = s.screen.ptr.x - x0
    T.truthy(math.abs(slow - 0.05 * 2200) < 0.5)
    s.speed = 3400
    s.view.yaw -= 0.05
    s.tick()
    T.truthy(math.abs((s.screen.ptr.x - x0 - slow) - 0.05 * 3400) < 0.5)
end)

T.test("a view that cannot be frozen as VCL's own phone opens: it opens all the same, with the keys", function()
    local s = own(sample({ money = 5 }))
    s.view.refuse = true
    T.truthy(s.screen:open())
    s.tick(0.5)
    T.equal(s.screen.ptr, nil)
    T.truthy(s.screen:is_open())
    local said = false
    for _, l in ipairs(s.logs) do
        if l == "VCL|PHONE|SCREEN|mouse|auto|false" then said = true end
    end
    T.equal(said, true)
    s.go("down")
    local _, sel = s.screen:page()
    T.equal(sel, 2)
end)

T.test("on the phone in hand Tab finds no mouse and says where the mouse can be used", function()
    local s = own(sample({ money = 5 }), { mouse_first = false, no_pointer = true })
    s.screen:open()
    s.tick(5)                                           -- the opening words are gone
    s.press("pointer")
    T.truthy(s.shows("NO MOUSE HERE"))
    T.equal(s.screen.ptr, nil)
    T.equal(s.view.locks, 0)
end)

T.test("before the app opens: not in a passage, not in the edit mode; the side menu closes, a seated player gets up", function()
    local S = require("vcl_phone_screen")
    local function way(now)
        local did = {}
        local ok, why = S.clear_way({
            passage = function() return now.passage end, editing = function() return now.editing end,
            menu = function() return now.menu end, close_menu = function() did[#did + 1] = "menu" end,
            seated = function() return now.seated end, stand = function() did[#did + 1] = "stand" end,
        })
        return ok, why, table.concat(did, " ")
    end
    local ok, why, did = way({})
    T.equal(ok, true) T.equal(did, "")
    ok, why, did = way({ passage = true, menu = true, seated = true })
    T.equal(ok, false) T.equal(why, "passage") T.equal(did, "")
    ok, why, did = way({ editing = true, menu = true, seated = true })
    T.equal(ok, false) T.equal(why, "editing") T.equal(did, "")
    ok, why, did = way({ menu = true, seated = true })
    T.equal(ok, true) T.equal(did, "menu stand")
end)

-- Seen in game on 27 Dec 2026: the words on the keys lay over "For sale" and "Renovations", and nothing told that the
-- list went on.
T.test("the words on the keys stand above the list, never over it; how often they are said is kept", function()
    local kept = nil
    local s = setup(function(ui)
        local rows = { ui.tag(ui.info("BuckMe", "1 $"), "balance", { key = "balance", text = "1 $" }) }
        rows[2] = ui.tag(ui.submenu("Home 1", ui.menu("Home 1", {})), "property", { key = "h1", id = "h1", name = "Home 1", amount = "1 $" })
        return ui.menu("Vice Coast Living", rows)
    end)
    s.screen.openings = { get = function() return kept end, set = function(n) kept = n end }
    s.screen:open()
    s.tick(1)
    local words, card = nil, nil
    for _, p in ipairs(s.drawn) do
        if p[1] == "text" and string.find(p[2], "Backspace", 1, true) then words = p end
        if p[1] == "text" and p[2] == "BUCKME BALANCE" then card = p end
    end
    T.truthy(words ~= nil and card ~= nil and words[4] + words[5].size < card[4], "the words end before the list begins: " .. tostring(words and words[4]) .. ", " .. tostring(card and card[4]))
    local lowest = math.huge
    for _, z in ipairs(s.screen.zones) do if z.kind == "row" then lowest = math.min(lowest, z.y) end end
    s.tick(Screen.TOAST + 0.5)
    local after = math.huge
    for _, z in ipairs(s.screen.zones) do if z.kind == "row" then after = math.min(after, z.y) end end
    T.equal(s.shows("Backspace"), false)
    T.truthy(after < lowest - 20, "the list takes the room back")
    T.equal(kept, 1)
    kept = 3                                            -- another session, the keys were said before
    s.press("back")
    s.screen:open()
    s.tick(0.5)
    T.equal(s.shows("Backspace"), false)
end)

T.test("the foot of a list that goes on names what is below; at its end it says nothing", function()
    local s = setup(function(ui)
        local rows = { ui.tag(ui.info("BuckMe", "1 $"), "balance", { key = "balance", text = "1 $" }) }
        for i = 1, 12 do
            rows[#rows + 1] = ui.tag(ui.submenu("Home " .. i, ui.menu("Home " .. i, {})), "property", { key = "h" .. i, id = "h" .. i,
                name = "Home " .. i, owned = i <= 6, amount = "1 $", state = "Yours" })
        end
        return ui.menu("Vice Coast Living", rows)
    end)
    s.screen.opened = Screen.HINTS
    s.screen:open()
    s.tick(1)
    T.truthy(s.shows("BELOW: FOR SALE"))
    for _ = 1, 8 do s.press("down") end
    s.tick(1)
    T.equal(s.shows("BELOW: FOR SALE"), false)
    T.truthy(s.shows("MORE BELOW"))
    for _ = 1, 3 do s.press("down") end
    s.tick(1)
    T.equal(s.shows("BELOW"), false)
    T.truthy(s.pieces() <= Screen.BUDGET + 11)
end)

T.test("the keys said at the first openings are the pad's once a pad is used, not when a key arrives as a button", function()
    local pad, key, kind = {}, nil, "xbox"
    local input = { pad_is_down = function(b) return pad[b] == true end, is_down = function(vk) return vk == key end, pad_type = function() return kind end }
    T.equal(Screen.pad_words(input), nil)
    pad.DPAD_DOWN = true
    T.equal(Screen.pad_words(input), "D-pad: move and change tab. A: open. B: back.")
    kind = "dualsense"
    T.equal(Screen.pad_words(input), "D-pad: move and change tab. Cross: open. Circle: back.")
    key = 40
    T.equal(Screen.pad_words(input), nil)
    T.equal(Screen.pad_words({}), nil)
end)

T.test("Enter on words goes to the button under them, then presses it", function()
    local pressed = 0
    local s = setup(function(ui) return ui.menu("A car", { ui.info("Car", "Vapid Stanier"), ui.info("Place 1", "On its place"),
        ui.action("Bring it to the gate", function() pressed = pressed + 1 end) }) end)
    s.screen:open()
    s.tick(0.5)
    s.taps.select = true s.tick()
    local _, sel = s.screen:page()
    T.equal(sel, 3)
    T.equal(pressed, 0, "the words press nothing")
    s.tick(0.3)
    s.taps.select = true s.tick()
    T.equal(pressed, 1)
end)
