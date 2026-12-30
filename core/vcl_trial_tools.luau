-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Trial mode only (simulated bank, a save of its own): what takes hours of play made to happen now. Time that runs faster
-- for the leases, the tenants and the works ; a problem, a wish, an angry tenant on demand ; a step to the door of a home
-- or to the work to do. Nothing here is a second way of doing things: it only hurries what the modules do by themselves.
-- Common subset of Luau and Lua 5.1.

local Tools = {}
Tools.__index = Tools

Tools.PACES = { 1, 20, 60 }
Tools.DAY = 40           -- seconds of play in a day of the homes
Tools.LEAP = 20          -- seconds of play in one tick at most while days are jumped: nothing that happens is stepped over
Tools.WAIT = 10          -- seconds given to the ground of a door to be there

-- o: life, core, rentals ; move(x, y, z, h) ; here() -> x, y, z, h ; hold(on) ; collide(x, y, z) ; ground(x, y, z) -> true
--   when there is something to stand on ; say(text) ; log
function Tools.new(o)
    return setmetatable({ o = o, n = 1 }, Tools)
end

-- How much faster the time of the homes runs. The player, his hands and the people stay in real time.
function Tools:pace() return self.boost or Tools.PACES[self.n] end

local function log(self, text) if self.o.log then self.o.log("VCL|TRIAL|" .. text) end end

function Tools:tick(dt)
    local j, o = self.trip, self.o
    self.boost = nil
    if (self.skip or 0) > 0 and dt > 0 then
        local step = math.min(self.skip, math.max(Tools.LEAP, dt))
        self.skip, self.boost = self.skip - step, step / dt
        if self.skip <= 0 then log(self, "JUMPED") end
    end
    o.life.loud = self:pace() > 1           -- every message as it comes, not the few of an ordinary hour
    if not j then return end
    j.t = j.t + dt
    local ok, floor = pcall(o.ground, j.x, j.y, j.z)
    if j.t > 0.5 and ok and floor or j.t > Tools.WAIT and not j.back then
        self.trip = nil
        o.hold(false)
        log(self, "ARRIVED|" .. string.format("%.1f", j.t))
    elseif j.t > Tools.WAIT then
        log(self, "NO_FLOOR")
        if o.say then o.say("No floor at this door: brought back.") end
        self.trip = { x = j.back.x, y = j.back.y, z = j.back.z, h = j.back.h, t = 0 }
        self:_leg()
    else
        o.hold(true)
        o.collide(j.x, j.y, j.z)
    end
end
function Tools:unload()
    if self.trip then
        local b = self.trip.back
        self.trip = nil
        if b then self.o.move(b.x, b.y, b.z, b.h) end
        self.o.hold(false)
    end
end

Tools.KINDS = { { nil, "Anything" }, { "paint", "Paint" }, { "floor", "A new floor" }, { "light", "Other lights" },
    { "doors", "Inner doors" }, { "piece", "A piece of furniture" } }

-- One row for the app and the side menu. ui: action, info, menu, submenu, notify.
function Tools:row(ui)
    local o, rows = self.o, {}
    local function say(ok, yes, no) ui.notify(ok and yes or no) end
    rows[#rows + 1] = ui.action("Time of the homes: x" .. self:pace(), function()
        self.n = self.n % #Tools.PACES + 1
        log(self, "PACE|" .. self:pace())
        ui.notify("Leases, tenants and works now run x" .. self:pace() .. ".")
    end)
    for _, d in ipairs({ 1, 10, 30 }) do
        rows[#rows + 1] = ui.action("Jump " .. d .. (d == 1 and " day" or " days"), function()
            self:jump(d)
            ui.notify(d .. (d == 1 and " day goes" or " days go") .. " by in the homes.")
        end)
    end
    rows[#rows + 1] = ui.action("Go to the work in this home", function()
        say(self:work(), "In front of the work.", "No work to do by hand where you stand.")
    end)
    local all, known = {}, require("vcl_memory").part("vcl_repair_steps").of
    for _, t in ipairs(o.life.incidents.TYPES) do
        if not t.retired and known[t.key] then
            all[#all + 1] = ui.action(t.title, function() say(self:practice(t), "Close this and press E.", "Not now.") end)
        end
    end
    rows[#rows + 1] = ui.submenu("Practice a repair", ui.menu("Practice a repair", all))
    local ids = {}
    for id in pairs(o.core.state.owned) do ids[#ids + 1] = id end
    local function rank(id) return tonumber(id:match("^remote%.(%d+)$")) or 0 end      -- the tenth after the ninth
    table.sort(ids, function(x, y) local p, q = rank(x), rank(y) return p < q or p == q and x < y end)
    for _, id in ipairs(ids) do
        local name = o.core.index[id] and o.core.index[id].name or id
        local sub = { ui.action("Go to the door", function() say(self:door(id), "At the door.", "No door known.") end) }
        if not o.rentals:rented(id) then
            sub[#sub + 1] = ui.action("People come to rent it now", function()
                say(self:visitors(id), "They are there: see Tenants.", "Not now: people wait already, or it cannot be rented.")
            end)
        elseif o.life.tenants:get(id) then
            local asks = {}
            for _, k in ipairs(Tools.KINDS) do
                asks[#asks + 1] = ui.action(k[2], function() say(self:wish(id, k[1]), "Asked: see the Inbox.", "Not now: a request is open, or the tenant is too angry.") end)
            end
            sub[#sub + 1] = ui.submenu("The tenant asks for", ui.menu("The tenant asks for", asks))
            sub[#sub + 1] = ui.action("The tenant complains", function() say(self:anger(id, 1), "A complaint: see the Inbox.", "Not now.") end)
            sub[#sub + 1] = ui.action("The tenant is furious", function() say(self:anger(id), "It comes step by step: jump 10 days, then again.", "Not now.") end)
            sub[#sub + 1] = ui.action("The next rent is late", function() say(self:force(id, "late"), "The tenant writes to you.", "Not now.") end)
            sub[#sub + 1] = ui.action("The tenant moves out", function() say(self:force(id, "leave"), "A warning first, then the tenant leaves.", "Not now.") end)
            for _, t in ipairs(o.life.incidents.TYPES) do
                if not t.retired then
                    sub[#sub + 1] = ui.action("Problem: " .. t.title, function()
                        say(self:problem(id, t.key), t.title .. " reported.", "Not possible here: nothing of the kind in this home, or a problem is open.")
                    end)
                end
            end
        end
        rows[#rows + 1] = ui.submenu(name, ui.menu(name, sub))
    end
    return ui.submenu("Trial tools", ui.menu("Trial tools", rows))
end

-- Seldom asked for: in vcl_trial_tools_more, loaded when they are asked for.
-- (what the functions below share with this module)
Tools._own = { log = log }
require("vcl_memory").parts(Tools, "vcl_trial_tools_more", { "problem", "jump", "wish", "anger", "force", "visitors", "door", "_leg", "work",
    "practice" })

return Tools
