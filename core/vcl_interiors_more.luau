-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_interiors that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local G = require("vcl_geometry")
local S = require("vcl_furniture_storage")
local Interiors = require("vcl_interiors")
local own = require("vcl_interiors")._own
local items_of, view, fits, changed = own.items_of, own.view, own.fits, own.changed
local Page = {}

local function find(items, uid)
    if not items then return nil end
    for i = 1, #items do
        if items[i].uid == uid then return i, items[i] end
    end
    return nil
end
-- World values -> a stored item (local to the property frame, rounded as the save rounds).
local function make(self, id, model, x, y, z, h, flags)
    local frame = self.frames(id)
    local lx, ly, lz, lh = G.to_local(frame, x, y, z, h or 0)
    if math.abs(lx) > S.RANGE / 100 or math.abs(ly) > S.RANGE / 100 or math.abs(lz) > S.RANGE / 100 then
        return nil, "out_of_range"
    end
    return S.quantize({ model = model, x = lx, y = ly, z = lz, h = lh, flags = flags or 0 })
end
function Page.get(self, id, uid)
    local _, it = find(items_of(self, id), uid)
    return it and view(self, id, it) or nil
end
-- Properties that hold furniture in this save (owned or not).
function Page.furnished(self)
    local ids = {}
    for id, p in pairs(self.doc.props) do
        if #p.items > 0 then ids[#ids + 1] = id end
    end
    table.sort(ids)
    return ids
end
-- Would the save hold these pieces as ALL the furniture of this home (one he may not have yet), with what the other homes
-- have? items: { model, x, y, z, h, flags } in the frame of the property. Nothing changes. true and the bytes the save
-- would then take, or false and a code ("storage_full").
function Page.room_for(self, id, items)
    local props, was = {}, self.doc.props[id]
    for k, p in pairs(self.doc.props) do props[k] = p end
    props[id] = { frame = was and was.frame or 1, items = items }
    local text, why = S.encode({ props = props })
    if not text then return false, why end
    if #text > self.store:capacity() then return false, "storage_full" end
    return true, #text
