-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL parking ways: the passages between the parking, the lobby and the home, less abrupt.
-- The lift is called by itself when he walks up to it from afar: its doors are open when he gets there. Not when he comes out of it, nor when he
-- only stands near it: he has to have been away first. The key still calls it, as before.
-- The door of a private garage is heard: its handle when the picture goes dark, the leaf shutting when it comes back.
-- A part of vcl_parking: called with its table once that one is complete. Common subset of Luau and Lua 5.1.

local Lift = require("vcl_lift")
local Shell = require("vcl_shell")

return function(P)

-- far: metres from the doorway where he has been away ; call: metres where it is called ; aside: from its middle ; jump: metres in one tick
-- that nobody walks: he was moved there by a passage.
P.WAYS = { far = 7, call = 5, aside = 3, jump = 1 }

function P:_ahead(pk, x, y, z)
    local W, a = P.WAYS, self.ahead
    if not a or a.pk ~= pk then a = { pk = pk, x = x, y = y } self.ahead = a end
    local step = math.sqrt((x - a.x) ^ 2 + (y - a.y) ^ 2)
    a.x, a.y = x, y
    if step > W.jump then a.away = nil end
    local far = math.sqrt((x - pk.cabin.x) ^ 2 + (y - pk.cabin.y) ^ 2)
    if far > W.far then a.away = true return end
    if not a.away or far > W.call then return end
    local across, deep, up = Shell.room(Shell.axes(pk.cabin), x, y, z)
    if math.abs(across) > W.aside or deep > 0 or math.abs(up) > 3 then return end
    a.away = nil
    if self.lift:shut() and self:_cabin_whole(pk.of or pk) then self.lift:ring() end
end

local within = P._within
function P:_within(dt, x, y, z, h)
    within(self, dt, x, y, z, h)
    local pk = self.inside
    if self.trip or not pk or not pk.cab or not pk.cabin or self.at ~= "level" or self.o.port.seated() then self.ahead = nil return end
    self:_ahead(pk, x, y, z)
end

local walk = P._walk
P._walk_quiet = walk        -- (he is moved, by no door)
function P:_walk(pk, to, done)
    local sound = pk and pk.house and self.o.port.sound
    if not sound then return walk(self, pk, to, done) end
    local x, y, z = self.o.travel.where()
    if type(x) == "number" then sound("door-handle", x, y, z) end
    walk(self, pk, to, function()
        sound("door-close", to[1], to[2], to[3])
        if done then done() end
    end)
end

end
