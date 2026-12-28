// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Auto Design, without a browser:  node tests/studio/autodesign.test.js
'use strict';
const assert = require('node:assert/strict');
const path = require('node:path');
const studio = path.join(path.dirname(path.dirname(__dirname)), 'studio', 'js');
const P = require(path.join(studio, 'vcl-project.js'));
global.window = global;
require(path.join(studio, 'catalog-data.js'));
require(path.join(studio, 'premium-data.js'));
require(path.join(studio, 'finishes-data.js'));
const A = require(path.join(studio, 'autodesign.js'));
const cat = P.Catalog(global.VCL_CATALOG), defOf = (m) => cat.def(m);

let passed = 0;
function test(name, fn) {
  try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.message)); process.exitCode = 1; }
}
const ask = (width, depth, bedrooms, bathrooms, more) => Object.assign({ width, depth, bedrooms, bathrooms }, more);

const seen = { windows: 0, doors: 0, homes: 0 };
// The judge of this file: the Studio's own functions called from here, not A.check, so that a fault in it is seen too.
function verify(p, q, tag) {
  const project = p.project;
  assert.equal(P.check(JSON.parse(JSON.stringify(project))).ok, true, tag + ' format');
  assert.deepEqual(P.pack(P.expand(project)), project, tag + ' survives a save');
  const doc = P.expand(project), size = P.roomOf(doc);
  assert.deepEqual(P.twins(doc.items), [], tag + ' has no piece on the spot of its twin');
  assert.ok(size, tag + ' is a room the game can build');
  for (const w of doc.walls) {
    assert.equal(P.wallCheck(w), null, tag + ' partition');
    assert.equal(P.wallInside(doc.zones, w), true, tag + ' partition inside');
  }
  const boxes = doc.items.map((i) => { assert.ok(defOf(i.model), tag + ' ' + i.model); return P.footprint(defOf(i.model), i); });
  boxes.forEach((b, n) => assert.ok(P.boxInside(doc.zones, b, 0.001), tag + ' ' + doc.items[n].model + ' inside'));
  const a = P.audit(doc, defOf), names = (set) => [...set].map((id) => doc.items.find((i) => i.id === id).model);
  assert.deepEqual([names(a.outside), names(a.overlapping), names(a.floating), a.over], [[], [], [], false], tag + ' audit');
  for (const w of doc.walls) {
    const L = P.wallLength(w), ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L, built = P.wallBuilt(w, size);
    for (const [s, e] of built.runs) {
      const m = (s + e) / 2, box = { x: w.x1 + ux * m, y: w.y1 + uy * m, hx: (e - s) / 2, hy: built.thick / 2 - 0.02, a: Math.atan2(uy, ux), zmin: 0, zmax: 2.7 };
      boxes.forEach((b, n) => assert.ok(/_rug|bathmat/.test(doc.items[n].model) || !P.overlap(b, box, 0.005), tag + ' ' + doc.items[n].model + ' in a partition'));
    }
    for (const d of built.openings) {
      const m = d.at + d.width / 2, front = { x: w.x1 + ux * m, y: w.y1 + uy * m, hx: d.width / 2 - 0.05, hy: 0.7, a: Math.atan2(uy, ux), zmin: 0, zmax: 1.7 };
      boxes.forEach((b, n) => assert.ok(/_rug|bathmat/.test(doc.items[n].model) || !P.overlap(b, front, 0.02), tag + ' ' + doc.items[n].model + ' in front of a doorway'));
    }
  }
  // as drawn, then with site panels 22 cm thick: P.walk can miss a partition thinner than its 10 cm cells
  for (const d of [doc, Object.assign({}, doc, { walls: doc.walls.map((w) => Object.assign({}, w, { style: 'a' })) })]) {
    const walk = P.walk(d, d.floors[0], defOf);
    assert.deepEqual([walk.ok, walk.islands, walk.blocked], [true, [], []], tag + ' circulation');
  }
  // windows the game takes, nothing tall in front, no partition in one; doors that turn without hitting anything
  const W = P.Windows, list = W.parse((project.finish || {}).windows).list, edges = { x0: -size.w / 2, x1: size.w / 2, y0: 0, y1: size.d };
  assert.deepEqual([W.audit(list, size).bad, W.covered(list, doc.items, defOf, edges, 0), W.split(list, doc.walls, edges)], [[], [], []], tag + ' windows');
  seen.windows += list.length; seen.homes++;
  for (const w of doc.walls) P.wallBuilt(w, size).openings.forEach((b, i) => {
    const door = w.openings[i].door; if (!door) return;
    const d = P.Doors.place(w, b, door); seen.doors++; assert.ok(!d.code, tag + ' the door fits');
    for (const a of d.opened) for (const s of [0.25, 0.5, 0.75, 1]) for (const r of [0.35, 0.7, 1]) {
      const t = d.closed + (a - d.closed) * s, x = d.hinge[0] + Math.cos(t) * d.m.w * r * 0.97, y = d.hinge[1] + Math.sin(t) * d.m.w * r * 0.97, at = { x, y, hx: 0.01, hy: 0.01, a: 0, zmin: 0.1, zmax: 2 };
      boxes.forEach((q, n) => assert.ok(/_rug|bathmat/.test(doc.items[n].model) || !P.overlap(q, at, 0.004), tag + ' a door hits ' + doc.items[n].model));
      assert.ok(x > edges.x0 && x < edges.x1 && y > 0 && y < size.d, tag + ' a door turns inside');
    }
  });
  assert.ok(P.weight(doc) <= P.WEIGHT_SEEN, tag + ' weight ' + P.weight(doc)); assert.equal(p.weight, P.weight(doc), tag + ' the weight it says');
  if (q.budget) assert.ok(p.cost.total <= q.budget, tag + ' budget');
  // the program: closed rooms with their names, and what makes them usable
  const rooms = P.rooms(doc, doc.floors[0]), count = (type) => p.rooms.filter((r) => r.type === type).length;
  assert.deepEqual(rooms.map((r) => r.name).sort(), p.rooms.map((r) => r.name).sort(), tag + ' named rooms');
  assert.equal(count('main') + count('bedroom'), q.bedrooms, tag + ' bedrooms');
  assert.equal(count('bathroom') + count('ensuite') + count('toilet'), q.bathrooms, tag + ' bathrooms');
  assert.equal(count('kitchen'), q.kitchen === 'closed' ? 1 : 0, tag + ' kitchen');
  assert.equal(new Set(p.rooms.map((r) => r.name)).size, p.rooms.length, tag + ' names');
  for (const r of p.rooms) {
    const has = (re) => r.items.some((n) => re.test(project.models[project.items[n][0] - 1]));
    if (/main|bedroom/.test(r.type)) assert.ok(has(/_bed_/) && has(/wardrobe|shelf_unit|drawers_unit_01e/), tag + ' ' + r.name);
    if (/bathroom|ensuite|toilet/.test(r.type)) assert.ok(has(/toilet/) && has(/sink/) && (r.type === 'toilet' || has(/_bath_01/)), tag + ' ' + r.name);
    if (r.type === 'kitchen' || (r.type === 'living' && q.kitchen !== 'closed')) assert.ok(has(/kitchen/) && has(/fridge/) && has(/cooker_0/), tag + ' ' + r.name);
    if (r.type === 'living') assert.ok(has(/_tv_/) && (q.bedrooms > 0 || has(/_bed_/)), tag + ' ' + r.name);
    // chairs come with a table, a desk or a counter
    if (has(/table_dining|table_wood|table_marble|table_09a|table_river/) === false && !/bedroom|main|office/.test(r.type)) assert.equal(r.items.filter((n) => /chair_(wood|metal|wicker_02|modern_12|bk04)/.test(project.models[project.items[n][0] - 1])).length, 0, tag + ' chairs without a table');
  }
  const door = P.toRemote(project, 'tower.a@1');
  assert.equal(door.ok, true, tag + ' goes to a door');
}

