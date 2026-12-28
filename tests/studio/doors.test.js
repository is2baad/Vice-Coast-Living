// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The doors: how far they turn (against the game's own answers), on the plan, in the panel, in the 3D view, and the front
// door with its arrival zone:  node tests/studio/doors.test.js
'use strict';
const assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const T = require('./page.js'), compare = require('./door_angles.js'), { walk, textOf, click, button, having, change } = T;
const ROOT = path.join(__dirname, '..', '..'), P = require(path.join(ROOT, 'studio', 'js', 'vcl-project.js')), D = require(path.join(ROOT, 'studio', 'js', 'doors.js'));
let passed = 0;
function test(name, fn) { try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; } }
const near = (a, b, tol, what) => assert.ok(Math.abs(a - b) <= (tol || 1e-6), (what || '') + ' ' + a + ' is not ' + b);
const core = (name) => fs.readFileSync(path.join(ROOT, 'core', name + '.luau'), 'utf8').replace(/--[^\n]*/g, '');

// A room of 12 x 8 m with a partition along x = 0 and one opening of 1.2 m, 3 m from the front wall: the hinge of a door
// on the "start side" is at about (0, 3.05); "in" is towards x < 0. Box: a piece of 1 x 1 m, 1 m high.
const DEFS = { box: { name: 'Box', min: [-0.5, -0.5, 0], max: [0.5, 0.5, 1] }, rug: { name: 'Rug', min: [-1, -1, 0], max: [1, 1, 0.02] }, lamp: { name: 'Lamp', min: [-0.5, -0.5, 0], max: [0.5, 0.5, 0.3] } }, defOf = (m) => DEFS[m] || null;
function home(door, items, more) {
  const doc = P.expand(P.blank('free', 'T', 12, 8, 2.8));
  doc.walls = [{ id: 90, x1: 0, y1: 0, x2: 0, y2: 8, z: 0, style: 'a', openings: [{ at: 3, width: 1.2, door: Object.assign({ model: 'oak', hinge: 'left', swing: 'in', open: false }, door) }] }].concat(more || []);
  doc.items = (items || []).map(([model, x, y, o], i) => Object.assign({ id: i + 1, model, x, y, z: 0, angle: 0, flags: 0 }, o));
  return doc;
}
const at = (doc) => D.measure(doc, doc.walls[0], 0, defOf);

