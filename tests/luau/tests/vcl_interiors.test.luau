-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL Interiors logic: items per property, undo, capacity, persistence with the story save.
local T = require("vise_test")
-- Each test starts with T.wait(1): a fresh tick, so a fresh script budget.
local S = require("vcl_furniture_storage")
local Interiors = require("vcl_interiors")

local FRAMES = {
    ["borough.apt1"] = { x = -861.1, y = -1559.6, z = 117.5, heading = 0.6, n = 1 },
    ["capri.villa"] = { x = -6660.3, y = -262.8, z = 4.6, heading = 0, n = 1 },
}

-- A fake story save: `saves[k]` is the content of save file k; w.gen moves when one is loaded.
local function world(blocks)
    local w = { gen = 0, data = {}, owned = { ["borough.apt1"] = true, ["capri.villa"] = true }, logs = {}, fail = false, writes = 0 }
    w.slots = { {}, {} }
    for s = 1, 2 do
        for i = 1, blocks or 2 do
            local key = s .. ":" .. i
            w.slots[s][i] = {
                load = function() return w.gen, w.data[key], w.err end,
                save = function(gen, text)
                    if w.fail or gen ~= w.gen then return false end
                    w.writes = w.writes + 1
                    w.data[key] = text
                    return true
                end,
            }
        end
    end
    function w.open()
        w.int = Interiors.new({
            store = S.open({ slots = w.slots, log = function(s) w.logs[#w.logs + 1] = s end }),
            frames = function(id) return FRAMES[id] end,
            owned = function(id) return w.owned[id] == true end,
            log = function(s) w.logs[#w.logs + 1] = s end,
        })
        w.int:tick(1)
        return w.int
    end
    function w.snapshot()
        local c = {}
        for k, v in pairs(w.data) do c[k] = v end
        return c
    end
    function w.load_save(data)
        w.data = {}
        for k, v in pairs(data) do w.data[k] = v end
        w.gen = w.gen + 1
    end
    function w.logged(text)
        for _, s in ipairs(w.logs) do
            if s:find(text, 1, true) then return true end
        end
        return false
    end
    w.open()
    return w
end

T.test("a placed item is found again at the same world spot", function()
    T.wait(1)
    local w = world()
    T.truthy(w.int:add("borough.apt1", "prop_sofa_01a", -858.42, -1562.17, 117.5, 1.2))
    local uid = w.int:list("borough.apt1")[1].uid
    local it = w.int:get("borough.apt1", uid)
    T.equal(it.model, "prop_sofa_01a")
    T.near(it.x, -858.42, 0.008) T.near(it.y, -1562.17, 0.008) T.near(it.z, 117.5, 0.006)
    T.near(it.h, 1.2, math.pi / 3600 + 1e-9)
    T.equal(w.int:count("borough.apt1"), 1)
    T.equal(w.int:count("capri.villa"), 0)
end)

T.test("nothing can be placed in a property that is not ours, or that does not exist", function()
    T.wait(1)
    local w = world()
    w.owned["capri.villa"] = false
    local uid, why = w.int:add("capri.villa", "prop_bed_01a", -6650, -250, 4.6, 0)
    T.equal(uid, nil) T.equal(why, "not_owned")
    uid, why = w.int:add("nowhere", "prop_bed_01a", 0, 0, 0, 0)
    T.equal(why, "unknown_property")
    uid, why = w.int:add("borough.apt1", "", 0, 0, 0, 0)
    T.equal(why, "bad_model")
    uid, why = w.int:add("borough.apt1", "prop_bed_01a", 9000, 0, 0, 0)
    T.equal(why, "out_of_range")
    T.equal(w.int:count("borough.apt1"), 0)
end)

T.test("move, turn, then undo and redo give each state back", function()
    T.wait(1)
    local w = world()
    local uid = w.int:add("capri.villa", "prop_chair_01a", -6650, -250, 4.6, 0)
    T.truthy(w.int:move("capri.villa", uid, -6651.5, -250, 4.6, math.pi / 2))
    T.near(w.int:get("capri.villa", uid).x, -6651.5, 1e-6)
    T.equal(w.int:undo(), "move")
    T.near(w.int:get("capri.villa", uid).x, -6650, 1e-6)
    T.near(w.int:get("capri.villa", uid).h, 0, 1e-9)
    T.equal(w.int:redo(), "move")
    T.near(w.int:get("capri.villa", uid).h, math.pi / 2, 1e-9)
    T.equal(w.int:undo(), "move")
    T.equal(w.int:undo(), "add")
    T.equal(w.int:count("capri.villa"), 0)
    local _, why = w.int:undo()
    T.equal(why, "nothing")
    T.equal(w.int:redo(), "add")
    T.equal(w.int:get("capri.villa", uid).model, "prop_chair_01a")
end)

T.test("a cancelled move never loses the item; a new change empties redo", function()
    T.wait(1)
    local w = world()
    local uid = w.int:add("capri.villa", "prop_chair_01a", -6650, -250, 4.6, 0)
    w.int:move("capri.villa", uid, -6640, -250, 4.6, 0)
    w.int:undo()
    T.equal(w.int:count("capri.villa"), 1)
    T.truthy(w.int:can_redo())
    w.int:add("capri.villa", "prop_table_01a", -6649, -250, 4.6, 0)
    T.truthy(not w.int:can_redo())
    -- a move to the very same place is not a change
    local v = w.int:version("capri.villa")
    local it = w.int:get("capri.villa", uid)
    T.truthy(w.int:move("capri.villa", uid, it.x, it.y, it.z, it.h))
    T.equal(w.int:version("capri.villa"), v)
end)

T.test("a duplicate is a new item and leaves the original alone", function()
    T.wait(1)
    local w = world()
    local uid = w.int:add("capri.villa", "prop_chair_01a", -6650, -250, 4.6, 1)
    local twin = w.int:duplicate("capri.villa", uid, 0.5, 0, 0)
    T.truthy(twin ~= nil and twin ~= uid)
    T.near(w.int:get("capri.villa", uid).x, -6650, 1e-6)
    T.near(w.int:get("capri.villa", twin).x, -6649.5, 1e-6)
    T.near(w.int:get("capri.villa", twin).h, 1, math.pi / 3600 + 1e-9)
    T.equal(w.int:undo(), "add")
    T.equal(w.int:count("capri.villa"), 1)
    T.truthy(w.int:get("capri.villa", uid) ~= nil)
end)

T.test("remove can be undone and the item returns with its identity and its place in the list", function()
    T.wait(1)
    local w = world()
    local a = w.int:add("capri.villa", "a", -6650, -250, 4.6, 0)
    local b = w.int:add("capri.villa", "b", -6651, -250, 4.6, 0)
    local c = w.int:add("capri.villa", "c", -6652, -250, 4.6, 0)
    T.truthy(w.int:remove("capri.villa", b))
    T.equal(w.int:count("capri.villa"), 2)
    local _, why = w.int:remove("capri.villa", b)
    T.equal(why, "unknown_item")
    T.equal(w.int:undo(), "removal")
    local list = w.int:list("capri.villa")
    T.equal(list[1].uid, a) T.equal(list[2].uid, b) T.equal(list[3].uid, c)
end)

T.test("remove all is one step and one undo brings everything back", function()
    T.wait(1)
    local w = world()
    for i = 1, 12 do w.int:add("capri.villa", "prop_" .. i, -6650 + i * 0.5, -250, 4.6, 0) end
    T.equal(w.int:clear("capri.villa"), 12)
    T.equal(w.int:count("capri.villa"), 0)
    T.equal(w.int:undo(), "remove all")
    T.equal(w.int:count("capri.villa"), 12)
    T.equal(w.int:list("capri.villa")[12].model, "prop_12")
end)

T.test("furniture survives a restart of the script and of the game", function()
    T.wait(1)
    local w = world()
    w.int:add("borough.apt1", "prop_sofa_01a", -858.4, -1562.2, 117.5, 1.2)
    w.int:add("capri.villa", "prop_bed_01a", -6650, -250, 8.62, 0.3, 1)
    T.truthy(w.int:flush())
    local fresh = w.open()
    T.equal(fresh.state, "ready")
    T.equal(fresh:count("borough.apt1"), 1) T.equal(fresh:count("capri.villa"), 1)
    local it = fresh:list("capri.villa")[1]
    T.near(it.z, 8.62, 1e-6) T.equal(it.ghost, true)
    T.truthy(not fresh:can_undo())
end)

T.test("a change is written a moment later, and several quick changes make one write", function()
    T.wait(1)
    local w = world()
    for i = 1, 5 do w.int:add("capri.villa", "prop_" .. i, -6650 + i, -250, 4.6, 0) end
    local _, _, saved = w.int:usage()
    T.equal(saved, false) T.equal(w.writes, 0)
    w.int:tick(0.2) T.equal(w.writes, 0)
    w.int:tick(0.3)
    T.equal(w.writes, 1)
    _, _, saved = w.int:usage()
    T.equal(saved, true)
end)

T.test("two properties are independent: emptying one leaves the other", function()
    T.wait(1)
    local w = world()
    w.int:add("borough.apt1", "prop_sofa_01a", -858.4, -1562.2, 117.5, 0)
    w.int:add("capri.villa", "prop_bed_01a", -6650, -250, 4.6, 0)
    local v = w.int:version("capri.villa")
    w.int:clear("borough.apt1")
    T.equal(w.int:count("capri.villa"), 1)
    T.equal(w.int:version("capri.villa"), v)
end)

T.test("loading an older story save brings back that save's furniture and drops unsaved changes", function()
    T.wait(1)
    local w = world()
    w.int:add("capri.villa", "prop_bed_01a", -6650, -250, 4.6, 0)
    w.int:flush()
    local monday = w.snapshot()
    w.int:add("capri.villa", "prop_lamp_01a", -6651, -250, 4.6, 0)
    w.int:flush()
    w.int:add("capri.villa", "prop_not_saved", -6652, -250, 4.6, 0)
    w.load_save(monday)
    w.int:tick(1)
    T.equal(w.int:count("capri.villa"), 1)
    T.equal(w.int:list("capri.villa")[1].model, "prop_bed_01a")
    T.truthy(w.logged("unsaved_dropped"))
    T.truthy(not w.int:can_undo())
    -- and the loaded save can be changed and written in its own generation
    w.int:add("capri.villa", "prop_rug_01a", -6653, -250, 4.6, 0)
    T.truthy(w.int:flush())
end)

T.test("a reload keeps the identity of items that did not change", function()
    T.wait(1)
    local w = world()
    local a = w.int:add("capri.villa", "prop_bed_01a", -6650, -250, 4.6, 0)
    local b = w.int:add("capri.villa", "prop_bed_01a", -6655, -250, 4.6, 0)
    w.int:flush()
    local saved = w.snapshot()
    local c = w.int:add("capri.villa", "prop_lamp_01a", -6651, -250, 4.6, 0)
    w.load_save(saved)
    w.int:tick(1)
    local list = w.int:list("capri.villa")
    T.equal(#list, 2) T.equal(list[1].uid, a) T.equal(list[2].uid, b)
    T.equal(w.int:get("capri.villa", c), nil)
end)

T.test("two playthroughs that own the same property keep their own furniture", function()
    T.wait(1)
    local w = world()
    w.int:add("capri.villa", "prop_jason_sofa", -6650, -250, 4.6, 0)
    w.int:flush()
    local jason = w.snapshot()
    w.load_save({})                       -- another playthrough: nothing saved yet
    w.int:tick(1)
    T.equal(w.int:count("capri.villa"), 0)
    w.int:add("capri.villa", "prop_lucia_bed", -6651, -250, 4.6, 0)
    w.int:flush()
    local lucia = w.snapshot()
    w.load_save(jason) w.int:tick(1)
    T.equal(w.int:list("capri.villa")[1].model, "prop_jason_sofa")
    w.load_save(lucia) w.int:tick(1)
    T.equal(w.int:list("capri.villa")[1].model, "prop_lucia_bed")
end)

T.test("selling removes that property's furniture only; buying again starts empty", function()
    T.wait(1)
    local w = world()
    w.int:add("borough.apt1", "prop_sofa_01a", -858.4, -1562.2, 117.5, 0)
    w.int:add("capri.villa", "prop_bed_01a", -6650, -250, 4.6, 0)
    w.owned["capri.villa"] = false
    T.equal(w.int:on_sold("capri.villa"), 1)
    T.truthy(w.logged("VCL|INT|SOLD|capri.villa|removed=1"))
    T.equal(w.int:count("borough.apt1"), 1)
    T.truthy(not w.int:can_undo() or select(2, w.int:undo()) ~= "capri.villa")
    w.owned["capri.villa"] = true
    T.equal(w.int:count("capri.villa"), 0)
    T.truthy(w.int:add("capri.villa", "prop_new", -6650, -250, 4.6, 0) ~= nil)
    w.int:flush()
    T.equal(w.open():count("capri.villa"), 1)
end)

T.test("furniture of a property we no longer own is kept in the save, not erased behind our back", function()
    T.wait(1)
    local w = world()
    w.int:add("capri.villa", "prop_bed_01a", -6650, -250, 4.6, 0)
    w.int:flush()
    w.owned["capri.villa"] = false        -- ownership unknown or lost without a sale going through us
    local fresh = w.open()
    T.equal(fresh:count("capri.villa"), 1)
    local _, why = fresh:remove("capri.villa", fresh:list("capri.villa")[1].uid)
    T.equal(why, "not_owned")
end)

T.test("a full store refuses the next item and keeps everything it had", function()
    T.wait(1)
    local w = world(1)
    Interiors.MAX_ITEMS = 100000
    local placed, why = 0, nil
    for i = 1, 600 do
        local uid, code = w.int:add("capri.villa", "prop_model_number_" .. (i % 12), -6650 + (i % 20) * 0.3, -250 + (i % 7) + math.floor(i / 420) * 0.3, 4.6, 0)
        if not uid then why = code break end
        placed = i
        if i % 40 == 0 then T.wait(1) end
    end
    T.equal(why, "storage_full")
    T.truthy(placed >= 250)
    T.equal(w.int:count("capri.villa"), placed)
    T.truthy(w.int:flush())
    T.equal(w.open():count("capri.villa"), placed)
    -- room comes back when something is removed
    T.truthy(w.int:remove("capri.villa", w.int:list("capri.villa")[1].uid))
    T.truthy(w.int:add("capri.villa", "prop_model_number_1", -6650, -250, 4.6, 0) ~= nil)
    Interiors.MAX_ITEMS = 400
end)

T.test("the per-property guard refuses item 401", function()
    T.wait(1)
    local w = world(4)
    for i = 1, 400 do
        -- every item on its own spot (two identical models on one spot are refused, see "same spot" below)
        T.truthy(w.int:add("capri.villa", "m" .. (i % 5), -6650 + (i % 20) * 0.3, -250 + math.floor(i / 20) * 0.3, 4.6, 0) ~= nil)
        if i % 40 == 0 then T.wait(1) end
    end
    local _, why = w.int:add("capri.villa", "m1", -6650, -250, 4.6, 0)
    T.equal(why, "limit")
end)

T.test("a failed write is tried again and nothing is lost meanwhile", function()
    T.wait(1)
    local w = world()
    w.int:add("capri.villa", "prop_bed_01a", -6650, -250, 4.6, 0)
    w.fail = true
    w.int:tick(1)
    local _, _, saved = w.int:usage()
    T.equal(saved, false)
    T.truthy(w.logged("VCL|INT|SAVE_FAILED"))
    T.equal(w.int:count("capri.villa"), 1)
    w.fail = false
    w.int:tick(2) T.equal(w.writes, 0)        -- not before the retry delay
    w.int:tick(4)
    T.equal(w.writes, 1)
    T.equal(w.open():count("capri.villa"), 1)
end)

T.test("a corrupt store blocks every change until the player chooses to start again", function()
    T.wait(1)
    local w = world()
    w.data["1:1"], w.data["2:1"] = "VCLI1|3|1|1|5|7|garbage", "???"
    local int = w.open()
    T.equal(int.state, "corrupt")
    local _, why = int:add("capri.villa", "prop_bed_01a", -6650, -250, 4.6, 0)
    T.equal(why, "corrupt")
    T.equal(w.data["2:1"], "???")           -- untouched
    T.truthy(int:reset_corrupt())
    T.equal(int.state, "ready")
    T.truthy(int:add("capri.villa", "prop_bed_01a", -6650, -250, 4.6, 0) ~= nil)
end)

T.test("a store from a later VCL is read only", function()
    T.wait(1)
    local w = world()
    w.data["1:1"] = "VCLI9|1|1|1|1|0|"
    local int = w.open()
    T.equal(int.state, "readonly")
    local _, why = int:add("capri.villa", "prop_bed_01a", -6650, -250, 4.6, 0)
    T.equal(why, "readonly")
    T.equal(int:reset_corrupt(), false)
end)

T.test("while the save cannot be read, nothing is accepted and nothing is written", function()
    T.wait(1)
    local w = world()
    w.err = "not_read"
    local int = w.open()
    T.equal(int.state, "loading")
    local _, why = int:add("capri.villa", "prop_bed_01a", -6650, -250, 4.6, 0)
    T.equal(why, "not_ready")
    w.err = nil
    int:tick(1)
    T.equal(int.state, "ready")
end)

T.test("same spot: a second item of the same model exactly there is refused; another model, or 20 cm away, is fine", function()
    T.wait(1)
    local w = world()
    local a = w.int:add("capri.villa", "prop_bed_01a", -6650, -250, 4.6, 0)
    T.truthy(a ~= nil)
    local _, why = w.int:add("capri.villa", "prop_bed_01a", -6650.05, -250.05, 4.6, 1)
    T.equal(why, "same_spot")
    T.truthy(w.int:add("capri.villa", "prop_lamp_01a", -6650, -250, 4.6, 0) ~= nil)
    local b = w.int:add("capri.villa", "prop_bed_01a", -6650.2, -250, 4.6, 0)
    T.truthy(b ~= nil)
    local ok, why2 = w.int:move("capri.villa", b, -6650.03, -250, 4.6, 0)
    T.equal(ok, nil) T.equal(why2, "same_spot")
    T.equal(w.int:move("capri.villa", a, nil, nil, nil, 1.5), true)        -- turning in place is not a clash with itself
    T.equal(w.int:count("capri.villa"), 3)
end)

T.test("undo offered per property: the menu of one home never undoes a change made in another", function()
    T.wait(1)
    local w = world()
    w.owned["borough.apt1"] = true
    w.int:add("capri.villa", "prop_bed_01a", -6650, -250, 4.6, 0)
    T.equal(w.int:can_undo("capri.villa"), true)
    T.equal(w.int:can_undo("borough.apt1"), false)
    T.equal(w.int:can_undo(), true)
    w.int:undo()
    T.equal(w.int:can_redo("capri.villa"), true)
    T.equal(w.int:can_redo("borough.apt1"), false)
end)

T.test("a property sold while the save is not read yet loses its furniture as soon as the save is read", function()
    T.wait(1)
    local w = world()
    w.int:add("capri.villa", "prop_bed_01a", -6650, -250, 4.6, 0)
    w.int:add("borough.apt1", "prop_bed_01a", -862, -1559, 117.5, 0)
    T.truthy(w.int:flush())
    w.err = "not_read"
    w.open()
    T.equal(w.int:blocked("capri.villa"), "not_ready")
    T.equal(w.int:on_sold("capri.villa"), 0)
    w.err = nil
    w.int:tick(1)
    T.equal(w.int:count("capri.villa"), 0)
    T.equal(w.int:count("borough.apt1"), 1)
    local late = false
    for _, l in ipairs(w.logs) do
        if l:find("VCL|INT|SOLD|capri.villa|removed=1|late", 1, true) then late = true end
    end
    T.truthy(late)
    w.int:tick(1)
    w.open()
    T.equal(w.int:count("capri.villa"), 0)          -- and it was written
end)

T.test("small moves in a row are one step to undo; a pause, another piece or an undo starts a new one", function()
    T.wait(1)
    local w = world()
    local id = "capri.villa"
    local a = w.int:add(id, "prop_a", -6660, -262, 4.6, 0)
    local b = w.int:add(id, "prop_b", -6658, -262, 4.6, 0)
    for i = 1, 5 do T.truthy(w.int:move(id, a, -6660 + i * 0.1, nil, nil, nil, nil, "nudge")) w.int:tick(0.1) end
    T.equal((w.int:steps(id)), 3)
    T.truthy(w.int:move(id, b, -6657, nil, nil, nil, nil, "nudge"))
    T.equal((w.int:steps(id)), 4)
    w.int:tick(2)
    T.truthy(w.int:move(id, b, -6656.5, nil, nil, nil, nil, "nudge"))
    T.equal((w.int:steps(id)), 5)
    w.int:undo() w.int:undo()
    T.near(w.int:get(id, b).x, -6658, 0.011)
    local _, _, told = w.int:undo()
    T.equal(told.kind, "move") T.equal(told.model, "prop_a") T.equal(told.turned, false)
    T.near(w.int:get(id, a).x, -6660, 0.011)
    T.truthy(w.int:redo())
    T.truthy(w.int:move(id, a, -6659, nil, nil, nil, nil, "nudge"))
    T.equal((w.int:steps(id)), 4, "never added to a step that was undone and done again")
    T.truthy(w.int:move(id, a, nil, nil, nil, 1))
    T.equal(select(3, w.int:undo()).turned, true)
end)

T.test("several pieces move as one step, all or none", function()
    T.wait(1)
    local w = world()
    local id = "capri.villa"
    local a = w.int:add(id, "prop_chair", -6660, -262, 4.6, 0)
    local b = w.int:add(id, "prop_chair", -6659, -262, 4.6, 0)
    local c = w.int:add(id, "prop_chair", -6657, -262, 4.6, 0)
    local steps = w.int:steps(id)
    -- a takes the place b leaves: they move together
    T.equal(w.int:move_many(id, { { uid = a, x = -6659, y = -262, z = 4.6, h = 0 }, { uid = b, x = -6658, y = -262, z = 4.6, h = 0 } }), 2)
    T.equal((w.int:steps(id)), steps + 1)
    local n, code = w.int:move_many(id, { { uid = a, x = -6655, y = -262, z = 4.6, h = 0 }, { uid = b, x = -6657, y = -262, z = 4.6, h = 0 } })
    T.equal(n, nil) T.equal(code, "same_spot")
    T.near(w.int:get(id, a).x, -6659, 0.011)
    local _, _, told = w.int:undo()
    T.equal(told.kind, "many") T.equal(told.n, 2)
    T.near(w.int:get(id, a).x, -6660, 0.011) T.near(w.int:get(id, b).x, -6659, 0.011)
    T.truthy(w.int:redo())
    T.near(w.int:get(id, b).x, -6658, 0.011)
    T.truthy(w.int:get(id, c) ~= nil)
    T.equal(w.int:move_many(id, { { uid = a, x = -6659, y = -262, z = 4.6, h = 0 } }), 0)
end)

T.test("another model in the same place: place, turn and look kept, undone and done again", function()
    T.wait(1)
    local w = world()
    local id = "capri.villa"
    local a = w.int:add(id, "prop_sofa", -6660, -262, 4.6, 1, 1)
    T.truthy(w.int:move(id, a, -6661))
    local b = w.int:replace(id, a, "prop_couch", 4.9)
    local it = w.int:get(id, b)
    T.equal(it.model, "prop_couch") T.equal(it.ghost, true)
    T.near(it.x, -6661, 0.011) T.near(it.z, 4.9, 0.011) T.near(it.h, 1, 0.02)
    T.equal(w.int:get(id, a), nil) T.equal(w.int:count(id), 1)
    local _, _, told = w.int:undo()
    T.equal(told.kind, "swap") T.equal(told.model, "prop_sofa")
    T.equal(w.int:get(id, a).model, "prop_sofa")
    T.truthy(w.int:undo())                              -- the move made before it still finds its piece
    T.near(w.int:get(id, a).x, -6660, 0.011)
    T.truthy(w.int:redo()) T.truthy(w.int:redo())
    T.equal(w.int:get(id, b).model, "prop_couch")
    w.owned[id] = false
    T.equal(select(2, w.int:replace(id, b, "prop_x")), "not_owned")
end)
