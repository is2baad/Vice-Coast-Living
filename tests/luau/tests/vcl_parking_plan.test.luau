-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Parking plans: closed rooms a car can cross, budgets, what the check says, the text. No game.
local T = require("vise_test")
local Plan = require("vcl_parking_plan")
local Data = require("vcl_parking_plan_data")
local Shell = require("vcl_shell")

local abs, sin, cos, max, min = math.abs, math.sin, math.cos, math.max, math.min
local ORIGIN = { x = 0, y = 0, z = 0, heading = 0 }
local KIT = { repair = true, paint = true, custom = true }
local BY = {}
for _, m in pairs(Data.MODELS) do BY[m.model] = m end

local function rest() vise.wait(0) end           -- the next tick: one may not take more than 120,000 steps
-- The whole check, a step per tick as in the game.
local function check(plan)
    local c = Plan.checker(plan)
    while not c:step() do rest() end
    return c.ok, c.list
end
local function near(a, b, eps) return abs(a - b) <= (eps or 1e-6) end
local function each(f) for _, id in ipairs(Plan.presets()) do f(id, Plan.get(id)) rest() end end
local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end
-- The box of a piece in the room: lowest and highest x, y, z (turned as the game does: roll, then pitch, then heading).
local function box(p)
    local m = BY[p.model]
    local lo, hi = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
    local r, t, h = p.roll or 0, p.pitch or 0, p.heading
    for i = 0, 7 do
        local x = i % 2 == 0 and m.lo[1] or m.hi[1]
        local y = math.floor(i / 2) % 2 == 0 and m.lo[2] or m.hi[2]
        local z = i < 4 and m.lo[3] or m.hi[3]
        local x2, z2 = x * cos(r) + z * sin(r), -x * sin(r) + z * cos(r)
        local y3, z3 = y * cos(t) - z2 * sin(t), y * sin(t) + z2 * cos(t)
        local at = { p.x + x2 * cos(h) - y3 * sin(h), p.y + x2 * sin(h) + y3 * cos(h), p.z + z3 }
        for k = 1, 3 do lo[k], hi[k] = min(lo[k], at[k]), max(hi[k], at[k]) end
    end
    return lo, hi
end
-- Where a point is on the clean face of a panel laid flat: true when it is on it.
local function on_panel(p, x, y)
    local s = BY[p.model].seen
    local dx, dy, h = x - p.x, y - p.y, p.heading
    local along, up = -dx * sin(h) + dy * cos(h), -(dx * cos(h) + dy * sin(h))
    return along >= s[1] - 1e-6 and along <= s[2] + 1e-6 and up >= s[3] - 1e-6 and up <= s[4] + 1e-6
end

