-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL life: puts the rental life together. Tenants, repairs, wishes, rent, work by hand, tenants in person: each has its own
-- module that knows nothing of the others; who tells what to whom, and in which order they run, is here.
--
--   Life.new   the rules, the store, the bills, the value, the state of the homes, the incidents, the tenants. Needs only
--              the core and the rentals.
--   life:join  the works, the hands, the pages, the people. Needs the homes at doors, the furniture, the builders.
--
-- One of them failing never stops the others nor the caller: each runs under guard and its fault is written down a few
-- times, not at every tick. No game call here: the game is behind the ports handed over.
-- Common subset of Luau and Lua 5.1.

local G = require("vcl_geometry")
local Finish = require("vcl_finishes")
local Remote = require("vcl_remote")
local Shell = require("vcl_shell")
local Fixtures = require("vcl_memory").spare("vcl_fixtures")

local Life = {}
Life.__index = Life

Life.SAID = 4           -- times the faults of one module are written down
-- Messages on the screen: never two within NOTE_GAP seconds of play, NOTE_BURST at most in a row, then NOTE_HOUR an hour.
-- What comes meanwhile is told in one message ; nothing is lost, the app has it all. A threat does not wait for its turn.
Life.NOTE_GAP, Life.NOTE_BURST, Life.NOTE_HOUR = 12, 5, 12

-- opts: core, rentals ; log(text) ; notify(text) ; slots (Ports.home_slots()) ; distance(id) -> metres to the entrance or nil ;
--   random() (optional)
function Life.new(opts)
    local self = setmetatable({}, Life)
    self.core, self.rentals, self.log = opts.core, opts.rentals, opts.log or function() end
    self.faults, self.gen = {}, nil
    local core, rentals, log = self.core, self.rentals, self.log
    self.rules = require("vcl_rules").new({ core = core, log = log })
    self.show, self.turns, self.hush, self.held = opts.notify, Life.NOTE_BURST, 0, nil
    -- Messages on the screen may be switched off: they stay in the app. kind: "urgent", or nothing.
    local function notify(text, kind)
        if not self.rules:on("notices") or not self.show then return end
        local h = self.held or { n = 0, rents = 0, sum = 0 }
        local rent = string.match(text, "^Rent received: ([%d ]+) %$")
        if rent then
            h.rents, h.sum, h.rent = h.rents + 1, h.sum + (tonumber((rent:gsub(" ", ""))) or 0), text
        elseif kind == "urgent" and not h.urgent then
            h.n, h.first, h.urgent = h.n + 1, text, true
        else
            h.n, h.first = h.n + 1, h.first or text
        end
        self.held = h
        self:_tell(0)
    end
    self.notify = notify
    self.store = require("vcl_home_store").new({ slots = opts.slots, core = core, log = log })
    self.pay = require("vcl_pay").new({ core = core, log = log, count = function(a, b) rentals:count_money(a, b) end })
    self.parts = require("vcl_payments").new({ core = core, pay = self.pay, log = log })      -- homes dearer than what BuckMe can hold
    self.upkeep = require("vcl_upkeep").new({ core = core, store = self.store, rentals = rentals, rules = self.rules, log = log,
        tenants_care = function(id) return self.tenants and self.tenants:care(id) end,
        household = function(id)
            local t = self.tenants and self.tenants:get(id)
            return t and t.household
        end })
    self.value = require("vcl_value").new({ core = core, store = self.store, state = function(id) return self.upkeep:general(id) end, log = log,
        more = function(id, rent) return self.places:adds(id, rent) end })
    -- self.garage: the garages (vcl_garage), given by the caller when there are any.
    self.places = require("vcl_let_places").new({ core = core, rentals = rentals, store = self.store, value = self.value, log = log,
        tenants = function() return self.tenants end, garage = function() return self.garage end })
    self.incidents = require("vcl_incidents").new({ core = core, rentals = rentals, log = log, notify = notify, random = opts.random,
        distance = opts.distance, rules = self.rules, store = self.store, upkeep = self.upkeep,
        care = function(id) return self.tenants and self.tenants:care(id) end,
        equipment = function(id) return self.letting and self.letting:pieces(id) or {} end,
        traits = function(id) return self.letting and self.letting:traits(id) or {} end,
        on_minded = function(id, i) if self.tenants then self.tenants:event(id, "ignored", { sev = i.sev }) end end,
        on_fixed = function(id, i)
            if self.letting then self.letting.sig = nil end
            if self.tenants then self.tenants:event(id, "fixed", { how = i.how, days = i.days, sev = i.sev }) end
        end })
    self.tenants = require("vcl_tenants").new({ core = core, rentals = rentals, store = self.store, rules = self.rules, pay = self.pay,
        log = log, notify = notify, random = opts.random, more = self.places.more,
        facts = function(id) return self.letting and self.letting:facts(id) or nil end,
        cost = function(id, wish) return self.letting and self.letting:cost(id, wish) or nil end,
        on_damage = function(id, points)
            for _, k in ipairs({ "furniture", "finishes" }) do self.upkeep:hit(id, k, points) end
        end })
    core.valuer = function(id, usual, paid)
        if not self.store:ready() then return usual end
        return self.value:resale(id, usual, paid)
    end
    core.spent_on = function(id) return self.store:ready() and self.value:works(id).spent or 0 end
    return self
