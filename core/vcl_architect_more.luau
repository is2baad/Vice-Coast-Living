-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Functions of vcl_architect that are seldom asked for: in memory only while they are used, and a minute after (vcl_memory). Nothing is kept here.

local A = require("vcl_architect")
local abs = math.abs
local own = require("vcl_architect")._own
local cm, index_of, door_number, check_digit, sum_wall, bump = own.cm, own.index_of, own.door_number, own.check_digit, own.sum_wall, own.bump
local Page = {}

-- Floor area, in square metres, of a closed outline given as points { { x, y }, ... } (shoelace).
function Page.area(points)
    local s = 0
    for i = 1, #points do
        local a, b = points[i], points[i % #points + 1]
        s = s + a[1] * b[2] - b[1] * a[2]
    end
    return abs(s) / 2
end
local function door_text(o)
    local d = A.door(o.door)
    if not d then return "" end
    local number = door_number(d.model)
    local flags = (index_of(A.HINGES, d.hinge) - 1) + 2 * (index_of(A.SWINGS, d.swing) - 1) + (d.open and 6 or 0)
    return string.format(".0%02d%02d%d", number, flags, check_digit(number, flags, cm(o.at), cm(o.width)))
end
-- bare: without the doors (what tells two walls apart).
local function wall_text(w, bare)
    local t = { cm(w.x1), cm(w.y1), cm(w.x2), cm(w.y2), cm(w.z or 0), w.style }
    for _, o in ipairs(w.openings or {}) do
        t[#t + 1] = cm(o.at)
        t[#t + 1] = cm(o.width) .. (bare and "" or door_text(o))
    end
    return table.concat(t, ",")
end
-- doc = { props = { [id] = { walls = { ... } } } } -> text, checksum
function Page.encode(doc)
    local ids = {}
    for id, p in pairs(doc.props) do
        if #p.walls > 0 then ids[#ids + 1] = id end
    end
    table.sort(ids)
    local lines, sum = {}, 7
    for _, id in ipairs(ids) do
        if id:find("[%c|;]") then return nil, "bad_id" end
        local parts = {}
        for i, w in ipairs(doc.props[id].walls) do
            parts[i] = wall_text(w)
            sum = sum_wall(w, sum)
        end
        lines[#lines + 1] = id .. "\t" .. table.concat(parts, ";")
    end
    return table.concat(lines, "\n"), sum
end
-- Why nothing can be changed right now (nil when a change is possible).
function Page.blocked(self, id)
    if self.status ~= "ok" then return self.status end
    if not self.frames(id) then return "no_frame" end
    if not self.owned(id) then return "not_owned" end
    return nil
end
function Page.usage(self)
    local text = A.encode(self.doc)
    return text and #text or 0, A.BYTES
end
-- Replaces ALL the walls of a property, as one step that :revert(id) takes back. Walls are checked first:
-- one bad wall refuses the whole list and nothing changes. Identical walls are kept once.
-- Returns the number kept and the number of repeats left out, or nil and a code.
function Page.set_walls(self, id, list)
    local why = self:blocked(id)
    if why then return nil, why end
    local walls, seen, repeats = {}, {}, 0
    for _, w in ipairs(list) do
        local ok, code = A.check(w)
        if not ok then return nil, code end
        local n = A.normalize(w)
        local key = wall_text(n, true)
        if seen[key] then
            repeats = repeats + 1
            for i, o in ipairs(n.openings) do seen[key].openings[i].door = o.door or seen[key].openings[i].door end
        else
            seen[key] = n
            walls[#walls + 1] = n
        end
    end
    if #walls > A.MAX_WALLS then return nil, "limit" end
    local old = self.doc.props[id]
    self.doc.props[id] = { walls = walls }
    local text, code = A.encode(self.doc)
    if not text or #text > A.BYTES then
        self.doc.props[id] = old
        return nil, text and "too_large" or code
    end
    self.before[id] = old and old.walls or {}
    self.dirty = true
    bump(self, id)
    self.log("VCL|ARCH|SET|" .. id .. "|walls=" .. #walls .. "|repeats=" .. repeats .. "|bytes=" .. #text)
    return #walls, repeats
end
function Page.add(self, id, w)
    local list = self:walls(id)
    list[#list + 1] = w
    return self:set_walls(id, list)
end
function Page.remove(self, id, index)
    local list = self:walls(id)
    if not list[index] then return nil, "no_wall" end
    table.remove(list, index)
    return self:set_walls(id, list)
end
function Page.clear(self, id) return self:set_walls(id, {}) end
-- The finish (letter of A.STYLES) most walls of a home have, or nil when it has no wall.
function Page.finish(self, id)
    local count, best, n = {}, nil, 0
    for _, w in ipairs(self:walls(id)) do
        count[w.style] = (count[w.style] or 0) + 1
        if count[w.style] > n then best, n = w.style, count[w.style] end
    end
    return best
end
-- Gives every wall of a home the same finish, as one step that :revert(id) takes back.
-- The short panel has no "a" variant: where a wall needs it, the game model falls back to its first variant.
-- Returns the number of walls, or nil and a code ("bad_style", "none", or a code of :set_walls).
function Page.restyle(self, id, style)
    if type(style) ~= "string" or #style ~= 1 or not A.STYLES:find(style, 1, true) then return nil, "bad_style" end
    local list = self:walls(id)
    if #list == 0 then return nil, "none" end
    for _, w in ipairs(list) do w.style = style end
    return self:set_walls(id, list)
end
function Page.revert(self, id)
    local old = self.before[id]
    if not old then return nil, "nothing" end
    local n, code = self:set_walls(id, old)
    if n then self.before[id] = nil end
    return n, code
end
function Page.get(self, id, uid)
    for _, it in ipairs(self:list(id)) do
        if it.uid == uid then return it end
    end
    return nil
end
-- Properties that hold walls in this save.
function Page.built(self)
    local out = {}
    for id, p in pairs(self.doc.props) do
        if #p.walls > 0 then out[#out + 1] = id end
    end
    table.sort(out)
    return out
end

return require("vcl_memory").page("vcl_architect_more", Page)
