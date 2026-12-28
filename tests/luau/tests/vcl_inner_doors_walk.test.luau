-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Every inner door of the twelve homes and of the Studio's ready-made plans, furnished and bare: from every place where the
-- line at the door shows, E opens it, and E closes it, at once or as soon as he has simply walked out of its way.
-- Here one place in FEW, one way of looking at each ; tests/luau/lib/vcl_door_walk.luau says what the player is.
local T = require("vise_test")
local G = require("vcl_geometry")
local Doors = require("vcl_inner_doors")
local W = require("vcl_door_walk")

local ok, fine = pcall(require, "vcl_door_walk_fine")         -- a longer look, by hand: { few, looks, part, parts, say }
fine = ok and fine or {}
local FEW, LOOKS = fine.few or 29, fine.looks or 1
local ticks = 0
local function rest(n) ticks = ticks + n if ticks >= 100 then ticks = 0 T.wait(0) end end
W.rest = function() T.wait(0) end

-- One tick, and what must be true at each.
local function step(s, r, name, dt)
    local solid, x, y = r.solid, s.w.player.x, s.w.player.y
    s.tick(dt or 0.05)
    rest(1)
    if r.solid and not solid then
        T.truthy(W.gap(r, r.a, s.w.player.x, s.w.player.y) >= Doors.BODY - 1e-6, name .. ": made solid on him")
    end
    T.truthy(math.sqrt((s.w.player.x - x) ^ 2 + (s.w.player.y - y) ^ 2) < 0.3, name .. ": he was thrown")
end
local function set(s, r, a)
    r.move, r.wish, r.held, r.waits, r.solid, s.d.said = nil, nil, nil, false, nil, nil
    s.d.reach.job, s.d.reach.walk, s.d.reach.owing, s.p.way, s.p.goal, s.p.fade, s.keys, s.d.mine = nil, nil, false, nil, nil, nil, false, nil
    r.a = a
    s.go(100, 60) s.tick(0.05)
