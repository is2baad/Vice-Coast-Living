-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL home store: what the rental life of each home needs to remember (the tenant, the state of the home, requests, jobs
-- on site), in save blocks of its own. VCL Core's block holds the properties and the money trail and has no room for it;
-- a full or damaged store here can never cost the player a property or a dollar.
--
-- One text: "VCLH1|<revision>|<length>|<check>\n" then one line per value, "id|key|value". Two slots, A and B: a save
-- always writes the one that is not current, so an interrupted write leaves the other whole. A home that is sold takes
-- its lines away. When the text is too long, the values whose key starts with "h" (histories) are left out, longest
-- first; if that is not enough, the write is refused and what was saved stays.
-- Logic only, no game call. Common subset of Luau and Lua 5.1.

local Store = {}
Store.__index = Store

Store.LIMIT = 4096
Store.VALUE = 700           -- characters of one value
Store.EVERY = 5             -- seconds between two writes of values that can wait
Store.RETRY = 5

local byte = string.byte

local function check(text)
    local a, b = 1, 0
    for i = 1, #text, 8 do
        local p, q, r, s, t, u, v, w = byte(text, i, i + 7)
        a = (a + p + 3 * (q or 0) + 5 * (r or 0) + 7 * (s or 0) + 11 * (t or 0) + 13 * (u or 0) + 17 * (v or 0) + 19 * (w or 0)) % 65521
        b = (b + a) % 65521
    end
    return b * 65536 + a
end

-- opts: slots = { A, B } (each as Ports.store) ; core ; log(text)
function Store.new(opts)
    local self = setmetatable({}, Store)
    self.slots, self.core, self.log = opts.slots, opts.core, opts.log or function() end
    self.data, self.gen, self.rev, self.slot, self.dirty, self.wait, self.broken = {}, nil, 0, 2, false, 0, false
    return self
end

