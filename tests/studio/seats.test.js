// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// Room for the feet in front of a seat, without a browser:  node tests/studio/seats.test.js
'use strict';
const assert = require('node:assert/strict'), path = require('node:path');
const js = path.join(path.dirname(path.dirname(__dirname)), 'studio', 'js');
require(path.join(js, 'seats-data.js'));
const Seats = require(path.join(js, 'seats.js'));

let passed = 0;
function test(name, fn) {
  try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.message)); process.exitCode = 1; }
}
const SOFA = 'prop_am_sofa_07a_3s', ARM = 'prop_am_chair_arm_04a', CORNER = 'prop_am_sofa_38c_l';
const box = (x1, y1, z1, x2, y2, z2) => ({ min: [x1, y1, z1], max: [x2, y2, z2] });
const DEFS = { [SOFA]: box(-1.22, -0.41, 0, 1.22, 0.39, 0.86), [ARM]: box(-0.45, -0.8, 0, 0.45, 0, 0.8), [CORNER]: box(-1.1, -0.9, 0, 1.7, 1.7, 0.8),
  table: box(-0.6, -0.3, 0, 0.6, 0.3, 0.4), rug: box(-2, -1.5, 0, 2, 1.5, 0.02), lamp: box(-0.3, -0.3, 0, 0.3, 0.3, 0.3) };
const defOf = (m) => DEFS[m] || null;
let id = 0;
const it = (model, x, y, angle, z) => ({ id: ++id, model, x, y, z: z || 0, angle: angle || 0 });
const near = (a, b) => assert.ok(Math.abs(a - b) < 1e-6, a + ' is not ' + b);

test('the feet are in front of the seat, whatever the turn of the piece', () => {
  const [[x, y]] = Seats.feet(it(SOFA, 2, 3, 0));
  near(x, 2); near(y, 3 - 0.41 - Seats.FEET);
  const [[u, v]] = Seats.feet(it(SOFA, 2, 3, 90));
  near(u, 2 + 0.41 + Seats.FEET); near(v, 3);
});
test('a table against the knees is told, with its name; the same table further away is not', () => {
  const s = it(SOFA, 0, 0), t = it('table', 0, -1.25);
  const r = Seats.tight({ items: [s, t] }, defOf);
  assert.equal(r.length, 1); assert.equal(r[0].item, s); assert.equal(r[0].by, t); near(r[0].gap, 1.25 - 0.3 - 0.41 - Seats.FEET);
  t.y = -1.4;
  assert.equal(Seats.tight({ items: [s, t] }, defOf).length, 0);
});
test('a rug, a ceiling lamp and another storey are in nobody\'s way', () => {
  const s = it(SOFA, 0, 0);
  assert.equal(Seats.tight({ items: [s, it('rug', 0, -1), it('lamp', 0, -0.8, 0, 2.2), it('table', 0, -1, 0, 3.2)] }, defOf).length, 0);
});
test('a sofa with several places is told only when none is left', () => {
  const s = it(CORNER, 0, 0), places = Seats.feet(s);
  assert.equal(places.length, 3);
  const on = (p) => it('table', p[0], p[1]);
  assert.equal(Seats.tight({ items: [s, on(places[0])] }, defOf).length, 0);
  assert.equal(Seats.tight({ items: [s, ...places.map(on)] }, defOf).length, 1);
});
test('a dining chair under its table is not a seat of this list, nor is an unknown model', () => {
  assert.equal(Seats.feet(it('prop_am_chair_modern_12a', 0, 0)).length, 0);
  assert.equal(Seats.feet(it('nothing', 0, 0)).length, 0);
  assert.equal(Seats.tight({ items: [it('nothing', 0, 0)] }, defOf).length, 0);
});
test('in every furnished plan of the gallery, every sofa and armchair can be used', () => {
  globalThis.window = globalThis;
  require(path.join(js, 'catalog-data.js'));
  const P = require(path.join(js, 'vcl-project.js')), catalog = P.Catalog(globalThis.VCL_CATALOG), def = (m) => catalog.def(m);
  let seats = 0;
  for (const p of P.Plans.list()) for (const density of ['minimal', 'standard', 'detailed']) {
    const doc = P.expand(P.Plans.make(p.id, null, true, density));
    seats += doc.items.filter((i) => Seats.feet(i).length).length;
    assert.deepEqual(Seats.tight(doc, def).map((s) => p.id + ': ' + s.item.model + ' by ' + s.by.model), []);
  }
  assert.ok(seats > 30, seats + ' seats looked at');
});
console.log(passed + ' passed');
