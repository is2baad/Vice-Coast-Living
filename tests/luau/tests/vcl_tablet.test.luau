-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The hands on the tablet ("immersive"): the arms found, the hands brought to a tablet that stands still in the
-- world, and kept there. The game is a small made-up body: two arms of two bones, and a tablet.
-- The view, the opening, the closing and the clean-up: vcl_tablet_view.test.luau.
local T = require("vise_test")
local Tablet = require("vcl_tablet")

local function rot(q, v)
    -- v turned by the quaternion q
    local x, y, z, w = q.x, q.y, q.z, q.w
    local tx, ty, tz = 2 * (y * v[3] - z * v[2]), 2 * (z * v[1] - x * v[3]), 2 * (x * v[2] - y * v[1])
    return { v[1] + w * tx + (y * tz - z * ty), v[2] + w * ty + (z * tx - x * tz), v[3] + w * tz + (x * ty - y * tx) }
end
local function qmul(a, b)
    return { w = a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z, x = a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
        y = a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x, z = a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w }
end
local ID = { x = 0, y = 0, z = 0, w = 1 }
local function qa(x, y, z, deg)
    local n, h = math.sqrt(x * x + y * y + z * z), math.rad(deg) / 2
    return { x = x / n * math.sin(h), y = y / n * math.sin(h), z = z / n * math.sin(h), w = math.cos(h) }
end
local function dist(a, b) return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2) end

-- opts: delay (ticks before a pose shows), sway (metres the shoulders move), never_there, deaf (poses ignored),
-- shift (added to every arm bone index), upper / fore (bone lengths), jumpy (a bone of the body, listed before
-- the arms, that never stays in place), settle (ticks during which the whole body still moves), thrown = { from, to }
local function world(opts)
    opts = opts or {}
    local W = { tick = 0, queue = {}, quats = {}, log = {}, cleared = 0, posed = 0 }
    local heading = 0.7
    local origin = { 100, 200, 30 }
    local L1, L2 = opts.upper or 0.30, opts.fore or 0.26
    local shift = opts.shift or 0
    local function pw(s, f, h)
        return { origin[1] + math.cos(heading) * s - math.sin(heading) * f, origin[2] + math.sin(heading) * s + math.cos(heading) * f, origin[3] + h }
    end
    local c35, s35 = math.cos(math.rad(35)), math.sin(math.rad(35))
    local function tab(x, y, z)
        return pw(x, 0.36 + y * c35 - z * s35, 0.22 + y * s35 + z * c35)
    end
    local function sway()
        local a = opts.sway or 0
        -- opts.thrown = { from, to }: between these ticks the body is thrown about (the player strikes, aims...)
        local th = opts.thrown
        if th and W.tick >= th[1] and W.tick < th[2] then
            return 0.35 * math.sin(W.tick * 0.9), 0.3 * math.cos(W.tick * 0.7)
        end
        return a * math.sin(W.tick / 150), a * 0.6 * math.sin(W.tick / 230)
    end
    local arms = {
        l = { sign = -1, up = "skel_l_upperarm", fore = "skel_l_forearm", base = 117 + shift },
        r = { sign = 1, up = "skel_r_upperarm", fore = "skel_r_forearm", base = 325 + shift },
    }
    local function chain(a)
        local dz, dy = sway()
        local s = { a.sign * 0.19, 0.02 + dy, 0.47 + dz }
        local qu = W.quats[a.up] or ID
        local qf = qmul(qu, W.quats[a.fore] or ID)
        local d1, d2 = rot(qu, { a.sign, 0, 0 }), rot(qf, { a.sign, 0, 0 })
        local e = { s[1] + L1 * d1[1], s[2] + L1 * d1[2], s[3] + L1 * d1[3] }
        local w = { e[1] + L2 * d2[1], e[2] + L2 * d2[2], e[3] + L2 * d2[3] }
        return s, e, w, d2
    end
    local port = {}
    function port.there()
        W.tick = W.tick + 1
        if not opts.deaf then
            for i = #W.queue, 1, -1 do
                if W.queue[i].at <= W.tick then
                    for name, row in pairs(W.queue[i].rows) do W.quats[name] = row.rot end
                    table.remove(W.queue, i)
                end
            end
        end
        return not opts.never_there and W.tick > 20
    end
    function port.offset(x, y, z)
        local p = tab(x, y, z)
        return p[1], p[2], p[3]
    end
    local function slide()
        if opts.settle and W.tick < opts.settle then return 0.004 * (opts.settle - W.tick) end
        return 0
    end
    function port.bone(i)
        if i == 0 or i == 10 or i == 111 then
            local p = pw(0, 0, i == 0 and 0 or 0.3)
            if i == 10 and opts.jumpy then p[3] = p[3] + ((W.tick % 2 == 0) and 0.03 or -0.03) end
            return p[1] + slide(), p[2], p[3]
        end
        for _, a in pairs(arms) do
            local k = i - a.base
            -- opts.hands: a knuckle of the hand, whose bones lie on the forearm in a way of their own
            local g = opts.hands and Tablet.HAND[a.sign < 0 and "l" or "r"]
            local kn = g and (k == 9 and g.index or k == 17 and g.middle or k == 31 and g.little)
            if kn then
                local _, _, w = chain(a)
                local q = qmul(qmul(W.quats[a.up] or ID, W.quats[a.fore] or ID), qmul(a.sign < 0 and qa(1, 2, 0.4, 130) or qa(0.3, -1, 1, 75), W.quats[a.base + 2] or ID))
                local size = opts.hands
                local v = rot(q, { kn[1] * size, kn[2] * size, kn[3] * size })
                local p = pw(w[1] + v[1], w[2] + v[2], w[3] + v[3])
                return p[1] + slide(), p[2], p[3]
            end
            if k >= 0 and k <= 6 then
                local s, e, w, d2 = chain(a)
                local at = k == 0 and s or k == 1 and e or { w[1] + d2[1] * 0.03 * (k - 2), w[2] + d2[2] * 0.03 * (k - 2), w[3] + d2[3] * 0.03 * (k - 2) }
                local p = pw(at[1], at[2], at[3])
                return p[1] + slide(), p[2], p[3]
            end
        end
        return nil
    end
    function port.pose(rows)
        W.posed = W.posed + 1
        table.insert(W.queue, { at = W.tick + (opts.delay or 2), rows = rows })
        return true
    end
    function port.clear() W.cleared = W.cleared + 1 W.quats, W.queue = {}, {} end
    function port.frame() return origin[1], origin[2], origin[3], heading end
    W.port, W.tab, W.pw = port, tab, pw
    function W.said(what)
        for _, l in ipairs(W.log) do
            if string.find(l, what, 1, true) then return l end
        end
        return nil
    end
    return W
