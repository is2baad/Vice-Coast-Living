-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL performance: the frame rate in a furnished home, measured, and protected when it stays low.
--
--   P.meter(window)   median and low frame rate over the last seconds, from the dt of each tick and nothing else
--   P.governor()      the decision: one step less, one step more, or nothing. Never back and forth.
--   P.classes(data)   which models of the catalogue are small decor
--   P.new(o)          the three together, for the home the player stands in
--
-- When the rate stays low, some SMALL DECOR (cups, books, vases, ornaments) is put to rest: its object leaves the world
-- for a while (vcl_furniture_runtime), the farthest and smallest first, the nearest never. The saved furniture is not
-- read, changed or written here. Seats, beds, lamps, tables, kitchen units, doors and walls never rest.
-- NOT seen in game yet: the thresholds are first values, to be set with the VCL|PERF lines of the log.
-- No game call. Common subset of Luau and Lua 5.1.

local P = {}

-- The meter
P.PAUSE = 0.2            -- seconds: a longer frame is a pause or a loading (VISE never gives more than 0.25)
P.BREATH = 0.5           -- seconds left out after such a frame
P.WINDOW = 5             -- seconds the decision looks back on
P.WORST = 0.05           -- the low rate: the one the slowest frames stay under, for this share of them
-- The decision (frames per second)
P.LOW = 28               -- under this, the home is too slow. Below 30: a game held at 30 is not a slow home
P.BACK = 33              -- from this on, things may come back
P.HOLD = 4               -- seconds under LOW, after a full window, before a step
P.CALM = 30              -- seconds at a good rate before a step back
P.GAIN, P.GAIN_FPS = 0.03, 0.5      -- a step that brings less (share of the rate, frames per second) brought nothing
P.AGAIN = 300            -- seconds: slow again so soon after a step back, and there is no other step back
P.SHARES = { 0.3, 0.6, 0.85 }       -- how much of the small decor rests at each step: the nearest always stands
P.LEAST = 6              -- small objects: with fewer, nothing is tried
-- Small decor
P.SIDE = 0.6             -- metres: no side is longer
P.VOLUME = 0.06          -- cubic metres
-- In the home
P.LOOK = 0.5             -- seconds between two looks
P.SETTLE = 1             -- seconds without anything coming or going before the meter counts
P.AFTER_EDIT = 5         -- seconds after edit mode before things may rest again
P.RERANK = 20            -- seconds between two choices of what rests, when he walked
P.WALKED = 4             -- metres
P.STICKY = 0.7           -- what rests already is preferred, so that a choice changes little
P.AWAY = 10              -- seconds outside before the visit is over, when the home still stands
P.REMEMBER = 600         -- seconds a home keeps what was decided for it
P.SCAN = 40              -- pieces looked at per tick
P.KEY = "small_decor"    -- the setting: "auto" or "all"

local floor, max, min, sqrt, ceil = math.floor, math.max, math.min, math.sqrt, math.ceil

-- Meter -------------------------------------------------------------------------------------------------------
-- Frames are counted by length, a millisecond a box, so that a frame costs the same however long the window is.
local Meter = {}
Meter.__index = Meter

-- window: seconds, or nil for everything since the last clear.
function P.meter(window)
    local m = setmetatable({ window = window }, Meter)
    m:clear()
    return m
end

function Meter:clear()
    self.count, self.sum = {}, {}       -- [ms] = frames, and their seconds
    self.n, self.seconds, self.skip = 0, 0, 0
    self.first, self.last, self.ring = 1, 0, {}
end

-- Returns true when the frame counts.
function Meter:feed(dt)
    if type(dt) ~= "number" or not (dt > 0) then return false end
    if dt >= P.PAUSE then
        self.skip = P.BREATH
        return false
    end
    if self.skip > 0 then
        self.skip = self.skip - dt
        return false
    end
    local box = floor(dt * 1000)
    self.count[box] = (self.count[box] or 0) + 1
    self.sum[box] = (self.sum[box] or 0) + dt
    self.n, self.seconds = self.n + 1, self.seconds + dt
    if self.window then
        self.last = self.last + 1
        self.ring[self.last] = dt
        while self.first < self.last and self.seconds - self.ring[self.first] >= self.window do
            local old = self.ring[self.first]
            local b = floor(old * 1000)
            self.ring[self.first] = nil
            self.first = self.first + 1
            self.count[b], self.sum[b] = self.count[b] - 1, self.sum[b] - old
            self.n, self.seconds = self.n - 1, self.seconds - old
        end
    end
    return true
end

function Meter:full() return self.window ~= nil and self.n > 0 and self.seconds >= self.window end

