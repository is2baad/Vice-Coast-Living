-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The shelves of the garages as VISE keeps them: what a script wrote is known at once, and is in its file a moment later, or never.
-- w = World.new(n, limit) ; w.shelves: for vcl_garage_vault ; w.file[i]: the files, { [key] = text } or false (cannot be read)
-- w.flush(i or nil): the writer wrote ; w.restart(): the game starts again, from the files ; w.deaf[i]: the writer fails, and nobody is told
-- w.gone[i]: this script is not there ; w.version[i] ; w.refuse[i]: set says no ; w.silent[i]: its calls fail
local World = {}
function World.new(n, limit)
    local w = { file = {}, mem = {}, disk = {}, deaf = {}, gone = {}, version = {}, refuse = {}, silent = {}, shelves = {}, sets = 0, gets = 0, limit = limit or 65536 }
    local sizes = {}
    local function size(k, v)
        if not sizes[v] then sizes[v] = #k + #v + select(2, string.gsub(k .. v, "\\", "")) + 6 end
        return sizes[v]
    end
    function w.used(i) local all = 2 for k, v in pairs(w.mem[i] or {}) do all = all + (sizes[v] or size(k, v)) end return all end
    function w.flush(i)
        for k = i or 1, i or n do if w.file[k] ~= false and not w.deaf[k] then w.file[k] = table.clone(w.mem[k]) end end
    end
    function w.restart()
        for i = 1, n do
            w.mem[i], w.disk[i] = w.file[i] and table.clone(w.file[i]) or {}, {}
            for k in pairs(w.mem[i]) do w.disk[i][k] = true end
        end
    end
    for i = 1, n do
        w.file[i] = {}
        local s = {}
        function s.list()
            if w.silent[i] then return nil end
            local out = {}
            for k, v in pairs(w.mem[i]) do out[#out + 1] = k .. " " .. (sizes[v] or size(k, v)) .. (w.disk[i][k] and " d" or " n") end
            table.sort(out)
            return w.version[i] or 1, (w.file[i] == false and "!" or "") .. table.concat(out, "\n")
        end
        function s.get(k) w.gets = w.gets + 1 if w.silent[i] then return nil, "failed" end return w.mem[i][k] end
        function s.set(k, v)
            if w.silent[i] or w.refuse[i] or w.file[i] == false then return false end
            if w.mem[i][k] == v then return true end
            if w.used(i) - (w.mem[i][k] and size(k, w.mem[i][k]) or 0) + size(k, v) > w.limit then return false end
            w.mem[i][k], w.disk[i][k], w.sets = v, nil, w.sets + 1
            return true
        end
        function s.remove(k) if w.silent[i] or w.file[i] == false then return false end w.mem[i][k], w.disk[i][k] = nil, nil return true end
        w.shelves[i] = function() if w.gone[i] then return nil end return s end
    end
    w.restart()
    return w
end
return World
