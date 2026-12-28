-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL rules: how demanding owning homes is. One mode, and switches the player may set one by one.
--
-- Kept with the save game in one short text (Core global "rules"): "1;standard;wear=0,hostile=0". A switch that is not
-- written follows the mode. The older switch of the incidents ("incoff") is still read.
-- Logic only, no game call. Common subset of Luau and Lua 5.1.

local Rules = {}
Rules.__index = Rules

Rules.KEY = "rules"
Rules.DEFAULT = "standard"

-- free: works and materials cost nothing. cost: what every bill is multiplied by. gap: what the time between two
-- incidents is multiplied by (more is calmer) ; open: incidents open at once ; asks: the same for the wishes of the
-- tenants. patience: what their delays are multiplied by. wear: how fast a home wears. mood: how hard a bad decision
-- weighs. late: chance that an angry or careless tenant pays late, at worst. conflict: the highest level (0 to 4).
Rules.MODES = {
    { id = "creative", name = "Creative", text = "Works are free. No incidents, no conflicts.",
        free = true, cost = 0, gap = 4, open = 0, asks = 4, patience = 4, wear = 0, mood = 0, late = 0, conflict = 0 },
    { id = "relaxed", name = "Relaxed", text = "Few problems, patient tenants, lower bills.",
        cost = 0.6, gap = 2, open = 1, asks = 1.5, patience = 2, wear = 0.5, mood = 0.6, late = 0, conflict = 1 },
    { id = "standard", name = "Standard", text = "Balanced money, some problems, rare conflicts.",
        cost = 1, gap = 1, open = 2, asks = 1, patience = 1, wear = 1, mood = 1, late = 0.35, conflict = 4 },
    { id = "hard", name = "Realistic", text = "More upkeep, late rents, tougher tenants.",
        cost = 1.3, gap = 0.6, open = 3, asks = 0.8, patience = 0.7, wear = 1.6, mood = 1.4, late = 0.6, conflict = 4 },
}

Rules.SWITCHES = {
    { id = "incidents", name = "Incidents", text = "Leaks, breakdowns, damage" },
    { id = "wear", name = "Wear", text = "Homes wear with time" },
    { id = "manual", name = "Hands-on work", text = "Repair and paint yourself" },
    { id = "unpaid", name = "Late rents", text = "A tenant may pay late" },
    { id = "hostile", name = "Hostile events", text = "Fights, revenge" },
    { id = "notices", name = "Messages on screen", text = "Off: only in the app" },
    { id = "people", name = "Tenants in person", text = "They live in the home" },
}

local MODE, SWITCH = {}, {}
for _, m in ipairs(Rules.MODES) do MODE[m.id] = m end
for _, s in ipairs(Rules.SWITCHES) do SWITCH[s.id] = s end

-- What a mode says of a switch nobody touched.
local function usual(mode, id)
    if id == "incidents" then return mode.open > 0 end
    if id == "wear" then return mode.wear > 0 end
    if id == "unpaid" then return mode.late > 0 end
    if id == "hostile" then return mode.conflict >= 2 end
    return true
end

function Rules.new(opts)
    local self = setmetatable({}, Rules)
    self.core, self.log = opts.core, opts.log or function() end
    self.text, self.now, self.set_by_hand = false, MODE[Rules.DEFAULT], {}
    return self
end

local function read(self)
    local text = self.core.get_global and self.core:get_global(Rules.KEY) or nil
    local old = self.core.get_global and self.core:get_global("incoff") or nil
    local key = tostring(text) .. "|" .. tostring(old)
    if key == self.text then return end
    self.text, self.now, self.set_by_hand = key, MODE[Rules.DEFAULT], {}
    local mode, list = nil, nil
    if type(text) == "string" then mode, list = text:match("^1;(%a+);(.*)$") end
    if mode and MODE[mode] then self.now = MODE[mode] end
    for id, v in string.gmatch(list or "", "(%a+)=([01])") do
        if SWITCH[id] then self.set_by_hand[id] = v == "1" end
    end
    if old == "1" and self.set_by_hand.incidents == nil then self.set_by_hand.incidents = false end
end

function Rules:mode() read(self) return self.now end

function Rules:on(id)
    read(self)
    if self.set_by_hand[id] ~= nil then return self.set_by_hand[id] end
    return usual(self.now, id)
end

-- A number of the mode, with what the switches change of it.
function Rules:value(name)
    read(self)
    if name == "conflict" and not self:on("hostile") then return math.min(1, self.now.conflict) end
    if name == "conflict" and self.now.conflict < 2 then return 4 end       -- switched on by hand in a calm mode
    if name == "late" then
        if not self:on("unpaid") then return 0 end
        return self.now.late > 0 and self.now.late or MODE.standard.late
    end
    if name == "wear" then
        if not self:on("wear") then return 0 end
        return self.now.wear > 0 and self.now.wear or MODE.relaxed.wear
    end
    if name == "open" then
        if not self:on("incidents") then return 0 end
        return math.max(1, self.now.open)
    end
    return self.now[name]
end

-- What the player pays for a bill of `amount`: whole dollars, 0 when works are free.
function Rules:bill(amount)
    read(self)
    if self.now.free or amount <= 0 then return 0 end
    return math.max(1, math.floor(amount * self.now.cost + 0.5))
end

local function write(self)
    local t = {}
    for _, s in ipairs(Rules.SWITCHES) do
        local v = self.set_by_hand[s.id]
        if v ~= nil and v ~= usual(self.now, s.id) then t[#t + 1] = s.id .. "=" .. (v and 1 or 0) end
    end
    local ok, code = self.core:put_global("incoff", nil)
    if ok then ok, code = self.core:set_global(Rules.KEY, "1;" .. self.now.id .. ";" .. table.concat(t, ",")) end
    self.text = false
    if ok then self.log("VCL|RULES|" .. self.now.id .. "|" .. table.concat(t, ",")) end
    return ok == true, code
end

-- A new mode: the switches go back to what it says.
function Rules:set_mode(id)
    read(self)
    if not MODE[id] then return false, "unknown" end
    self.now, self.set_by_hand = MODE[id], {}
    return write(self)
end

function Rules:set(id, on)
    read(self)
    if not SWITCH[id] then return false, "unknown" end
    self.set_by_hand[id] = on == true
    return write(self)
end

return Rules
