-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL garage, what is done to a parked car: colors, rims and other parts seen on it before they are paid, repairs by hand or paid. Part of
-- vcl_garage (its functions are G's), in a file of its own. Logic only. Common subset of Luau and Lua 5.1.
local min, sqrt, huge = math.min, math.sqrt, math.huge
local function away(ax, ay, az, bx, by, bz) return sqrt((ax - bx) ^ 2 + (ay - by) ^ 2 + (az - bz) ^ 2) end

return function(G)

-- PAINT STATION -----------------------------------------------------------------------------------------------------------------------------
-- self.session: a preview, of paint, of wheels or of both. Nothing of it is saved until it is paid.
--   { uid, e, was = { [slot] = part or 0 }, now = { [slot] = part }, order = { slot, ... }, had = every part before it ;
--     wheels = true when it changes them ; check = seconds since the last ones, until they are seen on it }
-- what: the station it takes ; nil: a preview is under way, it was asked for then.
-- A station serves every car of its garage ; a workshop bay, the car that stands on it and no other.
function G:station(c, what)
    local g, s = self.d.garages[c.place], self:spot(c)
    if not g then return false end
    return g[what] == true or g.workshop == true and s ~= nil and s.t == "workshop" and (what == "repair" or what == "paint" or what == "custom")
end
function G:_paintable(uid, what)
    local ok, code = self:able()
    if not ok then return nil, code end
    local c, l = self:car(uid), self.live[uid]
    if not c then return nil, "none" end
    if not self.d.garages[c.place] or what and not self:station(c, what) then return nil, "station" end
    if c.at ~= "i" or not l or not l.e or l.step or not self.port.exists(l.e) then return nil, "away" end
    if self.port.mine(l.e) then return nil, "inside" end
    if self.port.occupied(l.e) then return nil, "people" end
    local x, y, z = self.port.pos(l.e)
    local mx, my, mz = self.port.me()
    if not x or not mx or away(x, y, z, mx, my, mz) > 25 then return nil, "away" end
    return l.e, c
end
function G:at_hand(uid, what) return self:_paintable(uid, what) end
-- His nearest parked car within 6 m: its number and itself, or nil. place: of this garage only.
function G:near_car(place)
    local mx, my, mz = self.port.me()
    local best, cost = nil, 6
    for _, c in ipairs(mx and self:ready() and self:cars(place) or {}) do
        local l = self.live[c.uid]
        if c.at == "i" and l and l.e and not l.step and self.port.exists(l.e) then
            local x, y, z = self.port.pos(l.e)
            local d = x and away(x, y, z, mx, my, mz) or huge
            if d < cost then best, cost = c.uid, d end
        end
    end
    return best, best and self.live[best].e
end
-- coat: 1 the body, 2 the second color (Paint Station), 3 the rims (Basic Customization). { { name, part, r, g, b }, ... }, or nil and why.
function G:colors(uid, coat)
    local e, code = self:_paintable(uid, coat == 3 and "custom" or "paint")
    if not e then return nil, code end
    if coat == 3 and not self.port.whole(e) then return nil, "no_rims" end
    return self.port.colors(e, coat)
end
-- The rims this car can have: { { name, part }, ... }, or nil and why.
function G:rims(uid)
    local e, code = self:_paintable(uid, "custom")
    if not e then return nil, code end
    return self.port.rims(e)
end
function G:preview(uid, coat, part)
    local e, code = self:_paintable(uid, coat == 3 and "custom" or "paint")
    if not e then return false, code end
    if coat == 3 and not self.port.whole(e) and not (self.session and self.session.uid == uid) then return false, "no_rims" end
    return self:_try(uid, e, self.port.coat(coat), part, coat == 3)
end
function G:preview_rim(uid, part)
    local list, code = self:rims(uid)
    if not list then return false, code end
    for _, r in ipairs(list) do if r.part == part then return self:_try(uid, self.live[uid].e, self.port.RIM, part, true) end end
    return false, "no_rims"
end
-- Any part the game itself lists for this car, in the slot of the part. what: the station it takes.
function G:preview_part(uid, part, what)
    local e, code = self:_paintable(uid, what or "custom")
    if not e then return false, code end
    local slot = self.port.offered(e, part)
    if not slot then return false, "refused" end
    return self:_try(uid, e, slot, part, true)
end
function G:_try(uid, e, slot, part, wheels)
    local s = self.session
    if s and s.uid ~= uid then self:cancel() s = nil end
    if self.live[uid].mend or s and s.check then return false, "wait" end     -- the last one still goes on, or comes off
    if not s then
        local had = self.port.parts(e)
        if not had then return false, "unread" end
        s = { uid = uid, e = e, was = {}, now = {}, order = {}, had = had }
        self.session = s
        self:_note()                                        -- first: a script that stops here finds it again
    end
    if s.was[slot] == nil then s.was[slot], s.order[#s.order + 1] = self.port.current(e, slot), slot end
    self.port.put(e, part)
    s.now[slot] = part
    if wheels then s.wheels, s.check = true, 0 end
    return true
end
-- That the game offers a part does not say that the car is whole with it. So, whatever the car: the seven wheel slots are
-- filled, what was picked is there, and no other part of the car went.
function G:_fits(s)
    local port = self.port
    if not port.whole(s.e) then return false end
    for _, slot in ipairs(s.order) do if port.current(s.e, slot) ~= s.now[slot] then return false end end
    local has = {}
    local list = port.parts(s.e)
    if not list then return false end
    for _, i in ipairs(list) do has[i] = true end
    for slot, i in pairs(s.was) do if s.now[slot] ~= nil then has[i] = true end end
    for _, i in ipairs(s.had) do if not has[i] then return false end end
    return true
end
-- What came off with a preview that was undone is put back, a few parts at each look. Without m.want: as in its record.
function G:_mend(uid, l)
    local m = l.mend
    if self.d.order then return end                         -- what is paid is not in the record yet
    local how = m.want and "ok" or self.store:look(self:car(uid))
    if how == "lost" then l.mend = nil end                  -- (nobody knows its parts)
    if how ~= "ok" then return end
    local off, on, n = self.port.compare(l.e, m.want or G.unpack(self:car(uid).items))
    m.n = m.n + 1
    if off and n == 0 or m.n > G.ROUNDS then
        l.mend = nil
        if n ~= 0 then self:_lacks(self:car(uid)) end       -- (what the game does not take stays remembered)
        self:_note()
        if m.n > 1 then self.log("MENDED|" .. uid .. "|differences=" .. tostring(n)) end
        return
    end
    for i = 1, min(#(on or {}), G.BATCH * 4) do self.port.put(l.e, on[i]) end
    for i = 1, min(#(off or {}), G.BATCH * 4) do self.port.take_off(l.e, off[i]) end
end
-- Everything as it was.
function G:cancel()
    local s = self.session
    if not s then return end
    self.session = nil
    if not self.port.exists(s.e) then                       -- the game took it away as it was: looked at when it is back
        self.undo[s.uid] = true
        return
    end
    for _, slot in ipairs(s.order) do
        local part = s.was[slot]
        if s.now[slot] ~= part then
            if part ~= 0 then self.port.put(s.e, part) else self.port.take_off(s.e, s.now[slot]) end
        end
    end
    local l = self.live[s.uid]
    if l and l.e == s.e then
        l.mend = { want = s.had, n = 0 }
        self:_mend(s.uid, l)
    end
    self:_note()
    self.log("PREVIEW|" .. s.uid .. "|undone")
end
function G:confirm()
    local s = self.session
    if not s then return false, "same" end
    local e, c = self:_paintable(s.uid)
    if not e then self:cancel() return false, c end
    if s.check then return false, "wait" end
    if s.wheels and not self:_fits(s) then self:cancel() return false, "refused" end
    local off, on, items = {}, {}, G.unpack(c.items)
    for _, slot in ipairs(s.order) do
        local part = s.now[slot]
        if part ~= s.was[slot] then
            if self.port.current(e, slot) ~= part then self:cancel() return false, "color" end      -- the game did not take it
            local old = nil                                 -- what the record has there, were it not what the car wore
            for _, i in ipairs(items) do if self.port.slot(i) == slot then old = i end end
            off[#off + 1] = old and G.pack({ old }) or G.NONE
            on[#on + 1] = G.pack({ part })
        end
    end
    if #on == 0 then return false, "same" end
    local kept = c.items                                    -- room for it in the save is looked at before it is paid
    c.items = G.swapped(c.items, table.concat(off), table.concat(on))
    local room, full = self.store:fits(self.d, c)
    c.items = kept
    if not room then self:cancel() return false, full end
    local ok, code = self:_order({ place = c.place, what = "respray", uid = s.uid, off = table.concat(off), on = table.concat(on) }, G.PRICE.respray, self:home(c.place))
    if not ok then self:cancel() return false, code end
    self.session = nil
    self:_note()
    return true
end

-- REPAIR STATION ------------------------------------------------------------------------------------------------------------------------------
-- What there is to do by hand, for vcl_handwork: a damaged or dirty car on its place, with him beside it. Looked at every G.STEP,
-- and given with a word that changes when it does (vcl_letting keeps the list of the hands).
function G:works()
    local list = self.d and self.gen == self.core.gen and self.work or {}
    return list, list[1] and list[1].key or ""
end
function G:tasks()
    local out = {}
    if not self:ready() or self.broken then return out end
    local mx, my, mz = self.port.me()
    for uid, l in pairs(self.live) do
        local c = self:car(uid)
        local g = c and self.d.garages[c.place]
        if mx and g and g.repair and c.at == "i" and l.e and not l.step and not self.session then
            local x, y, z, h = self.port.pos(l.e)
            if x and away(x, y, z, mx, my, mz) < 6 and not self.port.dead(l.e) and (c.state.engine or self.port.hurt(l.e, true)) then
                -- At the front of the car, facing it.
                local _, long = self.port.size(l.e)
                local fx, fy = -math.sin(h), math.cos(h)
                long = (long or 4.8) / 2
                local steps = require("vcl_memory").part("vcl_repair_steps").of.car
                out[#out + 1] = { key = "garage:" .. uid, id = c.place, kind = "car", title = "Repair the car", x = x + fx * long, y = y + fy * long, z = z + 0.3,
                    reach = 1.5, seconds = 14, h = h + math.pi, any_height = true, steps = steps,
                    begin = function() if self.port.occupied(l.e) then return false, G.SAY.people end return true end,
                    finish = function() self:repaired(uid) end }
            end
        end
    end
    return out
end
function G:repaired(uid)
    local c, l = self:car(uid), self.live[uid]
    if not c or not l or not l.e or l.step or not self.port.exists(l.e) then return false end
    self.port.fix(l.e)
    l.base, l.fresh = nil, nil
    local state = G.washed(c.state)
    if not self:_set(c, { state = state, clash = c.clash }) then c.state, self.later[c.block] = state, true end
    self.log("REPAIRED|" .. uid)
    if self.o.say then self.o.say("The car is like new.") end
    return true
end
-- The same, paid: amount in whole dollars, as the workshop told him. Its order is in the save: cut anywhere, it is paid once or not at all, and
-- what is paid is done.
function G:pay_repair(uid, amount)
    local e, c = self:_paintable(uid, "repair")
    if not e then return false, c end
    if type(amount) ~= "number" or amount % 1 ~= 0 or amount < 1 or amount > G.FIX then return false, "bad_bill" end
    if self.session then return false, "wait" end
    local ok, code = self:_order({ place = c.place, what = "fix", uid = uid }, amount, self:home(c.place))
    if not ok then return false, code end
    self.log("REPAIRED|" .. uid .. "|" .. amount)
    return true
end

end
