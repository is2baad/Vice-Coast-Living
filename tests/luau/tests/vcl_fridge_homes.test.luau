-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The fridge, model by model and home by home: with the real sizes of the catalogue and the furniture of the homes that are sold.
local T = require("vise_test")
local Fridge = require("vcl_fridge")
local world = require("vcl_fridge_world")

-- What stands in a home, as boxes, and a ray between them: { x, y, h, lo, hi }.
local function hit(boxes, ax, ay, az, bx, by, bz)
    local n = math.max(1, math.ceil(math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2) / 0.05))
    for i = 0, n do
        local x, y, z = ax + (bx - ax) * i / n, ay + (by - ay) * i / n, az + (bz - az) * i / n
        for _, b in ipairs(boxes) do
            local cs, sn, dx, dy = math.cos(b.h), math.sin(b.h), x - b.x, y - b.y
            local lx, ly, lz = dx * cs + dy * sn, dy * cs - dx * sn, z - b.z
            if lx > b.lo[1] and lx < b.hi[1] and ly > b.lo[2] and ly < b.hi[2] and lz > b.lo[3] and lz < b.hi[3] then return x, y, z, b end
        end
    end
    return nil
end
local Data = require("vcl_furniture_data")
local function box_of(model) return Data.find(model) or Data.find(string.sub(model, 1, -2) .. "*") end

T.test("every fridge of the catalogue, every thing in it: he ends before its real front, never in it, with the thing in his hand, and free", function()
    local models = {}
    for _, cat in ipairs(Data.categories) do
        for _, sub in ipairs(cat.subs) do
            if cat.id == "kitchen" or string.find(sub.id, "fridge", 1, true) or string.find(sub.id, "bar", 1, true) then
                for _, e in ipairs(Data.entries(cat, sub)) do
                    for _, m in ipairs(e.models) do if Fridge.shape(m) then models[#models + 1] = { m, e } end end
                end
            end
        end
        T.wait(1)
    end
    T.truthy(#models >= 20, "fridges in the catalogue: " .. #models)
    for _, q in ipairs(models) do
        local s = Fridge.shape(q[1])
        T.near(s.front, -q[2].bb_min[2], 0.03, q[1] .. " front")
        for n, item in ipairs(Fridge.ITEMS) do
            for _, who in ipairs({ "jason", "lucia" }) do
                local w = world({ model = q[1] })
                w.who, w.y, w.fridge.pick = who, -s.front - 0.9, n
                w.press()
                local held
                w.until_(function() held = held or w.hand return w.stage() == nil end)
                local name = q[1] .. " " .. item.key .. " " .. who
                T.truthy(w.has("|" .. item.key .. "|done"), name)
                T.equal(held, item.models[1], name)
                T.truthy(w.nearest and w.nearest > 0.5, name .. " " .. tostring(w.nearest))
                T.truthy(math.abs(w.x) <= s.half, name)
                w.run(1) w.free(name)
            end
        end
        T.wait(1)
    end
end)

T.test("the fridges of the twelve homes: there is room for him before each, and he takes something", function()
    local Listings = require("vcl_listings")
    local homes, fridges, opens = 0, 0, 0
    for _, home in ipairs(Listings.list()) do
        homes += 1
        local boxes, at = {}, nil
        for _, it in ipairs(Listings.pieces((Listings.packed(home.id)))) do
            local e = box_of(it.model)
            if e then
                local b = { x = it.x, y = it.y, z = it.z, h = it.h, lo = e.bb_min, hi = e.bb_max, model = it.model }
                boxes[#boxes + 1] = b
                if Fridge.shape(it.model) then at = b end
            end
        end
        -- The four walls.
        for _, r in ipairs({ { 0, -0.5, home.w, 1 }, { 0, home.d + 0.5, home.w, 1 }, { -home.w / 2 - 0.5, home.d / 2, 1, home.d }, { home.w / 2 + 0.5, home.d / 2, 1, home.d } }) do
            boxes[#boxes + 1] = { x = r[1], y = r[2], z = -1, h = 0, lo = { -r[3] / 2, -r[4] / 2, 0 }, hi = { r[3] / 2, r[4] / 2, 3 }, model = "wall" }
        end
        if at then
            fridges += 1
            local s = Fridge.shape(at.model)
            local w = world({ model = at.model, joint = 10, ray = function(...) return hit(boxes, ...) end })
            w.pieces[1].x, w.pieces[1].y, w.pieces[1].z, w.pieces[1].h = at.x, at.y, at.z, at.h
            local function before(x, y) return at.x + x * math.cos(at.h) - y * math.sin(at.h), at.y + x * math.sin(at.h) + y * math.cos(at.h) end
            local function inside(x, y, z)
                for i = 0, 7 do
                    for _, up in ipairs({ -0.6, 0.2 }) do
                        local px, py = x + 0.28 * math.cos(i * math.pi / 4), y + 0.28 * math.sin(i * math.pi / 4)
                        local _, _, _, b = hit(boxes, px, py, z + up, px, py, z + up)
                        if b then return b.model end
                    end
                end
                return nil
            end
            -- From every place before it where a body has room, each 0.6 m.
            local from, moved, opened = 0, 0, 0
            for side = -1.2, 1.2, 0.6 do
                for gap = 0.45, 1.05, 0.6 do
                    w.z = at.z + 1
                    local x0, y0 = before(side, -s.front - gap)
                    if not inside(x0, y0, w.z) then
                        w.x, w.y = x0, y0
                        local fx, fy = before(math.max(-s.half, math.min(s.half, side)), -s.front)
                        w.h = math.atan2(-(fx - x0), fy - y0)
                        w.lines, w.widest = {}, nil
                        w.press()
                        if w.fridge.job then
                            from += 1
                            local where = string.format("%s from %.1f %.2f", home.id, side, gap)
                            local tx, ty, seen_x, seen_y
                            w.until_(function()
                                if w.stage() == "enter" then tx, ty = w.x, w.y end
                                -- The step he takes out of the way of the door puts him in nothing.
                                if w.ratio > 0 and (w.x ~= seen_x or w.y ~= seen_y) then
                                    seen_x, seen_y = w.x, w.y
                                    T.equal(inside(w.x, w.y, w.z), nil, where)
                                end
                                return w.stage() == nil
                            end)
                            if w.widest then opened += 1 end
                            T.truthy(w.has("|soda|done"), where)
                            T.equal(inside(tx, ty, w.z), nil, where)
                            if math.abs(tx - x0) + math.abs(ty - y0) > 0.02 then moved += 1 end
                            w.run(1) w.free(where)
                        end
                    end
                    T.wait(1)
                end
            end
            if opened > 0 then opens += 1 end
            vise.log(home.id .. " " .. at.model .. ": the door opens from " .. opened .. " of " .. from)
            T.truthy(from >= 2, home.id .. ": offered from " .. from)
            -- In the penthouse the chairs of the table stand 0.41 m before it: he takes it from where he is.
            if home.id ~= "penthouse" then T.truthy(moved * 2 > from, home.id .. ": brought before it from " .. moved .. " of " .. from) end
        end
        T.wait(2)
    end
    T.equal(homes, 12) T.truthy(fridges >= 11, "homes with a fridge: " .. fridges)
    T.truthy(opens >= 8, "homes whose fridge opens: " .. opens)
end)
