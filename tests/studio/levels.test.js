// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// Homes on several levels, without a browser:  node tests/studio/levels.test.js
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const studio = path.join(path.dirname(path.dirname(__dirname)), 'studio', 'js');
const P = require(path.join(studio, 'vcl-project.js'));
global.window = global;
require(path.join(studio, 'catalog-data.js'));
const L = require(path.join(studio, 'levels.js'));
const A = require(path.join(studio, 'autodesign.js'));
const cat = P.Catalog(global.VCL_CATALOG), defOf = (m) => cat.def(m);

let passed = 0;
function test(name, fn) {
  try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e).toString().slice(0, 900)); process.exitCode = 1; }
}
const codes = (home) => L.check(home, defOf).map((f) => f.code);
const SHIP = 'prefab_am_cargo_ship_s_stair_set_01', CLOSED = 'prefab_am_bridge_int_stairs_02a';
const freeze = (v) => { if (v && typeof v === 'object') { Object.values(v).forEach(freeze); Object.freeze(v); } return v; };
// two bare levels of 8 x 6 m, 2.77 m apart, a stair along the left wall
function two() {
  let h = L.create({ id: 'duplex', name: 'Duplex', width: 8, depth: 6, height: 2.5 });
  h = L.addLevel(h, { storey: 2.77 });
  return L.addStair(h, { model: SHIP, from: 'L1', to: 'L2', x: -3.2, y: 1.15, angle: 0 });
}
const wall = (home, id, x1, y1, x2, y2, openings) => { const d = P.expand(L.levelProject(home, id)); d.walls.push({ x1, y1, x2, y2, z: 0, style: 'k', openings: openings || [] }); d.wallsKnown = true; return L.setPlan(home, id, P.pack(d)); };
const put = (home, id, model, x, y) => { const d = P.expand(L.levelProject(home, id)); d.items.push({ id: 1, model, x, y, z: 0, angle: 0, flags: 0 }); return L.setPlan(home, id, P.pack(d)); };

test('two levels and a stair: sound, plain JSON, and nothing given is changed', () => {
  const h = freeze(two());
  assert.deepEqual(L.check(h, defOf), []);
  assert.deepEqual(JSON.parse(JSON.stringify(h)), h);
  assert.deepEqual(h.levels.map((l) => [l.id, l.name, l.z, l.height]), [['L1', 'Ground floor', 0, 2.5], ['L2', 'Floor 1', 2.77, 2.5]]);
  L.addLevel(h); L.duplicateLevel(h, 'L1'); L.removeLevel(h, 'L2'); L.moveStair(h, 'S1', { x: 0 }); L.removeStair(h, 'S1'); L.setHeights(h, 'L1', { storey: 3 });
});

test('levels: above, below, duplicated, removed, other heights', () => {
  let h = L.addLevel(two(), { below: true, storey: 2.6, height: 2.3 });
  assert.deepEqual(h.levels.map((l) => [l.name, l.z]), [['Basement', -2.6], ['Ground floor', 0], ['Floor 1', 2.77]]);
  h = L.duplicateLevel(put(h, 'L2', 'prop_fine_bed_double_10a', 2, 4), 'L2');
  const top = h.levels[3];
  assert.equal(top.name, 'Floor 2');
  assert.equal(top.z, 5.47);
  for (const l of h.levels) assert.match(l.project.property.id, /^free\./, 'opens in the Studio as a free plan');
  assert.deepEqual(top.project.items, L.levelProject(h, 'L2').items);
  assert.notEqual(top.project.property.id, L.levelProject(h, 'L2').property.id);
  const moved = put(h, top.id, 'prop_fine_bed_double_10a', -2, 4);
  assert.equal(L.levelProject(moved, 'L2').items.length, 1, 'the copy lives its own life');
  const lifted = L.setHeights(h, 'L1', { storey: 3.21 });
  assert.deepEqual(lifted.levels.map((l) => l.z), [-2.6, 0, 3.21, 5.91]);
  const deeper = L.setHeights(h, h.levels[0].id, { storey: 3 });
  assert.deepEqual(deeper.levels.map((l) => l.z), [-3, 0, 2.77, 5.47]);
  const less = L.removeLevel(h, 'L2');
  assert.deepEqual(less.levels.map((l) => l.z), [-2.6, 0, 2.77]);
  assert.equal(less.stairs.length, 0, 'its stairs go with it');
  assert.throws(() => L.removeLevel(h, 'L1'), /front door/);
  assert.throws(() => L.removeLevel(L.create({}), 'L1'), /at least one/);
  assert.throws(() => L.addLevel(L.addLevel(h)) && L.addLevel(L.addLevel(L.addLevel(h))), /at most 5/);
  assert.throws(() => L.duplicateLevel(h, 'L9'), /no level L9/);
});

