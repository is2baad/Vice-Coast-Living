-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL garage vault: the looks of the cars (their parts) outside the save, so that the save can hold many cars.
--
-- THE SAVE SAYS WHICH CARS THERE ARE, the vault only what they wear. It is an archive: a car is always written whole in the save first
-- (vcl_garage_store), and copied here afterwards.
--   A look has no number: its name is made from what it is (V.ref: the model and the parts). So it never changes, the same look written
--   twice is one, two playthroughs or two saves cannot mix theirs, and an older save finds its own again. What is read is checked by it.
--   Each look is in two files. One that is lost or damaged is made again from the other.
--   Nothing is ever removed by itself but the second copy of a look this save does not use, when there is no room left.
--
-- THE FILES. VISE gives each script one file of 64 KiB (vise.storage), one for all the playthroughs. So there are small scripts beside
-- vcl.luau, the shelves (vcl_garage_shelf_1.luau...), that only lend theirs. Without them VCL keeps what the save alone can hold.
-- VISE writes that file a moment later, and does not say when it could not. So a look is only trusted (V:safe) once both copies were READ
-- from the files, at a start of the game after the one that wrote them.
-- Logic only: the shelves are given (V.lent makes them from vise.exports). Common subset of Luau and Lua 5.1.

local V = {}
V.__index = V

V.SHELVES = 6
V.NAME = "vcl.garage.shelf."
V.COPIES = 2
V.PATIENCE = 15             -- seconds for the shelves to be there: they start after VCL
V.AGAIN = 30                -- seconds between two looks for one that is not
V.CACHE = 24                -- looks kept unpacked: this many, and as many before them

local floor = math.floor
local byte, char, sub, match = string.byte, string.char, string.sub, string.match

local function five(v)
    local e = v % 85 v = floor(v / 85)
    local d = v % 85 v = floor(v / 85)
    local c = v % 85 v = floor(v / 85)
    return char(35 + floor(v / 85), 35 + v % 85, 35 + c, 35 + d, 35 + e)
