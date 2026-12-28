-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Map icons of the catalog properties, with a simulated game map.
local T = require("vise_test")
local Map = require("vcl_map")

local function world()
    local w = { next = 1, live = {}, added = {}, removed = {}, logs = {}, refuse = false, updates = 0 }
    w.port = {
        add = function(x, y, z, opts)
            if w.refuse then return nil, "the game made no blip" end
            local id = w.next
            w.next = w.next + 1
            w.live[id] = { x = x, y = y, z = z, text = opts.text, scale = opts.scale }
            w.added[#w.added + 1] = id
            return id
        end,
        remove = function(id) w.live[id] = nil w.removed[#w.removed + 1] = id return true end,
        update = function() w.updates = w.updates + 1 end,
    }
    w.map = Map.new({ map = w.port, log = function(s) w.logs[#w.logs + 1] = s end })
    return w
end
local function rows(villa, flat)
    return {
        { id = "villa", name = "Villa", owned = villa, x = 1, y = 2, z = 3 },
        { id = "flat", name = "Flat", owned = flat, x = 4, y = 5, z = 6 },
    }
end
local function live(w) local n = 0 for _ in pairs(w.live) do n = n + 1 end return n end
local function run(w, r, seconds) for _ = 1, math.floor((seconds or 1) / 0.1) do w.map:tick(0.1, function() return r end) end end
local function find(w, text) for _, b in pairs(w.live) do if b.text == text then return b end end end

T.test("one icon per property, placed once however long we wait", function()
    local w = world()
    run(w, rows(true, false), 30)
    T.equal(live(w), 2) T.equal(#w.added, 2) T.equal(#w.removed, 0)
    T.truthy(w.updates > 0)
end)

T.test("ours carries its name; for sale says so, smaller", function()
    local w = world()
    run(w, rows(true, false), 2)
    T.equal(find(w, "Villa").scale, 1)
    T.equal(find(w, "Flat (for sale)").scale, 0.75)
    T.equal(find(w, "Villa").x, 1)
end)

T.test("buying or selling replaces the icon, without leaving the old one", function()
    local w = world()
    run(w, rows(false, false), 2)
    run(w, rows(true, false), 2)
    T.equal(live(w), 2) T.equal(#w.removed, 1)
    T.truthy(find(w, "Villa") ~= nil) T.truthy(find(w, "Villa (for sale)") == nil)
end)

T.test("a property that leaves the catalog loses its icon", function()
    local w = world()
    run(w, rows(true, true), 2)
    run(w, { rows(true, true)[1] }, 2)
    T.equal(live(w), 1)
end)

T.test("for-sale icons can be turned off", function()
    local w = world()
    Map.FOR_SALE = false
    run(w, rows(true, false), 2)
    Map.FOR_SALE = true
    T.equal(live(w), 1) T.truthy(find(w, "Villa") ~= nil)
end)

T.test("refused by the game: retried every few seconds, said once", function()
    local w = world()
    w.refuse = true
    run(w, rows(true, false), 20)
    T.equal(live(w), 0)
    local said = 0
    for _, s in ipairs(w.logs) do if s:find("VCL|MAP|REFUSED|villa|", 1, true) then said = said + 1 end end
    T.equal(said, 1)
    w.refuse = false
    run(w, rows(true, false), 6)
    T.equal(live(w), 2)
end)

T.test("a property without coordinates is skipped", function()
    local w = world()
    run(w, { { id = "x", name = "X", owned = true } }, 3)
    T.equal(live(w), 0) T.equal(#w.logs, 0)
end)

T.test("when the script stops, every icon leaves the map", function()
    local w = world()
    run(w, rows(true, false), 2)
    w.map:release()
    T.equal(live(w), 0)
end)
