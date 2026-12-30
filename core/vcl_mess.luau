-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL mess: what a tenant leaves lying about. While garbage has piled up in a home, or after a party, real bags of the game
-- stand in the room, and the place where the owner deals with them is there. They go when the incident is closed, when he
-- leaves the home and when the script stops.
-- They never block the way: no collision. Only for homes at a door, whose room is known; elsewhere nothing is put down.
-- No game call here: the objects go through the port (Ports.props). Common subset of Luau and Lua 5.1.

local Mess = {}
Mess.__index = Mess

Mess.EVERY = 0.25         -- seconds between two looks
Mess.WAIT = 5             -- seconds an object may take to come
Mess.LATE = 30            -- and how long one that is no longer wanted is still looked for, to be taken away
Mess.TRIES = 2
Mess.FIND = 0.35
Mess.CLEAR = 0.4          -- metres kept free around a piece

-- Of each kind of incident: { model, along the wall, away from it, height, heading in degrees }.
Mess.PILES = {
    trash = { { "prop_am_binbag_01a", 0, 0, 0.01, 20 }, { "prop_am_binbag_07a", 0.62, -0.05, 0, 75 }, { "prop_am_binbag_06a", -0.6, 0, 0.01, -40 } },
    party = { { "prop_am_rub_litter_01a", 0, 0.15, 0, 90 }, { "prop_am_pizza_box_barrenland_01a", 0.75, 0.1, 0.02, 25 }, { "prop_am_binbag_07a", -0.75, -0.05, 0, 10 } },
}

-- o: props (Ports.props()) ; claims (vcl_claims, optional) ; log ; where() -> the home the player is in, or nil ;
--   incident(id) -> its type and number, or nil ; frame(id), home(id), items(id), walls(id): as in vcl_letting ;
--   def(model) -> { bb_min, bb_max } or nil
function Mess.new(o)
    return setmetatable({ o = o, log = o.log or function() end, pile = nil, late = {}, since = 0, owner = {} }, Mess)
end

local function key_of(id, kind, uid) return id .. "|" .. kind .. "|" .. tostring(uid) end

function Mess:tick(dt)
    self.since = self.since + (dt or 0)
    if self.since < Mess.EVERY then return end
    dt, self.since = self.since, 0
    if #self.late > 0 then self:_sweep(dt) end
    local id = self.o.where()
    local kind, uid
    if id then kind, uid = self.o.incident(id) end
    if not (kind and Mess.PILES[kind] and self.o.frame(id)) then id = nil end
    local key = id and key_of(id, kind, uid) or nil
    if self.pile and self.pile.key ~= key then self:clear() end
    if not key then return end
    if not self.pile then
        if #self.late > 0 then return end
        self.pile = { key = key, id = id, kind = kind, list = self:_lay(id, kind) or {} }
        self.log("VCL|MESS|PUT|" .. id .. "|" .. kind .. "|pieces=" .. #self.pile.list)
    end
    for _, p in ipairs(self.pile.list) do self:_put(p, dt) end
end

-- Seldom asked for: in vcl_mess_more, loaded when they are asked for.
require("vcl_memory").parts(Mess, "vcl_mess_more", { "_lay", "at", "_find", "_remove", "clear", "_sweep", "_put" })

return Mess
