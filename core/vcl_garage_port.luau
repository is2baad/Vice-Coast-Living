-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL garage port: the calls to the game of vcl_garage. Every one is guarded: a call the game refuses is said once in the log, and
-- answers nil.
--
-- A car of this game is a model and a list of PARTS (engine, seats, paints, wheels...: about 145), one at most in each slot. There is no
-- "color 1, color 2, wheel type": a paint is a part too. Read, taken off and put on with the commands below, seen working in game on
-- 28 Dec 2026 (VISE 1.2.0): a car taken away and made again from its parts, its plate and its dirt was the same, no difference left.
-- NOT to be used: IS_VEHICLE_WHEEL_DESTROYED (stops the game) ; a health written as it should
--   read: see Port.TAKES.
-- Not every part on offer can be worn: some of the wheels leave the car on its hubs. Only the two paint slots are ever changed here.

local Models = require("vcl_garage_models")
local Nearby = require("vcl_nearby")
local Guard = require("vcl_parking_guard")

local Port = {}

-- What a garage cannot do without. The two plate commands and the tracked creation came with VISE 1.0.
Port.NEEDS = { "VISE::_CREATE_VEHICLE_TRACKED", "VISE::_CREATE_RESULT", "VISE::_CREATE_RELEASE", "VISE::_GET_VEHICLE_PLATE_TEXT", "VISE::_SET_VEHICLE_PLATE_TEXT",
    "VEHICLE::_GET_MOD_ITEMS_ON_VEHICLE", "VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE", "VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE", "VEHICLE::_GET_VEHICLE_MOD_ITEM_SLOT",
    "VEHICLE::_GET_CURRENT_MOD_ITEM_IN_SLOT_ON_VEHICLE" }
-- HEALTH, 0 to 1. What is written is not what is read. For the engine, on a Stanier: 0.9 reads 0.5 and 0.7 kills it (28 Dec 2026), 0.85 reads 0.25
-- (29 Dec 2026): what is missing counts five times. For the body: 0.7 reads 0.76. An engine that reads too little burns, and the car is a wreck:
-- never less than LEAST (engine, body). Another car may take it otherwise: vcl_garage_wear reads it again, and makes the car without if so.
Port.TAKES, Port.LEAST = 5, { 0.30, 0.50 }
Port.ALIKE = 6                  -- parts that may differ between a car and its record for it to be that car
Port.PARTS = 256            -- a car has not more
Port.FIRST = 200            -- parts read at once with their count (a car has about 150)
Port.OFTEN, Port.SELDOM = 2, 30     -- a car that was no record of his is looked at again: at once so many times, then less and less often, at
                            -- most so many looks apart
Port.BODY = { along = 5.6, across = 2.3 }       -- metres from middle to middle under which two cars would touch
-- The colors a Paint Station has: the nearest of the game's own paints is taken for each.
Port.COLORS = { { "Black", 12, 12, 12 }, { "Graphite", 60, 62, 66 }, { "Silver", 165, 168, 172 }, { "White", 240, 240, 240 }, { "Red", 180, 12, 20 },
    { "Orange", 230, 95, 15 }, { "Yellow", 250, 210, 10 }, { "Green", 20, 110, 45 }, { "Teal", 10, 130, 135 }, { "Blue", 20, 60, 170 },
    { "Navy", 12, 20, 60 }, { "Purple", 85, 30, 130 }, { "Pink", 225, 90, 155 }, { "Brown", 85, 50, 28 }, { "Sand", 200, 180, 140 } }

-- The seven slots of the wheels, the rim's and its color's among them. Tried in game on 28 Dec 2026 on a Stanier (lab 6): these rims (the last
-- one is its own), one after the other, left seven parts, four tyres and every other part of the car. All the parts of the last slot are colors.
-- Another car is offered only what the game itself lists for it, and vcl_garage looks at what the car really wears.
-- No window tint: none of the parts tried gave one.
Port.WHEELS = { 0x5FBD8E4D, 0x39D5E253, 0x85BE39BE, 0x40665BB5, 0x892F1B11, 0x17937B6A, 0x5DEA4CAC }
Port.RIM, Port.RIM_COLOR = 0x5FBD8E4D, 0x5DEA4CAC
Port.RIMS = { 0x49A2DB0F, 0x98B83C7D, 0xBF80CEE1, 0x8C14C819, 0x1BF66B46, 0x1979189D, 0x58A95C6E }

