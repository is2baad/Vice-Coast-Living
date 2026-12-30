// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The 3D view itself (js/view3d.js) with the real three.js, without a graphics card:  node tests/studio/view3d.test.js
// Only the renderer is a stand-in: it keeps the scene and the camera of the last image, which the tests look at.
'use strict';
const assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const JS = path.join(__dirname, '..', '..', 'studio');
let passed = 0;
function test(name, fn) { try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; } }
const near = (a, b, tol, what) => assert.ok(Math.abs(a - b) <= (tol || 1e-6), (what || '') + ' ' + a + ' is not ' + b);

function node() {
  const on = {};
  return { style: {}, hidden: false, children: [], className: '', textContent: '', clientWidth: 1000, clientHeight: 800, appendChild(c) { this.children.push(c); return c; }, remove() {},
    addEventListener(t, f) { (on[t] = on[t] || []).push(f); }, setPointerCapture() {}, releasePointerCapture() {}, hasPointerCapture: () => false, focus() {},
    getBoundingClientRect: () => ({ left: 0, top: 0, width: 1000, height: 800, right: 1000, bottom: 800 }),
    fire(t, e) { for (const f of on[t] || []) f(Object.assign({ preventDefault() {}, stopPropagation() {}, pointerId: 1, button: 0, buttons: 1, clientX: 500, clientY: 400 }, e)); } };
}
function open(doc, more) {
  const frames = [], shot = {}, box = { console: { warn() {}, log() {}, error() {} }, performance: { now: () => 0 }, document: { createElement: node, createElementNS: node }, devicePixelRatio: 1,
    requestAnimationFrame: (f) => frames.push(f), cancelAnimationFrame() {}, addEventListener() {}, setTimeout, fetch: () => Promise.reject(new Error('no file')) };
  box.self = box.window = box.globalThis = box;
  vm.createContext(box);
  for (const f of ['lib/three.min.js', 'js/finishes-data.js', 'js/vcl-project.js', 'js/lighting.js', 'js/build.js', 'js/shapes.js', 'js/meshes.js', 'js/gizmo.js', 'js/edit.js', 'js/view3d.js']) if (fs.existsSync(path.join(JS, f))) vm.runInContext(fs.readFileSync(path.join(JS, f), 'utf8'), box, { filename: f });
  const T = box.THREE, dom = node();
  T.WebGLRenderer = function () { return { domElement: dom, shadowMap: {}, setPixelRatio() {}, setSize() {}, render(scene, camera) { const m = this.shadowMap; if (m.autoUpdate !== false || m.needsUpdate) shot.shades = (shot.shades || 0) + 1; m.needsUpdate = false; scene.updateMatrixWorld(); shot.n = (shot.n || 0) + 1; shot.scene = scene; shot.camera = camera; } }; };
  const P = box.VCLProject || box.VCL || Object.values(box).find((v) => v && v.expand && v.blank);
  const d = P.expand(doc(P)), hidden = new Set(), clicks = [];
  const api = Object.assign({ getDoc: () => d, defOf: (m) => DEFS[m] || null, currentFloor: () => d.floors[0], isSelected: () => false, isWallSelected: () => false, isHidden: (id) => hidden.has(id), look: () => ({ walls: '#ffffff', floor: '#202020', ceiling: '#eeeeee', light: '#ffeecc' }), wallColour: () => '#ffffff', clicked: (at) => clicks.push(at) }, more || {});
  const holder = node(), view = box.VCLView3D(holder, api);
  let t = 0;
  const run = (n) => { for (let i = 0; i < (n || 1); i++) { t += 50; const list = frames.splice(0); for (const f of list) f(t); } };
  const all = (fn) => { const out = []; shot.scene.traverse((o) => { if (fn(o)) out.push(o); }); return out; };
  const shown = (o) => { for (let n = o; n; n = n.parent) if (!n.visible) return false; return true; };
  const project = (x, y, z) => { const v = new T.Vector3(x, z, -y).project(shot.camera); return [v.x, v.y]; };
  return { holder, box, T, P, d, view, run, shot, all, shown, dom, hidden, clicks, project };
}
const DEFS = { table: { cat: 'living', sub: 'tables', min: [-1, -0.5, 0], max: [1, 0.5, 0.8], name: 'Table' } };
// a room of 8 x 6 m (x -4..4, y 0..6) with a partition across it at y = 4 and a table in front of it
const room = (P) => Object.assign(P.blank('free', 'T', 8, 6, 2.8), { version: 2, models: ['table'], walls: [[-4, 4, 4, 4, 0, 'a']], items: [[1, 0, 2, 0, 0, 0]] });
// the outer walls: upright faces as high as the room
const sides = (o) => o.all((m) => m.isMesh && m.geometry.type === 'PlaneGeometry' && Math.abs(m.geometry.parameters.height - 2.8) < 0.2 && m.rotation.x === 0 && m.userData.pick === undefined);

