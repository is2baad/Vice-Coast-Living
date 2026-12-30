-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- The rows of a home paid for in parts, and of the money that waits for the player (vcl_payments).
-- ctx, from vcl_menu: UI, tag, money(n), lazy(UI, title, fill), done(text) (says it and closes the page), room(id) (optional).
-- Common subset of Luau and Lua 5.1. Player-facing strings are in English.

local Page = {}

Page.WHY = {
    verify_first = "A payment was cut when the game stopped. Answer it first, in Maintenance.",
    insufficient = "Not enough money on BuckMe. Nothing was taken.",
    bank_busy = "The bank is not answering right now. Try again in a moment.",
    save_failed = "It could not be saved. No money moved. Try again in a moment.",
    save_full = "Your save cannot hold one more home. Nothing was taken. Sell a home or end a lease first.",
    too_many = "You are already paying for three homes. Finish or cancel one first.",
    full = "BuckMe is full. Spend some money, then collect the rest here.",
}
function Page.say(code) return Page.WHY[code] or "Not possible right now. Try again in a moment." end

local function collect(parts, ctx)
    local got, code = parts:collect()
    if not got then return ctx.done(Page.say(code)) end
    local left = parts.pay:waiting()
    ctx.done(ctx.money(got) .. " paid to BuckMe." .. (left > 0 and (" " .. ctx.money(left) .. " still waiting for you.") or ""))
end
local function waiting(parts, ctx)
    return ctx.tag(ctx.UI.action(ctx.money(parts.pay:waiting()) .. " waiting for you: collect", function() collect(parts, ctx) end), "primary")
end

local function give_up(parts, ctx, id, name)
    return ctx.tag(ctx.UI.action("Cancel and get the money back", function()
        local paid = parts:paid(id) or 0
        ctx.UI.confirm("Cancel this purchase?", name .. "\nYou get back all you paid: " .. ctx.money(paid) .. ".\nWhat BuckMe cannot hold waits for you in this menu.", function(yes)
            if not yes then return end
            local back, code = parts:cancel(id)
            ctx.done(back and ("Cancelled. " .. ctx.money(back) .. " comes back to you.") or Page.say(code))
        end)
    end), "danger")
end

function Page.top(parts, ctx)
    local rows = {}
    if parts.pay:waiting() > 0 then rows[1] = waiting(parts, ctx) end
    for _, id in ipairs(parts:list()) do
        if not parts.core.index[id] then
            rows[#rows + 1] = ctx.UI.submenu("A home no longer for sale", ctx.UI.menu("A home no longer for sale", {
                ctx.UI.info("Paid so far", ctx.money(parts:paid(id) or 0)), give_up(parts, ctx, id, "This home is no longer for sale.") }))
        end
    end
    return rows
end

local function pay(parts, ctx, row, amount)
    local UI = ctx.UI
    -- Sold with its furniture, and no room for it in the save: said before anything is paid.
    if ctx.room then
        local ok, room = pcall(ctx.room, row.id)
        if ok and room == false then return UI.notify(require("vcl_memory").part("vcl_guide_listings").WHY.furniture) end
    end
    local now, paid = parts.core.bank.balance(), parts:paid(row.id) or 0
    if now >= 0 and now < amount then return UI.notify(Page.say("insufficient")) end
    local last = paid + amount >= row.amount
    UI.confirm("Make this payment?", row.name .. "\n" .. ctx.money(amount) .. " from BuckMe.\n"
        .. (last and "It is the last payment: the home is yours." or ("Paid after it: " .. ctx.money(paid + amount) .. " of " .. ctx.money(row.amount) .. "."))
        .. (now >= 0 and ("\nLeft on BuckMe: " .. ctx.money(now - amount) .. ".") or ""), function(yes)
        if not yes then return end
        local ok, code = parts:take(row.id, amount)
        if not ok then return ctx.done(Page.say(code)) end
        -- (the last one: Core has said that the home is his)
        if code ~= "yours" then ctx.done("Payment made. Paid so far: " .. ctx.money(paid + amount) .. " of " .. ctx.money(row.amount) .. ".") end
    end)
end

function Page.home(parts, ctx, row, rows)
    local UI = ctx.UI
    local paid = parts:paid(row.id) or 0
    local left = math.max(0, row.amount - paid)
    rows[#rows + 1] = UI.info("Paying in parts", "Price " .. ctx.money(row.amount) .. ". Paid so far " .. ctx.money(paid) .. ".")
    rows[#rows + 1] = UI.info("Why", "BuckMe cannot hold the whole price. The home is yours with the last payment.")
    rows[#rows + 1] = ctx.tag(UI.submenu("Make a payment", ctx.lazy(UI, "Make a payment", function()
        local has, out = parts.core.bank.balance(), {}
        if has < 0 then return { UI.info("Not now", Page.say("bank_busy")) } end
        for _, n in ipairs(parts.STEPS) do
            if n < left and n <= has then out[#out + 1] = UI.action("Pay " .. ctx.money(n), function() pay(parts, ctx, row, n) end) end
        end
        if left > 0 and left <= has then out[#out + 1] = UI.action("Pay everything left: " .. ctx.money(left), function() pay(parts, ctx, row, left) end) end
        if #out == 0 then out[1] = UI.info("Not enough money", "The smallest payment is " .. ctx.money(math.min(left, parts.STEPS[1])) .. ". You have " .. ctx.money(has) .. " on BuckMe.") end
        return out
    end)), "primary")
    if paid > 0 then rows[#rows + 1] = give_up(parts, ctx, row.id, row.name) end
    if parts.pay:waiting() > 0 then rows[#rows + 1] = waiting(parts, ctx) end
end

return require("vcl_memory").page("vcl_payments_pages", Page)