function Store.encode(data, rev)
    local rows, old = {}, {}
    for id, home in pairs(data) do
        for key, value in pairs(home) do
            local line = id .. "|" .. key .. "|" .. value
            rows[#rows + 1] = line
            if key:sub(1, 1) == "h" then old[#old + 1] = line end
        end
    end
    table.sort(rows)
    table.sort(old, function(p, q) return #p > #q or #p == #q and p < q end)
    local dropped = 0
    while true do
        local body = table.concat(rows, "\n")
        local text = "VCLH1|" .. rev .. "|" .. #body .. "|" .. check(body) .. "\n" .. body
        if #text <= Store.LIMIT then return text, dropped end
        local gone = table.remove(old, 1)
        if not gone then return nil, "too_large" end
        for i, line in ipairs(rows) do if line == gone then table.remove(rows, i) break end end
        dropped = dropped + 1
    end
end

function Store.decode(text)
    if type(text) ~= "string" or text == "" then return nil, "empty" end
    local rev, size, sum, body = text:match("^VCLH1|(%d+)|(%d+)|(%d+)\n(.*)$")
    if not rev then return nil, text:match("^VCLH%d") and "newer" or "damaged" end
    if #body ~= tonumber(size) or check(body) ~= tonumber(sum) then return nil, "damaged" end
    local data = {}
    for line in body:gmatch("[^\n]+") do
        local id, key, value = line:match("^([^|]+)|([^|]+)|(.*)$")
        if id then
            data[id] = data[id] or {}
            data[id][key] = value
        end
    end
    return data, tonumber(rev)
end

local function load(self)
    local best, best_rev, best_slot, gen, seen, newer = nil, -1, nil, nil, false, false
    for i, slot in ipairs(self.slots) do
        local g, text, err = slot.load()
        if type(g) ~= "number" or err == "not_read" then return false end       -- not reachable: nothing is decided on a guess
        gen = g
        local data, rev = Store.decode(text)
        if data then
            if rev > best_rev then best, best_rev, best_slot = data, rev, i end
        elseif rev ~= "empty" then
            seen = true
            newer = newer or rev == "newer"
            self.log("VCL|STORE|SLOT|" .. i .. "|" .. tostring(rev))
        end
    end
    if gen ~= self.core.gen and not self.slots.apart then return false end      -- between two saves: at the next tick
    self.gen, self.data, self.rev, self.slot = self.core.gen, best or {}, math.max(0, best_rev), best_slot or 2
    self.dirty, self.wait = false, 0
    self.broken = newer                                 -- written by a later version of VCL: read-only for this game
    local n = 0
    for id in pairs(self.data) do
        if self.core.state.owned[id] then n = n + 1 else self.data[id] = nil end
    end
    self.log("VCL|STORE|LOAD|homes=" .. n .. "|rev=" .. self.rev .. (seen and not best and "|no slot could be read" or ""))
    return true
end

-- To be called every tick. Returns true when the values can be read; a change of `Store.gen` tells of another save.
function Store:tick(dt)
    local c = self.core
    if c.ready ~= true or c.readonly then return false end
    if self.gen ~= c.gen and not load(self) then return false end
    for id in pairs(self.data) do                       -- sold: forgotten at once, or a home bought back would find its old life
        if not c.state.owned[id] then self.data[id], self.dirty = nil, true end
    end
    self.wait = self.wait - (dt or 0)
    if self.dirty and self.wait <= 0 then self:flush() end
    return true
end

function Store:ready() return self.gen ~= nil and self.gen == self.core.gen and self.core.ready == true end

function Store:get(id, key)
    if not self:ready() or not self.core.state.owned[id] then return nil end
    return self.data[id] and self.data[id][key]
end

-- Keeps a value (nil erases it). now = true: written at once, the answer says whether it is saved; otherwise with the
-- next write. Returns true, or false and a code: not_ready, not_owned, bad_value, too_large, save_failed.
function Store:set(id, key, value, now)
    if not self:ready() or self.broken then return false, "not_ready" end
    if not self.core.state.owned[id] then return false, "not_owned" end
    if type(key) ~= "string" or not key:match("^%l%w*$") then return false, "bad_value" end
    if value ~= nil and (type(value) ~= "string" or #value > Store.VALUE or value:find("[%c]")) then return false, "bad_value" end
    local home = self.data[id] or {}
    local was = home[key]
    if was ~= value then
        home[key] = value
        self.data[id] = next(home) and home or nil
        self.dirty = true
        if self.wait <= 0 then self.wait = Store.EVERY end
    end
    if not now then return true end
    if not self.dirty then return true end
    local ok, code = self:flush()
    if ok then return true end
    if was ~= value then
        home[key] = was
        self.data[id] = next(home) and home or nil
    end
    return false, code
end

function Store:flush()
    if not self:ready() or self.broken then return false, "not_ready" end
    for id in pairs(self.data) do if not self.core.state.owned[id] then self.data[id] = nil end end
    local text, less = Store.encode(self.data, self.rev + 1)
    if not text then
        self.wait = Store.RETRY * 12
        self.log("VCL|STORE|FULL")
        return false, "too_large"
    end
    local slot = 3 - self.slot
    if self.slots[slot].save(self.core.gen, text) ~= true then
        self.wait = Store.RETRY
        return false, "save_failed"
    end
    self.rev, self.slot, self.dirty, self.wait = self.rev + 1, slot, false, 0
    if less > 0 then self.log("VCL|STORE|SHORT|histories left out=" .. less) end
    return true
end

-- Small helpers for the modules: a record <-> "a=1,b=x". Values are words or whole numbers; order is alphabetical.
function Store.pack(t)
    local keys, out = {}, {}
    for k, v in pairs(t) do if v ~= nil and v ~= "" and v ~= false then keys[#keys + 1] = k end end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local v = t[k]
        if v == true then v = 1 end
        if type(v) == "number" then v = string.format("%d", math.floor(v + 0.5)) end
        out[#out + 1] = k .. "=" .. tostring(v)
    end
    return table.concat(out, ",")
end
function Store.unpack(text)
    local t = {}
    for k, v in string.gmatch(type(text) == "string" and text or "", "(%w+)=([^,]*)") do
        t[k] = v:match("^%-?%d+$") and tonumber(v) or v
    end
    return t
end

return Store