T.test("the axes are those of vcl_shell", function()
    local f = { x = 12, y = -40, z = -63, heading = 0.7 }
    local x, y, z = Shell.world(Shell.axes(f), 2, 3, 1)
    local u, v, w = Plan.world(Plan.axes(f), 2, 3, 1)
    T.truthy(near(x, u) and near(y, v) and near(z, w), "the same point")
    local plan = Plan.get("compact4")
    local spots = Plan.spots(plan, f)
    local a, b, c, h = Plan.at(plan, f, plan.bays[2])
    T.truthy(#spots == 4 and spots[2].n == 2 and near(spots[2].x, a) and near(spots[2].y, b) and near(spots[2].z, c) and near(spots[2].h, h), "a place is at its point")
    T.truthy(near(h, 0.7), "its nose to the back")
end)

T.test("ten presets, each one good, each within its budget", function()
    local ids = Plan.presets()
    T.equal(table.concat(ids, " "), "compact4 modern8 luxury12 hotel20 industrial6 collector10 single1 double2 triple3 workshop2")
    -- (its name says the ordinary places ; four of them have a workshop bay more, which is the last number)
    local places = { compact4 = 4, modern8 = 8, luxury12 = 13, hotel20 = 20, industrial6 = 7, collector10 = 11, single1 = 1, double2 = 2, triple3 = 4, workshop2 = 2 }
    each(function(id, plan)
        T.equal(#plan.bays, places[id], id)
        local good, list = check(plan)
        T.truthy(good and #list == 0, id .. ": " .. (list[1] and list[1].text or ""))
        local n = #Plan.pieces(plan, ORIGIN, { kit = KIT })
        T.truthy(n < Plan.most(#plan.bays), id .. ": " .. n .. " objects")
        for i, b in ipairs(plan.bays) do T.equal(b.n, i, id .. ": places are numbered in order") end
    end)
    T.equal(Plan.get("nothing"), nil)
end)

T.test("the floor has no hole and no step a wheel would feel", function()
    each(function(id, plan)
        local floors = {}
        for _, p in ipairs(Plan.pieces(plan, ORIGIN, { cabin = false, lobby = false })) do if p.kind == "floor" then floors[#floors + 1] = p end end
        local x = -plan.w / 2
        while x <= plan.w / 2 do
            local y = 0
            while y <= plan.d do
                local best
                for _, p in ipairs(floors) do
                    if on_panel(p, x, y) then best = max(best or -9, p.z + BY[p.model].proud) end
                end
                if not best or abs(best) > 0.006 then error(string.format("%s: floor at %.2f %.2f: %s", id, x, y, tostring(best))) end
                y = y + 0.37
            end
            x = x + 0.37
            rest()
        end
    end)
end)

T.test("nothing on the floor is higher than 1 cm, but the kerb under the noses", function()
    each(function(id, plan)
        for _, p in ipairs(Plan.pieces(plan, ORIGIN, { kit = KIT })) do
            local lo, hi = { 0, 0, 0 }, { 0, 0, 0 }
            if BY[p.model] then lo, hi = box(p) end         -- (painted skins are not of the table)
            if p.kind == "line" or (p.kind == "decor" and hi[3] < 0.2) then T.truthy(hi[3] <= 0.01, id .. ": " .. p.model .. " " .. hi[3]) end
            if p.kind == "kerb" then T.truthy(hi[3] <= 0.105 and hi[3] > 0.08, id .. ": kerb " .. hi[3]) end
            if p.kind == "lamp" or p.kind == "decor" then T.truthy(lo[3] < 2 or lo[3] >= 2.05, id .. ": " .. p.model .. " hangs too low: " .. lo[3]) end
        end
        for _, l in ipairs(Plan.lights(plan, ORIGIN)) do T.truthy(l.z <= plan.h + 1e-6 and l.glow[1] > 0, id .. ": a lamp under the ceiling") end
    end)
end)

T.test("the walls are closed, but for the gate and the lift ; a private garage has a door hung on its wall instead", function()
    each(function(id, plan)
        local walls = {}
        for _, p in ipairs(Plan.pieces(plan, ORIGIN, { cabin = false, lobby = false })) do
            if p.kind == "wall" then local lo, hi = box(p) walls[#walls + 1] = { lo, hi } end
        end
        local turns = 0
        local function shut(x, y, z)
            for _, b in ipairs(walls) do
                if x >= b[1][1] - 0.001 and x <= b[2][1] + 0.001 and y >= b[1][2] - 0.001 and y <= b[2][2] + 0.001 and z >= b[1][3] and z <= b[2][3] then return true end
            end
            return false
        end
        local gate_name, gate_at = Plan.edge(plan, plan.gate)
        local lift_name, lift_at = Plan.edge(plan, plan.lift)
        T.truthy(gate_name and lift_name, id .. ": both stand in a wall")
        for name, long in pairs({ front = plan.w, right = plan.d, back = plan.w, left = plan.d }) do
            local s = 0.05
            while s < long do
                local x, y
                if name == "front" then x, y = -plan.w / 2 + s, -0.1 elseif name == "right" then x, y = plan.w / 2 + 0.1, s
                elseif name == "back" then x, y = plan.w / 2 - s, plan.d + 0.1 else x, y = -plan.w / 2 - 0.1, plan.d - s end
                local open = name == gate_name and abs(s - gate_at) < plan.gate.w / 2 - 0.03
                local door = plan.kind ~= "private" and name == lift_name and abs(s - lift_at) < Plan.DOORWAY.w / 2 - 0.03
                local edge = name == gate_name and abs(abs(s - gate_at) - plan.gate.w / 2) <= 0.03 or plan.kind ~= "private" and name == lift_name and abs(abs(s - lift_at) - Plan.DOORWAY.w / 2) <= 0.03
                if not edge then
                    for _, z in ipairs({ 0.1, 1.2, 2.1, 2.9 }) do
                        local want = not (open or door and z < 2.2)
                        if shut(x, y, z) ~= want then error(string.format("%s: %s wall at %.2f, %.1f m high: %s", id, name, s, z, want and "a hole" or "blocked")) end
                    end
                end
                s, turns = s + 0.11, turns + 1
                if turns % 10 == 0 then rest() end
            end
        end
    end)
end)

T.test("the look of a plan: six, and none like another", function()
    local seen, n = {}, 0
    for id in pairs(Data.LOOKS) do
        local plan = copy(Plan.get("compact4"))
        plan.look = id
        local models = {}
        for _, p in ipairs(Plan.pieces(plan, ORIGIN)) do models[p.model .. (p.tint or "")] = true end
        local list = {}
        for m in pairs(models) do list[#list + 1] = m end
        table.sort(list)
        local text = table.concat(list, " ")
        T.truthy(not seen[text], id .. " looks like " .. tostring(seen[text]))
        seen[text], n = id, n + 1
    end
    T.equal(n, 6)
end)

T.test("the equipment comes when it is bought, and stays in its corner", function()
    each(function(id, plan)
        local without = #Plan.pieces(plan, ORIGIN)
        for name, z in pairs(plan.kit or {}) do
            local list = Plan.pieces(plan, ORIGIN, { kit = { [name] = true } })
            T.equal(#list - without, #Data.KIT[name], id .. " " .. name)
            local h = math.rad(z.yaw)
            for _, p in ipairs(list) do
                if p.kind == "kit" then
                    local lo, hi = box(p)
                    for _, c in ipairs({ { lo[1], lo[2] }, { lo[1], hi[2] }, { hi[1], lo[2] }, { hi[1], hi[2] } }) do
                        local dx, dy = c[1] - z.x, c[2] - z.y
                        local out, along = -dx * sin(h) + dy * cos(h), dx * cos(h) + dy * sin(h)
                        T.truthy(out > -0.001 and out <= 1.02 and abs(along) <= 1.21, string.format("%s %s: %s %.2f %.2f", id, name, p.model, along, out))
                    end
                    T.truthy(lo[3] > -0.01, "on the floor or on something")
                end
            end
        end
    end)
end)

T.test("what must stand before a car comes in is said", function()
    local must = { floor = true, ceiling = true, wall = true, pillar = true, gate = true }
    for _, p in ipairs(Plan.pieces(Plan.get("hotel20"), ORIGIN)) do
        T.equal(p.must == true, must[p.kind] == true, p.kind)
        T.truthy(type(p.model) == "string" and type(p.lift) == "number" and p.lift >= -0.6, p.model)
    end
end)

T.test("a private garage: a door that opens nowhere else than on the wall, and nothing of a lift", function()
    each(function(id, plan)
        local function kinds(opts)
            local n = {}
            for _, p in ipairs(Plan.pieces(plan, ORIGIN, opts)) do n[p.kind] = (n[p.kind] or 0) + 1 end
            return n
        end
        local own, door, lift = kinds(), kinds({ door = true, cabin = false }), kinds({ door = false, cabin = false })
        T.equal(own.door or 0, plan.kind == "private" and 2 or 0, id)
        T.truthy(plan.kind ~= "private" or not own.lift_door and not own.cabin, id)
        -- (a house may have a plan of another kind, drawn in the Studio, and the other way round: who builds says it)
        T.truthy(door.door == 2 and not door.frame and not door.lift_door, id)
        T.truthy(not lift.door and lift.frame == 1, id)
    end)
end)

T.test("a cabin of somebody else: an open doorway with a frame", function()
    local with, frame = 0, 0
    for _, p in ipairs(Plan.pieces(Plan.get("compact4"), ORIGIN, { cabin = false })) do
        if p.kind == "lift_door" or p.kind == "cabin" then with = with + 1 end
        if p.kind == "frame" then frame = frame + 1 end
    end
    T.equal(with, 0)
    T.equal(frame, 1)
end)

local function codes(plan)
    local good, list = check(plan)
    local out, seen = {}, {}
    for _, c in ipairs(list) do
        T.truthy(Plan.TEXTS[c.code] and #c.text > 10, "a sentence for " .. c.code)
        if not seen[c.code] then seen[c.code] = true out[#out + 1] = c.code end
    end
    T.equal(good, #list == 0)
    table.sort(out)
    return table.concat(out, " "), list
end

T.test("the check: each code when it is its turn", function()
    local function with(id, f) local p = copy(Plan.get(id)) f(p) return codes(p) end
    -- (compact4 has its three stations since the workshop dressing: the place moved to the wall stands on one of them, and is told so too)
    T.equal(with("compact4", function(p) p.bays[1].x = -7.4 end), "kit_blocks no_drive_way outside")
    T.equal(with("compact4", function(p) p.kit, p.bays[1].x = nil, -7.4 end), "no_drive_way outside")
    T.equal(with("compact4", function(p) p.bays[2].x = -3.1 end), "bays_overlap no_drive_way")
    T.equal(with("compact4", function(p) p.walls[1] = { 1.3, 5, 1.3, 11.4 } end), "bay_through_wall no_drive_way")
    T.equal(with("compact4", function(p) p.pillars[3] = { x = 1.3, y = 8 } end), "no_drive_way pillar_in_bay")
    T.equal(with("compact4", function(p) p.h = 2.5 end), "low")
    T.equal(with("compact4", function(p) p.gate = nil end), "lift_unreachable no_gate")
    T.equal(with("compact4", function(p) p.gate.x = -4 end), "no_gate")
    T.equal(with("compact4", function(p) p.gate.w = 2.6 end), "gate_narrow")
    T.equal(with("compact4", function(p) p.lift = nil end), "lift_unreachable")
    T.equal(with("compact4", function(p) p.lift = { x = -7.65, y = 4.4, yaw = 270 } end), "lift_unreachable")
    T.equal(with("workshop2", function(p) p.kit.paint.y = 11 end), "kit_blocks")
local many = with("hotel20", function(p) p.w, p.d, p.gate.x, p.lift.x, p.look = 46.9, 43, -23.45, 23.45, "luxury" end)
    T.truthy(many:find("too_many_objects", 1, true), many)
end)

T.test("a wall on the way: no car goes through it", function()
    local p = copy(Plan.get("compact4"))
    p.kit = nil                                             -- (the wall further down shuts the corner of the repairs off, which is another fault)
    p.walls[1] = { -1, 0, -1, 6 }
    local _, list = codes(p)
    local shut = {}
    for _, c in ipairs(list) do if c.code == "no_drive_way" then shut[c.n] = true end end
    T.truthy(shut[3] and shut[4], "the places behind the wall")
    p.walls[1] = { 5.6, 7.4, 5.6, 11.4 }
    T.equal((codes(p)), "", "a wall that is in nobody's way")
end)

T.test("the check bit by bit gives the same as at once", function()
    local plan = copy(Plan.get("modern8"))
    plan.walls[1] = { 0, 5.4, 0, 11.2 }
    local c, steps = Plan.checker(plan), 0
    repeat steps = steps + 1 rest() until c:step(15) or steps > 900
    local _, list = check(plan)
    T.truthy(steps > 5 and steps < 900, steps .. " steps")
    T.equal(#c.list, #list)
    for i, r in ipairs(list) do T.truthy(r.code == c.list[i].code and r.n == c.list[i].n, "the same, in the same order") end
end)

T.test("the text: there and back", function()
    each(function(id, plan)
        local text = Plan.encode(plan)
        T.truthy(#text < 760 and not text:find("[^\32-\126]"), id .. ": " .. #text)
        local back = Plan.decode(text)
        T.equal(Plan.encode(back), text, id)
        T.equal(#Plan.pieces(back, ORIGIN, { kit = KIT }), #Plan.pieces(plan, ORIGIN, { kit = KIT }), id)
        T.truthy(near(back.bays[1].x, plan.bays[1].x) and back.look == plan.look and back.kind == plan.kind, id)
    end)
    local p = copy(Plan.get("modern8"))
    p.lamps, p.items, p.name = { { x = -2, y = 8.3 } }, { { "bollard", 6.8, 6.6, 0, 45 } }, "My | own; place"
    local back = Plan.decode(Plan.encode(p))
    T.truthy(#back.lamps == 1 and back.items[1][1] == "bollard" and back.items[1][5] == 45, "lamps and items")
    T.equal(back.name, "My  own place")
end)

T.test("a damaged text is refused, whatever was damaged", function()
    local text = Plan.encode(Plan.get("compact4"))
    for i = 1, #text do
        local c = text:sub(i, i) == "7" and "8" or "7"
        local plan, why = Plan.decode(text:sub(1, i - 1) .. c .. text:sub(i + 1))
        T.truthy(plan == nil and (why == "unreadable" or why == "version"), "character " .. i)
        T.equal(Plan.decode(text:sub(1, i - 1)), nil, "cut at " .. i)
        if i % 8 == 0 then rest() end
    end
    local _, why = Plan.decode((text:gsub("^VP1", "VP2")))
    T.equal(why, "version")
    _, why = Plan.decode(text .. ("0"):rep(5000))
    T.equal(why, "too_big")
    for _, v in ipairs({ 5, "", "nothing", "VP1|", {} }) do T.equal(Plan.decode(v), nil) end
end)
