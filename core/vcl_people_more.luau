-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_people that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local G = require("vcl_geometry")
local Living = require("vcl_living")
local P = require("vcl_people")
local abs, floor, max, min, pi = math.abs, math.floor, math.max, math.min, math.pi
local own = require("vcl_people")._own
local flat, person_of, key_of = own.flat, own.person_of, own.key_of
local Page = {}

local function toward(ax, ay, bx, by) return math.atan2(-(bx - ax), by - ay) end    -- the heading from a to b
-- The models for a person, the best first; the same person always gets the same list in the same order.
function Page.looks(sex, age, look)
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
-- Where he would rather be: the lowest first.
local RANK = {
    sleep = { bed = 1, sofa = 3, armchair = 4, chair = 6, stand = 8 },
    tv = { sofa = 1, armchair = 2, chair = 4, office = 5, bed = 6, bench = 6, stand = 7, kitchen = 8 },
    phone = { armchair = 1, sofa = 2, chair = 3, office = 3, bench = 4, stand = 5, kitchen = 6, bed = 7 },
    kitchen = { kitchen = 1, stand = 2, barstool = 3, chair = 3, stool = 4, sofa = 5, armchair = 5, office = 6, bed = 8 },
    angry = { stand = 1, kitchen = 2, chair = 4, armchair = 5, sofa = 5, bed = 9 },
}
function Page.activity(hour, look)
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
function Page._say_once(self, key, line)
    if self.said[key] then return end
    self.said[key] = true
    pcall(self.log, "VCL|PEOPLE|" .. line)
end
function Page._hint(self, text)
    if self.hinted == text then return end
    self.hinted = text
    if self.o.hint then self.o.hint(text) end
end
function Page._speak(self, who, kind)
    local list = P.LINES[kind]
    local line = list[min(#list, floor(self.random() * #list) + 1)]
    if self.o.say then self.o.say(who .. ": " .. line) end
end
function Page._line(self, who, kind, n) if self.o.say then self.o.say(who .. ": " .. P.LINES[kind][n]) end end
local function first_of(p) return tostring(p.first or p.name or "Tenant") end
-- Places --------------------------------------------------------------------------------------------------------------
function Page._floor(self, x, y, z)
    local _, _, f = self.port.ray(x, y, z + 0.5, x, y, z - 2.2)
    return f
end
-- Room for a body there, and nothing between (sx, sy) and it: vcl_living's own test.
function Page._free(self, x, y, base, sx, sy) return Living._free(self, x, y, base, sx, sy) end
function Page._clear(self, ax, ay, az, bx, by, bz) return self.port.ray(ax, ay, az, bx, by, bz) == nil end
-- Can the player see somebody appear there? Behind him, behind a wall, or far.
function Page._hidden(self, me, x, y, z)
    local d = flat(me.x, me.y, x, y)
    if d >= 25 then return true end
    if d < 6 then return false end
    if abs(G.delta(toward(me.x, me.y, x, y), me.h)) > 1.9 then return true end
    return not self:_clear(me.x, me.y, me.z + 0.6, x, y, z + 0.6)
end
function Page._points(self, model)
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
function Page._spots(self, home, act, me)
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
function Page._near_lost(self, s)
    for _, r in ipairs(self.recs) do
        if r.lost and r.phase == "asked" and flat(r.x, r.y, s.x, s.y) < P.APART then return true end
    end
    return false
end
-- The first place of the list that can really be used: { spot, x, y, z } (z: the floor), or nil. A few at a time.
-- other: somebody who is there already, { x, y }.
function Page._place(self, list, from, other)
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
function Page._indoors(self, me)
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
function Page._move_in(self, home, id, p, who, row, me)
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
function Page._company(self, here, me, home)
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
function Page._chair(self, m)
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
function Page._chairs(self, now)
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
function Page._stood(self, m, gone)
    m.gone = gone or nil
    if m.job then m.job.chair.want = "wait" end
end
function Page._pose(self, m)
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
function Page._posed(self, m, x, y, z)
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
function Page._health(self, m)
    local hp = self.port.health(m.rec.handle, m.rec.model)
    if type(hp) ~= "number" then return 1 end
    if hp <= 0 then return 0 end
    m.full = max(m.full or hp, hp)
    return hp / m.full
end
function Page._live(self, here, me, home, inside, row)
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
function Page._offer(self, id, name, me, m, reach)
    self.talk = nil
    if self.o.open and m.x and not me.vehicle and flat(me.x, me.y, m.x, m.y) <= reach and abs(me.z - m.z) < 1.5
        and abs(G.delta(toward(me.x, me.y, m.x, m.y), me.h)) <= P.PRESS
        and not (self.o.busy and self.o.busy()) and not (self.o.taken and self.o.taken()) then
        self.talk, self.talk_to = id, m
    end
    self:_hint(self.talk and ("E   Talk to " .. name) or nil)
end
-- Where he is, for the prompt (vcl_prompt): x, y, z, or nil.
function Page.spot(self)
    local m = self.talk and self.talk_to
    if not m or not m.x then return nil end
    return m.x, m.y, m.z + 0.35
end
-- The room of this home is about to be taken away or made again: he goes first.
function Page.clear(self, id, why) if self.here and self.here.id == id then self:_drop(why or "cleared") end end
-- Scenes --------------------------------------------------------------------------------------------------------------
function Page._report(self, s, outcome)
    if s.told then return end
    s.told, self.dirty = outcome, true
    self.done[s.id .. "/" .. tostring(s.uid)] = true
    self.reports[#self.reports + 1] = { id = s.id, uid = s.uid, outcome = outcome, tries = 0 }
    self.log("VCL|PEOPLE|SCENE|" .. s.id .. "|" .. s.kind .. "|" .. outcome)
end
function Page._tell(self)
    for i = #self.reports, 1, -1 do
        local r = self.reports[i]
        r.tries = r.tries + 1
        local ok = pcall(self.tenants.scene_done, self.tenants, r.id, r.uid, r.outcome)
        if ok or r.tries >= 20 then table.remove(self.reports, i) end
    end
end
-- Why a scene that is due does not begin: told once in the log for each reason.
function Page._waits(self, id, why)
    if self.why == why then return end
    self.why = why
    self.log("VCL|PEOPLE|SCENE|" .. tostring(id) .. "|waits|" .. why)
end
-- Where the first of them may appear, unseen: { x, y, z (floor) } or nil. A few places at a time.
function Page._entrance(self, id, kind, me)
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
function Page._start(self, id, due, me)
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
function Page._order(self, c, name, ...)
    if c.order == name and self.clock < c.renew then return end
    c.order, c.renew = name, self.clock + 6
    self.port[name](c.rec.handle, c.rec.model, ...)
end
function Page._talks(self, me, d, near, kind)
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
function Page._mark(self, me)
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
function Page._wheels(self, c, me)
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
function Page._scene_step(self, me)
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

return require("vcl_memory").page("vcl_people_more", Page)
