-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Original doors of the catalog properties, with a simulated game world.
local T = require("vise_test")
local Doors = require("vcl_doors")

local FRONT, SIDE, UP = "40e6500e46dcabe2", "bd6d0756f5094ce1", "22bc15dccbb290f3"

local function world()
    local w = { me = { x = 0, y = 0, z = 1 }, logs = {}, told = {}, calls = {}, people_list = {}, removed = {}, searches = {} }
    w.all = {      -- the doors that exist in the game
        [FRONT] = { x = 10, y = 0, z = 0, locked = false },
        [SIDE] = { x = 10, y = 2, z = 0, locked = true },
        [UP] = { x = 14, y = 8, z = 4, locked = false },
    }
    w.port = {
        player = function() return w.me end,
        doors = function(x, y, z, r)
            w.searches[#w.searches + 1] = r
            local out = {}
            for id, d in pairs(w.all) do
                if (d.x - x) ^ 2 + (d.y - y) ^ 2 + (d.z - z) ^ 2 <= r * r then out[#out + 1] = { id = "0x" .. id:upper(), x = d.x, y = d.y, z = d.z } end
            end
            return out
        end,
        is_locked = function(id) return w.all[id].locked end,
        lock = function(id) w.all[id].locked = true w.calls[#w.calls + 1] = "lock " .. id end,
        unlock = function(id) w.all[id].locked = false w.calls[#w.calls + 1] = "unlock " .. id end,
        open = function(id) w.all[id].locked = false w.calls[#w.calls + 1] = "open " .. id end,
        close = function(id) w.calls[#w.calls + 1] = "close " .. id end,
        people = function() return w.people_list end,
        remove = function(h) w.removed[#w.removed + 1] = h return true end,
    }
    w.doors = Doors.new({ world = w.port, log = function(s) w.logs[#w.logs + 1] = s end,
        on_refuse = function(id, why) w.told[#w.told + 1] = id .. ":" .. why end })
    return w
end
local function entries(owned, locked)
    return {
        { id = "villa", x = 10, y = 0, z = 0, door = FRONT, owned = owned, locked = locked or false },
        { id = "villa", x = 10, y = 2, z = 0, door = SIDE, owned = owned, locked = locked or false },
        { id = "villa", x = 14, y = 8, z = 4, door = UP, owned = owned, locked = locked or false },
        { id = "flat", x = 500, y = 500, z = 50, owned = true, locked = false },      -- built room: no original door
    }
end
local function run(w, e, seconds) for _ = 1, math.floor((seconds or 1) / 0.1) do w.doors:tick(0.1, e) end end
local function count(list, text) local n = 0 for _, s in ipairs(list) do if s == text then n = n + 1 end end return n end
local function has(list, text) return count(list, text) > 0 end

T.test("door ids are normalised", function()
    T.equal(Doors.clean_id("0x40E6500E46DCABE2"), FRONT)
    T.equal(Doors.clean_id("abc"), "0000000000000abc")
    T.equal(Doors.clean_id("0x0000000000000000"), nil)
    T.equal(Doors.clean_id(12), nil)
end)

T.test("far from every door: nothing is searched, nothing is touched", function()
    local w = world()
    w.me = { x = 300, y = 300, z = 0 }
    run(w, entries(false), 3)
    T.equal(#w.searches, 0) T.equal(#w.calls, 0)
end)

T.test("not ours: the free door is locked once, the door the game already locks is left alone", function()
    local w = world()
    w.me = { x = 6, y = 0, z = 1 }
    run(w, entries(false), 5)
    T.equal(count(w.calls, "lock " .. FRONT), 1)
    T.equal(count(w.calls, "lock " .. SIDE), 0)
    T.truthy(has(w.logs, "VCL|DOOR|LOCK|villa|" .. FRONT .. "|was=false"))
    T.truthy(has(w.logs, "VCL|DOOR|LOCK|villa|" .. SIDE .. "|was=true"))
    T.truthy(has(w.logs, "VCL|DOOR|LOCKED|villa|" .. FRONT .. "|now=true"))
    T.equal(#w.told, 0)                                   -- 4 m away: no message yet
end)

T.test("burglary stays possible: a forced door is never pulled shut again", function()
    local w = world()
    w.me = { x = 8.5, y = 0, z = 0.5 }
    run(w, entries(false), 3)
    local before = #w.calls
    w.all[FRONT].locked = false                           -- the player broke the door open
    run(w, entries(false), 10)
    T.equal(#w.calls, before)
end)

T.test("refusal: one message per approach, with the reason", function()
    local w = world()
    w.me = { x = 8.5, y = 0, z = 0.5 }
    run(w, entries(false), 20)
    T.equal(#w.told, 1) T.equal(w.told[1], "villa:not_owned")
    w.me = { x = 0, y = 0, z = 1 } run(w, entries(false), 5)
    w.me = { x = 8.5, y = 0, z = 0.5 } run(w, entries(false), 2)
    T.equal(#w.told, 2)
    run(w, entries(true, true), 2)                         -- bought and locked on the spot: the reason changes
    T.equal(w.told[#w.told], "villa:locked")
end)

T.test("ours: the door opens at close range only, once per approach", function()
    local w = world()
    w.me = { x = 6, y = 0, z = 1 }
    run(w, entries(true), 3)
    T.equal(count(w.calls, "open " .. FRONT), 0)
    w.me = { x = 8.5, y = 0, z = 0.5 }
    run(w, entries(true), 5)
    T.equal(count(w.calls, "open " .. FRONT), 1)
    T.truthy(has(w.logs, "VCL|DOOR|OPEN|villa|" .. FRONT))
    w.me = { x = 4, y = 0, z = 1 } run(w, entries(true), 2)
    w.me = { x = 8.5, y = 0, z = 0.5 } run(w, entries(true), 2)
    T.equal(count(w.calls, "open " .. FRONT), 2)
end)

T.test("a door on another floor does not open from below", function()
    local w = world()
    w.me = { x = 14, y = 8, z = 1 }                        -- right under the first-floor door
    run(w, entries(true), 3)
    T.equal(count(w.calls, "open " .. UP), 0)
    w.me = { x = 13, y = 8, z = 5 }
    run(w, entries(true), 3)
    T.equal(count(w.calls, "open " .. UP), 1)
end)

T.test("buying in front of the locked door unlocks and opens it; locking closes it again", function()
    local w = world()
    w.me = { x = 8.5, y = 0, z = 0.5 }
    run(w, entries(false), 2)
    run(w, entries(true), 2)
    T.truthy(has(w.logs, "VCL|DOOR|UNLOCK|villa|" .. FRONT))
    T.equal(count(w.calls, "open " .. FRONT), 1)
    run(w, entries(true, true), 2)
    T.truthy(has(w.calls, "close " .. FRONT))
    T.truthy(has(w.logs, "VCL|DOOR|LOCK|villa|" .. FRONT .. "|was=false"))
    T.equal(w.all[FRONT].locked, true)
end)

T.test("every search is a small one, around a catalog door", function()
    local w = world()
    w.me = { x = 8.5, y = 0, z = 0.5 }
    run(w, entries(true), 2)
    T.truthy(#w.searches > 0)
    for _, r in ipairs(w.searches) do T.truthy(r <= 2.2) end
end)

T.test("a home we own is emptied of its occupants; a home that is not ours keeps them", function()
    local w = world()
    w.me = { x = 8.5, y = 0, z = 0.5 }
    w.people_list = { { handle = "inside", x = 12, y = 4, z = 1 }, { handle = "street", x = 60, y = 0, z = 1 },
        { handle = "cellar", x = 12, y = 4, z = -9 } }
    run(w, entries(false), 6)
    T.equal(#w.removed, 0)
    run(w, entries(true), 1)
    T.equal(count(w.removed, "inside"), 1) T.equal(count(w.removed, "street"), 0) T.equal(count(w.removed, "cellar"), 0)
    T.truthy(has(w.logs, "VCL|DOOR|EVICT|villa|seen=1|removed=1"))
end)

T.test("a property with fewer than three original doors is not treated as a home", function()
    local w = world()
    w.me = { x = 8.5, y = 0, z = 0.5 }
    w.people_list = { { handle = "guest", x = 10, y = 1, z = 1 } }
    run(w, { entries(true)[1], entries(true)[2] }, 6)
    T.equal(#w.removed, 0)
end)

T.test("survey: lists the doors around the player, nearest radii merged", function()
    local w = world()
    w.me = { x = 9, y = 1, z = 0 }
    local found = w.doors:survey()
    T.equal(#found, 2)
    T.equal(found[1].id, FRONT) T.equal(found[2].id, SIDE) T.equal(found[2].locked, true)
    T.truthy(has(w.logs, "VCL|DOOR|SURVEY|END"))
end)

T.test("when the script stops, only the doors we locked are given back", function()
    local w = world()
    w.me = { x = 8.5, y = 0, z = 0.5 }
    run(w, entries(false), 3)
    w.doors:release()
    T.equal(count(w.calls, "unlock " .. FRONT), 1)
    T.equal(count(w.calls, "unlock " .. SIDE), 0)
    T.equal(w.all[SIDE].locked, true)
    T.truthy(has(w.logs, "VCL|DOOR|RELEASE|restored=2"))      -- the front door and the one upstairs, both within reach
end)

T.test("when the script stops, a door the game locked and we opened is closed and locked again", function()
    local w = world()
    w.me = { x = 9, y = 1.6, z = 0.5 }                     -- the owner, in front of the door the game keeps locked
    run(w, entries(true), 3)
    T.truthy(has(w.logs, "VCL|DOOR|SEEN|villa|" .. SIDE .. "|locked=true"))
    T.equal(count(w.calls, "open " .. SIDE), 1) T.equal(w.all[SIDE].locked, false)
    w.doors:release()
    T.equal(w.all[SIDE].locked, true)
    T.equal(count(w.calls, "close " .. SIDE), 1)
    T.equal(w.all[FRONT].locked, false)                    -- the free door we opened stays free
    w.doors:release()                                      -- nothing left to give back
    T.equal(count(w.calls, "lock " .. SIDE), 1)
end)

T.test("a door we never touched is left alone when the script stops", function()
    local w = world()
    w.me = { x = 6, y = 0, z = 1 }                         -- the owner, 4 m away: seen, not opened
    run(w, entries(true), 3)
    w.doors:release()
    T.equal(#w.calls, 0)
end)

T.test("a failing game call is logged, at most three times, and never stops the script", function()
    local w = world()
    w.me = { x = 8.5, y = 0, z = 0.5 }
    w.port.doors = function() error("native down") end
    run(w, entries(false), 10)
    local n = 0
    for _, s in ipairs(w.logs) do if s:find("VCL|DOOR|ERROR|", 1, true) then n = n + 1 end end
    T.equal(n, 3)
end)
