-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- The tablet as the player sees it: one fixed frame, the view, the tablet object, the character held (and hidden),
-- the opening and the closing, what must stop it all, and ONE clean-up.
--
-- The rule: the place and heading of the player are read ONCE, when the app opens. The view, the tablet and the
-- rectangle the app is drawn in are computed from that and never again from a bone or from the body. Once open,
-- nothing here moves. (Until 26 Dec 2026 the tablet was pinned on the character's chest, then let go wherever the
-- sway of the body had it, and the view stood 4 cm ahead of the body's axis and 68 cm above its origin: that is
-- the middle of the head. Teeth and eyes came from there.)
--
-- Modes:
--   "stable"     the tablet stands ahead of the player's eyes, the character is not drawn;
--   "immersive"  the tablet stands where the character holds it, his hands are brought to it (vcl_tablet);
--   "overlay"    no tablet and no view of ours: the app is drawn flat on the screen, the character only held.
--
-- Pure: no game call. Everything of the game comes through `port` (see View.new). Metres; radians, except where a
-- name or a comment says degrees. Common subset of Luau and Lua 5.1. Tested outside the game.

local View = {}

View.MODES = { "stable", "immersive", "overlay" }
View.DEFAULT = "stable"
View.DEBUG = false                      -- true: what moved is measured and written to the journal (see measure)

-- To tune in game ---------------------------------------------------------------------------------------------
View.FILL = 0.80                        -- share of the screen's height the glass takes
View.INSET = 0.97                       -- share of the glass the app takes
-- Where the eye stands, from the character's origin (ahead, up), where it looks (degrees, down is negative) and how
-- far the glass is. Tried in this order: the first that touches no wall is taken. Each next one looks further
-- down, so that the tablet comes closer to the body (0.90, 0.74, 0.55, 0.40 m of free space ahead).
View.STABLE = {
    { ahead = 0.28, up = 0.62, look = -35, dist = 0.56 },
    { ahead = 0.22, up = 0.62, look = -50, dist = 0.56 },
    { ahead = 0.15, up = 0.62, look = -65, dist = 0.56 },
    { ahead = 0.08, up = 0.62, look = -80, dist = 0.56 },
}
-- Held in the hands: where the tablet is (ahead, up, tilt of its far edge in degrees; the arms' starting pose in
-- vcl_tablet is made for these three) and how far above the glass the eye is. At 0.30 the eye is 18 cm ahead of
-- the body's axis and 47 cm above its origin: ahead of the throat, under the chin, looking away from the face.
View.HELD = { ahead = 0.36, up = 0.22, tilt = 35, dist = 0.30 }
View.OPEN = 0.40                        -- seconds the view takes to come to the tablet
View.RISE = 0.30                        -- seconds the tablet takes to come up
View.RISE_BY = 0.22                     -- metres it comes up from
View.CLOSE = 0.25                       -- seconds the way back takes
View.NEAR = { stable = 0.30, immersive = 0.12 }     -- nothing closer than this to the eye is drawn (metres)
View.HIDE_NEAR = 0.95                   -- the character is not drawn while the eye is this close to his head
-- immersive: a bone this far or farther ahead of the eye, nearer than the tablet and in the picture (or this much beside
-- it) hides the glass, and then he is not drawn. What is behind the eye or beside the picture is never seen: measured in
-- game on 27 Dec 2026, his jaw and his neck come within 5 cm of the eye, all of them behind it.
View.CLEAR = { ahead = 0.05, beside = 0.05 }
----------------------------------------------------------------------------------------------------------------

View.GLASS = { 0.080, 0.135, 0.008 }    -- half width, half height of the glass; lift above the model's origin
View.BODY = { 0.0875, 0.1435 }          -- half width, half height of the whole tablet
View.HEAD = 0.62                        -- the middle of the head above the character's origin
View.MARGIN = 0.08                      -- free space wanted behind the tablet
View.MAKE_MAX = 3                       -- seconds given to the game to make the tablet
View.WATCH = 0.25                       -- seconds between two looks at what rarely changes
View.MOVED = 0.5                        -- the player is this far from where he was held: he was taken elsewhere
View.MOVED_CLOSING = 0.05               -- the same on the way back, when he is already free
View.SLIP = 0.003                       -- the tablet is this far from its place: it is put back
View.BONES, View.BONES_A_TICK = 420, 60 -- the body looked at once for the clearance, a part at a time
View.OWE_FAST = 120                     -- ticks a clean-up step that failed is tried at every tick; then once a second

