-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- A home for rent whose save is full or refused.
local T = require("vise_test")
local W = require("vcl_life_world")
local A = W.A
T.test("people who cannot be kept while the owner stands inside are asked for every five seconds, not at every frame", function()
    local w = W.world({ visitors = true })
    w.buy(A)
    T.truthy(w.offer(A))
    w.run(2, 1)
    local store = w.life.store
    local flush, enc = store.flush, 0
    w.rentals.inside = function() return true end
    store.flush = function(self) enc += 1 self.wait = 60 return false, "too_large" end
    w.rentals.homes[A].left = 0
    for i = 1, 300 do w.run(1/60, 1/60) if i % 60 == 0 then T.wait(0.05) end end
    T.truthy(enc < 30, "flushes " .. enc)
end)

T.test("the same with the real store, whose writes VISE refuses", function()
    local w = W.world({ visitors = true })
    w.buy(A)
    T.truthy(w.offer(A))
    w.run(2, 1)
    local n = 0
    for _, s in ipairs(w.life.store.slots) do s.save = function() n += 1 return false end end
    w.rentals.inside = function() return true end
    w.rentals.homes[A].left = 0
    for i = 1, 300 do w.run(1/60, 1/60) if i % 60 == 0 then T.wait(0.05) end end
    T.truthy(n < 30, "save calls " .. n)
end)
