-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
local T = require("vise_test")
-- Since 24 Dec 2026 "Real estate" in the M menu opens VCL's own phone on the screen (the app, with the mouse);
-- the side menu is only what is opened when that phone cannot be drawn.
T.test("the request from the M menu opens VCL's own phone, drawn without an error, not the side menu", function()
    T.wait(500)
    vise.events.emit("vcl.menu", { open = true })
    T.wait(1500)
    T.logged("VCL|PHONE|BIG|open")
    T.logged("VCL|PHONE|BIG|by=menu M")
    T.equal(T.log_count("VCL|MENU|OPEN"), 0)
    T.equal(T.log_count("VCL|PHONE|BIG|ERROR"), 0)
    T.equal(T.log_count("VCL|PHONE|BIG|paint error"), 0)
    T.equal(T.log_count("VCL|PHONE|BIG|build error"), 0)
    -- The tablet the character holds needs the game's body and pose services, which this bench does not have:
    -- it says why it is skipped, nothing breaks, and the app is drawn in the phone on the screen instead.
    T.logged("VCL|TABLET|SKIP|")
    T.equal(T.log_count("VCL|TABLET|ERROR"), 0)
    T.equal(T.log_count("VCL|TABLET|FAIL"), 0)
    -- asked again while it is up: nothing more opens
    vise.events.emit("vcl.menu", { open = true })
    T.wait(1000)
    T.equal(T.log_count("VCL|PHONE|BIG|open"), 1)
    T.equal(T.log_count("VCL|MENU|OPEN"), 0)
end)

T.test("room choices reported by the building script are answered, not lost silently", function()
    vise.events.emit("vcl.room", { id = "borough.apt1", style = "w2c1l3k0" })
    T.wait(300)
    T.logged("VCL|ROOM|SAVE|borough.apt1|w2c1l3k0|")
end)

T.test("VCL Interiors starts beside the real-estate side, with Capri Villa and the villa on its plot (the homes of this edition with a fixed interior) and the catalog", function()
    T.logged("VCL|INT|READY|properties=2|catalog_rows=")
    T.equal(T.log_count("VCL|INT|START_ERROR"), 0)
    T.equal(T.log_count("VCL|GARAGE|ERROR"), 0)
    T.equal(T.log_count("VCL|PARKING|ERROR"), 0)
    T.equal(T.log_count("VCL|LIFT|START_ERROR"), 0)
    T.equal(T.log_count("VCL|FULL|ERROR"), 0)
    T.equal(T.log_count("VCL|LIFT|ERROR"), 0)
    T.equal(T.log_count("VCL|INT|ERROR"), 0)
end)

T.test("the M menu's furniture request is answered: here the player owns nothing, so it is refused with a reason", function()
    vise.events.emit("vcl.menu", { open = true, page = "interiors" })
    T.wait(1500)
    T.logged("VCL|INT|MENU|refused|menu M|not_inside_owned")
    T.equal(T.log_count("VCL|INT|ERROR"), 0)
end)

T.test("every save name VCL uses is distinct and all of them fit in what VISE allows per save game", function()
    local Ports = require("vcl_ports")
    local seen, n = { [Ports.CORE_SAVE_NAME] = true }, 1
    for _, list in ipairs(Ports.interior_names()) do
        for _, name in ipairs(list) do
            T.equal(seen[name], nil)
            seen[name] = true
            n += 1
        end
    end
    -- The rental life of the homes has two of its own.
    T.equal(seen["VCL Homes A"], nil)
    T.equal(seen["VCL Homes B"], nil)
    n += #Ports.home_slots()
    T.equal(n, 11)
    T.truthy(n <= Ports.SAVE_NAMES_MAX)
    -- and a furniture block can never be larger than one VISE block
    local S = require("vcl_furniture_storage")
    T.truthy(S.BLOCK <= 4096)
end)

T.test("key O opens the side menu and closes it again; outside trial mode the test tools stay out of it", function()
    local opened, closed = T.log_count("VCL|MENU|OPEN"), T.log_count("VCL|MENU|CLOSE")
    for round = 1, 2 do
        T.press("O")
        T.wait(500)
        T.equal(T.log_count("VCL|MENU|OPEN"), opened + round)
        T.press("O")
        T.wait(500)
        T.equal(T.log_count("VCL|MENU|OPEN"), opened + round)
        T.equal(T.log_count("VCL|MENU|CLOSE"), closed + round)
    end
    T.logged("by=key O|tools=no")
end)

T.test("the app is up: key O opens nothing over it; the furniture request puts it away first", function()
    vise.events.emit("vcl.menu", { open = true })
    T.wait(1500)
    local menus = T.log_count("VCL|MENU|OPEN")
    T.press("O")
    T.wait(500)
    T.equal(T.log_count("VCL|MENU|OPEN"), menus)
    vise.events.emit("vcl.menu", { open = true, page = "interiors" })
    T.wait(1500)
    T.press("O")                                    -- the app is gone: the key works again
    T.wait(500)
    T.equal(T.log_count("VCL|MENU|OPEN"), menus + 1)
    local opened = T.log_count("VCL|PHONE|BIG|open")
    vise.events.emit("vcl.menu", { open = true })   -- the side menu gives way to the app
    T.wait(1500)
    T.equal(T.log_count("VCL|PHONE|BIG|open"), opened + 1)
end)

T.test("the rental life starts with the rest: tenants, wishes, repairs by hand", function()
    T.logged("VCL|LIFE|READY|mode=")
    T.equal(T.log_count("VCL|LIFE|ERROR"), 0)
    T.equal(T.log_count("VCL|RENT|ERROR"), 0)
    T.wait(3000)
    T.equal(T.log_count("VCL|LIFE|ERROR"), 0)
end)

T.test("outside trial mode there are no trial tools", function()
    T.equal(T.log_count("VCL|TRIAL|"), 0)
end)
