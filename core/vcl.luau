-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Vice Coast Living: entry script (properties, purchase, resale, lock, original doors).
-- Validated in game on 2026-12-23. Requires in scripts/lib: vcl_core, vcl_catalog, vcl_ports, vcl_menu, vcl_doors,
-- vcl_map, vcl_bank_tool, and VISE's ui_kit and game_ui.
-- VCL Interiors (furniture; NOT validated in game yet) adds: vcl_interiors_app, vcl_interiors, vcl_geometry,
-- vcl_furniture_storage, vcl_furniture_runtime, vcl_placement, vcl_furniture_catalog, vcl_furniture_menu,
-- vcl_furniture_data, vcl_performance. If any of them is missing or fails, the real-estate side below still runs.
-- Keys: M (the app), O (the same as a side menu).

-- First of all, before anything is read or written: can VCL live with this VISE? If not, the player is told why and
-- nothing else of VCL runs (vcl_compat).
local Compat = require("vcl_compat")
local host = Compat.check({ vise = vise, require = require })
if not host.ok then
    Compat.stop({ vise = vise, require = require }, host)
    return
end
for _, line in ipairs(Compat.lines(host)) do vise.log(line) end

local Core = require("vcl_core")
local Ports = require("vcl_ports")
-- Every block of a save goes through the keeper: what a later VCL wrote is never written over.
Ports.guard = function(store) return Compat.guard(store, vise.log) end
local Menu = require("vcl_memory").spare("vcl_menu")
-- Every text goes through vcl_ui: VISE can only draw some accented letters (see that file).
local UI = require("vcl_ui").wrap(require("ui_kit"))
local BankTool = require("vcl_bank_tool")
local Doors = require("vcl_doors")
local Phone = require("vcl_phone")
local Rentals = require("vcl_rentals")
local PhoneScreen = require("vcl_memory").spare("vcl_phone_screen")
local Incidents = require("vcl_incidents")
local Buildings = require("vcl_buildings")
-- Trial mode (simulated bank, a save of its own): decided once, before anything reads the bank or the save.
local trial = Ports.use_trial()
if trial then vise.log("VCL|TRIAL|ON|balance=" .. tostring(trial.balance)) end
local settingsRead = Ports.check_kept()
if not settingsRead then vise.log("VCL|KEPT|UNREADABLE|the bank is left alone") end
-- Remote homes (a room of our own under any door, reached by a scripted passage). Under pcall: if the modules are
-- missing, everything else still runs.
local okRemote, Remote = pcall(require, "vcl_remote")
local okRemoteRt, RemoteRuntime = pcall(require, "vcl_remote_runtime")
-- What VCL Studio asks about the rooms of these homes (their size, a new home at a door of a building).
local okOrders, Orders = pcall(require, "vcl_remote_orders")

local G = require("vcl_geometry")
local Lighting = require("vcl_lighting")
local furnish = nil     -- VCL Interiors, started further down
local claims = require("vcl_claims").new()      -- whose object is whose: the rooms, the furniture, the partitions
local screen = nil      -- the real-estate screens on the glass of the phone, started further down
local big = nil         -- the same screens on VCL's own phone, drawn on the screen (the mouse works there)
-- The one of the two the player is looking at, if any.
local function shown()
    if big and big:is_open() then return big end
    if screen and screen:is_open() then return screen end
    return nil
end
-- The homes for sale: the catalog, with the apartments of each building as the layout chosen in VCL Studio says
-- (kept by VISE for this script, outside the save games, like the rooms themselves; written with the game closed
-- by tools/studio_bridge.py). No layout, or one that cannot be built: the building keeps its usual apartment.
local catalog = require("vcl_catalog")
-- The "Buildings" page of the menu: what the game knows of each building and does with it.
local buildingPlansOf
local buildingsPage = {}
buildingsPage.list = function()
    local okP, x, y = pcall(buildingsPage.where or error)
    local ok, rows = pcall(Buildings.summary, buildingPlansOf and buildingPlansOf() or nil, okP and x and { x = x, y = y } or nil)
    -- How homes are made in each building (set further down, once the remote homes are read).
    if ok and buildingsPage.decorate then pcall(buildingsPage.decorate, rows) end
    return ok and rows or nil
end
buildingsPage.count = Buildings.count
local spareDoors, siteVolumes, buildingPlans = {}, {}, nil
buildingPlansOf = function() return buildingPlans end
do
    local okP, plans = pcall(function() return vise.storage and vise.storage.get and vise.storage.get("vcl_buildings") or nil end)
    if not Buildings.BUILDER then plans = nil end       -- layouts are for a room builder, which this edition does not have
    local okC, list, problems = pcall(Buildings.catalog, catalog, okP and type(plans) == "table" and plans or nil)
    if okP and type(plans) == "table" then buildingPlans = plans end
    if okC and type(list) == "table" then
        catalog = list
        local okS, spare = pcall(Buildings.spare, okP and type(plans) == "table" and plans or nil)
        if okS and type(spare) == "table" then spareDoors = spare end
        local okV, volumes = pcall(Buildings.volumes, okP and type(plans) == "table" and plans or nil)
        if okV and type(volumes) == "table" then siteVolumes = volumes end
        for id, text in pairs(okP and type(plans) == "table" and plans or {}) do
            vise.log("VCL|BUILD|LAYOUT|" .. tostring(id) .. "|" .. tostring(text))
        end
        local status = {}
        for id, text in pairs(okP and type(plans) == "table" and plans or {}) do
            status[tostring(id)] = (Buildings.get(tostring(id)) and "applied" or "unknown") .. "|" .. tostring(text)
        end
        for _, pb in ipairs(problems or {}) do
            local sent = okP and type(plans) == "table" and plans[pb.building] or ""
            status[tostring(pb.building)] = "refused|" .. tostring(pb.code) .. "|" .. tostring(sent)
        end
        -- Written at every start, even empty: a report about a layout that is gone must not stay.
        if vise.storage and vise.storage.set then pcall(vise.storage.set, "vcl_buildings_status" .. (trial and "_trial" or ""), status) end
        for _, pb in ipairs(problems or {}) do
            vise.log("VCL|BUILD|REFUSED|" .. tostring(pb.building) .. "|" .. tostring(pb.code) .. "|default layout kept")
        end
    else
        vise.log("VCL|BUILD|ERROR|" .. tostring(list))
    end
end

