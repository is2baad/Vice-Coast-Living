-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL private lift: the lift of a building that opens inside one home, at the place its owner chose in VCL Studio. Every other
-- home is reached by the lobby of its floor (vcl_lobby).
--
-- Its place is a short text, in the plan of a home (the optional field `lift`) and in the save: the wall, then the middle of the
-- doorway along it, as a window is written (vcl_windows): "b-2.00". VCL Studio has the same rules (js/private-lift.js).
-- The save keeps it with the property (Core:set_data, key "lift"), and it goes with the property on resale:
--   "w;b-2.00"     wanted: the plan was brought into the game, nothing is paid
--   "p17;b-2.00"   being paid, with that ticket (vcl_pay): settled at the next load when the game stopped in between
--   "o;b-2.00"     his: moving it to another place of the same home is free
-- Common subset of Luau and Lua 5.1. No game call.

local Shell = require("vcl_shell")
local Remote = require("vcl_remote")
local G = require("vcl_geometry")

local Own = {}
Own.__index = Own

-- What it costs, on purpose out of reach. Provisional. Only here: VCL Studio shows it (a test compares), nothing sets it.
Own.PRICE = 1500000
Own.KEY = "lift"
Own.HALF = 1.15             -- metres: half of what its doorway takes of the wall
Own.CLEAR = 1.2             -- metres kept free in front of the wall
Own.END = 0.10              -- from the end of the wall
Own.BESIDE = 0.30           -- from a window
Own.LOW, Own.HIGH = 0.10, 2.35      -- what lies lower (a rug) or hangs higher is not in the way
-- The doors of a lift of the game, shut, with their frame, in one object: its leaves are 0.15 m behind its origin, and stand just
-- before the wall. The one whose frame is closed on its sides first. NOT seen in game yet: without it there is only the line of the key.
Own.DOORS = { "mint_elevator_door_dated_02a", "mint_elevator_door_functional_02a", "mint_elevator_door_modern_02a" }
Own.OUT = 0.155             -- metres from the wall to that origin
Own.STAND = 1.0             -- metres from the wall: where he finds himself
Own.REACH = { aside = 1.0, out = 1.5, off = math.rad(70) }      -- where the key works
Own.SAY = {
    ["end"] = "The Private Lift is too close to a corner of the room.", door = "The Private Lift is too close to the front door.",
    window = "A window is in the way of the Private Lift.", partition = "A partition is in the way of the Private Lift.",
    furniture = "Furniture is in the way of the Private Lift.", no_lift = "This building has no lift to bring into the home.",
    unreadable = "The place of the Private Lift cannot be read.", ground = "A house on its own ground has no lift.",
}

-- The place -------------------------------------------------------------------------------------------------------------
function Own.parse(text)
    if type(text) ~= "string" then return nil end
    local wall, at = string.match(text, "^([frbl])(%-?%d%d?%.%d%d)$")
    return wall and { wall = wall, at = tonumber(at) + 0 } or nil
end
function Own.text(p)
    local at = math.floor(p.at * 100 + 0.5) / 100
    return p.wall .. string.format("%.2f", at == 0 and 0 or at)
end

