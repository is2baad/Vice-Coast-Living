-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_workshop_kit that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local K = require("vcl_workshop_kit")
local own = require("vcl_workshop_kit")._own
local away = own.away
local Page = {}

-- Is this strip free? Its middle, its heading (along the place), its floor.
function Page._free(self, p, s, x, y)
    local ray, fx, fy = self.o.ray, -math.sin(s.h), math.cos(s.h)
    local function at(a, b) return x + fx * a + fy * b, y + fy * a - fx * b end
    if away(x, y, p.x, p.y) < 2.5 then return false end                                   -- the door of the home
    for _, t in ipairs(p.spots) do
        local along, across = self.o.garage.port.within(t, x, y)
        if along < 3.1 + K.LONG and across < 1.3 + K.DEEP then return false end        -- another place, or this one
    end
    for _, q in ipairs({ { 0, 0 }, { K.LONG, K.DEEP }, { K.LONG, -K.DEEP }, { -K.LONG, K.DEEP }, { -K.LONG, -K.DEEP } }) do
        local cx, cy = at(q[1], q[2])
        local _, _, g = ray(cx, cy, s.z + 1.8, cx, cy, s.z - 0.8)
        if not g or math.abs(g - s.z) > K.FLAT then return false end
    end
    for _, up in ipairs({ 0.35, 1.0 }) do
        for _, q in ipairs({ { K.LONG, K.DEEP, -K.LONG, -K.DEEP }, { K.LONG, -K.DEEP, -K.LONG, K.DEEP }, { K.LONG, 0, -K.LONG, 0 } }) do
            local ax, ay = at(q[1], q[2])
            local bx, by = at(q[3], q[4])
            if ray(ax, ay, s.z + up, bx, by, s.z + up) then return false end
        end
    end
    return true
end
function Page._strip(self, p)
    for _, s in ipairs(p.spots) do
        for _, out in ipairs(K.OUT) do
            for _, side in ipairs({ 1, -1 }) do
                local x, y = s.x + math.cos(s.h) * out * side, s.y + math.sin(s.h) * out * side
                if self:_free(p, s, x, y) then return { x = x, y = y, z = s.z, h = s.h, side = side } end
            end
        end
    end
    return nil
end
function Page._find(self, q)
    local props, claims = self.o.props, self.o.claims
    local e = props.find(q.model, q.x, q.y, q.z, K.FIND)
    if e and claims and claims:theirs(e, self.owner, q.model, props.where, q.x, q.y, q.z) then return nil end
    return e
end
function Page._sweep(self, dt)
    local props, claims = self.o.props, self.o.claims
    for i = #self.late, 1, -1 do
        local q = self.late[i]
        q.till = q.till - dt
        q.e = q.e or self:_find(q)
        local gone = false
        if q.e then
            if props.exists(q.e) then props.delete(q.e) end
            gone = not props.exists(q.e)
            if gone and claims then claims:free(q.e, self.owner) end
        end
        if gone or q.till <= 0 then
            if claims then claims:done(q) end
            table.remove(self.late, i)
        end
    end
end
function Page.clear(self)
    local set = self.set
    self.set = nil
    for _, q in ipairs(set and set.list or {}) do
        if q.e or q.asked then
            q.till = K.LATE
            self.late[#self.late + 1] = q
        end
    end
    self:_sweep(0)
end
function Page._put(self, q, dt)
    local props, claims = self.o.props, self.o.claims
    if q.e then
        if props.exists(q.e) then return end
        if claims then claims:free(q.e, self.owner) end
        q.e, q.asked = nil, nil
    end
    if q.given_up then return end
    local e = self:_find(q)                                  -- also one that a script stopped in the middle left there
    if e then
        q.e, q.asked = e, nil
        if claims then claims:done(q) claims:take(e, self.owner) end
        if props.solid then props.solid(e, false) end
        props.freeze(e, true)
        props.place(e, q.x, q.y, q.z, q.h)
        return
    end
    if q.asked then
        q.asked = q.asked - dt
        if q.asked > 0 then return end
        q.asked = nil
    end
    if q.tries >= K.TRIES or not props.valid(q.model) then
        q.given_up = true
        if claims then claims:done(q) end
        self.log("VCL|WORKSHOP|MISSING|" .. q.model)
        return
    end
    q.tries = q.tries + 1
    if props.request(q.model, q.x, q.y, q.z) then
        q.asked = K.WAIT
        if claims then claims:ask(q, self.owner, q.model, q.x, q.y, q.z) end
    end
end
-- One more piece, beside a work by hand and only for its time (the jack at a wheel, a bucket): { model, x, y, z, h } ; nil: it goes.
function Page.aid(self, q)
    local was = self.help
    self.help = q and { model = q.model, x = q.x, y = q.y, z = q.z, h = q.h, tries = 0 } or nil
    if was and (was.e or was.asked) then
        was.till = K.LATE
        self.late[#self.late + 1] = was
        self:_sweep(0)
    end
    if q then self:_put(self.help, 0) end
end

return require("vcl_memory").page("vcl_workshop_kit_more", Page)
