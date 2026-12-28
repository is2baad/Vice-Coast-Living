-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- A list taken from the game is always given back: its reserve is small and shared with the game's own scripts.
local T = require("vise_test")
local Nearby = require("vcl_nearby")

-- The game as measured on 28 December 2026: 256 places for every list of every script.
local function game(size)
    local g = { places = 256, sets = {}, n = 0 }
    function g.call(name, _, a, ...)
        name = name:match("::(.*)$")
        if name == "CREATE_ITEMSET" then g.n += 1 g.sets[g.n] = 0 return g.n end
        if name == "IS_ITEMSET_VALID" then return g.sets[a] ~= nil end
        if name == "_GET_ENTITIES_NEAR_POINT" then
            local _, _, _, set = ...
            local took = math.min(size, g.places)
            g.places -= took g.sets[set] += took
            return took
        end
        if name == "GET_ITEMSET_SIZE" then return g.sets[a] end
        if name == "GET_INDEXED_ITEM_IN_ITEMSET" then return "0x" .. (a + 1) end
        if name == "_GET_ENTITY_FROM_ITEM" then return "entity " .. a end
        if name == "_CLEAR_ITEMSET" then g.places += g.sets[a] g.sets[a] = 0 return end
        if name == "DESTROY_ITEMSET" then g.places += g.sets[a] g.sets[a] = nil return end
        error("not asked for: " .. name)
    end
    return g
end
local function yes() return true end

T.test("fifty searches take nothing from the game", function()
    local g = game(60)               -- without giving back, the fifth would find the reserve empty
    for i = 1, 50 do
        local seen = 0
        T.equal(Nearby.each(g.call, yes, 3, 1, 2, 3, 40, 200, function() seen += 1 end), 60)
        T.equal(seen, 60)
    end
    T.equal(g.places, 256)
    T.equal(next(g.sets), nil)
end)

T.test("the list is given back when the reading fails, and the error is told", function()
    local g = game(5)
    local ok, err = pcall(Nearby.each, g.call, yes, 1, 1, 2, 3, 40, 200, function() error("boom") end)
    T.equal(ok, false)
    T.truthy(tostring(err):find("boom"))
    T.equal(g.places, 256)
    T.equal(next(g.sets), nil)
end)

T.test("no list from the game: nil, nothing read", function()
    local seen = 0
    T.equal(Nearby.each(function() return nil end, yes, 1, 1, 2, 3, 40, 200, function() seen += 1 end), nil)
    T.equal(seen, 0)
end)

T.test("the cap holds and handles that are not valid are left out", function()
    local g, seen = game(60), {}
    T.equal(Nearby.each(g.call, function(e) return e ~= "entity 0x2" end, 3, 1, 2, 3, 40, 3, function(e) seen[#seen + 1] = e end), 3)
    T.equal(table.concat(seen, ","), "entity 0x1,entity 0x3")
end)

local todo, done = nil, nil                 -- native calls are only allowed in a tick
vise.on_tick(function() if todo then local f = todo todo = nil done = { pcall(f) } end end)

T.test("the objects of a home are looked for with a list that is given back", function()
    T.reset()
    T.fake("ITEMSETS::CREATE_ITEMSET", "u64", 7)
    T.fake("ITEMSETS::IS_ITEMSET_VALID", "b", true)
    T.fake("ITEMSETS::GET_ITEMSET_SIZE", "i32", 0)
    done, todo = nil, function() require("vcl_ports").props().objects(1, 2, 3, 5) end
    T.wait(200)
    T.truthy(done and done[1], tostring(done and done[2]))
    T.equal(T.call_count("ITEMSETS::CREATE_ITEMSET"), 1)
    T.equal(T.call_count("ITEMSETS::DESTROY_ITEMSET"), 1)
end)
