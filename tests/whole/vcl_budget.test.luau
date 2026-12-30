-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- What the whole script holds and what it throws away. VISE gives it 16 MiB, pages of the allocator included, and stops everything for
-- a full collection when 14 are used: that must not happen in ordinary play. The game is made up (vcl_pretend), the rest is real:
-- an owner of seven furnished homes, their garages and six cars.
local T = require("vise_test")

-- KiB, and KiB a second. Measured with this very test (it prints its figures): 7060 to 8030 held, 170 to 360 made. Before the work of
-- 29 Dec 2026 on it: 8310 to 8620 held in the street, 1350 made. Past HELD the collector no longer finishes its round in time.
local HELD = 8500
local MADE = 500

-- What one tick may do at most when a page opens or a place is come near. A module is compiled in the tick that asks for it, and that stops
-- the picture: one a tick (vcl_memory.ready). A plate read or written too: one a tick (vcl_garage). CALLS: natives ; measured: 619 at most,
-- before 29 Dec 2026: 6 modules, 4 plates, 1033 calls.
local LOADS, PLATES, CALLS = 1, 1, 1200
-- As VISE counts it: whole pages of the allocator, right after a full collection. It stops the script at 16384. START: a save loaded, nothing
-- open ; WORST: anywhere, plans of the Studio being looked at. (Before the work of 29 Dec 2026 on it, in this very test: 11776, and more than 13312.)
local START, WORST = 10240, 13312
local STEPS = 60000              -- what the tick of the script may take of the 120,000 (the app being drawn: between 40,000 and 60,000)

local said, done = nil, nil
vise.events.on("pretend.said", function(p) said = p end)
vise.events.on("pretend.done", function(p) done = p end)
local function ask(t)
    said = nil
    vise.events.emit("pretend", t)
    for _ = 1, 100 do if said then break end T.wait(20) end
    return said and said.ok, said and said.said
end
local function must(t)
    local why = nil
    for _ = 1, 60 do                    -- a purchase waits for the one before, a garage for its home
        local ok, got = ask(t)
        if ok then return got end
        why = got
        T.wait(1000)
    end
    error(t.cmd .. " " .. tostring(t.id or t.place) .. ": " .. tostring(why))
end
local function measure(name, seconds)
    done = nil
    vise.events.emit("pretend", { cmd = "measure", seconds = seconds })
    for _ = 1, seconds * 3 do if done then break end T.wait(1000) end
    vise.log(string.format("BUDGET|%s|held=%d KiB|made=%d KiB/s|slow readings=%.2f/s", name, done.low, done.kib, done.slow))
    return done
end
local HOMES = { "suburban", "starter", "family", "havana", "loft", "tower", "villa" }
local STREET = { cmd = "at", x = -1022.57, y = 1112.35, z = 5.9, street = 4.87, walk = 12 }
local held = {}

T.test("the memory of the script after the start, for an owner of seven homes, their garages and six cars", function()
    T.wait(5000)
    for i, id in HOMES do
        must({ cmd = "buy", id = id })
        for _ = 1, 60 do if select(2, ask({ cmd = "furnished" })) == i then break end T.wait(1000) end
        T.equal(select(2, ask({ cmd = "furnished" })), i, id .. " has its furniture")
    end
    for _, at in { "m1212_2978", "m1040_1112", "m7173_447" } do must({ cmd = "garage", place = "pk_at_" .. at }) end
    for i, at in { "m1212_2978", "m1212_2978", "m1040_1112", "m1040_1112", "m7173_447", "m7173_447" } do
        must({ cmd = "car", place = "pk_at_" .. at, n = i % 2 + 1 })
    end
    vise.events.emit("pretend", { cmd = "at", x = 3000, y = 3000, z = 3, street = 2, walk = 30 })
    T.wait(90000)                       -- what was only loaded for the purchases is let go
    held = measure("far street", 60)
    T.truthy(held.low < HELD, held.low .. " KiB are held")
    T.truthy(held.kib < MADE, held.kib .. " KiB a second are made")
end)

T.test("sixty seconds in the street by a home of his, in the home, in its parking: what is held and what is thrown away", function()
    local function scene(name)
        local d = measure(name, 60)
        T.truthy(d.low < HELD, name .. ": " .. d.low .. " KiB are held")
        T.truthy(d.kib < MADE, name .. ": " .. d.kib .. " KiB a second are made")
        T.truthy(d.slow < 0.1, name .. ": nothing is read in the memory of the game while nothing happens")
    end
    vise.events.emit("pretend", STREET)
    T.wait(15000)
    scene("street")
    vise.events.emit("pretend", { cmd = "at", x = -1038.81, y = 1112.0, z = 5.9, street = 4.87 })
    T.wait(1000)
    T.equal(must({ cmd = "bring", id = "remote.3" }), true)
    T.wait(4000)
    vise.events.emit("pretend", { cmd = "pace", walk = 1.2 })
    T.wait(20000)
    local where = must({ cmd = "where" })
    T.equal(where.home, "remote.3")
    scene("home")
    vise.events.emit("pretend", { cmd = "at", x = -1212, y = 2965, z = 13.3, street = 12.27, walk = 8 })
    T.wait(25000)
    must({ cmd = "park", id = "pk_at_m1212_2978" })
    T.wait(15000)
    where = must({ cmd = "where" })
    T.equal(where.parking, "pk_at_m1212_2978")
    T.truthy(where.cars >= 2, "his cars are on their places")
    scene("parking")
end)

