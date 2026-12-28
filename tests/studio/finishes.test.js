// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// Finishes, entrance and names of the rooms: the file format, the list, the editor.
//   node tests/studio/finishes.test.js
'use strict';
const assert = require('node:assert/strict');
const path = require('node:path');
const { openPage, textOf, click, button, change, having, walk, scripts, noop, STUDIO } = require('./page.js');
const js = (f) => require(path.join(STUDIO, 'js', f));
const P = js('vcl-project.js'), Share = js('vcl-share.js'), F = js('finishes.js');

let passed = 0;
function test(name, fn) {
  try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; }
}
const DATA = {
  walls: [{ id: 'warm_white', name: 'Warm white', color: '#f2e9dc', level: 'game', styles: 'b' }, { id: 'sage', name: 'Sage', color: '#a9b8a0', level: 'offline' }],
  floors: [{ id: 'oak', name: 'Oak', color: '#b98b58', level: 'offline' }], ceilings: [{ id: 'white', name: 'White', color: '#ffffff', level: 'game' }],
  lights: [{ id: 'warm', name: 'Warm', color: '#ffd9a0', level: 'offline' }],
  partitions: [{ letter: 'a', name: 'Plain plaster', color: '#dddddd', level: 'game' }, { letter: 'b', name: 'Panelled', color: '#c0ffee', level: 'offline' }],
};
const text = (v) => JSON.stringify(v), again = (p) => P.pack(P.expand(JSON.parse(text(p))));
const with_ = (extra) => Object.assign(P.Plans.make('two_bed', '', true), { finish: undefined }, extra);

test('a project without the new fields comes back byte for byte, and says nothing about them', () => {
  for (const { id } of P.Plans.list()) {
    const made = again(P.Plans.make(id, '', true)), p = again(Object.assign({}, made, { finish: undefined }));
    assert.equal(text(again(made)), text(made)); assert.equal(text(again(p)), text(p));
    for (const k of ['finish', 'entry', 'rooms']) assert.ok(!(k in p));
  }
  const old = { format: 'vcl-project', version: 1, property: { id: 'x', name: 'X' }, frame: { x: 1, y: 2, z: 3, heading: 0.5 }, zones: [{ kind: 'interior', x: 0, y: 3, hx: 4, hy: 3, angle: 0, zmin: 0, zmax: 2.8 }],
    floors: [{ name: 'Level 1', z: 0, height: 2.8 }], models: ['a'], items: [[1, 0, 1, 0, 90, 0]], meta: { note: 'n', app: 'VCL Studio' } };
  assert.equal(text(again(old)), text(old));
  assert.equal(text(again(with_({ finish: {} }))), text(again(with_({}))), 'an empty choice is no choice');
});

test('the fields are kept by check, expand, pack, a share file and a home at a door; unknown keys are dropped', () => {
  const p = again(with_({ finish: { floor: 'oak', walls: 'sage', run: 'x' }, entry: [1.004, 2], rooms: [[-2, 6, 0, ' Bedroom ']] }));
  assert.deepEqual(p.finish, { walls: 'sage', floor: 'oak' }); assert.deepEqual(p.entry, [1, 2]); assert.deepEqual(p.rooms, [[-2, 6, 0, 'Bedroom']]);
  assert.equal(text(again(p)), text(p));
  const raw = Object.assign(JSON.parse(text(p)), {}); raw.finish.run = 'x';
  const back = Share.parse(text(Share.wrap(raw, {}).share)); assert.ok(back.ok);
  assert.deepEqual([back.share.project.finish, back.share.project.entry, back.share.project.rooms], [p.finish, p.entry, p.rooms]);
  const r = P.toRemote(p, 'remote.x', 'X'); assert.ok(r.ok);
  assert.deepEqual(r.project.finish, p.finish); assert.equal(r.project.entry, undefined, 'the door of the game is the entrance'); assert.deepEqual(r.project.rooms, [[-2, 6, -1, 'Bedroom']]);
  const m = P.refit(p, P.blank(p.property.id, 'N', 7, 7)); assert.deepEqual(m.finish, p.finish); assert.equal(m.entry, undefined);
});

