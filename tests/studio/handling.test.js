// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// Handling the pieces inside the editor, without a browser:  node tests/studio/handling.test.js
'use strict';
const assert = require('node:assert/strict');
const { openPage, click, button, change, having, walk, textOf } = require('./page.js');
let passed = 0;
function test(name, fn) { try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; } }
const near = (a, b, tol, what) => assert.ok(Math.abs(a - b) <= (tol || 0.0101), (what || '') + ' ' + a + ' is not ' + b);
const page = openPage(), { V, S, P, key, byId, view } = page, C = page.sandbox.VCLCatalogue;
const all = V.catalog.entries, model = (fn) => all.find(fn).models[0], by = (e) => [0, 1, 2].map((k) => e.max[k] - e.min[k]);
const sofa = 'prop_am_sofa_07a_3s', box = (it) => P.footprint(V.catalog.def(it.model), it);
const table = model((e) => e.sub === 'tables' && by(e)[0] > 1.2 && by(e)[1] > 0.7 && by(e)[2] > 0.5 && by(e)[2] < 1), small = model((e) => e.cat === 'deco' && C.mountOf(e) === 'floor' && Math.max(...by(e)) < 0.35 && Math.max(...by(e)) > 0.1);
function fresh(places) { V.setMode('2d'); V.load(P.blank('free', 'Test', 12, 8, 2.8)); S.magnet = false; S.grid = false; S.step = 0.05; for (const p of places || []) V.place(p[0], p[1], p[2]); S.sel.clear(); return S.doc.items.slice(); }
const pick = (...ids) => { S.sel = new Set(ids); }, ctrl = { ctrlKey: true }, items = () => S.doc.items;

test('Ctrl+arrow: a copy right beside, edge to edge; Ctrl+Shift+D repeats the step', () => {
  const [a] = fresh([[sofa, -3, 4]]); pick(a.id); key('ArrowRight', ctrl); assert.equal(items().length, 2);
  const b = items()[1]; near(b.x - a.x, box(a).hx * 2); near(b.y, a.y); assert.deepEqual([...S.sel], [b.id]);
  key('d', { ctrlKey: true, shiftKey: true }); near(items()[2].x - b.x, b.x - a.x); key('z', ctrl); assert.equal(items().length, 2);
  key('ArrowRight'); assert.equal(items().length, 2, 'an arrow alone moves');
});

test('rows and columns, with the space asked for, in one step of undo', () => {
  const [a] = fresh([[table, -4, 1]]); pick(a.id); V.askArray(); const f = walk(byId['dialog-body']).filter((e) => e.tagName === 'INPUT'); assert.equal(f.length, 4);
  f[0].value = '3'; f[1].value = '2'; f[2].value = '0,5'; f[3].value = '1'; click(button(byId['dialog-buttons'], 'Make the copies'));
  assert.equal(items().length, 6); const xs = [...new Set(items().map((i) => P.r2(i.x)))].sort((p, q) => p - q); assert.equal(xs.length, 3); near(xs[1] - xs[0], box(a).hx * 2 + 0.5); key('z', ctrl); assert.equal(items().length, 1);
});

test('the same gap between neighbours, whatever their sizes', () => {
  const [a, b, c] = fresh([[sofa, -4, 4], [small, 0.2, 4], [table, 4, 4]]); pick(a.id, b.id, c.id); key('Shift'); S.wsel = null; V.showAll(); click(button(byId.inspector, 'Same gaps ↔'));
  const e = items().map(box).map((q) => [q.x - q.hx, q.x + q.hx]).sort((p, q) => p[0] - q[0]); near(e[1][0] - e[0][1], e[2][0] - e[1][1], 0.021);
});

test('mirror: left and right are exchanged, twice gives the start', () => {
  const [a, b] = fresh([[sofa, -2, 4], [small, 1, 5]]); S.doc.items[1].angle = 30; pick(a.id, b.id); const was = items().map(box).map((q) => [q.x, q.y]); key('x');
  const now = items().map(box), order = now[0].x > now[1].x; assert.ok(order, 'exchanged'); near(now[0].y, was[0][1], 0.03);
  key('x'); items().map(box).forEach((q, i) => { near(q.x, was[i][0], 0.03); near(q.y, was[i][1], 0.03); });
});