-- Furniture (vcl_interiors: { model, x, y, z, h }, world) as Own.problem wants it. def(model) -> { bb_min, bb_max } or nil.
function Own.boxes(items, def, frame)
    local out = {}
    for _, it in ipairs(items or {}) do
        local d = def(it.model)
        if d and d.bb_min and d.bb_max then
            local x, y, z, h = G.to_local(frame, it.x, it.y, it.z, it.h or 0)
            local b, points = G.footprint(d.bb_min, d.bb_max, x, y, z, h), {}
            local c, s = math.cos(h), math.sin(h)
            for i, k in ipairs({ { 1, 1 }, { -1, 1 }, { -1, -1 }, { 1, -1 } }) do
                local a, t = k[1] * b.hx, k[2] * b.hy
                points[i] = { b.x + a * c - t * s, b.y + a * s + t * c }
            end
            out[#out + 1] = { points = points, low = b.zmin, high = b.zmax }
        end
    end
    return out
end

-- Its doorway in the world: the middle of it at the foot of the wall, looking INTO the wall ; frame: that of the room.
function Own.frame(frame, w, d, p)
    local x, y, yaw = p.at, 0, math.pi
    if p.wall == "b" then y, yaw = d, 0 elseif p.wall == "l" then x, y, yaw = -w / 2, p.at, math.pi / 2 elseif p.wall == "r" then x, y, yaw = w / 2, p.at, -math.pi / 2 end
    local wx, wy, wz = Shell.world(Shell.axes(frame), x, y, 0)
    return { x = wx, y = wy, z = wz, heading = (frame.heading + yaw + math.pi) % (2 * math.pi) - math.pi }
end
-- Where he finds himself, his back to it.
function Own.stand(f)
    local x, y, z = Shell.world(Shell.axes(f), 0, -Own.STAND, Shell.STAND)
    return x, y, z, f.heading + math.pi
end
function Own.button(f) return Shell.world(Shell.axes(f), 0, -0.2, 1.1) end
-- What is drawn of it: one object, that only dresses the room. nil: this game knows none.
function Own.piece(f, valid)
    for _, model in ipairs(Own.DOORS) do
        local ok, yes = true, true
        if valid then ok, yes = pcall(valid, model) end
        if ok and yes == true then
            local x, y, z = Shell.world(Shell.axes(f), 0, -Own.OUT, 0)
            return { model = model, x = x, y = y, z = z, heading = f.heading, kind = "door", lift = 0.1 }
        end
    end
    return nil
end

-- Whose it is, and the bill ------------------------------------------------------------------------------------------------
-- o: core ; pay() -> vcl_pay or nil ; home(id) -> the record of vcl_remote or nil ; walls(id), boxes(id) (as Own.problem) ;
--    full(id) -> what to say when the home holds nothing more (vcl_home_full), or nil ; lift(id) -> true when its building has a lift ; changed(id) ; log(text)
function Own.new(o) return setmetatable({ o = o, log = o.log or function() end, gen = nil, places = {} }, Own) end

function Own:_read(id)
    local text = self.o.core:get_data(id, Own.KEY)
    if type(text) ~= "string" then return nil end
    local state, ticket, place = string.match(text, "^([wpo])(%d*);(.+)$")
    local p = Own.parse(place)
    if not p then return nil end
    return state, p, tonumber(ticket), text
end
-- (journal: what belongs to a payment may use the last bytes of the save)
function Own:_write(id, text)
    local ok, code = self.o.core:set_data(id, Own.KEY, text, true)
    return ok == true and self.o.core.dirty ~= true, code
end
-- Did he buy one here, or was the home sold with one? Then its place changes for nothing.
function Own:has(id)
    local h = self.o.home(id)
    return self:_read(id) == "o" or h ~= nil and Remote.private_lift(h)
end
-- The place in the plan of this home, his or only wanted, for VCL Studio ; and whether it is wanted only.
function Own:shown(id)
    local state, p = self:_read(id)
    if not state then return nil, false end
    return Own.text(p), state ~= "o"
end
-- What to tell before this home is sold: why it cannot be now (Core asks, as for the garages) ; what goes with it.
function Own:keeps(id)
    return self:_read(id) == "p" and "The bill of its Private Lift is not settled. Answer it first, in Maintenance." or nil
end
function Own:stays(id) return self:_read(id) ~= nil and self:_read(id) ~= "w" and "You paid for a Private Lift in this home. It cannot move with it." or nil end
function Own:goes_with(id) return self:_read(id) == "o" and "Its Private Lift goes with the home, and is not paid back." or nil end
-- Where the lift opens in this home: { wall, at }, or nil: by the lobby. One that no longer fits the room (another size, a window put
-- there) waits, still his, until it fits or is given another place.
function Own:place(id)
    local h, text = self.o.home(id), self.o.core:get_data(id, Own.KEY)
    if not h or type(text) ~= "string" or string.sub(text, 1, 1) ~= "o" or h.place then return nil end
    local windows, k = h.finish and h.finish.windows or "", self.places[id]
    if not (k and k.text == text and k.w == h.w and k.d == h.d and k.windows == windows) then
        local p = Own.parse(string.sub(text, 3))
        k = { text = text, w = h.w, d = h.d, windows = windows, p = p and not Own.problem(p, h.w, h.d, windows) and p or nil }
        self.places[id] = k
        if not k.p then self.log("VCL|LIFT|WAITS|" .. id .. "|" .. text) end
    end
    return k.p
end
function Own:frame_of(id)
    local p, h = self:place(id), self.o.home(id)
    return p and Own.frame(Remote.shell_frame(h), h.w, h.d, p) or nil
end
-- Once after each load: a payment the game stopped in the middle of. The bill itself is settled by vcl_pay, or by him.
function Own:tick()
    local c, pay = self.o.core, self.o.pay()
    if not c.ready or self.gen == c.gen or not pay or pay.gen ~= c.gen or pay:to_verify() then return end
    self.gen, self.places = c.gen, {}
    for _, id in ipairs(c:owned()) do
        local state, p, ticket = self:_read(id)
        if state == "p" then
            local taken = ticket ~= nil and pay:was_taken(ticket)
            self:_write(id, (taken and "o;" or "w;") .. Own.text(p))
            self.log("VCL|LIFT|SETTLED|" .. id .. "|taken=" .. tostring(taken))
            if taken and self.o.changed then self.o.changed(id) end
        end
    end
end

-- Seldom asked for: in vcl_private_lift_more, loaded when they are asked for.
require("vcl_memory").parts(Own, "vcl_private_lift_more", { "problem", "before", "price", "_problem", "plan", "buy" })

return Own
