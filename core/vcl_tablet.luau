-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- The hands on the tablet ("immersive" mode): both arms of the character brought to a tablet that stands still in
-- the world, and kept there. Where the tablet stands, the view and everything else is vcl_tablet_view.
--
-- How (seen working in game on 24 Dec 2026):
--   * the game has no "hold a tablet" pose a script can ask for; the upper arms and forearms are turned by the
--     script itself (VISE's pose service) until the wrists, read back from the skeleton, stand at the tablet.
--     Turning the shoulders (clavicles) the same way tears the body apart: they are left to the game.
--   * the body breathes and shifts under the arms: the skeleton's root is given a fixed place with every pose, and
--     the arms are steered all along, by small steps, from the measured gap.
--   * once the wrists are there, each hand is turned until its palm lies against the back of the tablet, the fingers
--     pointing up and inwards, the thumb round the edge (computed from the measurements of 24 Dec 2026; the result has
--     NOT been seen in game yet).
-- Not done: the fingers. They keep the way the game holds them.
--
-- Pure: no game call. Everything of the game comes through `port` (see Tablet.new). Angles in degrees for the
-- arms, metres everywhere. Common subset of Luau and Lua 5.1. Tested outside the game.

local Tablet = {}

Tablet.GRIP = { 0.092, -0.10, -0.028 }              -- the right wrist, in the tablet's frame (left: mirrored)
Tablet.ELBOW = { 0.27, 0.10, 0.19 }                 -- where the right elbow is wanted, character's frame
-- The hand in its own frame, metres: where three knuckles are from the wrist, and on which side of (fingers x towards the
-- index) the palm is. Measured in game on 24 Dec 2026 by turning the hand 60 degrees about each of its axes (lab 13).
-- The knuckles are the bones INDEX, MIDDLE and LITTLE after the wrist's.
Tablet.HAND = {
    l = { index = { 0.0933, 0.0289, 0.0040 }, middle = { 0.0944, 0.0079, -0.0004 }, little = { 0.0778, -0.0365, 0.0140 }, palm = 1 },
    r = { index = { 0.0917, 0.0390, -0.0035 }, middle = { 0.0948, 0.0110, -0.0002 }, little = { 0.0786, -0.0368, -0.0153 }, palm = -1 },
}
Tablet.INDEX, Tablet.MIDDLE, Tablet.LITTLE = 7, 15, 29
Tablet.POINT = { -0.5, 0.866, 0 }   -- the way the right hand's fingers point, in the tablet's frame (left: mirrored)
Tablet.SIZE = 0.2                   -- a knuckle further from its measured distance than this share: not that hand
Tablet.TURN_MAX = 8                 -- degrees a hand may turn at one steering step
Tablet.TURN_DEAD = 1.5              -- degrees under which it is left alone
Tablet.AGAIN = 4                    -- times the arms are measured again before the tablet gives up
Tablet.REST = 30                    -- ticks waited before the arms are measured again
Tablet.WAIT = 4                                     -- ticks between a pose and its reading (seen enough in game)
Tablet.BONES = 420                                  -- skeleton indices looked at when the arms are searched
-- The arms as four angles each: upper arm about its x, y, z (applied in that order), forearm bend about z.
-- Starting point: what the solver found for the first character it was run on (24 Dec 2026).
Tablet.SEED = { l = { 12.5, -42.5, 60, 80 }, r = { -45, 105, -27.5, 75 } }
Tablet.NAMES = {
    l = { up = "skel_l_upperarm", fore = "skel_l_forearm", sign = -1 },
    r = { up = "skel_r_upperarm", fore = "skel_r_forearm", sign = 1 },
}
-- The skeleton's root is given a fixed place (bone 0, place 0,0,0), sent with every pose: the body then stops
-- swaying under the tablet. Measured in game on 24 Dec 2026 (lab 13): root 0 mm and spine 1 mm instead of 8 to
-- 13 cm, wrists within 5 mm; the body settles about 4 cm from where it idled. Not yet seen by the player.
Tablet.ROOT = { x = 0, y = 0, z = 0 }
Tablet.FAR = 0.12           -- a wrist further than this from its place: the arms are solved again
Tablet.DEAD = 0.004         -- a gap under this is left alone
Tablet.GAIN = 0.6           -- share of the measured gap corrected at each step
Tablet.LEARN = 0.5          -- share of what a step taught about the arm that is kept
Tablet.STEP_MAX = 2.5       -- degrees an angle may change at one steering step
Tablet.NUDGE = 3            -- degrees, to measure what each angle does to the wrist
Tablet.WILD = 0.05          -- metres: a gap that grows past this, and past twice the best one, is steered the wrong way
Tablet.WILD_STEPS = 4       -- so many steps in a row, and what the angles do is measured again from the best pose
Tablet.WILD_MAX = 12        -- times in a row before the tablet gives up
Tablet.WIGGLE = 12          -- degrees, to find which bones an arm carries
Tablet.MOVED = 0.008        -- metres: under this a bone has not moved
Tablet.CARRIED = 0.02       -- metres a bone must move with a wiggle to count as carried by it
Tablet.STILL = 4            -- bones that may move between two looks of a body that stands still
Tablet.LOOKS = 40           -- looks (about 3 s) given to the body to stand still
Tablet.PASSES = 3           -- times the arms are searched before the tablet gives up

local function qa(axis, deg)
    local h = math.rad(deg) / 2
    local s = math.sin(h)
    return { x = axis == 1 and s or 0, y = axis == 2 and s or 0, z = axis == 3 and s or 0, w = math.cos(h) }
end
local function qmul(a, b)
    return {
        w = a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z,
        x = a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
        y = a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
        z = a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
    }
end
-- The two turns given to the game for one arm.
-- A pose with a turn of its own (p.q) says the upper arm otherwise: that turn, then a small one about the three axes at
-- once. Three angles in a row go blind when the second is near 90 degrees, right where an arm holds a tablet: the
-- first and the third then do the same, the wrist cannot be steered one way, and the arm ends up flying off.
function Tablet.turns(p)
    if p.q then
        local n = math.sqrt(p[1] * p[1] + p[2] * p[2] + p[3] * p[3])
        if n < 1e-9 then return p.q, qa(3, p[4]) end
        local h = math.rad(n) / 2
        local k = math.sin(h) / n
        return qmul({ x = p[1] * k, y = p[2] * k, z = p[3] * k, w = math.cos(h) }, p.q), qa(3, p[4])
    end
    return qmul(qa(3, p[3]), qmul(qa(2, p[2]), qa(1, p[1]))), qa(3, p[4])
end

local function sub(a, b) return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end
local function dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function len(a) return math.sqrt(dot(a, a)) end
local function dist(a, b) return len(sub(a, b)) end
local function copy4(p) return { p[1], p[2], p[3], p[4], q = p.q } end
local function cross(a, b) return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] } end
local function unit(a)
    local n = len(a)
    if n < 1e-6 then return nil end
    return { a[1] / n, a[2] / n, a[3] / n }
