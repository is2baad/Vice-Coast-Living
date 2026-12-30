-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL parking safety: nobody, and no car, stays where a level has no floor. A part of vcl_parking, apart because of the size of its file: called
-- with its table, it adds to it.
--   HIM      whoever falls under the town, at any time, is brought back to the nearest entrance, with the car he drives (P:_falls).
--            He may come there by a save, another character, a death, or the game itself: how does not matter here.
--   HIS CARS the garages take theirs home (vcl_garage, G.VOID). One they cannot take in time is held, never let go over nothing (P:_hold_rest).
--   OTHERS   a car he left on a level waits there, held (P:_empty). The game may take it away when he is far and put it back under another
--            handle, held by nobody: it is looked for when he comes near again (P:_net).
--   ANOTHER CHARACTER  taken in the middle of a passage: the passage ends, who plays now is not moved (P:_who).
-- A question the game does not answer (nil) changes nothing. Common subset of Luau and Lua 5.1.

local Shell = require("vcl_shell")
local sqrt, abs, max, huge = math.sqrt, math.abs, math.max, math.huge
local function flat(ax, ay, bx, by) return sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end
-- The parking of a level: itself, or the one of its building when it is a lobby.
local function base(pk) return pk and pk.of or pk end

return function(P)

P.VOID = -45                -- metres: the highest level is at -64, no street is that low
P.LOOKS = 0.5               -- seconds between two looks at how he falls
P.DROP = 2                  -- metres in that time: he falls, he does not dive
P.LOST = 20                 -- seconds the street may take to answer when there is nowhere to go back to
P.JUMP = 12                 -- metres in one tick, by nobody of ours: another place altogether
P.AGAIN = 150             -- metres: past these, a parking with water all round is looked at again
P.NET = { every = 2, near = 120, down = 40, r = 60, first = 3, gone = 10, ghost = 8 }      -- cars under a level: how often, from where, how deep they are looked for
-- ghost: seconds a hidden car that nobody knows must STAY hidden before it is taken away. A car that the game has just put there is hidden
-- for a moment too, and may be his: seen in the game on 30 Dec 2026, one of half a second was taken away.

-- WHAT IS HELD OVER A FLOOR THAT WENT ----------------------------------------------------------------------------------------------
function P:_hold_on(e)
    self.catch, self.caught = self.catch or self.clock, e or false
    if e then self.o.port.hold(e, true) else self.o.travel.hold(true) end
end
-- Let go: what was held, whatever he sits in now.
function P:_let_go()
    if not self.catch then return end
    local e = self.caught
    self.catch, self.caught = nil, nil
    if not e then self.o.travel.hold(false) elseif self.o.port.exists(e) then self.o.port.hold(e, false) end
end

-- HIM ----------------------------------------------------------------------------------------------------------------------------------
-- The entrance that is the nearest to him ; sure: he is under (or beside) a level of ours.
function P:_nearest(x, y)
    local best, at, sure = nil, huge, false
    for _, pk in ipairs(self.list) do
        local f, wide = pk.frame, P.WIDE + 2 * P.ASIDE.step * P.ASIDE.rings
        local far = flat(f.x, f.y, x, y)
        if far < at then best, at, sure = pk, far, Shell.inside(f, pk.plan.w, pk.plan.d, x, y, f.z + 1, wide) end
    end
    if best then return best, sure end
    -- No entrance is known: the door of a home.
    for _, r in ipairs(self.o.homes() or {}) do
        local h = r.home
        local far = flat(h.x, h.y, x, y)
        if far < at and not h.place then
            local s = { x = h.x, y = h.y, z = h.z - Shell.STAND, h = h.heading }
            best, at = { key = "street", id = "street", site = { access = s, foot = s }, plan = { w = 1, d = 1, level = 1 }, frame = { x = h.x, y = h.y, z = -1000, heading = 0 }, rows = {}, homes = {} }, far
        end
    end
    return best, false
