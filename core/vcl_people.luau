-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL people: the tenant in person, and the scenes a conflict may lead to.
--
--   presence   a let home is lived in: the tenant sits, lies or stands there when the owner comes, always the same face,
--              and says a word in keeping with their relation
--   scenes     what vcl_tenants says is due (waiting, insults, a fist fight, friends, following, an ambush): one at a
--              time, announced before by its messages, always with a way out (talk, pay, run), never twice
--
-- The rule everything here serves: NOBODY IS LEFT BEHIND, and nobody of the game is touched. Whoever is asked of the game
-- has a record from before the call until the game says he is gone; the records live apart from the presence and the
-- scenes, so an error in those cannot lose one. The same list is kept on disk (o.note) for the start after a crash.
--
-- Logic only: the game is behind o.port (vcl_people_port). Common subset of Luau and Lua 5.1.
-- Conventions of vcl_geometry: metres, z up, radians, heading 0 looks along +Y, turning left is positive.

local G = require("vcl_geometry")
local Living = require("vcl_living")

local P = {}
P.__index = P

P.LOOK = 1              -- seconds between two looks around when nothing goes on
P.LIVE = 0.5            -- ... with the tenant there
P.STEP = 0.25           -- ... in a scene
P.STAND = 1.0           -- a standing person's origin above the floor
-- Records
P.LOAD = 8              -- seconds a model may take to load
P.WAIT = 10             -- seconds a person asked for may take to come
P.LATE = 45             -- seconds one who never came is still watched for, to be taken away
P.ASTRAY = { 3, 7 }     -- seconds after which he is looked for above and under his place too: he may have come beside the room
P.COLUMN = { 5, 40 }    -- metres around it, metres up and down
P.APART = 3.5           -- metres between the place where one did not come and the next one tried
P.AGAIN_IN = 5          -- seconds before he is asked for again ; twice as long each time, a minute at most
P.BAD = 600             -- seconds a model that brought nobody is left out
P.PASSAGE = 12          -- seconds a passage may last: he is not taken away while the owner is on his way in
P.NEAR = 1.6            -- metres from the place asked for: he comes there
P.REMOVE = 0.5          -- seconds between two attempts to take somebody away
P.FAILS = 2             -- times a model may fail before it is left out
P.GIVE_UP = { 6, 600 }  -- so many failures in a row: nobody for so many seconds
P.PAUSES = { 30, 120, 600 }     -- seconds of rest after an error, the next, all the others
P.NOTED = 12            -- records kept on disk
-- Presence
P.DOOR = 7              -- metres to the door of the home: he is there before the owner goes in
P.LEAVE = 25            -- metres from it: he is taken away again
P.GREET = 7
P.TALK = 1.9
P.PRESS = 0.9           -- radians: the player looks at him
P.TRY = 2.5             -- seconds a pose has to be taken by the game
P.POSED = 7             -- seconds to a person who really sits
P.AGAIN = 300           -- seconds before he greets again
P.HURT = 600            -- seconds away after he was killed
P.SECOND = 0.35         -- chance that one of the household is there too
P.MOST = 60             -- places thought of in a home
P.SPOTS = 5             -- places tried in one look: each one costs several rays
-- Scenes
P.SCAN = 2              -- seconds between two questions "is a scene due?"
P.GAP = 90              -- seconds between two scenes, whatever is due
P.RUN = 80              -- metres: he got away
P.RUN_CAR = 140         -- the same when he is followed by a car
P.LONG = 90             -- seconds a scene lasts
P.HARD = 180            -- seconds after which everything is taken away, whatever goes on
P.GRACE = 9             -- seconds between the first word and the first blow
P.WORDS = 6             -- seconds between two lines
P.GONE = 35             -- metres: he can be taken away unseen
P.AFTER = 25            -- seconds the people of a scene have to walk away
P.BEATEN = 0.35         -- share of his health under which an unarmed man gives up
P.JUMP = 120            -- metres between two looks: a teleport
P.TRIES = 3             -- times a scene that never showed is tried
P.CRUMB = 6             -- metres between two marks of the way the player drove
P.CAR_AT = 35           -- metres behind the player where a car is put
P.CAST = { wait = 1, insult = 1, fight = 1, follow = 1, gang = 2, ambush = 2 }     -- at least; gang and ambush: one more, maybe

local abs, sqrt, floor, max, min, pi = math.abs, math.sqrt, math.floor, math.max, math.min, math.pi
local function flat(ax, ay, bx, by) return sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end
local function toward(ax, ay, bx, by) return math.atan2(-(bx - ax), by - ay) end    -- the heading from a to b

-- Who looks like what ------------------------------------------------------------------------------------------------
-- By sex and age only. Names of the build's own character kits; not every kit can be put in the world, so each one is
-- asked of the game first (port.model) and the next one is taken when it is refused.
local function names(sex, list)
    local out = {}
    for i, n in ipairs(list) do out[i] = "a_" .. sex .. "_" .. n .. "_00" end
    return out
end
local ADULT = { "x_aa_genpop_casual_mixed_mid", "x_aa_daywear_casual_mixed_mid", "x_aa_genpop_casual_mixed_low",
    "x_aa_localdaywear_casual_mixed_mid", "x_aa_activewear_casual_mixed_mid", "x_aa_hiphop_casual_mixed_mid" }