-- What may be missing on a car made again, as it is told to the player. By the name of the slot: these names are in the game's own list
-- (ViceHook's notes on its catalogue, and the paints and the wheels above). A part of any other slot is only counted.
Port.KINDS = { { "wheels", Port.WHEELS }, { "paint", { "PAINT1_COLOUR", "PAINT2_COLOUR", "PAINT3_COLOUR", 0x32A87BF6 } },
    { "engine and suspension parts", { "engine", "transmission", "brakes", "suspension", "exhaust", 0xCF237743 } } }     -- the last one: nitrous
-- What a trainer may change on ONE car without any part, read through VISE. The heights of the suspension are left out: they are those of the
-- moment, and a copy that is held under the ground has others.
Port.TUNE = { "fGravity", "fMaxSpeedScale", "fTopSpeedModifierPct", "fCheatPowerIncrease" }

local min = math.min
local NOBODY = string.rep("\0", 16)

-- opts: log(line) ; ray(ax, ay, az, bx, by, bz) -> x, y, z (Ports.travel().ray) ; vise (tests): another game
function Port.new(opts)
    opts = opts or {}
    local vise = opts.vise or vise
    local N = vise.native
    -- P.slow: how many times a plate was read or written. Each time stops the picture (seen in game on 29 Dec 2026: 30 to 57 ms to read one, about
    -- 80 to write it, VISE asks Windows about gigabytes for it): never two in one tick, see vcl_garage. P.reads: the same for the parts of a car,
    -- up to 20 ms.
    local P, refused, log = { slow = 0, reads = 0 }, {}, opts.log or function() end
    local function told(name, ok, ...)              -- (asked hundreds of times a second: no table for each answer)
        if ok then return ... end
        if not refused[name] then
            refused[name] = true
            log("VCL|GARAGE|REFUSED|" .. name .. "|" .. string.sub(tostring((...)), 1, 120))
        end
        return nil
    end
    local function call(name, sig, ...) return told(name, pcall(N.call, name, sig, ...)) end
    local function valid(e) return type(e) == "string" and N.handle_valid(e) end
    local function ped()
        if not N.available() then return nil end
        local p = call("PLAYER::PLAYER_PED_ID", "->h")
        return valid(p) and p or nil
    end
    local function u32(name) return vise.joaat(name) % 4294967296 end

    local fit, asked = nil, 0
    function P.able()
        if fit then return true end
        if fit == false and asked < 200 then asked = asked + 1 return false end      -- asked again now and then
        asked, fit = 0, vise.memory ~= nil and vise.memory.read ~= nil
        for _, name in ipairs(Port.NEEDS) do
            local ok, id = pcall(N.resolve, name)
            if not ok or id == nil then
                if fit then log("VCL|GARAGE|MISSING|" .. name) end
                fit = false
            end
        end
        return fit
    end

    -- THE PLAYER --------------------------------------------------------------------------------------------------------
    function P.me()
        local p = ped()
        if not p then return nil end
        return call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", p, true)
    end
    local function car_of(p)
        local v = p and call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", p, false)
        return valid(v) and v or nil
    end
    -- The car he drives, or nil.
    function P.driving()
        local p = ped()
        local v = car_of(p)
        if v and call("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", v, -1) == p then return v end
        return nil
    end
    function P.calm() return Guard.calm(call, ped()) end
    function P.mine(e) return car_of(ped()) == e end
    -- The game marks a car as stolen each time he gets in, one of his own too (seen on 28 Dec 2026). Taken off, it stays off
    -- until he gets in again.
    function P.his(e)
        if call("VEHICLE::IS_VEHICLE_STOLEN", "h->b", e) == true then call("VEHICLE::SET_VEHICLE_IS_STOLEN", "h,b->", e, false) end
    end
    function P.mission() return call("VISE::_IS_MISSION_ACTIVE", "->b") == true end

    P.ALIKE = Port.ALIKE
    -- A CAR ----------------------------------------------------------------------------------------------------------------
    function P.exists(e) return valid(e) and call("ENTITY::DOES_ENTITY_EXIST", "h->b", e) == true end
    function P.pos(e)
        local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", e, true)
        if type(x) ~= "number" then return nil end
        return x, y, z, call("ENTITY::GET_ENTITY_HEADING", "h->f32", e) or 0
    end
    function P.still(e) return (call("ENTITY::GET_ENTITY_SPEED", "h->f32", e) or 9) < 0.3 end
    function P.dead(e) return call("ENTITY::IS_ENTITY_DEAD", "h->b", e) == true or (call("VEHICLE::GET_VEHICLE_ENGINE_HEALTH", "h->f32", e) or 1) < 0.02 end
    -- Somebody sits in it (he himself included). When the game does not say, somebody does.
    function P.occupied(e)
        for seat = -1, 6 do
            if call("VEHICLE::IS_VEHICLE_SEAT_FREE", "h,i32->b", e, seat) ~= true then
                local who = call("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", e, seat)
                if who == nil or valid(who) then return true end
            end
        end
        return P.mine(e)
    end
    -- Worth a repair. dirty: the dirt counts too.
    function P.hurt(e, dirty)
        return (call("VEHICLE::GET_VEHICLE_ENGINE_HEALTH", "h->f32", e) or 1) < 0.98 or (call("VEHICLE::GET_VEHICLE_BODY_HEALTH", "h->f32", e) or 1) < 0.98
            or (call("VEHICLE::_GET_VEHICLE_PERMANENT_DEFORMATION", "h->f32", e) or 0) > 0.02
            or dirty == true and (call("VEHICLE::GET_VEHICLE_DIRT_LEVEL", "h->f32", e) or 0) > 0.3
    end
    -- Its damage, as its record keeps it: { engine, body, dead ; tires: one bit each, nil when it has not four wheels }.
    local four = { 0, 1, 4, 5 }                             -- the game's number of a tire: fl, fr, rl, rr
    local function wheels(e) return call("VEHICLE::_GET_VEHICLE_WHEEL_COUNT", "h->i32", e) == 4 end
    function P.wear(e)
        local r = { engine = call("VEHICLE::GET_VEHICLE_ENGINE_HEALTH", "h->f32", e) or 1, body = call("VEHICLE::GET_VEHICLE_BODY_HEALTH", "h->f32", e) or 1, dead = P.dead(e) }
        if wheels(e) then
            r.tires = 0
            for i, n in ipairs(four) do if call("VEHICLE::IS_VEHICLE_TYRE_BURST", "h,i32,b->b", e, n, false) == true then r.tires = r.tires + 2 ^ (i - 1) end end
        end
        return r
    end
    -- Gives it back. engine, body: what they should read.
    function P.wound(e, engine, body, tires)
        if engine < 0.98 then call("VEHICLE::SET_VEHICLE_ENGINE_HEALTH", "h,f32->", e, 1 - (1 - math.max(Port.LEAST[1], engine)) / Port.TAKES) end
        if body < 0.98 then call("VEHICLE::SET_VEHICLE_BODY_HEALTH", "h,f32->", e, math.max(Port.LEAST[2], body)) end
        if tires > 0 and wheels(e) then
            for i, n in ipairs(four) do
                if math.floor(tires / 2 ^ (i - 1)) % 2 == 1 then call("VEHICLE::SET_VEHICLE_TYRE_BURST", "h,i32,b,f32->", e, n, true, 1000) end
            end
        end
    end
    function P.fix(e)
        call("VEHICLE::SET_VEHICLE_FIXED", "h->", e)
        P.clean(e)
    end
    function P.clean(e)
        call("VEHICLE::_RESET_ALL_VEHICLE_DIRT", "h->", e)
        call("VEHICLE::SET_VEHICLE_DIRT_LEVEL", "h,f32->", e, 0)
    end
    -- Held by a mission, or by a script that is not ours: not to be touched.
    function P.story(e)
        local treated = call("VEHICLE::_IS_VEHICLE_TREATED_AS_MISSION", "h->b", e)
        local held, ours = call("ENTITY::IS_ENTITY_A_MISSION_ENTITY", "h->b", e), call("ENTITY::DOES_ENTITY_BELONG_TO_THIS_SCRIPT", "h->b", e)
        log("VCL|GARAGE|WHOSE|treated=" .. tostring(treated) .. "|held=" .. tostring(held) .. "|ours=" .. tostring(ours))
        if held ~= false and ours ~= true then return true end
        -- "Treated as a mission's" tells nothing: the game says it of every new vehicle without doors, a motorcycle, a quad, a golf cart, a
        -- forklift (30 Dec 2026, 28 models made by VCL), and of none with doors. It is only logged.
        return false
    end
    function P.known(e) return Models.known(call("ENTITY::GET_ENTITY_MODEL", "h->u64", e)) end
    -- Whether the game has this vehicle now: a mod may have brought it, and be gone. nil: the game does not say.
    function P.available(model)
        local valid = call("STREAMING::IS_MODEL_VALID", "u64->b", model)
        if valid == nil then return nil end
        return valid == true and call("STREAMING::IS_MODEL_A_VEHICLE", "u64->b", model) ~= false
    end
    -- A model the game's own list has not, and that the game itself says to be a car, a motorcycle or a quad. No name of a mod is looked at.
    function P.road(e) return P.road_model(call("ENTITY::GET_ENTITY_MODEL", "h->u64", e)) end
    function P.road_model(model)
        if type(model) ~= "string" or P.available(model) ~= true then return false end
        for _, name in ipairs({ "VEHICLE::IS_THIS_MODEL_A_CAR", "VEHICLE::IS_THIS_MODEL_A_BIKE", "VEHICLE::IS_THIS_MODEL_A_QUADBIKE" }) do
            if call(name, "u64->b", model) == true then return true end
        end
        return false
    end
    -- The game says of this model that it is none of the three (nil: it does not say).
    function P.no_car(model)
        for _, name in ipairs({ "VEHICLE::IS_THIS_MODEL_A_CAR", "VEHICLE::IS_THIS_MODEL_A_BIKE", "VEHICLE::IS_THIS_MODEL_A_QUADBIKE" }) do
            if call(name, "u64->b", model) ~= false then return false end
        end
        return true
    end
    local sizes = {}
    function P.size(e) return P.size_of(call("ENTITY::GET_ENTITY_MODEL", "h->u64", e)) end
    function P.size_of(model)
        if type(model) ~= "string" then return nil end
        local s = sizes[model]
        if not s then
            local a, b = buffer.create(16), buffer.create(16)
            call("MISC::GET_MODEL_DIMENSIONS", "u64,buf,buf->", model, a, b)
            s = { buffer.readf32(b, 0) - buffer.readf32(a, 0), buffer.readf32(b, 4) - buffer.readf32(a, 4), buffer.readf32(b, 8) - buffer.readf32(a, 8) }
            if s[1] <= 0.2 or s[2] <= 0.2 then return nil end
            sizes[model] = s
        end
        return s[1], s[2], s[3]
    end

    -- PARTS -----------------------------------------------------------------------------------------------------------------
    -- An array the game's scripts are given: a pointer to { +8 count, +12 room, +16 stride, +40 the numbers }. Read only, all checked.
    local function array(name, sig, ...)
        local b = buffer.create(64)
        local args = table.pack(...)
        args[args.n + 1] = b
        if not pcall(N.call, name, sig, table.unpack(args, 1, args.n + 1)) then return nil end
        local at = buffer.readu32(b, 0) + buffer.readu32(b, 4) * 4294967296
        if at < 65536 then return nil end
        -- (one reading asks Windows about a block of gigabytes, up to 20 ms: the head and the first numbers are read together)
        P.reads = P.reads + 1
        local okH, head = pcall(vise.memory.read, at + 8, 32 + Port.FIRST * 4)
        local both = okH and head ~= nil
        if not both then okH, head = pcall(vise.memory.read, at + 8, 12) end
        if not okH or not head then return nil end
        local count, room, stride = buffer.readu32(head, 0), buffer.readu32(head, 4), buffer.readu32(head, 8)
        if count > room or count > 1000 then return nil end
        if count == 0 then return {} end
        if stride ~= 4 then return nil end
        if both and count <= Port.FIRST then
            local out = table.create(count)
            for i = 1, count do out[i] = buffer.readu32(head, 28 + i * 4) end
            return out
        end
        local okD, data = pcall(vise.memory.read, at + 40, count * 4)
        if not okD or not data then return nil end
        local out = {}
        for i = 1, count do out[i] = buffer.readu32(data, i * 4 - 4) end
        return out
    end
    local function on(e) return array("VEHICLE::_GET_MOD_ITEMS_ON_VEHICLE", "h,buf->", e) end
    local slots = {}
    local function slot_of(part)
        local s = slots[part]
        if s == nil then
            s = call("VEHICLE::_GET_VEHICLE_MOD_ITEM_SLOT", "u32->u32", part)
            if type(s) ~= "number" or s == 4294967295 then s = false end
            slots[part] = s
        end
        return s
    end
    -- The trackers a chase puts on a car are no part of it.
    local TRACKER = { [0x8BC8BE8D] = true, [0x3A402C7E] = true, [0xBCD8A25F] = true, [0x2147F71C] = true, [0x6CFDDD3E] = true }

    local function plate(e)
        P.slow = P.slow + 1
        local b = buffer.create(16)
        local n = call("VISE::_GET_VEHICLE_PLATE_TEXT", "h,buf,i32->i32", e, b, 16)
        if type(n) ~= "number" or n < 0 or n > 15 then return nil end
        return (string.gsub(string.gsub(buffer.readstring(b, 0, n), "%z.*", ""), "%s+$", ""))
    end
    P.plate = plate
    -- A short plate stands in the middle of the eight signs the game shows: "LAB901" is read back " LAB901 " (seen on 30 Dec 2026).
    -- Two plates are the same whatever stands round them.
    local function bare(s) return type(s) == "string" and (string.gsub(string.gsub(s, "^%s+", ""), "%s+$", "")) or s end
    P.bare = bare
    -- The record of a car: { model, plate, ptype, state, items }, or nil and why. known (optional): its plate, when it was just read.
    function P.look(e, known)
        local model, text, items = call("ENTITY::GET_ENTITY_MODEL", "h->u64", e), known or plate(e), on(e)
        if type(model) ~= "string" or not string.match(model, "^0x%x+$") or #model ~= 18 or not text or not items or #items == 0 or #items > Port.PARTS then return nil, "unread" end
        if string.find(text, "[|%c]") then return nil, "unread" end
        local r = { model = string.gsub(model, "0x(%x+)", function(d) return "0x" .. string.upper(d) end), plate = text,
            ptype = call("VEHICLE::GET_VEHICLE_PLATE_TYPE", "h->i32", e) or 0, items = {}, state = {} }
        for _, i in ipairs(items) do
            if not TRACKER[i] then
                if not slot_of(i) then return nil, "parts" end
                r.items[#r.items + 1] = i
            end
        end
        r.state.dirt = call("VEHICLE::GET_VEHICLE_DIRT_LEVEL", "h->f32", e) or 0
        r.state.inside = call("VEHICLE::_GET_INTERIOR_DIRT_LEVEL", "h->f32", e) or 0
        r.state.mud = call("VEHICLE::_GET_MUD_LEVEL", "h->f32", e) or 0
        local room, level = buffer.create(16), buffer.create(16)
        call("VEHICLE::_GET_VEHICLE_PETROL_CAPACITY_AND_LEVEL", "h,buf,buf->", e, room, level)
        local all = buffer.readf32(room, 0)
        r.state.fuel = all > 0 and buffer.readf32(level, 0) / all or 1
        r.state.preset = (P.presets(e) or {})[1]
        if r.state.preset == P.plain[r.model] then r.state.preset = nil end      -- (as every new one: no need to keep it)
        P.ways(e, r.state)
        return r
    end
    P.worn = on
    -- THE KIT. A police car is the plain model on another kit, and the parts of one kit do not go on the other. A new car always has the plain one.
    -- The kit is changed by a preset of it, on a car that was just made, and by nothing else (Kerosene's notes, December 2026: SET_VEHICLE_MOD_KIT
    -- does nothing). The game lists the presets of the kit a car HAS: so one of them, kept in the record, is enough to find the kit again.
    -- NOT seen in game by VCL yet. The list of a kit is read once (it is slow, as every list).
    local kits = {}
    P.plain = {}                                            -- [model] = the first preset of the kit a new one has, once one was made
    function P.presets(e)
        local kit = call("VISE::_GET_VEHICLE_MOD_KIT_HASH", "h->u32", e)
        if type(kit) ~= "number" or kit == 0 then return nil end
        if not kits[kit] then
            local list = array("VEHICLE::_GET_POSSIBLE_PRESETS_FOR_VEHICLE", "h,buf->", e)
            if not list or #list == 0 then return nil end
            kits[kit] = list
        end
        return kits[kit]
    end
    function P.preset(e, preset) call("VEHICLE::_APPLY_VEHICLE_PRESET_BY_HASH", "h,u32->", e, preset) end
    -- Puts a new car on the kit of its record (preset: nil, the one it has). True when it had another one: its parts are others in a moment.
    function P.rekit(e, preset, model)
        if not preset and P.plain[model] then return false end
        local list = P.presets(e)
        if not list then return false end
        P.plain[model] = list[1]
        if not preset then return false end
        for _, i in ipairs(list) do if i == preset then return false end end
        P.preset(e, preset)
        return true
    end
    -- What no part says: the roof of a convertible is down, the tires cannot burst. 1, or nil.
    function P.ways(e, state)
        local open = call("VEHICLE::IS_VEHICLE_A_CONVERTIBLE", "h,b->b", e, false) == true and call("VEHICLE::GET_CONVERTIBLE_ROOF_STATE", "h->u32", e) or 0
        state.roof = (open == 1 or open == 2) and 1 or nil
        state.tough = call("VEHICLE::GET_VEHICLE_TYRES_CAN_BURST", "h->b", e) == false and 1 or nil
    end
    function P.tinted(e) return call("VEHICLE::_GET_VEHICLE_WINDOW_TINT", "h->i32", e) == 1 end
    -- Its handling, as far as VISE tells it: { [field] = number }.
    function P.tune(e)
        local out = {}
        for _, name in ipairs(Port.TUNE) do
            local ok, v = call("VISE::_GET_VEHICLE_HANDLING_F32", "h,u32->b,f32", e, u32(name))
            if ok == true and type(v) == "number" then out[name] = v end
        end
        return out
    end
    local kinds = nil
    -- What this part is to him: "paint", "wheels"... ; nil: a part like another.
    function P.kind(part)
        if not kinds then
            kinds = {}
            for _, k in ipairs(Port.KINDS) do for _, s in ipairs(k[2]) do kinds[type(s) == "number" and s or u32(s)] = k[1] end end
        end
        local r = buffer.create(16)
        local ok, yes = pcall(N.call, "VEHICLE::_GET_PURCHASABLE_PAINT_RGB", "u32,buf,buf,buf->b", part, r, buffer.create(16), buffer.create(16))
        return kinds[slot_of(part) or 0] or ok and yes == true and "paint" or nil
    end
    -- What the car has too much and what it lacks: the parts to take off (those whose slot gets nothing else), the parts to put on, how many differ.
    -- now (optional): its parts, when they were just read (P.worn).
    function P.compare(e, want, now)
        now = now or on(e)
        if not now then return nil end
        local has, wants, filled, off, put, n = {}, {}, {}, {}, {}, 0
        for _, i in ipairs(now) do has[i] = true end
        for _, i in ipairs(want) do
            wants[i] = true
            if not has[i] then put[#put + 1], filled[slot_of(i) or 0], n = i, true, n + 1 end
        end
        for _, i in ipairs(now) do
            if not wants[i] and not TRACKER[i] then
                n = n + 1
                if not filled[slot_of(i) or 0] then off[#off + 1] = i end
            end
        end
        return off, put, n
    end
    function P.put(e, part) call("VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE", "h,u32,b->", e, part, false) end
    function P.take_off(e, part) call("VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE", "h,u32->", e, part) end
    function P.current(e, slot) return call("VEHICLE::_GET_CURRENT_MOD_ITEM_IN_SLOT_ON_VEHICLE", "h,u32->u32", e, slot) or 0 end
    function P.slot(part) return slot_of(part) or nil end
    -- The slot of this part, when the game lists it for this very car.
    function P.offered(e, part)
        local slot = slot_of(part)
        for _, i in ipairs(slot and array("VEHICLE::_GET_MOD_ITEMS_IN_SLOT_ON_VEHICLE", "h,u32,buf->", e, slot) or {}) do if i == part then return slot end end
        return nil
    end
    -- Every part of it but the trackers, or nil.
    function P.parts(e)
        local out = {}
        for _, i in ipairs(on(e) or {}) do if not TRACKER[i] then out[#out + 1] = i end end
        return #out > 0 and out or nil
    end
    -- Something is on each of the seven slots of the wheels.
    function P.whole(e)
        for _, slot in ipairs(Port.WHEELS) do if P.current(e, slot) == 0 then return false end end
        return true
    end
    -- The rims of Port.RIMS the game lists for this very car: { { name, part }, ... }, or nil and why.
    function P.rims(e)
        local listed, out = {}, {}
        for _, i in ipairs(P.whole(e) and array("VEHICLE::_GET_MOD_ITEMS_IN_SLOT_ON_VEHICLE", "h,u32,buf->", e, Port.RIM) or {}) do listed[i] = true end
        for n, part in ipairs(Port.RIMS) do if listed[part] then out[#out + 1] = { name = "Rim " .. n, part = part } end end
        if #out == 0 then return nil, "no_rims" end
        return out
    end

    -- PAINT --------------------------------------------------------------------------------------------------------------------
    P.RIM = Port.RIM
    function P.coat(n) if n == 3 then return Port.RIM_COLOR end return u32(n == 2 and "PAINT2_COLOUR" or "PAINT1_COLOUR") end
    local palettes = {}
    function P.colors(e, coat)
        local slot = P.coat(coat)
        local key = tostring(call("ENTITY::GET_ENTITY_MODEL", "h->u64", e)) .. ":" .. slot
        if palettes[key] then return palettes[key] end
        local all = array("VEHICLE::_GET_MOD_ITEMS_IN_SLOT_ON_VEHICLE", "h,u32,buf->", e, slot)
        if not all or #all == 0 then return nil, "color" end
        local r, g, b = buffer.create(16), buffer.create(16), buffer.create(16)
        local best, cost = {}, {}
        for n = 1, math.min(#all, 400) do
            local ok, yes = pcall(N.call, "VEHICLE::_GET_PURCHASABLE_PAINT_RGB", "u32,buf,buf,buf->b", all[n], r, g, b)
            if ok and yes == true then
                local cr, cg, cb = buffer.readi32(r, 0), buffer.readi32(g, 0), buffer.readi32(b, 0)
                for k, c in ipairs(Port.COLORS) do
                    local d = (cr - c[2]) ^ 2 + (cg - c[3]) ^ 2 + (cb - c[4]) ^ 2
                    if not cost[k] or d < cost[k] then best[k], cost[k] = { name = c[1], part = all[n], r = cr, g = cg, b = cb }, d end
                end
            end
        end
        local out, used = {}, {}
        for k = 1, #Port.COLORS do
            if best[k] and cost[k] < 5000 and not used[best[k].part] then used[best[k].part] = true out[#out + 1] = best[k] end
        end
        if #out == 0 then return nil, "color" end
        palettes[key] = out
        return out
    end

    -- MAKING AND REMOVING --------------------------------------------------------------------------------------------------------
    function P.load(model)
        if call("STREAMING::HAS_MODEL_LOADED", "u64->b", model) == true then return true end
        call("STREAMING::REQUEST_MODEL", "u64->", model)
        return false
    end
    -- The number of a demand, or nil when the game takes none now.
    function P.make(model, x, y, z, h)
        local t = call("VISE::_CREATE_VEHICLE_TRACKED", "u64,v3,f32->u32", model, x, y, z, h)
        return type(t) == "number" and t > 0 and t or nil
    end
    -- "wait", "ready" and the car, or "failed".
    function P.made(ticket)
        local state, e = call("VISE::_CREATE_RESULT", "u32->i32,h", ticket)
        if state == 1 then return "wait" end
        call("VISE::_CREATE_RELEASE", "u32->", ticket)
        if state == 2 and P.exists(e) then return "ready", e end
        return "failed"
    end
    -- Kept: the game leaves it, and it is open to him (a car of the street could still ask for a slim jim, seen on 28 Dec 2026)
    -- and starts without being hotwired (measured the same day: only this one does it, not SET_VEHICLE_NEEDS_TO_BE_HOTWIRED).
    function P.keep(e)
        call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", e, true, true)
        call("VEHICLE::SET_VEHICLE_DOORS_LOCKED", "h,i32->", e, 1)
        pcall(call, "VEHICLE::_SET_VEHICLE_NEEDS_KEYS", "h,b->", e, false)
    end
    function P.free(e)
        local b = buffer.create(16)
        buffer.writestring(b, 0, e, 16)
        call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", b)
    end
    function P.delete(e)
        if not P.exists(e) then return end
        P.keep(e)
        local b = buffer.create(16)
        buffer.writestring(b, 0, e, 16)
        call("ENTITY::DELETE_ENTITY", "buf->", b)
    end
    function P.hide(e, yes)
        call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", e, not yes)
        call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", e, yes)
    end
    -- The last touch, once its parts are on. Never its health, see above.
    -- The game gives a new car a plate of its own a moment after it is made, over the one it was given (seen on 28 Dec 2026): looked
    -- at again for a while. True when it had to be put back.
    function P.wrong_plate(e, c) return c.plate ~= "" and bare(plate(e)) ~= bare(c.plate) end
    function P.set_plate(e, c)
        if c.plate == "" then return end
        P.slow = P.slow + 1
        call("VISE::_SET_VEHICLE_PLATE_TEXT", "h,str->b", e, c.plate)
    end
    function P.finish(e, c)
        call("VEHICLE::SET_VEHICLE_DIRT_LEVEL", "h,f32->", e, c.state.dirt or 0)
        call("VEHICLE::_SET_INTERIOR_DIRT_LEVEL", "h,f32->", e, c.state.inside or 0)
        call("VEHICLE::_SET_MUD_LEVEL_FOR_VEHICLE", "h,f32->", e, c.state.mud or 0)
        call("VEHICLE::_SET_PETROL_LEVEL_FRACTION", "h,f32->", e, math.max(0.05, c.state.fuel or 1))
        if c.state.roof == 1 and call("VEHICLE::IS_VEHICLE_A_CONVERTIBLE", "h,b->b", e, false) == true then call("VEHICLE::LOWER_CONVERTIBLE_ROOF", "h,b->", e, true) end
        if c.state.tough == 1 then call("VEHICLE::SET_VEHICLE_TYRES_CAN_BURST", "h,b->", e, false) end
        call("VEHICLE::SET_VEHICLE_IS_STOLEN", "h,b->", e, false)
        call("VEHICLE::SET_VEHICLE_HAS_BEEN_OWNED_BY_PLAYER", "h,b->", e, true)
        call("VEHICLE::SET_VEHICLE_DOORS_LOCKED", "h,i32->", e, 1)
        call("VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY", "h,b,i32,b->b", e, true, 0, false)
        call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", c.model)
    end

    -- PLACES ------------------------------------------------------------------------------------------------------------------------
    -- The vehicles near a point, or nil when the game cannot tell them all: its reserve for these lists is shared by every script
    -- (vcl_nearby). Emptied by one of them, a search finds nothing and says nothing of it. So what is always there is looked for
    -- first: the player, or the car he sits in.
    local blind = false
    local function near(x, y, z, r)
        local out = {}
        local n, found = Nearby.each(call, N.handle_valid, 2, x, y, z, r, 200, function(e)
            if P.exists(e) and call("ENTITY::IS_ENTITY_A_VEHICLE", "h->b", e) == true then out[#out + 1] = e end
        end)
        local all = n ~= nil and type(found) == "number" and found <= n
        if all and #out == 0 then
            local mx, my, mz = P.me()
            local me, car = ped(), nil
            car, all = car_of(me), false
            if mx then
                for _, kind in ipairs({ 1, 2 }) do
                    if not all then Nearby.each(call, N.handle_valid, kind, mx, my, mz, 3, 200, function(e) all = all or e == me or e == car end) end
                end
            end
        end
        if blind ~= not all then
            blind = not all
            log("VCL|GARAGE|" .. (blind and "NO_LIST|the game does not tell what stands there: no car is put back" or "LIST|the game tells again"))
        end
        return all and out or nil
    end
    -- How far x, y is along the place and across it.
    local function within(s, x, y)
        local fx, fy, dx, dy = -math.sin(s.h), math.cos(s.h), x - s.x, y - s.y
        return math.abs(dx * fx + dy * fy), math.abs(dx * fy - dy * fx)
    end
    P.within = within
    -- Nothing stands there: the ground answers at its height (the world is loaded), no vehicle, not the player.
    function P.clear(s)
        -- A place of a parking (s.l, s.w) has walls and pillars at its edges, and other places against it.
        local long, wide = s.l and s.l / 2 - 0.35 or 2.6, s.w and min(1.1, s.w / 2 - 0.2) or 1.1
        local along, across = s.l and s.l - 1 or Port.BODY.along, s.w and s.w - 0.6 or Port.BODY.across
        local _, _, g = opts.ray(s.x, s.y, s.z + 2.2, s.x, s.y, s.z - 1.5)
        if not g or math.abs(g - s.z) > 0.6 then return false end
        local x, y, z = P.me()
        if x and math.abs(z - s.z) < 4 then
            local a, b = within(s, x, y)
            if a < (s.l and long + 0.5 or 4) and b < (s.w and wide + 0.4 or 2) then return false end
        end
        -- Nor anything a ray meets: a car no list tells of, a thing left there.
        local fx, fy = -math.sin(s.h), math.cos(s.h)
        for _, k in ipairs({ { long, 0, -long, 0 }, { 1.6, wide, 1.6, -wide }, { 0, wide, 0, -wide }, { -1.6, wide, -1.6, -wide } }) do
            if opts.ray(s.x + fx * k[1] + fy * k[2], s.y + fy * k[1] - fx * k[2], g + 0.8, s.x + fx * k[3] + fy * k[4], s.y + fy * k[3] - fx * k[4], g + 0.8) then return false end
        end
        local cars = near(s.x, s.y, s.z, 9)
        if not cars then return false end
        for _, e in ipairs(cars) do
            local cx, cy, cz = P.pos(e)
            if not cx then return false end
            local a, b = within(s, cx, cy)
            if math.abs(cz - s.z) < 4 and a < along and b < across then return false end
        end
        return true
    end
    -- The same car: its model, and its plate (when one is told).
    function P.like(e, c)
        local model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", e)
        return type(model) == "string" and string.upper(model) == string.upper(c.model)
    end
    function P.same(e, c) return P.like(e, c) and (c.plate == nil or bare(plate(e)) == bare(c.plate)) end
    -- Is it this record: its model, its parts but a few, then only its plate, the slowest of the three? seen: what was already read of this car
    -- for another record (a table, empty at first). Returns also the parts to take off and to put on.
    function P.is(e, c, want, seen)
        if not P.like(e, c) then return false end
        if seen.worn == nil then seen.worn = on(e) or false end
        if not seen.worn then return false end
        local off, put, n = P.compare(e, want, seen.worn)
        if n > Port.ALIKE then return false end
        if c.plate ~= nil then
            if seen.plate == nil then seen.plate = plate(e) or false end
            if bare(seen.plate) ~= bare(c.plate) then return false end
        end
        return true, off, put
    end
    -- The cars round him, or nil when the game cannot tell ; and is a car one that a script asked the game to keep?
    -- Measured in game on 28 Dec 2026: such a car, left behind, exists no more from 180 m or so, and the game itself puts it back where it
    -- stood when he returns, plate, parts and all, UNDER ANOTHER HANDLE. The cars the game parks by itself are not kept ones.
    function P.around(r)
        local x, y, z = P.me()
        if not x then return nil end
        return near(x, y, z, r)
    end
    function P.kept(e) return call("ENTITY::IS_ENTITY_A_MISSION_ENTITY", "h->b", e) == true end
    -- A car that is this record, on its place, or nil ; then whether the game could tell ; then the parts it lacks. Model and plate are not enough, nor is the
    -- neighbourhood: the game parks the same car again, plate and all, where he took it (seen on 28 Dec 2026, 10 m from the place).
    -- So it stands on the place, and wears the parts of the record.
    -- (its plate and its parts are slow to read, and a car like his may stand there for an hour: see Port.OFTEN)
    local others = {}
    function P.find(c, x, y, z, want)
        local cars, was = near(x, y, z, 3), others[c.uid or c]
        local now = nil
        for _, e in ipairs(cars or {}) do
            local o = was and was.items == c.items and was.plate == c.plate and was[e] or nil
            if o and o.skip > 0 then
                o.skip = o.skip - 1
            else
                local his, _, put = false, nil, nil
                if not P.dead(e) then his, _, put = P.is(e, c, want, {}) end
                if his then others[c.uid or c] = nil return e, true, put end
                o = o or { n = 0 }
                o.n = o.n + 1
                o.skip = o.n < Port.OFTEN and 0 or math.min(Port.SELDOM, 2 ^ (o.n - Port.OFTEN))
            end
            now = now or { items = c.items, plate = c.plate }
            now[e] = o
        end
        others[c.uid or c] = now
        return nil, cars ~= nil
    end
    -- The game parks cars of its own along the streets: not on a place of the player. NOT seen in game yet ; refused, the place waits to be free.
    function P.reserve(s, yes)
        call("VEHICLE::SET_ALL_VEHICLE_GENERATORS_ACTIVE_IN_AREA", "v3,v3,b->", s.x - 3, s.y - 3, s.z - 3, s.x + 3, s.y + 3, s.z + 3, not yes)
    end

    -- A handle as a text, and back.
    function P.tell(e) return (string.gsub(e, ".", function(c) return string.format("%02x", string.byte(c)) end)) end
    function P.from(text)
        if type(text) ~= "string" or #text ~= 32 then return nil end
        local e = string.gsub(text, "%x%x", function(h) return string.char(tonumber(h, 16)) end)
        return e ~= NOBODY and P.exists(e) and e or nil
    end
    return P
end

return Port
