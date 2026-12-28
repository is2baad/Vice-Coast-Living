-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later WITH GPL-3.0-linking-exception
-- Additional permission for the game: see LICENSE-EXCEPTION.txt
-- Who paints on the canvas of our script. The game gives a script one drawing target and no more: asked twice, it answers with the
-- same one (seen in game on 28 Dec 2026: two televisions showed the last picture painted). So one user at a time: whoever takes it
-- makes the other leave first. Pure: no game call.

local Canvas = { owner = nil }
local leave = nil

-- who: a name ; go: what is run, at once, when another takes the canvas.
function Canvas.take(who, go)
    if Canvas.owner ~= nil and Canvas.owner ~= who then
        local out = leave
        Canvas.owner, leave = nil, nil
        if out then pcall(out) end
    end
    Canvas.owner, leave = who, go
end
function Canvas.free(who)
    if Canvas.owner == who then Canvas.owner, leave = nil, nil end
end
-- Could this one have it without making anybody leave?
function Canvas.open_to(who) return Canvas.owner == nil or Canvas.owner == who end

return Canvas
