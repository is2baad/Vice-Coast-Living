// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio screen, driven without a browser:  node tests/studio/ui_smoke.test.js
// A small stand-in for the page lets the real app.js run: it proves the editor starts, places, moves,
// undoes, deletes and exports. It does NOT prove what the page looks like: that needs a person.
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const STUDIO = path.join(path.dirname(path.dirname(__dirname)), 'studio');

let passed = 0;
function test(name, fn) {
  try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; }
}

const noop = () => {};
const ctx2d = new Proxy({}, { get: (t, k) => (k === 'createRadialGradient' ? () => ({ addColorStop: noop }) : (k in t ? t[k] : noop)), set: (t, k, v) => { t[k] = v; return true; } });
function fakeEl(tag) {
  const store = { tagName: String(tag).toUpperCase(), children: [], style: {}, listeners: {}, attrs: {}, hidden: false, open: false, value: '', files: [], textContent: '', className: '',
    classList: { toggle: noop, add: noop, remove: noop } };
  const methods = {
    addEventListener: (n, f) => { store.listeners[n] = f; },
    setAttribute: (k, v) => { store.attrs[k] = v; },
    getContext: () => ctx2d,
    getBoundingClientRect: () => ({ left: 0, top: 0, width: 900, height: 600 }),
    replaceChildren: (...c) => { store.children = c.filter(Boolean); },
    appendChild: (c) => { store.children.push(c); return c; },
    close: () => { store.open = false; },
  };
  return new Proxy(store, {
    get(t, k) { if (k in t) return t[k]; if (k in methods) return methods[k]; if (k === 'parentElement') return stage; if (typeof k === 'symbol') return undefined; return noop; },
    set(t, k, v) { t[k] = v; return true; },
  });
}
const stage = fakeEl('section');
const SCRIPTS = ['lib/three.min.js', 'js/vcl-project.js', 'js/lighting.js', 'js/build.js', 'js/doors.js', 'js/garage-data.js', 'js/garage-rules.js', 'js/garage-plan.js', 'js/villa-data.js', 'js/villa-rules.js', 'js/villa-plan.js', 'js/villa-help.js', 'js/entry.js', 'js/vcl-share.js', 'js/catalog-data.js', 'js/properties-data.js', 'js/buildings-data.js', 'js/shapes.js', 'js/meshes.js', 'js/preview.js', 'js/thumbs.js', 'js/gizmo.js', 'js/edit.js', 'js/seats-data.js', 'js/seats.js', 'js/symbols.js', 'js/sheet.js', 'js/finishes.js', 'js/catalogue.js', 'js/library.js', 'js/garage-doc.js', 'js/garage-view.js', 'js/garage.js', 'js/villa-doc.js', 'js/villa-view.js', 'js/villa.js', 'js/view3d.js', 'js/cinema.js', 'js/siteview.js', 'js/autodesign.js', 'js/levels.js', 'js/comfort.js', 'js/welcome.js', 'js/app.js'];
// A stand-in page of its own: its elements, its storage, its scripts.
function newPage() {
  const byId = {}, docListeners = {}, storage = new Map(), downloads = [];
  const sandbox = {
    console: { log: console.log, error: console.error, warn: noop },   // three.js warns about its classic build on load
    setTimeout: () => 0, clearTimeout: noop, devicePixelRatio: 1, performance: { now: () => 0 },
    requestAnimationFrame: () => 0, cancelAnimationFrame: noop, addEventListener: noop,
    localStorage: { getItem: (k) => (storage.has(k) ? storage.get(k) : null), setItem: (k, v) => { storage.set(k, String(v)); } },
    URL: { createObjectURL: (b) => { downloads.push(b); return 'blob:x'; }, revokeObjectURL: noop },
    Blob: function (parts) { this.text = parts.join(''); },
    document: {
      getElementById: (id) => (byId[id] || (byId[id] = fakeEl(id))),
      createElement: (tag) => fakeEl(tag), createTextNode: (text) => ({ text }),
      addEventListener: (n, f) => { docListeners[n] = f; }, body: fakeEl('body'),
    },
  };
  sandbox.self = sandbox; sandbox.window = sandbox;
  vm.createContext(sandbox);
  const run = (rel) => vm.runInContext(fs.readFileSync(path.join(STUDIO, rel), 'utf8'), sandbox, { filename: rel });
  return { sandbox, byId, docListeners, storage, downloads, run };
}
const { sandbox, byId, docListeners, storage, downloads, run } = newPage();

// The page under test starts with a fixed set of buildings, whatever the real js/buildings-data.js holds: the
// real row of The Borough, and 92 made-up surveyed sites (same rows as the real ones: no ready-made layout, no
// default) - the two reference sites of the game's own test vectors and 90 more made from them. None of them
// is a real place. The real list of surveyed sites has its own page and its own tests at the end of this file.
const VECTORS = JSON.parse(fs.readFileSync(path.join(__dirname, 'layout-vectors.json'), 'utf8')).buildings;
function surveyedSites() {
  const row = (id) => JSON.parse(JSON.stringify(Object.assign({}, VECTORS.find((b) => b.id === id), { cases: undefined, layouts: [], verified: false })));
  const out = [Object.assign(row('testsite'), { confidence: 'B', access: 'stairs only', checks: ['Door 2 opens inwards', 'The back wall has no window'], gps: { x: 100, y: 200, z: 51 } }), row('shallowsite')];
  for (let i = 1; i <= 90; i++) {
    const from = i % 3 === 0 ? 'shallowsite' : 'testsite', id = 'site' + String(i).padStart(2, '0'), r = row(from);
    r.id = id; r.name = 'Survey ' + String(i).padStart(2, '0'); r.district = ['Vice Beach', 'Little Cuba', 'Port Gellhorn'][i % 3]; r.confidence = i % 2 ? 'A' : 'B';
    r.doors.forEach((d) => { d.unit = id + '.apt' + d.n; });
    if (i === 1) { r.geo.depth = 19.86; r.wall.depth = 19.86; }      // one volume much deeper than any room
    out.push(r);
  }
  return out;
}

test('every script of the page loads in the page order, and the editor starts on a real property', () => {
  for (const f of SCRIPTS) {
    if (f === 'js/app.js') vm.runInContext('window.VCL_BUILDINGS = window.VCL_BUILDINGS.filter((b) => b.id === "borough").concat(' + JSON.stringify(surveyedSites()) + ');', sandbox);     // the page then starts with 93 buildings
    run(f);
  }
  const S = sandbox.VCLStudio.state;
  assert.equal(S.doc.property.id, sandbox.VCL_PROPERTIES[0].property.id);
  assert.ok(sandbox.VCLStudio.catalog.entries.length > 1000);
  assert.ok(byId.entries.children.length > 0, 'the catalogue list is filled');
});

