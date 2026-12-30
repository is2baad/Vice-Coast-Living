// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The figures behind the editing tools (js/edit.js), without a page:  node tests/studio/edit.test.js
'use strict';
const assert = require('node:assert/strict');
const path = require('node:path');
const STUDIO = path.join(path.dirname(path.dirname(__dirname)), 'studio');
const P = require(path.join(STUDIO, 'js', 'vcl-project.js')), E = require(path.join(STUDIO, 'js', 'edit.js')), Share = require(path.join(STUDIO, 'js', 'vcl-share.js'));

let passed = 0;
function test(name, fn) {
  try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; }
}
const near = (a, b, tol, what) => assert.ok(Math.abs(a - b) <= (tol || 0.0051), (what || '') + ' ' + a + ' is not ' + b);
// a table 2 x 1 x 0.75 whose origin is in a corner, a stool centred on its origin, a bowl
const DEFS = { table: { min: [0, 0, 0], max: [2, 1, 0.75], sub: 'tables' }, stool: { min: [-0.2, -0.2, 0], max: [0.2, 0.2, 0.5], sub: 'stools' }, bowl: { min: [-0.1, -0.1, 0], max: [0.1, 0.1, 0.1], sub: 'ornaments' } };
const defOf = (m) => DEFS[m] || null, box = (it) => P.footprint(defOf(it.model), it);
const put = (items, changes) => items.map((it) => Object.assign({}, it, changes[it.id]));
const plan = (rows, walls) => Object.assign(P.blank('free', 'T', 10, 8, 2.8), { models: ['table', 'stool', 'bowl'], items: rows }, walls ? { version: 2, walls } : {});

test('what the Studio does not know in a project is written back as it was; a project without any is written as before', () => {
  const old = plan([[1, 1, 2, 0, 90, 0], [2, 3, 3, 0, 0, 2]], [[0, 1, 0, 6, 0, 'a', 1.6, 1]]);
  assert.deepEqual(E.pack(E.open(JSON.parse(JSON.stringify(old)))), P.pack(P.expand(JSON.parse(JSON.stringify(old)))), 'nothing added to an old project');
  assert.ok(!('marks' in E.pack(E.open(old))));
  const next = JSON.parse(JSON.stringify(old));
  Object.assign(next, { weather: { rain: true }, finish: { walls: 'white', trim: 'gold' } });
  next.items[1].push({ note: 'x' }); next.zones[0].windows = [1, 2]; next.floors[0].slab = 'oak'; next.property.owner = 'Lucia'; next.frame.room = 4;
  const doc = E.open(next), out = E.pack(doc);
  assert.deepEqual(out.weather, { rain: true }); assert.deepEqual(out.finish, { trim: 'gold', walls: 'white' }); assert.deepEqual(out.items[1].slice(6), [{ note: 'x' }]);
  assert.deepEqual(out.zones[0].windows, [1, 2]); assert.equal(out.floors[0].slab, 'oak'); assert.equal(out.property.owner, 'Lucia'); assert.equal(out.frame.room, 4);
  assert.deepEqual(E.pack(E.open(out)), out, 'and again');
  // it follows its piece when the pieces before it go
  doc.items.shift(); assert.deepEqual(E.pack(doc).items[0].slice(6), [{ note: 'x' }]);
});

test('how many pieces a home holds: 266 objects, all counted, with what the game says it adds', () => {
  const p = plan([[1, 1, 2, 0, 90, 0], [2, 3, 3, 0, 0, 2]], [[0, 1, 0, 6, 0, 'a', 1.6, 1]]), doc = P.expand(p), bare = P.weight(doc) - 2;
  assert.equal(P.roomFor(doc), P.HOME_MOST - P.UNSEEN - bare);
  p.meta.extra = 31; const told = P.expand(p); assert.equal(P.roomFor(told), 266 - 31 - bare); assert.equal(P.pack(told).meta.extra, 31, 'kept with the project');
  told.items.push(Object.assign({}, told.items[0], { id: 99 })); assert.equal(P.roomFor(told), 266 - 31 - bare, 'his furniture is not what takes the room');
  p.meta.extra = 'x'; assert.equal(P.roomFor(P.expand(p)), P.HOME_MOST - P.UNSEEN - bare);
  const villa = P.expand({ format: P.FORMAT, version: 1, property: { id: 'villa.coastal' }, zones: [], models: [], items: [], meta: { extra: 227 } }); assert.equal(P.roomFor(villa), 39);
  assert.equal(P.fullText(143), 'This home is full: 143 pieces. Remove something first.'); assert.equal(P.keptText(1), '1 piece is kept but not shown: this home is full.');
});

