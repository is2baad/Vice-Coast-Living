// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The rules of a parking in the Studio (js/garage-rules.js) against the game's own answers:  node tests/studio/garage_rules.test.js
// parking-vectors.json holds what core/vcl_parking_plan said of the ready-made plans and of random ones (parking_vectors.py --write).
'use strict';
const assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path');
const ROOT = path.join(__dirname, '..', '..'), R = require(path.join(ROOT, 'studio', 'js', 'garage-rules.js')), { answer } = require('./parking_answers.js');
const { stamp, plans } = JSON.parse(fs.readFileSync(path.join(__dirname, 'parking-vectors.json'), 'utf8'));
let passed = 0;
function test(name, fn) { try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; } }
const codes = (plan) => R.check(plan).list.map((q) => q.code), changed = (id, fn) => { const p = R.get(id); fn(p); return p; };

test('the plans compared here come from the game code as it is now', () => {
  const files = ['vcl_parking_plan', 'vcl_workshop_corner', 'vcl_parking_plan_data', 'vcl_windows'].map((n) => path.join(ROOT, 'core', n + '.luau'));
  if (!files.every((f) => fs.existsSync(f))) return;                          // the Studio alone
  const text = files.map((f) => fs.readFileSync(f, 'utf8').replace(/--[^\n]*/g, '').replace(/\s+/g, '')).join('');
  assert.equal(require('node:crypto').createHash('sha256').update(text, 'utf8').digest('hex').slice(0, 16), stamp,
    'the game code changed: run tools/build_parking_data.py, then tests/studio/parking_vectors.py 2000, port what differs to js/garage-rules.js, then parking_vectors.py 0 --write');
});
test('the same refusals, the same sentences, the same text and the same pieces as in the game', () => {
  const seen = new Set(); let fine = 0;
  plans.forEach(({ plan, game }, i) => {
    const a = answer(plan), what = 'plan ' + i + ' ' + game.text.slice(0, 60);
    assert.deepEqual(a.list, game.list, what); assert.equal(a.ok, game.ok, what); assert.equal(a.bare, game.bare, what); assert.equal(a.text, game.text, what); assert.equal(a.again, game.again, what); assert.equal(a.lean, game.lean, what); assert.equal(a.pieces.length, game.pieces, what);
    const turn = (v) => (((v + 0.0005) % 360) + 360) % 360 - 0.0005;
    [1, 2, 3, 8].forEach((k, n) => assert.ok(Math.abs(a.pieces.reduce((t, p, q) => t + p[k] * (1 + q % 7), 0) - game.sums[n]) < 0.01, what + ' places ' + k));
    [4, 5, 6].forEach((k, n) => assert.equal(a.pieces.reduce((t, p, q) => t + Math.round(turn(p[k])) * (1 + q % 7), 0), game.sums[4 + n], what + ' angles ' + k));
    fine += a.ok ? 1 : 0; game.list.forEach((q) => seen.add(q[0]));
  });
  assert.ok(plans.length >= 100 && fine >= 15);
  assert.deepEqual([...seen].sort(), Object.keys(R.TEXTS).sort(), 'every refusal is seen at least once');
});
test('every ready-made plan passes, survives its text, and holds the places its name says', () => {
  const places = { compact4: 4, modern8: 8, luxury12: 13, hotel20: 20, industrial6: 7, collector10: 11, single1: 1, double2: 2, triple3: 4, workshop2: 2 };
  assert.deepEqual(R.presets().slice().sort(), Object.keys(places).sort());
  for (const [id, n] of Object.entries(places)) { const p = R.get(id), c = R.check(p); assert.deepEqual(c.list, [], id); assert.equal(p.bays.length, n); assert.equal(R.encode(R.decode(R.encode(p))), R.encode(p)); assert.ok(p.h >= 3); }
});
test('a workshop place has its corner, drawn as the game builds it', () => {
  for (const id of ['luxury12', 'industrial6', 'triple3', 'collector10']) {
    const p = R.get(id), all = R.dressing(p), at = { x: 0, y: 0, z: 0, heading: 0 };
    assert.equal(all.length, 1); assert.deepEqual(all[0].units.map((u) => u.key), ['tools', 'tyres', 'air', 'shelf'], id); assert.equal(all[0].lamps.length, 2);
    assert.equal(R.check(p).bare, null); assert.equal(R.pieces(p, at, { kit: { workshop: true } }).filter((q) => q.station === 'workshop').length, 12, id);
    assert.equal(R.pieces(p, at, { kit: { repair: true } }).filter((q) => q.station === 'workshop').length, 0);
  }
  assert.deepEqual(R.dressing(R.get('modern8')), []);
});
test('a way that a wall or a pillar closes is not a way', () => {
  assert.deepEqual(codes(changed('compact4', (p) => { p.walls = [[-p.w / 2, 5.95, p.w / 2, 5.95]]; })), ['no_drive_way', 'no_drive_way', 'no_drive_way', 'no_drive_way']);
  assert.ok(codes(changed('compact4', (p) => { p.pillars.push({ x: -3.54, y: 2.64 }); })).includes('no_drive_way'), 'a pillar in front of the arrival');
});
test('a text that was cut, changed or made too long is not read', () => {
  const t = R.encode(R.get('modern8'));
  for (const bad of [t.slice(0, -1), t.replace('260', '270'), t + '|', 'VP2' + t.slice(3), '', null, 7, t + ' '.repeat(5000), t.replace('modern', 'constructor')]) assert.equal(R.decode(bad), null);
  assert.equal(R.read('VP2|x|1').why, 'version'); assert.equal(R.read('x'.repeat(5000)).why, 'too_big');
});

console.log('garage_rules: ' + passed + ' tests passed');
