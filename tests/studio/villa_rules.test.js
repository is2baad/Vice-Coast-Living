// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The rules of a villa in the Studio (js/villa-rules.js) against the game's own answers:  node tests/studio/villa_rules.test.js
// villa-vectors.json holds what core/vcl_villa_plan said of the ready-made villas and of random ones (villa_vectors.py --write).
'use strict';
const assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path');
const ROOT = path.join(__dirname, '..', '..'), R = require(path.join(ROOT, 'studio', 'js', 'villa-rules.js')), { answer } = require('./villa_answers.js');
const { stamp, plans } = JSON.parse(fs.readFileSync(path.join(__dirname, 'villa-vectors.json'), 'utf8'));
let passed = 0;
function test(name, fn) { try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; } }

test('the villas compared here come from the game code as it is now', () => {
  const files = ['vcl_villa_plan', 'vcl_villa_plan_data', 'vcl_windows', 'vcl_villa_price', 'vcl_villa_ground'].map((n) => path.join(ROOT, 'core', n + '.luau'));
  if (!files.every((f) => fs.existsSync(f))) return;                          // the Studio alone
  const text = files.map((f) => fs.readFileSync(f, 'utf8').replace(/--[^\n]*/g, '').replace(/\s+/g, '')).join('');
  assert.equal(require('node:crypto').createHash('sha256').update(text, 'utf8').digest('hex').slice(0, 16), stamp,
    'the game code changed: run tools/build_villa_data.py, then tests/studio/villa_vectors.py 1000, port what differs to js/villa-rules.js, then villa_vectors.py 0 --write');
});
test('the same refusals, the same sentences, the same text and the same pieces as in the game', () => {
  const seen = new Set(); let fine = 0;
  plans.forEach(({ plan, game }, i) => {
    const a = answer(plan), what = 'villa ' + i + ' ' + game.text.slice(0, 60);
    assert.deepEqual(a.list, game.list, what); for (const k of ['ok', 'count', 'text', 'again', 'value', 'works']) assert.equal(a[k], game[k], what + ' ' + k);
    assert.deepEqual(a.facts, game.facts, what); assert.equal(a.wet.length, game.wet, what); assert.equal(a.pieces.length, game.all, what);
    const turn = (v) => (((v + 0.0005) % 360) + 360) % 360 - 0.0005;
    [1, 2, 3, 8].forEach((k, n) => assert.ok(Math.abs(a.pieces.reduce((t, p, q) => t + p[k] * (1 + q % 7), 0) - game.sums[n]) < 0.01, what + ' places ' + k));
    [4, 5, 6].forEach((k, n) => assert.equal(a.pieces.reduce((t, p, q) => t + Math.round(turn(p[k])) * (1 + q % 7), 0), game.sums[4 + n], what + ' angles ' + k));
    fine += a.ok ? 1 : 0; game.list.forEach((q) => seen.add(q[0]));
  });
  assert.ok(plans.length >= 40 && fine >= 5, plans.length + ' ' + fine);
  assert.deepEqual([...seen].sort(), Object.keys(R.TEXTS).sort(), 'every refusal is seen at least once');
});
test('the three ready-made villas pass and say what they are', () => {
  assert.deepEqual(R.presets().slice().sort(), ['coastal', 'mansion', 'suburban']);
  for (const id of R.presets()) { const p = R.get(id), c = R.check(p); assert.deepEqual(c.list, [], id); assert.ok(c.count <= R.MOST); assert.equal(R.encode(R.decode(R.encode(p))), R.encode(p)); }
  assert.ok(R.facts(R.get('coastal')).includes('Ornamental pool: you cannot swim in it'));
});
test('a text that was cut, changed or made too long is not read', () => {
  const t = R.encode(Object.assign(R.get('coastal'), { id: 'custom' }));
  for (const bad of [t.slice(0, -1), t.replace('2600', '2700'), t + '|', 'VV2' + t.slice(3), '', null, 7, t + ' '.repeat(5000), t.replace('custom', 'constructor')]) assert.equal(R.decode(bad), null);
  assert.equal(R.read('VV2|x|1').why, 'version'); assert.equal(R.read('x'.repeat(5000)).why, 'too_big');
});
// The same as tests/luau/tests/vcl_villa_review.test.luau, on this side.
test('numbers no Studio writes are refused here as in the game, and nothing is ever asked for by the thousand', () => {
  const of = (fn) => { const p = R.get('coastal'); p.id = 'custom'; fn(p); return R.read(R.encode(p)).why; }, bays = (fn) => (p) => { p.garage.bays = fn(p.garage.bays); };
  assert.equal(of(() => {}), undefined);
  assert.equal(of((p) => { p.pool.w = -20; }), 'unreadable'); assert.equal(of((p) => { p.pool.w = p.pool.d = 0; }), 'unreadable');
  for (const k of ['panel', 'block', 'pane', 'step']) assert.equal(of((p) => { p.items = [[k, 0, 25, 0, -1, 0]]; }), 'unreadable', k);
  assert.equal(of(bays((b) => [b[0], Object.assign({}, b[1], { n: 1 })])), 'unreadable'); assert.equal(of(bays((b) => [Object.assign({}, b[0], { w: 0 })])), 'unreadable');
  assert.equal(of((p) => { p.fences = [['picket', 0, 0, 9999, 0]]; }), 'unreadable'); assert.equal(of((p) => { p.fences = Array(9).fill(['picket', -150, 5, 150, 5]); }), 'too_big');
  assert.equal(of((p) => { p.slabs = [[0, -150, 0, 150, 300, 'f']]; }), 'too_big'); assert.equal(of((p) => { p.walls = [[0, 0, 5, 9, 5, [['glass', 4, 90]]]]; }), 'unreadable');
  const p = R.get('coastal'); p.id = 'custom'; p.garage.bays[1] = Object.assign({}, p.garage.bays[0], { n: 2 });
  assert.deepEqual(R.check(p).list.map((q) => [q.code, q.src]), [['bay_blocked', 'bay:1']]);
  const q = R.get('coastal'); q.entry = [-3, 13]; assert.deepEqual(R.check(q).list, []);
  for (const w of q.walls) if (w[0] === 0) w.length = 5;
  assert.equal(R.check(q).list[0].text, 'Nobody can walk to this place: the street.');
});
test('every part says which line of the plan it comes from', () => {
  const p = R.get('mansion');
  for (const q of R.parts(p)) { const [k, i, j] = q.src.split(':'), list = { wall: 'walls', open: 'walls', slab: 'slabs', stair: 'stairs', rail: 'rails', post: 'posts', fence: 'fences', item: 'items', face: 'faces' }[k]; if (list) { assert.ok(p[list][i], q.src); if (k === 'open') assert.ok(p.walls[i][5][j], q.src); } else assert.ok(k === 'pool' || k === 'garage', q.src); }
});
console.log('villa_rules: ' + passed + ' tests passed');
