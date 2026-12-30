// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The furnished homes of the gallery, read as a visitor would: doors that open wide, a screen that faces a seat, chairs at
// a table, light in every corner, curtains that hang at a window or behind a bed, not the same lamp all over, and a
// weight and a size in the save that the game holds. Run: node tests/studio/plans.test.js
'use strict';
const assert = require('node:assert/strict'), path = require('path'), js = process.env.VCL_STUDIO_JS || path.join(path.dirname(path.dirname(__dirname)), 'studio', 'js');
globalThis.window = globalThis;
const P = require(path.join(js, 'vcl-project.js'));
for (const f of ['catalog-data.js', 'premium-data.js', 'finishes-data.js']) require(path.join(js, f));
const Doors = require(path.join(js, 'doors.js')), Light = require(path.join(js, 'lighting.js'));
const cat = P.Catalog(globalThis.VCL_CATALOG), def = (m) => cat.def(m), F = globalThis.VCL_FINISHES;
let passed = 0;
function test(name, fn) { try { fn(); passed++; } catch (e) { process.exitCode = 1; console.log('FAILED ' + name + '\n  ' + (e.stack || e)); } }

const LEVELS = ['minimal', 'standard', 'detailed'];
const homes = P.Plans.list().flatMap((p) => LEVELS.map((level) => { const doc = P.expand(JSON.parse(JSON.stringify(P.Plans.make(p.id, '', true, level)))); return { id: p.id, level, doc, w: p.width, d: p.depth, say: p.id + ' ' + level }; }));
const front = (it) => { const a = it.angle * Math.PI / 180; return [Math.sin(a), -Math.cos(a)]; };
const cuts = (ax, ay, bx, by, w) => {
  const side = (p, q, r) => (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0]), a = [ax, ay], b = [bx, by], L = P.wallLength(w), ux = (w.x2 - w.x1) / L, uy = (w.y2 - w.y1) / L;
  return P.wallRuns(w).some(([p, q]) => { const c = [w.x1 + ux * p, w.y1 + uy * p], d = [w.x1 + ux * q, w.y1 + uy * q]; return side(a, b, c) * side(a, b, d) < 0 && side(c, d, a) * side(c, d, b) < 0; });
};

test('every inner door opens wide on the side it swings to', () => {
  const bad = [];
  for (const h of homes) for (const e of Doors.all(h.doc, def)) for (const side of e.d.sides || []) {
    const deg = e.d.slides ? 90 : e.d.free[side] * 180 / Math.PI;
    if (deg < 75) bad.push(h.say + ' ' + (h.doc.walls.indexOf(e.wall) + 1) + '.' + (e.index + 1) + ' ' + side + ' ' + deg.toFixed(0));
  }
  assert.deepEqual(bad, []);
});

test('a screen faces a seat or a bed, with no partition between them', () => {
  const bad = []; let seen = 0;
  for (const h of homes) for (const t of h.doc.items.filter((i) => /_tv_\d/.test(i.model))) {
    const [fx, fy] = front(t); seen++;
    const ok = h.doc.items.filter((i) => /sofa|_bed_|chair_arm|chair_modern_(19|38)/.test(i.model)).some((c) => {
      const b = P.footprint(def(c.model), c), dx = b.x - t.x, dy = b.y - t.y, r = Math.hypot(dx, dy), [sx, sy] = front(c);
      return r > 1 && r < 7 && (dx * fx + dy * fy) / r > 0.75 && (/_bed_/.test(c.model) || -(sx * dx + sy * dy) / r > 0.2) && !h.doc.walls.some((w) => cuts(t.x + fx * 0.2, t.y + fy * 0.2, b.x, b.y, w));
    });
    if (!ok) bad.push(h.say + ' ' + t.model);
  }
  assert.ok(seen > 20); assert.deepEqual(bad, []);
});

test('every place of a sofa has room for the feet: no table against the knees', () => {
  require(path.join(js, 'seats-data.js'));
  const Seats = require(path.join(js, 'seats.js')), bad = []; let places = 0;
  for (const h of homes) for (const s of h.doc.items) Seats.feet(s).forEach(([x, y], n) => {
    places++;
    for (const o of h.doc.items) {
      const b = P.footprint(def(o.model), o), c = Math.cos(b.a), k = Math.sin(b.a), dx = x - b.x, dy = y - b.y;
      if (o === s || b.zmax < s.z + 0.08 || b.zmin > s.z + 0.6) continue;
      const gap = Math.hypot(Math.max(0, Math.abs(dx * c + dy * k) - b.hx), Math.max(0, Math.abs(dy * c - dx * k) - b.hy));
      if (gap < Seats.ROOM - 1e-6) bad.push(h.say + ': ' + s.model + ' place ' + (n + 1) + ', ' + o.model + ' at ' + gap.toFixed(2) + ' m');
    }
  });
  assert.ok(places > 60, String(places)); assert.deepEqual(bad, []);
});

test('a curtain hangs at a window, or behind the head of a bed', () => {
  const bad = [];
  for (const h of homes) {
    const wins = P.Windows.parse(h.doc.finish.windows).list.map((q) => ({ f: [q.at, 0], b: [q.at, h.d], l: [-h.w / 2, q.at], r: [h.w / 2, q.at] }[q.wall]));
    for (const c of h.doc.items.filter((i) => /curtain/.test(i.model))) {
      const near = (x, y, r) => Math.hypot(x - c.x, y - c.y) < r;
      if (!wins.some((p) => near(p[0], p[1], 1.6)) && !h.doc.items.some((i) => /_bed_/.test(i.model) && near(i.x, i.y, 0.4))) bad.push(h.say + ' ' + c.x + ',' + c.y);
    }
  }
  assert.deepEqual(bad, []);
});