end
-- Every tick, also when nothing here is his: one comparison as long as he is over the ground.
function P:_falls(dt)
    local R = self.o.remote
    local x, y, z = self.o.travel.where()
    if type(z) ~= "number" or z > P.VOID or self.trip or self.inside or R and (R.inside or R.job) then
        if self.fall then self.fall = nil end           -- (nil written where nothing is: a new block of 1 KiB, at every tick)
        return false
    end
    local port, f = self.o.port, self.fall
    if not f then f = { z = z, t = 0, n = 0 } self.fall = f return false end
    f.t = f.t + dt
    if f.t < P.LOOKS then return false end
    local e = port.driving()
    local falls = f.z - z >= P.DROP * f.t / P.LOOKS
    f.n, f.z, f.t = falls and f.n + 1 or 0, z, 0
    -- (in a car that is held below: he does not fall, and does not come out either)
    local kept = false
    for _, list in pairs(self.stored) do kept = kept or e ~= nil and list[e] ~= nil end
    if not kept and f.n == 0 or not port.alive() or port.wades and port.wades(e) then return false end
    local pk, sure = self:_nearest(x, y)
    if not pk or not kept and not sure and (f.n < 2 or port.water and port.water(x, y, z) and not self:_over_street(x, y)) then return false end
    -- (a room of the game that deep has a floor, and a mission may drop him where it wants)
    if not kept and not sure and (port.mission() or port.ray(x, y, z, x, y, z - 30) ~= nil) then return false end
    self.fall = nil
    self.log(string.format("VCL|PARKING|FELL|%s|z=%.0f", pk.key, z))
    for _, list in pairs(self.stored) do if e then list[e] = nil end end
    self:_rescue(pk, "You were under the town. You are back in the street.")
    return true
end
-- Is there ground of the town over this point? (the water of a pool under a street is no sea)
function P:_over_street(x, y)
    local _, _, g = self.o.port.ray(x, y, 60, x, y, -20)
    return g ~= nil
end

-- Another character is played now, or the game has put him elsewhere in the middle of a passage of ours. True: that passage is over.
function P:_who(x, y, z)
    local port, was, at = self.o.port, self.who, self.stood
    local who = port.who and port.who() or nil
    self.who, self.stood = who or was, { x, y, z }
    if not (who and was and who ~= was and at and (flat(at[1], at[2], x, y) > P.JUMP or abs(at[3] - z) > P.JUMP)) then return false end
    local t = self.trip
    local pk = base(self.inside or t and t.pk)
    if not t and not pk then return false end
    self.log("VCL|PARKING|OTHER|" .. pk.key .. "|" .. (t and t.kind .. "|" .. t.phase or "-"))
    -- The one he was: he does not stay under the town, nor frozen.
    if port.exists(was) and port.hold then
        port.hold(was, false)
        local _, _, oz = port.pos(was)
        if oz and oz < P.VOID and not (port.riding and port.riding(was)) then
            local s = pk.site.foot or pk.site.access
            port.send(was, s.x, s.y, s.z + Shell.STAND, s.h)
        end
    end
    self.o.travel.hold(false)
    self:_let_go()
    if t then
        if t.e and t.dark and port.exists(t.e) and t.phase ~= "up" then
            local s = t.kind == "drive_in" and t.from or P.out_of(t.pk)
            self:_drop(t.e, s)
            self:_give_back(t.e)
        end
        self.going = nil
        self:_end("another character")
    end
    self:_leave()
    return true
end

-- THE CARS -----------------------------------------------------------------------------------------------------------------------------------
-- A car that was seen on a level: known by its handle, should the game tell no list one day.
function P:_seen(pk, e)
    self.below[pk.key] = self.below[pk.key] or {}
    self.below[pk.key][e] = true
end
local function on_level(pk, x, y, z)
    local f = pk.frame
    return x ~= nil and Shell.inside(f, pk.plan.w, pk.plan.d, x, y, f.z + 1, 5) and z > f.z - 1.5 and z < f.z + 4
end
function P:_store(pk, e)
    self.stored[pk.key] = self.stored[pk.key] or {}
    if self.stored[pk.key][e] then return end
    self.o.port.hold(e, true)
    self.stored[pk.key][e] = pk.frame
    self.log("VCL|PARKING|HELD|" .. pk.key)
