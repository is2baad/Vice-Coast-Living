-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL parking link: the parking plans drawn in VCL Studio, received by the game, and what the Studio is told of the parkings.
-- Same way as the homes (vcl_remote_orders): texts kept by VISE for this script, outside the save games ; the Studio writes
-- them while the game is closed, the game reads them once and answers with a status.
--   KEY     game -> Studio: the parkings that can take a plan
--   ORDERS  Studio -> game: the plans, emptied once read
--   STATUS  game -> Studio: what became of each
--   KEPT    the plan each parking has now, when it is not the ready-made one
-- A plan gives no place, no car and no right, and it holds no price. It never takes away a place somebody owns or a car stands on.
-- o: { get(key) -> value, set(key, value) -> kept?, mode = "real"|"trial", plan = the module vcl_parking_plan,
--      list() -> the parkings as the garages read them ({ id, name, kind, homes, spots, standing }),
--      bays(id) -> { [n] = { owner, car } }, own(id) -> bool, busy(id) -> why or nil, log }
-- Common subset of Luau and Lua 5.1. No game call.

local Link = { KEY = "vcl_parkings", ORDERS = "vcl_parking_plans", STATUS = "vcl_parking_plans_status", KEPT = "vcl_parking_layouts" }
Link.__index = Link
Link.MOST = 24              -- plans read at once
Link.TOLD = 40              -- parkings told to the Studio
Link.TEXT = 4096            -- bytes of one plan
Link.WAIT = 5               -- seconds between two looks at a plan that waits

function Link.new(o)
    local self = setmetatable({ o = o, plans = {}, waiting = {}, status = {}, since = 0 }, Link)
    local ok, kept = pcall(o.get, Link.KEPT)
    self.kept = {}
    if ok and type(kept) == "table" then
        for id, text in pairs(kept) do
            if type(id) == "string" and type(text) == "string" and #text <= Link.TEXT then self.kept[id] = text end
        end
    end
    return self
end

function Link.target(id)
    if type(id) ~= "string" or #id > 48 then return false end
    return string.match(id, "^pk_[a-z0-9][a-z0-9_%.%-]*$") ~= nil or string.match(id, "^garage%.[1-9]%d?%d?$") ~= nil
end

-- What the Studio is told, written only when it changed.
function Link:report()
    local parkings, plans, line, n = {}, {}, {}, 0
    for _, p in ipairs(self.o.list() or {}) do
        if n < Link.TOLD and Link.target(p.id) then
            n = n + 1
            local home = self.o.home and self.o.home(p.id)          -- (its home says which one it is: two parkings can have one name)
            local name = string.sub((string.gsub(tostring(home or p.name or p.id), "[^\32-\123\125\126]", "")), 1, 40)
            parkings[p.id] = (self.o.own(p.id) and "1" or "0") .. "|" .. #(p.spots or {}) .. "|" .. tostring(p.kind) .. "|" .. name
            if self.kept[p.id] then plans[p.id] = self.kept[p.id] end
            line[#line + 1] = p.id .. "=" .. parkings[p.id] .. "=" .. (self.kept[p.id] or "")
        end
    end
    table.sort(line)
    local text = table.concat(line, "\n")
    if text == self.told then return false end
    local ok, said = pcall(self.o.set, Link.KEY, { mode = self.o.mode, parkings = parkings, plans = plans })
    if ok and said ~= false then self.told = text end
    return true
end

-- Seldom asked for: in vcl_parking_link_more, loaded when they are asked for.
require("vcl_memory").parts(Link, "vcl_parking_link_more", { "layout", "judge", "take", "orders", "_box", "tick" })

return Link
