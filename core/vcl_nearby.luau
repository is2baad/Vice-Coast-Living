-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL nearby: what the game lists near a point, and the list given back at once.
--
-- Measured in game on 28 December 2026: the lists ("item sets") of every script, the game's own included, share one
-- reserve of about 256 places. A list that stays full keeps its places, even after the script that made it is gone. Once
-- the reserve is empty, a search near a point answers nothing to anybody, the player himself included, until the game is
-- started again. A list destroyed after each reading takes nothing: 1500 in a row, none lost.
-- So: one list per search, and it never outlives the call.
local Nearby = {}

-- call: vise.native.call. kind: 1 people, 2 vehicles, 3 objects. visit(handle) for each one, cap at most.
-- Returns how many the game listed, or nil when it gave no list ; then how many it found: more than it listed, when the reserve had
-- no room for all of them. An error in visit comes out after the list is given back.
function Nearby.each(call, valid, kind, x, y, z, r, cap, visit)
    local set = call("ITEMSETS::CREATE_ITEMSET", "b->u64", true)
    if not set or call("ITEMSETS::IS_ITEMSET_VALID", "u64->b", set) ~= true then return nil end
    local n, found = 0, nil
    local ok, err = pcall(function()
        found = call("ENTITY::_GET_ENTITIES_NEAR_POINT", "v3,f32,u64,i32->i32", x, y, z, r, set, kind)
        n = math.min(call("ITEMSETS::GET_ITEMSET_SIZE", "u64->i32", set) or 0, cap)
        for i = 0, n - 1 do
            local item = call("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET", "i32,u64->u64", i, set)
            if type(item) == "string" and not item:lower():gsub("^0x", ""):match("^0*$") then
                local e = call("MISC::_GET_ENTITY_FROM_ITEM", "u64->h", item)
                if valid(e) then visit(e) end
            end
        end
    end)
    pcall(call, "ITEMSETS::_CLEAR_ITEMSET", "u64->", set)
    pcall(call, "ITEMSETS::DESTROY_ITEMSET", "u64->", set)
    if not ok then error(err, 0) end
    return n, found
end

return Nearby
