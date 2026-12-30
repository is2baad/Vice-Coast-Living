-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL workshop port: the calls to the game of vcl_workshop that vcl_garage_port does not have. Every one is guarded: a call the game
-- refuses is said once in the log, and answers nil.
--
-- A guard does not stop a call that brings the whole game down. So these sit behind Port.SEEN, and were off until seen working in game, on a
-- Stanier, on 29 Dec 2026: the tires (lab A1: front left and rear right burst, read so, whole again after the repair), the hood (lab A2).
-- Without them the work is the same, with less to see. ARE_ALL_VEHICLE_WINDOWS_INTACT is of no use: false on a whole car (same day).
-- NEVER to be used: IS_VEHICLE_WHEEL_DESTROYED (stops the game) ; the health setters (0.9 written reads 0.5).

local Port = {}

Port.SEEN = { tires = true, hood = true }
Port.HOOD = 4                               -- the door that is the hood
Port.TIRES = { { 0, "fl" }, { 1, "fr" }, { 4, "rl" }, { 5, "rr" } }        -- the game's number of a tire, its corner

-- The colors on offer: for each, the nearest of the game's own paints, when there is one near enough.
Port.COLORS = {
    { "Black", 12, 12, 12 }, { "Charcoal", 45, 46, 50 }, { "Graphite", 75, 78, 84 }, { "Steel", 120, 126, 134 }, { "Silver", 170, 173, 178 }, { "White", 240, 240, 240 },
    { "Ivory", 232, 222, 196 }, { "Sand", 200, 180, 140 }, { "Bronze", 120, 88, 50 }, { "Brown", 78, 46, 26 },
    { "Burgundy", 90, 12, 28 }, { "Red", 180, 12, 20 }, { "Coral", 235, 95, 80 }, { "Orange", 230, 95, 15 }, { "Gold", 205, 160, 45 }, { "Yellow", 250, 210, 10 },
    { "Lime", 150, 200, 40 }, { "Green", 20, 110, 45 }, { "Forest", 18, 55, 32 }, { "Mint", 150, 215, 185 }, { "Teal", 10, 130, 135 }, { "Turquoise", 60, 190, 200 },
    { "Sky Blue", 110, 170, 220 }, { "Blue", 20, 60, 170 }, { "Navy", 12, 20, 60 }, { "Purple", 85, 30, 130 }, { "Lilac", 175, 150, 210 }, { "Pink", 225, 90, 155 } }
Port.WHEELS = { fl = "wheel_lf", fr = "wheel_rf", rl = "wheel_lr", rr = "wheel_rr" }       -- the bones of a car
Port.NEAR = 3000                            -- how far a paint may be from its name (sum of the squares, red green blue)
Port.BATCH = 24                             -- paints read in one tick: the time of a script is counted

