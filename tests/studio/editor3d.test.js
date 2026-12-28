// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The 3D manipulator inside the editor, without a browser:  node tests/studio/editor3d.test.js
// The view is a stand-in: the tests hand the editor the rays and clicks js/view3d.js would give it.
'use strict';
const assert = require('node:assert/strict');
const { openPage, click, button, change, having } = require('./page.js');

let passed = 0;
function test(name, fn) {
  try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; }
}
const page = openPage(), { V, S, P, key, byId, view } = page;
const near = (a, b, tol, what) => assert.ok(Math.abs(a - b) <= (tol || 0.0051), (what || '') + ' ' + a + ' is not ' + b);
const EYE = [9, -9, 9];
const look = (at) => { const d = [0, 1, 2].map((k) => at[k] - EYE[k]), l = Math.hypot(...d); return { o: EYE, d: d.map((v) => v / l) }; };
const plus = (o, x, y, z) => [o[0] + (x || 0), o[1] + (y || 0), o[2] + (z || 0)];
const item = (id) => S.doc.items.find((i) => i.id === id);
const sofa = 'prop_am_sofa_07a_3s';
// a fresh 12 x 8 m plan with three sofas, seen in 3D, nothing selected
function fresh() {
  V.setMode('2d'); V.load(P.blank('free', 'Test', 12, 8, 2.8)); S.magnet = false; S.grid = true; S.step = 0.05; S.turn = 15;
  for (const x of [-3.5, 0, 3.5]) V.place(sofa, x, 4);
  S.sel.clear(); V.setMode('air');
  assert.equal(S.mode, 'air');
  return S.doc.items.map((i) => i.id);
}
const pull = (handle, from, to, e) => { const o = view.api.gizmo().origin; assert.equal(view.api.grab(handle, look(plus(o, ...from))), true); view.api.pull(look(plus(o, ...to)), e || {}); };
const choose = (id, extra) => view.api.clicked(Object.assign({ item: id, wall: null, add: false, one: false }, extra || {}));

test('a click chooses a piece, Shift adds and takes out, nothing under the pointer clears; the plan has the same selection', () => {
  const [a, b] = fresh();
  assert.equal(view.api.gizmo(), null, 'nothing chosen: no manipulator');
  choose(a); assert.deepEqual([...S.sel], [a]); assert.ok(view.api.isSelected(a) && view.api.gizmo());
  choose(b, { add: true }); assert.deepEqual([...S.sel].sort(), [a, b].sort());
  choose(a, { add: true }); assert.deepEqual([...S.sel], [b]);
  choose(null); assert.equal(S.sel.size, 0);
  // chosen on the plan, shown by the 3D view
  V.setMode('2d'); S.sel = new Set([b]); V.setMode('air');
  assert.ok(view.api.isSelected(b)); assert.equal(byId['gizmo-panel'].hidden, false);
  // a group comes whole, Ctrl takes one of it
  S.sel = new Set([a, b]); key('g', { ctrlKey: true }); choose(a); assert.equal(S.sel.size, 2);
  choose(a, { one: true }); assert.deepEqual([...S.sel], [a]);
});

test('an arrow moves the document itself, on the step; the whole drag is one undo, and redo gives it back', () => {
  const [a] = fresh(); choose(a);
  const x0 = item(a).x, y0 = item(a).y, o = view.api.gizmo().origin;
  assert.equal(view.api.grab('x', look(plus(o, 0.5))), true);
  for (const d of [0.7, 0.9, 1.13]) view.api.pull(look(plus(o, 0.5 + d)), {});
  near(item(a).x, Math.round((x0 + 1.13) / 0.05) * 0.05); assert.equal(item(a).y, y0);
  near(view.api.gizmo().origin[0], o[0] + (item(a).x - x0), 1e-6, 'the manipulator follows');
  assert.equal(Number(byId['gizmo-panel'].hidden), 0);
  view.api.release(false);
  const x1 = item(a).x;
  assert.equal(page.read('vcl-studio/current').items[0][1], x1, 'the plan, the copy and the export read the same data');
  key('z', { ctrlKey: true }); assert.equal(item(a).x, x0);
  key('y', { ctrlKey: true }); assert.equal(item(a).x, x1);
});

