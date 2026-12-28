-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Trial mode only (simulated bank, a save of its own): what takes hours of play made to happen now. Time that runs faster
-- for the leases, the tenants and the works ; a problem, a wish, an angry tenant on demand ; a step to the door of a home
-- or to the work to do. Nothing here is a second way of doing things: it only hurries what the modules do by themselves.
-- Common subset of Luau and Lua 5.1.

local Tools = {}
Tools.__index = Tools

Tools.PACES = { 1, 20, 60 }
Tools.DAY = 40           -- seconds of play in a day of the homes
Tools.LEAP = 20          -- seconds of play in one tick at most while days are jumped: nothing that happens is stepped over
Tools.WAIT = 10          -- seconds given to the ground of a door to be there

-- o: life, core, rentals ; move(x, y, z, h) ; here() -> x, y, z, h ; hold(on) ; collide(x, y, z) ; ground(x, y, z) -> true
--   when there is something to stand on ; say(text) ; log
function Tools.new(o)
    return setmetatable({ o = o, n = 1 }, Tools)
end

-- How much faster the time of the homes runs. The player, his hands and the people stay in real time.
function Tools:pace() return self.boost or Tools.PACES[self.n] end

local function log(self, text) if self.o.log then self.o.log("VCL|TRIAL|" .. text) end end

-- This problem, in this home, now. The others are kept out of the draw for one look.
function Tools:problem(id, key)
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
function Tools:jump(days)
    self.skip = (self.skip or 0) + days * Tools.DAY
    log(self, "JUMP|" .. days)
    return true
end

-- kind: paint, floor, light, doors or piece ; nothing: whatever he likes. He says it with the next day of the lease.
function Tools:wish(id, kind)
    local r = self.o.life.tenants.homes[id]
    if not r or r.q or r.anger > 60 or r.con and r.con.level >= 2 then return false end
    r.next, r.only = 0, kind or true
    log(self, "WISH|" .. id .. "|" .. (kind or "any"))
    return self:jump(1)
end

-- As after months of repairs left undone. What follows is up to him: a word, a warning, then a visit. level 1: only the word.
function Tools:anger(id, level)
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
function Tools:force(id, what)
    local r = self.o.life.tenants.homes[id]
    if not r then return false end
    r.force = what
    log(self, "FORCE|" .. id .. "|" .. what)
    return self:jump(what == "leave" and 2 or 1)
end

-- Up for rent if it is not, and the people are there at once.
function Tools:visitors(id)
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

function Tools:door(id)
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
function Tools:_leg()
    local j, o = self.trip, self.o
    o.hold(true)
    o.collide(j.x, j.y, j.z)
    o.move(j.x, j.y, j.z, j.h)
end
function Tools:tick(dt)
    local j, o = self.trip, self.o
    self.boost = nil
    if (self.skip or 0) > 0 and dt > 0 then
        local step = math.min(self.skip, math.max(Tools.LEAP, dt))
        self.skip, self.boost = self.skip - step, step / dt
        if self.skip <= 0 then log(self, "JUMPED") end
    end
    o.life.loud = self:pace() > 1           -- every message as it comes, not the few of an ordinary hour
    if not j then return end
    j.t = j.t + dt
    local ok, floor = pcall(o.ground, j.x, j.y, j.z)
    if j.t > 0.5 and ok and floor or j.t > Tools.WAIT and not j.back then
        self.trip = nil
        o.hold(false)
        log(self, "ARRIVED|" .. string.format("%.1f", j.t))
    elseif j.t > Tools.WAIT then
        log(self, "NO_FLOOR")
        if o.say then o.say("No floor at this door: brought back.") end
        self.trip = { x = j.back.x, y = j.back.y, z = j.back.z, h = j.back.h, t = 0 }
        self:_leg()
    else
        o.hold(true)
        o.collide(j.x, j.y, j.z)
    end
end
function Tools:unload()
    if self.trip then
        local b = self.trip.back
        self.trip = nil
        if b then self.o.move(b.x, b.y, b.z, b.h) end
        self.o.hold(false)
    end
end

