// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// The mathematics of the 3D manipulator, without a browser:  node tests/studio/gizmo.test.js
'use strict';
const assert = require('node:assert/strict');
const path = require('node:path');
const JS = path.join(path.dirname(path.dirname(__dirname)), 'studio', 'js');
const P = require(path.join(JS, 'vcl-project.js')), G = require(path.join(JS, 'gizmo.js'));

let passed = 0;
function test(name, fn) {
  try { fn(); passed++; } catch (e) { console.error('FAIL ' + name + '\n     ' + (e && e.message)); process.exitCode = 1; }
}
const near = (a, b, tol, what) => assert.ok(Math.abs(a - b) <= (tol || 1e-9), (what || '') + ' ' + a + ' is not ' + b);
// the ray from an eye through a point
const look = (eye, at) => ({ o: eye, d: G.unit([at[0] - eye[0], at[1] - eye[1], at[2] - eye[2]]) });
const EYE = [6, -8, 7];
const BOX = (w, d, h, z0) => ({ min: [-w / 2, -d / 2, z0 || 0], max: [w / 2, d / 2, (z0 || 0) + h] });
// "corner": a model whose origin is a corner of its box, as many models of the game are
const DEFS = { sofa: BOX(2, 0.9, 0.8), table: BOX(1.2, 0.8, 0.75), vase: BOX(0.2, 0.2, 0.3), lamp: BOX(0.6, 0.6, 0.3, 2.3), corner: { min: [0, 0, 0], max: [1, 0.5, 0.6] } };
const defOf = (m) => DEFS[m] || null;
let id = 0;
const item = (model, x, y, angle, z) => ({ id: ++id, model, x, y, z: z || 0, angle: angle || 0, flags: 0 });
const home = () => P.expand(P.blank('free.g', 'G', 8, 6, 2.8));           // x -4..4, y 0..6
const moved = (items, ch) => items.map((it) => Object.assign({}, it, ch[it.id]));
const wall = (x1, y1, x2, y2, openings) => ({ id: ++id, x1, y1, x2, y2, z: 0, style: 'a', openings: openings || [] });

test('ray to axis: the point aimed at on an arrow is found, on every axis', () => {
  const o = [1, 2, 0.5];
  for (const [d, t] of [[[1, 0, 0], 1.7], [[0, 1, 0], -0.8], [[0, 0, 1], 2.2], [G.unit([1, 1, 0]), 0.9]]) {
    near(G.rayAxis(look(EYE, [o[0] + d[0] * t, o[1] + d[1] * t, o[2] + d[2] * t]), o, d), t, 1e-9);
  }
  assert.equal(G.rayAxis({ o: [0, 0, 5], d: [0, 0, -1] }, [0, 0, 0], [0, 0, 1]), null, 'looking along the axis');
  assert.equal(G.rayAxis({ o: [0, -5, 0], d: [0, -1, 0] }, [0, 0, 0], [1, 0, 0]), null, 'the axis is behind the eye');
});

test('ray to plane and ray to ring angle, with the cases that have no answer', () => {
  const p = G.rayPlane(look(EYE, [2, 3, 1]), [0, 0, 1], [0, 0, 1]);
  near(p[0], 2, 1e-9); near(p[1], 3, 1e-9); near(p[2], 1, 1e-9);
  assert.equal(G.rayPlane({ o: [0, 0, 2], d: [1, 0, 0] }, [0, 0, 0], [0, 0, 1]), null, 'parallel');
  assert.equal(G.rayPlane({ o: [0, 0, 2], d: [0, 0, 1] }, [0, 0, 0], [0, 0, 1]), null, 'behind the eye');
  near(G.rayRing(look(EYE, [1 + 1, 2 + 1, 0]), [1, 2, 0]), 45, 1e-9);
  near(G.rayRing(look(EYE, [1 - 1, 2, 0]), [1, 2, 0]), 180, 1e-9);
  assert.equal(G.rayRing({ o: [1, 2, 9], d: [0, 0, -1] }, [1, 2, 0]), null, 'at the very centre');
});