T.test("no tick does the work of several: a villa come near, the menu, the app, a home, a parking with his cars, its lift", function()
    must({ cmd = "take", id = "villa.suburban" })
    vise.events.emit("pretend", { cmd = "at", x = 3000, y = 3000, z = 3, street = 2, walk = 30 })
    T.wait(75000)                       -- the pages used until now are let go: they are compiled again
    must({ cmd = "worst" })
    must({ cmd = "burn", steps = 120000 - STEPS })
    local bad = {}
    local function scene(name, rest)
        local w = must({ cmd = "worst" })
        vise.log(string.format("WORST|%s|modules=%d|plates=%d|calls=%d|%s", name, w.loads, w.plates, w.calls, w.names))
        if w.loads > LOADS or w.plates > PLATES or w.calls > CALLS then bad[#bad + 1] = name end
        if rest then T.wait(75000) must({ cmd = "worst" }) end
        return w
    end
    vise.events.emit("pretend", { cmd = "at", x = -2905, y = -2284, z = 3.4, street = 2.04 })
    T.wait(20000)
    T.truthy(scene("villa", true).loads > 0, "its plan was compiled")
    must({ cmd = "menu" }) T.wait(3000)
    T.truthy(scene("menu").loads > 0, "its pages were compiled")
    ask({ cmd = "shut" }) T.wait(75000) must({ cmd = "worst" })
    must({ cmd = "app" }) T.wait(5000)
    T.truthy(scene("app").loads > 0, "its pages were compiled")
    ask({ cmd = "shut" }) T.wait(75000) must({ cmd = "worst" })
    vise.events.emit("pretend", { cmd = "at", x = -1038.81, y = 1112.0, z = 5.9, street = 4.87 })
    T.wait(15000)
    T.equal(must({ cmd = "bring", id = "remote.3" }), true)
    T.wait(15000)
    T.truthy(scene("home").loads > 0, "its furniture was looked up")
    vise.events.emit("vcl.menu", { page = "interiors" })
    T.wait(5000)
    T.truthy(scene("furnishing").loads > 0, "its pages were compiled")
    ask({ cmd = "shut" })
    vise.events.emit("pretend", STREET)
    T.wait(75000) must({ cmd = "worst" })
    must({ cmd = "park", id = "pk_at_m1040_1112" })
    T.wait(25000)
    T.truthy(scene("parking", true).plates > 0, "his cars were made")
    must({ cmd = "ride", to = "lobby" })
    T.wait(20000)
    T.truthy(scene("lift").loads > 0, "the plan of the lobby was compiled")
    T.equal(table.concat(bad, ", "), "")
end)

-- KiB, as VISE counts them
local function pages(name)
    local before = must({ cmd = "pages" })
    T.wait(100)
    local n = must({ cmd = "pages" })
    T.wait(100)
    n = math.min(n, (must({ cmd = "pages" })))              -- (now and then the first table was still there: 4 MiB too many)
    vise.log(string.format("BUDGET|%s|pages=%d KiB|before the collection=%d", name, n, before))
    T.wait(100)
    return n
end

T.test("a save of seven homes, their garages and six cars loaded again: what VISE counts, with nothing open", function()
    vise.events.emit("pretend", { cmd = "at", x = 3000, y = 3000, z = 3, street = 2, walk = 30 })
    T.wait(3000)
    T.reload("vcl")
    vise.events.emit("pretend", { cmd = "at", x = 3000, y = 3000, z = 3, street = 2, walk = 30 })
    for _, wait in { 3, 25, 60 } do
        T.wait(wait * 1000)
        local n = pages("loaded, + " .. wait .. " s")
        T.truthy(n < START, n .. " KiB")
    end
    T.equal(select(2, ask({ cmd = "furnished" })), #HOMES, "his homes are there")
end)

T.test("the worst moment: plans of the Studio being looked at one after the other, and the menu, the app, his furniture, his cars, a home", function()
    for _, id in { "villa.mansion", "villa.coastal" } do must({ cmd = "take", id = id }) end
    for k = 1, 5 do for i = 1, 6 do must({ cmd = "plan", k = k, i = i }) end end
    T.truthy(must({ cmd = "plans" }) > 8, "plans of the Studio are waiting")
    T.reload("vcl")
    vise.events.emit("pretend", { cmd = "ask_plans" })
    local function scene(name, seconds)
        T.wait(seconds * 1000)
        local n = pages(name)
        T.truthy(n < WORST, name .. ": " .. n .. " KiB")
    end
    vise.events.emit("pretend", { cmd = "at", x = 3000, y = 3000, z = 3, street = 2, walk = 30 })
    must({ cmd = "menu" })
    scene("plans and menu", 30)
    scene("plans and menu, later", 45)
    ask({ cmd = "shut" }) must({ cmd = "app" })
    scene("plans and app", 8)
    ask({ cmd = "shut" }) vise.events.emit("vcl.menu", { page = "interiors" })
    scene("plans and furniture", 8)
    ask({ cmd = "shut" }) vise.events.emit("pretend", STREET)
    scene("plans and street", 12)
    must({ cmd = "park", id = "pk_at_m1040_1112" })
    scene("plans and parking", 12)
    vise.events.emit("pretend", { cmd = "at", x = -1038.81, y = 1112.0, z = 5.9, street = 4.87 })
    T.wait(2000)
    must({ cmd = "bring", id = "remote.3" })
    must({ cmd = "app" })
    scene("plans, home and app", 12)
    ask({ cmd = "shut" })
end)
