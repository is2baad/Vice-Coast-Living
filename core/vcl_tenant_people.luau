-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL tenant people: who a tenant is. The same seed always gives the same person, so a save only keeps a small number.
--
-- Every name is invented. A profile only shifts averages (age, job, income, taste, care of the home); temper, patience and
-- "linked" are drawn apart from it, so neither a job nor a profile says anything about violence or unpaid rent.
-- Logic only, no game call. Common subset of Luau and Lua 5.1.

local People = {}

local floor, max, min = math.floor, math.max, math.min

-- A whole number (0 to 2^31 - 2) from whole numbers, always the same one. The squares keep two draws of one seed from
-- following each other; everything stays under 2^53.
function People.hash(a, b, c)
    local x = (a * 16807 + (b or 0) * 48271 + (c or 0) * 69621 + 12345) % 2147483647
    for _ = 1, 3 do
        local y = x % 90000000
        x = (y * y + x * 31 + 977) % 2147483647
    end
    return x
end
local hash = People.hash

-- One pick in a list / a number of [lo, hi], from the n-th draw of this seed.
local function roll(seed, n) return hash(seed, n, 7) % 10000 / 10000 end
local function pick(list, seed, n) return list[1 + floor(roll(seed, n) * #list)] end
local function between(lo, hi, seed, n) return floor(lo + roll(seed, n) * (hi - lo + 1)) end

local FIRST = {
    f = { "Alma", "Bianca", "Carmen", "Dahlia", "Elise", "Farah", "Greta", "Hazel", "Imani", "Joelle", "Keiko", "Leonie",
        "Maribel", "Nadia", "Opal", "Paloma", "Renata", "Selma", "Tamsin", "Ursula", "Vivian", "Winnie", "Yesenia", "Zora",
        "Anika", "Brielle", "Celeste", "Delphine", "Esme", "Flora" },
    m = { "Abel", "Basil", "Cedric", "Dario", "Emmett", "Felix", "Gideon", "Hector", "Ivan", "Jonah", "Kwame", "Leandro",
        "Milo", "Nestor", "Omar", "Percy", "Quincy", "Rafael", "Silas", "Teodoro", "Ulises", "Victor", "Warren", "Xavier",
        "Yusuf", "Zeke", "Arturo", "Bram", "Curtis", "Desmond" },
}
local LAST = { "Abernoth", "Alcazar", "Bellweather", "Bonacord", "Cardenal", "Castellow", "Coldwater", "Daventry", "Delacruz",
    "Desrosier", "Eastlake", "Escamilla", "Fairbairn", "Fontenot", "Galindo", "Greenhalgh", "Haddix", "Holloman", "Ibarra",
    "Ingersol", "Jefferies", "Kowalczyk", "Lachance", "Larrabee", "Lindqvist", "Maldonado", "Marchetti", "Merriweather",
    "Montrose", "Nakagawa", "Novak", "Okonjo", "Ostrander", "Palacios", "Pemberton", "Quintero", "Radcliff", "Rosales",
    "Sandoval", "Sinclair", "Sorrento", "Tavares", "Thibodeaux", "Underhill", "Valdivia", "Vandermeer", "Whitlock",
    "Yamada", "Yarbrough", "Zambrano" }

-- The twelve names of the leases written before tenants had a life: vcl_rentals.TENANTS, in the same order. Here only to
-- know who is who: odd ones are women, even ones men.
local function old_sex(index) return index % 2 == 1 and "f" or "m" end

-- age, household: from, to. pay: what the income is multiplied by. care: around this. walls, floor, light: what he likes,
-- first ones more often.
People.PROFILES = {
    { id = "student", age = { 19, 27 }, home = { 1, 2 }, pay = 0.92, care = 52,
        jobs = { "Nursing student", "Film student", "Marine biology student", "Law student", "Graduate student" },
        walls = { "blue", "white", "sage" }, floor = { "oak", "concrete" }, light = { "cozy", "modern" } },
    { id = "young worker", age = { 22, 34 }, home = { 1, 2 }, pay = 0.98, care = 58,
        jobs = { "Barista", "Lab technician", "Junior accountant", "Dental assistant", "Web developer", "Bus driver" },
        walls = { "white", "sage", "blue" }, floor = { "oak", "concrete" }, light = { "modern", "warm" } },
    { id = "family", age = { 29, 48 }, home = { 3, 5 }, pay = 1.05, care = 60,
        jobs = { "School teacher", "Pharmacist", "Electrician", "Bank clerk", "Physical therapist", "Site manager" },
        walls = { "sage", "white", "blue" }, floor = { "oak", "travertine" }, light = { "warm", "cozy" } },
    { id = "retired", age = { 62, 79 }, home = { 1, 2 }, pay = 1, care = 74,
        jobs = { "Retired postmaster", "Retired teacher", "Retired ship's cook", "Retired nurse", "Retired surveyor" },
        walls = { "white", "sage" }, floor = { "travertine", "oak" }, light = { "warm", "neutral" } },
    { id = "executive", age = { 34, 58 }, home = { 1, 3 }, pay = 1.18, care = 68,
        jobs = { "Hotel director", "Insurance executive", "Port logistics manager", "Head of sales", "Airline manager" },
        walls = { "white", "blue" }, floor = { "marble", "oak", "granite" }, light = { "luxury", "neutral" } },
    { id = "artist", age = { 23, 56 }, home = { 1, 2 }, pay = 0.94, care = 54,
        jobs = { "Painter", "Session musician", "Photographer", "Set designer", "Ceramic artist", "Dance teacher" },
        walls = { "blue", "sage", "white" }, floor = { "concrete", "oak" }, light = { "miami", "cozy" } },
    { id = "party-goer", age = { 21, 36 }, home = { 1, 3 }, pay = 1, care = 44,
        jobs = { "Radio host", "Event planner", "Bartender", "Swimwear buyer", "Tour guide" },
        walls = { "blue", "white" }, floor = { "concrete", "granite" }, light = { "miami", "modern" } },
    { id = "entrepreneur", age = { 27, 55 }, home = { 1, 3 }, pay = 1.12, care = 60,
        jobs = { "Food truck owner", "Boat rental owner", "App founder", "Gym owner", "Florist", "Print shop owner" },
        walls = { "white", "sage" }, floor = { "oak", "granite" }, light = { "modern", "neutral" } },
    { id = "demanding", age = { 30, 66 }, home = { 1, 2 }, pay = 1.08, care = 72,
        jobs = { "Art dealer", "Restaurant critic", "Architect", "Orthodontist", "Interior stylist" },
        walls = { "white", "sage" }, floor = { "marble", "travertine" }, light = { "luxury", "neutral" } },
    { id = "careless", age = { 21, 50 }, home = { 1, 3 }, pay = 0.98, care = 30,
        jobs = { "Delivery driver", "Game tester", "Surf instructor", "Line cook", "Call center agent" },
        walls = { "white", "blue" }, floor = { "concrete", "oak" }, light = { "modern", "warm" } },
    -- Knows everybody in town: neighbours, shops, the city hall. Nothing to do with `linked`.
    { id = "connected", age = { 28, 60 }, home = { 1, 3 }, pay = 1.06, care = 60,
        jobs = { "Real estate columnist", "Union secretary", "Wedding planner", "City hall clerk", "Barber" },
        walls = { "white", "sage", "blue" }, floor = { "oak", "marble" }, light = { "warm", "luxury" } },
}

-- seed: a whole number from 0 ; name_index: 1..12 to keep the name of an older lease, else nil or 0 ; rent: what is asked
-- on day one (the income is drawn around it).
function People.person(seed, name_index, rent)
    seed = max(0, floor(tonumber(seed) or 0))
    rent = max(1, floor(tonumber(rent) or 1500))
    local p = pick(People.PROFILES, seed, 1)
    local who = { profile = p.id }
    local old = require("vcl_rentals").TENANTS[name_index or 0]
    if old then
        who.sex, who.name = old_sex(name_index), old
        who.first = old:match("^(%S+)")
    else
        who.sex = roll(seed, 2) < 0.5 and "f" or "m"
        who.first = pick(FIRST[who.sex], seed, 3)
        who.name = who.first .. " " .. pick(LAST, seed, 4)
    end
    who.age = between(p.age[1], p.age[2], seed, 5)
    who.job = pick(p.jobs, seed, 6)
    who.household = between(p.home[1], p.home[2], seed, 7)
    who.income = max(rent * 2, floor(rent * (2.7 + 1.5 * roll(seed, 8)) * p.pay / 10) * 10)
    -- The most he can put into a rent: between 30 and 42 % of the income, and always a little over the first rent.
    who.budget = max(math.ceil(rent * 1.06), floor(who.income * (0.30 + 0.12 * roll(seed, 9))))
    -- Two draws each: most people are in the middle, a few at the ends.
    who.temper = floor((roll(seed, 10) + roll(seed, 11)) * 50.5)
    who.patience = floor((roll(seed, 12) + roll(seed, 13)) * 50.5)
    who.care = max(0, min(100, p.care + between(-22, 22, seed, 14)))
    local function taste(list, n) return list[roll(seed, n) < 0.6 and 1 or 1 + floor(roll(seed, n + 1) * #list)] end
    who.taste = { walls = taste(p.walls, 15), floor = taste(p.floor, 17), light = taste(p.light, 19) }
    who.linked = hash(seed, 21, 3) % 25 == 0
    who.look = hash(seed, 22, 3) % 10000
    return who
end

return require("vcl_memory").page("vcl_tenant_people", People)
