-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_blinds that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local G = require("vcl_geometry")
local B = require("vcl_blinds")
local abs, max, min = math.abs, math.max, math.min
local own = require("vcl_blinds")._own
local on, height = own.on, own.height
local Page = {}

-- The save: the windows that are not as their dress leaves them (a blind of the player's is down, any other window is
-- free). Nothing at all in a home nobody touched.
function Page.pack(list)
    local t = {}
    for _, w in ipairs(list) do if w.shut ~= (w.dress == "r") then t[#t + 1] = w.key end end
    return #t > 0 and table.concat(t, ";") or nil
end
function Page._text(self, s) return B.pack(s.list) end
function Page.get(self, id, uid)
    for _, it in ipairs(self:list(id)) do if it.uid == uid then return it end end
    return nil
end
-- The object of a blind of the player's own: a piece of the shell, on its spot along the wall, however high.
local function own_piece(s, win)
    local x, y = on(win.e, win.s, 0.05)
    x, y = G.to_world(s.frame, x, y, 0, 0)
    for _, ob in ipairs(s.objs or {}) do
        if ob.kind == "curtain" and ob.it and ob.it.model == B.SHELL and abs(ob.it.x - x) < 0.05 and abs(ob.it.y - y) < 0.05 then return ob end
    end
    return nil
end
Page.own_piece = own_piece
-- Puts a window's blind where it is now.
local function show(self, id, s, win)
    local W, up = self.port.objects, height(win, win.k)
    if win.dress == "r" then
        local ob = own_piece(s, win)
        if not ob or not W.exists(ob.e) then win.at = nil return end
        if win.at == ob.e and win.at_k == win.k then return end
        W.place(ob.e, ob.it.x, ob.it.y, s.frame.z + up, ob.it.heading)
        W.show(ob.e, win.k > 0)
        win.at, win.at_k = ob.e, win.k
        return
    end
    local p = self.runtime.active[id]
    for _, it in ipairs(win.items) do
        local hidden = win.k <= 0
        it.z = s.frame.z + up
        local e = p and p.ents[it.uid]
        if e then
            local was = e.hidden
            e.z, e.hidden = it.z, hidden            -- what the runtime puts it back to, if it ever has to
            if e.state == "live" and e.handle then
                W.place(e.handle, it.x, it.y, it.z, it.h)
                if was ~= hidden then W.show(e.handle, not hidden) end
            end
        end
        it.hidden = hidden
    end
end
Page.show = show
-- Can this one be worked? (its objects stand)
local function ready(self, id, s, win)
    if win.dress == "r" then return own_piece(s, win) ~= nil end
    local p = self.runtime.active[id]
    if #win.items == 0 or not p then return false end
    for _, it in ipairs(win.items) do
        local e = p.ents[it.uid]
        if not (e and e.state == "live") then return false end
    end
    return true
end
Page.ready = ready
-- Lowers or raises. Asked again on the way, it turns back.
function Page.set(self, id, win, shut)
    local s = self.homes[id]
    if not s or win.shut == shut then return false end
    win.shut, win.moving = shut, true
    self:_keep(id, s)
    self:_say("SET|" .. id .. "|" .. win.key .. "|" .. (shut and "lowered" or "raised"))
    return true
end
local function move(self, id, s, win, dt)
    local step = B.PACE * dt / max(0.1, abs(win.high - win.low))
    win.k = win.shut and min(1, win.k + step) or max(0, win.k - step)
    show(self, id, s, win)
    if win.k == (win.shut and 1 or 0) then win.moving = nil end
end
Page.move = move
function Page._press(self, b, all)
    local id, shut = b.id, not b.win.shut
    self.use:begin(shut and "lower" or "raise", b, function()
        local s = self.homes[id]
        if not s then return end
        if not all then return self:set(id, b.win, shut) end
        for _, win in ipairs(s.list) do if ready(self, id, s, win) then self:set(id, win, shut) end end
    end)
end

return require("vcl_memory").page("vcl_blinds_more", Page)
