// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// Villas of several storeys:  node tests/studio/villa.test.js
// First a villa as a project and as a file, then the editor on a stand-in page, then what is sent to the game.
'use strict';
const assert = require('node:assert/strict'), path = require('node:path');
const { openPage, walk, textOf, click, button, change, having, STUDIO, noop } = require('./page.js'), { house, EDITS, make } = require('./villa_edits.js');
const js = (n) => require(path.join(STUDIO, 'js', n)), P = js('vcl-project.js'), E = js('edit.js'), Share = js('vcl-share.js'), VP = js('villa-plan.js'), D = js('villa-doc.js'), R = js('villa-rules.js');
let passed = 0;
const jobs = [];
function test(name, fn) { jobs.push([name, fn]); }
const near = (a, b, tol, what) => assert.ok(Math.abs(a - b) <= (tol || 0.0101), (what || '') + ' ' + a + ' is not ' + b), again = (v) => JSON.parse(JSON.stringify(v));
const NAMES = { coastal: 'Modern Coastal Villa', mansion: 'Vice Hills Mansion', suburban: 'Suburban Family Home' }, FLOORS = ['Garden', 'Ground floor', 'First floor', 'Roof'];

// ---- the project and the file ------------------------------------------------------------------------------------------------
test('the three villas and the empty plot are projects that open and are written the same again', () => {
  for (const p of Object.keys(NAMES).map(D.preset).concat(D.START.map((s) => D.start(s.id)))) {
    assert.deepEqual(P.check(p), { ok: true }, p.property.name); assert.equal(p.version, 4); assert.equal(p.property.id, 'villa'); assert.equal(p.items.length, 0);
    const doc = D.open(again(p)); assert.equal(JSON.stringify(D.pack(D.open(D.pack(doc)))), JSON.stringify(D.pack(doc))); assert.match(D.picture(p), /^<svg .*<\/svg>$/s);
  }
  for (const id of Object.keys(NAMES)) { const p = D.preset(id); assert.equal(p.property.name, NAMES[id]); assert.deepEqual(R.check(VP.decode(p.villa)).list, [], id); assert.deepEqual(p.floors.map((f) => f.name), id === 'mansion' ? ['Garden', 'Ground floor', 'First floor', 'Second floor', 'Roof'] : FLOORS); }
});
test('a villa in a .vcl file says version 3 and comes back whole; the other projects are written as before', () => {
  const s = Share.wrap(D.preset('coastal'), {}).share, back = Share.parse(JSON.stringify(s));
  assert.equal(s.version, 3); assert.equal(back.ok, true); assert.deepEqual(D.pack(D.open(back.share.project)), D.pack(D.open(D.preset('coastal'))));
  const home = P.Plans.make('loft', '', true), garage = js('garage-doc.js').preset('double2');
  assert.ok(!('villa' in home) && home.version <= 2); assert.equal(Share.wrap(home, {}).share.version, 1); assert.equal(Share.wrap(garage, {}).share.version, 2);
});
test('a damaged villa is refused whole, with a sentence', () => {
  const p = D.preset('coastal'), bad = (o) => P.check(Object.assign(again(p), o)).code;
  for (const v of [p.villa.slice(0, -1), 5, '', p.villa.replace('coastal', 'nothing')]) assert.equal(bad({ villa: v }), 'bad_villa');
  assert.ok(P.MESSAGES.bad_villa); assert.equal(bad({ version: 9 }), 'newer');
});
test('openings: the nearest place where they fit, never one over another; slabs: a hole leaves only what panels cover', () => {
  const w = [0, -9, 8, 9, 8, [['dw', 4]]]; for (const s of [0, 6, 12, 18]) { const at = VP.fit(w, 'ww', s); const q = R.openings([0, -9, 8, 9, 8, [['dw', 4], ['ww', at]]]); assert.ok(q[0].b <= q[1].a + 0.01, String(at)); }
  assert.equal(VP.fit([0, 0, 8, 3, 8], 'dw', 1), null);
  const p = VP.preset('suburban'), n = p.slabs.length; assert.equal(VP.cut(p, 1, 0, 9, 2, 13, 'f'), true); assert.ok(p.slabs.length >= n); assert.ok(!VP.covers(p, 1, 1, 11, 'f')); assert.equal(VP.cut(p, 1, 40, 40, 41, 41, 'f'), false);
});
test('what the check adds: stairs that lead nowhere or are closed, a floor with no way up', () => {
  const say = (p) => VP.advice(p, R.check(p)).map((q) => q.code), a = VP.preset('coastal'); assert.deepEqual(say(a), []);
  a.stairs = []; assert.ok(say(a).includes('no_way_up'));
  const b = VP.preset('coastal'), [f, x, y] = b.stairs[0]; b.slabs.push([1, x - 2, y - 1, x + 2, y + 6, 'f']); const q = VP.advice(b, R.check(b)).find((t) => t.code === 'stairs_closed'); assert.ok(q && q.fix === 'open_above' && q.src === 'stair:0', String(f)); VP.openAbove(b, b.stairs[0]); assert.ok(!say(b).includes('stairs_closed'));
  const c = VP.preset('coastal'); c.stairs.push([1, 0, 10, 0, 0]); const s = VP.advice(c, R.check(c)); assert.ok(s.some((t) => t.code === 'stairs_nowhere' && /first floor lead nowhere/.test(t.text)));
});

