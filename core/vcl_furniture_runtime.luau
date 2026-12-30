-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL Interiors runtime: turns the items of vcl_interiors into objects of the game, and back.
--
-- The game gives no handle when an object is asked for (VISE::_CREATE_OBJECT): the object appears later at the
-- very spot asked for, and we look for it there. So every item goes through want -> asked -> live, and:
--   * an object already standing at an item's spot is taken over instead of asked for again (script reload,
--     story save loaded): no duplicates;
--   * an object that arrives after its item was removed is deleted on arrival (kept on a watch list);
--   * an object that is slow to come is NOT asked for a second time while the first request may still be
--     served: it only stops holding a place in the queue. A second request is sent after GIVE_UP seconds;
--   * requests still open when the script stops are written down (opts.prefs) and cleaned up at the next start;
--   * only handles this module took are ever moved or deleted: nothing of the game's own is touched;
--   * an item can be put to rest (set_resting): its object leaves the world for a while, the item stays in the save.
--     Which ones, and when, is the business of vcl_performance. What the player touches never rests.
-- Furniture is created when the player comes near a property and removed when he leaves (two distances,
-- so standing on the limit does not make it flicker), a few objects per step, never all at once.
-- `world` is the game port (Ports.props in vcl_ports); a fake one is used by the tests.
-- Common subset of Luau and Lua 5.1.

local Claims = require("vcl_claims")

local Runtime = {}
Runtime.__index = Runtime

Runtime.LOAD = 70            -- metres: furniture appears inside this distance
Runtime.UNLOAD = 90          -- metres: and goes beyond this one
Runtime.STEP = 0.05          -- seconds between two working steps
Runtime.PER_STEP = 2         -- objects asked for per step
Runtime.LOOKS = 20           -- items checked per step for an object already standing (cheap, no creation)
Runtime.MAX_PENDING = 6      -- objects waited for at once
Runtime.TIMEOUT = 8          -- seconds before an asked object is called slow (a preview: given up)
Runtime.WIDE = 1             -- seconds before an object that did not come is looked for around its spot: a panel knocked
                             -- off by the player stood across the way in for 8 seconds (seen in game, 27 Dec 2026)
Runtime.GIVE_UP = 120        -- seconds before a slow object is given up and may be asked for again
Runtime.SLOW_LOOK = 0.5      -- seconds between two looks for a slow object
Runtime.ORPHANS = 40         -- open requests remembered across a script stop
Runtime.RETRY = 30           -- seconds before a failed item is tried again
Runtime.MAX_TRIES = 3
-- Models the game makes but never gives back to a script (seen in game on 26 Dec 2026: the shower column stood there,
-- could not be found again and stayed after everything else was cleared). Never asked for.
Runtime.LOST = { mint_shower_01a = true }
Runtime.FIND = 0.12          -- metres around the asked spot where the object is looked for
Runtime.LIST = 1             -- metres around it in which the objects are listed when one we hold hides the others
Runtime.LIST_EVERY = 0.2     -- seconds between two such lists for one awaited object
Runtime.LIST_COST = 4        -- what such a list counts for among the LOOKS of a step
Runtime.STRAY = 2.5          -- metres around it where a slow object is looked for: it came, and was pushed aside
Runtime.WATCH = 120          -- seconds a late object is still waited for, to delete it
Runtime.SCAN = 0.5           -- seconds between two looks at which properties are near
Runtime.PREVIEW_ALPHA = 170
Runtime.RECHECK = 8          -- standing objects checked per step and per property
Runtime.REST_STEP = 4        -- objects put to rest per step
Runtime.BY_HAND = 12         -- up to so many new or moved items at once are the player's hand, more are an import