test('copy into another project: pieces, angles, groups and height over the floor', () => {
  const [a, b] = fresh([[sofa, -3, 2], [small, -1, 2]]); items()[0].angle = 45; items()[1].z += 0.6; const up = items()[1].z, d = [b.x - a.x, b.y - a.y];
  pick(a.id, b.id); key('g', ctrl); key('c', ctrl); V.load(P.blank('free', 'Other', 12, 8, 2.8)); assert.equal(items().length, 0); key('v', ctrl);
  assert.equal(items().length, 2); assert.equal(items()[0].angle, 45); near(items()[1].x - items()[0].x, d[0]); near(items()[1].y - items()[0].y, d[1]); near(items()[1].z, up); assert.equal(S.groups.length, 1);
  // and into another page of the Studio
  const other = openPage({ storage: page.storage }); other.V.load(other.P.blank('free', 'Third', 12, 8, 2.8)); other.key('v', ctrl); assert.equal(other.S.doc.items.length, 2);
});

test('put down on a table: its top, only for a small piece and only with Snap; a lamp of the ceiling hangs, a picture goes to the wall', () => {
  const [t] = fresh([[table, 0, 4]]); S.magnet = true; const top = box(t).zmax; V.place(small, box(t).x, box(t).y); near(box(items()[1]).zmin, top); V.place(sofa, box(t).x, box(t).y); near(box(items()[2]).zmin, 0);
  S.magnet = false; V.place(small, box(t).x, box(t).y); near(box(items()[3]).zmin, 0);
  const lamp = model((e) => C.mountOf(e) === 'ceiling' && by(e)[2] < 1.2 && by(e)[2] > 0.3 && Math.abs(e.max[2]) < 0.02), frame = model((e) => e.sub === 'paintings' && C.mountOf(e) === 'wall' && by(e)[1] < 0.1 && by(e)[2] < 1.2 && by(e)[2] > 0.3);
  fresh([]); S.magnet = true; V.place(lamp, 0, 4); near(box(items()[0]).zmax, 2.8, 0.05); V.place(frame, 0, 7.5); const f = box(items()[1]); near((f.zmin + f.zmax) / 2, 1.5, 0.02); near(f.y + Math.min(f.hx, f.hy), 8, 0.03, 'against the wall');
});

test('a real shape is used for "On top" when it is loaded: the seat, not the top of the back', () => {
  const [a, b] = fresh([[sofa, 0, 4], [small, 0, 1]]); const e = V.catalog.def(sofa), lo = e.min.map((v) => v * 1000), hi = e.max.map((v) => v * 1000), seat = 420;
  page.sandbox.VCLMeshes.ready = (m) => (m === sofa ? { v: [lo[0], lo[1], seat, hi[0], lo[1], seat, hi[0], hi[1], seat, lo[0], hi[1], seat], i: [0, 1, 2, 0, 2, 3] } : null);
  const q = box(a), r = box(b); items()[1].x += q.x - r.x; items()[1].y += q.y - r.y; pick(b.id); V.gizmo.place.top(); near(box(items()[1]).zmin, a.z + 0.42, 0.011); page.sandbox.VCLMeshes.ready = () => null;
});

test('against a partition: dragged near it, a piece touches it', () => {
  const p = P.blank('free', 'T', 12, 8, 2.8); p.version = 2; p.walls = [[0, 0, 0, 8, 0, 'a']]; V.load(p); S.magnet = true; S.grid = false; const half = box({ model: sofa, x: 0, y: 0, z: 0, angle: 0, flags: 0 }).hx;
  V.place(sofa, half + 0.05 + 0.1, 4); const f = box(items()[0]), thick = P.wallBuilt(S.doc.walls[0], P.roomOf(S.doc)).thick; near(f.x - f.hx, thick / 2, 0.02);
});

