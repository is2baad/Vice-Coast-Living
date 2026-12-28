// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio core, without a browser:  node tests/studio/project.test.js
'use strict';
const assert = require('node:assert/strict');
const path = require('node:path');
const P = require(path.join(path.dirname(path.dirname(__dirname)), 'studio', 'js', 'vcl-project.js'));

let passed = 0;
function test(name, fn) {
  try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.message)); process.exitCode = 1; }
}
const near = (a, b, tol) => assert.ok(Math.abs(a - b) <= (tol || 1e-9), a + ' is not near ' + b);

const DATA = { version: 1, categories: [
  { id: 'living', name: 'Salon', subs: [
    { id: 'sofas', name: 'Canapés', items: ['prop_sofa_01*|ab|Canapé 01|-100,-45,0|100,45,80|', 'prop_sofa_02*|a|Canapé d\'angle 02|-120,-80,0|120,80,85|g'] },
    { id: 'coffee_tables', name: 'Tables basses', items: ['prop_table_low_01*|a|Table basse 01|-60,-30,0|60,30,40|'] } ] },
  { id: 'lighting', name: 'Éclairage', subs: [{ id: 'floor_lamps', name: 'Lampadaires', items: ['prop_lamp_floor_01||Lampadaire 01|-20,-20,0|20,20,170|'] }] } ] };
const cat = P.Catalog(DATA);
const defOf = (m) => cat.def(m);

test('catalogue rows give models, sizes in metres and a search that ignores accents', () => {
  const e = cat.def('prop_sofa_01b');
  assert.equal(e.name, 'Canapé 01');
  assert.deepEqual(e.models, ['prop_sofa_01a', 'prop_sofa_01b']);
  near(e.max[0], 1.0); near(e.max[2], 0.8);
  assert.equal(cat.def('prop_lamp_floor_01').models.length, 1);
  assert.equal(cat.search('canape').length, 2);
  assert.equal(cat.search('canape angle').length, 1);
  assert.equal(cat.search('angle|basse').length, 2);
  assert.equal(cat.search('eclairage')[0].name, 'Lampadaire 01');
  assert.equal(cat.search('').length, 0);
  assert.equal(cat.def('nothing'), null);
  assert.equal(cat.label('nothing'), 'nothing');
});

test('a project survives expand then pack unchanged, and a second pass changes nothing', () => {
  const p = P.blank('flat', 'Flat', 8, 6, 2.8);
  p.models = ['prop_sofa_01a', 'prop_table_low_01a'];
  p.items = [[1, 1.23, 2.5, 0, 90, 0], [2, -1, 3.01, 0, 359.9, 1], [1, 0, 1, 0, 12.3, 6]];
  const a = P.pack(P.expand(p));
  assert.deepEqual(a.items, p.items);
  assert.deepEqual(a.models, p.models);
  assert.deepEqual(P.pack(P.expand(a)), a);
  assert.equal(P.check(a).ok, true);
});

test('positions are rounded to the centimetre and angles to the tenth, as the game does', () => {
  const doc = P.expand(P.blank('flat'));
  doc.items.push({ id: 1, model: 'prop_sofa_01a', x: 1.2349, y: -0.004, z: 0.004, angle: 360.04, flags: 0 });
  doc.items.push({ id: 2, model: 'prop_sofa_01a', x: 1.236, y: 2, z: 0, angle: -90, flags: 65 });
  const p = P.pack(doc);
  assert.deepEqual(p.items[0].map((v) => v + 0), [1, 1.23, 0, 0, 0, 0]);
  assert.deepEqual(p.items[1], [1, 1.24, 2, 0, 270, 1]);
});

test('a damaged, foreign or newer project is refused with a reason', () => {
  const base = () => { const p = P.blank('flat'); p.models = ['a_b']; p.items = [[1, 0, 1, 0, 0, 0]]; return p; };
  const code = (change) => { const p = base(); change(p); return P.check(p).code; };
  assert.equal(P.check(base()).ok, true);
  assert.equal(code((p) => { p.format = 'x'; }), 'not_a_project');
  assert.equal(code((p) => { p.version = 3; }), 'newer');
  assert.equal(code((p) => { p.items[0][0] = 3; }), 'damaged');
  assert.equal(code((p) => { p.items[0][1] = NaN; }), 'damaged');
  assert.equal(code((p) => { p.items[0][2] = '1'; }), 'damaged');
  assert.equal(code((p) => { p.items[0][5] = 64; }), 'damaged');
  assert.equal(code((p) => { p.models[0] = 'a b;'; }), 'bad_model');
  assert.equal(code((p) => { p.property.id = ''; }), 'no_property');
  assert.equal(code((p) => { p.items = new Array(401).fill([1, 0, 0, 0, 0, 0]); }), 'limit');
  assert.equal(P.check(null).code, 'not_a_project');
  assert.throws(() => P.expand({ format: 'x' }));
});

test('a point is inside a turned zone only within its floor and ceiling', () => {
  const z = { x: 0, y: 3, hx: 4, hy: 3, angle: 30, zmin: 0, zmax: 2.8 };
  assert.equal(P.inside(z, 0, 3, 1), true);
  assert.equal(P.inside(z, 0, 3, 3.5), false);          // the flat above
  assert.equal(P.inside(z, 3.9 * Math.cos(Math.PI / 6), 3 + 3.9 * Math.sin(Math.PI / 6), 1), true);
  assert.equal(P.inside(z, 3.9, 3 + 2.9, 1), false);     // a corner of the unturned box
});

test('footprints follow the bounding box, the off-centre origin and the angle', () => {
  const def = { min: [-1, -0.2, 0], max: [1, 0.6, 0.8] };
  const b = P.footprint(def, { x: 5, y: 5, z: 0.1, angle: 90 });
  near(b.x, 4.8, 1e-9); near(b.y, 5, 1e-9); near(b.hx, 1); near(b.hy, 0.4); near(b.zmax, 0.9);
  const c = P.corners(b).map((q) => [Math.round(q[0] * 100) / 100, Math.round(q[1] * 100) / 100]);
  assert.ok(c.some((q) => q[0] === 4.4 && q[1] === 6));
});

test('overlap: cutting boxes yes, touching boxes no, stacked boxes no', () => {
  const def = { min: [-1, -0.5, 0], max: [1, 0.5, 1] };
  const at = (x, y, z, a) => P.footprint(def, { x, y, z: z || 0, angle: a || 0 });
  assert.equal(P.overlap(at(0, 0), at(1.5, 0)), true);
  assert.equal(P.overlap(at(0, 0), at(2, 0)), false);
  assert.equal(P.overlap(at(0, 0), at(0, 0, 1)), false);
  assert.equal(P.overlap(at(0, 0), at(1.6, 0, 0, 90)), false);
  assert.equal(P.overlap(at(0, 0), at(1.4, 0, 0, 90)), true);
  assert.equal(P.overlap(at(0, 0), at(1.6, 1.6, 0, 45)), false);    // a turned box whose corner stops 4 cm short
  assert.equal(P.overlap(at(0, 0), at(1.3, 1.3, 0, 45)), true);     // and one whose corner is inside
});

test('magnetism: a piece near a wall goes flush against it, also in a turned room', () => {
  for (const angle of [0, 40]) {
    const doc = P.expand(P.blank('flat', 'Flat', 8, 6, 2.8));
    doc.zones[0].angle = angle;
    const a = P.rad(angle), c = Math.cos(a), s = Math.sin(a);
    const zc = doc.zones[0];
    // a sofa 2 m x 0.9 m whose back is 8 cm from the far wall (v = +hy), square to the room
    const u = 1, v = zc.hy - 0.45 - 0.08;
    const it = { id: 1, model: 'prop_sofa_01a', x: zc.x + u * c - v * s, y: zc.y + u * s + v * c, z: 0, angle };
    const r = P.snap(doc, it, defOf(it.model), [], defOf);
    assert.deepEqual(r.snapped, ['wall']);
    const dx = r.x - zc.x, dy = r.y - zc.y;
    near(-dx * s + dy * c, zc.hy - 0.45, 0.011);
    near(dx * c + dy * s, u, 0.011);                  // and it did not slide along the wall
  }
});

test('magnetism: nothing happens far from everything, or when the piece is not square to the wall', () => {
  const doc = P.expand(P.blank('flat', 'Flat', 8, 6, 2.8));
  const def = defOf('prop_sofa_01a');
  assert.deepEqual(P.snap(doc, { model: 'prop_sofa_01a', x: 0, y: 3, z: 0, angle: 0 }, def, [], defOf).snapped, []);
  const r = P.snap(doc, { model: 'prop_sofa_01a', x: 0, y: 5.5, z: 0, angle: 20 }, def, [], defOf);
  assert.deepEqual(r.snapped, []);
  near(r.y, 5.5);
});

test('magnetism: two pieces side by side end up touching, edge to edge', () => {
  const doc = P.expand(P.blank('flat', 'Flat', 12, 8, 2.8));
  const table = { id: 1, model: 'prop_table_low_01a', x: 0, y: 4, z: 0, angle: 0 };
  const sofa = { id: 2, model: 'prop_sofa_01a', x: 1.7, y: 4, z: 0, angle: 0 };     // 10 cm gap: 0.6 + 1.0 + 0.1
  const r = P.snap(doc, sofa, defOf(sofa.model), [table], defOf);
  assert.deepEqual(r.snapped, ['item']);
  near(r.x, 1.6, 0.011);
});

test('group tools: rotate about the centre, align, distribute, series', () => {
  const items = [{ id: 1, x: 0, y: 0, angle: 0 }, { id: 2, x: 2, y: 0, angle: 10 }];
  const rot = P.rotateGroup(items, 90);
  near(rot[1].x, 1); near(rot[1].y, -1); assert.equal(rot[1].angle, 90);
  near(rot[2].x, 1); near(rot[2].y, 1); assert.equal(rot[2].angle, 100);
  const three = [{ id: 1, x: 0, y: 1 }, { id: 2, x: 1, y: 5 }, { id: 3, x: 6, y: 2 }];
  assert.equal(P.align(three, 'left')[3].x, 0);
  assert.equal(P.align(three, 'top')[1].y, 5);
  assert.equal(P.distribute(three, 'x')[2].x, 3);
  assert.deepEqual(P.distribute(three.slice(0, 2), 'x'), {});
  const row = P.series({ model: 'prop_sofa_01a', x: 0, y: 0, z: 0, angle: 90, flags: 0 }, defOf('prop_sofa_01a'), 3, 0.1);
  assert.equal(row.length, 3);
  near(row[2].y, 6.3, 0.011); near(row[2].x, 0, 0.011);
});

test('history: undo and redo give each state back; a new change empties redo', () => {
  const h = P.History(3);
  let items = [{ id: 1, x: 0 }];
  h.push(items); items = [{ id: 1, x: 1 }];
  h.push(items); items = [{ id: 1, x: 2 }];
  items = h.undo(items); assert.equal(items[0].x, 1);
  items = h.undo(items); assert.equal(items[0].x, 0);
  assert.equal(h.undo(items), null);
  items = h.redo(items); assert.equal(items[0].x, 1);
  h.push(items); items = [{ id: 1, x: 9 }];
  assert.equal(h.canRedo(), false);
});

