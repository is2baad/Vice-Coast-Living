-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL villa link: the villas drawn in VCL Studio, received by the game, and what the Studio is told of the villas. The same three texts
-- as for the parkings (vcl_parking_link), kept by VISE for this script, outside the save games ; read by tools/studio_bridge.py.
--   KEY     game -> Studio: { mode, villas = { id = "his 0/1|levels|WxD|name" }, plans = { id = the plan it has now, or "@" and the end of
--           its text when it is one of KEPT }, worth = { id = what its building work was paid } }
--   ORDERS  Studio -> game: { mode, plans = { id = plan } }, emptied once read
--   STATUS  game -> Studio: { id = "applied|..", "waiting|why" or "refused|code|.." }
--   KEPT    the plans drawn for each villa: { id = { text, ... } }, "+" before one that was built in a save. The same for all saves: WHICH
--           one stands in a save is written in that save (vcl_villa_homes), by the number at the end of the text.
-- A plan gives no villa and no car, and it holds no price. Where works are paid (o.works) a good one is kept and waits for his order in the
-- game ; else it is built at once, and refused when a car or a piece of furniture of his would lose its floor.
-- The texts are looked at bit by bit before (vcl_parking_texts): plan.decode and plan.check only repeat what was found.
-- o: { get, set, mode, plan = { decode, check }, log ; list() -> { { id, name, plan, w, d }, ... } (w, d: its plot) ; own(id) -> bool
--      busy(id) -> why it cannot change now, or nil ; loses(id, plan) -> what he would lose, or nil, and where ; encode(plan)
--      works(id, text, plan) (optional) -> what is said of a plan that waits for its works ; built(id, number) (optional): it stands from now on
--      told(id, said, plan) (optional): something was said of the plan sent for it ; worth(id) (optional) }
-- Common subset of Luau and Lua 5.1. No game call.

local Link = { KEY = "vcl_villas", ORDERS = "vcl_villa_plans", STATUS = "vcl_villa_plans_status", KEPT = "vcl_villa_layouts" }
Link.__index = Link
Link.MOST, Link.TEXT, Link.WAIT = 24, 4800, 5       -- plans read at once ; bytes of one ; seconds between two looks at one that waits
Link.EACH, Link.ALL = 5, 20000                      -- plans kept for one villa ; bytes of all that are kept (VISE gives the script 64 KiB for everything)

function Link.new(o)
    local self = setmetatable({ o = o, plans = {}, waiting = {}, status = {}, kept = {}, all = {}, since = 0, texts = setmetatable({}, { __mode = "k" }) }, Link)
    local ok, kept = pcall(o.get, Link.KEPT)
    for id, list in pairs(ok and type(kept) == "table" and kept or {}) do
        if Link.target(id) then
            for _, text in ipairs(type(list) == "table" and list or { "+" .. tostring(list) }) do        -- (one text alone: as it was at first)
                local used, plain = string.match(tostring(text), "^(%+?)(VV%d.*)$")
                if plain and #plain <= Link.TEXT and Link.number(plain) then
                    self.all[id] = self.all[id] or {}
                    table.insert(self.all[id], { text = plain, used = used == "+" })
                end
            end
        end
    end
    return self
end
-- The number a plan is known by: the check at the end of its text.
function Link.number(text) return type(text) == "string" and string.match(text, "|(%d+)$") or nil end
local function copy(all)
    local out = {}
    for id, list in pairs(all) do out[id] = {} for i, q in ipairs(list) do out[id][i] = { text = q.text, used = q.used } end end
    return out
