-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL memory: modules that are loaded when they are used, not before. VISE gives a script 16 MiB for everything, and what
-- `require` has loaded stays until the script stops: a page nobody opens should not be there.
-- Logic only, no game call.

local M = {}

-- Stands for the module `name`, and loads it the first time one of its fields is read or written.
-- (For a module that is a table of functions: # and pairs do not see what is behind.)
function M.lazy(name)
    local mt = {}
    local function real()
        local module = require(name)
        mt.__index, mt.__newindex = module, module          -- from now on it costs one step
        return module
    end
    function mt.__index(_, key) return real()[key] end
    function mt.__newindex(_, key, value) real()[key] = value end
    return setmetatable({}, mt)
end

-- WHAT THE SCRIPT HOLDS, in the log (trial mode only: for who tests).
--   VCL|MEM|<moment>|used=6120|low=5710|high=8010       KiB, all three
-- gcinfo counts what is not collected yet. So a moment is not one figure: it is watched for some seconds, and `low`, right
-- after a collection, is what is really held. (VISE's own line, "Luau heap near its budget", counts whole pages: about a
-- third more.) One figure read per tick, nothing made but the line.
M.WATCH = 20                -- seconds
M.EVERY = 600               -- with no moment for so long: a line all the same (what grows for hours shows here)
local Log = {}
Log.__index = Log
function M.log(say, read)
    return setmetatable({ say = say, read = read or gcinfo, low = math.huge, high = 0, left = 0, idle = 0, name = nil }, Log)
end
local function line(self, used)
    self.say(string.format("VCL|MEM|%s|used=%d|low=%d|high=%d", self.name, used, self.low, self.high))
    self.name, self.idle = nil, 0
end
-- Something that counts happened (a home entered, left...). The one watched until now is told with what was seen of it.
function Log:moment(name)
    if self.name and self.high > 0 then line(self, self.read()) end
    self.name, self.left, self.low, self.high = name, M.WATCH, math.huge, 0
end
function Log:tick(dt)
    if not self.name then
        self.idle = self.idle + dt
        if self.idle < M.EVERY then return end
        self:moment("running")
    end
    local used = self.read()
    if used < self.low then self.low = used end
    if used > self.high then self.high = used end
    self.left = self.left - dt
    if self.left <= 0 then line(self, used) end
end

-- KEPT RUNNING. A tick that needs more steps than VISE allows (120 000), or an error nobody caught, stops its handler for good:
-- the rest of VCL would stay on the screen, dead, until the script is loaded again. VISE takes handlers only while the script
-- starts, and 8 at most for a script: so a spare one is there from the start, which only watches, and does the work itself once
-- the first has stopped. MOST spares, one after the other: what fails each time is not tried for ever.
-- o.run(dt): the work of a tick ; o.on_tick(fn): vise.on_tick ; o.log(text)
M.STILL = 60                -- ticks without the work before it is said to be stopped
M.MOST = 1
function M.kept(o)
    local at, beat, seen, still = 0, 0, 0, 0
    for i = 0, M.MOST do
        o.on_tick(function(dt)
            if at == i then
                beat = beat + 1
                return o.run(dt)
            end
            if at ~= i - 1 then return end              -- each one watches the one before it
            if beat ~= seen then
                seen, still = beat, 0
                return
            end
            still = still + 1
            if still < M.STILL then return end
            at, still = i, 0
            o.log("VCL|CORE|STOPPED|goes on|" .. i .. " of " .. M.MOST)
        end)
    end
end

return M
