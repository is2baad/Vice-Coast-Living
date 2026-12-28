// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The comfort of the page: text size, panels, hints, tour, shortcuts:  node tests/studio/comfort.test.js
'use strict';
const assert = require('node:assert/strict'), fs = require('node:fs'), path = require('node:path');
const { STUDIO, openPage, click, button, walk, textOf } = require('./page.js');
let passed = 0;
function test(name, fn) { try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.stack || e)); process.exitCode = 1; } }
const same = (a, b, what) => assert.equal(JSON.stringify(a), JSON.stringify(b), what);
// a page whose root element keeps its style, as a real one does
function page(o) {
  const style = {}, props = { setProperty: (k, v) => { style[k] = v; }, removeProperty: (k) => { delete style[k]; }, getPropertyValue: (k) => style[k] || '' }, asked = [];
  const p = openPage(Object.assign({ before: (box) => { box.innerWidth = (o && o.width) || 1920; box.innerHeight = 1080; box.document.documentElement = { style: props, requestFullscreen: () => { asked.push('full'); } }; if (o && o.before) o.before(box); } }, o && o.storage ? { storage: o.storage } : {}));
  return Object.assign(p, { style, asked, C: p.sandbox.VCLComfort });
}
const body = (p) => p.sandbox.document.body, bar = (p, id) => p.byId[id].listeners;

