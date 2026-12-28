-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL letting: ties the rental life together. What a tenant may wish for in a home, what it costs, how the work gets done
-- (a contractor, the player's own hands, a piece of furniture he puts down), who may go in, and what the player can do
-- on the spot right now.
--
-- The money and the rules are in the modules this one calls:
--   a contractor        vcl_development (its own journal) ; vcl_incidents for a repair
--   materials           vcl_pay, asked once ; what was paid is kept with the home, so a work begun is never paid twice
--   the new rent        vcl_tenants, once the work is really done
--   what works bring    vcl_value
-- "job" in vcl_home_store: the work under way by the player's own hands:
--   m = paint | piece ; u = number of the wish (0: the owner's own idea) ; t = colour ; k = kind of piece ;
--   c = how many of them there were ; p = paid ; a = while the bank is being asked, the ticket of the bill (vcl_pay)
-- "fix": the materials of a repair: u = number of the incident ; p = paid ; a = as above
-- Logic only, no game call. Common subset of Luau and Lua 5.1.

local Store = require("vcl_home_store")
local Fixtures = require("vcl_fixtures")
local Finish = require("vcl_finishes")
local G = require("vcl_geometry")
local Steps = require("vcl_repair_steps")

local L = {}
L.__index = L

L.MATERIAL = 0.32           -- the materials alone, as a share of the contractor's price
L.VISIT = 600               -- seconds of play the owner may come and go once the tenant said yes
L.EVERY = 0.5               -- seconds between two looks at what can be done here
L.REACH = 2.4               -- metres
-- What a piece a tenant asks for costs, delivered. Which one is the player's choice, in the catalog.
L.PIECES = { tv = 900, bed = 1200, sofa = 1400, desk = 450, storage = 500, fridge = 1100, washer = 800 }
L.PIECE_NAMES = { tv = "a television", bed = "a bed", sofa = "a sofa", desk = "a desk", storage = "a storage unit",
    fridge = "a fridge", washer = "a washing machine" }

-- opts: core, store, rules, pay, value, rentals, incidents, tenants, development ; log, notify
--   paint (vcl_paint) or nil ; hand (vcl_handwork) or nil
--   items(id) -> { { model, x, y, z, h }, ... } ; items_version(id) -> a value that changes with them
--   home(id) -> the record of a home at a door (vcl_remote) or nil ; frame(id) -> its frame while it stands, or nil
--   mess_at(id, type) -> where the bags of that incident lie, or nil (optional)
--   walls(id) -> its partitions (vcl_architect) ; where() -> the home the player is in, or nil
function L.new(opts)
    local self = setmetatable({}, L)
    for k, v in pairs(opts) do self[k] = v end
    self.log, self.notify = opts.log or function() end, opts.notify or function() end
    self.gen, self.visits, self.since, self.sig, self.kinds, self.counts, self.count_errors = nil, {}, 0, nil, {}, {}, 0
    self.pay:owner("mat", function(b, taken) self:_settled(b, taken, "job") end)
    self.pay:owner("fix", function(b, taken) self:_settled(b, taken, "fix") end)
    return self
end

local function record(self, id, key)
    local text = self.store:get(id, key)
    return text and Store.unpack(text) or nil
end
-- Before something is done: on the disk, or not at all.
local function keep(self, id, key, t) return self.store:set(id, key, t and Store.pack(t) or nil, true) end
-- After it was done: true from now on whatever the disk says, and written as soon as it can be.
local function record_done(self, id, key, t)
    local ok, code = self.store:set(id, key, t and Store.pack(t) or nil)
    if ok then self.store:flush() end
    return ok, code
end

function L:name(id)
    local e = self.core.index[id]
    return e and e.name or tostring(id)
end

-- WHAT IS IN A HOME -------------------------------------------------------------------------------------------
local function kind_of(self, model)
    local k = self.kinds[model]
    if k == nil then
        k = Fixtures.kind(model) or false
        self.kinds[model] = k
    end
    return k or nil
end

-- { [kind] = count }, kept until the furniture changes.
function L:pieces(id)
    local v = tostring(self.items_version(id))
    local c = self.counts[id]
    if c and c.v == v then return c.n end
    local n = {}
    for _, it in ipairs(self.items(id)) do
        local k = kind_of(self, it.model)
        if k then n[k] = (n[k] or 0) + 1 end
    end
    self.counts[id] = { v = v, n = n }
    return n
end

function L:traits(id)
    local h = self.home(id)
    local g = self.development and self.development:digest(id)
    local finish = h and Finish.shown(h.finish) or nil
    local walls = finish and finish.walls and Finish.get("walls", finish.walls) or nil
    return { remote = h ~= nil, paint = walls ~= nil and walls.paint ~= nil or h == nil,
        windows = g ~= nil and (g.windows or 0) > 0 or h == nil, inner_doors = g ~= nil and (g.doors or 0) > 0 or false }
end

function L:facts(id)
    local p = self.core.state.owned[id]
    if not p then return nil end
    local h, g = self.home(id), self.development and self.development:digest(id) or nil
    local home = self.development and self.development:home(id) or nil
    local v = self.development and self.development:value(id) or nil
    local e = self.core.index[id]
    return { remote = h ~= nil, w = h and h.w, d = h and h.d, area = home and home.area or 60, rooms = g and g.rooms or 1,
        score = v and v.score or 30, market = self.value:rent(id), district = e and e.district, finish = h and Finish.shown(h.finish) or nil,
        pieces = self:pieces(id), openings = g and g.openings or 0, doors = g and g.doors or 0,
        partitions = g and #(g.walls or {}) or 0 }
end

-- WHAT A WISH COSTS -------------------------------------------------------------------------------------------
-- The change vcl_development knows, for a wish that changes the room; nil for a piece of furniture.
function L.change_of(wish)
    local c = wish.change
    if wish.kind == "piece" or type(c) ~= "table" then return nil end
    if c.finish or c.door or c.windows or c.partition or c.walls and type(c.walls) == "table" then return c end
    local f = {}
    for _, k in ipairs(Finish.KINDS) do if type(c[k]) == "string" then f[k] = c[k] end end
    return next(f) and { finish = f } or nil
end

local PART = { paint = "walls", floor = "floor", light = "light", doors = "doors", piece = "furniture" }

function L:can_paint(id, to)
    return self.paint ~= nil and self.rules:on("manual") and self.paint:can(id, to) == true
end

-- { self = materials or nil, pro = price with the labour or nil, days, gain_rent = more market rent, why } ; nil: not now.
function L:cost(id, wish)
    local out = { gain_rent = 0 }
    if wish.kind == "piece" then
        local want = wish.want
        if type(want) ~= "string" or not L.PIECES[want] then return nil end
        out.self = self.rules:bill(L.PIECES[want])
        local _, more = self.value:would_add(id, { furniture = out.self })      -- what is not paid brings nothing
        out.gain_rent = more
        return out
    end
    local change = L.change_of(wish)
    if not change or not self.development then return nil end
    local e, why = self.development:estimate(id, change)
    if not e then return nil, why end
    out.pro, out.days = e.cost, e.days
    local to = change.finish and change.finish.walls
    if wish.kind == "paint" and to and self:can_paint(id, to) then out.self = math.floor(e.cost * L.MATERIAL + 0.5) end
    local _, more = self.value:would_add(id, { [PART[wish.kind] or "room"] = e.cost })
    out.gain_rent = more
    return out
end

-- DOING IT ----------------------------------------------------------------------------------------------------
-- The agreed wish, or nil. The tenant knows of no other.
function L:agreed(id)
    local a = self.tenants and self.tenants:agreed(id) or nil
    return a
end

-- May builders, or the player's catalog, change this home although it is let?
function L:allowed(id)
    return self:agreed(id) ~= nil or record(self, id, "job") ~= nil
        or self.development ~= nil and self.development:job(id) ~= nil         -- ordered before: they are carried out
end

-- The tenant knows that the work he agreed to has begun: late or not, he does not take his word back.
local function begun(self, id, uid)
    if self.tenants and uid and uid ~= 0 then pcall(self.tenants.work_started, self.tenants, id, uid) end
end

-- expected: the price he said yes to (optional): another one is refused, nothing is taken.
function L:hire(id, expected)
    local a = self:agreed(id)
    if not a then return false, "nothing_agreed" end
    if record(self, id, "job") then return false, "begun" end
    local change = L.change_of(a)
    if not change then return false, "by_hand" end
    if not self.development then return false, "not_ready" end
    local ok, job = self.development:order(id, change, expected)
    if ok and self:agreed(id) then begun(self, id, a.uid) end           -- free works are done already
    return ok, job
end

-- Asks the bank for the materials, once. key: "job" or "fix"; rec is kept with its ticket before, without it after.
local function pay_for(self, id, key, kind, rec, amount, memo)
    local ticket = amount > 0 and self.pay:ticket() or nil
    rec.a, rec.p = ticket, amount
    local ok, code = keep(self, id, key, rec)
    if not ok then return false, code end
    if amount == 0 then return true end
    ok, code = self.pay:take(kind, id, amount, memo, ticket)
    if not ok then
        record_done(self, id, key, nil)
        return false, code
    end
    rec.a = nil
    record_done(self, id, key, rec)
    return true
end

-- A payment the game stopped in the middle of is now known: see vcl_pay.
function L:_settled(bill, taken, key)
    local rec = record(self, bill.id, key)
    if not rec or not rec.a then return end
    rec.a = nil
    record_done(self, bill.id, key, taken and rec or nil)
    self.log("VCL|LETTING|SETTLED|" .. bill.id .. "|" .. key .. "|" .. tostring(taken))
end

-- The player paints the walls himself: he buys the paint, then goes from one stretch to the next. to: a colour of
-- vcl_finishes. uid: the wish it answers, 0 for his own idea.
function L:paint_by_hand(id, to, uid, expected)
    if record(self, id, "job") or self.development and self.development:job(id) then return false, "begun" end
    if not self:can_paint(id, to) then return false, "cannot_paint" end
    if (uid or 0) == 0 and self.rentals:status(id) then return false, "let" end
    local e, why = nil, "not_ready"
    if self.development then e, why = self.development:estimate(id, { finish = { walls = to } }) end
    if not e then return false, why end
    local rec, amount = { m = "paint", u = uid or 0, t = to }, math.floor(e.cost * L.MATERIAL + 0.5)
    if expected ~= nil and expected ~= amount then return false, "changed" end
    local ok, code = pay_for(self, id, "job", "mat", rec, amount, "paint-" .. to)
    if not ok then return false, code end
    ok, code = self.paint:start(id, to)
    if not ok then self.log("VCL|LETTING|PAINT|" .. id .. "|not started|" .. tostring(code)) end        -- tried again by tick
    self.sig = nil
    begun(self, id, rec.u)
    self.log("VCL|LETTING|PAINT|" .. id .. "|" .. to .. "|" .. rec.p)
    return true, rec.p
end

-- The piece the tenant asked for is delivered: the player puts one down where he likes (edit mode).
function L:buy_piece(id)
    local a = self:agreed(id)
    if not a or a.kind ~= "piece" or not L.PIECES[a.want or ""] then return false, "nothing_agreed" end
    if record(self, id, "job") then return false, "begun" end
    local rec = { m = "piece", u = a.uid, k = a.want, c = self:pieces(id)[a.want] or 0 }
    local ok, code = pay_for(self, id, "job", "mat", rec, self.rules:bill(L.PIECES[a.want]), "piece-" .. a.want)
    if not ok then return false, code end
    begun(self, id, a.uid)
    self.log("VCL|LETTING|PIECE|" .. id .. "|" .. a.want .. "|" .. rec.p)
    return true, rec.p
end

-- By hand, whatever was agreed. expected: as for hire.
function L:start(id, expected)
    local a = self:agreed(id)
    if not a then return false, "nothing_agreed" end
    if a.kind == "piece" then return self:buy_piece(id) end
    local change = L.change_of(a)
    local to = a.kind == "paint" and change and change.finish and change.finish.walls
    if not to then return false, "contractor_only" end
    return self:paint_by_hand(id, to, a.uid, expected)
end

-- { mode, uid, to, want, paid, done, total } of the work by hand under way, or nil.
function L:job(id)
    local r = record(self, id, "job")
    if not r then return nil end
    local out = { mode = r.m, uid = r.u or 0, to = r.t, want = r.k, paid = r.p or 0, waiting = r.a ~= nil }
    if r.m == "paint" and self.paint then
        local j = self.paint:job(id)
        if j then out.done, out.total = j.done, j.total end
    elseif r.m == "piece" then
        out.done, out.total = 0, 1
    end
    return out
end

-- Given up: the materials are used, the walls go back to the colour they had. What was agreed still stands.
function L:give_up(id)
    local r = record(self, id, "job")
    if not r then return false, "none" end
    if r.a then return false, "verify_first" end        -- paid or not? Given up now, what was paid would be lost without a word
    if r.m == "paint" and self.paint then self.paint:abandon(id) end
    self.sig = nil
    self.log("VCL|LETTING|GIVEN_UP|" .. id .. "|" .. tostring(r.m))
    return record_done(self, id, "job", nil)
end

-- All of it in one write of the store: a game that stops finds the work to finish, or everything it brought.
local function finished(self, id, r, part)
    if not self.store:set(id, "job", nil) then return end       -- first, and in memory at least: never counted twice
    if (r.p or 0) > 0 then self.value:add(id, { [part] = r.p }) end
    if part == "walls" and self.upkeep then self.upkeep:restore(id, "finishes", 30) end
    self.sig = nil
    if (r.u or 0) ~= 0 and self.tenants then self.tenants:work_done(id, r.u, "self") end
    self.store:flush()
    self.log("VCL|LETTING|DONE|" .. id .. "|" .. part .. "|" .. (r.p or 0))
end

-- vcl_development's on_done: a contractor has finished. The cost is shared between the parts he worked on.
local FINISH_PART = { walls = "walls", floor = "floor", ceiling = "ceiling", light = "light", trim = "walls" }
function L:contractor_done(id, change, cost)
    local parts, n = {}, 0
    local function part(p) if not parts[p] then parts[p], n = 0, n + 1 end end
    for k in pairs(change.finish or {}) do part(FINISH_PART[k] or "room") end
    if change.windows then part("windows") end
    if change.partition or change.walls then part("partitions") end
    if change.door then part("doors") end
    if change.w then part("room") end
    for p in pairs(parts) do parts[p] = math.floor(cost / n) end
    local order = self.development and self.development:job(id)
    if n > 0 and cost > 0 then self.value:add(id, parts, order and order.uid) end
    if parts.walls and self.upkeep then self.upkeep:restore(id, "finishes", 30) end
    local a = self:agreed(id)
    local asked = a and L.change_of(a)
    local same = asked ~= nil
    for _, k in ipairs({ "windows", "partition", "door" }) do if same and asked[k] ~= nil and asked[k] ~= change[k] then same = false end end
    for k, v in pairs(same and asked.finish or {}) do if not change.finish or change.finish[k] ~= v then same = false end end
    if same then self.tenants:work_done(id, a.uid, "contractor") end
    self.store:flush()
end

-- COMING IN ---------------------------------------------------------------------------------------------------
-- Asks the tenant to let the owner in. A repair he is waiting for, or works he agreed to, need no asking.
function L:visit(id)
    local lease = self.rentals:status(id)
    if not (lease and lease.state == "let") then return false, "not_let" end
    local t = self.tenants and self.tenants:get(id)
    if t and (t.anger or 0) >= 70 then return false, "refused" end
    self.visits[id] = L.VISIT
    if self.tenants then self.tenants:event(id, "visit", {}) end
    self:_passes(0)
    return true
end

function L:may_visit(id) return self.core:pass(id) ~= nil end

function L:_passes(dt)
    local here = self.where()
    for id in pairs(self.core.state.owned) do
        if self.visits[id] then
            self.visits[id] = self.visits[id] - dt
            if self.visits[id] <= 0 then self.visits[id] = nil end
        end
        local kind = nil
        if self.core:hold(id) then
            if record(self, id, "job") then kind = "works"
            elseif self.visits[id] or self.incidents:job(id) then kind = "visit"
            elseif here == id and self.core:pass(id) then kind = "visit" end      -- never put out while he is in there
        end
        self.core:set_pass(id, kind)
    end
    for id in pairs(self.visits) do if not self.core.state.owned[id] then self.visits[id] = nil end end
end

-- WHAT CAN BE DONE HERE ----------------------------------------------------------------------------------------
-- Where a repair is made: at the thing itself when it is in the home, else at a likely place of the room.
function L:place(id, needs)
    if needs then
        for _, it in ipairs(self.items(id)) do
            if kind_of(self, it.model) == needs then
                -- A kitchen is three metres wide: its tap, not its middle.
                local tx, ty = Fixtures.tap(it.model)
                local x, y = G.to_world({ x = it.x, y = it.y, z = it.z, heading = it.h }, tx, ty, 0, 0)
                return { x = x, y = y, z = it.z }
            end
        end
    end
    local f, h = self.frame(id), self.home(id)
    if f and h then
        if needs == "inner_door" then
            for _, w in ipairs(self.walls(id) or {}) do
                for _, o in ipairs(w.openings or {}) do
                    if o.door then
                        local x, y, z = G.to_world(f, (w.x1 + w.x2) / 2, (w.y1 + w.y2) / 2, 0, 0)
                        return { x = x, y = y, z = z }
                    end
                end
            end
        end
        -- Beside the entrance for what belongs to the whole home, far enough from the way out, which has the same key ;
        -- on the left wall for a surface.
        local lx, ly = math.min(h.w / 2 - 0.4, 2.4), 0.8
        if needs == "paint" or needs == "window" then lx, ly = -h.w / 2 + 0.3, h.d / 2 end
        local x, y, z = G.to_world(f, lx, ly, 0, 0)
        return { x = x, y = y, z = z }
    end
    local e = self.core.index[id]
    local zone = e and type(e.interior) == "table" and e.interior[1] or nil
    if zone then return { x = zone.x, y = zone.y, z = zone.zmin, any_height = true, wide = math.max(zone.hx, zone.hy) } end
    local p = e and e.entry
    return p and { x = p.x, y = p.y, z = p.z } or nil
end

-- The materials of this repair were paid already: he was interrupted, or gave it to somebody else.
function L:materials_paid(id, uid)
    local r = record(self, id, "fix")
    return r ~= nil and r.u == uid and not r.a and (r.p or 0) > 0
end

local function repair_task(self, id, j)
    local p = self.mess_at and self.mess_at(id, j.type) or self:place(id, j.needs)
    if not p then return nil end
    local cost = j.cost or 0
    -- The price is read before the key is pressed ; nothing is taken from who walks away.
    local price = self:materials_paid(id, j.uid) and ", paid" or cost > 0 and ", " .. require("vcl_incidents").money(cost) or ""
    return { key = "fix:" .. id .. ":" .. j.uid, id = id, kind = "repair", title = "Repair: " .. j.title .. price, x = p.x, y = p.y, z = p.z,
        reach = p.wide or L.REACH, any_height = p.any_height, seconds = j.seconds or 10, anim = j.anim or "hands", tool = j.anim, steps = Steps.of[j.type],
        begin = function()
            local had = record(self, id, "fix")
            if had and had.u == j.uid then
                if not had.a then return true end                  -- paid already: he was interrupted
                return false, "A bill must be checked first, in Maintenance."
            end
            local ok, code = pay_for(self, id, "fix", "fix", { u = j.uid }, cost, "inc-" .. j.uid)
            if not ok then return false, require("vcl_pay").say(code) end
            self.sig = nil                                          -- the line at the spot says "paid" from now on
            return true
        end,
        finish = function()
            local had = record(self, id, "fix")
            local ok = self.incidents:hands_done(id, j.uid, had and had.p or 0)
            if ok ~= false then record_done(self, id, "fix", nil) end
            self.sig = nil
        end,
        stop = function() end }
end

local function paint_tasks(self, id, r, out)
    local j = self.paint:job(id)
    if not j then return end
    for _, s in ipairs(self.paint:plan(id) or {}) do
        if not s.done then
            out[#out + 1] = { key = "paint:" .. id .. ":" .. s.n, id = id, kind = "paint", x = s.x, y = s.y, z = s.z, h = s.h,
                title = "Paint this wall (" .. (j.done + 1) .. " / " .. j.total .. ")", stand = s.stand, reach = L.REACH,
                seconds = math.max(5, math.min(12, 2 + (s.metres or 4))), anim = "paint", tool = "paint", move = true,
                begin = function() return true end,
                finish = function()
                    self.paint:done(id, s.n)
                    self.sig = nil
                end,
                stop = function() end }
        end
    end
end

function L:_tasks()
    local id, list, sig = self.where(), {}, "-"
    if id and self.core.state.owned[id] and self.rules:on("manual") and self.core:can_enter(id) then
        local j, r = self.incidents:job(id), record(self, id, "job")
        local p = r and r.m == "paint" and not r.a and self.paint and self.paint:job(id) or nil
        sig = table.concat({ id, j and j.uid or "-", p and p.done or "-", tostring(self.items_version(id)), tostring(self.frame(id) ~= nil) }, "|")
        if sig == self.sig then return end
        if j then list[1] = repair_task(self, id, j) end
        if p then paint_tasks(self, id, r, list) end
    elseif sig == self.sig then
        return
    end
    self.sig = sig
    self.hand:tasks(list)
end

-- TICK --------------------------------------------------------------------------------------------------------
local function reload(self)
    self.gen, self.visits, self.sig, self.counts = self.core.gen, {}, nil, {}
    for id in pairs(self.core.state.owned) do
        for _, key in ipairs({ "job", "fix" }) do
            local r = record(self, id, key)
            local wait = self.pay:to_verify()
            if r and r.a and not (wait and wait.id == id and wait.kind == (key == "job" and "mat" or "fix")) then
                -- No bill waits for an answer: it went through and only this record was not brought up to date, or the
                -- game stopped before the bill was written. The ticket says which ; a record without one is of an older
                -- version, which took it for paid.
                local paid = type(r.a) ~= "number" or r.a < 2 or self.pay:was_taken(r.a)
                r.a = nil
                record_done(self, id, key, paid and r or nil)
                self.log("VCL|LETTING|CUT|" .. id .. "|" .. key .. "|paid=" .. tostring(paid))
            elseif r and key == "fix" and not r.a then
                local kind, uid = self.incidents:type_at(id)
                if not kind or uid ~= r.u then record_done(self, id, key, nil) end      -- that repair is over
            end
        end
    end
end

-- The works the tenant believes under way were given up or cancelled: he is told, and waits for them again.
local function idle_works(self, id)
    local a = self:agreed(id)
    if not a or a.state ~= "working" or record(self, id, "job") then return end
    local d = self.development
    if d and (not d.loaded or d.gen ~= self.core.gen or d:job(id)) then return end      -- not read yet, or they are there
    self.tenants:work_stopped(id, a.uid)
end

function L:tick(dt)
    if not self.store:ready() or self.pay.gen ~= self.core.gen then return end
    if self.gen ~= self.core.gen then reload(self) end
    self.since = self.since + (dt or 0)
    if self.since < L.EVERY then return end
    local gone = self.since
    self.since = 0
    self:_passes(gone)
    for id in pairs(self.core.state.owned) do
        local r = record(self, id, "job")
        if not r then idle_works(self, id) end
        if r and not r.a then
            if r.m == "paint" and self.paint and self.home(id) then
                local p = self.paint:job(id)
                if p and p.total > 0 and p.done >= p.total then
                    finished(self, id, r, "walls")
                elseif not p then
                    local h = self.home(id)
                    local f = h and Finish.shown(h.finish)
                    if f and f.walls == r.t then
                        finished(self, id, r, "walls")
                    elseif not self.paint:start(id, r.t) and not self:can_paint(id, r.t) then
                        -- The walls became something else meanwhile (another look, another size): nothing left to paint.
                        self.log("VCL|LETTING|DROPPED|" .. id .. "|paint")
                        keep(self, id, "job", nil)
                    end
                end
            elseif r.m == "piece" and (self:pieces(id)[r.k] or 0) > (r.c or 0) then
                finished(self, id, r, "furniture")
            end
        end
    end
    if self.hand and not self.hand:active() then self:_tasks() end
end

-- What the player reads when something is refused.
L.SAY = {
    nothing_agreed = "Nothing is agreed with the tenant.", begun = "Work is already under way there.",
    by_hand = "Buy the piece, then place it yourself.", contractor_only = "This needs a contractor.",
    cannot_paint = "These walls cannot be painted by hand.", let = "This home is rented: agree on it with the tenant.",
    verify_first = "A bill was cut by a crash. Answer it first, in Maintenance.",
    refused = "The tenant will not let you in right now.", not_let = "Nobody lives there.", none = "Nothing to give up.",
}
function L.say(code)
    if L.SAY[code] then return L.SAY[code] end
    local Pay, Dev = require("vcl_pay"), require("vcl_development")
    local talk = require("vcl_tenants").say(code)
    if talk then return talk end
    if Pay.SAY[code] then return Pay.say(code) end
    return Dev.say(code)
end

return L