test('malformed values are refused, also inside a share file', () => {
  for (const finish of [null, 'oak', ['oak'], { floor: 'Oak' }, { floor: '' }, { walls: 'a'.repeat(25) }, { light: 3 }, { ceiling: null }, { walls: '../x' }]) assert.equal(P.check(with_({ finish })).code, 'bad_finish', text(finish));
  assert.ok(P.MESSAGES.bad_finish); assert.equal(P.check(with_({ finish: { floor: 'a'.repeat(24) } })).ok, true);
  for (const entry of [null, [1], [1, 'x'], [1, 2, 3], { x: 1 }, [1, 1e6], [NaN, 0]]) assert.equal(P.check(with_({ entry })).code, 'damaged', text(entry));
  for (const rooms of [null, 'x', [[1, 2, 0]], [[1, 2, 0, '  ']], [['a', 2, 0, 'B']], Array(61).fill([0, 1, 0, 'A'])]) assert.equal(P.check(with_({ rooms })).code, 'damaged', text(rooms));
  assert.equal(P.check(with_({ rooms: {} })).ok, true, 'an empty table written by the game');
  assert.equal(Share.parse(text({ format: 'vcl', version: 1, project: with_({ finish: { floor: '<b>' } }) })).detail, 'bad_finish');
});

test('a change of finish alone is a difference', () => {
  const a = again(with_({})), b = again(with_({ finish: { floor: 'oak' } }));
  assert.equal(P.diff(a, a).same, true); assert.equal(P.diff(a, b).same, false); assert.equal(P.diff(a, b).finish, true); assert.equal(P.diff(b, again(b)).same, true);
});

test('the circulation starts from the entrance of the project; a name stays with its room', () => {
  const doc = P.expand(with_({ entry: [-3, 6], rooms: [[-4.5, 7.5, 0, 'Bedroom']] })), f = doc.floors[0];
  assert.deepEqual(P.walk(doc, f, () => null).entry, [-3, 6]); assert.deepEqual(P.walk(doc, f, () => null, { entry: [0, 1] }).entry, [0, 1]);
  assert.deepEqual(P.walk(P.expand(with_({})), f, () => null).entry, [0, 0]);
  const rooms = P.rooms(doc, f); assert.equal(rooms.length, 5); assert.deepEqual(rooms.filter((r) => r.name).map((r) => r.name), ['Bedroom']); assert.ok(rooms.find((r) => r.name).x < 0);
});

test('the list: well formed rows only; without a list everything keeps its default look', () => {
  const none = F.read(undefined); assert.equal(none.any, false); assert.deepEqual(F.look(none, { floor: 'oak' }), { walls: null, floor: null, ceiling: null, light: null, trim: null });
  assert.equal(F.chosen(none, { floor: 'oak' }, 'floor').known, false);
  const l = F.read(Object.assign({}, DATA, { floors: DATA.floors.concat({ id: 'Bad', name: 'x', color: '#000000' }, { id: 'red', color: 'red' }, null, { id: 'oak', color: '#000000' }) }));
  assert.deepEqual(l.floor.map((r) => r.id), ['oak']); assert.deepEqual(F.look(l, { floor: 'oak', light: 'warm' }), { walls: null, floor: '#b98b58', ceiling: null, light: '#ffd9a0', trim: null });
  assert.deepEqual(F.describe(l, { walls: 'warm_white', floor: 'oak' }), ['Walls: Warm white', 'Floor: Oak (not seen in the game yet)']);
  for (const junk of ['x', 3, [], { walls: 'x', partitions: 3 }]) assert.equal(F.read(junk).any, false);
});

