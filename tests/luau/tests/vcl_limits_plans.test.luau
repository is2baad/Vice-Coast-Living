-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The plans of VCL Studio looked at after a start (vcl_parking_texts, vcl_villa_plan): what that holds in memory. VISE stops a script that holds
-- 16 MiB, and a start with six plans did it.
local T = require("vise_test")
local Texts = require("vcl_parking_texts")
local Plan = require("vcl_villa_plan")

-- What is really held: the least that is counted while garbage is made for the collector to go round.
local function held()
    local low = math.huge
    for _ = 1, 260 do
        for _ = 1, 40 do local t = table.create(60, 1) t[1] = 2 end
        T.wait(17)
        low = math.min(low, gcinfo())
    end
    return low
end

T.test("the check of the largest villa holds less than 1 MiB", function()
    local before = held()
    local c = Plan.checker(Plan.get("mansion"))
    while not c:step() do T.wait(17) end
    local kib = held() - before
    vise.log("SAY|held by one check: " .. kib .. " KiB, " .. c.last .. " steps of the walk")
    T.truthy(c.ok) T.truthy(c.last > 15000)
    T.truthy(kib < 1024, kib .. " KiB")
end)

-- Two readers (the parkings, the villas) over a pretend check of 5 steps.
local function readers(used)
    local now = { n = 0, most = 0, made = 0 }
    local link = { new = function(o) return { kept = o.kept, waiting = {}, tick = function() end } end }
    local plan = { decode = function(text) return { text = text } end, checker = function()
        now.n += 1 now.made += 1 now.most = math.max(now.most, now.n)
        local left = 5
        return { ok = true, list = {}, step = function() left -= 1 if left > 0 then return false end now.n -= 1 return true end }
    end }
    local function reader(texts)
        local r = Texts.new({ link = { new = function(o) local l = link.new(o) l.kept = texts return l end }, plan = plan, used = used })
        return r
    end
    return now, reader({ "a", "b", "c" }), reader({ "d", "e" })
end

T.test("one plan at a time, those of the parkings and those of the villas together", function()
    local now, a, b = readers(function() return 8000 end)
    for _ = 1, 200 do a:step(0.016) b:step(0.016) end
    T.equal(now.made, 5) T.equal(now.most, 1)
    T.equal(a:busy(), false) T.equal(b:busy(), false)
end)

T.test("the next plan waits for the memory to come down ; when it does not, it is looked at all the same", function()
    local kib = 11000
    local now, a = readers(function() return kib end)
    for _ = 1, 60 do a:step(0.016) end
    T.equal(now.made, 0)
    kib = 8000
    for _ = 1, 6 do a:step(0.016) end
    T.equal(now.made, 1)
    kib = 11000
    local s = 0
    while a:busy() and s < 100 do a:step(0.1) s += 0.1 end
    T.equal(now.made, 3) T.truthy(s < 3 * Texts.WAIT + 3, s)
end)

T.test("a check begins once the module of the plans is there, compiled in ticks of its own", function()
    local now, a = readers(function() return 8000 end)
    local there, asked = false, 0
    a.o.ready = function() asked += 1 return there end
    for _ = 1, 10 do a:step(0.016) end
    T.equal(now.made, 0) T.equal(asked, 10) T.equal(a:busy(), true)
    there = true
    for _ = 1, 60 do a:step(0.016) end
    T.equal(now.made, 3) T.equal(a:busy(), false)
end)

T.test("a reader that is dropped in the middle of a plan does not stop the other one", function()
    local now, a, b = readers(function() return 8000 end)
    for _ = 1, 3 do a:step(0.016) end
    T.equal(now.n, 1)
    local s = 0
    while b:busy() and s < 100 do b:step(0.1) s += 0.1 end
    T.equal(b:busy(), false) T.truthy(s < 2 * Texts.WAIT + 3, s)
end)

T.test("of a plan that is refused only its size and its kind stay ; of a good one all", function()
    local box = {}
    local plan = { decode = function(text) return { w = 20, d = 30, kind = "private", items = { 1, 2, 3 }, text = text } end,
        checker = function(p) return { step = function(c) c.ok, c.list = p.text ~= "bad", { { code = "wall", text = "a wall" } } return true end } end }
    local link = { new = function(o) return { kept = { a = "good", b = "bad" }, waiting = {}, tick = function() end, o = o } end, ORDERS = "x", MOST = 1, TEXT = 100 }
    local X = require("vcl_parking_texts").new({ link = link, plan = plan, get = function() return box end, set = function() end, used = function() return 0 end })
    for _ = 1, 20 do X:step(0.02) end
    local good = X.link.o.plan.decode("good")
    T.equal(#good.items, 3)
    T.equal(X.link.o.plan.check(good), true)
    local no = X.link.o.plan.decode("bad")
    T.equal(no.w, 20) T.equal(no.d, 30) T.equal(no.kind, "private") T.equal(no.items, nil)
    local said, faults = X.link.o.plan.check(no)
    T.equal(said, false) T.equal(faults[1].text, "a wall")
end)
