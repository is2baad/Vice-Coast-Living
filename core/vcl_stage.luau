-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL stage: how many objects of ours the game holds now. ONE count for all that VCL stands up (homes, parkings, lobbies, villas,
-- furniture, partitions, tools). The game has a fixed store of them that a script cannot read: 270 of ours are safe, about 370 stop the
-- game (vcl_remote_runtime ; again on 29 Dec 2026, a villa taken away and a home built in the same second).
-- An object that is asked away is NOT gone at once: it counts until the game says that it is no more.
--   counted: what somebody holds, what was asked for and may still come (vcl_claims), what was asked away and is still there.
-- Logic only: the game is behind the port that is watched. Common subset of Luau and Lua 5.1.

local Stage = {}
Stage.__index = Stage

Stage.MOST = 266            -- as Lobby.STORE
Stage.HARD = 300            -- whatever happens, nothing more is asked for past these
Stage.EVERY = 0.25          -- seconds between two counts
Stage.MOVED = 5.5           -- metres: ours were frozen, a handle that answers from farther is an object of the game now

-- o.claims (vcl_claims) ; o.log(line)
function Stage.new(o)
    return setmetatable({ claims = o.claims, log = o.log or function() end, going = {}, left = 0, clock = 0, at = -1, n = 0 }, Stage)
end

-- A port of objects (Ports.props) whose requests and removals are counted: the same table, two of its functions are wrapped.
function Stage:watch(W)
    local delete, request = W.delete, W.request
    self.port = self.port or W
    W.delete = function(e)
        local x, y, z
        if W.where then
            local ok, a, b, c = pcall(W.where, e)
            if ok then x, y, z = a, b, c end
        end
        if e ~= nil and self.going[e] == nil then self.going[e], self.left = { x, y, z }, self.left + 1 end
        self.at = -1
        return delete(e)
    end
    W.request = function(...)
        local hard = Stage.HARD - self:cars()
        if self:count() >= hard then self.at = -1 end           -- (never refused on an old count)
        if self:count() >= hard then
            if not self.said then self.said = true self.log("VCL|STAGE|FULL|" .. self.n .. " objects, nothing more is asked for") end
            return false
        end
        self.said = nil
        self.n = self.n + 1
        return request(...)
    end
    return W
end

-- His cars that VCL keeps take a line of the same list as the objects (400 in all, read in game on 30 Dec 2026): on their places, out in the
-- street, or on their way out. self.garage() (optional, vcl.luau): vcl_garage, or nil.
function Stage:cars()
    local g, n = self.garage and self.garage(), 0
    for _, l in pairs(g and g.live or {}) do if l.e then n = n + 1 end end
    return n
end
-- May one more of his cars be made? (it waits as a record, as when something stands on its place)
function Stage:car() return self:count() + self:cars() < Stage.HARD end
-- How many of those asked away are still there.
function Stage:leaving()
    local W = self.port
    for e, p in pairs(self.going) do
        local ok, there = pcall(W.exists, e)
        if ok and there and p[1] and W.where then
            local okW, x, y, z = pcall(W.where, e)
            if okW and type(x) == "number" and math.sqrt((x - p[1]) ^ 2 + (y - p[2]) ^ 2 + (z - p[3]) ^ 2) > Stage.MOVED then there = false end
        end
        if ok and not there then self.going[e], self.left = nil, self.left - 1 end
    end
    return self.left
end
function Stage:tick(dt) self.clock = self.clock + (dt or 0) end
function Stage:count()
    if self.at < 0 or self.clock - self.at >= Stage.EVERY then
        local n = self.left > 0 and self:leaving() or 0
        for e in pairs(self.claims.held) do if self.going[e] == nil then n = n + 1 end end
        for _ in pairs(self.claims.spots) do n = n + 1 end
        self.n, self.at = n, self.clock
    end
    return self.n
end
-- How many more may be asked for by who can wait (vcl_furniture_runtime): what leaves is still counted.
function Stage:free() return math.max(0, Stage.MOST - self:count()) end
-- Is there room for n more?
function Stage:room(n)
    self.at = -1
    return self:count() + n <= Stage.MOST
end

return Stage
