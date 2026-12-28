-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Pure maths of VCL Interiors.
local T = require("vise_test")
local G = require("vcl_geometry")

T.test("angles are brought back into one turn", function()
    T.near(G.norm(-math.pi / 2), 3 * math.pi / 2, 1e-9)
    T.near(G.norm(5 * math.pi), math.pi, 1e-9)
    T.near(G.delta(0.1, G.TAU - 0.1), 0.2, 1e-9)
    T.near(G.delta(G.TAU - 0.1, 0.1), -0.2, 1e-9)
end)

T.test("snap rounds to the step and leaves the value alone without one", function()
    T.near(G.snap(1.234, 0.05), 1.25, 1e-9)
    T.near(G.snap(-0.26, 0.5), -0.5, 1e-9)
    T.equal(G.snap(1.234, 0), 1.234)
end)

T.test("world -> local -> world gives the point back, whatever the frame heading", function()
    for _, heading in ipairs({ 0, 0.7, math.pi, 4.9 }) do
        local frame = { x = -861.1, y = -1559.61, z = 117.5, heading = heading }
        local lx, ly, lz, lh = G.to_local(frame, -858.3, -1562.9, 118.25, 1.2)
        local x, y, z, h = G.to_world(frame, lx, ly, lz, lh)
        T.near(x, -858.3, 1e-9) T.near(y, -1562.9, 1e-9) T.near(z, 118.25, 1e-9) T.near(h, 1.2, 1e-9)
    end
end)

T.test("a turned frame turns its furniture with it", function()
    local lx, ly = 2, 0
    local x, y = G.to_world({ x = 10, y = 10, z = 0, heading = math.pi / 2 }, lx, ly, 0, 0)
    T.near(x, 10, 1e-9) T.near(y, 12, 1e-9)
end)

T.test("the camera looks along +Y at yaw 0 and turns counter-clockwise", function()
    local x, y, z = G.forward(0, 0)
    T.near(x, 0, 1e-9) T.near(y, 1, 1e-9) T.near(z, 0, 1e-9)
    x, y = G.forward(0, math.pi / 2)
    T.near(x, -1, 1e-9) T.near(y, 0, 1e-9)
    local _, _, up = G.forward(-math.pi / 4, 0)
    T.truthy(up < 0)
end)

T.test("two stacked apartments are told apart by height, not by XY", function()
    local low = { x = 0, y = 0, hx = 5, hy = 4, zmin = 10, zmax = 13 }
    local high = { x = 0, y = 0, hx = 5, hy = 4, zmin = 13.4, zmax = 16.4 }
    T.truthy(G.inside(low, 1, 1, 11))
    T.truthy(not G.inside(high, 1, 1, 11))
    T.truthy(G.inside(high, 1, 1, 14))
    T.truthy(not G.inside(low, 1, 1, 14))
    T.truthy(not G.inside(low, 6, 1, 11))
    T.near(G.zone_distance(low, 8, 0, 11), 3, 1e-9)
    T.equal(G.zone_distance(low, 0, 0, 11), 0)
end)

T.test("a turned zone is tested in its own axes", function()
    local zone = { x = 0, y = 0, hx = 10, hy = 1, heading = math.pi / 4, zmin = 0, zmax = 3 }
    T.truthy(G.inside(zone, 5, 5, 1))
    T.truthy(not G.inside(zone, 5, -5, 1))
end)

T.test("overlap: touching is fine, crossing is seen, different heights never cross", function()
    local bbmin, bbmax = { -1, -0.5, 0 }, { 1, 0.5, 0.8 }
    local a = G.footprint(bbmin, bbmax, 0, 0, 0, 0)
    T.truthy(G.overlap(a, G.footprint(bbmin, bbmax, 1.5, 0, 0, 0)))
    T.truthy(not G.overlap(a, G.footprint(bbmin, bbmax, 2, 0, 0, 0)))
    T.truthy(not G.overlap(a, G.footprint(bbmin, bbmax, 0, 0, 0.8, 0)))
    -- turned a quarter, the same piece no longer reaches
    T.truthy(not G.overlap(a, G.footprint(bbmin, bbmax, 1.6, 0, 0, math.pi / 2)))
    T.truthy(G.overlap(a, G.footprint(bbmin, bbmax, 1.4, 0, 0, math.pi / 2)))
end)

T.test("a footprint follows an off-centre model origin", function()
    local f = G.footprint({ 0, 0, 0 }, { 2, 1, 1 }, 10, 10, 5, math.pi / 2)
    T.near(f.x, 9.5, 1e-9) T.near(f.y, 11, 1e-9) T.near(f.zmin, 5, 1e-9) T.near(f.zmax, 6, 1e-9)
end)

T.test("contains: a piece half out of the room is not inside it", function()
    local room = { x = 0, y = 0, hx = 3, hy = 3, zmin = 0, zmax = 3 }
    local bbmin, bbmax = { -1, -0.5, 0 }, { 1, 0.5, 0.8 }
    T.truthy(G.contains(room, G.footprint(bbmin, bbmax, 0, 0, 0, 0)))
    T.truthy(not G.contains(room, G.footprint(bbmin, bbmax, 2.5, 0, 0, 0)))
    T.truthy(not G.contains(room, G.footprint(bbmin, bbmax, 0, 0, 4, 0)))
end)

T.test("a ray reaches a floor below and never one behind", function()
    local x, y, z = G.ray_plane(0, 0, 2, 0, 1, -1, 0)
    T.near(x, 0, 1e-9) T.near(y, 2, 1e-9) T.near(z, 0, 1e-9)
    T.equal(G.ray_plane(0, 0, 2, 0, 1, 1, 0), nil)
    T.equal(G.ray_plane(0, 0, 2, 0, 1, 0, 0), nil)
    T.equal(G.ray_plane(0, 0, 2, 0, 1, -0.01, 0, 20), nil)
end)
