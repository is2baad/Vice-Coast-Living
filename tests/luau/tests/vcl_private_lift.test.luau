-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The private lift a player places in VCL Studio and buys: where it may be, the bill (never twice, never for nothing), and the ride.
local T = require("vise_test")
local Core = require("vcl_core")
local L = require("vcl_parking_world")
local Link = require("vcl_studio_link")
local Own = require("vcl_private_lift")
local Pack = require("vcl_pack")
local Pay = require("vcl_pay")
local Project = require("vcl_project")
local Remote = require("vcl_remote")
local Shell = require("vcl_shell")

-- The same cases as tests/studio/private-lift.test.js: the two sides must answer alike. { place, w, d, windows, walls, answer }
local CASES = {
    { "b0.00", 8, 7, "", {}, nil }, { "b-2.75", 8, 7, "", {}, nil }, { "b-2.76", 8, 7, "", {}, "end" }, { "l1.25", 8, 7, "", {}, nil },
    { "l1.24", 8, 7, "", {}, "end" }, { "f0.00", 8, 7, "", {}, "door" }, { "f1.70", 8, 7, "", {}, "door" }, { "f1.75", 8, 7, "", {}, nil },
    { "l1.25", 3.5, 7, "", {}, "door" }, { "b0.00", 8, 7, "b0.00wc", {}, "window" }, { "b-2.20", 8, 7, "b0.00wc", {}, "window" },
    { "b-2.25", 8, 7, "b0.00wc", {}, nil }, { "b0.00", 8, 7, "l3.50wc", {}, nil }, { "b0.00", 8, 7, "", { { 0, 4, 0, 7 } }, "partition" },
    { "b0.00", 8, 7, "", { { -4, 5.7, 4, 5.7 } }, nil }, { "b0.00", 8, 7, "", { { -4, 5.9, 4, 5.9 } }, "partition" },
    { "r3.00", 8, 7, "", { { 3, 0, 3, 7 } }, "partition" }, { "r3.00", 8, 7, "", { { 2, 4, 4, 5 } }, nil }, { "r3.00", 8, 7, "", { { 2, 3.9, 4, 3.4 } }, "partition" },
    { "b0.00", 2.4, 7, "", {}, "end" },
}
T.test("where it may be: on a wall, off the corners, the doors, the windows and the partitions, 1.2 m free before it", function()
    for i, c in ipairs(CASES) do
        local walls = {}
        for k, q in ipairs(c[5]) do walls[k] = { x1 = q[1], y1 = q[2], x2 = q[3], y2 = q[4] } end
        T.equal(Own.problem(Own.parse(c[1]), c[2], c[3], c[4], walls), c[6], "case " .. i .. " " .. c[1])
    end
    for _, bad in ipairs({ "", "x1.00", "b1", "b1.0", "b1.00w", "b100.00", "b1.00;b2.00", 3, false }) do T.equal(Own.parse(bad), nil) end
    T.equal(Own.text(Own.parse("b-0.00")), "b0.00")
end)

