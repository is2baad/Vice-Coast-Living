// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// Windows in the outer walls and inner doors: the rules, the file, the editor:  node tests/studio/windows.test.js
'use strict';
const assert = require('node:assert/strict'), path = require('node:path');
const { STUDIO, openPage, click, button, change, having, walk, textOf, noop } = require('./page.js');
const Share = require(path.join(STUDIO, 'js', 'vcl-share.js')), E = require(path.join(STUDIO, 'js', 'edit.js')), Core = require(path.join(STUDIO, 'js', 'vcl-project.js'));
let passed = 0;
function test(name, fn) { try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; } }
const W = Core.Windows, D = Core.Doors, plan = (more) => Object.assign(Core.blank('free', 'T', 12, 8, 2.8), more || {});
const one = (t) => W.parse(t).list[0], why = (t, room) => { const l = W.parse(t).list; assert.equal(l.length, t.split(';').length, 'readable: ' + t); return W.problem(l[l.length - 1], l.slice(0, -1), room || { w: 12, d: 8 }); };

test('windows: the text of the project, read and written alike; what cannot be read is left out', () => {
  const t = 'b-2.00wc;b2.60bn;l3.50g2n'; assert.equal(W.format(W.parse(t).list), t); assert.deepEqual(W.parse(t).list[0], { wall: 'b', at: -2, kind: 'w', dress: 'c' });
  for (const bad of ['x1.00wn', 'b1.0wn', 'b1.00zn', 'b1.00w', 'b1.00g5n', 'b1.00wq', 'b1.00bc', 'b1.00g2c', 'b123.00wn', ' b1.00wn']) assert.deepEqual([W.parse(bad).list.length, W.parse(bad).dropped.length], [0, 1], bad);
  assert.equal(W.parse('b1.00g1c').list.length, 1); assert.deepEqual(W.parse(undefined), { list: [], dropped: [] }); assert.equal(W.parse({}).dropped.length, 1); assert.equal(W.parse(new Array(9).fill('b1.00wn').join(';')).dropped.length, 1); assert.equal(W.format([one('b-0.00wn')]), 'b0.00wn');
});
test('windows: the ends of the wall, the entrance door, the space between two', () => {
  assert.equal(why('b5.70wn'), 'end'); assert.equal(why('b4.90wn'), null); assert.equal(why('b4.91wn'), 'end'); assert.equal(why('b4.50g1n'), null); assert.equal(why('b4.51g1n'), 'end'); assert.equal(why('l4.00g2n'), null); assert.equal(why('l4.00g3n'), 'end');
  assert.equal(why('f0.00wn'), 'door'); assert.equal(why('f2.00wn'), null); assert.equal(why('f1.98wn'), 'door'); assert.equal(why('f-2.00wn'), null); assert.equal(why('b0.00wn'), null);
  assert.equal(why('b0.00wn;b3.49wn'), null); assert.equal(why('b0.00wn;b3.48wn'), 'near'); assert.equal(why('b-3.00bn;b2.28bn'), null); assert.equal(why('b-3.00bn;b2.27bn'), 'near'); assert.equal(why('b-3.00bn;b1.71wn'), null); assert.equal(why('b-3.00bn;b1.70wn'), 'near'); assert.equal(why('b0.00wn;l4.00wn'), null); assert.equal(why('b-3.00g1n;b0.00g1n'), null, 'glass touches glass'); assert.equal(why('b-3.00g1n;b0.50g1n'), 'near'); assert.equal(why('b-3.00g1n;b-0.50g1n'), 'near', 'one over the other'); assert.equal(why('b0.00wn;b0.00wn'), 'near');
  const a = W.audit(W.parse('b0.00wn;b1.00wn;b3.50wn').list, { w: 12, d: 8 }); assert.deepEqual([a.good.length, a.bad.map((b) => b.why)], [2, ['near']]);
  assert.equal(W.nearest(one('b5.90wn'), [], { w: 12, d: 8 }), 4.9); assert.equal(W.nearest(one('f0.20wn'), [], { w: 12, d: 8 }), 2); assert.equal(W.nearest(one('b0.20g1n'), [one('b-3.00g1n')], { w: 12, d: 8 }), 0, 'drawn to the glass'); assert.equal(W.nearest(one('l1.00g3n'), [], { w: 12, d: 8 }), null);
});
test('windows: the same kinds, sizes, dressings and distances as the game file', () => {
  const file = path.join(STUDIO, '..', 'core', 'vcl_windows.luau'), src = require('node:fs').readFileSync(file, 'utf8'), num = (k) => Number(new RegExp('^W\\.' + k + ' = ([\\d.]+)', 'm').exec(src)[1]);
  const rows = [...src.matchAll(/^    (\w+) = \{ name = "[^"]*", width = ([\d.]+), sill = ([\d.]+),(?: head = ([\d.]+),)? dress = "(\w+)"/gm)]; assert.deepEqual(rows.map((r) => r[1]), Object.keys(W.KINDS)); for (const r of rows) { const k = W.KINDS[r[1]]; assert.equal(k.width, +r[2]); assert.equal(k.sill, +r[3]); assert.ok(r[4] ? Math.abs(k.head - r[4]) < 0.01 : k.head === null); assert.equal([...k.dress].sort().join(''), [...r[5]].sort().join('')); }
  assert.equal(W.MAX, num('MAX')); const room = { w: 60, d: 60 }, at = (kind, x) => ({ wall: 'b', at: x, kind, dress: 'n' }), clear = (a, b, gap) => W.problem(at(b, W.KINDS[a].width / 2 + W.KINDS[b].width / 2 + gap), [at(a, 0)], room);
  for (const [a, b, need] of [['w', 'w', num('BESIDE')], ['w', 'b', num('BESIDE')], ['g1', 'w', num('BESIDE')], ['b', 'b', num('BETWEEN')], ['b', 'g2', num('BETWEEN')], ['g1', 'g1', num('BETWEEN')]]) assert.deepEqual([clear(a, b, need), clear(a, b, need - 0.01)], [null, 'near'], a + ' ' + b); assert.equal(clear('g1', 'g1', num('TOUCH') - 0.01), null);
  const half = W.KINDS.w.width / 2; assert.equal(W.problem(at('w', 30 - half - num('END')), [], room), null); assert.equal(W.problem(at('w', 30 - half - num('END') + 0.01), [], room), 'end'); assert.equal(W.problem(Object.assign(at('w', half + num('DOOR')), { wall: 'f' }), [], room), null); assert.equal(W.problem(Object.assign(at('w', half + num('DOOR') - 0.01), { wall: 'f' }), [], room), 'door');
});
test('windows: beside a plain window 1.90 m, as the game says', () => {
  for (const [row, ok] of [['b0.00wn;b3.00wn', false], ['b0.00wn;b3.50wn', true], ['b0.00bn;b3.90wn', false], ['b0.00bn;b4.75wn', true], ['b-3.90g1n;b1.00bn', true], ['b-3.90g1n;b0.80bn', false], ['b-4.50g1n;b-1.50g1n', true]]) assert.equal(why(row) === null, ok, row);
});
test('windows: the ready-made ones of the game, only what fits; the walls it paints, the stone between two', () => {
  const read = (f) => require('node:fs').readFileSync(path.join(STUDIO, '..', 'core', f), 'utf8'), names = [...read('vcl_windows.luau').matchAll(/add\("(\w+)", "([^"]+)"/g)].map((m) => m[1] + ' ' + m[2]), of = (w, d) => W.presets({ w, d });
  assert.deepEqual(of(12, 8).map((p) => p.id + ' ' + p.name), ['none No window'].concat(names)); const text = (w, d) => Object.fromEntries(of(w, d).map((p) => [p.id, p.windows])); assert.equal(text(12, 8).corner, 'b0.00g4n;l5.00g2n'); assert.equal(text(12, 8).sides, 'b-3.00wc;b3.00wc;l4.00wv;r4.00wv'); assert.equal(text(8, 7).glass, 'b0.00g2n'); assert.equal(text(8, 7).bays, undefined, 'two bays do not fit in 8 m'); assert.deepEqual(of(2, 2).map((p) => p.id), ['none']);
  const F = {}; for (const m of read('vcl_finishes.luau').matchAll(/^    \{ id = "(\w+)", name = [^\n]*?(back|slab) = "(?:travertine|oak|granite)"/gm)) if (m[1] === 'stone' || m[1].startsWith('white_')) F[m[1]] = m[2] === 'back' ? 'b' : 'frbl'; assert.deepEqual(W.FEATURES, F); const l = (t) => W.parse(t).list; assert.deepEqual(W.repainted('white_stone', l('b0.00wn;r3.00wn')), ['b']); assert.deepEqual(W.repainted('stone', l('b0.00wn;r3.00wn')), ['b', 'r']); assert.deepEqual(W.repainted('sage', l('b0.00wn')), []);
  assert.deepEqual(W.piers(l('b-3.00bn;b2.50bn')), [{ wall: 'b', from: -0.98, to: 0.48 }]); assert.deepEqual(W.piers(l('b-3.00wn;b1.00wn')), [], 'two windows: their painted pieces meet'); assert.deepEqual(W.piers(l('b-4.50g1n;b-1.50g1n')), []); assert.deepEqual(W.piers(l('b-4.50g1n;b1.60g1n')), [], '3.1 m: painted'); assert.equal(W.piers(l('r2.00wn;r6.00g1n')).length, 0); assert.equal(W.piers(l('l2.00wn;l5.70g1n')).length, 1, 'the piece of a window paints less on one side');
});
test('windows and doors in a project: kept through opening, saving, sharing and the room at a door; a bad one never stops it', () => {
  const p = plan({ version: 2, walls: [[0, 0, 0, 8, 0, 'a', 3, 1.2]], finish: { floor: 'oak', windows: 'b-3.00wc;nonsense' }, doors: [[1, 1, 'oak', 'right', 'both', 1], [1, 4, 'oak', 'left', 'in', 0], [9, 1, 'oak', 'left', 'in', 0], 'x', [1, 1, 'BAD!', 'left', 'in', 0]] });
  assert.equal(Core.check(p).ok, true); const doc = Core.expand(p), out = Core.pack(doc); assert.equal(out.finish.windows, 'b-3.00wc'); assert.deepEqual(doc.walls[0].openings[0].door, { model: 'oak', hinge: 'right', swing: 'both', open: true }); assert.deepEqual(out.doors, [[1, 1, 'oak', 'right', 'both', 1]]);
  assert.deepEqual(E.pack(E.open(p)).doors, out.doors); assert.equal(E.pack(E.open(p)).finish.windows, 'b-3.00wc'); const far = Core.toRemote(p, 'd1', 'x'); assert.equal(far.ok, true); assert.deepEqual(far.project.doors, out.doors); assert.equal(far.project.finish.windows, 'b-3.00wc');
  const s = Share.wrap(p, { meta: { name: 'T' }, method: 'free' }), back = Share.read ? Share.read(JSON.stringify(s.file || s.share || s)) : null, inside = JSON.stringify(s); assert.ok(inside.includes('"doors":[[1,1,"oak","right","both",1]]') && inside.includes('b-3.00wc') && !inside.includes('nonsense'), inside.slice(0, 300)); assert.ok(back === null || back);
  for (const bad of [{ finish: { windows: 12 } }, { finish: { windows: ';;;' } }, { doors: {} }, { doors: 'x' }, { doors: [[]] }]) { const q = Core.pack(Core.expand(plan(bad))); assert.ok(!q.doors && !(q.finish && q.finish.windows)); }
  const old = plan({ version: 2, walls: [[0, 0, 0, 8, 0, 'a', 3, 1.2]], finish: { floor: 'oak' } }), text = JSON.stringify(Core.pack(Core.expand(old))); assert.ok(!text.includes('doors') && !text.includes('windows'));
  assert.equal(Core.diff(old, Object.assign({}, old, { doors: out.doors })).same, false); assert.equal(Core.diff(old, Object.assign({}, old, { finish: { floor: 'oak', windows: 'b0.00wn' } })).finish, true); assert.equal(Core.diff(p, JSON.parse(JSON.stringify(p))).same, true);
});
test('doors: opening and wall order follow what is written, a model of a later version is kept', () => {
  const doc = Core.expand(plan({ version: 2, walls: [[-6, 4, 6, 4, 0, 'a', 2, 1, 7, 1]], doors: [[1, 2, 'later_model', 'left', 'out', 0]] })), w = doc.walls[0]; assert.equal(w.openings.find((o) => o.door).at, 7); w.openings.reverse(); assert.deepEqual(Core.pack(doc).doors, [[1, 2, 'later_model', 'left', 'out', 0]], 'counted in the order written');
  const flat = { x1: 0, y1: 0, x2: 8, y2: 0, openings: [] }, at = (door, width) => D.place(flat, { at: 3, width: width || 1.1, head: null }, Object.assign({ model: 'oak', hinge: 'left', swing: 'in', open: false }, door));
  const l = at({}); assert.deepEqual(l.hinge.map(Core.r2), [3, 0]); assert.ok(Math.abs(l.closed) < 1e-9 && Math.abs(l.opened[0] - Math.PI / 2) < 1e-9, 'to the left of the wall'); const r = at({ hinge: 'right' }); assert.equal(Core.r2(r.hinge[0]), 4.1); assert.ok(Math.sin(r.opened[0]) > 0.99, 'the same side'); assert.ok(Math.sin(at({ swing: 'out' }).opened[0]) < -0.99); assert.equal(at({ swing: 'both' }).opened.length, 2);
  assert.equal(at({ model: 'wide' }).code, 'too_large'); assert.equal(at({ model: 'later_model' }).code, 'unknown'); assert.equal(at({}, 1.5).gap, 0.4);
});

// ---- the editor
const page = openPage(), { V, S, P, key, byId } = page, c = byId.plan, finish = () => S.doc.finish.windows;
const load = (more) => { V.setMode('2d'); V.load(plan(more)); S.grid = true; S.step = 0.05; S.view = { cx: 0, cy: 4, s: 40 }; key('v'); };
const ev = (x, y) => ({ button: 0, buttons: 1, pointerId: 1, clientX: 450 + (x - S.view.cx) * S.view.s, clientY: 300 - (y - S.view.cy) * S.view.s, preventDefault: noop });
const tap = (x, y) => { c.listeners.pointerdown(ev(x, y)); c.listeners.pointerup(ev(x, y)); }, drag = (a, b) => { c.listeners.pointerdown(ev(...a)); c.listeners.pointermove(ev((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)); c.listeners.pointermove(ev(...b)); c.listeners.pointerup(ev(...b)); };
const select = (label) => walk(having(byId.inspector, 'row').find((r) => r.children[0] && r.children[0].textContent === label)).find((n) => n.tagName === 'SELECT');

test('the tool: a click puts a window on the nearest outer wall, a drag slides it, Delete and undo', () => {
  load(); key('n'); assert.equal(S.tool, 'window'); tap(-3, 7.8); assert.equal(finish(), 'b-3.00wn'); assert.ok(textOf(byId.inspector).includes('Back wall')); tap(0, 4); assert.equal(finish(), 'b-3.00wn', 'not in the middle of a room');
  drag([-3, 8], [1, 8.1]); assert.equal(finish(), 'b1.00wn'); assert.equal(page.read('vcl-studio/current').finish.windows, 'b1.00wn', 'a drag is kept like a click'); assert.equal(byId['btn-undo'].disabled, false); assert.equal(S.dirty, true); drag([1, 8], [9, 8]); assert.equal(finish(), 'b4.90wn', 'stopped 0.30 m from the corner'); drag([4.9, 8], [6, 3]); assert.equal(finish(), 'r3.00wn', 'to another wall');
  key('z', { ctrlKey: true }); assert.equal(finish(), 'b4.90wn', 'one drag, one undo'); assert.equal(S.win, null, 'nothing stays picked after an undo'); key('y', { ctrlKey: true }); tap(6, 3); key('Delete'); assert.equal(finish(), undefined); key('z', { ctrlKey: true }); assert.equal(finish(), 'r3.00wn');
  key('v'); tap(6, 3); assert.equal(S.win, 0, 'picked with the ordinary tool too'); key('Escape'); assert.equal(S.win, null); assert.equal(page.read('vcl-studio/current').finish.windows, 'r3.00wn');
});
test('the kind, the dressing and the place are chosen; what the game refuses is refused here, with the reason', () => {
  load(); key('n'); change(select('Kind'), 'g1'); tap(-4.4, 8); assert.equal(finish(), 'b-4.40g1n'); tap(-1.6, 8); assert.equal(finish(), 'b-4.40g1n;b-1.40g1n', 'glass against glass'); change(select('Dressing'), 'c'); assert.equal(finish(), 'b-4.40g1n;b-1.40g1c'); change(select('Kind'), 'g2'); assert.ok(!finish().includes('g2c'), 'a dressing this kind cannot have goes');
  load(); key('n'); change(select('Kind'), 'w'); tap(0, 0); assert.equal(finish(), 'f2.00wn', 'beside the door of the home'); const place = walk(byId.inspector).filter((n) => n.tagName === 'INPUT'); change(place[0], '5'); assert.equal(finish(), 'f2.00wn', 'in front of the door: refused'); assert.ok(byId.toast.children && textOf(byId.toast).length + String(byId.toast.textContent).length > 0); change(walk(byId.inspector).filter((n) => n.tagName === 'INPUT')[1], '1'); assert.equal(finish(), 'f4.21wn');
  load(); key('n'); for (let i = 0; i < 9; i++) tap([-4.5, -1.5, 1.5, 4.5][i % 4], i < 4 ? 8 : i < 8 ? 0 : 4); assert.ok(W.parse(finish()).list.length <= 8); assert.equal(W.audit(W.parse(finish()).list, { w: 12, d: 8 }).bad.length, 0);
});
test('the panel: ready-made windows in one click, undone in one step; what the game does to the walls is said', () => {
  load({ finish: { walls: 'white_stone' } }); key('n'); assert.ok(!textOf(byId.inspector).includes('Painted white')); click(button(byId.inspector, 'Two sliding bays')); assert.equal(finish(), 'b-3.00bn;b3.00bn'); assert.equal(S.doc.finish.walls, 'white_stone', 'the finish itself is kept'); let said = textOf(byId.inspector); assert.ok(said.includes('Painted white in the game') && said.includes('back wall') && said.includes('Travertine between two')); assert.ok(/\bon\b/.test(button(byId.inspector, 'Two sliding bays').className));
  key('z', { ctrlKey: true }); assert.equal(finish(), undefined); key('n'); click(button(byId.inspector, 'One window')); assert.ok(!textOf(byId.inspector).includes('Travertine between')); click(button(byId.inspector, 'No window')); assert.equal(finish(), undefined);
});
test('a home that is not one room has no window; unreadable entries are left out with a message', () => {
  const two = plan(); two.zones.push(Object.assign({}, two.zones[0], { x: 12 })); V.load(two); key('n'); tap(-3, 8); assert.equal(finish(), undefined); assert.ok(textOf(byId.inspector).includes('rectangular room'));
  load({ finish: { windows: 'b0.00wn;zzz' } }); assert.equal(finish(), 'b0.00wn'); assert.ok((textOf(byId.toast) + byId.toast.textContent).includes('could not be read'));
});
test('the check: tall furniture before a window, anything before glass, a partition that ends in it, an entry the game refuses', () => {
  const tall = V.catalog.entries.find((e) => e.sub === 'shelves' || e.max[2] - e.min[2] > 1.6 && Math.abs(e.min[2]) < 0.05 && e.max[1] - e.min[1] < 0.8 && e.cat === 'storage'), low = V.catalog.entries.find((e) => e.max[2] - e.min[2] < 0.6 && e.max[2] - e.min[2] > 0.3 && Math.abs(e.min[2]) < 0.05 && e.cat === 'living' && e.sub !== 'rugs');
  const put = (e, windows, more) => { load(Object.assign({ finish: { windows } }, more)); S.magnet = false; V.addItems([{ model: e.models[0], x: 0 - (e.min[0] + e.max[0]) / 2, y: 7.9 - e.max[1], z: -e.min[2], angle: 0, flags: 0 }]); return textOf(byId.audit); };
  assert.ok(put(tall, 'b0.00wn').includes('In front of a window 1 (show)')); assert.ok(!put(low, 'b0.00wn').includes('In front of')); assert.ok(put(low, 'b0.00bn').includes('In front of a window 1 (show)')); assert.ok(!put(tall, 'b-4.00wn').includes('In front of'));
  load({ version: 2, walls: [[0.3, 2, 0.3, 8, 0, 'a']], finish: { windows: 'b0.00wn' } }); assert.ok(textOf(byId.audit).includes('Partition ends in a window')); load({ finish: { windows: 'f0.00wn' } }); assert.ok(textOf(byId.audit).includes('1 of 1 refused'));
});
test('an inner door: chosen on an opening, flipped, opened, taken off; its arc is drawn; too large is said', () => {
  load({ version: 2, walls: [[0, 0, 0, 8, 0, 'a', 3, 1.2]] }); const w = () => S.doc.walls[0], door = () => JSON.stringify(w().openings[0].door), show = () => { S.sel.clear(); S.wsel = w().id; V.showAll(); };
  show(); change(select('Door'), 'oak'); assert.equal(door(), '{"hinge":"left","swing":"in","open":false,"model":"oak"}'); click(button(byId.inspector, 'Flip the hinge')); click(button(byId.inspector, 'Flip the way it opens')); click(button(byId.inspector, 'Open')); const rows = page.read('vcl-studio/current').doors; assert.deepEqual(rows, [[1, 1, 'oak', 'right', 'out', 1]]);
  const arcs = [], ctx = c.getContext('2d'), was = ctx.arc; ctx.arc = (x, y, r) => arcs.push(Math.round(r)); c._w = 900; c._h = 600; V.showAll(); ctx.arc = was; assert.ok(arcs.includes(Math.round(1.1 * S.view.s)), arcs.join());
  change(select('Door'), 'wide'); assert.ok(textOf(byId.inspector).includes('too large')); change(select('Door'), ''); assert.equal(w().openings[0].door, undefined); assert.ok(!page.read('vcl-studio/current').doors); key('z', { ctrlKey: true }); assert.ok(w().openings[0].door);
});
console.log(passed + ' passed, ' + (process.exitCode ? 'some' : 0) + ' failed (windows and inner doors)');