const STYLES = A.STYLES.map((s) => s.id), KITCHENS = ['open', 'closed'];
const SIZES = [[5, 6], [6.5, 6], [8, 7], [9, 8], [10, 8], [8, 10], [12, 8], [10.5, 10], [12, 9.5], [14, 10], [11, 12.5], [16, 10], [18, 10]];
const LEAST = [[28, 34], [50, 60], [70, 82], [88, 100], [115, 130]];
const [PART, PARTS] = (process.argv[2] || '0/1').split('/').map(Number);       // node autodesign.test.js 1/4: a quarter of the requests
let asked = 0, answered = 0, homes = 0, slowest = 0;
const kept = [];
test('more than 200 requests: every home returned passes every check, and a refusal says why', () => {
  let n = 0;
  const t0 = Date.now();
  for (let beds = 0; beds <= 4; beds++) for (let baths = 1; baths <= 2; baths++) for (const kitchen of KITCHENS) for (const [w, d] of SIZES) for (let turn = 0; turn < 2; turn++) {
    n++;
    if (((n - 1) >> 1) % PARTS !== PART) continue;
    const area = w * d, least = LEAST[beds][baths - 1];
    if (area > least * 2.3) continue;
    if (area < least && turn) continue;                            // the impossible ones are asked once
    const q = ask(w, d, beds, baths, { kitchen, style: STYLES[(n + turn) % 6], density: A.DENSITIES[(n + (n / 3 | 0)) % 3], seed: n, count: 2, windows: ['none', 'some', 'many'][n % 3] });
    if (n % 5 === 0) q.budget = Math.round(area * 7300 + 9000 + area * 160);
    const t = Date.now(), r = A.generate(q), tag = JSON.stringify(q);
    slowest = Math.max(slowest, Date.now() - t);
    asked++;
    if (!r.ok) { assert.equal(r.proposals.length, 0); assert.ok(typeof r.problem === 'string' && r.problem.length > 30, tag + ' says why'); continue; }
    answered++;
    assert.ok(r.proposals.length >= 1 && r.proposals.length <= 2);
    for (const p of r.proposals) { verify(p, q, tag); homes++; }
    if (r.proposals.length === 2) assert.ok(A.difference(r.proposals[0], r.proposals[1]) >= A.DIFFERENT, tag + ' two different homes');
    for (const x of r.rejected) assert.ok(x.title && x.reason, 'a home left out has a reason');
    if (kept.length < 12 && n % 9 === 0) kept.push([q, r]);
  }
  assert.ok(asked >= 200 / PARTS, asked + ' requests');
  assert.ok(seen.windows > seen.homes && seen.doors > seen.homes, 'windows and doors are proposed: ' + JSON.stringify(seen));
  assert.ok(answered >= asked * 0.6, answered + ' answered of ' + asked);
  console.log('     ' + asked + ' requests, ' + answered + ' answered, ' + homes + ' homes checked, slowest ' + slowest + ' ms, ' + (Date.now() - t0) + ' ms in all');
});