-- opts: log(line) ; ray(ax, ay, az, bx, by, bz) -> x, y, z ; garage (vcl_garage_port) ; vise (tests): another game
function Port.new(opts)
    local vise = opts.vise or vise
    local N, P, refused, log = vise.native, {}, {}, opts.log or function() end
    local function told(name, ok, ...)              -- (asked hundreds of times a second: no table for each answer)
        if ok then return ... end
        if not refused[name] then
            refused[name] = true
            log("VCL|WORKSHOP|REFUSED|" .. name .. "|" .. string.sub(tostring((...)), 1, 120))
        end
        return nil
    end
    local function call(name, sig, ...) return told(name, pcall(N.call, name, sig, ...)) end
    P.ray = opts.ray
    local function bone(name)                       -- (a signed number: anything over its range is refused before the game sees it)
        local n = vise.joaat(name) % 4294967296
        return n >= 2147483648 and n - 4294967296 or n
    end

    -- What the game tells of a car: { engine, body, dent, dirt: 0 to 1 ; tires = { corner, ... } or nil when it was not asked }.
    -- What cannot be read counts as whole: nothing is ever billed on a guess.
    function P.damage(e)
        local d = { engine = call("VEHICLE::GET_VEHICLE_ENGINE_HEALTH", "h->f32", e) or 1, body = call("VEHICLE::GET_VEHICLE_BODY_HEALTH", "h->f32", e) or 1,
            dent = call("VEHICLE::_GET_VEHICLE_PERMANENT_DEFORMATION", "h->f32", e) or 0, dirt = call("VEHICLE::GET_VEHICLE_DIRT_LEVEL", "h->f32", e) or 0 }
        -- Four wheels only: the numbers of the others were never seen in game.
        if Port.SEEN.tires and call("VEHICLE::_GET_VEHICLE_WHEEL_COUNT", "h->i32", e) == 4 then
            d.tires = {}
            for _, t in ipairs(Port.TIRES) do
                if call("VEHICLE::IS_VEHICLE_TYRE_BURST", "h,i32,b->b", e, t[1], false) == true then d.tires[#d.tires + 1] = t[2] end
            end
        end
        return d
    end
    -- Where a wheel of this car is: metres before its middle (behind it: less than 0). nil: the game does not tell. Seen on 30 Dec 2026 on
    -- seven models: the front wheel of a car with a long nose is 0.6 m behind what its length lets think.
    function P.wheel(e, side)
        local name = Port.WHEELS[side]
        local i = name and call("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,i32->i32", e, bone(name))
        if type(i) ~= "number" or i < 0 then return nil end
        local x, y = call("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", e, i)
        if type(x) == "table" then x, y = x.x or x[1], x.y or x[2] end
        local cx, cy, _, h = opts.garage.pos(e)
        if type(x) ~= "number" or type(y) ~= "number" or not cx then return nil end
        local along = (y - cy) * math.cos(h) - (x - cx) * math.sin(h)
        return along == along and math.abs(along) < 6 and along or nil
    end
    -- What is left of the dirt after one side: only ever less.
    function P.rinse(e, left)
        if left < (call("VEHICLE::GET_VEHICLE_DIRT_LEVEL", "h->f32", e) or 0) then call("VEHICLE::SET_VEHICLE_DIRT_LEVEL", "h,f32->", e, left) end
    end
    -- True when the game was asked.
    function P.hood(e, open)
        if not Port.SEEN.hood or call("VEHICLE::_DOES_VEHICLE_HAVE_DOOR", "h,i32->b", e, Port.HOOD) ~= true then return false end
        if open then call("VEHICLE::SET_VEHICLE_DOOR_OPEN", "h,i32,b,b->", e, Port.HOOD, false, false)
        else call("VEHICLE::SET_VEHICLE_DOOR_SHUT", "h,i32,b->", e, Port.HOOD, false) end
        return true
    end

    -- PAINTS: read a few at each tick, kept for each model ---------------------------------------------------------------------------
    local palettes = {}
    local function listed(e, slot)
        local b = buffer.create(64)
        if not pcall(N.call, "VEHICLE::_GET_MOD_ITEMS_IN_SLOT_ON_VEHICLE", "h,u32,buf->", e, slot, b) then return nil end
        local at = buffer.readu32(b, 0) + buffer.readu32(b, 4) * 4294967296
        if at < 65536 then return nil end
        local ok, head = pcall(vise.memory.read, at + 8, 12)
        if not ok or not head then return nil end
        local n = buffer.readu32(head, 0)
        if n < 1 or n > 1000 or n > buffer.readu32(head, 4) or buffer.readu32(head, 8) ~= 4 then return nil end
        local okD, data = pcall(vise.memory.read, at + 40, n * 4)
        if not okD or not data then return nil end
        local out = {}
        for i = 1, n do out[i] = buffer.readu32(data, i * 4 - 4) end
        return out
    end
    -- coat: 1, 2, 3 as in vcl_garage. { { name, part, r, g, b }, ... } ; or nil and "wait" (called again at the next tick), "color" (none).
    function P.colors(e, coat)
        local slot = opts.garage.coat(coat)
        local key = tostring(call("ENTITY::GET_ENTITY_MODEL", "h->u64", e)) .. ":" .. slot
        local p = palettes[key]
        if p and p.out then return p.out end
        if not p then
            local all = listed(e, slot)
            if not all then return nil, "color" end
            p = { all = all, n = 0, best = {}, cost = {} }
            palettes[key] = p
        end
        local r, g, b = buffer.create(16), buffer.create(16), buffer.create(16)
        local best, cost = p.best, p.cost
        for n = p.n + 1, math.min(#p.all, p.n + Port.BATCH) do
            p.n = n
            local ok, yes = pcall(N.call, "VEHICLE::_GET_PURCHASABLE_PAINT_RGB", "u32,buf,buf,buf->b", p.all[n], r, g, b)
            if ok and yes == true then
                local cr, cg, cb = buffer.readi32(r, 0), buffer.readi32(g, 0), buffer.readi32(b, 0)
                for k, c in ipairs(Port.COLORS) do
                    local d = (cr - c[2]) ^ 2 + (cg - c[3]) ^ 2 + (cb - c[4]) ^ 2
                    if d < (cost[k] or Port.NEAR) then best[k], cost[k] = { name = c[1], part = p.all[n], r = cr, g = cg, b = cb }, d end
                end
            end
        end
        if p.n < #p.all then return nil, "wait" end
        -- A paint has one name: the one it is nearest to.
        local owner = {}
        for k in pairs(best) do
            local o = owner[best[k].part]
            if not o or cost[k] < cost[o] or cost[k] == cost[o] and k < o then owner[best[k].part] = k end
        end
        local out = {}
        for k = 1, #Port.COLORS do if best[k] and owner[best[k].part] == k then out[#out + 1] = best[k] end end
        if #out == 0 then
            palettes[key] = nil
            return nil, "color"
        end
        p.out, p.all, p.best, p.cost = out, nil, nil, nil
        log("VCL|WORKSHOP|COLORS|coat=" .. coat .. "|" .. #out)
        return out
    end
    return P
end

return Port