test('the text size is chosen, kept, taken back; it enlarges the text of the plan; a 4K screen starts larger', () => {
  const p = page(), fonts = []; assert.equal(p.style['--ui'], '1'); p.byId.plan._w = 900; p.byId.plan._h = 600; p.byId['text-130'].onclick(); assert.equal(p.style['--ui'], '1.3'); assert.equal(p.read('vcl-studio/comfort').size, 1.3); const ctx = p.byId.plan.getContext('2d'), was = ctx.fillText; ctx.fillText = () => fonts.push(parseFloat(ctx.font)); p.V.showAll(); ctx.fillText = was; assert.ok(fonts.length && Math.min(...fonts) >= 10 * 1.3 - 0.01, Math.min(...fonts) + ' px');
  assert.equal(page({ storage: p.storage }).style['--ui'], '1.3'); p.byId['text-130'].onclick(); assert.equal(p.style['--ui'], '1'); assert.equal(page({ width: 3840 }).style['--ui'], '1.5'); assert.equal(page({ width: 2560 }).style['--ui'], '1');
});
test('the panels are resized by dragging, by the arrow keys, within limits; a double click gives the usual width', () => {
  const p = page(); p.V.comfort.setPanel('left', 300); bar(p, 'size-left').pointerdown({ clientX: 350, pointerId: 1 }); bar(p, 'size-left').pointermove({ clientX: 420 }); assert.equal(p.style['--lw'], '370px'); bar(p, 'size-left').pointerup({}); bar(p, 'size-left').pointermove({ clientX: 900 }); assert.equal(p.style['--lw'], '370px', 'let go');
  p.V.comfort.setPanel('right', 300); bar(p, 'size-right').pointerdown({ clientX: 1000, pointerId: 1 }); bar(p, 'size-right').pointermove({ clientX: 950 }); assert.equal(p.style['--rw'], '350px', 'the other way'); bar(p, 'size-right').pointermove({ clientX: -5000 }); assert.equal(p.style['--rw'], '620px'); bar(p, 'size-right').pointerup({}); bar(p, 'size-left').keydown({ key: 'ArrowRight', preventDefault() {}, stopPropagation() {} }); assert.equal(p.style['--lw'], '390px');
  assert.equal(page({ storage: p.storage }).style['--lw'], '390px'); bar(p, 'size-left').dblclick(); assert.equal(p.style['--lw'], undefined);
});
test('compact page, hints and full screen; a damaged setting in the browser is harmless', () => {
  const p = page(); p.byId['opt-compact'].onchange({ target: { checked: true } }); assert.ok(body(p).classList.contains('compact')); assert.ok(body(page({ storage: p.storage })).classList.contains('compact')); p.byId['btn-full'].onclick(); same(p.asked, ['full']);
  p.byId['opt-hints'].onchange({ target: { checked: false } }); p.V.showAll(); assert.equal(p.byId['st-hint'].textContent, ''); same(p.C.read({ size: 7, left: 'x', right: 99999, compact: 'yes' }), { size: null, compact: false, hints: true, tour: false, left: null, right: 620 }); p.storage.set('vcl-studio/comfort', '"broken"'); assert.equal(page({ storage: p.storage }).style['--ui'], '1');
});
test('the hint says what can be done now', () => {
  const p = page(), { V, S, P, key, byId } = p, hint = () => byId['st-hint'].textContent, sofa = 'prop_am_sofa_07a_3s'; V.load(P.blank('free', 'T', 8, 6, 2.8)); assert.ok(hint().includes('from the catalogue')); key('b'); assert.ok(hint().includes('draw a partition')); key('n'); assert.ok(hint().includes('outer wall')); key('v'); V.place(sofa, 0, 3); assert.ok(hint().includes('copy right beside')); key('k'); assert.ok(hint().includes('locked')); key('k'); V.setMode('air'); assert.ok(hint().includes('Pull an arrow')); key('Escape'); assert.ok(hint().includes('Drag to turn')); V.setMode('walk'); assert.ok(hint().includes('WASD')); V.setMode('2d'); assert.ok(hint().includes('? lists')); assert.equal(S.mode, '2d');
});
test('the welcome, then the tour: only on a first visit, step by step, skipped for good, started again from Help', () => {
  // the welcome comes first and offers the tour: the two never open over each other
  const waits = [], before = (box) => { box.setTimeout = (f, ms) => { waits.push([f, ms]); return 0; }; }, p = page({ before }), go = () => waits.filter((w) => w[1] === 300).forEach((w) => w[0]()); assert.equal(waits.filter((w) => w[1] === 900).length, 0, 'the tour waits to be asked'); go(); assert.ok(p.byId.dialog.open && textOf(p.byId['dialog-body']).includes('Welcome to VCL Studio')); assert.ok(!p.byId['tour-title'], 'no tour under it'); click(button(p.byId['dialog-buttons'], 'Take the tour')); assert.equal(p.byId.dialog.open, false); assert.equal(p.byId.tour.hidden, false); assert.equal(p.byId['tour-title'].textContent, p.C.TOUR[0].title); p.byId['tour-next'].onclick(); assert.equal(p.V.comfort.tourStep(), 1); p.byId['tour-back'].onclick(); assert.equal(p.V.comfort.tourStep(), 0); p.byId['tour-skip'].onclick(); assert.equal(p.byId.tour.hidden, true); assert.equal(p.byId['tour-ring'].hidden, true); assert.equal(p.read('vcl-studio/comfort').tour, true, 'remembered');
  waits.length = 0; const again = page({ before, storage: p.storage }); assert.equal(waits.filter((w) => w[1] === 900 || w[1] === 300).length, 0, 'not a second time'); again.key('?'); click(button(again.byId['dialog-body'], 'Tour of the Studio')); assert.equal(again.byId.tour.hidden, false); for (let i = 0; i < p.C.TOUR.length; i++) again.byId['tour-next'].onclick(); assert.equal(again.byId.tour.hidden, true);
  // who already has projects is not a first visitor
  waits.length = 0; page({ before, storage: new Map([['vcl-studio/projects', '{"A":{}}']]) }); assert.equal(waits.filter((w) => w[1] === 900 || w[1] === 300).length, 0);
  const html = fs.readFileSync(path.join(STUDIO, 'index.html'), 'utf8'); for (const s of p.C.TOUR) assert.ok(html.includes('id="' + (s.near || s.at) + '"') && html.includes('id="' + s.at + '"'), s.at);
});
test('the list of shortcuts: "?" opens it, and every key the editor listens to is in it', () => {
  const p = page(); p.key('?'); const text = textOf(p.byId['dialog-body']); assert.ok(p.byId.dialog.open); const src = fs.readFileSync(path.join(STUDIO, 'js', 'app.js'), 'utf8'), keys = [...new Set([...src.matchAll(/if \((ctrl && )?(?:\(?)k === '([a-z])'/g)].map((m) => (m[1] ? 'Ctrl+' : '') + m[2].toUpperCase()))]; assert.ok(keys.length > 12, keys.join());
  const listed = [].concat(...p.C.SHORTCUTS.map((s) => s[1].map((r) => r[0]))).join(' / '); for (const k of keys) assert.ok(new RegExp('(^|[ /])(3D: )?' + k.replace('+', '\\+') + '($|[ /])').test(listed), k + ' is not in the list'); for (const w of ['mirror', 'lock or unlock', 'type an angle', 'window']) assert.ok(text.includes(w), w);
});
test('the marker of the rail has a place for every tool, on the ordinary and on the compact page', () => {
  const html = fs.readFileSync(path.join(STUDIO, 'index.html'), 'utf8'), css = fs.readFileSync(path.join(STUDIO, 'studio.css'), 'utf8'), tools = [...html.matchAll(/id="(tool-\w+)"/g)].map((m) => m[1]); assert.ok(tools.length >= 4);
  for (const [prefix, step] of [['\n', 50], ['body.compact ', 38]]) tools.slice(1).forEach((id, i) => assert.ok(css.includes(prefix + '#tools:has(#' + id + '.on) .ind { transform: translateY(' + (i + 1) * step + 'px); }'), id));
});
console.log(passed + ' passed, ' + (process.exitCode ? 'some' : 0) + ' failed (comfort of the page)');
