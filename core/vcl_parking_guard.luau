-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL parking guard: who may go into a parking, and who must not come along. Seen in game on 29 Dec 2026: "E   Drive in" was taken while a
-- passer-by was dragging the player out of the car: that person came down into the garage too, and went on there.
--   at the wheel   he really sits there, with nobody pulling, for Guard.SIT seconds without a break
--   in the car     his companions come along ; with anybody else there is no way in
--   the police     no way in with a wanted level ; the way out is always free
--   on foot        no way in while somebody is fighting him
--   on arrival     a person who is neither him nor a companion is put back in the street: never deleted, never one of a mission
-- A question the game does not answer (nil) changes nothing: all goes on as without this file.
--
-- The calls to the game are made by the ports, through their own guarded `call`. Forms, from VISE's lists for this build
-- (docs/re-shards, docs/natives-verified ; only those marked * were seen working by VCL before):
--   PED::IS_PED_SITTING_IN_ANY_VEHICLE "h->b", PED::IS_PED_GETTING_INTO_A_VEHICLE "h->b", PED::IS_PED_JACKING "h->b",
--   PED::IS_PED_BEING_JACKED "h->b", PED::GET_PED_GROUP_INDEX "h->h" (16 bytes ; never PLAYER::GET_PLAYER_GROUP),
--   PED::IS_PED_GROUP_MEMBER "h,h,b->b", PED::IS_PED_A_PLAYER "h->b" *, ENTITY::GET_ENTITY_MODEL "h->u64" *,
--   VEHICLE::IS_VEHICLE_SEAT_FREE "h,i32->b" *, VEHICLE::GET_PED_IN_VEHICLE_SEAT "h,i32->h" *, PED::IS_PED_IN_COMBAT "h,h->b",
--   PLAYER::GET_PLAYER_WANTED_LEVEL "h->i32" (takes the ped), ENTITY::IS_ENTITY_A_MISSION_ENTITY "h->b" *,
--   TASK::CLEAR_PED_TASKS_IMMEDIATELY "h,b,b->" *
-- Common subset of Luau and Lua 5.1.

local Shell = require("vcl_shell")

local Guard = {}
Guard.SIT = 1               -- seconds at the wheel, without a break
Guard.LOOK = 0.25           -- seconds between two looks at the seats
Guard.ROUND = 20            -- metres round him where a fight counts
Guard.LATE = 1.5            -- seconds after the arrival: looked at once more
Guard.ASKED = 6             -- times the list of the people is asked for when the game does not give it
Guard.SAY = { other = "Someone else is in the car.", police = "Lose the police first.", fight = "Not during a fight." }
-- The models of the two main characters (as vcl_handwork_port and vcl_fridge_port).
Guard.MAIN = { ["fbf1dae41545b75d"] = true, ["6b13b6b43f959856"] = true }

-- For the ports --------------------------------------------------------------------------------------------------------
-- Does p sit in a car, with nothing going on at its door? nil: not known.
function Guard.calm(call, p)
    if not p then return nil end
    local sits = call("PED::IS_PED_SITTING_IN_ANY_VEHICLE", "h->b", p)
    if sits == nil then return nil end
    if sits ~= true then return false end
    for _, name in ipairs({ "PED::IS_PED_GETTING_INTO_A_VEHICLE", "PED::IS_PED_JACKING", "PED::IS_PED_BEING_JACKED" }) do
        if call(name, "h->b", p) == true then return false end
    end
    return true
end
-- Adds to a port what the parkings ask about people. ped() -> him.
function Guard.port(P, call, valid, ped)
    function P.calm() return Guard.calm(call, ped()) end
    -- One of his group, or the other main character? nil: not known.
    function P.companion(e)
        local me = ped()
        if not me then return nil end
        if e == me or call("PED::IS_PED_A_PLAYER", "h->b", e) == true then return true end
        if Guard.MAIN[(string.gsub(string.lower(tostring(call("ENTITY::GET_ENTITY_MODEL", "h->u64", e))), "^0x", ""))] then return true end
        local group = call("PED::GET_PED_GROUP_INDEX", "h->h", me)
        if group == nil then return nil end
        if not valid(group) then return false end            -- (he has no group: nobody is of it)
        local yes = call("PED::IS_PED_GROUP_MEMBER", "h,h,b->b", e, group, false)
        if yes == nil then return nil end
        return yes == true
    end
    -- Is somebody who is not a companion in this car?
    function P.aboard(e)
        for seat = 0, 6 do
            if call("VEHICLE::IS_VEHICLE_SEAT_FREE", "h,i32->b", e, seat) == false then
                local who = call("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", e, seat)
                if valid(who) and P.companion(who) == false then return true end
            end
        end
        return false
    end
    function P.wanted()
        local me = ped()
        return me and call("PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", me) or nil
    end
    function P.fights(e)
        local me = ped()
        return me ~= nil and call("PED::IS_PED_IN_COMBAT", "h,h->b", e, me) == true
    end
    function P.story(e) return call("ENTITY::IS_ENTITY_A_MISSION_ENTITY", "h->b", e) ~= false end
    -- Out of a car too, when this person sits in one.
    function P.expel(e, x, y, z, h)
        if P.riding(e) then call("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", e, false, false) end
        P.send(e, x, y, z, h)
    end