// ---- 1. the rules -------------------------------------------------------------------------------------------------
test('the angles are those of the game: same leaves, same hinges, same stops on the homes its own code answered for', () => {
  const r = compare(JSON.parse(fs.readFileSync(path.join(__dirname, 'door-vectors.json'), 'utf8')));
  assert.deepEqual(r.wrong, []); assert.ok(r.doors > 80 && r.limited > 40 && r.refused > 10, JSON.stringify(r));
});
test('the numbers of the rules and the leaves are those written in the game module now', () => {
  const text = core('vcl_inner_doors'), num = (name) => { const m = new RegExp('\\b(?:D\\.)?' + name + '\\s*=\\s*(math\\.rad\\()?([\\d.]+)').exec(text); assert.ok(m, name); return m[1] ? +m[2] * Math.PI / 180 : +m[2]; };
  const R = D.RULES;
  for (const [mine, theirs] of [['TIME', 'TIME'], ['LEAST', 'LEAST'], ['STEP', 'STEP'], ['LIFT', 'LIFT'], ['LARGEST', 'LARGEST']]) near(R[mine], num(theirs), 1e-9, mine);
  assert.match(text, /WIDE\s*=\s*(math\.pi|pi)\s*\/\s*2/);
  for (const m of P.Doors.MODELS) { const row = text.split('\n').find((l) => l.includes('id = "' + m.id + '"')); assert.ok(row, m.id); near(m.half, +/half\s*=\s*([\d.]+)/.exec(row)[1], 1e-9, m.id); assert.ok(row.includes(m.leaf)); }
});
test('a door alone turns by 90 degrees; a piece, a wall or another partition stops it, and is named', () => {
  const free = at(home()); near(free.free.in, Math.PI / 2); assert.deepEqual([free.way, free.usable, free.by.in.length, free.turn], ['in', true, 0, 1]);
  const doc = home({}, [['box', -1.25, 2.7]]), d = at(doc), deg = D.deg(d.free.in); assert.ok(deg < 90 && deg > 0, String(deg)); assert.deepEqual(D.names(d.by.in, doc, defOf), ['Box']); assert.match(D.say(d, doc, defOf), new RegExp('opens ' + deg + '° of 90°, stopped by Box'));
  assert.equal(D.deg(at(home({}, [['rug', -1, 3]])).free.in), 90, 'a rug is under the leaf'); assert.equal(D.deg(at(home({}, [['box', -1.25, 3.35, { flags: P.FLAG.GHOST }]])).free.in), 90, 'no collision'); assert.equal(D.deg(at(home({}, [['nobody', -0.8, 3.2]])).free.in), 90, 'unknown piece');
  const second = { id: 91, x1: -6, y1: 3.6, x2: -0.2, y2: 3.6, z: 0, style: 'a', openings: [] }, two = home({}, [], [second]), t = at(two); assert.equal(t.usable, false); assert.equal(t.by.in[0].wall, 91); assert.match(D.say(t, two, defOf), /stopped by another partition.*leaves this door out: it needs 60°/);
  const wall = P.expand(P.blank('free', 'T', 12, 8, 2.8)); wall.walls = [{ id: 1, x1: -6, y1: 0.8, x2: 6, y2: 0.8, z: 0, style: 'a', openings: [{ at: 5, width: 1.2, door: { model: 'oak', hinge: 'left', swing: 'out', open: false } }] }]; wall.items = [];
  const w = D.measure(wall, wall.walls[0], 0, defOf); assert.deepEqual(D.names(w.by.out, wall, defOf), ['the front wall']); assert.equal(D.measure(home({ model: 'wide' }), home({ model: 'wide' }).walls[0], 0, defOf).code, 'too_large');
});
test('both ways: each side has its angle; it opens to the side it can, away from who opens it when both work', () => {
  const both = at(home({ swing: 'both' })); assert.deepEqual(both.sides, ['in', 'out']); near(D.openAngle(both, [-2, 3.5]), -Math.PI / 2, 1e-6, 'from the left, to the right'); near(D.openAngle(both, [2, 3.5]), Math.PI / 2);
  const one = at(home({ swing: 'both' }, [['box', -0.75, 3.7]])); assert.ok(one.free.in < D.RULES.LEAST); assert.equal(one.way, 'out'); near(D.openAngle(one, [2, 3.5]), -Math.PI / 2, 1e-6, 'the only way'); assert.equal(D.openAngle(at(home({}, [['box', -0.75, 3.7]]))), 0, 'a door left out does not open');
  const doc = home({}, [['box', -0.75, 3.7]]), ways = D.ways(doc, doc.walls[0], 0, 'oak', defOf); assert.ok(ways.length && ways.every((q) => q.swing === 'out' || q.angle >= D.RULES.LEAST)); assert.equal(ways[0].swing, 'out');
});

