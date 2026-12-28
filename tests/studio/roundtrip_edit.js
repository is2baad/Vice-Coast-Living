// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// Used by tests/studio_roundtrip.py: plays the part of VCL Studio on a project exported by the game.
//   node roundtrip_edit.js <project in> <project out>
// Checks that opening and saving changes nothing, then moves the first item by one metre along x and adds one.
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const P = require(path.join(path.dirname(path.dirname(__dirname)), 'studio', 'js', 'vcl-project.js'));

const input = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const res = P.check(input);
assert.equal(res.ok, true, 'the Studio refuses the game\'s project: ' + res.code);
const same = P.pack(P.expand(input));
assert.deepEqual(same.items, input.items, 'open then save changed the items');
assert.deepEqual(same.models, input.models);
assert.deepEqual(same.zones, input.zones);
assert.deepEqual(same.floors, input.floors);
assert.deepEqual(same.frame, input.frame);

const doc = P.expand(input);
doc.items[0].x = P.r2(doc.items[0].x + 1);
doc.items.push({ id: 999, model: doc.items[1].model, x: -6.5, y: 0.75, z: doc.items[1].z, angle: 123.4, flags: 2 + 5 * 4 });
fs.writeFileSync(process.argv[3], JSON.stringify(P.pack(doc)));
console.log('studio: ' + input.items.length + ' items read, ' + doc.items.length + ' written');
