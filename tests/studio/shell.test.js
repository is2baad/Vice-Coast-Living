// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The room the game builds, piece by piece (js/build.js), and its ceiling lights (js/lighting.js):  node tests/studio/shell.test.js
// shell-vectors.json holds what the game's own code answered for 60 random homes (tests/studio/shell_vectors.py --write).
'use strict';
const assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path');
const JS = path.join(__dirname, '..', '..', 'studio', 'js'), P = require(path.join(JS, 'vcl-project.js')), B = require(path.join(JS, 'build.js')), L = require(path.join(JS, 'lighting.js')), answer = require('./shell_pieces.js');
const { stamp, homes: HOMES } = JSON.parse(fs.readFileSync(path.join(__dirname, 'shell-vectors.json'), 'utf8'));
let passed = 0;
function test(name, fn) { try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; } }
const near = (a, b, tol, what) => assert.ok(Math.abs(a - b) <= tol, what + ': ' + a + ' is not ' + b);

test('the homes compared here come from the game code as it is now', () => {
  // The game code changes on its own: this says so, instead of a Studio that goes on counting and drawing the old rooms.
  const text = ['vcl_shell', 'vcl_windows', 'vcl_lighting', 'vcl_room_lamps', 'vcl_architect', 'vcl_inner_doors', 'vcl_finishes'].map((n) => fs.readFileSync(path.join(JS, '..', '..', 'core', n + '.luau'), 'utf8').replace(/--[^\n]*/g, '').replace(/\s+/g, '')).join('');
  assert.equal(require('node:crypto').createHash('sha256').update(text, 'utf8').digest('hex').slice(0, 16), stamp, 'the game code changed: run tests/studio/shell_vectors.py 2000, port what differs to js/build.js or js/lighting.js, then run it with 0 --write');
});
test('every home is made of the same pieces as in the game, at the same places', () => {
  let windows = 0, plain = 0, doors = 0, cores = 0;
  HOMES.forEach((c, n) => {
    const r = answer(c), g = c.game, what = 'home ' + n, kinds = {};
    for (const p of r.list) kinds[p[7]] = (kinds[p[7]] || 0) + 1;
    assert.equal(r.list.length, g.pieces, what); assert.deepEqual(kinds, g.kinds, what); assert.deepEqual([r.plain, r.doors, r.walls], [g.plain, g.doors, g.walls], what); near(r.height, g.height, 1e-9, what);
    [1, 2, 3].forEach((k, i) => near(r.list.reduce((t, p, q) => t + p[k] * (1 + q % 7), 0), g.sums[i], 0.002, what + ' places ' + k));
    const turn = (a) => Math.round((((a + 0.0005) % 360) + 360) % 360 - 0.0005);
    [4, 5, 6].forEach((k, i) => assert.equal(r.list.reduce((t, p, q) => t + turn(p[k]) * (1 + q % 7), 0), g.sums[3 + i], what + ' angles ' + k));
    windows += kinds.window || 0; plain += g.plain ? 1 : 0; doors += g.doors; cores += r.walls.reduce((a, b) => a + b, 0);
  });
  assert.ok(HOMES.length >= 60 && windows > 20 && plain > 0 && doors > 5 && cores > 100, 'the homes cover windows, large rooms, doors and partitions');
});
test('the ceiling lights hang where the game hangs them, with the same lamps and strength', () => {
  let n = 0;
  for (const c of HOMES) {
    const mine = B.lamps(c.w, c.d, { finish: c.finish, walls: c.walls, items: c.items, height: c.game.height }); assert.equal(mine.length, c.game.lamps.length);
    mine.forEach((l, i) => { const g = c.game.lamps[i]; assert.equal(l.lamp.model, g[0]); [l.x, l.y, l.z].forEach((v, k) => near(v, g[k + 1], 1e-4, 'lamp')); assert.equal(l.glow ? l.glow[0] : 0, g[4]); n++; });
  }
  assert.ok(n > 300);
});
test('the weight of a project is the sum of all that: room, partitions with what is not drawn, doors, furniture', () => {
  let n = 0;
  for (const c of HOMES) {
    const p = P.blank('free', 'T', c.w, c.d, 2.8); p.finish = c.finish; const doc = P.expand(p); doc.finish = c.finish; doc.walls = c.walls.map((w, i) => Object.assign({ id: 1000 + i }, w)); doc.items = c.items.map((it, i) => Object.assign({ id: i + 1, z: 0, angle: 0, flags: 0 }, it));
    const room = P.roomOf(doc); if (!room || Math.abs(room.w - c.w) > 1e-6 || Math.abs(room.d - c.d) > 1e-6) continue;       // a size the game rounds
    n++; assert.equal(P.weight(doc), c.game.pieces + c.game.walls.reduce((a, b) => a + b, 0) + c.game.doors + c.items.length);
  }
  assert.ok(n > 20, n + ' homes compared');
});
test('what a piece of furniture says of its room; a size the game refuses; an unknown finish', () => {
  assert.deepEqual(['prop_am_bed_queen_04a', 'mint_bed_bedpillow_01', 'prop_am_sofa_01a', 'x_table_dining_1', 'prop_am_toilet_05a', 'chair', null].map(L.kind), ['bed', null, 'seats', 'table', 'bath', null, null]);
  assert.equal(B.plan(2, 6), null); assert.equal(B.plan(26, 6), null); assert.equal(B.plan(6, 5, { finish: { walls: 'constructor', light: 'nope' } }).list.length, B.plan(6, 5).list.length);
});
test('the trim: boards added to the same room, first to go when there are too many pieces, never across a door or a glazed opening', () => {
  const at = (w, d, trim, windows) => B.plan(w, d, { finish: { walls: 'white', floor: 'oak', ceiling: 'white', light: 'warm', trim, windows } }), boards = (r) => r.list.filter((p) => p.kind === 'trim');
  const bare = at(11.5, 8.5), two = 'b-2.90wc;b2.90wc';
  for (const trim of [undefined, 'none', 'gold']) assert.deepEqual(at(11.5, 8.5, trim), bare);
  for (const [trim, n] of [['wood', 14], ['wood_cornice', 28]]) for (const windows of [undefined, two]) {
    const r = at(11.5, 8.5, trim, windows); assert.equal(boards(r).length, n); assert.deepEqual(r.list.filter((p) => p.kind !== 'trim'), at(11.5, 8.5, undefined, windows).list);
  }
  const big = [12, 14, 16, 18, 20, 25].map((s) => at(s, s, 'wood_cornice')); assert.ok(big.some((r) => r.plain.join() === 'trim')); assert.ok(big.every((r) => !r.plain.length || (r.plain[0] === 'trim' && !boards(r).length)));
  // run: the stretch of wall a board shows on, for the 3D view: inside the wall, clear of the door and of the glass
  for (const p of boards(at(6, 5, 'wood_cornice', 'b0.00bn'))) {
    const len = p.side === 'f' || p.side === 'b' ? 6 : 5, [a, b] = p.run; assert.ok(a >= 0 && b <= len + 1e-9 && b - a > 0.05 && b - a <= 3 + 1e-9);
    if (p.side === 'b') assert.ok(b <= 3 - 2.015 + 1e-9 || a >= 3 + 2.015 - 1e-9);
    if (p.side === 'f' && p.z < 1) assert.ok(b <= 2.4 + 1e-9 || a >= 3.6 - 1e-9);
  }
  assert.equal(B.plan(6, 5, { finish: { floor: 'oak', trim: 'wood' } }).list.filter((p) => p.kind === 'trim').length, 0, 'bare walls');
});
console.log(passed + ' passed, ' + (process.exitCode ? 'some' : 0) + ' failed (the room as the game builds it)');