// ---- the editor -----------------------------------------------------------------------------------------------------------------
const page = openPage(), { V, S, byId, key, view } = page, G = V.garage, ctrl = { ctrlKey: true }, plan = () => S.doc.villa;
const open = (project) => { V.setMode('2d'); V.load(project); S.magnet = false; S.grid = false; S.gsel.clear(); };
const at = (x, y, more) => Object.assign({ button: 0, buttons: 1, pointerId: 1, clientX: 450 + (x - S.view.cx) * S.view.s, clientY: 300 - (y - S.view.cy) * S.view.s, preventDefault: noop, shiftKey: false, altKey: false }, more || {});
const L = () => byId.plan.listeners, tap = (x, y, more) => { L().pointermove(at(x, y, Object.assign({ buttons: 0 }, more))); L().pointerdown(at(x, y, more)); L().pointerup(at(x, y, more)); };
const drag = (a, b, more) => { L().pointerdown(at(...a, more)); for (let i = 1; i <= 4; i++) L().pointermove(at(a[0] + (b[0] - a[0]) * i / 4, a[1] + (b[1] - a[1]) * i / 4, more)); L().pointerup(at(...b, more)); };
const chip = (name) => { for (const d of walk(byId['villa-parts']).filter((n) => n.tagName === 'DETAILS')) { const b = walk(d).find((n) => n.tagName === 'BUTTON' && n.textContent === name); if (b) return click(b); } assert.fail('no part ' + name); return null; };
const levels = () => walk(byId.floors || byId.levels).filter((n) => n.tagName === 'BUTTON');

