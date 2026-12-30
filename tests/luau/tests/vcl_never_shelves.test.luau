-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL garages, the looks outside the save: two playthroughs that share the same files, cars kept, changed, moved, let go, a save that refuses,
-- older saves of the one or the other, a game that stops before some files are written, files almost full, files that go. After each step every
-- car is in the record with its own look, or says that it is waited for ; with one file lost at a time it may be lost, never another one's.
local T = require("vise_test")
local Store = require("vcl_garage_store")
local Vault = require("vcl_garage_vault")
local Shelves = require("vcl_shelf_world")
local MODELS = { "0xBF0A70C52349C98F", "0x1234567812345678", "0x10D323D555AC74DB" }
local function session(seed, o)
    local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648 return math.floor(seed / 65536) % n + 1 end
    local shelf = Shelves.new(6, o.limit)
    local plays, now, S, V, d, gen = {}, nil, nil, nil, nil, 0
    local saves, stat = {}, { put = 0, refused = 0, lines = 0, lost = 0, most = 0, loads = 0 }
    local fail = false
    local function look()
        local out = {}
        local base = rnd(4)
        for i = 1, 60 + rnd(o.parts or 90) do out[i] = (base * 1000 + i * 7 + (rnd(3) == 1 and rnd(4000000000) or 0)) % 4294967296 end
        return Store.pack(out)
    end
    local function stores(p)
        local out = {}
        for b = 1, 3 do out[b] = { load = function() return gen, p.blocks[b], nil end, save = function(_, t) if fail or #t > 4096 then return false end p.blocks[b] = t return true end } end
        return out
    end
    local function copy(want) local out = {} for k, v in pairs(want) do out[k] = table.clone(v) out[k].state = table.clone(v.state) end return out end
    local function check(what)
        local n = 0 for _ in pairs(now.want) do n = n + 1 end
        T.equal(#d.cars, n, what .. " count")
        stat.most = math.max(stat.most, n)
        for _, c in ipairs(d.cars) do
            local w = assert(now.want[c.uid], what .. " unknown car " .. c.uid)
            T.equal(c.model, w.model) T.equal(c.plate, w.plate) T.equal(c.place .. c.spot, w.place .. w.spot, what)
            for k, v in pairs(w.state) do T.truthy(math.abs((c.state[k] or -1) - v) < 0.0051, what .. " state " .. k) end
            local how = S:look(c)
            if how == "lost" then stat.lost = stat.lost + 1 if not o.damage then error(what .. ": lost look of " .. c.uid .. " " .. c.ref) end
            elseif how == "ok" then if c.items ~= w.items then error(what .. ": another look on " .. c.uid) end
            elseif V:settled() then error(what .. ": waits for ever") end
            if c.thin then stat.lines = stat.lines + 1 end
        end
    end
    local function tick(n) for k = 1, n do if k % 10 == 0 then T.wait(1) end S:tick(0.25, d) end end
    local function open(restart)
        if restart or not V then
            V = Vault.new({ shelves = shelf.shelves, log = function() end })
        end
        S = Store.new(stores(now), function() end, { vault = V, seed = function() return rnd(1000000000) end, paint = function(items) return items:sub(1, 5) end })
        gen = gen + 1
        d = assert(S:load(gen)) for b in pairs(S.wipe) do S:write(d, b) end
        stat.loads = stat.loads + 1
        tick(10)
    end
    for i = 1, 2 do plays[i] = { blocks = {}, want = {} } end
    now = plays[1] open(true)
    for step = 1, o.steps do
        if step % 5 == 0 then T.wait(1) end
        fail = rnd(12) == 1
        local what, c = rnd(16), #d.cars > 0 and d.cars[rnd(#d.cars)] or nil
        if what <= 6 then
            local n = { model = MODELS[rnd(3)], plate = "P" .. rnd(9999), items = look(), place = "pk_" .. rnd(3), spot = rnd(200), at = "i", ptype = 0, size = "190.480.140", state = { dirt = rnd(100) / 100, inside = 0, mud = 0, fuel = rnd(100) / 100 } }
            local w = table.clone(n) w.state = table.clone(n.state)
            n.uid = (d.top or 0) + 1
            d.cars[#d.cars + 1] = n
            if S:put(d, n, nil) then now.want[n.uid] = w stat.put = stat.put + 1 else table.remove(d.cars) stat.refused = stat.refused + 1 end
        elseif what <= 9 and c and S:look(c) == "ok" then              -- it changes: its look, its state or its place
            local was = {} for k, v in pairs(c) do was[k] = v end
            local kind = rnd(3)
            local w = now.want[c.uid]
            local new = table.clone(w) new.state = table.clone(w.state)
            if kind == 1 then local l = c.items local at = rnd(#l / 5) new.items = l:sub(1, at * 5 - 5) .. look():sub(1, 5) .. l:sub(at * 5 + 1) c.items = new.items
            elseif kind == 2 then new.state.dirt = rnd(100) / 100 c.state = table.clone(new.state)
            else new.place, new.spot = "pk_" .. rnd(3), rnd(200) c.place, c.spot = new.place, new.spot end
            if S:put(d, c, was) then now.want[c.uid] = new
            else for k in pairs(c) do if was[k] == nil then c[k] = nil end end for k, v in pairs(was) do c[k] = v end end
        elseif what == 10 and c and rnd(2) == 1 then if S:erase(d, c) then now.want[c.uid] = nil end
        elseif what == 11 then fail = false saves[#saves + 1] = { p = now, blocks = table.clone(now.blocks), want = copy(now.want) } if #saves > 8 then table.remove(saves, rnd(8)) end
        elseif what == 12 and #saves > 0 then                          -- an older save, of this playthrough or of the other one ; the script goes on
            fail = false
            local s = saves[rnd(#saves)]
            now = s.p now.blocks, now.want = table.clone(s.blocks), copy(s.want)
            open(false)
        elseif what == 13 then                                         -- the game starts again ; a crash: some files were not written
            fail = false
            for i = 1, 6 do if not (o.crash and rnd(3) == 1) then shelf.flush(i) end end
            if o.damage and rnd(3) == 1 then local i = rnd(6) shelf.file[i] = {} end
            shelf.restart()
            if #saves > 0 and rnd(2) == 1 then local s = saves[rnd(#saves)] now = s.p now.blocks, now.want = table.clone(s.blocks), copy(s.want) end
            open(true)
        elseif what == 14 then tick(200) else tick(rnd(20)) end
        fail = false
        check("seed " .. o.seed .. " step " .. step .. " what " .. what)
    end
    return stat
end
-- As if the save were full all the time: every car that may be a line is one as soon as its block is written.
local fit = Store._fit
local function thin(self, d, b, more, spare, but)
    local text, lines = fit(self, d, b, more, spare, but)
    if not text then return text, lines end
    lines = {}
    for _, list in ipairs({ d.ghosts or {}, d.cars }) do for _, c in ipairs(list) do if (c.block or 1) == b and c ~= but then lines[c] = self:_safe(c) end end end
    return self:_text(d, b, more, lines), lines
end
Store._fit = thin
for i = 1, 2 do
    T.test("files as they are, seed " .. i, function() session(i * 104729, { seed = i, steps = 120, crash = true }) end)
    T.test("files almost full, seed " .. i, function() session(i * 7907, { seed = i, steps = 120, limit = 9000, crash = true }) end)
    T.test("a file goes now and then, seed " .. i, function() session(i * 15485863, { seed = i, steps = 120, crash = true, damage = true }) end)
end
