-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Doors in the openings of a home already built: the leaf each opening gets, the row of the furnishing menu, its undo,
-- and the trial home itself (one-bedroom plan, 42 pieces) brought in from the Studio with its doors, by the real import.
local T = require("vise_test")
local App = require("vcl_interiors_app")
local Data = require("vcl_furniture_data")
local Doors = require("vcl_inner_doors")
local Fake = require("vcl_fake_world")
local G = require("vcl_geometry")

-- Row for row the plan the Studio writes for "one_bed" at the second home behind a street door.
local function trial()
    return {
        walls = {{-4,2.5,0,2.5,-1,"h"},{0,2.58,0,7,-1,"i",0,1.2},{-1,0,-1,2.42,-1,"j",1.5,0.92},{-4,1.77,-2.5,1.77,-1,"i"}},
        format = "vcl-project",
        version = 2,
        property = {id="remote.2",name="Apartment 2"},
        frame = {heading=2.7009,x=-1110.94,y=-1477.49,z=-59},
        zones = {{kind="interior",x=0,y=3.5,hx=4.1,hy=3.6,angle=0,zmin=-1.3,zmax=2.08}},
        floors = {{name="Level 1",z=-1,height=2.78}},
        models = {"prop_am_table_console_08a","prop_am_light_table_club_shade_02a","prop_am_vase_17a","mint_coathooks_01a",
            "mint_office_kitchen_05a","prop_am_cooker_02a","prop_am_cooker_hood_01a","prop_am_fridge_03a","prop_am_table_wood_09a","prop_am_chair_modern_12a",
            "prop_am_orn_tray_01a","prop_am_sofa_11a_3s","mint_rug_02a","prop_am_table_coffee_12a","prop_am_book_art_stack_01a","prop_am_candles_05a",
            "prop_am_table_console_10a","prop_am_tv_04b","prop_am_light_floor_lamp_04a","mint_art_canvas_05a","mint_dd_curtain_01a","prop_am_art_vase_01a",
            "prop_am_bed_queen_nb13b_01a","mint_table_side_marble_01a","mint_wardrobe_wooden_01a","mint_sideboard_wood_01a","prop_am_tv_04a",
            "mint_rug_fur_02a","mint_bath_01a","mint_sink_03a","mint_bath_cabinet_02a","mint_toilet_05a","mint_shelving_unit_01a","mint_bathmat_01a",
            "mint_towel_rail_wall_03a"},
        items = {{1,-0.97,0.66,-1,90,0},{2,-0.78,0.42,-0.25,0,0},{3,-0.77,1,-0.25,0,0},{4,-0.45,2.41,0.65,0,0},{5,2.13,0.01,-1,180,0},
            {6,3.69,0.01,-1,180,0},{7,3.58,0,0.7,180,0},{8,4,2.09,-1,270,0},{9,1.66,2.42,-1,0,0},{10,0.95,2.42,-1,90,0},{10,2.37,2.42,-1,270,0},
            {10,1.66,3.13,-1,0,0},{11,1.66,2.42,-0.25,0,0},{12,3.53,5.45,-1,270,0},{13,2.01,5.43,-0.99,90,0},{14,1.87,5.45,-1,0,0},{15,1.95,5.6,-0.55,15,0},
            {16,1.75,5.21,-0.55,0,0},{17,0.35,5.45,-1,90,0},{18,0.03,5.45,0.2,90,0},{19,3.68,3.85,-1,0,0},{20,3.99,5.45,0.7,270,0},{21,1.98,7,-1,0,0},
            {22,0.35,6.55,-1,0,0},{21,-4,4.4,-1,90,0},{23,-3.84,4.43,-1,90,0},{24,-3.58,3.24,-1,0,0},{24,-3.58,5.6,-1,0,0},{2,-3.58,3.24,-0.4,0,0},
            {2,-3.58,5.6,-0.4,0,0},{25,-0.86,6.69,-1,0,0},{25,-2.52,6.69,-1,0,0},{26,-0.28,4.62,-1,270,0},{27,-0.29,4.62,-0.1,270,0},
            {28,-2.36,4.4,-0.99,90,0},{29,-3.99,0.88,-1,90,0},{30,-2.23,0,-1,180,0},{31,-2.24,0,0.6,180,0},{32,-2.2,2.41,-1,0,0},{33,-3.99,2.11,-1,90,0},
            {34,-2.72,1.15,-0.99,90,0},{35,-1.03,0.85,-1,270,0}},
        meta = {app="VCL Studio"},
        finish = {ceiling="white",floor="oak",light="warm",walls="sage"},
        doors = {{2,1,"dark_tall","right","both",0},{3,1,"slim","left","both",0}},
    }