end
-- Turns as three columns. of(a, b): a after b ; back(a, b): the undone a after b.
local function put(m, v)
    return { m[1][1] * v[1] + m[2][1] * v[2] + m[3][1] * v[3], m[1][2] * v[1] + m[2][2] * v[2] + m[3][2] * v[3], m[1][3] * v[1] + m[2][3] * v[2] + m[3][3] * v[3] }
end
local function of(a, b) return { put(a, b[1]), put(a, b[2]), put(a, b[3]) } end
local function undone(m) return { { m[1][1], m[2][1], m[3][1] }, { m[1][2], m[2][2], m[3][2] }, { m[1][3], m[2][3], m[3][3] } } end
-- The frame of a hand from its knuckles, counted from the wrist: fingers, towards the index, and the third.
function Tablet.hand_frame(index, middle, little)
    local f = unit(middle)
    local a = f and sub(index, little)
    a = a and unit(sub(a, { f[1] * dot(a, f), f[2] * dot(a, f), f[3] * dot(a, f) }))
    return a and { f, a, cross(f, a) } or nil
end
local function clamp1(v) return math.max(-1, math.min(1, v)) end
local function matrix(q)
    local x, y, z, w = q.x, q.y, q.z, q.w
    return { { 1 - 2 * (y * y + z * z), 2 * (x * y + w * z), 2 * (x * z - w * y) }, { 2 * (x * y - w * z), 1 - 2 * (x * x + z * z), 2 * (y * z + w * x) },
        { 2 * (x * z + w * y), 2 * (y * z - w * x), 1 - 2 * (x * x + y * y) } }