// ---- the list of the game (js/finishes-data.js) ------------------------------------------------------------
const fs = require('node:fs'), vm = require('node:vm');
const REAL = (() => { const box = {}; box.window = box; vm.runInNewContext(fs.readFileSync(path.join(STUDIO, 'js', 'finishes-data.js'), 'utf8'), box); return JSON.parse(text(box.VCL_FINISHES)); })();
test('the list written for the Studio has the ids, names and colours of core/vcl_finishes.luau, in the same order', () => {
  const lua = fs.readFileSync(path.join(path.dirname(STUDIO), 'core', 'vcl_finishes.luau'), 'utf8');
  const rows = (table, key) => {
    const from = lua.indexOf('\nF.' + table + ' = {'), body = lua.slice(from, lua.indexOf('\n}', from));
    assert.ok(from > 0, table);
    return body.split(new RegExp('\\{ (?=' + key + ' = )')).slice(1).map((r) => [key, 'name', 'color'].map((k) => (new RegExp('\\b' + k + ' = "([^"]*)"').exec(r) || [])[1]));
  };
  for (const [table, list, key] of [['WALLS', 'walls', 'id'], ['FLOORS', 'floors', 'id'], ['CEILINGS', 'ceilings', 'id'], ['LIGHTS', 'lights', 'id'], ['TRIMS', 'trims', 'id'], ['PARTITIONS', 'partitions', 'letter']]) {
    const game = rows(table, key).filter((r) => r[0] !== 'none');      // no trim: nothing written in a project
    assert.ok(game.length >= 2 && game.every((r) => r.every(Boolean)), table);
    assert.deepEqual(REAL[list].map((r) => [r[key], r.name, r.color]), game, table + ': run tools/build_finishes_data.py');
  }
});

test('only what was looked at in the game is said to be seen, and every row is read', () => {
  const seen = (list, key) => REAL[list].filter((r) => r.level === 'game').map((r) => r[key || 'id']).sort();
  // 26 Dec 2026, the furnished plans in the game: sage and dark concrete (studio, loft), pale blue (two bedrooms), glass (penthouse)
  assert.deepEqual(seen('walls'), ['blue', 'sage', 'sand', 'terracotta', 'white', 'white_granite', 'white_oak', 'white_stone']); assert.deepEqual(seen('floors'), ['concrete', 'granite', 'marble', 'oak', 'travertine']);
  assert.deepEqual(seen('ceilings'), ['dark', 'white']); assert.deepEqual(seen('lights'), ['cozy', 'evening', 'luxury', 'miami', 'minimal', 'modern', 'neutral', 'off', 'warm']); assert.deepEqual(seen('partitions', 'letter'), ['h', 'i', 'j', 'k', 'l', 'm']);
  assert.deepEqual(seen('trims'), ['wood', 'wood_cornice']);
  for (const list of ['walls', 'floors', 'ceilings', 'lights', 'trims', 'partitions']) for (const r of REAL[list]) assert.ok(r.level === 'game' || r.level === 'offline');
  const l = F.read(REAL);
  for (const k of F.KINDS) assert.equal(l[k.key].length, REAL[k.list].length);
  assert.equal(Object.keys(l.partitions).join(''), P.WALL.STYLES.replace(P.WALL.BARE, ''));
  assert.equal(l.walls.find((r) => r.id === 'white_stone').styles, 'hi'); assert.equal(l.walls.find((r) => r.id === 'sage').styles, '', 'no partition has this paint');
});

test('the styles of partitions to choose from: the finished ones first, the site panels last', () => {
  const g = F.partitionGroups(F.read(REAL));
  assert.deepEqual(g.map((x) => [x.name, x.styles.map((s) => s.letter).join('')]), [['Finished', 'hijklm'], ['Building-site panels', 'abcdefg']]);
  assert.equal(g[0].styles[0].name, 'White paint'); assert.equal(g[0].styles[4].name, 'Glass');
  assert.deepEqual(F.partitionGroups(F.read(null)).map((x) => x.styles.length), [6, 7], 'without the list too');
});

// ---- in the editor -----------------------------------------------------------------------------------------
const page = openPage({ before: (box) => { box.VCL_FINISHES = DATA; } }), { V, S, byId, view, key, read } = page;
const same = (a, b, what) => assert.equal(text(a), text(b), what);          // the page's objects belong to another realm
const swatch = (title) => having(byId.finishes, 'swatch').find((n) => String(n.attrs.title).startsWith(title));

test('the panel: a choice colours the plan and the 3D view, is undone in one step, and is labelled when unseen', () => {
  V.load(with_({}));
  click(swatch('Oak')); same(S.doc.finish, { floor: 'oak' }); same(read('vcl-studio/current').finish, { floor: 'oak' });
  assert.ok(textOf(byId.finishes).includes('not seen in the game yet'));
  V.setMode('air'); assert.equal(view.api.look().floor, '#b98b58'); assert.equal(view.api.wallColour('b'), '#c0ffee'); assert.equal(view.api.wallColour('c').length, 7); V.setMode('2d');
  key('z', { ctrlKey: true }); same(S.doc.finish, {}); key('y', { ctrlKey: true }); assert.equal(S.doc.finish.floor, 'oak');
  click(having(byId.finishes, 'swatch').filter((n) => n.attrs.title === 'Default look')[1]); same(S.doc.finish, {});
  click(swatch('Warm white')); assert.ok(swatch('Warm white').attrs.title.includes('seen in the game'));
  click(button(byId.finishes, 'Give the partitions')); assert.ok(S.doc.walls.every((w) => w.style === 'b'));
});