end
-- The name of a look: 62 bits of its model and its parts, in 10 characters.
function V.ref(model, items)
    local a, b = 7, 11
    local function add(v) a, b = (a * 1000003 + v) % 2147483647, (b * 2097143 + v) % 2147483629 end
    add(tonumber(sub(model, 3, 10), 16)) add(tonumber(sub(model, 11, 18), 16))
    for i = 1, #items, 5 do
        local p, q, r, s, t = byte(items, i, i + 4)
        add((((p * 85 + q) * 85 + (r or 0)) * 85 + (s or 0)) * 85 + (t or 0))
    end
    add(#items)
    return five(a) .. five(b)
end

-- The shelves other scripts lend, by vise.exports. Each one: { list() -> version, text ; get(key) -> text or nil
-- (and "failed": it did not answer) ; set(key, text) ; remove(key) }, or nil: not there.
function V.lent(exports)
    local out = {}
    for n = 1, V.SHELVES do
        local name = V.NAME .. n .. "."
        local function ask(what, ...)
            local ok, a, b = pcall(exports.call, name .. what, ...)
            if ok then return a, b end
            return nil
        end
        out[n] = function()
            local ok, there = pcall(exports.has, name .. "list")
            if not ok or not there then return nil end
            return { list = function() return ask("list") end,
                get = function(k)
                    local ok, text = pcall(exports.call, name .. "get", k)
                    if ok then return text end
                    return nil, "failed"
                end,
                set = function(k, v) return ask("set", k, v) == true end, remove = function(k) return ask("remove", k) == true end }
        end
    end
    return out
end

-- o.shelves: { function() -> shelf or nil, ... } ; o.space: "c", or "t" in trial mode ; o.log(line)
function V.new(o)
    return setmetatable({ o = o, log = o.log or function() end, space = (o.space or "c") .. "1.", shelf = {}, out = {}, where = {}, used = {},
        time = 0, look = 0, new = {}, old = {}, held = 0, sure = {}, fine = {} }, V)
end

-- What a shelf holds of ours: where[ref][n] = "disk" (it was in the file when the game started) or "new".
function V:_open(n)
    local s = self.o.shelves[n]()
    if not s then return false end
    local version, text = s.list()
    if version == nil then return false end
    if version ~= 1 or type(text) ~= "string" then
        self.out[n] = "version"
        self.log("SHELF|" .. n .. "|of another version, left alone")
        return true
    end
    local used, looks, size = 0, 0, #self.space
    for key, bytes, how in string.gmatch(text, "([^ \n]+) (%d+) ([dn])") do
        used = used + tonumber(bytes)
        if sub(key, 1, size) == self.space and #key == size + 10 then
            local ref = sub(key, size + 1)
            self.where[ref] = self.where[ref] or {}
            self.where[ref][n] = how == "d" and "disk" or "new"
            looks = looks + 1
        end
    end
    self.shelf[n], self.used[n] = s, used
    if match(text, "^!") then                               -- its file cannot be read: VISE keeps it as it is, and writes nothing
        self.out[n] = "damaged"
        self.log("SHELF|" .. n .. "|its file cannot be read or written. The other copies are used")
    else self.log("SHELF|" .. n .. "|looks=" .. looks .. "|bytes=" .. used) end
    return true
end
-- Every tick. True when a shelf has just come.
function V:tick(dt)
    self.time, self.look = self.time + dt, self.look - dt
    if self.look > 0 or self.all then return false end
    local came, missing = false, 0
    for n = 1, #self.o.shelves do
        if not self.shelf[n] and not self.out[n] then
            if came then return true end                    -- one in a tick
            if self:_open(n) then came = true else missing = missing + 1 end
        end
    end
    self.all = missing == 0
    if missing > 0 and self.time >= V.PATIENCE then
        self.look = V.AGAIN
        if not self.said then self.said = true self.log("MISSING|" .. missing .. " of " .. #self.o.shelves .. " shelves are not there") end
    end
    return came
end
-- All that will come has come.
function V:settled() return self.all == true or self.time >= V.PATIENCE end
-- How many shelves can be written.
function V:usable()
    local n = 0
    for k in pairs(self.shelf) do if not self.out[k] then n = n + 1 end end
    return n
end

-- known: it was compared with its name already.
local function good(ref, model, text, known)
    if type(text) ~= "string" then return nil end
    local is, items = match(text, "^1|(%x+)|[^|]*|[^|]*|(.*)$")
    if not is or #is ~= 16 or #items == 0 or #items % 5 ~= 0 or model and "0x" .. is ~= model then return nil end
    return (known or V.ref("0x" .. is, items) == ref) and items or nil
end
-- The copy of shelf n when it is whole: its parts, and the text.
function V:_copy(n, ref, model)
    local text, failed = self.shelf[n].get(self.space .. ref)
    local known = self.fine[ref] or {}                      -- (each copy once in a session: that is long)
    local items = good(ref, model, text, known[n] == text and text ~= nil)
    if items then known[n], self.fine[ref] = text, known elseif not failed then self.where[ref][n] = "bad" end
    return items, failed
end

local function keep(self, ref, items)
    if self.new[ref] then return end
    if self.held >= V.CACHE then self.old, self.new, self.held = self.new, {}, 0 end
    self.new[ref], self.held = items, self.held + 1
end
function V:has(ref) return self.where[ref] ~= nil end
-- The parts of a look, or nil (and "failed": it may be there). Bad copies are put aside on the way.
function V:get(ref, model)
    local items = self.new[ref] or self.old[ref]
    if items then keep(self, ref, items) return items end
    local at, failed, no = self.where[ref], nil, nil
    for n = 1, at and #self.o.shelves or 0 do
        if at[n] and at[n] ~= "bad" then
            items, no = self:_copy(n, ref, model)
            if items then keep(self, ref, items) return items end
            failed = failed or no
        end
    end
    return nil, failed
end

-- Reads every copy: those that are damaged are known from then on.
function V:prove(ref, model)
    for n = 1, #self.o.shelves do if self.where[ref] and self.where[ref][n] and self.where[ref][n] ~= "bad" then self:_copy(n, ref, model) end end
end
-- How many copies there are.
function V:copies(ref)
    local n = 0
    for _, how in pairs(self.where[ref] or {}) do if how ~= "bad" then n = n + 1 end end
    return n
end
-- The save may do without these parts: as many whole copies as there must be were read from the files.
function V:safe(ref, model)
    if self.sure[ref] then return true end
    local n, at = 0, self.where[ref]
    for k = 1, at and #self.o.shelves or 0 do if at[k] == "disk" and self:_copy(k, ref, model) then n = n + 1 end end
    self.sure[ref] = n >= V.COPIES or nil
    return self.sure[ref] == true
end

local function cost(key, text) return #key + #text + select(2, string.gsub(key .. text, "\\", "")) + 6 end
-- Writes one copy more, on the shelf with the most room that has none. True when it reads back.
function V:_write(ref, text, model)
    local key, at, tried = self.space .. ref, self.where[ref] or {}, {}
    for _ = 1, #self.o.shelves do
        local best = nil
        for n in pairs(self.shelf) do
            if not self.out[n] and not tried[n] and (at[n] == nil or at[n] == "bad") and (not best or self.used[n] < self.used[best]) then best = n end
        end
        if not best then return false end
        tried[best] = true
        if self.shelf[best].set(key, text) and good(ref, model, self.shelf[best].get(key)) then
            at[best], self.where[ref], self.used[best] = "new", at, self.used[best] + cost(key, text)
            return true
        end
    end
    return false
end
-- Sees to it that a look has its copies, and that they say whose it is: writes ONE at most, so that a tick stays short. True when all is in order, nil
-- when one more is to be written, false when there is no room (or no shelf). story: the playthrough. A look that two of them have is nobody's ("*").
function V:put(ref, model, items, size, story)
    local at, who = self.where[ref] or {}, story
    for n = 1, #self.o.shelves do
        if at[n] and at[n] ~= "bad" then
            local text = self.shelf[n].get(self.space .. ref)
            local his, theirs = nil, nil
            if type(text) == "string" then his, theirs = match(text, "^1|%x+|[^|]*|([^|]*)|(.*)$") end
            if theirs and theirs ~= items and good(ref, nil, text) then return true end      -- (another look of that name: its files stay its own)
            if his == "*" or his and his ~= story then who = "*" end
        end
    end
    local text = "1|" .. sub(model, 3) .. "|" .. (size or "") .. "|" .. who .. "|" .. items
    if who == "*" then
        for n = 1, #self.o.shelves do
            if at[n] and at[n] ~= "bad" and not self.out[n] then
                local was = self.shelf[n].get(self.space .. ref)
                if type(was) == "string" and not match(was, "^1|%x+|[^|]*|%*|") then
                    if self.shelf[n].set(self.space .. ref, text) then at[n], self.sure[ref] = "new", nil end
                    return nil
                end
            end
        end
    end
    if self:copies(ref) >= V.COPIES then return true end
    if not self:_write(ref, text, model) then return false end
    if self:copies(ref) >= V.COPIES then return true end
    return nil
end
-- No room: the second copy of the looks this save does not use (used[ref]) goes, MOST at a time, once the first is known to be whole and in
-- its file. Another save may need them: the last copy stays. How many went.
function V:spare(used, most)
    local gone = 0
    for ref, at in pairs(self.where) do
        if gone >= (most or 4) then break end
        if not used[ref] and self:copies(ref) >= V.COPIES then
            local first, second = nil, nil
            for n = 1, #self.o.shelves do
                if at[n] == "disk" and not first and not self.out[n] and self:_copy(n, ref) then first = n elseif at[n] and at[n] ~= "bad" and not self.out[n] then second = second or n end
            end
            if first and second then
                local text = self.shelf[second].get(self.space .. ref)
                if self.shelf[second].remove(self.space .. ref) then
                    at[second], self.sure[ref], gone = nil, nil, gone + 1
                    self.used[second] = self.used[second] - cost(self.space .. ref, text or "")
                end
            end
        end
    end
    return gone
end
-- At the player's own wish only (older saves may need them): the looks of this story that this save does not use go, `most` at a time. How many went.
function V:forget(used, story, most)
    local gone = 0
    for ref, at in pairs(self.where) do
        if gone >= (most or 8) then break end
        if not used[ref] then
            local mine, left, key = false, false, self.space .. ref
            for n, how in pairs(at) do
                local text = how ~= "bad" and self.shelf[n].get(key)
                mine = mine or type(text) == "string" and match(text, "^1|%x+|[^|]*|([^|]*)|") == story
            end
            for n in pairs(mine and at or {}) do
                local text = self.shelf[n].get(key)
                if not self.out[n] and self.shelf[n].remove(key) then
                    at[n], self.used[n] = nil, self.used[n] - cost(key, type(text) == "string" and text or "")
                else left = true end
            end
            if mine and not left then self.where[ref], self.new[ref], self.old[ref], self.sure[ref], gone = nil, nil, nil, nil, gone + 1 end
        end
    end
    return gone
end

return V
