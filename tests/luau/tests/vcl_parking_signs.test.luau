-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The number of his places and the name of the car on it, drawn over them: which ones, when, and never too many letters.
local T = require("vise_test")
local Signs = require("vcl_parking_signs")

local function world(n)
    local w = { me = { 0, 0, 0 }, seated = false, bays = {}, cars = {}, drawn = {} }
    local spots = {}
    for i = 1, n do
        spots[i] = { n = i, x = (i - 1) * 3, y = 0, z = 0, h = 0, l = 5.2, w = 2.8 }
        w.bays[i] = { state = "yours", car = i }
        w.cars[i] = { uid = i, title = "Grotti Cheetah " .. i }
    end
    w.pk = { id = "pk", spots = spots }
    w.parking = { inside = w.pk, at = "level" }
    w.garage = { bays = function() w.asked = (w.asked or 0) + 1 return w.bays end, car = function(_, uid) return w.cars[uid] end,
        title = function(_, c) return c.title end, driving = function() return "e", w.mine end }
    w.signs = Signs.new({ parking = w.parking, garage = function() return w.garage end, where = function() return w.me[1], w.me[2], w.me[3] end,
        seated = function() return w.seated end, project = function(x) if w.behind then return nil end return 0.5 + x / 100, 0.5 end })
    w.D = { width = function() return 1920 end, height = function() return 1080 end, measure = function(t, size) return #t * size * 0.6 end,
        round_rect = function(_, _, _, _, _, c) w.plates = (w.plates or 0) + 1 w.alpha = c[4] end, text = function(t) w.drawn[#w.drawn + 1] = t end }
    w.see = function(seconds)
        for _ = 1, math.floor((seconds or 0) / 0.05) do w.signs:pick(0.05) end
        w.drawn, w.plates = {}, 0
        local spent = w.signs:draw(w.D, 0.05)
        return table.concat(w.drawn, "|"), spent
    end
    return w
end

T.test("on arrival all of his, then only the ones he is beside", function()
    local w = world(3)
    w.bays[2] = { state = "free" } w.bays[3] = { state = "other" }
    T.equal(w.see(1), "1|Grotti Cheetah 1|2|Free", "his, not the one of a neighbour")
    w.me = { 60, 0, 0 }
    T.equal(w.see(9), "", "far, and the moment is over")
    w.me = { 0, 0, 0 }
    T.equal(w.see(1), "1|Grotti Cheetah 1|2|Free")
    w.me = { -3.5, 0, 0 }
    T.equal(w.see(1), "1|Grotti Cheetah 1")
    w.parking.at = "lift" T.equal(w.see(), "") w.parking.at = "level"
    T.truthy(w.see(1) ~= "", "he comes back: they are all told again")
    w.behind = true T.equal(w.see(), "")
end)

T.test("it fades in and out, and stands at the end of the place at the height of the eyes", function()
    local w = world(1)
    w.see() T.truthy(w.alpha < 0.2, "in") w.see(2) T.truthy(math.abs(w.alpha - Signs.PLATE[4]) < 0.001)
    w.me = { 10, 0, 0 } w.see(4) T.truthy(w.alpha < 0.6, "out: " .. w.alpha)
    local k = w.signs.list[1]
    T.near(k.y, 2.2, 0.001) T.near(k.x, 0, 0.001) T.near(k.z, 2.05, 0.001)
end)

T.test("at the wheel: the free ones and the one of this car", function()
    local w = world(4)
    w.bays[3] = { state = "free" }
    w.seated, w.mine = true, 2
    w.see(8)
    T.equal(w.see(), "2|Grotti Cheetah 2|3|Free")
end)

T.test("few letters whatever he owns, the records read twice a second at most, and names cut short", function()
    local w = world(40)
    for i = 1, 40 do w.cars[i].title = "A very long name of a car indeed " .. i end
    local text, spent = w.see(1)
    T.truthy(spent <= Signs.LETTERS and w.plates <= 8 and w.plates >= 3, tostring(w.plates))
    T.truthy(not string.find(text, "indeed", 1, true) and string.find(text, "A very long name of.", 1, true), text)
    w.asked = 0
    w.see(6) T.truthy(w.asked <= 11, tostring(w.asked))
end)

T.test("let to a tenant, a villa's own level, no garage yet", function()
    local w = world(1)
    w.bays[1] = { state = "other", tenant = "x" }
    T.equal(w.see(1), "1|Let")
    w.pk.of = {} T.equal(w.see(1), "") w.pk.of = nil
    w.garage = nil T.equal(w.see(1), "")
end)
