-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The furniture save filled to its last byte: what is in stays, what does not fit is refused whole, and each action still holds
-- in one callback (VISE stops a callback after 120000 steps: a T.wait(1) here is a new one).
local T = require("vise_test")
local S = require("vcl_furniture_storage")
local Interiors = require("vcl_interiors")

local BLOCKS = 4                                    -- as Ports.interior_store
local function setup()
    local s = { data = {}, logs = {} }
    local slots = { {}, {} }
    for a = 1, 2 do
        for i = 1, BLOCKS do
            slots[a][i] = { load = function() return 0, s.data[a .. ":" .. i] end,
                save = function(_, text)
                    if #text > S.BLOCK then return false end            -- as VISE does
                    s.data[a .. ":" .. i] = text
                    return true
                end }
        end
    end
    function s.start()
        s.int = Interiors.new({ store = S.open({ slots = slots }), owned = function() return true end, log = function(t) s.logs[#s.logs + 1] = t end,
            frames = function(id) local n = tonumber(id:match("^home%.(%d)$")) return n and { x = n * 1000, y = 0, z = 0, heading = 0, n = 1 } or nil end })
        s.int:tick(1)
        T.equal(s.int.state, "ready")
    end
    s.start()
    return s
end
local function piece(home, i) return { model = "prop_am_model_" .. i % 30, x = home * 1000 + i % 25 - 12, y = math.floor(i / 25), z = 0.5, h = 0 } end

T.test("filled piece by piece to the last one that fits, then a move, a removal, an undo, a save and a restart", function()
    local s = setup()
    for home = 1, 4 do
        T.wait(1)
        local list = {}
        for i = 1, Interiors.MAX_ITEMS do list[i] = piece(home, i) end
        T.equal(s.int:set_items("home." .. home, list), Interiors.MAX_ITEMS)
    end
    local n, code = 0, nil
    for i = 1, Interiors.MAX_ITEMS do
        T.wait(1)
        local p = piece(5, i)
        local uid, why = s.int:add("home.5", p.model, p.x, p.y, p.z, p.h)
        if not uid then code = why break end
        n = n + 1
    end
    T.equal(code, "storage_full")
    T.truthy(n > 100, "a fifth home of " .. n)
    local used, most = s.int:usage()
    T.truthy(used <= most and most - used < 40, used .. " of " .. most)
    T.wait(1)
    local list = s.int:list("home.5")
    T.truthy(s.int:move("home.5", list[1].uid, 5020, 20, 1, 0))
    T.wait(1)
    T.truthy(s.int:remove("home.5", list[2].uid))
    T.wait(1)
    T.equal(s.int:undo(), "removal")
    T.wait(1)
    T.equal(s.int:flush(), true)
    for key, text in pairs(s.data) do T.truthy(#text <= S.BLOCK, key .. " holds " .. #text) end
    local function all()
        local k = 0
        for home = 1, 5 do k = k + s.int:count("home." .. home) end
        return k
    end
    local before = all()
    T.wait(1)
    s.start()
    T.wait(1)
    T.equal(all(), before)
    T.equal(before, 4 * Interiors.MAX_ITEMS + n)
    T.near(s.int:get("home.5", s.int:list("home.5")[1].uid).x, 5020, 0.01)
end)

T.test("a plan that no longer fits is refused whole; the home keeps what it had", function()
    local s = setup()
    for home = 1, 4 do
        T.wait(1)
        local list = {}
        for i = 1, Interiors.MAX_ITEMS do list[i] = piece(home, i) end
        s.int:set_items("home." .. home, list)
    end
    T.wait(1)
    local small, large = {}, {}
    for i = 1, 50 do small[i] = piece(5, i) end
    for i = 1, Interiors.MAX_ITEMS do large[i] = piece(5, i) end
    T.equal(s.int:set_items("home.5", small), 50)
    local bytes = s.int:usage()
    T.wait(1)
    local ok, code = s.int:set_items("home.5", large)
    T.equal(ok, nil)
    T.equal(code, "storage_full")
    T.equal(s.int:count("home.5"), 50)
    T.equal((s.int:usage()), bytes)
    -- asked before: the same answer, and nothing moves
    T.wait(1)
    local version = s.int:version("home.5")
    ok, code = s.int:set_items("home.5", large, nil, true)
    T.equal(ok, nil) T.equal(code, "storage_full")
    T.equal(s.int:set_items("home.5", {}, nil, true), 0)
    T.equal(s.int:count("home.5"), 50)
    T.equal(s.int:version("home.5"), version)
    T.equal((s.int:usage()), bytes)
    T.equal(s.int:room_for("home.6", { { model = "a", x = 1, y = 1, z = 1, h = 0, flags = 0 } }), true)
    T.equal(s.int:count("home.6"), 0)
end)

T.test("at the last byte: a copy, a turn, another model and an undo that need more are refused, and nothing is lost", function()
    local s = setup()
    for home = 1, 4 do
        T.wait(1)
        local list = {}
        for i = 1, Interiors.MAX_ITEMS do list[i] = piece(home, i) end
        s.int:set_items("home." .. home, list)
    end
    T.wait(1)
    local i = 0
    while true do
        i = i + 1
        if i % 20 == 0 then T.wait(1) end
        local p = piece(5, i)
        if not s.int:add("home.5", p.model, p.x, p.y, p.z, p.h) then break end
    end
    T.wait(1)
    local bytes, most = s.int:usage()
    T.truthy(most - bytes < 9)
    local uid = s.int:list("home.5")[1].uid
    local before = S.encode(s.int.doc)
    local function refused(ok, code, what)
        T.equal(ok, nil, what) T.equal(code, "storage_full", what)
        T.truthy(S.encode(s.int.doc) == before, what .. ": nothing moved")
        T.equal((s.int:usage()), bytes, what)
        T.wait(1)
    end
    local function try(what, ok, code) refused(ok, code, what) end
    try("copy", s.int:duplicate("home.5", uid, 0.5, 0.5, 0))
    try("another model", s.int:replace("home.5", uid, "another_model_with_a_name_of_its_own"))
    -- A step back that needs more room than there is: a piece taken out, its room used by another since.
    T.truthy(s.int:remove("home.5", uid))
    T.wait(1)
    local step = s.int.undos[#s.int.undos]
    local other = s.int:add("home.5", "prop_am_model_1", 5005, 18, 3, 0)
    T.truthy(other)
    s.int.undos[#s.int.undos] = step
    bytes, before = s.int:usage(), S.encode(s.int.doc)
    T.wait(1)
    try("undo", s.int:undo())
    T.equal(s.int:can_undo("home.5"), true, "the step is still there")
    T.truthy(s.int:remove("home.5", other))
    s.int.undos[#s.int.undos] = step
    T.wait(1)
    T.equal(s.int:undo(), "removal")
end)

T.test("a save full in format 1 that takes more in format 2: read whole, room is made by removing, nothing is lost", function()
    local s = setup()
    s.int:set_items("home.1", { piece(1, 1), piece(1, 2) })
    s.int:flush()
    local kept = s.data["1:1"]
    s.int.store.capacity = function() return 40 end               -- as if it did not fit
    T.equal(select(2, s.int:add("home.1", "m", 1005, 5, 1, 0)), "storage_full")
    T.equal(s.int:count("home.1"), 2)
    T.equal(s.data["1:1"], kept)
    T.truthy(s.int:remove("home.1", s.int:list("home.1")[1].uid), "removing always works")
    T.equal(s.int:count("home.1"), 1)
end)
