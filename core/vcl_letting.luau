-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL letting: ties the rental life together. What a tenant may wish for in a home, what it costs, how the work gets done
-- (a contractor, the player's own hands, a piece of furniture he puts down), who may go in, and what the player can do
-- on the spot right now.
--
-- The money and the rules are in the modules this one calls:
--   a contractor        vcl_development (its own journal) ; vcl_incidents for a repair
--   materials           vcl_pay, asked once ; what was paid is kept with the home, so a work begun is never paid twice
--   the new rent        vcl_tenants, once the work is really done
--   what works bring    vcl_value
-- "job" in vcl_home_store: the work under way by the player's own hands:
--   m = paint | piece ; u = number of the wish (0: the owner's own idea) ; t = colour ; k = kind of piece ;
--   c = how many of them there were ; p = paid ; a = while the bank is being asked, the ticket of the bill (vcl_pay)
-- "fix": the materials of a repair: u = number of the incident ; p = paid ; a = as above
-- Logic only, no game call. Common subset of Luau and Lua 5.1.

local More = require("vcl_memory").spare("vcl_letting_more")        -- (seldom asked for: loaded when used)
local Store = require("vcl_home_store")
local Fixtures = require("vcl_memory").spare("vcl_fixtures")
local Finish = require("vcl_finishes")

local L = {}
L.__index = L

L.MATERIAL = 0.32           -- the materials alone, as a share of the contractor's price
L.VISIT = 600               -- seconds of play the owner may come and go once the tenant said yes
L.EVERY = 0.5               -- seconds between two looks at what can be done here
L.REACH = 2.4               -- metres
-- What a piece a tenant asks for costs, delivered. Which one is the player's choice, in the catalog.
L.PIECES = { tv = 900, bed = 1200, sofa = 1400, desk = 450, storage = 500, fridge = 1100, washer = 800 }
L.PIECE_NAMES = { tv = "a television", bed = "a bed", sofa = "a sofa", desk = "a desk", storage = "a storage unit",
    fridge = "a fridge", washer = "a washing machine" }

-- opts: core, store, rules, pay, value, rentals, incidents, tenants, development ; log, notify
--   paint (vcl_paint) or nil ; hand (vcl_handwork) or nil
--   items(id) -> { { model, x, y, z, h }, ... } ; items_version(id) -> a value that changes with them
--   home(id) -> the record of a home at a door (vcl_remote) or nil ; frame(id) -> its frame while it stands, or nil
--   mess_at(id, type) -> where the bags of that incident lie, or nil (optional)
--   walls(id) -> its partitions (vcl_architect) ; where() -> the home the player is in, or nil
function L.new(opts)
    local self = setmetatable({}, L)
    for k, v in pairs(opts) do self[k] = v end
    self.log, self.notify = opts.log or function() end, opts.notify or function() end
    self.gen, self.visits, self.since, self.sig, self.kinds, self.counts, self.count_errors = nil, {}, 0, nil, {}, {}, 0
    self.pay:owner("mat", function(b, taken) self:_settled(b, taken, "job") end)
    self.pay:owner("fix", function(b, taken) self:_settled(b, taken, "fix") end)
    return self
end

local function record(self, id, key)
    local text = self.store:get(id, key)
    return text and Store.unpack(text) or nil
end
-- Before something is done: on the disk, or not at all.
local function keep(self, id, key, t) return self.store:set(id, key, t and Store.pack(t) or nil, true) end
-- After it was done: true from now on whatever the disk says, and written as soon as it can be.
local function record_done(self, id, key, t)
    local ok, code = self.store:set(id, key, t and Store.pack(t) or nil)
    if ok then self.store:flush() end
    return ok, code
end

-- WHAT IS IN A HOME -------------------------------------------------------------------------------------------
local function kind_of(self, model)
    local k = self.kinds[model]
    if k == nil then
        k = Fixtures.kind(model) or false
        self.kinds[model] = k
    end
    return k or nil
end

-- { [kind] = count }, kept until the furniture changes.
function L:pieces(id)
    local v = tostring(self.items_version(id))
    local c = self.counts[id]
    if c and c.v == v then return c.n end
    local n = {}
    for _, it in ipairs(self.items(id)) do
        local k = kind_of(self, it.model)
        if k then n[k] = (n[k] or 0) + 1 end
    end
    self.counts[id] = { v = v, n = n }
    return n
end

function L:facts(id)
    local p = self.core.state.owned[id]
    if not p then return nil end
    local h, g = self.home(id), self.development and self.development:digest(id) or nil
    local home = self.development and self.development:home(id) or nil
    local v = self.development and self.development:value(id) or nil
    local e = self.core.index[id]
    return { remote = h ~= nil, w = h and h.w, d = h and h.d, area = home and home.area or 60, rooms = g and g.rooms or 1,
        score = v and v.score or 30, market = self.value:rent(id), district = e and e.district, finish = h and Finish.shown(h.finish) or nil,
        pieces = self:pieces(id), openings = g and g.openings or 0, doors = g and g.doors or 0,
        partitions = g and #(g.walls or {}) or 0 }
end

-- DOING IT ----------------------------------------------------------------------------------------------------
-- The agreed wish, or nil. The tenant knows of no other.
function L:agreed(id)
    local a = self.tenants and self.tenants:agreed(id) or nil
    return a
end

-- Given up: the materials are used, the walls go back to the colour they had. What was agreed still stands.
function L:give_up(id)
    local r = record(self, id, "job")
    if not r then return false, "none" end
    if r.a then return false, "verify_first" end        -- paid or not? Given up now, what was paid would be lost without a word
    if r.m == "paint" and self.paint then self.paint:abandon(id) end
    self.sig = nil
    self.log("VCL|LETTING|GIVEN_UP|" .. id .. "|" .. tostring(r.m))
    return record_done(self, id, "job", nil)
end

local function finished(...) return More.finished(...) end

function L:_passes(dt)
    local here = self.where()
    for id in pairs(self.core.state.owned) do
        if self.visits[id] then
            self.visits[id] = self.visits[id] - dt
            if self.visits[id] <= 0 then self.visits[id] = nil end
        end
        local kind = nil
        if self.core:hold(id) then
            if record(self, id, "job") then kind = "works"
            elseif self.visits[id] or self.incidents:job(id) then kind = "visit"
            elseif here == id and self.core:pass(id) then kind = "visit" end      -- never put out while he is in there
        end
        self.core:set_pass(id, kind)
    end
    for id in pairs(self.visits) do if not self.core.state.owned[id] then self.visits[id] = nil end end
end

local function repair_task(...) return More.repair_task(...) end

local function paint_tasks(...) return More.paint_tasks(...) end

function L:_tasks()
    local id, list, sig = self.where(), {}, "-"
    local more, word = nil, ""
    if self.elsewhere then more, word = self.elsewhere() end        -- works that are in no home (vcl_garage)
    if id and self.core.state.owned[id] and self.rules:on("manual") and self.core:can_enter(id) then
        local j, r = self.incidents:job(id), record(self, id, "job")
        local p = r and r.m == "paint" and not r.a and self.paint and self.paint:job(id) or nil
        sig = table.concat({ id, j and j.uid or "-", p and p.done or "-", tostring(self.items_version(id)), tostring(self.frame(id) ~= nil), word }, "|")
        if sig == self.sig then return end
        if j then list[1] = repair_task(self, id, j) end
        if p then paint_tasks(self, id, r, list) end
    else
        sig = sig .. word
        if sig == self.sig then return end
    end
    self.sig = sig
    for _, t in ipairs(more or {}) do list[#list + 1] = t end
    self.hand:tasks(list)
end

-- TICK --------------------------------------------------------------------------------------------------------
local function reload(self)
    self.gen, self.visits, self.sig, self.counts = self.core.gen, {}, nil, {}
    for id in pairs(self.core.state.owned) do
        for _, key in ipairs({ "job", "fix" }) do
            local r = record(self, id, key)
            local wait = self.pay:to_verify()
            if r and r.a and not (wait and wait.id == id and wait.kind == (key == "job" and "mat" or "fix")) then
                -- No bill waits for an answer: it went through and only this record was not brought up to date, or the
                -- game stopped before the bill was written. The ticket says which ; a record without one is of an older
                -- version, which took it for paid.
                local paid = type(r.a) ~= "number" or r.a < 2 or self.pay:was_taken(r.a)
                r.a = nil
                record_done(self, id, key, paid and r or nil)
                self.log("VCL|LETTING|CUT|" .. id .. "|" .. key .. "|paid=" .. tostring(paid))
            elseif r and key == "fix" and not r.a then
                local kind, uid = self.incidents:type_at(id)
                if not kind or uid ~= r.u then record_done(self, id, key, nil) end      -- that repair is over
            end
        end
    end
end

-- The works the tenant believes under way were given up or cancelled: he is told, and waits for them again.
local function idle_works(self, id)
    local a = self:agreed(id)
    if not a or a.state ~= "working" or record(self, id, "job") then return end
    local d = self.development
    if d and (not d.loaded or d.gen ~= self.core.gen or d:job(id)) then return end      -- not read yet, or they are there
    self.tenants:work_stopped(id, a.uid)
end

function L:tick(dt)
    if not self.store:ready() or self.pay.gen ~= self.core.gen then return end
    if self.gen ~= self.core.gen then reload(self) end
    self.since = self.since + (dt or 0)
    if self.since < L.EVERY then return end
    local gone = self.since
    self.since = 0
    self:_passes(gone)
    for id in pairs(self.core.state.owned) do
        local r = record(self, id, "job")
        if not r then idle_works(self, id) end
        if r and not r.a then
            if r.m == "paint" and self.paint and self.home(id) then
                local p = self.paint:job(id)
                if p and p.total > 0 and p.done >= p.total then
                    finished(self, id, r, "walls")
                elseif not p then
                    local h = self.home(id)
                    local f = h and Finish.shown(h.finish)
                    if f and f.walls == r.t then
                        finished(self, id, r, "walls")
                    elseif not self.paint:start(id, r.t) and not self:can_paint(id, r.t) then
                        -- The walls became something else meanwhile (another look, another size): nothing left to paint.
                        self.log("VCL|LETTING|DROPPED|" .. id .. "|paint")
                        keep(self, id, "job", nil)
                    end
                end
            elseif r.m == "piece" and (self:pieces(id)[r.k] or 0) > (r.c or 0) then
                finished(self, id, r, "furniture")
            end
        end
    end
    if self.hand and not self.hand:active() then self:_tasks() end
end

-- What the player reads when something is refused.
L.SAY = {
    nothing_agreed = "Nothing is agreed with the tenant.", begun = "Work is already under way there.",
    by_hand = "Buy the piece, then place it yourself.", contractor_only = "This needs a contractor.",
    cannot_paint = "These walls cannot be painted by hand.", let = "This home is rented: agree on it with the tenant.",
    verify_first = "A bill was cut by a crash. Answer it first, in Maintenance.",
    refused = "The tenant will not let you in right now. Ask again later.", not_let = "Nobody lives there.", none = "Nothing to give up.",
}
function L.say(code)
    if L.SAY[code] then return L.SAY[code] end
    local Pay, Dev = require("vcl_pay"), require("vcl_development")
    local talk = require("vcl_tenants").say(code)
    if talk then return talk end
    if Pay.SAY[code] then return Pay.say(code) end
    return Dev.say(code)
end

-- Seldom asked for: in vcl_letting_more, loaded when they are asked for.
-- (what the functions below share with this module)
L._own = { record = record, keep = keep, record_done = record_done, kind_of = kind_of }
require("vcl_memory").parts(L, "vcl_letting_more", { "name", "traits", "change_of", "can_paint", "cost", "allowed", "hire", "_settled",
    "paint_by_hand", "buy_piece", "start", "job", "contractor_done", "visit", "may_visit", "place", "materials_paid" })

return L
