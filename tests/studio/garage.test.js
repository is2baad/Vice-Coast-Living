// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The Garage Builder:  node tests/studio/garage.test.js
// First a garage as a project and as a file, then the editor on a stand-in page, then what is sent to the game.
'use strict';
const assert = require('node:assert/strict'), path = require('node:path');
const { openPage, walk, textOf, click, button, change, having, STUDIO, noop } = require('./page.js');
const js = (n) => require(path.join(STUDIO, 'js', n)), P = js('vcl-project.js'), E = js('edit.js'), Share = js('vcl-share.js'), GP = js('garage-plan.js'), D = js('garage-doc.js');
let passed = 0;
const jobs = [];
function test(name, fn) { jobs.push([name, fn]); }
const near = (a, b, tol, what) => assert.ok(Math.abs(a - b) <= (tol || 0.0101), (what || '') + ' ' + a + ' is not ' + b), again = (v) => JSON.parse(JSON.stringify(v));

// ---- the project and the file ------------------------------------------------------------------------------------------------
test('every start and every ready-made plan is a project that opens, passes the checks of the game and is written the same again', () => {
  const all = D.START.map((s) => D.start(s.id)).concat(GP.presets().map(D.preset));
  assert.equal(all.length, 15);
  for (const p of all) {
    assert.deepEqual(P.check(p), { ok: true }, p.property.name); assert.equal(p.version, 3);
    const doc = D.open(again(p)); assert.deepEqual(GP.check(D.plan(doc)).list, [], p.property.name);
    assert.equal(JSON.stringify(D.pack(D.open(D.pack(doc)))), JSON.stringify(D.pack(doc))); assert.match(D.picture(p), /^<svg .*<\/svg>$/s);
  }
});
test('a home without a parking is written as before, byte for byte', () => {
  for (const { id } of P.Plans.list()) {
    const p = P.Plans.make(id, '', true), t = JSON.stringify(p); assert.ok(!('parking' in p) && p.version <= 2);
    assert.equal(JSON.stringify(D.pack(D.open(again(p)))), JSON.stringify(E.pack(E.open(again(p))))); assert.equal(Share.wrap(p, {}).share.version, 1); assert.equal(JSON.stringify(p), t);
  }
});
test('a .vcl file: a garage and a home with its parking say version 2, an older Studio reads "newer"', () => {
  const home = D.open(P.Plans.make('loft', '', true)); D.join(home, D.open(D.preset('compact4')));
  for (const p of [D.preset('modern8'), D.pack(home)]) {
    const s = Share.wrap(p, {}).share, back = Share.parse(JSON.stringify(s));
    assert.equal(s.version, 2); assert.equal(back.ok, true); assert.deepEqual(D.pack(D.open(back.share.project)), D.pack(D.open(p)));
  }
  assert.equal(P.check({ format: 'vcl-project', version: 3, property: { id: 'free' }, models: [], items: [] }).code, 'newer', 'a version 3 that holds no garage is not ours');
});
test('a home and its parking keep all of their decoration, also what the game does not build', () => {
  const g = D.open(D.preset('collector10')), home = D.open(P.Plans.make('studio', '', true)), n = home.items.length;
  g.items.push(Object.assign({}, g.items[0], { model: 'prop_am_sofa_07a_3s', x: 3, y: 9 })); assert.equal(D.left(g), 1); assert.equal(D.plan(g).items.length, 1);
  assert.equal(D.open(again(D.pack(g))).items.length, 2);
  D.join(home, g); const p = again(D.pack(home)); assert.deepEqual(P.check(p), { ok: true }); assert.equal(p.items.length, n);
  const back = D.open(p); assert.equal(back.items.length, n); assert.deepEqual(back.below.items.map((i) => i.model), ['prop_am_ld_car_turntable_01a', 'prop_am_sofa_07a_3s']); assert.equal(back.below.above, back);
  assert.ok(!('parking' in D.pack(D.split(back))) && !('below' in D.pack(back)), 'taken away, nothing of it stays');
});
test('a piece stands as high in the plan of the game as in the Studio', () => {
  const g = D.open(D.preset('double2')), key = 'extinguisher', low = 'jack';
  for (const k of [key, low]) g.items.push({ id: 90 + g.items.length, model: GP.modelOf(k), x: 1, y: 5, z: 1.2, angle: 30 });
  const p = GP.decode(GP.encode(D.plan(g))); assert.deepEqual(p.items, [[key, 1, 5, 1.2, 30], [low, 1, 5, 1.2, 30]]); assert.equal(D.make(p).items[0][3], 1.2);
});
test('damaged garages are refused whole, with a sentence', () => {
  const p = D.preset('double2'), bad = (o) => P.check(Object.assign(again(p), o)).code;
  assert.equal(bad({ parking: p.parking.slice(0, -2) }), 'bad_parking'); assert.equal(bad({ parking: 5 }), 'bad_parking'); assert.equal(bad({ below: { models: ['a'], items: [[9, 0, 0, 0, 0]] } }), 'bad_parking'); assert.equal(bad({ below: 3 }), 'bad_parking'); assert.equal(bad({ version: 4 }), 'newer');
  assert.ok(P.MESSAGES.bad_parking);
});
test('the room round a place: the doors, the way out, the gate', () => {
  const p = GP.get('modern8'), b = p.bays[1], [l, r] = GP.doors(p, b); near(l, 0.8, 0.06); near(r, 0.8, 0.06); assert.ok(GP.lane(p, b).free >= 6 - 1e-9 || GP.lane(p, b).gate);
  p.pillars.push({ x: b.x + 1.35, y: b.y }); assert.ok(GP.doors(p, b)[1] < GP.DOOR); p.walls.push([b.x - 2, 9, b.x + 2, 9]); assert.ok(GP.lane(p, b).free < GP.LANE);
});