end

-- Shows what waits to be told, when its turn has come.
function Life:_tell(dt)
    self.turns, self.hush = math.min(Life.NOTE_BURST, self.turns + dt * Life.NOTE_HOUR / 3600), math.max(0, self.hush - dt)
    local h = self.held
    if not h or not self.loud and (self.hush > 0 or self.turns < 1 and not (h.urgent and self.turns > -Life.NOTE_BURST)) then return end
    self.held = nil
    local rents = h.rents > 1 and "Rents received: " .. require("vcl_incidents").money(h.sum) .. " from " .. h.rents .. " homes." or h.rent
    local text = h.first
    if h.n == 0 then
        text = rents
    else
        local more = h.n > 1 and " (+" .. (h.n - 1) .. " more in the app)" or ""
        if #text + #more > 150 then text = text:sub(1, 146 - #more) .. "..." end
        text = text .. more
        if rents and #text + #rents < 150 then text = text .. " " .. rents end
    end
    self.turns, self.hush = self.turns - 1, Life.NOTE_GAP
    self.log("VCL|LIFE|TOLD|" .. (h.n + h.rents) .. "|" .. text)
    self.show(text)
end

-- What vcl_rentals asks and tells. It is made before the life begins: get() -> the life, or nil.
function Life.rentals_opts(get)
    local function with(fn) return function(...) local l = get() if l then return fn(l, ...) end end end
    return {
        name_of = with(function(l, id, i) return l.tenants:name(id, i) end),
        quote = with(function(l, id) return l.store:ready() and l.value:rent(id) or nil end),
        on_let = with(function(l, id, i, seed) l.tenants:on_let(id, i, seed) end),
        -- Without the pages nobody could choose: a tenant simply moves in.
        visitors = with(function(l, id, rent) return l.pages and l.tenants:visitors(id, rent) or 0 end),
        chosen = with(function(l, id)
            local list = l.tenants:candidates(id)
            return list and list[1]
        end),
        on_stop = with(function(l, id, why)
            l.tenants:on_stop(id, why)
            if l.letting then l.letting.visits[id] = nil end
            if l.people then l.people:clear(id, "the lease is over") end
        end),
        -- A home at a door is bare until the player furnishes it. The others come with what the game put in them.
        may_offer = function(id)
            local l = get()
            if not l or not l.letting or not l.o.home(id) or l.o.furnish.interiors.state ~= "ready" then return true end
            if (l.letting:pieces(id).bed or 0) > 0 then return true end
            return false, "no_bed"
        end,
        may_leave = function(id)
            local l = get()
            if not l then return true end
            return l.tenants:may_leave(id)
        end,
    }
end