local YOUNG = { "y_aa_genpop_casual_mixed_mid", "y_aa_hipsterarty_casual_mixed_mid", "y_aa_streetwear_casual_mixed_mid" }
local OLD = { "o_aa_genpopretireecasual_mixed_mixed_mid" }
P.MODELS = {
    m = { young = names("m", YOUNG), adult = names("m", ADULT), old = names("m", OLD) },
    f = { young = names("f", YOUNG), adult = names("f", ADULT), old = names("f", OLD) },
}
-- Friends of a scene: anybody, or one of these.
P.TOUGH = { "s_m_x_aa_bouncerlow_00", "a_m_x_aa_criminalcity_casual_mixed_mid_00", "s_m_x_aa_privatesecurityhigh_00" }
P.CARS = { "0xBF0A70C52349C98F" }       -- a four-door sedan (the example of VISE's own documentation)

-- The models for a person, the best first; the same person always gets the same list in the same order.
function P.looks(sex, age, look)
    local of = P.MODELS[sex == "f" and "f" or "m"]
    local first = (age or 35) < 30 and of.young or (age or 35) >= 62 and of.old or of.adult
    local out, seen = {}, {}
    local n = max(0, floor(tonumber(look) or 0))
    for _, list in ipairs({ first, of.adult, of.young, of.old }) do
        for i = 1, #list do
            local name = list[(n + i - 1) % #list + 1]
            if not seen[name] then
                seen[name] = true
                out[#out + 1] = name
            end
        end
    end
    return out
end

-- What he says --------------------------------------------------------------------------------------------------------
P.LINES = {
    warm = { "Hey, good to see you! Come on in.", "Look who's here! Make yourself at home.", "Hi! The place is great, really." },
    polite = { "Hello. Come in, please.", "Oh, hi. Everything all right?", "Hey. Looking around? Go ahead." },
    cold = { "Oh. It's you.", "You could have called first.", "Make it quick, please." },
    tense = { "You've got some nerve coming here.", "We need to talk. And you know why.", "Finally. Do you ever read my messages?" },
    wish = { "Good timing. Did you see my message?", "Hi. I asked you for something, remember?" },
    sleep = { "Mmh... what time is it?", "Do you know how late it is?", "Huh? I was asleep..." },
    wait = { "There you are. I've been waiting for you.", "I'm not leaving until we talk about my home.", "Think about it. I won't ask forever." },
    insult = { "Hey! Slumlord! Yes, you!", "You take my money and you do nothing. You're a joke.", "Everybody here should know who you are!" },
    fight = { "That's it. I've had enough of you.", "Last chance: talk to me, or we settle this right here." },
    gang = { "Remember me? I brought some friends.", "Last chance: talk, or walk away fast." },
    follow = { "Keep walking. I'm right behind you.", "I know where you live. How does that feel?", "We're not done, you and me." },
    ambush = { "You were warned. More than once.", "Settle this now, or start running." },
    settled = { "All right. We're good, then.", "Fine. Let's leave it at that." },
    leave = { "This isn't over.", "You'll hear from me." },
    beaten = { "Okay, okay! Enough!", "Stop! I'm leaving!" },
}

-- Poses ---------------------------------------------------------------------------------------------------------------
-- Names of the build's scenarios; which ones look right only the game can tell. The game's word is checked, a refused
-- name is left out from then on, and without any he simply stands.
P.STANDING = {
    phone = { "stand_cellphone", "stand_wait", "stand_generic" },
    kitchen = { "stand_drink", "stand_wait", "stand_generic" },
    angry = { "stand_armscrossed", "stand_stressed", "stand_wait" },
    stand = { "stand_wait", "stand_cellphone", "stand_generic" },
}
P.SITTING = {          -- tried before the ways a player sits (vcl_living)
    tv = { ["sofa/middle"] = "sit_sofa_middle_watchtv", ["sofa/single"] = "sit_sofa_middle_watchtv", ["sofa/right"] = "sit_sofa_rightside_watchtv" },
    phone = { chair = "sit_chair_cellphone" },
    sleep = { armchair = "sit_chair_fallasleep", chair = "sit_chair_fallasleep" },
}
-- Where he would rather be: the lowest first.
local RANK = {
    sleep = { bed = 1, sofa = 3, armchair = 4, chair = 6, stand = 8 },
    tv = { sofa = 1, armchair = 2, chair = 4, office = 5, bed = 6, bench = 6, stand = 7, kitchen = 8 },
    phone = { armchair = 1, sofa = 2, chair = 3, office = 3, bench = 4, stand = 5, kitchen = 6, bed = 7 },
    kitchen = { kitchen = 1, stand = 2, barstool = 3, chair = 3, stool = 4, sofa = 5, armchair = 5, office = 6, bed = 8 },
    angry = { stand = 1, kitchen = 2, chair = 4, armchair = 5, sofa = 5, bed = 9 },
}
function P.activity(hour, look)
    hour, look = (hour or 12) % 24, tonumber(look) or 0
    if hour >= 23 or hour < 7 then return "sleep" end
    if hour < 9 or (hour >= 12 and hour < 14) or (hour >= 18 and hour < 20) then return "kitchen" end
    if hour >= 20 then return "tv" end
    return look % 3 == 0 and "tv" or "phone"
end

local KITCHEN = { fridge = true, stove = true, oven = true, sink = true, dishwasher = true }
local function thing(self, model)
    if self.o.kind then
        local k = self.o.kind(model)
        if k == "tv" then return "tv" end
        return KITCHEN[k] and "kitchen" or nil
    end
    if model:find("^prop_am_tv_%d") then return "tv" end
    if model:find("^prop_am_fridge_%d") or model:find("_stove_electric") or model:find("kitchen_cupboard") then return "kitchen" end
    return nil
end

-- o.port      the game (vcl_people_port)
-- o.rules, o.tenants (see DESIGN.md), o.random() -> 0..1, o.log(line)
-- o.near()    -> the homes to look at: ids, or what home(id) gives
-- o.home(id)  -> { id, inside = function(x, y, z), door = { x, y, z, h } (outside), pieces = { { model, x, y, z, h } },
--                ready (false while its room does not stand), frame, w, d (optional), avoid = { { x, y }, ... } (optional) }
-- o.def(model) -> { bb_min, bb_max } (optional but useful: the furniture catalogue), o.kind(model) (vcl_fixtures, optional)
-- o.hint(text or nil), o.say(text), o.open(id) (the page where a conflict is settled), o.busy() (a menu, a passage),
-- o.taken() (E belongs to a door or a seat), o.gen() (the number of the save), o.note = { get(), set(table) }
-- o.on_visit(id), o.on_hurt(id, dead) (optional)
function P.new(o)
    local self = setmetatable({ o = o, port = o.port, rules = o.rules, tenants = o.tenants, clock = 0, next_at = 0, recs = {},
        known = {}, bad = {}, failed = {}, missed = 0, quiet = 0, away = {}, greeted = {}, done = {}, shown = {}, no_pose = {},
        no_spot = {}, noshow = 0, points = {}, chairs = {}, owed = {}, reports = {}, scene_at = 0, scene_after = 0, errors = 0, said = {}, turn = 0 }, P)
    self.random, self.log = o.random or math.random, o.log or function() end
    if o.note then
        local ok, t = pcall(o.note.get)
        if ok and type(t) == "table" and type(t.list) == "table" then self.old = t end
    end
    return self
end

function P:_say_once(key, line)
    if self.said[key] then return end
    self.said[key] = true
    pcall(self.log, "VCL|PEOPLE|" .. line)
end
function P:_hint(text)
    if self.hinted == text then return end
    self.hinted = text
    if self.o.hint then self.o.hint(text) end
end
function P:_speak(who, kind)
    local list = P.LINES[kind]
    local line = list[min(#list, floor(self.random() * #list) + 1)]
    if self.o.say then self.o.say(who .. ": " .. line) end
end
function P:_line(who, kind, n) if self.o.say then self.o.say(who .. ": " .. P.LINES[kind][n]) end end

-- The records ---------------------------------------------------------------------------------------------------------
-- { kind = "ped" | "car", model, x, y, z, h, who, room (in a home of ours), phase, t, at, handle, unwanted, failed }
-- phase: load (the model) -> asked (the game was asked for him) -> here (found: `handle`).
function P:_ask(kind, model, x, y, z, h, who, room)
    local r = { kind = kind, model = model, x = x, y = y, z = z, h = h, who = who, room = room, phase = "load", t = self.clock, at = 0, tries = 0 }
    self.recs[#self.recs + 1] = r
    return r
end

function P:_forget(r)
    for i, q in ipairs(self.recs) do
        if q == r then table.remove(self.recs, i) break end
    end
    r.dropped, self.dirty = true, true
    self:_release(r)
end
function P:_release(r)
    if not r.loaded then return end
    r.loaded = nil
    if not pcall(self.port.release, r.model) then self.owed[#self.owed + 1] = { model = r.model, tries = 0 } end
end
function P:_unwant(r)
    if not r or r.unwanted then return end
    r.unwanted, r.at = true, 0
end

local function held(self, handle)
    for _, r in ipairs(self.recs) do if r.handle == handle then return r end end
    return nil
end

-- Is this one of ours? For whoever clears strangers away.
function P:ours(handle) return held(self, handle) ~= nil end

-- why: for the log. Nobody can tell afterwards what the game did not do.
function P:_missed(r, why)
    r.failed = true
    if r.kind == "car" then return end
    self.noshow = self.noshow + 1
    if self.noshow <= 20 then
        local ok, free = pcall(function() return self.port.room and self.port.room() end)
        pcall(self.log, string.format("VCL|PEOPLE|NOSHOW|%s|%s|%.1f s|%.1f %.1f %.1f|room=%s", tostring(why or "call"), r.model, self.clock - r.t,
            r.x, r.y, r.z, tostring(ok and free or "?")))
    end
    self.failed[r.model] = (self.failed[r.model] or 0) + 1
    if self.failed[r.model] >= P.FAILS then
        self.failed[r.model] = nil
        self.bad[r.model] = self.clock + P.BAD
        self:_say_once("bad/" .. r.model, "MODEL|left out|" .. r.model)
    end
    self.missed = self.missed + 1
    if self.missed >= P.GIVE_UP[1] then
        self.missed, self.quiet = 0, self.clock + P.GIVE_UP[2]
        self:_say_once("give_up", "GIVE_UP|the game brings nobody")
    end
end

-- The one asked for, among those of that model near the place: who was there before is the game's.
function P:_arrived(r)
    local best, cost
    for _, e in ipairs(self.port.find(r.kind, r.model, r.x, r.y, r.z, P.NEAR + 1) or {}) do
        local d = flat(e.x, e.y, r.x, r.y)
        -- Asked for by the script before this one: who was there then is not known any more. The game brings its new people
        -- unseen: only such a one can be ours, anybody else is let be.
        local sure
        if r.before then sure = not r.before[e.handle] else sure = e.hidden == true end
        if sure and d <= P.NEAR and abs(e.z - r.z) < 2.5 and not held(self, e.handle) and (not cost or d < cost) then
            best, cost = e.handle, d
        end
    end
    return best
end

-- Not at his place: did he come over it or under it (the rooms stand high above the street) ? Only one the game has not shown
-- yet can be ours. He is brought to his place. True when it is done.
function P:_astray(r)
    local n = (r.astray or 0) + 1
    if r.kind ~= "ped" or r.unwanted or not r.before or not self.port.bring or not P.ASTRAY[n] or self.clock - r.t < P.ASTRAY[n] then return nil end
    r.astray = n
    local best, cost
    for _, e in ipairs(self.port.find(r.kind, r.model, r.x, r.y, r.z, P.COLUMN[2]) or {}) do
        local d = flat(e.x, e.y, r.x, r.y)
        if e.hidden and d <= P.COLUMN[1] and not r.before[e.handle] and not held(self, e.handle) and (not cost or d < cost) then best, cost = e, d end
    end
    if not best or self.port.bring(best.handle, r.model, r.x, r.y, r.z, r.h) == false then return nil end
    self.log(string.format("VCL|PEOPLE|ASTRAY|%s|%.1f m beside|%.1f m up", r.model, cost, best.z - r.z))
    return best.handle
end

function P:_one(r)
    local port = self.port
    if r.phase == "load" then
        if r.unwanted then return self:_forget(r) end
        r.loaded = true                         -- before the call: what fails half way is given back too
        if port.load(r.model) ~= true then
            if self.clock - r.t > P.LOAD then
                self:_missed(r, "not loaded")
                self:_forget(r)
            end
            return
        end
        local before, close = {}, false
        -- As far as P:_astray may look: whoever is there already is somebody of the game.
        for _, e in ipairs(port.find(r.kind, r.model, r.x, r.y, r.z, r.kind == "ped" and port.bring and P.COLUMN[2] or P.NEAR + 1) or {}) do
            before[e.handle] = true
            if flat(e.x, e.y, r.x, r.y) < 1 and abs(e.z - r.z) <= 2.5 then close = true end
        end
        if close then                           -- somebody of the game who looks alike stands there: not now
            if self.clock - r.t > P.LOAD then
                r.failed = true
                self:_say_once("close/" .. r.model, "NOSHOW|somebody like him is there|" .. r.model)
                self:_forget(r)
            end
            return
        end
        -- Written down first: if everything stops during the call, the next start knows where to look.
        r.before, r.phase, r.t, self.dirty = before, "asked", self.clock, true
        self:_save()
        if port.ask(r.kind, r.model, r.x, r.y, r.z, r.h) ~= true then
            self:_missed(r, "refused")
            self:_forget(r)
        end
        return
    end
    if r.phase == "asked" then
        local e = self:_arrived(r) or self:_astray(r)
        if e then
            r.handle, r.phase, r.t, self.dirty = e, "here", self.clock, true
            self:_release(r)
            self:_save()
            if r.unwanted then return end
            if port.dress(r.kind, e, r.model) == false then return self:_missed(r, "gone at once") end
            if r.kind == "ped" then self.missed, self.failed[r.model] = 0, nil end
            return
        end
        if not r.unwanted and self.clock - r.t > P.WAIT then
            self:_missed(r, "nobody came")
            self:_unwant(r)
            r.lost = true           -- still watched for, but he may be asked for again, elsewhere
        end
        if r.unwanted and self.clock - r.t > P.LATE then self:_forget(r) end
        return
    end
    if not r.unwanted then return end
    local there = port.where(r.handle, r.model)
    if there == false then return self:_forget(r) end
    if there == nil then return end
    if r.kind == "car" then
        for _, q in ipairs(self.recs) do if q.car == r and not q.dropped then return end end     -- his driver first
        if port.aboard(r.handle) then return end                                                -- the player took it
    end
    r.tries = r.tries + 1
    if r.tries == 10 then self:_say_once("stays", "STAYS|" .. r.model) end
    if r.tries >= 10 then r.at = self.clock + 5 end
    r.off = port.remove(r.kind, r.handle, r.model) == true and self.clock or nil
end

function P:_work()
    for i = #self.recs, 1, -1 do
        local r = self.recs[i]
        if r and self.clock >= r.at then
            r.at = self.clock + (r.phase == "here" and P.REMOVE or 0.2)
            local ok, err = pcall(self._one, self, r)
            if not ok then
                self:_say_once("call/" .. r.phase, "ERROR|" .. r.phase .. "|" .. tostring(err))
                -- Asked for or not, nobody knows: he is watched for, and taken away if he comes. An error while he is
                -- only looked for says nothing about him: looked for again.
                if r.phase == "load" then
                    self:_missed(r)
                    self:_forget(r)
                elseif r.phase == "asked" and self.clock == r.t then
                    self:_missed(r)
                    self:_unwant(r)
                elseif r.phase == "here" and not r.unwanted then
                    self:_missed(r)
                end
            end
        end
    end
    for i = #self.owed, 1, -1 do
        local w = self.owed[i]
        w.tries = w.tries + 1
        if pcall(self.port.release, w.model) or w.tries > 50 then table.remove(self.owed, i) end
    end
end

-- The list on disk: who may still be there if the script stops now.
function P:_save()
    self.dirty = not pcall(self._keep, self)
    if self.dirty then self.keep_at = self.clock + 1 end
end
function P:_keep()
    if not self.o.note or self.old then return end          -- what the last script left is not read yet
    local list = {}
    for _, r in ipairs(self.recs) do
        if r.phase ~= "load" and #list < P.NOTED then
            local text
            if r.handle then text = self.port.tell(r.handle) end
            list[#list + 1] = { k = r.kind, m = r.model, x = r.x, y = r.y, z = r.z, r = r.room or nil, w = r.who, e = text }
        end
    end
    local s = self.scene
    local scene = s and not s.told and s.seen and { id = s.id, uid = s.uid } or nil
    if #list == 0 and not scene then return self.o.note.set({}) end
    self.o.note.set({ t = self.port.now(), list = list, scene = scene })
end

-- What the script before this one left. The clock of the game starts again with the game: nobody of then is there.
function P:_recall()
    local old = self.old
    if not old then return end
    local now = self.port.now()
    if type(now) ~= "number" then return end
    self.old, self.dirty = nil, true
    if type(old.t) ~= "number" or now < old.t then return end
    local n = 0
    for i, w in ipairs(old.list) do
        if i <= P.NOTED and type(w) == "table" and type(w.m) == "string" and type(w.x) == "number" and type(w.y) == "number"
            and type(w.z) == "number" then
            local ok, e = pcall(self.port.from, w.e)
            e = ok and e or nil
            self.recs[#self.recs + 1] = { kind = w.k == "car" and "car" or "ped", model = w.m, x = w.x, y = w.y, z = w.z, h = 0,
                who = type(w.w) == "string" and w.w or nil, room = w.r == true or nil, phase = e and "here" or "asked", handle = e, t = self.clock, at = 0, tries = 0, unwanted = true }
            n = n + 1
        end
    end
    if type(old.scene) == "table" then self.old_scene = old.scene end
    self.old_until = self.clock + 60
    if n > 0 then self.log("VCL|PEOPLE|LEFTOVER|" .. n) end
end

-- A model for this person that the game takes, or nil.
function P:_model(list)
    for _, name in ipairs(list) do
        if (self.bad[name] or 0) <= self.clock then
            if self.known[name] == nil then
                self.known[name] = self.port.model(name) == true
                if not self.known[name] then self:_say_once("no/" .. name, "MODEL|refused|" .. name) end
            end
            if self.known[name] then return name end
        end
    end
    self:_say_once("nobody", "MODEL|none can be used")
    return nil
end

local function person_of(row) return row.person or row end
local function key_of(id, p) return id .. "/" .. tostring(p.name) .. "/" .. tostring(p.look) end
local function first_of(p) return tostring(p.first or p.name or "Tenant") end

-- Is anybody of this name still in the world, or on his way out? One who never came does not count (see P:_place).
function P:_still(who)
    for _, r in ipairs(self.recs) do if r.who == who and not (r.lost and r.phase == "asked") then return true end end
    return false
end

-- Places --------------------------------------------------------------------------------------------------------------
function P:_floor(x, y, z)
    local _, _, f = self.port.ray(x, y, z + 0.5, x, y, z - 2.2)
    return f
end
-- Room for a body there, and nothing between (sx, sy) and it: vcl_living's own test.
function P:_free(x, y, base, sx, sy) return Living._free(self, x, y, base, sx, sy) end
function P:_clear(ax, ay, az, bx, by, bz) return self.port.ray(ax, ay, az, bx, by, bz) == nil end
-- Can the player see somebody appear there? Behind him, behind a wall, or far.
function P:_hidden(me, x, y, z)
    local d = flat(me.x, me.y, x, y)
    if d >= 25 then return true end
    if d < 6 then return false end
    if abs(G.delta(toward(me.x, me.y, x, y), me.h)) > 1.9 then return true end
    return not self:_clear(me.x, me.y, me.z + 0.6, x, y, z + 0.6)
end

function P:_points(model)
    local list = self.points[model]
    if not list then
        local def = self.o.def and self.o.def(model) or nil
        if not def and Living.exact(model) then def = { bb_min = { -1, -1, 0 }, bb_max = { 1, 1, 1 } } end
        list = def and Living.points(model, def) or {}
        list.def = def
        self.points[model] = list
    end
    return list
end

local function world(p, x, y)
    local wx, wy = G.to_world({ x = p.x, y = p.y, z = p.z, heading = p.h }, x, y, 0, 0)
    return wx, wy
end

-- Every place where somebody could be in a home, the best for what he does first.
-- { kind = "sit" | "lie" | "stand", key, x, y (his body), z (the floor), h, seat (its height), ways, exits = { { x, y } } }
function P:_spots(home, act, me)
    local out, rank, tvs = {}, RANK[act], {}
    local function put(class, s, extra)
        local r = rank[class]
        if not r then return end
        s.cost = r + (extra or 0) + #out * 0.0001
        s.key = string.format("%s/%.1f/%.1f/%.1f", home.id, s.x, s.y, s.z)
        if (self.no_spot[s.key] or 0) > self.clock then return end
        if home.inside and not home.inside(s.x, s.y, s.z + P.STAND) then return end
        if me and flat(me.x, me.y, s.x, s.y) < 1.3 then return end
        for _, a in ipairs(home.avoid or {}) do if flat(a[1] or a.x, a[2] or a.y, s.x, s.y) < 1.2 then return end end
        out[#out + 1] = s
    end
    local standing = P.STANDING[act] or P.STANDING.stand
    local function stand(class, x, y, z, h) put(class, { kind = "stand", x = x, y = y, z = z, h = h, names = standing, exits = { { x, y } } }) end
    for _, p in ipairs(home.pieces or {}) do if thing(self, p.model) == "tv" then tvs[#tvs + 1] = p end end
    for _, p in ipairs(home.pieces or {}) do
        local pts, kind = self:_points(p.model), thing(self, p.model)
        for i, pt in ipairs(pts) do
            if #out >= P.MOST then break end
            if pt.kind == "sit" or pt.kind == "lie" then
                local x, y = world(p, pt.x, pt.y)
                local s = { kind = pt.kind, x = x, y = y, z = p.z, h = G.norm(p.h + pt.h), seat = pt.z, exits = {}, names = {} }
                if Living.LOOSE[pt.class] and p.uid then s.chair = p end
                for n, e in ipairs(pt.exits) do
                    local ex, ey = world(p, e[1], e[2])
                    s.exits[n] = { ex, ey }
                end
                local extra = P.SITTING[act] and (P.SITTING[act][pt.class .. "/" .. pt.slot] or P.SITTING[act][pt.class])
                if extra then s.names[1] = extra end
                for _, w in ipairs(Living.ways(pt) or {}) do s.names[#s.names + 1] = w.scenario end
                local far = 0
                if act == "tv" and #tvs > 0 then
                    far = 0.9
                    for _, tv in ipairs(tvs) do
                        if abs(G.delta(toward(x, y, tv.x, tv.y), s.h)) < 1 then far = min(far, flat(x, y, tv.x, tv.y) / 10) end
                    end
                end
                put(pt.class, s, far)
                if s.exits[1] and i <= 2 and #out < 20 then stand("stand", s.exits[1][1], s.exits[1][2], p.z, s.h) end
            end
        end
        if kind == "kitchen" and pts.def then
            local lo, hi = pts.def.bb_min, pts.def.bb_max
            local x, y = world(p, (lo[1] + hi[1]) / 2, lo[2] - 0.5)
            stand("kitchen", x, y, p.z, G.norm(p.h))
        end
    end
    local f = home.frame
    if f and home.w and home.d then
        for _, k in ipairs({ { 0.25, 0.6 }, { -0.25, 0.6 }, { 0, 0.5 }, { 0.3, 0.35 }, { -0.3, 0.35 }, { 0, 0.75 } }) do
            local x, y = G.to_world(f, k[1] * home.w, k[2] * home.d, 0, 0)
            stand("stand", x, y, f.z, G.norm((f.heading or 0) + pi))
        end
    elseif #out == 0 and me and home.inside and home.inside(me.x, me.y, me.z) then
        for i = 0, 7 do
            local a = me.h + pi + i * pi / 4
            local x, y = me.x - 2.2 * math.sin(a), me.y + 2.2 * math.cos(a)
            stand("stand", x, y, me.z - P.STAND, toward(x, y, me.x, me.y))
        end
    end
    table.sort(out, function(a, b) return a.cost < b.cost end)
    return out
end

-- Is somebody who never came still watched for there? The next one would be taken for him.
function P:_near_lost(s)
    for _, r in ipairs(self.recs) do
        if r.lost and r.phase == "asked" and flat(r.x, r.y, s.x, s.y) < P.APART then return true end
    end
    return false
end

-- The first place of the list that can really be used: { spot, x, y, z } (z: the floor), or nil. A few at a time.
-- other: somebody who is there already, { x, y }.
function P:_place(list, from, other)
    for i = from, min(#list, from + P.SPOTS - 1) do
        local s = list[i]
        if (not other or flat(other.x, other.y, s.x, s.y) > 0.6) and not self:_near_lost(s) then
            for k = 1, min(3, #s.exits) do
                local e = s.exits[k]
                local z = (not other or flat(other.x, other.y, e[1], e[2]) > 0.6) and self:_free(e[1], e[2], s.z, s.x, s.y)
                if z then return { spot = s, x = e[1], y = e[2], z = z } end
            end
        end
    end
    return nil
end

-- Presence ------------------------------------------------------------------------------------------------------------
function P:_drop(why)
    local here = self.here
    self.here, self.talk = nil, nil
    if not here then return end
    for _, m in ipairs(here.cast) do
        self:_unwant(m.rec)
        self:_stood(m, true)
    end
    pcall(self._hint, self, nil)
    self.log("VCL|PEOPLE|AWAY|" .. here.id .. "|" .. tostring(why))
end

-- The home the player is in, or whose door he is at. Its room must stand.
function P:_home(me)
    local best, cost
    for _, e in ipairs(self.o.near() or {}) do
        local id = type(e) == "table" and e.id or e
        local h = type(e) == "table" and e.inside and e or self.o.home(id)
        if h and h.ready ~= false then
            h.id = h.id or id
            local c
            if h.inside and h.inside(me.x, me.y, me.z) then c = 0
            elseif h.door and abs(h.door.z - me.z) < 3 then
                local d = flat(h.door.x, h.door.y, me.x, me.y)
                if d <= (self.here and self.here.id == id and P.LEAVE or P.DOOR) then c = 1 + d end
            end
            if c and (not cost or c < cost) then best, cost = h, c end
        end
    end
    return best, cost == 0
end
function P:_indoors(me)
    for _, e in ipairs(self.o.near() or {}) do
        local h = type(e) == "table" and e.inside and e or self.o.home(type(e) == "table" and e.id or e)
        if h and h.inside and h.inside(me.x, me.y, me.z) then return true end
    end
    return false
end

local function mood(self, id, row)
    local r = row.relation or row
    if self.tenants.conflict and self.tenants:conflict(id) then return "tense" end
    local anger, trust = tonumber(r.anger) or 0, tonumber(r.trust) or 50
    if anger >= 60 then return "tense" end
    if anger >= 35 or trust < 30 then return "cold" end
    local w = self.tenants.wish and self.tenants:wish(id)
    if type(w) == "table" and w.state ~= "agreed" and w.state ~= "working" then return "wish" end
    return trust >= 65 and "warm" or "polite"
end

function P:_presence(me)
    if not self.rules:on("people") then return self:_drop("off") end
    if self.clock < self.quiet then return self:_drop("quiet") end
    local home, inside = self:_home(me)
    local here = self.here
    if here and not home and self.o.busy and self.o.busy() then         -- between the door and the room: neither here nor there
        here.passing = here.passing or self.clock
        if self.clock - here.passing < P.PASSAGE then return end
    end
    if here and (not home or home.id ~= here.id) then return self:_drop("far") end
    if here then here.passing = nil end
    if not home then return end
    local id = home.id
    local row = self.tenants:get(id)
    if not row then return self:_drop("no tenant") end
    local p = person_of(row)
    local who = key_of(id, p)
    if here then
        if here.who ~= who then return self:_drop("another tenant") end
        return self:_live(here, me, home, inside, row)
    end
    if (self.away[id] or 0) > self.clock or self:_still(who) then return end
    self:_move_in(home, id, p, who, row, me)
end

function P:_move_in(home, id, p, who, row, me)
    local model = self:_model(P.looks(p.sex, p.age, p.look))
    if not model then
        self.quiet = self.clock + P.GIVE_UP[2]
        return
    end
    local feel = mood(self, id, row)
    local act = P.activity(self.port.hour(), p.look)
    if feel == "tense" then act = "angry" end
    local list = self:_spots(home, act, me)
    local from = self.from_id == id and self.from or 1
    if from > #list then from = 1 end
    local at = self:_place(list, from)
    self.from_id, self.from = id, at and 1 or from + P.SPOTS
    if not at then
        if self.from > #list then self:_say_once("place/" .. id, "WAITS|" .. id .. "|no free place|of " .. #list) end
        return
    end
    local cast = { { person = p, act = act, at = at, spot = at.spot, n = 0, lead = true,
        rec = self:_ask("ped", model, at.x, at.y, at.z + P.STAND, at.spot.h, who, true) } }
    self.here = { id = id, who = who, cast = cast, more = (tonumber(p.household) or 1) >= 2 and self.random() < P.SECOND }
    self.log(string.format("VCL|PEOPLE|HOME|%s|%s|%s|%s|%d", id, act, at.spot.kind, model, #cast))
end

-- One more of the household, once the tenant is settled: another place, another face.
function P:_company(here, me, home)
    here.more = false
    local m = here.cast[1]
    local p = m.person
    local other = { sex = p.sex == "f" and "m" or "f", age = p.age, look = (tonumber(p.look) or 0) * 7 + 3 }
    local model = self:_model(P.looks(other.sex, other.age, other.look))
    local act = m.act == "sleep" and "sleep" or "phone"
    if self:_still(here.who .. "/2") then return end
    local at = model and self:_place(self:_spots(home, act, me), 1, m)
    if not at then return end
    here.cast[2] = { person = other, act = act, at = at, spot = at.spot, n = 0,
        rec = self:_ask("ped", model, at.x, at.y, at.z + P.STAND, at.spot.h, here.who .. "/2", true) }
end

-- The next pose of somebody; without any left he just stands.
-- A chair stops whoever would sit on it, and stands too near its table: seen in game with the player (vcl_living). So it is
-- drawn back without collision while he sits, and put back once he has left. True while he has to wait for it.
function P:_chair(m)
    local s, prop = m.spot, self.o.prop or Living.prop
    if not s.chair or m.name_plain or not prop then return false end
    if not m.keep then
        local p = s.chair
        m.keep = Living.keeper(function() if m.gone then return nil end return m.x, m.y, m.z end, function(...) return self.port.ray(...) end,
            self.o.def or function() end, self.log)
        m.keep.clock, m.keep.id = self.clock, self.here and self.here.id
        m.job = { piece = { id = m.keep.id, uid = p.uid, model = p.model, x = p.x, y = p.y, z = p.z, h = p.h }, prop = prop,
            x = s.x, y = s.y, h = s.h, floor = s.z }
        self.chairs[#self.chairs + 1] = m
        m.keep:_draw(m.job)
        m.sx, m.sy = m.job.x, m.job.y
    end
    local c = m.job.chair
    return (c.solid or c.off ~= c.to) and self.clock - m.job.drawn < Living.SLIDE + 1
end
-- One tick of the chairs of everybody, those who left included. now: the script stops.
function P:_chairs(now)
    for i = #self.chairs, 1, -1 do
        local m = self.chairs[i]
        m.keep.clock = self.clock
        m.keep:_slide(now)
        if #m.keep.chairs == 0 then
            table.remove(self.chairs, i)
            m.keep, m.job = nil, nil
        end
    end
end
-- He does not sit there any more (gone: nor is he in the world).
function P:_stood(m, gone)
    m.gone = gone or nil
    if m.job then m.job.chair.want = "wait" end
end

function P:_pose(m)
    if self:_chair(m) then return end
    m.n = m.n + 1
    local name = m.spot.names[m.n]
    while name and self.no_pose[name] do
        m.n = m.n + 1
        name = m.spot.names[m.n]
    end
    m.asked, m.name = self.clock, name
    if not name then
        m.state, m.name_plain = "plain", true
        self:_stood(m)
        if m.spot.seat then self.no_spot[m.spot.key] = self.clock + 600 end
        self.port.still(m.rec.handle, m.rec.model)
        return
    end
    m.state = "trying"
    local s = m.spot
    if s.seat then
        self.port.pose_at(m.rec.handle, m.rec.model, name, m.sx or s.x, m.sy or s.y, s.z + s.seat, s.h)
    else
        self.port.pose(m.rec.handle, m.rec.model, name, s.h)
    end
end

function P:_posed(m, x, y, z)
    if m.state == nil then return self:_pose(m) end
    if m.turned and self.clock >= m.turned then         -- he looked at the owner: back to what he did
        m.turned = nil
        m.n = m.n - 1
        return self:_pose(m)
    end
    if m.state ~= "trying" or m.turned then return end
    local s, t = m.spot, self.clock - m.asked
    local using = self.port.posing(m.rec.handle, m.rec.model, m.name)
    if not s.seat then
        if using and t > 0.4 then m.state = "posed"
        elseif t > P.TRY then
            self.no_pose[m.name] = true
            self:_say_once("pose/" .. m.name, "POSE|refused|" .. m.name)
            self:_pose(m)
        end
        return
    end
    -- The game may say yes while he stays on his feet: only his height tells that he sits.
    if using and flat(x, y, m.sx or s.x, m.sy or s.y) < 0.6 and abs(z - s.z - s.seat) < 0.3 then
        m.state = "posed"
        self:_say_once("pose/" .. m.name, "POSE|taken|" .. m.name)
    elseif t > P.POSED or (not using and t > P.TRY) then
        if not using then self.no_pose[m.name] = true end
        self:_say_once("pose/" .. m.name, "POSE|" .. (using and "standing" or "refused") .. "|" .. m.name)
        self:_pose(m)
    end
end

-- His health now, as a share of what it was when he came. 0: dead.
function P:_health(m)
    local hp = self.port.health(m.rec.handle, m.rec.model)
    if type(hp) ~= "number" then return 1 end
    if hp <= 0 then return 0 end
    m.full = max(m.full or hp, hp)
    return hp / m.full
end

function P:_live(here, me, home, inside, row)
    self.talk = nil
    for i = #here.cast, 1, -1 do
        local m = here.cast[i]
        local r = m.rec
        if r.failed or r.dropped then
            self:_unwant(r)
            if m.lead then
                self.away[here.id] = self.clock + min(60, P.AGAIN_IN * 2 ^ max(0, self.missed - 1))
                return self:_drop("did not come")
            end
            self:_stood(m, true)
            table.remove(here.cast, i)
        elseif r.phase == "here" then
            local x, y, z, h = self.port.where(r.handle, r.model)
            if x == false then                      -- the game took him away
                self:_forget(r)
                if m.lead then
                    self.away[here.id] = self.clock + 5
                    return self:_drop("gone")
                end
                self:_stood(m, true)
                table.remove(here.cast, i)
            elseif x then
                m.x, m.y, m.z, m.h = x, y, z, h
                if z < m.at.z - 2.5 then
                    self.away[here.id] = self.clock + 60
                    return self:_drop("fell")
                end
                if not here.dead then
                    local hp = self:_health(m)
                    if hp <= 0 then
                        here.dead = self.clock
                        self.away[here.id] = self.clock + P.HURT
                        self.log("VCL|PEOPLE|DEAD|" .. here.id)
                        if self.o.on_hurt then self.o.on_hurt(here.id, true) end
                    elseif hp < 0.8 and not here.hurt then
                        here.hurt = true
                        if self.o.on_hurt then self.o.on_hurt(here.id, false) end
                    end
                end
                if not here.dead then self:_posed(m, x, y, z) end
            end
        end
    end
    local m = here.cast[1]
    if here.dead then
        if self.clock - here.dead > 20 or not inside then self:_drop("dead") end
        return self:_hint(nil)
    end
    if here.more and m.x and (m.state == "posed" or m.state == "plain") then self:_company(here, me, home) end
    if not m.x or not inside then return self:_hint(nil) end
    local d = flat(me.x, me.y, m.x, m.y)
    if (self.greeted[here.who] or -P.AGAIN) + P.AGAIN <= self.clock and m.state and d <= P.GREET and abs(me.z - m.z) < 2
        and not (self.o.busy and self.o.busy()) and self:_clear(me.x, me.y, me.z + 0.6, m.x, m.y, max(m.z, m.at.z + 0.8) + 0.3) then
        self.greeted[here.who] = self.clock
        self:_speak(first_of(m.person), m.act == "sleep" and "sleep" or mood(self, here.id, row))
        if not m.spot.seat and m.state ~= "trying" then
            self.port.face(m.rec.handle, m.rec.model)
            m.turned = m.state == "posed" and self.clock + 3 or nil
        end
        if self.o.on_visit then self.o.on_visit(here.id) end
    end
    self:_offer(here.id, first_of(m.person), me, m, P.TALK)
end

-- "E - Talk to ...", when he is within reach and the player looks at him.
function P:_offer(id, name, me, m, reach)
    self.talk = nil
    if self.o.open and m.x and not me.vehicle and flat(me.x, me.y, m.x, m.y) <= reach and abs(me.z - m.z) < 1.5
        and abs(G.delta(toward(me.x, me.y, m.x, m.y), me.h)) <= P.PRESS
        and not (self.o.busy and self.o.busy()) and not (self.o.taken and self.o.taken()) then
        self.talk, self.talk_to = id, m
    end
    self:_hint(self.talk and ("E   Talk to " .. name) or nil)
end
-- Where he is, for the prompt (vcl_prompt): x, y, z, or nil.
function P:spot()
    local m = self.talk and self.talk_to
    if not m or not m.x then return nil end
    return m.x, m.y, m.z + 0.35
end
-- E belongs to somebody of ours right now.
function P:key() return self.talk ~= nil end

-- Is a place (a seat) used by one of ours?
function P:occupied(x, y, r)
    for _, m in ipairs(self.here and self.here.cast or {}) do
        if flat(x, y, m.spot.x, m.spot.y) <= (r or 0.5) then return true end
    end
    return false
end
-- Who is at home: { { name, x, y, z, act, state } } ; the lead first.
function P:present(id)
    local out = {}
    if self.here and self.here.id == id then
        for i, m in ipairs(self.here.cast) do
            out[i] = { name = m.person.name, x = m.x, y = m.y, z = m.z, act = m.act, state = m.state or "coming" }
        end
    end
    return out
end
-- The room of this home is about to be taken away or made again: he goes first.
function P:clear(id, why) if self.here and self.here.id == id then self:_drop(why or "cleared") end end

-- Scenes --------------------------------------------------------------------------------------------------------------
function P:_report(s, outcome)
    if s.told then return end
    s.told, self.dirty = outcome, true
    self.done[s.id .. "/" .. tostring(s.uid)] = true
    self.reports[#self.reports + 1] = { id = s.id, uid = s.uid, outcome = outcome, tries = 0 }
    self.log("VCL|PEOPLE|SCENE|" .. s.id .. "|" .. s.kind .. "|" .. outcome)
end
function P:_tell()
    for i = #self.reports, 1, -1 do
        local r = self.reports[i]
        r.tries = r.tries + 1
        local ok = pcall(self.tenants.scene_done, self.tenants, r.id, r.uid, r.outcome)
        if ok or r.tries >= 20 then table.remove(self.reports, i) end
    end
end

-- Everybody of the scene away, now.
function P:_clean()
    local s = self.scene
    self.scene, self.talk = nil, nil
    if not s then return end
    for _, c in ipairs(s.cast) do self:_unwant(c.rec) end
    self:_unwant(s.car)
    self.scene_after = self.clock + P.GAP
    self.away[s.id] = max(self.away[s.id] or 0, self.clock + (s.dead and P.HURT or P.GAP))
    self.dirty = true
    pcall(self._hint, self, nil)
end
-- Something else begins (a mission, another place, death): the scene is over at once. One that nobody saw is kept for
-- another time, a few times.
function P:_cut(outcome)
    local s = self.scene
    if not s then return end
    if s.seen then
        self:_report(s, outcome)
    else
        local key = s.id .. "/" .. tostring(s.uid)
        self.shown[key] = (self.shown[key] or 0) + 1
        if outcome == "failed" or self.shown[key] >= P.TRIES then self:_report(s, "failed") end
    end
    self:_clean()
end
-- It is settled one way or the other: they walk away, and are taken away unseen.
function P:_finish(outcome, line)
    local s = self.scene
    self:_report(s, outcome)
    s.phase, s.left, self.talk = "leave", self.clock, nil
    self:_hint(nil)
    if line and not s.dead then self:_speak(s.name, line) end
end

-- The caller tells how it was settled (way: "talk", "pay", ...). Without it the scene sees by itself that it is not due
-- any more, and says "talked".
function P:settled(id, way)
    local s = self.scene
    if s and s.id == id then s.way = way == "pay" and "paid" or "talked" end
end
function P:active() return self.scene ~= nil end

-- Why a scene that is due does not begin: told once in the log for each reason.
function P:_waits(id, why)
    if self.why == why then return end
    self.why = why
    self.log("VCL|PEOPLE|SCENE|" .. tostring(id) .. "|waits|" .. why)
end

function P:_scene_look(me)
    if self.clock < self.scene_at then return end
    self.scene_at = self.clock + P.SCAN
    if not self.rules:on("hostile") or self.clock < self.scene_after then return end
    local not_now = self.clock < self.quiet and "quiet" or self.old_scene and "old scene" or not me.well and "not well" or me.vehicle and "vehicle"
        or self.o.busy and self.o.busy() and "menu" or self.o.taken and self.o.taken() and "a prompt" or nil
    for _, row in ipairs(self.tenants:list() or {}) do
        local id = row.id
        local s = id and self.tenants:scene(id)
        if s and P.CAST[s.kind] and not self.done[id .. "/" .. tostring(s.uid)] then
            if not not_now and self:_indoors(me) then not_now = "in the home" end       -- never in his own rooms
            if not_now then return self:_waits(id, not_now) end
            return self:_start(id, s, me)
        end
    end
end

-- Where the first of them may appear, unseen: { x, y, z (floor) } or nil. A few places at a time.
function P:_entrance(id, kind, me)
    local list = {}
    if kind == "follow" or kind == "ambush" then
        if not self:_clear(me.x, me.y, me.z + 0.9, me.x, me.y, me.z + 14) then return nil end       -- under a roof
        for _, r in ipairs({ 17, 22 }) do
            for _, a in ipairs({ 0, 0.5, -0.5, 0.95, -0.95 }) do
                local h = me.h + pi + a
                list[#list + 1] = { me.x - r * math.sin(h), me.y + r * math.cos(h), me.z }
            end
        end
    else
        local home = self.o.home(id)
        local door = home and home.door
        if not door then return nil end
        local d = flat(door.x, door.y, me.x, me.y)
        if d < 5 or d > 45 or abs(door.z - me.z) > 3.5 then return nil, d < 5 and "too near" or "too far" end
        for _, r in ipairs({ 2, 3.5 }) do
            for i = 0, 7 do list[#list + 1] = { door.x + r * math.sin(i * pi / 4), door.y + r * math.cos(i * pi / 4), door.z, door } end
        end
    end
    local why = ""
    for _ = 1, P.SPOTS do
        self.turn = self.turn % #list + 1
        local c = list[self.turn]
        local z = self:_floor(c[1], c[2], c[3])
        local from = c[4] or me
        if not z or abs(z - (from.z - P.STAND)) >= 2.2 then why = why .. "f"                            -- no floor
        elseif not self:_free(c[1], c[2], z, from.x, from.y) then why = why .. "w"                      -- a wall, no room
        elseif not self:_hidden(me, c[1], c[2], z + P.STAND) then why = why .. "s"                      -- he would be seen
        else return { x = c[1], y = c[2], z = z } end
    end
    return nil, "no spot " .. why
end

function P:_start(id, due, me)
    local row = self.tenants:get(id)
    if not row then return end
    local p = person_of(row)
    local who = key_of(id, p)
    local at, waits = self:_entrance(id, due.kind, me)
    if not at then return self:_waits(id, due.kind .. ", " .. (waits or "under a roof")) end
    self.why = nil
    if self.here and self.here.who == who then self:_drop("scene") end
    if self:_still(who) then return end                     -- never twice: he leaves his home first
    local model = self:_model(P.looks(p.sex, p.age, p.look))
    if not model then
        self.quiet = self.clock + P.GIVE_UP[2]
        return
    end
    local n = P.CAST[due.kind]
    if n >= 2 and self.random() < 0.4 then n = n + 1 end
    local places = { at }
    for _, o in ipairs({ { 1.4, 0 }, { -1.4, 0 }, { 0, 1.4 }, { 0, -1.4 } }) do
        if #places >= n then break end
        local x, y = at.x + o[1], at.y + o[2]
        local z = self:_free(x, y, at.z, at.x, at.y)
        if z then places[#places + 1] = { x = x, y = y, z = z } end
    end
    if #places < P.CAST[due.kind] then return end
    local s = { id = id, uid = due.uid, kind = due.kind, name = first_of(p), phase = "ask", t0 = self.clock, cast = {}, words = 0,
        word_at = 0, crumbs = {}, held = 0 }
    self.scene = s                                          -- before anybody is asked for: an error finds them
    for i, q in ipairs(places) do
        local h = toward(q.x, q.y, me.x, me.y)
        if i > 1 then
            local pick = floor(self.random() * 9973)
            local list = P.looks("m", 25 + pick % 30, pick)
            if self.random() < 0.5 then table.insert(list, 1, P.TOUGH[pick % #P.TOUGH + 1]) end
            model = self:_model(list)
        end
        if model then
            -- One weapon at most, and only at the very end of the ladder: a friend's, never the tenant's.
            s.cast[#s.cast + 1] = { lead = i == 1, armed = due.kind == "ambush" and i == 2,
                rec = self:_ask("ped", model, q.x, q.y, q.z + P.STAND, h, i == 1 and who or who .. "/friend" .. i, nil) }
        end
    end
    self.log(string.format("VCL|PEOPLE|SCENE|%s|%s|begins|%d", id, due.kind, #s.cast))
end

-- An order is given once, and again only when it changes or has been going on for long.
function P:_order(c, name, ...)
    if c.order == name and self.clock < c.renew then return end
    c.order, c.renew = name, self.clock + 6
    self.port[name](c.rec.handle, c.rec.model, ...)
end

function P:_talks(me, d, near, kind)
    local s, list = self.scene, P.LINES[kind or self.scene.kind]
    if s.words < #list and d <= near and self.clock >= s.word_at then
        s.words = s.words + 1
        s.warned = s.warned or self.clock
        s.word_at = self.clock + (s.words == 1 and #list == 2 and 4 or P.WORDS)
        self:_line(s.name, kind or s.kind, s.words)
        return true
    end
    return false
end

-- The way the player drove: a car that follows is put on it, and drives along it.
function P:_mark(me)
    local list = self.scene.crumbs
    local last = list[#list]
    if not me.vehicle then return end                       -- only where a car can go
    if last and not self.scene.car and flat(last.x, last.y, me.x, me.y) > 40 then
        list, last = {}, nil
        self.scene.crumbs = list
    end
    if not last or flat(last.x, last.y, me.x, me.y) >= P.CRUMB then
        list[#list + 1] = { x = me.x, y = me.y, z = me.z }
        if #list > 80 then
            table.remove(list, 1)
            if self.scene.at then self.scene.at = max(1, self.scene.at - 1) end
        end
    end
end
function P:_wheels(c, me)
    local s, car, port = self.scene, self.scene.car, self.port
    if not car then
        if not me.vehicle or s.no_car then return false end
        for k = #s.crumbs - 1, 1, -1 do
            local q, n = s.crumbs[k], s.crumbs[k + 1]
            if flat(q.x, q.y, me.x, me.y) >= P.CAR_AT then
                if not self:_hidden(me, q.x, q.y, q.z) then return false end
                local model
                for _, name in ipairs(P.CARS) do
                    if self.known[name] == nil then self.known[name] = port.model(name, "car") == true end
                    if self.known[name] and not model then model = name end
                end
                if not model then s.no_car = true return false end
                s.car, s.at = self:_ask("car", model, q.x, q.y, q.z, toward(q.x, q.y, n.x, n.y), nil, nil), k + 1
                return false
            end
        end
        return false
    end
    if car.failed or car.dropped then
        self:_unwant(car)
        s.car, s.no_car, c.rec.car, c.inside = nil, true, nil, nil
        return false
    end
    if car.phase ~= "here" then return false end
    local x, y = port.where(car.handle, car.model)
    if x == false then
        self:_forget(car)
        s.car, s.no_car, c.rec.car, c.inside = nil, true, nil, nil
        return false
    end
    if not x then return c.inside == true end
    local gap = flat(x, y, me.x, me.y)
    if not c.inside then
        if not me.vehicle or gap < 12 or (c.sat and flat(x, y, c.x, c.y) > 30) or port.aboard(car.handle) then return false end
        c.rec.car = car
        port.seat(c.rec.handle, c.rec.model, car.handle, car.model)
        c.inside, c.sat, c.order = true, true, nil
        return true
    end
    if not me.vehicle and gap < 30 then
        port.out(c.rec.handle, c.rec.model)
        c.inside, c.rec.car, c.order = nil, nil, nil
        return false
    end
    if self.clock < (s.steer or 0) then return true end
    s.steer = self.clock + 0.5
    while s.crumbs[s.at] and s.at < #s.crumbs and flat(x, y, s.crumbs[s.at].x, s.crumbs[s.at].y) < 9 do s.at = s.at + 1 end
    local q = s.crumbs[s.at]
    if gap < 14 or not q or flat(x, y, q.x, q.y) > 60 then
        port.brake(c.rec.handle, c.rec.model, car.handle, car.model)
    else
        port.drive(c.rec.handle, c.rec.model, car.handle, car.model, q.x, q.y, q.z, max(4, min(26, (self.speed or 0) + (gap - 18) * 0.3)))
    end
    return true
end

function P:_scene_step(me)
    local s, port = self.scene, self.port
    if self.clock - s.t0 > P.HARD then
        self:_report(s, "gone")
        return self:_clean()
    end
    if s.phase ~= "leave" and not self.rules:on("hostile") then return self:_cut("gone") end
    if me.dead then
        if s.phase == "leave" then return self:_clean() end
        return self:_cut("lost")
    end
    if s.phase == "ask" then
        local all = true
        for i = #s.cast, 1, -1 do
            local c = s.cast[i]
            if c.rec.failed or c.rec.dropped then
                self:_unwant(c.rec)
                if c.lead then return self:_cut("not yet") end
                table.remove(s.cast, i)
            elseif c.rec.phase ~= "here" then
                all = false
            end
        end
        if #s.cast < P.CAST[s.kind] then return self:_cut("not yet") end
        if not all then return end
        for _, c in ipairs(s.cast) do
            port.hostile(c.rec.handle, c.rec.model, c.armed)
        end
        s.phase, s.seen, self.dirty = "come", self.clock, true
        return
    end
    -- Where everybody is, and how he does.
    local lead, nearest, up = nil, nil, 0
    for _, c in ipairs(s.cast) do
        if not c.gone then
            local x, y, z, h = port.where(c.rec.handle, c.rec.model)
            if x == false then
                c.gone, c.out = true, true
                self:_forget(c.rec)
            elseif x then
                c.x, c.y, c.z, c.h = x, y, z, h
                c.d = flat(x, y, me.x, me.y)
                if c.out ~= "dead" then
                    local hp = self:_health(c)
                    if hp <= 0 then
                        c.out = "dead"
                        s.dead = s.dead or c.lead
                    elseif hp < P.BEATEN and not c.armed and not c.out then
                        c.out = "beaten"
                    end
                end
                nearest = min(nearest or c.d, c.d)
            end
            if not c.out then up = up + 1 end
        end
        if c.lead then lead = c end
    end
    if s.phase == "leave" then return self:_leaving(me) end
    if lead.gone then return self:_finish("gone") end
    if not lead.x then return end
    self:_mark(me)
    if nearest and nearest > (lead.inside and P.RUN_CAR or P.RUN) then
        self:_report(s, "fled")
        return self:_clean()
    end
    -- Settled in the app, by talking to him or not.
    if self.clock >= (s.ask_at or 0) then
        s.ask_at = self.clock + 1
        -- A talk that was heard, a payment, a promise: no scene is due any more, though the conflict may go on.
        local due = self.tenants:scene(s.id)
        if s.way or not due or due.uid ~= s.uid then
            return self:_finish(s.way or "talked", self.tenants:get(s.id) and "settled" or "leave")
        end
        if self:_indoors(me) then                   -- he went in and shut the door
            self:_report(s, "gone")
            return self:_clean()
        end
    end
    if lead.out or up == 0 then
        return self:_finish("won", lead.out == "beaten" and "beaten" or nil)
    end
    self:_offer(s.id, s.name, me, lead, 3)
    if self.o.busy and self.o.busy() then           -- the page is open: nobody strikes a man who reads
        for _, c in ipairs(s.cast) do if not c.out and not c.inside then self:_order(c, "still") end end
        s.held, s.word_at = s.held + P.STEP, s.word_at + P.STEP
        return
    end
    for _, c in ipairs(s.cast) do if c.order == "still" then c.order = nil end end
    local t = self.clock - s.seen - s.held
    if t > P.LONG then return self:_finish("gone", s.warned and "leave" or nil) end
    local kind = s.kind
    if kind == "wait" or kind == "insult" then
        if kind == "insult" and lead.d <= 18 and lead.d > 2.6 then
            self:_order(lead, "go", 2, false)
        elseif lead.d <= 14 and abs(G.delta(toward(lead.x, lead.y, me.x, me.y), lead.h or 0)) > 0.5 then
            if self.clock >= (lead.faced or 0) then
                lead.faced, lead.order = self.clock + 3, nil
                port.face(lead.rec.handle, lead.rec.model)
            end
        elseif not lead.order and self.clock >= (lead.faced or 0) then
            lead.order, lead.renew = "posed", math.huge
            port.pose(lead.rec.handle, lead.rec.model, "stand_armscrossed", lead.h or 0)
        end
        self:_talks(me, lead.d, 9)
        if s.words >= #P.LINES[kind] and self.clock > s.word_at + 8 then return self:_finish("gone", "leave") end
        return
    end
    if kind == "follow" then
        if not self:_wheels(lead, me) then self:_order(lead, "go", 6, lead.d > 16) end
        self:_talks(me, lead.d, 14)
        return
    end
    -- A fight: the word first, then time to talk or to run, then the blows.
    if s.phase == "come" then
        self:_talks(me, lead.d, 11)
        if s.warned and self.clock - s.warned - s.held >= P.GRACE then
            s.phase = "blows"
            self.log("VCL|PEOPLE|SCENE|" .. s.id .. "|" .. kind .. "|blows")
        end
    end
    for i, c in ipairs(s.cast) do
        if c.out == "beaten" then
            self:_order(c, "leave", true)
        elseif not c.out then
            if s.phase == "come" or me.vehicle then
                self:_order(c, "go", 2 + i * 0.6, c.d > 14)
            else
                self:_order(c, "fight")
            end
        end
    end
end

function P:_leaving(me)
    local s, left = self.scene, 0
    local late = self.clock - s.left > P.AFTER
    for _, c in ipairs(s.cast) do
        if not c.gone and not c.rec.unwanted then
            if late or not c.d or c.d > P.GONE or (c.d > 15 and self:_hidden(me, c.x, c.y, c.z)) then
                self:_unwant(c.rec)
            else
                left = left + 1
                if c.inside then
                    c.inside, c.rec.car, c.order = nil, nil, nil
                    self.port.out(c.rec.handle, c.rec.model)
                elseif c.out ~= "dead" then
                    self:_order(c, "leave", s.told == "won" or c.out == "beaten")
                end
            end
        end
    end
    if left == 0 then self:_clean() end
end

-- One tick --------------------------------------------------------------------------------------------------------------
function P:_all(outcome)
    self:_cut(outcome)
    self:_drop(outcome)
end

function P:_run()
    if self.talk and self.port.pressed() and not (self.o.busy and self.o.busy()) then
        local id = self.talk
        self.talk = nil
        self:_hint(nil)
        self.o.open(id)
    end
    if self.clock < self.next_at then return end
    if self.o.gen then
        local g = self.o.gen()
        if self.gen ~= nil and g ~= self.gen then self:reset("another save") end
        self.gen = g
    end
    local span = self.clock - (self.looked or self.clock)
    self.looked = self.clock
    self.next_at = self.clock + (self.scene and P.STEP or self.here and P.LIVE or P.LOOK)
    if self.old then
        self:_recall()
        if self.old then return end
    end
    if self.old_scene then
        local w, due = self.old_scene, self.tenants:scene(self.old_scene.id)
        if due or self.clock > (self.old_until or 0) then
            self.old_scene = nil
            if due and due.uid == w.uid then self:_report({ id = w.id, uid = w.uid, kind = tostring(due.kind) }, "gone") end
        end
    end
    local me = self.port.player()
    if not me then
        self.last = nil
        return self:_all("gone")
    end
    local last = self.last
    self.last = me
    if last then
        local d = sqrt((me.x - last.x) ^ 2 + (me.y - last.y) ^ 2 + (me.z - last.z) ^ 2)
        -- Taken elsewhere at once. The passage of a home does that too (its room may be far under its door): whether the
        -- tenant stays is told by where the player is now, not by how he came.
        if d > P.JUMP then self:_cut("gone") elseif span > 0 then self.speed = d / span end
    end
    local why, unsure = self.port.blocked()
    if unsure then                  -- whether a mission runs cannot be told: no scene, but he may be at home
        if self.scene then return self:_all("gone") end
    elseif why then
        if self.scene or self.here then self.log("VCL|PEOPLE|STOP|" .. tostring(why)) end
        return self:_all("gone")
    end
    if self.scene then return self:_scene_step(me) end
    if not unsure then self:_scene_look(me) end
    if self.scene then
        self.next_at = self.clock + P.STEP
        return
    end
    if me.dead then return self:_drop("dead") end
    self:_presence(me)
end

-- To be called on every tick. Never raises; true when all went well.
function P:tick(dt)
    self.clock = self.clock + (type(dt) == "number" and dt > 0 and dt or 0)
    local ok, err = true, nil
    if self.clock >= (self.rest or 0) then
        ok, err = pcall(self._run, self)
        if not ok then
            self.errors = self.errors + 1
            self.rest = self.clock + (P.PAUSES[self.errors] or P.PAUSES[#P.PAUSES])
            if self.errors <= 5 then pcall(self.log, "VCL|PEOPLE|ERROR|" .. tostring(err)) end
            pcall(self._cut, self, "failed")
            pcall(self._clean, self)
            pcall(self._drop, self, "error")
            self.here, self.scene, self.talk = nil, nil, nil
            for _, r in ipairs(self.recs) do self:_unwant(r) end        -- whoever was asked for and not told of yet
        end
    end
    pcall(self._work, self)
    if #self.chairs > 0 then pcall(self._chairs, self) end
    if #self.reports > 0 and self.clock >= (self.tell_at or 0) then
        self.tell_at = self.clock + 1
        pcall(self._tell, self)
    end
    if self.dirty and self.clock >= (self.keep_at or 0) then self:_save() end
    return ok
end

-- Another save: everybody away, nothing told to the tenants of the new one.
function P:reset(why)
    self.scene_after = 0
    if self.scene then self.scene.told = self.scene.told or "reset" end
    self:_clean()
    self:_drop(why or "reset")
    self.reports, self.done, self.shown, self.away, self.greeted, self.old_scene = {}, {}, {}, {}, {}, nil
end

-- The script stops: everybody away now; who the game did not let go is written down for the next start.
function P:unload()
    pcall(self._cut, self, "gone")
    pcall(self._clean, self)
    pcall(self._drop, self, "unload")
    self.scene, self.here, self.talk = nil, nil, nil
    pcall(self._tell, self)
    for _ = 1, 3 do if #self.chairs > 0 then pcall(self._chairs, self, true) end end
    for _, r in ipairs(self.recs) do r.unwanted = true end
    for _ = 1, 3 do
        for i = #self.recs, 1, -1 do
            local r = self.recs[i]
            -- Taken away already in this very tick: never twice, the game still names him until its next frame.
            if r.off ~= self.clock then pcall(self._one, self, r) end
        end
        for i = #self.owed, 1, -1 do if pcall(self.port.release, self.owed[i].model) then table.remove(self.owed, i) end end
    end
    for _, r in ipairs(self.recs) do pcall(self._release, self, r) end
    pcall(self._hint, self, nil)
    self:_save()
    return #self.recs == 0
end

return P
