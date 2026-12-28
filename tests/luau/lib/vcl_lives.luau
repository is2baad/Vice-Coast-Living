-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- A whole life of an owner, drawn from a number: two homes, tenants, repairs, wishes, rents, quarrels, works, sales, and a
-- game that is closed anywhere, also between two writes. Every module is the real one (vcl_life_world). After each step:
--   money      every dollar the bank moved is in the journal, once ; the balance is what the journal says
--   rents      every rent that fell due was paid, or waits, or was told as lost when the lease ended
--   homes      nothing is left of a home that was sold, nor of a tenant who left
--   texts      what is on the pages is there, readable and not too long ; no message twice
--   storage    every block and every value under its limit
--   a restart  finds the same state
local T = require("vise_test")
local W = require("vcl_life_world")
local Core = require("vcl_core")
local Store = require("vcl_home_store")
local A, B = W.A, W.B

local Lives = {}

function Lives.dice(seed)
    return function(n) seed = (seed * 16807) % 2147483647 return 1 + seed % n end
end

-- Every page, flat: { row, path }.
function Lives.rows(w)
    local out = {}
    local function walk(menu, path, depth)
        for _, r in ipairs(menu.rows) do
            local here = path .. " > " .. tostring(r.label)
            out[#out + 1] = { r, here, depth }
            if r.menu and depth < 6 then walk(r.menu, here, depth + 1) end
        end
    end
    walk(w.menu(), "", 1)
    return out
end

-- JOURNAL -------------------------------------------------------------------------------------------------------------
-- What Core writes in its history, all of it (the history itself only keeps the last ones). It goes back with the disk.
local SIGN = { B = -1, R = -1, S = 1, V = 1, T = 1, E = -1, W = -1, U = 1 }

local function listen(w)
    w.journal, w.opening = {}, w.money + w.spent() - w.credits
    local start = w.start
    function w.start()
        start()
        w.old = {}                              -- the rows of a page belong to the script that made them
        local note = w.core._note
        w.core._note = function(self, kind, id, amount)
            w.journal[#w.journal + 1] = { kind, id, amount }
            return note(self, kind, id, amount)
        end
    end
    local snap = w.snap
    function w.snap()
        local s = snap()
        s.journal, s.logs = table.clone(w.journal), table.clone(w.logs)
        return s
    end
end

-- STATE ---------------------------------------------------------------------------------------------------------------
local function rules_of(w) return tostring(w.core:get_global("rules")) end

-- What must be the same after a restart. Times are left out: the day, the seconds left (they are written now and then).
function Lives.state(w)
    local out, life = { "money " .. w.money, "rules " .. rules_of(w) }, w.life
    for _, id in ipairs({ A, B }) do
        local lease = w.rentals:status(id)
        out[#out + 1] = id .. " own " .. tostring(w.core:owns(id)) .. " walls " .. tostring(w.look_home(id).finish.walls)
        if lease then
            local people = {}
            for i, k in ipairs(life.tenants:candidates(id) or {}) do people[i] = k.person.name .. " " .. k.rent end
            out[#out + 1] = "came " .. tostring(lease.choosing) .. " " .. table.concat(people, ", ")
            out[#out + 1] = table.concat({ "lease", lease.state, tostring(lease.tenant), lease.rent, lease.earned, lease.owed, lease.count, lease.unsure,
                lease.satisfaction, lease.condition, tostring(lease.paused), lease.held }, " ")
        end
        local r = life.tenants.homes[id]
        if r then
            local t = life.tenants.encode(r)
            out[#out + 1] = "ten " .. t.ten .. " / " .. tostring(t.req) .. " / " .. tostring(t.con) .. " / " .. tostring(t.hist)
        end
        local i = life.incidents.open[id]
        if i then out[#out + 1] = table.concat({ "inc", i.uid, i.type, i.state, i.cost, tostring(i.taken), tostring(i.minded), i.text }, " ") end
        local j = w.dev:job(id)
        if j then out[#out + 1] = table.concat({ "dev", j.uid, j.state, j.cost, j.due or 0, j.name }, " ") end
        local h = life.letting:job(id)
        if h then out[#out + 1] = table.concat({ "job", h.mode, h.uid, h.paid, tostring(h.done), tostring(h.waiting) }, " ") end
        local v = life.value:works(id)
        out[#out + 1] = "works " .. v.spent .. " " .. v.counted
    end
    return table.concat(out, "\n")
end

-- CHECKS --------------------------------------------------------------------------------------------------------------
-- What the journal says, and what waits for the player's answer, which is not in it yet: { amount, answer(moved) }.
local function books(w)
    local want, wait, life = w.opening, {}, w.life
    for _, l in ipairs(w.journal) do
        T.truthy(SIGN[l[1]], "a kind of the journal: " .. tostring(l[1]))
        want += SIGN[l[1]] * l[3]
    end
    local function add(n, fn) wait[#wait + 1] = { n, fn } end
    local bill = life.pay:to_verify()
    if bill then add(-bill.amount, function(m) return life.pay:resolve(m) end) end
    for id, i in pairs(life.incidents.open) do if i.state == "unsure" then add(-i.sum, function(m) return life.incidents:resolve(id, m) end) end end
    for id, j in pairs(w.dev.jobs) do
        if j.state == "unsure" then add(-j.cost, function(m) return w.dev:resolve(id, m) end) end
        if j.state == "unsure_back" then add(j.paying, function(m) return w.dev:resolve(id, m) end) end
    end
    for id, h in pairs(w.rentals.homes) do if h.unsure > 0 then add(h.unsure, function(m) return w.rentals:resolve(id, m) end) end end
    -- Which of them really moved: BuckMe shows it.
    for mask = 0, 2 ^ #wait - 1 do
        local sum, moved = want, {}
        for i, p in ipairs(wait) do
            moved[i] = math.floor(mask / 2 ^ (i - 1)) % 2 == 1
            if moved[i] then sum += p[1] end
        end
        if sum == w.money then return want, wait, moved end
    end
    return want, wait, nil
end

local function money(w, what)
    local want, wait, moved = books(w)
    if #wait == 0 then T.equal(w.money, want, "the balance is what the journal says, " .. what) end
    T.truthy(moved, "the balance is what the journal says but for what waits for an answer, " .. what)
    T.truthy(w.money >= 0)
    -- The totals of the game.
    local t, income, spent, out = w.rentals:totals(), 0, 0, 0
    for _, l in ipairs(w.journal) do
        if l[1] == "T" then income += l[3] elseif l[1] == "E" then spent += l[3] elseif l[1] == "W" then out += l[3] elseif l[1] == "U" then out -= l[3] end
    end
    T.equal(t.income, income, "the income of the game, " .. what)
    local works = 0
    for _, j in pairs(w.dev.jobs) do if j.state == "active" or j.state == "ready" then works += j.cost elseif j.state == "refund" then works += j.due end end
    works += tonumber(w.core:get_global("devowed")) or 0
    local waits = false
    for _, j in pairs(w.dev.jobs) do waits = waits or j.state == "unsure" or j.state == "unsure_back" end
    if not waits then T.equal(t.expenses, spent + out - works, "the expenses of the game, " .. what) end
end

local function rents(w, what)
    local due, paid, lost = 0, 0, 0
    for _, l in ipairs(w.logs) do
        local n = l:match("^VCL|RENT|DUE|[^|]*|(%d+)")
        if n then due += tonumber(n) end
        n = l:match("^VCL|RENT|STOP|.*|lost=(%d+)")
        if n then lost += tonumber(n) end
    end
    for _, l in ipairs(w.journal) do if l[1] == "T" then paid += l[3] end end
    local wait = 0
    for _, h in pairs(w.rentals.homes) do wait += h.owed + h.unsure + h.paying end
    if w.forgot then                            -- closed while the disk refused: that rent will fall due again
        w.due_again, w.forgot = due - paid - lost - wait, nil
        T.truthy(w.due_again >= 0, what)
    end
    T.equal(paid + lost + wait, due - (w.due_again or 0), "every rent due is paid, waits or was told as lost, " .. what)
end

local function homes(w, what)
    local core, life = w.core, w.life
    for _, id in ipairs({ A, B }) do
        local own, let = core:owns(id), w.rentals:rented(id)
        if not own then
            T.equal(core.state.data[id], nil, "data of a home sold, " .. what)
            T.equal(life.store.data[id], nil, "something kept of a home sold, " .. what)
            T.equal(life.letting:job(id), nil, "a job on a home sold, " .. what)
            T.equal(life.tenants:get(id), nil, "a tenant in a home sold, " .. what)
            T.equal(life.incidents.open[id], nil, "something broken in a home sold, " .. what)
            T.equal(w.dev:job(id), nil, "builders in a home sold, " .. what)
        end
        if not let then
            T.equal(life.tenants:agreed(id), nil, "an agreement with nobody, " .. what)
            T.equal(life.tenants:scene(id), nil, "a scene with nobody, " .. what)
            local i = life.incidents.open[id]
            T.truthy(not i or own and i.state == "unsure", "a problem nobody reports, " .. what)
        end
        local h = w.rentals.homes[id]
        T.equal(life.tenants:candidates(id) ~= nil, own and h ~= nil and h.state == "seeking" and h.seq == 1, "people wait for an answer, or not, " .. what)
        if own and let then
            local lease = w.rentals:lease(id)
            if lease.paused then T.truthy(life.incidents.open[id] ~= nil, "a rent on hold for nothing, " .. what) end
            if core:pass(id) == "works" then T.truthy(life.letting:job(id) ~= nil, "works allowed without works, " .. what) end
        end
    end
    -- Who lives there is who was chosen, and pays what was agreed: vcl_choice says so ; here, that nobody is there twice.
    local seen = {}
    for _, m in ipairs(life.tenants:inbox()) do
        T.truthy(not seen[m.key], "the same message twice: " .. m.key .. ", " .. what)
        seen[m.key] = true
        T.truthy(core:owns(m.id), what)
    end
    local numbers = {}
    for _, l in ipairs(w.logs) do
        local n = l:match("^VCL|INC|NEW|[^|]*#(%d+)|")
        if n then
            T.truthy(not numbers[n], "an incident twice: " .. n .. ", " .. what)
            numbers[n] = true
        end
    end
end

Lives.LABEL, Lives.VALUE = 80, 230
local function texts(w, what, list)
    local function good(s, most, where)
        T.truthy(type(s) == "string" and s ~= "", "a text is missing: " .. where .. ", " .. what)
        T.truthy(#s <= most, "too long (" .. #s .. "): " .. where .. ": " .. s)
        T.equal(s:find("[^\32-\126\n]"), nil, "plain letters only: " .. s)
        T.equal(s:find("[{}]"), nil, "a text not filled in: " .. s)
        T.equal(s:find("%f[%w]nil%f[%W]"), nil, "nothing where there should be something: " .. s)
    end
    for _, r in ipairs(list) do
        good(tostring(r[1].label), Lives.LABEL, r[2])
        if r[1].kind == "info" then good(tostring(r[1].value), Lives.VALUE, r[2]) end
    end
    for i = (w.read or 0) + 1, #w.notes do good(w.notes[i], 150, "a message on the screen") end
    w.read = #w.notes
end

local function storage(w, what)
    T.truthy(#(w.text or "") <= 4096, "the main block, " .. what)
    for k, t in pairs(w.blocks) do T.truthy(#t <= 4096, k .. ", " .. what) end
    for id, d in pairs(w.core.state.data) do for k, v in pairs(d) do T.truthy(#v <= Core.DATA_VALUE, id .. "." .. k .. ", " .. what) end end
    for k, v in pairs(w.core.state.global or {}) do T.truthy(#v <= Core.GLOBAL_VALUE, k .. ", " .. what) end
    for id, d in pairs(w.life.store.data) do for k, v in pairs(d) do T.truthy(#v <= Store.VALUE, id .. "." .. k .. ", " .. what) end end
    T.equal(w.logged("VCL|STORE|FULL"), nil, what)
end

-- PLAY ----------------------------------------------------------------------------------------------------------------
-- o.homes ; o.restarts: a restart is compared after every step ; o.cuts: one step in so many is cut between two writes.
-- Returns the world and what was seen on the way: { [log word] = times }.
function Lives.play(seed, steps, o)
    o = o or {}
    local w = W.world({ money = o.money or 3000000, visitors = true })
    local roll = Lives.dice(seed)
    listen(w)
    w.start()
    w.run(1)
    -- A home seldom goes through more than one step of this list in a day of play: fifteen steps, a month.
    for _, m in ipairs({ W.BASIN, W.SOFA }) do w.thing(A, m, -2, 5) w.thing(B, m, -2, 3) end
    w.buy(A)
    w.buy(B)
    w.let(A)
    w.let(B)
    local done = {}
    local function other() return roll(2) == 1 and A or B end
    local acts = {}
    local function act(times, name, fn) for _ = 1, times do acts[#acts + 1] = { name, fn } end end
    act(11, "a row", function()
        local list, mine = {}, {}
        for _, r in ipairs(Lives.rows(w)) do
            if r[1].fn and r[1].kind == "action" then list[#list + 1] = { r[1].fn, r[2] } end
            if r[1].kind == "toggle" and r[3] > 1 then list[#list + 1] = { function() r[1].fn(not r[1].value) end, r[2] } end
        end
        T.wait(0)
        for i = #list, 1, -1 do if list[i][2]:find("BuckMe", 1, true) then table.remove(list, i) end end      -- see "the answer"
        for _, r in ipairs(list) do
            if r[2]:find("^ > Tenants") or r[2]:find("^ > Renov") or r[2]:find("^ > Mainten") or r[2]:find("^ > Inbox") then mine[#mine + 1] = r end
        end
        if #mine > 0 and roll(5) > 1 then list = mine end
        local r = list[roll(#list)]
        if r[2]:find("Sell", 1, true) then local _, wait = books(w) if #wait > 0 then return "not sold" end end
        -- The rules are changed now and then only, or every life would be played in all of them.
        if (r[2]:find("^ > Settings") or r[2]:find("Difficulty", 1, true)) and roll(6) > 1 then r = list[roll(#list)] end
        if roll(4) == 1 then w.old[roll(6)] = r end
        r[1]()
        return r[2]
    end)
    act(1, "an old row", function()
        local r = w.old[roll(6)]
        if r then r[1]() return "an old row: " .. r[2] end
    end)
    act(4, "waiting", function() w.run(40 * roll(12), 2) end)
    act(1, "a long wait", function() w.run(1200, 4) end)
    act(2, "an offer", function()
        local id = other()
        if w.core:owns(id) and not w.rentals:rented(id) then
            w.offer(id)
            w.run(600, 2, function() local l = w.rentals:status(id) return l and (l.choosing or l.state == "let") end)
            local list = w.life.tenants:candidates(id)
            if list and roll(3) == 1 then w.life.tenants:choose(id, list[roll(#list)].seed) elseif roll(2) == 1 then w.run(330, 2) end
        end
    end)
    act(1, "a purchase", function()
        local id = other()
        if not w.core:owns(id) then w.core:buy(id) end
    end)
    act(2, "trouble", function()
        w.life.incidents.next_in = 1
        w.run(20, 2)
    end)
    act(2, "a day of wishes", function()
        for _, r in pairs(w.life.tenants.homes) do r.next = 0 end
        w.run(162, 2)                           -- a lease found again may be up to three days behind its tenant
    end)
    act(2, "work by hand", function()
        local id = other()
        w.life.where = function() return id end
        w.run(1.5, 0.5)
        local list = w.life.hand.list or {}
        if #list > 0 then
            local t = list[roll(#list)]
            if t.begin() == true and roll(4) > 1 then t.finish() end
        end
        w.run(1.5, 0.5)
        w.life.where = nil
        return "work by hand: " .. #list
    end)
    act(1, "painting to the end", function()
        local id = other()
        if w.life.paint:job(id) then for _, s in ipairs(w.life.paint:plan(id)) do w.life.paint:done(id, s.n) end end
        w.run(2, 0.5)
    end)
    act(1, "a piece brought in", function() w.thing(other(), ({ W.BASIN, W.SOFA, "prop_am_bed_double_01a" })[roll(3)], -2, 3) w.run(2, 0.5) end)
    act(1, "a bad mood", function()
        local r = w.life.tenants.homes[other()]
        if r then r.anger, r.grave, r.why = math.min(100, r.anger + 40), math.min(100, r.grave + 40), "r" end
        w.run(162, 2)
    end)
    act(1, "the end of a scene", function()
        local id = other()
        local s = w.life.tenants:scene(id)
        if s then w.life.tenants:scene_done(id, s.uid, ({ "talked", "paid", "fled", "won", "lost", "gone" })[roll(6)]) end
    end)
    act(1, "the bank is slow", function()
        w.bank_says = -1
        w.run(40 * roll(8), 2)
        w.bank_says = nil
    end)
    act(1, "the disk refuses for a while", function()
        local n = roll(3)
        w.refuse = function(what) return n == 1 or n == 2 and what == "core" or n == 3 and what ~= "core" end
        w.run(20 * roll(4), 1)
        w.refuse = function() return false end
        w.run(60, 1)
    end)

    act(2, "the answer", function()
        local _, wait, moved = books(w)
        for i, p in ipairs(wait) do p[2](moved[i]) end
        return "the answer to " .. #wait
    end)
    act(1, "a sale", function()                 -- a bill that is not answered for is forgotten with the home: answered first
        local _, wait, moved = books(w)
        for i, p in ipairs(wait) do p[2](moved[i]) end
        w.core:sell(other())
    end)

    for step = 1, steps do
        w.dice = roll(100) / 100 - 0.005
        w.no = roll(8) == 1                     -- he says no to the question
        local a, name = acts[roll(#acts)], nil
        local cut = roll(o.cuts or 6) == 1 and roll(8) or nil
        if cut then
            local n, at = 0, nil
            w.tap = function(what)
                n += 1
                if n == cut then at = w.snap() at.after = what end
            end
            name = a[2]() or a[1]
            w.tap = function() end
            if at then
                w.forgot = name:find("disk refuses", 1, true) ~= nil
                name = name .. " (cut after its write " .. cut .. ", " .. at.after .. ")"
                w.rewind(at)
            else
                w.forgot = name:find("disk refuses", 1, true) ~= nil
                name = name .. " (then closed)"
                w.start()
            end
            w.bank_says, w.life.where = nil, nil
            w.refuse = function() return false end
            w.run(2)
        else
            name = a[2]() or a[1]
        end
        done[#done + 1] = name
        w.run(roll(3) * 0.5, 0.25)
        T.wait(0)
        local what = "after " .. step .. ": " .. name .. " (seed " .. seed .. ") | before: " .. table.concat(done, " ; ", math.max(1, #done - 6), #done - 1)
        money(w, what)
        rents(w, what)
        homes(w, what)
        storage(w, what)
        T.wait(0)
        if step % 4 == 0 then texts(w, what, Lives.rows(w)) end
        T.wait(0)
        if o.restarts or step % 10 == 0 then
            -- What can wait is written every five seconds: written now, so that no day falls between it and the restart.
            for _, h in pairs(w.rentals.homes) do if h.owed > h.held then w.run(30, 1) break end end      -- asked again soon
            for _, j in pairs(w.dev.jobs) do if j.state == "refund" then w.run(30, 1) break end end
            for _ = 1, 3 do w.tick(0) end
            w.life.store:flush()
            if name:find("Settings", 1, true) then w.run(82, 2) for _ = 1, 3 do w.tick(0) end w.life.store:flush() end    -- other rules: from the next day
            w.note = nil                        -- a scene that had begun is over when the game closes (vcl_people)
            local before, lines = Lives.state(w), #w.logs
            w.start()
            for _ = 1, 3 do w.tick(0) end
            local now = Lives.state(w)
            -- The last day is looked at again: a rent may be held back then rather than the day after. Said once all the same.
            local late = false
            for i = lines + 1, #w.logs do late = late or w.logs[i]:find("VCL|RENT|LATE|", 1, true) ~= nil end
            if now ~= before and not late then
                local p, q = string.split(before, "\n"), string.split(now, "\n")
                for i = 1, math.max(#p, #q) do T.equal(q[i], p[i], "the same after a restart, " .. what) end
            end
            w.run(1, 0.5)
        end
    end
    w.faults()
    return w, done
end

return Lives
