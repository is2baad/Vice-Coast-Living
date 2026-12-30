-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Every home sold with its furniture stands whole: its room, partitions, doors, switches, blinds, a Private Lift and what VCL puts there now
-- and then, all counted by the code that makes them, and there is still room for things of the player. Nothing is hidden at the purchase.
local T = require("vise_test")
local Architect = require("vcl_architect")
local Blinds = require("vcl_blinds")
local Buildings = require("vcl_buildings")
local Doors = require("vcl_inner_doors")
local Entry = require("vcl_entry")
local Finish = require("vcl_finishes")
local Full = require("vcl_home_full")
local G = require("vcl_geometry")
local Lighting = require("vcl_lighting")
local L = require("vcl_listings")
local Methods = require("vcl_methods")
local Project = require("vcl_project")
local Remote = require("vcl_remote")
local Runtime = require("vcl_remote_runtime")
local Shell = require("vcl_shell")
local Switch = require("vcl_switch")
local Fake = require("vcl_fake_world")

local FREE = 15             -- pieces of his own, at least
local LIFT = 1              -- the door of a Private Lift he may buy (vcl_private_lift, Own.piece) ; none on open ground
local PASSING = 4           -- the tablet, the tool in his hand, the screen of the TV, and one more

local function measure(id)
    local l, name = L.get(id), "remote.1"
    local plan = assert(L.plan(id, name))
    vise.wait(0)
    local homes = {}
    local spot = l.site and assert(Methods.spot(Buildings.get(l.site), l.door)) or { x = 0, y = 0, z = 10, heading = 0 }
    local fin = Finish.clean(plan.finish)
    local h = assert(Remote.create(homes, spot, { w = l.w, d = l.d, finish = fin, sale = L.sale(l), place = not l.site and "site" or nil }))
    local frame, room = Remote.shell_frame(h), { w = h.w, d = h.d }
    local slots = {}
    for i = 1, 2 do slots[i] = { load = function() return 1, nil end, save = function() return true end } end
    local arch = Architect.new({ slots = slots, frames = function() return frame end, owned = function() return true end, room = function() return room end })
    arch:tick(1)
    if plan.walls and #plan.walls > 0 then assert(arch:set_walls(name, Project.walls(plan))) end
    vise.wait(0)
    local n = { panels = arch:count(name), items = #plan.items, doors = 0, small = 0 }
    T.equal(n.items, l.pieces, id .. ": the page says how many pieces it has")
    -- The doors inside, all of them shown.
    local w = Fake.new({})
    w.player = { x = frame.x, y = frame.y + 1, z = frame.z + 1 }
    local ids = { name }
    local D = Doors.new({ world = w.port, architect = arch, frames = function() return frame end, room = function() return room end, ids = function() return ids end,
        zones = function() return { { x = frame.x, y = frame.y, hx = 20, hy = 20, heading = 0, zmin = frame.z - 2, zmax = frame.z + 5 } } end, owned = function() return true end, reach = false })
    D:version(name)
    for _ = 1, 40 do
        D:tick(0.25)
        if #D.homes[name].todo == 0 then break end
        vise.wait(0)
    end
    T.equal(#D.homes[name].todo, 0)
    for _, r in ipairs(D.homes[name].doors) do n.doors = n.doors + 1 + #r.trim + (r.frame and 1 or 0) end
    vise.wait(0)
    -- The plates of the lights: every place where one may be ; the blinds of every window.
    local walls = arch:walls(name)
    local o = { w = h.w, d = h.d, walls = walls }
    local plates = 1
    for i, wall in ipairs(walls) do for k in ipairs(wall.openings) do
        for _, q in ipairs(Switch.beside(o, i, k, nil)) do if #q.spots + #q.far > 0 then plates = plates + 1 end end
    end end
    local blinds = 0
    for _, win in ipairs(Blinds.openings(fin.windows, h.w, h.d)) do
        local chain = Blinds.CHAINS[win.kind] or Blinds.CHAINS.g
        local most = #Blinds.sheets(win, Blinds.MODELS[chain[1]], h.place ~= nil)
        if win.dress ~= "r" then blinds = blinds + most end
    end
    n.small = math.min(plates, Switch.MOST) + blinds
    vise.wait(0)
    -- The room, with the hall behind its door, as vcl_remote_runtime lays it out.
    local things = {}
    for _, it in ipairs(L.pieces(L.packed(id, name))) do
        local kind = Lighting.kind(it.model)
        if kind then things[#things + 1] = { it.x, it.y, kind, math.deg(it.h) } end
    end
    n.room = 0
    for _, style in ipairs(h.place and { Runtime.SITE_DOOR } or { { model = Entry.LEAF, side = 1 }, { model = Entry.LEAF, side = -1 } }) do
        vise.wait(0)
        local list, at = Shell.plan(frame, h.w, h.d, { finish = fin, walls = walls, things = things, entry = style, outside = h.place and "travertine" or nil })
        T.equal(at.plain, nil, id .. ": its room is not made plainer")
        n.room = math.max(n.room, #list)
    end
    n.rest = (h.place and 0 or LIFT) + PASSING
    n.all = n.room + n.panels + n.doors + n.small + n.items + n.rest
    return n
end

local list = {}
for _, l in ipairs(L.list()) do list[#list + 1] = l.id end
for _, base in ipairs(L.KITS) do list[#list + 1] = "kit_" .. base end
for _, id in ipairs(list) do
    T.test(id .. ": stands whole, with room for " .. FREE .. " pieces of his own", function()
        vise.wait(0)
        local n = measure(id)
        local text = string.format("%s: %d objects (room %d, partitions %d, doors %d, switches and blinds %d, furniture %d, lift and passing things %d)", id, n.all, n.room, n.panels,
            n.doors, n.small, n.items, n.rest)
        if n.all + FREE > Full.MOST then error(text .. ", " .. n.all + FREE - Full.MOST .. " too many", 0) end
        vise.log("ROOM " .. text)
    end)
end