test('the same seed gives the same homes to the last digit; another seed gives others', () => {
  assert.ok(kept.length >= 8 / PARTS);
  for (const [q, r] of kept) assert.deepEqual(A.generate(q), r);
  const q = ask(12, 9, 2, 1, { style: 'modern' }), one = A.generate(Object.assign({ seed: 1 }, q)), two = A.generate(Object.assign({ seed: 2 }, q));
  assert.notDeepEqual(one.proposals.map((p) => p.project.items), two.proposals.map((p) => p.project.items));
});

test('several proposals of one request are laid out differently, two by two', () => {
  for (const q of [ask(10, 8, 1, 1), ask(12, 9, 2, 1), ask(14, 10, 3, 2), { surface: 90, bedrooms: 2, bathrooms: 1 }]) {
    const r = A.generate(Object.assign({ seed: 5 }, q));
    assert.ok(r.proposals.length >= 3, JSON.stringify(q) + ' ' + r.proposals.length);
    for (let i = 0; i < r.proposals.length; i++) for (let j = i + 1; j < r.proposals.length; j++) assert.ok(A.difference(r.proposals[i], r.proposals[j]) >= A.DIFFERENT);
  }
});

test('windows: none, some or many; the living room and the bedrooms have them, a bathroom never; doors for bedrooms and bathrooms only', () => {
  const homes = (windows, more) => { const r = A.generate(ask(12, 8, 2, 1, Object.assign({ seed: 2, windows }, more))); assert.ok(r.ok); return r.proposals; }, list = (p) => P.Windows.parse((p.project.finish || {}).windows).list;
  assert.ok(homes('none').every((p) => list(p).length === 0)); const total = (h) => h.reduce((n, p) => n + list(p).length, 0) / h.length, some = homes('some'), many = homes('many');
  assert.ok(total(some) >= 1.5 && total(many) > total(some), total(some) + ' then ' + total(many)); assert.deepEqual(homes(undefined).map((p) => p.project.finish.windows), some.map((p) => p.project.finish.windows), 'some, unless told otherwise');
  for (const p of some.concat(many)) {
    const inside = (o) => { const x = { f: o.at, b: o.at, l: -5.8, r: 5.8 }[o.wall], y = { f: 0.2, b: 7.8, l: o.at, r: o.at }[o.wall]; return p.rooms.filter((r) => r.type !== 'living').find((r) => x > r.x0 && x < r.x1 && y > r.y0 && y < r.y1); };
    for (const o of list(p)) { const r = inside(o); assert.ok(!r || /main|bedroom/.test(r.type), 'a window of ' + (r && r.name)); }
    const doc = P.expand(p.project), size = P.roomOf(doc); let wet = 0;
    for (const w of doc.walls) w.openings.forEach((o) => { if (!o.door) return; const L = P.wallLength(w), m = o.at + o.width / 2, ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L, near = p.rooms.filter((r) => r.type !== 'living' && [0.5, -0.5].some((n) => { const x = w.x1 + ux * m - uy * n, y = w.y1 + uy * m + ux * n; return x > r.x0 && x < r.x1 && y > r.y0 && y < r.y1; }));
      assert.ok(near.some((r) => /main|bedroom|bathroom|ensuite|toilet/.test(r.type))); if (near.some((r) => /bath|ensuite|toilet/.test(r.type))) { wet++; assert.match(o.door.model, /bath|white|slim/); } });
    assert.ok(size && wet <= 2);
  }
  assert.match(A.generate(ask(12, 8, 2, 1, { windows: 'lots' })).problem, /none, some or many/);
  assert.ok(homes('some', { doors: false }).every((p) => !p.project.doors), 'no door when none is wanted');
});

