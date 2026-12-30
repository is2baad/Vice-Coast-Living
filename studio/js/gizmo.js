// SPDX-FileCopyrightText: 2026 is2baad
// SPDX-License-Identifier: GPL-3.0-or-later
// VCL Studio: the mathematics of the 3D manipulator (arrows, plane handle, ring), and the placing helpers that go
// with it (to the floor, against the nearest wall, on top of what is below).
// No DOM and no three.js here: the same file runs in the browser (window.VCLGizmo) and under Node for the tests.
//
// Everything is in the axes of a project: x to the right, y forward, z up, metres, angles in degrees counted
// counter-clockwise. A ray is { o: [x, y, z], d: [x, y, z] } with d of length 1. Items are never resized: a change
// is only a place and an angle, { id: { x, y, z, angle } }, rounded as the project rounds (centimetres, tenths).
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(require('./vcl-project.js'));
  else root.VCLGizmo = factory(root.VCLProject);
})(typeof self !== 'undefined' ? self : this, function (P) {
  'use strict';

  const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
  const sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
  const along = (o, d, t) => [o[0] + d[0] * t, o[1] + d[1] * t, o[2] + d[2] * t];
  const len = (a) => Math.sqrt(dot(a, a));
  const unit = (a) => { const l = len(a) || 1; return [a[0] / l, a[1] / l, a[2] / l]; };
  const UP = [0, 0, 1];

  // ---- rays ------------------------------------------------------------------------------------------------
  // How far along the axis (from `origin`, direction `dir` of length 1) its nearest point to the ray is. null when
  // the ray runs along the axis (no useful answer) or when that point is behind the eye.
  function rayAxis(ray, origin, dir) {
    const w = sub(ray.o, origin), b = dot(dir, ray.d), k = 1 - b * b;
    if (k < 1e-4) return null;
    const t = (dot(w, dir) - b * dot(w, ray.d)) / k;
    return t * b - dot(w, ray.d) < 0 ? null : t;
  }
  // Where the ray crosses a plane; null when it runs along it or crosses it behind the eye.
  function rayPlane(ray, origin, normal) {
    const k = dot(normal, ray.d);
    if (Math.abs(k) < 1e-4) return null;
    const s = dot(sub(origin, ray.o), normal) / k;
    return s < 0 ? null : along(ray.o, ray.d, s);
  }
  // The direction (degrees, -180..180) in which the ray crosses the horizontal plane of the ring, seen from its
  // centre; null when it does not cross it, or crosses it at the very centre.
  function rayRing(ray, origin) {
    const p = rayPlane(ray, origin, UP);
    if (!p) return null;
    const dx = p[0] - origin[0], dy = p[1] - origin[1];
    return Math.hypot(dx, dy) < 1e-6 ? null : Math.atan2(dy, dx) * 180 / Math.PI;
  }
  // The shortest distance between the ray and the segment a-b.
  function raySegment(ray, a, b) {
    const ab = sub(b, a), l = len(ab);
    if (l < 1e-9) { const s = Math.max(0, dot(sub(a, ray.o), ray.d)); return len(sub(a, along(ray.o, ray.d, s))); }
    const dir = [ab[0] / l, ab[1] / l, ab[2] / l], t = rayAxis(ray, a, dir);
    const at = (v) => { const p = along(a, dir, v), s = Math.max(0, dot(sub(p, ray.o), ray.d)); return len(sub(p, along(ray.o, ray.d, s))); };
    return t === null ? Math.min(at(0), at(l)) : at(Math.max(0, Math.min(l, t)));
  }

  // ---- steps -----------------------------------------------------------------------------------------------
  // The move t made on a value that starts at `base`, so that the result falls on a multiple of `step`
  // (base undefined: the move itself is a multiple). step 0: free.
  function snapMove(t, step, base) {
    if (!(step > 0)) return t;
    if (Math.abs(t) < 1e-6) return 0;                       // not moved: a value off the grid stays where it is
    const b = base === undefined || base === null ? 0 : base;
    return Math.round((b + t) / step) * step - b;
  }
  // A difference of angles brought to -180..180.
  function turnBetween(a, b) { let d = (b - a) % 360; if (d > 180) d -= 360; if (d <= -180) d += 360; return d; }

  // ---- the handles -----------------------------------------------------------------------------------------
  // Sizes as shares of the length of an arrow: the plane handle is a square between the X and Y arrows, the ring
  // goes round them. js/view3d.js draws the same figures.
  const SHAPE = { from: 0.14, plane: [0.26, 0.5], ring: 1.2, tol: 0.075 };
  // The directions of the arrows for a manipulator turned by `angle` degrees.
  function axesOf(angle) {
    const a = P.rad(angle || 0), c = Math.cos(a), s = Math.sin(a);
    return { x: [c, s, 0], y: [-s, c, 0], z: [0, 0, 1] };
  }
  // The handle under the ray: 'x' | 'y' | 'z' | 'xy' | 'ring' | null. g: { origin, angle, size }.
  function pick(ray, g, tolerance) {
    const tol = (tolerance === undefined ? SHAPE.tol : tolerance) * g.size, ax = axesOf(g.angle);
    let best = null, near = tol;
    for (const k of ['x', 'y', 'z']) {
      if ((g.flat && k === 'z') || Math.abs(dot(ax[k], ray.d)) > 0.985) continue;            // seen end-on: it cannot be dragged
      const d = raySegment(ray, along(g.origin, ax[k], SHAPE.from * g.size), along(g.origin, ax[k], g.size));
      if (d < near) { near = d; best = k; }
    }
    if (best) return best;
    const p = rayPlane(ray, g.origin, UP);
    if (p) {
      const v = sub(p, g.origin), u = dot(v, ax.x) / g.size, w = dot(v, ax.y) / g.size, [lo, hi] = SHAPE.plane;
      if (u >= lo && u <= hi && w >= lo && w <= hi) return 'xy';
    }
    const R = SHAPE.ring * g.size, N = 48;
    for (let i = 0; i < N; i++) {
      const at = (n) => { const a = n / N * Math.PI * 2; return [g.origin[0] + Math.cos(a) * R, g.origin[1] + Math.sin(a) * R, g.origin[2]]; };
      if (raySegment(ray, at(i), at(i + 1)) < tol) return 'ring';
    }
    return null;
  }

  // ---- a drag ----------------------------------------------------------------------------------------------
  // begin() when a handle is taken; null when nothing can be done from there. drag() for each move of the pointer:
  // { delta: [dx, dy, dz], turn (degrees) }, or null when the ray gives no answer (nothing should change then).
  // o: { step (metres), turn (degrees), base: { x, y, z, angle } }. base gives the values that must fall on the
  // step; without it (or when the arrows do not follow the axes of the home) the distance itself does.
  function begin(handle, ray, g) {
    const st = { handle, origin: g.origin.slice(), angle: g.angle || 0, axes: axesOf(g.angle), last: 0, total: 0, t0: 0, p0: null };
    if (handle === 'ring') { const a = rayRing(ray, st.origin); if (a === null) return null; st.last = a; return st; }
    if (handle === 'xy') { st.p0 = rayPlane(ray, st.origin, UP); return st.p0 ? st : null; }
    if (!st.axes[handle]) return null;
    st.t0 = rayAxis(ray, st.origin, st.axes[handle]);
    return st.t0 === null ? null : st;
  }
  function drag(st, ray, o) {
    const opt = o || {}, base = opt.base || {}, ax = st.axes;
    const none = [0, 0, 0], square = Math.abs(st.angle % 360) < 1e-9;
    if (st.handle === 'ring') {
      const a = rayRing(ray, st.origin);
      if (a === null) return null;
      st.total += turnBetween(st.last, a); st.last = a;               // several whole turns are possible
      return { delta: none, turn: P.r1(snapMove(st.total, opt.turn, base.angle)) + 0 };
    }
    if (st.handle === 'xy') {
      const p = rayPlane(ray, st.origin, UP);
      if (!p) return null;
      const v = sub(p, st.p0);
      if (square) return { delta: [snapMove(v[0], opt.step, base.x), snapMove(v[1], opt.step, base.y), 0], turn: 0 };
      const u = snapMove(dot(v, ax.x), opt.step), w = snapMove(dot(v, ax.y), opt.step);
      return { delta: [ax.x[0] * u + ax.y[0] * w, ax.x[1] * u + ax.y[1] * w, 0], turn: 0 };
    }
    const t = rayAxis(ray, st.origin, ax[st.handle]);
    if (t === null) return null;
    const m = snapMove(t - st.t0, opt.step, st.handle === 'z' ? base.z : (square ? base[st.handle] : undefined));
    return { delta: [ax[st.handle][0] * m, ax[st.handle][1] * m, ax[st.handle][2] * m], turn: 0 };
  }

  // ---- the selection as one body ---------------------------------------------------------------------------
  // The box of a selection: its middle (pivot), its underside and its top. One item: the middle of its own box, so
  // that it turns in place; several: the middle of the room they take. angle: the one of the lead item.
  function bodyOf(items, defOf, lead) {
    if (!items.length) return null;
    const boxes = items.map((it) => P.footprint(defOf(it.model), it));
    const pts = [].concat(...boxes.map(P.corners)), xs = pts.map((p) => p[0]), ys = pts.map((p) => p[1]);
    const zmin = Math.min(...boxes.map((b) => b.zmin)), zmax = Math.max(...boxes.map((b) => b.zmax));
    const one = items.length === 1, first = items.find((it) => it.id === lead) || items[0];
    return { boxes, pts, zmin, zmax, one, angle: first.angle || 0,
      pivot: one ? [boxes[0].x, boxes[0].y, (zmin + zmax) / 2] : [(Math.min(...xs) + Math.max(...xs)) / 2, (Math.min(...ys) + Math.max(...ys)) / 2, (zmin + zmax) / 2] };
  }
  // The same move for every item. The move is rounded once, so that the pieces keep their places to each other.
  function shift(items, delta) {
    const d = delta.map(P.r2), out = {};
    for (const it of items) out[it.id] = { x: P.r2(it.x + d[0]), y: P.r2(it.y + d[1]), z: P.r2(it.z + d[2]), angle: it.angle || 0 };
    return out;
  }
  // Every item turned about one point of the plan.
  function turn(items, pivot, degrees) {
    const a = P.rad(degrees), c = Math.cos(a), s = Math.sin(a), out = {};
    for (const it of items) {
      const dx = it.x - pivot[0], dy = it.y - pivot[1];
      out[it.id] = { x: P.r2(pivot[0] + dx * c - dy * s), y: P.r2(pivot[1] + dx * s + dy * c), z: it.z, angle: P.angle360((it.angle || 0) + degrees) };
    }
    return out;
  }
  // What a step of a drag gives, always from the places the items had when the drag began.
  function apply(items, res, pivot) { return res.turn ? turn(items, pivot, res.turn) : shift(items, res.delta); }

  // The figures shown for a selection, and what typing one of them does. One item: its own X, Y and angle; several:
  // the middle of the group, and an angle to turn the group by. height: underside above the floor of the level.
  function readout(items, defOf, floorZ) {
    const b = bodyOf(items, defOf);
    if (!b) return null;
    return { x: P.r2(b.one ? items[0].x : b.pivot[0]), y: P.r2(b.one ? items[0].y : b.pivot[1]), height: P.r2(b.zmin - (floorZ || 0)), angle: b.one ? P.angle360(items[0].angle || 0) : 0, one: b.one };
  }
  function typed(items, defOf, floorZ, field, value) {
    const now = readout(items, defOf, floorZ);
    if (!now || !Number.isFinite(value) || Math.abs(value) > 1e5) return {};
    if (field === 'angle') { const d = turnBetween(now.angle, value); return d ? turn(items, bodyOf(items, defOf).pivot, d) : {}; }
    const d = P.r2(value - now[field]);
    if (!d) return {};
    return shift(items, [field === 'x' ? d : 0, field === 'y' ? d : 0, field === 'height' ? d : 0]);
  }

  // ---- placing helpers -------------------------------------------------------------------------------------
  // The whole selection goes down (or up) until its lowest underside is on the floor.
  function toFloor(items, defOf, floorZ) {
    const b = bodyOf(items, defOf);
    return b ? shift(items, [0, 0, floorZ - b.zmin]) : {};
  }
  // The faces furniture can stand against on a level: the sides of the home (not where it goes on into another of
  // its zones) and both sides of the solid stretches of its partitions. { a, t (direction), length, n (into the room) }.
  function wallFaces(doc, floor) {
    const out = [], zones = doc.zones.filter((z) => z.kind !== 'exterior' && floor.z >= z.zmin - 0.5 && floor.z < z.zmax);
    for (const z of zones) {
      const a = P.rad(z.angle || 0), c = Math.cos(a), s = Math.sin(a), at = (u, v) => [z.x + u * c - v * s, z.y + u * s + v * c];
      const others = zones.filter((q) => q !== z);
      const side = (p, t, length, n) => out.push({ a: p, t, length, n, kind: 'home', open: (k) => {
        const x = p[0] + t[0] * k - n[0] * 0.15, y = p[1] + t[1] * k - n[1] * 0.15;
        return others.some((q) => P.inside(q, x, y, Math.max(q.zmin, floor.z), 0));
      } });
      side(at(-z.hx, -z.hy), [c, s], z.hx * 2, [-s, c]); side(at(-z.hx, z.hy), [c, s], z.hx * 2, [s, -c]);
      side(at(-z.hx, -z.hy), [-s, c], z.hy * 2, [c, s]); side(at(z.hx, -z.hy), [-s, c], z.hy * 2, [-c, -s]);
    }
    for (const w of (doc.walls || [])) {
      if (!((w.z || 0) >= floor.z - 0.3 && (w.z || 0) < floor.z + (floor.height || 2.8) - 0.3)) continue;
      const L = P.wallLength(w);
      if (!(L > 0)) continue;
      const t = [(w.x2 - w.x1) / L, (w.y2 - w.y1) / L], h = P.WALL.THICK / 2;
      for (const [from, to] of P.wallRuns(w)) for (const k of [1, -1]) {
        const n = [-t[1] * k, t[0] * k];
        out.push({ a: [w.x1 + t[0] * from + n[0] * h, w.y1 + t[1] * from + n[1] * h], t, length: to - from, n, kind: 'partition', open: () => false });
      }
    }
    return out;
  }
  const gapTo = (face, pts) => Math.min(...pts.map((p) => (p[0] - face.a[0]) * face.n[0] + (p[1] - face.a[1]) * face.n[1]));
  // The selection moved until it touches the nearest wall. One item is first squared with that wall by the smallest
  // turn; which side of a model is its back is not known, so the piece keeps the side it had. null: no wall there.
  function againstWall(items, doc, defOf, floor) {
    const b = bodyOf(items, defOf);
    if (!b) return null;
    let best = null, near = Infinity;
    for (const f of wallFaces(doc, floor)) {
      if ((b.pivot[0] - f.a[0]) * f.n[0] + (b.pivot[1] - f.a[1]) * f.n[1] <= 0) continue;      // the other side of the wall
      const k = b.pts.map((p) => (p[0] - f.a[0]) * f.t[0] + (p[1] - f.a[1]) * f.t[1]), lo = Math.max(0, Math.min(...k)), hi = Math.min(f.length, Math.max(...k));
      if (hi - lo < 0.01 || f.open((lo + hi) / 2)) continue;
      const gap = Math.abs(gapTo(f, b.pts));
      if (gap < near - 1e-9) { near = gap; best = f; }
    }
    if (!best) return null;
    let list = items, square = 0;
    if (b.one) {
      const face = Math.atan2(best.t[1], best.t[0]) * 180 / Math.PI, off = ((((items[0].angle || 0) - face) % 90) + 90) % 90;
      square = off > 45 ? 90 - off : -off;
      if (Math.abs(square) > 0.04) { const c = turn(items, b.pivot, square); list = items.map((it) => Object.assign({}, it, c[it.id])); }
    }
    const gap = gapTo(best, bodyOf(list, defOf).pts), moved = shift(list, [-best.n[0] * gap, -best.n[1] * gap, 0]);
    return { changes: moved, kind: best.kind, gap: P.r2(gap) };
  }
  // The selection put on the highest thing that stands under its middle (its box: the top of a sofa is the top of
  // its back). Ceiling pieces (hanging higher than 1.8 m) are not something to stand on. null: nothing there.
  function onTop(items, doc, defOf, floor) {
    const b = bodyOf(items, defOf);
    if (!b) return null;
    const mine = new Set(items.map((i) => i.id));
    let best = null;
    for (const it of doc.items) {
      if (mine.has(it.id)) continue;
      const o = P.footprint(defOf(it.model), it);
      if (o.zmin < floor.z - 0.3 || o.zmin > floor.z + 1.8 || o.zmax > floor.z + (floor.height || 2.8)) continue;
      const c = Math.cos(o.a), s = Math.sin(o.a), dx = b.pivot[0] - o.x, dy = b.pivot[1] - o.y;
      if (Math.abs(dx * c + dy * s) > o.hx || Math.abs(-dx * s + dy * c) > o.hy) continue;
      if (!best || o.zmax > best.top) best = { top: o.zmax, id: it.id };
    }
    return best ? { changes: shift(items, [0, 0, best.top - b.zmin]), id: best.id } : null;
  }

  return { SHAPE, unit, axesOf, rayAxis, rayPlane, rayRing, raySegment, snapMove, turnBetween, pick, begin, drag,
    bodyOf, shift, turn, apply, readout, typed, toFloor, wallFaces, againstWall, onTop };
});
