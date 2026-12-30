-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL Interiors in the game: ties the furniture modules to VCL Core, the menus, the keys and the screen.
-- Everything is created by App.start, which the entry script calls under pcall: a fault here must never
-- stop the real-estate side (purchase, resale, doors).
-- NOT VALIDATED IN GAME yet (written on 2026-12-23, tested outside the game with a fake world).
-- Player-facing strings are in English.

local G = require("vcl_geometry")
local S = require("vcl_furniture_storage")
local Interiors = require("vcl_interiors")
local Runtime = require("vcl_furniture_runtime")
local Memory = require("vcl_memory")
local Placement = Memory.spare("vcl_placement")
local Direct = Memory.spare("vcl_direct")
local Catalog = require("vcl_furniture_catalog")
local FM = require("vcl_memory").spare("vcl_furniture_menu")
local Lights = require("vcl_lights")
local Lighting = require("vcl_lighting")
local Link = require("vcl_memory").spare("vcl_studio_link")
local Architect = require("vcl_architect")
local Finish = require("vcl_finishes")
local Skin = require("vcl_ui")
local Hud = require("vcl_hud")
local Full = require("vcl_home_full")

local App = {}

-- Keyboard: virtual-key codes. No F key (often taken by other mods), no Page Up / Down (another mod), no Insert (it opens the VISE
-- menu), no Tab (the game's weapon wheel). Arrows, then a cluster of letters that sit at the same place on AZERTY
-- and QWERTY keyboards and that the game does not use: H / K turn, U / J height, G options. Enter, Backspace.
-- With VISE's mouse-and-keyboard plugin the arrows, Enter and Backspace also reach the game as the pad's cross,
-- A and B: they are mapped to the same editor actions on the pad below, on purpose.
App.KEYS = {
    left = { 37 }, right = { 39 }, up = { 38 }, down = { 40 },
    turn_left = { 72, "XBUTTON1" }, turn_right = { 75, "XBUTTON2" }, raise = { 85 }, lower = { 74 },
    confirm = { 13, "LMB" }, cancel = { 8, "RMB" }, options = { 71, "MMB" },
    height = { 16 }, delete = { 46 },
    look = { "RMB" },       -- locked edit view: held, the mouse turns the view instead of moving the pointer
    -- locked edit view, the free camera: the usual cluster, as it sits on AZERTY (Z Q S D) and on QWERTY (W A S D)
    cam_forward = { 90, 87 }, cam_back = { 83 }, cam_left = { 81, 65 }, cam_right = { 68 }, cam_up = { 32 }, cam_down = { 88 },
    catalog = { 67 },       -- edit mode: the catalog, straight from the view
    another = { 66 },       -- edit mode: one more like this piece
    magnet = { 78 }, turn_step = { 84 }, face = { 89 },
}
-- What the player may give a key of his own to (keyboard), in the order of the Controls page. Mouse buttons and
-- the gamepad keep theirs.
App.BINDABLE = {
    { "cam_forward", "Camera: forward" }, { "cam_back", "Camera: back" }, { "cam_left", "Camera: left" },
    { "cam_right", "Camera: right" }, { "cam_up", "Camera: up" }, { "cam_down", "Camera: down" },
    { "left", "Piece: left / turn left" }, { "right", "Piece: right / turn right" },
    { "up", "Piece: forward / next variant" }, { "down", "Piece: back / previous variant" },
    { "turn_left", "Piece: rotate left" }, { "turn_right", "Piece: rotate right" },
    { "raise", "Piece: raise" }, { "lower", "Piece: lower" }, { "height", "Piece: height with the view (hold)" },
    { "confirm", "Place" }, { "cancel", "Cancel / close edit mode" }, { "delete", "Remove the piece" },
    { "options", "Furnishing menu" }, { "catalog", "Catalog" }, { "another", "Another one like it" },
    { "magnet", "Snap on / off" }, { "face", "Face the room" }, { "turn_step", "Size of a turn" },
}
App.NOTE = 2.5          -- seconds a quiet message stays on the edit card
App.CAPTURE = 8         -- seconds the Controls page waits for the new key
local KEY_NAMES = { [8] = "Backspace", [13] = "Enter", [16] = "Shift", [32] = "Space", [37] = "\226\134\144", [38] = "\226\134\145",
    [39] = "\226\134\146", [40] = "\226\134\147", [46] = "Del" }
function App.key_name(vk)
    if type(vk) ~= "number" then return tostring(vk) end
    if KEY_NAMES[vk] then return KEY_NAMES[vk] end
    if (vk >= 48 and vk <= 57) or (vk >= 65 and vk <= 90) then return string.char(vk) end
    if vk >= 96 and vk <= 105 then return "Num " .. (vk - 96) end
    return "Key " .. vk
end
-- Keys a player may choose: letters, figures, the number pad, arrows, Enter, Shift, Space, Delete. Not M and O
-- (they open the menus), no F key, no Tab, no Escape, no Ctrl (it makes the shortcuts), no Page Up / Down, no Insert.
function App.bindable_key(vk)
    if type(vk) ~= "number" or vk == 77 or vk == 79 then return false end
    return vk == 13 or vk == 16 or vk == 32 or vk == 46 or (vk >= 37 and vk <= 40) or (vk >= 48 and vk <= 57)
        or (vk >= 65 and vk <= 90) or (vk >= 96 and vk <= 105)
end
-- Held with Ctrl (17): Z undoes, Y redoes.
App.CTRL = { undo = 90, redo = 89 }
-- Mouse: the piece already follows the view, so the mouse aims it. Left click places, right click cancels, the
-- wheel button opens the options, the two side buttons turn. VISE exposes no wheel scroll and no mouse movement.
-- Attack, aim and melee are switched off while placing (ports.block), so a click does not fire or punch.
-- Gamepad (button names as VISE's ui_kit uses them): while a piece is held.
App.PAD = {
    left = "DPAD_LEFT", right = "DPAD_RIGHT", up = "DPAD_UP", down = "DPAD_DOWN",
    turn_left = "LB", turn_right = "RB", confirm = "A", cancel = "B", options = "Y",
    height = "LT", look = "RT", magnet = "X", face = "LS", turn_step = "RS",
}
-- Edit mode with nothing held. LT is what Shift is on the keyboard; held, three buttons do something else. The left stick flies.
App.PAD_EDIT = {
    left = "DPAD_LEFT", right = "DPAD_RIGHT", up = "DPAD_UP", down = "DPAD_DOWN",
    confirm = "A", cancel = "B", options = "Y", delete = "X", height = "LT", look = "RT",
    another = "LS", turn_step = "RS", cam_up = "RB", cam_down = "LB",
}
App.PAD_LT = { catalog = "Y", undo = "LB", redo = "RB" }
App.MOUSE = { "LMB", "RMB", "MMB", "XBUTTON1", "XBUTTON2" }
App.CARD_EVERY = 0.1        -- seconds between two makings of the card's words (what moves is drawn at every frame)
App.TROUBLE_EVERY = 0.25    -- seconds between two looks at what must end the edit mode at once
App.WORD_MAX = 24           -- letters of a word looked for
local CAPS = { ["É"] = "E", ["È"] = "E", ["Ê"] = "E", ["Ë"] = "E", ["À"] = "A", ["Â"] = "A", ["Ç"] = "C",
    ["Î"] = "I", ["Ï"] = "I", ["Ô"] = "O", ["Ù"] = "U", ["Û"] = "U", ["Œ"] = "OE" }
function App.plain_caps(text)
    text = tostring(text or "")
    for from, to in pairs(CAPS) do text = (string.gsub(text, from, to)) end
    return text
end

App.REOPEN_WAIT = 12        -- seconds a page waits for its owner while his room is made again
App.BUTTONS = { "left", "right", "up", "down", "turn_left", "turn_right", "raise", "lower", "confirm", "cancel", "options",
    "height", "delete", "undo", "redo", "look", "catalog", "another", "magnet", "turn_step", "face", "cam_forward", "cam_back", "cam_left", "cam_right", "cam_up", "cam_down" }

-- Dead, arrested, a cutscene, a change of character, a black screen: the edit mode ends, the view and the body are given back.
-- Same calls and same forms as vcl_people_port (vise.native ; the game answers "->b").
function App.trouble()
    local N = vise and vise.native
    if not N or not N.available or not N.available() then return nil end
    local function yes(name, sig, ...)
        local ok, v = pcall(N.call, name, sig, ...)
        return ok and v == true
    end
    local ok, ped = pcall(N.call, "PLAYER::PLAYER_PED_ID", "->h")
    if ok and N.handle_valid(ped) then
        if yes("PED::IS_PED_DEAD_OR_DYING", "h,b->b", ped, true) then return "dead" end
        if yes("PLAYER::IS_PLAYER_BEING_ARRESTED", "h,b->b", ped, true) then return "arrest" end
    end
    if yes("ANIMSCENE::_IS_CUTSCENE_PLAYING", "->b") then return "cutscene" end
    if yes("STREAMING::IS_PLAYER_SWITCH_IN_PROGRESS", "->b") then return "switch" end
    if yes("CAMERA::IS_SCREEN_FADED_OUT", "->b") then return "faded" end
    return nil
end

-- o: core, catalog (the property list), UI, ports { props(), interior_slots(), prefs(name) }, data (furniture data),
--    door_pressed, door_hint, door_busy, door_facing, door_other, door_people: see vcl_inner_doors (optional),
--    log, input { is_down, pad_is_down, pad_axis, pad_type } (default vise.input), unsteady() (optional: a passage or a screen of
--    VCL is up, the frame rate says nothing of the home), typing (optional, true: the keys that open the menus of VCL are left alone
--    while app.typing() is true, so a word can be typed), trouble() (optional: why the edit mode must end at once, or nil)
function App.start(o)
    local core, UI, log = o.core, o.UI, o.log or function() end
    local app = { pad_used = false, beat = 0, reopen_in = nil, edit_wait = nil, said = {} }

    local ids = {}
    for _, e in ipairs(o.catalog) do
        if type(e.interior) == "table" and type(e.frame) == "table" then ids[#ids + 1] = e.id end
    end
    local function entry(id) return core.index[id] end
    -- A property that joins or leaves while the game runs, or whose room changed size (remote homes).
    function app.add(id)
        local e = core.index[id]
        if not e or type(e.interior) ~= "table" or type(e.frame) ~= "table" then return false end
        for _, known in ipairs(ids) do if known == id then return true end end
        ids[#ids + 1] = id
        return true
    end
    -- Where furniture may stand: the interior boxes, then the private outdoor ones (garden, terrace, balcony,
    -- pool side, garage, private roof) once they have been surveyed and written in the property's entry.
    local zone_lists = {}
    local function zones(id)
        local list = zone_lists[id]
        if list then return list end
        list = {}
        local e = entry(id)
        for _, key in ipairs({ "interior", "exterior" }) do
            for _, z in ipairs(e and type(e[key]) == "table" and e[key] or {}) do list[#list + 1] = z end
        end
        zone_lists[id] = list
        return list
    end
    function app.refresh(id)
        zone_lists[id] = nil
        if app.architect then app.architect:refresh(id) end
    end
    function app.forget(id)
        zone_lists[id] = nil
        for i, known in ipairs(ids) do
            if known == id then
                table.remove(ids, i)
                return true
            end
        end
        return false
    end
    local function frames(id)
        local e = entry(id)
        local f = e and e.frame
        if not f then return nil end
        return { x = f.x, y = f.y, z = f.z, heading = f.heading or 0, n = f.n or 1 }
    end
    -- A home that is let (Core hold) is not the player's to furnish for now.
    local function owned(id) return core.ready == true and core:can_change(id) end

    -- Whose furniture and partitions are put in the world: the homes he may go into, a visit to a tenant included ;
    -- among the homes at doors, only the one that stands.
    local function open_to_him(id) return core.ready == true and core:can_enter(id) end
    local function shown(id) return open_to_him(id) and (o.standing == nil or o.standing(id) == true) end

    local world = o.ports.props()
    local prefs = o.ports.prefs("vcl_interiors")
    local store = S.open({ slots = o.ports.interior_slots(), log = log })
    local interiors = Interiors.new({ store = store, frames = frames, owned = owned, log = log })
    local catalog = Catalog.new(o.data, prefs, function()
        local ok, selection = pcall(Memory.part, "vcl_selection_data")
        return ok and type(selection) == "table" and selection or nil
    end)
    -- How far the origin of a model is above its lowest point (see vcl_furniture_runtime): from its box in the catalog.
    local function lift(model)
        local own = Finish.lift(model)
        if own ~= 0 then return own end
        local def = catalog:def(model)
        return def and def.bb_min and -def.bb_min[3] or 0, def == nil
    end
    -- The size of a room of our own (a home at a door): finished partitions may end inside its outer walls.
    local function room(id)
        local e = entry(id)
        local m = e and e.remote
        return m and { w = m.width, d = m.depth } or nil
    end
    local claims = o.claims or require("vcl_claims").new()
    local runtime = Runtime.new({ claims = claims, world = world, interiors = interiors, ids = function() return ids end, zones = zones,
        owned = shown, distance = G.zone_distance, log = log, prefs = prefs, lift = lift,
        may = function(id) return interiors:count(id) == 0 or Memory.ready("vcl_furniture_data_1", "vcl_furniture_data_2", "vcl_furniture_data_3") end })
    -- VCL Architect: the player's partitions. They are shown by a runtime of their own, with the same rules as
    -- furniture (created on approach, taken over after a reload, never twice on one spot).
    local architect, wall_runtime = nil, nil
    if o.ports.architect_slots then
        architect = Architect.new({ slots = o.ports.architect_slots(), frames = frames, owned = owned, log = log, room = room })
        wall_runtime = Runtime.new({ claims = claims, world = world, interiors = architect, ids = function() return ids end, zones = zones,
            owned = shown, distance = G.zone_distance, log = log, prefs = o.ports.prefs("vcl_architect"), tag = "VCL|ARCH", lift = lift })
    end
    app.architect, app.wall_runtime = architect, wall_runtime
    local inner_doors, Doors = nil, nil     -- the doors inside the homes, set below
    -- Edit mode speaks on its card: a toast with its sound at every nudge of a piece is noise (seen in game on
    -- 24 Dec 2026: "Item moved." over and over while a piece was turned). Outside edit mode, the toast.
    local direct
    local note = nil
    local function say(text)
        if direct and direct:active() then
            note = { text = text, left = App.NOTE }
        else
            UI.notify(text)
        end
    end
    function app.note() return note and note.text or nil end
    local editor
    -- The floor nobody can do without: inside the front door, and on both sides of each doorway of the partitions.
    local function keep_clear(id)
        local e, f, out = entry(id), frames(id), {}
        if not e or not f then return out end
        local floor = f.z + (type(e.levels) == "table" and e.levels[1] and e.levels[1].z or 0)      -- (some frames stand a metre above it)
        local d = e.remote and f or (type(e.entry) == "table" and G.distance(e.entry.x, e.entry.y, 0, f.x, f.y, 0) < 1.5) and f or nil
        if d then
            local x, y, z, h = G.to_world(d, 0, e.remote and 0.5 or 0, 0, 0)
            out[1] = { x = x, y = y, hx = 0.5, hy = 0.5, heading = h, zmin = floor, zmax = floor + 2 }
        end
        for _, w in ipairs(architect and architect:walls(id) or {}) do
            local len = math.sqrt((w.x2 - w.x1) ^ 2 + (w.y2 - w.y1) ^ 2)
            for _, op in ipairs(w.openings or {}) do
                local mid = (op.at + op.width / 2) / math.max(len, 0.01)
                local x, y, z, h = G.to_world(f, w.x1 + (w.x2 - w.x1) * mid, w.y1 + (w.y2 - w.y1) * mid, w.z or 0, math.atan2(w.y2 - w.y1, w.x2 - w.x1))
                out[#out + 1] = { x = x, y = y, hx = op.width / 2, hy = 0.55, heading = h, zmin = z, zmax = z + 1.9 }
            end
        end
        return out
    end
    editor = Memory.rest("vcl_placement", {
        keep_clear = keep_clear, interiors = interiors, runtime = runtime, world = world, zones = zones, frames = frames,
        catalog = { def = function(m) return catalog:def(m) end }, prefs = prefs, log = log,
        on_done = function(r)
            if r.ok then
                if r.edited then
                    say((r.with or 0) > 0 and "Moved, with " .. r.with .. (r.with == 1 and " piece." or " pieces.") or "Moved.")
                else
                    catalog:used(r.model)
                    direct.sel, direct.last = r.uid, r.model
                    local used, room = interiors:usage()
                    local n = interiors:count(r.id)
                    if room > 0 and used > room * 0.9 then say("Placed. The save has room for few more pieces: " .. math.floor(used * 100 / room) .. " % used.")
                    elseif interiors:full(r.id, 21) then say("Placed. Pieces " .. n .. " / " .. math.min(interiors.most and interiors.most(r.id) or Interiors.MAX_ITEMS, Interiors.MAX_ITEMS) .. ".")
                    else say("Placed. " .. app.press("another") .. ": another one. " .. app.press("catalog") .. ": catalog.") end
                end
            elseif r.code == "too_far" then
                UI.notify("Placement cancelled: you went too far away.")
            elseif r.code == "blocked" then
                UI.notify("Placement cancelled: this home can no longer be furnished.")
            end
        end,
    }, { active = function(self) return rawget(self, "t") ~= nil end }, { "t", "view" })
    -- The frame rate in the homes, and the small decor that rests when it stays low (vcl_performance). Optional: any fault
    -- there ends it, everything stands again and the furniture runs on.
    local function no_performance(err)
        app.performance = nil
        pcall(runtime.wake_all, runtime)
        log("VCL|PERF|ERROR|" .. tostring(err))
    end
    local okP, watch = pcall(function()
        return require("vcl_performance").new({ runtime = runtime, data = o.data, def = function(m) return catalog:def(m) end, prefs = prefs, log = log,
            where = function() return app.where() end, editing = function() return app.busy() end,
            busy = function() return UI.busy() == true or (o.unsteady ~= nil and o.unsteady() == true) end,
            settled = function(id) return wall_runtime == nil or wall_runtime:settled(id) end })
    end)
    if okP then app.performance = watch else no_performance(watch) end
    app.interiors, app.runtime, app.editor, app.catalog, app.store, app.ids = interiors, runtime, editor, catalog, store, ids
    -- The doors in the openings of the partitions. Optional: without them the openings stay free, as before.
    if architect then
        local okD, res = pcall(function()
            Doors = require("vcl_inner_doors")
            return Doors.new({ world = world, architect = architect, frames = frames, room = room, claims = claims,
                ids = function() return ids end, zones = zones, owned = shown, distance = G.zone_distance, log = log, lift = lift,
                prefs = o.ports.prefs("vcl_inner_doors"), furnished = function(id) return interiors:version(id) end,
                furniture = function(id, x, y)          -- asked several times per second: only what stands near this door
                    local f = frames(id)
                    if not f then return {} end
                    local lx, ly = G.to_local(f, x, y, f.z, 0)
                    local far = Doors.LARGEST * 1.5     -- (Doors.LARGEST along the axes of the world, whatever the frame)
                    return Doors.boxes(interiors:list(id, function(it) return math.abs(it.x - lx) < far and math.abs(it.y - ly) < far end),
                        function(m) return catalog:def(m) end, x, y)
                end,
                locks = o.door_locks, pressed = o.door_pressed, hint = o.door_hint, busy = o.door_busy, facing = o.door_facing, other = o.door_other,
                people = o.door_people, editing = function() return app.busy() end, tell = function(text) UI.notify(text) end })
        end)
        if okD then inner_doors = res else log("VCL|DOORS|START_ERROR|" .. tostring(res)) end
        app.inner_doors = inner_doors
    end
    -- Lamps: drawn every tick for the lit furniture nearest to the player.
    local lights = Lights.new({ world = world, interiors = interiors, ids = function() return ids end, owned = open_to_him, log = log,
        top = function(model)
            local e = catalog:def(model)
            return e and e.bb_max[3] * 0.85 or 1.0
        end })
    app.lights = lights
    local exchange = o.ports.exchange and o.ports.exchange("vcl_studio") or nil        -- Link.KEY, without loading it for that

    local input = o.input or (vise and vise.input) or {}
    -- The player's own keys: action -> virtual-key code, kept with the other furnishing preferences.
    local bound = prefs.get("keys")
    if type(bound) ~= "table" then bound = {} end
    local function keys_for(button)
        local base = App.KEYS[button] or {}
        local vk = tonumber(bound[button])
        if not vk then return base end
        local out = { vk }
        for _, k in ipairs(base) do
            if type(k) ~= "number" then out[#out + 1] = k end       -- mouse buttons stay
        end
        return out
    end
    app.keys_for = keys_for
    local function down(button)
        if app.capture or app.word then return false end    -- the Controls page is waiting for a key, or a word is typed
        if app.mute then
            -- the key just chosen is still held: it must be released before any key counts again
            if input.is_down and input.is_down(app.mute) == true then return false end
            app.mute = nil
        end
        local ctrl = input.is_down ~= nil and input.is_down(17) == true
        local with_ctrl = App.CTRL[button]
        if with_ctrl then
            if ctrl and input.is_down(with_ctrl) == true then
                app.pad_used = false
                return true
            end
            return app.pad_down(button)
        end
        for _, vk in ipairs(keys_for(button)) do
            -- a letter held with Ctrl is a shortcut (undo, redo, the room builder's), not this key
            local shortcut = ctrl and type(vk) == "number" and vk >= 65 and vk <= 90
            if not shortcut and input.is_down and input.is_down(vk) == true then
                app.pad_used = false
                return true
            end
        end
        return app.pad_down(button)
    end
    -- The mouse and the keyboard can reach a script as a pad too (VISE's mouse-and-keyboard plugin, some launchers): Space and X
    -- as its X, which removes a piece here. A pad button that goes down while any key or mouse button is held is that key: it does
    -- not count until it is up again.
    local from_key, up_at = {}, {}
    local function any_key()
        if not input.is_down then return false end
        for _, k in ipairs(App.MOUSE) do if input.is_down(k) == true then return true end end
        for vk = 8, 222 do
            -- (from 195 to 218 Windows gives numbers to the buttons of a pad)
            if (vk < 166 or vk > 185 and vk < 195 or vk > 218) and input.is_down(vk) == true then return true end
        end
        return false
    end
    local function pad_raw(b)
        if not b or not input.pad_is_down or input.pad_is_down(b) ~= true then
            if b then from_key[b], up_at[b] = nil, app.beat end
            return false
        end
        -- Down since before we looked (the Enter that closed a menu, still down on such a pad): not a press for us either.
        if from_key[b] == nil then from_key[b] = app.beat - (up_at[b] or -9) > 2 or any_key() end
        return not from_key[b]
    end
    function app.pad_down(button)
        local b
        if editor:active() then
            b = App.PAD[button]
        else
            b = App.PAD_EDIT[button]
            local with = App.PAD_LT[button]
            if with then
                b = pad_raw("LT") and with or nil
            elseif (b == "Y" or b == "LB" or b == "RB") and pad_raw("LT") then
                b = nil
            end
        end
        if not pad_raw(b) then return false end
        app.pad_used = true
        return true
    end
    -- The left stick of a pad: right, forward. The letters the player walks with move it too (see from_key).
    local function stick()
        if not input.pad_axis or app.capture or app.word then return 0, 0 end
        local x, y = tonumber(input.pad_axis("LX")) or 0, tonumber(input.pad_axis("LY")) or 0
        if x * x + y * y < 0.04 then
            from_key.stick = nil
            return 0, 0
        end
        if from_key.stick == nil then from_key.stick = any_key() end
        if from_key.stick then return 0, 0 end
        app.pad_used = true
        return x, y
    end
    app.down = down

    -- The owned property the player stands in (height counts), or nil.
    function app.where()
        local x, y, z = world.player()
        if not x then return nil end
        return G.locate(ids, zones, owned, x, y, z), x, y, z
    end

    local function name_of(id)
        local e = entry(id)
        return e and e.name or id
    end

    -- Edit mode. By default the view is locked and a pointer moves over it; the player may prefer the free view
    -- with the crosshair (Furnishing menu, "Edit view").
    local function view_locked() return prefs.get("edit_view") ~= "aim" end
    direct = Memory.rest("vcl_direct", { interiors = interiors, runtime = runtime, editor = editor, world = world,
        catalog = { def = function(m) return catalog:def(m) end, next_variant = function(m, back) return catalog:next_variant(m, back) end },
        where = function() return (app.where()) end,
        notify = say, log = log, frames = frames, locked = view_locked, stick = stick, key = function(a) return app.press(a) end }, {
        active = function(self) return rawget(self, "id") ~= nil end,
        locked = function(self) return rawget(self, "lock") ~= nil end,
        give_back = function(self) if rawget(self, "owed") then return Direct.give_back(self) end end,
    }, { "id", "lock", "aim", "sel", "drag", "hot", "last", "owed" })
    app.direct = direct
    -- In the locked view the right button turns the view: it no longer cancels (Backspace, or B on a pad, does).
    local function edit_down(button)
        if button == "cancel" and direct:locked() then
            if app.capture or app.word or app.mute then return false end
            for _, vk in ipairs(keys_for("cancel")) do
                if type(vk) == "number" and input.is_down and input.is_down(vk) == true then return true end
            end
            return app.pad_down("cancel")
        end
        return down(button)
    end

    -- Controls: what each key is called, and the player's own choice.
    local names = nil           -- the names of the keys, made once, and again when he chooses a key (key_names)
    local function key_text(action, first_only)
        local out = {}
        for _, k in ipairs(keys_for(action)) do
            if type(k) == "number" then out[#out + 1] = App.key_name(k) end
        end
        if #out == 0 then return "-" end
        return first_only and out[1] or table.concat(out, " / ")
    end
    local function label_of(action)
        for _, b in ipairs(App.BINDABLE) do
            if b[1] == action then return b[2] end
        end
        return action
    end
    -- Gives a key to an action. The action that had this key takes the one this action leaves: no key ever does
    -- two things. Returns the label of that other action, if any.
    local function bind(action, vk)
        local old = nil
        for _, k in ipairs(keys_for(action)) do
            if type(k) == "number" then old = k break end
        end
        local swapped = nil
        for _, b in ipairs(App.BINDABLE) do
            if b[1] ~= action then
                for _, k in ipairs(keys_for(b[1])) do
                    if k == vk then
                        bound[b[1]] = old
                        swapped = b[2]
                    end
                end
            end
        end
        bound[action] = vk
        names = nil
        prefs.set("keys", bound)
        return swapped
    end
    -- The names the card and the dock show for the keys (the player's own when he chose some).
    local function key_names()
        if names then return names end
        local function k(a) return key_text(a, true) end
        local fly = { k("cam_forward"), k("cam_left"), k("cam_back"), k("cam_right") }
        local short = true
        for _, name in ipairs(fly) do
            if #name ~= 1 then short = false end
        end
        -- As delivered both clusters work, for the two kinds of keyboards: the card names the one most players know.
        if table.concat(fly) == "ZQSD" and not (bound.cam_forward or bound.cam_left or bound.cam_back or bound.cam_right) then fly = { "W", "A", "S", "D" } end
        local arrows = k("left") == KEY_NAMES[37] and k("right") == KEY_NAMES[39] and k("up") == KEY_NAMES[38] and k("down") == KEY_NAMES[40]
        names = { turn = k("left") .. " " .. k("right"), variant = k("up") .. " " .. k("down"),
            move = arrows and "Arrows" or (k("up") .. " " .. k("left") .. " " .. k("down") .. " " .. k("right")),
            rotate = k("turn_left") .. " " .. k("turn_right"), lift = k("raise") .. " " .. k("lower"), height = k("height"),
            options = k("options"), delete = k("delete"), cancel = k("cancel"), catalog = k("catalog"),
            another = k("another"), magnet = k("magnet"), turn_step = k("turn_step"), face = k("face"), undo = "Ctrl+Z",
            fly = table.concat(fly, short and "" or " ") }
        return names
    end
    app.key_names = key_names
    -- What he presses for an action, in a sentence: the key, or the button of the pad when he uses one.
    local BUTTONS = { another = "Left stick click", catalog = "LT + Y", undo = "LT + LB", options = "Y", cancel = "B" }
    function app.press(action)
        if app.pad_used and BUTTONS[action] then return FM.button(BUTTONS[action], app.pad_kind()) end
        return key_names()[action] or key_text(action, true)
    end
    -- "ps" when the pad has the PlayStation's buttons (VISE: pad_type), else nil.
    function app.pad_kind()
        local ok, kind = pcall(function() return input.pad_type and input.pad_type() end)
        return ok and (kind == "dualsense" or kind == "dualshock") and "ps" or nil
    end

    -- Doors for the partitions of a home already built: worked out a little every tick (app.fitting, see app.tick), then
    -- put in as one change of the partitions, which "Put back the partitions" takes back.
    local function door_count(id)
        local free, had = 0, 0
        for _, w in ipairs(architect and architect:walls(id) or {}) do
            for _, op in ipairs(w.openings) do if op.door then had = had + 1 else free = free + 1 end end
        end
        return free, had
    end
    local function fit_doors(id)
        if not inner_doors then return nil, "unavailable" end
        if app.fitting then return nil, "at_work" end
        local why = architect:blocked(id)
        if why then return nil, why end
        local frame, items = frames(id), {}
        for i, it in ipairs(interiors:list(id)) do
            local x, y, z, h = G.to_local(frame, it.x, it.y, it.z, it.h or 0)
            items[i] = { model = it.model, x = x, y = y, z = z, h = h, ghost = it.ghost }
        end
        local finish = app.looks and app.looks.get(id) or nil
        app.fitting = { id = id, version = architect:version(id), fitter = Doors.fitter({ walls = architect:walls(id), room = room(id), items = items,
            def = function(m) return catalog:def(m) end, kind = Lighting.kind,
            prefer = finish and finish.floor == "oak" and { "oak", "white" } or { "white", "modern" } }) }
        return true
    end
    local function take_doors(id)
        local list, n = architect:walls(id), 0
        for _, w in ipairs(list) do
            for _, op in ipairs(w.openings) do if op.door then op.door, n = nil, n + 1 end end
        end
        if n == 0 then return 0 end
        local ok, code = architect:set_walls(id, list)
        log("VCL|DOORS|TAKEN|" .. id .. "|" .. tostring(ok and n or code))
        if not ok then return nil, code end
        return n
    end
    local function fitting_tick()
        local job = app.fitting
        if not job then return end
        if architect:blocked(job.id) or architect:version(job.id) ~= job.version then
            app.fitting = nil
            return UI.notify("The partitions have changed: no door was fitted. Try again.")
        end
        local okS, done = pcall(job.fitter.step, job.fitter)
        if okS and not done then return end
        app.fitting = nil
        local f = job.fitter
        local ok, code = okS, done
        if okS and f.given > 0 and interiors:full(job.id, 2 * f.given) then         -- (a leaf and what is round it, each)
            return UI.notify(Full.text(interiors:count(job.id)))
        end
        if okS and f.given > 0 then ok, code = architect:set_walls(job.id, f.walls) end
        log("VCL|DOORS|FITTED|" .. job.id .. "|" .. (ok and string.format("given=%d|had=%d|wide=%d|blocked=%d", f.given, f.had, f.wide, f.blocked) or tostring(code)))
        if not ok then return UI.notify(okS and FM.message(code) or "The doors could not be fitted. Nothing changed.") end
        UI.notify(FM.fitted_text(f))
    end

    local open
    local last_page = {}        -- the page of the catalog he was on last
    local function context(id)
        local ctx = {
            id = id, name = name_of(id), interiors = interiors, runtime = runtime, catalog = catalog, editor = editor,
            steps = Placement.STEPS, turns = Placement.TURNS,
            notify = function(text) UI.notify(text) end,
        }
        ctx.last = last_page
        ctx.most = function() return interiors.most and interiors.most(id) or nil end
        -- The piece edit mode points at, or the one selected there.
        local at = direct:active() and direct.id == id and (direct.aim and direct.aim.uid or direct.sel) or nil
        if at and interiors:get(id, at) then ctx.piece = at end
        -- like (optional): { h, flags }, for one more of a piece that is there
        function ctx.start(model, like)
            UI.close_all()
            local ok, code = editor:begin_new(id, model, like)
            if ok then
                editor:swallow(down, App.BUTTONS)
                direct:start(id, down)          -- once placed, the player stays in edit mode
            end
            return ok, code
        end
        function ctx.direct()
            UI.close_all()
            direct:start(id, down)
            local close = app.pad_used and app.press("cancel") or direct:locked() and app.press("cancel") or "Right click"
            if interiors:count(id) == 0 then
                UI.notify("Edit mode: " .. app.press("catalog") .. " opens the catalog. " .. close .. " closes.")
            else
                local hold = app.pad_used and "hold " .. FM.button("A", app.pad_kind()) or "hold the left button"
                UI.notify(direct:locked() and "Edit mode: " .. hold .. " on a piece to carry it. " .. close .. " closes."
                    or "Edit mode: aim at a piece, " .. hold .. " to carry it. " .. close .. " closes.")
            end
            return true
        end
        function ctx.view_locked() return view_locked() end
        function ctx.set_view_locked(on)
            prefs.set("edit_view", on and "locked" or "aim")
            if direct:active() then
                local at = direct.id
                direct:stop("view changed")
                direct:start(at, down)
            end
        end
        -- Another model in the place of a piece. Returns its new uid, or nil and a code.
        function ctx.replace(uid, model)
            local new, code = Direct.swap(interiors, { def = function(m) return catalog:def(m) end }, id, uid, model)
            if new then
                if direct.sel == uid then direct.sel = new end
                catalog:used(model)
            end
            return new, code
        end
        -- A word typed by the player: the menus close, the letters go on the card, Enter opens what was found (see app.tick).
        if o.typing then
            function ctx.type_word()
                UI.close_all()
                if not direct:active() then direct:start(id, down) end
                app.word = { id = id, text = "", down = {}, wait = true }
                if not direct:locked() and world.player_hold then       -- in the free view he would walk with the letters
                    app.word.held = true
                    pcall(world.player_hold, true)
                end
                return true
            end
        end
        -- with (optional): "around", its chairs and what stands on it come along
        function ctx.edit(uid, with)
            if runtime:wake(id, uid) then return ctx.edit_soon(uid) end         -- it rests: in his hand as soon as it stands
            UI.close_all()
            local ok, code = editor:begin_edit(id, uid, { with = with or "on" })
            if ok then editor:swallow(down, App.BUTTONS) end
            return ok, code
        end
        -- For an item whose object is still being created (a duplicate): start moving it as soon as it stands.
        function ctx.edit_soon(uid)
            UI.close_all()
            app.edit_wait = { id = id, uid = uid, left = 6 }
            return true
        end
        function ctx.reopen() app.reopen_in = 0.05 end
        -- Small decor at rest: how many, and the player's choice.
        if app.performance then
            ctx.performance = {
                summary = function()
                    local ok, s = pcall(function() return app.performance:summary(id) end)
                    return ok and s or nil
                end,
                set = function(mode)
                    local ok, err = pcall(function() app.performance:set_mode(mode) end)
                    if not ok then no_performance(err) end
                end,
            }
        end
        ctx.controls = {
            list = function()
                local out = {}
                for _, b in ipairs(App.BINDABLE) do
                    out[#out + 1] = { action = b[1], label = b[2], key = key_text(b[1]), changed = bound[b[1]] ~= nil }
                end
                return out
            end,
            -- The menus close and the next key pressed becomes this action's key (see app.tick).
            rebind = function(action)
                UI.close_all()
                app.capture = { action = action, left = App.CAPTURE, wait = true }
                return true
            end,
            reset = function()
                bound, names = {}, nil
                prefs.set("keys", bound)
                log("VCL|INT|KEYS|reset")
                app.controls_in = 0.05
                return true
            end,
        }
        local function inside(x, y, z)
            for _, zn in ipairs(zones(id)) do
                if G.inside(zn, x, y, z, 0.05) then return true end
            end
            return false
        end
        -- VCL Studio: hand this home to the editor in the browser, or take back what it prepared.
        if exchange then
            ctx.studio = {
                -- The export in steps (each one a function, called until it answers true, then what export answers): the survey of the objects,
                -- then those of Link.steps. nil and why when there is nothing to write.
                steps = function()
                    -- A save that cannot be read shows an empty home: never written over the last good export.
                    -- The same for the partitions: a project without them would replace one that has them.
                    local why = interiors:blocked() or (architect and architect.status ~= "ok" and ("partitions " .. tostring(architect.status))) or nil
                    if why then
                        log("VCL|INT|STUDIO|export|" .. id .. "|not written|" .. tostring(why))
                        return nil, why
                    end
                    local e, list = entry(id), {}
                    for _, key in ipairs({ "interior", "exterior" }) do
                        for _, z in ipairs(e and type(e[key]) == "table" and e[key] or {}) do
                            list[#list + 1] = { kind = key, x = z.x, y = z.y, hx = z.hx, hy = z.hy, heading = z.heading, zmin = z.zmin, zmax = z.zmax }
                        end
                    end
                    -- Survey, read only: the game's own objects inside this home, for display in VCL Studio.
                    -- VCL furniture is left out (same spot as one of this home's items).
                    local natives, seen, step = {}, 0, nil
                    local function survey()
                        -- A remote home is a room of ours under the map: the game has nothing of its own in it, and
                        -- the only objects found there would be the room's own walls and floor (seen in game). A villa is ours too.
                        if world.objects and not (e and (e.remote or e.villa)) then
                            local px, py, pz = world.player()
                            local ok, found = pcall(world.objects, px, py, pz, 40, 400)
                            -- His own by the square metre, each in all those it is near: hundreds of objects against hundreds of
                            -- pieces are more than a tick may take.
                            local mine, floor = {}, math.floor
                            for _, list in ipairs({ interiors:list(id), architect and architect:list(id) or {} }) do
                                for _, it in ipairs(list) do
                                    for a = floor(it.x - 0.2), floor(it.x + 0.2) do for b = floor(it.y - 0.2), floor(it.y + 0.2) do
                                        local key = a * 100000 + b
                                        local near = mine[key]
                                        if near then near[#near + 1] = it else mine[key] = { it } end
                                    end end
                                end
                            end
                            for _, o2 in ipairs(ok and found or {}) do
                                seen = seen + 1
                                local ours = false
                                for _, it in ipairs(mine[floor(o2.x) * 100000 + floor(o2.y)] or {}) do
                                    if G.distance(o2.x, o2.y, o2.z, it.x, it.y, it.z) < 0.2 then ours = true break end
                                end
                                if not ours and inside(o2.x, o2.y, o2.z) then natives[#natives + 1] = o2 end
                            end
                            log("VCL|INT|SCAN|" .. id .. "|seen=" .. seen .. "|kept=" .. #natives .. (ok and "" or "|error=" .. tostring(found)))
                        end
                    end
                    return function()
                        if not step then
                            survey()
                            step = Link.steps({ exchange = exchange, interiors = interiors, id = id, name = name_of(id),
                                frame = frames(id), zones = list, levels = e and e.levels, natives = natives, architect = architect,
                                finish = app.looks and app.looks.get(id) or nil, place = e and e.remote and e.remote.place or nil,
                                lift = app.private_lift and app.private_lift:shown(id) or nil, extra = app.extra and app.extra(id) or nil,
                                owned = function(x) return core:owns(x) end, pieces = o.ports.trial and o.ports.trial() and 240 or nil })     -- in trial the homes themselves are in that file
                            return false
                        end
                        local done, n, code = step()
                        if not done then return false end
                        log("VCL|INT|STUDIO|export|" .. id .. "|" .. tostring(n or code) .. (architect and "|walls=" .. #architect:walls(id) or ""))
                        return true, n, code
                    end
                end,
                export = function()
                    local step, why = ctx.studio.steps()
                    if not step then return nil, why end
                    local done, n, code
                    repeat done, n, code = step() until done
                    if n then return n end
                    return nil, code
                end,
                waiting = function() return Link.waiting(exchange, id) end,
                check = function(mode)
                    return Link.check({ exchange = exchange, interiors = interiors, id = id, frame = frames(id), inside = inside, mode = mode })
                end,
                import = function(mode)
                    local res, code = Link.import({ exchange = exchange, interiors = interiors, id = id, frame = frames(id), inside = inside, mode = mode,
                        architect = architect,
                        lift = app.private_lift and function(text) return app.private_lift:plan(id, text) end or nil,
                        refinish = app.looks and function(finish) return app.looks.set(id, finish) end or nil })
                    log("VCL|INT|STUDIO|import|" .. id .. "|" .. (res and (res.placed .. " of " .. res.total .. "|outside=" .. res.outside
                        .. (res.walls and ("|walls=" .. res.walls .. "|walls_outside=" .. res.walls_outside) or "")) or tostring(code)))
                    return res, code
                end,
            }
        end
        -- The private lift the plan of VCL Studio asks for (app.private_lift: vcl_private_lift, given by the entry script).
        local own = app.private_lift
        if own and ctx.studio then
            ctx.studio.lift = function()
                return select(2, own:shown(id)) and { price = own:price(id), buy = function() return own:buy(id) end } or nil
            end
        end
        -- Partitions (VCL Architect): drawn in VCL Studio, shown here; the game can count them, remove them all,
        -- or take the last change back.
        if architect then
            ctx.walls = {
                count = function() return #architect:walls(id) end,
                panels = function() return architect:count(id) end,
                status = function() return wall_runtime:status(id) end,
                clear = function()
                    local n, code = architect:clear(id)
                    log("VCL|ARCH|MENU|clear|" .. id .. "|" .. tostring(n or code))
                    return n, code
                end,
                doors = inner_doors and function() return door_count(id) end or nil,          -- openings without one, with one
                fit_doors = function() return fit_doors(id) end,
                take_doors = function() return take_doors(id) end,
                can_revert = function() return architect:can_revert(id) end,
                revert = function()
                    local n, code = architect:revert(id)
                    log("VCL|ARCH|MENU|revert|" .. id .. "|" .. tostring(n or code))
                    return n, code
                end,
            }
        end
        -- Compositions: this home's furniture kept as a group, put down again around the player.
        ctx.compositions = {
            list = function() return Link.compositions(prefs) end,
            keep = function(name)
                local c, code = Link.compose(name, interiors:list(id), frames(id))
                if not c then return nil, code end
                return Link.keep(prefs, c)
            end,
            forget = function(i) return Link.forget(prefs, i) end,
            put = function(c)
                local x, y, z = world.player()
                if not x then return nil, "no_player" end
                -- the floor under the player; without an answer from the game, one metre under the player's middle
                local _, _, fz = world.ray(x, y, z, x, y, z - 3)
                local res, code = Link.put(c, x, y, fz or (z - 1.0), { interiors = interiors, id = id, frame = frames(id), inside = inside })
                log("VCL|INT|COMPOSITION|put|" .. id .. "|" .. (res and res.placed or tostring(code)))
                return res, code
            end,
        }
        function ctx.reopen_options() app.options_in = 0.05 end
        function ctx.variant(model)
            editor:cancel("variant")
            return ctx.start(model)
        end
        return ctx
    end

    local shownPage = setmetatable({}, { __mode = "v" })        -- weak: once closed, its rows go
    -- Opens "Furnishing" for where the player stands; while placing, opens the placement options instead.
    function open(from)
        if editor:active() then
            local s = editor:status()
            local menu = FM.options(context(s.id), UI)
            if menu then menu:open() end
            return true
        end
        local id = app.where()
        if not id then
            if not core.ready then
                UI.notify("Vice Coast Living is not ready yet. Try again in a moment.")
            else
                UI.notify("Go into a home you own first, then open Furnishing.")
            end
            log("VCL|INT|MENU|refused|" .. tostring(from) .. "|not_inside_owned")
            return false
        end
        local menu = FM.build(context(id), UI)
        menu:open()
        shownPage.now = menu
        log("VCL|INT|MENU|open|" .. id .. "|by=" .. tostring(from))
        return true
    end
    app.open = open
    -- What it needs, a module a tick (vcl_memory.ready). False: asked again at the next one.
    function app.pages_ready()
        return Memory.ready("vcl_selection_data", "vcl_placement", "vcl_placement_snap", "vcl_direct", "vcl_furniture_menu", "vcl_studio_link", "vcl_project",
            "vcl_furniture_data_1", "vcl_furniture_data_2", "vcl_furniture_data_3")
    end
    -- Is that page on the screen? The key of the side menu closes it too (seen in game on 27 Dec 2026: it did nothing).
    function app.menu_open() return shownPage.now ~= nil and UI.is_open ~= nil and UI.is_open(shownPage.now) == true end

    -- One page of "Furnishing" on its own: the catalog from edit mode (its own key), the Controls page after a key.
    local function open_page(page, from, word)
        if editor:active() then return false end
        local id = direct.id or app.where()
        if not id then return false end
        local menu = FM.build(context(id), UI, page, word)
        if not menu then return false end
        menu:open()
        log("VCL|INT|MENU|" .. page .. "|" .. id .. "|by=" .. tostring(from))
        return true
    end
    app.open_page = open_page

    -- Rows for the real-estate menu: one line that leads here.
    function app.rows()
        return { UI.action("Furnishing", function()
            -- Out of a home: said at once, the menu stays (seen in game on 30 Dec 2026: it went away without a word, and the menu
            -- opened again after it was closed too, for as long as the page waited).
            if not app.where() and not editor:active() then open("menu") return end
            UI.close_all()
            app.reopen_in = 0.05
        end) }
    end

    -- VCL Core finished a purchase or a sale. A sold property loses its furniture: the player is told.
    function app.on_result(r)
        if type(r) ~= "table" or r.kind ~= "sell" or r.ok ~= true then return end
        local s = editor:status()
        if s and s.id == r.id then editor:cancel("blocked") end
        if architect then architect:on_sold(r.id) end
        local n = interiors:on_sold(r.id)
        if (n or 0) > 0 then UI.notify(name_of(r.id) .. ": its furniture went with the sale.") end
    end

    -- The panel shown while placing. Its words are made ten times per second, and at once when something changes; the pointer, the
    -- arrows and the lines on the floor are drawn at every frame.
    local card, card_left, card_of, side = nil, 0, {}, nil
    local function fresh(...)
        local same = card ~= nil and card_left > 0
        for i = 1, select("#", ...) do
            local v = select(i, ...)
            if card_of[i] ~= v then same, card_of[i] = false, v end
        end
        if not same then card_left = App.CARD_EVERY end
        return same
    end
    local eye
    local function stroke(x1, y1, x2, y2, z, what)
        local ax, ay, bx, by = Direct.segment(eye, x1, y1, z, x2, y2, z)
        if ax then Skin.stroke(UI, ax, ay, bx, by, what) end
    end
    local function draw()
        if UI.busy() then
            card = nil
            return
        end
        if app.word then
            local w = app.word
            Skin.panel(UI, { title = "FIND A PIECE", name = w.text == "" and "Type a word: sofa, lamp, plant..." or string.upper(w.text) .. "_", lines = {},
                hints = { { "Enter", "Find" }, { "Backspace", w.text == "" and "Leave" or "Last letter" } }, keys = "Enter: find | Backspace: leave" })
            return
        end
        if app.capture then
            local c = app.capture
            Skin.panel(UI, { title = "CONTROLS", name = label_of(c.action), lines = { { "Key now", key_text(c.action) } },
                message = "Press the new key. Backspace keeps this one.", hints = { { "Backspace", "Keep" } },
                keys = "Press the new key | Backspace: keep this one" })
            return
        end
        local placing, editing = editor:active(), direct:active()
        if not placing and not editing then return end
        local L, t = direct.lock, editor.t
        local said = note and note.text or nil
        if not fresh(t, t and t.mode, t and t.refused, t and t.warn, t and t.h, said, direct.aim, direct.sel, direct.hot, L ~= nil, app.pad_used, names) then
            local device, K = app.pad_used and "pad" or "keys", key_names()
            K.ps = app.pad_used and app.pad_kind() or nil
            if placing then
                local s = editor:status()
                s.locked, s.sliding = L ~= nil, direct.drag ~= nil
                local def = not s.editing and catalog:def(s.model) or nil
                s.colours = def and #def.models or 1
                card = FM.panel(s, name_of(s.id), device, K)
                card.outside = s.outside
                if card.message == nil then card.message = said end
            else
                local d = direct:status()
                d.most, d.last = math.min(interiors.most and interiors.most(d.id) or Interiors.MAX_ITEMS, Interiors.MAX_ITEMS), direct.last ~= nil
                d.turn, d.step = Placement.TURNS[editor.turn], Placement.STEPS[editor.step]
                local used, room = interiors:usage()
                if room > 0 then d.used = math.floor(used * 100 / room + 0.5) end
                card = FM.direct_panel(d, name_of(d.id), device, K)
                card.message = said
            end
            -- Seen in game (23 Dec 2026): VISE's font has no accented capitals ("AM?NAGEMENT", "?cran"), while
            -- accented small letters are drawn. Capitals lose their accent on this panel only.
            card.title, card.name = App.plain_caps(card.title), App.plain_caps(card.name)
        end
        -- The pointer, the arrows and the lines first: the game stops drawing past its budget of pieces a frame, and
        -- the panel's letters must not be what leaves them out.
        if placing then
            if L then
                Skin.pointer(UI, L.px, L.py, not card.outside)
                if direct.drag then Skin.gizmo(UI, direct:gizmo(), direct.drag.axis) end
            elseif t.mode == "aim" then
                Skin.crosshair(UI, not card.outside)
            end
            eye = direct:eye()
            if eye then editor:lines(stroke) end
        elseif L then
            Skin.pointer(UI, L.px, L.py, direct.aim ~= nil or direct.hot ~= nil)
            Skin.gizmo(UI, direct:gizmo(), direct.hot and direct.hot.axis or nil)
        else
            Skin.crosshair(UI, direct.aim ~= nil)
        end
        side = Hud.aside(L and L.px, L and L.py, L and L.hw, side)
        card.side = side
        Skin.panel(UI, card)
    end
    if UI.hud then
        app.hud = UI.hud(function()
            local ok, err = pcall(draw)
            if not ok and not app.said.draw then
                app.said.draw = true
                log("VCL|INT|DRAW_ERROR|" .. tostring(err))
            end
        end)
    end

    -- The furniture of a home as vcl_private_lift wants it: from the floor, one metre under the frame of a home.
    app.boxes = function(id)
        local f = frames(id)
        return f and require("vcl_private_lift").boxes(interiors:list(id), function(m) return catalog:def(m) end, { x = f.x, y = f.y, z = f.z - 1, heading = f.heading }) or {}
    end
    -- app.looks = { get(id) -> finish or nil, set(id, finish) -> boolean }: what the rooms of our own are made of
    -- (vcl_finishes). Given by the entry script, which holds the list of these homes.
    -- The finish of the partitions of a home (VCL Architect), for the phone: nil when the home has no partition.
    function app.finish(id) return architect and architect:finish(id) or nil end
    function app.set_finish(id, style)
        if not architect then return nil, "unavailable" end
        return architect:restyle(id, style)
    end

    -- True while a placement or the edit mode has the keys.
    function app.busy() return editor:active() == true or direct:active() == true end
    -- True while the letters he presses make a word, or while the Controls page waits for a key: no key opens a menu then.
    function app.typing() return app.word ~= nil or app.capture ~= nil end

    -- The placement and the edit mode end at once: the piece in his hand goes back (a new one is let go), the view and the
    -- player's body are given back, whatever breaks on the way.
    local function end_word()
        if app.word and app.word.held then
            direct.owed = 200
            direct:give_back()
        end
        app.word = nil
    end
    function app.release(why)
        end_word()
        app.edit_wait, app.find_in = nil, nil
        pcall(editor.cancel, editor, why)
        if editor.t then editor.t = nil end
        pcall(direct.stop, direct, why)
        editor.view = nil
        note = nil
    end

    -- The word being typed: letters, figures and spaces ; Backspace takes the last one away, or leaves ; Enter looks for it.
    local function word_tick()
        local w = app.word
        if UI.busy() or direct.id ~= w.id or not input.is_down then
            end_word()
            return
        end
        local any = false
        for vk = 8, 90 do
            if vk == 8 or vk == 13 or vk == 32 or vk >= 48 and vk <= 57 or vk >= 65 then
                local now = input.is_down(vk) == true
                any = any or now
                local press = now and not w.down[vk] and not w.wait
                w.down[vk] = now
                if press then
                    if vk == 8 then
                        if w.text == "" then
                            end_word()
                            app.mute = 8
                            return
                        end
                        w.text = string.sub(w.text, 1, -2)
                    elseif vk == 13 then
                        end_word()
                        app.mute = 13
                        if string.find(w.text, "%w%w") then app.find_in = { left = 0.05, text = w.text } else say("Two letters at least.") end
                        return
                    elseif #w.text < App.WORD_MAX and not (vk == 32 and (w.text == "" or string.sub(w.text, -1) == " ")) then
                        w.text = w.text .. string.lower(string.char(vk))
                    end
                end
            end
        end
        if w.wait and not any then w.wait = nil end         -- the Enter that chose the row is up
    end

    local function edit_tick(dt)
        if app.word then word_tick() end
        local was_editing = editor:active()
        if was_editing or direct:active() then
            app.trouble_in = (app.trouble_in or 0) - dt
            if app.trouble_in <= 0 then
                app.trouble_in = App.TROUBLE_EVERY
                local why = (o.trouble or App.trouble)()
                if why then
                    log("VCL|INT|EDIT|ended|" .. tostring(why))
                    app.release(why)
                    return
                end
            end
        end
        if was_editing or direct:active() then pcall(world.block) end
        if was_editing then
            if UI.busy() then
                -- A menu has the keys: whatever is held when it closes (the Enter or Backspace that closed it)
                -- must be released before it counts for the editor.
                editor:swallow(edit_down, App.BUTTONS)
            else
                local ask = editor:keys(dt, edit_down)
                if ask == "options" then
                    open("options key")
                elseif ask == "variant_next" or ask == "variant_prev" then
                    local s = editor:status()
                    local model = s and not s.editing and catalog:next_variant(s.model, ask == "variant_prev") or nil
                    if model then editor:swap_model(model) end
                end
            end
            editor:tick(dt)
        end
        if direct:active() then
            local ask = direct:tick(dt, down, was_editing or UI.busy(), UI.busy())
            if ask == "menu" then
                open("options key")
            elseif ask == "catalog" then
                open_page("catalog", "catalog key")
            end
            -- carrying starts here: the button that picked the piece up must be released before it confirms
            if not was_editing and editor:active() then editor:swallow(edit_down, App.BUTTONS) end
        end
    end

    function app.tick(dt)
        dt = dt or 0
        app.beat = app.beat + 1
        card_left = card_left - dt
        interiors:tick(dt)
        if architect then architect:tick(dt) end
        if catalog.warm then catalog:warm(400) end          -- the model index, a little every tick
        if note then
            note.left = note.left - dt
            if note.left <= 0 or not direct:active() then note = nil end
        end
        -- Controls: the key the player presses now becomes the key of the action he chose.
        if app.capture then
            local c = app.capture
            c.left = c.left - dt
            local pressed, any = nil, false
            if input.is_down then
                for vk = 8, 105 do
                    if (vk == 8 or App.bindable_key(vk)) and input.is_down(vk) == true then
                        any = true
                        pressed = pressed or vk
                    end
                end
            end
            if c.wait then
                if not any then c.wait = false end         -- the Enter that chose the row is released
            elseif pressed == 8 or c.left <= 0 then
                app.capture, app.mute = nil, pressed
                UI.notify(label_of(c.action) .. ": key unchanged.")
                app.controls_in = 0.2
            elseif pressed then
                app.capture, app.mute = nil, pressed
                local other = bind(c.action, pressed)
                log("VCL|INT|KEYS|" .. c.action .. "|" .. pressed)
                UI.notify(label_of(c.action) .. ": " .. App.key_name(pressed) .. "." .. (other and ("  " .. other .. " takes the key it had.") or ""))
                app.controls_in = 0.2
            end
        end
        local okE, errE = pcall(edit_tick, dt)
        if not okE then
            if (app.said.edit or 0) < 5 then
                app.said.edit = (app.said.edit or 0) + 1
                log("VCL|INT|ERROR|edit|" .. tostring(errE))
            end
            app.release("error")
            UI.notify("Edit mode closed after a problem. Your furniture is safe.")
        end
        direct:give_back()
        runtime:tick(dt)
        if wall_runtime then wall_runtime:tick(dt) end
        fitting_tick()
        if inner_doors then inner_doors:tick(dt) end
        if app.performance then
            local ok, err = pcall(app.performance.tick, app.performance, dt)
            if not ok then no_performance(err) end
        end
        lights:tick(dt)
        -- Furniture that cannot be written to the save: said once, and again only after it worked in between.
        local failures = interiors.save_failures or 0
        if failures >= 3 and not app.said.save then
            app.said.save = true
            UI.notify("Furniture is not saving right now. Your last changes would be lost if you quit.")
        elseif failures == 0 then
            app.said.save = nil
        end
        -- VCL Studio, direct: the home the player stands in is written to the exchange file by itself, when the
        -- player enters it and after each change (checked every 2 s, never while placing). VISE writes the file
        -- at once, so the Studio can read it while the game runs.
        if exchange then
            app.sync_in = (app.sync_in or 2) - dt
            if app.sync_job then
                -- One step a tick. Given up when another save is loaded meanwhile: written anew then.
                local job, ok, done = app.sync_job, nil, nil
                if job.gen ~= core.gen then app.sync_job, app.sync_id = nil, nil
                else
                    ok, done = pcall(job.step)
                    if not ok or done then app.sync_job = nil end
                    if not ok and not app.said.sync then
                        app.said.sync = true
                        log("VCL|INT|SYNC_ERROR|" .. tostring(done))
                    end
                end
            elseif app.sync_in <= 0 then
                app.sync_in = 2
                local id = (not editor:active()) and app.where() or nil
                if id then
                    -- (its version and its place say it: the list itself is long, and was made every two seconds for this)
                    local f = frames(id)
                    local sig = interiors:version(id) .. ":" .. (f and string.format("%.2f,%.2f,%.2f,%.3f", f.x, f.y, f.z, f.heading) or "") .. ":" .. (architect and architect:version(id) or 0)
                        .. ":" .. tostring(interiors:blocked()) .. ":" .. tostring(architect and architect.status) .. ":" .. tostring(app.extra and app.extra(id))
                    if (id ~= app.sync_id or sig ~= app.sync_sig) and not Memory.ready("vcl_placement", "vcl_studio_link", "vcl_project") then
                        app.sync_in = 0
                    elseif id ~= app.sync_id or sig ~= app.sync_sig then
                        app.sync_id, app.sync_sig = id, sig
                        local ok, err = pcall(function()
                            local step = context(id).studio.steps()
                            app.sync_job = step and { step = step, gen = core.gen } or nil
                        end)
                        if not ok and not app.said.sync then
                            app.said.sync = true
                            log("VCL|INT|SYNC_ERROR|" .. tostring(err))
                        end
                    end
                end
            end
        end
        if app.edit_wait then
            local w = app.edit_wait
            w.left = w.left - dt
            if editor:active() or w.left <= 0 then
                app.edit_wait = nil
            elseif not UI.busy() and runtime:status(w.id).active and editor:begin_edit(w.id, w.uid) then
                app.edit_wait = nil
                editor:swallow(down, App.BUTTONS)
            end
        end
        if app.reopen_in then
            app.reopen_in = app.reopen_in - dt
            if app.reopen_in <= 0 and app.pages_ready() then
                app.reopen_in = nil
                local other = app.reopen_wait ~= nil and UI.busy ~= nil and UI.busy() == true
                if not other then UI.close_all() end
                -- An import can have the whole room made again: he is not "in" his home for a few seconds. The page
                -- waits for him, gives up in silence, and at once when he opens something else.
                if app.where() or editor:active() then
                    app.reopen_wait = nil
                    if other then UI.close_all() end
                    open("menu")
                else
                    app.reopen_wait = other and 0 or (app.reopen_wait or App.REOPEN_WAIT) - 0.25
                    if app.reopen_wait > 0 then app.reopen_in = 0.25 else app.reopen_wait = nil end
                end
            end
        end
        if app.controls_in then
            app.controls_in = app.controls_in - dt
            -- not before the key just chosen is released: held, it would act in the page that opens
            if app.controls_in <= 0 and not (app.mute and input.is_down and input.is_down(app.mute) == true) then
                app.controls_in = nil
                UI.close_all()
                open_page("controls", "controls")
            end
        end
        if app.find_in then
            app.find_in.left = app.find_in.left - dt
            if app.find_in.left <= 0 and not (app.mute and input.is_down and input.is_down(app.mute) == true) then
                local text = app.find_in.text
                app.find_in = nil
                open_page("find", "word", text)
            end
        end
        if app.options_in then
            app.options_in = app.options_in - dt
            if app.options_in <= 0 then
                app.options_in = nil
                UI.close_all()
                if editor:active() then open("options") end
            end
        end
    end

    -- The script stops: the placement in progress is dropped, pending changes are written, our objects removed.
    function app.unload()
        app.release("unload")
        pcall(function() interiors:flush() end)
        if app.performance then pcall(function() app.performance:stop() end) end
        pcall(function() runtime:unload() end)
        if architect then
            pcall(function() architect:flush() end)
            pcall(function() wall_runtime:unload() end)
            if inner_doors then pcall(inner_doors.unload, inner_doors) end
        end
        if app.hud and app.hud.remove then pcall(app.hud.remove, app.hud) end
    end

    -- Where the player is, for the survey of property limits (log only).
    function app.survey()
        local id, x, y, z = app.where()
        if not x then return nil end
        log(string.format("VCL|INT|SURVEY|%.2f|%.2f|%.2f|inside=%s", x, y, z, tostring(id)))
        return id, x, y, z
    end

    log("VCL|INT|READY|properties=" .. #ids .. "|catalog_rows=" .. tostring(o.data.rows) .. "|capacity=" .. store:capacity())
    return app
end

return App