// ---- the editor -----------------------------------------------------------------------------------------------------------------
const page = openPage(), { V, S, byId, key, view } = page, G = V.garage, ctrl = { ctrlKey: true }, plan = () => S.doc.parking;
const open = (project) => { V.setMode('2d'); V.load(project); S.magnet = true; S.grid = false; S.gsel.clear(); };
const at = (x, y, more) => Object.assign({ button: 0, buttons: 1, pointerId: 1, clientX: 450 + (x - S.view.cx) * S.view.s, clientY: 300 - (y - S.view.cy) * S.view.s, preventDefault: noop, shiftKey: false, altKey: false }, more || {});
const L = () => byId.plan.listeners, tap = (x, y, more) => { L().pointerdown(at(x, y, more)); L().pointerup(at(x, y, more)); };
const drag = (a, b, more) => { L().pointerdown(at(...a, more)); for (let i = 1; i <= 4; i++) L().pointermove(at(a[0] + (b[0] - a[0]) * i / 4, a[1] + (b[1] - a[1]) * i / 4, more)); L().pointerup(at(...b, more)); };

test('the start page: five to create, the ten ready-made plans, each with its picture', () => {
  byId['btn-garage'].onclick(); const body = byId['dialog-body'], cards = having(body, 'pcard'), text = textOf(body);
  assert.equal(cards.length, 15); for (const n of ['Garages & Parking', 'Private Garage', 'Residential Parking', 'Underground Parking', 'Outdoor Parking', 'Workshop', 'Collector Garage']) assert.ok(text.includes(n), n);
  assert.equal(walk(body).filter((n) => n.tagName === 'IMG' && /^data:image\/svg/.test(n.attrs.src)).length, 15);
  click(button(cards[1], 'Create')); assert.equal(S.doc.property.id, 'garage'); assert.equal(plan().bays.length, 4); assert.equal(G.on(), true); assert.equal(byId['tool-space'].hidden, false); assert.equal(byId['tool-window'].hidden, true);
});
test('a place is put with the tool, beside the last one, with the next free number; undo takes it back', () => {
  open(D.start('underground')); const n = plan().bays.length; G.resize('w', 24);
  G.next.yaw = 0; key('p'); assert.equal(S.tool, 'g:bay'); tap(9, 13.9); assert.equal(plan().bays.length, n + 1); const b = plan().bays[n]; assert.equal(b.n, n + 1); assert.deepEqual([b.w, b.l, b.t], [2.6, 5.2, 'standard']); near(b.y + b.l / 2, plan().d, 0.02, 'against the wall');
  tap(9, 13.9); assert.equal(plan().bays.length, n + 1, 'a double click makes one'); key('v'); key('z', ctrl); assert.equal(plan().bays.length, n); key('y', ctrl); assert.equal(plan().bays.length, n + 1);
});
test('drag, turn, duplicate, repeat, renumber, delete', () => {
  open(D.start('underground')); G.resize('w', 30); const b0 = again(plan().bays[0]);
  drag([b0.x, b0.y], [b0.x - 5, b0.y]); const b1 = plan().bays[0]; near(b1.x, b0.x - 5, 0.2); assert.equal(b1.n, b0.n); assert.deepEqual([...S.gsel], ['bay:0']);
  key('r'); assert.equal(plan().bays[0].yaw, 90, 'to the left, as the furniture'); key('r'); key('r'); key('r'); assert.equal(plan().bays[0].yaw, 0);
  key('z', ctrl); key('z', ctrl); key('z', ctrl); key('z', ctrl); key('z', ctrl); assert.deepEqual(again(plan().bays[0]), b0, 'five steps back');
  const n = plan().bays.length, last = plan().bays[3]; G.pick(['bay:3']); key('d', ctrl); assert.equal(plan().bays.length, n + 1); const c = plan().bays[n]; near(c.x, last.x + 2.6); near(c.y, last.y); assert.equal(new Set(plan().bays.map((b) => b.n)).size, n + 1);
  G.renumber(); assert.deepEqual(plan().bays.map((b) => b.n).sort((p, q) => p - q), plan().bays.map((b, i) => i + 1)); const front = plan().bays.filter((b) => b.y < plan().d / 2).sort((p, q) => p.x - q.x); assert.deepEqual(front.map((b) => b.n), front.map((b, i) => i + 1));
  G.pick(['bay:0', 'bay:1']); key('Delete'); assert.equal(plan().bays.length, n - 1); assert.equal(S.gsel.size, 0);
});
test('types and sizes; a number that is taken is exchanged', () => {
  open(D.preset('double2')); G.pick(['bay:0']); click(button(byId.inspector, 'SUV')); assert.deepEqual([plan().bays[0].w, plan().bays[0].l, plan().bays[0].t], [3, 6, 'suv']);
  click(button(byId.inspector, 'Compact')); assert.deepEqual([plan().bays[0].w, plan().bays[0].l], [2.4, 4.8]); assert.ok(textOf(byId.inspector).includes('Doors, left') && textOf(byId.inspector).includes('Way out'));
  const inputs = walk(byId.inspector).filter((e) => e.tagName === 'INPUT'); change(inputs[0], '2'); assert.deepEqual(again(plan().bays.map((b) => b.n)), [2, 1]);
  change(walk(byId.inspector).filter((e) => e.tagName === 'INPUT')[1], '2.75'); assert.equal(plan().bays[0].t, 'custom'); assert.equal(plan().bays[0].w, 2.75);
});
test('gate, lift and stations stay in a wall, also when the room changes', () => {
  open(D.start('workshop')); for (const k of ['w', 'd']) G.resize(k, plan()[k] + 3); const p = plan();
  for (const q of [p.gate, p.lift, ...Object.values(p.kit)]) assert.ok(GP.edgeOf(p, q), JSON.stringify(q)); drag([p.lift.x, p.lift.y - 1], [p.w / 2 - 0.2, 6]); assert.equal(GP.edgeOf(plan(), plan().lift), 'right');
  for (const [part, x, y, want] of [['pillar', 0, 4, 'pillars'], ['lamp', 0, 5, 'lamps']]) { const n = (plan()[want] || []).length; S.tool = 'g:' + part; tap(x, y); key('v'); assert.equal(plan()[want].length, n + 1); }
});
test('the checks are the ones of the game and lead to the place', () => {
  open(D.preset('compact4')); assert.ok(textOf(byId.audit).includes('Ready for the game')); plan().walls = [[-7, 5.95, 7, 5.95]]; G.sync(); G.pick(['bay:0']); key('ArrowRight');
  assert.deepEqual(again(G.found().list), GP.check(again(D.plan(S.doc))).list); assert.equal(G.found().list.length, 4); const line = walk(byId.audit).find((n) => n.tagName === 'A' && String(n.textContent).startsWith('A car cannot reach place 2')); assert.ok(line); click(line); assert.deepEqual([...S.gsel], ['bay:1']);
});
test('more than a plan can say is not drawn: nothing is lost, nothing unreadable is saved', () => {
  open(D.start('underground')); for (let i = 0; i < 60; i++) G.put('pillar', -7 + (i % 15), 5 + Math.floor(i / 15), {}); assert.ok(plan().pillars.length <= GP.LIMITS.pillars);
  for (let i = 0; i < 6; i++) { G.pick(plan().bays.map((b, k) => 'bay:' + k)); G.copies(1, 1); } assert.ok(plan().bays.length <= GP.LIMITS.bays); assert.ok(P.check(D.pack(S.doc)).ok);
  G.pick(['bay:0']); for (let i = 0; i < 80; i++) G.copies(1, 1); assert.ok(P.check(D.pack(S.doc)).ok);
});
test('a place too short for an ordinary saloon is said, and is not refused', () => {
  open(D.preset('double2')); const said = () => walk(byId.audit).find((n) => n.attrs && n.attrs['data-code'] === 'small'); assert.equal(said(), undefined, 'a standard place takes one');
  G.pick(['bay:0']); click(button(byId.inspector, 'Compact')); assert.ok(textOf(said()).includes('Small cars only')); assert.ok(textOf(byId.inspector).includes('small cars only')); assert.equal(G.found().ok, true); assert.ok(textOf(byId.audit).includes('Ready for the game'));
  assert.deepEqual([[4.8, 2.4], [5.15, 2.6], [5.16, 2.6], [5.2, 2.2]].map(([l, w]) => GP.small({ l, w })), [true, true, false, true]);
});
test('decoration the game builds: known sizes, on the floor or on a wall, in the text of the plan', () => {
  open(D.preset('double2')); const chips = walk(byId['garage-parts']).filter((n) => n.tagName === 'BUTTON');
  for (const name of Object.values(GP.DECOR)) { S.view.cx = 0; S.view.cy = 3 + S.doc.items.length * 0.2; click(chips.find((n) => n.textContent === name)); }
  assert.equal(S.doc.items.length, Object.keys(GP.DECOR).length); assert.equal(D.left(S.doc), 0); const p = GP.decode(GP.encode(D.plan(S.doc))), of = (k) => p.items.find((i) => i[0] === k);
  assert.equal(of('chest')[3], 0, 'on the floor'); assert.equal(of('mirror')[3], 2.45, 'on a wall'); assert.ok(Math.min(3.72 - Math.abs(of('mirror')[1]), of('mirror')[2]) < 0.1); near(GP.piece(GP.modelOf('turntable')).max[0], 3.305, 1e-9);
});
test('equipment to buy: each against a wall that is free, none on another, and the plan still passes the checks of the game', () => {
  for (const [id, most] of [['luxury12', 5], ['modern8', 5], ['double2', 2]]) {
    open(D.preset(id)); S.view.cx = 0; S.view.cy = S.doc.parking.d / 2; const had = S.doc.items.length, names = Object.values(GP.GEAR).map((d) => d.name).slice(0, most);
    for (const name of names) click(walk(byId['garage-parts']).filter((n) => n.tagName === 'BUTTON').find((n) => n.textContent === name));
    const mine = S.doc.items.slice(had).map((i) => { const e = GP.piece(i.model) || {}, b = P.footprint({ min: e.min, max: e.max }, i); return { x: b.x, y: b.y, hx: b.hx, hy: b.hy, a: i.angle || 0 }; });
    assert.equal(mine.length, names.length, id);
    const p = plan(), taken = p.bays.map(GP.bayBox).concat((p.pillars || []).map(GP.pillarBox), Object.values(p.kit || {}).filter(Boolean).map(GP.kitBox), GP.dressing(p).flatMap((c) => c.units.map((u) => GP.beside(u, 0, u.d / 2, u.w, u.d))));
    mine.forEach((b, i) => {
      assert.ok(GP.inside(p, b, 0.02), id + ' ' + names[i] + ' in the room'); assert.ok(!taken.some((t) => GP.overlap(b, t)), id + ' ' + names[i] + ' on something of the plan');
      assert.ok(!mine.some((t, k) => k !== i && GP.overlap(b, t)), id + ' ' + names[i] + ' on another one');
    });
    assert.deepEqual(GP.check(D.plan(S.doc)).list, [], id);
  }
  assert.equal(GP.alongWall(plan(), 0, 3, 4, 4, []), null, 'no room: said, never put on a car');
});
test('a home gets a parking level, goes from one to the other, keeps both, loses it again', () => {
  V.load(P.Plans.make('loft', '', true)); const home = S.doc, n = home.items.length; assert.equal(G.on(), false); assert.equal(byId['tool-space'].hidden, true);
  G.addUnder(); click(button(having(byId['dialog-body'], 'pcard')[1], 'Create')); assert.equal(G.on(), true); assert.equal(S.doc.above, home); key('p'); tap(0, 1); key('v'); const places = plan().bays.length;
  G.go(home); assert.equal(G.on(), false); assert.equal(S.doc.items.length, n); const p = V.pack ? V.pack() : D.pack(S.doc); assert.equal(p.version, 3); assert.equal(GP.decode(p.parking).bays.length, places);
  G.go(home.below); key('z', ctrl); assert.equal(plan().bays.length, places - 1, 'each level has its own undo'); G.removeUnder(); assert.equal(S.doc, home); assert.ok(!('parking' in D.pack(S.doc)));
});
test('the 3D view gets the plan of a garage and nothing for a home', () => {
  const box = page.sandbox; V.load(P.blank('free', 'H', 8, 6, 2.8)); V.setMode('air'); assert.equal(view.api.extra(box.THREE), null); assert.equal(G.view.look(), null); open(D.preset('hotel20')); assert.ok(G.view.look()); assert.deepEqual(view.api.look(), G.view.look()); V.setMode('2d');
});

