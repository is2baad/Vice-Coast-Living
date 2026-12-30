-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- A small pretend game for the vehicle natives: cars with parts in slots, streaming, creation, rays, item sets, plates.
-- Used by the off-game tests of VCL Garages. Common use: local W = Fake.new(); W.vise stands for `vise`.
local Fake = {}
function Fake.handle(n) return string.pack("<I8I8", n, 7) end
function Fake.new(opts)
    opts = opts or {}
    local W = { cars = {}, next = 100, log = {}, ticks = {}, unload = {}, mem = {}, nextmem = 0x10000000, sets = {}, sent = {}, keys = {},
        absent = opts.absent or {}, player = { x = 0, y = 0, z = 10, h = 0, car = nil }, objects = {}, walls = {}, time = 0, loaded = {} }
    W.floor = opts.floor or 10
    -- The highest ground under a point: the street, or the floor of a level under it (W.levels: { x, y, z, r }...).
    W.levels = {}
    function W.ground(x, y, z)
        local best = z >= W.floor and W.floor or nil
        for _, l in ipairs(W.levels) do
            if z >= l.z and (not best or l.z > best) and (x - l.x) ^ 2 + (y - l.y) ^ 2 < l.r ^ 2 then best = l.z end
        end
        return best
    end
    -- the parts: slot -> { items }
    local function u(n) return n % 4294967296 end
    local jo = vise.joaat
    W.P1, W.P2, W.P3, W.P4, W.WHEEL, W.TINT, W.BODY = u(jo("PAINT1_COLOUR")), u(jo("PAINT2_COLOUR")), u(jo("PAINT3_COLOUR")), 0x32A87BF6, 0xAAAA0001, 0xAAAA0002, 0xAAAA0003
    W.KIND = 0xAAAA0FFF          -- the kind of the first paint: put on, it wipes the color (seen in game on 28 Dec 2026)
    W.parts = {}
    local function slot(id, n, base) W.parts[id] = {} for i = 1, n do W.parts[id][i] = base + i end end
    slot(W.P1, 40, 0x11000000) slot(W.P2, 40, 0x12000000) slot(W.P3, 10, 0x13000000) slot(W.P4, 10, 0x14000000)
    slot(W.WHEEL, 5, 0x20000000) slot(W.TINT, 3, 0x30000000) slot(W.KIND, 4, 0x15000000)
    -- The wheels of the Stanier: seven slots, what it came with, the six rims seen on it, the colors of the rims.
    W.WHEELS = { { 0x5FBD8E4D, 0x58A95C6E }, { 0x39D5E253, 0x7F8F4E97 }, { 0x85BE39BE, 0x56544852 }, { 0x40665BB5, 0x5AA7D621 }, { 0x892F1B11, 0x0D98ACEA },
        { 0x17937B6A, 0xDD737041 }, { 0x5DEA4CAC, 0x12800001 } }
    for _, k in ipairs(W.WHEELS) do W.parts[k[1]] = { k[2] } end
    W.RIMS = { 0x49A2DB0F, 0x98B83C7D, 0xBF80CEE1, 0x8C14C819, 0x1BF66B46, 0x1979189D }
    for _, i in ipairs(W.RIMS) do table.insert(W.parts[0x5FBD8E4D], i) end
    slot(0x5DEA4CAC, 40, 0x12800000)
    for i = 0, (opts.many or 30) do slot(W.BODY + i, 2, 0x40000000 + i * 256) end
    W.slot_of = {}
    for s, list in pairs(W.parts) do for _, i in ipairs(list) do W.slot_of[i] = s end end
    W.models = opts.models or { ["0xBF0A70C52349C98F"] = true }
    local seed = opts.seed or 1
    function W.spawn(model, x, y, z, h, o)
        o = o or {}
        W.next = W.next + 1
        seed = (seed * 1103515245 + 12345) % 2147483648
        local c = { id = W.next, handle = Fake.handle(W.next), model = model, x = x, y = y, z = z, h = h, slots = {}, plate = "R" .. W.next, engine = 1, body = 1, tank = 1,
            dirt = 0.1, inside = 0, mud = 0, fuel = 50, room = 60, mission = o.mission or false, speed = 0, decor = {}, driver = nil, treated = o.treated or false }
        c.slots[W.P1], c.slots[W.P2], c.slots[W.P3], c.slots[W.P4] = 0x11000001 + seed % 40, 0x12000001 + seed % 40, 0x13000001, 0x14000001
        for _, k in ipairs(W.WHEELS) do c.slots[k[1]] = k[2] end
        c.slots[W.WHEEL], c.slots[W.KIND] = 0x20000001, 0x15000001 + seed % 4
        for i = 0, (opts.many or 30) do c.slots[W.BODY + i] = 0x40000001 + i * 256 end
        W.cars[c.handle] = c
        return c
    end
    local function car(e) return W.cars[e] end
    local ZERO = string.rep("\0", 16)
    local ME = Fake.handle(1)
    W.me = ME
    W.stored = {}                                           -- W.keeps = metres: the game puts a kept car back at that distance
    local function near(x, y, z, r)
        local out = {}
        for _, c in pairs(W.cars) do if (c.x - x) ^ 2 + (c.y - y) ^ 2 + (c.z - z) ^ 2 <= r * r then out[#out + 1] = c.handle end end
        table.sort(out)
        return out
    end
    local function array(b, list)
        local at = W.nextmem
        W.nextmem = at + 0x100000
        W.mem[at] = list
        buffer.writeu32(b, 0, at) buffer.writeu32(b, 4, 0)
    end
    local function onto(c) local l = {} for _, i in pairs(c.slots) do l[#l + 1] = i end
        table.sort(l, function(a, b) local p, q = a - (W.slot_of[a] == W.KIND and 0x05000000 or 0), b - (W.slot_of[b] == W.KIND and 0x05000000 or 0) return p < q end) return l end
    W.queue, W.tickets = {}, {}
    local F = {}
    F["PLAYER::PLAYER_PED_ID"] = function() return ME end
    F["PED::GET_VEHICLE_PED_IS_USING"] = function() return W.player.car or ZERO end
    F["PED::IS_PED_IN_ANY_VEHICLE"] = function() return W.player.car ~= nil end
    F["PED::IS_PED_DEAD_OR_DYING"] = function() return false end
    F["ENTITY::DOES_ENTITY_EXIST"] = function(e) return e == ME or car(e) ~= nil end
    F["ENTITY::IS_ENTITY_A_VEHICLE"] = function(e) return car(e) ~= nil end
    F["ENTITY::IS_ENTITY_A_PED"] = function(e) return e == ME end
    F["ENTITY::GET_ENTITY_MODEL"] = function(e) return car(e) and car(e).model or "0x0000000000000000" end
    F["ENTITY::GET_ENTITY_COORDS"] = function(e) local c = e == ME and W.player or car(e) if not c then return 0, 0, 0 end return c.x, c.y, c.z end
    F["ENTITY::SET_ENTITY_COORDS_NO_OFFSET"] = function(e, x, y, z) local c = e == ME and W.player or car(e) if c then c.x, c.y, c.z = x, y, z end end
    F["ENTITY::GET_ENTITY_HEADING"] = function(e) local c = e == ME and W.player or car(e) return c and c.h or 0 end
    F["ENTITY::SET_ENTITY_HEADING"] = function(e, h) local c = e == ME and W.player or car(e) if c then c.h = h end end
    F["ENTITY::GET_ENTITY_FORWARD_VECTOR"] = function(e) local c = e == ME and W.player or car(e) return -math.sin(c.h), math.cos(c.h), 0 end
    F["ENTITY::GET_ENTITY_SPEED"] = function(e) return car(e) and car(e).speed or 0 end
    F["ENTITY::SET_ENTITY_AS_MISSION_ENTITY"] = function(e, a) if car(e) then car(e).mission = true end end
    F["ENTITY::IS_ENTITY_A_MISSION_ENTITY"] = function(e) return car(e) and (car(e).mission or car(e).others) or false end
    F["ENTITY::DOES_ENTITY_BELONG_TO_THIS_SCRIPT"] = function(e) return car(e) and not car(e).others and car(e).mission or false end
    F["ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED"] = function(b) local e = buffer.readstring(b, 0, 16) if car(e) then car(e).mission = false end end
    F["ENTITY::DELETE_ENTITY"] = function(b) local e = buffer.readstring(b, 0, 16) if not W.no_delete then W.cars[e] = nil end end
    F["ENTITY::FREEZE_ENTITY_POSITION"] = function(e, on) if car(e) then car(e).frozen = on end end
    F["ENTITY::SET_ENTITY_VISIBLE"] = function(e, on) if car(e) then car(e).hidden = not on end end
    F["ENTITY::SET_ENTITY_ALPHA"] = function() end
    F["ENTITY::HAS_COLLISION_LOADED_AROUND_ENTITY"] = function() return true end
    F["ENTITY::IS_ENTITY_DEAD"] = function(e) return car(e) ~= nil and car(e).dead == true end
    F["VEHICLE::GET_PED_IN_VEHICLE_SEAT"] = function(e, s) if s == -1 and car(e) and car(e).driver then return car(e).driver end return ZERO end
    F["VEHICLE::SET_ALL_VEHICLE_GENERATORS_ACTIVE_IN_AREA"] = function(ax, ay, az, bx, by, bz, on) W.reserved = (W.reserved or 0) + (on and -1 or 1) end
    F["VEHICLE::_RESET_ALL_VEHICLE_DIRT"] = function(e) if car(e) then car(e).dirt, car(e).mud, car(e).inside = 0, 0, 0 end end
    F["ENTITY::GET_ENTITY_POPULATION_TYPE"] = function() return 2 end
    -- As the game answers: yes for every motorcycle (seen on 29 Dec 2026).
    F["VEHICLE::IS_THIS_MODEL_A_BIKE"] = F["VEHICLE::IS_THIS_MODEL_A_BIKE"] or function(m) return m == "0x10D323D555AC74DB" end
    F["VEHICLE::_IS_VEHICLE_TREATED_AS_MISSION"] = function(e) return car(e) and (car(e).treated or car(e).model == "0x10D323D555AC74DB") or false end
    F["VEHICLE::IS_VEHICLE_STOLEN"] = function(e) return car(e) and car(e).stolen or false end
    F["VEHICLE::SET_VEHICLE_IS_STOLEN"] = function(e, on) if car(e) then car(e).stolen = on end end
    F["VEHICLE::SET_VEHICLE_HAS_BEEN_OWNED_BY_PLAYER"] = function() end
    F["VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY"] = function(e) local c = car(e) if c then c.z = (W.ground(c.x, c.y, c.z) or c.z - 0.5) + 0.5 end return true end
    F["VEHICLE::IS_VEHICLE_SEAT_FREE"] = function(e, s) return not (car(e) and (s == -1 and car(e).driver or s >= 0 and car(e).others)) end
    F["VEHICLE::GET_VEHICLE_CLASS"] = function() return 1 end
    F["VEHICLE::GET_VEHICLE_DOOR_LOCK_STATUS"] = function() return 1 end
    F["VEHICLE::SET_VEHICLE_DOORS_LOCKED"] = function(e, n) if car(e) then car(e).locks = n end end
    F["VEHICLE::_SET_VEHICLE_NEEDS_KEYS"] = function(e, yes) if car(e) then car(e).keyed = yes end end
    F["VEHICLE::SET_VEHICLE_ENGINE_ON"] = function() end
    F["VEHICLE::_GET_VEHICLE_WHEEL_COUNT"] = function() return 4 end
    F["VEHICLE::GET_VEHICLE_PLATE_TYPE"] = function() return 0 end
    F["VEHICLE::_GET_VEHICLE_WINDOW_TINT"] = function(e) return car(e) and car(e).slots[W.TINT] and 1 or -1 end
    for name, key in pairs({ ["VEHICLE::GET_VEHICLE_ENGINE_HEALTH"] = "engine", ["VEHICLE::GET_VEHICLE_BODY_HEALTH"] = "body", ["VEHICLE::GET_VEHICLE_PETROL_TANK_HEALTH"] = "tank",
        ["VEHICLE::GET_VEHICLE_DIRT_LEVEL"] = "dirt", ["VEHICLE::_GET_INTERIOR_DIRT_LEVEL"] = "inside", ["VEHICLE::_GET_MUD_LEVEL"] = "mud" }) do
        F[name] = function(e) return car(e) and car(e)[key] or 0 end
        local set = name:gsub("::GET_", "::SET_"):gsub("::_GET_", "::_SET_"):gsub("_SET_MUD_LEVEL", "_SET_MUD_LEVEL_FOR_VEHICLE")
        F[set] = function(e, v) if car(e) and v >= 0 and v <= 1 then car(e)[key] = v end end
    end
    -- As measured on a Stanier: what is missing to an engine counts five times (W.takes), that of a body a little less ; too low, the car burns.
    W.takes = 5
    F["VEHICLE::SET_VEHICLE_ENGINE_HEALTH"] = function(e, v) local c = car(e) if c then c.engine = math.max(0, 1 - W.takes * (1 - v)) if c.engine < 0.15 then c.engine, c.dead = 0, true end end end
    F["VEHICLE::SET_VEHICLE_BODY_HEALTH"] = function(e, v) if car(e) then car(e).body = 1 - 0.8 * (1 - v) end end
    F["VEHICLE::IS_VEHICLE_TYRE_BURST"] = function(e, i) return car(e) ~= nil and car(e).burst ~= nil and car(e).burst[i] == true end
    F["VEHICLE::SET_VEHICLE_TYRE_BURST"] = function(e, i) local c = car(e) if c then c.burst = c.burst or {} c.burst[i] = true end end
    F["VEHICLE::_GET_VEHICLE_PERMANENT_DEFORMATION"] = function(e) return car(e) and car(e).dent or 0 end
    F["VEHICLE::SET_VEHICLE_FIXED"] = function(e) local c = car(e) if c then c.engine, c.body, c.tank, c.dent, c.burst = 1, 1, 1, 0, nil end end
    F["VEHICLE::_GET_VEHICLE_PETROL_CAPACITY_AND_LEVEL"] = function(e, a, b) if car(e) then buffer.writef32(a, 0, car(e).room) buffer.writef32(b, 0, car(e).fuel) end end
    F["VEHICLE::_SET_PETROL_LEVEL_FRACTION"] = function(e, v) if car(e) then car(e).fuel = car(e).room * v end end
    F["VEHICLE::_GET_MOD_ITEMS_ON_VEHICLE"] = function(e, b) if car(e) then array(b, onto(car(e))) end end
    F["VEHICLE::_GET_MOD_SLOTS_FOR_VEHICLE"] = function(e, b) local l = {} for s in pairs(W.parts) do l[#l + 1] = s end table.sort(l) array(b, l) end
    F["VEHICLE::_GET_MOD_ITEMS_IN_SLOT_ON_VEHICLE"] = function(e, s, b)
        local l = {}                                        -- W.not_for: { [part] = true }: not offered for the car
        for _, i in ipairs(W.parts[s] or {}) do if not (W.not_for and W.not_for[i]) then l[#l + 1] = i end end
        array(b, l)
    end
    F["VEHICLE::_GET_CURRENT_MOD_ITEM_IN_SLOT_ON_VEHICLE"] = function(e, s) return car(e) and car(e).slots[s] or 0 end
    F["VEHICLE::_GET_VEHICLE_MOD_ITEM_SLOT"] = function(i) return W.slot_of[i] or 4294967295 end
    F["VEHICLE::_GET_VEHICLE_MOD_CATEGORY_FROM_ITEM"] = function(i) return W.slot_of[i] or 4294967295 end
    F["VEHICLE::_IS_MOD_INSTALLED_ON_VEHICLE"] = function(e, i) return car(e) ~= nil and car(e).slots[W.slot_of[i]] == i end
    -- (W.layer: { [part] = true }: a layer of a trainer's preset, that the game's own command does not take, as ViceHook's author saw)
    F["VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE"] = function(e, i)
        if W.layer and W.layer[i] or W.kit_of and W.kit_of[i] and W.kit_of[i] ~= (car(e) and car(e).kit or 0x55) then return end
        if car(e) and W.slot_of[i] then car(e).slots[W.slot_of[i]] = i W.adds = (W.adds or 0) + 1
        if W.pushes and W.pushes[i] then car(e).slots[W.pushes[i]] = nil end      -- W.pushes: { [part] = the slot it empties }
        if W.slot_of[i] == W.KIND then car(e).slots[W.P1] = nil end end end
    F["VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE"] = function(e, i) local s = W.slot_of[i] if car(e) and car(e).slots[s] == i then car(e).slots[s] = nil end end
    F["VEHICLE::_GET_PURCHASABLE_PAINT_RGB"] = function(i, a, b, c)
        if i < 0x11000000 or i > 0x14FFFFFF then return false end
        buffer.writei32(a, 0, i * 37 % 256) buffer.writei32(b, 0, i * 91 % 256) buffer.writei32(c, 0, i * 53 % 256)
        return true
    end
    F["VEHICLE::GET_DISPLAY_NAME_FROM_VEHICLE_MODEL"] = function() return 1234 end
    F["VISE::_GET_TEXT_LABEL"] = function(_, b) buffer.writestring(b, 0, "Stanier") return 7 end
    -- Two kits, as a car and its police build have (Kerosene's notes on the game): a preset changes the kit of a car that was just made only, puts its
    -- own body on, and takes off what it does not name. W.kits = { [kit] = { presets } } ; W.kit_of = { [part] = the only kit it goes on }.
    F["VISE::_GET_VEHICLE_MOD_KIT_HASH"] = function(e) return car(e) and car(e).kit or 0x55 end
    F["VEHICLE::_GET_POSSIBLE_PRESETS_FOR_VEHICLE"] = function(e, b) if W.kits and car(e) then array(b, W.kits[car(e).kit or 0x55]) end end
    F["VEHICLE::_APPLY_VEHICLE_PRESET_BY_HASH"] = function(e, i)
        W.presets = (W.presets or 0) + 1
        for kit, list in pairs(W.kits or {}) do for _, p in ipairs(list) do if p == i and car(e).made then car(e).kit = kit car(e).slots[W.BODY + 2] = nil end end end
    end
    -- What no part says.
    F["VEHICLE::IS_VEHICLE_A_CONVERTIBLE"] = function(e) return car(e) ~= nil and car(e).opens == true or W.opens ~= nil and car(e) ~= nil and W.opens[car(e).model] == true end
    F["VEHICLE::GET_CONVERTIBLE_ROOF_STATE"] = function(e) return car(e) and car(e).roof or 0 end
    F["VEHICLE::LOWER_CONVERTIBLE_ROOF"] = function(e) if car(e) then car(e).roof = 2 end end
    F["VEHICLE::GET_VEHICLE_TYRES_CAN_BURST"] = function(e) return not (car(e) and car(e).tough) end
    F["VEHICLE::SET_VEHICLE_TYRES_CAN_BURST"] = function(e, on) if car(e) then car(e).tough = not on end end
    F["VISE::_GET_VEHICLE_HANDLING_F32"] = function(e, field) return true, car(e) and car(e).hand and car(e).hand[field] or 1 end
    F["VISE::_GET_VEHICLE_PLATE_TEXT"] = function(e, b) local p = car(e) and car(e).plate or "" buffer.writestring(b, 0, p) return #p end
    F["VISE::_SET_VEHICLE_PLATE_TEXT"] = function(e, t) if not car(e) then return false end car(e).plate = t return true end
    F["STREAMING::HAS_MODEL_LOADED"] = function(m) return W.loaded[m] == true end
    F["STREAMING::REQUEST_MODEL"] = function(m) if W.models[m] and not W.stuck then W.loaded[m] = true end end
    F["STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED"] = function(m) W.loaded[m] = nil end
    F["STREAMING::IS_MODEL_VALID"] = function(m) return W.models[m] == true end
    F["STREAMING::IS_MODEL_A_VEHICLE"] = function(m) return W.models[m] == true end
    F["STREAMING::REQUEST_COLLISION_AT_COORD"] = function() end
    F["STREAMING::IS_PLAYER_SWITCH_IN_PROGRESS"] = function() return false end
    F["VISE::_CREATE_VEHICLE"] = function(m, x, y, z, h) if W.refuse then return -1 end W.queue[#W.queue + 1] = { 3, m, x, y, z, h } return 1 end
    F["VISE::_CREATE_VEHICLE_TRACKED"] = function(m, x, y, z, h)
        if W.refuse then return 0 end
        local id = #W.tickets + 1
        W.tickets[id] = { 1 }
        W.queue[#W.queue + 1] = { 3, m, x, y, z, h, id }
        return id
    end
    F["VISE::_CREATE_RESULT"] = function(id) local t = W.tickets[id] or { 0 } return t[1], t[2] or ZERO end
    F["VISE::_CREATE_RELEASE"] = function(id) W.tickets[id] = { 0 } end
    F["VISE::_IS_MISSION_ACTIVE"] = function() return W.mission == true end
    F["DECORATOR::DECOR_IS_REGISTERED_AS_TYPE"] = function() return opts.decor == true end
    F["DECORATOR::DECOR_SET_INT"] = function(e, k, v) if opts.decor and car(e) then car(e).decor[k] = v return true end return false end
    F["DECORATOR::DECOR_GET_INT"] = function(e, k) return car(e) and car(e).decor[k] or 0 end
    -- As measured in game on 28 Dec 2026: the sets of every script share 256 places. A search answers how many it found, its set
    -- holds what there was room for ; with no room left it answers 0, to anybody, and the set is still said to be valid.
    W.places, W.made_sets = 256, 0
    F["ITEMSETS::CREATE_ITEMSET"] = function() W.made_sets = W.made_sets + 1 W.sets[W.made_sets] = {} return string.format("0x%016X", W.made_sets) end
    F["ITEMSETS::DESTROY_ITEMSET"] = function(s) local n = tonumber(s) if W.sets[n] then W.places = W.places + #W.sets[n] W.sets[n] = nil end end
    F["ITEMSETS::IS_ITEMSET_VALID"] = function(s) return W.sets[tonumber(s)] ~= nil end
    F["ITEMSETS::_CLEAR_ITEMSET"] = function(s) W.places = W.places + #W.sets[tonumber(s)] W.sets[tonumber(s)] = {} end
    F["ITEMSETS::GET_ITEMSET_SIZE"] = function(s) return #W.sets[tonumber(s)] end
    F["ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET"] = function(i, s) local e = W.sets[tonumber(s)][i + 1] return string.format("0x%016X", e == ME and 1 or car(e).id) end
    F["MISC::_GET_ENTITY_FROM_ITEM"] = function(i) return Fake.handle(tonumber(i)) end
    F["ENTITY::_GET_ENTITIES_NEAR_POINT"] = function(x, y, z, r, s, kind)
        local p, all, set = W.player, kind == 2 and near(x, y, z, r) or {}, W.sets[tonumber(s)]
        if kind == 1 and (p.x - x) ^ 2 + (p.y - y) ^ 2 + (p.z - z) ^ 2 <= r * r then all[1] = ME end
        if W.places == 0 then return 0 end
        for _, e in ipairs(all) do if W.places > 0 then W.places = W.places - 1 set[#set + 1] = e end end
        return #all
    end
    F["MISC::GET_GAME_TIMER"] = function() return math.floor(W.time * 1000) end
    F["MISC::GET_MODEL_DIMENSIONS"] = function(m, a, b)      -- (W.half: { [model] = { half its width, half its length, its top } })
        local h = W.half and W.half[m] or { 0.95, 2.5, 1.0 }
        for i, v in ipairs({ -h[1], -h[2], -0.5 }) do buffer.writef32(a, (i - 1) * 4, v) end
        for i, v in ipairs(h) do buffer.writef32(b, (i - 1) * 4, v) end
    end
    -- Rays: the flat ground, and the walls (boxes { x1, y1, z1, x2, y2, z2 }).
    local shots = {}
    F["SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE"] = function(ax, ay, az, bx, by, bz)
        local best = nil
        if (az - W.floor) * (bz - W.floor) < 0 then best = (az - W.floor) / (az - bz) end
        for _, w in ipairs(W.walls) do
            for k = 0, 200 do
                local t = k / 200
                local x, y, z = ax + (bx - ax) * t, ay + (by - ay) * t, az + (bz - az) * t
                if x >= w[1] and x <= w[4] and y >= w[2] and y <= w[5] and z >= w[3] and z <= w[6] then if not best or t < best then best = t end break end
            end
        end
        shots[1] = best and { ax + (bx - ax) * best, ay + (by - ay) * best, az + (bz - az) * best } or false
        return 1
    end
    F["SHAPETEST::GET_SHAPE_TEST_RESULT"] = function(_, hit, at, normal)
        if shots[1] then
            buffer.writei32(hit, 0, 1)
            for i = 1, 3 do buffer.writef32(at, (i - 1) * 4, shots[1][i]) end
            buffer.writef32(normal, 8, 1)
        end
        return 2
    end
    local view = { 0, 0, 0, 0, 0, 0 }
    F["CAMERA::CREATE_CAMERA_WITH_PARAMS"] = function(_, x, y, z, a, b, c) view = { x, y, z, a, b, c } return 5 end
    F["CAMERA::GET_FINAL_RENDERED_CAM_COORD"] = function() return view[1], view[2], view[3] end
    F["CAMERA::GET_FINAL_RENDERED_CAM_ROT"] = function() return view[4], view[5], view[6] end
    F["CAMERA::IS_SCREEN_FADED_OUT"] = function() return W.faded == true end
    F["CAMERA::DO_SCREEN_FADE_OUT"] = function() W.faded = true end
    F["CAMERA::DO_SCREEN_FADE_IN"] = function() W.faded = false end
    W.F = F
    W.calls = {}
    local native = {}
    function native.available() return W.away ~= true end
    function native.handle_valid(e) return type(e) == "string" and #e == 16 and e ~= ZERO end
    function native.resolve(name) if W.absent[name] then return nil end return "0x01" end
    function native.call(name, sig, ...)
        W.calls[name] = (W.calls[name] or 0) + 1
        if W.absent[name] or W.fail and W.fail[name] then error(name .. ": not offered") end
        local fn = F[name]
        if not fn then W.unknown = W.unknown or {} W.unknown[name] = true return nil end
        return fn(...)
    end
    W.vise = { native = native, joaat = vise.joaat, joaat_lit = vise.joaat_lit, mm3_64 = vise.mm3_64, input = {},
        memory = { read = function(at, size)
            for base, list in pairs(W.mem) do
                if at >= base and at < base + 0x100000 then
                    local b = buffer.create(size)
                    if at == base + 8 then buffer.writeu32(b, 0, #list) buffer.writeu32(b, 4, #list) buffer.writeu32(b, 8, 4)
                        for i = 1, math.floor((size - 32) / 4) do buffer.writeu32(b, 28 + i * 4, list[i] or 0) end   -- the numbers follow, as in the game
                        return b
                    end
                    local first = (at - base - 40) / 4
                    for i = 0, size / 4 - 1 do buffer.writeu32(b, i * 4, list[first + i + 1] or 0) end
                    return b
                end
            end
            return nil
        end },
        log = function(t) W.log[#W.log + 1] = t end,
        on_tick = function(fn) W.ticks[#W.ticks + 1] = fn end, on_unload = function(fn) W.unload[#W.unload + 1] = fn end }
    function W.tick(dt)
        W.time = W.time + dt
        for i = #W.queue, 1, -1 do
            local q = W.queue[i]
            q[1] = q[1] - 1
            if q[1] <= 0 then
                table.remove(W.queue, i)
                local c = W.spawn(q[2], q[3], q[4], q[5], q[6])
                c.registered, c.made = 1.5, true                          -- the game gives a car it was asked for a plate of its own a moment later
                if q[7] and W.tickets[q[7]][1] == 1 then W.tickets[q[7]] = { 2, c.handle } end
            end
        end
        -- Measured on 28 Dec 2026: a car the game was asked to keep exists no more when he is far, and is put back, under another handle.
        if W.keeps then
            for e, c in pairs(W.cars) do
                if c.mission and c.handle ~= W.player.car and (c.x - W.player.x) ^ 2 + (c.y - W.player.y) ^ 2 > 180 ^ 2 then W.cars[e] = nil table.insert(W.stored, c) end
            end
            for i = #W.stored, 1, -1 do
                local c = W.stored[i]
                if (c.x - W.player.x) ^ 2 + (c.y - W.player.y) ^ 2 < W.keeps ^ 2 then
                    table.remove(W.stored, i)
                    W.next = W.next + 1
                    c.id, c.handle = W.next, Fake.handle(W.next)
                    W.cars[c.handle] = c
                end
            end
        end
        for _, c in pairs(W.cars) do
            if c.registered then
                c.registered = c.registered - dt
                if c.registered <= 0 then c.registered = nil c.plate = "ZZ" .. c.id end
            end
        end
        for _, fn in ipairs(W.ticks) do fn(dt) end
    end
    -- He gets in, drives there and stops ; he gets out.
    function W.get_in(c) W.player.car = c.handle c.driver = ME W.player.x, W.player.y, W.player.z = c.x, c.y, c.z end
    function W.drive(x, y, z, h) local c = W.cars[W.player.car] c.x, c.y, c.z, c.h = x, y, z or c.z, h or c.h W.player.x, W.player.y, W.player.z = c.x, c.y, c.z end
    function W.get_out() local c = W.cars[W.player.car] W.player.car = nil c.driver = nil W.player.x = c.x + 2.5 end
    function W.like(model, plate) local n = 0 for _, c in pairs(W.cars) do if c.model == model and c.plate:gsub("%s+$", "") == plate then n = n + 1 end end return n end
    function W.count() local n = 0 for _ in pairs(W.cars) do n = n + 1 end return n end
    return W
end
return Fake
