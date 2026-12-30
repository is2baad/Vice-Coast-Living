-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL claims: whose is this object? One list shared by the parts of VCL that put objects in the world (the rooms of the
-- homes at doors, the furniture, the partitions). A room and its partitions can be made of the same model: without
-- this list, the room could take a panel of a partition for a piece of its wall, and lose it with the partition.
-- An object is told by its handle once somebody holds it, and by the spots asked for while it is on its way.
-- Pure: no game call. Common subset of Luau and Lua 5.1.

local Claims = {}
Claims.__index = Claims
Claims.CLOSER = 0.01         -- metres nearer the other's spot before an object on its way is said to be the other's

local function apart(ax, ay, az, bx, by, bz) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2 + (az - bz) ^ 2) end

function Claims.new() return setmetatable({ held = {}, spots = {}, leaving = {}, wait = 0 }, Claims) end

function Claims:take(handle, owner) self.held[handle] = owner end
function Claims:free(handle, owner) if self.held[handle] == owner then self.held[handle] = nil end end

-- WHAT IS LEAVING. An object the game was asked to take away is still there for a while (seen in game on 29 Dec 2026: it stopped with
-- about 400 of them, a home of 246 pieces on its way out while the 153 of another came). So nothing large is built before those of the
-- place before are gone: counted in the game, not in our lists.
Claims.FEW = 4              -- as many may still be there: what he takes away by hand never makes him wait
Claims.LOOKS = 40           -- objects looked at in one go
Claims.SPOT = 0.3           -- metres: farther from where it stood, that handle is another object now
function Claims:leave(e, model, x, y, z) self.leaving[e] = { model = model, x = x, y = y, z = z } end
-- Is this one still there? By its handle, or because the game still finds it where it stood.
local function there(W, e, s)
    if W.exists(e) then
        if not W.where then return true end
        local x, y, z = W.where(e)
        return type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" or apart(x, y, z, s.x, s.y, s.z) <= Claims.SPOT
    end
    return W.find ~= nil and W.find(s.model, s.x, s.y, s.z, Claims.SPOT) == e
end
-- The script before this one took away what stood when it stopped, and this one cannot know when that is gone: it waits (vcl_remote_runtime
-- counts the seconds down).
Claims.AFTER = 3.5
-- May something large be built now? W: the world (exists, find, where).
function Claims:clear(W)
    if self.wait > 0 then return false end
    local n, looks = 0, 0
    for e, s in pairs(self.leaving) do
        looks = looks + 1
        local ok, yes = pcall(there, W, e, s)
        if ok and yes then n = n + 1 else self.leaving[e] = nil end
        if n > Claims.FEW or looks >= Claims.LOOKS and next(self.leaving, e) ~= nil then return false end
    end
    return true
end

-- An object was asked for at this spot (key: the table of the item) ; it came, or nobody waits for it any more.
function Claims:ask(key, owner, model, x, y, z) self.spots[key] = { owner = owner, model = model, x = x, y = y, z = z } end
function Claims:done(key) self.spots[key] = nil end

-- Does a part of VCL wait for an object of this model at this very place? (up: how much higher it may have come)
function Claims:awaited(model, x, y, z, r, up)
    for _, s in pairs(self.spots) do
        if s.model == model and math.abs(s.x - x) <= r and math.abs(s.y - y) <= r and math.abs(s.z - z) <= r + (up or 0) then return true end
    end
    return false
end

-- Is this object, found near x, y, z, somebody else's? where(handle) -> x, y, z (optional).
function Claims:theirs(handle, owner, model, where, x, y, z)
    local o = self.held[handle]
    if o ~= nil then return o ~= owner end
    if self.leaving[handle] then return true end            -- on its way out: nobody's any more
    if not where then return false end
    local hx, hy, hz
    for _, s in pairs(self.spots) do
        if s.owner ~= owner and s.model == model then
            if hx == nil then
                local ok
                ok, hx, hy, hz = pcall(where, handle)
                if not ok or type(hx) ~= "number" or type(hy) ~= "number" or type(hz) ~= "number" then return false end
            end
            if apart(hx, hy, hz, s.x, s.y, s.z) + Claims.CLOSER < apart(hx, hy, hz, x, y, z) then return true end
        end
    end
    return false
end

return Claims
