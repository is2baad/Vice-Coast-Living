// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// Auto Design in the page: the wishes, the homes proposed, what is kept, opening one:  node tests/studio/autodesign_ui.test.js
'use strict';
const assert = require('node:assert/strict');
const { openPage, click, button, change, having, walk, textOf } = require('./page.js');
let passed = 0;
function test(name, fn) { try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; } }

const waits = [], page = openPage({ before: (box) => { box.setTimeout = (f, ms) => { waits.push([f, ms]); return waits.length; }; } }), { V, S, byId } = page, body = page.sandbox.document.getElementById('dialog-body'), out = () => having(body, 'ad-out')[0], AD = page.sandbox.VCLAutodesign;
const settle = () => { const w = waits.splice(0).filter((x) => x[1] === 30); w.forEach((x) => x[0]()); return w.length; };
const field = (label) => walk(having(body, 'ad-field').find((f) => f.children[0].textContent === label)).find((n) => n.tagName === 'INPUT' || n.tagName === 'SELECT'), cards = () => having(out(), 'pcard'), json = (v) => JSON.stringify(v);
const open = () => { byId['btn-new'].onclick(); click(button(body, 'Auto Design')); };

test('the modules add to VCLStudio, the page does not wipe them', () => { assert.equal(V.autodesign, AD); assert.equal(V.levels, page.sandbox.VCLLevels); assert.ok(V.state && V.load); });
test('from "New apartment": the wishes, "Designing…" first, then cards, prices said to be estimates, a table side by side', () => {
  open(); assert.ok(textOf(body).includes('estimates of the Studio')); assert.ok(textOf(out()).includes('then "Design"')); change(field('Width (m)'), '10'); change(field('Depth (m)'), '8'); change(field('Bedrooms'), '1');
  click(button(body, 'Design')); assert.ok(textOf(out()).includes('Designing…')); assert.equal(cards().length, 0, 'nothing is worked out before the page could draw that'); assert.equal(settle(), 1);
  const want = AD.generate({ width: 10, depth: 8, bedrooms: 1, bathrooms: 1, kitchen: 'open', style: 'modern', density: 'standard', seed: 1, count: 4 }); assert.ok(want.ok && want.proposals.length > 1); assert.equal(cards().length, want.proposals.length); assert.ok(textOf(cards()[0]).includes(want.proposals[0].title));
  const table = having(out(), 'ad-table')[0], c = AD.compare(want.proposals); assert.equal(table.children[0].children.length, want.proposals.length + 1); assert.ok(textOf(table).includes('Bedroom') && textOf(table).includes('Longest walk') && textOf(table).includes('Total (estimate)')); assert.ok(having(table, 'best').length >= 3); assert.ok(!textOf(table).includes('[object')); assert.ok(textOf(table).includes('' + c.weight[0]) || typeof c.weight[0] === 'object');
});
test('the wish for windows: none, some or many, and it reaches the design', () => {
  const make = AD.generate, asked = []; AD.generate = (q) => { asked.push(q.windows); return make(q); }; assert.equal(field('Windows').value, 'some');
  for (const v of ['none', 'many', 'some']) { change(field('Windows'), v); click(button(body, 'Design')); settle(); } AD.generate = make; assert.deepEqual(asked, ['none', 'many', 'some']);
});
test('a wish that cannot be met says why, and the last homes come back', () => {
  const before = cards().length; change(field('Width (m)'), '4'); change(field('Depth (m)'), '4'); change(field('Bedrooms'), '4'); click(button(body, 'Design')); settle(); const why = AD.generate({ width: 4, depth: 4, bedrooms: 4 }).problem; assert.ok(textOf(out()).includes(why.slice(0, 40)), textOf(out())); assert.equal(cards().length, 0); click(button(out(), 'Back to the last homes')); assert.equal(cards().length, before);
  change(field('Bedrooms'), '1'); change(field('Size'), 'surface'); assert.equal(field('Surface (m²)').value, 80); change(field('Surface (m²)'), '60'); change(field('Budget ($)'), '1000'); click(button(body, 'Design')); settle(); assert.ok(textOf(out()).includes('over the budget')); change(field('Budget ($)'), ''); click(button(body, 'Design')); click(button(body, 'Design')); assert.equal(settle(), 2); assert.ok(cards().length > 0);
});
test('Regenerate keeps what is ticked; Other ideas gives other homes; Open loads the one chosen', () => {
  change(field('Size'), 'size'); change(field('Width (m)'), '10'); change(field('Depth (m)'), '8'); click(button(body, 'Design')); settle(); const p = AD.generate({ width: 10, depth: 8, bedrooms: 1, seed: 1, count: 4 }).proposals[0];
  const real = AD.regenerate, asked = []; AD.regenerate = (...a) => { asked.push(a); return real(...a); }; const box = (label) => walk(having(cards()[0], 'ad-lock').find((l) => textOf(l) === label)).find((n) => n.tagName === 'INPUT'); for (const r of p.rooms) assert.ok(box(r.name), r.name);
  box('Partitions').checked = true; box(p.rooms[0].name).checked = true; click(button(cards()[0], 'Regenerate')); settle(); AD.regenerate = real; assert.equal(asked.length, 1); assert.equal(json(asked[0][1].lock), json(['layout', p.rooms[0].name])); assert.ok(asked[0][1].seed > 1); assert.equal(asked[0][0].id, p.id);
  if (!cards().length) click(button(out(), 'Back to the last homes')); const shown = () => cards().map((c) => walk(c).find((n) => n.tagName === 'IMG').attrs.src || walk(c).find((n) => n.tagName === 'IMG').src).join(), one = shown(); click(button(out(), 'Other ideas')); settle(); if (cards().length) assert.notEqual(shown(), one);
  // from the same wishes: the next seed, and homes told apart by their number
  click(button(body, 'Design')); settle(); const make = AD.generate, seeds = []; AD.generate = (q) => { seeds.push(q.seed); return make(q); }; click(button(out(), 'Other ideas')); settle(); click(button(out(), 'Other ideas')); settle(); AD.generate = make; assert.deepEqual(seeds, [2, 3]); cards().forEach((c, i) => assert.ok(textOf(c).includes((i + 1) + ' · ')));
  change(field('Bedrooms'), '2'); click(button(body, 'Design')); settle(); const list = AD.generate({ width: 10, depth: 8, bedrooms: 2, seed: 1, count: 4 }).proposals, last = list.length - 1; S.dirty = false; click(button(cards()[last], 'Open')); assert.equal(byId.dialog.open, false); assert.equal(S.doc.items.length, list[last].project.items.length); assert.equal(S.doc.walls.length, list[last].project.walls.length); assert.equal(page.P.check(page.P.pack(S.doc)).ok, true);
  open(); assert.equal(cards().length, list.length, 'the homes proposed last are still there'); byId['btn-auto'].onclick(); assert.equal(cards().length, list.length, 'the Project menu leads there too');
});
console.log(passed + ' passed, ' + (process.exitCode ? 'some' : 0) + ' failed (auto design in the page)');