test('a drag that is given up, or that moves nothing, leaves no step of undo', () => {
  const [a] = fresh(); choose(a);
  const before = JSON.stringify(P.pack(S.doc));
  pull('y', [0, 0.5], [0, 1.9]); assert.notEqual(JSON.stringify(P.pack(S.doc)), before);
  view.dragging = true; key('Escape');
  assert.equal(JSON.stringify(P.pack(S.doc)), before); assert.equal(S.mode, 'air'); assert.deepEqual([...S.sel], [a], 'Escape only gave up the drag');
  pull('y', [0, 0.5], [0, 0.5]); view.api.release(false);
  key('z', { ctrlKey: true });
  assert.equal(S.doc.items.length, 2, 'the last step of undo is still the placing of the third sofa');
});

test('several pieces move and turn as one: same places to each other, one undo', () => {
  const [a, b, c] = fresh(); choose(a); choose(b, { add: true });
  const d0 = item(b).x - item(a).x, before = JSON.stringify(P.pack(S.doc));
  pull('xy', [0.4, 0.4], [0.9, 1.1]); view.api.release(false);
  near(item(b).x - item(a).x, d0, 1e-9); assert.equal(item(b).y, item(a).y);
  const o = view.api.gizmo().origin;
  assert.ok(view.api.grab('ring', look(plus(o, 1))));
  for (let t = 10; t <= 90; t += 10) view.api.pull(look(plus(o, Math.cos(P.rad(t)), Math.sin(P.rad(t)))), {});
  view.api.release(false);
  near(Math.hypot(item(b).x - item(a).x, item(b).y - item(a).y), d0, 0.015); near(item(a).x, item(b).x, 0.02);
  assert.equal(item(a).angle, P.angle360(90)); assert.equal(item(c).angle, 0);
  key('z', { ctrlKey: true }); key('z', { ctrlKey: true });
  assert.equal(JSON.stringify(P.pack(S.doc)), before);
});

test('Alt is free, Shift turns by one degree, and "Item axes" goes along the side of a turned piece', () => {
  const [a] = fresh(); choose(a);
  const x0 = item(a).x;
  for (const d of [0.333, 0.012]) { const x = item(a).x; pull('x', [0.5], [0.5 + d], { altKey: true }); view.api.release(false); near(item(a).x, x + d, 0.0051, 'to the centimetre'); }
  assert.ok(item(a).x > x0);
  const o = view.api.gizmo().origin, at = (t) => look(plus(o, Math.cos(P.rad(t)), Math.sin(P.rad(t))));
  view.api.grab('ring', at(0)); view.api.pull(at(37.2), { shiftKey: true }); view.api.release(false);
  assert.equal(item(a).angle, 37);
  key('l'); assert.equal(S.axes, 'item'); assert.equal(view.api.gizmo().angle, 37);
  assert.equal(page.read('vcl-studio/gizmo').axes, 'item');
  const p0 = [item(a).x, item(a).y], c = Math.cos(P.rad(37)), s = Math.sin(P.rad(37));
  pull('x', [c * 0.5, s * 0.5], [c * 1.5, s * 1.5]); view.api.release(false);
  near(Math.atan2(item(a).y - p0[1], item(a).x - p0[0]) * 180 / Math.PI, 37, 0.6);
  key('l');
});

test('"Snap" sticks to the wall of the home, also along one arrow', () => {
  const [a] = fresh(); choose(a); S.magnet = true;
  const box = () => P.footprint(V.catalog.def(sofa), item(a)), gap = 8 - (box().y + box().hy);
  pull('y', [0, 0.5], [0, 0.5 + gap - 0.06]); view.api.release(false);
  near(box().y + box().hy, 8, 0.006); S.magnet = false;
});