end
local ID = "remote.2"

local function wall(x1, y1, x2, y2, style, ...)
    local w = { x1 = x1, y1 = y1, x2 = x2, y2 = y2, z = -1, style = style, openings = {} }
    local at = { ... }
    for i = 1, #at, 2 do w.openings[#w.openings + 1] = { at = at[i], width = at[i + 1] } end
    return w
end
local DEFS = { box = { bb_min = { -0.5, -0.5, 0 }, bb_max = { 0.5, 0.5, 1 } }, bath = { bb_min = { -0.3, -0.3, 0 }, bb_max = { 0.3, 0.3, 0.8 } } }
local function fit(walls, items, more)
    local o = { walls = walls, items = items or {}, room = { w = 10, d = 8 }, def = function(m) return DEFS[m] end,
        kind = function(m) return m == "bath" and "bath" or nil end, prefer = { "oak" } }
    for k, v in pairs(more or {}) do o[k] = v end
    local f, n = Doors.fitter(o), 0
    repeat
        n = n + 1
        if n % 4 == 0 then T.wait(1) end
    until f:step() or n > 500
    T.truthy(n < 500, "it ends")
    return f, walls
end

T.test("each opening gets the leaf that fills it, opening away from whoever comes", function()
    T.wait(1)
    local f, walls = fit({ wall(-5, 4, 5, 4, "b", 2, 1.2, 7, 0.9) })
    T.equal(f.given, 2) T.equal(f.had, 0) T.equal(f.wide, 0) T.equal(f.blocked, 0)
    local a, b = walls[1].openings[1].door, walls[1].openings[2].door
    T.equal(a.model, "oak") T.equal(a.swing, "both") T.equal(a.open, false)
    T.equal(b.model, "slim")                                     -- the only one that narrow
    T.equal(a.hinge, "left") T.equal(b.hinge, "right")           -- on the side of the nearest corner
end)

T.test("a bathroom has its own leaf ; furniture decides the side ; no way at all leaves the opening free", function()
    T.wait(1)
    local _, walls = fit({ wall(-5, 4, 5, 4, "b", 4.4, 1.2) }, { { model = "bath", x = 0, y = 7, z = -1, h = 0 } })
    T.equal(walls[1].openings[1].door.model, "bath")
    -- A piece on the left side of the wall (y > 4), where the leaf would turn.
    local _, one = fit({ wall(-5, 4, 5, 4, "b", 4.4, 1.2) }, { { model = "box", x = 0, y = 4.8, z = -1, h = 0 } })
    T.equal(one[1].openings[1].door.swing, "out")
    -- Against both faces of the wall: nothing turns, nothing slides.
    local none = fit({ wall(-5, 4, 5, 4, "b", 4.4, 1.2) }, { { model = "box", x = 0, y = 4.62, z = -1, h = 0 }, { model = "box", x = 0, y = 3.38, z = -1, h = 0 } })
    T.equal(none.given, 0) T.equal(none.blocked, 1)
    local ghost = fit({ wall(-5, 4, 5, 4, "b", 4.4, 1.2) }, { { model = "box", x = 0, y = 4.8, z = -1, h = 0, ghost = true } })
    T.equal(ghost.walls[1].openings[1].door.swing, "both")       -- one walks through that piece
end)

T.test("an opening too wide for a leaf stays free ; the doors that are there are left alone, and kept clear of", function()
    T.wait(1)
    local walls = { wall(-5, 4, 5, 4, "b", 1, 2.4), wall(0, 4, 0, 8, "b", 0.4, 1.2) }
    walls[2].openings[1].door = { model = "glass", hinge = "right", swing = "in", open = true }
    local f = fit(walls)
    T.equal(f.given, 0) T.equal(f.wide, 1) T.equal(f.had, 1)
    local d = walls[2].openings[1].door
    T.equal(d.model, "glass") T.equal(d.hinge, "right") T.equal(d.swing, "in") T.equal(d.open, true)
    T.equal(fit({}).given, 0)                                    -- no partition at all
end)