test('no room without light, no corner far from a lamp, no large bedroom with a single one', () => {
  const bad = [];
  for (const h of homes) {
    const row = F.lights.find((l) => l.id === h.doc.finish.light) || F.lights[0], lamps = Light.place(h.w, h.d, h.doc.walls, row, F.lamps, Light.things(h.doc.items)), { rooms, grid } = Light.rooms(h.w, h.d, h.doc.walls);
    for (const r of rooms.filter((q) => q.area >= 1)) {
      const mine = lamps.filter((l) => l.room === r.id); let far = 0;
      for (const k of r.cells) { const i = k % grid.nx, x = (i + 0.5) * grid.cx - h.w / 2, y = ((k - i) / grid.nx + 0.5) * grid.cy; far = Math.max(far, Math.min(...mine.map((l) => Math.hypot(l.x - x, l.y - y)))); }
      if (!mine.length || far > 3.7 || (r.area > 20.5 && mine.length < 2)) bad.push(h.say + ': ' + r.area.toFixed(0) + ' m2, ' + mine.length + ' lamps, ' + far.toFixed(1) + ' m');
    }
  }
  assert.deepEqual(bad, []);
});

test('a room is lit for what stands in it: a bed makes a bedroom, a toilet a bathroom, wherever their backs touch', () => {
  let beds = 0, baths = 0;
  for (const h of homes.filter((q) => q.level === 'standard')) {
    const lamps = Light.place(h.w, h.d, h.doc.walls, F.lights[0], F.lamps, Light.things(h.doc.items)), uses = lamps.map((l) => l.use);
    if (h.doc.items.some((i) => /toilet/.test(i.model))) { baths++; assert.ok(uses.includes('bath'), h.say); }
    if (h.doc.items.some((i) => /_bed_/.test(i.model)) && !['loft', 'minimal', 'starter'].includes(h.id)) { beds++; assert.ok(uses.includes('bedroom'), h.say); }
  }
  assert.ok(beds >= 14 && baths >= 17, beds + ' ' + baths);
});

test('the same lamp twice at most, no piece through a wall, a window or another piece, everything held', () => {
  for (const h of homes) {
    const n = {}; for (const i of h.doc.items) if (/light_(table|floor)/.test(i.model)) n[i.model] = (n[i.model] || 0) + 1;
    assert.ok(Object.values(n).every((k) => k <= 2), h.say + ' ' + JSON.stringify(n));
    const a = P.audit(h.doc, def), read = P.Windows.parse(h.doc.finish.windows), fit = P.Windows.audit(read.list, { w: h.w, d: h.d });
    assert.deepEqual([a.outside.size, a.overlapping.size, a.floating.size], [0, 0, 0], h.say);
    assert.ok(!read.dropped.length && !fit.bad.length, h.say + ' windows');
    assert.deepEqual(P.Windows.covered(fit.good, h.doc.items.filter((i) => !/curtain/.test(i.model)), def, { x0: -h.w / 2, x1: h.w / 2, y0: 0, y1: h.d }, 0), [], h.say);
  }
});

test('the game holds them: objects at once, and the room they take in the save', () => {
  for (const h of homes) {
    const w = P.weight(h.doc), models = [...new Set(h.doc.items.map((i) => i.model))], bytes = 20 + h.doc.items.length * 14 + models.join('').length + models.length;
    // Complete, Signature II is the heaviest home seen working in the game.
    assert.ok(w <= (h.id === 'signature2' && h.level === 'detailed' ? 260 : 253), h.say + ' weighs ' + w);
    assert.ok(bytes < 3600, h.say + ' ' + bytes + ' bytes');
    const small = h.doc.items.filter((i) => { const b = P.footprint(def(i.model), i); return b.hx * b.hy < 0.03; }).length;
    assert.ok(small <= 65, h.say + ': ' + small + ' small objects');
  }
});

test('a home holds all the furniture of its plan: nothing is kept without being shown', () => {
  const bad = [];
  for (const p of P.Plans.list()) for (const level of ['minimal', 'standard', 'detailed']) {
    const doc = P.expand(P.Plans.make(p.id, '', true, level));
    if (doc.items.length > P.roomFor(doc)) bad.push(p.id + ' ' + level + ': ' + doc.items.length + ' pieces, room for ' + P.roomFor(doc));
  }
  assert.deepEqual(bad, []);
});

test('the family apartment is a bright home: daylight on two sides, a pale floor', () => {
  const p = P.Plans.make('family', '', true);
  assert.notEqual(p.finish.floor, 'oak'); assert.ok(P.Windows.parse(p.finish.windows).list.length >= 3);
});

test('the six signature homes are there, each with its own shape', () => {
  const all = P.Plans.list(), want = { ocean_penthouse: 'Ocean Drive Penthouse', coral_villa: 'Coral Bay Villa', downtown_loft: 'Downtown Loft', havana: 'Little Havana Apartment', starter: 'Starter Home', sunset: 'Sunset Residence' };
  for (const id in want) { const p = all.find((q) => q.id === id); assert.ok(p, id); assert.equal(p.name, want[id]); }
  assert.equal(new Set(all.map((p) => p.name)).size, all.length); assert.ok(all.length >= 18);
});

console.log(passed + ' passed' + (process.exitCode ? ', some FAILED' : ', 0 failed') + ' (ready-made homes)');