// ---- 2. the plan and the panel ------------------------------------------------------------------------------------
const page = T.openPage(), { V, S, byId } = page, canvas = byId.plan, ctx = canvas.getContext('2d');
canvas._w = 900; canvas._h = 600;
const table = V.catalog.entries.find((e) => e.cat === 'living' && Math.abs(e.min[2]) < 0.05 && e.max[2] > 0.5 && e.max[2] < 1.2 && e.max[0] - e.min[0] > 0.8 && e.max[0] - e.min[0] < 2 && e.max[1] - e.min[1] > 0.5);
const load = (more) => { V.load(Object.assign(page.P.blank('free', 'Try', 12, 8, 2.8), more)); S.magnet = false; S.osel = null; };
const WALL = [[2, 0, 2, 8, 0, 'a', 3, 1.2]], withDoor = (door, more) => load(Object.assign({ version: 2, walls: WALL, doors: [[1, 1, 'oak', ...(door || ['left', 'in', 0])]] }, more));
const put = (x, y) => { V.addItems([{ model: table.models[0], x: x - (table.min[0] + table.max[0]) / 2, y: y - (table.min[1] + table.max[1]) / 2, z: -table.min[2], angle: 0, flags: 0 }]); S.sel.clear(); };
const show = () => { S.sel.clear(); S.wsel = S.doc.walls[0].id; V.showAll(); };
// the arcs of a drawing: [radius in metres, colour]
const drawn = () => { const out = [], was = ctx.arc; let last = null; ctx.arc = (x, y, r, a, b) => { last = [r / S.view.s, a, b]; }; const stroke = ctx.stroke; ctx.stroke = () => { if (last) out.push({ r: last[0], turn: Math.abs(last[2] - last[1]), colour: ctx.strokeStyle }); last = null; }; V.showAll(); ctx.arc = was; ctx.stroke = stroke; return out.filter((q) => Math.abs(q.r - 1.1) < 0.01 && q.turn < 2); };

test('the plan: a quarter circle for a free door, two for "both ways", the part that is stopped in the warning colour', () => {
  load({ version: 2, walls: WALL }); assert.equal(drawn().length, 1, 'only the arc of the front door');
  withDoor(); let a = drawn(); assert.equal(a.length, 2); near(a[0].turn, Math.PI / 2, 1e-6);
  withDoor(['left', 'both', 0]); a = drawn(); assert.equal(a.length, 3); const colour = a[0].colour;
  withDoor(); put(0.7, 3.3); a = drawn(); const d = V.doors.plan.list[0].d; assert.ok(d.free.in < d.wide, 'the piece is in the way'); assert.equal(a.length, 3); near(a[0].turn + a[1].turn, Math.PI / 2, 1e-6); near(a[0].turn, d.free.in, 1e-6); assert.equal(a[0].colour, colour); assert.notEqual(a[1].colour, colour);
});
test('the tooltip: over the arc, the angle and what stops the door; nothing elsewhere', () => {
  withDoor(); V.showAll();   assert.match(V.doors.tip(1.6, 3.4), /^.+: opens 90°\.$/); assert.equal(V.doors.tip(2.5, 3.4), '', 'the side it does not open to'); assert.equal(V.doors.tip(-3, 6), ''); assert.match(V.doors.tip(0, 0.5), /^Front door: opens 78°/);
  put(0.7, 3.3); V.showAll(); assert.ok(V.doors.tip(1.7, 3.2).includes('stopped by ' + table.name));
});
test('the panel: a picture for each leaf, sizes, the angle, what blocks it (a click shows it); what is too large cannot be taken', () => {
  withDoor(); show(); const tiles = () => having(byId.inspector, 'door-tile'); assert.equal(tiles().length, P.Doors.MODELS.length);
  const on = tiles().filter((t) => t.className.includes(' on')); assert.equal(on.length, 1); assert.equal(on[0].attrs['data-door'], 'oak'); assert.ok(textOf(on[0]).includes('110 × 220 cm')); assert.ok(walk(on[0]).some((n) => n.tagName === 'IMG' && /^data:image\/svg/.test(n.attrs.src)));
  const no = tiles().filter((t) => t.className.includes(' no')); assert.ok(no.some((t) => t.attrs['data-door'] === 'wide')); assert.ok(no.every((t) => /too large/.test(t.attrs.title))); click(no[0]); assert.equal(S.doc.walls[0].openings[0].door.model, 'oak');
  click(tiles().find((t) => t.attrs['data-door'] === 'white')); assert.equal(S.doc.walls[0].openings[0].door.model, 'white'); page.key('z', { ctrlKey: true }); show();
  assert.ok(textOf(byId.inspector).includes('Turns by 90°')); assert.ok(textOf(having(byId.inspector, 'door-size')[0]).includes('110 cm wide, 220 cm high'));
  put(0.7, 3.3); show(); const line = having(byId.inspector, 'door-turn')[0]; assert.ok(textOf(line).includes('stopped by ' + table.name)); click(walk(line).find((n) => n.tagName === 'A')); assert.deepEqual([...S.sel], [S.doc.items[0].id]);
});
test('a door the game would leave out: said, and hung where it turns in one click', () => {
  withDoor(); put(1.2, 3.7); show(); const d = V.doors.plan.list[0].d; assert.equal(d.usable, false); assert.equal(having(byId.inspector, 'door-out').length, 1);
  assert.ok(textOf(byId.audit).includes('Doors left out by the game 1 (show)')); click(having(byId.inspector, 'door-fix')[0]); V.showAll(); assert.equal(V.doors.plan.list[0].d.usable, true); assert.ok(!textOf(byId.audit).includes('Doors left out'));
  page.key('z', { ctrlKey: true }); assert.equal(S.doc.walls[0].openings[0].door.swing, 'in');
});
test('two openings: the pictures are for the one chosen', () => {
  load({ version: 2, walls: [[2, 0, 2, 8, 0, 'a', 1.5, 1.2, 5, 1.2]] }); show(); assert.equal(having(byId.inspector, 'door-tiles').length, 0); const ask = having(byId.inspector, 'door-choose'); assert.equal(ask.length, 2); click(ask[1]); assert.equal(having(byId.inspector, 'door-tiles').length, 1);
  click(having(byId.inspector, 'door-tile').find((t) => t.attrs['data-door'] === 'oak')); assert.equal(S.doc.walls[0].openings.map((o) => !!o.door).join(), 'false,true');
});
test('the project keeps its format: nothing of the drawing or of the 3D view is written', () => {
  withDoor(['right', 'both', 1]); const before = JSON.stringify(page.P.pack(S.doc)); V.showAll(); show(); V.doors.tryDoors(null); assert.equal(JSON.stringify(page.P.pack(S.doc)), before); assert.deepEqual(JSON.parse(before).doors, [[1, 1, 'oak', 'right', 'both', 1]]);
  assert.deepEqual(page.view.calls.filter((c) => c[0] === 'doors').pop(), ['doors', null]); click(having(byId.inspector, 'door-try')[0]); assert.deepEqual(page.view.calls.filter((c) => c[0] === 'doors').pop(), ['doors', S.doc.walls[0].id + '/0']); assert.equal(typeof byId['vo-doors'].onclick, 'function'); byId['view-2d'].onclick ? byId['view-2d'].onclick() : click(byId['view-2d']);
});

