-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL house garage: a home whose place in the map is its own garage (vcl_parking_sites, native "garage") has no lift and no lobby.
-- Its garage is entered by the real garage door of the house, on foot or at the wheel ; inside, where another parking has its lift,
-- an ordinary door leads home or to the street ; and the front door of the home leads to the garage or to the street.
--
-- A part of vcl_parking, which calls it (`self` below is that one): the level, the cars, the fades and the ways back are its own.
-- A small garage stands beside the home, as a lobby does, so that nobody waits in the dark: one goes straight from one to the other. The
-- furniture of that home takes what is left of the store of the game meanwhile (Lobby.spare). When the room and its partitions alone are
-- too much with it (Lobby.STORE), the way goes by the street: he is put before the other door, in the light, and that door opens by itself
-- as soon as what is behind it stands.
-- Common subset of Luau and Lua 5.1.

local Shell = require("vcl_shell")
local Lobby = require("vcl_lobby")
local Guard = require("vcl_parking_guard")

local House = {}
House.AHEAD = 4.5       -- metres before the garage door: the middle of a car that goes in, or comes out
House.FOOT = 1.3        -- where he comes out on foot: between the door and a car that waits there
House.BACK = 2.2        -- where he is put to go in by himself
House.KEY = { from = 0.5, to = 4.2, aside = 1.8, facing = math.rad(90) }    -- where the key works, before the door
House.NEAR, House.FAR = 6, 12       -- metres from the door, on foot: built ahead, and no longer kept
House.AWAY = 7          -- metres: he walks away while it opens
House.SEEN = 3.2        -- metres from the door inside: his home is made ahead
House.LEFT = 7          -- and past these it goes again
House.SQUARE = 1.28     -- those of the room of a home that does not stand yet, a square metre (villa 146, Belville House 84)
-- The driveway, House.SURVEY metres before the door: its height, measured. Any other house: the height of its door.
House.SURVEY = 3.8
House.GROUND = { at_m1212_2978 = 12.28, at_m7173_447 = 3.87 }

local sin, cos, abs, min, sqrt, pi = math.sin, math.cos, math.abs, math.min, math.sqrt, math.pi
local function flat(ax, ay, bx, by) return sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end
local function turned(a) return (a + pi) % (2 * pi) - pi end

-- The street side ------------------------------------------------------------------------------------------------------
-- The way in by the door of a native garage: its own heading, else that of the places behind it. nil: not known.
local function way_in(site)
    local n = type(site) == "table" and site.native or nil
    if type(n) ~= "table" or n.kind ~= "garage" or type(n.x) ~= "number" then return nil end
    return n.h or n.places and n.places[1] and n.places[1].h or nil
end
-- The entrance of such a site is its garage door ; the places it had before are where a car may come out when the driveway is taken.
function House.site(site)
    local h = way_in(site)
    if not h or site.house then return site end
    local n = site.native
    local low = House.GROUND[site.key] or n.z
    local function before(metres, heading)
        return { x = n.x + sin(h) * metres, y = n.y - cos(h) * metres, z = n.z + (low - n.z) * min(1, metres / House.SURVEY), h = turned(heading) }
    end
    site.house = { x = n.x, y = n.y, z = n.z, h = h }
    site.spare = site.spare or {}
    if site.access then table.insert(site.spare, 1, site.access) end
    site.access, site.out = before(House.AHEAD, h), before(House.AHEAD, h + pi)
    site.foot, site.back = before(House.FOOT, h + pi), before(House.BACK, h)
    return site
end
-- Is he before the garage door, and does he look at it?
function House.at(d, x, y, z, h)
    local K, dx, dy = House.KEY, x - d.x, y - d.y
    local far, aside = dx * sin(d.h) - dy * cos(d.h), dx * cos(d.h) + dy * sin(d.h)
    return far >= K.from and far <= K.to and abs(aside) <= K.aside and abs(z - d.z - Shell.STAND) < 2 and abs(turned((h or d.h) - d.h)) <= K.facing
end

-- What stands ----------------------------------------------------------------------------------------------------------
-- The door inside, at the place the plan gives to a lift.
function House.make(pk, frame)
    local d = pk.plan.drive or { x = 0, y = 4, yaw = 0 }
    pk.house, pk.door = pk.site.house, Lobby.door(frame, pk.plan.lift or { x = d.x, y = d.y, yaw = d.yaw or 0 })
end

-- In the street, on foot -------------------------------------------------------------------------------------------------
-- The garage he goes to: built ahead. (Not the one he has just come out of, until he asks or comes back.)
function House.near(self, x, y, z)
    for _, pk in ipairs(self.mine) do
        local d = pk.house
        if d then
            local far = flat(x, y, d.x, d.y)
            if far > House.FAR then pk.gone = nil end
            if not pk.gone and abs(z - d.z) < 5 and far < (pk == self.want and House.FAR or House.NEAR) then return pk end
        end
    end
    return nil
end
-- True when he is at one.
function House.outside(self, x, y, z, h, pressed)
    for _, pk in ipairs(self.mine) do
        local d = pk.house
        if d and House.at(d, x, y, z, h) then
            local no = Guard.foot(self, pressed)
            self.key = true
            self.o.hint(no or "E   Enter the garage", d.x, d.y, d.z + 1.2)
            if pressed and no then self:_say(no) elseif pressed then
                pk.gone = nil
                self:_start("house", pk, { way = "in" })
            end
            return true
        end
    end
    return false
end

-- In the garage, on foot ---------------------------------------------------------------------------------------------------
local alone = { doors = {} }        -- (a lobby of one door, for Lobby.at)

-- Seldom asked for: in vcl_house_garage_more, loaded when they are asked for.
-- (what the functions below share with this module)
House._own = { flat = flat, way_in = way_in, alone = alone }
require("vcl_memory").parts(House, "vcl_house_garage_more", { "is", "weigh", "within", "ways", "trip" })

return House
