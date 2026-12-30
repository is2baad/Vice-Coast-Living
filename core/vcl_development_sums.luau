-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL Development, the sums: a building divided into homes, a change and what it costs (vcl_development does the rest). A module of
-- its own, let go when nothing is reckoned (vcl_memory): all is worked out once, then only when something changes.
-- Common subset of Luau and Lua 5.1.

local Remote = require("vcl_remote")
local Finish = require("vcl_finishes")
local Windows = require("vcl_windows")
local Architect = require("vcl_architect")
local InnerDoors = require("vcl_inner_doors")
local D = require("vcl_development")
local ceil, max, min = math.ceil, math.max, math.min
local num, dollars, clip, of, glazed, solid, sound = D.num, D.dollars, D.clip, D.of, D.glazed, D.solid, D.sound
local whole = D.whole
local S = {}

local function id_ok(s) return type(s) == "string" and s:match("^[a-z0-9][a-z0-9_%-%.]*$") ~= nil and #s <= 48 end

-- A project: one floor (or volume) of one building.
--   building, floor   their ids ("sample_tower_z3", "f1")
--   area              m2 of the raw volume
--   units             the homes it is divided into (see add_unit)
function S.project(building, floor, area)
    if not id_ok(building) then return nil, "bad_building" end
    if not id_ok(floor) then return nil, "bad_floor" end
    if not (num(area) and area >= D.RATES.small and area <= 20000) then return nil, "bad_area" end
    return { format = D.FORMAT, building = building, floor = floor, area = area, units = {} }
end

-- What the raw volume costs to buy.
function S.land_cost(p) return dollars(p.area * D.RATES.price * D.RATES.shell) end

-- The area still free to divide: the floor, less what corridors and walls take, less the homes already drawn.
function S.usable(p) return p.area * (1 - D.RATES.common) end
function S.free(p)
    local used = 0
    for _, u in ipairs(p.units) do used = used + u.area end
    return D.usable(p) - used
end

function S.unit_id(p, n) return p.building .. "." .. p.floor .. ".u" .. n end

-- One more home in the project. opts = { area = m2, fit = "none|basic|standard|luxury", name = }.
-- Returns the unit, or nil and a code: full, too_small, too_large, no_room, bad_fit.
function S.add_unit(p, opts)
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
function S.remove_unit(p, n)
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
function S.split_evenly(p, count, fit)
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
function S.unit_figures(u)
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
function S.budget(p)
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
function S.simulate(p, opts)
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
function S.encode(p)
    local units = {}
    for i, u in ipairs(p.units) do units[i] = string.format("%d:%g:%s:%s", u.n, u.area, u.fit, u.state) end
    return table.concat({ tostring(D.FORMAT), p.building, p.floor, string.format("%g", p.area), tostring(p.next or 1),
        table.concat(units, ",") }, ";")
end

local STATES = { planned = true, built = true, sold = true, let = true }

-- The project back, or nil and why. A line that cannot be read gives nothing: never half a project.
function S.decode(text)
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

-- WORKS: what a change costs ---------------------------------------------------------------------------------
-- A change: { w, d (a larger room), finish = { walls, floor, ceiling, light } (only what changes), windows (text; "" takes
-- them all away), partition (letter: every partition gets that finish), door (id: every opening without a door
-- gets one, when it fits), walls (a whole new layout, as vcl_architect) }.
-- Returns it cleaned, or nil and a code: no_change, bad_size, too_small, too_large, bad_finish, bad_windows,
-- bad_partition, bad_door, bad_walls.
function S.change(raw)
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
function S.merge_finish(now, change)
    local f = {}
    for k, v in pairs(Finish.clean(now) or {}) do f[k] = v end
    for k, v in pairs(change.finish or {}) do f[k] = v end
    if change.windows ~= nil then f.windows = change.windows ~= "" and change.windows or nil end
    return Finish.clean(f)
end

-- The partitions once the change is made: the list, and how many doors were put in. room = { w, d }. holes: a table kept
-- between two calls on the same walls, optional (an opening is only measured once).
function S.new_walls(walls, change, room, holes)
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
function S.estimate(home, facts, raw, holes)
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
function S.describe(c)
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

return require("vcl_memory").page("vcl_development_sums", S)