test('a composition keeps its shape wherever it is put and however it is turned', () => {
  const items = [{ model: 'prop_sofa_01a', x: 4, y: 4, z: 0.3, angle: 0, flags: 0 }, { model: 'prop_table_low_01a', x: 4, y: 5.2, z: 0.3, angle: 0, flags: 0 }];
  const c = P.makeComposition('Salon', items);
  assert.equal(P.checkComposition(c), true);
  const put = P.placeComposition(c, 10, 10, 1, 90);
  near(Math.hypot(put[0].x - put[1].x, put[0].y - put[1].y), 1.2, 0.011);
  near(put[0].x - put[1].x, 1.2, 0.011);              // the table, once in front, is now to the left
  assert.equal(put[0].angle, 90); assert.equal(put[0].z, 1);
  assert.equal(P.checkComposition({ format: 'vcl-composition', version: 1, items: [{ model: 'a b', x: 0, y: 0, z: 0, angle: 0 }] }), false);
});

test('audit: what is outside the home or cuts into something is named, the rest is not', () => {
  const doc = P.expand(P.blank('flat', 'Flat', 8, 6, 2.8));
  doc.items = [
    { id: 1, model: 'prop_sofa_01a', x: 0, y: 3, z: 0, angle: 0, flags: 0 },
    { id: 2, model: 'prop_table_low_01a', x: 0.5, y: 3, z: 0, angle: 0, flags: 0 },
    { id: 3, model: 'prop_sofa_01a', x: 0, y: 9, z: 0, angle: 0, flags: 0 },
    { id: 4, model: 'prop_sofa_01a', x: -2.5, y: 1, z: 3.2, angle: 0, flags: 0 },
    { id: 5, model: 'prop_table_low_01a', x: 3, y: 1, z: 0, angle: 0, flags: 0 },
  ];
  const a = P.audit(doc, defOf);
  assert.deepEqual([...a.overlapping].sort(), [1, 2]);
  assert.deepEqual([...a.outside].sort(), [3, 4]);
  assert.equal(a.over, false);
});

test('audit: a piece nothing holds is named; on furniture, against a wall or under the ceiling it is not', () => {
  const doc = P.expand(P.blank('flat', 'Flat', 8, 6, 2.8));
  const it = (id, model, x, y, z) => ({ id, model, x, y, z, angle: 0, flags: 0 }), low = defOf('prop_table_low_01a'), h = low.max[2] - low.min[2];
  doc.items = [
    it(1, 'prop_sofa_01a', 0, 3, 0), it(2, 'prop_table_low_01a', 2.5, 3, 0),
    it(3, 'prop_table_low_01a', 2.5, 3, low.max[2] - low.min[2]),          // stacked on the table
    it(4, 'prop_table_low_01a', -2.4, 3, 1.2),                             // in the middle of nothing
    it(5, 'prop_table_low_01a', 4 - low.max[0], 1, 1.2),                  // held by the right wall
    it(6, 'prop_table_low_01a', -2, 4.5, 2.8 - h - low.min[2]),           // under the ceiling
    it(7, 'prop_table_low_01a', 0, 1.2, 1.2),                             // held by a partition, once there is one
  ];
  assert.deepEqual([...P.audit(doc, defOf).floating].sort(), [4, 7]);
  doc.walls = [{ id: 90, x1: -1.5, y1: 1.2 + low.max[1] + 0.12, x2: 1.5, y2: 1.2 + low.max[1] + 0.12, z: 0, style: 'a', openings: [] }];
  assert.deepEqual([...P.audit(doc, defOf).floating], [4]);
});

// ---- partitions (the same figures as tests/luau/tests/vcl_architect.test.luau: both sides must agree) ----
const wall = (x1, y1, x2, y2, style, openings) => ({ x1, y1, x2, y2, z: 0, style: style || 'a', openings: openings || [] });

test('a wall becomes fixed panels that cover it: same assembly as the game', () => {
  const count = (w) => P.wallPanels(w).length;
  assert.equal(count(wall(0, 0, 3, 0)), 1);
  assert.equal(count(wall(0, 0, 6, 0)), 2);
  assert.equal(count(wall(0, 0, 7.4, 0)), 3);
  assert.equal(count(wall(1, 1, 1, 5.2)), 2);
  assert.equal(count(wall(0, 0, 2.2, 0)), 2);
  const p = P.wallPanels(wall(0, 0, 3, 0))[0];
  assert.deepEqual([p.model, p.x, p.y, p.angle, p.seen], ['prefab_am_wall_partition_02a', 1.5, 0, 0, true]);
  assert.equal(P.wallPanels(wall(1, 1, 1, 5.2))[0].angle, 90);
  assert.equal(P.wallPanels(wall(3, 0, 0, 0))[0].angle, 180);
  assert.equal(P.wallPanels(wall(0, 0, 2, 0, 'a'))[0].model, 'prefab_am_wall_partition_01b');
  assert.equal(P.wallPanels(wall(0, 0, 2, 0, 'd'))[0].model, 'prefab_am_wall_partition_01d');
  // three panels of 3 m over 7.4 m: first flush with the start, last flush with the end, the middle one stepped aside
  assert.deepEqual(P.wallPanels(wall(0, 0, 7.4, 0)).map((q) => [q.x, q.y]), [[1.5, 0], [3.7, 0.02], [5.9, 0]]);
});

test('openings and refusals follow the rules of the game', () => {
  const w = wall(0, 0, 8, 0, 'c', [{ at: 3.2, width: 1.2 }]);
  assert.equal(P.wallCheck(w), null);
  assert.deepEqual(P.wallRuns(w).map(([a, b]) => [P.r2(a), P.r2(b)]), [[0, 3.2], [4.4, 8]]);
  for (const q of P.wallPanels(w)) assert.ok(q.x + q.length / 2 <= 3.21 || q.x - q.length / 2 >= 4.39, 'nothing stands in the opening');
  assert.equal(P.wallCheck(wall(0, 0, 1.2, 0)), 'too_short');
  assert.equal(P.wallCheck(wall(0, 0, 50, 0)), 'too_long');
  assert.equal(P.wallCheck(wall(0, 0, 5, 0, 'z')), 'bad_style');
  assert.equal(P.wallCheck(wall(0, 0, 5, 0, 'a', [{ at: 4.5, width: 1 }])), 'bad_opening');
  assert.equal(P.wallCheck(wall(0, 0, 5, 0, 'a', [{ at: 1, width: 1 }])), 'short_run');
});

test('walls travel in the project as version 2; a project without walls is version 1 and says nothing about walls', () => {
  const plain = P.blank('flat');
  const doc = P.expand(plain);
  assert.deepEqual(doc.walls, []); assert.equal(doc.wallsKnown, false);
  let out = P.pack(doc);
  assert.equal(out.version, 1); assert.equal('walls' in out, false);
  doc.walls.push(Object.assign(wall(-6, 0, -6, 4.2, 'b', [{ at: 1.5, width: 1.2 }]), { id: 99, z: -1 }));
  out = P.pack(doc);
  assert.equal(out.version, 2);
  assert.deepEqual(out.walls, [[-6, 0, -6, 4.2, -1, 'b', 1.5, 1.2]]);
  assert.equal(P.check(out).ok, true);
  const back = P.expand(JSON.parse(JSON.stringify(out)));
  assert.equal(back.walls.length, 1); assert.equal(back.wallsKnown, true); assert.equal(back.walls[0].openings[0].width, 1.2);
  // all walls deleted in the editor: the project says so (an empty list), so the game removes them
  back.walls = [];
  out = P.pack(back);
  assert.equal(out.version, 1); assert.deepEqual(out.walls, []);
  // the game writes an empty list as {}
  const fromGame = P.blank('flat'); fromGame.walls = {};
  assert.equal(P.check(fromGame).ok, true); assert.equal(P.expand(fromGame).wallsKnown, true);
  const bad = P.blank('flat'); bad.version = 2; bad.walls = [[0, 0, 0.5, 0, 0, 'a']];
  assert.equal(P.check(bad).code, 'bad_wall');
});

test('rooms: a partition across the home gives two areas that add up to the home less the wall', () => {
  const doc = P.expand(P.blank('flat', 'Flat', 8, 6, 2.8));          // 48 m2, x from -4 to 4, y from 0 to 6
  let rooms = P.rooms(doc, doc.floors[0]);
  assert.equal(rooms.length, 1); near(rooms[0].area, 48, 0.01);
  doc.walls.push(Object.assign(wall(1, 0, 1, 6, 'a', [{ at: 2, width: 1.2 }]), { id: 1 }));
  rooms = P.rooms(doc, doc.floors[0]);
  assert.equal(rooms.length, 2, 'an opening does not join two rooms');
  near(rooms[0].area, 5 * 6 - 0.11 * 6, 0.7); near(rooms[1].area, 3 * 6 - 0.11 * 6, 0.7);
  assert.ok(rooms[0].x < 1 && rooms[1].x > 1);
  assert.equal(P.wallInside(doc.zones, doc.walls[0]), true);
  assert.equal(P.wallInside(doc.zones, wall(0, 1, 9, 1)), false);
});

// ---- groups, measures, changes between two projects ------------------------------------------------
test('groups: an item belongs to one group, a click on one member brings them all, small groups dissolve', () => {
  const G = P.Groups;
  let g = G.make([], [1, 2, 3]);
  assert.deepEqual(g, [[1, 2, 3]]);
  assert.deepEqual(G.make(g, [9]), g, 'one item is not a group');
  assert.deepEqual([...G.grow(g, [2, 7])].sort(), [1, 2, 3, 7]);
  assert.equal(G.of(g, 3), 0); assert.equal(G.of(g, 7), -1);
  g = G.make(g, [3, 4]);                                   // 3 leaves the first group for the new one
  assert.deepEqual(g, [[1, 2], [3, 4]]);
  g = G.make(g, [2, 5, 6]);                                // the first group is left with one item: it dissolves
  assert.deepEqual(g, [[3, 4], [2, 5, 6]]);
  assert.deepEqual(G.split(g, [4]), [[2, 5, 6]]);
  assert.deepEqual(G.prune(g, [{ id: 3 }, { id: 2 }, { id: 5 }]), [[2, 5]], 'deleted items leave their group');
});

test('groups are kept as item positions, and positions that do not fit the project are dropped', () => {
  const G = P.Groups, items = [{ id: 40 }, { id: 41 }, { id: 42 }, { id: 43 }];
  const stored = G.toIndexes([[43, 40], [41, 42]], items);
  assert.deepEqual(stored, [[0, 3], [1, 2]]);
  assert.deepEqual(G.fromIndexes(stored, items), [[40, 43], [41, 42]]);
  assert.deepEqual(G.fromIndexes([[0, 1], [1, 2, 3], [9, 'x'], 'no', [2.5, 3]], items), [[40, 41], [42, 43]], 'an item is in one group only');
  assert.deepEqual(G.fromIndexes(null, items), []);
  assert.deepEqual(G.fromIndexes([[0, 7]], items), []);
  // they survive pack then expand, because the order of the items does
  const doc = P.expand(P.blank('flat'));
  for (let i = 0; i < 4; i++) doc.items.push({ id: 100 + i, model: 'prop_sofa_01a', x: i, y: 1, z: 0, angle: 0, flags: 0 });
  const again = P.expand(P.pack(doc));
  const back = G.fromIndexes(G.toIndexes([[101, 103]], doc.items), again.items);
  assert.deepEqual(back.map((g) => g.map((id) => again.items.find((i) => i.id === id).x)), [[1, 3]]);
  assert.equal('groups' in P.pack(doc), false, 'groups never enter the project the game reads');
});

