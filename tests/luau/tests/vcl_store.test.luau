-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The store of the game: never more than 270 objects of ours, also while the game is still taking away those of the place before (it takes
-- its time: 0.1 to 3 seconds here). Real rooms, the real vcl_furniture_runtime, as many pieces as the heaviest homes for sale.
local T = require("vise_test")
local L = require("vcl_parking_world")
local Finish = require("vcl_finishes")
local Listings = require("vcl_listings")
local Remote = require("vcl_remote")
local Shell = require("vcl_shell")

local MOST = 270
-- Tower: 98 pieces of furniture and 40 of partitions ; villa: 66 and 35 ; penthouse: 78 and 25 (vcl_listings).
local HOMES = { { "tower", 215, 42.5, 98, 40 }, { "penthouse", 219, 74.5, 78, 25 }, { "villa", 223, 42.5, 66, 35 }, { "villa", 330, 11, 66, 35 }, { "tower", 345, 11, 98, 40 } }
local function world(seed, never, keep)
    local list, furnish, rs = {}, {}, seed
    for i, q in ipairs(HOMES) do
        local l = Listings.get(q[1])
        local h = assert(Remote.create(list, { x = q[2], y = 100, z = q[3], heading = 0 }, { w = l.w, d = l.d, name = "Home " .. i, sale = q[1] == "penthouse" and Listings.sale(l) or nil }))
        h.finish = Finish.clean(Listings.packed(q[1]).finish)
        furnish[i] = { q[4], q[5] }
    end
    local w
    w = L.world({ homes = list, furnish = furnish, owns = function() return true end, delay = 0.05, before = keep and keep.before, late = keep and keep.late, late_homes = keep and keep.late_homes, prefs = keep and keep.prefs, slow = function()
        if w.never then return nil end
        rs = (rs * 1103515245 + 12345) % 2147483648
        return 0.1 + (math.floor(rs / 65536) % 1000) / 1000 * 2.9
    end })
    w.never = never
    w.ids = {}
    for i, h in ipairs(list) do w.ids[i] = Remote.id(h) end
    return w
