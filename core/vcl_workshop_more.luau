-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_workshop that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local S = require("vcl_workshop")
local abs, floor, min, max, sin, cos = math.abs, math.floor, math.min, math.max, math.sin, math.cos
local own = require("vcl_workshop")._own
local away, money, sign, parse, text_of, joined, ANY = own.away, own.money, own.sign, own.parse, own.text_of, own.joined, own.ANY
local Page = {}

-- low: the car is lower than his hand at work.
function Page.work(name, side, low) return side == "front" and S.AT_HOOD[name] or low and side ~= "front" and S.AT_LOW[name] or S.WORK[name] end
-- RULES, no game in them -------------------------------------------------------------------------------------------------------------------
-- d: what the port tells (P.damage). { lines = { { kind, name, amount }, ... }, total, dirty }: nothing wrong, nothing to pay.
function Page.estimate(d)
    local out = { lines = {}, total = 0, dirty = (d.dirt or 0) > S.DIRT }
    local function price(p, share) return floor((p.least + (p.most - p.least) * max(0, min(1, share))) / 10 + 0.5) * 10 end
    local cost = {}
    if (d.engine or 1) < S.HURT then cost.engine = price(S.PARTS.engine, 1 - d.engine) end
    if d.tires and #d.tires > 0 then cost.wheels = min(4, #d.tires) * S.PARTS.tire end
    if (d.body or 1) < S.HURT or (d.dent or 0) > S.DENT then cost.body = price(S.PARTS.body, max(1 - (d.body or 1), d.dent or 0)) end
    for _, k in ipairs(S.KINDS) do
        if cost[k[2]] then
            out.lines[#out.lines + 1] = { kind = k[1], name = k[3], amount = cost[k[2]] }
            out.total = out.total + cost[k[2]]
        end
    end
    return out
end
-- What is left to pay once the parts he has are counted: dollars, and the letters of the kinds.
function Page.due(est, has)
    local sum, kinds = 0, ""
    for _, l in ipairs(est.lines) do
        if not string.find(has or "", l.kind, 1, true) then sum, kinds = sum + l.amount, kinds .. l.kind end
    end
    return sum, kinds
end
function Page.told(est, has)
    local t = {}
    for _, l in ipairs(est.lines) do
        t[#t + 1] = l.name .. " " .. (string.find(has or "", l.kind, 1, true) and "(you have the parts)" or money(l.amount))
    end
    return table.concat(t, ", ")
end
function Page.say(code) return S.SAY[code] or require("vcl_garage").say(code) end
-- THE PARTS OF A CAR ---------------------------------------------------------------------------------------------------------------------------
local function key(uid) return "wp" .. uid end
function Page._parts(self, c)
    local r = parse(self.core:get_global(key(c.uid)))
    return r and r.car == sign(c) and r or nil
end
-- Saved, or not at all: true, or false and why.
function Page._put(self, uid, r)
    local old = self.core:get_global(key(uid))
    local ok, code = self.core:set_global(key(uid), r and (r.has ~= "" or r.new ~= "") and text_of(r) or nil)
    if ok and self.core.dirty ~= true then return true end
    if ok then self.core:put_global(key(uid), old) end
    return false, code == "too_large" and "save_full" or "save_failed"
end
-- A garage by its id: a driveway, or a parking (kept apart by the garages that know them).
function Page._garage(self, id) local g = self.garage if type(g.place) == "function" then return g:place(id) end return g.list[id] end
-- What is wrong with it: the worst of what the game shows and of what its record remembers (vcl_garage_wear).
function Page._damage(self, uid, e)
    local d, s = self.port.damage(e), self.garage:car(uid).state
    if s.engine then
        d.engine, d.body = min(d.engine, s.engine / 100), min(d.body, s.body / 100)
        local there = {}
        for _, t in ipairs(d.tires or {}) do there[t] = true end
        for i, t in ipairs({ "fl", "fr", "rl", "rr" }) do
            if floor(s.tires / 2 ^ (i - 1)) % 2 == 1 and not there[t] then d.tires = d.tires or {} d.tires[#d.tires + 1] = t end
        end
    end
    return d
end
-- For the pages: { lines, total, dirty, due (dollars), kinds, has }, or nil and why.
function Page.quote_of(self, uid)
    local e, code = self:_car(uid, "repair")
    if not e then return nil, code end
    local est, has = S.estimate(self:_damage(uid, e)), self:has(uid)
    est.has = has
    est.due, est.kinds = S.due(est, has)
    return est
end
-- Pays the parts that are missing. limit: the price he said yes to ; a higher one is not taken. true, or false and why.
function Page.buy(self, uid, limit)
    if self.gen ~= self.core.gen then return false, "not_ready" end
    local est, code = self:quote_of(uid)
    if not est then return false, code end
    if est.due == 0 then return true end
    if est.due > limit then return false, "wait" end
    local pay, c = self.o.pay(), self.garage:car(uid)
    if not pay then return false, "not_ready" end
    local ticket = pay:ticket()
    local ok, why = self:_put(uid, { car = sign(c), has = est.has, new = est.kinds, ticket = ticket, amount = est.due })
    if not ok then return false, why end
    local home = self.garage:home(self:_garage(c.place))
    local paid, no = pay:take("workshop", home or "", est.due, "parts:" .. uid .. ":" .. est.kinds, ticket)
    local after = { car = sign(c), has = paid and joined(est.has, est.kinds) or est.has, new = "", ticket = 0, amount = 0 }
    -- Refused by the save now: the order stays in it, and the ticket tells at the next look.
    if not self:_put(uid, after) then self.gen = nil end
    self.log((paid and "PAID|" or "NOT_PAID|") .. uid .. "|" .. est.kinds .. "|" .. est.due .. "|" .. tostring(no or "taken"))
    return paid, no
end
-- E at the car or at its equipment: the price first, then the yes. true when nothing is left to pay ; else false and what to tell.
function Page._ask(self, uid)
    local est, code = self:quote_of(uid)
    if not est then return false, S.say(code) end
    if est.due == 0 then return true end
    local q = self.quote
    if not q or q.uid ~= uid or q.kinds ~= est.kinds or est.due > q.due or self.clock > q.till then
        self.quote = { uid = uid, due = est.due, kinds = est.kinds, from = self.clock, till = self.clock + S.ASKED }
        self.look = 0
        return false, "Parts: " .. S.told(est, est.has) .. ". Press E again to pay " .. money(est.due) .. "."
    end
    if self.clock - q.from < S.SOON then return false, "Parts: " .. S.told(est, est.has) .. "." end
    self.quote, self.look = nil, 0
    local ok, why = self:buy(uid, q.due)
    if not ok then return false, S.say(why) end
    return true
end
-- WHERE HE STANDS --------------------------------------------------------------------------------------------------------------------------------
-- The sides of a car: { along, across } of the point worked on, in halves of its length and width, and the way out of it.
local SIDES = { front = { { 1, 0, 1, 0 } }, rear = { { -1, 0, -1, 0 } }, left = { { 0.1, -1, 0, -1 }, { -0.25, -1, 0, -1 } }, right = { { 0.1, 1, 0, 1 }, { -0.25, 1, 0, 1 } },
    fl = { { 0.62, -1, 0, -1 } }, fr = { { 0.62, 1, 0, 1 } }, rl = { { -0.6, -1, 0, -1 } }, rr = { { -0.6, 1, 0, 1 } } }
local WHEEL_OF = { fl = true, fr = true, rl = true, rr = true }
-- The other vehicles there. The ray does not meet them all: on 30 Dec 2026 he was sent between two cars parked 0.5 m apart, and stood on a hood.
local function others(gp, e, z)
    local out = {}
    for _, q in ipairs(gp.around and gp.around(12) or {}) do
        if q ~= e then
            local x, y, qz, h = gp.pos(q)
            if x and abs(qz - z) < 2 then
                local w, l = gp.size(q)
                out[#out + 1] = { x = x, y = y, c = cos(h), s = sin(h), w = (w or 2) / 2 + 0.15, l = (l or 4.8) / 2 + 0.25 }
            end
        end
    end
    return out
end
-- { x, y, z, side, stand = { x, y, z, h } } for the first of these sides with room for a man beside it, or nil.
function Page._place(self, e, sides)
    local gp, ray = self.garage.port, self.port.ray
    local x, y, z, h = gp.pos(e)
    if not x then return nil end
    local w, l, tall = gp.size(e)
    w, l = (w or 2) / 2, (l or 4.8) / 2
    local low = tall ~= nil and tall < S.LOW
    tall = math.min(tall or 1.6, 2.4) - 0.3                -- over its roof: the origin of a car is above its wheels' foot
    local fx, fy, rx, ry = -sin(h), cos(h), cos(h), sin(h)
    local cars = others(gp, e, z)
    for _, side in ipairs(sides) do
        for _, p in ipairs(SIDES[side]) do
            local ox, oy = fx * p[3] + rx * p[4], fy * p[3] + ry * p[4]
            local along = WHEEL_OF[side] and self.port.wheel and self.port.wheel(e, side) or p[1] * l
            local px, py = x + fx * along + rx * p[2] * w, y + fy * along + ry * p[2] * w
            local sx, sy, free = px + ox * S.OUT, py + oy * S.OUT, true
            if ray then
                for _, up in ipairs({ 0.4, 1.0 }) do
                    -- Out from the car, and from one shoulder to the other.
                    if ray(px + ox * 0.2, py + oy * 0.2, z + up, sx + ox * 0.3, sy + oy * 0.3, z + up)
                        or ray(sx - oy * 0.35, sy + ox * 0.35, z + up, sx + oy * 0.35, sy - ox * 0.35, z + up) then free = false break end
                end
            end
            -- And from the middle of the car, over its roof: the nose can be so close to a wall that the first look starts behind it (seen in game
            -- on 29 Dec 2026: he was put in the dark, on the other side of the wall).
            if free and ray and ray(x, y, z + tall, sx + ox * 0.35, sy + oy * 0.35, z + tall) then free = false end
            for _, q in ipairs(free and cars or {}) do
                local dx, dy = sx - q.x, sy - q.y
                if abs(dx * q.c + dy * q.s) < q.w and abs(dy * q.c - dx * q.s) < q.l then free = false break end
            end
            if free then return { x = px, y = py, z = z + 0.3, side = side, low = low, stand = { x = sx, y = sy, z = z, h = math.atan2(ox, -oy) } } end
        end
    end
    return nil
end
-- The same, kept as long as the car does not move.
function Page._spot(self, uid, e, name, sides)
    local x, y = self.garage.port.pos(e)
    local at = self.at[uid]
    if not at or at.e ~= e or not x or away(at.x, at.y, x, y) > 0.1 or self.clock > at.till then
        at = { e = e, x = x or 0, y = y or 0, till = self.clock + 20 }
        self.at[uid] = at
    end
    if at[name] == nil then at[name] = self:_place(e, sides) or false end
    return at[name] or nil
end
local HOOD = { "front", "left", "right", "rear" }
-- No room at that wheel (a car or a wall beside it): at another one, and not before a door (seen in game on 30 Dec 2026).
local WHEEL = { fl = { "fl", "fr", "rl", "rr" }, fr = { "fr", "fl", "rr", "rl" }, rl = { "rl", "rr", "fl", "fr" }, rr = { "rr", "rl", "fr", "fl" } }
-- What is to be done on this car: { { name, work, sides }, ... }. d: its damage.
function Page.stages(d)
    local est, out = S.estimate(d), {}
    for _, l in ipairs(est.lines) do
        if l.kind == "e" then out[#out + 1] = { name = "engine", work = "engine", sides = { "front", "fl", "fr" } }
        elseif l.kind == "w" then
            for _, t in ipairs(d.tires) do out[#out + 1] = { name = t, work = "wheel", sides = WHEEL[t] } end
        else
            out[#out + 1] = { name = "body", work = "body", sides = ANY }
            out[#out + 1] = { name = "polish", work = "polish", sides = HOOD }
        end
    end
    -- Round the car: the hood, then each side. One against a wall is left out (spare).
    if #out == 0 and est.dirty then
        out[1] = { name = "clean", work = "clean", sides = HOOD }
        out[2] = { name = "washleft", work = "wash", sides = { "left" }, spare = true }
        out[3] = { name = "washright", work = "wash", sides = { "right" }, spare = true }
    end
    return out
end
-- only: with a wash corner and no Repair Station, the dirt is all there is to do.
function Page._repair(self, uid, e, c, only)
    local d = self:_damage(uid, e)
    if only then d = { dirt = d.dirt } end
    local est, done, stage, n, all = S.estimate(d), self.done[uid] or {}, nil, 0, {}
    for _, s in ipairs(S.stages(d)) do if not s.spare or done[s.name] or self:_spot(uid, e, s.name, s.sides) then all[#all + 1] = s end end
    for i, s in ipairs(all) do if not done[s.name] then stage, n = s, i break end end
    if not stage then
        if #all > 0 then self:_finished(uid, only) end            -- the last one is done
        return nil
    end
    -- A side against a wall: from any other one, and with no room at all the work is not kept from him.
    local at = self:_spot(uid, e, stage.name, stage.sides) or self:_spot(uid, e, "any", ANY)
    if not at then
        local x, y, z = self.garage.port.pos(e)
        at = { x = x, y = y, z = z + 0.3 }
    end
    local work, due = S.work(stage.work, at.side, at.low), S.due(est, self:has(uid))
    local q = self.quote
    local title = work.title .. (#all > 1 and " (" .. n .. " / " .. #all .. ")" or "")
    if due > 0 then title = q and q.uid == uid and self.clock <= q.till and "Pay " .. money(q.due) .. " and repair the car" or "Repair the car: see the price" end
    return { key = "garage:" .. uid .. ":" .. stage.name, id = c.place, kind = "car", title = title, x = at.x, y = at.y, z = at.z, stand = at.stand,
        -- The price is told from anywhere beside the car ; the work itself, where it is done.
        reach = due > 0 and 3.2 or at.stand and 1.6 or 3, seconds = work.seconds, any_height = true, steps = work,
        begin = function()
            if self.garage.port.occupied(e) then return false, S.say("people") end
            local ok, text = only, nil
            if not only then ok, text = self:_ask(uid) end
            if not ok then return false, text end
            -- Paid from beside the car just now: the work is done where it is, not where he stands (seen in game on 29 Dec 2026).
            if due > 0 and at.stand and S.NEXT[stage.name] then
                local px, py = self.garage.port.me()
                if px and away(px, py, at.stand.x, at.stand.y) > 1.6 then self.look = 0 return false, S.NEXT[stage.name] end
            end
            self.active = uid
            if stage.name == "engine" then self:_hood(e, true) end
            self:_aid(c, at, S.AID[stage.work])
            return true
        end,
        stop = function() self:_hood(nil) self:_aid(nil) self.active = nil end,
        finish = function()
            self:_hood(nil)
            self:_aid(nil)
            self.active, self.look = nil, 0
            if (stage.work == "clean" or stage.work == "wash") and self.port.rinse and n < #all then
                self.port.rinse(e, max(S.RINSE, d.dirt * (1 - n / #all)))
            end
            self.done[uid] = self.done[uid] or {}
            self.done[uid][stage.name] = true
            local after = all[n + 1]
            if after and S.NEXT[after.name] then self.tell(S.NEXT[after.name]) end
        end }
end
-- What is set down beside him for one work ; nil: it goes.
function Page._aid(self, c, at, a)
    local kit = self.o.kit
    if not kit or not kit.aid then return end
    local s = c and at and at.stand and a and self.garage:spot(c) or nil
    if not s then return kit:aid(nil) end
    -- fx, fy: the way he looks (to the car) ; along: to the middle of the car, whichever way that is.
    local fx, fy = -sin(at.stand.h), cos(at.stand.h)
    local ax, ay = fy, -fx
    if (s.x - at.x) * ax + (s.y - at.y) * ay < 0 then ax, ay = -ax, -ay end
    kit:aid({ model = a[1], x = at.x + ax * a[2] - fx * a[3], y = at.y + ay * a[2] - fy * a[3], z = s.z, h = at.stand.h + a[4] })
end
function Page._hood(self, e, open)
    if open then
        if self.port.hood(e, true) then self.hooded = e end
    elseif self.hooded then
        if self.garage.port.exists(self.hooded) then self.port.hood(self.hooded, false) end
        self.hooded = nil
    end
end
-- The car first, its parts after: cut in between, he has parts too many, never too few.
function Page._finished(self, uid, only)
    self.done[uid] = nil
    if only then self.garage:wash_done(uid) return end
    if not self.garage:repaired(uid) then return end
    if self:has(uid) ~= "" then
        local ok = self:_put(uid, nil)
        self.log("USED|" .. uid .. "|" .. (ok and "saved" or "not saved"))
    end
end
-- PAINT AND RIMS ------------------------------------------------------------------------------------------------------------------------------
-- As vcl_garage:colors, with more of them. nil and "wait": they are being read, ask again a moment later.
function Page.colors(self, uid, coat)
    local e, code = self:_car(uid, coat == 3 and "custom" or "paint")
    if not e then return nil, code end
    if coat == 3 and not self.garage.port.whole(e) then return nil, "no_rims" end
    local list, why = self.port.colors(e, coat)
    if why == "wait" then self.reading = self.reading or {} self.reading[uid * 4 + coat] = { uid, coat } end
    return list, why
end
-- His page is open: the colors are read behind it, a few at each tick, so that the lists are there when he opens them.
function Page.warm(self, uid)
    for coat = 1, 3 do self:colors(uid, coat) end
end
-- Anything lost with the coats of this preview: "livery", "lost", or nil.
function Page._lost(self, s)
    local gp = self.garage.port
    local now = gp.parts(s.e)
    if not now then return nil end
    local has, filled, picked, worst = {}, {}, {}, nil
    for _, i in ipairs(now) do has[i] = true filled[gp.slot(i) or 0] = true end
    for _, slot in ipairs(s.order) do picked[slot] = true end
    for _, i in ipairs(s.had) do
        local slot = gp.slot(i) or 0
        if not has[i] and not picked[slot] then
            self.log(string.format("LOST|%08X|slot=%08X|%s", i, slot, filled[slot] and "another came" or "empty"))
            if S.LIVERY[slot] then return "livery" end
            if not filled[slot] then worst = "lost" end
        end
    end
    return worst
end
-- The page of a car: what it needs, what the parts cost, and the order. The work itself is at the car. c: as in vcl_garage_pages.
function Page.page(self, c, uid)
    local UI, est, code = c.UI, self:quote_of(uid)
    if not est then return { UI.info("Repair", S.say(code)) } end
    if #est.lines == 0 then return { UI.info("Nothing to repair", est.dirty and "Only dirty. Cleaning is free, at the car." or "This car needs nothing.") } end
    local rows = {}
    for _, l in ipairs(est.lines) do
        rows[#rows + 1] = UI.info(l.name, string.find(est.has, l.kind, 1, true) and "You have the parts" or money(l.amount))
    end
    if est.due == 0 then
        rows[#rows + 1] = UI.info("Parts paid", "Repair it by hand, at the car.")
        return rows
    end
    rows[#rows + 1] = c.tag(UI.action("Order the parts: " .. money(est.due), function()
        UI.confirm("Order the parts?", "They wait for this car until you fit them.\n" .. money(est.due) .. " from BuckMe.", function(yes)
            if not yes then return end
            local ok, why = self:buy(uid, est.due)
            c.done(ok and S.SAY.kept or S.say(why))
        end)
    end), "primary")
    return rows
end
-- "Do the work": the look that is on the car now, with his own hands. true ; or false and why (the preview stays, but for a refusal of the car).
-- Without room beside the car it is paid and kept at once: true, "kept".
function Page.start(self, uid)
    local s = self.garage.session
    if not s or s.uid ~= uid then return false, "pick" end
    if self.spray then return true end
    if s.check or not self.seen or not self.seen.ok then return false, "wait" end
    local coats, changed = {}, false
    for _, slot in ipairs(s.order) do
        if s.now[slot] ~= s.was[slot] then coats[slot], changed = true, true end
    end
    if not changed then return false, "pick" end
    local bank = self.core.bank.balance()
    if bank < 0 then return false, "bank_busy" end
    if bank < require("vcl_garage").PRICE.respray then return false, "insufficient" end
    local gp, list = self.garage.port, {}
    if coats[gp.coat(1)] or coats[gp.coat(2)] then
        for _, side in ipairs({ "left", "front", "right" }) do
            local at = self:_place(s.e, { side })
            if at then list[#list + 1] = { name = "spray" .. side, work = "spray", at = at } end
        end
    end
    if s.wheels then
        local at = self:_place(s.e, { "fl", "fr", "rl", "rr" })
        if at then list[#list + 1] = { name = "rims", work = "rims", at = at } end
    end
    self.spray = { uid = uid, s = s, list = list, n = 1 }
    self.look = 0
    local where = {}
    for i, k in ipairs(list) do where[i] = string.format("%s %.2f %.2f", k.name, k.at.stand.x, k.at.stand.y) end
    self.log("START|" .. uid .. "|" .. #list .. "|" .. table.concat(where, "|"))
    if #list == 0 then return self:_paid() end
    return true
end
-- The bill, with the last gesture. "wait" (new rims are still being looked at): asked again by the tick.
function Page._paid(self)
    local ok, code = self.garage:confirm()
    if not ok and code == "wait" then return true, "wait" end
    self.spray, self.look = nil, 0
    self.log("LOOK|" .. tostring(ok) .. "|" .. tostring(code or "paid"))
    if ok then return true, "kept" end
    return false, code
end
function Page._painting(self)
    local p = self.spray
    local k = p.list[p.n]
    if not k then return nil end
    local work = S.work(k.work, k.at.side, k.at.low)
    return { key = "garage:" .. p.uid .. ":" .. k.name, id = "", kind = "car", title = work.title .. (#p.list > 1 and " (" .. p.n .. " / " .. #p.list .. ")" or ""),
        x = k.at.x, y = k.at.y, z = k.at.z, stand = k.at.stand, reach = 1.6, seconds = work.seconds, any_height = true, steps = work,
        begin = function()
            if self.garage.port.occupied(p.s.e) then return false, S.say("people") end
            return true
        end,
        finish = function()
            p.n, self.look = p.n + 1, 0
            local after = p.list[p.n]
            if after and S.NEXT[after.at.side] then self.tell(S.NEXT[after.at.side]) end
        end }
end
-- The nearest car of this garage the equipment can serve.
function Page._served(self, place, what, x, y)
    local best, cost = nil, S.HAND
    for uid, l in pairs(self.garage.live) do
        local c = self.garage:car(uid)
        if c and c.place == place and self:_car(uid, what) then
            local cx, cy = self.garage.port.pos(l.e)
            local d = cx and away(cx, cy, x, y) or cost
            if d < cost then best, cost = uid, d end
        end
    end
    return best
end

return require("vcl_memory").page("vcl_workshop_more", Page)