test('at rest: a home nobody touches is drawn about once a second, and at once when something changes', () => {
  const o = open(room); o.view.show('air'); o.run(10);
  const during = (n) => { const was = o.shot.n; o.run(n); return o.shot.n - was; };          // a picture of the screen every 50 ms here
  assert.ok(during(200) <= 12, 'ten seconds without a gesture');
  o.dom.fire('pointerdown', { clientX: 500 }); o.dom.fire('pointermove', { clientX: 560 }); assert.ok(during(1) === 1, 'turning'); o.dom.fire('pointerup', { clientX: 560 }); o.run(10);
  assert.ok(during(100) <= 6, 'at rest again');
  o.view.follow(); assert.ok(during(1) === 1, 'a piece was moved'); o.run(10);
  o.view.refresh(); assert.ok(during(1) === 1, 'the home was changed'); o.run(10);
  o.view.options({ ceiling: true }); assert.ok(during(1) === 1, 'another way to show it'); o.run(10);
  o.view.resize(); assert.ok(during(1) === 1, 'another size'); o.run(10);
  o.view.look('top'); assert.ok(during(10) === 10, 'every picture of a glide'); o.run(200);
  o.view.film((now) => ({ eye: [now / 1000, -9, 2], look: [0, 0, 1], fov: 50 })); assert.ok(during(20) === 20, 'every picture of the presentation');
  o.view.film(() => null); o.run(10); assert.ok(during(100) <= 6, 'and at rest after it');
});

test('the shadow of the sun: drawn again when something moved or a wall came or went, not at every picture of a turn', () => {
  const o = open(room); o.view.show('air'); o.view.options({ walls: 'all' }); o.run(30);
  const during = (n) => { const was = o.shot.shades || 0; o.run(n); return (o.shot.shades || 0) - was; };
  const turn = (n) => { let c = 0, m = o.shot.n; o.dom.fire('pointerdown', { clientX: 500 }); for (let i = 1; i <= n; i++) { o.dom.fire('pointermove', { clientX: 500 + i * 8 }); c += during(1); } o.dom.fire('pointerup', { clientX: 500 + n * 8 }); assert.equal(o.shot.n - m, n, 'every picture is drawn'); return c; };
  assert.ok(turn(40) <= 3, 'two seconds of turning, 40 pictures');
  o.view.follow(); assert.equal(during(1), 1, 'a piece was moved');
  o.view.refresh(); assert.equal(during(1), 1, 'the home was changed');
  o.view.selection(); assert.equal(during(1), 1, 'another choice');
  o.view.options({ walls: 'auto' }); o.run(30); const seen = () => sides(o).map(o.shown).join(); let was = seen(), late = 0, changes = 0;
  o.dom.fire('pointerdown', { clientX: 500 }); for (let i = 1; i <= 120; i++) { o.dom.fire('pointermove', { clientX: 500 + i * 8 }); const c = during(1); if (seen() !== was) { was = seen(); changes++; if (!c) late++; } } o.dom.fire('pointerup', { clientX: 1460 });
  assert.ok(changes >= 2, 'walls came and went'); assert.equal(late, 0, 'their shadow with them, in the same picture');
});

test('a private lift: its doorway stands against its wall, on the side of the room', () => {
  for (const [lift, x, y] of [['b1.00', 1, 5.94], ['f-2.50', -2.5, 0.06], ['l3.00', -3.94, 3], ['r2.00', 3.94, 2]]) {
    const o = open((P) => Object.assign(P.blank('free', 'T', 8, 6, 2.8), { lift })); o.view.show('air'); o.run(2);
    const list = o.all((n) => n.userData.lift === true); assert.equal(list.length, 1, lift);
    const at = new o.T.Vector3().setFromMatrixPosition(list[0].matrixWorld); near(at.x, x, 0.01, lift); near(-at.z, y, 0.01, lift);
    const wide = new o.T.Box3().setFromObject(list[0]).getSize(new o.T.Vector3()); assert.ok(lift[0] === 'l' || lift[0] === 'r' ? wide.z > 2 && wide.x < 0.3 : wide.x > 2 && wide.z < 0.3, 'along its wall ' + lift);
  }
  const o = open(room); o.view.show('air'); o.run(2); assert.equal(o.all((n) => n.userData.lift === true).length, 0);
});

