-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_letting that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local Fixtures = require("vcl_memory").spare("vcl_fixtures")
local Finish = require("vcl_finishes")
local G = require("vcl_geometry")
local Steps = require("vcl_memory").spare("vcl_repair_steps")
local L = require("vcl_letting")
local own = require("vcl_letting")._own
local record, keep, record_done, kind_of = own.record, own.keep, own.record_done, own.kind_of
local Page = {}

function Page.name(self, id)
    local e = self.core.index[id]
    return e and e.name or tostring(id)
end
function Page.traits(self, id)
    local h = self.home(id)
    local g = self.development and self.development:digest(id)
    local finish = h and Finish.shown(h.finish) or nil
    local walls = finish and finish.walls and Finish.get("walls", finish.walls) or nil
    return { remote = h ~= nil, paint = walls ~= nil and walls.paint ~= nil or h == nil,
        windows = g ~= nil and (g.windows or 0) > 0 or h == nil, inner_doors = g ~= nil and (g.doors or 0) > 0 or false }
end
-- WHAT A WISH COSTS -------------------------------------------------------------------------------------------
-- The change vcl_development knows, for a wish that changes the room; nil for a piece of furniture.
function Page.change_of(wish)
    local c = wish.change
    if wish.kind == "piece" or type(c) ~= "table" then return nil end
    if c.finish or c.door or c.windows or c.partition or c.walls and type(c.walls) == "table" then return c end
    local f = {}
    for _, k in ipairs(Finish.KINDS) do if type(c[k]) == "string" then f[k] = c[k] end end
    return next(f) and { finish = f } or nil
end
local PART = { paint = "walls", floor = "floor", light = "light", doors = "doors", piece = "furniture" }
function Page.can_paint(self, id, to)
    return self.paint ~= nil and self.rules:on("manual") and self.paint:can(id, to) == true
end
-- { self = materials or nil, pro = price with the labour or nil, days, gain_rent = more market rent, why } ; nil: not now.
function Page.cost(self, id, wish)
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
-- May builders, or the player's catalog, change this home although it is let?
function Page.allowed(self, id)
    return self:agreed(id) ~= nil or record(self, id, "job") ~= nil
        or self.development ~= nil and self.development:job(id) ~= nil         -- ordered before: they are carried out
end
-- The tenant knows that the work he agreed to has begun: late or not, he does not take his word back.
local function begun(self, id, uid)
    if self.tenants and uid and uid ~= 0 then pcall(self.tenants.work_started, self.tenants, id, uid) end
end
-- expected: the price he said yes to (optional): another one is refused, nothing is taken.
function Page.hire(self, id, expected)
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
Page.pay_for = pay_for
-- A payment the game stopped in the middle of is now known: see vcl_pay.
function Page._settled(self, bill, taken, key)
    local rec = record(self, bill.id, key)
    if not rec or not rec.a then return end
    rec.a = nil
    record_done(self, bill.id, key, taken and rec or nil)
    self.log("VCL|LETTING|SETTLED|" .. bill.id .. "|" .. key .. "|" .. tostring(taken))
end
-- The player paints the walls himself: he buys the paint, then goes from one stretch to the next. to: a colour of
-- vcl_finishes. uid: the wish it answers, 0 for his own idea.
function Page.paint_by_hand(self, id, to, uid, expected)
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
function Page.buy_piece(self, id)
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
function Page.start(self, id, expected)
    local a = self:agreed(id)
    if not a then return false, "nothing_agreed" end
    if a.kind == "piece" then return self:buy_piece(id) end
    local change = L.change_of(a)
    local to = a.kind == "paint" and change and change.finish and change.finish.walls
    if not to then return false, "contractor_only" end
    return self:paint_by_hand(id, to, a.uid, expected)
end
-- { mode, uid, to, want, paid, done, total } of the work by hand under way, or nil.
function Page.job(self, id)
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
Page.finished = finished
-- vcl_development's on_done: a contractor has finished. The cost is shared between the parts he worked on.
local FINISH_PART = { walls = "walls", floor = "floor", ceiling = "ceiling", light = "light", trim = "walls" }
function Page.contractor_done(self, id, change, cost)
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
function Page.visit(self, id)
    local lease = self.rentals:status(id)
    if not (lease and lease.state == "let") then return false, "not_let" end
    local t = self.tenants and self.tenants:get(id)
    if t and (t.anger or 0) >= 70 then return false, "refused" end
    self.visits[id] = L.VISIT
    if self.tenants then self.tenants:event(id, "visit", {}) end
    self:_passes(0)
    return true
end
function Page.may_visit(self, id) return self.core:pass(id) ~= nil end
-- WHAT CAN BE DONE HERE ----------------------------------------------------------------------------------------
-- Where a repair is made: at the thing itself when it is in the home, else at a likely place of the room.
function Page.place(self, id, needs)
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
function Page.materials_paid(self, id, uid)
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
Page.repair_task = repair_task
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
Page.paint_tasks = paint_tasks

return require("vcl_memory").page("vcl_letting_more", Page)
