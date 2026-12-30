-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The parking plans of VCL Studio: read once, judged, kept before they count, and never at the cost of a place or a car.
local T = require("vise_test")
local Link = require("vcl_parking_link")

-- A plan is written here "kind:n=w x l,n=...": the real text is tested with vcl_parking_plan.
local Plan = {}
function Plan.decode(text)
    local kind, rest = string.match(text, "^(%a+):(.*)$")
    if not kind then error("not a plan") end
    local plan = { kind = kind, bays = {}, bad = nil }
    for n, w, l in string.gmatch(rest, "(%d+)=([%d%.]+)x([%d%.]+)") do table.insert(plan.bays, { n = tonumber(n), w = tonumber(w), l = tonumber(l) }) end
    plan.bad = string.match(rest, "bad(%d+)")
    plan.big = string.find(rest, "big", 1, true) ~= nil
    return plan
end
function Plan.check(plan)
    if plan.big then return false, { { code = "low", n = 1 }, { code = "too_many_objects" } } end
    if plan.bad then return false, { { code = "outside", n = tonumber(plan.bad) } } end
    return true, {}
end

local function world(over)
    local w = { store = {}, logs = {}, writes = 0, own = { pk_a = true, ["garage.1"] = true }, bays = { pk_a = {} } }
    w.list = { { id = "pk_a", name = "Ocean | View", kind = "residential", spots = { { n = 1, w = 2.6, l = 5.2 }, { n = 2, w = 2.6, l = 5.2 } } },
        { id = "pk_b", name = "Other", kind = "hotel", spots = {} }, { id = "garage.1", name = "Mine", kind = "private", spots = {} } }
    local function get(k) if w.dead then error("no storage") end return w.store[k] end
    local function set(k, v)
        if w.full == k then return false end
        w.writes += 1
        w.store[k] = v
        return true
    end
    function w.new()
        w.link = Link.new({ get = get, set = set, mode = "real", plan = Plan, list = function() return w.list end,
            bays = function(id) return w.bays[id] end, own = function(id) return w.own[id] == true, w.own_why end,
            busy = function() return w.busy end, log = function(t) table.insert(w.logs, t) end })
        return w.link
    end
    function w.send(plans, mode) w.store[Link.ORDERS] = { mode = mode or "real", plans = plans } end
    for k, v in pairs(over or {}) do w[k] = v end
    w.new()
    return w
end