test('walls: those between the eye and the room are taken away as one turns, all of them, or none', () => {
  const o = open(room); o.view.show('air'); o.run(2);
  const n = sides(o).length; assert.equal(n, 4); const seen = () => sides(o).filter(o.shown).length, first = sides(o).filter(o.shown);
  assert.ok(seen() >= 1 && seen() <= 3, 'some stand, some do not: ' + seen());
  o.view.look('top'); o.run(200); assert.equal(seen(), 4, 'nothing is in the way from straight above');
  o.view.look('corner'); o.run(200); o.dom.fire('pointerdown', { clientX: 500 }); o.dom.fire('pointermove', { clientX: 900 }); o.dom.fire('pointerup', { clientX: 900 }); o.run(2);
  assert.notDeepEqual(sides(o).filter(o.shown).map((m) => m.uuid), first.map((m) => m.uuid), 'other walls after turning');
  o.view.options({ walls: 'none' }); o.run(2); assert.equal(seen(), 0);
  o.view.options({ walls: 'all' }); o.run(2); assert.equal(sides(o).filter(o.shown).length, 4); assert.ok(sides(o).every((m) => m.material.transparent));
  o.view.options({ walls: 'nonsense' }); o.run(2); assert.equal(sides(o).filter(o.shown).length, 4, 'an unknown setting is not taken');
});

test('what hangs on a wall goes with it, and comes back with it; with no wall at all it stays', () => {
  const frame = { cat: 'deco', sub: 'paintings', min: [-0.4, -0.03, 0], max: [0.4, 0.03, 0.6], name: 'Painting 01' }; DEFS.frame = frame;
  const o = open((P) => Object.assign(P.blank('free', 'T', 8, 6, 2.8), { models: ['frame', 'table'], items: [[1, 0, 0.05, 1.2, 0, 0], [1, 0, 5.95, 1.2, 0, 0], [1, -3.95, 3, 1.2, 90, 0], [1, 3.95, 3, 1.2, 90, 0], [2, 0, 5.6, 0, 0, 0]] }));
  const shown = (sub) => o.d.items.filter((i) => DEFS[i.model].sub === sub && o.all((m) => m.userData.pick && m.userData.pick.item === i.id).some(o.shown)).length, stand = () => sides(o).filter(o.shown).length;
  o.view.show('air'); o.run(2); const n = stand(); assert.ok(n > 0 && n < 4); assert.equal(shown('paintings'), n, 'as many pictures as walls'); assert.equal(shown('tables'), 1, 'the furniture never goes');
  o.view.look('top'); o.run(200); assert.equal(shown('paintings'), 4); o.view.look('corner'); o.run(200); assert.equal(shown('paintings'), stand());
  o.view.options({ walls: 'none' }); o.run(2); assert.equal(shown('paintings'), 4); assert.equal(stand(), 0);
});
test('the names over the pieces: once for the same pieces side by side, and none in the walk', () => {
  const o = open((P) => Object.assign(P.blank('free', 'T', 8, 6, 2.8), { models: ['table'], items: [[1, -1.1, 3, 0, 0, 0], [1, 1.1, 3, 0, 0, 0]] }));
  const tags = () => { const layer = o.holder.children.find((c) => String(c.className).includes('view-names')); return layer.hidden ? [] : layer.children.filter((c) => !c.hidden).map((c) => c.textContent); };
  o.view.show('air'); o.run(2); assert.deepEqual(tags(), ['Table']); o.view.options({ names: false }); o.run(2); assert.deepEqual(tags(), []); o.view.options({ names: true }); o.view.show('walk'); o.run(2); assert.deepEqual(tags(), []);
});

