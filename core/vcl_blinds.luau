-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL blinds: at every window of a home (vcl_windows) a roller blind the player lowers and raises. E for the one before
-- him, G for all those of the home. It comes down from the ceiling, moved by the script a little every tick, because no
-- blind of the game was found that moves by itself.
--
-- How it is made. The game's roller blinds are one stiff sheet that hangs from its origin. Raised, the sheet stands above
-- the ceiling and is not drawn; lowered, it slides down along the wall until its foot is under the window (or on the
-- floor before glass that goes down to it). What is still above the ceiling then is over the roof of the home, where
-- nobody walks. A home on site has a roof people see: there the sheet comes all the way down, its foot under the floor.
-- A window that was given a lowered blind by the player (dress "r") keeps that very blind: it is the shell's own object,
-- only slid up out of sight and back.
-- Seen in game before: mint_ky35_hse1b_rollerblind_down_01a (26 Dec 2026), standing still. The others come from the game's
-- list of objects, with their measures; that the cloth lets no light through is known of the first one only.
-- Objects are asked for, found, held and removed by a vcl_furniture_runtime of our own; they stop nobody.
-- Pure logic, the game is behind the port (vcl_wall_port). Common subset of Luau and Lua 5.1.

local Near = require("vcl_memory").spare("vcl_blinds_near")        -- (for where he is: loaded when used)
local More = require("vcl_memory").spare("vcl_blinds_more")        -- (seldom asked for: loaded when used)
local G = require("vcl_geometry")
local Windows = require("vcl_windows")
local Runtime = require("vcl_furniture_runtime")
local Use = require("vcl_wall_use")

local B = {}
B.__index = B
Use.module(B, "BLINDS")

-- x0, x1: along the wall from the origin ; low, top: the cloth, under and over it ; foot: the lowest point of the model.
B.MODELS = {
    narrow = { model = "prop_am_ld_bk04_bedroom_blinds_01b", x0 = -1.029, x1 = 1.021, low = -3.7, top = 0, foot = -3.7 },
    broad = { model = "prop_am_ld_bk04_bedroom_blinds_01a", x0 = -1.862, x1 = 1.858, low = -3.7, top = 0, foot = -3.7 },
    lounge = { model = "prop_am_blinds_roller_01a", x0 = -2.681, x1 = 2.682, low = -2.603, top = 0, foot = -2.603 },
    house = { model = "mint_ky35_hse1b_rollerblind_down_01a", x0 = -0.837, x1 = 0.837, low = -0.556, top = 0.534, foot = -0.773 },
}
-- What to try for each kind of opening, the best first.
B.CHAINS = { w = { "narrow", "house" }, b = { "narrow", "lounge" }, g = { "broad", "lounge" } }
B.SHELL = "mint_ky35_hse1b_rollerblind_down_01a"        -- the blind of a window dressed "r", and how high it hangs (vcl_windows)
B.SHELL_UP = 1.70

B.OFF = 0.055           -- metres from the wall: just clear of the window's frame
B.LAYER = 0.03          -- between two blinds side by side that overlap
B.UNDER = 0.06          -- metres the foot goes under the edge of a window
B.FLOOR = 0.012         -- the foot of a long one, above the floor
B.PACE = 0.9            -- metres a second
B.HIGH = 1.2            -- metres above the floor: where his hand goes
B.REACH = 1.6           -- metres from the wall
B.CONE = math.rad(55)
B.LEVEL = 1.6
B.LAST = 0.2            -- metres added to what it wants the key: a thing before the window is served first
B.TEXT = { lower = "E   Lower the blinds", raise = "E   Raise the blinds", all_down = "G   Lower them all", all_up = "G   Raise them all" }
B.KEY = "blinds"        -- its name in the save of a home

local sqrt, abs, max, min = math.sqrt, math.abs, math.max, math.min

local function on(e, s, n) return e.x + e.dx * s - e.dy * n, e.y + e.dy * s + e.dx * n end

local function chain(kind) return B.CHAINS[kind] or B.CHAINS.g end

