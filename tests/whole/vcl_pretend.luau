-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- A pretend game under the whole of vcl.luau (tests/run.py puts it there): objects, cars, the ground, and little else, light in
-- memory. The test tells it what to do by the event "pretend". Only for vcl_budget.test.luau: nothing of the real game is shown by it.
local Fake = require("vcl_garage_world")
local W = Fake.new({ floor = 2, many = 60, decor = false, models = setmetatable({}, { __index = function(_, k) return type(k) == "string" and (k:find("^0x") ~= nil) end }) })
local S = { W = W, n = 0 }
local F = W.F
local ZERO = string.rep("\0", 16)
local by, slots = {}, {}
S.by = by
local function H(n) return string.pack("<I8I8", n, 9) end
local cars = W.cars
local P = W.player
P.x, P.y, P.z = 0, 0, 3
local ME = W.me
local real = {}
setmetatable(W.slot_of, { __index = function(_, i) return i end })
for _, k in ipairs({ "ENTITY::DOES_ENTITY_EXIST", "ENTITY::GET_ENTITY_MODEL", "ENTITY::GET_ENTITY_COORDS", "ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "ENTITY::GET_ENTITY_HEADING",
    "ENTITY::SET_ENTITY_HEADING", "ENTITY::DELETE_ENTITY", "STREAMING::IS_MODEL_VALID", "STREAMING::IS_MODEL_A_VEHICLE", "ENTITY::_GET_ENTITIES_NEAR_POINT" }) do real[k] = F[k] end
local function lower(s) return string.lower(s) end
F["ENTITY::DOES_ENTITY_EXIST"] = function(e) return by[e] ~= nil or real["ENTITY::DOES_ENTITY_EXIST"](e) end
F["ENTITY::GET_ENTITY_MODEL"] = function(e) local o = by[e] if o then return o.m end return real["ENTITY::GET_ENTITY_MODEL"](e) end
F["ENTITY::GET_ENTITY_COORDS"] = function(e) local o = by[e] if o then return o.x, o.y, o.z end return real["ENTITY::GET_ENTITY_COORDS"](e) end
F["ENTITY::SET_ENTITY_COORDS_NO_OFFSET"] = function(e, x, y, z) local o = by[e] if o then o.x, o.y, o.z = x, y, z return end return real["ENTITY::SET_ENTITY_COORDS_NO_OFFSET"](e, x, y, z) end
F["ENTITY::GET_ENTITY_HEADING"] = function(e) local o = by[e] if o then return o.h end return real["ENTITY::GET_ENTITY_HEADING"](e) end
F["ENTITY::SET_ENTITY_HEADING"] = function(e, h) local o = by[e] if o then o.h = h return end return real["ENTITY::SET_ENTITY_HEADING"](e, h) end
F["ENTITY::IS_ENTITY_AN_OBJECT"] = function(e) return by[e] ~= nil end
F["OBJECT::DELETE_OBJECT"] = function(b)
    local e = buffer.readstring(b, 0, 16)
    if by[e] then by[e] = nil S.n -= 1 buffer.writestring(b, 0, ZERO, 16) end
end
local next_id = 5000
local names, lifts = {}, {}
function S.mm3_64(name)
    local h = vise.mm3_64(name)
    names[h] = name
    return h
end
local function lift(h)
    local l = lifts[h]
    if l then return l end
    local name, m = names[h] or "", nil
    for _, q in pairs(require("vcl_parking_plan_data").MODELS) do if q.model == name then m = -q.lo[3] end end
    local Skin = require("vcl_windows").SKIN
    for _, skin in pairs(Skin.models) do if skin == name then m = Skin.tall end end
    if name == "mint_canvas_artisan_01a" then m = 0.45 end
    m = m or require("vcl_finishes").lift(name)
    lifts[h] = m
    return m
end
F["VISE::_CREATE_OBJECT"] = function(m, x, y, z)
    z += lift(m)
    next_id += 1
    by[H(next_id)] = { id = next_id, m = m, x = x, y = y, z = z, h = 0 }
    S.n += 1
    return 1
