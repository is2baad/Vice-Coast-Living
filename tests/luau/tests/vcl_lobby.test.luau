-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The lobby the lift of a building opens on, the front doors in it, and whose lift is a private one.
local T = require("vise_test")
local L = require("vcl_parking_world")
local Lift = require("vcl_lift")
local Lobby = require("vcl_lobby")
local Remote = require("vcl_remote")
local Shell = require("vcl_shell")
local Parking = require("vcl_parking")
local Entry = require("vcl_entry")

local function run(w, seconds, stop)
    for k = 1, math.floor(seconds / 0.05 + 0.5) do
        if k % 4 == 0 then T.wait(1) end
        w.tick(0.05)
        if stop and stop() then return true end
    end
    return stop == nil
end
local function press(w) w.press = true w.tick(0.05) end
local function tail(w) return table.concat(w.logs, " ; ", math.max(1, #w.logs - 6)) .. " | " .. table.concat(w.notes, " ; ") .. " | " .. tostring(w.parking.said) end
local function add(w, name, z, x)
    local h = assert(Remote.create(w.list, { x = x, y = 100, z = z, heading = 0 }, { w = 6.4, d = 4.8, name = name }))
    local id = Remote.id(h)
    w.rows[#w.rows + 1] = { id = id, home = h, name = name, may = true, verb = "Enter" }
    w.owned[id] = true
    w.parking:changed()
    return id
end
-- By the lift of the street, to a row of its panel.
local function up(w, part)
    w.me = { x = 212, y = 100, z = 11, h = 0 }
    run(w, 0.3)
    press(w)
    T.truthy(run(w, 8, function() return w.asked ~= nil end), "the panel: " .. tail(w))
    T.truthy(L.pick(w, part), part .. " is a row")
end
local function lobby(w) return run(w, 30, function() return w.parking.trip == nil and w.parking.at == "level" end) and w.parking.inside.of ~= nil end
local function key(w) return run(w, 25, function() return string.find(w.hint or "", "^E   Enter ") ~= nil end) end
local function home(w, id) return run(w, 10, function() return w.remote.inside == id and w.remote.job == nil and w.parking.trip == nil end) end
local function leave_to(w, id, part)
    local h = nil
    for _, q in ipairs(w.list) do if Remote.id(q) == id then h = q end end
    local x, y = Shell.world(Shell.axes(Remote.shell_frame(h)), 0, 0.6, 0)
    w.me = { x = x, y = y, z = Remote.floor(h) + 1, h = h.heading + math.pi }
    T.truthy(run(w, 4, function() return w.rhint ~= nil end), "the way out")
    press(w)
    T.truthy(L.pick(w, part), part .. " in: " .. L.read(w))
end

T.test("whose lift: only the penthouse for sale has its own ; not a price, a name nor a size", function()
    local function home_of(name, sale, w, d) return Remote.clean({ n = 1, x = 0, y = 0, z = 50, heading = 0, w = w or 13, d = d or 10, name = name, sale = sale }) end
    T.truthy(Remote.private_lift(home_of("Ocean Drive Penthouse", "penthouse;1900000;13;10")), "the penthouse for sale")
    local n = 0
    for _, l in ipairs(require("vcl_listings").list()) do
        local own = Remote.private_lift(home_of(l.name, require("vcl_listings").sale(l), l.w, l.d))
        if own then n = n + 1 end
        T.truthy(own == (l.id == "penthouse"), l.id)
    end
    T.equal(n, 1)
    T.truthy(not Remote.private_lift(home_of("My Penthouse")), "a name is not enough")
    T.truthy(not Remote.private_lift(home_of("Tower", "tower;9000000;13;10")), "nor a price")
    T.truthy(not Remote.private_lift(home_of("Big", nil, 25, 25)), "nor a size")
end)

T.test("the lobby: few pieces, its doors clear of the lift and of each other, the leaf where the gesture wants it", function()
    local f = { x = 100, y = 50, z = -64, heading = 0.6 }
    local ax = Shell.axes(f)
    for n = 1, Lobby.MOST do
        local list, room = Lobby.pieces(f, n)
        T.truthy(#list <= (n <= 4 and 45 or 47), n .. " homes: " .. #list .. " pieces")
        T.equal(room.lamps, 2)
        local doors, floors, soft = 0, 0, false
        for _, it in ipairs(list) do
            if it.kind == "door" then doors = doors + 1 T.truthy(it.must, "a door is waited for") end
            if it.kind == "floor" then floors = floors + 1 T.truthy(it.must, "so is the floor") end
            if it.kind == "lamp" then T.truthy(it.glow[1] >= 100 and it.glow[2] == 255 and it.glow[4] < 220 and not soft, "a warm lamp, asked for before what only dresses") end
            if not it.must and it.kind ~= "lamp" then soft = true end
            if it.must then T.truthy(not soft, "what is waited for comes first") end
        end
        T.truthy(doors == 2 * n and floors > 0, "a leaf and its frame for each")
    end
    for i = 1, Lobby.MOST do
        local d = Lobby.door(f, i)
        local a, t = Shell.room(ax, d.x, d.y, d.z)
        T.truthy(math.abs(a) <= 4.01 and t >= 0 and t <= 2.81 and not (t < 0.5 and math.abs(a) < 1.5), "on a wall, not in the doorway of the lift")
        local sa, st = Shell.room(ax, d.stand[1], d.stand[2], d.stand[3])
        T.truthy(math.abs(sa) < 3.4 and st > 0.4 and st < 2.4, "he comes out on the floor")
        local e = Entry.of_leaf(d.leaf.x, d.leaf.y, d.leaf.z, d.leaf.h, 1.1, d.stand[1], d.stand[2])
        T.truthy(math.abs(Entry.delta(e.h, d.leaf.h)) < 0.001 and e.side == d.leaf.side, "as vcl_entry reads the same leaf")
        local far, line = Entry.from(d.leaf, d.stand[1], d.stand[2])
        T.truthy(far > 0.5 and far < 1.5 and math.abs(line - 0.55) < 0.01, "he stands before it")
        for k = 1, i - 1 do
            local q = Lobby.door(f, k)
            T.truthy(math.sqrt((q.x - d.x) ^ 2 + (q.y - d.y) ^ 2) > 1.9, "doors " .. k .. " and " .. i)
        end
    end
end)

T.test("the floors: one lobby for the homes of a floor, five at most, and a row for each private lift", function()
    local rows = {}
    for i = 1, 7 do rows[i] = { id = "r" .. i, name = "Flat " .. i, home = { n = i, z = 42.5 } } end
    rows[8] = { id = "r8", name = "Sea flat", home = { n = 8, z = 58.5 } }
    local out = Lobby.floors(rows, 10)
    T.equal(#out, 3)
    T.truthy(#out[1].rows == 5 and #out[2].rows == 2 and out[1].n == out[2].n and out[3].n ~= out[1].n, "5 + 2, and another floor")
    T.equal(Lobby.text(out[3]), out[3].label .. "  Lobby, Sea flat")
    T.equal(Lobby.text(out[1]), out[1].label .. "  Lobby, 5 homes")
end)

T.test("two homes on a floor: the lobby has both doors, each opens on its home, made while he walks to it", function()
    local w = L.world()
    local a, b = add(w, "Sea flat", 42.5, 230), add(w, "Garden flat", 42.5, 240)
    up(w, "Sea flat, Garden flat")
    T.truthy(lobby(w), "the lobby: " .. tail(w))
    T.truthy(w.parking.lift.want == 1 and w.parking.inside.standing and #w.parking.inside.doors == 2, "its doors open on a lobby that stands")
    T.truthy(w.remote.inside == nil and w.remote.job == nil, "never straight into the home")
    T.truthy(L.at_door(w, b) and key(w) and w.hint == "E   Enter Garden flat", "the second: " .. tostring(w.hint))
    T.truthy(w.remote.pick == b, "its home stands")
    T.truthy(L.at_door(w, a) and key(w) and w.hint == "E   Enter Sea flat", "the first: " .. tostring(w.hint))
    press(w)
    T.truthy(home(w, a), "in: " .. tail(w))
    T.truthy(run(w, 2, function() return next(w.parking.build.shells) == nil end), "the lobby is gone")
    leave_to(w, a, "Lobby")
    T.truthy(lobby(w) and w.remote.inside == nil, "out: " .. tail(w))
    local d = w.parking.inside.doors[1]
    T.truthy(math.abs(w.me.x - d.stand[1]) < 0.01 and math.abs(w.me.y - d.stand[2]) < 0.01, "before the same door")
    T.truthy(not w.fell and not w.both and w.longest < 2, "without a fall, nor long in the dark: " .. w.longest)
end)

T.test("a home with its own lift: from the cabin straight in, and its door offers the lift", function()
    local w = L.world()
    up(w, "Ocean Penthouse")
    T.truthy(run(w, 25, function() return w.remote.inside == w.home2 and w.remote.job == nil and w.parking.trip == nil end), "straight in: " .. tail(w))
    T.truthy(not L.logged(w, "ocean/PH"), "no lobby was made")
    leave_to(w, w.home2, "Lobby, Bay loft")
    T.truthy(lobby(w), "to the lobby of the other: " .. tail(w))
    T.truthy(not w.fell and not w.both, "safely")
end)

T.test("the doors open on a whole lobby only ; one that does not come: the parking, with a sentence", function()
    local w = L.world()
    w.parking:refresh()
    w.refuse = function(m) return m == Shell.DOOR.leaf end
    up(w, "Bay loft")
    run(w, 20, function()
        if w.parking.up and w.parking.up.of then T.truthy(w.parking.lift.want == 0, "shut on a lobby without its door") end
        return false
    end)
    T.truthy(run(w, 40, function() return w.parking.trip == nil and w.parking.at == "level" end), "somewhere: " .. tail(w))
    T.truthy(w.parking.inside == w.parking.mine[1] and w.parking.inside.standing and #w.notes >= 1 and not w.fell, "the parking")
end)

T.test("out of his home, the lobby does not come: he stays at home, and the street is there", function()
    local w = L.world()
    up(w, "Bay loft")
    T.truthy(lobby(w) and L.at_door(w, w.home) and key(w), "at his door")
    press(w)
    T.truthy(home(w, w.home), "home")
    run(w, 2)
    w.refuse = function(m) return m == Shell.DOOR.leaf end
    leave_to(w, w.home, "Lobby")
    T.truthy(run(w, 15, function() return w.parking.trip == nil end) and w.remote.inside == w.home and #w.notes == 1, "still at home, told: " .. tail(w))
    run(w, 3)
    leave_to(w, w.home, "Street")
    T.truthy(run(w, 10, function() return w.remote.inside == nil and w.remote.job == nil end) and w.me.z == 11, "in the street")
end)

T.test("the home behind the door does not come: he waits in the lobby, and the lift still takes him away", function()
    local w = L.world()
    w.refuse = function(m) return m == "prefab_am_wall_partition_02a" end
    up(w, "Bay loft")
    T.truthy(lobby(w) and L.at_door(w, w.home), "at his door")
    run(w, 5)
    T.truthy(w.hint == "Preparing Bay loft...", "told: " .. tostring(w.hint))
    press(w)
    T.truthy(w.remote.job == nil and w.parking.trip == nil, "no key on a home that is not whole")
    local x, y, z, h = Lift.stand(w.parking.inside.cabin)
    w.me = { x = x, y = y, z = z, h = h }
    run(w, 0.1)
    press(w)
    T.truthy(L.pick(w, "Street"), "the street")
    T.truthy(run(w, 12, function() return w.parking.inside == nil and w.parking.trip == nil end) and w.me.z == 11 and not w.fell, "out")
end)

T.test("a home that is let has its door in the lobby, and it stays shut", function()
    local w = L.world()
    local a, b = add(w, "Sea flat", 42.5, 230), add(w, "Garden flat", 42.5, 240)
    for _, r in ipairs(w.rows) do if r.id == b then r.may, r.evict, r.note = false, true, "Rented out" end end
    up(w, "Sea flat, Garden flat")
    T.truthy(lobby(w) and L.at_door(w, b), "at its door")
    run(w, 1)
    T.truthy(w.hint == "Rented out", tostring(w.hint))
    press(w)
    run(w, 1)
    T.truthy(w.remote.job == nil and w.remote.inside == nil and w.remote.pick == a, "shut ; the other home stands")
end)

T.test("a save, a restart, a stop of the script or a missing floor in the lobby: the foot of the building", function()
    local w = L.world()
    up(w, "Bay loft")
    T.truthy(lobby(w), "there")
    local at = { w.me.x, w.me.y, w.me.z }
    -- The script stops.
    w.parking:release()
    T.truthy(w.me.x == 212 and w.me.z == 11 and next(w.parking.build.shells) == nil, "stopped: in the street")
    -- Saved there, and loaded.
    w = L.world()
    w.me = { x = at[1], y = at[2], z = at[3], h = 0 }
    T.truthy(run(w, 3, function() return w.me.z == 11 and w.parking.trip == nil end) and w.me.x == 212, "loaded: in the street, " .. w.me.z)
    -- Another save is loaded while he is there: nothing moves him, nothing is left.
    w = L.world()
    up(w, "Bay loft")
    T.truthy(lobby(w), "there")
    w.parking:abandon()
    T.truthy(w.parking.inside == nil and w.parking.trip == nil and w.parking.door == nil and w.curtain == 0, "given up")
    -- The floor goes.
    w = L.world()
    up(w, "Bay loft")
    T.truthy(lobby(w), "there")
    w.refuse = function() return true end
    local ray = w.port.ray
    w.port.ray = function(ax, ay, az, ...) if az < 0 then return nil end return ray(ax, ay, az, ...) end
    T.truthy(run(w, 12, function() return w.parking.inside == nil and w.parking.trip == nil end) and w.me.z == 11, "no floor: in the street, " .. w.me.z)
end)

T.test("dead in the lobby, or taken elsewhere by a mission: the game has him, the lobby goes", function()
    local w = L.world()
    up(w, "Bay loft")
    T.truthy(lobby(w), "there")
    w.dead = true
    local moves = #w.moves
    run(w, 2)
    T.truthy(#w.moves == moves and w.parking.trip == nil, "nothing moves a dead man")
    w.dead, w.me = false, { x = 700, y = 300, z = 11, h = 0 }
    T.truthy(run(w, 3, function() return w.parking.inside == nil and next(w.parking.build.shells) == nil end) and #w.moves == moves and not w.held, "gone with him")
    T.truthy(w.parking:only() == nil, "the homes are free again")
end)

T.test("he goes in by the gesture at the leaf of the lobby ; when it cannot be, by the fade", function()
    for _, good in ipairs({ true, false }) do
        local w = L.world()
        local seen = nil
        w.list[1].finish = require("vcl_finishes").clean(Remote.NEW)
        w.remote.o.entry = {
            tick = function() end, cancel = function() end, look = function() end, able = function() return true end,
            style = function() return { model = Entry.LEAF, side = 1 } end, street = function() error("the street door is not asked for") end,
            start = function(_, kind, from, to) seen = { kind = kind, from = from, to = to, n = 0 } return good, "too far" end,
            step = function()
                seen.n = seen.n + 1
                if seen.n == 20 then w.travel.move(Shell.arrival(Remote.shell_frame(w.list[1]))) return "cut" end
                return seen.n > 40 and "done" or nil
            end }
        up(w, "Bay loft")
        T.truthy(lobby(w) and L.at_door(w, w.home) and key(w), "at his door: " .. tail(w))
        local leaf = w.parking.inside.doors[1].leaf
        w.longest = 0
        press(w)
        T.truthy(home(w, w.home), "home: " .. tail(w))
        T.truthy(seen and seen.kind == "in" and seen.from == leaf, "from the leaf he stands at")
        T.truthy(w.remote.streets[w.home] == nil, "his street door is still his street door")
        T.truthy(good == (w.longest < 0.1), "without the dark when the gesture plays: " .. w.longest)
        T.truthy(run(w, 1, function() return next(w.parking.build.shells) == nil end) and not w.fell, "the lobby goes")
    end
end)

-- The store of the game: 270 objects of ours in all. A home counts as the listing it stands for: the pieces of its room, its furniture,
-- its partitions (vcl_architect puts them, as objects of their own).
local function weigh(id)
    local Listings, Architect = require("vcl_listings"), require("vcl_architect")
    local h, packed = Listings.get(id), Listings.packed(id)
    local walls = require("vcl_project").walls(require("vcl_pack").open({ packed = 1, walls = packed.walls, doors = packed.doors }))
    T.wait(1)
    local items, things, n = Listings.pieces(packed), {}, 0
    for i, t in ipairs(items) do things[i] = { t.x, t.y, t.model, math.deg(t.h) } end
    local list = Shell.plan({ x = 0, y = 0, z = -64, heading = 0 }, h.w, h.d, { finish = require("vcl_finishes").clean(packed.finish), walls = walls, things = things })
    T.wait(1)
    for _, q in ipairs(walls or {}) do n = n + #Architect.expand(q, { w = h.w, d = h.d }) end
    return #list, #items, n
end
T.test("the store of the game: a furnished home beside the cabin of its lift, under 270", function()
    for _, h in ipairs(require("vcl_listings").list()) do
        local room, furniture, partitions = weigh(h.id)
        T.truthy(room + furniture + partitions + 5 < 270, h.id .. ": " .. room .. " + " .. furniture .. " + " .. partitions .. " + 5")
    end
end)

T.test("the store of the game, on the way: from the penthouse to a full lobby, from door to door, in and out", function()
    local w = L.world()
    local ids = {}
    for i = 1, 5 do ids[i] = add(w, "Flat " .. i, 42.5, 230 + 5 * i) end
    local real, furn, most, at = {}, {}, 0, ""
    local tower = { weigh("tower") }
    for _, id in ipairs(ids) do real[id] = tower end
    real[w.home2] = { weigh("penthouse") }
    -- Furniture and partitions come at 40 a second each, and go within the half second of the look at what is near
    -- (vcl_furniture_runtime) ; what the furniture is told to leave free goes at once.
    local tick = w.tick
    function w.tick(dt)
        tick(dt)
        local n, text = 0, ""
        for id, s in pairs(w.parking.build.shells) do n = n + #s.objs text = text .. id .. " " .. #s.objs .. ", " end
        for id, q in pairs(real) do
            local s, f = w.remote.shells[id], furn[id] or { n = 0, walls = 0, late = 0 }
            furn[id] = f
            if s and #s.objs > 0 and w.remote:standing(id) then
                f.n, f.walls, f.late = math.min(q[2], f.n + 40 * dt), math.min(q[3], f.walls + 40 * dt), 0.6
                -- (as the real ones: a room of 6.4 x 4.8 m counts here for the one of the listing)
                local spare = Lobby.spare and Lobby.spare(w.parking, id, q[3] + q[1] - #s.list)
                if spare then f.n = math.min(f.n, spare) end
            else
                f.late = f.late - dt
                if f.late <= 0 then f.n, f.walls = 0, 0 end
            end
            local k = (s and #s.objs / #s.list * q[1] or 0) + f.n + f.walls
            if k > 0 then n, text = n + k, text .. id .. " " .. math.floor(k) .. ", " end
        end
        if n > most then most, at = n, text end
    end
    up(w, "Ocean Penthouse")
    T.truthy(run(w, 25, function() return w.remote.inside == w.home2 and w.remote.job == nil and w.parking.trip == nil end), "in: " .. tail(w))
    run(w, 4)
    leave_to(w, w.home2, "5 homes")
    T.truthy(lobby(w) and #w.parking.inside.doors == 5, "a full lobby: " .. tail(w))
    for _, id in ipairs({ ids[1], ids[5], ids[2] }) do
        T.truthy(L.at_door(w, id) and key(w), "door of " .. id .. ": " .. tail(w))
        run(w, 4)
    end
    press(w)
    T.truthy(home(w, ids[2]), "in: " .. tail(w))
    run(w, 4)
    T.equal(furn[ids[2]].n, tower[2], "at home, all of his furniture")
    leave_to(w, ids[2], "Lobby")
    T.truthy(lobby(w), "out again: " .. tail(w))
    T.truthy(most > 250 and most < 270, "at most " .. most .. ": " .. at)
end)
