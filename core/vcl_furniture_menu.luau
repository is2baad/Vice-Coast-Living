-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL Interiors menu: "Furnishing" for the property the player stands in.
-- The menu library (VISE's ui_kit) is passed as an argument, as in vcl_menu, so this is tested outside the game.
-- Sub-menus fill themselves when opened (on_open + set_rows): the catalog holds about 2 000 rows and building
-- them all at once would cost more than a script may spend in one tick.
-- Player-facing strings are in English.

local Lights = require("vcl_lights")
local Direct = require("vcl_memory").spare("vcl_direct")
local Placement = require("vcl_memory").spare("vcl_placement")
local Full = require("vcl_home_full")

local FM = {}

FM.TITLE = "Furnishing"
FM.MOST = 400               -- pieces a home (vcl_interiors, MAX_ITEMS)
-- What players look for, and the words the names of the pieces are made of (each one gives results: tested on the real catalog).
FM.WORDS = { "sofa", "chair", "table", "desk", "bed", "lamp", "light", "tv", "rug", "plant", "shelf", "cabinet", "mirror", "clock", "painting",
    "poster", "stool", "bench", "fridge", "sink", "book", "vase", "speaker", "pillow", "bottle", "gym" }

local REFUSALS = {
    not_ready = "The furniture is not read yet. Try again in a moment.",
    readonly = "This furniture was saved by a newer version of Vice Coast Living. Update it to change it.",
    corrupt = "The saved furniture cannot be read. Nothing was erased.",
    not_owned = "This home is not yours. Buy it first, then furnish it.",
    unknown_property = "This home cannot be furnished.",
    unknown_item = "This piece is no longer there.",
    storage_full = "No room left in the save for furniture: remove a piece first.",
    plan_full = "No room left in the save for this plan. Nothing was imported: remove some furniture first, here or in another home.",
    same_spot = "The same piece is already exactly here.",
    limit = "This home is full. Remove something first.",
    kept = "This piece is kept but not shown: this home is full. Remove something first.",
    out_of_range = "Too far from the home. Go inside, then try again.",
    not_loaded = "This piece is still appearing. Get closer and try again.",
    nothing = "Nothing to undo.",
    write_failed = "This home could not be exported. Nothing changed. Try again in a moment.",
    outside = "This layout does not fit here: it would stick out of the home. Nothing was placed.",
    empty = "There is no furniture to keep.",
    full = "No room for another layout: forget one first.",
    other_property = "The plan from VCL Studio is for another home.",
    not_a_project = "What is waiting is not a plan from VCL Studio. Send it again from the Studio.",
    newer = "This plan was made with a newer VCL Studio. Update VCL first.",
    damaged = "The plan from VCL Studio is damaged. Nothing was imported. Send it again.",
    bad_model = "The plan holds a piece that cannot be placed. Nothing was imported. Use Check in the Studio.",
    no_property = "The plan does not say which home it is for. Choose the home in the Studio, then send it again.",
    bad_wall = "The plan holds a partition that cannot be built. Nothing was imported. Use Check in the Studio.",
    walls = "The partitions could not be saved. Nothing was imported. Try again in a moment.",
    no_player = "Your position is unknown right now. Try again in a moment.",
    no_camera = "The view is not available right now. Try again in a moment.",
    at_work = "The doors are being fitted already. Wait a moment.",
    unavailable = "Not available right now. Try again in a moment.",
    too_large = "No room left in the save for partitions. Nothing changed. Remove some first.",
}

function FM.message(code)
    if string.find(tostring(code), "^partitions") then return "The partitions of this home cannot be read. Nothing was exported." end
    return REFUSALS[code] or "This did not work. Nothing changed. Try again in a moment."
end

-- A sub-menu whose rows are built when it opens.
-- Rows get an id (their label) so that the selection stays on the same row when the player comes back.
local function lazy(UI, title, build, footer)
    return UI.menu(title, {}, { footer = footer, on_open = function(menu)
        local rows = build()
        for _, r in ipairs(rows) do
            if r.id == nil then r.id = r.label end
        end
        menu:set_rows(rows)
    end })
end

local function percent(used, room)
    if room <= 0 then return "0 %" end
    return math.floor(used * 100 / room + 0.5) .. " %"
end

-- s: { small (nil while they are being counted), resting, mode }
function FM.small_text(s)
    if (s.resting or 0) > 0 then
        return s.resting .. (s.small and (" of " .. math.max(s.small, s.resting)) or "") .. " resting, to keep the game smooth"
    end
    return (s.small and (s.small .. ", ") or "") .. (s.mode == "all" and "always standing" or "all standing")
end

-- What fitting the doors gave: f = { given, replaced, sliding, had, wide, blocked } (vcl_inner_doors, D.fitter).
function FM.fitted_text(f)
    local free = f.wide + f.blocked
    local why = f.blocked == 0 and "too wide or too narrow for a door" or f.wide == 0 and "no door can open there" or "too wide, or no door can open there"
    local rest = free > 0 and ("  " .. free .. (free == 1 and " opening stays free: " or " openings stay free: ") .. why .. ".") or ""
    local replaced, sliding = f.replaced or 0, f.sliding or 0
    if f.given == 0 then return ((f.had or 0) > 0 and free == 0 and "Every door that is there opens as well as it can." or "No door fitted.") .. rest end
    if replaced > 0 then
        rest = "  " .. (replaced == f.given and (replaced == 1 and "It replaces" or "They replace") or replaced .. (replaced == 1 and " replaces" or " replace"))
            .. (replaced == 1 and " a door that could not open fully." or " doors that could not open fully.") .. rest
    end
    if sliding > 0 then rest = "  " .. (sliding == f.given and (sliding == 1 and "It slides" or "They slide") or sliding .. (sliding == 1 and " slides" or " slide")) .. " along the wall." .. rest end
    return f.given .. (f.given == 1 and " door fitted. It appears" or " doors fitted. Each one appears") .. " once you are 2 m away from it." .. rest
end

-- ctx: { id, name, interiors, runtime, catalog, editor, steps, turns,
--        start(model, like) -> ok, code ; edit(uid, with) -> ok, code ; replace(uid, model) -> new uid or nil, code (optional) ;
--        piece (optional): the uid edit mode points at or has selected ; type_word() (optional): waits for a word at the keyboard ;
--        last (optional): a table that lives as long as the script, for the page of the catalog he was on ; notify(text) ; reopen() ;
--        performance { summary() -> { small, resting, mode }, set("auto" | "all") } (optional) ;
--        controls { list() -> { { action, label, key } }, rebind(action), reset() } (optional) }
-- only: "catalog", "controls" or "find" gives that page alone (the catalog key of edit mode, the Controls page after a
-- key was chosen, the pieces that hold `word`); a home that cannot be furnished gives its status page whatever is asked.
function FM.build(ctx, UI, only, word)
    local int, cat = ctx.interiors, ctx.catalog
    local rows = {}
    local function refuse(code) ctx.notify(code == "limit" and Full.text(ctx.interiors:count(ctx.id)) or FM.message(code)) end

    local why = int:blocked(ctx.id)
    if why == "corrupt" then
        rows[#rows + 1] = UI.info("Status", REFUSALS.corrupt)
        rows[#rows + 1] = UI.action("Start again from an empty home", function()
            UI.confirm("Erase the unreadable furniture?", "All the furniture saved in this game will be lost.\nThis cannot be undone.", function(yes)
                if not yes then return end
                ctx.notify(int:reset_corrupt() and "Furniture reset." or "Not possible right now.")
                UI.close_all()
            end)
        end)
        return UI.menu(FM.TITLE, rows)
    elseif why then
        rows[#rows + 1] = UI.info("Status", FM.message(why))
        return UI.menu(FM.TITLE, rows)
    end

    local function place(model)
        local ok, code = ctx.start(model)
        if not ok then refuse(code) end
    end

    -- The name on the left, the size on the right (width x depth x height, in centimetres), the rest at the foot of the list.
    -- group: the page it is on. A piece called after its group ("Office furniture and supplies 2d poster 01") does not repeat it.
    local function sized(row, e)
        row.badge = cat.size_short(e)
        return row
    end
    local function entry_row(e, group)
        local label = Placement.short_name(e.name, group)
        local detail = cat.size_text(e)
        if #e.models < 2 then
            return sized(UI.action(label, function() place(e.models[1]) end, { detail = detail }), e)
        end
        -- Several colours or finishes: the row opens the list of its variants, one row each.
        local star = e.pattern:find("*", 1, true)
        local row = sized(UI.submenu(label .. "  (" .. #e.models .. ")", lazy(UI, label, function()
            local out = {}
            for i, m in ipairs(e.models) do
                local letter = star and m:sub(star, star):upper() or tostring(i)
                out[#out + 1] = UI.action("Colour " .. letter, function() place(m) end, { detail = detail })
            end
            return out
        end, "The same piece in other colours or finishes.")), e)
        row.detail = detail .. "  |  " .. #e.models .. " colours"
        return row
    end

    local function model_rows(models, empty)
        local out = {}
        for _, m in ipairs(models) do
            local e = cat:def(m)
            out[#out + 1] = UI.action(cat:label(m), function() place(m) end, { detail = e and cat.size_text(e) or m })
        end
        if #out == 0 then out[1] = UI.info(empty, "") end
        return out
    end

    -- The pieces whose name holds a word.
    local function found_menu(text)
        return lazy(UI, "Find: " .. text, function()
            local out = {}
            for _, e in ipairs(cat:search(text)) do out[#out + 1] = entry_row(e, e.sub and e.sub.name) end
            if #out == 0 then out[1] = UI.info("Nothing with that word", "Try a shorter one") end
            if ctx.type_word then out[#out + 1] = UI.action("Type another word", function() ctx.type_word() end) end
            return out
        end, "Width x depth x height, in cm.")
    end
    if only == "find" then return found_menu(word or "") end

    local last = ctx.last or {}
    local function sub_menu(c, s)
        return lazy(UI, s.name, function()
            last.cat, last.sub, last.name = c.id, s.id, s.name
            local items = {}
            for _, e in ipairs(cat:entries(c.id, s.id)) do items[#items + 1] = entry_row(e, s.name) end
            if #items == 0 then items[1] = UI.info("Nothing here", "") end
            return items
        end, "Width x depth x height, in cm.")
    end
    local function catalog_menu()
        return lazy(UI, "Catalog", function()
            local out = {}
            if last.sub then out[1] = UI.submenu("Back to " .. last.name, sub_menu({ id = last.cat }, { id = last.sub, name = last.name })) end
            out[#out + 1] = UI.submenu("Find a piece", lazy(UI, "Find a piece", function()
                local words = {}
                if ctx.type_word then words[1] = UI.action("Type a word", function() ctx.type_word() end) end
                for _, w in ipairs(FM.WORDS) do words[#words + 1] = UI.submenu(w == "tv" and "TV" or string.upper(string.sub(w, 1, 1)) .. string.sub(w, 2), found_menu(w)) end
                return words
            end))
            local recent, fav = cat:recents(), cat:favorites()
            if #recent > 0 then out[#out + 1] = UI.submenu("Used recently  (" .. #recent .. ")", lazy(UI, "Used recently", function() return model_rows(cat:recents(), "Nothing yet") end)) end
            if #fav > 0 then out[#out + 1] = UI.submenu("Favourites  (" .. #fav .. ")", lazy(UI, "Favourites", function() return model_rows(cat:favorites(), "No favourite yet") end)) end
            for _, c in ipairs(cat:categories()) do
                out[#out + 1] = UI.submenu(c.name .. "  (" .. c.count .. ")", lazy(UI, c.name, function()
                    local subs = {}
                    for _, s in ipairs(cat:subs(c.id)) do subs[#subs + 1] = UI.submenu(s.name .. "  (" .. s.count .. ")", sub_menu(c, s)) end
                    return subs
                end))
            end
            return out
        end, "All of it is free. " .. (ctx.most and ctx.most() and "This home holds " .. math.min(ctx.most(), FM.MOST) .. " pieces." or ""))
    end
    if only == "catalog" then return catalog_menu() end

    -- Controls: one row a key; choosing a row waits for the new key.
    local function controls_menu()
        return lazy(UI, "Controls", function()
            local out = {}
            for _, c in ipairs(ctx.controls.list()) do
                out[#out + 1] = UI.action(c.label .. ":  " .. c.key, function() ctx.controls.rebind(c.action) end,
                    { detail = "Choose this row, then press the new key. Backspace keeps the current one." })
                out[#out].id = "key:" .. c.action
            end
            out[#out + 1] = UI.action("Back to the default keys", function()
                ctx.controls.reset()
                ctx.notify("The default keys are back.")
            end)
            return out
        end, "Keyboard only. Mouse buttons and the gamepad keep their own.")
    end
    if only == "controls" then return ctx.controls and controls_menu() or nil end

    -- Status
    local used, room, saved = int:usage()
    local n = int:count(ctx.id)
    local st = ctx.runtime:status(ctx.id)
    rows[#rows + 1] = UI.info("Home", ctx.name)
    local most, kept = math.min(ctx.most and ctx.most() or FM.MOST, FM.MOST), ctx.runtime.kept and ctx.runtime:kept(ctx.id) or 0
    rows[#rows + 1] = UI.info("Pieces", n .. " / " .. most .. (kept > 0 and "  (" .. kept .. " kept, not shown)" or "") .. (st.loading > 0 and ("  (" .. st.loading .. " loading)") or "")
        .. ((st.slow or 0) > 0 and ("  (" .. st.slow .. " slow to appear)") or "")
        .. (st.invalid > 0 and ("  (" .. st.invalid .. " not in this version of the game)") or ""))
    -- Small decor put to rest when the game runs slow in this home (vcl_performance)
    local perf = ctx.performance and ctx.performance.summary() or nil
    if perf then
        rows[#rows + 1] = UI.info("Small objects", FM.small_text(perf))
    end
    rows[#rows + 1] = UI.info("Room in the save", percent(used, room) .. " used" .. (saved and "" or "  (saving)"))

    -- Edit mode: a pointer over a locked view, or the crosshair in the free view
    if ctx.direct then
        local locked = ctx.view_locked == nil or ctx.view_locked() == true
        rows[#rows + 1] = UI.action("Edit mode: point, carry, remove", function() ctx.direct() end,
            { detail = locked and "Hold the left button on a piece: carry it. Hold the right button: turn the view. Backspace: close."
                or "Hold the left button on a piece: carry it. Delete: remove it. Right click: close." })
        if ctx.set_view_locked then
            rows[#rows + 1] = UI.toggle("Edit mode with a pointer", locked, function(on) ctx.set_view_locked(on == true) end,
                { detail = "On: the view stands still and the mouse moves a pointer. Off: you walk and aim." })
        end
    end

    -- What can be done with one piece.
    local moved = {}            -- [uid] = the piece that took its place (another colour, a similar one): the page behind still has the old one
    local function piece_rows(uid)
        while moved[uid] and not int:get(ctx.id, uid) do uid = moved[uid] end
        local it = int:get(ctx.id, uid)
        if not it then return { UI.info("This piece is no longer there", "") } end
        local e = cat:def(it.model)
        local function edit(with)
            local ok, code = ctx.edit(uid, with)
            if not ok then refuse(code) end
        end
        -- The other models, tried in its place one after the other: the list stays open, the piece changes in the room behind it.
        local function swap(model)
            local new, code = ctx.replace(uid, model)
            if not new then return refuse(code) end
            if new ~= uid then moved[uid] = new end
            uid = new
            ctx.notify(cat:label(model) .. " is in its place. To go back: Furnishing, Undo.")
        end
        local out = {
            UI.action("Move", function() edit() end),
            UI.action("Move with what is around it", function() edit("around") end, { detail = "A table with its chairs, a desk with what is on it." }),
            UI.action("Duplicate", function()
                local new, code = int:duplicate(ctx.id, uid, 0.5, 0.5, 0)
                if not new then return refuse(code) end
                local ok, c2 = ctx.edit_soon(new)
                if ok == false then refuse(c2) end
            end),
        }
        if ctx.replace and e then
            if #e.models > 1 then
                out[#out + 1] = UI.submenu("Colours  (" .. #e.models .. ")", lazy(UI, "Colours", function()
                    local list = {}
                    local star = e.pattern:find("*", 1, true)
                    for i, m in ipairs(e.models) do
                        list[i] = UI.action("Colour " .. (star and m:sub(star, star):upper() or tostring(i)), function() swap(m) end)
                    end
                    return list
                end, "The piece keeps its place."))
            end
            if e.cat and e.sub then
                out[#out + 1] = UI.submenu("Replace by a similar one", lazy(UI, e.sub.name, function()
                    local list = {}
                    for _, o in ipairs(cat:entries(e.cat.id, e.sub.id)) do
                        if o.models[1] ~= e.models[1] then
                            list[#list + 1] = sized(UI.action(Placement.short_name(o.name, e.sub.name), function() swap(o.models[1]) end, { detail = cat.size_text(o) }), o)
                        end
                    end
                    if #list == 0 then list[1] = UI.info("There is no other one", "") end
                    return list
                end, "It takes the place and the turn of the one you have."))
            end
        end
        out[#out + 1] = UI.toggle("Solid", not it.ghost, function(on)
            local now = int:get(ctx.id, uid)
            local ok, code = int:move(ctx.id, uid, nil, nil, nil, nil, Lights.ghost(now and now.flags or it.flags, not on))
            if not ok then refuse(code) end
        end, { detail = "Off: you walk through it." })
        out[#out + 1] = UI.submenu("Light", lazy(UI, "Light", function()
            local now = int:get(ctx.id, uid) or it
            local lit, colour, strong = Lights.read(now.flags)
            local names = {}
            for i, c in ipairs(Lights.COLOURS) do names[i] = c.name end
            local function set(a, b, c)
                local cur = int:get(ctx.id, uid) or it
                local ok, code = int:move(ctx.id, uid, nil, nil, nil, nil, Lights.write(cur.flags, a, b, c))
                if not ok then refuse(code) end
            end
            return {
                UI.toggle("On", lit, function(on) lit = on set(lit, colour, strong) end),
                UI.choice("Colour", names, colour + 1, function(_, i) colour = i - 1 set(lit, colour, strong) end),
                UI.toggle("Strong", strong, function(on) strong = on set(lit, colour, strong) end),
            }
        end, "It shines from the top of the piece. The eight nearest lights are on at once."))
        out[#out + 1] = UI.toggle("Favourite", cat:is_favorite(it.model), function(on)
            local now = int:get(ctx.id, uid) or it
            if not cat:favorite(now.model, on) then ctx.notify("The favourites list is full. Take one off first.") end
        end)
        out[#out + 1] = UI.action("Delete", function()
            local ok, code = int:remove(ctx.id, uid)
            if not ok then return refuse(code) end
            ctx.notify("Piece removed. To put it back: Furnishing, Undo.")
            ctx.reopen()
        end)
        return out
    end
    if ctx.piece and int:get(ctx.id, ctx.piece) then
        local label = cat:label(int:get(ctx.id, ctx.piece).model)
        rows[#rows + 1] = UI.submenu("This piece: " .. label, lazy(UI, label, function() return piece_rows(ctx.piece) end))
    end

    -- Catalog
    rows[#rows + 1] = UI.submenu("Catalog", catalog_menu())

    -- My furniture
    rows[#rows + 1] = UI.submenu("My furniture  (" .. n .. ")", lazy(UI, "My furniture", function()
        local out = {}
        for i, it in ipairs(int:list(ctx.id)) do
            local label = i .. ". " .. cat:label(it.model)
            out[#out + 1] = UI.submenu(label, lazy(UI, cat:label(it.model), function() return piece_rows(it.uid) end))
        end
        if #out == 0 then out[1] = UI.info("No furniture here", "Open the Catalog to place some") end
        return out
    end))

    rows[#rows + 1] = UI.submenu("Favourites", lazy(UI, "Favourites", function()
        return model_rows(cat:favorites(), "No favourite yet")
    end))
    rows[#rows + 1] = UI.submenu("Recent", lazy(UI, "Recent", function()
        return model_rows(cat:recents(), "Nothing yet")
    end))

    if ctx.presets then
        rows[#rows + 1] = UI.submenu("Presets", lazy(UI, "Presets", function() return ctx.presets(UI) end))
    end

    -- Compositions: the furniture of this home kept as a group
    if ctx.compositions then
        rows[#rows + 1] = UI.submenu("Layouts", lazy(UI, "Layouts", function()
            local out = {}
            if n > 0 then
                out[#out + 1] = UI.action("Keep this furniture as a layout  (" .. n .. ")", function()
                    local count, code = ctx.compositions.keep(ctx.name .. " " .. (#ctx.compositions.list() + 1))
                    if not count then return refuse(code) end
                    ctx.notify("Layout kept. You can place it in any home you own.")
                    ctx.reopen()
                end)
            end
            for i, c in ipairs(ctx.compositions.list()) do
                out[#out + 1] = UI.submenu(c.name .. "  (" .. #c.items .. ")", lazy(UI, c.name, function()
                    return {
                        UI.action("Place around me", function()
                            local res, code = ctx.compositions.put(c)
                            if not res then return refuse(code) end
                            ctx.notify(res.placed .. (res.placed == 1 and " piece" or " pieces") .. " placed. To take them all back: Furnishing, Undo.")
                            ctx.reopen()
                        end),
                        UI.action("Forget this layout", function()
                            UI.confirm("Forget this layout?", c.name .. "\nThe furniture in your homes stays.\nThis cannot be undone.", function(yes)
                                if not yes then return end
                                ctx.compositions.forget(i)
                                ctx.notify(c.name .. " is forgotten.")
                                ctx.reopen()
                            end)
                        end),
                    }
                end))
            end
            if #out == 0 then out[1] = UI.info("No layout yet", "Place some furniture first") end
            return out
        end, "Your furniture, kept to use in another home. It has to fit there."))
    end

    -- VCL Studio: the editor in the browser
    if ctx.studio then
        rows[#rows + 1] = UI.submenu("VCL Studio", lazy(UI, "VCL Studio", function()
            local out = {
                UI.action("Export this home to VCL Studio", function()
                    local count, code = ctx.studio.export()
                    if not count then return refuse(code) end
                    ctx.notify("Home exported. Open VCL Studio and click From the game.")
                end),
            }
            -- A Private Lift in the plan: the home has it once it is paid for, and keeps the lobby until then.
            local lift = ctx.studio.lift and ctx.studio.lift() or nil
            if lift then
                local price = require("vcl_memory").spare("vcl_menu").money(lift.price)
                out[#out + 1] = UI.action("Buy the Private Lift of the plan  (" .. price .. ")", function()
                    UI.confirm("Buy the Private Lift?", price .. " from BuckMe, not refunded.\nIt opens in this home, where the plan puts it.", function(yes)
                        if not yes then return end
                        local ok, why = lift.buy()
                        ctx.notify(ok and "The Private Lift is yours: it opens in this home now." or why .. " This home keeps the lobby.")
                        ctx.reopen()
                    end)
                end)
            end
            local p, code = ctx.studio.waiting()
            if p then
                local function take(mode)
                    local res, why = ctx.studio.import(mode)
                    if not res then return refuse(why == "storage_full" and "plan_full" or why) end
                    local text = "Plan imported: " .. res.placed .. (res.placed == 1 and " piece" or " pieces")
                    if (res.walls or 0) > 0 then text = text .. ", " .. res.walls .. (res.walls == 1 and " partition" or " partitions") end
                    -- What does not stand in the home, or stands twice on the same spot, is left out.
                    local left = res.outside + (res.same_spot or 0) + (res.walls and res.walls_outside or 0)
                    if left > 0 then text = text .. ", " .. left .. " left out (outside the home, or there twice)" end
                    if res.lift == "placed" then text = text .. ". Your Private Lift moved" end
                    ctx.notify(text .. ". Not as you like? Undo." .. (res.lift_why and " " .. res.lift_why .. " It stays as it was." or "")
                        .. (res.lift == "wanted" and " The Private Lift is not paid yet: Furnishing, VCL Studio, Buy." or ""))
                    ctx.reopen()
                end
                out[#out + 1] = UI.info("Plan waiting", #p.items .. " pieces" .. (p.walls and (", " .. #p.walls .. " partitions") or ""))
                local bare = n == 0 and not (ctx.walls and ctx.walls.count() > 0)
                out[#out + 1] = UI.action(bare and "Import it here" or "Import and replace the furniture", function()
                    if bare then return take("replace") end          -- nothing to lose: nothing to ask
                    if ctx.studio.check then                         -- refused before the question, not after his yes
                        local fine, why = ctx.studio.check("replace")
                        if not fine then return refuse(why == "storage_full" and "plan_full" or why) end
                    end
                    UI.confirm("Replace the furniture?", n .. " here now, " .. #p.items .. " in the plan.\nTo go back: Furnishing, Undo.", function(yes)
                        if yes then take("replace") end
                    end)
                end)
                if not bare then out[#out + 1] = UI.action("Import and keep the furniture too", function() take("add") end) end
            else
                out[#out + 1] = UI.info("Plan waiting", code == "nothing" and "None. In the Studio: Send to the game" or FM.message(code))
            end
            return out
        end, "Undo takes an import back. What is outside the home is left out."))
    end

    -- Doors in the openings of the partitions
    local free, had = 0, 0
    if ctx.walls and ctx.walls.doors then free, had = ctx.walls.doors() end
    if free + had > 0 then
        rows[#rows + 1] = UI.action("Fit doors in the openings  (" .. (free > 0 and free .. " without a door" or "check the " .. had .. " fitted") .. ")", function()
            local ok, code = ctx.walls.fit_doors()
            if not ok then return refuse(code) end
            UI.close_all()
        end, { detail = free > 0 and "Each opening gets a door where one can open. To undo: Partitions, Put back."
            or "A door that is blocked is replaced by one that can open, or slide." })
    end
    if had > 0 then
        rows[#rows + 1] = UI.action("Take the doors out  (" .. had .. ")", function()
            local n, code = ctx.walls.take_doors()
            if not n then return refuse(code) end
            ctx.notify(n .. (n == 1 and " door" or " doors") .. " taken out. To undo: Partitions, Put back.")
            ctx.reopen()
        end)
    end

    -- Partitions (VCL Architect): drawn in VCL Studio, removed or put back here
    if ctx.walls and (ctx.walls.count() > 0 or ctx.walls.can_revert()) then
        rows[#rows + 1] = UI.submenu("Partitions", lazy(UI, "Partitions", function()
            local count = ctx.walls.count()
            local out = { UI.info("Partitions in this home", count .. "") }
            if count > 0 then
                out[#out + 1] = UI.action("Remove all the partitions", function()
                    UI.confirm("Remove all the partitions?", "The furniture stays.\nTo undo: Partitions, Put back.", function(yes)
                        if not yes then return end
                        local n, code = ctx.walls.clear()
                        if not n then return refuse(code) end
                        ctx.notify("Partitions removed. The furniture has not moved.")
                        ctx.reopen()
                    end)
                end)
            end
            if ctx.walls.can_revert() then
                out[#out + 1] = UI.action("Put back the partitions as they were before", function()
                    local n, code = ctx.walls.revert()
                    if not n then return refuse(code) end
                    ctx.notify("The partitions are back.")
                    ctx.reopen()
                end)
            end
            return out
        end, "Partitions are drawn in VCL Studio, then imported here."))
    end

    -- Undo / redo
    for _, redo in ipairs({ false, true }) do
        local told = int:peek(ctx.id, redo)
        if told then
            local what = Direct.step_text(told, told.model and Placement.name(cat:def(told.model), told.model) or "")
            rows[#rows + 1] = UI.action(redo and "Redo" or "Undo", function()
                local ok, text, code = Direct.history(int, ctx.id, redo, function(m) return Placement.name(cat:def(m), m) end)
                if not ok and code then return refuse(code) end
                ctx.notify(text)
                ctx.reopen()
            end, { detail = string.upper(string.sub(what, 1, 1)) .. string.sub(what, 2) .. "." })
        end
    end

    -- Controls
    if ctx.controls then rows[#rows + 1] = UI.submenu("Controls", controls_menu()) end

    -- Settings
    rows[#rows + 1] = UI.submenu("Settings", lazy(UI, "Settings", function()
        local ed = ctx.editor
        local steps, turns = {}, {}
        for i, v in ipairs(ctx.steps) do steps[i] = (v < 1 and (math.floor(v * 100 + 0.5) .. " cm") or (v .. " m")) end
        for i, v in ipairs(ctx.turns) do turns[i] = v .. "°" end
        local out = {
            UI.choice("Move step", steps, ed.step, function(_, i)
                ed.step = i
                if ed.prefs then ed.prefs.set("step", i) end
            end),
            UI.choice("Rotation step", turns, ed.turn, function(_, i)
                ed.turn = i
                if ed.prefs then ed.prefs.set("turn", i) end
            end),
            UI.toggle("Snap to walls and furniture", ed.magnet == true, function(on)
                if ed.magnet ~= on then ed:setting("magnet") end
            end, { detail = "On: a piece goes against the wall, beside or in line with the piece near it." }),
            UI.toggle("Grid", ed.grid, function(on)
                ed.grid = on
                if ed.prefs then ed.prefs.set("grid", on) end
            end),
        }
        local now = ctx.performance and ctx.performance.summary() or nil
        if now then
            -- "Automatic": when the game runs slow here, some small decor far from the player leaves the room for a while.
            out[#out + 1] = UI.choice("Small objects", { "Automatic", "Always everything" }, now.mode == "all" and 2 or 1, function(_, i)
                ctx.performance.set(i == 2 and "all" or "auto")
            end)
        end
        local bad = cat:excluded_list()
        if #bad > 0 then
            out[#out + 1] = UI.submenu("Hidden pieces  (" .. #bad .. ")", lazy(UI, "Hidden pieces", function()
                local list = {}
                for _, m in ipairs(cat:excluded_list()) do
                    list[#list + 1] = UI.action("Show again: " .. cat:label(m), function()
                        cat:exclude(m, false)
                        ctx.reopen()
                    end)
                end
                return list
            end))
        end
        if n > 0 then
            out[#out + 1] = UI.action("Remove everything from this home", function()
                UI.confirm("Remove all the furniture?", ctx.name .. ": " .. n .. (n == 1 and " piece." or " pieces.") .. "\nTo put it all back: Furnishing, Undo.", function(yes)
                    if not yes then return end
                    local count, code = int:clear(ctx.id)
                    if not count then return refuse(code) end
                    ctx.notify(count .. (count == 1 and " piece" or " pieces") .. " removed. To put it all back: Furnishing, Undo.")
                    ctx.reopen()
                end)
            end)
        end
        return out
    end))

    return UI.menu(FM.TITLE .. " - " .. ctx.name, rows)
end

-- Options shown while placing (G key, Y on a pad, or the M menu): everything the keys do not cover.
function FM.options(ctx, UI)
    local ed = ctx.editor
    local s = ed:status()
    if not s then return nil end
    local rows = {
        UI.info("Piece", s.name),
        UI.action(s.mode == "aim" and "Switch to Precise mode" or "Switch to Aim mode", function()
            ed:act("mode")
            UI.close_all()
        end),
        UI.action("Face the room", function() ed:act("face") end, { detail = "Its back to the nearest wall. Again: the other way round." }),
        UI.action("Quarter turn", function() ed:act("quarter") end),
        UI.action("Straighten and put on the floor", function() ed:act("reset") end),
        UI.action("Put on the floor", function() ed:act("floor") end),
        UI.action("Put against the nearest wall", function()
            ed:act("wall")
            local now = ed:status()
            if now and now.no_wall then ctx.notify("No wall within 6 m: the piece is only straightened.") end
        end),
        UI.action("Move step: " .. (s.step < 1 and (math.floor(s.step * 100 + 0.5) .. " cm") or (s.step .. " m")), function()
            ed:act("step")
            ctx.reopen_options()
        end),
        UI.action("Rotation step: " .. s.turn .. "°", function()
            ed:act("turn_step")
            ctx.reopen_options()
        end),
        UI.toggle("Snap to walls and furniture", s.magnet, function() ed:act("magnet") end),
        UI.toggle("Grid", s.grid, function() ed:act("grid") end),
        UI.toggle("Solid", not s.ghost, function() ed:act("ghost") end, { detail = "Off: you walk through it." }),
    }
    rows[#rows + 1] = UI.toggle("Favourite", ctx.catalog:is_favorite(s.model), function(on)
        if not ctx.catalog:favorite(s.model, on) then ctx.notify("The favourites list is full. Take one off first.") end
    end, { detail = "Favourites are on the first page of the catalog." })
    local e = ctx.catalog:def(s.model)
    if e and #e.models > 1 and not s.editing then
        rows[#rows + 1] = UI.action("Next colour", function()
            ctx.variant(ctx.catalog:next_variant(s.model))
            UI.close_all()
        end)
    end
    if not s.editing then
        rows[#rows + 1] = UI.action("Hide this piece from the catalog", function()
            ctx.catalog:exclude(e and e.models[1] or s.model, true)
            ed:cancel("reported")
            ctx.notify("Hidden from the catalog. To show it again: Settings, Hidden pieces.")
            UI.close_all()
        end)
    end
    rows[#rows + 1] = UI.action("Place it here", function()
        UI.close_all()
        ed:act("confirm")
    end)
    rows[#rows + 1] = UI.action("Cancel placement", function()
        ed:cancel()
        UI.close_all()
    end)
    return UI.menu("Placement options", rows)
end

-- The button of a pad as its maker writes it. kind: "ps" for the PlayStation's.
local PS = { A = "Cross", B = "Circle", X = "Square", Y = "Triangle", LB = "L1", RB = "R1", LT = "L2", RT = "R2" }
function FM.button(text, kind)
    if kind ~= "ps" then return text end
    text = string.gsub(text, "Left stick click", "L3")
    text = string.gsub(text, "Right stick click", "R3")
    return (string.gsub(text, "%f[%w]%u%u?%f[%W]", PS))
end

-- The card while placing: { title, name, stats, hints = { { key, what } }, message, warn, lines, keys } ; lines and keys are the same
-- for a drawing module without the card. The keys follow what he is doing: nothing held, a piece in hand, its height, one selected.
-- K (optional): the names of the keys as the player set them (see vcl_interiors_app); without it, the default keys.
local DEFAULT_KEYS = { turn = "\226\134\144 \226\134\146", variant = "\226\134\145 \226\134\147", move = "Arrows", rotate = "H K", lift = "U J", height = "Shift",
    options = "G", delete = "Del", cancel = "Backspace", catalog = "C", fly = "WASD", another = "B", magnet = "N", turn_step = "T", face = "Y", undo = "Ctrl+Z" }
local function key_names(K)
    local out = {}
    for name, v in pairs(DEFAULT_KEYS) do out[name] = type(K) == "table" and K[name] or v end
    return out
end
local function length(v) return v < 1 and (math.floor(v * 100 + 0.5) .. " cm") or (v .. " m") end
local function joined(hints)
    local out = {}
    for i, h in ipairs(hints) do out[i] = h[1] .. ": " .. string.lower(string.sub(h[2], 1, 1)) .. string.sub(h[2], 2) end
    return table.concat(out, " | ")
end
local function of_pad(hints, K)
    for _, h in ipairs(hints) do h[1] = FM.button(h[1], type(K) == "table" and K.ps or nil) end
    return hints
end

function FM.panel(status, property_name, device, names)
    local s = status
    local K = key_names(names)
    local pad = device == "pad"
    local function metres(v) return string.format("%.2f", v) .. " m" end
    local step, turn = length(s.step), s.turn .. "°"
    local snap = s.magnet and "Snap off" or "Snap on"
    local hints
    if s.lifting then
        hints = pad and { { "Hold LT", "Look up or down: height" }, { s.carry and "Release A" or "A", s.carry and "Put down" or "Place" }, { "RS", "Step " .. step } }
            or { { "Hold " .. K.height, "Look up or down: height" }, { s.carry and "Release LMB" or "LMB", s.carry and "Put down" or "Place" }, { K.turn_step, "Step " .. step } }
    elseif s.mode ~= "aim" then
        hints = pad and { { "A", "Place" }, { "B", "Cancel" }, { "D-pad", "Move " .. step }, { "LB RB", "Turn " .. turn }, { "Y", "Options" }, { "LS", "Face the room" } }
            or { { "LMB", "Place" }, { "RMB", "Cancel" }, { K.move, "Move " .. step }, { K.rotate, "Turn " .. turn }, { K.lift, "Height" }, { K.options, "Options" }, { K.face, "Face the room" } }
    elseif pad then
        hints = s.carry and { { "Release A", "Put down" }, { "B", "Put back" }, { "LB RB", "Turn " .. turn }, { "LT", "Height" }, { "X", snap }, { "LS", "Face the room" }, { "RS", "Turn step" } }
            or { { "A", "Place" }, { "B", "Cancel" }, { "LB RB", "Turn " .. turn }, { "D-pad ↑ ↓", "Colour" }, { "LT", "Height" }, { "X", snap }, { "LS", "Face the room" }, { "Y", "Options" }, { "RS", "Turn step" } }
    else
        hints = s.carry and { { "Release LMB", "Put down" }, { "RMB", "Put back" }, { K.turn, "Turn " .. turn }, { K.height, "Height" }, { K.magnet, snap }, { K.face, "Face the room" }, { K.turn_step, "Turn step" } }
            or { { "LMB", "Place" }, { "RMB", "Cancel" }, { K.turn, "Turn " .. turn }, { K.variant, "Colour" }, { K.height, "Height" }, { K.magnet, snap }, { K.face, "Face the room" }, { K.options, "Options" }, { K.turn_step, "Turn step" } }
        if s.sliding then hints = { { "Release LMB", "Put down" }, { "RMB", "Put back" } } end
    end
    if s.colours == 1 then
        for i = #hints, 1, -1 do if hints[i][2] == "Colour" then table.remove(hints, i) end end
    end
    if pad then of_pad(hints, names) end
    local height = s.on_surface and "On surface" or ((s.lift >= 0 and "+" or "-") .. metres(math.abs(s.lift)))
    local stats = {
        { "Mode", s.mode_text .. (s.grid and " + grid" or "") },
        { "Turned", string.format("%.1f", s.heading) .. "°" },
        { "Height", height },
        { "Snap", not s.magnet and "Off" or s.snapped and "In place" or "On" },
        { "Solid", s.ghost and "No" or "Yes" },
    }
    if (s.with or 0) > 0 then stats[#stats + 1] = { "With it", s.with .. (s.with == 1 and " piece" or " pieces") } end
    return {
        title = "FURNISHING - " .. string.upper(property_name or ""),
        name = s.name .. (s.carry and "  (carried)" or (s.editing and "  (moving)" or "")),
        stats = stats, lines = stats, hints = hints, keys = joined(hints),
        message = s.message,
        warn = s.outside or s.message ~= nil and not s.loading,
    }
end

-- The card of edit mode: what is under the pointer, what is selected, and what the keys do. d: see vcl_direct, D:status ; and
-- turn (degrees), step (metres), last (a piece was placed: one more of it can be), most (pieces a home), used (% of the save).
function FM.direct_panel(d, property_name, device, names)
    local K = key_names(names)
    local pad = device == "pad"
    local sel, aim = d.selected, d.aim
    local on = aim or sel
    local add = pad and "LT + Y" or K.catalog
    local turn, step = "Turn " .. (d.turn or 15) .. "°", "Nudge " .. length(d.step or 0.1)
    local hints = {}
    local function hint(key, what) hints[#hints + 1] = { key, what } end
    -- the most useful first: the dock leaves out the last ones when the frame has no room left
    if aim then hint(pad and "Hold A" or d.locked and "LMB" or "Hold LMB", "Carry") end
    if sel then
        if d.locked and not pad then hint("Arrow", "Slide") end
        hint(pad and "D-pad ← →" or K.turn, turn)
        hint(pad and "LT + D-pad" or K.height .. " + " .. K.turn, step)
    elseif aim then
        hint(pad and "LT + Hold A" or K.height .. " + LMB", "Carry with its chairs")
    end
    if on then hint(pad and "X" or K.delete, "Remove") end
    if on or d.last then hint(pad and "LS" or K.another, "Another one") end
    hint(add, "Catalog")
    if d.locked then
        hint(pad and "RT" or "RMB", "Turn view")
        if d.fly then hint(pad and "Left stick" or K.fly, "Fly") end
    end
    if sel then hint(pad and "D-pad ↑ ↓" or K.variant, "Colour") end
    if d.can_undo ~= false then hint(pad and "LT + LB" or "Ctrl+Z", "Undo") end
    if d.can_redo and not on then hint(pad and "LT + RB" or "Ctrl+Y", "Redo") end
    hint(pad and "Y" or K.options, "Menu")
    hint(pad and "B" or d.locked and K.cancel or "RMB", "Close")
    if pad then of_pad(hints, names) end
    local stats = { { "Pieces", d.count .. (d.most and " / " .. d.most or "") },
        { "Selected", sel and sel.name or "-" },
        { "Pointer", d.hot and ("Arrow " .. string.upper(d.hot)) or (aim and (string.format("%.1f", aim.distance) .. " m") or "-") } }
    if (d.used or 0) >= 80 then stats[4] = { "Save", d.used .. " % full" } end
    return {
        title = "EDIT MODE - " .. string.upper(property_name or ""),
        name = aim and aim.name or sel and sel.name or d.count == 0 and ("Empty home. " .. FM.button(add, pad and type(names) == "table" and names.ps or nil) .. ": catalog")
            or "Point at a piece",
        hints = hints, stats = stats, lines = stats, keys = joined(hints),
    }
end

return require("vcl_memory").page("vcl_furniture_menu", FM)