// ---- 3. the entrance ----------------------------------------------------------------------------------------------
test('the front door: the place of the game module, clear at first; furniture and partitions in the zone or the arc are told', () => {
  const text = core('vcl_shell'), F = D.FRONT; assert.match(text, /Shell\.world\(ax, at or 0, 1\.2,/); near(F.arrival, 1.2); near(F.w, +/Shell\.DOOR = \{[^}]*w = ([\d.]+)/.exec(text)[1]); assert.match(text, /Shell\.DOOR\.leaf, -Shell\.DOOR\.w \/ 2, 0\.03,/); near(F.across, -F.w / 2); near(F.deep, 0.03); near(F.zone.half, F.w / 2); near(F.zone.deep, F.arrival + P.WALK.RADIUS);
  const empty = P.expand(P.blank('free', 'T', 12, 8, 2.8)), f = (items, walls) => D.front(Object.assign({}, empty, { items: items.map(([model, x, y], i) => ({ id: i + 1, model, x, y, z: 0, angle: 0, flags: 0 })), walls: walls || [] }), defOf);
  const a = f([]); assert.equal(a.ok, true); near(a.free.in, 78 * Math.PI / 180, 1e-9); assert.match(core('vcl_entry'), /E\.SWING = \{.*\{ [\d.]+, 78 \} \}/); assert.deepEqual(a.arrival, [0, 1.2]);
  const b = f([['box', 0.2, 1.5]]); assert.equal(b.ok, false); assert.equal(b.inZone[0].item, 1); const side = f([['box', -1.3, 0.8]]); assert.equal(side.inZone.length, 0); assert.equal(f([['rug', 0, 1]]).ok, true); assert.equal(f([['box', 3, 1]]).ok, true);
  const arc = f([['lamp', 0, 1]]); assert.ok(arc.limited, 'a low piece stops the leaf'); assert.equal(arc.by.in[0].item, 1);
  const w = f([], [{ id: 7, x1: -3, y1: 1, x2: 3, y2: 1, z: 0, style: 'a', openings: [] }]); assert.ok(w.inZone.some((q) => q.wall === 7)); assert.ok(w.limited);
  assert.equal(D.front(Object.assign({}, empty, { zones: empty.zones.concat(Object.assign({}, empty.zones[0], { x: 20 })) }), defOf), null, 'not one room of its own');
});
test('the check: "clear", then what stands where one arrives, and a click shows it', () => {
  load(); assert.ok(textOf(byId.audit).includes('Arrival clear')); put(0, 1.2); const said = textOf(byId.audit); assert.ok(said.includes('In the arrival zone ' + table.name + ' (show)'), said); assert.ok(!said.includes('Arrival clear'));
  const line = walk(byId.audit).find((n) => n.attrs && n.attrs.id === 'audit-arrival' || n.id === 'audit-arrival'); click(walk(line).find((n) => n.tagName === 'A')); assert.deepEqual([...S.sel], [S.doc.items[0].id]);
});
test('the ready-made plans: no door the game would leave out, nothing where one arrives', () => {
  const bad = [], list = page.P.Plans.list(); assert.ok(list.length > 3); let front = 0;
  for (const plan of list) {
    const doc = page.P.expand(page.P.Plans.make(plan.id, '', true)), of = (m) => V.catalog.def(m);
    assert.ok(doc.items.every((it) => of(it.model)), 'the pieces are known'); const f = D.front(doc, of); if (f) front++; if (f && !f.ok) bad.push(plan.id + ': ' + D.names(f.inZone.concat(f.by.in), doc, of).join(', '));
    for (const e of D.all(doc, of)) if (!e.d.usable) bad.push(plan.id + ': ' + D.say(e.d, doc, of));
  }
  assert.ok(front > 3); assert.deepEqual(bad, []);
});
test('the ready-made plans: a door in every opening of their partitions, furnished or not', () => {
  // The office of Signature II stays open: complete, that home is already the heaviest one seen working in the game.
  const free = []; let doors = 0;
  for (const plan of page.P.Plans.list()) for (const [furnished, level] of [[true, 'standard'], [true, 'detailed'], [false, 'standard']]) {
    const doc = page.P.expand(page.P.Plans.make(plan.id, '', furnished, level)), of = (m) => V.catalog.def(m);
    doc.walls.forEach((w, i) => w.openings.forEach((o, k) => { if (o.door) doors++; else if (furnished && level === 'standard') free.push(plan.id + ' ' + (i + 1) + '.' + (k + 1)); }));
    for (const e of D.all(doc, of)) assert.ok(e.d.usable, plan.id + ' ' + level + ': ' + D.say(e.d, doc, of));
  }
  assert.deepEqual(free, ['signature2 2.1']); assert.ok(doors > 70, String(doors));
  // Sent to a home at a door they go with it, and nothing else changes: the game's own import reads these rows
  // (tests/luau/tests/vcl_fit_doors.test.luau).
  const sent = page.P.toRemote(page.P.Plans.make('one_bed', '', true), 'remote.2').project;
  assert.deepEqual(JSON.parse(JSON.stringify(sent.doors)), [[2, 1, 'dark_tall', 'right', 'both', 0], [3, 1, 'slim', 'left', 'both', 0]]); assert.equal(sent.items.length, 42);
});
test('the way in: said in the panel of the home', () => {
  load(); const line = () => textOf(byId.rooms); assert.ok(line().includes('Animated, falls back to Remote')); assert.ok(line().includes('Not at a door yet'));
  V.load(page.sandbox.VCL_PROPERTIES.find((p) => p.property.id === 'borough.apt1')); assert.ok(line().includes('Physical room, short hidden move')); assert.ok(line().includes('moves you')); assert.equal(V.doors.front(), null, 'its door is one of the game');
});

// ---- 4. the 3D view, with the real three.js -----------------------------------------------------------------------
function node() { const on = {}; return { style: {}, hidden: false, children: [], className: '', textContent: '', clientWidth: 1000, clientHeight: 800, appendChild(c) { this.children.push(c); return c; }, remove() {}, addEventListener(t, f) { (on[t] = on[t] || []).push(f); }, setPointerCapture() {}, focus() {},
  getBoundingClientRect: () => ({ left: 0, top: 0, width: 1000, height: 800 }), fire(t, e) { for (const f of on[t] || []) f(Object.assign({ preventDefault() {}, pointerId: 1, button: 0, buttons: 1 }, e)); } }; }
function open3d(doc, o) {
  const opt = o || {}, frames = [], shot = {}, clicks = [], box = { console: { warn() {}, log() {}, error() {} }, performance: { now: () => 0 }, document: { createElement: node }, devicePixelRatio: 1, requestAnimationFrame: (f) => frames.push(f), cancelAnimationFrame() {}, addEventListener() {}, setTimeout, fetch: () => Promise.reject(new Error('no file')) };
  if (opt.calm) box.matchMedia = (q) => ({ matches: q.includes('reduce') });
  box.self = box.window = box.globalThis = box; vm.createContext(box);
  for (const f of ['lib/three.min.js', 'js/finishes-data.js', 'js/vcl-project.js', 'js/lighting.js', 'js/build.js', 'js/doors.js', 'js/shapes.js', 'js/meshes.js', 'js/gizmo.js', 'js/edit.js', 'js/view3d.js']) { const p = path.join(T.STUDIO, f); if (fs.existsSync(p)) vm.runInContext(fs.readFileSync(p, 'utf8'), box, { filename: f }); }
  const dom = node(); box.THREE.WebGLRenderer = function () { return { domElement: dom, shadowMap: {}, setPixelRatio() {}, setSize() {}, render(scene, camera) { scene.updateMatrixWorld(); shot.scene = scene; shot.camera = camera; } }; };
  const view = box.VCLView3D(node(), { getDoc: () => doc, defOf, currentFloor: () => doc.floors[0], look: () => ({}), wallColour: () => '#ffffff', clicked: (at) => { clicks.push(at); view.selection(); } });
  let t = 0; const run = (n) => { for (let i = 0; i < (n || 1); i++) { t += 50; for (const f of frames.splice(0)) f(t); } }, find = (fn) => { const out = []; shot.scene.traverse((q) => { if (fn(q)) out.push(q); }); return out; };
  view.options({ walls: 'all' }); view.show('air'); run(1);
  const tap = (n) => { const v = new box.THREE.Box3().setFromObject(n).getCenter(new box.THREE.Vector3()).project(shot.camera), e = { clientX: (v.x + 1) * 500, clientY: (1 - v.y) * 400 }; dom.fire('pointerdown', e); dom.fire('pointerup', e); };
  return { view, run, clicks, tap, door: () => find((q) => q.userData.door)[0], front: () => find((q) => q.userData.front === 'leaf')[0], beyond: () => find((q) => q.userData.beyond)[0] };
}
test('3D: a door swings in 0.8 s, slow at both ends, to the angle of the game, and back; the project is not changed', () => {
  const doc = home({}, [['box', -1.25, 2.7]]), was = JSON.stringify(doc.walls), o = open3d(doc), shut = o.door().rotation.y, free = at(doc).free.in, now = () => o.door().rotation.y - shut; near(shut, Math.PI / 2, 1e-6);
  assert.equal(o.view.doors('90/0'), 1); o.run(1); const first = now(); assert.ok(first > 0 && first < free * 0.2, 'starts slowly'); o.run(20); near(now(), free, 1e-6, 'stops before the box'); assert.ok(free < Math.PI / 2);
  o.view.refresh(); o.run(1); near(now(), free, 1e-6, 'kept when the scene is built again'); o.view.doors('90/0'); o.run(20); near(now(), 0, 1e-9); assert.equal(JSON.stringify(doc.walls), was);
  const wide = open3d(home()); wide.view.doors(null); wide.run(15); assert.ok(wide.door().rotation.y - Math.PI / 2 < Math.PI / 2 - 1e-4, 'not there after 0.75 s'); wide.run(1); near(wide.door().rotation.y, Math.PI, 1e-6);
});
test('3D: a click on a door swings it and tells the editor which; less motion: at once; one that is left out stays shut', () => {
  const o = open3d(home()); o.view.look('top'); o.run(200); o.view.look('corner'); o.run(200); o.tap(o.door()); assert.equal(o.clicks.length, 1); assert.deepEqual([o.clicks[0].wall, o.clicks[0].door], [90, 0]); o.run(20); near(o.door().rotation.y, Math.PI, 1e-6);
  const calm = open3d(home(), { calm: true }); calm.view.doors('90/0'); near(calm.door().rotation.y, Math.PI, 1e-6);
  const out = open3d(home({ open: true }, [['box', -0.75, 3.7]])); assert.equal(out.door().userData.left, true); assert.equal(out.view.doors('90/0'), 0); out.run(20); near(out.door().rotation.y, Math.PI / 2, 1e-6); near(open3d(home({ open: true })).door().rotation.y, Math.PI, 1e-6, 'open when the home is built');
});
test('3D: what is moved in the way of an open door pushes it back; "At first" puts it as the project says', () => {
  const doc = home(), o = open3d(doc); o.view.doors('90/0'); o.run(20); doc.items = [{ id: 1, model: 'box', x: -1.25, y: 2.7, z: 0, angle: 0, flags: 0 }]; o.view.refresh(); o.run(20); near(o.door().rotation.y, Math.PI / 2 + at(doc).free.in, 1e-6);
  doc.walls[0].openings[0].door = Object.assign({}, doc.walls[0].openings[0].door, { swing: 'out' }); o.view.refresh(); o.run(1); near(o.door().rotation.y, Math.PI / 2, 1e-6);
});
test('3D: the front door of a finished room turns into the room by 78 degrees; the dark behind it only shows then', () => {
  const doc = P.expand(Object.assign(P.blank('free', 'T', 12, 8, 2.8), { finish: { walls: 'white' } })), o = open3d(doc); near(o.front().rotation.y, 0); assert.equal(o.beyond().visible, false);
  assert.equal(o.view.doors(null), 1); o.run(20); near(o.front().rotation.y, 78 * Math.PI / 180, 1e-6); assert.equal(o.beyond().visible, true); const doc2 = P.expand(P.blank('free', 'T', 12, 8, 2.8)); assert.equal(open3d(doc2).view.doors(null), 0, 'an unfinished room has none');
});
// ---- the door that slides, and what closes the wall round a door ----------------------------------------------------
test('a sliding door: covers its opening, goes along the face, stops at furniture, is left out under 0.70 m of passage', () => {
  const free = home({ model: 'slide', hinge: 'right', swing: 'out' }), d = at(free); assert.equal(d.slides, true); assert.deepEqual(d.sides, ['out']); near(d.m.w, 1.251); near(d.free.out, 1.2255); assert.equal(d.usable, true); near(d.free.out, d.wide);
  assert.ok(d.hinge[0] > 0.1 && d.hinge[0] < 0.17, 'on the face: ' + d.hinge[0]); const shut = [d.hinge[1], D.pointAt(d, 0, d.m.w)[1]]; assert.ok(shut[0] <= 2.985 && shut[1] >= 4.215, 'covers 3 to 4.2 m: ' + shut); near(D.pointAt(d, d.free.out, 0)[1], 4.2, 1e-6, 'open: all of the opening is free');
  const cut = at(home({ model: 'slide', hinge: 'right', swing: 'out' }, [['box', 0.6, 5.7]])); assert.equal(cut.usable, true); assert.ok(cut.free.out > 0.9 && cut.free.out < 0.98, String(cut.free.out)); assert.deepEqual(cut.by.out.map((b) => b.item), [1]);
  assert.equal(at(home({ model: 'slide', hinge: 'right', swing: 'out' }, [['box', 0.6, 5.2]])).usable, false); assert.equal(at(home({ model: 'slide', hinge: 'right', swing: 'in' }, [['box', 0.6, 5.2]])).usable, true, 'the other face');
  assert.match(D.say(cut, home(null, [['box', 0.6, 5.7]]), defOf), /slides by 0\.9\d m of 1\.23 m, stopped by Box/); assert.equal(D.choices(free.walls[0], 0, null).slice(-1)[0].m.id, 'slide', 'the last one proposed');
  assert.equal(D.ways(home({ model: 'slide' }, [['box', 0.6, 5.2], ['box', 0.6, 1.9]]), free.walls[0], 0, 'slide', defOf).every((w) => w.swing === 'in'), true);
});
test('a sliding door in a project: the row of any other door, read back the same', () => {
  const doc = home({ model: 'slide', hinge: 'right', swing: 'out', open: true }), pack = JSON.parse(JSON.stringify(P.pack(doc))); assert.deepEqual(pack.doors, [[1, 1, 'slide', 'right', 'out', 1]]);
  assert.equal(P.check(pack).ok, true); assert.deepEqual(P.expand(pack).walls[0].openings[0].door, { model: 'slide', hinge: 'right', swing: 'out', open: true });
});
test('the wall closes round a door: up to the leaf beside it, a piece above it; nothing changes without a door', () => {
  const run = (style, door) => { const doc = P.expand(Object.assign(P.blank('free', 'T', 12, 8, 2.8), { finish: { walls: 'white' } })), w = { id: 90, x1: 0, y1: 0, x2: 0, y2: 8, z: 0, style, openings: [Object.assign({ at: 3, width: 1.2 }, door ? { door: { model: door, hinge: 'left', swing: 'in', open: false } } : {})] }; doc.walls = [w]; const room = P.roomOf(doc), b = P.wallBuilt(w, room), at = door ? P.Doors.place(w, b.openings[0], w.openings[0].door) : null; return { b, trim: at ? P.Doors.trim(w, at, room, doc.walls).map((t) => t.model) : [], panels: P.wallPanels(w, room) }; };
  near(run('j', 'slim').b.openings[0].width, 0.833); near(run('j').b.openings[0].width, 1.2); assert.deepEqual(run('j', 'unknown_door').panels, run('j').panels);
  assert.deepEqual(run('j', 'slim').trim, ['prop_am_bk04_wood_02a', 'prop_am_bk04_wood_02a']); assert.equal(run('i', 'oak').trim.length, 4); assert.deepEqual(run('i', 'dark_tall').trim, []); assert.deepEqual(run('a', 'oak').trim, ['prop_am_drywall_sheet_01a']);
});
test('panel and 3D: "Goes to" and "Face" for a sliding door; it moves along the wall and the picture shows what closes the wall', () => {
  const doc = home({ model: 'slide', hinge: 'right', swing: 'out' }), o = open3d(doc), start = o.door().position.clone(); o.view.doors('90/0'); o.run(4); assert.ok(o.door().position.distanceTo(start) > 0 && o.door().position.distanceTo(start) < 1.2); o.run(30); near(o.door().position.distanceTo(start), at(doc).free.out, 1e-6); near(o.door().position.x, start.x, 1e-9, 'along the wall');
  const open = open3d(home({ model: 'slide', hinge: 'right', swing: 'out', open: true })); near(open.door().position.distanceTo(start), at(doc).free.out, 1e-6, 'open when the home is built');
});
console.log(passed + ' passed, ' + (process.exitCode ? 'some' : 0) + ' failed (doors)');
