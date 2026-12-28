-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL pack under the real Luau: a project goes to the shared file as a few texts and comes back the same; nothing
-- VISE would refuse to read is ever written.
local T = require("vise_test")
local Pack = require("vcl_pack")
local Project = require("vcl_project")

local function same(a, b, where)
    where = where or "value"
    if type(a) ~= "table" or type(b) ~= "table" then
        if a ~= b then error(where .. ": " .. tostring(a) .. " is not " .. tostring(b)) end
        return
    end
    for k, v in pairs(a) do same(v, b[k], where .. "." .. tostring(k)) end
    for k in pairs(b) do if a[k] == nil then error(where .. "." .. tostring(k) .. " appeared") end end
end

local function plan(pieces, natives)
    local p = { format = "vcl-project", version = 2, property = { id = "remote.7", name = "Signature, bay; side" },
        frame = { x = -1112.75, y = -1523.57, z = 3.31, heading = 1.5708 },
        zones = { { kind = "interior", x = 0, y = 4.25, hx = 5.75, hy = 4.25, angle = 0, zmin = -1.1, zmax = 1.9 } },
        floors = { { name = "Level 1", z = -1, height = 2.78 } }, models = {}, items = {}, natives = {},
        walls = { { -5.75, 3.2, 1.4, 3.2, -1, "h", 1.6, 0.9, 4.1, 1.06 }, { 1.4, 0, 1.4, 8.5, -1, "i" } },
        finish = { walls = "white", floor = "travertine", ceiling = "white", light = "luxury" }, meta = { app = "VCL Studio" } }
    for i = 1, 60 do p.models[i] = "prop_model_" .. i .. "a" end
    for i = 1, pieces do p.items[i] = { (i - 1) % 60 + 1, i / 100 - 2, 3.07, -1 + (i % 3) * 0.75, (i * 7.5) % 360, i % 64 } end
    for i = 1, natives do p.natives[i] = { "3735928559", 1.25, -0.5, 0, 90 } end
    return p
end

T.test("a full home comes back the same, and is valid", function()
    local p = plan(400, 200)
    T.equal(Project.check(p), true)
    local small = Pack.close(p)
    T.equal(type(small.items), "string")
    T.truthy(Pack.nodes(small) < 40, "elements: " .. Pack.nodes(small))
    T.truthy(#small.items < Pack.TEXT and #small.models < Pack.TEXT and #small.natives < Pack.TEXT, "a text is too long")
    local back = Pack.open(small)
    T.equal(Project.check(back), true)
    same(p, back)
    T.equal(Pack.count(p), 400)
    T.equal(Pack.count(small), 400)
end)

T.test("the largest catalogue names still fit in one text", function()
    local p = plan(400, 0)
    p.models = {}
    for i = 1, 200 do p.models[i] = ("m"):rep(60) .. i end
    T.truthy(#Pack.close(p).models < Pack.TEXT, "models")
end)

T.test("empty lists, a project without walls, an older plain project and junk", function()
    local p = plan(0, 0)
    p.walls, p.natives, p.items, p.models = nil, nil, {}, {}
    local small = Pack.close(p)
    T.equal(Pack.count(small), 0)
    T.equal(Pack.open(small).walls, nil)           -- "says nothing about walls" must stay that way
    same(p, Pack.open(small))
    p.walls = {}
    T.equal(#Pack.open(Pack.close(p)).walls, 0)
    T.equal(Pack.open(p), p)                       -- not packed: as it is
    T.equal(Pack.open("junk"), "junk")
    T.equal(Pack.close({ x = 1 }).packed, nil)
    T.equal(Pack.close(small), small)
    T.equal(Project.check(Pack.open({ packed = 1, format = "vcl-project", version = 1, property = { id = "a" }, models = "a", items = "x,y" })), nil)
end)

T.test("the exchange holds many homes, and the game reads the waiting ones as ordinary projects", function()
    local box = { inbox = {}, outbox = {} }
    for i = 1, 12 do box.outbox["home." .. i] = plan(120, 40) end
    box.inbox["remote.7"] = plan(72, 0)
    local file = Pack.close_box(box)
    T.truthy(Pack.nodes(file) < Pack.NODES, "elements: " .. Pack.nodes(file))
    T.equal(type(box.inbox["remote.7"].items), "table")      -- the caller's own table is left alone
    local back = Pack.open_box(file)
    T.equal(#back.inbox["remote.7"].items, 72)
    T.equal(type(back.outbox["home.1"].items), "string")
end)

T.test("a value VISE would choke on is refused before it is written", function()
    local Ports = require("vcl_ports")
    local sets = 0
    Ports.kept = { get = function() return nil end, set = function() sets = sets + 1 return true end }
    local ex = Ports.exchange("vcl_studio")
    local junk = {}
    for i = 1, 1100 do junk[i] = i end
    T.equal(ex.write({ inbox = {}, outbox = {}, junk = junk }), false)
    T.equal(sets, 0)
    T.equal(ex.write({ inbox = {}, outbox = {} }), true)
    T.equal(sets, 1)
    Ports.prefs("vcl_interiors").set("junk", junk)
    T.equal(sets, 1)
    Ports.kept = nil
end)

T.test("identifiers and names come back letter for letter, never read as numbers", function()
    local p = { format = "vcl-project", version = 2, property = { id = "remote.7", name = "x" }, models = { "a" }, items = { { 1, 0, 0, 0, 0, 0 } },
        natives = { { "0x0123456789abcdef", 1.5, -2, 0, 90 }, { "0xffffffffffffffff", 0, 0, 0, 0 }, { "prop_chair_01a", 1, 2, 3, 4 } },
        floors = { { name = "007", z = 0, height = 2.8 }, { name = "1e3", z = 3, height = 2.8 }, { name = "0x10", z = 6, height = 2.8 } } }
    local back = Pack.open(Pack.close(p))
    for i, n in ipairs(p.natives) do same(n, back.natives[i], "native " .. i) end
    for i, f in ipairs(p.floors) do same(f, back.floors[i], "floor " .. i) end
end)
