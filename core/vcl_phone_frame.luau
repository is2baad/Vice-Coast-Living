-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL's own phone: the real-estate app drawn on the SCREEN, in a phone we draw ourselves, instead of on the glass
-- of the phone the character holds.
--
-- Why: with the game's phone in hand the game keeps its camera almost still and does not obey the call that puts
-- it back (seen in game on 24 Dec 2026: the pointer found "deaf"), and the camera's turn is the only trace of the
-- mouse a script can read. Without the game's phone in hand that turn is there, as in the edit mode. So the app
-- gets a second home, where the mouse works: the same pages (vcl_phone_screen), laid out for the same canvas,
-- and placed on the screen by this module.
--
-- Pure: no game call. `draw` is the drawing library (rect, round_rect, shape, text, clip, set_alpha, measure).
-- Common subset of Luau and Lua 5.1. Tested outside the game.

local Frame = {}

Frame.GLASS_W, Frame.GLASS_H = 690, 1206    -- the glass of the game's phone, whose proportions the app is laid out for
Frame.HEIGHT = 0.86         -- share of the screen's height the glass takes
Frame.RIGHT = 0.07          -- share of the screen's width left free on the right of the phone
Frame.BEZEL = 0.016         -- thickness of the phone's body around the glass, as a share of the screen's height
Frame.COLORS = {
    body = { 10, 5, 20, 1 }, rim = { 255, 62, 150, 0.5 }, glass = { 18, 9, 36, 1 }, notch = { 10, 5, 20, 1 },
}

-- The size the app is laid out for, given the height of the screen in drawing units: the very canvas of the
-- phone in hand (618 x 1080 on a 1080-high screen), so the pages are the same in both places.
function Frame.canvas(sh)
    return sh * Frame.GLASS_W / Frame.GLASS_H, sh
end

-- Where the glass stands on a screen of sw x sh drawing units: x, y, width, height.
function Frame.place(sw, sh)
    local h = sh * Frame.HEIGHT
    local w = h * Frame.GLASS_W / Frame.GLASS_H
    return sw - sw * Frame.RIGHT - w, (sh - h) / 2, w, h
end

function Frame.new(draw)
    local F = { x = 0, y = 0, w = 0, h = 0, s = 1, bezel = 0 }
    -- Told the size of the screen before each frame.
    function F.set(sw, sh)
        F.x, F.y, F.w, F.h = Frame.place(sw, sh)
        F.s = F.h / sh
        F.bezel = sh * Frame.BEZEL
        F.bare = nil
    end
    -- The glass is a real one (the tablet the character holds, vcl_tablet): the app keeps its proportions,
    -- stands in the middle of it, and no phone is drawn around. sh: the height of the screen, as for F.set.
    function F.set_rect(x, y, w, h, sh)
        local aw, ah = h * Frame.GLASS_W / Frame.GLASS_H, h
        if aw > w then aw, ah = w, w * Frame.GLASS_H / Frame.GLASS_W end
        F.x, F.y, F.w, F.h = x + (w - aw) / 2, y + (h - ah) / 2, aw, ah
        F.s = F.h / sh
        F.bezel = 0
        F.bare = { x, y, w, h }
    end
    local d = {}
    function d.rect(x, y, w, h, c) draw.rect(F.x + x * F.s, F.y + y * F.s, w * F.s, h * F.s, c) end
    if draw.round_rect then
        function d.round_rect(x, y, w, h, r, c)
            draw.round_rect(F.x + x * F.s, F.y + y * F.s, w * F.s, h * F.s, r * F.s, c)
        end
    end
    if draw.shape then
        function d.shape(name, x, y, w, h, c, heading)
            draw.shape(name, F.x + x * F.s, F.y + y * F.s, w * F.s, h * F.s, c, heading)
        end
    end
    local placed = {}           -- the options of the text being drawn: one table for all (the library keeps none)
    function d.text(text, x, y, o)
        o = o or placed
        placed.size, placed.color, placed.face, placed.align, placed.tracking =
            o.size and o.size * F.s or nil, o.color, o.face, o.align, o.tracking and o.tracking * F.s or nil
        return draw.text(text, F.x + x * F.s, F.y + y * F.s, placed)
    end
    if draw.set_alpha then d.set_alpha = draw.set_alpha end
    -- Nothing of the app is ever drawn outside the glass: "no limit" means the glass.
    if draw.clip then
        function d.clip(r)
            if r then
                draw.clip({ F.x + r[1] * F.s, F.y + r[2] * F.s, r[3] * F.s, r[4] * F.s })
            else
                draw.clip({ F.x, F.y, F.w, F.h })
            end
        end
    end
    -- The app measures its texts in its own units, before they are placed.
    d.measure = draw.measure
    F.draw = d

    -- The phone itself, drawn before the app: a body with a lit rim, the glass, the notch. 22 pieces at most.
    function F.body()
        local C, b = Frame.COLORS, F.bezel
        if draw.clip then draw.clip(nil) end
        if draw.set_alpha then draw.set_alpha(1) end
        if F.bare then
            -- A real glass: lit over its whole face, the app clipped to its own part of it.
            local g = F.bare
            if draw.round_rect then draw.round_rect(g[1], g[2], g[3], g[4], g[3] * 0.03, C.glass) else draw.rect(g[1], g[2], g[3], g[4], C.glass) end
            if draw.clip then draw.clip({ F.x, F.y, F.w, F.h }) end
            return
        end
        if draw.round_rect then
            draw.round_rect(F.x - b - 2, F.y - b - 2, F.w + 2 * b + 4, F.h + 2 * b + 4, b * 2.4, C.rim)
            draw.round_rect(F.x - b, F.y - b, F.w + 2 * b, F.h + 2 * b, b * 2.2, C.body)
        else
            draw.rect(F.x - b, F.y - b, F.w + 2 * b, F.h + 2 * b, C.body)
        end
        draw.rect(F.x, F.y, F.w, F.h, C.glass)
        if draw.clip then draw.clip({ F.x, F.y, F.w, F.h }) end
    end
    -- After the app: the notch over it, and the drawing library given back without a limit.
    function F.done()
        if draw.set_alpha then draw.set_alpha(1) end
        if draw.clip then draw.clip(nil) end
        if F.bare then return end
        local nw, nh = F.w * 0.2, F.bezel * 0.5
        draw.rect(F.x + (F.w - nw) / 2, F.y - F.bezel * 0.75, nw, nh, Frame.COLORS.rim)
    end
    -- A point of the screen (drawing units) in the app's own units, and whether it is on the glass.
    function F.inside(px, py)
        local x, y = (px - F.x) / F.s, (py - F.y) / F.s
        return x, y, px >= F.x and px <= F.x + F.w and py >= F.y and py <= F.y + F.h
    end
    return F
end

return Frame