test('a partition shows the name of its finish, and says when it was not seen in the game', () => {
  S.sel.clear(); S.wsel = S.doc.walls[0].id; V.setMode('air'); V.setMode('2d');
  view.api.clicked({ item: null, wall: S.doc.walls[0].id, add: false, one: false });
  const names = walk(byId.inspector).filter((n) => n.tagName === 'OPTION').map((n) => n.textContent);
  assert.ok(names.includes('Plain plaster') && names.includes('Panelled (not seen in the game yet)') && names.includes('Finish C'), names.join());
});

test('with the real list: finished styles first in the picker, the doorway and the fallback of the paint shown as built, the finish kept through a save', () => {
  const p = openPage({ before: (box) => { box.VCL_FINISHES = REAL; } }), s = p.S;
  p.V.load(Object.assign(P.blank('free', 'T', 8, 6), { finish: { walls: 'white', floor: 'oak', ceiling: 'white', light: 'warm' }, version: 2, walls: [[-4, 3, 4, 3, 0, 'h', 3.55, 0.9], [-4, 1, 4, 1, 0, 'h', 3, 1.6]] }));
  const pick = (i) => p.view.api.clicked({ item: null, wall: s.doc.walls[i].id, add: false, one: false });
  p.V.setMode('air'); p.V.setMode('2d'); pick(0);
  const groups = walk(p.byId.inspector).filter((n) => n.tagName === 'OPTGROUP');
  same(groups.map((g) => [g.attrs.label, g.children.map((o) => o.attrs.value).join('')]), [['Finished', 'hijklm'], ['Building-site panels', 'abcdefg']]);
  assert.ok(textOf(p.byId.inspector).includes('a doorway 1.34 m wide and 2.23 m high'), textOf(p.byId.inspector));
  same(p.V.wallMeasures(s.doc.walls[0], s.doc.floors[0]).parts.map((q) => [P.r2(q.b - q.a), q.open]), [[3.33, false], [1.34, true], [3.33, false]]);
  pick(1); assert.ok(textOf(p.byId.inspector).includes('will use "White slats" instead'));
  assert.equal(p.view.api.wallColour('j'), '#3b2f29');
  const kept = JSON.parse(p.storage.get('vcl-studio/current')); same(kept.finish, { walls: 'white', floor: 'oak', ceiling: 'white', light: 'warm' }); same(kept.walls.map((w) => w[5]), ['h', 'h']);
  same(P.toRemote(kept, 'remote.1').project.floors, [{ name: 'Level 1', z: -1, height: 2.78 }]);
});

test('the trim: a list to choose from, kept in the project and the share file, drawn in 3D, undone in one step', () => {
  const p = openPage({ before: (box) => { box.VCL_FINISHES = REAL; } }), s = p.S;
  p.V.load(Object.assign(P.blank('free', 'T', 8, 6), { finish: { walls: 'white', floor: 'oak' } }));
  const before = p.storage.get('vcl-studio/current'), pick = () => walk(p.byId.finishes).find((n) => n.tagName === 'SELECT');
  same(pick().children.map((o) => [o.attrs.value, o.textContent]), [['', 'None'], ['wood', 'Wood skirting'], ['wood_cornice', 'Wood skirting and cornice']]);
  assert.ok(!before || !before.includes('trim'));
  change(pick(), 'wood_cornice'); assert.equal(s.doc.finish.trim, 'wood_cornice');
  const kept = JSON.parse(p.storage.get('vcl-studio/current')); same(kept.finish, { walls: 'white', floor: 'oak', trim: 'wood_cornice' });
  same(P.toRemote(kept, 'remote.1').project.finish, kept.finish); same(Share.parse(text(Share.wrap(kept, {}).share)).share.project.finish, kept.finish);
  p.V.setMode('air'); assert.equal(p.view.api.look().trim, REAL.trims[1].color);
  p.key('z', { ctrlKey: true }); assert.equal(s.doc.finish.trim, undefined);
  // without finished walls there is nothing to put it against: it is said
  p.V.load(Object.assign(P.blank('free', 'T', 8, 6), { finish: { floor: 'oak', trim: 'wood' } }));
  assert.ok(textOf(p.byId.finishes).includes('Needs finished walls'));
});

