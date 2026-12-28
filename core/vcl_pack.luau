-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL pack: how a project is written in the file the game and VCL Studio share.
-- VISE keeps that file (vise.storage) and refuses to read ALL of it when one of its values holds more than 1024
-- elements (seen on 26 Dec 2026: a plan of 72 pieces next to an export, and the game no longer knew its homes). A
-- project written as it is counts about 7 elements per piece; packed, it is a short table and a few texts:
--   { packed = 1, format, version, property, frame, finish, meta, ... ,
--     items = "1,-4.36,2.42,-1,345,0;...", walls = "-5,3,5,3,-1,h,1.6,0.9;...",
--     doors = "1,1,oak,left,in,0;...", models = "a,b,c",
--     zones = "interior,x,y,hx,hy,angle,zmin,zmax;...", floors = "z,height,name;...", natives = "model,x,y,z,angle;..." }
-- tools/studio_bridge.py reads and writes the same texts. Pure: no game call. Common subset of Luau and Lua 5.1.

local Pack = {}
Pack.LISTS = { "items", "walls", "natives", "doors" }
Pack.NODES = 1024            -- VISE: elements in one value
Pack.TEXT = 16 * 1024        -- VISE: bytes in one text

local concat = table.concat

local function rows_text(rows, most)
    local out = {}
    for i, row in ipairs(rows) do
        local cells = {}
        for k = 1, math.min(#row, most or 100) do cells[k] = tostring(row[k]) end
        out[i] = concat(cells, ",")
    end
    return concat(out, ";")
end

-- raw: the number of the cell that is a name or an identifier, kept letter for letter ("0x0123456789abcdef" read as a
-- number is rounded, and no longer says the same object).
local function text_rows(text, raw)
    local out = {}
    for line in text:gmatch("[^;]+") do
        local row = {}
        for cell in line:gmatch("[^,]+") do row[#row + 1] = #row + 1 ~= raw and tonumber(cell) or cell end
        out[#out + 1] = row
    end
    return out
end

-- A copy of the project with its long lists as texts; the project itself when it is packed already or is not one.
function Pack.close(p)
    if type(p) ~= "table" or p.packed ~= nil or type(p.items) ~= "table" or type(p.models) ~= "table" then return p end
    local q = {}
    for k, v in pairs(p) do q[k] = v end
    q.packed = 1
    q.items, q.models = rows_text(p.items), concat(p.models, ",")
    if type(p.walls) == "table" then q.walls = rows_text(p.walls) end
    if type(p.doors) == "table" then q.doors = rows_text(p.doors) end
    if type(p.natives) == "table" then
        q.natives = {}
        for i, n in ipairs(p.natives) do q.natives[i] = { (tostring(n[1]):gsub("[,;]", " ")), n[2], n[3], n[4], n[5] } end
        q.natives = rows_text(q.natives, 5)
    end
    if type(p.zones) == "table" then
        local z = {}
        for i, a in ipairs(p.zones) do z[i] = { a.kind or "interior", a.x, a.y, a.hx, a.hy, a.angle or 0, a.zmin, a.zmax } end
        q.zones = rows_text(z)
    end
    if type(p.floors) == "table" then
        local f = {}
        for i, a in ipairs(p.floors) do f[i] = { a.z, a.height or 2.8, (tostring(a.name or ("Level " .. i)):gsub("[,;]", " ")) } end
        q.floors = rows_text(f)
    end
    return q
end

-- The project again, or what was given when it is not a packed one (an older file, a damaged value).
function Pack.open(q)
    if type(q) ~= "table" or q.packed ~= 1 then return q end
    local p = {}
    for k, v in pairs(q) do p[k] = v end
    p.packed = nil
    for _, k in ipairs(Pack.LISTS) do
        if type(q[k]) == "string" then p[k] = text_rows(q[k], k == "natives" and 1 or nil) end
    end
    for _, n in ipairs(type(p.natives) == "table" and p.natives or {}) do if type(n) == "table" then n[1] = tostring(n[1]) end end
    if type(q.models) == "string" then
        p.models = {}
        for m in q.models:gmatch("[^,]+") do p.models[#p.models + 1] = m end
    end
    if type(q.zones) == "string" then
        p.zones = {}
        for i, a in ipairs(text_rows(q.zones)) do
            p.zones[i] = { kind = a[1], x = a[2], y = a[3], hx = a[4], hy = a[5], angle = a[6], zmin = a[7], zmax = a[8] }
        end
    end
    if type(q.floors) == "string" then
        p.floors = {}
        for i, a in ipairs(text_rows(q.floors, 3)) do p.floors[i] = { name = tostring(a[3] or ("Level " .. i)), z = a[1], height = a[2] } end
    end
    return p
end

-- How many pieces a project holds, packed or not; nil when it is not a project.
function Pack.count(p)
    if type(p) ~= "table" then return nil end
    if type(p.items) == "table" then return #p.items end
    if type(p.items) ~= "string" then return nil end
    if p.items == "" then return 0 end
    return select(2, p.items:gsub(";", ";")) + 1
end

-- The whole exchange, { outbox, inbox } (vcl_studio_link): packed for the file; opened for the game, which only reads
-- the projects waiting for it (what it exported stays packed).
function Pack.close_box(box)
    if type(box) ~= "table" then return box end
    local out = {}
    for k, v in pairs(box) do out[k] = v end
    for _, side in ipairs({ "inbox", "outbox" }) do
        if type(box[side]) == "table" then
            out[side] = {}
            for id, p in pairs(box[side]) do      -- a damaged entry stays as it is: it must not stop the other homes
                local ok, q = pcall(Pack.close, p)
                out[side][id] = ok and q or p
            end
        end
    end
    return out
end
function Pack.open_box(box)
    if type(box) == "table" and type(box.inbox) == "table" then
        for id, p in pairs(box.inbox) do local ok, q = pcall(Pack.open, p) if ok then box.inbox[id] = q end end
    end
    return box
end

-- Elements of a value, as VISE counts them (each table and each value in it).
function Pack.nodes(v)
    local n = 1
    if type(v) == "table" then for _, x in pairs(v) do n = n + Pack.nodes(x) end end
    return n
end

-- Compositions: { name, items = { { model, x, y, z, angle, flags }, ... } } <-> the same with items as one text.
function Pack.close_group(c)
    if type(c) ~= "table" or type(c.items) ~= "table" then return c end
    return { name = c.name, items = rows_text(c.items) }
end
function Pack.open_group(c)
    if type(c) ~= "table" or type(c.items) ~= "string" then return c end
    local rows = text_rows(c.items)
    for _, r in ipairs(rows) do r[1] = tostring(r[1]) end
    return { name = c.name, items = rows }
end

return Pack