test('measures: free distance to the four sides of the home, also in a turned home, and the room a selection takes', () => {
  const zone = { x: 0, y: 3, hx: 4, hy: 3, angle: 0, zmin: 0, zmax: 2.8 };
  const box = P.footprint(cat.def('prop_sofa_01a'), { x: -1, y: 1, z: 0, angle: 0 });       // 2 x 0.9 m
  const c = P.clearances(zone, box);
  assert.deepEqual(c.map((g) => g.d), [2, 4, 0.55, 4.55]);
  near(c[0].a[0], -2); near(c[0].b[0], -4); near(c[0].a[1], 1); near(c[3].b[1], 6);
  assert.equal(c[0].d + c[1].d + 2, 8); 
  // past a side: negative
  assert.ok(P.clearances(zone, P.footprint(cat.def('prop_sofa_01a'), { x: 3.5, y: 1, z: 0, angle: 0 }))[1].d < 0);
  // the same room turned by 30 degrees with the piece turned with it: the same distances
  const a = P.rad(30), co = Math.cos(a), si = Math.sin(a), turn = (x, y) => [x * co - y * si, x * si + y * co];
  const [zx, zy] = turn(0, 3), [ix, iy] = turn(-1, 1);
  const t = P.clearances({ x: zx, y: zy, hx: 4, hy: 3, angle: 30, zmin: 0, zmax: 2.8 }, P.footprint(cat.def('prop_sofa_01a'), { x: ix, y: iy, z: 0, angle: 30 }));
  assert.deepEqual(t.map((g) => g.d), [2, 4, 0.55, 4.55]);
  const boxes = [P.footprint(cat.def('prop_sofa_01a'), { x: 0, y: 0, z: 0, angle: 0 }), P.footprint(cat.def('prop_table_low_01a'), { x: 3, y: 1, z: 0, angle: 90 })];
  assert.deepEqual(P.extent(boxes, 0), { w: 4.3, d: 2.05 });
  assert.deepEqual(P.extent([], 0), { w: 0, d: 0 });
});

test('changes between two projects: added, moved or changed, removed and unchanged, for furniture and partitions', () => {
  const base = P.blank('flat');
  base.models = ['prop_sofa_01a', 'prop_table_low_01a', 'prop_lamp_floor_01'];
  base.items = [[1, 0, 1, 0, 0, 0], [1, 2, 1, 0, 0, 0], [2, 0, 3, 0, 90, 0], [3, 1, 1, 0, 0, 2], [3, 3, 3, 0, 0, 0]];
  base.walls = [[-2, 2, 2, 2, 0, 'a'], [-2, 4, 2, 4, 0, 'b']];
  assert.equal(P.check(base).ok, true);
  const same = P.diff(base, JSON.parse(JSON.stringify(base)));
  assert.deepEqual(same.items, { added: 0, modified: 0, removed: 0, unchanged: 5 });
  assert.deepEqual(same.walls, { untouched: false, added: 0, modified: 0, removed: 0, unchanged: 2 });
  assert.equal(same.same, true);
  // the Studio's own round trip changes nothing, whatever the order of the models
  assert.equal(P.diff(base, P.pack(P.expand(base))).same, true);
  const next = JSON.parse(JSON.stringify(base));
  next.models = ['prop_table_low_01a', 'prop_sofa_01a', 'prop_lamp_floor_01', 'prop_sofa_02a'];       // another order, one more model
  next.items = [[2, 0, 1, 0, 0, 0],          // sofa: unchanged
    [2, 2.5, 1, 0, 0, 0],                    // sofa: moved
    [1, 0, 3, 0, 180, 0],                    // table: turned
    [3, 1, 1, 0, 0, 6],                      // lamp: another light colour
    [4, 1, 5, 0, 0, 0], [4, 2, 5, 0, 0, 0]]; // two new sofas of another model; the second lamp is gone
  next.walls = [[-2, 2, 2, 2, 0, 'a'], [-2, 4, 2, 4, 0, 'c'], [0, 0, 0, 2, 0, 'a']];                  // one kept, one refinished, one new
  const d = P.diff(base, next);
  assert.deepEqual(d.items, { added: 2, modified: 3, removed: 1, unchanged: 1 });
  assert.deepEqual(d.walls, { untouched: false, added: 1, modified: 1, removed: 0, unchanged: 1 });
  assert.equal(d.same, false);
  assert.equal(d.items.unchanged + d.items.modified + d.items.added, next.items.length);
  assert.equal(d.items.unchanged + d.items.modified + d.items.removed, base.items.length);
  // a project that says nothing about partitions leaves them alone; an empty list removes them
  delete next.walls;
  assert.equal(P.diff(base, next).walls.untouched, true);
  next.walls = [];
  assert.deepEqual(P.diff(base, next).walls, { untouched: false, added: 0, modified: 0, removed: 2, unchanged: 0 });
  // twins: two pieces at the very same place count twice
  const twins = P.blank('flat'); twins.models = ['prop_sofa_01a']; twins.items = [[1, 0, 1, 0, 0, 0], [1, 0, 1, 0, 0, 0]];
  const one = P.blank('flat'); one.models = ['prop_sofa_01a']; one.items = [[1, 0, 1, 0, 0, 0]];
  assert.deepEqual(P.diff(twins, one).items, { added: 0, modified: 0, removed: 1, unchanged: 1 });
  assert.deepEqual(P.diff(one, twins).items, { added: 1, modified: 0, removed: 0, unchanged: 1 });
  // known limit of a count without identities: one piece removed and another of the same model added elsewhere
  // reads as one piece moved (the result in the game is the same)
  const swap = P.blank('flat'); swap.models = ['prop_sofa_01a']; swap.items = [[1, 3, 3, 0, 90, 0]];
  assert.deepEqual(P.diff(one, swap).items, { added: 0, modified: 1, removed: 0, unchanged: 0 });
  // against an empty home everything is added
  assert.deepEqual(P.diff(P.blank('flat'), base).items, { added: 5, modified: 0, removed: 0, unchanged: 0 });
});

// ---- buildings and layouts (the real generated data: studio/js/buildings-data.js and properties-data.js) -------
const fs = require('node:fs');
const dataOf = (file, name) => { const w = {}; new Function('window', fs.readFileSync(path.join(path.dirname(path.dirname(__dirname)), 'studio', 'js', file), 'utf8'))(w); return w[name]; };
// (the addresses, place: true, have no volume: they have their own tests in ui_smoke.test.js)
const RAW = dataOf('buildings-data.js', 'VCL_BUILDINGS').filter((b) => !b.place), FIXED = dataOf('properties-data.js', 'VCL_PROPERTIES');
// The real data holds The Borough (measured in the game) and any number of surveyed sites. The tests that need
// exact counts run on The Borough's own row, whatever else the data holds; the surveyed sites of the real data
// have their own test further down, and the many-building cases use made-up sites (the game's reference rows).
const ONE = RAW.filter((b) => b && b.id === 'borough');
const BUILDINGS = P.Buildings.list(ONE);
const borough = BUILDINGS.find((b) => b.id === 'borough');
const twoRooms = borough && borough.layouts.find((l) => l.units.length === 2);

test('buildings: the layouts are the ones of the data, nothing else; a damaged building or layout is left out', () => {
  assert.ok(borough && twoRooms, 'the data has The Borough with a two-apartment layout');
  assert.deepEqual(borough.layouts.map((l) => l.text), RAW.find((b) => b.id === 'borough').layouts.map((l) => l.text));
  assert.ok(borough.layouts.every((l) => P.Buildings.valid(l.text)));
  assert.ok(borough.layouts.some((l) => l.text === borough.default));
  // an unknown or damaged choice falls back on the building's default: the Studio never makes a layout up
  for (const text of [undefined, '', 'nonsense', '1/1:9/', '1/1:4,2:1/-500', twoRooms.text + ' ']) assert.equal(P.Buildings.layout(borough, text).text, borough.default, String(text));
  assert.equal(P.Buildings.layout(borough, twoRooms.text), twoRooms);
  for (const bad of ['', '2/1:1/', '1/1:1', '1/1/', '1/a:1/', '1/1:1/x', '1/1:1/-4.95', '1/1:1/ ', ' 1/1:1/', '1/1:1/\n', '1/' + '1:1,'.repeat(40) + '1:1/', 7, null]) assert.equal(P.Buildings.valid(bad), false, String(bad));
  for (const good of ['1/1:1/', '1/1:4,2:1/-495', '1/1:4,2:1,3:2/-495,120']) assert.equal(P.Buildings.valid(good), true, good);
  assert.equal(ONE.length, 1, 'the data has one row for The Borough');
  const broken = JSON.parse(JSON.stringify(ONE));
  broken[0].layouts[1].units[0].project.items = [[9, 0, 0, 0, 0, 0]];        // not a valid project
  broken[0].layouts[2].text = '1/1:3/ or else';
  broken[0].layouts[3].units[0].unit = 'somewhere.else';                     // its project is for another home
  broken.push({ id: 'ghost' }, null, 'x');
  const kept = P.Buildings.list(broken);
  assert.equal(kept.length, 1);
  assert.deepEqual(kept[0].layouts.map((l) => l.text), ONE[0].layouts.map((l) => l.text).filter((t, i) => ![1, 2, 3].includes(i)));
  assert.deepEqual(P.Buildings.list(undefined), []);
});

test('buildings: the chosen layout decides which homes exist; the other homes are unchanged', () => {
  const ids = (chosen) => P.Buildings.homes(FIXED, BUILDINGS, chosen).map((p) => p.property.id);
  const others = FIXED.map((p) => p.property.id).filter((id) => !P.Buildings.ids(borough).has(id));
  assert.ok(others.length > 0, 'the data has a home outside the building');
  assert.deepEqual(ids({}), ['borough.apt1'].concat(others));
  assert.deepEqual(ids({ borough: 'nonsense' }), ids({}));
  assert.deepEqual(ids({ borough: twoRooms.text }), ['borough.apt1', 'borough.apt2'].concat(others));
  const homes = P.Buildings.homes(FIXED, BUILDINGS, { borough: twoRooms.text });
  const [a, b] = homes;
  assert.equal(P.check(a).ok && P.check(b).ok, true);
  assert.ok(Math.hypot(a.frame.x - b.frame.x, a.frame.y - b.frame.y) > 3, 'two apartments, two origins');
  assert.equal(a.items.length + b.items.length, 0, 'empty projects');
  assert.equal(homes[2], FIXED.find((p) => p.property.id === others[0]), 'a home of another property is the fixed one, untouched');
  // the fixed entry of the building is replaced, not doubled
  assert.equal(new Set(ids({ borough: twoRooms.text })).size, ids({ borough: twoRooms.text }).length);
  assert.equal(P.Buildings.find(BUILDINGS, {}, 'borough.apt2').unit, null, 'apartment 2 does not exist in the one-apartment layout');
  assert.equal(P.Buildings.find(BUILDINGS, { borough: twoRooms.text }, 'borough.apt2').unit.unit, 'borough.apt2');
  assert.equal(P.Buildings.find(BUILDINGS, {}, others[0]), null);
  assert.deepEqual(P.Buildings.homes(FIXED, [], {}), FIXED);
});

