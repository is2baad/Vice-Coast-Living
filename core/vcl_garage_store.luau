-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL garage store: the records of the garages as texts, in one to three blocks of the save.
--
-- A BLOCK STANDS BY ITSELF. "VCLG2|<block>|<revision>|<last car number>|<revisions seen>|<length>|<check>\n", then one line for each
-- thing. Block 1 has the garages, the places and the order that waits ; cars are in any of them, each one WHOLE in one block. So what
-- happens to a car (kept, out, moved to the other end of the map) is one write of one block, and no cut can halve it.
--   Each car has a revision of its own. When it no longer fits its block, it is written in another one FIRST ; the old copy stays
--   where it is, and is only wiped once a later load has read the new one back from the save. Found twice, the higher revision is it.
--   "Revisions seen" are those of the other blocks when this one was written: a block older than what another has seen is a
--   half-written pair. It is told in the log, and used as it is: each car in it is whole, as it was before.
--   A block that cannot be read, or that a later version wrote, is shut: nothing is written there, the others go on.
-- Blocks 2 and 3 are asked for only when they are needed: VISE has 16 names for all the scripts together.
--
-- THE PARTS. A car has about 145, of 32 bits, IN ORDER (the kind of a paint wipes the color put before it). Two cars have many in common:
-- 94 of 146 for one model, 78 of 147 for two different ones (measured on three cars, 28 Dec 2026). So a car is written after those before it in
-- its block, by what it repeats of them:
--   5 characters "#".."w"     a part (the first one is never above "u")
--   "x" and one character     so many parts, from where the last repeat would have gone on
--   "y" and three             so many parts, from that place in the list of all the parts before
-- Never longer than the parts alone. Everything needed to read a block is in the block: no list of the game, none of ours.
-- The first format, "VCLG1", one block, is read and written again as this one.
--
-- MORE CARS THAN THE SAVE CAN HOLD WHOLE. A car comes in whole, always. Then its look (its parts) is copied in the vault, outside the
-- save (vcl_garage_vault), at leisure. When a block is full, the oldest cars in it whose look is SAFE there (read back from the files after
-- a start of the game, twice) keep a LINE only, of about 60 characters: what it is, where it stands, its state, the name of its look, and
-- its first paint. So whatever happens to the vault, now or later, no car is lost: at worst it comes back with the look of the factory
-- in its own color (c.lost), its line goes on naming the look, and it wears it again the day the files are back.
--   No vault, or nothing safe in it: everything is as before, and a car that does not fit is refused before anything is promised.
--   c.items is read from the vault when it is asked for (that of a line only), and forgotten again.
-- A block with a line of that kind, or the number of the story, says "VCLG3": a version before leaves it alone.
-- Logic only, no game call. Common subset of Luau and Lua 5.1.

local S = {}
S.__index = S

S.NAMES = { "VCL Garages", "VCL Garages 2", "VCL Garages 3" }
S.LIMIT = 4096                      -- bytes of a block of the save
S.SPARE = { 600, 100, 100 }         -- left free when a car comes in: for the places and the orders, and for a car that changes
S.STATE = { "dirt", "inside", "mud", "fuel" }       -- what a record keeps besides the parts, in hundredths, in this order
S.WEAR = { { "engine", 100 }, { "body", 100 }, { "tires", 0 } }     -- then its damage (vcl_garage_wear), only when it has some: a version before does not look at it
S.MORE = { "preset", "roof", "tough" }      -- then, only when it has one: a preset of its kit, its roof is down, its tires cannot burst (whole numbers)
S.KIT = { { "r", "repair" }, { "p", "paint" }, { "c", "custom" }, { "w", "workshop" } }

S.LINE = 800                        -- left free somewhere, once some cars are lines: for one of them that changes, and must be whole again

local Vault = require("vcl_garage_vault")
local floor, max, min = math.floor, math.max, math.min
local byte, char, sub, find, match = string.byte, string.char, string.sub, string.find, string.match

-- Numbers of 32 bits, five characters each, "#" to "w": none of them is a separator.
function S.pack(items)
    local out = {}
    for i, v in ipairs(items) do
        local e = v % 85 v = floor(v / 85)
        local d = v % 85 v = floor(v / 85)
        local c = v % 85 v = floor(v / 85)
        out[i] = char(35 + floor(v / 85), 35 + v % 85, 35 + c, 35 + d, 35 + e)
    end
    return table.concat(out)