test('the opening, the landings and the railing follow the stair, turned as well', () => {
  for (const angle of [0, 90, 180, 270]) {
    const h = L.moveStair(two(), 'S1', { x: 0, y: 3, angle }), s = h.stairs[0], o = L.opening(h, s), land = L.landing(s), rails = L.railing(h, s);
    const up = [-Math.sin(P.rad(angle)), Math.cos(P.rad(angle))], along = (p) => (p[0] - s.x) * up[0] + (p[1] - s.y) * up[1];
    assert.ok(along(land.footAt) < 0 && along(land.headAt) > 3.87, 'foot before, head after');
    assert.equal(P.overlap(land.head, o), false);
    assert.equal(P.overlap(land.foot, L.body(s)), false);
    assert.equal(rails.length, 3);
    assert.ok(Math.abs(rails[0].length - o.length) < 0.02 && Math.abs(rails[2].length - o.width) < 0.02);
    for (const r of rails) assert.ok(along([(r.x1 + r.x2) / 2, (r.y1 + r.y2) / 2]) < 3.8, 'no rail where one steps off');
    // headroom over the first step under the edge of the opening
    const m = L.stairOf(s.model);
    assert.ok(2.77 - 0.27 - m.rise * o.y0 / m.run >= L.LIMITS.headroom - 0.01, 'headroom');
  }
});

test('the shortlist of stairs: regular steps, boxes that hold them, models placed foot on the floor', () => {
  assert.ok(L.STAIRS.length >= 5);
  for (const m of L.STAIRS) {
    const rise = m.rise / m.steps, going = m.run / m.steps;
    assert.ok(rise > 0.17 && rise < 0.215 && going >= 0.19 && going < 0.3, m.model + ' ' + rise + ' ' + going);
    assert.ok(m.box[3] - m.box[1] >= m.run - 0.01 && m.box[2] - m.box[0] >= m.width, m.model);
    assert.equal(m.seen, false);
  }
});

test('faults: wrong rise, no room, partitions, furniture, two stairs in one place', () => {
  const h = two(), has = (home, code) => assert.ok(codes(home).includes(code), code + ' in ' + codes(home));
  has(L.setHeights(h, 'L1', { storey: 3 }), 'rise');
  assert.match(L.check(L.setHeights(h, 'L1', { storey: 3 }), defOf).find((f) => f.code === 'rise').text, /climbs 2.77 m but there are 3 m/);
  has(L.moveStair(h, 'S1', { x: -3.6 }), 'outside');
  has(L.moveStair(h, 'S1', { y: 0.5 }), 'outside');                                  // no room to step on
  has(L.moveStair(h, 'S1', { y: 2 }), 'outside');                                    // no room to step off
  has(wall(h, 'L1', -4, 3, -1, 3), 'wall');
  has(wall(h, 'L2', -4, 3, -1, 3), 'wall');
  has(put(h, 'L1', 'prop_fine_bed_double_10a', -3, 3), 'furniture');
  has(put(h, 'L2', 'prop_fine_bed_double_10a', -3, 3), 'furniture');
  has(L.addStair(h, { model: SHIP, from: 'L1', to: 'L2', x: -2.6, y: 1.15 }), 'stairs');
  has(L.setHeights(h, 'L1', { height: 2.75 }), 'storey');
  has(L.setHeights(h, 'L2', { height: 1.9 }), 'height');
  const three = L.addLevel(h, { storey: 2.77 });
  has(L.addStair(three, { model: SHIP, from: 'L1', to: 'L3', x: 3, y: 1.15 }), 'order');
  assert.deepEqual(L.check({ format: 'x' }, defOf).map((f) => f.code), ['format']);
  const broken = two(); broken.levels[1].project.items = 'no';
  assert.deepEqual(codes(broken), ['format']);
  assert.throws(() => L.addStair(h, { model: 'nothing', from: 'L1', to: 'L2', x: 0, y: 0 }), /Unknown stair/);
});