end

local function rig(W, opts)
    opts = opts or {}
    opts.log = function(s) table.insert(W.log, s) end
    return Tablet.new(W.port, opts)
end
-- Runs the rig until it says READY (or stops), at most `max` ticks. Returns the ticks it took.
local function run(W, r, max, until_ready)
    for i = 1, max do
        r:update(1 / 60)
        if i % 12 == 0 then T.wait(1) end
        if until_ready and (W.said("READY") or not r:active()) then return i end
    end
    return max
end

T.test("the two turns of an arm: the upper arm about x, then y, then z; the forearm bends about z", function()
    local up, fore = Tablet.turns({ 0, 0, 90, 30 })
    local v = rot(up, { 1, 0, 0 })
    T.truthy(math.abs(v[1]) < 1e-6 and math.abs(v[2] - 1) < 1e-6)
    local f = rot(fore, { 1, 0, 0 })
    T.truthy(math.abs(f[1] - math.cos(math.rad(30))) < 1e-6 and math.abs(f[2] - math.sin(math.rad(30))) < 1e-6)
    -- x first: a turn about x leaves the arm's own axis where it is, whatever comes after
    local a = rot((Tablet.turns({ 70, 0, 90, 0 })), { 1, 0, 0 })
    T.truthy(math.abs(a[2] - 1) < 1e-6)
end)

T.test("the correction closes the gap it is given, with the smallest change of the angles", function()
    -- each of the first three angles moves the wrist 5 mm a degree along one axis; the fourth, half of the first
    local J = { { 0.005, 0, 0 }, { 0, 0.005, 0 }, { 0, 0, 0.005 }, { 0.0025, 0, 0 } }
    local dp = Tablet.correction(J, { 0.01, -0.02, 0.005 })
    local got = { 0, 0, 0 }
    for k = 1, 4 do for r = 1, 3 do got[r] = got[r] + J[k][r] * dp[k] end end
    T.truthy(math.abs(got[1] - 0.01) < 2e-4 and math.abs(got[2] + 0.02) < 2e-4 and math.abs(got[3] - 0.005) < 2e-4)
    T.truthy(dp[1] > dp[4] and dp[4] > 0)           -- the stronger angle does more of the work
    -- an arm that cannot move the wrist at all asks for nothing, and does not fail
    local none = Tablet.correction({ { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 } }, { 0.01, 0, 0 })
    T.equal(none[1], 0)
end)

