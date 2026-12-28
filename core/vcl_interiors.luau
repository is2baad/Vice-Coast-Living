-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL Interiors: the furniture of the player's properties. Logic only: no game call, no drawing.
--
--   * Each owned property has its own list of items. An item is a model name, a position and a heading,
--     kept RELATIVE to the property frame (see vcl_geometry) and rounded to what the save can hold.
--   * Every change is checked against the save capacity BEFORE it is accepted: a change that would not fit is
--     refused, so nothing is ever dropped silently.
--   * Undo / redo cover add, move (of one piece or of several at once), change of model, remove, duplicate and "remove all".
--   * The save follows the story save: loading an older save brings its furniture back (the loaded save wins).
-- Entities are the business of vcl_furniture_runtime, which reads :list() and :version().
-- Common subset of Luau and Lua 5.1. Tested outside the game.

local G = require("vcl_geometry")
local S = require("vcl_furniture_storage")

local Interiors = {}
Interiors.__index = Interiors

Interiors.HISTORY = 50       -- undo steps kept
Interiors.HEAVY = 1600       -- pieces only those steps still hold, at most: the oldest steps go first (0.3 KiB each)
Interiors.SAVE_DELAY = 0.4   -- seconds between a change and its write (several quick changes, one write)
Interiors.RETRY = 5          -- seconds before a failed write is tried again
Interiors.POLL = 0.5         -- seconds between two looks at the save generation
Interiors.MAX_ITEMS = 400    -- per property (a guard for the game's object pool, not a storage limit)
Interiors.FLAG_GHOST = 1     -- bit 0: no collision
Interiors.MERGE = 1.5        -- seconds: small moves of the same kind in a row (nudges, turns) are one undo step

-- opts.store: S.open(...) ; opts.frames(id) -> { x, y, z, heading, n } or nil ; opts.owned(id) -> boolean ;
-- opts.log(text)
function Interiors.new(opts)
    local self = setmetatable({}, Interiors)
    self.store = opts.store
    self.frames = opts.frames
    self.owned = opts.owned
    self.log = opts.log or function() end
    self.state, self.why = "loading", nil   -- loading | ready | corrupt | readonly
    self.doc = { props = {} }
    self.gen = nil
    self.next_uid = 1
    self.versions = {}                      -- [id] = number, bumped at every change of that property
    self.undos, self.redos, self.clock = {}, {}, 0
    self.dirty, self.save_in, self.unsaved_since = false, 0, nil
    self.bytes, self.poll_in = 0, 0
    self.save_failures = 0
    return self
end

-- A stored item is never changed once it is in a home: a change puts another in its place. So the undo steps hold the items
-- themselves (fifty imports of a home of 400 pieces, as copies, were 15 MiB: all the memory of the script).

function Interiors:bump(id)
    self.versions[id] = (self.versions[id] or 0) + 1
end

function Interiors:version(id)
    return self.versions[id] or 0
end

local function items_of(self, id, create)
    local p = self.doc.props[id]
    if not p and create then
        local f = self.frames(id)
        p = { frame = f and f.n or 1, items = {} }
        self.doc.props[id] = p
    end
    return p and p.items or nil
end

local function find(items, uid)
    if not items then return nil end
    for i = 1, #items do
        if items[i].uid == uid then return i, items[i] end
    end
    return nil
end

-- Why nothing can be changed right now (nil when a change is possible).
function Interiors:blocked(id)
    if self.state == "loading" then return "not_ready" end
    if self.state == "readonly" then return "readonly" end
    if self.state == "corrupt" then return "corrupt" end
    if id ~= nil then
        if not self.frames(id) then return "unknown_property" end
        if not self.owned(id) then return "not_owned" end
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

local function view(self, id, it, frame)
    frame = frame or self.frames(id)
    if not frame then return nil end
    local x, y, z, h = G.to_world(frame, it.x, it.y, it.z, it.h)
    return { uid = it.uid, model = it.model, x = x, y = y, z = z, h = h, flags = it.flags,
        ghost = it.flags % 2 == 1 }
end

-- The items of a property, in world coordinates. Always a fresh list: 350 pieces are 0.1 MiB, so who asks several times
-- per second says which ones it wants. keep(it), optional: false leaves out this item (x, y, z, h in the frame of the property;
-- not to be changed).
function Interiors:list(id, keep)
    local out = {}
    local items = items_of(self, id)
    local frame = items and self.frames(id)
    if frame then
        for i = 1, #items do
            if not keep or keep(items[i]) then out[#out + 1] = view(self, id, items[i], frame) end
        end
    end
    return out
end

function Interiors:get(id, uid)
    local _, it = find(items_of(self, id), uid)
    return it and view(self, id, it) or nil
end

function Interiors:count(id)
    local items = items_of(self, id)
    return items and #items or 0
end

-- Properties that hold furniture in this save (owned or not).
function Interiors:furnished()
    local ids = {}
    for id, p in pairs(self.doc.props) do
        if #p.items > 0 then ids[#ids + 1] = id end
    end
    table.sort(ids)
    return ids
end

-- Bytes used and bytes available in the save, and whether the last change is written.
function Interiors:usage()
    return self.bytes, self.store:capacity(), not self.dirty
end

-- Does the document still fit? Called after a tentative change; the caller reverts when it does not.
local function fits(self)
    local text, why = S.encode(self.doc)
    if not text then return false, why end
    if #text > self.store:capacity() then return false, "storage_full" end
    self.bytes = #text
    return true
end

-- Would the save hold these pieces as ALL the furniture of this home (one he may not have yet), with what the other homes
-- have? items: { model, x, y, z, h, flags } in the frame of the property. Nothing changes. true and the bytes the save
-- would then take, or false and a code ("storage_full").
function Interiors:room_for(id, items)
    local props, was = {}, self.doc.props[id]
    for k, p in pairs(self.doc.props) do props[k] = p end
    props[id] = { frame = was and was.frame or 1, items = items }
    local text, why = S.encode({ props = props })
    if not text then return false, why end
    if #text > self.store:capacity() then return false, "storage_full" end
    return true, #text
end

local function changed(self, id)
    self:bump(id)
    self.dirty = true
    self.save_in = Interiors.SAVE_DELAY
    if not self.unsaved_since then self.unsaved_since = 0 end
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

-- Two items of the same model on the very same spot cannot be told apart in the game (an object is found by
-- its model and its position), so the second one is refused.
Interiors.SAME_SPOT = 0.12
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

-- Adds an item. Returns its uid, or nil and a code.
function Interiors:add(id, model, x, y, z, h, flags)
    local why = self:blocked(id)
    if why then return nil, why end
    if type(model) ~= "string" or model == "" then return nil, "bad_model" end
    local it, bad = make(self, id, model, x, y, z, h, flags)
    if not it then return nil, bad end
    local items = items_of(self, id, true)
    if #items >= Interiors.MAX_ITEMS then return nil, "limit" end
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
function Interiors:move(id, uid, x, y, z, h, flags, merge)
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
function Interiors:move_many(id, list, merge)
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
function Interiors:replace(id, uid, model, z)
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

function Interiors:remove(id, uid)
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
function Interiors:duplicate(id, uid, dx, dy, dz)
    local src = self:get(id, uid)
    if not src then
        return nil, self:blocked(id) or "unknown_item"
    end
    return self:add(id, src.model, src.x + (dx or 0), src.y + (dy or 0), src.z + (dz or 0), src.h, src.flags)
end

-- Removes every item of a property, as ONE undoable step.
function Interiors:clear(id)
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
function Interiors:set_items(id, list, label, dry)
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

-- What the next step to undo (or redo) is, when it concerns this property ; else nil.
function Interiors:peek(id, redo)
    local stack = redo and self.redos or self.undos
    local op = stack[#stack]
    return op and op.id == id and told(op) or nil
end

-- How many steps in a row concern this property: to undo, to redo.
function Interiors:steps(id)
    local out = {}
    for k, stack in ipairs({ self.undos, self.redos }) do
        local n = 0
        while n < #stack and stack[#stack - n].id == id do n = n + 1 end
        out[k] = n
    end
    return out[1], out[2]
end

-- Returns a short label of what was undone ("add", ...), the property and what the step was (see told), or nil and a code.
function Interiors:undo() return step(self, self.undos, self.redos, true) end
function Interiors:redo() return step(self, self.redos, self.undos, false) end
-- With an id: only when the next step concerns that property (the menu of one home must not silently undo a
-- change made in another).
function Interiors:can_undo(id)
    local op = self.undos[#self.undos]
    return op ~= nil and (id == nil or op.id == id)
end
function Interiors:can_redo(id)
    local op = self.redos[#self.redos]
    return op ~= nil and (id == nil or op.id == id)
end

local function forget_history(self, id)
    for _, stack in ipairs({ "undos", "redos" }) do
        local kept = {}
        for _, op in ipairs(self[stack]) do
            if id ~= nil and op.id ~= id then kept[#kept + 1] = op end
        end
        self[stack] = kept
    end
end

-- The property was sold: its furniture goes with it (said to the player by the caller). Returns the count.
function Interiors:on_sold(id)
    local items = items_of(self, id)
    local n = items and #items or 0
    if self.state ~= "ready" then
        -- The save is not read yet: remember the sale and apply it as soon as it is (same save game only).
        if self.state == "loading" then
            self.sold = self.sold or {}
            self.sold[id] = true
        end
        return 0
    end
    self.doc.props[id] = nil
    forget_history(self, id)
    if n > 0 then
        fits(self)
        changed(self, id)
        self.log("VCL|INT|SOLD|" .. id .. "|removed=" .. n)
    end
    return n
end

-- Gives the items of a freshly loaded document the uids of identical items already shown, so a reload
-- (or a story save loaded) does not make the game delete and create the same furniture again.
local function adopt(self, doc)
    for id, p in pairs(doc.props) do
        local old, pool = items_of(self, id), {}
        if old then
            for i = 1, #old do
                local it = old[i]
                local key = it.model .. "|" .. (it._c or (it.x .. ":" .. it.y .. ":" .. it.z .. ":" .. it.h .. ":" .. it.flags))
                pool[key] = pool[key] or {}
                table.insert(pool[key], it.uid)
            end
        end
        for i = 1, #p.items do
            local it = p.items[i]
            local uids = pool[it.model .. "|" .. (it._c or "")]
            if uids and #uids > 0 then
                it.uid = table.remove(uids, 1)
            else
                it.uid = self.next_uid
                self.next_uid = self.next_uid + 1
            end
        end
    end
end

local function take(self, r)
    local before = {}
    for id in pairs(self.doc.props) do before[id] = true end
    adopt(self, r.doc)
    self.doc, self.gen, self.bytes = r.doc, r.gen, r.bytes or 0
    self.dirty, self.unsaved_since, self.save_failures = false, nil, 0
    self.undos, self.redos = {}, {}
    for id in pairs(self.doc.props) do before[id] = true end
    for id in pairs(before) do self:bump(id) end
end

local function read(self)
    local r = self.store:load()
    if r.status == "unavailable" then
        if self.state ~= "loading" then self.log("VCL|INT|LOAD|unavailable|" .. tostring(r.why)) end
        self.state, self.why = "loading", r.why
        return
    end
    if r.status == "corrupt" or r.status == "newer" then
        self.state = r.status == "corrupt" and "corrupt" or "readonly"
        self.gen = r.gen
        take(self, { doc = { props = {} }, gen = r.gen, bytes = 0 })
        self.log("VCL|INT|LOAD|" .. r.status .. "|gen=" .. tostring(r.gen))
        return
    end
    take(self, r)
    self.state, self.why = "ready", nil
    if self.sold then
        for id in pairs(self.sold) do
            local p = self.doc.props[id]
            if p then
                self.doc.props[id] = nil
                fits(self)
                changed(self, id)
                self.log("VCL|INT|SOLD|" .. id .. "|removed=" .. #p.items .. "|late")
            end
        end
        self.sold = nil
    end
    local n = 0
    for _, p in pairs(self.doc.props) do n = n + #p.items end
    self.log("VCL|INT|LOAD|" .. r.status .. "|gen=" .. tostring(r.gen) .. "|rev=" .. tostring(r.rev) .. "|items=" .. n
        .. "|bytes=" .. tostring(r.bytes) .. (r.recovered and "|recovered" or ""))
end

-- Writes now if something changed. Returns true when nothing is left to write.
function Interiors:flush()
    if not self.dirty then return true end
    if self.state ~= "ready" then return false end
    local ok, res = self.store:save(self.gen, self.doc)
    if ok then
        self.dirty, self.unsaved_since, self.save_failures = false, nil, 0
        self.bytes = res
        return true
    end
    self.save_failures = self.save_failures + 1
    self.save_in = Interiors.RETRY
    if self.save_failures == 1 then self.log("VCL|INT|SAVE_FAILED|" .. tostring(res)) end
    return false
end

-- The player chose to start again from an empty interior after a corrupt store.
function Interiors:reset_corrupt()
    if self.state ~= "corrupt" then return false end
    if not self.store:reset(self.gen) then return false end
    self.log("VCL|INT|RESET|by_player")
    self.state = "loading"
    read(self)
    return self.state == "ready"
end

function Interiors:tick(dt)
    self.clock = self.clock + dt
    self.poll_in = self.poll_in - dt
    if self.poll_in <= 0 then
        self.poll_in = Interiors.POLL
        if self.state == "loading" then
            read(self)
        else
            local gen = self.store:generation()
            if gen ~= nil and gen ~= self.gen then
                -- A story save was loaded: its furniture replaces ours, unsaved changes included.
                self.log("VCL|INT|GENERATION|" .. tostring(self.gen) .. "->" .. tostring(gen) .. (self.dirty and "|unsaved_dropped" or ""))
                self.dirty = false
                self.sold = nil         -- another save game: its own ownership decides
                read(self)
            end
        end
    end
    if self.dirty and self.state == "ready" then
        self.unsaved_since = (self.unsaved_since or 0) + dt
        self.save_in = self.save_in - dt
        if self.save_in <= 0 then self:flush() end
    end
end

return Interiors