end
local function quaternion(m)
    local a, b, c = m[1][1], m[2][2], m[3][3]
    local q
    if a + b + c > 0 then
        q = { w = 1 + a + b + c, x = m[2][3] - m[3][2], y = m[3][1] - m[1][3], z = m[1][2] - m[2][1] }
    elseif a >= b and a >= c then
        q = { x = 1 + a - b - c, w = m[2][3] - m[3][2], y = m[1][2] + m[2][1], z = m[3][1] + m[1][3] }
    elseif b >= c then
        q = { y = 1 - a + b - c, w = m[3][1] - m[1][3], x = m[1][2] + m[2][1], z = m[2][3] + m[3][2] }
    else
        q = { z = 1 - a - b + c, w = m[1][2] - m[2][1], x = m[3][1] + m[1][3], y = m[2][3] + m[3][2] }
    end
    local n = math.sqrt(q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w)
    return { x = q.x / n, y = q.y / n, z = q.z / n, w = q.w / n }
end
-- From one turn towards another, by at most `most` degrees. Also how far apart they are, in degrees.
local function towards(a, b, most)
    local d = a.x * b.x + a.y * b.y + a.z * b.z + a.w * b.w
    local s = d < 0 and -1 or 1
    local apart = 2 * math.deg(math.acos(math.min(1, math.abs(d))))
    if apart <= most then return b, apart end
    local k = most / apart
    local q = { x = a.x + (b.x * s - a.x) * k, y = a.y + (b.y * s - a.y) * k, z = a.z + (b.z * s - a.z) * k, w = a.w + (b.w * s - a.w) * k }
    local n = math.sqrt(q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w)
    return { x = q.x / n, y = q.y / n, z = q.z / n, w = q.w / n }, apart
end
-- The turn to give a hand: seen (its frame now, in the world) with the turn q, wanted (its frame on the tablet), and what
-- its knuckles are in its own frame.
function Tablet.hand_turn(seen, q, wanted, own)
    local fore = of(of(seen, undone(own)), undone(matrix(q)))
    return quaternion(of(of(undone(fore), wanted), undone(own)))
end

-- The same pose, ready to be steered ; and back to four angles, to be kept or searched from.
local function based(p) return { 0, 0, 0, p[4], q = (Tablet.turns(p)) } end
function Tablet.flat(p)
    if not p.q then return p end
    local m = matrix((Tablet.turns(p)))
    local sy = clamp1(-m[1][3])
    local y = math.deg(math.asin(sy))
    if math.abs(sy) > 0.99999 then return { 0, y, math.deg(math.atan2(-m[2][1], m[2][2])), p[4] } end
    return { math.deg(math.atan2(m[2][3], m[3][3])), y, math.deg(math.atan2(m[1][2], m[1][1])), p[4] }
end
local function clamp(v, m) if v > m then return m elseif v < -m then return -m end return v end

-- Solves the 3 x 3 system m.x = e (Cramer). nil when it has no single answer.
local function solve3(m, e)
    local a, b, c = m[1][1], m[1][2], m[1][3]
    local d, f, g = m[2][1], m[2][2], m[2][3]
    local h, i, j = m[3][1], m[3][2], m[3][3]
    local det = a * (f * j - g * i) - b * (d * j - g * h) + c * (d * i - f * h)
    if math.abs(det) < 1e-18 then return nil end
    return {
        (e[1] * (f * j - g * i) - b * (e[2] * j - g * e[3]) + c * (e[2] * i - f * e[3])) / det,
        (a * (e[2] * j - g * e[3]) - e[1] * (d * j - g * h) + c * (d * e[3] - e[2] * h)) / det,
        (a * (f * e[3] - e[2] * i) - b * (d * e[3] - e[2] * h) + e[1] * (d * i - f * h)) / det,
    }
end
-- The change of the four angles that closes the gap e, given what each angle does to the wrist (J, metres per
-- degree, one column an angle): the smallest such change, damped so that a weak angle is not asked the impossible.
function Tablet.correction(J, e)
    local m = { { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 } }
    for r = 1, 3 do
        for c = 1, 3 do
            local s = 0
            for k = 1, 4 do s = s + J[k][r] * J[k][c] end
            m[r][c] = s
        end
        m[r][r] = m[r][r] + 2e-7
    end
    local y = solve3(m, e)
    if not y then return { 0, 0, 0, 0 } end
    local out = {}
    for k = 1, 4 do out[k] = J[k][1] * y[1] + J[k][2] * y[2] + J[k][3] * y[3] end
    return out
end