test('buildings: the plan of a layout keeps every room inside the volume and inside its own share, without overlap', () => {
  for (const l of borough.layouts) {
    const sk = P.Buildings.sketch(borough, l);
    assert.equal(sk.rooms.length, l.units.length);
    sk.rooms.forEach((r, i) => {
      assert.ok(r.x0 >= sk.x0 - 0.001 && r.x1 <= sk.x1 + 0.001, l.text + ': room inside the volume');
      assert.ok(r.x0 >= r.span[0] - 0.001 && r.x1 <= r.span[1] + 0.001, l.text + ': room inside its share');
      assert.ok(r.y0 === borough.wall.hall && r.y1 <= sk.y1 + 0.001, l.text + ': behind the entrance hall');
      near(r.x1 - r.x0, r.w, 0.011); near(r.area, r.w * r.d, 0.051);
      assert.equal(r.measured, l.units[i].measured);
      const door = sk.doors.find((d) => d.n === r.door);
      assert.ok(door.used && door.at >= r.x0 && door.at <= r.x1, l.text + ': the door opens into its room');
      for (const o of sk.rooms.slice(i + 1)) assert.ok(r.x1 <= o.x0 + 0.001 || o.x1 <= r.x0 + 0.001, l.text + ': rooms side by side');
    });
  }
  const one = P.Buildings.sketch(borough, P.Buildings.layout(borough, borough.default));
  assert.deepEqual(one.doors.map((d) => d.used), [true, false]);
  assert.ok(one.rooms[0].measured, 'only the room really seen in game is said to be measured');
  assert.ok(P.Buildings.sketch(borough, twoRooms).rooms.every((r) => !r.measured));
});

test('a project moved to another room keeps every piece and partition; what is outside is counted, never removed', () => {
  const big = borough.layouts.find((l) => l.units[0].kit === 1).units[0].project, small = borough.layouts.find((l) => l.units[0].kit === 4).units[0].project;
  assert.equal(P.sameRoom(big, big), true); assert.equal(P.sameRoom(big, small), false);
  assert.equal(P.sameRoom(big, JSON.parse(JSON.stringify(big))), true);
  const p = JSON.parse(JSON.stringify(big));
  p.models = ['prop_sofa_01a', 'prop_lamp_floor_01'];
  p.items = [[1, -7, 3, -1, 0, 0], [2, -1, 3, -1, 90, 2], [1, -6.5, 4, -1, 180, 0]];       // two far from the door, one near it
  p.walls = [[-7.5, 3.5, -5.5, 3.5, -1, 'a'], [-3, 2, -1, 2, -1, 'b']];
  p.version = 2; p.meta = { app: 'VCL Studio', note: 'Measured in the game.', author: 'me' };
  assert.equal(P.check(p).ok, true);
  assert.deepEqual(P.outside(P.expand(p), defOf), { items: 0, walls: 0 });
  const moved = P.refit(p, small);
  assert.equal(P.check(moved).ok, true);
  assert.equal(P.sameRoom(moved, small), true);
  assert.deepEqual(moved.items, p.items); assert.deepEqual(moved.models, p.models); assert.deepEqual(moved.walls, p.walls);
  assert.equal(moved.property.id, p.property.id); assert.equal(moved.meta.author, 'me');
  assert.equal(moved.meta.note, small.meta.note, 'the note about the room follows the room: a computed room is not said to be measured');
  assert.notEqual(small.meta.note, big.meta.note);
  assert.deepEqual(P.outside(P.expand(moved), defOf), { items: 2, walls: 1 });
  assert.deepEqual(p.zones, big.zones, 'the project given is not changed');
  // and back: nothing was lost
  assert.deepEqual(P.outside(P.expand(P.refit(moved, big)), defOf), { items: 0, walls: 0 });
  assert.deepEqual(P.refit(moved, big).items, p.items);
});

// ---- composed layouts: the port of the game's computation against the game's own results ------------------------
// tests/studio/layout-vectors.json is written by tools/build_studio_data.py from core/vcl_buildings.luau.
const REFERENCE = JSON.parse(fs.readFileSync(path.join(__dirname, 'layout-vectors.json'), 'utf8')), VECTORS = REFERENCE.buildings, WALLS = REFERENCE.partitions;

// ---- partitions, bare and finished: the port of core/vcl_architect.luau against its own results --------------------
test('partitions: the measures of the pieces, the limits and the styles are the ones of the game', () => {
  assert.equal(P.WALL.STYLES, WALLS.styles); assert.equal(P.WALL.BARE, WALLS.bare); assert.equal(P.WALL.TOUCH, WALLS.touch);
  assert.deepEqual([P.WALL.MIN_LENGTH, P.WALL.MAX_LENGTH, P.WALL.MIN_OPENING, P.WALL.MAX_OPENINGS, P.WALL.MAX_WALLS, P.WALL.HEIGHT, P.WALL.THICK], WALLS.limits);
  assert.deepEqual(P.FINISHED, WALLS.finished);
});

test('partitions: every wall gives the refusal or the very pieces the game finds, whatever its style, openings, direction and room', () => {
  const styles = {}, codes = new Set();
  let panels = 0;
  for (const c of WALLS.cases) {
    const w = P.wallFromRow(c.wall), what = c.kind + ' ' + JSON.stringify(c.wall) + ' room ' + c.room;
    assert.equal(P.wallCheck(w), c.code || null, what);
    if (c.code) { codes.add(c.code); continue; }
    // not a tolerance in sight: same pieces, same order, same figures (+ 0: a zero has no sign)
    const mine = P.wallPanels(w, c.room ? WALLS.rooms[c.room - 1] : null).map((q) => [WALLS.models.indexOf(q.model) + 1, q.x + 0, q.y + 0, q.z + 0, q.angle + 0, q.seen]);
    assert.deepEqual(mine, c.panels, what);
    styles[w.style] = (styles[w.style] || 0) + 1; panels += mine.length;
  }
  for (const s of WALLS.styles) assert.ok(styles[s] >= 100, 'style ' + s + ': ' + styles[s] + ' walls compared');
  assert.ok(panels > 10000 && WALLS.models.length > 20);
  assert.deepEqual([...codes].sort(), ['bad_opening', 'bad_style', 'damaged', 'short_run', 'too_long', 'too_short']);
  const kinds = new Set(WALLS.cases.filter((c) => c.panels && c.wall[5] === 'h' && c.room).map((c) => (/_new_wall_/.test(WALLS.models[c.panels[0][0] - 1]) ? 'painted' : 'other')));
  assert.equal(kinds.size, 2, 'painted walls, and walls too short for paint, are both in the reference');
});

test('a finish and its room: the height, the size and the project the game exports are found again, and the finish survives', () => {
  for (const h of WALLS.homes) {
    const p = h.project, finish = p.finish, what = JSON.stringify(finish);
    assert.equal(P.check(JSON.parse(JSON.stringify(p))).ok, true, what);
    assert.equal(P.roomHeight(finish, 3.15), h.height, what); assert.equal(p.floors[0].height, h.height, what);
    const doc = P.expand(JSON.parse(JSON.stringify(p)));
    assert.deepEqual(P.roomOf(doc), { w: h.w, d: h.d }, what);
    const back = P.pack(doc);
    assert.deepEqual(back.finish, finish, what); assert.deepEqual(back.walls, p.walls); assert.deepEqual(back.zones, p.zones); assert.deepEqual(back.floors, p.floors);
    // a free plan of that size with that finish, sent to a door: the same room as the game's own
    const plan = P.blank('free', 'Home', h.w, h.d); if (finish) plan.finish = finish;
    assert.deepEqual(P.roomOf(P.expand(JSON.parse(JSON.stringify(plan)))), { w: h.w, d: h.d });
    const sent = P.toRemote(plan, p.property.id).project;
    assert.deepEqual([sent.finish, sent.zones, sent.floors], [finish, p.zones, p.floors], what);
  }
  assert.ok(WALLS.homes.some((h) => h.height === 2.78) && WALLS.homes.some((h) => h.height === 3.15 && h.project.finish) && WALLS.homes.some((h) => !h.project.finish));
  assert.equal(P.roomOf({ zones: [{ kind: 'interior', x: -3.69, y: 3.28, hx: 4.36, hy: 2.06, angle: 0 }], floors: [{ z: -1 }] }), null, 'an apartment of a building is not a room of ours');
});

test('what is really built: the doorway of the paint, the finish used where the paint or the slats do not fit', () => {
  const b = (w, room) => { const q = P.wallBuilt(w, room); return Object.assign(q, { runs: q.runs.map((r) => r.map(P.r2)), openings: q.openings.map((o) => [P.r2(o.at), Math.round(o.width * 1000) / 1000, o.head && P.r2(o.head), o.asked]) }); };
  const site = b(wall(0, 0, 8, 0, 'c', [{ at: 3.2, width: 1.2 }]));
  assert.deepEqual([site.style, site.finished, site.thick, site.height, site.runs, site.openings], ['c', false, 0.22, 3.6, [[0, 3.2], [4.4, 8]], [[3.2, 1.2, null, 1.2]]]);
  const door = b(wall(-4, 3, 4, 3, 'h', [{ at: 3.55, width: 0.9 }]), { w: 8, d: 6 });
  assert.deepEqual([door.style, P.r2(door.thick), door.runs, door.openings], ['h', 0.16, [[0, 3.33], [4.67, 8]], [[3.33, 1.337, 2.23, 0.9]]]);
  assert.equal(b(wall(-4, 3, 4, 3, 'h', [{ at: 3, width: 1.6 }]), { w: 8, d: 6 }).style, 'k', 'wider than a door: slats');
  assert.equal(b(wall(0, 0, 8, 0, 'h', [{ at: 3.55, width: 0.9 }])).style, 'k', 'both ends free: not enough room beside the door for the paint');
  assert.equal(b(wall(0, 0, 1.8, 0, 'h')).style, 'i', 'too short: stone');
  assert.equal(b(wall(-4, 1, -2.2, 1, 'h'), { w: 8, d: 6 }).style, 'h', 'held by an outer wall: painted all the same');
  const slats = b(wall(0, 0, 4, 0, 'k', [{ at: 1.5, width: 1 }]));
  assert.deepEqual([slats.style, slats.runs, slats.openings], ['i', [[0, 1.5], [2.5, 4]], [[1.5, 1, null, 1]]], 'stretches shorter than a slat panel: stone, and the opening stays as drawn');
  assert.equal(b(wall(0, 0, 5.2, 0, 'k', [{ at: 2.1, width: 1 }])).style, 'k');
  // the reference as a whole: nothing the game places stands in an opening said to be free
  for (const c of WALLS.cases) {
    if (!c.panels) continue;
    const w = P.wallFromRow(c.wall), room = c.room ? WALLS.rooms[c.room - 1] : null, q = P.wallBuilt(w, room), L = P.wallLength(w), ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L;
    assert.equal(q.openings.length, w.openings.length);
    for (const pn of P.wallPanels(w, room)) {
      if (!pn.box) continue;
      const painted = pn.style === 'h', K = P.FINISHED.PAINT, a = P.rad(pn.angle), boxes = painted ? [[K.from, K.plain], [K.open, K.to]] : [[pn.box.lo[0], pn.box.hi[0]]];
      for (const [x0, x1] of boxes) {
        const at = [[x0, pn.box.lo[1]], [x1, pn.box.hi[1]]].map(([x, y]) => (pn.x + x * Math.cos(a) - y * Math.sin(a) - w.x1) * ux + (pn.y + x * Math.sin(a) + y * Math.cos(a) - w.y1) * uy);
        for (const o of q.openings) if (o.width > 0.05) assert.ok(Math.max(...at) <= o.at + 0.04 || Math.min(...at) >= o.at + o.width - 0.04, JSON.stringify(c.wall) + ' ' + pn.model + ' ' + at + ' in ' + JSON.stringify(o));
      }
    }
  }
});
const L = P.Layouts;
// A reference building as the Studio reads it. What the game's catalog writes by hand for an apartment (its
// entry point, frame, limits and price) is an input of the computation, not a result: the row carries it
// (`known`, `measured`), and the Studio takes it from there and from nowhere else.
function reference(row) {
  const b = P.Buildings.list([Object.assign({ layouts: [] }, row, { cases: undefined })], [])[0];
  assert.ok(b && b.compose, row.id + ': the reference row can be composed');
  assert.deepEqual(b.known, row.known || {}, row.id + ': the hand-written entries are the row\'s own');
  assert.deepEqual(b.measured, row.measured || null, row.id + ': the measured apartment is the row\'s own');
  // the homes the reference marks as measured are exactly the row's measured apartment
  for (const c of row.cases) (Array.isArray(c.homes) ? c.homes : []).forEach((h, i) => {
    if (h.measured === true) assert.deepEqual({ door: c.units[i].door, kit: c.units[i].kit }, row.measured, row.id + ' "' + c.text + '"');
  });
  return b;
}
const within = (a, e, tol, what) => assert.ok(typeof a === 'number' && Math.abs(a - e) <= tol, what + ': ' + a + ' instead of ' + e);

