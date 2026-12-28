-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The doors of the partitions travel with a project, both ways, and a bad one never costs the wall.
local T = require("vise_test")
local Project = require("vcl_project")
local F = { x = 0, y = 0, z = 0, heading = 0 }
local function wall() return { x1 = -5, y1 = 4, x2 = 5, y2 = 4, z = 0, style = "h", openings = {
    { at = 2, width = 1.2, door = { model = "oak", hinge = "right", swing = "both", open = true } }, { at = 6, width = 1.2 } } } end
local function build(walls) return Project.build({ id = "h", name = "H", frame = F, zones = {}, items = {}, walls = walls }) end

T.test("a door goes out and comes back as it was", function()
    local p = build({ wall() })
    T.equal(#p.doors, 1) T.equal(table.concat(p.doors[1], ","), "1,1,oak,right,both,1")
    T.truthy(Project.check(p))
    local w = Project.walls(p)
    T.equal(w[1].openings[1].door.model, "oak") T.equal(w[1].openings[1].door.hinge, "right")
    T.equal(w[1].openings[1].door.swing, "both") T.equal(w[1].openings[1].door.open, true)
    T.equal(w[1].openings[2].door, nil)
end)
T.test("no door, no field: an older Studio reads what it always read", function()
    local w = wall() w.openings[1].door = nil
    T.equal(build({ w }).doors, nil)
end)
T.test("doors that make no sense are left out, the walls stay", function()
    local p = build({ wall() })
    p.doors = { { 1, 9, "oak", "left", "in", 0 }, { 7, 1, "oak", "left", "in", 0 }, { 1, 2, "submarine", "left", "in", 0 }, "x", { "a" } }
    T.truthy(Project.check(p))
    local w = Project.walls(p)
    T.equal(#w, 1) T.equal(w[1].openings[2].door, nil)
    p.doors = "x" T.equal(Project.check(p), nil)
end)