end
local function remember(self, op)
    self.undos[#self.undos + 1] = op
    local held = 0
    for _, o in ipairs(self.undos) do held = held + (o.weight or 1) end
    while #self.undos > 1 and (#self.undos > Interiors.HISTORY or held > Interiors.HEAVY) do
        held = held - (table.remove(self.undos, 1).weight or 1)
    end
    self.redos = {}
end
local function clash(items, it, skip_uid)
    local r = Interiors.SAME_SPOT
    for i = 1, #items do
        local o = items[i]
        if o.uid ~= skip_uid and o.model == it.model and math.abs(o.x - it.x) < r and math.abs(o.y - it.y) < r
            and math.abs(o.z - it.z) < r then
            return true
        end
    end
    return false
end
-- self.most(id) (optional, set by the entry script): how many pieces this home holds (vcl_home_full), or nil: not known now. Asked before
-- one more is taken, never of what the save already holds.
function Page.full(self, id, more)
    local most = self.most and self.most(id) or Interiors.MAX_ITEMS
    return self:count(id) + (more or 1) > math.min(most, Interiors.MAX_ITEMS)
end
-- Adds an item. Returns its uid, or nil and a code.
function Page.add(self, id, model, x, y, z, h, flags)
    local why = self:blocked(id)
    if why then return nil, why end
    if type(model) ~= "string" or model == "" then return nil, "bad_model" end
    local it, bad = make(self, id, model, x, y, z, h, flags)
    if not it then return nil, bad end
    local items = items_of(self, id, true)
    if self:full(id) then return nil, "limit" end
    if clash(items, it, nil) then return nil, "same_spot" end
    it.uid = self.next_uid
    items[#items + 1] = it
    local ok, code = fits(self)
    if not ok then
        items[#items] = nil
        return nil, code
    end
    self.next_uid = self.next_uid + 1
    remember(self, { kind = "add", id = id, item = it })
    changed(self, id)
    return it.uid
end
-- Moves, turns or re-flags an item. Fields left nil keep their value.
-- merge (optional): a word; a move of the same piece with the same word just before is the same undo step.
function Page.move(self, id, uid, x, y, z, h, flags, merge)
    local why = self:blocked(id)
    if why then return nil, why end
    local items = items_of(self, id)
    local i, old = find(items, uid)
    if not i then return nil, "unknown_item" end
    local now = view(self, id, old)
    local it, bad = make(self, id, old.model, x or now.x, y or now.y, z or now.z, h or now.h, flags or old.flags)
    if not it then return nil, bad end
    it.uid = uid
    if it.x == old.x and it.y == old.y and it.z == old.z and it.h == old.h and it.flags == old.flags then return true end
    if clash(items, it, uid) then return nil, "same_spot" end
    items[i] = it
    local ok, code = fits(self)
    if not ok then
        items[i] = old
        return nil, code
    end
    local last = self.undos[#self.undos]
    if merge and last and last.merge == merge and last.id == id and last.kind == "move" and last.after.uid == uid and self.clock - last.at < Interiors.MERGE then
        last.after, last.at, self.redos = it, self.clock, {}
    else
        remember(self, { kind = "move", id = id, before = old, after = it, merge = merge, at = self.clock })
    end
    changed(self, id)
    return true
end
-- Moves several items as ONE undoable step: list = { { uid, x, y, z, h, flags or nil } } (world). All or none. Returns how many moved, or
-- nil and a code. (A table with its chairs and what stands on it.) merge: as in move.
function Page.move_many(self, id, list, merge)
    local why = self:blocked(id)
    if why then return nil, why end
    local items = items_of(self, id)
    local pairs_, mine = {}, {}
    for _, m in ipairs(list) do mine[m.uid] = true end
    for _, m in ipairs(list) do
        local i, old = find(items, m.uid)
        if not i then return nil, "unknown_item" end
        local it, bad = make(self, id, old.model, m.x, m.y, m.z, m.h, m.flags or old.flags)
        if not it then return nil, bad end
        it.uid = m.uid
        for _, o in ipairs(items) do            -- those that move together keep their distances: only the others can clash
            if not mine[o.uid] and clash({ o }, it, nil) then return nil, "same_spot" end
        end
        pairs_[#pairs_ + 1] = { i = i, before = old, after = it }
    end
    local n = 0
    for _, p in ipairs(pairs_) do
        local a, b = p.before, p.after
        if a.x ~= b.x or a.y ~= b.y or a.z ~= b.z or a.h ~= b.h or a.flags ~= b.flags then n = n + 1 end
        items[p.i] = b
    end
    if n == 0 then return 0 end
    local ok, code = fits(self)
    if not ok then
        for _, p in ipairs(pairs_) do items[p.i] = p.before end
        fits(self)
        return nil, code
    end
    local before, after = {}, {}
    for k, p in ipairs(pairs_) do before[k], after[k] = p.before, p.after end
    local last = self.undos[#self.undos]
    if merge and last and last.merge == merge and last.id == id and last.kind == "many" and #last.after == #after and last.after[#after].uid == after[#after].uid
        and self.clock - last.at < Interiors.MERGE then
        last.after, last.at, self.redos = after, self.clock, {}
    else
        remember(self, { kind = "many", id = id, before = before, after = after, merge = merge, at = self.clock, weight = #after })
    end
    changed(self, id)
    return n
end
-- Another model in the place of an item, as ONE undoable step: the place, the turn and the look are kept. z (optional): its new
-- height (models do not all have their origin at the same height). It is a new item for who shows them: a new uid is returned.
function Page.replace(self, id, uid, model, z)
    local why = self:blocked(id)
    if why then return nil, why end
    if type(model) ~= "string" or model == "" then return nil, "bad_model" end
    local items = items_of(self, id)
    local i, old = find(items, uid)
    if not i then return nil, "unknown_item" end
    local now = view(self, id, old)
    local it, bad = make(self, id, model, now.x, now.y, z or now.z, now.h, old.flags)
    if not it then return nil, bad end
    if clash(items, it, uid) then return nil, "same_spot" end
    it.uid = self.next_uid
    items[i] = it
    local ok, code = fits(self)
    if not ok then
        items[i] = old
        fits(self)
        return nil, code
    end
    self.next_uid = self.next_uid + 1
    remember(self, { kind = "swap", id = id, before = old, after = it })
    changed(self, id)
    return it.uid
end
function Page.remove(self, id, uid)
    local why = self:blocked(id)
    if why then return nil, why end
    local items = items_of(self, id)
    local i, old = find(items, uid)
    if not i then return nil, "unknown_item" end
    table.remove(items, i)
    fits(self)
    remember(self, { kind = "remove", id = id, item = old, index = i })
    changed(self, id)
    return true
end
-- A copy of an item, shifted by (dx, dy, dz) metres in world axes. The original is not touched.
function Page.duplicate(self, id, uid, dx, dy, dz)
    local src = self:get(id, uid)
    if not src then
        return nil, self:blocked(id) or "unknown_item"
    end
    return self:add(id, src.model, src.x + (dx or 0), src.y + (dy or 0), src.z + (dz or 0), src.h, src.flags)
end
-- Removes every item of a property, as ONE undoable step.
function Page.clear(self, id)
    local why = self:blocked(id)
    if why then return nil, why end
    local items = items_of(self, id)
    if not items or #items == 0 then return 0 end
    local kept = items
    self.doc.props[id].items = {}
    fits(self)
    remember(self, { kind = "clear", id = id, items = kept, weight = #kept })
    changed(self, id)
    return #kept
end
-- Replaces ALL the items of a property by `list` (world values: model, x, y, z, h, flags) as ONE undoable
-- step: an import from VCL Studio, a composition, a row of copies. An item identical to one already there
-- keeps its identity, so its object in the game is not deleted and created again. Two items of the same
-- model on the same spot: the second is left out. Returns the count kept and the count left out, or nil, code.
-- dry = true: only says what the answer would be, nothing changes (asked before the player is).
function Page.set_items(self, id, list, label, dry)
    local why = self:blocked(id)
    if why then return nil, why end
    if type(list) ~= "table" then return nil, "bad_list" end
    if #list > Interiors.MAX_ITEMS then return nil, "limit" end
    local old = items_of(self, id, true)
    local pool, before = {}, {}
    for i = 1, #old do
        local o = old[i]
        before[i] = o
        local key = o.model .. "|" .. o.x .. "|" .. o.y .. "|" .. o.z .. "|" .. o.h .. "|" .. o.flags
        pool[key] = pool[key] or {}
        table.insert(pool[key], o)
    end
    local new, left_out, fresh = {}, 0, 0
    local alike = {}                    -- [model] = the items of it kept so far: only those can clash
    for i = 1, #list do
        local s = list[i]
        if type(s) ~= "table" or type(s.model) ~= "string" or s.model == "" then return nil, "bad_model" end
        if type(s.x) ~= "number" or type(s.y) ~= "number" or type(s.z) ~= "number" then return nil, "bad_item" end
        local it, bad = make(self, id, s.model, s.x, s.y, s.z, s.h or 0, s.flags)
        if not it then return nil, bad end
        it.uid = -i
        local same = alike[it.model]
        if not same then
            same = {}
            alike[it.model] = same
        end
        if clash(same, it, it.uid) then
            left_out = left_out + 1
        else
            local uids = pool[it.model .. "|" .. it.x .. "|" .. it.y .. "|" .. it.z .. "|" .. it.h .. "|" .. it.flags]
            if uids and #uids > 0 then
                it = table.remove(uids, 1)              -- the very item
            else
                it.uid = self.next_uid + fresh
                fresh = fresh + 1
            end
            new[#new + 1] = it
            same[#same + 1] = it
        end
    end
    if dry then
        local ok, code = self:room_for(id, new)
        if not ok then return nil, code end
        return #new, left_out
    end
    self.doc.props[id].items = new
    local ok, code = fits(self)
    if not ok then
        self.doc.props[id].items = old
        fits(self)
        return nil, code
    end
    self.next_uid = self.next_uid + fresh
    local after = {}
    for i = 1, #new do after[i] = new[i] end
    remember(self, { kind = "set", id = id, before = before, after = after, label = label, weight = fresh + 1 })
    changed(self, id)
    return #new, left_out
end
local function apply(self, op, back)
    if op.kind == "set" then
        local src, out = back and op.before or op.after, {}
        for i = 1, #src do out[i] = src[i] end
        items_of(self, op.id, true)
        self.doc.props[op.id].items = out
        return
    end
    local items = items_of(self, op.id, true)
    if op.kind == "add" then
        if back then
            local i = find(items, op.item.uid)
            if i then table.remove(items, i) end
        else
            items[#items + 1] = op.item
        end
    elseif op.kind == "remove" then
        if back then
            table.insert(items, math.min(op.index, #items + 1), op.item)
        else
            local i = find(items, op.item.uid)
            if i then table.remove(items, i) end
        end
    elseif op.kind == "move" or op.kind == "swap" then
        local i = find(items, back and op.after.uid or op.before.uid)
        if i then items[i] = back and op.before or op.after end
    elseif op.kind == "many" then
        for _, it in ipairs(back and op.before or op.after) do
            local i = find(items, it.uid)
            if i then items[i] = it end
        end
    elseif op.kind == "clear" then
        if back then
            for i = 1, #op.items do items[i] = op.items[i] end
        else
            self.doc.props[op.id].items = {}
        end
    end
end
local LABEL = { add = "add", remove = "removal", move = "move", clear = "remove all", many = "move together", swap = "change" }
-- What a step was, for who tells the player: { kind, model (one piece), n (several), turned }.
local function told(op)
    local one = op.item or op.before
    if op.kind == "clear" then return { kind = "clear", n = #op.items } end
    if op.kind == "many" then return { kind = "many", n = #op.before, model = op.before[#op.before].model } end
    if op.kind == "set" then return { kind = "set", n = #op.after } end
    return { kind = op.kind, model = one.model, turned = op.kind == "move" and op.before.x == op.after.x and op.before.y == op.after.y
        and op.before.z == op.after.z and op.before.h ~= op.after.h }
end
Page.told = told
local function step(self, from, to, back)
    local op = from[#from]
    if not op then return nil, "nothing" end
    local why = self:blocked(op.id)
    if why then return nil, why end
    apply(self, op, back)
    local ok, code = fits(self)
    if not ok then
        apply(self, op, not back)
        fits(self)
        return nil, code
    end
    from[#from] = nil
    to[#to + 1] = op
    changed(self, op.id)
    op.merge = nil              -- a move made after it is a step of its own
    return op.label or LABEL[op.kind] or op.kind, op.id, told(op)
end
-- How many steps in a row concern this property: to undo, to redo.
function Page.steps(self, id)
    local out = {}
    for k, stack in ipairs({ self.undos, self.redos }) do
        local n = 0
        while n < #stack and stack[#stack - n].id == id do n = n + 1 end
        out[k] = n
    end
    return out[1], out[2]
end
-- Returns a short label of what was undone ("add", ...), the property and what the step was (see told), or nil and a code.
function Page.undo(self) return step(self, self.undos, self.redos, true) end
function Page.redo(self) return step(self, self.redos, self.undos, false) end
-- With an id: only when the next step concerns that property (the menu of one home must not silently undo a
-- change made in another).
function Page.can_undo(self, id)
    local op = self.undos[#self.undos]
    return op ~= nil and (id == nil or op.id == id)
end
function Page.can_redo(self, id)
    local op = self.redos[#self.redos]
    return op ~= nil and (id == nil or op.id == id)
end

return require("vcl_memory").page("vcl_interiors_more", Page)