-- The module --------------------------------------------------------------------------------------------------------------
-- o.port       vcl_wall_port
-- o.here()     -> id of the home of the player he stands in, or nil
-- o.home(id)   -> { frame, w, d, windows (text), site (true: a house on the ground), objs (the pieces of its shell: { { e, kind, it } }) },
--              or nil when it does not stand
-- o.load, o.save, o.busy, o.taken, o.rival, o.hint, o.log, o.claims, o.prefs: as for vcl_switch
function B.new(o)
    local self = setmetatable({ o = o, port = o.port, log = o.log or function() end, clock = 0, homes = {}, bad = {}, errors = 0,
        pause_until = 0, scan_at = 0, check_at = 0, best = nil, told = {} }, B)
    self.use = Use.new(o.port, function(line) self:_say(line) end)
    self.runtime = Runtime.new({ world = Use.objects(o.port.objects, function() return self.clock end), interiors = self, claims = o.claims, prefs = o.prefs, log = o.log, tag = "VCL|BLINDS",
        ids = function() return self.id and { self.id } or {} end, zones = function() return { {} } end, distance = function() return 0 end,
        owned = function() return true end,
        lift = function(model) for _, m in pairs(B.MODELS) do if m.model == model then return -m.foot end end return 0 end })
    return self
end

local function height(win, k) return win.high + (win.low - win.high) * k end        -- k: 0 raised, 1 lowered

-- The sheets of a window, with the first model of its chain the game has not refused.
local function furnish(self, s, win)
    win.items, win.sheet = {}, nil
    if win.dress == "r" then win.low, win.high = B.SHELL_UP, Windows.HIGH + 0.02 - B.MODELS.house.foot return end
    for _, name in ipairs(chain(win.kind)) do
        local m = B.MODELS[name]
        if not self.bad[m.model] and self.port.objects.valid(m.model) == false then
            self.bad[m.model] = true
            self:_say("MODEL|refused|" .. m.model .. "|not in the game")
        end
        if not self.bad[m.model] then
            local list, low, high = B.sheets(win, m, s.site)
            win.sheet, win.low, win.high = m, low, high
            for i, p in ipairs(list) do
                local ax, ay = on(win.e, p.s, p.n)
                local x, y, z, h = G.to_world(s.frame, ax, ay, height(win, win.k), G.rad(win.e.yaw + 180))
                win.items[i] = { uid = win.key .. "/" .. i .. "/" .. name, model = m.model, x = x, y = y, z = z, h = h, ghost = true, hidden = win.k <= 0 }
            end
            return
        end
    end
    self:_say("MODEL|none|" .. win.kind)
end

