-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL remote homes, in the game: builds the room of each remote home near the player, takes him in and out,
-- lights the room, and never leaves him in the void. Everything about the game comes through ports, so the whole
-- behaviour is tested outside the game with a simulated world.
--
-- o.travel   { where() -> x, y, z, heading ; move(x, y, z, heading) ; hold(on) ; collide(x, y, z) ; settled() }
-- o.props    { valid(model), request(model, x, y, z), find(model, x, y, z, r), place(e, x, y, z, heading),
--              freeze(e, on), exists(e), delete(e), where(e) (optional), same(model, x, y, z, r) -> { e, ... }
--              (optional: every object of that model there, find only tells the nearest), light(x, y, z, r, g, b, range, power), ray(ax..bz) }
-- o.homes()  the remote homes now: { { id, home (record of vcl_remote), name, may = true/false, why, verb }, ... }
--            may: the player may go in. why: "locked", "rented", ... when he may not (note: the line shown at
--            the door then). verb: "Enter" / "Visit". evict = true: he may not even stay (the home is let).
-- o.pressed() the passage key was pressed since the last tick
-- o.claims   (optional) whose object is whose, shared with the furniture and the partitions (vcl_claims)
-- o.late     (optional) { get(), set(list) }: pieces still on their way when the script stops, for its next start
-- o.hint(text or nil), o.curtain(0..1), o.notify(text), o.explain(id, why), o.log(line), o.emit(name, payload)
--
-- o.other(x, y, z, heading) (optional) -> what else the key would serve where he stands (an inner door, a bed, a lamp), as
--            metres plus half the angle he looks away from it ; nil: nothing ; 0: something has the key for now
-- o.entry    (optional) a vcl_entry: the way in and out through a door that opens, without the fade
-- o.seated   (optional) () -> true while another part of VCL holds him (a seat, a bed): he is not held twice
-- o.only()   (optional, vcl_parking) nil: as always ; false: no home may stand now ; an id: that one stands, whatever is near
-- o.ways(row) (optional, vcl_parking) the key at the way out was taken for another way than the street: true
-- o.lift     (optional, vcl_private_lift) the private lifts: place(id) -> where the one of this home is, or nil ; o.ways(row, true): he calls it
-- A row whose home has pieces(frame) -> list, room is built from that list (a parking, a lift: vcl_parking), by the same rules.
-- R.paint    (optional, set by vcl_paint on the runtime itself) function(id, home) -> { to, done } while the walls of a home
--            are being painted by hand (vcl_shell, opts.paint), else nil
--
-- The passage is a move of the player, never a physical continuity: hidden behind the gesture at the door (vcl_entry)
-- where it can be, else behind a short fade. Whatever goes wrong with the first, the second takes over.
-- The picture goes black only for a room that stands whole: what is missing is waited for, and made again, in the light.
-- Common subset of Luau and Lua 5.1.

local Shell = require("vcl_shell")
local Remote = require("vcl_remote")
local Finish = require("vcl_finishes")
local Lighting = require("vcl_lighting")
local Claims = require("vcl_claims")
local Architect = require("vcl_architect")
local Own = require("vcl_private_lift")

local R = {}
R.__index = R

R.PREBUILD = 35         -- metres from an entrance: the room is built ahead, so the passage does not wait for it
-- One home at a time. A finished, furnished home is 150 to 220 objects, and the game has a fixed store of them that a
-- script cannot read: with four homes built side by side it stopped twice as the player stepped back into the street
-- (seen in game on 26 Dec 2026, about 370 objects of ours; never with about 270 or fewer).
R.SWAP = 1.0           -- metres nearer another door must be before its home takes the place of the one standing
R.VIEW = 15            -- seconds after a save was loaded inside a home during which a view left elsewhere is brought back
R.VIEW_FAR = 12        -- metres between the player and the camera on screen: more is not a view of him
R.UNLOAD = 110          -- metres: farther than this (and not inside), the room is taken away
R.REACH = 1.6           -- metres from the entrance, in the street, where the key works
-- The way out, inside: at the leaf of the front door, looked at. Farther only when something keeps him from it.
R.LEAVE = 1.0           -- metres from the leaf
R.FACING = math.rad(70) -- how far aside of it he may look
R.LEAVE_FAR = 2.8       -- metres from the leaf: with furniture in the way, it is offered from here
R.STUCK = 0.6           -- seconds he stands still there before what is in the way is looked for
R.STILL = 4             -- seconds: still that long right at the door, the key is for the door, whatever else is near
R.HANDLE = 1.05         -- metres: height of what the line of the key is drawn on (R.at, a place in the world), for whoever draws it
R.AHEAD = 0.9           -- metres: the street door, before the spot where one goes in
R.OTHERS = 0.15         -- seconds between two looks at what else is near
R.FADE = 0.35           -- seconds, each way
R.PIECE_WAIT = 6        -- seconds a piece may take to appear
R.AGAIN_WAIT = 4        -- and when it was asked for a second time (the two together stay under BUILD_WAIT)
R.BUILD_WAIT = 12       -- seconds the passage waits, at the door and in the light, for a room that gets no further
R.BUILD_MOST = 45       -- seconds it waits at most, even for a large room that does get further
R.DARK = 4              -- seconds he is held in the dark, when a room must be made around him: then to its door
R.DARK_MOST = 10        -- the same when its floor is there and the rest keeps coming (a slow computer): he is not put out of it
R.COMING = 1            -- seconds since the last piece came, for that
R.STRAY = 1.5           -- metres past the reach of the door: he walked off, the passage is given up
R.SLAB_WAIT = 2.5       -- seconds a slab of the floor may take before the next try: the same again, then what replaces it
R.SLAB_SOON = 1.5       -- the same while he waits at the door
R.SLAB_NOW = 0.8        -- and while he stands there without it
R.REFUSED = 0.6         -- seconds a model may be refused by the game before it counts as missing
R.CATCH = 4             -- seconds he is held over a floor that went from under him, before he is taken to the door
R.MEND_REST = { 2, 5, 15, 30 }      -- seconds between two repairs of the same room, longer each time
R.MEND_CALM = 300       -- seconds without any: counted from the start again
R.CALM = 10             -- seconds a room that could not be made is left alone, unless he asks for it
R.LOUD = 5              -- times the same trouble is written whole ; then one time in ten
R.KEEP = false          -- make the walls and floors ours in the eyes of the game (Ports: W.keep). Off until seen in game
R.OFF = 0.5             -- metres from its spot: a slab of the floor that far holds nobody
R.LATE = 120            -- seconds a piece nobody waits for any more is watched for, to take it away when it comes
R.NEAR = 0.4            -- metres round its spot where a new piece is looked for, and a late one (two tiles can be 0.3 m apart)
R.SWEEP = 0.25          -- seconds between two looks for such pieces
R.SWEPT = 10            -- of them looked for each time
R.STRANGER = 5          -- metres from its spot: an object that far is no longer the piece we held
R.NOTED = 40            -- such pieces remembered across a stop of the script
R.GROUND_WAIT = 4       -- seconds the way back waits for the street to be solid
R.BATCH = 4             -- pieces asked for at once
R.SLOW = 1              -- seconds: a piece awaited for longer no longer keeps the others from being asked for
R.OPEN = 12             -- pieces awaited at most, those included (VISE keeps 32 requests for all its scripts)
R.REST = 0.7            -- seconds after a room is taken away before it may be built again
R.FALL = 2.5            -- metres under the floor: the player is taken back to the door
R.AWAY = 6              -- metres out of the room, any way, before the player counts as somewhere else
R.DEEP = 40             -- metres under the floor still counted as a fall (and rescued to the door)
R.FIRST = 10            -- seconds during which a player found in a home he did not enter is taken as its visitor
R.FALLING = 5           -- metres a second: on his way down
R.WIDE = 60             -- metres around a home in the open air where falling from it is still a fall from it
R.SITE_DOOR = { model = "mint_door_26a_1m1_xx_b", side = 1 }      -- the front door of a home on site
R.SILL = 0.3            -- metres past the line of its door before he counts as in, or out, of a home on site
R.SITE_SEEN = 90        -- metres from which a home on site is built: it is seen from the street
R.MENDS = 3
R.REPAINTS = 3          -- times a stretch of wall may be asked for in its new colour before it keeps the old one
R.REPAINT_WAIT = 5      -- seconds before it is asked for again
R.LIGHT = { r = 255, g = 244, b = 229, range = 11, power = 150, up = 2.4, each = 4 }

function R.new(o)
    local self = setmetatable({}, R)
    self.o = o
    self.log = o.log or function() end
    self.clock = 0
    self.shells = {}        -- id -> { sig, list, room, frame, i, pending, objs, missed, done }
    self.rest = {}          -- id -> the clock before which its room is not built again
    self.inside = nil       -- id of the home the player is in
    self.job = nil          -- the passage in progress
    self.look = R.FIRST
    self.pick = nil         -- id of the one home that stands
    self.said = {}
    self.greeted = {}       -- id -> he has come in since the script started: the badge is for the first time
    self.mended = {}        -- id -> how many times a home on site was made again for a missing piece
    self.streets = {}       -- id -> its street door, as it was found on the way in
    self.claims = o.claims or Claims.new()
    self.styles = {}        -- id -> the door that opens of its room (see _style)
    self.sigs = {}          -- id -> what its room is made of, and the text of it (see _sig)
    self.fixes = {}         -- id -> { n, at, last }: the repairs of its room (see _due)
    self.fails = {}         -- id -> passages in a row that its room failed
    self.calm = {}          -- id -> the clock before which its room is made only if he asks for it
    self.told = {}          -- text of a trouble -> how often it came
    self.late = {}          -- pieces asked for whose room is gone: { model, x, y, z, lift, asked, till, lost }
    if o.late then
        local ok, list = pcall(o.late.get)
        local gone = false
        for i, w in ipairs(ok and type(list) == "table" and list or {}) do
            if type(w) == "table" and type(w.gone) == "number" then gone, self.claims.wait = true, Claims.AFTER
            elseif i <= R.NOTED and type(w) == "table" and type(w.m) == "string" and type(w.x) == "number"
                and type(w.y) == "number" and type(w.z) == "number" then
                -- Asked for by the script before this one: never counted on (lost), only taken away if it comes.
                self.late[#self.late + 1] = { model = w.m, x = w.x, y = w.y, z = w.z, lift = tonumber(w.l) or 0,
                    asked = 0, till = R.LATE, lost = true }
                w = self.late[#self.late]
                self.claims:ask(w, self, w.model, w.x, w.y, w.z)
            end
        end
        if gone or #self.late > 0 then pcall(o.late.set, {}) end
    end
    return self
end

local function dist(ax, ay, az, bx, by, bz)
    return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2 + (az - bz) ^ 2)
end

function R:_say(key, line)
    if self.said[key] ~= line then
        self.said[key] = line
        self.log(line)
    end
end

-- The shell of a home ------------------------------------------------------------------------------------------

-- What the pieces of the room depend on. Of the light, only that there is one: another style changes the lamps alone
-- (see _rehang), so that switching the light does not make the room again. painted: the walls of this room change colour
-- where they stand (see _repaint), so one plain paint or another is the same room.
local function signature(h, style, painted)
    local text = style and (style.model .. style.side) or ""
    if h.finish then
        local walls = h.finish.walls
        if painted and (walls == nil or Shell.plain(walls)) then walls = "white" end
        text = text .. tostring(Finish.text({ walls = walls, floor = h.finish.floor, ceiling = h.finish.ceiling, windows = h.finish.windows, trim = h.finish.trim }))
            .. "|" .. (h.finish.light and "lit" or "")
    end
    return string.format("%.2f|%.2f|%.2f|%.2f|%.2f|%.4f|%s", h.x, h.y, Remote.floor(h), h.w, h.d, h.heading, text)