T.test("a plan is not refused as not his while the garages cannot say yet: it waits, and is taken once they can", function()
    local w = world({ own = {}, own_why = "not_ready" })
    w.send({ pk_a = "residential:1=2.6x5.2,2=2.6x5.2" })
    T.equal(w.link:orders(), 1)
    T.truthy(string.find(w.store[Link.STATUS].pk_a, "^waiting"), w.store[Link.STATUS].pk_a)
    T.truthy(w.store[Link.ORDERS].plans.pk_a ~= nil, "still in the box: not lost if the game is closed now")
    w.link:tick(Link.WAIT + 1)
    T.truthy(string.find(w.store[Link.STATUS].pk_a, "^waiting"))
    w.own, w.own_why = { pk_a = true }, nil
    w.link:tick(Link.WAIT + 1)
    T.equal(w.store[Link.STATUS].pk_a, "applied|2")
    T.truthy((w.store[Link.ORDERS].plans or {}).pk_a == nil)
    -- And what is really not his is refused, as before.
    w.own, w.own_why = {}, "not_owned"
    w.send({ pk_a = "residential:1=2.6x5.2" })
    w.link:orders()
    T.equal(w.store[Link.STATUS].pk_a, "refused|not_owned|-")
end)
T.test("a plan is read once, kept, and is there after a restart", function()
    local w = world()
    w.send({ pk_a = "residential:1=2.6x5.2,2=2.6x5.2,3=3x6" })
    T.equal(w.link:orders(), 1)
    T.equal(w.store[Link.STATUS].pk_a, "applied|3")
    T.equal(w.store[Link.ORDERS].plans, nil)
    T.equal(w.link:orders(), 0)
    T.equal(#w.link:layout("pk_a").bays, 3)
    T.equal(#w.new():layout("pk_a").bays, 3)
    T.equal(w.link:layout("pk_b"), nil)
end)

T.test("a place that is owned or holds a car never goes, nor gets smaller", function()
    local w = world()
    w.bays.pk_a = { [1] = { owner = "remote.1", state = "free" }, [2] = { state = "sale" } }
    local function said(text) w.send({ pk_a = text }) w.link:orders() return w.store[Link.STATUS].pk_a end
    T.equal(said("residential:2=2.6x5.2"), "refused|fewer|1")
    T.equal(said("residential:1=2.4x4.8"), "refused|fewer|1")
    T.equal(w.store[Link.KEPT], nil)
    T.equal(said("residential:1=2.6x5.2"), "applied|1")          -- number 2 was nobody's
    w.bays.pk_a = { [2] = { car = 7, state = "yours" } }
    T.equal(said("residential:1=2.6x5.2"), "refused|fewer|2")
end)

T.test("what is refused says why", function()
    local w = world()
    w.send({ pk_a = "nonsense", pk_b = "hotel:1=2.6x5.2", pk_c = "hotel:1=2.6x5.2", ["../x"] = "hotel:1=2.6x5.2", ["garage.1"] = "hotel:1=2.6x5.2" })
    w.link:orders()
    local s = w.store[Link.STATUS]
    T.equal(s.pk_a, "refused|unreadable|-")
    T.equal(s.pk_b, "refused|not_owned|-")
    T.equal(s.pk_c, "refused|unknown|-")
    T.equal(s["../x"], "refused|bad_target|-")
    T.equal(s["garage.1"], "refused|kind|-")
    w.send({ pk_a = "residential:1=2.6x5.2,bad4", ["garage.1"] = "private:big" })
    w.link:orders()
    T.equal(w.store[Link.STATUS].pk_a, "refused|plan|4")
    T.equal(w.store[Link.STATUS]["garage.1"], "refused|too_big|-")
    w.send({ pk_a = "residential:" .. string.rep("1", 5000) })
    w.link:orders()
    T.equal(w.store[Link.STATUS].pk_a, "refused|unreadable|-")
end)

T.test("nothing is applied when it cannot be kept", function()
    local w = world({ full = Link.KEPT })
    w.send({ pk_a = "residential:1=2.6x5.2" })
    w.link:orders()
    T.equal(w.store[Link.STATUS].pk_a, "refused|kept|-")
    T.equal(w.link:layout("pk_a"), nil)
end)

T.test("a plan for the other mode is left for it", function()
    local w = world()
    w.send({ pk_a = "residential:1=2.6x5.2" }, "trial")
    T.equal(w.link:orders(), 0)
    T.equal(w.store[Link.ORDERS].plans.pk_a, "residential:1=2.6x5.2")
    T.equal(w.link:layout("pk_a"), nil)
end)

T.test("a plan that must wait is not lost, even through a restart", function()
    local w = world({ busy = "standing" })
    w.send({ pk_a = "residential:1=2.6x5.2" })
    w.link:orders()
    T.equal(w.store[Link.STATUS].pk_a, "waiting|standing")
    T.equal(w.store[Link.ORDERS].plans.pk_a, "residential:1=2.6x5.2")
    w.new()
    T.equal(w.link:orders(), 1)
    w.link:tick(6)
    T.equal(w.link:layout("pk_a"), nil)
    w.busy = nil
    w.link:tick(6)
    T.equal(w.store[Link.STATUS].pk_a, "applied|1")
    T.equal(w.store[Link.ORDERS].plans, nil)
    local n = w.writes
    w.link:tick(6) w.link:tick(6)
    T.equal(w.writes, n)
end)

T.test("a kept text that went bad leaves the ready-made parking, and stays", function()
    local w = world()
    w.store[Link.KEPT] = { pk_a = "damaged", pk_b = 12 }
    w.new()
    T.equal(w.link:layout("pk_a"), nil)
    T.equal(w.link:layout("pk_a"), nil)
    T.equal(#w.logs, 1)
    T.equal(w.store[Link.KEPT].pk_a, "damaged")
    w.dead = true
    T.equal(w.new():layout("pk_a"), nil)
end)

T.test("the Studio is told of the parkings, only when something changed", function()
    local w = world()
    T.truthy(w.link:report())
    T.equal(w.store[Link.KEY].parkings.pk_a, "1|2|residential|Ocean  View")
    T.equal(w.store[Link.KEY].parkings.pk_b, "0|0|hotel|Other")
    T.equal(w.link:report(), false)
    w.own.pk_b = true
    T.truthy(w.link:report())
    w.link.o.home = function(id) return id == "pk_b" and "Bayside Home" or nil end        -- (the home names it, when there is one)
    T.truthy(w.link:report())
    T.equal(w.store[Link.KEY].parkings.pk_b, "1|0|hotel|Bayside Home")
    T.equal(w.store[Link.KEY].parkings.pk_a, "1|2|residential|Ocean  View")
end)

T.test("the private garage under a house takes a private plan ; a residential parking does not", function()
    local w = world()
    w.list[1].kind = "private"
    w.send({ pk_a = "private:1=2.6x5.2,2=2.6x5.2" })
    T.equal(w.link:orders(), 1)
    T.equal(w.store[Link.STATUS].pk_a, "applied|2")
end)