-- One count for all homes and all saves: the runtime must never take a new list for the one it knows.
local function gather(self, s)
    self.revs = (self.revs or 0) + 1
    s.items, s.rev = {}, self.revs
    for _, win in ipairs(s.list) do for _, it in ipairs(win.items) do s.items[#s.items + 1] = it end end
end

function B:_home(id)
    local h = self.o.home(id)
    if not h then return nil end
    local f = h.frame
    local seen = table.concat({ h.windows or "", h.w, h.d, f.x, f.y, f.z, f.heading or 0, tostring(h.site) }, "|")
    local s = self.homes[id]
    if not s or s.seen ~= seen then
        local old = s
        s = { seen = seen, frame = f, site = h.site == true, save_at = s and s.save_at, owed = s and s.owed, list = B.openings(h.windows, h.w, h.d) }
        local turned
        if old then
            turned = {}
            for _, win in ipairs(old.list) do if win.shut ~= (win.dress == "r") then turned[win.key] = true end end
        else
            local ok, text = pcall(self.o.load, id)
            turned = B.unpack(ok and text or nil)
        end
        for _, win in ipairs(s.list) do
            win.shut = (win.dress == "r") ~= (turned[win.key] == true)
            win.k = win.shut and 1 or 0
            furnish(self, s, win)
        end
        gather(self, s)
        self.homes[id] = s
        self:_say(string.format("HOME|%s|windows=%d|objects=%d", id, #s.list, #s.items))
    end
    s.objs = h.objs
    return s
end

local function show(...) return More.show(...) end

local function ready(...) return More.ready(...) end

local function move(...) return More.move(...) end

local function check(...) return Near.check(...) end

function B:_look(x, y, z, h)
    local id = self.id
    local s = id and self.homes[id]
    if not s then return nil end
    local lx, ly, up, lh = G.to_local(s.frame, x, y, z, h)
    if abs(up - Use.STAND) > B.LEVEL then return nil end
    local best
    for _, win in ipairs(s.list) do
        local e = win.e
        local rx, ry = lx - e.x, ly - e.y
        local along, deep = rx * e.dx + ry * e.dy, -rx * e.dy + ry * e.dx
        local at = max(win.a + 0.3, min(win.b - 0.3, along))
        local d = sqrt((along - at) ^ 2 + deep ^ 2)
        if deep > 0.05 and d <= B.REACH then
            local px, py = on(e, at, 0)
            local off = abs(G.delta(math.atan2(-(px - lx), py - ly), lh))
            local cost = d + 0.5 * off + B.LAST
            if off <= B.CONE and (not best or cost < best.cost) and ready(self, id, s, win) then best = { win = win, id = id, cost = cost, at = at } end
        end
    end
    if not best then return nil end
    local e = best.win.e
    local cx, cy = on(e, best.at, 0.05)
    best.x, best.y, best.z = G.to_world(s.frame, cx, cy, 0, 0)
    local nx, ny = on(e, best.at, 1.05)
    nx, ny = G.to_world(s.frame, nx, ny, 0, 0)
    best.nx, best.ny = nx - best.x, ny - best.y
    -- A wall between him and the window (what stands on the last centimetres is the window itself).
    local tx, ty = best.x + best.nx * 0.35, best.y + best.ny * 0.35
    if (tx - x) * best.nx + (ty - y) * best.ny < 0 and self.port.ray and self.port.ray(x, y, z + 0.4, tx, ty, z + 0.4) ~= nil then return nil end
    return best
end

function B:_tick(dt)
    self:_writes()
    local fresh = self.clock >= self.check_at
    if fresh then
        self.check_at = self.clock + 0.5
        local id = self.o.here()
        self.id = id and self:_home(id) and id or nil
    end
    local id = self.id
    local s = id and self.homes[id]
    self.runtime:tick(dt)
    if s then
        for _, win in ipairs(s.list) do
            if win.moving then move(self, id, s, win, dt) elseif fresh and win.dress == "r" then show(self, id, s, win) end
        end
        if fresh then check(self, id, s) end
    end
    local e, g = self.port.pressed(), self.port.next()
    self.use:step(dt)
    if self.use:active() then
        if self.o.busy and self.o.busy() then self.use:release("menu") end
        self.best = nil
        return self:_hint(nil)
    end
    if not s or #s.list == 0 then self.best = nil return self:_hint(nil) end
    local b = self:_before(e or g)
    if not b then return self:_hint(nil) end
    local shut = b.win.shut
    if e or g and #s.list > 1 then
        self:_press(b, not e)
        return self:_hint(nil)
    end
    self.use:warm(shut and "raise" or "lower")
    self:_hint(shut and B.TEXT.raise or B.TEXT.lower, #s.list > 1 and (shut and B.TEXT.all_up or B.TEXT.all_down) or nil, b.x, b.y, b.z + B.HIGH)
end

-- Seldom asked for: in vcl_blinds_more, loaded when they are asked for.
-- (what the functions below share with this module)
B._own = { on = on, height = height }
require("vcl_memory").parts(B, "vcl_blinds_more", { "pack", "_text", "get", "set", "_press" })

-- For where he is: in vcl_blinds_near, loaded when they are asked for.
-- (what the functions below share with this module)
B._near = { furnish = furnish, gather = gather }
require("vcl_memory").parts(B, "vcl_blinds_near", { "openings", "sheets", "unpack", "version", "list", "count", "daylight" })

return B