T.test("first time: the arms are found and the hands brought to the tablet", function()
    local W = world()
    local kept
    local r = rig(W, { save = function(f) kept = f end })
    T.equal(r:start(), true)
    local n = run(W, r, 1500, true)
    T.truthy(W.said("READY") ~= nil)
    T.truthy(n < 1400)
    T.equal(r.state, "track")
    -- which bones: the first that moves when the forearm bends is the wrist, when the upper arm turns the elbow
    local arms = r:arms()
    T.equal(arms[1].key, "l")
    T.equal(arms[1].el, 118)
    T.equal(arms[1].wr, 119)
    T.equal(arms[2].el, 326)
    T.equal(arms[2].wr, 327)
    run(W, r, 40)
    local g = r:gaps()
    T.truthy(g[1] < 0.02 and g[2] < 0.02)
    -- kept for the next time: four angles an arm and the bones
    T.truthy(kept ~= nil and #kept.l == 4 and #kept.r == 4)
    T.equal(kept.idx.l.wr, 119)
    T.equal(kept.idx.r.el, 326)
end)

T.test("a bone of the body that never stays in place is not taken for an arm", function()
    local W = world({ jumpy = true })
    local r = rig(W)
    r:start()
    run(W, r, 1500, true)
    T.truthy(W.said("READY") ~= nil)
    local arms = r:arms()
    T.equal(arms[1].el, 118)
    T.equal(arms[1].wr, 119)
    T.equal(arms[2].el, 326)
    T.equal(arms[2].wr, 327)
    T.equal(W.said("searched again"), nil)
end)

T.test("a body still moving when the tablet comes out: the arms are searched only once it stands still", function()
    local W = world({ settle = 120 })               -- as when the player was walking a moment before
    local r = rig(W)
    r:start()
    local n = run(W, r, 1500, true)
    T.truthy(W.said("READY") ~= nil)
    T.truthy(n > 120)
    local arms = r:arms()
    T.equal(arms[1].wr, 119)
    T.equal(arms[2].wr, 327)
    T.equal(W.said("searched again"), nil)          -- it waited: it did not guess and start over
end)

T.test("a body that never stands still: the tablet gives up and says so", function()
    local W = world({ settle = 100000 })
    local r = rig(W)
    r:start()
    run(W, r, 900, true)
    T.equal(r:active(), false)
    T.equal(r.failed, "body not still")
    T.truthy(W.cleared >= 1)                        -- the arms are given back to the game
end)

T.test("the body is thrown about for two seconds: the tablet does not give up, the hands come back, nothing bad is kept", function()
    local W = world({ thrown = { 1300, 1420 } })
    local kept
    local r = rig(W, { save = function(f) kept = f end })
    r:start()
    run(W, r, 1250, true)
    T.truthy(W.said("READY") ~= nil)
    T.truthy(W.tick < 1300)
    local good = { kept.l[1], kept.l[2], kept.l[3], kept.l[4] }
    kept = nil
    for i = 1, 1420 - W.tick do
        r:update(1 / 60)
        if i % 12 == 0 then T.wait(1) end
    end
    T.equal(kept, nil)                              -- nothing was kept while the hands were off the tablet
    run(W, r, 500)
    T.equal(r:active(), true)
    T.equal(r.state, "track")
    local g = r:gaps()
    T.truthy(g[1] < 0.02 and g[2] < 0.02)
    T.equal(W.said("searched again"), nil)          -- the bones that held the tablet were not thrown away
    local arms = r:arms()
    T.equal(arms[1].wr, 119)
    T.equal(arms[2].wr, 327)
    r:stop("closed")
    T.truthy(kept ~= nil)                           -- and what is kept at the end holds the tablet
    T.truthy(math.abs(kept.l[4] - good[4]) < 25)
end)

T.test("the body moves under the arms: the hands are steered and stay at the tablet", function()
    local W = world({ sway = 0.05 })
    local r = rig(W)
    r:start()
    run(W, r, 1500, true)
    T.truthy(W.said("READY") ~= nil)
    local worst = 0
    for i = 1, 600 do
        r:update(1 / 60)
        if i % 12 == 0 then T.wait(1) end
        local g = r:gaps()
        if i > 30 then worst = math.max(worst, g[1], g[2]) end
    end
    T.truthy(worst < 0.02)
    -- and the same arms left alone drift by centimetres: the steering is what holds them
    local W2 = world({ sway = 0.05 })
    local r2 = rig(W2)
    r2:start()
    run(W2, r2, 1500, true)
    local loose = 0
    local hold = Tablet.GAIN
    Tablet.GAIN = 0
    for i = 1, 600 do
        r2:update(1 / 60)
        if i % 12 == 0 then T.wait(1) end
        local g = r2:gaps()
        loose = math.max(loose, g[1], g[2])
    end
    Tablet.GAIN = hold
    T.truthy(loose > 0.035)
end)

T.test("next time: what was kept is used at once, nothing is searched or solved again", function()
    local W = world()
    local kept
    local r = rig(W, { save = function(f) kept = f end })
    r:start()
    run(W, r, 1500, true)
    r:stop("closed")
    local W2 = world()
    local r2 = rig(W2, { fit = kept })
    r2:start()
    local n = run(W2, r2, 400, true)
    T.truthy(W2.said("READY") ~= nil)
    T.truthy(n < 80)                                -- worn at tick 21, then a check and four nudges
    T.equal(W2.said("ARM|"), nil)
    T.equal(W2.said("SOLVED"), nil)
    local g = r2:gaps()
    T.truthy(g[1] < 0.02 and g[2] < 0.02)
    -- a fit given as a function is read when the tablet comes out
    local W3 = world()
    local r3 = rig(W3, { fit = function() return kept end })
    r3:start()
    T.truthy(run(W3, r3, 400, true) < 80)
end)

T.test("another body: the kept bones are not its own, the arms are searched again and the hands brought back", function()
    local W = world()
    local kept
    local r = rig(W, { save = function(f) kept = f end })
    r:start()
    run(W, r, 1500, true)
    r:stop("closed")
    -- shorter arms, and a skeleton that lists its bones elsewhere
    local W2 = world({ upper = 0.26, fore = 0.23, shift = 9 })
    local again
    local r2 = rig(W2, { fit = kept, save = function(f) again = f end })
    r2:start()
    run(W2, r2, 2400, true)
    T.truthy(W2.said("READY") ~= nil)
    T.truthy(W2.said("ARM|l|elbow=127") ~= nil)     -- its own bones, found again
    run(W2, r2, 150)                                -- the kept pose was close: steered there in a second or two
    local g = r2:gaps()
    T.truthy(g[1] < 0.02 and g[2] < 0.02)
    T.equal(again.idx.r.wr, 336)
end)

T.test("a kept pose that is far off (arms out): the arms are searched again, then solved from scratch", function()
    local W = world()
    local kept
    local r = rig(W, { save = function(f) kept = f end })
    r:start()
    run(W, r, 1500, true)
    r:stop("closed")
    kept.l, kept.r = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }
    local W2 = world()
    local r2 = rig(W2, { fit = kept })
    r2:start()
    run(W2, r2, 2400, true)
    T.truthy(W2.said("READY") ~= nil)
    T.truthy(W2.said("SOLVED") ~= nil)
    T.truthy(W2.said("ARM|l|elbow=118") ~= nil)     -- a fit that does not hold is not trusted for its bones either
    run(W2, r2, 40)
    local g = r2:gaps()
    T.truthy(g[1] < 0.02 and g[2] < 0.02)
end)