-- The remote homes: kept by VISE for this script, outside the save games (like the layouts): the same homes exist
-- in every save, and each save says which ones it owns. A home that fails the catalog's checks is left out.
local remoteList = {}
local okMethods, Methods = pcall(require, "vcl_methods")
-- Trial mode has its own list: a home made while trying never shows up in the real game.
local remoteKey = trial and "vcl_remote_trial" or "vcl_remote"
if okRemote then
    local okS, stored = pcall(function() return vise.storage and vise.storage.get and vise.storage.get(remoteKey) or nil end)
    local okL, list, dropped = pcall(Remote.read, okS and stored or nil)
    if okL then
        local okM, merged, refused = pcall(Remote.merge, catalog, list, Core.check_catalog)
        if okM then
            catalog = merged
            for _, r in ipairs(refused) do
                local _, i = Remote.find(list, r.n)
                if i then table.remove(list, i) end
                vise.log("VCL|REMOTE|REFUSED|" .. tostring(r.n) .. "|" .. tostring(r.why))
            end
            remoteList = list
        else
            vise.log("VCL|REMOTE|ERROR|merge|" .. tostring(merged))
        end
        for _, d in ipairs(dropped or {}) do
            vise.log("VCL|REMOTE|DROPPED|" .. tostring(d.n) .. "|" .. tostring(d.code))
        end
        vise.log("VCL|REMOTE|LOAD|homes=" .. #remoteList .. "|dropped=" .. #(dropped or {}))
    else
        vise.log("VCL|REMOTE|ERROR|read|" .. tostring(list))
    end
end

-- The villas on real plots (vcl_villa_homes): homes of the catalog like the others. From here on, all objects of VCL are counted once.
do
    local ok, list = pcall(function()
        return require("vcl_villa_homes").load(catalog, require("vcl_memory").spare("vcl_villa_plan"), { claims = claims, ports = Ports, trial = trial, log = vise.log })
    end)
    if ok and Core.check_catalog(list) then catalog = list else vise.log("VCL|VILLA|ERROR|catalog|" .. tostring(list)) end
end

local core
core = Core.new({
    catalog = catalog,
    store = Ports.store("Vice Coast Living"),
    bank = Ports.bank(),
    -- The VISE sandbox has no "os" library: no time of day, so the date is 0 for now.
    clock = function() return (os and os.time and os.time()) or 0 end,
    log = vise.log,
    on_result = function(r)
        -- Told where the player is looking: on the phone when its screen is up, on the HUD otherwise.
        local up = shown()
        Menu.announce(core, up and up.ui or UI, r)
        if furnish then
            local ok, err = pcall(furnish.on_result, r)
            if not ok then vise.log("VCL|INT|ERROR|on_result|" .. tostring(err)) end
        end
    end,
})

-- Messages go where the player is looking: on the phone while our app is up, on the HUD otherwise. (Both draw
-- with the same budget of pieces per frame: a HUD message over the phone app would lose letters.)
local function tell(s)
    local up = shown()
    if up then up.ui.notify(s) else UI.notify(s) end
end

local tool = BankTool.new(Ports.bank(), vise.log, function(s) UI.notify(s) end)

-- Rentals: tenants and rent for the homes the player owns. A tenant never moves in while the player stands inside.
-- The rental life (vcl_life: tenants, wishes, repairs by hand, wear, value). Under pcall: without it, rentals and
-- incidents run as they did before it.
local okLife, Life = pcall(require, "vcl_life")
if not okLife then vise.log("VCL|LIFE|ERROR|load|" .. tostring(Life)) end
local life = nil
local rentalsOpts = okLife and Life.rentals_opts(function() return life end) or {}
rentalsOpts.core, rentalsOpts.log = core, vise.log
rentalsOpts.notify = function(s) if life then life.notify(s) else tell(s) end end
rentalsOpts.inside = function(id) return furnish ~= nil and furnish.where() == id end
local rentals = Rentals.new(rentalsOpts)

-- Why a door stays shut, told to the player. Used by our own doors module and by another script's door ("vcl.door" event).
local function explain(id, why)
    local e = core.index[id]
    local name = e and e.name or "This home"
    local lease = rentals:status(id)
    if lease and lease.state == "let" then
        UI.notify(name .. " is rented to " .. lease.tenant .. (life and life.pages
            and ". Ask to come over from the app: Estate, Tenants." or ". End the lease from your phone to get in."))
    elseif why == "locked" then
        UI.notify(name .. " is locked. Press " .. (Buildings.BUILDER and "O" or "M") .. " and open its page to unlock it.")
    else
        UI.notify(name .. " is not yours. Press " .. (Buildings.BUILDER and "O" or "M") .. " and open its page to buy it.")
    end
end

local world = Ports.world()

-- Incidents in the homes that are let: reported on the phone, repaired by a contractor or on site.
local function toEntrance(id)
    local e = core.index[id] and core.index[id].entry
    local ok, me = pcall(world.player)
    if type(e) ~= "table" or not ok or type(me) ~= "table" or type(me.x) ~= "number" then return nil end
    local dx, dy, dz = me.x - e.x, me.y - e.y, me.z - (e.z or me.z)
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end
if okLife then
    local ok, res = pcall(Life.new, { core = core, rentals = rentals, log = vise.log, notify = tell, slots = Ports.home_slots(), distance = toEntrance })
    if ok then life = res else vise.log("VCL|LIFE|ERROR|start|" .. tostring(res)) end
end
local incidents = life and life.incidents
    or Incidents.new({ core = core, rentals = rentals, log = vise.log, notify = tell, distance = toEntrance })
local function seen()
    rentals:seen()
    if life then life:seen() else incidents:seen() end
end
local doors = Doors.new({ world = world, log = vise.log, on_refuse = explain,
    ours = function(handle) return life ~= nil and life.people ~= nil and life.people:ours(handle) end })

-- One icon per property on the map.
local map = require("vcl_map").new({ map = Ports.map(), log = vise.log })
local mapHad = {}
local function mapRows()
    local rows, had = {}, mapHad
    mapHad = {}
    for _, c in ipairs(core.catalog) do             -- (the homes of the menu that have a place, without its prices and its words)
        local e = core.index[c.id]
        local p = e and e.entry
        if type(p) == "table" and not mapHad[c.id] then
            local row, owned = had[c.id], core.state.owned[c.id] ~= nil
            if not (row and row.name == c.name and row.owned == owned and row.x == p.x and row.y == p.y and row.z == p.z) then
                row = { id = c.id, name = c.name, owned = owned, x = p.x, y = p.y, z = p.z }
            end
            mapHad[c.id], rows[#rows + 1] = row, row
        end
    end
    return rows
end

-- VCL Interiors: furniture in the properties the player owns. Started under pcall on purpose.
local homeStands = nil      -- set with the remote homes, further down: one of them stands at a time
-- The line and the key (E) of an inner door, then of a seat, a bed or a light: the passage out of a home first, then a
-- door, then the rest. One press serves one of them.
local remote, remoteHint, remoteCurtain = nil, nil, 0
local travel = Ports.travel()
-- The prompts (vcl_prompt). native = true: the game's own ones are tried first.
local prompt, promptPort, doorAt = nil, nil, nil
do
    local ok, err = pcall(function()
        promptPort = require("vcl_prompt_port").new()
        prompt = require("vcl_prompt").new({ port = promptPort, native = false, fit = UI.fit, log = vise.log })
    end)
    if not ok then prompt = nil vise.log("VCL|PROMPT|ERROR|load|" .. tostring(err)) end
end
local rawPressed = travel.pressed                   -- E or Y itself, without the game's prompt
local function heard(port) if prompt then prompt:share(port) end return port end
heard(travel)
-- The front door that opens (vcl_entry). Without it, or when the player chose so, the short fade.
local okEntry, Entry = pcall(require, "vcl_entry")
local entryPort, entry, passagePrefs = nil, nil, Ports.prefs("vcl_passage")
if okEntry then
    entryPort = Ports.entry()
    entry = Entry.new({ port = entryPort, doors = require("vcl_memory").spare("vcl_doors_data"), log = vise.log, on = function() return passagePrefs.get("fade") ~= true end })
else
    vise.log("VCL|ENTRY|ERROR|load|" .. tostring(Entry))
end
local doorHint, livingHint, living, rooms = nil, nil, nil, nil
local telly = { none = {} } -- the televisions (vcl_tv): .tv, .hint, .gen
-- What he does at a wall: the light switches (vcl_switch) and the blinds (vcl_blinds). hints[name] = { text, more, x, y, z }
-- The fridge (vcl_fridge: telly.fridge) takes the key by the same rule: the nearest has it.
local wall = { hints = {}, names = { "switch", "blinds" }, keys = { "switch", "blinds", "fridge" } }
function wall.at(n) if n == "fridge" then return telly.fridge end return wall[n] end
function wall.active()
    for _, n in ipairs(wall.keys) do local m = wall.at(n) if m and m:active() then return true end end
    return false
end
function wall.key()
    for _, n in ipairs(wall.keys) do local m = wall.at(n) if m and m:has_key() then return true end end
    return false
end
-- How much they want the key where he stands, but for one of them.
function wall.cost(x, y, z, h, but)
    local best = nil
    for _, n in ipairs(wall.keys) do
        local m = n ~= but and wall.at(n) or nil
        local c = m and m:cost(x, y, z, h) or nil
        if c and (not best or c < best) then best = c end
    end
    return best
end
function wall.hint() return wall.hints.switch or wall.hints.blinds end
local trialTools = nil      -- trial mode only: vcl_trial_tools
local lifeHints = {}        -- "hand" (a work on the spot), "people" (somebody to talk to)
local busyUI
do
    local ok, res = pcall(function()
        return require("vcl_interiors_app").start({
            core = core, catalog = catalog, UI = UI, ports = Ports,
            data = require("vcl_furniture_data"), log = vise.log, claims = claims,
            standing = function(id) return homeStands == nil or homeStands(id) end,
            unsteady = function() return shown() ~= nil or (remote ~= nil and remote.job ~= nil) end,
            typing = not Buildings.BUILDER,
            door_pressed = function() return travel.pressed() end,
            door_hint = function(text, x, y, z, more) doorHint, doorAt = text, x and { x, y, z, more = more } or nil end,
            -- Which of its inner doors are locked: kept with the home.
            door_locks = {
                load = function(id) return core:get_data(id, "locks") end,
                save = function(id, text) return core:set_data(id, "locks", text) end,
            },
            door_busy = function()
                return busyUI() or remoteHint ~= nil or (remote ~= nil and remote.job ~= nil)
                    or (living ~= nil and (living:active() or living:switch_ahead())) or wall.active()
            end,
            -- Which way he looks, and what else E would serve there: a door leaves the key to what is nearer.
            door_facing = function() return (select(4, travel.where())) end,
            door_other = function(x, y, z, h)
                local best, other = living and living:_look(x, y, z, h), wall.cost(x, y, z, h)
                if best and (not other or best.cost < other) then other = best.cost end
                local t = telly.tv and telly.tv:_look(x, y, z, h, false)
                if t and (not other or t.cost < other) then other = t.cost end
                -- Somebody to talk to comes before a door more than a step away.
                for _, q in ipairs(life and life.people and life.people:present((furnish.where())) or {}) do
                    if q.x and (q.x - x) ^ 2 + (q.y - y) ^ 2 < 3.6 then other = math.min(other or 1.5, 1.5) end
                end
                return other
            end,
            door_people = function(id) return life and life.people and life.people:present(id) or nil end,
        })
    end)
    if ok then furnish = res else vise.log("VCL|INT|START_ERROR|" .. tostring(res)) end
end

-- Remote homes in the game: the passage (E at the door), and the "Homes at doors" page of the menus.
local sitePublish = nil     -- set further down: tells VCL Studio how homes are made in each building
-- True only when VISE really keeps the list.
local function remoteSave()
    local ok = Ports.keep(remoteKey, Remote.write(remoteList))
    if sitePublish then pcall(sitePublish) end
    vise.log("VCL|REMOTE|SAVE|homes=" .. #remoteList .. "|" .. tostring(ok))
    return ok
end
-- A new home VISE does not keep would be gone at the next start: it is not made at all, so it cannot be bought.
local unkept = { text = "VCL cannot write its file on the disk: no home was created. Nothing was taken." }
function unkept.undo(h)
    local id = Remote.id(h)
    core:drop(id)
    if furnish and furnish.forget then furnish.forget(id) end
    Remote.remove(remoteList, h.n)
    if sitePublish then pcall(sitePublish) end
    vise.log("VCL|REMOTE|CREATE|not kept|" .. id)
end
local function accessNow() return core:access() end
-- (asked at every tick: the row of a home is made again only when something in it changed, and the list when a row did)
local homeRows = { list = {}, by = {} }
local function remoteHomes()
    local rows, n = homeRows.list, 0
    for _, h in ipairs(remoteList) do
        local id = Remote.id(h)
        if core.index[id] then
            local p = core.state.owned[id]
            local held = p ~= nil and core:hold(id) ~= nil
            local out = held and not core:pass(id)
            local state = (p and 1 or 0) + (held and 2 or 0) + (out and 4 or 0) + (p and p.locked and 8 or 0) + (h.unseen and 16 or 0)
            local had, row = homeRows.by[id], nil
            if had and had.state == state and had.row.home == h and had.row.name == h.name then
                row = had.row
            else
                had = { state = state, row = { id = id, home = h, name = h.name, may = true, verb = p and "Enter" or "Visit", badge = p ~= nil,
                    reach = h.unseen and Remote.ADOPT or nil } }
                row = had.row
                homeRows.by[id] = had
            end
            if out then
                row.may, row.evict, row.why, row.note = false, true, "rented", h.name .. " is rented"
            elseif held then
                row.verb = "Visit"              -- the tenant expects him, whatever the lock says
            elseif p and p.locked then
                row.may, row.why, row.note = false, "locked", h.name .. " is locked"
            end
            n = n + 1
            if rows[n] ~= row then
                if rows == homeRows.list then rows = table.move(rows, 1, n - 1, 1, {}) end      -- (whoever has the other one keeps it as it was)
                rows[n] = row
            end
        end
    end
    if #rows > n then rows = table.move(rows, 1, n, 1, {}) end
    if rows ~= homeRows.list then
        local by = {}
        for _, row in ipairs(rows) do by[row.id] = homeRows.by[row.id] end
        homeRows.list, homeRows.by = rows, by
    end
    return rows
end
function busyUI()
    return (UI.busy ~= nil and UI.busy() == true) or shown() ~= nil
        or (furnish ~= nil and furnish.busy ~= nil and furnish.busy() == true)
end
if okRemote and okRemoteRt then
    remote = RemoteRuntime.new({
        travel = travel, props = Ports.props(), homes = remoteHomes, log = vise.log, claims = claims, entry = entry,
        late = { get = function() return vise.storage.get(trial and "vcl_remote_late_trial" or "vcl_remote_late") end,
            set = function(list) vise.storage.set(trial and "vcl_remote_late_trial" or "vcl_remote_late", list) end },
        walls = function(id)            -- its partitions, so that every room of it has its own light
            local arch = furnish and furnish.architect
            if not arch then return nil, 0 end
            local list = arch:walls(id)
            return list, arch:version(id) .. "|" .. #list
        end,
        walls_version = function(id)    -- the same version, without the walls: asked at every tick
            local arch = furnish and furnish.architect
            return arch and arch:version(id) .. "|" .. arch:wall_count(id) or 0
        end,
        things = function(id)           -- what its furniture says of each room, for the lights
            if not furnish then return nil end
            local e = core.index[id]
            local out = {}
            for _, it in ipairs(e and e.frame and furnish.interiors:list(id) or {}) do
                local kind = Lighting.kind(it.model)
                if kind then
                    local x, y, _, a = G.to_local(e.frame, it.x, it.y, it.z, it.h or 0)
                    out[#out + 1] = { x, y, kind, math.deg(a) }
                end
            end
            return out
        end,
        level = function(id, x, y, room) return rooms and rooms:level(id, x, y, room) or 1 end,
        level_version = function(id) return rooms and rooms:version(id) or 0 end,
        tone = function(id) if wall.switch and core:owns(id) then return wall.switch:tone(id) end end,
        sunlight = function(id) return wall.blinds and wall.blinds:daylight(id) or 1 end,
        hour = function() return travel.hour() end,
        -- (the free view of the edit mode holds him too)
        seated = function() return living ~= nil and living:active() or furnish ~= nil and furnish.direct ~= nil and furnish.direct:locked() end,
        pressed = function()
            return travel.pressed() and not busyUI() and not (living and living:active()) and not (life and life.hand and life.hand:active()) and not wall.active()
        end,
        hint = function(text) remoteHint = text end,
        -- What else E would serve where he stands, and how near: the way out gives way to it.
        other = function(x, y, z, h)
            if living and living:active() or wall.active() then return 0 end
            local cost = furnish and furnish.inner_doors and furnish.inner_doors:near(x, y, z, h) or nil
            local near = wall.cost(x, y, z, h)
            if near and (not cost or near < cost) then cost = near end
            local best = living and living:_look(x, y, z, h)
            if best and (not cost or best.cost < cost) then cost = best.cost end
            return cost
        end,
        curtain = function(a) remoteCurtain = a end,
        notify = function(text) UI.notify(text) end,
        explain = function(id, why) explain(id, why) end,
        arrive = function(row, x, y, z, hd)
            local h = row.home
            if not h.unseen then return end
            local x0, y0, z0, h0 = h.x, h.y, h.z, h.heading
            local _, how = Remote.adopt(remoteList, h.n, { x = x, y = y, z = z, heading = hd })
            if how == "moved" then
                local okR, why = core:replace(Remote.definition(h))
                if not okR then
                    h.x, h.y, h.z, h.heading = x0, y0, z0, h0
                    how = "kept (" .. tostring(why) .. ")"
                elseif furnish and furnish.refresh then
                    furnish.refresh(row.id)
                end
            end
            vise.log(string.format("VCL|REMOTE|ADOPT|%s|%s|%.2f|%.2f|%.2f|%.3f", row.id, tostring(how), h.x, h.y, h.z, h.heading))
            remoteSave()            -- (refused: the door is opened once more after the next start)
        end,
        emit = function(name, payload)
            if telly.heap and name == "vcl.remote" then telly.heap:moment(payload.inside and "inside" or "outside") end
            if vise.events and vise.events.emit then vise.events.emit(name, payload) end
        end,
    })
    homeStands = function(id)
        if telly.villas and telly.villas:is(id) then return telly.villas:standing(id) end
        return remote:standing(id)
    end
    -- The fade and the line at the door, drawn every frame (calls seen working in game: rect, text).
    local TRIAL, TRIAL_TEXT, frame = { 255, 150, 60, 0.92 }, { size = 16, face = "bold", color = { 24, 12, 44, 1 } }, {}
    pcall(UI.hud, function(dt)
        local D = UI.draw
        if not D or not D.rect then return end
        local W, H = D.width(), D.height()
        -- Under every text of ours: the picture of a TV lies on its glass.
        if telly.tv and remoteCurtain < 0.05 then telly.tv:draw(D) end
        if not settingsRead and not busyUI() then
            D.rect(W / 2 - 310, 58, 620, 34, { 255, 92, 92, 0.92 })
            UI.text("VCL CANNOT READ ITS SETTINGS FILE   buying is off", W / 2 - 290, 66,
                { size = 16, face = "bold", color = { 24, 12, 44, 1 } })
        end
        -- While a promotional shot is filmed (vcl_cinema), and only then: "all" nothing of ours, "prompts" they stay.
        local hush = telly.cinema and telly.cinema:hud(D) or nil
        if trial and not busyUI() and not hush then
            -- Always on screen in trial mode: it must never be taken for the real game.
            D.rect(W / 2 - 250, 58, 500, 34, TRIAL)
            local text = D.text or UI.text          -- (the library's own, without its copy of the options)
            text("VCL TRIAL MODE   simulated bank, separate save", W / 2 - 232, 66, TRIAL_TEXT)
        end
        if remoteCurtain > 0.01 then D.rect(0, 0, W, H, { 0, 0, 0, remoteCurtain }) end
        local line = remoteHint or doorHint or lifeHints.hand or lifeHints.people or lifeHints.garage or livingHint or telly.cold or telly.hint
        local there = wall.hint()
        if there and not line then line = there[1] else there = nil end
        -- The place of what the line speaks of, in the same order; the vcl_prompt draws it all.
        local clear = remoteCurtain < 0.05 and not busyUI() and hush ~= "all"
        local x, y, z = nil, nil, nil
        if remoteHint then if remote and remote.at then x, y, z = remote.at[1], remote.at[2], remote.at[3] end
        elseif doorHint then if doorAt then x, y, z = doorAt[1], doorAt[2], doorAt[3] end
        elseif lifeHints.hand then x, y, z = life.hand:spot()
        elseif lifeHints.people then x, y, z = life.people:spot()
        elseif lifeHints.garage then x, y, z = telly.garage_at[1], telly.garage_at[2], telly.garage_at[3]
        elseif livingHint then x, y, z = living:spot()
        elseif there then x, y, z = there[3], there[4], there[5]
        elseif telly.cold then if telly.cold_at then x, y, z = telly.cold_at[1], telly.cold_at[2], telly.cold_at[3] end
        elseif telly.at then x, y, z = telly.at[1], telly.at[2], telly.at[3] end
        local bar = clear and life and life.hand and life.hand:bar() or nil
        -- (one table for all the frames, written where something changed)
        local said, more = clear and line or nil, clear and (there and there[2] or line == doorHint and doorAt and doorAt.more or line == telly.cold and telly.cold_more or line == telly.hint and telly.more) or nil
        local near = clear and living and living:around() or nil
        if frame.line ~= said then frame.line = said end
        if frame.more ~= more then frame.more = more end
        if frame.x ~= x then frame.x = x end
        if frame.y ~= y then frame.y = y end
        if frame.z ~= z then frame.z = z end
        if frame.near ~= near then frame.near = near end
        if frame.share ~= (bar and bar.share) then frame.share = bar and bar.share end
        if telly.signs and clear and not bar then pcall(telly.signs.draw, telly.signs, D, dt) end        -- (under the prompt)
        local drawn = prompt ~= nil and prompt:frame(D, dt, frame)
        if clear and bar and (not drawn or not line) then life.hand:draw(D) end
        if clear and line and not drawn then UI.text(line, W / 2 - #line * 5, H - 205, { size = 18, face = "bold" }) end
    end)
end
-- Homes that stand where no door is (made before that was refused): found when a save is loaded, never moved without the
-- player's word. misplaced.list: { { h = home, why = "roof" | "wall" } }
local misplaced = { list = {} }
function misplaced.leaf(x, y, z)
    local okE, E = pcall(require, "vcl_entry")
    local okL, data = pcall(require, "vcl_doors_data")
    if not (okE and okL) then return nil end
    local ok, leaf = pcall(E.nearby, data, x, y, z - 1)
    return ok and leaf or nil
end
function misplaced.look()
    misplaced.list = {}
    for _, h in ipairs(remoteList) do
        -- (the door leaves of the map are 0.1 MiB: looked up only for a home that may be misplaced)
        local ok, why = pcall(Methods.misplaced, h, not (h.place or h.site) and misplaced.leaf(h.x, h.y, h.z) or nil, Buildings)
        if ok and why then
            misplaced.list[#misplaced.list + 1] = { h = h, why = why }
            vise.log(string.format("VCL|REMOTE|MISPLACED|%s|%s|%.2f|%.2f|%.2f", Remote.id(h), why, h.x, h.y, h.z))
        end
    end
    return misplaced.list
end
-- The nearest true door nobody uses: looked for when the player asks, not before.
function misplaced.target(h)
    local taken = {}
    for _, e in ipairs(core.catalog) do
        if e.id ~= Remote.id(h) and type(e.entry) == "table" and e.entry.x then taken[#taken + 1] = e.entry end
    end
    for _, o in ipairs(remoteList) do if o ~= h then taken[#taken + 1] = o end end
    local ok, to = pcall(Methods.way_out, h, Buildings, taken)
    return ok and to or nil
end
function misplaced.move(ui, h, to)
    if misplaced.holds(h) then return ui.notify("Leave the home first.") end
    local id = Remote.id(h)
    local stays = core:owns(id) and (telly.garage and telly.garage:stays(id) or telly.private_lift and telly.private_lift:stays(id))
    if stays then return ui.notify(stays) end
    local moved, undo = Remote.move(remoteList, h.n, to.spot, to.site)
    if not moved then return ui.notify(undo == "too_close" and "There is already a home at that door. Nothing was moved." or "This home cannot be moved there. Nothing was changed.") end
    local ok, why = core:replace(Remote.definition(h))
    if not ok then
        undo()
        vise.log("VCL|REMOTE|MOVE|refused|" .. id .. "|" .. tostring(why))
        return ui.notify("This home cannot be moved right now. Try again in a moment.")
    end
    -- The save that owns it keeps its own word on where it is (Remote.reconcile): told at once.
    if core:owns(id) then
        local okK, whyK = core:set_data(id, Remote.KEEP_KEY, Remote.pack(h))
        if not okK then
            undo()
            core:replace(Remote.definition(h))
            vise.log("VCL|REMOTE|MOVE|refused|" .. id .. "|save|" .. tostring(whyK))
            return ui.notify("This home cannot be moved right now. Try again in a moment.")
        end
    end
    if furnish and furnish.refresh then pcall(furnish.refresh, id) end
    remoteSave()
    if telly.parking then telly.parking:changed() end       -- (another door, another parking)
    misplaced.look()
    pcall(world.waypoint, h.x, h.y, h.z)
    vise.log(string.format("VCL|REMOTE|MOVE|%s|%s|door=%d|%.2f|%.2f|%.2f|%.3f", id, to.site, to.door, h.x, h.y, h.z, h.heading))
    if ui.close_all then ui.close_all() end
    ui.notify(h.name .. " has a real door now. GPS set. Save your game to keep it.")
end
-- One row per such home, at the top of the page of the homes at doors.
function misplaced.rows(ui)
    local rows = {}
    for _, m in ipairs(misplaced.list) do
        local h = m.h
        if core.index[Remote.id(h)] then
            rows[#rows + 1] = ui.action(h.name .. ": move it to a real door", function()
                local to = misplaced.target(h)
                if not to then return ui.notify("No free door is known near this home. Sell it, or keep it where it is.") end
                ui.confirm("Move " .. h.name .. "?", string.format("It stands %s. New door: %s, %s, %d m away. Its room, finish, furniture and lease stay the same.",
                    m.why == "roof" and "on a roof, where there is no door" or "against a wall, where there is no door", to.name,
                    to.kind == "lobby" and "in the lobby" or to.kind == "street" and "on the street" or "upstairs", math.max(1, math.floor(to.metres + 0.5))),
                    function(yes) if yes then misplaced.move(ui, h, to) end end)
            end)
        end
    end
    return rows
end
-- A new home at the true door the player stands at.
local function remoteCreate(ui, preset)
    local okW, x, y, z, hd = pcall(travel.where)
    if not okW or type(x) ~= "number" then return ui.notify("Your position is unknown right now. Try again in a moment.") end
    -- Only at a true door (vcl_methods.true_door): one the map files or the game know, never a roof nor a bare wall.
    local okD, found = pcall(world.doors, x, y, z, 3)
    local okT, at, whyT = pcall(Methods.true_door, { x = x, y = y, z = z, heading = hd, found = okD and found or nil,
        leaf = misplaced.leaf(x, y, z), buildings = Buildings })
    if not okT or not at then
        vise.log(string.format("VCL|REMOTE|CREATE|refused|%s|%.2f|%.2f|%.2f", okT and "no door: " .. tostring(whyT) or tostring(at), x, y, z))
        -- The menu is closed first: a message under an open list cannot be read (seen in game).
        if ui.close_all then ui.close_all() end
        return ui.notify(okT and Methods.NO_DOOR[whyT] or "Homes cannot be created right now. Try again in a moment.")
    end
    local heading = at.heading
    local h, why = Remote.create(remoteList, { x = x, y = y, z = z, heading = heading },
        { w = preset.w, d = preset.d, door = at.id and Doors.clean_id(at.id) or nil, site = at.site,
            finish = Remote.NEW })
    if not h then
        vise.log("VCL|REMOTE|CREATE|refused|" .. tostring(why))
        return ui.notify(why == "too_close" and "There is already a home at this door. Choose another door."
            or why == "full" and "No more homes can be created (" .. Remote.MAX .. " at most). Remove one first."
            or "A home cannot be created here. Try another place.")
    end
    Remote.rename(remoteList, h.n, preset.label .. " " .. h.n)
    local okA, whyA = core:add(Remote.definition(h))
    if not okA then
        Remote.remove(remoteList, h.n)
        vise.log("VCL|REMOTE|CREATE|refused|" .. tostring(whyA))
        return ui.notify(string.find(tostring(whyA), "door closer", 1, true) and "This door already belongs to another home. Choose another door."
            or "A home cannot be created here. Try another place.")
    end
    if furnish and furnish.add then furnish.add(Remote.id(h)) end
    if not remoteSave() then unkept.undo(h) return ui.notify(unkept.text) end
    vise.log(string.format("VCL|REMOTE|CREATE|%s|%.2f|%.2f|%.2f|%.3f|%gx%g|door=%s|at=%.2f", Remote.id(h), h.x, h.y, h.z,
        h.heading, h.w, h.d, tostring(h.door) .. "|" .. at.how, at.far or 0))
    ui.notify(h.name .. " created. Press E at the door to visit it. To buy it: its page in the menu.")
    if ui.close_all then ui.close_all() end
end
-- A home on open ground: the room itself stands before the player, he walks in by its own door.
local function remoteCreateHere(ui, preset)
    if not (remote and core.ready) then return ui.notify("Homes cannot be created right now. Try again in a moment.") end
    local x, y, z, heading = travel.where()
    if ui.close_all then ui.close_all() end
    if not x or remote.inside then return ui.notify("Stand outside, on foot, facing the free ground.") end
    local high = Buildings.above_street(x, y, z - 1)
    if high and high > Buildings.HIGH then
        vise.log(string.format("VCL|PLOT|REFUSED|roof|%.2f|%.2f|%.2f|%.1f above the street", x, y, z, high))
        return ui.notify("This is a roof or a deck. A home needs the ground of the street.")
    end
    local okP, Plot = pcall(require, "vcl_plot")
    if not okP then return ui.notify("Homes cannot be created right now. Try again in a moment.") end
    local taken = {}
    for _, h in ipairs(remoteList) do
        if h.place == "site" then
            local f = Remote.shell_frame(h)
            taken[#taken + 1] = { x = f.x, y = f.y, z = Remote.floor(h), heading = f.heading or h.heading, w = h.w, d = h.d }
        end
    end
    local okC, spot, why, place = pcall(Plot.check, Ports.props().ray, { x = x, y = y, z = z, heading = heading }, preset.w, preset.d, Remote.SITE_AHEAD, taken)
    if not okC then
        vise.log("VCL|PLOT|ERROR|" .. tostring(spot))
        return ui.notify("The ground cannot be read here. Move a few steps, then try again.")
    end
    if not spot then
        vise.log("VCL|PLOT|REFUSED|" .. tostring(why) .. "|" .. tostring(place))
        return ui.notify(Plot.say(why, place))
    end
    local h, code = Remote.create(remoteList, spot, { w = preset.w, d = preset.d, place = "site", finish = preset.finish, sale = preset.sale })
    if not h then
        return ui.notify(code == "too_close" and "There is already a home here. Move further away."
            or code == "full" and "No more homes can be created (" .. Remote.MAX .. " at most). Remove one first." or "A home cannot be created here. Try another place.")
    end
    Remote.rename(remoteList, h.n, preset.name or ((preset.label or "Home") .. " " .. h.n))
    local okA, whyA = core:add(Remote.definition(h))
    if not okA then
        Remote.remove(remoteList, h.n)
        vise.log("VCL|PLOT|REFUSED|catalog|" .. tostring(whyA))
        return ui.notify("Another home is too close. Move further away.")
    end
    if furnish and furnish.add then furnish.add(Remote.id(h)) end
    if not remoteSave() then unkept.undo(h) return ui.notify(unkept.text) end
    vise.log(string.format("VCL|PLOT|CREATE|%s|%.2f|%.2f|%.2f|%.3f|%gx%g|ground=%.2f..%.2f", Remote.id(h), h.x, h.y, h.z,
        h.heading, h.w, h.d, spot.low, spot.high))
    ui.notify(h.name .. " stands before you. Press E at its door to visit it.")
end
-- A new home at a door of a surveyed building, from the list, without being there: its door is the point the map
-- files give, until the player stands there and opens it for the first time (see Remote.adopt).
-- Returns the home, its spot and its building; or nil and why: "not_ready", "bad_door", what Remote.create says
-- ("too_close", "full", ...), "door_taken" (the door belongs to another property), or "not_kept" (VISE cannot write it).
local function remoteMakeAt(site, n, room)
    if not (remote and core.ready and okMethods) then return nil, "not_ready" end
    local b = Buildings.get(site)
    local spot = b and Methods.spot(b, n) or nil
    if not spot then return nil, "bad_door" end
    if not Buildings.reachable(site) then return nil, "no_way" end      -- no way in from the street is known
    local h, why = Remote.create(remoteList, spot, { w = room.w, d = room.d, site = site, unseen = true,
        finish = room.finish or Remote.NEW, sale = room.sale })
    if not h then
        vise.log("VCL|REMOTE|CREATE_AT|refused|" .. tostring(site) .. "|" .. tostring(why))
        return nil, why
    end
    Remote.rename(remoteList, h.n, room.name or ((room.label or "Home") .. " " .. h.n))
    local okA, whyA = core:add(Remote.definition(h))
    if not okA then
        Remote.remove(remoteList, h.n)
        vise.log("VCL|REMOTE|CREATE_AT|refused|" .. tostring(site) .. "|" .. tostring(whyA))
        return nil, string.find(tostring(whyA), "door closer", 1, true) and "door_taken" or "catalog"
    end
    if furnish and furnish.add then furnish.add(Remote.id(h)) end
    if not remoteSave() then unkept.undo(h) return nil, "not_kept" end
    vise.log(string.format("VCL|REMOTE|CREATE_AT|%s|%s|door=%d|%.2f|%.2f|%.2f|%.3f|%gx%g", Remote.id(h), tostring(site), n,
        h.x, h.y, h.z, h.heading, h.w, h.d))
    return h, spot, b
end
local function remoteCreateAt(ui, site, n, preset)
    local h, spot, b = remoteMakeAt(site, n, preset)
    if not h then
        local why = spot
        return ui.notify(why == "not_ready" and "Homes cannot be created right now. Try again in a moment."
            or why == "bad_door" and "This door is not known well enough. Choose another one, or go there and create the home in front of it."
            or why == "no_way" and "No way to this door from the street is known. Choose another door."
            or why == "too_close" and "There is already a home at this door. Choose another door."
            or why == "full" and "No more homes can be created (" .. Remote.MAX .. " at most). Remove one first."
            or why == "door_taken" and "This door already belongs to another home. Choose another door."
            or why == "not_kept" and unkept.text
            or "A home cannot be created at this door. Choose another door.")
    end
    local okW = pcall(Ports.world().waypoint, spot.x, spot.y, spot.z)
    if ui.close_all then ui.close_all() end
    ui.notify(h.name .. " created at " .. tostring(b.name) .. (okW and ". GPS set: press E at its door." or ". Press E at its door."))
end

-- Is the player in the room of this home, or in its place? Also before the first look of the passage (a save made inside
-- was just loaded): asked of the game, never guessed.
local function remoteHolds(h)
    if not remote then return false end
    if remote.inside == Remote.id(h) or (remote.job and remote.job.id == Remote.id(h)) then return true end
    local ok, x, y, z = pcall(travel.where)
    if not ok or type(x) ~= "number" then return false end
    return require("vcl_shell").inside(Remote.shell_frame(h), h.w, h.d, x, y, z, 1.0)
end

misplaced.holds = remoteHolds
-- New sizes for the room of a home nobody owns in this save: its price follows its size. Returns true, or false
-- and why: "inside" (the player stands in it), "owned", "not_kept" (VISE cannot write it), or what the room or the catalog
-- refused.
local function remoteResize(h, w, d)
    local id = Remote.id(h)
    if remoteHolds(h) then return false, "inside" end
    if core:owns(id) then return false, "owned" end
    local w0, d0 = h.w, h.d
    local okS, whyS = Remote.resize(remoteList, h.n, w, d)
    if not okS then return false, whyS end
    local ok, why = core:replace(Remote.definition(h))
    if not ok then
        h.w, h.d = w0, d0
        vise.log("VCL|REMOTE|RESIZE|refused|" .. tostring(why))
        return false, "catalog"
    end
    if not remoteSave() then                    -- the price follows the size: both stay what they are on the disk
        h.w, h.d = w0, d0
        core:replace(Remote.definition(h))
        return false, "not_kept"
    end
    if furnish and furnish.refresh then furnish.refresh(id) end
    vise.log(string.format("VCL|REMOTE|RESIZE|%s|%gx%g", id, h.w, h.d))
    return true
end

-- What the room of a home at a door is made of (vcl_finishes). Its owner may change it, whenever he likes: the price
-- stays. When he stands in it, the room is made again behind the curtain (vcl_remote_runtime).
local looks = {}
local function lookHome(id)
    local n = okRemote and Remote.number(id)
    return n and Remote.find(remoteList, n) or nil
end
function looks.can(id) return lookHome(id) ~= nil end
function looks.get(id)
    local h = lookHome(id)
    return h and h.finish or nil
end
function looks.size(id)
    local h = lookHome(id)
    if h then return h.w, h.d, h.place == "site" end
end
function looks.set(id, finish)
    local h = lookHome(id)
    if not h then return false end
    local before = h.finish
    -- The menus know nothing of windows: what they give keeps those of the home ("" takes them away).
    if type(finish) == "table" and finish.windows == nil and before and before.windows then
        local with = { windows = before.windows }
        for k, v in pairs(finish) do with[k] = v end
        finish = with
    end
    Remote.refinish(remoteList, h.n, finish)
    local ok, why = core:replace(Remote.definition(h))
    if not ok then
        Remote.refinish(remoteList, h.n, before)
        vise.log("VCL|REMOTE|FINISH|refused|" .. tostring(why))
        return false
    end
    if furnish and furnish.refresh then furnish.refresh(id) end
    remoteSave()
    vise.log("VCL|REMOTE|FINISH|" .. id .. "|" .. tostring(require("vcl_finishes").text(h.finish)))
    return true
end
if furnish then furnish.looks = looks end
-- A home at a door is only sold when the save has room for its record as well (see remoteKeep).
core.record_of = function(id)
    local h = lookHome(id)
    return h and #Remote.pack(h) + #id + #Remote.KEEP_KEY + 5 or 0
end

-- VCL Development: what the homes are worth, works ordered in them, buildings. Under pcall: without it, the rest runs on.
local development = nil
do
    local ok, res = pcall(function()
        local Development = require("vcl_development")
        local ports = Development.ports({
            core = core, furnish = function() return furnish end, home = lookHome, looks = looks,
            inside = function(id)
                local h = lookHome(id)
                if h then return remoteHolds(h) end
                return furnish ~= nil and furnish.where() == id
            end,
            allow = function(id) return life ~= nil and life.letting ~= nil and life.letting:allowed(id) end,
            changed = function(id)
                if furnish and furnish.refresh then furnish.refresh(id) end
                remoteSave()
            end,
        })
        return Development.new({ core = core, rentals = rentals, log = vise.log,
            notify = function(text) if life then life.notify(text) else tell(text) end end,
            facts = ports.facts, version = ports.version, piece = ports.piece, apply = ports.apply,
            bill = function(amount) return life and life.rules:bill(amount) or amount end,
            allow = function(id) return life ~= nil and life.letting ~= nil and life.letting:allowed(id) end,
            on_done = function(id, change, cost) if life and life.letting then life.letting:contractor_done(id, change, cost) end end,
            visited = function(id)
                local h = lookHome(id)
                return not (h and h.unseen)
            end })
    end)
    if ok then development = res else vise.log("VCL|DEV|START_ERROR|" .. tostring(res)) end
end
local function developmentRow(ui)
    if not (development and core.ready) then return nil end
    local ok, row = pcall(development.row, development, ui)
    if ok then
        development:seen()
        return row
    end
    vise.log("VCL|DEV|ERROR|page|" .. tostring(row))
    return nil
end

-- A page where the player sets the room himself (Menu.room_page): go(room) receives what a ready-made room is.
local function customRoom(ui, title, verb, start, go)
    local has, room = -1, -1
    if not trial then has, room = core.bank.balance(), core.bank.room() end
    return Menu.room_page(ui, {
        most = has >= 0 and room >= 0 and has + room or nil,
        title = title, verb = verb, start = start or Remote.DEFAULT, limits = Remote.SIZE,
        price = function(size) return Remote.price(size) end,
        room = function(w, d) return Remote.custom(w, d) end,
        refused = function(why) vise.log("VCL|REMOTE|CUSTOM|refused|" .. tostring(why)) end,
        go = go,
    })
end

-- How homes are made in each building of the page, and what can be done there from the list.
local siteMarks = {}
local marksKey = trial and "vcl_site_marks_trial" or "vcl_site_marks"
do
    local okS, stored = pcall(function() return vise.storage and vise.storage.get and vise.storage.get(marksKey) or nil end)
    if okS and type(stored) == "table" then
        for id, v in pairs(stored) do if type(id) == "string" and v == "bad" then siteMarks[id] = "bad" end end
    end
end
-- (read once for all the buildings of a page: there are hundreds of them)
local function siteFacts() return Methods.facts(remoteList, siteMarks, Buildings.main, Buildings.BUILDER) end

-- Furnished homes for sale (vcl_listings): loaded when their page is opened, when a home of this save was sold as one of
-- them, or not at all. telly.listings is what the pages read (vcl_guide_listings).
if okRemote and okMethods and furnish then
    local desk, broken, wait = nil, false, 0
    local function guarded(fn)
        local ok, a, b = pcall(fn)
        if ok then return a, b end
        vise.log("VCL|LISTINGS|ERROR|" .. tostring(a))
        return nil, "not_ready"
    end
    local function open()
        if desk or broken then return desk end
        local ok, res = pcall(function()
            return require("vcl_listings").desk({
                core = core, homes = function() return remoteList end, building = Buildings.get,
                usable = function(site) return siteMarks[site] ~= "bad" end,
                make = remoteMakeAt, saved = remoteSave,
                remove = function(id)
                    if not core:drop(id) then return end
                    if furnish.forget then furnish.forget(id) end
                    Remote.remove(remoteList, Remote.number(id))
                    remoteSave()
                end,
                interiors = furnish.interiors, architect = furnish.architect, refinish = looks.set, busy = furnish.busy,
                later = function(fn) vise.timer.after(1, function() guarded(fn) end) end,
                notify = function(text) UI.notify(text) end, log = vise.log,
            })
        end)
        if ok then desk = res else broken = true vise.log("VCL|LISTINGS|ERROR|start|" .. tostring(res)) end
        return desk
    end
    telly.listings = {
        list = function() local d = open() return d and d:list() or {} end,
        discover = function() local d = open() return d and d:discover() or {} end,
        door = function(id) local d = open() return d and d:door(id) or nil end,
        parking = function(id) return telly.parking and require("vcl_parking").promise(require("vcl_parking_sites"), require("vcl_memory").spare("vcl_parking_plan"), id) or nil end,
        buy = function(id)
            local d = open()
            if not d then return false, "not_ready" end
            return d:buy(id)
        end,
        room = function(id)             -- asked before any purchase: only a home sold with its furniture needs the desk
            if not Remote.sale(lookHome(id) or {}) then return true end
            local d = open()
            return d == nil or d:room(id)
        end,
    }
    local told = core.on_result
    core.on_result = function(r)
        if told then told(r) end
        if desk then guarded(function() desk:on_result(r) end) end
    end
    telly.listings.tick = function(dt)
        if desk then return desk:tick(dt) end
        wait = wait - dt
        if wait > 0 or broken or not core.ready then return end
        wait = 2
        for _, h in ipairs(remoteList) do
            local id = Remote.id(h)
            if core:owns(id) and (h.sale or core:get_data(id, "listing")) then open() return end
        end
    end
end
if okMethods then
    buildingsPage.where = function() return travel.where() end
    buildingsPage.decorate = function(rows)
        local facts = siteFacts()
        for _, s in ipairs(rows or {}) do
            s.method = Methods.of_building(s, facts(s))
            s.method_label = Methods.LABEL[s.method]
        end
    end
    buildingsPage.rows = function(s, ui)
        local out = {}
        local careful = Methods.warning(s.id)       -- a shop, a clinic, a prison: not a place to live
        if careful then out[1] = ui.info("Careful", careful) end
        if (s.verified and Buildings.BUILDER) or not (remote and core.ready) then return out end
        if siteMarks[s.id] == "bad" then
            out[#out + 1] = ui.action("Clear the 'not usable' mark", function()
                siteMarks[s.id] = nil
                pcall(vise.storage.set, marksKey, siteMarks)
                if sitePublish then pcall(sitePublish) end
                vise.log("VCL|SITE|MARK|" .. tostring(s.id) .. "|cleared")
                if ui.close_all then ui.close_all() end
                ui.notify(s.name .. ": mark cleared.")
            end)
            return out
        end
        for n = 1, math.min(s.doors or 0, 4) do
            local make = {}
            for _, p in ipairs(Remote.PRESETS) do
                make[#make + 1] = ui.action(string.format("%s   %g x %g m   %s", p.label, p.w, p.d,
                    Menu.money(Remote.price({ w = p.w, d = p.d }))), function() remoteCreateAt(ui, s.id, n, p) end)
            end
            make[#make + 1] = ui.submenu("Custom size", customRoom(ui, "New home: your own size", "Create this home", nil,
                function(room) remoteCreateAt(ui, s.id, n, room) end))
            out[#out + 1] = ui.submenu("Create a home at door " .. n, ui.menu("New home: which room?", make))
        end
        out[#out + 1] = ui.action("Mark as not usable", function()
            siteMarks[s.id] = "bad"
            pcall(vise.storage.set, marksKey, siteMarks)
            if sitePublish then pcall(sitePublish) end
            vise.log("VCL|SITE|MARK|" .. tostring(s.id) .. "|bad")
            if ui.close_all then ui.close_all() end
            ui.notify(s.name .. " marked as not usable.")
        end)
        return out
    end
    -- Written at start and at each change, even empty, so that nothing stale stays for VCL Studio.
    sitePublish = function()
        if not (vise.storage and vise.storage.set) then return end
        vise.storage.set(Methods.SHARED_KEY .. (trial and "_trial" or ""), Methods.report(Buildings.all(), siteFacts()))
    end
    pcall(sitePublish)
    -- One line in the log at start: how many buildings of each kind.
    local okC, c = pcall(Methods.count, Buildings.all(), siteFacts())
    if okC then
        vise.log(string.format("VCL|SITE|METHODS|physical=%d|remote=%d|unverified=%d|unsupported=%d", c.physical, c.remote,
            c.unverified, c.unsupported))
    end
end

local function remoteRows(ui)
    if not (remote and core.ready) then return {} end
    local rows = {}
    local make = {}
    for _, p in ipairs(Remote.PRESETS) do
        make[#make + 1] = ui.action(string.format("%s   %g x %g m   %s", p.label, p.w, p.d,
            Menu.money(Remote.price({ w = p.w, d = p.d }))), function() remoteCreate(ui, p) end)
    end
    make[#make + 1] = ui.submenu("Custom size", customRoom(ui, "New home: your own size", "Create this home", nil,
        function(room) remoteCreate(ui, room) end))
    if remote.inside then
        rows[#rows + 1] = ui.action("Leave this home", function()
            if ui.close_all then ui.close_all() end
            if not remote:leave() then ui.notify("You are not inside a home: there is nothing to leave.") end
        end)
    end
    for _, r in ipairs(misplaced.rows(ui)) do rows[#rows + 1] = r end
    table.insert(make, 1, ui.info("Creating is free", "You pay the price below when you buy it"))
    rows[#rows + 1] = ui.submenu("Create a home here", ui.menu("New home: which room?", make))
    if not remote.inside then
        local open = { ui.info("Where", "Flat free ground, off the road"), ui.info("Creating is free", "You pay the price below when you buy it") }
        for _, p in ipairs(Remote.PRESETS) do
            open[#open + 1] = ui.action(string.format("%s   %g x %g m   %s", p.label, p.w, p.d,
                Menu.money(Remote.price({ w = p.w, d = p.d }))), function() remoteCreateHere(ui, p) end)
        end
        open[#open + 1] = ui.submenu("Custom size", customRoom(ui, "Your own size", "Build it here", nil,
            function(room) remoteCreateHere(ui, room) end))
        open[#open + 1] = ui.submenu("With its furniture", Menu.lazy(ui, "With its furniture", function()
            local ready = { ui.info("Furniture", "It comes in when you buy the home") }
            for _, k in ipairs(require("vcl_listings").kits()) do
                local row = ui.action(string.format("%s   %g x %g m   %s", k.name, k.w, k.d, Menu.money(k.price)), function() remoteCreateHere(ui, k) end)
                row.detail = k.about
                ready[#ready + 1] = row
            end
            return ready
        end))
        rows[#rows + 1] = ui.submenu("Build a home on this ground", ui.menu("Home on open ground", open))
    end
    if entry and ui.toggle then
        rows[#rows + 1] = ui.toggle("Open doors by hand", passagePrefs.get("fade") ~= true, function(on)
            passagePrefs.set("fade", not on)
            vise.log("VCL|ENTRY|setting|" .. (on and "by hand" or "fade"))
        end)
    end
    if ui.toggle then
        rows[#rows + 1] = ui.toggle("Keep the rain out of homes", passagePrefs.get("rain") ~= true, function(on) passagePrefs.set("rain", not on) end)
    end
    for _, h in ipairs(remoteList) do
        local id = Remote.id(h)
        if core.index[id] then
            local owned = core:owns(id)
            local sub = { ui.info("Room", string.format("%g x %g m (%d m2)", h.w, h.d, math.floor(h.w * h.d + 0.5))),
                ui.info("Status", owned and "Yours" or ("For sale, " .. Menu.money(Remote.price(h)))) }
            if not owned then
                -- The room may still change while nobody owns it: its price follows its size.
                local function resize(p)
                    local ok, why = remoteResize(h, p.w, p.d)
                    if not ok then
                        return ui.notify(why == "inside" and "Leave the home first."
                            or why == "site" and "There may be no room around it: remove it and build a larger one."
                            or why == "not_kept" and "VCL cannot write its file on the disk: the size stays the same."
                            or "This room cannot be changed. Its size stays the same.")
                    end
                    ui.notify(h.name .. " is now " .. string.format("%g x %g m.", h.w, h.d))
                    if ui.close_all then ui.close_all() end
                end
                for _, p in ipairs(Remote.PRESETS) do
                    if p.w ~= h.w or p.d ~= h.d then
                        sub[#sub + 1] = ui.action(string.format("Resize: %s (%g x %g m)", p.label, p.w, p.d),
                            function() resize(p) end)
                    end
                end
                sub[#sub + 1] = ui.submenu("Custom size", customRoom(ui, h.name .. ": your own size", "Rebuild at this size", h, resize))
                sub[#sub + 1] = ui.action("Remove this home", function()
                    ui.confirm("Remove this home?", h.name .. ": its room and the line at its door disappear.", function(yes)
                        if not yes then return end
                        if remoteHolds(h) then return ui.notify("Leave the home first.") end
                        local ok, why = core:drop(id)
                        if not ok then
                            vise.log("VCL|REMOTE|REMOVE|refused|" .. id .. "|" .. tostring(why))
                            return ui.notify(why == "paying" and "You are paying for this home. Cancel the purchase on its page first." or "This home cannot be removed right now. Try again in a moment.")
                        end
                        if furnish and furnish.forget then furnish.forget(id) end
                        Remote.remove(remoteList, h.n)
                        remoteSave()
                        vise.log("VCL|REMOTE|REMOVE|" .. id)
                        ui.notify(h.name .. " removed.")
                        if ui.close_all then ui.close_all() end
                    end)
                end)
            else
                sub[#sub + 1] = ui.info("Changes", "Larger: Development, Order works. To remove it, sell it first")
            end
            rows[#rows + 1] = ui.submenu(h.name, ui.menu(h.name, sub))
        end
    end
    return { ui.submenu("Homes at doors", ui.menu("Homes at doors", rows)) }
end

-- Settings, "I started a new game": asked in a menu, done at the next tick (VISE wants it so).
local newStory = { reset = Ports.new_story() }
newStory.ask = newStory.reset and function()
    if remote and (remote.inside or remote.job) or furnish and furnish.where() then return tell("Leave the home first.") end
    if core.job then return tell("One moment: the last purchase or sale is not finished.") end
    newStory.asked = true
    local up = shown()
    if up then up.ui.close_all() else UI.close_all() end
end or nil
function newStory.run()
    newStory.asked = nil
    local ok, why = newStory.reset()
    vise.log("VCL|NEW_STORY|" .. tostring(ok) .. "|" .. tostring(why or ""))
    tell(ok and "VCL has forgotten the homes of the story played before. Save your game to keep it so."
        or "VISE could not do it right now. Nothing has changed.")
end

local sideMenu = setmetatable({}, { __mode = "v" })     -- .now: the side menu, while it is open: its key closes it again. Weak: closed, its pages go
local openIn, furnishIn = nil, nil
local function openMenu(from)
    -- (a module a tick, see vcl_memory.ready: it opens a few pictures later instead of stopping one)
    if not require("vcl_memory").ready("vcl_menu", "vcl_development_pages", "vcl_letting_pages") then
        openIn, telly.opens = 0, { telly.open_menu, from }
        return
    end
    local extra = {}
    extra[#extra + 1] = developmentRow(UI)
    for _, r in ipairs(remoteRows(UI)) do extra[#extra + 1] = r end
    if furnish then
        for _, r in ipairs(furnish.rows()) do extra[#extra + 1] = r end
    end
    -- Test tools: in trial mode only.
    for _, r in ipairs(trial and tool:rows(UI) or {}) do extra[#extra + 1] = r end
    if trial and furnish then
        extra[#extra + 1] = UI.action("Log my position (home boundaries)", function()
            local id, x = furnish.survey()
            UI.notify(x and ("Position written to the log" .. (id and " (inside a home you own)." or " (outside any home).")) or "Position unavailable.")
        end)
    end
    if trial then
        extra[#extra + 1] = UI.action("Log the doors here (new property)", function()
            local found = doors:survey()
            UI.notify(#found .. " door(s) logged around you.")
        end)
    end
    seen()
    local menu = Menu.build(core, UI, extra, {
        rentals = rentals, development = development, incidents = incidents, buildings = buildingsPage,
        looks = okRemote and looks or nil, letting = life and life.pages, guide = telly.guide, listings = telly.listings, garages = telly.garage, villas = telly.villas, private_lift = telly.private_lift, garage_where = telly.garage_where, garage_names = telly.garage_names, clear = world.sharp, workshop = telly.workshop,
        new_story = newStory.ask,
        route = function(e) return (world.waypoint(e.x, e.y, e.z)) end, log = vise.log,
        indoors = furnish ~= nil and furnish.where() ~= nil,
        waypoint = function(entry, name)
            local ok = world.waypoint(entry.x, entry.y, entry.z)
            vise.log(string.format("VCL|GPS|%s|%.1f|%.1f|%.1f|%s", tostring(name), entry.x, entry.y, entry.z, tostring(ok)))
            UI.notify(ok and ("GPS set to " .. name .. ".") or "The GPS does not answer right now. Try again in a moment.")
        end,
    })
    menu:open()
    sideMenu.now = menu
    vise.log("VCL|MENU|OPEN|ready=" .. tostring(core.ready) .. "|by=" .. from .. "|tools=" .. (trial and "yes" or "no"))
end
-- A single menu for the player: the "Real estate" (real estate) row of another script's menu may emit "vcl.menu".
-- We open a moment later, to let the M menu close and the key be released.
telly.open_menu = openMenu
if vise.events and vise.events.on then
    pcall(vise.events.on, "vcl.menu", function(p)
        if type(p) == "table" and p.page == "interiors" then furnishIn = 0.2 else openIn, telly.opens = 0.2, nil end
    end)
end
-- Real estate on the player's phone: a "Vice Coast" tile on its home screen opens our pages on the glass of the
-- phone. Everything about owning (buy, sell, lock, rent) is there; placing furniture stays in the side menu,
-- reached from a row of the phone. The side menu remains as the fallback when the glass cannot be taken.
local phone
local phonePort = Ports.phone_screen(function() return phone and phone.id or nil end)
-- The player's settings for the app.
local phonePrefs = Ports.prefs("vcl_phone")
-- How the app shows itself when it is opened from the M menu (vcl_tablet_view). Until 26 Dec 2026 the only choice was
-- "Tablet in hand" on or off: off is what "overlay" is now.
local TABLET_MODES = {
    { id = "stable", label = "Tablet: steady view", text = "Next time: a tablet in front of you, your character out of the picture." },
    { id = "immersive", label = "Tablet: in your hands", text = "Next time: your character holds the tablet." },
    { id = "overlay", label = "Flat screen, no tablet", text = "Next time: the app is drawn flat on the screen." },
}
local function tabletMode()
    local mode = phonePrefs.get("tablet_mode")
    for _, m in ipairs(TABLET_MODES) do if m.id == mode then return mode end end
    return phonePrefs.get("tablet") == "off" and "overlay" or "stable"
end
local function tabletRow(ui)
    local rows, now = {}, tabletMode()
    for _, m in ipairs(TABLET_MODES) do
        rows[#rows + 1] = ui.toggle(m.label, m.id == now, function()
            phonePrefs.set("tablet_mode", m.id)
            vise.log("VCL|TABLET|setting|" .. m.id)
            ui.notify(m.text)
        end)
    end
    rows[#rows + 1] = ui.toggle("Tile: on the phone itself", phonePrefs.get("glass") == "on", function(on)
        phonePrefs.set("glass", on and "on" or "off")
        vise.log("VCL|PHONE|setting|glass|" .. (on and "on" or "off"))
        ui.notify(on and "Experimental: the Vice Coast tile now opens on the phone in your hand." or "The Vice Coast tile opens the tablet.")
    end)
    return ui.submenu("Tablet display", ui.menu("Tablet display", rows))
end
-- The pages of the app, the same wherever it is drawn. which() gives the screen they are on; `mouse` adds the
-- mouse setting (VCL's own phone only: on the phone in hand the game leaves a script no trace of the mouse).
local function appPages(which, mouse)
    return function(ui)
        seen()
        local extra = {}
        if mouse then
            extra[#extra + 1] = ui.toggle("Fast mouse", phonePrefs.get("speed") == "fast", function(on)
                phonePrefs.set("speed", on and "fast" or "normal")
                vise.log("VCL|PHONE|MOUSE|speed|" .. (on and "fast" or "normal"))
            end)
        end
        if furnish then
            table.insert(extra, 1, ui.action("Furnishing (side menu)", function()
                which():close("furnishing")
                furnishIn = 0.3
            end))
        end
        extra[#extra + 1] = developmentRow(ui)
        for _, r in ipairs(remoteRows(ui)) do extra[#extra + 1] = r end
        if trialTools then extra[#extra + 1] = trialTools:row(ui) end
        local root = Menu.build(core, ui, extra, {
            rentals = rentals, development = development, incidents = incidents, buildings = buildingsPage,
            finish = furnish and furnish.finish and { get = furnish.finish, set = furnish.set_finish } or nil,
            looks = okRemote and looks or nil, letting = life and life.pages, guide = telly.guide, listings = telly.listings, garages = telly.garage, villas = telly.villas, private_lift = telly.private_lift, garage_where = telly.garage_where, garage_names = telly.garage_names, clear = world.sharp, workshop = telly.workshop,
            new_story = newStory.ask,
            route = function(e) return (world.waypoint(e.x, e.y, e.z)) end, log = vise.log,
            waypoint = function(entry, name)
                local ok = world.waypoint(entry.x, entry.y, entry.z)
                vise.log(string.format("VCL|GPS|%s|%.1f|%.1f|%.1f|%s", tostring(name), entry.x, entry.y, entry.z, tostring(ok)))
                ui.notify(ok and ("GPS set to " .. name .. ".") or "The GPS does not answer right now. Try again in a moment.")
            end,
        })
        -- With the other settings, on that page of the app.
        local list = root.rows
        for _, r in ipairs(root.rows) do
            if r.tag == "settings" and type(r.menu) == "table" and type(r.menu.rows) == "table" then list = r.menu.rows end
        end
        list[#list + 1] = tabletRow(ui)
        return root
    end
end
-- On the phone in hand: keys only. Measured in game on 24 Dec 2026: with the game's phone up, the game's camera
-- hardly follows the mouse and does not obey the call that puts it back, the pad's right stick reads 0 while the
-- mouse aims, and a left click zooms the game's view. Tab there says where the mouse can be used.
-- What the app does while it is closed (vcl_memory.rest: its code comes when it opens).
telly.app = { is_open = function(self) return rawget(self, "surface") ~= nil end,
    tick = function(self, ...) if rawget(self, "surface") or (rawget(self, "cool") or 0) > 0 then return PhoneScreen.tick(self, ...) end end }
telly.app_none = { "surface", "cool", "failed", "tablet_failed" }
screen = require("vcl_memory").rest("vcl_phone_screen", {
    port = phonePort, draw = phonePort.draw, log = vise.log, fit = require("vcl_ui").fit,
    no_pointer = Buildings.BUILDER and "Mouse: put this phone away, press M, Real estate." or "Mouse: put this phone away, press M.",
    build = appPages(function() return screen end, false),
}, telly.app, telly.app_none)
-- VCL's own screen for the app, opened from the M menu ("Real estate"): the same app, with the mouse, on a tablet that
-- stands still in front of the player (vcl_tablet_view), in the character's hands, or flat on the screen, as the
-- player chose in Settings. When no tablet can be shown (in a vehicle, no room) it is flat on the screen.
-- The view is frozen as in the edit mode and the mouse moves a pointer (seen working in game on 24 Dec 2026).
local bigView = Ports.props()
local bigPort = Ports.tablet(bigView, {
    log = vise.log, prefs = Ports.prefs("vcl_tablet"), hud = trial and true or false,
    mode = tabletMode,
})
big = require("vcl_memory").rest("vcl_phone_screen", {
    port = bigPort, draw = bigPort.draw, fit = require("vcl_ui").fit,
    log = function(s) vise.log((string.gsub(s, "VCL|PHONE|SCREEN", "VCL|PHONE|BIG", 1))) end,
    mouse_first = true,
    hint = "Mouse: click to open, right click to go back. Keys: W A S D, or tap the arrows. Enter, Backspace.",
    openings = { get = function() return phonePrefs.get("openings") end, set = function(n) phonePrefs.set("openings", n) end },
    gain = function() return phonePrefs.get("speed") == "fast" and 3400 or 2200 end,
    pointer = { look = bigView.look, lock = bigPort.lock, hold = bigView.view_hold,
        unlock = bigPort.unlock, recenter = bigView.recenter },
    build = appPages(function() return big end, true),
}, telly.app, telly.app_none)
-- "Real estate" in the M menu: VCL's own phone; the side menu only when it cannot be drawn.
local function openBig(from)
    if screen:is_open() then return end                -- the app is already up, on the phone in hand
    if big:is_open() then return end
    -- (the orders of vcl_cinema_port want it open at once)
    if from ~= "cinema" and not require("vcl_memory").ready("vcl_phone_screen", "vcl_menu", "vcl_development_pages", "vcl_letting_pages",
        tabletMode() ~= "overlay" and "vcl_tablet" or "vcl_menu", tabletMode() ~= "overlay" and "vcl_tablet_view" or "vcl_menu") then
        openIn, telly.opens = 0, { telly.open_big, from }
        return
    end
    local clear, why = PhoneScreen.clear_way({
        passage = function() return remote ~= nil and remote.job ~= nil end,
        editing = function() return furnish ~= nil and (furnish.busy() or furnish.capture ~= nil) end,
        menu = function() return UI.busy ~= nil and UI.busy() == true end,
        close_menu = function() UI.close_all() end,
        seated = function() return living ~= nil and living:active() end,
        stand = function() pcall(living.release, living, "app") end,
    })
    if not clear then
        vise.log("VCL|PHONE|BIG|refused|" .. why)
        if why == "editing" then UI.notify("Leave the edit mode first.") end
        return
    end
    if big:open() then
        vise.log("VCL|PHONE|BIG|by=" .. tostring(from))
        local okF, inHand = pcall(phonePort.find)
        if okF and inHand then big.ui.notify("Use the arrow keys. For the mouse: close this, put the phone away, press M.") end
        return
    end
    openMenu(from)
end
telly.open_big = openBig
phone = Phone.new({
    port = Ports.phone(), log = vise.log,
    open = function(from)
        -- On the glass of the phone in hand only when the player chose it: not seen in the game yet.
        if phonePrefs.get("glass") == "on" then
            if big:is_open() then big:close("phone tile") end
            if screen:open() then return end
            vise.log("VCL|PHONE|SCREEN|the glass cannot be used, own screen instead")
        end
        openBig(from)                       -- the app on its own screen; the side menu when it cannot be drawn
    end,
    busy = function() return (UI.busy ~= nil and UI.busy() == true) or screen:is_open() or big:is_open() end,
    news = function() return rentals:news() + (life and life:news() or incidents:news()) + (development and development:news() or 0) end,
})
-- The first steps of a new player, and "How do I...?" (vcl_guide). Optional: without it, the rest runs on.
do
    local ok, res = pcall(function()
        return require("vcl_guide").start({ UI = UI, core = core, rentals = rentals, prefs = Ports.prefs("vcl_guide"), log = vise.log, quiet = function() return telly.cinema ~= nil and telly.cinema:quiet() end,
            key = Buildings.BUILDER and "O" or "M", furnish = function() return furnish end, remote = function() return remote end, app = shown })
    end)
    if ok then telly.guide = res else vise.log("VCL|GUIDE|ERROR|start|" .. tostring(res)) end
end
-- M: the app (Real estate), on a tablet or flat on the screen. O: the same pages as a side menu, always there.
-- The script that brings a room builder has a menu of its own on M, with a row that opens ours ("vcl.menu").
if not Buildings.BUILDER then
    UI.open_with(function()
        if big:is_open() then big:close("key M")          -- the key that opens it closes it
        elseif not shown() and not (furnish and furnish.typing()) then openBig("key M") end
    end, { key = "M" })
end
UI.open_with(function()
    if shown() or furnish and furnish.typing() then return end
    if sideMenu.now and UI.is_open(sideMenu.now) or furnish and furnish.menu_open and furnish.menu_open() then
        UI.close_all()
        vise.log("VCL|MENU|CLOSE|by=key O")
    elseif not UI.busy() then
        openMenu("key O")
    end
end, { key = "O" })

-- Four times per second, tells the other scripts (another script's door) which properties are ours and whether they are
-- locked. (With a 2 s interval, a lock set in front of the door still let the player through once: seen in game on 2026-12-23.)
-- Without this message for 10 seconds, such a script opens its doors as before.
local sinceAccess, saidAccess = 1, nil
local function publish(dt)
    sinceAccess = sinceAccess + (dt or 0)
    if sinceAccess < 0.25 or not core.ready then return end
    sinceAccess = 0
    if not (vise.events and vise.events.emit) then return end
    local entries = {}
    -- Built apartments: where the room may stand and, when a layout sets it, which room (for the room builder).
    -- Remote homes are not its business: their room is ours, and their door stays the game's.
    for _, e in ipairs(core:access(true)) do
        local def = core.index[e.id]
        if not (def and def.remote) then
            e.fit = Buildings.room_of(def)
            entries[#entries + 1] = e
        end
    end
    local ok, heard = pcall(vise.events.emit, "vcl.access", { v = 1, entries = entries, spare = spareDoors, volumes = siteVolumes })
    local line = #entries .. "|" .. tostring(ok and heard)
    if line ~= saidAccess then
        saidAccess = line
        vise.log("VCL|ACCESS|entries=" .. #entries .. "|heard_by=" .. tostring(ok and heard))
    end
end

-- The door of a room built by another script reports when it refuses: VCL is the one that explains it on screen.
if vise.events and vise.events.on then
    pcall(vise.events.on, "vcl.door", function(p)
        if type(p) == "table" then explain(p.id, p.why) end
    end)
end

-- The script that builds the room reports the owner's choices (walls, ceiling, light) as a short text: they are
-- kept with the property, in the save game, and sent back in "vcl.access" so that each save game has its own.
local saidRoom = {}
if vise.events and vise.events.on then
    pcall(vise.events.on, "vcl.room", function(p)
        if type(p) ~= "table" or type(p.id) ~= "string" or type(p.style) ~= "string" then return end
        local ok, done, code = pcall(core.set_data, core, p.id, "room", p.style)
        local line = p.style .. "|" .. tostring(ok and done) .. "|" .. tostring(code)
        if saidRoom[p.id] ~= line then
            saidRoom[p.id] = line
            vise.log("VCL|ROOM|SAVE|" .. p.id .. "|" .. line)
        end
    end)
end

-- Each save keeps its own record of the homes at doors it owns (Remote.pack): at each load the list is brought
-- in line with it, so a home removed or changed while another save was loaded is still there in the save that
-- owns it. Then, every few seconds, the record of each owned home is brought up to date (bought, door moved).
-- VCL Studio and the homes at doors. The game tells it which homes exist, their room and whether this save owns
-- them (written when that changes). The Studio leaves orders with the game closed (a new size for the room of a
-- home, a new home at a door of a building); they are read once a save is loaded, since whether a room may change
-- depends on who owns the home, then emptied, and what was done with each is written for the Studio to show.
local ordersMode = trial and "trial" or "real"
-- The trial game has its own copy of every value it shares with VCL Studio, so that nothing tried there can
-- reach the homes or the plans of the real game (Ports.exchange already works that way).
local function shared(key) return trial and (key .. "_trial") or key end
local homesSaid, ordersSaid = nil, nil
local function remoteTell()
    if not (okOrders and vise.storage and vise.storage.set) then return end
    local report = Orders.homes(remoteList, function(id) return core:owns(id) end, ordersMode)
    local line = Orders.line(report)
    if line == homesSaid then return end
    if pcall(vise.storage.set, shared(Orders.HOMES_KEY), report) then homesSaid = line end
end
local function remoteOrders()
    if not (okOrders and vise.storage and vise.storage.get and vise.storage.set) then return end
    local okS, stored = pcall(vise.storage.get, shared(Orders.KEY))
    if not okS or type(stored) ~= "table" or type(stored.orders) ~= "table" then return end
    if stored.mode ~= ordersMode then
        -- Written for the other game (real / trial): left where it is, for that game to read.
        if ordersSaid ~= "mode" then
            ordersSaid = "mode"
            vise.log("VCL|REMOTE|ORDERS|kept for the other mode|" .. tostring(stored.mode))
        end
        return
    end
    local orders, refused = Orders.read(stored, ordersMode)
    if #orders == 0 and #refused == 0 then return end
    local status = {}
    local function say(target, text)
        status[target] = text
        vise.log("VCL|REMOTE|ORDER|" .. target .. "|" .. text)
    end
    for _, r in ipairs(refused) do say(r.target, "refused|" .. r.code .. "|" .. r.text) end
    for _, o in ipairs(orders) do
        if o.kind == "resize" then
            local h = Remote.find(remoteList, o.n)
            if not (h and core.index[Remote.id(h)]) then
                say(o.target, "refused|unknown|" .. o.text)
            elseif h.w == o.w and h.d == o.d then
                say(o.target, "applied|" .. o.text)
            else
                local ok, why = remoteResize(h, o.w, o.d)
                say(o.target, ok and ("applied|" .. o.text) or ("refused|" .. tostring(why) .. "|" .. o.text))
            end
        else
            local b = Buildings.get(o.site)
            if not b then
                say(o.target, "refused|unknown|" .. o.text)
            elseif b.verified ~= false and Buildings.BUILDER then
                say(o.target, "refused|built_inside|" .. o.text)    -- its apartments are built in the building itself
            elseif siteMarks[o.site] == "bad" then
                say(o.target, "refused|marked|" .. o.text)
            else
                local h, why = remoteMakeAt(o.site, o.door, { w = o.w, d = o.d, label = "Home" })
                say(o.target, h and ("created|" .. Remote.id(h) .. "|" .. o.text) or ("refused|" .. tostring(why) .. "|" .. o.text))
                if h then
                    -- the plan VCL Studio left with this order now waits for the new home
                    local okB, box = pcall(vise.storage.get, shared(Orders.STUDIO_KEY))
                    if okB and Orders.plan(box, o.target, Remote.id(h)) then
                        local okS, kept = pcall(vise.storage.set, shared(Orders.STUDIO_KEY), box)
                        local okW = okS and kept ~= false
                        vise.log("VCL|REMOTE|PLAN|" .. o.target .. "|" .. Remote.id(h) .. "|kept=" .. tostring(okW))
                        -- What the plan is made of is there from the first visit, before its furniture is imported.
                        local plan = box.inbox[Remote.id(h)]
                        if type(plan) == "table" and require("vcl_finishes").clean(plan.finish) then looks.set(Remote.id(h), plan.finish) end
                    end
                end
            end
        end
    end
    -- Read once: a size set here must not come back over a later change made in the game.
    local okC = Ports.keep(shared(Orders.KEY), { mode = ordersMode })
    pcall(vise.storage.set, shared(Orders.STATUS_KEY), status)
    vise.log("VCL|REMOTE|ORDERS|read=" .. (#orders + #refused) .. "|emptied=" .. tostring(okC))
end

local keepGen, keepIn, keepSaid = nil, 0, {}
local function remoteKeep(dt)
    if not (okRemote and core.ready) then return end
    if core.gen ~= keepGen then
        keepGen, keepIn = core.gen, 0
        local owned = {}
        for _, id in ipairs(core:owned()) do
            local n = Remote.number(id)
            if n then owned[n] = core:get_data(id, Remote.KEEP_KEY) end
        end
        local wrote = false
        for _, c in ipairs(Remote.reconcile(remoteList, owned)) do
            local h = Remote.find(remoteList, c.n)
            local okD, whyD = true, nil
            if c.how == "restored" then
                okD, whyD = core:add(Remote.definition(h))
                wrote = wrote or okD
            elseif c.how == "replaced" then
                okD, whyD = core:replace(Remote.definition(h))
            end
            if okD and h and furnish then
                -- Its furniture is in this save: the home is made known again to the furnishing (seen in game on
                -- 24 Dec 2026: a home that came back stood empty until this line was there).
                if c.how == "restored" and furnish.add then pcall(furnish.add, Remote.id(h)) end
                if furnish.refresh then pcall(furnish.refresh, Remote.id(h)) end
            end
            vise.log("VCL|REMOTE|KEEP|" .. c.how .. "|remote." .. c.n .. "|" .. tostring(c.code or (okD and "ok" or whyD)))
        end
        -- A home that came back fills a number that was free: the shared list takes it. A home that differs from
        -- the shared list is only changed here, in this save.
        -- (refused: the save brings them back at each load)
        if wrote then remoteSave() end
        local okO, errO = pcall(remoteOrders)
        if not okO then vise.log("VCL|REMOTE|ERROR|orders|" .. tostring(errO)) end
        -- A home on a roof or against a bare wall: the player is told, and moves it himself.
        -- Not now: a line shown while the game loads is lost (seen in game, 27 Dec 2026).
        local okW, bad = pcall(misplaced.look)
        misplaced.tell_in = okW and #bad > 0 and 20 or nil
    end
    if misplaced.tell_in and not busyUI() then
        misplaced.tell_in = misplaced.tell_in - (dt or 0)
        if misplaced.tell_in <= 0 then
            misplaced.tell_in = nil
            local bad = misplaced.list
            if #bad > 0 then
                UI.notify((#bad == 1 and bad[1].h.name .. " stands where there is no door."
                    or #bad .. " homes stand where there is no door.") .. " App, More, Homes at doors: move it.")
            end
        end
    end
    keepIn = keepIn - (dt or 0)
    if keepIn > 0 then return end
    keepIn = 3
    pcall(remoteTell)
    for _, h in ipairs(remoteList) do
        local id = Remote.id(h)
        if core:owns(id) then                   -- (also one nobody has opened yet: it was paid)
            local text = Remote.pack(h)
            if core:get_data(id, Remote.KEEP_KEY) ~= text then
                local okK, whyK = core:set_data(id, Remote.KEEP_KEY, text)
                if okK then
                    keepSaid[id] = nil
                    vise.log("VCL|REMOTE|KEEP|saved|" .. id)
                elseif keepSaid[id] ~= whyK then
                    keepSaid[id] = whyK         -- said once: this is tried again every few seconds
                    vise.log("VCL|REMOTE|KEEP|refused|" .. id .. "|" .. tostring(whyK))
                end
            end
        end
    end
end

-- Sitting down, lying down, the lamps and the light of each room (vcl_living). Under pcall: without it, or when the game
-- refuses, everything else runs on.
telly.use = furnish                                     -- (the furniture that comes with a villa of his, after his own: vcl_villa_use)
if furnish and remote then
    local ok, use = pcall(function()
        return require("vcl_villa_use").app(furnish, function() return telly.villas and telly.villas.villa end)
    end)
    if ok then telly.use = use else vise.log("VCL|VILLA|ERROR|use|" .. tostring(use)) end
end
do
    local ok, err = pcall(function()
        if not (furnish and remote) then return end
        local Living = require("vcl_living")
        local src = Living.source(telly.use)
        rooms = Living.rooms({
            home = function(id)
                local s, h = remote.shells[id], lookHome(id)
                if not (s and s.done and h and h.finish and h.finish.light) then return nil end
                local a = furnish.architect
                -- (asked several times a tick: the same table as long as nothing changed)
                local v, n, had = a and a:version(id), a and a:wall_count(id), telly.room_had
                if not (had and had.id == id and had.frame == s.frame and had.w == h.w and had.d == h.d and had.light == h.finish.light and had.v == v and had.n == n) then
                    had = { id = id, frame = s.frame, w = h.w, d = h.d, light = h.finish.light, v = v, n = n,
                        version = h.w .. "|" .. h.d .. "|" .. h.finish.light .. "|" .. (a and v .. "|" .. n or 0) }
                    telly.room_had = had
                end
                return had
            end,
            walls = function(id) return furnish.architect and furnish.architect:walls(id) or {} end,
            lamps = function(w, d, walls) return Lighting.place(w, d, walls, require("vcl_finishes").LIGHTS[1]) end,
            load = function(id) return core:get_data(id, Living.LIGHT_KEY) end,
            save = function(id, text) return (core:set_data(id, Living.LIGHT_KEY, text)) end,
            log = vise.log,
        })
        living = Living.new({
            port = heard(Living.game(travel.ray)), log = vise.log, pieces = src.pieces, piece = src.piece, def = src.def, lamp = src.lamp,
            busy = busyUI, taken = function()
                return remoteHint ~= nil or doorHint ~= nil or remote.job ~= nil or life ~= nil and life:has_key() or telly.tv ~= nil and telly.tv:has_key() or wall.key()
            end,
            occupied = function(x, y) return life ~= nil and life.people ~= nil and life.people:occupied(x, y) end,
            hint = function(text) livingHint = text end,
            switches = function()
                local id = furnish.where()
                local list = id and core:owns(id) and rooms:switches(id) or telly.none
                if not wall.switch or #list == 0 then return list end
                local out, n = telly.switch_list or {}, 0       -- a plate on the wall does it better (one list, read at once)
                telly.switch_list = out
                for _, s in ipairs(list) do if not wall.switch:serves(id, s.room) then n = n + 1 out[n] = s end end
                for i = #out, n + 1, -1 do out[i] = nil end
                return out
            end,
            toggle = function(s) rooms:press(s.id, s.room) end,
        })
    end)
    if not ok then
        living, rooms = nil, nil
        vise.log("VCL|LIVING|START_ERROR|" .. tostring(err))
    end
end

-- The televisions (vcl_tv). Under pcall: without them everything else runs on.
do
    local ok, err = pcall(function()
        if not (furnish and remote) then return end
        local Tv = require("vcl_tv")
        local src = Tv.source(telly.use)
        telly.tv = Tv.new({
            port = heard(require("vcl_tv_port").new(Ports.props(), { claims = claims, log = vise.log })), log = vise.log,
            home = src.home, pieces = src.pieces,
            busy = function() return busyUI() or remote.job ~= nil end,
            taken = function() return remoteHint ~= nil or doorHint ~= nil or life ~= nil and life:has_key() or wall.key() end,
            rival = function(x, y, z, h)
                local b = living and living:_look(x, y, z, h)
                return b and b.cost or nil
            end,
            seated = function() return living ~= nil and living:active() end,
            broken = function(id) return incidents:type_at(id) == "tv" end,
            hint = function(text, more, x, y, z) telly.hint, telly.more, telly.at = text, more, x and { x, y, z } or nil end,
        })
    end)
    if not ok then
        telly.tv = nil
        vise.log("VCL|TV|START_ERROR|" .. tostring(err))
    end
end

-- The light switches and the blinds. Each under pcall: without one, everything else runs on.
do
    local function start(name, make)
        local ok, res = pcall(function() if furnish and remote then return make() end end)
        if ok then wall[name] = res else vise.log("VCL|" .. string.upper(name) .. "|START_ERROR|" .. tostring(res)) end
    end
    -- A home of his that stands whole.
    local function stands(id)
        local s, h = remote.shells[id], lookHome(id)
        if s and s.done and h and h.finish and core:owns(id) then return s, h end
    end
    local function common(name, key)
        return {
            port = heard(require("vcl_wall_port").new(Ports.props(), { claims = claims, log = vise.log })), claims = claims,
            prefs = Ports.prefs("vcl_" .. name), log = vise.log, here = function() return (furnish.where()) end,
            load = function(id) return core:get_data(id, key) end,
            save = function(id, text) return (core:set_data(id, key, text)) end,
            busy = function() return busyUI() or remote.job ~= nil end,
            taken = function() return remoteHint ~= nil or doorHint ~= nil or living ~= nil and living:active() or life ~= nil and life:has_key() end,
            rival = function(x, y, z, h)
                local best = wall.cost(x, y, z, h, name)
                local function offer(c) if c and (not best or c < best) then best = c end end
                local a, b = living and living:_look(x, y, z, h), telly.tv and telly.tv:_look(x, y, z, h)
                offer(a and a.cost) offer(b and b.cost)
                offer(furnish.inner_doors and furnish.inner_doors:near(x, y, z, h) or nil)
                return best
            end,
            hint = function(text, more, x, y, z) wall.hints[name] = text and { text, more, x, y, z } or nil end,
        }
    end
    start("blinds", function()
        local Blinds = require("vcl_blinds")
        local o = common("blinds", Blinds.KEY)
        o.home = function(id)
            local s, h = stands(id)
            return s and { frame = s.frame, w = h.w, d = h.d, windows = h.finish.windows, site = h.place ~= nil, objs = s.objs } or nil
        end
        return Blinds.new(o)
    end)
    start("switch", function()
        if not rooms then return nil end
        local Switch, Blinds, Living, Doors = require("vcl_switch"), require("vcl_blinds"), require("vcl_living"), require("vcl_inner_doors")
        local o = common("switch", Switch.KEY)
        o.home = function(id)
            local s, h = stands(id)
            if not s or not h.finish.light or h.finish.light == "off" then return nil end
            local a, side, front = furnish.architect, 1, {}
            for _, it in ipairs(s.list or {}) do if it.kind == "leaf" and it.opens then side = it.opens end end
            for _, q in ipairs(Blinds.openings(h.finish.windows, h.w, h.d)) do
                if q.e.yaw == 0 then front[#front + 1] = { q.a - h.w / 2, q.b - h.w / 2 } end
            end
            return { frame = s.frame, w = h.w, d = h.d, side = side, windows = front,
                version = table.concat({ h.w, h.d, side, tostring(h.finish.windows), a and a:version(id) or 0, a and a:wall_count(id) or 0 }, "|") }
        end
        o.walls = function(id) return furnish.architect and furnish.architect:walls(id) or {} end
        o.hole = Doors.hole
        o.boxes = function(id, x, y) return furnish.inner_doors and furnish.inner_doors.furniture(id, x, y) or {} end
        o.stuff = function(id) return furnish.interiors:version(id) end
        o.room = function(id, x, y)
            local s = rooms:_home(id)
            if not s or s.todo then return nil end
            return Living.room_of(s.lamps, s.walls, x, y)
        end
        o.level = function(id, room)
            local s = rooms:_home(id)
            return s and s.rooms[room] or 1
        end
        o.toggle = function(id, room) return rooms:toggle(id, room) end
        o.power = function(id)
            local t = incidents:type_at(id)
            return t ~= "power" and t ~= "fuse"
        end
        return Switch.new(o)
    end)
end

-- The fridges (vcl_fridge). Under pcall: without them everything else runs on.
do
    local ok, err = pcall(function()
        if not (furnish and remote) then return end
        local Fridge = require("vcl_fridge")
        local src = Fridge.source(telly.use)
        telly.fridge = Fridge.new({
            port = heard(require("vcl_fridge_port").new(Ports.props(), { claims = claims, log = vise.log })), log = vise.log,
            home = src.home, pieces = src.pieces,
            busy = function() return busyUI() or remote.job ~= nil end,
            taken = function()
                return remoteHint ~= nil or doorHint ~= nil or life ~= nil and life:has_key() or living ~= nil and living:active()
            end,
            rival = function(x, y, z, h)
                local a = living and living:_look(x, y, z, h)
                local b = telly.tv and telly.tv:_look(x, y, z, h, false)
                local best = wall.cost(x, y, z, h, "fridge")
                if a and (not best or a.cost < best) then best = a.cost end
                if b and (not best or b.cost < best) then best = b.cost end
                return best
            end,
            broken = function(id) return incidents:type_at(id) == "fridge" end,
            hint = function(text, more, x, y, z) telly.cold, telly.cold_more, telly.cold_at = text, more, x and { x, y, z } or nil end,
        })
    end)
    if not ok then
        telly.fridge = nil
        vise.log("VCL|FRIDGE|START_ERROR|" .. tostring(err))
    end
end

-- The rest of the rental life, once the homes, the furniture and the builders are there.
if life and furnish then
    local ok, err = pcall(life.join, life, {
        development = development, home = lookHome, looks = looks, furnish = furnish, remote = function() return remote end,
        standing = function(id) return homeStands == nil or homeStands(id) end,
        here = function() return travel.where() end,
        props = Ports.props(), claims = claims,
        hand_port = heard(require("vcl_handwork_port").new(Ports.props(), { claims = claims, log = vise.log })),
        people_port = heard(require("vcl_people_port").new({ ray = travel.ray, log = vise.log })),
        note = { get = function() return vise.storage.get(shared("vcl_people_late")) end,
            set = function(list) vise.storage.set(shared("vcl_people_late"), list) end },
        busy = function() return busyUI() or remote ~= nil and remote.job ~= nil end,
        door_key = function()
            return remoteHint ~= nil or doorHint ~= nil or remote ~= nil and remote.job ~= nil or living ~= nil and living:active() or wall.active()
        end,
        hint = function(who, text) lifeHints[who] = text end, say = function(text) UI.notify(text) end,
        open = function(id)
            if not shown() then openBig("tenant") end
            local up = shown()
            if up then up:go("estate", { "tenants", "tenant:" .. id }) end
        end,
        catalog = function() furnishIn = 0.3 end,
    })
    if ok then
        -- Works chosen under "Materials and light" are ordered and paid like any other.
        looks.quote = function(id, finish) return life:quote(id, finish) end
        looks.order = function(id, finish, cost) return life:order(id, finish, cost) end
        vise.log("VCL|LIFE|READY|mode=" .. life.rules:mode().id)
        if trial then
            trialTools = require("vcl_trial_tools").new({ life = life, core = core, rentals = rentals, move = travel.move,
                here = function() return travel.where() end, log = vise.log, hold = travel.hold, collide = travel.collide,
                ground = function(x, y, z) return travel.settled() and travel.ray(x, y, z + 0.2, x, y, z - 2.5) ~= nil end,
                say = function(text) UI.notify(text) end })
        end
    else
        life.pages, life.letting, life.people, life.hand = nil, nil, nil, nil
        vise.log("VCL|LIFE|ERROR|join|" .. tostring(err))
    end
end

-- The parking of a building, its gate and its lift (vcl_parking). It speaks through the line and the curtain of the homes: one
-- passage at a time.
if remote then
    local ok, made = pcall(function()
        local okS, sites = pcall(require, "vcl_parking_sites")
        if not okS then return nil end
        local late, R = trial and "vcl_parking_late_trial" or "vcl_parking_late", remote
        local menu, unmenu = require("vcl_parking_port").panel(UI)
        return require("vcl_parking").new({ sites = sites, plans = require("vcl_memory").spare("vcl_parking_plan"), remote = R, travel = travel, props = Ports.props(),
            port = require("vcl_parking_port").new({ log = vise.log, camera = entryPort and entryPort.view_now }), claims = claims, log = vise.log,
            late = { get = function() return vise.storage.get(late) end, set = function(list) vise.storage.set(late, list) end },
            homes = function()
                local rows = {}
                for _, h in ipairs(remoteList) do
                    local id = Remote.id(h)
                    if core.index[id] then rows[#rows + 1] = { id = id, home = h, name = h.name, owned = core:owns(id) } end
                end
                return rows
            end,
            garage = function() return telly.garage end, load = function(id) return furnish and furnish.architect and furnish.architect:count(id) or 0 end,
            pressed = function() return travel.pressed() and not busyUI() end, taken = function() return remoteHint ~= nil end,
            menu = menu, unmenu = unmenu, notify = function(text) UI.notify(text) end,
            hint = function(text, x, y, z) if text then remoteHint, R.at = text, { x, y, z } end end,
            curtain = function(a) remoteCurtain = a end })
    end)
    if ok and made then
        telly.parking = made
        remote.o.only = function() return made:only() end
        remote.o.ways = function(row, lift) return made:ways(row, lift) end
        -- The private lifts bought and placed in VCL Studio (vcl_private_lift).
        local okL, own = pcall(function()
            return require("vcl_private_lift").new({ core = core, log = vise.log, home = lookHome, pay = function() return life and life.pay end,
                walls = function(id) return furnish and furnish.architect and furnish.architect:walls(id) or {} end,
                boxes = function(id) return furnish and furnish.boxes(id) or {} end, lift = function(id) return made:has_lift(id) end,
                changed = function(id) if furnish and furnish.refresh then furnish.refresh(id) end end })
        end)
        if okL then
            telly.private_lift, remote.o.lift, made.o.lift = own, own, own
            core.guard = function(id) return own:keeps(id) end
            if furnish then furnish.private_lift = own end
        else vise.log("VCL|LIFT|START_ERROR|" .. tostring(own)) end
        -- Beside a lobby the furniture of a home takes the room that is left (vcl_lobby).
        require("vcl_lobby").share(made, furnish and furnish.runtime, furnish and furnish.wall_runtime, function(id) return furnish.architect and furnish.architect:count(id) or 0 end)
        local told = core.on_result
        core.on_result = function(r)
            if told then told(r) end
            made:changed()
        end
    elseif not ok then
        vise.log("VCL|PARKING|ERROR|start|" .. tostring(made))
    end
end

-- The villas (vcl_villa_homes): built while he is near, never beside a home at a door or a parking.
if remote then
    local ok, made = pcall(function()
        local late = trial and "vcl_villa_late_trial" or "vcl_villa_late"
        return require("vcl_villa_homes").wire({ remote = remote, parking = telly.parking, homes = remoteHomes, furnish = furnish, claims = claims, travel = travel, props = Ports.props(),
            log = vise.log, garage = function() return telly.garage end, say = function(text) UI.notify(text) end,
            born = function() return vise.time.now() - vise.stats().uptime_ms / 1000 end,       -- (VISE starts with the game, once)
            late = { get = function() return vise.storage.get(late) end, set = function(list) vise.storage.set(late, list) end } })
    end)
    if ok then telly.villas = made else vise.log("VCL|VILLA|ERROR|start|" .. tostring(made)) end
    local stage = require("vcl_villa_homes").stage
    if stage then stage.garage = function() return telly.garage end end
end

-- How much furniture a home holds, all that VCL puts in it counted (vcl_home_full).
if furnish and remote then
    local ok, made = pcall(function()
        return require("vcl_home_full").wire({ furnish = furnish, remote = remote, switch = wall.switch, blinds = wall.blinds, home = lookHome,
            villas = function() return telly.villas end, prefs = Ports.prefs("vcl_home_full"), say = function(text) UI.notify(text) end })
    end)
    if ok then
        telly.full = made
        -- Works are refused before they are paid, when the room would need the place of furniture that stands.
        local function works(id, finish, windows)
            local h, all = lookHome(id), {}
            for k, v in pairs(h and h.finish or {}) do all[k] = v end
            for k, v in pairs(finish or {}) do all[k] = v end
            all.windows = windows or finish and finish.windows or all.windows
            return h and made:works(id, all) or nil
        end
        local quote = looks.quote
        if quote then
            looks.quote = function(id, finish)
                local full = works(id, finish)
                if full then return nil, full end
                return quote(id, finish)
            end
        end
        if development then development.full = function(id, change) return (change.finish or change.windows) and works(id, change.finish, change.windows) or nil end end
        if telly.private_lift then telly.private_lift.o.full = function(id) return furnish.interiors:full(id) and require("vcl_home_full").text(furnish.interiors:count(id)) or nil end end
    else vise.log("VCL|FULL|ERROR|start|" .. tostring(made)) end
end

-- The garages (vcl_garage): the cars of the player at his homes. They pay through the rental life, and lend it their repairs.
if life and life.pay then
    local ok, made = pcall(function()
        local function garage_stores()
            local out = {}
            for i, name in ipairs(require("vcl_garage").SAVE_NAMES) do out[i] = Ports.store(name) end
            return out
        end
        -- The looks of the cars outside the save (the scripts vcl_garage_shelf_N, beside this one). Without them: what the save alone can hold.
        local function garage_vault()
            local Vault = require("vcl_garage_vault")
            if not (vise.exports and vise.exports.has and vise.exports.call) then return nil end
            return Vault.new({ shelves = Vault.lent(vise.exports), space = trial and "t" or "c", log = function(line) vise.log("VCL|VAULT|" .. line) end })
        end
        return require("vcl_garage").new({ core = core, room = function() local s = require("vcl_villa_homes").stage return not s or s:car() end, pay = function() return life.pay end, log = vise.log, busy = busyUI,
            stores = garage_stores(), vault = garage_vault(), seed = function() return vise.perf and vise.perf.now_ms and vise.perf.now_ms() * 1000 or 0 end, port = require("vcl_garage_port").new({ log = vise.log, ray = travel.ray }),
            notes = { get = function() return vise.storage.get(shared("vcl_garage_cars")) end,
                set = function(t) vise.storage.set(shared("vcl_garage_cars"), t) end },
            say = function(text) UI.notify(text) end,
            hint = function(text, x, y, z) lifeHints.garage = text if text then telly.garage_at = { x, y, z } end end })
    end)
    if ok then
        telly.garage, life.garage = made, made
        -- The plans drawn in VCL Studio that are his: as his names, before the copies the Studio only reads.
        local layouts = { vcl_parking_layouts = true, vcl_villa_layouts = true }      -- (KEPT of vcl_parking_link and of vcl_villa_link)
        local function keep(key, value)
            if layouts[key] then return Ports.keep(shared(key), value) end
            return vise.storage.set(shared(key), value)
        end
        -- The names he gives to his garages: outside the save games, a name is worth no save block.
        local okN, kept = pcall(function() return vise.storage.get(shared("vcl_garage_names")) end)
        local names = okN and type(kept) == "table" and kept or {}
        telly.garage_names = { get = function(id) return type(names[id]) == "string" and names[id] or nil end,
            set = function(id, name)
                local was = names[id]
                names[id] = name
                if Ports.keep(shared("vcl_garage_names"), names) then return true end      -- (the file full: a copy for the Studio makes room)
                names[id] = was
                return false
            end }
        made.names = telly.garage_names          -- (and to his cars: vcl_garage_manage)
        telly.garage_where = function(id) return telly.parking and telly.parking:where(id) or telly.villas and telly.villas:garage_at(id) or made:street(id) end
        if telly.parking then
            local parking = telly.parking
            made.o.parkings = function() return parking:parkings() end
            parking:watch(made)
            telly.signs = require("vcl_parking_signs").new({ parking = parking, garage = function() return telly.garage end, where = travel.where,
                seated = function() return parking.o.port.seated() end, project = function(x, y, z) return promptPort and promptPort.project(x, y, z) end })
            -- The plans drawn in VCL Studio. Without them, each parking has its ready-made one.
            local okL, texts = pcall(function()
                return require("vcl_parking_texts").new({ link = require("vcl_parking_link"), plan = require("vcl_memory").spare("vcl_parking_plan"), mode = trial and "trial" or "real",
                    get = function(key) return vise.storage.get(shared(key)) end, set = keep,
                    list = made.o.parkings, bays = function(id) return made:bays(id) end, own = function(id) local ok, why = made:may_enter(id) return ok == true, why end,
                    home = function(id) local at = parking:where(id) return at and at.home end,
                    ready = function() return require("vcl_memory").ready("vcl_parking_plan") end,
                    loaded = function() return core.readonly and "never" or made:ready() end,
                    busy = function(id) return parking:busy(id) end, log = vise.log })
            end)
            if okL then parking:follow(texts) else vise.log("VCL|PARKING|ERROR|plans|" .. tostring(texts)) end
        end
        if telly.villas then                            -- their garages, after the parkings (the Studio is told of the parkings alone)
            local before = made.o.parkings
            made.o.parkings = function() return telly.villas:parkings(before and before() or nil) end
        end
        if telly.villas then                            -- the villas drawn in VCL Studio (vcl_villa_link)
            local okV, why = pcall(telly.villas.follow, telly.villas, { core = core, garage = function() return telly.garage end,
                changed = function(id) if furnish and furnish.refresh then pcall(furnish.refresh, id) end end,
                pay = function() return life.pay end,
                over = function(id, room) return telly.full and telly.full:over(id, room) or 0 end,
                things_at = function(id)                    -- his furniture, and the middle of his partitions ; nil: those of this save are not read yet
                    local int, arch = furnish and furnish.interiors, furnish and furnish.architect
                    if int and (int.state == "loading" or int.gen ~= core.gen) or arch and arch.gen ~= core.gen then return nil end
                    local p, out = furnish and furnish.interiors and furnish.interiors.doc.props[id], {}
                    for i, it in ipairs(p and p.items or {}) do out[i] = it end
                    for _, w in ipairs(furnish and furnish.architect and furnish.architect:walls(id) or {}) do out[#out + 1] = { x = (w.x1 + w.x2) / 2, y = (w.y1 + w.y2) / 2, z = w.z or 0 } end
                    return out
                end,
                texts = function(q)
                    return require("vcl_parking_texts").new({ link = require("vcl_villa_link"), plan = require("vcl_memory").spare("vcl_villa_plan"), mode = trial and "trial" or "real",
                        get = function(key) return vise.storage.get(shared(key)) end, set = keep,
                        ready = function() return require("vcl_memory").ready("vcl_villa_plan") end,
                        loaded = function() return core.readonly and "never" or core.ready == true and telly.garage ~= nil and telly.garage.gen == core.gen end,
                        list = q.list, own = q.own, busy = q.busy, loses = q.loses, encode = q.encode, log = vise.log })
                end })
            if not okV then vise.log("VCL|VILLA|ERROR|plans|" .. tostring(why)) end
        end
        core.guard = function(id) return made:keeps(id) or telly.private_lift and telly.private_lift:keeps(id) or telly.villas and telly.villas:keeps(id) or nil end
        if life.letting then life.letting.elsewhere = function() return made:works() end end
        -- The works by hand on these cars (vcl_workshop). Without it the garage has its own, simpler repair.
        local okW, shop = pcall(function()
            return require("vcl_workshop").new({ garage = made, core = core, pay = function() return life.pay end, log = vise.log,
                port = require("vcl_workshop_port").new({ log = vise.log, ray = travel.ray, garage = made.port }),
                kit = require("vcl_workshop_kit").new({ garage = made, props = Ports.props(), ray = travel.ray, claims = claims, log = vise.log,
                    parking = function() return telly.parking end,
                    at = function(...) return require("vcl_memory").spare("vcl_parking_plan").at(...) end, corners = function(...) return require("vcl_memory").spare("vcl_parking_plan").corners(...) end,
                    answers = function(...) return require("vcl_memory").spare("vcl_parking_plan").answers(...) end }),
                say = function(text) UI.notify(text) end })
        end)
        if okW then
            telly.workshop, made.workshop = shop, shop
            if life.letting then life.letting.elsewhere = function() return shop:works() end end
        else
            vise.log("VCL|WORKSHOP|ERROR|start|" .. tostring(shop))
        end
        local told = core.on_result
        core.on_result = function(r)
            if told then told(r) end
            if r.ok and r.kind == "sell" then pcall(made.sold, made, r.id) end
        end
    else
        vise.log("VCL|GARAGE|ERROR|start|" .. tostring(made))
    end
end

local furnishErrors, livingGen, remoteGen = 0, nil, nil
-- Trial mode writes nothing in the save; the real homes are only read once, so that the game carries them on into a save
-- made meanwhile (vcl_compat).
local carry = trial
if trial then                                       -- what the script holds, in the log (see vcl_memory)
    telly.heap = require("vcl_memory").log(vise.log)
    telly.heap:moment("load")
end
-- What only serves in a home, or at its door: loaded when he comes near one, a little ahead (vcl_memory.soon).
telly.home_code = { "vcl_blinds_near", "vcl_fridge_near", "vcl_home_full_near", "vcl_inner_doors_near", "vcl_living_near", "vcl_panel_near",
    "vcl_performance_near", "vcl_prompt_near", "vcl_room_lamps_near", "vcl_switch_near", "vcl_tv_near" }
telly.main = function(dt)
    if telly.heap then telly.heap:tick(dt) end
    if remote and (remote.pick or remote.inside or remote.job) or telly.villas and telly.villas.villa.up then
        require("vcl_memory").soon(telly.home_code)
    end
    require("vcl_memory").tick(dt)                      -- the pages nobody looks at any more are let go
    if carry then carry = nil Compat.carry(vise) end
    if prompt then                                  -- first: what follows reads the key
        pcall(promptPort.watch, dt)
        local okP, raw = pcall(rawPressed)
        prompt:poll(dt, okP and raw)
    end
    local ok, err = pcall(core.sync, core, dt)
    if not ok then vise.log("VCL|CORE|ERROR|" .. tostring(err)) end
    if newStory.asked then newStory.run() end
    if telly.private_lift then
        local okP, errP = pcall(telly.private_lift.tick, telly.private_lift)
        if not okP then telly.private_lift.gen = core.gen vise.log("VCL|LIFT|ERROR|" .. tostring(errP)) end
    end
    local okK, errK = pcall(remoteKeep, dt)
    if telly.listings then
        local okL, errL = pcall(telly.listings.tick, dt)
        if not okL then
            telly.listings = nil
            vise.log("VCL|LISTINGS|ERROR|tick|" .. tostring(errL))
        end
    end
    if not okK then vise.log("VCL|REMOTE|ERROR|keep|" .. tostring(errK)) end
    pcall(publish, dt)
    if host and core.ready then                     -- once the save is loaded; looked at again, now that everything is up
        local note = Compat.notice(Compat.check({ vise = vise, require = require }), vise.storage, trial)
        host = nil
        if note then UI.notify(note, { title = "Vice Coast Living", seconds = 10 }) end
    end
    if core.ready then
        doors:tick(dt, accessNow)               -- (asked when the doors are looked at, not at every tick)
        map:tick(dt, mapRows)
    end
    if openIn then
        openIn = openIn - (dt or 0)
        if openIn <= 0 then
            openIn = nil
            local what = telly.opens or { openBig, "menu M" }
            telly.opens = nil
            local okM, errM = pcall(what[1], what[2])
            if not okM then vise.log("VCL|MENU|ERROR|" .. tostring(errM)) end
        end
    end
    if furnishIn then
        furnishIn = furnishIn - (dt or 0)
        if furnishIn <= 0 and (not furnish or furnish.pages_ready == nil or furnish.pages_ready()) then
            furnishIn = nil
            local up = shown()                         -- the app reads the same keys: put away first
            if up then pcall(up.close, up, "furnishing") end
            if furnish then
                local okF, errF = pcall(furnish.open, "menu M")
                if not okF then vise.log("VCL|INT|ERROR|open|" .. tostring(errF)) end
            else
                UI.notify("Furnishing did not start. Restart the game to try again.")
            end
        end
    end
    -- Another save is being loaded in the middle of a passage: nothing of it is left on the screen.
    if remote and remote.job and (not core.ready or remoteGen ~= nil and remoteGen ~= core.gen) then
        remote:abandon()
        remoteCurtain = 0
        if not core.ready and entryPort then pcall(entryPort.view_tick, dt) end
    end
    if telly.parking and telly.parking.trip and not core.ready then telly.parking:abandon() end
    if remote and core.ready then
        if remoteGen ~= core.gen then                   -- perhaps saved inside a home ; the save has its own weather
            remoteGen = core.gen
            remote:look_again()
            if telly.parking then telly.parking:abandon() end
            if telly.weather then telly.weather:forget() end
        end
        -- A passage moves the player: the app (and its tablet, view and hold) is put away first, and he gets up.
        if remote.job and big:is_open() then pcall(big.close, big, "passage") end
        if remote.job and living and living:active() then pcall(living.release, living, "travel") end
        -- Under guard: never left frozen, in the dark or in the void by a fault of ours, however often it comes.
        if not remote:step(dt) then remoteCurtain = 0 end
        if telly.parking then
            telly.parking:step(dt)
            if telly.parking:dark() and big:is_open() then pcall(big.close, big, "passage") end
        end
        if telly.villas then telly.villas:step(dt) end
        if telly.full then pcall(telly.full.tick, telly.full, dt, (furnish.where())) end
        if telly.weather == nil then                    -- no rain through the ceiling of a home (vcl_weather)
            local okR, made = pcall(function()
                return require("vcl_weather").new({ port = Ports.weather(), log = vise.log, on = function() return passagePrefs.get("rain") ~= true end })
            end)
            telly.weather = okR and made or false
            if not okR then vise.log("VCL|WEATHER|ERROR|" .. tostring(made)) end
        end
        if telly.weather then telly.weather:tick(dt, remote.inside ~= nil or telly.parking ~= nil and telly.parking.inside ~= nil or telly.villas ~= nil and telly.villas:covered()) end
        if entryPort then pcall(entryPort.view_tick, dt) end
    end
    if furnish then
        local okI, errI = pcall(furnish.tick, dt)
        if not okI and furnishErrors < 5 then
            furnishErrors = furnishErrors + 1
            vise.log("VCL|INT|ERROR|tick|" .. tostring(errI))
        end
    end
    if life then life:_guard("hands", life.hands, life, dt) end
    -- Before the televisions and the furniture: they share the key E.
    if telly.fridge and core.ready then
        if telly.cold_gen ~= core.gen then      -- another save: he is given back
            if telly.cold_gen ~= nil then telly.fridge:forget() end
            telly.cold_gen = core.gen
        end
        telly.fridge:step(dt)
    end
    if telly.tv and core.ready then
        if telly.gen ~= core.gen then           -- another save: no TV of the other one stays on
            if telly.gen ~= nil then telly.tv:forget() end
            telly.gen = core.gen
        end
        telly.tv:step(dt)
    end
    if core.ready then
        for _, n in ipairs(wall.names) do
            local m = wall[n]
            if m then
                if wall.gen ~= nil and wall.gen ~= core.gen then m:forget() end     -- another save: its own colours and blinds
                m:step(dt)
                for id in pairs(m.homes) do if not core:owns(id) then m:forget(id) end end      -- sold
            end
        end
        wall.gen = core.gen
    end
    if living and core.ready then
        if livingGen ~= core.gen then           -- another save: the lights of the homes are read again
            if livingGen ~= nil then
                pcall(living.release, living, "save")
                rooms:forget()
            end
            livingGen = core.gen
        end
        pcall(living.step, living, dt)
        pcall(rooms.tick, rooms, dt)
        for id in pairs(rooms.homes) do if not core:owns(id) then rooms:forget(id) end end      -- sold
    end
    if trialTools then pcall(trialTools.tick, trialTools, dt) end
    if life then life:before(dt) end
    if telly.garage then
        local okG, errG = pcall(telly.garage.tick, telly.garage, dt, travel.pressed() and not (telly.parking and telly.parking:has_key()))
        if not okG and telly.garage_said ~= tostring(errG) then
            telly.garage_said, lifeHints.garage = tostring(errG), nil
            vise.log("VCL|GARAGE|ERROR|tick|" .. telly.garage_said)
        end
        if telly.workshop then
            local okW, errW = pcall(telly.workshop.tick, telly.workshop, dt)
            if not okW and telly.workshop_said ~= tostring(errW) then
                telly.workshop_said = tostring(errW)
                vise.log("VCL|WORKSHOP|ERROR|tick|" .. telly.workshop_said)
            end
        end
    end
    local lease_dt = trialTools and dt * trialTools:pace() or dt        -- the time of the leases, faster on demand in trial mode
    local okR, errR = pcall(rentals.tick, rentals, lease_dt)
    if not okR and not rentals.failed then
        rentals.failed = true
        vise.log("VCL|RENT|ERROR|" .. tostring(errR))
    end
    if life then
        life:after(lease_dt)
    else
        local okN, errN = pcall(incidents.tick, incidents, dt)
        if not okN and not incidents.failed then
            incidents.failed = true
            vise.log("VCL|INC|ERROR|" .. tostring(errN))
        end
    end
    if development then
        local okD, errD = pcall(development.tick, development, lease_dt)
        if not okD and not development.failed then
            development.failed = true
            vise.log("VCL|DEV|ERROR|" .. tostring(errD))
        end
    end
    if life then life:work(dt) end
    local okP, errP = pcall(phone.tick, phone, dt)
    if not okP and not phone.failed then
        phone.failed = true
        vise.log("VCL|PHONE|ERROR|" .. tostring(errP))
    end
    local okT, errT = pcall(tool.tick, tool)
    if not okT then tool.job = nil vise.log("VCL|TOOL|ERROR|" .. tostring(errT)) end
    if telly.guide then
        local okG, errG = pcall(telly.guide.step, telly.guide, dt)
        if not okG then
            telly.guide = nil
            vise.log("VCL|GUIDE|ERROR|" .. tostring(errG))
        end
    end
    if UI.panel_tick then UI.panel_tick(dt) end
    UI.tick(dt)
    -- After the side menu's own frame, so that both count their pieces in the same frame.
    -- The phone stays in the character's hand when the player goes from our app to the side menu (no call with
    -- an established signature puts it away): while our menus or a placement have the keys, the game's own
    -- phone must not move under them. Seen in game on 24 Dec 2026: without this the phone followed the arrows.
    if not screen:is_open() and ((UI.busy ~= nil and UI.busy() == true) or (furnish and furnish.busy and furnish.busy()) or big:is_open()) then
        pcall(function() if phonePort.find() then phonePort.block() end end)
        -- With no phone in the hand the arrows still brought the game's health bars and money over the side menu
        -- (seen in game on 28 Dec 2026).
        pcall(Ports.no_arrow_action)
    end
    -- While our app is up, Enter and Space must not make the character act (same list as in the edit mode, seen
    -- working in game there).
    if screen:is_open() and bigView.block then pcall(bigView.block) end
    local okS, errS = pcall(screen.tick, screen, dt, phonePort.down, phonePort.tapped)
    if not okS and not screen.failed then
        screen.failed = true
        vise.log("VCL|PHONE|SCREEN|ERROR|" .. tostring(errS))
    end
    -- VCL's own phone: the same list of the game's actions is off while it is up (the arrow that takes the game's
    -- phone out among them), and a click must not make the character strike.
    if big:is_open() and bigView.block then pcall(bigView.block) end
    -- Whether it is open or not: the way back, what is still to be given back, the keys still down.
    if bigPort.update then
        local okU, errU = pcall(bigPort.update, dt)
        if not okU and not big.tablet_failed then
            big.tablet_failed = true
            vise.log("VCL|TABLET|ERROR|" .. tostring(errU))
        end
    end
    local okB, errB = pcall(big.tick, big, dt, bigPort.down, bigPort.tapped)
    if not okB and not big.failed then
        big.failed = true
        vise.log("VCL|PHONE|BIG|ERROR|" .. tostring(errB))
    end
end
do
    local first
    first, telly.on_tick = require("vcl_memory").staying(vise.on_tick, vise.wait)
    -- A handler of its own, which goes on when the one below is stopped for good: nobody stays frozen or unseen.
    first(function() bigPort.guard() end)
end
require("vcl_memory").kept({ run = telly.main, on_tick = telly.on_tick, log = vise.log })    -- one tick too long is not the end of all of the above
-- The model of the tablet is loaded ahead, so that the first opening is as quick as the others. A fault stops only this.
local warmed = bigPort.warm ~= nil
telly.on_tick(function(dt)
    if not warmed then return end
    local okW, errW = pcall(bigPort.warm, dt)
    if not okW then
        warmed = false
        vise.log("VCL|TABLET|MODEL|ERROR|" .. tostring(errW))
    end
end)
-- The tenants in person: a handler of their own, so that whoever was asked of the game is taken away whatever happens above.
if life and life.people then
    telly.on_tick(function(dt) if life.people then life.people:tick(dt) end end)
end
-- The promotional shots (vcl_cinema): nothing is done before the event "vcl.cinema" asks for one. A handler of its own.
do
    local cinema, asked = nil, vise.storage.get("vcl_cinema_open") ~= nil and {} or nil
    local function make()
        local port = require("vcl_cinema_port")
        local say = UI.notify
        cinema = require("vcl_cinema").new({ log = vise.log, say = function(text) say(text) end,
            port = port.new(Ports.props(), Ports.travel(), { log = vise.log, get = vise.storage.get, set = vise.storage.set,
                emit = function(name, payload) vise.events.emit(name, payload) end }),
            hooks = port.hooks({ trial = trial and true or false, core = core, looks = looks, rows = remoteHomes, travel = travel,
                remote = function() return remote end, furnish = function() return furnish end, living = function() return living end,
                tools = function() return trialTools end, big = big, big_port = bigPort, screen = screen, open_big = openBig }) })
        UI.notify = function(text, ...)
            if cinema:quiet() then return vise.log("VCL|CINEMA|UNSAID|" .. tostring(text)) end
            return say(text, ...)
        end
        telly.cinema = cinema
    end
    local ok, err = pcall(function()
        vise.events.on("vcl.cinema", function(p)
            -- In trial mode only: the camera, the hour and the weather of the real game are never touched.
            if trial or type(p) == "table" and p.cmd == "stop" then
                if cinema then return cinema:hear(p) end
                asked = asked or {}
                asked[#asked + 1] = p
                return
            end
            vise.log("VCL|CINEMA|refused|trial mode only")
        end)
        vise.events.on("vise.mods.restore_all", function() if cinema then cinema:hear({ cmd = "stop", why = "restore all" }) end end)
        telly.on_tick(function(dt)
            if asked then
                local list = asked
                asked = nil
                local okM, errM = pcall(make)
                if not okM then
                    cinema = nil
                    return vise.log("VCL|CINEMA|ERROR|start|" .. tostring(errM))
                end
                for _, p in ipairs(list) do cinema:hear(p) end
            end
            if cinema then cinema:step(dt) end
        end)
    end)
    if not ok then vise.log("VCL|CINEMA|ERROR|start|" .. tostring(err)) end
end
-- When the script stops, the doors we locked go back to how the game had them.
-- Our furniture objects are removed too (the items stay in the save and come back at the next start).
if vise.on_unload then
    vise.on_unload(function()
        if telly.cinema then telly.cinema:unload() end
        -- The player first: nothing that breaks below may leave him frozen, unseen or behind our view.
        pcall(bigPort.release, "unload")
        if prompt then pcall(prompt.close, prompt) end
        if telly.fridge then pcall(telly.fridge.unload, telly.fridge) end
        if telly.tv then pcall(telly.tv.unload, telly.tv) end
        for _, n in ipairs(wall.names) do if wall[n] then pcall(wall[n].unload, wall[n]) end end
        if living then
            pcall(living.unload, living)
            pcall(rooms.flush, rooms)
        end
        if trialTools then pcall(trialTools.unload, trialTools) end
        if telly.villas then pcall(telly.villas.release, telly.villas) end
        if telly.parking then pcall(telly.parking.release, telly.parking) end
        if telly.workshop then pcall(telly.workshop.unload, telly.workshop) end
        if telly.garage then pcall(telly.garage.unload, telly.garage) end
        if life then pcall(life.unload, life) end
        doors:release()
        if remote then pcall(remote.release, remote) end
        if telly.weather then pcall(telly.weather.unload, telly.weather) end
        pcall(screen.close, screen, "unload")
        pcall(big.close, big, "unload")
        map:release()
        if furnish then pcall(furnish.unload) end
    end)
end
vise.log("VCL|CORE|READY|schema=" .. Core.SCHEMA .. "|catalog=" .. tostring(core.catalog_ok))
