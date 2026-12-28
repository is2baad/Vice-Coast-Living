// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The library of projects:  node tests/studio/library.test.js
// First the module on its own, then "My projects" in the editor (on a stand-in page).
'use strict';
const assert = require('node:assert/strict');
const path = require('node:path');
const { openPage, walk, textOf, click, button, change, input, having, STUDIO } = require('./page.js');
const P = require(path.join(STUDIO, 'js', 'vcl-project.js')), L = require(path.join(STUDIO, 'js', 'library.js'));

let passed = 0;
function test(name, fn) {
  try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; }
}
const make = (id, saved) => ({ saved, project: P.Plans.make(id, '', true), groups: [], versions: [] });
const ALL = () => ({ Zed: make('studio', '2026-12-01T10:00:00.000Z'), 'Été loft': make('loft', '2026-12-03T10:00:00.000Z'), Alpha: make('penthouse', '2026-12-02T10:00:00.000Z') });
const names = (rows) => rows.map((r) => r.name);

test('the list: search without accents in the name and the home, three orders, favourites', () => {
  const all = ALL(), x = { fav: { Zed: 1 }, opened: { Zed: '2026-12-04T09:00:00.000Z' } };
  assert.deepEqual(names(L.list(all, x)), ['Zed', 'Été loft', 'Alpha'], 'opened last comes first');
  assert.deepEqual(names(L.list(all, {}, { sort: 'recent' })), ['Été loft', 'Alpha', 'Zed']);
  assert.deepEqual(names(L.list(all, x, { sort: 'name' })), ['Alpha', 'Été loft', 'Zed']);
  assert.deepEqual(names(L.list(all, x, { sort: 'area' })), ['Alpha', 'Été loft', 'Zed']);
  assert.deepEqual(names(L.list(all, x, { query: 'ete' })), ['Été loft']);
  assert.deepEqual(names(L.list(all, x, { query: 'student' })), ['Zed'], 'the name of the plan counts too');
  assert.deepEqual(names(L.list(all, x, { fav: true })), ['Zed']);
  assert.equal(L.list(all, x, { query: 'alpha' })[0].area, 140);
});

test('a damaged entry is shown as such and stops nothing', () => {
  const all = Object.assign(ALL(), { Bad: { saved: 'x', project: { format: 'no' } }, None: null });
  const rows = L.list(all, null, { sort: 'name' });
  assert.equal(rows.length, 4); assert.equal(rows.find((r) => r.name === 'Bad').ok, false);
  assert.equal(L.picture({ format: 'no' }), null); assert.equal(L.imageUrl(null), '');
});

test('names: a copy, a second copy, a rename that keeps versions, favourite and date, and what is refused', () => {
  const all = ALL(), one = L.duplicate(all, 'Zed', 'now');
  assert.equal(one.name, 'Zed copy'); assert.equal(all['Zed copy'], undefined, 'the list given is not changed');
  const two = L.duplicate(one.all, 'Zed copy', 'now'); assert.equal(two.name, 'Zed copy 2');
  assert.notEqual(two.all['Zed copy 2'].project, two.all.Zed.project);
  all.Zed.versions = [{ saved: 'v' }];
  const r = L.rename(all, { fav: { Zed: 1 }, opened: { Zed: 'd' }, sort: 'name' }, 'Zed', '  New\n name ');
  assert.equal(r.ok, true); assert.equal(r.name, 'New name'); assert.deepEqual(r.all['New name'].versions, [{ saved: 'v' }]); assert.equal(r.all.Zed, undefined);
  assert.deepEqual(r.extra, { fav: { 'New name': 1 }, opened: { 'New name': 'd' }, sort: 'name' });
  assert.equal(L.rename(all, {}, 'Zed', 'Alpha').code, 'taken'); assert.equal(L.rename(all, {}, 'Zed', '  ').code, 'empty'); assert.equal(L.rename(all, {}, 'Nope', 'A').code, 'missing');
  assert.equal(L.rename(all, {}, 'Zed', 'Zed').ok, true);
  assert.equal(L.freeName({ A: 1, 'A 2': 1 }, 'A'), 'A 3');
  assert.deepEqual(Object.keys(L.remove(all, { fav: { Zed: 1 } }, 'Zed').all), ['Été loft', 'Alpha']);
});