test('an angle typed with the keyboard: exact, or added; a wrong one changes nothing', () => {
  const [a] = fresh([[sofa, 0, 4]]); pick(a.id); const at = () => items()[0].angle, b = box(items()[0]); key('a'); assert.equal(byId['angle-box'].hidden, false);
  byId['angle-input'].value = '37,5'; byId['angle-input'].listeners.keydown({ key: 'Enter', stopPropagation() {}, preventDefault() {} }); near(at(), 37.5, 0.01); assert.equal(byId['angle-box'].hidden, true);
  V.typeAngle('+10'); near(at(), 47.5, 0.01); V.typeAngle('-20'); near(at(), 27.5, 0.01); assert.equal(V.typeAngle('abc'), false); near(at(), 27.5, 0.01); const c = box(items()[0]); near(c.x, b.x, 0.02); near(c.y, b.y, 0.02);
});

test('a locked piece: chosen but not moved, turned or deleted, on the plan and in 3D; kept in the project', () => {
  const [a, b] = fresh([[sofa, -2, 4], [sofa, 2, 4]]); pick(a.id); key('k'); assert.equal(items()[0].locked, true); const was = JSON.stringify([a.x, a.y, a.angle]), now = () => JSON.stringify([items()[0].x, items()[0].y, items()[0].angle]);
  key('ArrowRight'); key('r'); key('x'); key('End'); assert.equal(now(), was); key('Delete'); assert.equal(items().length, 2); const bx = items()[1].x;
  V.setMode('air'); assert.equal(view.api.gizmo(), null, 'no manipulator'); V.setMode('2d'); pick(a.id, b.id); key('ArrowRight'); assert.equal(now(), was); assert.ok(items()[1].x > 2.001 - 1 && items()[1].x !== bx, 'the other one moves'); key('Delete'); assert.equal(items().length, 1); assert.equal(items()[0].id, a.id);
  assert.deepEqual(page.read('vcl-studio/current').marks, { locked: [1] }); const again = openPage({ storage: page.storage }); assert.equal(again.S.doc.items[0].locked, true); pick(a.id); key('k'); assert.ok(!page.read('vcl-studio/current').marks); key('Delete'); assert.equal(items().length, 0);
});

test('hidden for now: not in the 3D view, not chosen by Ctrl+A, still in the project; Shift+H shows all', () => {
  const [a, b] = fresh([[sofa, -2, 4], [sofa, 2, 4]]); V.setMode('air'); V.setMode('2d'); pick(a.id); key('h'); assert.equal(view.api.isHidden(a.id), true); assert.equal(byId['hidden-note'].hidden, false); assert.ok(textOf(byId['hidden-note']).includes('1 piece hidden'));
  key('a', ctrl); assert.deepEqual([...S.sel], [b.id]); assert.equal(items().length, 2); V.saveLocal && assert.ok(!('hidden' in page.read('vcl-studio/current'))); key('h', { shiftKey: true }); assert.equal(view.api.isHidden(a.id), false); assert.equal(byId['hidden-note'].hidden, true);
  pick(a.id); V.hideOthers(); assert.equal(view.api.isHidden(b.id), true); assert.equal(view.api.isHidden(a.id), false); V.load(P.blank('free', 'New', 12, 8, 2.8)); assert.equal(S.hidden.size, 0);
});

test('the walk: a piece chosen there is worked on with the other shortcuts, the walking keys only walk; Esc lets go, then leaves', () => {
  const [a] = fresh([[sofa, 0, 4]]); V.setMode('walk'); view.api.clicked({ item: a.id, wall: null, add: false, one: false }); assert.deepEqual([...S.sel], [a.id]); const x = items()[0].x; key('ArrowRight', { code: 'ArrowRight' }); key('a', { code: 'KeyA' }); assert.equal(items()[0].x, x); assert.equal(byId['angle-box'].hidden, true);
  key('k', { code: 'KeyK' }); assert.equal(items()[0].locked, true); key('Escape'); assert.equal(S.sel.size, 0); assert.equal(S.mode, 'walk'); key('Escape'); assert.equal(S.mode, '2d');
});

test('the 3D options reach the view and are remembered; an old browser copy without them opens', () => {
  V.setMode('air'); byId['vo-none'].onclick(); byId['vo-cut'].onchange({ target: { checked: true } }); byId['vo-height'].oninput({ target: { value: '0.8' } }); byId['vo-ortho'].onchange({ target: { checked: true } }); const last = view.calls.filter((c) => c[0] === 'options').pop()[1]; assert.deepEqual([last.walls, last.cut, last.ortho], ['none', 0.8, true]);
  assert.equal(page.read('vcl-studio/view3d').cut, 0.8); byId['vo-cut'].onchange({ target: { checked: false } }); assert.equal(V.view.cut, 0); const [a] = fresh([[table, 0, 4]]), q = box(a); V.setMode('air'); pick(a.id); key('f', { shiftKey: true }); const f = view.calls.filter((c) => c[0] === 'fit').pop(); assert.ok(f[1] && Math.abs(f[2] - Math.hypot(q.hx, q.hy, (q.zmax - q.zmin) / 2)) < 0.02, 'framed by its size: ' + JSON.stringify(f));
});