test('the trim: boards along the walls inside the room, clear of the door, in the colour of the list; none without it', () => {
  const made = (trim) => { const o = open((P) => Object.assign(P.blank('free', 'T', 8, 6, 2.8), { finish: { walls: 'white', trim } }), { look: () => ({ trim: '#123456' }) }); o.view.show('air'); o.run(2); return o; };
  assert.equal(made(undefined).all((m) => m.userData.trim).length, 0);
  const o = made('wood_cornice'), list = o.all((m) => m.userData.trim); assert.ok(list.length > 10); assert.deepEqual([...new Set(list.map((m) => m.userData.trim))].sort(), ['b', 'f', 'l', 'r']);
  const sum = {};
  for (const m of list) {
    const b = new o.T.Box3().setFromObject(m), foot = b.max.y < 0.2; assert.ok(foot || b.min.y > 2.6); assert.equal(m.material.color.getHexString(), '123456');
    assert.ok(b.min.x > -4.001 && b.max.x < 4.001 && b.max.z < 0.001 && b.min.z > -6.001, 'inside the room: ' + JSON.stringify(b));
    if (m.userData.trim === 'f' && foot) assert.ok(b.min.x > 0.59 || b.max.x < -0.59, 'clear of the door');
    if (m.userData.trim === 'b') sum.b = Math.max(sum.b || -9, b.max.x); if (m.userData.trim === 'l') sum.l = Math.min(sum.l || 9, b.min.z);
  }
  near(sum.b, 4, 0.001); near(sum.l, -6, 0.001);
});

test('the horizontal cut: what is above it is not drawn and cannot be picked; it follows the level and does not cut the walk', () => {
  const o = open(room); o.view.options({ walls: 'none', cut: 0.5 }); o.view.show('air'); o.view.look('top'); o.run(200);
  const piece = () => o.all((m) => m.isMesh && m.material && !Array.isArray(m.material) && m.material.clippingPlanes && m.material.clippingPlanes.length)[0];
  const plane = () => piece().material.clippingPlanes.find((p) => p.normal.y === -1); assert.equal(plane().constant, 0.5);
  const click = () => { const p = o.project(0, 2, 0.8), at = { clientX: (p[0] + 1) * 500, clientY: (1 - p[1]) * 400 }; o.clicks.length = 0; o.dom.fire('pointerdown', at); o.dom.fire('pointerup', at); return o.clicks[0]; };
  assert.ok(!click() || click().item !== o.d.items[0].id, 'the top of the table is above the cut');
  o.view.options({ cut: 0 }); o.run(2); assert.ok(plane().constant > 1000); assert.equal(click().item, o.d.items[0].id);
  o.view.options({ cut: 1.2 }); o.view.show('walk'); o.run(2); assert.ok(plane().constant > 1000);
});

test('the ceiling: hidden from the air unless asked for, shown in the walk unless taken off', () => {
  const o = open(room), up = () => o.all((m) => m.isMesh && m.geometry.type === 'PlaneGeometry' && Math.abs(Math.abs(m.rotation.x) - Math.PI / 2) < 1e-6 && new o.T.Vector3().setFromMatrixPosition(m.matrixWorld).y > 2 && o.shown(m)).length;
  const now = () => { o.run(2); return up(); };
  o.view.show('air'); assert.equal(now(), 0); o.view.options({ ceiling: true }); assert.equal(now(), 1);
  o.view.show('walk'); assert.equal(now(), 1); o.view.options({ roof: false }); assert.equal(now(), 0);
});

test('without perspective: equal lengths look equal; the walk always has it', () => {
  const o = open(room); o.view.options({ ortho: true }); o.view.show('air'); o.run(2);
  const len = (x) => { const a = o.project(x, 0, 0), b = o.project(x, 1, 0); return Math.hypot(a[0] - b[0], a[1] - b[1]); };
  assert.ok(o.shot.camera.isOrthographicCamera); near(len(-4), len(4), 1e-6); o.view.options({ ortho: false }); o.run(2); assert.ok(Math.abs(len(-4) - len(4)) > 1e-3);
  o.view.options({ ortho: true }); o.view.show('walk'); o.run(1); assert.ok(o.shot.camera.isPerspectiveCamera);
});

