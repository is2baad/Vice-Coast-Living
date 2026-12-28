-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- The game side of the television (vcl_tv): the only game calls of it. `view` is Ports.props(): objects, camera, light, ray.
--
-- Where each form comes from.
-- Seen working in game by VCL, on other things: everything of Ports.props() ; GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS "h,v3->v3"
-- and GET_SCREEN_COORD_FROM_WORLD_COORD "v3,buf,buf->b" (the tablet) ; the render target calls, word for word those of
-- Ports.phone_screen (the phone, 24 Dec 2026): _GET_ENTITY_RENDER_TARGET_ID "h,i32->i32", _ALLOCATE_RENDER_TARGET
-- "i32,i32,i32,b->i32", _UPDATE_RENDER_TARGET_ON_ENTITY "h,i32,i32->i32", _DEALLOCATE_RENDER_TARGET "i32->",
-- GET_DEFAULT_SCRIPT_RENDERTARGET_RENDER_ID "->i32", SET_TEXT_RENDER_ID "i32->" ; and _GET_RENDERTARGET_NUM_OF_MODEL "u64->u32",
-- _REMOVE_PER_ENTITY_RENDER_TARGET "h->". Seen in game on the TVs on 28 Dec 2026, also on one enlarged 1.4 times.
-- The pictures: vise.gameui.texture_set(key) and GRAPHICS::_DRAW_SPRITE_WITH_UV "u64,u64,f32,f32,f32,f32,f32,i32,i32,i32,i32,f32,
-- f32,f32,f32->" (picture, group, middle, size, turn, colour, the part of it), VISE's docs/ui/pictures.md ; seen in game on 27 Dec
-- 2026, as well as that a rectangle drawn afterwards lies over them. The bones: the calls of vcl_wall_port, the names those of
-- the game's own two bodies.
-- OBJECT::_SET_OBJECT_SCALE "h,f32->" (docs/re-shards/sweep-veh-obj-systems-1.0.2.1.md): seen in game on 27 Dec 2026, a screen
-- asked at 1.5, 1.7 and 2.2 is that much bigger, but its axes still read 1 afterwards: its size cannot be checked.
-- A guess: the films (Port.MOVIES). The forms are in docs/re-shards/hud-ui-camera-1.0.2.1.md, but no name of a film and no
-- meaning of the arguments: nothing is called while the list is empty, and vcl_tv has them off as well.
-- Common subset of Luau and Lua 5.1 (but for `buffer`, which only the game's side has).

local Canvas = require("vcl_canvas")

local Port = {}

Port.FIND = 0.5             -- metres around the asked place where the new screen is looked for
Port.WAIT = 5               -- seconds it may take to come
Port.LATE = 30              -- seconds one that comes too late is still looked for, to be taken away
Port.LOOK = 0.1             -- seconds between two looks for it
Port.SETTLE = 0.15          -- seconds between a change of the object and the look at what the game made of it
Port.SCALE = true           -- ask the game to enlarge a screen that is too small for the TV
Port.TRUST_SCALE = true     -- keep the enlarged screen although its size cannot be read back (see above)
Port.BONES = { "skel_head", "skel_spine3", "skel_pelvis", "skel_l_upperarm", "skel_l_forearm", "skel_l_hand", "skel_r_upperarm", "skel_r_forearm",
    "skel_r_hand", "skel_l_thigh", "skel_l_calf", "skel_l_foot", "skel_r_thigh", "skel_r_calf", "skel_r_foot" }
Port.MOVIES = {}            -- names of films of the game, once some are known
Port.SOUND = { near = 1.5, far = 14, volume = 0.35 }
Port.CLICK = { near = 1.5, far = 10, volume = 0.5 }

-- opts: claims (vcl_claims, optional), log ; for the tests: native, audio, input, draw
function Port.new(view, opts)
    opts = opts or {}
    local N, claims, say = opts.native or vise.native, opts.claims, opts.log or function() end
    local P = {}
    local owner, late, said = {}, {}, {}
    local function call(name, sig, ...) return N.call(name, sig, ...) end
    local function try(name, sig, ...)
        local ok, v = pcall(call, name, sig, ...)
        if ok then return v end
        return nil
    end
    local function once(line)
        if said[line] then return end
        said[line] = true
        say("VCL|TV|" .. line)
    end
    local okD, Draw = pcall(require, "ui_kit_draw")
    Draw = opts.draw or okD and Draw or nil

    -- The player and the camera ------------------------------------------------------------------------------------------
    function P.where()
        if not N.available() then return nil end
        local p = call("PLAYER::PLAYER_PED_ID", "->h")
        if not N.handle_valid(p) then return nil end
        local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", p, true)
        return x, y, z, call("ENTITY::GET_ENTITY_HEADING", "h->f32", p)
    end
    -- Can he be seen? A camera that films without him shows no body: nothing is cut out of the picture then.
    function P.visible()
        local p = N.available() and call("PLAYER::PLAYER_PED_ID", "->h") or nil
        return not (p and N.handle_valid(p)) or try("ENTITY::IS_ENTITY_VISIBLE", "h->b", p) ~= false
    end
    P.ray, P.light = view.ray, view.light
    -- x, y, z, pitch, yaw, width over height, vertical field ; radians. nil: no camera.
    function P.camera()
        local x, y, z, pitch, yaw = view.camera()
        if not x then return nil end
        local aspect, fov = view.screen()
        return x, y, z, pitch, yaw, aspect, fov
    end
    local sxb, syb = nil, nil
    -- Where the game itself puts a point: 0 to 1, or nil when it is not on the screen.
    function P.project(x, y, z)
        if not sxb then sxb, syb = buffer.create(8), buffer.create(8) end
        if try("GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD", "v3,buf,buf->b", x, y, z, sxb, syb) ~= true then return nil end
        return buffer.readf32(sxb, 0), buffer.readf32(syb, 0)
    end

    -- Pictures of the game ------------------------------------------------------------------------------------------------
    -- picture(name) -> true once it can be drawn, false while it comes, nil and why: it never will. Asked every frame.
    local ui = opts.gameui or vise.gameui or {}
    local keys = {}
    function P.picture(name)
        local k = keys[name]
        if not k then k = vise.mm3_64(name) keys[name] = k end
        local got, why = ui.texture_set(k)
        if got == nil and (why == "unavailable" or why == "out_of_memory") then return false end      -- not now
        return got, why
    end
    function P.unpicture(name)
        if not ui.texture_set_release then return true end
        local got, why = ui.texture_set_release(keys[name])
        return got == true or why ~= "unavailable"
    end
    local SPRITE = "u64,u64,f32,f32,f32,f32,f32,i32,i32,i32,i32,f32,f32,f32,f32->"
    function P.sprite(name, x, y, w, h, u1, v1, u2, v2, alpha)
        call("GRAPHICS::_DRAW_SPRITE_WITH_UV", SPRITE, keys[name], keys[name], x, y, w, h, 0, 255, 255, 255, alpha, u1, v1, u2, v2)
    end
    -- The time of the game, "21:47", worked out once a minute of it.
    local last, text = -1, nil
    function P.time()
        local h, m = try("CLOCK::GET_CLOCK_HOURS", "->i32"), try("CLOCK::GET_CLOCK_MINUTES", "->i32")
        if type(h) ~= "number" or type(m) ~= "number" then return nil end
        if h * 60 + m ~= last then last, text = h * 60 + m, string.format("%02d:%02d", h, m) end
        return text
    end
    -- Where his bones are: { [name] = { x, y, z } }, the same table each time. nil: not known, for good.
    local bones, indexes, whose, deaf = {}, {}, nil, false
    function P.bones()
        if deaf or not N.available() then return nil end
        local p = call("PLAYER::PLAYER_PED_ID", "->h")
        if not N.handle_valid(p) then return nil end
        if p ~= whose then
            whose, indexes = p, {}
            for _, name in ipairs(Port.BONES) do
                local n = vise.joaat(name)
                local i = try("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,i32->i32", p, n >= 2147483648 and n - 4294967296 or n)
                if type(i) == "number" and i >= 0 then indexes[name] = i else deaf = true end
            end
            if deaf then once("BODY|no bones") return nil end
        end
        for name, i in pairs(indexes) do
            local x, y, z = call("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", p, i)
            local b = bones[name]
            if not b then b = {} bones[name] = b end
            b[1], b[2], b[3] = x, y, z
        end
        return bones
    end

    -- A target on the glass ----------------------------------------------------------------------------------------------
    local function target(e, model)
        local id = try("HUD::_GET_ENTITY_RENDER_TARGET_ID", "h,i32->i32", e, 0)
        once("PROBE|" .. tostring(model) .. "|target=" .. tostring(id))
        return type(id) == "number" and id > 0 and id or nil
    end
    -- The canvas of our script, on the glass of the TV itself or of a twin of it (see Tv.CROPS). There is one canvas: all that is
    -- open shares it, and nothing is painted while the phone has it (vcl_canvas).
    local glass, sheet, open_ones = {}, nil, {}
    local screen = {}
    local function wear(h, e)
        if try("GRAPHICS::_UPDATE_RENDER_TARGET_ON_ENTITY", "h,i32,i32->i32", e, 0, sheet.id) == nil then return false end
        h.on = e
        return true
    end
    local function bare(h)
        if h.on and view.exists(h.on) then try("GRAPHICS::_REMOVE_PER_ENTITY_RENDER_TARGET", "h->", h.on) end
        h.on = nil
    end
    local function put_away()
        for h in pairs(open_ones) do bare(h) h.closed = true end
        open_ones = {}
        if sheet then try("GRAPHICS::_DEALLOCATE_RENDER_TARGET", "i32->", sheet.id) end
        sheet = nil
    end
    function P.canvas_free() return Canvas.open_to("tv") end
    function glass.open(job)
        if not Draw or not Draw.set_screen then return nil, "no drawing" end
        if not job.e or not view.exists(job.e) then return nil, "no TV" end
        local crop, twin = job.crop, job.twin
        if not crop then return nil, "no target" end
        local model = twin and twin.model or job.tv
        local n = try("GRAPHICS::_GET_RENDERTARGET_NUM_OF_MODEL", "u64->u32", vise.mm3_64(model))
        once("PROBE|" .. tostring(model) .. "|targets=" .. tostring(n))
        if type(n) ~= "number" or n < 1 then return nil, "no target" end
        if not Canvas.open_to("tv") then return nil, "canvas taken" end
        if sheet and (sheet.w ~= crop.w or sheet.h ~= crop.h) then return nil, "another canvas" end
        if not sheet then
            Canvas.take("tv", put_away)
            local id = try("GRAPHICS::_ALLOCATE_RENDER_TARGET", "i32,i32,i32,b->i32", crop.w, crop.h, 28, false)
            if type(id) ~= "number" or id <= 0 then
                Canvas.free("tv")
                return nil, "no memory"
            end
            sheet = { id = id, w = crop.w, h = crop.h }
        end
        local h = { e = job.e }
        open_ones[h] = true
        local why
        if twin then
            h.twin, why = screen.open(twin)
        elseif not wear(h, job.e) then why = "not taken" end
        if why then
            glass.close(h)
            return nil, why
        end
        return h
    end
    function glass.poll(h, dt)
        if not view.exists(h.e) then return "no", "gone" end
        if h.closed then return "wait" end          -- the phone took the canvas: vcl_tv puts this away
        if h.twin then
            local state, why = screen.poll(h.twin, dt)
            if state ~= "ok" then return state, why end
            if not h.on and not wear(h, h.twin.e) then return "no", "not taken" end
        end
        return "ok"
    end
    function glass.close(h)
        if not N.available() then return false end
        bare(h)
        open_ones[h] = nil
        if h.twin then
            if screen.close(h.twin) == false then return false end
            h.twin = nil
        end
        if sheet and next(open_ones) == nil then
            put_away()
            Canvas.free("tv")
        end
        return true
    end
    -- Whatever fn does, the drawing goes back to the screen of the player.
    function P.paint(h, fn)
        if h.closed or not sheet then return end
        local s = sheet
        local default = try("HUD::GET_DEFAULT_SCRIPT_RENDERTARGET_RENDER_ID", "->i32")
        if type(default) ~= "number" then error("no default render id") end
        local state = type(Draw.state) == "table" and Draw.state or {}
        local W, H = state.screen_w or Draw.width(), state.screen_h or Draw.height()
        call("HUD::SET_TEXT_RENDER_ID", "i32->", s.id)
        local ok, err = pcall(function()
            Draw.set_screen(s.w, s.h)
            fn(Draw, Draw.width(), Draw.height())
        end)
        pcall(Draw.set_screen, W, H)
        call("HUD::SET_TEXT_RENDER_ID", "i32->", default)
        if not ok then error(err) end
    end

    -- A screen of the game on the glass, or a TV that takes a picture before one that does not --------------------------------
    -- The objects of that model that were there before ours: never touched.
    local function near(a) return view.same(a.model, a.x, a.y, a.z, Port.FIND) or {} end
    local function ours(a)
        for _, e in ipairs(near(a)) do
            local old = claims ~= nil and claims.held[e] ~= nil
            for _, o in ipairs(a.old) do if o == e then old = true end end
            if not old then return e end
        end
        return nil
    end
    function screen.open(job)
        if job.scale and not Port.SCALE then return nil, "too small" end
        if not view.valid(job.model) then return nil, "no model" end
        local s = { model = job.model, x = job.x, y = job.y, z = job.z, h = job.h, pitch = job.pitch, u = job.u, scale = job.scale, stands = job.stands,
            till = Port.WAIT, wait = 0, step = "come" }
        s.old = near(s)
        if not view.request(s.model, s.x, s.y, s.z) then return nil, "no object" end
        if claims then claims:ask(s, owner, s.model, s.x, s.y, s.z) end
        return s
    end
    -- One of its own axes in the world, as long as the game makes it.
    local function axis(e, x, y, z)
        local form = "h,v3->v3"
        local ax, ay, az = call("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", form, e, x, y, z)
        local bx, by, bz = call("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", form, e, 0, 0, 0)
        return ax - bx, ay - by, az - bz
    end
    -- "ok", "wait", or "no" and why.
    function screen.poll(s, dt)
        s.wait = s.wait - dt
        if s.step == "come" then
            s.till = s.till - dt
            if s.wait > 0 then return "wait" end
            s.wait = Port.LOOK
            local e = ours(s)
            if not e then
                if s.till <= 0 then return "no", "no object" end
                return "wait"
            end
            s.e = e
            if claims then
                claims:done(s)
                claims:take(e, owner)
            end
            view.show(e, false)             -- unseen until it is as it must be
            view.solid(e, false)
            view.freeze(e, true)
            view.place(e, s.x, s.y, s.z, s.h, s.pitch, 0)
            s.step, s.wait = "turn", Port.SETTLE
            return "wait"
        end
        if not view.exists(s.e) then return "no", "gone" end
        if s.step == "ok" then return "ok" end
        if s.wait > 0 then return "wait" end
        if s.step == "turn" then
            -- Its own y (z for one that stands as a TV does) must point up along the glass, its own x to the right.
            local x, y, z = axis(s.e, 0, s.stands and 0 or 1, s.stands and 1 or 0)
            local n = math.sqrt(x * x + y * y + z * z)
            local up = (x * s.u[1] + y * s.u[2] + z * s.u[3]) / math.max(n, 1e-6)
            local rx, ry = axis(s.e, 1, 0, 0)
            local right = (rx * math.cos(s.h) + ry * math.sin(s.h)) / math.max(n, 1e-6)
            if up < 0.98 or right < 0.98 then
                once(string.format("TURN|%s|up=%.2f|right=%.2f", s.model, up, right))
                return "no", "wrong way"
            end
            if s.scale then
                -- An error here is for vcl_tv: it puts all away and says so.
                call("OBJECT::_SET_OBJECT_SCALE", "h,f32->", s.e, s.scale)
                s.step, s.wait = "size", Port.SETTLE
                return "wait"
            end
        else
            local x, y, z = axis(s.e, 1, 0, 0)
            local n = math.sqrt(x * x + y * y + z * z)
            once(string.format("SCALE|%s|asked=%.2f|read=%.2f", s.model, s.scale, n))
            if math.abs(n - s.scale) > 0.05 * s.scale and not Port.TRUST_SCALE then return "no", "not enlarged" end
        end
        target(s.e, s.model)
        view.show(s.e, true)
        s.step = "ok"
        return "ok"
    end
    function screen.close(s)
        if not N.available() then return false end
        if not s.e then
            if not s.gone then
                s.gone, s.till, s.wait = true, Port.LATE, 0
                late[#late + 1] = s
            end
            return true
        end
        if view.exists(s.e) then
            if view.delete(s.e) == false then return false end
        end
        if claims then claims:free(s.e, owner) end
        return true
    end
    -- A screen that came after nobody wanted it any more.
    function P.sweep(dt)
        for i = #late, 1, -1 do
            local s = late[i]
            s.till, s.wait = s.till - dt, s.wait - dt
            local e = nil
            if s.wait <= 0 then
                s.wait = 0.5
                e = ours(s)
                if e then
                    view.delete(e)
                    say("VCL|TV|LATE|taken away|" .. s.model)
                end
            end
            if e or s.till <= 0 then
                if claims then claims:done(s) end
                table.remove(late, i)
            end
        end
    end

    -- A film of the game: a guess, never called while no name is known ---------------------------------------------------------
    local movie = {}
    function movie.open(job)
        local name = Port.MOVIES[1]
        if not name then return nil, "no name known" end
        if not job.e or not view.exists(job.e) then return nil, "no TV" end
        local n = vise.joaat(name)
        local id = try("GRAPHICS::_SET_BINK_MOVIE_FROM_HASH", "i32,b,b,i32,b,f32->i32", n >= 2147483648 and n - 4294967296 or n, false, false, 0, false, 0)
        if type(id) ~= "number" or id < 0 then return nil, "no film" end
        try("GRAPHICS::PLAY_BINK_MOVIE", "i32->", id)
        try("GRAPHICS::_ATTACH_BINK_MOVIE_TO_ENTITY", "i32,h->", id, job.e)
        once("MOVIE|" .. name .. "|id=" .. id)
        return { id = id, e = job.e }
    end
    function movie.poll(s)
        if not view.exists(s.e) then return "no", "gone" end
        once("MOVIE|state=" .. tostring(try("GRAPHICS::_GET_BINK_MOVIE_LOAD_STATE", "i32->i32", s.id)))
        try("GRAPHICS::_UPDATE_BINK_MOVIE_ON_ENTITY", "h,i32,i32->b", s.e, 0, s.id)
        return "ok"
    end
    function movie.close(s)
        if not N.available() then return false end
        try("GRAPHICS::STOP_BINK_MOVIE", "i32->", s.id)
        try("GRAPHICS::RELEASE_BINK_MOVIE", "i32->", s.id)
        return true
    end

    -- The ways of vcl_tv, by name. open -> what is held (true: nothing to hold), or nil and why ----------------------------------
    local ways = { movie = movie, glass = glass, screen = screen }
    function P.open(method, job)
        if not N.available() then return nil, "no game" end
        if ways[method] then return ways[method].open(job) end
        if method == "photo" and not (ui.texture_set and ui.texture_set_release and Draw and Draw.rect) then return nil, "no pictures" end
        if method == "drawn" and not (Draw and Draw.rect) then return nil, "no drawing" end
        return true
    end
    function P.poll(method, h, dt) return ways[method].poll(h, dt) end
    function P.close(method, h)
        if method == "photo" then return P.unpicture(h) end
        return ways[method].close(h)
    end

    -- The sound: our own files (tools/build_tv_sounds.py) --------------------------------------------------------------------------
    local audio = opts.audio or vise.audio
    function P.play(name, x, y, z)
        if not audio or not audio.play_at then return nil end
        P.ears()
        local ok, id = pcall(audio.play_at, "vcl_assets/tv-" .. name .. ".wav", x, y, z, name == "click" and Port.CLICK or Port.SOUND)
        return ok and id or nil
    end
    function P.playing(id) return audio.playing(id) == true end
    function P.hush(id) audio.stop(id) end
    function P.ears()
        if not audio or not audio.listener then return end
        local x, y, z, _, yaw = view.camera()
        if x then audio.listener(x, y, z, yaw) end
    end

    -- The keys: E, as everywhere in VCL ; G for the channel. No button of the pad is known to be free for the channel: E alone
    -- works there (Y), unless PAD_NEXT names one.
    local input = opts.input or vise.input or {}
    local function pad(name, button) return require("vcl_pad").read(input, name, button) end
    function P.pressed() return input.just_pressed ~= nil and input.just_pressed(69) == true or pad("pad_just_pressed", "Y") end
    function P.next() return input.just_pressed ~= nil and input.just_pressed(71) == true or pad("pad_just_pressed", Port.PAD_NEXT) end
    function P.next_down() return input.is_down ~= nil and input.is_down(71) == true or pad("pad_is_down", Port.PAD_NEXT) end
    return P
end

return Port
