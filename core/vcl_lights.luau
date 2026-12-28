-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL lights: furniture that gives light. The state lives in the item's flags, so it is saved with the
-- furniture and travels in a VCL project: bit 1 on, bits 2-4 colour (0..7), bit 5 strong. Bit 0 (no
-- collision) belongs to the furniture and is never touched here.
-- The game has no object to switch on: a light is DRAWN every tick (the call the first prototype used for its
-- room lights). NOT validated in game for furniture yet: positions, reach and strength are first values.
-- Common subset of Luau and Lua 5.1.

local Lights = {}
Lights.MAX = 8              -- lights drawn at once: the nearest ones, to bound the render cost
Lights.REACH = 40           -- metres from the player beyond which a light is not drawn
Lights.REFRESH = 0.5        -- seconds between two choices of the nearest lights
Lights.COLOURS = {
    { name = "Warm", 255, 190, 120 }, { name = "Neutral", 255, 240, 220 }, { name = "Cool", 190, 220, 255 },
    { name = "Turquoise", 0, 220, 200 }, { name = "Pink", 255, 60, 160 }, { name = "Violet", 150, 80, 255 },
    { name = "Amber", 255, 150, 40 }, { name = "Green", 90, 255, 140 },
}
Lights.NORMAL = { range = 7, power = 25 }
Lights.STRONG = { range = 12, power = 45 }

local floor = math.floor

-- flags -> on, colour (0..7), strong
function Lights.read(flags)
    flags = flags or 0
    return floor(flags / 2) % 2 == 1, floor(flags / 4) % 8, floor(flags / 32) % 2 == 1
end

-- The same flags with the light part replaced; the collision bit is kept.
function Lights.write(flags, on, colour, strong)
    return (flags or 0) % 2 + (on and 2 or 0) + (floor(colour or 0) % 8) * 4 + (strong and 32 or 0)
end

-- The flags with only the collision bit changed.
function Lights.ghost(flags, ghost)
    flags = flags or 0
    return flags - flags % 2 + (ghost and 1 or 0)
end

-- The lit items nearest to a point, at most Lights.MAX. top(model) -> height of the lamp above its origin.
function Lights.pick(items, px, py, pz, top)
    local list, reach2 = {}, Lights.REACH * Lights.REACH
    for _, it in ipairs(items) do
        local on, colour, strong = Lights.read(it.flags)
        if on then
            local dx, dy, dz = it.x - px, it.y - py, it.z - pz
            local d2 = dx * dx + dy * dy + dz * dz
            if d2 <= reach2 then
                local c, k = Lights.COLOURS[colour + 1], strong and Lights.STRONG or Lights.NORMAL
                list[#list + 1] = { d2 = d2, x = it.x, y = it.y, z = it.z + (top and top(it.model) or 1.0),
                    r = c[1], g = c[2], b = c[3], range = k.range, power = k.power }
            end
        end
    end
    table.sort(list, function(a, b) return a.d2 < b.d2 end)
    for i = #list, Lights.MAX + 1, -1 do list[i] = nil end
    return list
end

-- o: world { player(), light(x, y, z, r, g, b, range, power) }, interiors, ids() -> property ids,
--    owned(id), top(model), log
function Lights.new(o)
    return setmetatable({ o = o, list = {}, wait = 0, drawn = 0, failed = false }, { __index = Lights })
end

local function lit(it) return floor((it.flags or 0) / 2) % 2 == 1 end
function Lights:tick(dt)
    local o = self.o
    if type(o.world.light) ~= "function" then return 0 end
    self.wait = self.wait - (dt or 0)
    if self.wait <= 0 then
        self.wait = Lights.REFRESH
        self.list = {}
        local px, py, pz = o.world.player()
        if px then
            local all = {}
            for _, id in ipairs(o.ids()) do
                if o.owned(id) then
                    for _, it in ipairs(o.interiors:list(id, lit)) do
                        if lit(it) then all[#all + 1] = it end
                    end
                end
            end
            self.list = Lights.pick(all, px, py, pz, o.top)
        end
    end
    local n = 0
    for _, l in ipairs(self.list) do
        local ok, err = pcall(o.world.light, l.x, l.y, l.z, l.r, l.g, l.b, l.range, l.power)
        if ok then
            n = n + 1
        elseif not self.failed then
            self.failed = true
            if o.log then o.log("VCL|INT|LIGHT_ERROR|" .. tostring(err)) end
        end
    end
    self.drawn = n
    return n
end

return Lights