test('the picture: drawn from the plan, with its partitions cut by their openings, and nothing but shapes', () => {
  const p = P.Plans.make('two_bed', '<script>alert(1)</script>', true), svg = L.picture(p, { floor: '#112233', wallOf: () => '"><script>', colourOf: () => '#abcdef' });
  const runs = p.walls.reduce((n, row) => n + P.wallRuns(P.wallFromRow(row)).length, 0);
  assert.equal((svg.match(/<polygon/g) || []).length, 1 + p.items.length + runs);
  assert.ok(svg.includes('fill="#112233"') && svg.includes('#abcdef') && !/script|NaN|Infinity/.test(svg));
  for (const m of svg.matchAll(/points="([^"]+)"/g)) for (const pt of m[1].split(' ')) { const [x, y] = pt.split(',').map(Number); assert.ok(x >= -5 && x <= 325 && y >= -5 && y <= 205, 'inside the picture: ' + pt); }
  assert.ok(L.picture(P.blank('free', 'E', 8, 6)).includes('<circle')); assert.ok(svg.length < 12000, 'size ' + svg.length);
});

test('work put aside: newest first, the same content once, eight at most, nothing for an empty plan', () => {
  let rows = [];
  for (let i = 0; i < 12; i++) rows = L.putAside(rows, { at: String(i), project: P.pack(Object.assign(P.expand(P.blank('free', 'P' + i, 5 + i, 5)), { items: [{ id: 1, model: 'm', x: 0, y: 1, z: 0, angle: 0, flags: 0 }] })) });
  assert.equal(rows.length, L.MAX_ASIDE); assert.equal(rows[0].at, '11');
  assert.equal(L.putAside(rows, { at: 'z', project: rows[3].project }).length, L.MAX_ASIDE); assert.equal(L.putAside(rows, { at: 'z', project: rows[3].project })[0].at, 'z');
  assert.equal(L.putAside([], { at: 'e', project: P.blank() }).length, 0);
});

// ---- in the editor -----------------------------------------------------------------------------------------
const page = openPage(), { V, S, byId, read, key } = page;
const body = () => byId['dialog-body'], card = (name) => having(body(), 'pcard').find((n) => textOf(n).includes(name));
const yes = (label) => click(button(byId['dialog-buttons'], label));
const sofa = 'prop_am_sofa_07a_3s';
const plan = (name, w, n) => { V.load(P.blank('free', name, w, 6, 2.8)); for (let i = 0; i < n; i++) V.place(sofa, i * 0.1, 3); V.saveLocal(name); };

test('"My projects": a card for each project with its picture; search, order and favourites work and are kept', () => {
  plan('Small', 5, 1); plan('Big', 12, 2); plan('Middle', 8, 3);
  V.showProjects();
  assert.equal(having(body(), 'pcard').length, 3);
  const img = walk(card('Big')).find((n) => n.tagName === 'IMG'); assert.ok(img.attrs.src.startsWith('data:image/svg+xml'));
  assert.ok(textOf(card('Big')).includes('72 m²') && textOf(card('Big')).includes('2 items'));
  const search = walk(body()).find((n) => n.tagName === 'INPUT' && n.attrs.type === 'search');
  input(search, 'mid'); assert.equal(having(body(), 'pcard').length, 1); input(search, '');
  const sort = walk(body()).find((n) => n.tagName === 'SELECT'); change(sort, 'area');
  assert.ok(textOf(having(body(), 'pcard')[0]).includes('Big'));
  assert.equal(read('vcl-studio/library').sort, 'area');
  click(having(card('Small'), 'fav')[0]); assert.deepEqual(read('vcl-studio/library').fav, { Small: 1 });
  click(button(body(), 'Favourites')); assert.equal(having(body(), 'pcard').length, 1); click(button(body(), 'Favourites'));
});

