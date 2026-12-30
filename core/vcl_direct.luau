-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL Interiors edit mode. Two views:
--   "locked"  the view stands still and a pointer moves over it; click a piece to carry it, pull one of the three
--             arrows of the selected piece to move it along one axis, hold the look button to turn the view;
--             the camera keys fly the view through the home (walls do not stop it) while the player's body
--             stays where it stood;
--   "aim"     the view is free and the crosshair in the middle of the screen is the pointer.
-- Hold the button on a piece to carry it (what stands on it comes along, and with the height key held its chairs too), release to
-- put it down; turn it, nudge it, change its colour, place another one like it, remove it, undo, redo.
-- Logic only: the game is reached through `world` (camera and ray); carrying is the placement editor's job.
-- VISE gives scripts the mouse buttons but neither a pointer position nor the wheel. Measured in game on
-- 23 Dec 2026: while a script camera is shown, the game's own camera keeps turning with the mouse. The pointer is
-- moved by that turn, frame after frame.
-- Common subset of Luau and Lua 5.1. Tested outside the game.

local G = require("vcl_geometry")
local P = require("vcl_memory").spare("vcl_placement")
local Full = require("vcl_home_full")

local D = {}
D.__index = D

D.REACH = 12            -- metres the aim ray goes
D.SLACK = 0.35          -- a piece may be this much farther than the first thing the game's ray hits
D.TOO_NEAR = 0.45         -- m: a piece nearer than this fills the view (the eye flew into it): not the one he means
D.THIN = 0.06           -- half size given to a flat piece (a rug) so that it can be aimed at
D.AWAY = 1.5            -- seconds outside the home before the mode closes
D.BUTTONS = { "confirm", "cancel", "options", "catalog", "delete", "undo", "redo", "look", "left", "right", "up", "down", "raise", "lower",
    "another", "turn_step", "magnet", "face" }
D.HELD = { "left", "right", "up", "down", "raise", "lower" }                    -- those that act again and again while held
D.NUDGES = { left = "left", right = "right", up = "forward", down = "back" }      -- with the height key held: a step instead
D.FLY = 3.2             -- metres a second the free camera flies
D.ROAM = 25             -- never farther than this from where the view was locked (metres)
D.SCREEN = 540          -- half the height of the screen, in pointer units (the screen is 1080 high)
D.SPEED = 1             -- pointer travel for one radian of mouse turn, in focal lengths (1: as the world would slide)
D.PITCH_MAX = 1.45      -- how far the locked view may look up or down (radians)
D.HANDLE = 18           -- how near an arrow the pointer must be to take it (pointer units)
D.HANDLE_FROM = 0.3     -- the part of an arrow nearest the piece belongs to the piece, not to the arrow
D.NEAR = 0.05           -- nothing nearer than this in front of the view is drawn (metres)
D.EDGE = 0.7            -- the hidden camera is brought back level beyond this pitch (it stops near 1 radian)
D.REPEAT_AFTER, D.REPEAT_EVERY = 0.35, 0.1