test('the start page: the three villas with a picture, what they hold, and the pool that is only to look at', () => {
  byId['btn-villa'].onclick(); const body = byId['dialog-body'], text = textOf(body), cards = having(body, 'pcard');
  assert.equal(cards.length, 3 + D.START.length); for (const n of Object.values(NAMES)) assert.ok(text.includes(n), n); assert.ok(text.includes('Ornamental pool: you cannot swim in it'));
  click(button(cards[0], 'Start from this villa')); assert.equal(G.on(), true); assert.equal(S.doc.property.id, 'villa'); assert.equal(byId['tool-window'].hidden, true); assert.ok(textOf(byId.audit).includes('Nothing wrong for the game')); assert.ok(textOf(byId.weight).includes('/ 250'));
});
test('floor by floor: the buttons, what can be touched on each, what 3D gets', () => {
  open(D.preset('coastal')); assert.equal(G.here(), 0, 'the ground floor first'); assert.deepEqual(again(G.levels().slice(0, 4).map((b) => b.textContent)), FLOORS.slice().reverse());
  for (const [i, k] of [[3, -1], [2, 0], [1, 1], [0, 2]]) { click(G.levels()[i]); assert.equal(G.here(), k); key('a', ctrl); for (const q of S.gsel) assert.equal(VP.storeyOf(plan(), q), k, q); assert.ok(S.gsel.size, FLOORS[k + 1]); }
  V.setMode('air'); G.go(0); const picks = () => { const out = new Set(); view.api.extra(page.sandbox.THREE).group.traverse((n) => { if (n.userData && n.userData.pick) out.add(VP.storeyOf(plan(), n.userData.pick.part)); }); return out; }; assert.ok(picks().has(0) && !picks().has(1)); G.go(1); assert.ok(picks().has(1) && !picks().has(2), 'the floors above cannot be clicked'); V.setMode('2d');
});
test('a wall is drawn with the mouse, moved, stretched, turned over, deleted; every step is undone', () => {
  open(D.start('plot')); G.go(0); const t0 = VP.text(plan()); key('b'); assert.equal(S.tool, 'build'); drag([-4, 10], [4, 10]); assert.equal(plan().walls.length, 1); key('v');
  const w = () => plan().walls[0]; assert.deepEqual(again(w().slice(0, 5)), [0, -4, 10, 4, 10]); G.pick(['wall:0']); drag([1, 10], [1, 12]); near(w()[2], 12, 0.06); near(w()[4], 12, 0.06); G.pick(['wall:0']); drag([4, 12], [6, 12]); near(w()[3], 6, 0.1); near(w()[1], -4, 0.02);
  G.flip('wall:0'); near(w()[1], 6, 0.1); G.pick(['wall:0']); key('Delete'); assert.equal(plan().walls.length, 0); for (let i = 0; i < 5; i++) key('z', ctrl); assert.equal(VP.text(plan()), t0); for (let i = 0; i < 4; i++) key('y', ctrl); assert.equal(plan().walls.length, 1);
});
test('a door goes into the wall that is clicked, slides along it, changes kind, goes', () => {
  open(D.start('plot')); G.go(0); G.drawn('wall', '', [-6, 10], [6, 10]); chip('Door and window'); assert.equal(S.tool, 'v:open:dw'); tap(-5, 10.05); key('v'); const o = () => plan().walls[0][5]; assert.equal(o().length, 1); assert.equal(o()[0][0], 'dw');
  chip('Sliding doors'); tap(5, 10); key('v'); assert.equal(o().length, 2); const s = o()[0][1]; G.pick(['open:0:0']); G.remove(); assert.equal((o() || []).length, 1); key('z', ctrl); assert.equal(o()[0][1], s);
  const n = o().length; chip('Garage door'); tap(20, 20); assert.equal(o().length, n, 'not in the open'); key('v');
});
test('stairs, hole, slab, guard, pillar, room name', () => {
  open(D.preset('coastal')); G.go(1); const n = { s: plan().slabs.length, r: plan().rails.length, p: plan().posts.length, q: plan().rooms.length }; assert.ok(VP.covers(plan(), 1, 2, 12, 'f'));
  chip('Hole'); drag([1, 10], [3, 14.5]); key('v'); assert.ok(!VP.covers(plan(), 1, 2, 12, 'f')); assert.equal(G.found ? G.found().ok : true, false, 'one can fall'); assert.ok(textOf(byId.audit).includes('One can fall')); key('z', ctrl); assert.equal(plan().slabs.length, n.s);
  chip('Glass guard'); drag([-6, 10], [-6, 13]); chip('Pillar'); tap(-2, 11); key('v'); assert.equal(plan().rails.length, n.r + 1); assert.equal(plan().posts.length, n.p + 1);
  chip('Room name'); tap(2, 13); key('v'); assert.equal(plan().rooms.length, n.q + 1); const name = walk(byId.inspector).find((e) => e.tagName === 'INPUT' && e.attrs.type === 'text'); change(name, 'Music|room;'); assert.equal(plan().rooms[n.q][3], 'Music room');
});
test('paint belongs to its wall: chosen there, moved with it, gone with it or when a window takes its place, copied with a floor', () => {
  for (const id of Object.keys(NAMES)) { const p = VP.preset(id), q = again(p); for (const f of p.faces) assert.ok(VP.under(p, f), id + ' ' + f); q.walls.push([0, -3, 2, 3, 2]); VP.repaint(q, p); assert.deepEqual(q.faces, p.faces, id); }
  open(D.start('plot')); G.go(0); G.drawn('wall', '', [-6, 10], [6, 10]); G.pick(['wall:0']); const outside = () => walk(byId.inspector).find((n) => n.tagName === 'SELECT'); outside().listeners.change({ target: { value: 'sand' } });
  assert.equal(plan().faces.length, 1); assert.equal(plan().faces[0][5], 'sand'); assert.ok(G.check().parts.some((q) => q.kind === 'cladding')); drag([1, 10], [1, 12]); near(plan().faces[0][2], 12, 0.06); near(plan().faces[0][4], 12, 0.06);
  G.put('open', 'ww', 0, 12, {}); assert.equal(plan().faces.length, 0, 'a window takes its place'); key('z', ctrl); assert.equal(plan().faces.length, 1); const t = D.pack(S.doc).villa; assert.equal(VP.decode(t).faces.length, 1); G.pick(['wall:0']); key('Delete'); assert.equal(plan().faces.length, 0);
  open(D.preset('mansion')); const n = plan().faces.filter((f) => f[0] === 1).length; assert.ok(n); const p = VP.preset('mansion'); VP.removeFloor(p); VP.removeFloor(p); assert.ok(p.faces.every((f) => f[0] === 0));
});
test('stairs move a little when the floor left at their top would be too narrow for a panel', () => {
  open(D.start('plot')); G.go(0); G.drawn('slab', '', [-9, 8], [1, 16]); G.go(1); G.drawn('slab', '', [-9, 8], [1, 16]); G.go(0); G.put('stair', '', -7.3, 8.9, {}); const s = plan().stairs[0];
  assert.ok(Math.abs(s[2] - 8.9) <= 1 && s[2] !== 8.9); assert.ok(VP.covers(plan(), 1, ...VP.landing(s), 'f')); assert.ok(!VP.advice(plan(), R.check(plan())).some((q) => q.code === 'stairs_nowhere'));
});
test('a house of two floors is made from an empty plot, with its garage, and passes the check of the game', () => {
  open(D.start('plot')); house(G); G.go(0); G.put('garage', '', 5, 8, {}); assert.deepEqual(again(G.check().list), []); assert.deepEqual(VP.advice(plan(), G.check()), []); assert.equal(VP.top(plan()), 1); assert.equal(plan().garage.bays.length, 1);
  assert.ok(plan().rails.length >= 2, 'the stairs come with their guards'); assert.ok(plan().walls.filter((w) => w[0] === 1).every((w) => !(w[5] || []).some((o) => o[0] === 'dw' || o[0] === 'bay')), 'no door upstairs opens on nothing');
});
test('the garden: trees, a hedge, furniture, a pool; moved, turned, copied, deleted', () => {
  open(D.start('plot')); G.go(-1); chip('Big tree'); tap(-6, 24); chip('Bench'); tap(3, 24); key('v'); assert.deepEqual(again(plan().items.map((i) => i[0])), ['tree', 'bench']); G.pick(['item:1']); key('r'); assert.notEqual(plan().items[1][3] || 0, 0);
  const [x, y] = plan().items[1].slice(1); drag([x, y], [x + 2, y + 1]); near(plan().items[1][1], x + 2, 0.1); near(plan().items[1][2], y + 1, 0.1); key('d', ctrl); assert.equal(plan().items.length, 3); key('Delete'); assert.equal(plan().items.length, 2);
  chip('Hedge'); drag([-10, 2], [-4, 2]); assert.equal(plan().fences[0][0], 'hedge'); chip('Ornamental pool'); assert.ok(textOf(byId.inspector).includes('you cannot swim in it')); drag([-4, 18], [2, 23]); key('v'); assert.ok(plan().pool); G.pick(['pool']); assert.ok(textOf(byId.inspector).includes('you cannot swim in it')); key('Delete'); assert.ok(!plan().pool);
});
test('too many objects is said with the limit of the game, and nothing is sent', async () => {
  open(D.preset('mansion')); G.go(-1); for (let y = 30; R.check(plan()).count <= R.MOST && y < 37; y += 0.5) G.drawn('fence', 'picket', [-10, y], [10, y]); const c = R.check(plan()); assert.ok(c.count > R.MOST && c.list.some((q) => q.code === 'many')); assert.ok(textOf(byId.audit).includes('250')); assert.ok(having(byId.weight, 'bad').length);
  let asked = 0; page.sandbox.fetch = async () => { asked++; return { ok: true, status: 200, json: async () => ({ ok: true }) }; }; await G.send(); assert.equal(asked, 0); assert.ok(String(byId.toast.textContent).includes('Not ready for the game'));
});
test('a place no one can reach is said, and a click goes there', () => {
  open(D.preset('suburban')); G.go(0); G.change((p) => { p.walls[0].length = 5; for (const w of p.walls) if (w[0] === 0 && w[5]) w.length = 5; }, true); assert.ok(R.check(plan()).list.some((q) => q.code === 'unreachable')); const line = walk(byId.audit).find((n) => n.tagName === 'A'); assert.ok(line); click(line);
});
test('the lines of "Check" are reached and used with the keyboard; a floor without a way up is refused as in the game, said once, and shown', () => {
  open(D.preset('coastal')); G.go(0); G.change((p) => { p.stairs = []; p.rooms = []; }, true); const said = R.check(plan()).list.find((q) => q.code === 'no_way'); assert.equal(said.text, 'Nobody can walk to a floor: level 1.'); assert.ok(said.src.startsWith('slab:'));
  const lines = () => walk(byId.audit).filter((n) => n.tagName === 'A'), line = lines().find((n) => n.textContent === said.text); assert.ok(line); assert.ok(!textOf(byId.audit).includes('it needs stairs'));
  for (const n of lines()) { assert.equal(n.attrs.tabindex, '0'); assert.equal(n.attrs.role, 'button'); }
  let held = 0; const press = (k) => line.listeners.keydown({ key: k, preventDefault: () => { held++; }, stopPropagation: noop }); press('x'); assert.equal(held, 0); assert.ok(!S.gsel.has(said.src)); press('Enter'); assert.equal(held, 1); assert.ok(S.gsel.has(said.src)); assert.equal(G.here(), 1);
  G.clear(); press(' '); assert.ok(S.gsel.has(said.src));
});
test('a roof with a sofa on it costs a floor, a bare one a roof', () => {
  const p = VP.preset('coastal'), bare = R.value(p), i = p.slabs.findIndex((s) => s[5] === 'r'), s = p.slabs[i]; p.items.push(['sofa', 0, 12, 0, s[0]]); const used = R.value(p); assert.ok(used > bare + 100000); s[5] = 'f'; assert.equal(R.value(p), used);
});
test('a floor more, a floor less', () => {
  open(D.preset('suburban')); const n = VP.top(plan()); G.addFloor(); assert.equal(VP.top(plan()), n + 1); assert.deepEqual(again(G.levels().slice(0, 5).map((b) => b.textContent)), ['Roof', 'Second floor', 'First floor', 'Ground floor', 'Garden']); key('z', ctrl); assert.equal(VP.top(plan()), n); assert.equal(G.levels()[0].textContent, 'Roof');
  for (const id of Object.keys(NAMES)) { const p = VP.preset(id); const n = VP.top(p); assert.equal(VP.removeFloor(p), true); assert.equal(VP.top(p), n - 1); assert.equal(p.stairs.length, n - 1); assert.deepEqual(VP.advice(p, R.check(p)), []); assert.ok(!R.check(p).list.some((q) => q.code === 'fall'), id); }
});
test('any floor is copied over itself, with or without its furniture, and taken out; the rest goes up and down with it', () => {
  open(D.preset('suburban')); const t0 = VP.text(plan()), on = (k) => plan().items.filter((i) => i[4] === k).length, upstairs = on(1);
  G.copyFloor(0, false); assert.equal(VP.top(plan()), 2); assert.equal(on(1), 0); assert.equal(on(2), upstairs); assert.ok(plan().stairs.some((s) => s[0] === 0)); assert.ok(plan().walls.filter((w) => w[0] === 1).every((w) => !(w[5] || []).some((q) => q[0] === 'gate')), 'no garage door upstairs'); key('z', ctrl); assert.equal(VP.text(plan()), t0);
  G.copyFloor(1, true); assert.equal(on(2), upstairs); assert.equal(on(1), upstairs); G.go(1); G.removeFloor(1); click(walk(byId['dialog-buttons']).find((n) => n.tagName === 'BUTTON' && n.textContent === 'Remove')); assert.equal(VP.top(plan()), 1); assert.equal(on(1), upstairs);
  for (const id of Object.keys(NAMES)) { const p = VP.preset(id), n = VP.top(p); if (n < 2) continue; const roof = p.slabs.filter((s) => s[5] === 'r').length; assert.equal(VP.removeFloor(p, 1), true); assert.equal(VP.top(p), n - 1); assert.equal(p.slabs.filter((s) => s[5] === 'r').length, roof); assert.deepEqual(VP.advice(p, R.check(p)), [], id); }
  assert.equal(VP.removeFloor(VP.preset('coastal'), 0), false, 'the ground floor stays');
});
test('a balcony has a guard on every open side and none against the house; a terrace on the ground has none', () => {
  open(D.start('plot')); house(G); const rails = () => plan().rails.filter((r) => r[0] === 1).length, before = rails(), posts = plan().posts.length; G.go(1); chip('Balcony or terrace'); drag([1.1, 9], [4.1, 14]); const more = plan().rails.slice(-3);
  assert.equal(rails(), before + 3); assert.ok(more.every((r) => r[1] > 0.9 && r[3] > 0.9)); assert.ok(!more.some((r) => Math.abs(r[1] - 1.1) < 0.2 && Math.abs(r[3] - 1.1) < 0.2), 'nothing between it and the house'); assert.ok(plan().posts.length >= posts + 1); assert.ok(!G.check().list.some((q) => q.code === 'fall'));
  G.go(0); const n = plan().rails.length; G.drawn('terrace', '', [-9, 16.2], [-1, 21]); assert.equal(plan().rails.length, n); key('z', ctrl);
});
test('a gate is cut into the fence that is clicked; alone elsewhere; a fence too short says so', () => {
  open(D.start('plot')); G.drawn('fence', 'picket', [-12, 0.2], [12, 0.2]); chip('Gate for cars'); tap(5, 0.2); const f = () => plan().fences; assert.equal(f().length, 3); const g = f()[2]; assert.equal(g[0], 'car_gate'); near(g[3] - g[1], 5.5, 0.02); near(g[1] + 2.75, 5, 0.1);
  near(f()[0][3], g[1], 0.02); near(f()[1][1], g[3], 0.02); assert.equal(R.parts(plan()).filter((q) => q.kind === 'gate').length, 1); G.pick(['fence:2']); assert.ok(textOf(byId.inspector).includes('never closes on a car'));
  G.put('fgate', 'foot_gate', 0, 20, {}); assert.equal(f().length, 4); G.drawn('fence', 'wood', [0, 30], [1, 30]); const n = f().length; G.put('fgate', 'car_gate', 0.5, 30, {}); assert.equal(f().length, n); assert.ok(String(byId.toast.textContent).includes('too short for the gate')); G.setAbove('clear'); key('v');
  const c = G.check(); assert.ok(c.list.every((q) => !/gate/.test(q.text)), 'one walks through a gate');
});
test('garages for one, two and three cars pass the check, alone in the garden and against the house', () => {
  for (const n of [1, 2, 3]) { open(D.start('plot')); G.go(0); G.put('garage', String(n), 0, 14, {}); assert.equal(plan().garage.bays.length, n); assert.deepEqual(again(G.check().list), [], n + ' alone'); }
  open(D.start('plot')); house(G); G.go(0); G.put('garage', '2', 1 + 7.796 / 2, 8, {}); assert.equal(plan().walls.filter((w) => w[0] === 0).length, 4 + 3, 'the wall they share is not built twice'); assert.deepEqual(again(G.check().list), []);
});
test('all outside walls are painted at once; a wall is filled with windows between its doors', () => {
  open(D.preset('mansion')); const n = VP.paintAll(VP.clone(plan()), 'sand'); assert.ok(n >= 6, String(n)); open(D.start('plot')); G.go(0); G.drawn('wall', '', [-13, 10], [13, 10]); G.put('open', 'bay', 0, 10, {});
  let many = 0; G.change((p) => { many = VP.windows(p, 0, 'ww'); return true; }, true); assert.equal(many, 2); assert.equal(plan().walls[0][5].filter((q) => q[0] === 'bay').length, 1); const q = R.openings(plan().walls[0]); for (let i = 1; i < q.length; i++) assert.ok(q[i].a >= q[i - 1].b - 0.011); assert.ok(!R.check(plan()).list.some((c) => c.code === 'wall_gap'));
});
test('joining: parts that go on in a line are one, the house is the same, the ready-made ones have next to nothing to join', () => {
  open(D.start('plot')); G.go(0); for (const y of [0, 4.2]) for (const x of [0, 4.2]) G.drawn('slab', '', [x - 8.4, 10 + y], [x - 4.2, 14.2 + y]); G.drawn('wall', '', [-8, 10], [-6, 10]); G.drawn('wall', '', [-6, 10], [0, 10]); G.drawn('fence', 'wood', [-10, 2], [-7, 2]); G.drawn('fence', 'wood', [-7, 2], [-5, 2]);
  const n = R.parts(plan()).length, wrong = R.check(plan()).list.length; G.tidy(); assert.ok(R.parts(plan()).length < n); assert.equal(plan().slabs.length, 1); assert.equal(plan().walls.length, 1); assert.equal(plan().fences.length, 1); assert.ok(R.check(plan()).list.length <= wrong); key('z', ctrl); assert.equal(plan().slabs.length, 4);
  for (const id of Object.keys(NAMES)) assert.ok(VP.tidy(VP.preset(id)) <= 2, id);
});
test('saved, exported and opened again, the villa is the same; the text of the plan can be pasted', () => {
  open(D.preset('coastal')); G.go(-1); G.put('item', 'bench', 3, 30, {}); const t = VP.text(D.plan(S.doc)), p = V.pack ? V.pack() : D.pack(S.doc); assert.equal(p.villa, t); open(D.start('plot')); V.load(again(p)); assert.equal(VP.text(D.plan(S.doc)), t); assert.equal(G.check().ok, true);
  open(D.start('plot')); G.readText(t); assert.equal(VP.text(D.plan(S.doc)), t); G.readText(t.slice(0, -2)); assert.equal(VP.text(D.plan(S.doc)), t, 'a cut text changes nothing');
});
test('a home and a garage are untouched by all this', () => {
  open(P.Plans.make('loft', '', true)); assert.equal(G.on(), false); assert.equal(byId['villa-parts'].hidden, true); assert.equal(byId['tool-window'].hidden, false); assert.ok(!('villa' in D.pack && 'villa' in E.pack(S.doc)));
  open(js('garage-doc.js').preset('double2')); assert.equal(G.on(), true); assert.equal(byId['villa-parts'].hidden, true); assert.ok(S.doc.parking);
});
test('in 3D: every part can be clicked, the floors over the one that is edited are clear or gone, the walk climbs', () => {
  const box = { console: { warn: noop, error: console.error }, performance: { now: () => 0 } }; box.self = box.window = box.globalThis = box; const vm = require('node:vm'); vm.createContext(box);
  vm.runInContext(require('node:fs').readFileSync(path.join(STUDIO, 'lib', 'three.min.js'), 'utf8'), box); const View = js('villa-view.js');
  for (const id of Object.keys(NAMES)) for (const above of ['clear', 'hide', 'show']) {
    const p = VP.preset(id), v = View.build(box.THREE, p, { k: 0, above, chosen: new Set() }), parts = v.hits.map((h) => h.userData.pick.part); let meshes = 0;
    v.group.traverse((n) => { if (n.isMesh) meshes++; for (const c of ['x', 'y', 'z']) assert.ok(Number.isFinite(n.position[c]), id); }); assert.ok(meshes > 50, id + ' ' + meshes);
    assert.equal(parts.some((q) => VP.storeyOf(p, q) > 0), above === 'show', id + ' ' + above); assert.ok(parts.includes('stair:0'));
  }
});