end
-- The floor goes now, whatever is left on it: nothing is let go over nothing. (His own cars are taken home by the garages as soon as they can.)
function P:_hold_rest(pk)
    local port, g = self.o.port, self.o.garage and self.o.garage()
    local all = {}
    for e in pairs(self.below[pk.key] or {}) do all[e] = true end
    for _, l in pairs(g and g.live or {}) do if l.e then all[l.e] = true end end
    for e in pairs(all) do
        if port.exists(e) and on_level(pk, port.pos(e)) then self:_store(pk, e) end
    end
end
-- A place of this level where a car may stand: where it is, moved with the level ; else a place that nobody has ; else the entrance. nil: none.
function P:_room_below(pk, e, x, y, z, h, from)
    local port, to = self.o.port, pk.frame
    local s = { x = x + to.x - from.x, y = y + to.y - from.y, z = z + to.z - from.z, h = h }
    if Shell.inside(to, pk.plan.w, pk.plan.d, s.x, s.y, to.z + 1, -0.8) then return s, abs(s.x - x) + abs(s.y - y) + abs(s.z - z) > 0.01 end
    local g, full = self.o.garage and self.o.garage(), {}
    for _, c in ipairs(g and g.cars and g:cars(pk.id) or {}) do full[c.spot] = true end
    local function clear(q)
        local cars = port.near(2, q.x, q.y, to.z + 1, 3)
        for _, k in ipairs(cars or {}) do if k.e ~= e then return false end end
        return cars ~= nil
    end
    for i = #pk.spots, 1, -1 do
        local q = pk.spots[i]
        if not full[q.n] and clear(q) then return { x = q.x, y = q.y, z = to.z + 0.6, h = q.h }, true end
    end
    local dx, dy, _, dh = self.o.plans.at(pk.plan, to, pk.plan.drive or { x = 0, y = 4, yaw = 0 })
    local q = { x = dx, y = dy, z = to.z + 0.6, h = dh }
    if clear(q) then return q, true end
    return nil
end
-- The level stands: the cars that waited there are let go.
function P:_free_below(pk)
    local port, left = self.o.port, nil
    for e, from in pairs(self.stored[pk.key] or {}) do
        if port.exists(e) then
            local x, y, z, h = port.pos(e)
            if not x or z > from.z + 6 or port.driving() == e then
                port.hold(e, false)                          -- (it is somewhere else by now: not ours to move)
            else
                local s, moved = self:_room_below(pk, e, x, y, z, h or 0, from)
                if s then
                    if moved then port.put(e, s.x, s.y, s.z, s.h) end
                    port.hold(e, false)
                    self:_seen(pk, e)
                else left = left or {} left[e] = from end      -- (it waits for the next time)
            end
        end
    end
    self.stored[pk.key] = left
end
-- A free spot of the open street beside him for a car of w x l metres, or nil (the garages ask: vcl_garage_rescue).
function P:_beside(w, l)
    local R, port = self.o.remote, self.o.port
    local x, y, z, h = self.o.travel.where()
    if type(x) ~= "number" or z < P.VOID or self.trip or self.inside or port.seated() or R and (R.inside or R.job) then return nil end
    local cars, people = port.near(2, x, y, z, 22), port.near(1, x, y, z, 22)
    if not cars or not people then return nil end
    w, l, h = (w or 2) + 0.2, (l or 5) + 0.3, h or 0
    for _, k in ipairs({ { 3.5, 0 }, { -3.5, 0 }, { 0, l / 2 + 4 }, { 0, -l / 2 - 4 }, { 5.5, 3 }, { -5.5, 3 } }) do
        local s = { x = x + k[1] * math.cos(h) - k[2] * math.sin(h), y = y + k[1] * math.sin(h) + k[2] * math.cos(h), z = z - Shell.STAND, h = h }
        -- (nothing over it: a room, a bridge, a car park of the game are no open street)
        local _, _, top = port.ray(s.x, s.y, z + 40, s.x, s.y, z - 4)
        local g = top and abs(top - s.z) < 1.5 and self:_free(nil, s, w, l, cars, people)
        if g then return { x = s.x, y = s.y, z = g, h = h } end
    end
    return nil
