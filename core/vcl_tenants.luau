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

local More = require("vcl_memory").spare("vcl_tenants_more")        -- (seldom asked for: loaded when used)
local People = require("vcl_memory").spare("vcl_tenant_people")
local Talk = require("vcl_memory").spare("vcl_tenant_talk")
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
local STATE = { o = "open", c = "counter", p = "postponed", t = "thinking" }
local STEPS = { "talk", "warn", "scene", "after", "promise", "paying", "renting" }
local STEP = {}
for i, s in ipairs(STEPS) do STEP[s] = i end
local WHY_LIST = { "r", "w", "n", "p", "m", "u" }
local WHY = {}
for i, w in ipairs(WHY_LIST) do WHY[w] = i end

Tenants.person = function(...) return People.person(...) end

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
    self.facts, self.cost, self.on_damage, self.more = opts.facts, opts.cost, opts.on_damage, opts.more
    self.homes, self.gen, self.fresh, self.since, self.last, self.bills = {}, nil, 0, 0, {}, {}
    if self.pay and self.pay.owner then
        self.pay:owner("calm", function(b, taken)
            self.bills[#self.bills + 1] = { gen = self.core.gen, id = b.id, uid = tonumber(b.memo), taken = taken }
        end)
    end
    return self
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

local function read_ten(...) return More.read_ten(...) end

local function read_req(...) return More.read_req(...) end

local function read_con(...) return More.read_con(...) end

local function read_hist(...) return More.read_hist(...) end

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

local function anger(...) return More.anger(...) end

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

local function adopt(...) return More.adopt(...) end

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

function Tenants.keeps(p)
    return p.care >= 72 and "Very tidy" or p.care >= 55 and "Tidy" or p.care >= 40 and "A bit messy" or "Careless"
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

local function describe(...) return More.describe(...) end

local function ask(...) return More.ask(...) end

local function terms(...) return More.terms(...) end

local function answered(...) return More.answered(...) end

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

local function call_off(...) return More.call_off(...) end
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

local function finish(...) return More.finish(...) end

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

local function enter(...) return More.enter(...) end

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

local function month_day(...) return More.month_day(...) end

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

function Tenants:news() return self.fresh end
function Tenants:seen() self.fresh = 0 end

-- How he treats the home, 0..100 (for vcl_upkeep). Nobody there: nil.
function Tenants:care(id)
    local r = self.gen == self.core.gen and self.homes[id] or nil
    return r and r.person.care or nil
end

Tenants.SAY = {
    not_ready = "One moment, then try again.", none = "There is nothing to settle there.", bad_rent = "This rent is not valid. Choose another one.",
    agreed = "You already agreed. Do the work, or cancel it.", thinking = "Your tenant is thinking about your offer.",
    too_often = "You have postponed this twice already. Accept or refuse.", not_possible = "This is not possible any more.",
    save_failed = "The game could not save. Nothing has changed. Try again in a moment.", too_large = "The save is full. Nothing has changed. Sell a home or remove furniture first.",
    verify_first = "A rent has to be checked first, in the Inbox.", not_let = "Nobody lives there.",
    inside = "Leave the home first, so that they can move in.",
}
function Tenants.say(code) return Tenants.SAY[code] end

-- Seldom asked for: in vcl_tenants_more, loaded when they are asked for.
-- (what the functions below share with this module)
Tenants._own = { hash = hash, whole = whole, pct = pct, list_has = list_has, PART = PART, PART_LETTER = PART_LETTER, STATE = STATE, STEPS = STEPS,
    STEP = STEP, WHY = WHY, KEYS = KEYS, decode = decode, snapshot = snapshot, commit = commit, keep = keep, home_name = home_name, uid_of = uid_of,
    next_n = next_n, call = call, say = say, feel = feel, patience_of = patience_of, next_wish = next_wish, hush = hush, close = close,
    market_of = market_of, newcomer = newcomer, drift = drift, erase = erase, look = look, BY = BY, COLOURS = COLOURS, PLAIN = PLAIN, FLOORS = FLOORS,
    LIGHTS = LIGHTS, settle = settle, reached = reached, risk_of = risk_of }
require("vcl_memory").parts(Tenants, "vcl_tenants_more", { "reference", "choose", "turn_down", "odds", "propose", "take_counter", "refuse",
    "postpone", "work_started", "work_stopped", "work_done", "may_leave", "conflict", "calm", "_resume", "scene_done", "event", "read" })

return Tenants
