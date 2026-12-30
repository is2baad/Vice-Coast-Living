-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- As vcl_never_crossed, for what moves a car or makes one: brought to the gate, sent to another building, tried before it is kept.
local X = require("vcl_crossed_world")
for _, name in ipairs({ "gate", "away", "try" }) do X.cut(name) end
for _, name in ipairs({ "swap", "color", "gate", "away", "try" }) do X.sale(name) end