end

-- At the wheel ------------------------------------------------------------------------------------------------------------
-- state: a table of the caller ; e: the car he drives, or nil ; calm: as above. True once he has been there long enough.
function Guard.held(state, clock, e, calm)
    if not e or calm == false then state.e = nil return false end
    if calm == nil then return true end
    if state.e ~= e or clock < state.from then state.e, state.from = e, clock end
    return clock - state.from >= Guard.SIT
end

-- For vcl_parking (`self` is that one) --------------------------------------------------------------------------------------
-- Every tick, before anything else.
function Guard.tick(self)
    local port = self.o.port
    local e = port.driving()
    self.seat = self.seat or {}
    self.wheel = Guard.held(self.seat, self.clock, e, e and port.calm and port.calm()) and e or nil
end
local function hunted(self)
    local n = self.o.port.wanted and self.o.port.wanted()
    return type(n) == "number" and n > 0
end
local function other(self, e, now)
    local q = self.seats
    if now or not q or q.e ~= e or self.clock - q.at >= Guard.LOOK then
        q = { e = e, at = self.clock, yes = self.o.port.aboard ~= nil and self.o.port.aboard(e) == true }
        self.seats = q
    end
    return q.yes
end
-- Why he does not go in with this car: a text ; false: he does not sit there yet, nothing to say ; nil: he may. now: looked at again.
function Guard.car(self, e, now)
    if self.wheel ~= e then return false end
    return other(self, e, now) and Guard.SAY.other or hunted(self) and Guard.SAY.police or nil
end
-- Is he still at the wheel during a passage, and alone when he goes in? A text when there is one to say.
function Guard.kept(self, t, e)
    local port = self.o.port
    if port.driving() ~= e then return false end
    if t.lost then return true end                          -- (on his way out of a level that fails: nothing stops that)
    if port.calm and port.calm() == false then return false end
    if t.kind == "drive_in" and other(self, e, t.phase == "down") then return false, Guard.SAY.other end
    return true
end
-- Why he does not go in on foot: a text, or nil. now: the people round him are looked at (a dear list: when he asks only).
function Guard.foot(self, now)
    if hunted(self) then return Guard.SAY.police end
    local port = self.o.port
    if not now or not port.fights then return nil end
    local x, y, z = self.o.travel.where()
    for _, q in ipairs(x and port.near(1, x, y, z, Guard.ROUND) or {}) do if port.fights(q.e) then return Guard.SAY.fight end end
    return nil
end

-- He arrives on a level, the picture still dark: nobody else is there. Looked at once more a moment later.
local function sweep(self)
    local q, port = self.sweeping, self.o.port
    local cars, people = self:_loose(q.pk)
    if not cars then
        q.left, q.at = q.left - 1, self.clock + 0.5
        if q.left <= 0 then self.sweeping = nil end
        return
    end
    local n, at = 0, self.out_of(q.pk)
    for _, one in ipairs(people) do
        if port.companion(one.e) == false and port.story(one.e) == false then
            port.expel(one.e, at.x + 2.6 + n * 0.8, at.y, at.z + Shell.STAND, at.h)
            n = n + 1
        end
    end
    if n > 0 then self.log("VCL|PARKING|STRANGER|" .. q.pk.key .. "|" .. n .. " back in the street") end
    if q.again then self.sweeping = nil else q.again, q.at = true, self.clock + Guard.LATE end
end
function Guard.arrive(self, pk)
    if not self.o.port.companion then return end
    self.sweeping = { pk = pk, at = self.clock, left = Guard.ASKED }
    sweep(self)
end
-- Every tick in a level.
function Guard.within(self, pk)
    local q = self.sweeping
    if q and q.pk ~= pk then self.sweeping = nil elseif q and self.clock >= q.at then sweep(self) end
end
-- He was told gone, and is found on the level before it was taken away: it is his again, it does not go from under him.
function Guard.back(self, x, y, z)
    local up = self.up
    if not up or not z then return false end
    local f = up.frame
    if z < f.z - 0.5 or z > f.z + 3.5 or not Shell.inside(f, up.plan.w, up.plan.d, x, y, f.z + 1, 0) then return false end
    self.leaving, self.want = nil, up
    self:_enter(up, "level")
    return true
end

return Guard
