-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_parking_link that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local Link = require("vcl_parking_link")
local Page = {}

local function log(self, text) if self.o.log then self.o.log("VCL|PARKING|" .. text) end end
-- The plan drawn for this parking, or nil: the ready-made one then. A text that cannot be read any more is left where it is,
-- told once, and never half used.
function Page.layout(self, id)
    local text = self.kept[id]
    if not text then return nil end
    local have = self.plans[id]
    if have and have.text == text then return have.plan end
    local ok, plan = pcall(self.o.plan.decode, text)
    if not ok or type(plan) ~= "table" then plan = nil end
    if plan then
        local okC, good = pcall(self.o.plan.check, plan)
        if not okC or good ~= true then plan = nil end
    end
    if not plan then log(self, "LAYOUT|unreadable|" .. id) end
    self.plans[id] = { text = text, plan = plan }
    return plan
end
local function find(self, id)
    for _, p in ipairs(self.o.list() or {}) do if p.id == id then return p end end
    return nil
end
local PRIVATE = { private = true, workshop = true, collector = true }
-- May this plan be the one of the parking? The plan ; or nil, code, the place it is about.
function Page.judge(self, id, text)
    if not Link.target(id) then return nil, "bad_target" end
    if type(text) ~= "string" or #text == 0 or #text > Link.TEXT or string.find(text, "[^\32-\126]") then return nil, "unreadable" end
    local p = find(self, id)
    if not p then return nil, "unknown" end
    -- (the garages are told of the parkings a moment after the save: until then they cannot say whose it is, which is not "no")
    local own, why = self.o.own(id)
    if not own then return nil, (why == nil or why == "not_owned") and "not_owned" or "later" end
    local okD, plan = pcall(self.o.plan.decode, text)
    if not okD or type(plan) ~= "table" then return nil, "unreadable" end
    if string.sub(id, 1, 7) == "garage." and not PRIVATE[plan.kind] or string.sub(id, 1, 3) == "pk_" and plan.kind == "private" and p.kind ~= "private" then return nil, "kind" end
    local okC, good, faults = pcall(self.o.plan.check, plan)
    if not okC then return nil, "plan" end
    if not good then
        local f = type(faults) == "table" and faults[1] or {}
        for _, one in ipairs(type(faults) == "table" and faults or {}) do if one.code == "too_many_objects" then return nil, "too_big" end end
        return nil, "plan", f.n
    end
    local now, sizes = {}, {}
    for _, b in ipairs(plan.bays) do now[b.n] = b end
    for _, s in ipairs(p.spots or {}) do sizes[s.n] = s end
    local numbers = {}
    for n in pairs(self.o.bays(id) or {}) do numbers[#numbers + 1] = n end
    table.sort(numbers)
    local bays = self.o.bays(id) or {}
    for _, n in ipairs(numbers) do
        local b, was = bays[n], sizes[n]
        if (b.owner or b.car) and b.state ~= "sale" then
            local new = now[n]
            if not new or was and (new.w < was.w - 0.011 or new.l < was.l - 0.011 or was.t == "workshop" and new.t ~= "workshop") then return nil, "fewer", n end
        end
    end
    return plan
end
-- Kept first, applied after: "applied", "waiting" or "refused" and the rest of the status.
function Page.take(self, id, text)
    local plan, code, n = self:judge(id, text)
    if not plan and code == "later" then
        self.waiting[id] = text
        return "waiting|the garages are not loaded yet"
    end
    if not plan then return "refused|" .. code .. "|" .. (n and tostring(n) or "-") end
    local why = self.o.busy and self.o.busy(id) or nil
    if why then
        self.waiting[id] = text
        return "waiting|" .. why
    end
    local kept, before = {}, self.kept[id]
    for k, v in pairs(self.kept) do kept[k] = v end
    kept[id] = text
    if before ~= text then
        local ok, said = pcall(self.o.set, Link.KEPT, kept)
        if not ok or said == false then return "refused|kept|-" end
    end
    self.kept, self.waiting[id] = kept, nil
    self.plans[id] = { text = text, plan = plan }
    return "applied|" .. #plan.bays
end
local function tell(self)
    pcall(self.o.set, Link.STATUS, self.status)
end
-- The plans the Studio left. Once a save is loaded. Returns how many were read.
function Page.orders(self)
    local ok, box = pcall(self.o.get, Link.ORDERS)
    if not ok or type(box) ~= "table" or type(box.plans) ~= "table" or next(box.plans) == nil then return 0 end
    if box.mode ~= self.o.mode then
        if not self.other then self.other = true log(self, "ORDERS|kept for the other mode|" .. tostring(box.mode)) end
        return 0
    end
    local ids, n = {}, 0
    for id in pairs(box.plans) do ids[#ids + 1] = tostring(id) end
    table.sort(ids)
    self.status = {}
    -- A plan that has to wait must not be lost with the box: what waits is written back into it.
    for i, id in ipairs(ids) do
        n = n + 1
        local said = i > Link.MOST and "refused|too_many|-" or self:take(id, box.plans[id])
        self.status[string.sub(id, 1, 48)] = said
        log(self, "ORDER|" .. string.sub(id, 1, 48) .. "|" .. said)
    end
    self:_box()
    tell(self)
    return n
end
function Page._box(self)
    local left = nil
    for id, text in pairs(self.waiting) do left = left or {} left[id] = text end
    pcall(self.o.set, Link.ORDERS, { mode = self.o.mode, plans = left })
end
-- What waited (a level that stood, a car on the move) is tried again now and then.
function Page.tick(self, dt)
    if next(self.waiting) == nil then return end
    self.since = self.since + (dt or 0)
    if self.since < Link.WAIT then return end
    self.since = 0
    local ids, changed = {}, false
    for id in pairs(self.waiting) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local text = self.waiting[id]
        local said = self:take(id, text)
        if string.sub(said, 1, 7) ~= "waiting" then self.waiting[id] = nil end
        if said ~= self.status[id] then
            self.status[id], changed = said, true
            log(self, "ORDER|" .. id .. "|" .. said)
        end
    end
    if changed then self:_box() tell(self) end
end

return require("vcl_memory").page("vcl_parking_link_more", Page)
