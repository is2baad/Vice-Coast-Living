-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_blinds for where he is (a home, a door): in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local Windows = require("vcl_windows")
local Use = require("vcl_wall_use")
local B = require("vcl_blinds")
local max, min, floor, ceil = math.max, math.min, math.floor, math.ceil
local own = require("vcl_blinds")._near
local furnish, gather = own.furnish, own.gather
local Page = {}

-- The openings of a home ------------------------------------------------------------------------------------------------
-- The walls as vcl_shell walks them, the room on the left: start, direction, heading (degrees), in the frame of the home.
local function edges(w, d)
    return {
        f = { x = -w / 2, y = 0, dx = 1, dy = 0, yaw = 0 }, r = { x = w / 2, y = 0, dx = 0, dy = 1, yaw = 90 },
        b = { x = w / 2, y = d, dx = -1, dy = 0, yaw = 180 }, l = { x = -w / 2, y = d, dx = 0, dy = -1, yaw = 270 },
    }
end
-- text: the windows of the finish. Returns { { key, e (its wall), s, a, b (metres along the wall), kind, dress, area, sill }, ... }
function Page.openings(text, w, d)
    local out, all = {}, edges(w, d)
    for _, o in ipairs((Windows.fit(text, w, d))) do
        local k = Windows.KINDS[o.kind]
        local s = o.at
        if o.wall == "f" then s = o.at + w / 2 elseif o.wall == "b" then s = w / 2 - o.at elseif o.wall == "l" then s = d - o.at end
        out[#out + 1] = { key = o.wall .. string.format("%.2f", o.at == 0 and 0 or o.at), e = all[o.wall], s = s, a = s - k.width / 2, b = s + k.width / 2,
            kind = o.kind, dress = o.dress, sill = k.sill, area = k.width * ((k.head or Windows.HIGH) - k.sill) }
    end
    return out
end
-- The sheets of one opening made of this model: { { s (of the origin along the wall), n }, ... }, and the height of the
-- origin above the floor when it is lowered and when it is raised.
function Page.sheets(win, m, site)
    local size, out = m.x1 - m.x0, {}
    local a, b = win.a - 0.01, win.b + 0.01
    local n = max(1, ceil((b - a) / size - 1e-4))
    for k = 0, n - 1 do
        local from = n > 1 and a + k * (b - a - size) / (n - 1) or (a + b - size) / 2
        -- Turned to the room, the model's own x runs backwards along the wall.
        out[#out + 1] = { s = from + m.x1, n = B.OFF + k % 2 * B.LAYER }
    end
    local up = (win.sill > 0 and win.sill - B.UNDER or B.FLOOR) - m.low
    -- Never so short that light comes in over it, nor through a roof that is seen.
    local head = Windows.KINDS[win.kind].head
    if head and up + m.top < head then up = head - m.top end
    if site then up = min(up, Windows.HIGH - 0.01 - m.top) end
    return out, up, Windows.HIGH + 0.02 - m.foot
end
function Page.unpack(text)
    local out = {}
    if type(text) ~= "string" then return out end
    for key in string.gmatch(text, "[^;]+") do if string.match(key, "^[frbl]%-?%d%d?%.%d%d$") then out[key] = true end end
    return out
end
function Page.version(self, id) return self.homes[id] and self.homes[id].rev or 0 end
function Page.list(self, id) return self.homes[id] and self.homes[id].items or {} end
function Page.count(self, id) return #self:list(id) end
-- How much of the daylight of its windows still comes in, 0 to 1, by quarters. For the lamps, which burn stronger by day.
function Page.daylight(self, id)
    local s = self.homes[id]
    if not s or #s.list == 0 then return 1 end
    local all, open = 0, 0
    for _, win in ipairs(s.list) do all, open = all + win.area, open + win.area * (1 - win.k) end
    return floor(open / all * 4 + 0.5) / 4
end
-- A model the game does not make: the next one of the chain.
local function check(self, id, s)
    local p = self.runtime.active[id]
    if not p then return end
    local again = false
    for _, e in pairs(p.ents) do
        if (e.state == "invalid" or e.state == "failed") and not self.bad[e.model] and Use.given_up(p.ents, e.model) then
            self.bad[e.model], again = true, true
            self:_say("MODEL|refused|" .. e.model .. "|" .. e.state)
        elseif e.state == "live" and not self.told[e.model] then
            self.told[e.model] = true
            self:_say("MODEL|" .. e.model)
        end
    end
    if not again then return end
    for _, win in ipairs(s.list) do if win.sheet and self.bad[win.sheet.model] then furnish(self, s, win) end end
    gather(self, s)
end
Page.check = check

return require("vcl_memory").page("vcl_blinds_near", Page)
