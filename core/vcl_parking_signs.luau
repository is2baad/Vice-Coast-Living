-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL parking signs: the number of each place of his and the name of the car it is for, drawn over the end of the place. No model is a floor
-- marking short enough for a place, so nothing is built: it is drawn in the world, as the prompts are.
-- All of his for a moment when he comes in ; then, on foot, the ones he is beside ; at the wheel, the free ones and the one of this car.
-- Few letters: the screen is shared by all the mods (S.LETTERS). Common subset of Luau and Lua 5.1.

local S = {}
S.__index = S

-- show: seconds they are all there on arrival, the last of them to fade ; foot, wheel: metres, and how many at most ; up: over the floor ;
-- fresh: seconds between two looks at the records ; long: letters of a name.
S.SHOW, S.FADE = 7, 1.2
S.FOOT, S.WHEEL, S.ALL = { 5, 2 }, { 12, 4 }, { 40, 8 }
S.UP, S.FRESH, S.LONG, S.LETTERS = 2.05, 0.6, 20, 100
S.PLATE, S.INK, S.SOFT = { 14, 16, 22, 0.78 }, { 255, 255, 255, 1 }, { 255, 206, 110, 1 }

local floor, max, min, sin, cos, sqrt = math.floor, math.max, math.min, math.sin, math.cos, math.sqrt

-- o: parking (vcl_parking) ; garage() -> vcl_garage or nil ; where() -> x, y, z ; seated() -> bool ; project(x, y, z) -> 0..1, 0..1 or nil
function S.new(o) return setmetatable({ o = o, clock = 0, came = 0, list = {}, read = -1 }, S) end

local function cut(text)
    if #text <= S.LONG then return text end
    return (string.gsub(string.sub(text, 1, S.LONG - 1), "[%s%-]+$", "")) .. "."
end
-- { { n, text, free, uid, x, y, z }, ... } of the places of his in this level.
function S:_read(pk)
    local g, out = self.o.garage(), {}
    if not g or not g.bays then return out end
    local bays = g:bays(pk.id)
    for _, s in ipairs(pk.spots or {}) do
        local b = bays[s.n]
        if b and (b.state == "yours" or b.state == "free" or b.tenant) then
            local c = b.car and g:car(b.car) or nil
            local d = max(0, (s.l or 5) / 2 - 0.4)
            out[#out + 1] = { n = s.n, uid = b.car, free = b.state == "free", text = c and cut(g:title(c)) or b.tenant and "Let" or "Free",
                x = s.x - sin(s.h) * d, y = s.y + cos(s.h) * d, z = s.z + S.UP }
        end
    end
    return out
end
-- What is shown now, the nearest first: { sign, ... }, and how clear all of them are.
function S:pick(dt)
    self.clock = self.clock + (dt or 0)
    local p = self.o.parking
    local pk = p.inside
    if not pk or pk.of or p.at ~= "level" then self.pk = nil return nil end
    if self.pk ~= pk then self.pk, self.came, self.read = pk, self.clock, -1 end
    if self.read < 0 or self.clock - self.read >= S.FRESH then self.read, self.list = self.clock, self:_read(pk) end
    local x, y, z = self.o.where()
    if type(x) ~= "number" or type(z) ~= "number" then return nil end
    local since, seated = self.clock - self.came, self.o.seated()
    local all = since < S.SHOW
    local rule = all and S.ALL or seated and S.WHEEL or S.FOOT
    local mine = nil
    if seated and not all then
        local g = self.o.garage()
        if g and g.driving then mine = select(2, g:driving()) end
    end
    local out = {}
    for _, k in ipairs(self.list) do
        local d = sqrt((k.x - x) ^ 2 + (k.y - y) ^ 2)
        if d < rule[1] and math.abs(k.z - S.UP - z) < 3 and (all or not seated or k.free or k.uid ~= nil and k.uid == mine) then
            k.d = d
            out[#out + 1] = k
        end
    end
    table.sort(out, function(a, b) return a.d < b.d or a.d == b.d and a.n < b.n end)
    for i = #out, rule[2] + 1, -1 do out[i] = nil end
    return out, all and min(1, since / 0.4, (S.SHOW - since) / S.FADE) or 1
end
function S:draw(D, dt)
    local list, alpha = self:pick(dt)
    if not list or #list == 0 or not (D.text and D.round_rect and D.measure) then return 0 end
    local W, H, left = D.width(), D.height(), S.LETTERS
    for _, k in ipairs(list) do
        local sx, sy = self.o.project(k.x, k.y, k.z)
        local no = tostring(k.n)
        if sx and sx > 0.02 and sx < 0.98 and sy > 0.02 and sy < 0.9 and left >= #no + #k.text then
            left = left - #no - #k.text
            -- (smaller when it is far, never too small to be read)
            local size = floor(max(13, min(20, 24 - k.d * 0.9)) + 0.5)
            local a = max(0, alpha)
            local wn, wt = D.measure(no, size, "heavy"), D.measure(k.text, size - 3, "bold")
            local w, h = wn + wt + 30, size + 12
            local x, y = sx * W - w / 2, sy * H - h / 2
            local p, i, s = S.PLATE, S.INK, k.free and S.SOFT or S.INK
            D.round_rect(x, y, w, h, 7, { p[1], p[2], p[3], p[4] * a })
            D.text(no, x + 10, y + 6, { size = size, face = "heavy", color = { i[1], i[2], i[3], a } })
            D.text(k.text, x + 20 + wn, y + 7.5, { size = size - 3, face = "bold", color = { s[1], s[2], s[3], a * 0.95 } })
        end
    end
    return S.LETTERS - left
end

return S