test('marks: locked and secondary pieces, kept in the project and in a .vcl file, dropped when they point nowhere', () => {
  const p = plan([[1, 1, 2, 0, 0, 0], [2, 3, 3, 0, 0, 0], [3, 3, 3, 0.5, 0, 0]]);
  p.marks = { locked: [1, 1, 9, 'x'], secondary: [3, 0], lighter: true };
  const doc = E.open(p);
  assert.deepEqual(doc.items.map((i) => [!!i.locked, !!i.second]), [[true, false], [false, false], [false, true]]);
  assert.deepEqual(E.pack(doc).marks, { locked: [1], secondary: [3], lighter: true });
  assert.equal(P.check(E.pack(doc)).ok, true); assert.equal(E.pack(doc).items.length, 3, 'no piece is taken out');
  const file = Share.wrap(E.pack(doc), { meta: { name: 'x' } }), back = Share.parse(JSON.stringify(file.share));
  assert.deepEqual(back.share.project.marks, { locked: [1], secondary: [3], lighter: true });
  const bad = Share.parse(JSON.stringify(Object.assign({}, file.share, { project: Object.assign({}, file.share.project, { marks: 'x' }) })));
  assert.ok(bad.ok && bad.share.project.marks === undefined);
  for (const m of [null, 3, [], { locked: 'x' }]) assert.equal(E.open(Object.assign(plan([[1, 1, 2, 0, 0, 0]]), { marks: m })).items[0].locked, undefined);
});

test('an opening keeps what it holds when it is moved or resized', () => {
  const o = E.opening({ at: 1, width: 0.9, door: { model: 'm', hinge: 'left', swing: 'in', open: 0 } }, { at: 1.234 });
  assert.deepEqual(o, { at: 1.23, width: 0.9, door: { model: 'm', hinge: 'left', swing: 'in', open: 0 } });
  const w = E.stretch({ x1: 0, y1: 0, x2: 5, y2: 0, openings: [{ at: 2, width: 1, door: { model: 'm' } }] }, 6, 'end');
  assert.deepEqual([w.x1, w.x2, w.openings[0]], [-1, 5, { at: 3, width: 1, door: { model: 'm' } }], 'the opening stays where it is in the home');
  assert.deepEqual(['start', 'middle'].map((k) => { const r = E.stretch({ x1: 0, y1: 0, x2: 5, y2: 0, openings: [] }, 6, k); return [r.x1, r.x2]; }), [[0, 6], [-0.5, 5.5]]);
});

test('mirror: the boxes are exchanged about the middle of the selection; twice gives the first plan back', () => {
  const items = [{ id: 1, model: 'table', x: 0, y: 0, z: 0, angle: 30 }, { id: 2, model: 'stool', x: 3, y: 1, z: 0, angle: 10 }];
  for (const angle of [0, 25]) for (const side of ['x', 'y']) {
    const once = put(items, E.mirror(items, defOf, side, angle)), twice = put(once, E.mirror(once, defOf, side, angle));
    twice.forEach((it, i) => { near(it.x, items[i].x, 0.021); near(it.y, items[i].y, 0.021); near(it.angle, items[i].angle, 0.11); });
  }
  const m = put(items, E.mirror(items, defOf, 'x', 0)), before = items.map(box), after = m.map(box);
  near(after[0].x + before[0].x, after[1].x + before[1].x, 0.02, 'the same axis for both'); near(after[0].y, before[0].y, 0.011);
  assert.equal(m[0].angle, 330); assert.equal(put(items, E.mirror(items, defOf, 'y', 0))[0].angle, 150);
});

test('spacing: the same free space between pieces of different widths, the two ends do not move', () => {
  const items = [{ id: 1, model: 'table', x: 0, y: 0, z: 0, angle: 0 }, { id: 2, model: 'stool', x: 2.3, y: 0, z: 0, angle: 0 }, { id: 3, model: 'stool', x: 4, y: 1, z: 0, angle: 0 }];
  const r = E.spread(items, defOf, 'x', 0), now = put(items, r.changes).map(box);
  assert.deepEqual([r.changes[1].x, r.changes[3].x], [0, 4]); near(r.gap, 0.7);
  near(now[1].x - now[1].hx - (now[0].x + now[0].hx), r.gap); near(now[2].x - now[2].hx - (now[1].x + now[1].hx), r.gap);
  assert.equal(r.changes[2].y, 0); assert.equal(E.spread(items.slice(0, 2), defOf, 'x', 0), null);
});