end

-- The door that opens of a home's room (vcl_entry): { model, side }, chosen once ; false when it has none. nil while the
-- street door is being looked for.
function R:_style(id, h)
    local E = self.o.entry
    if not E or E.off or not h.finish then return self.styles[id] or false end
    if h.place then return R.SITE_DOOR end
    if self.styles[id] == nil then
        local ok, style = pcall(E.style, E, id, h)
        if not ok then
            self:_say("style", "VCL|REMOTE|ERROR|style|" .. tostring(style))
            style = false
        end
        if style == nil then return nil end
        self.styles[id] = style
    end
    return self.styles[id]
end
-- (asked several times per tick: the text is made again only when something it is made of has changed)
local function same(k, a, b, c, d, e, f, g, i, j, l, m, n, o, p)
    return k[1] == a and k[2] == b and k[3] == c and k[4] == d and k[5] == e and k[6] == f and k[7] == g and k[8] == i
        and k[9] == j and k[10] == l and k[11] == m and k[12] == n and k[13] == o and k[14] == p
end
function R:_own(id)
    local L = self.o.lift
    if not L then return nil end
    local ok, p = pcall(L.place, L, id)
    return ok and p or nil
end
-- Its doorway in the world ; nil: this home has none.
function R:_lift_frame(id, h)
    local p = self:_own(id)
    return p and Own.frame(Remote.shell_frame(h), h.w, h.d, p) or nil
end
function R:_sig(id, h)
    local s, f, style = self.shells[id], h.finish or false, self.styles[id]
    local painted, floor, k = s ~= nil and s.painting or false, Remote.floor(h), self.sigs[id]
    local own = self:_own(id)
    if not (k and k.own == own and same(k, h.x, h.y, floor, h.w, h.d, h.heading, style, painted, f and f.walls, f and f.floor, f and f.ceiling, f and f.windows, f and f.trim, f and f.light)) then
        k = { h.x, h.y, floor, h.w, h.d, h.heading, style, painted, f and f.walls, f and f.floor, f and f.ceiling, f and f.windows, f and f.trim, f and f.light }
        k.own = own
        k.text = signature(h, style, painted) .. (own and "|" .. Own.text(own) or "")
        self.sigs[id] = k
    end
    return k.text
end

-- Walls painted by hand (vcl_paint) ----------------------------------------------------------------------------
-- What is painted is what vcl_paint says; here the walls that stand follow it, one stretch at a time: the pieces of
-- the new colour are asked for and wait unseen behind the old ones, then both change in the same tick. A piece that
-- does not come leaves the old colour, never a hole.
function R:_job_of(id, h)
    if not self.paint then return nil end
    local ok, job = pcall(self.paint, id, h)
    return ok and type(job) == "table" and job or nil
end
-- From now on the room that stands takes another plain paint without being made again. True when there is one.
function R:painting(id, h)
    local s = self.shells[id]
    if not s or s.bad then return false end
    if not s.painting and s.sig == self:_sig(id, h) then
        s.painting = true
        s.sig = self:_sig(id, h)
    end
    return s.painting == true
end
-- The stretches of a home's walls (vcl_shell), whether its room stands or not.
function R:stretches(id, h)
    local s, sig = self.shells[id], self:_sig(id, h)
    if s and s.sig == sig and type(s.room) == "table" then return s.room.stretches or {} end
    local E, style = self.o.entry, h.place and R.SITE_DOOR or self.styles[id]
    -- Its street door was not looked for yet: most have one that opens.
    if style == nil and E and not E.off and h.finish then style = R.SITE_DOOR end
    self.faces = self.faces or {}
    local kept = self.faces[id]
    sig = signature(h, style or nil)
    if not kept or kept.sig ~= sig then
        kept = { sig = sig, list = Shell.stretches(Remote.shell_frame(h), h.w, h.d,
            { finish = h.finish, entry = style or nil, outside = h.place and "travertine" or nil }) }
        self.faces[id] = kept
    end
    return kept.list
