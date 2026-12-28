-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL Interiors storage: the furniture of every property, kept inside the player's story saves.
--
-- Why its own storage: VCL Core keeps ownership and money in ONE 4096-byte save block. Furniture never goes
-- there, so a full or broken furniture store can never cost the player a property or a dollar.
--
-- Layout (format 2):
--   * One text document holds every furnished property. Model NAMES are written once for all the homes, sorted, each one
--     as the number of letters it shares with the name before it and the rest. So a save does not depend on any catalog
--     numbering and an unknown model is kept, not lost.
--   * An item is 9 characters: its model, its position relative to the property frame (1 cm steps), and one character for
--     a heading that is a multiple of 15 degrees and "no collision". 12 characters for any other heading (0.1 degree
--     steps) or other flags; 15 when it is more than 20 m from the frame. Always whole: the precision is the same.
--   * The checksum is made of every character of the document.
--   * The document is cut into save blocks (VISE gives 4096 bytes per name, 16 names for everybody).
--   * Two slots, A and B. A save always writes the slot that is NOT current and only then becomes current,
--     because its revision is higher. An interrupted write leaves the other slot whole: nothing is lost.
-- Format 1 (14 characters per item, the names written again in each home) is still read; the next save writes format 2.
-- Common subset of Luau and Lua 5.1. Tested outside the game.

local S = {}

S.VERSION = 2
S.BLOCK = 4096          -- bytes VISE accepts per save name
S.HEAD = 48             -- room kept for the block header
S.ITEM = 9              -- characters of a usual item (12 or 15 for the others)
S.RANGE = 131071        -- centimetres either side of the frame (1.3 km)
S.NEAR = 2047           -- the same for the positions written short
S.MAX_MODELS = 4096     -- model names in one document

local ALPHABET = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_"
local BYTE, VALUE, DIGIT = {}, {}, {}      -- digit -> character code, character code -> digit, digit -> character
for i = 1, 64 do
    local b = ALPHABET:byte(i)
    BYTE[i - 1] = b
    VALUE[b] = i - 1
    DIGIT[i - 1] = string.char(b)
end
local NAME = "^[%w_%.%-]+$"
local CELLS = "^[%w%-_]*$"
local floor, char, byte, sub = math.floor, string.char, string.byte, string.sub

local function round(v) return floor(v + 0.5) end

-- VISE stops a script callback after 120 000 VM steps (a step is a call or one turn of a loop), so the codec has no inner
-- loop per item: one string.char to write an item, one string.byte to read it, and the characters that do not depend on
-- the list of models are kept on the item (field _c) once computed.
local function tenths_of(h)
    return round(((h or 0) % (2 * math.pi)) * 1800 / math.pi) % 3600
end

-- The third character of an item says how the rest is written: 0 to 23, heading in steps of 15 degrees; 24 to 47, the same
-- without collision; ANY: heading and flags follow the position; FAR: the same, with the position in long form.
local ANY, FAR = 48, 49
local function tail(it)
    local x, y, z = round(it.x * 100), round(it.y * 100), round(it.z * 100)
    local far, near = S.RANGE, S.NEAR
    if not (x <= far and x >= -far and y <= far and y >= -far and z <= far and z >= -far) then return nil end
    local t, f = tenths_of(it.h), floor(it.flags or 0) % 64
    if t ~= t or f ~= f then return nil end             -- not a number: refused like a place that is too far
    if x <= near and x >= -near and y <= near and y >= -near and z <= near and z >= -near then
        x, y, z = x + 2048, y + 2048, z + 2048
        if f < 2 and t % 150 == 0 then
            return char(BYTE[t / 150 + f * 24], BYTE[floor(x / 64)], BYTE[x % 64], BYTE[floor(y / 64)], BYTE[y % 64],
                BYTE[floor(z / 64)], BYTE[z % 64])
        end
        return char(BYTE[ANY], BYTE[floor(x / 64)], BYTE[x % 64], BYTE[floor(y / 64)], BYTE[y % 64],
            BYTE[floor(z / 64)], BYTE[z % 64], BYTE[floor(t / 64)], BYTE[t % 64], BYTE[f])
    end
    x, y, z = x + 131072, y + 131072, z + 131072
    return char(BYTE[FAR],
        BYTE[floor(x / 4096)], BYTE[floor(x / 64) % 64], BYTE[x % 64],
        BYTE[floor(y / 4096)], BYTE[floor(y / 64) % 64], BYTE[y % 64],
        BYTE[floor(z / 4096)], BYTE[floor(z / 64) % 64], BYTE[z % 64],
        BYTE[floor(t / 64)], BYTE[t % 64], BYTE[f])
