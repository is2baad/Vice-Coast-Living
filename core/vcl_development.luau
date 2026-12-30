-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL Development: the property developer's side. What the homes are worth, works ordered in them, buildings held.
--
-- WHAT IS REAL, read from the modules that own it and never computed again here:
--   price, paid, resale     vcl_core (the resale is the only money a sale gives)
--   rent, tenant            vcl_rentals (the rent of a home is a share of the price PAID: works do not change it)
--   price of a larger room  vcl_remote (Remote.price)
-- WHAT IS AN ESTIMATE, for the player to compare homes (no money ever moves because of it): the value of the
-- furniture, the standing score, the market value, the vacancy, the yearly charges and so the net yield.
-- WHAT MOVES MONEY: ordering works (one debit) and cancelling them (one credit), and nothing else.
--
-- Time is play time, as for the rents. One rent period (Rentals.PERIOD) is one month of 30 days; twelve make a year.
--
-- MONEY SAFETY: the same journal as vcl_rentals and vcl_incidents, one short text kept with the home (Core data key
-- "works"): the intent is SAVED with the balance read just before, then the bank is asked, then the answer is
-- written. An interrupted payment is never asked again by itself: the balance settles it, or the player does. When
-- the save fails after the bank has paid, the money is given back.
--
-- The first part of this file (D.project .. D.decode) is older: buying a raw volume and dividing it, sums and
-- simulation only. It reads no bank, writes no save and is not wired.
-- Logic only, no game call, no os library. Money is whole dollars. Common subset of Luau and Lua 5.1.

local More = require("vcl_memory").spare("vcl_development_more")        -- (seldom asked for: loaded when used)
local Core = require("vcl_core")
local Rentals = require("vcl_rentals")
local Remote = require("vcl_remote")
local Finish = require("vcl_finishes")
local Windows = require("vcl_windows")
local Architect = require("vcl_architect")
local InnerDoors = require("vcl_inner_doors")
local Lighting = require("vcl_lighting")

local D = {}

