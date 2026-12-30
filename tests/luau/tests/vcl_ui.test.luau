-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- What VCL shows on screen: only letters VISE can draw, and the placement panel.
-- The French strings below are the player-facing texts, checked as displayed.
local T = require("vise_test")
local Skin = require("vcl_ui")

-- Every glyph VISE prepares (VISE 0.9.7, core/src/kit_atlas.cpp): ASCII 32-126 and these.
local EXTRA = { "\194\160", "£", "©", "°", "·", "é", "è", "à", "ç", "ö", "ü", "ä", "ñ", "–", "—", "‘", "’", "“", "”", "•", "…", "€", "×", "←", "↑", "→", "↓" }
local KEEP = {}
for _, ch in ipairs(EXTRA) do KEEP[ch] = true end
local function drawable(text)
    local ok = true
    local _ = text:gsub("[\194-\244][\128-\191]*", function(ch) if not KEEP[ch] then ok = false end end)
    return ok
end

T.test("letters the game cannot draw are replaced by the nearest one it can, the others are kept", function()
    T.equal(Skin.fit("AMÉNAGEMENT"), "AMENAGEMENT")
    T.equal(Skin.fit("Écran à accoudoirs"), "Ecran à accoudoirs")
    T.equal(Skin.fit("Fenêtre, châssis, île, côté, où, sûr"), "Fenetre, chassis, ile, coté, ou, sur")
    T.equal(Skin.fit("« Bœuf » à 12 €"), "“ Boeuf ” à 12 €")
    T.equal(Skin.fit("déjà prêt : 3 × 2 m – 15°"), "déjà pret : 3 × 2 m – 15°")
    T.equal(Skin.fit("plain ASCII ~ 100%"), "plain ASCII ~ 100%")
    T.equal(Skin.fit("日本 ok"), " ok")
    T.equal(Skin.fit(nil), nil)
    T.equal(Skin.fit(12), 12)
end)

T.test("no text of the furniture catalogue, once fitted, holds a letter the game cannot draw", function()
    local data = require("vcl_furniture_data")
    local seen, bad = 0, 0
    local function look(text)
        seen = seen + 1
        if text:find("[\128-\255]") and not drawable(Skin.fit(text)) then bad = bad + 1 end
    end
    for _, c in ipairs(data.categories) do
        look(c.name)
        for _, sub in ipairs(c.subs) do
            look(sub.name)
            for _, row in ipairs(sub.items) do look(row) end
            T.wait(0.05)                                   -- the script budget is per moment of game time
        end
    end
    T.truthy(seen > 2000)
    T.equal(bad, 0)
end)

T.test("the wrapped library fits every text it is given and hands the caller's own option back", function()
    local got = {}
    local UI = { marker = 7 }
    function UI.menu(title, rows, opts) got.menu = { title, rows, opts } return "menu" end
    function UI.submenu(label, menu, opts) got.submenu = { label, menu } return "row" end
    function UI.info(label, text, opts) got.info = { label, text, opts } end
    function UI.action(label, fn, opts) got.action = { label, fn, opts } end
    function UI.toggle(label, value, fn) got.toggle = { label, value, fn } end
    function UI.choice(label, options, index, fn) got.choice = { label, options, index, fn } end
    function UI.confirm(title, body, fn) got.confirm = { title, body } fn(true) end
    function UI.notify(text) got.notify = text end
    function UI.text(text, x, y, opts) got.text = { text, x, y, opts } return 1, 2 end
    local S = Skin.wrap(UI)
    T.equal(S.marker, 7)                                   -- everything else is the library's own
    local rows = { "r" }
    T.equal(S.menu("Aménagement – Île", rows, { footer = "Prêt" }), "menu")
    T.equal(got.menu[1], "Aménagement – Ile") T.equal(got.menu[2], rows) T.equal(got.menu[3].footer, "Pret")
    S.submenu("Lumière forcée", "m") T.equal(got.submenu[1], "Lumière forcée") T.equal(got.submenu[2], "m")
    S.info("État", "À toi (verrouillé)") T.equal(got.info[1], "Etat") T.equal(got.info[2], "A toi (verrouillé)")
    local fn = function() end
    S.action("Tête de lit", fn, { detail = "à vérifier en jeu", n = 3 })
    T.equal(got.action[1], "Tete de lit") T.equal(got.action[2], fn) T.equal(got.action[3].detail, "à vérifier en jeu") T.equal(got.action[3].n, 3)
    S.toggle("Verrouillé", true, fn) T.equal(got.toggle[1], "Verrouillé") T.equal(got.toggle[2], true)
    local picked
    local options = { "Chaud", "Forêt" }
    S.choice("Couleur", options, 2, function(name, i) picked = { name, i } end)
    T.equal(got.choice[2][2], "Foret") T.equal(got.choice[3], 2)
    got.choice[4]("Foret", 2)
    T.equal(picked[1], "Forêt") T.equal(picked[2], 2)
    T.equal(options[2], "Forêt")                           -- the caller's table is untouched
    local said
    S.confirm("Êtes-vous sûr ?", "Ça coûte", function(yes) said = yes end)
    T.equal(got.confirm[1], "Etes-vous sur ?") T.equal(got.confirm[2], "Ca coute") T.equal(said, true)
    S.notify("Vente annulée : BuckMe plein, le bien reste à toi.") T.equal(got.notify, "Vente annulée : BuckMe plein, le bien reste à toi.")
    local a, b = S.text("Où ?", 3, 4, { size = 14 })
    T.equal(got.text[1], "Ou ?") T.equal(got.text[2], 3) T.equal(got.text[4].size, 14) T.equal(a, 1) T.equal(b, 2)
end)

