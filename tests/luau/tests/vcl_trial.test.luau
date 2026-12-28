-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Trial mode: a simulated bank and a save of its own, kept apart from the player's money and save games.
local T = require("vise_test")
local Ports = require("vcl_ports")
local Core = require("vcl_core")

-- VISE's storage for the script, replaced by a table for the time of a test.
local function with_storage(box, fn)
    local sets = 0
    Ports.kept = {
        get = function(k) return box[k] end,
        set = function(k, v)
            sets = sets + 1
            if box.__refuse then return false end
            box[k] = v
            return true
        end,
    }
    local ok, err = pcall(fn, function() return sets end)
    Ports.kept = { get = function() return nil end, set = function() return false end }
    Ports.use_trial()        -- off again for the other tests
    Ports.kept = nil
    if not ok then error(err, 0) end
end

T.test("a settings file VISE cannot read: the real bank is never touched", function()
    with_storage({}, function()
        T.equal(Ports.check_kept(), true)
    end)
    with_storage({ __refuse = true }, function()
        T.equal(Ports.check_kept(), false)
        T.equal(Ports.bank().debit(100), -1)
        T.equal(Ports.bank().credit(100), -1)
    end)
    with_storage({}, function() T.equal(Ports.check_kept(), true) end)
end)

T.test("off by default: no trial value, or a value that is not switched on", function()
    with_storage({}, function()
        T.truthy(Ports.use_trial() == nil and Ports.trial() == nil, "nothing stored")
    end)
    with_storage({ vcl_trial = { on = false, balance = 9 } }, function()
        T.truthy(Ports.use_trial() == nil, "stored but off")
        T.truthy(Ports.bank().trial == nil, "the bank is the game's")
        T.truthy(Ports.store("Vice Coast Living").kind ~= "trial", "the save is the game's")
    end)
end)

T.test("on: the bank is simulated, never overdrawn, and every movement is kept", function()
    local box = { vcl_trial = { on = true, balance = 1000 } }
    with_storage(box, function(sets)
        T.truthy(Ports.use_trial() ~= nil, "on")
        local bank = Ports.bank()
        T.truthy(bank.trial == true and bank.balance() == 1000, "the stored balance")
        T.truthy(bank.debit(1500) == 0 and bank.balance() == 1000, "not enough: nothing taken")
        T.truthy(bank.debit(400) == 400 and bank.balance() == 600, "taken")
        T.truthy(bank.credit(250) == 250 and bank.balance() == 850, "given")
        T.truthy(bank.debit(-5) == -1 and bank.credit("x") == -1, "nonsense is refused")
        T.truthy(box.vcl_trial.balance == 850 and sets() == 2, "kept by VISE at each movement")
        box.__refuse = true
        T.truthy(bank.debit(100) == -1 and bank.balance() == 850, "a write VISE refuses changes nothing")
        T.truthy(bank.credit(100) == -1 and bank.balance() == 850, "either way")
    end)
end)

T.test("on: a trial without a balance starts with the default one", function()
    with_storage({ vcl_trial = { on = true } }, function()
        Ports.use_trial()
        T.truthy(Ports.bank().balance() == Ports.TRIAL_BALANCE, "default balance")
    end)
end)

T.test("on: the save is a block of the trial, one per name, and a refused write keeps the old text", function()
    local box = { vcl_trial = { on = true, balance = 1000 } }
    with_storage(box, function()
        Ports.use_trial()
        local a, b = Ports.store("Vice Coast Living"), Ports.store("VCL Interiors A1")
        T.truthy(a.kind == "trial", "a trial store")
        local gen, text = a.load()
        T.truthy(gen == 1 and text == nil, "empty at first")
        T.truthy(a.save(1, "hello") and b.save(1, "chairs"), "written")
        T.truthy(select(2, a.load()) == "hello" and select(2, b.load()) == "chairs", "each name has its own text")
        T.truthy(box.vcl_trial.blocks["Vice Coast Living"] == "hello", "kept by VISE")
        box.__refuse = true
        T.truthy(a.save(1, "lost") == false and select(2, a.load()) == "hello", "a refused write keeps the old text")
    end)
end)

