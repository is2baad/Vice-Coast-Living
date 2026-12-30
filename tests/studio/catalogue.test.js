// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The catalogue of furniture: selection, filters, pages.   node tests/studio/catalogue.test.js
'use strict';
const assert = require('node:assert/strict');
const path = require('node:path');
const { openPage, textOf, click, button, change, input, having, STUDIO } = require('./page.js');
const C = require(path.join(STUDIO, 'js', 'catalogue.js'));

let passed = 0;
function test(name, fn) {
  try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; }
}
const plain = openPage(), ENTRIES = plain.V.catalog.entries;
const pick = (cat, sub, n) => ENTRIES.filter((e) => e.cat === cat && e.sub === sub).slice(0, n);
const sofas = pick('living', 'sofas', 6), multi = ENTRIES.find((e) => e.models.length > 2);
const DATA = { models: {}, hidden: {} };
sofas.slice(0, 4).forEach((e, i) => { DATA.models[e.models[0]] = { style: i % 2 ? ['modern', 'luxury'] : ['modern'], level: i ? '3d' : 'game', note: i === 1 ? 'White leather' : '' }; });
DATA.hidden[sofas[4].models[0]] = 'dirty'; for (const m of sofas[4].models) DATA.hidden[m] = 'dirty';
for (const m of sofas[3].models) DATA.hidden[m] = 'broken';                     // listed in both: hidden wins
DATA.hidden[multi.models[0]] = 'set_piece'; DATA.models[multi.models[1]] = { style: ['rustic'], level: '3d' }; DATA.models[multi.models[2]] = { style: 'x', level: 'game' };

test('the selection: styles, level and the variant to place; a hidden model is never recommended', () => {
  const K = C.Catalogue(ENTRIES, DATA);
  assert.equal(K.any, true); assert.deepEqual(K.of(sofas[1]).style, ['modern', 'luxury']); assert.equal(K.of(sofas[1]).note, 'White leather'); assert.equal(K.of(sofas[1]).level, '3d'); assert.equal(K.of(sofas[1]).seen, sofas[1].confirmed); assert.equal(K.of(sofas[0]).seen, true);
  assert.equal(K.of(sofas[3]).premium, false); assert.equal(K.of(sofas[3]).hidden, 'broken'); assert.equal(K.of(sofas[4]).hidden, 'dirty or worn');
  assert.equal(K.of(multi).hidden, null, 'one good variant is enough'); assert.equal(K.of(multi).model, multi.models[2], 'the variant seen in the game first');
  assert.equal(K.model(multi.models[0], multi).hidden, 'part of a scene'); assert.equal(K.model(multi.models[1], multi).hidden, null);
  const list = K.list({ premium: true }); assert.equal(list.length, 4); assert.ok(!list.includes(sofas[3]) && !list.includes(sofas[4]));
  const full = K.list({}); assert.equal(full.length, ENTRIES.length); assert.deepEqual(new Set(full.slice(-2)), new Set([sofas[3], sofas[4]]), 'hidden ones last');
});

test('filters: words, category, style, size, seen in the game', () => {
  const K = C.Catalogue(ENTRIES, DATA);
  const lux = K.list({ premium: true, style: new Set(['luxury']) }); assert.ok(lux.length === 1 && lux[0] === sofas[1]);
  assert.ok(K.list({ query: 'chair' }).length && K.list({ query: 'lamp|chair modern' }).length < K.list({ query: 'lamp|chair' }).length);
  const small = K.list({ w: 0.5, d: 0.5, h: 1 }); assert.ok(small.length > 100 && small.length < ENTRIES.length);
  for (const e of small) for (const [k, max] of [[0, 0.5], [1, 0.5], [2, 1]]) assert.ok(e.max[k] - e.min[k] <= max + 0.0051);
  const seen = K.list({ seen: true }); assert.ok(seen.includes(sofas[0])); assert.equal(seen.length, new Set(ENTRIES.filter((e) => e.confirmed).concat(sofas[0], multi)).size);
  assert.ok(K.list({ cat: 'living', sub: 'sofas' }).every((e) => e.sub === 'sofas'));
  assert.deepEqual(K.styles(K.list({ premium: true })).map((s) => [s.id, s.name, s.count]), [['modern', 'Modern', 3], ['luxury', 'Luxury', 1], ['rustic', 'Rustic', 1]]);
});