test('A.check sees a window behind furniture, one the game refuses, and a door that cannot open', () => {
  const p = A.generate(ask(12, 8, 2, 1, { seed: 2, windows: 'none' })).proposals[0], codes = (q) => A.check(q, {}).map((f) => f.code), copy = () => JSON.parse(JSON.stringify(p.project)); assert.deepEqual(codes(copy()), []);
  const doc = P.expand(p.project), size = P.roomOf(doc), far = copy(); far.finish.windows = 'b5.90wn'; assert.ok(codes(far).includes('window'));
  let hidden = 0; for (let at = -5; at <= 5; at += 0.5) { const q = copy(); q.finish.windows = 'b' + at.toFixed(2) + 'g1n'; if (codes(q).includes('window')) hidden++; } assert.ok(hidden > 0, 'something stands along the back wall');
  const row = p.project.doors[0], w = doc.walls[row[0] - 1], o = w.openings[row[1] - 1], d = P.Doors.place(w, P.wallBuilt(w, size).openings[row[1] - 1], o.door), q = copy(), t = (d.closed + d.opened[0]) / 2;
  q.models.push('prop_am_chair_modern_12a'); q.items.push([q.models.length, P.r2(d.hinge[0] + Math.cos(t) * 0.7), P.r2(d.hinge[1] + Math.sin(t) * 0.7), 0, 0, 0]); assert.ok(codes(q).includes('leaf'), codes(q).join());
});

test('keeping the finishes keeps the materials, not the windows of the other home', () => {
  const p = A.generate(ask(12, 8, 2, 1, { seed: 2, windows: 'some' })).proposals[0]; p.project.finish.walls = 'sage'; const r = A.regenerate(p, { lock: ['finish'], seed: 9 }); assert.ok(r.ok);
  for (const h of r.proposals) { assert.equal(h.project.finish.walls, 'sage'); assert.equal(h.weight, P.weight(P.expand(h.project))); const doc = P.expand(h.project), list = P.Windows.parse(h.project.finish.windows).list, s = P.roomOf(doc); assert.deepEqual(P.Windows.covered(list, doc.items, defOf, { x0: -s.w / 2, x1: s.w / 2, y0: 0, y1: s.d }, 0), []); }
});

