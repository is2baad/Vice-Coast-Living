-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL lift: the cabin behind the lift doorway of a parking (vcl_parking): what it is made of, its two leaves that slide, the
-- floors of its panel and the number that runs while it travels. It never moves: while its doors are shut, what stands around it
-- is changed. Who rides where, and what stands, is the business of vcl_parking.
--
-- Frame of a cabin: { x, y, z, heading } = the middle of the doorway on the floor, looking INTO the cabin. Across x, deep y.
-- o: place(e, x, y, z, heading), exists(e), solid(e, on) (optional), sound(name, x, y, z) (optional)
-- Measures: the game's own boxes. Common subset of Luau and Lua 5.1. No game call.

local Shell = require("vcl_shell")

local Lift = {}
Lift.__index = Lift

-- A whole cabin of the game in one object: its doorway at y = 0.15, inside 2.95 m wide, from y = 0.35 to 3.26, 2.58 m high. Its
-- own two leaves are drawn open. The first the game knows is taken. Seen solid in game on 29 Dec 2026 (all five are known).
Lift.CARS = { "prop_am_elevator_car_modern_02a", "prop_am_elevator_car_modern_01a", "prop_am_elevator_car_yhotel_01a", "prop_am_elevator_car_functional_01a",
    "prop_am_elevator_car_dated_01a" }
-- The doors: two leaves 2.20 m high. The game has no leaf of a lift by itself (those of its lifts are one piece with their frame):
-- a flush door is taken, turned so that its handle is at the far side, 0.90 m from the middle, behind the wall (the doorway is 1.72 m
-- wide). left, right: as seen from the parking ; at: how far aside their origin is ; turn: the side that is turned round.
Lift.LEAVES = {
    { left = "prop_am_door_comind_01a_l", right = "prop_am_door_comind_01a_l", at = 0, turn = -1 },
    { left = "prop_am_door_comind_11a_l", right = "prop_am_door_comind_11a_r", at = 0.835 },
    { left = "mint_door_26b_1m1_xx_b", right = "mint_door_26b_1m1_xx_b", at = 1.1, turn = 1 },
}
Lift.AT = { leaf = 0.36, car = 0.28, stand = 2.05, slide = 0.80 }      -- metres behind the face of the wall (0.31 thick) ; how far a leaf slides
-- Its lamp: the one of the levels, flat under the ceiling (2.584 m there) and over the back of who looks at the doors: out of his
-- sight, and seen from the parking when they open. As strong as in the levels (vcl_parking_plan_data: 110 to 150 for 18 to 25 m2): at
-- 32 the cabin was almost black in game on 29 Dec 2026, its steel sends little back and the eye is set for the level beside it.
Lift.LAMP = { model = "prop_am_light_panel_fluoro_01b", up = 2.52, deep = 2.75, glow = { 110, 255, 244, 228 } }
Lift.NEAR = { aside = 2.2, out = 3 }                    -- metres from the doorway where the call button works
Lift.BUTTON = { x = 1.15, y = -0.05, up = 1.15 }        -- where the call button is drawn
Lift.OPEN = 1.3             -- seconds the leaves take
Lift.CLEAR = 0.40           -- metres from the leaves: closer than that he is in their way, and the panel is not offered yet
Lift.STAY = 9               -- seconds they stay open with nobody there
Lift.COMING = 14            -- metres: who walks towards them from closer than this keeps them open
Lift.CALL = 1.0             -- seconds between the call and the doors

-- The first of the choices the game knows. valid(model) -> bool, or nil: not asked.
local function known(valid, model)
    if not valid then return true end
    local ok, yes = pcall(valid, model)
    return ok and yes == true