test('in 3D the handles move and turn what is chosen: its shapes follow, the plan is changed once it is let go, one step of undo', () => {
  const box = { console: { warn: noop, error: console.error }, performance: { now: () => 0 } }; box.self = box.window = box.globalThis = box; const vm = require('node:vm'); vm.createContext(box);
  vm.runInContext(require('node:fs').readFileSync(path.join(STUDIO, 'lib', 'three.min.js'), 'utf8'), box);
  const A = view.api, down = (x, y) => ({ o: [x, y, 40], d: [0, 0, -1] }), of = (kind, k) => VP.keys(plan()).find((q) => VP.kindOf(q) === kind && VP.storeyOf(plan(), q) === k);
  // where the shape stands now, against where it would be drawn from the plan
  const same = (made, key) => { const at = (h) => { h.node.updateMatrixWorld(true); const b = new box.THREE.Box3().setFromObject(h.node); return [b.min.x, b.min.z, b.max.x, b.max.z]; }, fresh = A.extra(box.THREE).made; at(fresh.get(key)).forEach((v, i) => near(at(made.get(key))[i], v, 0.03, key)); };
  for (const [id, kind, k] of [['coastal', 'item', 1], ['coastal', 'wall', 1], ['coastal', 'slab', 1], ['coastal', 'stair', 0], ['mansion', 'item', -1], ['coastal', 'fence', -1]]) {
    open(D.preset(id)); G.go(k); V.setMode('air'); const key = of(kind, k); G.pick([key]);
    const before = VP.text(plan()), b0 = VP.box(plan(), key); let made = A.extra(box.THREE).made; const g = A.gizmo();
    near(g.origin[0], b0.x); assert.equal(g.flat, true); assert.equal(A.grab('z', down(b0.x, b0.y)), false, 'the height is the one of the floor');
    assert.equal(A.grab('xy', down(b0.x, b0.y)), true, key); assert.match(A.pull(down(b0.x + 0.5, b0.y + 0.25), { altKey: true }), /0[.,]56 m away/);
    near(VP.box(plan(), key).x, b0.x + 0.5); same(made, key); A.release(true); assert.equal(VP.text(plan()), before, 'taken back');
    made = A.extra(box.THREE).made; A.grab('x', down(b0.x, b0.y)); A.pull(down(b0.x + 1, b0.y + 3), {}); A.release(false); near(VP.box(plan(), key).x, b0.x + 1); near(VP.box(plan(), key).y, b0.y); assert.notEqual(VP.text(plan()), before);
    V.undo(); assert.equal(VP.text(plan()), before, 'one step of undo'); G.pick([key]);
    made = A.extra(box.THREE).made; A.grab('ring', down(b0.x + 2, b0.y)); assert.equal(A.pull(down(b0.x, b0.y + 2), {}), '+90°'); same(made, key); A.release(false); assert.notEqual(VP.text(plan()), before); V.undo(); assert.equal(VP.text(plan()), before); V.setMode('2d');
  }
  // the garage goes with its places ; an opening slides along its wall
  open(D.preset('coastal')); G.go(0); V.setMode('air'); G.pick(['garage']); const gx = plan().garage.x; A.extra(box.THREE); const at = A.gizmo().origin; A.grab('x', down(at[0], at[1])); A.pull(down(at[0] + 0.5, at[1]), {}); A.release(false); near(plan().garage.x, gx + 0.5);
  const hole = VP.keys(plan()).find((q) => VP.kindOf(q) === 'open'), w = () => plan().walls[hole.split(':')[1]].slice(0, 5).join(); G.pick([hole]); const was = w(), o = A.gizmo().origin; A.extra(box.THREE); A.grab('xy', down(o[0], o[1])); A.pull(down(o[0] + 0.3, o[1] + 0.3), { altKey: true }); A.release(false); assert.equal(w(), was); V.setMode('2d');
});

