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

local Core = require("vcl_core")
local Rentals = require("vcl_rentals")
local Remote = require("vcl_remote")
local Finish = require("vcl_finishes")
local Windows = require("vcl_windows")
local Architect = require("vcl_architect")
local InnerDoors = require("vcl_inner_doors")
local Buildings = require("vcl_buildings")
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
local function id_ok(s) return type(s) == "string" and s:match("^[a-z0-9][a-z0-9_%-%.]*$") ~= nil and #s <= 48 end

-- A project: one floor (or volume) of one building.
--   building, floor   their ids ("sample_tower_z3", "f1")
--   area              m2 of the raw volume
--   units             the homes it is divided into (see add_unit)
function D.project(building, floor, area)
    if not id_ok(building) then return nil, "bad_building" end
    if not id_ok(floor) then return nil, "bad_floor" end
    if not (num(area) and area >= D.RATES.small and area <= 20000) then return nil, "bad_area" end
    return { format = D.FORMAT, building = building, floor = floor, area = area, units = {} }
end

-- What the raw volume costs to buy.
function D.land_cost(p) return dollars(p.area * D.RATES.price * D.RATES.shell) end

-- The area still free to divide: the floor, less what corridors and walls take, less the homes already drawn.
function D.usable(p) return p.area * (1 - D.RATES.common) end
function D.free(p)
    local used = 0
    for _, u in ipairs(p.units) do used = used + u.area end
    return D.usable(p) - used
end

function D.unit_id(p, n) return p.building .. "." .. p.floor .. ".u" .. n end