end
-- The new pieces are given up, the old ones stay.
function R:_unswap(s)
    local w = s.swap
    if not w then return end
    s.swap = nil
    for _, it in ipairs(w.pending) do self:_leave(it, true) end
    for _, ob in ipairs(w.objs) do s.old[#s.old + 1] = ob end
end
-- What has been replaced goes. Its handle may be given again by the game, to a piece of ours too.
function R:_clear(s)
    while #s.old > 0 do
        local ob = s.old[#s.old]
        self:_remove(ob)
        s.held[ob.e] = nil
        table.remove(s.old)
    end
end
function R:_repaint(id, h)
    local s = self.shells[id]
    if not s or not s.done or s.bad or not self.paint and not s.painting then return end
    s.old = s.old or {}
    self:_clear(s)          -- what the game failed to take away the last time
    local job = self:_job_of(id, h)
    if job then self:painting(id, h) end
    if not s.painting or s.sig ~= self:_sig(id, h) then return end
    local w, W = s.swap, self.o.props
    if not w then
        if self.clock < (s.paint_at or 0) then return end
        local base, to = Shell.plain(h.finish and h.finish.walls) or "white", job and Shell.plain(job.to)
        local marks = to and Shell.marks(job.done) or {}
        for _, st in ipairs(s.room.stretches) do
            local want = Shell.marked(marks, st.wall, st.run, st.of) and to or base
            if want ~= st.want then st.want, st.tries = want, 0 end
            if want ~= st.paint and st.tries < R.REPAINTS then
                st.tries = st.tries + 1
                local skin, tint = Shell.skin(want)
                if skin == Shell.skin(st.paint) and W.tint then
                    -- The same model in another colour: where it stands, at once.
                    local n = 0
                    for _, ob in ipairs(s.objs) do
                        if ob.it.stretch == st.n then
                            W.tint(ob.e, tint)
                            ob.it.tint, n = tint, n + 1
                        end
                    end
                    st.paint, st.tries = want, 0
                    self.log(string.format("VCL|REMOTE|REPAINT|%s|%d|%s|tinted=%d", id, st.n, want, n))
                    return
                end
                w = { st = st, paint = want, list = {}, all = {}, pending = {}, objs = {}, held = s.held, i = 1 }
                for _, it in ipairs(s.list) do
                    w.all[#w.all + 1] = it
                    if it.stretch == st.n then
                        local new = {}
                        for k, v in pairs(it) do new[k] = v end
                        new.model, new.tint, new.hidden, new.asked = skin, tint, true, nil
                        w.list[#w.list + 1] = new
                    end
                end
                for _, it in ipairs(w.list) do w.all[#w.all + 1] = it end
                s.swap = w
                break
            end
        end
        if not w then return end
    end
    -- What _seek is told of the room: the new pieces are of it too.
    local room = { held = s.held, list = w.all }
    local function give_up(why)
        self:_unswap(s)
        s.paint_at = self.clock + R.REPAINT_WAIT
        self.log(string.format("VCL|REMOTE|REPAINT|%s|%d|%s|%s|try=%d", id, w.st.n, w.paint, why, w.st.tries))
    end
    for k = #w.pending, 1, -1 do
        local it = w.pending[k]
        local e = self:_seek(room, it, 0.4)
        if e then
            self:_take(w, it, e)
            table.remove(w.pending, k)
        elseif self.clock - it.asked > R.PIECE_WAIT then
            return give_up("late")
        end
    end
    while w.i <= #w.list and #w.pending < R.BATCH do
        local it = w.list[w.i]
        local e = self:_seek(room, it, 0.12)
        if e then
            self:_take(w, it, e)
        elseif self:_again(it) or W.request(it.model, it.x, it.y, it.z - (it.lift or 0)) then
            it.asked = self.clock
            self.claims:ask(it, self, it.model, it.x, it.y, it.z)
            w.pending[#w.pending + 1] = it
        else
            return give_up("refused")
        end
        w.i = w.i + 1
    end
    if w.i <= #w.list or #w.pending > 0 then return end
    for _, ob in ipairs(w.objs) do if not W.exists(ob.e) then return give_up("gone") end end
    for _, ob in ipairs(w.objs) do
        if W.show and not pcall(W.show, ob.e, true) then return give_up("unseen") end
    end
    -- All of them are there and seen: the old ones go.
    local objs, list = {}, {}
    for _, ob in ipairs(s.objs) do
        if ob.it.stretch == w.st.n then s.old[#s.old + 1] = ob else objs[#objs + 1] = ob end
    end
    for _, it in ipairs(s.list) do if it.stretch ~= w.st.n then list[#list + 1] = it end end
    for _, ob in ipairs(w.objs) do
        ob.it.hidden = nil
        objs[#objs + 1], list[#list + 1] = ob, ob.it
    end
    s.objs, s.list, s.i, s.swap = objs, list, #list + 1, nil
    w.st.paint, w.st.tries, s.paint_at = w.paint, 0, self.clock + R.REST
    self.log(string.format("VCL|REMOTE|REPAINT|%s|%d|%s|pieces=%d", id, w.st.n, w.paint, #w.objs))
    self:_clear(s)
end
-- Under guard: a fault in the colour of a wall must not cost the room, nor put the player out of it.
function R:_colour(row)
    local ok, err = pcall(self._repaint, self, row.id, row.home)
    if ok then return end
    local s = self.shells[row.id]
    if s then
        pcall(self._unswap, self, s)
        s.paint_at = self.clock + R.REPAINT_WAIT
    end
    self:_say("repaint", "VCL|REMOTE|ERROR|repaint|" .. tostring(err))
end

-- An object of a room taken as ours: exactly where its piece says, turned as it says, a lamp set as it says.
function R:_take(s, it, e)
    local W = self.o.props
    self:_trade(it, e)
    W.place(e, it.x, it.y, it.z, it.heading, it.pitch, it.roll)
    W.freeze(e, true)
    if W.show then pcall(W.show, e, not it.hidden) end
    if it.tint and W.tint then W.tint(e, it.tint) end
    if it.glow and W.glow then pcall(W.glow, e, it.glow[1], it.glow[2], it.glow[3], it.glow[4]) end
    s.held[e] = true
    self.claims:take(e, self)
    self.claims:done(it)
    s.objs[#s.objs + 1] = { e = e, kind = it.kind, it = it, since = self.clock }
    if R.KEEP and W.keep and self:_needed(s, it) then W.keep(e) end
end

-- A piece we hold, taken away. We freeze our pieces on their spot: a handle that now answers from far away was given
-- by the game to an object of its own, which is not ours to delete. Returns true when something was deleted.
function R:_remove(ob)
    local W = self.o.props
    -- (the game took ours away and gave its handle to a piece another part of VCL holds)
    local holder = self.claims.held[ob.e]
    if holder ~= nil and holder ~= self then return false end
    self.claims:free(ob.e, self)
    if not W.exists(ob.e) then return false end
    local ok, x, y, z = false, nil, nil, nil
    if W.where then
        ok, x, y, z = pcall(W.where, ob.e)
        if not ok then x = nil end
        if ok and type(x) == "number" and type(y) == "number" and type(z) == "number"
            and dist(x, y, z, ob.it.x, ob.it.y, ob.it.z) > R.STRANGER then
            self:_say("stranger", "VCL|REMOTE|STRANGER|left alone|" .. ob.it.model)
            return false
        end
    end
    W.delete(ob.e)
    self.claims:leave(ob.e, ob.it.model, x or ob.it.x, y or ob.it.y, z or ob.it.z)
    return true
end

-- The lamps of a finished room, room by room: full, dimmed or off, as the switches say (o.level), and stronger by day
-- in a home with windows (o.hour: the hour of the game).
function R:_relight(id, h)
    local s, W = self.shells[id], self.o.props
    if not (s and s.done and h.finish and h.finish.light and W.glow) then return end
    local okV, want = pcall(self.o.level_version or function() return 0 end, id)
    if not okV then return end
    local sun = 0
    if h.finish.windows and self.o.hour then
        local okH, hour = pcall(self.o.hour)
        sun = okH and Lighting.daylight(hour) or 0
        -- What the blinds let in (vcl_blinds): behind lowered ones the lamps burn as at night.
        if sun > 0 and self.o.sunlight then
            local okS, share = pcall(self.o.sunlight, id)
            if okS and type(share) == "number" then sun = sun * share end
        end
    end
    -- The colour the player chose at a switch (vcl_switch), nil: the one of the look.
    local okT, r, g, b = pcall(self.o.tone or function() end, id)
    if not okT or type(b) ~= "number" then r, g, b = nil, nil, nil end
    if s.level == want and s.sun == sun and s.tone_r == r and s.tone_g == g and s.tone_b == b then return end
    local n, low, share = 0, 0, Lighting.share(h.finish)
    for _, ob in ipairs(s.objs) do
        if ob.kind == "lamp" and ob.it.spot and W.exists(ob.e) then
            local okL, level = pcall(self.o.level or function() return 1 end, id, ob.it.spot[1], ob.it.spot[2], ob.it.spot.room)
            level = okL and type(level) == "number" and level or 1
            pcall(W.glow, ob.e, ob.it.glow[1] * level * Lighting.stronger(ob.it.model, sun, ob.it.spot.area, share), r or ob.it.glow[2], g or ob.it.glow[3], b or ob.it.glow[4])
            n = n + 1
            if level < 1 then low = low + 1 end
        end
    end
    if s.level ~= want and (s.level ~= nil or low > 0) then self.log("VCL|REMOTE|LIGHT|" .. id .. "|" .. h.finish.light .. "|lamps=" .. n .. "|low=" .. low) end
    s.level, s.sun, s.tone_r, s.tone_g, s.tone_b = want, sun, r, g, b
end

-- What stands in a home that tells what its rooms are for, in its own frame: { { x, y, kind }, ... }.
function R:_things(id)
    if not self.o.things then return nil end
    local ok, list = pcall(self.o.things, id)
    return ok and type(list) == "table" and list or nil
end

-- For VCL Studio (vcl_home_full): how many more pieces this room has with this finish (nil: the one it has) than in the Studio, that knows
-- neither the hall behind the door nor the lift ; without its lamps: they follow the furniture. nil: it does not stand.
-- Costs as much as laying the room out.
function R:bare(id, finish)
    local s = self.shells[id]
    local h
    for _, row in ipairs(self.o.homes()) do if row.id == id then h = row.home end end
    if not (s and h) or h.pieces or s.bad then return nil end
    local list = Shell.plan(s.frame, h.w, h.d, { finish = finish or h.finish, walls = (self:_walls(id)), things = self:_things(id) })
    local lamps = 0
    for _, it in ipairs(list or {}) do if it.kind == "lamp" then lamps = lamps + 1 end end
    return list and #list, lamps
end
function R:pieces(id)
    local s = self.shells[id]
    if not s then return nil end
    local lamps = 0
    for _, l in ipairs({ s.list, s.lost }) do for _, it in ipairs(l) do if it.kind == "lamp" then lamps = lamps + 1 end end end
    return #s.list + #s.lost, lamps
end

-- The partitions of a home, and a value that changes with them.
function R:_walls(id)
    if not self.o.walls then return nil, 0 end
    local ok, list, version = pcall(self.o.walls, id)
    if not ok then return nil, 0 end
    return list, version or 0
end

-- The partitions changed while the owner stands there (an import, or he builds): once they have stayed the same for
-- a moment, the lamps hang where they must. The same at once when he chose another light. Those already there are
-- moved; only what is missing is asked for.
R.SETTLE = 1.5
function R:_rehang(id, h)
    local s = self.shells[id]
    if not (s and s.done and h.finish and h.finish.light) then return end
    -- (looked at every tick: the walls themselves are asked for only when their version is another one)
    if s.light == h.finish.light and self.o.walls_version then
        local ok, now = pcall(self.o.walls_version, id)
        if ok and now == s.walls then s.moving = nil return end
    end
    local walls, version = self:_walls(id)
    if s.light == h.finish.light then
        if version == s.walls then
            s.moving = nil
            return
        end
        if s.moving ~= version then
            s.moving, s.moved_at = version, self.clock
            return
        end
        if self.clock - s.moved_at < R.SETTLE then return end
    end
    s.walls, s.moving = version, nil
    local light = Finish.get("light", h.finish.light)
    if not light then return end
    local wanted = {}
    local ax = Shell.axes(s.frame)
    for _, spot in ipairs(Lighting.place(h.w, h.d, walls, light, self:_things(id))) do
        Shell.lamp(wanted, ax, spot, s.room.h)
    end
    local W, objs, list, old = self.o.props, {}, {}, {}
    for _, ob in ipairs(s.objs) do
        if ob.kind == "lamp" then old[#old + 1] = ob else
            objs[#objs + 1] = ob
            list[#list + 1] = ob.it
        end
    end
    s.objs, s.dark = objs, 0
    for _, it in ipairs(wanted) do
        local used
        for k, ob in ipairs(old) do
            if ob.it.model == it.model and W.exists(ob.e) then used = k break end
        end
        if used then
            local ob = table.remove(old, used)
            list[#list + 1] = it
            -- A lamp the game does not let us move stays ours all the same: nothing else would take it away with the room.
            if not pcall(self._take, self, s, it, ob.e) and (not s.objs[#s.objs] or s.objs[#s.objs].e ~= ob.e) then
                s.objs[#s.objs + 1] = { e = ob.e, kind = it.kind, it = it }
            end
        end
        it.hung = used ~= nil
    end
    local gone = 0
    for _, ob in ipairs(old) do
        local ok, was = pcall(self._remove, self, ob)
        if ok then
            s.held[ob.e] = nil
            if was then gone = gone + 1 end
        else
            s.old = s.old or {}                 -- tried again when the room is taken away
            s.old[#s.old + 1] = ob
        end
    end
    s.i = #list + 1
    for _, it in ipairs(wanted) do if not it.hung then list[#list + 1] = it end end
    s.list = list
    s.done = s.i > #list
    s.light, s.level = h.finish.light, nil
    self.log(string.format("VCL|REMOTE|LAMPS|%s|%s|lights=%d|new=%d|gone=%d", id, s.light, #wanted, #list - s.i + 1, gone))
end

-- The object of a piece, when it is there and not already ours: on its spot, or where the game stands a model whose
-- origin is not at its foot when it did not take our correction. Never farther: what is not on one of these two
-- spots is not known to be ours, and is left alone.
function R:_seek(s, it, r)
    local W = self.o.props
    local function free(e, z)
        return e ~= nil and not (s and s.held[e]) and self.claims.held[e] == nil
            and not self.claims:theirs(e, self, it.model, W.where, it.x, it.y, z)
    end
    -- The nearest one may be a neighbour of the same model that is already held (two panels 2 cm apart, in a room 3 m
    -- wide): then the others there are looked at.
    local function at(z)
        local e = W.find(it.model, it.x, it.y, z, r)
        if free(e, z) then return e end
        if e and W.same then
            for _, h in ipairs(W.same(it.model, it.x, it.y, z, r) or {}) do if free(h, z) then return h end end
        end
        return nil
    end
    local e = at(it.z)
    if e then return e end
    local lift = it.lift or 0
    -- A thing that hangs well above its own origin (a cabinet for a wall): the game measures to the thing, not to its origin, and
    -- does not find it from there. Looked for where it hangs, then known by its origin. Seen in game on 29 Dec 2026.
    if lift < -0.3 and W.where then
        local h = W.find(it.model, it.x, it.y, it.z - lift, r + 0.5)
        if not h then return nil end
        local ok, x, y, z = pcall(W.where, h)
        if ok and type(x) == "number" and type(y) == "number" and type(z) == "number" and dist(x, y, z, it.x, it.y, it.z) <= r and free(h, it.z) then return h end
        return nil
    end
    if lift <= 0.02 then return nil end
    e = at(it.z + lift)
    if not e or not s or not W.where then return e end
    -- The raised spot of a piece can be a hand's breadth from the true spot of another one of the same model.
    local ok, x, y, z = pcall(W.where, e)
    if not ok or type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then return e end
    local off = dist(x, y, z, it.x, it.y, it.z + lift)
    for _, p in ipairs(s.list) do
        if p ~= it and p.model == it.model and dist(x, y, z, p.x, p.y, p.z) < off - 0.01 then return nil end
    end
    return e
end

-- A piece asked for that nobody waits for any more (its room is gone, or it is too late): watched for, and taken away
-- when it comes. The same piece wanted again meanwhile takes that request back instead of asking twice.
-- (asked for twice, it may come twice: both are watched for, unless `one` of them is already there)
function R:_leave(it, lost, one)
    if it.twice and not one then self:_leave(it, true, true) end
    self.claims:done(it)
    local w = { model = it.model, x = it.x, y = it.y, z = it.z, lift = it.lift or 0,
        asked = it.asked or self.clock, till = self.clock + R.LATE, lost = lost or nil }
    self.late[#self.late + 1] = w
    self.claims:ask(w, self, w.model, w.x, w.y, w.z)            -- still ours: nobody else takes it meanwhile
end
function R:_forget(i)
    self.claims:done(self.late[i])
    table.remove(self.late, i)
end
function R:_again(it)
    for i = #self.late, 1, -1 do
        local w = self.late[i]
        if not w.lost and w.model == it.model and self.clock - w.asked < R.PIECE_WAIT
            and dist(w.x, w.y, w.z, it.x, it.y, it.z) < 0.02 then
            self:_forget(i)
            return true
        end
    end
    return false
end
-- Where an object lies, against the spot of a piece (or its raised spot, where the game may have stood it).
function R:_at(e)
    local ok, x, y, z = pcall(self.o.props.where or function() end, e)
    if not ok or type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then return nil end
    return function(w) return math.min(dist(x, y, z, w.x, w.y, w.z), dist(x, y, z, w.x, w.y, w.z + (w.lift or 0))) end
end
-- Which of the late pieces is this object? Not always the one it was found for: two tiles can be 0.3 m apart, or one above
-- the other, and the wrong one struck off the list would leave the other in the world for good. Nil: a room being made
-- waits for it.
function R:_whose(e, i)
    local off, model = self:_at(e), self.late[i].model
    if not off then return i end
    local best, far = i, off(self.late[i])
    for n, w in ipairs(self.late) do
        if w.model == model and off(w) < far - 0.001 then best, far = n, off(w) end
    end
    for _, s in pairs(self.shells) do
        for _, p in ipairs(s.pending) do if p.model == model and off(p) < far - 0.001 then return nil end end
    end
    return best
end
-- A new object is taken for `it`, though it lies nearer the spot of a late one: the two change places, and what `it` asked
-- for is watched for in its turn.
function R:_trade(it, e)
    local off = #self.late > 0 and self:_at(e)
    if not off then return end
    local best, far = nil, off(it) - 0.02
    for n, w in ipairs(self.late) do
        if w.model == it.model and off(w) < far then best, far = n, off(w) end
    end
    if not best then return end
    self:_forget(best)
    if it.asked then self:_leave(it, true, true) end
end
function R:_sweep(dt)
    self.sweep_in = (self.sweep_in or 0) - dt
    if self.sweep_in > 0 or #self.late == 0 then return end
    self.sweep_in = R.SWEEP
    -- A few at a time, one after the other.
    local at = math.min(self.sweep_at or #self.late, #self.late)
    local last = math.max(1, at - R.SWEPT + 1)
    self.sweep_at = last > 1 and last - 1 or nil
    for i = at, last, -1 do
        local w, wanted = self.late[i], false
        for _, s in pairs(self.shells) do
            for _, list in ipairs({ s.pending, s.swap and s.swap.pending or nil }) do
                for _, p in ipairs(list) do
                    if p.model == w.model and dist(p.x, p.y, p.z, w.x, w.y, w.z) < 0.5 then wanted = true end
                end
            end
        end
        local W = self.o.props
        local e = not wanted and self:_seek(nil, w, R.NEAR) or nil
        if not wanted and not e and W.same and W.find(w.model, w.x, w.y, w.z, R.NEAR) then
            -- The nearest one is held by the room made since: the late one may stand right behind it.
            for _, up in ipairs(w.lift > 0.02 and { 0, w.lift } or { 0 }) do
                for _, h in ipairs(W.same(w.model, w.x, w.y, w.z + up, R.NEAR) or {}) do
                    if not e and self.claims.held[h] == nil and not self.claims:theirs(h, self, w.model, W.where, w.x, w.y, w.z + up) then
                        e = h
                    end
                end
            end
        end
        local mine = e and self:_whose(e, i) or nil
        if mine and pcall(W.delete, e) then
            self.claims:leave(e, w.model, w.x, w.y, w.z)
            self:_say("late", "VCL|REMOTE|LATE|taken away|" .. w.model)
            self:_forget(mine)
        elseif not wanted and self.clock > w.till then
            self:_forget(i)
        end
    end
end

function R:_wipe(id)
    local s = self.shells[id]
    if not s then return 0 end
    local n = 0
    -- One piece the game refuses to take away must not leave all the others standing: it is watched for, and tried again.
    local function away(list)
        for _, ob in ipairs(list) do
            local ok, was = pcall(self._remove, self, ob)
            if not ok then self:_leave(ob.it, true) elseif was then n = n + 1 end
        end
    end
    away(s.objs)
    local pieces = n
    away(s.old or {})
    if s.swap then
        away(s.swap.objs)
        for _, it in ipairs(s.swap.pending) do self:_leave(it) end
    end
    for _, it in ipairs(s.pending) do self:_leave(it) end
    for _, g in ipairs(s.groups or {}) do if not g.whole then self:_leave(g.it, true) end end
    self:_tell(id, s, true)
    self.shells[id] = nil
    -- The game takes a deleted object away a moment later: until then it can still be found, and a room built
    -- again at once would take dying pieces for its own (seen in game, 24 Dec 2026: "the room is not whole").
    self.rest[id] = self.clock + R.REST
    self.log("VCL|REMOTE|UNLOAD|" .. id .. "|pieces=" .. pieces)
    return pieces
end

-- A piece that did not come. What only dresses the room (a lamp, a tile, a door that does not open) leaves it less
-- pretty, nothing more: the room is still closed and can be lived in. A wall, a slab or a ceiling cannot be missing.
R.DRESS = { lamp = true, hall_lamp = true, leaf = true, tile = true, cladding = true, door = true, window = true, curtain = true, trim = true }
-- On site the leaf is what shuts the house: without it anybody walks in.
function R:_needed(s, it)
    if it.must ~= nil then return it.must end           -- (a level of vcl_parking says it piece by piece)
    return not R.DRESS[it.kind] or (s.place ~= nil and it.kind == "leaf")
end
-- (one that cannot be missing leaves the list for s.lost, from which a repair takes it again)
function R:_lack(s, it)
    self:_note(s, "LACK", it)
    if not self:_needed(s, it) then s.dark = s.dark + 1 return end
    s.missed = s.missed + 1
    s.lost[#s.lost + 1] = it
    self:_unlist(s, { [it] = true })
end
function R:_unlist(s, gone)
    local list, i = {}, s.i
    for n, it in ipairs(s.list) do
        if not gone[it] then list[#list + 1] = it elseif n < s.i then i = i - 1 end
    end
    s.list, s.i = list, i
end

-- The troubles of a room: AGAIN (asked for a second time), INSTEAD (another model takes its place), LACK (given up). One
-- line for each word, however many pieces: what, how many of each, and how long the first was waited for.
function R:_note(s, word, it)
    local key = it.kind .. ":" .. it.model
    local n = s.notes[word]
    if not n then
        n = { waited = self.clock - (it.asked or self.clock), keys = {} }
        s.notes[word] = n
    end
    if not n[key] then n.keys[#n.keys + 1] = key end
    n[key] = (n[key] or 0) + 1
end
function R:_loud(text)
    local n = (self.told[text] or 0) + 1
    self.told[text] = n
    return n <= R.LOUD or n % 10 == 0, n
end
function R:_tell(id, s, all)
    for _, word in ipairs({ "AGAIN", "INSTEAD", "LACK" }) do
        local n = s.notes[word]
        if n and (all or word ~= "LACK") then
            s.notes[word] = nil
            local what = {}
            for i, key in ipairs(n.keys) do if i <= 6 then what[i] = key .. "=" .. n[key] end end
            if #n.keys > 6 then what[7] = "and " .. #n.keys - 6 .. " more" end
            what = table.concat(what, ",")
            local loud, times = self:_loud(word .. id .. what)
            if loud then self.log(string.format("VCL|REMOTE|%s|%s|%s|waited=%.1f|times=%d", word, id, what, n.waited, times)) end
        end
    end
end

-- A slab of the floor, or of a plain ceiling, that does not come: other models take its place (Shell.instead).
local function slab(it) return it.slab ~= nil or it.model == Shell.FLOOR.name and (it.kind == "floor" or it.kind == "ceiling") end
function R:_ungroup(s, g)
    local gone, pending, objs, groups = {}, {}, {}, {}
    for _, p in ipairs(g.pieces) do gone[p] = true end
    for _, p in ipairs(s.pending) do if gone[p] then self:_leave(p, true) else pending[#pending + 1] = p end end
    for _, ob in ipairs(s.objs) do
        if gone[ob.it] then
            s.held[ob.e] = nil
            if not pcall(self._remove, self, ob) then self:_leave(ob.it, true) end
        else
            objs[#objs + 1] = ob
        end
    end
    for _, o in ipairs(s.groups) do if o ~= g then groups[#groups + 1] = o end end
    s.pending, s.objs, s.groups = pending, objs, groups
    self:_unlist(s, gone)
end
-- `it` (no longer in the list) is replaced by the first choice from the k-th on that the game knows. False: none is left.
function R:_instead(s, it, k)
    for n = k, #Shell.INSTEAD do
        local known = true
        if self.o.props.valid then
            local ok, yes = pcall(self.o.props.valid, Shell.INSTEAD[n].model)
            known = ok and yes == true
        end
        local new = known and Shell.instead(s.frame, it, n) or nil
        if new then
            local g = { it = it, k = n, pieces = new }
            for _, p in ipairs(new) do
                p.slab = g
                s.list[#s.list + 1] = p
            end
            s.groups[#s.groups + 1] = g
            self:_note(s, "INSTEAD", { kind = it.kind, model = Shell.INSTEAD[n].model, asked = it.asked })
            return true
        end
    end
    return false
end
-- The next try for a piece that did not come in time, or that the game refuses.
function R:_overdue(s, it, refused)
    local W, first = self.o.props, it.slab and it.slab.it or it
    local many = #s.objs > 0 or s.mending
    if slab(it) and not many and not refused and self.clock - it.asked <= R.PIECE_WAIT then return end     -- nothing came at all: not this model
    if not refused and not it.slab and not it.twice and many and self:_needed(s, it) and W.request(it.model, it.x, it.y, it.z - (it.lift or 0)) then
        -- One wall the game was slow to bring made the whole room be taken down and built again, in the dark all that
        -- time (seen in game, 27 Dec 2026: 16 s): that wall alone is asked for once more. Not when nothing came at all:
        -- a game that brings nothing is not asked twice, he is not kept waiting for it.
        self:_note(s, "AGAIN", it)
        it.twice, it.asked = true, self.clock
        return
    end
    local pending = {}
    for _, p in ipairs(s.pending) do if p ~= it then pending[#pending + 1] = p end end
    s.pending = pending
    if not slab(it) or not (many or refused) then
        -- A lamp that does not come leaves the room darker, nothing more: the room is still closed.
        self:_lack(s, it)
        if it.asked then self:_leave(it, true) end
        return
    end
    local k = it.slab and it.slab.k or 0
    if it.slab then
        if it.asked then self:_leave(it, true) end
        self:_ungroup(s, it.slab)
    else
        self:_unlist(s, { [it] = true })
    end
    if not self:_instead(s, first, k + 1) then
        self:_lack(s, first)
        if first.asked then self:_leave(first, true) end
    end
end
function R:_patience(s, it)
    if slab(it) then return s.hurry or R.SLAB_WAIT end
    return it.twice and R.AGAIN_WAIT or R.PIECE_WAIT
end

-- Has every slab of the floor come?
local function floored(s)
    for _, list in ipairs({ s.pending, s.lost }) do
        for _, it in ipairs(list) do if it.kind == "floor" then return false end end
    end
    for k = s.i, #s.list do if s.list[k].kind == "floor" then return false end end
    return true
end

-- Does what we hold still stand where it was put? A slab of the floor is looked at more closely: he stands on it, and a
-- handle can answer for something else.
function R:_stands(ob)
    local W = self.o.props
    if not W.exists(ob.e) then return false end
    if ob.kind == "floor" and W.where then
        local ok, x, y, z = pcall(W.where, ob.e)
        if ok and type(x) == "number" and type(y) == "number" and type(z) == "number"
            and dist(x, y, z, ob.it.x, ob.it.y, ob.it.z) > R.OFF then return false end
    end
    return true
end
-- What is missing in a room, and that alone, is asked for again. Returns how many pieces. In a room still being made, only
-- what stood already and went is looked at: the rest is on its way.
function R:_mend(id, hurry, why)
    local s = self.shells[id]
    if not s or s.bad then return 0 end
    local busy = not s.done
    self:_unswap(s)
    local objs, back, gone, floor, since = {}, {}, {}, 0, math.huge
    for _, ob in ipairs(s.objs) do
        if self:_stands(ob) then
            objs[#objs + 1] = ob
        else
            s.held[ob.e] = nil
            if not pcall(self._remove, self, ob) then self.claims:free(ob.e, self) end
            back[#back + 1], gone[ob.it] = ob.it, true
            if ob.kind == "floor" then floor = floor + 1 end
            if ob.kind == "lamp" then s.level = nil end
            since = math.min(since, self.clock - (ob.since or self.clock))
        end
    end
    s.hole = nil
    if #back + (busy and 0 or #s.lost) == 0 then return 0 end
    -- What only dresses the room and did not come is asked for once more on the same occasion.
    local bare, there = {}, {}
    for _, ob in ipairs(s.objs) do there[ob.it] = true end
    if not busy then
        for _, it in ipairs(s.list) do if not there[it] then bare[#bare + 1], gone[it] = it, true end end
    end
    if #back > 0 then
        local loud, times = self:_loud("VANISHED" .. id)
        if loud then
            self.log(string.format("VCL|REMOTE|VANISHED|%s|pieces=%d|floor=%d|%s|stood=%.0f|left=%d|%s|times=%d", id, #back, floor, back[1].model, since, #objs, tostring(why), times))
        end
    end
    self:_unlist(s, gone)
    if not busy then
        for _, it in ipairs(s.lost) do back[#back + 1] = it end
        for _, it in ipairs(bare) do back[#back + 1] = it end
        s.i, s.dark, s.lost, s.missed, s.mending, s.t0 = #s.list + 1, 0, {}, 0, 0, self.clock
    end
    for _, it in ipairs(back) do
        it.asked, it.twice = nil, nil
        if it.slab then it.slab.whole = nil end
        s.list[#s.list + 1] = it
    end
    s.objs, s.done, s.refused, s.refusing = objs, false, {}, nil
    s.mending, s.hurry = (s.mending or 0) + #back, hurry
    return #back
end
-- May the room be repaired by itself now? Longer and longer apart.
function R:_due(id)
    local f = self.fixes[id]
    if f and self.clock - f.last > R.MEND_CALM then f = nil end
    if f and self.clock < f.at then return false end
    f = f or { n = 0 }
    f.n, f.last = f.n + 1, self.clock
    f.at = self.clock + R.MEND_REST[math.min(f.n, #R.MEND_REST)]
    self.fixes[id] = f
    return true
end

-- One step of the building of a home's room. Returns its shell state.
function R:_build(row)
    local id, h, W = row.id, row.home, self.o.props
    local s = self.shells[id]
    local style = self:_style(id, h)
    if style == nil and not s then return { done = false, resting = true } end
    local sig = self:_sig(id, h)
    if s and s.sig ~= sig then
        self:_wipe(id)
        s = nil
    end
    if not s and ((self.rest[id] or 0) > self.clock or not self.job and (self.calm[id] or 0) > self.clock) then return { done = false, resting = true } end
    -- (o.wait, vcl_villa_homes: a villa is still being taken away. Too many objects at one time stop the game.)
    if not s and self.o.wait and self.o.wait() then return { done = false, resting = true } end
    -- (nor before what stood until now is gone)
    if not s and not self.claims:clear(W) then
        self.waits = self.waits or self.clock
        return { done = false, resting = true }
    elseif not s and self.waits then
        self.log(string.format("VCL|REMOTE|WAITED|%s|%.1f s for what stood before", id, self.clock - self.waits))
        self.waits = nil
    end
    if not s then
        local frame = Remote.shell_frame(h)
        local walls, version = self:_walls(id)
        local job = self:_job_of(id, h)
        local list, room
        if h.pieces then list, room = h.pieces(frame) else list, room = Shell.plan(frame, h.w, h.d, { finish = h.finish, walls = walls, things = self:_things(id), entry = style or nil,
            outside = h.place and "travertine" or nil, paint = job }) end
        local lift = list and not h.pieces and self:_lift_frame(id, h)
        if lift then list[#list + 1] = Own.piece(lift, W.valid) end
        s = { sig = sig, frame = frame, list = list or {}, room = room, i = 1, pending = {}, objs = {}, held = {}, missed = 0, dark = 0, lost = {}, groups = {}, notes = {}, refused = {}, walls = version, light = h.finish and h.finish.light or nil,
            place = h.place, done = false, t0 = self.clock, bad = list == nil and tostring(room) or nil,
            door = { x = h.x, y = h.y, z = h.z, heading = h.heading } }
        self.shells[id] = s
        sig = self:_sig(id, h)
        s.sig = sig
        if job then self:painting(id, h) end
        if list and room.plain then
            self:_say("plain:" .. id, "VCL|REMOTE|PLAIN|" .. id .. "|" .. room.plain)
            if not self.told_plain and self.o.notify then
                self.told_plain = true
                self.o.notify("Very large room: its " .. room.plain .. " is kept plain, so that the game stays stable.")
            end
        end
        if not list then
            s.done = true
            self.log("VCL|REMOTE|SHELL_ERROR|" .. id .. "|" .. tostring(room))
        end
    end
    if s.done then return s end
    local slow, fresh = {}, 0
    for k = #s.pending, 1, -1 do
        local it = s.pending[k]
        local e = self:_seek(s, it, R.NEAR)
        if e then
            self:_take(s, it, e)
            table.remove(s.pending, k)
            if it.twice then self:_leave(it, true, true) end    -- the other one of the two may still come
        elseif self.clock - it.asked > self:_patience(s, it) then
            slow[#slow + 1] = it
        elseif self.clock - it.asked < R.SLOW then
            fresh = fresh + 1
        end
    end
    for _, it in ipairs(slow) do
        local still = false                                     -- (it went with the others of its slab)
        for _, p in ipairs(s.pending) do if p == it then still = true end end
        if still then self:_overdue(s, it) end
    end
    for _, g in ipairs(s.groups) do
        if not g.whole then
            local e, n = self:_seek(s, g.it, R.NEAR), 0
            if e then
                -- The slab itself came after all: what was to replace it goes.
                self:_ungroup(s, g)
                table.insert(s.list, 1, g.it)
                s.i = s.i + 1
                self:_take(s, g.it, e)
                if g.it.twice then self:_leave(g.it, true, true) end
            else
                for _, ob in ipairs(s.objs) do if ob.it.slab == g then n = n + 1 end end
                if n == #g.pieces then
                    g.whole = true
                    self:_leave(g.it, true)
                end
            end
        end
    end
    local refused = 0
    while s.i <= #s.list and fresh < R.BATCH and #s.pending < R.OPEN and refused < 4 do
        local it = s.list[s.i]
        -- A piece already there (the script was reloaded): taken over, never made twice.
        local e = self:_seek(s, it, 0.12)
        if e then
            self:_take(s, it, e)
        elseif self:_again(it) or W.request(it.model, it.x, it.y, it.z - (it.lift or 0)) then
            it.asked = self.clock
            s.refused[it.model], s.refusing = nil, nil
            self.claims:ask(it, self, it.model, it.x, it.y, it.z)
            s.pending[#s.pending + 1] = it
            fresh = fresh + 1
        else
            -- VISE refuses for a moment when its own list of requests is full: not a missing piece yet.
            s.refused[it.model], s.refusing = s.refused[it.model] or self.clock, s.refusing or self.clock
            if self.clock - math.min(s.refused[it.model], s.refusing) < R.REFUSED then break end
            refused = refused + 1           -- the rest at the next tick: a game that refuses everything must not flood the log
            self:_overdue(s, it, true)
            if s.list[s.i] ~= it then s.i = s.i - 1 end         -- it left the list: the next one took its place
        end
        s.i = s.i + 1                       -- (last: a piece whose turn ended in a fault is looked at again)
    end
    self:_tell(id, s, false)
    if s.i > #s.list and #s.pending == 0 then
        s.done = true
        s.holed = s.place and s.missed > 0 or nil
        self:_tell(id, s, true)
        local more = s.mending and "|mended=" .. s.mending - s.missed or ""
        if s.missed == 0 or self:_loud("BUILT" .. id) then
            self.log(string.format("VCL|REMOTE|BUILT|%s|pieces=%d|placed=%d|missed=%d|lamps=%d|dark=%d|seconds=%.1f%s", id,
                #s.list + #s.lost, #s.objs, s.missed, s.room and s.room.lamps or 0, s.dark, self.clock - s.t0, more))
        end
        s.mending, s.hurry = nil, nil
    end
    return s
end

-- Is the room whole: every piece placed and still there?
function R:_whole(id)
    local s = self.shells[id]
    if not s or not s.done or s.bad or s.missed > 0 then return false end
    for _, ob in ipairs(s.objs) do
        if not self:_stands(ob) then return false end
    end
    return #s.objs + s.dark == #s.list
end

function R:_lights(row)
    local h, L = row.home, R.LIGHT
    local frame = Remote.shell_frame(h)
    local ax = Shell.axes(frame)
    local nx = math.max(1, math.floor(h.w / L.each + 0.5))
    local ny = math.max(1, math.floor(h.d / L.each + 0.5))
    for i = 1, nx do
        for j = 1, ny do
            local x, y, z = Shell.world(ax, -h.w / 2 + (i - 0.5) * h.w / nx, (j - 0.5) * h.d / ny, L.up)
            pcall(self.o.props.light, x, y, z, L.r, L.g, L.b, L.range, L.power)
        end
    end
end

-- The passage ---------------------------------------------------------------------------------------------------

local function row_of(rows, id)
    for _, r in ipairs(rows) do if r.id == id then return r end end
    return nil
end

function R:_curtain(a) if self.o.curtain then pcall(self.o.curtain, a) end end
function R:_emit(id, inside)
    if self.o.emit then pcall(self.o.emit, "vcl.remote", { id = id, inside = inside }) end
end

-- Which home stands: the one he is in, else the one at the nearest door he may use, else the last one until it is far.
function R:_choose(rows, x, y, z)
    if self.inside then return self.inside end
    if self.o.only then
        local id = self.o.only()
        if id ~= nil then return id or nil end
    end
    -- Each home is built from its own distance: one in the street is seen from afar.
    local best, best_d, kept_d, kept_ok = nil, math.huge, nil, false
    for _, row in ipairs(rows) do
        -- A home on site is part of the street: it stands even locked or let.
        if row.may or row.home.place then
            local h = row.home
            local d, seen = dist(x, y, z, h.x, h.y, h.z), h.place and R.SITE_SEEN or R.PREBUILD
            if d < seen and d < best_d then best, best_d = row, d end
            if row.id == self.pick then kept_d, kept_ok = d, d < seen + 10 end
        end
    end
    if kept_d and kept_d <= R.UNLOAD and (not best or kept_ok and kept_d - best_d <= R.SWAP) then return self.pick end
    return best and best.id or nil
end

-- One home takes the place of the others.
function R:_stand(id)
    if self.pick ~= id then
        self.pick = id
        self.log("VCL|REMOTE|STANDS|" .. tostring(id))
    end
    for other in pairs(self.shells) do
        if other ~= id and other ~= self.inside then
            self:_wipe(other)
            -- (the furniture of that one goes a moment later: only then is there something to wait for)
            if id then self.rest[id] = math.max(self.rest[id] or 0, self.clock + R.REST) end
        end
    end
end

-- May the furniture and the partitions of this home stand now? (Asked by VCL Interiors; true for any other property.)
function R:standing(id)
    if self.pick == id or self.inside == id then return true end
    return row_of(self.rows or self.o.homes() or {}, id) == nil
end

-- Is he on his feet? In a car, on the ground or dead, no passage starts and the one that failed goes no further.
function R:_well()
    if not self.o.travel.well then return true end
    local ok, on = pcall(self.o.travel.well)
    return not ok or on ~= false
end

-- The world changed under a passage (another save is being loaded): it is given up where it is. Nothing moves him: the
-- game is placing him itself.
function R:abandon()
    if self.o.entry then pcall(self.o.entry.cancel, self.o.entry) end
    if not self.job then return false end
    self.log("VCL|REMOTE|ABANDON|" .. tostring(self.job.id) .. "|" .. tostring(self.job.phase))
    self.job = nil
    pcall(self.o.travel.hold, false)
    self:_curtain(0)
    return true
end

-- Starts the way in (kind "in"), the way out ("out") or a rescue to the door ("rescue").
function R:_start(kind, row, door)
    if kind == "in" and row and self.o.arrive then
        -- Where the player stands when he asks to come in: a home never visited takes it as its door.
        local ok, x, y, z, hd = pcall(self.o.travel.where)
        if ok and type(x) == "number" then pcall(self.o.arrive, row, x, y, z, hd) end
    end
    if row and kind ~= "out" and kind ~= "rescue" then self:_stand(row.id) end
    if (kind == "in" or kind == "out") and row and self.o.entry and row.home.finish and self.o.entry:able() then
        self.job = { kind = kind, id = row.id, row = row, phase = "door", t = 0,
            door = { x = row.home.x, y = row.home.y, z = row.home.z, heading = row.home.heading } }
        self.log("VCL|REMOTE|" .. string.upper(kind) .. "|" .. row.id .. "|door")
        return
    end
    self.job = { kind = kind, id = row and row.id or self.inside, row = row, phase = kind == "in" and "wait" or "down", t = 0,
        door = door or (row and { x = row.home.x, y = row.home.y, z = row.home.z, heading = row.home.heading }) }
    if kind == "resume" then
        self.job.stay = self.inside == row.id           -- already in: a lock does not put him out, a tenant does
        -- Already in the room's place, perhaps with no room yet: held at once, in the dark, until it is whole.
        self.job.kind, self.job.phase, self.job.resumed = "in", "room", true
        self.view_left = R.VIEW
        self:_curtain(1)
        pcall(self.o.travel.hold, true)
    end
    self.log("VCL|REMOTE|" .. string.upper(kind) .. "|" .. tostring(self.job.id) .. "|start")
end

-- What the player reads when his home did not open: what is missing, and whether trying again can help.
function R:_excuse(id, text)
    if text == "no longer allowed" then return "This home cannot be opened right now. Try again in a moment." end
    local s, floor = self.shells[id], text == "no floor under the player"
    for _, it in ipairs(s and s.lost or {}) do if it.kind == "floor" then floor = true end end
    for _, it in ipairs(s and s.pending or {}) do if it.kind == "floor" then floor = true end end
    local n = (self.fails[id] or 0) + 1
    self.fails[id] = n
    if n > 2 then return (floor and "The floor of this home" or "This home") .. " still does not load. Restart the game." end
    return "Unable to load " .. (floor and "the floor of this home" or "this home") .. ". Please try again."
end

function R:_fail(text)
    local j = self.job
    local said = self:_excuse(j and j.id, text)
    if j and j.kind == "in" and not j.resumed and text ~= "no longer allowed" and text ~= "no floor under the player" then
        -- Nothing half made stays: the next try starts from a clean place.
        self:_wipe(j.id)
        self.calm[j.id] = self.clock + R.CALM
    end
    self.job = nil
    if j and j.resumed and j.door then
        -- He was found in the room's place and the room cannot be made: to the door, never left in the void.
        pcall(self.o.travel.move, j.door.x, j.door.y, j.door.z, j.door.heading + math.pi)
        self.inside = nil
    end
    self:_curtain(0)
    pcall(self.o.travel.hold, false)
    self.log("VCL|REMOTE|FAILED|" .. tostring(j and j.id) .. "|" .. text)
    if self.o.notify then self.o.notify(said) end
end

-- He was to find himself in a room, and it does not come: held in the dark no longer, he is put in the street, at its door.
function R:_put_out(j, text)
    local said = self:_excuse(j.id, text)
    self.log(string.format("VCL|REMOTE|PUT_OUT|%s|%s|dark=%.1f", j.id, text, j.all or 0))
    pcall(self.o.travel.collide, j.door.x, j.door.y, j.door.z)
    self.o.travel.move(j.door.x, j.door.y, j.door.z, j.door.heading + math.pi)
    j.kind, j.resumed, j.phase, j.t = "rescue", nil, "street", 0
    if self.o.notify then self.o.notify(text == "not ready yet" and "Your home is still loading. Use its door in a moment." or said) end
end

-- Before anything goes dark: is the room there, whole? He stands at the door, free, while what is missing is made. True
-- when he may go in ; false while it is not so, or when the passage is over (self.job is then nil).
function R:_await(j, dt, rows)
    local row, o = row_of(rows, j.id), self.o
    local function over(why)
        self.log("VCL|REMOTE|LEFT|" .. j.id .. "|" .. why)
        self.job = nil
        if o.hint then o.hint(nil) end
        return false
    end
    if not row or row.evict or not row.may then return over("no longer allowed") end
    if not self:_well() then return over("not on his feet") end
    local h, x, y, z = row.home, o.travel.where()
    if type(x) ~= "number" or dist(x, y, z, h.x, h.y, h.z) > (row.reach or R.REACH) + R.STRAY then return over("walked away") end
    j.row = row
    local s = self:_build(row)
    if s.done and self:_whole(j.id) then
        if o.hint then o.hint(nil) end
        return true
    end
    j.all = (j.all or 0) + dt
    if s.objs and #s.objs ~= j.placed then j.placed, j.still = #s.objs, 0 else j.still = (j.still or 0) + dt end
    if s.done then
        if s.bad or j.mended then
            self:_fail("the room is not whole")
            return false
        end
        j.mended = true
        if self:_mend(j.id, R.SLAB_SOON, "at the door") == 0 then self:_wipe(j.id) end
    elseif j.still > R.BUILD_WAIT or j.all > R.BUILD_MOST then
        self:_fail("the room took too long")
        return false
    end
    if j.all > 0.3 and o.hint then
        self.at = { h.x - math.sin(h.heading) * R.AHEAD, h.y + math.cos(h.heading) * R.AHEAD, h.z - Shell.STAND + R.HANDLE }
        o.hint("Preparing " .. row.name .. "...")
    end
    return false
end

-- The leaf of the room's door that opens, for vcl_entry.
function R:_leaf(id)
    local s, W = self.shells[id], self.o.props
    for _, ob in ipairs(s and s.objs or {}) do
        if ob.kind == "leaf" and W.exists(ob.e) then
            local it = ob.it
            return { turn = function(a) if W.exists(ob.e) then W.place(ob.e, it.x, it.y, it.z, it.heading + it.opens * math.rad(a)) end end,
                solid = function(on) if W.solid and W.exists(ob.e) then W.solid(ob.e, on) end end },
                { x = it.x, y = it.y, z = s.frame.z, h = s.frame.heading, side = it.opens }
        end
    end
    return nil
end

-- The way through the door that opens. Anything but a success ends in the ordinary passage, from where he then is.
function R:_door(j, dt, rows)
    local T, E, h = self.o.travel, self.o.entry, j.row.home
    local function fade(why)
        if not self:_well() then
            self.log("VCL|REMOTE|DROPPED|" .. j.id .. "|" .. tostring(why))
            self.job = nil
            return
        end
        self.log("VCL|REMOTE|FADE|" .. j.id .. "|" .. tostring(why))
        j.phase, j.t = "down", 0
    end
    if not j.begun then
        if j.kind == "in" and not j.lobby then
            if not self:_await(j, dt, rows) then return end
        end
        local leaf, inner = self:_leaf(j.id)
        if not leaf then return fade("no leaf") end
        if h.place then
            -- On site: his door is the room's own, and he walks through it.
            local ok, why = E:start(j.kind, j.kind == "in" and inner or E.reverse(inner), j.kind == "in" and inner or E.reverse(inner), leaf, nil, true)
            if not ok then return fade(why) end
            j.begun, j.known = true, "own"
            return
        end
        local street, known
        if j.lobby then
            street, known = j.lobby, true
        elseif j.kind == "in" then
            local x, y, z, hd = T.where()
            street, known = E:street(j.id, h, x, y, z, hd)
            self.streets[j.id] = street
        else
            street = self.streets[j.id] or E:street(j.id, h, h.x, h.y, h.z, h.heading)
            pcall(T.collide, h.x, h.y, h.z)
        end
        if not street then return fade("no door") end
        local from, to = street, inner
        if j.kind == "out" then from, to = E.reverse(inner), E.reverse(street) end
        local pass = j.kind == "in" and known and j.row.badge ~= false and not self.greeted[j.id]
        local ok, why = E:start(j.kind, from, to, leaf, pass)
        if not ok then return fade(why) end
        j.begun, j.known = true, known
        return
    end
    if j.cut and j.kind == "in" and not h.place then self:_ground(j.row) end
    local what, why = E:step(dt)
    if what == "cut" then
        j.cut = true
        self.inside = j.kind == "in" and j.id or nil
        self.greeted[j.id], self.fails[j.id] = true, nil
        self:_emit(j.id, j.kind == "in")
        self.log(string.format("VCL|REMOTE|%s|%s|%s|door=%s", string.upper(j.kind), j.id, h.place and "physical" or "animated", tostring(j.known)))
    elseif what == "done" then
        self.job = nil
    elseif what == "failed" then
        if not j.cut then return fade(why) end
        if h.place or not self:_well() then
            -- On site he was never moved: he stands where he stands. Dead, the game takes him over.
            self.log("VCL|REMOTE|DROPPED|" .. j.id .. "|" .. tostring(why))
            self.job = nil
            return
        end
        -- He was moved already: put on his feet on that side, in the dark, by the ordinary passage.
        self:_curtain(1)
        T.hold(true)
        if j.kind == "in" then
            local x, y, z, hd = Shell.arrival(Remote.shell_frame(h))
            T.move(x, y, z, hd)
            j.arrive, j.phase, j.t = { x = x, y = y, z = z }, "floor", 0
        else
            T.move(j.door.x, j.door.y, j.door.z, j.door.heading + math.pi)
            self.inside, j.phase, j.t = j.id, "street", 0
        end
    end
end

function R:_job(dt, rows)
    local j, T = self.job, self.o.travel
    j.t = j.t + dt
    if j.phase == "door" then return self:_door(j, dt, rows) end
    if j.phase == "wait" then
        if self:_await(j, dt, rows) then j.phase, j.t = "down", 0 end
        return
    end
    -- Nothing but this hold keeps him up in these phases, and something else may just have let go of him (the app put
    -- away for the passage gives back what it held): asked again every tick, not once.
    if j.phase == "floor" or j.phase == "street" or (j.phase == "room" and j.resumed) then T.hold(true) end
    if j.phase == "down" then
        self:_curtain(math.min(1, j.t / R.FADE))
        if j.t >= R.FADE then
            j.phase, j.t = j.kind == "in" and "room" or "street", 0
            if j.kind ~= "in" then
                T.hold(true)
                pcall(T.collide, j.door.x, j.door.y, j.door.z)
                -- Out of the door: back to the door he came in by, the other way round.
                T.move(j.door.x, j.door.y, j.door.z, j.door.heading + math.pi)
                if T.face then pcall(T.face) end
            end
        end
    elseif j.phase == "room" then
        -- Nothing has moved yet: the room is finished from here, and only a whole room is entered.
        local row = row_of(rows, j.id)
        if not row or row.evict or not (row.may or j.stay) then return self:_fail("no longer allowed") end
        local s = self:_build(row)
        j.dark = (j.dark or 0) + dt
        if s.objs and #s.objs ~= j.placed then j.placed, j.still = #s.objs, 0 else j.still = (j.still or 0) + dt end
        if not (s.done and self:_whole(j.id)) then
            if not j.resumed then
                -- Something of it went in the instant the picture faded: back in the light, once.
                if j.again then return self:_fail("the room is not whole") end
                j.again, j.phase, j.t, j.all, j.mended = true, "wait", 0, 0, nil
                self:_curtain(0)
                return
            end
            pcall(T.collide, j.door.x, j.door.y, j.door.z)          -- the street, in case he must be put there
            if s.done then
                if s.bad or j.mended then return self:_put_out(j, "the room is not whole") end
                j.mended = true
                if self:_mend(j.id, R.SLAB_NOW, "around him") == 0 then self:_wipe(j.id) end
            elseif j.dark > R.DARK and (j.still > R.COMING or j.dark > R.DARK_MOST or not floored(s)) then
                return self:_put_out(j, "not ready yet")
            end
            return
        end
        do
            local x, y, z, hd = Shell.arrival(s.frame)
            if j.lift then x, y, z, hd = Own.stand(j.lift) end
            T.hold(true)
            pcall(T.collide, x, y, z)
            T.move(x, y, z, hd)
            if T.face then pcall(T.face) end
            j.arrive = { x = x, y = y, z = z }
            j.phase, j.t = "floor", 0
        end
    elseif j.phase == "floor" then
        if T.face then pcall(T.face) end
        -- Our own floor must answer under the player before he is let go.
        local a = j.arrive
        local ok, _, _, hz = pcall(self.o.props.ray, a.x, a.y, a.z, a.x, a.y, a.z - 3)
        if ok and hz and a.z - hz < Shell.STAND + 0.4 then
            T.hold(false)
            self.inside = j.id
            j.phase, j.t = "up", 0
            self:_emit(j.id, true)
            self.fails[j.id] = nil
            self.log(string.format("VCL|REMOTE|IN|%s|floor=%.2f", j.id, a.z - hz))
        elseif j.t > 2 then
            T.move(j.door.x, j.door.y, j.door.z, j.door.heading)
            self:_doubt(j.id, a)
            return self:_fail("no floor under the player")
        end
    elseif j.phase == "street" then
        if T.face then pcall(T.face) end
        local ok, loaded = pcall(T.settled)
        if (ok and loaded and j.t > 0.3) or j.t > R.GROUND_WAIT then
            T.hold(false)
            local was = self.inside
            self.inside = nil
            j.phase, j.t = "up", 0
            self:_emit(was or j.id, false)
            self.log(string.format("VCL|REMOTE|OUT|%s|%s|wait=%.2f", tostring(j.id), j.kind, j.t))
        end
    elseif j.phase == "up" then
        -- The camera is put behind the player on every tick the screen is still black (seen in game: asked once,
        -- right after the move, it was ignored one time in two).
        if j.t < R.FADE * 0.4 and T.face then pcall(T.face) end
        self:_curtain(math.max(0, 1 - j.t / R.FADE))
        if j.t >= R.FADE then
            self:_curtain(0)
            self.job = nil
        end
    end
end

-- The floor under him --------------------------------------------------------------------------------------------

-- Is a point over the slab this piece is of, or `past` metres beside it?
local function over(it, x, y, past)
    local t = it.slab and it.slab.it or it
    local c, n, dx, dy = math.cos(t.heading), math.sin(t.heading), x - t.x, y - t.y
    local half = Shell.FLOOR.size / 2 + past
    return math.abs(dx * c + dy * n) <= half and math.abs(dy * c - dx * n) <= half
end
-- The slabs stand, and nothing answers under his feet: at the next try others take their place.
function R:_doubt(id, at)
    local s = self.shells[id]
    if not s or not s.done then return end
    local done = {}
    for _, ob in ipairs({ table.unpack(s.objs) }) do
        local it = ob.it
        local g = it.slab or it
        if ob.kind == "floor" and not done[g] and over(it, at.x, at.y, 0) then
            done[g] = true
            local first, k = it.slab and it.slab.it or it, it.slab and it.slab.k or 0
            if Shell.INSTEAD[k + 1] then
                if it.slab then
                    self:_ungroup(s, it.slab)
                else
                    for n, o in ipairs(s.objs) do if o == ob then table.remove(s.objs, n) break end end
                    s.held[ob.e] = nil
                    if not pcall(self._remove, self, ob) then self:_leave(it, true) end
                    self:_unlist(s, { [it] = true })
                end
                if not self:_instead(s, first, k + 1) then
                    s.lost[#s.lost + 1], s.missed = first, s.missed + 1
                end
                s.done = false
            end
        end
    end
end
-- The slabs he stands on, or is about to: one that went is asked for at once.
function R:_ground(row)
    local s, x, y = self.shells[row.id], self.o.travel.where()
    if type(x) ~= "number" then return end
    for _, ob in ipairs(s and s.objs or {}) do
        if ob.kind == "floor" and over(ob.it, x, y, 0.6) and not self:_stands(ob) then
            return self:_mend(row.id, R.SLAB_NOW, "under him")
        end
    end
    -- (during the gesture nothing else goes on with it)
    if s and not s.done and self.job then self:_build(row) end
end
-- Each tick he is in the room. Until such a slab is back he is held where he stands ; too long, and he is taken to the
-- door. True while he is held.
function R:_footing(row, dt, x, y, z, facing)
    local s, T = self.shells[row.id], self.o.travel
    if row.home.place or not s or s.bad then return false end
    self:_ground(row)
    local open = false
    if not s.done then
        for _, it in ipairs(s.pending) do if it.kind == "floor" and over(it, x, y, 0.6) then open = true end end
        for i = s.i, #s.list do if s.list[i].kind == "floor" and over(s.list[i], x, y, 0.6) then open = true end end
    end
    for _, it in ipairs(s.lost) do if it.kind == "floor" and over(it, x, y, 0.6) then open = true end end
    local c = self.catch
    local ok, seated = pcall(self.o.seated or function() return false end)
    seated = ok and seated == true
    if not open then
        if c then
            self.catch = nil
            if not seated then T.hold(false) end
            self.log(string.format("VCL|REMOTE|CAUGHT|%s|held=%.1f", row.id, c.t))
        end
        return false
    end
    if not c then
        c = { t = 0 }
        self.catch = c
        if s.done then self:_mend(row.id, R.SLAB_NOW, "under him") end      -- (one given up before: tried again now)
    end
    c.t = c.t + dt
    if c.t > R.CATCH then
        self.catch = nil
        self:_start("rescue", row)
        self.log("VCL|REMOTE|RESCUE|" .. row.id .. "|floor gone")
        if self.o.notify then self.o.notify("The floor of this home is missing. You are back at its door.") end
        return true
    end
    if not seated then
        local up = s.frame.z + Shell.STAND
        if z < up - 0.15 then T.move(x, y, up, facing) end
        T.hold(true)
    end
    return true
end

-- The way out, inside ------------------------------------------------------------------------------------------

-- Is there a partition between two points of the room (its doorways are free)?
function R:_parted(id, ax, ay, bx, by)
    for _, w in ipairs((self:_walls(id)) or {}) do
        local dx, dy = w.x2 - w.x1, w.y2 - w.y1
        local ex, ey = bx - ax, by - ay
        local den = ex * dy - ey * dx
        if math.abs(den) > 1e-9 then
            local s = ((w.x1 - ax) * dy - (w.y1 - ay) * dx) / den
            local t = ((w.x1 - ax) * ey - (w.y1 - ay) * ex) / den
            if s > 0 and s < 1 and t >= 0 and t <= 1 then
                local at = t * math.sqrt(dx * dx + dy * dy)
                for _, run in ipairs(Architect.runs(w)) do if at >= run[1] and at <= run[2] then return true end end
            end
        end
    end
    return false
end

-- Does something solid stand between him and the leaf, at the height of a stool, of a table or of his chest? A game that
-- does not answer counts as a yes: he is never kept in for that.
function R:_kept(ax, a, t, up, p)
    local base, d = up - Shell.STAND, math.sqrt((p - a) ^ 2 + t * t)
    if d < 0.3 then return false end
    local k, sa, st = (d - 0.15) / d, t / d * 0.2, -(p - a) / d * 0.2
    for _, high in ipairs({ 0.3, 0.7, 1.2 }) do
        for side = -1, 1 do
            local fa, ft = a + side * sa, t - side * st
            local x1, y1, z1 = Shell.world(ax, fa, ft, base + high)
            local x2, y2, z2 = Shell.world(ax, fa + (p - a) * k, ft - t * k, base + high)
            local ok, hit = pcall(self.o.props.ray, x1, y1, z1, x2, y2, z2)
            if not ok or hit ~= nil then return true end
        end
    end
    return false
end

-- Is the key for the front door, where he stands?
function R:_exit(id, frame, x, y, z, h, dt, pressed)
    local d, off, a, t, up, p = Shell.to_door(frame, x, y, z, h)
    local was = self.stood
    if was and was.id == id and (was.x - x) ^ 2 + (was.y - y) ^ 2 < 0.01
        and math.abs(((h or 0) - was.h + math.pi) % (2 * math.pi) - math.pi) < 0.2 then
        was.time = was.time + dt
    else
        was = was or {}
        was.id, was.x, was.y, was.h, was.time = id, x, y, h or 0, 0
        self.stood = was
    end
    if d > R.LEAVE_FAR or off > R.FACING or math.abs(up - Shell.STAND) > 1.2 then return false end
    -- He faces his own lift on the wall of the front door: the nearer of the two has the key (seen in game, 29 Dec 2026).
    if self.lift_of ~= nil then
        local near, aside = Own.before(self.lift_of, x, y, z, h)
        if near and near + 0.5 * aside < d + 0.5 * off then return false end
    end
    if d > R.LEAVE then
        if was.time < R.STUCK then return false end
        if was.kept == nil then was.kept = self:_kept(Shell.axes(frame), a, t, up, p) end
        if not was.kept then return false end
    end
    if self:_parted(id, a, t, p, 0) then return false end
    if not self.o.other then return true end
    if pressed or self.clock >= (self.others_at or 0) then
        self.others_at = self.clock + R.OTHERS
        local ok, cost = pcall(self.o.other, x, y, z, h)
        self.others = ok and type(cost) == "number" and cost or nil
    end
    local other = self.others
    if not other or d + 0.5 * off <= other then return true end
    return other > 0 and d <= R.LEAVE and was.time >= R.STILL
end

-- Is the key for his own lift, where he stands? What is nearer keeps it, as at the front door.
function R:_at_lift(row, x, y, z, h, pressed)
    local f = self.lift_of            -- (found by the tick)
    local d, off = nil, nil
    if f then d, off = Own.before(f, x, y, z, h) end
    if not d then return false end
    self.at = { Own.button(f) }
    if not self.o.other then return true end
    if pressed or self.clock >= (self.others_at or 0) then
        self.others_at = self.clock + R.OTHERS
        local ok, cost = pcall(self.o.other, x, y, z, h)
        self.others = ok and type(cost) == "number" and cost or nil
    end
    return not self.others or d + 0.5 * off <= self.others
end

-- Every tick ----------------------------------------------------------------------------------------------------

-- Another save was loaded: he may stand in one of our homes without having come in.
function R:look_again()
    self.look, self.last_z = R.FIRST, nil
end
function R:tick(dt)
    dt = dt or 0
    self.clock = self.clock + dt
    self.claims.wait = math.max(0, self.claims.wait - dt)
    local o = self.o
    local ok, x, y, z, facing = pcall(o.travel.where)
    if not ok or type(x) ~= "number" then
        if o.hint then o.hint(nil) end
        return
    end
    local rows = o.homes() or {}
    self.rows = rows
    self:_sweep(dt)
    if o.entry then o.entry:tick(dt) end
    -- One held piece a tick: a piece the game took away no longer counts as ours (its handle may be given again).
    for _, s in pairs(self.shells) do
        if #s.objs > 0 then
            s.seen = (s.seen or 0) % #s.objs + 1
            local ob = s.objs[s.seen]
            if not o.props.exists(ob.e) then
                self.claims:free(ob.e, self)
                if s.place then s.holed = true else s.hole = true end
            end
        end
    end
    if self.catch and (self.job or not self.inside) then
        self.catch = nil
        if not self.job then o.travel.hold(false) end
    end
    if self.job then
        self.last_z, self.falls = nil, 0
        if o.hint then o.hint(nil) end
        return self:_job(dt, rows)
    end

    -- Found in a room without having come in (the script was reloaded, or a save was made inside): the visit
    -- goes on if he may be there, otherwise he is taken to the door. Looked at during R.FIRST seconds after the start
    -- of the script and after each load (R:look_again): the game may place him a moment after the save is ready.
    if self.look > 0 and self.inside then
        self.last_z, self.falls = nil, 0
    elseif self.look > 0 and rows[1] then
        self.look = self.look - dt
        -- Falling already (the room went before the script came back): faster than any stairs or lift, several looks
        -- in a row. One leap is the game placing him somewhere.
        local speed = self.last_z and dt > 0 and (self.last_z - z) / dt or 0
        self.falls = (speed > R.FALLING and speed < 120) and (self.falls or 0) + 1 or 0
        self.last_z = z
        local falls = self.falls >= 3
        for _, row in ipairs(rows) do
            local h = row.home
            local f = Remote.shell_frame(h)
            -- Not a home on site: there he simply stands where he stands (see below).
            local within = not h.place and Shell.inside(f, h.w, h.d, x, y, z, 1.0)
            if within or falls and Remote.sky(h) and z < f.z and z > math.min(f.z - R.DEEP, h.z + 5) and Shell.inside(f, h.w, h.d, x, y, f.z, R.FALL) then
                self.inside, self.look = row.id, 0
                self:_start((within and row.may and not row.evict) and "resume" or "rescue", row)
                self.log("VCL|REMOTE|FOUND|" .. row.id .. "|" .. (within and "inside" or "falling"))
                return
            end
        end
    end

    self:_stand(self:_choose(rows, x, y, z))
    do
        -- What went from the room that stands is put back, whether he is in it or still in the street.
        local id = self.inside or self.pick
        local s = id and self.shells[id]
        if s and s.done and not s.place and not s.bad and (s.hole or #s.lost > 0) and self:_due(id) then self:_mend(id, nil, self.inside and "he is in" or "he is outside") end
    end
    local here, here_d = nil, math.huge
    for _, row in ipairs(rows) do
        local h = row.home
        local d = dist(x, y, z, h.x, h.y, h.z)
        if self.inside == row.id then
            -- Never rebuilt under his feet here (see below); only finished when it still has to be.
            local sh = self.shells[row.id]
            if not sh or sh.sig == self:_sig(row.id, h) then self:_build(row) end
        elseif self.pick == row.id then
            local sh = self.shells[row.id]
            if sh and sh.holed and sh.done and (self.mended[row.id] or 0) < R.MENDS
                and not Shell.inside(Remote.shell_frame(h), h.w, h.d, x, y, z, 0.6) then
                -- A house of the street with a hole in it is open to all: made again, a few times.
                self.mended[row.id] = (self.mended[row.id] or 0) + 1
                self.log("VCL|REMOTE|MEND|" .. row.id .. "|" .. self.mended[row.id])
                self:_wipe(row.id)
            end
            self:_build(row)
        end
        if d < (row.reach or R.REACH) and d < here_d then here, here_d = row, d end
    end
    local at = row_of(rows, self.inside or self.pick)
    if at then self:_colour(at) end
    -- A home that left the list: its room goes too (never under the player's feet).
    for id in pairs(self.shells) do
        if not row_of(rows, id) and self.inside ~= id then self:_wipe(id) end
    end

    local pressed = o.pressed and o.pressed() == true
    -- A home on site is a place like any other: he is in it when he stands in it, however he came.
    for _, row in ipairs(rows) do
        local h = row.home
        if h.place and self.shells[row.id] then
            local was = self.inside == row.id
            local now = Shell.inside(Remote.shell_frame(h), h.w, h.d, x, y, z, was and R.SILL or -R.SILL)
            if now ~= was and (now or was) and (self.inside == nil or was) then
                self.inside = now and row.id or nil
                self:_emit(row.id, now)
                self.log("VCL|REMOTE|" .. (now and "IN|" or "OUT|") .. row.id .. "|on foot")
            end
        end
    end
    if self.inside then
        local row = row_of(rows, self.inside)
        if not row then
            -- The home was removed while he stood in it: out, to its door.
            local s = self.shells[self.inside]
            if s then
                self:_start("rescue", nil, s.door)
            else
                self.inside = nil
            end
            return
        end
        local h = row.home
        local sh = self.shells[row.id]
        local other = sh ~= nil and sh.sig ~= self:_sig(row.id, h)          -- the room is being changed: he is still in the old one
        local frame = other and sh.frame or Remote.frame_read(h)
        local around = Remote.sky(h) and R.WIDE or R.AWAY
        -- Somewhere else altogether (seen in game: a save made inside is loaded, the room is made again, and the
        -- game's own loading then puts the player on a street): he is simply no longer inside. Nothing moves him.
        if not Shell.inside(frame, h.w, h.d, x, y, z, R.AWAY) and not (z < frame.z and z > frame.z - R.DEEP
            and Shell.inside(frame, h.w, h.d, x, y, frame.z, around)) then
            self.inside = nil
            self:_curtain(0)
            self:_emit(row.id, false)
            self.log(string.format("VCL|REMOTE|GONE|%s|%.1f|%.1f|%.1f", row.id, x, y, z))
            return
        end
        if other then
            -- The room changes under him (its finish, from the menu or the phone): behind the curtain, held, and he
            -- finds himself at its entrance once it is whole again. Never one tick without a floor and not held.
            self:_start("resume", row)
            self.log("VCL|REMOTE|REFIT|" .. row.id)
            return
        end
        -- A save loaded inside: the game opens on its own street view and leaves it there (seen in game).
        if (self.view_left or 0) > 0 then
            self.view_left = self.view_left - dt
            local T = o.travel
            local okV, away = pcall(function() return T.view_away and T.view_away(x, y, z) or 0 end)
            if okV and away > R.VIEW_FAR then
                pcall(T.view_back)
                self:_say("view", string.format("VCL|REMOTE|VIEW_BACK|%s|%.0f m", row.id, away))
            end
        end
        if self:_footing(row, dt, x, y, z, facing) then
            if o.hint then o.hint(nil) end
            return
        end
        self:_rehang(row.id, h)
        self:_relight(row.id, h)
        -- The lamps of a finished room light it by themselves; a script light on top turns it grey (seen in game).
        if not h.finish then self:_lights(row) end
        -- Locking the home from inside does not put its owner out; a home that stops being his does.
        if z < frame.z - R.FALL or row.evict then
            self:_start("rescue", row)
            self.log("VCL|REMOTE|RESCUE|" .. row.id .. "|" .. (row.evict and tostring(row.why) or "fell"))
            return
        end
        -- A room rebuilt under him (resized from the Studio, or pieces gone): he waits where he stands.
        self.lift_of = o.ways and self:_lift_frame(row.id, row.home) or nil
        if self:_exit(row.id, frame, x, y, z, facing, dt, pressed) then
            self.at = { Shell.world(Shell.axes(frame), 0, 0, R.HANDLE) }
            if o.hint then o.hint("E   Leave " .. row.name) end
            if pressed and self:_well() and not (o.ways and o.ways(row)) then self:_start("out", row) end
        elseif o.ways and self:_at_lift(row, x, y, z, facing, pressed) then
            if o.hint then o.hint("E   Call the lift") end
            if pressed and self:_well() then o.ways(row, true) end
        elseif o.hint then
            o.hint(nil)
        end
        return
    end

    if here and self:_well() then
        local h = here.home
        self.at = { h.x - math.sin(h.heading) * R.AHEAD, h.y + math.cos(h.heading) * R.AHEAD, h.z - Shell.STAND + R.HANDLE }
        if here.may then
            if o.hint then o.hint("E   " .. (here.verb or "Enter") .. " " .. here.name) end
            if pressed then self:_start("in", here) end
        else
            if o.hint then o.hint(here.note) end
            if pressed and o.explain then o.explain(here.id, here.why) end
            -- The leaf of a door that stays shut is looked for too, for the gesture that finds it so.
            local own, no = nil, nil
            if here.home.place then no, own = self:_leaf(here.id) elseif o.entry then pcall(o.entry.look, o.entry, here.id, here.home.x, here.home.y, here.home.z) end
            if pressed and o.entry then pcall(o.entry.refuse, o.entry, here.id, own) end
        end
    elseif o.hint then
        o.hint(nil)
    end
end

-- The same, under guard: what the script calls. A fault of ours never leaves the player held, in the dark or in the
-- void, whether it is the first or the tenth: he is put at the door, the rooms are taken away, and the passage rests
-- for a while (longer each time) before it is tried again. Returns false and the error on a fault.
R.PAUSE = { 5, 15, 60 }
function R:step(dt)
    if (self.pause or 0) > 0 then
        self.pause = self.pause - (dt or 0)
        self.clock = self.clock + (dt or 0)
        return true
    end
    local ok, err = pcall(self.tick, self, dt)
    if ok then return true end
    self.faults = (self.faults or 0) + 1
    self.pause = R.PAUSE[math.min(self.faults, #R.PAUSE)]
    if self.faults <= 5 then self.log("VCL|REMOTE|ERROR|tick|" .. self.faults .. "|" .. tostring(err)) end
    if not pcall(self.release, self) then
        self.job, self.inside, self.catch = nil, nil, nil
        pcall(self.o.travel.hold, false)
        pcall(self._curtain, self, 0)
    end
    if self.o.hint then pcall(self.o.hint, nil) end
    return false, err
end

-- The way out asked from a menu, from anywhere in the room (the key only works at the door).
function R:leave()
    if not self.inside or self.job then return false end
    local row = row_of(self.rows or {}, self.inside)
    local s = self.shells[self.inside]
    if row then
        self:_start("out", row)
    elseif s then
        self:_start("rescue", nil, s.door)
    else
        return false
    end
    return true
end

-- A lift (vcl_parking) brings him: into the home that stands whole, from wherever he is, behind the short fade. True when it starts.
-- leaf (optional): the front door he stands at in the lobby of the building, as vcl_entry wants it: he goes in by the gesture.
function R:bring(id, leaf)
    local row = row_of(self.rows or {}, id)
    if not row or not row.may or row.evict or self.job or self.inside or not self:_whole(id) then return false end
    local E = self.o.entry
    if not (leaf and E and row.home.finish and E:able()) then leaf = nil end
    self.job = { kind = "in", id = id, row = row, phase = leaf and "door" or "down", lobby = leaf, t = 0,
        lift = not leaf and self:_lift_frame(id, row.home) or nil,
        door = { x = row.home.x, y = row.home.y, z = row.home.z, heading = row.home.heading } }
    self.log("VCL|REMOTE|IN|" .. id .. "|" .. (leaf and "lobby" or "lift"))
    return true
end
-- And takes him away: the one who calls has moved him already.
function R:let(id)
    if self.inside ~= id or self.job then return false end
    self.inside, self.catch = nil, nil
    self:_emit(id, false)
    self.log("VCL|REMOTE|OUT|" .. id .. "|lift")
    return true
end

-- The script stops: nobody is left in a room that is about to vanish, and no piece is left behind.
function R:release()
    local T = self.o.travel
    if self.o.entry then pcall(self.o.entry.cancel, self.o.entry) end
    -- In the room, or in its place: also while it is made again around him, and on arrival before its floor answered.
    local j = self.job
    local id = self.inside or (j and (j.resumed or j.phase == "floor") and j.id) or nil
    if id then
        local s, row = self.shells[id], row_of(self.rows or {}, id)
        local door = (s and s.door) or (j and j.door) or (row and row.home)
        if door then pcall(T.move, door.x, door.y, door.z, door.heading + math.pi) end
        self.inside = nil
    end
    self.job, self.catch = nil, nil
    pcall(T.hold, false)
    self:_curtain(0)
    local ids = {}
    for id in pairs(self.shells) do ids[#ids + 1] = id end
    local gone = 0
    for _, id in ipairs(ids) do gone = gone + self:_wipe(id) end
    if self.o.late and (#self.late > 0 or gone > Claims.FEW) then
        local list = {}
        for i = math.max(1, #self.late - R.NOTED + 1), #self.late do
            local w = self.late[i]
            list[#list + 1] = { m = w.model, x = w.x, y = w.y, z = w.z, l = w.lift }
        end
        if gone > Claims.FEW then list[#list + 1] = { gone = gone } end
        pcall(self.o.late.set, list)
    end
end

return R
