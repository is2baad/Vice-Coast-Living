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

local Shell = require("vcl_shell")
local Store = require("vcl_home_store")
local Windows = require("vcl_windows")

local Paint = {}
Paint.__index = Paint

Paint.KEY = "paint"
Paint.ODD = 5           -- seconds the home must stay another one before the job is dropped (a save being read passes by)
Paint.RETRY = 5         -- seconds between two tries to give the home its finish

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

-- Every tick. Finishes what a refusal or a stop left all painted; forgets the job of a home that became another one.
function Paint:tick(dt)
    self.clock = self.clock + (dt or 0)
    if not self.store:ready() then
        self.jobs = {}
        return
    end
    if next(self.jobs) == nil then return end
    local ids, n = self.ids or {}, 0            -- (one list, filled again)
    self.ids = ids
    for id in pairs(self.jobs) do n = n + 1 ids[n] = id end
    for i = #ids, n + 1, -1 do ids[i] = nil end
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

-- Seldom asked for: in vcl_paint_more, loaded when they are asked for.
-- (what the functions below share with this module)
Paint._own = { sum = sum, windows_of = windows_of, size_of = size_of, colour_of = colour_of }
require("vcl_memory").parts(Paint, "vcl_paint_more", { "_store", "_list", "can", "start", "plan", "job", "_finish", "done", "abandon" })

return Paint
