-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The VCL app at rest and at the end of its lists, frame by frame: once nothing is pressed nothing moves, and every
-- row of a page can be reached and read whole, with the keys and with the mouse, whatever the page costs to draw.
-- Reported in game on 27 Dec 2026: "the text starts to shake" and "scrolling down sometimes stops at 3/4".
local T = require("vise_test")
local Screen = require("vcl_phone_screen")
local Frame = require("vcl_phone_frame")
local Kit = require("ui_kit_draw")

local TEXT = "Tenants report a problem now and then. Off: no new problem appears; those already reported stay until repaired."
local TOP, FOOT = 128 + 16, 10          -- the list's area: under the header, above the tabs (layout units)

-- The three places the app is drawn in: the glass of the phone in hand (a target of its own), VCL's phone drawn on
-- the screen, and the tablet's glass (the rectangle measured in game). The texts are measured with the real font.
local PLACES = {
    phone = function() return nil end,
    drawn = function(f) f.set(1920, 1080) end,
    tablet = function(f) f.set_rect(0.3707 * 1920, 0.1120 * 1080, 0.2587 * 1920, 0.7760 * 1080, 1080) end,
}

local function setup(build, place)
    local s = { keys = {}, texts = {}, view = { pitch = 0, yaw = 0 }, noise = 0, ticks = 0, scale = 1, oy = 0 }
    local raw = {
        rect = function() end, round_rect = function() end, shape = function() end, set_alpha = function() end, clip = function() end,
        text = function(text, x, y) s.texts[#s.texts + 1] = { text, x, y } end,
        measure = Kit.measure,
    }
    local frame = Frame.new(raw)
    local set = PLACES[place or "phone"]
    s.port = {
        find = function() return "screen" end, attach = function(_, w, h) return { w = w, h = h } end,
        detach = function() end, valid = function() return true end,
        paint = function(_, fn)
            s.texts = {}
            if place and place ~= "phone" then set(frame) end
            fn(Frame.canvas(1080))
        end,
    }
    s.screen = Screen.new({ port = s.port, draw = (place and place ~= "phone") and frame.draw or raw, build = build,
        gain = function() return 2200 end,
        pointer = { look = function() return s.view.pitch, s.view.yaw end, lock = function() return true end,
            hold = function() end, unlock = function() end } })
    function s.tick(n)
        for _ = 1, n or 1 do
            s.ticks += 1
            if s.noise > 0 then         -- a camera at rest is never read twice the same to the last digit
                s.view.yaw += (s.ticks % 2 == 0 and 1 or -1) * s.noise
                s.view.pitch += (s.ticks % 2 == 0 and -1 or 1) * s.noise
            end
            s.screen:tick(0.05, function(b) return s.keys[b] == true end)
            T.truthy(s.screen.cost <= Screen.BUDGET)
            if s.ticks % 6 == 0 then T.wait(1) end
        end
    end
    function s.press(b)
        s.keys[b] = true
        s.tick()
        s.keys[b] = false
        s.tick()
    end
    -- What the frame shows, as one word: the scroll and every text with its place.
    function s.print()
        local out = { string.format("%.4f", s.screen.scroll) }
        for _, t in ipairs(s.texts) do out[#out + 1] = string.format("%s@%.4f,%.4f", t[1], t[2], t[3]) end
        return table.concat(out, "|")
    end
    -- Frames, out of n, that are not the same as the one before.
    function s.moving(n)
        local count, last = 0, s.print()
        for _ = 1, n do
            s.tick()
            local now = s.print()
            if now ~= last then count += 1 end
            last = now
        end
        return count
    end
    function s.sel()
        local _, sel = s.screen:page()
        return sel
    end
    -- Where a row that is drawn can be clicked: what is in view of it.
    function s.zone(row)
        for _, z in ipairs(s.screen.zones) do
            if z.kind == "row" and z.row == row and not z.unseen then return z end
        end
        return nil
    end
    function s.mouse(dx, dy)
        s.view.yaw -= dx / 2200
        s.view.pitch -= dy / 2200
        s.tick()
    end
    s.screen:open()
    s.tick(math.ceil((Screen.TOAST + 0.5) / 0.05))
    return s
end

local function prose(ui)
    local rows = {}
    for i = 1, 12 do rows[i] = ui.info("Paragraph " .. i, i .. ". " .. TEXT) end
    return ui.menu("Too much to read at once", rows)
end
local function mixed(ui)
    local rows = {}
    for i = 1, 14 do
        if i % 3 == 0 then rows[i] = ui.info("Note " .. i, i .. ". " .. TEXT)
        elseif i % 3 == 1 then rows[i] = ui.action("A long action to choose, number " .. i, function() end)
        else rows[i] = ui.toggle("A setting with a long name " .. i, true, function() end) end
    end
    return ui.menu("Settings", rows)
end
local function light(ui)
    local rows = {}
    for i = 1, 20 do rows[i] = ui.action("Row " .. i, function() end) end
    return ui.menu("Light", rows)
end
-- The app with its tabs: cards, the balance above them.
local function homes(ui)
    local rows = { ui.tag(ui.info("BuckMe", "1 000 $"), "balance", { key = "balance", text = "1 000 000 $" }) }
    for i = 1, 12 do
        rows[#rows + 1] = ui.tag(ui.submenu("Home " .. i, ui.menu("Home " .. i, {})), "property", { key = "h" .. i, id = "h" .. i,
            name = "The Borough - Apartment " .. i, owned = i <= 8, rented = i <= 5, next_min = 12, amount = "1 250 000 $", state = "Yours" })
    end
    return ui.menu("Vice Coast Living", rows)
end
local PAGES = { prose = { prose, 12 }, mixed = { mixed, 14 }, light = { light, 20 }, homes = { homes, 12 } }

for _, name in ipairs({ "prose", "mixed", "light", "homes" }) do
for _, place in ipairs(name == "mixed" and { "phone", "drawn", "tablet" } or { "tablet" }) do
T.test("keys, " .. name .. " page, " .. place .. ": still on every row once nothing is pressed, and every row whole", function()
    local s = setup(PAGES[name][1], place)
    local n, shaking, cut = PAGES[name][2], {}, {}
    local want, by, seen = s.sel(), 1, { [s.sel()] = true }
    for _ = 1, 4 * n do                                 -- down to the last row, then up to the first
        if want == n then by = -1 end
        local whole = {}
        for row = 1, n do local z = s.zone(row); whole[row] = z ~= nil and not z.cut end
        s.press(by == 1 and "down" or "up")
        local was = want
        want = s.sel()
        if by == -1 and want >= was then                -- only information left above, all of it in view: round to the end
            for row = 1, was - 1 do T.truthy(whole[row]) end
            break
        end
        T.truthy((want - was) * by >= 1)
        for row = was + by, want - by, by do            -- passed over: it was there to be read
            T.truthy(whole[row])
            seen[row] = true
        end
        seen[want] = true
        s.tick(20)
        local m = s.moving(6)
        if m > 0 then shaking[#shaking + 1] = want .. ":" .. m end
        local z, bar = s.zone(want), s.screen.app and 112 or 0
        local b = s.screen.want_cur
        local H = 1080 / (618 / 690) - bar - FOOT
        if not z or z.h < b.h - 0.6 or z.y < TOP - 0.6 or z.y + z.h > H + 0.6 then cut[#cut + 1] = want end
        if by == -1 and want == 1 then break end
    end
    for row = 1, n do T.truthy(seen[row]) end
    T.equal(table.concat(shaking, " "), "")
    T.equal(table.concat(cut, " "), "")
end)
end
end

for _, name in ipairs({ "prose", "mixed", "light", "homes" }) do
T.test("mouse, " .. name .. " page: moved about at the foot of the list, it reaches the last row; at the top, the first", function()
    local s = setup(PAGES[name][1], "tablet")
    s.press("pointer")
    s.tick(math.ceil((Screen.TOAST + 0.5) / 0.05))
    T.equal(s.screen.ptr.way, "lock")
    local n = PAGES[name][2]
    local H = 1080 / (618 / 690) - (s.screen.app and 112 or 0) - FOOT
    s.mouse(0, H - 30 - s.screen.ptr.y)                 -- 30 above the foot of the list, then small moves around there
    for i = 1, 160 do
        s.mouse(i % 2 == 0 and 8 or -8, i % 4 < 2 and 5 or -5)
        if s.sel() == n then break end
    end
    local low = s.sel()
    s.tick(20)
    local still = s.moving(6)
    s.mouse(0, TOP + 30 - s.screen.ptr.y)
    for i = 1, 160 do
        s.mouse(i % 2 == 0 and 8 or -8, i % 4 < 2 and 5 or -5)
        if s.sel() == 1 then break end
    end
    T.equal(low, n)
    T.equal(still, 0)
    T.equal(s.sel(), 1)
end)
end

T.test("a mouse at rest is not a mouse that moves: the arrows keep the row they chose", function()
    local s = setup(light, "tablet")
    s.press("pointer")
    s.tick(math.ceil((Screen.TOAST + 0.5) / 0.05))
    s.mouse(0, 100)
    s.noise = 1e-6                                      -- radians: seen in the game's log as "0.0000" and "-0.0000"
    local at = s.sel()
    for i = 1, 6 do
        s.press("down")
        s.tick(10)
        T.equal(s.sel(), at + i)
    end
end)

T.test("a click where the list goes on, on a row that is not drawn: it is brought into view, not opened", function()
    local opened = 0
    local s = setup(function(ui)
        local rows = {}
        for i = 1, 3 do rows[i] = ui.info("Paragraph " .. i, TEXT .. " " .. TEXT) end
        for i = 4, 6 do rows[i] = ui.action("Row " .. i, function() opened += 1 end) end
        return ui.menu("Costly", rows)
    end, "tablet")
    s.press("pointer")
    s.tick(math.ceil((Screen.TOAST + 0.5) / 0.05))
    local z = nil
    for _, one in ipairs(s.screen.zones) do if one.unseen and one.row == 4 and one.h > 50 then z = one end end
    T.truthy(z ~= nil)
    s.screen.ptr.x, s.screen.ptr.y = z.x + 50, z.y + 40
    -- The mouse has not moved for a while: its pointer is not on the glass. A click there only shows it.
    s.press("click")
    T.equal(s.sel(), 1)
    T.truthy(s.screen.ptr.still < 1)
    s.press("click")
    T.equal(opened, 0)
    T.equal(s.sel(), 4)
    s.tick(20)
    z = s.zone(4)
    T.truthy(z ~= nil and z.h > 90)
    s.screen.ptr.x, s.screen.ptr.y = z.x + 50, z.y + 40
    s.press("click")
    T.equal(opened, 1)
end)

-- What makes a page costlier or cheaper to draw while the player looks at its last rows: nothing may go to and fro.
T.test("a live figure that changes length, on the last rows of a costly page: the list stays where it is", function()
    local n = 0
    local s = setup(function(ui)
        n += 1
        local rows = {}
        for i = 1, 12 do
            -- one more letter, one less, at each rebuild; the length differs from row to row, to pass by the limit
            rows[i] = ui.info("Paragraph " .. i, string.sub(TEXT, 1, 40 + 5 * i) .. string.rep("9", 1 + (n % 2) * 4))
        end
        return ui.menu("Live", rows)
    end, "tablet")
    for row = 2, 12 do
        s.press("down")
        s.tick(45)                                      -- at rest, and both lengths seen
        local at = s.screen.want_scroll
        for _ = 1, 44 do
            s.tick()
            T.equal(s.screen.want_scroll, at)
            T.equal(s.screen.scroll, at)
        end
        T.equal(s.sel(), row)
    end
end)

T.test("a message, then a question, over the end of a costly page: the list settles and comes to rest each time", function()
    local s = setup(mixed, "tablet")
    s.press("up")                                       -- from the first row to the last
    s.tick(20)
    T.equal(s.sel(), 14)
    s.screen.ui.notify(TEXT)
    s.tick(24)
    T.equal(s.moving(20), 0)
    T.truthy(s.zone(14) ~= nil)
    s.tick(math.ceil(Screen.TOAST / 0.05))
    T.equal(s.screen.toast, nil)
    s.tick(20)
    T.equal(s.moving(6), 0)
    local at = s.screen.scroll
    s.screen.ui.confirm("A question?", TEXT .. " " .. TEXT, function() end)
    for _ = 1, 20 do
        s.tick()
        T.equal(s.screen.scroll, at)                    -- the page behind a question does not move
    end
    s.press("back")
    s.tick(6)
    T.equal(s.screen.scroll, at)
end)

T.test("pages of every kind, drawn by lot: at rest nothing moves, and nothing is missing above the chosen row", function()
    local seed = 7
    local function lot(k)
        seed = (seed * 16807) % 2147483647
        return seed % k + 1
    end
    for _ = 1, 5 do
        local kinds, n = {}, 6 + lot(12)
        for i = 1, n do kinds[i] = { lot(4), lot(#TEXT) } end
        local s = setup(function(ui)
            local rows = {}
            for i, k in ipairs(kinds) do
                local words = string.sub(TEXT, 1, k[2])
                if k[1] == 1 then rows[i] = ui.info("Row " .. i, words .. " " .. TEXT)
                elseif k[1] == 2 then rows[i] = ui.info("Row " .. i, words)
                elseif k[1] == 3 then rows[i] = ui.action("Row " .. i .. " " .. string.sub(words, 1, 30), function() end)
                else rows[i] = ui.toggle("Row " .. i, false, function() end) end
            end
            return ui.menu("By lot", rows)
        end, "tablet")
        for step = 1, 2 * n do
            s.press(step <= n and "down" or "up")
            s.tick(16)
            T.equal(s.moving(2), 0)
            local z, sel = s.zone(s.sel()), s.sel()
            T.truthy(z ~= nil and z.h >= s.screen.want_cur.h - 0.6)
            -- from the first row on the glass to the chosen one, every row is there
            local first = nil
            for row = 1, sel do
                if s.zone(row) then first = first or row elseif first then error("row " .. row .. " missing above row " .. sel) end
            end
            local head = s.zone(first)
            T.truthy(head.y <= TOP + 14 + 0.6)
        end
    end
end)

T.test("information in view is passed over in one press, both ways", function()
    local s = setup(function(ui)
        local rows = {}
        for i = 1, 5 do rows[i] = ui.info("Fact " .. i, "Short") end
        for i = 6, 8 do rows[i] = ui.action("Button " .. i, function() end) end
        return ui.menu("A building", rows)
    end, "tablet")
    T.equal(s.sel(), 1)
    s.press("down"); s.tick(16)
    T.equal(s.sel(), 6)
    s.press("down"); s.tick(16)
    T.equal(s.sel(), 7)
    s.press("up"); s.tick(16)
    T.equal(s.sel(), 6)
    s.press("up"); s.tick(16)
    T.equal(s.sel(), 8)                 -- nothing to press above: the end, as from the first line
end)