-- o: development (vcl_development) ; home(id) -> the record of a home at a door, or nil ; looks ; furnish (vcl_interiors_app) ;
--   standing(id) (optional) -> does a home without a door of ours stand (a villa) ; remote() -> vcl_remote_runtime or nil ; here() -> x, y, z of the player or nil ;
--   hand_port, people_port ; note = { get, set } ; hour() ; busy() -> a menu or a passage has the player ;
--   door_key() -> E belongs to a door or to a seat in use ; hint(name, text or nil) ; say(text) ; open(id) (the page of a tenant) ;
--   catalog() (opens the furnishing) ; props (Ports.props()), claims: for the bags a tenant leaves (vcl_mess), optional
function Life:join(o)
    self.o = o
    local core, log, life = self.core, self.log, self
    local function stands(id)
        local r = o.remote()
        local s = r and r.shells[id]
        return s and s.done and not s.bad and s or nil
    end
    self.stands = stands
    if o.remote() then
        self.paint = require("vcl_paint").new({ store = self.store, shells = o.remote(), home = o.home, log = log,
            set_finish = function(id, finish) return o.looks.set(id, finish) end })
    end
    self.hand = require("vcl_handwork").new({ port = o.hand_port, log = log, say = o.say, busy = o.busy,
        taken = o.door_key, hint = function(text) o.hint("hand", text) end })
    local function items(id) return o.furnish.interiors:list(id) end
    local function frame(id) local s = stands(id) return s and s.frame or nil end
    local function walls(id) local a = o.furnish.architect return a and a:walls(id) or {} end
    if o.props then
        self.mess = require("vcl_mess").new({ props = o.props, claims = o.claims, log = log, home = o.home, frame = frame, items = items, walls = walls,
            where = function() return self:where() end, incident = function(id) return self.incidents:type_at(id) end,
            def = function(model) return o.furnish.catalog:def(model) end })
    end
    self.letting = require("vcl_letting").new({ core = core, store = self.store, rules = self.rules, pay = self.pay, value = self.value,
        rentals = self.rentals, incidents = self.incidents, tenants = self.tenants, development = o.development, upkeep = self.upkeep,
        log = log, notify = self.notify, paint = self.paint, hand = self.hand,
        items = items, mess_at = self.mess and function(id, kind) return self.mess:at(id, kind) end or nil,
        items_version = function(id) return o.furnish.interiors.state .. o.furnish.interiors:version(id) end,
        home = o.home,
        frame = frame, walls = walls,
        where = function() return self:where() end })
    -- (as vcl_letting_pages.new makes it, and nothing of that module before a page is opened)
    self.pages = setmetatable({ draft = {}, core = core, rentals = self.rentals, tenants = self.tenants, incidents = self.incidents,
        letting = self.letting, value = self.value, upkeep = self.upkeep, development = o.development, rules = self.rules, pay = self.pay, places = self.places,
        catalog = o.catalog, log = log,
        on_calm = function(id, way) if life.people then life.people:settled(id, way) end end },
        { __index = require("vcl_memory").spare("vcl_letting_pages") })
    if o.people_port then
        self.people = require("vcl_people").new({ port = o.people_port, rules = self.rules, tenants = self.tenants, log = log,
            near = function() return life:let_homes() end, home = function(id) return life:home_of(id) end,
            def = function(model) return o.furnish.catalog:def(model) end, kind = function(model) return Fixtures.kind(model) end,
            hint = function(text) o.hint("people", text) end, say = o.say, open = o.open, gen = function() return core.gen end,
            busy = o.busy, taken = function() return o.door_key() or life.hand:offering() or life.hand:active() end, note = o.note,
            on_hurt = function(id, dead) life.tenants:event(id, "hurt", { dead = dead }) end })
    end
end

-- WHERE HE IS --------------------------------------------------------------------------------------------------
local function zones_of(core, id)
    local e = core.index[id]
    return e and type(e.interior) == "table" and e.interior or {}
end

-- The home he owns and stands in, let or not ; nil elsewhere.
function Life:where()
    local r = self.o.remote()
    if r and r.inside then return self.core.state.owned[r.inside] and r.inside or nil end
    local x, y, z = self.o.here()
    if not x then return nil end
    for id in pairs(self.core.state.owned) do
        if not self.o.home(id) then
            for _, zone in ipairs(zones_of(self.core, id)) do if G.inside(zone, x, y, z) then return id end end
        end
    end
    return nil
end