test('layouts: every case of the game\'s reference gives the same answer in the Studio (accepted or refused, units, homes)', () => {
  let cases = 0, refused = 0, custom = 0;
  const codes = new Set(), customCodes = new Set();
  assert.ok(VECTORS.length >= 3);
  for (const row of VECTORS) {
    const b = reference(row);
    b.doors.forEach((d) => within(L.at(b, d.n), d.at, 1e-9, row.id + ' door ' + d.n + ' position'));
    for (const c of row.cases) {
      cases++;
      const what = row.id + ' "' + c.text + '"';
      const d = L.decode(c.text), s = d.plan ? L.solve(b, d.plan) : d;
      assert.equal(!!s.units, c.ok, what + ': accepted');
      if (!c.ok) {
        refused++; codes.add(c.code);
        if (c.text.includes(':c')) customCodes.add(c.code);
        assert.equal(s.code, c.code, what + ': reason');
        assert.equal(Object.prototype.hasOwnProperty.call(c, 'code'), true);
        assert.equal(typeof L.REASONS[c.code], 'string', 'a sentence for ' + c.code);
        assert.deepEqual(L.compose(b, c.text), { ok: false, code: c.code, text: c.text });
        continue;
      }
      assert.equal(s.code, undefined, what);
      assert.equal(s.units.length, c.units.length, what + ': number of units');
      s.units.forEach((u, i) => {
        const e = c.units[i];
        assert.deepEqual([u.door, u.kit, u.unit], [e.door, e.kit, e.unit], what + ': unit ' + (i + 1));
        for (const k of ['at', 'lo', 'hi', 'shift']) within(u[k], e[k], 1e-6, what + ' unit ' + (i + 1) + ' ' + k);
        // a custom room: no ready-made room number, its own width and depth
        assert.equal(u.custom === true, e.custom === true, what + ': unit ' + (i + 1) + ' custom');
        if (e.custom) { custom++; assert.equal(u.kit, undefined); for (const k of ['width', 'depth']) within(u[k], e[k], 1e-9, what + ' unit ' + (i + 1) + ' ' + k); }
      });
      assert.equal(c.homes.length, s.units.length, what + ': one home per unit');
      s.units.forEach((u, i) => {
        const h = L.home(b, u), e = c.homes[i], w = what + ' home ' + e.id;
        assert.equal(h.id, e.id, w); assert.equal(h.name, e.name, w); assert.equal(h.price, e.price, w + ' price'); assert.equal(h.measured, e.measured, w + ' measured');
        for (const k of ['x', 'y', 'z']) within(h.entry[k], e.entry[k], 0.005, w + ' entry.' + k);
        for (const k of ['x', 'y', 'z']) within(h.frame[k], e.frame[k], 0.005, w + ' frame.' + k);
        within(h.frame.heading, e.frame.heading, 0.0005, w + ' frame.heading'); assert.equal(h.frame.n, e.frame.n, w + ' frame.n');
        assert.equal(h.interior.length, e.interior.length, w + ' zones');
        h.interior.forEach((z, j) => { for (const k of ['x', 'y', 'hx', 'hy', 'zmin', 'zmax']) within(z[k], e.interior[j][k], 0.005, w + ' zone ' + (j + 1) + ' ' + k); within(z.heading, e.interior[j].heading, 0.0005, w + ' zone heading'); });
        assert.equal(h.levels.length, e.levels.length, w + ' levels');
        h.levels.forEach((l, j) => { within(l.z, e.levels[j].z, 0.005, w + ' level z'); within(l.height, e.levels[j].height, 0.005, w + ' level height'); });
        // and the empty project made from it is a valid project of that home, whose first zone is the room
        const p = L.project(h);
        assert.equal(P.check(p).ok, true, w + ': ' + JSON.stringify(P.check(p)));
        assert.equal(p.property.id, e.id); assert.equal(p.items.length, 0);
        assert.equal(p.meta.note, e.measured ? 'Measured in the game.' : 'Computed room: not yet seen in the game.');
        // a custom room: the size the game gives to its room builder, and the floor plan of the project is that size
        assert.equal(h.custom === true, e.custom === true, w + ' custom');
        if (e.custom) {
          for (const k of ['width', 'depth', 'height']) within(h.size[k], e.size[k], 1e-9, w + ' size.' + k);
          within(e.room.w, u.width, 1e-9, w + ' room builder width'); within(e.room.d, u.depth, 1e-9, w + ' room builder depth');
          within(e.room.lo, u.lo, 1e-9, w + ' span'); within(e.room.hi, u.hi, 1e-9, w + ' span');
          assert.equal(e.measured, false, w + ': a custom room is never the measured one');
          within(p.zones[0].hx, u.width / 2 + b.rules.margin, 0.0051, w + ' floor plan: half width');
          within(p.zones[0].hy, (u.depth - b.rules.wall) / 2 + b.rules.margin, 0.0051, w + ' floor plan: half depth');
          within(p.zones[0].x, u.shift, 0.011, w + ' floor plan: where the room stands from its door');
        }
      });
      // the text written back is read back the same
      const again = L.decode(L.encode(d.plan));
      assert.deepEqual(again.plan, d.plan, what + ': encode / decode');
    }
  }
  assert.ok(cases >= 79 && refused >= 18, cases + ' cases, ' + refused + ' refused');
  for (const code of ['newer', 'damaged', 'bad_door', 'bad_kit', 'no_depth', 'twice', 'parties', 'party_order', 'no_fit']) assert.ok(codes.has(code), 'the reference has a case refused for ' + code);
  // custom rooms: accepted ones (one, two and three apartments) and every refusal the game has for them
  assert.ok(cases >= 140 && custom >= 25, cases + ' cases, ' + custom + ' custom rooms accepted');
  for (const code of ['newer', 'damaged', 'mixed', 'twice', 'bad_door', 'too_small', 'no_depth', 'no_door', 'no_fit', 'parties', 'overlap']) assert.ok(customCodes.has(code), 'the reference has a custom layout refused for ' + code);
  for (const n of [1, 2, 3]) assert.ok(VECTORS.some((row) => row.cases.some((c) => c.ok && c.units.length === n && c.units.every((u) => u.custom))), n + ' custom apartment(s)');
  const deep = VECTORS.find((row) => row.deep);
  assert.ok(deep && deep.verified === false && deep.geo.depth > 5 && deep.cases.some((c) => c.ok && c.units[0].custom && c.units[0].depth > 5), 'a real surveyed site with a custom room more than 5 m deep');
});

const BUILT = P.Buildings.list(ONE, FIXED), boroughNow = BUILT.find((b) => b.id === 'borough');
const vectorRow = (id) => VECTORS.find((r) => r.id === id);
const site = (id, more) => Object.assign({ layouts: [] }, vectorRow(id), { cases: undefined, verified: false, default: undefined }, more || {});

test('layouts: for The Borough, what the Studio composes for every ready-made layout is the ready-made layout, project included', () => {
  assert.ok(boroughNow.compose && boroughNow.layouts.length >= 8);
  assert.deepEqual(boroughNow.measured, { door: 1, kit: 1 });
  for (const l of boroughNow.layouts) {
    const made = L.compose(boroughNow, l.text);
    assert.equal(made.ok, true, l.text);
    assert.equal(made.label, l.label.replace(/$/, made.units.length > 1 ? ', separated at ' + made.parties.map((p) => p.toFixed(2) + ' m').join(' and ') : ''), l.text);
    assert.equal(made.units.length, l.units.length);
    made.units.forEach((u, i) => {
      const e = l.units[i];
      for (const k of ['door', 'kit', 'unit', 'at', 'lo', 'hi', 'shift', 'name', 'price', 'measured']) assert.deepEqual(u[k], e[k], l.text + ' unit ' + (i + 1) + ' ' + k);
      assert.deepEqual(u.project, e.project, l.text + ' project of ' + e.unit);
    });
  }
  // the frame of the apartment that has a hand-written catalog entry never moves, whatever the layout
  for (const text of ['1/1:4,2:1/-500', '1/1:4,2:3/-460', '1/1:2/', '1/2:1,1:4/-532']) assert.deepEqual(L.compose(boroughNow, text).units[0].project.frame, FIXED.find((p) => p.property.id === 'borough.apt1').frame, text);
});

