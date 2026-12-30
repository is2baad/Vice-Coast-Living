-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- One module a tick (vcl_memory.ready). In a file of its own: before the first tick of the script, all is ready.
local T = require("vise_test")
local Memory = require("vcl_memory")

T.test("who can wait has its modules compiled one a tick, and begins in the tick after the last", function()
    -- (a memory of its own: from its first tick on, nothing is ready before it is loaded)
    local ready, tick = Memory.ready, Memory.tick
    T.truthy(ready("vcl_villa_plan", "vcl_skyline"), "without ticks, each is loaded when it is used")
    tick(0.05)
    T.equal(ready("vcl_villa_plan", "vcl_skyline"), false)
    T.equal(ready("vcl_villa_plan"), false, "asked twice, loaded once")
    tick(0.05)
    T.equal(ready("vcl_villa_plan"), false, "this tick has compiled one already")
    tick(0.05)
    T.equal(ready("vcl_villa_plan"), false, "the plans have their tables first, in a tick of their own (vcl_memory.NEEDS): so three in all")
    tick(0.05)
    T.equal(ready("vcl_villa_plan", "vcl_skyline"), false, "and this one the other")
    tick(0.05)
    T.truthy(ready("vcl_villa_plan", "vcl_skyline"))
    -- One that cannot be loaded keeps nobody waiting: its error is for who uses it.
    T.equal(ready("vcl_no_such_module"), false)
    tick(0.05) tick(0.05)
    T.truthy(ready("vcl_no_such_module"))
    -- Asked for and never used: let go like any page.
    for _ = 1, Memory.KEEP + 1 do tick(1) end
    T.equal(ready("vcl_villa_plan"), false)
    for _ = 1, 3 do tick(0.05) end
end)

T.test("what will be of use soon comes by itself, one now and then ; what is asked for meanwhile does not wait for it", function()
    local there = function(name)
        for _, n in ipairs(Memory.there()) do if n == name then return true end end
        return false
    end
    for _ = 1, Memory.KEEP + 1 do Memory.tick(1) end
    local list = { "vcl_skyline", "vcl_villa_plan_data", "vcl_direct" }
    Memory.soon(list)
    local n, most = 0, 0
    for _ = 1, 60 do
        local before = #Memory.there()
        Memory.tick(0.016)
        most = math.max(most, #Memory.there() - before)
        Memory.soon(list)
        n = n + 1
        if #Memory.there() >= 3 then break end
    end
    T.equal(most, 1, "one in a tick")
    T.truthy(n > 2 * Memory.PACE / 0.016, "and not one after the other: " .. n)
    -- Asked for on the way: at the next tick, whatever is in line.
    for _ = 1, Memory.KEEP + 1 do Memory.tick(1) end
    Memory.soon(list)
    Memory.tick(0.016)
    T.equal(there("vcl_direct"), false)
    T.equal(Memory.ready("vcl_direct"), false)
    Memory.tick(0.016)
    T.truthy(there("vcl_direct"))
    -- They stay as long as they are asked for, and go after that.
    for _ = 1, 100 do Memory.soon(list) Memory.tick(1) end
    T.equal(#Memory.there(), 3)
    for _ = 1, Memory.KEEP + 1 do Memory.tick(1) end
    T.equal(#Memory.there(), 0)
end)

T.test("the start asks for most pages once: they go sooner then, and stay a minute afterwards", function()
    T.truthy(Memory.BRIEF < 10 and Memory.EARLY <= 30 and Memory.KEEP >= 60)
    Memory.part("vcl_direct")
    Memory.tick(Memory.BRIEF + 1)
    T.equal(#Memory.there(), 1, "the start is long over here")
    Memory.tick(Memory.KEEP)
    T.equal(#Memory.there(), 0)
end)

T.test("a page nobody uses goes sooner while much is held, never in the hands of who uses it, and stays its minute again after", function()
    local read, used = Memory.read, Memory.TIGHT + 1
    Memory.read = function() return used end
    local function there(name) for _, n in ipairs(Memory.there()) do if n == name then return true end end return false end
    Memory.tick(Memory.EARLY)
    local Page = Memory.part("vcl_development_pages")
    T.truthy(Page ~= nil and there("vcl_development_pages"))
    for _ = 1, 30 do Memory.tick(1) Memory.part("vcl_development_pages") end
    T.truthy(there("vcl_development_pages"), "asked again and again, it stays")
    for _ = 1, Memory.SHORT - 1 do Memory.tick(1) end
    T.truthy(there("vcl_development_pages"))
    Memory.tick(1.5)
    T.truthy(not there("vcl_development_pages"), "much is held")
    used = 0
    Memory.tick(0.1)
    Memory.part("vcl_development_pages")
    for _ = 1, Memory.KEEP - 1 do Memory.tick(1) end
    T.truthy(there("vcl_development_pages"), "its minute")
    Memory.read = read
end)
