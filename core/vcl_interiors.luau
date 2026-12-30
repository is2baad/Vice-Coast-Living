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

local More = require("vcl_memory").spare("vcl_interiors_more")        -- (seldom asked for: loaded when used)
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

function Interiors:count(id)
    local items = items_of(self, id)
    return items and #items or 0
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

local function changed(self, id)
    self:bump(id)
    self.dirty = true
    self.save_in = Interiors.SAVE_DELAY
    if not self.unsaved_since then self.unsaved_since = 0 end
end

-- Two items of the same model on the very same spot cannot be told apart in the game (an object is found by
-- its model and its position), so the second one is refused.
Interiors.SAME_SPOT = 0.12

local function told(...) return More.told(...) end

-- What the next step to undo (or redo) is, when it concerns this property ; else nil.
function Interiors:peek(id, redo)
    local stack = redo and self.redos or self.undos
    local op = stack[#stack]
    return op and op.id == id and told(op) or nil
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

-- Seldom asked for: in vcl_interiors_more, loaded when they are asked for.
-- (what the functions below share with this module)
Interiors._own = { items_of = items_of, view = view, fits = fits, changed = changed }
require("vcl_memory").parts(Interiors, "vcl_interiors_more", { "get", "furnished", "room_for", "full", "add", "move", "move_many", "replace",
    "remove", "duplicate", "clear", "set_items", "steps", "undo", "redo", "can_undo", "can_redo" })

return Interiors