test('the page only refers to elements that exist in index.html', () => {
  const html = fs.readFileSync(path.join(STUDIO, 'index.html'), 'utf8');
  const ids = new Set([...html.matchAll(/id="([\w-]+)"/g)].map((m) => m[1]));
  const missing = Object.keys(byId).filter((id) => !ids.has(id));
  assert.deepEqual(missing, []);
  for (const m of html.matchAll(/<script src="([^"]+)"/g)) assert.ok(fs.existsSync(path.join(STUDIO, m[1])), m[1]);
  assert.ok(!/https?:\/\//.test(html), 'the page loads nothing from the network');
});

const S = () => sandbox.VCLStudio.state;
const P = () => sandbox.VCLProject;
const canvas = () => byId.plan;
const screen = (x, y) => ({ clientX: 450 + (x - S().view.cx) * S().view.s, clientY: 300 - (y - S().view.cy) * S().view.s });
const pointer = (name, x, y, extra) => canvas().listeners[name](Object.assign({ button: 0, buttons: 1, pointerId: 1, shiftKey: false, altKey: false, preventDefault: noop }, screen(x, y), extra || {}));
const key = (k, extra) => docListeners.keydown(Object.assign({ key: k, code: k, target: { tagName: 'BODY' }, preventDefault: noop, ctrlKey: false, shiftKey: false }, extra || {}));

test('placing from the catalogue puts the piece on the floor, inside the home, selected', () => {
  const z = S().doc.zones[0], model = 'prop_am_sofa_07a_3s';
  sandbox.VCLStudio.place(model, z.x, z.y);
  assert.equal(S().doc.items.length, 1);
  const it = S().doc.items[0], e = sandbox.VCLStudio.catalog.def(model);
  assert.ok(Math.abs(it.z + e.min[2] - S().doc.floors[0].z) < 0.011, 'its underside is on the floor');
  assert.ok(P().centreInside(S().doc.zones, it, e));
  assert.ok(S().sel.has(it.id));
  assert.equal(S().audit.outside.size, 0);
});

test('dragging moves the piece, undo puts it back, redo moves it again', () => {
  const it = S().doc.items[0], e = sandbox.VCLStudio.catalog.def(it.model), b = P().footprint(e, it);
  const x0 = it.x, y0 = it.y;
  byId['opt-magnet'].listeners; S().magnet = false;
  pointer('pointerdown', b.x, b.y); pointer('pointermove', b.x + 1, b.y + 0.5); pointer('pointerup', b.x + 1, b.y + 0.5);
  const moved = S().doc.items[0];
  assert.ok(Math.abs(moved.x - (x0 + 1)) < 0.06 && Math.abs(moved.y - (y0 + 0.5)) < 0.06, 'moved by the drag, to the grid');
  key('z', { ctrlKey: true });
  assert.equal(S().doc.items[0].x, x0); assert.equal(S().doc.items[0].y, y0);
  key('y', { ctrlKey: true });
  assert.ok(Math.abs(S().doc.items[0].x - (x0 + 1)) < 0.06);
});

test('keyboard: quarter turn keeps the piece in place, duplicate adds one, delete removes the selection', () => {
  const it = S().doc.items[0], e = sandbox.VCLStudio.catalog.def(it.model);
  S().sel = new Set([it.id]);
  const before = P().footprint(e, it), angle0 = it.angle;
  key('r');
  const after = P().footprint(e, S().doc.items[0]);
  assert.equal(S().doc.items[0].angle, P().angle360(angle0 + 90));
  assert.ok(Math.hypot(after.x - before.x, after.y - before.y) < 0.02, 'turned about its middle');
  key('d', { ctrlKey: true });
  assert.equal(S().doc.items.length, 2);
  key('Delete');
  assert.equal(S().doc.items.length, 1);
  key('z', { ctrlKey: true });
  assert.equal(S().doc.items.length, 2);
});

test('the automatic copy and the exported file are valid projects that the game side accepts as-is', () => {
  const saved = JSON.parse(storage.get('vcl-studio/current'));
  assert.equal(P().check(saved).ok, true);
  assert.equal(saved.items.length, 2);
  byId['btn-export'].onclick();
  assert.equal(downloads.length, 1);
  const out = JSON.parse(downloads[0].text);
  assert.equal(P().check(out).ok, true);
  assert.deepEqual(out.items, saved.items);
});

test('a piece dragged outside the home is reported, and the 3D view fails softly without a graphics card', () => {
  const z = S().doc.zones[0], it = S().doc.items[0];
  sandbox.VCLStudio.addItems([{ model: it.model, x: z.x + z.hx + 30, y: z.y, z: it.z, angle: 0, flags: 0 }], true);
  assert.equal(S().audit.outside.size, 1);
  sandbox.VCLStudio.setMode('air');
  assert.equal(S().mode, '2d');
});

test('each family of shape stays inside the real bounding box of its model', () => {
  const THREE = sandbox.THREE, seen = new Set();
  for (const e of sandbox.VCLStudio.catalog.entries) {
    const g = sandbox.VCLShapes.build(THREE, e, null), kind = g.userData.kind;
    seen.add(kind + e.sub);
    assert.ok(g.children.length > 0, e.name);
    const box = new THREE.Box3().setFromObject(g), tol = 0.03;
    assert.ok(box.min.x >= e.min[0] - tol && box.max.x <= e.max[0] + tol, e.name + ' x');
    assert.ok(box.min.y >= e.min[2] - tol && box.max.y <= Math.max(e.max[2], e.min[2] + 0.02) + tol, e.name + ' z');
    assert.ok(-box.max.z >= e.min[1] - tol && -box.min.z <= e.max[1] + tol, e.name + ' y');
  }
  assert.ok(seen.size > 20);
});

test('real shapes are optional: without the locally built files every model keeps its simplified volume', () => {
  const M = sandbox.VCLMeshes, THREE = sandbox.THREE;
  assert.strictEqual(M.count(), 0);
  assert.strictEqual(M.has('prop_am_sofa_11a_3s'), false);
  assert.strictEqual(M.build(THREE, 'prop_am_sofa_11a_3s'), null);
  assert.strictEqual(typeof sandbox.VCLPreview, 'function');
});

test('Build: drawing a partition on the plan adds it, squared and on the grid; undo removes it; it is exported', () => {
  const z = S().doc.zones[0], f = S().doc.floors[0], items = S().doc.items.length;
  S().magnet = false;
  key('b');
  assert.equal(S().tool, 'build');
  // along the home's own axes, 4 m, starting 1.5 m inside
  const a = P().rad(z.angle || 0), c = Math.cos(a), s = Math.sin(a);
  const at = (u, v) => [z.x + u * c - v * s, z.y + u * s + v * c];
  const [x1, y1] = at(-2, -1), [x2, y2] = at(2, -0.9);               // not quite square: the tool squares it
  pointer('pointerdown', x1, y1); pointer('pointermove', x2, y2); pointer('pointerup', x2, y2);
  assert.equal(S().doc.walls.length, 1);
  const w = S().doc.walls[0];
  assert.equal(S().wsel, w.id);
  assert.ok(Math.abs(P().wallLength(w) - 4) < 0.08, 'about 4 m: ' + P().wallLength(w));
  const du = (w.x2 - w.x1) * -s + (w.y2 - w.y1) * c;
  assert.ok(Math.abs(du) < 0.02, 'squared with the home');
  assert.equal(w.z, f.z);
  assert.equal(P().wallCheck(w), null);
  assert.equal(S().doc.items.length, items, 'no furniture lost');
  // too short: refused, nothing added
  pointer('pointerdown', x1, y1 + 1); pointer('pointermove', x1 + 0.4, y1 + 1); pointer('pointerup', x1 + 0.4, y1 + 1);
  assert.equal(S().doc.walls.length, 1);
  // the project carries it
  const out = P().pack(S().doc);
  assert.equal(out.version, 2); assert.equal(out.walls.length, 1); assert.equal(P().check(out).ok, true);
  // select tool: click the wall, Delete removes it, undo brings it back
  key('v');
  const mx = (w.x1 + w.x2) / 2, my = (w.y1 + w.y2) / 2;
  S().wsel = null;
  pointer('pointerdown', mx, my); pointer('pointerup', mx, my);
  assert.equal(S().wsel, w.id);
  key('Delete');
  assert.equal(S().doc.walls.length, 0);
  key('z', { ctrlKey: true });
  assert.equal(S().doc.walls.length, 1);
  key('z', { ctrlKey: true });
  assert.equal(S().doc.walls.length, 0, 'undo of the drawing');
  key('y', { ctrlKey: true });
  assert.equal(S().doc.walls.length, 1);
  assert.equal(S().doc.items.length, items);
});

// ---- Alpha 18 ---------------------------------------------------------------------------------------------
// Every element below a node of the stand-in page, and the text of a node.
const walk = (node, out) => { out = out || []; if (node && typeof node === 'object') { out.push(node); for (const c of (node.children || [])) walk(c, out); } return out; };
const str = (v) => (typeof v === 'string' ? v : '');
const textOf = (node) => walk(node).map((n) => str(n.textContent) || str(n.text)).filter(Boolean).join(' ');
const click = (node) => node.listeners.click({ stopPropagation: noop, preventDefault: noop, target: node });
const button = (parent, label) => walk(parent).find((n) => n.tagName === 'BUTTON' && String(n.textContent).startsWith(label));
const sofa = () => 'prop_am_sofa_07a_3s';
// A fresh 12 x 8 m free plan with three sofas in a row, 3 m apart, nothing selected.
function threeSofas() {
  sandbox.VCLStudio.load(P().blank('free', 'Test plan', 12, 8, 2.8));
  S().magnet = false; key('v');
  for (const x of [-3, 0, 3]) sandbox.VCLStudio.place(sofa(), x, 4);
  S().sel.clear();
  return S().doc.items.map((i) => i.id);
}
const centre = (it) => P().footprint(sandbox.VCLStudio.catalog.def(it.model), it);
const item = (id) => S().doc.items.find((i) => i.id === id);

test('groups: Ctrl+G groups the selection, a click on one member selects them all, they move, undo and duplicate together', () => {
  const [a, b, c] = threeSofas();
  S().sel = new Set([a, b]);
  key('g', { ctrlKey: true });
  assert.deepEqual(JSON.parse(JSON.stringify(S().groups)), [[a, b]]);
  S().sel.clear();
  const ca = centre(item(a));
  pointer('pointerdown', ca.x, ca.y); pointer('pointerup', ca.x, ca.y);
  assert.deepEqual([...S().sel].sort(), [a, b].sort(), 'one click brings the group');
  pointer('pointerdown', ca.x, ca.y, { ctrlKey: true }); pointer('pointerup', ca.x, ca.y, { ctrlKey: true });
  assert.deepEqual([...S().sel], [a], 'Ctrl+click picks one member');
  // the loose third sofa is not taken along
  S().sel.clear();
  const xa = item(a).x, xb = item(b).x, xc = item(c).x;
  pointer('pointerdown', ca.x, ca.y); pointer('pointermove', ca.x + 0.5, ca.y + 1); pointer('pointerup', ca.x + 0.5, ca.y + 1);
  assert.ok(Math.abs(item(a).x - (xa + 0.5)) < 0.03 && Math.abs(item(b).x - (xb + 0.5)) < 0.03, 'the group moved as one');
  assert.equal(item(c).x, xc);
  key('z', { ctrlKey: true });
  assert.equal(item(a).x, xa); assert.equal(item(b).x, xb);
  assert.equal(S().groups.length, 1, 'undo of a move keeps the group');
  // duplicate: the copy is a group of its own
  S().sel = new Set([a, b]);
  key('d', { ctrlKey: true });
  assert.equal(S().doc.items.length, 5); assert.equal(S().groups.length, 2);
  assert.equal(S().sel.size, 2); assert.ok(!S().sel.has(a));
  key('z', { ctrlKey: true });
  assert.equal(S().doc.items.length, 3); assert.equal(S().groups.length, 1);
  // kept in the Studio's own storage as positions, never in the project
  assert.deepEqual(JSON.parse(storage.get('vcl-studio/groups')).groups, [[0, 1]]);
  assert.equal('groups' in JSON.parse(storage.get('vcl-studio/current')), false);
  // deleting a member dissolves a group of two; undo brings both back
  S().sel = new Set([a]);
  key('Delete');
  assert.equal(S().groups.length, 0);
  key('z', { ctrlKey: true });
  assert.equal(S().doc.items.length, 3); assert.equal(S().groups.length, 1);
  // ungroup, and undo of the grouping itself
  S().sel = new Set([a, b]);
  key('g', { ctrlKey: true, shiftKey: true });
  assert.equal(S().groups.length, 0);
  key('z', { ctrlKey: true });
  assert.equal(S().groups.length, 1);
  // a box around one member takes the whole group
  S().sel.clear();
  pointer('pointerdown', xa - 1.4, 2.5); pointer('pointermove', xa + 1.4, 5.5); pointer('pointerup', xa + 1.4, 5.5);
  assert.deepEqual([...S().sel].sort(), [a, b].sort());
});

test('grid: the step is free from 1 to 200 cm, moves and arrow keys follow it, and the settings are kept', () => {
  const [a] = threeSofas();
  const step = byId['opt-step'];
  step.onchange({ target: step, }); // unchanged value: still a valid step
  const set = (v) => { step.value = v; step.onchange({ target: step }); return S().step; };
  assert.equal(set('25'), 0.25); assert.equal(step.value, '25');
  assert.equal(set('0'), 0.01); assert.equal(set('999'), 2); assert.equal(set('abc'), 0.05); assert.equal(set('12,4'), 0.12);
  assert.equal(set('25'), 0.25);
  assert.equal(JSON.parse(storage.get('vcl-studio/settings')).step, 0.25);
  S().sel = new Set([a]);
  const x0 = item(a).x;
  key('ArrowRight');
  assert.ok(Math.abs(item(a).x - (x0 + 0.25)) < 1e-9, 'one step');
  const ca = centre(item(a));
  pointer('pointerdown', ca.x, ca.y); pointer('pointermove', ca.x + 0.61, ca.y + 0.36); pointer('pointerup', ca.x + 0.61, ca.y + 0.36);
  const onGrid = (v) => Math.abs(v / 0.25 - Math.round(v / 0.25)) < 1e-6;
  assert.ok(onGrid(item(a).x) && onGrid(item(a).y), 'dropped on the 25 cm grid: ' + item(a).x + ', ' + item(a).y);
  for (const id of ['opt-show-grid', 'opt-dims', 'opt-grid', 'opt-magnet']) { byId[id].onchange({ target: { checked: false } }); }
  assert.deepEqual(JSON.parse(storage.get('vcl-studio/settings')), { magnet: false, grid: false, step: 0.25, showGrid: false, dims: false, planDims: true, planLamps: false });
  for (const id of ['opt-show-grid', 'opt-dims', 'opt-grid']) { byId[id].onchange({ target: { checked: true } }); }
  set('5');
});

test('measures: the free distances of the selected piece add up to the room, several pieces give the room they take', () => {
  const [a, b] = threeSofas();
  S().sel = new Set([a]);
  const m = sandbox.VCLStudio.measuresOf(S().doc.floors[0]);
  const e = sandbox.VCLStudio.catalog.def(item(a).model), w = e.max[0] - e.min[0], d = e.max[1] - e.min[1];
  const all = P().clearances(S().doc.zones[0], m.box);
  assert.ok(Math.abs(all[0].d + all[1].d + w - 12) < 0.021 && Math.abs(all[2].d + all[3].d + d - 8) < 0.021, 'left + piece + right = 12 m, front + piece + back = 8 m');
  assert.ok(m.gaps.length === 4 && m.gaps.every((g) => g.d > 0));
  S().sel = new Set([a, b]);
  const two = sandbox.VCLStudio.measuresOf(S().doc.floors[0]);
  assert.ok(Math.abs(two.extent.w - (3 + w)) < 0.021 && Math.abs(two.extent.d - d) < 0.021);
  S().sel.clear();
  assert.equal(sandbox.VCLStudio.measuresOf(S().doc.floors[0]), null);
});

test('catalogue: the items placed last are listed under "Recent", newest first, without doubles, and are kept', () => {
  threeSofas();
  const lamp = sandbox.VCLStudio.catalog.entries.find((e) => /lamp/.test(e.models[0]) && e.max[0] - e.min[0] < 0.4 && e.max[1] - e.min[1] < 0.4).models[0];
  sandbox.VCLStudio.place(lamp, 1, 1);
  sandbox.VCLStudio.place(sofa(), 2, 2);
  sandbox.VCLStudio.place(lamp, 3, 1);
  assert.deepEqual(JSON.parse(JSON.stringify(S().recent.slice(0, 2))), [lamp, sofa()]);
  assert.equal(S().recent.filter((m) => m === lamp).length, 1);
  assert.deepEqual(JSON.parse(storage.get('vcl-studio/recent')).slice(0, 2), [lamp, sofa()]);
  click(button(byId.cats, 'Recent'));
  assert.equal(S().recentOnly, true);
  assert.equal(byId.entries.children.length, S().recent.length);
  assert.ok(textOf(byId.entries.children[0]).includes(sandbox.VCLStudio.catalog.def(lamp).name));
  click(button(byId.cats, 'All'));
  assert.equal(S().recentOnly, false);
});

test('ready-made sets: choosing a kind of room lists its sets, and "Place" puts one down as a group that one undo takes away', () => {
  const box = () => byId.sets, buttons = (t) => walk(box()).filter((n) => n.tagName === 'BUTTON' && n.textContent === t);
  const before = S().doc.items.length, groups = S().groups.length;
  click(buttons('Bedroom')[0]);
  const list = P().Sets.list('Bedroom');
  assert.equal(buttons('Place').length, list.length);
  click(buttons('Place')[0]);
  assert.equal(S().doc.items.length, before + list[0].count); assert.equal(S().groups.length, groups + 1);
  assert.equal(S().groups[groups].length, list[0].count);
  key('z', { ctrlKey: true });
  assert.equal(S().doc.items.length, before); assert.equal(S().groups.length, groups);
});

test('my projects: "save as" names a project, each save keeps the state it replaces, at most 5 versions', () => {
  const [a] = threeSofas();
  S().sel = new Set([a, S().doc.items[1].id]); key('g', { ctrlKey: true });
  assert.equal(sandbox.VCLStudio.saveLocal('Plan A'), true);
  const read = () => JSON.parse(storage.get('vcl-studio/projects'))['Plan A'];
  assert.equal(read().project.items.length, 3); assert.deepEqual(read().versions, []); assert.deepEqual(read().groups, [[0, 1]]);
  assert.equal(S().dirty, false);
  sandbox.VCLStudio.saveLocal();                                   // nothing changed: no version
  assert.deepEqual(read().versions, []);
  sandbox.VCLStudio.place(sofa(), 0, 1);
  key('s', { ctrlKey: true });                                     // Ctrl+S keeps the name
  assert.equal(read().project.items.length, 4);
  assert.equal(read().versions.length, 1); assert.equal(read().versions[0].project.items.length, 3);
  assert.equal(P().check(read().versions[0].project).ok, true);
  for (let i = 0; i < 7; i++) { sandbox.VCLStudio.place(sofa(), -4 + i, 6.5); sandbox.VCLStudio.saveLocal(); }
  assert.equal(read().versions.length, 5);
  assert.equal(read().versions[0].project.items.length, 10, 'the newest version first');
  // the list shows them, and an earlier version opens with its groups
  sandbox.VCLStudio.showProjects();
  const opens = walk(byId['dialog-body']).filter((n) => n.tagName === 'BUTTON' && n.textContent === 'Open this version');
  assert.equal(opens.length, 5);
  click(opens[4]);
  assert.equal(S().doc.items.length, 6); assert.equal(S().groups.length, 1); assert.equal(S().name, 'Plan A');
});

// ---- the link with the game, on a stand-in for studio/serve.py (same answers; the real one is checked by serve.py --check)
const game = { link: 2, running: false, outbox: {}, inbox: {}, posts: [], backups: [], gets: 0, layouts: {}, status: {}, remote: null };
const revOf = (p) => 'r' + JSON.stringify(p).length + ':' + JSON.stringify(p.items);
sandbox.location = { protocol: 'http:' };
sandbox.fetch = async (url, o) => {
  const reply = (status, value) => ({ status, ok: status === 200, json: async () => JSON.parse(JSON.stringify(value)) });
  if (!o || !o.method) {
    game.gets++;
    if (url.startsWith('/api/backups?id=')) { const b = game.backups.find((x) => x.id === decodeURIComponent(url.split('=')[1])); return b ? reply(200, Object.assign({ ok: true }, b)) : reply(404, { ok: false }); }
    if (url === '/api/backups') return reply(200, { ok: true, backups: game.backups.map((b) => Object.assign({}, b, { project: undefined })) });
    if (url === '/api/buildings') return reply(200, { ok: true, running: game.running, layouts: game.layouts, status: game.status });
    if (url === '/api/remote') return game.remote ? reply(200, Object.assign({ ok: true, running: game.running }, game.remote)) : reply(404, { ok: false });
    const rev = {}; for (const k of Object.keys(game.outbox)) rev[k] = revOf(game.outbox[k]);
    return reply(200, { ok: true, link: game.link, present: true, running: game.running, projects: game.outbox, skipped: {}, waiting: Object.keys(game.inbox).sort(), rev, waiting_rev: {} });
  }
  const body = JSON.parse(o.body);
  game.posts.push({ url, body, headers: o.headers });
  if (game.running) return reply(409, { ok: false, code: 'running' });
  if (url === '/api/buildings') {
    // as studio/serve.py: a known building, a well-formed text, doors and rooms that exist (no geometry)
    const known = sandbox.VCL_BUILDINGS.find((b) => b.id === body.building);
    if (!known) return reply(400, { ok: false, code: 'unknown_building' });
    if (body.layout !== null) {
      // (a room is a ready-made room number, or a custom room "c<left>_<right>_<depth>" in centimetres; never both kinds)
      if (typeof body.layout !== 'string' || body.layout.length > 120 || !/^1\/\d+:(\d+|c-?\d+_-?\d+_\d+)(,\d+:(\d+|c-?\d+_-?\d+_\d+))*\/(-?\d+(,-?\d+)*)?$/.test(body.layout)) return reply(400, { ok: false, code: 'bad_layout' });
      const units = body.layout.split('/')[1].split(',').map((u) => u.split(':')).map((u) => [Number(u[0]), u[1].startsWith('c') ? 'c' : Number(u[1])]);
      if (units.some((u) => u[0] < 1 || u[0] > known.doors.length)) return reply(400, { ok: false, code: 'bad_door' });
      if (units.some((u) => u[1] === 'c') && !units.every((u) => u[1] === 'c')) return reply(400, { ok: false, code: 'mixed' });
      if (units.some((u) => u[1] !== 'c' && (u[1] < 1 || u[1] > known.kits.length))) return reply(400, { ok: false, code: 'bad_kit' });
    }
    const previous = game.layouts[body.building] || null;
    if (body.layout === null) delete game.layouts[body.building]; else game.layouts[body.building] = body.layout;
    return reply(200, { ok: true, building: body.building, layout: body.layout, previous, changed: previous !== body.layout });
  }
  if (url === '/api/remote') {
    // as studio/serve.py: a home the game told and that the loaded save does not own, or a door of a building; a
    // size the game builds (3 to 25 m, on the half metre); null takes the order back
    const R = game.remote;
    const target = typeof body.target === 'string' && (/^remote\.[1-9]\d{0,2}$/.test(body.target) ? 'home' : (/^[a-z0-9][a-z0-9_.-]{0,39}@[1-4]$/.test(body.target) ? 'door' : null));
    if (!target) return reply(400, { ok: false, code: 'bad_target' });
    if (body.size !== null && !(typeof body.size === 'string' && /^\d{3,4}x\d{3,4}$/.test(body.size) && body.size.split('x').every((v) => v >= 300 && v <= 2500 && v % 50 === 0))) return reply(400, { ok: false, code: 'bad_size' });
    if (body.size !== null && target === 'home') {
      const h = R && R.homes[body.target];
      if (!h) return reply(400, { ok: false, code: 'unknown_home' });
      if (h.owned) return reply(400, { ok: false, code: 'owned' });
    }
    if (body.size !== null && target === 'door' && !sandbox.VCL_BUILDINGS.some((b) => b.id === body.target.split('@')[0])) return reply(400, { ok: false, code: 'unknown_building' });
    if (!R || !R.mode) return reply(400, { ok: false, code: 'no_report' });
    const previous = R.orders[body.target] || null;
    if (body.size === null) delete R.orders[body.target]; else R.orders[body.target] = body.size;
    return reply(200, { ok: true, target: body.target, size: body.size, previous, changed: previous !== body.size, mode: R.mode });
  }
  if (url === '/api/restore') { const b = game.backups.find((x) => x.id === body.id); if (!b) return reply(404, { ok: false, code: 'unknown' }); game.inbox[b.property] = b.project; return reply(200, { ok: true, id: b.property, items: b.items, kept: ['k2'], replaced: true }); }
  const p = body.project, id = p.property.id, cur = game.outbox[id];
  if (body.base && cur && revOf(cur) !== body.base && !body.force) return reply(409, { ok: false, code: 'stale', rev: revOf(cur) });
  const replaced = !!game.inbox[id];
  game.inbox[id] = p;
  return reply(200, { ok: true, id, items: p.items.length, kept: cur ? ['k1'] : [], replaced });
};
const settle = async () => { for (let i = 0; i < 30; i++) await Promise.resolve(); };
const cells = () => walk(byId['dialog-body']).filter((n) => n.tagName === 'TR').map((tr) => tr.children.map((c) => c.textContent));
const labels = () => byId['dialog-buttons'].children.map((b) => b.textContent);
const toastText = () => byId.toast.textContent;

async function atest(name, fn) {
  try { await fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; }
}

(async () => {
  await atest('game link: the buttons appear when the page comes from the local server', async () => {
    for (const id of ['btn-to-game', 'btn-from-game', 'btn-backups']) sandbox.document.getElementById(id).hidden = true;      // as in index.html
    await sandbox.VCLStudio.gameInit();
    assert.equal(byId['btn-to-game'].hidden, false); assert.equal(byId['btn-from-game'].hidden, false); assert.equal(byId['btn-backups'].hidden, false);
  });

  let home;
  await atest('"From the game" asks before replacing unsaved work, loads the home and remembers which export it came from', async () => {
    threeSofas();
    home = P().pack(S().doc);                                     // what the game "exported": three sofas, no partition
    home.walls = [];
    game.outbox = { free: home };
    sandbox.VCLStudio.place(sofa(), 0, 1);                        // unsaved work in the Studio
    await sandbox.VCLStudio.fromGame();
    assert.equal(S().doc.items.length, 4, 'nothing replaced before the answer');
    assert.deepEqual(labels(), ['Cancel', 'Replace']);
    click(button(byId['dialog-buttons'], 'Replace'));
    assert.equal(S().doc.items.length, 3);
    assert.equal(JSON.parse(storage.get('vcl-studio/game-base')).free.rev, revOf(home));
    assert.equal(S().dirty, false);
  });

  await atest('"Send to the game" first shows what changes and writes nothing until it is confirmed', async () => {
    const ids = S().doc.items.map((i) => i.id);
    S().sel = new Set([ids[0]]); key('ArrowRight');               // one moved
    S().sel = new Set([ids[2]]); key('Delete');                   // one removed
    const lamp = sandbox.VCLStudio.catalog.entries.find((e) => /lamp/.test(e.models[0]) && e.max[0] - e.min[0] < 0.4 && e.max[1] - e.min[1] < 0.4).models[0];
    sandbox.VCLStudio.place(lamp, 0, 1); sandbox.VCLStudio.place(lamp, 2, 1);                     // two added, of another model
    S().tool = 'build'; key('b');
    pointer('pointerdown', -2, 6); pointer('pointermove', 2, 6); pointer('pointerup', 2, 6);       // one partition
    key('v');
    assert.equal(S().doc.walls.length, 1);
    game.posts.length = 0;
    await sandbox.VCLStudio.toGame();
    assert.equal(game.posts.length, 0, 'nothing is sent by the click on "Send to the game" itself');
    assert.deepEqual(cells(), [['', 'Added', 'Moved or changed', 'Removed', 'Unchanged'], ['Furniture', '2', '1', '1', '1'], ['Partitions', '1', '0', '0', '0']]);
    assert.deepEqual(labels(), ['Cancel', 'Send to the game']);
    click(button(byId['dialog-buttons'], 'Cancel'));
    await settle();
    assert.equal(game.posts.length, 0); assert.deepEqual(game.inbox, {});
    await sandbox.VCLStudio.toGame();
    click(button(byId['dialog-buttons'], 'Send to the game'));
    await settle();
    assert.equal(game.posts.length, 1);
    const sent = game.posts[0];
    assert.equal(sent.url, '/api/game'); assert.equal(sent.headers['X-VCL-Studio'], '1');
    assert.equal(sent.body.base, revOf(home)); assert.equal(sent.body.force, false);
    assert.equal(P().check(sent.body.project).ok, true);
    assert.equal(sent.body.project.items.length, 4); assert.equal(sent.body.project.walls.length, 1);
    assert.deepEqual(Object.keys(sent.body.project).sort(), ['floors', 'format', 'frame', 'items', 'meta', 'models', 'property', 'version', 'walls', 'zones'], 'only the fields of the project format');
    assert.ok(toastText().startsWith('Sent to the game: 4 items, 1 partition. 1 backup kept.'), toastText());
    // a second look: the same project is now waiting, and the screen says so
    await sandbox.VCLStudio.toGame();
    assert.ok(textOf(byId['dialog-body']).includes('already waiting'));
    click(button(byId['dialog-buttons'], 'Cancel'));
  });

  await atest('the game running: the send is refused before anything, with the reason', async () => {
    game.running = true; game.posts.length = 0;
    await sandbox.VCLStudio.toGame();
    assert.ok(textOf(byId['dialog-body']).includes('The game is running'));
    assert.deepEqual(labels(), ['Close']);
    assert.equal(game.posts.length, 0);
    game.running = false;
  });

  await atest('the game exported the home again: the Studio warns, offers the newer version, and only forces on request', async () => {
    const newer = JSON.parse(JSON.stringify(home)); newer.items.push([1, 4, 6, 0, 0, 0]);
    game.outbox = { free: newer }; game.posts.length = 0;
    await sandbox.VCLStudio.toGame();
    assert.ok(textOf(byId['dialog-body']).includes('exported this home again'));
    assert.deepEqual(labels(), ['Cancel', 'Load the newer version', 'Send anyway']);
    assert.equal(game.posts.length, 0);
    click(button(byId['dialog-buttons'], 'Send anyway'));
    await settle();
    assert.equal(game.posts.length, 1); assert.equal(game.posts[0].body.force, true); assert.equal(game.posts[0].body.base, revOf(home));
    // the other way: take the newer version
    await sandbox.VCLStudio.toGame();
    click(button(byId['dialog-buttons'], 'Load the newer version'));
    assert.equal(S().doc.items.length, 4);
    assert.equal(JSON.parse(storage.get('vcl-studio/game-base')).free.rev, revOf(newer));
    await sandbox.VCLStudio.toGame();
    assert.deepEqual(labels(), ['Cancel', 'Send to the game']);
    assert.ok(textOf(byId['dialog-body']).includes('Nothing differs'));
    click(button(byId['dialog-buttons'], 'Cancel'));
  });

  await atest('a home the game never exported is sent whole, and said to be so; another home is never compared with this one', async () => {
    game.outbox = { 'other.home': home }; game.posts.length = 0; const was = S().doc.property.id; S().doc.property.id = 'lost.home';
    await sandbox.VCLStudio.toGame();
    assert.equal(cells().length, 0, 'no comparison with another home');
    assert.ok(textOf(byId['dialog-body']).includes('has not exported this home'));
    assert.ok(textOf(byId['dialog-body']).includes('not one of the homes of the game'));
    click(button(byId['dialog-buttons'], 'Cancel'));
    assert.equal(game.posts.length, 0); S().doc.property.id = was;
  });

  await atest('a plan made for no home of the game: nothing is sent to nobody; the player chooses the home, and the plan is sent to that one', async () => {
    const there = JSON.parse(JSON.stringify(home)); there.property = { id: 'other.home', name: 'Ocean flat' }; for (const z of there.zones) z.x += 1;
    game.outbox = { 'other.home': there }; game.posts.length = 0; const before = JSON.stringify(P().pack(S().doc)), n = S().doc.items.length, xs = P().expand(P().pack(S().doc)).items.map((i) => i.x);
    await sandbox.VCLStudio.toGame(); await settle();
    assert.ok(textOf(byId['dialog-body']).includes('Which home gets this plan?') && textOf(byId['dialog-body']).includes('Ocean flat')); assert.equal(game.posts.length, 0); assert.deepEqual(labels(), ['Cancel', 'A new home: Buildings']);
    click(button(byId['dialog-body'], 'Choose')); await settle(); assert.ok(textOf(byId['dialog-body']).includes('Send this plan to "Ocean flat"')); assert.ok(cells().length > 0, 'compared with that home'); assert.equal(game.posts.length, 0);
    const go = labels().find((t) => /^Send/.test(t)); click(button(byId['dialog-buttons'], go)); await settle(); assert.equal(game.posts.length, 1);
    const sent = game.posts[0].body.project; assert.deepEqual([sent.property.id, sent.property.name, sent.items.length], ['other.home', 'Ocean flat', n]); assert.equal(P().check(sent).ok, true); assert.deepEqual(sent.zones, there.zones);
    P().expand(sent).items.forEach((i, k) => assert.ok(Math.abs(i.x - xs[k] - 1) < 0.011, 'laid where that room is')); assert.equal(JSON.stringify(P().pack(S().doc)), before, 'the open plan is not changed');
    game.outbox = {}; await sandbox.VCLStudio.toGame(); await settle(); assert.ok(textOf(byId['dialog-body']).includes('about no home yet')); click(button(byId['dialog-buttons'], 'Cancel')); game.inbox = {};
  });

  await atest('backups: listed, opened in the Studio without sending, restored only after a confirmation', async () => {
    const old = JSON.parse(JSON.stringify(home)); old.items = old.items.slice(0, 1);
    game.backups = [{ id: '20261224-101500-00.inbox.free', at: '2026-12-24T10:15:00', side: 'inbox', reason: 'send', rev: 'x', property: 'free', name: 'Test plan', items: 1, walls: 0, project: old },
      { id: '20261224-090000-00.outbox.other', at: '2026-12-24T09:00:00', side: 'outbox', reason: 'send', rev: 'y', property: 'other.home', name: 'Other', items: 3, walls: null, project: home }];
    game.posts.length = 0;
    await sandbox.VCLStudio.showBackups();
    const text = textOf(byId['dialog-body']);
    assert.ok(text.includes('2026-12-24 10:15:00') && text.includes('replaced before the game imported it') && text.includes('the home as the game had exported it'));
    const quick = button(byId['dialog-body'], 'Restore previous version of "Test plan"');
    assert.ok(quick, 'the quick action is for the home that is open');
    click(walk(byId['dialog-body']).filter((n) => n.tagName === 'BUTTON' && n.textContent === 'Open in the Studio')[0]);
    await settle();
    assert.equal(S().doc.items.length, 1); assert.equal(game.posts.length, 0);
    assert.equal(JSON.parse(storage.get('vcl-studio/game-base')).free, undefined, 'a backup is not the current export');
    await sandbox.VCLStudio.showBackups();
    click(button(byId['dialog-body'], 'Restore previous version'));
    assert.equal(game.posts.length, 0, 'asks first');
    assert.deepEqual(labels(), ['Cancel', 'Restore']);
    click(button(byId['dialog-buttons'], 'Restore'));
    await settle();
    assert.deepEqual(game.posts.map((q) => [q.url, q.body]), [['/api/restore', { id: '20261224-101500-00.inbox.free' }]]);
    assert.ok(toastText().startsWith('Restored: 1 item waiting'));
    game.running = true;
    await sandbox.VCLStudio.showBackups();
    click(button(byId['dialog-body'], 'Restore previous version'));
    click(button(byId['dialog-buttons'], 'Restore'));
    await settle();
    assert.ok(toastText().includes('The game is running'));
    game.running = false;
  });

  // ---- buildings and layouts ---------------------------------------------------------------------------------
  const B = () => sandbox.VCLStudio.buildings[0];
  const homeIds = () => Array.from(sandbox.VCLStudio.homes(), (p) => p.property.id);
  const layoutNow = () => sandbox.VCLStudio.layoutOf(B()).text;
  const read = (k) => JSON.parse(storage.get(k));
  const dialogText = () => textOf(byId['dialog-body']);
  let two, smallSecond;
  const A1 = 'borough.apt1', A2 = 'borough.apt2';

  test('buildings: the layouts offered are the ones of the data, and the chosen one decides which homes exist', () => {
    const b = B();
    assert.equal(b.id, 'borough');
    assert.deepEqual(JSON.parse(JSON.stringify(b.layouts.map((l) => l.text))), JSON.parse(JSON.stringify(sandbox.VCL_BUILDINGS[0].layouts.map((l) => l.text))));
    two = b.layouts.find((l) => l.units.length === 2 && l.units[1].kit === 1);          // 5 m room + 8.5 m room
    smallSecond = b.layouts.find((l) => l.units.length === 2 && l.units[1].kit === 4);  // 5 m room + 5 m room
    assert.ok(two && smallSecond);
    // start clean: an empty free plan open, nothing kept for the building
    sandbox.VCLStudio.load(P().blank('free', 'Scratch', 8, 6, 2.8));
    storage.delete('vcl-studio/work'); storage.delete('vcl-studio/projects'); storage.delete('vcl-studio/layouts');
    assert.equal(layoutNow(), b.default);
    const others = Array.from(sandbox.VCL_PROPERTIES, (p) => p.property.id).filter((id) => !id.startsWith('borough.'));
    assert.deepEqual(homeIds(), [A1].concat(others));
    sandbox.VCLStudio.chooseLayout(b, 'not a layout');
    assert.equal(layoutNow(), b.default, 'a text that is not in the data is refused');
    sandbox.VCLStudio.chooseLayout(b, two.text);
    assert.equal(layoutNow(), two.text);
    assert.deepEqual(read('vcl-studio/layouts'), { borough: two.text });
    assert.deepEqual(homeIds(), [A1, A2].concat(others), 'two Borough homes, the other homes unchanged');
    const [h1, h2] = sandbox.VCLStudio.homes();
    assert.ok(Math.hypot(h1.frame.x - h2.frame.x, h1.frame.y - h2.frame.y) > 3, 'each apartment has its own origin');
    // the home list of the page shows them
    const options = byId.property.children.map((o) => o.attrs.value);
    assert.deepEqual(options, [A1, A2].concat(others, sandbox.VCLStudio.state.doc.property.id === 'free' ? ['__free', '__new'] : ['__new']), 'then the way to a new apartment, always there');
  });

  test('buildings: each apartment keeps its own furniture, partitions, working copy and saved project', () => {
    assert.equal(sandbox.VCLStudio.openHome(A1), true);
    assert.equal(S().doc.property.id, A1); assert.equal(S().doc.items.length, 0);
    S().magnet = false; key('v');
    sandbox.VCLStudio.place(sofa(), -1, 3); sandbox.VCLStudio.place(sofa(), -3, 3);
    key('b'); pointer('pointerdown', -3.5, 4); pointer('pointermove', -0.5, 4); pointer('pointerup', -0.5, 4); key('v');
    assert.equal(S().doc.items.length, 2); assert.equal(S().doc.walls.length, 1);
    assert.equal(S().audit.outside.size, 0);
    sandbox.VCLStudio.saveLocal();
    // the other apartment starts empty, in its own room
    byId.property.value = A2; byId.property.onchange();              // through the home list of the page
    assert.equal(S().doc.property.id, A2);
    assert.equal(S().doc.items.length, 0); assert.equal(S().doc.walls.length, 0);
    assert.equal(S().doc.zones[0].hx, two.units[1].project.zones[0].hx);
    const lamp = sandbox.VCLStudio.catalog.entries.find((e) => /lamp/.test(e.models[0]) && e.max[0] - e.min[0] < 0.4 && e.max[1] - e.min[1] < 0.4).models[0];
    sandbox.VCLStudio.place(lamp, -7, 3); sandbox.VCLStudio.place(lamp, -1, 3); sandbox.VCLStudio.place(lamp, -6.5, 4);
    key('b'); pointer('pointerdown', -7.5, 3.5); pointer('pointermove', -5.5, 3.5); pointer('pointerup', -5.5, 3.5); key('v');
    assert.equal(S().doc.items.length, 3); assert.equal(S().doc.walls.length, 1); assert.equal(S().audit.outside.size, 0);
    sandbox.VCLStudio.saveLocal();
    // back and forth: nothing mixed, nothing lost, without saving in between
    sandbox.VCLStudio.place(lamp, -2, 4);
    sandbox.VCLStudio.openHome(A1);
    assert.equal(S().doc.items.length, 2); assert.equal(S().doc.walls.length, 1); assert.ok(S().doc.items.every((i) => i.model === sofa()));
    sandbox.VCLStudio.openHome(A2);
    assert.equal(S().doc.items.length, 4); assert.ok(S().doc.items.every((i) => i.model === lamp));
    const work = read('vcl-studio/work'), saved = read('vcl-studio/projects');
    assert.equal(work[A1].project.items.length, 2); assert.equal(work[A2].project.items.length, 4);
    assert.equal(work[A1].project.property.id, A1); assert.equal(work[A2].project.walls.length, 1);
    assert.deepEqual(Object.keys(saved).sort(), ['The Borough - Apartment 1', 'The Borough - Apartment 2']);
    assert.equal(saved['The Borough - Apartment 1'].project.items.length, 2); assert.equal(saved['The Borough - Apartment 2'].project.items.length, 3);
    sandbox.VCLStudio.saveLocal();
    assert.equal(read('vcl-studio/projects')['The Borough - Apartment 2'].versions.length, 1, 'versions are per project');
    assert.equal(read('vcl-studio/projects')['The Borough - Apartment 1'].versions.length, 0);
  });

  test('buildings: a smaller room keeps every piece and partition, says how many are outside, and can be cancelled', () => {
    S().sel = new Set([S().doc.items[0].id]); key('ArrowRight'); key('ArrowLeft'); S().sel.clear();      // two steps to undo, nothing moved
    const b = B(), zonesBefore = JSON.stringify(S().doc.zones);
    sandbox.VCLStudio.chooseLayout(b, smallSecond.text);
    assert.equal(layoutNow(), two.text, 'nothing changes before the answer');
    assert.deepEqual(labels(), ['Cancel', 'Change the layout']);
    const text = dialogText();
    assert.ok(text.includes('"The Borough - Apartment 2" (open now, 4 pieces and 1 partition) gets another room. 2 pieces and 1 partition would be outside it.'), text);
    assert.ok(text.includes('saved as "The Borough - Apartment 2", 4 pieces and 1 partition'), text);
    assert.ok(!text.includes('Apartment 1'), 'the apartment whose room does not change is not concerned');
    assert.ok(text.includes('Nothing is deleted'));
    click(button(byId['dialog-buttons'], 'Cancel'));
    assert.equal(layoutNow(), two.text); assert.equal(JSON.stringify(S().doc.zones), zonesBefore);
    assert.deepEqual(read('vcl-studio/layouts'), { borough: two.text });
    assert.equal(read('vcl-studio/projects')['The Borough - Apartment 2'].project.zones[0].hx, two.units[1].project.zones[0].hx);
    // confirmed
    const rows = JSON.stringify(P().pack(S().doc).items);
    sandbox.VCLStudio.chooseLayout(b, smallSecond.text);
    click(button(byId['dialog-buttons'], 'Change the layout'));
    assert.equal(layoutNow(), smallSecond.text);
    assert.equal(S().doc.property.id, A2);
    assert.equal(JSON.stringify(P().pack(S().doc).items), rows, 'every piece is where it was');
    assert.equal(S().doc.walls.length, 1);
    assert.equal(S().doc.zones[0].hx, smallSecond.units[1].project.zones[0].hx);
    assert.equal(S().audit.outside.size, 2);
    assert.ok(toastText().includes('2 pieces and 1 partition are now outside the room'), toastText());
    assert.equal(S().history.canUndo(), true, 'the history of the open apartment is kept');
    const saved = read('vcl-studio/projects')['The Borough - Apartment 2'];
    assert.equal(saved.project.zones[0].hx, smallSecond.units[1].project.zones[0].hx); assert.equal(saved.project.items.length, 4); assert.equal(saved.project.walls.length, 1);
    assert.equal(read('vcl-studio/work')[A1].project.items.length, 2, 'the other apartment is untouched');
    // a layout without apartment 2: its project is kept, and comes back with a layout that has it
    sandbox.VCLStudio.chooseLayout(b, b.default);
    assert.ok(dialogText().includes('"The Borough - Apartment 2" (open now, 4 pieces and 1 partition) is not part of this layout'), dialogText());
    assert.ok(dialogText().includes('"The Borough - Apartment 1" (working copy, 2 pieces and 1 partition) gets another room. Everything still fits in it.'), dialogText());
    click(button(byId['dialog-buttons'], 'Change the layout'));
    assert.equal(layoutNow(), b.default);
    assert.equal(S().doc.property.id, A1, 'the open home is one that exists');
    assert.ok(textOf(byId.audit).includes('Measured in the game.'), textOf(byId.audit));
    assert.equal(S().doc.items.length, 2);
    assert.ok(!homeIds().includes(A2));
    assert.equal(read('vcl-studio/work')[A2].project.items.length, 4, 'kept');
    sandbox.VCLStudio.chooseLayout(b, two.text);
    click(button(byId['dialog-buttons'], 'Change the layout'));
    sandbox.VCLStudio.openHome(A2);
    sandbox.VCLStudio.openHome(A1);
    assert.ok(textOf(byId.audit).includes('Computed room') && !textOf(byId.audit).includes('Measured in the game.'), 'a computed room is never said to be measured: ' + textOf(byId.audit));
    assert.ok(P().pack(S().doc).meta.note.includes('Computed room'));
    sandbox.VCLStudio.openHome(A2);
    assert.equal(JSON.stringify(P().pack(S().doc).items), rows, 'apartment 2 is back, as it was');
    assert.equal(S().audit.outside.size, 0);
    // opening a file made for another room: fitted to the chosen layout, with the count
    const other = JSON.parse(JSON.stringify(smallSecond.units[1].project));
    other.models = [sofa()]; other.items = [[1, -1, 3, -1, 0, 0]];
    sandbox.VCLStudio.load(other);
    assert.equal(S().doc.zones[0].hx, two.units[1].project.zones[0].hx);
    assert.ok(toastText().includes('made for another room') && toastText().includes('Everything is still inside'), toastText());
    // (that file is now the working copy of apartment 2.) Without a working copy, a home opens on the project
    // last saved for it, under its name
    const work = read('vcl-studio/work'); delete work[A2]; storage.set('vcl-studio/work', JSON.stringify(work));
    sandbox.VCLStudio.openHome(A1);
    sandbox.VCLStudio.openHome(A2);
    assert.equal(S().doc.items.length, 4); assert.equal(S().name, 'The Borough - Apartment 2');
    sandbox.VCLStudio.openHome(A1);
  });

  await atest('buildings: the dialog shows the volume, the doors, the rooms of the layout looked at, and opens each apartment', async () => {
    const b = B();
    game.layouts = {}; game.posts.length = 0;
    await sandbox.VCLStudio.showBuildings();
    let text = dialogText();
    for (const part of ['The Borough', 'Empty volume', 'Door 1', 'Door 2', 'Apartment 1', 'Apartment 2', 'Corridor', 'computed, not yet seen in game', '$130,000', '$250,000', 'Living room 8.5 m', '34.2 m²'])
      assert.ok(text.includes(part), part + ' / ' + text);
    const cards = () => walk(byId['dialog-body']).filter((n) => n.tagName === 'BUTTON' && String(n.className).startsWith('lcard'));
    assert.equal(cards().length, b.layouts.length, 'one card per layout of the data');
    assert.deepEqual(cards().map((c) => c.children[0].textContent), Array.from(b.layouts, (l) => l.label));
    assert.equal(cards().filter((c) => textOf(c).includes('chosen in the Studio')).length, 1);
    assert.ok(textOf(cards().find((c) => textOf(c).includes('chosen in the Studio'))).includes(two.label));
    assert.ok(textOf(cards()[0]).includes('in the game'), 'the game has its default layout');
    assert.ok(text.includes('nothing was sent yet') && text.includes('They differ'));
    // rooms drawn inside the plan: positions in percent of the volume
    const rooms = walk(byId['dialog-body']).filter((n) => String(n.className).startsWith('broom'));
    assert.equal(rooms.length, 2);
    for (const r of rooms) { const m = /left:([\d.]+)%;width:([\d.]+)%;bottom:([\d.]+)%;height:([\d.]+)%/.exec(r.attrs.style); assert.ok(m && +m[1] >= 0 && +m[1] + +m[2] <= 100.01 && +m[3] + +m[4] <= 100.01, r.attrs.style); }
    // looking at another layout changes nothing
    click(cards()[0]);
    text = dialogText();
    assert.ok(text.includes('measured in the game') && !text.includes('Apartment 2'), text);
    assert.equal(layoutNow(), two.text);
    assert.ok(button(byId['dialog-body'], 'Use this layout'));
    assert.equal(button(byId['dialog-body'], 'Open apartment'), undefined, 'apartments open from the chosen layout only');
    assert.equal(button(byId['dialog-body'], 'Send this layout to the game'), undefined);
    click(cards().find((c) => textOf(c).includes('chosen in the Studio')));
    click(button(byId['dialog-body'], 'Open apartment 2'));
    assert.equal(S().doc.property.id, A2); assert.equal(S().doc.items.length, 4);
    assert.equal(game.posts.length, 0);
  });

  await atest('buildings: the layout is sent to the game only after a confirmation in plain words', async () => {
    const b = B();
    game.layouts = {}; game.posts.length = 0;
    await sandbox.VCLStudio.showBuildings();
    click(button(byId['dialog-body'], 'Send this layout to the game'));
    assert.equal(game.posts.length, 0, 'asks first');
    const text = dialogText();
    for (const part of ['The game must be closed', 'rebuilt at the next start of the game', 'stays stored, but is hidden until the room is big enough again', 'bought separately in the game', two.label, b.layouts[0].label])
      assert.ok(text.includes(part), part);
    assert.deepEqual(labels(), ['Cancel', 'Send the layout']);
    click(button(byId['dialog-buttons'], 'Cancel'));
    await settle();
    assert.equal(game.posts.length, 0); assert.deepEqual(game.layouts, {});
    // the game runs: refused, said
    game.running = true;
    await sandbox.VCLStudio.showBuildings();
    click(button(byId['dialog-body'], 'Send this layout to the game'));
    click(button(byId['dialog-buttons'], 'Send the layout'));
    await settle();
    assert.ok(toastText().includes('The game is running'), toastText()); assert.deepEqual(game.layouts, {});
    game.running = false; game.posts.length = 0;
    await sandbox.VCLStudio.showBuildings();
    click(button(byId['dialog-body'], 'Send this layout to the game'));
    click(button(byId['dialog-buttons'], 'Send the layout'));
    await settle();
    assert.deepEqual(game.posts.map((q) => [q.url, q.body]), [['/api/buildings', { building: 'borough', layout: two.text }]]);
    assert.equal(game.posts[0].headers['X-VCL-Studio'], '1');
    assert.deepEqual(game.layouts, { borough: two.text });
    assert.ok(toastText().includes('rebuilt at the next start'), toastText());
    // the dialog comes back up to date: nothing left to send
    assert.ok(dialogText().includes('The game already has the layout chosen in the Studio'), dialogText());
    assert.equal(button(byId['dialog-body'], 'Send this layout to the game'), undefined);
  });

  await atest('buildings: sending an apartment whose layout the game does not have warns first and offers to send the layout', async () => {
    game.layouts = {}; game.outbox = {}; game.inbox = {}; game.posts.length = 0;
    sandbox.VCLStudio.openHome(A2);
    await sandbox.VCLStudio.toGame();
    assert.ok(dialogText().includes('The game has another layout for The Borough'), dialogText());
    assert.ok(dialogText().includes('this apartment does not exist'), 'apartment 2 is unknown to a game with one apartment');
    assert.deepEqual(labels(), ['Cancel', 'Send the project only', 'Send the layout first']);
    assert.equal(game.posts.length, 0);
    click(button(byId['dialog-buttons'], 'Send the layout first'));
    assert.deepEqual(labels(), ['Cancel', 'Send the layout']);
    click(button(byId['dialog-buttons'], 'Send the layout'));
    await settle(); await settle();
    assert.deepEqual(game.posts.map((q) => q.url), ['/api/buildings'], 'the layout first; the project still waits for its own confirmation');
    assert.deepEqual(labels(), ['Cancel', 'Send to the game']);
    click(button(byId['dialog-buttons'], 'Send to the game'));
    await settle();
    assert.deepEqual(game.posts.map((q) => q.url), ['/api/buildings', '/api/game']);
    assert.equal(game.posts[1].body.project.property.id, A2);
    assert.equal(game.posts[1].body.project.items.length, 4);
    assert.deepEqual(Object.keys(game.inbox), [A2], 'only this apartment was sent');
    // same layout on both sides: no warning, straight to the preview; and apartment 1 goes on its own
    sandbox.VCLStudio.openHome(A1);
    game.posts.length = 0;
    await sandbox.VCLStudio.toGame();
    assert.deepEqual(labels(), ['Cancel', 'Send to the game']);
    click(button(byId['dialog-buttons'], 'Send to the game'));
    await settle();
    assert.equal(game.posts[0].body.project.property.id, A1); assert.equal(game.posts[0].body.project.items.length, 2);
    assert.equal(game.inbox[A2].items.length, 4, 'apartment 2 still waits, untouched');
  });

  await atest('a free plan given to an apartment whose layout differs in the game: the chosen home is kept through the warning', async () => {
    const keepDoc = JSON.stringify(P().pack(S().doc));
    const there = JSON.parse(JSON.stringify(smallSecond.units[1].project)); there.models = [sofa()]; there.items = [[1, -1, 3, -1, 0, 0]]; there.walls = [];
    game.layouts = { borough: smallSecond.text }; game.outbox = { [A2]: there }; game.inbox = {}; game.posts.length = 0;
    const free = JSON.parse(JSON.stringify(there)); free.property = { id: 'free', name: 'My plan' };
    sandbox.VCLStudio.load(free);
    await sandbox.VCLStudio.toGame(); await settle();
    const seen = [];
    for (let k = 0; k < 3; k++) {
      seen.push(textOf(byId['dialog-body']).slice(0, 40));
      click(button(byId['dialog-body'], 'Choose')); await settle();
      seen.push(textOf(byId['dialog-body']).slice(0, 40));
      click(button(byId['dialog-buttons'], 'Send the project only')); await settle();
      if (labels().includes('Send to the game') || textOf(byId['dialog-body']).includes('Send this plan to')) break;
    }
    const ok = textOf(byId['dialog-body']).includes('Send this plan to');
    click(button(byId['dialog-buttons'], 'Cancel')); sandbox.VCLStudio.load(JSON.parse(keepDoc));
    assert.ok(ok, 'never reaches the page that sends');
  });
  await atest('buildings: a home loaded from the game brings the game\'s layout into the Studio, after saying what that changes', async () => {
    const b = B();
    const exported = JSON.parse(JSON.stringify(smallSecond.units[1].project));
    exported.models = [sofa()]; exported.items = [[1, -1, 3, -1, 0, 0]]; exported.walls = [];
    game.layouts = { borough: smallSecond.text }; game.outbox = { [A2]: exported }; game.posts.length = 0;
    sandbox.VCLStudio.openHome(A1);
    await sandbox.VCLStudio.fromGame();
    assert.ok(dialogText().includes('The game has another layout for The Borough'));
    assert.deepEqual(labels(), ['Cancel', 'Use the game\'s layout and load']);
    assert.equal(layoutNow(), two.text);
    click(button(byId['dialog-buttons'], 'Use the game\'s layout and load'));
    assert.deepEqual(labels(), ['Cancel', 'Change the layout'], 'apartment 2 kept here would get a smaller room: shown first');
    click(button(byId['dialog-buttons'], 'Change the layout'));
    assert.equal(layoutNow(), smallSecond.text);
    assert.equal(S().doc.property.id, A2); assert.equal(S().doc.items.length, 1);
    assert.equal(S().doc.zones[0].hx, smallSecond.units[1].project.zones[0].hx);
    assert.equal(read('vcl-studio/game-base')[A2].rev, revOf(exported));
    assert.equal(game.posts.length, 0);
  });

  // ---- composing layouts, surveyed sites, what the game reported ----------------------------------------------
  const Lp = () => P().Layouts;
  const plain = (v) => JSON.parse(JSON.stringify(v));           // the page's objects belong to another realm
  const body = () => byId['dialog-body'];
  const having = (cls) => walk(body()).filter((n) => String(n.className).split(' ').includes(cls));
  const selects = (title) => walk(body()).filter((n) => n.tagName === 'SELECT' && String(n.attrs.title).startsWith(title));
  const doorSelect = (n) => selects('The room behind door ' + n)[0];
  const choose = (sel, value) => { sel.value = String(value); sel.listeners.change({ target: sel }); };
  const partyInputs = () => walk(body()).filter((n) => n.tagName === 'INPUT' && n.attrs.type === 'number');
  const siteButton = (name) => having('bsite').find((n) => textOf(n).includes(name));
  const tower = () => sandbox.VCLStudio.buildings.find((b) => b.id === 'testsite');
  let stateBefore;

  await atest('buildings: with many buildings, a list that can be searched and filtered; nothing is lost on the way', async () => {
    stateBefore = { layout: layoutNow(), open: S().doc.property.id };
    assert.equal(sandbox.VCLStudio.buildings.length, 93);
    assert.ok(!homeIds().some((id) => /^(testsite|shallowsite|site\d+)\./.test(id)), 'a surveyed site gives no home by itself');
    game.layouts = {}; game.status = {}; game.posts.length = 0;
    await sandbox.VCLStudio.showBuildings();
    assert.equal(byId.dialog.className, 'wide');
    assert.equal(having('bsite').length, 80, 'the list is shown by parts');
    assert.ok(dialogText().includes('93 buildings'));
    assert.ok(textOf(having('bsite')[0]).includes('The Borough') && textOf(having('bsite')[0]).includes('measured in the game'), 'the building measured in game comes first: ' + textOf(having('bsite')[0]));
    click(button(body(), 'Show 13 more'));
    assert.equal(having('bsite').length, 93);
    // the suggested order: seen in the game, then confidence A, then B, then the rest; the widest first in each class
    const names = () => having('bsite').map((n) => n.children[0].textContent);
    const classOf = (n) => (textOf(n).includes('measured in the game') ? 0 : (textOf(n).includes('confidence A') ? 2 : (textOf(n).includes('confidence B') ? 3 : 4)));
    const metres = (n) => Number(/· ([\d.]+) m/.exec(textOf(n))[1]);
    assert.equal(selects('Order of the list')[0].value, 'best', 'the suggested order is the one the list opens with');
    const rows0 = having('bsite');
    assert.deepEqual(rows0.map(classOf), [0].concat(new Array(45).fill(2), new Array(46).fill(3), [4]));
    rows0.forEach((n, i) => { if (i && classOf(n) === classOf(rows0[i - 1])) assert.ok(metres(n) <= metres(rows0[i - 1]), 'the widest first: ' + textOf(n)); });
    assert.deepEqual(names().slice(0, 4), ['The Borough', 'Survey 01', 'Survey 05', 'Survey 07']);
    assert.equal(names()[92], 'Shallow House', 'a site without a confidence letter comes last');
    assert.equal(names().indexOf('Test Tower'), 76, 'the last of the 20 m wide B sites (same class and width: by name)');
    assert.equal(names()[77], 'Survey 06', 'then the narrower B sites');
    // a site that has a layout waiting in the game, or one chosen in the Studio, comes right after the buildings seen in the game
    game.layouts = { site90: '1/1:2/' };
    await sandbox.VCLStudio.showBuildings();
    assert.deepEqual(names().slice(0, 3), ['The Borough', 'Survey 90', 'Survey 01']);
    assert.equal(names().length, 93, 'the list stays as long as it was');
    game.layouts = {};
    await sandbox.VCLStudio.showBuildings();
    assert.deepEqual(names().slice(0, 3), ['The Borough', 'Survey 01', 'Survey 05']);
    const search = walk(body()).find((n) => n.tagName === 'INPUT' && n.attrs.type === 'search');
    const type = (text) => { search.value = text; search.listeners.input({ target: search }); };
    type('test tow');
    assert.deepEqual(having('bsite').map((n) => n.children[0].textContent), ['Test Tower']);
    assert.ok(dialogText().includes('1 of 93 buildings'));
    type('little cuba');
    assert.equal(having('bsite').length, 30); assert.ok(having('bsite').every((n) => textOf(n).includes('Little Cuba')));
    type('zzz');
    assert.equal(having('bsite').length, 0); assert.ok(dialogText().includes('No building matches.'));
    type('');
    choose(selects('Seen in the game or not')[0], 'seen');
    assert.deepEqual(having('bsite').map((n) => n.children[0].textContent), ['The Borough']);
    choose(selects('Seen in the game or not')[0], 'survey');
    assert.equal(having('bsite').length, 80); assert.ok(dialogText().includes('92 of 93 buildings'));
    assert.ok(having('bsite').every((n) => textOf(n).includes('surveyed offline') && !textOf(n).includes('measured in the game')));
    choose(selects('Confidence of the survey')[0], 'A');
    assert.ok(dialogText().includes('45 of 93 buildings'), dialogText().slice(0, 300));
    choose(selects('Number of doors')[0], 3);
    assert.ok(having('bsite').length > 0 && having('bsite').every((n) => textOf(n).includes('3 doors')));
    choose(selects('Confidence of the survey')[0], 'all'); choose(selects('Number of doors')[0], 0);
    choose(selects('Usable width along the wall')[0], 20);
    assert.ok(having('bsite').length > 0 && having('bsite').every((n) => textOf(n).includes('20.0 m')), 'only the 20 m sites');
    choose(selects('Usable width along the wall')[0], 0); choose(selects('Seen in the game or not')[0], 'all');
    choose(selects('Order of the list')[0], 'width');
    assert.ok(textOf(having('bsite')[0]).includes('20.0 m'));
    choose(selects('Order of the list')[0], 'name');
    assert.deepEqual(names().slice(0, 4), ['The Borough', 'Shallow House', 'Survey 01', 'Survey 02'], 'by name: the buildings seen in the game stay first');
    choose(selects('Order of the list')[0], 'best');
    assert.equal(names()[0], 'The Borough');
    assert.equal(game.posts.length, 0);
    assert.equal(layoutNow(), stateBefore.layout);
  });

  await atest('buildings: a surveyed site is marked as never seen in the game, and has no apartment until one is composed', async () => {
    let copied = null;
    sandbox.navigator = { clipboard: { writeText: (t) => { copied = t; return Promise.resolve(); } } };
    click(button(body(), 'Show 13 more') || siteButton('Test Tower'));
    click(siteButton('Test Tower'));
    const text = dialogText();
    for (const part of ['Test Tower', 'Surveyed offline - never seen in the game', 'worked out from the map files, not checked in the game', 'Confidence of the survey: B: the door was found, but something of the above is missing or unknown.', 'To check in the game:', 'Door 2 opens inwards',
      'Way in, as read from the map: stairs only.', 'The back wall has no window', '100.00, 200.00, 51.00', 'No apartment yet', '3 doors', '20.0 m of wall', 'In the game: no apartment (nothing was sent yet)', 'In the Studio: no apartment'])
      assert.ok(text.includes(part), part + ' / ' + text.slice(0, 900));
    assert.equal(having('broom').length, 0); assert.equal(having('lcard').length, 0, 'no ready-made layout for a site');
    assert.equal(button(body(), 'Use this layout'), undefined); assert.equal(button(body(), 'Send this layout to the game'), undefined); assert.equal(button(body(), 'Open apartment'), undefined);
    assert.ok(!/works|ready to|validated|confirmed in/i.test(textOf(having('bhead')[0])), 'a surveyed site is never worded as working');
    click(button(body(), 'Copy'));
    await settle();
    assert.equal(copied, '100.00, 200.00, 51.00');
    assert.ok(toastText().includes('Copied'));
    sandbox.navigator = { clipboard: { writeText: () => Promise.reject(new Error('denied')) } };      // a browser that refuses
    click(button(body(), 'Copy'));
    await settle();
    assert.ok(toastText().includes('Not copied') && toastText().includes('Ctrl+C'), toastText());
    sandbox.navigator = undefined;
    click(button(body(), 'Copy'));
    assert.ok(toastText().includes('Not copied'), toastText());
    // the building measured in the game carries no such mark
    click(siteButton('The Borough'));
    assert.ok(!textOf(having('bhead')[0]).includes('Surveyed offline'));
    click(siteButton('Test Tower'));
  });

  await atest('buildings: composing three apartments behind three doors, moving a party line by its field and by dragging it', async () => {
    const b = tower(), L = Lp();
    for (const n of [1, 2, 3]) {
      assert.deepEqual(doorSelect(n).children.map((o) => o.attrs.value), ['0', '1', '2', '3', '4']);
      choose(doorSelect(n), 4);
    }
    const start = L.start(b, [1, 2, 3].map((door) => ({ door, kit: 4 })));
    assert.equal(start.text, '1/1:4,2:4,3:4/530,1071');
    assert.equal(having('broom').length, 3); assert.equal(having('bparty').length, 2);
    assert.deepEqual(partyInputs().map((i) => i.value), ['5.30', '10.71']);
    let text = dialogText();
    assert.ok(text.includes('Party line between doors 1 and 2') && text.includes('Party line between doors 2 and 3'));
    assert.ok(text.includes('from 3.27 to 5.44'), text.slice(0, 1200));
    assert.equal(text.split('computed, not yet seen in game').length - 1, 3, 'each apartment of a surveyed site is said to be computed');
    assert.ok(!text.includes('measured in the game ·') && !/· measured in the game/.test(textOf(having('plist')[0])));
    assert.ok(button(body(), 'Use this layout')); assert.equal(button(body(), 'Send this layout to the game'), undefined);
    for (const r of having('broom')) { const m = /left:([\d.]+)%;width:([\d.]+)%;bottom:([\d.]+)%;height:([\d.]+)%/.exec(r.attrs.style); assert.ok(m && +m[1] >= 0 && +m[1] + +m[2] <= 100.01, r.attrs.style); }
    // the field: typed beyond what the rooms allow, it stops at the limit; the plan follows while typing
    const left = () => having('bparty')[0].attrs.style;
    const before = left();
    let field = partyInputs()[0];
    field.value = '4'; field.listeners.input({ target: field });
    assert.notEqual(left(), before, 'the plan is redrawn while typing');
    assert.equal(partyInputs()[0], field, 'the field being typed in is not replaced');
    field.value = '99'; field.listeners.input({ target: field }); field.listeners.change({ target: field });
    assert.equal(partyInputs()[0].value, '5.44');
    field = partyInputs()[0]; field.value = 'abc'; field.listeners.change({ target: field });
    assert.equal(partyInputs()[0].value, '5.44', 'a text that is not a number changes nothing');
    assert.equal(having('broom').length, 3);
    // dragging the second line on the plan: the stand-in plan is 900 px wide for the 20 m of the volume (-2 .. 18)
    const main = having('bmain')[0], handle = having('bparty')[1];
    const at = (s) => ({ clientX: (s + 2) / 20 * 900, clientY: 10, pointerId: 1, preventDefault: noop });
    main.listeners.pointerdown(Object.assign(at(10.71), { target: { getAttribute: (k) => handle.attrs[k] } }));
    main.listeners.pointermove(at(11.5));
    assert.equal(partyInputs()[1].value, '11.50');
    main.listeners.pointermove(at(17));
    const top = L.rangeAt(b, { units: start.plan.units, parties: [5.44, 11.5] }, 1)[1];
    assert.equal(partyInputs()[1].value, top.toFixed(2), 'a drag stops where the rooms stop');
    main.listeners.pointermove(at(11.25)); main.listeners.pointerup(at(11.25));
    assert.equal(partyInputs()[1].value, '11.25');
    main.listeners.pointermove(at(12));
    assert.equal(partyInputs()[1].value, '11.25', 'released: the line no longer follows the pointer');
    main.listeners.pointerdown(Object.assign(at(3), { target: { getAttribute: () => null } }));
    main.listeners.pointermove(at(4));
    assert.deepEqual(partyInputs().map((i) => i.value), ['5.44', '11.25'], 'only a party line can be dragged');
    // rooms that cannot stand side by side: the reason in plain words, nothing to use or send
    for (const n of [1, 2, 3]) choose(doorSelect(n), 1);
    text = dialogText();
    assert.ok(text.includes('These rooms do not fit side by side behind these doors. This layout cannot be used or sent.'), text.slice(0, 900));
    assert.equal(having('broom').length, 0); assert.equal(partyInputs().length, 0);
    assert.equal(button(body(), 'Use this layout'), undefined); assert.equal(button(body(), 'Send this layout to the game'), undefined);
    assert.equal(sandbox.VCLStudio.layoutOf(b).none, true, 'nothing was chosen meanwhile');
    // back to three small rooms: the lines start again from the middle
    for (const n of [1, 2, 3]) choose(doorSelect(n), 4);
    assert.deepEqual(partyInputs().map((i) => i.value), ['5.30', '10.71']);
    // a kit changed while the lines still work: the lines stay where the user put them
    const f = partyInputs()[0]; f.value = '5.00'; f.listeners.input({ target: f }); f.listeners.change({ target: f });
    choose(doorSelect(3), 3);
    assert.equal(partyInputs()[0].value, '5.00');
  });

  let towerText;
  await atest('buildings: a composed layout is used and sent like a ready-made one; its apartments are homes of their own', async () => {
    const b = tower();
    for (const n of [1, 2, 3]) choose(doorSelect(n), 0);
    for (const n of [1, 2, 3]) choose(doorSelect(n), 4);
    towerText = '1/1:4,2:4,3:4/530,1071';
    game.posts.length = 0;
    click(button(body(), 'Use this layout'));
    assert.equal(sandbox.VCLStudio.layoutOf(b).text, towerText);
    assert.equal(read('vcl-studio/layouts').testsite, towerText);
    assert.deepEqual(homeIds().filter((id) => id.startsWith('testsite')), ['testsite.apt1', 'testsite.apt2', 'testsite.apt3']);
    const option = byId.property.children.find((o) => o.attrs.value === 'testsite.apt2');
    assert.ok(option.textContent.includes('surveyed, not seen in game'), option.textContent);
    assert.ok(textOf(siteButton('Test Tower')).includes('3 apartments'));
    assert.deepEqual(having('bsite').slice(0, 2).map((n) => n.children[0].textContent), ['The Borough', 'Test Tower'], 'a site with a layout comes right after the buildings seen in the game');
    // each apartment has its own room and its own project
    click(button(body(), 'Open apartment 2'));
    assert.equal(S().doc.property.id, 'testsite.apt2');
    const expected = Lp().compose(b, towerText).units[1].project;
    assert.deepEqual(plain(P().pack(S().doc).zones), plain(expected.zones));
    assert.deepEqual(plain(P().pack(S().doc).frame), plain(expected.frame));
    assert.ok(textOf(byId.audit).includes('Computed room: not yet seen in the game.') && textOf(byId.audit).includes('Surveyed offline - never seen in the game'), textOf(byId.audit));
    S().magnet = false;
    sandbox.VCLStudio.place(sofa(), S().doc.zones[0].x, S().doc.zones[0].y);
    assert.equal(S().audit.outside.size, 0);
    sandbox.VCLStudio.openHome('testsite.apt1');
    assert.equal(S().doc.items.length, 0);
    assert.notDeepEqual(plain(P().pack(S().doc).frame), plain(expected.frame));
    // sending: the same confirmation, plus what a surveyed site and a composed layout call for
    await sandbox.VCLStudio.showBuildings('testsite');
    assert.ok(dialogText().includes('They differ'));
    click(button(body(), 'Send this layout to the game'));
    const text = dialogText();
    for (const part of ['The game must be closed', 'rebuilt at the next start of the game', 'stays stored, but is hidden until the room is big enough again', 'bought separately in the game',
      'Surveyed offline - never seen in the game', 'nobody has seen these rooms in the game', 'The game checks a composed layout again when it starts', 'In the game now: no apartment'])
      assert.ok(text.includes(part), part + ' / ' + text);
    assert.equal(game.posts.length, 0);
    click(button(byId['dialog-buttons'], 'Send the layout'));
    await settle();
    assert.deepEqual(game.posts.map((q) => [q.url, q.body]), [['/api/buildings', { building: 'testsite', layout: towerText }]]);
    assert.deepEqual(game.layouts, { testsite: towerText });
    assert.ok(dialogText().includes('The game already has the layout chosen in the Studio'));
    assert.ok(dialogText().includes('The game has not reported on this layout yet: it has not started since the layout was sent'), dialogText().slice(-600));
    // a smaller room for apartment 2, which has a sofa: the same report as for a ready-made layout, and it can be cancelled
    sandbox.VCLStudio.openHome('testsite.apt2');
    const z = S().doc.zones[0];
    sandbox.VCLStudio.place(sofa(), z.x + z.hx - 0.6, z.y);
    await sandbox.VCLStudio.showBuildings('testsite');
    const f = partyInputs()[1]; f.value = '10.60'; f.listeners.input({ target: f }); f.listeners.change({ target: f });
    choose(doorSelect(3), 1);
    assert.ok(button(body(), 'Use this layout'), dialogText().slice(0, 600));
    const rows = JSON.stringify(P().pack(S().doc).items);
    click(button(body(), 'Use this layout'));
    assert.deepEqual(labels(), ['Cancel', 'Change the layout']);
    assert.ok(dialogText().includes('"Test Tower - Apartment 2" (open now, 2 pieces) gets another room.'), dialogText());
    click(button(byId['dialog-buttons'], 'Cancel'));
    assert.equal(sandbox.VCLStudio.layoutOf(b).text, towerText, 'cancelled: the layout is the one it was');
    assert.equal(JSON.stringify(P().pack(S().doc).items), rows);
    assert.ok(button(body(), 'Use this layout'), 'the composition is still there after cancelling');
    // no apartment again: the homes go, the projects stay
    for (const n of [1, 2, 3]) choose(doorSelect(n), 0);
    assert.ok(dialogText().includes('No apartment yet'));
    click(button(body(), 'Use no apartment'));
    if (labels().includes('Change the layout')) click(button(byId['dialog-buttons'], 'Change the layout'));
    assert.equal(sandbox.VCLStudio.layoutOf(b).none, true);
    assert.equal(read('vcl-studio/layouts').testsite, undefined);
    assert.ok(!homeIds().some((id) => id.startsWith('testsite')));
    assert.ok(!String(S().doc.property.id).startsWith('testsite'), 'the open home is one that exists');
    assert.equal(read('vcl-studio/work')['testsite.apt2'].project.items.length, 2, 'the furnished project is kept');
    await sandbox.VCLStudio.showBuildings('testsite');
    game.posts.length = 0;
    click(button(body(), 'Send this layout to the game'));
    assert.ok(dialogText().includes('New layout: no apartment'));
    click(button(byId['dialog-buttons'], 'Send the layout'));
    await settle();
    assert.deepEqual(game.posts.map((q) => q.body), [{ building: 'testsite', layout: null }]);
    assert.deepEqual(game.layouts, {});
  });

  await atest('buildings: the plan stays readable: a deep volume is drawn up to 6.5 m behind the wall, the label of a shallow hall goes above it', async () => {
    const pcs = (n) => { const m = /left:([-\d.]+)%;width:([\d.]+)%;bottom:([\d.]+)%;height:([\d.]+)%/.exec(n.attrs.style); return m.slice(1).map(Number); };
    // Survey 01: 19.86 m deep. Only the first 6.5 m are drawn, and it is said; the room keeps its true proportions in them
    await sandbox.VCLStudio.showBuildings('site01');
    assert.ok(String(having('bvol')[0].className).split(' ').includes('cut'));
    assert.ok(textOf(having('bvol')[0]).includes('Empty volume 20.00 × 19.86 m (the first 6.5 m behind the wall are drawn)'), textOf(having('bvol')[0]));
    choose(doorSelect(1), 1);
    const deep = sandbox.VCLStudio.buildings.find((q) => q.id === 'site01'), k = deep.kits[0];
    const [, w, bottom, height] = pcs(having('broom')[0]);
    assert.ok(Math.abs(w - k.w / 20 * 100) < 0.02 && Math.abs(bottom - 0.4 / 6.9 * 100) < 0.02 && Math.abs(height - k.d / 6.9 * 100) < 0.02, having('broom')[0].attrs.style);
    assert.ok(bottom + height < 100, 'the room is inside what is drawn');
    assert.ok(Math.abs(pcs(having('bvol')[0])[2] + pcs(having('bvol')[0])[3] - 100) < 0.02);
    // Test Tower: 6 m deep, drawn whole; its entrance halls are 0.4 m deep, too small for their label
    await sandbox.VCLStudio.showBuildings('testsite');
    assert.ok(!String(having('bvol')[0].className).split(' ').includes('cut'));
    assert.ok(textOf(having('bvol')[0]).endsWith('Empty volume 20.00 × 6.00 m'), textOf(having('bvol')[0]));
    assert.equal(having('bhall').length, 3); assert.equal(having('low').length, 3, 'the three door labels go above their halls');
    // The Borough: a hall 1.81 m deep carries its label
    await sandbox.VCLStudio.showBuildings('borough');
    assert.equal(having('bhall').length, 2); assert.equal(having('low').length, 0);
    assert.ok(!String(having('bvol')[0].className).split(' ').includes('cut'));
  });

  await atest('buildings: a room deeper than the space behind the wall cannot be chosen, and the reason is written', async () => {
    await sandbox.VCLStudio.showBuildings('shallowsite');
    const options = doorSelect(1).children;
    assert.deepEqual(options.map((o) => 'disabled' in o.attrs), [false, true, false, true, false]);
    assert.ok(options[1].textContent.includes('deeper than the space behind the wall'), options[1].textContent);
    assert.ok(dialogText().includes('Living room 8.5 m: This room is deeper than the space behind the wall.'));
    assert.ok(dialogText().includes('Living room 6 m: This room is deeper than the space behind the wall.'));
    choose(doorSelect(1), 1);            // forced all the same: refused, with the game's reason
    assert.ok(dialogText().includes('This room is deeper than the space behind the wall. This layout cannot be used or sent.'));
    assert.equal(button(body(), 'Use this layout'), undefined);
    choose(doorSelect(1), 2);
    assert.equal(having('broom').length, 1); assert.ok(button(body(), 'Use this layout'));
    // The Borough: a room that does not fit behind a door is marked for that door only
    await sandbox.VCLStudio.showBuildings('borough');
    assert.ok(doorSelect(1).children.every((o) => !('disabled' in o.attrs)));
    assert.ok(!dialogText().includes('deeper than the space'));
  });

  await atest('buildings: The Borough with a layout that is not in the ready-made list, and what the game reported about it', async () => {
    const b = B(), L = Lp();
    await sandbox.VCLStudio.showBuildings('borough');
    assert.equal(having('lcard').length, b.layouts.length, 'the ready-made layouts stay as shortcuts');
    choose(doorSelect(1), 1); choose(doorSelect(2), 3);
    assert.ok(dialogText().includes('These rooms do not fit side by side behind these doors.'), 'an 8.5 m room behind door 1 leaves no room behind door 2');
    choose(doorSelect(1), 4);
    assert.deepEqual(partyInputs().map((i) => [i.value, i.attrs.min, i.attrs.max]), [['-4.95', '-5.32', '-4.59']]);
    assert.equal(having('lcard').filter((c) => String(c.className).includes(' on')).length, 1, 'this is one of the ready-made layouts');
    const f = partyInputs()[0]; f.value = '-5.10'; f.listeners.input({ target: f }); f.listeners.change({ target: f });
    assert.equal(having('lcard').filter((c) => String(c.className).includes(' on')).length, 0, 'no longer a ready-made one');
    const custom = '1/1:4,2:3/-510';
    click(button(body(), 'Use this layout'));
    if (labels().includes('Change the layout')) click(button(byId['dialog-buttons'], 'Change the layout'));
    assert.equal(layoutNow(), custom);
    assert.equal(read('vcl-studio/layouts').borough, custom);
    assert.deepEqual(homeIds().filter((id) => id.startsWith('borough')), [A1, A2]);
    const made = L.compose(b, custom);
    assert.deepEqual(JSON.parse(JSON.stringify(made.units[0].project.frame)), JSON.parse(JSON.stringify(sandbox.VCL_PROPERTIES[0].frame)), 'the frame of apartment 1 never moves');
    assert.equal(made.units[0].lo, -5.1);
    sandbox.VCLStudio.openHome(A2);
    assert.deepEqual(plain(P().pack(S().doc).zones), plain(made.units[1].project.zones));
    // the game: nothing sent yet, then sent, then what it said at its last start
    game.layouts = {}; game.status = {}; game.posts.length = 0;
    await sandbox.VCLStudio.showBuildings('borough');
    click(button(body(), 'Send this layout to the game'));
    assert.ok(dialogText().includes('separated at -5.10 m') && dialogText().includes('The game checks a composed layout again'));
    click(button(byId['dialog-buttons'], 'Send the layout'));
    await settle();
    assert.deepEqual(game.posts.map((q) => q.body), [{ building: 'borough', layout: custom }]);
    const said = () => textOf(having('bsaid')[0] || {});
    game.status = { borough: 'applied|' + custom };
    await sandbox.VCLStudio.showBuildings('borough');
    assert.ok(said().includes('The game applied this layout at its last start: 2 apartments: Room 5 m (door 1) + Living room 6 m (door 2), separated at -5.10 m.'), said());
    assert.ok(said().includes('This only tells about the last start of the game.') && !said().includes('sent since'));
    game.status = { borough: 'applied|' + two.text };
    await sandbox.VCLStudio.showBuildings('borough');
    assert.ok(said().includes('Another layout was sent since: the game takes it at its next start.'), said());
    game.status = { borough: 'refused|no_fit' };
    await sandbox.VCLStudio.showBuildings('borough');
    assert.ok(said().includes('The game refused this layout at its last start: These rooms do not fit side by side behind these doors. The building kept its usual apartment.'), said());
    assert.ok(String(having('bsaid')[0].className).includes('bad'));
    game.status = { borough: 'refused|some_new_code' };
    await sandbox.VCLStudio.showBuildings('borough');
    assert.ok(said().includes('Refused (some_new_code).'), said());
    // a refusal now comes with the text that was refused: it is shown in words
    game.status = { borough: 'refused|no_fit|' + custom };
    await sandbox.VCLStudio.showBuildings('borough');
    assert.ok(said().includes('The game refused the layout "2 apartments: Room 5 m (door 1) + Living room 6 m (door 2), separated at -5.10 m" at its last start: These rooms do not fit side by side behind these doors. The building kept its usual apartment. This only tells'), said());
    assert.ok(!said().includes('sent since'));
    game.status = { borough: 'refused|no_fit|1/1:1,2:3/-495' };          // a text this Studio would refuse too, and not the one waiting now
    await sandbox.VCLStudio.showBuildings('borough');
    assert.ok(said().includes('The game refused the layout "2 apartments: Living room 8.5 m (door 1) + Living room 6 m (door 2), separated at -4.95 m" at its last start: These rooms do not fit'), said());
    assert.ok(said().includes('Another layout was sent since: the game checks it at its next start.'), said());
    game.status = { borough: 'refused|bad_kit|1/1:9/' };                 // a room this building does not have: the text as it was sent
    await sandbox.VCLStudio.showBuildings('borough');
    assert.ok(said().includes('The game refused the layout "1/1:9/" at its last start: This room is not one of the ready-made rooms.'), said());
    game.status = { borough: 'refused|damaged|' };
    await sandbox.VCLStudio.showBuildings('borough');
    assert.ok(said().includes('The game refused this layout at its last start: This layout cannot be read.'), said());
    // the game writes its report at every start, even empty: no report for a layout that is waiting means it has not started since
    game.status = {};
    await sandbox.VCLStudio.showBuildings('borough');
    assert.equal(having('bsaid').length, 0);
    assert.ok(textOf(having('bquiet')[0]).includes('The game has not reported on this layout yet'), dialogText().slice(-500));
    game.layouts = {};
    await sandbox.VCLStudio.showBuildings('borough');
    assert.ok(textOf(having('bquiet')[0]).includes('The game has reported nothing about this building: it only reports on the buildings that had a layout waiting when it started.'), dialogText().slice(-500));
    game.layouts = { borough: custom };
    game.status = { testsite: 'unknown|' + towerText, borough: 'nonsense' };
    await sandbox.VCLStudio.showBuildings('borough');
    assert.equal(having('bsaid').length, 0, 'a report that cannot be read is not shown');
    await sandbox.VCLStudio.showBuildings('testsite');
    assert.ok(said().includes('The game does not know this building (update the game files).'), said());
    // a layout the server refuses is said, and nothing more
    game.status = {};
    const real = sandbox.fetch;
    sandbox.fetch = (url, o) => (o && o.method === 'POST' ? Promise.resolve({ ok: false, status: 400, json: () => Promise.resolve({ ok: false, code: 'bad_kit' }) }) : real(url, o));
    try {
      game.layouts = {};
      await sandbox.VCLStudio.showBuildings('borough');
      click(button(body(), 'Send this layout to the game'));
      click(button(byId['dialog-buttons'], 'Send the layout'));
      await settle();
      assert.ok(toastText().includes('Layout refused: This room is not one of the ready-made rooms. Nothing was sent.'), toastText());
    } finally { sandbox.fetch = real; }
    // back to where the earlier tests left the page
    sandbox.VCLStudio.chooseLayout(b, stateBefore.layout);
    if (layoutNow() !== stateBefore.layout) click(button(byId['dialog-buttons'], 'Change the layout'));
    assert.equal(layoutNow(), stateBefore.layout);
    sandbox.VCLStudio.openHome(stateBefore.open);
    game.layouts = {}; game.status = {}; game.posts.length = 0;
  });

  // ---- custom rooms: any width and depth, placed freely along the wall ----------------------------------------
  const customButtons = () => walk(body()).filter((n) => n.tagName === 'BUTTON' && n.textContent === 'Custom room');
  const roomSelect = (n) => selects('Custom room behind door ' + n)[0];
  const sizeSelect = (n) => selects('Start from a ready-made size (door ' + n + ')')[0];
  const roomField = (door, key) => walk(body()).find((n) => n.tagName === 'INPUT' && n.attrs['data-room'] === door + ':' + key);
  const typeIn = (door, key, value, final) => { const f = roomField(door, key); f.value = value; f.listeners.input({ target: f }); if (final !== false) f.listeners.change({ target: f }); };
  const roomValues = (door) => ['left', 'right', 'depth'].map((k) => roomField(door, k).value);
  const edgeHandle = (door, name) => having('bedge').find((n) => n.attrs['data-edge'] === door + ':' + name);
  const mainBox = () => having('bmain')[0];
  const grab = (handle, ev) => mainBox().listeners.pointerdown(Object.assign({ pointerId: 1, preventDefault: noop, target: { getAttribute: (k) => handle.attrs[k] } }, ev));
  const moveTo = (ev) => mainBox().listeners.pointermove(Object.assign({ pointerId: 1, preventDefault: noop }, ev));
  const release = (ev) => mainBox().listeners.pointerup(Object.assign({ pointerId: 1, preventDefault: noop }, ev));
  const composed = (b) => { const t = Lp().encode({ units: [1, 2, 3].filter((n) => roomField(n, 'left')).map((n) => ({ door: n, left: -Number(roomField(n, 'left').value), right: Number(roomField(n, 'right').value), depth: Number(roomField(n, 'depth').value) })), parties: [] }); return t; };
  const LIMITS_SAID = 'Nothing of this has been seen in the game yet';
  const closeAll = () => { byId.dialog.open = false; };

  await atest('custom rooms: The Borough, a room of any size behind door 1: fields, the three edges dragged, the limits, the price, the refusals', async () => {
    const b = B(), L = Lp();
    sandbox.VCLStudio.openHome(A1);
    await sandbox.VCLStudio.showBuildings('borough');
    choose(doorSelect(2), 0); choose(doorSelect(1), 1);            // the 8.5 m room behind door 1, as the building has always been
    assert.equal(customButtons().length, 2, 'one "Custom room" button per door');
    assert.equal(having('bedge').length, 0); assert.equal(roomField(1, 'left'), undefined);
    click(customButtons()[0]);
    // the ready-made room became a custom room of the same size at the same place
    assert.deepEqual(roomValues(1), ['7.95', '0.55', '4.02']);
    assert.equal(roomSelect(1).value, 'c'); assert.equal(roomSelect(2).value, '0'); assert.equal(doorSelect(1), undefined);
    assert.equal(having('broom').length, 1); assert.equal(having('bparty').length, 0);
    let text = dialogText();
    for (const part of ['Compose a layout: custom rooms', '8.50 × 4.02 m · 34.2 m² · $250,000', 'Custom room', 'computed, not yet seen in game', 'Custom rooms are rectangles', 'made with partitions', LIMITS_SAID,
      'only tested in the game script\'s offline simulation', 'at least 3.0 m wide and 3.0 m deep', 'Back to ready-made rooms'])
      assert.ok(text.includes(part), part + ' / ' + text.slice(0, 1500));
    assert.ok(!text.includes('· measured in the game'), 'a custom room is never said to be measured');
    assert.ok(button(body(), 'Use this layout'));
    // what shows the limits: the three edges, how far each side can go, the smallest room, the door
    assert.deepEqual(having('bedge').map((n) => n.attrs['data-edge']), ['1:left', '1:right', '1:back']);
    assert.equal(having('blimit').length, 2); assert.equal(having('bmin').length, 1); assert.equal(having('bdoorband').length, 1);
    assert.ok(having('blimit')[0].attrs.title.includes('14.22 m left of its door') && having('blimit')[1].attrs.title.includes('0.55 m right of its door'), having('blimit').map((n) => n.attrs.title).join(' / '));
    assert.deepEqual(['left', 'right', 'depth'].map((k) => [roomField(1, k).attrs.min, roomField(1, k).attrs.max]), [['2.45', '14.22'], ['0.55', '0.55'], ['3.00', '5.47']]);
    // the fields: the plan and the figures follow while typing; the field typed in is not replaced
    const style = () => having('broom')[0].attrs.style;
    let before = style(), field = roomField(1, 'depth');
    typeIn(1, 'depth', '4.8', false);
    assert.notEqual(style(), before); assert.equal(roomField(1, 'depth'), field);
    assert.ok(dialogText().includes('8.50 × 4.80 m · 40.8 m² · $300,000'), dialogText().slice(0, 900));
    typeIn(1, 'left', '5.4');
    assert.deepEqual(roomValues(1), ['5.40', '0.55', '4.80']);
    assert.ok(dialogText().includes('5.95 × 4.80 m · 28.6 m² · $210,000'));
    assert.deepEqual([roomField(1, 'left').attrs.min, roomField(1, 'left').attrs.max], ['2.45', '14.22']);
    // typed beyond what the game accepts: taken as typed, drawn, refused in plain words, nothing to use or send
    const refused = (door, key, value, sentence) => {
      typeIn(door, key, value);
      assert.equal(Number(roomField(door, key).value), Number(value), 'the value stays as typed');
      assert.ok(dialogText().includes('The game would refuse this: ' + sentence + ' This layout cannot be used or sent.'), sentence + ' / ' + dialogText().slice(0, 1200));
      assert.equal(button(body(), 'Use this layout'), undefined); assert.equal(button(body(), 'Send this layout to the game'), undefined);
      assert.equal(having('broom').length, [1, 2, 3].filter((n) => roomField(n, 'left')).length, 'the rooms are still drawn');
      assert.equal(L.compose(b, composed(b)).ok, false);
    };
    refused(1, 'right', '0.56', 'A custom room goes past the end of the empty volume (it must stop 0.13 m before it).');
    refused(1, 'right', '0.54', 'A custom room must have its own door in its front wall: it must reach at least 0.55 m on each side of the middle of the door.');
    typeIn(1, 'right', '0.55');
    assert.ok(button(body(), 'Use this layout'));
    refused(1, 'depth', '5.48', 'A custom room is deeper than the space behind the wall.');
    refused(1, 'depth', '2.99', 'A custom room must be at least 3 m wide and 3 m deep.');
    typeIn(1, 'depth', '4.8');
    refused(1, 'left', '14.23', 'A custom room goes past the end of the empty volume (it must stop 0.13 m before it).');
    refused(1, 'left', '2.44', 'A custom room must be at least 3 m wide and 3 m deep.');
    typeIn(1, 'left', '5.4');
    typeIn(1, 'left', 'abc');
    assert.deepEqual(roomValues(1), ['5.40', '0.55', '4.80'], 'a text that is not a number changes nothing');
    assert.equal(composed(b), '1/1:c-540_55_480/');
    assert.ok(L.compose(b, '1/1:c-540_55_480/').ok && button(body(), 'Use this layout'));
    // dragging: the stand-in plan is 900 x 600 px for 15.03 m of wall (-14.35 .. 0.68) and 7.28 m (the hall 1.81 m, the volume 5.47 m)
    const along = (s) => ({ clientX: (s + 14.35) / 15.03 * 900, clientY: 300 }), deep = (d) => ({ clientX: 100, clientY: 600 - (1.81 + d) / 7.28 * 600 });
    grab(edgeHandle(1, 'left'), along(-5.4));
    moveTo(along(-8));
    assert.equal(roomField(1, 'left').value, '8.00');
    assert.ok(dialogText().includes('8.55 × 4.80 m'), 'the figures follow the drag');
    moveTo(along(-20));
    assert.equal(roomField(1, 'left').value, '14.22', 'stops 0.13 m before the end of the volume');
    moveTo(along(-6.004));
    assert.equal(roomField(1, 'left').value, '6.00', 'to the centimetre');
    moveTo(along(-1));
    assert.equal(roomField(1, 'left').value, '2.45', 'stops at the smallest room (3 m wide)');
    release(along(-1));
    moveTo(along(-9));
    assert.equal(roomField(1, 'left').value, '2.45', 'released: the edge no longer follows the pointer');
    grab(edgeHandle(1, 'right'), along(0.55)); moveTo(along(0.68)); moveTo(along(-3));
    assert.equal(roomField(1, 'right').value, '0.55', 'behind door 1 the right edge has one place only: the door on one side, the end of the volume on the other');
    release(along(0));
    grab(edgeHandle(1, 'back'), deep(4.8));
    moveTo(deep(5)); assert.equal(roomField(1, 'depth').value, '5.00');
    moveTo(deep(9)); assert.equal(roomField(1, 'depth').value, '5.47', 'stops at the back of the volume');
    moveTo(deep(1)); assert.equal(roomField(1, 'depth').value, '3.00', 'stops at the smallest room (3 m deep)');
    release(deep(1));
    mainBox().listeners.pointerdown(Object.assign(along(-1), { pointerId: 1, preventDefault: noop, target: { getAttribute: () => null } }));
    moveTo(along(-9));
    assert.deepEqual(roomValues(1), ['2.45', '0.55', '3.00'], 'only an edge can be dragged');
    assert.ok(dialogText().includes('3.00 × 3.00 m · 9.0 m² · $65,000'), dialogText().slice(0, 900));
    const custom = '1/1:c-245_55_300/';
    assert.equal(composed(b), custom);
    for (const r of having('broom').concat(having('bedge'), having('blimit'), having('bmin'))) { const m = /left:([-\d.]+)%/.exec(r.attrs.style); assert.ok(m && +m[1] >= -0.01 && +m[1] <= 100.01, r.attrs.style); }
    // using it: the open apartment is furnished, with a piece far from the door. Nothing is deleted; the count is shown; it can be cancelled
    closeAll();
    const z = S().doc.zones[0];
    S().magnet = false;
    sandbox.VCLStudio.place(sofa(), z.x - z.hx + 0.8, z.y);
    const added = S().doc.items[S().doc.items.length - 1].id, rows = JSON.stringify(P().pack(S().doc).items), walls = JSON.stringify(P().pack(S().doc).walls || []), zones = JSON.stringify(S().doc.zones);
    const layoutBefore = layoutNow();
    const expected = L.compose(b, custom).units[0].project, out = plain(P().outside(P().expand(P().refit(P().pack(S().doc), expected)), (m) => sandbox.VCLStudio.catalog.def(m)));
    assert.ok(out.items >= 1, 'the piece far from the door is outside a room 3 m wide');
    await sandbox.VCLStudio.showBuildings('borough', custom);
    assert.deepEqual(roomValues(1), ['2.45', '0.55', '3.00']);
    click(button(body(), 'Use this layout'));
    assert.deepEqual(labels(), ['Cancel', 'Change the layout']);
    const said = dialogText();
    assert.ok(said.includes('To: 1 apartment: Custom room 3.00 × 3.00 m (door 1, 2.45 m left to 0.55 m right)'), said);
    assert.ok(said.includes('"The Borough - Apartment 1" (open now, ' + S().doc.items.length + ' pieces') && said.includes('gets another room. ' + (out.items === 1 ? '1 piece' : out.items + ' pieces')) && said.includes('would be outside it.') && said.includes('Nothing is deleted'), said);
    click(button(byId['dialog-buttons'], 'Cancel'));
    assert.equal(layoutNow(), layoutBefore); assert.equal(JSON.stringify(S().doc.zones), zones); assert.equal(JSON.stringify(P().pack(S().doc).items), rows);
    assert.deepEqual(roomValues(1), ['2.45', '0.55', '3.00'], 'the room drawn is still there after cancelling');
    click(button(body(), 'Use this layout'));
    click(button(byId['dialog-buttons'], 'Change the layout'));
    assert.equal(layoutNow(), custom); assert.equal(read('vcl-studio/layouts').borough, custom);
    assert.deepEqual(homeIds().filter((id) => id.startsWith('borough')), [A1]);
    assert.equal(JSON.stringify(P().pack(S().doc).items), rows, 'every piece is where it was');
    assert.equal(JSON.stringify(P().pack(S().doc).walls || []), walls, 'every partition too');
    assert.deepEqual(plain(P().pack(S().doc).zones), plain(expected.zones), 'the floor plan of the apartment is the custom room');
    assert.equal(S().doc.zones[0].hx, 1.6, '3 m wide, plus the 0.1 m the furnishing box goes into the walls');
    assert.deepEqual(plain(P().pack(S().doc).frame), plain(sandbox.VCL_PROPERTIES[0].frame), 'the origin of apartment 1 never moves');
    assert.equal(S().audit.outside.size, out.items);
    assert.ok(textOf(byId.audit).includes('Computed room: not yet seen in the game.'), textOf(byId.audit));
    assert.ok(button(body(), 'Open apartment 1'));
    // sending: the same confirmation, plus what a custom room calls for
    game.layouts = {}; game.status = {}; game.posts.length = 0;
    await sandbox.VCLStudio.showBuildings('borough');
    assert.equal(roomSelect(1).value, 'c', 'the composer opens on the custom rooms of the chosen layout');
    assert.ok(dialogText().includes('In the Studio: 1 apartment: Custom room 3.00 × 3.00 m (door 1, 2.45 m left to 0.55 m right)') && dialogText().includes('They differ'));
    click(button(body(), 'Send this layout to the game'));
    text = dialogText();
    for (const part of ['New layout: 1 apartment: Custom room 3.00 × 3.00 m (door 1, 2.45 m left to 0.55 m right)', 'The game must be closed', 'Custom rooms are rectangles', LIMITS_SAID, 'The game checks a composed layout again when it starts'])
      assert.ok(text.includes(part), part + ' / ' + text);
    assert.equal(game.posts.length, 0);
    click(button(byId['dialog-buttons'], 'Send the layout'));
    await settle();
    assert.deepEqual(game.posts.map((q) => [q.url, q.body]), [['/api/buildings', { building: 'borough', layout: custom }]]);
    assert.deepEqual(game.layouts, { borough: custom });
    assert.ok(dialogText().includes('The game already has the layout chosen in the Studio'));
    // what the game reported: applied, and each refusal of a custom layout in plain words, with the layout that was refused
    const report = () => textOf(having('bsaid')[0] || {});
    game.status = { borough: 'applied|' + custom };
    await sandbox.VCLStudio.showBuildings('borough');
    assert.ok(report().includes('The game applied this layout at its last start: 1 apartment: Custom room 3.00 × 3.00 m (door 1, 2.45 m left to 0.55 m right).') && !report().includes('sent since'), report());
    for (const [code, sent, words, sentence] of [
      ['no_door', '1/1:c-540_54_480/', '1 apartment: Custom room 5.94 × 4.80 m (door 1, 5.40 m left to 0.54 m right)', 'A custom room must have its own door in its front wall'],
      ['no_fit', '1/1:c-540_56_480/', '1 apartment: Custom room 5.96 × 4.80 m (door 1, 5.40 m left to 0.56 m right)', 'A custom room goes past the end of the empty volume'],
      ['no_depth', '1/1:c-540_55_548/', '1 apartment: Custom room 5.95 × 5.48 m (door 1, 5.40 m left to 0.55 m right)', 'A custom room is deeper than the space behind the wall.'],
      ['too_small', '1/1:c-244_55_300/', '1 apartment: Custom room 2.99 × 3.00 m (door 1, 2.44 m left to 0.55 m right)', 'A custom room must be at least 3 m wide and 3 m deep.'],
      ['overlap', '1/1:c-400_55_500,2:c-700_250_350/', '2 apartments: Custom room 4.55 × 5.00 m (door 1, 4.00 m left to 0.55 m right) + Custom room 9.50 × 3.50 m (door 2, 7.00 m left to 2.50 m right)', 'Two custom rooms stand on the same stretch of wall'],
      ['mixed', '1/1:c-540_55_480,2:1/-495', '2 apartments: Custom room 5.95 × 4.80 m (door 1, 5.40 m left to 0.55 m right) + Living room 8.5 m (door 2), separated at -4.95 m', 'A layout is made of ready-made rooms or of custom rooms, not both.'],
      ['parties', '1/1:c-540_55_480/-495', '1 apartment: Custom room 5.95 × 4.80 m (door 1, 5.40 m left to 0.55 m right)', 'A layout of custom rooms has no party line'],
      ['twice', '1/1:c-540_55_480,1:c-300_55_400/', '2 apartments: Custom room 5.95 × 4.80 m (door 1, 5.40 m left to 0.55 m right) + Custom room 3.55 × 4.00 m (door 1, 3.00 m left to 0.55 m right)', 'A door can lead to one apartment only.'],
      ['bad_door', '1/3:c-300_300_400/', '1/3:c-300_300_400/', 'This building has no such door.']]) {
      // the reference says the game does refuse this text for this reason
      assert.equal(VECTORS.find((r) => r.id === 'borough').cases.find((c) => c.text === sent).code, code, sent);
      game.status = { borough: 'refused|' + code + '|' + sent };
      await sandbox.VCLStudio.showBuildings('borough');
      assert.ok(report().includes('The game refused the layout "' + words + '" at its last start: ' + sentence), code + ': ' + report());
      assert.ok(report().includes('The building kept its usual apartment.') && report().includes('Another layout was sent since') && String(having('bsaid')[0].className).includes('bad'), report());
    }
    // a layout the server refuses is said in the same words, and nothing more
    const real = sandbox.fetch;
    sandbox.fetch = (url, o) => (o && o.method === 'POST' ? Promise.resolve({ ok: false, status: 400, json: () => Promise.resolve({ ok: false, code: 'mixed' }) }) : real(url, o));
    try {
      game.layouts = {}; game.status = {};
      await sandbox.VCLStudio.showBuildings('borough');
      click(button(body(), 'Send this layout to the game'));
      click(button(byId['dialog-buttons'], 'Send the layout'));
      await settle();
      assert.ok(toastText().includes('Layout refused: A layout is made of ready-made rooms or of custom rooms, not both. Nothing was sent.'), toastText());
    } finally { sandbox.fetch = real; }
    // back to ready-made rooms from the composer: the room the door had before; and the page as the earlier tests left it
    await sandbox.VCLStudio.showBuildings('borough');
    click(button(body(), 'Back to ready-made rooms'));
    assert.equal(roomSelect(1), undefined); assert.equal(doorSelect(1).value, '4', 'the widest ready-made room that is not larger than the custom room: none is, so the smallest');
    assert.equal(having('bedge').length, 0); assert.equal(having('broom').length, 1);
    closeAll();
    S().sel = new Set([added]); key('Delete');
    sandbox.VCLStudio.chooseLayout(b, stateBefore.layout);
    if (layoutNow() !== stateBefore.layout) click(button(byId['dialog-buttons'], 'Change the layout'));
    assert.equal(layoutNow(), stateBefore.layout);
    sandbox.VCLStudio.openHome(stateBefore.open);
    game.layouts = {}; game.status = {}; game.posts.length = 0;
  });

  await atest('custom rooms: two and three apartments behind the doors of one volume; a neighbour room is a limit; ready-made sizes to start from', async () => {
    const b = tower(), L = Lp();
    await sandbox.VCLStudio.showBuildings('testsite');
    assert.equal(sandbox.VCLStudio.layoutOf(b).none, true);
    assert.equal(customButtons().length, 3);
    click(customButtons()[0]);
    assert.deepEqual(roomValues(1), ['1.87', '3.13', '4.00'], 'the starting size (5 x 4 m), pushed to where the volume starts');
    assert.equal(having('broom').length, 1);
    choose(roomSelect(2), 'c'); choose(roomSelect(3), 'c');
    assert.deepEqual([roomValues(2), roomValues(3)], [['2.50', '2.50', '4.00'], ['3.13', '1.87', '4.00']]);
    assert.equal(having('broom').length, 3); assert.equal(having('bedge').length, 9); assert.equal(having('blimit').length, 6); assert.equal(having('bparty').length, 0);
    assert.equal(composed(b), '1/1:c-187_313_400,2:c-250_250_400,3:c-313_187_400/');
    assert.equal(L.compose(b, composed(b)).ok, true);
    assert.ok(button(body(), 'Use this layout'));
    // the room of door 1 dragged towards door 2 (8 m further): it stops 0.27 m before the room of door 2. The plan is 900 px for 20 m (-2 .. 18)
    const along = (s) => ({ clientX: (s + 2) / 20 * 900, clientY: 300 });
    grab(edgeHandle(1, 'right'), along(3.13)); moveTo(along(4.5));
    assert.equal(roomField(1, 'right').value, '4.50');
    moveTo(along(9));
    assert.equal(roomField(1, 'right').value, '5.23', 'stops before the neighbour room');
    assert.equal(L.limits(b, L.decode('1/1:c-187_313_400,2:c-250_250_400,3:c-313_187_400/').plan.units, 1).right[1], 5.23);
    release(along(9));
    assert.equal(L.compose(b, composed(b)).ok, true, composed(b));
    assert.deepEqual([roomField(2, 'left').attrs.min, roomField(2, 'left').attrs.max], ['0.55', '2.50'], 'the room of door 2 can no longer grow to the left');
    // typed into the neighbour: drawn, and refused in plain words
    typeIn(2, 'left', '3');
    assert.ok(dialogText().includes('The game would refuse this: Two custom rooms stand on the same stretch of wall (they need 0.27 m between them). This layout cannot be used or sent.'), dialogText().slice(0, 1500));
    assert.equal(button(body(), 'Use this layout'), undefined); assert.equal(having('broom').length, 3);
    typeIn(2, 'left', '2.5');
    assert.ok(button(body(), 'Use this layout'));
    // a ready-made size to start from: the 6 m room fits between the neighbours, the 8.5 m room does not fit whole
    assert.deepEqual(sizeSelect(2).children.map((o) => o.attrs.value), ['0', '1', '2', '3', '4']);
    choose(sizeSelect(2), 3);
    assert.deepEqual(roomValues(2), ['2.50', '3.50', '4.02']);
    assert.equal(L.compose(b, composed(b)).ok, true);
    choose(sizeSelect(2), 1);
    assert.deepEqual(roomValues(2), ['2.50', '4.60', '4.02']);
    assert.ok(toastText().includes('Living room 8.5 m does not fit there whole') && toastText().includes('7.10 × 4.02 m'), toastText());
    assert.equal(L.compose(b, composed(b)).ok, true, 'it took what is free, and the game accepts it');
    // no apartment behind door 2, then one again: two custom apartments, then three
    choose(roomSelect(2), '0');
    assert.equal(having('broom').length, 2); assert.equal(roomField(2, 'left'), undefined);
    assert.equal(composed(b), '1/1:c-187_523_400,3:c-313_187_400/');
    assert.ok(button(body(), 'Use this layout'));
    choose(roomSelect(2), 'c');
    assert.deepEqual(roomValues(2), ['2.50', '2.50', '4.00']);
    typeIn(3, 'depth', '6'); typeIn(1, 'depth', '5.5');
    const text = '1/1:c-187_523_550,2:c-250_250_400,3:c-313_187_600/';
    assert.equal(composed(b), text);
    assert.ok(dialogText().includes('7.10 × 5.50 m') && dialogText().includes('$285,000') && dialogText().includes('5.00 × 6.00 m · 30.0 m² · $220,000'), dialogText().slice(0, 1500));
    click(button(body(), 'Use this layout'));
    if (labels().includes('Change the layout')) click(button(byId['dialog-buttons'], 'Change the layout'));
    assert.equal(sandbox.VCLStudio.layoutOf(b).text, text);
    assert.deepEqual(homeIds().filter((id) => id.startsWith('testsite')), ['testsite.apt1', 'testsite.apt2', 'testsite.apt3']);
    const made = L.compose(b, text);
    for (const n of [1, 2, 3]) {
      sandbox.VCLStudio.openHome('testsite.apt' + n);
      assert.deepEqual(plain(P().pack(S().doc).zones), plain(made.units[n - 1].project.zones), 'apartment ' + n + ' has the floor plan of its custom room');
      assert.ok(textOf(byId.audit).includes('Computed room: not yet seen in the game.') && textOf(byId.audit).includes('Surveyed offline - never seen in the game'));
    }
    assert.equal(S().doc.zones[0].hx, 2.6); assert.ok(Math.abs(S().doc.zones[0].hy - (6 - 0.11 + 0.2) / 2) < 0.006, 'apartment 3: 5 m wide, 6 m deep');
    // apartment 2, furnished, gets a smaller custom room: everything is kept, the count is shown, it can be cancelled
    sandbox.VCLStudio.openHome('testsite.apt2');
    const z = S().doc.zones[0];
    S().magnet = false;
    sandbox.VCLStudio.place(sofa(), z.x + z.hx - 0.7, z.y);
    const rows = JSON.stringify(P().pack(S().doc).items), count = S().doc.items.length;
    await sandbox.VCLStudio.showBuildings('testsite');
    typeIn(2, 'right', '0.55'); typeIn(2, 'left', '2.45');
    const smaller = composed(b);
    assert.equal(smaller, '1/1:c-187_523_550,2:c-245_55_400,3:c-313_187_600/');
    const out = plain(P().outside(P().expand(P().refit(P().pack(S().doc), L.compose(b, smaller).units[1].project)), (m) => sandbox.VCLStudio.catalog.def(m)));
    assert.ok(out.items >= 1);
    click(button(body(), 'Use this layout'));
    assert.deepEqual(labels(), ['Cancel', 'Change the layout']);
    assert.ok(dialogText().includes('"Test Tower - Apartment 2" (open now, ' + count + ' pieces) gets another room. ' + (out.items === 1 ? '1 piece' : out.items + ' pieces') + ' would be outside it.'), dialogText());
    assert.ok(!dialogText().includes('Apartment 1"') && !dialogText().includes('Apartment 3"'), 'the apartments whose room does not change are not concerned');
    click(button(byId['dialog-buttons'], 'Cancel'));
    assert.equal(sandbox.VCLStudio.layoutOf(b).text, text); assert.equal(JSON.stringify(P().pack(S().doc).items), rows);
    click(button(body(), 'Use this layout'));
    click(button(byId['dialog-buttons'], 'Change the layout'));
    assert.equal(sandbox.VCLStudio.layoutOf(b).text, smaller);
    assert.equal(JSON.stringify(P().pack(S().doc).items), rows, 'every piece is where it was');
    assert.equal(S().audit.outside.size, out.items); assert.equal(S().doc.zones[0].hx, 1.6);
    // sent like any layout, with the marks of a surveyed site and of custom rooms
    game.layouts = {}; game.status = {}; game.posts.length = 0;
    await sandbox.VCLStudio.showBuildings('testsite');
    click(button(body(), 'Send this layout to the game'));
    for (const part of ['Surveyed offline - never seen in the game', LIMITS_SAID, '3 apartments: Custom room 7.10 × 5.50 m (door 1, 1.87 m left to 5.23 m right) + Custom room 3.00 × 4.00 m (door 2, 2.45 m left to 0.55 m right) + Custom room 5.00 × 6.00 m (door 3, 3.13 m left to 1.87 m right)'])
      assert.ok(dialogText().includes(part), part + ' / ' + dialogText());
    click(button(byId['dialog-buttons'], 'Send the layout'));
    await settle();
    assert.deepEqual(game.posts.map((q) => q.body), [{ building: 'testsite', layout: smaller }]);
    // back to ready-made rooms: a ready-made room behind each door that had a custom one, and party lines again
    click(button(body(), 'Back to ready-made rooms'));
    assert.deepEqual([1, 2, 3].map((n) => doorSelect(n).value), ['2', '4', '4'], 'the widest ready-made room that is not larger than each custom room (the smallest for a room under 5 m)');
    assert.equal(roomField(1, 'left'), undefined);
    choose(doorSelect(2), 0);
    assert.equal(partyInputs().length, 1); assert.equal(having('broom').length, 2); assert.equal(having('bedge').length, 0);
    // and "Custom room" on a door that has none, next to ready-made rooms: they all become custom rooms the game accepts
    const ready = L.compose(b, L.encode(L.start(b, [{ door: 1, kit: 2 }, { door: 3, kit: 4 }]).plan));
    click(customButtons()[1]);
    for (const [n, u, w, d] of [[1, ready.units[0], 7, '3.62'], [3, ready.units[1], 5, '3.52']]) {
      const [left, right, depth] = roomValues(n);
      assert.ok(Math.abs(-Number(left) - (u.shift - w / 2)) < 0.0101 && Math.abs(Number(right) - (u.shift + w / 2)) < 0.0101 && depth === d, 'door ' + n + ': same size, same place (' + roomValues(n).join(' ') + ' for a room centred on ' + u.shift + ')');
    }
    assert.ok(roomField(2, 'left'), 'and a room behind door 2, where it fits');
    assert.equal(L.compose(b, composed(b)).ok, true, composed(b));
    // the page as it was: no apartment for the site
    for (const n of [1, 2, 3]) choose(roomSelect(n), '0');
    assert.ok(dialogText().includes('No apartment yet'));
    click(button(body(), 'Use no apartment'));
    if (labels().includes('Change the layout')) click(button(byId['dialog-buttons'], 'Change the layout'));
    assert.equal(sandbox.VCLStudio.layoutOf(b).none, true);
    assert.ok(!homeIds().some((id) => id.startsWith('testsite')));
    assert.ok(read('vcl-studio/work')['testsite.apt2'].project.items.length >= count, 'the furnished project is kept');
    game.layouts = {}; game.status = {}; game.posts.length = 0;
  });

  await atest('custom rooms: a deep volume is drawn further (12 m, or the deepest room and 1.5 m), and a room can be as deep as the volume', async () => {
    await sandbox.VCLStudio.showBuildings('site01');                  // 19.86 m deep, hall 0.4 m
    const vol = () => textOf(having('bvol')[0]);
    assert.ok(vol().includes('(the first 6.5 m behind the wall are drawn)'));
    click(customButtons()[0]);
    assert.ok(vol().includes('Empty volume 20.00 × 19.86 m (the first 12.0 m behind the wall are drawn)'), vol());
    assert.deepEqual([roomField(1, 'depth').attrs.min, roomField(1, 'depth').attrs.max], ['3.00', '19.86']);
    typeIn(1, 'depth', '15');
    assert.ok(vol().includes('(the first 16.5 m behind the wall are drawn)'), vol());
    assert.ok(button(body(), 'Use this layout') && dialogText().includes('5.00 × 15.00 m · 75.0 m² · $550,000'), dialogText().slice(0, 900));
    // the back edge: while it is dragged, what is drawn does not change, and the edge stops at what is drawn; released, more is drawn
    const deep = (d) => ({ clientX: 100, clientY: 600 - (0.4 + d) / 16.9 * 600 });
    grab(edgeHandle(1, 'back'), deep(15)); moveTo(deep(16.2));
    assert.equal(roomField(1, 'depth').value, '16.20'); assert.ok(vol().includes('the first 16.5 m'));
    moveTo({ clientX: 100, clientY: -50 });
    assert.equal(roomField(1, 'depth').value, '16.50'); assert.ok(vol().includes('the first 16.5 m'));
    release({ clientX: 100, clientY: -50 });
    assert.ok(vol().includes('(the first 18.0 m behind the wall are drawn)'), vol());
    typeIn(1, 'depth', '19.86');
    assert.ok(!String(having('bvol')[0].className).split(' ').includes('cut') && vol().endsWith('Empty volume 20.00 × 19.86 m'), vol());
    assert.ok(button(body(), 'Use this layout'));
    typeIn(1, 'depth', '19.87');
    assert.ok(dialogText().includes('A custom room is deeper than the space behind the wall.') && !button(body(), 'Use this layout'));
    for (const r of having('broom')) { const m = /bottom:([\d.]+)%;height:([\d.]+)%/.exec(r.attrs.style); assert.ok(m && +m[1] + +m[2] <= 100.01, r.attrs.style); }
    click(button(body(), 'Back to ready-made rooms'));
    assert.ok(vol().includes('(the first 6.5 m behind the wall are drawn)'));
    choose(doorSelect(1), 0);
    assert.equal(sandbox.VCLStudio.layoutOf(sandbox.VCLStudio.buildings.find((q) => q.id === 'site01')).none, true, 'nothing was chosen');
  });

  await atest('a server that writes the projects in the older form is refused at every way of sending, until it is restarted', async () => {
    const api = sandbox.VCLStudio.api;
    game.posts.length = 0; game.link = undefined;
    try {
      await sandbox.VCLStudio.gameInit();
      assert.ok(toastText().includes('older than this page'), toastText());
      for (const path of ['/api/game', '/api/restore', '/api/buildings', '/api/remote']) {
        const r = await api(path, { id: 'x' });
        assert.equal(r.res.code, 'old_server'); assert.ok(r.res.error.includes('Nothing was sent'));
      }
      await sandbox.VCLStudio.toGame();
      assert.equal(game.posts.length, 0, 'nothing left the page');
      assert.equal((await api('/api/game')).res.ok, true, 'reading still works');
    } finally { game.link = 2; }
    assert.notEqual((await api('/api/buildings', { building: 'x', layout: null })).res.code, 'old_server', 'a restarted server is taken without reloading the page');
    assert.equal(game.posts.length, 1);
    game.posts.length = 0;
  });

  await atest('a local server left running from before the update is recognised: nothing is sent, the user is told to restart it', async () => {
    const real = sandbox.fetch;
    game.posts.length = 0;
    sandbox.fetch = async (url, o) => {
      if (url === '/api/backups') return { status: 404, ok: false, json: async () => { throw new Error('not JSON'); } };
      const r = await real(url, o), v = await r.json();
      delete v.rev; delete v.waiting_rev;
      return { status: r.status, ok: r.ok, json: async () => v };
    };
    try {
      await sandbox.VCLStudio.toGame();
      assert.ok(toastText().includes('older than this page'), toastText());
      await sandbox.VCLStudio.showBackups();
      assert.ok(toastText().includes('older than this page'), toastText());
      assert.equal(game.posts.length, 0);
    } finally { sandbox.fetch = real; }
  });

  // ---- the real data: a second page, started on studio/js/buildings-data.js as it is --------------------------
  // Nothing here counts on how many surveyed sites the data holds, or on which ones.
  const real = newPage();
  const rBody = () => real.byId['dialog-body'];
  const rHaving = (cls) => walk(rBody()).filter((n) => String(n.className).split(' ').includes(cls));
  const rText = () => textOf(rBody());
  const rDoor = (n) => walk(rBody()).find((x) => x.tagName === 'SELECT' && String(x.attrs.title).startsWith('The room behind door ' + n));
  const rHomes = () => real.byId.property.children.map((o) => o.attrs.value);

  await atest('real data: the page starts with every real building, and the surveyed sites add nothing to the Home list', async () => {
    for (const f of SCRIPTS) real.run(f);
    const V = real.sandbox.VCLStudio, rows = real.sandbox.VCL_BUILDINGS.filter((b) => !b.place), Pr = real.sandbox.VCLProject;
    assert.ok(Array.isArray(rows) && rows.length >= 1);
    assert.equal(V.buildings.length, rows.length, 'every row of the real data is a building of the page');
    assert.deepEqual(plain(V.buildings.map((b) => b.id)), plain(rows.map((b) => b.id)));
    const seen = V.buildings.filter((b) => b.verified), sites = V.buildings.filter((b) => !b.verified);
    assert.ok(seen.some((b) => b.id === 'borough'));
    assert.equal(sites.length, rows.filter((b) => b.verified === false).length);
    // the Home list: the homes of the buildings seen in the game and the other fixed homes, nothing else
    const expected = Array.from(Pr.Buildings.homes(real.sandbox.VCL_PROPERTIES, seen, {}), (p) => p.property.id);
    assert.deepEqual(rHomes(), expected.concat(['__new']));
    assert.equal(V.state.doc.property.id, real.sandbox.VCL_PROPERTIES[0].property.id);
    // the list of buildings: all of them, in the suggested order (seen in the game, confidence A, B, the rest; widest first)
    await V.showBuildings();
    assert.ok(rText().includes(rows.length === 1 ? 'The Borough' : rows.length + ' buildings'), rText().slice(0, 200));
    const rank = (b) => (b.verified ? 0 : (b.confidence === 'A' ? 2 : (b.confidence === 'B' ? 3 : 4)));
    const order = V.buildings.slice().sort((x, y) => rank(x) - rank(y) || Pr.Buildings.width(y) - Pr.Buildings.width(x) || x.name.localeCompare(y.name) || x.id.localeCompare(y.id));
    if (rows.length > 1) {
      assert.equal(real.byId.dialog.className, 'wide');
      const shown = rHaving('bsite');
      assert.equal(shown.length, Math.min(80, rows.length));
      assert.deepEqual(shown.map((n) => n.children[0].textContent), plain(order.slice(0, shown.length).map((b) => b.name)));
      assert.ok(textOf(shown[0]).includes('measured in the game'));
      // two buildings with the same name can be told apart in the list
      const count = {}; for (const b of V.buildings) count[b.name] = (count[b.name] || 0) + 1;
      order.slice(0, shown.length).forEach((b, i) => { if (count[b.name] > 1) assert.ok(textOf(shown[i]).includes(b.id), b.id + ' is named in its row'); });
      // a building far down the list is still shown in it when it is opened: the list grows as far as needed
      const far = order[order.length - 1];
      await V.showBuildings(far.id);
      const on = rHaving('bsite').filter((n) => String(n.className).split(' ').includes('on'));
      assert.equal(on.length, 1); assert.ok(textOf(on[0]).includes(far.name));
      assert.equal(rHaving('bsite').length, Math.min(order.length, Math.ceil(order.length / 80) * 80));
      assert.ok(textOf(rHaving('bhead')[0]).includes(far.name));
    }
  });

  await atest('buildings: the room of a home at a door is set here and left for the game; a new home is ordered at a door', async () => {
    const site = sandbox.VCLStudio.buildings.find((x) => !x.verified && x.doors.length >= 1), built = sandbox.VCLStudio.buildings.find((x) => x.verified);
    const dbody = () => byId['dialog-body'], dtext = () => textOf(dbody());
    const rowOf = (id) => walk(dbody()).find((n) => n.attrs && n.attrs['data-home'] === id);
    const inputsOf = (node) => walk(node).filter((n) => n.tagName === 'INPUT');
    const typeIn = (input, value) => { input.value = String(value); input.listeners.input({ target: input }); };
    const press = async (node) => { click(node); await settle(); await settle(); };
    game.running = false; game.posts.length = 0; game.layouts = {}; game.status = {};
    // a server that does not know the homes at doors, then a game that has not told them yet: nothing is offered
    game.remote = null;
    await sandbox.VCLStudio.showBuildings(site.id);
    assert.ok(!dtext().includes('Homes at doors'), dtext().slice(0, 600));
    game.remote = { mode: null, homes: {}, orders: {}, status: {} };
    await sandbox.VCLStudio.showBuildings(site.id);
    assert.ok(dtext().includes('the game has not told its homes yet'));
    assert.equal(button(dbody(), 'Create at door 1'), undefined);
    // two homes at this building (one owned by the loaded save), one elsewhere
    game.remote = { mode: 'real', homes: {
      'remote.1': { w: 800, d: 650, owned: false, site: site.id, name: 'Home 1' },
      'remote.2': { w: 1200, d: 1000, owned: true, site: site.id, name: 'Loft 2' },
      'remote.3': { w: 600, d: 600, owned: false, site: null, name: 'Private home 3' } }, orders: {}, status: { 'remote.1': 'refused|inside|900x700' } };
    await sandbox.VCLStudio.showBuildings(site.id);
    for (const part of ['Homes at doors', '2 homes at the doors of this building', 'Home 1', '8.0 \u00d7 6.5 m in the game', 'for sale, $380,000', 'Loft 2', 'yours in the loaded save',
      'sell it in the game first', 'Homes at other doors (1)', 'Private home 3', 'Last order (9.0 \u00d7 7.0 m) was refused by the game: the player was standing in it', 'New home'])
      assert.ok(dtext().includes(part), part + ' / ' + dtext().slice(0, 1800));
    assert.equal(walk(dbody()).filter((n) => n.tagName === 'BUTTON' && n.textContent === 'Send this room to the game').length, 2, 'not for the home the save owns');
    assert.equal(rowOf('remote.2'), undefined);
    // the size is typed in metres, put on the half metre, with its area and price as it is typed
    let row = rowOf('remote.1'), [w, d] = inputsOf(row);
    assert.equal(w.value, '8'); assert.equal(d.value, '6.5');
    typeIn(w, '10.2'); typeIn(d, '9.5');
    assert.ok(textOf(row).includes('= 10.0 \u00d7 9.5 m \u00b7 95.0 m\u00b2 \u00b7 $695,000'), textOf(row));
    // a size the game cannot build is said, and nothing is sent
    typeIn(w, '2');
    assert.ok(textOf(row).includes('A room is 3 to 25 m each way.'));
    await press(button(row, 'Send this room to the game'));
    assert.equal(game.posts.length, 0); assert.ok(toastText().includes('A room is 3 to 25 m each way.'));
    // never while the game runs
    typeIn(w, '10.2');
    game.running = true;
    await press(button(row, 'Send this room to the game'));
    assert.ok(toastText().includes('The game is running') && toastText().includes('Nothing was sent'), toastText());
    assert.deepEqual(game.remote.orders, {});
    game.running = false; game.posts.length = 0;
    // sent: the order waits for the game, and can be taken back
    await press(button(rowOf('remote.1'), 'Send this room to the game'));
    assert.deepEqual(game.posts.map((q) => [q.url, q.body]), [['/api/remote', { target: 'remote.1', size: '1000x950' }]]);
    assert.equal(game.posts[0].headers['X-VCL-Studio'], '1');
    // the message is on the open window, not behind it (the page of the tests has no parents: one is given to it)
    byId.toast.parentNode = {}; byId.dialog.open = true; await press(button(rowOf('remote.1'), 'Send this room to the game'));
    assert.ok(byId.dialog.children.includes(byId.toast)); game.posts.pop(); byId.toast.parentNode = null; byId.dialog.open = false;
    assert.ok(toastText().includes('Room of Home 1 (10.0 \u00d7 9.5 m) sent') && toastText().includes('the next time a save is loaded'), toastText());
    row = rowOf('remote.1');
    assert.ok(textOf(row).includes('Waiting for the game: 10.0 \u00d7 9.5 m'), textOf(row));
    assert.deepEqual(inputsOf(row).map((i) => i.value), ['10', '9.5'], 'the size that waits is the one shown');
    await press(button(row, 'Take back'));
    assert.deepEqual(game.posts[1].body, { target: 'remote.1', size: null });
    assert.deepEqual(game.remote.orders, {});
    assert.ok(!textOf(rowOf('remote.1')).includes('Waiting for the game') && toastText().includes('Order taken back'));
    assert.equal(button(rowOf('remote.1'), 'Take back'), undefined);
    // a new home at a door of this building: ordered at the size typed, shown as waiting, taken back
    const fresh = () => walk(dbody()).find((n) => String(n.className) === 'rhome' && textOf(n).includes('New home'));
    const [nw, nd] = inputsOf(fresh());
    assert.equal(nw.value, '8'); assert.equal(nd.value, '6');
    typeIn(nw, '12'); typeIn(nd, '7.5');
    await press(button(fresh(), 'Create at door 1'));
    assert.deepEqual(game.posts[2].body, { target: site.id + '@1', size: '1200x750' });
    assert.ok(textOf(fresh()).includes('Door 1: a new home of 12.0 \u00d7 7.5 m waits for the game'), textOf(fresh()));
    await press(button(fresh(), 'Take back door 1'));
    assert.deepEqual(game.remote.orders, {});
    // what the game said of a door it created a home at
    game.remote.status[site.id + '@1'] = 'created|remote.4|1200x750';
    await sandbox.VCLStudio.showBuildings(site.id);
    assert.ok(dtext().includes('Door 1: Last order: the game created a home here (12.0 \u00d7 7.5 m). It is for sale in the game.'), dtext().slice(0, 1800));
    // a free plan open in the editor can be built at a door: the room at the plan's size, and the plan itself
    // (one metre lower, for the door) left with the order; with a home of the game open, nothing of the kind shows
    const planAt = () => walk(dbody()).find((n) => String(n.className) === 'rline' && textOf(n).includes('Your open plan'));
    assert.equal(planAt(), undefined);
    const homeBefore = P().pack(S().doc);
    sandbox.VCLStudio.load(P().Plans.make('two_bed', 'My T3'));
    sandbox.VCLStudio.place(sofa(), -2, 1.5);
    await sandbox.VCLStudio.showBuildings(site.id);
    const planLine = planAt();
    assert.ok(textOf(planLine).includes('Your open plan "My T3"') && textOf(planLine).includes('10.0 \u00d7 8.0 m') && textOf(planLine).includes('5 partitions, 1 item'), 'plan line: ' + JSON.stringify(textOf(planLine)) + ' items ' + S().doc.items.length + ' id ' + S().doc.property.id);
    await press(button(planLine, 'Build my plan at door 2'));
    const sent = game.posts[game.posts.length - 1].body;
    assert.equal(sent.target, site.id + '@2');
    assert.equal(sent.size, '1000x800');
    assert.equal(sent.project.property.id, site.id + '@2');
    assert.equal(sent.project.property.name, 'My T3');
    assert.equal(sent.project.walls.length, 5);
    assert.equal(sent.project.items.length, 1);
    assert.equal(sent.project.items[0][3], -1, 'the floor of a home at a door is one metre under its frame');
    assert.equal(P().check(JSON.parse(JSON.stringify(sent.project))).ok, true);
    assert.ok(toastText().includes('"My T3"') && toastText().includes('sent'), toastText());
    // an unowned home at a door can take the plan too
    await press(button(rowOf('remote.1'), 'Send my plan here'));
    const again2 = game.posts[game.posts.length - 1].body;
    assert.equal(again2.target, 'remote.1'); assert.equal(again2.size, '1000x800'); assert.equal(again2.project.property.id, 'remote.1');
    await press(button(rowOf('remote.1'), 'Take back'));
    await press(button(walk(dbody()).find((n) => String(n.className) === 'rhome' && textOf(n).includes('New home')), 'Take back door 2'));
    sandbox.VCLStudio.load(homeBefore);
    await sandbox.VCLStudio.showBuildings(site.id);
    // a door that already has a home: said, and nothing can be sent there; the other door stays free
    {
      const was = game.remote, g = site.geo, len = Math.hypot(g.ux, g.uy), k = +/BACK\s*=\s*([\d.]+)/.exec(require('node:fs').readFileSync(path.join(__dirname, '..', '..', 'core', 'vcl_methods.luau'), 'utf8'))[1];
      const at = (n, off) => ({ x: site.doors[n - 1].x - g.ux / len * k + (off || 0), y: site.doors[n - 1].y - g.uy / len * k, z: g.floor + 1 });
      const taken = (n) => walk(dbody()).find((q) => q.attrs && q.attrs['data-taken'] === site.id + '@' + n);
      const show = async (homes, status) => { game.remote = { mode: 'real', homes, orders: {}, status: status || {} }; await sandbox.VCLStudio.showBuildings(site.id); };
      const home = (extra) => Object.assign({ w: 1000, d: 800, owned: true, site: site.id, name: 'Home 1' }, extra);
      sandbox.VCLStudio.load(P().Plans.make('signature', ''));
      const all = site.doors.length;
      await show({ 'remote.1': home(at(1)) });
      assert.ok(textOf(taken(1)).includes('Door 1: "Home 1" is here.'), dtext().slice(0, 900));
      assert.equal(button(dbody(), 'Build my plan at door 1'), undefined); assert.equal(button(dbody(), 'Create at door 1'), undefined);
      if (all > 1) assert.ok(button(dbody(), 'Build my plan at door 2')); else assert.ok(dtext().includes('pick another building'));
      // every door taken: the reason and what to do, no button left
      const full = {}; site.doors.forEach((q, i) => { full['remote.' + (i + 1)] = home(Object.assign({ name: 'Home ' + (i + 1) }, at(i + 1))); });
      await show(full);
      assert.ok(dtext().includes('No free door in this building. To build "VCL Signature Apartment", pick another building'), dtext().slice(0, 900));
      assert.ok(!walk(dbody()).some((q) => q.attrs && String(q.attrs['data-plan'] || '').includes('@')));
      // another home of the place holds a door only when it is as close as the game forbids, on the same floor
      await show({ 'remote.1': home(Object.assign(at(1, 1.4), { site: null })) }); assert.ok(taken(1));
      await show({ 'remote.1': home(Object.assign(at(1, 1.6), { site: null })) }); assert.equal(taken(1), undefined);
      await show({ 'remote.1': home(Object.assign(at(1), { z: g.floor + 9 })) }); assert.equal(taken(1), undefined);
      // a server from before gives no position: the refusal of the game is enough
      await show({ 'remote.1': home() }); assert.equal(taken(1), undefined);
      await show({ 'remote.1': home() }, { [site.id + '@1']: 'refused|too_close|1150x850' }); assert.ok(taken(1));
      sandbox.VCLStudio.load(homeBefore);
      game.remote = was; await sandbox.VCLStudio.showBuildings(site.id);
    }
    // a building whose apartments are built inside: no new home at its doors, the homes elsewhere are still reachable
    await sandbox.VCLStudio.showBuildings(built.id);
    assert.equal(button(dbody(), 'Create at door 1'), undefined);
    assert.ok(dtext().includes('Homes at other doors (3)') && !dtext().includes('New home'), dtext().slice(0, 1200));
    // a server refusal is said in plain words
    game.remote.homes['remote.3'].owned = false;
    const ghost = rowOf('remote.3');
    delete game.remote.homes['remote.3'];
    await press(button(ghost, 'Send this room to the game'));
    assert.ok(toastText().includes('Refused: the game does not know this home. Nothing was sent.'), toastText());
    game.remote = null; game.posts.length = 0;
  });

  await atest('the Buildings screen opened in the first instant of the page waits for the link with the game', async () => {
    const page = newPage();
    let answer = null;
    const asked = [];
    page.sandbox.location = { protocol: 'http:' };
    page.sandbox.fetch = (url) => {
      if (url.startsWith('/api/')) asked.push(url);           // (the page also looks for the optional real shapes)
      const reply = (value) => ({ status: 200, ok: true, json: async () => value });
      if (url === '/api/game') return new Promise((resolve) => { answer = () => resolve(reply({ ok: true, link: 2, present: true, running: false, projects: {}, skipped: {}, waiting: [], rev: {}, waiting_rev: {} })); });
      if (url === '/api/buildings') return Promise.resolve(reply({ ok: true, running: false, layouts: { testsite: '1/1:4/' }, status: { testsite: 'refused|no_fit|1/1:4/' } }));
      return Promise.resolve({ status: 404, ok: false, json: async () => ({}) });
    };
    for (const f of SCRIPTS) {
      if (f === 'js/app.js') vm.runInContext('window.VCL_BUILDINGS = window.VCL_BUILDINGS.filter((b) => b.id === "borough").concat(' + JSON.stringify(surveyedSites().slice(0, 2)) + ');', page.sandbox);
      page.run(f);
    }
    assert.deepEqual(asked, ['/api/game']); assert.equal(typeof answer, 'function');
    const opening = page.sandbox.VCLStudio.showBuildings('testsite');
    await settle();
    assert.equal(page.byId['dialog-body'], undefined, 'nothing is shown while the link is being looked for');
    assert.deepEqual(asked, ['/api/game']);
    answer();
    await opening;
    const text = textOf(page.byId['dialog-body']);
    assert.deepEqual(asked, ['/api/game', '/api/buildings', '/api/remote']);
    assert.ok(!text.includes('The game is not linked') && !text.includes('could not be read'), text.slice(-700));
    assert.ok(text.includes('In the game: 1 apartment: Room 5 m (door 1)') && text.includes('In the Studio: no apartment'), text.slice(-700));
    assert.ok(text.includes('The game refused the layout "1 apartment: Room 5 m (door 1)" at its last start'), text.slice(-700));
  });

  await atest('real data: the addresses: one entry per building, by district, never said to be seen in the game', async () => {
    const V = real.sandbox.VCLStudio, places = real.sandbox.VCL_BUILDINGS.filter((b) => b.place);
    assert.ok(places.length >= 200); assert.equal(V.addresses.length, places.length, 'every address is kept');
    assert.equal(new Set(places.map((b) => b.id)).size, places.length);
    for (const b of places) {
      assert.ok(!/\(z -?\d|Site L\d|Near Site/.test(b.name), b.name); assert.ok(b.district && ['lobby', 'street', 'upstairs'].includes(b.kind), b.id);
    }
    assert.equal(new Set(places.map((b) => b.name + '|' + b.district)).size, places.length, 'no two buildings read the same');
    V.renderAddresses(places[0].id);
    assert.ok(rText().includes(places.length + ' buildings') && rText().includes('never seen in the game') && rText().includes('The game is not linked'), rText().slice(0, 400));
    const pick = (title) => walk(rBody()).find((n) => n.tagName === 'SELECT' && n.attrs.title === title);
    const area = pick('District'), wanted = places[0].district;
    area.value = wanted; area.listeners.change({ target: area });
    assert.equal(rHaving('bsite').length, Math.min(80, places.filter((b) => b.district === wanted).length));
    area.value = 'all'; area.listeners.change({ target: area });
    // the two lists lead to each other
    click(walk(rBody()).find((n) => n.tagName === 'BUTTON' && n.textContent.startsWith('Rooms built inside')));
    assert.ok(rText().includes(V.buildings.length + ' buildings'));
    click(walk(rBody()).find((n) => n.tagName === 'BUTTON' && n.textContent.startsWith('Homes at doors')));
    assert.ok(rText().includes(places.length + ' buildings'));
    await V.showBuildings(places[3].id);
    assert.ok(textOf(rHaving('bhead')[0]).includes(places[3].name));
  });

  await atest('addresses with the game linked: a home of an old site is shown at its address, a new one is ordered at a free door', async () => {
    const page = newPage(), posts = [];
    page.sandbox.location = { protocol: 'http:' };
    // where trial Apartment 2 stands: made at the old site of that building, before it had an address
    const homes = { 'remote.2': { name: 'Apartment 2', w: 800, d: 700, owned: false, site: 'bldg_m1112_m1478_z2', x: -1110.94, y: -1477.49, z: 3.03 },
      'remote.3': { name: 'Studio 3', w: 600, d: 500, owned: false, site: 'at_m1105_m1450', x: -1111.52, y: -1473.08, z: 3 } };
    page.sandbox.fetch = (url, how) => {
      const reply = (value) => ({ status: 200, ok: true, json: async () => value });
      if (how && how.method === 'POST') { posts.push(JSON.parse(how.body)); return Promise.resolve(reply({ ok: true, changed: true })); }
      if (url === '/api/game') return Promise.resolve(reply({ ok: true, link: 2, present: true, running: false, projects: {}, skipped: {}, waiting: [], rev: {}, waiting_rev: {} }));
      if (url === '/api/buildings') return Promise.resolve(reply({ ok: true, running: false, layouts: {}, status: {}, methods: {} }));
      if (url === '/api/remote') return Promise.resolve(reply({ ok: true, running: false, mode: 'trial', homes, orders: {}, status: {}, plans: [] }));
      return Promise.resolve({ status: 404, ok: false, json: async () => ({}) });
    };
    for (const f of SCRIPTS) page.run(f);
    await settle(); await settle();
    await page.sandbox.VCLStudio.showBuildings('at_m1105_m1450');
    const body = () => page.byId['dialog-body'], text = () => textOf(body());
    assert.ok(text().includes('2 homes at the doors of this building') && text().includes('Apartment 2') && text().includes('Door 4: "Studio 3" is here'), text().slice(-900));
    const make = walk(body()).filter((n) => n.tagName === 'BUTTON' && String(n.textContent).startsWith('Create at door '));
    const doors = page.sandbox.VCLStudio.addresses.find((b) => b.id === 'at_m1105_m1450').doors.length;
    assert.equal(make.length, Math.min(4, doors) - 1);
    click(make[0]); await settle(); await settle();
    assert.equal(posts.length, 1); assert.ok(/^at_m1105_m1450@[1-4]$/.test(posts[0].target) && /^\d+x\d+$/.test(posts[0].size), JSON.stringify(posts));
    // a surveyed volume nobody can reach from the street offers no new home, and leads to the addresses
    const lost = page.sandbox.VCLStudio.buildings.find((b) => !b.verified && !b.address);
    page.sandbox.VCLStudio.renderBuildings(lost.id);
    assert.ok(text().includes('No way from the street to these doors is known.') && !text().includes('Create at door'), text().slice(0, 900));
  });

  await atest('real data: every surveyed site opens marked as never seen in the game, without apartment, and takes a room behind its first door', async () => {
    const V = real.sandbox.VCLStudio, Pr = real.sandbox.VCLProject, sites = V.buildings.filter((b) => !b.verified);
    const roomless = [], homesBefore = rHomes();
    for (const b of sites) {
      V.renderBuildings(b.id);
      const head = textOf(rHaving('bhead')[0]), text = rText(), raw = real.sandbox.VCL_BUILDINGS.find((r) => r.id === b.id);
      for (const part of [b.name, 'Surveyed offline - never seen in the game', 'not checked in the game', 'No apartment yet', 'The game is not linked'].concat(plain(raw.checks || [])))
        assert.ok(text.includes(part), b.id + ': ' + part);
      if (raw.confidence) assert.ok(head.includes('Confidence of the survey: ' + raw.confidence), b.id + ': its confidence');
      if (raw.gps) assert.ok(head.includes([raw.gps.x, raw.gps.y, raw.gps.z].map((v) => v.toFixed(2)).join(', ')), b.id + ': its GPS point');
      // never worded as working (the words of the data itself set aside)
      let own = head;
      for (const part of [b.name, raw.district || '', raw.access || ''].concat(plain(raw.checks || []))) if (part) own = own.split(part).join('');
      assert.ok(!/\bworks\b|ready to|validated|confirmed in|seen in the game\b(?!:)/i.test(own.replace('never seen in the game', '')), b.id + ': ' + own);
      assert.equal(rHaving('broom').length, 0, b.id); assert.equal(rHaving('lcard').length, 0, b.id);
      assert.equal(button(rBody(), 'Use this layout'), undefined, b.id); assert.equal(button(rBody(), 'Send this layout to the game'), undefined, b.id); assert.equal(button(rBody(), 'Open apartment'), undefined, b.id);
      // every door is on the plan, and at least one ready-made room can be chosen behind the first one
      assert.equal(rHaving('bhall').length, b.doors.length, b.id + ': its doors on the plan');
      for (const d of rHaving('bhall')) { const m = /left:([-\d.]+)%;width:([\d.]+)%/.exec(d.attrs.style); assert.ok(m && +m[1] >= 0 && +m[1] + +m[2] <= 100.01, b.id + ': a door inside the plan (' + d.attrs.style + ')'); }
      const free = rDoor(1).children.filter((o) => o.attrs.value !== '0' && !('disabled' in o.attrs));
      if (!free.length) { roomless.push(b.id); continue; }
      const sel = rDoor(1); sel.value = free[0].attrs.value; sel.listeners.change({ target: sel });
      assert.equal(rHaving('broom').length, 1, b.id + ': one room on the plan');
      assert.ok(rText().includes('computed, not yet seen in game') && !rText().includes('· measured in the game'), b.id);
      assert.ok(button(rBody(), 'Use this layout'), b.id + ': the composed room can be used');
      assert.equal(button(rBody(), 'Send this layout to the game'), undefined, b.id);
      for (const r of rHaving('broom')) { const m = /left:([-\d.]+)%;width:([\d.]+)%/.exec(r.attrs.style); assert.ok(m && +m[1] >= -0.01 && +m[1] + +m[2] <= 100.01, b.id + ': the room inside the plan (' + r.attrs.style + ')'); }
    }
    assert.deepEqual(roomless, [], 'real sites where no ready-made room can be chosen behind the first door');
    assert.deepEqual(rHomes(), homesBefore, 'looking at sites and composing rooms adds no home');
    assert.deepEqual(Object.keys(JSON.parse(real.storage.get('vcl-studio/layouts') || '{}')), [], 'nothing was chosen');
    if (!sites.length) return;
    // using the composed room of one site (a confidence A one when there is one): its apartment is a home, and only it
    const b = sites.find((q) => q.confidence === 'A') || sites[0];
    V.renderBuildings(b.id);
    const sel = rDoor(1); sel.value = sel.children.find((o) => o.attrs.value !== '0' && !('disabled' in o.attrs)).attrs.value; sel.listeners.change({ target: sel });
    click(button(rBody(), 'Use this layout'));
    assert.deepEqual(rHomes().filter((id) => !homesBefore.includes(id)), [b.doors[0].unit]);
    const option = real.byId.property.children.find((o) => o.attrs.value === b.doors[0].unit);
    assert.ok(option.textContent.includes('surveyed, not seen in game'), option.textContent);
    assert.equal(V.layoutOf(b).units.length, 1);
    assert.ok(textOf(rHaving('bsite')[1] || {}).includes(b.name), 'a site with a layout comes right after the buildings seen in the game');
    click(button(rBody(), 'Open apartment 1'));
    assert.equal(V.state.doc.property.id, b.doors[0].unit);
    assert.ok(textOf(real.byId.audit).includes('Computed room: not yet seen in the game.') && textOf(real.byId.audit).includes('Surveyed offline - never seen in the game'));
    assert.equal(Pr.check(Pr.pack(V.state.doc)).ok, true);
    // and back to no apartment: the home goes
    V.renderBuildings(b.id);
    const again = rDoor(1); again.value = '0'; again.listeners.change({ target: again });
    click(button(rBody(), 'Use no apartment'));
    assert.deepEqual(rHomes().slice().sort(), homesBefore.slice().sort(), 'the same homes as before the site was laid out');
  });


  test('after all of the above, the page still only refers to elements that exist in index.html', () => {
    const html = fs.readFileSync(path.join(STUDIO, 'index.html'), 'utf8');
    const ids = new Set([...html.matchAll(/id="([\w-]+)"/g)].map((m) => m[1]));
    assert.deepEqual(Object.keys(byId).filter((id) => !ids.has(id)), []);
    for (const id of ['btn-backups', 'opt-step', 'opt-show-grid', 'opt-dims', 'dialog-form']) assert.ok(ids.has(id) && byId[id], id);
  });

  test('the look: the palette of the in-game phone app is the one the page is built on', () => {
    const css = fs.readFileSync(path.join(STUDIO, 'studio.css'), 'utf8');
    for (const rgb of ['rgb(24, 12, 44)', 'rgb(255, 62, 150)', 'rgb(255, 150, 70)', 'rgb(70, 225, 215)', 'rgb(255, 250, 244)']) assert.ok(css.includes(rgb), rgb);
    assert.ok(!/text-overflow:\s*ellipsis/.test(css), 'no text is cut with an ellipsis');
    assert.ok(!/https?:\/\//.test(css), 'nothing loaded from the network');
  });

  // ---- the shell around the editor (js/shell.js): palette, panels, motion ------------------------------------
  // A page of its own, with the shell loaded after the editor as in index.html.
  const shellPage = newPage();
  test('the shell: loaded by the page after the editor, nothing from the network, and harmless without a real page', () => {
    const html = fs.readFileSync(path.join(STUDIO, 'index.html'), 'utf8'), src = fs.readFileSync(path.join(STUDIO, 'js', 'shell.js'), 'utf8');
    const order = [...html.matchAll(/<script src="([^"]+)"/g)].map((m) => m[1]);
    assert.ok(order.indexOf('js/edition.js') >= 0 && order.indexOf('js/edition.js') < order.indexOf('js/app.js'), 'the edition is known before the editor starts');
    assert.deepEqual(order.filter((f) => f !== 'js/edition.js'), SCRIPTS.concat('js/shell.js', 'js/ready.js'), 'the editor first, then its shell, then the check that everything started');
    assert.ok(!/https?:\/\//.test(src), 'the shell loads nothing from the network');
    for (const f of order) shellPage.run(f);
    assert.ok(shellPage.sandbox.VCLStudio && shellPage.sandbox.VCLShell.commands.length > 20);
    // every element the shell asks for by id is in index.html
    const ids = new Set([...html.matchAll(/id="([\w-]+)"/g)].map((m) => m[1]));
    assert.deepEqual([...src.matchAll(/\$\('([\w-]+)'\)/g)].map((m) => m[1]).filter((id) => !ids.has(id)), []);
  });

  test('the command palette: each command clicks a control of the page or replays a shortcut the editor already has', () => {
    const html = fs.readFileSync(path.join(STUDIO, 'index.html'), 'utf8');
    const ids = new Set([...html.matchAll(/id="([\w-]+)"/g)].map((m) => m[1]));
    const V = shellPage.sandbox.VCLStudio, Sh = shellPage.sandbox.VCLShell, st = V.state;
    for (const c of Sh.commands) {
      assert.equal([c.click, c.key, c.ui].filter(Boolean).length, 1, c.label + ': one way to run');
      assert.ok(typeof c.label === 'string' && c.label && typeof c.group === 'string' && c.group, 'named');
      if (c.click) assert.ok(ids.has(c.click), c.label + ': #' + c.click + ' is in index.html');
      // a control of the editor has its handler (the buttons of the game link get theirs when the link is found)
      if (c.click && c.group !== 'Game') assert.equal(typeof (c.toggle ? shellPage.byId[c.click].onchange : shellPage.byId[c.click].onclick), 'function', c.label);
    }
    // a shortcut is replayed as the shell does it: a key press on the page itself, not in a field
    const replay = (label) => { const c = Sh.commands.find((q) => q.label === label); shellPage.docListeners.keydown(Object.assign({ code: '', target: {}, preventDefault: noop, ctrlKey: false, shiftKey: false }, c.key)); };
    const model = 'prop_am_sofa_07a_3s', z = st.doc.zones[0];
    V.place(model, z.x, z.y);
    const n = st.doc.items.length;
    replay('Duplicate the selection');
    assert.equal(st.doc.items.length, n + 1);
    replay('Delete the selection');
    assert.equal(st.doc.items.length, n);
    shellPage.byId[Sh.commands.find((q) => q.label === 'Undo').click].onclick();
    assert.equal(st.doc.items.length, n + 1);
    replay('Select everything on this level');
    assert.equal(st.sel.size, n + 1);
    replay('Build a partition'); assert.equal(st.tool, 'build');
    replay('Select and move'); assert.equal(st.tool, 'select');
    // the search: every word must be in the line
    assert.deepEqual(Array.from(Sh.search(Sh.commands, 'dup sel'), (c) => c.label), ['Duplicate the selection']);
    assert.equal(Sh.search(Sh.commands, '').length, Sh.commands.length);
    assert.equal(Sh.search(Sh.commands, 'no such action').length, 0);
  });

  test('the status of the shell: save state, floor area and grid follow the project; a message plays its entrance again', () => {
    const V = shellPage.sandbox.VCLStudio, st = V.state, el = shellPage.byId;
    assert.equal(el['top-state'].textContent, 'Modified'); assert.equal(el['top-state'].attrs['data-dirty'], '1');
    V.saveLocal('Shell test');
    assert.equal(el['top-state'].textContent, 'Up to date'); assert.equal(el['top-state'].attrs['data-dirty'], '0');
    const f = st.doc.floors[0], area = st.doc.zones.filter((q) => q.kind !== 'exterior' && f.z >= q.zmin - 0.5 && f.z < q.zmax).reduce((a, q) => a + 4 * q.hx * q.hy, 0);
    assert.ok(area > 1);
    assert.equal(el['st-area'].textContent, area.toFixed(1) + ' m² on this level');
    assert.ok(el['st-grid'].textContent.startsWith('grid ' + Math.round(st.step * 100) + ' cm'), el['st-grid'].textContent);
    el['opt-step'].onchange({ target: { value: '25' } });
    assert.ok(el['st-grid'].textContent.startsWith('grid 25 cm'), el['st-grid'].textContent);
    const turn = el.toast.attrs['data-turn'];
    V.saveLocal('Shell test');
    assert.notEqual(el.toast.attrs['data-turn'], turn);
    // the 3D views take the plan's options away with the plan, and the page knows the mode
    V.setMode('2d');
    assert.equal(el.options.hidden, false); assert.equal(shellPage.sandbox.document.body.attrs['data-mode'], '2d');
  });

  test('the look of the shell: motion stops for who asks for none, and the palette of the phone app is still the base', () => {
    const css = fs.readFileSync(path.join(STUDIO, 'studio.css'), 'utf8');
    assert.ok(/@media \(prefers-reduced-motion: reduce\)\s*\{[^}]*animation: none !important;[^}]*transition: none !important;/.test(css), 'all motion off on request');
    for (const rgb of ['rgb(18, 9, 36)', 'rgb(46, 26, 78)', 'rgb(66, 38, 106)', 'rgb(255, 246, 236)', 'rgb(186, 166, 214)']) assert.ok(css.includes(rgb), rgb);
    assert.ok(/:focus-visible[^{]*\{[^}]*outline:/.test(css), 'the keyboard focus is drawn');
  });

  console.log(passed + ' passed' + (process.exitCode ? ', some FAILED' : ', 0 failed') + ' (studio screen)');
})();

