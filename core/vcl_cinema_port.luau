-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- The game side of VCL Cinematic (vcl_cinema): Port.new, the camera, the character, the hour, the weather ; Port.hooks, the
-- functions of the mod it may be asked to run. Nothing here is called before a shot is asked for.
--
-- Where each form comes from.
-- Used by VCL or its first prototype before, and seen working in game: the camera (Ports.props: view_lock and the rest), the player's place
--   (Ports.travel), GET_CLOCK_HOURS / GET_CLOCK_MINUTES "->i32", MISC::SET_TIME_SCALE "f32->" (the prototype, the door's
--   gesture), CLEAR_PED_TASKS "h,b->", _SET_SHOW_MINIMAP_OVERRIDE "b->" (the tablet).
-- Used in the isolated test game by a test bench: CLOCK::SET_CLOCK_TIME "i32,i32,i32,b->" (the last one stays
--   false: true tells the game that time was skipped), MISC::SET_WEATHER_TYPE "u32,b,b,b,f32,b,b->".
-- Read in VISE's notes for this build (docs/natives-verified-1.0.2.1.md, docs/luau-cookbook.md) and NOT yet seen by VCL:
--   MISC::CLEAR_OVERRIDE_WEATHER "->", MISC::CLEAR_WEATHER_TYPE_PERSIST "->", CLOCK::GET_CLOCK_SECONDS "->i32",
--   TASK::TASK_GO_STRAIGHT_TO_COORD (docs/re-deep/ped-flags-anims-tasks-1.0.2.1.md, 5.3 ; "called" in
--   outfits-and-peds-tasks-1.0.2.1.md).
-- NEVER called unless a shot says show.hud = false: 0xE51744387071BD00 "b->". VISE's photo mode and its notes take it for the
--   switch of the whole HUD ; the table of names of this build calls the same hash PLAYER::_SET_IDENTITY_DISCOVERY_BLOCKED.
--   Both cannot be true: it is to be tried in the test game first.
-- Common subset of Luau and Lua 5.1 (but for `buffer`, which only the game's side has).

local Shell = require("vcl_shell")
local Remote = require("vcl_remote")
local Body = require("vcl_tablet_port")

local Port = {}

Port.HUD = "0xE51744387071BD00"
Port.MARK = "vcl_cinema_open"       -- in the storage while something of the game is changed
Port.POINTS = "vcl_cinema_points"   -- the places saved with the free camera
Port.MOST = 40
-- Virtual keys. The move keys are the ones of the edit mode's camera (Z Q S D as well as W A S D). On a French keyboard Q is
-- "left", so "down" also has C.
Port.KEYS = { stop = { 74 }, ahead = { 87, 90 }, back = { 83 }, left = { 65, 81 }, right = { 68 }, up = { 69, 32 }, down = { 67 },
    slower = { 49 }, faster = { 50 }, tighter = { 51 }, wider = { 52 }, save = { 66 } }

-- view: a Ports.props() of its own ; travel: Ports.travel() ; o: { log, emit(name, payload), get(key), set(key, value) }
function Port.new(view, travel, o)
    o = o or {}
    local N = vise.native
    local function call(...) return N.call(...) end
    local body = Body.new(view, { log = o.log })
    local input = vise.input or {}
    local P = {}

    function P.now() return vise.time.clock() end
    function P.wall()
        local ok, s = pcall(function() return vise.time.date("%H:%M:%S") end)
        return ok and s or ""
    end
    local function any(fn, name)
        for _, vk in ipairs(Port.KEYS[name]) do if fn and fn(vk) == true then return true end end
        return false
    end
    function P.key(name) return any(input.is_down, name) end
    function P.tap(name) return any(input.just_pressed, name) end
    P.signs = body.signs

    -- The camera.
    function P.camera()
        local x, y, z, pitch, yaw = view.camera()
        if not x then return nil end
        return x, y, z, pitch, yaw, view.fov()
    end
    function P.lock(fov) return view.view_lock({ fov = fov }) end
    P.pose, P.field, P.near, P.look, P.recenter = view.view_pose, view.view_field, view.view_near, view.look, view.recenter
    function P.hold(dt)
        view.view_hold(dt)
        view.block()
    end
    P.unlock = view.view_unlock

    -- The character.
    P.where, P.show = travel.where, body.show
    function P.move(x, y, z, h) return travel.move(x, y, z, h) end
    local walker = nil
    -- Straight on, without the game's paths: our rooms have none. The numbers are packed as the game reads them, in ten
    -- cells of eight bytes. A time of 0 would make the game drop the walk without a word: never less than one second.
    function P.pack(x, y, z, speed, heading, seconds)
        local b = buffer.create(80)
        buffer.writef32(b, 0, x) buffer.writef32(b, 4, y) buffer.writef32(b, 8, z)
        buffer.writef32(b, 16, speed)
        buffer.writei32(b, 20, math.max(1000, math.floor(seconds * 1000)))
        buffer.writeu8(b, 24, 1)
        buffer.writef32(b, 32, heading or 40000)        -- 40000: any
        local cells = {}
        for i = 0, 9 do cells[i + 1] = string.format("0x%08X%08X", buffer.readu32(b, i * 8 + 4), buffer.readu32(b, i * 8)) end
        return cells
    end
    function P.walk(x, y, z, speed, heading, seconds)
        local p = call("PLAYER::PLAYER_PED_ID", "->h")
        if not N.handle_valid(p) then return false end
        walker = p
        local c = P.pack(x, y, z, speed, heading, seconds)
        call("TASK::TASK_GO_STRAIGHT_TO_COORD", "h,u64,u64,u64,u64,u64,u64,u64,u64,u64,u64->", p, c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8], c[9], c[10])
        return true
    end
    function P.halt()
        if walker then
            if not N.available() then return false end
            if N.handle_valid(walker) and call("ENTITY::DOES_ENTITY_EXIST", "h->b", walker) == true then call("TASK::CLEAR_PED_TASKS", "h,b->", walker, false) end
            walker = nil
        end
        return true
    end

    -- The world. Each says true once done.
    function P.slow(k)
        call("MISC::SET_TIME_SCALE", "f32->", math.max(0.05, math.min(1, k)))
        return true
    end
    function P.hour()
        local h, m = call("CLOCK::GET_CLOCK_HOURS", "->i32"), call("CLOCK::GET_CLOCK_MINUTES", "->i32")
        if type(h) ~= "number" or type(m) ~= "number" then return nil end
        local ok, s = pcall(call, "CLOCK::GET_CLOCK_SECONDS", "->i32")
        return h, m, ok and type(s) == "number" and s or 0
    end
    function P.clock(h, m, s)
        call("CLOCK::SET_CLOCK_TIME", "i32,i32,i32,b->", h, m, s, false)
        return true
    end
    -- A weather that stays, at once ; nil: the game has its own weather back.
    function P.weather(name)
        if name then
            call("MISC::SET_WEATHER_TYPE", "u32,b,b,b,f32,b,b->", vise.joaat(name), true, true, false, 0, false, false)
        else
            call("MISC::CLEAR_OVERRIDE_WEATHER", "->")
            call("MISC::CLEAR_WEATHER_TYPE_PERSIST", "->")
        end
        return true
    end
    function P.map(on)
        call("MAP::_SET_SHOW_MINIMAP_OVERRIDE", "b->", on == true)
        return true
    end
    local dark = false
    function P.hud(on)
        if on and not dark then return true end         -- never touched: nothing to undo
        call(Port.HUD, "b->", on == true)
        dark = not on
        return true
    end

    -- The other scripts, and what stays after this one.
    function P.tell(payload) if o.emit then o.emit("vcl.cinema.state", payload) end end
    function P.note(v) if o.set then o.set(Port.MARK, v) end end
    function P.noted() return o.get and o.get(Port.MARK) or nil end
    -- After a run that ended without its clean-up. Its camera went with it ; the picture is asked back all the same.
    function P.recover()
        if not N.available() then return false end
        local p = call("PLAYER::PLAYER_PED_ID", "->h")
        if not N.handle_valid(p) then return false end
        local s = P.signs()
        if s.cutscene or s.switch or s.faded then return false end
        call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", p, true)
        P.slow(1)
        P.weather(nil)
        P.map(true)
        call("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", false, false, 0, true, false, 0)
        return true
    end
    function P.save(point)
        local list = o.get and o.get(Port.POINTS) or nil
        if type(list) ~= "table" then list = {} end
        list[#list + 1] = point
        while #list > Port.MOST do table.remove(list, 1) end
        if o.set then o.set(Port.POINTS, list) end
        return #list
    end
    return P
end

-- The functions of the mod. Every one is what the key or the menu of the player does: nothing is imitated.
-- c: { trial, remote(), furnish(), living(), tools(), big, screen, big_port, open_big(from), looks, rows(), core, travel }
function Port.hooks(c)
    local H, first = {}, {}
    local function get(name)
        local f = c[name]
        if f == nil then return nil end
        return f()
    end
    local function row(id)
        for _, r in ipairs(c.rows() or {}) do if r.id == id then return r end end
    end
    function H.trial() return c.trial == true end
    function H.gen() return c.core.gen end
    function H.inside() local r = get("remote") return r and r.inside or nil end
    function H.passage() local r = get("remote") return r ~= nil and r.job ~= nil end
    function H.seated() local l = get("living") return l ~= nil and l:active() end
    function H.app_open() return c.big:is_open() or c.screen:is_open() end
    function H.editing() local f = get("furnish") return f ~= nil and f.busy ~= nil and f.busy() == true end

    -- A home by its id, by its name (also by the beginning of it: the names of the homes are cut at 28 letters), or the
    -- one he is in. { id, frame, w, d }, or nil and why.
    function H.home(name)
        local r
        if name == nil or name == "here" then
            local id = H.inside()
            if not id then return nil, "he is in no home" end
            r = row(id)
        else
            r = row(name)
            if not r then
                local want = string.lower(tostring(name))
                for _, q in ipairs(c.rows() or {}) do
                    local has = string.lower(tostring(q.name))
                    if has == want or #has >= 8 and string.sub(want, 1, #has) == has or #want >= 8 and string.sub(has, 1, #want) == want then r = q break end
                end
            end
        end
        if not r then return nil, "no such home: " .. tostring(name) end
        local h = r.home
        return { id = r.id, name = r.name, frame = Remote.shell_frame(h), w = h.w, d = h.d }
    end
    -- Does its room stand, whole, with him in it?
    function H.stands(id)
        local r = get("remote")
        if not r then return false, "no homes" end
        if r.job then return false, "a passage" end
        local s, q = r.shells[id], row(id)
        -- A house on open ground is seen from outside too: it stands as soon as he is near.
        if r.inside ~= id and not (q and q.home.place) then return false, "he is not in it" end
        if not s or not q or not s.done or s.bad then return false, "its room is being made" end
        if s.sig ~= r:_sig(id, q.home) then return false, "its room changes" end
        return true
    end

    local START, DONE = {}, {}
    -- As E in front of the door. From anywhere else he is first put before the door, as the trial tools do.
    local function at_door(q)
        local x, y, z = c.travel.where()
        if not x then return false end
        return math.sqrt((x - q.home.x) ^ 2 + (y - q.home.y) ^ 2) < 1.5 and math.abs(z - q.home.z) < 2
    end
    local function to_door(q)
        if at_door(q) then return true end
        local t = get("tools")
        if not t or t:door(q.id) ~= true then return false, "he is not at the door" end
        return true
    end
    -- Before the door of a home, and no farther.
    function START.to_door(x)
        local h, why = H.home(x.home)
        if not h then return false, why end
        if H.inside() or H.passage() then return false, "he is in a home: leave it first" end
        x.id = h.id
        return to_door(row(h.id))
    end
    function DONE.to_door(x)
        local t = get("tools")
        if t and t.trip then return false end
        if not at_door(row(x.id)) then return nil, "he is not at the door" end
        return true
    end
    function START.enter(x)
        local r, h, why = get("remote"), H.home(x.home)
        if not r then return false, "no homes" end
        if not h then return false, why end
        x.id = h.id
        if r.inside == h.id then return true end
        if r.job then return false, "a passage is going on" end
        local q = row(h.id)
        if not q.may then return false, "he may not go in: " .. tostring(q.why) end
        if H.app_open() then START.app_close() end
        if H.seated() then START.stand() end
        if r.inside then                    -- in another home: out of it first, by its door
            x.out = true
            return r:leave() == true, "he cannot leave the home he is in"
        end
        return to_door(q)
    end
    function DONE.enter(x)
        local r = get("remote")
        if r.inside == x.id and not r.job then return H.stands(x.id) == true end
        if x.out then
            if r.job or r.inside then return false end
            x.out = nil
            local q = row(x.id)
            local ok, why = false, "no such home"
            if q then ok, why = to_door(q) end
            if not ok then return nil, why end
            return false
        end
        if r.job then x.went = true return false end
        local t = get("tools")
        if t and t.trip then return false end
        if x.went then return nil, "he did not get in" end
        local q = row(x.id)
        if not q or not at_door(q) then return nil, "he is not at the door" end
        if r:_well() then
            x.went = true
            r:_start("in", q)
        end
        return false
    end
    function START.leave()
        local r = get("remote")
        if H.app_open() then START.app_close() end
        if not r or not r.inside then return false, "he is in no home" end
        if H.seated() then START.stand() end
        return r:leave() == true, "a passage is going on"
    end
    function DONE.leave() local r = get("remote") return r.inside == nil and r.job == nil end

    -- The inner door nearest to the point, or to him.
    function START.door(x)
        local f, id = get("furnish"), H.inside()
        local D = f and f.inner_doors
        local home = D and id and D.homes[id]
        if not home then return false, "no inner doors here" end
        local px, py, pz, ph = c.travel.where()
        if not px then return false, "no player" end
        local tx, ty = x.point and x.point[1] or px, x.point and x.point[2] or py
        local best, bd = nil, x.point and 1.5 or 3
        for _, r in pairs(home.doors or {}) do
            local d = math.sqrt((r.cx - tx) ^ 2 + (r.cy - ty) ^ 2)
            if d < bd then best, bd = r, d end
        end
        if not best then return false, "no door there" end
        local ok, why = D:use(id, best, { x = px, y = py, z = pz, h = ph })
        x.leaf = best
        return ok == true, why
    end
    function DONE.door(x) return x.leaf.move == nil end

    -- The seat or the bed nearest to the point, or to him: at most 2.5 m from where he stands.
    local function rest(kind)
        return function(x)
            local l = get("living")
            if not l then return false, "no seats" end
            if l:active() then return false, "he is seated already" end
            if not l.port.well() then return false, "he is not on his feet" end
            local px, py, pz = c.travel.where()
            if not px then return false, "no player" end
            local tx, ty = x.point and x.point[1] or px, x.point and x.point[2] or py
            local best, spot, bd = nil, nil, x.point and 1.5 or 2.5
            for _, p in ipairs(l.o.pieces() or {}) do
                if math.abs(p.z - (pz - Shell.STAND)) < 1 then
                    for _, pt in ipairs(l:_points(p.model)) do
                        local ch, sh = math.cos(p.h), math.sin(p.h)
                        local wx, wy = p.x + pt.x * ch - pt.y * sh, p.y + pt.x * sh + pt.y * ch
                        local d = math.sqrt((wx - tx) ^ 2 + (wy - ty) ^ 2)
                        if pt.kind == kind and d < bd then best, spot, bd = p, pt, d end
                    end
                end
            end
            if not best then return false, "nothing to " .. kind .. " on there" end
            if math.sqrt((best.x - px) ^ 2 + (best.y - py) ^ 2) > 3 then return false, "he is too far from it" end
            local ok, why = l:start(best, spot)
            return ok == true, why
        end
    end
    START.sit, START.lie = rest("sit"), rest("lie")
    -- The time of the way down is his own: 3 s, unless he is up again before (then the game refused the pose).
    local function settled(x)
        if not H.seated() then return nil, "he did not stay" end
        x.t = x.t or vise.time.clock()
        return vise.time.clock() - x.t > (x.order.seconds or 3)
    end
    DONE.sit, DONE.lie = settled, settled
    function START.stand() local l = get("living") if l then l:release("cinema") end return true end
    function DONE.stand() return not H.seated() end
    H.stand = START.stand

    -- The app: { order = "app", tab = "home" | "estate" | "inbox" | "more", path = { ... } }. In the path "{home}" is the id of
    -- the home of the shot. A home: path = { "home:{home}" } ; its tenant: tab = "estate", path = { "tenants", "tenant:{home}" }.
    function START.app(x)
        local o, id = x.order, nil
        local path = {}
        for i, key in ipairs(o.path or {}) do
            if string.find(key, "{home}", 1, true) then
                if not id then
                    local h, why = H.home(x.home)
                    if not h then return false, why end
                    id = h.id
                end
                key = string.gsub(key, "{home}", id)
            end
            path[i] = key
        end
        if not c.big:is_open() then c.open_big("cinema") end
        if not c.big:is_open() then return false, "the app did not open" end
        return c.big:go(o.tab or "home", path) == true, "no such page"
    end
    function DONE.app() return true end
    -- One key of the app, as the player's own: up, down, left, right, select, back.
    local taps, own = {}, nil
    function START.app_key(x)
        local k = x.order.key
        if not c.big:is_open() then return false, "the app is closed" end
        if not ({ up = true, down = true, left = true, right = true, select = true, back = true })[k] then return false, "no such key" end
        if not own then
            own = c.big_port.tapped or function() return false end
            c.big_port.tapped = function(button)
                if taps[button] then taps[button] = nil own(button) return true end
                return own(button)
            end
        end
        taps[k] = true
        x.key = k
        return true
    end
    function DONE.app_key(x)
        if not c.big:is_open() then taps[x.key] = nil end
        return taps[x.key] == nil
    end
    function START.app_close()
        if c.big:is_open() then c.big:close("cinema") end
        if c.screen:is_open() then c.screen:close("cinema") end
        return true
    end
    function DONE.app_close() return not H.app_open() end
    H.app_close = START.app_close

    -- What the room is made of: { order = "finish", finish = { walls = "sage" } }. The rest stays. The room is made again
    -- behind the mod's own curtain. finish_back: as it was before the first of these orders.
    local function set(id, finish)
        return c.looks.set(id, finish) == true, "refused"
    end
    function START.finish(x)
        local h, why = H.home(x.home)
        if not h then return false, why end
        if type(x.order.finish) ~= "table" then return false, "no finish" end
        local new, was = {}, c.looks.get(h.id)
        for k, v in pairs(was or {}) do new[k] = v end
        if first[h.id] == nil and was then
            first[h.id] = {}
            for k, v in pairs(was) do first[h.id][k] = v end
        end
        for k, v in pairs(x.order.finish) do new[k] = v end
        x.id, x.at = h.id, vise.time.clock()
        return set(h.id, new)
    end
    function START.finish_back(x)
        local h, why = H.home(x.home)
        if not h then return false, why end
        local was = first[h.id]
        if not was then return false, "nothing was changed" end
        x.id, x.at = h.id, vise.time.clock()
        local ok, no = set(h.id, was)
        if ok then first[h.id] = nil end
        return ok, no
    end
    local function made(x)
        if vise.time.clock() - x.at < 0.5 then return false end
        return H.inside() ~= x.id or H.stands(x.id) == true
    end
    DONE.finish, DONE.finish_back = made, made

    -- x: { order = the order, home = the home of the shot, point = its place in the world }
    function H.start(x)
        if not H.trial() then return false, "trial mode only" end
        if not c.core.ready then return false, "no save is ready" end
        local f = START[x.order.order]
        if not f then return false, "unknown order" end
        return f(x)
    end
    function H.done(x) return DONE[x.order.order](x) end
    return H
end

return Port