function Life:let_homes()
    local out = {}
    if not self.core.ready then return out end
    for id in pairs(self.rentals.homes) do if self.rentals:rented(id) and self.core.state.owned[id] then out[#out + 1] = id end end
    return out
end

-- A home as vcl_people wants it. Its furniture is only listed when it is asked for.
function Life:home_of(id)
    local e, h, furnish = self.core.index[id], self.o.home(id), self.o.furnish
    if not e then return nil end
    local out = { id = id }
    if h then
        local s = self.stands(id)
        local frame = s and s.frame or Remote.shell_frame(h)
        out.frame, out.w, out.d, out.ready = frame, h.w, h.d, s ~= nil
        out.door = { x = h.x, y = h.y, z = h.z, h = h.heading }
        out.inside = function(x, y, z) return Shell.inside(frame, h.w, h.d, x, y, z, 0.3) end
        -- Not in the way in.
        local x, y = G.to_world(frame, 0, 0.9, 0, 0)
        out.avoid = { { x = x, y = y } }
    else
        local zones, p = zones_of(self.core, id), e.entry
        if #zones == 0 or type(p) ~= "table" then return nil end
        out.ready = self.o.standing == nil or self.o.standing(id) == true          -- (a villa is not always there: nobody is put in the air)
        out.door = { x = p.x, y = p.y, z = p.z, h = p.heading or 0 }
        out.inside = function(x, y, z)
            for _, zone in ipairs(zones) do if G.inside(zone, x, y, z) then return true end end
            return false
        end
    end
    return setmetatable(out, { __index = function(t, k)
        if k ~= "pieces" then return nil end
        local list = furnish.interiors:list(id)
        rawset(t, "pieces", list)
        return list
    end })
end

-- WORKS ORDERED FROM "MATERIALS AND LIGHT" ----------------------------------------------------------------------
-- What the builders have to do to go from the finish of a home to this one, or nil: nothing that costs anything.
function Life:change_to(id, finish)
    local now = Finish.shown(self.o.looks.get(id))
    local c, any = { finish = {} }, false
    for _, k in ipairs(Finish.KINDS) do if finish[k] and finish[k] ~= now[k] then c.finish[k], any = finish[k], true end end
    if not any then c.finish = nil end
    if finish.windows ~= nil and finish.windows ~= (now.windows or "") then c.windows, any = finish.windows, true end
    return any and c or nil
end
-- Returns the cost and the days ; 0 when it is free ; or nil and what to say.
function Life:quote(id, finish)
    local c = self:change_to(id, finish)
    if not c or not self.o.development or self.rules:mode().free then return 0, 0 end
    local e, code = self.o.development:estimate(id, c)
    if not e then return nil, require("vcl_letting").say(code) end
    return e.cost, math.max(1, math.ceil(e.days or 1))
end
-- expected: the price he said yes to ; another one is refused.
function Life:order(id, finish, expected)
    local change = self:change_to(id, finish)
    if not change then return false, require("vcl_letting").say("changed") end
    local ok, code = self.o.development:order(id, change, expected)
    return ok, not ok and require("vcl_letting").say(code) or nil
end

-- TICK --------------------------------------------------------------------------------------------------------
function Life:_guard(name, fn, ...)
    local ok, err = pcall(fn, ...)
    if ok then return true end
    local n = (self.faults[name] or 0) + 1
    self.faults[name] = n
    if n <= Life.SAID then self.log("VCL|LIFE|ERROR|" .. name .. "|" .. tostring(err)) end
    return false
end

-- Before vcl_rentals: the saves and the bills.
function Life:before(dt)
    if self.told_gen ~= self.core.gen then self.told_gen, self.held = self.core.gen, nil end      -- of another save
    self:_guard("notices", self._tell, self, dt)
    self:_guard("store", self.store.tick, self.store, dt)
    self:_guard("pay", self.pay.tick, self.pay, dt)
    self:_guard("parts", self.parts.tick, self.parts)
end

-- After vcl_rentals.
function Life:after(dt)
    self:_guard("places", self.places.tick, self.places, dt)
    self:_guard("upkeep", self.upkeep.tick, self.upkeep, dt)
    self:_guard("incidents", self.incidents.tick, self.incidents, dt)
    -- Without the pages nobody could answer a tenant: he asks for nothing then.
    if self.pages then self:_guard("tenants", self.tenants.tick, self.tenants, dt) end
end

-- After vcl_development.
function Life:work(dt)
    if not self.letting or not self.core.ready then return end
    if self.paint then self:_guard("paint", self.paint.tick, self.paint, dt) end
    self:_guard("letting", self.letting.tick, self.letting, dt)
    if self.mess then self:_guard("mess", self.mess.tick, self.mess, dt) end
end

-- The hands: before the seats and the lights, which leave them the key.
function Life:hands(dt)
    local hand = self.hand
    if not hand then return end
    if not self.core.ready or self.gen ~= self.core.gen then
        if self.gen ~= nil then hand:release("save") end
        hand:tasks({})
        if self.letting then self.letting.sig = nil end
        self.gen = self.core.ready and self.core.gen or nil
    end
    hand:step(dt)
end

-- E is for a work, or for somebody.
function Life:has_key()
    return self.hand ~= nil and (self.hand:offering() or self.hand:active()) or self.people ~= nil and self.people:key()
end

-- What the player has not seen yet (the red dot).
function Life:news() return self.incidents:news() + (self.pages and self.tenants:news() or 0) end
function Life:seen()
    self.incidents:seen()
    self.tenants:seen()
end

-- The script stops: the player first.
function Life:unload()
    if self.hand then pcall(self.hand.unload, self.hand) end
    if self.mess then pcall(self.mess.clear, self.mess) end
    if self.people then pcall(self.people.unload, self.people) end
    pcall(self.store.flush, self.store)
end

return Life
