-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL parking sites: where a car reaches a building, and what the map has there for cars.
--
-- Sites.of(home)     the site of a home: a table, never nil for a home that has a place (see below)
-- Sites.key(home)    its key: two homes of one building have the same one, so one parking level serves both
-- Sites.get(key), Sites.list()   the sites written below
-- Sites.near(x, y, z, reach)     the nearest place where the map parks a car: { x, y, z, h, d } or nil
--
-- home: the id of a listing ("loft"), a record of vcl_remote ({ x, y, z, heading, site, sale, ... }), or the id of a record
-- ("remote.3") once Sites.find = function(id) -> record is given.
--
-- A site: { key, homes = { ids of listings }, class, preset, seen = false,
--   access = { x, y, z, h }   on the street, where a car stops: ground height, heading in radians ; nil in class D
--   spare  = { access, ... }  the next best ones
--   lane   = { x, y, z, h }   the clear strip beside the first one, the way the street goes ; or nil
--   foot   = { x, y, z, h }   outside, by the door of the building: floor height, looking away from it
--   native = { kind, name, x, y, z, lacks, places = { { x, y, z, h }, ... } } or nil }   its entrance, and the places known inside
-- class: "A" the map has a car park or a garage with everything needed ; "B" it has one, something is missing (native.lacks) ;
--   "C" none, but a car can stop near the door: VCL builds the level ; "D" no place found for a car.
-- `seen` is false for all of them: this is a calculation on the drawn shapes of the map files (tools/build_parking_sites.py), the
-- game was not asked. The game parks its own cars on these places: they must be told off first (vcl_garage_port, reserve).
-- Common subset of Luau and Lua 5.1. No game call. Nothing is read before it is asked.

local S = {}
S.REACH = 60            -- metres round a door where a place for a car is looked for
S.LEVEL = 8             -- metres: no higher nor lower than this from the door
S.TILE = 256
S.SPLIT = -8            -- tiles west of it are in vcl_parking_points_1, the others in _2

-- key (the address of vcl_sites) | homes | class | preset | places x,y,z,h;... | foot | lane | native: kind;name;x,y,z;what is missing;places
S.TEXT = [[
at_m1188_831|starter|C|compact4|-1170.72,832.49,4.30,1.624;-1161.18,823.10,4.32,-3.135;-1217.30,825.94,4.81,0.000|-1190.85,831.36,4.83,1.571|-1176.91,832.16,4.38,-3.088|
at_m6822_163|motel|C|compact4|-6812.94,177.70,10.95,-1.949;-6819.62,180.74,11.08,-1.949;-6806.91,175.03,10.83,-1.949|-6821.60,157.77,11.01,-1.972|-6811.69,180.86,11.04,-1.949|
at_m1439_m1349|minimal|B|modern8|-1444.01,-1369.97,2.34,-1.024;-1395.88,-1316.39,1.66,2.790;-1424.03,-1307.19,2.69,-0.319|-1437.06,-1346.46,3.03,-0.349|-1449.31,-1373.20,2.23,0.547|workshop;ground floor workshop behind two roller doors 3 m wide;-1433.91,-1348.40,3.01;full of furniture, no free place for a car;
at_m1099_42|havana|C|compact4|-1085.69,44.20,2.05,-3.015;-1078.41,54.42,1.90,3.133;-1078.27,28.59,1.95,-3.131|-1099.35,44.66,1.93,0.000|-1084.91,38.05,2.05,-1.444|
at_m1212_2978|suburban|B|double2|-1216.59,2971.20,12.27,2.531;-1213.97,2969.36,12.29,2.531;-1195.42,2942.42,12.25,-1.198|-1214.40,2977.96,12.62,1.484|-1201.19,2940.17,12.07,0.373|garage;private garage of the house, two places, wide door;-1206.33,2966.61,12.66;the ground of the map is drawn up to 0.3 m over its floor, to be seen in game;-1202.18,2969.91,12.66,-0.618/-1204.87,2971.82,12.66,-0.618
at_m1040_1112|family|C|modern8|-1022.57,1112.35,4.87,0.359;-1045.82,1096.23,4.95,1.890;-1019.74,1113.22,4.82,-2.775|-1033.69,1105.45,5.06,-2.285|-1025.75,1111.15,4.94,0.359|
at_1912_825|ocean|C|modern8|1912.63,799.01,1.97,1.197;1895.10,828.30,2.18,-0.125;1918.53,796.71,1.96,1.197|1905.74,813.47,3.00,2.775|1911.39,795.84,2.04,1.197|
at_m702_m585|loft|B|industrial6|-714.54,-576.93,1.98,2.971;-712.03,-566.14,1.98,2.935;-682.16,-532.98,2.06,-1.805|-705.94,-586.64,2.13,1.920|-711.19,-577.50,1.98,2.971|carpark;covered hall under the building, about 15 x 35 m, 4 m high;-699.78,-576.00,2.17;its two roller shutters are closed and may not open;
at_m7173_447|villa|A|triple3|-7159.73,449.94,3.86,2.344;-7136.18,436.75,4.17,-2.140;-7146.00,417.81,4.64,1.082|-7173.50,444.59,3.73,3.010|-7155.29,454.27,3.85,-2.368|garage;private garage of the house, two places, wide door;-7161.93,452.33,3.80;;-7165.08,456.58,3.80,0.920/-7167.08,453.96,3.80,0.920
at_m346_852|tower|B|luxury12|-370.32,856.33,2.62,0.160;-391.98,893.28,1.81,2.633;-342.15,792.38,1.87,1.740|-362.88,846.43,2.75,1.745|-373.68,855.79,2.65,0.160|forecourt;covered forecourt with valet stands, 4.1 m high;-386.12,861.53,2.62;a place to stop, not to keep cars: open to the street;
at_m435_1061|sunset|B|modern8|-453.60,1084.85,1.26,-2.878;-486.62,1050.10,1.25,0.195;-490.40,1066.98,1.06,0.283|-438.72,1054.61,2.21,2.332|-451.98,1078.86,1.27,-1.307|carpark;covered way under the building, about 440 m2, 3.2 m high;-404.02,1044.01,1.90;no gate and no marked places: open to the street;
at_1698_2281|penthouse|B|luxury12|1684.80,2277.50,8.07,0.262;1675.90,2214.51,2.52,2.914;1694.58,2340.94,2.09,2.151|1689.89,2276.50,8.08,-3.054|1686.41,2271.51,8.06,1.833|forecourt;covered forecourt at the top of a ramp, 4.2 m high;1684.80,2277.50,8.08;a place to stop, not to keep cars: open to the street;
]]

