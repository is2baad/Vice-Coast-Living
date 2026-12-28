// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The preview of a home on two levels, in the page:  node tests/studio/levels_ui.test.js
'use strict';
const assert = require('node:assert/strict');
const { openPage, click, button, change, having, walk, textOf } = require('./page.js');
let passed = 0;
function test(name, fn) { try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; } }
const page = openPage(), { V, S, P, byId } = page, L = page.sandbox.VCLLevels, body = page.sandbox.document.getElementById('dialog-body'), buttons = page.sandbox.document.getElementById('dialog-buttons');
const load = (w, d, more) => { V.setMode('2d'); V.load(Object.assign(P.blank('free', 'T', w, d, 2.8), { version: 2 }, more || {})); byId['btn-levels'].onclick(); }, plans = () => having(body, 'lv-plan'), svg = (i) => decodeURIComponent((walk(plans()[i]).find((n) => n.tagName === 'IMG').attrs || {}).src || walk(plans()[i]).find((n) => n.tagName === 'IMG').src);
const pick = (label) => walk(body).find((n) => n.tagName === 'SELECT' && n.attrs && n.attrs['aria-label'] === label);

test('two plans side by side, a stair, its opening, and the checks; the title says it cannot be sent', () => {
  load(9, 7); assert.ok(textOf(body).startsWith('Levels (preview, cannot be sent to the game yet)')); assert.equal(plans().length, 2);
  assert.ok(svg(0).includes('>up<') && !svg(0).includes('>opening<'), 'the stair is below'); assert.ok(svg(1).includes('>opening<') && !svg(1).includes('>up<'), 'the hole is above');
  assert.ok(textOf(plans()[1]).includes('floor at 3.21 m')); assert.ok(textOf(body).includes('The stair fits')); assert.ok(textOf(body).includes('Not seen in the game yet'));
});
test('it only looks: no way to export, open or send, and the open project does not change', () => {
  load(9, 7, { walls: [[-4.5, 4, 1, 4, 0, 'a']] }); const before = JSON.stringify(P.pack(S.doc)), dirty = S.dirty, undo = S.undo && S.undo.length;
  change(pick('Upper level'), 'empty'); change(pick('Stair'), L.STAIRS[4].model); change(pick('Upper level'), 'walls');
  assert.equal(JSON.stringify(P.pack(S.doc)), before); assert.equal(S.dirty, dirty); assert.equal(S.undo && S.undo.length, undo);
  const names = walk(body).concat(walk(buttons)).filter((n) => n.tagName === 'BUTTON').map(textOf); assert.deepEqual([...names], ['Close']);
  change(pick('Upper level'), 'same');
});
test('another stair changes the storey; a stair without room says so instead of being drawn', () => {
  load(9, 7); change(pick('Stair'), L.STAIRS[4].model); assert.ok(textOf(plans()[1]).includes('floor at 2.82 m'), textOf(plans()[1])); change(pick('Stair'), '');
  // too short for the first stair, long enough for a smaller one: that one is taken
  change(pick('Stair'), ''); load(4, 5.5); const text = textOf(body), size = (s) => s.box[3] - s.box[1]; assert.ok(!text.includes('No place')); assert.ok(size(L.STAIRS.find((s) => text.includes(s.name + ':'))) < size(L.STAIRS[0]));
  load(3, 3); assert.ok(textOf(body).includes('No place was found for any of the stairs')); assert.ok(!svg(0).includes('>up<')); assert.ok(textOf(body).includes('cannot be walked to'));
});
test('a furnished home without room for a stair: said, and tried again without its furniture', () => {
  V.load(P.Plans.make('one_bed', '', true)); const n = S.doc.items.length; byId['btn-levels'].onclick(); assert.ok(textOf(body).includes('Try the ground floor without its furniture')); change(pick('Ground floor'), 'bare');
  assert.ok(textOf(body).includes('The stair fits'), textOf(body).slice(-300)); assert.ok(svg(0).includes('>up<')); assert.equal(S.doc.items.length, n); change(pick('Ground floor'), 'full');
});
test('a home that is not one room of its own is told so', () => {
  V.load(P.blank('free', 'T', 9, 7, 2.8)); S.doc.zones[0].x += 2; byId['btn-levels'].onclick(); assert.equal(plans().length, 0); assert.ok(textOf(body).includes('one rectangular room of its own'));
});
console.log(passed + ' passed, ' + (process.exitCode ? 'some' : 0) + ' failed (levels in the page)');