local function add(a, b, k) k = k or 1 return { a[1] + b[1] * k, a[2] + b[2] * k, a[3] + b[3] * k } end
local function sub(a, b) return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end
local function dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function len(a) return math.sqrt(dot(a, a)) end
local function unit(a)
    local n = len(a)
    if n < 1e-9 then return nil end
    return { a[1] / n, a[2] / n, a[3] / n }
end
local function between(a, b) return math.deg(math.acos(math.max(-1, math.min(1, dot(a, b))))) end
local function ease(k) k = math.max(0, math.min(1, k)) return k * k * (3 - 2 * k) end
local function wrap(a) return (a + math.pi) % (2 * math.pi) - math.pi end

function View.known(mode)
    for _, m in ipairs(View.MODES) do if m == mode then return mode end end
    return View.DEFAULT
end

-- The eye that sees the tablet held in the hands, in the terms of View.STABLE.
function View.held()
    local H, t = View.HELD, math.rad(View.HELD.tilt)
    local d = H.dist + View.GLASS[3]
    return { ahead = H.ahead - math.sin(t) * d, up = H.up + math.cos(t) * d, look = H.tilt - 90, dist = H.dist }
end

-- Everything that stays fixed, from the player's origin {x, y, z}, his heading and one line of View.STABLE:
-- eye (x, y, z, pitch, yaw, fov in degrees), tab (the tablet's origin and pitch), X, Y, Z (the tablet's axes: right,
-- top, out of the glass).
function View.frame(o, h, c)
    local p = math.rad(c.look)
    local right, fwd = { math.cos(h), math.sin(h), 0 }, { -math.sin(h), math.cos(h), 0 }
    local eye = { o[1] + fwd[1] * c.ahead, o[2] + fwd[2] * c.ahead, o[3] + c.up }
    local dir = { fwd[1] * math.cos(p), fwd[2] * math.cos(p), math.sin(p) }
    local top = { -fwd[1] * math.sin(p), -fwd[2] * math.sin(p), math.cos(p) }
    local tab = add(eye, dir, c.dist + View.GLASS[3])
    return {
        eye = { eye[1], eye[2], eye[3], p, h, math.deg(2 * math.atan(View.GLASS[2] / View.FILL / c.dist)) },
        tab = tab, pitch = p + math.pi / 2, heading = h, dist = c.dist,
        X = right, Y = top, Z = { -dir[1], -dir[2], -dir[3] },
    }
end

-- The rectangle of the app on the screen (0..1): the eye looks straight at the middle of the glass, so the glass
-- is an upright rectangle in the middle of the screen, whatever the place.
function View.quad(aspect)
    local h = View.FILL
    local w = h * View.GLASS[1] / View.GLASS[2] / aspect
    h, w = h * View.INSET, w * View.INSET
    return { 0.5 - w / 2, 0.5 - h / 2, w, h }
end

-- Whether nothing stands between the head, the eye and the tablet, nor just behind the tablet.
-- ray(ax, ay, az, bx, by, bz) -> x or nil when nothing is hit.
function View.free(f, o, ray)
    local head = { o[1], o[2], o[3] + View.HEAD }
    local eye = { f.eye[1], f.eye[2], f.eye[3] }
    local function hit(a, b) return ray(a[1], a[2], a[3], b[1], b[2], b[3]) ~= nil end
    if len(sub(eye, head)) > 0.01 and hit(head, eye) then return false end
    for _, s in ipairs({ { 0, 0 }, { -1, 1 }, { 1, 1 }, { 1, -1 }, { -1, -1 } }) do
        local at = add(add(f.tab, f.X, s[1] * View.BODY[1]), f.Y, s[2] * View.BODY[2])
        local way = unit(sub(at, eye))
        if hit(eye, add(at, way, View.MARGIN)) then return false end
    end
    return true