end
function Link:forget(id, number)
    local all, list = copy(self.all), {}
    for _, q in ipairs(all[id] or {}) do if Link.number(q.text) ~= number then list[#list + 1] = q end end
    all[id] = #list > 0 and list or nil
    return self:_keep(all)
end
-- From now on this villa has the plan with that number in the save being played ; nil: the ready-made one. False: there is no such plan.
function Link:use(id, number)
    local text = number and self:text(id, number) or nil
    if number and not text then return false end
    if self.unsaved then                                    -- (asked every two seconds: tried again twice a minute)
        self.tries = (self.tries or 0) + 1
        if self.tries % 15 == 0 then self:_keep(self.all) end
    end
    if self.kept[id] == text then return true end
    local kept = {}
    for k, v in pairs(self.kept) do kept[k] = v end
    kept[id] = text
    self.kept = kept                                        -- (another table: vcl_parking_texts sees that something changed)
    for _, q in ipairs(self:list(id)) do
        if q.text == text and not q.used then
            local all = copy(self.all)
            for _, p in ipairs(all[id]) do if p.text == text then p.used = true end end
            -- What VISE keeps is full: it counts as built all the same, so that no plan of the same name takes its place (unsaved: said by
            -- vcl_villa_homes).
            if not self:_keep(all) then self.all, self.unsaved = all, true end
        end
    end
    return true
end
local function log(self, text) if self.o.log then self.o.log("VCL|VILLA|" .. text) end end
function Link.target(id) return type(id) == "string" and #id <= 48 and string.match(id, "^villa%.[a-z0-9][a-z0-9_%.%-]*$") ~= nil end
local function find(self, id)
    for _, r in ipairs(self.o.list() or {}) do if r.id == id then return r end end
    return nil
end
-- The plan and what is wrong with it: nil, code, detail.
local function read(self, text, row)
    if type(text) ~= "string" or #text == 0 or #text > Link.TEXT or string.find(text, "[^\32-\126]") then return nil, "unreadable" end
    local ok, plan = pcall(self.o.plan.decode, text)
    if not ok or type(plan) ~= "table" then return nil, string.match(text, "^VV(%d+)|") ~= "1" and string.match(text, "^VV%d") and "version" or "unreadable" end
    if plan.w > row.w or plan.d > row.d then return nil, "its plot is only " .. row.w .. " x " .. row.d .. " m" end
    local okC, good, faults = pcall(self.o.plan.check, plan)
    if not okC then return nil, "plan" end
    if good ~= true then
        faults = type(faults) == "table" and faults or {}
        local first, more = faults[1], #faults > 1 and " (and " .. #faults - 1 .. " more)" or ""
        for _, f in ipairs(faults) do if f.code == "many" then return nil, "too_big", f.text end end
        return nil, "plan", first and tostring(first.text or first.code) .. more
    end
    return plan
end
function Link:judge(id, text)
    if not Link.target(id) then return nil, "bad_target" end
    local row = find(self, id)
    if not row then return nil, "unknown" end
    if not self.o.own(id) then return nil, "not_owned" end
    local plan, code, about = read(self, text, row)
    if not plan then return nil, code, about end
    if self.o.works then return plan end                    -- (what stands there is looked at when he orders the works)
    local lost, where = nil, nil
    if self.o.loses then lost, where = self.o.loses(id, plan) end
    if lost then return nil, lost, where end
    return plan
end
local function plain(v) return string.sub(string.gsub(tostring(v == nil and "-" or v), "[^\32-\123\125\126]", " "), 1, 120) end
-- Kept first, applied after.
function Link:take(id, text)
    local plan, code, about = self:judge(id, text)
    if not plan then return "refused|" .. plain(code) .. "|" .. plain(about) end
    if self.o.works then
        local ok, why = self:add(id, text)
        if not ok then return "refused|" .. plain(why) .. "|-" end
        self.waiting[id] = nil
        return "waiting|" .. plain(self.o.works(id, text, plan)), plan
    end
    local why = self.o.busy and self.o.busy(id) or nil
    if why then
        self.waiting[id] = text
        return "waiting|" .. plain(why), plan
    end
    local ok, no = self:add(id, text)
    if not ok then return "refused|" .. plain(no) .. "|-" end
    self:use(id, Link.number(text))
    if self.o.built then self.o.built(id, Link.number(text)) end
    self.waiting[id], self.plans[id] = nil, { text = text, plan = plan }
    return "applied|" .. plan.w .. "x" .. plan.d, plan
end
-- What became of the plan of a villa: for the Studio, and for who plays. (outside: the works were ordered, or done)
function Link:said(id, said, plan)
    if self.status[id] == said then return end
    self.status[id] = said
    log(self, "ORDER|" .. id .. "|" .. said)
    pcall(self.o.set, Link.STATUS, self.status)
    if self.o.told then pcall(self.o.told, id, said, plan) end
end
function Link:_box()
    local left = nil
    for id, text in pairs(self.waiting) do left = left or {} left[id] = text end
    pcall(self.o.set, Link.ORDERS, { mode = self.o.mode, plans = left })
end
-- The plans the Studio left, once a save is loaded. Returns how many were read.
function Link:orders()
    local ok, box = pcall(self.o.get, Link.ORDERS)
    if not ok or type(box) ~= "table" or type(box.plans) ~= "table" or next(box.plans) == nil then return 0 end
    if box.mode ~= self.o.mode then
        if not self.other then self.other = true log(self, "ORDERS|kept for the other mode|" .. tostring(box.mode)) end
        return 0
    end
    local ids = {}
    for id in pairs(box.plans) do ids[#ids + 1] = tostring(id) end
    table.sort(ids)
    self.status = {}
    for i, id in ipairs(ids) do
        local name, said, plan = string.sub(id, 1, 48), "refused|too_many|-", nil
        if i <= Link.MOST then said, plan = self:take(id, box.plans[id]) end
        self:said(name, said, plan)
    end
    self:_box()
    return #ids
end
-- What the Studio is told, written only when it changed.
function Link:report()
    local villas, plans, worth, line = {}, {}, {}, {}
    for i, r in ipairs(self.o.list() or {}) do
        if i <= Link.MOST and Link.target(r.id) then
            local top = 0
            for _, s in ipairs(r.plan.slabs) do if s[6] ~= "r" and s[1] > top then top = s[1] end end
            villas[r.id] = string.format("%s|%d|%dx%d|%s", self.o.own(r.id) and "1" or "0", top + 1, r.w, r.d, string.sub(string.gsub(r.name, "[^\32-\123\125\126]", ""), 1, 40))
            -- (looked at every two seconds: a plan is written out once ; one of KEPT is not written twice)
            local text = self.kept[r.id] and "@" .. Link.number(self.kept[r.id]) or self.texts[r.plan]
            if not text then
                text = self.o.encode(r.plan)
                self.texts[r.plan] = text
            end
            plans[r.id], worth[r.id] = text, self.o.worth and self.o.worth(r.id) or nil
            line[#line + 1] = r.id .. "=" .. villas[r.id] .. "=" .. plans[r.id] .. "=" .. tostring(worth[r.id])
        end
    end
    table.sort(line)
    local text = table.concat(line, "\n")
    if text == self.told then return false end
    local ok, said = pcall(self.o.set, Link.KEY, { mode = self.o.mode, villas = villas, plans = plans, worth = worth })
    if ok and said ~= false then self.told = text end
    return true
end

-- Seldom asked for: in vcl_villa_link_more, loaded when they are asked for.
-- (what the functions below share with this module)
Link._own = { copy = copy, log = log, find = find, read = read }
require("vcl_memory").parts(Link, "vcl_villa_link_more", { "name", "list", "text", "_keep", "add", "layout", "tick" })

return Link