test('impossible or wrong requests are answered in plain English', () => {
  const say = (q) => { const r = A.generate(q); assert.equal(r.ok, false, JSON.stringify(q)); assert.equal(r.proposals.length, 0); return r.problem; };
  assert.match(say(ask(4, 4, 3, 2)), /3 bedrooms, 2 bathrooms.*4 x 4 m \(16 m2\).*smallest home.*around \d+/);
  assert.match(say(ask(14, 14, 4, 2)), /too large or too long: \d.* takes them/);
  assert.match(say(ask(2, 6, 0, 1)), /3 to 25 m/);
  assert.match(say(ask(8, 7, 5, 1)), /0 to 4 bedrooms/);
  assert.match(say(ask(8, 7, 1, 3)), /1 or 2 bathrooms/);
  assert.match(say(ask(8, 7, 1, 1, { style: 'baroque' })), /Unknown style.*modern/);
  assert.match(say(ask(8, 7, 1, 1, { kitchen: 'outside' })), /open.*closed/);
  assert.match(say(ask(8, 7, 1, 1, { density: 'full' })), /minimal, standard or detailed/);
  assert.match(say(ask(8, 7, 1, 1, { budget: -5 })), /positive/);
  assert.match(say(ask(8, 7, 1, 1, { budget: 200000 })), /home alone costs \$410,000/);
  assert.match(say(ask(8, 7, 1, 1, { budget: 412000 })), /[Oo]ver budget/);
  assert.match(say({ width: 8, bedrooms: 1 }), /both the width and the depth/);
  assert.match(say({ bedrooms: 1 }), /surface/);
  assert.match(say({ surface: 5000 }), /9 to 625/);
  assert.equal(A.generate().ok, false);
});

test('a size off the half metre is brought down to it and said; a surface gives homes of about that surface', () => {
  const r = A.generate(ask(9.3, 8.2, 1, 1));
  assert.match(r.notes.join(' '), /9.3 x 8.2 m became 9 x 8 m/);
  assert.ok(r.proposals.every((p) => p.request.width === 9 && p.request.depth === 8));
  const s = A.generate({ surface: 75, bedrooms: 1, bathrooms: 1 });
  assert.ok(s.ok && s.proposals.every((p) => Math.abs(p.request.width * p.request.depth - 75) <= 4));
});

test('density and budget: more objects when detailed, less spent when money is short', () => {
  const of = (more) => A.generate(ask(10, 8, 2, 1, Object.assign({ seed: 9, count: 1 }, more))).proposals[0];
  const few = of({ density: 'minimal' }), some = of({ density: 'standard' }), many = of({ density: 'detailed' });
  assert.ok(few.objects < some.objects && some.objects < many.objects, [few.objects, some.objects, many.objects].join());
  const tight = of({ density: 'detailed', furnitureBudget: many.cost.furniture - 4000 });
  assert.ok(tight.cost.furniture <= many.cost.furniture - 4000);
  assert.match(tight.notes.join(' '), /extras were left out.*budget/);
  assert.equal(few.cost.home, 585000);
  assert.equal(few.cost.total, few.cost.home + few.cost.furniture);
});

test('regenerate: a locked room and the layout stay, the rest changes; edits of the player in a locked room are kept', () => {
  const base = A.generate(ask(12, 9, 2, 1, { style: 'coastal', seed: 3 })).proposals[0];
  const inRoom = (p, name) => p.rooms.find((r) => r.name === name).items.map((n) => { const i = p.project.items[n]; return [p.project.models[i[0] - 1]].concat(i.slice(1)).join(); }).sort();
  const r = A.regenerate(base, { seed: 77, lock: ['Main bedroom'] });
  assert.ok(r.ok && r.proposals.length >= 2, r.problem);
  for (const p of r.proposals) {
    verify(p, p.request, 'locked');
    assert.deepEqual(p.project.walls, base.project.walls);
    assert.deepEqual(inRoom(p, 'Main bedroom'), inRoom(base, 'Main bedroom'));
    assert.notDeepEqual(p.project.items, base.project.items);
  }
  // the player took a lamp away in the living side and locks it
  const doc = P.expand(base.project), living = base.rooms.find((x) => x.type === 'living'), gone = living.items.find((n) => /vase|rug|light/.test(doc.items[n].model));
  doc.items.splice(gone, 1);
  const own = A.regenerate(base, { seed: 5, lock: [living.name, 'finish'] }, P.pack(doc));
  assert.ok(own.ok, own.problem);
  assert.equal(own.proposals[0].rooms.find((x) => x.type === 'living').items.length, living.items.length - 1);
  assert.deepEqual(own.proposals[0].project.finish, base.project.finish);
  // the layout alone, then nothing locked, then nonsense
  assert.deepEqual(A.regenerate(base, { lock: ['layout'] }).proposals[0].project.walls, base.project.walls);
  assert.notDeepEqual(A.regenerate(base, {}).proposals[0].project, base.project);
  const finish = A.regenerate(base, { lock: ['finish'], style: 'industrial' });
  assert.ok(finish.proposals.every((p) => ['walls', 'floor', 'ceiling', 'light'].every((k) => p.project.finish[k] === base.project.finish[k])));
  assert.match(A.regenerate(base, { lock: ['Ballroom'] }).problem, /no room called Ballroom/);
  assert.match(A.regenerate(base, { lock: ['layout'], bedrooms: 3 }).problem, /cannot change/);
  // a proposal can be stored as JSON and taken up later
  assert.deepEqual(A.regenerate(JSON.parse(JSON.stringify(base)), { seed: 77, lock: ['Main bedroom'] }), r);
});