test('no data, or damaged data: the whole catalogue, nothing hidden, no failure', () => {
  for (const d of [undefined, null, 'x', {}, { models: 3, hidden: [] }, { models: { nobody: { style: 'x' } }, hidden: { other: 'dirty' } }]) {
    const K = C.Catalogue(ENTRIES, d); assert.equal(K.any, false); assert.equal(K.list({ premium: true }).length, ENTRIES.length); assert.equal(K.count.hidden, 0);
  }
  const names = C.Catalogue(ENTRIES, { models: { [sofas[0].models[0]]: null, toString: {} }, hidden: { [sofas[1].models[0]]: 7 } }); assert.equal(names.any, false);
});

test('fast enough to follow the keys: 40 filterings of the whole catalogue', () => {
  const K = C.Catalogue(ENTRIES, DATA), t0 = process.hrtime.bigint();
  for (let i = 0; i < 40; i++) K.list({ query: 'cab wood ' + (i % 10), w: 2, d: 1 });
  const ms = Number(process.hrtime.bigint() - t0) / 1e6; assert.ok(ms < 1200, ms + ' ms');
});

// ---- in the editor -----------------------------------------------------------------------------------------
const rows = (p) => having(p.byId.entries, 'entry');

test('without the selection the panel is the whole catalogue, a page at a time, in the order of the game', () => {
  assert.equal(plain.byId['cat-mode'].hidden, true); assert.equal(rows(plain).length, C.PAGE);
  const box = plain.byId.entries; assert.ok(textOf(box).includes('Show more (' + (ENTRIES.length - C.PAGE) + ' left)'));
  const first = box.children[0]; click(button(box, 'Show more')); assert.equal(rows(plain).length, 2 * C.PAGE); assert.equal(box.children[0], first, 'the rows already there stay');
  box.scrollHeight = 5000; box.clientHeight = 600; box.scrollTop = 4300; box.listeners.scroll(); assert.equal(rows(plain).length, 3 * C.PAGE);
  box.scrollTop = 100; box.listeners.scroll(); assert.equal(rows(plain).length, 3 * C.PAGE);
});

const page = openPage({ before: (box) => { box.VCL_PREMIUM = DATA; } }), { V, S, byId, read } = page;
test('with it, "Premium" is on at first; "Full catalogue" shows the rest with the reasons, and is remembered', () => {
  assert.equal(S.premium, true); assert.equal(rows(page).length, 4);
  click(button(byId.styles, 'Luxury')); assert.equal(rows(page).length, 1); assert.ok(rows(page)[0].attrs.title.includes('not seen in the game yet')); click(button(byId.styles, 'Luxury'));
  input(byId.search, 'zzz'); assert.equal(rows(page).length, 0); assert.equal(button(byId.entries, 'Look in the full'), undefined);
  input(byId.search, ENTRIES.find((e) => e.cat === 'leisure').pattern.replace(/\*/g, '')); click(button(byId.entries, 'Look in the full')); assert.equal(S.premium, false); assert.ok(rows(page).length >= 1);
  input(byId.search, sofas[4].name.toLowerCase()); const bad = rows(page).find((r) => textOf(r).includes('dirty or worn')); assert.ok(bad); input(byId.search, '');
  assert.deepEqual(read('vcl-studio/catalogue'), { premium: false });
  const again = openPage({ storage: page.storage, before: (box) => { box.VCL_PREMIUM = DATA; } }); assert.equal(again.S.premium, false);
  click(button(byId['cat-mode'], '★ Premium')); assert.equal(rows(page).length, 4);
});

test('the best variant is placed; favourites and recent pieces are never filtered out by the selection', () => {
  V.load(plain.P.blank('free', 'T', 12, 9, 2.8));
  rows(page).find((r) => r.attrs.title.startsWith(multi.models[2])).listeners.dblclick(); assert.equal(S.doc.items[0].model, multi.models[2]);
  V.place(sofas[4].models[0], 0, 4); click(button(byId.cats, 'Recent')); assert.equal(rows(page).length, 2); click(button(byId.cats, 'Recent'));
  click(button(byId['cat-mode'], 'Full')); click(button(byId.cats, 'Living room'));
  const fav = having(rows(page)[0], 'fav')[0]; click(fav); assert.ok(fav.className.includes('on')); click(button(byId['cat-mode'], '★')); click(button(byId.cats, '♥')); assert.equal(rows(page).length, 1); click(button(byId.cats, 'All'));
});