test('layouts: what the game wrote by hand for an apartment comes from the building row; the fixed homes only help a row from before', () => {
  const row = ONE[0];
  assert.ok(row.known && row.known['borough.apt1'] && row.measured, 'the row of The Borough carries known and measured');
  // taken as they are
  assert.deepEqual(boroughNow.known, row.known);
  assert.deepEqual(boroughNow.measured, row.measured);
  // and from nowhere else: without the fixed homes, or with fixed homes that say something else, nothing changes
  const lying = JSON.parse(JSON.stringify(FIXED));
  lying.forEach((p) => { p.frame.x += 50; p.property.name = 'Somewhere else'; });
  for (const fixed of [[], undefined, lying]) {
    const b = P.Buildings.list(ONE, fixed)[0];
    assert.deepEqual(b.known, row.known); assert.deepEqual(b.measured, row.measured);
    for (const l of b.layouts) assert.deepEqual(L.compose(b, l.text).units.map((u) => u.project), l.units.map((u) => u.project), l.text);
  }
  // a hand-written price, name or frame in the row is what the Studio shows
  const dear = JSON.parse(JSON.stringify(row));
  dear.known['borough.apt1'].price = 999000; dear.known['borough.apt1'].name = 'The Borough - Penthouse';
  const d = P.Buildings.list([dear], FIXED)[0], home = L.compose(d, d.default).units[0];
  assert.equal(home.price, 999000); assert.equal(home.name, 'The Borough - Penthouse'); assert.equal(home.measured, true);
  assert.equal(L.compose(d, '1/1:4,2:1/-500').units[0].name, 'The Borough - Penthouse', 'a name set by hand is kept in any layout');
  assert.notEqual(L.compose(d, '1/1:4,2:1/-500').units[0].price, 999000, 'the price of a computed room is computed');
  // another measured apartment in the row: that one is the measured one
  const other = Object.assign(JSON.parse(JSON.stringify(row)), { measured: { door: 1, kit: 4 } });
  const o = P.Buildings.list([other], FIXED)[0];
  assert.equal(L.compose(o, '1/1:4/').units[0].measured, true); assert.equal(L.compose(o, '1/1:1/').units[0].measured, false);
  // a row from before these fields: completed from the fixed homes and the ready-made layout marked as measured
  const old = JSON.parse(JSON.stringify(row));
  delete old.known; delete old.measured;
  const before = P.Buildings.list([old], FIXED)[0];
  assert.deepEqual(before.measured, row.measured);
  assert.deepEqual(before.known['borough.apt1'].frame, Object.assign({ n: 1 }, FIXED.find((p) => p.property.id === 'borough.apt1').frame));
  assert.equal(before.known['borough.apt1'].price, row.known['borough.apt1'].price);
  for (const l of before.layouts) assert.deepEqual(L.compose(before, l.text).units.map((u) => [u.name, u.price, u.measured, u.project.frame, u.project.zones]), l.units.map((u) => [u.name, u.price, u.measured, u.project.frame, u.project.zones]), l.text);
  // a surveyed site has neither: nothing is made up for it
  const tower = P.Buildings.list([site('testsite')], FIXED)[0];
  assert.deepEqual(tower.known, {}); assert.equal(tower.measured, null);
});

test('layouts: a choice of rooms starts with each party line in the middle of its range, as the game\'s ready-made list', () => {
  // two neighbours: the game's own range, and the ready-made texts
  for (const l of boroughNow.layouts.filter((q) => q.units.length === 2)) {
    const picks = l.units.map((u) => ({ door: u.door, kit: u.kit })), sorted = picks.slice().sort((x, y) => L.at(boroughNow, x.door) - L.at(boroughNow, y.door));
    assert.deepEqual(L.ranges(boroughNow, picks), [L.partyRange(boroughNow, sorted[0].door, sorted[0].kit, sorted[1].door, sorted[1].kit)], l.text);
    assert.equal(L.start(boroughNow, picks.slice().reverse()).text, l.text);
  }
  const tower = P.Buildings.list([site('testsite')], [])[0];
  // (cases of ready-made rooms: custom rooms have no party line)
  for (const c of vectorRow('testsite').cases.filter((q) => q.ok && q.units.length === 2 && q.units.every((u) => u.kit))) {
    const picks = c.units.map((u) => ({ door: u.door, kit: u.kit })), by = picks.slice().sort((x, y) => L.at(tower, x.door) - L.at(tower, y.door));
    const range = L.partyRange(tower, by[0].door, by[0].kit, by[1].door, by[1].kit);
    if (by[1].door - by[0].door === 1) assert.deepEqual(L.ranges(tower, picks), [range], c.text);
  }
  // three apartments: every line in the middle of what it can have, and the game's rule accepts the result
  for (const kits of [[4, 4, 4], [3, 3, 3], [4, 2, 4], [2, 4, 3], [3, 4, 2]]) {
    const picks = kits.map((kit, i) => ({ door: i + 1, kit })), st = L.start(tower, picks), ranges = L.ranges(tower, picks);
    assert.ok(st.plan && ranges.length === 2, kits.join());
    st.plan.parties.forEach((p, i) => within(p, (ranges[i][0] + ranges[i][1]) / 2, 0.0151, kits.join() + ' line ' + i));
    const made = L.compose(tower, st.text);
    assert.equal(made.ok, true, st.text);
    assert.ok(made.units.every((u) => u.measured === false && u.project.meta.note.startsWith('Computed room')));
    // moving a line: both ends of its range are accepted, one centimetre further is refused or outside
    for (let i = 0; i < 2; i++) {
      const [lo, hi] = L.rangeAt(tower, st.plan, i);
      assert.ok(lo <= st.plan.parties[i] && st.plan.parties[i] <= hi);
      for (const [v, good] of [[lo, true], [hi, true], [P.r2(lo - 0.02), false], [P.r2(hi + 0.02), false]]) {
        const parties = st.plan.parties.slice(); parties[i] = v;
        assert.equal(!!L.solve(tower, { units: st.plan.units, parties }).units, good, kits.join() + ' line ' + i + ' at ' + v);
      }
    }
  }
  // rooms that cannot stand side by side: said, with the game's reason
  assert.equal(L.ranges(tower, [{ door: 1, kit: 1 }, { door: 2, kit: 1 }, { door: 3, kit: 1 }]), null);
  assert.deepEqual(L.start(tower, [{ door: 1, kit: 1 }, { door: 2, kit: 1 }, { door: 3, kit: 1 }]), { code: 'no_fit' });
  assert.deepEqual(L.start(tower, []), { code: 'no_unit' });
  assert.deepEqual(L.start(tower, [{ door: 1, kit: 4 }, { door: 1, kit: 3 }]), { code: 'twice' });
  assert.deepEqual(L.start(tower, [{ door: 7, kit: 4 }]), { code: 'bad_door' });
  // a room deeper than the building: refused for that building, whatever the door
  const shallow = P.Buildings.list([site('shallowsite')], [])[0];
  assert.deepEqual(shallow.kits.map((k) => L.tooDeep(shallow, k.n)), [true, false, true, false]);
  assert.deepEqual(L.start(shallow, [{ door: 1, kit: 1 }]), { code: 'no_depth' });
  assert.equal(L.compose(shallow, L.start(shallow, [{ door: 1, kit: 2 }]).text).ok, true);
  assert.equal(boroughNow.kits.some((k) => L.tooDeep(boroughNow, k.n)), false);
});

test('buildings: a surveyed site has no apartment until a layout is composed; a composed layout is a layout like the others', () => {
  const rows = ONE.concat([site('testsite', { confidence: 'B', checks: ['Door 2 opens inwards'], gps: { x: 100, y: 200, z: 51 } }), site('shallowsite'), site('testsite')]);
  const all = P.Buildings.list(rows, FIXED);
  assert.deepEqual(all.map((b) => b.id), ['borough', 'testsite', 'shallowsite'], 'a second row with the same id is left out');
  const tower = all[1];
  assert.equal(tower.verified, false); assert.equal(tower.default, null); assert.deepEqual(tower.layouts, []);
  assert.equal(all[0].verified, true);
  assert.equal(P.Buildings.resolve(tower, undefined), P.Buildings.NONE);
  assert.equal(P.Buildings.resolve(tower, 'nonsense'), P.Buildings.NONE);
  assert.equal(P.Buildings.resolve(tower, '1/1:1,2:1,3:1/400,1200'), P.Buildings.NONE, 'a layout the computation refuses gives no apartment');
  const ids = (chosen) => P.Buildings.homes(FIXED, all, chosen).map((p) => p.property.id);
  const fixedIds = ids({});
  assert.ok(!fixedIds.some((id) => id.startsWith('testsite')), 'no home for a site nobody laid out');
  const text = L.start(tower, [{ door: 1, kit: 4 }, { door: 3, kit: 2 }]).text;
  assert.deepEqual(ids({ testsite: text }), fixedIds.concat(['testsite.apt1', 'testsite.apt3']));
  const made = P.Buildings.resolve(tower, text);
  assert.equal(made.text, text); assert.equal(made.units.length, 2);
  assert.equal(P.Buildings.find(all, { testsite: text }, 'testsite.apt3').unit.unit, 'testsite.apt3');
  assert.equal(P.Buildings.find(all, { testsite: text }, 'testsite.apt2').unit, null);
  assert.equal(P.Buildings.exact(tower, null), P.Buildings.NONE);
  assert.equal(P.Buildings.exact(tower, '1/1:1,2:1,3:1/400,1200'), null);
  // The Borough: a composed layout is taken as asked; one the computation refuses falls back on the default
  const custom = '1/1:4,2:1/-500';
  assert.equal(P.Buildings.resolve(boroughNow, custom).text, custom);
  assert.equal(P.Buildings.resolve(boroughNow, custom).units[0].lo, -5);
  assert.equal(P.Buildings.resolve(boroughNow, '1/1:1,2:1/-495').text, boroughNow.default);
  assert.equal(P.Buildings.resolve(boroughNow, undefined).text, boroughNow.default);
  assert.equal(P.Buildings.exact(boroughNow, boroughNow.layouts[4].text), boroughNow.layouts[4], 'a ready-made layout stays the data\'s own');
  // the plan of a composed layout: rooms, shares and party lines
  const sk = P.Buildings.sketch(tower, L.compose(tower, '1/1:4,2:4,3:4/400,1200'));
  assert.deepEqual(sk.parties, [4, 12]); assert.equal(sk.rooms.length, 3);
  assert.deepEqual(P.Buildings.sketch(tower, P.Buildings.NONE).rooms, []);
  // a row that has neither ready-made layouts nor what is needed to compose is left out
  assert.deepEqual(P.Buildings.list([Object.assign(site('testsite'), { geo: undefined })], []), []);
  // a survey may give the wall as seen from its first door only: the plan still reaches every door and room
  const narrow = site('testsite');
  narrow.wall = Object.assign({}, narrow.wall, { hi: 7.5 });
  const n = P.Buildings.list([narrow], [])[0], plan = P.Buildings.sketch(n, L.compose(n, '1/1:4,2:4,3:4/400,1200'));
  assert.deepEqual(P.Buildings.extent(n), [-2, 18]); assert.equal(P.Buildings.width(n), 20);
  assert.deepEqual([plan.x0, plan.x1], [-2, 18]);
  assert.ok(plan.rooms.every((r) => r.x0 >= plan.x0 && r.x1 <= plan.x1) && plan.doors.every((d) => d.at > plan.x0 && d.at < plan.x1));
  assert.deepEqual(P.Buildings.extent(tower), [tower.wall.lo, tower.wall.hi]);
  assert.deepEqual(P.Buildings.extent(boroughNow), [boroughNow.wall.lo, boroughNow.wall.hi]);
});