test('compare puts areas, objects, cost and the longest walk side by side', () => {
  const list = A.generate(ask(12, 9, 2, 2, { seed: 4 })).proposals, c = A.compare(list);
  assert.equal(c.titles.length, list.length);
  assert.ok(c.rooms.some((r) => r.name === 'Main bedroom' && r.areas.every((v) => v > 9)));
  assert.ok(c.rooms.every((r) => r.areas.length === list.length));
  list.forEach((p, i) => {
    assert.equal(c.objects[i], p.project.items.length);
    const total = p.rooms.reduce((t, r) => t + r.area, 0);
    assert.ok(total > 12 * 9 * 0.85 && total <= 12 * 9, 'areas add up: ' + total);
    assert.ok(c.longestWalk[i] >= 4 && c.longestWalk[i] < 30, 'walk ' + c.longestWalk[i]);
  });
  assert.equal(c.total[c.best.cheapest], Math.min(...c.total));
});

test('the check finds the faults put into a good home', () => {
  const p = A.generate(ask(10, 8, 2, 1, { seed: 6 })).proposals[0], codes = (change) => { const d = P.expand(p.project); change(d); return new Set(A.check(P.pack(d), p.request).map((f) => f.code)); };
  assert.equal(A.check(p.project, p.request).length, 0);
  const item = (d, re) => d.items.find((i) => re.test(i.model));
  assert.ok(codes((d) => { item(d, /_bed_/).x += 30; }).has('outside'));
  assert.ok(codes((d) => { const b = item(d, /fridge/); d.items.push(Object.assign({}, b, { id: 9e6, x: b.x + 0.1 })); }).has('overlap'));
  assert.ok(codes((d) => { const w = d.walls.find((v) => v.openings.length), o = w.openings[0], L = P.wallLength(w), m = (o.at + o.width / 2) / L; Object.assign(item(d, /_bed_/), { x: w.x1 + (w.x2 - w.x1) * m, y: w.y1 + (w.y2 - w.y1) * m }); }).has('door'));
  assert.ok(codes((d) => { for (const w of d.walls) w.openings = []; }).has('walk'));
  assert.ok(codes((d) => { const s = item(d, /sofa/); for (let k = 0; k < 200; k++) d.items.push(Object.assign({}, s, { id: 9e6 + k })); }).has('weight'));
});

test('every model used is in the checked selection of the catalogue and was seen in the game', () => {
  const list = A.models();
  assert.ok(list.length > 50);
  for (const m of list) assert.ok(global.VCL_PREMIUM.models[m] && global.VCL_PREMIUM.models[m].level === 'game' && defOf(m), m);
  const ids = (k) => new Set(global.VCL_FINISHES[k].filter((f) => f.level === 'game').map((f) => f.id));
  const walls = ids('walls'), floors = ids('floors'), ceilings = ids('ceilings'), lights = ids('lights');
  for (const style of STYLES) for (const seed of [1, 2, 3]) for (const p of A.generate(ask(8, 7, 1, 1, { style, seed, count: 1 })).proposals) {
    const f = p.project.finish;
    assert.ok(walls.has(f.walls) && floors.has(f.floor) && ceilings.has(f.ceiling) && lights.has(f.light), style);
    for (const m of p.project.models) assert.ok(global.VCL_PREMIUM.models[m] && global.VCL_PREMIUM.models[m].level === 'game', m);
  }
});

test('a home with two of the same piece on one spot is refused', () => {
  const p = JSON.parse(JSON.stringify(P.Plans.make('one_bed', '', true))); assert.ok(!A.check(p).some((b) => b.code === 'twin'));
  p.items.push(p.items[0].slice()); assert.equal(A.check(p).filter((b) => b.code === 'twin').length, 1);
});

console.log(passed + ' passed' + (process.exitCode ? ', some failed' : ', 0 failed') + ' (auto design)');