test('a door in an opening, written by a later version, survives editing and moving the openings of its partition', () => {
  const door = { model: 'x', hinge: 'left', swing: 'in', open: 0 }, p = P.blank('free', 'T', 12, 8, 2.8); p.version = 2; p.walls = [[0, 0, 0, 8, 0, 'a', 3, 1]]; V.load(p); V.setMode('2d'); S.doc.walls[0].openings[0].door = door;
  S.sel.clear(); S.wsel = S.doc.walls[0].id; V.showAll(); const box2 = byId.inspector, inputs = walk(box2).filter((e) => e.tagName === 'INPUT'), wide = inputs.find((e) => Math.abs(Number(e.value) - 1) < 1e-9 && /Width|opening/i.test((e.attrs.title || '') + (e.attrs['aria-label'] || '') + textOf(box2)));
  const at = inputs.filter((e) => Number(e.value) === 3); assert.ok(at.length, 'the place of the opening can be typed'); change(at[at.length - 1], '2.5'); assert.equal(S.doc.walls[0].openings[0].at, 2.5); assert.ok(wide);
  assert.equal(JSON.stringify(S.doc.walls[0].openings[0].door), JSON.stringify(door)); key('z', ctrl); assert.equal(S.doc.walls[0].openings[0].at, 3); assert.equal(JSON.stringify(S.doc.walls[0].openings[0].door), JSON.stringify(door));
});
test('same spot: the check names the piece the game would leave out and moves it aside; what is placed never lands on its twin', () => {
  const { V, byId, P } = openPage(), s = V.state;
  V.load(P.Plans.make('one_bed', '', true)); assert.equal(byId['audit-twins'], undefined, 'nothing to say about a good home');
  const p = P.Plans.make('one_bed', '', true); p.items.push(p.items[0].slice()); V.load(p);
  const line = () => having(byId.audit, 'audit-line').find((e) => e.attrs.id === 'audit-twins' || e.id === 'audit-twins'), name = V.catalog.def(s.doc.items[0].model).name;
  assert.ok(line() && textOf(line()).includes(name), 'named'); assert.equal(s.doc.items.length, p.items.length, 'and still in the project');
  const last = s.doc.items[s.doc.items.length - 1], was = [last.x, last.y]; click(walk(line()).find((e) => e.tag === 'a' || e.tagName === 'A' || /cm aside/.test(e.textContent) && e.onclick));
  assert.equal(line(), undefined); assert.ok(Math.abs(Math.hypot(last.x - was[0], last.y - was[1]) - 0.13) < 0.006); V.undo(); assert.ok(line(), 'one undo');
  // a set put twice at the same place: the second goes aside as a whole
  V.load(P.blank('free', 'T', 12, 9, 2.8)); const set = P.Sets.make(0); V.placeComposition(set, 0, 4); const n = s.doc.items.length; V.placeComposition(set, 0, 4);
  assert.equal(s.doc.items.length, 2 * n); assert.equal(P.twins(s.doc.items).length, 0);
  const d = s.doc.items.slice(n).map((i, k) => P.r2(i.x - s.doc.items[k].x) + ' ' + P.r2(i.y - s.doc.items[k].y)); assert.equal(new Set(d).size, 1, 'its pieces keep their places: ' + d[0]);
  // a set that has such a pair itself
  V.load(P.blank('free', 'T', 12, 9, 2.8)); V.placeComposition(Object.assign({}, set, { items: [set.items[0], set.items[0]] }), 0, 4); assert.equal(s.doc.items.length, 2); assert.equal(P.twins(s.doc.items).length, 0);
});

console.log(passed + ' passed, ' + (process.exitCode ? 'some' : 0) + ' failed (handling)');
