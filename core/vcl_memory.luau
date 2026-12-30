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

-- PAGES THAT ARE LET GO. VISE keeps for ever what a module returns, so an app opened once would stay in memory for the whole evening.
-- It keeps nothing of a module that ends in an error: so a page module ends with `return Memory.page("its name", Module)`, which
-- hands the module over inside an error when M.spare asks for it, and returns it as any other module when `require` does.
-- Such a module keeps nothing of its own from one opening to the next (its tables are constants).
M.KEEP = 60                 -- seconds a page module stays after its last use
-- The start asks for most of them once, for one sum each, while everything else is being loaded: then they go sooner, or all of them
-- would be there together with it.
M.EARLY, M.BRIEF = 20, 5    -- seconds after the start, and what one stays then
-- The same while much is held: a page nobody looks at is the first thing to go. (KiB of gcinfo, what waits for the collector included: ordinary
-- play stays under it. VISE counts about a third more, and stops everything for a full collection at 14336.)
M.TIGHT, M.SHORT = 11264, 12         -- ; and the seconds one stays then: more than a plan of the Studio waits for its turn (vcl_parking_texts)
local read = gcinfo or function() return 0 end          -- (Lua 5.1 and later have none)
local asked, held, stay = nil, {}, M.KEEP
function M.page(name, module)
    if asked ~= name then return module end
    error({ page = module }, 0)
end
local function page(name)
    local h = held[name]
    if not h then
        local before = asked
        asked = name
        local ok, got = pcall(require, name)
        asked = before
        if not ok and type(got) == "table" and got.page ~= nil then got = got.page elseif not ok then error(got, 0) end
        h = { module = got }
        held[name] = h
    end
    h.left = stay
    return h.module
end
M.part = page
M.read = read
-- What a page is made with, a module of the same kind: loaded before it, in a tick of its own.
M.NEEDS = { vcl_villa_plan = "vcl_villa_plan_data", vcl_parking_plan = "vcl_parking_plan_data" }
-- ONE MODULE A TICK. A module is compiled in the tick that asks for it, and in the game that takes 10 to 30 ms: the three or four of a page
-- together stop the picture (seen on 29 Dec 2026: 57 ms for the side menu, 136 for a home told to the Studio). So who can wait asks first:
--   if not Memory.ready("vcl_menu", "vcl_letting_pages") then <again at the next tick> end
-- They are loaded one after the other by M.tick. Where nobody calls M.tick (tests), all is ready: each is loaded when it is used.
-- (and the tick that compiled one does nothing else: what waited begins at the next)
local turning, line_up, waits, bad, busy, early = false, {}, {}, {}, false, M.EARLY
local later, pause = {}, 0        -- what M.soon asked for
function M.ready(...)
    if not turning then return true end
    local all = not busy
    local function ask(name)
        if not waits[name] then waits[name], line_up[#line_up + 1] = true, name end
    end
    for i = 1, select("#", ...) do
        local name = select(i, ...)
        local h = held[name]
        if h then h.left = stay
        elseif not bad[name] then                       -- (one that cannot be loaded says why to who uses it)
            all = false
            local first = M.NEEDS[name]
            if first and not held[first] and not bad[first] then ask(first) end
            ask(name)
        end
    end
    return all
end
-- What will be of use soon (names: a list): there a little later, one now and then, so that nobody sees them come ; the others stay.
-- Nothing waits for them: what is used before its turn is loaded then, as any page.
M.PACE = 0.1                -- seconds between two of them
function M.soon(names)
    if not turning then return end
    for _, name in ipairs(names) do
        local h = held[name]
        if h then h.left = math.max(h.left, stay) elseif not later[name] and not bad[name] then later[name], later[#later + 1] = true, name end
    end
end
-- Stands for the module `name`, as M.lazy, but it goes when nothing asked for it during KEEP seconds, and comes back when asked.
function M.spare(name)
    return setmetatable({}, { __index = function(_, key)
        local h = held[name]                            -- (there already: one call less, some are asked hundreds of times a tick)
        if h then
            h.left = stay
            return h.module[key]
        end
        return page(name)[key]
    end })
end
-- fields of T that are functions of such a module: T.name(...) is module.name(...)
function M.parts(T, name, fields)
    for _, key in ipairs(fields) do
        T[key] = function(...)
            local h = held[name]
            if h then
                h.left = stay
                return h.module[key](...)
            end
            return page(name)[key](...)
        end
    end
end
-- An object of such a module (made by its `new(opts, into)`), whose code is only there while it is used: the app, the editor.
-- quick: what it answers while it rests, without the module ; empty: its fields that may hold nothing, read while it rests.
-- The object itself stays: nothing it knows is lost when the code goes.
function M.rest(name, opts, quick, empty)
    local obj, mt, made, none = {}, {}, false, {}
    for _, key in ipairs(empty or {}) do none[key] = true end
    function mt.__index(_, key)
        if none[key] then return nil end
        local q = quick and quick[key]
        if q ~= nil then return q end
        local module = page(name)
        if not made then
            made = true
            module.new(opts, obj)
            setmetatable(obj, mt)
            opts = nil
            local v = rawget(obj, key)
            if v ~= nil then return v end
        end
        return module[key]
    end
    return setmetatable(obj, mt)
end
-- The names of those that are there now, for the tests.
function M.there()
    local out = {}
    for name in pairs(held) do out[#out + 1] = name end
    table.sort(out)
    return out
end
function M.tick(dt)
    if early then
        early = early - dt
        if early <= 0 then early = nil end
    end
    stay = early and M.BRIEF or M.read() > M.TIGHT and M.SHORT or M.KEEP
    for name, h in pairs(held) do
        h.left = math.min(h.left, stay) - dt
        if h.left <= 0 then held[name] = nil end
    end
    turning = true
    local name = table.remove(line_up, 1)
    pause = pause - dt
    while not name and pause <= 0 and later[1] do
        name = table.remove(later, 1)
        later[name] = nil
        if held[name] then name = nil end
    end
    busy = name ~= nil
    if busy then pause = M.PACE end
    if name then
        waits[name] = nil
        if not pcall(page, name) then bad[name] = true end
    end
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

-- HANDLERS THAT STAY. VISE makes a new thread for every call of a handler and throws it away when the handler returns: its stack
-- grows again each time, as deep as the work goes. For this script that was 10 KiB of garbage per tick. A handler that waits for
-- the next tick instead of returning keeps its thread. But only a call that begins is told the time gone by: one handler, the
-- first of the script, goes on returning, and tells it to the others.
-- Returns first(fn), to be called once and before the others, and stay(fn), both as vise.on_tick. (No wait: all as before.)
function M.staying(on_tick, wait)
    if type(wait) ~= "function" then return on_tick, on_tick end
    local now = nil
    return function(fn)
        on_tick(function(dt)
            now = dt
            return fn(dt)
        end)
    end, function(fn)
        on_tick(function(dt)
            while true do
                fn(now or dt)
                wait(0)
            end
        end)
    end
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
