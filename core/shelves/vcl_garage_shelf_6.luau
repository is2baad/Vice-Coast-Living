-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Shelf 6 of the garages of Vice Coast Living: it lends its own settings file (scripts/.data/vcl_garage_shelf_6.json) to
-- lib/vcl_garage_vault.luau, and does nothing else. Do not delete that file: the looks of cars are in it.
local S, name = vise.storage, "vcl.garage.shelf.6."
local disk = {}                     -- what the file held when this script started ; the rest is only known to be asked for
for _, k in ipairs(S.keys()) do disk[k] = true end
-- 1 (the version of these four functions), then one line for each text: key, bytes in the file, d (in the file) or n. "!" first: no writing.
vise.exports.provide(name .. "list", function()
    local out = {}
    for i, k in ipairs(S.keys()) do
        local v = S.get(k)
        local text = type(v) == "string" and v or ""
        out[i] = k .. " " .. #k + #text + select(2, string.gsub(k .. text, "\\", "")) + 6 .. (disk[k] and " d" or " n")
    end
    local ok = S.get("shelf") ~= nil or S.set("shelf", 1) == true
    return 1, (ok and "" or "!") .. table.concat(out, "\n")
end)
vise.exports.provide(name .. "get", function(k) return S.get(k) end)
vise.exports.provide(name .. "set", function(k, v)
    if S.get(k) == v then return true end
    if S.set(k, v) ~= true then return false end
    disk[k] = nil
    return true
end)
vise.exports.provide(name .. "remove", function(k) return S.remove(k) == true or S.get(k) == nil end)