test('the way from the front door: through the levels, stopped by a partition, by a missing stair', () => {
  const h = two();
  let r = L.route(h, defOf);
  assert.equal(r.ok, true);
  assert.deepEqual(r.levels[1].way, ['L1', 'S1', 'L2']);
  assert.ok(Math.abs(r.levels[1].stairs - Math.hypot(2.77, 3.87)) < 0.02);
  r = L.route(L.removeStair(h, 'S1'), defOf);
  assert.deepEqual([r.ok, r.levels[0].reached, r.levels[1].reached], [false, true, false]);
  assert.ok(codes(L.removeStair(h, 'S1')).includes('unreachable'));
  // the foot of the stair shut off on the ground floor, then with a doorway
  assert.equal(L.route(wall(h, 'L1', -2, 0, -2, 6), defOf).levels[1].reached, false);
  assert.equal(L.route(wall(h, 'L1', -2, 0, -2, 6, [{ at: 0, width: 1 }, { at: 5, width: 1 }]), defOf).ok, true);
  assert.equal(L.route(wall(h, 'L1', -2, 0, -2, 6, [{ at: 2.5, width: 1 }]), defOf).levels[1].reached, false, 'a doorway onto the side of the stair is no use');
  // upstairs, a closed room beyond the landing
  const shut = L.route(wall(h, 'L2', 1, 0, 1, 6), defOf);
  assert.equal(shut.levels[1].reached, true);
  assert.equal(shut.levels[1].islands.length, 1);
  assert.ok(codes(wall(h, 'L2', 1, 0, 1, 6)).includes('walk'));
  // a second stair serves that room: the ground floor links the two halves
  const both = L.addStair(wall(h, 'L2', 1, 0, 1, 6), { model: SHIP, from: 'L1', to: 'L2', x: 3.2, y: 1.15 });
  assert.deepEqual(L.check(both, defOf), []);
  // three levels in a row, the stairs one after the other
  const three = L.addStair(L.addLevel(h, { storey: 2.77 }), { model: SHIP, from: 'L3', to: 'L2', x: 3.2, y: 1.15 });
  assert.deepEqual(L.route(three, defOf).levels[2].way, ['L1', 'S1', 'L2', 'S2', 'L3']);
  assert.deepEqual(L.check(three, defOf), []);
});

test('surfaces: the opening is taken off the level above', () => {
  const h = two(), a = L.areas(h), o = L.opening(h, h.stairs[0]);
  assert.deepEqual([a.levels[0].gross, a.levels[0].openings, a.gross], [48, 0, 96]);
  assert.equal(a.levels[1].openings, o.area);
  assert.ok(o.area > 3 && o.area < 6);
  assert.equal(a.net, P.r2(96 - o.area));
});

test('a place for the stair is found by itself, in bare levels and between furnished ones', () => {
  for (const [storey, model] of [[2.77, SHIP], [3.21, CLOSED], [3.31, null]]) {
    let h = L.addLevel(L.create({ width: 8, depth: 7, height: 2.5 }), { storey });
    const s = L.suggestStair(h, 'L1', 'L2', defOf);
    assert.ok(s && (!model || s.model === model), storey + ' ' + (s && s.model));
    assert.deepEqual(L.check(L.addStair(h, s), defOf), []);
  }
  // a furnished home made by Auto Design, a bare floor above: either a sound place or none, never a wrong one
  let found = 0;
  for (const seed of [1, 2, 3]) {
    const p = A.generate({ width: 12, depth: 10, bedrooms: 1, bathrooms: 1, density: 'minimal', seed, count: 1 }).proposals[0];
    const h = L.addLevel(L.create({ project: p.project, height: 2.5 }), { storey: 2.82 }), s = L.suggestStair(h, 'L1', 'L2', defOf);
    if (s) { found++; assert.deepEqual(L.check(L.addStair(h, s), defOf), []); }
  }
  assert.ok(found >= 1, found + ' of 3');
  const small = L.addLevel(L.create({ width: 3, depth: 3, height: 2.5 }), { storey: 2.77 });
  assert.equal(L.suggestStair(small, 'L1', 'L2', defOf), null);
  assert.equal(L.suggestStair(L.setHeights(small, 'L1', { storey: 4 }), 'L1', 'L2', defOf), null);
});

test('the game: several levels are refused in plain words, one level goes as an ordinary plan', () => {
  const no = L.toRemote(two(), 'tower.a@1');
  assert.equal(no.ok, false);
  assert.equal(no.code, 'several_levels');
  assert.match(no.text, /The game builds one level only/);
  assert.equal(L.toRemote(L.addLevel(L.create({})), 'tower.a@1').ok, false, 'without a stair too');
  const one = L.toRemote(L.create({ width: 8, depth: 6 }), 'tower.a@1');
  assert.equal(one.ok, true);
  assert.deepEqual(one, P.toRemote(L.create({ width: 8, depth: 6 }).levels[0].project, 'tower.a@1', 'Home on several levels'));
  assert.equal(P.toRemote(L.levelProject(two(), 'L2'), 'tower.a@1').ok, true, 'a level by itself');
  assert.equal(L.toRemote({}, 'tower.a@1').code, 'format');
  assert.equal(P.check(two()).ok, false, 'nor can the file be taken for an ordinary project');
});

console.log(passed + ' passed' + (process.exitCode ? ', some failed' : ', 0 failed') + ' (levels)');
