// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// Circulation check, without a browser:  node tests/studio/walk.test.js
'use strict';
const assert = require('node:assert/strict');
const path = require('node:path');
const P = require(path.join(path.dirname(path.dirname(__dirname)), 'studio', 'js', 'vcl-project.js'));

let passed = 0;
function test(name, fn) {
  try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.message)); process.exitCode = 1; }
}
// a free plan 8 x 6 m: x from -4 to 4, y from 0 to 6, the entrance at the origin
const home = () => P.expand(P.blank('free.walk', 'Walk', 8, 6, 2.8));
const BOX = (w, d, h, z0) => ({ min: [-w / 2, -d / 2, z0 || 0], max: [w / 2, d / 2, (z0 || 0) + h] });
const DEFS = { sofa: BOX(2, 0.9, 0.8), rug: BOX(3, 2, 0.02), lamp: BOX(0.6, 0.6, 0.3, 2.3), cube: BOX(1, 1, 1), bar: BOX(8, 0.5, 1) };
const defOf = (m) => DEFS[m] || null;
const item = (model, x, y, angle) => ({ id: Math.random(), model, x, y, z: 0, angle: angle || 0, flags: 0 });
const wall = (x1, y1, x2, y2, openings) => ({ x1, y1, x2, y2, z: 0, style: 'a', openings: openings || [] });

test('an empty home: all of the floor a person can stand on is reached', () => {
  const r = P.walk(home(), null, defOf);
  assert.equal(r.ok, true);
  assert.equal(r.entryBlocked, false);
  assert.ok(Math.abs(r.share - 1) < 1e-9);
  // 8 x 6 less a 0.3 m band along every wall: about 7.4 x 5.4
  assert.ok(r.area > 36 && r.area < 42, 'area ' + r.area);
});

test('a rug and a ceiling lamp block nothing; a sofa takes floor but leaves the room reachable', () => {
  const d = home();
  const empty = P.walk(d, null, defOf).area;
  d.items.push(item('rug', 0, 3), item('lamp', 1, 2));
  assert.equal(P.walk(d, null, defOf).area, empty);
  d.items.push(item('sofa', 0, 3));
  const r = P.walk(d, null, defOf);
  assert.equal(r.ok, true);
  assert.ok(r.area < empty - 2, 'the sofa and the band around it are not floor to stand on');
});

test('a partition across the home with no opening cuts off the back: one island, with its size and place', () => {
  const d = home();
  d.walls.push(wall(-4, 3, 4, 3));
  const r = P.walk(d, null, defOf);
  assert.equal(r.ok, false);
  assert.equal(r.islands.length, 1);
  assert.ok(r.islands[0].area > 15 && r.islands[0].area < 21, 'area ' + r.islands[0].area);
  assert.ok(r.islands[0].y > 3.5);
  assert.ok(r.share > 0.4 && r.share < 0.6);
});

test('the same partition with a 0.9 m opening lets a person through; a 0.5 m gap does not', () => {
  const d = home();
  d.walls.push(wall(-4, 3, 4, 3, [{ at: 3.5, width: 0.9 }]));
  assert.equal(P.walk(d, null, defOf).ok, true);
  const n = home();
  n.walls.push(wall(-4, 3, 4, 3, [{ at: 3.5, width: 0.5 }]));
  assert.equal(P.walk(n, null, defOf).ok, false);
});

test('furniture pushed across the entrance: the entrance is said to be blocked', () => {
  const d = home();
  d.items.push(item('bar', 0, 0.3), item('bar', 0, 0.8), item('bar', 0, 1.3));
  const r = P.walk(d, null, defOf);
  assert.equal(r.entryBlocked, true);
  assert.equal(r.ok, false);
  assert.equal(r.reached, 0);
});

test('a small pocket behind furniture is not reported, a turned piece is measured turned', () => {
  const d = home();
  // a cube in a corner leaves no pocket; a sofa turned 90 degrees against the side wall blocks 0.9 m of width
  d.items.push(item('cube', 3.4, 5.4), item('sofa', -3.5, 3, 90));
  const r = P.walk(d, null, defOf);
  assert.equal(r.ok, true);
  assert.equal(r.islands.length, 0);
});

test('an entrance given by the caller is used, and a home with no interior says nothing', () => {
  const d = home();
  d.walls.push(wall(-4, 3, 4, 3));
  const r = P.walk(d, null, defOf, { entry: [0, 5.5] });
  assert.ok(r.islands[0].y < 2.5, 'seen from the back, the front is the island');
  const none = home();
  none.zones = [];
  assert.equal(P.walk(none, null, defOf).ok, true);
});