T.test("the placement panel draws its title first, one line per key hint, and only numbers where the game wants numbers", function()
    local drawn, rects = {}, 0
    local UI = { draw = { rect = function(x, y, w, h, c)
        T.equal(type(x), "number") T.equal(type(w), "number") T.equal(#c, 4)
        rects = rects + 1
    end } }
    function UI.anchor() return 40, 40 end
    function UI.text(text, x, y, o)
        T.equal(type(x), "number") T.equal(type(y), "number")
        for k, v in pairs(o or {}) do
            -- seen in game: a boolean where VISE wants a width stops the drawing (wrap = true)
            if k == "size" or k == "max_width" or k == "wrap" then T.equal(type(v), "number") end
        end
        drawn[#drawn + 1] = text
    end
    local n = Skin.panel(UI, {
        title = "AMÉNAGEMENT - VILLA", name = "Écran 01", lines = { { "Mode", "Viser" }, { "Hauteur", "+0,00 m" } },
        message = "Trop bas, sous le sol du logement : remonte le meuble.", warn = true,
        keys = "Souris : viser | Clic gauche ou Entrée : valider | Clic droit : annuler",
    })
    T.equal(drawn[1], "AMENAGEMENT - VILLA")
    T.equal(drawn[2], "Ecran 01")
    T.equal(n, #drawn) T.equal(n, 2 + 4 + 1 + 3)
    T.equal(drawn[#drawn - 2], "Souris : viser") T.equal(drawn[#drawn - 1], "Clic gauche ou Entrée : valider") T.equal(drawn[#drawn], "Clic droit : annuler")
    T.truthy(rects >= 5)
    -- no message, no hints, and a library without rectangles: still drawn
    drawn = {}
    UI.draw = nil
    T.equal(Skin.panel(UI, { title = "T", name = "N", lines = {} }), 2)
end)

T.test("the side menu takes the VCL palette: panel, accents, and a pink highlight for the chosen row", function()
    local Skin = require("vcl_ui")
    local look = { colors = { panel = { 32, 32, 44, 0.96 }, ink = { 32, 32, 44, 1 }, text = { 249, 249, 249, 1 },
        pink = { 253, 138, 180, 1 } } }
    local drawn = {}
    local parts = { highlight = function() error("the grey highlight") end }
    local draw = { rect = function(x, y, w, h, c) table.insert(drawn, { x, y, w, h, c }) end }
    local done = Skin.theme(look, parts, draw)
    T.equal(table.concat(done, ","), "highlight,ink,panel,pink")
    T.equal(look.colors.panel[1], 24)
    T.equal(look.colors.panel[4], 0.94)
    T.equal(look.colors.text[1], 249)                   -- what the theme does not name is left alone
    T.equal(look.colors.box, nil)                       -- and nothing is added to the kit's table
    parts.highlight(10, 20, 300, 60)
    T.equal(#drawn, 2)
    T.equal(drawn[1][5][1], 255)
    T.equal(drawn[1][3], 300)
    -- a kit without these tables is left as it is
    T.equal(#Skin.theme(nil, nil, nil), 0)
    T.equal(#Skin.theme({}, { highlight = 1 }, {}), 0)
end)

T.test("the same words are not said again while they are on the screen", function()
    local said = {}
    local S = Skin.wrap({ notify = function(text) said[#said + 1] = text return true end })
    for _ = 1, 10 do T.truthy(S.notify("No room for one more car yet.")) end
    T.equal(#said, 1, "ten times asked, once said")
    S.notify("Another thing.") T.equal(#said, 2, "other words are said at once")
    for _ = 1, 40 do S.panel_tick(0.1) end
    S.notify("No room for one more car yet.") T.equal(#said, 2, "still on the screen")
    for _ = 1, 45 do S.panel_tick(0.1) end
    S.notify("No room for one more car yet.") T.equal(#said, 3, "gone: said again")
end)