T.test("furniture: what stands before it is in the way ; a rug, or a lamp under the ceiling, is not", function()
    local defs = { sofa = { bb_min = { -1, -0.4, 0 }, bb_max = { 1, 0.4, 0.9 } }, rug = { bb_min = { -1, -1, 0 }, bb_max = { 1, 1, 0.02 } }, lamp = { bb_min = { -0.2, -0.2, -0.3 }, bb_max = { 0.2, 0.2, 0 } } }
    local frame = { x = 50, y = -20, z = 5, heading = 1.1 }
    local function at(model, a, t, up, turn)
        local x, y, z = Shell.world(Shell.axes(frame), a, t, up)
        return Own.boxes({ { model = model, x = x, y = y, z = z, h = frame.heading + (turn or 0) } }, function(m) return defs[m] end, frame)
    end
    local p = Own.parse("b0.00")
    T.equal(Own.problem(p, 8, 7, "", {}, at("sofa", 0, 6.3, 0)), "furniture")
    T.equal(Own.problem(p, 8, 7, "", {}, at("sofa", 0, 5.3, 0)), nil)
    T.equal(Own.problem(p, 8, 7, "", {}, at("sofa", 0, 5.3, 0, math.pi / 2)), "furniture")
    T.equal(Own.problem(p, 8, 7, "", {}, at("rug", 0, 6.3, 0)), nil)
    T.equal(Own.problem(p, 8, 7, "", {}, at("lamp", 0, 6.3, 2.75)), nil)
    T.equal(#at("unknown", 0, 6.3, 0), 0)
end)

T.test("its doorway: on its wall, he stands in the room with his back to it, and what is drawn stands just before the wall", function()
    local frame = { x = 50, y = -20, z = 5, heading = 1.1 }
    for _, c in ipairs({ { "f2.50", 2.5, 1 }, { "b-1.00", -1, 6 }, { "l3.00", -3, 3 }, { "r4.00", 3, 4 } }) do
        local f = Own.frame(frame, 8, 7, Own.parse(c[1]))
        local x, y, z, h = Own.stand(f)
        local a, t, up = Shell.room(Shell.axes(frame), x, y, z)
        T.truthy(math.abs(a - c[2]) < 0.001 and math.abs(t - c[3]) < 0.001 and math.abs(up - Shell.STAND) < 0.001, c[1])
        T.truthy(Shell.inside(frame, 8, 7, x - math.sin(h), y + math.cos(h), z), "he looks into the room")
        T.truthy(Own.before(f, x, y, z, h + math.pi) ~= nil and Own.before(f, x, y, z, h) == nil, "the key when he turns round")
        local it = Own.piece(f)
        T.truthy(Shell.inside(frame, 8, 7, it.x, it.y, it.z + 1) and it.kind == "door", "drawn on the side of the room")
        local lx, ly = it.x - math.sin(it.heading) * 0.15, it.y + math.cos(it.heading) * 0.15
        T.truthy(Shell.inside(frame, 8, 7, lx, ly, it.z + 1), "its leaves too")
    end
    T.equal(Own.piece(Own.frame(frame, 8, 7, Own.parse("b0.00")), function() return false end), nil)
end)

-- A save, a bank, one home of 8 x 7.
local function world(money)
    local w = { money = money or 5000000, gen = 0, asked = 0, saves = true, logs = {}, homes = {}, lift = true, walls = {}, boxes = {}, changed = 0 }
    w.h = Remote.create(w.homes, { x = 0, y = 0, z = 60, heading = 0 }, { w = 8, d = 7, name = "Sea flat" })
    w.id = Remote.id(w.h)
    w.bank = { balance = function() return w.money end, room = function() return 1e9 end,
        debit = function(n)
            w.asked += 1
            if w.answer then return w.answer end
            if w.money < n then return 0 end
            w.money -= n
            w.stopped = w.crash                          -- the game stops here: nothing more reaches the disk
            return n
        end, credit = function(n) w.money += n return n end }
    function w.start()
        w.stopped = nil
        w.core = Core.new({ catalog = { Remote.definition(w.h) }, bank = w.bank, log = function() end,
            store = { load = function() return w.gen, w.text, nil end, save = function(_, t) if not w.saves then return false end if not w.stopped then w.text = t end return true end } })
        w.core:sync()
        w.pay = Pay.new({ core = w.core, log = function() end })
        w.own = Own.new({ core = w.core, pay = function() return w.pay end, home = function(id) return id == w.id and w.h or nil end, walls = function() return w.walls end,
            boxes = function() return w.boxes end, lift = function() return w.lift end, changed = function() w.changed += 1 end, log = function(s) table.insert(w.logs, s) end })
        w.own:tick()
        w.pay:tick()
        w.own:tick()
    end
    w.start()
    T.truthy(w.core:buy(w.id))
    for _ = 1, 4 do w.core:sync() end
    w.money, w.asked = money or 5000000, 0
    return w
end

T.test("bought once, at the one price ; then it moves for nothing, and is still there after a load", function()
    local w = world()
    T.equal(Own.PRICE, 1500000)
    T.equal(w.own:plan(w.id, "b-2.00"), "wanted")
    T.truthy(w.own:place(w.id) == nil and w.money == 5000000, "nothing yet, nothing paid")
    local text, wanted = w.own:shown(w.id)
    T.truthy(text == "b-2.00" and wanted)
    T.truthy(w.own:buy(w.id))
    T.truthy(w.money == 3500000 and w.asked == 1 and w.changed == 1)
    T.equal(Own.text(w.own:place(w.id)), "b-2.00")
    T.equal(w.own:buy(w.id), false)
    T.equal(w.own:plan(w.id, "b-2.00"), nil)
    T.equal(w.own:plan(w.id, "l3.00"), "placed")
    T.equal(w.own:plan(w.id, nil), nil)                 -- an older plan says nothing: what is bought stays
    T.truthy(w.money == 3500000 and w.asked == 1)
    w.start()
    T.equal(Own.text(w.own:place(w.id)), "l3.00")
end)

T.test("refused: no money, no save, no lift, something in the way ; nothing is paid and the home keeps the lobby", function()
    local w = world(1499999)
    T.equal(w.own:plan(w.id, "b-2.00"), "wanted")
    local ok, why = w.own:buy(w.id)
    T.truthy(ok == false and why == "Not enough money on BuckMe." and w.money == 1499999 and w.own:place(w.id) == nil)
    w.money = 2000000
    w.saves = false
    ok, why = w.own:buy(w.id)
    T.truthy(ok == false and w.money == 2000000 and w.asked == 0, tostring(why))
    w.saves = true
    for _ = 1, 100 do w.core:sync(1) end
    w.walls = { { x1 = -2, y1 = 5, x2 = -2, y2 = 7 } }
    ok, why = w.own:buy(w.id)
    T.truthy(ok == false and why == "A partition is in the way of the Private Lift. Nothing was paid." and w.asked == 0)
    w.walls, w.lift = {}, false
    ok, why = w.own:buy(w.id)
    T.truthy(ok == false and string.find(why, "no lift", 1, true) and w.money == 2000000)
    local how, said = w.own:plan(w.id, "b1.00")
    T.truthy(how == nil and said ~= nil)
    w.lift, w.own.o.full = true, function() return "This home is full: 143 pieces. Remove something first." end
    ok, why = w.own:buy(w.id)
    T.truthy(ok == false and why == "This home is full: 143 pieces. Remove something first. Nothing was paid." and w.asked == 0 and w.money == 2000000)
    w.own.o.full, w.answer = nil, -1
    ok = w.own:buy(w.id)
    T.truthy(ok == false and w.own:place(w.id) == nil)
    w.answer = nil
    T.truthy(w.own:buy(w.id) and w.money == 500000, "and he may try again")
    T.equal(w.own:plan("remote.9", "b1.00"), nil)
end)

T.test("the game stops in the middle of the payment: the next load knows whether it was paid, and never asks twice", function()
    for _, taken in ipairs({ true, false }) do
        local w = world()
        w.own:plan(w.id, "b-2.00")
        w.crash = true
        w.own:buy(w.id)
        w.crash = nil
        if not taken then w.money = 5000000 end         -- it had stopped just before the bank
        w.start()
        T.equal(w.own:place(w.id) ~= nil, taken)
        T.equal(w.asked, 1)
        local _, wanted = w.own:shown(w.id)
        T.equal(wanted, not taken)
    end
    -- The balance says nothing: the player answers, then it is settled.
    local w = world()
    w.own:plan(w.id, "b-2.00")
    w.crash = true
    w.own:buy(w.id)
    w.crash, w.money = nil, 3400000
    w.start()
    T.truthy(w.pay:to_verify() ~= nil and w.own:place(w.id) == nil)
    T.truthy(w.pay:resolve(true))
    w.own:tick()
    T.truthy(w.own:place(w.id) ~= nil and w.asked == 1)
end)

T.test("a room that changes: the lift waits, still his, and moves for nothing", function()
    local w = world()
    w.own:plan(w.id, "b-2.00")
    w.own:buy(w.id)
    w.h.finish = { windows = "b-2.00wc" }
    T.truthy(w.own:place(w.id) == nil and w.own:has(w.id) and w.own:price(w.id) == 0)
    w.h.finish = nil
    T.truthy(w.own:place(w.id) ~= nil)
    w.h.w = 5
    T.equal(w.own:place(w.id), nil)
    T.equal(w.own:plan(w.id, "b0.00"), "placed")
    T.truthy(w.own:place(w.id) ~= nil and w.asked == 1)
end)

T.test("the home sold with its lift: another place for it costs nothing", function()
    local w = world()
    w.h.sale = "penthouse;1900000;8;7"
    T.equal(w.own:price(w.id), 0)
    T.equal(w.own:plan(w.id, "l3.00"), "placed")
    T.truthy(w.own:place(w.id) ~= nil and w.asked == 0)
end)

T.test("the plan of a home carries it, packed or not ; an old plan says nothing, a bad one is left out", function()
    local interiors = { list = function() return {} end, set_items = function() return 0, 0 end }
    local frame = { x = 0, y = 0, z = 0, heading = 0 }
    local p = Project.build({ id = "a", frame = frame, items = {}, lift = "b-2.00" })
    T.equal(Project.lift(Pack.open(Pack.close(p))), "b-2.00")
    T.truthy(Project.check(p))
    T.equal(Project.build({ id = "a", frame = frame, items = {} }).lift, nil)
    T.equal(Project.build({ id = "a", frame = frame, items = {}, lift = "nonsense" }).lift, nil)
    for _, mode in ipairs({ "replace", "add" }) do
        local box, told = { inbox = { a = Pack.open(Pack.close(p)) } }, {}
        local res = Link.import({ exchange = { read = function() return box end, write = function() return true end }, interiors = interiors, id = "a", frame = frame, mode = mode,
            lift = function(text) table.insert(told, text) return "wanted" end })
        T.truthy(res ~= nil, mode)
        T.equal(told[1], mode == "replace" and "b-2.00" or nil)
        T.equal(res.lift, mode == "replace" and "wanted" or nil)
    end
end)

-- The ride --------------------------------------------------------------------------------------------------------------
local function run(w, seconds, stop)
    for k = 1, math.floor(seconds / 0.05 + 0.5) do
        if k % 4 == 0 then T.wait(1) end
        w.tick(0.05)
        if stop and stop() then return true end
    end
    return stop == nil
end
local function press(w) w.press = true w.tick(0.05) end

T.test("placed: the cabin opens there, the key calls it there, and the front door is the way to the street", function()
    local at = Own.parse("l2.40")
    local h = nil
    local lift = { place = function(_, id) return id == "remote.1" and at or nil end }
    function lift.frame_of(_, id) return id == "remote.1" and Own.frame(Remote.shell_frame(h), h.w, h.d, at) or nil end
    local w = L.world({ lift = lift })
    h = w.list[1]
    w.me = { x = 212, y = 100, z = 11, h = 0 }
    run(w, 0.3)
    press(w)
    T.truthy(run(w, 8, function() return w.asked ~= nil end), "the panel")
    T.truthy(string.find(L.read(w), "%d  Bay loft / G  Street"), "its floor is the home, no lobby: " .. L.read(w))
    L.pick(w, "Bay loft")
    T.truthy(run(w, 25, function() return w.remote.inside == w.home and w.remote.job == nil and w.parking.trip == nil end), "in: " .. table.concat(w.logs, " ; ", math.max(1, #w.logs - 5)))
    local x, y = Own.stand(lift:frame_of(w.home))
    T.truthy(math.abs(w.me.x - x) < 0.01 and math.abs(w.me.y - y) < 0.01, "at the place he chose")
    local n = 0
    for _, ob in ipairs(w.remote.shells[w.home].objs) do if ob.it.model == Own.DOORS[1] then n = n + 1 end end
    T.equal(n, 1)
    -- He turns round: the key, and the panel.
    run(w, 1)
    T.equal(w.rhint, nil)
    w.me.h = w.me.h + math.pi
    T.truthy(run(w, 2, function() return w.rhint == "E   Call the lift" end), "the key: " .. tostring(w.rhint))
    press(w)
    T.truthy(w.asked and w.asked.title == "LIFT" and string.find(L.read(w), "You are here", 1, true), L.read(w))
    L.pick(w, "Parking")
    T.truthy(run(w, 25, function() return w.parking.at == "level" and w.parking.trip == nil end) and w.remote.inside == nil, "down: " .. table.concat(w.logs, " ; ", math.max(1, #w.logs - 5)))
    T.truthy(not w.fell and not w.both, "safely")
    -- Its front door asks nothing: the street.
    w = L.world({ lift = lift })
    h = w.list[1]
    w.me = { x = h.x, y = h.y, z = h.z, h = h.heading }
    run(w, 3)
    press(w)
    T.truthy(run(w, 20, function() return w.remote.inside == w.home and w.remote.job == nil end), "in by the street")
    local dx, dy = Shell.world(Shell.axes(Remote.shell_frame(h)), 0, 0.6, 0)
    w.me = { x = dx, y = dy, z = Remote.floor(h) + 1, h = h.heading + math.pi }
    T.truthy(run(w, 4, function() return w.rhint ~= nil end) and string.find(w.rhint, "Leave", 1, true), "his front door")
    press(w)
    T.truthy(w.asked == nil and run(w, 10, function() return w.remote.inside == nil and w.remote.job == nil end) and w.me.z == 11, "in the street")
end)

T.test("placed while he is at home: the room is made again with it ; a game without its doors keeps the key", function()
    local at = nil
    local lift = { place = function(_, id) return id == "remote.1" and at or nil end }
    local w = nil
    function lift.frame_of(_, id) return at and id == "remote.1" and Own.frame(Remote.shell_frame(w.list[1]), 6.4, 4.8, at) or nil end
    local unknown = {}
    for _, m in ipairs(Own.DOORS) do unknown[m] = true end
    w = L.world({ lift = lift, unknown = unknown })
    local h = w.list[1]
    w.me = { x = h.x, y = h.y, z = h.z, h = h.heading }
    run(w, 3)
    press(w)
    T.truthy(run(w, 20, function() return w.remote.inside == w.home and w.remote.job == nil end), "in")
    at = Own.parse("l2.40")
    run(w, 0.5)
    T.truthy(run(w, 20, function() return w.remote.job == nil and w.remote:_whole(w.home) end) and w.remote.inside == w.home and not w.fell, "made again, whole")
    local x, y, z, hd = Own.stand(lift:frame_of(w.home))
    w.me = { x = x, y = y, z = z, h = hd + math.pi }
    T.truthy(run(w, 2, function() return w.rhint == "E   Call the lift" end), "the key")
end)

T.test("on the wall of the front door: the nearer of the two has the key, the lift before the lift, the door before the door", function()
    local at, h = Own.parse("f-1.80"), nil
    local lift = { place = function(_, id) return id == "remote.1" and at or nil end }
    function lift.frame_of(_, id) return id == "remote.1" and Own.frame(Remote.shell_frame(h), h.w, h.d, at) or nil end
    local w = L.world({ lift = lift })
    h = w.list[1]
    w.me = { x = h.x, y = h.y, z = h.z, h = h.heading }
    run(w, 3)
    press(w)
    T.truthy(run(w, 20, function() return w.remote.inside == w.home and w.remote.job == nil end), "in")
    w.remote._kept = function() return true end          -- (a table keeps him off the door: "Leave" is offered from further)
    local axes = Shell.axes(Remote.shell_frame(h))
    local x, y = Shell.world(axes, -1.8, 1.3, 0)
    w.me = { x = x, y = y, z = Remote.floor(h) + 1, h = h.heading + math.pi }
    run(w, 3)
    T.equal(w.rhint, "E   Call the lift")
    x, y = Shell.world(axes, 0, 1.6, 0)
    w.me = { x = x, y = y, z = Remote.floor(h) + 1, h = h.heading + math.pi }
    T.truthy(run(w, 3, function() return string.find(tostring(w.rhint), "Leave", 1, true) ~= nil end), "the door: " .. tostring(w.rhint))
end)
