-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- What the script loads, in bytes of its source: tests/run.py makes each module say so as it is compiled. For vcl_budget.test.luau.
local L = { bytes = 0, names = {} }
function L.add(name, bytes)
    L.bytes += bytes
    L.names[#L.names + 1] = name
end
return L
