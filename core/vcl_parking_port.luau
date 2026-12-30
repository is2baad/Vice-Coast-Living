-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL parking port: the calls to the game of vcl_parking and vcl_lift. Every one is guarded: one the game refuses is said once in
-- the log, and answers nil.
--
-- A car is moved whole, with whoever sits in it. Seen working in game on 29 Dec 2026 (VISE 1.2.0): moved 70 m down into a room of
-- ours by SET_ENTITY_COORDS_NO_OFFSET, SET_ENTITY_HEADING and SET_ENTITY_VELOCITY, then set on its wheels by
-- SET_VEHICLE_ON_GROUND_PROPERLY: driver kept, engine on, driven at 7 m/s over the joints of the floor.

local Nearby = require("vcl_nearby")
local Guard = require("vcl_parking_guard")

local Port = {}
Port.LIFT = 8                -- metres over the place a car is turned at (P.put)

-- opts: log(line) ; vise (tests): another game ; camera() -> x, y, z, pitch, yaw (optional, for the sounds)
function Port.new(opts)
    opts = opts or {}
    local vise = opts.vise or vise
    local N = vise.native
    local P, refused, log = {}, {}, opts.log or function() end
    local function told(name, ok, ...)              -- (asked hundreds of times a second: no table for each answer)
        if ok then return ... end
        if not refused[name] then
            refused[name] = true
            log("VCL|PARKING|REFUSED|" .. name .. "|" .. string.sub(tostring((...)), 1, 120))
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

    -- HIM -------------------------------------------------------------------------------------------------------------
    -- The car he drives, or nil.
    function P.driving()
        local p = ped()
        local v = p and call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", p, false)
        if valid(v) and call("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", v, -1) == p then return v end
        return nil
    end
    -- In a car, at any seat.
    function P.seated()
        local p = ped()
        return p ~= nil and call("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", p, false, false, false) == true
    end
    function P.alive()
        local p = ped()
        return p ~= nil and call("PED::IS_PED_DEAD_OR_DYING", "h,b->b", p, true) ~= true
    end
    -- Who is played now: another handle is another character. And is he, or the car he drives, in water?
    function P.who() return ped() end
    function P.wades(e)
        e = e or ped()
        return e ~= nil and call("ENTITY::IS_ENTITY_IN_WATER", "h->b", e) == true
    end
    function P.mission() return call("VISE::_IS_MISSION_ACTIVE", "->b") == true end

    -- A CAR ------------------------------------------------------------------------------------------------------------
    function P.exists(e) return valid(e) and call("ENTITY::DOES_ENTITY_EXIST", "h->b", e) == true end
    function P.pos(e)
        local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", e, true)
        if type(x) ~= "number" then return nil end
        return x, y, z, call("ENTITY::GET_ENTITY_HEADING", "h->f32", e) or 0
    end
    function P.speed(e) return call("ENTITY::GET_ENTITY_SPEED", "h->f32", e) or 99 end
    local sizes = {}
    -- Across, along, high ; then how far its origin is over its lowest point. nil when the game does not say.
    function P.size(e)
        local model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", e)
        if type(model) ~= "string" then return nil end
        local s = sizes[model]
        if not s then
            local a, b = buffer.create(16), buffer.create(16)
            call("MISC::GET_MODEL_DIMENSIONS", "u64,buf,buf->", model, a, b)
            s = { buffer.readf32(b, 0) - buffer.readf32(a, 0), buffer.readf32(b, 4) - buffer.readf32(a, 4), buffer.readf32(b, 8) - buffer.readf32(a, 8), -buffer.readf32(a, 8) }
            if s[1] <= 0.2 or s[2] <= 0.2 then return nil end
            sizes[model] = s
        end
        return s[1], s[2], s[3], s[4]
    end
    -- Does it pull something? (A trailer does not go where its car is put.)
    function P.unseen(e) return call("ENTITY::IS_ENTITY_VISIBLE", "h->b", e) == false end
    function P.trailer(e) return call("VEHICLE::IS_VEHICLE_ATTACHED_TO_TRAILER", "h->b", e) == true end
    function P.hold(e, on) call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", e, on == true) end
    -- Turned over the place, not on it: set down first, it lay across the cars on both sides for an instant and threw one 1.3 to 2.3 m away
    -- (measured in game on 30 Dec 2026 ; turned in the air: under 0.1 m).
    function P.put(e, x, y, z, h)
        call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", e, x, y, z + Port.LIFT, false, false, false, 0)
        call("ENTITY::SET_ENTITY_HEADING", "h,f32->", e, h)
        call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", e, x, y, z, false, false, false, 0)
        call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", e, 0, 0, 0)
        return true
    end
    function P.settle(e) return call("VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY", "h,b,i32,b->b", e, true, 0, false) == true end
    function P.start(e) call("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", e, true, true, false) end
    -- Not on its side. When the game does not say, it is not.
    function P.upright(e) return call("ENTITY::IS_ENTITY_UPRIGHT", "h,f32->b", e, 30) ~= false end
    -- Kept by the game while it is with us. Returns whether it was already.
    function P.keep(e)
        local was = call("ENTITY::IS_ENTITY_A_MISSION_ENTITY", "h->b", e) == true
        if not was then call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", e, true, true) end
        return was
    end
    function P.release(e)
        local b = buffer.create(16)
        buffer.writestring(b, 0, e, 16)
        call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", b)
    end

    -- The game parks no car of its own on a place (as vcl_garage_port ; not seen in game yet).
    function P.reserve(s, yes)
        call("VEHICLE::SET_ALL_VEHICLE_GENERATORS_ACTIVE_IN_AREA", "v3,v3,b->", s.x - 3, s.y - 3, s.z - 3, s.x + 3, s.y + 3, s.z + 3, not yes)
    end

    -- THE PLACE ----------------------------------------------------------------------------------------------------------
    -- First thing met between two points, `but` (a car, or him) left aside: x, y, z.
    function P.ray(ax, ay, az, bx, by, bz, but)
        local p = but or ped()
        if not p then return nil end
        local id = call("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE", "v3,v3,i32,h,i32->i32", ax, ay, az, bx, by, bz, -1, p, 4)
        if not id or id == 0 then return nil end
        local hit, xyz, normal, entity = buffer.create(16), buffer.create(16), buffer.create(16), buffer.create(16)
        local code = call("SHAPETEST::GET_SHAPE_TEST_RESULT", "i32,buf,buf,buf,buf,b->i32", id, hit, xyz, normal, entity, false)
        if code ~= 2 or buffer.readi32(hit, 0) == 0 then return nil end
        return buffer.readf32(xyz, 0), buffer.readf32(xyz, 4), buffer.readf32(xyz, 8)
    end
    -- The height of the water over or under this point of the map, nil when there is none. The game has pools of it under some streets:
    -- 25 m wide, 18 m under Bayside Tower ; a car put lower than that floated up to our ceiling (seen in game, 29 Dec 2026). A person does not.
    -- Only true near him: the water of the map is not loaded further than some 50 m.
    function P.water(x, y, z)
        local b = buffer.create(16)
        if call("WATER::GET_WATER_HEIGHT_NO_WAVES", "v3,buf->b", x, y, z, b) ~= true then return nil end
        return buffer.readf32(b, 0)
    end
    function P.loaded(x, y, z) return call("ENTITY::HAS_COLLISION_LOADED_AROUND_POSITION", "v3->b", x, y, z) == true end
    -- kind 1: people alive, him apart ; 2: vehicles. { { e, x, y, z, h }, ... }, or nil when the game cannot tell them all.
    function P.near(kind, x, y, z, r)
        local out, me = {}, ped()
        local n, found = Nearby.each(call, N.handle_valid, kind, x, y, z, r, 200, function(e)
            if e ~= me and P.exists(e) and (kind == 1 and call("PED::IS_PED_DEAD_OR_DYING", "h,b->b", e, true) ~= true
                or kind == 2 and call("ENTITY::IS_ENTITY_A_VEHICLE", "h->b", e) == true) then
                local ex, ey, ez, eh = P.pos(e)
                if ex then out[#out + 1] = { e = e, x = ex, y = ey, z = ez, h = eh } end
            end
        end)
        if n == nil or type(found) ~= "number" or found > n then return nil end
        return out
    end
    function P.riding(e) return call("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", e, false, false, false) == true end
    function P.send(e, x, y, z, h)
        call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", e, x, y, z, false, false, false, 0)
        call("ENTITY::SET_ENTITY_HEADING", "h,f32->", e, h or 0)
    end

    -- Who sits where, who pulls, who fights, who is with him (vcl_parking_guard).
    Guard.port(P, call, valid, ped)

    -- Our own sounds (tools/build_sounds.py). A missing one never stops anything.
    local mute = {}
    function P.sound(name, x, y, z)
        local audio = vise.audio
        if mute[name] or not audio or not audio.play_at then return nil end
        if audio.listener and opts.camera then
            local cx, cy, cz, _, yaw = opts.camera()
            if cx then pcall(audio.listener, cx, cy, cz, yaw) end
        end
        local ok, id = pcall(audio.play_at, "vcl_assets/" .. name .. ".wav", x, y, z, { near = 3, far = 30, volume = 0.6 })
        if not ok or id == nil then
            mute[name] = true
            log("VCL|PARKING|MUTE|" .. name .. "|" .. tostring(id))
            return nil
        end
        return id
    end
    function P.quiet(id) if id and vise.audio and vise.audio.stop then pcall(vise.audio.stop, id) end end
    return P
end

-- The panel of the lift: the side menu of VCL, the one of the key O. rows: { text, note, fn or nil: only read }. Returns what opens it
-- (o.menu) and what closes it (o.unmenu). It is closed before a row does its work.
function Port.panel(UI)
    local own = nil
    local function shut() if own and UI.is_open(own) then UI.close_all() end own = nil end
    return function(title, rows, closed)
        local list = {}
        for i, r in ipairs(rows) do
            list[i] = r.fn and UI.action(r.text, function()
                shut()
                r.fn()
            end, { badge = r.note }) or UI.info(r.text, r.note)
        end
        own = UI.menu(title, list, { on_close = closed })
        UI.focus(own)
    end, shut
end

return Port