T.test("arms that do not answer: the rig gives up instead of guessing", function()
    local W = world({ deaf = true })
    local r = rig(W)
    r:start()
    run(W, r, 600, true)
    T.equal(r:active(), false)
    T.equal(r.failed, "arm not found")
end)

T.test("closing: the pose is cleared, what holds the tablet is kept, and it can start again", function()
    local W = world()
    local kept
    local r = rig(W, { save = function(f) kept = f end })
    r:start()
    run(W, r, 1500, true)
    kept = nil
    r:stop("closed")
    T.truthy(kept ~= nil)                           -- where the hands were is kept once more
    T.equal(r:active(), false)
    T.equal(W.cleared, 1)
    local posed = W.posed
    r:update(1 / 60)
    T.equal(W.posed, posed)
    r:stop("again")                                 -- twice does no harm
    T.equal(W.cleared, 1)
    -- and it can come out again
    W.log = {}
    T.equal(r:start(), true)
    run(W, r, 1500, true)
    T.truthy(r.state == "track")
end)

-- A hand as it lies on the tablet: along x, y, z of the tablet.
local function lies(W, base, k)
    local wx, wy, wz = W.port.bone(base + 2)
    local x, y, z = W.port.bone(base + 2 + k)
    local o, out = W.tab(0, 0, 0), {}
    for i, a in ipairs({ W.tab(1, 0, 0), W.tab(0, 1, 0), W.tab(0, 0, 1) }) do
        out[i] = (x - wx) * (a[1] - o[1]) + (y - wy) * (a[2] - o[2]) + (z - wz) * (a[3] - o[3])
    end
    return out
