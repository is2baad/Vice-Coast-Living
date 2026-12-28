-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL tenants: every tenant is somebody. Who he is (vcl_tenant_people), what he writes (vcl_tenant_talk) and, here, what he
-- thinks of the owner, what he wishes for, the rent he would accept for it, and what happens when he is badly treated.
--
-- TIME is the age of the lease, kept by vcl_rentals: one day = 40 s of play. Every delay below is a day of that lease, so
-- nothing advances while the game is not running, and a reload loses two minutes at most. Each home is looked at once a day.
--
-- WHAT IS SAVED (vcl_home_store, short texts, numbers separated by ";"):
--   ten   1;seed;index;first rent;trust;respect;anger;grave;patience;next wish;counter;level;its day;raises;last one;
--         parts;why;warned;unfixed;day      index: that of the lease ; below 0: the name comes from the seed
--   req   1;number;wish;importance;luck;gain;day;due;state;low;high;counter;offers;thought;minded;postponed;rent;days
--         state: o open, c counter-offer, p postponed, t thinking, a agreed, w work begun, f done, its rent still to be set
--   con   1;number;level;step;why;day;used;argument[;ticket;former argument]     the last two while he is being paid
--   cand  1;seed.rent;... the people who came for a home that seeks a tenant, the likeliest first
--   hist  the last messages: day, letter, wish [.number] [* not read yet], separated by ","
--
-- THE NEGOTIATION. For a wish that adds `gain` to what the home could be let for:
--   k     = 0.45 + 0.12 importance + (trust - 50) / 250 + (satisfaction - 60) / 400 + (50 - temper) / 500 - 0.12 recent raises
--   raise = gain * k, plus 15 % of what the rent is under the market, or less 35 % of what it is over it
--   low   = rent + raise : always accepted      high = low + a margin (more with a patient person) : never above it
-- never over his budget. In between, the most he accepts is low + luck * (high - low): luck is drawn ONCE, with the wish,
-- and saved; low and high are fixed by the first offer. The same offer therefore always gets the same answer.
--
-- CONFLICTS. `anger` is what he feels ; `grave` counts only what really harms him (repairs left, promises broken, trouble).
-- A wish turned down adds anger up to CALM and nothing to grave; levels 2 to 4 need both. See LADDER.
-- Money never moves from here, except what the player accepts through `calm` (vcl_pay) and a rent that comes later
-- (vcl_rentals). Logic only, no game call. Common subset of Luau and Lua 5.1.

local People = require("vcl_tenant_people")
local Talk = require("vcl_tenant_talk")
local Rentals = require("vcl_rentals")

local Tenants = {}
Tenants.__index = Tenants

Tenants.DAY = 40
Tenants.YEAR = 360          -- days before the same part of the home may be asked for, or paid for by a raise, again
Tenants.FIRST = 15          -- no wish before this day of the lease
Tenants.ROUNDS = 3          -- different offers for one wish
Tenants.CROSS = 50          -- above this anger he writes curtly, whoever he is
Tenants.CALM = 40           -- a wish turned down never brings anger above this
Tenants.APART = 10          -- days between two levels of a conflict
Tenants.NOTICE = 3          -- days between a warning and what it announces
Tenants.SCENE = 15          -- days he looks for the owner before giving up
Tenants.HISTORY = 7
Tenants.PER_TICK = 3        -- homes looked at in one tick, at most
-- What a level takes: anger, and grave.
Tenants.LADDER = { { 35, 0 }, { 60, 25 }, { 80, 60 }, { 95, 80 } }

local hash = People.hash
local floor, max, min = math.floor, math.max, math.min
local function whole(v) return max(0, floor(tonumber(v) or 0)) end
local function pct(v) return max(0, min(100, floor(v + 0.5))) end
local function list_has(text, c) return text:find(c, 1, true) ~= nil end

local PART = { paint = "walls", floor = "floor", light = "light", doors = "doors", piece = "furniture" }
local PART_LETTER = { walls = "w", floor = "f", light = "l", doors = "d", furniture = "u" }        -- "v": the last visit
local WORK_DAYS = { paint = 15, floor = 20, light = 12, doors = 15, piece = 12 }
local STATE = { o = "open", c = "counter", p = "postponed", t = "thinking" }
local STEPS = { "talk", "warn", "scene", "after", "promise", "paying", "renting" }
local STEP = {}
for i, s in ipairs(STEPS) do STEP[s] = i end
local WHY_LIST = { "r", "w", "n", "p", "m", "u" }
local WHY = {}
for i, w in ipairs(WHY_LIST) do WHY[w] = i end

Tenants.person = People.person

