-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_paint that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local Finish = require("vcl_finishes")
local Shell = require("vcl_shell")
local Store = require("vcl_home_store")
local Paint = require("vcl_paint")
local own = require("vcl_paint")._own
local sum, windows_of, size_of, colour_of = own.sum, own.windows_of, own.size_of, own.colour_of
local Page = {}

local LETTER = { front = "f", right = "r", back = "b", left = "l" }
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
function Page._store(self, id, value)
    local ok, code = self.store:set(id, Paint.KEY, value, true)
    if ok then return true end
    -- The game would not write now: kept in memory, written by the store's next try.
    if value ~= nil and code ~= "save_failed" and code ~= "too_large" then return false, code end
    self.log("VCL|PAINT|NOT_WRITTEN|" .. id .. "|" .. tostring(code))
    return self.store:set(id, Paint.KEY, value)
end
function Page._list(self, id, h) return self.shells:stretches(id, h) end
-- Can the walls of this home be painted by hand in this colour (white, sage, blue)? true, or false and why:
-- not_ready, no_home, colour, not_painted (stone, wood or bare walls), same, another (a job in another colour is under
-- way), no_wall.
function Page.can(self, id, to)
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
function Page.start(self, id, to)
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
function Page.plan(self, id)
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
function Page.job(self, id)
    local j, h = self:_job(id)
    if not j then return nil end
    local marks, done, list = Shell.marks(j.marks), 0, self:_list(id, h)
    for _, s in ipairs(list) do if Shell.marked(marks, s.wall, s.run, s.of) then done = done + 1 end end
    return { to = j.to, from = j.from, done = done, total = #list }
end
-- Every stretch is painted: the home gets its finish. The room that stands is told first, so that it stays as it is.
function Page._finish(self, id, j, h)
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
function Page.done(self, id, n)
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
function Page.abandon(self, id)
    local j = self:job(id)
    if not j then return false, "no_job" end
    local ok, why = self:_store(id, nil)
    if not ok then return false, why end
    self.jobs[id] = nil
    self.log("VCL|PAINT|ABANDON|" .. id .. "|" .. j.done .. "/" .. j.total)
    return true, j.done
end

return require("vcl_memory").page("vcl_paint_more", Page)
