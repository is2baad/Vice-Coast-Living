-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_tenants that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local Talk = require("vcl_memory").spare("vcl_tenant_talk")
local Tenants = require("vcl_tenants")
local floor, max, min, CAND = math.floor, math.max, math.min, "cand"
local own = require("vcl_tenants")._own
local hash, whole, pct, list_has, PART, PART_LETTER, STATE, STEPS, STEP = own.hash, own.whole, own.pct, own.list_has, own.PART, own.PART_LETTER, own.STATE, own.STEPS, own.STEP
local WHY, KEYS, decode, snapshot, commit, keep, home_name, uid_of, next_n = own.WHY, own.KEYS, own.decode, own.snapshot, own.commit, own.keep, own.home_name, own.uid_of, own.next_n
local call, say, feel, patience_of, next_wish, hush, close, market_of, newcomer = own.call, own.say, own.feel, own.patience_of, own.next_wish, own.hush, own.close, own.market_of, own.newcomer
local drift, erase, look, BY, COLOURS, PLAIN, FLOORS, LIGHTS, settle = own.drift, own.erase, own.look, own.BY, own.COLOURS, own.PLAIN, own.FLOORS, own.LIGHTS, own.settle
local reached, risk_of = own.reached, own.risk_of
local Page = {}

local WORK_DAYS = { paint = 15, floor = 20, light = 12, doors = 15, piece = 12 }
-- TEXTS OF THE SAVE ---------------------------------------------------------------------------------------------------
local function split(text)
    local f = {}
    for part in string.gmatch(type(text) == "string" and text or "", "[^;]+") do f[#f + 1] = part end
    return f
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
Page.read_ten = read_ten
local function read_req(text)
    local f = split(text)
    if f[1] ~= "1" or #f < 18 or not Talk.WISHES[whole(f[3])] or not f[9]:match("^[ocptawf]$") then return nil end
    local q = { n = whole(f[2]), o = whole(f[3]), imp = max(1, min(3, whole(f[4]))), luck = pct(whole(f[5])), gain = whole(f[6]),
        day = whole(f[7]), due = whole(f[8]), state = f[9], low = whole(f[10]), high = whole(f[11]), counter = whole(f[12]), offers = {},
        thought = f[14] == "1", minded = whole(f[15]), posts = whole(f[16]), rent = whole(f[17]), days = whole(f[18]) }
    for v in string.gmatch(f[13], "%d+") do q.offers[#q.offers + 1] = tonumber(v) end
    return q
end
Page.read_req = read_req
local function read_con(text)
    local f = split(text)
    if f[1] ~= "1" or #f < 8 or not STEPS[whole(f[4])] or not Talk.WHY[f[5]] then return nil end
    return { n = whole(f[2]), level = max(1, min(4, whole(f[3]))), step = STEPS[whole(f[4])], why = f[5], day = whole(f[6]),
        used = f[7] ~= "-" and f[7] or "", arg = whole(f[8]), ticket = tonumber(f[9]), was = tonumber(f[10]) }
end
Page.read_con = read_con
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
Page.read_hist = read_hist
local function today_of(lease) return floor(lease.age / Tenants.DAY) end
-- Anger, and what is really held against the owner. cap: never above it from this.
local function anger(self, r, n, grave, why, cap)
    local much = (self.rules:value("mood") or 1) * (0.7 + r.person.temper / 150)
    local to = r.anger + n * much
    if cap then to = max(r.anger, min(cap, to)) end
    if to > r.anger then r.why = why end
    r.anger, r.grave = pct(to), pct(r.grave + (grave or 0) * min(1.4, much))
end
Page.anger = anger
-- Somebody was there before tenants had a life, or his record is lost: the same name, nothing between him and the owner.
local function stranger(self, id, lease)
    local seed = 0
    for i = 1, #id do seed = (seed * 31 + string.byte(id, i)) % 100000 end
    seed = hash(seed, lease.index, 1) % 100000
    self.log("VCL|TENANT|KNOWN|" .. id .. "|" .. lease.index)
    return newcomer(self, id, lease.index, seed, lease.rent, today_of(lease))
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
            if not r and (k.rent == lease.rent or self.more and k.rent + self.more(k.rent) == lease.rent) then
                r = newcomer(self, id, -lease.index, k.seed, lease.rent, today_of(lease))
            end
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
Page.adopt = adopt
-- What the former owners say, and how a person keeps a home: in words, never the figures.
function Page.reference(p)
    return p.temper >= 72 and "Quick to get angry" or p.temper >= 45 and "Says what is wrong" or p.patience >= 55 and "Calm and patient" or "Calm"
end
function Page.choose(self, id, seed)
    for _, c in ipairs(self:candidates(id) or {}) do
        if c.seed == seed then return self.rentals:accept(id, { seed = seed, rent = c.rent }) end
    end
    return false, "none"
end
function Page.turn_down(self, id)
    local ok, code = self.rentals:look_again(id)
    if ok then self.store:set(id, CAND, nil) end
    return ok, code
end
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
Page.candidates = candidates
-- The wish as the other modules see it, without the figures of the negotiation.
local function describe(r, q)
    local w = Talk.WISHES[q.o]
    local out = { uid = uid_of(r, q.n), kind = w.kind, title = w.title, part = PART[w.kind], importance = q.imp }
    if w.kind == "piece" then out.want = w.to
    elseif w.kind == "doors" then out.change = { door = w.to }
    else out.change = { [PART[w.kind]] = w.to } end
    return out
end
Page.describe = describe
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
Page.ask = ask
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
Page.terms = terms
local function limit_of(q, low, high) return low + floor((high - low) * q.luck / 100) end
-- What he says to this figure, whatever was said before: accept, counter or refuse.
local function judge(r, q, low, high, now, rent)
    if rent <= now or rent <= limit_of(q, low, high) then return "accept" end
    if rent > r.person.budget or rent > high + 1.5 * max(low - now, now * 0.04) then return "refuse" end
    return limit_of(q, low, high) > now and "counter" or "refuse"
end
function Page.odds(self, id, rent)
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
Page.agree = agree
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
function Page.propose(self, id, rent)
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
Page.answered = answered
function Page.take_counter(self, id)
    local r, lease = look(self, id)
    if not r then return false, "not_ready" end
    if not r.q or r.q.state ~= "c" or r.q.counter < 1 then return false, "none" end
    local before = snapshot(r)
    agree(self, id, r, r.q.counter, lease)
    return commit(self, id, r, before)
end
-- The owner says no. Honest, so it costs little: never enough to go further than a complaint.
function Page.refuse(self, id)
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
function Page.postpone(self, id)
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
-- Optional: the works have begun. He may still complain that they are late, but no longer gives up the agreement.
function Page.work_started(self, id, uid)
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
function Page.work_stopped(self, id, uid)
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
Page.call_off = call_off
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
Page.finish = finish
-- how: "self" or "contractor". A wish that was not discussed yet is a gift: the rent stays what it is.
function Page.work_done(self, id, uid, how)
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
-- An unhappy tenant does not simply leave in the middle of a quarrel, nor while works he asked for are under way.
function Page.may_leave(self, id)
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
Page.enter = enter
function Page.conflict(self, id)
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
function Page.calm(self, id, way)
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
function Page._resume(self, id, r, sure)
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
local OUTCOME = { talked = { anger = -30, respect = 4 }, paid = { anger = -45 }, fled = { anger = -8, respect = -4 },
    won = { anger = -20, respect = 3 }, lost = { anger = -35 }, gone = { anger = -12 }, failed = {} }
-- How it ended. Told once: a second answer, or one about an older scene, changes nothing.
function Page.scene_done(self, id, uid, outcome)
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
function Page.event(self, id, what, data)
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
Page.month_day = month_day
function Page.read(self, key)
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

return require("vcl_memory").page("vcl_tenants_more", Page)
