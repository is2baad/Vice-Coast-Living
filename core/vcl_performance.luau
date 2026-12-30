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

local min = math.min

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

-- Governor ----------------------------------------------------------------------------------------------------
-- level: how many steps are taken (0 to #P.SHARES). Each step is a trial: the first rate measured after it says whether
-- it helped. One that did not is taken back, and no other is tried. A step back needs the rate to stay good without what
-- the step had brought; if it is slow again soon after, the step is taken again for good.
local Governor = {}
Governor.__index = Governor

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

-- What may rest: small decor made by us that the player did not touch.
local function free(e)
    return not e.pinned and not e.adopted and not e.preview and not e.slow and e.state ~= "gone" and e.state ~= "invalid" and e.state ~= "failed"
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

-- For where he is: in vcl_performance_near, loaded when they are asked for.
-- (what the functions below share with this module)
P._near = { Governor = Governor, free = free }
require("vcl_memory").parts(Meter, "vcl_performance_near", { "feed", "full", "stats" })
require("vcl_memory").parts(P, "vcl_performance_near", { "governor" })
require("vcl_memory").parts(Governor, "vcl_performance_near", { "look" })
require("vcl_memory").parts(Classes, "vcl_performance_near", { "size" })
require("vcl_memory").parts(Watch, "vcl_performance_near", { "line", "begin", "finish", "scan", "apply", "set_mode", "summary", "stop" })

return P