test('sizes in centimetres and "Seen in the game" narrow the list; "Clear" takes them off', () => {
  click(button(byId['cat-mode'], 'Full')); input(byId['max-w'], '50'); assert.equal(S.size.w, 0.5); const n = byId['cat-count'].textContent; assert.notEqual(n, ENTRIES.length + ' / ' + ENTRIES.length);
  assert.ok(byId['cat-filter-note'].textContent.includes('width ≤ 50'));
  byId['cat-seen'].onchange({ target: { checked: true } }); byId['cat-clear'].onclick(); assert.equal(byId['cat-count'].textContent, ENTRIES.length + ' / ' + ENTRIES.length);
  void change;
});

test('where a piece goes and its size class: filters that hold together, and an order', () => {
  const K = C.Catalogue(ENTRIES, DATA), lamp = ENTRIES.find((e) => e.sub === 'ceiling_lights'), frame = ENTRIES.find((e) => e.sub === 'paintings' && e.max[1] - e.min[1] < 0.1);
  assert.equal(C.mountOf(lamp), 'ceiling'); assert.equal(C.mountOf(frame), 'wall'); assert.equal(C.mountOf(sofas[0]), 'floor'); assert.equal(C.sizeOf(sofas[0]), 'large');
  const wall = K.list({ mount: 'wall' }), small = K.list({ mount: 'wall', bulk: 'small', cat: 'deco' });
  assert.ok(small.length && small.length < wall.length); assert.ok(small.every((e) => e.cat === 'deco' && C.mountOf(e) === 'wall' && C.sizeOf(e) === 'small'));
  assert.equal(['floor', 'wall', 'ceiling'].reduce((n, m) => n + K.list({ mount: m }).length, 0), ENTRIES.length);
  const by = K.list({ bulk: 'large', sort: 'small', cat: 'living' }), long = (e) => Math.max(...[0, 1, 2].map((k) => e.max[k] - e.min[k])); by.forEach((e, i) => assert.ok(!i || long(by[i - 1]) <= long(e)));
  const first = ENTRIES[0]; K.list({ sort: 'large' }); K.list({ sort: 'name' }); assert.equal(ENTRIES[0], first); assert.equal(K.list({})[0], K.list({ sort: 'list' })[0], 'sorting leaves the catalogue as it is');
});

test('collections: made, filled, renamed, removed; a damaged list gives an empty one', () => {
  const X = C.Collections; let all = X.add({}, '  Beach   house '); assert.deepEqual(all, { 'Beach house': [] }); assert.equal(X.add(all, 'Beach house'), null); assert.equal(X.add(all, ' '), null);
  all = X.toggle(X.toggle(X.toggle(all, 'Beach house', 'a'), 'Beach house', 'b'), 'Beach house', 'a'); assert.deepEqual(all, { 'Beach house': ['b'] });
  all = X.add(all, 'Loft'); assert.equal(X.rename(all, 'Loft', 'Beach house'), null); assert.deepEqual(Object.keys(X.rename(all, 'Beach house', 'Villa')), ['Villa', 'Loft']); assert.deepEqual(X.remove(all, 'Loft'), { 'Beach house': ['b'] });
  assert.deepEqual(X.read({ ok: ['a', 'a', 3], bad: 'x', ' x ': [] }), { ok: ['a'] }); assert.deepEqual(X.read('x'), {});
});

test('the panel: filters add up, a collection is kept in the browser, the view and the order are remembered', () => {
  const p = openPage({ before: (box) => { box.VCL_PREMIUM = DATA; } }), { S: s, byId: b } = p, n = () => Number(b['cat-count'].textContent.split(' / ')[0]);
  click(button(b['cat-mode'], 'Full')); click(button(b.cats, 'Decoration')); const deco = n(); click(button(b['cat-mount'], 'On a wall')); const wall = n(); click(button(b['cat-bulk'], 'Small')); const small = n();
  assert.ok(small > 0 && small < wall && wall < deco); assert.equal(s.cat, 'deco'); assert.ok(b['cat-filter-note'].textContent.includes('wall, small'));
  const fav = having(rows(p)[0], 'fav')[0]; click(fav); click(button(b.cats, '♥')); assert.equal(n(), 1); assert.equal(s.cat, 'deco', 'favourites of a category'); click(button(b.cats, '♥')); assert.equal(n(), small);
  click(having(rows(p)[1], 'coll')[0]); const name = require('./page.js').walk(b['dialog-body']).find((e) => e.attrs && e.attrs.placeholder === 'New collection…'); name.value = 'Walls'; click(button(b['dialog-body'], 'Create and add'));
  b['cat-clear'].onclick(); click(button(b.cats, 'All')); click(button(b['cat-collections'], 'Walls')); assert.equal(n(), 1); assert.deepEqual(Object.keys(p.read('vcl-studio/collections')), ['Walls']);
  b['cat-list'].onclick(); b['cat-sort'].onchange({ target: { value: 'name' } });
  const again = openPage({ storage: p.storage }); assert.deepEqual([again.S.shelf, again.S.sort, Object.keys(again.S.collections)], ['list', 'name', ['Walls']]); assert.equal(again.byId.entries.attrs['data-view'], 'list');
});

