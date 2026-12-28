-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL weather: no rain in the living room. A home at a door is a room of ours in the open air: the game lets its rain fall
-- through the ceiling, wets the floor and turns the light green (seen in game, 27 Dec 2026). While the player is in, a rain
-- gives way to a cloudy sky ; when he leaves, the weather he came with is back and goes on by itself.
-- SET_RAIN does nothing in this build (VISE's guide, checked in game): only the weather itself stops it.
-- Pure: no native here, so it is tested outside the game.
-- o.port { rain() -> 0..1 ; now() -> the weather that comes (a number) ; set(weather) ; free() ; dry = the number of W.DRY } ; o.log

local W = {}
W.__index = W
W.EVERY = 0.5       -- seconds between two looks
W.WET = 0.02        -- a rain weaker than this is not seen
W.DRY = "clouds"
W.FAULTS = 3
W.AGAIN = 6         -- seconds given to a sky before it is asked for again: a mission may bring its own rain while he is in

function W.new(o)
    return setmetatable({ port = o.port, log = o.log or function() end, on = o.on or function() return true end,
        at = 0, clock = 0, faults = 0, held = nil }, W)
end

local function look(self, inside)
    local P = self.port
    if inside and not self.held then
        if not self.on() then return end
        local rain = P.rain()
        if type(rain) ~= "number" or rain < W.WET then return end
        local own = P.now()
        if type(own) ~= "number" or own == 0 then return end
        P.set(W.DRY)
        self.held, self.again, self.wet = own, self.clock + W.AGAIN, rain
        self.log(string.format("VCL|WEATHER|DRY|rain=%.2f|own=%d", rain, own))
    elseif self.held and not inside then
        local own = self.held
        self.held = nil
        P.set(own)
        P.free()
        self.log("VCL|WEATHER|BACK|" .. own)
    elseif self.held and self.clock >= self.again then
        -- The rain is there and does not weaken: another weather came meanwhile. That one is given back when he leaves.
        self.again = self.clock + W.AGAIN
        local rain, last = P.rain(), self.wet or 0
        self.wet = type(rain) == "number" and rain or 0
        if self.wet < W.WET or self.wet < last - 0.01 then return end
        local own = P.now()
        if type(own) == "number" and own ~= 0 and own ~= P.dry then self.held = own end
        P.set(W.DRY)
        self.log(string.format("VCL|WEATHER|DRY|again|rain=%.2f|own=%d", self.wet, self.held))
    end
end

-- inside: the player is in one of our rooms, or on his way in.
function W:tick(dt, inside)
    self.clock = self.clock + (dt or 0)
    if self.off or self.clock < self.at and (inside == true) == (self.was == true) then return end
    self.at, self.was = self.clock + W.EVERY, inside == true
    local ok, err = pcall(look, self, inside == true)
    if ok then return end
    self.faults = self.faults + 1
    self.log("VCL|WEATHER|ERROR|" .. tostring(err))
    if self.faults >= W.FAULTS then
        self.off = true
        if self.held then self.held = nil pcall(self.port.free) end
    end
end

-- Another save was loaded: its weather is its own, nothing is given back.
function W:forget()
    if not self.held then return end
    self.held = nil
    pcall(self.port.free)
end

-- The script stops: his weather back.
function W:unload() if self.held then pcall(look, self, false) end end

return W