test('in 3D: every place, a car that fits in it, what stops a walk, few lamps that light, a start in the lane', () => {
  const box = { console: { warn: noop, error: console.error }, performance: { now: () => 0 } }; box.self = box.window = box.globalThis = box; const vm = require('node:vm'); vm.createContext(box);
  vm.runInContext(require('node:fs').readFileSync(path.join(STUDIO, 'lib', 'three.min.js'), 'utf8'), box); const View = js('garage-view.js');
  for (const p of GP.presets().map(GP.get)) {
    const v = View.build(box.THREE, p, { cars: 'all', lamps: true, chosen: new Set(['bay:0']) }), parts = v.hits.map((h) => h.userData.pick.part); let meshes = 0;
    v.group.traverse((n) => { if (n.isMesh) meshes++; for (const c of ['x', 'y', 'z']) assert.ok(Number.isFinite(n.position[c]), p.id); });
    p.bays.forEach((b, i) => { assert.ok(parts.includes('bay:' + i)); const c = View.CARS[View.carOf(b)]; assert.ok(c.l < b.l && c.w < b.w, p.id + ' ' + b.n); });
    for (const k of ['gate', 'lift']) assert.ok(parts.includes(k)); assert.ok(meshes > 20 && v.lights > 0 && v.lights <= 6, p.id + ' ' + v.lights); assert.equal(v.stops.filter((s) => String(s.part).startsWith('bay:')).length, p.bays.length);
    assert.equal(v.stops.filter((s) => s.part === null).length, p.bays.some((b) => b.t === 'workshop') ? GP.dressing(p).reduce((n, c) => n + c.units.length, 0) : 0, p.id + ': the corner of a workshop place');
    assert.ok(Math.abs(v.from.x) < p.w / 2 && v.from.y > 0 && v.from.y < p.d);
    if (p.bays.some((b) => GP.overlap(GP.bayBox(b), { x: v.from.x, y: v.from.y, hx: 0.25, hy: 0.25, a: 0 }))) continue;             // one arrives in the place itself: js/view3d.js goes to the nearest free spot
    assert.ok(!v.stops.some((s) => GP.overlap({ x: v.from.x, y: v.from.y, hx: 0.25, hy: 0.25, a: 0 }, { x: s.x, y: s.y, hx: s.hx, hy: s.hy, a: s.a * 180 / Math.PI })), p.id + ': the walk starts free');
  }
});