end

local PAIR = {}
local function pair(k)
    local s = PAIR[k]
    if not s then
        s = char(BYTE[floor(k / 64)], BYTE[k % 64])
        PAIR[k] = s
    end
    return s
end

local MOD = 2147483647

-- The values an item really has once saved: positions in whole centimetres, heading in tenths of a degree.
-- Interiors applies this on every change, so what is shown is exactly what a reload gives back.
function S.quantize(it)
    return {
        model = it.model,
        x = round(it.x * 100) / 100, y = round(it.y * 100) / 100, z = round(it.z * 100) / 100,
        h = tenths_of(it.h) * math.pi / 1800,
        flags = floor(it.flags or 0) % 64,
    }
end

local function sorted_ids(props)
    local ids = {}
    for id in pairs(props) do ids[#ids + 1] = id end
    table.sort(ids)
    return ids
end

-- The checksum of a document: every character counts, by its place too.
local function sum_of(text)
    local sum, all = #text, text .. "               "
    for i = 1, #text, 16 do
        local a, b, c, d, e, f, g, h, j, k, l, m, n, o, p, q = byte(all, i, i + 15)
        sum = (sum * 31 + ((a * 256 + b) * 256 + c) * 256 + d) % MOD
        sum = (sum * 31 + ((e * 256 + f) * 256 + g) * 256 + h) % MOD
        sum = (sum * 31 + ((j * 256 + k) * 256 + l) * 256 + m) % MOD
        sum = (sum * 31 + ((n * 256 + o) * 256 + p) * 256 + q) % MOD
    end
    return sum
end

-- How many letters two names share at their start (60 at most: one character says it). Twelve at a time: names are many.
local function shared(p, q)
    for n = 0, 48, 12 do
        local a, b, c, d, e, f, g, h, i, j, k, l = byte(p, n + 1, n + 12)
        local a2, b2, c2, d2, e2, f2, g2, h2, i2, j2, k2, l2 = byte(q, n + 1, n + 12)
        if a == nil or a ~= a2 then return n end
        if b == nil or b ~= b2 then return n + 1 end
        if c == nil or c ~= c2 then return n + 2 end
        if d == nil or d ~= d2 then return n + 3 end
        if e == nil or e ~= e2 then return n + 4 end
        if f == nil or f ~= f2 then return n + 5 end
        if g == nil or g ~= g2 then return n + 6 end
        if h == nil or h ~= h2 then return n + 7 end
        if i == nil or i ~= i2 then return n + 8 end
        if j == nil or j ~= j2 then return n + 9 end
        if k == nil or k ~= k2 then return n + 10 end
        if l == nil or l ~= l2 then return n + 11 end
    end
    return 60
end

-- Document -> text, checksum. doc = { props = { [id] = { frame = n, items = { { model, x, y, z, h, flags } } } } }.
-- Refusals: "bad_id", "bad_model", "out_of_range", "too_many_models".
function S.encode(doc)
    local ids, names, index = sorted_ids(doc.props or {}), {}, {}
    for _, id in ipairs(ids) do
        if type(id) ~= "string" or not id:match(NAME) then return nil, "bad_id" end
        local items = doc.props[id].items
        for i = 1, #items do
            local model = items[i].model
            if model == nil then return nil, "bad_model" end
            if index[model] == nil then
                if type(model) ~= "string" or not model:match(NAME) then return nil, "bad_model" end
                index[model] = true
                names[#names + 1] = model
            end
        end
    end
    if #names > S.MAX_MODELS then return nil, "too_many_models" end
    local lines = { "VCLI;" .. S.VERSION }
    if #names > 0 then
        table.sort(names)
        local cells, last = {}, ""
        for k = 1, #names do
            local name = names[k]
            local n = shared(last, name)
            cells[k] = DIGIT[n] .. sub(name, n + 1)
            index[name], last = PAIR[k - 1] or pair(k - 1), name
        end
        lines[2] = "N;" .. table.concat(cells, ",")
    end
    for _, id in ipairs(ids) do
        local p = doc.props[id]
        local items = p.items
        if #items > 0 then
            local cells = {}
            for i = 1, #items do
                local it = items[i]
                local c = it._c
                if not c then
                    c = tail(it)
                    if not c then return nil, "out_of_range" end
                    it._c = c
                end
                cells[i] = index[it.model] .. c
            end
            lines[#lines + 1] = "P;" .. id .. ";" .. floor(p.frame or 1) .. ";" .. table.concat(cells)
        end
    end
    local text = table.concat(lines, "\n")
    return text, sum_of(text)
end

local function split_text(text, sep)
    local out, from = {}, 1
    while true do
        local at = text:find(sep, from, true)
        if not at then
            out[#out + 1] = text:sub(from)
            return out
        end
        out[#out + 1] = text:sub(from, at - 1)
        from = at + 1
    end
end

-- A document of format 1, its lines cut already. Its checksum was made of the item values.
local function decode_1(lines)
    local doc, sum = { props = {} }, 7
    for i = 2, #lines do
        local parts = split_text(lines[i], ";")
        if #parts ~= 5 or parts[1] ~= "P" then return nil, "corrupt" end
        local id, frame, cells = parts[2], tonumber(parts[3]), parts[5]
        if not id:match(NAME) or not frame or doc.props[id] or #cells % 14 ~= 0 or not cells:match(CELLS)
            or #cells == 0 then
            return nil, "corrupt"
        end
        local names = split_text(parts[4], ",")
        for _, n in ipairs(names) do
            if not n:match(NAME) then return nil, "corrupt" end
        end
        local items = {}
        for at = 1, #cells, 14 do
            local a, b, c, d, e, f, g, h, j, k, l, m, n, o = byte(cells, at, at + 13)
            local idx = VALUE[a] * 64 + VALUE[b]
            local x = VALUE[c] * 4096 + VALUE[d] * 64 + VALUE[e]
            local y = VALUE[f] * 4096 + VALUE[g] * 64 + VALUE[h]
            local z = VALUE[j] * 4096 + VALUE[k] * 64 + VALUE[l]
            local t, flags = VALUE[m] * 64 + VALUE[n], VALUE[o]
            local model = names[idx + 1]
            if not model or t >= 3600 then return nil, "corrupt" end
            local it = {
                model = model,
                x = (x - 131072) / 100, y = (y - 131072) / 100, z = (z - 131072) / 100,
                h = t * math.pi / 1800, flags = flags, _c = false,
            }
            it._c = tail(it)
            if not it._c then return nil, "corrupt" end
            items[#items + 1] = it
            sum = (sum * 31 + x + y * 3 + z * 7 + t * 11 + flags * 13 + idx) % MOD
        end
        sum = (sum * 31 + #id + #names * 131 + floor(frame)) % MOD
        doc.props[id] = { frame = frame, items = items }
    end
    return doc, sum
end

-- Text -> document, checksum. Refusals: "corrupt", "newer" (written by a later VCL: must not be overwritten).
function S.decode(text)
    if type(text) ~= "string" then return nil, "corrupt" end
    local lines = split_text(text, "\n")
    local version = tonumber((lines[1] or ""):match("^VCLI;(%d+)$"))
    if not version then return nil, "corrupt" end
    if version > S.VERSION then return nil, "newer" end
    if version == 1 then return decode_1(lines) end
    if version ~= 2 then return nil, "corrupt" end
    local doc, names = { props = {} }, {}
    if #lines > 1 then
        local list, last = lines[2]:match("^N;(.+)$"), ""
        if not list then return nil, "corrupt" end
        for k, cell in ipairs(split_text(list, ",")) do
            local n = VALUE[byte(cell, 1) or 0]
            if not n or n > #last then return nil, "corrupt" end
            last = sub(last, 1, n) .. sub(cell, 2)
            if not last:match(NAME) then return nil, "corrupt" end
            names[k] = last
        end
    end
    for i = 3, #lines do
        local parts = split_text(lines[i], ";")
        if #parts ~= 4 or parts[1] ~= "P" then return nil, "corrupt" end
        local id, frame, cells = parts[2], tonumber(parts[3]), parts[4]
        if not id:match(NAME) or not frame or doc.props[id] or not cells:match(CELLS) or #cells == 0 then return nil, "corrupt" end
        local items, at, size = {}, 1, #cells
        while at <= size do
            local a, b, c, d, e, f, g, h, j, k, l, m, n, o, p = byte(cells, at, at + 14)
            local how = c and VALUE[c]
            local wide = how and (how < ANY and 9 or how == ANY and 12 or how == FAR and 15)
            if not wide or at + wide - 1 > size then return nil, "corrupt" end
            local model = names[VALUE[a] * 64 + VALUE[b] + 1]
            local x, y, z, t, flags
            if how == FAR then
                x = VALUE[d] * 4096 + VALUE[e] * 64 + VALUE[f] - 131072
                y = VALUE[g] * 4096 + VALUE[h] * 64 + VALUE[j] - 131072
                z = VALUE[k] * 4096 + VALUE[l] * 64 + VALUE[m] - 131072
                t, flags = VALUE[n] * 64 + VALUE[o], VALUE[p]
            else
                x, y, z = VALUE[d] * 64 + VALUE[e] - 2048, VALUE[f] * 64 + VALUE[g] - 2048, VALUE[h] * 64 + VALUE[j] - 2048
                if how == ANY then t, flags = VALUE[k] * 64 + VALUE[l], VALUE[m]
                elseif how < 24 then t, flags = how * 150, 0
                else t, flags = (how - 24) * 150, 1 end
            end
            if not model or t >= 3600 then return nil, "corrupt" end
            items[#items + 1] = {
                model = model, x = x / 100, y = y / 100, z = z / 100, h = t * math.pi / 1800, flags = flags,
                _c = sub(cells, at + 2, at + wide - 1),       -- (eight fields with its uid: one more would double the table)
            }
            at = at + wide
        end
        doc.props[id] = { frame = frame, items = items }
    end
    return doc, sum_of(text)
end

-- Is this text whole? Without making the items when the format allows it. true, or false and "corrupt" or "newer".
local function whole(text, sum)
    local version = tonumber(text:match("^VCLI;(%d+)"))
    if version and version > S.VERSION then return false, "newer" end
    if version == 2 then return sum_of(text) == sum, "corrupt" end
    local doc, got = S.decode(text)
    return doc ~= nil and got == sum, doc and "corrupt" or got
end

-- Bytes of document one slot of `blocks` save names can hold.
function S.capacity(blocks)
    return blocks * (S.BLOCK - S.HEAD)
end

-- Text and its checksum -> save blocks for one slot. Refusal: "too_large".
function S.cut(text, sum, rev, blocks)
    local piece = S.BLOCK - S.HEAD
    local n = math.max(1, math.ceil(#text / piece))
    if n > blocks then return nil, "too_large" end
    local out = {}
    for i = 1, n do
        local head = "VCLI" .. S.VERSION .. "|" .. rev .. "|" .. i .. "|" .. n .. "|" .. sum .. "|" .. #text .. "|"
        out[i] = head .. text:sub((i - 1) * piece + 1, i * piece)
        if #out[i] > S.BLOCK then return nil, "too_large" end
    end
    return out
end

local function head(block)
    if type(block) ~= "string" then return nil end
    local version, rev, i, n, sum, len, at = block:match("^VCLI(%d+)|(%d+)|(%d+)|(%d+)|(%d+)|(%d+)|()")
    if not version then return nil end
    return { version = tonumber(version), rev = tonumber(rev), i = tonumber(i), n = tonumber(n), sum = tonumber(sum),
        len = tonumber(len), body = block:sub(at) }
end

-- Save blocks of one slot -> text, revision and expected checksum. `read(i)` gives block i (or nil).
-- Refusals: "empty" (never written), "corrupt", "newer".
function S.join(read)
    local first = read(1)
    if first == nil or first == "" then return nil, "empty" end
    local h = head(first)
    if not h or h.i ~= 1 or h.n < 1 then return nil, "corrupt" end
    if h.version > S.VERSION then return nil, "newer" end
    local parts = { h.body }
    for i = 2, h.n do
        local k = head(read(i))
        if not k or k.i ~= i or k.rev ~= h.rev or k.n ~= h.n or k.sum ~= h.sum or k.version ~= h.version then
            return nil, "corrupt"
        end
        parts[i] = k.body
    end
    local text = table.concat(parts)
    if #text ~= h.len then return nil, "corrupt" end
    return text, h.rev, h.sum
end

-- A store over two slots of save names.
-- opts.slots = { { store, store, ... }, { store, store, ... } }; each store has load() -> gen, payload, err
-- and save(gen, text) -> boolean (the shape of Ports.store in vcl_ports).
local Store = {}
Store.__index = Store

function S.open(opts)
    local self = setmetatable({}, Store)
    self.slots = opts.slots
    self.blocks = #opts.slots[1]
    self.log = opts.log or function() end
    self.current, self.rev = nil, 0
    return self
end

function Store:capacity()
    return S.capacity(self.blocks)
end

-- The save generation right now (it moves when the player loads a story save), or nil when unavailable.
function Store:generation()
    local gen = self.slots[1][1].load()
    if type(gen) ~= "number" then return nil end
    return gen
end

-- Reads both slots. Returns { status, gen, doc, rev, slot, bytes, recovered }.
-- status: "ok", "empty" (nothing saved yet), "unavailable" (try again), "corrupt" (data present but unreadable:
-- never overwritten without the player's say), "newer" (written by a later VCL: read only).
function Store:load()
    local gen, slots, bad, newer = nil, {}, false, false
    for s, slot in ipairs(self.slots) do
        local blocks = {}
        for i, store in ipairs(slot) do
            local g, payload, err = store.load()
            if type(g) ~= "number" or err ~= nil then return { status = "unavailable", why = err or "unavailable" } end
            if gen ~= nil and g ~= gen then return { status = "unavailable", why = "moving" } end
            gen = g
            blocks[i] = payload
        end
        local text, rev, sum = S.join(function(i) return blocks[i] end)
        if text then slots[#slots + 1] = { text = text, rev = rev, sum = sum, slot = s }
        elseif rev == "newer" then newer = true
        elseif rev == "corrupt" then bad = true end
    end
    -- The latest first. Once one is read, the other is only checked: its items are not made for nothing.
    if #slots == 2 and slots[2].rev > slots[1].rev then slots[1], slots[2] = slots[2], slots[1] end
    local found = nil
    for _, c in ipairs(slots) do
        if found then
            local ok, why = whole(c.text, c.sum)
            if not ok then
                if why == "newer" then newer = true else bad = true end
            end
        else
            local doc, why = S.decode(c.text)
            if doc and why == c.sum then found = { doc = doc, rev = c.rev, slot = c.slot, text = c.text }
            elseif why == "newer" then newer = true
            else bad = true end
        end
    end
    if newer then return { status = "newer", gen = gen } end
    if found then
        self.current, self.rev = found.slot, found.rev
        if bad then self.log("VCL|INT|STORE|RECOVERED|slot=" .. found.slot .. "|rev=" .. found.rev) end
        -- What it takes in the save as this version writes it: that is what the room left is counted with.
        local text = found.text
        if text:sub(1, 7) ~= "VCLI;" .. S.VERSION .. "\n" and text ~= "VCLI;" .. S.VERSION then text = S.encode(found.doc) or text end
        return { status = "ok", gen = gen, doc = found.doc, rev = found.rev, slot = found.slot, bytes = #text,
            recovered = bad }
    end
    if bad then return { status = "corrupt", gen = gen } end
    self.current, self.rev = nil, 0
    return { status = "empty", gen = gen, doc = { props = {} }, rev = 0, bytes = 0 }
end

-- Writes the document into the slot that is not current. Returns true, bytes or false, code
-- ("too_large", "save_failed", or an encode refusal). On any failure the current slot is untouched.
function Store:save(gen, doc)
    local text, sum = S.encode(doc)
    if not text then return false, sum end
    local rev = self.rev + 1
    local blocks, big = S.cut(text, sum, rev, self.blocks)
    if not blocks then return false, big end
    local target = (self.current == 1) and 2 or 1
    -- Block 1 carries the revision that makes the slot count: it goes last.
    for i = #blocks, 1, -1 do
        if not self.slots[target][i].save(gen, blocks[i]) then
            self.log("VCL|INT|STORE|SAVE_FAILED|slot=" .. target .. "|block=" .. i)
            return false, "save_failed"
        end
    end
    self.current, self.rev = target, rev
    return true, #text
end

-- Forgets a corrupt store on the player's explicit request: both slots get a valid, empty document.
function Store:reset(gen)
    local text, sum = S.encode({ props = {} })
    for rev, target in ipairs({ 2, 1 }) do
        local blocks = S.cut(text, sum, rev, self.blocks)
        if not self.slots[target][1].save(gen, blocks[1]) then return false end
    end
    self.current, self.rev = 1, 2
    return true
end

return S