-- Before the first work to do in the home he is in.
function Tools:work()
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
function Tools:practice(t)
    local life, steps = self.o.life, require("vcl_repair_steps").of[t.key]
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

Tools.KINDS = { { nil, "Anything" }, { "paint", "Paint" }, { "floor", "A new floor" }, { "light", "Other lights" },
    { "doors", "Inner doors" }, { "piece", "A piece of furniture" } }

-- One row for the app and the side menu. ui: action, info, menu, submenu, notify.
function Tools:row(ui)
    local o, rows = self.o, {}
    local function say(ok, yes, no) ui.notify(ok and yes or no) end
    rows[#rows + 1] = ui.action("Time of the homes: x" .. self:pace(), function()
        self.n = self.n % #Tools.PACES + 1
        log(self, "PACE|" .. self:pace())
        ui.notify("Leases, tenants and works now run x" .. self:pace() .. ".")
    end)
    for _, d in ipairs({ 1, 10, 30 }) do
        rows[#rows + 1] = ui.action("Jump " .. d .. (d == 1 and " day" or " days"), function()
            self:jump(d)
            ui.notify(d .. (d == 1 and " day goes" or " days go") .. " by in the homes.")
        end)
    end
    rows[#rows + 1] = ui.action("Go to the work in this home", function()
        say(self:work(), "In front of the work.", "No work to do by hand where you stand.")
    end)
    local all, known = {}, require("vcl_repair_steps").of
    for _, t in ipairs(o.life.incidents.TYPES) do
        if not t.retired and known[t.key] then
            all[#all + 1] = ui.action(t.title, function() say(self:practice(t), "Close this and press E.", "Not now.") end)
        end
    end
    rows[#rows + 1] = ui.submenu("Practice a repair", ui.menu("Practice a repair", all))
    local ids = {}
    for id in pairs(o.core.state.owned) do ids[#ids + 1] = id end
    local function rank(id) return tonumber(id:match("^remote%.(%d+)$")) or 0 end      -- the tenth after the ninth
    table.sort(ids, function(x, y) local p, q = rank(x), rank(y) return p < q or p == q and x < y end)
    for _, id in ipairs(ids) do
        local name = o.core.index[id] and o.core.index[id].name or id
        local sub = { ui.action("Go to the door", function() say(self:door(id), "At the door.", "No door known.") end) }
        if not o.rentals:rented(id) then
            sub[#sub + 1] = ui.action("People come to rent it now", function()
                say(self:visitors(id), "They are there: see Tenants.", "Not now: people wait already, or it cannot be rented.")
            end)
        elseif o.life.tenants:get(id) then
            local asks = {}
            for _, k in ipairs(Tools.KINDS) do
                asks[#asks + 1] = ui.action(k[2], function() say(self:wish(id, k[1]), "Asked: see the Inbox.", "Not now: a request is open, or the tenant is too angry.") end)
            end
            sub[#sub + 1] = ui.submenu("The tenant asks for", ui.menu("The tenant asks for", asks))
            sub[#sub + 1] = ui.action("The tenant complains", function() say(self:anger(id, 1), "A complaint: see the Inbox.", "Not now.") end)
            sub[#sub + 1] = ui.action("The tenant is furious", function() say(self:anger(id), "It comes step by step: jump 10 days, then again.", "Not now.") end)
            sub[#sub + 1] = ui.action("The next rent is late", function() say(self:force(id, "late"), "The tenant writes to you.", "Not now.") end)
            sub[#sub + 1] = ui.action("The tenant moves out", function() say(self:force(id, "leave"), "A warning first, then the tenant leaves.", "Not now.") end)
            for _, t in ipairs(o.life.incidents.TYPES) do
                if not t.retired then
                    sub[#sub + 1] = ui.action("Problem: " .. t.title, function()
                        say(self:problem(id, t.key), t.title .. " reported.", "Not possible here: nothing of the kind in this home, or a problem is open.")
                    end)
                end
            end
        end
        rows[#rows + 1] = ui.submenu(name, ui.menu(name, sub))
    end
    return ui.submenu("Trial tools", ui.menu("Trial tools", rows))
end

return Tools
