-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- VCL Compat: the verdict on the host, and the keeper of the save. The hosts here are stand-ins; the last tests look
-- at the real one of the test program.
local T = require("vise_test")
local Compat = require("vcl_compat")

local function put(t, path, v)
    for i = 1, #path - 1 do
        if type(t[path[i]]) ~= "table" then t[path[i]] = {} end
        t = t[path[i]]
    end
    t[path[#path]] = v
end

-- A host with everything VCL asks for; it counts what is called on it.
local function host(change)
    local said = { calls = 0, ticks = {}, log = {}, notes = {}, sets = 0 }
    local vise, libs, names = {}, {}, {}
    for _, list in ipairs({ Compat.REQUIRED, Compat.OPTIONAL }) do
        for _, e in ipairs(list) do
            for _, p in ipairs(e.paths or {}) do put(vise, p, function() said.calls += 1 end) end
            if e.lib then
                libs[e.lib] = libs[e.lib] or {}
                for _, n in ipairs(e.has or {}) do libs[e.lib][n] = function() said.calls += 1 end end
            end
            for _, n in ipairs(e.natives or {}) do names[n] = true end
        end
    end
    vise.version = function() return { version = "0.2.0", abi_major = 1, abi_minor = 10, engine = "luau" } end
    vise.log = function(s) said.log[#said.log + 1] = s end
    vise.on_tick = function(fn) said.ticks[#said.ticks + 1] = fn end
    vise.native.resolve = function(n) return names[n] and "0x1" or nil end
    vise.gameui.phone = {}
    local h = { vise = vise, libs = libs, names = names, said = said }
    h.require = function(n) return libs[n] or error("no module " .. n) end
    if change then change(h) end
    return h
end

local function ids(list)
    local out = {}
    for _, m in ipairs(list) do out[#out + 1] = m.id end
    return table.concat(out, ",")
end

T.test("a host like 0.9.7 is the tested one: nothing is missing, nothing is said, nothing is called", function()
    local h = host()
    local v = Compat.check(h)
    T.equal(v.ok, true)
    T.equal(v.level, "tested")
    T.equal(v.message, nil)
    T.equal(#v.missing, 0)
    T.equal(next(v.off), nil)
    T.equal(v.host.looks, "0.9.7")
    T.equal(h.said.calls, 0)
    T.equal(Compat.notice(v, { get = function() return nil end, set = function() return true end }), nil)
end)

T.test("later hosts are told by what they have, not by the version they give, and are never called tested", function()
    for looks, path in pairs({ ["0.9.8 or later"] = { "gameui", "phone", "app_dot" }, ["1.0 or later"] = { "gameui", "need_text" }, ["1.1 or later"] = { "timecycle" } }) do
        local v = Compat.check(host(function(h) put(h.vise, path, function() end) h.vise.version = function() return { version = "0.2.0", abi_major = 1, abi_minor = 12 } end end))
        T.equal(v.ok, true)
        T.equal(v.level, "untested")
        T.equal(v.host.looks, looks)
        T.equal(v.message, Compat.SAY.untested)
    end
    for _, answer in ipairs({ { version = "0.3.0", abi_major = 1, abi_minor = 10 }, { version = "0.2.0", abi_major = 2, abi_minor = 0 }, { version = 7 }, {} }) do
        local v = Compat.check(host(function(h) h.vise.version = function() return answer end end))
        T.equal(v.ok, true)
        T.equal(v.level, "untested")
        T.equal(v.host.looks, "unknown")
    end
end)

T.test("each required thing, taken away alone, stops VCL and is named", function()
    for _, e in ipairs(Compat.REQUIRED) do
        for _, p in ipairs(e.paths or {}) do
            local v = Compat.check(host(function(h) put(h.vise, p, nil) end))
            T.equal(v.ok, false, table.concat(p, "."))
            T.equal(v.level, "missing")
            T.equal(ids(v.missing), e.id)
            T.equal(v.message, Compat.SAY.missing)
        end
        if e.lib then
            T.equal(ids(Compat.check(host(function(h) h.libs[e.lib] = nil end)).missing), e.id)
            for _, n in ipairs(e.has or {}) do
                local v = Compat.check(host(function(h) h.libs[e.lib][n] = nil end))
                T.equal(v.missing[1].what, e.lib .. "." .. n)
            end
        end
        for _, n in ipairs(e.natives or {}) do
            local v = Compat.check(host(function(h) h.names[n] = nil end))
            T.equal(v.ok, false)
            T.equal(v.message, Compat.SAY.game)
        end
    end
end)

T.test("each optional thing, taken away alone, turns one feature off and VCL still runs", function()
    for _, e in ipairs(Compat.OPTIONAL) do
        local v = Compat.check(host(function(h)
            if e.lib then h.libs[e.lib] = nil
            elseif e.natives then h.names[e.natives[1]] = nil
            else put(h.vise, e.paths[1], nil) end
        end))
        T.equal(v.ok, true, e.id)
        T.truthy(v.off[e.id] ~= nil, e.id)
        local n = 0
        for _ in pairs(v.off) do n += 1 end
        T.equal(n, 1, e.id)
    end
end)

T.test("whatever the host answers, there is a verdict and no error", function()
    local bad = setmetatable({}, { __index = function() error("no") end })
    local wrong = setmetatable({}, { __index = function() return 7 end })
    local hosts = { {}, { vise = 3 }, { vise = "x", require = 1 }, { vise = bad, require = function() error("no") end }, { vise = wrong, require = function() return 5 end },
        { vise = {}, require = function() return bad end } }
    for i, h in ipairs(hosts) do
        local v = Compat.check(h)
        T.equal(v.ok, false, "host " .. i)
        T.equal(v.level, "missing")
        T.truthy(#Compat.lines(v) > 1)
        Compat.stop(h, v)
        Compat.carry(h.vise)
    end
    T.equal(Compat.check(nil).ok, false)
    T.equal(Compat.check("x").ok, false)
    Compat.stop(nil, Compat.check(nil))
    -- version() and resolve() that raise: not held against a host that has the rest
    local v = Compat.check(host(function(h)
        h.vise.version = function() error("no") end
        h.vise.native.resolve = function() error("no") end
    end))
    T.equal(v.ok, true)
    T.equal(v.level, "untested")
    T.equal(Compat.check(host(function(h) h.vise.native.resolve = nil end)).level, "tested")
end)

T.test("VISE 1.1.0 and 1.2.0 were played: nothing is said to the player ; the next one is told of", function()
    for minor, level in pairs({ [10] = "played", [11] = "played", [12] = "untested" }) do
        local v = Compat.check(host(function(h) put(h.vise, { "timecycle" }, {}) h.vise.version = function() return { version = "0.2.0", abi_major = 1, abi_minor = minor } end end))
        T.equal(v.ok, true) T.equal(v.level, level) T.equal(v.host.looks, "1.1 or later")
        T.equal(Compat.notice(v, nil), level == "untested" and Compat.SAY.untested or nil)
        T.equal(Compat.lines(v)[1]:match("^VCL|COMPAT|(%a+)"), level)
    end
end)

T.test("the texts for the player are short, plain ASCII, and say the save is untouched when VCL is off", function()
    for name, text in pairs(Compat.SAY) do
        T.truthy(#text <= 110, name .. " " .. #text)
        T.equal(text:find("[^\32-\126]"), nil)
        if name == "missing" or name == "game" then T.truthy(text:find("untouched", 1, true) ~= nil) end
    end
end)

T.test("a host that was not tried is told of once, and again when the note cannot be kept", function()
    local v = Compat.check(host(function(h) put(h.vise, { "timecycle" }, {}) h.vise.version = function() return { version = "0.2.0", abi_major = 1, abi_minor = 12 } end end))
    local kept = {}
    local store = { get = function(k) return kept[k] end, set = function(k, x) kept[k] = x return true end }
    T.equal(Compat.notice(v, store), Compat.SAY.untested)
    T.equal(Compat.notice(v, store), nil)
    kept = {}
    T.equal(Compat.notice(v, { get = function() error("no") end, set = function() error("no") end }), Compat.SAY.untested)
    T.equal(Compat.notice(v, nil), Compat.SAY.untested)
end)

T.test("a bank out of reach is told at each start, except in trial mode", function()
    local v = Compat.check(host(function(h) h.names["VISE::_BANK_DEBIT"] = nil end))
    T.equal(v.ok, true)
    for _ = 1, 2 do T.equal(Compat.notice(v, {}), Compat.SAY.bank) end
    T.equal(Compat.notice(v, {}, true), nil)
end)

T.test("a host that lacks something: VCL is not started, the player is told once, no save is written, the blocks are carried", function()
    local asked, wrote, ticked = {}, 0, 0
    local h = host(function(h)
        h.vise.gameui.save_get = function(n) asked[#asked + 1] = n return 1, nil end
        h.vise.gameui.save_set = function() wrote += 1 return true end
        h.vise.storage.set = function() wrote += 1 return true end
        h.vise.joaat = nil
        h.libs.ui_kit.notify = function(text) h.said.notes[#h.said.notes + 1] = text return 1 end
        h.libs.ui_kit.tick = function() ticked += 1 end
    end)
    local v = Compat.check(h)
    T.equal(Compat.stop(h, v), true)
    T.truthy(table.concat(h.said.log, "\n"):find("VCL|COMPAT|MISSING|hashes|vise.joaat", 1, true) ~= nil)
    T.equal(#h.said.ticks, 1)
    for _ = 1, 100 do h.said.ticks[1](0.25) end
    T.equal(#h.said.notes, 1)
    T.equal(h.said.notes[1], Compat.SAY.missing)
    T.equal(ticked, Compat.SHOWN / 0.25)
    T.equal(wrote, 0)
    T.equal(#asked, #Compat.NAMES)
end)

T.test("without VISE's menus, or when they refuse the notice, the subtitle tells it", function()
    for _, way in ipairs({ "gone", "raises", "refuses" }) do
        local shown = {}
        local h = host(function(h)
            h.vise.subtitle = { show = function(text) shown[#shown + 1] = text return 1 end }
            h.vise.mm3_64 = nil
            if way == "gone" then h.libs.ui_kit = nil
            else h.libs.ui_kit.notify = function() if way == "raises" then error("no") end return false, "no" end end
        end)
        Compat.stop(h, Compat.check(h))
        for _ = 1, 5 do h.said.ticks[1](0.1) end
        T.equal(#shown, 1, way)
        T.equal(shown[1], Compat.SAY.missing)
    end
end)

-- THE KEEPER OF THE SAVE

local function block(text)
    local b = { gen = 1, text = text, err = nil, writes = 0, answer = true }
    b.kind = "save"
    b.load = function() return b.gen, b.text, b.err end
    b.save = function(g, new)
        if b.raise then error("no") end
        if g ~= b.gen then return false end
        b.writes += 1
        if b.answer == true then b.text = b.keeps or new end
        return b.answer
    end
    return b
end

T.test("a normal block: read and written as before, nothing in between", function()
    local b = block("VCL|1|4\nP|a|1|2|0")
    local g = Compat.guard(b)
    T.equal(g.kind, "save")
    local gen, text, err = g.load()
    T.equal(gen, 1) T.equal(text, "VCL|1|4\nP|a|1|2|0") T.equal(err, nil)
    T.equal(g.save(1, "VCL|1|5"), true)
    T.equal(b.text, "VCL|1|5")
    T.equal(Compat.guard(block(nil)).save(1, "VCL|1|1"), true)
end)

T.test("a block written by a later VCL is never written over, whichever part of VCL asks", function()
    for _, text in ipairs({ "VCL|2|4\nP|a|1|2|0", "VCLI3|1|1|1|5|3|abc", "VCLH2|1|0|0\n", "VCLA2|1|0|" }) do
        local lines = {}
        local b = block(text)
        local g = Compat.guard(b, function(s) lines[#lines + 1] = s end)
        T.equal(g.save(1, "VCL|1|1"), false)
        T.equal(g.save(1, "VCL|1|1"), false)
        T.equal(b.text, text)
        T.equal(b.writes, 0)
        T.equal(#lines, 1)
        T.equal(lines[1], "VCL|COMPAT|SAVE_REFUSED|newer")
        b.gen, b.text = 2, "VCL|1|1"            -- another save is loaded: written again
        T.equal(g.save(2, "VCL|1|2"), true)
    end
end)

T.test("the formats of the keeper are those the modules write today", function()
    local Core = require("vcl_core")
    local Storage = require("vcl_furniture_storage")
    local Homes = require("vcl_home_store")
    local Architect = require("vcl_architect")
    T.equal(Compat.FORMATS.VCL, Core.SCHEMA)
    T.equal(Compat.FORMATS.VCLI, Storage.VERSION)
    T.equal("VCLA" .. Compat.FORMATS.VCLA, Architect.TAG)
    local text = Homes.encode({ a = { k = "v" } }, 1)
    T.equal(text:match("^VCLH(%d+)|"), tostring(Compat.FORMATS.VCLH))
    T.equal(Compat.newer(text), false)
    local doc, sum = Storage.encode({ props = {} })
    local blocks = Storage.cut(doc, sum, 1, 4)
    T.equal(Compat.newer(blocks[1]), false)
    T.equal(Compat.newer((blocks[1]:gsub("^VCLI2", "VCLI3"))), true)
    for _, junk in ipairs({ "", "hello", "VCL", "VCL|x|1", "VCLZ9|1|" }) do T.equal(Compat.newer(junk), false, junk) end
    T.equal(Compat.newer(nil), false)
end)

T.test("nothing is written over what could not be read, nor for another save, nor a text VISE would not take whole", function()
    local b = block("VCL|1|1")
    local g = Compat.guard(b)
    b.err = "not_read"
    T.equal(g.save(1, "VCL|1|2"), false)
    b.err, b.gen = nil, false
    T.equal(g.save(1, "VCL|1|2"), false)
    b.gen = 2
    T.equal(g.save(1, "VCL|1|2"), false)
    T.equal(g.save(2, ("x"):rep(4097)), false)
    T.equal(g.save(2, nil), false)
    T.equal(b.writes, 0)
    b.raise = true
    T.equal(g.save(2, "VCL|1|2"), false)
    b.load = nil
    local silent = Compat.guard({ save = function() error("no") end })
    T.equal(silent.load(), nil)
    T.equal(silent.save(1, "a"), false)
end)

T.test("a host whose answer is not a plain yes, or that gives back another text, is not believed", function()
    local b = block("VCL|1|1")
    b.answer = nil
    T.equal(Compat.guard(b).save(1, "VCL|1|2"), false)
    b.answer = "ok"
    T.equal(Compat.guard(b).save(1, "VCL|1|2"), false)
    b = block("VCL|1|1")
    b.keeps = "VCL|1|"
    local g = Compat.guard(b)
    T.equal(g.save(1, "VCL|1|2"), false)
    T.equal(g.save(1, "VCL|1|3"), false)
    T.equal(b.writes, 1)                        -- not tried again
end)

T.test("a load that comes just after the write is not taken for a bad write", function()
    local b = block("VCL|1|1")
    local first = b.save
    b.save = function(g, new) local ok = first(g, new) b.gen, b.text = 2, "VCL|1|9" return ok end
    local g = Compat.guard(b)
    T.equal(g.save(1, "VCL|1|2"), true)
    b.save = first
    T.equal(g.save(2, "VCL|1|10"), true)
end)

T.test("the names carried while VCL is off are exactly the ones VCL keeps in a save", function()
    local Ports = require("vcl_ports")
    local want = { [Ports.CORE_SAVE_NAME] = true, ["VCL Architect A"] = true, ["VCL Architect B"] = true, ["VCL Homes A"] = true, ["VCL Homes B"] = true, ["VCL Garages"] = true, ["VCL Garages 2"] = true, ["VCL Garages 3"] = true }
    for _, list in ipairs(Ports.interior_names()) do for _, n in ipairs(list) do want[n] = true end end
    local n = 0
    for _, name in ipairs(Compat.NAMES) do T.equal(want[name], true, name) want[name] = nil n += 1 end
    T.equal(next(want), nil)
    T.truthy(n <= Ports.SAVE_NAMES_MAX)
end)

T.test("the real VISE of this test program: nothing VCL needs is missing", function()
    local v = Compat.check({ vise = vise, require = require })
    for _, line in ipairs(Compat.lines(v)) do vise.log(line) end
    T.equal(v.ok, true)
    T.equal(next(v.off), nil)
    T.equal(v.host.plugin, "0.2.0")
end)
