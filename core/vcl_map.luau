-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Vice Coast Living: one map icon per catalog property.
-- Pure logic: the game map is reached through a "map" port (see vcl_ports), so the module is tested outside the game.
-- NOT VALIDATED IN GAME yet (written on 2026-12-23).

local Map = {}
Map.__index = Map

Map.PERIOD = 1          -- seconds between two passes
Map.RETRY = 5           -- seconds before trying again an icon the game refused
Map.FOR_SALE = true     -- also show the properties that are not ours (smaller icon)

-- opts.map  the game map: add(x, y, z, { text, scale }) -> handle or nil, err ; remove(handle) ; update()
-- opts.log  function(text)
function Map.new(opts)
    local self = setmetatable({}, Map)
    self.map = opts.map
    self.log = opts.log or function() end
    self.icons = {}          -- property id -> { handle, key }
    self.failed = {}         -- property id -> clock of the last refusal
    self.clock, self.since = 0, Map.PERIOD
    self.said = {}
    return self
end

-- Player-facing text (in English).
function Map.label(row)
    if row.owned then return row.name end
    return row.name .. " (for sale)"
end

function Map:drop(id)
    local icon = self.icons[id]
    if not icon then return end
    self.icons[id] = nil
    pcall(self.map.remove, icon.handle)
end

-- rows: { { id, name, owned, x, y, z } }, one per catalog property.
function Map:sync(rows)
    local wanted = {}
    for _, row in ipairs(rows or {}) do
        if type(row.x) == "number" and type(row.y) == "number" and type(row.z) == "number"
            and (row.owned or Map.FOR_SALE) then
            wanted[row.id] = row
        end
    end
    for id in pairs(self.icons) do
        if not wanted[id] then self:drop(id) end
    end
    for id, row in pairs(wanted) do
        local key = tostring(row.owned) .. "|" .. tostring(row.name)
        local icon = self.icons[id]
        if icon and icon.key ~= key then
            self:drop(id)
            icon = nil
        end
        local last = self.failed[id]
        if not icon and (not last or self.clock - last >= Map.RETRY) then
            local ok, handle, err = pcall(self.map.add, row.x, row.y, row.z,
                { text = Map.label(row), scale = row.owned and 1 or 0.75 })
            if ok and handle then
                self.icons[id] = { handle = handle, key = key }
                self.failed[id] = nil
                self.log("VCL|MAP|ICON|" .. id .. "|owned=" .. tostring(row.owned))
            else
                self.failed[id] = self.clock
                local why = tostring(ok and err or handle)
                if self.said[id] ~= why then
                    self.said[id] = why
                    self.log("VCL|MAP|REFUSED|" .. id .. "|" .. why)
                end
            end
        end
    end
end

-- To be called on every tick. rows is a function, called only when a pass is due.
function Map:tick(dt, rows)
    self.clock = self.clock + (dt or 0)
    self.since = self.since + (dt or 0)
    if self.since < Map.PERIOD then return end
    self.since = 0
    pcall(self.map.update)
    local ok, err = pcall(function() self:sync(rows()) end)
    if not ok and self.said.error ~= tostring(err) then
        self.said.error = tostring(err)
        self.log("VCL|MAP|ERROR|" .. tostring(err))
    end
end

-- To be called when the script stops: our icons leave the map.
function Map:release()
    for id in pairs(self.icons) do self:drop(id) end
    pcall(self.map.update)
end

return Map
