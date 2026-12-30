-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL garage, the cars that no page shows: a record whose garage is not told of any more (its home sold, moved, removed), whose number is not in
-- the plan, or whose place is not his. Nothing erases such a record: here it is listed, moved to a free place, or brought to him in the street.
-- Part of vcl_garage (its functions are G's), in a file of its own, with the rows of the menu. Common subset of Luau and Lua 5.1.
local min = math.min

local Rescue = {}

function Rescue.extend(G)

G.HOMING = 2                 -- cars given a place again in one tick, see rescue
G.VOID = -45                 -- metres: lower than any street ; a car there is on a level that stands, or falls
G.TRIES = 8                  -- free places looked at for a car he left in the lane
G.DOWN = 20                  -- seconds on a level during which the street over it is looked at too
G.ANSWER = 45                -- seconds the game may take to answer a demand for a car
G.ADOPT = 30                 -- seconds after a load: the car he sits in may be his, made again by the game as an ordinary one
G.SAY.no_street = "Stand in an open street first, with room for a car beside you."
G.SAY.in_street = "This car is in a street already. Drive it to a garage of yours."
G.STATUS.wet = "There is water under this parking. Move it to another garage."

local status = G.status
function G:status(uid)
    local code, text = status(self, uid)
    local c = code == "kept" and self:car(uid)
    local p = c and self:place(c.place)
    if p and p.raw and p.raw.wet then return "wet", G.STATUS.wet end
    return code, text
end
-- Has nobody but this file a page for it?
function G:_astray(c)
    local p = self:place(c.place)
    return not p or self:spot(c) == nil or not self.d.garages[c.place] or not self:_his(p, c.spot)
end
function G:stranded()
    local out = {}
    if not self:ready() or self.broken then return out end
    self:_survey()
    for _, c in ipairs(self.d.cars) do if self:_astray(c) then out[#out + 1] = c end end
    return out
end
-- Each one to a free place of his that it fits, as many as there is room for: how many went, how many stay, and why the last one did.
-- The first ones at once ; when there are more, the others two a tick (_homing), and he is told at the end. The fourth answer: still at it.
function G:rescue()
    local q = { moved = 0, left = 0, uids = {}, gen = self.gen }
    for i, c in ipairs(self:stranded()) do q.uids[i] = c.uid end
    self.homing = nil
    self:_home_some(q, G.HOMING * 2)
    if #q.uids > 0 then self.homing = q return q.moved, q.left, q.why, #q.uids end
    self.log("RESCUE|moved=" .. q.moved .. "|left=" .. q.left)
    return q.moved, q.left, q.why
end
function G:_home_some(q, n)
    for _ = 1, min(n, #q.uids) do
        local uid = table.remove(q.uids, 1)
        local c = self:car(uid)
        if c and self:_astray(c) then
            local t, ok, code = self:_targets(c, nil, nil, true)[1], false, "no_place"
            if t then ok, code = self:transfer(uid, t.place, t.n) end
            if ok then q.moved = q.moved + 1 else q.left, q.why = q.left + 1, code end
        end
    end
end
function Rescue.told(moved, left)
    return left == 0 and (moved == 1 and "Your car has a place again." or "Your " .. moved .. " cars have a place again.")
        or moved > 0 and moved .. " moved. None of your free places fits the other " .. left .. "."
        or "None of your garages has a free place that fits. Buy one, or bring a car here."
end
-- At each tick. Another save was loaded, or nothing can be written now: it stops, each car is where its record says.
local tick = G.tick
function G:tick(dt, ...)
    tick(self, dt, ...)
    local q = self.homing
    if not q then return end
    if not self:ready() or self.broken or self.gen ~= q.gen then self.homing = nil return end
    self:_home_some(q, G.HOMING)
    if #q.uids > 0 then return end
    self.homing = nil
    self.log("RESCUE|moved=" .. q.moved .. "|left=" .. q.left)
    if self.o.say then self.o.say(Rescue.told(q.moved, q.left)) end
end
-- Made beside him, in the street. From there it is a car of his that is out: any garage of his can have it.
function G:bring_here(uid)
    local ok, code = self:able()
    if not ok then return false, code end
    local c, l = self:car(uid), self.live[uid]
    if not c then return false, "none" end
    if not self:_astray(c) then return false, "here" end
    if self.port.mission() then return false, "mission" end
    if l and l.e and not l.step then return false, "in_street" end
    if l and l.step and l.step ~= "wait" then return false, "wait" end
    if self.port.available(c.model) == false or c.mod and self.port.no_car and self.port.no_car(c.model) then return false, "unavailable" end
    local w, long = self:_size(c)
    local s = self.o.street and self.o.street(w, long) or nil
    if not s then return false, "no_street" end
    self.live[uid] = { step = "model", t = 0, to = s }
    self.log("HERE|" .. uid)
    return true
end

-- A car left in the lane of a parking, or across a place, while he goes: the nearest free place of his that it fits, with nothing on it ; or nil (and
-- "wait": ask again in a moment).
-- (seen in game on 30 Dec 2026: 2.8 m beside its place it was not kept, and the next one could not have been put there)
-- cars(x, y, z, r): the vehicles there, { e, x, y, h }: half over that place, it is itself what stands on it. A wreck stays where it is: it is
-- not kept, and would only take the place of another.
function G:aside(e, place, cars)
    local p, port = self:place(place), self.port
    if not p or not p.park or not self.d.garages[place] or port.occupied(e) or port.dead(e) then return nil end
    local x, y, z, turn = port.pos(e)
    local w, l, h = port.size(e)
    if not x or not w then return nil end
    -- A car is being made there, or one nobody waits for may come: it may be this one, not known yet. Never a second record for it.
    for _, o in ipairs(self.orphans) do if type(o) ~= "string" then return nil, "wait" end end
    for uid, k in pairs(self.live) do
        local c = k.ticket and self:car(uid)
        local s = c and (k.to or self:spot(c))
        if s and (s.x - x) ^ 2 + (s.y - y) ^ 2 < 16 then return nil, "wait" end
    end
    -- Nor for one that is a car of his already, put there by the game or on its way out: _strays settles it.
    local seen = {}
    for _, c in ipairs(self.d.cars) do
        if port.like(e, c) and (self.store:look(c) == "wait" or port.is(e, c, G.unpack(c.items), seen)) then return nil, "wait" end
    end
    local near = {}
    for _, s in ipairs(p.spots) do
        if self:_free(p, s.n, nil, nil, nil, w, l, h) then near[#near + 1] = { s = s, far = (s.x - x) ^ 2 + (s.y - y) ^ 2 } end
    end
    table.sort(near, function(a, b) return a.far < b.far end)
    -- Would it touch a vehicle a wide, b long that stands at x, y, turned to `to`? (Their sizes count the mirrors: a little of it is air.)
    local function meets(s, qx, qy, to, a, b, air)
        local along, across = port.within(s, qx, qy)
        local c, k = math.abs(math.cos((to or 0) - s.h)), math.abs(math.sin((to or 0) - s.h))
        return along < (l + b * c + a * k) / 2 - air and across < (w + a * c + b * k) / 2 - air, along, across
    end
    -- Is it itself all that stands there?
    local function alone(s)
        local touch, along, across = meets(s, x, y, turn, w, l, -0.3)
        if not touch and not (along < s.l - 1 and across < s.w - 0.6) then return false end
        local list = cars and cars(s.x, s.y, s.z, 9)
        for _, q in ipairs(list or {}) do
            if q.e ~= e then
                local a, b = port.size(q.e)
                if meets(s, q.x, q.y, q.h, a or 2.5, b or 6, 0.25) then return false end
            end
        end
        return list ~= nil
    end
    for i = 1, min(#near, G.TRIES) do if port.clear(near[i].s) or alone(near[i].s) then return near[i].s, G.back(p, near[i].s, l) end end
    return nil
end

-- A car under the town, where no level stands: it falls, or did. On its place again, as it was. (Somebody in it: vcl_parking_safety has them.)
function G:_fell(c, l, x, y, z)
    if z >= G.VOID or self:_level_at(x, y, z, true) or self.port.occupied(l.e) then return false end
    -- (still, and under no parking: it stands in a deep place of the game, where he left it)
    if self.port.still(l.e) then
        local under = false
        for _, p in ipairs(self.parks) do for _, s in ipairs(p.spots) do if (x - s.x) ^ 2 + (y - s.y) ^ 2 < G.ROUND_LEVEL ^ 2 then under = true end end end
        if not under and #self.parks > 0 then return false end
    end
    self.log(string.format("FELL|%d|z=%.0f", c.uid, z))
    if self.session and self.session.uid == c.uid then self:cancel() end
    self:_now(c, "i")
    self:_vanish(c.uid)
    return true
end
-- How far round him his cars are looked for. Just gone down: the street over him too, where the game may have put back the one he left at the
-- entrance a moment before.
function G:_reach()
    local _, _, z = self.port.me()
    if not z or z >= G.VOID then self.deep = nil return G.ROUND end
    self.deep = self.deep or self.clock
    return self.clock - self.deep < G.DOWN and G.ROUND + min(-z, 140) or G.ROUND
end
-- One record that goes wrong does not stop the others.
function G:_keep_one(c, ...)
    local ok, err = pcall(self._keep, self, c, ...)
    local l = self.live[c.uid]
    if l and l.to and l.e and not l.step then               -- (the one brought to him is there: it is out)
        l.to = nil
        self:_now(c, "o")
    end
    if ok then return end
    self.odd = self.odd or {}
    if self.odd[c.uid] ~= tostring(err) then
        self.odd[c.uid] = tostring(err)
        self.log("ERROR|" .. c.uid .. "|" .. self.odd[c.uid])
    end
end

end

-- THE ROWS -------------------------------------------------------------------------------------------------------------------------------------
-- Added to the page of the garages when there is something to say. car(c, g, k): the page of one car (vcl_garage_pages).
function Rescue.rows(c, g, rows, car)
    -- (whatever goes wrong here, his garages are shown)
    local fine, list = pcall(function() return g:stranded() end)
    if not fine then return rows end
    local UI = c.UI
    if g.store and g.store.hidden and g.store:hidden() then
        table.insert(rows, 1, UI.info("Some cars cannot be read", "They are not lost, and nothing is written over them. Load the save again"))
    end
    if #list == 0 then return rows end
    local title = "Cars without a place"
    local row = UI.submenu(title, c.lazy(UI, title, function()
        local out, now = {}, g:stranded()
        if #now == 0 then return { UI.info("All your cars have a place", "See your garages") } end
        out[1] = UI.info("Still yours", "Their garage is gone, or is not yours any more")
        out[2] = c.tag(UI.action("Bring my cars back", function()
            local moved, left, _, more = g:rescue()
            c.done(more and "Your cars are going to your free places. One moment." or Rescue.told(moved, left))
        end), "primary")
        for i = 1, min(#now, 40) do
            local k = now[i]
            local plate = k.plate and k.plate ~= "" and k.plate or "no plate"
            if g.title then plate = g:title(k) .. ", " .. plate end
            out[#out + 1] = c.tag(UI.submenu(plate, c.lazy(UI, "Car " .. plate, function()
                local all = car(c, g, k)
                table.insert(all, 1, c.tag(UI.action("Bring it here", function()
                    local ok, why = g:bring_here(k.uid)
                    c.done(ok and "Your car is coming, beside you." or require("vcl_garage").say(why))
                end), "primary"))
                return all
            end)), "letting", { key = "garage:car:" .. k.uid })
        end
        return out
    end))
    row.badge = tostring(#list)
    row.detail = "Still yours. Bring them back here."
    table.insert(rows, 1, c.tag(row, "letting", { key = "garage:astray" }))
    return rows
end

return Rescue
