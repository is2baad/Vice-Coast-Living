-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL workshop: the works on a parked car that the player does with his own hands, on top of vcl_garage (the cars, their records, the
-- previews, the prices). Not a tuning simulator: a car is repaired, painted, gets other rims.
--
-- REPAIR. Beside a damaged car E tells what it needs and what the parts cost ; E again pays once, and the work starts: under the hood, at
--   the wheels, on the body. A car that is only dirty costs nothing. The parts belong to the car: when he leaves the work, crashes or loads
--   his save, they wait for it, and are never paid twice.
-- PAINT, RIMS. The preview is the one of vcl_garage, free, undone when he walks away. "Do the work" gives him the spray gun or the wrench ;
--   the bill is paid with the last gesture. Left before the end, nothing was paid.
--
-- THE PARTS, one short text for each car in the save (Core global "wp<uid>"): "1;<car>;<kinds he has>;<kinds ordered>;<ticket>;<dollars>".
--   Written with the order FIRST, then paid (vcl_pay, by the ticket), then the ordered kinds become his. Cut in between: settled at the next
--   load by the ticket. <car> is a sum of its model, for the number of a car that was let go is given again.
-- Logic only: the game is in o.garage.port and o.port (vcl_workshop_port). Common subset of Luau and Lua 5.1. Metres, seconds, radians.

local Hand = require("vcl_handwork")
local Steps = require("vcl_memory").spare("vcl_repair_steps")

local S = {}
S.__index = S

-- DOLLARS OF PARTS. Here and nowhere else. A kind costs from `least` to `most` with its damage ; a tire has one price.
S.PARTS = { engine = { least = 150, most = 1800 }, body = { least = 120, most = 1400 }, tire = 180 }
S.KINDS = { { "e", "engine", "Engine" }, { "w", "wheels", "Tires" }, { "b", "body", "Body" } }     -- letter in the save, name, for the player: the order of the work
S.HURT, S.DENT, S.DIRT = 0.98, 0.02, 0.3    -- as vcl_garage_port: under, over, over
S.NEAR = 6                  -- metres from the middle of a car: its works are offered
S.LEVEL = 3                 -- metres up or down: the same floor
S.HAND = 25                 -- metres: the car the equipment serves
S.ASKED, S.SOON = 25, 0.8   -- seconds a price told stands ; seconds before a second E counts as a yes
S.LOOK = 0.5                -- seconds between two looks
S.SETTLE = 0.6              -- seconds before a new coat is looked at: what else went with it?
S.SPRAY = "prop_am_garage_spraygun_01a"
-- The slots of the liveries, by the sum of their names (LIVERY, LIVERY_LAYER_2, LIVERY_ROOF, LIVERY_BUMPER_R, LIVERY_BUMPER_F). Which livery a car
-- wears tells nothing (a plain car has parts there too): what counts is that a coat does not make one go.
S.LIVERY = { [0x805D8F10] = true, [0x46268FEE] = true, [0x673756C7] = true, [0xF5EF783F] = true, [0x5C58C50C] = true }

S.SAY = {
    livery = "This paint would erase the livery of the car. It has its own look again. Nothing was paid.",
    lost = "This paint takes other parts off the car. It has its own look again. Nothing was paid.",
    undone = "The car has its own look again. Nothing was paid.", new_look = "The car has its new look.", room = "There is no room to work around this car. Move it away from the wall.",
    burnt = "This car is a wreck. Go away and come back: it stands here again, badly damaged.",
    no_car = "Park one of your cars here first.", nothing = "This car needs nothing.", kept = "The parts are yours. Repair the car when you like.",
    wash = "Go to the hood of the car and press E.", clean = "This car is clean.",
    pick = "Pick a color or rims first.", pages = "In My Garages, open this car and pick a new look.", busy = "Finish the paint first.",
}
-- Where the next pass is, said when one ends: the prompt only shows once he stands there.
S.NEXT = { left = "Now the driver's side of the car.", right = "Now the other side of the car.", front = "Now the hood, from the front of the car.",
    washleft = "Now the driver's side of the car.", washright = "Now the other side of the car.",
    engine = "Now the engine, from the front of the car.", body = "Now the body, from the side of the car.", polish = "Now polish the car.",
    fl = "Now a wheel.", fr = "Now a wheel.", rl = "Now a wheel.", rr = "Now a wheel." }