test('rows and columns, and a copy right beside the selection, edge to edge along the home', () => {
  const one = [{ id: 1, model: 'table', x: 0, y: 0, z: 0, angle: 0 }];
  assert.deepEqual(E.array(one, defOf, { columns: 3, rows: 2, gapX: 0.5, gapY: 1, angle: 0 }).map((d) => d.map((v) => P.r2(v))), [[2.5, 0], [5, 0], [0, 2], [2.5, 2], [5, 2]]);
  assert.deepEqual([[1, 0], [-1, 0], [0, 1], [0, -1]].map((w) => E.beside(one, defOf, w, 0).map((v) => v + 0)), [[2, 0], [-2, 0], [0, 1], [0, -1]]);
  const turned = [Object.assign({}, one[0], { angle: 90 })]; assert.deepEqual(E.beside(turned, defOf, [1, 0], 0), [1, 0]);
});

test('an angle typed: to have, or to turn by', () => {
  assert.equal(E.angleTyped('37.5', 10), 37.5); assert.equal(E.angleTyped('37,5°', 10), 37.5); assert.equal(E.angleTyped('+10', 355), 5); assert.equal(E.angleTyped('-15', 5), 350);
  for (const t of ['', 'abc', '1e9x', '--3']) assert.equal(E.angleTyped(t, 0), null);
});

test('standing on a surface: the box of the piece underneath, or its real shape where there is one', () => {
  const doc = E.open(plan([[1, 0, 2, 0, 0, 0], [2, 1, 2.5, 0.75, 0, 0]])), f = doc.floors[0], ids = doc.items.map((i) => i.id);
  assert.deepEqual(E.support(doc, defOf, null, 0.2, 2.2, null, f), { top: 0.75, id: ids[0], exact: false });
  near(E.support(doc, defOf, null, 1, 2.5, null, f).top, 1.25); near(E.support(doc, defOf, null, 1, 2.5, new Set([ids[1]]), f).top, 0.75);
  assert.equal(E.support(doc, defOf, null, 4, 4, null, f), null);
  // a real shape: a seat at 0.4 over the first half, a back at 0.75 over a strip, nothing over the rest
  const quad = (x0, x1, y0, y1, z, n) => ({ v: [x0, y0, z, x1, y0, z, x1, y1, z, x0, y1, z], i: [0, 1, 2, 0, 2, 3].map((k) => k + n) });
  const a = quad(0, 1000, 0, 1000, 400, 0), b = quad(0, 1000, 800, 1000, 750, 4), mesh = { v: a.v.concat(b.v), i: a.i.concat(b.i) };
  const top = (x, y) => E.support(doc, defOf, (m) => (m === 'table' ? mesh : null), x, y, new Set([ids[1]]), f);
  assert.deepEqual([top(0.5, 2.5).top, top(0.5, 2.9).top, top(1.5, 2.5)], [0.4, 0.75, null]); assert.equal(top(0.5, 2.5).exact, true);
  doc.items[0].angle = 90; near(top(-0.5, 2.5).top, 0.4);       // turned: the shape turns with the piece
  assert.equal(top(0.5, 2.5), null);
});

test('a piece sticks to a partition when it is near and square with it', () => {
  const doc = E.open(plan([], [[0, 1, 0, 7, 0, 'a']])), f = doc.floors[0], stool = { id: 9, model: 'stool', x: 0.38, y: 4, z: 0, angle: 0 };
  assert.equal(E.snapPartitions(doc, stool, DEFS.stool, f, 0.1).x, 0.31); assert.equal(E.snapPartitions(doc, Object.assign({}, stool, { x: -0.35 }), DEFS.stool, f, 0.1).x, -0.31);
  assert.equal(E.snapPartitions(doc, Object.assign({}, stool, { x: 0.6 }), DEFS.stool, f, 0.1).snapped, 0, 'too far');
  assert.equal(E.snapPartitions(doc, Object.assign({}, stool, { angle: 20 }), DEFS.stool, f, 0.1).snapped, 0, 'not square');
  assert.equal(E.snapPartitions(doc, Object.assign({}, stool, { y: 7.6 }), DEFS.stool, f, 0.1).snapped, 0, 'past its end');
});

