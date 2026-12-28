-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The rooms behind the doors leave nothing in the world when they go: not when a call of the game fails half way, not when a
-- lamp cannot be moved, and they never take away what is not theirs.
local T = require("vise_test")
local Remote = require("vcl_remote")
local Runtime = require("vcl_remote_runtime")
local Claims = require("vcl_claims")
local Finish = require("vcl_finishes")

local SPOT = { x = 100, y = 200, z = 10, heading = 0.7, ground = true }
local function world()
    local w = { objects = {}, next = 1, clock = 0, me = { x = SPOT.x, y = SPOT.y, z = SPOT.z, h = 0.7 }, logs = {}, fail = {} }
    local function near(model, x, y, z, r)
        local out = {}
        for e, ob in pairs(w.objects) do
            local d = math.sqrt((ob.x - x) ^ 2 + (ob.y - y) ^ 2 + (ob.z - z) ^ 2)
            if ob.model == model and d <= r then out[#out + 1] = { e = e, d = d } end
        end
        table.sort(out, function(a, b) return a.d < b.d end)
        return out
    end
    w.props = {
        valid = function() return true end,
        -- The game stands a model higher than asked when its origin is not at its foot.
        request = function(model, x, y, z) w.objects[w.next] = { model = model, x = x, y = y, z = z + (Finish.lift(model) or 0) } w.next = w.next + 1 return true end,
        find = function(model, x, y, z, r) local n = near(model, x, y, z, r)[1] return n and n.e end,
        same = function(model, x, y, z, r) local out = {} for i, n in ipairs(near(model, x, y, z, r)) do out[i] = n.e end return out end,
        place = function(e, x, y, z)
            if w.fail.place and w.fail.place(e) then error("the game refused place") end
            local ob = w.objects[e] ob.x, ob.y, ob.z = x, y, z
        end,
        freeze = function() end,
        glow = function() end,
        exists = function(e) return w.objects[e] ~= nil end,
        where = function(e) local ob = w.objects[e] if ob then return ob.x, ob.y, ob.z end end,
        delete = function(e)
            if w.fail.delete and w.fail.delete(e) then error("the game refused delete") end
            w.objects[e] = nil
        end,
        light = function() end,
        ray = function() return nil end,
    }
    w.travel = { where = function() return w.me.x, w.me.y, w.me.z, w.me.h end, move = function() end, hold = function() end,
        collide = function() end, settled = function() return true end }
    return w
end
local function setup(finish)
    local w, s = world(), { walls = {}, version = 0 }
    s.h = Remote.create({}, SPOT, { w = 8, d = 6, name = "Bay loft", finish = finish })
    s.rows = { { id = Remote.id(s.h), home = s.h, name = s.h.name, may = true, verb = "Enter" } }
    s.claims = Claims.new()
    s.rt = Runtime.new({ travel = w.travel, props = w.props, homes = function() return s.rows end, claims = s.claims,
        walls = function() return s.walls, s.version end, log = function(t) w.logs[#w.logs + 1] = t end })
    s.w = w
    function s.run(seconds)
        for k = 1, math.floor(seconds / 0.05 + 0.5) do
            if k % 10 == 0 then T.wait(1) end
            w.clock = w.clock + 0.05
            s.rt:step(0.05)
        end
    end
    function s.count(model)
        local n = 0
        for _, ob in pairs(w.objects) do if not model or ob.model == model then n = n + 1 end end
        return n
    end
    return s
end

T.test("a room walked to and from thirty times leaves no object and no claim", function()
    local s = setup({ light = "warm" })
    for _ = 1, 30 do
        s.w.me.x = SPOT.x
        s.run(5)
        s.w.me.x = 5000
        s.run(1)
    end
    s.run(3)
    T.equal(s.count(), 0)
    T.equal(next(s.claims.held), nil)
    s.run(Runtime.LATE + 2)
    T.equal(next(s.claims.spots), nil)
    T.equal(#s.rt.late, 0)
end)

T.test("one piece the game refuses to take away: the others go all the same, and it goes when the game lets it", function()
    local s = setup()
    s.run(12)
    T.truthy(s.count() > 10)
    local stuck = next(s.w.objects)
    s.w.fail.delete = function(e) return e == stuck end
    s.rt:release()
    T.equal(s.count(), 1, "only the one the game keeps")
    s.w.me.x = 5000
    s.run(3)
    s.w.fail.delete = nil
    s.run(3)
    T.equal(s.count(), 0)
end)

T.test("a lamp the game does not let us move, while the partitions change: it still goes with the room", function()
    local s = setup({ light = "warm" })
    s.run(12)
    local before = s.count()
    s.rt.inside, s.rt.look = s.rows[1].id, 0
    local lamps = {}
    for _, ob in ipairs(s.rt.shells[s.rows[1].id].objs) do if ob.kind == "lamp" then lamps[ob.e] = true end end
    T.truthy(next(lamps) ~= nil, "there are lamps")
    s.w.fail.place = function(e) return lamps[e] == true end
    s.walls, s.version = { { x1 = -4, y1 = 3, x2 = 4, y2 = 3, z = -1, style = "h", openings = {} } }, 1
    local h, rt = s.h, s.rt
    for _ = 1, 60 do rt.clock = rt.clock + 0.05 pcall(rt._rehang, rt, s.rows[1].id, h) end
    s.w.fail.place = nil
    T.truthy(s.count() >= before - 4)
    s.rt.inside = nil
    s.rt:release()
    T.equal(s.count(), 0)
end)

T.test("a handle the game gave to a piece of another part of VCL is not deleted with the room", function()
    local s = setup()
    s.run(12)
    local ob = s.rt.shells[s.rows[1].id].objs[1]
    s.claims.held[ob.e] = "the furniture"
    s.rt:release()
    T.equal(s.count(), 1)
    T.equal(s.claims.held[ob.e], "the furniture")
end)