-- port: everything of the game.
--   there() -> bool                   whether the tablet is there
--   offset(x, y, z) -> x, y, z        a point of the tablet's own frame, in the world (nil: no tablet)
--   bone(i) -> x, y, z                a bone of the character, in the world (nil: none)
--   pose(rows) -> ok                  rows[bone name] = { rot = quaternion }; clear()
--   frame() -> x, y, z, heading       the character: origin and heading (radians)
-- opts: fit (what a former session kept: { l = {4 angles}, r = {...}, idx = { l = { el, wr }, r = {...} } }),
--       save(fit), log(text)
function Tablet.new(port, opts)
    opts = opts or {}
    local self = { port = port, on = false, state = "off", failed = nil }
    local log = opts.log or function() end
    local function say(s) log("VCL|TABLET|HANDS|" .. s) end
    local arms, fit = {}, nil
    local wait, lost = 0, 0
    local find, sol, jac, track

    local function bone(i)
        local x, y, z = port.bone(i)
        if type(x) ~= "number" then return nil end
        return { x, y, z }
    end
    local function at(x, y, z)
        local a, b, c = port.offset(x, y, z)
        if type(a) ~= "number" then return nil end
        return { a, b, c }
    end
    local function apply(which)
        local rows = {}
        for _, a in ipairs(arms) do
            local up, fore = Tablet.turns(a[which] or a.p)
            rows[a.names.up] = { rot = up }
            rows[a.names.fore] = { rot = fore }
            if a.q and a.wr then rows[a.wr] = { rot = a.q } end
        end
        if Tablet.ROOT then rows[0] = { pos = Tablet.ROOT } end
        wait = Tablet.WAIT
        return port.pose(rows) == true
    end
    local function target(a)
        return at(Tablet.GRIP[1] * a.names.sign, Tablet.GRIP[2], Tablet.GRIP[3])
    end
    local function gap(a)
        local w, tg = bone(a.wr), target(a)
        if not w or not tg then return nil end
        return sub(tg, w), w
    end
    local function keep()
        if not opts.save or #arms < 2 then return end
        -- Only a pose that holds the tablet is worth keeping: one read while the body was thrown about would
        -- start the next time from nowhere.
        if track and track.worst and track.worst > Tablet.FAR then return end
        local out = { idx = {} }
        for _, a in ipairs(arms) do
            out[a.key] = copy4(Tablet.flat(a.p))
            out.idx[a.key] = { el = a.el, wr = a.wr }
        end
        pcall(opts.save, out)
    end
    -- A kept pose is used only when it is four real numbers (whether it fits the body is checked on the body).
    local function sane(p)
        if type(p) ~= "table" or #p ~= 4 then return false end
        for k = 1, 4 do
            if type(p[k]) ~= "number" or p[k] ~= p[k] or math.abs(p[k]) > 100000 then return false end
        end
        return true
    end
    local function fail(why)
        self.failed = why
        say("FAIL|" .. tostring(why))
        self:stop("fail")
    end

    function self:start()
        if self.on then return true end
        self.failed = nil
        fit = opts.fit
        if type(fit) == "function" then fit = fit() end     -- nothing kept yet: the function answers nil
        if type(fit) ~= "table" then fit = nil end
        self.on, self.state = true, "wear"
        arms, wait, lost = {}, 0, 0
        find, sol, jac, track = nil, nil, nil, { n = 0, far = 0 }
        self.searched, self.kept, self.passes, self.proved, self.bad, self.losts, self.wild = false, false, 0, false, 0, 0, 0
        say("START")
        return true
    end

    function self:stop(reason)
        if not self.on then return end
        if self.state == "track" then keep() end
        self.on, self.state = false, "off"
        pcall(port.clear)           -- the clean-up of vcl_tablet_view asks for it again until it is done
        say("STOP|" .. tostring(reason))
    end

    function self:active() return self.on end

    -- Which bones each arm carries. One arm at a time, the upper arm is turned a little, then the forearm bent a
    -- little; each time the body is first seen standing still, so that what moves is the arm's doing.
    -- The elbow is the first bone the upper arm carries and the forearm does not. The wrist is the first bone
    -- after it that both carry and that turns about that elbow by the angle the forearm was given (the skeleton
    -- lists a limb from its root, so the fingers and the helper bones come after the wrist).
    -- Seen in game on 24 Dec 2026 , with the rule "the first bone that moves": the body was still moving
    -- when the tablet came out, a bone of the body was taken for the right wrist (forearm 0.61 m) and the tablet
    -- gave up. Hence the still look, the two wiggles read together, the angle check and the second chances.
    local function snapshot()
        local s = {}
        for i = 0, Tablet.BONES do s[i] = bone(i) end
        return s
    end
    local function moves(base, now)
        local d, n = {}, 0
        for i = 0, Tablet.BONES do
            local p, q = base[i], now[i]
            if p and q then
                d[i] = dist(p, q)
                if d[i] > Tablet.MOVED then n = n + 1 end
            end
        end
        return d, n
    end
    local function pick(a)
        a.el, a.wr, a.len = nil, nil, -1
        if not (a.dU and a.dW) then return end
        for i = 0, Tablet.BONES do
            local u, w = a.dU[i], a.dW[i]
            if u and w and u >= Tablet.CARRIED and w < Tablet.MOVED then a.el = i break end
        end
        if not a.el then return end
        local e = a.baseW[a.el]
        local turn = 2 * math.sin(math.rad(Tablet.WIGGLE) / 2)
        for i = a.el + 1, Tablet.BONES do
            local u, w = a.dU[i], a.dW[i]
            if u and w and u >= Tablet.CARRIED and w >= Tablet.CARRIED then
                -- Carried by the forearm: as far from the elbow after the bend as before, and moved by what
                -- that bend makes at that distance.
                local r, r2 = dist(a.baseW[i], e), dist(a.nowW[i], e)
                if r > 0.05 and math.abs(r2 - r) < Tablet.MOVED and w / r > turn * 0.7 and w / r < turn * 1.3 then
                    a.wr, a.len = i, r
                    break
                end
            end
        end
    end
    local function find_step()
        if not find then
            self.passes = (self.passes or 0) + 1
            find = { arm = 1, part = "U", looks = 0 }
        end
        local a = arms[find.arm]
        local now = snapshot()
        wait = Tablet.WAIT
        if not find.wiggled then
            if find.prev then
                local _, n = moves(find.prev, now)
                if n <= Tablet.STILL then
                    find.base, find.prev, find.wiggled = now, nil, true
                    a.try = copy4(a.p)
                    -- The upper arm's second angle: it swings the elbow by its full reach wherever the arm points (the
                    -- third hardly moves the elbow of an arm that points along that turn's axis).
                    if find.part == "U" then a.try[2] = a.try[2] + Tablet.WIGGLE else a.try[4] = a.try[4] + Tablet.WIGGLE end
                    apply("try")
                    return
                end
                find.looks = find.looks + 1
                if find.looks > Tablet.LOOKS then
                    say(string.format("STILL|%d bones still moving", n))
                    return fail("body not still")
                end
            end
            find.prev = now
            return
        end
        local d, n = moves(find.base, now)
        if find.part == "U" then
            a.dU, a.nU = d, n
        else
            a.dW, a.nW, a.baseW, a.nowW = d, n, find.base, now
        end
        a.try, find.wiggled, find.prev = nil, false, nil
        apply("p")
        if find.part == "U" then find.part = "W" return end
        pick(a)
        say(string.format("ARM|%s|elbow=%s (%d moved)|wrist=%s (%d moved)|forearm=%.3f", a.key, tostring(a.el), a.nU or 0, tostring(a.wr), a.nW or 0, a.len or -1))
        a.dU, a.dW, a.baseW, a.nowW = nil, nil, nil, nil
        find.part, find.arm = "U", find.arm + 1
        if find.arm <= #arms then return end
        find = nil
        local ok = true
        for _, b in ipairs(arms) do
            if not b.el or not b.wr or (b.len or -1) < 0.12 or b.len > 0.45 then ok = false end
        end
        -- The two forearms of one body have the same length.
        if ok and math.abs(arms[1].len - arms[2].len) > 0.2 * math.max(arms[1].len, arms[2].len) then ok = false end
        if ok then
            self.state = "check"
        elseif self.passes >= Tablet.PASSES then
            return fail("arm not found")
        else
            say("ARM|not sure: searched again")
            for _, b in ipairs(arms) do b.el, b.wr = nil, nil end
        end
    end

    -- How good a pose is for one arm: the wrist at its place first, the elbow near where it is wanted second.
    local function cost(a)
        local e = gap(a)
        local el = bone(a.el)
        if not e or not el then return nil end
        local fx, fy, fz, h = port.frame()
        if type(fx) ~= "number" then return nil end
        local s, f, up = Tablet.ELBOW[1] * a.names.sign, Tablet.ELBOW[2], Tablet.ELBOW[3]
        local want = { fx + math.cos(h) * s - math.sin(h) * f, fy + math.sin(h) * s + math.cos(h) * f, fz + up }
        local d = len(e)
        local de = dist(el, want)
        return d * d + 0.08 * de * de, d
    end
    -- From scratch: one angle at a time, both ways, the step halved when nothing gets better.
    local function solve_step()
        if sol.pending then
            for _, a in ipairs(arms) do
                local k, e = cost(a)
                if k and (a.best == nil or k < a.best - 1e-7) then
                    a.best, a.err, a.p = k, e, a.try
                    sol.better = true
                end
            end
            sol.pending, sol.evals = false, sol.evals + 1
            if sol.base then
                sol.base = false
            elseif sol.dir == 1 then
                sol.dir = -1
            else
                sol.dir, sol.dim = 1, sol.dim + 1
                if sol.dim > 4 then
                    sol.dim, sol.sweeps = 1, sol.sweeps + 1
                    if not sol.better or sol.sweeps >= 4 then
                        sol.step, sol.sweeps = sol.step / 2, 0
                        if sol.step < 1.2 then
                            for _, a in ipairs(arms) do
                                a.try = nil
                                say(string.format("SOLVED|%s|%.1f,%.1f,%.1f,%.1f|wrist %.3f|%d tries", a.key, a.p[1], a.p[2], a.p[3], a.p[4], a.err or -1, sol.evals))
                                if (a.err or 1) > 0.2 then return fail("hands do not reach") end
                            end
                            sol = nil
                            apply("p")
                            self.state = "jac"
                            return
                        end
                    end
                    sol.better = false
                end
            end
        end
        for _, a in ipairs(arms) do
            local p = copy4(a.p)
            if a.best ~= nil then p[sol.dim] = p[sol.dim] + sol.dir * sol.step end
            a.try = p
        end
        if arms[1].best == nil then sol.base = true end
        apply("try")
        sol.pending = true
    end

    -- What one degree of each angle does to the wrist, measured: four small nudges, both arms at once. The pose without
    -- a nudge is read before and after each: what the body itself moved meanwhile is taken off. Without that (seen
    -- in game on 24 Dec 2026, and in the tests with a body that sways) the arms were steered the wrong way and flew off.
    local function jac_step()
        if not jac then
            jac = { k = 0 }
            for _, a in ipairs(arms) do
                a.p = based(a.p)
                a.w0, a.w1 = bone(a.wr), nil
                a.J = {}
            end
        elseif not jac.back then
            for _, a in ipairs(arms) do
                a.w1, a.try = bone(a.wr), nil
            end
            jac.back = true
            apply("p")
            return
        else
            for _, a in ipairs(arms) do
                local w, w0, w1 = bone(a.wr), a.w0, a.w1
                if w and w0 and w1 then
                    local c = 2 * Tablet.NUDGE
                    a.J[jac.k] = { (2 * w1[1] - w0[1] - w[1]) / c, (2 * w1[2] - w0[2] - w[2]) / c, (2 * w1[3] - w0[3] - w[3]) / c }
                else
                    a.J[jac.k] = { 0, 0, 0 }
                end
                a.w0 = w
            end
            jac.back = false
        end
        jac.k = jac.k + 1
        if jac.k <= 4 then
            for _, a in ipairs(arms) do
                a.try = copy4(a.p)
                a.try[jac.k] = a.try[jac.k] + Tablet.NUDGE
            end
            apply("try")
            return
        end
        jac = nil
        apply("p")
        -- A forearm that bends moves its wrist by 2.5 to 7 mm a degree. Anything else: these are not the arms.
        for _, a in ipairs(arms) do
            local bend = len(a.J[4])
            if bend < 0.0015 or bend > 0.009 then
                say(string.format("JAC|%s|bend %.4f m/deg: not an arm", a.key, bend))
                if self.proved then
                    -- These bones have held the tablet: it is the body that moved while it was measured (seen in
                    -- game on 24 Dec 2026 , the character thrown about by the player's own keys).
                    self.bad = (self.bad or 0) + 1
                    if self.bad > Tablet.AGAIN then return fail("hands lost") end
                    wait = Tablet.REST
                    self.state = "jac"
                    return
                end
                if self.searched then return fail("arm not found") end
                self.searched, self.passes = true, 0
                for _, b in ipairs(arms) do b.el, b.wr, b.p = nil, nil, Tablet.flat(b.p) end
                self.state = "find"
                return
            end
        end
        self.state = "track"
        -- The last gap read is carried on: after a loss nothing is kept until the hands are read back in place.
        local was = track and track.worst
        track = { n = 0, far = 0, worst = was }
        self.proved, self.bad = true, 0
        keep()
        say("READY")
    end

    -- Turns a hand towards the tablet. True when its turn changed. The first time it is looked at with no turn of its own,
    -- so that the turn it has is known. A body whose bones are not laid out like the measured one keeps its hands as they are.
    local ID = { x = 0, y = 0, z = 0, w = 1 }
    local function hand_step(a)
        if a.nohand then return false end
        local G, w = Tablet.HAND[a.key], bone(a.wr)
        local i, m, l = bone(a.wr + Tablet.INDEX), bone(a.wr + Tablet.MIDDLE), bone(a.wr + Tablet.LITTLE)
        local o, x, y = at(0, 0, 0), at(1, 0, 0), at(0, 1, 0)
        if not (w and o and x and y) then return false end
        local ok = i and m and l
        if ok then
            i, m, l = sub(i, w), sub(m, w), sub(l, w)
            for _, p in ipairs({ { i, G.index }, { m, G.middle }, { l, G.little } }) do
                local want = len(p[2])
                if math.abs(len(p[1]) - want) > want * Tablet.SIZE then ok = false end
            end
        end
        local seen, own = ok and Tablet.hand_frame(i, m, l), Tablet.hand_frame(G.index, G.middle, G.little)
        x, y = unit(sub(x, o)), unit(sub(y, o))
        if not seen or not x or not y then
            if a.q then return false end            -- it was that hand a moment ago: looked at again later
            a.nohand = true
            say("HAND|" .. a.key .. "|not laid out as measured: left as it is")
            return false
        end
        if not a.q then
            a.q = ID
            return true
        end
        local n = cross(x, y)
        local P = Tablet.POINT
        local f = unit({ x[1] * P[1] * a.names.sign + y[1] * P[2] + n[1] * P[3], x[2] * P[1] * a.names.sign + y[2] * P[2] + n[2] * P[3],
            x[3] * P[1] * a.names.sign + y[3] * P[2] + n[3] * P[3] })
        local palm = { n[1] * G.palm, n[2] * G.palm, n[3] * G.palm }
        local side = cross(palm, f)
        local q, off = towards(a.q, Tablet.hand_turn(seen, a.q, { f, side, palm }, own), Tablet.TURN_MAX)
        a.off = off
        if off < Tablet.TURN_DEAD then
            if not a.placed then
                a.placed = true
                say("HAND|" .. a.key .. "|on the tablet")
            end
            return false
        end
        a.q = q
        return true
    end

    -- What the last step really did to the wrist corrects what each angle is thought to do: it changes as the arm turns.
    local function learn(a, e)
        local dp = a.dp
        if not dp then return end
        local n = dp[1] ^ 2 + dp[2] ^ 2 + dp[3] ^ 2 + dp[4] ^ 2
        if n < 1 then return end                -- under a degree, the body's own movement would be learnt instead
        local w = sub(at(0, 0, 0), e)
        for i = 1, 3 do
            local miss = w[i] - dp.from[i]
            for k = 1, 4 do miss = miss - a.J[k][i] * dp[k] end
            for k = 1, 4 do a.J[k][i] = a.J[k][i] + Tablet.LEARN * miss * dp[k] / n end
        end
    end
    local function track_step()
        local moved = false
        local worst = 0
        for _, a in ipairs(arms) do
            local e = gap(a)
            a.was = copy4(a.p)              -- the pose that gave this gap
            if e then learn(a, e) end
            a.dp = nil
            if e then
                local d = len(e)
                if d > worst then worst = d end
                if d > Tablet.DEAD then
                    local dp, most = Tablet.correction(a.J, e), 0
                    for k = 1, 4 do
                        dp[k] = dp[k] * Tablet.GAIN
                        most = math.max(most, math.abs(dp[k]))
                    end
                    -- Shortened as a whole: each angle cut on its own, the wrist would go another way.
                    local cut = most > Tablet.STEP_MAX and Tablet.STEP_MAX / most or 1
                    for k = 1, 4 do dp[k] = dp[k] * cut a.p[k] = a.p[k] + dp[k] end
                    a.p = based(a.p)
                    a.dp = { dp[1], dp[2], dp[3], dp[4], from = sub(at(0, 0, 0), e) }
                    moved = true
                end
            end
            if hand_step(a) then moved = true end
        end
        track.n = track.n + 1
        track.worst = worst
        -- Steered the wrong way: back to the best pose, and measured again before the arms are far away.
        if track.best == nil or worst < track.best.worst then
            track.best, track.wild = { worst = worst }, 0
            for i, a in ipairs(arms) do track.best[i] = a.was end
        elseif worst > Tablet.WILD and worst > 2 * track.best.worst then
            track.wild = (track.wild or 0) + 1
            if track.wild >= Tablet.WILD_STEPS then
                self.wild = (self.wild or 0) + 1
                if self.wild > Tablet.WILD_MAX then return fail("hands not steady") end
                say(string.format("TRACK|steered to %.3f from %.3f: measured again", worst, track.best.worst))
                for i, a in ipairs(arms) do a.p = copy4(track.best[i]) end
                apply("p")
                self.state = "jac"
                return
            end
        else
            track.wild = 0
        end
        if worst < Tablet.WILD / 2 then self.wild = 0 end
        track.far = worst > Tablet.FAR and track.far + 1 or 0
        if worst <= Tablet.FAR then self.losts = 0 end
        if track.far > 40 then
            -- The steering does not hold the hands any more: measured again from where they are.
            self.losts = (self.losts or 0) + 1
            local o, r = at(0, 0, 0), bone(0)
            say(string.format("TRACK|lost at %.3f (%d in a row)|tablet %s|root %s: measured again", worst, self.losts,
                o and string.format("%.3f,%.3f,%.3f", o[1], o[2], o[3]) or "-", r and string.format("%.3f,%.3f,%.3f", r[1], r[2], r[3]) or "-"))
            if self.losts >= 3 then return fail("hands lost") end
            -- The pose the measure starts from is the one on the body.
            if moved then apply("p") end
            self.state = "jac"
            return
        end
        if moved then apply("p") else wait = 2 end
    end

    function self:update()
        if not self.on then return end
        local there = port.there() == true
        if self.state == "wear" then
            if there then
                for _, key in ipairs({ "l", "r" }) do
                    local kept = fit and fit[key]
                    local idx = fit and fit.idx and fit.idx[key]
                    arms[#arms + 1] = { key = key, names = Tablet.NAMES[key], p = copy4(sane(kept) and kept or Tablet.SEED[key]),
                        el = idx and idx.el, wr = idx and idx.wr }
                end
                if not apply("p") then return fail("no pose") end
                self.kept = arms[1].wr ~= nil and arms[1].el ~= nil and arms[2].wr ~= nil and arms[2].el ~= nil
                self.state = self.kept and "check" or "find"
                say("WORN|" .. self.state)
            end
            return
        end
        if there then lost = 0 else
            lost = lost + 1
            if lost > 90 then return fail("tablet lost") end
            return
        end
        if wait > 0 then
            wait = wait - 1
            return
        end
        if self.state == "find" then
            find_step()
        elseif self.state == "check" then
            local worst = 0
            for _, a in ipairs(arms) do
                local e = gap(a)
                local d = e and len(e) or 9
                if d > worst then worst = d end
            end
            say(string.format("CHECK|%.3f", worst))
            if worst > Tablet.FAR and self.kept and not self.searched then
                -- What a former session kept does not fit this body (another character): its arms are searched
                -- again before anything is solved.
                self.searched, self.passes = true, 0
                for _, a in ipairs(arms) do a.el, a.wr = nil, nil end
                self.state = "find"
            elseif worst > Tablet.FAR then
                local scratch = worst > 0.35
                for _, a in ipairs(arms) do
                    a.best, a.err = nil, nil
                    if scratch then a.p = { 0, 0, 0, 0 } end
                end
                sol = { step = scratch and 40 or 16, dim = 1, dir = 1, sweeps = 0, evals = 0 }
                self.state = "solve"
            else
                self.state = "jac"
            end
        elseif self.state == "solve" then
            solve_step()
        elseif self.state == "jac" then
            jac_step()
        elseif self.state == "track" then
            track_step()
        end
    end

    -- For the tests and the journal.
    function self:arms() return arms end
    function self:gaps()
        local out = {}
        for i, a in ipairs(arms) do
            local e = a.wr and gap(a)
            out[i] = e and len(e) or nil
        end
        return out
    end
    return self
end

return require("vcl_memory").page("vcl_tablet", Tablet)