const W = (id, x1, y1, x2, y2, z) => ({ id, x1, y1, x2, y2, z: z || 0, style: 'a', openings: [] });
test('partitions that cross or lie on each other are found; corners and T junctions are not', () => {
  const x = E.crossings([W(1, 0, 0, 4, 0), W(2, 2, -2, 2, 2)]); assert.deepEqual(x, [{ a: 1, b: 2, kind: 'cross', x: 2, y: 0 }]);
  assert.deepEqual(E.crossings([W(1, 0, 0, 4, 0), W(2, 2, 0, 2, 3), W(3, 4, 0, 4, 3), W(4, 0, 0.1, 0, 3)]), [], 'T junction, corners');
  assert.equal(E.crossings([W(1, 0, 0, 4, 0), W(2, 3, 0.05, 6, 0.05)])[0].kind, 'overlap'); assert.deepEqual(E.crossings([W(1, 0, 0, 4, 0), W(2, 4, 0, 8, 0)]), [], 'end to end');
  assert.deepEqual(E.crossings([W(1, 0, 0, 4, 0), W(2, 2, -2, 2, 2, 3)]), [], 'another level');
});

test('the place of a partition, read and set as the free depth beside it; dimensions along the sides', () => {
  const doc = E.open(plan([], [[-1, 0, -1, 5, 0, 'a'], [-5, 5, 5, 5, 0, 'a']])), f = doc.floors[0], [a, b] = doc.walls;
  const pa = E.wallPlace(doc, f, a); assert.deepEqual([pa.across, pa.before, pa.after], ['x', 3.89, 5.89]);
  assert.deepEqual([E.wallPlace(doc, f, b).across, E.wallPlace(doc, f, b).before], ['y', 4.89]);
  const moved = E.wallTo(doc, f, a, 3); assert.deepEqual([moved.x1, moved.x2, moved.y1, moved.y2], [-1.89, -1.89, 0, 5]); assert.equal(E.wallPlace(doc, f, Object.assign({}, a, moved)).before, 3);
  assert.equal(E.wallPlace(doc, f, W(9, 0, 1, 2, 3)), null, 'at an angle');
  const d = E.dimensions(doc, f), front = d.filter((m) => m.out[1] < -0.5).map((m) => m.d), left = d.filter((m) => m.out[0] < -0.5).map((m) => m.d);
  assert.deepEqual(front, [3.89, 5.89]); assert.deepEqual(left, [4.89, 2.89]); assert.equal(d.filter((m) => m.out[1] > 0.5).length, 0, 'no partition ends there');
  near(front[0] + front[1] + P.WALL.THICK, 10);
});

test('the technical weight: the figure of P.weight, what it is made of, and what the marks would take off', () => {
  const rows = [[1, 0, 2, 0, 0, 0], [3, 1, 2.5, 0.75, 0, 0], [3, 1.4, 2.5, 0.75, 0, 0], [2, 3, 3, 0, 0, 2]], doc = E.open(plan(rows, [[-5, 5, 5, 5, 0, 'a']]));
  const w = E.weigh(doc, defOf, (m) => (m === 'bowl' ? { v: [], i: new Array(30).fill(0) } : null));
  assert.equal(w.total, P.weight(doc)); assert.equal(w.items + w.panels + w.cores + w.doors + w.shell, w.total); assert.equal(w.panels, 4); assert.equal(w.lights, 1);
  assert.deepEqual([w.triangles, w.shaped, w.models, w.second, w.after], [20, 2, 4, 0, w.total]);
  const small = E.minor(doc, defOf); assert.deepEqual(small, [doc.items[1].id, doc.items[2].id]);
  doc.items[1].second = true; assert.equal(E.weigh(doc, defOf).after, w.total - 1);
  doc.items[2].locked = true; assert.equal(E.minor(doc, defOf).length, 1); doc.items[1].flags = 2; assert.equal(E.minor(doc, defOf).length, 0);
  const many = E.open(plan(Array.from({ length: P.WEIGHT_SEEN + 5 }, () => [3, 0, 2, 0, 0, 0])));
  assert.equal(E.weigh(many, defOf).risk, 'untested'); many.items.forEach((it, i) => { it.second = i < 150; }); assert.equal(E.weigh(many, defOf).riskAfter, 'tried'); assert.equal(w.risk, 'tried');
});

test('3D: the partitions between the eye and the room, the sides seen from outside', () => {
  const walls = [W(1, -2, 2, 2, 2), W(2, -2, 6, 2, 6), W(3, 5, 2, 8, 2)];
  assert.deepEqual([...E.between([0, -4, 3], [0, 4, 0.5], walls)], [1]); assert.deepEqual([...E.between([0, -4, 30], [0, 4, 0], walls)], [], 'seen over its top');
  assert.equal(E.seenFromOutside([0, -4, 3], [0, 0], [0, -1]), true); assert.equal(E.seenFromOutside([0, 4, 3], [0, 0], [0, -1]), false);
});

