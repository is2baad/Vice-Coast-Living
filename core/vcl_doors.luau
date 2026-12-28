-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Vice Coast Living: the ORIGINAL game doors of the catalog properties, and the people living behind them.
-- Pure logic: the game is reached through a "world" port (see vcl_ports), so the module is tested outside the game.
-- Behaviour validated in game on 2026-12-23 with the Capri villa (12 doors), then moved here from a first prototype.
--
-- For each door of a property that has a "hash" (an original game door):
--   owner, property unlocked : the door is unlocked and opened when the player comes close;
--   anyone else, or locked   : the door is shut once and locked. The game then offers its own burglary options,
--                              which stay possible (project owner's choice): the door is never pulled shut again.
-- An owned property with at least three original doors is a home: the game's own occupants are removed from it.
--
-- Measured in game: the "objects near a point" list of the game is short (about 15 objects). A wide search
-- misses a door 1.4 m away, so every search here is a small one, around one catalog door.

local Doors = {}
Doors.__index = Doors

Doors.PERIOD = 0.4        -- seconds between two passes
Doors.RANGE = 20          -- no work at all when no catalog door is this close (metres, horizontal)
Doors.SEARCH = 10         -- a catalog door is looked for when the player is this close to it
Doors.AROUND = 2.2        -- radius of the search around a catalog door
Doors.MATCH = 3           -- a found door belongs to a catalog door when it is this close to its recorded position
Doors.OPEN_AT = 2.35      -- the owner's door opens at this distance
Doors.REARM_AT = 4.2      -- and may be opened again once the player has gone this far
Doors.REFUSE_AT = 1.8     -- a refusal is told at this distance
Doors.FLOOR = 1.75        -- same floor: height difference below this
Doors.SWEEP = 2           -- seconds between two removals of occupants
Doors.HOME_DOORS = 3      -- a property is a home (occupants removed) from this number of original doors
Doors.HOME_MARGIN = 5     -- the home is the circle around its doors, plus this margin
Doors.HOME_REACH = 40     -- occupants are removed only when the player is this close to the home
Doors.SILENCE = 3         -- a refusal is told again after this many seconds away from the door
Doors.REMINDER = 60       -- or after this many seconds standing in front of it

local function clean_id(h)
    if type(h) ~= "string" then return nil end
    h = h:lower():gsub("^0x", "")
    if #h < 1 or #h > 16 or not h:match("^%x+$") or h:match("^0+$") then return nil end
    return string.rep("0", 16 - #h) .. h
end
Doors.clean_id = clean_id

local function flat(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) end

-- opts.world     the game (see Ports.world): player, doors, is_locked, lock, unlock, open, close, people, remove
-- opts.log       function(text)
-- opts.on_refuse function(property_id, "not_owned" | "locked"): tells the player why the door stays shut
function Doors.new(opts)
    local self = setmetatable({}, Doors)
    self.world = opts.world
    self.log = opts.log or function() end
    self.on_refuse = opts.on_refuse or function() end
    self.ours = opts.ours       -- (handle) -> true for somebody VCL put in the world itself (vcl_people), optional
    self.clock, self.since, self.swept = 0, Doors.PERIOD, -99
    self.open = {}      -- door id -> true while we hold it open
    self.locked = {}    -- door id -> { was = locked before us, checked = result logged }
    self.native = {}    -- door id -> locked state found the first time we saw the door in this session
    self.changed = {}   -- door id -> true once we opened or locked it
    self.told, self.last, self.why = -99, -99, nil
    self.errors = 0
    return self
end

-- The original doors of the catalog, by door id. entries = core:access().
function Doors.targets(entries)
    local out, any = {}, false
    for _, e in ipairs(entries or {}) do
        local h = type(e) == "table" and clean_id(e.door)
        if h and type(e.x) == "number" and type(e.y) == "number" and type(e.z) == "number" then
            out[h] = e
            any = true
        end
    end
    return out, any
end

-- The owned homes: centre, radius and height range, from their doors.
function Doors.homes(targets)
    local homes = {}
    for _, e in pairs(targets) do
        if e.owned and not e.held then      -- a home that is let keeps its occupants: the tenant lives there
            local h = homes[e.id] or { id = e.id, n = 0, x = 0, y = 0, z = 0, pts = {} }
            homes[e.id] = h
            h.n, h.x, h.y, h.z = h.n + 1, h.x + e.x, h.y + e.y, h.z + e.z
            h.pts[#h.pts + 1] = e
        end
    end
    local out = {}
    for _, h in pairs(homes) do
        if h.n >= Doors.HOME_DOORS then
            local c = { id = h.id, x = h.x / h.n, y = h.y / h.n, z = h.z / h.n, r = 0, low = math.huge, high = -math.huge }
            for _, q in ipairs(h.pts) do
                c.r = math.max(c.r, flat(q, c))
                c.low, c.high = math.min(c.low, q.z), math.max(c.high, q.z)
            end
            c.r, c.low, c.high = c.r + Doors.HOME_MARGIN, c.low - 1.5, c.high + 4
            out[#out + 1] = c
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

function Doors:sweep(targets, me)
    if self.clock - self.swept < Doors.SWEEP then return end
    self.swept = self.clock
    for _, home in ipairs(Doors.homes(targets)) do
        if flat(me, home) < home.r + Doors.HOME_REACH then
            local seen, gone = 0, 0
            for _, p in ipairs(self.world.people(home.x, home.y, home.z, home.r) or {}) do
                if p.z >= home.low and p.z <= home.high and flat(p, home) <= home.r and not (self.ours and self.ours(p.handle)) then
                    seen = seen + 1
                    if self.world.remove(p.handle) then gone = gone + 1 end
                end
            end
            self.evictions = self.evictions or {}
            local said = self.evictions[home.id] or 0
            if (seen > 0 or said == 0) and said < 12 then
                self.evictions[home.id] = said + 1
                self.log(string.format("VCL|DOOR|EVICT|%s|seen=%d|removed=%d", home.id, seen, gone))
            end
        end
    end
end

function Doors:refuse(e, id)
    local why = e.owned and "locked" or "not_owned"
    local key = tostring(e.id) .. "|" .. why
    local fresh = self.clock - self.last > Doors.SILENCE or key ~= self.why or self.clock - self.told > Doors.REMINDER
    self.last, self.why = self.clock, key
    if fresh then
        self.told = self.clock
        self.log("VCL|DOOR|REFUSED|" .. tostring(e.id) .. "|" .. id .. "|" .. why)
        self.on_refuse(e.id, why)
    end
end

function Doors:pass(entries)
    local w = self.world
    local targets, any = Doors.targets(entries)
    if not any then return end
    local me = w.player()
    if not me then return end
    self:sweep(targets, me)
    local close = false
    for _, e in pairs(targets) do
        if flat(e, me) < Doors.RANGE and math.abs(e.z - me.z) < 6 then close = true end
    end
    if not close then self.open = {} return end
    local found = {}
    for _, e in pairs(targets) do
        if flat(e, me) < Doors.SEARCH and math.abs(e.z - me.z) < 6 then
            for _, d in ipairs(w.doors(e.x, e.y, e.z, Doors.AROUND) or {}) do
                local id = clean_id(d.id)
                if id then found[id] = d end
            end
        end
    end
    for id, d in pairs(found) do
        local e = targets[id]
        if e and flat(d, e) < Doors.MATCH and math.abs(d.z - e.z) < 2.5 then
            local far = dist(me, d)
            local same = math.abs(me.z - d.z) <= Doors.FLOOR
            if self.native[id] == nil then
                self.native[id] = w.is_locked(id) == true
                self.log("VCL|DOOR|SEEN|" .. tostring(e.id) .. "|" .. id .. "|locked=" .. tostring(self.native[id]))
            end
            if e.owned and not e.locked then
                if self.locked[id] then
                    self.locked[id] = nil
                    self.log("VCL|DOOR|UNLOCK|" .. tostring(e.id) .. "|" .. id)
                end
                if far <= Doors.OPEN_AT and same and not self.open[id] then
                    w.open(id)
                    self.open[id] = true
                    self.changed[id] = true
                    self.log("VCL|DOOR|OPEN|" .. tostring(e.id) .. "|" .. id)
                elseif self.open[id] and far >= Doors.REARM_AT then
                    self.open[id] = nil
                end
            else
                if self.open[id] then
                    w.close(id)
                    self.open[id] = nil
                    self.log("VCL|DOOR|CLOSE|" .. tostring(e.id) .. "|" .. id)
                end
                local l = self.locked[id]
                if not l then
                    local was = w.is_locked(id) == true
                    self.locked[id] = { was = was }
                    if not was then w.lock(id) self.changed[id] = true end
                    self.log("VCL|DOOR|LOCK|" .. tostring(e.id) .. "|" .. id .. "|was=" .. tostring(was))
                elseif not l.checked then
                    l.checked = true
                    self.log("VCL|DOOR|LOCKED|" .. tostring(e.id) .. "|" .. id .. "|now=" .. tostring(w.is_locked(id)))
                end
                if far <= Doors.REFUSE_AT and same then self:refuse(e, id) end
            end
        end
    end
end

-- To be called on every tick, with core:access().
-- entries: core:access(), or a function that gives it, called only when the doors are looked at.
function Doors:tick(dt, entries)
    self.clock = self.clock + (dt or 0)
    self.since = self.since + (dt or 0)
    if self.since < Doors.PERIOD then return end
    self.since = 0
    local ok, err = pcall(function() self:pass(type(entries) == "function" and entries() or entries) end)
    if not ok then
        self.errors = self.errors + 1
        if self.errors <= 3 then self.log("VCL|DOOR|ERROR|" .. tostring(err)) end
    end
end

-- Lists the doors around the player, to write a new catalog entry. Returns the list (also written to the log).
function Doors:survey()
    local w = self.world
    local me = w.player()
    if not me then return {} end
    local found = {}
    for _, r in ipairs({ 1.5, 2.5, 4, 6 }) do
        for _, d in ipairs(w.doors(me.x, me.y, me.z, r) or {}) do
            local id = clean_id(d.id)
            if id and not found[id] then found[id] = d end
        end
    end
    local ids = {}
    for id in pairs(found) do ids[#ids + 1] = id end
    table.sort(ids)
    self.log(string.format("VCL|DOOR|SURVEY|BEGIN|%.2f|%.2f|%.2f|doors=%d", me.x, me.y, me.z, #ids))
    local out = {}
    for _, id in ipairs(ids) do
        local d = found[id]
        local row = { id = id, x = d.x, y = d.y, z = d.z, distance = dist(me, d), locked = w.is_locked(id) == true }
        out[#out + 1] = row
        self.log(string.format("VCL|DOOR|SURVEY|DOOR|%s|%.2f|%.2f|%.2f|%.2f|locked=%s", id, row.x, row.y, row.z,
            row.distance, tostring(row.locked)))
    end
    self.log("VCL|DOOR|SURVEY|END")
    return out
end

-- To be called when the script stops: every door we opened or locked goes back to the state the game had it in
-- when this session first saw it, so that removing the mod leaves no door changed.
function Doors:release()
    local w, n = self.world, 0
    for id in pairs(self.changed) do
        local locked = self.native[id]
        if locked == true then
            pcall(w.close, id)
            pcall(w.lock, id)
            n = n + 1
        elseif locked == false then
            pcall(w.unlock, id)
            n = n + 1
        end
    end
    if n > 0 then self.log("VCL|DOOR|RELEASE|restored=" .. n) end
    self.locked, self.open, self.native, self.changed = {}, {}, {}, {}
end

return Doors