-- opts.world, opts.interiors, opts.ids() -> property ids, opts.zones(id) -> list of zones (see vcl_geometry),
-- opts.owned(id), opts.distance(zone, x, y, z) (vcl_geometry.zone_distance), opts.log,
-- opts.lift(model) (optional): how far the origin of the model is above its lowest point, in metres. The game stands
--   a new object on its lowest point (measured on 26 Dec 2026), so it is asked for that much lower and comes where
--   its item says.
-- opts.claims (optional): whose object is whose, shared with the other parts that put objects in the world (vcl_claims)
-- opts.tag (start of the log lines, "VCL|INT" by default; "VCL|ARCH" for the runtime that shows the walls)
function Runtime.new(opts)
    local self = setmetatable({}, Runtime)
    self.world = opts.world
    self.interiors = opts.interiors
    self.ids = opts.ids
    self.zones = opts.zones
    self.owned = opts.owned
    self.distance = opts.distance
    self.log = opts.log or function() end
    self.tag = opts.tag or "VCL|INT"
    self.lift = opts.lift or function() return 0 end
    self.may = opts.may      -- may(id) (optional): false while something has to be loaded before the items of this property are asked for
    self.clock, self.step_in, self.scan_in = 0, 0, 0
    self.active = {}         -- [id] = { version, ents = { [uid] = ent }, order = { uid, ... } }
    self.tracked = {}        -- [handle] = true for every object we hold
    self.claims = opts.claims or Claims.new()
    self.watch = {}          -- late arrivals to delete: { model, x, y, z, until_ }
    self.preview = nil
    self.rest = {}           -- [id] = { [uid] = true }: the items whose object is not to stand for now
    self.unknown = {}        -- model names already reported as unknown
    self.errors = 0
    self.stats = { asked = 0, live = 0, adopted = 0, failed = 0, deleted = 0, late = 0, slow = 0 }
    -- Requests the last run left open (script stopped while objects were on their way): an object arriving at
    -- one of those spots is ours and nobody wants it any more, unless an item adopts it first.
    self.prefs, self.settle = opts.prefs, 0
    if self.prefs then
        local ok, list = pcall(self.prefs.get, "orphans")
        if ok and type(list) == "table" then
            -- (what the script before this one took away as it stopped is still there for a moment)
            if type(list[#list]) == "table" and list[#list].gone then self.settle = Claims.AFTER end
            for i = 1, math.min(#list, Runtime.ORPHANS) do
                local o = list[i]
                if type(o) == "table" and type(o.m) == "string" and type(o.x) == "number" and type(o.y) == "number"
                    and type(o.z) == "number" then
                    self.watch[#self.watch + 1] = { model = o.m, x = o.x, y = o.y, z = o.z, until_ = Runtime.WATCH, grace = 2, neighbour = true }
                    self.claims:ask(self.watch[#self.watch], self, o.m, o.x, o.y, o.z)
                end
            end
            if #list > 0 then
                self.log(self.tag .. "|ORPHANS|watched=" .. #self.watch)
                pcall(self.prefs.set, "orphans", {})
            end
        end
    end
    return self
end

local function call(self, name, ...)
    local ok, a, b, c = pcall(self.world[name], ...)
    if ok then return a, b, c end
    self.errors = self.errors + 1
    if self.errors <= 3 then self.log(self.tag .. "|RUNTIME_ERROR|" .. name .. "|" .. tostring(a)) end
    return nil
end

local function pending(self)
    local n = 0
    for _, p in pairs(self.active) do
        for _, e in pairs(p.ents) do
            if e.state == "asked" and not e.slow then n = n + 1 end
        end
    end
    if self.preview and self.preview.state == "asked" then n = n + 1 end
    return n
end

-- Puts a held object exactly where its item says, with its look (preview or final).
local function settle(self, e)
    call(self, "place", e.handle, e.x, e.y, e.z, e.h)
    call(self, "freeze", e.handle, true)
    if self.world.show then call(self, "show", e.handle, not e.hidden) end
    if e.preview then
        call(self, "solid", e.handle, false)
        call(self, "alpha", e.handle, Runtime.PREVIEW_ALPHA)
    else
        call(self, "solid", e.handle, not e.ghost)
        call(self, "alpha", e.handle, nil)
    end
end

local function hold(self, e, handle, adopted)
    e.handle, e.state, e.ask = handle, "live", nil
    e.adopted = adopted
    self.tracked[handle] = true
    self.claims:take(handle, self)
    self.claims:done(e)
    self.stats.live = self.stats.live + 1
    if adopted then self.stats.adopted = self.stats.adopted + 1 end
    settle(self, e)
end

-- The objects of a model around a point, nearest first: { { h, x, y, z }, ... }. Without the whole list (a world that
-- cannot give it), only the nearest one is known.
local function around(self, model, x, y, z, r)
    local list, out = nil, {}
    if self.world.same then list = call(self, "same", model, x, y, z, r) end
    if type(list) ~= "table" then list = { call(self, "find", model, x, y, z, r) } end
    for _, h in ipairs(list) do
        local hx, hy, hz = call(self, "where", h)
        if type(hx) == "number" and type(hy) == "number" and type(hz) == "number" then
            out[#out + 1] = { h = h, x = hx, y = hy, z = hz, d = (hx - x) ^ 2 + (hy - y) ^ 2 + (hz - z) ^ 2 }
        end
    end
    table.sort(out, function(a, b) return a.d < b.d end)
    return out
end

-- The game only tells the nearest object of a model. Where panels stand back to back, that is often a twin we already
-- hold, millimetres away (seen in game on 26 Dec 2026: four panels of a stone partition, on their very spot, found after
-- 8 seconds only). This looks behind it: the nearest object at the spot, or `up` above it, that nobody holds.
-- known (optional): handles that stood there before we asked, never ours.
local function behind(self, model, x, y, z, up, known)
    if not (self.world.same and self.world.where) then return nil end
    for _, o in ipairs(around(self, model, x, y, z, Runtime.LIST)) do
        if not self.tracked[o.h] and not (known and known[o.h]) then
            for _, dz in ipairs(up and up ~= 0 and { 0, up } or { 0 }) do
                if (o.x - x) ^ 2 + (o.y - y) ^ 2 + (o.z - z - dz) ^ 2 <= Runtime.FIND ^ 2
                    and not self.claims:theirs(o.h, self, model, self.world.where, x, y, z + dz) then
                    return o.h
                end
            end
        end
    end
    return nil
end

-- An object of this model at this spot that nobody holds yet. Second result: true when what stands there is held or
-- known not to be ours, and may hide another one (see behind).
local function look(self, model, x, y, z, known)
    local h = call(self, "find", model, x, y, z, Runtime.FIND)
    if h ~= nil and not self.tracked[h] and not (known and known[h]) and not self.claims:theirs(h, self, model, self.world.where, x, y, z) then return h end
    return nil, h ~= nil
end

-- The same for an object on its way: at its item's spot, or where the game stands it when our correction for its
-- origin did not count (a model whose box we know badly).
local function arrived(self, e)
    local h, hidden = look(self, e.model, e.ask.ax, e.ask.ay, e.ask.az, e.ask.known)
    if h == nil and e.ask.lifted and e.ask.lifted ~= 0 then
        local more
        h, more = look(self, e.model, e.ask.ax, e.ask.ay, e.ask.az + e.ask.lifted, e.ask.known)
        hidden = hidden or more
    end
    -- A preview adopts nothing that stood there before it: with a stranger around, only the usual look.
    if h == nil and hidden and not (e.preview and e.ask.neighbour) and self.clock >= (e.ask.list_at or 0) then
        e.ask.list_at = self.clock + Runtime.LIST_EVERY
        h = behind(self, e.model, e.ask.ax, e.ask.ay, e.ask.az, e.ask.lifted, e.ask.known)
    end
    return h
end

-- Does an item of ours still wait for an object of this model at this spot?
local function wanted(self, model, x, y, z)
    for _, p in pairs(self.active) do
        for _, o in pairs(p.ents) do
            if o.model == model and o.state ~= "live" and o.state ~= "gone" and o.state ~= "invalid" and o.state ~= "rest"
                and o.state ~= "kept" and math.abs((o.ask and o.ask.ax or o.x) - x) < 2 * Runtime.FIND and math.abs((o.ask and o.ask.ay or o.y) - y) < 2 * Runtime.FIND
                and math.abs((o.ask and o.ask.az or o.z) - z) < 2 * Runtime.FIND then
                return true
            end
        end
    end
    return false
end

-- Does something nobody of VCL holds or waits for stand around this spot? Then nothing would tell a lost object of ours
-- from the game's own. What another part of VCL holds (the walls of the room, made of the same panels) is no stranger.
-- Returns their handles, { [handle] = true }, or nil when there is none.
local function strangers(self, e)
    if not self.world.where then return {} end
    if call(self, "find", e.model, e.x, e.y, e.z, Runtime.STRAY) == nil then return nil end      -- the usual case, one look
    local known = nil
    for _, o in ipairs(around(self, e.model, e.x, e.y, e.z, Runtime.STRAY)) do
        if not self.tracked[o.h] and self.claims.held[o.h] == nil
            and not self.claims:awaited(e.model, o.x, o.y, o.z, Runtime.FIND, e.ask.unsure and Runtime.STRAY or math.abs(e.ask.lifted or 0)) then
            known = known or {}
            known[o.h] = true
        end
    end
    return known
end

-- A slow object may have come and been knocked off its spot before we saw it (seen in game on 26 Dec 2026: a
-- partition panel created where the player stood, left loose across the way, then asked for a second time).
-- Looks wider for it, behind the panels that already stand too: in a partition they are nearer than a panel pushed
-- more than its own width away. An object standing on the spot of another item of the same model is that item's own.
local function stray(self, e)
    -- Something of the same model stood around before we asked: from here on nothing tells ours from the game's own,
    -- so nothing is taken. The piece stays missing rather than one of the game's objects being moved.
    if not self.world.where or e.ask.neighbour then return nil end
    local h, x, y, z
    for _, o in ipairs(around(self, e.model, e.ask.ax, e.ask.ay, e.ask.az, Runtime.STRAY)) do
        if not self.tracked[o.h] and not self.claims:theirs(o.h, self, e.model, self.world.where, e.ask.ax, e.ask.ay, e.ask.az) then
            h, x, y, z = o.h, o.x, o.y, o.z
            break
        end
    end
    if h == nil then return nil end
    for _, p in pairs(self.active) do
        for _, o in pairs(p.ents) do
            if o ~= e and o.model == e.model and o.state ~= "live" and o.state ~= "gone" then
                local a = o.ask
                local ox, oy, oz = a and a.ax or o.x, a and a.ay or o.y, a and a.az or o.z
                if math.abs(ox - x) < Runtime.FIND and math.abs(oy - y) < Runtime.FIND and math.abs(oz - z) < Runtime.FIND then
                    return nil
                end
            end
        end
    end
    self.stats.stray = (self.stats.stray or 0) + 1
    if self.stats.stray <= 10 then
        self.log(string.format("%s|STRAY|%s|%.2f|%.2f|%.2f|from=%.2f|%.2f|%.2f", self.tag, e.model, e.ask.ax, e.ask.ay, e.ask.az, x, y, z))
    end
    return h
end

-- Our objects are frozen on their spot: a handle that now answers from far away was given by the game to an object of its
-- own, and one that another part of VCL holds is that part's. Neither is ours to delete.
Runtime.STRANGER = 5
local function stranger(self, e)
    local holder = self.claims.held[e.handle]
    if holder ~= nil and holder ~= self then return true end
    if not self.world.where then return false end
    local x, y, z = call(self, "where", e.handle)
    if type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then return false end
    if (x - e.x) ^ 2 + (y - e.y) ^ 2 + (z - e.z) ^ 2 <= Runtime.STRANGER ^ 2 then return false end
    self.log(self.tag .. "|STRANGER|left alone|" .. e.model)
    return true
end

local function drop(self, e)
    self.claims:done(e)
    if e.handle then
        self.tracked[e.handle] = nil
        self.claims:free(e.handle, self)
        if call(self, "exists", e.handle) and not stranger(self, e) then
            call(self, "delete", e.handle)
            self.claims:leave(e.handle, e.model, e.x, e.y, e.z)
            self.stats.deleted = self.stats.deleted + 1
        end
        e.handle = nil
    elseif e.state == "asked" then
        -- Asked for and not here yet: watch the spot and delete it when it arrives.
        self.watch[#self.watch + 1] = { model = e.model, x = e.ask.ax, y = e.ask.ay, z = e.ask.az, until_ = self.clock + Runtime.WATCH,
            known = e.ask.known, neighbour = e.ask.neighbour }
        self.claims:ask(self.watch[#self.watch], self, e.model, e.ask.ax, e.ask.ay, e.ask.az)      -- still ours meanwhile
    end
    e.state = "gone"
end

-- Takes over an object already standing at the item's spot (left by an earlier load of the script, or by
-- the story save we just came back to). Done once per item, before anything is asked for. Returns what it cost.
local function adopt(self, e)
    e.looked = true
    local taken, hidden = look(self, e.model, e.x, e.y, e.z)
    if hidden then taken = behind(self, e.model, e.x, e.y, e.z) end
    if taken then hold(self, e, taken, true) end
    return hidden and Runtime.LIST_COST or 1
end

-- A request already sent for this very model and spot, whose object we were going to delete on arrival
-- (an item removed while its object was on its way, then put back by undo): take that request back instead
-- of sending a second one, which would leave two objects on the same spot.
-- Requests that timed out are NOT taken back: the game may have dropped them, so a retry asks again.
local function reclaim(self, e)
    for i = #self.watch, 1, -1 do
        local w = self.watch[i]
        if not w.timed_out and w.model == e.model and math.abs(w.x - e.x) < Runtime.FIND and math.abs(w.y - e.y) < Runtime.FIND
            and math.abs(w.z - e.z) < Runtime.FIND then
            self.claims:done(w)
            table.remove(self.watch, i)
            e.state = "asked"
            e.ask = { ax = w.x, ay = w.y, az = w.z, asked_at = self.clock, known = w.known, neighbour = w.neighbour,
                lifted = e.ask and e.ask.lifted, unsure = e.ask and e.ask.unsure }
            self.claims:ask(e, self, e.model, e.ask.ax, e.ask.ay, e.ask.az)
            return true
        end
    end
    return false
end

-- Asks the game for the object. Returns true when a request was sent.
local function ask(self, e)
    if Runtime.LOST[e.model] or not call(self, "valid", e.model) then
        e.state = "invalid"
        if not self.unknown[e.model] then
            self.unknown[e.model] = true
            self.log(self.tag .. "|MODEL|unknown|" .. e.model)
        end
        return false
    end
    if reclaim(self, e) then return true end
    local ok, lift, unsure = pcall(self.lift, e.model)
    -- What is only of use until the object is there (see hold): where and when it was asked for ; unsure: a model we have
    -- no measure of, it may arrive higher than asked.
    local a = { ax = e.x, ay = e.y, az = e.z, asked_at = self.clock, unsure = ok and unsure == true, lifted = ok and type(lift) == "number" and lift or 0 }
    e.ask = a
    a.known = strangers(self, e)
    a.neighbour = a.known ~= nil
    if call(self, "request", e.model, e.x, e.y, e.z - a.lifted) then
        e.state = "asked"
        self.claims:ask(e, self, e.model, e.ask.ax, e.ask.ay, e.ask.az)
        self.stats.asked = self.stats.asked + 1
        return true
    end
    e.state, e.tries, e.retry_at = "failed", (e.tries or 0) + 1, self.clock + Runtime.RETRY
    return false
end

local function wait_for(self, e)
    if e.slow and self.clock < e.ask.look_at then return end
    local h = arrived(self, e)
    local age = self.clock - e.ask.asked_at
    local wide = e.slow
    if not h and not wide and (e.ask.unsure or age > Runtime.WIDE) and self.clock >= (e.ask.wide_at or 0) then
        wide, e.ask.wide_at = true, self.clock + (e.ask.unsure and Runtime.LIST_EVERY or Runtime.SLOW_LOOK)
    end
    if not h and wide and e.uid and not e.preview then h = stray(self, e) end
    if h then
        e.slow = nil
        hold(self, e, h, false)
    elseif age > Runtime.TIMEOUT and age <= Runtime.GIVE_UP and e.uid and not e.preview then
        -- An item: keep waiting for THIS request (asking again now could give two objects on one spot),
        -- but stop holding a place in the queue.
        if not e.slow then
            e.slow = true
            self.stats.slow = self.stats.slow + 1
            if self.stats.slow <= 10 then
                self.log(string.format("%s|SLOW|%s|%.2f|%.2f|%.2f", self.tag, e.model, e.ask.ax, e.ask.ay, e.ask.az))
            end
        end
        e.ask.look_at = self.clock + Runtime.SLOW_LOOK
    elseif age > Runtime.TIMEOUT then
        e.slow = nil
        e.state, e.tries, e.retry_at = "failed", (e.tries or 0) + 1, self.clock + Runtime.RETRY
        self.stats.failed = self.stats.failed + 1
        self.claims:done(e)
        self.watch[#self.watch + 1] = { model = e.model, x = e.ask.ax, y = e.ask.ay, z = e.ask.az, until_ = self.clock + Runtime.WATCH, timed_out = true,
            known = e.ask.known, neighbour = e.ask.neighbour }
        self.claims:ask(self.watch[#self.watch], self, e.model, e.ask.ax, e.ask.ay, e.ask.az)
        self.log(string.format("%s|MISS|%s|%.2f|%.2f|%.2f|try=%d", self.tag, e.model, e.ask.ax, e.ask.ay, e.ask.az, e.tries))
    end
end

-- Brings the objects of one property in line with its items (new, moved, removed).
local function reconcile(self, id, p)
    local list = self.interiors:list(id)
    local seen, order, touched = {}, {}, {}
    for i = 1, #list do
        local it = list[i]
        seen[it.uid] = true
        order[i] = it.uid
        local e = p.ents[it.uid]
        if not e then
            e = { uid = it.uid, model = it.model, x = it.x, y = it.y, z = it.z, h = it.h, ghost = it.ghost, hidden = it.hidden, state = "want" }
            p.ents[it.uid] = e
            touched[#touched + 1] = e
        elseif not e.preview and (e.x ~= it.x or e.y ~= it.y or e.z ~= it.z or e.h ~= it.h or e.ghost ~= it.ghost or e.hidden ~= it.hidden) then
            e.x, e.y, e.z, e.h, e.ghost, e.hidden = it.x, it.y, it.z, it.h, it.ghost, it.hidden
            if e.state == "live" then settle(self, e) end
            touched[#touched + 1] = e
        end
        e.flags = it.flags
    end
    -- What the player just placed or moved stands, whatever the frame rate, until he leaves.
    if p.known and #touched <= Runtime.BY_HAND then
        for _, e in ipairs(touched) do e.pinned = true end
        p.todo = p.todo or #touched > 0
    end
    p.known = true
    for uid, e in pairs(p.ents) do
        if not seen[uid] then
            if self.preview == e then self.preview = nil end
            drop(self, e)
            p.ents[uid] = nil
        end
    end
    p.order = order
    p.version = self.interiors:version(id)
end

local function nearest(self, id, x, y, z)
    local best = math.huge
    for _, zone in ipairs(self.zones(id) or {}) do
        local d = self.distance(zone, x, y, z)
        if d < best then best = d end
    end
    return best
end

local function scan(self, x, y, z)
    local want = {}
    for _, id in ipairs(self.ids()) do
        local on = self.active[id] ~= nil
        if self.owned(id) then
            local d = nearest(self, id, x, y, z)
            if d < Runtime.LOAD or (on and d < Runtime.UNLOAD) then want[id] = true end
        end
    end
    for id, p in pairs(self.active) do
        if not want[id] then
            local n = 0
            for _, e in pairs(p.ents) do
                if self.preview == e then self.preview = nil end
                drop(self, e)
                n = n + 1
            end
            self.active[id] = nil
            self.log(self.tag .. "|UNLOAD|" .. id .. "|objects=" .. n)
        end
    end
    for id in pairs(want) do
        if not self.active[id] and self.may and not self.may(id) then self.scan_in = 0          -- (asked again at the next step)
        elseif not self.active[id] then
            self.active[id] = { version = -1, ents = {}, order = {}, born = self.clock, todo = self.rest[id] ~= nil }
            self.log(self.tag .. "|LOAD_NEAR|" .. id .. "|items=" .. self.interiors:count(id))
        end
    end
end

-- Brings the objects of a property in line with what is to rest, a few per step.
local function rest(self, id, p)
    local set, left, again = self.rest[id], Runtime.REST_STEP, false
    for i = 1, #p.order do
        local e = p.ents[p.order[i]]
        if e then
            -- An object that was found standing is left alone: nothing proves that it was made by us.
            if set and set[e.uid] and not e.pinned and not e.preview and not e.adopted then
                if e.state == "live" then
                    if left > 0 then
                        left = left - 1
                        if self.lit == e then self.lit = nil end
                        drop(self, e)
                        e.state = "rest"
                    else
                        again = true
                    end
                elseif e.state == "want" and e.looked then
                    e.state = "rest"
                elseif e.state == "want" or (e.state == "asked" and not e.slow) then
                    again = true            -- looked for, or on its way: first it comes
                end
            elseif e.state == "rest" then
                e.state, e.looked, e.tries = "want", false, 0
            end
        end
    end
    p.todo = again
end

-- self.most(id) (optional, set by the entry script): how many objects of this property may stand for now, or nil for all of them (the
-- game has a fixed store of objects: vcl_lobby). Over it, those farthest from the player leave the world, as when he goes away ; they
-- come back when there is room. Returns how many more may be asked for.
function Runtime:stands(id)
    local n, p = 0, self.active[id]
    for _, e in pairs(p and p.ents or {}) do if e.handle or e.state == "asked" then n = n + 1 end end
    return n
end
local function thin(self, p, most)
    local n, live = 0, {}
    for i = 1, #p.order do
        local e = p.ents[p.order[i]]
        if e and e.handle or e and e.state == "asked" then
            n = n + 1
            -- (one that was found standing is left alone, as in rest)
            if e.state == "live" and not e.preview and not e.adopted then live[#live + 1] = e end
        end
    end
    if n <= most then return most - n end
    local x, y = call(self, "player")
    if x then table.sort(live, function(a, b) return (a.x - x) ^ 2 + (a.y - y) ^ 2 > (b.x - x) ^ 2 + (b.y - y) ^ 2 end) end
    for i = 1, math.min(n - most, #live) do
        local e = live[i]
        if self.lit == e then self.lit = nil end
        drop(self, e)
        e.state, e.tries = "want", 0
    end
    return 0
end

-- self.cap(id) (optional, set by the entry script): how many items of this property may stand at all (vcl_home_full), or nil: not known
-- now, nothing more is asked for. The first ones, in the order of the list ; the others keep their place in the save and wait ("kept").
Runtime.HOLD_STEP = 30
local function hold_back(self, p, most)
    local n, left = 0, Runtime.HOLD_STEP
    p.kept = 0
    for i = 1, #p.order do
        local e = p.ents[p.order[i]]
        if e and e.state ~= "invalid" then
            n = n + 1
            if n > most then
                p.kept = p.kept + 1
                if e.state ~= "kept" and not e.preview and left > 0 then
                    if e.handle or e.state == "asked" then left = left - 1 drop(self, e) end
                    if self.lit == e then self.lit = nil end
                    e.state, e.slow, e.adopted = "kept", nil, nil
                end
            elseif e.state == "kept" then
                e.state, e.looked, e.tries = "want", false, 0
            end
        end
    end
end
-- How many of its items are held back, and whether this one is.
function Runtime:kept(id, uid)
    local p = self.active[id]
    if uid ~= nil then return p ~= nil and p.ents[uid] ~= nil and p.ents[uid].state == "kept" end
    return p and p.kept or 0
end

local function work(self)
    local waiting = pending(self)
    local budget, looks = Runtime.PER_STEP, Runtime.LOOKS
    local pv = self.preview
    if pv and not pv.uid then
        if pv.state == "asked" then wait_for(self, pv)
        elseif pv.state == "want" and waiting < Runtime.MAX_PENDING and (not self.claims.room or self.claims.room() > 0) then
            -- Never adopt for a preview: an object already standing there is not ours to take (and to delete
            -- on cancel).
            pv.looked = true
            if ask(self, pv) then waiting = waiting + 1 end
        end
    end
    for id, p in pairs(self.active) do
        if p.version ~= self.interiors:version(id) then reconcile(self, id, p) end
        if p.todo then rest(self, id, p) end
        local cap = self.cap and self.cap(id)
        if cap then hold_back(self, p, cap) end
        local most = self.most and self.most(id)
        local free = most and thin(self, p, most) or math.huge
        if self.cap and not cap then free = 0 end
        if budget > 0 and self.claims.room then free = math.min(free, self.claims.room()) end
        -- (nothing comes before what stood until now is gone: an import, another home)
        if budget > 0 and p.loading ~= false and (self.clock < self.settle or not self.claims:clear(self.world)) then free = 0 end
        local loading = false
        -- A few standing objects are checked each step: the game may have removed them (a story save loaded,
        -- the area streamed out). A lost one is asked for again; its old handle is never used again.
        local n = #p.order
        for _ = 1, math.min(Runtime.RECHECK, n) do
            p.cursor = (p.cursor or 0) % n + 1
            local e = p.ents[p.order[p.cursor]]
            if e and e.state == "live" and not call(self, "exists", e.handle) then
                self.tracked[e.handle] = nil
                self.claims:free(e.handle, self)
                e.handle, e.state, e.looked, e.tries = nil, "want", false, 0
                self.stats.lost = (self.stats.lost or 0) + 1
                if self.stats.lost <= 5 then self.log(self.tag .. "|LOST|" .. id .. "|" .. e.model) end
            end
        end
        for i = 1, #p.order do
            local e = p.ents[p.order[i]]
            if e then
                if e.state == "asked" then
                    wait_for(self, e)
                    if e.state == "asked" and not e.slow then loading = true end
                elseif e.state == "want" or (e.state == "failed" and e.tries < Runtime.MAX_TRIES and self.clock >= e.retry_at) then
                    if not e.looked then
                        if looks > 0 and self.clock >= self.settle then     -- (nor is one on its way out taken over)
                            looks = looks - adopt(self, e)
                        end
                    elseif budget > 0 and free > 0 and waiting < Runtime.MAX_PENDING then
                        budget, free = budget - 1, free - 1
                        if ask(self, e) then waiting = waiting + 1 end
                    end
                    if e.state == "want" or e.state == "asked" then loading = true end
                end
            end
        end
        p.loading = loading
        if not loading and not p.load_seconds then p.load_seconds = self.clock - p.born end
    end
    -- Late arrivals nobody wants any more.
    for i = #self.watch, 1, -1 do
        local w = self.watch[i]
        local h, hidden = nil, false
        if not w.grace or self.clock > w.grace then h, hidden = look(self, w.model, w.x, w.y, w.z, w.known) end
        -- Behind one we hold, only when no item waits for an object there (that one would be the item's), and never
        -- where something that is not ours stood before we asked: this deletes.
        if hidden and not w.neighbour and self.clock >= (w.list_at or 0) and not wanted(self, w.model, w.x, w.y, w.z) then
            w.list_at = self.clock + Runtime.SLOW_LOOK
            h = behind(self, w.model, w.x, w.y, w.z)
        end
        if h then
            call(self, "delete", h)
            self.claims:leave(h, w.model, w.x, w.y, w.z)
            self.stats.late = self.stats.late + 1
            table.remove(self.watch, i) self.claims:done(w)
        elseif self.clock > w.until_ then
            table.remove(self.watch, i) self.claims:done(w)
        end
    end
end

function Runtime:tick(dt)
    self.clock = self.clock + dt
    self.step_in = self.step_in - dt
    if self.step_in > 0 then return end
    self.step_in = Runtime.STEP
    self.scan_in = self.scan_in - Runtime.STEP
    if self.scan_in <= 0 then
        self.scan_in = Runtime.SCAN
        local x, y, z = call(self, "player")
        if x then scan(self, x, y, z) end
    end
    work(self)
end

-- Counts for the menu and the log: items wanted, objects standing, still loading, failed, unknown models.
function Runtime:status(id)
    local p = self.active[id]
    local s = { active = p ~= nil, items = 0, live = 0, loading = 0, slow = 0, failed = 0, invalid = 0, resting = 0 }
    if p then
        for _, e in pairs(p.ents) do
            s.items = s.items + 1
            if e.state == "live" then s.live = s.live + 1
            elseif e.state == "asked" and e.slow then s.slow = s.slow + 1
            elseif e.state == "want" or e.state == "asked" then s.loading = s.loading + 1
            elseif e.state == "failed" then s.failed = s.failed + 1
            elseif e.state == "invalid" then s.invalid = s.invalid + 1
            elseif e.state == "rest" then s.resting = s.resting + 1 end
        end
    end
    return s
end

-- Rest --------------------------------------------------------------------------------------------------------
-- The items of a property whose object is not to stand for now, { [uid] = true }, or nil for none. Kept when the player
-- leaves: on the way back they are not created. The items themselves, and the save, are never touched.
function Runtime:set_resting(id, set)
    if set ~= nil and type(set) ~= "table" then set = nil end
    if set == nil and self.rest[id] == nil then return end
    self.rest[id] = set
    if self.active[id] then self.active[id].todo = true end
end

function Runtime:wake_all()
    for id in pairs(self.rest) do
        self.rest[id] = nil
        if self.active[id] then self.active[id].todo = true end
    end
end

function Runtime:is_resting(id, uid)
    local p = self.active[id]
    local e = p and p.ents[uid]
    return e ~= nil and e.state == "rest"
end

-- The player wants this one: it comes back and stays until he leaves. True when it was at rest.
function Runtime:wake(id, uid)
    if not self:is_resting(id, uid) then return false end
    self.active[id].ents[uid].pinned = true
    self.active[id].todo = true
    return true
end

-- Nothing on its way, nothing about to go: what is measured now is the home as it stands.
function Runtime:settled(id)
    local p = self.active[id]
    return p ~= nil and p.load_seconds ~= nil and not p.loading and not p.todo and p.version == self.interiors:version(id)
end

-- The item the player aims at in edit mode is shown slightly see-through; nil clears it.
Runtime.HIGHLIGHT_ALPHA = 205
function Runtime:highlight(id, uid)
    local p = id and self.active[id]
    local e = p and uid and p.ents[uid] or nil
    if e and (e.state ~= "live" or e.preview) then e = nil end
    local old = self.lit
    if old == e then return end
    self.lit = e
    if old and old.handle and old.state == "live" and not old.preview then pcall(self.world.alpha, old.handle, nil) end
    if e then pcall(self.world.alpha, e.handle, Runtime.HIGHLIGHT_ALPHA) end
end

-- Preview ------------------------------------------------------------------------------------------------
-- One see-through object without collision that follows the editor. It is the SAME object from the first
-- look to the final place: it is moved, never created again.

function Runtime:preview_begin(model, x, y, z, h)
    self:preview_end()
    self.preview = { model = model, x = x, y = y, z = z, h = h, preview = true, state = "want" }
end

-- Takes an existing item as the preview (to move it). False when its object is not standing yet.
function Runtime:preview_borrow(id, uid)
    self:preview_end()
    local p = self.active[id]
    local e = p and p.ents[uid]
    if not e or e.state ~= "live" then return false end
    e.preview, e.pinned = true, true
    self.preview = e
    settle(self, e)
    return true
end

function Runtime:preview_move(x, y, z, h)
    local e = self.preview
    if not e then return end
    if e.x == x and e.y == y and e.z == z and e.h == h then return end
    e.x, e.y, e.z, e.h = x, y, z, h
    if e.state == "live" then call(self, "place", e.handle, x, y, z, h) end
end

-- "loading", "live", "failed", "invalid" or nil when there is no preview.
function Runtime:preview_state()
    local e = self.preview
    if not e then return nil end
    if e.state == "want" or e.state == "asked" then return "loading" end
    return e.state
end

-- Ends the preview. For a borrowed item, the object goes back to where its item says.
function Runtime:preview_end()
    local e = self.preview
    if not e then return end
    self.preview = nil
    if e.uid then
        e.preview = nil
        local it = nil
        for id, p in pairs(self.active) do
            if p.ents[e.uid] == e then
                it = self.interiors:get(id, e.uid)
                p.version = -1          -- have reconcile check it again
            end
        end
        if it then e.x, e.y, e.z, e.h, e.ghost = it.x, it.y, it.z, it.h, it.ghost end
        if e.state == "live" then settle(self, e) end
    else
        drop(self, e)
    end
end

-- The new item `uid` of property `id` keeps the preview object: nothing is created twice.
function Runtime:preview_commit(id, uid)
    local e = self.preview
    if not e or e.uid then return false end
    local it = self.interiors:get(id, uid)
    if not it then
        self:preview_end()
        return false
    end
    local p = self.active[id]
    if not p then
        p = { version = -1, ents = {}, order = {}, born = self.clock, known = true }
        self.active[id] = p
    end
    self.preview = nil
    e.preview, e.uid, e.pinned = nil, uid, true
    e.x, e.y, e.z, e.h, e.ghost = it.x, it.y, it.z, it.h, it.ghost
    p.ents[uid] = e
    p.order[#p.order + 1] = uid
    p.version = -1          -- have the next step compare everything again (nothing is created twice)
    if e.state == "live" then settle(self, e) end
    return true
end

-- Removes every object we hold (script unload, or the player asks). Items stay in the save.
function Runtime:unload()
    local n = 0
    -- What was asked for and is not here yet cannot be deleted now: write the spots down for the next start.
    local open = {}
    local function note(model, x, y, z)
        if #open < Runtime.ORPHANS then open[#open + 1] = { m = model, x = x, y = y, z = z } end
    end
    if self.preview and self.preview.state == "asked" then
        note(self.preview.model, self.preview.ask.ax, self.preview.ask.ay, self.preview.ask.az)
    end
    for _, p in pairs(self.active) do
        for _, e in pairs(p.ents) do
            if e.state == "asked" then note(e.model, e.ask.ax, e.ask.ay, e.ask.az) end
        end
    end
    for _, w in ipairs(self.watch) do note(w.model, w.x, w.y, w.z) end
    if self.preview and not self.preview.uid then
        drop(self, self.preview)
        n = n + 1
    end
    self.preview = nil
    for id, p in pairs(self.active) do
        for _, e in pairs(p.ents) do
            drop(self, e)
            n = n + 1
        end
        self.active[id] = nil
    end
    for _, w in ipairs(self.watch) do self.claims:done(w) end
    self.watch = {}
    if n > Claims.FEW then open[#open + 1] = { gone = n } end
    if self.prefs and #open > 0 then pcall(self.prefs.set, "orphans", open) end
    self.log(self.tag .. "|UNLOAD_ALL|objects=" .. n)
    return n
end

return Runtime
