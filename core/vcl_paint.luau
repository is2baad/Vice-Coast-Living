-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL paint: the walls of a home at a door (vcl_remote) painted by hand, one stretch at a time. What is painted is kept as
-- a short text with the home; the room that stands follows it (vcl_remote_runtime, R:_repaint), and a room made again
-- after a restart is made in both colours. Only from one plain paint to another: the same pieces, another model.
--
-- The text, under the key "paint" of vcl_home_store: "d=f10r0b1l0,f=white,s=850x700,t=sage,w=0"
--   t, f: the new colour and the one before ; s: the size of the room, centimetres ; w: a figure made of its windows
--   d: for each wall (f r b l) its stretches in order, 1 when painted
-- The job is dropped when the walls, the size or the windows of the home are no longer those it began with.
--
-- opts: store (vcl_home_store) ; shells (the R of vcl_remote_runtime) ; home(id) -> its record, or nil ;
--   set_finish(id, finish) -> false when refused ; log
-- No game call. Common subset of Luau and Lua 5.1.

local Finish = require("vcl_finishes")
local Shell = require("vcl_shell")
local Store = require("vcl_home_store")
local Windows = require("vcl_windows")

local Paint = {}
Paint.__index = Paint

Paint.KEY = "paint"
Paint.ODD = 5           -- seconds the home must stay another one before the job is dropped (a save being read passes by)
Paint.RETRY = 5         -- seconds between two tries to give the home its finish

local LETTER = { front = "f", right = "r", back = "b", left = "l" }

function Paint.new(opts)
    local self = setmetatable({}, Paint)
    self.store, self.shells, self.home, self.set_finish = opts.store, opts.shells, opts.home, opts.set_finish
    self.log = opts.log or function() end
    self.jobs, self.clock = {}, 0
    self.shells.paint = function(id, h)
        local j = self:_job(id, h)
        return j and { to = j.to, done = j.marks } or nil
    end
    return self
end

local function sum(text)
    local n = 0
    for i = 1, #text do n = (n * 31 + string.byte(text, i)) % 99991 end
    return n
end
local function windows_of(h) return h.finish and Windows.clean(h.finish.windows) or "" end
local function size_of(h) return string.format("%dx%d", math.floor(h.w * 100 + 0.5), math.floor(h.d * 100 + 0.5)) end
-- The plain paint of the walls now, or nil. Walls without a finish are white as soon as the room has openings.
local function colour_of(h)
    local id = h.finish and h.finish.walls
    if id then return Shell.plain(id) and id or nil end
    return (windows_of(h) ~= "" or h.place) and "white" or nil
end