test('the parking under a home is never sent as a home', async () => {
  const posts = []; page.sandbox.fetch = async (url, o) => { const body = o && o.method === 'POST' ? JSON.parse(o.body) : null; if (body) posts.push([url, body]); return { ok: true, status: 200, json: async () => (body ? { ok: true, items: 0 } : { ok: true, link: 2, running: false, rev: {}, projects: {}, waiting: [], mode: null, parkings: {} }) }; };
  V.load(P.blank('free', 'Plan', 8, 8, 2.8)); const home = S.doc; G.addUnder(); click(button(having(byId['dialog-body'], 'pcard')[1], 'Create')); assert.equal(G.on(), true);
  byId['btn-buildings'].onclick(); await null; assert.equal(S.doc, home, 'the doors of a building are about the home'); assert.ok(!('parking' in P.pack(home)) && !('below' in P.pack(home)) && P.pack(home).version < 3); assert.equal(posts.length, 0);
});

// ---- to the game ----------------------------------------------------------------------------------------------------------------
test('sent as the game expects it; nothing goes out while it runs, or when the plan is not right', async () => {
  const posts = []; let state = { ok: true, running: false, mode: 'real', parkings: { 'garage.1': { owned: true, places: 2, kind: 'private', name: 'Garage 1' }, pk_borough: { owned: false, places: 8, kind: 'residential', name: 'The Borough' } }, plans: {}, waiting: {}, status: { 'garage.1': 'refused|fewer|2' } };
  page.sandbox.fetch = async (url, o) => { const body = o && o.method === 'POST' ? JSON.parse(o.body) : null; if (body) posts.push([url, body]); return { ok: true, status: 200, json: async () => (url === '/api/game' ? { ok: true, link: 2 } : body ? { ok: true, changed: true } : state) }; };
  open(D.preset('double2')); await G.send(); const list = byId['dialog-body']; assert.ok(textOf(list).includes('a place that is owned or holds a car would disappear (place 2)'));
  assert.equal(walk(list).filter((n) => n.tagName === 'BUTTON' && n.textContent === 'Send here').length, 1, 'only to what the player owns'); click(button(list, 'Send here')); for (let i = 0; i < 8; i++) await null;
  assert.deepEqual(posts, [['/api/parking', { target: 'garage.1', plan: GP.encode(D.plan(S.doc)) }]]); assert.equal(GP.check(GP.decode(posts[0][1].plan)).ok, true);
  state = Object.assign({}, state, { running: true }); await G.send(); assert.equal(button(byId['dialog-body'], 'Send here'), undefined); assert.equal(posts.length, 1);
  delete plan().lift; byId['dialog-body'].children = []; await G.send(); assert.equal(posts.length, 1);
});

(async () => {
  for (const [name, fn] of jobs) { try { await fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; } }
  console.log('garage: ' + passed + ' tests passed');
})();
