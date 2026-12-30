-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Vice Coast Living: what VCL Studio asks about the rooms of the homes at doors (the "remote" homes), and what the
-- game tells it about them. Pure: no game call, no storage call. The entry script reads and writes three values
-- kept by VISE on disk; VCL Studio reads and writes the same file through its local server
-- (tools/studio_bridge.py), with the game closed:
--   Orders.HOMES_KEY    written by the game:
--       { mode = "real" | "trial", homes = { ["remote.N"] = "<w cm>x<d cm>|<owned 0/1>|<building id or ->|<name>" } }
--   Orders.KEY          written by the Studio, emptied by the game once it has read it:
--       { mode = "real" | "trial", orders = { [target] = "<w cm>x<d cm>" } }
--       target = "remote.N" (a new size for that home) or "<building id>@<door number>" (a new home at that door)
--   Orders.STATUS_KEY   written by the game after it has read the orders:
--       { [target] = "applied|<size>" | "created|remote.N|<size>" | "refused|<code>|<size sent>" }
-- The real game and the trial mode each have their own homes, numbered apart: an order written for one is never
-- applied to the other (code "mode"), and in trial mode every key above has "_trial" at its end.

local Remote = require("vcl_remote")

local Orders = {}

Orders.KEY = "vcl_remote_orders"
Orders.STATUS_KEY = "vcl_remote_orders_status"
Orders.HOMES_KEY = "vcl_remote_homes"
Orders.STUDIO_KEY = "vcl_studio"   -- the exchange with VCL Studio (vcl_studio_link): { inbox = { [id] = project }, ... }
Orders.MAX = 24             -- orders read at once; the rest is refused ("too_many")
Orders.DOORS = 4            -- doors of a building a home may be created at from a list (as in the game's own menu)

-- "800x650" for a room of 8 by 6.5 metres.
function Orders.size_text(w, d)
    return string.format("%dx%d", math.floor(w * 100 + 0.5), math.floor(d * 100 + 0.5))
end

-- What the game says of its homes at doors: owned(id) tells whether the loaded save owns one.
function Orders.homes(list, owned, mode)
    local homes = {}
    for _, h in ipairs(list or {}) do
        local id = Remote.id(h)
        homes[id] = string.format("%s|%d|%s|%s", Orders.size_text(h.w, h.d), (owned and owned(id)) and 1 or 0,
            type(h.site) == "string" and h.site or "-", tostring(h.name or ""))
    end
    return { mode = mode, homes = homes }
end

-- One line that changes when and only when what Orders.homes returns changes.
function Orders.line(report)
    local keys = {}
    for k in pairs(report.homes) do keys[#keys + 1] = k end
    table.sort(keys)
    local out = { tostring(report.mode) }
    for _, k in ipairs(keys) do out[#out + 1] = k .. "=" .. report.homes[k] end
    return table.concat(out, ";")
end

-- Seldom asked for: in vcl_remote_orders_more, loaded when they are asked for.
require("vcl_memory").parts(Orders, "vcl_remote_orders_more", { "room", "target", "read", "plan" })

return Orders