test('steps: a value falls on a multiple of the step, a distance is one, step 0 is free', () => {
  near(1.03 + G.snapMove(0.31, 0.25, 1.03), 1.25, 1e-9);
  near(G.snapMove(0.31, 0.25), 0.25, 1e-9);
  near(G.snapMove(0.318, 0), 0.318);
  near(G.turnBetween(350, 10), 20); near(G.turnBetween(10, 350), -20); near(G.turnBetween(0, 180), 180); near(G.turnBetween(0, 540), 180);
});

test('picking: each handle is found where it is drawn, turned or not, and nothing elsewhere', () => {
  for (const angle of [0, 30]) {
    const g = { origin: [1, 2, 0.4], angle, size: 1.5 }, ax = G.axesOf(angle);
    const at = (u, v, w) => [0, 1, 2].map((k) => g.origin[k] + (ax.x[k] * u + ax.y[k] * v + ax.z[k] * w) * g.size);
    assert.equal(G.pick(look(EYE, at(0.8, 0, 0)), g), 'x'); assert.equal(G.pick(look(EYE, at(0, 0.8, 0)), g), 'y');
    assert.equal(G.pick(look(EYE, at(0, 0, 0.9)), g), 'z'); assert.equal(G.pick(look(EYE, at(0.38, 0.38, 0)), g), 'xy');
    for (const a of [100, 200, 300]) assert.equal(G.pick(look(EYE, at(Math.cos(P.rad(a)) * G.SHAPE.ring, Math.sin(P.rad(a)) * G.SHAPE.ring, 0)), g), 'ring', 'ring at ' + a);
    assert.equal(G.pick(look(EYE, at(-0.6, -0.6, 0)), g), null, 'inside the ring, between the arrows: free for the camera');
    assert.equal(G.pick(look(EYE, at(3, 0, 0)), g), null);
  }
  // from straight above, the vertical arrow is a dot: it is not offered
  assert.notEqual(G.pick({ o: [1, 2, 20], d: [0, 0, -1] }, { origin: [1, 2, 0], angle: 0, size: 1 }), 'z');
});

test('drag on an axis: only that value changes, and it falls on the step', () => {
  const it = item('sofa', 1.03, 2, 0), body = G.bodyOf([it], defOf), g = { origin: body.pivot, angle: 0, size: 1 };
  const o = g.origin, st = G.begin('x', look(EYE, [o[0] + 0.7, o[1], o[2]]), g);
  const res = G.drag(st, look(EYE, [o[0] + 0.7 + 0.61, o[1], o[2]]), { step: 0.25, base: { x: it.x, y: it.y, z: 0 } });
  const now = G.apply([it], res, body.pivot)[it.id];
  assert.deepEqual(now, { x: 1.75, y: 2, z: 0, angle: 0 });
  // free: the exact distance, to the centimetre
  const free = G.apply([it], G.drag(st, look(EYE, [o[0] + 0.7 + 0.613, o[1], o[2]]), { step: 0 }), body.pivot)[it.id];
  assert.equal(free.x, 1.64);
  // height: the underside above the floor is what falls on the step
  const up = G.begin('z', look(EYE, [o[0], o[1], o[2] + 0.5]), g);
  const z = G.drag(up, look(EYE, [o[0], o[1], o[2] + 0.5 + 0.98]), { step: 0.1, base: { z: 0.03 } });
  near(0.03 + z.delta[2], 1, 1e-9); assert.equal(z.delta[0], 0);
});

test('drag along the axes of a turned item goes along its own side; the plane handle moves both ways', () => {
  const it = item('sofa', 0, 3, 30), body = G.bodyOf([it], defOf), g = { origin: body.pivot, angle: 30, size: 1 }, ax = G.axesOf(30), o = g.origin;
  const st = G.begin('x', look(EYE, [o[0] + ax.x[0] * 0.5, o[1] + ax.x[1] * 0.5, o[2]]), g);
  const res = G.drag(st, look(EYE, [o[0] + ax.x[0] * 1.53, o[1] + ax.x[1] * 1.53, o[2]]), { step: 0.5, base: { x: 0, y: 3 } });
  near(Math.hypot(res.delta[0], res.delta[1]), 1, 1e-9); near(Math.atan2(res.delta[1], res.delta[0]) * 180 / Math.PI, 30, 1e-6);
  const flat = { origin: body.pivot, angle: 0, size: 1 }, xy = G.begin('xy', look(EYE, [o[0] + 0.4, o[1] + 0.4, o[2]]), flat);
  const both = G.drag(xy, look(EYE, [o[0] + 0.4 + 1.02, o[1] + 0.4 - 0.52, o[2]]), { step: 0.05, base: { x: 0, y: 3 } });
  near(both.delta[0], 1, 1e-9); near(both.delta[1], -0.5, 1e-9); assert.equal(both.delta[2], 0);
});