test('400 pieces in a 30 x 30 m home are checked in well under a second', () => {
  const d = P.expand(P.blank('free.big', 'Big', 30, 30, 3));
  for (let i = 0; i < 400; i++) d.items.push(item('cube', -14 + (i % 20) * 1.45, 1.5 + Math.floor(i / 20) * 1.4, i * 7));
  const t0 = process.hrtime.bigint();
  const r = P.walk(d, null, defOf);
  const ms = Number(process.hrtime.bigint() - t0) / 1e6;
  assert.ok(ms < 800, ms + ' ms');
  assert.ok(r.area > 0);
});

test('an opening with furniture standing in it is said to be obstructed; a narrow passage is told from a closed room', () => {
  const d = home();
  d.walls.push(wall(-4, 3, 4, 3, [{ at: 1.6, width: 0.9 }, { at: 5.5, width: 0.9 }]));
  assert.deepEqual(P.walk(d, null, defOf).blocked, []);
  d.items.push(item('cube', -1.95, 3));                    // in the first opening
  const r = P.walk(d, null, defOf);
  assert.equal(r.ok, true);                                 // the back is still reached through the other one
  assert.equal(r.blocked.length, 1);
  assert.ok(Math.abs(r.blocked[0].x + 1.95) < 0.01);
  const n = home();
  n.walls.push(wall(-4, 3, 4, 3, [{ at: 3.5, width: 0.5 }]));
  assert.equal(P.walk(n, null, defOf).narrow, true);
  const c = home();
  c.walls.push(wall(-4, 3, 4, 3));
  assert.equal(P.walk(c, null, defOf).narrow, false);
});

test('every ready-made plan is a project the game format accepts, with walls that can be built and rooms all reachable', () => {
  const list = P.Plans.list();
  assert.ok(list.length >= 7);
  for (const row of list) {
    const project = P.Plans.make(row.id);
    assert.equal(P.check(JSON.parse(JSON.stringify(project))).ok, true, row.id);
    const doc = P.expand(project);
    assert.ok(doc.walls.length >= 1, row.id);
    for (const w of doc.walls) {
      assert.equal(P.wallCheck(w), null, row.id + ' wall');
      assert.equal(P.wallInside(doc.zones, w), true, row.id + ' wall inside');
    }
    const r = P.walk(doc, doc.floors[0], defOf);
    assert.equal(r.ok, true, row.id + ' circulation: ' + JSON.stringify(r.islands));
    assert.deepEqual(r.blocked, [], row.id);
    // the hotel room and the loft are open plans: their nook is not a closed room
    if (row.id !== 'hotel' && row.id !== 'loft') assert.ok(P.rooms(doc, doc.floors[0]).length >= 2, row.id + ' rooms');
  }
  assert.equal(P.Plans.make('nope'), null);
  assert.equal(P.Plans.make('studio', 'My place').property.name, 'My place');
});

test('a free plan becomes the project of a home at a door: same plan, one metre lower, the room on the half metre', () => {
  const doc = P.expand(P.Plans.make('two_bed'));
  doc.items.push(item('sofa', -2, 1.5, 0), item('lamp', -2, 5, 45));
  const plan = P.pack(doc);
  const r = P.toRemote(plan, 'tower.a@1', 'My T3');
  assert.equal(r.ok, true);
  assert.equal(r.size, '1000x800');
  assert.equal(P.check(JSON.parse(JSON.stringify(r.project))).ok, true);
  assert.equal(r.project.property.id, 'tower.a@1');
  assert.equal(r.project.property.name, 'My T3');
  const out = P.expand(r.project);
  assert.equal(out.floors[0].z, -1);
  assert.deepEqual(out.items.map((i) => [i.model, i.x, i.y, i.z, i.angle]), doc.items.map((i) => [i.model, i.x, i.y, i.z - 1, i.angle]));
  assert.equal(out.walls.length, doc.walls.length);
  assert.ok(out.walls.every((w) => w.z === -1 && P.wallInside(out.zones, w) && P.wallCheck(w) === null));
  assert.deepEqual(out.walls.map((w) => w.openings), doc.walls.map((w) => w.openings));
  // the checks still read it: everything inside, all the floor reached
  assert.equal(P.audit(out, defOf).outside.size, 0);
  assert.equal(P.walk(out, out.floors[0], defOf).ok, true);
  // the very rows the game's side is tested with (tests/luau/tests/vcl_plan_at_door.test.luau)
  const one = P.expand(P.Plans.make('two_bed'));
  one.items.push({ id: 1, model: 'prop_sofa_01a', x: -2, y: 1.5, z: 0, angle: 0, flags: 0 });
  const sent = P.toRemote(P.pack(one), 'tower.a@1', 'My T3').project;
  assert.deepEqual(sent.walls, [[-5, 3.8, 5, 3.8, -1, 'h', 4.33, 1.34], [-1.3, 3.8, -1.3, 8, -1, 'k', 0, 1.2], [1.3, 3.8, 1.3, 8, -1, 'k', 0, 1.2],
    [-1.3, 5.06, 1.3, 5.06, -1, 'i', 1.5, 1.1], [0.5, 6.5, 0.5, 8, -1, 'i']]);
  assert.deepEqual(sent.finish, { walls: 'blue', floor: 'travertine', ceiling: 'white', light: 'neutral' });
  assert.deepEqual(sent.items, [[1, -2, 1.5, -1, 0, 0]]);
  assert.deepEqual(sent.models, ['prop_sofa_01a']);
  // a plan 7.2 m wide asks for a room of 7.5; too small, too large and odd shapes are refused with a reason
  assert.equal(P.toRemote(P.blank('free', 'A', 7.2, 6), 't@1').size, '750x600');
  assert.equal(P.toRemote(P.blank('free', 'A', 2, 6), 't@1').code, 'too_small');
  assert.equal(P.toRemote(P.blank('free', 'A', 30, 6), 't@1').code, 'too_large');
  const two = P.blank('free', 'A', 8, 6);
  two.floors.push({ name: 'Level 2', z: 3, height: 2.8 });
  assert.equal(P.toRemote(two, 't@1').code, 'not_simple');
  assert.equal(P.toRemote({ format: 'nope' }, 't@1').ok, false);
});