test('walking: stopped by partitions and furniture, through an opening and a piece without collision; never stuck', () => {
  const doc = E.open(plan([[1, 2, 2, 0, 0, 0], [1, 2, 6, 0, 0, 1], [3, 0, 1, 0, 0, 0]], [[-5, 4, 5, 4, 0, 'a', 4.4, 1.2]])), list = E.solids(doc, defOf, 0), r = 0.3;
  assert.deepEqual(list.map((s) => (s.wall ? 'wall' : s.item)), ['wall', 'wall', doc.items[0].id], 'a bowl on the floor and a piece without collision stop nobody');
  assert.equal(E.canStep(list, -3, 3.4, -3, 3.7, r), false); assert.equal(E.canStep(list, 0, 3.4, 0, 3.9, r), true, 'the opening');
  assert.equal(E.canStep(list, 3, 1.5, 3, 1.8, r), false); assert.equal(E.canStep(list, 3, 6.5, 3, 6.4, r), true);
  assert.equal(E.canStep(list, 3, 2.2, 3, 2.1, r), true, 'out of it'); assert.equal(E.canStep(list, 3, 2.2, 3, 2.3, r), false, 'further in');
});

test('same spot: the piece the game leaves out is found, and put 13 cm aside, inside the home', () => {
  const lua = require('node:fs').readFileSync(path.join(STUDIO, '..', 'core', 'vcl_interiors.luau'), 'utf8');
  assert.equal(+/Interiors\.SAME_SPOT = ([\d.]+)/.exec(lua)[1], P.SAME_SPOT, 'the distance of the game');
  const left = (rows) => { const l = P.expand(plan(rows)).items; return P.twins(l).map((t) => [l.indexOf(t.item), l.indexOf(t.by)]); };
  const at = [2, 1, 2, 0, 0, 0];
  assert.deepEqual(left([at, [2, 1.11, 2.11, 0.11, 90, 0]]), [[1, 0]], 'the second one, whatever its angle');
  for (const other of [[2, 1.13, 2, 0, 0, 0], [2, 1, 2.13, 0, 0, 0], [2, 1, 2, 0.13, 0, 0], [3, 1, 2, 0, 0, 0]]) assert.deepEqual(left([at, other]), [], 'far enough on one axis, or another model: ' + other);
  assert.equal(left([at, [2, 1.1, 2, 0, 0, 0], [2, 1.2, 2, 0, 0, 0]]).length, 1, 'the third is near the second, which is not there');
  const fix = (rows, lock) => { const doc = P.expand(plan(rows)); for (const k of lock || []) doc.items[k].locked = true; const m = P.apart(doc, defOf); for (const i of doc.items) Object.assign(i, m[i.id]); return { doc, m, left: P.twins(doc.items).length, moved: Object.keys(m).length }; };
  let r = fix([at, at]); assert.equal(r.left, 0); assert.equal(r.moved, 1); near(Math.hypot(r.doc.items[1].x - 1, r.doc.items[1].y - 2), 0.13); assert.equal(r.doc.items[0].x, 1);
  r = fix([at, at, at, at, at, at]); assert.equal(r.left, 0, 'six on one spot'); assert.equal(r.moved, 5);
  r = fix([at, at], [1]); assert.equal(r.left, 0); assert.ok(r.m[r.doc.items[0].id] && !r.m[r.doc.items[1].id], 'the locked one stays'); assert.deepEqual(fix([at, at], [0, 1]).m, {});
  // in a corner of the home it goes inwards
  const corner = [4.8, 7.8];
  r = fix([[2, corner[0], corner[1], 0, 0, 0], [2, corner[0], corner[1], 0, 0, 0]]); assert.equal(r.left, 0); assert.ok(P.boxInside(r.doc.zones, box(r.doc.items[1]), 0.001), 'still inside');
});
test('same spot: no ready-made plan and no ready-made set has such a pair', () => {
  let n = 0;
  for (const p of P.Plans.list()) { n++; assert.deepEqual(P.twins(P.expand(P.Plans.make(p.id, '', true)).items), [], p.id); }
  for (const room of P.Sets.rooms()) for (const s of P.Sets.list(room)) { n++; assert.deepEqual(P.twins(P.Sets.make(s.index).items), [], s.name); }
  assert.ok(n > 15, n + ' looked at');
});

console.log(passed + ' passed' + (process.exitCode ? ', some FAILED' : ', 0 failed') + ' (editing tools)');