D.FORMAT = 1
-- The model, in one place. What another module already decides is read there.
D.RATES = {
    price = Remote.RATE,    -- $ per m2: what a finished, empty home sells for (the game's own rate)
    shell = 0.45,       -- a raw volume costs this share of the finished price per m2
    build = 1400,       -- $ per m2 to build the walls, floor and ceiling of a home
    common = 0.08,      -- share of the floor lost to corridors and walls when it is divided
    fit = { none = 0, basic = 450, standard = 900, luxury = 1900 },             -- $ per m2 of fit-out
    lift = { none = 0, basic = 0.04, standard = 0.10, luxury = 0.22 },          -- what the fit-out adds to the value
    rent = Rentals.RATE,    -- rent of one period, as a share of the value
    upkeep = 0.15,      -- share of the rent that goes to upkeep
    vacancy = 0.10,     -- share of the periods a home stands empty
    resale = Core.RESALE,   -- what a quick sale gives back
    small = 12, large = 600,                                                    -- m2 of one home
}
D.MAX_UNITS = 24
D.FITS = { "none", "basic", "standard", "luxury" }

local function whole(v) return type(v) == "number" and v == v and v % 1 == 0 and v >= 0 and v < 2 ^ 52 end
local function num(v) return type(v) == "number" and v == v and v > -1e9 and v < 1e9 end
local function dollars(v) return math.floor(v + 0.5) end

-- ESTIMATES ------------------------------------------------------------------------------------------------
-- Every number of the estimates and of the works.

D.LINE = 34                 -- characters of a line on the phone
D.MONTH = 30                -- days in one rent period
D.YEAR = 12                 -- rent periods in a year
D.DAY = Rentals.PERIOD / D.MONTH        -- seconds of play in a day (40)
D.LEVELS = { { from = 0, name = "Basic" }, { from = 20, name = "Simple" }, { from = 40, name = "Comfortable" },
    { from = 60, name = "Upscale" }, { from = 80, name = "Luxury" } }

-- The standing, out of 100. An id this table does not know (added later to vcl_finishes) gets `other`.
D.SCORE = {
    walls = { white = 5, sage = 5, blue = 5, white_stone = 8, white_oak = 8, white_granite = 9, stone = 10, other = 5 },
    floor = { concrete = 4, oak = 9, travertine = 10, granite = 10, marble = 12, other = 7 },
    ceiling = { white = 3, dark = 3, other = 3 },
    light = { luxury = 10, warm = 8, neutral = 8, modern = 8, miami = 8, cozy = 7, evening = 6, minimal = 5, off = 2, other = 6 },
    partitions = 5,         -- all the partitions finished; 3 without any partition
    windows = 15, glazing = 0.15,           -- full marks at this many metres of opening per m2 of floor
    pieces = 15, density = 0.5,             -- full marks at this many pieces of furniture per m2
    essential = 2,          -- each: somewhere to sleep, to sit, to eat, to cook, to wash
    rooms = { 2, 5, 8, 10 }, tight = 5,     -- by number of rooms; 3 less when they are under `tight` m2 on average
    doors = 8, openings = 2,                -- share of the inner openings that have a door
    unknown = { materials = 12, light = 5, windows = 7 },   -- a home whose materials VCL does not know (not one of ours)
}
D.LIFT = D.RATES.lift.luxury            -- what a perfect standing adds to the value
D.USED = 0.5                -- what furniture is worth when it is sold with the home
D.USED_MOST = 0.25          -- and never more than this share of the shell
D.VACANCY = { low = 0.04, high = 0.16, most = 0.5 }     -- standing 100 .. standing 0; the middle is RATES.vacancy
D.WEAR = 0.05               -- added to the upkeep for a home in the worst condition
D.BONUS = { each = 0.02, most = 0.10 }  -- off the charges of a building, for each home after the first

-- Furniture: base + size (m3) x rate, kept between two limits. The first family whose word is in the name.
D.FAMILIES = {
    { "structure", { "partition", "code_block", "doorframe", "_wall", "window", "prefab_" }, 0, 0, 0, 0 },
    { "seating", { "sofa", "couch", "armchair", "recliner" }, 350, 900, 300, 6000 },
    { "bed", { "_bed_", "mattress" }, 400, 500, 300, 5000 },
    { "bathroom", { "toilet", "bathtub", "shower", "bath_", "basin", "sink" }, 250, 900, 150, 4000 },
    { "kitchen", { "kitchen", "fridge", "refrigerator", "stove", "oven", "dishwasher", "washing" }, 400, 1200, 100, 5000 },
    { "electronics", { "television", "_tv", "computer", "laptop", "monitor", "speaker", "hifi", "console" }, 300, 3000, 80, 4000 },
    { "art", { "painting", "poster", "sculpture", "mirror", "statue" }, 150, 2500, 60, 3000 },
    { "lighting", { "light", "lamp", "chandelier" }, 90, 600, 40, 1500 },
    { "storage", { "wardrobe", "cabinet", "shelf", "shelving", "dresser", "drawer", "bookcase", "sideboard" }, 150, 500, 80, 3000 },
    { "table", { "table", "desk", "counter" }, 150, 600, 60, 3500 },
    { "chair", { "chair", "stool", "bench", "pouf", "ottoman" }, 80, 500, 50, 1200 },
    { "textile", { "rug", "carpet", "curtain", "cushion", "pillow", "blanket" }, 60, 400, 20, 1200 },
    { "leisure", { "pool_table", "gym", "piano", "guitar", "arcade" }, 400, 900, 100, 6000 },
    { "decor", { "plant", "vase", "candle", "book", "clock", "frame", "deco" }, 30, 250, 10, 600 },
}
D.OTHER = { "other", {}, 40, 200, 10, 1500 }
D.UNKNOWN_PIECE = 50        -- a piece whose size nobody knows
D.VOLUME = 8                -- m3 counted at most for one piece

-- The works. $ per m2 of wall, of floor or of ceiling, per metre of partition, per opening, per door. Set so that
-- the "Modern" look costs what RATES.fit.standard says and the "Luxury" look what RATES.fit.luxury says (8 x 6 m).
D.WORKS = {
    paint = 110, slab = { travertine = 800, oak = 700, granite = 1100, marble = 950, other = 800 },
    floor = { concrete = 180, oak = 420, travertine = 560, granite = 650, marble = 750, other = 420 },
    ceiling = { white = 90, dark = 100, other = 90 },
    light = { off = 40, minimal = 130, cozy = 180, warm = 210, evening = 210, neutral = 210, modern = 230, miami = 240, luxury = 380, other = 210 },
    window = { w = 4500, b = 14000, pane = 9000, close = 1500, dress = 400 },
    partition = { h = 380, i = 950, j = 880, k = 620, l = 1200, m = 1250, bare = 120, other = 600 }, demolish = 80,
    door = { oak = 1400, white = 900, modern = 1300, wide = 2200, wide_panes = 2600, dark = 1500, dark_tall = 1900,
        glass = 2100, bath = 1000, slim = 800, other = 1200 },
    step = 50, least = 100,                 -- a price is rounded up to this, and never under that
}
D.MAX_DAYS = 30
D.MAX_JOBS = 3              -- works at the same time over the whole portfolio: they share Core's one save block
D.CANCEL = Core.RESALE      -- share of the work not done yet that is given back
D.KEY = "works"             -- Core data key of a home
D.OWED = "devowed"          -- Core global: refunds of homes sold since
D.ASK = 10                  -- seconds a bank that does not answer is asked again about a payment that was cut
D.SERIAL = "devn"           -- Core global: the number of the last job
D.JUMP = 2                  -- days a clock may advance between two ticks; more is a clock that was changed
D.RETRY = 20                -- seconds before the bank, or the home, is asked again
D.MAX_DOORS = 12            -- openings a door is worked out for (each one is laid out by vcl_architect)
D.PIECES = 20               -- new models of furniture valued in one tick

local floor, max, min = math.floor, math.max, math.min

local function positive(v) return num(v) and v > 0 end
local function money(n)
    local s = string.format("%d", floor(math.abs(n) + 0.5))
    local out = s:reverse():gsub("(%d%d%d)", "%1 "):reverse()
    if out:sub(1, 1) == " " then out = out:sub(2) end
    return (n < 0 and "- " or "") .. out .. " $"
end
local function clip(text, n)
    text, n = tostring(text), n or D.LINE
    if #text <= n then return text end
    return (text:sub(1, n - 2):gsub("%s+$", "")) .. ".."
end
local function percent(v) return string.format("%.1f %%", (v or 0) * 100) end
D.money, D.clip = money, clip
local function of(list, id) return list[id] or list.other end

-- One piece: its estimated price new, and its family. size = { x, y, z } metres, or nil when unknown.
function D.piece_value(model, size)
    if type(model) ~= "string" then return 0, "bad" end
    local name, family = model:lower(), D.OTHER
    for _, f in ipairs(D.FAMILIES) do
        local hit = false
        for _, word in ipairs(f[2]) do if name:find(word, 1, true) then hit = true break end end
        if hit then family = f break end
    end
    if family[1] == "structure" then return 0, "structure" end
    if type(size) ~= "table" or not (positive(size[1]) and positive(size[2]) and positive(size[3])) then
        return D.UNKNOWN_PIECE, family[1], true
    end
    local volume = min(D.VOLUME, size[1] * size[2] * size[3])
    local v = max(family[5], min(family[6], family[3] + family[4] * volume))
    return floor(v / 10 + 0.5) * 10, family[1]
end

local function price_model(model, piece, memo)
    local known = memo[model]
    if known then return known end
    local size, wait = nil, nil
    if piece then
        local ok, def, why = pcall(piece, model)
        if ok and type(def) == "table" and type(def.bb_min) == "table" and type(def.bb_max) == "table" then
            local lo, hi = def.bb_min, def.bb_max
            if num(lo[1]) and num(lo[2]) and num(lo[3]) and num(hi[1]) and num(hi[2]) and num(hi[3]) then
                size = { hi[1] - lo[1], hi[2] - lo[2], hi[3] - lo[3] }
            end
        end
        wait = ok and why == "wait"
    end
    if wait then return nil end                             -- the catalog is not read yet: asked again later
    local value, family, blind = D.piece_value(model, size)
    known = { value = value, family = family, blind = blind == true, kind = Lighting.kind(model) }
    memo[model] = known
    return known
end

-- All the furniture of a home. piece(model) -> { bb_min, bb_max } as vcl_furniture_catalog's def, or nil.
function D.furniture(items, piece, memo)
    memo = memo or {}
    local out = { value = 0, pieces = 0, unknown = 0, bad = 0, kinds = {} }
    for _, it in ipairs(type(items) == "table" and items or {}) do
        local model = type(it) == "table" and it.model or nil
        if type(model) ~= "string" then
            out.bad = out.bad + 1
        else
            local k = price_model(model, piece, memo)
            if not k then
                out.unknown, out.pieces = out.unknown + 1, out.pieces + 1
            elseif k.family ~= "structure" then
                out.value, out.pieces = out.value + k.value, out.pieces + 1
                if k.blind then out.unknown = out.unknown + 1 end
                if k.kind then out.kinds[k.kind] = true end
            end
        end
    end
    return out
end

-- The price and the size of a home, as D.home has them, with nothing made: price (nil when it has none), w, d (nil when unknown).
local function size_of(core, id)
    local e, p = core.index and core.index[id], core.state and core.state.owned and core.state.owned[id]
    if type(e) ~= "table" and type(p) ~= "table" then return nil end
    e = type(e) == "table" and e or nil
    local price = e and whole(e.price) and e.price > 0 and e.price or p and whole(p.paid) and p.paid or nil
    if not price or price <= 0 then return nil end
    local r, s = e and type(e.remote) == "table" and e.remote or nil, e and type(e.shell) == "table" and type(e.shell.size) == "table" and e.shell.size or nil
    if r and positive(r.width) and positive(r.depth) then return price, r.width, r.depth end
    if s and positive(s.width) and positive(s.depth) then return price, s.width, s.depth end
    return price, nil, nil
end

-- A HOME as the other modules know it: what is real about it, and its size.
-- area_from: "room" (built by VCL: exact), "zone" (the surveyed box of an original home: rough), "price" (nothing
-- else is known: the price divided by the game's rate).
function D.home(core, id, rentals)
    local e, p = core.index and core.index[id], core.state and core.state.owned and core.state.owned[id]
    if type(e) ~= "table" and type(p) ~= "table" then return nil, "unknown" end
    e = type(e) == "table" and e or {}
    local paid = p and whole(p.paid) and p.paid or nil
    local price = whole(e.price) and e.price > 0 and e.price or paid
    if not price or price <= 0 then return nil, "bad_home" end
    local h = { id = id, name = type(e.name) == "string" and e.name or tostring(id), price = price, paid = paid, owned = p ~= nil }
    if p then
        local ok, back = pcall(core.resale_price, core, id)
        h.resale = ok and num(back) and back or nil
    end
    local r, s = type(e.remote) == "table" and e.remote or nil, type(e.shell) == "table" and type(e.shell.size) == "table" and e.shell.size or nil
    if r and positive(r.width) and positive(r.depth) then
        h.w, h.d, h.remote, h.area_from = r.width, r.depth, true, "room"
        h.outdoor = r.place == "site" or nil
    elseif s and positive(s.width) and positive(s.depth) then
        h.w, h.d, h.area_from = s.width, s.depth, "room"
    end
    if h.w then
        h.area = h.w * h.d
    else
        local a = 0
        for _, z in ipairs(type(e.interior) == "table" and e.interior or {}) do
            if type(z) == "table" and positive(z.hx) and positive(z.hy) then a = a + 4 * z.hx * z.hy end
        end
        h.area, h.area_from = a > 0 and a or price / D.RATES.price, a > 0 and "zone" or "price"
    end
    h.site = r and type(r.site) == "string" and r.site or type(e.building) == "string" and e.building or nil
    -- The rent is vcl_rentals' own: the lease's, else what it would ask, else its rate on the price.
    local lease = rentals and rentals:status(id) or nil
    h.lease = lease
    h.rent = lease and lease.rent or p and rentals and rentals:quote(id) or max(1, floor(price * Rentals.RATE))
    return h
end

local function glazed(text, w, d)
    if type(text) ~= "string" or not (w and d) then return 0, 0 end
    local good = Windows.fit(text, w, d)
    local metres = 0
    for _, o in ipairs(good) do metres = metres + Windows.KINDS[o.kind].width end
    return #good, metres
end

local function solid(w)
    local m = Architect.length(w)
    for _, o in ipairs(w.openings or {}) do m = m - o.width end
    return max(0, m)
end

-- FACTS: what is inside a home, as the host reads it. All optional: { finish (vcl_finishes), items = { { model }, ... },
-- walls (vcl_architect), rooms (when it is known) }. A digest keeps what the estimates need of it.
-- What is damaged is left out and counted in `bad`.
function D.digest(home, facts, piece, memo)
    facts = type(facts) == "table" and facts or {}
    if facts.digest then return facts end
    local g = { digest = true, bad = 0, finish = Finish.clean(facts.finish), furniture = D.furniture(facts.items, piece, memo),
        known = home.remote == true or type(facts.finish) == "table" }
    g.bad = g.furniture.bad
    if facts.finish ~= nil and type(facts.finish) ~= "table" then g.bad = g.bad + 1 end
    if facts.items ~= nil and type(facts.items) ~= "table" then g.bad = g.bad + 1 end
    g.windows, g.glazing = glazed(g.finish and g.finish.windows, home.w, home.d)
    g.walls = {}
    if type(facts.walls) == "table" then
        g.has_walls = true
        for _, w in ipairs(facts.walls) do
            local ok, good = pcall(Architect.check, w)
            if ok and good then g.walls[#g.walls + 1] = Architect.normalize(w) else g.bad = g.bad + 1 end
        end
    elseif facts.walls ~= nil then
        g.bad = g.bad + 1
    end
    D.count_walls(g)
    if whole(facts.rooms) and facts.rooms >= 1 then g.rooms = min(facts.rooms, 50) end
    return g
end

-- Openings, doors, finished partitions and rooms. Rooms are an estimate: one, plus one for each opening between two.
function D.count_walls(g)
    local openings, doors, metres, finished = 0, 0, 0, 0
    for _, w in ipairs(g.walls) do
        local m = solid(w)
        metres = metres + m
        if Finish.partition(w.style) then finished = finished + m end
        for _, o in ipairs(w.openings) do
            openings = openings + 1
            if o.door then doors = doors + 1 end
        end
    end
    g.openings, g.doors, g.metres, g.finished = openings, doors, metres, finished
    g.rooms = 1 + openings
end

function D.level(score)
    local at = 1
    for i, l in ipairs(D.LEVELS) do if score >= l.from then at = i end end
    return at, D.LEVELS[at].name
end

-- The standing score and its parts, all estimates.
function D.standing(home, facts)
    local g, S = D.digest(home, facts), D.SCORE
    local f, p = g.finish, {}
    if g.known then
        f = f or {}
        p.materials = (f.walls and of(S.walls, f.walls) or 0) + (f.floor and of(S.floor, f.floor) or 0) + (f.ceiling and of(S.ceiling, f.ceiling) or 0)
            + (g.metres > 0 and S.partitions * g.finished / g.metres or 3)
        p.light = f.light and of(S.light, f.light) or 1
        p.windows = S.windows * min(1, g.glazing / home.area / S.glazing)
    else
        p.materials, p.light, p.windows = S.unknown.materials, S.unknown.light, S.unknown.windows
    end
    p.furniture = S.pieces * min(1, g.furniture.pieces / home.area / S.density)
    for _, kind in ipairs({ "bed", "seats", "table", "kitchen", "bath" }) do
        if g.furniture.kinds[kind] then p.furniture = p.furniture + S.essential end
    end
    p.rooms = S.rooms[min(#S.rooms, g.rooms)]
    if g.rooms > 1 and home.area / g.rooms < S.tight then p.rooms = max(0, p.rooms - 3) end
    p.doors = S.openings + (g.openings > 0 and S.doors * g.doors / g.openings or 0)
    local score = 0
    for _, k in ipairs({ "materials", "light", "windows", "furniture", "rooms", "doors" }) do
        p[k] = floor(p[k] + 0.5)
        score = score + p[k]
    end
    return max(0, min(100, score)), p
end

local function sound(home)
    return type(home) == "table" and whole(home.price) and home.price > 0 and positive(home.area)
end

-- What a home is worth and what it brings in. home: D.home (or the same fields). Returns nil, "bad_home" when even its
-- price or its area cannot be read. Real: price, paid, resale, rent. Estimates: everything named in v.estimates.
D.ESTIMATES = { "furniture", "score", "market", "vacancy", "charges", "net" }
function D.valuation(home, facts, piece)
    if not sound(home) then return nil, "bad_home" end
    local g = D.digest(home, facts, piece)
    local score, parts = D.standing(home, g)
    local level, name = D.level(score)
    local shell = home.price
    local inside = min(g.furniture.value * D.USED, shell * D.USED_MOST)
    local rent = positive(home.rent) and floor(home.rent) or max(1, floor(shell * Rentals.RATE))
    local lease = type(home.lease) == "table" and home.lease or nil
    local V = D.VACANCY
    local vacancy = V.high - (V.high - V.low) * score / 100
    local upkeep = D.RATES.upkeep
    if lease and lease.state == "let" then
        if num(lease.satisfaction) then vacancy = vacancy + max(0, 80 - lease.satisfaction) / 100 * 0.4 end
        if num(lease.condition) then upkeep = upkeep + D.WEAR * max(0, min(100, 100 - lease.condition)) / 100 end
    end
    vacancy = max(0, min(V.most, vacancy))
    local base = positive(home.paid) and home.paid or shell
    local year = rent * D.YEAR
    local charges = dollars(year * upkeep)
    return { id = home.id, name = home.name, owned = home.owned == true, area = home.area, area_from = home.area_from,
        price_m2 = dollars(shell / home.area), shell = shell, furniture = g.furniture.value, pieces = g.furniture.pieces,
        unknown = g.furniture.unknown, score = score, parts = parts, level = level, level_name = name,
        market = dollars((shell * (1 + D.LIFT * score / 100) + inside) / 1000) * 1000,
        paid = home.paid, resale = home.resale, base = base, rent = rent, rent_year = year, vacancy = vacancy, charges = charges,
        gross = year / base, net_year = dollars(year * (1 - vacancy)) - charges,
        net = (dollars(year * (1 - vacancy)) - charges) / base,
        let = lease ~= nil and lease.state == "let", rooms = g.rooms, windows = g.windows, doors = g.doors, bad = g.bad,
        estimates = D.ESTIMATES }
end

-- The sums live in vcl_development_sums, there while something is reckoned.
require("vcl_memory").parts(D, "vcl_development_sums", {
    "project", "land_cost", "usable", "free", "unit_id", "add_unit", "remove_unit",
    "split_evenly", "unit_figures", "budget", "simulate", "encode", "decode", "change",
    "merge_finish", "new_walls", "estimate", "describe",
})

local function walls_text(walls)
    if not walls then return "" end
    if #walls == 0 then return "0" end
    local text = Architect.encode({ props = { x = { walls = walls } } })
    return text and text:sub(3) or nil
end

-- THE DEVELOPER'S OFFICE --------------------------------------------------------------------------------------
local Dev = {}
Dev.__index = Dev
D.Office = Dev

-- opts: core ; rentals ; log(text) ; notify(text)
--   clock() -> days, a number that only goes up (fractions welcome). Without it, days are counted from tick(dt).
--   facts(id) -> what is inside a home (see D.digest), or nil ; version(id) -> a text that changes when they do
--   piece(model) -> its catalog entry (bb_min, bb_max) ; or nil, "wait" while the catalog is still being read
--   apply(id, change) -> true once the change is made in the home ; false, "later" when it cannot be right now (the
--     player stands in it) ; false, code when it is refused (the player may then cancel for the whole price)
--   visited(id) -> false for a home at a door nobody opened yet: it is not in the save's own list, nor would works be
--   bill(amount) -> what the player really pays (vcl_rules): 0 when works are free, they are then made at once
--   allow(id) -> true when the tenant of a home that is let agreed to works there
--   on_done(id, change, cost): works that were paid are now in the home
function D.new(opts)
    local self = setmetatable({}, Dev)
    self.core, self.rentals = opts.core, opts.rentals
    self.log, self.notify = opts.log or function() end, opts.notify or function() end
    self.clock, self.facts, self.version, self.piece, self.apply = opts.clock, opts.facts, opts.version, opts.piece, opts.apply
    self.visited, self.bill, self.allow, self.on_done = opts.visited, opts.bill, opts.allow, opts.on_done
    self.jobs, self.damaged, self.gen, self.loaded = {}, {}, nil, false
    self.fresh, self.last, self.played = 0, nil, 0
    self.known, self.prices, self.at, self.study, self.serial, self.keys = {}, {}, 0, nil, 0, {}
    self.names, self.pages, self.drawn, self.said = {}, {}, setmetatable({}, { __mode = "k" }), {}
    return self
end

local function idle(self)
    local c = self.core
    return c.ready == true and not c.readonly and c.job == nil and c.state.pending == nil
end

-- True when the text is on disk. Second value: Core's code when it refused the value itself (nothing in its memory).
-- first: works just ordered, not paid yet; they may not take the room Core keeps for the payments.
local function write(self, id, j, first)
    local ok, done, code = pcall(self.core.set_data, self.core, id, D.KEY, j and D.encode_job(j) or nil, not first)
    if ok and done == true and self.core.dirty ~= true then
        if j then j.dirty = false end
        return true
    end
    if j then j.dirty = true end
    return false, ok and done == false and code or nil
end

local function balance_of(self)
    local b = self.core.bank
    local ok, v = pcall(b.balance)
    return ok and num(v) and v or -1
end

local function forget(self, id)
    self.jobs[id] = nil
    write(self, id, nil)
end

local function spent(self, id, amount, kind)
    if amount <= 0 then return end
    if self.core.note then self.core:note(kind, id, amount) end
end

-- A refund that still waits when its home is sold is kept with the save, not with the home.
local function owe(self, amount)
    local had = tonumber(self.core:get_global(D.OWED))
    self.core:set_global(D.OWED, string.format("%d", (whole(had) and had or 0) + amount))
    self.owed_wait = 0
end
local function pay_owed(self, dt)
    local due = tonumber(self.core:get_global(D.OWED))
    if not whole(due) or due <= 0 then return end
    self.owed_wait = (self.owed_wait or 0) - (num(dt) and dt or 0)
    if self.owed_wait > 0 or not idle(self) then return end
    self.owed_wait = D.RETRY
    -- Taken off the disk first: should the game stop in between, it is never paid twice.
    if not self.core:set_global(D.OWED, nil) or self.core.dirty == true then
        self.core:put_global(D.OWED, string.format("%d", due))
        return
    end
    local ok, got = pcall(self.core.bank.credit, due)
    got = ok and num(got) and max(0, min(due, got)) or 0
    if got > 0 then self.log("VCL|DEV|REFUND|sold|" .. got .. "|waiting=" .. (due - got)) end
    if got < due then self.core:set_global(D.OWED, string.format("%d", due - got)) end
end

local function name_of(self, id)
    local e = self.core.index and self.core.index[id]
    return e and e.name or tostring(id)
end

-- A payment or a refund the game stopped in the middle of: the balance tells. bal: -1 when the bank does not answer.
local function settle(self, id, j, bal)
    j.asked = nil
    if j.state == "paying" then
        if bal >= 0 and j.before > 0 and bal == j.before - j.paying then
            j.state, j.paying, j.before, j.dirty = "active", 0, 0, true
            spent(self, id, j.cost, "W")
            self.log("VCL|DEV|RECOVERED|" .. id .. "#" .. j.uid .. "|" .. j.cost .. "|seen on the balance")
        elseif bal >= 0 and j.before > 0 and bal == j.before then
            j.drop = true
            self.log("VCL|DEV|NOT_TAKEN|" .. id .. "#" .. j.uid .. "|" .. j.cost .. "|the balance has not moved")
        else
            j.state, j.dirty = "unsure", true
            self.fresh = self.fresh + 1
            self.log("VCL|DEV|TO_VERIFY|" .. id .. "#" .. j.uid .. "|debit|" .. j.cost)
        end
    elseif j.state == "backing" then
        if bal >= 0 and j.before > 0 and bal == j.before + j.paying then
            j.drop = true
            spent(self, id, j.paying, "U")
            self.log("VCL|DEV|RECOVERED|" .. id .. "#" .. j.uid .. "|refund|" .. j.paying .. "|seen on the balance")
        else
            j.state, j.dirty = "unsure_back", true
            self.fresh = self.fresh + 1
            self.log("VCL|DEV|TO_VERIFY|" .. id .. "#" .. j.uid .. "|credit|" .. j.paying)
        end
    end
end

local function reload(self)
    local c = self.core
    self.jobs, self.damaged, self.gen, self.loaded, self.last, self.fresh = {}, {}, c.gen, true, nil, 0
    self.known, self.study, self.pages, self.said, self.keys = {}, nil, {}, {}, {}
    local n, bal = 0, balance_of(self)
    for _, id in ipairs(c:owned()) do
        local text = c:get_data(id, D.KEY)
        if text ~= nil then
            local j, why = D.decode_job(text)
            if not j then
                -- Left where it is, never paid back, never applied: the player clears it (Dev:clear).
                self.damaged[id] = true
                self.fresh = self.fresh + 1
                self.log("VCL|DEV|DAMAGED|" .. id .. "|" .. tostring(why))
            else
                self.jobs[id], n = j, n + 1
                if j.state == "paying" or j.state == "backing" then
                    if bal >= 0 then settle(self, id, j, bal) else j.asked = 0 end
                end
            end
        end
    end
    self.log("VCL|DEV|LOAD|works=" .. n)
end

function Dev:news() return self.fresh end
function Dev:seen() self.fresh = 0 end

-- What is known of a home. The furniture is valued a few models at a time by tick(): until then the figures are
-- those of the empty home, and `pending` is true.
local function key_of(self, id, price, w, d)
    local ver = ""
    if self.version then
        local ok, v = pcall(self.version, id)
        ver = ok and tostring(v) or "?"
    end
    -- (asked at every tick for one home or another: written again only when something in it changed)
    local k = self.keys[id]
    if not (k and k.ver == ver and k.price == price and k.w == w and k.d == d) then
        k = { ver = ver, price = price, w = w, d = d, text = ver .. "|" .. price .. "|" .. tostring(w) .. "|" .. tostring(d) }
        self.keys[id] = k
    end
    return k.text
end

function Dev:home(id) return D.home(self.core, id, self.rentals) end

function Dev:value(id)
    local home, why = self:home(id)
    if not home then return nil, why end
    local k = self.known[id]
    local v = D.valuation(home, k and k.digest or nil)
    if v then v.pending = k == nil and home.owned end
    return v
end

-- What a home may be offered: { name, change }. One is worked out per tick: with sixty partitions a single estimate is
-- already a good part of what VISE allows a script in one tick, and all of VCL shares it.
local function ideas(home, g)
    local out = {}
    local function put(name, change) out[#out + 1] = { name = name, change = change } end
    if home.remote then
        for _, l in ipairs(Finish.LOOKS) do put(l.name .. " look", { finish = l.finish }) end
        for _, p in ipairs(Windows.presets(home.w, home.d, home.outdoor)) do put(p.name, { windows = p.windows }) end
        -- A home on open ground does not grow: the ground around it was never looked at.
        for _, p in ipairs(home.outdoor and {} or Remote.PRESETS) do put(string.format("Enlarge to %g x %g m", p.w, p.d), { w = p.w, d = p.d }) end
    end
    if #g.walls > 0 then
        for _, p in ipairs(Finish.PARTITIONS) do put("Partitions: " .. p.name, { partition = p.letter }) end
    end
    if g.openings > g.doors then
        for _, id in ipairs({ "white", "modern", "oak" }) do put("Doors: " .. InnerDoors.model(id).name, { door = id }) end
    end
    return out
end

-- An estimate makes a hundred little tables. All of them, twenty for each home, one a tick right after a save was loaded, while all that
-- stays is being made too, left 1.7 MiB of pages half empty for the whole evening. So they come little by little, and one a tick,
-- as before, once a page asks for them (Dev:offers): the home it asks for first.
D.PACE = 0.5            -- seconds between two of them while nobody looks
D.LOOKED = 3            -- seconds one a tick after a page asked
local function look_into(self, dt)
    local s = self.study
    self.pause, self.looked = (self.pause or 0) - dt, (self.looked or 0) - dt
    if s then
        if not self.core.state.owned[s.id] then self.study = nil return end
        local new = 0
        while s.at <= #s.items do
            local it = s.items[s.at]
            local model = type(it) == "table" and it.model or nil
            if type(model) == "string" and not self.prices[model] then
                if new >= D.PIECES then return end
                new = new + 1
                if not price_model(model, self.piece, self.prices) then
                    s.waited = s.waited + 1
                    if s.waited < 1200 then return end      -- the catalog never came: the piece counts as unknown
                end
            end
            s.at = s.at + 1
        end
        self.study = nil
        local home = self:home(s.id)
        if not home then return end
        self.serial = self.serial + 1
        local g = D.digest(home, s.facts, self.piece, self.prices)
        self.known[s.id] = { key = s.key, digest = g, serial = self.serial, at = 1, ideas = ideas(home, g), holes = {}, offers = {} }
        if g.bad > 0 then self.log("VCL|DEV|BAD_FACTS|" .. s.id .. "|left_out=" .. g.bad) end
        return
    end
    local ids = self.core.state.order or self.core:owned()
    if #ids == 0 then return end
    self.at = self.at % #ids + 1
    local id = ids[self.at]
    local had = self.known[self.first]
    if had and had.at <= #had.ideas then id = self.first else self.first, had = nil, self.known[id] end
    local rests = self.pause > 0 and self.looked <= 0
    if had and (rests or had.at > #had.ideas) then      -- nothing to work out now: has anything changed since?
        local price, w, d = size_of(self.core, id)
        if price and had.key == key_of(self, id, price, w, d) then return end
    end
    local home, why = self:home(id)
    if not home then
        if not self.said[id] then
            self.said[id] = true
            self.log("VCL|DEV|BAD_HOME|" .. tostring(id) .. "|" .. tostring(why))
        end
        return
    end
    local k, key = self.known[id], key_of(self, home.id, home.price, home.w, home.d)
    if not k or k.key ~= key then
        local ok, facts = true, nil
        if self.facts then ok, facts = pcall(self.facts, id) end
        if not ok then
            if not self.said[id] then self.said[id] = true self.log("VCL|DEV|FACTS_ERROR|" .. id .. "|" .. tostring(facts)) end
            facts = nil
        end
        facts = type(facts) == "table" and facts or {}
        self.study = { id = id, key = key, facts = facts, items = type(facts.items) == "table" and facts.items or {}, at = 1, waited = 0 }
    elseif k.at <= #k.ideas then
        if rests then return end
        self.pause = dt > 0 and D.PACE or 0
        local idea = k.ideas[k.at]
        local e = D.estimate(home, k.digest, idea.change, k.holes)
        if e then
            -- (the lines as one text: twenty offers for each of 24 homes are thousands of little tables)
            local lines = {}
            for n, l in ipairs(e.lines) do lines[n] = l.cost .. "|" .. l.what end
            k.offers[#k.offers + 1] = { name = idea.name, change = e.change, cost = e.cost, days = e.days, lines = table.concat(lines, "\n"),
                level = e.after.level_name, score = e.after.score, gain = e.gain }
        end
        k.at = k.at + 1
        if k.at > #k.ideas then k.ideas, k.holes = {}, nil end       -- all is worked out
        self.serial = self.serial + 1
        k.serial = self.serial
        self.at = self.at - 1                   -- the same home at the next tick, until all is worked out
    end
end

-- An estimate at the price of the player's own rules.
local function billed(self, e)
    if not (e and self.bill) then return e end
    e.cost = self.bill(e.cost)
    for _, l in ipairs(e.lines) do l.cost = self.bill(l.cost) end
    return e
end

function Dev:estimate(id, change)
    local home, why = self:home(id)
    if not home then return nil, why end
    local k = self.known[id]
    if not k then return nil, "not_studied" end
    if k.key ~= key_of(self, home.id, home.price, home.w, home.d) then return nil, "changed" end
    local e, code = D.estimate(home, k.digest, change)
    if not e then return nil, code end
    return billed(self, e)
end

-- What is in a home, as it was last looked at (see D.digest), or nil while it is being looked at.
function Dev:digest(id) return self.known[id] and self.known[id].digest or nil end

function Dev:open()
    local n = 0
    for _ in pairs(self.jobs) do n = n + 1 end
    return n
end

local function pay_back(...) return More.pay_back(...) end

-- Orders works in a home the player owns. expected: the cost he was shown (optional): another cost is refused.
-- Returns true and the job, or false and a code: those of the estimate, and not_ready, not_owned, already, damaged,
-- too_many, let, changed, not_studied, home_full (self.full, vcl_home_full), insufficient (second value: what is missing), no_room (the save block is full),
-- save_failed, bank_busy, bank_error.
function Dev:order(id, change, expected)
    if not idle(self) or not self.loaded then return false, "not_ready" end
    if not self.core.state.owned[id] then return false, "not_owned" end
    if self.jobs[id] then return false, "already" end
    if self.damaged[id] then return false, "damaged" end
    if self:open() >= D.MAX_JOBS then return false, "too_many" end
    if self.rentals and self.rentals:status(id) and not (self.allow and self.allow(id)) then return false, "let" end
    if self.visited and self.visited(id) == false then return false, "unseen" end
    local e, why = self:estimate(id, change)
    if not e then return false, why end
    if expected ~= nil and expected ~= e.cost then return false, "changed" end
    if self.full and self.full(id, e.change) then return false, "home_full" end
    if e.change.walls and not walls_text(e.change.walls) then return false, "bad_walls" end
    if e.cost == 0 then                         -- free: made now, nothing is owed to anybody
        if not self.apply then return false, "not_ready" end
        local okA, done, code = pcall(self.apply, id, e.change)
        if not (okA and done == true) then return false, okA and code or "not_ready" end
        self.log("VCL|DEV|FREE|" .. id .. "|" .. D.describe(e.change))
        if self.on_done then pcall(self.on_done, id, e.change, 0) end
        return true, { id = id, state = "done", name = D.describe(e.change), cost = 0, change = e.change, done = 100, left = 0, total = 0 }
    end
    local bank, before = self.core.bank, balance_of(self)
    if before < 0 then return false, "bank_busy" end
    if before < e.cost then return false, "insufficient", e.cost - before end
    local serial = tonumber(self.core:get_global(D.SERIAL))
    local uid = (whole(serial) and serial or 0) + 1
    local j = { uid = uid, state = "paying", left = e.days, total = e.days, cost = e.cost, paying = e.cost, before = before, due = 0,
        change = e.change }
    self.core:put_global(D.SERIAL, string.format("%d", uid))
    local saved, code = write(self, id, j, true)
    if not saved then                           -- nothing is asked of the bank until the intent is on disk
        write(self, id, nil)
        return false, (code == "too_large" or code == "bad_value") and "no_room" or "save_failed"
    end
    local ok, got = pcall(bank.debit, e.cost)
    got = ok and num(got) and got or -1
    if got ~= e.cost then
        if got > 0 then                         -- a partial debit: given back
            j.state, j.paying, j.before, j.due = "refund", 0, 0, min(got, e.cost)
            self.jobs[id] = j
            self.log("VCL|DEV|PARTIAL|" .. id .. "#" .. uid .. "|taken=" .. got)
            pay_back(self, id, j)
            return false, "bank_error"
        end
        write(self, id, nil)
        return false, got == 0 and "insufficient" or "bank_busy"
    end
    j.state, j.paying, j.before = "active", 0, 0
    self.jobs[id] = j
    spent(self, id, e.cost, "W")
    if not write(self, id, j) then
        -- Paid, and not on disk: the money goes back. (Should the game stop here, the intent is on disk and the
        -- balance, back where it was, says that nothing was taken.)
        local okC, back = pcall(bank.credit, e.cost)
        back = okC and num(back) and max(0, min(e.cost, back)) or 0
        self.log("VCL|DEV|SAVE_FAILED|" .. id .. "#" .. uid .. "|given_back=" .. back)
        if back > 0 then
            spent(self, id, back, "U")
            if back == e.cost then
                forget(self, id)
            else
                j.state, j.due, j.wait = "refund", e.cost - back, D.RETRY
                write(self, id, j)
            end
            return false, "save_failed"
        end
        -- The bank does not take it back: the works are paid, so they stand, and the write is tried again.
    end
    self.log("VCL|DEV|ORDER|" .. id .. "#" .. uid .. "|cost=" .. e.cost .. "|days=" .. e.days .. "|" .. D.describe(e.change))
    return true, self:job(id)
end

-- Returns true, what was paid back and what is still waiting (BuckMe full or busy: paid later, by itself); or false and
-- a code: not_ready, none, verify_first, save_failed.
function Dev:cancel(id)
    if not idle(self) then return false, "not_ready" end
    local j = self.jobs[id]
    if not j or j.drop then return false, "none" end
    local back = self:refund_of(id)
    if not back then return false, (j.state == "refund") and "none" or "verify_first" end
    local was = j.state
    if back > 0 then
        j.state, j.due = "refund", back
        if not write(self, id, j) then
            j.state, j.due = was, 0
            write(self, id, j)
            return false, "save_failed"
        end
    end
    if self.rentals and self.rentals.count_money then self.rentals:count_money(0, j.cost - back) end
    self.log("VCL|DEV|CANCEL|" .. id .. "#" .. j.uid .. "|back=" .. back .. "|of=" .. j.cost)
    if back <= 0 then
        forget(self, id)
        return true, 0, 0
    end
    local got = pay_back(self, id, j)
    return true, got, back - got
end

local function days_passed(self, dt)
    if not self.clock then return num(dt) and dt > 0 and min(D.JUMP, dt / D.DAY) or 0 end
    local ok, now = pcall(self.clock)
    if not ok or not num(now) then return 0 end
    local gone = self.last and now - self.last or 0
    self.last = now
    if gone <= 0 then return 0 end              -- a clock that went back gives nothing and takes nothing
    return min(D.JUMP, gone)
end

local function work(...) return More.work(...) end

-- The pages of the homes are kept while a menu asks for them, and let go this many seconds after.
D.NONE = {}
Dev.DRAWN = 20
function Dev:tick(dt)
    if self.drawn_left then
        self.drawn_left = self.drawn_left - (dt or 0)
        if self.drawn_left <= 0 then self.drawn, self.drawn_left = setmetatable({}, { __mode = "k" }), nil end
    end
    local c = self.core
    if c.ready ~= true or c.readonly then return end
    if not self.loaded or self.gen ~= c.gen then reload(self) end
    local days = days_passed(self, dt)
    pay_owed(self, dt)
    local ids = nil
    for id in pairs(self.jobs) do
        ids = ids or {}
        ids[#ids + 1] = id
    end
    if ids and #ids > 1 then table.sort(ids) end
    for _, id in ipairs(ids or D.NONE) do
        local j = self.jobs[id]
        if not c.state.owned[id] then           -- sold: the works went with the home
            self.jobs[id] = nil
            if j.state == "refund" and j.due > 0 then owe(self, j.due) end
            if (j.state == "active" or j.state == "ready") and self.rentals and self.rentals.count_money then
                self.rentals:count_money(0, j.cost, true)          -- nothing else is written after this
            end
            self.log("VCL|DEV|GONE|" .. id .. "#" .. j.uid .. "|sold during the works")
        else
            work(self, id, j, dt, days)
        end
    end
    for id in pairs(self.known) do
        if not c.state.owned[id] then self.known[id], self.pages[id], self.keys[id] = nil, nil, nil end
    end
    look_into(self, dt or 0)
end

-- WHAT THE OFFICE ASKS OF THE GAME'S SIDE, made from what vcl.luau already has:
--   allow(id), as in D.new ; core ; furnish() -> vcl_interiors_app or nil ; home(id) -> the record of a home at a door (vcl_remote) or nil
--   inside(id) -> true while the player is in it ; looks (vcl.luau's: set(id, finish)) ; changed(id): its size was changed
-- Returns facts, version, piece and apply, for D.new.
function D.ports(o)
    local p = {}
    local function parts(id)
        local app = o.furnish and o.furnish() or nil
        return app and app.interiors, app and app.architect, o.home(id), app
    end
    function p.facts(id)
        local things, arch, h = parts(id)
        return { finish = h and h.finish or nil, items = things and things:list(id) or nil,
            walls = arch and arch.status == "ok" and arch:walls(id) or nil }
    end
    local said = {}                         -- [id] = the last answer, and what it was made of
    function p.version(id)
        local things, arch, h = parts(id)
        local s, f = said[id], h and h.finish
        local ts, tv, as, av = things and things.state, things and things:version(id), arch and arch.status, arch and arch:version(id)
        if type(f) ~= "table" then f = D.NONE end
        if not (s and s.ts == ts and s.tv == tv and s.as == as and s.av == av and s.home == (h ~= nil) and s.walls == f.walls and s.floor == f.floor
            and s.ceiling == f.ceiling and s.light == f.light and s.windows == f.windows and s.trim == f.trim) then
            s = { ts = ts, tv = tv, as = as, av = av, home = h ~= nil, walls = f.walls, floor = f.floor, ceiling = f.ceiling, light = f.light,
                windows = f.windows, trim = f.trim, text = table.concat({ things and (ts .. tv) or "-", arch and (as .. av) or "-",
                    h and Finish.text(h.finish) or "-" }, "/") }
            said[id] = s
        end
        return s.text
    end
    function p.piece(model)
        local _, _, _, app = parts(nil)
        local catalog = app and app.catalog
        if not catalog then return nil end
        -- Asked too early, the catalog would read a large part of itself at once.
        if catalog.cursor and not catalog.cursor.done then return nil, "wait" end
        return catalog:def(model)
    end
    -- The partitions first: they are what may be refused, and they can be taken back. Done twice, it changes nothing more.
    function p.apply(id, c)
        if o.inside(id) or o.core:hold(id) and not (o.allow and o.allow(id)) then return false, "later" end
        local _, arch, h = parts(id)
        if (c.w or c.finish or c.windows) and not h then return false, "no_room" end
        local walls = c.walls or c.partition or c.door
        if walls then
            if not arch then return false, "no_partitions" end
            if arch.status == "unavailable" then return false, "later" end
            local list = D.new_walls(arch:walls(id), c, h and { w = c.w or h.w, d = c.d or h.d } or nil)
            local n, code = arch:set_walls(id, list)
            if not n then return false, code end
        end
        local function back(code)
            if walls then arch:revert(id) end
            return false, code
        end
        -- The works are forgotten once this returns true: the partitions must be on disk before.
        if walls and not arch:flush() then return back("later") end
        if c.w and (h.w ~= c.w or h.d ~= c.d) then
            local w, d = h.w, h.d
            if not Remote.resize({ h }, h.n, c.w, c.d) then return back("size") end
            local ok = o.core:replace(Remote.definition(h))
            if not ok then
                h.w, h.d = w, d
                return back("catalog")
            end
            o.changed(id)
        end
        if c.finish or c.windows then
            local f = D.merge_finish(h.finish, c) or {}
            f.windows = f.windows or ""         -- looks.set keeps the windows of a finish that says nothing of them
            if not o.looks.set(id, f) then return back("finish") end
        end
        return true
    end
    return p
end

-- BUILDINGS, PORTFOLIO AND PAGES: vcl_development_pages, there while the player looks at them ---------------------------------------
D.SAY = {
    not_ready = "Not possible right now. Try again in a moment.",
    not_owned = "This home is not yours. Buy it first.",
    already = "Works are already under way in this home. Wait for their end, or cancel them.",
    damaged = "The record of the last works cannot be read. Clear it first.",
    too_many = "Your builders are busy: " .. D.MAX_JOBS .. " works at a time.",
    let = "This home is rented or up for rent: end that first.",
    unseen = "Go to this home and open its door once, then order works.",
    changed = "The home has changed since this estimate. Look again.",
    not_studied = "This home is being looked at. Try again in a moment.",
    insufficient = "Not enough money on BuckMe. Nothing was taken.",
    no_room = "The save has no room left for these works. Nothing was taken.",
    home_full = "This home is full: these works need more objects than it can hold. Remove something first. Nothing was taken.",
    save_failed = "The save could not be written. What was taken is given back.",
    bank_busy = "The bank is not answering right now. Nothing was taken. Try again in a moment.",
    bank_error = "The bank gave a wrong answer. What it took is given back.",
    verify_first = "A payment must be checked first, in Development.",
    fixed = "The rooms of this home cannot be changed.",
    smaller = "A room can only be made larger. Choose a larger size.",
    outside = "These partitions leave the room. Change the plan, then send it again.",
    bad_windows = "These windows do not fit this room. Choose others.",
    no_change = "The home is already like that.",
    later = "Leave the home first, then try again.",
}
function D.say(code) return D.SAY[code] or "These works cannot be done right now. Try again in a moment." end

require("vcl_memory").parts(Dev, "vcl_development_pages", { "buildings", "dashboard", "_job_rows", "home_page", "page", "row" })
D.dollars, D.percent, D.name_of = dollars, percent, name_of
D.num, D.whole, D.of, D.glazed, D.solid, D.sound = num, whole, of, glazed, solid, sound

-- Seldom asked for: in vcl_development_more, loaded when they are asked for.
-- (what the functions below share with this module)
D._own = { whole = whole, num = num, money = money, walls_text = walls_text, idle = idle, write = write, balance_of = balance_of, forget = forget,
    spent = spent, name_of = name_of, settle = settle, billed = billed }
require("vcl_memory").parts(D, "vcl_development_more", { "encode_job", "decode_job" })
require("vcl_memory").parts(Dev, "vcl_development_more", { "offers", "job", "list", "refund_of", "warning", "resolve", "clear" })

return D
