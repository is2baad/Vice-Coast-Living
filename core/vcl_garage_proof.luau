-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL garages, the cars of other mods and the cars other mods have changed: a part of vcl_garage.
-- Nothing tells beforehand whether the game will make such a car again as it is. So it is tried before anything is promised: a copy is made from
-- what was read, hidden and held under the ground, dressed, compared, and taken away. The same: the car is kept. A few parts missing: he is
-- told which, and chooses. More than that: it is not kept. His own car is never touched meanwhile.
-- Then, each time one is made again: its model may be missing (the mod is gone, or late), or be another one under the same name.

return function(G)
    G.UNDER = 12                -- metres under him
    G.STALE = 10                -- looks without any progress before the copy is as good as it gets
    G.ASK = 60                  -- seconds he has to say yes
    G.PATIENT = 20              -- seconds a model may be missing before it is said to be: a mod may bring its cars late
    G.SHAPE = 10                -- centimetres: more than that, it is another model under the same name
    G.SAY.proving = "This car may not come back as it is. Stay here: a copy is tried first."      -- (a car of the game is tried too now)
    G.SAY.changed = "Another mod changed this model. It cannot come back on this place now."
    G.STATUS.late = "Its mod is not ready yet. The car comes when it is."
    G.STATUS.changed = G.SAY.changed

    -- What a copy lacks, in a few words: "its paint, window tint and 2 other parts". nil: nothing.
    function G:_words(on, tint, tune)
        local seen, out, others = {}, {}, 0
        for _, i in ipairs(on or {}) do
            local k = self.port.kind(i)
            if not k then others = others + 1 elseif not seen[k] then seen[k] = true out[#out + 1] = k end
        end
        table.sort(out)
        if tint then out[#out + 1] = "window tint" end
        if tune then out[#out + 1] = "tuning" end
        if others > 0 then out[#out + 1] = others .. (#out > 0 and " other" or "") .. (others > 1 and " parts" or " part") end
        if #out == 0 then return nil end
        local last = table.remove(out)
        return (others > 0 and #out == 0 and "" or "its ") .. (#out > 0 and table.concat(out, ", ") .. " and " or "") .. last
    end

    -- A car of the game's own that is worth a try too: tinted windows (no part of the game gave any, see Port.WHEELS), or a part that was not
    -- taken by a car made again earlier.
    function G:_doubt(e, items)
        for _, i in ipairs(items) do if self.hard and self.hard[i] then return true end end
        return self.port.tinted(e)
    end
    function G:_twin(e, place, n, r, strange)
        local port = self.port
        self.ask = nil
        self.proof = { e = e, place = place, n = n, model = r.model, items = r.items, preset = r.state.preset, tint = port.tinted(e), tune = port.tune(e),
            strange = strange, step = "model", t = 0, round = 0, stale = 0 }
        self.log("PROOF|" .. r.model .. "|parts=" .. #r.items .. (strange and "" or "|changed"))
    end

    local function tuned(a, b)
        for k, v in pairs(a) do if b[k] and math.abs(b[k] - v) > 0.001 * math.max(1, math.abs(v)) then return true end end
        return false
    end
    function G:_prove(dt)
        local v, port = self.proof, self.port
        v.t = v.t + dt
        local function over(code)
            self:_unprove()
            self.log("PROOF|" .. v.model .. "|" .. (code or "the same"))
            if code then
                if self.o.say then self.o.say(G.say(code)) end
                return
            end
            local ok, why = self:park(v.e, v.place, v.n, true)
            self:_said(ok, why)
        end
        if not port.exists(v.e) or v.step ~= "gone" and not self:_stands(v.e, v.place, v.n) then return over("wait") end
        if v.step == "model" then
            if port.load(v.model) then
                local x, y, z, h = port.pos(v.e)
                v.ticket = port.make(v.model, x, y, z - G.UNDER, h)
                if not v.ticket then return over("unproved") end
                v.step, v.t = "making", 0
            elseif v.t > G.MODEL then return over("unproved") end
        elseif v.step == "making" then
            local state, e = port.made(v.ticket)
            if state == "wait" then return end
            v.ticket = nil
            if state ~= "ready" then return over("unproved") end
            v.copy, v.step, v.t = e, "dress", 0
            port.keep(e)
            port.hide(e, true)
            self:_note()
        elseif v.step == "dress" and v.t >= (v.round == 0 and 0.3 or 0.2) then
            if not port.exists(v.copy) then return over("unproved") end
            if not v.kit then
                v.kit = true
                if port.rekit(v.copy, v.preset, v.model) then v.t = -0.5 return end
            end
            local off, on, n = port.compare(v.copy, v.items)
            v.t, v.round = 0, v.round + 1
            if off and (v.best == nil or n < v.best) then v.best, v.stale = n, 0 else v.stale = v.stale + 1 end
            if off and (n == 0 or v.stale >= G.STALE) then
                if n > port.ALIKE then
                    self.log("PROOF|" .. v.model .. "|differences=" .. n)
                    return over("unproved")
                end
                -- (as good as it gets: what is still missing is what he will be asked about)
                v.what = self:_words(on, v.tint and not port.tinted(v.copy), tuned(v.tune, port.tune(v.copy))) or n > 0 and "a part" or nil
                v.left = n
                port.delete(v.copy)
                v.step = "gone"
            elseif v.round > 60 then return over("unproved")
            else
                for i = 1, math.min(#(on or {}), G.BATCH) do port.put(v.copy, on[i]) end
                for i = 1, math.min(#(off or {}), G.BATCH) do port.take_off(v.copy, off[i]) end
            end
        elseif v.step == "gone" and not port.exists(v.copy) then
            v.copy = nil
            if not v.what then return over(nil) end
            self:_unprove()
            self.ask = { e = v.e, model = v.model, items = v.items, till = self.clock + G.ASK }
            self.log("PROOF|" .. v.model .. "|asked|differences=" .. v.left .. "|" .. v.what)
            if self.o.say then
                self.o.say((v.strange and "This car comes from another mod: " or "This car was changed by another mod: ") .. v.what
                    .. " may not come back. Press E at its wheel to keep it anyway.")
            end
        elseif v.step == "gone" and v.t > 3 then v.t = 0 port.delete(v.copy) end
    end
    function G:_unprove()
        local v = self.proof
        self.proof = nil
        if not v then return end
        if v.ticket then self:_orphan(v.ticket) end
        if v.copy and self.port.exists(v.copy) then self.port.delete(v.copy) self:_orphan(v.copy) end
        self:_note()
    end
    -- He was asked about this car and pressed the key again: yes, once, as long as it is the same car with the same parts.
    function G:_asked(e)
        local a = self.ask
        if a and (self.clock > a.till or not self.port.exists(a.e)) then self.ask, a = nil, nil end
        return a ~= nil and a.e == e
    end
    function G:_agreed(e)
        if not self:_asked(e) then return false end
        local a = self.ask
        self.ask = nil
        local _, _, n = self.port.compare(e, a.items)
        return n == 0
    end

    -- WHAT A CAR LACKS ------------------------------------------------------------------------------------------------------------------
    -- What the game did not take stays in the record. What stands in its slot instead is noted: read again with the car, it would take its place.
    function G:_short(l, on)
        l.lack, l.stand = on and #on > 0 and on or nil, nil
        if not l.lack then return end
        l.stand = {}
        for _, i in ipairs(l.lack) do
            local s = self.port.slot(i)
            if s then l.stand[s] = self.port.current(l.e, s) end
        end
    end
    -- The parts of the car as they are to be written: with those it lacks, unless he had something else put there since.
    function G:_recall(l, e, items)
        for _, i in ipairs(l.lack or {}) do
            local s = self.port.slot(i)
            local now = s and self.port.current(e, s)
            if now and (now == 0 or l.stand and l.stand[s] == now) then
                for k = #items, 1, -1 do if items[k] == now then table.remove(items, k) end end
                items[#items + 1] = i
            end
        end
    end
    -- A new car, once: true when it was put on another kit.
    function G:_kitted(c, l)
        if l.kit then return false end
        l.kit = true
        return self.port.rekit(l.e, c.state.preset, c.model)
    end
    -- A car was just made again from its record.
    function G:_rebuilt(c, l)
        self:_short(l, l.lack)
        if c.state.preset and self.port.plain[c.model] == c.state.preset then c.state.preset, self.later[c.block] = nil, true end     -- (every new one has it)
        if not l.lack then return end
        self.hard = self.hard or {}
        for _, i in ipairs(l.lack) do self.hard[i] = true end
        if not self.sorry_for[c.uid] and self.o.say then
            self.sorry_for[c.uid] = true
            self.o.say("A car came back without " .. self:_words(l.lack) .. ". Still remembered.")
        end
    end

    -- ITS MODEL -----------------------------------------------------------------------------------------------------------------------------
    -- Another save: nothing of what was found out about the cars of the last one is true of these.
    function G:_renew() self.ask, self.absent, self.gone, self.changed, self.sorry_for = nil, {}, {}, {}, {} end
    -- Missing since when: said to be late first, then missing.
    function G:_late(uid)
        self.absent[uid] = self.absent[uid] or self.clock
        return self.clock - self.absent[uid] < G.PATIENT
    end
    -- Is it another model than the one that was kept? "big": it does not go on its place any more ; "kind": it is no car now ; "shape": it goes.
    function G:_other(c, s)
        if c.mod and self.port.no_car(c.model) then return "kind" end
        local w, l, h = self.port.size_of(c.model)
        local a, b, d = string.match(c.size or "", "^(%d+)%.(%d+)%.(%d+)$")
        if not w or not a then return nil end
        local function far(m, cm) return math.abs(m * 100 - tonumber(cm)) > G.SHAPE end
        if not (far(w, a) or far(l, b) or far(h, d)) then return nil end
        local p = self:place(c.place)
        local ok, why = self:_free(p, s.n, nil, nil, nil, w, l, h, c)
        return not ok and why == "big" and "big" or "shape"
    end
    -- Whether this car can be made now. Its record is never changed here.
    function G:_modelled(c, s)
        if self.port.available(c.model) == false then
            if not self.gone[c.uid] then self.gone[c.uid] = true self.log("UNAVAILABLE|" .. c.uid .. "|" .. c.model) end
            self:_late(c.uid)
            return false
        end
        self.absent[c.uid] = nil
        if self.gone[c.uid] then
            self.gone[c.uid] = nil
            self.log("AVAILABLE|" .. c.uid .. "|" .. c.model)
        end
        local how = self:_other(c, s)
        if how ~= self.changed[c.uid] then
            self.changed[c.uid] = how
            self.log("MODEL|" .. c.uid .. "|" .. (how or "as before"))
            if how and self.o.say then
                self.o.say(how == "shape" and "One of your cars has another shape now: a mod replaced its model. Its parts are remembered."
                    or how == "big" and "One of your cars is too big for its place now: a mod replaced its model. Give it a bigger place."
                    or "One of your cars is no car any more: a mod replaced its model. It is still remembered.")
            end
        end
        return how == nil or how == "shape"
    end
end