end
function Lift.pieces(frame, valid)
    local ax, out, A = Shell.axes(frame), {}, Lift.AT
    local function put(model, a, t, up, kind, must, turn)
        local x, y, z = Shell.world(ax, a, t, up)
        local it = { model = model, x = x, y = y, z = z, heading = ax.angle + (turn or 0), kind = kind, must = must == true, lift = 0 }
        out[#out + 1] = it
        return it
    end
    local car, leaves = nil, nil
    for _, m in ipairs(Lift.CARS) do if not car and known(valid, m) then car = m end end
    for _, l in ipairs(Lift.LEAVES) do if not leaves and known(valid, l.left) and known(valid, l.right) then leaves = l end end
    if not car or not leaves then return nil, "no cabin in this game" end
    -- Under it, a slab of ours: whatever the cabin is to the feet, he stands. Its top is 1 cm under the floors around.
    put(Shell.FLOOR.name, 0, 2.52, -Shell.FLOOR_DROP - 0.01, "floor", true)
    put(car, 0, A.car, 0, "car", true).lift = 0.15
    for side = -1, 1, 2 do
        local it = put(side < 0 and leaves.left or leaves.right, side * leaves.at, A.leaf, 0.005, "leaf", true, leaves.turn == side and math.pi or 0)
        it.side, it.x0, it.y0 = side, it.x, it.y
    end
    put(Lift.LAMP.model, 0, Lift.LAMP.deep, Lift.LAMP.up, "lamp", false).glow = Lift.LAMP.glow
    return out, { lamps = 1 }
end

-- Where one stands in it, looking at its doors.
function Lift.stand(frame)
    local x, y, z = Shell.world(Shell.axes(frame), 0, Lift.AT.stand, Shell.STAND)
    return x, y, z, frame.heading + math.pi
end
-- Is he in the cabin? past: metres of margin.
function Lift.holds(frame, x, y, z, past)
    local a, t, up = Shell.room(Shell.axes(frame), x, y, z)
    past = past or 0
    return math.abs(a) <= 1.5 + past and t >= Lift.AT.leaf + Lift.CLEAR + 0.05 - past and t <= 3.6 + past and up > -1.5 and up < 3
end
-- In the way of the leaves?
function Lift.between(frame, x, y, z)
    local a, t, up = Shell.room(Shell.axes(frame), x, y, z)
    return math.abs(a) < 1.2 and math.abs(t - Lift.AT.leaf) < Lift.CLEAR and up > -1.5 and up < 3
end
-- At the doorway, in the parking.
function Lift.before(frame, x, y, z)
    local a, t, up = Shell.room(Shell.axes(frame), x, y, z)
    return math.abs(a) < Lift.NEAR.aside and t < 0.25 and t > -Lift.NEAR.out and up > -1.5 and up < 3
end
function Lift.button(frame) return Shell.world(Shell.axes(frame), Lift.BUTTON.x, Lift.BUTTON.y, Lift.BUTTON.up) end
function Lift.panel(frame) return Shell.world(Shell.axes(frame), 0, Lift.AT.leaf + 0.15, 1.5) end

-- The floors ---------------------------------------------------------------------------------------------------------
-- A floor is a number: 0 the street, under it the parkings. What is written for it.
function Lift.label(n) return n == 0 and "G" or n < 0 and "B" .. -n or tostring(n) end
-- The floor of a home: that of its door over the street ; at the level of the street its building says nothing, and it is given
-- one that never changes. A penthouse is written PH.
function Lift.floor_of(home, street)
    local up = type(home.z) == "number" and type(street) == "number" and math.floor((home.z - Shell.STAND - street) / 3.2 + 0.5) or 0
    local ph = string.find(string.lower(home.name or ""), "penthouse", 1, true) ~= nil
    if up < 1 then up = ph and 40 or 2 + ((home.n or 1) * 7) % 23 end
    return up, ph and "PH" or Lift.label(up)
end
-- The number shown at `share` (0..1) of the way.
function Lift.passing(from, to, share)
    share = math.max(0, math.min(1, share))
    return Lift.label(math.floor(from + (to - from) * share + 0.5))
end

-- The doors ----------------------------------------------------------------------------------------------------------
function Lift.new(o)
    return setmetatable({ o = o, k = 0, want = 0, idle = 0, call = nil, frame = nil }, Lift)
end
function Lift:_sound(name)
    if self.o.sound and self.frame then
        local x, y, z = Shell.world(Shell.axes(self.frame), 0, Lift.AT.leaf, 1.6)
        pcall(self.o.sound, name, x, y, z)
    end
end
function Lift:set(frame) self.frame = frame end
function Lift:go(open)
    local want = open and 1 or 0
    self.idle, self.call = 0, nil
    if self.want == want then return end
    self.want = want
    self:_sound("lift-doors")
end
function Lift:ring()
    if self.call or self.want == 1 then return end
    self.call = Lift.CALL
end
function Lift:ding() self:_sound("lift-ding") end
function Lift:shut() return self.k <= 0 and self.want == 0 end
function Lift:open() return self.k >= 1 end
-- shell: what stands of the cabin (vcl_remote_runtime). him: his place, or nil. free: the doors may close by themselves.
function Lift:tick(dt, shell, x, y, z, free)
    if self.call then
        self.call = self.call - dt
        if self.call <= 0 then
            self:ding()
            self:go(true)
        end
    end
    local between = x ~= nil and self.frame ~= nil and Lift.between(self.frame, x, y, z)
    if self.want == 0 and self.k > 0 and between then self:go(true) end
    if self.want == 1 and self.k >= 1 and free then
        local far = x and self.frame and math.sqrt((x - self.frame.x) ^ 2 + (y - self.frame.y) ^ 2) or nil
        -- (looked at twice a second: closer than the time before, he is on his way)
        self.since = (self.since or 0) + dt
        if self.since >= 0.5 then
            self.coming = far ~= nil and self.far ~= nil and far < Lift.COMING and far < self.far - 0.15
            self.far, self.since = far, 0
        end
        if between or x and self.frame and Lift.holds(self.frame, x, y, z) then self.idle = 0
        elseif not self.coming then self.idle = self.idle + dt end
        if self.idle > Lift.STAY then self:go(false) end
    end
    local step = dt / Lift.OPEN
    local k = self.want > self.k and math.min(1, self.k + step) or self.want < self.k and math.max(0, self.k - step) or self.k
    -- (put where they are again when the cabin was made anew)
    if k == self.k and shell == self.shell and (shell == nil or #shell.objs == self.seen) then return end
    self.k, self.shell, self.seen = k, shell, shell and #shell.objs or 0
    if not shell or not self.frame then return end
    local ax, far = Shell.axes(self.frame), k * k * (3 - 2 * k) * Lift.AT.slide
    for _, ob in ipairs(shell.objs) do
        local it = ob.it
        if ob.kind == "leaf" and it.side and self.o.exists(ob.e) then
            -- (its piece follows: what looks for it, or takes it away, does it where it is)
            it.x, it.y = it.x0 + ax.uy * it.side * far, it.y0 - ax.ux * it.side * far
            self.o.place(ob.e, it.x, it.y, it.z, it.heading)
        end
    end
end

return Lift