test('without the list, and with a finish it does not know, nothing is lost and it is said', () => {
  const bare = openPage(); bare.V.load(with_({ finish: { floor: 'marble' } }));
  assert.ok(textOf(bare.byId.finishes).includes('marble') && textOf(bare.byId.finishes).includes('not in this list'));
  same(bare.read('vcl-studio/current').finish, { floor: 'marble' });
  bare.V.load(P.blank()); assert.ok(textOf(bare.byId.finishes).includes('not installed'));
  const html = require('node:fs').readFileSync(path.join(STUDIO, 'index.html'), 'utf8'), at = (s) => html.indexOf(s);
  assert.ok(at('js/finishes-data.js') > 0 && at('js/finishes-data.js') < at('js/app.js') && at('js/premium-data.js') < at('js/app.js') && scripts().length > 10);
});

test('the entrance is set on the plan, refused outside, undone; rooms are named from the panel', () => {
  V.load(P.Plans.make('two_bed', '', true)); assert.equal(S.doc.entry, null);
  click(button(byId.rooms, 'Set the entrance')); assert.equal(S.tool, 'entry');
  assert.equal(V.setEntry([40, 40]), false); assert.equal(S.doc.entry, null);
  byId.plan.listeners.pointerdown({ button: 0, buttons: 1, pointerId: 1, clientX: 450, clientY: 300, preventDefault: noop });
  assert.ok(S.doc.entry && S.tool === 'select'); same(read('vcl-studio/current').entry, S.doc.entry);
  key('z', { ctrlKey: true }); assert.equal(S.doc.entry, null);
  const field = () => walk(byId.rooms).filter((n) => n.tagName === 'INPUT');
  assert.equal(field().length, S.rooms.length + 2, 'the rooms, then x and y of the entrance'); change(field()[1], 'Bedroom'); assert.equal(S.rooms[1].name, 'Bedroom');
  change(field()[1], 'Study'); same(S.doc.names.map((n) => n.name), ['Study']); change(field()[1], ''); same(S.doc.names, []);
});

test('an opening slides along its partition with the measures of what is left, and never where it cannot be built', () => {
  V.load(P.blank('free', 'T', 12, 8, 2.8)); S.magnet = false; S.grid = true; S.step = 0.05;
  S.doc.walls = [{ id: 900, x1: -6, y1: 4, x2: 6, y2: 4, z: 0, style: 'a', openings: [{ at: 3, width: 1.2 }] }]; S.wsel = 900;
  const w = S.doc.walls[0], f = S.doc.floors[0], m = V.wallMeasures(w, f);
  same(m.parts.map((p) => P.r2(p.b - p.a)), [3, 1.2, 7.8]); same(m.gaps.map((g) => g.d), [3.89, 3.89]);
  const c = byId.plan, X = (x) => 450 + (x - S.view.cx) * S.view.s, Y = (y) => 300 - (y - S.view.cy) * S.view.s;
  const ev = (x, y) => ({ button: 0, buttons: 1, pointerId: 1, clientX: X(x), clientY: Y(y), preventDefault: noop });
  c.listeners.pointerdown(ev(-2.4, 4)); assert.equal(S.drag.kind, 'opening'); c.listeners.pointermove(ev(-0.4, 4)); assert.equal(w.openings[0].at, 5);
  c.listeners.pointermove(ev(5.8, 4)); assert.equal(w.openings[0].at, 5, 'less than 1.5 m would be left: refused'); c.listeners.pointerup({});
  key('z', { ctrlKey: true }); assert.equal(S.doc.walls[0].openings[0].at, 3);
});

console.log(passed + ' passed' + (process.exitCode ? ', some FAILED' : ', 0 failed') + ' (finishes, entrance, rooms)');
