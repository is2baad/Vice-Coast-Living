-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- What the review before the first release found: homes kept by the save that owns them, a save block that is nearly
-- full, the real bank, a settings file VISE cannot write, and a story started again. Bank and save are simulated here.
local T = require("vise_test")
local Core = require("vcl_core")
local Remote = require("vcl_remote")
local Rentals = require("vcl_rentals")
local Ports = require("vcl_ports")
local Menu = require("vcl_menu")

local function world(money, payload)
    local w = { money = money, cap = 2 ^ 40, gen = 1, payload = payload, moves = 0, logs = {} }
    w.bank = { balance = function() return w.shown or w.money end, room = function() return w.cap - w.money end,
        debit = function(n) if w.money < n then return 0 end w.money -= n w.moves += 1 return n end,
        credit = function(n) w.money += n w.moves += 1 return n end }
    w.store = { load = function() return w.gen, w.payload, nil end, save = function(_, t) w.payload = t return true end }
    return w
end
local function core(w, catalog)
    return Core.new({ catalog = catalog, store = w.store, bank = w.bank, log = function(t) w.logs[#w.logs + 1] = t end })
end
local VILLA = { { id = "villa", name = "Villa", price = 500000, entry = { x = 0, y = 0, z = 0 } } }

-- The save block ------------------------------------------------------------------------------------------------------
T.test("homes and leases until the save is full: the last home still has its record, every rent and every sale goes through", function()
    local list, cat = {}, {}
    for i = 1, Remote.MAX do
        local h = Remote.create(list, { x = -1722.48 + i * 100, y = -1182.10, z = 26.36, heading = 5.938 },
            { w = 12, d = 8, site = "vice_beach_block_" .. i, finish = Remote.NEW })
        Remote.rename(list, h.n, "Apartment " .. i)
        cat[i] = Remote.definition(h)
    end
    local w = world(1e9)
    local c = core(w, cat)
    c.record_of = function(id) return #Remote.pack(Remote.find(list, Remote.number(id))) + #id + #Remote.KEEP_KEY + 5 end
    c:sync()
    local r = Rentals.new({ core = c, random = function() return 0 end })
    r:tick(0)
    local let, refused = 0, nil
    for i, h in ipairs(list) do
        local id = Remote.id(h)
        c:buy(id)
        for _ = 1, 4 do c:sync() end
        if not c.result.ok then refused = c.result.code break end
        T.equal(c:set_data(id, Remote.KEEP_KEY, Remote.pack(h)), true)      -- what was paid can always come back
        if r:offer(id) then let += 1 end
        T.wait(0)
    end
    T.equal(refused, "save_full")
    T.equal(Menu.message(c.result, "x"), "Your save cannot hold one more home. Nothing was taken. Sell a home or end a lease first.")
    T.truthy(let >= 10, "leases: " .. let)
    local before = w.moves
    for i = 1, 700 do                                                       -- people move in, then pay
        r:tick(10) c:sync()
        if i % 4 == 0 then T.wait(0) end
    end
    T.truthy(w.moves - before >= let, "rents: " .. (w.moves - before))
    for _, id in ipairs(c:owned()) do
        local l = r:status(id)
        T.truthy(not l or l.owed == 0, "nothing waits: " .. id)
        T.wait(0)
    end
    T.truthy(#w.payload <= Core.LIMIT)
    local held = nil
    for _, id in ipairs(c:owned()) do
        if r:status(id) then
            T.equal((r:stop(id)), true)
            held = id
            break
        end
    end
    c:sell(held)
    for _ = 1, 4 do c:sync() end
    T.equal(c.result.ok, true) T.equal(c:owns(held), false)
end)

T.test("the room kept free is for the payments: other data stops before it, a journal may use it, less is always taken", function()
    local w = world(1e7)
    local c = core(w, VILLA)
    c:sync() c:buy("villa")
    for _ = 1, 4 do c:sync() end
    T.equal(c:set_data("villa", "small", "123456"), true)
    local i = 0
    while c:set_data("villa", "k" .. i, string.rep("v", 150)) do i += 1 T.wait(0) end
    while c:set_data("villa", "l" .. i, "v") do i += 1 T.wait(0) end
    local _, left = Core.room(c.state)
    T.truthy(left >= Core.SPARE and left < Core.SPARE + 14, "left: " .. left)
    T.equal(select(2, c:set_data("villa", "small", "123456" .. string.rep("7", 20))), "too_large")
    T.equal(c:set_data("villa", "small", "123456" .. string.rep("7", 20), true), true)
    T.equal(c:set_data("villa", "small", "1"), true)
    T.equal(c:set_data("villa", "k0", nil), true)
    c:sell("villa")
    for _ = 1, 4 do c:sync() end
    T.equal(c.result.ok, true)
end)

-- An operation cut by a stop --------------------------------------------------------------------------------------------
T.test("an interrupted purchase is judged by the balance of the save just loaded, not by that of the game before", function()
    local w = world(3000000, "VCL|1|3\nX|villa|500000|1000000")     -- cut before the debit: nothing was taken
    w.shown = 200000                                                -- the poorer game that was open before
    local c = core(w, VILLA)
    for _ = 1, 100 do c:sync(0.05) end
    T.equal(c:owns("villa"), false) T.truthy(c.state.pending ~= nil, "still waiting")
    w.shown = nil
    for _ = 1, math.ceil(Core.SETTLE / 0.05) + 5 do c:sync(0.05) end
    T.equal(c:owns("villa"), false) T.equal(c.state.pending, nil) T.equal(w.moves, 0)
    -- one that was paid is still found
    w = world(500000, "VCL|1|3\nX|villa|500000|1000000")
    c = core(w, VILLA)
    for _ = 1, 50 do c:sync(30) end                                 -- a long frame counts for half a second at most
    T.equal(c:owns("villa"), true) T.equal(w.moves, 0)
    w = world(500000, "VCL|1|3\nX|villa|500000|1000000")
    c = core(w, VILLA)
    for _ = 1, 10 do c:sync(30) end
    T.equal(c:owns("villa"), false)
end)

-- The homes a save owns ---------------------------------------------------------------------------------------------------
T.test("the list is full of homes made meanwhile: those of this save come back all the same, and are read back", function()
    local list = {}
    local mine = Remote.create(list, { x = -900, y = 0, z = 10, heading = 0 })
    local text = Remote.pack(mine)
    Remote.remove(list, 1)
    for i = 1, Remote.MAX do T.truthy(Remote.create(list, { x = i * 100, y = 0, z = 10, heading = 0 })) end
    T.equal(select(2, Remote.create(list, { x = 0, y = 900, z = 10, heading = 0 })), "full")
    local out = Remote.reconcile(list, { [1] = text })
    T.equal(#out, 1) T.equal(out[1].how, "restored")
    local back, dropped = Remote.read(Remote.write(list))
    T.equal(#back, Remote.MAX + 1) T.equal(#dropped, 0) T.truthy(Remote.find(back, 1))
    T.equal(select(2, Remote.create(back, { x = 0, y = 900, z = 10, heading = 0 })), "full")
end)

T.test("as many homes as can be read back, with all they can have, are taken by VISE's storage", function()
    local list = {}
    for i = 1, Remote.HOLD do
        list[i] = Remote.clean({ n = i, x = i * 100.25, y = -1182.13, z = 26.36, heading = 5.9381, w = 12, d = 8, slot = 0, floor = -60.5, unseen = true,
            name = "A name of twenty eight signs", door = "40e6500e46dcabe2", site = "a_building_with_a_rather_long_name", finish = Remote.NEW, sale = "some_long_listing_name;1250000;12;8" })
    end
    T.equal(#Remote.read(Remote.write(list)), Remote.HOLD)
    T.equal(vise.storage.set("release_safety", Remote.write(list)), true)
    vise.storage.set("release_safety", nil)
end)

T.test("a home that comes back from the save alone is opened once more at its door; one that did not move is not", function()
    local list = {}
    local spot = { x = 50, y = 60, z = 20, heading = 1 }
    local a = Remote.create(list, spot, { site = "tower", unseen = true })
    local text = Remote.pack(a)
    Remote.remove(list, a.n)
    Remote.reconcile(list, { [a.n] = text })
    local h = Remote.find(list, a.n)
    T.equal(h.unseen, true)
    T.equal(select(2, Remote.adopt(list, h.n, { x = 51, y = 61, z = 20, heading = 0 })), "moved")
    -- visited in another save, which moved its door: this save still has the point of the files
    T.equal(h.unseen, nil)
    T.equal(Remote.reconcile(list, { [a.n] = text })[1].how, "replaced")
    T.equal(Remote.find(list, a.n).x, 50) T.equal(Remote.find(list, a.n).unseen, true)
    -- the same door, another name: whether it was opened does not change
    Remote.find(list, a.n).unseen, Remote.find(list, a.n).name = nil, "Other"
    T.equal(Remote.reconcile(list, { [a.n] = text })[1].how, "replaced") T.equal(Remote.find(list, a.n).unseen, nil)
    -- a home on open ground, or one made while standing at its door
    local b = Remote.create(list, { x = 500, y = 0, z = 10, heading = 0 }, { place = "site" })
    local c = Remote.create(list, { x = 900, y = 0, z = 10, heading = 0 })
    local kept = { [b.n] = Remote.pack(b), [c.n] = Remote.pack(c) }
    Remote.remove(list, b.n) Remote.remove(list, c.n)
    T.equal(#Remote.reconcile(list, kept), 2)
    T.equal(Remote.find(list, b.n).unseen, nil) T.equal(Remote.find(list, c.n).unseen, nil)
end)

-- The settings file -------------------------------------------------------------------------------------------------------
T.test("a value VISE refuses: the copies for the Studio make room, once; without them the refusal is told", function()
    local box, sets, room = { vcl_studio = { inbox = { a = 1 }, outbox = { b = 2 } } }, 0, false
    Ports.kept = { get = function(k) return box[k] end, set = function(k, v)
        sets += 1
        if k == "homes" and not room and next(box.vcl_studio.outbox) then return false end
        if k == "homes" and room == "never" then return false end
        box[k] = v
        return true
    end }
    T.equal(Ports.keep("homes", 7), true)
    T.equal(box.homes, 7) T.equal(sets, 3) T.equal(next(box.vcl_studio.outbox), nil) T.equal(box.vcl_studio.inbox.a, 1)
    room, sets = "never", 0
    T.equal(Ports.keep("homes", 8), false) T.equal(sets, 1) T.equal(box.homes, 7)
    Ports.kept.set = function() error("broken") end
    T.equal(Ports.keep("homes", 9), false)
    Ports.kept = nil
end)

-- The real bank -----------------------------------------------------------------------------------------------------------
T.test("a room dearer than what BuckMe can hold says so, and stops saying it", function()
    local page = Menu.room_page(require("ui_kit"), { title = "T", verb = "Go", start = { w = 8, d = 6 }, limits = { min = 3, max = 25, step = 0.5 },
        price = function(s) return s.w * 1000 end, most = 8000, room = function() end, go = function() end })
    local function price() return page:get(Menu.ROOM_PRICE).text end
    T.equal(price(), "8 000 $")
    page:_change(page:get(1), 1)
    T.equal(price(), "8 500 $. BuckMe holds 8 000 $ at most: you could not buy this home.")
    page:_change(page:get(1), -1)
    T.equal(price(), "8 000 $")
end)

-- A story started again ---------------------------------------------------------------------------------------------------
T.test("a new game: VISE is asked to forget the story before; hidden where it cannot, and in trial mode", function()
    local asked = 0
    Ports.gameui = {}
    T.equal(Ports.new_story(), nil)
    Ports.gameui = { save_reset = function() asked += 1 return 5 end }
    T.equal(Ports.new_story()(), true) T.equal(asked, 1)
    Ports.gameui = { save_reset = function() return false, "not_found" end }
    local ok, why = Ports.new_story()()
    T.equal(ok, false) T.equal(why, "not_found")
    Ports.gameui = { save_reset = function() error("call it from a tick") end }
    T.equal((Ports.new_story()()), false)
    Ports.kept = { get = function() return { on = true, balance = 5 } end, set = function() return true end }
    Ports.use_trial()
    T.equal(Ports.new_story(), nil)
    Ports.kept = { get = function() return nil end, set = function() return true end }
    Ports.use_trial()
    Ports.kept, Ports.gameui = nil, nil
end)

T.test("once VISE has forgotten, nothing of the former story is owned, sold or written again", function()
    local w = world(1000000)
    local c = core(w, VILLA)
    c:sync() c:buy("villa")
    for _ = 1, 4 do c:sync() end
    T.equal(c:owns("villa"), true)
    w.money, w.gen, w.payload = 500, 2, nil                         -- what vise.gameui.save_reset() does
    c:sync()
    T.equal(c:owns("villa"), false) T.equal((c:sell("villa")), false)
    for _ = 1, 4 do c:sync() end
    T.equal(w.money, 500) T.equal(w.payload, nil)
end)

T.test("the row of a new game is under Settings, asks before it acts, and is not there without the means", function()
    local World = require("vcl_life_world").world
    local w = World({ homes = 1 })
    local went, asked = 0, 0
    local ui = setmetatable({ confirm = function(_, _, fn) asked += 1 fn(asked > 1) end }, { __index = w.UI })
    local function row(go)
        for _, r in ipairs(Menu.build(w.core, ui, {}, { incidents = w.incidents, new_story = go }).rows) do
            if r.label == "Settings" then
                for _, q in ipairs(r.menu.rows) do if q.label == "I started a new game" then return q end end
            end
        end
    end
    T.equal(row(nil), nil)
    local page = row(function() went += 1 end).menu
    local act = page.rows[#page.rows]
    act.fn() T.equal(went, 0)
    act.fn() T.equal(went, 1)
end)