end

T.test("the hands: the palm against the back of the tablet, the fingers up and inwards, the index side outwards ; they stay so", function()
    for _, sway in ipairs({ 0, 0.03 }) do
        local W = world({ hands = 1, sway = sway })
        local r = rig(W)
        r:start()
        run(W, r, 1500, true)
        run(W, r, 500)
        T.equal(r.state, "track")
        T.truthy(W.said("HAND|l|on the tablet") ~= nil and W.said("HAND|r|on the tablet") ~= nil)
        for _, s in ipairs({ { 117, -1 }, { 325, 1 } }) do
            local m, i, l = lies(W, s[1], Tablet.MIDDLE), lies(W, s[1], Tablet.INDEX), lies(W, s[1], Tablet.LITTLE)
            T.truthy(m[1] * s[2] < -0.03 and m[2] > 0.07 and math.abs(m[3]) < 0.01, "fingers up and inwards, flat")
            T.truthy((i[1] - l[1]) * s[2] > 0.04, "the thumb's side is outside")
        end
        local g = r:gaps()
        T.truthy(g[1] < 0.02 and g[2] < 0.02)
        r:stop("closed")
        T.equal(next(W.quats), nil)
    end
end)

T.test("the hands: bones laid out otherwise, or none, and only the arms are moved", function()
    for _, size in ipairs({ 1.5, false }) do
        local W = world({ hands = size or nil })
        local r = rig(W)
        r:start()
        run(W, r, 1500, true)
        run(W, r, 200)
        T.equal(r.state, "track")
        T.truthy(W.said("HAND|l|not laid out") ~= nil and W.said("HAND|r|not laid out") ~= nil)
        T.equal(W.quats[119], nil)
        T.equal(W.quats[327], nil)
        local g = r:gaps()
        T.truthy(g[1] < 0.02 and g[2] < 0.02)
    end
end)

T.test("a steered pose is kept as four angles that say the same turn, also where three angles go blind", function()
    for _, p in ipairs({ { 20, -35, 60, 80 }, { -40, 89.99, 15, -70 }, { 100, -90, -30, 10 }, { 170, 5, -120, 0 } }) do
        local up = Tablet.turns(p)
        for _, more in ipairs({ { 0, 0, 0 }, { 12, -30, 7 } }) do
            local was = { more[1], more[2], more[3], p[4], q = up }
            local want, kept = Tablet.turns(was), Tablet.flat(was)
            T.equal(kept.q, nil)
            T.equal(kept[4], p[4])
            local got = Tablet.turns(kept)
            for _, v in ipairs({ { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } }) do T.truthy(dist(rot(want, v), rot(got, v)) < 0.005) end
        end
    end
end)

T.test("arms of other lengths, a body that sways by 5 cm: the wrists stay within a centimetre, nothing is measured again", function()
    for _, upper in ipairs({ 0.25, 0.27, 0.30, 0.33 }) do
        local W = world({ sway = 0.05, upper = upper, hands = 1 })
        local r = rig(W)
        r:start()
        run(W, r, 1500, true)
        local worst = 0
        for i = 1, 600 do
            r:update(1 / 60)
            if i % 12 == 0 then T.wait(1) end
            local g = r:gaps()
            if i > 90 then worst = math.max(worst, g[1], g[2]) end
        end
        T.equal(r.state, "track")
        T.truthy(worst < 0.01, "worst " .. worst .. " for " .. upper)
        T.equal(W.said("steered to"), nil)
    end
end)
