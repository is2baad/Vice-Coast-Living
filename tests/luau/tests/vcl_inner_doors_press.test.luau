-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Every inner door of the twelve homes and of the Studio's ready-made plans, from both sides, by a player who touches no key but E:
-- he stands before it and looks at it, E opens it, E closes that very door, whatever its neighbours are, and he is never left in the
-- way of the leaf nor in another doorway. As it was played in game on 28 Dec 2026, where the second E opened the neighbour (tower,
-- door 1), and where Jason, whose body goes on a little farther than Lucia's after the gesture, stayed in the arc.
local T = require("vise_test")
local G = require("vcl_geometry")
local Doors = require("vcl_inner_doors")
local W = require("vcl_door_walk")

local ok, fine = pcall(require, "vcl_door_press_fine")         -- by hand: { say, soft (counts, no failure), bare }
fine = ok and fine or {}
W.rest = function() T.wait(0) end
local ticks = 0
local function run(s, seconds, stop)
    for i = 1, math.floor(seconds / 0.05 + 0.5) do
        s.tick(0.05)
        ticks = ticks + 1
        if ticks >= 100 then ticks = 0 T.wait(0) end
        if stop and stop() then return i * 0.05 end
    end
    return nil
end
-- Rooms too small for him beside the way of their leaf: it waits, and says so, until he walks out by himself.
local SMALL = { ["motel 1"] = true, ["sunset 5"] = true, ["signature 3"] = true }
local count = { small = 0, cases = 0, shut = 0, other = 0, waits = 0, steps = 0, hands = 0, kept = 0, slow = 0 }
local function bad(kind, text)
    count[kind] = count[kind] + 1
    if fine.say then fine.say(kind .. "|" .. text) end
    if not fine.soft then T.truthy(false, kind .. ": " .. text) end
end

local function reset(s, open)
    s.keys, s.press, s.d.mine, s.d.said = false, false, nil, nil
    s.p.way, s.p.goal, s.p.fade = nil, nil, nil
    s.d.reach.job, s.d.reach.walk, s.d.reach.owing = nil, nil, false
    s.go(100, 60)
    for _, r in ipairs(s.d.homes.flat.doors) do
        r.move, r.wish, r.held, r.waits, r.solid = nil, nil, nil, false, nil
        local way = r.free[1] >= (r.slides and r.least or Doors.LEAST) and 1 or -1
        r.a = open(r) and way * r.free[way] or 0
        r.item.h = G.norm((r.slides and r.base or r.base + r.turn * r.a) + r.spin)
    end
    s.tick(0.05)
end
-- What the others are, to see that no press goes to one of them.
local function others(s, r)
    local out = {}
    for i, o in ipairs(s.d.homes.flat.doors) do if o ~= r then out[#out + 1] = i .. ":" .. (o.move and "moves" or string.format("%.2f", o.a)) end end
    return table.concat(out, " ")
end

for n, plan in ipairs(W.plans()) do
    T.test("E opens and E closes the same door: " .. plan.id .. (plan.sold and "" or " (plan)"), function()
        local function stuck(r, i, text)
            if SMALL[plan.id .. " " .. i] and (r.wish or r.waits == "player") then count.small = count.small + 1 else bad("waits", text) end
        end
        for _, furnished in ipairs(fine.bare and { true, false } or { true }) do
            for _, who in ipairs({ "lucia", "jason" }) do
                T.wait(0)
                local s = W.new(plan, { furnished = furnished, who = who })
                for k = 1, 25 do s.tick(0.05) if k % 5 == 0 then T.wait(0) end end
                for i, r in ipairs(s.d.homes.flat.doors) do
                    local c, k = math.cos(r.base), math.sin(r.base)
                    for _, side in ipairs({ 1, -1 }) do
                        for m, at in ipairs({ { 0.9, 0 }, { 0.75, 0.2 }, { 1.1, -0.2 } }) do
                            local x, y = r.cx - k * side * at[1] + c * at[2], r.cy + c * side * at[1] + k * at[2]
                            for _, from in ipairs({ "shut", "open" }) do
                                -- The neighbours stand open in one case of two.
                                reset(s, function(o) if o == r then return from == "open" end return (m + side + (who == "jason" and 1 or 0)) % 2 == 0 end)
                                local free = W.gap(r, r.a, x, y) > 0.30 and not s.hit(x, y, x, y, nil, W.HALF)
                                for _, o in ipairs(s.d.homes.flat.doors) do if o ~= r and W.gap(o, o.a, x, y) < Doors.BODY then free = false end end
                                if free then
                                    s.go(x, y) s.look(r.cx, r.cy)
                                    run(s, 0.2)
                                    local name = string.format("%s%s %s door %d side %d %.2f,%.2f from %s", plan.id, furnished and "" or " bare", who, i, side, at[1], at[2], from)
                                    local was, starts, walks = others(s, r), s.p.starts or 0, s.p.walks or 0
                                    if s.d:near(x, y, 50, s.p.heading) and s.hint ~= nil and math.abs(s.hint_x - r.cx) + math.abs(s.hint_y - r.cy) < 2.5 then
                                        local first = r.a
                                        local function press(open)
                                            s.press = true
                                            s.tick(0.05)
                                            return run(s, 6, function() return not r.move and not r.wish and not s.d.reach:active() and (r.a ~= 0) == open end)
                                        end
                                        -- The line is this door's?
                                        local h = r.slides and r.base or r.base + r.turn * r.a
                                        local far = r.slides and r.a + Doors.HANDLE.edge or r.m.w - Doors.HANDLE.edge
                                        local his = math.abs(s.hint_x - r.x - math.cos(h) * far) + math.abs(s.hint_y - r.y - math.sin(h) * far) < 0.05
                                        if his then
                                            count.cases = count.cases + 1
                                            local opened = true
                                            if from == "shut" then
                                                opened = press(true) ~= nil
                                                if not opened then stuck(r, i, name .. " did not open") end
                                                run(s, 0.6)
                                            end
                                            if opened then
                                                local t = press(false)
                                                if others(s, r) ~= was then bad("other", name .. ": " .. was .. " -> " .. others(s, r))
                                                elseif not t then stuck(r, i, string.format("%s: open still, he stands at %.2f,%.2f", name, s.w.player.x - 100, s.w.player.y - 100))
                                                else
                                                    count.shut = count.shut + 1
                                                    if t > 4 then count.slow = count.slow + 1 end
                                                end
                                                for j, o in ipairs(s.d.homes.flat.doors) do
                                                    if o ~= r and W.gap(o, 0, s.w.player.x, s.w.player.y) < 0.15 and W.gap(o, 0, x, y) > 0.4 then bad("kept", name .. ": left in doorway " .. j) end
                                                end
                                            end
                                            count.hands = count.hands + (s.p.starts or 0) - starts
                                            count.steps = count.steps + (s.p.walks or 0) - walks
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
                T.equal(s.d.faults, 0, table.concat(s.logs, "\n"))
            end
        end
    end)
end

T.test("enough of them were pressed", function()
    vise.log(string.format("PRESS|cases %d|shut %d|another door %d|still open %d|room too small %d|left in a doorway %d|steps aside %d|gestures %d|over 4 s %d",
        count.cases, count.shut, count.other, count.waits, count.small, count.kept, count.steps, count.hands, count.slow))
    if not fine.soft then T.truthy(count.cases > 400 and count.hands > 300 and count.steps > 50 and count.shut + count.small == count.cases, count.cases .. " " .. count.hands) end
end)
