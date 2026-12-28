-- SPDX-FileCopyrightText: 2026 is2baad
-- SPDX-License-Identifier: GPL-3.0-or-later
-- The record that asks the game to play a clip (Ports.clip_block), field by field, as VISE documents it.
local T = require("vise_test")
local Ports = require("vcl_ports")

T.test("a clip is asked for with the size, the places and the values VISE documents", function()
    local b = Ports.clip_block({ dict = 0xA1B2C3D4, clip = 0x01020304, phase = 0.5, rate = 1.25, stay = true })
    T.equal(buffer.len(b), 0x90)
    T.equal(buffer.readu32(b, 0x08), 0xA1B2C3D4)
    T.equal(buffer.readu32(b, 0x0C), 0x01020304)
    T.equal(buffer.readf32(b, 0x10), 0.5)
    T.equal(buffer.readf32(b, 0x14), 1.25)
    T.equal(buffer.readf32(b, 0x18), 1)
    T.equal(buffer.readf32(b, 0x20), Ports.CLIP_FADE)
    T.equal(buffer.readf32(b, 0x24), Ports.CLIP_FADE)
    T.equal(buffer.readi32(b, 0x28), -1)
    T.equal(buffer.readu32(b, 0x38), 2)
    T.equal(buffer.readf32(b, 0x50), -1)
end)

T.test("what is not asked for is left at 0, and the usual values are filled in", function()
    local b = Ports.clip_block({ dict = 1, clip = 2 })
    T.equal(buffer.readf32(b, 0x10), 0)
    T.equal(buffer.readf32(b, 0x14), 1)
    T.equal(buffer.readu32(b, 0x38), 0)
    for _, at in ipairs({ 0x00, 0x04, 0x1C, 0x2C, 0x30, 0x34, 0x3C, 0x40, 0x44, 0x48, 0x4C, 0x54, 0x58, 0x5C, 0x60, 0x68, 0x6C, 0x70, 0x78, 0x7C, 0x80, 0x88 }) do
        T.equal(buffer.readu32(b, at), 0)
    end
end)

T.test("every door gesture is asked for by its own name, whatever else its record holds", function()
    local E = require("vcl_entry")
    for _, c in ipairs({ E.CLIPS[1], E.CLIPS[-1], E.LOCKED[1], E.LOCKED[-1], E.PASS }) do
        local far = c.d
        local d, k = Ports.clip_ids(c)
        local want = vise.joaat(c.dict)
        T.equal(d, want < 0 and want + 4294967296 or want)
        want = vise.joaat(c.clip)
        T.equal(k, want < 0 and want + 4294967296 or want)
        T.equal(c.d, far)
    end
end)