local floor, sqrt, byte, find, sub, abs = math.floor, math.sqrt, string.byte, string.find, string.sub, math.abs

local function split(text, sep)
    local out, at = {}, 1
    while true do
        local k = find(text, sep, at, true)
        out[#out + 1] = sub(text, at, (k or 0) - 1)
        if not k then return out end
        at = k + 1
    end
end

local function point(text)
    local p = split(text, ",")
    if #p < 4 then return nil end
    return { x = tonumber(p[1]), y = tonumber(p[2]), z = tonumber(p[3]), h = tonumber(p[4]) }
end

local function row(line)
    local s = split(line, "|")
    if #s ~= 8 then return nil end
    local spare = {}
    for _, p in ipairs(split(s[5], ";")) do spare[#spare + 1] = point(p) end
    local access = table.remove(spare, 1)
    local native
    if s[8] ~= "" then
        local n = split(s[8], ";")
        local at = split(n[3], ",")
        native = { kind = n[1], name = n[2], x = tonumber(at[1]), y = tonumber(at[2]), z = tonumber(at[3]), lacks = n[4] ~= "" and n[4] or nil, places = {} }
        for _, p in ipairs(split(n[5] or "", "/")) do native.places[#native.places + 1] = point(p) end
    end
    return { key = s[1], homes = split(s[2], ","), class = s[3], preset = s[4], access = access, spare = spare, foot = point(s[6]),
        lane = point(s[7]), native = native, seen = false }
end

function S.list()
    local out = {}
    for line in string.gmatch(S.TEXT, "[^\n]+") do out[#out + 1] = row(line) end
    return out
end

function S.get(key)
    if type(key) ~= "string" or key == "" then return nil end
    for line in string.gmatch(S.TEXT, "[^\n]+") do
        if sub(line, 1, #key + 1) == key .. "|" then return row(line) end
    end
    return nil
end

-- The address a listing is at.
local function of_listing(id)
    for line in string.gmatch(S.TEXT, "[^\n]+") do
        local key, homes = string.match(line, "^([^|]+)|([^|]*)|")
        if key and find("," .. homes .. ",", "," .. id .. ",", 1, true) then return key end
    end
    return nil
end

-- THE PLACES OF THE WHOLE MAP ----------------------------------------------------------------------------------
local function value(c) return c > 93 and c - 36 or c - 34 end

local function look(i, j, x, y, z, reach, best)
    local text = require(i < S.SPLIT and "vcl_parking_points_1" or "vcl_parking_points_2")
    local name = i .. ":" .. j .. "="
    local from = 1
    if sub(text, 1, #name) ~= name then
        local _, e = find(text, "\n" .. name, 1, true)
        if not e then return best end
        from = e - #name + 1
    end
    from = from + #name
    local last = (find(text, "\n", from, true) or #text + 1) - 1
    for k = from, last - 5, 6 do
        local a, b, c, d, e, f = byte(text, k, k + 5)
        -- x and y come first: most places are left out before the rest is read
        local v = ((((value(a) * 91 + value(b)) * 91 + value(c)) * 91 + value(d)) * 91 + value(e)) * 91 + value(f)
        local rest = v % 344064                     -- 4096 heights * 84 headings
        local xy = (v - rest) / 344064
        local py = xy % 1280
        local px, wy = i * 256 + (xy - py) / 1280 / 5 + 0.1, j * 256 + py / 5 + 0.1
        local away = sqrt((px - x) ^ 2 + (wy - y) ^ 2)
        if away <= reach and (best == nil or away < best.d) then
            local turn = rest % 84
            local pz = (rest - turn) / 84 / 10 - 10
            if abs(pz - z) <= S.LEVEL then
                local h = turn / 84 * 2 * math.pi
                best = { x = px, y = wy, z = pz, h = h > math.pi and h - 2 * math.pi or h, d = away }
            end
        end
    end
    return best
end

-- To 0.2 m on the ground, 0.1 m in height and 4.3 degrees: the ground is to be asked again on the spot.
function S.near(x, y, z, reach)
    if not (type(x) == "number" and type(y) == "number" and type(z) == "number") then return nil end
    if x ~= x or y ~= y or z ~= z or abs(x) > 20000 or abs(y) > 20000 then return nil end
    reach = math.min(reach or S.REACH, S.TILE)
    local best
    for i = floor((x - reach) / S.TILE), floor((x + reach) / S.TILE) do
        for j = floor((y - reach) / S.TILE), floor((y + reach) / S.TILE) do best = look(i, j, x, y, z, reach, best) end
    end
    return best
end

-- ANY HOME -----------------------------------------------------------------------------------------------------
-- What is known of a home: its listing, its address, where one stands before its door, and its way in from the street.
local function known(home)
    if type(home) == "string" then
        local key = of_listing(home)
        if key then return { key = key } end
        home = S.find and S.find(home) or nil
    end
    if type(home) ~= "table" then return nil end
    if type(home.site) == "string" and home.site ~= "" and home.place ~= "site" then
        local B = require("vcl_buildings")
        local main = B.main(home.site)
        if S.get(main) then return { key = main } end
        local b = B.get(main)
        if b and b.gps then return { key = main, x = b.gps.x, y = b.gps.y, z = b.gps.z, home = home } end
        if b and type(home.x) == "number" and type(home.y) == "number" and type(home.z) == "number" then
            return { key = main, x = home.x, y = home.y, z = home.z - 1, home = home }        -- the street way in is not known
        end
    end
    if type(home.x) ~= "number" or type(home.y) ~= "number" or type(home.z) ~= "number" then return nil end
    -- (the record keeps the height of a standing person, one metre over the floor)
    return { x = home.x, y = home.y, z = home.z - 1, home = home }
end

local function made(k)
    local p = S.near(k.x, k.y, k.z)
    local access = p and { x = p.x, y = p.y, z = p.z, h = p.h } or nil
    -- Doors with the same nearest place share it: they are one building, or as good as one.
    local at = access or k
    local key = k.key or string.format("%s_%d_%d", access and "car" or "door", floor(at.x * 5 + 0.5), floor(at.y * 5 + 0.5))
    local home = k.home or {}
    local foot = { x = home.x or k.x, y = home.y or k.y, z = home.z and home.z - 1 or k.z, h = home.heading or 0 }
    foot.h = foot.h > 0 and foot.h - math.pi or foot.h + math.pi         -- the record looks at the door
    return { key = key, homes = {}, class = access and "C" or "D", preset = "compact4", access = access, spare = {}, foot = foot,
        away = p and p.d or nil, generic = true, seen = false }
end

function S.of(home)
    local k = known(home)
    if not k then return nil end
    return not k.home and S.get(k.key) or made(k)
end

function S.key(home)
    local k = known(home)
    if not k then return nil end
    return k.key or made(k).key
end

-- A building of high standing gives two places with each home, and its other places cost more.
function S.standing_of(site) return site.preset == "luxury12" and 2 or 1 end
-- What there is for a car at a home that is for sale, before anything is built or bought. nil: nothing.
function S.promise(sites, plans, id)
    local ok, site = pcall(sites.of, id)
    if not ok or type(site) ~= "table" or not site.access then return nil end
    local plan = plans.get(site.preset) or plans.get("compact4")
    local n, with = 0, site.included or S.standing_of(site)
    for _, b in ipairs(plan.bays) do if b.t ~= "workshop" then n = n + 1 end end        -- (a workshop bay is bought apart)
    return string.format("%s, %d places, %d included", plan.kind == "private" and "Private garage" or "Underground parking", n, math.min(n, with))
end

return S