end
F["STREAMING::HAS_MODEL_LOADED"] = function() return true end
F["STREAMING::IS_MODEL_VALID"] = function() return true end
F["STREAMING::_IS_THIS_MODEL_AN_OBJECT"] = function() return true end
F["STREAMING::HAS_ANIM_DICT_LOADED"] = function() return true end
F["STREAMING::DOES_ANIM_DICT_EXIST"] = function() return true end
F["STREAMING::IS_MODEL_A_VEHICLE"] = function(m) return real["STREAMING::IS_MODEL_A_VEHICLE"](m) end
F["OBJECT::GET_CLOSEST_OBJECT_OF_TYPE"] = function(x, y, z, r, m)
    local best, bd = ZERO, r
    for e, o in by do
        if o.m == m then
            local d = math.sqrt((o.x - x) ^ 2 + (o.y - y) ^ 2 + (o.z - z) ^ 2)
            if d <= bd then best, bd = e, d end
        end
    end
    return best
end
F["ENTITY::_GET_ENTITIES_NEAR_POINT"] = function(x, y, z, r, s, kind)
    if kind ~= 3 then return real["ENTITY::_GET_ENTITIES_NEAR_POINT"](x, y, z, r, s, kind) end
    local set, n, r2 = W.sets[tonumber(s)], 0, r * r
    for e, o in by do
        if (o.x - x) ^ 2 + (o.y - y) ^ 2 + (o.z - z) ^ 2 <= r2 then
            n += 1
            if W.places > 0 then W.places -= 1 set[#set + 1] = e end
        end
    end
    return n
end
F["ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET"] = function(i, s)
    local e = W.sets[tonumber(s)][i + 1]
    return string.format("0x%016X", by[e] and by[e].id or e == ME and 1 or cars[e] and cars[e].id or 0)
end
F["MISC::_GET_ENTITY_FROM_ITEM"] = function(i) local n = tonumber(i) if n >= 5000 then return H(n) end return Fake.handle(n) end
F["CLOCK::GET_CLOCK_HOURS"] = function() return 14 end
F["CLOCK::GET_CLOCK_MINUTES"] = function() return math.floor(W.time / 2) % 60 end
F["CLOCK::GET_CLOCK_SECONDS"] = function() return math.floor(W.time * 30) % 60 end
F["PED::IS_PED_RAGDOLL"] = function() return false end
F["ENTITY::GET_ENTITY_HEALTH"] = function() return 200 end
F["ENTITY::GET_ENTITY_MAX_HEALTH"] = function() return 200 end
F["PED::_GET_NUM_FREE_SLOTS_IN_PED_POOL"] = function() return 60 end
F["ENTITY::IS_ENTITY_VISIBLE"] = function() return true end
F["GRAPHICS::GET_SCREEN_ASPECT_RATIO"] = function() return 16 / 9 end
F["CAMERA::GET_FINAL_RENDERED_CAM_COORD"] = function() return P.x + 2 * math.sin(P.h), P.y - 2 * math.cos(P.h), P.z + 0.6 end
F["CAMERA::GET_FINAL_RENDERED_CAM_ROT"] = function() return -0.1, 0, P.h end
F["CAMERA::GET_FINAL_RENDERED_CAM_FOV"] = function() return 50 end
F["CAMERA::GET_GAMEPLAY_CAM_ROT"] = function() return -0.1, 0, P.h end
F["CAMERA::GET_GAMEPLAY_CAM_COORD"] = F["CAMERA::GET_FINAL_RENDERED_CAM_COORD"]
F["CAMERA::GET_GAMEPLAY_CAM_RELATIVE_HEADING"] = function() return 0 end
F["CAMERA::GET_GAMEPLAY_CAM_RELATIVE_PITCH"] = function() return 0 end
F["MISC::GET_RAIN_LEVEL"] = function() return 0 end
F["ENTITY::HAS_COLLISION_LOADED_AROUND_POSITION"] = function() return true end
F["CAMERA::DOES_CAM_EXIST"] = function() return true end
-- Rays: the ground only (the street, or the floor of a room about 60 m under it).
local hit = { false, 0, 0, 0 }
F["SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE"] = function(ax, ay, az, bx, by_, bz)
    hit[1] = false
    if math.abs(ax - bx) < 0.01 and math.abs(ay - by_) < 0.01 then
        local best = nil
        if az >= S.street and bz <= S.street then best = S.street end
        if S.ctx and math.abs(az - S.street) > 15 then best = nil
            local up = S.ctx.telly.parking and S.ctx.telly.parking.up
            for _, f in { up and up.frame or false } do if f and f.z <= az and f.z >= bz then best = f.z end end
            for _, sh in S.ctx.remote().shells do if sh.frame.z <= az and sh.frame.z >= bz then best = sh.frame.z end end
        end
        if best then hit[1], hit[2], hit[3], hit[4] = true, ax, ay, best end
    end
    return 1
end
F["SHAPETEST::GET_SHAPE_TEST_RESULT"] = function(_, h, at, normal)
    buffer.writei32(h, 0, hit[1] and 1 or 0)
    if hit[1] then for i = 1, 3 do buffer.writef32(at, (i - 1) * 4, hit[i + 1]) end buffer.writef32(normal, 8, 1) end
    return 2
end
S.street, S.floors = 3, {}
F["0x030EFF3E882056A7"] = function() return math.floor(W.time * 60 + 0.5) + 10 end
local native = {}
S.native = native
function native.available() return true end
function native.handle_valid(e) return type(e) == "string" and #e == 16 and e ~= ZERO end
function native.resolve() return "0x01" end
function native.txt(t) return vise.native.txt(t) end
function native.call(name, sig, ...)
    S.calls += 1
    local fn = F[name]
    if not fn then
        local r = string.match(sig, "%->(.*)$")
        if r == "b" then return false elseif r == "i32" or r == "u32" or r == "f32" or r == "i64" then return 0
        elseif r == "v3" then return 0, 0, 0 elseif r == "h" then return ZERO elseif r == "u64" then return "0x0" end
        return nil
    end
    return fn(...)
end
S.plates, S.calls = 0, 0    -- in this tick: plates read or written (30 to 80 ms each in the game), calls of the game
S.slow = 0          -- readings of the game's memory (each one may ask Windows about a block of gigabytes: up to 20 ms in the game)
S.memory = { read = function(at, size) S.slow += 1 return W.vise.memory.read(at, size) end }
for _, k in ipairs({ "VISE::_GET_VEHICLE_PLATE_TEXT", "VISE::_SET_VEHICLE_PLATE_TEXT" }) do
    local fn = F[k]
    F[k] = function(...) S.slow += 1 S.plates += 1 return fn(...) end
end
function S.tick(dt)
    if S.step then S.step(dt) end
    W.tick(dt)
end

-- What the script makes: the rises of the heap from one tick to the next, added up. (A little less than all of it: what the
-- collector takes away in the middle of a tick hides as much.)
local job = nil
-- The worst tick since it was last asked: modules compiled in one (each 5 to 30 ms in the game), plates, calls. Counts, not
-- milliseconds: the same on every computer.
local Loads = require("vcl_loads")
local worst = { loads = 0, plates = 0, calls = 0, names = "" }
local function worse()
    if #Loads.names > worst.loads then worst.loads, worst.names = #Loads.names, table.concat(Loads.names, " ") end
    worst.plates, worst.calls = math.max(worst.plates, S.plates), math.max(worst.calls, S.calls)
    table.clear(Loads.names)
    Loads.bytes, S.plates, S.calls = 0, 0, 0
end
local function measuring(dt)
    local now = gcinfo()
    if job.last and now > job.last then job.kib += now - job.last end
    job.last, job.left, job.low = now, job.left - dt, math.min(job.low, now)
    if job.left > 0 then return end
    local j = job
    job = nil
    vise.events.emit("pretend.done", { kib = j.kib / j.seconds, low = j.low, slow = (S.slow - j.slow) / j.seconds })
end
-- Part of the 120,000 steps a call may take is used up before the tick of the script begins: a tick over what is left is stopped by VISE.
local burnt = 0
function S.burn() for _ = 1, burnt do end end
S.cmd = {}
function S.cmd.burn(p) burnt = p.steps end
-- KiB the script holds as VISE counts them, the pages of the allocator included: the largest table that still goes in tells what is left of the
-- 16 MiB. Then a smaller one stays there until the next tick: as more than 14 are used then, VISE collects all, and asked once more it is what
-- is really held. SPARE: what is left free meanwhile. (Seen on 30 Dec 2026, one run in four: the table that filled everything stayed, the answer
-- below needed one page more, and VISE stopped this handler: "memory budget exceeded", with 9 MiB really held.)
-- (Asked by an event of the test: nothing of the script runs before that tick.)
local SPARE = 256
local function goes_in(kib)
    local t = table.create(kib * 64)
    t[0] = true                         -- (Luau counts again what its array holds, nothing, and gives the room back at once)
end
function S.cmd.pages()
    local left = 8192
    while left > 0 and not pcall(goes_in, left) do left -= 32 end
    if left > SPARE then table.create((left - SPARE) * 64) end
    return 16384 - left
end
-- Plans of villas as VCL Studio sends them, no two the same: the k-th one for the i-th villa ; kept by S.cmd.plans. And he opens one after the
-- other, four pages a second (S.cmd.ask_plans).
local drawn = { all = {}, n = 0, bytes = 0 }
function S.cmd.plan(p)
    local V, r = require("vcl_villa_plan"), S.ctx.telly.villas.rows[p.i]
    for _, name in { "mansion", "coastal", "suburban" } do
        local base = r and V.get(name)
        if base and base.w <= r.ready.w and base.d <= r.ready.d then
            local was, id, d = base.name, base.id, (p.k + p.i) * 0.01
            local function shift(by) for _, key in { "items", "rooms", "posts" } do for _, it in base[key] or {} do it[2] += by end end end
            base.name, base.id = "Drawn " .. p.k, id == "coastal" and "mansion" or "coastal"
            shift(d)
            local text = V.encode(base)
            shift(-d)
            base.name, base.id = was, id
            if drawn.bytes + #text > 20000 then return end
            drawn.all[r.id] = drawn.all[r.id] or {}
            table.insert(drawn.all[r.id], text)
            drawn.n, drawn.bytes = drawn.n + 1, drawn.bytes + #text
            return
        end
    end
end
function S.cmd.plans() assert(vise.storage.set("vcl_villa_layouts_trial", drawn.all)) return drawn.n end
local asking, asked = nil, 0
function S.cmd.ask_plans() asking = 0 end
local function opening(dt)
    asking -= dt
    local villas = S.ctx and S.ctx.telly.villas
    if asking > 0 or not (villas and villas.texts) then return end
    asking = 0.25
    local all = {}
    for _, r in villas.rows do for _, d in villas:designs(r.id) do if d.number then table.insert(all, { r.id, d.number }) end end end
    asked = asked % math.max(1, #all) + 1
    if all[asked] then pcall(villas.quote, villas, all[asked][1], all[asked][2]) end
end
function S.cmd.worst()
    local w = worst
    worst = { loads = 0, plates = 0, calls = 0, names = "" }
    return w
end
function S.cmd.measure(p) job = { left = p.seconds, seconds = p.seconds, kib = 0, slow = S.slow, low = math.huge } end
function S.begin()
    vise.on_tick(function(dt)
        while true do                   -- (its own thread is not to be counted)
            worse()
            if S.step then S.step(dt) end
            W.tick(dt)
            if job then measuring(dt) end
            if asking then opening(dt) end
            vise.wait(0)
        end
    end)
    vise.events.on("pretend", function(p)
        local ok, err = pcall(S.cmd[p.cmd], p)
        vise.events.emit("pretend.said", { cmd = p.cmd, ok = ok, said = err })
    end)
end
-- He stands there ; walk: round a circle of so many metres. street: the height of the ground.
function S.cmd.at(p)
    P.x, P.y, P.z, P.h = p.x, p.y, p.z, 0
    S.street, W.floor = p.street, p.street
    S.cmd.pace(p)
end
function S.cmd.pace(p)
    local x0, y0, r, t = P.x, P.y, p.walk, 0
    S.step = r and function(dt)
        t += dt
        local a = t * 1.4 / r
        P.x, P.y, P.h = x0 + r * (math.cos(a) - 1), y0 + r * math.sin(a), a % 6.28
    end or nil
end
function S.cmd.buy(p)                   -- one of the furnished homes for sale, as from the guide
    local ok, why = S.ctx.telly.listings.buy(p.id)
    if not ok then error(tostring(why), 0) end
    return true
end
function S.cmd.furnished()              -- how many of them have their furniture
    local core, n = S.ctx.core, 0
    for _, id in core:owned() do
        local mark = core:get_data(id, "listing")
        if type(mark) == "string" and string.sub(mark, -1) ~= "?" then n += 1 end
    end
    return n
end
function S.cmd.garage(p)                -- a garage under a home of his (that of a house comes with it)
    local ok, why = S.ctx.telly.garage:buy(p.place, "garage")
    if not ok and why ~= "owned" then error(tostring(why), 0) end
end
function S.cmd.car(p)                   -- a car on a place of it: the record alone, as when a save is loaded
    local g = S.ctx.telly.garage
    local c = W.spawn("0x0969E976D376E60B", P.x, P.y, P.z - 300, 0)
    local r = assert(g.port.look(c.handle))
    W.cars[c.handle] = nil
    g.d.top = (g.d.top or 0) + 1
    local new = { uid = g.d.top, place = p.place, spot = p.n, at = "i", model = r.model, plate = "PRETEND" .. g.d.top, ptype = r.ptype, state = r.state,
        items = require("vcl_garage").pack(r.items) }
    g.d.cars[#g.d.cars + 1] = new
    assert(g:_put(new, nil))
end
function S.cmd.bring(p) return S.ctx.remote():bring(p.id, false) end
function S.cmd.park(p)                  -- into the level of a parking, on foot
    local k, pk = S.ctx.telly.parking, nil
    for _, q in k.list or {} do if q.id == p.id then pk = q end end
    local shell = require("vcl_shell")
    -- by the lift, a step inside: a car is not put on a place where he stands
    local lift = pk.plan.lift
    local x, y = shell.world(shell.axes(pk.frame), lift.x * 0.85, lift.y + (pk.plan.d / 2 - lift.y) * 0.15, 0)
    S.step, k.want = nil, pk
    k:_walk(pk, { x, y, pk.frame.z + 1.0, 0 }, function() k:_enter(pk, "level") end)
end
function S.cmd.take(p) return S.ctx.core:buy(p.id) end      -- a place that is a home of the catalog
function S.cmd.menu() S.ctx.menu("test") end
function S.cmd.app() S.ctx.app("test") end
function S.cmd.shut()
    S.ctx.ui.close_all()
    if S.ctx.big:is_open() then S.ctx.big:close("test") end
end
function S.cmd.ride(p)                  -- the lift of the parking he is in, to a lobby or a home
    local k, shell = S.ctx.telly.parking, require("vcl_shell")
    local pk = k.inside
    P.x, P.y, P.z = shell.world(shell.axes(pk.cabin), 0, 2.4, 1.0)
    S.step = nil
    for _, floor in k:floors(pk, "parking") do if floor.to == p.to and not k.trip then k:_ride(pk, floor) end end
    if not k.trip then error("no ride", 0) end
end
function S.cmd.where()
    local k, remote = S.ctx.telly.parking, S.ctx.remote()
    return { home = remote.inside, parking = k and k.inside and k.inside.id, cars = W.count(), objects = S.n }
end
return S
