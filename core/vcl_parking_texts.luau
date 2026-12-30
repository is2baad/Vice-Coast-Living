-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL parking texts: the plans drawn in VCL Studio (vcl_parking_link), looked at bit by bit before the link reads them: the check of
-- one plan is far more than a tick may take. What is looked at once is known by its text.
-- o.used() (optional): KiB the script holds, for the tests. o.ready() (optional) -> is the module of the plans there? Asked before each check:
-- it is let go between two of them, and compiled in ticks of its own (vcl_memory.ready), not in the one that begins the check.
-- o: link (vcl_parking_link), plan (vcl_parking_plan), and what the link asks: get, set, mode, list, bays, own, busy, log.
-- Common subset of Luau and Lua 5.1. No game call.

local X = {}
X.__index = X
X.POSES = 15                -- positions of a car looked at in one tick
X.TICKS = 3000              -- for one plan, at most
-- A check holds up to 1.5 MiB while it runs, and leaves as much to be collected ; VISE stops a script that holds 16, and VCL has its most just after
-- a start. So one at a time, whatever it is of (parkings, villas), once what the script holds has come down ; not for ever.
X.CALM, X.WAIT = 10240, 8   -- KiB (gcinfo: about a third less than what VISE counts) ; seconds
local turn = nil            -- whose check runs
local used = gcinfo or function() return 0 end      -- (Lua 5.1 and later have none)

function X.new(o)
    local self = setmetatable({ o = o, seen = {}, todo = {} }, X)
    local known = {}                                        -- plan -> what the check said
    local plan = {
        decode = function(text)
            local q = self.seen[text]
            if q and q.plan then known[q.plan] = q end
            return q and q.plan or nil
        end,
        check = function(p) local q = known[p] return q ~= nil and q.ok == true, q and q.faults or {} end,
    }
    self.link = o.link.new({ get = o.get, set = o.set, mode = o.mode, plan = plan, list = o.list, bays = o.bays, own = o.own, home = o.home, busy = o.busy, log = o.log,
        loses = o.loses, encode = o.encode })
    self.kept = self.link.kept
    for _, text in pairs(self.kept) do self:_ask(text) end
    return self
end
function X:_ask(text)
    if type(text) ~= "string" or self.seen[text] then return end
    for _, t in ipairs(self.todo) do if t == text then return end end
    self.todo[#self.todo + 1] = text
end
-- The plan of this parking, or nil: none, or not looked at yet.
function X:layout(id)
    local text = self.link.kept[id]
    if not text or not self.seen[text] then return nil end
    return self.link:layout(id)
end
-- What the Studio left: the texts are looked at first, then the link reads the box. Once a save and its garages are read.
function X:look()
    local ok, box = pcall(self.o.get, self.o.link.ORDERS)
    if not ok or type(box) ~= "table" or type(box.plans) ~= "table" or next(box.plans) == nil then return end
    local n = 0
    for _, text in pairs(box.plans) do
        n = n + 1
        if n <= self.o.link.MOST and type(text) == "string" and #text <= self.o.link.TEXT then self:_ask(text) end
    end
    self.orders = true
end
function X:busy() return self.todo[1] ~= nil end
-- A bit of it. True when a parking has another plan than before.
function X:step(dt)
    local text = self.todo[1]
    if text then
        local c = self.check
        if not c then
            if turn and turn ~= self or (self.o.used or used)() > X.CALM then
                self.since = (self.since or 0) + (dt or 0)
                if self.since < X.WAIT then return false end
            end
            if self.o.ready and not self.o.ready() then return false end
            self.since = nil
            local ok, plan = pcall(self.o.plan.decode, text)
            if ok and type(plan) == "table" then
                self.check = { plan = plan, by = self.o.plan.checker(plan), n = 0 }
                turn = self
                return false
            end
            self.seen[text] = {}
        else
            c.n = c.n + 1
            local ok, over = pcall(c.by.step, c.by, X.POSES)
            if ok and not over and c.n < X.TICKS then return false end
            if ok and over then c.plan.bare = c.by.bare end         -- (its workshop bay is dressed as far as the level bears it)
            -- (a plan is 25 KiB. Of one that is refused the links read its size and its kind before they say why: the rest is not kept)
            local good, p = c.by.ok == true, c.plan
            self.seen[text] = ok and over and { plan = good and p or { w = p.w, d = p.d, kind = p.kind }, ok = good, faults = c.by.list } or {}
        end
        self.check = nil
        if turn == self then turn = nil end
        table.remove(self.todo, 1)
        return false
    end
    -- (the game loads twice at a start: between the two nothing is his yet, and a plan would be refused and lost. A save that is only read,
    -- being damaged, takes no plan: the box stays as the Studio left it)
    local there = not self.o.loaded or self.o.loaded()
    if self.orders and there == false then return false end
    if self.orders and there == "never" then
        self.orders = nil
        return false
    end
    if self.orders then
        self.orders = nil
        self.link:orders()
    else self.link:tick(dt) end
    if self.link.kept == self.kept then return false end
    self.kept = self.link.kept
    return true
end
-- Is there something to do at the next tick? (a test, when there is not)
function X:waits() return self.todo[1] ~= nil or self.orders == true or next(self.link.waiting) ~= nil end
function X:report() return self.link:report() end

return X
