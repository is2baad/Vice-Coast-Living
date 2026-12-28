-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- A made-up home for the tests of the light switches and the blinds: one player, objects that come late, clips the game
-- takes or not, a hand that goes out and back, calls that fail when asked to.
local Fake = require("vcl_fake_world")
local G = require("vcl_geometry")
local Claims = require("vcl_claims")
local W = {}

-- opts: clips (name -> true, false: the game has none, "mute": taken and never played, "walks": it carries him off, "sinks": down, "kneels": his feet stay
-- and his pelvis goes down, "low": no hand goes out)
function W.new(opts)
    opts = opts or {}
    local w = { t = 0, x = 0, y = 2, z = 1, h = 0, hp = 200, well = true, lines = {}, clicks = 0, started = {}, stops = {}, saved = {}, broken = {}, shown = {},
        frame = { x = 0, y = 0, z = 0, heading = 0 }, claims = Claims.new(), here = "a", fake = Fake.new({ delay = 0.1 }) }
    if opts.frame then w.frame = opts.frame end
    local P = { objects = w.fake.port }
    w.port = P
    function P.objects.show(e, on) w.shown[e] = on end
    -- The game stands a new object on its lowest point: foot[model] is how far that is under its origin.
    local ask = P.objects.request
    function P.objects.request(model, x, y, z) return ask(model, x, y, z + ((opts.foot or {})[model] or 0)) end
    -- The game's search measures to the shape, not to the origin: floats[model] = { lowest, highest } above the origin.
    local found, some = P.objects.find, P.objects.same
    local function far(model, o, x, y, z)
        local f = opts.floats[model]
        return math.sqrt((o.x - x) ^ 2 + (o.y - y) ^ 2 + (math.max(o.z + f[1], math.min(o.z + f[2], z)) - z) ^ 2)
    end
    function P.objects.find(model, x, y, z, r)
        if not (opts.floats and opts.floats[model]) then return found(model, x, y, z, r) end
        local best, bd = nil, r
        for h, o in pairs(w.fake.objects) do
            if o.model == model and far(model, o, x, y, z) <= bd then best, bd = h, far(model, o, x, y, z) end
        end
        return best
    end
    function P.objects.same(model, x, y, z, r)
        if not (opts.floats and opts.floats[model]) then return some(model, x, y, z, r) end
        w.lists = (w.lists or 0) + 1
        local out = {}
        for h, o in pairs(w.fake.objects) do
            local d = math.sqrt((o.x - x) ^ 2 + (o.y - y) ^ 2 + (o.z - z) ^ 2)
            if o.model == model and far(model, o, x, y, z) <= r and d <= r then out[#out + 1] = h end
        end
        return out
    end
    local function call(name) if w.broken[name] or w.broken.all then error("the game refused " .. name) end end
    function P.where() call("where") if w.nobody then return nil end return w.x, w.y, w.z, w.h, "jason" end
    function P.well() call("well") return w.well end
    function P.health() return w.hp end
    function P.moving() return w.walk == true end
    function P.ready(way)
        call("ready")
        local c = (opts.clips or {})[way.name]
        if c == false then return nil end
        return true
    end
    function P.start(way, clip)
        call("start")
        table.insert(w.started, way.name)
        local c = (opts.clips or {})[way.name]
        if c ~= "mute" then w.pose = { name = way.name, t = 0, len = way.len, peak = way.len > 4 and way.touch or 0.4 * way.len, walks = c == "walks", sinks = c == "sinks",
            kneels = c == "kneels", low = c == "low" } end
        return true
    end
    function P.playing() call("playing") return w.pose ~= nil end
    function P.stop(hard) table.insert(w.stops, hard and "hard" or "soft") call("stop") w.pose = nil return true end
    function P.stand(x, y, z, h) call("stand") w.x, w.y, w.z, w.h = x, y, z, h end
    -- The hand goes out and back; in the long clips (a lever) that is over early and the rest waits.
    function P.hand()
        if opts.no_hand or not w.pose then return nil end
        local out, right = 0.2 + 0.3 * math.max(0, 1 - math.abs(w.pose.t / w.pose.peak - 1) / 0.75), 0.22
        if w.pose.low then out = 0.09 end
        return w.x - math.sin(w.h) * out + math.cos(w.h) * right, w.y + math.cos(w.h) * out + math.sin(w.h) * right, w.z + 0.2
    end
    -- His pelvis: Lucia stands with it 0.78 m above the floor, Jason higher. A gesture of the hand lowers it by 0.05 m (measured in game).
    function P.pelvis()
        if opts.no_pelvis then return nil end
        return w.z - 1 + (w.lucia and 0.78 or 0.95) - (w.pose and (w.pose.kneels and 0.46 or 0.05) or 0)
    end
    function P.ray(...) if w.wall then return w.wall(...) end return nil end
    function P.click() call("click") w.clicks += 1 end
    function P.pressed() return w.e == true end
    function P.next() return w.g == true end
    -- what every module of the wall is given
    function w.common()
        return { port = P, claims = w.claims, log = function(s) table.insert(w.lines, s) end, here = function() return w.here end,
            load = function(id) return w.saved[id] end,
            save = function(id, text) if w.save_busy then return false end w.saved[id] = text return true end,
            busy = function() return w.busy == true end, taken = function() return w.taken == true end, rival = function() return w.rival end,
            hint = function(a, b, x, y, z) w.hint, w.more, w.at = a, b, x and { x, y, z } or nil end }
    end
    function w.run(seconds)
        for _ = 1, math.max(1, math.floor(seconds / 0.05 + 0.5)) do
            w.t += 0.05
            w.fake.player = { x = w.x, y = w.y, z = w.z }
            w.fake.advance(0.05)
            if w.pose then
                w.pose.t += 0.05
                if w.pose.walks then w.y += 0.2 end
                if w.pose.sinks then w.z -= 0.1 end
                if w.pose.t >= w.pose.len then w.pose = nil end
            end
            w.m:step(0.05)
            w.e, w.g = false, false
            w.ticks = (w.ticks or 0) + 1
            if w.ticks % 20 == 0 then require("vise_test").wait(1) end
        end
    end
    function w.press(k) w[k or "e"] = true w.run(0.05) end
    function w.said(text) local n = 0 for _, l in ipairs(w.lines) do if string.find(l, text, 1, true) then n += 1 end end return n end
    function w.count(model) local n = 0 for _, o in pairs(w.fake.objects) do if not model or o.model == model then n += 1 end end return n end
    -- Puts him before a point of the home, looking at another.
    function w.go(x, y, tx, ty)
        w.x, w.y, w.z = G.to_world(w.frame, x, y, 1, 0)
        local ax, ay = G.to_world(w.frame, tx, ty, 0, 0)
        w.h = math.atan2(-(ax - w.x), ay - w.y)
    end
    return w
end

return W
