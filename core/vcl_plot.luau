-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL Plot: is there room for a home right here, on open ground?
-- The game itself is asked, with rays: from above on a grid one metre wide, for the ground and what stands on it ;
-- across the room at three heights, for what the grid misses ; and upwards, for a roof. Nothing is moved or removed:
-- a place that is not free is refused, with what is in the way and where.
--
-- ray(ax, ay, az, bx, by, bz) -> x, y, z of the first thing hit, or nil (vcl_ports, Ports.props().ray).
local Shell = require("vcl_shell")

local Plot = {}
Plot.STEP = 1.0           -- metres between two looks at the ground
Plot.SLOPE = 0.15         -- metres of difference in the ground a home may cover (a sill of 0.2 m was walked in game)
Plot.THING = 0.35         -- higher than this above the ground under his feet, it is a thing, not the ground
Plot.ABOVE = 3.9          -- metres above the ground that must be free: the room and its roof
Plot.SIDE = 0.5           -- free ground kept around the room
Plot.LANDING = 1.8        -- free ground kept before its door

local max, min, sin, cos, abs, sqrt, ceil = math.max, math.min, math.sin, math.cos, math.abs, math.sqrt, math.ceil

-- "3 m ahead, 2 m to the left" of someone at the spot.
function Plot.where(ahead, side)
    local out = {}
    if abs(ahead) >= 0.5 then out[1] = string.format("%.0f m %s", abs(ahead), ahead > 0 and "ahead" or "behind you") end
    if abs(side) >= 0.5 then out[#out + 1] = string.format("%.0f m to the %s", abs(side), side > 0 and "right" or "left") end
    return #out > 0 and table.concat(out, ", ") or "right where you stand"
end

-- spot = { x, y, z, heading }: where he stands, the game's own height for a person. ahead: metres from him to the door.
-- others: frames already taken, { { x, y, z, heading, w, d }, ... } (x, y the middle of a front wall).
-- Returns { x, y, z, heading, low, high } to give to Remote.create; or nil, a code and where: "no_ground", "edge",
-- "thing", "steep", "roof", "home".
function Plot.check(ray, spot, w, d, ahead, others)
    local h = spot.heading
    local fx, fy, rx, ry = -sin(h), cos(h), cos(h), sin(h)
    local function at(a, s) return spot.x + fx * a + rx * s, spot.y + fy * a + ry * s end
    local _, _, ground = ray(spot.x, spot.y, spot.z, spot.x, spot.y, spot.z - 3)
    if not ground then return nil, "no_ground", Plot.where(0, 0) end
    for _, o in ipairs(others or {}) do
        local ox, oy = o.x - sin(o.heading) * o.d / 2, o.y + cos(o.heading) * o.d / 2
        local mx, my = at(ahead + d / 2, 0)
        local reach = (sqrt(w * w + d * d) + sqrt(o.w * o.w + o.d * o.d)) / 2 + 1
        if abs(o.z - ground) < 6 and sqrt((ox - mx) ^ 2 + (oy - my) ^ 2) < reach then return nil, "home", Plot.where(ahead + d / 2, 0) end
    end
    local near, far, half = ahead - Plot.LANDING, ahead + d + Plot.SIDE, w / 2 + Plot.SIDE
    local rows, cols = ceil((far - near) / Plot.STEP), ceil(2 * half / Plot.STEP)
    local low, high = ground, ground
    local worst, code, place = math.huge, nil, nil
    local function bad(what, a, s)
        local far_off = sqrt(a * a + s * s)
        if far_off < worst then worst, code, place = far_off, what, Plot.where(a, s) end
    end
    for i = 0, rows do
        local a = near + (far - near) * i / rows
        for k = 0, cols do
            local s = -half + 2 * half * k / cols
            -- Nobody is asked what he is: the ray passes through the player, not through anyone else.
            local x, y = at(a, s)
            local _, _, z = ray(x, y, ground + Plot.ABOVE, x, y, ground - 1.5)
            if not z then bad("edge", a, s)
            elseif z - ground > Plot.THING then bad("thing", a, s)
            elseif ground - z > 1 then bad("edge", a, s)
            else low, high = min(low, z), max(high, z) end
        end
    end
    for _, up in ipairs({ 0.5, 1.3, 2.7 }) do
        local z = ground + up
        for k = 0, cols do
            local s = -half + 2 * half * k / cols
            local ax, ay = at(near, s)
            local bx, by = at(far, s)
            local hx, hy = ray(ax, ay, z, bx, by, z)
            if hx then bad("thing", (hx - spot.x) * fx + (hy - spot.y) * fy, s) end
        end
        for i = 0, rows do
            local a = near + (far - near) * i / rows
            local ax, ay = at(a, -half)
            local bx, by = at(a, half)
            local hx, hy = ray(ax, ay, z, bx, by, z)
            if hx then bad("thing", a, (hx - spot.x) * rx + (hy - spot.y) * ry) end
        end
    end
    -- A roof: from the head of a person up, at the corners and the middle.
    for _, c in ipairs({ { near, 0 }, { ahead, -w / 2 }, { ahead, w / 2 }, { far, -w / 2 }, { far, w / 2 }, { ahead + d / 2, 0 } }) do
        local x, y = at(c[1], c[2])
        if ray(x, y, ground + 1.9, x, y, ground + 9) then bad("roof", c[1], c[2]) end
    end
    if code then return nil, code, place end
    if high - low > Plot.SLOPE then return nil, "steep", string.format("%.0f cm", (high - low) * 100) end
    return { x = spot.x, y = spot.y, z = high + Shell.STAND, heading = h, low = low, high = high }
end

function Plot.say(code, place)
    if code == "thing" then return "Something is in the way, " .. place .. ". Move, turn, or choose a smaller room." end
    if code == "edge" then return "The ground stops " .. place .. ". Move, turn, or choose a smaller room." end
    if code == "steep" then return "The ground is not flat enough here (" .. place .. " of difference)." end
    if code == "roof" then return "There is something overhead, " .. place .. ". A home here needs open sky." end
    if code == "home" then return "Another of your homes already stands there." end
    return "The ground cannot be read here."
end

return Plot