local function marks_text(list, marked)
    local by = {}
    for _, s in ipairs(list) do
        by[s.wall] = by[s.wall] or {}
        by[s.wall][s.run] = marked(s) and "1" or "0"
    end
    local out = {}
    for _, wall in ipairs({ "front", "right", "back", "left" }) do
        if by[wall] then out[#out + 1] = LETTER[wall] .. table.concat(by[wall]) end
    end
    return table.concat(out)
end
local function text_of(j)
    return Store.pack({ t = j.to, f = j.from, s = j.size, d = j.marks, w = j.sum })
end

function Paint:_store(id, value)
    local ok, code = self.store:set(id, Paint.KEY, value, true)
    if ok then return true end
    -- The game would not write now: kept in memory, written by the store's next try.
    if value ~= nil and code ~= "save_failed" and code ~= "too_large" then return false, code end
    self.log("VCL|PAINT|NOT_WRITTEN|" .. id .. "|" .. tostring(code))
    return self.store:set(id, Paint.KEY, value)
end

-- The job under way in a home, its record; nil when there is none, or when the home is not the one it began in.
-- The stored text rules: another save, or a home sold, is seen at once.
function Paint:_job(id, h)
    local text = self.store:get(id, Paint.KEY)
    local j = self.jobs[id]
    if not text then
        self.jobs[id] = nil
        return nil
    end
    if not j or j.text ~= text then
        local t = Store.unpack(text)
        j = { text = text, to = t.t, from = t.f, size = t.s, marks = t.d, sum = t.w }
        j.bad = type(j.marks) ~= "string" or not Shell.plain(j.to) or not Shell.plain(j.from) or type(j.size) ~= "string"
        self.jobs[id] = j
    end
    h = h or self.home(id)
    if not h then return nil end
    -- Looked at every tick: the texts are only read again when they are other ones.
    local win = h.finish and h.finish.windows or ""
    if j.win ~= win or j.w ~= h.w or j.d ~= h.d then
        j.win, j.w, j.d = win, h.w, h.d
        j.same = not j.bad and j.size == size_of(h) and j.sum == sum(windows_of(h))
    end
    if j.same and colour_of(h) == j.from then
        j.odd = nil
        return j, h
    end
    j.odd = j.odd or self.clock
    return nil
end

function Paint:_list(id, h) return self.shells:stretches(id, h) end

-- Can the walls of this home be painted by hand in this colour (white, sage, blue)? true, or false and why:
-- not_ready, no_home, colour, not_painted (stone, wood or bare walls), same, another (a job in another colour is under
-- way), no_wall.
function Paint:can(id, to)
    if not self.store:ready() then return false, "not_ready" end
    if not Shell.plain(to) then return false, "colour" end
    local h = self.home(id)
    if not h then return false, "no_home" end
    local j = self:_job(id, h)
    if j then
        if j.to == to then return true end
        return false, "another"
    end
    local from = colour_of(h)
    if not from then return false, "not_painted" end
    if from == to then return false, "same" end
    if #self:_list(id, h) == 0 then return false, "no_wall" end
    return true
end

-- Begins, or goes on when it is the same colour. Nothing changes on the walls yet. true, or false and why.
function Paint:start(id, to)
    local ok, why = self:can(id, to)
    if not ok then return false, why end
    local h = self.home(id)
    if self:_job(id, h) then return true end
    local j = { to = to, from = colour_of(h), size = size_of(h), sum = sum(windows_of(h)) }
    j.marks = marks_text(self:_list(id, h), function() return false end)
    ok, why = self:_store(id, text_of(j))
    if not ok then return false, why end
    self.log("VCL|PAINT|START|" .. id .. "|" .. j.from .. "|" .. to)
    return true
end

-- The stretches of the walls in walking order, copies: { n, wall, x, y, z, h, metres, done, stand } (see vcl_shell).
-- Without a job, what there would be to paint.
function Paint:plan(id)
    local h = self.home(id)
    if not h then return {} end
    local j = self:_job(id, h)
    local marks, out = Shell.marks(j and j.marks), {}
    for i, s in ipairs(self:_list(id, h)) do
        out[i] = { n = s.n, wall = s.wall, x = s.x, y = s.y, z = s.z, h = s.h, metres = s.metres, stand = s.stand,
            done = Shell.marked(marks, s.wall, s.run, s.of) }
    end
    return out
end

function Paint:job(id)
    local j, h = self:_job(id)
    if not j then return nil end
    local marks, done, list = Shell.marks(j.marks), 0, self:_list(id, h)
    for _, s in ipairs(list) do if Shell.marked(marks, s.wall, s.run, s.of) then done = done + 1 end end
    return { to = j.to, from = j.from, done = done, total = #list }
end

-- Every stretch is painted: the home gets its finish. The room that stands is told first, so that it stays as it is.
function Paint:_finish(id, j, h)
    j.retry = self.clock + Paint.RETRY
    pcall(self.shells.painting, self.shells, id, h)
    local finish = Finish.clean(h.finish) or {}
    finish.walls = j.to
    local ok, res = pcall(self.set_finish, id, finish)
    if not ok or res == false then
        self.log("VCL|PAINT|FINISH|" .. id .. "|refused|" .. tostring(res))
        return false
    end
    self:_store(id, nil)
    self.jobs[id] = nil
    self.log("VCL|PAINT|FINISH|" .. id .. "|" .. j.to)
    return true
end

-- Stretch n is painted. Returns true and how many are left (0: the home has its new finish, or will within seconds
-- when it was refused), or false and why: no_job, no_stretch, or the code of the store.
function Paint:done(id, n)
    local j, h = self:_job(id)
    if not j then return false, "no_job" end
    local marks, list, found, left = Shell.marks(j.marks), self:_list(id, h), false, 0
    local function marked(s) return s.n == n or Shell.marked(marks, s.wall, s.run, s.of) end
    for _, s in ipairs(list) do
        if s.n == n then found = true end
        if not marked(s) then left = left + 1 end
    end
    if not found then return false, "no_stretch" end
    local was = j.marks
    j.marks = marks_text(list, marked)
    if j.marks ~= was then
        local text = text_of(j)
        local ok, why = self:_store(id, text)
        if not ok then
            j.marks = was
            return false, why
        end
        j.text = text
        self.log(string.format("VCL|PAINT|DONE|%s|%d|left=%d", id, n, left))
    end
    if left == 0 then self:_finish(id, j, h) end
    return true, left
end

-- Given up: the walls that stand go back to their former colour, one stretch at a time. Returns true and how many
-- stretches were painted for nothing, or false and why.
function Paint:abandon(id)
    local j = self:job(id)
    if not j then return false, "no_job" end
    local ok, why = self:_store(id, nil)
    if not ok then return false, why end
    self.jobs[id] = nil
    self.log("VCL|PAINT|ABANDON|" .. id .. "|" .. j.done .. "/" .. j.total)
    return true, j.done
end

-- Every tick. Finishes what a refusal or a stop left all painted; forgets the job of a home that became another one.
function Paint:tick(dt)
    self.clock = self.clock + (dt or 0)
    if not self.store:ready() then
        self.jobs = {}
        return
    end
    local ids = {}
    for id in pairs(self.jobs) do ids[#ids + 1] = id end
    for _, id in ipairs(ids) do
        local j, h = self:_job(id)
        if j then
            if self.clock >= (j.retry or 0) and not string.find(j.marks, "0", 1, true) then self:_finish(id, j, h) end
        else
            j = self.jobs[id]
            if j and (j.bad or j.odd and self.clock - j.odd >= Paint.ODD) then
                self:_store(id, nil)
                self.jobs[id] = nil
                self.log("VCL|PAINT|DROPPED|" .. id .. "|" .. (j.bad and "unreadable" or "the home changed"))
            end
        end
    end
end

return Paint