-- opts: core, rentals (vcl_rentals), store (vcl_home_store), rules (vcl_rules), pay (vcl_pay) ; random() -> 0..1 ;
--   log(text) ; notify(text)
--   facts(id) -> what the home is, or nil ; cost(id, wish) -> { self, pro, gain_rent, days } or nil when it cannot be done
--   on_damage(id, points, uid), optional: the tenant damages the home (level 3); without it, the condition of the lease
-- To be given to Rentals.new, each through a small function: name -> name_of, and on_let, on_stop, may_leave.
function Tenants.new(opts)
    local self = setmetatable({}, Tenants)
    self.core, self.rentals, self.store, self.rules, self.pay = opts.core, opts.rentals, opts.store, opts.rules, opts.pay
    self.random = opts.random or math.random
    self.log, self.notify = opts.log or function() end, opts.notify or function() end
    self.facts, self.cost, self.on_damage = opts.facts, opts.cost, opts.on_damage
    self.homes, self.gen, self.fresh, self.since, self.last, self.bills = {}, nil, 0, 0, {}, {}
    if self.pay and self.pay.owner then
        self.pay:owner("calm", function(b, taken)
            self.bills[#self.bills + 1] = { gen = self.core.gen, id = b.id, uid = tonumber(b.memo), taken = taken }
        end)
    end
    return self
end

-- TEXTS OF THE SAVE ---------------------------------------------------------------------------------------------------
local function split(text)
    local f = {}
    for part in string.gmatch(type(text) == "string" and text or "", "[^;]+") do f[#f + 1] = part end
    return f
end

local KEYS = { "ten", "req", "con", "hist" }

local function encode(r)
    local parts = {}
    for _, c in ipairs({ "d", "f", "l", "u", "v", "w" }) do if r.parts[c] then parts[#parts + 1] = c .. r.parts[c] end end
    local out = { ten = table.concat({ 1, r.seed, r.index, r.base, r.trust, r.respect, r.anger, r.grave, r.patience, r.next, r.n,
        r.level, r.level_day, r.raises, r.raise_day, #parts > 0 and table.concat(parts, ".") or "-", r.why, r.warned and 1 or 0,
        r.unfixed and 1 or 0 }, ";") }
    local q, c = r.q, r.con
    if q then
        out.req = table.concat({ 1, q.n, q.o, q.imp, q.luck, q.gain, q.day, q.due, q.state, q.low, q.high, q.counter,
            #q.offers > 0 and table.concat(q.offers, ".") or "-", q.thought and 1 or 0, q.minded, q.posts, q.rent, q.days }, ";")
    end
    if c then out.con = table.concat({ 1, c.n, c.level, STEP[c.step], c.why, c.day, c.used ~= "" and c.used or "-", c.arg }, ";")
        .. (c.ticket and ";" .. c.ticket .. ";" .. (c.was or 0) or "") end
    if #r.hist > 0 then
        local t = {}
        for i, h in ipairs(r.hist) do
            t[i] = h.day .. (h.cross and h.letter:upper() or h.letter) .. h.o .. (h.num > 0 and ("." .. h.num) or "") .. (h.unread and "*" or "")
        end
        out.hist = table.concat(t, ",")
    end
    return out
end

local function read_ten(text)
    local f = split(text)
    if f[1] ~= "1" or #f < 20 or not Talk.WHY[f[17]] then return nil end
    local r = { seed = whole(f[2]), index = tonumber(f[3]) or 0, base = max(1, whole(f[4])), trust = pct(whole(f[5])),
        respect = pct(whole(f[6])), anger = pct(whole(f[7])), grave = pct(whole(f[8])), patience = pct(whole(f[9])), next = whole(f[10]),
        n = whole(f[11]), level = min(4, whole(f[12])), level_day = whole(f[13]), raises = whole(f[14]), raise_day = whole(f[15]),
        parts = {}, why = f[17], warned = f[18] == "1", unfixed = f[19] == "1", day = whole(f[20]), hist = {} }
    for c, d in string.gmatch(f[16], "(%l)(%d+)") do r.parts[c] = tonumber(d) end
    return r
end

local function read_req(text)
    local f = split(text)
    if f[1] ~= "1" or #f < 18 or not Talk.WISHES[whole(f[3])] or not f[9]:match("^[ocptawf]$") then return nil end
    local q = { n = whole(f[2]), o = whole(f[3]), imp = max(1, min(3, whole(f[4]))), luck = pct(whole(f[5])), gain = whole(f[6]),
        day = whole(f[7]), due = whole(f[8]), state = f[9], low = whole(f[10]), high = whole(f[11]), counter = whole(f[12]), offers = {},
        thought = f[14] == "1", minded = whole(f[15]), posts = whole(f[16]), rent = whole(f[17]), days = whole(f[18]) }
    for v in string.gmatch(f[13], "%d+") do q.offers[#q.offers + 1] = tonumber(v) end
    return q
end

local function read_con(text)
    local f = split(text)
    if f[1] ~= "1" or #f < 8 or not STEPS[whole(f[4])] or not Talk.WHY[f[5]] then return nil end
    return { n = whole(f[2]), level = max(1, min(4, whole(f[3]))), step = STEPS[whole(f[4])], why = f[5], day = whole(f[6]),
        used = f[7] ~= "-" and f[7] or "", arg = whole(f[8]), ticket = tonumber(f[9]), was = tonumber(f[10]) }
end

local function read_hist(text)
    local out = {}
    for d, c, o, num, star in string.gmatch(type(text) == "string" and text or "", "(%d+)(%a)(%d+)%.?(%d*)(%*?)") do
        local cross = c:upper() == c                -- a capital: he was angry when he wrote it
        c = c:lower()
        if Talk.BY_LETTER[c] and #out < Tenants.HISTORY then
            out[#out + 1] = { day = tonumber(d), letter = c, o = tonumber(o), num = tonumber(num) or 0, unread = star == "*",
                cross = cross or nil }
        end
    end
    return out
end

local function decode(texts)
    local r = read_ten(texts.ten)
    if not r then return nil end
    r.q, r.con, r.hist = read_req(texts.req), read_con(texts.con), read_hist(texts.hist)
    r.person = People.person(r.seed, r.index > 0 and r.index or 0, r.base)
    r.say = {}
    return r
end
Tenants.encode, Tenants.decode = encode, decode

-- Puts the four texts in the store. now: written to the disk at once, and the answer says whether they are.
local function put(self, id, r, texts, now)
    local same = r.saved ~= nil and r.day - r.saved_day < 10
    if same then for _, k in ipairs(KEYS) do if r.saved[k] ~= texts[k] then same = false break end end end
    if same and not now then return true end
    for _, k in ipairs(KEYS) do
        local v = texts[k]
        if k == "ten" then v = v .. ";" .. r.day end
        local ok, code = self.store:set(id, k, v)
        if not ok then r.saved = nil return false, code end
    end
    r.saved, r.saved_day = texts, r.day
    if now then return self.store:flush() end
    return true
end

local function snapshot(r)
    local t = encode(r)
    t.ten = t.ten .. ";" .. r.day
    return t
end

-- Speaks once the change is kept.
local function speak(self, r)
    for _, m in ipairs(r.say) do
        self.fresh = self.fresh + 1
        if self.rules:on("notices") then self.notify(r.person.name .. ": " .. m.text, m.sev >= 3 and "urgent" or nil) end
    end
    r.say = {}
end

-- Keeps what was changed since `before` (a snapshot), or puts everything back. For what the player decides: an answer
-- that is not on the disk is not given.
local function commit(self, id, r, before)
    local ok, code = put(self, id, r, encode(r), true)
    if ok then speak(self, r) return true end
    local back = decode(before)
    if back then
        back.market = r.market
        self.homes[id] = back
        put(self, id, back, encode(back), false)
    end
    return false, code or "save_failed"
end

-- The same for what happens by itself: it stays in memory and is written when it can be.
local function keep(self, id, r, now)
    put(self, id, r, encode(r), now)
    speak(self, r)
end

-- SMALL TOOLS ---------------------------------------------------------------------------------------------------------
local function home_name(self, id)
    local e = self.core.index and self.core.index[id]
    return e and e.name or id
end

local function uid_of(r, n) return (r.seed % 9000 + 1000) * 100 + n % 100 end
local function next_n(r) r.n = r.n + 1 return r.n end

local function call(self, fn, ...)
    if not fn then return nil end
    local ok, v = pcall(fn, ...)
    if ok then return v end
    self.log("VCL|TENANT|ERROR|" .. tostring(v))
    return nil
end

local function today_of(lease) return floor(lease.age / Tenants.DAY) end

local function text_of(r, h)
    local event = Talk.BY_LETTER[h.letter]
    local n = hash(r.seed, h.day, string.byte(h.letter) + h.o * 128)
    if event == "wish" then return Talk.wish(h.o, r.person, n) end
    local w = Talk.WISHES[h.o]
    return Talk.say(event, r.person, n, { rent = h.num, days = h.num, what = w and w.what, why = WHY_LIST[h.o], cross = h.cross })
end

-- A message of the tenant. how: nil (on screen and in the inbox), "quiet" (inbox only), "read" (already read: it is
-- the answer to what the player just did). Returns its text.
local function say(r, event, o, num, how)
    local h = { day = r.day, letter = Talk.EVENTS[event].letter, o = o or 0, num = whole(num), unread = how ~= "read",
        cross = r.anger >= Tenants.CROSS or nil }
    if event == "wish" then h.unread = false end        -- shown for as long as the wish is open
    r.hist[#r.hist + 1] = h
    while #r.hist > Tenants.HISTORY do table.remove(r.hist, 1) end
    local text = text_of(r, h)
    if how == nil then r.say[#r.say + 1] = { text = text, sev = Talk.EVENTS[event].sev } end
    return text
end

local function feel(r, change)
    for k, n in pairs(change) do r[k] = pct(r[k] + n) end
end

-- Anger, and what is really held against the owner. cap: never above it from this.
local function anger(self, r, n, grave, why, cap)
    local much = (self.rules:value("mood") or 1) * (0.7 + r.person.temper / 150)
    local to = r.anger + n * much
    if cap then to = max(r.anger, min(cap, to)) end
    if to > r.anger then r.why = why end
    r.anger, r.grave = pct(to), pct(r.grave + (grave or 0) * min(1.4, much))
end

local function gap(self, from, to) return floor(from + (to - from) * min(1, max(0, self.random())) + 0.5) end
local function patience_of(self, days) return max(3, floor(days * (self.rules:value("patience") or 1) + 0.5)) end
local function next_wish(self, r) r.next = r.day + max(1, floor(gap(self, 25, 60) * (self.rules:value("asks") or 1) + 0.5)) end

-- Messages that have nothing left to say are put away: events, separated by spaces.
local function hush(r, events)
    for _, h in ipairs(r.hist) do
        if list_has(" " .. events .. " ", " " .. Talk.BY_LETTER[h.letter] .. " ") then h.unread = false end
    end
end

local function close(self, r)
    local w = Talk.WISHES[r.q.o]
    hush(r, "remind counter yes toomuch late")
    r.parts[PART_LETTER[PART[w.kind]]] = r.day
    r.q = nil
    next_wish(self, r)
end

local function market_of(self, id, r, lease)
    if not r.market then
        local f = call(self, self.facts, id)
        r.market = f and tonumber(f.market) or self.rentals:quote(id) or lease.rent
    end
    return r.market
end

-- THE HOMES -----------------------------------------------------------------------------------------------------------
local function newcomer(self, id, index, seed, rent, day)
    local r = { seed = seed, index = index, base = max(1, whole(rent)), anger = 0, grave = 0, n = 0, level = 0, level_day = 0,
        raises = 0, raise_day = 0, parts = {}, why = "r", warned = false, unfixed = false, day = day, hist = {}, say = {} }
    r.person = People.person(seed, index > 0 and index or 0, r.base)
    r.trust, r.respect, r.patience = 50, 50, pct(40 + r.person.patience / 2)
    r.next = max(Tenants.FIRST, day + 10) + gap(self, 0, 20)
    return r
end

-- Somebody was there before tenants had a life, or his record is lost: the same name, nothing between him and the owner.
local function stranger(self, id, lease)
    local seed = 0
    for i = 1, #id do seed = (seed * 31 + string.byte(id, i)) % 100000 end
    seed = hash(seed, lease.index, 1) % 100000
    self.log("VCL|TENANT|KNOWN|" .. id .. "|" .. lease.index)
    return newcomer(self, id, lease.index, seed, lease.rent, today_of(lease))
end

-- What the days alone change. Returns a function: how many times a period of n days was completed meanwhile.
local function drift(r, today)
    local from = r.day
    r.day = today
    local function every(n) return floor(today / n) - floor(from / n) end
    if r.anger > 0 then r.anger = pct(r.anger - every(4)) end
    if r.grave > 0 then r.grave = pct(r.grave - every(6)) end
    local usual = pct(40 + r.person.patience / 2)
    if r.patience < usual then r.patience = min(usual, r.patience + every(2)) end
    return every
end

local function erase(self, id)
    local any = false
    for _, k in ipairs(KEYS) do
        if self.store:get(id, k) ~= nil then self.store:set(id, k, nil) any = true end
    end
    if any then self.store:flush() end                  -- refused: the store writes it again by itself
end

local function adopt(self, id, lease)
    local texts = {}
    for _, k in ipairs(KEYS) do texts[k] = self.store:get(id, k) end
    local r = texts.ten and decode(texts) or nil
    -- A record that speaks of another lease (another version of the module was used meanwhile) is not this tenant's.
    if r and (math.abs(r.index) ~= lease.index or today_of(lease) < r.day - 6) then r = nil end
    if not r then
        if texts.ten then erase(self, id) end
        -- Chosen, and the game stopped before he was written down: he is the one of those who came who pays this rent.
        for _, k in ipairs(lease.age < 4 * Tenants.DAY and self:_people(id) or {}) do
            if not r and k.rent == lease.rent then r = newcomer(self, id, -lease.index, k.seed, k.rent, today_of(lease)) end
        end
        r = r or stranger(self, id, lease)
    end
    -- The day is only written with something else: the days since then were lived before the game was closed. The last
    -- one is looked at again: it changed nothing, or what it changed did not reach the disk.
    if today_of(lease) - 1 > r.day then drift(r, today_of(lease) - 1) end
    if r.con and #r.hist == 0 then say(r, "level1", WHY[r.con.why], 0, "quiet") end
    self.homes[id] = r
    keep(self, id, r)
    return r
end

-- THE PEOPLE WHO COME -------------------------------------------------------------------------------------------------
-- A home put up for rent: two or three people come, and the owner chooses. What each of them offers goes with who he is: the
-- careful and the calm know their worth and offer a little less, the others a little more. Drawn once, and saved.
local CAND = "cand"

local function offered(person, rent, n)
    local by = 100 - (person.care - 56) * 0.09 + (person.temper - 50) * 0.05 + (n % 3 - 1)
    return max(1, floor(rent * max(94, min(105, by)) / 100))
end

-- Draws them. Returns how many.
function Tenants:visitors(id, rent)
    if not self.store:ready() or not self.core.state.owned[id] then return 0 end
    local first = floor(min(0.999999, max(0, self.random())) * 100000)
    local n, parts, seen = self.random() < 0.3 and 2 or 3, { "1" }, { [self.last[id] or -1] = true }
    for i = 1, n do
        local seed = hash(first, i, 91) % 100000
        while seen[seed] do seed = (seed + 1) % 100000 end
        seen[seed] = true
        parts[#parts + 1] = seed .. "." .. offered(People.person(seed, 0, rent), rent, hash(seed, 3, 92))
    end
    if not self.store:set(id, CAND, table.concat(parts, ";"), true) then return 0 end
    self.log("VCL|TENANT|VISITORS|" .. id .. "|" .. n)
    return n
end

function Tenants:_people(id)
    local text = self.store:get(id, CAND)
    if not text or text:sub(1, 2) ~= "1;" then return nil end
    local out = {}
    for seed, rent in string.gmatch(text, "(%d+)%.(%d+)") do
        seed, rent = tonumber(seed), tonumber(rent)
        out[#out + 1] = { seed = seed, rent = rent, person = People.person(seed, 0, rent) }
    end
    return #out > 0 and out or nil
end

-- { { seed, rent, person }, ... } or nil when nobody waits for an answer.
function Tenants:candidates(id)
    local h = self.rentals.homes[id]
    return h and h.state == "seeking" and h.seq == 1 and self:_people(id) or nil
end

-- What the former owners say, and how a person keeps a home: in words, never the figures.
function Tenants.reference(p)
    return p.temper >= 72 and "Quick to get angry" or p.temper >= 45 and "Says what is wrong" or p.patience >= 55 and "Calm and patient" or "Calm"
end
function Tenants.keeps(p)
    return p.care >= 72 and "Very tidy" or p.care >= 55 and "Tidy" or p.care >= 40 and "A bit messy" or "Careless"
end

function Tenants:choose(id, seed)
    for _, c in ipairs(self:candidates(id) or {}) do
        if c.seed == seed then return self.rentals:accept(id, { seed = seed, rent = c.rent }) end
    end
    return false, "none"
end
function Tenants:turn_down(id)
    local ok, code = self.rentals:look_again(id)
    if ok then self.store:set(id, CAND, nil) end
    return ok, code
end

local function ready(self)
    local c = self.core
    return c.ready == true and not c.readonly and self.store:ready() and self.rentals.loaded and self.rentals.gen == c.gen
end

-- Reads everything again: at the start, and when the player loads another save.
local function reload(self)
    self.homes, self.gen, self.fresh, self.last, self.since = {}, self.core.gen, 0, {}, 1
    local kept = {}
    for _, b in ipairs(self.bills) do if b.gen == self.gen then kept[#kept + 1] = b end end
    self.bills = kept
    local n = 0
    for id in pairs(self.core.state.owned) do
        local lease = self.rentals:lease(id)
        if lease then
            adopt(self, id, lease)
            n = n + 1
        else
            erase(self, id)
        end
    end
    self.log("VCL|TENANT|LOAD|tenants=" .. n)
end

-- The record of a home and its lease, or nil when nobody lives there or nothing can be read yet.
local function look(self, id)
    if self.gen ~= self.core.gen or not ready(self) then return nil end
    local lease = self.rentals:lease(id)
    if not lease then return nil end
    return self.homes[id], lease
end

-- FROM VCL_RENTALS ----------------------------------------------------------------------------------------------------
function Tenants:name(id, index)
    local r = self.gen == self.core.gen and self.homes[id] or nil
    return r and math.abs(r.index) == index and r.person.name or Rentals.TENANTS[index]
end

function Tenants:on_let(id, index, chosen)
    if not ready(self) then return end                  -- known by the name of his lease, at the next tick
    if self.gen ~= self.core.gen then reload(self) end
    local lease = self.rentals:lease(id)
    if not lease then return end
    local seed = chosen or floor(min(0.999999, max(0, self.random())) * 100000)
    if not chosen and self.last[id] == seed then seed = (seed + 1) % 100000 end      -- never the same person twice in a row
    self.last[id] = seed
    local r = newcomer(self, id, -index, seed, lease.rent, 0)
    say(r, "hello", 0, 0, "quiet")
    self.homes[id] = r
    self.log("VCL|TENANT|NEW|" .. id .. "|seed=" .. seed .. "|" .. r.person.profile .. "|budget=" .. r.person.budget)
    keep(self, id, r, true)
end

-- Nothing of him stays with the home.
function Tenants:on_stop(id, why)
    self.homes[id] = nil
    if self.gen == self.core.gen and self.store:ready() and self.core.state.owned[id] then erase(self, id) end
    self.log("VCL|TENANT|GONE|" .. id .. "|" .. tostring(why))
end

-- WISHES --------------------------------------------------------------------------------------------------------------
local BY = {}
for i, w in ipairs(Talk.WISHES) do
    BY[w.kind] = BY[w.kind] or {}
    BY[w.kind][w.to] = i
end
local COLOURS = { "white", "sage", "blue", "terracotta", "sand" }
local PLAIN = {}
for _, c in ipairs(COLOURS) do PLAIN[c] = true end
local FLOORS = { "oak", "travertine", "marble", "granite", "concrete" }
local LIGHTS = { "warm", "neutral", "modern", "luxury", "miami", "cozy", "minimal" }
local DOORS = { "white", "modern", "oak" }
-- importance ; weight ; anywhere: also in a home of the game's own, where we do not know what is already there
local PIECES = { { "bed", 3, 3 }, { "fridge", 3, 2 }, { "sofa", 2, 2 }, { "washer", 2, 1 }, { "tv", 2, 2 },
    { "desk", 1, 1, true }, { "storage", 1, 1, true } }

local function count(v) return type(v) == "table" and #v or tonumber(v) or 0 end

-- What this person could ask for in this home: { o, importance, weight }. Only what the facts allow.
local function candidates(r, f)
    local out, p, has = {}, r.person, type(f.finish) == "table" and f.finish or {}
    local function free(kind)
        local d = r.parts[PART_LETTER[PART[kind]]]
        return d == nil or r.day - d >= Tenants.YEAR
    end
    local function add(kind, to, imp, weight)
        local o = BY[kind][to]
        if o then out[#out + 1] = { o = o, imp = max(1, min(3, imp)), weight = weight } end
    end
    -- His taste, or a change when he already has it.
    local function other(list, now, liked)
        if now ~= liked then return liked, 1 end
        local at = hash(r.seed, r.n, 11) % #list + 1
        if list[at] == now then at = at % #list + 1 end
        return list[at], 0.35
    end
    local picky = p.care >= 65 and 1 or 0
    if f.remote and type(f.finish) == "table" then
        local walls = has.walls
        if free("paint") and (walls == nil or PLAIN[walls]) then
            local to, much = other(COLOURS, walls, p.taste.walls)
            add("paint", to, 1 + picky, 3 * much)
        end
        if free("floor") then
            local to, much = other(FLOORS, has.floor, p.taste.floor)
            add("floor", to, 1 + picky, 1.5 * much)
        end
        if free("light") then
            local to, much = other(LIGHTS, has.light, p.taste.light)
            add("light", to, 1, 2 * much)
        end
    end
    if f.remote and free("doors") and count(f.openings) > count(f.doors) then
        add("doors", DOORS[hash(r.seed, 5, 5) % #DOORS + 1], p.household > 1 and 3 or 2, 2)
    end
    if type(f.pieces) == "table" and free("piece") then
        for _, k in ipairs(PIECES) do
            local need = k[1] == "bed" and p.household >= 3 and 2 or 1
            if (f.remote or k[4]) and count(f.pieces[k[1]]) < need then add("piece", k[1], k[2], k[3] * 0.7) end
        end
    end
    return out
end

-- The wish as the other modules see it, without the figures of the negotiation.
local function describe(r, q)
    local w = Talk.WISHES[q.o]
    local out = { uid = uid_of(r, q.n), kind = w.kind, title = w.title, part = PART[w.kind], importance = q.imp }
    if w.kind == "piece" then out.want = w.to
    elseif w.kind == "doors" then out.change = { door = w.to }
    else out.change = { [PART[w.kind]] = w.to } end
    return out
end

local function ask(self, id, r, lease)
    r.next = r.day + 5                                  -- if nothing comes of it
    if r.anger > 60 or r.con and r.con.level >= 2 then return end
    local f = call(self, self.facts, id)
    if type(f) ~= "table" then return end
    r.market = tonumber(f.market) or r.market
    local list = candidates(r, f)
    if type(r.only) == "string" then                    -- trial mode: this kind of wish, whatever he would rather have
        for i = #list, 1, -1 do if Talk.WISHES[list[i].o].kind ~= r.only then table.remove(list, i) end end
    end
    r.only = nil
    local idle = false
    for _ = 1, 4 do
        local all = 0
        for _, c in ipairs(list) do all = all + c.weight end
        if all <= 0 then break end
        local at, k = min(0.999999, max(0, self.random())) * all, 1
        while k < #list and at >= list[k].weight do at, k = at - list[k].weight, k + 1 end
        local c = table.remove(list, k)
        local q = { n = r.n + 1, o = c.o, imp = c.imp, luck = 0, gain = 0, day = r.day, due = 0, state = "o", low = 0, high = 0,
            counter = 0, offers = {}, minded = 0, posts = 0, rent = 0, days = 0 }
        local cost = call(self, self.cost, id, describe(r, q))
        -- Works that would add nothing any more (a part done already, a home improved as far as it goes) are asked now and then.
        local vain = type(cost) == "table" and whole(cost.gain_rent) == 0 and (cost.pro or cost.self or 0) > 0
        if vain and hash(r.seed, r.day, c.o) % 4 > 0 then
            cost, idle = nil, true
        end
        if type(cost) == "table" and (cost.self or cost.pro) then
            q.gain = whole(cost.gain_rent)
            q.luck = floor(min(1, max(0, self.random())) * 100)
            q.due = r.day + patience_of(self, 8 + r.patience / 10)
            next_n(r)
            r.q = q
            say(r, "wish", q.o)
            self.log("VCL|TENANT|WISH|" .. id .. "|" .. Talk.WISHES[q.o].kind .. ":" .. Talk.WISHES[q.o].to .. "|gain=" .. q.gain)
            return
        end
    end
    if idle then next_wish(self, r) else r.next = r.day + 10 end
end

-- NEGOTIATION ---------------------------------------------------------------------------------------------------------
local function round_down(v)
    local step = v >= 2000 and 10 or v >= 400 and 5 or 1
    return floor(v / step) * step
end

local function raises_of(r) return r.day - r.raise_day <= Tenants.YEAR and r.raises or 0 end

-- low: always accepted ; high: never above. Fixed once the first offer is made.
local function terms(self, id, r, lease)
    local q = r.q
    if q.high > 0 then return q.low, q.high end
    local rent, p = lease.rent, r.person
    local under = market_of(self, id, r, lease) - rent
    local k = 0.45 + 0.12 * q.imp + (r.trust - 50) / 250 + (lease.satisfaction - 60) / 400 + (50 - p.temper) / 500 - 0.12 * raises_of(r)
    local raise = q.gain * max(0.1, min(1.15, k)) + under * (under > 0 and 0.15 or 0.35)
    local top = max(rent, p.budget)
    local low = max(rent, min(top, round_down(rent + max(0, min(raise, rent * 0.2)))))
    local margin = max((low - rent) * (0.25 + 0.35 * p.patience / 100), rent * 0.015, 1)
    return low, max(low, min(top, floor(low + margin + 0.5)))
end

local function limit_of(q, low, high) return low + floor((high - low) * q.luck / 100) end

-- What he says to this figure, whatever was said before: accept, counter or refuse.
local function judge(r, q, low, high, now, rent)
    if rent <= now or rent <= limit_of(q, low, high) then return "accept" end
    if rent > r.person.budget or rent > high + 1.5 * max(low - now, now * 0.04) then return "refuse" end
    return limit_of(q, low, high) > now and "counter" or "refuse"
end

function Tenants:odds(id, rent)
    local r, lease = look(self, id)
    if not r or not r.q or not STATE[r.q.state] or type(rent) ~= "number" then return nil end
    local q = r.q
    local low, high = terms(self, id, r, lease)
    local sure, top, chance = max(low, q.counter), high, 0
    -- What he already said is known to both.
    if q.state ~= "t" then for _, o in ipairs(q.offers) do top = min(top, o - 1) end end
    if rent <= lease.rent or rent <= sure then chance = 1
    elseif rent <= top then chance = (top - rent + 1) / (top - sure + 1) end
    local label = chance >= 0.85 and "Very likely" or chance >= 0.6 and "Likely" or chance >= 0.35 and "Uncertain"
        or chance >= 0.1 and "Unlikely" or "Very unlikely"
    return chance, label
end

local function agree(self, id, r, rent, lease)
    local q = r.q
    local cost = call(self, self.cost, id, describe(r, q))
    local days = max(WORK_DAYS[Talk.WISHES[q.o].kind], type(cost) == "table" and tonumber(cost.days) and math.ceil(cost.days) + 8 or 0)
    q.state, q.rent, q.minded, q.days = "a", rent, 0, patience_of(self, days)
    q.due = r.day + q.days
    hush(r, "remind counter toomuch")
    if rent > lease.rent then
        local before = raises_of(r)
        if rent > max(q.low, q.counter) then feel(r, { trust = -1 - floor(6 * (rent - q.low) / max(1, q.high - q.low)) }) end
        if before > 0 then
            feel(r, { trust = -3 * before, respect = -before })
            anger(self, r, 2 * before, 0, "m", Tenants.CALM)
        end
        r.raises, r.raise_day = before + 1, r.day
    end
    self.log("VCL|TENANT|AGREED|" .. id .. "|" .. lease.rent .. ">" .. rent .. "|days=" .. q.days)
end

local function drop(self, id, r, how)
    local o = r.q.o
    feel(r, { trust = -4, respect = -2 })
    anger(self, r, 4, 0, "m", Tenants.CALM)
    self.rentals:adjust(id, { sat = -3 })
    close(self, r)
    return say(r, "drop", o, 0, how)
end

local function counter_of(q, low, high, now)
    local most = limit_of(q, low, high)
    -- He keeps a little in hand the first time.
    local first = max(low, now + 1, min(most, round_down(low + (most - low) * 0.5)))
    return max(q.counter, #q.offers >= 2 and most or first)
end

-- rent: whole dollars, the current one for a gift. Returns "accept", "refuse", "counter" and his figure, "think" (he
-- answers in a few days by a message) or "drop" (the wish is over), then his words as a third value; or false and a
-- code: none, not_ready, bad_rent, save_failed, too_large.
function Tenants:propose(id, rent)
    local r, lease = look(self, id)
    if not r then return false, "not_ready" end
    local q = r.q
    if not q or not STATE[q.state] then return false, "none" end
    if type(rent) ~= "number" or rent % 1 ~= 0 or rent < 1 or rent > 9e12 then return false, "bad_rent" end
    local now, before, answer, text = lease.rent, snapshot(r), nil, nil
    if q.state == "t" and rent > now then return "think" end
    local low, high = terms(self, id, r, lease)
    answer = judge(r, q, low, high, now, rent)
    if answer ~= "accept" then
        for _, o in ipairs(q.offers) do
            if o == rent then                           -- asked already: he does not say anything else
                if answer == "counter" then return "counter", q.counter end
                return "refuse"
            end
        end
    end
    q.low, q.high = low, high
    if answer == "accept" and rent <= max(now, low, q.counter) then
        agree(self, id, r, rent, lease)
    elseif not q.thought and rent <= high and hash(r.seed, q.n, 31) % 100 < 35 then
        q.thought, q.state, q.offers[#q.offers + 1] = true, "t", rent
        q.due = r.day + 1 + hash(r.seed, q.n, 32) % 3
        answer, text = "think", say(r, "think", q.o, rent, "read")
    elseif answer == "accept" then
        agree(self, id, r, rent, lease)
    else
        q.offers[#q.offers + 1] = rent
        if answer == "refuse" then
            feel(r, { trust = -5, respect = -4 })
            anger(self, r, 4, 0, "m", Tenants.CALM)
        else
            feel(r, { trust = -1 })
        end
        if #q.offers >= Tenants.ROUNDS then
            answer, text = "drop", drop(self, id, r, "read")
        elseif answer == "refuse" then
            text = say(r, "toomuch", q.o, rent, "read")
        else
            q.counter, q.state = counter_of(q, low, high, now), "c"
            text = say(r, "counter", q.o, q.counter, "read")
        end
    end
    local figure = answer == "counter" and q.counter or nil
    local ok, code = commit(self, id, r, before)
    if not ok then return false, code end
    self.log("VCL|TENANT|OFFER|" .. id .. "|" .. now .. ">" .. rent .. "|" .. answer .. (figure and ("|" .. figure) or ""))
    return answer, figure, text
end

-- He has thought about it.
local function answered(self, id, r, lease)
    local q = r.q
    local rent = q.offers[#q.offers]
    if judge(r, q, q.low, q.high, lease.rent, rent) == "accept" then
        agree(self, id, r, rent, lease)
        say(r, "yes", q.o, rent)
    elseif #q.offers >= Tenants.ROUNDS then
        drop(self, id, r)
    else
        local most = counter_of(q, q.low, q.high, lease.rent)
        q.due = r.day + patience_of(self, 8 + r.patience / 10)
        if limit_of(q, q.low, q.high) > lease.rent then
            q.counter, q.state = most, "c"
            say(r, "counter", q.o, most)
        else
            q.state = "o"
            say(r, "toomuch", q.o, rent)
        end
    end
end

function Tenants:take_counter(id)
    local r, lease = look(self, id)
    if not r then return false, "not_ready" end
    if not r.q or r.q.state ~= "c" or r.q.counter < 1 then return false, "none" end
    local before = snapshot(r)
    agree(self, id, r, r.q.counter, lease)
    return commit(self, id, r, before)
end

-- The owner says no. Honest, so it costs little: never enough to go further than a complaint.
function Tenants:refuse(id)
    local r = look(self, id)
    if not r then return false, "not_ready" end
    if not r.q or not STATE[r.q.state] then return false, r.q and "agreed" or "none" end
    local before, o, imp = snapshot(r), r.q.o, r.q.imp
    feel(r, { trust = -imp, patience = -3 })
    anger(self, r, 2 + 2 * imp, 0, "n", Tenants.CALM)
    close(self, r)
    local text = say(r, "refused", o, 0, "read")
    local ok, code = commit(self, id, r, before)
    if not ok then return false, code end
    self.rentals:adjust(id, { sat = -2 * imp })
    return true, text
end

function Tenants:postpone(id)
    local r = look(self, id)
    if not r then return false, "not_ready" end
    local q = r.q
    if not q or not STATE[q.state] then return false, "none" end
    if q.state == "t" then return false, "thinking" end
    if q.posts >= 2 then return false, "too_often" end
    local before = snapshot(r)
    q.posts, q.due = q.posts + 1, max(q.due, r.day) + patience_of(self, 10)
    if q.state == "o" then q.state = "p" end
    feel(r, { patience = -4 * q.posts })
    local text = say(r, "later", q.o, 0, "read")
    local ok, code = commit(self, id, r, before)
    if not ok then return false, code end
    return true, text
end

function Tenants:wish(id)
    local r, lease = look(self, id)
    if not r or not r.q or not STATE[r.q.state] then return nil end
    local q = r.q
    local w = describe(r, q)
    local low = terms(self, id, r, lease)
    w.text = Talk.wish(q.o, r.person, hash(r.seed, q.day, string.byte("w") + q.o * 128))
    w.state, w.fair, w.left = STATE[q.state], low, max(0, q.due - r.day)
    w.offer, w.counter = q.offers[#q.offers], q.counter > 0 and q.counter or nil
    w.rounds, w.gain_rent = Tenants.ROUNDS - #q.offers, q.gain
    return w
end

function Tenants:agreed(id)
    local r = look(self, id)
    if not r or not r.q or r.q.state ~= "a" and r.q.state ~= "w" then return nil end
    local a = describe(r, r.q)
    a.rent, a.promised_days, a.left = r.q.rent, r.q.days, max(0, r.q.due - r.day)
    a.state = r.q.state == "w" and "working" or "agreed"
    return a
end

-- Optional: the works have begun. He may still complain that they are late, but no longer gives up the agreement.
function Tenants:work_started(id, uid)
    local r = look(self, id)
    if not r or not r.q or uid_of(r, r.q.n) ~= uid then return false, "none" end
    if r.q.state == "a" then
        r.q.state = "w"
        keep(self, id, r, true)
    end
    return r.q.state == "w"
end

-- Nobody works there any more (the builders were sent away, the paint was given up): what was agreed still stands, and is
-- waited for as before.
function Tenants:work_stopped(id, uid)
    local r = look(self, id)
    if not r or not r.q or r.q.state ~= "w" or uid_of(r, r.q.n) ~= uid then return false, "none" end
    r.q.state = "a"
    keep(self, id, r, true)
    self.log("VCL|TENANT|WORK_STOPPED|" .. id)
    return true
end

-- The owner takes his word back.
local function call_off(self, id, r, how)
    local o = r.q.o
    local lease = self.rentals:lease(id)
    if lease and r.q.rent > lease.rent then r.raises = max(0, r.raises - 1) end         -- that raise never came
    feel(r, { trust = -10, respect = -6 })
    anger(self, r, 10, 8, "p")
    self.rentals:adjust(id, { sat = -6 })
    close(self, r)
    return say(r, "calloff", o, 0, how)
end
function Tenants:cancel(id)
    local r = look(self, id)
    if not r then return false, "not_ready" end
    if not r.q or r.q.state ~= "a" and r.q.state ~= "w" then return false, "none" end
    local before = snapshot(r)
    local text = call_off(self, id, r, "read")
    local ok, code = commit(self, id, r, before)
    if not ok then return false, code end
    return true, text
end

local settle

-- The works are done: first the rent, asked of vcl_rentals until it is saved, then the wish is closed. "f" is in the save
-- before the rent changes, so a game cut in between finishes the same thing, once.
local function finish(self, id, r, lease)
    local q = r.q
    local was = lease.rent
    if self.store.dirty and not self.store:flush() then return false, "save_failed" end      -- "f" first
    if q.rent ~= was then
        local ok, code = self.rentals:set_rent(id, q.rent, "works " .. uid_of(r, q.n))
        if not ok then return false, code end
    end
    local o, gift = q.o, q.rent <= q.counter
    if gift then
        feel(r, { trust = 10, respect = 6, anger = -14, patience = 12 })
    else
        feel(r, { trust = 5, respect = 4, anger = -8, patience = 8 })
    end
    r.grave = pct(r.grave - 6)
    self.rentals:adjust(id, { sat = 5 + 3 * q.imp + (gift and 4 or 0) })
    local rent = q.rent
    close(self, r)
    r.market = nil
    say(r, gift and "gift" or "done", o, rent)
    if r.con and (r.con.step == "promise" or r.con.why == "p" or r.con.why == "w") and r.con.step ~= "paying" and r.con.step ~= "renting" then
        settle(r)
    end
    self.log("VCL|TENANT|DONE|" .. id .. "|rent=" .. rent)
    keep(self, id, r, true)
    return true
end

-- how: "self" or "contractor". A wish that was not discussed yet is a gift: the rent stays what it is.
function Tenants:work_done(id, uid, how)
    local r, lease = look(self, id)
    if not r then return false, "not_ready" end
    local q = r.q
    if not q or uid_of(r, q.n) ~= uid or q.state == "f" then return false, "none" end
    if STATE[q.state] then q.rent = lease.rent end
    -- Kept to tell a gift from a raise once the rent has changed.
    q.state, q.counter = "f", lease.rent
    self.log("VCL|TENANT|WORKS|" .. id .. "|" .. tostring(how))
    keep(self, id, r, true)
    finish(self, id, r, lease)                          -- not now (a purchase under way, a full disk): asked again by tick
    return true
end

-- CONFLICTS -----------------------------------------------------------------------------------------------------------
settle = function(r)
    feel(r, { trust = 3, patience = 20 })
    r.anger, r.grave = min(r.anger, 15), floor(r.grave / 4)
    r.con = nil
    hush(r, "level1 warn2 warn3 warn4")
end

-- May this level begin? The fourth one is for the very few.
local function reached(self, r, level)
    local need = Tenants.LADDER[level]
    if not need or level > (self.rules:value("conflict") or 0) then return false end
    if level == 4 and not (r.person.linked or r.person.temper >= 90) then return false end
    return r.anger >= need[1] and r.grave >= need[2]
end

-- An unhappy tenant does not simply leave in the middle of a quarrel, nor while works he asked for are under way.
function Tenants:may_leave(id)
    local r = self.gen == self.core.gen and self.homes[id] or nil
    if not r then return true end
    local c = r.con
    if c and (reached(self, r, r.level + 1) or c.step == "warn" or c.level >= 2 and c.step ~= "after") then return false end
    return not (r.q and (r.q.state == "w" or r.q.state == "f"))
end

local function enter(self, id, r, level, step)
    r.con = { n = next_n(r), level = level, step = step, why = r.why, day = r.day, used = "", arg = 0 }
    r.level, r.level_day = level, r.day
    self.log("VCL|TENANT|CONFLICT|" .. id .. "|level=" .. level .. "|" .. r.why .. "|anger=" .. r.anger)
    if level == 3 then
        if self.on_damage then call(self, self.on_damage, id, 12, uid_of(r, r.con.n)) else self.rentals:adjust(id, { cond = -12 }) end
    end
end

local function conflict_day(self, id, r)
    local most, c = self.rules:value("conflict") or 0, r.con
    if c and c.level > most then                        -- the player wants no such thing any more
        r.con, r.anger = nil, min(r.anger, 30)
        return
    end
    if not c then
        if r.level == 0 then
            if reached(self, r, 1) then
                enter(self, id, r, 1, "talk")
                say(r, "level1", WHY[r.why])
            end
        elseif reached(self, r, r.level + 1) and r.day - r.level_day >= Tenants.APART - Tenants.NOTICE then
            -- It starts again where it had stopped: each level happens once.
            r.con = { n = next_n(r), level = r.level, step = "after", why = r.why, day = r.day, used = "", arg = 0 }
        end
        c = r.con
        if not c then return end
    end
    if c.step == "paying" or c.step == "renting" then return end
    if c.step == "promise" then
        if r.day < c.arg then return end
        feel(r, { trust = -10, respect = -5 })
        anger(self, r, 12, 10, c.why)
        c.step, c.day = "after", r.day
    elseif c.step == "scene" then
        if r.day - c.day >= Tenants.SCENE then self:scene_done(id, uid_of(r, c.n), "gone") end
        return
    end
    local following = r.level + 1
    if c.step == "warn" then
        if not reached(self, r, following) then
            c.step, c.day = "after", r.day
        elseif r.day - c.day >= Tenants.NOTICE and r.day - r.level_day >= Tenants.APART then
            enter(self, id, r, following, "scene")
        end
    elseif reached(self, r, following) then
        if r.day - r.level_day >= Tenants.APART - Tenants.NOTICE then
            c.step, c.day, c.used = "warn", r.day, ""
            say(r, "warn" .. following, WHY[c.why])
        end
    elseif r.anger < 25 then
        r.con = nil
        hush(r, "level1 warn2 warn3 warn4")
    elseif c.level >= 3 and r.day - c.day >= Tenants.APART then
        r.con, r.anger = nil, min(r.anger, 30)          -- he went as far as he goes
    end
end

function Tenants:conflict(id)
    local r, lease = look(self, id)
    local c = r and r.con
    if not c then return nil end
    local ways = {}
    local function way(name, letter) if not list_has(c.used, letter) then ways[#ways + 1] = name end end
    if c.step ~= "paying" and c.step ~= "renting" then
        way("talk", "t")
        way("pay", "$")
        local pending = r.unfixed and c.why == "r" or r.q ~= nil and (r.q.state == "a" or r.q.state == "w") and c.why == "p"
        if pending and c.step ~= "promise" then way("fix", "f") end
        if lease.rent >= 10 then way("rent", "l") end
        ways[#ways + 1] = "evict"
    end
    return { uid = uid_of(r, c.n), level = c.level, step = c.step, reason = Talk.WHY[c.why][2], ways = ways,
        price = self.rules:bill(max(50, floor(lease.rent * (0.15 + 0.15 * c.level)))) }
end

-- The player tries to calm him. Returns true and a text, or false and a code.
function Tenants:calm(id, way)
    local r, lease = look(self, id)
    if not r then return false, "not_ready" end
    local seen, c = self:conflict(id), r.con
    if not seen then return false, "none" end
    local offered = false
    for _, w in ipairs(seen.ways) do offered = offered or w == way end
    if not offered then return false, "not_possible" end
    local before, text = snapshot(r), nil
    if way == "talk" then
        c.used = c.used .. "t"
        local heard = 0.4 * r.trust + 0.4 * r.respect + 0.2 * r.person.patience - 12 * (c.level - 1) >= 24 + hash(r.seed, c.n, 41) % 22
        feel(r, { anger = heard and -18 or -4, respect = heard and 2 or 0 })
        if heard and r.anger < Tenants.LADDER[1][1] then
            settle(r)
            text = Talk.calm("settled")
        else
            if heard and (c.step == "scene" or c.step == "warn") then c.step, c.day = "after", r.day end
            text = Talk.calm(heard and "better" or "deaf")
        end
    elseif way == "fix" then
        local days = patience_of(self, 8)
        c.used, c.step, c.day, c.arg = c.used .. "f", "promise", r.day, r.day + days
        text = Talk.calm("promise", days)
    elseif way == "rent" then
        c.step, c.arg = "renting", max(1, floor(lease.rent * 0.9))
        -- Works offered at the rent of the day stay offered at the new one.
        if r.q and r.q.state == "a" or r.q and r.q.state == "w" then
            if r.q.rent <= lease.rent then r.q.rent = c.arg end
        end
        local ok, code = commit(self, id, r, before)
        if not ok then return false, code end
        self:_resume(id, r, true)                       -- the new rent, now or as soon as vcl_rentals can
        return true, Talk.calm("rent")
    elseif way == "pay" then
        local step, arg = c.step, c.arg
        c.step, c.arg, c.ticket, c.was = "paying", STEP[step], seen.price > 0 and self.pay:ticket() or nil, arg
        local ok, code = commit(self, id, r, before)    -- the save knows of it before the bank does
        if not ok then return false, code end
        ok, code = self.pay:take("calm", id, seen.price, tostring(seen.uid), c.ticket)
        if not ok then
            c.step, c.arg, c.ticket, c.was = step, arg, nil, nil
            keep(self, id, r, true)
            return false, code
        end
        settle(r)
        say(r, "settled", 0, 0, "quiet")
        keep(self, id, r, true)
        self.log("VCL|TENANT|CALM|" .. id .. "|pay|" .. seen.price)
        return true, Talk.calm("paid")
    else
        local ok, code = self.rentals:stop(id, "evicted")
        if not ok then return false, code end
        if self.homes[id] then self:on_stop(id, "evicted") end
        return true, Talk.calm("evict")
    end
    local ok, code = commit(self, id, r, before)
    if not ok then return false, code end
    self.log("VCL|TENANT|CALM|" .. id .. "|" .. way)
    return true, text
end

-- A settlement the game was stopped in the middle of. sure: called in the same breath, nothing was stopped.
function Tenants:_resume(id, r, sure)
    local c = r.con
    if c.step == "renting" then
        if not self.rentals:set_rent(id, c.arg, "conflict") then return end
    else
        local taken = nil
        for i, b in ipairs(self.bills) do
            if b.id == id and b.uid == uid_of(r, c.n) then
                taken = b.taken == true
                table.remove(self.bills, i)
                break
            end
        end
        if taken == nil then
            if self.pay.gen ~= self.core.gen then return end
            local wait = self.pay:to_verify()
            if wait and wait.kind == "calm" and wait.id == id then return end
            -- No bill is left: paid to the end, or cut before the bill was written. Without a ticket (an older version,
            -- or nothing to pay) it was taken for paid.
            taken = c.ticket == nil or self.pay:was_taken(c.ticket)
        end
        if not taken then
            c.step, c.arg = STEPS[c.arg] or "after", c.was or 0
            if c.step == "paying" or c.step == "renting" then c.step = "after" end
            if c.step ~= "promise" then c.day = r.day end
            c.ticket, c.was = nil, nil
            keep(self, id, r, true)
            return
        end
    end
    settle(r)
    say(r, "settled", 0, 0, "quiet")
    keep(self, id, r, true)
    if not sure then self.log("VCL|TENANT|CALM|" .. id .. "|resumed") end
end

-- A physical scene is due, or nil. Which one depends on his temper, his state and the level, never on his job.
function Tenants:scene(id)
    local r = look(self, id)
    local c = r and r.con
    if not c or c.step ~= "scene" or c.level < 2 or c.level > (self.rules:value("conflict") or 0) then return nil end
    local n, kind = hash(r.seed, c.n, 51), "ambush"
    if c.level == 2 then
        local heat = r.person.temper + n % 40
        kind = heat < 60 and "wait" or heat < 95 and "insult" or "fight"
    elseif c.level == 3 then
        kind = n % 2 == 0 and "gang" or "follow"
    end
    return { uid = uid_of(r, c.n), level = c.level, kind = kind }
end

local OUTCOME = { talked = { anger = -30, respect = 4 }, paid = { anger = -45 }, fled = { anger = -8, respect = -4 },
    won = { anger = -20, respect = 3 }, lost = { anger = -35 }, gone = { anger = -12 }, failed = {} }

-- How it ended. Told once: a second answer, or one about an older scene, changes nothing.
function Tenants:scene_done(id, uid, outcome)
    local r = look(self, id)
    local c = r and r.con
    if not c or c.step ~= "scene" or uid_of(r, c.n) ~= uid then return false, "none" end
    feel(r, OUTCOME[outcome] or {})
    c.step, c.day = "after", r.day
    self.log("VCL|TENANT|SCENE|" .. id .. "|level=" .. c.level .. "|" .. tostring(outcome))
    if c.level == 4 then
        r.con, r.anger, r.grave = nil, min(r.anger, 20), 0
    elseif outcome == "paid" or outcome == "talked" and r.anger < Tenants.LADDER[2][1] then
        settle(r)
    end
    keep(self, id, r, true)
    return true
end

-- WHAT THE PLAYER DOES ------------------------------------------------------------------------------------------------
function Tenants:event(id, what, data)
    local r, lease = look(self, id)
    if not r then return false, "not_ready" end
    local d = type(data) == "table" and data or {}
    local sev = max(1, min(3, whole(d.sev or 1)))
    if what == "fixed" then
        local quick = (tonumber(d.days) or 0) <= 6 - sev
        local own = d.how == "self" and 2 or 0
        feel(r, quick and { trust = 2 + sev, respect = 2 + own, anger = -4 - 3 * sev, patience = 6, grave = -10 * sev }
            or { trust = 1, respect = own, anger = -2 - sev, patience = 2, grave = -6 * sev })
        r.unfixed = false
        say(r, quick and "fixed" or "fixedlate", 0, 0, "quiet")
        local c = r.con
        if c and c.why == "r" and (c.step == "promise" or c.level == 1 and c.step == "talk") then settle(r) end
    elseif what == "ignored" then
        feel(r, { trust = -4 * sev, respect = -3 * sev, patience = -8 * sev })
        anger(self, r, 12 * sev, 10 * sev, "r")
        r.unfixed = true
    elseif what == "nuisance" then
        feel(r, { trust = -2, respect = -4, patience = -6 })
        anger(self, r, 7, 5, "u")
    elseif what == "hurt" then                          -- by the player's own hand, outside a scene
        feel(r, { trust = -35, respect = -25, patience = -30 })
        anger(self, r, d.dead and 60 or 35, d.dead and 50 or 30, "u")
        self.rentals:adjust(id, { sat = -30 })
    elseif what == "visit" then
        -- One now and then is polite; every other day is not.
        local since = r.parts.v and r.day - r.parts.v or 99
        r.parts.v = r.day
        if since >= 10 then feel(r, { trust = 1, respect = 1 })
        elseif since >= 1 and since <= 3 then feel(r, { patience = -4 }) end
    elseif what == "gift" then
        local since = r.gifted and r.day - r.gifted or 99
        r.gifted = r.day
        if since >= 10 then feel(r, { trust = 6, respect = 2, anger = -10, patience = 8 }) end
    elseif what == "works_done" then
        feel(r, { trust = 2, respect = 2, anger = -4 })
    elseif what == "works_late" then
        feel(r, { trust = -6, respect = -4, patience = -8 })
        anger(self, r, 9, 9, "p")
        say(r, "late", r.q and r.q.o or 0)
    else
        return false, "unknown"
    end
    self.log("VCL|TENANT|EVENT|" .. id .. "|" .. what .. "|sev=" .. sev .. "|trust=" .. r.trust .. "|anger=" .. r.anger)
    keep(self, id, r)
    return true
end

-- 0..100: how close he is to leaving. Computed, never stored.
local function risk_of(self, id, r, lease)
    local over = lease.rent / max(1, market_of(self, id, r, lease)) - 1
    return pct(max(0, 60 - lease.satisfaction) * 1.1 + r.anger * 0.4 + max(0, 50 - r.trust) * 0.6 + max(0, over) * 60)
end

-- ONE DAY -------------------------------------------------------------------------------------------------------------
local function wish_day(self, id, r, lease)
    local q = r.q
    if not q then
        if r.day >= r.next and r.day >= Tenants.FIRST or r.only then ask(self, id, r, lease) end
        return
    end
    if r.day < q.due then return end
    if q.state == "t" then
        answered(self, id, r, lease)
    elseif STATE[q.state] and q.minded == 0 then
        q.minded, q.due = 1, r.day + patience_of(self, 8 + r.patience / 10)
        feel(r, { trust = -2, patience = -10 })
        anger(self, r, 5, 2, "w")
        say(r, "remind", q.o)
    elseif STATE[q.state] then
        feel(r, { trust = -5, respect = -3, patience = -8 })
        anger(self, r, 8, 3, "w")
        self.rentals:adjust(id, { sat = -4 })
        local o = q.o
        close(self, r)
        say(r, "gaveup", o)
    elseif q.state == "a" or q.state == "w" then
        q.minded, q.due = q.minded + 1, r.day + patience_of(self, 10)
        if q.minded <= 3 then
            self:event(id, "works_late")
        elseif q.state == "a" then
            call_off(self, id, r)
        end
    end
end

-- The rent of a tenant who is really angry may come later; never less of it. Decided by the number of the rent, so that a
-- reload changes nothing.
local function late_day(self, id, r, lease)
    if lease.left > 2 * Tenants.DAY and r.force ~= "late" or lease.defer > 0 or lease.held > 0 or lease.owed > 0 or lease.paused then return end
    if r.force == "late" then                           -- trial mode
        r.force = nil
        if self.rentals:delay(id, 5 * Tenants.DAY) then say(r, "rentlate", 0, 5) end
        return
    end
    local worst = self.rules:value("late") or 0
    if worst <= 0 or r.anger < 35 then return end
    local chance = worst * min(1, (r.anger - 25) / 50) * (1.3 - r.trust / 100)
    if hash(r.seed, lease.seq, 61) % 1000 / 1000 >= chance then return end
    local days = 3 + hash(r.seed, lease.seq, 62) % 8
    if self.rentals:delay(id, days * Tenants.DAY) then say(r, "rentlate", 0, days) end
end

-- Returns true when he has left.
local function month_day(self, id, r, lease)
    if r.anger < 30 then
        feel(r, { trust = r.trust < 75 and 1 or 0, respect = r.respect < 75 and 1 or 0 })
    end
    local risk = r.force == "leave" and 100 or risk_of(self, id, r, lease)
    if risk < 45 then r.warned = false return false end
    if risk < 60 or not self:may_leave(id) then return false end
    if not r.warned then
        r.warned = true
        say(r, "looking")
        return false
    end
    if lease.owed > 0 or lease.unsure > 0 or hash(r.seed, floor(r.day / 30), 71) % 100 >= risk - 15 and r.force ~= "leave" then return false end
    local name = r.person.name
    if not self.rentals:stop(id, "moved out") then return false end
    if self.homes[id] then self:on_stop(id, "moved out") end
    self.fresh = self.fresh + 1
    if self.rules:on("notices") then self.notify(name .. " has moved out of " .. home_name(self, id) .. ".") end
    return true
end

local function one_day(self, id, r, lease, today)
    local every = drift(r, today)
    if every(5) > 0 then r.market = nil end
    if (every(30) > 0 or r.force == "leave") and month_day(self, id, r, lease) then return end
    wish_day(self, id, r, lease)
    if self.homes[id] ~= r then return end
    conflict_day(self, id, r)
    late_day(self, id, r, lease)
    keep(self, id, r)
end

function Tenants:tick(dt)
    if not ready(self) then return end
    if self.gen ~= self.core.gen then reload(self) end
    self.since = self.since + (dt or 0)
    if self.since < 1 then return end
    self.since = 0
    for id in pairs(self.homes) do
        if not self.rentals:rented(id) or not self.core.state.owned[id] then self:on_stop(id, "gone") end
    end
    local looked = 0
    for id in pairs(self.core.state.owned) do           -- let, or no longer for rent: the others go home
        local h = self.rentals.homes[id]
        if self.store:get(id, CAND) ~= nil and not (h and h.state == "seeking" and h.seq == 1) then self.store:set(id, CAND, nil) end
    end
    for id, h in pairs(self.rentals.homes) do
        if looked >= Tenants.PER_TICK then break end
        if h.state == "let" and self.core.state.owned[id] then
            local r = self.homes[id]
            local today = floor(h.age / Tenants.DAY)
            if not r then
                looked = looked + 1
                adopt(self, id, self.rentals:lease(id))
            else
                if r.q and r.q.state == "f" then finish(self, id, r, self.rentals:lease(id)) end
                if r.con and (r.con.step == "paying" or r.con.step == "renting") then self:_resume(id, r) end
                if today > r.day then
                    looked = looked + 1
                    one_day(self, id, r, self.rentals:lease(id), today)
                end
            end
        end
    end
end

-- FOR THE PAGES -------------------------------------------------------------------------------------------------------
function Tenants:get(id)
    local r, lease = look(self, id)
    if not r then return nil end
    local p = r.person
    local past, unread = {}, 0
    for i = #r.hist, 1, -1 do
        local h = r.hist[i]
        local ago = max(0, r.day - h.day)
        past[#past + 1] = { label = Talk.EVENTS[Talk.BY_LETTER[h.letter]].label, day = h.day,
            value = ago == 0 and "today" or ago == 1 and "yesterday" or ago .. " days ago" }
        if h.unread then unread = unread + 1 end
    end
    return { id = id, home = home_name(self, id), name = p.name, first = p.first, sex = p.sex, age = p.age, job = p.job,
        income = p.income, budget = p.budget, household = p.household, profile = p.profile, look = p.look, person = p,
        trust = r.trust, respect = r.respect, anger = r.anger, patience = r.patience, satisfaction = lease.satisfaction,
        condition = lease.condition, risk = risk_of(self, id, r, lease), rent = lease.rent, market = market_of(self, id, r, lease),
        days = r.day, late = lease.held > 0 or lease.defer > 0, conflict = r.con and r.con.level or 0, unread = unread, history = past }
end

function Tenants:list()
    local out = {}
    for id in pairs(self.homes) do out[#out + 1] = self:get(id) end
    table.sort(out, function(a, b) return a.home < b.home or a.home == b.home and a.id < b.id end)
    return out
end

-- Messages not put away yet, the newest first. The wish stays for as long as it waits for an answer. age: seconds of play.
function Tenants:inbox()
    local out = {}
    for id in pairs(self.homes) do
        local r, lease = look(self, id)
        if r then
            local function row(key, event, text, day, sev)
                out[#out + 1] = { key = id .. "#" .. key, id = id, kind = Talk.EVENTS[event].kind, name = r.person.name,
                    home = home_name(self, id), text = text, age = max(0, floor(lease.age - day * Tenants.DAY)),
                    severity = sev or Talk.EVENTS[event].sev, event = event }
            end
            local w = self:wish(id)
            if w then row("w" .. w.uid, "wish", w.text, r.q.day, min(2, w.importance)) end
            for i, h in ipairs(r.hist) do
                if h.unread then row(h.day .. h.letter .. h.o .. "." .. h.num, Talk.BY_LETTER[h.letter], text_of(r, h), h.day) end
            end
        end
    end
    table.sort(out, function(a, b) return a.age < b.age or a.age == b.age and a.key < b.key end)
    return out
end

function Tenants:read(key)
    local id, rest = string.match(type(key) == "string" and key or "", "^(.*)#([^#]+)$")
    local r = id and look(self, id)
    if not r then return false end
    for _, h in ipairs(r.hist) do
        if h.unread and h.day .. h.letter .. h.o .. "." .. h.num == rest then
            h.unread = false
            keep(self, id, r)
            return true
        end
    end
    return false
end

function Tenants:news() return self.fresh end
function Tenants:seen() self.fresh = 0 end

-- How he treats the home, 0..100 (for vcl_upkeep). Nobody there: nil.
function Tenants:care(id)
    local r = self.gen == self.core.gen and self.homes[id] or nil
    return r and r.person.care or nil
end

Tenants.SAY = {
    not_ready = "One moment, then try again.", none = "There is nothing to settle there.", bad_rent = "This rent is not valid.",
    agreed = "You already agreed. Do the work, or cancel it.", thinking = "Your tenant is thinking about your offer.",
    too_often = "You have postponed this twice already.", not_possible = "This is not possible any more.",
    save_failed = "The game could not save. Nothing has changed.", too_large = "The save is full. Nothing has changed.",
    verify_first = "A rent has to be checked first, in the Inbox.", not_let = "Nobody lives there.",
    inside = "Leave the home first, so that they can move in.",
}
function Tenants.say(code) return Tenants.SAY[code] end

return Tenants
