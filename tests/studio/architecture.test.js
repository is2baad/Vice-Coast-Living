// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// Partitions, dimensions, entrance and technical weight inside the editor:  node tests/studio/architecture.test.js
'use strict';
const assert = require('node:assert/strict');
const { openPage, click, button, change, having, walk, textOf } = require('./page.js');
let passed = 0;
function test(name, fn) { try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; } }
const near = (a, b, tol, what) => assert.ok(Math.abs(a - b) <= (tol || 0.0101), (what || '') + ' ' + a + ' is not ' + b);
const page = openPage(), { V, S, P, key, byId } = page, E = page.sandbox.VCLEdit;
const plan = (walls, more) => { V.setMode('2d'); V.load(Object.assign(P.blank('free', 'T', 12, 8, 2.8), { version: 2, walls }, more || {})); S.sel.clear(); };
const row = (box, label) => walk(box).find((n) => having({ children: [n] }, 'row').includes(n) && n.children[0] && String(n.children[0].textContent).startsWith(label)).children[1];
const pickWall = (i) => { S.sel.clear(); S.wsel = S.doc.walls[i].id; V.showAll(); return byId.inspector; }, wall = (i) => S.doc.walls[i || 0];

test('the length of a partition is typed, keeping its start, its middle or its end; the openings stay where they are in the home', () => {
  plan([[1, 1, 1, 6, 0, 'a', 2, 1]]); change(row(pickWall(0), 'Length'), '6'); assert.deepEqual([wall().y1, wall().y2], [1, 7]); key('z', { ctrlKey: true });
  pickWall(0); click(button(byId.inspector, 'End')); change(row(byId.inspector, 'Length'), '5.5'); assert.deepEqual([wall().y1, wall().y2], [0.5, 6]); near(wall().y1 + wall().openings[0].at, 3, 0.011, 'the opening');
  key('z', { ctrlKey: true }); pickWall(0); click(button(byId.inspector, 'Middle')); change(row(byId.inspector, 'Length'), '5.4'); near(wall().y1, 0.8); near(wall().y2, 6.2); click(button(byId.inspector, 'Start'));
});
test('the position of a partition is typed as the free depth on either side of it', () => {
  plan([[1, 0, 1, 5, 0, 'a']]); const t = P.wallBuilt(wall(), P.roomOf(S.doc)).thick; change(row(pickWall(0), 'Free on the left'), '4'); near(wall().x1, -6 + 4 + t / 2); assert.equal(wall().x1, wall().x2);
  change(row(pickWall(0), 'Free on the right'), '3'); near(wall().x1, 6 - 3 - t / 2); assert.deepEqual([wall().y1, wall().y2], [0, 5]);
  plan([[-6, 3, 0, 3, 0, 'a']]); change(row(pickWall(0), 'Free on the entrance side'), '2'); near(wall().y1, 2 + t / 2);
});
test('partitions that cross are listed, shown and told in the inspector; two that only meet are not', () => {
  plan([[-3, 4, 3, 4, 0, 'a'], [0, 1, 0, 7, 0, 'a'], [3, 4, 3, 8, 0, 'a']]); const line = () => walk(byId.audit).find((n) => n.attrs && n.attrs.id === 'audit-crossings'); assert.ok(textOf(line()).includes('1 (show)')); click(walk(line()).find((n) => n.tagName === 'A'));
  assert.equal(S.wsel, wall(1).id); assert.deepEqual([S.view.cx, S.view.cy], [0, 4]); assert.ok(textOf(byId.inspector).includes('goes through another one')); V.load(Object.assign(P.blank('free', 'T', 12, 8, 2.8), { version: 2, walls: [[-3, 4, 0, 4, 0, 'a'], [0, 4, 0, 7, 0, 'a']] })); assert.equal(line(), undefined);
});
test('the dimensions of the plan: the free widths between the partitions, drawn unless taken off', () => {
  plan([[0, 0, 0, 8, 0, 'a']]); const said = []; const ctx = page.byId.plan.getContext('2d'), was = ctx.fillText; ctx.fillText = (t) => said.push(t); page.byId.plan._w = 900; page.byId.plan._h = 600; S.view.s = 50;
  V.showAll(); const w = E.dimensions(S.doc, S.doc.floors[0])[0].d.toFixed(2) + ' m', n = said.filter((t) => t === w).length; assert.ok(n >= 4, 'two stretches, on two sides: ' + n + ' of ' + w); said.length = 0;
  byId['opt-plan-dims'].onchange({ target: { checked: false } }); assert.ok(!said.includes(w)); assert.equal(page.read('vcl-studio/settings').planDims, false); byId['opt-plan-dims'].onchange({ target: { checked: true } }); ctx.fillText = was;
});
test('the entrance is explicit: typed in metres, refused outside the home, said in the check, drawn without being set', () => {
  plan([]); const line = () => textOf(walk(byId.audit).find((n) => n.attrs && n.attrs.id === 'audit-entry')); assert.ok(line().includes('home origin')); change(row(byId.rooms, 'Entrance x'), '-5'); assert.equal(JSON.stringify(S.doc.entry), '[-5,0]'); change(row(byId.rooms, 'Entrance y'), '2'); assert.equal(JSON.stringify(S.doc.entry), '[-5,2]'); assert.ok(line().includes('set'));
  change(row(byId.rooms, 'Entrance x'), '40'); assert.equal(JSON.stringify(S.doc.entry), '[-5,2]'); key('z', { ctrlKey: true }); key('z', { ctrlKey: true }); assert.equal(S.doc.entry, null);
});
test('an opening is edited by parts and drawn by marks: one more of each is enough for something new', () => {
  plan([[0, 0, 0, 8, 0, 'a', 3, 1]]); const seen = []; V.openingParts.push(({ opening, index, set }) => [{ tagName: 'DIV', children: [], textContent: 'part ' + index + ' at ' + opening.at, set }]); V.openingMarks.push((o) => seen.push(o.point(o.built.at, 0)));
  try { page.byId.plan._w = 900; page.byId.plan._h = 600; const box = pickWall(0), part = walk(box).find((n) => n.textContent === 'part 0 at 3'); assert.ok(part); assert.ok(seen.length && Math.abs(seen[0][0]) < 0.01 && Math.abs(seen[0][1] - 3) < 0.3); part.set({ extra: { a: 1 } }); assert.equal(JSON.stringify(wall().openings[0].extra), '{"a":1}'); assert.equal(wall().openings[0].width, 1); } finally { V.openingParts.pop(); V.openingMarks.pop(); }
});

