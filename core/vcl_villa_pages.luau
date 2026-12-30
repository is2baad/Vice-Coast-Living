-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- The page "Building works" of a villa he owns, in the menu and in the app: the plans that came from VCL Studio, what each one costs, the
-- order, the money paid ahead. What is behind it: vcl_villa_homes. No game call.
-- c: { UI, tag, lazy, money(n), balance() -> n, done(text) }, as the pages of the garages.

local Page = {}
Page.STEPS = { 100000, 250000, 500000, 1000000, 2000000 }

local function yes_no(c, title, body, run)
    c.UI.confirm(title, body, function(yes) if yes then run() end end)
end

local function plan_page(c, v, id, d)
    local UI, rows = c.UI, {}
    local q = v:quote(id, d.number)
    if not q then return { UI.info("Reading the plan", "Come back to this page in a moment.") }, true end
    if q.now then rows[#rows + 1] = UI.info("Now", "This is the plan it has now.") end
    for i, f in ipairs(q.plan and v.o.plans.facts(q.plan) or {}) do rows[#rows + 1] = UI.info(i == 1 and "The house" or "With", f) end
    if not q.now and q.plan then
        rows[#rows + 1] = UI.info("Works", c.money(q.cost))
        if q.ahead > 0 then rows[#rows + 1] = UI.info("Paid ahead", c.money(q.ahead)) end
        if q.over then rows[#rows + 1] = UI.info("Your furniture", q.over) end
        if q.no then rows[#rows + 1] = UI.info("Not possible yet", q.no .. (q.help and " " .. string.upper(string.sub(q.help, 1, 1)) .. string.sub(q.help, 2) .. "." or ""))
        else
            local has = c.balance()
            if q.due <= 0 or has >= q.due then
                rows[#rows + 1] = c.tag(UI.action("Order the works: " .. c.money(q.due), function()
                    yes_no(c, "Order the works?", d.name .. "\n" .. c.money(q.due) .. " from BuckMe.\nWhat is taken down is not paid back. Your furniture stays where it is." .. (q.over and "\n" .. q.over or ""), function()
                        local _, said = v:order(id, d.number)
                        c.done(said)
                    end)
                end), "primary")
            else
                rows[#rows + 1] = UI.info("Still to pay", c.money(q.due) .. ". You have " .. c.money(math.max(0, has)) .. " on BuckMe: pay a part now, the rest later.")
                for _, n in ipairs(Page.STEPS) do
                    if n < q.due and n <= has then
                        rows[#rows + 1] = UI.action("Pay " .. c.money(n) .. " ahead", function()
                            yes_no(c, "Pay ahead?", c.money(n) .. " from BuckMe, for the works of this villa.\nYou can take it back as long as no works used it.", function()
                                local ok, why = v:pay(id, n)
                                c.done(ok and (c.money(n) .. " paid ahead for the works.") or why)
                            end)
                        end)
                    end
                end
            end
        end
    elseif q.no then rows[#rows + 1] = UI.info("Not possible", q.no .. (q.help and q.help ~= "-" and " " .. q.help or "")) end
    if d.number and not q.now then
        rows[#rows + 1] = c.tag(UI.action("Delete this plan", function()
            yes_no(c, "Delete this plan?", d.name .. "\nIn another save where this villa was built with it, the house as it was sold will stand again.", function()
                c.done(v:forget(id, d.number) and "The plan is deleted." or "The plan could not be deleted. Try again in a moment.")
            end)
        end), "danger")
    end
    return rows
end

function Page.rows(c, v, id)
    local UI, rows, list = c.UI, {}, v:designs(id)
    local drawn = #list - 1
    if drawn == 0 then
        rows[1] = UI.info("Your own plan", "Draw it in VCL Studio (Villas). Close the game, then \"Send to the game\". It arrives here with its price.")
    end
    for _, d in ipairs(list) do
        -- (its key is its number: the name says "(now)" once it is built, and he was sent back from its page)
        rows[#rows + 1] = c.tag(UI.submenu(d.name .. (d.now and " (now)" or ""), c.lazy(UI, d.name, function() return plan_page(c, v, id, d) end)), "letting", { key = "plan:" .. (d.number or 0) })
    end
    local ahead = v:_record(id).ahead
    if ahead > 0 then
        rows[#rows + 1] = UI.info("Paid ahead", c.money(ahead))
        rows[#rows + 1] = UI.action("Take this money back", function()
            local n = v:give_back(id)
            c.done(n and (c.money(n) .. " waits for you. Collect it at the top of the side menu, or under More on the tablet.") or "Not possible right now. Try again in a moment.")
        end)
    end
    if drawn > 0 then rows[#rows + 1] = UI.info("Plans kept", drawn .. " of " .. v.texts.link.EACH .. " from VCL Studio, for all your saves") end
    return rows
end
-- The row on the page of the home, or nil: it is no villa.
function Page.row(c, v, id)
    if not v:is(id) or not v.c or not v.texts then return nil end
    return c.tag(c.UI.submenu("Building works", c.lazy(c.UI, "Building works", function() return Page.rows(c, v, id) end)), "letting", { key = "works:" .. id })
end

return require("vcl_memory").page("vcl_villa_pages", Page)