// ---- the real data: The Borough and every surveyed site of studio/js/buildings-data.js -------------------------
test('real data: every building loads; a surveyed site is unverified, has no apartment and adds no home, and a room can be composed behind its first door', () => {
  const all = P.Buildings.list(RAW, FIXED);
  assert.equal(all.length, RAW.length, 'no row of the real data is left out');
  assert.equal(new Set(all.map((b) => b.id)).size, all.length, 'every id once');
  const seen = all.filter((b) => b.verified), sites = all.filter((b) => !b.verified);
  assert.ok(seen.some((b) => b.id === 'borough' && b.default && b.layouts.length > 0), 'The Borough is there, seen in the game, with its layouts');
  // the homes that exist before anything is composed are the same as without any surveyed site
  const ids = (list, chosen) => P.Buildings.homes(FIXED, list, chosen).map((p) => p.property.id);
  assert.deepEqual(ids(all, {}), ids(seen, {}), 'a surveyed site adds no home until a layout is used for it');
  const units = new Set();
  const roomless = [], outside = [], wrong = [];
  for (const b of sites) {
    assert.equal(RAW.find((r) => r.id === b.id).verified, false, b.id + ': marked as not verified in the data');
    assert.equal(b.compose, true, b.id + ': has what is needed to compose');
    assert.equal(b.default, null, b.id); assert.deepEqual(b.layouts, [], b.id);
    assert.deepEqual(b.known, {}, b.id); assert.equal(b.measured, null, b.id);
    assert.equal(P.Buildings.resolve(b, undefined), P.Buildings.NONE, b.id + ': no apartment');
    assert.equal(P.Buildings.find(all, {}, b.doors[0].unit).unit, null, b.id);
    for (const d of b.doors) { assert.ok(!units.has(d.unit), d.unit + ' belongs to one door only'); units.add(d.unit); }
    b.doors.forEach((d) => within(L.at(b, d.n), d.at, 1e-9, b.id + ' door ' + d.n + ' position'));
    // at least one ready-made room behind the first door (and behind each other door, alone)
    for (const d of b.doors) {
      const fits = b.kits.filter((k) => { const st = L.start(b, [{ door: d.n, kit: k.n }]); return !!st.text && L.compose(b, st.text).ok; });
      if (!fits.length) roomless.push(b.id + ' door ' + d.n);
      if (d.n !== 1 || !fits.length) continue;
      const text = L.start(b, [{ door: 1, kit: fits[0].n }]).text, made = P.Buildings.resolve(b, text), u = made.units[0];
      if (!(made.text === text && made.units.length === 1 && u.unit === d.unit && u.measured === false && P.check(u.project).ok
        && u.project.property.id === d.unit && u.project.meta.note === 'Computed room: not yet seen in the game.' && u.price >= 5000)) wrong.push(b.id);
      assert.deepEqual(ids(all, { [b.id]: text }), ids(all, {}).concat([d.unit]), b.id + ': once used, its apartment is a home');
      // the plan shows the room and every door inside the stretch of wall
      const sk = P.Buildings.sketch(b, made);
      if (!(sk.rooms[0].x0 >= sk.x0 - 0.011 && sk.rooms[0].x1 <= sk.x1 + 0.011 && sk.doors.every((q) => q.at >= sk.x0 && q.at <= sk.x1))) outside.push(b.id);
    }
  }
  assert.deepEqual(roomless, [], 'sites where no ready-made room can be composed behind a door');
  assert.deepEqual(wrong, [], 'sites whose composed apartment is not a valid computed home');
  assert.deepEqual(outside, [], 'sites whose plan leaves a room or a door outside the wall');
  for (const b of sites) assert.ok(['A', 'B', undefined].includes(b.confidence), b.id + ': confidence ' + b.confidence);
});

// ---- custom rooms: any width and depth, placed freely along the wall -------------------------------------------
const customCases = (row) => row.cases.filter((c) => c.text.includes(':c'));
test('custom rooms: the text is read and written as the game does; The Borough door 1 ends 0.55 m right of its door', () => {
  assert.deepEqual(L.decode('1/1:c-540_55_480/'), { plan: { units: [{ door: 1, left: -5.4, right: 0.55, depth: 4.8 }], parties: [] } });
  assert.equal(L.encode({ units: [{ door: 1, left: -5.4, right: 0.55, depth: 4.8 }, { door: 2, left: -7, right: 1.73, depth: 3.5 }], parties: [] }), '1/1:c-540_55_480,2:c-700_173_350/');
  assert.equal(L.encode({ units: [{ door: 1, left: -5.404, right: 0.5549, depth: 4.796 }], parties: [] }), '1/1:c-540_55_480/', 'written in whole centimetres');
  for (const text of ['1/1:c-540_55_480/', '1/1:c-400_55_500,2:c-700_173_350/', '1/1:c-540_55_480,2:1/-495']) assert.equal(P.Buildings.valid(text), true, text);
  for (const text of ['1/1:c-540_55/', '1/1:c-5.4_55_480/', '1/1:C-540_55_480/', '1/1:c-540_55_480', '1/1:c-540_55_480/ ', '1/1:c-540_55_-480/', '1/' + '1:c-300_300_400,'.repeat(9) + '1:c-300_300_400/'])
    assert.equal(P.Buildings.valid(text), false, text);
  // what the game answers for The Borough, by the reference: 0.55 m is the only right edge door 1 accepts
  const row = vectorRow('borough'), answer = (text) => { const c = row.cases.find((q) => q.text === text); assert.ok(c, text + ' is in the reference'); return c.ok ? 'ok' : c.code; };
  assert.deepEqual(['1/1:c-540_54_480/', '1/1:c-540_55_480/', '1/1:c-540_56_480/'].map(answer), ['no_door', 'ok', 'no_fit']);
  const lim = L.limits(boroughNow, [{ door: 1, left: -5.4, right: 0.55, depth: 4.8 }], 1);
  assert.deepEqual(lim.right, [0.55, 0.55]);
  assert.deepEqual(lim.left, [-14.22, -2.45]);
  assert.deepEqual(lim.depth, [3, 5.47]);
  assert.deepEqual(['1/1:c-1422_55_547/', '1/1:c-1423_55_547/', '1/1:c-540_55_548/', '1/1:c-245_55_300/', '1/1:c-244_55_300/'].map(answer), ['ok', 'no_fit', 'no_depth', 'ok', 'too_small']);
  // a custom layout is a layout: label, homes, price, and it is never said to be measured
  const made = P.Buildings.exact(boroughNow, '1/1:c-540_55_480/');
  assert.equal(made.label, '1 apartment: Custom room 5.95 × 4.80 m (door 1, 5.40 m left to 0.55 m right)');
  assert.equal(made.units[0].price, row.cases.find((q) => q.text === '1/1:c-540_55_480/').homes[0].price);
  assert.equal(made.units[0].measured, false); assert.equal(made.units[0].project.meta.note, 'Computed room: not yet seen in the game.');
  assert.deepEqual(made.units[0].project.frame, boroughNow.layouts.find((l) => l.text === boroughNow.default).units[0].project.frame, 'the frame of apartment 1 never moves');
  assert.equal(P.Buildings.resolve(boroughNow, '1/1:c-540_56_480/').text, boroughNow.default, 'a custom layout the game refuses falls back on the default');
  assert.equal(P.Buildings.exact(boroughNow, '1/1:c-540_55_480,2:1/-495'), null, 'mixed: refused');
  assert.equal(P.Buildings.exact(boroughNow, '1/1:c-400_55_500,2:c-700_173_350/').label, '2 apartments: Custom room 4.55 × 5.00 m (door 1, 4.00 m left to 0.55 m right) + Custom room 8.73 × 3.50 m (door 2, 7.00 m left to 1.73 m right)');
  // every code has its sentence; the three shared codes are worded for custom rooms when the text is one
  for (const code of ['mixed', 'too_small', 'no_door', 'overlap']) assert.equal(typeof L.REASONS[code], 'string', code);
  assert.equal(L.reason('no_fit', '1/1:c-540_56_480/'), 'A custom room goes past the end of the empty volume (it must stop 0.13 m before it).');
  assert.equal(L.reason('no_fit', '1/1:1,2:3/-495'), 'These rooms do not fit side by side behind these doors.');
  assert.equal(L.reason('no_fit'), 'These rooms do not fit side by side behind these doors.');
  assert.equal(L.reason('no_depth', '1/1:c-540_55_548/'), 'A custom room is deeper than the space behind the wall.');
  assert.equal(L.reason('too_small', '1/1:c-244_55_300/'), 'A custom room must be at least 3 m wide and 3 m deep.');
});

test('custom rooms: the limits shown for each edge are exactly what the game accepts (each end accepted, one centimetre further refused)', () => {
  let rooms = 0, ends = 0;
  for (const row of VECTORS) {
    const b = reference(row);
    for (const c of customCases(row).filter((q) => q.ok)) {
      const plan = L.decode(c.text).plan;
      for (const u of plan.units) {
        rooms++;
        const lim = L.limits(b, plan.units, u.door), what = row.id + ' "' + c.text + '" door ' + u.door;
        const tryWith = (key, v) => L.solve(b, { units: plan.units.map((q) => (q === u ? Object.assign({}, q, { [key]: v }) : q)), parties: [] });
        for (const [key, range] of [['left', lim.left], ['right', lim.right], ['depth', lim.depth]]) {
          assert.ok(range[0] <= u[key] + 1e-9 && u[key] <= range[1] + 1e-9, what + ': its ' + key + ' ' + u[key] + ' is inside ' + range.join(' .. '));
          for (const v of range) { ends++; assert.ok(tryWith(key, v).units, what + ': ' + key + ' at ' + v + ' is accepted (' + tryWith(key, v).code + ')'); }
          assert.ok(tryWith(key, P.r2(range[0] - 0.01)).code, what + ': ' + key + ' at ' + P.r2(range[0] - 0.01) + ' is refused');
          assert.ok(tryWith(key, P.r2(range[1] + 0.01)).code, what + ': ' + key + ' at ' + P.r2(range[1] + 0.01) + ' is refused');
          assert.equal(Math.abs(range[0] * 100 - Math.round(range[0] * 100)) < 1e-9 && Math.abs(range[1] * 100 - Math.round(range[1] * 100)) < 1e-9, true, what + ': whole centimetres');
        }
      }
    }
  }
  assert.ok(rooms >= 25 && ends >= 150, rooms + ' rooms, ' + ends + ' ends');
  // a neighbour is a limit: Test Tower, a room behind door 1 that ends 5 m right of it leaves door 2 (8 m further) 2.73 m to its left
  const tower = P.Buildings.list([site('testsite')], [])[0];
  const two = [{ door: 1, left: -1.8, right: 5, depth: 4 }, { door: 2, left: -2.5, right: 3, depth: 4 }];
  assert.equal(L.limits(tower, two, 2).left[0], -2.73); assert.equal(L.limits(tower, two, 1).right[1], 5.23);
  assert.equal(vectorRow('testsite').cases.find((q) => q.text === '1/1:c-180_500_400,2:c-273_300_400/').ok, true);
  assert.equal(vectorRow('testsite').cases.find((q) => q.text === '1/1:c-180_500_400,2:c-274_300_400/').code, 'overlap');
});

