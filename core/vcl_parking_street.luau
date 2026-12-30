-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL parking, a car and the ground: held over a spot, let go there, looked at ; and the first free spot of the street at the
-- entrance of a parking. A part of vcl_parking, apart because of the size of its file: called with its table, it adds to it.
-- Common subset of Luau and Lua 5.1.

local sin, cos, abs, sqrt = math.sin, math.cos, math.abs, math.sqrt
local function flat(ax, ay, bx, by) return sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end

return function(P)

-- Where else a car may stand in the street, from the access: across and ahead of it.
P.SPOTS = { { 0, 3 }, { 3.2, 0 }, { -3.2, 0 }, { 6.5, 0 }, { -6.5, 0 }, { 0, -6.5 }, { 13, 0 }, { -13, 0 } }
-- Where a car comes out: at the entrance ; before the door of a house, its nose to the street (vcl_house_garage).
function P.out_of(pk) return pk.site.out or pk.site.access end

-- Does the floor answer under its four corners, near height z?
function P:_floor(e, x, y, z, h, within)
    local w, l = nil, nil
    if e then w, l = self.o.port.size(e) end
    w, l = (w or 1.9) * 0.35, (l or 4.6) * 0.35
    for _, k in ipairs({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
        local a, t = k[1] * w, k[2] * l
        local px, py = x + a * cos(h) - t * sin(h), y + a * sin(h) + t * cos(h)
        local _, _, g = self.o.port.ray(px, py, z + 1.6, px, py, z - 1.2, e)
        if not g or abs(g - z) > (within or 0.3) then return false end
    end
    return true
end
-- Held over a spot, in the dark.
function P:_over(e, s, up)
    self.o.port.hold(e, true)
    self.o.port.put(e, s.x, s.y, s.z + (up or 1), s.h)
    pcall(self.o.travel.collide, s.x, s.y, s.z)
end
-- And let go there.
function P:_drop(e, s)
    local port = self.o.port
    port.hold(e, false)
    port.put(e, s.x, s.y, s.z + 1, s.h)
    port.settle(e)
    port.start(e)
end
function P:_stood(e, s)
    local port = self.o.port
    local x, y, z = port.pos(e)
    return x ~= nil and flat(x, y, s.x, s.y) < 2.5 and z - s.z > -0.3 and z - s.z < 2.2 and port.upright(e)
end
-- Is this spot of the street free for a car of w x l? Its height when it is.
function P:_free(e, s, w, l, cars, people)
    local port = self.o.port
    local _, _, g = port.ray(s.x, s.y, s.z + 2.6, s.x, s.y, s.z - 2, e)
    if not g or abs(g - s.z) > 1.5 or not self:_floor(e, s.x, s.y, g, s.h, 0.6) then return nil end
    local fx, fy, rx, ry = -sin(s.h), cos(s.h), cos(s.h), sin(s.h)
    local function at(a, t) return s.x + rx * a + fx * t, s.y + ry * a + fy * t end
    for _, k in ipairs({ { 0, l / 2, 0, -l / 2 }, { w / 2, l * 0.4, -w / 2, l * 0.4 }, { w / 2, 0, -w / 2, 0 }, { w / 2, -l * 0.4, -w / 2, -l * 0.4 } }) do
        local ax, ay = at(k[1], k[2])
        local bx, by = at(k[3], k[4])
        if port.ray(ax, ay, g + 0.9, bx, by, g + 0.9, e) then return nil end
    end
    local function on(q, long, wide)
        local dx, dy = q.x - s.x, q.y - s.y
        return abs(q.z - g) < 3.5 and abs(dx * fx + dy * fy) < l / 2 + long and abs(dx * rx + dy * ry) < w / 2 + wide
    end
    -- (one that drives is somewhere else by the time his is put down: seen in game on 29 Dec 2026, his car on the roof of another)
    for _, q in ipairs(cars) do
        local v = q.e ~= e and port.speed(q.e) or 0
        local far = v > 1 and v < 60 and math.min(15, v * 1.5) or 0
        -- (where it will be, straight on: one that goes by in the next lane, or away, is in nobody's way)
        for k = 0, q.e ~= e and math.ceil(far / 2.5) or -1 do
            local a, h = math.min(far, k * 2.5), q.h or 0
            if on({ x = q.x - sin(h) * a, y = q.y + cos(h) * a, z = q.z }, 2.6, far > 0 and 2.5 or 1.5) then return nil end
        end
    end
    for _, q in ipairs(people) do if on(q, 0.9, 0.7) and not port.riding(q.e) then return nil end end
    return g
end
-- The first free spot of the street, or nil ; then whether the street answered at all.
function P:_spot(pk, e)
    local port, a = self.o.port, P.out_of(pk)
    -- (lists of what is there are dear: five times a second)
    if self.clock < (self.spot_at or 0) then return nil, false end
    self.spot_at = self.clock + 0.2
    if not port.ray(a.x, a.y, a.z + 2.6, a.x, a.y, a.z - 2, e) then return nil, false end
    local cars, people = port.near(2, a.x, a.y, a.z, 22), port.near(1, a.x, a.y, a.z, 22)
    if not cars or not people then return nil, false end
    local w, l = port.size(e)
    w, l = (w or 2) + 0.2, (l or 5) + 0.3
    -- As the cars of the map stand there ; then the next best places of the building ; then beside the first.
    local h, list = a.h, { a }
    for _, s in ipairs(pk.site.spare or {}) do list[#list + 1] = s end
    list[#list + 1] = pk.site.lane
    for _, k in ipairs(P.SPOTS) do
        list[#list + 1] = { x = a.x + k[1] * cos(h) - k[2] * sin(h), y = a.y + k[1] * sin(h) + k[2] * cos(h), z = a.z, h = h }
    end
    for _, s in ipairs(list) do
        local g = self:_free(e, s, w, l, cars, people)
        if g then return { x = s.x, y = s.y, z = g, h = s.h }, true end
    end
    return nil, true
end

end