test('ring: the angle follows the pointer through 180 degrees and more, on the step of the turn', () => {
  const it = item('sofa', 0, 3, 10), body = G.bodyOf([it], defOf), g = { origin: body.pivot, angle: 0, size: 1 }, o = g.origin;
  const at = (a) => look(EYE, [o[0] + Math.cos(P.rad(a)) * 1.2, o[1] + Math.sin(P.rad(a)) * 1.2, o[2]]);
  const st = G.begin('ring', at(20), g);
  let res = null;
  for (let a = 30; a <= 20 + 200; a += 10) res = G.drag(st, at(a), { turn: 15, base: { angle: 10 } });
  assert.equal(P.angle360(10 + res.turn), 210, 'the angle of the piece is a multiple of 15');
  assert.equal(G.apply([it], res, body.pivot)[it.id].angle, 210);
  for (let a = 220; a >= 20; a -= 10) res = G.drag(st, at(a), { turn: 0 });
  near(res.turn, 0, 1e-9, 'back where it began');
});

test('one item turns in place, even when its origin is a corner; a group turns about its middle and keeps its shape', () => {
  const c = item('corner', 1, 1, 0), b0 = P.footprint(defOf('corner'), c), after = moved([c], G.turn([c], G.bodyOf([c], defOf).pivot, 90))[0], b1 = P.footprint(defOf('corner'), after);
  near(b1.x, b0.x, 0.006); near(b1.y, b0.y, 0.006); assert.equal(after.angle, 90);
  const list = [item('sofa', -1, 2, 0), item('table', 1, 2, 0), item('vase', 1, 2.1, 45, 0.75)], body = G.bodyOf(list, defOf);
  const t = moved(list, G.turn(list, body.pivot, 90)), d = (p, q) => Math.hypot(p.x - q.x, p.y - q.y);
  near(d(t[0], t[1]), d(list[0], list[1]), 0.015); near(d(t[1], t[2]), d(list[1], list[2]), 0.015);
  assert.equal(t[2].angle, 135); assert.equal(t[2].z, 0.75, 'heights are kept');
  const back = G.bodyOf(t, defOf).pivot;
  near(back[0], body.pivot[0], 0.011); near(back[1], body.pivot[1], 0.011);
});

test('a group moves as one: the pieces keep their places to each other to the centimetre', () => {
  const list = [item('sofa', -1.03, 2.11, 12), item('vase', 0.47, 2.36, 0, 0.75)], t = moved(list, G.shift(list, [0.3333, -0.6666, 0.123]));
  near(t[1].x - t[0].x, 1.5, 1e-9); near(t[1].y - t[0].y, 0.25, 1e-9); near(t[1].z - t[0].z, 0.75, 1e-9);
});

test('typed figures: one item gets its own values, a group its middle, its height and a turn', () => {
  const it = item('sofa', 1, 2, 350), z = 0;
  assert.deepEqual(G.readout([it], defOf, z), { x: 1, y: 2, height: 0, angle: 350, one: true });
  assert.equal(G.typed([it], defOf, z, 'x', 1.5)[it.id].x, 1.5);
  assert.equal(G.typed([it], defOf, z, 'height', 0.4)[it.id].z, 0.4);
  assert.equal(G.typed([it], defOf, z, 'angle', 20)[it.id].angle, 20);
  assert.deepEqual(G.typed([it], defOf, z, 'x', 1), {}, 'the same value changes nothing');
  assert.deepEqual(G.typed([it], defOf, z, 'x', NaN), {});
  const list = [item('vase', 0, 1), item('vase', 2, 1)], r = G.readout(list, defOf, z);
  assert.deepEqual([r.x, r.y, r.angle, r.one], [1, 1, 0, false]);
  const t = moved(list, G.typed(list, defOf, z, 'x', 3)); assert.deepEqual(t.map((i) => i.x), [2, 4]);
  const q = moved(list, G.typed(list, defOf, z, 'angle', 90)); assert.deepEqual(q.map((i) => [i.x, i.y, i.angle]), [[1, 0, 90], [1, 2, 90]]);
});

