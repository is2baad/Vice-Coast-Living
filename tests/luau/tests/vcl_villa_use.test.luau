-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The furniture that comes with a villa, for who sits, for the television and for the fridge (vcl_villa_use). Against a pretend villa
-- that stands ; the lists it gives to the real sources of vcl_living, vcl_tv and vcl_fridge.
local T = require("vise_test")
local Use = require("vcl_villa_use")
local Living, Tv, Fridge = require("vcl_living"), require("vcl_tv"), require("vcl_fridge")
local Plan = require("vcl_villa_plan")
local Catalog = require("vcl_furniture_catalog")

local FRAME = { x = 100, y = 200, z = 5, heading = 0.4 }
-- mine: his own furniture in that villa.
local function world(o)
    T.wait(1)
    o = o or {}
    local w = { id = o.id or "villa.1", mine = { { uid = 1, model = "prop_am_chair_modern_12a", x = 1, y = 2, z = 5, h = 0, flags = 0 } }, version = 3, placed = {} }
    local list = Plan.pieces(Plan.get(o.plan or "suburban"), FRAME)
    w.up = { id = "villa.1", floors = {} }
    for i, it in ipairs(list) do
        if it.storey then
            w.up.floors[it.storey] = w.up.floors[it.storey] or {}
            table.insert(w.up.floors[it.storey], it)
            if it.storey < 1 then it.e = "e" .. i end
        end
    end
    w.villa = { up = w.up }
    w.ents = { [1] = { state = "live", handle = "mine" } }
    w.catalog = Catalog.new(require("vcl_furniture_data"))
    w.app = { where = function() return w.id end, catalog = w.catalog,
        interiors = { version = function() return w.version end, list = function(_, _, keep) local out = {} for _, it in ipairs(w.mine) do if not keep or keep(it) then out[#out + 1] = it end end return out end,
            get = function(_, _, uid) return w.mine[uid] end, move = function() return true end },
        runtime = { active = { ["villa.1"] = { ents = w.ents }, home = { ents = w.ents } }, world = { place = function(e, ...) w.placed = { e, ... } end, solid = function(e, on) w.solid = { e, on } end } } }
    w.use = Use.app(w.app, function() return w.villa end)
    return w
end

T.test("the seats and the beds of a villa are offered after his own, on the storeys that stand", function()
    local w = world()
    local S = Living.source(w.use)
    local n, upstairs, class = 0, 0, {}
    for _, it in ipairs(w.up.floors[0]) do if it.kind == "item" and Living.classify(it.model) and Living.classify(it.model) ~= "lamp" and it.e then n = n + 1 end end
    for _, it in ipairs(w.up.floors[-1]) do if it.kind == "item" and Living.classify(it.model) and Living.classify(it.model) ~= "lamp" and it.e then n = n + 1 end end
    for _, it in ipairs(w.up.floors[1]) do if it.kind == "item" and Living.classify(it.model) and Living.classify(it.model) ~= "lamp" then upstairs = upstairs + 1 end end
    T.truthy(n >= 6)
    T.truthy(upstairs >= 2)
    local list = S.pieces()
    T.equal(#list, n + 1)
    T.equal(list[1].uid, 1)
    -- upstairs comes when it stands
    for _, it in ipairs(w.up.floors[1]) do it.e = it.e or "up" .. it.x .. it.y end
    for _ = 1, 7 do list = S.pieces() end
    T.equal(#list, n + upstairs + 1)
    for _, p in ipairs(list) do
        class[Living.classify(p.model)] = true
        T.truthy(p.x and p.y and p.z and p.h)
        T.truthy(S.def(p.model), "no size: " .. p.model)
        T.truthy(#Living.points(p.model, S.def(p.model)) > 0)
    end
    T.truthy(class.sofa and class.chair and class.bed)
    T.equal(class.lamp, nil)
end)

T.test("a chair of the villa is drawn back on its object, and put where it was", function()
    local w = world()
    local S = Living.source(w.use)
    local p
    for _, q in ipairs(S.pieces()) do if type(q.uid) == "string" and Living.classify(q.model) == "chair" then p = q break end end
    T.truthy(p)
    T.equal(S.piece(p.id, p.uid).x, p.x)
    p.prop.place(p.id, p.uid, p.x + 0.3, p.y, p.z, p.h)
    T.equal(w.placed[1]:sub(1, 1), "e")
    T.near(w.placed[2], p.x + 0.3)
    p.prop.solid(p.id, p.uid, false)
    T.equal(w.solid[2], false)
    T.truthy(#p.prop.boxes(p.id, p.uid) >= 1)               -- the table before it
    -- the plan itself did not move, and nothing of it can be moved or lit
    T.equal(S.piece(p.id, p.uid).x, p.x)
    T.equal(S.lamp(p, 2), nil)
end)

T.test("the television and the fridge of a villa are found", function()
    for _, plan in ipairs({ "suburban", "modern", "coastal" }) do
        if Plan.get(plan) then
            local w = world({ plan = plan })
            for _, l in pairs(w.up.floors) do for i, it in ipairs(l) do it.e = it.e or "x" .. i end end
            T.truthy(#Tv.source(w.use).pieces() >= 1, plan .. ": no television")
            T.truthy(#Fridge.source(w.use).pieces() >= 1, plan .. ": no fridge")
            T.truthy(Tv.source(w.use).pieces()[1].e)
        end
    end
end)

T.test("without a villa, in another home, or once it is gone: his own furniture, as before", function()
    local w = world()
    local S = Living.source(w.use)
    T.truthy(#S.pieces() > 1)
    local uid = S.pieces()[2].uid
    w.villa.up = nil
    T.equal(S.piece("villa.1", uid), nil)
    for _ = 1, 7 do S.pieces() end
    T.equal(#S.pieces(), 1)
    T.equal(#Tv.source(w.use).pieces(), 0)
    T.equal(w.use.interiors:version("villa.1"), 3)
    w.villa.up, w.id = w.up, "home"
    T.equal(#S.pieces(), 1)
    T.equal(w.use.interiors:version("home"), 3)
    w.id = nil
    T.equal(S.pieces(), nil)
    w.villa = nil
    w.id = "home"
    T.equal(#S.pieces(), 1)
end)

T.test("a villa built again gives its new pieces, not those that went", function()
    local w = world()
    local S = Tv.source(w.use)
    local a = S.pieces()[1]
    local again = world()
    for _, l in pairs(again.up.floors) do for _, it in ipairs(l) do if it.e then it.e = "new" .. it.e end end end
    w.villa.up = again.up
    local b = S.pieces()[1]
    T.truthy(b.e ~= a.e)
    T.equal(b.e:sub(1, 3), "new")
end)

T.test("everything one sits or lies on in a villa has its size, the one of the plans", function()
    local w, n = world(), 0
    local S = Living.source(w.use)
    for model, box in pairs(Plan.BOXES) do
        local class = Living.classify(model)
        if class and class ~= "lamp" then
            n = n + 1
            local def = S.def(model)
            T.truthy(def, "no size: " .. model)
            T.truthy(#Living.points(model, def) > 0, "nowhere to sit: " .. model)
        end
        if Use.SIZES[model] then for i = 1, 3 do T.near(Use.SIZES[model].bb_min[i], box.lo[i]) T.near(Use.SIZES[model].bb_max[i], box.hi[i]) end end
    end
    T.truthy(n >= 10)
end)
