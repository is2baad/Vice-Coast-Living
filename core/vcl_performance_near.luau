-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_performance for where he is (a home, a door): in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local P = require("vcl_performance")
local floor, max, sqrt, ceil = math.floor, math.max, math.sqrt, math.ceil
local own = require("vcl_performance")._near
local Governor, free = own.Governor, own.free
local Page = {}

-- Returns true when the frame counts.
function Page.feed(self, dt)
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
function Page.full(self) return self.window ~= nil and self.n > 0 and self.seconds >= self.window end
-- Median and low rate, in frames per second; nil when nothing was measured.
function Page.stats(self)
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
function Page.governor()
    return setmetatable({ level = 0, gain = {}, low_for = 0, good_for = 0, since_back = math.huge, stopped = false, locked = false }, Governor)
end
-- elapsed: seconds since the last look. fps: the median of a full window, or nil when there is none. can: is there enough
-- small decor? Returns "reduce", "undo", "restore" or "again" (the level changed), "kept" (the step helped), or nil.
function Page.look(self, elapsed, fps, can)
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
-- The longest side of a small decor model, in metres; nil for anything else. def: its entry in the catalogue.
function Page.size(self, model, def)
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
local function number(v, form) return type(v) == "number" and string.format(form, v) or "-" end
-- One line in the log: a step (rates of the last seconds) or the end of a visit (rates of the whole visit).
function Page.line(self, event, meter, resting)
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
function Page.begin(self, id)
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
function Page.finish(self)
    local v = self.visit
    if not v then return end
    self:line("leave", v.meter)
    v.home.left = self.clock
    v.home.gov.try, v.home.gov.low_for, v.home.gov.good_for = nil, 0, 0
    self.visit = nil
end
-- The small decor of the home, a few pieces a tick. v.list: the pieces of the runtime, with their size.
function Page.scan(self, v)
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
-- Chooses what rests at this level: what looks smallest from where he stands. Returns how many.
function Page.apply(self, v)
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
-- "auto" or "all" (always everything), kept with the furnishing preferences.
function Page.set_mode(self, mode)
    self.mode = mode == "all" and "all" or "auto"
    if self.o.prefs then self.o.prefs.set(P.KEY, self.mode) end
    self.log("VCL|PERF|MODE|" .. self.mode)
    for _, h in pairs(self.homes) do h.gov = P.governor() end        -- decided afresh
    self.runtime:wake_all()
end
-- For the menu: { small (nil while they are being counted), resting, mode }.
function Page.summary(self, id)
    local v = self.visit
    return { small = v and v.id == id and v.small or nil, resting = self.runtime:status(id).resting, mode = self.mode }
end
-- The script stops: the line of the visit is written. The objects are the business of the runtime.
function Page.stop(self)
    self:finish()
end

return require("vcl_memory").page("vcl_performance_near", Page)