test('the walk goes up the stairs of every villa, step by step, and stops at a wall', () => {
  for (const id of Object.keys(NAMES)) {
    open(D.preset(id)); G.go(0); V.setMode('walk'); const p = plan(), go = view.api.climb(); assert.equal(typeof go, 'function', id);
    for (const s of p.stairs) { const [fx, fy] = VP.fwd(s[3]), z0 = R.level(p, s[0]); let z = z0; for (let t = 0; t <= VP.RUN + 0.3 + 1e-9; t += 0.05) { const n = go(s[1] + fx * t, s[2] + fy * t, z); assert.notEqual(n, null, id + ' stopped at ' + t.toFixed(2)); z = n; } near(z, R.level(p, s[0] + 1), 0.05, id); }
    const w = p.walls.find((q) => q[0] === 0 && !(q[5] || []).length), m = w && [(w[1] + w[3]) / 2, (w[2] + w[4]) / 2]; if (m) assert.equal(go(m[0], m[1], R.level(p, 0)), null, id); V.setMode('2d');
  }
  open(P.Plans.make('loft', '', true)); V.setMode('walk'); assert.equal(view.api.climb(), null, 'a home walks as before'); V.setMode('2d');
});

// ---- to the game -----------------------------------------------------------------------------------------------------------------
test('sent by the local link: a game without villas is said so; then only to a villa of the player, never while the game runs', async () => {
  const posts = []; let state = { ok: true, mode: null, villas: {}, plans: {}, waiting: {}, status: {}, running: false };
  page.sandbox.fetch = async (url, o) => { const body = o && o.method === 'POST' ? JSON.parse(o.body) : null; if (body) posts.push([url, body]); return { ok: true, status: 200, json: async () => (url === '/api/game' ? { ok: true, link: 2 } : body ? { ok: true, changed: true } : state) }; };
  open(D.preset('coastal')); await G.send(); assert.ok(textOf(byId['dialog-body']).includes('Villas cannot be sent to the game yet')); assert.equal(posts.length, 0);
  state = Object.assign({}, state, { mode: 'real', villas: { 'villa.1': { owned: true, levels: 2, w: 26, d: 36, name: 'Seaside' }, 'villa.2': { owned: false, levels: 3, w: 28, d: 38, name: 'Hills' } } });
  byId['dialog-body'].children = []; await G.send(); const list = byId['dialog-body']; assert.equal(walk(list).filter((n) => n.tagName === 'BUTTON' && n.textContent === 'Send here').length, 1); assert.ok(textOf(list).includes('you cannot swim in it')); click(button(list, 'Send here')); for (let i = 0; i < 8; i++) await null;
  assert.deepEqual(posts, [['/api/villa', { target: 'villa.1', plan: VP.text(D.plan(S.doc)) }]]); assert.equal(R.check(R.decode(posts[0][1].plan)).ok, true);
  state = Object.assign({}, state, { running: true }); byId['dialog-body'].children = []; await G.send(); assert.equal(button(byId['dialog-body'], 'Send here'), undefined); assert.equal(posts.length, 1);
});
test('a plan that waits and was not sent by this page is only replaced after a question; the page\'s own without one', async () => {
  const posts = []; let waits = VP.text(Object.assign(VP.preset('suburban'), { name: 'From the other page', w: 21 })), state = () => ({ ok: true, mode: 'real', villas: { 'villa.1': { owned: true, levels: 2, w: 26, d: 36, name: 'Seaside' } }, plans: {}, waiting: waits ? { 'villa.1': waits } : {}, status: {}, running: false });
  // what studio/serve.py answers (villa_check there)
  page.sandbox.fetch = async (url, o) => { const b = o && o.method === 'POST' ? JSON.parse(o.body) : null, held = b && b.plan && waits && waits !== b.plan && waits !== b.over; if (b) { posts.push(b); if (!held) waits = b.plan; }
    return { ok: !held, status: held ? 409 : 200, json: async () => (url === '/api/game' ? { ok: true, link: 2 } : !b ? state() : held ? { ok: false, code: 'waits', waiting: waits } : { ok: true, changed: true }) }; };
  const go = async () => { byId['dialog-body'].children = []; await G.send(); click(button(byId['dialog-body'], 'Send here')); for (let i = 0; i < 30; i++) await null; }, there = waits;
  open(D.preset('coastal')); await go(); assert.equal(waits, there); assert.ok(textOf(byId['dialog-body']).includes('Another plan is waiting. Replace it?')); assert.ok(textOf(byId['dialog-body']).includes('From the other page'));
  click(button(byId['dialog-buttons'], 'Cancel')); assert.equal(waits, there); await go(); click(button(byId['dialog-buttons'], 'Replace it')); for (let i = 0; i < 30; i++) await null; assert.equal(waits, VP.text(D.plan(S.doc)));
  open(D.preset('suburban')); await go(); assert.equal(waits, VP.text(D.plan(S.doc))); assert.ok(!textOf(byId['dialog-body']).includes('Another plan'));
});
test('what the game said is told whole; a plot that is too small is said before anything is sent; the plans it keeps can be opened', async () => {
  assert.equal(G.said('refused|plan|Nobody can walk to this place: study. (and 2 more)|x').includes('Nobody can walk to this place: study'), true); assert.equal(G.said('refused|no room for one more plan: delete one in the game|-'), 'The last plan was refused: no room for one more plan: delete one in the game.');
  assert.ok(G.said('waiting|the works cost $1,250,000: order them in the game').includes('$1,250,000')); assert.ok(G.said('applied|26x36').includes('built'));
  const other = VP.text(Object.assign(VP.preset('suburban'), { name: 'Second idea', w: 21 }));
  const state = { ok: true, mode: 'real', villas: { 'villa.1': { owned: true, levels: 2, w: 26, d: 36, name: 'Seaside' }, 'villa.2': { owned: true, levels: 2, w: 22, d: 30, name: 'Small' } }, plans: { 'villa.1': VP.text(VP.preset('coastal')) }, designs: { 'villa.1': [other] }, worth: { 'villa.1': 3825000 }, waiting: {}, status: {}, running: false };
  page.sandbox.fetch = async (url) => ({ ok: true, status: 200, json: async () => (url === '/api/game' ? { ok: true, link: 2 } : state) });
  open(D.preset('coastal')); byId['dialog-body'].children = []; await G.send(); const text = textOf(byId['dialog-body']); assert.equal(walk(byId['dialog-body']).filter((n) => n.textContent === 'Send here' && n.tagName === 'BUTTON').length, 1); assert.ok(text.includes('too large for this one')); assert.ok(text.includes('about $80,000'), text);
  byId['dialog-body'].children = []; await G.send('open'); click(button(byId['dialog-body'], 'Open "Second idea"')); assert.equal(S.doc.property.name, 'Second idea');
});
test('the villas that tests/villa_text.py gives to the game are what they say', () => {
  const all = EDITS.map(make); assert.ok(all.length >= 6); for (const q of all) { assert.deepEqual(P.check(q.project), { ok: true }, q.name); assert.equal(R.encode(R.decode(q.text)), q.text, q.name); } for (const n of ['drawn from an empty plot', 'with a garage', 'a pool, trees and a fence']) assert.equal(all.find((q) => q.name === n).ok, true, n);
});

(async () => {
  for (const [name, fn] of jobs) { try { await fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; } }
  console.log('villa: ' + passed + ' tests passed');
})();
