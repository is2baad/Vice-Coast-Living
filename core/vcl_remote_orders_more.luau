-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_remote_orders that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local Remote = require("vcl_remote")
local Orders = require("vcl_remote_orders")
local Page = {}

local function whole(text)
    if type(text) ~= "string" or not string.match(text, "^%d+$") or #text > 6 then return nil end
    return tonumber(text)
end
-- The room a size text asks for, as the game builds it ({ w, d } in metres, on the half metre, within what the
-- shell can build), or nil and why ("bad_size", "too_small", "too_large").
function Page.room(text)
    if type(text) ~= "string" then return nil, "bad_size" end
    local a, b = string.match(text, "^(%d+)x(%d+)$")
    local w, d = whole(a), whole(b)
    if not (w and d) then return nil, "bad_size" end
    local room, why = Remote.custom(w / 100, d / 100)
    if not room then return nil, why or "bad_size" end
    return { w = room.w, d = room.d }
end
-- What a target names: { kind = "resize", n } or { kind = "create", site, door }, or nil.
function Page.target(key)
    if type(key) ~= "string" or #key > 48 then return nil end
    local n = whole(string.match(key, "^remote%.(%d+)$"))
    if n and n >= 1 then return { kind = "resize", n = n } end
    local site, door = string.match(key, "^([a-z0-9][a-z0-9_.-]*)@(%d+)$")
    door = whole(door)
    if site and #site <= 40 and door and door >= 1 and door <= Orders.DOORS then
        return { kind = "create", site = site, door = door }
    end
    return nil
end
-- The orders the stored value holds for this mode, in a fixed order (resizes by number, then creations by
-- building and door), and the ones refused as they stand: { { target, code, text }, ... }.
function Page.read(stored, mode)
    local orders, refused = {}, {}
    if type(stored) ~= "table" or type(stored.orders) ~= "table" then return orders, refused end
    local keys = {}
    for k in pairs(stored.orders) do
        if type(k) == "string" then keys[#keys + 1] = k end
    end
    table.sort(keys)
    for i, key in ipairs(keys) do
        local text = stored.orders[key]
        local sent = type(text) == "string" and #text <= 16 and string.match(text, "^[%dx]*$") and text or ""
        local t = Orders.target(key)
        if #key > 48 or not string.match(key, "^[a-z0-9_.@-]+$") then
            -- a key that cannot be written back safely: left out of the report as well
        elseif i > Orders.MAX then
            refused[#refused + 1] = { target = key, code = "too_many", text = sent }
        elseif stored.mode ~= mode then
            refused[#refused + 1] = { target = key, code = "mode", text = sent }
        elseif not t then
            refused[#refused + 1] = { target = key, code = "bad_target", text = sent }
        else
            local room, why = Orders.room(text)
            if not room then
                refused[#refused + 1] = { target = key, code = why, text = sent }
            else
                t.target, t.w, t.d, t.text = key, room.w, room.d, Orders.size_text(room.w, room.d)
                orders[#orders + 1] = t
            end
        end
    end
    table.sort(orders, function(a, b)
        if a.kind ~= b.kind then return a.kind == "resize" end
        if a.kind == "resize" then return a.n < b.n end
        if a.site ~= b.site then return a.site < b.site end
        return a.door < b.door
    end)
    return orders, refused
end
-- A plan may come with the order for a new home: VCL Studio leaves it in its exchange, waiting under the order's
-- own target ("<building id>@<door>"), since the home has no number yet. Once the game has created the home, the
-- plan is moved to wait for that home, where the player imports it like any project (Link.import).
-- box: the stored exchange (changed in place). Returns true when a plan was moved.
function Page.plan(box, target, id)
    if type(box) ~= "table" or type(box.inbox) ~= "table" or type(target) ~= "string" or type(id) ~= "string" then return false end
    if target == id then return false end
    local p = box.inbox[target]
    if p == nil then return false end
    box.inbox[target] = nil
    if type(p) ~= "table" or type(p.property) ~= "table" then return false end
    p.property.id = id
    box.inbox[id] = p
    return true
end

return require("vcl_memory").page("vcl_remote_orders_more", Page)
