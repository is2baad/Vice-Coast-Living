-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL villa use: the furniture that comes with a villa of his is used like his own: sat on, lain on, its television, its fridge.
-- vcl_living, vcl_tv and vcl_fridge ask the furnishing (vcl_interiors_app) what stands in a home. Use.app answers in its place: his own
-- furniture, as before, and after it the pieces of the plan of the villa that stands. Only read ; nothing of it is saved, and a piece of the
-- plan is never his: it can't be moved, sold or lit from here. The lamps of a villa have their own hours (vcl_villa).
-- app: what vcl_interiors_app returns ; villa() -> the runtime of the villas (vcl_villa), or nil.
-- Common subset of Luau and Lua 5.1. Tested outside the game.

local Living = require("vcl_living")
local Memory = require("vcl_memory")
local Use = {}
-- What tells a seat, a television, a fridge: three pages of code. They are asked for ahead, one a tick, and the furniture is told once they are
-- there: all of them compiled in the tick where a villa comes near would stop the picture.
Use.CODE = { "vcl_living_near", "vcl_tv_near", "vcl_fixtures", "vcl_fridge_near" }
-- What a villa has to sit on that is not in the furniture catalogue: its size (as in vcl_villa_plan_data).
Use.SIZES = {
    prop_am_bench_garden_01a = { bb_min = { -0.738, -0.225, 0 }, bb_max = { 0.738, 0.377, 0.45 } },
    prop_am_excon_sofa_swing_01a = { bb_min = { -1.11, -0.98, -0.01 }, bb_max = { 1.12, 0, 1.01 } },
}

function Use.app(app, villa)
    local own, active = app.interiors, app.runtime.active
    local S = { n = 0, rows = {}, by = {}, kept = {} }
    -- A lamp of the plan is an ornament for who lives there. (asked once for a model: it is a long list of names)
    local lamps = {}
    local function lamp(model)
        if lamps[model] == nil then lamps[model] = Living.classify(model) == "lamp" end
        return lamps[model]
    end
    -- The villa of this id, when it stands: its furniture is read once for each time it is built.
    local function here(id)
        local v = villa()
        local s = v and v.up
        if not s or s.id ~= id then return false end
        if S.s ~= s then
            if not Memory.ready(unpack(Use.CODE)) then return false end
            S.s, S.n, S.rows, S.by = s, S.n + 1, {}, {}
            local levels = {}
            for k in pairs(s.floors or {}) do levels[#levels + 1] = k end
            table.sort(levels)
            for _, k in ipairs(levels) do
                for _, it in ipairs(s.floors[k]) do
                    if it.kind == "item" and not it.scale and not it.air and not lamp(it.model) then
                        local row = { uid = "v" .. #S.rows + 1, model = it.model, flags = 0, it = it, ent = { state = "live" } }
                        S.rows[#S.rows + 1], S.by[row.uid] = row, row
                    end
                end
            end
        end
        return true
    end
    -- Where it stands now: a piece of the garden is put on the ground only once that ground is there.
    local function now(row)
        local it = row.it
        row.x, row.y, row.z, row.h = it.x, it.y, it.z, it.heading
        return row
    end
    local I = {}
    function I:version(id) return own:version(id) + (here(id) and S.n * 1000000 or 0) end
    -- keep(piece) is asked once for a model: whoever asks here looks at nothing else.
    function I:list(id, keep)
        local out = own:list(id, keep)
        if not here(id) then return out end
        for _, row in ipairs(S.rows) do
            local yes = true
            if keep then
                yes = S.kept[row.model]
                if yes == nil then yes = keep(row) and true or false S.kept[row.model] = yes end
            end
            if yes then out[#out + 1] = now(row) end
        end
        return out
    end
    function I:get(id, uid)
        if type(uid) ~= "string" then return own:get(id, uid) end
        return here(id) and S.by[uid] and now(S.by[uid]) or nil
    end
    function I:move(id, uid, ...)
        if type(uid) == "string" then return nil, "not_his" end
        return own:move(id, uid, ...)
    end
    -- The objects: his, and those of the plan that stand (a storey far from him has none).
    local base
    local room = { ents = setmetatable({}, { __index = function(_, uid)
        if type(uid) ~= "string" then return base and base.ents[uid] end
        local row = S.by[uid]
        if not row or not row.it.e then return nil end
        row.ent.handle = row.it.e
        return row.ent
    end }) }
    local rooms = setmetatable({}, { __index = function(_, id)
        if not here(id) then return active[id] end
        base = active[id]
        return room
    end })
    return { where = app.where, interiors = I, runtime = { active = rooms, world = app.runtime.world },
        catalog = { def = function(_, model) return app.catalog:def(model) or Use.SIZES[model] end } }
end

return Use