-- One more home in the project. opts = { area = m2, fit = "none|basic|standard|luxury", name = }.
-- Returns the unit, or nil and a code: full, too_small, too_large, no_room, bad_fit.
function D.add_unit(p, opts)
    opts = opts or {}
    if #p.units >= D.MAX_UNITS then return nil, "full" end
    local area, fit = opts.area, opts.fit or "basic"
    if not num(area) or area < D.RATES.small then return nil, "too_small" end
    if area > D.RATES.large then return nil, "too_large" end
    if D.RATES.fit[fit] == nil then return nil, "bad_fit" end
    if area > D.free(p) + 1e-6 then return nil, "no_room" end
    local n = (p.next or 1)
    p.next = n + 1                       -- a number is never given twice, even after a home was removed
    local u = { n = n, id = D.unit_id(p, n), area = area, fit = fit, name = type(opts.name) == "string" and opts.name or ("Home " .. n),
        state = "planned" }              -- planned -> built -> sold | let
    p.units[#p.units + 1] = u
    return u
end

-- A home leaves the project: only that one, the others keep their numbers, areas and states.
function D.remove_unit(p, n)
    for i, u in ipairs(p.units) do
        if u.n == n then
            if u.state == "sold" then return false, "sold" end
            table.remove(p.units, i)
            return true
        end
    end
    return false, "unknown"
end

-- The floor divided into `count` homes of the same size, with one fit-out. Returns the units, or nil and a code.
function D.split_evenly(p, count, fit)
    if not (whole(count) and count >= 1) then return nil, "bad_count" end
    if #p.units + count > D.MAX_UNITS then return nil, "full" end
    local each = math.floor(D.free(p) / count * 100) / 100
    if each < D.RATES.small then return nil, "too_small" end
    if each > D.RATES.large then return nil, "too_large" end
    if D.RATES.fit[fit or "basic"] == nil then return nil, "bad_fit" end
    local out = {}
    for i = 1, count do
        local u, why = D.add_unit(p, { area = each, fit = fit })
        if not u then return nil, why end
        out[i] = u
    end
    return out
end

-- The figures of one home.
--   build, fit_cost   what it costs to make
--   value             what it sells for once finished
--   rent              one period of rent, before upkeep and empty periods
--   net_rent          what stays on average per period
function D.unit_figures(u)
    local R = D.RATES
    local build = dollars(u.area * R.build)
    local fit_cost = dollars(u.area * R.fit[u.fit])
    local value = dollars(u.area * R.price * (1 + R.lift[u.fit]) / 1000) * 1000
    local rent = math.max(1, dollars(value * R.rent))
    local net = dollars(rent * (1 - R.upkeep) * (1 - R.vacancy))
    return { id = u.id, area = u.area, price_m2 = dollars(value / u.area), build = build, fit_cost = fit_cost,
        cost = build + fit_cost, value = value, rent = rent, net_rent = net }
end

-- The budget of the whole project.
--   land, build, fit    costs
--   total               everything spent before the first sale
--   value               all the homes sold at their value
--   profit, margin      sold one by one: value - total, and that as a share of the total
--   rent, net_rent      per period, every home let
--   yield               net rent of one period as a share of the total spent (0.0085 = 0.85 % per period)
--   payback             periods of net rent to earn the total back (nil when nothing is let)
function D.budget(p)
    local land = D.land_cost(p)
    local b = { land = land, build = 0, fit = 0, value = 0, rent = 0, net_rent = 0, units = #p.units, area = 0 }
    for _, u in ipairs(p.units) do
        local f = D.unit_figures(u)
        b.build, b.fit = b.build + f.build, b.fit + f.fit_cost
        b.value, b.rent, b.net_rent = b.value + f.value, b.rent + f.rent, b.net_rent + f.net_rent
        b.area = b.area + u.area
    end
    b.total = land + b.build + b.fit
    b.profit = b.value - b.total
    b.margin = b.total > 0 and b.profit / b.total or 0
    b.yield = b.total > 0 and b.net_rent / b.total or 0
    b.payback = b.net_rent > 0 and math.ceil(b.total / b.net_rent) or nil
    b.unused = D.free(p)
    return b
end

-- THE SIMULATION ------------------------------------------------------------------------------------------
-- A simulated purse, never the game's bank. plan = { [unit number] = "sell" | "let" | "keep" } (default "let"),
-- build_periods = how long the works take (default 2), periods = how long to look ahead.
-- Returns { cash = the purse at the end, low = its lowest point (the money to have before starting),
--           equity = the value of what is still owned at the end, worth = cash + equity,
--           steps = { { t, cash, event } ... } }.
-- Rent is counted with its average empty periods; nothing is random, so the same plan gives the same result.
function D.simulate(p, opts)
    opts = opts or {}
    local plan, periods = opts.plan or {}, opts.periods or 24
    local works = opts.build_periods or 2
    if not (whole(periods) and periods >= 1 and periods <= 600) then return nil, "bad_periods" end
    if not (whole(works) and works <= 60) then return nil, "bad_works" end
    local cash, low, steps = 0, 0, {}
    local function move(t, amount, event)
        cash = cash + amount
        if cash < low then low = cash end
        steps[#steps + 1] = { t = t, cash = cash, event = event }
    end
    move(0, -D.land_cost(p), "land")
    local owned = {}
    for _, u in ipairs(p.units) do
        local f = D.unit_figures(u)
        move(0, -f.cost, "works " .. u.id)
        owned[u.n] = f
    end
    for t = 1, periods do
        if t == works + 1 then
            for _, u in ipairs(p.units) do
                if plan[u.n] == "sell" and owned[u.n] then
                    move(t, owned[u.n].value, "sold " .. u.id)
                    owned[u.n] = nil
                end
            end
        end
        if t > works then
            local rent = 0
            for _, u in ipairs(p.units) do
                if owned[u.n] and (plan[u.n] or "let") == "let" then rent = rent + owned[u.n].net_rent end
            end
            if rent > 0 then move(t, rent, "rent") end
        end
    end
    local equity = 0
    for _, f in pairs(owned) do equity = equity + f.value end
    return { cash = cash, low = low, equity = equity, worth = cash + equity, steps = steps }
end

-- KEPT AS TEXT --------------------------------------------------------------------------------------------
-- One line per project, for a save block or a file: "1;building;floor;area;next;n:area:fit:state,..."
function D.encode(p)
    local units = {}
    for i, u in ipairs(p.units) do units[i] = string.format("%d:%g:%s:%s", u.n, u.area, u.fit, u.state) end
    return table.concat({ tostring(D.FORMAT), p.building, p.floor, string.format("%g", p.area), tostring(p.next or 1),
        table.concat(units, ",") }, ";")
end

local STATES = { planned = true, built = true, sold = true, let = true }

-- The project back, or nil and why. A line that cannot be read gives nothing: never half a project.
function D.decode(text)
    if type(text) ~= "string" or #text > 4096 then return nil, "bad_text" end
    local f = {}
    for piece in (text .. ";"):gmatch("([^;]*);") do f[#f + 1] = piece end
    if #f ~= 6 or f[1] ~= tostring(D.FORMAT) then return nil, "bad_format" end
    local p, why = D.project(f[2], f[3], tonumber(f[4]))
    if not p then return nil, why end
    local nxt = tonumber(f[5])
    if not (whole(nxt) and nxt >= 1) then return nil, "bad_next" end
    local seen = {}
    if f[6] ~= "" then
        for piece in (f[6] .. ","):gmatch("([^,]*),") do
            local n, area, fit, state = piece:match("^(%d+):([%d%.]+):(%a+):(%a+)$")
            n, area = tonumber(n), tonumber(area)
            if not (n and whole(n) and n >= 1 and not seen[n] and area and D.RATES.fit[fit] ~= nil and STATES[state]) then
                return nil, "bad_unit"
            end
            if area < D.RATES.small or area > D.RATES.large or #p.units >= D.MAX_UNITS then return nil, "bad_unit" end
            seen[n] = true
            p.units[#p.units + 1] = { n = n, id = D.unit_id(p, n), area = area, fit = fit, name = "Home " .. n, state = state }
            if n >= nxt then return nil, "bad_next" end
        end
    end
    if D.free(p) < -1e-6 then return nil, "over_area" end
    p.next = nxt
    return p
end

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

local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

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

-- WORKS: what a change costs ---------------------------------------------------------------------------------
-- A change: { w, d (a larger room), finish = { walls, floor, ceiling, light } (only what changes), windows (text; "" takes
-- them all away), partition (letter: every partition gets that finish), door (id: every opening without a door
-- gets one, when it fits), walls (a whole new layout, as vcl_architect) }.
-- Returns it cleaned, or nil and a code: no_change, bad_size, too_small, too_large, bad_finish, bad_windows,
-- bad_partition, bad_door, bad_walls.
function D.change(raw)
    if type(raw) ~= "table" then return nil, "no_change" end
    local c, any = {}, false
    if raw.w ~= nil or raw.d ~= nil then
        local room, why = Remote.custom(raw.w, raw.d)
        if not room then return nil, why end
        c.w, c.d, any = room.w, room.d, true
    end
    if raw.finish ~= nil then
        if type(raw.finish) ~= "table" then return nil, "bad_finish" end
        for _, k in ipairs(Finish.KINDS) do
            local id = raw.finish[k]
            if id ~= nil then
                if type(id) ~= "string" or not Finish.get(k, id) then return nil, "bad_finish" end
                c.finish, any = c.finish or {}, true
                c.finish[k] = id
            end
        end
    end
    if raw.windows ~= nil then
        if type(raw.windows) ~= "string" then return nil, "bad_windows" end
        local rows = 0
        for _ in raw.windows:gmatch("[^;]+") do rows = rows + 1 end
        if #Windows.parse(raw.windows) ~= rows then return nil, "bad_windows" end
        c.windows, any = Windows.clean(raw.windows) or "", true
    end
    if raw.partition ~= nil then
        if type(raw.partition) ~= "string" or #raw.partition ~= 1 or not Architect.STYLES:find(raw.partition, 1, true) then
            return nil, "bad_partition"
        end
        c.partition, any = raw.partition, true
    end
    if raw.door ~= nil then
        if type(raw.door) ~= "string" or not InnerDoors.model(raw.door) then return nil, "bad_door" end
        c.door, any = raw.door, true
    end
    if raw.walls ~= nil then
        if type(raw.walls) ~= "table" or #raw.walls > Architect.MAX_WALLS then return nil, "bad_walls" end
        c.walls, any = {}, true
        for i, w in ipairs(raw.walls) do
            local ok, good = pcall(Architect.check, w)
            if not (ok and good) then return nil, "bad_walls" end
            c.walls[i] = Architect.normalize(w)
        end
    end
    if not any then return nil, "no_change" end
    return c
end

-- The finish of the home once the change is made (for the estimate, and for the host that applies it).
function D.merge_finish(now, change)
    local f = {}
    for k, v in pairs(Finish.clean(now) or {}) do f[k] = v end
    for k, v in pairs(change.finish or {}) do f[k] = v end
    if change.windows ~= nil then f.windows = change.windows ~= "" and change.windows or nil end
    return Finish.clean(f)
end

-- The partitions once the change is made: the list, and how many doors were put in. room = { w, d }. holes: a table kept
-- between two calls on the same walls, optional (an opening is only measured once).
function D.new_walls(walls, change, room, holes)
    local out, added, seen = {}, 0, 0
    for i, w in ipairs(change.walls or walls or {}) do
        w = Architect.normalize(w)
        if change.partition then w.style = change.partition end
        out[i] = w
    end
    if change.door then
        local leaf = InnerDoors.model(change.door)
        for i, w in ipairs(out) do
            for j, o in ipairs(w.openings) do
                seen = seen + 1
                if not o.door and leaf and seen <= D.MAX_DOORS then
                    local key = i .. ":" .. j .. ":" .. w.style
                    local hole = holes and holes[key] or InnerDoors.hole(w, j, room)
                    if holes then holes[key] = hole end
                    if hole and InnerDoors.fit(leaf, hole) then
                        o.door = Architect.door({ model = change.door })
                        added = added + 1
                    end
                end
            end
        end
    end
    return out, added
end

local function wall_key(w)
    local t = { string.format("%.2f,%.2f,%.2f,%.2f,%.2f,%s", w.x1, w.y1, w.x2, w.y2, w.z, w.style) }
    for _, o in ipairs(w.openings) do t[#t + 1] = string.format("%.2f,%.2f", o.at, o.width) end
    return table.concat(t, ";")
end

local function partition_rate(style)
    local P = D.WORKS.partition
    return P[style] or (Architect.BARE:find(style, 1, true) and P.bare) or P.other
end

-- What passing from one set of openings to another costs: new ones made, old ones closed, a dress changed.
local function window_cost(old, new)
    local R, left, made, cost = D.WORKS.window, {}, 0, 0
    for _, o in ipairs(Windows.parse(old)) do left[string.format("%s%.2f%s", o.wall, o.at, o.kind)] = o.dress end
    for _, o in ipairs(Windows.parse(new)) do
        local key, k = string.format("%s%.2f%s", o.wall, o.at, o.kind), Windows.KINDS[o.kind]
        if left[key] then
            if left[key] ~= o.dress then cost, made = cost + R.dress, made + 0.2 end
            left[key] = nil
        else
            cost, made = cost + (k.glass and k.glass * R.pane or R[o.kind] or R.w), made + 1
        end
    end
    for _ in pairs(left) do cost, made = cost + R.close, made + 0.5 end
    return cost, made
end

-- The estimate of a change before it is made. Returns { change, cost, days, lines = { { what, cost }, ... }, now, after
-- (two valuations), gain (market value, an estimate) }, or nil and a code: those of D.change, and
--   bad_home ; fixed (this home is not a room of ours: its size and its materials cannot be changed) ;
--   smaller (a room is only ever enlarged: what stands in it must stay inside) ; no_walls (its partitions cannot be
--   read) ; outside (a partition leaves the room) ; no_change (it is already like that).
function D.estimate(home, facts, raw, holes)
    if not sound(home) then return nil, "bad_home" end
    local c, why = D.change(raw)
    if not c then return nil, why end
    local g, R = D.digest(home, facts), D.WORKS
    if (c.w or c.finish or c.windows) and not home.remote then return nil, "fixed" end
    if (c.walls or c.partition or c.door) and not g.has_walls then return nil, "no_walls" end
    local w, d, price = home.w, home.d, home.price
    local lines, days, total = {}, 0, 0
    local function line(what, cost, time)
        if cost <= 0 then return end
        cost = max(R.least, ceil(cost / R.step - 1e-9) * R.step)
        lines[#lines + 1] = { what = what, cost = cost }
        total, days = total + cost, days + time
    end
    if c.w then
        if c.w < w - 1e-6 or c.d < d - 1e-6 then return nil, "smaller" end
        if home.outdoor and (c.w > w + 1e-6 or c.d > d + 1e-6) then return nil, "fixed" end
        local more = Remote.price({ w = c.w, d = c.d }) - Remote.price({ w = w, d = d })
        line(string.format("Room %g x %g m", c.w, c.d), more, 3 + (c.w * c.d - w * d) / 6)
        w, d, price = c.w, c.d, home.price + max(0, more)
    end
    local before, f = g.finish or {}, c.finish or {}
    if f.walls and f.walls ~= before.walls then
        local row = Finish.get("walls", f.walls)
        local around = 2 * (w + d) * Finish.HEIGHT
        local cost = row.slab and around * of(R.slab, row.slab) or around * R.paint
        if row.back then cost = cost + w * Finish.HEIGHT * of(R.slab, row.back) end
        line("Walls: " .. row.name, cost, 1 + around / 60)
    end
    if f.floor and f.floor ~= before.floor then
        line("Floor: " .. Finish.get("floor", f.floor).name, w * d * of(R.floor, f.floor), 1 + w * d / 40)
    end
    if f.ceiling and f.ceiling ~= before.ceiling then
        line("Ceiling: " .. Finish.get("ceiling", f.ceiling).name, w * d * of(R.ceiling, f.ceiling), 0.5 + w * d / 80)
    end
    if f.light and f.light ~= before.light then
        line("Light: " .. Finish.get("light", f.light).name, w * d * of(R.light, f.light), 0.5 + w * d / 80)
    end
    if c.windows ~= nil or c.w then
        local text = c.windows ~= nil and c.windows or before.windows or ""
        local _, bad = Windows.fit(text, w, d)
        if bad > 0 then
            -- Openings that already did not fit are not the fault of this change.
            local _, was = Windows.fit(before.windows or "", home.w, home.d)
            if c.windows ~= nil or bad > was then return nil, "bad_windows" end
        end
        if c.windows ~= nil then
            local cost, made = window_cost(before.windows, text)
            line("Windows", cost, 0.5 + made * 0.75)
        end
    end
    local walls = g.walls
    if c.walls or c.partition or c.door then
        local room = w and { w = w, d = d } or nil
        if c.walls and home.remote then
            for _, p in ipairs(c.walls) do
                for _, q in ipairs({ { p.x1, p.y1 }, { p.x2, p.y2 } }) do
                    if math.abs(q[1]) > w / 2 + 0.3 or q[2] < -0.3 or q[2] > d + 0.3 then return nil, "outside" end
                end
            end
        end
        walls = D.new_walls(g.walls, c, room, holes)
        local old, build, metres, gone, doors, leaves = {}, 0, 0, 0, 0, 0
        for _, p in ipairs(g.walls) do old[wall_key(p)] = p end
        for _, p in ipairs(walls) do
            local key = wall_key(p)
            local same = old[key]
            if not same then
                build, metres = build + solid(p) * partition_rate(p.style), metres + solid(p)
            end
            for i, o in ipairs(p.openings) do
                local had = same and same.openings[i].door
                if o.door and not (had and had.model == o.door.model) then
                    doors, leaves = doors + of(R.door, o.door.model), leaves + 1
                end
            end
            old[key] = nil
        end
        for _, p in pairs(old) do gone = gone + solid(p) end
        line("Partitions taken down", gone * R.demolish, gone / 20)
        line("Partitions", build, 1 + metres / 6)
        line(leaves == 1 and "1 inner door" or leaves .. " inner doors", doors, 0.25 * leaves)
    end
    if total <= 0 then return nil, "no_change" end
    local h2, g2 = {}, {}
    for k, v in pairs(home) do h2[k] = v end
    for k, v in pairs(g) do g2[k] = v end
    h2.w, h2.d, h2.price = w, d, price
    if c.w then h2.area = w * d end
    g2.finish = D.merge_finish(g.finish, c)
    g2.windows, g2.glazing = glazed(g2.finish and g2.finish.windows, w, d)
    if walls ~= g.walls then
        g2.walls = walls
        D.count_walls(g2)
    end
    local now, after = D.valuation(home, g), D.valuation(h2, g2)
    return { change = c, cost = total, days = max(1, min(D.MAX_DAYS, ceil(days - 1e-9))), lines = lines, now = now, after = after,
        gain = after.market - now.market }
end

-- A few words for a change, short enough for a line.
function D.describe(c)
    local t = {}
    if c.w then t[#t + 1] = string.format("room %g x %g m", c.w, c.d) end
    if c.finish then
        local look
        for _, l in ipairs(Finish.LOOKS) do
            local same = true
            for _, k in ipairs(Finish.KINDS) do if c.finish[k] ~= l.finish[k] then same = false end end
            if same then look = l.name .. " look" end
        end
        t[#t + 1] = look or "new materials"
    end
    if c.windows ~= nil then t[#t + 1] = c.windows == "" and "windows closed" or "windows" end
    if c.walls then t[#t + 1] = "new partitions"
    elseif c.partition then
        local p = Finish.partition(c.partition)
        t[#t + 1] = "partitions: " .. (p and p.name or "site panel " .. c.partition)
    end
    if c.door then t[#t + 1] = "inner doors" end
    local text = table.concat(t, ", ")
    return clip(text:sub(1, 1):upper() .. text:sub(2))
end

-- WORKS: kept with the home ----------------------------------------------------------------------------------
-- 1|number|state|left|total|cost|paying|before|due|w|d|finish|windows|partition|door|walls|check
-- left, total: hundredths of a day. finish: "walls,floor,ceiling,light", "-" for what stays. windows: empty = they stay,
-- "0" = taken away. check: over all that is before it, so that a damaged amount is never paid back.
-- State:  paying   the debit was asked, the answer is not written
--         active   paid, under way            ready    done, waiting to be put in the home
--         refund   cancelled, `due` is still to be paid back      backing  that credit was asked, no answer written
--         unsure / unsure_back                an interrupted debit / credit the player has to settle
local STATE = { paying = true, active = true, ready = true, refund = true, backing = true, unsure = true, unsure_back = true }

local function checksum(text)
    local s = 7
    for i = 1, #text do s = (s * 31 + text:byte(i)) % 1000003 end
    return s
end

local function walls_text(walls)
    if not walls then return "" end
    if #walls == 0 then return "0" end
    local text = Architect.encode({ props = { x = { walls = walls } } })
    return text and text:sub(3) or nil
end

function D.encode_job(j)
    local c, f = j.change, nil
    if c.finish then
        f = {}
        for i, k in ipairs(Finish.KINDS) do f[i] = c.finish[k] or "-" end
    end
    local function n(v) return string.format("%d", v) end
    local text = table.concat({ "1", n(j.uid), j.state, n(max(0, ceil(j.left * 100))), n(ceil(j.total * 100)), n(j.cost), n(j.paying), n(j.before), n(j.due),
        c.w and string.format("%g", c.w) or "", c.d and string.format("%g", c.d) or "", f and table.concat(f, ",") or "",
        c.windows == "" and "0" or c.windows or "", c.partition or "", c.door or "", walls_text(c.walls) or "" }, "|")
    return text .. "|" .. checksum(text)
end

function D.decode_job(text)
    if type(text) ~= "string" or #text > Core.DATA_VALUE then return nil, "damaged" end
    local body, check = text:match("^(.*)|(%d+)$")
    if not body or tonumber(check) ~= checksum(body) then return nil, "damaged" end
    local p = {}
    for piece in (body .. "|"):gmatch("([^|]*)|") do p[#p + 1] = piece end
    if #p ~= 16 or p[1] ~= "1" or not STATE[p[3]] then return nil, "damaged" end
    local v = {}
    for _, i in ipairs({ 2, 4, 5, 6, 7, 8, 9 }) do
        v[i] = tonumber(p[i])
        if not whole(v[i]) then return nil, "damaged" end
    end
    local j = { uid = v[2], state = p[3], left = v[4] / 100, total = v[5] / 100, cost = v[6], paying = v[7], before = v[8], due = v[9] }
    if j.cost < 1 or j.total <= 0 or j.total > D.MAX_DAYS or j.left > j.total or j.paying > j.cost or j.due > j.cost
        or j.state == "paying" and j.paying ~= j.cost or (j.state == "backing" or j.state == "unsure_back") and j.paying < 1
        or j.state == "refund" and j.due < 1 then
        return nil, "damaged"
    end
    local raw = { w = tonumber(p[10]), d = tonumber(p[11]), partition = p[14] ~= "" and p[14] or nil, door = p[15] ~= "" and p[15] or nil }
    if p[12] ~= "" then
        raw.finish = {}
        local i = 0
        for id in p[12]:gmatch("[^,]+") do
            i = i + 1
            if i > #Finish.KINDS then return nil, "damaged" end
            if id ~= "-" then raw.finish[Finish.KINDS[i]] = id end
        end
    end
    if p[13] ~= "" then raw.windows = p[13] == "0" and "" or p[13] end
    if p[16] == "0" then
        raw.walls = {}
    elseif p[16] ~= "" then
        local ok, doc = pcall(Architect.decode, "x\t" .. p[16])
        if not ok or not doc then return nil, "damaged" end
        raw.walls = doc.props.x.walls
    end
    j.change = D.change(raw)
    if not j.change then return nil, "damaged" end
    return j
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
    self.known, self.prices, self.at, self.study, self.serial = {}, {}, 0, nil, 0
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
    self.known, self.study, self.pages, self.said = {}, nil, {}, {}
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
local function key_of(self, home)
    local ver = ""
    if self.version then
        local ok, v = pcall(self.version, home.id)
        ver = ok and tostring(v) or "?"
    end
    return table.concat({ ver, home.price, tostring(home.w), tostring(home.d) }, "|")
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

local function look_into(self)
    local s = self.study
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
    local ids = self.core:owned()
    if #ids == 0 then return end
    self.at = self.at % #ids + 1
    local id = ids[self.at]
    local home, why = self:home(id)
    if not home then
        if not self.said[id] then
            self.said[id] = true
            self.log("VCL|DEV|BAD_HOME|" .. tostring(id) .. "|" .. tostring(why))
        end
        return
    end
    local k, key = self.known[id], key_of(self, home)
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

-- { name, change, cost, days, lines, level, score, gain } of every ready-made change, and true once the list is complete.
function Dev:offers(id)
    local k = self.known[id]
    if not k then return {}, false end
    local out = {}
    for i, o in ipairs(k.offers) do
        local lines = {}
        for cost, what in string.gmatch(o.lines, "([^|\n]+)|([^\n]*)") do lines[#lines + 1] = { what = what, cost = tonumber(cost) } end
        out[i] = billed(self, { name = o.name, change = o.change, cost = o.cost, days = o.days, lines = lines, level = o.level,
            score = o.score, gain = o.gain })
    end
    return out, k.at > #k.ideas
end

function Dev:estimate(id, change)
    local home, why = self:home(id)
    if not home then return nil, why end
    local k = self.known[id]
    if not k then return nil, "not_studied" end
    if k.key ~= key_of(self, home) then return nil, "changed" end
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

function Dev:job(id)
    local j = self.jobs[id]
    if not j or j.drop then return nil end
    return { id = id, uid = j.uid, state = j.state, name = D.describe(j.change), cost = j.cost, due = j.due, paying = j.paying,
        left = j.left, total = j.total, done = floor(100 * (1 - j.left / j.total) + 0.5), refused = j.refused, change = j.change }
end

function Dev:list()
    local out = {}
    for id in pairs(self.jobs) do out[#out + 1] = self:job(id) end
    table.sort(out, function(a, b) return a.uid < b.uid or a.uid == b.uid and a.id < b.id end)
    return out
end

-- Gives money back: `due` through the journal. Returns what the bank took.
local function pay_back(self, id, j)
    local amount, before = j.due, balance_of(self)
    j.state, j.paying, j.due, j.before = "backing", amount, 0, before > 0 and before or 0
    if not write(self, id, j) then              -- nothing is asked of the bank until the intent is on disk
        j.state, j.paying, j.due, j.before, j.wait = "refund", 0, amount, 0, D.RETRY
        write(self, id, j)
        return 0
    end
    local ok, got = pcall(self.core.bank.credit, amount)
    got = ok and num(got) and max(0, min(amount, got)) or 0
    j.paying, j.before = 0, 0
    if got > 0 then
        spent(self, id, got, "U")
        self.log("VCL|DEV|REFUND|" .. id .. "#" .. j.uid .. "|" .. got .. "|waiting=" .. (amount - got))
    end
    if got < amount then
        j.state, j.due, j.wait = "refund", amount - got, D.RETRY
        write(self, id, j)
    else
        forget(self, id)
    end
    return got
end

-- Orders works in a home the player owns. expected: the cost he was shown (optional): another cost is refused.
-- Returns true and the job, or false and a code: those of the estimate, and not_ready, not_owned, already, damaged,
-- too_many, let, changed, not_studied, insufficient (second value: what is missing), no_room (the save block is full),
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

-- What cancelling would give back now: a share of what is left to do; everything when the home refused the works.
function Dev:refund_of(id)
    local j = self.jobs[id]
    if not j or j.state ~= "active" and j.state ~= "ready" then return nil end
    if j.refused then return j.cost end
    return min(j.cost, floor(j.cost * D.CANCEL * max(0, j.left) / j.total))
end

-- What to add to the question before a sale, or nil: works that are paid for go with the home.
function Dev:warning(id)
    local j = self:job(id)
    if not j then return nil end
    if j.state == "refund" then return "A refund of " .. money(j.due or 0) .. " for works here still waits: it is paid to you all the same." end
    if j.state == "unsure" or j.state == "unsure_back" then
        return "A payment for works here is still to be checked: do that first, it is forgotten with the sale."
    end
    return "Works are under way here (" .. money(j.cost) .. "): they are lost with the sale. Cancel them first to get a part back."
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

-- The player's answer about an interrupted payment. moved = true: BuckMe shows it. Returns true, or false and a code.
function Dev:resolve(id, moved)
    if not idle(self) then return false, "not_ready" end
    local j = self.jobs[id]
    if not j or j.state ~= "unsure" and j.state ~= "unsure_back" then return false, "none" end
    local debit = j.state == "unsure"
    self.log("VCL|DEV|VERIFIED|" .. id .. "#" .. j.uid .. "|" .. (debit and "debit" or "credit") .. "|moved=" .. tostring(moved == true))
    if debit and moved then
        j.state, j.paying, j.before = "active", 0, 0
        spent(self, id, j.cost, "W")
        write(self, id, j)
    elseif not debit and not moved then
        j.state, j.due, j.paying, j.before, j.wait = "refund", j.paying, 0, 0, 0      -- asked again by the normal path
        write(self, id, j)
    else
        if not debit then spent(self, id, j.paying, "U") end
        forget(self, id)
    end
    return true
end

-- Throws away a record of works that cannot be read. No money moves.
function Dev:clear(id)
    if not idle(self) then return false, "not_ready" end
    if not self.damaged[id] then return false, "none" end
    self.damaged[id] = nil
    write(self, id, nil)
    self.log("VCL|DEV|CLEARED|" .. id)
    return true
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

local function work(self, id, j, dt, days)
    if j.asked then                             -- the bank did not answer when the save was read
        j.asked = j.asked + (num(dt) and dt or 0)
        local bal = balance_of(self)
        if bal < 0 and j.asked < D.ASK then return end
        settle(self, id, j, bal)
    end
    if j.wait and j.wait > 0 then j.wait = j.wait - (num(dt) and dt or 0) end
    if j.drop then
        if idle(self) then forget(self, id) end
        return
    end
    if j.state == "active" then
        local before = j.left
        j.left = max(0, j.left - days)
        if j.left <= 0 then
            j.state, j.dirty = "ready", true
        elseif ceil(j.left) ~= ceil(before) then
            j.dirty = true                      -- written once a day: a reload loses one day of works at most
        end
    end
    if j.state == "ready" and (j.wait or 0) <= 0 and idle(self) then
        local ok, done, code = false, false, "no_port"
        if self.apply then ok, done, code = pcall(self.apply, id, j.change) end
        if ok and done == true then
            self.log("VCL|DEV|DONE|" .. id .. "#" .. j.uid .. "|" .. D.describe(j.change))
            -- Told before the job is forgotten: cut in between, it is told again, and those who listen take that.
            if self.on_done then
                local okD, errD = pcall(self.on_done, id, j.change, j.cost)
                if not okD then self.log("VCL|DEV|ERROR|on_done|" .. tostring(errD)) end
            end
            -- Counted in the same write as the end of the job.
            if self.rentals and self.rentals.count_money then self.rentals:count_money(0, j.cost) end
            forget(self, id)
            self.fresh = self.fresh + 1
            self.notify("Works finished at " .. name_of(self, id) .. ": " .. D.describe(j.change) .. ".")
            return
        end
        j.wait = D.RETRY
        code = ok and code or (self.apply and done) or code
        if not (ok and code == "later") then
            if not j.refused then self.log("VCL|DEV|REFUSED|" .. id .. "#" .. j.uid .. "|" .. tostring(code)) end
            j.refused = tostring(code)
        end
        if not j.told then
            j.told = true
            self.fresh = self.fresh + 1
            self.notify(name_of(self, id) .. (j.refused and ": the works cannot be finished. Cancel them for a full refund."
                or ": the works are done. They show once the home is empty."))
        end
    end
    if j.state == "refund" and (j.wait or 0) <= 0 and idle(self) then
        pay_back(self, id, j)
        return
    end
    if j.dirty and idle(self) then write(self, id, j) end
end

-- The pages of the homes are kept while a menu asks for them, and let go this many seconds after.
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
    local ids = {}
    for id in pairs(self.jobs) do ids[#ids + 1] = id end
    if #ids > 1 then table.sort(ids) end
    for _, id in ipairs(ids) do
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
        if not c.state.owned[id] then self.known[id], self.pages[id] = nil, nil end
    end
    look_into(self)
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
    function p.version(id)
        local things, arch, h = parts(id)
        return table.concat({ things and (things.state .. things:version(id)) or "-", arch and (arch.status .. arch:version(id)) or "-",
            h and Finish.text(h.finish) or "-" }, "/")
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

-- BUILDINGS AND PORTFOLIO --------------------------------------------------------------------------------------
local function building_of(self, home)
    -- (an old id and the address that holds it now are one building)
    local site = home.site and (Buildings.main(home.site) or home.site)
    if not site then return "other", "Homes at other doors", nil end
    local b = self.names[site]
    if b == nil then
        b = Buildings.get(site) or false        -- a long list: looked up once
        self.names[site] = b
    end
    return site, b and b.name or home.name, b and #b.doors or nil
end

-- One row per building where the player owns a home, most valuable first: { id, name, doors, units, let, occupancy, value
-- (market, estimate), resale (real), rent (coming in per period), potential (everything let), charges, bonus, net_year,
-- yield, best, worst (valuations; nil with one home), homes = { valuation, ... } }.
-- bonus: the share of the charges saved by looking after several homes in one place. It moves no money.
function Dev:buildings()
    local rows, by = {}, {}
    for _, id in ipairs(self.core:owned()) do
        local home = self:home(id)
        local v = home and self:value(id)
        if v then
            local key, name, doors = building_of(self, home)
            local b = by[key]
            if not b then
                b = { id = key, name = name, doors = doors, units = 0, let = 0, value = 0, resale = 0, rent = 0, potential = 0, charges = 0,
                    base = 0, kept = 0, homes = {} }
                by[key], rows[#rows + 1] = b, b
            end
            b.units, b.homes[#b.homes + 1] = b.units + 1, v
            b.value, b.resale, b.potential = b.value + v.market, b.resale + (v.resale or 0), b.potential + v.rent
            b.charges, b.base = b.charges + v.charges, b.base + v.base
            b.kept = b.kept + dollars(v.rent_year * (1 - v.vacancy))
            if v.let then
                b.let = b.let + 1
                if not home.lease.paused then b.rent = b.rent + v.rent end
            end
        end
    end
    for _, b in ipairs(rows) do
        b.bonus = b.id ~= "other" and min(D.BONUS.most, D.BONUS.each * (b.units - 1)) or 0
        b.charges = dollars(b.charges * (1 - b.bonus))
        b.net_year = b.kept - b.charges
        b.yield = b.base > 0 and b.net_year / b.base or 0
        b.occupancy = floor(100 * b.let / b.units + 0.5)
        if b.units > 1 then
            table.sort(b.homes, function(x, y) return x.net > y.net or x.net == y.net and x.id < y.id end)
            b.best, b.worst = b.homes[1], b.homes[#b.homes]
        end
    end
    table.sort(rows, function(x, y) return x.value > y.value or x.value == y.value and x.id < y.id end)
    return rows
end

local function plural(n, one) return n .. " " .. one .. (n == 1 and "" or "s") end

-- The whole portfolio: totals, one row per building, and lines ready to be shown (never longer than D.LINE).
function Dev:dashboard()
    local t = { homes = 0, let = 0, value = 0, resale = 0, paid = 0, rent = 0, potential = 0, charges = 0, net_year = 0, yield = 0,
        occupancy = 0, works = 0, works_cost = 0, buildings = self:buildings(), lines = {} }
    for _, b in ipairs(t.buildings) do
        t.homes, t.let, t.value, t.resale, t.paid = t.homes + b.units, t.let + b.let, t.value + b.value, t.resale + b.resale, t.paid + b.base
        t.rent, t.potential, t.charges, t.net_year = t.rent + b.rent, t.potential + b.potential, t.charges + b.charges, t.net_year + b.net_year
        b.lines = { clip(b.name), clip(plural(b.units, "home") .. ", " .. b.let .. " let, net " .. percent(b.yield)) }
    end
    if t.homes > 0 then t.occupancy = floor(100 * t.let / t.homes + 0.5) end
    if t.paid > 0 then t.yield = t.net_year / t.paid end
    for _, j in ipairs(self:list()) do t.works, t.works_cost = t.works + 1, t.works_cost + j.cost end
    local l = t.lines
    if t.homes == 0 then
        l[1] = "No home yet"
        return t
    end
    l[1] = clip(plural(t.homes, "home") .. " in " .. plural(#t.buildings, "place"))
    l[2] = clip("Worth " .. money(t.value) .. " (est.)")
    l[3] = clip("Sold today " .. money(t.resale))
    l[4] = clip("Let " .. t.let .. " of " .. t.homes .. " (" .. t.occupancy .. " %)")
    l[5] = clip("Rent " .. money(t.rent) .. " a month")
    l[6] = clip("Charges " .. money(t.charges) .. "/yr (est.)")
    l[7] = clip("Net yield " .. percent(t.yield) .. " (est.)")
    if t.works > 0 then l[8] = clip("Works in " .. plural(t.works, "home")) end
    return t
end

-- PAGES ---------------------------------------------------------------------------------------------------------
-- Plain data: { title, rows }, a row being { kind = "info", label, value } | { kind = "action", label, run, ask = { title,
-- body } } | { kind = "page", key, label, page }. run() does it and returns what to say. D.render hands them to the menu
-- library or to the phone app, which offer the same calls (see vcl_menu).
local function info(label, value) return { kind = "info", label = label, value = clip(value) } end

D.SAY = {
    not_ready = "Not possible right now. Try again in a moment.",
    not_owned = "This home is not yours.",
    already = "Works are already under way in this home.",
    damaged = "The record of the last works cannot be read. Clear it first.",
    too_many = "Your builders are busy: " .. D.MAX_JOBS .. " works at a time.",
    let = "This home is rented or up for rent: end that first.",
    unseen = "Go to this home and open its door once, then order works.",
    changed = "The home has changed since this estimate. Look again.",
    not_studied = "This home is being looked at. Try again in a moment.",
    insufficient = "Not enough money on BuckMe. Nothing was taken.",
    no_room = "The save has no room left for these works. Nothing was taken.",
    save_failed = "The save could not be written. What was taken is given back.",
    bank_busy = "The bank is not answering right now. Nothing was taken.",
    bank_error = "The bank gave a wrong answer. What it took is given back.",
    verify_first = "A payment must be checked first.",
    fixed = "The rooms of this home cannot be changed.",
    smaller = "A room can only be made larger.",
    outside = "These partitions leave the room.",
    bad_windows = "These windows do not fit this room.",
    no_change = "The home is already like that.",
    later = "Leave the home first, then try again.",
}
function D.say(code) return D.SAY[code] or "These works cannot be done right now." end

local function days_text(d)
    d = max(1, ceil(d))
    return plural(d, "day") .. ", " .. max(1, ceil(d * D.DAY / 60)) .. " min of play"
end

function Dev:_job_rows(id, rows)
    local j = self:job(id)
    if self.damaged[id] then
        rows[#rows + 1] = info("Works", "Record damaged")
        rows[#rows + 1] = { kind = "action", label = "Clear the damaged record", run = function()
            local ok, code = self:clear(id)
            return ok and "The damaged record is cleared." or D.say(code)
        end }
    end
    if not j then return end
    local name = name_of(self, id)
    rows[#rows + 1] = info("Works", j.name)
    if j.state == "active" then
        rows[#rows + 1] = info("Done", j.done .. " %")
        rows[#rows + 1] = info("Finished in", days_text(j.left))
    elseif j.state == "ready" then
        rows[#rows + 1] = info("Done", j.refused and "Cannot be finished" or "Shown once the home is empty")
    elseif j.state == "refund" then
        rows[#rows + 1] = info("Refund waiting", money(j.due))
    elseif j.state == "unsure" or j.state == "unsure_back" then
        local debit = j.state == "unsure"
        rows[#rows + 1] = info("Payment to verify", (debit and "- " or "+ ") .. money(j.paying))
        rows[#rows + 1] = { kind = "action", label = "BuckMe shows it", run = function()
            local ok, code = self:resolve(id, true)
            return ok and (debit and "The works are paid and go on." or "The refund is recorded.") or D.say(code)
        end }
        rows[#rows + 1] = { kind = "action", label = "BuckMe does not show it", run = function()
            local ok, code = self:resolve(id, false)
            return ok and (debit and "Nothing was taken: the works are off." or "The refund will be paid in a moment.") or D.say(code)
        end }
    end
    rows[#rows + 1] = info("Price", money(j.cost))
    local back = self:refund_of(id)
    if back then
        rows[#rows + 1] = { kind = "action", label = "Cancel, " .. money(back) .. " back",
            ask = { title = "Cancel the works?", body = name .. "\n" .. money(back) .. " of " .. money(j.cost) .. " is given back." },
            run = function()
                local ok, got, waiting = self:cancel(id)
                if not ok then return D.say(got) end
                return "The works are cancelled. " .. money(got) .. " paid to BuckMe."
                    .. (waiting > 0 and (" " .. money(waiting) .. " will follow.") or "")
            end }
    end
end

function Dev:home_page(id)
    local v, rows = self:value(id), {}
    if not v then return { title = name_of(self, id), rows = { info("Status", "No estimate right now. Try again in a moment") } } end
    self:_job_rows(id, rows)
    rows[#rows + 1] = info("Standing (est.)", v.level_name .. ", " .. v.score .. " / 100")
    rows[#rows + 1] = info("Worth (est.)", money(v.market))
    if v.resale then rows[#rows + 1] = info("Sold today", money(v.resale)) end
    rows[#rows + 1] = info(v.area_from == "room" and "Area" or "Area (est.)", floor(v.area + 0.5) .. " m2, " .. money(v.price_m2) .. "/m2")
    rows[#rows + 1] = info("Empty home", money(v.shell))
    rows[#rows + 1] = info("Furniture (est.)", v.pending and "Being valued" or (money(v.furniture) .. ", " .. plural(v.pieces, "piece")))
    rows[#rows + 1] = info("Rent a month", money(v.rent))
    rows[#rows + 1] = info("Gross yield a year", percent(v.gross))
    rows[#rows + 1] = info("Charges a year (est.)", money(v.charges))
    rows[#rows + 1] = info("Empty time (est.)", percent(v.vacancy))
    rows[#rows + 1] = info("Net yield (est.)", percent(v.net))
    if not self.jobs[id] and not self.damaged[id] then
        local offers, all = self:offers(id)
        local list = {}
        if self.rentals and self.rentals:status(id) then
            list[1] = info("Works", "End the rental first")
        else
            for _, o in ipairs(offers) do
                local price = money(o.cost)
                local body = { v.name, o.name .. ": " .. price .. ", " .. days_text(o.days) .. "." }
                for _, l in ipairs(o.lines) do body[#body + 1] = l.what .. ", " .. money(l.cost) end
                body[#body + 1] = "Standing after: " .. o.level .. ", " .. o.score .. " / 100 (estimate)."
                list[#list + 1] = { kind = "action", label = clip(o.name, D.LINE - #price - 2) .. ", " .. price,
                    ask = { title = "Order these works?", body = table.concat(body, "\n") },
                    run = function()
                        local ok, code, short = self:order(id, o.change, o.cost)
                        if ok and code.cost == 0 then return o.name .. " at " .. v.name .. ": done." end
                        if ok then return "The builders start at " .. v.name .. ". " .. price .. " paid from BuckMe." end
                        if code == "insufficient" and short then return "Not enough money on BuckMe: you are short of " .. money(short) .. "." end
                        return D.say(code)
                    end }
            end
            if not all then list[#list + 1] = info("Estimates", "Being worked out")
            elseif #list == 0 then list[1] = info("Works", "Nothing to offer here") end
        end
        rows[#rows + 1] = { kind = "page", key = "dev:order:" .. id, label = "Order works", page = { title = "Works: " .. clip(v.name, 26), rows = list } }
    end
    return { title = v.name, rows = rows }
end

-- What changes when the page of a home has to be made again.
local function stamp(self, id)
    local k, j, home = self.known[id], self.jobs[id], self:home(id)
    local l = home and home.lease
    return table.concat({ k and k.serial or 0, j and (j.uid .. j.state .. ceil(j.left * 10) .. "," .. j.due .. tostring(j.refused) .. tostring(j.drop)) or "-",
        tostring(self.damaged[id]), home and (home.rent .. "," .. home.price .. "," .. tostring(home.paid) .. "," .. home.name) or "-",
        l and (l.state .. l.satisfaction .. "," .. l.condition) or "-" }, "|")
end

function Dev:page()
    local d, rows = self:dashboard(), {}
    if d.homes == 0 then return { title = "Development", rows = { info("Homes", "None yet") } } end
    rows[1] = info("Homes", d.homes .. ", " .. d.let .. " let (" .. d.occupancy .. " %)")
    rows[2] = info("Worth (est.)", money(d.value))
    rows[3] = info("Sold today", money(d.resale))
    rows[4] = info("Rent a month", money(d.rent) .. " of " .. money(d.potential))
    rows[5] = info("Charges a year (est.)", money(d.charges))
    rows[6] = info("Net yield (est.)", percent(d.yield))
    if d.works > 0 then rows[7] = info("Works", plural(d.works, "home") .. ", " .. money(d.works_cost)) end
    for _, b in ipairs(d.buildings) do
        local sub = { info("Homes", b.units .. (b.doors and (" at " .. plural(b.doors, "door")) or "") .. ", " .. b.let .. " let"),
            info("Worth (est.)", money(b.value)), info("Sold today", money(b.resale)),
            info("Rent a month", money(b.rent) .. " of " .. money(b.potential)),
            info("Charges a year (est.)", money(b.charges)), info("Net yield (est.)", percent(b.yield)) }
        if b.bonus > 0 then sub[#sub + 1] = info("Several homes here", "charges - " .. floor(b.bonus * 100 + 0.5) .. " %") end
        if b.best then
            sub[#sub + 1] = info("Best yield", b.best.name)
            sub[#sub + 1] = info("Weakest yield", b.worst.name)
        end
        for _, v in ipairs(b.homes) do
            sub[#sub + 1] = { kind = "page", key = "dev:home:" .. v.id, home = v.id, label = clip(v.name .. " - " .. v.level_name) }
        end
        rows[#rows + 1] = { kind = "page", key = "dev:site:" .. b.id, label = clip(b.name .. " (" .. b.units .. ")"), page = { title = b.name, rows = sub } }
    end
    return { title = "Development", rows = rows }
end

-- Rows for a menu library. done(text): says it and closes or refreshes the menu, as vcl_menu does.
local render
local function render_rows(self, UI, page, done)
    local rows = {}
    for _, r in ipairs(page.rows) do
        local row
        if r.kind == "info" then
            row = UI.info(r.label, r.value)
        elseif r.kind == "action" then
            row = UI.action(r.label, function()
                if not r.ask then return done(r.run()) end
                UI.confirm(r.ask.title, r.ask.body, function(yes) if yes then done(r.run()) end end)
            end)
        elseif r.home then
            -- The page of a home is made again only when something in it changed.
            local drawn, now = self.drawn[UI], stamp(self, r.home)
            if not drawn then drawn = {} self.drawn[UI] = drawn end
            local had = drawn[r.home]
            if not had or had.stamp ~= now then
                had = { stamp = now, menu = render(self, UI, self:home_page(r.home), done) }
                drawn[r.home] = had
            end
            row = UI.submenu(r.label, had.menu)
        else
            row = UI.submenu(r.label, render(self, UI, r.page, done))
        end
        if r.key and UI.tag then UI.tag(row, "development", { key = r.key }) end    -- keeps the player on his page
        rows[#rows + 1] = row
    end
    return rows
end
function render(self, UI, page, done) return UI.menu(page.title, render_rows(self, UI, page, done)) end

-- One row to add to the menus: "Development". done is optional.
function Dev:row(UI, done)
    self.drawn_left = Dev.DRAWN
    done = done or function(text)
        UI.notify(text)
        if UI.close_all then UI.close_all() end
    end
    local label = "Development" .. (self.fresh > 0 and (" (" .. self.fresh .. ")") or "")
    -- Made when it is opened: the app builds its menu again every second.
    local row = UI.submenu(label, require("vcl_menu").lazy(UI, "Development", function()
        return render_rows(self, UI, self:page(), done)
    end))
    if UI.tag then UI.tag(row, "development", { key = "development" }) end
    return row
end

return D
