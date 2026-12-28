// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The first minute with the Studio, and what it says when something is missing:  node tests/studio/first_minute.test.js
// The welcome, the empty home, the link with the game, a damaged project, the search by other names, the plan that can be read.
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { openPage, STUDIO, button, click, textOf, walk } = require('./page.js');
const Library = require(path.join(STUDIO, 'js', 'library.js'));
const Symbols = require(path.join(STUDIO, 'js', 'symbols.js'));
const C = require(path.join(STUDIO, 'js', 'catalogue.js'));

let passed = 0;
async function test(name, fn) { try { await fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; } }
const file = (name) => fs.readFileSync(path.join(STUDIO, name), 'utf8');
const body = (p) => textOf(p.byId['dialog-body']), later = (p) => new Promise((r) => setTimeout(r, p || 0));
const choose = (p, name) => click(walk(p.byId['dialog-body']).find((n) => n.tagName === 'BUTTON' && textOf(n).startsWith(name)));
const sofa = 'prop_am_sofa_07a_3s', plain = (v) => JSON.parse(JSON.stringify(v));

(async () => {
  await test('the welcome: each way to begin does what it says, and nothing is replaced without asking', () => {
    const p = openPage(), { V, S, byId } = p;
    byId['btn-welcome'].onclick(); assert.ok(byId.dialog.open); const text = body(p);
    for (const w of ['Start', 'Draw', 'Furnish', 'Look', 'Check', 'Send', 'simplified volumes']) assert.ok(text.includes(w), w);
    choose(p, 'A ready-made home'); assert.ok(byId.dialog.open && body(p).includes('New apartment')); byId.dialog.close();
    byId['btn-welcome'].onclick(); choose(p, 'Auto Design'); assert.ok(body(p).includes('Auto Design')); byId.dialog.close();
    byId['btn-welcome'].onclick(); choose(p, 'An empty room'); assert.ok(body(p).includes('Or an empty room')); byId.dialog.close();
    V.place(sofa, 0, 3); const n = S.doc.items.length; byId['btn-welcome'].onclick(); click(button(byId['dialog-body'], 'See this one in 3D'));
    assert.equal(S.doc.items.length, n, 'the open work is still there'); assert.ok(body(p).includes('unsaved changes')); click(button(byId['dialog-buttons'], 'Open the new one'));
    assert.ok(S.doc.items.length > 20); assert.equal(S.mode, 'air');
  });
  await test('an empty home proposes three actions; they leave as soon as something is there, in 3D, or when closed', () => {
    const p = openPage(), { V, S, P, byId } = p, card = () => byId['empty-card'].hidden === false;
    V.load(P.blank('free', 'T', 8, 6, 2.8)); assert.ok(card()); for (const t of ['Open a furnished plan', 'Draw a partition', 'Add furniture']) assert.ok(button(byId['empty-card'], t), t);
    V.setMode('air'); assert.ok(!card()); V.setMode('2d'); assert.ok(card());
    click(button(byId['empty-card'], 'Draw a partition')); assert.equal(S.tool, 'build'); assert.ok(!card(), 'not in the way of the drawing'); p.key('v'); assert.ok(card());
    V.place(sofa, 0, 3); assert.ok(!card()); V.undo(); assert.ok(card()); click(button(byId['empty-card'], '×')); assert.ok(!card()); V.place(sofa, 0, 3); V.undo(); assert.ok(!card(), 'closed for this home');
  });

  const server = (state) => ({ location: { protocol: 'http:' }, before: (box) => { box.fetch = async (url) => ({ ok: true, status: 200, json: async () => (url === '/api/game' ? state() : { models: [] }) }); } });
  await test('without the game: one button says what is missing and what to do; "Try again" links when it is there', async () => {
    let place = 'unset';
    const p = openPage(server(() => ({ ok: true, link: 2, place, present: place === 'ok', projects: {}, rev: {}, waiting: [] }))), { byId, V } = p; await later(5);
    assert.equal(byId['btn-link'].hidden, false); for (const id of ['btn-to-game', 'btn-from-game', 'btn-backups']) assert.equal(byId[id].hidden, true, id);
    byId['btn-link'].onclick(); assert.ok(body(p).includes('does not know where your game is') && body(p).includes('Start-VCL-Studio.cmd') && body(p).includes('Export'));
    place = 'missing'; click(button(byId['dialog-buttons'], 'Try again')); await later(5); assert.ok(byId.dialog.open && body(p).includes('has not written its exchange file yet'));
    place = 'ok'; click(button(byId['dialog-buttons'], 'Try again')); await later(5); assert.equal(byId['btn-link'].hidden, true); assert.equal(byId['btn-to-game'].hidden, false); assert.ok(byId.toast.textContent.includes('linked'));
    // an empty plan is not sent without a word
    V.load(p.P.blank('free', 'T', 8, 6, 2.8)); byId['btn-to-game'].onclick(); await later(5); assert.ok(body(p).includes('This plan is empty'), body(p));
  });
  await test('opened as a file: said too, with the way to start it; an older server is taken as it was', async () => {
    const p = openPage({ location: { protocol: 'file:' } }); await later(5); assert.equal(p.byId['btn-link'].hidden, false); p.byId['btn-link'].onclick(); assert.ok(body(p).includes('opened as a file') && !button(p.byId['dialog-buttons'], 'Try again'));
    const q = openPage(server(() => ({ ok: true, link: 2, present: true, projects: {}, rev: {}, waiting: [] }))); await later(5); assert.equal(q.byId['btn-to-game'].hidden, false);
  });

  const damaged = (P) => { const d = P.Plans.make('signature', '', true, 'standard'); d.items[3][1] = null; d.items[5] = 'x'; d.items[8][0] = 9999; d.walls[1] = [1, 2]; d.finish = { floor: 'NO GOOD' }; d.meta = { x: 'y'.repeat(3000) }; return plain(d); };
  await test('repair: what can be read is kept and counted, what cannot is left out, the damaged one is not changed', () => {
    const { P } = openPage(), whole = plain(P.Plans.make('signature', '', true, 'standard')), d = damaged(P), before = JSON.stringify(d), r = Library.repair(d);
    assert.equal(P.check(plain(d)).ok, false); assert.equal(JSON.stringify(d), before); assert.ok(P.check(r.project).ok);
    assert.deepEqual(r.items, [whole.items.length - 3, 3]); assert.deepEqual(r.walls, [whole.walls.length - 1, 1]); assert.deepEqual([...r.other].sort(), ['the finishes', 'the notes']);
    // the pieces kept are the same models at the same places
    const all = (q) => q.items.map((i) => [q.models[i[0] - 1]].concat(i.slice(1)).join()); const had = all(whole); for (const i of all(r.project)) assert.ok(had.includes(i), i);
    for (const bad of [null, 3, 'x', [], {}, { format: 'other' }, Object.assign(plain(whole), { version: 99 })]) assert.equal(Library.repair(bad), null, JSON.stringify(bad));
    const same = Library.repair(whole); assert.deepEqual([same.items[1], same.walls[1], same.other.length], [0, 0, 0]);
    for (const zones of [null, 'x', [{}], []]) assert.ok(P.check(Library.repair(Object.assign(plain(whole), { zones })).project).ok, JSON.stringify(zones));
  });
  await test('a damaged plan: after a crash, in the library, and from a file, what is left of it can be opened', () => {
    const { P } = openPage(), d = damaged(P), storage = new Map([['vcl-studio/current', JSON.stringify(d)]]), p = openPage({ storage }), { S, byId } = p;
    assert.ok(byId.dialog.open && body(p).includes('damaged') && body(p).includes('3 lost'), body(p)); assert.equal(p.read('vcl-studio/projects')['Damaged plan'].project.items.length, d.items.length, 'kept as it was');
    click(button(byId['dialog-buttons'], 'Open what is left')); assert.equal(S.doc.items.length, d.items.length - 3); assert.ok(S.dirty && /\(repaired\)$/.test(S.name));
    p.V.showProjects(); click(button(byId['dialog-body'], 'Repair…')); assert.ok(body(p).includes('What can still be read'));
    byId.dialog.close(); p.sandbox.FileReader = function () { this.readAsText = (f) => { this.result = f.text; this.onload(); }; };
    byId.file.onchange({ target: { files: [{ name: 'a.json', size: 10, text: JSON.stringify(d) }], value: '' } }); assert.ok(byId.dialog.open && body(p).includes('What can still be read')); byId.dialog.close();
    // messages in plain words
    for (const [text, word] of [['{', 'cannot be read'], ['{"a":1}', 'not a VCL project'], ['', 'cannot be read']]) { byId.file.onchange({ target: { files: [{ name: 'a.json', size: 1, text }], value: '' } }); assert.ok(byId.toast.textContent.includes(word), byId.toast.textContent); assert.ok(!/JSON\b/.test(byId.toast.textContent.replace(/\.json/g, ''))); }
  });

  await test('the search knows other names: couch, refrigerator, tv, closet; a word half typed; what was found is still found', () => {
    const { sandbox } = openPage(), { P } = openPage(), cat = P.Catalog(sandbox.VCL_CATALOG), all = C.Catalogue(cat.entries, null), n = (query) => all.list({ query }).length, subs = (query) => new Set(all.list({ query }).map((e) => e.sub));
    for (const [a, b] of [['couch', 'sofa'], ['refrigerator', 'fridge'], ['tv', 'television'], ['closet', 'wardrobe'], ['refrig', 'fridge']]) assert.ok(n(a) >= n(b) && n(b) > 0, a + ' ' + n(a) + ' / ' + b + ' ' + n(b));
    assert.ok(subs('couch').has('sofas') && subs('refrigerator').has('fridges') && subs('tv').has('televisions')); assert.ok(n('sofas') >= n('sofa'), 'a plural'); assert.equal(n('couch zzz'), 0, 'every word still counts');
    assert.ok(n('sofa|fridge') >= Math.max(n('sofa'), n('fridge')));
  });

  await test('the plan can be read: the names are short, over the pieces, never one over another', () => {
    assert.deepEqual(['Bathtub apt1b 01', 'Sofa 38c l', 'Table coffee 26', 'Chair modern 04', 'Bed queen 03', '07', ''].map(Symbols.short), ['Bathtub', 'Sofa', 'Table coffee', 'Chair modern', 'Bed queen', '07', '']);
    const { V } = openPage(), row = (t, x, area) => ({ rows: [t], x, y: 100, area, first: 0 });
    assert.deepEqual(plain(V.drawNames([row('Chair', 104, 1), row('Table', 100, 4), row('Sofa', 300, 2)])), ['Table', 'Sofa']);
    assert.deepEqual(plain(V.drawNames([row('Chair', 100, 1)], [[80, 90, 120, 110]])), [], 'not over the name of a room');
  });
  await test('the signs on the plan: what is small is over what is large, a rug under everything, and the small pictures follow the same order', () => {
    const { sandbox } = openPage(), P = sandbox.VCLProject, cat = P.Catalog(sandbox.VCL_CATALOG), pick = (sub, test) => cat.entries.find((e) => e.sub === sub && (!test || test(e)));
    const span = (e, k) => e.max[k] - e.min[k], rug = pick('rugs'), table = pick('tables', (e) => span(e, 0) > 1 && Math.abs(e.min[2]) < 0.05), chair = pick('chairs', (e) => Math.abs(e.min[2]) < 0.05), at = (e, id) => ({ id, model: e.models[0], x: 0, y: 3, z: 0, angle: 0, flags: 0 });
    const items = [at(chair, 1), at(table, 2), at(rug, 3)]; assert.deepEqual(Symbols.order(items, (m) => cat.def(m)).map((i) => i.id), [3, 2, 1]);
    const bed = pick('beds'); assert.ok(Symbols.sign(bed, bed.models[0]).length >= 2); const bench = { sub: 'stools', min: [-0.7, -0.2, 0], max: [0.7, 0.2, 0.5] }; assert.equal(Symbols.sign(bench, '')[0].pts.length, 4, 'a long stool is a bench, not an egg');
    const doc = { format: P.FORMAT, version: 1, property: { id: 'free', name: 'T' }, zones: P.blank().zones, floors: P.blank().floors, models: items.map((i) => i.model), items: [[1, 0, 3, 0, 0, 0], [2, 0, 3, 0, 0, 0], [3, 0, 3, 0, 0, 0]] };
    const svg = Library.picture(doc, { defOf: (m) => cat.def(m), symbols: Symbols, colourOf: (e) => ({ rugs: '#111111', tables: '#222222', chairs: '#333333' })[e.sub] }); assert.ok(svg.indexOf('#111111') < svg.indexOf('#222222') && svg.indexOf('#222222') < svg.indexOf('#333333'));
  });
  await test('a set has its picture: its own pieces, no home round them; a date is the one of this computer', () => {
    const p = openPage(), { P, sandbox, V, byId } = p, c = P.Sets.make(0), cat = P.Catalog(sandbox.VCL_CATALOG), svg = Library.picture(Library.ofComposition(c), { defOf: (m) => cat.def(m), symbols: Symbols });
    assert.ok((svg.match(/<polygon/g) || []).length >= c.items.length); assert.ok(!svg.includes('<circle') && !svg.includes('#46e1d7'));
    for (const m of svg.matchAll(/points="([^"]+)"/g)) for (const q of m[1].split(' ')) { const [x, y] = q.split(',').map(Number); assert.ok(x >= 0 && x <= 320 && y >= 0 && y <= 200, q); }
    const pics = walk(byId.sets).filter((n) => n.tagName === 'IMG'); assert.equal(pics.length, P.Sets.list('Living room').length); assert.ok(pics.every((n) => String(n.attrs.src).startsWith('data:image/svg+xml')));
    V.saveLocal('Night'); V.showProjects(); const now = new Date(), two = (n) => String(n).padStart(2, '0'); assert.ok(body(p).includes('Saved ' + now.getFullYear() + '-' + two(now.getMonth() + 1) + '-' + two(now.getDate()) + ' ' + two(now.getHours()) + ':'), body(p));
  });
  await test('the plan on paper: every piece, partition and room, no name over another, the furniture counted; what is typed cannot become code', () => {
    const p = openPage(), { P, S, V, sandbox, byId } = p, Sheet = sandbox.VCLSheet, cat = P.Catalog(sandbox.VCL_CATALOG), defOf = (m) => cat.def(m); V.load(P.Plans.make('signature', '', true, 'standard'));
    const list = Sheet.list(S.doc, defOf); assert.equal(list.reduce((n, r) => n + r.count, 0), S.doc.items.length); assert.ok(list.some((r) => r.count > 1) && list.every((r) => r.name && /^\d+ × \d+ × \d+$/.test(r.size)));
    const svg = Sheet.drawing(S.doc, { floor: S.doc.floors[0], defOf, rooms: [{ x: 0, y: 3, area: 12, name: '<img src=x onerror=alert(1)>' }] }); assert.ok(!svg.includes('<img') && svg.includes('&lt;img')); assert.ok(!/NaN|undefined/.test(svg));
    assert.ok(svg.includes('11.50 m') && svg.includes('8.50 m')); assert.ok((svg.match(/<polygon/g) || []).length > S.doc.items.length);
    let printed = 0; sandbox.print = () => { printed++; }; byId['btn-print'].onclick(); assert.equal(printed, 1); const text = textOf(byId.sheet); assert.ok(text.includes('VCL Signature Apartment') && text.includes('m²') && text.includes(list[0].name)); assert.ok(p.winListeners.beforeprint, 'Ctrl+P of the browser prints the same sheet');
    const css = file('studio.css'), print = css.slice(css.indexOf('@media print')); assert.ok(print.includes('body > *:not(#sheet) { display: none !important; }'));
  });
  await test('aligning brings the edges on one line, along the walls of the home; a group moves in one piece', () => {
    const E = require(path.join(STUDIO, 'js', 'edit.js')), P = require(path.join(STUDIO, 'js', 'vcl-project.js')), defs = { big: { min: [-1, -0.5, 0], max: [1, 0.5, 1] }, small: { min: [0, 0, 0], max: [0.4, 0.4, 1] } }, defOf = (m) => defs[m];
    const items = [{ id: 1, model: 'big', x: 0, y: 0, z: 0, angle: 0 }, { id: 2, model: 'small', x: 3, y: 2, z: 0, angle: 0 }, { id: 3, model: 'big', x: 5, y: 4, z: 0, angle: 90 }], edges = (out, k, angle) => items.map((i) => { const a = P.rad(angle || 0), c = P.corners(P.footprint(defOf(i.model), Object.assign({}, i, out[i.id]))).map((q) => (k === 'x' ? q[0] * Math.cos(a) + q[1] * Math.sin(a) : -q[0] * Math.sin(a) + q[1] * Math.cos(a))); return [Math.min(...c), Math.max(...c)]; });
    const same = (list) => assert.ok(Math.max(...list) - Math.min(...list) < 0.011, list.join()); for (const angle of [0, 30]) {
      same(edges(E.align(items, 'left', defOf, angle), 'x', angle).map((q) => q[0])); same(edges(E.align(items, 'right', defOf, angle), 'x', angle).map((q) => q[1])); same(edges(E.align(items, 'top', defOf, angle), 'y', angle).map((q) => q[1])); same(edges(E.align(items, 'bottom', defOf, angle), 'y', angle).map((q) => q[0])); same(edges(E.align(items, 'centre_x', defOf, angle), 'x', angle).map((q) => q[0] + q[1])); }
    const g = E.align(items, 'left', defOf, 0, [[2, 3]]); assert.equal(P.r2(g[3].x - g[2].x), 2, 'the group keeps its shape'); assert.deepEqual(E.align(items, 'left', defOf, 0, [[1, 2, 3]]), E.align(items, 'left', defOf, 0)); assert.deepEqual(E.align([items[0]], 'left', defOf, 0), {});
  });
  await test('a name on the plan is never cut; a home never saved is marked; dialogs grow with the size of the text', () => {
    const p = openPage(), { P, V, S, byId } = p, seen = []; V.load(P.Plans.make('signature', '', true, 'standard')); const c = byId.canvas || byId.plan, ctx = c.getContext('2d');
    ctx.measureText = (t) => ({ width: String(t).length * 6 }); const was = ctx.fillText; ctx.fillText = (t) => { seen.push(String(t)); if (was) was(t); }; for (const s of [30, 45, 60, 90, 140]) { S.view.s = s; V.draw(); }
    assert.ok(seen.includes('Table') && seen.length > 20, 'names are drawn'); assert.deepEqual(seen.filter((t) => t.includes('…')), []);
    assert.equal(byId['top-state'].attrs['data-new'], '1'); const css = file('studio.css'); for (const d of ['#dialog {', '#dialog.lib {', '#dialog.wide {', '#dialog.welcome {']) assert.ok(css.slice(css.indexOf('\n' + d)).split('}')[0].includes('var(--ui)'), d);
  });
  await test('without a mouse: Enter goes from piece to piece on the plan, arrows and Enter from card to card in the catalogue', () => {
    const p = openPage(), { P, V, S, byId } = p, plan = byId.plan; V.load(P.Plans.make('studio', '', true, 'standard')); S.sel.clear();
    const press = (key, o) => p.docListeners.keydown(Object.assign({ key, code: key, target: plan, preventDefault: () => {}, stopPropagation: () => {} }, o)), seen = [];
    for (let i = 0; i < S.doc.items.length; i++) { press('Enter'); assert.equal(S.sel.size, 1); seen.push([...S.sel][0]); } assert.equal(new Set(seen).size, S.doc.items.length, 'every piece is reached once'); assert.ok(byId.say.textContent.includes('metres across'));
    press('Enter', { shiftKey: true }); assert.equal([...S.sel][0], seen[seen.length - 2]); press('Enter', { target: byId['btn-save'] }); assert.equal([...S.sel][0], seen[seen.length - 2], 'Enter on a button stays the button\'s');
    const card = byId.entries.children.find((c) => String(c.className).startsWith('entry')), n = S.doc.items.length, hit = (key, t) => card.listeners.keydown({ key, target: t || card, currentTarget: card, preventDefault: () => {}, stopPropagation: () => {} });
    hit('Enter', {}); assert.equal(S.doc.items.length, n, 'a button of the card keeps its Enter'); hit('Enter'); assert.equal(S.doc.items.length, n + 1); assert.ok(card.attrs['aria-label'].includes('centimetres'));
    const html = file('index.html'); assert.ok(/<canvas id="plan" tabindex="0"/.test(html) && /id="say"[^>]*aria-live/.test(html)); byId['btn-help'].onclick(); assert.ok(body(p).includes('Without a mouse'));
  });
  await test('the home fits between the bar of options and its own dimensions', () => {
    const { V, S, P, byId } = openPage(); byId.plan._w = 900; byId.plan._h = 600; byId.options.getBoundingClientRect = () => ({ left: 0, top: 0, width: 300, height: 36 });
    V.load(P.blank('free', 'T', 12, 6, 2.8)); const s = S.view.s, left = 450 + (-6 - S.view.cx) * s, right = 450 + (6 - S.view.cx) * s; assert.ok(left >= 110 && 900 - right >= 60, left + ' ' + right);
  });

  await test('the page: no style written by a script (the server forbids it), the presentation has its own; a script that did not load is said', () => {
    for (const f of fs.readdirSync(path.join(STUDIO, 'js'))) assert.ok(!/createElement\(['"]style['"]\)/.test(file('js/' + f)), f);
    const css = file('studio.css'), html = file('index.html'); for (const s of ['body.cinema #stage { position: fixed', '#cinema { position: fixed']) assert.ok(css.includes(s), s);
    const run = (started) => { const box = { hidden: false }, b = {}, root = { document: { getElementById: (id) => (id === 'not-ready' ? box : b) }, location: { reload: () => { b.again = true; } } }; if (started) root.VCLStudio = { state: { doc: {} } }; new Function('self', file('js/ready.js'))(root); b.onclick(); return [box.hidden, b.again]; };
    assert.deepEqual(run(true), [true, true]); assert.deepEqual(run(false), [false, true]); assert.ok(html.trimEnd().includes('<script src="js/ready.js"></script>\n</body>') || html.includes('<script src="js/ready.js"></script>\r\n</body>'), 'the last script');
    assert.ok(html.includes('id="not-ready"') && !/id="not-ready"[^>]*hidden/.test(html), 'shown unless the last script puts it away');
  });

  await test('a file that is odd is always answered: the game\'s own file, lists too deep, strange names', () => {
    const p = openPage(), { S, P, byId } = p; p.sandbox.document.getElementById('toast');
    p.sandbox.FileReader = function () { this.readAsText = (f) => { this.result = f.text; this.onload(); }; };
    const open = (text) => { byId.toast.textContent = ''; byId.dialog.close(); byId.file.onchange({ target: { files: [{ name: 'a.json', size: 10, text }], value: '' } }); return byId.toast.textContent; };
    const plan = (extra) => Object.assign(plain(P.blank('home.a', 'Home A')), { models: ['prop_a', 'prop_b'], items: [[1, 1, 2, 0, 90, 0], [2, 0, 3, 0.5, 0, 1]] }, extra), deep = '['.repeat(100000) + ']'.repeat(100000);
    // as core/vcl_pack.luau and tools/studio_bridge.py write it
    const packed = Object.assign(plan(), { packed: 1, version: 2, models: 'prop_a,prop_b', items: '1,1,2,0,90,0;2,0,3,0.5,0,1', walls: '-4,3,4,3,0,a', zones: 'interior,0,3,4,3,0,0,2.8', floors: '0,2.8,Level 1', natives: '0x0123456789abcdef,1,2,3,4' });
    assert.ok(open(JSON.stringify({ vcl_studio: { outbox: { 'home.a': packed }, inbox: {} } })).includes('"Home A" loaded'), byId.toast.textContent);
    assert.deepEqual(plain(S.doc.items.map((i) => [i.model, i.x, i.y, i.z, i.angle, i.flags])), [['prop_a', 1, 2, 0, 90, 0], ['prop_b', 0, 3, 0.5, 0, 1]]); assert.equal(S.doc.walls.length, 1); assert.equal(S.doc.natives[0].model, '0x0123456789abcdef'); assert.equal(S.doc.zones[0].hx, 4);
    open(JSON.stringify({ vcl_trial: { on: true }, vcl_studio: { outbox: { 'home.a': packed } }, vcl_studio_trial: { outbox: { t: Object.assign({}, packed, { property: { id: 't', name: 'Trial home' } }) } } })); assert.equal(S.doc.property.name, 'Trial home');
    assert.ok(open(JSON.stringify({ vcl_studio: { outbox: { a: null, b: 5, c: { packed: 1, items: 5 } } } })).includes('no exported home'));
    for (const key of ['finish', 'junk', 'meta', 'floors']) { open(JSON.stringify(plan({ [key]: 0 })).replace('"' + key + '":0', '"' + key + '":' + deep)); assert.ok(byId.toast.textContent || byId.dialog.open, key); }
    open(JSON.stringify(plan({ floors: { a: 1 } }))); assert.ok(byId.toast.textContent || byId.dialog.open, 'floors');
    // no piece has the name of something every JavaScript object knows
    for (const name of ['constructor', '__proto__', 'toString']) { const was = S.doc; assert.equal(P.check(plan({ models: [name, 'prop_b'] })).code, 'bad_model'); open(JSON.stringify(plan({ models: [name, 'prop_b'] }))); assert.ok(byId.toast.textContent || byId.dialog.open, name); assert.equal(S.doc, was); }
    // several at once: the bad one is named, the others are kept
    byId['file-import'].onchange({ target: { files: [{ name: 'bad.json', size: 10, text: JSON.stringify(plan({ finish: 0 })).replace('"finish":0', '"finish":' + deep) }, { name: 'good.json', size: 10, text: JSON.stringify(plan()) }], value: '' } });
    assert.ok(/1 project imported: Home A/.test(byId.toast.textContent) && byId.toast.textContent.includes('bad.json'), byId.toast.textContent);
  });

  if (process.platform === 'win32') await test('the launcher: Python as a .bat file, no Python, one file alone out of the archive', () => {
    const os = require('node:os'), { spawnSync } = require('node:child_process'), top = fs.mkdtempSync(path.join(os.tmpdir(), 'vcl 100% \u00e9 (x86) ')), studio = path.join(top, 'studio'), bin = path.join(top, 'bin'), sys = path.join(process.env.SystemRoot, 'System32');
    try {
      for (const d of [studio, bin, path.join(top, 'tools'), path.join(top, 'alone')]) fs.mkdirSync(d);
      const cmd = file('Start-VCL-Studio.cmd').replace(/^start "" .*$/m, 'echo THE PAGE OPENS'); assert.ok(cmd.includes('THE PAGE OPENS'));
      for (const f of [path.join(studio, 'start.cmd'), path.join(top, 'alone', 'start.cmd')]) fs.writeFileSync(f, cmd);
      for (const f of ['studio/index.html', 'studio/serve.py', 'tools/studio_bridge.py']) fs.writeFileSync(path.join(top, f), '');
      const run = (where, dirs, more) => { const r = spawnSync('cmd.exe', ['/d', '/c', 'start.cmd'].concat(more || []), { cwd: path.join(top, where), input: '', encoding: 'latin1', timeout: 30000, env: { SystemRoot: process.env.SystemRoot, ComSpec: path.join(sys, 'cmd.exe'), PATHEXT: '.COM;.EXE;.BAT;.CMD', PATH: dirs.concat(sys).join(';') } }); return r.stdout + r.stderr; };
      const none = run('studio', []); assert.ok(none.includes('needs Python 3.8 or later') && none.includes('THE PAGE OPENS'), none);
      assert.ok(run('alone', []).includes('Extract the whole archive first'));
      fs.writeFileSync(path.join(bin, 'python.bat'), '@if "%~1"=="-c" exit /b 0\r\n@echo RUNS %*\r\n@exit /b 0\r\n');
      const bat = run('studio', [bin]); assert.ok(bat.includes('RUNS serve.py --open') && !bat.includes('THE PAGE OPENS'), bat);
      assert.ok(run('studio', [bin], ['vcl.json']).includes('RUNS serve.py --open --remember --storage "vcl.json"'));
      fs.writeFileSync(path.join(bin, 'python.bat'), '@exit /b 1\r\n'); assert.ok(run('studio', [bin]).includes('needs Python 3.8 or later'), 'a Python that is too old, or the shop of Windows');
    } finally { fs.rmSync(top, { recursive: true, force: true }); }
  });
  console.log(passed + ' passed, ' + (process.exitCode ? 'some' : 0) + ' failed (the first minute)');
})();