test('side by side: every variant of a piece, or up to four pieces, each with its size and a button to place it', () => {
  const p = openPage(), { S: s, byId: b } = p, cards = () => having(b['dialog-body'], 'pcard');
  input(b.search, multi.pattern.replace(/\*/g, '')); const row = rows(p).find((r) => textOf(r).includes(multi.models.length + ' variants')); assert.ok(row);
  click(having(row, 'variants')[0]); assert.equal(cards().length, multi.models.length); assert.ok(multi.models.every((m, i) => textOf(cards()[i]).includes(m)));
  assert.ok(textOf(cards()[0]).includes(Math.round((multi.max[0] - multi.min[0]) * 100) + ' cm')); click(button(cards()[1], 'Place')); assert.equal(s.doc.items[0].model, multi.models[1]);
  // another model for the piece that stands there: same middle, same underside
  const it = s.doc.items[0], box = () => p.P.footprint(p.V.catalog.def(s.doc.items[0].model), s.doc.items[0]), was = box(); p.V.swapModel(sofas[0].models[0]); const now = box();
  assert.equal(s.doc.items[0].model, sofas[0].models[0]); assert.ok(Math.hypot(now.x - was.x, now.y - was.y) < 0.02 && Math.abs(now.zmin - was.zmin) < 0.02); assert.equal(s.doc.items[0].id, it.id);
  input(b.search, ''); for (const r of rows(p).slice(0, 5)) click(having(r, 'pin')[0]); assert.equal(s.compare.length, 4); assert.ok(b['cat-compare'].textContent.includes('(4)')); b['cat-compare'].onclick(); assert.equal(cards().length, 4);
});

