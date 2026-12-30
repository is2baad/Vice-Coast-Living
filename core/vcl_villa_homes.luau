-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL villas as homes: the plots they stand on, what the catalog says of them, and what the rest of VCL asks of them.
--
-- A villa is a home of the catalog like any other: bought, sold, let and furnished by the same pages, owned in the same save. It has no
-- save of its own. What stands on its plot is built by vcl_villa while he is near ; one walks in by its door, without a passage. It
-- stands for everybody, as any house of the street: before it is bought one can visit it.
-- Its garage is told to the garages (vcl_garage) as the parkings of the buildings are: its places come with it.
-- Common subset of Luau and Lua 5.1. No game call here.

local H = {}
H.__index = H

-- The plots. frame: the middle of the street side, on the ground, looking into the plot (radians) ; z: a hand under the highest ground
-- under the house. seen: the ground, the plants and the house were seen there in game. The others are for the trial mode only.
-- The prices are here and nowhere else: no plan and no file says one.
H.SITES = {
    { id = "villa.coastal", plan = "coastal", name = "Leaf Links Coastal Villa", district = "Leaf Links", price = 4250000, seen = true,
        x = 500.91, y = 2368.16, z = 4.02, heading = 1.9199,
        description = "Two storeys open to the lawn: a covered terrace, a balcony, a roof terrace, an ornamental pool and a garage for two cars." },
    -- (flat and empty in game, lab V10 on 29/12)
    { id = "villa.suburban", plan = "suburban", name = "Vice-Dale Family Home", district = "South Vice-Dale County", price = 2450000,
        x = -2893.92, y = -2276.06, z = 2.01, heading = 2.0822,
        description = "Two storeys on a quiet street: a porch, a small garden with a terrace, and a garage for one car." },
    { id = "villa.mansion", plan = "mansion", name = "Waning Sands Mansion", district = "Waning Sands", price = 7500000,
        x = -897.65, y = 4495.08, z = 20.72, heading = 1.3090,
        description = "Three levels of glass and raw concrete: a roof terrace with a hot tub, an ornamental pool and a garage for three cars." },
    -- Building land: nothing stands there before he sends a plan of VCL Studio and pays the works (vcl_villa_price). w, d: the plot.
    -- (its ground was measured in game, labs V10 and V12 on 29/12: even, and nothing in the way ; nothing was built on them yet)
    { id = "villa.plot_hamlet", land = true, w = 28, d = 38, name = "Hamlet Building Plot", district = "Hamlet", price = 1600000,
        x = -2665.00, y = -2628.00, z = 2.27, heading = 1.5708, description = "Building land behind a hedge, 28 x 38 m, by a canal. Draw your villa in VCL Studio." },
    { id = "villa.plot_belville", land = true, w = 28, d = 38, name = "Belville Building Plot", district = "Belville", price = 1150000,
        x = -1142.20, y = 3611.61, z = 38.74, heading = 1.2444, description = "Building land along a country road, 28 x 38 m. Draw your villa in VCL Studio." },
    { id = "villa.plot_capri", land = true, w = 22, d = 30, name = "Capri Building Plot", district = "Capri", price = 780000,
        x = -5470.98, y = 1215.18, z = 55.48, heading = 4.5396, description = "Building land near a few houses, 22 x 30 m. Draw your villa in VCL Studio." },
}
H.MARK = "vb"           -- beside it, how far the works are: "b" built ; "r" or a number: ordered, and the plan that stands until then ("r": as sold)
H.DATA = "villa"        -- what a save says of the villa, with the property (Core:set_data): "number;worth;ahead;ticket;amount" (H:_record)

-- The plan of a plot where nothing stands.
function H.bare(site)
    return { v = 1, id = "plot", name = site.name, w = site.w, d = site.d, raise = 0.15, entry = { 0, 0.5 }, walls = {}, slabs = {}, stairs = {}, rails = {},
        posts = {}, fences = {}, items = {}, rooms = {}, faces = {} }
end

local function box(frame, x0, y0, x1, y1, z0, z1)
    local c, s = math.cos(frame.heading), math.sin(frame.heading)
    local x, y = (x0 + x1) / 2, (y0 + y1) / 2
    return { x = frame.x + x * c - y * s, y = frame.y + x * s + y * c, hx = (x1 - x0) / 2, hy = (y1 - y0) / 2, heading = frame.heading, zmin = z0, zmax = z1 }