test('the wheel goes towards the pointer: the point of the floor under it stays there', () => {
  for (const ortho of [false, true]) {
    const o = open(room); o.view.options({ ortho }); o.view.show('air'); o.run(2);
    const p = o.project(2, 3, 0), at = { clientX: (p[0] + 1) * 500, clientY: (1 - p[1]) * 400, deltaY: -100 }, before = o.project(0, 0, 0);
    for (let i = 0; i < 5; i++) { o.dom.fire('wheel', at); o.run(1); }
    const q = o.project(2, 3, 0), after = o.project(0, 0, 0);
    near(q[0], p[0], 0.02, 'x'); near(q[1], p[1], 0.02, 'y'); assert.ok(Math.hypot(after[0] - q[0], after[1] - q[1]) > Math.hypot(before[0] - p[0], before[1] - p[1]) * 1.3, 'nearer');
  }
});

test('a selection is framed by its size, from the same side', () => {
  const o = open(room), far = () => o.shot.camera.position.distanceTo(new o.T.Vector3(1, 0.4, -2)); o.view.show('air'); o.run(2);
  o.view.fit([1, 2, 0.4], 0.5); o.run(200); const small = far(); o.view.fit([1, 2, 0.4], 2); o.run(200); assert.ok(far() > small * 2.5 && far() < small * 5);
  const p = o.project(1, 2, 0.4); near(p[0], 0, 1e-3); near(p[1], 0, 1e-3);
});

test('the walk is at eye height, stopped by the furniture and the partitions, unless told otherwise', () => {
  const go = (stop) => { const o = open(room); o.view.options({ stop }); o.view.show('walk'); o.run(1); near(o.shot.camera.position.y, 1.7);
    // turned towards the partition (y growing), then straight on
    const yaw = () => { const v = new o.T.Vector3(); o.shot.camera.getWorldDirection(v); return Math.atan2(-v.z, v.x); };
    o.dom.fire('pointerdown', { clientX: 0 }); o.dom.fire('pointermove', { clientX: (yaw() - Math.PI / 2) / 0.004 }); o.dom.fire('pointerup', {}); o.run(1); near(yaw(), Math.PI / 2, 0.05);
    o.view.key('KeyW', true); o.run(200); return -o.shot.camera.position.z; };
  const stopped = go(true), free = go(false); assert.ok(stopped < 1.5, 'before the table: ' + stopped); assert.ok(free > 5, 'to the end of the home: ' + free);
});

test('obstacles: a plate for what stops a person, lines round what is badly placed; nothing when not asked for', () => {
  const id = 1, o = open(room, { audit: () => ({ outside: new Set(), overlapping: new Set([o.d.items[0].id]) }) }), n = (k) => o.all((m) => m.userData[k] !== undefined).length;
  o.view.show('air'); o.run(2); assert.equal(n('solid') + n('bad'), 0); o.view.options({ solids: true }); o.run(2);
  assert.equal(n('solid'), 2, 'the table and the partition'); assert.equal(o.all((m) => m.userData.bad === o.d.items[0].id).length, id);
});

test('a hidden piece is neither drawn nor an obstacle; a piece is picked from the walk', () => {
  const o = open(room); o.view.options({ solids: true }); o.view.show('walk'); o.run(2); const count = () => o.all((m) => m.userData.solid !== undefined).length; assert.equal(count(), 2);
  o.dom.fire('pointerdown', { clientX: 0 }); o.dom.fire('pointermove', { clientX: 0, clientY: 400 }); o.dom.fire('pointerup', { clientX: 0 });
  const table = o.d.items[0].id, find = () => { let found = false; for (let x = 0; x <= 1000 && !found; x += 50) for (let y = 300; y <= 800 && !found; y += 50) { o.clicks.length = 0; o.dom.fire('pointerdown', { clientX: x, clientY: y }); o.dom.fire('pointerup', { clientX: x, clientY: y }); found = o.clicks.some((c) => c.item === table); } return found; };
  assert.ok(find(), 'the table is picked'); o.hidden.add(o.d.items[0].id); o.view.refresh(); o.run(2); assert.equal(count(), 1); assert.equal(find(), false, 'and it is not there to be picked');
});