-- The home in the game ----------------------------------------------------------------------------------------------
local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end
local function setup()
    local s = { logs = {}, notes = {}, data = {}, prefs = {}, stack = {}, press = false }
    local p = trial()
    local F = p.frame
    local x, y, z = G.to_world({ x = F.x, y = F.y, z = F.z, heading = F.heading }, 0, 3.5, -1, 0)
    s.frame = { x = F.x, y = F.y, z = F.z, heading = F.heading }
    s.home = { id = ID, name = "Apartment 2", frame = s.frame, remote = { width = 8, depth = 7 },
        interior = { { x = x, y = y, hx = 4.1, hy = 3.6, heading = F.heading, zmin = z - 0.3, zmax = z + 3.08 } } }
    s.w = Fake.new({ floor = z, delay = 0 })
    s.w.port.heading = function(h) return s.w.objects[h] and s.w.objects[h].h end
    local function yes() return true end
    s.core = { ready = true, index = { [ID] = s.home }, owns = yes, can_change = yes, can_enter = yes }
    local UI = {}
    local function row(kind) return function(label, a, b)
        local r = { kind = kind, label = label, fn = kind == "action" and a or b, menu = a }
        return r
    end end
    UI.info, UI.action, UI.toggle, UI.choice, UI.submenu = row("info"), row("action"), row("toggle"), row("choice"), row("submenu")
    function UI.menu(title, rows, opts)
        local m = { title = title, rows = rows or {} }
        function m.set_rows(self, list) self.rows = list end
        function m.open(self)
            if opts and opts.on_open then opts.on_open(self) end
            s.stack[#s.stack + 1] = self
            return self
        end
        return m
    end
    function UI.confirm(_, _, fn) fn(true) end
    function UI.notify(text) s.notes[#s.notes + 1] = text end
    function UI.close_all() s.stack = {} end
    function UI.busy() return #s.stack > 0 end
    function UI.hud() return { remove = function() end } end
    function UI.text() return 0, 0 end
    function UI.anchor() return 40, 40 end
    UI.draw = { rect = function() end }
    local function slots(tag)
        local out = { {}, {} }
        for a = 1, 2 do
            for i = 1, 6 do
                local key = tag .. a .. ":" .. i
                out[a][i] = { load = function() return 0, s.data[key] end, save = function(_, text) s.data[key] = text return true end }
            end
        end
        return out
    end
    local furniture, walls = slots("f"), { slots("w")[1][1], slots("w")[1][2] }
    s.app = App.start({ core = s.core, catalog = { s.home }, UI = UI, data = Data, log = function(t) s.logs[#s.logs + 1] = t end,
        ports = { architect_slots = function() return walls end, props = function() return s.w.port end, interior_slots = function() return furniture end,
            prefs = function() return { get = function(k) return s.prefs[k] end, set = function(k, v) s.prefs[k] = v end } end,
            exchange = function() return { read = function() return copy(s.box) end, write = function(v) s.box = copy(v) return true end } end },
        door_pressed = function() local q = s.press s.press = false return q end, door_hint = function(t, ...) s.hint, s.spot = t, t and { ... } or nil end,
        door_facing = function() return s.look end, door_other = function() return s.other end,
        input = { is_down = function() return false end, pad_is_down = function() return false end } })
    function s.at(lx, ly, look)
        s.w.player = { x = 0, y = 0, z = z + 1 }
        s.w.player.x, s.w.player.y = G.to_world(s.frame, lx, ly, 0, 0)
        s.look = look and F.heading + look or nil
    end
    function s.run(seconds)
        for i = 1, math.floor(seconds / 0.05 + 0.5) do
            if i % 4 == 0 then T.wait(1) end
            s.w.advance(0.05)
            s.app.tick(0.05)
        end
    end
    function s.menu()
        T.equal(s.app.open("test"), true)
        return s.stack[#s.stack]
    end
    function s.row(menu, part)
        for _, r in ipairs(menu.rows) do if string.find(r.label, part, 1, true) then return r end end
        return nil
    end
    function s.logged(part)
        for _, l in ipairs(s.logs) do if string.find(l, part, 1, true) then return l end end
        return nil
    end
    function s.bring(plan)
        s.box = { inbox = { [ID] = plan } }
        s.row(s.row(s.menu(), "VCL Studio").menu:open(), "Import").fn()
        s.stack = {}
    end
    function s.doors()
        local out = {}
        for i, w in ipairs(s.app.architect:walls(ID)) do
            for k, op in ipairs(w.openings) do if op.door then out[#out + 1] = i .. "." .. k .. " " .. op.door.model .. " " .. op.door.hinge .. " " .. op.door.swing end end
        end
        return table.concat(out, " ; ")
    end
    s.at(1, 1.5)
    s.run(0.6)
    return s
end
local THEIRS = "2.1 dark_tall right both ; 3.1 slim left both"
local FITTED = "2.1 dark_tall right both ; 3.1 dark_narrow right in"      -- the narrow leaf of full height fills 0.92 m better

T.test("the trial plan with its doors comes in by the real import: 42 pieces, 4 partitions, both doors stand and open", function()
    T.wait(1)
    local s = setup()
    s.bring(trial())
    T.truthy(s.logged("VCL|INT|STUDIO|import|remote.2|42 of 42|outside=0|walls=4"), table.concat(s.logs, " ; "))
    T.equal(s.app.interiors:count(ID), 42)
    T.equal(s.doors(), THEIRS)
    s.at(2.6, 1.2)
    s.run(3)
    local st = s.app.inner_doors:status(ID)
    T.equal(st.doors, 2)
    T.truthy(st.live == 2, "both stand: " .. table.concat(s.logs, " ; "))
    -- In front of the bedroom, looking at it (towards -x): the key opens, and the leaf goes away from him.
    s.at(0.9, 3.2, math.pi / 2)
    s.run(0.3)
    T.equal(s.hint, "E   Open the door")
    local hx, hy = G.to_local(s.frame, s.spot[1], s.spot[2], s.spot[3], 0)
    T.truthy(math.abs(hx) < 0.1 and hy > 2.6 and hy < 3.8, "the line is drawn on its handle")
    s.other = 0.1                                                -- a lamp right there: the key is for it
    s.run(0.3)
    T.equal(s.hint, nil)
    s.other = nil
    s.at(0.9, 3.2, -math.pi / 2)                                 -- his back to it
    s.run(0.3)
    T.equal(s.hint, nil)
    s.at(0.9, 3.2, math.pi / 2)
    s.press = true
    s.run(1.2)
    T.equal(s.hint, "E   Close the door")
    T.equal(s.app.inner_doors.faults or 0, 0)
end)

T.test("the row of the menu: every opening gets its door at once, says how many, and it can be undone", function()
    T.wait(1)
    local s = setup()
    local plan = trial()
    plan.doors = nil                                             -- as he built it
    s.bring(plan)
    T.equal(s.doors(), "")
    s.run(1)
    local menu = s.menu()
    T.equal(s.row(menu, "Take the doors out"), nil)
    local r = s.row(menu, "Fit doors in the openings")
    T.equal(r.label, "Fit doors in the openings  (2 without a door)")
    r.fn()
    T.equal(#s.stack, 0)
    s.run(2)
    T.equal(s.app.fitting, nil)
    T.equal(s.notes[#s.notes], "2 doors fitted. Each one appears once you are 2 m away from it.")
    T.equal(s.doors(), FITTED)
    T.truthy(s.logged("VCL|DOORS|FITTED|remote.2|given=2|had=0|wide=0|blocked=0"))
    T.equal(s.app.interiors:count(ID), 42)
    T.equal(s.app.architect:count(ID) > 0, true)
    -- Taken out from the same menu, then put back.
    menu = s.menu()
    T.equal(s.row(menu, "Fit doors").label, "Fit doors in the openings  (check the 2 fitted)")
    s.row(menu, "Take the doors out  (2)").fn()
    T.equal(s.doors(), "")
    s.stack = {}
    T.truthy(s.app.architect:can_revert(ID))
    T.truthy(s.app.architect:revert(ID))
    T.equal(s.doors(), FITTED)
end)

T.test("partitions changed while the doors are being worked out: nothing is fitted, and he is told", function()
    T.wait(1)
    local s = setup()
    local plan = trial()
    plan.doors = nil
    s.bring(plan)
    s.row(s.menu(), "Fit doors").fn()
    s.run(0.1)
    T.truthy(s.app.fitting ~= nil)
    T.truthy(s.app.architect:remove(ID, 4))
    s.run(0.1)
    T.equal(s.app.fitting, nil)
    T.truthy(string.find(s.notes[#s.notes], "The partitions have changed", 1, true) ~= nil)
    T.equal(s.doors(), "")
end)

-- His home as the save of 27 Dec 2026 has it: the bedroom partition starts at y = 2.42, at the far face of the painted one, so
-- that the end of that wall (8 cm each side of y = 2.5) stands in the first 16 cm of the opening.
local function his()
    local p = trial()
    p.walls[2][2] = 2.42
    p.doors = { { 2, 1, "dark_tall", "left", "out", 0 }, { 3, 1, "slim", "left", "both", 0 } }
    return p
end

T.test("his bedroom: the chair of the round table stops the leaf ; fitting again gives a door that slides, and says so", function()
    T.wait(1)
    local s = setup()
    s.bring(his())
    s.at(2.6, 1.2)
    s.run(3)
    local home = s.app.inner_doors.homes[ID]
    local bed = nil
    for _, r in ipairs(home.doors) do if r.m.id == "dark_tall" then bed = r end end
    s.app.inner_doors:_tick(0)
    local turns = math.deg(bed.free[-1])
    vise.log(string.format("     bedroom leaf: turns by %.0f of 90 degrees", turns))
    T.truthy(turns >= 60 and turns < 80, "stopped at " .. turns)
    local r = s.row(s.menu(), "Fit doors in the openings")
    T.equal(r.label, "Fit doors in the openings  (check the 2 fitted)")
    r.fn()
    s.run(3)
    T.equal(s.app.fitting, nil)
    vise.log("     " .. s.doors() .. " | " .. s.notes[#s.notes])
    T.equal(s.doors(), "2.1 slide right out ; 3.1 slim left both")
    T.equal(s.notes[#s.notes], "1 door fitted. It appears once you are 2 m away from it.  It slides along the wall.  It replaces a door that could not open fully.")
    T.truthy(s.logged("VCL|DOORS|FITTED|remote.2|given=1|had=1|wide=0|blocked=0"))
    -- Again: nothing better, nothing changes.
    s.run(2)
    s.row(s.menu(), "Fit doors").fn()
    s.run(3)
    T.equal(s.doors(), "2.1 slide right out ; 3.1 slim left both")
    -- It stands, on the side of the living room, and slides away from the opening.
    s.at(2.6, 1.2)
    s.run(3)
    T.equal(s.app.inner_doors:status(ID).live, 2)
    for _, q in ipairs(s.app.inner_doors.homes[ID].doors) do if q.slides then bed = q end end
    s.at(0.9, 3.0, math.pi / 2)
    s.run(0.3)
    T.equal(s.hint, "E   Open the door")
    s.press = true
    s.run(1.5)
    T.equal(s.hint, "E   Close the door")
    vise.log(string.format("     it slides by %.2f of %.2f m", bed.a, bed.full or bed.wide))
    T.truthy(bed.a - 0.161 >= 0.7, "a person passes: " .. bed.a)
    T.equal(s.app.inner_doors.faults or 0, 0)
end)

T.test("a crowded home: 24 openings and 250 pieces, four steps of the fitter in one callback of 120 000 steps", function()
    T.wait(1)
    local walls, items, at = {}, {}, 7
    local function lot() at = (at * 16807) % 2147483647 return at / 2147483647 end
    for i = 1, 8 do walls[i] = wall(-8, i * 1.8, 8, i * 1.8, ("abhijklm"):sub(i, i), 2 + lot(), 0.9 + lot() * 0.7, 6 + lot(), 0.9 + lot() * 0.7, 11 + lot(), 0.9 + lot() * 0.7) end
    for i = 1, 250 do items[i] = { model = "bath", x = lot() * 16 - 8, y = lot() * 16, z = -1, h = lot() * 6 } end
    local f = Doors.fitter({ walls = walls, items = items, room = { w = 16, d = 16 }, def = function(m) return DEFS[m] end, prefer = { "oak" } })
    local n, done = 0, false
    while not done and n < 4000 do
        n = n + 1
        if n % 4 == 0 then T.wait(1) end
        done = f:step()
    end
    T.truthy(done, "it ends")
    T.equal(f.given + f.wide + f.blocked, 24)
    T.truthy(f.sliding > 0, "some slide")
end)