end
-- The home of a site, as the catalog wants it (vcl_definition), and its row for vcl_villa ; or nil when its plan is not known.
function H.home(site, plans, other)
    local plan = other or (site.land and H.bare(site) or plans.get(site.plan))
    if not plan then return nil end
    local frame = { x = site.x, y = site.y, z = site.z, heading = site.heading }
    local inside, levels = {}, {}
    for _, s in ipairs(plan.slabs) do
        if s[6] ~= "r" and (s[4] - s[2]) * (s[5] - s[3]) > 25 then
            local z = frame.z + plans.level(plan, s[1])
            inside[#inside + 1] = box(frame, s[2], s[3], s[4], s[5], z - 0.3, z + 3.6)
            levels[s[1] + 1] = levels[s[1] + 1] or { z = plans.level(plan, s[1]), height = 3.6 }
        end
    end
    local door
    for _, r in ipairs(plan.rooms or {}) do if r[1] == 0 and not door then door = r end end
    local x, y, z = plans.at(plan, frame, plan.entry[1], plan.entry[2], -1)
    if #levels == 0 then levels = nil end
    return { id = site.id, name = site.name, building = "villas", kind = "villa", district = site.district, description = site.description, price = site.price,
        entry = { x = x, y = y, z = z + 1 }, frame = { x = frame.x, y = frame.y, z = frame.z, heading = frame.heading, n = 1 }, interior = inside,
        exterior = { box(frame, -plan.w / 2, 0, plan.w / 2, plan.d, frame.z - 0.6, frame.z + 3) }, levels = levels, villa = site.plan or "plot" },
        { id = site.id, name = site.name, plan = plan, frame = frame, site = site }
end
-- The catalog with the villas after it. trial: also the plots that were not seen in game.
function H.catalog(catalog, plans, trial, sites)
    local out, rows = {}, {}
    for i, e in ipairs(catalog) do out[i] = e end
    for _, s in ipairs(sites or H.SITES) do
        if s.seen or trial then
            local e, row = H.home(s, plans)
            if e then out[#out + 1], rows[#rows + 1] = e, row end
        end
    end
    return out, rows
end

-- At the start of VCL, before any object is asked for: the catalog with the villas ; and from then on every port of objects of `ports`
-- (Ports.props) is counted by one vcl_stage. Kept for H.wire.
function H.load(catalog, plans, o)
    H.stage = require("vcl_stage").new({ claims = o.claims, log = o.log })
    local make, stage = o.ports.props, H.stage
    if o.claims then o.claims.room = function() return stage:free() end end
    o.ports.props = function() return stage:watch(make()) end
    local list
    list, H.rows = H.catalog(catalog, plans, o.trial, o.sites)
    return list
end

-- o.rows (of H.catalog) ; o.plans ; o.runtime(opts) -> vcl_villa ; o.stage (vcl_stage) ; o.where() -> x, y, z ; o.seen: metres
-- o.engaged() -> true: he is in a level of ours, goes there, or it is made for him ; o.busy() -> true: a home or a parking stands
-- o.door(x, y, z) -> metres to the nearest home that would be built from where he is, or nil
-- o.settled(garage) -> true: no car is left there ; o.things(id) -> how many objects of his stand there. The rest is for vcl_villa.
H.EDGE = 10             -- metres nearer the other must be before the one that stands makes room
function H.new(o)
    local self = setmetatable({ o = o, rows = o.rows, by = {}, places = {}, want = false }, H)
    for _, r in ipairs(o.rows) do self.by[r.id], r.ready = r, r.plan end
    self:_places()
    local list = o.rows
    self.villa = o.runtime({ villas = function() return list end, plans = o.plans, props = o.props, travel = o.travel, claims = o.claims, late = o.late, born = o.born, log = o.log,
        may = function() return self.want end, room = function(n) return not (o.busy and o.busy()) and (o.claims == nil or (o.claims.wait or 0) <= 0) and o.stage:room(n) end, more = o.things, cars = o.cars, say = o.say,
        settled = function(id)
            local r = self.by[id]
            self:_tell(nil)
            return not (r and r.garage and o.settled) or o.settled(r.garage)
        end })
    return self
end
-- The garages of the villas, as the plans of now make them.
function H:_places()
    self.places, self.told = {}, nil
    for _, r in ipairs(self.rows) do
        local spots = self.o.plans.spots(r.plan, r.frame)
        r.garage = "pk_" .. string.gsub(r.id, "%.", "_")
        if #spots > 0 then
            self.places[#self.places + 1] = { id = r.garage, name = r.name .. " Garage", homes = { r.id }, kind = "private", level = 1,
                spots = spots, included = #spots, premium = true, standing = false, round = 9 }
        end
    end
end

-- The plans of the Studio (vcl_villa_link, read by vcl_parking_texts) --------------------------------------------------------
-- c: texts(list, own, busy, loses, encode) -> vcl_parking_texts ; core ; garage() ; things_at(id) -> { { x, y, z }, ... } his furniture there,
-- metres, or nil: not read yet ; over(id, n) (optional) -> how many pieces of it would not stand in a house of n objects
function H:follow(c)
    self.c = c
    self.texts = c.texts({ list = function() return self:_told() end, own = function(id) return c.core:owns(id) == true end,
        busy = function(id)
            local x, y, z = self.o.where()
            if type(x) ~= "number" or self.villa:on_plot(x, y, z) == id then return "you are there" end
            return nil
        end,
        loses = function(id, plan) return self:_loses(id, plan) end, encode = function(...) return self.o.plans.encode(...) end })
    self.todo = {}
    local link = self.texts.link.o
    link.told = function(id, said, plan) self:_said(id, said, plan) end
    link.built = function(id, number)
        local r = self:_record(id)
        r.number = number
        self:_note(id, r)
        self:_mark(id, "b")
    end
    link.worth = function(id) return c.core:owns(id) and self:_record(id).worth or nil end
    if c.pay then
        link.works = function(id, _, plan) return "the works cost " .. H.dollars(self:_cost(id, plan)) .. ": order them in the game, on the page of the villa" end
    end
end
-- The plot of a villa has the size of its ready-made plan.
function H:_told()
    local out = {}
    for i, r in ipairs(self.rows) do out[i] = { id = r.id, name = r.name, plan = r.plan, w = r.ready.w, d = r.ready.d } end
    return out
end
-- The place of a car of his that this plan does not have, or nil.
function H:_car_lost(id, plan)
    local g, has = self.c.garage(), {}
    for _, b in ipairs(plan.garage and plan.garage.bays or {}) do has[b.n or 0] = true end
    for _, s in ipairs(self.o.plans.spots(plan, self.by[id].frame)) do has[s.n] = true end
    for _, car in ipairs(g and g:cars(self.by[id].garage) or {}) do if not has[car.spot] then return car.spot or 0 end end
    return nil
end
-- The height of the floor of a plan under a point of the plot ; nil: the garden.
function H:_floor(plan, x, y, z)
    local best
    for _, s in ipairs(plan.slabs) do
        local up = self.o.plans.level(plan, s[1]) + (s[6] == "r" and self.o.plans.THICK or 0)      -- (a roof lies on the walls: no floor of a room)
        if x > s[2] and x < s[4] and y > s[3] and y < s[5] and up <= z + 0.4 and (not best or up > best) then best = up end
    end
    return best
end
-- Would something new stand where this piece is? a wall, stairs or the pool: { x, y, z } in the plot.
local function crossed(plans, plan, q)
    for _, w in ipairs(plan.walls) do
        local up = q.z - plans.level(plan, w[1])
        if up > -0.4 and up < plans.H - 0.5 then
            local len, dx, dy = plans.line(w)
            local s, n = (q.x - w[2]) * dx + (q.y - w[3]) * dy, (q.y - w[3]) * dx - (q.x - w[2]) * dy
            if s > 0 and s < len and math.abs(n) < 0.12 then
                local open = false
                for _, o in ipairs(w[6] or {}) do if math.abs(s - o[2]) < 2 then open = true end end        -- (near a door or a window: not judged)
                if not open then return "a wall" end
            end
        end
    end
    for _, t in ipairs(plan.stairs or {}) do
        local up, r = q.z - plans.level(plan, t[1]), math.rad(t[4] or 0)
        local x, y = q.x - t[2], q.y - t[3]
        local far, side = -math.sin(r) * x + math.cos(r) * y, math.cos(r) * x + math.sin(r) * y
        if far > 0 and far < plans.RUN and math.abs(side) < 1.4 and up > -0.4 and up < far / plans.RUN * plans.H then return "the stairs" end
    end
    local p = plan.pool
    if p and q.z < 0.6 and math.abs(q.x - p.x) < p.w / 2 and math.abs(q.y - p.y) < p.d / 2 then return "the pool" end
    return nil
end
local FLOORS = { "the ground floor", "the first floor", "the second floor", "the third floor", "the fourth floor" }
function H:_things(id)
    if not self.c.things_at then return {} end
    return self.c.things_at(id)
end
-- A save written before H.MARK does not say whether the works of its plan were done, nor what stood before: a car without a place, or a
-- piece a whole storey above any floor of this plan, says that they were not.
function H:_adrift(id, plan)
    local n = self:_car_lost(id, plan)
    if n then return "a car of yours would lose its place", "place " .. n .. " of the garage: move that car first" end
    for _, q in ipairs(self:_things(id) or {}) do
        local stairs = false
        for _, t in ipairs(plan.stairs or {}) do if math.abs(q.x - t[2]) < self.o.plans.RUN + 1 and math.abs(q.y - t[3]) < self.o.plans.RUN + 1 then stairs = true end end
        if not stairs and q.z - (self:_floor(plan, q.x, q.y, q.z) or 0) > self.o.plans.H - 0.2 then return "a piece of your furniture would lose its floor", "put it away first" end
    end
    return nil
end
-- What he would lose with this plan: a sentence, and where or what to do ; nil: nothing.
function H:_loses(id, plan)
    local n = self:_car_lost(id, plan)
    if n then return "a car of yours would lose its place", "place " .. n .. " of the garage: move that car first, or keep the place in the plan" end
    local now, floors, held, first, thing = self.by[id].plan, 0, 0, nil, nil
    for _, q in ipairs(self:_things(id) or {}) do
        local a, b = self:_floor(now, q.x, q.y, q.z), self:_floor(plan, q.x, q.y, q.z)
        if (a == nil) ~= (b == nil) or a and math.abs(a - b) > 0.05 then
            floors = floors + 1
            first = first or a and FLOORS[math.floor((a - now.raise) / self.o.plans.H + 0.5) + 1] or first or "the garden"
        else
            local what = crossed(self.o.plans, plan, q)
            if what and not crossed(self.o.plans, now, q) then held, thing = held + 1, thing or what end
        end
    end
    if floors > 0 then
        return floors == 1 and "a piece of your furniture would lose its floor" or floors .. " pieces of your furniture would lose their floor",
            (floors == 1 and "on " or "the first one on ") .. first .. ": put it away first, or keep that floor in the plan"
    end
    if held > 0 then
        return held == 1 and "a piece of your furniture would stand in " .. thing or held .. " pieces of your furniture would stand in " .. thing .. " or other new parts",
            "move it first, or change the plan"
    end
    return nil
end

-- The works, paid in this save -----------------------------------------------------------------------------------------------
-- c.pay() -> vcl_pay or nil. When c has no `pay` at all (tests), a plan costs nothing and is built as soon as it comes.
function H.dollars(n)
    local s = string.format("%d", math.floor(n + 0.5))
    while true do
        local t, k = string.gsub(s, "^(%-?%d+)(%d%d%d)", "%1,%2")
        s = t
        if k == 0 then return "$" .. s end
    end
end
-- { number: of the plan that stands (nil: the ready-made one), worth: what its building work was paid, ahead: money he paid that no works
-- used yet, ticket, amount: a payment that was not finished }
function H:_record(id)
    local text, row = self.c.core:get_data(id, H.DATA), self.by[id]
    local number, worth, ahead, ticket, amount = string.match(type(text) == "string" and text or "", "^(%d*);(%d+);(%d+);(%d*);(%d*)$")
    return { number = number ~= "" and number or nil, worth = math.max(tonumber(worth) or 0, self:_value(row.ready)), ahead = tonumber(ahead) or 0,
        ticket = tonumber(ticket), amount = tonumber(amount) }
end
function H:_note(id, r)
    local none = not r.number and not r.ticket and r.ahead == 0 and r.worth == self:_value(self.by[id].ready)
    local text = not none and table.concat({ r.number or "", string.format("%d", r.worth), string.format("%d", r.ahead), r.ticket or "", r.amount or "" }, ";") or nil
    return self.c.core:set_data(id, H.DATA, text, true) == true and self.c.core.dirty ~= true
end
-- How far the works are (H.MARK) ; with a value, "" for none: writes it, and says whether the save has it, in memory at least.
function H:_mark(id, value)
    local core = self.c.core
    if value == nil then return core:get_data(id, H.MARK) end
    if value == "" then value = nil end
    core:set_data(id, H.MARK, value, true)
    return core:get_data(id, H.MARK) == value
end
-- The plan that stands until the works are done.
function H:_stood(id)
    local text = self.texts.link:text(id, self:_mark(id))
    local seen = text and self.texts.seen[text]
    return seen and seen.ok and seen.plan or self.by[id].ready
end
-- How many pieces of his furniture would not be shown in this plan: what the game bears is counted with the house (vcl_home_full).
function H:_over(id, plan)
    if not self.c.over then return 0 end
    self.counts = self.counts or setmetatable({}, { __mode = "k" })
    if not self.counts[plan] then self.counts[plan] = self.o.plans.count(self.o.plans.parts(plan)) end
    return self.c.over(id, self.counts[plan])
end
function H.over_text(n) return n .. (n == 1 and " piece" or " pieces") .. " of your furniture will be kept but not shown: a home holds 266 objects, its house counted." end
function H:_value(plan)
    self.values = self.values or setmetatable({}, { __mode = "k" })
    if not self.values[plan] then self.values[plan] = self.o.plans.value(plan) end
    return self.values[plan]
end
function H:_cost(id, plan) return self.o.plans.works(self:_value(plan), self:_record(id).worth) end
-- The plans he can have there: { { number (nil: the ready-made one), name, now = it stands or is ordered }, ... }
function H:designs(id)
    local r, out = self:_record(id), {}
    out[1] = { name = self.by[id].site.land and "Bare land" or "The house as it was sold", now = r.number == nil }
    for _, q in ipairs(self.texts and self.texts.link:list(id) or {}) do
        local n = self.texts.link.number(q.text)
        out[#out + 1] = { number = n, name = self.texts.link.name(q.text), now = r.number == n }
    end
    return out
end
-- What one of them costs him now: { plan, cost, due, ahead, now, no (why the works cannot be ordered), help } ; nil: it is still being looked at.
function H:quote(id, number)
    local T, r, plan, no, help = self.texts, self:_record(id), nil, nil, nil
    if not number then plan = self.by[id].ready
    else
        local text = T and T.link:text(id, number)
        if not text then return { cost = 0, due = 0, ahead = r.ahead, no = "This plan is no longer kept." } end
        if not T.seen[text] then T:_ask(text) return nil end
        plan, no, help = T.link:judge(id, text)
        if not plan then return { cost = 0, due = 0, ahead = r.ahead, no = "The game refuses this plan: " .. (H.WHY[no] or no), help = help } end
    end
    local q = { plan = plan, now = r.number == number, cost = self:_cost(id, plan), ahead = r.ahead }
    q.due = math.max(0, q.cost - r.ahead)
    if not self:_things(id) then return nil end             -- (his furniture is not read yet)
    local over = self:_over(id, plan)
    if over > 0 then q.over = H.over_text(over) end
    no, help = self:_loses(id, plan)
    if self.c.core.holds and self.c.core.holds[id] then no, help = "a tenant lives there", "end the lease first" end
    if no then q.no, q.help = string.upper(string.sub(no, 1, 1)) .. string.sub(no, 2) .. ".", help end
    return q
end
-- Money for the works of this villa. Returns true, or false and what to say. As for the Private Lift: the save says first what is being paid.
function H:pay(id, amount)
    local pay, r = self.c.pay and self.c.pay(), self:_record(id)
    if not self.c.core:owns(id) then return false, "This villa is not yours." end
    if not pay then return false, "The bank is not available. Nothing was paid." end
    if r.ticket then return false, "A payment for these works is not settled yet. Answer it first, in Maintenance." end
    r.ticket, r.amount = pay:ticket(), amount
    if not self:_note(id, r) then
        r.ticket, r.amount = nil, nil
        self:_note(id, r)
        return false, pay.say("save_failed")
    end
    local ok, code = pay:take("villa", id, amount, "works", r.ticket)
    r.ticket, r.amount = nil, nil
    if ok then r.ahead = r.ahead + amount end
    self:_note(id, r)
    if not ok then return false, pay.say(code) end
    return true
end
-- He orders the works of one of his plans: what is still due is paid, and the house changes as soon as he is not on the plot.
function H:order(id, number)
    local q = self:quote(id, number)
    if not q then return false, "The plan is being read. Try again in a moment." end
    if q.now then return false, "This is the plan it has now." end
    if q.no then return false, q.no .. (q.help and " " .. string.upper(string.sub(q.help, 1, 1)) .. string.sub(q.help, 2) .. "." or "") .. " Nothing was paid." end
    -- What stands now is written first: should he load this save before the builders came, everything is looked at again (H:_apply).
    local was, r = self:_mark(id) or "", self:_record(id)
    if (was == "" or was == "b") and not self:_mark(id, self.by[id].plan ~= self.by[id].ready and r.number or "r") then return false, "The game could not save. Nothing was paid." end
    if q.due > 0 then
        local ok, why = self:pay(id, q.due)
        if not ok then self:_mark(id, was) return false, why end
    end
    r = self:_record(id)
    r.number, r.ahead, r.worth = number, math.max(0, r.ahead - q.cost), math.max(r.worth, self:_value(q.plan))
    -- (a save that refuses is tried again by Core: what it holds in memory counts, the works are ordered)
    if not self:_note(id, r) and self:_record(id).number ~= number then return false, "The game could not save. What you paid is kept for these works: order them again." end
    self.o.log("VCL|VILLA|WORKS|" .. id .. "|" .. tostring(number or "ready") .. "|" .. q.cost)
    self.todo[id], self.fresh = true, true
    self:_which()
    return true, self.villa:on_plot(self.o.where()) == id and "The works are paid. The builders start when you leave the plot." or "The works are paid. The villa is built when you come near."
end
-- What he paid and no works used goes back to him, by what waits for him at BuckMe (vcl_pay): one writing for both.
function H:give_back(id)
    local pay, r = self.c.pay and self.c.pay(), self:_record(id)
    if not pay or r.ahead <= 0 or r.ticket then return nil end
    local key, was, n = pay.WAIT, pay:waiting(), r.ahead
    if self.c.core:put_global(key, string.format("%d", was + n)) ~= true then return nil end
    r.ahead = 0
    if self:_note(id, r) then return n end
    r.ahead = n                                             -- (the record too: else the next save that works would have neither)
    self:_note(id, r)
    self.c.core:put_global(key, was > 0 and string.format("%d", was) or nil)
    return nil
end
function H:forget(id, number) return self:_record(id).number ~= number and self:_mark(id) ~= number and self.texts ~= nil and self.texts.link:forget(id, number) end
-- Once after each load: a payment the game stopped in the middle of.
function H:_settle()
    local core, pay = self.c.core, self.c.pay and self.c.pay()
    if not pay or not core.ready or self.gen == core.gen or pay.gen ~= core.gen or pay:to_verify() then return end
    self.gen = core.gen
    for _, row in ipairs(self.rows) do
        local r = core:owns(row.id) and self:_record(row.id) or {}
        if r.ticket then
            local taken = pay:was_taken(r.ticket)
            if taken then r.ahead = r.ahead + (r.amount or 0) end
            r.ticket, r.amount = nil, nil
            self:_note(row.id, r)
            self.o.log("VCL|VILLA|SETTLED|" .. row.id .. "|taken=" .. tostring(taken))
        end
    end
end
-- Why this villa cannot be sold now (Core asks) ; what to say before it is.
function H:keeps(id)
    if not self.by[id] or not self.c or not self.c.core:owns(id) then return nil end
    local r = self:_record(id)
    if r.ticket then return "The bill of its building works is not settled. Answer it first, in Maintenance." end
    if r.ahead > 0 then return "You paid " .. H.dollars(r.ahead) .. " ahead for building works there. Take it back first, on the page of the villa." end
    return nil
end
function H:goes_with(id)
    if not self.by[id] or not self.c or not self.c.core:owns(id) then return nil end
    return self:_record(id).worth > self:_value(self.by[id].ready) and "The villa goes as you had it built: the works are not paid back." or nil
end

-- What is said of a plan sent from the Studio, on the screen of the game too.
H.WHY = { unreadable = "it could not be read", version = "it was made by a newer VCL", too_big = "it has too many objects", plan = "something in it is wrong",
    kept = "the game could not keep it", too_many = "too many plans came at once", bad_target = "there is no such villa", unknown = "there is no such villa", not_owned = "you do not own that villa in this save" }
function H:_said(id, said, plan)
    local word, why, about = string.match(said, "^(%a+)|([^|]*)|?(.*)$")
    local name = self.by[id] and self.by[id].name or "a villa"
    if not self.o.say or not word then return end
    if word == "refused" then
        self.o.say("The plan from VCL Studio for " .. name .. " was refused: " .. (H.WHY[why] or why) .. (about ~= "" and about ~= "-" and ". " .. about or "") .. ".")
    elseif word == "waiting" then self.o.say("The plan for " .. name .. " is here: " .. why .. ".")
    elseif self.first then self.o.say(name .. " has its new plan.") end
end

-- Which plan each villa has in the save being played: the one of Studio whose number that save holds.
function H:_which()
    local T, core = self.texts, self.c.core
    for _, r in ipairs(self.rows) do
        local number = core:owns(r.id) and self:_record(r.id).number or nil
        if not T.link:use(r.id, number) then
            T.link:use(r.id, nil)
            if self.absent ~= number then
                self.absent = number
                self.o.log("VCL|VILLA|LAYOUT|the plan of this save is no longer kept|" .. r.id .. "|" .. number)
                if self.o.say then self.o.say("The plan " .. r.name .. " was built with is no longer kept: the house stands as it was sold. Send the plan again from VCL Studio.") end
            end
        end
        if T.link.kept[r.id] then T:_ask(T.link.kept[r.id]) end
        local stood = number and T.link:text(r.id, self:_mark(r.id))
        if stood then T:_ask(stood) end
    end
    if T.link.unsaved ~= self.unsaved then
        self.unsaved = T.link.unsaved
        if self.unsaved and self.o.say then self.o.say("VISE storage is full: a villa plan could not be marked as built. Delete a plan you no longer use.") end
    end
end
-- The works are done, or there was none to do: the save says so.
function H:_done(r, todo)
    self.todo[r.id] = nil
    if todo then self:_mark(r.id, self:_record(r.id).number and "b" or "") end
end
-- The plan of each villa: the one of the Studio, or the ready-made one.
function H:_apply()
    local new = false
    local function stand(r, plan)
        local ok, wrong = self.c.core:replace(H.home(r.site, self.o.plans, plan))
        if ok then
            r.plan, new = plan, true
            -- (who keeps the rooms of a home reads them again: without it, upstairs was not his home, and nothing could be used or placed there)
            if self.c.changed then self.c.changed(r.id) end
        else self.o.log("VCL|VILLA|ERROR|layout|" .. tostring(wrong)) end
        return ok
    end
    for _, r in ipairs(self.rows) do
        local plan = self.texts and self.texts:layout(r.id) or nil
        local todo = self.c.core:owns(r.id) and self.todo[r.id] or nil
        self.todo[r.id] = todo
        -- After a load: the house he had when he ordered stands first, whatever stood in the save before.
        local lost = todo and not plan and self:_record(r.id).number ~= nil
        if todo and todo ~= "old" and r.plan ~= self:_stood(r.id) then stand(r, self:_stood(r.id)) end
        if plan and self:_car_lost(r.id, plan) and not self.todo[r.id] then
            plan = nil
            self.o.log("VCL|VILLA|LAYOUT|no place for a car of this save|" .. r.id)
        end
        plan = plan or lost and todo ~= "old" and r.plan or r.ready
        if plan ~= r.plan or todo == "old" and not lost then
            -- He ordered it a moment ago: the house he is in stays, and so does what stands in it.
            local why, about
            if todo and not self:_things(r.id) then why = "" elseif todo == "old" then why, about = self:_adrift(r.id, plan)
            elseif todo then
                if self.villa:on_plot(self.o.where()) == r.id or type((self.o.where())) ~= "number" then why = "you are there" else why, about = self:_loses(r.id, plan) end
            end
            if why then
                self.later = 2
                if todo == "old" and why ~= "" and r.plan ~= r.ready then stand(r, r.ready) end
                if why ~= "" and self.texts then self.texts.link:said(r.id, "waiting|" .. why .. (about and "|" .. about or "")) end
            else
                if r.plan == plan or stand(r, plan) then
                    if todo and todo ~= "old" and self.texts then self.texts.link:said(r.id, "applied|" .. plan.w .. "x" .. plan.d) end
                    self:_done(r, todo)
                end
            end
        elseif not lost then self:_done(r, todo) end
    end
    if new then self:_places() end
end
-- A bit of it at each tick. True: the plans are not all known, nothing is built yet.
function H:_desk(dt)
    local T = self.texts
    if not T then return false end
    local g = self.c.garage()
    if not g or g.broken then return false end                  -- (no garages: the ready-made plans)
    if not g.d then return true end
    if g.d ~= self.read then                                    -- a save was loaded
        self.read, self.fresh, self.todo = g.d, true, {}
        for _, r in ipairs(self.rows) do
            local mark, number = self:_mark(r.id), self:_record(r.id).number
            if mark ~= "b" and (mark or number) then self.todo[r.id] = mark and true or "old" end
        end
        self:_which()
        T:look()
    end
    if T:waits() then
        if T:step(dt) then self.fresh = true end
    end
    if T:busy() or T.orders then return self.first ~= true end
    if self.fresh then
        self.fresh, self.first = nil, true
        self:_apply()
    end
    self:_settle()
    if self.later then
        self.later = self.later - dt
        if self.later <= 0 then self.later, self.fresh = nil, true end
    end
    self.say = (self.say or 0) - dt
    if self.say <= 0 then
        self.say = 2
        local kept = T.link.kept
        self:_which()                                           -- (sold, or bought again: another plan)
        if T.link.kept ~= kept then self.fresh = true end
        T:report()
    end
    return false
end
function H:is(id) return self.by[id] ~= nil end
-- Is it the turn of a villa? One level of ours stands at a time, and the nearest to him wins: a home at a door against the villa he sees.
function H:_turn()
    if self.o.engaged and self.o.engaged() then return false end
    local x, y, z = self.o.where()
    if type(x) ~= "number" then return false end
    local _, far = self.villa:near(x, y, z)
    if not far or far > self.o.seen then return false end
    if self.villa:on_plot(x, y, z) then return true end
    local door = self.o.door and self.o.door(x, y, z)
    return not door or far - 15 < door + (self.villa.up and H.EDGE or -H.EDGE)
end
-- For the homes at doors (vcl_remote_runtime, o.only): false: none may stand now.
function H:only()
    if not self.villa.broken and self.want or self:holds() then return false end
    return nil
end
-- For the homes and the parkings: true: a villa stands, or not all of its objects are gone. Nothing is built over it, however long.
function H:holds()
    if self.villa.up then self.clean = nil return true end
    if not self.clean and (self.next or 0) <= self.o.stage.clock then       -- (looked at four times a second: it is asked at every tick)
        self.clean, self.next = self.villa:gone() or nil, self.o.stage.clock + 0.25
    end
    return not self.clean
end
-- May the furniture and the partitions of this home stand?
function H:standing(id) return self.villa:ready(id) end
-- How many pieces of furniture there is room for, beside `walls` partitions.
function H:spare(id, walls)
    local n = self.villa:size(id)
    return (n > 0 or self.villa:ready(id)) and math.max(0, self.o.stage.MOST - n - walls) or 0         -- (a bare plot has no piece)
end
function H:_tell(id)
    for _, p in ipairs(self.places) do p.standing = p.homes[1] == id end
end
-- The garages of the villas after `list` (the parkings of the buildings) ; the same table as long as both are the same.
function H:parkings(list)
    if self.told and self.from == list and self.many == #(list or {}) then return self.told end
    local out = {}
    for i, p in ipairs(list or {}) do out[i] = p end
    for _, p in ipairs(self.places) do out[#out + 1] = p end
    self.told, self.from, self.many = out, list, #(list or {})
    return out
end
-- Where such a garage is, for the pages.
function H:garage_at(id)
    for _, p in ipairs(self.places) do
        if p.id == id then
            local s = p.spots[1]
            return { x = s.x, y = s.y, z = s.z, home = self.by[p.homes[1]].name }
        end
    end
    return nil
end
-- Is there a roof of ours over him? (no rain through it)
function H:covered()
    local x, y, z = self.o.where()
    if type(x) ~= "number" or not self.villa.up then return false end
    local id, roof = self.villa:on_plot(x, y, z)
    return id == self.villa.up.id and roof
end
function H:step(dt)
    self.o.stage:tick(dt)
    self.look = (self.look or 0) - dt
    local ok, early = pcall(self._desk, self, dt)
    if not ok then
        self.o.log("VCL|VILLA|ERROR|plans|" .. tostring(early))
        self.texts, early = nil, false
    end
    if self.look <= 0 then
        self.look = 0.4
        local okT, turn = pcall(self._turn, self)
        self.want = not early and okT and turn
    end
    local fine = self.villa:step(dt)
    local up = self.villa.up
    if up then self.clean = nil end          -- (nobody may ask while it stands: what was found before it is worth nothing after)
    self:_tell(up and self.villa:ready(up.id) and up.id or nil)
    return fine
end
function H:release() self:_tell(nil) self.villa:release() end

-- The wiring in vcl.luau. c: remote, parking (or nil), homes() -> the rows of the homes at doors, furnish, claims, travel, props, late, born, log,
-- garage() -> vcl_garage or nil, say(text).
function H.wire(c)
    local Villa, R, P, F = require("vcl_villa"), c.remote, c.parking, c.furnish
    local Remote = require("vcl_remote_runtime")
    if #(H.rows or {}) == 0 then return nil end
    local function walls(id) return F and F.architect and F.architect:count(id) or 0 end
    local self
    self = H.new({ rows = H.rows, plans = require("vcl_memory").spare("vcl_villa_plan"), runtime = Villa.new, stage = H.stage, seen = Villa.SEEN,
        claims = c.claims, travel = c.travel, props = c.props, late = c.late, born = c.born, log = c.log, where = c.travel.where, say = c.say,
        cars = P and P.o.port and P.o.port.near and function(x, y, z, r) return P.o.port.near(2, x, y, z, r) end or nil,
        engaged = function()
            return R ~= nil and (R.inside ~= nil or R.job ~= nil) or P ~= nil and (P.inside ~= nil or P.trip ~= nil or P.up ~= nil or P.want ~= nil)
        end,
        busy = function() return R ~= nil and next(R.shells) ~= nil or P ~= nil and next(P.build.shells) ~= nil end,
        door = function(x, y, z)
            local best
            for _, r in ipairs(R and c.homes() or {}) do
                local h = r.home
                if r.may or h.place then
                    local d = math.sqrt((x - h.x) ^ 2 + (y - h.y) ^ 2 + (z - h.z) ^ 2)
                    if d < (h.place and Remote.SITE_SEEN or Remote.PREBUILD) and (not best or d < best) then best = d end
                end
            end
            return best
        end,
        settled = function(id)
            local g = c.garage()
            return not g or (g:settled(id)) == true
        end,
        things = function(id)
            local n, w = F and F.interiors and F.interiors:count(id) or 0, walls(id)
            local whole = self.villa:whole(id)                          -- (the furniture past it does not stand: vcl_home_full)
            return math.min(n, whole and math.max(0, H.stage.MOST - whole - w) or n) + w
        end })
    if R then
        local only = R.o.only
        R.o.only = function()
            local id
            if only then id = only() end
            if id ~= nil then return id end
            return self:only()
        end
        R.o.wait = function() return self:holds() end
    end
    if P then P.o.wait = function() return self:holds() end end
    if F and F.runtime then
        local most = F.runtime.most
        F.runtime.most = function(id)
            if self:is(id) then return self:spare(id, walls(id)) end
            if most then return most(id) end
            return nil
        end
    end
    return self
end

return H
