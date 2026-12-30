-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_villa_link that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local Link = require("vcl_villa_link")
local own = require("vcl_villa_link")._own
local copy, log, find, read = own.copy, own.log, own.find, own.read
local Page = {}

-- The name written in a text, for a list: nothing else of it is read.
function Page.name(text) local n = type(text) == "string" and string.match(text, "^VV%d+|[%w_]*|([^|]*)|") return n and n ~= "" and n or "Plan" end
-- The plans drawn for a villa: { { text, used }, ... } ; the one with that number, or nil.
function Page.list(self, id) return self.all[id] or {} end
function Page.text(self, id, number)
    for _, q in ipairs(self:list(id)) do if Link.number(q.text) == number then return q.text end end
    return nil
end
-- all: what KEPT is to be. True when it is written.
function Page._keep(self, all)
    local out = {}
    for id, list in pairs(all) do
        for i, q in ipairs(list) do out[id] = out[id] or {} out[id][i] = (q.used and "+" or "") .. q.text end
    end
    local ok, said = pcall(self.o.set, Link.KEPT, out)
    if not ok or said == false then return false end
    self.all, self.unsaved = all, nil
    return true
end
-- One more plan for this villa. The one with the same name makes room for it, when it was never built ; one that was built in a save is
-- only taken away by the player (Link:forget): that save would find its ready-made house again. Returns true, or nil and why.
function Page.add(self, id, text)
    if self:text(id, Link.number(text)) then return true end
    local all, bytes, list = copy(self.all), #text, {}
    for _, q in ipairs(all[id] or {}) do if q.used or Link.name(q.text) ~= Link.name(text) then list[#list + 1] = q end end
    all[id] = list
    for _, l in pairs(all) do for _, q in ipairs(l) do bytes = bytes + #q.text end end
    if #list >= Link.EACH or bytes > Link.ALL then return nil, "no room for one more plan: delete one in the game, on the page of the villa" end
    list[#list + 1] = { text = text }
    if not self:_keep(all) then return nil, "kept" end
    return true
end
-- The plan drawn for this villa, or nil: the ready-made one then.
function Page.layout(self, id)
    local text, row = self.kept[id], find(self, id)
    if not text or not row then return nil end
    local have = self.plans[id]
    if have and have.text == text then return have.plan end
    local plan, why = read(self, text, row)
    if not plan then log(self, "LAYOUT|" .. why .. "|" .. id) end
    self.plans[id] = { text = text, plan = plan }
    return plan
end
-- What waited is tried again now and then.
function Page.tick(self, dt)
    if next(self.waiting) == nil then return end
    self.since = self.since + (dt or 0)
    if self.since < Link.WAIT then return end
    self.since = 0
    local again = {}
    for id, text in pairs(self.waiting) do again[id] = text end
    for id, text in pairs(again) do
        local said, plan = self:take(id, text)
        if string.sub(said, 1, 7) ~= "waiting" then self.waiting[id] = nil self:_box() end
        self:said(id, said, plan)
    end
end

return require("vcl_memory").page("vcl_villa_link_more", Page)