test('to the floor: the selection comes down as one, what stands on a table stays on it', () => {
  const list = [item('table', 0, 2, 0, 1), item('vase', 0, 2, 0, 1.75)], t = moved(list, G.toFloor(list, defOf, 0));
  assert.deepEqual(t.map((i) => i.z), [0, 0.75]);
  const hung = item('lamp', 0, 2);                                            // its box starts 2.3 m above its origin
  assert.equal(G.toFloor([hung], defOf, 0)[hung.id].z, -2.3);
});

test('against the nearest wall: squared with it, touching it, and never through it', () => {
  const d = home(), it = item('sofa', 0.5, 5.1, 8);
  d.items.push(it);
  const r = G.againstWall([it], d, defOf, d.floors[0]), t = moved([it], r.changes)[0], b = P.footprint(defOf('sofa'), t);
  assert.equal(r.kind, 'home'); assert.equal(t.angle, 0); near(b.y + b.hy, 6, 0.006); near(b.x, 0.5, 0.006);
  // a side wall takes the piece turned as it is (a quarter turn off is square already)
  const s = item('sofa', -3.2, 3, 90), k = moved([s], G.againstWall([s], d, defOf, d.floors[0]).changes)[0];
  assert.equal(k.angle, 90); near(k.x, -3.55, 0.006); assert.equal(k.y, 3);
  // a piece half through the wall is brought back inside
  const o = item('sofa', 0, 5.9, 0); near(moved([o], G.againstWall([o], d, defOf, d.floors[0]).changes)[0].y, 5.55, 0.006);
});

test('against a partition: its face, on the side where the piece is, and not in front of an opening', () => {
  const d = home();
  d.walls.push(wall(-4, 3, 4, 3, [{ at: 3, width: 2 }]));
  const it = item('table', -2.5, 2.2, 0), r = G.againstWall([it], d, defOf, d.floors[0]), t = moved([it], r.changes)[0];
  assert.equal(r.kind, 'partition'); near(t.y + 0.4, 3 - P.WALL.THICK / 2, 0.006);
  const above = item('table', -2.5, 3.9, 0); near(moved([above], G.againstWall([above], d, defOf, d.floors[0]).changes)[0].y - 0.4, 3 + P.WALL.THICK / 2, 0.006);
  const front = item('table', 0, 2.2, 0);
  assert.equal(G.againstWall([front], d, defOf, d.floors[0]).kind, 'home', 'the opening is no wall');
});

test('two zones that join make no wall where they meet', () => {
  const d = home();
  d.zones.push({ kind: 'interior', x: 0, y: 7, hx: 1.5, hy: 1.2, angle: 0, zmin: 0, zmax: 2.8 });
  const it = item('vase', 0, 5.5), r = G.againstWall([it], d, defOf, d.floors[0]), t = moved([it], r.changes)[0];
  assert.ok(Math.abs(t.y + 0.1 - 6) > 0.05, 'not stopped at the join of the zones');
  const side = item('vase', 3, 5.5); near(moved([side], G.againstWall([side], d, defOf, d.floors[0]).changes)[0].y, 5.9, 0.006);
});

test('on top: the highest thing under the middle of the selection, never itself nor a ceiling lamp', () => {
  const d = home(), table = item('table', 1, 2, 30), v = item('vase', 1.1, 2.1), lamp = item('lamp', 1, 2);
  d.items.push(table, lamp, v);
  const r = G.onTop([v], d, defOf, d.floors[0]);
  assert.equal(r.id, table.id); assert.equal(r.changes[v.id].z, 0.75);
  const far = item('vase', -3, 5); d.items.push(far);
  assert.equal(G.onTop([far], d, defOf, d.floors[0]), null);
  assert.equal(G.onTop([], d, defOf, d.floors[0]), null);
});

console.log(passed + ' passed' + (process.exitCode ? ', some FAILED' : ', 0 failed') + ' (3D manipulator)');
