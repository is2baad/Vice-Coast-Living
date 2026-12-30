// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The Private Lift a player places in the plan of a home: the rules, the file, the editor:  node tests/studio/private-lift.test.js
'use strict';
const assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path');
const { STUDIO, openPage, click, button, change, having, walk, textOf, noop } = require('./page.js');
const Share = require(path.join(STUDIO, 'js', 'vcl-share.js')), E = require(path.join(STUDIO, 'js', 'edit.js')), Core = require(path.join(STUDIO, 'js', 'vcl-project.js'));
let passed = 0;
function test(name, fn) { try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; } }
const L = Core.Lift, plan = (more) => Object.assign(Core.blank('free', 'T', 8, 7, 2.8), more || {});
const read = (...p) => fs.readFileSync(path.join(STUDIO, '..', ...p), 'utf8');

test('the rules answer as those of the game, case by case', () => {
  const src = read('tests', 'luau', 'tests', 'vcl_private_lift.test.luau'), table = src.slice(src.indexOf('local CASES = {'), src.indexOf('T.test('));
  const rows = [...table.matchAll(/\{ "([^"]+)", ([\d.]+), ([\d.]+), "([^"]*)", \{(.*?)\}, (nil|"\w+") \}/g)];
  assert.equal(rows.length, 20, 'every case is read');
  for (const [, at, w, d, windows, walls, answer] of rows) {
    const list = [...walls.matchAll(/\{ ([-\d., ]+) \}/g)].map((m) => { const [x1, y1, x2, y2] = m[1].split(',').map(Number); return { x1, y1, x2, y2 }; });
    assert.equal(L.problem(L.parse(at), { w: Number(w), d: Number(d) }, windows, list, []), answer === 'nil' ? null : answer.slice(1, -1), at + ' ' + windows + ' ' + walls);
  }
  for (const bad of ['', 'x1.00', 'b1', 'b1.0', 'b1.00w', 'b100.00', 'b1.00;b2.00', 3, null, undefined]) assert.equal(L.parse(bad), null);
  assert.equal(L.format(L.parse('b-0.00')), 'b0.00');
});
test('the price and the measures are those of the game, and the price is written nowhere else', () => {
  const src = read('core', 'vcl_private_lift.luau'), num = (k) => Number(new RegExp('^Own\\.' + k + ' = ([\\d.]+)', 'm').exec(src)[1]);
  assert.deepEqual([L.PRICE, L.HALF, L.CLEAR], [num('PRICE'), num('HALF'), num('CLEAR')]);
  for (const dir of ['core', 'studio/js']) for (const f of fs.readdirSync(path.join(STUDIO, '..', dir))) {
    if (/data\.js$/.test(f) || !/\.(js|luau)$/.test(f)) continue;
    const n = (read(dir, f).match(/1500000|1,500,000/g) || []).length; assert.equal(n, f === 'vcl-project.js' || f === 'vcl_private_lift.luau' ? 1 : 0, f);
  }
});
test('the file: kept by a project, a share file and an edition ; a bad one is left out ; an old plan is as it was', () => {
  const p = plan({ lift: 'b-2.00' });
  assert.equal(Core.pack(Core.expand(p)).lift, 'b-2.00'); assert.equal(E.pack(E.open(p)).lift, 'b-2.00');
  const shared = Share.wrap(p, { meta: { name: 'T', app: 'VCL Studio' }, method: 'free' }); assert.ok(shared.ok); assert.ok(JSON.stringify(shared).includes('"lift":"b-2.00"'));
  const bad = plan({ lift: { a: 1 } }); assert.ok(Core.check(bad).ok); assert.equal(Core.expand(bad).lift, null); assert.ok(!('lift' in Core.pack(Core.expand(bad))));
  assert.ok(!('lift' in Core.pack(Core.expand(plan()))));
  assert.ok(!('lift' in Core.refit(p, plan())), 'another room: it is placed again');
});