end
function S.unpack(text)
    if type(text) ~= "string" or #text % 5 ~= 0 then return nil end
    local out = {}
    for i = 1, #text, 5 do
        local a, b, c, d, e = byte(text, i, i + 4)
        local v = ((((a - 35) * 85 + b - 35) * 85 + c - 35) * 85 + d - 35) * 85 + e - 35
        if v < 0 or v >= 4294967296 then return nil end
        out[#out + 1] = v
    end
    return out
end

local function check(text)
    local a, b = 1, 0
    for i = 1, #text, 8 do
        local p, q, r, s, t, u, v, w = byte(text, i, i + 7)
        a = (a + p + 3 * (q or 0) + 5 * (r or 0) + 7 * (s or 0) + 11 * (t or 0) + 13 * (u or 0) + 17 * (v or 0) + 19 * (w or 0)) % 65521
        b = (b + a) % 65521
    end
    return b * 65536 + a
end

-- Parts by what they repeat. past = { the parts before, each 5 characters ; at = { [part] = its last place there } }.
S.RUN, S.FAR = 85, 85 * 85
function S.shorten(items, past)
    local out, list, n = {}, {}, #past
    for i = 1, #items, 5 do list[#list + 1] = sub(items, i, i + 4) end
    local i, next_at = 1, nil                               -- next_at: where the last repeat would have gone on
    while i <= #list do
        local v, from, go_on = list[i], nil, false
        if next_at and past[next_at] == v then from, go_on = next_at, true else from = past.at[v] end
        if from and from <= S.FAR then
            local run = 1
            while run < S.RUN and i + run <= #list and from + run <= n and past[from + run] == list[i + run] do run = run + 1 end
            if go_on then out[#out + 1] = char(120, 34 + run)
            else out[#out + 1] = char(121, 35 + floor((from - 1) / 85), 35 + (from - 1) % 85, 34 + run) end
            i, next_at = i + run, from + run
        else
            out[#out + 1] = v
            i, next_at = i + 1, next_at and next_at + 1     -- another part in the same slot, most of the time
        end
    end
    for _, v in ipairs(list) do past[#past + 1] = v past.at[v] = #past end
    return table.concat(out)
end
-- What a block was made of the last time, so that only what changed is made again: a block is made up to ten times before a car is refused.
-- memo = { chain = { { items, text }... } the whole cars, in order ; past, n = the parts of the first n of them ; row = { [car] = what its line was made of } }
local function short_of(memo, j, items)
    local chain = memo.chain
    local k = chain[j]
    if k and k.items == items then return k.text end
    for i = #chain, j, -1 do chain[i] = nil end
    if memo.n ~= j - 1 then                                 -- the parts of those before, again
        memo.past = { at = {} }
        local past, at, n = memo.past, memo.past.at, 0
        for i = 1, j - 1 do
            local s = chain[i].items
            for p = 1, #s, 5 do local v = sub(s, p, p + 4) n = n + 1 past[n] = v at[v] = n end
        end
    end
    chain[j] = { items = items, text = S.shorten(items, memo.past) }
    memo.n = j
    return chain[j].text
end
local function line_as_before(m, c, ref, at, paint)
    local s, t = m.state, c.state
    return m.ref == ref and m.n == at and m.uid == c.uid and m.rev == c.rev and m.spot == c.spot and m.at == c.at and m.mod == c.mod and m.model == c.model and m.plate == c.plate and
        m.ptype == c.ptype and m.size == c.size and m.paint == paint and s.dirt == t.dirt and s.inside == t.inside and s.mud == t.mud and s.fuel == t.fuel and
        s.engine == t.engine and s.body == t.body and s.tires == t.tires and s.preset == t.preset and s.roof == t.roof and s.tough == t.tough
end
function S.lengthen(text, past)
    local out, i, next_at, n = {}, 1, nil, #past
    while i <= #text do
        local c = byte(text, i)
        if c == 120 or c == 121 then
            local from, run
            if c == 120 then from, run, i = next_at, (byte(text, i + 1) or 0) - 34, i + 2
            else
                local a, b, r = byte(text, i + 1, i + 3)
                if not r then return nil end
                from, run, i = (a - 35) * 85 + b - 35 + 1, r - 34, i + 4
            end
            if not from or run < 1 or from < 1 or from + run - 1 > n then return nil end
            for k = from, from + run - 1 do out[#out + 1] = past[k] end
            next_at = from + run
        else
            local v = sub(text, i, i + 4)
            if not match(v, "^[#-u][#-w][#-w][#-w][#-w]$") then return nil end
            out[#out + 1], i, next_at = v, i + 5, next_at and next_at + 1
        end
    end
    for _, v in ipairs(out) do past[#past + 1] = v past.at[v] = #past end
    return table.concat(out)
end

-- A respray, on the parts of a record: each part of `off` leaves its rank to the same rank of `on` (S.NONE: nothing was there).
-- Done twice, it is as done once.
S.NONE = "....."
function S.swapped(items, off, on)
    local list = {}
    for i = 1, #items, 5 do list[#list + 1] = sub(items, i, i + 4) end
    for i = 1, #on, 5 do
        local was, now, put = sub(off, i, i + 4), sub(on, i, i + 4), false
        for k, v in ipairs(list) do if v == was or v == now then list[k], put = now, true break end end
        if not put then list[#list + 1] = now end
    end
    return table.concat(list)
end

-- THE TEXT OF ONE BLOCK ---------------------------------------------------------------------------------------------------------
local function kit(g)
    local s = ""
    for _, k in ipairs(S.KIT) do if g[k[2]] then s = s .. k[1] end end
    return s .. (g.rest or "")
end
local function read_kit(g, has)
    for _, k in ipairs(S.KIT) do g[k[2]] = find(has, k[1], 1, true) ~= nil end
    g.rest = (string.gsub(has, "[rpcw]", ""))
    return g
end
local function sorted(t)
    local out = {}
    for k in pairs(t) do out[#out + 1] = k end
    table.sort(out)
    return out
end

-- The numbers of a line: n characters, "#" to "w". nil: it does not go in.
local function put(v, n)
    if type(v) ~= "number" or v < 0 or v % 1 ~= 0 then return nil end
    local out = ""
    for _ = 1, n do out, v = char(35 + v % 85) .. out, floor(v / 85) end
    return v == 0 and out or nil
end
local function get(text, i, n)
    local v = 0
    for k = i, i + n - 1 do v = v * 85 + byte(text, k) - 35 end
    return v
end
-- Whole: its damage was only written for what follows it.
local function whole(state)
    if state.engine == 100 and state.body == 100 and state.tires == 0 then state.engine, state.body, state.tires = nil, nil, nil end
end
local function hundredths(state)
    local s = {}
    for i, k in ipairs(S.STATE) do s[i] = floor(max(0, min(1, state[k] or 0)) * 100 + 0.5) end
    local more = state.preset or state.roof or state.tough
    if state.engine or more then for i, k in ipairs(S.WEAR) do s[#S.STATE + i] = state[k[1]] or k[2] end end
    if more then for _, k in ipairs(S.MORE) do s[#s + 1] = state[k] or 0 end end
    return s
end
-- A car as a line, or nil when it cannot be one. at: the number of its place in the list of the block.
--   t|uid 3|rev 3|place 1|spot 2|flags 1|plate type 1|state 5|model 10|look 10|damage 3|size 5||paint|plate      (no bar before the first one shown "||")
local function line_of(c, ref, at, paint)
    local s = hundredths(c.state)
    local w, l, h = match(c.size or "", "^(%d+)%.(%d+)%.(%d+)$")
    if w and (tonumber(w) >= 1600 or tonumber(l) >= 1600 or tonumber(h) >= 1600) then return nil end
    local list = { "t|", put(c.uid, 3) or "", put(c.rev or 1, 3) or "", put(at - 1, 1) or "", put(c.spot, 2) or "",
        put((c.at == "o" and 1 or 0) + (c.mod and 2 or 0) + (s[5] and 4 or 0) + (w and 8 or 0) + (s[8] and 16 or 0), 1), put(c.ptype or 0, 1) or "",
        put(((s[1] * 101 + s[2]) * 101 + s[3]) * 101 + s[4], 5), put(tonumber(sub(c.model, 3, 10), 16), 5), put(tonumber(sub(c.model, 11, 18), 16), 5), ref }
    if s[5] then list[#list + 1] = put((floor(s[5]) * 101 + floor(s[6])) * 16 + s[7], 3) or "" end
    if w then list[#list + 1] = put((tonumber(w) * 1600 + tonumber(l)) * 1600 + tonumber(h), 5) end
    if s[8] then list[#list + 1] = (put(s[8], 5) or "") .. put(s[9] + 2 * s[10], 1) end
    local text = table.concat(list)
    if #text ~= 38 + (s[5] and 3 or 0) + (w and 5 or 0) + (s[8] and 6 or 0) then return nil end
    return text .. "|" .. (paint or "") .. "|" .. c.plate
end
local function read_line(line, places)
    local fixed, paint, plate = match(line, "^t|([#-w]+)|([#-w]*)|([^|]*)$")
    if not fixed or #fixed < 36 or #paint % 5 ~= 0 then return nil end
    local flags = get(fixed, 10, 1)
    local place, more = places[get(fixed, 7, 1) + 1], 37
    if not place or flags > 31 or #fixed ~= 36 + (floor(flags / 4) % 2) * 3 + (floor(flags / 8) % 2) * 5 + floor(flags / 16) * 6 then return nil end
    local c = { uid = get(fixed, 1, 3), rev = get(fixed, 4, 3), place = place, spot = get(fixed, 8, 2), at = flags % 2 == 1 and "o" or "i", mod = floor(flags / 2) % 2 == 1 or nil,
        ptype = get(fixed, 11, 1), model = string.format("0x%08X%08X", get(fixed, 17, 5), get(fixed, 22, 5)), ref = sub(fixed, 27, 36), paint = paint, plate = plate, size = "", state = {}, thin = true }
    local v = get(fixed, 12, 5)
    for i = #S.STATE, 1, -1 do c.state[S.STATE[i]], v = v % 101 / 100, floor(v / 101) end
    if v ~= 0 then return nil end
    if floor(flags / 4) % 2 == 1 then
        v, more = get(fixed, more, 3), more + 3
        c.state.tires, v = v % 16, floor(v / 16)
        c.state.body, c.state.engine = v % 101, floor(v / 101)
    end
    if floor(flags / 8) % 2 == 1 then
        v, more = get(fixed, more, 5), more + 5
        c.size = floor(v / 2560000) .. "." .. floor(v / 1600) % 1600 .. "." .. v % 1600
    end
    if flags >= 16 then
        v = get(fixed, more, 5)
        c.state.preset, v = v > 0 and v or nil, get(fixed, more + 5, 1)
        c.state.roof, c.state.tough = v % 2 == 1 and 1 or nil, v >= 2 and 1 or nil
    end
    whole(c.state)
    return c
end
local is_line                       -- does the save go on with a line for this car? (below)

-- d = { garages = { [id] = { places } (a driveway) or { places = 0, own = { [n] = home or "own" }, let = { [n] = tenant } } (a parking),
--         both with repair, paint, custom, workshop, rest },
--       cars = { car... }, ghosts = { car... }, order or nil, top = the highest number a car ever had, story = its name in the vault or nil }
-- car = { uid, rev, block, place, spot, at ("i" | "o"), model, plate, ptype, mod (true: of another mod), state = { dirt = 0..1... },
--         size = "w.l.h" in centimetres or "", items = packed text ; thin: a line in the save, with ref = the name of its look, paint }
-- head = { rev, seen = { [b] = rev } } ; lines (optional): { [car] = name of its look }, those that become a line.
-- The text, or nil and the size it would have.
function S.encode(d, b, head, lines, memo)
    memo = memo or { chain = {}, past = { at = {} }, n = 0, row = {} }
    local whole = 0
    local rows, three = {}, false
    if b == 1 then
        if d.story then rows[1], three = "s|" .. d.story, true end
        for _, id in ipairs(sorted(d.garages)) do
            local g = d.garages[id]
            if g.own then
                local by, own, let = {}, {}, {}
                for _, n in ipairs(sorted(g.own)) do by[g.own[n]] = (by[g.own[n]] and by[g.own[n]] .. "." or "") .. n end
                for i, who in ipairs(sorted(by)) do own[i] = who .. ":" .. by[who] end
                for i, n in ipairs(sorted(g.let or {})) do let[i] = n .. "=" .. g.let[n] end
                rows[#rows + 1] = table.concat({ "p", id, kit(g), table.concat(own, ";"), table.concat(let, ";") }, "|")
            else
                rows[#rows + 1] = "g|" .. id .. "|" .. g.places .. "|" .. kit(g)
            end
        end
        local o = d.order
        if o then rows[#rows + 1] = table.concat({ "o", o.place, o.what, o.ticket, o.uid or 0, o.off or "", o.on or "" }, "|") end
    end
    local places, names, at = {}, #rows + 1, nil
    for _, list in ipairs({ d.ghosts or {}, d.cars }) do
        for _, c in ipairs(list) do
            if (c.block or 1) == b then
                local ref, row = lines and lines[c] or is_line(c) and c.ref, nil
                if ref then
                    at = places[c.place] or #places + 1
                    local m, paint = memo.row[c], not is_line(c) and c.shade or c.paint
                    if m and line_as_before(m, c, ref, at, paint) then row = m.text
                    else
                        row = line_of(c, ref, at, paint)
                        if not row then return nil, S.LIMIT * 2 end
                        local t = c.state
                        memo.row[c] = { text = row, ref = ref, n = at, uid = c.uid, rev = c.rev, spot = c.spot, at = c.at, mod = c.mod, model = c.model, plate = c.plate, ptype = c.ptype,
                            size = c.size, paint = paint, state = { dirt = t.dirt, inside = t.inside, mud = t.mud, fuel = t.fuel, engine = t.engine, body = t.body, tires = t.tires, preset = t.preset, roof = t.roof, tough = t.tough } }
                    end
                    if not places[c.place] then places[at], places[c.place] = c.place, at end
                else
                    whole = whole + 1
                    row = table.concat({ "v", c.uid, c.rev or 1, c.place, c.spot, c.at .. (c.mod and "m" or ""), (string.gsub(c.model, "^0x", "")), c.plate,
                        c.ptype or 0, table.concat(hundredths(c.state), "."), c.size or "", short_of(memo, whole, c.items) }, "|")
                end
                rows[#rows + 1] = row
            end
        end
    end
    if #places > 0 then three = true table.insert(rows, names, "l|" .. table.concat(places, "|")) end
    local body, seen = table.concat(rows, "\n"), {}
    for k = 1, #S.NAMES do seen[k] = (head.seen or {})[k] or 0 end
    local text = table.concat({ three and "VCLG3" or "VCLG2", b, head.rev, d.top or 0, table.concat(seen, "."), #body, check(body) }, "|") .. "\n" .. body
    if #text > S.LIMIT then return nil, #text end
    return text
end

local function read_car(line, old, past)
    local uid, rev, place, spot, at, mod, model, plate, ptype, state, size, items
    if old then
        uid, place, spot, at, model, plate, ptype, state, items =
            match(line, "^v|(%d+)|([%w_%.%-]+)|(%d+)|([io])|(%x+)|([^|]*)|(%-?%d+)|([%d%.]+)|(.*)$")
        rev, size = 1, ""
        if not uid or #items % 5 ~= 0 then return nil end
    else
        uid, rev, place, spot, at, mod, model, plate, ptype, state, size, items =
            match(line, "^v|(%d+)|(%d+)|([%w_%.%-]+)|(%d+)|([io])(m?)|(%x+)|([^|]*)|(%-?%d+)|([%d%.]+)|([%d%.]*)|(.*)$")
        items = uid and S.lengthen(items, past)
        if not items then return nil end
    end
    if #model ~= 16 then return nil end
    local c = { uid = tonumber(uid), rev = tonumber(rev), place = place, spot = tonumber(spot), at = at, mod = mod == "m" or nil, model = "0x" .. string.upper(model),
        plate = plate, ptype = tonumber(ptype), state = {}, size = size, items = items }
    local i = 0
    for n in string.gmatch(state, "%d+") do
        i = i + 1
        local k, m = S.WEAR[i - #S.STATE], S.MORE[i - #S.STATE - #S.WEAR]
        if m and tonumber(n) > 0 then c.state[m] = tonumber(n) end
        if S.STATE[i] then c.state[S.STATE[i]] = tonumber(n) / 100 elseif k then c.state[k[1]] = min(k[2] == 0 and 15 or 100, tonumber(n)) end
    end
    if c.state.engine then c.state.body, c.state.tires = c.state.body or 100, c.state.tires or 0 end
    whole(c.state)
    return c
end

-- One block: { rev, block, top, seen, garages, cars, order }, or nil and why: "empty", "newer", "damaged". A line that is not
-- understood makes the whole damaged: never written over.
function S.decode(text)
    if type(text) ~= "string" or text == "" then return nil, "empty" end
    local d = { garages = {}, cars = {}, seen = {}, block = 1, top = 0 }
    local rev, size, sum, body = match(text, "^VCLG1|(%d+)|(%d+)|(%d+)\n(.*)$")
    local old = rev ~= nil
    if not old then
        local b, top, seen
        b, rev, top, seen, size, sum, body = match(text, "^VCLG[23]|(%d)|(%d+)|(%d+)|([%d%.]+)|(%d+)|(%d+)\n(.*)$")
        if not rev then return nil, match(text, "^VCLG[4-9]|") and "newer" or "damaged" end
        d.block, d.top = tonumber(b), tonumber(top)
        for n in string.gmatch(seen, "%d+") do d.seen[#d.seen + 1] = tonumber(n) end
    end
    if #body ~= tonumber(size) or check(body) ~= tonumber(sum) then return nil, "damaged" end
    d.rev, d.old = tonumber(rev), old
    local past, places = { at = {} }, {}
    for line in string.gmatch(body, "[^\n]+") do
        local kind = sub(line, 1, 2)
        if kind == "v|" then
            local c = read_car(line, old, past)
            if not c then return nil, "damaged" end
            c.block = d.block
            d.cars[#d.cars + 1], d.top = c, max(d.top, c.uid)
        elseif kind == "t|" then
            local c = read_line(line, places)
            if not c then return nil, "damaged" end
            c.block = d.block
            d.cars[#d.cars + 1], d.top = c, max(d.top, c.uid)
        elseif kind == "l|" then
            for id in string.gmatch(sub(line, 3), "[%w_%.%-]+") do places[#places + 1] = id end
        elseif kind == "s|" then
            d.story = match(line, "^s|(%w+)$")
            if not d.story then return nil, "damaged" end
        elseif kind == "g|" then
            local id, places, has = match(line, "^g|([%w_%.%-]+)|(%d+)|(%w*)$")
            if not id then return nil, "damaged" end
            d.garages[id] = read_kit({ places = tonumber(places) }, has)
        elseif kind == "p|" then
            local id, has, own, let = match(line, "^p|([%w_%.%-]+)|(%w*)|([^|]*)|([^|]*)$")
            if not id then return nil, "damaged" end
            local g = read_kit({ places = 0, own = {}, let = {} }, has)
            for who, list in string.gmatch(own, "([%w_%.%-]+):([%d%.]+)") do
                for n in string.gmatch(list, "%d+") do g.own[tonumber(n)] = who end
            end
            for n, who in string.gmatch(let, "(%d+)=([%w_%.%-]+)") do g.let[tonumber(n)] = who end
            d.garages[id] = g
        elseif kind == "o|" then
            local place, what, ticket, uid, off, on = match(line, "^o|([%w_%.%-]+)|(%l+)|(%d+)|(%d+)|([^|]*)|(.*)$")
            if not place then return nil, "damaged" end
            d.order = { place = place, what = what, ticket = tonumber(ticket), uid = tonumber(uid), off = off, on = on }
        else
            return nil, "damaged"
        end
    end
    return d
end

-- THE BLOCKS -------------------------------------------------------------------------------------------------------------------------
-- stores: { store of block 1, of block 2, of block 3 } (Ports.store), the last ones may be missing ; log(line) ; more (optional): { vault =
-- vcl_garage_vault ; paint(items, model) -> the parts, packed, that give a plain car its color ; seed() -> a number, another at each start }
function S.new(stores, log, more)
    more = more or {}
    local self = setmetatable({ stores = stores, log = log or function() end, rev = {}, open = {}, shut = {}, none = {}, bytes = {}, wipe = {}, seen = {},
        vault = more.vault, paint = more.paint, seed = more.seed, memo = {}, turn = 0, rest = 0, marked = {} }, S)
    self.line = { __index = function(c, k) if k == "items" then return self:_items(c) end return nil end }
    return self
end

-- THE LOOK OF A CAR WHOSE SAVE HOLDS A LINE. "ok" ; "wait": the shelves are not all there, nothing is known ; "lost": it is nowhere. A lost look
-- stays so until the next load, even found meanwhile: the car that stands there was made plain, and must not be read as what it should be.
function S:look(c)
    if not c.thin or rawget(c, "items") then return "ok" end
    if c.lost then return "lost" end
    local v, items, failed = self.vault, nil, nil
    if v then items, failed = v:get(c.ref, c.model) end
    if items then return "ok" end
    if v and (failed or not v:settled()) then return "wait" end
    c.lost = true
    self.log("LOST_LOOK|" .. c.uid .. "|" .. c.model .. "|" .. c.ref)
    return "lost"
end
function S:_items(c)
    local how = self:look(c)
    if how == "ok" then return (self.vault:get(c.ref, c.model)) or "" end
    return how == "lost" and (rawget(c, "plain") or c.paint) or ""
end
-- A car whose look is lost was made plain: these are its parts now (packed). Parked again as it is, it goes on waiting for its look ; changed, that is
-- its look from then on.
function S:plain(c, items) if c.lost then c.plain = items end end
local function same_parts(a, b)
    if a == b then return true end
    if #a ~= #b then return false end
    local n = {}
    for i = 1, #a, 5 do local v = sub(a, i, i + 4) n[v] = (n[v] or 0) + 1 end
    for i = 1, #b, 5 do
        local v = sub(b, i, i + 4)
        if (n[v] or 0) == 0 then return false end
        n[v] = n[v] - 1
    end
    return true
end
-- Does the save go on with its line? (Its parts were put in it again, and are others: no.)
is_line = function(c)
    if not c.thin then return false end
    local items = rawget(c, "items")
    return items == nil or Vault.ref(c.model, items) == c.ref or c.lost == true and rawget(c, "plain") ~= nil and same_parts(items, c.plain)
end
-- The name of the look of a car that is whole. Made once for each look, with its paint (c.shade). Never c.ref nor c.paint: those are what the save has.
function S:_name(c)
    if c.named ~= c.items then
        c.named, c.name = c.items, Vault.ref(c.model, c.items)
        c.shade = self.paint and self.paint(c.items, c.model) or ""
    end
    return c.name
end

-- Reads one block into d. True when it can be written afterwards. told: block 1 says that it holds something.
function S:_open(b, d, told)
    if self.open[b] then return true end
    if self.shut[b] or self.none[b] or not self.stores[b] then return false end
    local g, text, err = self.stores[b].load()
    local t, why = nil, "not_read"
    if type(g) == "number" and err == nil and g == self.gen then
        t, why = S.decode(text)
        if t and t.block ~= b then t, why = nil, "damaged" end
    end
    if not t and why == "not_read" and not told then       -- no block of ours was ever there: a name we cannot have hides no car
        self.none[b] = true
        self.log("NONE|block " .. b)
        return false
    end
    if not t and why ~= "empty" then
        self.shut[b] = why
        self.log("SHUT|block " .. b .. "|" .. why)
        return false
    end
    self.open[b], self.rev[b], self.bytes[b] = true, t and t.rev or 0, #(text or "")
    if not t then return true end
    d.top, self.seen[b], d.story = max(d.top, t.top), t.seen, d.story or t.story
    local at = {}                                           -- number -> where it is in the list (a hundred cars, looked for once each)
    for i, k in ipairs(d.cars) do at[k.uid] = i end
    for _, c in ipairs(t.cars) do
        if c.thin then setmetatable(c, self.line) end
        local other = at[c.uid]
        if not other then d.cars[#d.cars + 1], at[c.uid] = c, #d.cars + 1
        else                                                -- twice: both were read back, so the older one can be wiped
            local k = d.cars[other]
            local older = c.rev > k.rev and k or c
            if older == k then d.cars[other] = c end
            self.wipe[older.block] = true
            self.log("TWICE|" .. c.uid .. "|the older one is in block " .. older.block)
        end
    end
    return true
end

-- Everything the save has: d (see S.encode) ; or nil and why ("not_now": to be asked again ; "newer", "damaged": nothing may be written).
function S:load(gen)
    local g, text, err = self.stores[1].load()
    -- Nothing can be known: the other names are asked for all the same, or VISE leaves them out of the saves made from now on.
    local function carry() for b = 2, #self.stores do self.stores[b].load() end end
    if type(g) ~= "number" or err ~= nil or g ~= gen then      -- nothing is decided on a guess
        if err == "not_read" then carry() end
        return nil, "not_now"
    end
    self.gen, self.rev, self.open, self.shut, self.none, self.bytes, self.seen, self.wipe = gen, {}, {}, {}, {}, {}, {}, {}
    self.turn, self.rest, self.marked, self.idle, self.no_room, self.nameless, self.memo = 0, 0, {}, 0, nil, nil, {}
    local t, why = S.decode(text)
    if t and t.block ~= 1 then t, why = nil, "damaged" end
    if not t and why ~= "empty" then carry() return nil, why end
    local d = { garages = t and t.garages or {}, order = t and t.order, cars = {}, ghosts = {}, top = 0 }
    self:_open(1, d, true)
    -- The others are asked for only when block 1 knows of them (it is told before their first use).
    for b = 2, #self.stores do if t and (t.seen[b] or 0) > 0 then self:_open(b, d, true) end end
    for b, seen in pairs(self.seen) do
        for k, r in ipairs(seen) do
            if k ~= b and self.open[k] and r > max(1, self.rev[k]) then self.log("HALF|block " .. k .. " is older (" .. self.rev[k] .. ") than block " .. b .. " knew (" .. r .. ")") end
        end
    end
    table.sort(d.cars, function(p, q) return p.uid < q.uid end)
    return d
end

function S:unread() return next(self.shut) ~= nil end
-- A block that may be read another day: an older copy of a car may be in it, which cannot be wiped now.
function S:hidden() for _, why in pairs(self.shut) do if why ~= "damaged" then return true end end return false end

function S:_text(d, b, more, lines)
    local seen = {}
    for k = 1, #S.NAMES do
        if k ~= b then seen[k] = max(self.rev[k] or 0, more == k and 1 or 0) end
        if k ~= b and self.shut[k] then seen[k] = max(1, seen[k]) end           -- still there, though it could not be read
    end
    local memo = self.memo[b]
    if not memo then
        memo = { row = setmetatable({}, { __mode = "k" }) }
        for k = 1, 2 do memo[k] = { chain = {}, past = { at = {} }, n = 0, row = memo.row } end
        self.memo[b] = memo
    end
    return S.encode(d, b, { rev = (self.rev[b] or 0) + 1, seen = seen }, lines, memo[lines and 2 or 1])
end
-- May this car, whole in the save, become a line? The name of its look, or nil.
function S:_safe(c)
    if not self.vault or is_line(c) then return nil end
    local ref = self:_name(c)
    if not self.vault:safe(ref, c.model) or not line_of(c, ref, 1) then return nil end
    -- (once for each look: what is there under this name is this look. Two of one name, one chance in 4e14 for 150 cars: this car stays whole)
    if c.sure ~= ref then c.sure = self.vault:get(ref, c.model) == c.items and ref or nil end
    return c.sure
end
-- The text of block b with `spare` characters left free, and the cars that become lines for it ({ [car] = look }, the oldest first, as few as it
-- takes) ; or nil and its size. but: a car that stays whole.
S.GAIN = 330                        -- what a line is taken to save, before it is counted
function S:_fit(d, b, more, spare, but)
    local limit, text, size = S.LIMIT - (spare or 0), self:_text(d, b, more)
    size = text and #text or size
    if size <= limit then return text, nil end
    if not self.vault then return nil, size end
    local lines, lists, i, k = {}, { d.ghosts or {}, d.cars }, 0, 1
    while size > limit do
        local n = 0
        while n < math.ceil((size - limit) / S.GAIN) and k <= 2 do
            i = i + 1
            local c = lists[k][i]
            if not c then k, i = k + 1, 0
            elseif (c.block or 1) == b and c ~= but then
                local ref = self:_safe(c)
                if ref then lines[c], n = ref, n + 1 end
            end
        end
        if n == 0 then return nil, size end
        text, size = self:_text(d, b, more, lines)
        size = text and #text or size
    end
    return text, lines
end
-- Writes one block. true ; or false and "save_full" or "save_failed", and nothing was written.
function S:write(d, b, more, but)
    if not self.open[b] then return false, "save_failed" end
    local text, lines = self:_fit(d, b, more, 0, but)
    if not text then self.log("FULL|block " .. b .. "|" .. tostring(lines)) return false, self:_full(d) end
    if self.stores[b].save(self.gen, text) ~= true then return false, "save_failed" end
    self.rev[b], self.bytes[b], self.wipe[b] = self.rev[b] + 1, #text, nil
    for _, list in ipairs({ d.ghosts or {}, d.cars }) do    -- what the save holds of each, now that it has it
        for _, c in ipairs(list) do
            if (c.block or 1) == b then
                if lines and lines[c] then
                    c.thin, c.ref, c.paint, c.items, c.named, c.name, c.shade = true, lines[c], c.shade or c.paint, nil, nil, nil, nil
                    setmetatable(c, self.line)
                    self.log("LINE|" .. c.uid .. "|" .. c.ref)
                elseif is_line(c) then c.items = nil
                elseif c.thin then c.thin, c.ref, c.paint, c.lost, c.plain = nil, nil, nil, nil, nil end
            end
        end
    end
    return true
end
-- Why a car does not go in: "save_wait" when a look of today only has to be read back from its files, after a start of the game ; "not_ready": the
-- shelves are not there yet.
function S:_full(d)
    local v = self.vault
    if v and not v:settled() then return "not_ready" end
    if v and v:usable() >= Vault.COPIES then
        for _, c in ipairs(d.cars) do
            if c.block and not is_line(c) and not self:_safe(c) and (not self.no_room or v:copies(c.name) >= Vault.COPIES) then return "save_wait" end
        end
    end
    return "save_full"
end

-- The size of block b with this record in it, when there is room for it and `spare` characters more ; or nil. whole: no other car becomes a line for it.
function S:_room(d, c, b, spare, whole)
    if not self.open[b] then return nil end
    local was, text, size = c.block, nil, nil
    c.block = b
    if whole then text, size = self:_text(d, b) else text, size = self:_fit(d, b, nil, spare, c) end
    c.block = was
    size = text and #text or size
    return size + spare <= S.LIMIT and size or nil
end
-- Once some cars are lines, one of them that changes must be whole again: S.LINE characters are left for it, somewhere, when another car comes in.
function S:_reserve(d, c, b)
    local lines = false
    for _, k in ipairs(d.cars) do lines = lines or k.thin == true end
    if not lines then return true end
    local was, found = c.block, false
    c.block = b
    for k = 1, #self.stores do found = found or self.open[k] == true and self:_fit(d, k, nil, S.LINE, c) ~= nil end
    c.block = was
    return found
end
-- Where a record that is in d.cars can be written: its own block when it still fits ; else the one it makes the least longer ; else one where older
-- cars can become lines.
function S:_place(d, c)
    if c.block and self:_room(d, c, c.block, 0) then return c.block end
    local best, cost = nil, nil
    for b = 1, #self.stores do
        if b ~= c.block and (self.open[b] or not best and self:_open(b, d)) then       -- another name of the save only when the others are full
            local size = self:_room(d, c, b, S.SPARE[b], true)
            if size and (not cost or size - self.bytes[b] < cost) then best, cost = b, size - self.bytes[b] end
        end
    end
    for b = 1, best and 0 or self.vault and #self.stores or 0 do
        if b ~= c.block and not best and self:_room(d, c, b, S.SPARE[b]) then best = b end
    end
    if best and not c.block and not self:_reserve(d, c, best) then return nil end
    return best
end
-- Would it go in as it is now? True ; or false and why.
function S:fits(d, c)
    if self:_place(d, c) then return true end
    return false, self:_full(d)
end

-- Writes the record c, which is in d.cars. was: a copy of it as the save has it ; nil: a new one. The answers of S:write ; when it is
-- refused the caller puts c back as it was.
function S:put(d, c, was)
    local home, b = c.block, self:_place(d, c)
    if not b then return false, self:_full(d) end
    if b ~= 1 and self.rev[b] == 0 then                     -- block 1 tells of a block before it holds anything
        local as_saved = {}
        for _, k in ipairs(d.cars) do if k ~= c then as_saved[#as_saved + 1] = k elseif was then as_saved[#as_saved + 1] = was end end
        local ok, code = self:write({ garages = d.garages, order = d.order, ghosts = d.ghosts, cars = as_saved, top = d.top, story = d.story }, 1, b)
        if not ok then return false, code end
    end
    local rev, top, ghosts = c.rev, d.top, d.ghosts
    c.block, c.rev, d.top, self.idle = b, (rev or 0) + 1, max(d.top or 0, c.uid), 0
    if home and home ~= b and was then                      -- the old copy stays in its block, as it is there
        d.ghosts = {}
        for _, g in ipairs(ghosts) do if not (g.uid == c.uid and g.block == b) then d.ghosts[#d.ghosts + 1] = g end end
        d.ghosts[#d.ghosts + 1] = was
    end
    local ok, code = self:write(d, b, nil, c)
    if not ok then
        c.block, c.rev, d.top, d.ghosts = home, rev, top, ghosts
        return false, code
    end
    if home and home ~= b then self.log("MOVED|" .. c.uid .. "|block " .. home .. " to " .. b) end
    return true
end

-- Erases the record c. Its older copies go first: they would be taken for the car otherwise.
function S:erase(d, c)
    for i = #d.ghosts, 1, -1 do
        local g = d.ghosts[i]
        if g.uid == c.uid then
            table.remove(d.ghosts, i)
            local ok, code = self:write(d, g.block)
            if not ok then table.insert(d.ghosts, i, g) return false, code end
        end
    end
    for b = 1, #self.stores do                              -- those a load found, and that were not wiped yet
        if self.wipe[b] and b ~= c.block then
            local ok, code = self:write(d, b)
            if not ok then return false, code end
        end
    end
    for i, k in ipairs(d.cars) do
        if k == c then
            table.remove(d.cars, i)
            local ok, code = self:write(d, c.block)
            if not ok then table.insert(d.cars, i, c) return false, code end
            return true
        end
    end
    return false, "none"
end

-- THE ARCHIVE --------------------------------------------------------------------------------------------------------------------------
S.PACE, S.CALM = 0.2, 5             -- seconds between two cars looked at ; once all were found in order
-- Every tick, with what load() gave. One car at a time: its look gets its two copies in the vault. Nothing here changes what the save says, but
-- for the name of the story, written once.
function S:tick(dt, d)
    local v = self.vault
    if not v then return end
    if v:tick(dt) then self.rest = 0 end
    self.rest = self.rest - dt
    if self.rest > 0 or #d.cars == 0 or not v:settled() or v:usable() == 0 then return end
    self.rest = self.idle >= #d.cars and S.CALM or S.PACE
    self.turn = self.turn % #d.cars + 1
    local c = d.cars[self.turn]
    if not d.story and not self.nameless then
        d.story = string.sub(string.format("%08X", floor(self.seed and self.seed() or 0) % 4294967296), 1, 8)
        if not self:write(d, 1) then d.story, self.nameless = nil, true end      -- not a letter more goes in: the looks are nobody's until the next load
        return
    end
    self.idle = self.idle + 1
    if self:look(c) ~= "ok" then return end
    local ref = c.thin and c.ref or self:_name(c)
    if v:copies(ref) >= Vault.COPIES and self.marked[ref] then
        if not c.thin then v:safe(ref, c.model) end         -- (looked at now: it is asked for when a car comes in)
        return
    end
    self.idle = 0
    v:prove(ref, c.model)
    local done = v:put(ref, c.model, c.items, c.size, d.story or "*")
    if done then self.marked[ref] = true return end
    if done == false and not self.no_room then
        if v:spare(self:_used(d)) == 0 then
            self.no_room = true
            self.log("VAULT_FULL|the look of car " .. c.uid .. " stays in the save only")
        end
    end
    if self.no_room then self.idle = #d.cars end
end
function S:_used(d)
    local used = {}
    for _, list in ipairs({ d.ghosts or {}, d.cars }) do for _, c in ipairs(list) do used[c.thin and c.ref or self:_name(c)] = true end end
    return used
end
-- The player asks for room: the former looks of this story leave the vault, some at a time. Older saves of it may still name them. How many went.
function S:forget(d)
    if not self.vault or not d.story then return 0 end
    self.no_room = nil
    return self.vault:forget(self:_used(d), d.story)
end
-- For a page or the log: { cars, lines (whose look is in the vault only), lost, full }.
function S:told(d)
    local out = { cars = #d.cars, lines = 0, lost = 0, full = self.no_room == true }
    for _, c in ipairs(d.cars) do
        if c.thin then out.lines = out.lines + 1 end
        if c.lost then out.lost = out.lost + 1 end
    end
    return out
end

return S