T.test("a whole purchase and resale in trial mode: the simulated balance moves, and the home is kept across a restart", function()
    local box = { vcl_trial = { on = true, balance = 500000 } }
    local catalog = { { id = "remote.1", name = "Trial home", price = 220000, entry = { x = 1, y = 2, z = 3 } } }
    with_storage(box, function()
        Ports.use_trial()
        local function start()
            local core = Core.new({ catalog = catalog, store = Ports.store(Ports.CORE_SAVE_NAME), bank = Ports.bank(),
                clock = function() return 0 end })
            for _ = 1, 20 do core:sync() end
            return core
        end
        local core = start()
        T.truthy(core.ready, "ready on the trial save")
        T.truthy(core:buy("remote.1"), "purchase asked")
        for _ = 1, 40 do core:sync() end
        T.truthy(core:owns("remote.1"), "owned")
        T.truthy(Ports.bank().balance() == 280000, "the simulated balance paid: " .. Ports.bank().balance())
        -- The game is restarted: a new core reads the same trial.
        Ports.use_trial()
        local again = start()
        T.truthy(again:owns("remote.1"), "still owned after a restart")
        T.truthy(again:sell("remote.1"), "resale asked")
        for _ = 1, 40 do again:sync() end
        T.truthy(not again:owns("remote.1"), "sold")
        T.truthy(Ports.bank().balance() > 280000, "and the resale price came back")
    end)
end)

T.test("on: the player's lists and what the game hands to VCL Studio are kept apart too", function()
    local box = { vcl_trial = { on = true, balance = 1000 },
        vcl_interiors = { recents = { "his_sofa" } }, vcl_studio = { outbox = { ["borough.apt1"] = "his" } } }
    with_storage(box, function()
        Ports.use_trial()
        local prefs = Ports.prefs("vcl_interiors")
        T.truthy(prefs.get("recents") == nil, "the real recent items are not shown in trial mode")
        prefs.set("recents", { "trial_lamp" })
        local ex = Ports.exchange("vcl_studio")
        T.truthy(ex.read() == nil, "the real exchange is not read")
        T.truthy(ex.write({ outbox = { ["remote.1"] = "trial" } }) == true, "written")
        T.truthy(box.vcl_interiors.recents[1] == "his_sofa" and #box.vcl_interiors.recents == 1, "his list untouched")
        T.truthy(box.vcl_studio.outbox["remote.1"] == nil and box.vcl_studio.outbox["borough.apt1"] == "his", "his exchange untouched")
        T.truthy(box.vcl_interiors_trial.recents[1] == "trial_lamp", "the trial list is its own")
        T.truthy(box.vcl_studio_trial.outbox["remote.1"] == "trial", "the trial exchange is its own")
    end)
    -- Off: the usual names.
    local box2 = { vcl_interiors = { recents = { "his_sofa" } } }
    with_storage(box2, function()
        T.truthy(Ports.use_trial() == nil, "off")
        T.truthy(Ports.prefs("vcl_interiors").get("recents")[1] == "his_sofa", "his list")
    end)
end)

T.test("the shared file is full: the copies for the Studio make room for the trial homes, never the other way round", function()
    -- A file that takes the trial save only once the copies are out of it.
    local box = { vcl_trial = { on = true, balance = 500, blocks = {} }, vcl_studio_trial = { inbox = { a = 1 }, outbox = { b = 2 } }, vcl_studio = { outbox = { real = 1 } } }
    Ports.kept = {
        get = function(k) return box[k] end,
        set = function(k, v)
            if k == "vcl_trial" and next(box.vcl_studio_trial.outbox) then return false end
            box[k] = v
            return true
        end,
    }
    local ok, err = pcall(function()
        Ports.use_trial()
        T.equal(Ports.store("VCL Interiors A1").save(1, "chairs"), true)
        T.equal(box.vcl_trial.blocks["VCL Interiors A1"], "chairs")
        T.equal(next(box.vcl_studio_trial.outbox), nil)
        T.equal(box.vcl_studio_trial.inbox.a, 1)
        T.equal(box.vcl_studio.outbox.real, 1)
        -- Nothing left to take out: refused, and nothing is changed.
        local set = Ports.kept.set
        Ports.kept.set = function(k, v) return k ~= "vcl_trial" and set(k, v) end
        T.equal(Ports.bank().debit(100), -1)
        T.equal(Ports.bank().balance(), 500)
    end)
    Ports.kept = { get = function() return nil end, set = function() return false end }
    Ports.use_trial()
    Ports.kept = nil
    if not ok then error(err, 0) end
end)