end
local function tail(w) return table.concat(w.logs, " ; ", math.max(1, #w.logs - 6)) .. " | " .. table.concat(w.notes, " ; ") .. " | " .. tostring(w.parking.said) end
local function run(w, seconds, stop)
    for k = 1, math.floor(seconds / 0.05 + 0.5) do
        if k % 5 == 0 then T.wait(1) end
        w.tick(0.05)
        if w.over then error("over the store: " .. w.over .. " :: " .. tail(w), 0) end
        if stop and stop() then return true end
    end
    return stop == nil
end
local function press(w) w.press = true w.tick(0.05) end
local function still(w) return w.parking.trip == nil and w.remote.job == nil end
local function full(w, i) return w.furniture:status(w.ids[i]).live == HOMES[i][4] and w.walls:status(w.ids[i]).live == HOMES[i][5] end
local function before(w, i) local h = w.list[i] w.me = { x = h.x, y = h.y - 1, z = h.z, h = 0 } end
local function up(w, part)
    w.me = { x = 212, y = 100, z = 11, h = 0 }
    run(w, 0.3) press(w)
    T.truthy(run(w, 15, function() return w.asked ~= nil end), "the panel: " .. tail(w))
    T.truthy(L.pick(w, part), part .. " is a row: " .. L.read(w))
end
local function home(w, i) return run(w, 45, function() return w.remote.inside == w.ids[i] and still(w) end) end
local function leave_to(w, i, part)
    local h = w.list[i]
    local x, y = Shell.world(Shell.axes(Remote.shell_frame(h)), 0, 0.6, 0)
    w.me = { x = x, y = y, z = Remote.floor(h) + 1, h = h.heading + math.pi }
    T.truthy(run(w, 4, function() return w.rhint ~= nil end), "the way out: " .. tail(w))
    press(w)
    T.truthy(L.pick(w, part), part .. " in: " .. L.read(w))
end
local function lobby(w) return run(w, 40, function() return still(w) and w.parking.at == "level" and w.parking.inside.of ~= nil end) end
local function door(w, i)
    T.truthy(L.at_door(w, w.ids[i]) and run(w, 40, function() return string.find(w.hint or "", "^E   Enter ") ~= nil end), "the door of " .. i .. ": " .. tail(w))
end

T.test("in the street: from the door of one furnished home to that of another", function()
    for seed = 1, 3 do
        local w = world(seed)
        before(w, 4)
        T.truthy(run(w, 25, function() return full(w, 4) end), "it stands: " .. tail(w))
        before(w, 5)
        T.truthy(run(w, 30, function() return full(w, 5) end), "so does the other: " .. tail(w))
        w.me = { x = 5000, y = 100, z = 11, h = 0 }
        run(w, 10)
        local left = {}
        for _, ob in pairs(w.objects) do left[#left + 1] = ob.model .. (ob.dying and " going" or "") end
        T.truthy(#left == 0, "left: " .. table.concat(left, ", ") .. tail(w))
    end
end)

T.test("the lift: penthouse, lobby, one door after the other, in, out, parking, street", function()
    for seed = 1, 2 do
        local w = world(seed)
        up(w, "Home 2")
        T.truthy(home(w, 2) and run(w, 20, function() return full(w, 2) end), "the penthouse: " .. tail(w))
        leave_to(w, 2, "Home 1, Home 3")
        T.truthy(lobby(w), "the lobby: " .. tail(w))
        door(w, 1) run(w, 5) door(w, 3) run(w, 1) door(w, 1)
        press(w)
        T.truthy(home(w, 1) and run(w, 20, function() return full(w, 1) end), "home, and all of it: " .. tail(w))
        leave_to(w, 1, "Lobby")
        T.truthy(lobby(w), "out: " .. tail(w))
        door(w, 1) press(w)
        T.truthy(home(w, 1) and run(w, 20, function() return full(w, 1) end), "in again: " .. tail(w))
        T.truthy(not w.fell, "nobody fell")                 -- (the made-up street has no ground before a door up there)
        leave_to(w, 1, "Street")
        T.truthy(run(w, 10, function() return w.remote.inside == nil and still(w) end), "the street: " .. tail(w))
        up(w, "Parking")
        T.truthy(run(w, 40, function() return still(w) and w.parking.at == "level" end), "the parking: " .. tail(w))
    end
end)

T.test("an import: all the furniture and the partitions are replaced", function()
    local w = world(5)
    before(w, 5)
    T.truthy(run(w, 25, function() return full(w, 5) end), "it stands")
    w.furniture.again(w.ids[5]) w.walls.again(w.ids[5])
    run(w, 0.5)
    T.truthy(run(w, 30, function() return full(w, 5) end), "the new ones: " .. tail(w))
end)

-- What the game never takes away. Nothing is built beside it ; he is told, in the light, on firm ground.
local function lit(w) return w.curtain == 0 and not w.held end
T.test("the home before never goes: no parking, no lobby and no other home is made ; each trip ends", function()
    -- By car.
    local w = world(1)
    before(w, 4)
    T.truthy(run(w, 25, function() return full(w, 4) end), "it stands")
    w.never = true
    w.car(L.CAR, 200, 100, 0.7)
    w.seat = L.CAR
    run(w, 1) press(w)
    T.truthy(run(w, 40, function() return w.parking.trip == nil and #w.notes > 0 end), "he is told: " .. tail(w))
    T.truthy(w.parking.inside == nil and w.parking.up == nil and lit(w) and w.seat == L.CAR and w.cars[L.CAR].z > 9, "in the street, at the wheel: " .. tail(w))
    -- By the lift.
    w = world(2)
    before(w, 4)
    T.truthy(run(w, 25, function() return full(w, 4) end), "it stands")
    w.never = true
    w.me = { x = 212, y = 100, z = 11, h = 0 }
    run(w, 0.3) press(w)
    T.truthy(w.parking.trip ~= nil, "he calls it")
    T.truthy(run(w, 60, function() return still(w) end) and w.parking.inside == nil and w.parking.up == nil and lit(w) and w.me.z > 10 and w.notes[1] == "The lift does not answer. Try again in a moment.", "in the street: " .. tail(w))
    -- By the door of another home.
    before(w, 5)
    run(w, 1) press(w)
    run(w, 40, function() return w.remote.job == nil and #w.notes > 1 end)
    T.truthy(w.remote.inside == nil and w.remote.job == nil and lit(w) and w.me.z > 10, "at the door: " .. tail(w))
    -- The game takes them away at last: all is as always.
    for _, ob in pairs(w.objects) do if ob.dying then ob.dying = w.clock + 1 end end
    w.never = nil
    before(w, 5)
    T.truthy(run(w, 40, function() return full(w, 5) end), "it is made: " .. tail(w))
end)

T.test("out of his home by the lobby, and nothing goes: he stays at home, whole, and the street is there", function()
    local w = world(3)
    up(w, "Home 2")
    T.truthy(home(w, 2) and run(w, 25, function() return full(w, 2) end), "the penthouse: " .. tail(w))
    w.never = true
    leave_to(w, 2, "Home 1, Home 3")
    T.truthy(run(w, 40, function() return still(w) end) and w.remote.inside == w.ids[2] and lit(w), "still at home: " .. tail(w))
    for _, ob in pairs(w.objects) do if ob.dying then ob.dying = w.clock + 1 end end
    w.never = nil
    T.truthy(run(w, 25, function() return full(w, 2) end) and not w.fell, "all of it is back: " .. tail(w))
end)

T.test("the script is started again, at home and in the parking: the new one waits for what the old one took away", function()
    local function keeper() local t = {} return { get = function() return t end, set = function(v) t = v end } end
    local function prefs() local t = {} return { get = function(k) return t[k] end, set = function(k, v) t[k] = v end } end
    for seed = 1, 4 do
        local keep = { late = keeper(), late_homes = keeper(), prefs = { prefs(), prefs() } }
        local w = world(seed, nil, keep)
        if seed % 2 == 1 then
            before(w, 5)
            T.truthy(run(w, 25, function() return full(w, 5) end), "it stands")
        else
            up(w, "Parking")
            T.truthy(run(w, 40, function() return still(w) and w.parking.at == "level" end), "the parking: " .. tail(w))
        end
        w.parking:release() w.remote:release() w.furniture:unload() w.walls:unload()
        keep.before = w
        w = world(seed + 10, nil, keep)
        before(w, 5)
        T.truthy(run(w, 30, function() return full(w, 5) end), "made again: " .. tail(w))
        T.truthy(#keep.late.get() == 0 and #keep.late_homes.get() == 0, "said once")
    end
end)

T.test("a few pieces taken away by hand never make him wait", function()
    local w = world(4)
    before(w, 5)
    T.truthy(run(w, 25, function() return full(w, 5) end), "it stands")
    w.never = true
    local n = 0
    for e, ob in pairs(w.objects) do if ob.model == "chair" and n < 4 then n = n + 1 w.props.delete(e) w.remote.claims:leave(e, ob.model, ob.x, ob.y, ob.z) end end
    T.truthy(w.remote.claims:clear(w.props), "four are nothing")
    for e, ob in pairs(w.objects) do if ob.model == "chair" and not ob.dying and n < 9 then n = n + 1 w.props.delete(e) w.remote.claims:leave(e, ob.model, ob.x, ob.y, ob.z) end end
    T.truthy(not w.remote.claims:clear(w.props), "nine are not")
end)

T.test("from his home to the lobby: room is made for the cabin before the lobby comes, not while it does", function()
    local w = world(5)
    local i = 2
    up(w, "Home 2")
    T.truthy(home(w, i), "home: " .. tail(w))
    T.truthy(run(w, 20, function() return w.parking.cab == nil and full(w, i) end), "no cabin")
    leave_to(w, i, "Home 1, Home 3")
    local first, least = nil, math.huge
    for k = 1, 400 do
        if k % 5 == 0 then T.wait(1) end
        run(w, 0.05)
        local m = w.furniture.most(w.ids[i])
        if m and w.remote.inside == w.ids[i] then first = first or m least = math.min(least, m) end
    end
    T.truthy(first ~= nil and first < HOMES[i][4], "less furniture beside the lobby: " .. tostring(first))
    T.equal(least, first, "asked to make room twice")
end)