end

-- port: everything of the game. A call that restores something answers true once it is done; anything else (or an
-- error) means "ask again".
--   body() -> x, y, z, heading        the player's origin (nil: no player)
--   who() -> id, model                which character
--   signs() -> { dead =, vehicle =, tumbling =, cutscene =, switch =, faded = }
--   hold(on), show(on), calm(on)      kept in place; drawn or not; head and glances left alone
--   ray(ax, ay, az, bx, by, bz)       see View.free
--   make(x, y, z) -> ok, made() -> bool, place(x, y, z, heading, pitch), there() -> bool, remove(), sweep(dt)
--   offset(x, y, z) -> x, y, z        a point of the tablet's own frame, in the world
--   bone(i) -> x, y, z
--   cam_where() -> x, y, z, pitch, yaw, fov ; cam_lock(fov) -> ok ; cam_pose(x, y, z, pitch, roll, yaw) ;
--   cam_fov(deg) ; cam_near(m or nil: as it was) ; cam_hold(dt) ; cam_ok() -> bool ; cam_unlock()
--   cam_seen() -> x, y, z, pitch, roll, yaw of the picture on the screen
--   look() -> what look_back(it) puts the game's own view back to
--   aspect() ; project(x, y, z) -> 0..1, 0..1 ; pixels() -> w, h
--   mark(x, y, z) / mark(nil)         kept on disk while the player is held (see Ports.tablet)
-- opts: log(text) ; hands = { start(), update(dt), stop() -> done, failed() -> why } (immersive)
function View.new(port, opts)
    opts = opts or {}
    local self = { on = false, state = "off", mode = nil, glass = nil, failed = nil, gone = nil, debug = false, owed = {}, flip = 1 }
    local log = opts.log or function() end
    local function say(s) log("VCL|TABLET|" .. s) end
    local hands = opts.hands
    -- What was changed and must be given back. A line leaves this table only once the game has it back.
    local did = {}
    local f, o, id, model, first, home, cam, tab, t, watch, scan, look, m, body0
    local owe_n = 0

    local function ask(name, ...)
        local fn = port[name]
        if not fn then return nil end
        local ok, a, b, c, d, e, g = pcall(fn, ...)
        if not ok then return nil end
        return a, b, c, d, e, g
    end
    local function at(x, y, z)
        local a, b, c = port.offset(x, y, z)
        if type(a) ~= "number" then return nil end
        return { a, b, c }
    end

    -- THE clean-up -------------------------------------------------------------------------------------------
    -- In this order: the character first (seen, free), then the view, then the tablet. Each step alone, so that one
    -- that breaks does not keep the others from running; a step not done is asked again until it is.
    local STEPS = {
        { "hands", function() return hands == nil or hands.stop() == true end },
        { "hidden", function() return port.show(true) end },
        { "held", function() return port.hold(false) end },
        { "calm", function() return port.calm(false) end },
        { "view", function() return port.cam_unlock() end },
        { "tablet", function() return port.remove() end },
        { "mark", function() return port.mark(nil) end },
    }
    local function give_back(names)
        local left = false
        for _, step in ipairs(STEPS) do
            if did[step[1]] and (names == nil or names[step[1]]) then
                local ok, done = false, "the rest first"
                -- What is kept on disk goes last, once the rest is really done.
                if step[1] ~= "mark" or not left then ok, done = pcall(step[2]) end
                if ok and done == true then
                    did[step[1]], self.owed[step[1]] = nil, nil
                else
                    left = true
                    if not self.owed[step[1]] then
                        self.owed[step[1]] = true
                        say("OWED|" .. step[1] .. "|" .. (ok and "not yet" or tostring(done)))
                    end
                end
            end
        end
        return not left
    end
    -- Safe to call at any time, any number of times, from anywhere.
    function self:release(reason)
        local was = self.on
        self.on, self.state, self.glass = false, "off", nil
        if give_back() then owe_n = 0 end
        if was then say("STOP|" .. tostring(reason)) end
    end
    local function fail(why)
        self.failed = why
        say("FAIL|" .. tostring(why))
        self:release("fail")
    end
    local function leave(why)
        self.gone = why
        say("LEAVE|" .. tostring(why))
        self:release(why)
    end

    local function hide(on)
        if on and not did.hidden then
            did.hidden = true               -- noted before it is asked: an error in between is given back too
            ask("show", false)
            ask("cam_near", View.NEAR[self.mode])
        elseif not on and did.hidden then
            if self.state == "close" then ask("cam_near", nil) end
            give_back({ hidden = true })
        end
    end
    -- The view between two places (0 to 1). The character is not drawn while the eye passes by his head.
    local function glide(a, b, k)
        local x, y, z = a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k
        cam = { x, y, z, a[4] + (b[4] - a[4]) * k, a[5] + wrap(b[5] - a[5]) * k, a[6] + (b[6] - a[6]) * k }
        if k >= 1 then cam = { b[1], b[2], b[3], b[4], b[5], b[6] } end
        local near = len(sub(cam, { o[1], o[2], o[3] + View.HEAD })) < View.HIDE_NEAR
        if near then hide(true) end
        port.cam_pose(cam[1], cam[2], cam[3], cam[4], 0, cam[5])
        port.cam_fov(cam[6])
        if not near then hide(false) end
    end
    local function put(down)
        local p = add(f.tab, f.Y, -down)
        tab.at = p
        port.place(p[1], p[2], p[3], f.heading, f.pitch * self.flip)
    end
    -- The tablet as the game has it: origin and axes.
    local function read()
        local a, x, y = at(0, 0, 0), at(1, 0, 0), at(0, 1, 0)
        if not a or not x or not y then return nil end
        x, y = unit(sub(x, a)), unit(sub(y, a))
        if not x or not y then return nil end
        return a, x, y
    end

    -- mode: one of View.MODES. False and why when nothing was started (nothing is left changed then).
    function self:start(mode)
        if self.on or next(did) then self:release("again") end
        mode = View.known(mode)
        self.failed, self.gone, self.glass, self.mode = nil, nil, nil, mode
        local x, y, z, h = port.body()
        if type(x) ~= "number" then return false, "no player" end
        o, body0 = { x, y, z }, { x, y, z, h }
        id, model = port.who()
        first = port.signs() or {}
        t, watch, scan, m, cam, tab = 0, 0, nil, nil, nil, nil
        did.held, did.mark = true, true
        ask("mark", x, y, z)
        if ask("hold", true) ~= true then
            self:release("not held")
            return false, "the player cannot be held"
        end
        if mode == "overlay" then
            self.on, self.state = true, "use"
            say("START|overlay")
            return true
        end
        f = nil
        if mode == "immersive" then
            f = View.frame(o, h, View.held())
            if not View.free(f, o, port.ray) then
                say("WALL|no room to hold the tablet: stable")
                mode, f = "stable", nil
                self.mode = mode
            end
        end
        if not f then
            for i, c in ipairs(View.STABLE) do
                local g = View.frame(o, h, c)
                if View.free(g, o, port.ray) then
                    f = g
                    if i > 1 then say("WALL|place " .. i .. " taken") end
                    break
                end
            end
        end
        if not f then
            self:release("no room")
            return false, "no room"
        end
        look = ask("look")
        local cx, cy, cz, cp, cw, cf = port.cam_where()
        if type(cx) ~= "number" then
            self:release("no view")
            return false, "no view"
        end
        home = { cx, cy, cz, cp, cw, cf }
        did.view = true
        if ask("cam_lock", cf) ~= true then
            self:release("no view")
            return false, "no view"
        end
        local low = add(f.tab, f.Y, -View.RISE_BY)
        did.tablet = true
        if ask("make", low[1], low[2], low[3]) ~= true then
            self:release("no tablet")
            return false, "no tablet"
        end
        -- Where it will stand is kept with the mark: a script that ends without its clean-up finds it by its place.
        if not (port.crowded and port.crowded()) then ask("mark", x, y, z, f.tab) end
        tab = { t = 0, n = 0, rest = 0, found = false, turned = false, miss = 0, slips = 0 }
        if mode == "immersive" then
            scan = { i = 0, near = 99, bone = -1 }
            did.calm = true
            ask("calm", true)
        end
        self.on, self.state = true, "open"
        say("START|" .. mode)
        return true
    end

    -- The app is closed: the way back. The player is free at once (he may be taken elsewhere by what the app was
    -- closed for); the view goes back to where it was, then everything is cleaned up.
    function self:finish(reason)
        if not self.on or self.state == "close" then return end
        if self.mode == "overlay" or not cam then return self:release(reason) end
        self.glass = nil
        give_back({ hands = true, calm = true, held = true })
        if look then ask("look_back", look) end
        self.state, self.why, t = "close", reason, 0
        self.from = cam
        if tab and tab.at then tab.last = tab.at end
    end

    local function opening(dt)
        glide(home, f.eye, ease(t / View.OPEN))
        if scan and not scan.done then
            local ahead = unit(sub(f.tab, f.eye)) or { 0, 0, -1 }
            local tall = math.tan(math.rad(f.eye[6]) / 2)
            local wide = tall * port.aspect()
            for _ = 1, View.BONES_A_TICK do
                local x, y, z = port.bone(scan.i)
                if type(x) == "number" then
                    local v = sub({ x, y, z }, f.eye)
                    local d = dot(v, ahead)
                    if d >= View.CLEAR.ahead and d < f.dist and d < scan.near and math.abs(dot(v, f.X)) <= d * wide + View.CLEAR.beside
                        and math.abs(dot(v, f.Y)) <= d * tall + View.CLEAR.beside then
                        scan.near, scan.bone = d, scan.i
                    end
                end
                scan.i = scan.i + 1
                if scan.i > View.BONES then scan.done = true break end
            end
        end
        if not tab.found then
            if port.made() == true then
                tab.found = true
            elseif t > View.MAKE_MAX then
                return fail("tablet did not appear")
            else
                return
            end
        end
        tab.t = tab.t + dt
        local k = ease(tab.t / View.RISE)
        if k < 1 or tab.rest == 0 then put(View.RISE_BY * (1 - k)) end
        tab.n = tab.n + 1
        -- Which way the game counts the pitch of an object is read from the tablet itself, not supposed.
        if tab.n >= 3 then
            local a, x, y = read()
            if not a then return fail("tablet lost") end
            if between(y, f.Y) > 2 or between(x, f.X) > 2 then
                if tab.turned then return fail("tablet will not turn") end
                tab.turned, tab.n, tab.rest, self.flip = true, 0, 0, -self.flip
                say("TURN|the other way")
                return
            end
        end
        if k < 1 then return end
        tab.rest = tab.rest + 1
        if tab.rest < 3 or tab.n < 4 or t < View.OPEN or (scan and not scan.done) then return end
        -- Everything is in place: the view is put exactly over the tablet as the game has it, once and for all.
        local a, x, y = read()
        if not a then return fail("tablet lost") end
        if len(sub(a, f.tab)) > 0.05 then return fail("tablet not where it was put") end
        local out = { x[2] * y[3] - x[3] * y[2], x[3] * y[1] - x[1] * y[3], x[1] * y[2] - x[2] * y[1] }
        local e = add(a, out, f.dist + View.GLASS[3])
        cam = { e[1], e[2], e[3], math.asin(math.max(-1, math.min(1, -out[3]))), math.atan2(out[1], -out[2]), f.eye[6] }
        tab.rests, tab.at = a, f.tab
        port.cam_pose(cam[1], cam[2], cam[3], cam[4], 0, cam[5])
        self.glass, self.state, self.used = View.quad(port.aspect()), "use", 0
        if self.mode == "immersive" then
            say(scan.bone < 0 and "CLEAR|nothing before the eye" or string.format("CLEAR|bone %d is %.3f m before the eye", scan.bone, scan.near))
            if scan.bone < 0 then
                hide(false)
                did.hands = hands ~= nil or nil
                if hands then hands.start() end
            else
                say("CLEAR|in the way: the character is not drawn")
            end
        end
        say(string.format("READY|%s|%.2f s|near %.2f m", self.mode, t, View.NEAR[self.mode]))
    end

    -- Once, a few pictures after the view stands still: where the game itself draws the glass. It should be where it
    -- was computed; when it is a little beside, the game is right.
    local function check()
        local lo, hi, to, bo = 9, -9, 9, -9
        local g = View.GLASS
        for _, s in ipairs({ { -1, 1 }, { 1, 1 }, { 1, -1 }, { -1, -1 } }) do
            local w = at(s[1] * g[1], s[2] * g[2], g[3])
            local x, y
            if w then x, y = port.project(w[1], w[2], w[3]) end
            if type(x) ~= "number" or type(y) ~= "number" then return say("QUAD|the game gives no place") end
            lo, hi, to, bo = math.min(lo, x), math.max(hi, x), math.min(to, y), math.max(bo, y)
        end
        local cx, cy, w, h = (lo + hi) / 2, (to + bo) / 2, (hi - lo) * View.INSET, (bo - to) * View.INSET
        local q = self.glass
        local off = math.max(math.abs(cx - w / 2 - q[1]), math.abs(cy - h / 2 - q[2]), math.abs(cx + w / 2 - q[1] - q[3]), math.abs(cy + h / 2 - q[2] - q[4]))
        say(string.format("QUAD|computed %.4f %.4f %.4f %.4f|the game is off by %.4f", q[1], q[2], q[3], q[4], off))
        if off > 0.0015 and off < 0.1 then self.glass = { cx - w / 2, cy - h / 2, w, h } end
    end

    -- What moved, for the journal. Every figure is the furthest from the first look of the window.
    local function zero() return { cam = 0, cam_deg = 0, tab = 0, tab_deg = 0, px = 0, body = 0, body_deg = 0, t = 0 } end
    local function corners()
        local out, g = {}, View.GLASS
        local pw, ph = port.pixels()
        for i, s in ipairs({ { -1, 1 }, { 1, 1 }, { 1, -1 }, { -1, -1 } }) do
            local w = at(s[1] * g[1], s[2] * g[2], g[3])
            local x, y
            if w then x, y = port.project(w[1], w[2], w[3]) end
            if type(x) ~= "number" or type(y) ~= "number" then return nil end
            out[i] = { x * pw, y * ph, 0 }
        end
        return out
    end
    local function line(tag, d)
        say(string.format("DRIFT|%s|%.0f s|camera %.2f mm %.3f deg|tablet %.2f mm %.3f deg|corners %.2f px|player %.2f mm %.3f deg",
            tag, d.t, d.cam, d.cam_deg, d.tab, d.tab_deg, d.px, d.body, d.body_deg))
    end
    local function measure(dt)
        local x, y, z, p, r, w = port.cam_seen()
        local a, ax, ay = read()
        local c, bx, by, bz, bh = corners(), port.body()
        if type(x) ~= "number" or not a or not c or type(bx) ~= "number" then return end
        if not m then
            m = { max = zero(), told = 0, cam = { x, y, z }, rot = { p, r, w }, a = a, x = ax, y = ay, c = c, b = { bx, by, bz }, h = bh }
            return
        end
        local d = m.max
        d.t = d.t + dt
        d.cam = math.max(d.cam, len(sub({ x, y, z }, m.cam)) * 1000)
        for i, v in ipairs({ p, r, w }) do d.cam_deg = math.max(d.cam_deg, math.abs(math.deg(wrap(v - m.rot[i])))) end
        d.tab = math.max(d.tab, len(sub(a, m.a)) * 1000)
        d.tab_deg = math.max(d.tab_deg, math.deg(len(sub(ax, m.x))), math.deg(len(sub(ay, m.y))))
        for i = 1, 4 do d.px = math.max(d.px, len(sub(c[i], m.c[i]))) end
        d.body = math.max(d.body, len(sub({ bx, by, bz }, m.b)) * 1000)
        d.body_deg = math.max(d.body_deg, math.abs(math.deg(wrap(bh - m.h))))
        if d.t >= 30 then
            self.drifted = d
            line("window", d)
            m = nil
        elseif d.t - m.told >= 5 then
            m.told = d.t
            line("so far", d)
        end
    end
    -- The figures of the window being measured, else of the last one (nil: nothing was measured).
    function self:drift() return m and m.max or self.drifted end

    local function using(dt, look_now)
        self.used = self.used + 1
        if self.used == 4 then check() end
        if hands and did.hands then
            local ok, err = pcall(hands.update, dt)
            local why = not ok and tostring(err) or hands.failed()
            if why then
                -- Hands that cannot be brought to the tablet are not shown beside it.
                say("HANDS|" .. tostring(why) .. ": the character is not drawn")
                give_back({ hands = true })
                hide(true)
            end
        end
        if look_now then
            if port.there() == true then tab.miss = 0 else
                tab.miss = tab.miss + 1
                if tab.miss >= 3 then return fail("tablet lost") end
                return
            end
            local a = at(0, 0, 0)
            if a and len(sub(a, tab.rests)) > View.SLIP then
                tab.slips = tab.slips + 1
                if tab.slips <= 3 then say(string.format("SLIP|%.3f m: put back", len(sub(a, tab.rests)))) end
                put(0)
            end
            if did.hidden then ask("show", false) end       -- something else may have shown him again
        end
        if self.debug or View.DEBUG then measure(dt) else m = nil end
    end

    local function closing()
        local k = ease(t / View.CLOSE)
        if tab and tab.last and tab.found then
            local p = add(tab.last, f.Y, -View.RISE_BY * k)
            port.place(p[1], p[2], p[3], f.heading, f.pitch * self.flip)
        end
        glide(self.from, home, k)
        if t >= View.CLOSE then self:release(self.why) end
    end

    -- What ends it all, whatever the state. Things that come and go by themselves (a scene, a black screen) count
    -- only when they were not there at the opening.
    local function trouble(slow)
        local x, y, z = port.body()
        if type(x) ~= "number" then return "no player" end
        if len(sub({ x, y, z }, o)) > (self.state == "close" and View.MOVED_CLOSING or View.MOVED) then return "moved" end
        local id2, model2 = port.who()
        if id2 ~= id then return "other character" end
        if model2 ~= model then return "other body" end
        if not slow then return nil end
        local s = port.signs()
        if type(s) ~= "table" then return nil end
        for _, name in ipairs({ "dead", "vehicle", "tumbling", "cutscene", "switch", "faded" }) do
            if s[name] and not first[name] then return name end
        end
        return nil
    end

    -- Every tick, open or not. An error in here is for the caller to catch, and to answer with release().
    function self:update(dt)
        dt = dt or 0
        if not self.on then
            if next(did) then
                owe_n = owe_n + 1
                if owe_n <= View.OWE_FAST or owe_n % 60 == 0 then
                    if give_back() then
                        owe_n = 0
                        say("OWED|all given back")
                    end
                end
            end
            ask("sweep", dt)
            return
        end
        t, watch = t + dt, watch + dt
        local slow = watch >= View.WATCH
        if slow then watch = 0 end
        local why = trouble(slow)
        if why then
            if self.state == "close" then return self:release(why) end
            return leave(why)
        end
        if self.mode == "overlay" then return end
        if slow and port.cam_ok() ~= true then
            if self.state == "close" then return self:release("view lost") end
            return fail("view lost")
        end
        port.cam_hold(dt)
        if self.state == "open" then
            opening(dt)
        elseif self.state == "use" then
            using(dt, slow)
        elseif self.state == "close" then
            closing()
        end
    end

    -- Whether the view of the tablet is on the screen (the pointer needs no other).
    function self:seeing() return self.on and self.mode ~= "overlay" and self.state ~= "close" end
    function self:changed() return next(did) ~= nil end
    return self
end

return require("vcl_memory").page("vcl_tablet_view", View)
