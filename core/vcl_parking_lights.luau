-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL parking lights: the lamps of a level wait low, come on round him as he arrives and goes along, and go down again behind him.
-- No lamp is added, and none is ever stronger than its look says (Data.LOOKS): only the strength of those that stand changes, by the call that
-- lights them already (props.glow). A few of them at a tick, and nothing at all once each is as it should be. What is let into the floor stays.
-- A part of vcl_parking: called with its table once that one is complete. Common subset of Luau and Lua 5.1.

local abs, min, max, sqrt = math.abs, math.min, math.max, math.sqrt

return function(P)

-- low: of the full strength ; near, far: metres from him where one comes on, and where it is left ; stay: seconds it is on after that ;
-- up, down: seconds from low to full and back ; at_once: lamps looked at in one tick.
P.LIGHTS = { low = 0.35, near = 9, far = 11, stay = 5, up = 0.9, down = 3, at_once = 4 }

local function shine(self, ob, k)
    local g = ob.it.glow
    ob.lit = k
    self.o.props.glow(ob.e, g[1] * k, g[2], g[3], g[4])
end

function P:_lights(dt)
    local up, W, S = self.up, self.o.props, P.LIGHTS
    local s = up and not up.of and up.standing and self.build.shells[up.id] or nil
    if not s or not W.glow then self.lamps = nil return end
    local L = self.lamps
    if not L or L.s ~= s or L.objs ~= s.objs or L.n ~= #s.objs then
        L = { s = s, objs = s.objs, n = #s.objs, list = {}, i = 0, clock = L and L.clock or 0 }
        for _, ob in ipairs(s.objs) do if ob.kind == "lamp" and ob.it.glow then L.list[#L.list + 1] = ob end end
        self.lamps = L
    end
    L.clock = L.clock + dt
    if #L.list == 0 then return end
    -- (he is not in it yet, or shut in its lift: they wait low)
    local x, y
    if self.inside == up and self.at == "level" then
        local z
        x, y, z = self.o.travel.where()
        if type(x) ~= "number" or type(z) ~= "number" or abs(z - up.frame.z) > 6 then x = nil end
    end
    for _ = 1, min(S.at_once, #L.list) do
        L.i = L.i % #L.list + 1
        local ob = L.list[L.i]
        local it = ob.it
        local far = x and sqrt((it.x - x) ^ 2 + (it.y - y) ^ 2) or math.huge
        if far < (ob.on and S.far or S.near) then ob.on = L.clock end
        if ob.on and L.clock - ob.on > S.stay then ob.on = nil end
        local want, since = ob.on and 1 or S.low, L.clock - (ob.at or L.clock)
        ob.at = L.clock
        if ob.lit == nil then
            -- (it came at its full strength ; nobody is there yet, or it was mended)
            if W.exists(ob.e) then shine(self, ob, want == 1 and x and up.lit and 1 or S.low) end
        elseif ob.lit ~= want and W.exists(ob.e) then
            local step = (1 - S.low) * since
            shine(self, ob, want > ob.lit and min(want, ob.lit + step / S.up) or max(want, ob.lit - step / S.down))
        end
    end
    -- (from now on a lamp that is made again comes back as bright as the others round him)
    if x then up.lit = true end
end

local level = P._level
function P:_level(dt)
    level(self, dt)
    local ok, err = pcall(self._lights, self, dt)
    if not ok and not self.unlit then
        self.unlit = true
        self.log("VCL|PARKING|ERROR|lights|" .. tostring(err))
    end
end

end