test('windows: a hole in the outer wall, bluish glass and a frame; a door stands in its opening; both go with their wall', () => {
  const p = (more) => (P) => Object.assign(P.blank('free', 'T', 8, 6, 2.8), { version: 2, walls: [[-4, 3, 4, 3, 0, 'a', 3, 1.2]] }, more || {}), n = (o, k) => o.all((m) => m.userData[k]);
  const plain = open(p()); plain.view.options({ walls: 'all' }); plain.view.show('air'); plain.run(2); assert.equal(n(plain, 'glass').length + n(plain, 'door').length, 0);
  const o = open(p({ finish: { windows: 'b-2.00wc;r3.00g1c' }, doors: [[1, 1, 'oak', 'left', 'in', 1]] })); o.view.options({ walls: 'all' }); o.view.show('air'); o.run(2);
  const g = n(o, 'glass').map((m) => ({ at: new o.T.Vector3().setFromMatrixPosition(m.matrixWorld), s: m.geometry.parameters })); assert.equal(g.length, 2); near(g[0].at.x, -2, 1e-6); near(g[0].at.z, -6, 1e-6); near(g[0].at.y, (0.9 + 2.06) / 2, 1e-6); near(g[0].s.width, 1.59, 1e-6); near(g[1].at.x, 4, 1e-6); near(g[1].at.z, -3, 1e-6); near(g[1].s.width, 3, 1e-6);
  // nothing of the wall is left in the hole: a ray through the glass meets the glass only
  const back = o.all((m) => m.isMesh && m.geometry.type === 'PlaneGeometry' && !m.userData.glass && !m.userData.dress), ray = new o.T.Raycaster(new o.T.Vector3(-1.9, 1.55, -3.5), new o.T.Vector3(0, 0, -1)); assert.equal(ray.intersectObjects(back, false).length, 0); ray.set(new o.T.Vector3(1.5, 1.5, -3.5), new o.T.Vector3(0, 0, -1)); assert.equal(ray.intersectObjects(back, false).length, 1);
  const hung = n(o, 'dress').map((m) => new o.T.Vector3().setFromMatrixPosition(m.matrixWorld)); assert.equal(hung.length, 4); assert.ok(hung.every((q) => q.z > -5.95 && q.x < 3.95), 'the curtains hang inside');
  const door = n(o, 'door'); assert.equal(door.length, 1); near(door[0].position.x, -4 + 3.05, 0.02); near(door[0].rotation.y, Math.PI / 2, 1e-6); o.view.options({ walls: 'none' }); o.run(2); assert.equal(n(o, 'glass').filter(o.shown).length + n(o, 'door').filter(o.shown).length, 0);
});

test('soft light: more from everywhere, less from the sun', () => {
  const o = open(room), sum = () => { const l = o.all((m) => m.isLight); return [l.find((m) => m.isHemisphereLight).intensity, l.find((m) => m.isDirectionalLight).intensity]; };
  o.view.show('air'); o.run(1); const soft = sum(); o.view.options({ soft: false }); o.run(1); const hard = sum(); assert.ok(soft[0] > hard[0] && soft[1] < hard[1]);
});

