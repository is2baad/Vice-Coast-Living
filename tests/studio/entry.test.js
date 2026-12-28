// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The ways into a home, in words (js/entry.js):  node tests/studio/entry.test.js
'use strict';
const assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path'), E = require('../../studio/js/entry.js');
let passed = 0;
function test(name, fn) { try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; } }

test('the table: five ways; only the physical one moves nobody, and every other says that one is moved', () => {
  assert.deepEqual(Object.keys(E.WAYS), E.ORDER); assert.deepEqual(E.ORDER.filter((k) => !E.WAYS[k].moved), ['physical']);
  for (const k of E.ORDER.filter((q) => q !== 'physical')) { const t = E.WAYS[k].name + ' ' + E.WAYS[k].text; assert.match(t, /moves you|short fade/, k); assert.ok(!/on foot|continu|seamless|without (a )?(teleport|move)/i.test(t), k); }
  for (const k of ['animated', 'remote']) assert.match(E.WAYS[k].text, /does not stand behind the street door/);
});
test('each home: a street door is animated and falls back to remote, The Borough is a physical room with a hidden move', () => {
  const door = E.of({ id: 'remote.4', room: true, finished: true, atDoor: true }); assert.deepEqual([door.way, door.fallback, door.line, door.front], ['animated', 'remote', 'Animated, falls back to Remote', true]); assert.ok(door.text.includes('short fade')); assert.ok(!door.text.includes('no finish'));
  assert.ok(E.of({ id: 'free', room: true, finished: false, atDoor: true }).text.includes('no finish yet'));
  const site = E.of({ id: 'remote.5', room: true, finished: true, atDoor: true, site: true }); assert.deepEqual([site.way, site.fallback, site.line, site.front], ['physical', 'remote', 'Physical, falls back to Remote', true]);
  const free = E.of({ id: 'free', room: true }); assert.equal(free.line, 'Not at a door yet. Then: Animated, falls back to Remote'); assert.equal(free.way, 'animated');
  for (const seen of [true, false]) { const b = E.of({ id: 'borough.apt1', unit: true, seen }); assert.deepEqual([b.way, b.fallback, b.front], ['inside', null, false]); assert.match(b.line, /^Physical room, short hidden move$/); assert.equal(b.text.includes('Nobody has seen'), !seen); }
  assert.equal(E.of({ id: 'capri.villa' }).way, 'physical'); assert.equal(E.of({ id: 'x' }).way, null); assert.equal(E.of().way, null);
});
test('the game calls its ways the same', () => {
  const read = (n) => path.join(__dirname, '..', '..', 'core', n + '.luau');
  assert.match(fs.readFileSync(read('vcl_methods'), 'utf8'), /remote/); if (fs.existsSync(read('vcl_entry'))) assert.match(fs.readFileSync(read('vcl_entry'), 'utf8'), /"animated"/);
});
console.log(passed + ' passed, ' + (process.exitCode ? 'some' : 0) + ' failed (ways in)');