-- Median and low rate, in frames per second; nil when nothing was measured.
function Meter:stats()
    if self.n == 0 then return nil end
    local half, worst = (self.n + 1) / 2, max(1, self.n * P.WORST)
    local seen, low = 0, nil
    for b = floor(P.PAUSE * 1000), 0, -1 do         -- the slowest first
        local c = self.count[b]
        if c and c > 0 then
            seen = seen + c
            local rate = c / self.sum[b]
            if not low and seen >= worst then low = rate end
            if seen >= half then return rate, low end
        end
    end
    return nil
end

-- Governor ----------------------------------------------------------------------------------------------------
-- level: how many steps are taken (0 to #P.SHARES). Each step is a trial: the first rate measured after it says whether
-- it helped. One that did not is taken back, and no other is tried. A step back needs the rate to stay good without what
-- the step had brought; if it is slow again soon after, the step is taken again for good.
local Governor = {}
Governor.__index = Governor

function P.governor()
    return setmetatable({ level = 0, gain = {}, low_for = 0, good_for = 0, since_back = math.huge, stopped = false, locked = false }, Governor)
end

-- elapsed: seconds since the last look. fps: the median of a full window, or nil when there is none. can: is there enough
-- small decor? Returns "reduce", "undo", "restore" or "again" (the level changed), "kept" (the step helped), or nil.
function Governor:look(elapsed, fps, can)
    self.since_back = self.since_back + elapsed
    if not fps then
        self.low_for = 0
        return nil
    end
    local try = self.try
    if try then
        self.try = nil
        if try.down then
            local gain = fps - try.before
            if gain < max(P.GAIN_FPS, try.before * P.GAIN) then
                self.level, self.stopped = self.level - 1, true
                return "undo"
            end
            self.gain[self.level] = gain
            return "kept"
        end
    end
    if fps < P.LOW then
        self.good_for = 0
        self.low_for = self.low_for + elapsed
        if self.low_for < P.HOLD then return nil end
        self.low_for = 0
        if self.level >= #P.SHARES then return nil end
        if self.since_back < P.AGAIN then               -- the step back was a mistake
            self.level, self.locked, self.since_back = self.level + 1, true, math.huge
            return "again"
        end
        if self.stopped or not can then return nil end
        self.level = self.level + 1
        self.try = { down = true, before = fps }
        return "reduce"
    end
    self.low_for = 0
    if self.level > 0 and not self.locked and fps >= max(P.BACK, P.LOW + (self.gain[self.level] or 0) + 1) then
        self.good_for = self.good_for + elapsed
        if self.good_for >= P.CALM then
            self.good_for, self.since_back = 0, 0
            self.level = self.level - 1
            return "restore"
        end
    else
        self.good_for = 0
    end
    return nil
end

-- Small decor -------------------------------------------------------------------------------------------------
-- The sub-categories of the catalogue it is taken from, then the names that never are, wherever they stand.
P.DECOR = {
    kitchen = { utensils = true, food = true }, bathroom = { accessories = true },
    deco = { ornaments = true, clocks = true, frames = true, clutter = true, sculptures = true, plants = true, everyday = true,
        books = true, vases = true },
    bar = { groceries = true, drinks = true },
}
P.NEVER = { "lamp", "light", "lantern", "candle", "neon", "chair", "stool", "seat", "sofa", "couch", "bench", "_bed", "_table",
    "door", "_tap", "faucet", "sink", "rail", "shower", "toilet", "stove", "fridge" }

local Classes = {}
Classes.__index = Classes

function P.classes(data) return setmetatable({ data = data, known = {}, count = 0 }, Classes) end

-- Always ready: a class is looked for in the catalogue when a model is asked, and kept for the last ones.
function Classes:warm() return true end
P.KNOWN = 256

-- The longest side of a small decor model, in metres; nil for anything else. def: its entry in the catalogue.
function Classes:size(model, def)
    local known = self.known[model]
    if known ~= nil then return known or nil end
    if not def or not def.bb_min or not def.bb_max then return nil end
    local size = false
    local e = def.cat and def or self.data.find(def.pattern)
    local from = e and e.cat and P.DECOR[e.cat.id]
    if from and from[e.sub.id] then
        local a, b, c = def.bb_max[1] - def.bb_min[1], def.bb_max[2] - def.bb_min[2], def.bb_max[3] - def.bb_min[3]
        if a <= P.SIDE and b <= P.SIDE and c <= P.SIDE and a * b * c <= P.VOLUME then size = max(a, b, c, 0.01) end
        for _, word in ipairs(P.NEVER) do
            if string.find(model, word, 1, true) then size = false break end
        end
    end
    if self.count >= P.KNOWN then self.known, self.count = {}, 0 end
    self.known[model], self.count = size, self.count + 1
    return size or nil
end

-- In the home -------------------------------------------------------------------------------------------------
-- o: runtime (vcl_furniture_runtime), data (the catalogue data), def(model), where() -> home id, x, y, z or nil,
--    editing() (edit mode or a piece in hand), busy() (a menu, a passage: nothing is measured), settled(id) (optional:
--    the other parts of the home stand too), prefs { get, set } (optional), log
local Watch = {}
Watch.__index = Watch

function P.new(o)
    local self = setmetatable({ o = o, runtime = o.runtime, log = o.log or function() end, clock = 0, look_in = 0, since = 0 }, Watch)
    self.classes = P.classes(o.data)
    self.recent = P.meter(P.WINDOW)
    self.mode = o.prefs and o.prefs.get(P.KEY) == "all" and "all" or "auto"
    self.homes = {}             -- [id] = { gov, left (when he left) }
    self.calm, self.steady = 0, false
    return self
end

local function number(v, form) return type(v) == "number" and string.format(form, v) or "-" end

-- One line in the log: a step (rates of the last seconds) or the end of a visit (rates of the whole visit).
function Watch:line(event, meter, resting)
    local v = self.visit
    local median, low = meter:stats()
    if event ~= "leave" then            -- at the end of a visit the home may be gone: what was last seen in it
        local s = self.runtime:status(v.id)
        v.objects, v.resting = s.live, resting or s.resting
    end
    self.log(string.format("VCL|PERF|%s|fps_median=%s|fps_low=%s|objects=%s|small=%s|resting=%s|load_seconds=%s|unload_seconds=%s|event=%s|level=%d",
        v.id, number(median, "%.1f"), number(low, "%.1f"), number(v.objects, "%d"), number(v.small, "%d"), number(v.resting, "%d"),
        number(v.load, "%.1f"), number(v.unload, "%.1f"), event, v.home.gov.level))
end

function Watch:begin(id)
    local h = self.homes[id]
    if not h or (h.left and self.clock - h.left >= P.REMEMBER) then
        h = { gov = P.governor() }
        self.homes[id] = h
        self.runtime:set_resting(id, nil)
    end
    self.visit = { id = id, home = h, meter = P.meter(), ranked = self.clock }
    self.recent:clear()
    self.calm = 0
end

function Watch:finish()
    local v = self.visit
    if not v then return end
    self:line("leave", v.meter)
    v.home.left = self.clock
    v.home.gov.try, v.home.gov.low_for, v.home.gov.good_for = nil, 0, 0
    self.visit = nil
end

-- The small decor of the home, a few pieces a tick. v.list: the pieces of the runtime, with their size.
function Watch:scan(v)
    if not self.classes:warm(150) then return end
    local p = self.runtime.active[v.id]
    if not p or p.version == -1 or (v.from == p and v.version == p.version) then return end
    if not v.scan or v.scan.p ~= p or v.scan.version ~= p.version then v.scan = { p = p, version = p.version, i = 0, list = {} } end
    local s = v.scan
    for _ = 1, P.SCAN do
        s.i = s.i + 1
        local uid = p.order[s.i]
        if uid == nil then
            local before = v.list
            v.list, v.small, v.from, v.version, v.scan = s.list, #s.list, p, s.version, nil
            if before then v.again = true end           -- a thing was lit, or removed: chosen again
            return
        end
        local e = p.ents[uid]
        local size = e and floor((e.flags or 0) / 2) % 2 == 0 and self.classes:size(e.model, self.o.def(e.model))   -- bit 1: it gives light
        if size then s.list[#s.list + 1] = { e = e, size = size } end
    end
end

-- What may rest: small decor made by us that the player did not touch.
local function free(e)
    return not e.pinned and not e.adopted and not e.preview and not e.slow and e.state ~= "gone" and e.state ~= "invalid" and e.state ~= "failed"
end

-- Chooses what rests at this level: what looks smallest from where he stands. Returns how many.
function Watch:apply(v)
    local level = self.mode == "auto" and v.home.gov.level or 0
    v.again, v.ranked, v.x, v.y, v.z = nil, self.clock, self.x, self.y, self.z
    if level == 0 or not v.list then
        self.runtime:set_resting(v.id, nil)
        return 0
    end
    local all = {}
    for _, d in ipairs(v.list) do
        local e = d.e
        if free(e) then
            local far = sqrt((e.x - self.x) ^ 2 + (e.y - self.y) ^ 2 + (e.z - self.z) ^ 2)
            all[#all + 1] = { uid = e.uid, looks = d.size / max(far, 1) * (e.state == "rest" and P.STICKY or 1) }
        end
    end
    table.sort(all, function(a, b)
        if a.looks ~= b.looks then return a.looks < b.looks end
        return a.uid < b.uid
    end)
    local set, n = {}, ceil(#all * P.SHARES[level])
    local now, same = self.runtime.rest[v.id] or {}, true
    for i = 1, n do
        set[all[i].uid] = true
        if not now[all[i].uid] then same = false end
    end
    for uid in pairs(now) do if not set[uid] then same = false end end
    if not same then self.runtime:set_resting(v.id, n > 0 and set or nil) end
    return n
end

-- Is there enough small decor for one step more?
local function enough(v)
    local n = 0
    for _, d in ipairs(v.list or {}) do if free(d.e) then n = n + 1 end end
    return n >= P.LEAST
end

function Watch:look(elapsed)
    local id, x, y, z = self.o.where()
    local v = self.visit
    if v and id == v.id then
        v.away, v.gone = nil, nil
    elseif v then
        v.away = v.away or 0
        if (id or v.away >= P.AWAY) and not v.gone then self:finish() end
    end
    if not self.visit and id then self:begin(id) end
    v = self.visit
    if not v or v.away then return end
    self.x, self.y, self.z = x, y, z
    local p = self.runtime.active[id]
    if not p then return end
    v.load = p.load_seconds
    if self.lifted then return end
    if not v.shown and v.list then              -- back in a home where things rested
        v.shown = true
        if v.home.gov.level > 0 then self:apply(v) end
    end
    local gov = v.home.gov
    if v.again then self:apply(v) end
    if self.mode ~= "auto" or not v.list then return end
    local fps = self.steady and self.recent:full() and self.recent:stats() or nil
    local what = gov:look(elapsed, fps, enough(v))
    if what then
        self:line(what, self.recent, what ~= "kept" and self:apply(v) or nil)
        if what ~= "kept" then self.recent:clear() end
    elseif gov.level > 0 and not gov.try and self.clock - v.ranked >= P.RERANK
        and (x - v.x) ^ 2 + (y - v.y) ^ 2 + (z - v.z) ^ 2 > P.WALKED ^ 2 then
        self:apply(v)
    end
end

function Watch:tick(dt)
    if type(dt) ~= "number" or not (dt > 0) then return end
    self.clock = self.clock + dt
    -- Edit mode: everything stands, at once and for as long as it lasts.
    if self.o.editing and self.o.editing() then
        if not self.lifted then self.runtime:wake_all() end
        self.lifted = P.AFTER_EDIT
    elseif self.lifted then
        self.lifted = self.lifted - dt
        if self.lifted <= 0 then
            self.lifted = nil
            if self.visit then self.visit.again = self.visit.home.gov.level > 0 or nil end
        end
    end
    local v = self.visit
    if v then
        if v.away then
            v.away = v.away + dt
            if v.gone or not self.runtime.active[v.id] then v.unload = v.away end
            if v.gone then
                self:finish()           -- a tick later: the frame in which the objects went is counted too
            elseif v.unload then
                v.gone = true
            end
        else
            self:scan(v)
        end
        local still = not v.away and not self.lifted and not (self.o.busy and self.o.busy()) and self.runtime:settled(v.id)
            and (self.o.settled == nil or self.o.settled(v.id))
        if not still then
            self.calm = 0
            if self.steady then self.steady = false self.recent:clear() end
        elseif not self.steady then
            self.calm = self.calm + dt
            if self.calm >= P.SETTLE then self.steady = true end
        else
            self.recent:feed(dt)
            v.meter:feed(dt)
        end
    end
    self.since, self.look_in = self.since + dt, self.look_in - dt
    if self.look_in <= 0 then
        local elapsed = self.since
        self.look_in, self.since = P.LOOK, 0
        if self.visit and not self.visit.away then      -- for the line at the end: what stands while he is here
            local s = self.runtime:status(self.visit.id)
            if s.active then self.visit.objects, self.visit.resting = s.live, s.resting end
        end
        self:look(elapsed)
    end
end

-- "auto" or "all" (always everything), kept with the furnishing preferences.
function Watch:set_mode(mode)
    self.mode = mode == "all" and "all" or "auto"
    if self.o.prefs then self.o.prefs.set(P.KEY, self.mode) end
    self.log("VCL|PERF|MODE|" .. self.mode)
    for _, h in pairs(self.homes) do h.gov = P.governor() end        -- decided afresh
    self.runtime:wake_all()
end

-- For the menu: { small (nil while they are being counted), resting, mode }.
function Watch:summary(id)
    local v = self.visit
    return { small = v and v.id == id and v.small or nil, resting = self.runtime:status(id).resting, mode = self.mode }
end

-- The script stops: the line of the visit is written. The objects are the business of the runtime.
function Watch:stop()
    self:finish()
end

return P