test('every furnished plan: models of the real catalogue, nothing outside or cutting a wall or a piece, all the floor reached, and it goes to a door', () => {
  global.window = global;
  require(path.join(path.dirname(path.dirname(__dirname)), 'studio', 'js', 'catalog-data.js'));
  const cat = P.Catalog(global.VCL_CATALOG);
  const real = (m) => cat.def(m);
  for (const row of P.Plans.list()) {
    assert.ok(row.items >= 7, row.id + ' has furniture');
    const project = P.Plans.make(row.id, '', true);
    assert.equal(P.check(JSON.parse(JSON.stringify(project))).ok, true, row.id);
    const doc = P.expand(project);
    assert.equal(doc.items.length, row.items);
    for (const it of doc.items) {
      assert.ok(real(it.model), row.id + ': ' + it.model + ' is in the catalogue');
      assert.ok(P.boxInside(doc.zones, P.footprint(real(it.model), it), 0), row.id + ': ' + it.model + ' inside');
    }
    // The boxes are larger than the shapes: a chair pushed under a table, a low table in the angle of a sofa, a curtain, a coat hook
    // cut into a box without touching the piece (their real shapes were compared when the plan was drawn).
    const solid = doc.items.filter((it) => !/rug|bathmat/.test(it.model));
    const seat = (m) => /chair|stool/.test(m), thin = (m) => /curtain|coathooks|towel_rail/.test(m), corner = (m) => /sofa_\w+_l$|sofa_corner/.test(m);
    const allowed = (a, b) => thin(a) || thin(b) || (corner(a) && /table_coffee/.test(b)) || (corner(b) && /table_coffee/.test(a)) || (seat(a) && /table|desk|counter/.test(b)) || (seat(b) && /table|desk|counter/.test(a));
    for (let i = 0; i < solid.length; i++) for (let j = i + 1; j < solid.length; j++) {
      if (allowed(solid[i].model, solid[j].model) || solid[i].z > 0.05 || solid[j].z > 0.05) continue;       // what stands on a piece is checked below
      assert.equal(P.overlap(P.footprint(real(solid[i].model), solid[i]), P.footprint(real(solid[j].model), solid[j]), 0.03), false, row.id + ': ' + solid[i].model + ' x ' + solid[j].model);
    }
    for (const it of solid) for (const w of doc.walls) {
      const L = P.wallLength(w), ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L, built = P.wallBuilt(w, P.roomOf(doc));
      for (const run of built.runs) {
        const m = (run[0] + run[1]) / 2;
        const box = { x: w.x1 + ux * m, y: w.y1 + uy * m, hx: (run[1] - run[0]) / 2, hy: built.thick / 2 - 0.02, a: Math.atan2(uy, ux), zmin: 0, zmax: 3 };
        assert.equal(P.overlap(P.footprint(real(it.model), it), box, 0), false, row.id + ': ' + it.model + ' in a partition');
      }
    }
    assert.deepEqual([...P.audit(doc, real).floating].map((id) => doc.items.find((i) => i.id === id).model), [], row.id + ': every piece is held by something');
    const w = P.walk(doc, doc.floors[0], real);
    assert.equal(w.ok, true, row.id + ' ' + JSON.stringify(w.islands));
    assert.deepEqual(w.blocked, [], row.id);
    // furnished, it still becomes the project of a home at a door, every piece inside the room the game builds
    const r = P.toRemote(project, 'tower.a@1');
    assert.equal(r.ok, true, row.id);
    const out = P.expand(r.project);
    assert.equal(P.audit(out, real).outside.size, 0, row.id);
    assert.equal(out.items.length, row.items);
  }
  // the empty version stays empty
  assert.equal(P.Plans.make('two_bed').items.length, 0);
});

