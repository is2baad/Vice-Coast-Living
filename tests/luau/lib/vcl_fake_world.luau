-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- A fake game world for the VCL Interiors tests: objects asked for arrive a moment later, at the very spot
-- asked for, and no handle is ever returned by the request (as VISE::_CREATE_OBJECT behaves in the game).
local Fake = {}

function Fake.new(opts)
    opts = opts or {}
    local w = {
        now = 0, delay = opts.delay or 0.2, next = 1, objects = {}, queue = {}, player = { x = 0, y = 0, z = 0 },
        invalid = {}, refuse = false, requests = 0, deletes = 0, places = 0, never = {}, floor = opts.floor,
        aim = nil, yaw = 0, pitch = 0, blocked = 0, delays = {}, shoved = {},
    }
    local port = {}
    function port.player() return w.player.x, w.player.y, w.player.z end
    function port.valid(model) return not w.invalid[model] end
    function port.request(model, x, y, z)
        if w.refuse then return false end
        w.requests = w.requests + 1
        if not w.never[model] then
            w.queue[#w.queue + 1] = { at = w.now + (w.delays[model] or w.delay), model = model, x = x, y = y, z = z }
        end
        return true
    end
    function port.find(model, x, y, z, radius)
        local best, bd = nil, radius
        for h, o in pairs(w.objects) do
            if o.model == model then
                local d = math.sqrt((o.x - x) ^ 2 + (o.y - y) ^ 2 + (o.z - z) ^ 2)
                if d <= bd then best, bd = h, d end
            end
        end
        return best
    end
    -- Every object of this model within the radius, in no particular order.
    function port.same(model, x, y, z, radius)
        local out = {}
        for h, o in pairs(w.objects) do
            if o.model == model and math.sqrt((o.x - x) ^ 2 + (o.y - y) ^ 2 + (o.z - z) ^ 2) <= radius then out[#out + 1] = h end
        end
        return out
    end
    function port.where(h)
        local o = w.objects[h]
        if not o then return nil end
        return o.x, o.y, o.z
    end
    function port.place(h, x, y, z, heading)
        local o = assert(w.objects[h], "place on a missing object")
        o.x, o.y, o.z, o.h = x, y, z, heading
        w.places = w.places + 1
    end
    function port.freeze(h, on) w.objects[h].frozen = on end
    function port.solid(h, on) w.objects[h].solid = on end
    function port.alpha(h, a) w.objects[h].alpha = a end
    function port.exists(h) return w.objects[h] ~= nil end
    function port.delete(h)
        assert(w.objects[h], "delete of a missing object")
        w.objects[h] = nil
        w.deletes = w.deletes + 1
    end
    -- for the editor
    -- The view on screen. While edit mode locks it (w.locked), it stands still and w.pitch / w.yaw are only the
    -- game's own camera, which the mouse keeps turning.
    function port.camera()
        local L = w.locked
        if L then return L.x, L.y, L.z, L.pitch, L.yaw end
        return w.player.x, w.player.y, w.player.z + 1.6, w.pitch, w.yaw
    end
    function port.look() return w.pitch, w.yaw end
    function port.screen() return 16 / 9, math.rad(50) end
    function port.view_lock()
        if w.no_lock then return false end
        local x, y, z, pitch, yaw = port.camera()
        w.locked = { x = x, y = y, z = z, pitch = pitch, yaw = yaw }
        return true
    end
    function port.view_set(pitch, yaw) if w.locked then w.locked.pitch, w.locked.yaw = pitch, yaw end end
    function port.view_hold() w.held = (w.held or 0) + 1 end
    function port.view_unlock() w.locked = nil end
    function port.view_move(x, y, z)
        if not w.locked or w.no_move then return false end
        w.locked.x, w.locked.y, w.locked.z = x, y, z
        w.moves = (w.moves or 0) + 1
        return true
    end
    function port.player_hold(on)
        w.frozen = on == true
        return true
    end
    function port.recenter()
        w.recentered = (w.recentered or 0) + 1
        if not w.no_recenter then w.pitch = 0 end
        return true
    end
    function port.ray(ax, ay, az, bx, by, bz)
        if w.aim then return w.aim.x, w.aim.y, w.aim.z, w.aim.nz or 1 end
        if w.floor == nil then return nil end
        if (az - w.floor) * (bz - w.floor) > 0 then return nil end
        local t = (az - w.floor) / (az - bz)
        return ax + (bx - ax) * t, ay + (by - ay) * t, w.floor, 1
    end
    function port.block() w.blocked = w.blocked + 1 end
    w.port = port

    function w.advance(dt)
        w.now = w.now + dt
        for i = #w.queue, 1, -1 do
            local q = w.queue[i]
            if q.at <= w.now then
                local h = "obj" .. w.next
                w.next = w.next + 1
                -- w.shoved[model] = { dx, dy, dz }: the first object of this model arrives pushed off its spot
                local sh = w.shoved[q.model]
                w.shoved[q.model] = nil
                w.objects[h] = { model = q.model, x = q.x + (sh and sh[1] or 0), y = q.y + (sh and sh[2] or 0),
                    z = q.z + (sh and sh[3] or 0), h = 0, solid = true }
                table.remove(w.queue, i)
            end
        end
    end
    function w.count(model)
        local n = 0
        for _, o in pairs(w.objects) do
            if model == nil or o.model == model then n = n + 1 end
        end
        return n
    end
    function w.at(model, x, y, z, tol)
        for h, o in pairs(w.objects) do
            if o.model == model and math.abs(o.x - x) <= (tol or 0.02) and math.abs(o.y - y) <= (tol or 0.02)
                and math.abs(o.z - z) <= (tol or 0.02) then
                return o, h
            end
        end
        return nil
    end
    return w
end

return Fake