test('custom rooms: a room is placed where it fits (starting size, ready-made size, next to a neighbour), or not at all', () => {
  const tower = P.Buildings.list([site('testsite')], [])[0], ok = (b, units) => !!L.solve(b, { units, parties: [] }).units;
  // The Borough, door 1: 5 m wide, pushed left so that it ends 0.55 m right of the door
  assert.deepEqual(L.place(boroughNow, [], 1, 5, 4, 0), { left: -4.45, right: 0.55, depth: 4 });
  assert.deepEqual(L.place(boroughNow, [], 2, 5, 4, 0), { left: -2.5, right: 2.5, depth: 4 });
  assert.deepEqual(L.place(boroughNow, [], 1, 5, 9, 0).depth, 5.47, 'no deeper than the volume');
  assert.deepEqual(L.place(boroughNow, [], 1, 40, 4, 0), { left: -14.22, right: 0.55, depth: 4 }, 'no wider than the volume');
  assert.deepEqual(L.place(boroughNow, [], 1, 1, 1, 0), { left: -2.45, right: 0.55, depth: 3 }, 'never smaller than 3 x 3 m');
  assert.equal(L.place(boroughNow, [], 3, 5, 4, 0), null, 'no such door');
  // next to a neighbour: door 2 of The Borough stands 6 m left of door 1
  const first = Object.assign({ door: 1 }, L.place(boroughNow, [], 1, 5, 4, 0));
  const second = Object.assign({ door: 2 }, L.place(boroughNow, [first], 2, 8.5, 4, 0));
  assert.ok(ok(boroughNow, [first, second]), JSON.stringify(second));
  assert.equal(second.right, P.r2(-4.45 + 6 - 0.27), 'stops 0.27 m before the neighbour room (0.131 m kept on each side, to the centimetre)');
  assert.equal(L.limits(boroughNow, [first, second], 2).right[1], second.right);
  // no free wall left behind a door: nothing can be placed there
  const wide = { door: 1, left: -1.8, right: 15.2, depth: 4 };
  assert.ok(ok(tower, [wide]));
  assert.equal(L.place(tower, [wide], 2, 5, 4, 0), null, 'door 2 stands inside the room of door 1');
  assert.equal(L.place(tower, [wide], 3, 5, 4, 0), null, 'less than 3 m of free wall is left around door 3');
  const shorter = { door: 1, left: -1.8, right: 12, depth: 4 }, third = L.place(tower, [shorter], 3, 5, 4, 0);
  assert.deepEqual(third, { left: -3.13, right: 1.87, depth: 4 }, 'pushed against the end of the volume, 0.13 m before it');
  assert.ok(ok(tower, [shorter, Object.assign({ door: 3 }, third)]));
  // every ready-made room of every building of the reference becomes a custom room the game accepts, at the same place when it fits
  for (const row of VECTORS) {
    const b = reference(row);
    for (const c of row.cases.filter((q) => q.ok && q.units.every((u) => u.kit))) {
      const units = [];
      for (const u of c.units.slice().sort((x, y) => x.at - y.at)) {
        const k = b.kits[u.kit - 1], room = L.place(b, units, u.door, k.w, k.d, u.shift);
        assert.ok(room, row.id + ' "' + c.text + '" door ' + u.door);
        units.push(Object.assign({ door: u.door }, room));
        within(room.right - room.left, k.w, 0.0101, row.id + ' "' + c.text + '" width'); within(room.depth, k.d, 0.0051, 'depth');
        within((room.left + room.right) / 2, u.shift, 0.0151, row.id + ' "' + c.text + '" door ' + u.door + ': same place');
      }
      assert.ok(ok(b, units), row.id + ' "' + c.text + '" as custom rooms: ' + L.solve(b, { units, parties: [] }).code);
    }
  }
});

test('custom rooms: the plan, and a furnished project keeps everything when its room changes size', () => {
  const made = P.Buildings.exact(boroughNow, '1/1:c-400_55_500,2:c-700_173_350/'), sk = P.Buildings.sketch(boroughNow, made);
  assert.deepEqual(sk.parties, [], 'no party line between custom rooms');
  assert.deepEqual(sk.rooms.map((r) => [r.door, r.custom, r.kit, r.w, r.d, r.x0, r.x1, r.y1]), [[1, true, 'Custom room', 4.55, 5, -4, 0.55, P.r2(boroughNow.wall.hall + 5)], [2, true, 'Custom room', 8.73, 3.5, -13, -4.27, P.r2(boroughNow.wall.hall + 3.5)]]);
  assert.ok(sk.rooms[1].x1 + 0.26 <= sk.rooms[0].x0 && sk.rooms.every((r) => r.x0 >= sk.x0 && r.x1 <= sk.x1 && r.y1 <= sk.y1));
  // rooms the game would refuse are still drawn while they are being typed
  const draft = L.draftUnits(boroughNow, { units: [{ door: 1, left: -2, right: 3, depth: 9 }, { door: 7, left: -2, right: 2, depth: 3 }], parties: [] });
  assert.deepEqual(draft.map((u) => [u.door, u.width, u.depth, u.name]), [[1, 5, 9, 'The Borough - Apartment 1']]);
  assert.ok(draft[0].price >= 5000);
  // a project furnished in the 8.5 m room, moved to a custom room: every row kept, what is outside is counted, and back
  const big = boroughNow.layouts.find((l) => l.text === boroughNow.default).units[0].project, small = P.Buildings.exact(boroughNow, '1/1:c-245_55_300/').units[0].project;
  const wide = P.Buildings.exact(boroughNow, '1/1:c-1422_55_547/').units[0].project;
  assert.equal(P.sameRoom(big, small), false); assert.equal(P.sameRoom(small, wide), false); assert.equal(P.sameRoom(small, JSON.parse(JSON.stringify(small))), true);
  assert.ok(wide.zones[0].hx > big.zones[0].hx && big.zones[0].hx > small.zones[0].hx && wide.zones[0].hy > small.zones[0].hy, 'the floor plan follows the size of the custom room');
  const p = JSON.parse(JSON.stringify(big));
  p.models = ['prop_sofa_01a', 'prop_lamp_floor_01'];
  p.items = [[1, -7, 3, -1, 0, 0], [2, -1, 3, -1, 90, 2], [1, -6.5, 4, -1, 180, 0]];       // two far from the door, one near it
  p.walls = [[-7.5, 3.5, -5.5, 3.5, -1, 'a'], [-3, 2, -1, 2, -1, 'b']];
  assert.equal(P.check(p).ok, true);
  assert.deepEqual(P.outside(P.expand(p), defOf), { items: 0, walls: 0 });
  const moved = P.refit(p, small);                                  // the room now goes from 2.45 m left of the door to 0.55 m right of it
  assert.equal(P.check(moved).ok, true); assert.equal(P.sameRoom(moved, small), true);
  assert.deepEqual(moved.items, p.items); assert.deepEqual(moved.walls, p.walls); assert.deepEqual(moved.models, p.models);
  assert.deepEqual(moved.frame, p.frame, 'the origin of the apartment does not move');
  assert.deepEqual(P.outside(P.expand(moved), defOf), { items: 2, walls: 2 });
  const back = P.refit(moved, wide);                                // the whole volume: everything is inside again
  assert.deepEqual(back.items, p.items); assert.deepEqual(back.walls, p.walls);
  assert.deepEqual(P.outside(P.expand(back), defOf), { items: 0, walls: 0 });
});

test('real data: a custom room of the starting size can be drawn behind every door of every building, and the game\'s rule accepts it', () => {
  const all = P.Buildings.list(RAW, FIXED), none = [], wrong = [];
  let rooms = 0;
  for (const b of all) for (const d of b.doors) {
    const room = L.place(b, [], d.n, 5, 4, 0);
    if (!room) { none.push(b.id + ' door ' + d.n); continue; }
    rooms++;
    const text = L.encode({ units: [Object.assign({ door: d.n }, room)], parties: [] }), made = P.Buildings.exact(b, text);
    if (!(made && made.units.length === 1 && made.units[0].custom && made.units[0].measured === false && P.check(made.units[0].project).ok && made.units[0].price >= 5000 && text.length <= 120)) wrong.push(b.id + ' ' + text);
    // the widest and deepest room the limits allow there is accepted too
    const lim = L.limits(b, [], d.n), full = L.encode({ units: [{ door: d.n, left: lim.lo, right: lim.hi, depth: lim.depth[1] }], parties: [] });
    if (!P.Buildings.exact(b, full)) wrong.push(b.id + ' ' + full);
  }
  assert.deepEqual(wrong, [], 'custom rooms the Studio offers and the rule refuses');
  assert.deepEqual(none, [], 'doors behind which no 3 m room can stand');
  assert.ok(rooms >= all.length);
});

test('ready-made sets: every one is a composition of the pieces of its room, and can be put down in another home', () => {
  const all = P.Sets.list();
  assert.deepEqual(P.Sets.rooms(), ['Living room', 'Dining', 'Kitchen', 'Bedroom', 'Bathroom', 'Office']);
  assert.equal(all.length, P.Sets.rooms().reduce((n, r) => n + P.Sets.list(r).length, 0));
  assert.equal(P.Sets.make(all.length), null);
  const has = { 'Living room': /sofa|chair/, Dining: /table/, Kitchen: /kitchen|cooker|fridge/, Bedroom: /bed/, Bathroom: /toilet|bath|sink/, Office: /desk/ };
  for (const q of all) {
    const c = P.Sets.make(q.index);
    assert.ok(P.checkComposition(c), q.room + ' ' + q.name);
    assert.equal(c.items.length, q.count);
    assert.ok(c.items.some((i) => has[q.room].test(i.model)), q.room + ' ' + q.name + ': ' + c.items.map((i) => i.model).join());
    assert.ok(Math.min(...c.items.map((i) => i.z)) === 0, 'it stands on the floor');
  }
  assert.ok(all.every((q, i) => all.findIndex((r) => r.room === q.room && r.name === q.name) === i), 'no two sets of a room share a name');
});

test('weight in game: every object counted; near what the game was seen to hold for four of the plans', () => {
  // Read in the game's log on 26 Dec 2026, before the ceiling lights and the inside of the partitions changed: the count is
  // exact for the present code (shell.test.js), so it may be a few objects away from these.
  const counted = { signature: 210, two_bed: 162, one_bed: 138, penthouse: 233 };
  for (const id of Object.keys(counted)) {
    const doc = P.expand(P.Plans.make(id, '', true)), n = P.weight(doc), w = P.weightParts(doc);
    assert.ok(Math.abs(n - w.doors - counted[id]) <= 10, id + ': ' + n + ' for ' + counted[id]);      // these homes had no inner door then
    assert.equal(w.items + w.panels + w.cores + w.doors + w.room, n); assert.equal(Object.values(w.shell).reduce((a, b) => a + b, 0), w.room);
    assert.ok(w.items === doc.items.length && w.cores > 0 && w.room > 50, id);
  }
  const one = (model) => { const d = P.expand(Object.assign(P.blank('free', 'T', 12, 8, 2.8), { version: 2, walls: [[-6, 4, 6, 4, 0, 'a', 4, 1.2]], doors: [[1, 1, model, 'left', 'in', 0]] })); return P.weightParts(d).doors; };
  assert.deepEqual([one('oak'), one('slim'), one('slide')], [3, 2, 1], 'a leaf, its frame if it has one, and what closes the wall above it; a door that slides is alone');
  assert.deepEqual([P.roomHeight({ windows: 'b0.00wn' }, 3.15), P.roomHeight({}, 3.15)], [2.78, 3.15], 'windows bring the finished ceiling');
  const open = (furnished) => P.expand(Object.assign(P.Plans.make('two_bed', '', furnished), { doors: undefined })), bare = P.weight(open(false));      // without its doors
  assert.ok(bare < P.weight(open(true)), 'furniture counts');
  const doc = open(false), wall = doc.walls.find((w) => w.openings.length && P.wallBuilt(w, P.roomOf(doc)).openings[0].hole.width > 1.1 - 0.01); wall.openings[0].door = { model: 'oak', hinge: 'left', swing: 'in', open: false };
  const parts = P.weightParts(doc);
  assert.ok(parts.doors >= 1 && P.weight(doc) === parts.items + parts.panels + parts.cores + parts.doors + parts.room, 'a door counts, with its frame and what closes the wall round it');
  wall.openings[0].door.model = 'unknown_door'; assert.equal(P.weight(doc), bare, 'a door the game does not put does not');
});

console.log(passed + ' passed' + (process.exitCode ? ', some FAILED' : ', 0 failed') + ' (studio core)');