-- opts: interiors, runtime, editor, world { camera, ray }, catalog { def(model) }, where() -> property id or nil,
--       notify(text), log, frames(id) -> { heading } (the home's own axes, for the arrows), locked() -> boolean
-- For the locked view, world also gives: view_lock() -> ok, view_set(pitch, yaw), view_hold(dt), view_unlock(),
-- view_move(x, y, z) -> ok (optional: the free camera), player_hold(on) (optional: the body stays put),
-- look() -> pitch, yaw of the game's own camera, screen() -> aspect, vertical field of view (radians),
-- recenter() (optional).
-- key(action) -> what the player presses for it (optional) ; stick() -> right, forward, -1..1 (optional): the pad's left stick, which
-- flies the locked view too.
function D.new(opts, into)
    local self = setmetatable(into or {}, D)
    self.interiors, self.runtime, self.editor, self.world = opts.interiors, opts.runtime, opts.editor, opts.world
    self.catalog, self.where = opts.catalog, opts.where
    self.notify = opts.notify or function() end
    self.log = opts.log or function() end
    self.frames, self.want_lock, self.stick = opts.frames, opts.locked, opts.stick
    self.key = opts.key or function(a) return a == "undo" and "Ctrl+Z" or a == "another" and "B" or a end
    self.id, self.aim, self.prev, self.carrying, self.away, self.pressed = nil, nil, {}, false, 0, {}
    self.lock, self.sel, self.drag, self.hot, self.held = nil, nil, nil, nil, {}
    return self
end

function D:locked() return self.lock ~= nil end

function D:active() return self.id ~= nil end

-- Buttons held when the mode opens (the Enter that chose it) must be released before they count.
function D:start(id, down)
    if self.id == id then return true end
    self:stop("replaced")
    self.id, self.aim, self.carrying, self.away, self.prev = id, nil, false, 0, {}
    self.sel, self.drag, self.hot, self.held, self.boxes = nil, nil, nil, {}, nil
    for _, b in ipairs(D.BUTTONS) do self.prev[b] = down ~= nil and down(b) == true end
    local w = self.world
    if self.want_lock ~= nil and self.want_lock() == true and w.view_lock and w.look and w.screen then
        local x, y, z, pitch, yaw = w.camera()
        if x and w.view_lock() == true then
            local aspect, fov = w.screen()
            aspect, fov = tonumber(aspect) or 16 / 9, tonumber(fov) or math.rad(50)
            local lp, ly = w.look()
            self.lock = { x = x, y = y, z = z, pitch = pitch, yaw = yaw, px = 0, py = 0, lp = lp, ly = ly,
                x0 = x, y0 = y, z0 = z, flown = 0,
                f = D.SCREEN / math.tan(fov / 2), hw = D.SCREEN * aspect, hh = D.SCREEN, skip = 0, tries = 0 }
            self.editor.view = function() return self:view() end
            if w.player_hold then
                self.owed = nil
                pcall(w.player_hold, true)
            end
        end
    end
    self.log("VCL|INT|DIRECT|start|" .. tostring(id) .. "|view=" .. (self.lock and "locked" or "aim"))
    return true
end

-- Whatever breaks on the way, the view and the player's body are given back: each on its own, the body again and again until the
-- game takes it (D:give_back, called every tick).
function D:stop(why)
    if not self.id then return end
    local L, w = self.lock, self.world
    self.id, self.aim, self.carrying = nil, nil, false
    self.lock, self.sel, self.drag, self.hot, self.boxes = nil, nil, nil, nil, nil
    pcall(self.runtime.highlight, self.runtime, nil)
    self.log("VCL|INT|DIRECT|stop|" .. tostring(why or "player"))
    if L then
        self.editor.view = nil
        if w.view_unlock then pcall(w.view_unlock) end
        if w.player_hold then
            self.owed = 200
            self:give_back()
        end
        if L.flown > 0.5 then self.log(string.format("VCL|INT|DIRECT|flown|%.1f", L.flown)) end
    end
end

function D:give_back()
    if not self.owed then return end
    self.owed = self.owed - 1
    local ok, done = pcall(self.world.player_hold, false)
    if ok and done ~= false or self.owed <= 0 then
        if self.owed <= 0 then self.log("VCL|INT|DIRECT|hold|the game does not take it back") end
        self.owed = nil
    end
end

-- The three directions of a view: where it looks, its right and its up. A yaw of 0 looks along +Y.
local function basis(pitch, yaw)
    local fx, fy, fz = G.forward(pitch, yaw)
    local rx, ry = math.cos(yaw), math.sin(yaw)
    return fx, fy, fz, rx, ry, 0, ry * fz, -rx * fz, rx * fy - ry * fx
end

-- The line the pointer shows: from the eye, through the pointer. In the free view, straight ahead.
function D:ray()
    local L = self.lock
    if not L then
        local cx, cy, cz, pitch, yaw = self.world.camera()
        if not cx then return nil end
        local dx, dy, dz = G.forward(pitch, yaw)
        return cx, cy, cz, dx, dy, dz
    end
    local fx, fy, fz, rx, ry, rz, ux, uy, uz = basis(L.pitch, L.yaw)
    local dx, dy, dz = fx * L.f + rx * L.px - ux * L.py, fy * L.f + ry * L.px - uy * L.py, fz * L.f + rz * L.px - uz * L.py
    local n = math.sqrt(dx * dx + dy * dy + dz * dz)
    return L.x, L.y, L.z, dx / n, dy / n, dz / n
end

-- The same line as a camera (position, pitch, yaw): what the placement editor aims with while the view is locked.
function D:view()
    local x, y, z, dx, dy, dz = self:ray()
    if not x then return nil end
    return x, y, z, math.asin(math.max(-1, math.min(1, dz))), math.atan2(-dx, dy)
end

-- Where a point of the world is on the locked view, in pointer units from the middle (right, down); nil behind it.
function D:project(x, y, z)
    local L = self.lock
    if not L then return nil end
    local fx, fy, fz, rx, ry, rz, ux, uy, uz = basis(L.pitch, L.yaw)
    local px, py, pz = x - L.x, y - L.y, z - L.z
    local depth = px * fx + py * fy + pz * fz
    if depth < D.NEAR then return nil end
    return (px * rx + py * ry + pz * rz) / depth * L.f, -(px * ux + py * uy + pz * uz) / depth * L.f
end

-- The same for whatever view is on screen, the free one included: for the lines drawn on the floor. f: focal length, in pointer
-- units ; the caller asks for it once a frame (D:eye). Returns nil behind the view.
function D:eye()
    local E = self.eye_
    if not E then
        E = {}
        self.eye_ = E
    end
    local L, w = self.lock, self.world
    if L then
        E.x, E.y, E.z, E.pitch, E.yaw, E.f = L.x, L.y, L.z, L.pitch, L.yaw, L.f
    else
        local x, y, z, pitch, yaw = w.camera()
        if not x or not w.screen then return nil end
        local _, fov = w.screen()
        E.x, E.y, E.z, E.pitch, E.yaw, E.f = x, y, z, pitch, yaw, D.SCREEN / math.tan((tonumber(fov) or math.rad(50)) / 2)
    end
    E.fx, E.fy, E.fz, E.rx, E.ry, E.rz, E.ux, E.uy, E.uz = basis(E.pitch, E.yaw)
    return E
end
-- A segment of the world on that view: x1, y1, x2, y2 from the middle of the screen, cut where it passes behind the eye ; nil when
-- all of it is behind.
function D.segment(E, ax, ay, az, bx, by, bz)
    local px, py, pz, qx, qy, qz = ax - E.x, ay - E.y, az - E.z, bx - E.x, by - E.y, bz - E.z
    local da, db = px * E.fx + py * E.fy + pz * E.fz, qx * E.fx + qy * E.fy + qz * E.fz
    local near = 0.15
    if da < near and db < near then return nil end
    if da < near or db < near then
        local t = (near - da) / (db - da)
        local mx, my, mz = px + (qx - px) * t, py + (qy - py) * t, pz + (qz - pz) * t
        if da < near then px, py, pz, da = mx, my, mz, near else qx, qy, qz, db = mx, my, mz, near end
    end
    local x1, y1 = (px * E.rx + py * E.ry + pz * E.rz) / da * E.f, -(px * E.ux + py * E.uy + pz * E.uz) / da * E.f
    local x2, y2 = (qx * E.rx + qy * E.ry + qz * E.rz) / db * E.f, -(qx * E.ux + qy * E.uy + qz * E.uz) / db * E.f
    -- only the part on the screen (and a little round it)
    local t0, t1 = 0, 1
    for k = 1, 2 do
        local o, v, most = k == 1 and x1 or y1, k == 1 and x2 - x1 or y2 - y1, k == 1 and 1300 or 600
        if math.abs(v) < 1e-6 then
            if math.abs(o) > most then return nil end
        else
            local a, b = (-most - o) / v, (most - o) / v
            if a > b then a, b = b, a end
            t0, t1 = math.max(t0, a), math.min(t1, b)
        end
    end
    if t0 >= t1 then return nil end
    return x1 + (x2 - x1) * t0, y1 + (y2 - y1) * t0, x1 + (x2 - x1) * t1, y1 + (y2 - y1) * t1
end

local function box_of(self, it)
    local def = self.catalog and self.catalog.def(it.model)
    return def and def.bb_min or { -0.5, -0.5, 0 }, def and def.bb_max or { 0.5, 0.5, 1 }, P.name(def, it.model)
end

-- The arrows of the selected piece: along the two directions of the home's walls and upwards. Each one:
-- { axis, ox, oy, oz (where it starts), dx, dy, dz (its direction), len, ax, ay, bx, by (on screen) }.
function D:gizmo()
    local L = self.lock
    if not L or not self.sel or not self.id then return {} end
    local it = self.interiors:get(self.id, self.sel)
    if not it then return {} end
    local lo, hi = box_of(self, it)
    local box = G.footprint(lo, hi, it.x, it.y, it.z, it.h)
    local ox, oy, oz = box.x, box.y, box.zmin + math.min((box.zmax - box.zmin) / 2, 0.6)
    local frame = self.frames and self.frames(self.id)
    local base = frame and frame.heading or 0
    local len = math.max(0.6, math.min(1.6, math.max(box.hx, box.hy) + 0.45))
    local out = {}
    for _, a in ipairs({ { "x", math.cos(base), math.sin(base), 0 }, { "y", -math.sin(base), math.cos(base), 0 }, { "z", 0, 0, 1 } }) do
        local ax, ay = self:project(ox, oy, oz)
        local bx, by = self:project(ox + a[2] * len, oy + a[3] * len, oz + a[4] * len)
        if ax and bx then
            out[#out + 1] = { axis = a[1], ox = ox, oy = oy, oz = oz, dx = a[2], dy = a[3], dz = a[4], len = len, ax = ax, ay = ay, bx = bx, by = by }
        end
    end
    return out
end

-- The arrow under the pointer, or nil.
function D:handle()
    local L = self.lock
    if not L then return nil end
    local best, bd = nil, D.HANDLE
    for _, g in ipairs(self:gizmo()) do
        local vx, vy = g.bx - g.ax, g.by - g.ay
        local n2 = vx * vx + vy * vy
        if n2 > 1 then
            local u = ((L.px - g.ax) * vx + (L.py - g.ay) * vy) / n2
            u = math.max(D.HANDLE_FROM, math.min(1, u))
            local d = math.sqrt((L.px - g.ax - vx * u) ^ 2 + (L.py - g.ay - vy * u) ^ 2)
            if d <= bd then best, bd = g, d end
        end
    end
    return best
end

-- How far along an arrow the pointer is (metres from the start of the arrow). The pointer's line is cut by the
-- plane that holds the arrow and faces the view: pointing beside the arrow then counts as pointing at the nearest
-- point of it, whichever way the arrow goes on screen. nil when the view looks straight down the arrow.
local function along(self, g)
    local cx, cy, cz, dx, dy, dz = self:ray()
    if not cx then return nil end
    local vx, vy, vz = g.ox - cx, g.oy - cy, g.oz - cz
    local k = vx * g.dx + vy * g.dy + vz * g.dz
    local nx, ny, nz = vx - k * g.dx, vy - k * g.dy, vz - k * g.dz
    local nn = math.sqrt(nx * nx + ny * ny + nz * nz)
    if nn < 1e-4 then return nil end
    local den = (dx * nx + dy * ny + dz * nz) / nn
    if math.abs(den) < 0.02 then return nil end
    local t = (vx * nx + vy * ny + vz * nz) / nn / den
    if t <= 0 then return nil end
    return (cx + dx * t - g.ox) * g.dx + (cy + dy * t - g.oy) * g.dy + (cz + dz * t - g.oz) * g.dz
end

-- An angle brought back between -pi and pi (a turn through the back counts as the short way round).
local function wrap(a)
    a = a % (2 * math.pi)
    if a > math.pi then a = a - 2 * math.pi end
    return a
end

-- The mouse: it turns the game's own (hidden) camera; that turn moves the pointer, or the view while the look
-- button is held.
local function follow_mouse(self, dt, down, still)
    local L, w = self.lock, self.world
    if w.view_hold then pcall(w.view_hold, dt) end
    local lp, ly = w.look()
    if not lp then return end
    local dp, dy = lp - L.lp, wrap(ly - L.ly)
    L.lp, L.ly = lp, ly
    if L.skip > 0 then
        L.skip = L.skip - 1         -- the hidden camera was just put back level: that jump is not the mouse
        return
    end
    if still then return end
    if down("look") then
        L.yaw = G.norm(L.yaw + dy)
        L.pitch = math.max(-D.PITCH_MAX, math.min(D.PITCH_MAX, L.pitch + dp))
        if w.view_set then pcall(w.view_set, L.pitch, L.yaw) end
    else
        L.px = math.max(-L.hw, math.min(L.hw, L.px - dy * L.f * D.SPEED))
        L.py = math.max(-L.hh, math.min(L.hh, L.py - dp * L.f * D.SPEED))
    end
    -- The hidden camera stops turning near 1 radian up or down: put it back level before it gets there. Given up
    -- after three tries without effect (the pointer then stops at that height until the mouse comes back).
    if math.abs(lp) > D.EDGE and w.recenter and L.tries < 3 then
        if L.asked and math.abs(lp) >= math.abs(L.asked) - 0.05 then L.tries = L.tries + 1 else L.tries = 0 end
        L.asked = lp
        pcall(w.recenter)
        L.skip = 2
    elseif math.abs(lp) <= D.EDGE then
        L.asked = nil
    end
end

-- The free camera: the camera keys fly the locked view the way it looks (and sideways, and straight up or down).
-- Walls do not stop it; it never goes farther than D.ROAM from where the view was locked.
local function fly(self, dt, down)
    local L, w = self.lock, self.world
    if not w.view_move then return end
    local f = (down("cam_forward") and 1 or 0) - (down("cam_back") and 1 or 0)
    local r = (down("cam_right") and 1 or 0) - (down("cam_left") and 1 or 0)
    local u = (down("cam_up") and 1 or 0) - (down("cam_down") and 1 or 0)
    if self.stick then
        local sr, sf = self.stick()
        r, f = r + (sr or 0), f + (sf or 0)
    end
    if f == 0 and r == 0 and u == 0 then return end
    local fx, fy, fz, rx, ry = basis(L.pitch, L.yaw)
    local dx, dy, dz = fx * f + rx * r, fy * f + ry * r, fz * f + u
    local len = math.sqrt(dx * dx + dy * dy + dz * dz)
    if len < 1e-6 then return end
    local step = D.FLY * dt / math.max(1, len)          -- (a stick pushed halfway: slower)
    local x, y, z = L.x + dx * step, L.y + dy * step, L.z + dz * step
    local ox, oy, oz = x - L.x0, y - L.y0, z - L.z0
    local far = math.sqrt(ox * ox + oy * oy + oz * oz)
    if far > D.ROAM then
        local k = D.ROAM / far
        x, y, z = L.x0 + ox * k, L.y0 + oy * k, L.z0 + oz * k
    end
    local ok, moved = pcall(w.view_move, x, y, z)
    if ok and moved ~= false then
        L.flown = L.flown + math.sqrt((x - L.x) ^ 2 + (y - L.y) ^ 2 + (z - L.z) ^ 2)
        L.x, L.y, L.z = x, y, z
    end
end

-- Puts down what the editor holds. A refused spot sends the piece back where it was.
local function put_down(self)
    self.editor:confirm()
    if self.editor:active() then
        local s = self.editor:status()
        self.editor:cancel("refused")
        self.notify((s and s.message or "Not here.") .. " The piece went back to its place.")
    end
end

-- Distance along a ray to an oriented box { x, y, hx, hy, heading, zmin, zmax }, or nil. (dx, dy, dz) has length 1.
-- Asked for every piece of the home at every tick: no table is made.
local function slab(o, d, half, t0, t1)
    if math.abs(d) < 1e-9 then
        if math.abs(o) > half then return 1, 0 end
        return t0, t1
    end
    local a, e = (-half - o) / d, (half - o) / d
    if a > e then a, e = e, a end
    return a > t0 and a or t0, e < t1 and e or t1
end
function D.hit_box(ox, oy, oz, dx, dy, dz, b)
    local c, s = math.cos(b.heading or 0), math.sin(b.heading or 0)
    local px, py = ox - b.x, oy - b.y
    local t0, t1 = slab(px * c + py * s, dx * c + dy * s, math.max(b.hx, D.THIN), 0, math.huge)
    if t0 > t1 then return nil end
    t0, t1 = slab(-px * s + py * c, -dx * s + dy * c, math.max(b.hy, D.THIN), t0, t1)
    if t0 > t1 then return nil end
    t0, t1 = slab(oz - (b.zmin + b.zmax) / 2, dz, math.max((b.zmax - b.zmin) / 2, D.THIN), t0, t1)
    return t0 <= t1 and t0 or nil
end

-- The pieces of the home with their boxes: made again only when the furniture changes.
local function pieces(self)
    local version = self.interiors:version(self.id)
    if self.boxes and self.boxes_at == version then return self.boxes end
    local out = {}
    for i, it in ipairs(self.interiors:list(self.id)) do
        local lo, hi = box_of(self, it)
        out[i] = { uid = it.uid, model = it.model, box = G.footprint(lo, hi, it.x, it.y, it.z, it.h) }
    end
    self.boxes, self.boxes_at = out, version
    return out
end

-- The piece under the crosshair: the nearest one the view line crosses, not hidden behind a wall. nil when none.
function D:pick()
    local cx, cy, cz, dx, dy, dz = self:ray()
    if not cx then return nil end
    local hx, hy, hz = self.world.ray(cx, cy, cz, cx + dx * D.REACH, cy + dy * D.REACH, cz + dz * D.REACH)
    local limit = hx and (G.distance(cx, cy, cz, hx, hy, hz) + D.SLACK) or D.REACH
    local best, bd = nil, limit
    for _, p in ipairs(pieces(self)) do
        local d = D.hit_box(cx, cy, cz, dx, dy, dz, p.box)
        if d and d >= D.TOO_NEAR and d <= bd then best, bd = p, d end
    end
    if not best then return nil end
    if not best.name then
        local def = self.catalog and self.catalog.def(best.model)
        best.name = P.name(def, best.model)
    end
    best.distance = bd
    return best
end

-- A step of the history in words. told: see vcl_interiors ; name: of its model.
function D.step_text(told, name, label)
    if not told then return tostring(label or "") end
    local k = told.kind
    if k == "add" then return name .. " placed" elseif k == "remove" then return name .. " removed"
    elseif k == "move" then return name .. (told.turned and " turned" or " moved") elseif k == "swap" then return name .. " changed"
    elseif k == "many" then return name .. " moved with " .. (told.n - 1) .. (told.n == 2 and " piece" or " pieces")
    elseif k == "clear" then return "all the furniture removed" end
    return "furniture brought in"
end
-- Takes back (or does again) the last step and says which one it was, and how many are left.
function D.history(interiors, id, redo, name_of)
    local can
    if redo then can = interiors:can_redo(id) else can = interiors:can_undo(id) end
    if not can then return nil, redo and "Nothing to redo." or "Nothing to undo." end
    local label, code, told
    if redo then label, code, told = interiors:redo() else label, code, told = interiors:undo() end
    if not label then
        return nil, code == "storage_full" and "No room left in the save for this step: remove a piece first."
            or "This did not work. Nothing changed. Try again in a moment.", code
    end
    local left = select(redo and 2 or 1, interiors:steps(id))
    return true, (redo and "Redone: " or "Undone: ") .. D.step_text(told, told and told.model and name_of(told.model) or "", label) .. "."
        .. (left > 0 and "  " .. left .. " more." or "")
end

-- One tick. `down(button)` says whether a button is held; `busy` is true while a menu has the keys or while the
-- placement editor already took this tick's keys; `menu` is true while a menu is open (the pointer then stands
-- still). Returns "menu" when the player asks for the furnishing menu.
function D:tick(dt, down, busy, menu)
    if not self.id then return nil end
    local id = self.id
    if self.interiors:blocked(id) then self:stop("blocked") return nil end
    if self.lock then
        follow_mouse(self, dt, down, menu == true)
        if menu ~= true then fly(self, dt, down) end
    end
    if self.where then
        if self.where() == id then self.away = 0 else self.away = self.away + dt end
        -- With a piece in hand too, once the view is locked: he was taken elsewhere (another save, the hospital), and the leash of the
        -- piece is measured from the view, which stays (seen in game, 30 Dec 2026). Walking around with a piece, the leash is enough.
        if self.away > D.AWAY and (self.lock or not self.editor:active()) then
            if self.editor:active() then self.editor:cancel("left") end
            self:stop("left")
            self.notify("Edit mode closed: you left the home.")
            return nil
        end
    end
    local editing = self.editor:active()
    if self.sel and not self.interiors:get(id, self.sel) then self.sel = nil end

    -- Pulling an arrow: the piece slides along it with the pointer, and is put down when the button is released.
    if self.drag then
        local g = self.drag
        if not editing then
            self.drag = nil
        elseif not down("confirm") then
            self.drag = nil
            put_down(self)
        else
            local u = along(self, g)
            if u then
                local m = u - g.u0
                self.editor:shift(g.from.x + g.dx * m, g.from.y + g.dy * m, g.from.z + g.dz * m)
            end
        end
    end

    -- Carrying: put the piece down when the button is released.
    if self.carrying then
        if not editing then
            self.carrying = false
        elseif not down("confirm") then
            self.carrying = false
            put_down(self)
        end
    end

    local pressed = self.pressed        -- (one table, always the same: this runs at every frame)
    for _, b in ipairs(D.BUTTONS) do
        local now = down(b) == true
        pressed[b] = now and not self.prev[b]
        self.prev[b] = now
    end
    if editing or busy or self.editor:active() then
        self.runtime:highlight(nil)
        self.aim, self.hot = nil, nil
        return nil
    end

    self.aim = self:pick()
    self.hot = self:handle()
    self.runtime:highlight(id, (not self.hot and self.aim) and self.aim.uid or nil)

    -- In the locked view the look button (right click) turns the view: it does not close the mode.
    if pressed.cancel and not (self.lock and down("look")) then
        self:stop("player")
        self.notify("Edit mode closed. To open it again: O, Furnishing, Edit mode.")
        return nil
    end
    if pressed.options then return "menu" end
    if pressed.catalog then return "catalog" end
    if pressed.undo or pressed.redo then
        local _, text = D.history(self.interiors, id, not pressed.undo, function(m)
            return P.name(self.catalog and self.catalog.def(m), m)
        end)
        self.notify(text)
        return nil
    end
    -- Remove: the piece under the pointer, else the selected one.
    local target = self.aim
    if not target and self.sel then
        local it = self.interiors:get(id, self.sel)
        if it then
            local _, _, name = box_of(self, it)
            target = { uid = it.uid, model = it.model, name = name }
        end
    end
    if target and pressed.delete then
        self.runtime:highlight(nil)
        local ok, code = self.interiors:remove(id, target.uid)
        self.log("VCL|INT|DIRECT|remove|" .. id .. "|" .. tostring(target.model) .. "|" .. tostring(ok or code))
        self.notify(ok and (target.name .. " removed. " .. self.key("undo") .. " puts it back.") or "This piece could not be removed. Try again in a moment.")
        if ok and self.sel == target.uid then self.sel = nil end
        self.aim, self.hot = nil, nil
        return nil
    end

    local function refuse(code)
        self.notify(code == "not_loaded" and "This piece is still appearing. Try again in a moment." or code == "kept" and "This piece is kept but not shown: this home is full. Remove something first." or "This piece cannot be moved right now. Try again in a moment.")
    end

    -- One more like the piece under the pointer, the selected one, or the last one placed.
    if pressed.another then
        local like = target and self.interiors:get(id, target.uid)
        local model = like and like.model or self.last
        if not model then
            self.notify("Point at a piece first: you get another one like it.")
            return nil
        end
        self.runtime:highlight(nil)
        local ok, code = self.editor:begin_new(id, model, like and { h = like.h, flags = like.flags } or nil)
        if not ok then self.notify(code == "limit" and Full.text(self.interiors:count(id)) or "Not possible right now. Try again in a moment.") end
        return nil
    end
    if pressed.turn_step then
        self.editor:setting(down("height") and "step" or "turn_step")
        self.notify(self.editor:setting_text(down("height") and "step" or "turn_step"))
        return nil
    end

    -- The selected piece by the keys, again and again while held: turn it, or with the height key held move it by one step ; up and
    -- down: raise, lower ; in the locked view the up and down arrows give it its other colours.
    if self.sel then
        local small = down("height") == true
        for _, b in ipairs(D.HELD) do
            local act = b == "raise" and "up" or b == "lower" and "down" or small and D.NUDGES[b]
                or b == "left" and "rot_left" or b == "right" and "rot_right" or "variant"
            local fire = pressed[b]
            if down(b) then
                self.held[b] = (self.held[b] or 0) + dt
                if self.held[b] >= D.REPEAT_AFTER and act ~= "variant" then
                    self.held[b] = D.REPEAT_AFTER - D.REPEAT_EVERY
                    fire = true
                end
            else
                self.held[b] = nil
            end
            if fire and act == "variant" then
                self:recolour(self.sel, b == "down")
                return nil
            elseif fire then
                local ok, code = self.editor:begin_edit(id, self.sel, { merge = b == "left" and act == "rot_left" and "turn" or b == "right" and act == "rot_right" and "turn" or "nudge", with = "on" })
                if ok then
                    self.editor:act(act)
                    put_down(self)
                else
                    refuse(code)
                end
                return nil
            end
        end
    end

    if pressed.confirm then
        if self.hot then
            -- an arrow of the selected piece: slide along it
            local g = self.hot
            local it = self.interiors:get(id, self.sel)
            local ok, code = self.editor:begin_edit(id, self.sel, { with = "on" })
            if ok and it then
                g.from = { x = it.x, y = it.y, z = it.z }
                g.u0 = along(self, g) or 0
                self.drag = g
                self.log("VCL|INT|DIRECT|axis|" .. id .. "|" .. tostring(it.model) .. "|" .. g.axis)
            elseif not ok then
                refuse(code)
            end
        elseif self.aim then
            self.runtime:highlight(nil)
            self.sel = self.aim.uid
            local around = down("height") == true
            local ok, code = self.editor:begin_edit(id, self.aim.uid, { carry = true, with = around and "around" or "on" })
            if ok then
                self.carrying = true
                self.editor.t.wait_height = around or nil       -- the same key means "height" once a piece is held: not before it is let go
            else
                refuse(code)
            end
        else
            self.sel = nil      -- a click on nothing lets go of the selection
        end
    end
    return nil
end

-- The next colour (or finish) of a piece, in its place.
function D:recolour(uid, back)
    local it = self.interiors:get(self.id, uid)
    local other = it and self.catalog and self.catalog.next_variant and self.catalog.next_variant(it.model, back)
    if not other or other == it.model then
        self.notify("This piece has one colour only.")
        return nil
    end
    return self:replace(uid, other)
end

-- Another model in the place of a piece: the same spot, the same turn, standing at the same height. Returns its new uid.
function D:replace(uid, model)
    local id = self.id
    local new, code = D.swap(self.interiors, self.catalog, id, uid, model)
    if not new then
        self.notify(code == "same_spot" and "The same piece is already there. Shift it a little."
            or code == "storage_full" and "No room left in the save for furniture: remove a piece first."
            or "This did not work. Nothing changed. Try again in a moment.")
        return nil
    end
    self.log("VCL|INT|DIRECT|swap|" .. tostring(id) .. "|" .. tostring(model))
    if self.sel == uid or self.sel == nil then self.sel = new end
    return new
end
function D.swap(interiors, catalog, id, uid, model)
    local it = interiors:get(id, uid)
    if not it then return nil, "unknown_item" end
    local a, b = catalog.def(it.model), catalog.def(model)
    local z = it.z
    if a and b and a.bb_min and b.bb_min then z = it.z + a.bb_min[3] - b.bb_min[3] end
    return interiors:replace(id, uid, model, z)
end

-- What the screen shows in edit mode.
function D:status()
    if not self.id then return nil end
    local s = { id = self.id, aim = self.aim, count = self.interiors:count(self.id),
        can_undo = self.interiors:can_undo(self.id) == true, can_redo = self.interiors:can_redo(self.id) == true,
        locked = self.lock ~= nil }
    if self.sel then
        local it = self.interiors:get(self.id, self.sel)
        if it then
            local _, _, name = box_of(self, it)
            s.selected = { uid = it.uid, model = it.model, name = name }
        end
    end
    if self.lock then
        s.px, s.py = self.lock.px, self.lock.py
        s.fly = self.world.view_move ~= nil
        s.hot = self.hot and self.hot.axis or nil
        s.drag = self.drag and self.drag.axis or nil
        s.gizmo = (self.editor:active() and not self.drag) and {} or self:gizmo()
    end
    return s
end

return require("vcl_memory").page("vcl_direct", D)
