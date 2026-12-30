-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL Compat: is the VISE that runs this script one that VCL can live with?
--
-- One VCL for every version of VISE: nothing here decides on a version number, only on what is really there.
-- (vise.version() gives the version of VISE's Luau plugin: "0.2.0" in 0.9.7 and still in 1.1.0. It is noted, no more.)
--   REQUIRED  without it VCL does not start, and writes nothing.
--   OPTIONAL  without it one feature is off, or done another way; the rest runs.
-- Looking has no effect in the game: no native is called (VISE refuses them while a script loads anyway), names are
-- only looked up. Whatever the host answers (nothing, an error, a wrong type), check() returns a verdict.
-- The keeper of the save is here too: Compat.guard wraps a save block (vcl_ports, Ports.store).
-- Common subset of Luau and Lua 5.1.

local Compat = {}

-- The version VCL is made on. VISE does not tell its version, so it is known by what it does NOT have yet: the first mark found, from the
-- newest, tells the age of the host. Also played: 1.1.0 (27 Dec 2026) and 1.2.0 (28 to 30 Dec). Their ABI is 1.10 and 1.11: with the newest
-- mark and one of these, there is nothing to say to the player. A later one is told of, once.
Compat.TESTED = "0.9.7"
Compat.PLUGIN = "0.2.0"
Compat.PLAYED = { ["1.1 or later|1.10"] = true, ["1.1 or later|1.11"] = true }
Compat.MARKS = {
    { "1.1", { "timecycle" } },
    { "1.0", { "gameui", "need_text" } },
    { "0.9.8", { "gameui", "phone", "app_dot" } },
}

-- What each entry can ask for: path (functions of vise), lib (a library of VISE and the functions used in it),
-- natives (every name must be known to the host), any = true (one of the paths is enough).
Compat.REQUIRED = {
    { id = "ticks", paths = { { "on_tick" } } },
    { id = "natives", paths = { { "native", "call" }, { "native", "available" }, { "native", "handle_valid" } } },
    { id = "hashes", paths = { { "joaat" }, { "mm3_64" } } },
    { id = "keys", paths = { { "input", "is_down" }, { "input", "just_pressed" } } },
    { id = "settings", paths = { { "storage", "get" }, { "storage", "set" } } },
    { id = "saves", paths = { { "gameui", "save_get" }, { "gameui", "save_set" } } },
    { id = "menus", lib = "ui_kit", has = { "menu", "info", "action", "submenu", "toggle", "slider", "choice", "confirm",
        "notify", "busy", "tick", "close_all", "open_with", "hud", "text", "anchor" } },
    { id = "drawing", lib = "ui_kit_draw", has = { "rect", "shape", "text", "measure", "clip", "set_alpha", "set_screen",
        "width", "height", "begin_frame", "backend" } },
    { id = "drawing", lib = "ui_kit_look" },
    { id = "drawing", lib = "ui_kit_parts" },
    -- Not known to the host: it has no list for this version of the game.
    { id = "game", natives = { "PLAYER::PLAYER_PED_ID", "ENTITY::DOES_ENTITY_EXIST", "ENTITY::GET_ENTITY_COORDS" } },
}
Compat.OPTIONAL = {
    { id = "bank", feature = "Buying, selling and rents",
        natives = { "VISE::_GET_BANK_BALANCE", "VISE::_BANK_ROOM", "VISE::_BANK_DEBIT", "VISE::_BANK_CREDIT" } },
    { id = "furniture", feature = "Furniture and rooms", natives = { "VISE::_CREATE_OBJECT" } },
    { id = "people", feature = "Tenants in person", natives = { "VISE::_CREATE_PED", "VISE::_CREATE_VEHICLE" } },
    { id = "missions", feature = "Waiting for the end of a mission", natives = { "VISE::_IS_MISSION_ACTIVE" } },
    { id = "views", feature = "Views from a camera", natives = { "CAMERA::CREATE_CAMERA_WITH_PARAMS" } },
    { id = "doors", feature = "Locked doors", natives = { "OBJECT::_REQUEST_SET_DOOR_FLAGS", "OBJECT::_SET_DOOR_OPEN_RATIO" } },
    { id = "events", feature = "Opening from another menu", paths = { { "events", "on" }, { "events", "emit" } } },
    { id = "sounds", feature = "Sounds", paths = { { "audio", "play_at" } } },
    { id = "pad", feature = "Controller", paths = { { "input", "pad_is_down" }, { "input", "pad_just_pressed" } } },
    { id = "map", feature = "Map markers", lib = "game_ui", has = { "blip", "remove_blip", "update" } },
    { id = "phone", feature = "The app on the game's phone", lib = "phone_app", has = { "register_home" } },
    { id = "hands", feature = "The tablet in the hands", paths = { { "anim", "pose", "is_available" }, { "anim", "pose", "set" } } },
    { id = "prompts", feature = "Short prompts", lib = "prompt_helpers" },
    { id = "pictures", feature = "Pictures on the TV", paths = { { "gameui", "texture_set" } } },
    { id = "cleanup", feature = "Tidying up when the script stops", paths = { { "on_unload" } } },
}

-- An index that never raises, on anything.
local function at(t, path)
    for i = 1, #path do
        if type(t) ~= "table" then return nil end
        local key, from = path[i], t
        local ok, v = pcall(function() return from[key] end)
        if not ok then return nil end
        t = v
    end
    return t
end
Compat.at = at

-- true, or false and what is not there.
local function there(entry, host)
    for _, path in ipairs(entry.paths or {}) do
        if type(at(host.vise, path)) ~= "function" then return false, "vise." .. table.concat(path, ".") end
    end
    if entry.lib then
        if type(host.require) ~= "function" then return false, "lib " .. entry.lib end
        local ok, lib = pcall(host.require, entry.lib)
        if not ok or type(lib) ~= "table" then return false, "lib " .. entry.lib end
        for _, name in ipairs(entry.has or {}) do
            if type(at(lib, { name })) ~= "function" then return false, entry.lib .. "." .. name end
        end
    end
    local resolve = at(host.vise, { "native", "resolve" })
    if type(resolve) == "function" then         -- no way to look a name up: nothing is held against the host
        for _, name in ipairs(entry.natives or {}) do
            local ok, hash = pcall(resolve, name)
            if ok and (hash == nil or hash == false) then return false, name end
        end
    end
    return true
end

-- What the host says of itself: { plugin = "0.2.0", abi = "1.10", looks = "0.9.7" }. Never a proof, only a hint.
function Compat.describe(vise)
    local out = { plugin = "unknown", abi = "unknown", looks = Compat.TESTED }
    local ask = at(vise, { "version" })
    if type(ask) == "function" then
        local ok, v = pcall(ask)
        if ok and type(v) == "table" then
            local version, major, minor = at(v, { "version" }), at(v, { "abi_major" }), at(v, { "abi_minor" })
            if type(version) == "string" then out.plugin = version:gsub("[^%w%.%-%+]", ""):sub(1, 24) end
            if type(major) == "number" and type(minor) == "number" then out.abi = major .. "." .. minor end
        end
    end
    for _, mark in ipairs(Compat.MARKS) do
        if at(vise, mark[2]) ~= nil then
            out.looks = mark[1] .. " or later"
            return out
        end
    end
    if out.plugin ~= Compat.PLUGIN or out.abi ~= "1.10" then out.looks = "unknown" end
    return out
end

Compat.SAY = {
    missing = "Vice Coast Living is off: this VISE lacks something it needs. Homes and money are untouched.",
    game = "Vice Coast Living is off: VISE does not know this version of the game. Homes and money are untouched.",
    untested = "Vice Coast Living was played with VISE 0.9.7, 1.1.0 and 1.2.0. With another version, keep a copy of your save.",
    bank = "Homes cannot be bought or sold: this VISE cannot reach your bank account.",
}

-- host = { vise = vise, require = require }. Returns
--   { ok, level = "tested" | "played" | "untested" | "missing", missing = { { id, what } }, off = { [id] = { feature, what } },
--     message (for the player; nil when there is nothing to say), host = describe() }
function Compat.check(host)
    if type(host) ~= "table" then host = {} end
    local verdict = { ok = true, level = "tested", missing = {}, off = {}, host = Compat.describe(host.vise) }
    for _, entry in ipairs(Compat.REQUIRED) do
        local ok, what = there(entry, host)
        if not ok then verdict.missing[#verdict.missing + 1] = { id = entry.id, what = what } end
    end
    if #verdict.missing > 0 then
        verdict.ok, verdict.level = false, "missing"
        local game = #verdict.missing == 1 and verdict.missing[1].id == "game"
        verdict.message = game and Compat.SAY.game or Compat.SAY.missing
        return verdict                          -- the rest is of no use: VCL does not start
    end
    for _, entry in ipairs(Compat.OPTIONAL) do
        local ok, what = there(entry, host)
        if not ok then verdict.off[entry.id] = { feature = entry.feature, what = what } end
    end
    if Compat.PLAYED[verdict.host.looks .. "|" .. verdict.host.abi] then
        verdict.level = "played"
    elseif verdict.host.looks ~= Compat.TESTED then
        verdict.level, verdict.message = "untested", Compat.SAY.untested
    end
    return verdict
end

-- The lines for the log: one for the verdict, one for each thing that is not there.
function Compat.lines(verdict)
    local h = verdict.host
    local out = { "VCL|COMPAT|" .. verdict.level .. "|looks=" .. h.looks .. "|plugin=" .. h.plugin .. "|abi=" .. h.abi }
    for _, m in ipairs(verdict.missing) do out[#out + 1] = "VCL|COMPAT|MISSING|" .. m.id .. "|" .. tostring(m.what) end
    local ids = {}
    for id in pairs(verdict.off) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        out[#out + 1] = "VCL|COMPAT|OFF|" .. id .. "|" .. verdict.off[id].feature .. "|" .. tostring(verdict.off[id].what)
    end
    return out
end

-- What to tell the player once VCL runs: the bank out of reach at each start (not in trial mode, which has its own);
-- a host that was not tried, the first time it is seen. kept = vise.storage. A host that cannot keep the note is told
-- of at each start: better twice than never.
Compat.SEEN_KEY = "vcl_host"
function Compat.notice(verdict, kept, trial)
    if verdict.off.bank and not trial then return Compat.SAY.bank end
    if verdict.level ~= "untested" then return nil end
    local mark = verdict.host.looks .. "|" .. verdict.host.plugin .. "|" .. verdict.host.abi
    local get, set = at(kept, { "get" }), at(kept, { "set" })
    if type(get) == "function" then
        local ok, seen = pcall(get, Compat.SEEN_KEY)
        if ok and seen == mark then return nil end
    end
    if type(set) == "function" then pcall(set, Compat.SEEN_KEY, mark) end
    return verdict.message
end

-- THE KEEPER OF THE SAVE ---------------------------------------------------------------------
-- The formats this version of VCL writes. A block that starts with a higher number was written by a later VCL.
-- (vcl_core SCHEMA, vcl_furniture_storage VERSION, vcl_home_store, vcl_architect TAG: a test compares them.)
Compat.FORMATS = { VCL = 1, VCLI = 2, VCLH = 1, VCLA = 1 }
Compat.BLOCK = 4096             -- VISE: bytes in one block of a save

-- True when this text was written by a later version of VCL.
function Compat.newer(text)
    if type(text) ~= "string" then return false end
    local tag, version = text:match("^(VCL%u?)[|;]?(%d+)[|;\n]")
    local known = tag and Compat.FORMATS[tag]
    return known ~= nil and tonumber(version) > known
end

-- Wraps a store { kind, load() -> generation, text, err ; save(generation, text) -> boolean }. Reading is unchanged.
-- Writing is refused (false, as when VISE refuses) when: the block was never read, or could not be, for this
-- generation; it holds something written by a later VCL; the text is not one VISE takes whole; or VISE once took a
-- text and then gave back another one (from then on nothing more is written there).
function Compat.guard(store, log)
    local gen, text, sound, broken, told = nil, nil, false, false, {}
    local function no(why)
        if log and not told[why] then
            told[why] = true
            pcall(log, "VCL|COMPAT|SAVE_REFUSED|" .. why)
        end
        return false
    end
    local function load()
        local ok, g, payload, err = pcall(store.load)
        if not ok then g, payload, err = nil, nil, "unavailable" end
        sound = type(g) == "number" and err == nil and (payload == nil or type(payload) == "string")
        gen, text = g, payload
        return g, payload, err
    end
    local out = {}
    for k, v in pairs(store) do out[k] = v end
    out.load = load
    out.save = function(g, new)
        if broken then return no("not_kept") end
        if type(new) ~= "string" or #new > Compat.BLOCK then return no("bad_text") end
        load()
        if not sound then return no("not_read") end
        if g ~= gen then return false end                       -- a load came between: the loaded save wins
        if Compat.newer(text) then return no("newer") end
        local ok, res = pcall(store.save, g, new)
        if not ok or res ~= true then return false end
        load()
        if sound and gen == g and text ~= new then
            broken = true
            return no("not_kept")
        end
        return true
    end
    return out
end

-- WHEN VCL DOES NOT START ----------------------------------------------------------------------
-- Every name VCL keeps in a save. VISE carries into the next saves only the blocks a script asked for: without this,
-- a game saved to another slot while VCL is not running would hold no homes. Asking writes nothing by itself: the bytes stay as they are.
Compat.NAMES = { "Vice Coast Living",
    "VCL Interiors A1", "VCL Interiors A2", "VCL Interiors A3", "VCL Interiors A4",
    "VCL Interiors B1", "VCL Interiors B2", "VCL Interiors B3", "VCL Interiors B4",
    "VCL Architect A", "VCL Architect B", "VCL Homes A", "VCL Homes B", "VCL Garages", "VCL Garages 2", "VCL Garages 3" }
function Compat.carry(vise)
    local get, n = at(vise, { "gameui", "save_get" }), 0
    if type(get) ~= "function" then return 0 end
    for _, name in ipairs(Compat.NAMES) do
        local ok, gen = pcall(get, name)
        if ok and type(gen) == "number" then n = n + 1 end
    end
    return n
end

-- Tells the player why nothing opens, then goes quiet. To be called instead of the rest of VCL.
Compat.SHOWN = 12               -- seconds on the screen
function Compat.stop(host, verdict)
    if type(host) ~= "table" then host = {} end
    local vise = host.vise
    local log = at(vise, { "log" })
    if type(log) == "function" then for _, line in ipairs(Compat.lines(verdict)) do pcall(log, line) end end
    local on_tick = at(vise, { "on_tick" })
    if type(on_tick) ~= "function" then return false end
    local kit = nil
    if type(host.require) == "function" then
        local ok, lib = pcall(host.require, "ui_kit")
        if ok and type(at(lib, { "notify" })) == "function" and type(at(lib, { "tick" })) == "function" then kit = lib end
    end
    local left, said, carried = Compat.SHOWN, false, false
    local ok = pcall(on_tick, function(dt)
        if left <= 0 then return end
        left = left - (type(dt) == "number" and dt or 0.016)
        if not carried then
            carried = true
            Compat.carry(vise)
        end
        if not said then
            said = true
            local fine, id = false, nil
            if kit then fine, id = pcall(kit.notify, verdict.message, { title = "Vice Coast Living", seconds = Compat.SHOWN - 2 }) end
            if not (fine and id) then           -- refused, not only broken
                kit = nil
                local subtitle = at(vise, { "subtitle", "show" })
                if type(subtitle) == "function" then pcall(subtitle, verdict.message, (Compat.SHOWN - 2) * 1000) end
            end
        end
        if kit and not pcall(kit.tick, dt) then kit = nil end
    end)
    return ok
end

return Compat
