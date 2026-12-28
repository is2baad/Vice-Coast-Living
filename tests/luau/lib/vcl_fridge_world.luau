-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- A made-up game for the tests of the fridge: a character, poses and props it takes or not, a door that turns or not, and calls
-- that fail when asked to.
local T = require("vise_test")
local Fridge = require("vcl_fridge")
local HOT = "prop_am_fridge_nb15b_hot1b_01a"

-- opts: model ; takes(name) -> the game plays this way ; no_prop ; joint (the bone of a hinge) ; no_door_clip ; slow (a pose ends late)
-- made: with the clips made for that very model (off in the mod: they fail in game) ; into: poses that carry him into the fridge ;
-- stuck: he cannot be moved ; ray: what stands in the room.
local ticks = 0
local function world(opts)
    opts = opts or {}
    Fridge.MADE = opts.made == true
    local w = { x = 0, y = -1.9, z = 11, h = 0, who = "jason", hp = 100, well = true, t = 0, home = "a", broken = {}, lines = {}, started = {},
        props = {}, doors = {}, sounds = {}, lights = 0, ratio = 0, pick = nil }
    w.pieces = { { id = "a", uid = 1, model = opts.model or HOT, x = 0, y = 0, z = 10, h = 0, e = "fridge1" } }
    local P = {}
    w.port = P
    local function call(name) if w.broken[name] or w.broken.all then error("the game refused " .. name) end end
    function P.where() call("where") if w.nobody then return nil end return w.x, w.y, w.z, w.h, w.who end
    function P.turn(h) call("turn") w.h = h end
    function P.stand(x, y, z, h) call("stand") if opts.stuck then return end w.x, w.y, w.h = x, y, h end
    function P.shift(x, y) call("shift") if opts.stuck then return end w.x, w.y = x, y end
    function P.well() call("well") return w.well end
    function P.health() call("health") return w.hp end
    function P.heal(part) call("heal") local was = w.hp w.hp = math.min(200, w.hp + 200 * part) w.healed = (w.healed or 0) + 1 return was, w.hp end
    function P.pressed() call("pressed") return w.e == true end
    function P.next() return w.g == true end
    function P.cancel() return w.back == true end
    function P.moving() return w.walk == true end
    function P.fits(way) call("fits") return not way.jason and not way.lucia or way.jason == true and w.who == "jason" or way.lucia == true and w.who == "lucia" end
    function P.ready(way) call("ready") return not opts.never_loads end
    function P.start(way, clip)
        table.insert(w.started, way.name .. "/" .. tostring(clip))
        if not opts.takes or opts.takes(way.name) then w.pose = clip or way.name end
        call("start")
        return true
    end
    function P.playing() call("playing") return w.pose ~= nil end
    function P.stop(hard) call("stop") if hard or not opts.slow then w.pose = nil end return true end
    function P.tool(m) call("tool") table.insert(w.props, m) if opts.no_prop then return false end w.comes = w.t + 0.2 w.model = m return true end
    function P.grip() call("grip") if w.comes and w.t >= w.comes then w.hand = w.model return true end return nil end
    function P.drop() call("drop") w.hand, w.comes = nil, nil return true end
    function P.sweep() end
    function P.ray(...) if opts.ray then return opts.ray(...) end if w.wall then return 0, 0, 0 end return nil end
    function P.light() call("light") w.lights += 1 end
    function P.sound(name) call("sound") table.insert(w.sounds, name) end
    function P.door_play(e, dict, clip) call("door_play") table.insert(w.doors, clip) if not opts.no_door_clip then w.door = clip end return true end
    function P.door_playing() call("door_playing") return w.door ~= nil end
    function P.door_joint() call("door_joint") return opts.joint end
    function P.door_turn(e, j, r) call("door_turn") w.ratio, w.widest = r, math.max(w.widest or 0, r) return true end
    function P.door_ratio() return w.ratio end
    function P.door_shut() call("door_shut") w.door, w.ratio = nil, 0 w.shuts = (w.shuts or 0) + 1 return true end
    w.fridge = Fridge.new({ port = P, log = function(s) table.insert(w.lines, s) end, home = function() return w.home end,
        pieces = function() local out = {} for _, p in ipairs(w.pieces) do table.insert(out, table.clone(p)) end return out end,
        busy = function() return w.busy == true end, taken = function() return w.taken == true end, rival = function() return w.rival end,
        broken = function() return w.out_of_order == true end, hint = function(a, b, x, y, z) w.hint, w.more, w.at = a, b, { x, y, z } end })
    function w.run(seconds, each)
        for i = 1, math.max(1, math.floor(seconds / 0.05 + 0.5)) do
            ticks += 1
            if ticks % 40 == 0 then T.wait(1) end
            w.t += 0.05
            if w.pose and opts.into and opts.into[w.pose] then w.y += 0.1 end
            w.fridge:step(0.05)
            if w.fridge.job and w.fridge.job.stage ~= "walk" then w.nearest = math.min(w.nearest or 9, -w.y - Fridge.shape(w.pieces[1] and w.pieces[1].model or HOT).front) end
            if each then each() end
            w.e, w.g, w.back = false, false, false
        end
    end
    function w.press() w.run(0.3) w.e = true w.run(0.05) end
    function w.until_(test, limit)
        for _ = 1, (limit or 40) * 20 do if test() then return true end w.run(0.05) end
        return test()
    end
    function w.stage() return w.fridge.job and w.fridge.job.stage end
    function w.has(text) for _, s in ipairs(w.lines) do if s:find(text, 1, true) then return true end end return false end
    function w.free(why)
        T.equal(w.fridge:active(), false, why)
        T.equal(w.pose, nil, why) T.equal(w.hand, nil, why) T.equal(w.door, nil, why) T.equal(w.ratio, 0, why)
    end
    return w
end

return world