test('duplicate, rename, delete after a confirmation; what was deleted can be taken back', () => {
  V.showProjects(); click(button(card('Middle'), 'Duplicate'));
  assert.ok(read('vcl-studio/projects')['Middle copy']);
  click(button(card('Middle copy'), 'Rename'));
  const field = walk(body()).find((n) => n.tagName === 'INPUT'); field.value = 'Renamed'; yes('Rename');
  assert.ok(read('vcl-studio/projects').Renamed && !read('vcl-studio/projects')['Middle copy']);
  click(button(card('Renamed'), 'Delete'));
  assert.ok(read('vcl-studio/projects').Renamed, 'not before the confirmation'); assert.ok(textOf(body()).includes('Renamed'));
  yes('Delete'); assert.equal(read('vcl-studio/projects').Renamed, undefined);
  const aside = read('vcl-studio/aside'); assert.equal(aside[0].name, 'Renamed');
  click(button(having(body(), 'paside')[0], 'Open')); assert.equal(S.doc.items.length, 3);
  // renaming the project that is open: the next save goes to the new name
  V.showProjects(); click(button(card('Middle'), 'Open')); assert.equal(S.name, 'Middle');
  V.showProjects(); click(button(card('Middle'), 'Rename')); walk(body()).find((n) => n.tagName === 'INPUT').value = 'Centre'; yes('Rename');
  assert.equal(S.name, 'Centre'); V.saveLocal(); assert.equal(read('vcl-studio/projects').Middle, undefined);
});

test('export and import: a .vcl comes back as a new project with its groups, a wrong file is refused', () => {
  byId.dialog.close(); V.load(P.blank('free', 'Grouped', 9, 6, 2.8)); for (const x of [-2, 0, 2]) V.place(sofa, x, 3);
  S.sel = new Set(S.doc.items.slice(0, 2).map((i) => i.id)); key('g', { ctrlKey: true }); V.saveLocal('Grouped');
  V.showProjects(); click(button(card('Grouped'), 'Export'));
  const text = page.downloads[page.downloads.length - 1].text; assert.equal(JSON.parse(text).format, 'vcl');
  const r = V.library.importText(text); assert.equal(r.ok, true); assert.equal(r.name, 'Grouped 2');
  assert.deepEqual(read('vcl-studio/projects')['Grouped 2'].groups, [[0, 1]], 'the first item is still in its group');
  assert.deepEqual(read('vcl-studio/projects')['Grouped 2'].project, read('vcl-studio/projects').Grouped.project);
  assert.equal(V.library.importText('{').ok, false); assert.equal(V.library.importText('{"format":"vcl","version":1}').ok, false);
  assert.equal(V.library.importText(JSON.stringify(P.Plans.make('loft', 'Raw', false))).name, 'Raw', 'a plain project file too');
});

test('unsaved work: put aside when another plan takes its place, not when it was saved, and offered in the library', () => {
  V.load(P.blank('free', 'Draft', 7, 6, 2.8)); V.place(sofa, 0, 3); V.place(sofa, 1, 3);
  const n = (read('vcl-studio/aside') || []).length;
  V.load(P.blank('free', 'Next', 6, 6, 2.8));
  assert.equal(read('vcl-studio/aside').length, n + 1); assert.equal(read('vcl-studio/aside')[0].project.property.name, 'Draft');
  V.place(sofa, 0, 3); V.saveLocal('Next');
  V.load(P.blank('free', 'Other', 6, 6, 2.8)); assert.equal(read('vcl-studio/aside')[0].project.property.name, 'Draft', 'a saved plan is not put aside');
  // a free plan left for a home, then replaced: its working copy is what is put aside
  V.place(sofa, 0.5, 3); V.openHome(V.homes()[0].property.id); assert.equal(read('vcl-studio/aside')[0].project.property.name, 'Draft');
  V.load(P.blank('free', 'Last', 6, 6, 2.8)); assert.equal(read('vcl-studio/aside')[0].project.property.name, 'Other');
});

test('the page closed and opened again: the unsaved plan comes back, marked as not saved; old storage still opens', () => {
  V.load(P.blank('free', 'Back', 7, 6, 2.8)); V.place(sofa, 0, 3);
  const again = openPage({ storage: page.storage });
  assert.equal(again.S.doc.property.name, 'Back'); assert.equal(again.S.doc.items.length, 1); assert.equal(again.S.dirty, true);
  assert.ok(String(again.byId.toast.textContent).includes('not saved'));
  // a browser that only has what earlier versions wrote: no library, no aside, no "dirty" in the copies
  const old = new Map([['vcl-studio/projects', JSON.stringify({ Old: { saved: '2026-12-20T10:00:00.000Z', project: P.Plans.make('studio', '', true) } })], ['vcl-studio/current', JSON.stringify(P.Plans.make('loft', '', true))]]);
  const o = openPage({ storage: old }); assert.equal(o.S.doc.property.name, 'Industrial loft'); assert.equal(o.S.dirty, false);
  o.V.showProjects(); click(button(having(o.byId['dialog-body'], 'pcard')[0], 'Open')); assert.equal(o.S.doc.property.name, 'Student studio'); assert.equal(o.S.name, 'Old');
});

