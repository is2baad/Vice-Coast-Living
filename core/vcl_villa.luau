-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL villa: a house of several storeys that stands in the open air, on its plot, while the player is near, and goes when he leaves.
-- The house first (what carries him, then the rest), its garden and its furniture nearer, because they are put on the real ground, and
-- the ground answers only near the player. ONE villa at a time, and never beside another level of ours (a home at a door, a parking, a
-- lobby): it starts when there is room for it whole (o.room), and is not gone before its last object is (V:gone).
-- A plot whose ground is not what the plan of its site says is refused: the house is never raised on a tree (seen in game, lab V2).
--
-- o.villas() -> { { id, plan, frame }, ... } ; o.plans (vcl_villa_plan) ; o.props, o.travel (vcl_ports)
-- o.may() (optional) -> false: something else of ours stands or wants to (a home, a parking): nothing is built, and what stands goes when
-- he is not on its plot ; o.room(n) (optional, vcl_stage) -> is there room for n objects more ; o.more(id) (optional) -> how many objects
-- of his own stand there with it (furniture, partitions) ; o.settled(id) (optional) -> true: no car stands in its garage any more
-- o.claims (optional, vcl_claims) ; o.cars(x, y, z, r) (optional) -> the cars near a point { { x, y, z, h in degrees }, ... } or nil ; o.say(text) (optional)
-- o.late { get(), set(list) } (optional): the pieces a script that was stopped had asked for, and the plots without grass ; o.log(line)
-- o.born() (optional) -> when this game was started (seconds of a clock) ; o.travel.mow(x, y, z, r) (optional): takes the grass away
-- What is seen from one place only has a zone (it.storey, vcl_villa_plan): the furniture of a storey stands only while he is on it, on the
-- stairs that of both ; the lamps of every storey and the low things of the garden stand too as long as there is room, and make some when
-- there is none (V:_floors). The house itself, its fences, its pool and its trees always stand.
-- Every tick through V:step(dt), under guard. V:release() when the script ends. Common subset of Luau and Lua 5.1.

local V = {}
V.__index = V

V.SEEN, V.GONE = 150, 185       -- metres: it is built, it goes
V.CLOSE = 70                    -- metres: the garden and the furniture
V.PENDING, V.ASKS = 8, 4        -- pieces waited for at once ; asked for in one tick
V.WAIT, V.TRIES = 5, 3          -- seconds for a piece ; how often it is asked for in a row
V.AGAIN = 10                    -- then: seconds before the next try, for as long as the villa stands
V.MODEL = 8                     -- seconds a model may take to come into memory before its piece is asked for all the same
V.MOST = 266                    -- objects, his own included: past these the last of the garden and of the furniture are left out
V.LEAVE = 15                    -- seconds the cars of its garage may take to be put away before it goes
V.HOLD = 15                     -- seconds he is held at most, when the game was saved in the house
V.SOIL = 1.2                    -- metres: how far the ground may be from the plan's, under a thing of the garden
V.GROUND = { off = 0.6, spread = 0.75, odd = 0.12, keep = 0.7 }     -- the plot: its middle height from the plan's ; how uneven ; the share of points on something else
V.GATE = { near = 9, far = 13, seconds = 1.8, down = 4.2, walk = 2.5 }
V.RAYS = 40                     -- points of the ground asked for in one tick, for what lies on it
V.LATE = 12                     -- seconds a piece nobody waits for any more is still looked for
V.LOOK = 0.5                    -- seconds between two looks at the distance
V.REST = 3.5                    -- seconds the game takes, after a script that was stopped, to take away what that one had there (as Claims.AFTER)
V.CALM = 60                     -- seconds without a fault: the ones before are forgotten
V.LAWN = { corner = 3, same = 20 }      -- the grass of the plot: metres of its corners that may keep theirs ; seconds two starts of one game may differ
V.STAIRS = { low = 0.4, high = 0.6, flat = 0.15, clear = 2.5, stay = 3, long = 12, look = 0.25, most = 8 }    -- which storey he is on: parts of a
                                -- storey ; metres from the stairs and seconds before the one he left goes ; seconds between two looks, pieces at each
V.OUT = { by = 1.5, wait = 2 }  -- he is outside: metres from the walls, seconds he has been there (no flicker for who stands in the door)
V.ROUND, V.CAR = 0.4, 2.4       -- metres round him where no piece comes into being: on foot, in a car
V.PARKED = { x = 0.95, y = 2.3, look = 2, say = 8, text = "A car stands where your villa is built. Move it." }     -- an empty car: half its size, seconds between two looks, before it is said

local sqrt, abs, min, max, cos, sin = math.sqrt, math.abs, math.min, math.max, math.cos, math.sin
local function dist(a, b, c, x, y, z) return sqrt((a - x) ^ 2 + (b - y) ^ 2 + (c - z) ^ 2) end