end
-- From the place nearest to where he is, the way to the first place (far: the last) the leaf does not come to on its way to
-- `to`: a list. He does not go through a solid leaf.
local function way_out(s, r, list, by, to, far)
    local from, best = nil, 9
    for _, q in ipairs(list) do
        local d = (q.x - s.w.player.x) ^ 2 + (q.y - s.w.player.y) ^ 2
        if d < best then from, best = q, d end
    end
    if not from then return nil end
    local function clear(q)
        local last = W.gap(r, r.a, q.x, q.y)
        for i = 1, 24 do
            local g = W.gap(r, r.a + (to - r.a) * i / 24, q.x, q.y)
            if g < last - 1e-6 and g < Doors.BODY + 0.02 then return false end
            last = g
        end
        return true
    end
    local queue, came, at, found = { from }, { [from] = from }, 1, nil
    while queue[at] do
        local q = queue[at]
        if at % 60 == 0 then T.wait(0) end
        at = at + 1
        if clear(q) then
            found = q
            if not far then break end
        end
        for _, n in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
            local o = by[q.ix + n[1]] and by[q.ix + n[1]][q.iy + n[2]]
            if o and not came[o] and (r.solid ~= true or W.gap(r, r.a, (o.x + q.x) / 2, (o.y + q.y) / 2) > 0.15) then
                came[o] = q
                queue[#queue + 1] = o
            end
        end
    end
    if not found then return nil end
    local path = { found }
    while came[path[1]] ~= path[1] do table.insert(path, 1, came[path[1]]) end
    return path
end
local function walk(s, r, path, name)
    s.keys = true               -- the player walks: whatever we made his legs do is over
    for _, q in ipairs(path) do
        for _ = 1, 40 do
            local dx, dy = q.x - s.w.player.x, q.y - s.w.player.y
            local d = math.sqrt(dx * dx + dy * dy)
            if d < 0.01 then break end
            local k = math.min(1, W.PACE * 0.05 / d)
            s.p.heading = math.atan2(-dx, dy)
            s.go(s.w.player.x + dx * k, s.w.player.y + dy * k)
            step(s, r, name)
        end
    end
    s.keys = false
end
local function done(s, r) return not r.move and not r.wish and not s.d.reach:active() end

local total = { doors = 0, opened = 0, closed = 0, later = 0, hands = 0, left = 0 }
local function door(s, r, name)
    if not r.usable then total.left = total.left + 1 return end
    total.doors = total.doors + 1
    for _, way in ipairs({ 1, -1 }) do
        if r.free[way] >= (r.slides and r.least or Doors.LEAST) then
            local open = way * r.free[way]
            local n = total.opened + total.closed
            local row = { places = 0, shut = 0, now = 0, later = 0, hands = 0, through = 0 }
            -- To open it: whichever way it goes, all the way, once he has made room if it comes to him. To close it, all open,
            -- and while it still opens, half way there.
            for _, from in ipairs({ 0, open, open / 2 }) do
                local list, by = W.places(s, r, from, 2.75)
                local hx, hy, ex, ey = W.leaf(r, from)
                -- Its handle, where the line is drawn.
                if r.slides then ex, ey = hx, hy else ex, ey = ex + (hx - ex) * Doors.HANDLE.edge / r.m.w, ey + (hy - ey) * Doors.HANDLE.edge / r.m.w end
                for i, q in ipairs(list) do
                    if i % 60 == 0 then T.wait(0) end
                    for look = 1, LOOKS do
                        local pick = (i + n + look + (from == 0 and 0 or 1)) % FEW == 0
                        if pick then
                            set(s, r, from)
                            s.go(q.x, q.y)
                            if from == open / 2 then r.move = { from = from, to = open, t = 0, time = 0.4 } end
                            -- He looks at the handle, at the opening, then anywhere.
                            if (i + look) % 3 == 0 then s.look(ex, ey) elseif (i + look) % 3 == 1 then s.look(r.cx, r.cy) else s.p.heading = (i * 7 + look) % 8 * math.pi / 4 end
                            local h0, starts = s.p.heading, s.p.starts or 0
                            s.p.jump, s.p.spin = nil, nil
                            s.tick(0)
                            local mine = s.hint ~= nil and math.abs(s.hint_x - ex) + math.abs(s.hint_y - ey) < (r.slides and 0.2 or 0.02)
                            if mine then
                                local at = string.format("%s from %.0f at %.2f,%.2f look %.0f", name, math.deg(from), q.x - r.cx, q.y - r.cy, math.deg(h0))
                                T.equal(s.hint, from == 0 and "E   Open the door" or "E   Close the door", at)
                                row.places = row.places + 1
                                s.press = true
                                step(s, r, at, 0)               -- (the same tick again: the key is for the door of the line)
                                T.truthy(s.hint ~= "Something is in the way of the door", at .. ": refused")
                                local later = r.wish ~= nil and r.wish.who ~= nil
                                for _ = 1, 50 do
                                    if done(s, r) or not s.d.reach:active() and (r.waits or r.wish and r.wish.who) then break end
                                    step(s, r, at)
                                end
                                local gesture = (s.p.starts or 0) > starts
                                if gesture then
                                    row.hands = row.hands + 1
                                    T.truthy((s.p.jump or 0) < 0.25 and (s.p.spin or 0) < math.rad(30), at .. ": an abrupt move " .. tostring(s.p.jump) .. " " .. tostring(s.p.spin))
                                end
                                if not done(s, r) then
                                    local to = from == 0 and (r.move and r.move.to or open) or 0
                                    local path = way_out(s, r, list, by, to, (i + look) % 2 == 0)
                                    if not path and r.solid ~= true then
                                        -- A room too small for the door to pass him: he goes out through the leaf that waits.
                                        local wide, wby = W.places(s, r, to, 2.75)
                                        path = way_out(s, r, wide, wby, to, true)
                                        row.through = row.through + 1
                                    end
                                    T.truthy(path ~= nil, at .. ": nowhere to go")
                                    walk(s, r, path, at)
                                    for _ = 1, 60 do if done(s, r) then break end step(s, r, at) end
                                end
                                step(s, r, at) step(s, r, at)
                                if from == 0 then
                                    T.truthy(math.abs(r.a) >= (r.slides and r.least or Doors.LEAST) and not r.move, at .. ": not open: " .. r.a)
                                    total.opened = total.opened + 1
                                else
                                    T.truthy(r.a == 0 and not r.move, at .. ": not shut: " .. r.a)
                                    if not r.solid then             -- only while he leans on it
                                        T.truthy(W.gap(r, 0, s.w.player.x, s.w.player.y) < Doors.BODY, at .. ": not solid")
                                        s.go(100, 60) s.tick(0.05)
                                    end
                                    T.equal(s.w.objects[r.handle].solid, true, at)
                                    total.closed = total.closed + 1
                                    row.shut = row.shut + 1
                                    if later then row.later, total.later = row.later + 1, total.later + 1 else row.now = row.now + 1 end
                                end
                            end
                        end
                    end
                end
            end
            set(s, r, 0)
            total.hands = total.hands + row.hands
            if fine.say then fine.say(string.format("%s|%s|%s|%s|to %.0f|presses %d|shut %d|at once %d|later %d|hands %d|through %d", name, r.door.model, r.door.hinge, r.door.swing, math.deg(open), row.places, row.shut, row.now, row.later, row.hands, row.through)) end
        end
    end
end

for n, plan in ipairs(W.plans()) do
    if (n - 1) % (fine.parts or 1) == (fine.part or 0) then
        T.test("every inner door opens and closes from every place: " .. plan.id .. (plan.sold and "" or " (plan)"), function()
            for _, furnished in ipairs({ true, false }) do
                T.wait(0)
                local s = W.new(plan, { furnished = furnished })
                for k = 1, 25 do s.tick(0.05) if k % 5 == 0 then T.wait(0) end end
                local home, wanted = s.d.homes.flat, 0
                for _, w in ipairs(home.plan) do for _, o in ipairs(w.openings) do if o.door then wanted = wanted + 1 end end end
                T.equal(#home.doors, wanted, "every door is hung")
                for i, r in ipairs(home.doors) do
                    T.truthy(r.usable, plan.id .. " " .. i .. ": left out")
                    door(s, r, plan.id .. (furnished and " furnished " or " bare ") .. i)
                end
                T.equal(s.d.faults, 0, table.concat(s.logs, "\n"))
            end
        end)
    end
end

T.test("enough of them were tried", function()
    if not fine.say then T.truthy(total.doors > 90 and total.opened > 140 and total.closed > 500 and total.later > 30 and total.hands > 150,
        string.format("doors %d opened %d closed %d later %d hands %d", total.doors, total.opened, total.closed, total.later, total.hands)) end
    vise.log(string.format("WALK|doors %d|opened %d|closed %d|later %d|hands %d|left out %d", total.doors, total.opened, total.closed, total.later, total.hands, total.left))
end)