test('the homes with windows and inner doors: every opening accepted, every door hung, and sound with few, some or many small objects', () => {
  global.window = global;
  require(path.join(path.dirname(path.dirname(__dirname)), 'studio', 'js', 'catalog-data.js'));
  const cat = P.Catalog(global.VCL_CATALOG), real = (m) => cat.def(m), rows = P.Plans.list().filter((r) => r.levels);
  assert.deepEqual(rows.map((r) => r.id), ['family', 'signature2', 'coral', 'ocean', 'havana', 'minimal', 'ocean_penthouse', 'coral_villa', 'downtown_loft', 'starter', 'sunset']);
  for (const row of rows) {
    const counts = [];
    for (const density of ['minimal', 'standard', 'detailed']) {
      const doc = P.expand(JSON.parse(JSON.stringify(P.Plans.make(row.id, '', true, density)))), say = row.id + ' ' + density, room = { w: row.width, d: row.depth };
      counts.push(doc.items.length);
      const read = P.Windows.parse(doc.finish.windows), fit = P.Windows.audit(read.list, room);
      assert.ok(read.list.length >= 2 && !read.dropped.length && !fit.bad.length, say + ' windows');
      assert.deepEqual(P.Windows.covered(fit.good, doc.items, real, { x0: -room.w / 2, x1: room.w / 2, y0: 0, y1: room.d }, 0), [], say + ': nothing in front of a window');
      const doors = doc.walls.flatMap((w) => w.openings.map((o, i) => o.door && P.Doors.place(w, P.wallBuilt(w, P.roomOf(doc)).openings[i], o.door)).filter(Boolean));
      assert.ok(doors.length >= 1 && doors.every((d) => d.m && d.hinge), say + ' doors');
      const a = P.audit(doc, real), w = P.walk(doc, doc.floors[0], real);
      assert.deepEqual([a.outside.size, a.overlapping.size, a.floating.size, P.twins(doc.items).length], [0, 0, 0, 0], say);
      assert.ok(w.ok && !w.blocked.length, say + ' ' + JSON.stringify([w.islands, w.blocked]));
      assert.ok(P.weight(doc) <= 265, say + ' weighs ' + P.weight(doc));          // 265 objects were seen at once in the game
    }
    assert.ok(counts[0] < counts[1] && counts[1] < counts[2], row.id + ' ' + counts);
    assert.equal(counts[1], row.items);
  }
  assert.equal(P.Plans.make('loft', '', true, 'minimal').items.length, P.Plans.make('loft', '', true).items.length, 'a plan without levels stays whole');
});

test('a partition thinner than a cell still closes a room, wherever it falls on the grid; its doorway still lets through', () => {
  const home = (s, y, more) => P.expand(Object.assign(P.blank('free', 'T', 10, 8, 2.8), { version: 2, walls: [[-5, y, 5, y, 0, s].concat(more || [])] }));
  for (const s of ['k', 'j', 'i', 'm', 'h', 'a']) for (const y of [3.93, 3.95, 4, 4.03]) {
    const shut = P.walk(home(s, y), null, () => null); assert.deepEqual([shut.ok, shut.islands.length], [false, 1], s + ' closed at ' + y);
    for (const width of [0.85, 0.9, 1.2, 1.35]) for (const at of [2, 2.05, 4.33]) assert.equal(P.walk(home(s, y, [at, width]), null, () => null).ok, true, s + ' doorway of ' + width + ' at ' + at);
  }
  // a slanted one closes as well
  const slant = P.expand(Object.assign(P.blank('free', 'T', 10, 8, 2.8), { version: 2, walls: [[-5, 3, 5, 5.5, 0, 'k']] })); assert.equal(P.walk(slant, null, () => null).ok, false);
});
console.log(passed + ' passed' + (process.exitCode ? ', some failed' : ', 0 failed') + ' (circulation)');
