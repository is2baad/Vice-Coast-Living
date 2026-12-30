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

local abs, sqrt, max = math.abs, math.sqrt, math.max
local function flat(ax, ay, bx, by) return sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end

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

-- Is anybody of this name still in the world, or on his way out? One who never came does not count (see P:_place).
function P:_still(who)
    for _, r in ipairs(self.recs) do if r.who == who and not (r.lost and r.phase == "asked") then return true end end
    return false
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

-- Seldom asked for: in vcl_people_more, loaded when they are asked for.
-- (what the functions below share with this module)
P._own = { flat = flat, person_of = person_of, key_of = key_of }
require("vcl_memory").parts(P, "vcl_people_more", { "looks", "activity", "_say_once", "_hint", "_speak", "_line", "_floor", "_free", "_clear",
    "_hidden", "_points", "_spots", "_near_lost", "_place", "_indoors", "_move_in", "_company", "_chair", "_chairs", "_stood", "_pose", "_posed",
    "_health", "_live", "_offer", "spot", "clear", "_report", "_tell", "_waits", "_entrance", "_start", "_order", "_talks", "_mark", "_wheels",
    "_scene_step" })

return P