// ---- technical weight
const bowl = V.catalog.entries.find((e) => e.sub === 'vases' && e.max[2] - e.min[2] < 0.5).models[0], sofa = V.catalog.entries.find((e) => e.sub === 'sofas').models[0];
const furnish = (n, model) => { const p = P.blank('free', 'T', 12, 8, 2.8); p.models = [model]; for (let i = 0; i < n; i++) p.items.push([1, -5 + (i % 10), 1 + (Math.floor(i / 10) % 7), 0, 0, 0]); V.load(p); };
const text = () => textOf(byId.weight);
test('the weight panel: the figures of the project, and the risk against what was tried in the game', () => {
  furnish(4, sofa); assert.ok(text().includes('4 pieces')); assert.ok(text().includes(P.weight(S.doc) + ' / ' + P.WEIGHT_SEEN)); assert.ok(text().includes('Like homes seen working')); const shell = P.weight(S.doc) - 4;
  furnish(P.WEIGHT_SEEN - shell, sofa); assert.equal(P.weight(S.doc), P.WEIGHT_SEEN); assert.ok(text().includes('Close to the heaviest'), 'exactly the heaviest tried'); furnish(P.WEIGHT_SEEN - shell + 1, sofa); assert.ok(text().includes('nobody knows'), 'one more');
  page.sandbox.VCLMeshes.ready = (m) => (m === sofa ? { v: [], i: new Array(6000).fill(0) } : null); furnish(4, sofa); assert.ok(text().includes('8 k triangles'), text()); page.sandbox.VCLMeshes.ready = () => null;
});
test('lighter in game: marks only. No piece leaves the project, undo takes them back, and they are kept', () => {
  furnish(6, bowl); const n = S.doc.items.length, before = P.weight(S.doc); click(button(byId.weight, 'Mark 6 small things')); assert.equal(S.doc.items.filter((i) => i.second).length, 6); assert.equal(S.doc.items.length, n); assert.ok(text().includes('Without them: ' + (before - 6) + ' objects')); assert.ok(text().includes('every piece stays in the project'));
  const box = walk(byId.weight).find((e) => e.attrs && e.attrs.id === 'weight-lighter'); box.checked = true; box.listeners.change({ target: box }); const kept = page.read('vcl-studio/current'); assert.equal(kept.items.length, n); assert.deepEqual(kept.marks, { lighter: true, secondary: [1, 2, 3, 4, 5, 6] }); assert.equal(P.pack(S.doc).items.length, n, 'what is sent to the game is whole');
  key('z', { ctrlKey: true }); assert.equal(S.doc.lighter, false); key('z', { ctrlKey: true }); assert.equal(S.doc.items.filter((i) => i.second).length, 0); key('y', { ctrlKey: true }); click(button(byId.weight, 'Unmark all')); assert.ok(!page.read('vcl-studio/current').marks);
});
test('the ceiling lights on the plan: off at first, one mark for each lamp of the game, only in a room of its own', () => {
  plan([[0, 0, 0, 8, 0, 'a']], { finish: { walls: 'white', light: 'warm' } }); const ctx = byId.plan.getContext('2d'), was = ctx.fillText; let said = []; ctx.fillText = (t) => said.push(t); byId.plan._w = 900; byId.plan._h = 600; S.view.s = 70;
  const marks = () => { said = []; V.showAll(); S.view.s = 70; byId['opt-plan-dims'].onchange({ target: { checked: true } }); return said.filter((t) => /^(light to look at|soft light|flat light|panel)$/.test(t)).length; };
  assert.equal(S.planLamps, false); assert.equal(marks(), 0); byId['opt-plan-lamps'].onchange({ target: { checked: true } }); assert.equal(page.read('vcl-studio/settings').planLamps, true);
  const want = page.sandbox.VCLBuild.lamps(12, 8, { finish: S.doc.finish, walls: S.doc.walls, items: [] }).filter((l) => l.part !== 'spot').length, n = marks(); assert.ok(want >= 2); assert.ok(n > 0 && n % want === 0, n + ' marks for ' + want + ' lamps');
  S.doc.zones[0].x += 3; assert.equal(marks(), 0, 'not a room of its own'); byId['opt-plan-lamps'].onchange({ target: { checked: false } }); ctx.fillText = was;
});
test('the weight panel tells what the room is made of, and the figures add up', () => {
  V.load(Object.assign(P.blank('free', 'T', 12, 8, 2.8), { version: 2, finish: { walls: 'white', floor: 'marble', windows: 'b0.00wc' }, walls: [[-6, 4, 6, 4, 0, 'h', 4, 1.2]], doors: [[1, 1, 'oak', 'left', 'in', 0]] }));
  const w = P.weightParts(S.doc), box = walk(byId.weight).find((n) => n.attrs && n.attrs.id === 'weight-shell'), rows = having(box, 'audit-line').map(textOf), sum = rows.reduce((t, r) => t + Number(/(\d+)$/.exec(r)[1]), 0); assert.equal(sum, w.room);
  for (const name of ['Walls', 'Windows and glass', 'Curtains and blinds', 'Floor tiles', 'Ceiling lights', 'Slabs not drawn']) assert.ok(rows.some((r) => r.startsWith(name)), name); assert.ok(w.doors >= 1 && text().includes('Inner doors')); assert.ok(w.cores >= 1 && text().includes(w.cores + ' not drawn'), JSON.stringify(w) + text());
  V.load(Object.assign(P.blank('free', 'T', 25, 25, 2.8), { version: 2, finish: { walls: 'white', floor: 'marble', ceiling: 'white', light: 'warm' } })); assert.ok(P.weightParts(S.doc).plain.length); assert.ok(text().includes('the game leaves its'), 'a very large room is left plain, and it is said');
});
console.log(passed + ' passed, ' + (process.exitCode ? 'some' : 0) + ' failed (architecture and weight)');
