-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_private_lift that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local Shell = require("vcl_shell")
local Windows = require("vcl_windows")
local Own = require("vcl_private_lift")
local Page = {}

-- A point of the room (across, deep) as its wall sees it: along it, and how far out of it.
local function seen(p, w, d, x, y)
    if p.wall == "f" then return x, y elseif p.wall == "b" then return x, d - y elseif p.wall == "l" then return y, x + w / 2 end
    return y, w / 2 - x
end
-- Do these points (a convex shape, in order) and the free place before the doorway cover each other?
local function meets(p, w, d, points)
    local q = {}
    for i, c in ipairs(points) do q[i] = { seen(p, w, d, c[1], c[2]) } end
    local rect = { { p.at - Own.HALF, 0 }, { p.at + Own.HALF, 0 }, { p.at + Own.HALF, Own.CLEAR }, { p.at - Own.HALF, Own.CLEAR } }
    local function apart(nx, ny)
        local a0, a1, b0, b1 = math.huge, -math.huge, math.huge, -math.huge
        for _, c in ipairs(q) do local v = c[1] * nx + c[2] * ny a0, a1 = math.min(a0, v), math.max(a1, v) end
        for _, c in ipairs(rect) do local v = c[1] * nx + c[2] * ny b0, b1 = math.min(b0, v), math.max(b1, v) end
        return a1 <= b0 + 0.02 or b1 <= a0 + 0.02
    end
    if apart(1, 0) or apart(0, 1) then return false end
    for i, c in ipairs(q) do
        local n = q[i % #q + 1]
        local ex, ey = n[1] - c[1], n[2] - c[2]
        local len = math.sqrt(ex * ex + ey * ey)
        if len > 1e-6 and apart(-ey / len, ex / len) then return false end
    end
    return true
end
-- Why the lift cannot be there in a room of w x d, or nil. windows: the text of the finish. walls (optional): the partitions, in the
-- frame of the home. boxes (optional): the furniture, { points = { { across, deep }, ... }, low, high (metres over the floor) }.
function Page.problem(p, w, d, windows, walls, boxes)
    if not p then return "unreadable" end
    local a, b, lo, hi = p.at - Own.HALF, p.at + Own.HALF, 0, d
    if p.wall == "f" or p.wall == "b" then lo, hi = -w / 2, w / 2 end
    if a < lo + Own.END - 0.0005 or b > hi - Own.END + 0.0005 then return "end" end
    if meets(p, w, d, { { -0.6, 0 }, { 0.6, 0 }, { 0.6, 1.2 }, { -0.6, 1.2 } }) then return "door" end
    for _, o in ipairs((Windows.fit(windows, w, d))) do
        local half = Windows.KINDS[o.kind].width / 2
        if o.wall == p.wall and o.at - half < b + Own.BESIDE - 0.0005 and o.at + half > a - Own.BESIDE + 0.0005 then return "window" end
    end
    for _, q in ipairs(walls or {}) do
        local dx, dy = q.x2 - q.x1, q.y2 - q.y1
        local len = math.sqrt(dx * dx + dy * dy)
        if len > 0.01 then
            local nx, ny = -dy / len * 0.05, dx / len * 0.05
            if meets(p, w, d, { { q.x1 + nx, q.y1 + ny }, { q.x2 + nx, q.y2 + ny }, { q.x2 - nx, q.y2 - ny }, { q.x1 - nx, q.y1 - ny } }) then return "partition" end
        end
    end
    for _, q in ipairs(boxes or {}) do
        if q.high > Own.LOW and q.low < Own.HIGH and meets(p, w, d, q.points) then return "furniture" end
    end
    return nil
end
-- Is he before it, looking at it? His distance and how far aside he looks ; nil: no.
function Page.before(f, x, y, z, h)
    local a, t, up = Shell.room(Shell.axes(f), x, y, z)
    if math.abs(a) > Own.REACH.aside or -t > Own.REACH.out or -t < 0 or math.abs(up - Shell.STAND) > 1.2 then return nil end
    local off = math.abs(((h or f.heading) - f.heading + math.pi) % (2 * math.pi) - math.pi)
    if off > Own.REACH.off then return nil end
    return math.sqrt(a * a + t * t), off
end
function Page.price(self, id) return self:has(id) and 0 or Own.PRICE end
function Page._problem(self, id, p)
    local h = self.o.home(id)
    if not h or not self.o.lift(id) then return "no_lift" end
    if h.place then return "ground" end
    return Own.problem(p, h.w, h.d, h.finish and h.finish.windows, self.o.walls(id), self.o.boxes(id))
end
-- A plan came in with this place, or with none (nil: what is bought stays, what was only wanted is forgotten).
-- Returns "placed" (it was his already), "wanted" (to be bought), or nil, and what to say.
function Page.plan(self, id, text)
    local state, was = self:_read(id)
    if state == "p" then return nil end
    if text == nil then
        if state == "w" then self:_write(id, nil) end
        return nil
    end
    local p = Own.parse(text)
    local why = self:_problem(id, p)
    if why then return nil, Own.SAY[why] end
    if self:has(id) then
        if was and state == "o" and Own.text(was) == Own.text(p) then return nil end
        local ok = self.o.core:set_data(id, Own.KEY, "o;" .. Own.text(p), true)
        if not ok then return nil, "The Private Lift could not be moved: the game could not save." end
        self.log("VCL|LIFT|MOVED|" .. id .. "|" .. Own.text(p))
        if self.o.changed then self.o.changed(id) end
        return "placed"
    end
    if not self.o.core:set_data(id, Own.KEY, "w;" .. Own.text(p)) then return nil, "The Private Lift could not be noted: no room left in the save." end
    return "wanted"
end
-- He says yes. Returns true, or false and what to say. Nothing is taken unless the place is good and the save says what is paid.
function Page.buy(self, id)
    local state, p = self:_read(id)
    local pay = self.o.pay()
    if state ~= "w" then return false, "There is no Private Lift to pay for here." end
    if not pay then return false, "The bank is not available. Nothing was paid." end
    local why = self:_problem(id, p)
    if why then return false, Own.SAY[why] .. " Nothing was paid." end
    local full = self.o.full and self.o.full(id)
    if full then return false, full .. " Nothing was paid." end
    local place = Own.text(p)
    local ticket = pay:ticket()
    if not self:_write(id, "p" .. ticket .. ";" .. place) then
        self:_write(id, "w;" .. place)
        return false, pay.say("save_failed")
    end
    local ok, code = pay:take("lift", id, Own.PRICE, "lift:" .. place, ticket)
    -- (taken: the ticket already says so in the save ; should this last word not be written, the next load reads it)
    self:_write(id, (ok and "o;" or "w;") .. place)
    if not ok then return false, pay.say(code) end
    self.log("VCL|LIFT|BOUGHT|" .. id .. "|" .. place .. "|" .. Own.PRICE)
    if self.o.changed then self.o.changed(id) end
    return true
end

return require("vcl_memory").page("vcl_private_lift_more", Page)