const at = (o, m) => { const v = new o.T.Vector3().setFromMatrixPosition(m.matrixWorld); return [v.x, -v.z, v.y]; }, marked = (o, k) => o.all((m) => m.userData[k] !== undefined);
const finished = (finish, more) => (P) => Object.assign(P.blank('free', 'T', 8, 6, 2.8), { version: 2, finish }, more || {});
test('finishes: each outer wall as the game covers it: stone at the back only, and white where a window is', () => {
  const faces = (finish) => { const o = open(finished(finish)); o.view.options({ walls: 'all' }); o.view.show('air'); o.run(2); const out = {}; for (const m of marked(o, 'face')) { let c = null; m.traverse((q) => { if (!c && q.isMesh && q.material.roughness === 0.95) c = q.material.color.getHexString(); }); out[m.userData.face] = m.userData.of + ' ' + c; } return out; };
  const white = 'white e9e4dc', stone = faces({ walls: 'white_stone' }), list = JSON.parse(fs.readFileSync(path.join(JS, 'js/finishes-data.js'), 'utf8').replace(/^[^{]*|;\s*$/g, '')), hex = (kind, id) => id + ' ' + list[kind].find((r) => r.id === id).color.slice(1);
  assert.deepEqual(stone, { f: hex('walls', 'white'), r: hex('walls', 'white'), l: hex('walls', 'white'), b: hex('floors', 'travertine') }); assert.ok(white);
  assert.equal(faces({ walls: 'white_stone', windows: 'b0.00wn' }).b, hex('walls', 'white'), 'the wall with the window is painted');
  const all = faces({ walls: 'stone', windows: 'r3.00bn' }); assert.equal(all.r, hex('walls', 'white')); assert.equal(all.f, hex('floors', 'travertine')); assert.equal(faces({ walls: 'sage' }).l, hex('walls', 'sage')); assert.ok(faces({}).f.startsWith(' '), 'the panels of a bare home keep the look of the view');
});

test('a pier too narrow for paint is a stone one; a window the game refuses is not drawn; the front door is there', () => {
  const o = open(finished({ walls: 'white', windows: 'b-2.00wn;b2.40wn;f0.00wn' })); o.view.options({ walls: 'all' }); o.view.show('air'); o.run(2);
  assert.equal(marked(o, 'glass').length, 2, 'the third is where the front door is'); const B = o.T && o.P && marked(o, 'front'); assert.equal(B.length, 2); near(at(o, B[1])[0], 0, 1e-6);
  const q = open(finished({ walls: 'white', windows: 'b-2.50g1n;b2.50g1n' })); q.view.options({ walls: 'all' }); q.view.show('air'); q.run(2); const piers = marked(q, 'pier'); assert.equal(piers.length, 1); const p = at(q, piers[0]);
  near(p[1], 6 - 0.012, 1e-6); near(piers[0].geometry.parameters.width, 2, 1e-6); near(p[0], 0, 1e-6); const bare = open(finished({})); bare.view.show('air'); bare.run(2); assert.equal(marked(bare, 'front').length, 0);
});

test('curtains with their real shape take the place of the drawn ones, on the side of the room', () => {
  const o = open(finished({ windows: 'b0.00wc' }), {}), M = o.box.VCLMeshes, real = M.build; M.build = (T, m) => { if (!/curtain/.test(m)) return null; const g = new T.Group(); g.add(new T.Mesh(new T.BoxGeometry(1, 1, 0.1), new T.MeshStandardMaterial())); return g; };
  o.view.options({ walls: 'all' }); o.view.show('air'); o.run(2); assert.equal(marked(o, 'dress').length, 0); assert.equal(marked(o, 'glass').length, 1, 'the window itself is still drawn');
  const c = marked(o, 'built'); assert.equal(c.length, 1); const p = at(o, c[0]); near(p[0], 0, 1e-6); near(p[1], 5.94, 1e-6); M.build = real;
});

test('ceiling lights: where the game hangs them, under the ceiling, eight at most shine, and they can be put out of sight', () => {
  const rows = Array.from({ length: 6 }, (_, i) => [1, -3 + i, 2, 0, 0, 2]), o = open((P) => Object.assign(P.blank('free', 'T', 12, 8, 2.8), { version: 2, finish: { walls: 'white', light: 'warm', ceiling: 'white' }, models: ['table'], items: rows })); o.view.show('air'); o.run(2);
  const want = o.box.VCLBuild.lamps(12, 8, { finish: o.d.finish, walls: o.d.walls, items: o.d.items }), hung = marked(o, 'ceilingLamp'); assert.ok(want.length > 4); assert.equal(hung.length, want.length);
  const key = (l) => Array.from(l).map((q) => q.map((v) => v.toFixed(3)).join()).sort(); assert.deepEqual(key(hung.map((m) => at(o, m))), key(Array.from(want, (l) => [l.x, l.y, l.z])));
  const shine = () => o.all((m) => m.isPointLight); assert.equal(shine().length, 8); assert.equal(shine().filter((l) => l.userData.of).length, 4, 'half of them, when furniture is lit too'); assert.ok(shine().some((l) => l.userData.of === 'main'), 'the light to look at first');
  o.view.options({ lamps: false }); o.run(2); assert.equal(marked(o, 'ceilingLamp').length, 0); assert.equal(shine().length, 6, 'the furniture keeps its own');
  const off = open(finished({ walls: 'white', light: 'off' })); off.view.show('air'); off.run(2); assert.ok(marked(off, 'ceilingLamp').length > 0 && !off.all((m) => m.isPointLight).length, 'switched off: they hang and do not shine');
  const away = open(finished({ walls: 'white' })); away.d.zones[0].x += 3; away.view.show('air'); away.run(2); assert.equal(marked(away, 'ceilingLamp').length, 0, 'not a room of its own: the game hangs nothing');
});

console.log(passed + ' passed, ' + (process.exitCode ? 'some' : 0) + ' failed (the 3D view itself)');
