-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL parking, the car he asks for: behind the short dark of any passage on foot, it is put before the gate with its nose to the street, and he
-- stands at its door. The same car, never another one: moved as a car that drives in, looked at, and put back where it was when it does not
-- stand there. A part of vcl_parking: called with its table once that one is complete. Common subset of Luau and Lua 5.1.

local Shell = require("vcl_shell")
local sin, cos, pi = math.sin, math.cos, math.pi

return function(P)

P.BESIDE = 0.75             -- metres from the side of the car to him

-- e: his car, on this level ; id: that of the parking. True, or false and a code of vcl_garage (G.SAY).
function P:_fetch(e, id)
    local pk, port, T = self.inside, self.o.port, self.o.travel
    if not pk or pk.id ~= id or pk.of or self.at ~= "level" or not pk.standing or not pk.plan.gate or not pk.plan.drive then return false, "no_gate" end
    if self.trip or self.catch or port.seated() or not port.alive() or not port.exists(e) then return false, "wait" end
    local x, y, z, h = self.o.plans.at(pk.plan, pk.frame, pk.plan.drive)
    local wide, long = port.size(e)
    wide, long = wide or 2, long or 4.8
    -- (as on arrival, but turned round: in a narrow garage it would have to be driven backwards)
    local to = { x = x, y = y, z = z, h = h + pi }
    local cars, people = port.near(2, x, y, z + 1, 9), port.near(1, x, y, z + 1, 9)
    if not cars or not people then return false, "wait" end
    local ground = self:_free(e, to, wide, long, cars, people)
    if not ground then return false, "gate" end
    to.z = ground
    -- At the door of the driver ; its other side when something is there.
    local stand = nil
    for _, side in ipairs({ -1, 1 }) do
        local far = side * (wide / 2 + P.BESIDE)
        local px, py = to.x + far * cos(to.h), to.y + far * sin(to.h)
        if not stand and not port.ray(to.x, to.y, ground + 1, px + side * 0.3 * cos(to.h), py + side * 0.3 * sin(to.h), ground + 1, e)
            and Shell.inside(pk.frame, pk.plan.w, pk.plan.d, px, py, pk.frame.z + 1, -0.3) then
            stand = { px, py, ground + Shell.STAND, to.h + side * pi / 2 }          -- (facing it: F takes the car before him)
        end
    end
    if not stand then return false, "gate" end
    local cx, cy, cz, ch = port.pos(e)
    if not cx then return false, "wait" end
    self.log("VCL|PARKING|FETCH|" .. pk.key)
    self:_walk_quiet(pk, stand, function()
        self:_drop(e, to)
        if self:_stood(e, to) then return end
        port.put(e, cx, cy, cz, ch)
        port.settle(e)
        self.log("VCL|PARKING|FETCH|" .. pk.key .. "|back on its place")
        self:_say("The car could not be moved. It is back where it was.")
    end)
    return true
end

local watch = P.watch
function P:watch(garage)
    watch(self, garage)
    if not garage.o then return end
    garage.o.fetch = function(e, id) return self:_fetch(e, id) end
    garage.o.alive = self.o.port.alive
end

end