end
-- Cars that nobody holds under a level that does not stand: held there again.
function P:_net(dt, x, y, z)
    local N = P.NET
    self.net = (self.net or 0) - dt
    if self.net > 0 or z < P.VOID and not self.inside or self.trip then return end
    local port, g = self.o.port, self.o.garage and self.o.garage()
    if g and g.proof then return end                        -- (a copy of his car is under his feet: it stays there, see vcl_garage_proof)
    self.net = N.every
    -- (the water of the map is only known near him: a parking that had some everywhere is looked at again when he comes back)
    for _, pk in ipairs(self.list) do
        if pk.nowhere and not self:_used(pk) and pk ~= self.want and flat(pk.site.access.x, pk.site.access.y, x, y) > P.AGAIN then
            pk.nowhere, pk.dry, self.soaked[pk.key], self.places = nil, nil, nil, nil
        end
    end
    -- One that waits under a building where nothing is his any more: he could not go and fetch it. It is in the street when he comes by.
    for _, pk in ipairs(self.list) do
        local a, his = pk.site.access, false
        for _, q in ipairs(self.mine) do his = his or q == pk end
        local e = not his and self.stored[pk.key] and next(self.stored[pk.key])
        if e and not port.exists(e) then self.stored[pk.key][e] = nil
        elseif e and not self:_used(pk) and flat(a.x, a.y, x, y) < P.NEAR * 2 then
            local s = self:_spot(pk, e)
            if s then
                self.stored[pk.key][e] = nil
                self:_drop(e, s)
                self:_give_back(e)
                self.log("VCL|PARKING|UP|" .. pk.key)
            end
        end
        if self.stored[pk.key] and next(self.stored[pk.key]) == nil then self.stored[pk.key] = nil end
    end
    -- (a list is dear: one level at a time, the one that was looked at the longest ago)
    local pk, was = nil, nil
    for _, q in ipairs(self.list) do
        local f, n = q.frame, self.netted[q.key] or { n = 0, at = -1 }
        -- (each one a few times after a load, then those where a car waits)
        if (n.n < N.first or self.ghosts and self.ghosts.key == q.key or self.stored[q.key] or self.below[q.key] and next(self.below[q.key])) and flat(f.x, f.y, x, y) < N.near and (q == self.up or not self:_used(q))
            and (not was or n.at < was.at) then pk, was = q, n end
    end
    if not pk then return end
    local f = pk.frame
    local mx, my = Shell.world(Shell.axes(f), 0, pk.plan.d / 2, 0)
    local cars = port.near(2, mx, my, f.z - N.down, N.r)
    self.netted[pk.key] = { n = was.n + (cars and 1 or 0), at = self.clock }
    -- (one that is no more: the game may have it, and put it back a moment after he came near)
    for e, gone in pairs(self.below[pk.key] or {}) do
        if cars and not port.exists(e) then
            gone = (gone == true and 0 or gone) + 1
            self.below[pk.key][e] = gone < N.gone and gone or nil
        end
    end
    local was_hidden, hidden = self.ghosts, nil
    for _, q in ipairs(cars or {}) do
        local kept = g and g.uid_of and g:uid_of(q.e) ~= nil
        for _, list in pairs(self.stored) do kept = kept or list[q.e] ~= nil end
        -- (hidden, and the garages do not know it: half made when a save was loaded, and put back by the game since. It would keep his place)
        if not kept and port.unseen and port.unseen(q.e) and g and g.port and Shell.inside(f, pk.plan.w, pk.plan.d, q.x, q.y, f.z + 1, 8) then
            if q.z < f.z + 4 and not g.port.occupied(q.e) then
                local since = was_hidden and was_hidden.key == pk.key and was_hidden[q.e] or self.clock
                if self.clock - since >= N.ghost then g.port.delete(q.e) self.log("VCL|PARKING|GHOST|" .. pk.key)
                else hidden = hidden or { key = pk.key } hidden[q.e] = since end
            end
        elseif not kept and q.z < f.z + (pk.standing and -1.5 or 4) and Shell.inside(f, pk.plan.w, pk.plan.d, q.x, q.y, f.z + 1, 8) then
            if not port.keep(q.e) then self.guests[q.e] = true end
            -- (inside of what will be the walls: see _room_below)
            port.put(q.e, q.x, q.y, f.z + 0.6, q.h or 0)
            self:_store(pk, q.e)
        end
    end
    if cars and (hidden or was_hidden and was_hidden.key == pk.key) then self.ghosts = hidden end
    if pk.standing and self.stored[pk.key] then self:_free_below(pk) end
end

end