local floor, min, sqrt = math.floor, math.min, math.sqrt
local function away(ax, ay, bx, by) return sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end
-- 1234567 -> "1 234 567 $", as everywhere in VCL
local function money(n)
    local out = string.gsub(string.reverse(string.gsub(string.reverse(tostring(floor(n))), "(%d%d%d)", "%1 ")), "^ ", "")
    return out .. " $"
end
S.money = money

-- The poses. Seen at a car on 29 Dec 2026 (lab A3): on his knees at a wheel with the wrench, the hammer and the sponge at a side, and three
-- scenarios of the game for a car: he looks into the hood, he rubs it bent over it with a cloth, he rubs a rim. The cloth comes with them
-- (own) ; the tool named by the step is for the clip that takes over when the game refuses the scenario.
local function step(act, tool, anim, part, say) return { act = act, tool = tool, anim = anim, part = part, say = say } end
local WRENCH, SPONGE, HAMMER = Steps.TOOLS.wrench, Steps.TOOLS.sponge, Steps.TOOLS.hammer
local function car_pose(name, after)
    local ways = { { name = name, scenario = name, own = true } }
    for _, way in ipairs(Hand.ANIMS[after]) do ways[#ways + 1] = way end
    return ways
end
Hand.ANIMS.car_look = car_pose("vehicle_interact_car_inspectengine", "wrench")
Hand.ANIMS.car_hood = car_pose("vehicle_exterior_car_buff_hood_withrag", "wipe")
Hand.ANIMS.car_rim = car_pose("vehicle_exterior_car_clean_rims", "wrench_low")
S.WORK = {
    engine = { title = "Repair the engine", seconds = 14, step("turn", WRENCH, "car_look", 0.5, "Fit the new parts"), step("scrub", SPONGE, "car_hood", 0.5, "Wipe the engine clean") },
    wheel = { title = "Change the tire", seconds = 9, step("turn", WRENCH, "wrench_low", 1, "Tighten the wheel nuts") },
    body = { title = "Knock the dents out", seconds = 9, step("strike", HAMMER, "hammer", 1, "Knock the dents out") },
    polish = { title = "Polish the body", seconds = 7, step("scrub", SPONGE, "wipe", 1, "Polish the body") },
    clean = { title = "Clean the car", seconds = 9, step("scrub", SPONGE, "wipe", 1, "Wash the car") },
    wash = { title = "Clean the car", seconds = 6, step("scrub", SPONGE, "wipe", 0.7, "Wash the side, long strokes"), step("scrub", SPONGE, "wipe_low", 0.3, "Wash the lower part") },
    spray = { title = "Paint the car", seconds = 7, step("scrub", S.SPRAY, "wipe", 1, "Spray the paint, side to side") },
    rims = { title = "Fit the rims", seconds = 10, step("turn", WRENCH, "wrench_low", 0.6, "Tighten the wheel nuts"), step("scrub", SPONGE, "car_rim", 0.4, "Polish the rim") },
}
-- At the hood he bends over it. (The hammer beats at the height of a mirror: at the hood the dents are rubbed out.)
S.AT_HOOD = {
    body = { title = "Rub the dents out", seconds = 9, step("scrub", SPONGE, "car_hood", 1, "Rub the dents out") },
    polish = { title = "Polish the body", seconds = 7, step("scrub", SPONGE, "car_hood", 1, "Polish the hood") },
    clean = { title = "Clean the car", seconds = 6, step("scrub", SPONGE, "car_hood", 1, "Wash the hood") },
}
-- Beside a low car (under S.LOW metres high) the hand that rubs a wall goes over its roof (seen in game on 30 Dec 2026): he works on his knees.
S.LOW = 1.32
S.AT_LOW = {
    body = { title = "Rub the dents out", seconds = 9, step("scrub", SPONGE, "wipe_low", 1, "Rub the dents out") },
    polish = { title = "Polish the body", seconds = 7, step("scrub", SPONGE, "wipe_low", 1, "Polish the body") },
    clean = { title = "Clean the car", seconds = 9, step("scrub", SPONGE, "wipe_low", 1, "Wash the car") },
    wash = { title = "Clean the car", seconds = 6, step("scrub", SPONGE, "wipe_low", 1, "Wash the side, long strokes") },
    spray = { title = "Paint the car", seconds = 7, step("scrub", S.SPRAY, "wipe_low", 1, "Spray the paint, side to side") },
}
-- What stands on the floor beside him while he works: the model, metres along the car from where he stands (to its middle, or his side), and out
-- of it from its flank, turned from the way he looks. Put by the kit, gone with the work. NOT seen yet: which end of the jack is its head.
S.AID = { wheel = { "prop_am_car_jack_02a", 0.85, 0.3, 0 }, wash = { "prop_am_bucket_02a", 0.6, 0.45, 0 }, clean = { "prop_am_bucket_02a", 0.6, 0.45, 0 } }
S.RINSE = 0.32              -- the dirt left after a side: over S.DIRT, or the rest of the work would be forgotten
-- The gun (its nozzle at -x, its foot at 0, 0.36 m high) in the raised hand that rubs a wall. Lab A4 showed it there upside down, the nozzle to
-- the car, its foot up ; this is the same turned by half a turn about the nozzle. That turn is worked out, NOT seen: lab A4b.
Hand.GRIPS[S.SPRAY] = { wipe = { -0.1, 0, 0.05, 0, -math.pi / 2, math.pi } }

-- What a garage lets him do on one car. g: its record { repair, paint, custom, workshop } ; bay: the kind of the place the car stands on.
-- A station serves every car of its garage. A workshop bay has the three equipments, for the car that stands on it, and only there. The
-- garage is his (its record says so), so its bay is too: nobody else's bay is in his records.
function S.allowed(g, what, bay)
    if not g then return false end
    return g[what] == true or g.workshop == true and bay == "workshop" and (what == "repair" or what == "paint" or what == "custom")
end

local function sign(c)
    local a, text = 7, c.model
    for i = 1, #text do a = (a * 31 + string.byte(text, i)) % 1000003 end
    return tostring(a)
end
local function parse(text)
    local car, has, new, ticket, amount = string.match(text or "", "^1;(%d+);(%l*);(%l*);(%d+);(%d+)$")
    if not car then return nil end
    return { car = car, has = has, new = new, ticket = tonumber(ticket), amount = tonumber(amount) }
end
local function text_of(r) return table.concat({ 1, r.car, r.has, r.new, r.ticket, r.amount }, ";") end
local function joined(a, b)
    for k in string.gmatch(b, "%l") do if not string.find(a, k, 1, true) then a = a .. k end end
    return a
end
S.parse, S.text_of, S.sign = parse, text_of, sign

-- o: garage (vcl_garage) ; port (vcl_workshop_port) ; core ; pay() -> vcl_pay or nil ; log(line) ; say(text) ;
--   open(uid, what) (optional): shows the page of a car ; kit (vcl_workshop_kit, optional): where the equipment stands
function S.new(o)
    local self = setmetatable({}, S)
    self.o, self.garage, self.core, self.port = o, o.garage, o.core, o.port
    self.log = function(line) (o.log or function() end)("VCL|WORKSHOP|" .. line) end
    self.tell = function(text) if o.say then o.say(text) end end
    self.clock, self.look, self.list, self.word, self.done, self.at = 0, 0, {}, "", {}, {}
    return self
end

-- The kinds of parts that wait for this car, as letters. An order that is not settled counts for nothing yet.
function S:has(uid)
    local c = self.garage:car(uid)
    local r = c and self:_parts(c)
    return r and r.has or ""
end
-- An order cut by the end of the game: his when its ticket was taken, forgotten otherwise. Once for each load.
function S:_settle()
    local pay = self.o.pay()
    if self.gen == self.core.gen or not pay or pay.gen ~= self.core.gen or pay:to_verify() or not self.garage:ready() or self.clock < (self.again or 0) then return end
    self.gen, self.quote, self.done, self.spray, self.active = self.core.gen, nil, {}, nil, nil
    local all = {}
    for k, v in pairs(self.core.state.global or {}) do
        local uid = string.match(k, "^wp(%d+)$")
        if uid then all[#all + 1] = { tonumber(uid), v } end
    end
    for _, p in ipairs(all) do
        local r, c = parse(p[2]), self.garage:car(p[1])
        if r and r.new ~= "" then
            local taken = pay:was_taken(r.ticket)
            if taken then r.has = joined(r.has, r.new) end
            r.new, r.ticket, r.amount = "", 0, 0
            -- Refused by the save: the text with its ticket is still there, and tells the same next time.
            if not self:_put(p[1], r) then self.gen, self.again = nil, self.clock + 5 end
            self.log("SETTLED|" .. p[1] .. "|taken=" .. tostring(taken))
        end
        -- The car was let go and its number given again, or not: nothing is left to repair. Not when the garages cannot be read.
        if not self.garage.broken and (not c and not self.garage.store:unread() or c and r and r.car ~= sign(c)) then self:_put(p[1], nil) end
    end
end

-- A car of his that stands on its place, whole and empty: its entity and its record ; or nil and why.
function S:_car(uid, what)
    local g = self.garage
    local ok, code = g:able()
    if not ok then return nil, code end
    local c, l = g:car(uid), g.live[uid]
    if not c then return nil, "none" end
    if not self:can(uid, what) then return nil, "station" end
    if c.at ~= "i" or not l or not l.e or l.step or not g.port.exists(l.e) then return nil, "away" end
    if g.port.dead(l.e) then return nil, "burnt" end
    return l.e, c
end
function S:can(uid, what)
    local c = self.garage:car(uid)
    local s = c and self.garage:spot(c)
    if c and what == "wash" then return self.garage.geared ~= nil and self.garage:geared(c.place, "wash") end
    return c ~= nil and S.allowed(self.garage.d.garages[c.place], what, s and s.t)
end

S.OUT = 0.6                 -- metres from the car to the middle of him

-- THE REPAIR, one work after the other ------------------------------------------------------------------------------------------------------
local ANY = { "left", "right", "front", "rear" }

function S:_read()
    if not self.reading then return end
    local k, r = next(self.reading)
    if not k then return end
    self.reading[k] = nil                    -- (asked again: colors() puts it back while there is more to read)
    pcall(self.colors, self, r[1], r[2])
end
-- Looks at every new coat a moment after it was put on, whoever asked for it.
function S:_watch(dt)
    local s = self.garage.session
    if not s then
        self.seen = nil
        if self.spray then
            self.spray = nil
            self.look = 0
            self.tell(S.SAY.undone)
        end
        return
    end
    local n = 0
    for slot, part in pairs(s.now) do n = (n * 31 + slot % 65521 + part) % 4294967291 end
    if not self.seen or self.seen.s ~= s or self.seen.n ~= n then self.seen = { s = s, n = n, t = 0 } return end
    if self.seen.ok or s.wheels and s.check then return end
    self.seen.t = self.seen.t + dt
    if self.seen.t < S.SETTLE then return end
    self.seen.ok = true
    local why = self:_lost(s)
    if why then
        self.spray, self.seen = nil, nil
        self.garage:cancel()
        self.tell(S.SAY[why])
    end
end

-- WHAT THE HANDS CAN DO (vcl_letting.elsewhere) ---------------------------------------------------------------------------------------------
-- At the equipment: the price of the parts, or the page of the car. A press there never starts a work: it answers.
function S:_equipment(out, mx, my, mz)
    if not self.o.kit or self.garage.port.driving() then return end
    for _, k in ipairs(self.o.kit:near(mx, my, mz)) do
        local title = k.what == "repair" and "Repair parts" or k.what == "paint" and "Paint a car" or k.what == "wash" and "Wash a car" or "Change the rims"
        out[#out + 1] = { key = "kit:" .. k.place .. ":" .. k.what, id = k.place, kind = "car", title = title, x = k.x, y = k.y, z = k.z, reach = 1.4, any_height = true, seconds = 1,
            begin = function()
                local uid = self:_served(k.place, k.what, k.x, k.y)
                if not uid then return false, S.SAY.no_car end
                if k.what == "wash" then return false, (self.port.damage((self:_car(uid, "wash"))).dirt or 0) > S.DIRT and S.SAY.wash or S.SAY.clean end
                if k.what ~= "repair" then
                    if self.o.open then self.o.open(uid, k.what) end
                    return false, S.SAY.pages
                end
                local est = self:quote_of(uid)
                if est and #est.lines == 0 then return false, S.SAY.nothing end
                local ok, text = self:_ask(uid)
                return false, ok and S.SAY.kept or text
            end }
    end
end
function S:_works()
    local out, g = {}, self.garage
    if not g:ready() or g.broken or self.gen ~= self.core.gen then return out end
    local mx, my, mz = g.port.me()
    if not mx then return out end
    if self.spray then
        out[1] = self:_painting()
        return out
    end
    -- (at the wheel nothing is done by hand: the work on the next car would hide the words of the place)
    if g.session or g.port.driving() then return out end
    for uid, l in pairs(g.live) do
        local x, y, z = nil, nil, nil
        if l.e and not l.step then x, y, z = g.port.pos(l.e) end
        -- (a level of a parking may be right under a driveway)
        if x and (self.active == uid or away(x, y, mx, my) < S.NEAR and math.abs(z - mz) < S.LEVEL) then
            local e, c = self:_car(uid, "repair")
            if e then out[#out + 1] = self:_repair(uid, e, c)
            else
                e, c = self:_car(uid, "wash")
                if e then out[#out + 1] = self:_repair(uid, e, c, true) end
            end
        elseif not x or away(x, y, mx, my) > S.HAND then
            self.done[uid], self.at[uid] = nil, nil
        end
    end
    self:_equipment(out, mx, my, mz)
    return out
end
-- The list, and a word that changes when it does.
function S:works() return self.list, self.word end

-- (another save, or the car gone in the middle: nobody ends the work)
function S:_idle() if not self.active then return end local l = self.garage.live[self.active] if not l or not l.e then self.active = nil self:_aid(nil) end end

-- Every tick, after the one of vcl_garage.
function S:tick(dt)
    dt = type(dt) == "number" and dt > 0 and min(dt, 0.5) or 0
    self.clock, self.look = self.clock + dt, self.look - dt
    if self.core.ready ~= true or self.core.readonly then self.list, self.word = {}, "" return end
    if self.gen ~= self.core.gen then self.list, self.word = {}, "" self:_settle() end
    self:_watch(dt)
    self:_read()
    self:_idle()
    local p = self.spray
    if p and p.n > #p.list then
        local ok, code = self:_paid()
        if not ok then self.tell(S.say(code)) elseif code == "kept" then self.tell(S.SAY.new_look) end
    end
    if self.o.kit then self.o.kit:tick(dt) end
    if self.look > 0 then return end
    self.look = S.LOOK
    self.list = self:_works()
    local w = {}
    for i, t in ipairs(self.list) do w[i] = t.key .. "=" .. t.title end
    self.word = table.concat(w, ";")
end
function S:unload()
    pcall(self._hood, self, nil)
    pcall(self._aid, self, nil)
    if self.o.kit then pcall(self.o.kit.unload, self.o.kit) end
end

-- Seldom asked for: in vcl_workshop_more, loaded when they are asked for.
-- (what the functions below share with this module)
S._own = { away = away, money = money, sign = sign, parse = parse, text_of = text_of, joined = joined, ANY = ANY }
require("vcl_memory").parts(S, "vcl_workshop_more", { "work", "estimate", "due", "told", "say", "_parts", "_put", "_garage", "_damage", "quote_of",
    "buy", "_ask", "_place", "_spot", "stages", "_repair", "_aid", "_hood", "_finished", "colors", "warm", "_lost", "page", "start", "_paid",
    "_painting", "_served" })

return S