function V.new(o)
    local self = setmetatable({ o = o, log = o.log or function() end, clock = 0, look = 0, late = {}, taken = {}, going = {}, refused = {}, mown = {} }, V)
    local okB, born = pcall(function() return o.born and o.born() end)
    self.born = okB and type(born) == "number" and born or nil
    local ok, list = pcall(function() return o.late and o.late.get() end)
    for _, w in ipairs(ok and type(list) == "table" and list or {}) do
        if type(w) == "table" and type(w.m) == "string" and type(w.x) == "number" and type(w.y) == "number" and type(w.z) == "number" then
            self.late[#self.late + 1] = { model = w.m, x = w.x, y = w.y, z = w.z, lift = tonumber(w.l) or 0, till = V.LATE }
        elseif type(w) == "table" and type(w.gone) == "number" then self.rest = V.REST
        elseif type(w) == "table" and type(w.lawn) == "string" and type(w.born) == "number" and self.born and abs(w.born - self.born) < V.LAWN.same then self.mown[w.lawn] = true
        end
    end
    return self
end

-- Where a point is in the plot: across, deep, up from its ground.
local function inside(frame, x, y, z)
    local c, s = cos(frame.heading), sin(frame.heading)
    local dx, dy = x - frame.x, y - frame.y
    return dx * c + dy * s, -dx * s + dy * c, z - frame.z
end
V.inside = inside

-- The pieces ------------------------------------------------------------------------------------------------------------
function V:_valid(model)
    local ok, yes = pcall(self.o.props.valid, model)
    return ok and yes == true
end
function V:_free(e, it, z)
    local claims = self.o.claims
    if e == nil or self.taken[e] then return false end
    for _, g in ipairs(self.going) do if g[1] == e then return false end end        -- (asked away, not gone yet: a storey he comes back to)
    if not claims then return true end
    return claims.held[e] == nil and not claims:theirs(e, self, it.model, self.o.props.where, it.x, it.y, z)
end
-- The object that came for `it`: never one that is already held for its neighbour of the same model.
function V:_seek(it, r)
    local W = self.o.props
    for _, z in ipairs((it.lift or 0) ~= 0 and { it.z, it.z - it.lift, it.z + it.lift } or { it.z }) do
        local e = W.find(it.model, it.x, it.y, z, r)
        if self:_free(e, it, z) then return e end
        if e and W.same then
            for _, h in ipairs(W.same(it.model, it.x, it.y, z, r) or {}) do if self:_free(h, it, z) then return h end end
        end
    end
    return nil
end
function V:_take(s, it, e)
    local W = self.o.props
    self.taken[e] = true
    if self.o.claims then self.o.claims:take(e, self) self.o.claims:done(it) end
    W.place(e, it.x, it.y, it.z, it.heading, it.pitch, it.roll)
    W.freeze(e, true)
    if W.keep then W.keep(e) end
    if it.tint and W.tint then pcall(W.tint, e, it.tint) end
    if it.air and W.solid then pcall(W.solid, e, false) end
    if it.glow and W.glow then pcall(W.glow, e, it.glow[1], it.glow[2], it.glow[3], it.glow[4]) end
    if it.unseen then self.blind = true end             -- (it came all the same: that answer is worth nothing here)
    it.e = e
    s.objs[#s.objs + 1] = it
    if (it.tries or 0) > 0 then self:_later(it) end     -- asked for twice, it may come twice
end
function V:_remove(it)
    local W, e = self.o.props, it.e
    self.taken[e] = nil
    if self.o.claims then self.o.claims:free(e, self) end
    it.e = nil
    if not W.exists(e) then return end
    -- (we freeze our pieces: a handle that answers from elsewhere is an object of the game now)
    local ok, x, y, z = pcall(W.where, e)
    if ok and type(x) == "number" and dist(x, y, z, it.x, it.y, it.z) > 5.5 then return end
    self.going[#self.going + 1] = { e, it.x, it.y, it.z }
    pcall(W.delete, e)
end
-- Is nothing of it left in the game? (asked away is not gone)
function V:gone()
    if self.up or self.clock < (self.rest or 0) then return false end
    return self:_leaving() == 0 and #self.late == 0
end
-- How many of those asked away are still there.
function V:_leaving()
    local W = self.o.props
    for i = #self.going, 1, -1 do
        local g = self.going[i]
        local ok, there = pcall(W.exists, g[1])
        if ok and there then
            local okW, x, y, z = pcall(W.where, g[1])
            if okW and type(x) == "number" and dist(x, y, z, g[2], g[3], g[4]) > 5.5 then there = false end
        end
        if ok and not there then table.remove(self.going, i) end
    end
    return #self.going
end
function V:_later(it)
    if self.o.claims then self.o.claims:done(it) end
    self.late[#self.late + 1] = { model = it.model, x = it.x, y = it.y, z = it.z, lift = it.lift, till = self.clock + V.LATE }
end
function V:_sweep()
    local w = self.late[1]
    if not w then return end
    table.remove(self.late, 1)
    for _, l in ipairs(self.up and { self.up.pend, self.up.queue } or {}) do
        for _, p in ipairs(l) do                        -- (the same piece is wanted again: not now)
            if p.model == w.model and dist(p.x, p.y, p.z, w.x, w.y, w.z) < 0.7 then w.till = self.clock + V.LATE self.late[#self.late + 1] = w return end
        end
    end
    local e = self:_seek(w, 0.4)
    if e then
        self.going[#self.going + 1] = { e, w.x, w.y, w.z }
        pcall(self.o.props.delete, e)
    elseif self.clock < w.till then self.late[#self.late + 1] = w end
end

local Ground = require("vcl_villa_ground")
-- One thing at a time under the ground of a piece: `it` is put on it. Our own floors are not the ground.
function V:_soil(s, it)
    local x, y, z = it.x, it.y, s.frame.z
    local ok, _, _, gz = pcall(self.o.travel.ray, x, y, z + V.SOIL, x, y, z - V.SOIL)
    if ok and type(gz) == "number" and abs(gz - z) <= V.SOIL then it.z = it.z + gz - z end
    it.soil = nil
end
-- What lies on the ground: the drive, the paved squares, the path stones (vcl_villa_ground). The heights under all that shares its plane are
-- asked for first, some in a tick. Returns true when `it` has its place ; false: not yet ; "far": the ground does not answer from here.
function V:_lie(s, it)
    local bed, F = it.bed, s.frame
    local job = Ground.job(bed, s.beds)
    if job.wait and self.clock < job.wait then return false end
    while not job.plane and #job.heights < #job.points do
        if s.rays <= 0 then return false end
        s.rays = s.rays - 1
        local n = #job.heights + 1
        local x, y = self.o.plans.at(s.plan, F, job.points[n][1], job.points[n][2], -1)
        local ok, _, _, gz = pcall(self.o.travel.ray, x, y, F.z + V.SOIL, x, y, F.z - V.SOIL)
        job.heights[n] = ok and type(gz) == "number" and abs(gz - F.z) <= V.SOIL and gz - F.z or false
    end
    if not job.plane then
        local P = Ground.plane(job)
        if P then self.log(string.format("VCL|VILLA|LIES|%s|%s|%d pieces, %d points|%.1f cm over the plane|slope %.1f %% %.1f %%", s.id, bed.kind or "drive", #job.beds, #job.points, P.up * 100, P.a * 100, P.d * 100))
        else
            job.heights = {}
            if not s.close then return "far" end
            job.asked, job.wait = job.asked + 1, self.clock + 0.5
            if job.asked < 4 then return false end
            job.plane = { x = 0, y = 0, z = Ground.TOP, a = 0, d = 0, up = Ground.TOP }       -- as drawn
        end
    end
    local x, y, z, yaw, pitch, roll = Ground.place(bed, self.o.plans.BOXES[it.model], job.plane, it.n)
    it.x, it.y = self.o.plans.at(s.plan, F, x, y, -1)
    it.z, it.heading, it.pitch, it.roll = F.z + z, F.heading + math.rad(yaw), math.rad(pitch), math.rad(roll)
    it.bed, it.soil = nil, nil
    return true
end
-- What stands on the highest ground under it: the pool with its basin and its water.
function V:_raise(s, it)
    local plans = self.o.plans
    if s.basin then it.z = it.z + s.basin it.basin = nil return end
    local top = -V.SOIL
    for _, p in ipairs(plans.pool_points(s.plan, s.frame)) do
        local ok, _, _, gz = pcall(self.o.travel.ray, p[1], p[2], s.frame.z + V.SOIL, p[1], p[2], s.frame.z - V.SOIL)
        if ok and type(gz) == "number" then top = max(top, gz - s.frame.z) end
    end
    s.basin = plans.basin(top)
    it.z, it.basin = it.z + s.basin, nil
end
-- The grass of the map comes through the floors (seen in game): it is taken away on the plot, by two round zones, one behind the other.
-- Where they are: { { across, deep, radius }, ... } ; the smallest that leave nothing but the corners of the plot.
function V.lawn(plan)
    local a, half, k = plan.w / 2, plan.d / 2, V.LAWN.corner
    local c = (half + k) / 2
    local r = sqrt(max(a * a + (half - c) ^ 2, (a - k) ^ 2 + c * c))
    return { { 0, c, r }, { 0, plan.d - c, r } }
end
-- Once for each plot as long as this game runs, also when the script is started again: a zone cannot be given back (T.mow), and the game
-- may have room for few. When it does not work, the villa is as it was.
function V:_mow(s)
    if self.mown[s.id] or not self.o.travel.mow or #s.plan.slabs == 0 then return end
    self.mown[s.id] = true
    if self.o.late and self.born then pcall(self.o.late.set, self:_lawns({})) end
    local said = {}
    for i, q in ipairs(V.lawn(s.plan)) do
        local x, y, z = self.o.plans.at(s.plan, s.frame, q[1], q[2], -1)
        local ok, n = pcall(self.o.travel.mow, x, y, z, q[3])
        said[i] = ok and type(n) == "number" and n > 0 and tostring(n) or "NOT TAKEN " .. string.sub(tostring(n), 1, 60)
        if string.sub(said[i], 1, 3) == "NOT" then break end
    end
    self.log("VCL|VILLA|GRASS|" .. s.id .. "|" .. table.concat(said, ", "))
end
function V:_lawns(list)
    if self.born then for id in pairs(self.mown) do list[#list + 1] = { lawn = id, born = self.born } end end
    return list
end
-- Is the ground what the site says? nil: it does not answer from here (he is far): the measures of the site are believed.
function V:_plot(row)
    local list, asked, G = {}, 0, V.GROUND
    for i = 0, 6 do for j = 0, 8 do
        local x, y, z = self.o.plans.at(row.plan, row.frame, (i / 6 - 0.5) * row.plan.w, j / 8 * row.plan.d, -1)
        local ok, _, _, gz = pcall(self.o.travel.ray, x, y, z + 4, x, y, z - 6)
        asked = asked + 1
        if ok and type(gz) == "number" then list[#list + 1] = gz - z end
    end end
    if #list < asked * 0.6 then return nil end
    table.sort(list)
    local m, kept = list[math.ceil(#list / 2)], {}
    for _, v in ipairs(list) do if abs(v - m) <= G.keep then kept[#kept + 1] = v end end
    local low, high = kept[math.floor(#kept * 0.05) + 1], kept[max(1, math.ceil(#kept * 0.95))]
    local why = #list - #kept > #list * G.odd and "not free" or high - low > G.spread and "too uneven" or abs(m) > G.off and "another height" or nil
    self.log(string.format("VCL|VILLA|GROUND|%s|%.2f to %.2f, middle %.2f, %d of %d on something else|%s", row.id, low, high, m, #list - #kept, #list, why or "good"))
    return why == nil, why
end
local Plans = require("vcl_memory").spare("vcl_villa_plan")       -- (what stands was built from them: they are there)
-- Would it come into being round him?
function V:_on_him(it, x, y, z)
    if it.kind == "floor" or it.kind == "stairs" or it.z >= z + 1 or it.z <= z - 2.5 then return false end
    local r, a, d = self.o.travel.well and self.o.travel.well() == false and V.CAR or V.ROUND, inside(it.foot or it, x, y, z)
    if it.foot then return abs(a) < it.foot.hx + r and abs(d) < it.foot.hy + r end
    local m = Plans.BOXES[it.model]                           -- (a wall is 8 m long: its middle says little)
    local lo, hi = m and m.lo or { -0.8, -0.8 }, m and m.hi or { 0.8, 0.8 }
    return a > lo[1] - r and a < hi[1] + r and d > lo[2] - r and d < hi[2] + r
end

-- Would it come into being across a car left there? One in its place, between the walls of its garage, is in the way of nothing.
function V:_on_car(it, cars)
    if it.kind == "floor" then return false end
    local m, P, foot = Plans.BOXES[it.model], V.PARKED, it.foot
    local lo, hi = m and m.lo or { -0.8, -0.8 }, m and m.hi or { 0.8, 0.8 }
    if foot then lo, hi = { -foot.hx, -foot.hy }, { foot.hx, foot.hy } end
    local hx, hy = (hi[1] - lo[1]) / 2, (hi[2] - lo[2]) / 2
    for _, car in ipairs(cars) do
        if it.z < car.z + 1 and it.z > car.z - 2.5 then
            local a, d = inside(foot or it, car.x, car.y, car.z)
            local u, v, t = a - (lo[1] + hi[1]) / 2, d - (lo[2] + hi[2]) / 2, math.rad(car.h or 0) - (foot or it).heading
            local c, s = cos(t), sin(t)
            local ac, as = abs(c), abs(s)
            if abs(u) < hx + P.x * ac + P.y * as and abs(v) < hy + P.x * as + P.y * ac
                and abs(u * c + v * s) < P.x + hx * ac + hy * as and abs(v * c - u * s) < P.y + hx * as + hy * ac then return true end
        end
    end
    return false
end
-- The cars on its plot, looked at now and then while something is to come: s.cars ; none when the game cannot tell.
function V:_cars(s, dt)
    if not self.o.cars or #s.queue == 0 then return end
    s.look = (s.look or 0) - dt
    if s.look > 0 then return end
    s.look = V.PARKED.look
    local x, y, z = self.o.plans.at(s.plan, s.frame, 0, s.plan.d / 2, -1)
    local ok, list = pcall(self.o.cars, x, y, z, sqrt(s.plan.w ^ 2 + s.plan.d ^ 2) / 2 + 3)
    s.cars = ok and type(list) == "table" and list or {}
end

local RANK = { floor = 1, stairs = 1, wall = 2, rail = 2, window = 2, roof = 3, cladding = 3 }
function V:_start(row)
    local plans, late = self.o.plans, {}
    local water = plans.water and plans.water(row.plan, function(m) return self:_valid(m) end) or nil
    local s = { id = row.id, plan = row.plan, frame = row.frame, objs = {}, pend = {}, queue = {}, near = {}, missing = {}, bad = {}, lost = 0, water = water, gate = 0, born = self.clock }
    local list = plans.pieces(row.plan, row.frame, nil, water)
    -- A floor or a wall that this game does not know: no house, rather than one with a hole.
    for _, it in ipairs(list) do
        if it.must and s.bad[it.model] == nil then s.bad[it.model] = not self:_valid(it.model) end
        if it.must and s.bad[it.model] then
            self.refused[row.id] = self.clock + 600
            self.log("VCL|VILLA|REFUSED|" .. row.id .. "|this game has no " .. it.model)
            return false
        end
    end
    -- His own things first: with many of them, the last of the garden and of the furniture of the plan stay away.
    local more = self.o.more and self.o.more(row.id) or 0
    s.fixed, s.out, s.more, s.floors, s.asked, s.beds, s.rays = 0, 0, more, {}, 0, {}, 0
    for _, it in ipairs(list) do
        if it.bed then s.beds[#s.beds + 1] = it it.n = #s.beds end
        if it.storey then
            local l = s.floors[it.storey] or {}
            s.floors[it.storey], l[#l + 1] = l, it
        else s.fixed = s.fixed + 1 end
    end
    self:_sized(s)
    s.full = s.size
    for rank = 1, 4 do
        for _, it in ipairs(list) do
            if not it.storey and (RANK[it.kind] or 4) == rank then
                if rank < 4 or it.kind == "leaf" or it.kind == "door" or it.kind == "gate" or it.kind == "drive" then
                    s.queue[#s.queue + 1] = it
                else it.late = true late[#late + 1] = it end
            end
        end
    end
    s.near = late
    self:_spill(s)
    self.up = s
    self.log(string.format("VCL|VILLA|BUILD|%s|%d pieces, %d left out|water %s", s.id, s.size, s.out, water and water[1] or "none"))
end
-- What must stand at one time: all that always stands, and the garden or the storey with its lamps that has the most (Plan.count).
-- Returns the zone something can be left out of.
function V:_sized(s)
    local up, most, n = self.o.plans.LAMPS, nil, 0
    for k = -1, 4 do
        local l = #(s.floors[k] or {}) + (k >= 0 and #(s.floors[up + k] or {}) or 0)
        if l > 0 and l >= n then most, n = k, l end
    end
    s.size = s.fixed + n
    return most and #(s.floors[most] or {}) == 0 and up + most or most
end
-- Too many with his own things: the last things of the garden stay away, then the last pieces of the fullest storey.
function V:_spill(s)
    for _, l in ipairs({ s.near, s.queue, s.objs }) do
        for i = #l, 1, -1 do
            if s.size + s.more <= V.MOST then return end
            local it = l[i]
            if (it.kind == "item" or it.kind == "lamp") and not it.storey then
                table.remove(l, i)
                if it.e ~= nil then self:_remove(it) end
                s.fixed, s.size, s.out = s.fixed - 1, s.size - 1, s.out + 1
            end
        end
    end
    while s.size + s.more > V.MOST do
        local most = self:_sized(s)
        if not most then return end
        self:_leave(s, table.remove(s.floors[most]))
        s.out = s.out + 1
        self:_sized(s)
    end
end

-- The storeys -------------------------------------------------------------------------------------------------------------
-- A piece of a storey goes, wherever it is on its way.
function V:_leave(s, it)
    if not it.on then return end
    it.on, s.asked = nil, s.asked - 1
    for _, l in ipairs({ s.objs, s.queue, s.pend, s.missing }) do
        for i = #l, 1, -1 do
            if l[i] == it then
                table.remove(l, i)
                if l == s.objs then self:_remove(it) elseif l ~= s.queue then self:_later(it) end
                if l == s.missing then s.lost = s.lost - 1 end
            end
        end
    end
    it.tries, it.asked, it.since, it.at = 0, nil, nil, nil
end
-- Which storey he is on (f.on), and the other one that may be seen (f.other): on the stairs the one they come from or go to, then the one
-- he left until he is well inside the new one. The two change places past the middle of the stairs, not at it: no flicker for who stands there.
function V:_storey(s, x, y, z)
    local S, f, plan = V.STAIRS, s.floor, s.plan
    local a, d, up = inside(s.frame, x, y, z)
    local h = abs(a) < plan.w / 2 and d > 0 and d < plan.d and (up - 1 - plan.raise) / self.o.plans.H or 0
    h = max(0, min(h, 4))
    local k = math.floor(h)
    local part = h - k
    local at = part <= S.flat and k or part >= 1 - S.flat and k + 1 or nil
    if not f then
        f = { on = at or part < 0.5 and k or k + 1, since = self.clock }
        s.floor = f
    end
    if not at then
        f.since = self.clock
        if f.on == k and part > S.high then f.on = k + 1 elseif f.on == k + 1 and part < S.low then f.on = k
        elseif f.on ~= k and f.on ~= k + 1 then f.on = part < 0.5 and k or k + 1 end
        f.other = f.on == k and k + 1 or k
        return f, a, d
    end
    if f.on ~= at then f.on, f.other, f.since = at, f.on, self.clock end
    if f.other then
        local near, waited, all = false, self.clock - f.since, true
        for _, q in ipairs(plan.stairs or {}) do
            if q[1] == min(at, f.other) and abs(at - f.other) == 1 then near = near or self:_by(q, at > f.other, a, d) < S.clear end
        end
        for _, it in ipairs(s.floors[at] or {}) do if it.e == nil and not s.bad[it.model] then all = false end end
        if waited > S.long or waited > S.stay and all and not near then f.other = nil end
    end
    return f, a, d
end
-- How far he is from the foot of these stairs, or from their top.
function V:_by(q, top, a, d)
    local yaw, run = math.rad(q[4] or 0), top and self.o.plans.RUN or 0
    return sqrt((q[2] - sin(yaw) * run - a) ^ 2 + (q[3] + cos(yaw) * run - d) ^ 2)
end
-- Is he out of the house? Then the garden comes before the furniture.
function V:_outside(s, f, a, d)
    s.walls = s.walls or { self.o.plans.outline(s.plan) }
    local w = s.walls
    local far = max(w[1] - a, a - w[3], w[2] - d, d - w[4])
    if f.on ~= 0 or f.other or far <= 0 then s.out_at, s.outside = nil, false
    elseif s.outside == nil then s.outside = true
    elseif not s.outside and far > V.OUT.by then
        s.out_at = s.out_at or self.clock
        if self.clock - s.out_at > V.OUT.wait then s.outside = true end
    end
    return s.outside
end
-- The zones that may stand now, the most needed first: { zone, class }. A zone makes room for those of a lower class, never for its own.
function V:_zones(s, f, a, d)
    local up, list, seen = self.o.plans.LAMPS, {}, {}
    local function add(k, class) if k and not seen[k] and s.floors[k] then seen[k] = true list[#list + 1] = { k, class } end end
    if self:_outside(s, f, a, d) then add(-1, 1) add(up, 2) add(0, 3)
    else
        add(f.on, 1) add(up + f.on, 1)
        if f.other then add(f.other, 2) add(up + f.other, 2) end
        add(-1, 3)
    end
    for k = 0, 4 do add(up + k, 3) end
    return list, seen
end
-- Asks for the pieces of those zones as far as there is room ; when there is none, the farthest pieces of the less needed ones make some.
-- With what is on its way out never over V.MOST.
function V:_floors(s, x, y, z, dt)
    s.stairs = (s.stairs or 0) - dt
    if s.stairs > 0 then return end
    s.stairs = V.STAIRS.look
    local f, a, d = self:_storey(s, x, y, z)
    local zones, wanted = self:_zones(s, f, a, d)
    for k, l in pairs(s.floors) do
        if not s.close or not wanted[k] then for _, it in ipairs(l) do self:_leave(s, it) end end
    end
    s.short = nil
    if not s.close or s.leaving then return end
    local most = V.STAIRS.most
    local left = V.MOST - s.more - s.fixed - s.asked - self:_leaving() - #self.late
    -- (he put more of his own there: what is needed least goes first)
    for j = #zones, 1, -1 do if left < 0 and zones[j][2] > 1 then left = left + self:_push(s, zones[j][1], -left, x, y, z) end end
    local lacks = false
    for i, q in ipairs(zones) do
        local need = {}
        for _, it in ipairs(s.floors[q[1]]) do if not it.on and not s.bad[it.model] then need[#need + 1] = it end end
        local n = max(0, min(#need, most, left))
        while n > 0 and self.o.room and not self.o.room(n) do n = math.floor(n / 2) end
        for i = 1, n do
            need[i].on, s.asked = true, s.asked + 1
            s.queue[#s.queue + 1] = need[i]
        end
        left, most = left - n, most - n
        if #need > n then
            lacks = lacks or q[2] == 1
            local short = min(#need, V.STAIRS.most) - n
            if short > 0 and q[2] < 3 then
                for j = #zones, i + 1, -1 do
                    if short > 0 and zones[j][2] > q[2] then short = short - self:_push(s, zones[j][1], short, x, y, z) end
                end
                break
            end
        end
    end
    if lacks then                                       -- (not waited for longer than that: something else may hold the room)
        s.lacks = s.lacks or self.clock
        s.short = self.clock - s.lacks < V.AGAIN
        return
    end
    s.lacks = nil
    self:_warm(s, f.on, a, d)
    if not s.short and s.shown ~= f.on and #s.queue == 0 and #s.pend == 0 then
        s.shown = f.on
        self.log(string.format("VCL|VILLA|FLOOR|%s|%d|%d pieces|%d objects", s.id, f.on, #(s.floors[f.on] or {}), #s.objs))
    end
end
function V:_push(s, k, n, x, y, z)
    local list = {}
    for _, it in ipairs(s.floors[k] or {}) do if it.on then list[#list + 1] = { it, dist(it.x, it.y, it.z, x, y, z) } end end
    table.sort(list, function(p, q) return p[2] > q[2] end)
    -- (what is on its way out already counts: one look asks for no more than what is lacking)
    n = max(0, n - #self.going)
    for i = 1, min(#list, n) do self:_leave(s, list[i][1]) end
    return min(#list, n)
end
-- Near stairs: the models of the storey they lead to come into memory, so that its furniture is there when he is.
function V:_warm(s, k, a, d)
    local W = self.o.props
    if not W.loaded or self.blind then return end
    for _, q in ipairs(s.plan.stairs or {}) do
        local to = q[1] == k and k + 1 or q[1] == k - 1 and k - 1 or nil
        local l = to and s.floors[to]
        if l and #l > 0 and self:_by(q, to < k, a, d) < V.STAIRS.clear + 1.5 then
            for _ = 1, min(4, #l) do
                l.at = (l.at or 0) % #l + 1
                if not s.bad[l[l.at].model] then W.loaded(l[l.at].model) end
            end
        end
    end
end
function V:_must_left(s)
    for _, l in ipairs({ s.pend, s.queue, s.missing }) do for _, it in ipairs(l) do if it.must then return true end end end
    return false
end
function V:_work(s, x, y, z)
    local W = self.o.props
    s.rays = V.RAYS
    for i = #s.pend, 1, -1 do
        local it = s.pend[i]
        local wait = self.clock - it.asked
        local e = self:_seek(it, wait < 2 and 0.25 or 0.6)
        if e then
            table.remove(s.pend, i)
            self:_take(s, it, e)
        elseif wait > V.WAIT then
            table.remove(s.pend, i)
            if self.o.claims then self.o.claims:done(it) end
            it.tries = (it.tries or 0) + 1
            if it.tries < V.TRIES then s.queue[#s.queue + 1] = it
            else                                        -- its model may only be slow to load (seen in game, lab V11)
                s.lost, it.at, it.tries, it.since = s.lost + 1, self.clock + V.AGAIN, 1, nil
                s.missing[#s.missing + 1] = it
                self.log("VCL|VILLA|MISSING|" .. s.id .. "|" .. it.model)
            end
        end
    end
    for i = #s.missing, 1, -1 do
        if self.clock >= s.missing[i].at then
            local it = table.remove(s.missing, i)
            s.lost = s.lost - 1
            local e = self:_seek(it, 0.6)
            if e then self:_take(s, it, e) else s.queue[#s.queue + 1] = it end
        end
    end
    local asks, i, here = 0, 1, {}
    while asks < V.ASKS and #s.pend < V.PENDING and s.queue[i] and i <= 30 do
        local it, wait = s.queue[i], false
        if s.bad[it.model] == nil then s.bad[it.model] = not self:_valid(it.model) end
        if s.bad[it.model] then
            table.remove(s.queue, i)
            s.lost = s.lost + 1
            if s.bad[it.model] == true then self.log("VCL|VILLA|INVALID|" .. it.model) s.bad[it.model] = 1 end
        else
            -- Two pieces of one model side by side are asked for one after the other ; none comes into being round him.
            for _, p in ipairs(s.pend) do if p.model == it.model and dist(p.x, p.y, p.z, it.x, it.y, it.z) < 1.2 then wait = true end end
            -- Its model first: asked for without it, the object may never come (seen in game, lab V11).
            if W.loaded and not self.blind and not wait then
                if here[it.model] == nil then here[it.model] = W.loaded(it.model) == true end
                it.since = it.since or self.clock
                it.unseen = not here[it.model]
                wait = it.unseen and self.clock - it.since < V.MODEL
            end
            local car = not wait and s.cars and #s.cars > 0 and self:_on_car(it, s.cars)
            if car then
                s.blocked = s.blocked or self.clock
                if not s.said and self.clock - s.blocked > V.PARKED.say then
                    s.said = true
                    self.log("VCL|VILLA|CAR|" .. s.id .. "|" .. it.model)
                    if self.o.say then self.o.say(V.PARKED.text) end
                end
            end
            local lies = true
            if wait or car or (not s.held and self:_on_him(it, x, y, z)) then lies = false
            elseif it.bed then lies = self:_lie(s, it) end
            if lies == "far" then                       -- (built when he is near, on the real ground)
                table.remove(s.queue, i)
                if it.on then it.on, s.asked = nil, s.asked - 1 else s.near[#s.near + 1] = it end
            elseif not lies then i = i + 1
            else
                if it.soil then self:_soil(s, it) elseif it.basin then self:_raise(s, it) end
                if not W.request(it.model, it.x, it.y, it.z - (it.lift or 0)) then break end
                it.asked = self.clock
                if self.o.claims then self.o.claims:ask(it, self, it.model, it.x, it.y, it.z) end
                s.pend[#s.pend + 1] = table.remove(s.queue, i)
                asks = asks + 1
            end
        end
    end
    if #s.queue == 0 and #s.pend == 0 and not s.told and not s.short then
        s.told = true
        self.log(string.format("VCL|VILLA|%s|%s|%d of %d|%.1f s", #s.near > 0 and "HOUSE" or "WHOLE", s.id, #s.objs, s.fixed + s.asked, self.clock - s.born))
    end
    -- One piece a tick is looked at: what the game took away is asked for again.
    if s.told and #s.objs > 0 then
        s.at = (s.at or 0) % #s.objs + 1
        local it = s.objs[s.at]
        if not W.exists(it.e) then
            self.taken[it.e] = nil
            if self.o.claims then self.o.claims:free(it.e, self) end
            it.e = nil
            table.remove(s.objs, s.at)
            it.tries, s.told = 0, nil
            s.queue[#s.queue + 1] = it
        end
    end
end
-- The front door stays shut until the floors, the walls and the stairs all stand.
function V:_front(s)
    local open = not self:_must_left(s)
    for _, it in ipairs(s.objs) do
        if it.shut and it.stands ~= open then
            it.stands = open
            self.o.props.place(it.e, it.x, it.y, it.z, open and it.heading or it.shut, it.pitch, it.roll)
        end
    end
end
-- The gates of the fence, each for itself: one for cars slides along its fence, one for people turns about its post. None closes on a car.
function V:_garden_gates(s, dt, x, y, z)
    local G = V.GATE
    for _, it in ipairs(s.objs) do
        if it.kind == "gate" and it.slide then
            local half = it.slide > 0 and it.slide / 2 or 0.6
            local mx, my = it.x + cos(it.heading) * half, it.y + sin(it.heading) * half
            local far, wide = dist(mx, my, it.z, x, y, z), it.slide > 0
            local open = far < (wide and G.near or G.walk) or it.open and far <= (wide and G.far or G.walk + 1.5) or false
            if it.open and not open and self.o.cars then
                it.seen = (it.seen or 0) - dt
                if it.seen <= 0 then
                    it.seen = V.PARKED.look
                    local ok, list = pcall(self.o.cars, mx, my, it.z, half + 3)
                    it.kept = ok and type(list) == "table" and #list > 0
                end
                open = it.kept == true
            end
            it.open = open
            local to, at = open and 1 or 0, it.way or 0
            if at ~= to then
                it.way = at < to and min(to, at + dt / G.seconds) or max(to, at - dt / G.seconds)
                self.o.props.place(it.e, it.x + cos(it.heading) * it.slide * it.way, it.y + sin(it.heading) * it.slide * it.way, it.z, it.heading + math.rad(it.swing) * it.way, it.pitch, it.roll)
            end
        end
    end
end
-- The garage doors: they go down into the ground before him, and come up again when he is far from them.
function V:_gates(s, dt, x, y, z)
    local G, away = V.GATE, 1e9
    self:_garden_gates(s, dt, x, y, z)
    for _, it in ipairs(s.objs) do if it.kind == "gate" and not it.slide then away = min(away, dist(it.x, it.y, it.z, x, y, z)) end end
    if away < G.near then s.open = true elseif away > G.far then s.open = false end
    local to = s.open and 1 or 0
    if s.gate == to then return end
    s.gate = s.gate < to and min(to, s.gate + dt / G.seconds) or max(to, s.gate - dt / G.seconds)
    for _, it in ipairs(s.objs) do
        if it.kind == "gate" and not it.slide then self.o.props.place(it.e, it.x, it.y, it.z - s.gate * G.down, it.heading, it.pitch, it.roll) end
    end
end
function V:_clear(why)
    local s = self.up
    if not s then return end
    if s.held then self.o.travel.hold(false) s.held = nil end
    for _, l in ipairs({ s.pend, s.missing }) do for _, it in ipairs(l) do self:_later(it) end end
    for _, it in ipairs(s.objs) do self:_remove(it) end
    self.up = nil
    self.log("VCL|VILLA|GONE|" .. s.id .. "|" .. why)
end

-- What stands: its id, whole or not. For who must not build at the same time, and for the garages.
function V:standing() return self.up and self.up.id or nil, self.up ~= nil and self.up.told == true end
-- Can one live in it: every floor, wall, stair and door is there. (Its furniture and its cars are put there then.)
-- Not when its home has another plan now (another save was loaded while he is in it): its things and its cars have other places.
function V:ready(id)
    local s = self.up
    if s == nil or s.id ~= id or s.leaving or s.whole ~= true then return false end
    for _, row in ipairs(self.o.villas() or {}) do if row.id == id then return row.plan == s.plan end end
    return false
end
-- How many objects it is made of, whole.
function V:size(id) return self.up and self.up.id == id and self.up.size or 0 end
-- The same with all of its plan, or nil: not counted yet. (Not built: with the pool in small sheets, a few more than with its real water.)
function V:whole(id)
    if self.up and self.up.id == id then return self.up.full end
    for _, row in ipairs(self.o.villas() or {}) do if row.id == id then return self.sizes and self.sizes[row.plan] or nil end end
    return nil
end
-- Is he on the plot of what stands? Then it stays, whatever else is wanted: he may be upstairs.
function V:_here(s, x, y, z)
    local a, t, up = inside(s.frame, x, y, z)
    return abs(a) < s.plan.w / 2 and t > 0 and t < s.plan.d and up > -2 and up < 16
end
-- Does he stand higher than the ground floor of this villa, on his feet?
function V:_high(row, x, y, z)
    local a, t, up = inside(row.frame, x, y, z)
    return abs(a) < row.plan.w / 2 and t > 0 and t < row.plan.d and up > 1.6 and up < 14 and (not self.o.travel.well or self.o.travel.well())
end
function V:_drop()
    if self.caught then self.o.travel.hold(false) end
    self.caught = false
end
-- The villa whose plot he is on, or nil ; and whether there is a roof of it over him.
function V:on_plot(x, y, z)
    for _, row in ipairs(self.o.villas() or {}) do
        local a, t, up = inside(row.frame, x, y, z)
        if abs(a) < row.plan.w / 2 and t > 0 and t < row.plan.d and up > -2 and up < 16 then
            -- (Plan.level, without the module: he may just have been brought here, and it is compiled in a tick of its own)
            local roof, storey = false, self.storey or self.o.plans.H
            for _, q in ipairs(row.plan.slabs) do
                if (q[1] < 0 and 0 or row.plan.raise + q[1] * storey) > up and a > q[2] and a < q[4] and t > q[3] and t < q[5] then roof = true end
            end
            return row.id, roof
        end
    end
    return nil, false
end
function V:near(x, y, z)
    local best, far
    self.middles = self.middles or setmetatable({}, { __mode = "k" })     -- [frame] = the middle of the plan that stands there
    for _, row in ipairs(self.o.villas() or {}) do
        local m = self.middles[row.frame]
        if not m or m.plan ~= row.plan then
            m = { plan = row.plan }
            self.storey = self.o.plans.H
            m.x, m.y, m.z = self.o.plans.at(row.plan, row.frame, 0, row.plan.d / 2, -1)
            self.middles[row.frame] = m
        end
        local d = dist(m.x, m.y, m.z, x, y, z)
        if not far or d < far then best, far = row, d end
    end
    return best, far
end
function V:tick(dt)
    self.clock = self.clock + dt
    self:_sweep()
    local x, y, z = self.o.travel.where()
    if not x then return end
    self.look = self.look - dt
    if self.look <= 0 then
        self.look = V.LOOK
        local row, far = self:near(x, y, z)
        local s = self.up
        local may = not self.o.may or self.o.may() ~= false
        -- The game was saved upstairs: he is held from the first look on, the house may have to wait.
        if self.caught == nil then
            self.caught = not s and row ~= nil and (self.refused[row.id] or -1) < self.clock and self:_high(row, x, y, z) and self.clock
            if self.caught then self.o.travel.hold(true) end
        elseif self.caught and (self.clock - self.caught > V.HOLD or not row or not self:_high(row, x, y, z)) then self:_drop() end
        if s and self:_here(s, x, y, z) then
            if s.leaving then self.log("VCL|VILLA|STAYS|" .. s.id .. "|he is there") end
            s.leaving = nil
        elseif s and not s.leaving then
            s.leaving = (not row or row.id ~= s.id and far < V.SEEN) and "another" or row.id == s.id and row.plan ~= s.plan and "another plan"
                or row.id == s.id and far > V.GONE and "far" or not may and "makes room" or nil
            if s.leaving then s.left = self.clock end
        end
        if s and s.leaving then
            -- The cars are put away first: their floor goes with it.
            local ok, empty = true, true
            if self.o.settled then ok, empty = pcall(self.o.settled, s.id) end
            if ok and empty ~= true and self.clock - s.left < V.LEAVE then return end
            self:_clear(s.leaving)
            return
        end
        if not s and row and far < V.SEEN and may and (self.refused[row.id] or -1) < self.clock and self:gone() and self:_loaded() and self:_fits(row) then
            local seen = self.plotted
            self.plotted = nil
            local good, why = true, nil
            if not (seen and seen.row == row.id and seen.plan == row.plan and self.clock - seen.at < 1) then good, why = self:_plot(row) end
            if good == false then
                self.refused[row.id] = self.clock + 60
                self:_drop()
                self.log("VCL|VILLA|REFUSED|" .. row.id .. "|" .. why)
                return
            end
            if not seen then                            -- (the rays in one tick, the pieces in the next)
                self.plotted, self.look = { row = row.id, plan = row.plan, at = self.clock }, 0
                return
            end
            if self:_start(row) == false then self:_drop() return end
            self.up.close = far < V.CLOSE
            -- The game was saved in the house, or he comes from the sky: he stays where he is until there is a floor.
            local caught = self.caught
            self.caught = false
            if caught or self:_high(row, x, y, z) then
                self.up.held = self.clock
                self.o.travel.hold(true)
            end
        elseif s and row and row.id == s.id and #s.near > 0 and far < V.CLOSE then
            for _, it in ipairs(s.near) do s.queue[#s.queue + 1] = it end
            s.near, s.told, s.stairs = {}, nil, 0
        elseif s and row and row.id == s.id and s.told and #s.near == 0 and far > V.CLOSE + 25 then
            self:_thin(s)
        end
        if s and row and row.id == s.id then s.close = far < V.CLOSE or s.close and far <= V.CLOSE + 25 end
        if s and self.o.more then self:_yield(s, self.o.more(s.id)) end
        if s and s.whole and row and row.id == s.id and far < V.CLOSE then self:_mow(s) end
    end
    local s = self.up
    if not s then return end
    self:_cars(s, dt)
    self:_floors(s, x, y, z, dt)
    self:_work(s, x, y, z)
    if s.held and (not self:_must_left(s) or self.clock - s.held > V.HOLD) then
        s.held = nil
        self.o.travel.hold(false)
    end
    if not s.whole and not self:_must_left(s) then
        s.whole = true
        self.log(string.format("VCL|VILLA|READY|%s|%.1f s", s.id, self.clock - s.born))
    end
    self:_front(s)
    self:_gates(s, dt, x, y, z)
end
-- Is the module of the plans there? Compiled in a tick of its own (vcl_memory.ready): asked again at the next one.
function V:_loaded()
    if require("vcl_memory").ready("vcl_villa_plan") then return true end
    self.look = 0
    return false
end
-- Is there room for all of it now? It waits, and is never built over what is still going.
function V:_fits(row)
    if not self.o.room then return true end
    self.sizes = self.sizes or {}
    local n = self.sizes[row.plan]
    if not n then                                       -- (alone in its tick: counting is as long as building)
        self.sizes[row.plan] = self.o.plans.count(self.o.plans.parts(row.plan))
        self.look = 0
        return false
    end
    local more = self.o.more and self.o.more(row.id) or 0
    if self.o.room(min(n, V.MOST - more)) then self.waits = nil return true end
    if not self.waits then self.waits = true self.log("VCL|VILLA|WAITS|" .. row.id .. "|something of ours is still there") end
    return false
end
-- He puts more things of his own there: things of the garden and furniture of the plan make room, the last ones first.
function V:_yield(s, more)
    if more <= s.more then return end
    s.more, s.stairs = more, 0
    self:_spill(s)
end
-- He goes away: what is only seen from near goes first.
function V:_thin(s)
    local keep = {}
    for _, it in ipairs(s.objs) do
        if it.late then
            self:_remove(it)
            it.tries = 0
            s.near[#s.near + 1] = it
        else keep[#keep + 1] = it end
    end
    s.objs = keep
    self.log("VCL|VILLA|THIN|" .. s.id .. "|" .. #keep .. " pieces")
end
-- After its faults: what stands goes once he is off its plot, and what still comes goes too.
function V:_after(dt)
    self.clock = self.clock + dt
    if self.up then
        local x, y, z = self.o.travel.where()
        if not x or self:_here(self.up, x, y, z) then return end
        if not pcall(self._clear, self, "fault") then self.up = nil end
    end
    self:_sweep()
end
-- Under guard: after three faults the villa is taken away and nothing more is built.
function V:step(dt)
    if self.broken then pcall(self._after, self, dt) return false end
    local ok, err = pcall(self.tick, self, dt)
    if ok then return true end
    self.faults = self.clock - (self.faulted or self.clock) > V.CALM and 1 or (self.faults or 0) + 1
    self.faulted = self.clock
    self.log("VCL|VILLA|ERROR|" .. tostring(err))
    if self.faults >= 3 then
        self.broken, self.caught = true, false
        if self.up then self.up.held = nil end
        pcall(self.o.travel.hold, false)
        pcall(self._after, self, 0)
    end
    return false
end
-- The script ends: everything goes ; what was asked for and has not come yet is noted for the next one.
-- Upstairs, he is put before the front door: his floor goes now.
function V:release()
    local s, n = self.up, self.up and #self.up.objs or 0
    pcall(function()
        local x, y, z = self.o.travel.where()
        if x and self.caught then s = s or self:near(x, y, z) end          -- (held, and the house has not begun)
        if not s or not x or not self.o.travel.move or not self:_high(s, x, y, z) then return end
        local ex, ey, ez = self.o.plans.at(s.plan, s.frame, s.plan.entry[1], s.plan.entry[2], -1)
        self.o.travel.move(ex, ey, ez + 1, s.frame.heading)
    end)
    pcall(self._drop, self)
    pcall(self._clear, self, "release")
    local list = {}
    if n > 4 or #self.going > 4 then list[1] = { gone = n } end
    for i, w in ipairs(self.late) do if i <= 16 then list[#list + 1] = { m = w.model, x = w.x, y = w.y, z = w.z, l = w.lift } end end
    self:_lawns(list)
    if self.o.late then pcall(self.o.late.set, list) end
end

return V
