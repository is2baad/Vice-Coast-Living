-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_trial_tools that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local Tools = require("vcl_trial_tools")
local own = require("vcl_trial_tools")._own
local log = own.log
local Page = {}

-- This problem, in this home, now. The others are kept out of the draw for one look.
function Page.problem(self, id, key)
    local inc = self.o.life.incidents
    if inc.open[id] or not self.o.rentals:rented(id) then return false end
    local chances, last, next_in = {}, {}, inc.next_in
    for i, t in ipairs(inc.TYPES) do chances[i], t.chance = t.chance, t.key == key and 1 or 0 end
    for other in pairs(self.o.core.state.owned) do
        last[other] = inc.last[other] or false
        inc.last[other] = other ~= id and { type = "", quiet = 1e6 } or nil
    end
    inc.next_in = 0
    local ok, err = pcall(inc.tick, inc, 0.01)
    for i, t in ipairs(inc.TYPES) do t.chance = chances[i] end
    for other, m in pairs(last) do if other ~= id then inc.last[other] = m or nil end end
    if not inc.open[id] then inc.next_in = next_in end
    if not ok then log(self, "ERROR|" .. tostring(err)) end
    log(self, "PROBLEM|" .. id .. "|" .. key .. "|" .. tostring(inc.open[id] ~= nil))
    return inc.open[id] ~= nil
end
-- Days of the homes that go by at once: rents, wishes, works, repairs, all that would have happened.
function Page.jump(self, days)
    self.skip = (self.skip or 0) + days * Tools.DAY
    log(self, "JUMP|" .. days)
    return true
end
-- kind: paint, floor, light, doors or piece ; nothing: whatever he likes. He says it with the next day of the lease.
function Page.wish(self, id, kind)
    local r = self.o.life.tenants.homes[id]
    if not r or r.q or r.anger > 60 or r.con and r.con.level >= 2 then return false end
    r.next, r.only = 0, kind or true
    log(self, "WISH|" .. id .. "|" .. (kind or "any"))
    return self:jump(1)
end
-- As after months of repairs left undone. What follows is up to him: a word, a warning, then a visit. level 1: only the word.
function Page.anger(self, id, level)
    local r = self.o.life.tenants.homes[id]
    if not r then return false end
    if level == 1 then
        r.anger, r.grave, r.why, r.level, r.con = 45, 0, "r", 0, nil
    else
        r.anger, r.grave, r.why, r.person.temper = 100, 100, "r", 95
    end
    log(self, "ANGER|" .. id .. "|" .. (level or "all"))
    return self:jump(1)
end
-- The next rent comes five days late ; or he says that he looks elsewhere, then leaves.
function Page.force(self, id, what)
    local r = self.o.life.tenants.homes[id]
    if not r then return false end
    r.force = what
    log(self, "FORCE|" .. id .. "|" .. what)
    return self:jump(what == "leave" and 2 or 1)
end
-- Up for rent if it is not, and the people are there at once.
function Page.visitors(self, id)
    local rentals = self.o.rentals
    local h = rentals.homes[id]
    if not h then
        local ok, code = rentals:offer(id)
        h = rentals.homes[id]
        if not ok or not h then log(self, "VISITORS|" .. id .. "|" .. tostring(code)) return false end
    end
    if h.state ~= "seeking" or h.seq == 1 then return false end
    h.left = 0
    log(self, "VISITORS|" .. id)
    return true
end
function Page.door(self, id)
    local e = self.o.core.index[id] and self.o.core.index[id].entry
    if type(e) ~= "table" then return false end
    local x, y, z, h = self.o.here()
    if not x or self.trip then return false end
    log(self, "DOOR|" .. id)
    self.trip = { x = e.x, y = e.y, z = e.z, h = e.heading or 0, t = 0, back = { x = x, y = y, z = z, h = h or 0 } }
    self:_leg()
    return true
end
-- Seen in game on 27 Dec 2026: put before a door at the top of a tower whose floor was not loaded yet, he fell to the
-- street. He is held there until there is a floor under him, and brought back when none comes.
function Page._leg(self)
    local j, o = self.trip, self.o
    o.hold(true)
    o.collide(j.x, j.y, j.z)
    o.move(j.x, j.y, j.z, j.h)
end
-- Before the first work to do in the home he is in.
function Page.work(self)
    local x, y, z = self.o.here()
    local id = self.o.life:where()
    for _, t in ipairs(self.o.life.hand and self.o.life.hand.list or {}) do
        if x and t.id == id then
            local s, tx, ty = t.stand, nil, nil
            if s and s.x1 then
                tx, ty = s.x1 * 0.85 + s.x2 * 0.15, s.y1 * 0.85 + s.y2 * 0.15     -- not before the door
            elseif s then
                tx, ty = s.x, s.y
            else
                local d = math.max(0.01, math.sqrt((x - t.x) ^ 2 + (y - t.y) ^ 2))
                tx, ty = t.x + (x - t.x) / d * 0.9, t.y + (y - t.y) / d * 0.9
            end
            log(self, "WORK|" .. tostring(t.key))
            return self.o.move(tx, ty, z, s and s.h or math.atan2(-(t.x - tx), t.y - ty))
        end
    end
    return false
end
-- A repair by hand just before him, wherever he stands: no tenant, no bill, nothing repaired. To see its movements and
-- its tools. The work there really is to do comes back once it is over.
function Page.practice(self, t)
    local life, steps = self.o.life, require("vcl_memory").part("vcl_repair_steps").of[t.key]
    local x, y, z, h = self.o.here()
    if not x or not steps or not life.hand or life.hand:active() then return false end
    local function over() if life.letting then life.letting.sig = nil end end
    h = h or 0
    life.hand:tasks({ { key = "practice:" .. t.key, id = "practice", kind = "practice", title = "Practice: " .. t.title,
        x = x - math.sin(h) * 0.9, y = y + math.cos(h) * 0.9, z = z, seconds = t.seconds, anim = t.anim, steps = steps, share = 0,
        begin = function() return true end, finish = over, stop = over } })
    log(self, "PRACTICE|" .. t.key)
    return true
end

return require("vcl_memory").page("vcl_trial_tools_more", Page)
