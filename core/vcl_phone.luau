-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- VCL on the player's phone: one tile on the home screen of the game's phone, which opens the real-estate screen.
-- Logic only. The phone is reached through `port` (VISE's phone bridge); the screen itself belongs to the caller.
--
-- The tile can only be added while VISE's phone bridge is ready, so it is asked for again every few seconds until
-- it is accepted. A red dot on the tile says that something is waiting for the player (a tenant, a repair...).
-- Common subset of Luau and Lua 5.1. Tested outside the game.

local Phone = {}
Phone.__index = Phone

Phone.ID = "vice_coast_living"
Phone.LABEL = "Vice Coast"
Phone.ICON = "vcl_assets/icon-home.png"     -- relative to the scripts folder, as VISE reads it
Phone.RETRY = 5         -- seconds between two attempts to add the tile
Phone.DELAY = 0.25      -- seconds between the tap and our screen (the key that tapped must be released)
Phone.AGAIN = 1         -- seconds during which a second launch is ignored (the phone repeats the event)

-- opts: port { register(opts) -> id or nil, reason ; update() ; dot(id, on) } ; open(from) ; busy() -> boolean ;
--       news() -> number of things waiting (optional) ; log(text)
function Phone.new(opts)
    local self = setmetatable({}, Phone)
    self.port, self.open, self.busy, self.news = opts.port, opts.open, opts.busy, opts.news
    self.log = opts.log or function() end
    self.id, self.wait, self.said = nil, 0, nil
    self.launch, self.quiet, self.dot = nil, 0, false
    return self
end

function Phone:installed() return self.id ~= nil end

local function register(self)
    local ok, id, reason = pcall(self.port.register, {
        id = Phone.ID, label = Phone.LABEL, icon_path = Phone.ICON,
        on_open = function()
            if self.quiet > 0 then return end
            self.launch, self.quiet = Phone.DELAY, Phone.AGAIN
        end,
    })
    if ok and id then
        self.id = id
        self.log("VCL|PHONE|TILE|ready|" .. tostring(id))
        return
    end
    local why = tostring(ok and (reason or "refused") or id)
    if why ~= self.said then            -- said once per reason, not every five seconds
        self.said = why
        self.log("VCL|PHONE|TILE|not yet|" .. why)
    end
end

function Phone:tick(dt)
    dt = dt or 0
    local port = self.port
    if not port then return end
    if port.update then pcall(port.update) end      -- lets the bridge deliver the taps on our tile
    if not self.id then
        self.wait = self.wait - dt
        if self.wait <= 0 then
            self.wait = Phone.RETRY
            register(self)
        end
    end
    if self.quiet > 0 then self.quiet = self.quiet - dt end
    if self.launch then
        self.launch = self.launch - dt
        if self.launch <= 0 then
            self.launch = nil
            if self.busy and self.busy() then
                self.log("VCL|PHONE|OPEN|ignored|a menu is already open")
            else
                local ok, err = pcall(self.open, "phone")
                self.log("VCL|PHONE|OPEN|" .. (ok and "ok" or ("error|" .. tostring(err))))
            end
        end
    end
    if self.id and self.news and port.dot then
        local on = (tonumber(self.news()) or 0) > 0
        if on ~= self.dot then
            self.dot = on
            pcall(port.dot, self.id, on)
            self.log("VCL|PHONE|DOT|" .. tostring(on))
        end
    end
end

return Phone