// ---- the gallery of new apartments -------------------------------------------------------------------------
test('"New apartment": a card for each ready-made plan, furnished by default; one click opens it', () => {
  const p = openPage(), box = () => p.byId['dialog-body'], cards = () => having(box(), 'pcard'), plans = P.Plans.list();
  const pick = (name) => cards().find((n) => textOf(n).includes(name));
  p.V.load(P.blank('free', 'Empty', 5, 5, 2.8));
  p.byId['btn-new'].onclick();
  assert.equal(cards().length, plans.length);
  for (const x of plans) { const c = pick(x.name); assert.ok(c, x.name); assert.ok(textOf(c).includes(x.items + ' item'), x.name + ' says what it holds'); assert.ok(walk(c).find((n) => n.tagName === 'IMG').attrs.src.startsWith('data:image/svg+xml')); }
  click(button(pick('VCL Signature Apartment'), 'Open'));
  assert.equal(p.byId.dialog.open, false); assert.equal(p.S.doc.property.name, 'VCL Signature Apartment');
  assert.equal(p.S.doc.items.length, plans.find((x) => x.id === 'signature').items);
  assert.equal(p.byId['top-state'].textContent, 'Not saved yet', 'a plan just opened is in no library');
  p.V.saveLocal('Mine'); assert.equal(p.byId['top-state'].textContent, 'Up to date');
  // without furniture: the switch redraws the cards, and is remembered
  p.byId['btn-new'].onclick();
  const sw = walk(box()).find((n) => n.attrs && n.attrs.id === 'new-furnished'); assert.equal(sw.checked, true);
  sw.checked = false; sw.listeners.change({ target: sw });
  assert.ok(textOf(pick('Penthouse')).includes('0 items'));
  click(having(pick('Penthouse'), 'ppic')[0]);
  assert.equal(p.S.doc.items.length, 0); assert.ok(p.S.doc.walls.length > 0);
  p.byId['btn-new'].onclick();
  assert.equal(walk(box()).find((n) => n.attrs && n.attrs.id === 'new-furnished').checked, false);
});

test('"New apartment" from the list of homes: always offered, and closing the gallery changes nothing', () => {
  const p = openPage(), list = p.byId.property, values = () => list.children.map((o) => o.attrs.value);
  p.V.load(P.blank('free', 'Kept', 5, 5, 2.8));
  assert.deepEqual(values().slice(-2), ['__free', '__new']);
  const before = JSON.stringify(p.S.doc);
  list.value = '__new'; list.onchange();
  assert.equal(p.byId.dialog.open, true); assert.equal(JSON.stringify(p.S.doc), before);
  assert.equal(list.children.find((o) => 'selected' in o.attrs).attrs.value, '__free', 'the list shows the open plan again');
  list.value = '__free'; list.onchange(); assert.equal(JSON.stringify(p.S.doc), before);
});

test('"New apartment": an empty room takes the size typed, kept within the limits; unsaved work is asked about and put aside', () => {
  const p = openPage(), box = () => p.byId['dialog-body'];
  p.V.load(P.blank('free', 'Work', 8, 6, 2.8)); p.V.place('prop_am_sofa_07a_3s', 0, 3);
  assert.equal(p.S.dirty, true);
  p.byId['btn-new'].onclick();
  const n = walk(box()).filter((x) => x.tagName === 'INPUT' && x.attrs.type === 'number'); assert.equal(n.length, 3);
  n[0].value = '9.5'; n[1].value = '400'; n[2].value = 'abc';
  click(button(box(), 'Open the empty room'));
  assert.ok(textOf(box()).includes('unsaved changes')); assert.equal(p.S.doc.items.length, 1, 'nothing changed before the answer');
  click(button(p.byId['dialog-buttons'], 'Open the new one'));
  const z = p.S.doc.zones[0]; assert.ok(Math.abs(z.hx - 4.75) < 1e-6 && Math.abs(z.hy - 30) < 1e-6 && Math.abs(z.zmax - z.zmin - 2.8) < 0.3, JSON.stringify(z));
  assert.equal(p.S.doc.items.length, 0);
  const aside = p.read('vcl-studio/aside'); assert.equal(aside.length, 1); assert.equal(aside[0].name, 'Work');
});

console.log(passed + ' passed' + (process.exitCode ? ', some FAILED' : ', 0 failed') + ' (project library)');