const page = openPage(), { V, S, key, byId } = page, c = byId.plan, lift = () => S.doc.lift;
const load = (more) => { V.setMode('2d'); V.load(plan(more)); S.grid = true; S.step = 0.05; S.view = { cx: 0, cy: 3.5, s: 40 }; key('v'); };
const ev = (x, y) => ({ button: 0, buttons: 1, pointerId: 1, clientX: 450 + (x - S.view.cx) * S.view.s, clientY: 300 - (y - S.view.cy) * S.view.s, preventDefault: noop });
const tap = (x, y) => { c.listeners.pointerdown(ev(x, y)); c.listeners.pointerup(ev(x, y)); };
const drag = (a, b) => { c.listeners.pointerdown(ev(...a)); c.listeners.pointermove(ev((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)); c.listeners.pointermove(ev(...b)); c.listeners.pointerup(ev(...b)); };
const kept = () => page.read('vcl-studio/current').lift;

test('the button, a click on a wall, a drag, the numbers, undo and Delete', () => {
  load(); assert.ok(textOf(byId.rooms).includes('none: by the lobby')); click(button(byId.rooms, 'Place a Private Lift')); assert.equal(S.tool, 'lift');
  assert.ok(textOf(byId.inspector).includes('$1,500,000, paid once in the game'), 'the price is told before'); tap(0, 3.5); assert.equal(lift(), null, 'not in the middle of the room');
  tap(-2, 6.95); assert.equal(lift(), 'b-2.00'); assert.equal(S.tool, 'select'); assert.equal(kept(), 'b-2.00'); assert.ok(textOf(byId.inspector).includes('Back wall')); assert.ok(textOf(byId.rooms).includes('back wall'));
  drag([-2, 6.95], [0.5, 6.95]); assert.equal(lift(), 'b0.50'); assert.equal(kept(), 'b0.50', 'a drag is kept'); drag([0.5, 6.95], [3.9, 6.95]); assert.equal(lift(), 'b2.75', 'it stops before the corner'); drag([2.75, 6.95], [4, 3]); assert.equal(lift(), 'r3.00', 'to another wall');
  key('z', { ctrlKey: true }); assert.equal(lift(), 'b2.75', 'one drag, one undo');
  tap(2.75, 6.95); const boxes = walk(byId.inspector).filter((n) => n.tagName === 'INPUT'); change(boxes[0], '1'); assert.equal(lift(), 'b-1.85'); change(walk(byId.inspector).filter((n) => n.tagName === 'INPUT')[0], '9'); assert.equal(lift(), 'b-1.85', 'refused, and it stays');
  key('Escape'); assert.equal(S.win, null); tap(-1.85, 6.95); key('Delete'); assert.equal(lift(), null); key('z', { ctrlKey: true }); assert.equal(lift(), 'b-1.85');
  click(button(byId.rooms, 'Remove the lift')); assert.equal(lift(), null); assert.equal(kept(), undefined);
});
test('what stands in the way is refused, and shown when it comes later', () => {
  load({ finish: { windows: 'b0.00wc' }, version: 2, walls: [[-4, 3, -1, 3, 2.7, 'a']] }); click(button(byId.rooms, 'Place a Private Lift')); tap(0, 7); assert.ok(['b2.25', 'b-2.25'].includes(lift()), 'beside the window: ' + lift());
  drag([Number(lift().slice(1)), 6.95], [-4, 3]); assert.ok(['l5.50', 'l5.55', 'l4.20', 'l4.25'].includes(lift()), 'off the partition: ' + lift());
  load({ lift: 'b0.00', finish: { windows: 'b0.00wc' } }); assert.ok(textOf(byId.audit).includes('refused (show)')); click(walk(having(byId.audit, 'bad').find((n) => textOf(n).includes('Private Lift'))).find((n) => n.tagName === 'A'));
  assert.ok(textOf(byId.inspector).includes('a window is in the way'));
  load({ lift: 'b0.00' }); assert.ok(!textOf(byId.audit).includes('refused')); const sofa = 'test_sofa_01a';
  S.doc.items.push({ id: 9001, model: sofa, x: 0, y: 6.3, z: S.doc.floors[0].z, angle: 0, flags: 0 }); key('v'); V.setMode('2d'); assert.equal(L.problem(L.parse('b0.00'), { w: 8, d: 7 }, '', [], L.boxes(S.doc, () => ({ min: [-0.9, -0.45, 0], max: [0.9, 0.45, 0.8] }), 0)), 'furniture');
  assert.equal(L.problem(L.parse('b0.00'), { w: 8, d: 7 }, '', [], L.boxes(S.doc, () => ({ min: [-0.9, -0.45, 0], max: [0.9, 0.45, 0.02] }), 0)), null, 'a rug');
});
test('the furniture to move is named, and Escape gives the tool back', () => {
  load(); click(button(byId.rooms, 'Place a Private Lift')); assert.equal(S.tool, 'lift'); key('Escape'); assert.equal(S.tool, 'select');
  const at = { wall: 'b', at: 0 }, room = { w: 8, d: 7 }, box = (id, y, high) => ({ id, points: [[-0.9, y - 0.4], [0.9, y - 0.4], [0.9, y + 0.4], [-0.9, y + 0.4]], low: 0, high });
  assert.deepEqual(L.inWay(at, room, [box(1, 6.3, 0.8), box(2, 3, 0.8), box(3, 6.3, 0.02)]).map((q) => q.id), [1], 'neither what stands further nor a rug');
  assert.equal(L.problem(at, room, '', [], [box(1, 6.3, 0.8)]), 'furniture');
});
test('a home of several rooms has no place for one, and says so', () => {
  const p = plan(); p.zones = [p.zones[0], Object.assign({}, p.zones[0], { x: 20 })]; p.zones[0] = Object.assign({}, p.zones[0], { angle: 30 });
  load(p); assert.equal(Core.roomOf(S.doc), null); assert.equal(button(byId.rooms, 'Place a Private Lift'), undefined);
  p.lift = 'b0.00'; load(p); assert.ok(textOf(byId.audit).includes('not possible here (show)')); click(button(byId.rooms, 'Remove the lift')); assert.equal(lift(), null);
});

console.log(passed + ' private lift tests passed');
