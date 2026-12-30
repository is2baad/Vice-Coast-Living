-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_home_full for where he is (a home, a door): in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local Full = require("vcl_home_full")
local own = require("vcl_home_full")._near
local ask = own.ask
local Page = {}

function Page.text(n) return "This home is full: " .. n .. (n == 1 and " piece" or " pieces") .. ". Remove something first." end
function Page.kept_text(n) return n .. (n == 1 and " piece is" or " pieces are") .. " kept but not shown: this home is full." end
function Page.room(self, id)
    local ok, n = pcall(self.o.room, id)
    return ok and tonumber(n) or nil
end
-- How many may stand of the partitions, of the doors, of the furniture: each takes what those before it leave. nil: not known now.
function Page.walls(self, id)
    local n = self:room(id)
    return n and math.max(0, Full.MOST - n) or nil
end
function Page.doors(self, id)
    local n = self:walls(id)
    return n and math.max(0, n - ask(self.o.walls, id)) or nil
end
function Page.most(self, id)
    local n = self:doors(id)
    return n and math.max(0, n - ask(self.o.doors, id) - ask(self.o.small, id)) or nil
end
-- The furniture that may stand now: beside the home he is in, another one of his takes what that one leaves.
function Page.stands(self, id)
    local most, here = self:most(id), self.here
    if not most or not here or here == id then return most end
    local inside = self:most(here)
    if not inside then return most end
    return math.max(0, most - (Full.MOST - inside) - math.min(inside, ask(self.o.count, here)))
end
-- How much of his furniture would not stand, were its room or its villa made of `room` objects.
function Page.over(self, id, room)
    return math.max(0, ask(self.o.count, id) - math.max(0, Full.MOST - room - ask(self.o.walls, id) - ask(self.o.doors, id) - ask(self.o.small, id)))
end
-- Is there no place for `n` more pieces (1)?
function Page.full(self, id, n)
    local most = self:most(id)
    return most ~= nil and ask(self.o.count, id) + (n or 1) > most
end
-- What VCL Studio does not see of this home, told with its plan ; nil: not known now.
function Page.extra(self, id)
    local ok, n = pcall(self.o.unseen, id)
    if not ok or type(n) ~= "number" then return nil end
    return math.max(0, n) + ask(self.o.small, id)
end
-- The same, as it was when it was last looked at: for who asks at every moment.
function Page.sees(self, id) return self.seen and self.seen.id == id and self.seen.n or nil end
-- Before works are paid: what to say when the furniture that stands would have to go for this finish ; nil: they can be done.
function Page.works(self, id, finish)
    local most = self:most(id)
    if not most then return nil end
    local ok, more = pcall(self.o.more, id, finish)
    local n = ask(self.o.count, id)
    if not ok or type(more) ~= "number" or more <= 0 or n + more <= most then return nil end
    return Full.text(n)
end

return require("vcl_memory").page("vcl_home_full_near", Page)
