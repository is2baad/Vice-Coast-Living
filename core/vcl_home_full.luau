-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL full homes: how many pieces of furniture a home holds. The game stops past a number of objects (vcl_stage): all that stands in a
-- home of his counts, its room or its villa, its partitions, doors, switches, blinds, the doors of its Private Lift. What is left is
-- for his furniture. The furniture past it stays in the save and does not stand (vcl_furniture_runtime, cap): the first pieces, in the
-- order of the save, are those that stand.
-- VCL Studio counts the same way (js/vcl-project.js, roomFor), with what the game tells it that it does not see (Full:extra).
-- Logic only. Common subset of Luau and Lua 5.1.

local Full = {}
Full.__index = Full

Full.MOST = 266             -- objects of a home, all counted (as Stage.MOST)
Full.EVERY = 1              -- seconds between two looks at whether there is something to tell

-- o.room(id) -> the objects of its room or of its villa, 0 for a home of the game itself, nil while it does not stand
-- o.walls(id), o.doors(id), o.small(id) -> how many partition pieces, pieces of the doors inside, switches and blinds
-- o.unseen(id) -> the objects of its room that VCL Studio does not count (the hall behind the door, the doors of the lift), or nil
-- o.mark(id) -> a value that changes with it ; o.more(id, finish) -> how many objects more the room has with this finish
-- o.count(id) -> his furniture ; o.kept(id) -> what is his and is held back now ; o.settled(id) -> true: nothing is on its way
-- o.prefs { get, set } ; o.say(text)
function Full.new(o) return setmetatable({ o = o, wait = 0 }, Full) end

local function ask(fn, id)
    if not fn then return 0 end
    local ok, n = pcall(fn, id)
    return ok and tonumber(n) or 0
end

-- here: the home he is in, or nil. Told once for a home, and once more only after everything stood there in between.
function Full:tick(dt, here)
    self.here = here
    self.wait = self.wait - dt
    if self.wait > 0 then return end
    self.wait = Full.EVERY
    if not here or not self:most(here) then return end
    local mark = tostring(ask(self.o.small, here)) .. "|" .. tostring(self.o.mark(here))
    if not self.seen or self.seen.id ~= here or self.seen.mark ~= mark then
        self.seen = { id = here, mark = mark, n = self:extra(here) }        -- (alone in its tick: the room is laid out for it)
        return
    end
    if not self.o.settled(here) then return end
    local n = ask(self.o.kept, here)
    local told = self.o.prefs.get("full_told")
    told = type(told) == "table" and told or {}
    if n > 0 and not told[here] then
        self.o.say(Full.kept_text(n))
    elseif n > 0 or not told[here] then return end
    told[here] = n > 0 or nil
    self.o.prefs.set("full_told", told)
end

-- The wiring in vcl.luau. c: furnish, remote, switch, blinds (or nil), villas() -> vcl_villa_homes or nil, home(id) -> the record of a home at
-- a door or nil, prefs, say
function Full.wire(c)
    local F, R = c.furnish, c.remote
    local function villa(id) local V = c.villas() return V and V:is(id) and V or nil end
    local function count(q, id) return q and q:count(id) or 0 end
    local function rooms(id, finish)
        local n, lamps = R:bare(id, finish)
        return n and n - lamps
    end
    local self = Full.new({
        room = function(id)
            local V = villa(id)
            if V then return V.villa:whole(id) end
            if not c.home(id) then return 0 end
            local s = R and R.shells[id]
            return s and #s.list + #s.lost or nil
        end,
        walls = function(id) return count(F.architect, id) end,
        doors = function(id) return count(F.inner_doors, id) end,
        small = function(id) return count(c.switch, id) + count(c.blinds, id) end,
        count = function(id) return F.interiors:count(id) end,
        unseen = function(id)
            local V = villa(id)
            if V then return V.villa:whole(id) end
            if not c.home(id) then return 0 end
            local n, lamps = R:pieces(id)
            local bare = rooms(id)
            return n and bare and n - lamps - bare
        end,
        mark = function(id)
            local V, s = villa(id), R and R.shells[id]
            return V and V.villa:whole(id) or s and s.sig .. "|" .. tostring(s.walls) or ""
        end,
        more = function(id, finish) return rooms(id, finish) - rooms(id) end,
        kept = function(id)
            local n = 0
            for _, r in ipairs({ F.runtime, F.wall_runtime, F.inner_doors and F.inner_doors.runtime }) do n = n + r:kept(id) end
            return n
        end,
        settled = function(id) return F.runtime:settled(id) end, prefs = c.prefs, say = c.say })
    F.interiors.most = function(id) return self:most(id) end
    F.runtime.cap = function(id) return self:stands(id) end
    if F.wall_runtime then F.wall_runtime.cap = function(id) return self:walls(id) end end
    if F.inner_doors then F.inner_doors.runtime.cap = function(id) return self:doors(id) end end
    F.extra = function(id) return self:sees(id) end
    return self
end

-- For where he is: in vcl_home_full_near, loaded when they are asked for.
-- (what the functions below share with this module)
Full._near = { ask = ask }
require("vcl_memory").parts(Full, "vcl_home_full_near", { "text", "kept_text", "room", "walls", "doors", "most", "stands", "over", "full", "extra",
    "sees", "works" })

return Full