test('usable in game: the pieces seen with an action of the game, and those VCL lets one sit on, lie on or switch on', () => {
  const box = (w, d, h) => ({ min: [-w / 2, -d / 2, 0], max: [w / 2, d / 2, h] }), text = (m, e) => { const u = C.useOf(m, e || box(1, 1, 1)); return u && u.by + ' ' + u.text; };
  const seen = { 'Freshen up': ['mint_sink_01a', 'mint_sink_03a', 'mint_sink_unit_01a', 'mint_sink_unit_03a'], Radio: ['prop_am_radio_01a'], 'Portable stereo': ['prop_am_stereo_01a'], Run: ['prop_am_gym_treadmill_01a'], 'Bench press': ['prop_am_weight_bench_01a'], '': ['prop_am_exercise_bike_01a'] };
  const inList = new Set([].concat(...ENTRIES.map((e) => e.models)));
  for (const k of Object.keys(seen)) for (const m of seen[k]) { assert.equal(text(m), 'game ' + k); assert.ok(inList.has(m), m + ' is in the catalogue'); }
  for (const m of ['coffee', 'snacks', 'soda', 'cigarettes']) assert.equal(text('prop_am_vending_' + m + '_01a'), 'game Browse');
  for (const m of ['mint_sink_02a', 'mint_sink_01b', 'mint_sink_unit_04a', 'prop_am_radio_alarm_01a', 'prop_am_stereo_02a', 'prop_am_weight_bench_01b', 'prop_am_incline_weight_bench_01a', 'prop_am_bench_workbench_01a']) assert.equal(text(m), null, m + ': nothing was seen on it');
  assert.equal(text('prop_am_bed_queen_01a', box(1.7, 2.3, 1)), 'VCL Lie down'); assert.equal(text('prop_am_bed_queen_01a', box(0.5, 1, 1)), null, 'a toy bed');
  assert.equal(text('prop_am_chair_modern_12a'), 'VCL Sit down'); assert.equal(text('prop_am_sofa_11a_3s'), 'VCL Sit down'); assert.equal(text('prop_am_light_floor_lamp_04a'), 'VCL Turn on the lamp');
  // the names VCL goes by are read again from the game code: a change there is seen here
  const lua = require('node:fs').readFileSync(path.join(STUDIO, '..', 'core', 'vcl_living_near.luau'), 'utf8'), names = [...lua.slice(lua.indexOf('local KINDS'), lua.indexOf('function Page.classify')).matchAll(/\{ "([^"]+)", (?:false|"(\w+)") \}/g)].map((m) => [new RegExp(m[1]), m[2]]);
  assert.ok(names.length > 30);
  const says = { bed: 'VCL Lie down', lamp: 'VCL Turn on the lamp' };
  for (const e of ENTRIES) for (const m of e.models) { const t = text(m, box(2, 2, 1)), r = names.find((k) => k[0].test(m)); if (!t || t.startsWith('VCL')) assert.equal(t, r && r[1] ? says[r[1]] || 'VCL Sit down' : null, m); }
  // on the page: a mark on their cards only, with who offers what
  const p = openPage(), b = p.byId; input(b.search, 'mint_sink_01');
  const mark = having(rows(p)[0], 'usable')[0]; assert.equal(mark.textContent, 'Usable in game'); assert.ok(/The game offers "Freshen up"/.test(mark.attrs.title), mark.attrs.title);
  input(b.search, 'mint_sink_02'); assert.equal(rows(p).length, 1); assert.equal(having(rows(p)[0], 'usable').length, 0);
});

// ---- the pictures (js/thumbs.js) ---------------------------------------------------------------------------------
async function pictures() {
  const T = plain.sandbox.VCLThumbs, later = [], run = async () => { while (later.length) { later.shift()(); await null; await null; await null; } };
  const names = [], watched = new Map(); let see = null;
  class Eye { constructor(fn) { see = (img, on) => fn([{ target: img, isIntersecting: on }]); } observe(i) { watched.set(i, 1); } unobserve(i) { watched.delete(i); } }
  const t = T.Thumbs({}, { Observer: Eye, later: (fn) => later.push(fn), keep: 2, paint: (job) => { names.push(job.model); return Promise.resolve(job.model === 'broken' ? null : { url: 'pic:' + job.model, real: job.model !== 'c' }); } });
  const img = (model) => t.attach({}, { model, entry: sofas[0], colour: '#46e1d7' });
  const [a, b, c, bad] = ['a', 'b', 'c', 'broken'].map(img); await run();
  const drawn = a.src;
  test('pictures: a plain drawing first, nothing is made before it is in view', () => { assert.ok(drawn.startsWith('data:image/svg+xml')); assert.deepEqual(names, []); assert.equal(watched.size, 4); });
  see(a, true); see(b, true); see(b, false); see(bad, true); await run();
  test('pictures: made for what is in view, one after the other; one that left first is not, one that fails keeps its drawing', () => { assert.deepEqual(names, ['a', 'broken']); assert.equal(a.src, 'pic:a'); assert.equal(b.src, drawn); assert.equal(bad.src, drawn); });
  const twin = img('a'); see(twin, true); see(c, true); await run();
  test('pictures: made once, then kept; the oldest go when there are too many', () => { assert.equal(twin.src, 'pic:a'); assert.deepEqual(names, ['a', 'broken', 'c']); see(b, true); });
  await run(); test('pictures: at most so many are kept', () => { assert.equal(t.queue.size(), 2); assert.equal(t.queue.has('a'), false); t.clear(); assert.equal(watched.size, 0); });
  test('the plain drawing keeps the proportions of the piece and takes no text from the data', () => {
    const wide = (svg) => { const xs = [...svg.matchAll(/([\d.-]+),([\d.-]+)/g)].map((m) => [+m[1], +m[2]]); return (Math.max(...xs.map((p) => p[0])) - Math.min(...xs.map((p) => p[0]))) / (Math.max(...xs.map((p) => p[1])) - Math.min(...xs.map((p) => p[1]))); };
    assert.ok(wide(T.drawing({ min: [0, 0, 0], max: [2, 1, 0.2] }, '#46e1d7')) > 1.5); assert.ok(wide(T.drawing({ min: [0, 0, 0], max: [0.3, 0.3, 2] }, '#46e1d7')) < 0.4);
    assert.ok(!T.drawing({ min: [0, 0, 0], max: [1, 1, 1] }, '"><script>').includes('script'));
  });
}

pictures().then(() => console.log(passed + ' passed' + (process.exitCode ? ', some FAILED' : ', 0 failed') + ' (catalogue)'));