test('typed figures, the placing buttons and their keys, duplicate and delete work from the bar', () => {
  const [a, b] = fresh(); choose(a);
  const panel = byId['gizmo-panel'], field = (k) => panel.children[1].children.find((n) => String(n.className).includes(k)).children[1];
  change(field('height'), '0.5'); near(item(a).z + V.catalog.def(sofa).min[2], 0.5);
  change(field('angle'), '30'); assert.equal(item(a).angle, 30);
  key('End'); near(item(a).z + V.catalog.def(sofa).min[2], 0);
  const steps = () => { let n = 0; while (S.history.canUndo()) { key('z', { ctrlKey: true }); n++; } for (let i = 0; i < n; i++) key('y', { ctrlKey: true }); return n; };
  const n0 = steps(); choose(a); key('End'); assert.equal(steps(), n0, 'already on the floor: nothing to undo');
  choose(a); click(button(panel, 'Against wall'));
  const bx = P.footprint(V.catalog.def(sofa), item(a)), pts = P.corners(bx);
  assert.ok(Math.min(...pts.map((p) => p[0])) + 6 < 0.006 || 8 - Math.max(...pts.map((p) => p[1])) < 0.006, 'touches a wall');
  assert.equal(item(a).angle % 90, 0, 'squared with it');
  choose(b); click(button(panel, 'Duplicate')); assert.equal(S.doc.items.length, 4);
  click(button(panel, 'Delete')); assert.equal(S.doc.items.length, 3);
  assert.equal(panel.hidden, true, 'nothing chosen: no bar');
});

test('Page Up raises by a step, "On top" (T) puts a piece on the one underneath', () => {
  const [a] = fresh(), table = V.catalog.categories.find((c) => c.id === 'living').subs.find((s) => s.id === 'coffee_tables').entries.find((e) => e.max[0] - e.min[0] > 0.8 && e.max[2] > 0.3);
  V.place(table.models[0], 0, 1.5); const t = S.doc.items[S.doc.items.length - 1], tb = P.footprint(table, t);
  const lamp = V.catalog.categories.find((c) => c.id === 'lighting').subs.find((s) => s.id === 'table_lamps').entries[0];
  V.place(lamp.models[0], tb.x, tb.y); const l = S.doc.items[S.doc.items.length - 1];
  choose(l.id); key('t');
  near(item(l.id).z + lamp.min[2], tb.zmax, 0.011);
  const z = item(l.id).z; key('PageUp'); near(item(l.id).z, z + 0.05); key('PageDown', { shiftKey: true }); near(item(l.id).z, z - 0.45);
  void a;
});

test('Escape clears the selection first, then goes back to the plan; leaving the 3D view hides its bars', () => {
  const [a] = fresh(); choose(a);
  assert.equal(byId['gizmo-bar'].hidden, false);
  key('Escape'); assert.equal(S.mode, 'air'); assert.equal(S.sel.size, 0);
  key('Escape'); assert.equal(S.mode, '2d'); assert.equal(byId['gizmo-bar'].hidden, true); assert.equal(byId['gizmo-panel'].hidden, true);
  assert.equal(view.api.gizmo(), null);
});

test('a partition is chosen by a click, and shows no manipulator', () => {
  fresh(); V.setMode('2d'); V.load(P.Plans.make('two_bed', '', true)); V.setMode('air');
  const w = S.doc.walls[0]; view.api.clicked({ item: null, wall: w.id, add: false, one: false });
  assert.equal(S.wsel, w.id); assert.ok(view.api.isWallSelected(w.id)); assert.equal(view.api.gizmo(), null);
});

test('?demo= opens a furnished plan for a still picture and touches nothing kept in the browser; only on a local page', () => {
  const storage = new Map(page.storage), copy = JSON.stringify([...storage]);
  const local = openPage({ storage, location: { protocol: 'http:', hostname: '127.0.0.1', search: '?demo=two_bed&view=3d&select=2-3' } });
  assert.equal(local.S.doc.property.name, 'Two-bedroom apartment'); assert.equal(local.S.mode, 'air'); assert.equal(local.S.sel.size, 2);
  local.V.saveLocal('X'); local.key('Delete');
  assert.equal(JSON.stringify([...storage]), copy, 'the storage is as it was');
  const lib = openPage({ storage, location: { protocol: 'http:', hostname: 'localhost', search: '?demo=loft&panel=library' } });
  assert.equal(having(lib.byId['dialog-body'], 'pcard').length, P.Plans.list().length); assert.equal(JSON.stringify([...storage]), copy);
  const far = openPage({ storage: new Map(), location: { protocol: 'https:', hostname: 'example.org', search: '?demo=two_bed' } });
  assert.notEqual(far.S.doc.property.name, 'Two-bedroom apartment');
});

console.log(passed + ' passed' + (process.exitCode ? ', some FAILED' : ', 0 failed') + ' (3D view in the editor)');
